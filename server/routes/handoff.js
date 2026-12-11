const express = require("express");
const ClinicalHandoff = require("../model/clinicalHandoffModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");
const { requireAnyRole } = require("../middlewares/anyAuth");
const { generateStructuredHandoff } = require("../services/handoffService");
const { recordCareEvent } = require("../services/careLoopService");
const { logAudit } = require("../services/auditService");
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

    const handoffs = await ClinicalHandoff.find(filter)
      .sort({ createdAt: -1 })
      .limit(30)
      .lean();
    return res.json({ handoffs });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load clinical handoffs" });
  }
});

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
