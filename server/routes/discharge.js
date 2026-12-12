const express = require("express");
const mongoose = require("mongoose");
const Patient = require("../model/patientModel");
const { DoctorModel } = require("../model/doctorModel");
const Consultation = require("../model/consultationModel");
const DischargePlan = require("../model/dischargePlanModel");
const DischargeCheckin = require("../model/dischargeCheckinModel");
const { requireAnyRole } = require("../middlewares/anyAuth");
const { logAudit } = require("../services/auditService");
const { notifyAuthorizedFamily } = require("../services/familyCareService");
const {
  assessPostDischargeCheckin,
  syncDischargeReminders,
} = require("../services/dischargeService");
const { recordCareEvent } = require("../services/careLoopService");
const { autoAssignPrimaryNurse } = require("../services/careAssignmentService");

const router = express.Router();

function isStaff(role) {
  return role === "nurse" || role === "doctor" || role === "admin";
}

// ─── Discharge Plan CRUD ──────────────────────────────────────────────────────

router.post("/plans", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "patient" && !isStaff(req.auth.role)) {
      return res.status(403).json({ error: "Patient or clinical staff access required" });
    }
    const {
      patientId: bodyPatientId,
      diagnosis_summary,
      follow_up_date = null,
      medications = [],
      warning_signs,
      check_in_frequency_hours = 24,
      doctorId = null,
    } = req.body;

    const targetPatientId =
      req.auth.role === "patient" ? req.auth.id : bodyPatientId;

    if (
      req.auth.role === "patient" &&
      bodyPatientId &&
      String(bodyPatientId) !== String(req.auth.id)
    ) {
      return res.status(403).json({
        error: "Patients can only create plans for their own account",
      });
    }
    if (!targetPatientId || !mongoose.Types.ObjectId.isValid(targetPatientId)) {
      return res.status(400).json({ error: "Valid patientId is required" });
    }
    if (!diagnosis_summary || !String(diagnosis_summary).trim()) {
      return res
        .status(400)
        .json({ error: "diagnosis_summary is required" });
    }

    const freq = Math.max(4, Number(check_in_frequency_hours) || 24);
    const parsedFollowUp = follow_up_date ? new Date(follow_up_date) : null;

    const plan = await DischargePlan.create({
      patient_id: targetPatientId,
      doctor_id:
        req.auth.role === "doctor" ? req.auth.id : doctorId || null,
      nurse_id: req.auth.role === "nurse" ? req.auth.id : null,
      diagnosis_summary: String(diagnosis_summary).trim(),
      follow_up_date:
        parsedFollowUp && !Number.isNaN(parsedFollowUp.getTime())
          ? parsedFollowUp
          : new Date(Date.now() + 7 * 24 * 60 * 60 * 1000),
      medications: Array.isArray(medications) ? medications : [],
      ...(Array.isArray(warning_signs) && warning_signs.length
        ? { warning_signs }
        : {}),
      check_in_frequency_hours: freq,
      next_checkin_due_at: new Date(Date.now() + freq * 60 * 60 * 1000),
    });

    await syncDischargeReminders({
      plan,
      createdById: req.auth.id,
      createdByRole: req.auth.role,
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "DISCHARGE_PLAN_CREATED",
      resourceType: "DischargePlan",
      resourceId: plan._id,
      patientId: targetPatientId,
    });

    const nurseAssignment = await autoAssignPrimaryNurse({
      patientId: targetPatientId,
      department: "Post-Discharge",
      triggerSource: "discharge",
      isDemo: Boolean(req.auth.isDemo),
    }).catch((e) => {
      console.warn("Discharge auto-assign warning:", e.message);
      return null;
    });

    return res.status(201).json({ plan, nurseAssignment });
  } catch (err) {
    console.error("Create discharge plan error:", err);
    return res
      .status(500)
      .json({ error: "Failed to create post-discharge plan" });
  }
});

