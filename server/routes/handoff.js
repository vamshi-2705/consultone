const express = require("express");
const mongoose = require("mongoose");
const ClinicalHandoff = require("../model/clinicalHandoffModel");
const Patient = require("../model/patientModel");
const { DoctorModel } = require("../model/doctorModel");
const { NurseModel } = require("../model/nurseModel");
const MedicalReport = require("../model/medicalReportModel");
const NursingRecord = require("../model/nursingRecordModel");
const CareTask = require("../model/careTaskModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");
const { requireAnyRole } = require("../middlewares/anyAuth");
const { generateStructuredHandoff } = require("../services/handoffService");
const { generateText, isAiConfigured } = require("../services/aiService");
const { recordCareEvent } = require("../services/careLoopService");
const { logAudit } = require("../services/auditService");
const {
  isAssignedPrimaryNurse,
  sendDirectUserNotification,
} = require("../services/careAssignmentService");
const { notifyAuthorizedFamily } = require("../services/familyCareService");
const { demoFilter } = require("../services/demoIsolation");

const router = express.Router();

function isClinicianOrAdmin(role) {
  return ["nurse", "doctor", "admin"].includes(role);
}

router.get("/", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicianOrAdmin(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff privileges required" });
    }
    const hospital = await ensureDefaultHospital();
    const filter = {
      hospital_id: req.auth.hospitalId || hospital._id,
      ...demoFilter(req.auth.isDemo),
    };
    if (req.query.patientId) filter.patient_id = req.query.patientId;

    // Doctors only see shift handoffs or nurse-to-doctor handoffs specifically targeted to them
    if (req.auth.role === "doctor") {
      filter.$or = [
        { handoff_type: { $ne: "nurse_to_doctor" } },
        { target_doctor_id: req.auth.id },
      ];
    } else if (req.auth.role === "nurse") {
      filter.$or = [
        { handoff_type: { $ne: "nurse_to_doctor" } },
        { from_nurse_id: req.auth.id },
      ];
    }

    const handoffs = await ClinicalHandoff.find(filter)
      .populate("patient_id", "name phoneNo")
      .populate("target_doctor_id", "name speciality")
      .populate("from_nurse_id", "name")
      .sort({ createdAt: -1 })
      .limit(40)
      .lean();
    return res.json({ handoffs });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load clinical handoffs" });
  }
});

// ─── Nurse-to-Doctor Targeted Handoffs ────────────────────────────────────────

