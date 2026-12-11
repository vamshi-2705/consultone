const express = require("express");
const mongoose = require("mongoose");
const bcrypt = require("bcryptjs");
const Patient = require("../model/patientModel");
const FamilyMember = require("../model/familyMemberModel");
const { NurseModel } = require("../model/nurseModel");
const FamilyCareLink = require("../model/familyCareLinkModel");
const ConsentRecord = require("../model/consentRecordModel");
const FamilyNurseMessage = require("../model/familyNurseMessageModel");
const CareReminder = require("../model/careReminderModel");
const CareStatusNotification = require("../model/careStatusNotificationModel");
const { requireAnyRole } = require("../middlewares/anyAuth");
const { logAudit } = require("../services/auditService");
const { createFamilyToken } = require("../services/familyAuth");
const { isConsentActive } = require("../services/consentService");
const { recordCareEvent } = require("../services/careLoopService");
const PatientNurseAssignment = require("../model/patientNurseAssignmentModel");
const { verifyPrivateChatAccess } = require("../services/careAssignmentService");
const {
  generateInviteCode,
  generateInviteTokenPair,
  hashInviteToken,
  isInviteExpired,
  buildPublicInviteUrl,
  resolveScopeList,
  verifyCareAccess,
  notifyAuthorizedFamily,
  getCarePatientStatus,
  buildFamilyDashboardData,
} = require("../services/familyCareService");

const router = express.Router();

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function maskEmail(email) {
  const clean = String(email || "").trim().toLowerCase();
  const parts = clean.split("@");
  if (parts.length !== 2) return clean;
  const local = parts[0];
  const shown = local.length <= 2 ? local[0] || "*" : local.slice(0, 2);
  return `${shown}***@${parts[1]}`;
}

function normalizePermissions(raw = {}) {
  const viewStatus = raw.view_status !== false;
  return {
    view_status: viewStatus,
    view_profile: raw.view_profile !== undefined ? Boolean(raw.view_profile) : viewStatus,
    view_appointments:
      raw.view_appointments !== undefined ? Boolean(raw.view_appointments) : viewStatus,
    view_reports: Boolean(raw.view_reports),
    view_timeline:
      raw.view_timeline !== undefined ? Boolean(raw.view_timeline) : viewStatus,
    view_notifications:
      raw.view_notifications !== undefined ? Boolean(raw.view_notifications) : viewStatus,
    message_nurse: raw.message_nurse !== false,
    manage_reminders: raw.manage_reminders !== false,
  };
}

// ─── 0. Public Family Authentication & Invite Token Validation ────────────────

router.post("/auth/login", async (req, res) => {
  try {
    const { email, password } = req.body || {};
    if (!email || !password) {
      return res.status(400).json({ error: "Email and password are required" });
    }
    const normalizedEmail = String(email).trim().toLowerCase();
    const member = await FamilyMember.findOne({ email: normalizedEmail });
    if (!member) {
      return res.status(401).json({ error: "Invalid email or password" });
    }

    const match = await bcrypt.compare(String(password), member.password);
    if (!match) {
      return res.status(401).json({ error: "Invalid email or password" });
    }

    const activeLinksCount = await FamilyCareLink.countDocuments({
      caregiver_family_id: member._id,
      status: "active",
      patient_approved: true,
    });

    const token = createFamilyToken(member);
    await logAudit({
      actorId: String(member._id),
      actorRole: "family",
      action: "FAMILY_LOGIN",
      resourceType: "FamilyMember",
      resourceId: member._id,
    });

    return res.status(200).json({
      token,
      role: "family",
      isDemo: Boolean(member.is_demo),
      activeLinksCount,
      user: {
        _id: member._id,
        name: member.name,
        email: member.email,
        phoneNo: member.phoneNo || "",
        role: "family",
      },
    });
  } catch (err) {
    console.error("Family login error:", err);
    return res.status(500).json({ error: "Login failed" });
  }
});

