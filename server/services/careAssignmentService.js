const Patient = require("../model/patientModel");
const { NurseModel } = require("../model/nurseModel");
const { DoctorModel } = require("../model/doctorModel");
const PatientNurseAssignment = require("../model/patientNurseAssignmentModel");
const CareTask = require("../model/careTaskModel");
const CareStatusNotification = require("../model/careStatusNotificationModel");
const ClinicalHandoff = require("../model/clinicalHandoffModel");
const Consultation = require("../model/consultationModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");
const { verifyCareAccess, notifyAuthorizedFamily } = require("./familyCareService");
const { recordCareEvent } = require("./careLoopService");
const { logAudit } = require("./auditService");
const { demoFilter } = require("./demoIsolation");
const admin = require("../configuration/firebase");

async function sendDirectUserNotification({
  patientId,
  recipientId,
  fcmToken = null,
  category = "assignment",
  title,
  body,
  metadata = {},
}) {
  if (!recipientId) return null;
  const doc = await CareStatusNotification.create({
    patient_id: patientId,
    recipient_user_id: String(recipientId),
    category,
    title,
    body,
    metadata,
  });

  if (fcmToken && admin?.apps?.length) {
    try {
      await admin.messaging().send({
        token: fcmToken,
        notification: { title, body },
        data: {
          type: category,
          patientId: String(patientId),
        },
      });
    } catch (fcmErr) {
      console.warn("Direct FCM notify warning:", fcmErr.message);
    }
  }
  return doc;
}

async function getActiveAssignmentForPatient(patientId) {
  if (!patientId) return null;
  return PatientNurseAssignment.findOne({
    patient_id: patientId,
    status: "active",
  })
    .populate("nurse_id", "name email phone hospital_id isActive")
    .lean();
}

async function isAssignedPrimaryNurse(nurseId, patientId) {
  if (!nurseId || !patientId) return null;
  return PatientNurseAssignment.findOne({
    patient_id: patientId,
    nurse_id: nurseId,
    status: "active",
  }).lean();
}

async function getNurseWorkloadSummary(hospitalId = null, isDemo = false) {
  const iso = demoFilter(isDemo);
  const nurseQuery = {
    isActive: true,
    ...iso,
    ...(hospitalId ? { hospital_id: hospitalId } : {}),
  };

  const [nurses, activeCounts] = await Promise.all([
    NurseModel.find(nurseQuery).select("_id name email phone hospital_id is_demo").lean(),
    PatientNurseAssignment.aggregate([
      { $match: { status: "active", ...iso } },
      { $group: { _id: "$nurse_id", activePatients: { $sum: 1 } } },
    ]),
  ]);

  const countMap = new Map(activeCounts.map((c) => [String(c._id), c.activePatients]));
  return nurses.map((n) => {
    const activePatients = countMap.get(String(n._id)) || 0;
    return {
      _id: n._id,
      name: n.name,
      email: n.email,
      phone: n.phone || "",
      hospital_id: n.hospital_id,
      activePatients,
      availability: activePatients >= 8 ? "high_load" : activePatients >= 4 ? "moderate" : "available",
    };
  });
}

/**
 * Atomically assigns exactly ONE active primary nurse to a patient.
 * Preserves history by transitioning prior active assignment to 'reassigned'.
 */
