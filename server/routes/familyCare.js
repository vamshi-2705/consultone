const express = require("express");
const mongoose = require("mongoose");
const Patient = require("../model/patientModel");
const { NurseModel } = require("../model/nurseModel");
const FamilyCareLink = require("../model/familyCareLinkModel");
const FamilyNurseMessage = require("../model/familyNurseMessageModel");
const CareReminder = require("../model/careReminderModel");
const CareStatusNotification = require("../model/careStatusNotificationModel");
const { requireAnyRole } = require("../middlewares/anyAuth");
const { logAudit } = require("../services/auditService");
const {
  generateInviteCode,
  verifyCareAccess,
  notifyAuthorizedFamily,
  getCarePatientStatus,
} = require("../services/familyCareService");

const router = express.Router();

// ─── 1. Authorized Family Access Management ───────────────────────────────────

router.post("/invites", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "patient") {
      return res
        .status(403)
        .json({ error: "Patients manage their own family caregiver invites" });
    }

    const {
      caregiver_name,
      caregiver_phone = "",
      caregiver_email = "",
      relation = "Family",
      permissions = {},
    } = req.body;

    if (!caregiver_name || !String(caregiver_name).trim()) {
      return res.status(400).json({ error: "caregiver_name is required" });
    }

    let inviteCode = generateInviteCode();
    while (await FamilyCareLink.exists({ invite_code: inviteCode })) {
      inviteCode = generateInviteCode();
    }

    const link = await FamilyCareLink.create({
      patient_id: req.auth.id,
      caregiver_name: String(caregiver_name).trim(),
      caregiver_phone: String(caregiver_phone).trim(),
      caregiver_email: String(caregiver_email).trim(),
      relation: String(relation).trim() || "Family",
      invite_code: inviteCode,
      status: "pending",
      permissions: {
        view_status: permissions.view_status !== false,
        view_reports: Boolean(permissions.view_reports),
        message_nurse: permissions.message_nurse !== false,
        manage_reminders: permissions.manage_reminders !== false,
      },
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: "patient",
      action: "FAMILY_INVITE_CREATED",
      resourceType: "FamilyCareLink",
      resourceId: link._id,
      patientId: req.auth.id,
      metadata: { relation: link.relation },
    });

    return res.status(201).json({ link });
  } catch (err) {
    console.error("Create family invite error:", err);
    return res.status(500).json({ error: "Failed to create family invite" });
  }
});

router.post("/invites/accept", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "patient") {
      return res.status(403).json({
        error: "Caregiver must sign in with a patient/family ConsultOne account",
      });
    }

    const code = String(req.body.inviteCode || "").trim().toUpperCase();
    if (!code) {
      return res.status(400).json({ error: "inviteCode is required" });
    }

    const link = await FamilyCareLink.findOne({ invite_code: code });
    if (!link) {
      return res.status(404).json({ error: "Invalid family invite code" });
    }
    if (link.status === "revoked") {
      return res.status(400).json({ error: "This family invite was revoked" });
    }
    if (String(link.patient_id) === String(req.auth.id)) {
      return res
        .status(400)
        .json({ error: "You cannot accept your own family invite" });
    }

    link.caregiver_patient_id = req.auth.id;
    link.status = "active";
    link.accepted_at = new Date();
    await link.save();

    await notifyAuthorizedFamily({
      patientId: link.patient_id,
      category: "access_update",
      title: "Family Caregiver Connected",
      body: `${link.caregiver_name} (${link.relation}) joined your Family Care circle.`,
      excludeUserId: req.auth.id,
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: "patient",
      action: "FAMILY_ACCESS_ACCEPTED",
      resourceType: "FamilyCareLink",
      resourceId: link._id,
      patientId: link.patient_id,
    });

    const populated = await FamilyCareLink.findById(link._id)
      .populate("patient_id", "name email")
      .lean();

    return res.json({ link: populated });
  } catch (err) {
    console.error("Accept family invite error:", err);
    return res.status(500).json({ error: "Failed to accept invite" });
  }
});