router.get("/plans", requireAnyRole, async (req, res) => {
  try {
    const query = {};
    if (req.auth.role === "patient") {
      if (
        req.query.patientId &&
        String(req.query.patientId) !== String(req.auth.id)
      ) {
        return res.status(403).json({ error: "Access denied" });
      }
      query.patient_id = req.auth.id;
    } else if (!isStaff(req.auth.role)) {
      return res.status(403).json({ error: "Patient or clinical staff access required" });
    } else if (req.query.patientId) {
      query.patient_id = req.query.patientId;
    }

    if (req.query.status) {
      query.status = req.query.status;
    }

    const plans = await DischargePlan.find(query)
      .populate("patient_id", "name phoneNo email")
      .populate("doctor_id", "name speciality")
      .sort({ createdAt: -1 })
      .limit(50)
      .lean();

    return res.json({ plans });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load discharge plans" });
  }
});

router.get("/plans/:id", requireAnyRole, async (req, res) => {
  try {
    const plan = await DischargePlan.findById(req.params.id)
      .populate("patient_id", "name phoneNo email")
      .populate("doctor_id", "name speciality")
      .lean();
    if (!plan) {
      return res.status(404).json({ error: "Discharge plan not found" });
    }
    const ownerId = plan.patient_id?._id || plan.patient_id;
    if (!isStaff(req.auth.role) && !(req.auth.role === "patient" && String(ownerId) === String(req.auth.id))) {
      return res.status(403).json({ error: "Access denied" });
    }

    const checkins = await DischargeCheckin.find({ plan_id: plan._id })
      .sort({ createdAt: -1 })
      .limit(30)
      .lean();

    return res.json({ plan, checkins });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load discharge plan" });
  }
});

router.put("/plans/:id/complete", requireAnyRole, async (req, res) => {
  try {
    const plan = await DischargePlan.findById(req.params.id);
    if (!plan) {
      return res.status(404).json({ error: "Discharge plan not found" });
    }
    if (
      !isStaff(req.auth.role) &&
      !(req.auth.role === "patient" && String(plan.patient_id) === String(req.auth.id))
    ) {
      return res.status(403).json({ error: "Access denied" });
    }

    plan.status = "completed";
    await plan.save();
    return res.json({ plan });
  } catch (err) {
    return res.status(500).json({ error: "Failed to complete discharge plan" });
  }
});

// ─── Follow-Up Check-In & Patient-Reported Symptom Changes ────────────────────

router.post("/plans/:id/checkin", requireAnyRole, async (req, res) => {
  try {
    const plan = await DischargePlan.findById(req.params.id);
    if (!plan) {
      return res.status(404).json({ error: "Discharge plan not found" });
    }
    if (
      !isStaff(req.auth.role) &&
      !(req.auth.role === "patient" && String(plan.patient_id) === String(req.auth.id))
    ) {
      return res.status(403).json({ error: "Access denied" });
    }

    const {
      overall_feeling = "same",
      pain_score = 2,
      temperature_f = null,
      reported_changes = "",
      medication_adherence = "all_taken",
      medication_logs = [],
      requestEscalation = false,
      language = "en",
    } = req.body;

    const parsedPain = Math.min(10, Math.max(0, Number(pain_score) || 0));
    const parsedTemp =
      temperature_f !== null && temperature_f !== ""
        ? Number(temperature_f)
        : null;

    const assessment = await assessPostDischargeCheckin({
      plan,
      checkinInput: {
        overall_feeling,
        pain_score: parsedPain,
        temperature_f: Number.isFinite(parsedTemp) ? parsedTemp : null,
        reported_changes,
        medication_adherence,
        requestEscalation,
      },
      language,
    });

    const checkin = await DischargeCheckin.create({
      plan_id: plan._id,
      patient_id: plan.patient_id,
      overall_feeling: ["improving", "same", "worse"].includes(overall_feeling)
        ? overall_feeling
        : "same",
      pain_score: parsedPain,
      temperature_f: Number.isFinite(parsedTemp) ? parsedTemp : null,
      reported_changes: String(reported_changes || "").trim(),
      medication_adherence: ["all_taken", "missed_some", "none_taken"].includes(
        medication_adherence
      )
        ? medication_adherence
        : "all_taken",
      medication_logs: Array.isArray(medication_logs) ? medication_logs : [],
      ai_risk_level: assessment.ai_risk_level,
      ai_guidance: assessment.ai_guidance,
      escalation_triggered: assessment.should_escalate,
      escalation_status: assessment.should_escalate
        ? "pending_staff_review"
        : "none",
      escalation_reason: assessment.escalation_reason,
    });

    plan.last_checkin_at = new Date();
    plan.next_checkin_due_at = new Date(
      Date.now() + (plan.check_in_frequency_hours || 24) * 60 * 60 * 1000
    );
    if (assessment.should_escalate) {
      plan.status = "attention_needed";
    } else if (plan.status === "attention_needed") {
      plan.status = "active";
    }
    await plan.save();

    if (assessment.should_escalate) {
      await notifyAuthorizedFamily({
        patientId: plan.patient_id,
        category: "er_update",
        title: "Post-Discharge Escalation Alert",
        body: `${assessment.escalation_reason || "Symptom change reported"} — flagged for healthcare staff review.`,
      });
    }

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: assessment.should_escalate
        ? "DISCHARGE_CHECKIN_ESCALATED"
        : "DISCHARGE_CHECKIN_SUBMITTED",
      resourceType: "DischargeCheckin",
      resourceId: checkin._id,
      patientId: plan.patient_id,
      metadata: {
        risk: assessment.ai_risk_level,
        escalated: assessment.should_escalate,
      },
    });

    await recordCareEvent({
      patientId: plan.patient_id,
      eventType: assessment.should_escalate ? "discharge_warning_checkin" : "discharge_checkin",
      sourceModule: "discharge",
      actorId: req.auth.id,
      actorRole: req.auth.role,
      title: assessment.should_escalate ? "Post-Discharge Warning Escalated" : "Post-Discharge Follow-Up Check-In",
      description: assessment.should_escalate
        ? `${assessment.escalation_reason || "Symptom change"} — ${reported_changes || overall_feeling}`
        : `Feeling: ${overall_feeling}, Pain: ${parsedPain}/10`,
      severity: assessment.should_escalate ? "high" : "info",
      payload: { planId: String(plan._id), checkinId: String(checkin._id) },
      idempotencyKey: `discharge-checkin:${checkin._id}`,
    });

    return res.status(201).json({ checkin, plan });
  } catch (err) {
    console.error("Discharge check-in error:", err);
    return res.status(500).json({ error: "Failed to submit check-in" });
  }
});

