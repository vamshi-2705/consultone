const express = require("express");
const mongoose = require("mongoose");
const CareEvent = require("../model/careEventModel");
const CareTask = require("../model/careTaskModel");
const WorkflowRule = require("../model/workflowRuleModel");
const ErAlert = require("../model/erAlertModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");
const { requireAnyRole } = require("../middlewares/anyAuth");
const {
  recordCareEvent,
  runCareLoopEscalations,
} = require("../services/careLoopService");
const { demoFilter } = require("../services/demoIsolation");

const router = express.Router();

function isClinicalStaff(role) {
  return ["nurse", "doctor", "admin"].includes(role);
}

// ─── 1. CareLoop Event Stream ─────────────────────────────────────────────────

router.get("/events", requireAnyRole, async (req, res) => {
  try {
    const query = { ...demoFilter(req.auth.isDemo) };
    if (req.auth.role === "patient") {
      if (req.query.patientId && String(req.query.patientId) !== String(req.auth.id)) {
        return res.status(403).json({ error: "Patients may only access their own CareLoop events" });
      }
      query.patient_id = req.auth.id;
    } else if (!isClinicalStaff(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff or owning patient access required" });
    } else if (req.query.patientId && mongoose.Types.ObjectId.isValid(req.query.patientId)) {
      query.patient_id = req.query.patientId;
    }

    if (req.query.sessionId && mongoose.Types.ObjectId.isValid(req.query.sessionId)) {
      query.session_id = req.query.sessionId;
    }
    if (req.query.eventType) {
      query.event_type = String(req.query.eventType);
    }

    const events = await CareEvent.find(query)
      .sort({ createdAt: -1 })
      .limit(Math.min(100, Number(req.query.limit) || 50))
      .lean();

    return res.json({ events });
  } catch (err) {
    console.error("CareLoop events fetch error:", err.message);
    return res.status(500).json({ error: "Failed to load CareLoop events" });
  }
});

router.post("/events", requireAnyRole, async (req, res) => {
  try {
    const {
      patientId = null,
      sessionId = null,
      consultationId = null,
      eventType,
      sourceModule = "nurse_station",
      title,
      description = "",
      severity = "info",
      payload = {},
      idempotencyKey = null,
    } = req.body;

    if (!eventType || !title) {
      return res.status(400).json({ error: "eventType and title are required" });
    }

    if (req.auth.role === "family") {
      return res.status(403).json({ error: "Family members cannot create CareLoop events directly" });
    }

    const resolvedPatientId =
      req.auth.role === "patient" ? req.auth.id : patientId;

    if (
      req.auth.role === "patient" &&
      patientId &&
      String(patientId) !== String(req.auth.id)
    ) {
      return res.status(403).json({ error: "Patients can only submit events for themselves" });
    }

    const hospital = await ensureDefaultHospital();
    const result = await recordCareEvent({
      hospitalId: req.auth.hospitalId || hospital._id,
      patientId: resolvedPatientId,
      sessionId,
      consultationId,
      eventType,
      sourceModule,
      actorId: req.auth.id,
      actorRole: req.auth.role,
      title,
      description,
      severity,
      payload,
      idempotencyKey,
      isDemo: Boolean(req.auth.isDemo),
    });

    return res.status(result.duplicate ? 200 : 201).json(result);
  } catch (err) {
    console.error("CareLoop event ingest error:", err.message);
    return res.status(500).json({ error: "Failed to record CareLoop event" });
  }
});

// ─── 2. CareLoop Staff Task Queue & Lifecycle ────────────────────────────────

router.get("/tasks", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicalStaff(req.auth.role)) {
      return res.status(403).json({ error: "Staff role required for operational tasks" });
    }

    const hospital = await ensureDefaultHospital();
    const query = {
      hospital_id: req.auth.hospitalId || hospital._id,
      ...demoFilter(req.auth.isDemo),
    };
    if (req.query.status) {
      query.status = String(req.query.status);
    }
    if (req.query.assignedToMe === "true") {
      query.assigned_to_id = req.auth.id;
    }

    const tasks = await CareTask.find(query)
      .populate("patient_id", "name phoneNo")
      .populate("session_id", "patient_name checkInCode severity queue_position")
      .sort({ status: 1, due_at: 1, createdAt: -1 })
      .limit(80)
      .lean();

    const now = Date.now();
    const enriched = tasks.map((t) => ({
      ...t,
      is_overdue: Boolean(
        t.due_at &&
          !["completed", "cancelled"].includes(t.status) &&
          new Date(t.due_at).getTime() < now
      ),
    }));

    return res.json({ tasks: enriched });
  } catch (err) {
    console.error("CareLoop tasks error:", err.message);
    return res.status(500).json({ error: "Failed to load CareLoop tasks" });
  }
});