router.get("/invites/validate", async (req, res) => {
  try {
    const rawToken = String(req.query.token || "").trim();
    const rawCode = String(req.query.code || "").trim().toUpperCase();
    if (!rawToken && !rawCode) {
      return res.status(400).json({ error: "Invitation token or code is required" });
    }

    const query = rawToken
      ? { invite_token_hash: hashInviteToken(rawToken) }
      : { invite_code: rawCode };

    const link = await FamilyCareLink.findOne(query)
      .populate("patient_id", "name")
      .lean();

    if (!link) {
      return res.status(404).json({ error: "Invalid family invitation link" });
    }
    if (link.status === "revoked") {
      return res.status(410).json({ error: "This family invitation was revoked by the patient" });
    }
    if (link.status === "active") {
      return res.status(409).json({ error: "This family invitation has already been accepted" });
    }
    if (isInviteExpired(link)) {
      return res.status(410).json({ error: "This family invitation link has expired" });
    }

    const invitedEmail = String(link.caregiver_email || "").trim().toLowerCase();
    const existingFamily = invitedEmail
      ? await FamilyMember.findOne({ email: invitedEmail }).select("_id").lean()
      : null;

    return res.json({
      valid: true,
      invite: {
        relation: link.relation,
        caregiverName: link.caregiver_name,
        caregiverEmail: invitedEmail,
        maskedEmail: maskEmail(invitedEmail),
        patientName: link.patient_id?.name || "ConsultOne Patient",
        permissions: link.permissions,
        scopes: resolveScopeList(link.permissions),
        expiresAt: link.invite_expires_at,
        accountExists: Boolean(existingFamily),
        inviteCode: link.invite_code,
      },
    });
  } catch (err) {
    console.error("Validate invite error:", err);
    return res.status(500).json({ error: "Failed to validate invitation link" });
  }
});

router.post("/auth/register-invite", async (req, res) => {
  try {
    const { token, inviteCode, email, name, password, phoneNo = "" } = req.body || {};
    const rawToken = String(token || "").trim();
    const cleanCode = String(inviteCode || "").trim().toUpperCase();

    if (!rawToken && !cleanCode) {
      return res.status(400).json({ error: "Invitation token or code is required" });
    }
    if (!email || !EMAIL_RE.test(String(email).trim())) {
      return res.status(400).json({ error: "A valid email address is required" });
    }
    if (!name || !String(name).trim()) {
      return res.status(400).json({ error: "Full name is required" });
    }
    if (!password || String(password).length < 6) {
      return res.status(400).json({ error: "Password must be at least 6 characters" });
    }

    const query = rawToken
      ? { invite_token_hash: hashInviteToken(rawToken) }
      : { invite_code: cleanCode };

    const link = await FamilyCareLink.findOne(query);
    if (!link) {
      return res.status(404).json({ error: "Invalid family invitation link" });
    }
    if (link.status === "revoked") {
      return res.status(410).json({ error: "This family invitation was revoked" });
    }
    if (link.status === "active") {
      return res.status(409).json({ error: "This family invitation has already been used" });
    }
    if (isInviteExpired(link)) {
      return res.status(410).json({ error: "This family invitation link has expired" });
    }

    const normalizedEmail = String(email).trim().toLowerCase();
    const invitedEmail = String(link.caregiver_email || "").trim().toLowerCase();
    if (invitedEmail && invitedEmail !== normalizedEmail) {
      return res.status(403).json({
        error: `This invitation was issued for ${maskEmail(invitedEmail)}. Use the invited email address.`,
      });
    }

    const patientOwner = await Patient.findById(link.patient_id).select("email name").lean();
    if (patientOwner && String(patientOwner.email || "").toLowerCase() === normalizedEmail) {
      return res.status(400).json({
        error: "Family member must register with their own email, not the patient's email",
      });
    }

    const existingMember = await FamilyMember.findOne({
      email: normalizedEmail,
      is_demo: Boolean(link.is_demo),
    });
    if (existingMember) {
      return res.status(409).json({
        error: "An account already exists with this email. Sign in with Family Login and accept the invitation.",
        accountExists: true,
      });
    }

    const hashedPassword = await bcrypt.hash(String(password), 10);
    const member = await FamilyMember.create({
      name: String(name).trim(),
      email: normalizedEmail,
      password: hashedPassword,
      phoneNo: String(phoneNo || "").trim(),
      role: "family",
      is_demo: Boolean(link.is_demo),
    });

    const now = new Date();
    link.caregiver_family_id = member._id;
    link.caregiver_email = normalizedEmail;
    link.caregiver_name = member.name;
    if (phoneNo) link.caregiver_phone = String(phoneNo).trim();
    link.status = "active";
    link.patient_approved = true;
    link.accepted_at = now;
    link.invite_token_hash = null; // Single-use token invalidated immediately
    await link.save();

    await ConsentRecord.findOneAndUpdate(
      {
        patient_id: link.patient_id,
        consent_type: "family_care_access",
        grantee_user_id: String(member._id),
      },
      {
        $set: {
          granted: true,
          grantee_role: "family",
          scope: resolveScopeList(link.permissions),
          notes: `Family member ${member.name} (${link.relation}) registered via invite.`,
          granted_at: now,
          revoked_at: null,
          updated_by_id: String(link.patient_id),
          updated_by_role: "patient",
          is_demo: Boolean(link.is_demo),
        },
      },
      { upsert: true }
    );

    await notifyAuthorizedFamily({
      patientId: link.patient_id,
      category: "access_update",
      title: "Family Member Joined",
      body: `${member.name} (${link.relation}) accepted your invitation and connected to your care circle.`,
      excludeUserId: String(member._id),
    });

    await logAudit({
      actorId: String(member._id),
      actorRole: "family",
      action: "FAMILY_INVITE_REGISTERED",
      resourceType: "FamilyCareLink",
      resourceId: link._id,
      patientId: link.patient_id,
      metadata: { relation: link.relation },
    });

    recordCareEvent({
      patientId: link.patient_id,
      eventType: "family_access_granted",
      sourceModule: "consent",
      actorId: String(member._id),
      actorRole: "family",
      title: `Family Caregiver Connected: ${member.name}`,
      description: `${member.name} (${link.relation}) linked under patient-authorized scopes.`,
      severity: "info",
      payload: { linkId: String(link._id), relation: link.relation },
      isDemo: Boolean(link.is_demo),
    }).catch(() => {});

    const jwtToken = createFamilyToken(member);
    return res.status(201).json({
      token: jwtToken,
      role: "family",
      isDemo: Boolean(member.is_demo),
      user: {
        _id: member._id,
        name: member.name,
        email: member.email,
        phoneNo: member.phoneNo || "",
        role: "family",
      },
      link,
    });
  } catch (err) {
    if (err && err.code === 11000) {
      return res.status(409).json({
        error: "An account already exists with this email. Sign in to accept the invitation.",
        accountExists: true,
      });
    }
    console.error("Register family invite error:", err);
    return res.status(500).json({ error: "Failed to complete family registration" });
  }
});

