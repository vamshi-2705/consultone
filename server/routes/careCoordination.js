const express = require("express");
const mongoose = require("mongoose");
const multer = require("multer");
const streamifier = require("streamifier");

const Patient = require("../model/patientModel");
const Admin = require("../model/adminModel");
const { getPlatformConfig } = require("../model/platformConfigModel");
const { NurseModel } = require("../model/nurseModel");
const { DoctorModel } = require("../model/doctorModel");
const PatientNurseAssignment = require("../model/patientNurseAssignmentModel");
const FamilyNurseMessage = require("../model/familyNurseMessageModel");
const NursingRecord = require("../model/nursingRecordModel");
const MedicalReport = require("../model/medicalReportModel");
const CareTask = require("../model/careTaskModel");
const ClinicalHandoff = require("../model/clinicalHandoffModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");
const cloudinary = require("../configuration/cloudinary");

const { requireAnyRole } = require("../middlewares/anyAuth");
const { logAudit } = require("../services/auditService");
const { recordCareEvent } = require("../services/careLoopService");
const { notifyAuthorizedFamily } = require("../services/familyCareService");
const { extractMedicalReport } = require("../services/healthIntelligenceService");
const { isAiConfigured } = require("../services/aiService");
const { resolveUploadMimeType, isGeminiInlineSupportedMime } = require("../services/fileMimeService");
const {
  sendDirectUserNotification,
  getActiveAssignmentForPatient,
  getNurseWorkloadSummary,
  assignPrimaryNurse,
  autoAssignPrimaryNurse,
  verifyPrivateChatAccess,
  verifyPatientRecordAccess,
} = require("../services/careAssignmentService");
const { demoFilter } = require("../services/demoIsolation");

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

// ─── 1. One-to-One Patient-Nurse Assignment System ────────────────────────────

router.get("/nurses", requireAnyRole, async (req, res) => {
  try {
    if (!["admin", "nurse", "doctor", "patient"].includes(req.auth.role)) {
      return res.status(403).json({ error: "Access denied" });
    }
    const nurses = await getNurseWorkloadSummary(null, req.auth.isDemo);
    return res.json({ nurses });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load nurse roster" });
  }
});

