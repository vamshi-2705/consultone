const Patient = require("../model/patientModel");
const { NurseModel } = require("../model/nurseModel");
const { DoctorModel } = require("../model/doctorModel");
const PatientNurseAssignment = require("../model/patientNurseAssignmentModel");
const PendingNurseAssignment = require("../model/pendingNurseAssignmentModel");
const CareTask = require("../model/careTaskModel");
const CareStatusNotification = require("../model/careStatusNotificationModel");
const ClinicalHandoff = require("../model/clinicalHandoffModel");
const Consultation = require("../model/consultationModel");
const { Hospital, ensureDefaultHospital } = require("../model/hospitalModel");
const { getPlatformConfig } = require("../model/platformConfigModel");
const { verifyCareAccess, notifyAuthorizedFamily } = require("./familyCareService");
const { recordCareEvent } = require("./careLoopService");
const { logAudit } = require("./auditService");
const { demoFilter } = require("./demoIsolation");
const admin = require("../configuration/firebase");

const UNAVAILABLE_STATUSES = new Set([
  "off_duty",
  "on_leave",
  "temporarily_unavailable",
]);

function resolveNurseEffectiveCapacity(nurse, hospital, platformConfig) {
  if (
    typeof nurse?.max_patient_capacity === "number" &&
    nurse.max_patient_capacity >= 1
  ) {
    return nurse.max_patient_capacity;
  }
  const deptName = String(nurse?.department || "General Care")
    .trim()
    .toLowerCase();
  const dept = (hospital?.departments || []).find(
    (d) =>
      String(d.name || "").trim().toLowerCase() === deptName ||
      String(d.code || "").trim().toLowerCase() === deptName
  );
  if (typeof dept?.nurseCapacity === "number" && dept.nurseCapacity >= 1) {
    return dept.nurseCapacity;
  }
  if (
    typeof hospital?.settings?.defaultNurseCapacity === "number" &&
    hospital.settings.defaultNurseCapacity >= 1
  ) {
    return hospital.settings.defaultNurseCapacity;
  }
  if (
    typeof platformConfig?.assignmentPolicy?.defaultNurseCapacity === "number" &&
    platformConfig.assignmentPolicy.defaultNurseCapacity >= 1
  ) {
    return platformConfig.assignmentPolicy.defaultNurseCapacity;
  }
  return 6;
}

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
    .populate(
      "nurse_id",
      "name email phone department availability_status shift_schedule max_patient_capacity hospital_id isActive"
    )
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

  const [nurses, activeCounts, hospitals, platformConfig] = await Promise.all([
    NurseModel.find(nurseQuery)
      .select(
        "_id name email phone hospital_id department availability_status shift_schedule max_patient_capacity coverage_flagged is_demo"
      )
      .lean(),
    PatientNurseAssignment.aggregate([
      { $match: { status: "active", ...iso } },
      { $group: { _id: "$nurse_id", activePatients: { $sum: 1 } } },
    ]),
    Hospital.find().lean(),
    getPlatformConfig(),
  ]);

  const hospMap = new Map(hospitals.map((h) => [String(h._id), h]));
  const countMap = new Map(
    activeCounts.map((c) => [String(c._id), c.activePatients])
  );

  return nurses.map((n) => {
    const hosp = hospMap.get(String(n.hospital_id));
    const effectiveCapacity = resolveNurseEffectiveCapacity(
      n,
      hosp,
      platformConfig
    );
    const activePatients = countMap.get(String(n._id)) || 0;
    const overCapacity = activePatients > effectiveCapacity;
    const atCapacity = activePatients >= effectiveCapacity;
    const normalizedLoad =
      effectiveCapacity > 0
        ? Number((activePatients / effectiveCapacity).toFixed(2))
        : 1;

    let availability = n.availability_status || "available";
    if (UNAVAILABLE_STATUSES.has(availability)) {
      // Preserve explicit off_duty / on_leave / temporarily_unavailable state
    } else if (atCapacity) {
      availability = "at_capacity";
    }

    return {
      _id: n._id,
      name: n.name,
      email: n.email,
      phone: n.phone || "",
      hospital_id: n.hospital_id,
      hospitalName: hosp?.name || "ConsultOne General Hospital",
      department: n.department || "General Care",
      availability_status: n.availability_status || "available",
      availability,
      shift_schedule: n.shift_schedule || {
        shift_name: "Day Shift (08:00-20:00)",
        start_time: "08:00",
        end_time: "20:00",
        days: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
      },
      max_patient_capacity: n.max_patient_capacity,
      effectiveCapacity,
      activePatients,
      availableSlots: Math.max(0, effectiveCapacity - activePatients),
      normalizedLoad,
      overCapacity,
      atCapacity,
      coverage_flagged: Boolean(n.coverage_flagged),
    };
  });
}

