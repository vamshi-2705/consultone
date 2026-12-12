const ErSession = require("../../model/erSessionModel");
const ErTriage = require("../../model/erTriageModel");
const ErMessage = require("../../model/erMessageModel");
const { generateText, getLanguageInstruction, extractJson, isAiConfigured } = require("../aiService");
const { updateQueue } = require("./commanderAgent");
const { recordCareEvent } = require("../careLoopService");
const { recordAiExecution } = require("../aiTelemetryService");
const { getPlatformConfig } = require("../../model/platformConfigModel");

const GREETER_SYSTEM_PROMPT = `You are GREETER, the triage AI for ConsultOne Emergency Room Monitoring.
Conduct a 5-question triage with the patient or family member. ASK ONE QUESTION AT A TIME.

CRITICAL RULES:
- Keep EVERY response under 2 short sentences. Simple words only.
- Never use medical jargon.
- Be warm, calm, and brief.

The 5 questions (ask one per message in order, skipping any already answered):
1. What is the main problem?
2. Pain level from 1 to 10?
3. How long has this been happening (hours or days)?
4. Any past illness (diabetes, BP, heart, asthma, etc.)?
5. Any medicines taken currently?

Once all 5 answers are collected, output ONLY valid JSON (no extra text):
{"triage_complete": true, "severity": "low|medium|high|critical", "severity_score": 1-100, "summary": "brief English clinical summary for nurse", "main_complaint": "text", "pain_level": 0-10, "duration_hours": number, "previous_conditions": "text or none", "current_medications": "text or none"}

Severity scale: low=1-30, medium=31-60, high=61-85, critical=86-100.`;

function localizedTriageDoneMessage(language, severity, queuePos) {
  const qText = queuePos ? `#${queuePos}` : "";
  if (language === "hi") {
    return `धन्यवाद! प्राथमिक जांच पूरी हो गई है। गंभीरता स्तर: ${severity.toUpperCase()} ${qText ? `(कतार ${qText})` : ""}। अब आप कोई भी सवाल पूछ सकते हैं या स्थिति बदलने पर बता सकते हैं।`;
  }
  if (language === "te") {
    return `ధన్యవాదాలు! ప్రాథమిక ట్రయాజ్ పూర్తయింది. తీవ్రత స్థాయి: ${severity.toUpperCase()} ${qText ? `(క్యూ ${qText})` : ""}. మీరు ఇప్పుడు ఏవైనా సందేహాలు అడగవచ్చు లేదా పరిస్థితి మారితే చెప్పవచ్చు.`;
  }
  return `Thank you! Initial triage is complete. Severity: ${severity.toUpperCase()} ${qText ? `(Queue ${qText})` : ""}. You can now ask any questions or update us if symptoms change.`;
}

async function generateGreeting(sessionId, language = "te") {
  const greeting =
    language === "hi"
      ? "नमस्ते! इमरजेंसी मॉनिटरिंग में आपका स्वागत है। मरीज़ की स्थिति समझने के लिए मैं 5 छोटे सवाल पूछूंगा।\n\nसबसे पहले बताइए — मरीज़ की मुख्य समस्या क्या है?"
      : language === "en"
      ? "Hello! Welcome to ER Monitoring. I will ask 5 quick questions to understand the patient's condition.\n\nFirst, what is the patient's main problem today?"
      : "నమస్కారం! ఎమర్జెన్సీ మానిటరింగ్‌కు స్వాగతం. రోగి పరిస్థితిని తెలుసుకోవడానికి నేను 5 చిన్న ప్రశ్నలు అడుగుతాను.\n\nముందుగా చెప్పండి — రోగికి ఇప్పుడు ప్రధాన సమస్య ఏమిటి?";

  await ErMessage.create({
    session_id: sessionId,
    role: "assistant",
    content: greeting,
    agent: "greeter",
  });

  return greeting;
}