router.get("/doctors", requireAnyRole, async (req, res) => {
  try {
    if (!["admin", "nurse", "doctor"].includes(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff access required" });
    }
    const doctors = await DoctorModel.find({
      isVerified: true,
      ...demoFilter(req.auth.isDemo),
    })
      .select("_id name email phone speciality availTime experience")
      .sort({ name: 1 })
      .lean();
    return res.json({ doctors });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load verified doctors" });
  }
});

router.get("/patients", requireAnyRole, async (req, res) => {
  try {
    if (!["admin", "nurse", "doctor"].includes(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff or admin access required" });
    }
    const iso = demoFilter(req.auth.isDemo);
    const patients = await Patient.find(iso)
      .select("_id name email phoneNo createdAt")
      .sort({ updatedAt: -1 })
      .limit(100)
      .lean();

    const activeAssignments = await PatientNurseAssignment.find({
      status: "active",
      ...iso,
    })
      .populate("nurse_id", "name email")
      .lean();

    const assignMap = new Map(
      activeAssignments.map((a) => [String(a.patient_id), a])
    );

    const enriched = patients.map((p) => {
      const a = assignMap.get(String(p._id));
      return {
        ...p,
        assignedNurse: a?.nurse_id
          ? {
              assignmentId: a._id,
              nurseId: a.nurse_id._id,
              name: a.nurse_id.name,
              email: a.nurse_id.email,
              assignedAt: a.assigned_at,
            }
          : null,
      };
    });

    return res.json({ patients: enriched });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load patient assignments overview" });
  }
});

router.get("/assignments", requireAnyRole, async (req, res) => {
  try {
    const iso = demoFilter(req.auth.isDemo);
    const query = { ...iso };

    if (req.auth.role === "patient") {
      query.patient_id = req.auth.id;
    } else if (req.auth.role === "nurse") {
      query.nurse_id = req.auth.id;
    } else if (!["admin", "doctor"].includes(req.auth.role)) {
      return res.status(403).json({ error: "Access denied" });
    }

    if (req.query.status && ["active", "reassigned", "ended"].includes(req.query.status)) {
      query.status = req.query.status;
    }
    if (req.query.patientId && ["admin", "doctor"].includes(req.auth.role)) {
      query.patient_id = req.query.patientId;
    }

    const assignments = await PatientNurseAssignment.find(query)
      .populate("patient_id", "name email phoneNo")
      .populate("nurse_id", "name email phone")
      .sort({ assigned_at: -1 })
      .limit(100)
      .lean();

    return res.json({ assignments });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load nurse assignments" });
  }
});

router.post("/assignments", requireAnyRole, async (req, res) => {
  try {
    if (!["admin", "doctor", "nurse"].includes(req.auth.role)) {
      return res.status(403).json({
        error: "Only authorized clinical staff or hospital admin may manage nurse assignments",
      });
    }

    if (req.auth.role === "admin") {
      const [adminDoc, platformConfig] = await Promise.all([
        Admin.findById(req.auth.id).select("permissions admin_tier").lean(),
        getPlatformConfig(),
      ]);
      if (
        platformConfig?.assignmentPolicy?.allowOperationalAdminAssign === false ||
        adminDoc?.permissions?.can_manage_assignments === false
      ) {
        return res.status(403).json({
          error: "Operational Admin nurse assignment permission has been disabled by Platform Owner",
        });
      }
    }

    const { patientId, nurseId, reason = "", notes = "", department = null } = req.body || {};
    if (!mongoose.Types.ObjectId.isValid(patientId) || !mongoose.Types.ObjectId.isValid(nurseId)) {
      return res.status(400).json({ error: "Valid patientId and nurseId are required" });
    }

    // Controlled reassignment check: nurses may claim unassigned patients or transfer their own patient;
    // admin & doctors can assign or reassign across nurses.
    if (req.auth.role === "nurse") {
      const existing = await getActiveAssignmentForPatient(patientId);
      if (existing && String(existing.nurse_id?._id || existing.nurse_id) !== String(req.auth.id)) {
        return res.status(403).json({
          error: "Only Hospital Admin, attending Doctor, or the currently assigned nurse may reassign this patient",
        });
      }
    }

    const result = await assignPrimaryNurse({
      patientId,
      nurseId,
      actorId: req.auth.id,
      actorRole: req.auth.role,
      actorName: req.auth.name || req.auth.role,
      reason,
      notes,
      department,
      allowReassign: true,
    });

    return res.status(result.alreadyAssigned ? 200 : 201).json(result);
  } catch (err) {
    return res
      .status(err.status || 500)
      .json({ error: err.message || "Failed to assign primary nurse" });
  }
});

router.post("/auto-assign", requireAnyRole, async (req, res) => {
  try {
    if (!["admin", "doctor", "nurse"].includes(req.auth.role)) {
      return res.status(403).json({ error: "Clinical staff or admin privileges required" });
    }
    const { patientId, department = "General Care", triggerSource = "manual_request" } = req.body || {};
    if (!mongoose.Types.ObjectId.isValid(patientId)) {
      return res.status(400).json({ error: "Valid patientId is required" });
    }
    const result = await autoAssignPrimaryNurse({
      patientId,
      hospitalId: req.auth.hospitalId || null,
      department,
      triggerSource,
      isDemo: Boolean(req.auth.isDemo),
    });
    return res.status(result.autoAssigned ? 201 : 200).json(result);
  } catch (err) {
    return res.status(err.status || 500).json({ error: err.message || "Auto-assignment failed" });
  }
});

router.get("/my-nurse", requireAnyRole, async (req, res) => {
  try {
    let targetPatientId = req.auth.id;
    if (req.auth.role === "family") {
      targetPatientId = req.query.patientId;
      const access = await verifyPrivateChatAccess({
        actorId: req.auth.id,
        actorRole: "family",
        patientId: targetPatientId,
      });
      if (!access.allowed) {
        return res.status(access.status).json({ error: access.error });
      }
    } else if (req.auth.role !== "patient") {
      return res.status(403).json({ error: "Patient or family access required" });
    }

    const [active, history] = await Promise.all([
      PatientNurseAssignment.findOne({
        patient_id: targetPatientId,
        status: "active",
      })
        .populate("nurse_id", "name email phone hospital_id isActive")
        .populate("hospital_id", "name city")
        .lean(),
      PatientNurseAssignment.find({ patient_id: targetPatientId })
        .populate("nurse_id", "name email")
        .sort({ assigned_at: -1 })
        .limit(10)
        .lean(),
    ]);

    return res.json({ assignment: active, history });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load assigned primary nurse" });
  }
});

router.get("/my-patients", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "nurse") {
      return res.status(403).json({ error: "Nurse privileges required" });
    }
    const iso = demoFilter(req.auth.isDemo);
    const activeAssignments = await PatientNurseAssignment.find({
      nurse_id: req.auth.id,
      status: "active",
      ...iso,
    })
      .populate("patient_id", "name email phoneNo createdAt")
      .sort({ assigned_at: -1 })
      .lean();

    const patientIds = activeAssignments
      .map((a) => a.patient_id?._id)
      .filter(Boolean);

    const [unreadMsgs, latestRecords, overdueTasks, pendingHandoffs] = await Promise.all([
      FamilyNurseMessage.aggregate([
        {
          $match: {
            patient_id: { $in: patientIds },
            read_by_nurse: false,
            sender_role: { $in: ["patient", "family", "caregiver"] },
          },
        },
        { $group: { _id: "$patient_id", count: { $sum: 1 }, lastAt: { $max: "$createdAt" } } },
      ]),
      NursingRecord.aggregate([
        { $match: { patient_id: { $in: patientIds } } },
        { $sort: { createdAt: -1 } },
        { $group: { _id: "$patient_id", latest: { $first: "$$ROOT" } } },
      ]),
      CareTask.aggregate([
        {
          $match: {
            patient_id: { $in: patientIds },
            status: { $in: ["pending", "acknowledged", "in_progress", "escalated"] },
            due_at: { $lt: new Date() },
          },
        },
        { $group: { _id: "$patient_id", overdueCount: { $sum: 1 } } },
      ]),
      ClinicalHandoff.aggregate([
        {
          $match: {
            from_nurse_id: new mongoose.Types.ObjectId(req.auth.id),
            patient_id: { $in: patientIds },
            status: { $in: ["draft", "submitted"] },
          },
        },
        { $group: { _id: "$patient_id", count: { $sum: 1 } } },
      ]),
    ]);

    const unreadMap = new Map(unreadMsgs.map((u) => [String(u._id), u]));
    const recMap = new Map(latestRecords.map((r) => [String(r._id), r.latest]));
    const overdueMap = new Map(overdueTasks.map((t) => [String(t._id), t.overdueCount]));
    const handoffMap = new Map(pendingHandoffs.map((h) => [String(h._id), h.count]));

    const patients = activeAssignments
      .filter((a) => a.patient_id)
      .map((a) => {
        const pid = String(a.patient_id._id);
        return {
          assignmentId: String(a._id),
          assignedAt: a.assigned_at,
          patientId: pid,
          name: a.patient_id.name,
          email: a.patient_id.email,
          phoneNo: a.patient_id.phoneNo || "",
          unreadMessages: unreadMap.get(pid)?.count || 0,
          lastMessageAt: unreadMap.get(pid)?.lastAt || null,
          latestRecord: recMap.get(pid) || null,
          overdueTasks: overdueMap.get(pid) || 0,
          pendingHandoffs: handoffMap.get(pid) || 0,
        };
      });

    return res.json({ patients });
  } catch (err) {
    console.error("My patients load error:", err);
    return res.status(500).json({ error: "Failed to load assigned patients" });
  }
});

