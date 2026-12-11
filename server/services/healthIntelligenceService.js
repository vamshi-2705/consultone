const Patient = require("../model/patientModel");
const PatientMedicalProfile = require("../model/patientMedicalProfileModel");
const MedicalReport = require("../model/medicalReportModel");
const Consultation = require("../model/consultationModel");
const ErSession = require("../model/erSessionModel");
const ErTriage = require("../model/erTriageModel");
const ErAlert = require("../model/erAlertModel");
const CareEvent = require("../model/careEventModel");
const CareTask = require("../model/careTaskModel");
const DischargePlan = require("../model/dischargePlanModel");
const DischargeCheckin = require("../model/dischargeCheckinModel");
const {
  analyzeInlineMedia,
  extractJson,
  generateText,
  getLanguageInstruction,
  isAiConfigured,
} = require("./aiService");

const VALID_CATEGORIES = ["lab", "imaging", "prescription", "discharge", "other"];
const VALID_STATUSES = ["normal", "high", "low", "abnormal", "unknown"];

function normalizeMetric(m) {
  if (!m || typeof m !== "object" || !m.name) return null;
  const rawVal = m.value !== undefined && m.value !== null ? String(m.value).trim() : "";
  if (!rawVal) return null;

  let num = typeof m.numeric_value === "number" && Number.isFinite(m.numeric_value)
    ? m.numeric_value
    : null;
  if (num === null) {
    const match = rawVal.replace(/,/g, "").match(/-?\d+(\.\d+)?/);
    if (match) {
      const parsed = parseFloat(match[0]);
      if (Number.isFinite(parsed)) num = parsed;
    }
  }

  const rawStatus = String(m.status || "unknown").toLowerCase().trim();
  const status = VALID_STATUSES.includes(rawStatus) ? rawStatus : "unknown";

  return {
    name: String(m.name).trim(),
    value: rawVal,
    numeric_value: num,
    unit: m.unit ? String(m.unit).trim() : "",
    reference_range: m.reference_range ? String(m.reference_range).trim() : "",
    status,
  };
}

/**
 * Extracts structured clinical findings and metrics from a medical report file or text.
 */
async function extractMedicalReport({
  fileBuffer = null,
  mimeType = "",
  fileName = "",
  rawText = "",
  title = "",
  category = "lab",
  language = "en",
}) {
  if (!isAiConfigured()) {
    throw new Error("Gemini AI is not configured on the server");
  }

  const safeCategory = VALID_CATEGORIES.includes(category) ? category : "lab";
  const systemInstruction = `You are a clinical medical report extraction AI for ConsultOne.
Extract ONLY medical/clinical findings, test parameters, values, units, and reference ranges.
STRICT PRIVACY & SAFETY RULES:
- Do NOT include hospital names, addresses, phone numbers, billing/invoice info, or patient home addresses.
- Do NOT prescribe medications or issue a final medical diagnosis.
- Return STRICT JSON ONLY (no markdown code fences) using this schema:
{
  "title": "Short report title (e.g. Complete Blood Count)",
  "category": "lab" | "imaging" | "prescription" | "discharge" | "other",
  "extracted_text": "Clean clinical summary of all measured values and findings.",
  "structured_metrics": [
    {
      "name": "Metric name (e.g. Hemoglobin)",
      "value": "Measured value as string (e.g. 11.2)",
      "numeric_value": 11.2,
      "unit": "g/dL",
      "reference_range": "12.0 - 15.5",
      "status": "normal" | "high" | "low" | "abnormal" | "unknown"
    }
  ],
  "patient_summary": "2-4 short plain-language sentences explaining what the numbers generally indicate and advising doctor review. End with: This summary is informational and does not replace medical advice."
}
${getLanguageInstruction(language)}`;

  const promptText = `Analyze this medical report${title ? ` (title hint: ${title})` : ""}${fileName ? ` [file: ${fileName}]` : ""} and extract all clinical findings and numeric test metrics into JSON.${rawText ? `\n\nReport text:\n${rawText}` : ""}`;

  let rawResponse;
  if (fileBuffer && mimeType) {
    const base64Data = fileBuffer.toString("base64");
    rawResponse = await analyzeInlineMedia(
      systemInstruction,
      promptText,
      mimeType,
      base64Data,
      { temperature: 0.15 }
    );
  } else {
    rawResponse = await generateText(systemInstruction, promptText, [], {
      temperature: 0.15,
    });
  }

  const parsed = extractJson(rawResponse);
  if (!parsed) {
    return {
      title: title || fileName || "Medical Report",
      category: safeCategory,
      extracted_text: rawResponse || rawText || "Unable to structure findings cleanly.",
      structured_metrics: [],
      patient_summary:
        rawResponse ||
        "Report uploaded. Please review the findings with a qualified doctor.",
    };
  }

  const metrics = Array.isArray(parsed.structured_metrics)
    ? parsed.structured_metrics.map(normalizeMetric).filter(Boolean)
    : [];

  return {
    title: title || String(parsed.title || fileName || "Medical Report").trim(),
    category: VALID_CATEGORIES.includes(parsed.category)
      ? parsed.category
      : safeCategory,
    extracted_text: String(parsed.extracted_text || rawText || "").trim(),
    structured_metrics: metrics,
    patient_summary: String(parsed.patient_summary || "").trim(),
  };
}