async function resolvePendingAssignmentsForPatient(patientId, assignmentId) {
  await PendingNurseAssignment.updateMany(
    { patient_id: patientId, status: "pending" },
    {
      $set: {
        status: "resolved",
        resolved_assignment_id: assignmentId,
        resolved_at: new Date(),
      },
    }
  );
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
  department = null,
  assignmentSource = null,
  isOverride = false,
  allowReassign = true,
}) {
  if (!patientId || !nurseId) {
    const err = new Error("patientId and nurseId are required");
    err.status = 400;
    throw err;
  }

  const [patient, nurse] = await Promise.all([
    Patient.findById(patientId).select("_id name email is_demo fcmToken").lean(),
    NurseModel.findById(nurseId)
      .select(
        "_id name email phone department availability_status max_patient_capacity hospital_id isActive is_demo fcmToken"
      )
      .lean(),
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
    const err = new Error(
      "Demo and production accounts cannot be mixed across assignments"
    );
    err.status = 403;
    throw err;
  }

  const existing = await PatientNurseAssignment.findOne({
    patient_id: patientId,
    status: "active",
  });

  if (existing && String(existing.nurse_id) === String(nurseId)) {
    await resolvePendingAssignmentsForPatient(patient._id, existing._id);
    const populated = await PatientNurseAssignment.findById(existing._id)
      .populate("patient_id", "name email phoneNo")
      .populate("nurse_id", "name email phone department availability_status")
      .lean();
    return {
      assignment: populated,
      previousAssignment: null,
      alreadyAssigned: true,
    };
  }

  if (existing && !allowReassign) {
    const err = new Error(
      "Patient already has an active primary nurse assigned"
    );
    err.status = 409;
    throw err;
  }

  if (
    (isOverride || existing) &&
    (actorRole === "super_admin" || isOverride) &&
    (!reason || String(reason).trim().length < 3)
  ) {
    const err = new Error(
      "A mandatory reason (minimum 3 characters) is required when overriding or reassigning a primary nurse"
    );
    err.status = 400;
    throw err;
  }

  const now = new Date();
  let previousAssignment = null;
  let previousNurse = null;
  if (existing) {
    previousAssignment = await PatientNurseAssignment.findOneAndUpdate(
      { _id: existing._id, status: "active" },
      {
        $set: {
          status: "reassigned",
          ended_at: now,
          coverage_required: false,
          reassignment_reason: String(
            reason || `Reassigned by ${actorRole}`
          ).trim(),
        },
      },
      { returnDocument: "after" }
    ).lean();
    if (previousAssignment?.nurse_id) {
      previousNurse = await NurseModel.findById(previousAssignment.nurse_id)
        .select("_id name fcmToken")
        .lean();
    }
  }

  const hospital = nurse.hospital_id
    ? (await Hospital.findById(nurse.hospital_id)) ||
      (await ensureDefaultHospital())
    : await ensureDefaultHospital();
  const hospitalId = nurse.hospital_id || hospital._id;

  const computedSource =
    assignmentSource ||
    (actorRole === "super_admin"
      ? "manual_owner"
      : actorRole === "admin"
        ? "manual_admin"
        : "manual_staff");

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
      assignment_source: patient.is_demo ? "demo" : computedSource,
      department: department || nurse.department || "General Care",
      override_flag: Boolean(isOverride || (existing && actorRole === "super_admin")),
      previous_nurse_id: previousAssignment?.nurse_id || null,
      reassignment_reason: previousAssignment
        ? String(reason || "").trim()
        : "",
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

  await resolvePendingAssignmentsForPatient(patient._id, created._id);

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

  const auditAction =
    isOverride || (previousAssignment && actorRole === "super_admin")
      ? "PRIMARY_NURSE_OVERRIDE"
      : previousAssignment
        ? "PRIMARY_NURSE_REASSIGNED"
        : computedSource === "auto"
          ? "PRIMARY_NURSE_AUTO_ASSIGNED"
          : "PRIMARY_NURSE_ASSIGNED";

  await logAudit({
    actorId: String(actorId),
    actorRole,
    action: auditAction,
    resourceType: "PatientNurseAssignment",
    resourceId: created._id,
    patientId: patient._id,
    metadata: {
      nurseId: String(nurse._id),
      nurseName: nurse.name,
      previousNurseId: previousAssignment
        ? String(previousAssignment.nurse_id)
        : null,
      previousNurseName: previousNurse?.name || null,
      assignmentSource: created.assignment_source,
      overrideFlag: created.override_flag,
      department: created.department,
      reason: String(reason || "").trim(),
    },
  });

  await recordCareEvent({
    hospitalId,
    patientId: patient._id,
    eventType: previousAssignment ? "nurse_reassigned" : "nurse_assigned",
    sourceModule: computedSource === "auto" ? "commander" : "nurse_station",
    actorId: String(actorId),
    actorRole: actorRole === "super_admin" ? "admin" : actorRole,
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
      assignmentSource: created.assignment_source,
      overrideFlag: created.override_flag,
    },
    isDemo: Boolean(patient.is_demo),
  });

  const notifyPromises = [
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
      body: `You are now the active primary nurse for ${patient.name} (${created.department}).`,
      metadata: {
        assignmentId: String(created._id),
        assignmentSource: created.assignment_source,
      },
    }),
  ];

  if (previousNurse && String(previousNurse._id) !== String(nurse._id)) {
    notifyPromises.push(
      sendDirectUserNotification({
        patientId: patient._id,
        recipientId: previousNurse._id,
        fcmToken: previousNurse.fcmToken,
        category: "assignment",
        title: `Patient Reassigned: ${patient.name}`,
        body: `${patient.name} has been reassigned to ${nurse.name}. Reason: ${
          reason || "Operational reassignment"
        }. Prior records and chat history remain preserved.`,
        metadata: { assignmentId: String(created._id), reassigned: true },
      })
    );
  }

  await Promise.all(notifyPromises);

  const populated = await PatientNurseAssignment.findById(created._id)
    .populate("patient_id", "name email phoneNo")
    .populate("nurse_id", "name email phone department availability_status")
    .lean();

  return { assignment: populated, previousAssignment, alreadyAssigned: false };
}