// ─── 2. Isolated 1-to-1 Private Patient-Nurse Chat & Attachments ──────────────

router.get("/chat/threads", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "nurse") {
      return res.status(403).json({ error: "Only assigned nurses can list care chat threads" });
    }
    const assignedLinks = await PatientNurseAssignment.find({
      nurse_id: req.auth.id,
      status: "active",
      ...demoFilter(req.auth.isDemo),
    })
      .populate("patient_id", "name phoneNo email")
      .lean();

    const assignedIds = assignedLinks
      .map((a) => a.patient_id?._id)
      .filter(Boolean);

    const recentMsgs = await FamilyNurseMessage.find({
      patient_id: { $in: assignedIds },
    })
      .sort({ createdAt: -1 })
      .limit(300)
      .lean();

    const msgByPatient = new Map();
    for (const m of recentMsgs) {
      const pid = String(m.patient_id);
      if (!msgByPatient.has(pid)) {
        msgByPatient.set(pid, { last: m, unreadCount: 0, hasUrgent: false });
      }
      const entry = msgByPatient.get(pid);
      if (
        !m.read_by_nurse &&
        ["patient", "family", "caregiver"].includes(m.sender_role)
      ) {
        entry.unreadCount += 1;
        if (m.urgent) entry.hasUrgent = true;
      }
    }

    const threads = assignedLinks
      .filter((a) => a.patient_id)
      .map((a) => {
        const pid = String(a.patient_id._id);
        const stats = msgByPatient.get(pid);
        return {
          patientId: pid,
          patientName: a.patient_id.name,
          patientPhone: a.patient_id.phoneNo || "",
          lastMessage: stats?.last?.message || "Private care chat ready",
          lastSenderRole: stats?.last?.sender_role || null,
          lastSenderName: stats?.last?.sender_name || null,
          lastAt: stats?.last?.createdAt || a.assigned_at,
          unreadCount: stats?.unreadCount || 0,
          hasUrgent: stats?.hasUrgent || false,
        };
      })
      .sort((a, b) => new Date(b.lastAt) - new Date(a.lastAt));

    return res.json({ threads });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load private care threads" });
  }
});

