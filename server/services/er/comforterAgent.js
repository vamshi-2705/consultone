const ErSession = require("../../model/erSessionModel");
const ErTriage = require("../../model/erTriageModel");
const ErMessage = require("../../model/erMessageModel");
const { NurseModel } = require("../../model/nurseModel");
const { generateText, getLanguageInstruction } = require("../aiService");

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

  await ErMessage.create({
    session_id: sessionId,
    role: "user",
    content: userMessage,
    agent: "comforter",
  });

  const reply = await generateText(systemPrompt, userMessage, history, {
    temperature: 0.35,
  });

  await ErMessage.create({
    session_id: sessionId,
    role: "assistant",
    content: reply,
    agent: "comforter",
  });

  return { reply };
}

module.exports = { handleComforterMessage };
