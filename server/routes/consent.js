const express = require("express");
const mongoose = require("mongoose");
const ConsentRecord = require("../model/consentRecordModel");
const FamilyCareLink = require("../model/familyCareLinkModel");
const AuditLog = require("../model/auditLogModel");
const { requireAnyRole } = require("../middlewares/anyAuth");
const { logAudit } = require("../services/auditService");
const { recordCareEvent } = require("../services/careLoopService");

const router = express.Router();

const VALID_TYPES = [
  "clinical_data_sharing",
  "ai_care_assistance",
  "family_care_access",
  "research_anonymized",
];

router.get("/", requireAnyRole, async (req, res) => {
  try {
    let targetPatientId = req.auth.id;
    const isStaff = ["nurse", "doctor", "admin"].includes(req.auth.role);
    if (isStaff) {
      targetPatientId = req.query.patientId;
      if (!targetPatientId || !mongoose.Types.ObjectId.isValid(targetPatientId)) {
        return res.status(400).json({ error: "Valid patientId query param required" });
      }
    } else if (req.auth.role !== "patient") {
      return res.status(403).json({
        error: "Only the owning patient or clinical staff may view consent audit records",
      });
    } else if (
      req.query.patientId &&
      String(req.query.patientId) !== String(req.auth.id)
    ) {
      return res.status(403).json({ error: "Patients may only view their own consent records" });
    }

    const [consents, familyLinks, accessLogs] = await Promise.all([
      ConsentRecord.find({ patient_id: targetPatientId }).sort({ updatedAt: -1 }).lean(),
      FamilyCareLink.find({ patient_id: targetPatientId })
        .populate("caregiver_patient_id", "name email")
        .populate("caregiver_family_id", "name email")
        .sort({ updatedAt: -1 })
        .lean(),
      AuditLog.find({ patientId: String(targetPatientId) })
        .sort({ createdAt: -1 })
        .limit(40)
        .lean(),
    ]);

    return res.json({ consents, familyLinks, accessLogs });
  } catch (err) {
    console.error("Consent fetch error:", err.message);
    return res.status(500).json({ error: "Failed to load consent & access history" });
  }
});

router.post("/", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "patient") {
      return res.status(403).json({ error: "Only the patient can grant or revoke their consent" });
    }

    const {
      consent_type,
      granted = true,
      grantee_role = "staff",
      grantee_user_id = null,
      scope = ["status", "timeline"],
      notes = "",
    } = req.body;

    if (!VALID_TYPES.includes(consent_type)) {
      return res.status(400).json({ error: "Invalid consent_type" });
    }

    const now = new Date();
    const record = await ConsentRecord.findOneAndUpdate(
      {
        patient_id: req.auth.id,
        consent_type,
        grantee_user_id: grantee_user_id ? String(grantee_user_id) : null,
      },
      {
        $set: {
          granted: Boolean(granted),
          grantee_role,
          scope: Array.isArray(scope) ? scope : ["status", "timeline"],
          notes: String(notes || "").trim(),
          ...(granted ? { granted_at: now, revoked_at: null } : { revoked_at: now }),
          updated_by_id: req.auth.id,
          updated_by_role: "patient",
        },
      },
      { upsert: true, returnDocument: "after" }
    );

    if (consent_type === "family_care_access" && !granted) {
      const linkFilter = grantee_user_id
        ? {
            patient_id: req.auth.id,
            status: { $ne: "revoked" },
            $or: [
              { caregiver_patient_id: grantee_user_id },
              { caregiver_family_id: grantee_user_id },
            ],
          }
        : {
            patient_id: req.auth.id,
            status: { $ne: "revoked" },
          };
      await FamilyCareLink.updateMany(linkFilter, {
        $set: { status: "revoked", patient_approved: false, revoked_at: now },
      });
    }

    await logAudit({
      actorId: req.auth.id,
      actorRole: "patient",
      action: granted ? "CONSENT_GRANTED" : "CONSENT_REVOKED",
      resourceType: "ConsentRecord",
      resourceId: record._id,
      patientId: req.auth.id,
      metadata: { consent_type, granted: Boolean(granted) },
    });

    await recordCareEvent({
      patientId: req.auth.id,
      eventType: "consent_updated",
      sourceModule: "consent",
      actorId: req.auth.id,
      actorRole: "patient",
      title: `Consent ${granted ? "Granted" : "Revoked"}: ${consent_type.replace(/_/g, " ")}`,
      description: notes || `Patient updated ${consent_type} consent.`,
      severity: "info",
      payload: { consent_type, granted: Boolean(granted) },
    });

    return res.json({ consent: record });
  } catch (err) {
    console.error("Consent update error:", err.message);
    return res.status(500).json({ error: "Failed to save consent preference" });
  }
});

router.post("/revoke/:id", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "patient") {
      return res.status(403).json({ error: "Only the patient can revoke consent" });
    }
    const existing = await ConsentRecord.findOne({
      _id: req.params.id,
      patient_id: req.auth.id,
    });
    if (!existing) {
      return res.status(404).json({ error: "Consent record not found" });
    }

    existing.granted = false;
    existing.revoked_at = new Date();
    existing.updated_by_id = req.auth.id;
    await existing.save();

    if (existing.consent_type === "family_care_access") {
      const linkFilter = existing.grantee_user_id
        ? {
            patient_id: req.auth.id,
            status: { $ne: "revoked" },
            $or: [
              { caregiver_patient_id: existing.grantee_user_id },
              { caregiver_family_id: existing.grantee_user_id },
            ],
          }
        : {
            patient_id: req.auth.id,
            status: { $ne: "revoked" },
          };
      await FamilyCareLink.updateMany(linkFilter, {
        $set: { status: "revoked", patient_approved: false, revoked_at: existing.revoked_at },
      });
    }

    await logAudit({
      actorId: req.auth.id,
      actorRole: "patient",
      action: "CONSENT_REVOKED",
      resourceType: "ConsentRecord",
      resourceId: existing._id,
      patientId: req.auth.id,
      metadata: { consent_type: existing.consent_type },
    });

    return res.json({ consent: existing });
  } catch (err) {
    return res.status(500).json({ error: "Failed to revoke consent" });
  }
});

module.exports = router;