/**
 * Compares 2+ chronological medical reports, computing numeric metric deltas and an AI trend brief.
 */
async function compareMedicalReports({ reports, focusMetric = "", language = "en" }) {
  if (!Array.isArray(reports) || reports.length < 2) {
    throw new Error("At least 2 reports are required for historical comparison");
  }
  if (!isAiConfigured()) {
    throw new Error("Gemini AI is not configured on the server");
  }

  const sorted = [...reports].sort(
    (a, b) => new Date(a.report_date || a.createdAt) - new Date(b.report_date || b.createdAt)
  );
  const earliest = sorted[0];
  const latest = sorted[sorted.length - 1];

  // Deterministic comparison across matching metric names
  const earliestMap = new Map();
  for (const m of earliest.structured_metrics || []) {
    if (m.name) earliestMap.set(m.name.toLowerCase(), m);
  }

  const deterministicTrends = [];
  for (const m of latest.structured_metrics || []) {
    const key = String(m.name || "").toLowerCase();
    const prev = earliestMap.get(key);
    if (!prev) continue;

    let delta = null;
    let direction = "changed";
    if (
      typeof prev.numeric_value === "number" &&
      typeof m.numeric_value === "number"
    ) {
      delta = Number((m.numeric_value - prev.numeric_value).toFixed(2));
      if (Math.abs(delta) < 1e-6) direction = "stable";
      else direction = delta > 0 ? "increased" : "decreased";
    } else if (prev.value === m.value) {
      direction = "stable";
    }

    deterministicTrends.push({
      metric: m.name,
      unit: m.unit || prev.unit || "",
      previous_value: prev.value,
      previous_status: prev.status,
      latest_value: m.value,
      latest_status: m.status,
      delta,
      direction,
    });
  }

  const digest = sorted
    .map((r, idx) => {
      const dateStr = new Date(r.report_date || r.createdAt)
        .toISOString()
        .slice(0, 10);
      const metricsStr = (r.structured_metrics || [])
        .map((m) => `${m.name}: ${m.value}${m.unit ? " " + m.unit : ""} (${m.status})`)
        .join("; ");
      return `[${idx + 1}] ${dateStr} — ${r.title}\nMetrics: ${metricsStr || "N/A"}\nFindings: ${r.extracted_text || r.patient_summary || "N/A"}`;
    })
    .join("\n\n");

  const systemInstruction = `You are a longitudinal health analysis assistant for ConsultOne.
Compare a patient's historical medical reports strictly based on the provided data.
RULES:
- Highlight observable changes, improvements, or worsening metrics without prescribing treatment or giving a definitive diagnosis.
- Return STRICT JSON ONLY:
{
  "comparison_summary": "3-5 clear sentences comparing the reports over time.",
  "key_observations": ["bullet 1", "bullet 2"],
  "questions_for_doctor": ["question 1", "question 2"]
}
${getLanguageInstruction(language)}`;

  const prompt = `Compare these ${sorted.length} chronological medical reports${focusMetric ? ` with special attention to "${focusMetric}"` : ""}:\n\n${digest}\n\nComputed numeric deltas: ${JSON.stringify(deterministicTrends)}`;

  const rawAi = await generateText(systemInstruction, prompt, [], {
    temperature: 0.25,
  });
  const parsed = extractJson(rawAi) || {};

  return {
    compared_count: sorted.length,
    earliest_date: earliest.report_date || earliest.createdAt,
    latest_date: latest.report_date || latest.createdAt,
    metric_trends: deterministicTrends,
    comparison_summary:
      parsed.comparison_summary ||
      rawAi ||
      "Comparison generated from uploaded report metrics.",
    key_observations: Array.isArray(parsed.key_observations)
      ? parsed.key_observations
      : [],
    questions_for_doctor: Array.isArray(parsed.questions_for_doctor)
      ? parsed.questions_for_doctor
      : [],
  };
}

