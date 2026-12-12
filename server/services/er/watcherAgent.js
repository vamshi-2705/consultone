const ErSession = require("../../model/erSessionModel");
const ErMessage = require("../../model/erMessageModel");
const ErConditionCheck = require("../../model/erConditionCheckModel");
const { generateText, getLanguageInstruction, extractJson, isAiConfigured } = require("../aiService");
const { updateQueue } = require("./commanderAgent");
const { recordCareEvent } = require("../careLoopService");
const { recordAiExecution } = require("../aiTelemetryService");
const { getPlatformConfig } = require("../../model/platformConfigModel");

const WATCHER_SYSTEM_PROMPT = `You are WATCHER, the ER waiting room monitoring AI.
The patient/family is responding to a check-in asking if their condition is Better, Same, or Worse.

CRITICAL RULES:
- Reply in 1-2 short reassuring sentences in the requested language.
- If they report feeling WORSE or new severe symptoms, set escalate=true.
- Append valid JSON on a new line at the end:
{"escalate": true|false, "reported_status": "better|same|worse", "new_severity": "low|medium|high|critical"}`;

function stripTrailingJson(text) {
  return String(text || "")
    .replace(/```json[\s\S]*?```/gi, "")
    .replace(/\{[\s\S]*"escalate"[\s\S]*\}/g, "")
    .trim();
}

async function sendWatcherCheckin(sessionId, language = "te") {
  const message =
    language === "hi"
      ? "मरीज़ अभी कैसे हैं? कृपया बताएं — बेहतर हैं, वैसे ही हैं, या हालत बिगड़ी है?"
      : language === "en"
      ? "Check-in: How is the patient feeling right now — Better, Same as before, or Getting worse?"
      : "పరిశీలన: రోగి ఇప్పుడు ఎలా ఉన్నారు? దయచేసి చెప్పండి — మెరుగుపడ్డారా, అదే విధంగా ఉన్నారా, లేదా తీవ్రమయ్యారా?";

  await ErMessage.create({
    session_id: sessionId,
    role: "assistant",
    content: message,
    agent: "watcher",
  });

  await ErSession.findByIdAndUpdate(sessionId, { last_check_in: new Date() });
  return message;
}

