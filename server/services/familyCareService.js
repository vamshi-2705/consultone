const Patient = require("../model/patientModel");
const FamilyCareLink = require("../model/familyCareLinkModel");
const CareStatusNotification = require("../model/careStatusNotificationModel");
const ErSession = require("../model/erSessionModel");
const Consultation = require("../model/consultationModel");
const CareReminder = require("../model/careReminderModel");
const { isConsentActive } = require("./consentService");
const admin = require("../configuration/firebase");

function generateInviteCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  let code = "FAM-";
  for (let i = 0; i < 6; i++) {
    code += chars[Math.floor(Math.random() * chars.length)];
  }
  return code;
}

/**
 * Verifies whether actorId/actorRole may access target patientId under Family Care rules.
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

  if (actorRole === "patient") {
    const consentOk = await isConsentActive(patientId, "family_care_access", actorId);
    if (!consentOk) {
      return {
        allowed: false,
        status: 403,
        error: "Family care consent was revoked by the patient",
      };
    }

    const link = await FamilyCareLink.findOne({
      patient_id: patientId,
      caregiver_patient_id: actorId,
      status: "active",
    }).lean();

    if (!link) {
      return {
        allowed: false,
        status: 403,
        error: "You are not authorized for this patient's Family Care records",
      };
    }

    if (
      requiredPermission &&
      link.permissions?.[requiredPermission] !== true
    ) {
      return {
        allowed: false,
        status: 403,
        error: `Caregiver does not have '${requiredPermission}' permission`,
      };
    }

    return { allowed: true, relationRole: "caregiver", link };
  }

  return { allowed: false, status: 403, error: "Unauthorized role" };
}

/**
 * Sends in-app CareStatusNotification + best-effort FCM push to patient and authorized caregivers.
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
      caregiver_patient_id: { $ne: null },
      "permissions.view_status": true,
    })
      .select("caregiver_patient_id")
      .lean(),
  ]);

  const recipientSet = new Set();
  if (includePatient && patient) recipientSet.add(String(patientId));
  for (const l of links) {
    if (l.caregiver_patient_id) {
      recipientSet.add(String(l.caregiver_patient_id));
    }
  }
  if (excludeUserId) {
    recipientSet.delete(String(excludeUserId));
  }

  const recipientIds = [...recipientSet];
  if (!recipientIds.length) return [];

  const docs = recipientIds.map((uid) => ({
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
      const users = await Patient.find({
        _id: { $in: recipientIds },
        fcmToken: { $ne: null },
      })
        .select("fcmToken")
        .lean();

      const tokens = users.map((u) => u.fcmToken).filter(Boolean);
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
async function getCarePatientStatus(patientId) {
  const [patient, activeEr, recentConsults, upcomingReminders] =
    await Promise.all([
      Patient.findById(patientId).select("name createdAt").lean(),
      ErSession.findOne({ patient_id: patientId })
        .sort({ createdAt: -1 })
        .populate("hospital_id", "name city")
        .lean(),
      Consultation.find({ patient_id: patientId })
        .sort({ createdAt: -1 })
        .limit(4)
        .populate("doctor_id", "name speciality")
        .select("type status createdAt updatedAt doctor_id")
        .lean(),
      CareReminder.find({ patient_id: patientId, status: "pending" })
        .sort({ due_at: 1 })
        .limit(5)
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
    })),
    upcomingReminders,
  };
}

module.exports = {
  generateInviteCode,
  verifyCareAccess,
  notifyAuthorizedFamily,
  getCarePatientStatus,
};