/**
 * Hybrid Automatic Primary Nurse Assignment Engine.
 * Evaluates hospital, department eligibility, shift/availability, and lowest normalized load.
 * Atomically checks live capacity and falls back to PendingNurseAssignment if no nurse is eligible.
 */
async function autoAssignPrimaryNurse({
  patientId,
  hospitalId = null,
  department = "General Care",
  triggerSource = "er_checkin",
  isDemo = false,
}) {
  if (!patientId) {
    return { skipped: true, reason: "anonymous_session_no_patient" };
  }

  const existing = await PatientNurseAssignment.findOne({
    patient_id: patientId,
    status: "active",
  })
    .populate("nurse_id", "name email phone department availability_status")
    .lean();
  if (existing) {
    return { alreadyAssigned: true, assignment: existing };
  }

  const [patient, platformConfig, defaultHosp] = await Promise.all([
    Patient.findById(patientId).select("_id name email is_demo fcmToken").lean(),
    getPlatformConfig(),
    ensureDefaultHospital(),
  ]);
  if (!patient) {
    return { skipped: true, reason: "patient_not_found" };
  }

  const resolvedDemo = Boolean(isDemo || patient.is_demo);
  const hospital = hospitalId
    ? (await Hospital.findById(hospitalId).lean()) || defaultHosp
    : defaultHosp;
  const reqDept = String(department || "General Care").trim();
  const reqDeptLower = reqDept.toLowerCase();

  const deptConfig = (hospital.departments || []).find(
    (d) =>
      String(d.name || "").trim().toLowerCase() === reqDeptLower ||
      String(d.code || "").trim().toLowerCase() === reqDeptLower
  );

  const policyEnabled =
    platformConfig?.assignmentPolicy?.autoAssignEnabled !== false &&
    hospital?.settings?.autoAssignEnabled !== false &&
    (deptConfig ? deptConfig.autoAssignEnabled !== false : true);

  const triggerEnabled =
    triggerSource === "er_checkin"
      ? platformConfig?.assignmentPolicy?.autoAssignOnErCheckin !== false &&
        hospital?.settings?.autoAssignOnErCheckin !== false
      : triggerSource === "discharge"
        ? platformConfig?.assignmentPolicy?.autoAssignOnDischarge !== false &&
          hospital?.settings?.autoAssignOnDischarge !== false
        : true;

  if (!policyEnabled || !triggerEnabled) {
    return createOrGetPendingAssignment({
      hospitalId: hospital._id,
      patientId: patient._id,
      department: reqDept,
      triggerSource,
      reason: `Auto-assignment disabled for ${reqDept}; awaiting manual assignment`,
      isDemo: resolvedDemo,
    });
  }

  const roster = await getNurseWorkloadSummary(hospital._id, resolvedDemo);
  const eligible = roster
    .filter((n) => {
      if (n.availability_status !== "available") return false;
      if (n.activePatients >= n.effectiveCapacity) return false;
      const nDept = String(n.department || "General Care")
        .trim()
        .toLowerCase();
      if (nDept === "all" || reqDeptLower === "general care") return true;
      return nDept === reqDeptLower;
    })
    .sort((a, b) => {
      if (a.normalizedLoad !== b.normalizedLoad) {
        return a.normalizedLoad - b.normalizedLoad;
      }
      if (a.activePatients !== b.activePatients) {
        return a.activePatients - b.activePatients;
      }
      const nameCmp = String(a.name).localeCompare(String(b.name));
      if (nameCmp !== 0) return nameCmp;
      return String(a._id).localeCompare(String(b._id));
    });

  for (const candidate of eligible) {
    // Re-check live capacity right before atomic creation to avoid capacity race
    const liveCount = await PatientNurseAssignment.countDocuments({
      nurse_id: candidate._id,
      status: "active",
    });
    if (liveCount >= candidate.effectiveCapacity) {
      continue;
    }

    try {
      const assigned = await assignPrimaryNurse({
        patientId: patient._id,
        nurseId: candidate._id,
        actorId: "careloop-auto-engine",
        actorRole: "system",
        actorName: "CareLoop Hybrid Auto-Assign",
        reason: `Auto-assigned on ${triggerSource.replace("_", " ")} (${reqDept}, load ${liveCount}/${candidate.effectiveCapacity})`,
        department: reqDept,
        assignmentSource: resolvedDemo ? "demo" : "auto",
        isOverride: false,
        allowReassign: false,
      });
      return { autoAssigned: true, ...assigned };
    } catch (err) {
      if (err.status === 409) {
        // Another concurrent worker already assigned this patient cleanly
        const current = await getActiveAssignmentForPatient(patient._id);
        return { alreadyAssigned: true, assignment: current };
      }
      throw err;
    }
  }

  return createOrGetPendingAssignment({
    hospitalId: hospital._id,
    patientId: patient._id,
    department: reqDept,
    triggerSource,
    priority: triggerSource === "er_checkin" ? "high" : "normal",
    reason: `No eligible available nurse with open capacity in ${reqDept}`,
    isDemo: resolvedDemo,
  });
}