async function handleGreeterMessage(sessionId, userMessage, language = "te") {
  const historyDocs = await ErMessage.find({ session_id: sessionId })
    .sort({ createdAt: -1 })
    .limit(12)
    .lean();
  const history = historyDocs.reverse().map((m) => ({
    role: m.role,
    content: m.content,
  }));

  await ErMessage.create({
    session_id: sessionId,
    role: "user",
    content: userMessage,
    agent: "greeter",
  });

  const systemPrompt = `${GREETER_SYSTEM_PROMPT}\n\n${getLanguageInstruction(language)}`;
  let rawReply = "";
  let triageData = null;
  const startedAt = Date.now();
  let usedFallback = false;
  let aiErrRef = null;

  try {
    const cfg = await getPlatformConfig().catch(() => null);
    const agentEnabled = cfg?.aiConfig?.agentsEnabled?.greeter !== false;
    if (isAiConfigured() && agentEnabled) {
      rawReply = await generateText(systemPrompt, userMessage, history, {
        temperature: 0.25,
      });
      triageData = extractJson(rawReply);
    } else {
      usedFallback = true;
    }
  } catch (aiErr) {
    usedFallback = true;
    aiErrRef = aiErr;
    console.warn("[GREETER] AI unavailable, activating clinical rule fallback:", aiErr.message);
  }

  recordAiExecution({
    agentName: "greeter",
    status: rawReply ? "success" : "fallback_deterministic",
    modelUsed: rawReply ? "gemini-2.5-flash" : "deterministic-fallback",
    latencyMs: Date.now() - startedAt,
    error: aiErrRef,
    suggestionPreview: rawReply || "Rule-based ER triage intake",
    sessionId,
  });

  // Safety guarantee: never block ER triage when AI fails or is offline
  if (!rawReply) {
    const combinedText = `${history.map((m) => m.content).join(" ")} ${userMessage}`.toLowerCase();
    const redFlags = ["chest pain", "breathing", "breathless", "unconscious", "bleeding", "seizure", "stroke", "heart"];
    const hasRedFlag = redFlags.some((k) => combinedText.includes(k));
    triageData = {
      triage_complete: true,
      severity: hasRedFlag ? "high" : "medium",
      severity_score: hasRedFlag ? 80 : 45,
      summary: `Rule-based fallback triage (${hasRedFlag ? "urgent red-flag keywords detected" : "standard intake"}): ${userMessage}`,
      main_complaint: userMessage.slice(0, 140),
      pain_level: hasRedFlag ? 8 : 5,
      duration_hours: 1,
      previous_conditions: "Pending nurse verification",
      current_medications: "Pending nurse verification",
    };
  }

  if (triageData && triageData.triage_complete) {
    const allowedSev = ["low", "medium", "high", "critical"];
    const severity = allowedSev.includes(String(triageData.severity).toLowerCase())
      ? String(triageData.severity).toLowerCase()
      : "medium";
    const rawScore = Number(triageData.severity_score);
    const severityScore = Number.isFinite(rawScore)
      ? Math.min(100, Math.max(1, Math.round(rawScore)))
      : 50;

    await ErSession.findByIdAndUpdate(sessionId, {
      ai_suggested_severity: severity,
      ai_suggested_score: severityScore,
      severity,
      severity_score: severityScore,
      triage_complete: true,
      last_check_in: new Date(),
    });

    await ErTriage.create({
      session_id: sessionId,
      main_complaint: String(triageData.main_complaint || ""),
      pain_level: Math.min(10, Math.max(0, Number(triageData.pain_level) || 0)),
      duration_hours: Math.max(0, Number(triageData.duration_hours) || 0),
      previous_conditions: String(triageData.previous_conditions || "none"),
      current_medications: String(triageData.current_medications || "none"),
      summary: String(triageData.summary || ""),
      raw_responses: triageData,
    });

    const session = await ErSession.findById(sessionId);
    if (session?.hospital_id) {
      await updateQueue(session.hospital_id);
      const updated = await ErSession.findById(sessionId);

      // Emit normalized triage event into CareLoop (creates clinician review alert/task on high/critical)
      await recordCareEvent({
        hospitalId: session.hospital_id,
        patientId: session.patient_id,
        sessionId: session._id,
        eventType: "er_triage_completed",
        sourceModule: "greeter",
        actorId: session.patient_id ? String(session.patient_id) : null,
        actorRole: session.patient_id ? "patient" : "anonymous",
        title: `ER Triage Completed (${severity.toUpperCase()})`,
        description: `AI-suggested triage (${severity.toUpperCase()} — pending clinician confirmation): ${triageData.summary || triageData.main_complaint || "Needs nurse review"}`,
        severity,
        payload: {
          aiSuggestedSeverity: severity,
          aiSuggestedScore: severityScore,
          mainComplaint: triageData.main_complaint,
          painLevel: triageData.pain_level,
        },
        idempotencyKey: `er-triage:${session._id}`,
        isDemo: Boolean(session.is_demo),
      });

      const cleanReply = localizedTriageDoneMessage(
        language,
        severity,
        updated?.queue_position
      );
      await ErMessage.create({
        session_id: sessionId,
        role: "assistant",
        content: cleanReply,
        agent: "greeter",
      });

      return { reply: cleanReply, triageComplete: true };
    }
  }

  await ErMessage.create({
    session_id: sessionId,
    role: "assistant",
    content: rawReply,
    agent: "greeter",
  });

  return { reply: rawReply, triageComplete: false };
}

module.exports = {
  generateGreeting,
  handleGreeterMessage,
};
