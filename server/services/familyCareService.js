const crypto = require("crypto");
const Patient = require("../model/patientModel");
const FamilyMember = require("../model/familyMemberModel");
const FamilyCareLink = require("../model/familyCareLinkModel");
const PatientMedicalProfile = require("../model/patientMedicalProfileModel");
const MedicalReport = require("../model/medicalReportModel");
const CareStatusNotification = require("../model/careStatusNotificationModel");
const ErSession = require("../model/erSessionModel");
const Consultation = require("../model/consultationModel");
const CareReminder = require("../model/careReminderModel");
const ConsentRecord = require("../model/consentRecordModel");
const { isConsentActive } = require("./consentService");
const { buildPatientTimeline } = require("./healthIntelligenceService");
const admin = require("../configuration/firebase");

function generateInviteCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  let code = "FAM-";
  for (let i = 0; i < 6; i++) {
    code += chars[Math.floor(Math.random() * chars.length)];
  }
  return code;
}

function generateInviteTokenPair() {
  const rawToken = crypto.randomBytes(24).toString("hex");
  const tokenHash = hashInviteToken(rawToken);
  return { rawToken, tokenHash };
}

function hashInviteToken(rawToken) {
  return crypto.createHash("sha256").update(String(rawToken || "")).digest("hex");
}

function isInviteExpired(link) {
  if (!link?.invite_expires_at) return false;
  return new Date(link.invite_expires_at).getTime() <= Date.now();
}

function buildPublicInviteUrl(rawToken, req) {
  const configured = (process.env.FRONTEND_PUBLIC_URL || "").trim().replace(/\/+$/, "");
  const baseUrl = configured || "https://add-android-app-d7a3f.web.app";
  return `${baseUrl}/app#/family-invite?token=${encodeURIComponent(rawToken)}`;
}

function resolveScopeList(permissions = {}) {
  const list = [];
  if (permissions.view_profile !== false && permissions.view_status !== false) list.push("profile");
  if (permissions.view_appointments !== false && permissions.view_status !== false) list.push("appointments");
  if (permissions.view_reports) list.push("reports");
  if (permissions.view_timeline !== false && permissions.view_status !== false) list.push("timeline");
  if (permissions.view_notifications !== false && permissions.view_status !== false) list.push("notifications");
  if (permissions.message_nurse !== false) list.push("nurse_chat");
  if (permissions.manage_reminders !== false) list.push("reminders");
  return list;
}

function hasCarePermission(link, permissionKey) {
  if (!permissionKey) return true;
  const perms = link?.permissions || {};
  if (perms[permissionKey] === false) return false;
  if (perms[permissionKey] === true) return true;
  // Backward compatibility for legacy links before granular keys were added
  if (["view_profile", "view_appointments", "view_timeline", "view_notifications"].includes(permissionKey)) {
    return perms.view_status !== false;
  }
  return false;
}

/**
 * Verifies whether actorId/actorRole may access target patientId under Family Care rules.
 * Checks explicit link ownership, patient approval, permission scope, and active ConsentRecord.
 */
async function verifyCareAccess({
  actorId,
  actorRole,
  patientId,
  requiredPermission = null,
}) {
  if (!patientId) {
    return { allowed: false, status: 400, error: "patientId is required" };
  }

  if (actorRole === "doctor" || actorRole === "nurse" || actorRole === "admin") {
    return { allowed: true, relationRole: actorRole, link: null };
  }

  if (actorRole === "patient" && String(actorId) === String(patientId)) {
    return { allowed: true, relationRole: "patient", link: null };
  }

  if (actorRole === "patient" || actorRole === "family") {
    const consentOk = await isConsentActive(patientId, "family_care_access", actorId);
    if (!consentOk) {
      return {
        allowed: false,
        status: 403,
        error: "Family care consent was revoked by the patient",
      };
    }

    const actorQuery =
      actorRole === "family"
        ? { caregiver_family_id: actorId }
        : {
            $or: [
              { caregiver_patient_id: actorId },
              { caregiver_family_id: actorId },
            ],
          };

    const link = await FamilyCareLink.findOne({
      patient_id: patientId,
      status: "active",
      patient_approved: true,
      ...actorQuery,
    }).lean();

    if (!link) {
      return {
        allowed: false,
        status: 403,
        error: "You are not authorized for this patient's Family Care records",
      };
    }

    if (requiredPermission && !hasCarePermission(link, requiredPermission)) {
      return {
        allowed: false,
        status: 403,
        error: `Family member does not have '${requiredPermission}' permission`,
      };
    }

    return {
      allowed: true,
      relationRole: actorRole === "family" ? "family" : "caregiver",
      link,
    };
  }

  return { allowed: false, status: 403, error: "Unauthorized role" };
}