router.post("/doctor-handoff", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "nurse") {
      return res.status(403).json({
        error: "Only the patient's assigned primary nurse may submit a nurse-to-doctor handoff",
      });
    }

    const {
      patientId,
      targetDoctorId,
      attachedReportIds = [],
      attachedRecordIds = [],
      observationsSummary = "",
      pendingConcerns = "",
      handoffSummary = "",
      includeAiDraft = false,
      shiftLabel = "Nurse-to-Doctor Clinical Handoff",
      department = "Primary Nursing",
    } = req.body || {};

    if (!mongoose.Types.ObjectId.isValid(patientId) || !mongoose.Types.ObjectId.isValid(targetDoctorId)) {
      return res.status(400).json({ error: "Valid patientId and targetDoctorId are required" });
    }

    const activeAssign = await isAssignedPrimaryNurse(req.auth.id, patientId);
    if (!activeAssign) {
      return res.status(403).json({
        error: "Only the currently assigned primary nurse for this patient can submit a doctor handoff",
      });
    }

    const [patient, nurseDoc, doctorDoc] = await Promise.all([
      Patient.findById(patientId).select("_id name is_demo").lean(),
      NurseModel.findById(req.auth.id).select("_id name hospital_id is_demo").lean(),
      DoctorModel.findById(targetDoctorId)
        .select("_id name speciality isVerified is_demo fcmToken")
        .lean(),
    ]);

    if (!patient) return res.status(404).json({ error: "Patient not found" });
    if (!doctorDoc || !doctorDoc.isVerified) {
      return res.status(404).json({ error: "Verified target doctor not found" });
    }
    if (Boolean(patient.is_demo) !== Boolean(doctorDoc.is_demo)) {
      return res.status(403).json({ error: "Cannot mix demo and live doctor handoffs" });
    }

    // Verify every attached report and nursing record belongs strictly to this patient (prevent IDOR)
    const validReportIds = Array.isArray(attachedReportIds)
      ? attachedReportIds.filter((id) => mongoose.Types.ObjectId.isValid(id))
      : [];
    const validRecordIds = Array.isArray(attachedRecordIds)
      ? attachedRecordIds.filter((id) => mongoose.Types.ObjectId.isValid(id))
      : [];

    const [reports, records] = await Promise.all([
      validReportIds.length
        ? MedicalReport.find({ _id: { $in: validReportIds }, patient_id: patientId }).lean()
        : [],
      validRecordIds.length
        ? NursingRecord.find({ _id: { $in: validRecordIds }, patient_id: patientId }).lean()
        : [],
    ]);

    if (reports.length !== validReportIds.length || records.length !== validRecordIds.length) {
      return res.status(403).json({
        error: "All attached reports and records must belong to the selected patient",
      });
    }

    const hospital = await ensureDefaultHospital();
    const hospitalId = nurseDoc?.hospital_id || hospital._id;

    let finalSummary = String(handoffSummary || "").trim();
    let aiUsed = false;
    let aiModelLabel = "Nurse-Authored Clinical Summary";
    const aiDisclaimer =
      "AI-generated handoff draft for care coordination only — NOT a confirmed medical diagnosis. Clinician verification required.";

    if (includeAiDraft && isAiConfigured()) {
      try {
        const prompt = `Summarize this nurse-to-doctor clinical handoff objectively for the receiving physician without issuing a medical diagnosis.
Patient: ${patient.name}
Observations: ${observationsSummary || "None"}
Pending Concerns: ${pendingConcerns || "None"}
Attached Nursing Records (${records.length}): ${records.map((r) => `${r.title}: ${r.notes}`).join(" | ") || "None"}
Attached Medical Reports (${reports.length}): ${reports.map((r) => `${r.title}: ${r.patient_summary}`).join(" | ") || "None"}`;
        const draft = await generateText(
          "You are a hospital care coordination assistant drafting a nurse-to-doctor handoff note.",
          prompt,
          [],
          { temperature: 0.2 }
        );
        if (draft && draft.trim()) {
          finalSummary = `[AI-GENERATED HANDOFF DRAFT — NOT A CONFIRMED MEDICAL DIAGNOSIS • REQUIRES PHYSICIAN REVIEW]\n\n${draft.trim()}${finalSummary ? `\n\nNurse Notes:\n${finalSummary}` : ""}`;
          aiUsed = true;
          aiModelLabel = "Gemini + Nurse Handoff Compiler";
        }
      } catch (aiErr) {
        console.warn("Nurse doctor-handoff AI fallback:", aiErr.message);
      }
    }

    if (!finalSummary) {
      finalSummary = [
        `Nurse Handoff for ${patient.name}`,
        observationsSummary ? `Observations: ${observationsSummary}` : null,
        pendingConcerns ? `Pending Concerns: ${pendingConcerns}` : null,
        `Attached Reports: ${reports.length} | Nursing Records: ${records.length}`,
      ]
        .filter(Boolean)
        .join("\n");
    }

    const handoff = await ClinicalHandoff.create({
      hospital_id: hospitalId,
      handoff_type: "nurse_to_doctor",
      patient_id: patient._id,
      from_nurse_id: nurseDoc._id,
      from_nurse_name: nurseDoc.name,
      target_doctor_id: doctorDoc._id,
      target_doctor_name: doctorDoc.name,
      attached_report_ids: reports.map((r) => r._id),
      attached_record_ids: records.map((r) => r._id),
      observations_summary: String(observationsSummary || "").trim(),
      pending_concerns: String(pendingConcerns || "").trim(),
      shift_label: String(shiftLabel).trim(),
      department: String(department).trim(),
      generated_by_id: String(nurseDoc._id),
      generated_by_role: "nurse",
      generated_by_name: nurseDoc.name,
      ai_generated: aiUsed,
      ai_source_model: aiModelLabel,
      ai_disclaimer: aiUsed ? aiDisclaimer : "",
      structured_summary: {
        recent_updates: reports.map((r) => `Report attached: ${r.title}`),
        recent_observations: records.map((r) => `${r.title}: ${r.notes}`),
        outstanding_actions: pendingConcerns ? [String(pendingConcerns).trim()] : [],
      },
      summary_text: finalSummary,
      status: "submitted",
      is_demo: Boolean(patient.is_demo),
    });

    const careTask = await CareTask.create({
      hospital_id: hospitalId,
      patient_id: patient._id,
      title: `Review Nurse Handoff: ${patient.name}`,
      description: pendingConcerns || observationsSummary || `Submitted by ${nurseDoc.name}`,
      task_type: "handoff_action",
      priority: pendingConcerns ? "high" : "medium",
      status: "pending",
      assigned_role: "doctor",
      assigned_to_id: String(doctorDoc._id),
      assigned_to_name: doctorDoc.name,
      due_at: new Date(Date.now() + 30 * 60 * 1000),
      is_demo: Boolean(patient.is_demo),
    });
    handoff.care_task_id = careTask._id;
    await handoff.save();

    await recordCareEvent({
      hospitalId,
      patientId: patient._id,
      eventType: "doctor_handoff_submitted",
      sourceModule: "handoff",
      actorId: String(nurseDoc._id),
      actorRole: "nurse",
      title: `Clinical Handoff Sent to Dr. ${doctorDoc.name}`,
      description:
        observationsSummary ||
        `${reports.length} report(s) and ${records.length} record(s) forwarded for physician review.`,
      severity: pendingConcerns ? "medium" : "info",
      payload: {
        handoffId: String(handoff._id),
        targetDoctorId: String(doctorDoc._id),
        reportCount: reports.length,
        recordCount: records.length,
      },
      isDemo: Boolean(patient.is_demo),
    });

    await sendDirectUserNotification({
      patientId: patient._id,
      recipientId: doctorDoc._id,
      fcmToken: doctorDoc.fcmToken,
      category: "handoff",
      title: `New Clinical Handoff: ${patient.name}`,
      body: `${nurseDoc.name} forwarded ${reports.length} report(s) & ${records.length} record(s).`,
      metadata: { handoffId: String(handoff._id) },
    });

    await logAudit({
      actorId: String(nurseDoc._id),
      actorRole: "nurse",
      action: "NURSE_DOCTOR_HANDOFF_SUBMITTED",
      resourceType: "ClinicalHandoff",
      resourceId: handoff._id,
      patientId: patient._id,
      metadata: {
        targetDoctorId: String(doctorDoc._id),
        reportsCount: reports.length,
        recordsCount: records.length,
        aiGenerated: aiUsed,
      },
    });

    const populated = await ClinicalHandoff.findById(handoff._id)
      .populate("patient_id", "name email phoneNo")
      .populate("target_doctor_id", "name speciality")
      .populate("attached_report_ids", "title category file_url patient_summary")
      .populate("attached_record_ids")
      .lean();

    return res.status(201).json({ handoff: populated, careTask });
  } catch (err) {
    console.error("Doctor handoff submit error:", err);
    return res.status(500).json({ error: "Failed to submit clinical handoff" });
  }
});