async function assignPrimaryNurse({
  patientId,
  nurseId,
  actorId,
  actorRole,
  actorName = "Coordinator",
  reason = "",
  notes = "",
  allowReassign = true,
}) {
  if (!patientId || !nurseId) {
    const err = new Error("patientId and nurseId are required");
    err.status = 400;
    throw err;
  }

  const [patient, nurse] = await Promise.all([
    Patient.findById(patientId).select("_id name email is_demo fcmToken").lean(),
    NurseModel.findById(nurseId).select("_id name email phone hospital_id isActive is_demo fcmToken").lean(),
  ]);

  if (!patient) {
    const err = new Error("Patient not found");
    err.status = 404;
    throw err;
  }
  if (!nurse || !nurse.isActive) {
    const err = new Error("Active nurse not found");
    err.status = 404;
    throw err;
  }
  if (Boolean(patient.is_demo) !== Boolean(nurse.is_demo)) {
    const err = new Error("Demo and production accounts cannot be mixed across assignments");
    err.status = 403;
    throw err;
  }

  const existing = await PatientNurseAssignment.findOne({
    patient_id: patientId,
    status: "active",
  });

  if (existing && String(existing.nurse_id) === String(nurseId)) {
    const populated = await PatientNurseAssignment.findById(existing._id)
      .populate("patient_id", "name email phoneNo")
      .populate("nurse_id", "name email phone")
      .lean();
    return { assignment: populated, previousAssignment: null, alreadyAssigned: true };
  }

  if (existing && !allowReassign) {
    const err = new Error("Patient already has an active primary nurse assigned");
    err.status = 409;
    throw err;
  }

  const now = new Date();
  let previousAssignment = null;
  if (existing) {
    previousAssignment = await PatientNurseAssignment.findOneAndUpdate(
      { _id: existing._id, status: "active" },
      {
        $set: {
          status: "reassigned",
          ended_at: now,
          reassignment_reason: String(reason || `Reassigned by ${actorRole}`).trim(),
        },
      },
      { returnDocument: "after" }
    ).lean();
  }

  const hospital = await ensureDefaultHospital();
  const hospitalId = nurse.hospital_id || hospital._id;

  let created;
  try {
    created = await PatientNurseAssignment.create({
      hospital_id: hospitalId,
      patient_id: patient._id,
      nurse_id: nurse._id,
      status: "active",
      assigned_by_id: String(actorId),
      assigned_by_role: actorRole,
      assigned_by_name: actorName || actorRole,
      reassignment_reason: previousAssignment ? String(reason || "").trim() : "",
      notes: String(notes || "").trim(),
      assigned_at: now,
      is_demo: Boolean(patient.is_demo),
    });
  } catch (err) {
    if (err && err.code === 11000) {
      const conflictErr = new Error(
        "Concurrent assignment conflict: patient already has an active primary nurse"
      );
      conflictErr.status = 409;
      throw conflictErr;
    }
    throw err;
  }

  // Route open CareLoop nursing tasks for this patient to the new primary nurse
  await CareTask.updateMany(
    {
      patient_id: patient._id,
      assigned_role: "nurse",
      status: { $in: ["pending", "acknowledged", "in_progress", "escalated"] },
    },
    {
      $set: {
        assigned_to_id: String(nurse._id),
        assigned_to_name: nurse.name,
      },
    }
  );

  await logAudit({
    actorId: String(actorId),
    actorRole,
    action: previousAssignment ? "PRIMARY_NURSE_REASSIGNED" : "PRIMARY_NURSE_ASSIGNED",
    resourceType: "PatientNurseAssignment",
    resourceId: created._id,
    patientId: patient._id,
    metadata: {
      nurseId: String(nurse._id),
      nurseName: nurse.name,
      previousNurseId: previousAssignment ? String(previousAssignment.nurse_id) : null,
      reason: String(reason || "").trim(),
    },
  });

  await recordCareEvent({
    hospitalId,
    patientId: patient._id,
    eventType: previousAssignment ? "nurse_reassigned" : "nurse_assigned",
    sourceModule: "nurse_station",
    actorId: String(actorId),
    actorRole,
    title: previousAssignment
      ? `Primary Nurse Reassigned: ${nurse.name}`
      : `Primary Nurse Assigned: ${nurse.name}`,
    description:
      reason ||
      `${nurse.name} is now the active primary nurse coordinating care for ${patient.name}.`,
    severity: "info",
    payload: {
      assignmentId: String(created._id),
      nurseId: String(nurse._id),
      nurseName: nurse.name,
    },
    isDemo: Boolean(patient.is_demo),
  });

  // Notify Patient (+ consented family), and notify assigned Nurse
  await Promise.all([
    notifyAuthorizedFamily({
      patientId: patient._id,
      category: "assignment",
      title: previousAssignment
        ? `Primary Nurse Updated: ${nurse.name}`
        : `Primary Nurse Assigned: ${nurse.name}`,
      body: `${nurse.name} is now assigned as your primary care nurse.`,
      includePatient: true,
    }),
    sendDirectUserNotification({
      patientId: patient._id,
      recipientId: nurse._id,
      fcmToken: nurse.fcmToken,
      category: "assignment",
      title: `New Patient Assigned: ${patient.name}`,
      body: `You are now the active primary nurse for ${patient.name}.`,
      metadata: { assignmentId: String(created._id) },
    }),
  ]);

  const populated = await PatientNurseAssignment.findById(created._id)
    .populate("patient_id", "name email phoneNo")
    .populate("nurse_id", "name email phone")
    .lean();

  return { assignment: populated, previousAssignment, alreadyAssigned: false };
}

/**
 * Verifies strict 1-to-1 private patient-nurse chat access.
 * Allowed:
 * - Patient (own conversation only)
 * - Currently active assigned primary nurse ONLY
 * - Authorized linked Family Member (with active consent + message_nurse permission)
 * Denied (403): unassigned nurses, previous nurses, other patients, doctors, admins.
 */