/**
 * Sends in-app CareStatusNotification + best-effort FCM push to patient and authorized family/caregivers.
 */
async function notifyAuthorizedFamily({
  patientId,
  category = "general",
  title,
  body,
  metadata = {},
  includePatient = true,
  excludeUserId = null,
}) {
  const [patient, links] = await Promise.all([
    Patient.findById(patientId).select("name fcmToken").lean(),
    FamilyCareLink.find({
      patient_id: patientId,
      status: "active",
      patient_approved: true,
      $or: [
        { caregiver_patient_id: { $ne: null } },
        { caregiver_family_id: { $ne: null } },
      ],
    })
      .select("caregiver_patient_id caregiver_family_id permissions")
      .lean(),
  ]);

  const recipientPatientIds = new Set();
  const recipientFamilyIds = new Set();

  if (includePatient && patient) recipientPatientIds.add(String(patientId));
  for (const l of links) {
    if (!hasCarePermission(l, "view_notifications")) continue;
    if (l.caregiver_patient_id) recipientPatientIds.add(String(l.caregiver_patient_id));
    if (l.caregiver_family_id) recipientFamilyIds.add(String(l.caregiver_family_id));
  }
  if (excludeUserId) {
    recipientPatientIds.delete(String(excludeUserId));
    recipientFamilyIds.delete(String(excludeUserId));
  }

  const allRecipientIds = [...new Set([...recipientPatientIds, ...recipientFamilyIds])];
  if (!allRecipientIds.length) return [];

  const docs = allRecipientIds.map((uid) => ({
    patient_id: patientId,
    recipient_user_id: uid,
    category,
    title,
    body,
    metadata,
  }));

  const created = await CareStatusNotification.insertMany(docs);

  // Best-effort Firebase FCM notification
  try {
    if (admin?.apps?.length) {
      const [patTokens, famTokens] = await Promise.all([
        recipientPatientIds.size
          ? Patient.find({
              _id: { $in: [...recipientPatientIds] },
              fcmToken: { $ne: null },
            })
              .select("fcmToken")
              .lean()
          : [],
        recipientFamilyIds.size
          ? FamilyMember.find({
              _id: { $in: [...recipientFamilyIds] },
              fcmToken: { $ne: null },
            })
              .select("fcmToken")
              .lean()
          : [],
      ]);

      const tokens = [...patTokens, ...famTokens].map((u) => u.fcmToken).filter(Boolean);
      if (tokens.length) {
        await admin.messaging().sendEachForMulticast({
          tokens,
          notification: { title, body },
          data: {
            type: "family_care_status",
            patientId: String(patientId),
            category,
          },
        });
      }
    }
  } catch (fcmErr) {
    console.warn("Family Care FCM warning:", fcmErr.message);
  }

  return created;
}

/**
 * Builds live sanitized status summary for a patient (ER queue, consultations, reminders).
 */
async function getCarePatientStatus(patientId, link = null) {
  const canAppointments = !link || hasCarePermission(link, "view_appointments");
  const [patient, activeEr, recentConsults, upcomingReminders] =
    await Promise.all([
      Patient.findById(patientId).select("name createdAt").lean(),
      ErSession.findOne({ patient_id: patientId })
        .sort({ createdAt: -1 })
        .populate("hospital_id", "name city")
        .lean(),
      canAppointments
        ? Consultation.find({ patient_id: patientId })
            .sort({ createdAt: -1 })
            .limit(6)
            .populate("doctor_id", "name speciality")
            .select("type status createdAt updatedAt doctor_id ai_summary")
            .lean()
        : [],
      CareReminder.find({ patient_id: patientId, status: "pending" })
        .sort({ due_at: 1 })
        .limit(8)
        .lean(),
    ]);

  if (!patient) return null;

  return {
    patient: { _id: patient._id, name: patient.name },
    activeEr: activeEr
      ? {
          _id: activeEr._id,
          checkInCode: activeEr.checkInCode,
          hospitalName: activeEr.hospital_id?.name || "ER",
          status: activeEr.status,
          severity: activeEr.severity,
          queue_position: activeEr.queue_position,
          updatedAt: activeEr.updatedAt,
        }
      : null,
    recentConsultations: recentConsults.map((c) => ({
      _id: c._id,
      type: c.type,
      status: c.status,
      doctorName: c.doctor_id?.name || "Doctor",
      speciality: c.doctor_id?.speciality || "",
      createdAt: c.createdAt,
      updatedAt: c.updatedAt,
      patientSummary:
        c.ai_summary?.patient_takeaways ||
        c.ai_summary?.follow_up_notes ||
        "",
    })),
    upcomingReminders,
  };
}

/**
 * Builds consent-filtered Family Member Dashboard payload for one linked patient.
 * Strips internal doctor/nurse clinical notes unless patient role holds direct clinical ownership.
 */