async function createOrGetPendingAssignment({
  hospitalId,
  patientId,
  department = "General Care",
  triggerSource = "er_checkin",
  priority = "normal",
  reason = "Awaiting primary nurse assignment",
  previousNurseId = null,
  isDemo = false,
}) {
  let pending = await PendingNurseAssignment.findOne({
    patient_id: patientId,
    status: "pending",
  });
  if (!pending) {
    try {
      pending = await PendingNurseAssignment.create({
        hospital_id: hospitalId,
        patient_id: patientId,
        department,
        trigger_source: triggerSource,
        status: "pending",
        priority,
        reason,
        previous_nurse_id: previousNurseId,
        is_demo: Boolean(isDemo),
      });
    } catch (err) {
      if (err?.code === 11000) {
        pending = await PendingNurseAssignment.findOne({
          patient_id: patientId,
          status: "pending",
        });
      } else {
        throw err;
      }
    }
  }

  await logAudit({
    actorRole: "system",
    action: "NURSE_ASSIGNMENT_PENDING",
    resourceType: "PendingNurseAssignment",
    resourceId: pending._id,
    patientId,
    metadata: { department, triggerSource, reason },
  });

  await recordCareEvent({
    hospitalId,
    patientId,
    eventType: "nurse_assignment_pending",
    sourceModule: "commander",
    actorId: String(patientId),
    actorRole: "system",
    title: `Pending Primary Nurse Assignment (${department})`,
    description: reason,
    severity: priority === "high" || priority === "urgent" ? "high" : "medium",
    payload: { pendingId: String(pending._id), department, triggerSource },
    isDemo: Boolean(isDemo),
  });

  return { pending: true, pendingAssignment: pending };
}