router.get("/chat/:patientId/messages", requireAnyRole, async (req, res) => {
  try {
    const access = await verifyPrivateChatAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: req.params.patientId,
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    if (req.auth.role === "nurse") {
      await FamilyNurseMessage.updateMany(
        { patient_id: req.params.patientId, read_by_nurse: false },
        { $set: { read_by_nurse: true } }
      );
    } else {
      await FamilyNurseMessage.updateMany(
        { patient_id: req.params.patientId, read_by_family: false },
        { $set: { read_by_family: true } }
      );
    }

    const messages = await FamilyNurseMessage.find({
      patient_id: req.params.patientId,
    })
      .sort({ createdAt: 1 })
      .lean();

    const activeAssignment = access.activeAssignment;
    return res.json({
      messages,
      relationRole: access.relationRole,
      assignedNurse: activeAssignment?.nurse_id
        ? {
            nurseId: activeAssignment.nurse_id._id,
            name: activeAssignment.nurse_id.name,
            email: activeAssignment.nurse_id.email,
            phone: activeAssignment.nurse_id.phone || "",
            assignedAt: activeAssignment.assigned_at,
          }
        : null,
    });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load private conversation" });
  }
});

router.post(
  "/chat/:patientId/messages",
  requireAnyRole,
  upload.single("attachment"),
  async (req, res) => {
    try {
      const access = await verifyPrivateChatAccess({
        actorId: req.auth.id,
        actorRole: req.auth.role,
        patientId: req.params.patientId,
      });
      if (!access.allowed) {
        return res.status(access.status).json({ error: access.error });
      }

      const rawMessage = String(req.body?.message || "").trim();
      const urgent = req.body?.urgent === true || req.body?.urgent === "true";
      const saveAsReport =
        req.body?.saveAsReport === true || req.body?.saveAsReport === "true";

      if (!rawMessage && !req.file) {
        return res.status(400).json({ error: "Message text or attachment is required" });
      }

      const attachments = [];
      if (req.file) {
        if (!cloudinary.isCloudinaryConfigured) {
          return res.status(503).json({
            error: "Attachment storage (Cloudinary) is not configured",
          });
        }
        const resolvedMime = resolveUploadMimeType(req.file);
        const uploaded = await uploadToCloudinary(req.file.buffer, "care_chat_reports");
        let linkedReportId = null;

        if (saveAsReport && ["patient", "nurse"].includes(req.auth.role)) {
          let extracted = null;
          if (isAiConfigured() && isGeminiInlineSupportedMime(resolvedMime) && resolvedMime !== "text/plain") {
            try {
              extracted = await extractMedicalReport({
                fileBuffer: req.file.buffer,
                mimeType: resolvedMime,
                fileName: req.file.originalname || "Shared Care Document",
                rawText: rawMessage,
                title: req.body?.reportTitle || req.file.originalname || "Shared Care Document",
                category: "other",
              });
            } catch (_) {}
          }
          const rep = await MedicalReport.create({
            patient_id: req.params.patientId,
            uploaded_by_id: req.auth.id,
            uploaded_by_role: req.auth.role,
            title: extracted?.title || req.body?.reportTitle || req.file.originalname || "Shared Care Document",
            category: extracted?.category || "other",
            file_url: uploaded.secure_url || "",
            file_name: req.file.originalname || "attachment",
            mime_type: resolvedMime,
            extracted_text: extracted?.extracted_text || rawMessage,
            structured_metrics: extracted?.structured_metrics || [],
            patient_summary:
              extracted?.patient_summary || rawMessage || "Uploaded via private patient-nurse care chat.",
            is_demo: Boolean(req.auth.isDemo),
          });
          linkedReportId = rep._id;
        }

        attachments.push({
          url: uploaded.secure_url || "",
          fileName: req.file.originalname || "attachment",
          mimeType: resolvedMime,
          sizeBytes: req.file.size || 0,
          reportId: linkedReportId,
        });
      }

      let senderName = "Care Participant";
      if (req.auth.role === "nurse") {
        const n = await NurseModel.findById(req.auth.id).select("name").lean();
        senderName = n?.name ? `Nurse ${n.name}` : "Assigned Nurse";
      } else if (access.link) {
        senderName = `${access.link.caregiver_name} (${access.link.relation})`;
      } else {
        const p = await Patient.findById(req.auth.id).select("name").lean();
        senderName = p?.name || "Patient";
      }

      const activeAssignment = access.activeAssignment;
      const assignedNurseId = activeAssignment?.nurse_id?._id || activeAssignment?.nurse_id || null;

      const doc = await FamilyNurseMessage.create({
        patient_id: req.params.patientId,
        assigned_nurse_id: assignedNurseId,
        care_link_id: access.link?._id || null,
        sender_id: req.auth.id,
        sender_role: access.relationRole,
        sender_name: senderName,
        message: rawMessage || (attachments.length ? `Shared file: ${attachments[0].fileName}` : ""),
        attachments,
        urgent: Boolean(urgent),
        read_by_nurse: req.auth.role === "nurse",
        read_by_family: req.auth.role !== "nurse",
        is_demo: Boolean(req.auth.isDemo),
      });

      if (req.auth.role === "nurse") {
        await notifyAuthorizedFamily({
          patientId: req.params.patientId,
          category: "nurse_message",
          title: `Message from ${senderName}`,
          body: doc.message,
        });
      } else if (assignedNurseId) {
        const nurseDoc = await NurseModel.findById(assignedNurseId)
          .select("fcmToken")
          .lean();
        await sendDirectUserNotification({
          patientId: req.params.patientId,
          recipientId: assignedNurseId,
          fcmToken: nurseDoc?.fcmToken,
          category: "nurse_message",
          title: `Care Message from ${senderName}`,
          body: doc.message,
          metadata: { patientId: String(req.params.patientId), urgent: doc.urgent },
        });
      }

      await logAudit({
        actorId: req.auth.id,
        actorRole: access.relationRole,
        action: "PRIVATE_CARE_CHAT_MESSAGE_SENT",
        resourceType: "FamilyNurseMessage",
        resourceId: doc._id,
        patientId: req.params.patientId,
        metadata: { hasAttachment: attachments.length > 0, urgent: doc.urgent },
      });

      return res.status(201).json({ message: doc });
    } catch (err) {
      console.error("Private care chat send error:", err);
      return res.status(500).json({ error: "Failed to send care message" });
    }
  }
);