router.get("/doctor/inbox", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "doctor") {
      return res.status(403).json({ error: "Doctor privileges required" });
    }
    const handoffs = await ClinicalHandoff.find({
      handoff_type: "nurse_to_doctor",
      target_doctor_id: req.auth.id,
      ...demoFilter(req.auth.isDemo),
    })
      .populate("patient_id", "name email phoneNo")
      .populate("from_nurse_id", "name email")
      .populate("attached_report_ids", "title category file_url file_name patient_summary structured_metrics report_date")
      .populate("attached_record_ids")
      .sort({ createdAt: -1 })
      .limit(50)
      .lean();

    return res.json({ handoffs });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load doctor handoff inbox" });
  }
});

router.get("/nurse/sent", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "nurse") {
      return res.status(403).json({ error: "Nurse privileges required" });
    }
    const handoffs = await ClinicalHandoff.find({
      handoff_type: "nurse_to_doctor",
      from_nurse_id: req.auth.id,
      ...demoFilter(req.auth.isDemo),
    })
      .populate("patient_id", "name phoneNo")
      .populate("target_doctor_id", "name speciality")
      .populate("attached_report_ids", "title category file_url")
      .populate("attached_record_ids", "title record_type createdAt")
      .sort({ createdAt: -1 })
      .limit(50)
      .lean();

    return res.json({ handoffs });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load sent handoffs" });
  }
});