// Quick Medication Dose Adherence Log
router.post("/plans/:id/medications/log", requireAnyRole, async (req, res) => {
  try {
    const plan = await DischargePlan.findById(req.params.id);
    if (!plan) {
      return res.status(404).json({ error: "Discharge plan not found" });
    }
    if (
      !isStaff(req.auth.role) &&
      !(req.auth.role === "patient" && String(plan.patient_id) === String(req.auth.id))
    ) {
      return res.status(403).json({ error: "Access denied" });
    }

    const { medication_name, taken = true, notes = "" } = req.body;
    if (!medication_name) {
      return res.status(400).json({ error: "medication_name is required" });
    }

    const entry = await DischargeCheckin.create({
      plan_id: plan._id,
      patient_id: plan.patient_id,
      overall_feeling: "same",
      pain_score: 0,
      reported_changes: `Medication dose logged: ${medication_name} (${taken ? "Taken" : "Skipped"})`,
      medication_adherence: taken ? "all_taken" : "missed_some",
      medication_logs: [
        {
          medication_name: String(medication_name).trim(),
          taken: Boolean(taken),
          taken_at: new Date(),
          notes: String(notes).trim(),
        },
      ],
      ai_risk_level: "low",
      ai_guidance: "Medication log recorded cleanly.",
    });

    return res.status(201).json({ checkin: entry });
  } catch (err) {
    return res.status(500).json({ error: "Failed to log medication dose" });
  }
});

// ─── Staff Escalation Queue & Clinician Escalation ────────────────────────────

router.get("/staff/escalations", requireAnyRole, async (req, res) => {
  try {
    if (!isStaff(req.auth.role)) {
      return res
        .status(403)
        .json({ error: "Healthcare staff access required" });
    }

    const [escalations, activePlans] = await Promise.all([
      DischargeCheckin.find({
        $or: [
          { escalation_triggered: true },
          { escalation_status: { $ne: "none" } },
        ],
      })
        .populate("patient_id", "name phoneNo")
        .populate("plan_id", "diagnosis_summary status doctor_id")
        .sort({ createdAt: -1 })
        .limit(40)
        .lean(),
      DischargePlan.find({ status: { $ne: "completed" } })
        .populate("patient_id", "name phoneNo")
        .sort({ updatedAt: -1 })
        .limit(40)
        .lean(),
    ]);

    return res.json({ escalations, activePlans });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load escalations" });
  }
});

