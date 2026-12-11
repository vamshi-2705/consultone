const ClinicalHandoff = require("../model/clinicalHandoffModel");
const CareEvent = require("../model/careEventModel");
const CareTask = require("../model/careTaskModel");
const ErAlert = require("../model/erAlertModel");
const ErSession = require("../model/erSessionModel");
const DischargePlan = require("../model/dischargePlanModel");
const { generateText, isAiConfigured } = require("./aiService");
const { recordCareEvent } = require("./careLoopService");
const { logAudit } = require("./auditService");
const { demoFilter } = require("./demoIsolation");

/**
 * Compiles structured shift handoff from real recorded CareEvents, Tasks, Alerts, and Care Plans.
 * Clearly labels AI prose drafts and always preserves structured deterministic evidence for staff review.
 */
async function generateStructuredHandoff({
  hospitalId,
  patientId = null,
  shiftLabel = "Shift Handover",
  department = "Hospital-Wide",
  actorId,
  actorRole,
  actorName = "Clinician",
  isDemo = false,
}) {
  const iso = demoFilter(isDemo);
  const since = new Date(Date.now() - 12 * 60 * 60 * 1000);
  const eventFilter = {
    hospital_id: hospitalId,
    createdAt: { $gte: since },
    ...iso,
    ...(patientId ? { patient_id: patientId } : {}),
  };
  const taskFilter = {
    hospital_id: hospitalId,
    status: { $in: ["pending", "acknowledged", "in_progress", "escalated"] },
    ...iso,
    ...(patientId ? { patient_id: patientId } : {}),
  };
  const alertFilter = {
    hospital_id: hospitalId,
    ...iso,
    ...(patientId ? {} : {}),
  };

  const [recentEvents, openTasks, activeAlerts, resolvedAlerts, activeSessions, carePlans] =
    await Promise.all([
      CareEvent.find(eventFilter).sort({ createdAt: -1 }).limit(30).lean(),
      CareTask.find(taskFilter).sort({ due_at: 1 }).limit(25).lean(),
      ErAlert.find({ ...alertFilter, review_status: { $in: ["pending_review", "acknowledged", "escalated_to_doctor"] } })
        .populate("session_id", "patient_name checkInCode severity")
        .sort({ createdAt: -1 })
        .limit(20)
        .lean(),
      ErAlert.find({ ...alertFilter, review_status: "resolved", createdAt: { $gte: since } })
        .sort({ reviewed_at: -1 })
        .limit(15)
        .lean(),
      ErSession.find({ hospital_id: hospitalId, status: "waiting", ...iso })
        .sort({ severity_score: -1 })
        .limit(20)
        .lean(),
      DischargePlan.find({ status: { $ne: "completed" }, ...iso, ...(patientId ? { patient_id: patientId } : {}) })
        .populate("patient_id", "name")
        .limit(15)
        .lean(),
    ]);

  const recentUpdates = recentEvents
    .slice(0, 10)
    .map((e) => `[${e.source_module.toUpperCase()}] ${e.title}: ${e.description || ""}`.trim());

  const recentObservations = recentEvents
    .filter((e) => ["nurse_observation", "nurse_observation_flagged", "er_condition_worsened"].includes(e.event_type))
    .slice(0, 8)
    .map((e) => `${e.title} — ${e.description}`);

  const pendingTasks = openTasks.map((t) => ({
    taskId: String(t._id),
    title: t.title,
    priority: t.priority,
    status: t.status,
    assignedTo: t.assigned_to_name || t.assigned_role,
    dueAt: t.due_at,
  }));

  const activeAlertList = activeAlerts.map((a) => ({
    alertId: String(a._id),
    alertType: a.alert_type,
    message: a.message,
    status: a.review_status,
    escalationLevel: a.escalation_level || 0,
    patientName: a.session_id?.patient_name || "Patient",
  }));

  const resolvedAlertList = resolvedAlerts.map((a) => ({
    alertId: String(a._id),
    message: a.message,
    resolvedBy: a.reviewed_by_name || a.reviewed_by_role || "Clinician",
    resolvedAt: a.reviewed_at,
  }));

  const carePlanNotes = carePlans.map(
    (p) => `${p.patient_id?.name || "Patient"} (${p.status}): ${p.diagnosis_summary}`
  );

  const outstandingActions = [
    ...activeAlertList.map((a) => `Review alert (${a.status}): ${a.message}`),
    ...pendingTasks.slice(0, 8).map((t) => `[${t.priority.toUpperCase()}] ${t.title} -> ${t.assignedTo}`),
  ];

  let summaryText = `[AI-GENERATED DRAFT — REQUIRES CLINICIAN VERIFICATION]\nShift: ${shiftLabel} (${department})\nWaiting Queue: ${activeSessions.length} patients | Pending Tasks: ${pendingTasks.length} | Active Alerts: ${activeAlertList.length} | Resolved Alerts (12h): ${resolvedAlertList.length}\n\nRECENT UPDATES:\n${recentUpdates.slice(0, 5).join("\n") || "- None logged"}\n\nOUTSTANDING ACTIONS:\n${outstandingActions.slice(0, 6).join("\n") || "- All tasks & alerts clear"}`;

  let aiSourceModel = "Deterministic CareLoop Compiler";
  if (isAiConfigured() && (recentUpdates.length || pendingTasks.length || activeAlertList.length)) {
    try {
      const aiPrompt = `Create a concise, factual shift handover briefing for incoming hospital clinicians using ONLY the verified database facts below.
Format with plain UPPERCASE headings: SHIFT OVERVIEW, ACTIVE ALERTS, PENDING TASKS, RECENT OBSERVATIONS, CARE PLANS.
Never invent vitals, lab results, or orders not listed below.

FACTS:
Waiting ER patients: ${activeSessions.length}
Recent Events: ${recentUpdates.join(" | ") || "None"}
Observations: ${recentObservations.join(" | ") || "None"}
Pending Tasks: ${pendingTasks.map((t) => `${t.title} (${t.priority}/${t.status})`).join(" | ") || "None"}
Active Alerts: ${activeAlertList.map((a) => `${a.alertType}: ${a.message}`).join(" | ") || "None"}
Resolved Alerts: ${resolvedAlertList.map((a) => a.message).join(" | ") || "None"}
Care Plans: ${carePlanNotes.join(" | ") || "None"}`;

      const aiDraft = await generateText(
        "You are a Clinical Shift Handoff Assistant. Write factual, clear handover summaries from hospital telemetry.",
        aiPrompt,
        [],
        { temperature: 0.2 }
      );
      if (aiDraft && aiDraft.trim()) {
        summaryText = `[AI-GENERATED DRAFT — REQUIRES CLINICIAN VERIFICATION]\n\n${aiDraft.trim()}`;
        aiSourceModel = "Gemini + CareLoop Compiler";
      }
    } catch (aiErr) {
      console.warn("[Handoff] AI prose generation failed, using deterministic handoff:", aiErr.message);
    }
  }

  const handoff = await ClinicalHandoff.create({
    hospital_id: hospitalId,
    patient_id: patientId || null,
    shift_label: shiftLabel,
    department,
    generated_by_id: String(actorId),
    generated_by_role: actorRole,
    generated_by_name: actorName,
    ai_generated: true,
    ai_source_model: aiSourceModel,
    structured_summary: {
      recent_updates: recentUpdates,
      pending_tasks: pendingTasks,
      active_alerts: activeAlertList,
      resolved_alerts: resolvedAlertList,
      recent_observations: recentObservations,
      outstanding_actions: outstandingActions,
      care_plan_notes: carePlanNotes,
    },
    summary_text: summaryText,
    status: "draft",
    is_demo: Boolean(isDemo),
  });

  await logAudit({
    actorId,
    actorRole,
    action: "CLINICAL_HANDOFF_GENERATED",
    resourceType: "ClinicalHandoff",
    resourceId: handoff._id,
    patientId,
    metadata: { shiftLabel, department, pendingTasks: pendingTasks.length, activeAlerts: activeAlertList.length },
  });

  if (patientId) {
    await recordCareEvent({
      hospitalId,
      patientId,
      eventType: "handoff_generated",
      sourceModule: "handoff",
      actorId,
      actorRole,
      title: `Clinical Handoff Drafted (${shiftLabel})`,
      description: `${actorName} generated shift handoff (pending clinician verification).`,
      severity: "info",
      payload: { handoffId: String(handoff._id) },
      isDemo: Boolean(isDemo),
    });
  }

  return handoff;
}

module.exports = { generateStructuredHandoff };