// ─── 1. Authorized Family Access & Invitation Management ──────────────────────

router.post("/invites", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "patient") {
      return res
        .status(403)
        .json({ error: "Only patients can create and approve family member invitations" });
    }

    const {
      caregiver_name,
      caregiver_phone = "",
      caregiver_email = "",
      relation = "Family",
      permissions = {},
      ttlHours = 48,
      explicitConsent = true,
    } = req.body || {};

    if (!caregiver_name || !String(caregiver_name).trim()) {
      return res.status(400).json({ error: "Family member name is required" });
    }

    const cleanEmail = String(caregiver_email || "").trim().toLowerCase();
    if (!cleanEmail || !EMAIL_RE.test(cleanEmail)) {
      return res.status(400).json({ error: "Valid family member email address is required" });
    }

    if (explicitConsent === false) {
      return res.status(400).json({
        error: "Patient consent confirmation is required before sharing access",
      });
    }

    const selfPatient = await Patient.findById(req.auth.id).select("email is_demo").lean();
    if (selfPatient && String(selfPatient.email || "").toLowerCase() === cleanEmail) {
      return res.status(400).json({
        error: "You cannot invite your own patient email address as a family member",
      });
    }

    const existingActive = await FamilyCareLink.findOne({
      patient_id: req.auth.id,
      caregiver_email: cleanEmail,
      status: "active",
    }).lean();
    if (existingActive) {
      return res.status(409).json({
        error: "This family member already has active access. Update their permissions or revoke access below.",
      });
    }

    let inviteCode = generateInviteCode();
    while (await FamilyCareLink.exists({ invite_code: inviteCode })) {
      inviteCode = generateInviteCode();
    }

    const { rawToken, tokenHash } = generateInviteTokenPair();
    const clampedHours = Math.max(1, Math.min(168, Number(ttlHours) || 48));
    const expiresAt = new Date(Date.now() + clampedHours * 60 * 60 * 1000);
    const normalizedPerms = normalizePermissions(permissions);

    const existingFamilyUser = await FamilyMember.findOne({
      email: cleanEmail,
      is_demo: Boolean(req.auth.isDemo),
    })
      .select("_id name email")
      .lean();

    const link = await FamilyCareLink.create({
      patient_id: req.auth.id,
      caregiver_name: String(caregiver_name).trim(),
      caregiver_phone: String(caregiver_phone).trim(),
      caregiver_email: cleanEmail,
      relation: String(relation).trim() || "Family",
      invite_code: inviteCode,
      invite_token_hash: tokenHash,
      invite_expires_at: expiresAt,
      patient_approved: true,
      status: "pending",
      permissions: normalizedPerms,
      is_demo: Boolean(req.auth.isDemo),
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: "patient",
      action: "FAMILY_INVITE_CREATED",
      resourceType: "FamilyCareLink",
      resourceId: link._id,
      patientId: req.auth.id,
      metadata: {
        relation: link.relation,
        invitedEmail: maskEmail(cleanEmail),
        scopes: resolveScopeList(normalizedPerms),
        expiresAt,
      },
    });

    const inviteUrl = buildPublicInviteUrl(rawToken, req);
    return res.status(201).json({
      link: {
        ...link.toObject(),
        invite_token_hash: undefined,
      },
      inviteToken: rawToken,
      inviteUrl,
      inviteExpiresAt: expiresAt,
      existingAccountDetected: Boolean(existingFamilyUser),
    });
  } catch (err) {
    console.error("Create family invite error:", err);
    return res.status(500).json({ error: "Failed to create family invite" });
  }
});