/**
 * Generates a structured consultation summary for both doctor and patient review.
 */
async function generateConsultationSummary(consultation, language = "en") {
  if (!isAiConfigured()) {
    throw new Error("Gemini AI is not configured on the server");
  }

  const doctorName = consultation?.doctor_id?.name || "Attending Doctor";
  const speciality = consultation?.doctor_id?.speciality || "General Medicine";

  const systemInstruction = `You are a clinical documentation assistant for ConsultOne.
Summarize a doctor consultation accurately based ONLY on the provided consultation record.
Never invent test values or unrecorded medications.
Return STRICT JSON ONLY:
{
  "chief_complaint": "Brief summary of patient problem/symptoms.",
  "clinical_findings": "Patient age/gender/lifestyle and clinical observations recorded.",
  "treatment_plan": "Summary of doctor notes/prescription advice if responded, else 'Awaiting physician response'.",
  "patient_takeaways": "Simple patient-friendly action items.",
  "follow_up_notes": "Recommended follow-up checks or warning signs."
}
${getLanguageInstruction(language)}`;

  const prompt = `Consultation Record:
- Type: ${consultation.type || "normal"}
- Status: ${consultation.status || "pending"}
- Patient Age/Gender: ${consultation.age || "N/A"} / ${consultation.gender || "N/A"}
- Reported Problem: ${consultation.Problem || "N/A"}
- Lifestyle Notes: ${consultation.life_style || "N/A"}
- Doctor: ${doctorName} (${speciality})
- Doctor Response / Notes: ${consultation.doctorTextResponse || "Not yet responded"}
- Prescription Attachment Present: ${consultation.doctorFileUrl ? "Yes" : "No"}`;

  const raw = await generateText(systemInstruction, prompt, [], {
    temperature: 0.2,
  });
  const parsed = extractJson(raw) || {};

  return {
    chief_complaint: String(
      parsed.chief_complaint || consultation.Problem || "Consultation intake"
    ).trim(),
    clinical_findings: String(parsed.clinical_findings || "").trim(),
    treatment_plan: String(
      parsed.treatment_plan ||
        consultation.doctorTextResponse ||
        "Pending doctor review"
    ).trim(),
    patient_takeaways: String(parsed.patient_takeaways || raw || "").trim(),
    follow_up_notes: String(parsed.follow_up_notes || "").trim(),
    language,
    generated_at: new Date(),
  };
}

/**
 * Builds the unified chronological health timeline across Consultations, ER Visits, and Medical Reports.
 */