router.get("/access", requireAnyRole, async (req, res) => {
  try {
    const [myCaregivers, caringFor] = await Promise.all([
      FamilyCareLink.find({
        patient_id: req.auth.id,
        status: { $ne: "revoked" },
      })
        .populate("caregiver_patient_id", "name email phoneNo")
        .sort({ createdAt: -1 })
        .lean(),
      FamilyCareLink.find({
        caregiver_patient_id: req.auth.id,
        status: "active",
      })
        .populate("patient_id", "name email phoneNo")
        .sort({ accepted_at: -1 })
        .lean(),
    ]);

    return res.json({ selfId: req.auth.id, myCaregivers, caringFor });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load family access" });
  }
});

router.put("/access/:linkId", requireAnyRole, async (req, res) => {
  try {
    const link = await FamilyCareLink.findById(req.params.linkId);
    if (!link) {
      return res.status(404).json({ error: "Family link not found" });
    }
    if (String(link.patient_id) !== String(req.auth.id)) {
      return res
        .status(403)
        .json({ error: "Only the patient can modify or revoke access" });
    }

    const { status, permissions } = req.body;
    if (status === "revoked") {
      link.status = "revoked";
      link.revoked_at = new Date();
    }
    if (permissions && typeof permissions === "object") {
      link.permissions = {
        view_status:
          permissions.view_status ?? link.permissions.view_status ?? true,
        view_reports:
          permissions.view_reports ?? link.permissions.view_reports ?? false,
        message_nurse:
          permissions.message_nurse ?? link.permissions.message_nurse ?? true,
        manage_reminders:
          permissions.manage_reminders ??
          link.permissions.manage_reminders ??
          true,
      };
    }

    await link.save();
    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action:
        status === "revoked"
          ? "FAMILY_ACCESS_REVOKED"
          : "FAMILY_ACCESS_UPDATED",
      resourceType: "FamilyCareLink",
      resourceId: link._id,
      patientId: link.patient_id,
    });

    return res.json({ link });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update family access" });
  }
});

// ─── 2. Patient Status & Notifications ────────────────────────────────────────

router.get("/patient/:patientId/status", requireAnyRole, async (req, res) => {
  try {
    const access = await verifyCareAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: req.params.patientId,
      requiredPermission: "view_status",
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const statusSnapshot = await getCarePatientStatus(req.params.patientId);
    if (!statusSnapshot) {
      return res.status(404).json({ error: "Patient not found" });
    }

    const notifications = await CareStatusNotification.find({
      patient_id: req.params.patientId,
      recipient_user_id: req.auth.id,
    })
      .sort({ createdAt: -1 })
      .limit(20)
      .lean();

    await logAudit({
      actorId: req.auth.id,
      actorRole: access.relationRole,
      action: "FAMILY_STATUS_VIEWED",
      resourceType: "PatientStatus",
      patientId: req.params.patientId,
    });

    return res.json({
      ...statusSnapshot,
      relationRole: access.relationRole,
      permissions: access.link?.permissions || null,
      notifications,
    });
  } catch (err) {
    console.error("Family status error:", err);
    return res.status(500).json({ error: "Failed to load patient status" });
  }
});

router.get("/notifications", requireAnyRole, async (req, res) => {
  try {
    const notifications = await CareStatusNotification.find({
      recipient_user_id: req.auth.id,
    })
      .populate("patient_id", "name")
      .sort({ createdAt: -1 })
      .limit(40)
      .lean();

    return res.json({ notifications });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load notifications" });
  }
});

router.put("/notifications/:id/read", requireAnyRole, async (req, res) => {
  try {
    const updated = await CareStatusNotification.findOneAndUpdate(
      { _id: req.params.id, recipient_user_id: req.auth.id },
      { $set: { read: true } },
      { returnDocument: "after" }
    );
    if (!updated) {
      return res.status(404).json({ error: "Notification not found" });
    }
    return res.json({ notification: updated });
  } catch (err) {
    return res.status(500).json({ error: "Failed to mark notification read" });
  }
});

