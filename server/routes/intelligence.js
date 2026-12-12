const express = require("express");
const multer = require("multer");
const streamifier = require("streamifier");
const mongoose = require("mongoose");

const Patient = require("../model/patientModel");
const MedicalReport = require("../model/medicalReportModel");
const PatientMedicalProfile = require("../model/patientMedicalProfileModel");
const Consultation = require("../model/consultationModel");
const cloudinary = require("../configuration/cloudinary");

const { requireAnyRole } = require("../middlewares/anyAuth");
const { logAudit } = require("../services/auditService");
const { recordCareEvent } = require("../services/careLoopService");
const { verifyCareAccess } = require("../services/familyCareService");
const { demoFilter } = require("../services/demoIsolation");
const {
  extractMedicalReport,
  compareMedicalReports,
  generateConsultationSummary,
  buildPatientTimeline,
} = require("../services/healthIntelligenceService");
const { isAiConfigured } = require("../services/aiService");
const { resolveUploadMimeType, isGeminiInlineSupportedMime } = require("../services/fileMimeService");

const router = express.Router();

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 12 * 1024 * 1024 },
});

function uploadToCloudinary(buffer, folder) {
  return new Promise((resolve, reject) => {
    const stream = cloudinary.uploader.upload_stream(
      { folder, resource_type: "auto" },
      (error, result) => {
        if (result) resolve(result);
        else reject(error);
      }
    );
    streamifier.createReadStream(buffer).pipe(stream);
  });
}

function isClinicalStaff(role) {
  return ["nurse", "doctor", "admin"].includes(role);
}

function stripClinicalPrivateNotes(reportOrTimeline, isFamilyView) {
  if (!isFamilyView || !reportOrTimeline) return reportOrTimeline;
  if (Array.isArray(reportOrTimeline.timeline)) {
    return {
      ...reportOrTimeline,
      timeline: reportOrTimeline.timeline.map((ev) => {
        const md = { ...(ev.metadata || {}) };
        delete md.clinician_notes;
        delete md.nurse_notes;
        delete md.doctorFileUrl;
        return { ...ev, metadata: md };
      }),
    };
  }
  const copy = { ...reportOrTimeline };
  delete copy.clinician_notes;
  return copy;
}

async function resolveTargetPatientId(req, requiredFamilyPerm = "view_reports") {
  if (req.auth.role === "patient" || req.auth.role === "family") {
    const requested = req.params.patientId || req.query.patientId || req.body?.patientId;
    if (req.auth.role === "family") {
      if (!requested) {
        return { error: "patientId is required for family care access", status: 400 };
      }
      const access = await verifyCareAccess({
        actorId: req.auth.id,
        actorRole: "family",
        patientId: requested,
        requiredPermission: requiredFamilyPerm,
      });
      if (!access.allowed) {
        return { error: access.error || "Unauthorized family access", status: 403 };
      }
      return { patientId: String(requested), isFamilyView: true };
    }

    if (requested && String(requested) !== String(req.auth.id)) {
      const access = await verifyCareAccess({
        actorId: req.auth.id,
        actorRole: "patient",
        patientId: requested,
        requiredPermission: requiredFamilyPerm,
      });
      if (!access.allowed) {
        return { error: access.error || "Patients may only access their own health records", status: 403 };
      }
      return { patientId: String(requested), isFamilyView: true };
    }
    return { patientId: String(req.auth.id), isFamilyView: false };
  }

  if (!isClinicalStaff(req.auth.role)) {
    return { error: "Clinical staff role required", status: 403 };
  }

  const target = req.params.patientId || req.query.patientId || req.body?.patientId;
  if (!target) {
    return { error: "patientId is required for staff requests", status: 400 };
  }
  return { patientId: String(target), isFamilyView: false };
}

// ─── Staff Patient Search (Doctor / Nurse) ────────────────────────────────────