router.post("/:id/doctor-acknowledge", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "doctor") {
      return res.status(403).json({ error: "Only the receiving doctor can acknowledge this handoff" });
    }
    const handoff = await ClinicalHandoff.findById(req.params.id);
    if (!handoff) return res.status(404).json({ error: "Clinical handoff not found" });

    if (
      handoff.handoff_type === "nurse_to_doctor" &&
      String(handoff.target_doctor_id) !== String(req.auth.id)
    ) {
      return res.status(403).json({
        error: "Only the intended target doctor can acknowledge this handoff",
      });
    }

    const doctorDoc = await DoctorModel.findById(req.auth.id).select("name").lean();
    const docName = doctorDoc?.name || req.auth.name || "Doctor";
    const instructions = String(
      req.body?.clinicianInstructions || req.body?.notes || ""
    ).trim();

    handoff.status = "acknowledged";
    handoff.clinician_instructions = instructions;
    handoff.acknowledgement_notes = instructions;
    handoff.acknowledged_by_id = req.auth.id;
    handoff.acknowledged_by_name = docName;
    handoff.acknowledged_at = new Date();
    if (!handoff.verified_at) {
      handoff.verified_by_id = req.auth.id;
      handoff.verified_by_name = docName;
      handoff.verified_at = new Date();
    }
    await handoff.save();

    if (handoff.care_task_id) {
      await CareTask.findByIdAndUpdate(handoff.care_task_id, {
        $set: {
          status: "completed",
          completed_at: new Date(),
          completed_by_id: String(req.auth.id),
          resolution_notes: instructions || "Doctor reviewed and acknowledged handoff.",
        },
      });
    }

    if (handoff.patient_id) {
      await recordCareEvent({
        hospitalId: handoff.hospital_id,
        patientId: handoff.patient_id,
        eventType: "handoff_acknowledged",
        sourceModule: "handoff",
        actorId: req.auth.id,
        actorRole: "doctor",
        title: `Doctor Reviewed Handoff (${docName})`,
        description: instructions || "Doctor acknowledged clinical handoff and attached records.",
        severity: "info",
        payload: { handoffId: String(handoff._id) },
        isDemo: Boolean(handoff.is_demo),
      });

      if (handoff.from_nurse_id) {
        const nDoc = await NurseModel.findById(handoff.from_nurse_id).select("fcmToken").lean();
        await sendDirectUserNotification({
          patientId: handoff.patient_id,
          recipientId: handoff.from_nurse_id,
          fcmToken: nDoc?.fcmToken,
          category: "handoff",
          title: `Dr. ${docName} Acknowledged Handoff`,
          body: instructions || "Physician acknowledged your clinical handoff.",
          metadata: { handoffId: String(handoff._id) },
        });
      }

      await notifyAuthorizedFamily({
        patientId: handoff.patient_id,
        category: "handoff",
        title: `Doctor Reviewed Care Update`,
        body: `Dr. ${docName} reviewed your care records and added follow-up notes.`,
        includePatient: true,
      });
    }

    await logAudit({
      actorId: req.auth.id,
      actorRole: "doctor",
      action: "DOCTOR_HANDOFF_ACKNOWLEDGED",
      resourceType: "ClinicalHandoff",
      resourceId: handoff._id,
      patientId: handoff.patient_id,
    });

    const populated = await ClinicalHandoff.findById(handoff._id)
      .populate("patient_id", "name email phoneNo")
      .populate("from_nurse_id", "name")
      .populate("target_doctor_id", "name speciality")
      .populate("attached_report_ids", "title category file_url patient_summary")
      .populate("attached_record_ids")
      .lean();

    return res.json({ handoff: populated });
  } catch (err) {
    console.error("Doctor handoff ack error:", err);
    return res.status(500).json({ error: "Failed to acknowledge clinical handoff" });
  }
});