async function verifyPrivateChatAccess({ actorId, actorRole, patientId }) {
  if (!patientId) {
    return { allowed: false, status: 400, error: "patientId is required" };
  }

  if (actorRole === "patient") {
    if (String(actorId) === String(patientId)) {
      const activeAssignment = await getActiveAssignmentForPatient(patientId);
      return {
        allowed: true,
        relationRole: "patient",
        activeAssignment,
        link: null,
      };
    }
    // Check if patient-to-patient caregiver
    const cgAccess = await verifyCareAccess({
      actorId,
      actorRole: "patient",
      patientId,
      requiredPermission: "message_nurse",
    });
    if (!cgAccess.allowed) {
      return {
        allowed: false,
        status: 403,
        error: "You cannot access another patient's private nurse conversation",
      };
    }
    const activeAssignment = await getActiveAssignmentForPatient(patientId);
    return {
      allowed: true,
      relationRole: "caregiver",
      activeAssignment,
      link: cgAccess.link,
    };
  }

  if (actorRole === "family") {
    const famAccess = await verifyCareAccess({
      actorId,
      actorRole: "family",
      patientId,
      requiredPermission: "message_nurse",
    });
    if (!famAccess.allowed) return famAccess;
    const activeAssignment = await getActiveAssignmentForPatient(patientId);
    return {
      allowed: true,
      relationRole: "family",
      activeAssignment,
      link: famAccess.link,
    };
  }

  if (actorRole === "nurse") {
    const assignment = await PatientNurseAssignment.findOne({
      patient_id: patientId,
      nurse_id: actorId,
      status: "active",
    })
      .populate("nurse_id", "name email phone")
      .lean();
    if (!assignment) {
      return {
        allowed: false,
        status: 403,
        error: "Access denied: you are not the active primary nurse assigned to this patient",
      };
    }
    return {
      allowed: true,
      relationRole: "nurse",
      activeAssignment: assignment,
      link: null,
    };
  }

  return {
    allowed: false,
    status: 403,
    error: "Private patient-nurse conversations are strictly restricted to the patient, assigned primary nurse, and consented family",
  };
}

/**
 * Verifies structured patient nursing record access.
 * - write = true: strictly assigned active primary nurse only.
 * - write = false: assigned primary nurse, patient self, consented family, or doctor with handoff/consultation link.
 */
async function verifyPatientRecordAccess({
  actorId,
  actorRole,
  patientId,
  write = false,
}) {
  if (!patientId) {
    return { allowed: false, status: 400, error: "patientId is required" };
  }

  if (actorRole === "nurse") {
    const assignment = await isAssignedPrimaryNurse(actorId, patientId);
    if (!assignment) {
      return {
        allowed: false,
        status: 403,
        error: "Only the patient's active assigned primary nurse can access or maintain nursing records",
      };
    }
    return { allowed: true, relationRole: "nurse", assignment };
  }

  if (write) {
    return {
      allowed: false,
      status: 403,
      error: "Only the assigned primary nurse may record or update nursing documentation",
    };
  }

  if (actorRole === "patient") {
    if (String(actorId) === String(patientId)) {
      return { allowed: true, relationRole: "patient" };
    }
    const fam = await verifyCareAccess({
      actorId,
      actorRole: "patient",
      patientId,
      requiredPermission: "view_timeline",
    });
    return fam.allowed
      ? { allowed: true, relationRole: "caregiver", isFamilyView: true }
      : { allowed: false, status: 403, error: fam.error || "Access denied" };
  }

  if (actorRole === "family") {
    const fam = await verifyCareAccess({
      actorId,
      actorRole: "family",
      patientId,
      requiredPermission: "view_timeline",
    });
    return fam.allowed
      ? { allowed: true, relationRole: "family", isFamilyView: true }
      : { allowed: false, status: 403, error: fam.error || "Consent required" };
  }

  if (actorRole === "doctor") {
    const [handoffExists, consultExists] = await Promise.all([
      ClinicalHandoff.exists({ patient_id: patientId, target_doctor_id: actorId }),
      Consultation.exists({ patient_id: patientId, doctor_id: actorId }),
    ]);
    if (!handoffExists && !consultExists) {
      return {
        allowed: false,
        status: 403,
        error: "Doctor access requires an assigned consultation or targeted clinical handoff for this patient",
      };
    }
    return { allowed: true, relationRole: "doctor" };
  }

  return { allowed: false, status: 403, error: "Unauthorized role" };
}

module.exports = {
  sendDirectUserNotification,
  getActiveAssignmentForPatient,
  isAssignedPrimaryNurse,
  getNurseWorkloadSummary,
  assignPrimaryNurse,
  verifyPrivateChatAccess,
  verifyPatientRecordAccess,
};
