const ErSession = require("../../model/erSessionModel");
const ErTriage = require("../../model/erTriageModel");
const ErConditionCheck = require("../../model/erConditionCheckModel");
const ErAlert = require("../../model/erAlertModel");
const { NurseModel } = require("../../model/nurseModel");
const admin = require("../../configuration/firebase");
const { logAudit } = require("../auditService");
const { demoFilter } = require("../demoIsolation");
const { recordAiExecution } = require("../aiTelemetryService");

const SEV_SCORES = {
  pending: 0,
  low: 15,
  medium: 45,
  high: 75,
  critical: 95,
};

/**
 * Recalculates queue positions for all waiting ER patients in a hospital.
 */
async function updateQueue(hospitalId) {
  try {
    const sessions = await ErSession.find({
      hospital_id: hospitalId,
      status: "waiting",
    }).sort({ severity_score: -1, createdAt: 1 });

    await Promise.all(
      sessions.map((session, index) =>
        ErSession.updateOne(
          { _id: session._id },
          { $set: { queue_position: index + 1 } }
        )
      )
    );
  } catch (err) {
    console.error("[COMMANDER] updateQueue error:", err.message);
  }
}

/**
 * Sends optional FCM push notification to hospital nurses with registered tokens.
 */
async function notifyHospitalNurses(hospitalId, title, body, data = {}) {
  try {
    if (!admin.apps || admin.apps.length === 0) return;
    const nurses = await NurseModel.find({
      hospital_id: hospitalId,
      isActive: true,
      fcmToken: { $nin: [null, ""] },
    }).select("fcmToken");

    const tokens = nurses.map((n) => n.fcmToken).filter(Boolean);
    if (tokens.length === 0) return;

    await Promise.allSettled(
      tokens.map((token) =>
        admin.messaging().send({
          token,
          notification: { title, body },
          data: Object.fromEntries(
            Object.entries(data).map(([k, v]) => [k, String(v)])
          ),
          android: { priority: "high" },
        })
      )
    );
  } catch (err) {
    console.error("[COMMANDER] FCM nurse notify error:", err.message);
  }
}

/**
 * Creates a pending_review alert for nurses/clinicians and pushes FCM alert.
 */
async function fireNurseAlert(sessionId, alertType, message, hospitalId) {
  try {
    const alert = await ErAlert.create({
      session_id: sessionId,
      hospital_id: hospitalId,
      alert_type: alertType,
      message,
      review_status: "pending_review",
      acknowledged: false,
    });

    await logAudit({
      actorRole: "system",
      action: "ER_ALERT_CREATED",
      resourceType: "ErAlert",
      resourceId: alert._id,
      metadata: { sessionId: String(sessionId), alertType },
    });

    recordAiExecution({
      agentName: "commander",
      status: "success",
      modelUsed: "deterministic-rules",
      suggestionPreview: `${alertType}: ${message}`,
      hospitalId,
      sessionId,
    });

    await notifyHospitalNurses(
      hospitalId,
      alertType === "critical" ? "ER Critical Alert" : "ER Escalation Alert",
      message,
      { type: "er_alert", alertId: alert._id, sessionId }
    );

    return alert;
  } catch (err) {
    console.error("[COMMANDER] fireNurseAlert error:", err.message);
    return null;
  }
}

/**
 * Checks for waiting patients who have not checked in for 30+ minutes.
 */
async function checkNoResponse(hospitalId) {
  try {
    const thirtyMinsAgo = new Date(Date.now() - 30 * 60 * 1000);
    const filter = {
      status: "waiting",
      triage_complete: true,
      last_check_in: { $lt: thirtyMinsAgo },
    };
    if (hospitalId) filter.hospital_id = hospitalId;

    const sessions = await ErSession.find(filter).select(
      "_id patient_name queue_position hospital_id"
    );

    for (const s of sessions) {
      const existingRecent = await ErAlert.findOne({
        session_id: s._id,
        alert_type: "no_response",
        acknowledged: false,
        createdAt: { $gte: thirtyMinsAgo },
      });
      if (!existingRecent) {
        await fireNurseAlert(
          s._id,
          "no_response",
          `No response from "${s.patient_name || "Guest"}" (Queue #${s.queue_position || "-"}) for 30+ mins`,
          s.hospital_id
        );
      }
    }
  } catch (err) {
    console.error("[COMMANDER] checkNoResponse error:", err.message);
  }
}

/**
 * Returns full ER Nurse/Clinician dashboard data for a hospital (strictly scoped by isDemo).
 */
async function getDashboardData(hospitalId, isDemo = false) {
  const iso = demoFilter(isDemo);
  const waitingSessions = await ErSession.find({
    hospital_id: hospitalId,
    status: "waiting",
    ...iso,
  })
    .sort({ severity_score: -1, createdAt: 1 })
    .lean();

  const sessionIds = waitingSessions.map((s) => s._id);

  const [triageDocs, checkDocs, activeAlerts, todaySessions] = await Promise.all([
    ErTriage.find({ session_id: { $in: sessionIds } }).lean(),
    ErConditionCheck.find({ session_id: { $in: sessionIds } })
      .sort({ createdAt: 1 })
      .lean(),
    ErAlert.find({
      hospital_id: hospitalId,
      acknowledged: false,
      review_status: { $ne: "resolved" },
      ...iso,
    })
      .populate("session_id", "patient_name checkInCode severity queue_position")
      .sort({ createdAt: -1 })
      .lean(),
    ErSession.find({
      hospital_id: hospitalId,
      createdAt: { $gte: new Date(new Date().setHours(0, 0, 0, 0)) },
      ...iso,
    })
      .select("severity status")
      .lean(),
  ]);

  const triageMap = new Map(triageDocs.map((t) => [String(t.session_id), t]));
  const checksMap = new Map();
  for (const c of checkDocs) {
    const key = String(c.session_id);
    if (!checksMap.has(key)) checksMap.set(key, []);
    checksMap.get(key).push(c);
  }

  const patients = waitingSessions.map((s) => {
    const key = String(s._id);
    const triage = triageMap.get(key) || null;
    const checks = checksMap.get(key) || [];
    const trend = [
      {
        date: s.createdAt,
        score: s.severity_score || SEV_SCORES[s.severity] || 0,
      },
      ...checks.map((c) => ({
        date: c.createdAt,
        score: SEV_SCORES[c.new_severity] || 30,
      })),
    ];

    return {
      ...s,
      triage,
      trend,
    };
  });

  const stats = {
    totalToday: todaySessions.length,
    totalWaiting: waitingSessions.length,
    waiting: todaySessions.filter((p) => p.status === "waiting").length,
    seenToday: todaySessions.filter((p) => p.status === "seen").length,
    pendingAlerts: activeAlerts.length,
    critical: waitingSessions.filter((p) => p.severity === "critical").length,
    high: waitingSessions.filter((p) => p.severity === "high").length,
    medium: waitingSessions.filter((p) => p.severity === "medium").length,
    low: waitingSessions.filter((p) => p.severity === "low").length,
    pending: waitingSessions.filter((p) => p.severity === "pending").length,
  };

  return { patients, alerts: activeAlerts, stats };
}

module.exports = {
  updateQueue,
  fireNurseAlert,
  checkNoResponse,
  getDashboardData,
  notifyHospitalNurses,
};
