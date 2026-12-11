const CareEvent = require("../model/careEventModel");
const CareTask = require("../model/careTaskModel");
const WorkflowRule = require("../model/workflowRuleModel");
const ErAlert = require("../model/erAlertModel");
const ErSession = require("../model/erSessionModel");
const AuditLog = require("../model/auditLogModel");
const { NurseModel } = require("../model/nurseModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");
const { notifyHospitalNurses } = require("./er/commanderAgent");

const SEVERITY_RANK = {
  info: 0,
  low: 1,
  medium: 2,
  high: 3,
  critical: 4,
};

const DEFAULT_RULES = [
  {
    rule_code: "RULE_ER_CHECKIN_ASSESS",
    name: "ER Check-In Initial Nurse Assessment",
    description: "Assigns a nurse assessment task when a patient checks into ER.",
    event_type: "er_checkin_created",
    min_severity: "info",
    action_type: "create_task",
    task_title: "Initial ER Assessment & Triage Verification",
    task_type: "initial_assessment",
    assigned_role: "nurse",
    alert_type: "escalation",
    sla_minutes: 10,
    escalate_to_role: "doctor",
    clinician_approved: true,
    approved_by: "Hospital Medical Board",
  },
  {
    rule_code: "RULE_ER_TRIAGE_HIGH",
    name: "High/Critical ER Triage Clinician Review",
    description: "Triggers nurse alert and SLA review task on high/critical triage suggestion.",
    event_type: "er_triage_completed",
    min_severity: "high",
    action_type: "create_task_and_alert",
    task_title: "Urgent Priority Confirmation & Bedside Check",
    task_type: "alert_review",
    assigned_role: "nurse",
    alert_type: "escalation",
    sla_minutes: 5,
    escalate_to_role: "doctor",
    clinician_approved: true,
    approved_by: "Hospital Medical Board",
  },
  {
    rule_code: "RULE_WATCHER_DETERIORATION",
    name: "Watcher Condition Deterioration Escalation",
    description: "Fires critical SLA alert and bedside vital task when patient worsens.",
    event_type: "er_condition_worsened",
    min_severity: "medium",
    action_type: "create_task_and_alert",
    task_title: "Immediate Deterioration Reassessment",
    task_type: "vital_check",
    assigned_role: "nurse",
    alert_type: "critical",
    sla_minutes: 5,
    escalate_to_role: "doctor",
    clinician_approved: true,
    approved_by: "Hospital Medical Board",
  },
  {
    rule_code: "RULE_NURSE_OBS_FLAGGED",
    name: "Flagged Clinical Observation Alert",
    description: "Creates clinician escalation task and alert when an observation requires review.",
    event_type: "nurse_observation_flagged",
    min_severity: "medium",
    action_type: "create_task_and_alert",
    task_title: "Clinician Review for Flagged Observation",
    task_type: "alert_review",
    assigned_role: "doctor",
    alert_type: "observation",
    sla_minutes: 10,
    escalate_to_role: "doctor",
    clinician_approved: true,
    approved_by: "Hospital Medical Board",
  },
  {
    rule_code: "RULE_DISCHARGE_ESCALATION",
    name: "Post-Discharge Warning Escalation",
    description: "Assigns follow-up nurse review when post-discharge symptoms worsen.",
    event_type: "discharge_warning_checkin",
    min_severity: "high",
    action_type: "create_task",
    task_title: "Post-Discharge Warning Sign Follow-Up",
    task_type: "discharge_followup",
    assigned_role: "nurse",
    alert_type: "escalation",
    sla_minutes: 30,
    escalate_to_role: "doctor",
    clinician_approved: true,
    approved_by: "Hospital Medical Board",
  },
  {
    rule_code: "RULE_CONSULT_REVIEW",
    name: "New Consultation Doctor Review",
    description: "Creates tracked doctor review task for incoming appointments.",
    event_type: "consultation_created",
    min_severity: "info",
    action_type: "create_task",
    task_title: "Review Consultation Form & Respond",
    task_type: "doctor_review",
    assigned_role: "doctor",
    alert_type: "escalation",
    sla_minutes: 60,
    escalate_to_role: "admin",
    clinician_approved: true,
    approved_by: "Hospital Medical Board",
  },
];

