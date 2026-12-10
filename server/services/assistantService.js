const MedicalReport = require("../model/medicalReportModel");
const PatientMedicalProfile = require("../model/patientMedicalProfileModel");
const Consultation = require("../model/consultationModel");
const {
  generateText,
  extractJson,
  getLanguageInstruction,
  isAiConfigured,
} = require("./aiService");

async function buildPatientContextSummary(patientId) {
  if (!patientId) return "No linked medical profile.";
  const [profile, latestReport] = await Promise.all([
    PatientMedicalProfile.findOne({ patient_id: patientId }).lean(),
    MedicalReport.findOne({ patient_id: patientId })
      .sort({ report_date: -1, createdAt: -1 })
      .lean(),
  ]);

  const parts = [];
  if (profile) {
    if (profile.blood_group) parts.push(`Blood group: ${profile.blood_group}`);
    if (profile.allergies?.length) {
      parts.push(`Allergies: ${profile.allergies.join(", ")}`);
    }
    if (profile.chronic_conditions?.length) {
      parts.push(`Chronic conditions: ${profile.chronic_conditions.join(", ")}`);
    }
    if (profile.current_medications?.length) {
      parts.push(
        `Medications: ${profile.current_medications
          .map((m) => `${m.name}${m.dosage ? " " + m.dosage : ""}`)
          .join(", ")}`
      );
    }
  }
  if (latestReport) {
    const metrics = (latestReport.structured_metrics || [])
      .slice(0, 6)
      .map((m) => `${m.name}: ${m.value}${m.unit ? " " + m.unit : ""} (${m.status})`)
      .join("; ");
    parts.push(`Latest report (${latestReport.title}): ${metrics || latestReport.patient_summary}`);
  }

  return parts.length ? parts.join("\n") : "No saved medical history yet.";
}

/**
 * Multilingual Patient Health Voice / Text Chat.
 */
async function handlePatientChat({ session, userMessage, language = "en" }) {
  if (!isAiConfigured()) {
    throw new Error("Gemini AI is not configured on the server");
  }

  const contextSummary =
    session.user_role === "patient"
      ? await buildPatientContextSummary(session.user_id)
      : "General medical education query.";

  const systemInstruction = `You are ConsultOne's empathetic multilingual Healthcare AI Assistant.
You support spoken voice interactions and text chats for patients.

PATIENT CONTEXT (DO NOT disclose personal contact info, only use clinically):
${contextSummary}

STRICT RULES:
- Keep answers concise (3-4 short, clear sentences) so they sound natural when read aloud by text-to-speech.
- Never prescribe medications or give a definitive diagnosis.
- Mention urgent warning signs to seek immediate ER care if symptoms sound serious.
- End briefly noting to consult a doctor for personalized care.
${getLanguageInstruction(language)}`;

  const history = (session.messages || []).slice(-10).map((m) => ({
    role: m.role,
    content: m.content,
  }));

  const reply = await generateText(systemInstruction, userMessage, history, {
    temperature: 0.35,
  });

  return { reply: reply.trim() };
}

/**
 * Structured Multilingual AI Symptom Collection.
 */