router.get("/invites/pending-for-me", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "family" && req.auth.role !== "patient") {
      return res.status(403).json({ error: "Family or patient role required" });
    }
    let userEmail = req.auth.email;
    if (!userEmail) {
      const model = req.auth.role === "family" ? FamilyMember : Patient;
      const doc = await model.findById(req.auth.id).select("email").lean();
      userEmail = doc?.email;
    }
    if (!userEmail) return res.json({ pendingInvites: [] });

    const now = new Date();
    const invites = await FamilyCareLink.find({
      caregiver_email: String(userEmail).trim().toLowerCase(),
      status: "pending",
      $or: [{ invite_expires_at: null }, { invite_expires_at: { $gt: now } }],
    })
      .populate("patient_id", "name")
      .select("-invite_token_hash")
      .sort({ createdAt: -1 })
      .lean();

    return res.json({ pendingInvites: invites });
  } catch (err) {
    return res.status(500).json({ error: "Failed to check pending invitations" });
  }
});

router.post("/invites/accept", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "family" && req.auth.role !== "patient") {
      return res.status(403).json({
        error: "Caregiver must sign in with a Family or Patient ConsultOne account",
      });
    }

    const rawToken = String(req.body?.token || "").trim();
    const code = String(req.body?.inviteCode || "").trim().toUpperCase();
    if (!rawToken && !code) {
      return res.status(400).json({ error: "inviteCode or invitation token is required" });
    }

    const query = rawToken
      ? { invite_token_hash: hashInviteToken(rawToken) }
      : { invite_code: code };

    const link = await FamilyCareLink.findOne(query);
    if (!link) {
      return res.status(404).json({ error: "Invalid family invite" });
    }
    if (link.status === "revoked") {
      return res.status(410).json({ error: "This family invite was revoked" });
    }
    if (link.status === "active") {
      return res.status(409).json({ error: "This family invite was already accepted" });
    }
    if (isInviteExpired(link)) {
      return res.status(410).json({ error: "This family invite link has expired" });
    }
    if (String(link.patient_id) === String(req.auth.id)) {
      return res
        .status(400)
        .json({ error: "You cannot accept your own family invite" });
    }

    // Resolve signed-in user's email and enforce email binding if invite targeted a specific email
    const model = req.auth.role === "family" ? FamilyMember : Patient;
    const actorDoc = await model.findById(req.auth.id).select("email name").lean();
    const actorEmail = String(actorDoc?.email || req.auth.email || "").trim().toLowerCase();
    const invitedEmail = String(link.caregiver_email || "").trim().toLowerCase();
    if (invitedEmail && actorEmail && invitedEmail !== actorEmail) {
      return res.status(403).json({
        error: `This invite belongs to ${maskEmail(invitedEmail)}. Sign in with that account.`,
      });
    }

    const now = new Date();
    if (req.auth.role === "family") {
      link.caregiver_family_id = req.auth.id;
    } else {
      link.caregiver_patient_id = req.auth.id;
    }
    if (actorDoc?.name) {
      link.caregiver_name = actorDoc.name;
    }
    link.status = "active";
    link.patient_approved = true;
    link.accepted_at = now;
    link.invite_token_hash = null;
    await link.save();

    await ConsentRecord.findOneAndUpdate(
      {
        patient_id: link.patient_id,
        consent_type: "family_care_access",
        grantee_user_id: String(req.auth.id),
      },
      {
        $set: {
          granted: true,
          grantee_role: "family",
          scope: resolveScopeList(link.permissions),
          notes: `${link.caregiver_name} (${link.relation}) linked to Family Care.`,
          granted_at: now,
          revoked_at: null,
          updated_by_id: String(link.patient_id),
          updated_by_role: "patient",
          is_demo: Boolean(link.is_demo),
        },
      },
      { upsert: true }
    );

    await notifyAuthorizedFamily({
      patientId: link.patient_id,
      category: "access_update",
      title: "Family Caregiver Connected",
      body: `${link.caregiver_name} (${link.relation}) joined your Family Care circle.`,
      excludeUserId: req.auth.id,
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "FAMILY_ACCESS_ACCEPTED",
      resourceType: "FamilyCareLink",
      resourceId: link._id,
      patientId: link.patient_id,
    });

    const populated = await FamilyCareLink.findById(link._id)
      .populate("patient_id", "name email")
      .select("-invite_token_hash")
      .lean();

    return res.json({ link: populated });
  } catch (err) {
    console.error("Accept family invite error:", err);
    return res.status(500).json({ error: "Failed to accept invite" });
  }
});