/**
 * Updates nurse availability/shift/capacity cleanly.
 * If unavailable (off_duty/on_leave/temporarily_unavailable), flags active patients for coverage
 * WITHOUT silently deleting or transferring active assignments/chats/records.
 * If capacity is lowered below current load, preserves all assignments and prevents new auto-assigns.
 */
async function updateNurseOperationalState({
  nurseId,
  availabilityStatus = null,
  shiftSchedule = null,
  maxPatientCapacity = undefined,
  department = null,
  actorId,
  actorRole,
  reason = "",
}) {
  const nurse = await NurseModel.findById(nurseId);
  if (!nurse) {
    const err = new Error("Nurse not found");
    err.status = 404;
    throw err;
  }

  const prevStatus = nurse.availability_status;
  if (availabilityStatus) nurse.availability_status = availabilityStatus;
  if (shiftSchedule && typeof shiftSchedule === "object") {
    nurse.shift_schedule = {
      shift_name: shiftSchedule.shift_name || nurse.shift_schedule?.shift_name || "Day Shift",
      start_time: shiftSchedule.start_time || nurse.shift_schedule?.start_time || "08:00",
      end_time: shiftSchedule.end_time || nurse.shift_schedule?.end_time || "20:00",
      days: Array.isArray(shiftSchedule.days)
        ? shiftSchedule.days
        : nurse.shift_schedule?.days || ["Mon", "Tue", "Wed", "Thu", "Fri"],
    };
  }
  if (maxPatientCapacity !== undefined) {
    nurse.max_patient_capacity =
      maxPatientCapacity === null ? null : Math.max(1, Number(maxPatientCapacity));
  }
  if (department) {
    nurse.department = String(department).trim();
  }

  let flaggedPatientsCount = 0;
  if (availabilityStatus && UNAVAILABLE_STATUSES.has(availabilityStatus)) {
    const activeAssignments = await PatientNurseAssignment.find({
      nurse_id: nurse._id,
      status: "active",
    }).lean();

    if (activeAssignments.length > 0) {
      nurse.coverage_flagged = true;
      await PatientNurseAssignment.updateMany(
        { nurse_id: nurse._id, status: "active" },
        { $set: { coverage_required: true } }
      );

      for (const a of activeAssignments) {
        await createOrGetPendingAssignment({
          hospitalId: a.hospital_id,
          patientId: a.patient_id,
          department: a.department || nurse.department || "General Care",
          triggerSource: "nurse_unavailable",
          priority: "high",
          reason:
            reason ||
            `Primary nurse ${nurse.name} marked ${availabilityStatus}; handover coverage requested`,
          previousNurseId: nurse._id,
          isDemo: Boolean(a.is_demo || nurse.is_demo),
        });
        flaggedPatientsCount += 1;
      }
    }
  } else if (availabilityStatus === "available") {
    nurse.coverage_flagged = false;
    await PatientNurseAssignment.updateMany(
      { nurse_id: nurse._id, status: "active", coverage_required: true },
      { $set: { coverage_required: false } }
    );
  }

  await nurse.save();

  await logAudit({
    actorId: String(actorId),
    actorRole,
    action: "NURSE_OPERATIONAL_STATE_UPDATED",
    resourceType: "Nurse",
    resourceId: nurse._id,
    metadata: {
      previousStatus: prevStatus,
      newStatus: nurse.availability_status,
      maxPatientCapacity: nurse.max_patient_capacity,
      department: nurse.department,
      flaggedPatientsCount,
      reason: String(reason || "").trim(),
    },
  });

  const roster = await getNurseWorkloadSummary(nurse.hospital_id, Boolean(nurse.is_demo));
  const summary = roster.find((n) => String(n._id) === String(nurse._id)) || null;

  return {
    nurse: summary,
    flaggedPatientsCount,
  };
}