async function handleSymptomCollection({ session, userMessage, language = "en" }) {
  if (!isAiConfigured()) {
    throw new Error("Gemini AI is not configured on the server");
  }

  const existing = session.collected_symptoms || {};
  const systemInstruction = `You are ConsultOne's Symptom Intake Assistant helping a patient organize symptoms before seeing a doctor.
Extract symptoms cleanly from the conversation and ask 1 clarifying follow-up question if critical details (duration, severity 1-10, or associated symptoms) are missing.

Current collected data: ${JSON.stringify(existing)}

Return STRICT JSON ONLY (no markdown fences):
{
  "reply": "Short caring message (2-3 sentences max) in the requested language acknowledging symptoms and either asking the next clarifying question OR confirming the symptom summary is ready for doctor booking.",
  "collected_symptoms": {
    "chief_complaint": "Primary complaint string",
    "duration": "Duration string or empty",
    "severity": 1-10 number or null,
    "associated_symptoms": ["symptom 1"],
    "red_flags": ["any chest pain, breathing trouble, fainting, high fever if mentioned"],
    "recommended_speciality": "e.g. General Medicine, Cardiology, Dermatology, Pediatrics, Orthopedics, Neurology",
    "urgency_level": "routine" | "soon" | "urgent" | "emergency",
    "ready_for_consultation": true or false,
    "structured_summary": "1-2 sentence clinical intake note ready for the doctor."
  }
}
Make sure the "reply" string strictly follows this rule:
${getLanguageInstruction(language)}`;

  const history = (session.messages || []).slice(-10).map((m) => ({
    role: m.role,
    content: m.content,
  }));

  const raw = await generateText(systemInstruction, userMessage, history, {
    temperature: 0.25,
  });
  const parsed = extractJson(raw);

  if (!parsed) {
    return {
      reply: raw.trim(),
      collected_symptoms: existing,
    };
  }

  const cs = parsed.collected_symptoms || {};
  const validUrgencies = ["routine", "soon", "urgent", "emergency"];
  const normalized = {
    chief_complaint: String(cs.chief_complaint || existing.chief_complaint || "").trim(),
    duration: String(cs.duration || existing.duration || "").trim(),
    severity:
      typeof cs.severity === "number" && Number.isFinite(cs.severity)
        ? Math.min(10, Math.max(1, Math.round(cs.severity)))
        : existing.severity ?? null,
    associated_symptoms: Array.isArray(cs.associated_symptoms)
      ? cs.associated_symptoms.map((s) => String(s).trim()).filter(Boolean)
      : existing.associated_symptoms || [],
    red_flags: Array.isArray(cs.red_flags)
      ? cs.red_flags.map((s) => String(s).trim()).filter(Boolean)
      : existing.red_flags || [],
    recommended_speciality: String(
      cs.recommended_speciality || existing.recommended_speciality || "General Medicine"
    ).trim(),
    urgency_level: validUrgencies.includes(cs.urgency_level)
      ? cs.urgency_level
      : existing.urgency_level || "routine",
    ready_for_consultation: Boolean(cs.ready_for_consultation),
    structured_summary: String(cs.structured_summary || "").trim(),
  };

  return {
    reply: String(parsed.reply || raw).trim(),
    collected_symptoms: normalized,
  };
}

/**
 * Patient-Friendly Medical Report Explanation in Telugu, Hindi, or English.
 */
async function explainMedicalReport({ report = null, rawReportText = "", question = "", language = "en" }) {
  if (!isAiConfigured()) {
    throw new Error("Gemini AI is not configured on the server");
  }

  const reportContext = report
    ? `Title: ${report.title}\nCategory: ${report.category}\nMetrics: ${(report.structured_metrics || [])
        .map((m) => `${m.name}: ${m.value} ${m.unit || ""} (Ref: ${m.reference_range || "N/A"}, Status: ${m.status})`)
        .join("; ")}\nExtracted Findings: ${report.extracted_text || report.patient_summary || ""}`
    : rawReportText;

  const systemInstruction = `You are ConsultOne's Patient Education Assistant.
Explain medical lab reports and clinical findings in warm, everyday language that any patient or family member can easily understand.
RULES:
- Never diagnose diseases definitively or prescribe medicines.
- Explain what abnormal values generally mean without causing panic.
- Return STRICT JSON ONLY:
{
  "simple_explanation": "4-6 simple sentences explaining what the report shows overall (suitable to listen via voice TTS).",
  "metric_explanations": [
    { "name": "Parameter name", "meaning": "1-sentence simple explanation of what this test measures and what the result means." }
  ],
  "questions_for_doctor": ["helpful question 1", "helpful question 2"],
  "disclaimer": "Educational explanation only; please consult your doctor before changing treatment."
}
${getLanguageInstruction(language)}`;

  const prompt = `Explain this medical report cleanly:${question ? `\nSpecific patient question: ${question}` : ""}\n\n${reportContext}`;

  const raw = await generateText(systemInstruction, prompt, [], { temperature: 0.25 });
  const parsed = extractJson(raw);

  if (!parsed) {
    return {
      simple_explanation: raw.trim(),
      metric_explanations: [],
      questions_for_doctor: [],
      disclaimer: "Educational explanation only; consult your doctor for clinical decisions.",
    };
  }

  return {
    simple_explanation: String(parsed.simple_explanation || raw).trim(),
    metric_explanations: Array.isArray(parsed.metric_explanations)
      ? parsed.metric_explanations
      : [],
    questions_for_doctor: Array.isArray(parsed.questions_for_doctor)
      ? parsed.questions_for_doctor
      : [],
    disclaimer: String(
      parsed.disclaimer ||
        "Educational explanation only; consult your doctor for clinical decisions."
    ),
  };
}