router.get("/access", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role === "family") {
      const links = await FamilyCareLink.find({
        caregiver_family_id: req.auth.id,
        status: "active",
        patient_approved: true,
      })
        .populate("patient_id", "name email phoneNo")
        .select("-invite_token_hash")
        .sort({ accepted_at: -1 })
        .lean();

      const activeConsented = [];
      for (const l of links) {
        const pid = l.patient_id?._id || l.patient_id;
        if (await isConsentActive(pid, "family_care_access", req.auth.id)) {
          activeConsented.push(l);
        }
      }

      return res.json({
        selfId: req.auth.id,
        role: "family",
        myCaregivers: [],
        caringFor: activeConsented,
      });
    }

    if (req.auth.role !== "patient") {
      return res.status(403).json({ error: "Patient or family access required" });
    }

    const [myCaregivers, caringForRaw] = await Promise.all([
      FamilyCareLink.find({
        patient_id: req.auth.id,
      })
        .populate("caregiver_patient_id", "name email phoneNo")
        .populate("caregiver_family_id", "name email phoneNo")
        .select("-invite_token_hash")
        .sort({ createdAt: -1 })
        .lean(),
      FamilyCareLink.find({
        caregiver_patient_id: req.auth.id,
        status: "active",
        patient_approved: true,
      })
        .populate("patient_id", "name email phoneNo")
        .select("-invite_token_hash")
        .sort({ accepted_at: -1 })
        .lean(),
    ]);

    const caringFor = [];
    for (const l of caringForRaw) {
      const pid = l.patient_id?._id || l.patient_id;
      if (await isConsentActive(pid, "family_care_access", req.auth.id)) {
        caringFor.push(l);
      }
    }

    return res.json({ selfId: req.auth.id, role: "patient", myCaregivers, caringFor });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load family access" });
  }
});