router.post("/patient/:patientId/notify", requireAnyRole, async (req, res) => {
  try {
    if (
      req.auth.role !== "nurse" &&
      req.auth.role !== "doctor" &&
      String(req.auth.id) !== String(req.params.patientId)
    ) {
      return res
        .status(403)
        .json({ error: "Only clinical staff or the patient can broadcast updates" });
    }

    const { title, body, category = "general" } = req.body;
    if (!title || !body) {
      return res.status(400).json({ error: "title and body are required" });
    }

    const sent = await notifyAuthorizedFamily({
      patientId: req.params.patientId,
      category,
      title: String(title).trim(),
      body: String(body).trim(),
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "FAMILY_STATUS_NOTIFIED",
      resourceType: "CareStatusNotification",
      patientId: req.params.patientId,
      metadata: { recipientCount: sent.length },
    });

    return res.status(201).json({ notifiedCount: sent.length, notifications: sent });
  } catch (err) {
    return res.status(500).json({ error: "Failed to send status notification" });
  }
});

// ─── 3. Family-to-Nurse Secure Communication ──────────────────────────────────

router.get("/nurse/threads", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "nurse" && req.auth.role !== "doctor") {
      return res.status(403).json({ error: "Clinical staff access required" });
    }

    const recentMsgs = await FamilyNurseMessage.find({})
      .populate("patient_id", "name phoneNo")
      .sort({ createdAt: -1 })
      .limit(200)
      .lean();

    const byPatient = new Map();
    for (const m of recentMsgs) {
      const pid = String(m.patient_id?._id || m.patient_id || "");
      if (!pid) continue;
      if (!byPatient.has(pid)) {
        byPatient.set(pid, {
          patientId: pid,
          patientName: m.patient_id?.name || "Patient",
          patientPhone: m.patient_id?.phoneNo || "",
          lastMessage: m.message,
          lastSenderRole: m.sender_role,
          lastSenderName: m.sender_name,
          lastAt: m.createdAt,
          unreadCount: 0,
          hasUrgent: false,
        });
      }
      const entry = byPatient.get(pid);
      if (
        !m.read_by_nurse &&
        (m.sender_role === "caregiver" || m.sender_role === "patient")
      ) {
        entry.unreadCount += 1;
        if (m.urgent) entry.hasUrgent = true;
      }
    }

    return res.json({ threads: [...byPatient.values()] });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load family-nurse threads" });
  }
});

