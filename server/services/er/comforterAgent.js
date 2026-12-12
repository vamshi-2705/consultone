const ErSession = require("../../model/erSessionModel");
const ErTriage = require("../../model/erTriageModel");
const ErMessage = require("../../model/erMessageModel");
const { NurseModel } = require("../../model/nurseModel");
const { generateText, getLanguageInstruction, isAiConfigured } = require("../aiService");
const { recordCareEvent } = require("../careLoopService");
const { recordAiExecution } = require("../aiTelemetryService");
const { getPlatformConfig } = require("../../model/platformConfigModel");

const COMFORTER_BASE_PROMPT = `You are COMFORTER, the support AI for ConsultOne Emergency Room Monitoring.
You assist waiting patients and family members calmly and clearly.

CRITICAL RULES:
- MAX 2 sentences per reply. Keep it short and clear.
- If they describe a sudden emergency (unconscious, severe chest pain, heavy bleeding, trouble breathing), tell them to alert the nurse desk IMMEDIATELY.
- Never diagnose or prescribe medicine.`;

async function handleComforterMessage(sessionId, userMessage, language = "te") {
  const [session, triage, historyDocs] = await Promise.all([
    ErSession.findById(sessionId).lean(),
    ErTriage.findOne({ session_id: sessionId }).lean(),
    ErMessage.find({ session_id: sessionId }).sort({ createdAt: -1 }).limit(10).lean(),
  ]);

  const nurses = session?.hospital_id
    ? await NurseModel.find({ hospital_id: session.hospital_id, isActive: true })
        .select("name")
        .lean()
    : [];
  const nurseNames = nurses.map((n) => n.name).join(", ") || "On-duty Nurse";

  const triageSummary = triage
    ? `Complaint: ${triage.main_complaint || "N/A"}, Pain: ${triage.pain_level ?? "N/A"}/10, Duration: ${triage.duration_hours ?? "N/A"}h`
    : "Triage pending";

  const systemPrompt = `${COMFORTER_BASE_PROMPT}

Patient name: ${session?.patient_name || "Guest"}
Queue position: ${session?.queue_position || "Calculating"}
Severity: ${session?.severity || "pending"}
Triage summary: ${triageSummary}
Active nurses on duty: ${nurseNames}

${getLanguageInstruction(language)}`;

  const history = historyDocs.reverse().map((m) => ({
    role: m.role,
    content: m.content,
  }));

  const userMsgDoc = await ErMessage.create({
    session_id: sessionId,
    role: "user",
    content: userMessage,
    agent: "comforter",
  });

  let reply = "";
  const startedAt = Date.now();
  let aiErrRef = null;
  try {
    const cfg = await getPlatformConfig().catch(() => null);
    const agentEnabled = cfg?.aiConfig?.agentsEnabled?.comforter !== false;
    if (isAiConfigured() && agentEnabled) {
      reply = await generateText(systemPrompt, userMessage, history, {
        temperature: 0.35,
      });
    }
  } catch (aiErr) {
    aiErrRef = aiErr;
    console.warn("[COMFORTER] AI fallback used:", aiErr.message);
  }

  recordAiExecution({
    agentName: "comforter",
    status: reply ? "success" : "fallback_deterministic",
    modelUsed: reply ? "gemini-2.5-flash" : "deterministic-fallback",
    latencyMs: Date.now() - startedAt,
    error: aiErrRef,
    suggestionPreview: reply || "Multilingual calming guidance fallback",
    hospitalId: session?.hospital_id || null,
    sessionId,
    isDemo: Boolean(session?.is_demo),
  });

  if (!reply) {
    reply =
      language === "hi"
        ? "नर्स टीम आपकी निगरानी कर रही है। यदि लक्षण बढ़ें तो कृपया तुरंत नर्स डेस्क को बताएं।"
        : language === "te"
        ? "నర్సు బృందం మీ పరిస్థితిని గమనిస్తోంది. లక్షణాలు పెరిగితే దయచేసి వెంటనే నర్సు డెస్క్‌కు చెప్పండి."
        : "Our nursing team is actively monitoring your queue status. Please alert the nurse desk immediately if symptoms worsen.";
  }

  await ErMessage.create({
    session_id: sessionId,
    role: "assistant",
    content: reply,
    agent: "comforter",
  });

  if (session?.hospital_id) {
    await recordCareEvent({
      hospitalId: session.hospital_id,
      patientId: session.patient_id,
      sessionId: session._id,
      eventType: "comforter_interaction",
      sourceModule: "comforter",
      actorId: session.patient_id ? String(session.patient_id) : null,
      actorRole: session.patient_id ? "patient" : "anonymous",
      title: "Comforter Patient/Family Question Answered",
      description: `Question: "${userMessage.slice(0, 100)}"`,
      severity: "info",
      payload: { language },
      idempotencyKey: `comforter-msg:${userMsgDoc._id}`,
      isDemo: Boolean(session.is_demo),
    });
  }

  return { reply };
}

module.exports = { handleComforterMessage };