router.get("/chat/attachments/:messageId", requireAnyRole, async (req, res) => {
  try {
    const msg = await FamilyNurseMessage.findById(req.params.messageId).lean();
    if (!msg) return res.status(404).json({ error: "Message attachment not found" });

    const access = await verifyPrivateChatAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: msg.patient_id,
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    await logAudit({
      actorId: req.auth.id,
      actorRole: access.relationRole,
      action: "CARE_ATTACHMENT_ACCESSED",
      resourceType: "FamilyNurseMessage",
      resourceId: msg._id,
      patientId: msg.patient_id,
    });

    return res.json({ attachments: msg.attachments || [] });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load attachment" });
  }
});

// ─── 3. Structured Patient Record Management ──────────────────────────────────

router.get("/records/:patientId", requireAnyRole, async (req, res) => {
  try {
    const access = await verifyPatientRecordAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: req.params.patientId,
      write: false,
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const [patient, activeAssignment, nursingRecords, medicalReports] =
      await Promise.all([
        Patient.findById(req.params.patientId)
          .select("_id name email phoneNo createdAt")
          .lean(),
        getActiveAssignmentForPatient(req.params.patientId),
        NursingRecord.find({ patient_id: req.params.patientId })
          .populate("linked_report_id", "title category file_url file_name patient_summary")
          .sort({ createdAt: -1 })
          .limit(60)
          .lean(),
        MedicalReport.find({ patient_id: req.params.patientId })
          .select(access.isFamilyView ? "-clinician_notes" : "")
          .sort({ report_date: -1, createdAt: -1 })
          .limit(40)
          .lean(),
      ]);

    if (!patient) return res.status(404).json({ error: "Patient not found" });

    await logAudit({
      actorId: req.auth.id,
      actorRole: access.relationRole,
      action: "PATIENT_RECORDS_VIEWED",
      resourceType: "PatientRecords",
      patientId: req.params.patientId,
    });

    return res.json({
      patient,
      assignedNurse: activeAssignment?.nurse_id || null,
      canEdit: req.auth.role === "nurse",
      nursingRecords,
      medicalReports,
    });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load patient records" });
  }
});