router.get("/patients", requireAnyRole, async (req, res) => {
  try {
    if (!isClinicalStaff(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff role required" });
    }
    const q = String(req.query.q || "").trim();
    const iso = demoFilter(req.auth.isDemo);
    const filter = q
      ? {
          ...iso,
          $or: [
            { name: { $regex: q, $options: "i" } },
            { email: { $regex: q, $options: "i" } },
            { phoneNo: { $regex: q, $options: "i" } },
          ],
        }
      : iso;

    const patients = await Patient.find(filter)
      .select("name email phoneNo createdAt")
      .sort({ updatedAt: -1 })
      .limit(30)
      .lean();

    return res.json({ patients });
  } catch (err) {
    console.error("Intelligence patient search error:", err);
    return res.status(500).json({ error: "Failed to search patients" });
  }
});

// ─── Unified Patient Health Timeline ──────────────────────────────────────────

async function handleGetTimeline(req, res) {
  try {
    const resolved = await resolveTargetPatientId(req, "view_timeline");
    if (resolved.error) {
      return res.status(resolved.status).json({ error: resolved.error });
    }
    const { patientId, isFamilyView } = resolved;
    if (!mongoose.Types.ObjectId.isValid(patientId)) {
      return res.status(400).json({ error: "Invalid patientId" });
    }

    const rawData = await buildPatientTimeline(patientId);
    if (!rawData) {
      return res.status(404).json({ error: "Patient not found" });
    }
    const data = stripClinicalPrivateNotes(rawData, isFamilyView);

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "PATIENT_TIMELINE_VIEWED",
      resourceType: "PatientTimeline",
      resourceId: patientId,
      patientId,
      metadata: { eventCount: data.counts.total },
    });

    return res.json(data);
  } catch (err) {
    console.error("Timeline error:", err);
    return res.status(500).json({ error: "Failed to load patient timeline" });
  }
}

router.get("/timeline", requireAnyRole, handleGetTimeline);
router.get("/timeline/:patientId", requireAnyRole, handleGetTimeline);

// ─── Medical History Profile ──────────────────────────────────────────────────

async function handleGetProfile(req, res) {
  try {
    const resolved = await resolveTargetPatientId(req, "view_profile");
    if (resolved.error) {
      return res.status(resolved.status).json({ error: resolved.error });
    }
    const { patientId } = resolved;
    const profile = await PatientMedicalProfile.findOne({
      patient_id: patientId,
    }).lean();

    return res.json({
      profile: profile || {
        patient_id: patientId,
        blood_group: "",
        allergies: [],
        chronic_conditions: [],
        current_medications: [],
        past_surgeries: [],
        family_history: "",
        emergency_contact: { name: "", relation: "", phone: "" },
      },
    });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load medical profile" });
  }
}