async function ensureDefaultWorkflowRules() {
  for (const rule of DEFAULT_RULES) {
    await WorkflowRule.findOneAndUpdate(
      { rule_code: rule.rule_code },
      { $setOnInsert: rule },
      { upsert: true, returnDocument: "after" }
    );
  }
}

/**
 * Picks the least-loaded active nurse at a hospital for Commander workload balancing.
 */
async function assignResponsibleStaff({ hospitalId, assignedRole = "nurse", preferredId = null, preferredName = null }) {
  if (preferredId) {
    return { id: String(preferredId), name: preferredName || "Assigned Staff" };
  }
  if (assignedRole !== "nurse" || !hospitalId) {
    return {
      id: null,
      name: assignedRole === "doctor" ? "Attending Physician" : assignedRole === "admin" ? "Hospital Administrator" : "On-duty Nurse",
    };
  }

  const nurses = await NurseModel.find({
    hospital_id: hospitalId,
    isActive: true,
  })
    .select("_id name")
    .lean();
  if (!nurses.length) {
    return { id: null, name: "On-duty Nurse" };
  }

  const counts = await CareTask.aggregate([
    {
      $match: {
        hospital_id: hospitalId,
        assigned_role: "nurse",
        status: { $in: ["pending", "acknowledged", "in_progress", "escalated"] },
        assigned_to_id: { $ne: null },
      },
    },
    { $group: { _id: "$assigned_to_id", count: { $sum: 1 } } },
  ]);
  const loadMap = new Map(counts.map((c) => [String(c._id), c.count]));
  nurses.sort((a, b) => (loadMap.get(String(a._id)) || 0) - (loadMap.get(String(b._id)) || 0));

  return { id: String(nurses[0]._id), name: nurses[0].name };
}

function mapTaskPriority(eventSeverity) {
  if (eventSeverity === "critical") return "critical";
  if (eventSeverity === "high") return "high";
  if (eventSeverity === "low") return "low";
  return "medium";
}

async function applyRulesForEvent(event) {
  const rules = await WorkflowRule.find({
    event_type: event.event_type,
    is_active: true,
    clinician_approved: true,
  }).lean();

  const eventRank = SEVERITY_RANK[event.severity] ?? 0;
  const createdTasks = [];
  const createdAlerts = [];

  for (const rule of rules) {
    const minRank = SEVERITY_RANK[rule.min_severity] ?? 0;
    if (eventRank < minRank) continue;

    const isDemo = Boolean(event.is_demo);
    const hospitalId = event.hospital_id || (await ensureDefaultHospital())._id;
    const demoSlaMs = (Number(process.env.DEMO_SLA_SECONDS) || 15) * 1000;
    const deadlineAt = new Date(
      Date.now() + (isDemo ? demoSlaMs : (rule.sla_minutes || 15) * 60 * 1000)
    );
    const staff = await assignResponsibleStaff({
      hospitalId,
      assignedRole: rule.assigned_role,
      preferredId: event.payload?.assigned_to_id || null,
      preferredName: event.payload?.assigned_to_name || null,
    });

    let alertDoc = null;
    if (rule.action_type === "create_alert" || rule.action_type === "create_task_and_alert") {
      const alertKey = `alert:${rule.rule_code}:${event._id}`;
      alertDoc = await ErAlert.findOne({ idempotency_key: alertKey });
      if (!alertDoc && event.session_id) {
        alertDoc = await ErAlert.create({
          session_id: event.session_id,
          hospital_id: hospitalId,
          alert_type: event.severity === "critical" ? "critical" : rule.alert_type || "escalation",
          message: event.description || event.title,
          source_module: event.source_module === "discharge" ? "discharge" : "careloop",
          review_status: "pending_review",
          acknowledged: false,
          assigned_to_id: staff.id,
          assigned_to_name: staff.name,
          response_deadline_at: deadlineAt,
          escalation_level: 0,
          escalated_to_role: rule.escalate_to_role || "doctor",
          care_event_id: event._id,
          idempotency_key: alertKey,
          is_demo: isDemo,
        });
        createdAlerts.push(alertDoc);
        await notifyHospitalNurses(
          hospitalId,
          event.severity === "critical" ? "CareLoop Critical Alert" : "CareLoop Review Alert",
          alertDoc.message,
          { type: "careloop_alert", alertId: alertDoc._id, sessionId: event.session_id }
        );
      }
    }

    if (rule.action_type === "create_task" || rule.action_type === "create_task_and_alert") {
      const taskKey = `task:${rule.rule_code}:${event._id}`;
      let taskDoc = await CareTask.findOne({ idempotency_key: taskKey });
      if (!taskDoc) {
        taskDoc = await CareTask.create({
          hospital_id: hospitalId,
          patient_id: event.patient_id,
          session_id: event.session_id,
          consultation_id: event.consultation_id,
          title: event.payload?.taskTitle || rule.task_title || event.title,
          description: event.description || "",
          task_type: rule.task_type || "general",
          priority: mapTaskPriority(event.severity),
          status: "pending",
          assigned_role: rule.assigned_role || "nurse",
          assigned_to_id: staff.id,
          assigned_to_name: staff.name,
          due_at: deadlineAt,
          escalated_to_role: rule.escalate_to_role || "doctor",
          rule_code: rule.rule_code,
          triggered_by_event_id: event._id,
          linked_alert_id: alertDoc?._id || null,
          idempotency_key: taskKey,
          is_demo: isDemo,
        });
        if (alertDoc && !alertDoc.care_task_id) {
          await ErAlert.updateOne({ _id: alertDoc._id }, { $set: { care_task_id: taskDoc._id } });
        }
        createdTasks.push(taskDoc);
      }
    }
  }

  return { createdTasks, createdAlerts };
}