router.post("/checkins/:checkinId/escalate", requireAnyRole, async (req, res) => {
  try {
    const checkin = await DischargeCheckin.findById(req.params.checkinId);
    if (!checkin) {
      return res.status(404).json({ error: "Check-in not found" });
    }

    const plan = await DischargePlan.findById(checkin.plan_id);
    if (!plan) {
      return res.status(404).json({ error: "Discharge plan not found" });
    }

    if (
      !isStaff(req.auth.role) &&
      !(req.auth.role === "patient" && String(checkin.patient_id) === String(req.auth.id))
    ) {
      return res.status(403).json({ error: "Access denied" });
    }

    const {
      action = "request_review", // request_review | acknowledge | escalate_to_doctor | resolve
      staffNotes = "",
      doctorId = null,
    } = req.body;

    if (
      ["acknowledge", "escalate_to_doctor", "resolve"].includes(action) &&
      !isStaff(req.auth.role)
    ) {
      return res
        .status(403)
        .json({ error: "Only healthcare staff can review or escalate to a doctor" });
    }

    let linkedConsult = null;
    if (action === "request_review") {
      checkin.escalation_triggered = true;
      checkin.escalation_status = "pending_staff_review";
      plan.status = "attention_needed";
    } else if (action === "acknowledge") {
      checkin.escalation_status = "acknowledged";
      checkin.reviewed_by_id = req.auth.id;
      checkin.reviewed_by_role = req.auth.role;
      checkin.staff_notes = String(staffNotes).trim();
    } else if (action === "resolve") {
      checkin.escalation_status = "resolved";
      checkin.reviewed_by_id = req.auth.id;
      checkin.reviewed_by_role = req.auth.role;
      checkin.staff_notes = String(staffNotes).trim();
      plan.status = "active";
    } else if (action === "escalate_to_doctor") {
      let targetDocId = doctorId || plan.doctor_id;
      if (!targetDocId) {
        const firstDoc = await DoctorModel.findOne({ isVerified: true })
          .select("_id")
          .lean();
        targetDocId = firstDoc?._id || null;
      }

      const patient = await Patient.findById(checkin.patient_id)
        .select("name phoneNo")
        .lean();

      if (targetDocId && patient) {
        linkedConsult = await Consultation.create({
          full_name: patient.name || "Post-Discharge Patient",
          age: "Adult",
          gender: "Not specified",
          contactNo: patient.phoneNo || "0000000000",
          Problem: `[Post-Discharge Escalation] ${plan.diagnosis_summary}: ${checkin.reported_changes || checkin.escalation_reason} (Pain: ${checkin.pain_score}/10${checkin.temperature_f ? `, Temp: ${checkin.temperature_f}F` : ""})`,
          life_style: staffNotes || "Post-discharge follow-up escalation",
          patient_id: checkin.patient_id,
          doctor_id: targetDocId,
          type: "emergency",
          status: "pending",
        });
        checkin.linked_consultation_id = linkedConsult._id;
      }

      checkin.escalation_triggered = true;
      checkin.escalation_status = "escalated_to_doctor";
      checkin.reviewed_by_id = req.auth.id;
      checkin.reviewed_by_role = req.auth.role;
      checkin.staff_notes = String(staffNotes).trim();
      plan.status = "escalated";

      await notifyAuthorizedFamily({
        patientId: checkin.patient_id,
        category: "consultation_update",
        title: "Escalated to Doctor Review",
        body: `Post-discharge symptoms for ${plan.diagnosis_summary} have been escalated to an on-call doctor.`,
      });
    }

    await checkin.save();
    await plan.save();

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: `DISCHARGE_ESCALATION_${action.toUpperCase()}`,
      resourceType: "DischargeCheckin",
      resourceId: checkin._id,
      patientId: checkin.patient_id,
      metadata: {
        linkedConsultationId: linkedConsult?._id || null,
      },
    });

    return res.json({
      checkin,
      plan,
      linkedConsultationId: linkedConsult?._id || null,
    });
  } catch (err) {
    console.error("Discharge escalation error:", err);
    return res.status(500).json({ error: "Failed to process escalation" });
  }
});

module.exports = router;