router.put("/access/:linkId", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "patient") {
      return res
        .status(403)
        .json({ error: "Only the patient can modify, approve, or revoke access" });
    }

    const link = await FamilyCareLink.findById(req.params.linkId);
    if (!link) {
      return res.status(404).json({ error: "Family link not found" });
    }
    if (String(link.patient_id) !== String(req.auth.id)) {
      return res
        .status(403)
        .json({ error: "Only the owning patient can modify or revoke access" });
    }

    const { status, permissions, patient_approved } = req.body || {};
    const now = new Date();

    if (status === "revoked" || patient_approved === false) {
      link.status = "revoked";
      link.patient_approved = false;
      link.revoked_at = now;
      link.invite_token_hash = null;
    } else if (status === "active" || patient_approved === true) {
      link.patient_approved = true;
      if (link.caregiver_family_id || link.caregiver_patient_id) {
        link.status = "active";
        link.revoked_at = null;
      }
    }

    if (permissions && typeof permissions === "object") {
      link.permissions = normalizePermissions({
        ...link.permissions?.toObject?.(),
        ...link.permissions,
        ...permissions,
      });
    }

    await link.save();

    const granteeId = link.caregiver_family_id || link.caregiver_patient_id;
    if (granteeId) {
      const isRevoked = link.status === "revoked" || !link.patient_approved;
      await ConsentRecord.findOneAndUpdate(
        {
          patient_id: link.patient_id,
          consent_type: "family_care_access",
          grantee_user_id: String(granteeId),
        },
        {
          $set: {
            granted: !isRevoked,
            grantee_role: "family",
            scope: resolveScopeList(link.permissions),
            ...(isRevoked ? { revoked_at: now } : { granted_at: now, revoked_at: null }),
            updated_by_id: String(req.auth.id),
            updated_by_role: "patient",
            is_demo: Boolean(link.is_demo),
          },
        },
        { upsert: true }
      );
    }

    const action =
      link.status === "revoked"
        ? "FAMILY_ACCESS_REVOKED"
        : patient_approved === true
          ? "FAMILY_ACCESS_APPROVED"
          : "FAMILY_ACCESS_UPDATED";

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action,
      resourceType: "FamilyCareLink",
      resourceId: link._id,
      patientId: link.patient_id,
      metadata: {
        status: link.status,
        patientApproved: link.patient_approved,
        scopes: resolveScopeList(link.permissions),
      },
    });

    recordCareEvent({
      patientId: link.patient_id,
      eventType: "consent_updated",
      sourceModule: "consent",
      actorId: req.auth.id,
      actorRole: "patient",
      title:
        link.status === "revoked"
          ? `Family Access Revoked: ${link.caregiver_name}`
          : `Family Permissions Updated: ${link.caregiver_name}`,
      description:
        link.status === "revoked"
          ? "Patient immediately revoked Family Care access."
          : `Active scopes: ${resolveScopeList(link.permissions).join(", ")}`,
      severity: "info",
      isDemo: Boolean(link.is_demo),
    }).catch(() => {});

    return res.json({ link });
  } catch (err) {
    console.error("Update family access error:", err);
    return res.status(500).json({ error: "Failed to update family access" });
  }
});

// ─── 1B. Dedicated Consent-Filtered Family Dashboard ──────────────────────────