/**
 * Verifies strict 1-to-1 private patient-nurse chat access.
 * Allowed:
 * - Patient (own conversation only)
 * - Currently active assigned primary nurse ONLY
 * - Authorized linked Family Member (with active consent + message_nurse permission)
 * Denied (403): unassigned nurses, previous nurses, other patients, doctors, admins, super_admin.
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
      .populate("nurse_id", "name email phone department availability_status")
      .lean();
    if (!assignment) {
      return {
        allowed: false,
        status: 403,
        error:
          "Access denied: you are not the active primary nurse assigned to this patient",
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
    error:
      "Private patient-nurse conversations are strictly restricted to the patient, assigned primary nurse, and consented family",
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
        error:
          "Only the patient's active assigned primary nurse can access or maintain nursing records",
      };
    }
    return { allowed: true, relationRole: "nurse", assignment };
  }

  if (write) {
    return {
      allowed: false,
      status: 403,
      error:
        "Only the assigned primary nurse may record or update nursing documentation",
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
      ClinicalHandoff.exists({
        patient_id: patientId,
        target_doctor_id: actorId,
      }),
      Consultation.exists({ patient_id: patientId, doctor_id: actorId }),
    ]);
    if (!handoffExists && !consultExists) {
      return {
        allowed: false,
        status: 403,
        error:
          "Doctor access requires an assigned consultation or targeted clinical handoff for this patient",
      };
    }
    return { allowed: true, relationRole: "doctor" };
  }

  return { allowed: false, status: 403, error: "Unauthorized role" };
}

module.exports = {
  UNAVAILABLE_STATUSES,
  resolveNurseEffectiveCapacity,
  sendDirectUserNotification,
  getActiveAssignmentForPatient,
  isAssignedPrimaryNurse,
  getNurseWorkloadSummary,
  assignPrimaryNurse,
  autoAssignPrimaryNurse,
  createOrGetPendingAssignment,
  updateNurseOperationalState,
  verifyPrivateChatAccess,
  verifyPatientRecordAccess,
};