/**
 * Doctor Clinical Decision Support Assistant.
 */
async function handleDoctorClinicalAssist({ patientId = null, prompt, session, language = "en" }) {
  if (!isAiConfigured()) {
    throw new Error("Gemini AI is not configured on the server");
  }

  let clinicalContext = "No specific patient selected (general clinical query).";
  if (patientId) {
    const [contextText, consults] = await Promise.all([
      buildPatientContextSummary(patientId),
      Consultation.find({ patient_id: patientId })
        .sort({ createdAt: -1 })
        .limit(3)
        .select("type status Problem doctorTextResponse createdAt")
        .lean(),
    ]);
    const consultLines = consults
      .map((c) => `- [${c.type}/${c.status}] ${c.Problem || "N/A"} | Notes: ${c.doctorTextResponse || "Pending"}`)
      .join("\n");
    clinicalContext = `${contextText}\nRecent Consultations:\n${consultLines || "None"}`;
  }

  const systemInstruction = `You are ConsultOne's Clinical Decision Support Copilot for verified Doctors & Nurses.
Analyze the clinician's query alongside the provided patient context.
RULES:
- Support clinician reasoning with concise differential considerations, suggested diagnostic workup, and critical red flags to rule out.
- Emphasize this is clinical decision support and final clinical judgment rests with the treating physician.
- Return STRICT JSON ONLY:
{
  "response_text": "Concise clinician-to-clinician summary (3-5 sentences).",
  "differential_considerations": ["consideration 1", "consideration 2"],
  "suggested_workup": ["lab/imaging/exam check 1", "check 2"],
  "red_flags_to_rule_out": ["critical warning sign 1"]
}
${getLanguageInstruction(language)}`;

  const history = (session?.messages || []).slice(-8).map((m) => ({
    role: m.role,
    content: m.content,
  }));

  const fullPrompt = `Patient Clinical Context:\n${clinicalContext}\n\nClinician Query: ${prompt}`;
  const raw = await generateText(systemInstruction, fullPrompt, history, {
    temperature: 0.2,
  });
  const parsed = extractJson(raw);

  if (!parsed) {
    return {
      response_text: raw.trim(),
      differential_considerations: [],
      suggested_workup: [],
      red_flags_to_rule_out: [],
    };
  }

  return {
    response_text: String(parsed.response_text || raw).trim(),
    differential_considerations: Array.isArray(parsed.differential_considerations)
      ? parsed.differential_considerations
      : [],
    suggested_workup: Array.isArray(parsed.suggested_workup)
      ? parsed.suggested_workup
      : [],
    red_flags_to_rule_out: Array.isArray(parsed.red_flags_to_rule_out)
      ? parsed.red_flags_to_rule_out
      : [],
  };
}

module.exports = {
  handlePatientChat,
  handleSymptomCollection,
  explainMedicalReport,
  handleDoctorClinicalAssist,
};