async function handleUpdateProfile(req, res) {
  try {
    if (req.auth.role === "family") {
      return res.status(403).json({ error: "Only the patient or clinical staff may modify the medical profile" });
    }
    if (
      req.auth.role === "patient" &&
      (req.params.patientId || req.query.patientId || req.body?.patientId) &&
      String(req.params.patientId || req.query.patientId || req.body?.patientId) !== String(req.auth.id)
    ) {
      return res.status(403).json({ error: "Only the patient or clinical staff may modify the medical profile" });
    }
    const resolved = await resolveTargetPatientId(req);
    if (resolved.error) {
      return res.status(resolved.status).json({ error: resolved.error });
    }
    const { patientId } = resolved;

    const {
      blood_group,
      allergies,
      chronic_conditions,
      current_medications,
      past_surgeries,
      family_history,
      emergency_contact,
    } = req.body;

    const cleanArray = (arr) =>
      Array.isArray(arr)
        ? arr.map((v) => String(v || "").trim()).filter(Boolean)
        : undefined;

    const update = {};
    if (blood_group !== undefined) update.blood_group = String(blood_group).trim();
    if (allergies !== undefined) update.allergies = cleanArray(allergies) || [];
    if (chronic_conditions !== undefined) {
      update.chronic_conditions = cleanArray(chronic_conditions) || [];
    }
    if (past_surgeries !== undefined) {
      update.past_surgeries = cleanArray(past_surgeries) || [];
    }
    if (Array.isArray(current_medications)) {
      update.current_medications = current_medications
        .filter((m) => m && m.name)
        .map((m) => ({
          name: String(m.name).trim(),
          dosage: m.dosage ? String(m.dosage).trim() : "",
          frequency: m.frequency ? String(m.frequency).trim() : "",
        }));
    }
    if (family_history !== undefined) {
      update.family_history = String(family_history).trim();
    }
    if (emergency_contact && typeof emergency_contact === "object") {
      update.emergency_contact = {
        name: String(emergency_contact.name || "").trim(),
        relation: String(emergency_contact.relation || "").trim(),
        phone: String(emergency_contact.phone || "").trim(),
      };
    }

    const profile = await PatientMedicalProfile.findOneAndUpdate(
      { patient_id: patientId },
      { $set: update, $setOnInsert: { patient_id: patientId } },
      { upsert: true, returnDocument: "after" }
    );

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "MEDICAL_PROFILE_UPDATED",
      resourceType: "PatientMedicalProfile",
      resourceId: profile._id,
      patientId,
    });

    return res.json({ profile });
  } catch (err) {
    console.error("Update medical profile error:", err);
    return res.status(500).json({ error: "Failed to update medical profile" });
  }
}

router.get(["/profile", "/profile/:patientId"], requireAnyRole, handleGetProfile);
router.put(["/profile", "/profile/:patientId"], requireAnyRole, handleUpdateProfile);

// ─── Medical Report Upload, Extraction, Listing & Comparison ──────────────────