router.post("/records/:patientId", requireAnyRole, async (req, res) => {
  try {
    const access = await verifyPatientRecordAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: req.params.patientId,
      write: true,
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const {
      record_type = "observation",
      category = "general",
      title,
      notes = "",
      vitals = null,
      linked_report_id = null,
    } = req.body || {};

    if (!title || !String(title).trim()) {
      return res.status(400).json({ error: "Record title is required" });
    }

    const nurseDoc = await NurseModel.findById(req.auth.id)
      .select("name hospital_id is_demo")
      .lean();
    const hospital = await ensureDefaultHospital();
    const hospitalId = nurseDoc?.hospital_id || hospital._id;

    const cleanVitals =
      vitals && typeof vitals === "object"
        ? {
            temperature_f: vitals.temperature_f != null ? Number(vitals.temperature_f) : null,
            bp_systolic: vitals.bp_systolic != null ? Number(vitals.bp_systolic) : null,
            bp_diastolic: vitals.bp_diastolic != null ? Number(vitals.bp_diastolic) : null,
            heart_rate: vitals.heart_rate != null ? Number(vitals.heart_rate) : null,
            spo2: vitals.spo2 != null ? Number(vitals.spo2) : null,
            respiratory_rate: vitals.respiratory_rate != null ? Number(vitals.respiratory_rate) : null,
          }
        : null;

    const flaggedAbnormal = Boolean(
      cleanVitals &&
        ((cleanVitals.spo2 != null && cleanVitals.spo2 < 92) ||
          (cleanVitals.temperature_f != null && cleanVitals.temperature_f >= 102) ||
          (cleanVitals.heart_rate != null && (cleanVitals.heart_rate > 125 || cleanVitals.heart_rate < 45)))
    );

    const record = await NursingRecord.create({
      hospital_id: hospitalId,
      patient_id: req.params.patientId,
      nurse_id: req.auth.id,
      nurse_name: nurseDoc?.name || req.auth.name || "Assigned Nurse",
      record_type,
      category: String(category).trim() || "general",
      title: String(title).trim(),
      notes: String(notes).trim(),
      vitals: cleanVitals,
      linked_report_id: linked_report_id || null,
      is_demo: Boolean(nurseDoc?.is_demo || req.auth.isDemo),
    });

    const careLoopRes = await recordCareEvent({
      hospitalId,
      patientId: req.params.patientId,
      eventType: flaggedAbnormal ? "nurse_observation_flagged" : "nurse_observation",
      sourceModule: "nurse_station",
      actorId: req.auth.id,
      actorRole: "nurse",
      title: `${record.title}${flaggedAbnormal ? " (Abnormal Vitals)" : ""}`,
      description: record.notes || "Structured nursing observation logged.",
      severity: flaggedAbnormal ? "high" : "info",
      payload: {
        recordId: String(record._id),
        vitals: cleanVitals,
        flaggedAbnormal,
      },
      idempotencyKey: `nrec:${record._id}`,
      isDemo: Boolean(nurseDoc?.is_demo || req.auth.isDemo),
    });

    if (careLoopRes?.event?._id) {
      record.care_event_id = careLoopRes.event._id;
      await record.save();
    }

    await logAudit({
      actorId: req.auth.id,
      actorRole: "nurse",
      action: "NURSING_RECORD_CREATED",
      resourceType: "NursingRecord",
      resourceId: record._id,
      patientId: req.params.patientId,
      metadata: { record_type, flaggedAbnormal },
    });

    return res.status(201).json({ record, careLoop: careLoopRes });
  } catch (err) {
    console.error("Create nursing record error:", err);
    return res.status(500).json({ error: "Failed to save nursing record" });
  }
});