/**
 * Ingests a normalized CareLoop event idempotently, writes audit history,
 * evaluates clinician-approved workflow rules with transient retry handling.
 */
async function recordCareEvent({
  hospitalId = null,
  patientId = null,
  sessionId = null,
  consultationId = null,
  eventType,
  sourceModule = "system",
  actorId = null,
  actorRole = "system",
  title,
  description = "",
  severity = "info",
  payload = {},
  idempotencyKey = null,
  isDemo = false,
}) {
  if (!eventType || !title) {
    throw new Error("eventType and title are required for CareEvent");
  }

  if (idempotencyKey) {
    const existing = await CareEvent.findOne({ idempotency_key: String(idempotencyKey) }).lean();
    if (existing) {
      return { event: existing, duplicate: true, createdTasks: [], createdAlerts: [] };
    }
  }

  const resolvedHospital = hospitalId || (await ensureDefaultHospital())._id;
  const safeSeverity = ["info", "low", "medium", "high", "critical"].includes(severity)
    ? severity
    : "info";

  let auditDoc = null;
  try {
    auditDoc = await AuditLog.create({
      actorId: actorId ? String(actorId) : null,
      actorRole,
      action: `CARELOOP_${String(eventType).toUpperCase()}`,
      resourceType: "CareEvent",
      patientId: patientId ? String(patientId) : null,
      metadata: {
        sourceModule,
        severity: safeSeverity,
        sessionId: sessionId ? String(sessionId) : null,
      },
    });
  } catch (err) {
    console.error("[CareLoop] Audit pre-log failed:", err.message);
  }

  let eventDoc;
  try {
    eventDoc = await CareEvent.create({
      hospital_id: resolvedHospital,
      patient_id: patientId || null,
      session_id: sessionId || null,
      consultation_id: consultationId || null,
      event_type: String(eventType).trim(),
      source_module: sourceModule,
      actor_id: actorId ? String(actorId) : null,
      actor_role: actorRole,
      title: String(title).trim(),
      description: String(description || "").trim(),
      severity: safeSeverity,
      payload,
      status: "recorded",
      ...(idempotencyKey ? { idempotency_key: String(idempotencyKey) } : {}),
      audit_log_id: auditDoc?._id || null,
      is_demo: Boolean(isDemo),
    });
  } catch (createErr) {
    if (createErr?.code === 11000 && idempotencyKey) {
      const existing = await CareEvent.findOne({ idempotency_key: String(idempotencyKey) }).lean();
      return { event: existing, duplicate: true, createdTasks: [], createdAlerts: [] };
    }
    throw createErr;
  }

  let outcome = { createdTasks: [], createdAlerts: [] };
  let lastErr = null;
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      outcome = await applyRulesForEvent(eventDoc);
      await CareEvent.updateOne(
        { _id: eventDoc._id },
        { $set: { status: "processed", retries: attempt, last_error: "" } }
      );
      lastErr = null;
      break;
    } catch (ruleErr) {
      lastErr = ruleErr;
      await new Promise((r) => setTimeout(r, 150));
    }
  }
  if (lastErr) {
    await CareEvent.updateOne(
      { _id: eventDoc._id },
      { $set: { status: "failed", retries: 2, last_error: lastErr.message } }
    );
    console.error("[CareLoop] Rule processing failed:", lastErr.message);
  }

  return { event: eventDoc, duplicate: false, ...outcome };
}