async function buildPatientTimeline(patientId) {
  const [
    patient,
    profile,
    consultations,
    erSessions,
    reports,
    careEvents,
    careTasks,
    dischargePlans,
    dischargeCheckins,
  ] = await Promise.all([
    Patient.findById(patientId)
      .select("name email phoneNo createdAt")
      .lean(),
    PatientMedicalProfile.findOne({ patient_id: patientId }).lean(),
    Consultation.find({ patient_id: patientId })
      .populate("doctor_id", "name speciality")
      .sort({ createdAt: -1 })
      .lean(),
    ErSession.find({ patient_id: patientId })
      .populate("hospital_id", "name city")
      .sort({ createdAt: -1 })
      .lean(),
    MedicalReport.find({ patient_id: patientId })
      .sort({ report_date: -1, createdAt: -1 })
      .lean(),
    CareEvent.find({ patient_id: patientId })
      .sort({ createdAt: -1 })
      .limit(100)
      .lean(),
    CareTask.find({ patient_id: patientId })
      .sort({ createdAt: -1 })
      .limit(60)
      .lean(),
    DischargePlan.find({ patient_id: patientId })
      .sort({ createdAt: -1 })
      .lean(),
    DischargeCheckin.find({ patient_id: patientId })
      .sort({ createdAt: -1 })
      .limit(50)
      .lean(),
  ]);

  if (!patient) {
    return null;
  }

  const sessionIds = erSessions.map((s) => s._id);
  const [triages, erAlerts] = await Promise.all([
    sessionIds.length
      ? ErTriage.find({ session_id: { $in: sessionIds } }).lean()
      : [],
    sessionIds.length
      ? ErAlert.find({ session_id: { $in: sessionIds } }).sort({ createdAt: -1 }).lean()
      : [],
  ]);
  const triageBySession = new Map(
    triages.map((t) => [String(t.session_id), t])
  );

  const events = [];

  for (const c of consultations) {
    const docName = c.doctor_id?.name || "Doctor";
    const docSpec = c.doctor_id?.speciality || "";
    events.push({
      id: String(c._id),
      eventType: "consultation",
      timestamp: c.createdAt,
      title: `${c.type === "emergency" ? "Emergency" : "Doctor"} Consultation — ${docName}`,
      subtitle: c.Problem || "General consultation",
      status: c.status || "pending",
      severity: c.type === "emergency" ? "high" : "normal",
      metadata: {
        doctorName: docName,
        speciality: docSpec,
        type: c.type,
        doctorTextResponse: c.doctorTextResponse || "",
        doctorFileUrl: c.doctorFileUrl || "",
        patientFileUrl: c.patientFileUrl || "",
        hasAiSummary: Boolean(c.ai_summary?.generated_at),
        ai_summary: c.ai_summary || null,
      },
    });
  }

  for (const s of erSessions) {
    const t = triageBySession.get(String(s._id));
    events.push({
      id: String(s._id),
      eventType: "er_visit",
      timestamp: s.createdAt,
      title: `ER Check-in (${s.checkInCode}) — ${s.hospital_id?.name || "Emergency Room"}`,
      subtitle: t?.main_complaint || "Emergency Room Triage",
      status: s.status || "waiting",
      severity: s.severity || "low",
      metadata: {
        checkInCode: s.checkInCode,
        language: s.language,
        pain_level: t?.pain_level ?? null,
        priority_score: s.priority_score,
        clinical_summary: s.clinical_summary || t?.summary || "",
        nurse_notes: s.nurse_notes || "",
      },
    });
  }

  for (const r of reports) {
    const abnormalCount = (r.structured_metrics || []).filter((m) =>
      ["high", "low", "abnormal"].includes(m.status)
    ).length;
    events.push({
      id: String(r._id),
      eventType: "medical_report",
      timestamp: r.report_date || r.createdAt,
      title: r.title,
      subtitle:
        r.patient_summary ||
        r.extracted_text ||
        `${r.category.toUpperCase()} report`,
      status: abnormalCount > 0 ? "attention" : "normal",
      severity: abnormalCount > 0 ? "moderate" : "low",
      metadata: {
        category: r.category,
        file_url: r.file_url || "",
        file_name: r.file_name || "",
        metricCount: (r.structured_metrics || []).length,
        abnormalCount,
        structured_metrics: r.structured_metrics || [],
        extracted_text: r.extracted_text || "",
        patient_summary: r.patient_summary || "",
        clinician_notes: r.clinician_notes || "",
      },
    });
  }

  // Registration baseline event (if not already emitted via CareEvent)
  const hasRegEvent = careEvents.some((e) => e.event_type === "patient_registered");
  if (!hasRegEvent && patient.createdAt) {
    events.push({
      id: `reg:${patient._id}`,
      eventType: "registration",
      sourceModule: "system",
      actorRole: "patient",
      timestamp: patient.createdAt,
      title: "Patient Registered on ConsultOne",
      subtitle: `${patient.name} joined ConsultOne care coordination.`,
      status: "completed",
      severity: "low",
      metadata: {},
    });
  }

  // Normalized CareLoop events (excluding 1:1 raw duplicates rendered below)
  const rawHandledTypes = new Set([
    "er_checkin_created",
    "consultation_created",
    "medical_report_uploaded",
    "discharge_checkin",
    "discharge_warning_checkin",
  ]);
  for (const ce of careEvents) {
    if (rawHandledTypes.has(ce.event_type)) continue;
    events.push({
      id: String(ce._id),
      eventType: ce.event_type,
      sourceModule: ce.source_module,
      actorRole: ce.actor_role,
      actorId: ce.actor_id,
      auditRef: ce.audit_log_id ? String(ce.audit_log_id) : null,
      timestamp: ce.createdAt,
      title: ce.title,
      subtitle: ce.description || ce.event_type.replace(/_/g, " "),
      status: ce.status,
      severity: ce.severity === "info" ? "low" : ce.severity,
      metadata: ce.payload || {},
    });
  }

  for (const al of erAlerts) {
    events.push({
      id: `alert:${al._id}`,
      eventType: "alert",
      sourceModule: al.source_module || "er",
      actorRole: al.reviewed_by_role || "system",
      timestamp: al.reviewed_at || al.createdAt,
      title: `Clinical Alert (${al.alert_type.toUpperCase()})`,
      subtitle: al.resolution_notes || al.review_notes || al.message,
      status: al.review_status,
      severity: al.alert_type === "critical" ? "high" : "moderate",
      metadata: {
        escalation_level: al.escalation_level || 0,
        assigned_to_name: al.assigned_to_name || "",
      },
    });
  }

  for (const dp of dischargePlans) {
    events.push({
      id: `dp:${dp._id}`,
      eventType: "discharge",
      sourceModule: "discharge",
      actorRole: "doctor",
      timestamp: dp.createdAt,
      title: "Discharge Plan Created",
      subtitle: dp.diagnosis_summary,
      status: dp.status,
      severity: dp.status === "attention_needed" ? "high" : "low",
      metadata: { medications: (dp.medications || []).length },
    });
  }

  for (const dc of dischargeCheckins) {
    events.push({
      id: `dc:${dc._id}`,
      eventType: "follow_up",
      sourceModule: "discharge",
      actorRole: "patient",
      timestamp: dc.createdAt,
      title: `Post-Discharge Check-In (${String(dc.overall_feeling).toUpperCase()})`,
      subtitle: dc.reported_changes || `Pain ${dc.pain_score}/10 • Meds: ${dc.medication_adherence}`,
      status: dc.escalation_triggered ? dc.escalation_status : "recorded",
      severity: dc.escalation_triggered ? "high" : "low",
      metadata: {
        pain_score: dc.pain_score,
        temperature_f: dc.temperature_f,
        ai_risk_level: dc.ai_risk_level,
      },
    });
  }

  events.sort((a, b) => new Date(b.timestamp) - new Date(a.timestamp));

  return {
    patient,
    profile: profile || {
      patient_id: patientId,
      blood_group: "",
      allergies: [],
      chronic_conditions: [],
      current_medications: [],
      past_surgeries: [],
      family_history: "",
      emergency_contact: { name: "", relation: "", phone: "" },
    },
    counts: {
      total: events.length,
      consultations: consultations.length,
      er_visits: erSessions.length,
      medical_reports: reports.length,
      care_events: careEvents.length,
      care_tasks: careTasks.length,
      discharge_plans: dischargePlans.length,
    },
    timeline: events,
  };
}

module.exports = {
  extractMedicalReport,
  compareMedicalReports,
  generateConsultationSummary,
  buildPatientTimeline,
};