router.put("/records/item/:recordId", requireAnyRole, async (req, res) => {
  try {
    const existing = await NursingRecord.findById(req.params.recordId);
    if (!existing) return res.status(404).json({ error: "Nursing record not found" });

    const access = await verifyPatientRecordAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: existing.patient_id,
      write: true,
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const { title, notes, vitals, category, change_reason = "" } = req.body || {};
    const nurseDoc = await NurseModel.findById(req.auth.id).select("name").lean();

    existing.revision_history.push({
      edited_by_id: req.auth.id,
      edited_by_name: nurseDoc?.name || req.auth.name || "Nurse",
      edited_at: new Date(),
      previous_title: existing.title,
      previous_notes: existing.notes,
      previous_vitals: existing.vitals,
      change_reason: String(change_reason).trim(),
    });

    if (title && String(title).trim()) existing.title = String(title).trim();
    if (notes !== undefined) existing.notes = String(notes).trim();
    if (category && String(category).trim()) existing.category = String(category).trim();
    if (vitals && typeof vitals === "object") {
      existing.vitals = {
        temperature_f: vitals.temperature_f != null ? Number(vitals.temperature_f) : null,
        bp_systolic: vitals.bp_systolic != null ? Number(vitals.bp_systolic) : null,
        bp_diastolic: vitals.bp_diastolic != null ? Number(vitals.bp_diastolic) : null,
        heart_rate: vitals.heart_rate != null ? Number(vitals.heart_rate) : null,
        spo2: vitals.spo2 != null ? Number(vitals.spo2) : null,
        respiratory_rate: vitals.respiratory_rate != null ? Number(vitals.respiratory_rate) : null,
      };
    }

    await existing.save();

    await logAudit({
      actorId: req.auth.id,
      actorRole: "nurse",
      action: "NURSING_RECORD_UPDATED",
      resourceType: "NursingRecord",
      resourceId: existing._id,
      patientId: existing.patient_id,
      metadata: { revisionCount: existing.revision_history.length },
    });

    return res.json({ record: existing });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update nursing record" });
  }
});