async function buildFamilyDashboardData({ patientId, actorId, link }) {
  const canProfile = hasCarePermission(link, "view_profile");
  const canAppointments = hasCarePermission(link, "view_appointments");
  const canReports = hasCarePermission(link, "view_reports");
  const canTimeline = hasCarePermission(link, "view_timeline");
  const canNotifications = hasCarePermission(link, "view_notifications");

  const [
    patient,
    medProfile,
    activeEr,
    consults,
    reports,
    timelinePayload,
    notifications,
    reminders,
    consentRec,
  ] = await Promise.all([
    Patient.findById(patientId).select("name email phoneNo createdAt").lean(),
    canProfile
      ? PatientMedicalProfile.findOne({ patient_id: patientId }).lean()
      : null,
    ErSession.findOne({ patient_id: patientId })
      .sort({ createdAt: -1 })
      .populate("hospital_id", "name city")
      .lean(),
    canAppointments
      ? Consultation.find({ patient_id: patientId })
          .sort({ createdAt: -1 })
          .limit(10)
          .populate("doctor_id", "name speciality")
          .select("type status createdAt updatedAt doctor_id ai_summary")
          .lean()
      : [],
    canReports
      ? MedicalReport.find({ patient_id: patientId })
          .sort({ report_date: -1, createdAt: -1 })
          .limit(15)
          .select("-clinician_notes")
          .lean()
      : [],
    canTimeline ? buildPatientTimeline(patientId) : null,
    canNotifications
      ? CareStatusNotification.find({
          patient_id: patientId,
          recipient_user_id: String(actorId),
        })
          .sort({ createdAt: -1 })
          .limit(25)
          .lean()
      : [],
    CareReminder.find({ patient_id: patientId })
      .sort({ status: 1, due_at: 1 })
      .limit(12)
      .lean(),
    ConsentRecord.findOne({
      patient_id: patientId,
      consent_type: "family_care_access",
      $or: [
        { grantee_user_id: String(actorId) },
        { grantee_user_id: null },
      ],
    })
      .sort({ updatedAt: -1 })
      .lean(),
  ]);

  if (!patient) return null;

  // Strip internal clinician/nurse notes from timeline before sending to family member
  const sanitizedTimeline = (timelinePayload?.timeline || []).map((ev) => {
    const md = { ...(ev.metadata || {}) };
    delete md.clinician_notes;
    delete md.nurse_notes;
    delete md.doctorFileUrl;
    return { ...ev, metadata: md };
  });

  return {
    linkId: String(link._id),
    relation: link.relation,
    consentStatus: {
      approved: Boolean(link.patient_approved && link.status === "active"),
      grantedScopes: resolveScopeList(link.permissions),
      permissions: link.permissions,
      grantedAt: consentRec?.granted_at || link.accepted_at || link.createdAt,
      consentRecordId: consentRec?._id ? String(consentRec._id) : null,
    },
    profile: canProfile
      ? {
          _id: patient._id,
          name: patient.name,
          phoneNo: patient.phoneNo || "",
          email: patient.email || "",
          blood_group: medProfile?.blood_group || "",
          allergies: medProfile?.allergies || [],
          chronic_conditions: medProfile?.chronic_conditions || [],
          current_medications: medProfile?.current_medications || [],
          emergency_contact: medProfile?.emergency_contact || null,
        }
      : { _id: patient._id, name: patient.name, restricted: true },
    activeEr: activeEr
      ? {
          _id: activeEr._id,
          checkInCode: activeEr.checkInCode,
          hospitalName: activeEr.hospital_id?.name || "ER",
          status: activeEr.status,
          severity: activeEr.severity,
          queue_position: activeEr.queue_position,
          updatedAt: activeEr.updatedAt,
        }
      : null,
    appointments: canAppointments
      ? consults.map((c) => ({
          _id: c._id,
          type: c.type,
          status: c.status,
          doctorName: c.doctor_id?.name || "Doctor",
          speciality: c.doctor_id?.speciality || "",
          createdAt: c.createdAt,
          updatedAt: c.updatedAt,
          patientSummary:
        c.ai_summary?.patient_takeaways ||
        c.ai_summary?.follow_up_notes ||
        "",
        }))
      : null,
    reports: canReports ? reports : null,
    timeline: canTimeline ? sanitizedTimeline.slice(0, 30) : null,
    notifications: canNotifications ? notifications : null,
    reminders,
  };
}

module.exports = {
  generateInviteCode,
  generateInviteTokenPair,
  hashInviteToken,
  isInviteExpired,
  buildPublicInviteUrl,
  resolveScopeList,
  hasCarePermission,
  verifyCareAccess,
  notifyAuthorizedFamily,
  getCarePatientStatus,
  buildFamilyDashboardData,
};