router.post("/tasks/:id/acknowledge", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicalStaff(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff access required" });
    }
    const task = await CareTask.findById(req.params.id);
    if (!task) return res.status(404).json({ error: "Care task not found" });

    task.status = "acknowledged";
    task.acknowledged_at = new Date();
    task.acknowledged_by_id = req.auth.id;
    task.acknowledged_by_name = req.auth.name || req.auth.role;
    await task.save();

    if (task.linked_alert_id) {
      await ErAlert.updateOne(
        { _id: task.linked_alert_id, review_status: "pending_review" },
        {
          $set: {
            review_status: "acknowledged",
            acknowledged: true,
            reviewed_by_id: req.auth.id,
            reviewed_by_role: req.auth.role,
            reviewed_by_name: req.auth.name || req.auth.role,
            reviewed_at: new Date(),
          },
        }
      );
    }

    await recordCareEvent({
      hospitalId: task.hospital_id,
      patientId: task.patient_id,
      sessionId: task.session_id,
      consultationId: task.consultation_id,
      eventType: "task_acknowledged",
      sourceModule: "commander",
      actorId: req.auth.id,
      actorRole: req.auth.role,
      title: `Task Acknowledged: ${task.title}`,
      description: `Acknowledged by ${task.acknowledged_by_name}`,
      severity: "info",
      payload: { taskId: String(task._id) },
      isDemo: Boolean(task.is_demo || req.auth.isDemo),
    });

    return res.json({ task });
  } catch (err) {
    return res.status(500).json({ error: "Failed to acknowledge task" });
  }
});

router.post("/tasks/:id/complete", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicalStaff(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff access required" });
    }
    const task = await CareTask.findById(req.params.id);
    if (!task) return res.status(404).json({ error: "Care task not found" });

    const resolutionNotes = String(req.body?.resolutionNotes || "").trim();
    task.status = "completed";
    task.completed_at = new Date();
    task.completed_by_id = req.auth.id;
    task.resolution_notes = resolutionNotes || "Completed by staff";
    await task.save();

    if (task.linked_alert_id) {
      await ErAlert.updateOne(
        { _id: task.linked_alert_id },
        {
          $set: {
            review_status: "resolved",
            acknowledged: true,
            reviewed_by_id: req.auth.id,
            reviewed_by_role: req.auth.role,
            reviewed_by_name: req.auth.name || req.auth.role,
            resolution_notes: task.resolution_notes,
            reviewed_at: new Date(),
          },
        }
      );
    }

    await recordCareEvent({
      hospitalId: task.hospital_id,
      patientId: task.patient_id,
      sessionId: task.session_id,
      consultationId: task.consultation_id,
      eventType: "task_completed",
      sourceModule: "commander",
      actorId: req.auth.id,
      actorRole: req.auth.role,
      title: `Task Completed: ${task.title}`,
      description: task.resolution_notes,
      severity: "info",
      payload: { taskId: String(task._id) },
      isDemo: Boolean(task.is_demo || req.auth.isDemo),
    });

    return res.json({ task });
  } catch (err) {
    return res.status(500).json({ error: "Failed to complete task" });
  }
});

// ─── 3. Unified Alerts & SLA Escalation Runner ───────────────────────────────

router.get("/alerts", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicalStaff(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff access required" });
    }
    const hospital = await ensureDefaultHospital();
    const filter = {
      hospital_id: req.auth.hospitalId || hospital._id,
      ...demoFilter(req.auth.isDemo),
    };
    if (req.query.status) {
      filter.review_status = String(req.query.status);
    }
    const alerts = await ErAlert.find(filter)
      .populate("session_id", "patient_name checkInCode severity queue_position department")
      .sort({ createdAt: -1 })
      .limit(80)
      .lean();

    return res.json({ alerts });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load alerts" });
  }
});

router.post("/escalations/run", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicalStaff(req.auth.role)) {
      return res.status(403).json({ error: "Staff privileges required" });
    }
    const summary = await runCareLoopEscalations();
    return res.json({ ok: true, ...summary });
  } catch (err) {
    return res.status(500).json({ error: "Failed to run escalation check" });
  }
});

// ─── 4. Clinician-Approved Workflow Rules ────────────────────────────────────

router.get("/rules", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicalStaff(req.auth.role)) {
      return res.status(403).json({ error: "Staff privileges required" });
    }
    const rules = await WorkflowRule.find().sort({ rule_code: 1 }).lean();
    return res.json({ rules });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load workflow rules" });
  }
});

router.put("/rules/:code", requireAnyRole, async (req, res) => {
  try {
    if (!["doctor", "admin"].includes(req.auth.role)) {
      return res.status(403).json({ error: "Doctor or Hospital Admin approval required" });
    }
    const update = {};
    if (typeof req.body.is_active === "boolean") update.is_active = req.body.is_active;
    if (typeof req.body.sla_minutes === "number" && req.body.sla_minutes >= 1) {
      update.sla_minutes = req.body.sla_minutes;
    }
    if (typeof req.body.clinician_approved === "boolean") {
      update.clinician_approved = req.body.clinician_approved;
      update.approved_by = req.auth.name || req.auth.role;
    }

    const rule = await WorkflowRule.findOneAndUpdate(
      { rule_code: String(req.params.code).toUpperCase() },
      { $set: update },
      { returnDocument: "after" }
    );
    if (!rule) return res.status(404).json({ error: "Workflow rule not found" });
    return res.json({ rule });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update workflow rule" });
  }
});

module.exports = router;