router.post(
  "/records/:patientId/upload-report",
  requireAnyRole,
  upload.single("report"),
  async (req, res) => {
    try {
      const access = await verifyPatientRecordAccess({
        actorId: req.auth.id,
        actorRole: req.auth.role,
        patientId: req.params.patientId,
        write: true,
      });
      if (!access.allowed) {
        return res.status(access.status).json({ error: access.error });
      }

      const {
        title = "",
        category = "lab",
        rawText = "",
        notes = "",
        language = "en",
      } = req.body || {};

      if (!req.file && !String(rawText).trim()) {
        return res
          .status(400)
          .json({ error: "Attach a report file or enter report text" });
      }

      const resolvedMime = req.file ? resolveUploadMimeType(req.file) : "";
      let fileUrl = "";
      if (req.file && cloudinary.isCloudinaryConfigured) {
        try {
          const uploaded = await uploadToCloudinary(req.file.buffer, "patient_reports");
          fileUrl = uploaded.secure_url || "";
        } catch (err) {
          console.warn("Nurse report upload warning:", err.message);
        }
      }

      let extracted = {
        title: String(title || req.file?.originalname || "Nursing Uploaded Report").trim(),
        category: ["lab", "imaging", "prescription", "discharge", "other"].includes(category)
          ? category
          : "lab",
        extracted_text: String(rawText || "").trim(),
        structured_metrics: [],
        patient_summary: String(notes || "").trim() || "Report added to patient record.",
      };

      const canVision = Boolean(
        req.file &&
        isGeminiInlineSupportedMime(resolvedMime) &&
        resolvedMime !== "text/plain"
      );
      const plainTextBody =
        resolvedMime === "text/plain" && req.file?.buffer
          ? req.file.buffer.toString("utf8").slice(0, 15000)
          : String(rawText || "").trim();

      if (isAiConfigured() && (canVision || plainTextBody)) {
        try {
          extracted = await extractMedicalReport({
            fileBuffer: canVision ? req.file.buffer : null,
            mimeType: canVision ? resolvedMime : "",
            fileName: req.file?.originalname || "",
            rawText: plainTextBody,
            title: String(title || "").trim(),
            category: extracted.category,
            language,
          });
        } catch (aiErr) {
          console.warn("Nurse report AI extraction fallback:", aiErr.message);
        }
      }

      const nurseDoc = await NurseModel.findById(req.auth.id)
        .select("name hospital_id is_demo")
        .lean();
      const hospital = await ensureDefaultHospital();
      const hospitalId = nurseDoc?.hospital_id || hospital._id;

      const report = await MedicalReport.create({
        patient_id: req.params.patientId,
        uploaded_by_id: req.auth.id,
        uploaded_by_role: "nurse",
        title: extracted.title,
        category: extracted.category,
        report_date: new Date(),
        file_url: fileUrl,
        file_name: req.file?.originalname || "",
        mime_type: resolvedMime,
        extracted_text: extracted.extracted_text,
        structured_metrics: extracted.structured_metrics,
        patient_summary: extracted.patient_summary,
        clinician_notes: String(notes || "").trim(),
        is_demo: Boolean(nurseDoc?.is_demo || req.auth.isDemo),
      });

      const linkedRecord = await NursingRecord.create({
        hospital_id: hospitalId,
        patient_id: req.params.patientId,
        nurse_id: req.auth.id,
        nurse_name: nurseDoc?.name || "Assigned Nurse",
        record_type: "report_link",
        category: extracted.category,
        title: `Report Categorized: ${report.title}`,
        notes: String(notes || extracted.patient_summary || "").trim(),
        linked_report_id: report._id,
        is_demo: Boolean(nurseDoc?.is_demo || req.auth.isDemo),
      });

      await recordCareEvent({
        hospitalId,
        patientId: req.params.patientId,
        eventType: "medical_report_uploaded",
        sourceModule: "report",
        actorId: req.auth.id,
        actorRole: "nurse",
        title: `Nurse Uploaded Report: ${report.title}`,
        description: report.patient_summary,
        severity: "info",
        payload: { reportId: String(report._id), recordId: String(linkedRecord._id) },
        isDemo: Boolean(nurseDoc?.is_demo || req.auth.isDemo),
      });

      await logAudit({
        actorId: req.auth.id,
        actorRole: "nurse",
        action: "NURSE_REPORT_UPLOADED",
        resourceType: "MedicalReport",
        resourceId: report._id,
        patientId: req.params.patientId,
      });

      return res.status(201).json({ report, record: linkedRecord });
    } catch (err) {
      console.error("Nurse report upload error:", err);
      return res.status(500).json({ error: "Failed to upload and categorize report" });
    }
  }
);

module.exports = router;