async function handleWatcherResponse(sessionId, userMessage, language = "te") {
  const historyDocs = await ErMessage.find({ session_id: sessionId })
    .sort({ createdAt: -1 })
    .limit(10)
    .lean();
  const history = historyDocs.reverse().map((m) => ({
    role: m.role,
    content: m.content,
  }));

  await ErMessage.create({
    session_id: sessionId,
    role: "user",
    content: userMessage,
    agent: "watcher",
  });

  const systemPrompt = `${WATCHER_SYSTEM_PROMPT}\n\n${getLanguageInstruction(language)}`;
  let rawReply = "";
  let watcherData = null;
  const startedAt = Date.now();
  let aiErrRef = null;
  try {
    const cfg = await getPlatformConfig().catch(() => null);
    const agentEnabled = cfg?.aiConfig?.agentsEnabled?.watcher !== false;
    if (isAiConfigured() && agentEnabled) {
      rawReply = await generateText(systemPrompt, userMessage, history, {
        temperature: 0.25,
      });
      watcherData = extractJson(rawReply);
    }
  } catch (aiErr) {
    aiErrRef = aiErr;
    console.warn("[WATCHER] AI unavailable, using deterministic rule detection:", aiErr.message);
  }
  recordAiExecution({
    agentName: "watcher",
    status: rawReply ? "success" : "fallback_deterministic",
    modelUsed: rawReply ? "gemini-2.5-flash" : "deterministic-fallback",
    latencyMs: Date.now() - startedAt,
    error: aiErrRef,
    suggestionPreview: rawReply || "Rule-based ER monitoring detection",
    sessionId,
  });
  const lower = userMessage.toLowerCase();

  let reportedStatus = watcherData?.reported_status;
  if (!["better", "same", "worse"].includes(reportedStatus)) {
    if (
      lower.includes("worse") ||
      lower.includes("తీవ్ర") ||
      lower.includes("బిగడ") ||
      lower.includes("बिगड़")
    ) {
      reportedStatus = "worse";
    } else if (
      lower.includes("better") ||
      lower.includes("మెరుగ") ||
      lower.includes("बेहतर")
    ) {
      reportedStatus = "better";
    } else {
      reportedStatus = "same";
    }
  }

  const escalated = watcherData?.escalate === true || reportedStatus === "worse";
  const session = await ErSession.findById(sessionId);
  const previousSeverity = session?.severity || "medium";
  // Safety: AI flags deterioration suggestion without silently replacing clinician confirmation
  const newSeverity = escalated ? "high" : previousSeverity;

  const checkDoc = await ErConditionCheck.create({
    session_id: sessionId,
    reported_status: reportedStatus,
    previous_severity: previousSeverity,
    new_severity: escalated ? "critical" : previousSeverity,
    escalated,
    nurse_alerted: escalated,
    clinician_reviewed: false,
  });

  if (escalated && session?.hospital_id) {
    await ErSession.findByIdAndUpdate(sessionId, {
      ai_suggested_severity: "critical",
      ai_suggested_score: 92,
      // Respect clinician_confirmed_severity if already verified; otherwise bump queue review priority
      severity: session.clinician_confirmed_severity || "critical",
      severity_score: Math.max(session.severity_score || 0, 92),
      last_check_in: new Date(),
    });
    await updateQueue(session.hospital_id);
    await recordCareEvent({
      hospitalId: session.hospital_id,
      patientId: session.patient_id,
      sessionId: session._id,
      eventType: "er_condition_worsened",
      sourceModule: "watcher",
      actorId: session.patient_id ? String(session.patient_id) : null,
      actorRole: session.patient_id ? "patient" : "anonymous",
      title: "Watcher Flagged Patient Deterioration",
      description: `Condition WORSENED for ${session.patient_name || "Guest"} (${previousSeverity} -> AI-flagged CRITICAL). Clinician review required: "${userMessage.slice(0, 120)}"`,
      severity: "critical",
      payload: { checkId: String(checkDoc._id), previousSeverity, reportedStatus },
      idempotencyKey: `watcher-check:${checkDoc._id}`,
      isDemo: Boolean(session.is_demo),
    });
  } else {
    await ErSession.findByIdAndUpdate(sessionId, { last_check_in: new Date() });
    if (session?.hospital_id) {
      await recordCareEvent({
        hospitalId: session.hospital_id,
        patientId: session.patient_id,
        sessionId: session._id,
        eventType: "er_monitoring_checkin",
        sourceModule: "watcher",
        actorId: session.patient_id ? String(session.patient_id) : null,
        actorRole: session.patient_id ? "patient" : "anonymous",
        title: `Monitoring Check-In (${reportedStatus.toUpperCase()})`,
        description: `Patient reported status: ${reportedStatus}.`,
        severity: "low",
        payload: { checkId: String(checkDoc._id), reportedStatus },
        idempotencyKey: `watcher-check:${checkDoc._id}`,
        isDemo: Boolean(session.is_demo),
      });
    }
  }

  const cleanReply =
    stripTrailingJson(rawReply) ||
    (escalated
      ? language === "hi"
        ? "हमने नर्स और डॉक्टर को तुरंत अलर्ट भेज दिया है। कृपया नर्स डेस्क को भी सूचित करें।"
        : language === "te"
        ? "మేము నర్సు మరియు డాక్టర్‌కు వెంటనే అలర్ట్ పంపాము. దయచేసి నర్సు డెస్క్‌కు కూడా తెలియజేయండి."
        : "We have alerted the nurse and clinician for immediate review. Please notify the nurse desk right away."
      : language === "hi"
      ? "जानकारी देने के लिए धन्यवाद। हम आपकी निगरानी जारी रखेंगे।"
      : language === "te"
      ? "తెలియజేసినందుకు ధన్యవాదాలు. మేము రోగి పరిస్థితిని గమనిస్తూ ఉంటాము."
      : "Thank you for the update. We will continue monitoring your status.");

  await ErMessage.create({
    session_id: sessionId,
    role: "assistant",
    content: cleanReply,
    agent: "watcher",
  });

  return { reply: cleanReply, escalated };
}

async function runWatcherCheckins() {
  const fourteenMinutesAgo = new Date(Date.now() - 14 * 60 * 1000);
  const sessions = await ErSession.find({
    status: "waiting",
    triage_complete: true,
    last_check_in: { $lt: fourteenMinutesAgo },
  }).select("_id language");

  for (const s of sessions) {
    try {
      await sendWatcherCheckin(s._id, s.language);
    } catch (err) {
      console.error(`[WATCHER CRON] Failed for ${s._id}:`, err.message);
    }
  }
}

module.exports = {
  sendWatcherCheckin,
  handleWatcherResponse,
  runWatcherCheckins,
};