/**
 * Checks overdue alerts and tasks against configured SLA deadlines and triggers
 * deduplicated escalations without spawning duplicate alert records.
 */
async function runCareLoopEscalations() {
  const now = new Date();
  let escalatedAlerts = 0;
  let escalatedTasks = 0;

  const dueAlerts = await ErAlert.find({
    review_status: "pending_review",
    response_deadline_at: { $ne: null, $lt: now },
    escalation_level: { $lt: 2 },
  }).lean();

  for (const a of dueAlerts) {
    const nextDeadline = new Date(
      now.getTime() + (a.is_demo ? (Number(process.env.DEMO_SLA_SECONDS) || 15) * 1000 : 10 * 60 * 1000)
    );
    const updated = await ErAlert.findOneAndUpdate(
      {
        _id: a._id,
        review_status: "pending_review",
        escalation_level: a.escalation_level,
      },
      {
        $set: {
          escalation_level: (a.escalation_level || 0) + 1,
          escalated_at: now,
          escalated_to_role: a.escalated_to_role || "doctor",
          response_deadline_at: nextDeadline,
        },
      },
      { returnDocument: "after" }
    );

    if (!updated) continue;
    escalatedAlerts += 1;

    const session = a.session_id ? await ErSession.findById(a.session_id).lean() : null;
    await recordCareEvent({
      hospitalId: a.hospital_id,
      patientId: session?.patient_id || null,
      sessionId: a.session_id,
      eventType: "alert_escalated",
      sourceModule: "commander",
      actorRole: "system",
      title: `SLA Escalation Level ${updated.escalation_level}`,
      description: `Unacknowledged alert escalated to ${updated.escalated_to_role}: ${updated.message}`,
      severity: "critical",
      payload: { alertId: String(updated._id), escalationLevel: updated.escalation_level },
      idempotencyKey: `sla-alert:${updated._id}:lvl:${updated.escalation_level}`,
      isDemo: Boolean(a.is_demo),
    });

    await notifyHospitalNurses(
      a.hospital_id,
      `SLA Escalation (Level ${updated.escalation_level})`,
      updated.message,
      { type: "alert_escalation", alertId: updated._id, sessionId: a.session_id }
    );
  }

  const dueTasks = await CareTask.find({
    status: { $in: ["pending", "acknowledged", "in_progress"] },
    due_at: { $ne: null, $lt: now },
    escalation_level: { $lt: 2 },
  }).lean();

  for (const t of dueTasks) {
    const updatedTask = await CareTask.findOneAndUpdate(
      {
        _id: t._id,
        status: { $in: ["pending", "acknowledged", "in_progress"] },
        escalation_level: t.escalation_level,
      },
      {
        $set: {
          status: "escalated",
          escalation_level: (t.escalation_level || 0) + 1,
          last_escalated_at: now,
          due_at: new Date(now.getTime() + 15 * 60 * 1000),
        },
      },
      { returnDocument: "after" }
    );
    if (!updatedTask) continue;
    escalatedTasks += 1;

    await recordCareEvent({
      hospitalId: t.hospital_id,
      patientId: t.patient_id,
      sessionId: t.session_id,
      consultationId: t.consultation_id,
      eventType: "task_overdue",
      sourceModule: "commander",
      actorRole: "system",
      title: `Overdue Care Task: ${t.title}`,
      description: `Assigned to ${t.assigned_to_name || t.assigned_role}; escalated level ${updatedTask.escalation_level}.`,
      severity: t.priority === "critical" ? "critical" : "high",
      payload: { taskId: String(t._id), escalationLevel: updatedTask.escalation_level },
      idempotencyKey: `sla-task:${t._id}:lvl:${updatedTask.escalation_level}`,
      isDemo: Boolean(t.is_demo),
    });
  }

  return { escalatedAlerts, escalatedTasks };
}

module.exports = {
  ensureDefaultWorkflowRules,
  recordCareEvent,
  runCareLoopEscalations,
  assignResponsibleStaff,
};