async function handleFamilyDashboard(req, res) {
  try {
    if (req.auth.role !== "family" && req.auth.role !== "patient") {
      return res.status(403).json({
        error: "Family Portal dashboard is reserved for linked family members",
      });
    }

    const linkQuery =
      req.auth.role === "family"
        ? { caregiver_family_id: req.auth.id, status: "active", patient_approved: true }
        : { caregiver_patient_id: req.auth.id, status: "active", patient_approved: true };

    const allLinks = await FamilyCareLink.find(linkQuery)
      .populate("patient_id", "name")
      .sort({ accepted_at: -1 })
      .lean();

    const activeLinks = [];
    for (const l of allLinks) {
      const pid = String(l.patient_id?._id || l.patient_id || "");
      if (!pid) continue;
      if (await isConsentActive(pid, "family_care_access", req.auth.id)) {
        activeLinks.push({
          linkId: String(l._id),
          patientId: pid,
          patientName: l.patient_id?.name || "Patient",
          relation: l.relation,
          permissions: l.permissions,
        });
      }
    }

    const requestedPid = req.params.patientId || req.query.patientId;
    if (requestedPid) {
      if (!mongoose.Types.ObjectId.isValid(requestedPid)) {
        return res.status(400).json({ error: "Invalid patientId" });
      }
      const access = await verifyCareAccess({
        actorId: req.auth.id,
        actorRole: req.auth.role,
        patientId: requestedPid,
      });
      if (!access.allowed || !access.link) {
        return res.status(access.status || 403).json({
          error: access.error || "Consent revoked or no authorized access to this patient",
          revoked: true,
        });
      }
      const dashboard = await buildFamilyDashboardData({
        patientId: requestedPid,
        actorId: req.auth.id,
        link: access.link,
      });
      await logAudit({
        actorId: req.auth.id,
        actorRole: req.auth.role,
        action: "FAMILY_DASHBOARD_VIEWED",
        resourceType: "FamilyDashboard",
        patientId: requestedPid,
      });
      return res.json({
        linkedPatients: activeLinks,
        selectedPatientId: String(requestedPid),
        dashboard,
      });
    }

    if (!activeLinks.length) {
      return res.json({
        linkedPatients: [],
        selectedPatientId: null,
        dashboard: null,
      });
    }

    const firstPid = activeLinks[0].patientId;
    const access = await verifyCareAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: firstPid,
    });
    if (!access.allowed || !access.link) {
      return res.json({
        linkedPatients: [],
        selectedPatientId: null,
        dashboard: null,
      });
    }

    const dashboard = await buildFamilyDashboardData({
      patientId: firstPid,
      actorId: req.auth.id,
      link: access.link,
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "FAMILY_DASHBOARD_VIEWED",
      resourceType: "FamilyDashboard",
      patientId: firstPid,
    });

    return res.json({
      linkedPatients: activeLinks,
      selectedPatientId: firstPid,
      dashboard,
    });
  } catch (err) {
    console.error("Family dashboard error:", err);
    return res.status(500).json({ error: "Failed to load family dashboard" });
  }
}

router.get(["/dashboard", "/dashboard/:patientId"], requireAnyRole, handleFamilyDashboard);

router.post("/auth/fcm", requireAnyRole, async (req, res) => {
  try {
    if (req.auth.role !== "family") {
      return res.status(403).json({ error: "Family role required" });
    }
    const fcmToken = String(req.body?.fcmToken || "").trim();
    if (!fcmToken) return res.status(400).json({ error: "fcmToken is required" });
    await FamilyMember.findByIdAndUpdate(req.auth.id, { $set: { fcmToken } });
    return res.json({ ok: true });
  } catch (err) {
    return res.status(500).json({ error: "Failed to save FCM token" });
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

    const statusSnapshot = await getCarePatientStatus(
      req.params.patientId,
      access.link
    );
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
      !(req.auth.role === "patient" && String(req.auth.id) === String(req.params.patientId))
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
    if (req.auth.role !== "nurse") {
      return res.status(403).json({
        error: "Only the assigned active primary nurse may view patient care threads",
      });
    }

    const assignedLinks = await PatientNurseAssignment.find({
      nurse_id: req.auth.id,
      status: "active",
    })
      .select("patient_id")
      .lean();
    const assignedPatientIds = assignedLinks.map((a) => a.patient_id);

    const recentMsgs = await FamilyNurseMessage.find({
      patient_id: { $in: assignedPatientIds },
    })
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
        (m.sender_role === "caregiver" ||
          m.sender_role === "family" ||
          m.sender_role === "patient")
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

    return res.json({ messages, relationRole: access.relationRole });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load messages" });
  }
});

router.post("/messages/:patientId", requireAnyRole, async (req, res) => {
  try {
    const access = await verifyPrivateChatAccess({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      patientId: req.params.patientId,
    });
    if (!access.allowed) {
      return res.status(access.status).json({ error: access.error });
    }

    const { message, urgent = false } = req.body;
    if (!message || !String(message).trim()) {
      return res.status(400).json({ error: "message is required" });
    }

    let senderName = "Family Member";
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
      assigned_nurse_id:
        access.activeAssignment?.nurse_id?._id ||
        access.activeAssignment?.nurse_id ||
        null,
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
    let patientId =
      req.params.patientId ||
      req.query.patientId ||
      (req.auth.role === "patient" ? req.auth.id : null);

    if (!patientId && req.auth.role === "family") {
      const firstLink = await FamilyCareLink.findOne({
        caregiver_family_id: req.auth.id,
        status: "active",
        patient_approved: true,
      }).lean();
      patientId = firstLink?.patient_id ? String(firstLink.patient_id) : null;
    }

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