router.post(
  "/reports/upload",
  requireAnyRole,
  upload.single("report"),
  async (req, res) => {
    try {
      if (req.auth.role === "family") {
        return res.status(403).json({ error: "Family access is read-only for medical reports" });
      }
      const resolved = await resolveTargetPatientId(req);
      if (resolved.error) {
        return res.status(resolved.status).json({ error: resolved.error });
      }
      const { patientId } = resolved;

      const {
        title = "",
        category = "lab",
        reportDate,
        rawText = "",
        language = "en",
        clinicianNotes = "",
      } = req.body;

      if (!req.file && !String(rawText).trim()) {
        return res.status(400).json({
          error: "Upload a report image/PDF file or provide report text",
        });
      }

      const resolvedMime = req.file ? resolveUploadMimeType(req.file) : "";
      let fileUrl = "";
      if (req.file && cloudinary.isCloudinaryConfigured) {
        try {
          const uploaded = await uploadToCloudinary(
            req.file.buffer,
            "patient_reports"
          );
          fileUrl = uploaded.secure_url || "";
        } catch (uploadErr) {
          console.warn(
            "Cloudinary upload failed, continuing with AI extraction:",
            uploadErr.message
          );
        }
      }

      const safeCategory = ["lab", "imaging", "prescription", "discharge", "other"].includes(category)
        ? category
        : "lab";
      let extracted = {
        title: String(title || req.file?.originalname || "Medical Report").trim(),
        category: safeCategory,
        extracted_text: String(rawText || "").trim(),
        structured_metrics: [],
        patient_summary:
          "Report file saved. AI extraction could not parse this format; please review the attached document directly with your doctor.",
      };

      const plainTextBody =
        resolvedMime === "text/plain" && req.file?.buffer
          ? req.file.buffer.toString("utf8").slice(0, 15000)
          : String(rawText || "").trim();
      const canVision = Boolean(req.file && isGeminiInlineSupportedMime(resolvedMime) && resolvedMime !== "text/plain");

      if (isAiConfigured() && (canVision || plainTextBody)) {
        try {
          extracted = await extractMedicalReport({
            fileBuffer: canVision ? req.file.buffer : null,
            mimeType: canVision ? resolvedMime : "",
            fileName: req.file?.originalname || "",
            rawText: plainTextBody,
            title: String(title || "").trim(),
            category: safeCategory,
            language,
          });
        } catch (aiErr) {
          console.warn("Report extraction fallback used:", aiErr.message);
          if (!fileUrl && !plainTextBody) {
            throw aiErr;
          }
        }
      }

      const parsedDate = reportDate ? new Date(reportDate) : new Date();
      const report = await MedicalReport.create({
        patient_id: patientId,
        uploaded_by_id: req.auth.id,
        uploaded_by_role: req.auth.role,
        title: extracted.title,
        category: extracted.category,
        report_date: Number.isNaN(parsedDate.getTime()) ? new Date() : parsedDate,
        file_url: fileUrl,
        file_name: req.file?.originalname || "",
        mime_type: resolvedMime,
        extracted_text: extracted.extracted_text,
        structured_metrics: extracted.structured_metrics,
        patient_summary: extracted.patient_summary,
        clinician_notes: String(clinicianNotes || "").trim(),
        is_demo: Boolean(req.auth.isDemo),
      });

      await logAudit({
        actorId: req.auth.id,
        actorRole: req.auth.role,
        action: "MEDICAL_REPORT_UPLOADED",
        resourceType: "MedicalReport",
        resourceId: report._id,
        patientId,
        metadata: {
          title: report.title,
          category: report.category,
          metricsExtracted: report.structured_metrics.length,
        },
      });

      recordCareEvent({
        patientId,
        eventType: "medical_report_uploaded",
        sourceModule: "report",
        actorId: req.auth.id,
        actorRole: req.auth.role,
        title: `Medical Report Added: ${report.title}`,
        description: report.patient_summary || `${report.structured_metrics.length} metrics extracted`,
        severity: "info",
        payload: { reportId: String(report._id), category: report.category },
        idempotencyKey: `report:${report._id}`,
        isDemo: Boolean(req.auth.isDemo),
      }).catch(() => {});

      return res.status(201).json({ report });
    } catch (err) {
      console.error("Report upload/extraction error:", err);
      return res.status(500).json({
        error: err.message || "Failed to process medical report",
      });
    }
  }
);

router.get("/reports", requireAnyRole, async (req, res) => {
  try {
    const resolved = await resolveTargetPatientId(req, "view_reports");
    if (resolved.error) {
      return res.status(resolved.status).json({ error: resolved.error });
    }
    const rawReports = await MedicalReport.find({ patient_id: resolved.patientId })
      .sort({ report_date: -1, createdAt: -1 })
      .lean();
    const reports = resolved.isFamilyView
      ? rawReports.map((r) => stripClinicalPrivateNotes(r, true))
      : rawReports;
    return res.json({ reports });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load medical reports" });
  }
});

router.get("/reports/:id", requireAnyRole, async (req, res) => {
  try {
    const report = await MedicalReport.findById(req.params.id).lean();
    if (!report) {
      return res.status(404).json({ error: "Medical report not found" });
    }
    let isFamilyView = false;
    if (req.auth.role === "family") {
      const access = await verifyCareAccess({
        actorId: req.auth.id,
        actorRole: "family",
        patientId: report.patient_id,
        requiredPermission: "view_reports",
      });
      if (!access.allowed) {
        return res.status(403).json({ error: access.error || "Access denied" });
      }
      isFamilyView = true;
    } else if (
      req.auth.role === "patient" &&
      String(report.patient_id) !== String(req.auth.id)
    ) {
      const access = await verifyCareAccess({
        actorId: req.auth.id,
        actorRole: "patient",
        patientId: report.patient_id,
        requiredPermission: "view_reports",
      });
      if (!access.allowed) {
        return res.status(403).json({ error: "Access denied" });
      }
      isFamilyView = true;
    } else if (!isClinicalStaff(req.auth.role) && req.auth.role !== "patient") {
      return res.status(403).json({ error: "Access denied" });
    }
    return res.json({ report: stripClinicalPrivateNotes(report, isFamilyView) });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load medical report" });
  }
});