// ─── Legacy Shift Handoff Routes ──────────────────────────────────────────────

router.post("/generate", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicianOrAdmin(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff privileges required" });
    }
    const hospital = await ensureDefaultHospital();
    const handoff = await generateStructuredHandoff({
      hospitalId: req.auth.hospitalId || hospital._id,
      patientId: req.body?.patientId || null,
      shiftLabel: String(req.body?.shiftLabel || "Shift Handover").trim(),
      department: String(req.body?.department || "Hospital-Wide").trim(),
      actorId: req.auth.id,
      actorRole: req.auth.role,
      actorName: req.auth.name || req.auth.role,
      isDemo: Boolean(req.auth.isDemo),
    });
    return res.status(201).json({ handoff });
  } catch (err) {
    console.error("Handoff generation error:", err.message);
    return res.status(500).json({ error: "Failed to generate clinical handoff" });
  }
});

router.put("/:id/verify", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicianOrAdmin(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff privileges required" });
    }
    const handoff = await ClinicalHandoff.findById(req.params.id);
    if (!handoff) return res.status(404).json({ error: "Handoff not found" });

    if (
      req.auth.role === "doctor" &&
      handoff.handoff_type === "nurse_to_doctor" &&
      String(handoff.target_doctor_id) !== String(req.auth.id)
    ) {
      return res.status(403).json({ error: "Access denied for another doctor's handoff" });
    }

    const corrections = String(req.body?.corrections || "").trim();
    handoff.clinician_corrections = corrections;
    handoff.status = corrections ? "corrected" : "verified";
    handoff.verified_by_id = req.auth.id;
    handoff.verified_by_name = req.auth.name || req.auth.role;
    handoff.verified_at = new Date();
    await handoff.save();

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: corrections ? "CLINICAL_HANDOFF_CORRECTED" : "CLINICAL_HANDOFF_VERIFIED",
      resourceType: "ClinicalHandoff",
      resourceId: handoff._id,
      patientId: handoff.patient_id,
    });

    return res.json({ handoff });
  } catch (err) {
    return res.status(500).json({ error: "Failed to verify handoff" });
  }
});

router.post("/:id/acknowledge", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicianOrAdmin(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff privileges required" });
    }
    const handoff = await ClinicalHandoff.findById(req.params.id);
    if (!handoff) return res.status(404).json({ error: "Handoff not found" });

    if (
      req.auth.role === "doctor" &&
      handoff.handoff_type === "nurse_to_doctor" &&
      String(handoff.target_doctor_id) !== String(req.auth.id)
    ) {
      return res.status(403).json({ error: "Only the intended target doctor can acknowledge this handoff" });
    }

    handoff.status = "acknowledged";
    handoff.acknowledged_by_id = req.auth.id;
    handoff.acknowledged_by_name = req.auth.name || req.auth.role;
    handoff.acknowledged_at = new Date();
    handoff.acknowledgement_notes = String(req.body?.notes || "").trim();
    if (!handoff.verified_at) {
      handoff.verified_by_id = req.auth.id;
      handoff.verified_by_name = req.auth.name || req.auth.role;
      handoff.verified_at = new Date();
    }
    await handoff.save();

    if (handoff.patient_id) {
      await recordCareEvent({
        hospitalId: handoff.hospital_id,
        patientId: handoff.patient_id,
        eventType: "handoff_acknowledged",
        sourceModule: "handoff",
        actorId: req.auth.id,
        actorRole: req.auth.role,
        title: `Clinical Handoff Acknowledged (${handoff.shift_label})`,
        description: handoff.acknowledgement_notes || `Verified and acknowledged by ${handoff.acknowledged_by_name}`,
        severity: "info",
        payload: { handoffId: String(handoff._id) },
      });
    }

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "CLINICAL_HANDOFF_ACKNOWLEDGED",
      resourceType: "ClinicalHandoff",
      resourceId: handoff._id,
      patientId: handoff.patient_id,
    });

    return res.json({ handoff });
  } catch (err) {
    return res.status(500).json({ error: "Failed to acknowledge handoff" });
  }
});

module.exports = router;