router.get("/messages/:patientId", requireAnyRole, async (req, res) => {
  try {
    const access = await verifyCareAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: req.params.patientId,
      requiredPermission: "message_nurse",
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    if (req.auth.role === "nurse" || req.auth.role === "doctor") {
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

    return res.json({ messages, relationRole: access.relationRole });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load messages" });
  }
});

router.post("/messages/:patientId", requireAnyRole, async (req, res) => {
  try {
    const access = await verifyCareAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: req.params.patientId,
      requiredPermission: "message_nurse",
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const { message, urgent = false } = req.body;
    if (!message || !String(message).trim()) {
      return res.status(400).json({ error: "message is required" });
    }

    let senderName = "Family Caregiver";
    if (req.auth.role === "nurse") {
      const n = await NurseModel.findById(req.auth.id).select("name").lean();
      senderName = n?.name ? `Nurse ${n.name}` : "On-duty Nurse";
    } else if (req.auth.role === "doctor") {
      senderName = "Attending Doctor";
    } else if (access.link) {
      senderName = `${access.link.caregiver_name} (${access.link.relation})`;
    } else {
      const p = await Patient.findById(req.auth.id).select("name").lean();
      senderName = p?.name || "Patient";
    }

    const isStaff = req.auth.role === "nurse" || req.auth.role === "doctor";
    const doc = await FamilyNurseMessage.create({
      patient_id: req.params.patientId,
      care_link_id: access.link?._id || null,
      sender_id: req.auth.id,
      sender_role: access.relationRole,
      sender_name: senderName,
      message: String(message).trim(),
      urgent: Boolean(urgent),
      read_by_nurse: isStaff,
      read_by_family: !isStaff,
    });

    if (isStaff) {
      await notifyAuthorizedFamily({
        patientId: req.params.patientId,
        category: "nurse_message",
        title: `Nurse Update from ${senderName}`,
        body: doc.message,
      });
    }

    await logAudit({
      actorId: req.auth.id,
      actorRole: access.relationRole,
      action: "FAMILY_NURSE_MESSAGE_SENT",
      resourceType: "FamilyNurseMessage",
      resourceId: doc._id,
      patientId: req.params.patientId,
      metadata: { urgent: doc.urgent },
    });

    return res.status(201).json({ message: doc });
  } catch (err) {
    console.error("Family-nurse message error:", err);
    return res.status(500).json({ error: "Failed to send message" });
  }
});

// ─── 4. Follow-Up Care Reminders ──────────────────────────────────────────────

router.get(["/reminders", "/reminders/:patientId"], requireAnyRole, async (req, res) => {
  try {
    const patientId =
      req.params.patientId ||
      req.query.patientId ||
      (req.auth.role === "patient" ? req.auth.id : null);

    const access = await verifyCareAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId,
      requiredPermission: "view_status",
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const reminders = await CareReminder.find({ patient_id: patientId })
      .sort({ status: 1, due_at: 1 })
      .lean();

    return res.json({ reminders });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load reminders" });
  }
});

router.post("/reminders", requireAnyRole, async (req, res) => {
  try {
    const patientId =
      req.body.patientId ||
      (req.auth.role === "patient" ? req.auth.id : null);

    const access = await verifyCareAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId,
      requiredPermission: "manage_reminders",
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const { title, notes = "", reminder_type = "follow_up", due_at } = req.body;
    if (!title || !due_at) {
      return res.status(400).json({ error: "title and due_at are required" });
    }
    const dueDate = new Date(due_at);
    if (Number.isNaN(dueDate.getTime())) {
      return res.status(400).json({ error: "Invalid due_at date" });
    }

    const reminder = await CareReminder.create({
      patient_id: patientId,
      created_by_id: req.auth.id,
      created_by_role: access.relationRole,
      title: String(title).trim(),
      notes: String(notes).trim(),
      reminder_type,
      due_at: dueDate,
    });

    await notifyAuthorizedFamily({
      patientId,
      category: "reminder",
      title: `Follow-up Reminder: ${reminder.title}`,
      body: `Scheduled for ${dueDate.toISOString().slice(0, 16).replace("T", " ")}`,
      excludeUserId: req.auth.id,
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: access.relationRole,
      action: "CARE_REMINDER_CREATED",
      resourceType: "CareReminder",
      resourceId: reminder._id,
      patientId,
    });

    return res.status(201).json({ reminder });
  } catch (err) {
    return res.status(500).json({ error: "Failed to create reminder" });
  }
});

router.put("/reminders/:id", requireAnyRole, async (req, res) => {
  try {
    const reminder = await CareReminder.findById(req.params.id);
    if (!reminder) {
      return res.status(404).json({ error: "Reminder not found" });
    }

    const access = await verifyCareAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: reminder.patient_id,
      requiredPermission: "manage_reminders",
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const { status, title, notes } = req.body;
    if (["pending", "completed", "missed"].includes(status)) {
      reminder.status = status;
      reminder.completed_at = status === "completed" ? new Date() : null;
    }
    if (title) reminder.title = String(title).trim();
    if (notes !== undefined) reminder.notes = String(notes).trim();

    await reminder.save();
    return res.json({ reminder });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update reminder" });
  }
});

router.delete("/reminders/:id", requireAnyRole, async (req, res) => {
  try {
    const reminder = await CareReminder.findById(req.params.id);
    if (!reminder) {
      return res.status(404).json({ error: "Reminder not found" });
    }

    const access = await verifyCareAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: reminder.patient_id,
      requiredPermission: "manage_reminders",
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    await reminder.deleteOne();
    return res.json({ ok: true });
  } catch (err) {
    return res.status(500).json({ error: "Failed to delete reminder" });
  }
});

module.exports = router;