router.delete("/reports/:id", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role === "family") {
      return res.status(403).json({ error: "Family access cannot delete medical reports" });
    }
    const report = await MedicalReport.findById(req.params.id);
    if (!report) {
      return res.status(404).json({ error: "Medical report not found" });
    }
    if (
      req.auth.role === "patient" &&
      String(report.patient_id) !== String(req.auth.id)
    ) {
      return res.status(403).json({ error: "Access denied" });
    }

    await report.deleteOne();
    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "MEDICAL_REPORT_DELETED",
      resourceType: "MedicalReport",
      resourceId: req.params.id,
      patientId: report.patient_id,
    });

    return res.json({ ok: true });
  } catch (err) {
    return res.status(500).json({ error: "Failed to delete report" });
  }
});

router.post("/reports/compare", requireAnyRole, async (req, res) => {
  try {
    const resolved = await resolveTargetPatientId(req);
    if (resolved.error) {
      return res.status(resolved.status).json({ error: resolved.error });
    }
    const { reportIds = [], focusMetric = "", language = "en" } = req.body;

    let reports;
    if (Array.isArray(reportIds) && reportIds.length >= 2) {
      reports = await MedicalReport.find({
        _id: { $in: reportIds },
        patient_id: resolved.patientId,
      })
        .sort({ report_date: 1, createdAt: 1 })
        .lean();
    } else {
      const latestReports = await MedicalReport.find({ patient_id: resolved.patientId })
        .sort({ report_date: -1, createdAt: -1 })
        .limit(5)
        .lean();
      reports = latestReports.reverse();
    }

    if (!reports || reports.length < 2) {
      return res.status(400).json({
        error: "At least 2 medical reports are required to compare trends",
      });
    }

    const comparison = await compareMedicalReports({
      reports,
      focusMetric,
      language,
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "MEDICAL_REPORTS_COMPARED",
      resourceType: "MedicalReportComparison",
      patientId: resolved.patientId,
      metadata: { reportIds: reports.map((r) => String(r._id)) },
    });

    return res.json({
      comparison,
      comparedReports: reports.map((r) => ({
        _id: r._id,
        title: r.title,
        category: r.category,
        report_date: r.report_date || r.createdAt,
      })),
    });
  } catch (err) {
    console.error("Report comparison error:", err);
    return res.status(500).json({
      error: err.message || "Failed to compare medical reports",
    });
  }
});

// ─── Doctor Consultation AI Summary ───────────────────────────────────────────

router.post("/consultations/:consultId/summary", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role === "family") {
      return res.status(403).json({ error: "Family members cannot generate or overwrite clinical summaries" });
    }
    const { language = "en" } = req.body || {};
    const consultation = await Consultation.findById(req.params.consultId).populate(
      "doctor_id",
      "name speciality"
    );
    if (!consultation) {
      return res.status(404).json({ error: "Consultation not found" });
    }

    if (
      req.auth.role === "patient" &&
      String(consultation.patient_id) !== String(req.auth.id)
    ) {
      return res.status(403).json({ error: "Access denied" });
    }

    const summary = await generateConsultationSummary(consultation, language);
    summary.generated_by_role = req.auth.role;

    consultation.ai_summary = summary;
    await consultation.save();

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "CONSULTATION_SUMMARY_GENERATED",
      resourceType: "Consultation",
      resourceId: consultation._id,
      patientId: consultation.patient_id,
      metadata: { language },
    });

    return res.json({ summary, consultationId: consultation._id });
  } catch (err) {
    console.error("Consultation summary error:", err);
    return res.status(500).json({
      error: err.message || "Failed to generate consultation summary",
    });
  }
});

module.exports = router;
