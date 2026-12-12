const express = require("express");
const bcrypt = require("bcryptjs");
const mongoose = require("mongoose");

const Admin = require("../model/adminModel");
const Patient = require("../model/patientModel");
const { DoctorModel } = require("../model/doctorModel");
const { NurseModel } = require("../model/nurseModel");
const FamilyMember = require("../model/familyMemberModel");
const { Hospital, ensureDefaultHospital } = require("../model/hospitalModel");
const PatientNurseAssignment = require("../model/patientNurseAssignmentModel");
const PendingNurseAssignment = require("../model/pendingNurseAssignmentModel");
const CareEvent = require("../model/careEventModel");
const CareTask = require("../model/careTaskModel");
const Consultation = require("../model/consultationModel");
const ClinicalHandoff = require("../model/clinicalHandoffModel");
const ErSession = require("../model/erSessionModel");
const ErAlert = require("../model/erAlertModel");
const AuditLog = require("../model/auditLogModel");
const AiExecutionLog = require("../model/aiExecutionLogModel");
const { getPlatformConfig } = require("../model/platformConfigModel");

const {
  createSuperAdminToken,
  checkValidOwnerSuperAdmin,
} = require("../services/adminAuth");
const { ensureOwnerSuperAdminFromEnv } = require("../services/ownerService");
const {
  getNurseWorkloadSummary,
  assignPrimaryNurse,
  autoAssignPrimaryNurse,
  updateNurseOperationalState,
} = require("../services/careAssignmentService");
const { isAiConfigured } = require("../services/aiService");
const { logAudit } = require("../services/auditService");
const { isDemoAllowed } = require("../services/demoService");

const router = express.Router();

function resolveScopeFilter(scope = "real") {
  if (scope === "demo") return { is_demo: true };
  if (scope === "all") return {};
  return { is_demo: { $ne: true } };
}

function escapeRegex(str) {
  return String(str || "").replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

// ─── 1. Exclusive Owner Super Admin Authentication (No Public Signup) ────────

router.post("/auth/login", async (req, res) => {
  try {
    await ensureOwnerSuperAdminFromEnv().catch(() => null);

    const { email, password } = req.body || {};
    if (!email || !password) {
      return res.status(400).json({ error: "Owner email and password are required" });
    }
    const cleanEmail = String(email).trim().toLowerCase();

    const adminDoc = await Admin.findOne({ email: cleanEmail })
      .populate("hospital_id", "name city code")
      .lean();

    if (!adminDoc) {
      await logAudit({
        actorRole: "anonymous",
        action: "SUPER_ADMIN_LOGIN_FAILED",
        resourceType: "SuperAdmin",
        metadata: { email: cleanEmail, reason: "not_found" },
      });
      return res.status(401).json({ error: "Invalid Owner Super Admin credentials" });
    }

    if (
      adminDoc.is_demo === true ||
      adminDoc.admin_tier !== "owner_super_admin" ||
      adminDoc.is_owner_immutable !== true
    ) {
      await logAudit({
        actorId: adminDoc._id,
        actorRole: "admin",
        action: "SUPER_ADMIN_LOGIN_DENIED_NON_OWNER",
        resourceType: "SuperAdmin",
        resourceId: adminDoc._id,
        metadata: { email: cleanEmail, adminTier: adminDoc.admin_tier, isDemo: adminDoc.is_demo },
      });
      return res.status(403).json({
        error: "Access denied: exclusive Platform Owner Super Admin privileges required",
      });
    }

    if (!adminDoc.isActive) {
      return res.status(403).json({ error: "Owner Super Admin account is inactive" });
    }

    const match = await bcrypt.compare(String(password), adminDoc.password);
    if (!match) {
      await logAudit({
        actorId: adminDoc._id,
        actorRole: "super_admin",
        action: "SUPER_ADMIN_LOGIN_FAILED",
        resourceType: "SuperAdmin",
        resourceId: adminDoc._id,
        metadata: { email: cleanEmail, reason: "bad_password" },
      });
      return res.status(401).json({ error: "Invalid Owner Super Admin credentials" });
    }

    await Admin.updateOne({ _id: adminDoc._id }, { $set: { last_login_at: new Date() } });
    const token = createSuperAdminToken(adminDoc);

    await logAudit({
      actorId: adminDoc._id,
      actorRole: "super_admin",
      action: "SUPER_ADMIN_LOGIN_SUCCESS",
      resourceType: "SuperAdmin",
      resourceId: adminDoc._id,
      metadata: { email: cleanEmail },
    });

    return res.json({
      token,
      role: "super_admin",
      isOwner: true,
      isDemo: false,
      owner: {
        id: adminDoc._id,
        name: adminDoc.name,
        email: adminDoc.email,
        hospitalId: adminDoc.hospital_id?._id || adminDoc.hospital_id,
        hospitalName: adminDoc.hospital_id?.name || "ConsultOne Global Platform",
      },
    });
  } catch (err) {
    console.error("Super Admin login error:", err.message);
    return res.status(500).json({ error: "Owner Super Admin authentication failed" });
  }
});

// Explicitly block any public registration or self-promotion under /super-admin
router.post(["/auth/signup", "/auth/register", "/promote"], (_req, res) => {
  return res.status(403).json({
    error: "Forbidden: ConsultOne AI allows exactly one immutable Owner Super Admin provisioned server-side",
  });
});

// All routes below require cryptographically verified + DB-checked single Owner Super Admin
router.use(checkValidOwnerSuperAdmin);

// ─── 2. Platform Overview Telemetry ──────────────────────────────────────────

router.get("/overview", async (req, res) => {
  try {
    const scope = ["real", "demo", "all"].includes(req.query.scope) ? req.query.scope : "real";
    const days = Math.min(90, Math.max(1, Number(req.query.days) || 14));
    const since = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    const iso = resolveScopeFilter(scope);
    const realIso = { is_demo: { $ne: true } };
    const demoIso = { is_demo: true };
    const now = new Date();

    const [
      totalPatients,
      activePatients24h,
      totalDoctors,
      verifiedDoctors,
      unverifiedDoctors,
      totalNurses,
      familyAccounts,
      operationalAdmins,
      totalAppointments,
      activeErSessions,
      pendingTasks,
      overdueTasks,
      unacknowledgedAlerts,
      submittedHandoffs,
      acknowledgedHandoffs,
      activeAssignments,
      pendingAssignmentsCount,
      overrideCount,
      careLoopEventsRange,
      erDepts,
      doctorsRoster,
      consultCountsByDoctor,
      aiSummary,
      recentEvents,
      recentAudits,
      nurseRoster,
      realPatientsCount,
      demoPatientsCount,
      platformConfig,
    ] = await Promise.all([
      Patient.countDocuments(iso),
      Patient.countDocuments({
        ...iso,
        updatedAt: { $gte: new Date(Date.now() - 24 * 60 * 60 * 1000) },
      }),
      DoctorModel.countDocuments(iso),
      DoctorModel.countDocuments({ ...iso, isVerified: true }),
      DoctorModel.countDocuments({ ...iso, isVerified: false }),
      NurseModel.countDocuments(iso),
      FamilyMember.countDocuments(iso),
      Admin.countDocuments({ ...iso, admin_tier: { $ne: "owner_super_admin" } }),
      Consultation.countDocuments({ ...iso, createdAt: { $gte: since } }),
      ErSession.countDocuments({ ...iso, status: "waiting" }),
      CareTask.countDocuments({
        ...iso,
        status: { $in: ["pending", "acknowledged", "in_progress", "escalated"] },
      }),
      CareTask.countDocuments({
        ...iso,
        status: { $in: ["pending", "acknowledged", "in_progress", "escalated"] },
        due_at: { $lt: now },
      }),
      ErAlert.countDocuments({ ...iso, acknowledged: false }),
      ClinicalHandoff.countDocuments({ ...iso, status: "submitted" }),
      ClinicalHandoff.countDocuments({
        ...iso,
        status: { $in: ["acknowledged", "verified"] },
      }),
      PatientNurseAssignment.countDocuments({ ...iso, status: "active" }),
      PendingNurseAssignment.countDocuments({ ...iso, status: "pending" }),
      PatientNurseAssignment.countDocuments({ ...iso, override_flag: true }),
      CareEvent.countDocuments({ ...iso, createdAt: { $gte: since } }),
      ErSession.aggregate([
        { $match: { ...iso, createdAt: { $gte: since } } },
        {
          $group: {
            _id: "$department",
            total: { $sum: 1 },
            waiting: { $sum: { $cond: [{ $eq: ["$status", "waiting"] }, 1, 0] } },
            critical: {
              $sum: { $cond: [{ $in: ["$severity", ["high", "critical"]] }, 1, 0] },
            },
          },
        },
      ]),
      DoctorModel.find({ ...iso, isVerified: true })
        .select("_id name speciality")
        .limit(50)
        .lean(),
      Consultation.aggregate([
        { $match: { ...iso, createdAt: { $gte: since } } },
        { $group: { _id: "$doctor_id", total: { $sum: 1 } } },
      ]),
      AiExecutionLog.aggregate([
        { $match: { ...iso, createdAt: { $gte: since } } },
        {
          $group: {
            _id: { agent: "$agent_name", status: "$status" },
            count: { $sum: 1 },
            avgLatencyMs: { $avg: "$latency_ms" },
          },
        },
      ]),
      CareEvent.find(iso).sort({ createdAt: -1 }).limit(12).lean(),
      AuditLog.find().sort({ createdAt: -1 }).limit(12).lean(),
      scope === "all"
        ? Promise.all([
            getNurseWorkloadSummary(null, false),
            getNurseWorkloadSummary(null, true),
          ]).then(([a, b]) => [...a, ...b])
        : getNurseWorkloadSummary(null, scope === "demo"),
      Patient.countDocuments(realIso),
      Patient.countDocuments(demoIso),
      getPlatformConfig(),
    ]);

    const docConsultMap = new Map(
      consultCountsByDoctor.map((c) => [String(c._id), c.total])
    );
    const doctorWorkload = doctorsRoster.map((d) => ({
      doctorId: d._id,
      name: d.name,
      speciality: d.speciality || "General",
      consultations: docConsultMap.get(String(d._id)) || 0,
    }));

    let aiTotal = 0;
    let aiFallbacks = 0;
    let aiErrors = 0;
    for (const row of aiSummary) {
      aiTotal += row.count;
      if (row._id.status === "fallback_deterministic") aiFallbacks += row.count;
      if (row._id.status === "error") aiErrors += row.count;
    }

    return res.json({
      scope,
      days,
      lastUpdatedAt: now.toISOString(),
      dataSeparation: {
        realPatients: realPatientsCount,
        demoPatients: demoPatientsCount,
        demoModeEnabledInEnv: isDemoAllowed(),
      },
      users: {
        totalPatients,
        activePatients24h,
        totalDoctors,
        verifiedDoctors,
        unverifiedDoctors,
        totalNurses,
        availableNurses: nurseRoster.filter((n) => n.availability_status === "available").length,
        overCapacityNurses: nurseRoster.filter((n) => n.overCapacity).length,
        familyAccounts,
        operationalAdmins,
      },
      operations: {
        totalAppointments,
        activeErSessions,
        activeCareJourneys: activeErSessions + activeAssignments,
        pendingTasks,
        overdueTasks,
        unacknowledgedAlerts,
        submittedHandoffs,
        acknowledgedHandoffs,
        careLoopEventsRange,
      },
      assignments: {
        activeAssignments,
        pendingAssignments: pendingAssignmentsCount,
        overrideCount,
      },
      aiHealth: {
        geminiConfigured: isAiConfigured(),
        executionsTotal: aiTotal,
        deterministicFallbacks: aiFallbacks,
        errors: aiErrors,
        breakdown: aiSummary,
      },
      platformHealth: {
        dbConnected: mongoose.connection.readyState === 1,
        uptimeSeconds: Math.round(process.uptime()),
        autoAssignEnabled: platformConfig.assignmentPolicy?.autoAssignEnabled !== false,
      },
      departmentWorkload: erDepts.map((d) => ({
        department: d._id || "Emergency",
        total: d.total,
        waiting: d.waiting,
        critical: d.critical,
      })),
      nurseWorkload: nurseRoster,
      doctorWorkload,
      recentEvents,
      recentAudits,
    });
  } catch (err) {
    console.error("SuperAdmin overview error:", err);
    return res.status(500).json({ error: "Failed to compute platform overview" });
  }
});

// ─── 3. Global User Management ───────────────────────────────────────────────

router.get("/users", async (req, res) => {
  try {
    const type = String(req.query.type || "all").toLowerCase();
    const scope = ["real", "demo", "all"].includes(req.query.scope) ? req.query.scope : "all";
    const search = String(req.query.search || "").trim();
    const iso = resolveScopeFilter(scope);
    const regex = search ? new RegExp(escapeRegex(search), "i") : null;
    const textFilter = regex ? { $or: [{ name: regex }, { email: regex }] } : {};

    const results = {};

    if (type === "all" || type === "patient") {
      results.patients = await Patient.find({ ...iso, ...textFilter })
        .select("_id name email phoneNo isActive is_demo createdAt updatedAt")
        .sort({ createdAt: -1 })
        .limit(120)
        .lean();
    }
    if (type === "all" || type === "doctor") {
      results.doctors = await DoctorModel.find({ ...iso, ...textFilter })
        .select("_id name email phone speciality licenceId isVerified isActive is_demo createdAt")
        .sort({ createdAt: -1 })
        .limit(120)
        .lean();
    }
    if (type === "all" || type === "nurse") {
      results.nurses = await NurseModel.find({ ...iso, ...textFilter })
        .select("_id name email phone department availability_status max_patient_capacity isActive is_demo createdAt")
        .populate("hospital_id", "name")
        .sort({ createdAt: -1 })
        .limit(120)
        .lean();
    }
    if (type === "all" || type === "family") {
      results.families = await FamilyMember.find({ ...iso, ...textFilter })
        .select("_id name email phoneNo isActive is_demo createdAt")
        .sort({ createdAt: -1 })
        .limit(120)
        .lean();
    }
    if (type === "all" || type === "admin") {
      results.admins = await Admin.find({ ...iso, ...textFilter })
        .select("_id name email department admin_tier is_owner_immutable permissions isActive is_demo last_login_at createdAt")
        .populate("hospital_id", "name")
        .sort({ admin_tier: -1, createdAt: -1 })
        .limit(60)
        .lean();
    }

    return res.json({ users: results });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load platform users" });
  }
});

router.patch("/users/:type/:id/status", async (req, res) => {
  try {
    const { type, id } = req.params;
    const { isActive } = req.body || {};
    if (!mongoose.Types.ObjectId.isValid(id) || typeof isActive !== "boolean") {
      return res.status(400).json({ error: "Valid user id and boolean isActive required" });
    }

    const modelMap = {
      patient: Patient,
      doctor: DoctorModel,
      nurse: NurseModel,
      family: FamilyMember,
      admin: Admin,
    };
    const Model = modelMap[type];
    if (!Model) return res.status(400).json({ error: "Unsupported user type" });

    if (type === "admin") {
      const target = await Admin.findById(id).select("admin_tier is_owner_immutable").lean();
      if (!target) return res.status(404).json({ error: "Admin not found" });
      if (target.admin_tier === "owner_super_admin" || target.is_owner_immutable) {
        return res.status(403).json({
          error: "Owner Super Admin account is immutable and cannot be deactivated",
        });
      }
    }

    const updated = await Model.findByIdAndUpdate(
      id,
      { $set: { isActive } },
      { returnDocument: "after" }
    )
      .select("-password -fcmToken")
      .lean();
    if (!updated) return res.status(404).json({ error: "User not found" });

    await logAudit({
      actorId: req.superAdmin.id,
      actorRole: "super_admin",
      action: isActive ? "OWNER_ACTIVATED_USER" : "OWNER_DEACTIVATED_USER",
      resourceType: type,
      resourceId: updated._id,
      metadata: { isActive },
    });

    return res.json({ user: updated });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update user status" });
  }
});

router.post("/doctors/:id/verify", async (req, res) => {
  try {
    const isVerified = req.body?.isVerified !== false;
    const doctor = await DoctorModel.findByIdAndUpdate(
      req.params.id,
      { $set: { isVerified } },
      { returnDocument: "after" }
    )
      .select("-password -fcmToken")
      .lean();
    if (!doctor) return res.status(404).json({ error: "Doctor not found" });

    await logAudit({
      actorId: req.superAdmin.id,
      actorRole: "super_admin",
      action: isVerified ? "OWNER_VERIFIED_DOCTOR" : "OWNER_REVOKED_DOCTOR_VERIFICATION",
      resourceType: "Doctor",
      resourceId: doctor._id,
    });
    return res.json({ doctor });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update doctor verification" });
  }
});

router.patch("/admins/:id/permissions", async (req, res) => {
  try {
    const target = await Admin.findById(req.params.id);
    if (!target) return res.status(404).json({ error: "Admin not found" });
    if (target.admin_tier === "owner_super_admin" || target.is_owner_immutable) {
      return res.status(403).json({ error: "Cannot modify immutable Owner permissions" });
    }
    const { can_manage_assignments, can_verify_doctors, can_view_audit } = req.body || {};
    target.permissions = {
      can_manage_assignments:
        typeof can_manage_assignments === "boolean"
          ? can_manage_assignments
          : target.permissions?.can_manage_assignments ?? true,
      can_verify_doctors:
        typeof can_verify_doctors === "boolean"
          ? can_verify_doctors
          : target.permissions?.can_verify_doctors ?? true,
      can_view_audit:
        typeof can_view_audit === "boolean"
          ? can_view_audit
          : target.permissions?.can_view_audit ?? true,
    };
    await target.save();

    await logAudit({
      actorId: req.superAdmin.id,
      actorRole: "super_admin",
      action: "OWNER_UPDATED_OPERATIONAL_ADMIN_PERMISSIONS",
      resourceType: "Admin",
      resourceId: target._id,
      metadata: target.permissions,
    });
    return res.json({
      admin: {
        _id: target._id,
        name: target.name,
        email: target.email,
        permissions: target.permissions,
      },
    });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update admin permissions" });
  }
});

router.get("/users/:type/:id/audit", async (req, res) => {
  try {
    const { id } = req.params;
    const logs = await AuditLog.find({
      $or: [{ actorId: id }, { resourceId: id }, { patientId: id }],
    })
      .sort({ createdAt: -1 })
      .limit(40)
      .lean();
    return res.json({ logs });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load user audit history" });
  }
});

// ─── 4. Hospital & Department Management ─────────────────────────────────────

router.get("/hospitals", async (_req, res) => {
  try {
    await ensureDefaultHospital();
    const [hospitals, nurseCounts, activeAssignCounts, waitingErCounts] = await Promise.all([
      Hospital.find().sort({ createdAt: 1 }).lean(),
      NurseModel.aggregate([
        { $match: { isActive: true, is_demo: { $ne: true } } },
        { $group: { _id: "$hospital_id", count: { $sum: 1 } } },
      ]),
      PatientNurseAssignment.aggregate([
        { $match: { status: "active", is_demo: { $ne: true } } },
        { $group: { _id: "$hospital_id", count: { $sum: 1 } } },
      ]),
      ErSession.aggregate([
        { $match: { status: "waiting", is_demo: { $ne: true } } },
        { $group: { _id: "$hospital_id", count: { $sum: 1 } } },
      ]),
    ]);

    const nMap = new Map(nurseCounts.map((r) => [String(r._id), r.count]));
    const aMap = new Map(activeAssignCounts.map((r) => [String(r._id), r.count]));
    const erMap = new Map(waitingErCounts.map((r) => [String(r._id), r.count]));

    return res.json({
      hospitals: hospitals.map((h) => ({
        ...h,
        stats: {
          activeNurses: nMap.get(String(h._id)) || 0,
          activeAssignments: aMap.get(String(h._id)) || 0,
          waitingErPatients: erMap.get(String(h._id)) || 0,
        },
      })),
    });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load hospitals" });
  }
});

router.post("/hospitals", async (req, res) => {
  try {
    const { name, city, code, settings } = req.body || {};
    if (!name || !city || !code) {
      return res.status(400).json({ error: "Hospital name, city, and unique code are required" });
    }
    const created = await Hospital.create({
      name: String(name).trim(),
      city: String(city).trim(),
      code: String(code).trim().toUpperCase(),
      settings: settings || undefined,
    });
    await logAudit({
      actorId: req.superAdmin.id,
      actorRole: "super_admin",
      action: "OWNER_CREATED_HOSPITAL",
      resourceType: "Hospital",
      resourceId: created._id,
      metadata: { code: created.code, name: created.name },
    });
    return res.status(201).json({ hospital: created });
  } catch (err) {
    if (err?.code === 11000) {
      return res.status(400).json({ error: "Hospital code already exists" });
    }
    return res.status(500).json({ error: "Failed to create hospital" });
  }
});

router.put("/hospitals/:id", async (req, res) => {
  try {
    const hospital = await Hospital.findById(req.params.id);
    if (!hospital) return res.status(404).json({ error: "Hospital not found" });
    const { name, city, isActive, settings, departments } = req.body || {};

    if (name) hospital.name = String(name).trim();
    if (city) hospital.city = String(city).trim();
    if (typeof isActive === "boolean") hospital.isActive = isActive;
    if (settings && typeof settings === "object") {
      hospital.settings = {
        defaultNurseCapacity: Math.max(
          1,
          Number(settings.defaultNurseCapacity ?? hospital.settings?.defaultNurseCapacity ?? 6)
        ),
        autoAssignEnabled:
          typeof settings.autoAssignEnabled === "boolean"
            ? settings.autoAssignEnabled
            : hospital.settings?.autoAssignEnabled ?? true,
        autoAssignOnErCheckin:
          typeof settings.autoAssignOnErCheckin === "boolean"
            ? settings.autoAssignOnErCheckin
            : hospital.settings?.autoAssignOnErCheckin ?? true,
        autoAssignOnDischarge:
          typeof settings.autoAssignOnDischarge === "boolean"
            ? settings.autoAssignOnDischarge
            : hospital.settings?.autoAssignOnDischarge ?? true,
        allowOperationalAdminAssign:
          typeof settings.allowOperationalAdminAssign === "boolean"
            ? settings.allowOperationalAdminAssign
            : hospital.settings?.allowOperationalAdminAssign ?? true,
      };
    }
    if (Array.isArray(departments)) {
      hospital.departments = departments
        .filter((d) => d && d.name && d.code)
        .map((d) => ({
          name: String(d.name).trim(),
          code: String(d.code).trim().toUpperCase(),
          nurseCapacity: Math.max(1, Number(d.nurseCapacity) || 6),
          autoAssignEnabled: d.autoAssignEnabled !== false,
          active: d.active !== false,
        }));
    }

    await hospital.save();
    await logAudit({
      actorId: req.superAdmin.id,
      actorRole: "super_admin",
      action: "OWNER_UPDATED_HOSPITAL_POLICY",
      resourceType: "Hospital",
      resourceId: hospital._id,
      metadata: { settings: hospital.settings, deptCount: hospital.departments.length },
    });
    return res.json({ hospital });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update hospital configuration" });
  }
});

// ─── 5. Hybrid Nurse Assignment Command & Override ───────────────────────────

router.get("/assignments", async (req, res) => {
  try {
    const scope = ["real", "demo", "all"].includes(req.query.scope) ? req.query.scope : "all";
    const iso = resolveScopeFilter(scope);

    const [assignments, pendingAssignments, patients, nurses] = await Promise.all([
      PatientNurseAssignment.find(iso)
        .populate("patient_id", "name email phoneNo is_demo")
        .populate("nurse_id", "name email department availability_status")
        .populate("previous_nurse_id", "name email")
        .sort({ assigned_at: -1 })
        .limit(120)
        .lean(),
      PendingNurseAssignment.find({ ...iso, status: "pending" })
        .populate("patient_id", "name email phoneNo is_demo")
        .populate("previous_nurse_id", "name email")
        .sort({ createdAt: -1 })
        .limit(80)
        .lean(),
      Patient.find(iso).select("_id name email phoneNo is_demo").sort({ updatedAt: -1 }).limit(120).lean(),
      scope === "all"
        ? Promise.all([
            getNurseWorkloadSummary(null, false),
            getNurseWorkloadSummary(null, true),
          ]).then(([a, b]) => [...a, ...b])
        : getNurseWorkloadSummary(null, scope === "demo"),
    ]);

    return res.json({
      assignments,
      pendingAssignments,
      patients,
      nurses,
    });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load nurse assignment workspace" });
  }
});

router.post("/assignments/assign", async (req, res) => {
  try {
    const {
      patientId,
      nurseId,
      reason = "",
      notes = "",
      department = null,
      isOverride = true,
      confirmOverride = false,
    } = req.body || {};

    if (!mongoose.Types.ObjectId.isValid(patientId) || !mongoose.Types.ObjectId.isValid(nurseId)) {
      return res.status(400).json({ error: "Valid patientId and nurseId are required" });
    }

    const existing = await PatientNurseAssignment.findOne({
      patient_id: patientId,
      status: "active",
    }).lean();

    if (existing && String(existing.nurse_id) !== String(nurseId) && !confirmOverride) {
      return res.status(400).json({
        error: "Override confirmation (confirmOverride=true) is required to replace an active nurse",
      });
    }

    const result = await assignPrimaryNurse({
      patientId,
      nurseId,
      actorId: req.superAdmin.id,
      actorRole: "super_admin",
      actorName: req.superAdmin.name,
      reason: reason || (existing ? "Owner Super Admin assignment override" : "Assigned by Owner Super Admin"),
      notes,
      department,
      assignmentSource: "manual_owner",
      isOverride: Boolean(existing || isOverride),
      allowReassign: true,
    });

    return res.status(result.alreadyAssigned ? 200 : 201).json(result);
  } catch (err) {
    return res.status(err.status || 500).json({ error: err.message || "Owner assignment failed" });
  }
});

router.post("/assignments/auto-trigger", async (req, res) => {
  try {
    const { patientId, department = "General Care" } = req.body || {};
    if (!mongoose.Types.ObjectId.isValid(patientId)) {
      return res.status(400).json({ error: "Valid patientId required" });
    }
    const patient = await Patient.findById(patientId).select("is_demo").lean();
    if (!patient) return res.status(404).json({ error: "Patient not found" });

    const result = await autoAssignPrimaryNurse({
      patientId,
      department,
      triggerSource: "manual_request",
      isDemo: Boolean(patient.is_demo),
    });
    return res.json(result);
  } catch (err) {
    return res.status(err.status || 500).json({ error: err.message || "Auto-assignment failed" });
  }
});

router.put("/nurses/:nurseId/operational", async (req, res) => {
  try {
    const {
      availabilityStatus = null,
      shiftSchedule = null,
      maxPatientCapacity = undefined,
      department = null,
      reason = "",
    } = req.body || {};
    const validStatuses = [
      "available",
      "busy",
      "at_capacity",
      "off_duty",
      "on_leave",
      "temporarily_unavailable",
    ];
    if (availabilityStatus && !validStatuses.includes(availabilityStatus)) {
      return res.status(400).json({ error: "Invalid availability status" });
    }

    const result = await updateNurseOperationalState({
      nurseId: req.params.nurseId,
      availabilityStatus,
      shiftSchedule,
      maxPatientCapacity,
      department,
      actorId: req.superAdmin.id,
      actorRole: "super_admin",
      reason,
    });
    return res.json(result);
  } catch (err) {
    return res.status(err.status || 500).json({ error: err.message || "Failed to update nurse operational config" });
  }
});

// ─── 6. AI Agent Monitoring & Safe Config ────────────────────────────────────

router.get("/ai-agents", async (req, res) => {
  try {
    const scope = ["real", "demo", "all"].includes(req.query.scope) ? req.query.scope : "all";
    const iso = resolveScopeFilter(scope);

    const [grouped, recentLogs, platformConfig] = await Promise.all([
      AiExecutionLog.aggregate([
        { $match: iso },
        {
          $group: {
            _id: { agent: "$agent_name", status: "$status" },
            count: { $sum: 1 },
            avgLatencyMs: { $avg: "$latency_ms" },
            lastRun: { $max: "$createdAt" },
          },
        },
      ]),
      AiExecutionLog.find(iso).sort({ createdAt: -1 }).limit(50).lean(),
      getPlatformConfig(),
    ]);

    const coreAgents = ["greeter", "watcher", "comforter", "commander"];
    const agentCards = coreAgents.map((name) => {
      const rows = grouped.filter((g) => g._id.agent === name);
      const countFor = (s) => rows.find((r) => r._id.status === s)?.count || 0;
      const total = rows.reduce((sum, r) => sum + r.count, 0);
      const lastRun = rows.reduce((latest, r) => (!latest || r.lastRun > latest ? r.lastRun : latest), null);
      const avgLat = rows.length
        ? Math.round(rows.reduce((s, r) => s + (r.avgLatencyMs || 0), 0) / rows.length)
        : 0;
      return {
        agent: name,
        enabled: platformConfig.aiConfig?.agentsEnabled?.[name] !== false,
        totalExecutions: total,
        successCount: countFor("success"),
        fallbackCount: countFor("fallback_deterministic"),
        errorCount: countFor("error"),
        avgLatencyMs: avgLat,
        lastRunAt: lastRun,
      };
    });

    return res.json({
      geminiConfigured: isAiConfigured(),
      aiConfig: platformConfig.aiConfig,
      agentCards,
      recentLogs,
      safetyNotice: "AI agents assist coordination and triage strictly under deterministic clinical fallbacks and clinician review.",
    });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load AI agent telemetry" });
  }
});

// ─── 7. CareLoop & Clinical Operations ───────────────────────────────────────

router.get("/operations", async (req, res) => {
  try {
    const scope = ["real", "demo", "all"].includes(req.query.scope) ? req.query.scope : "all";
    const iso = resolveScopeFilter(scope);

    const [events, tasks, handoffs, erSessions, alerts] = await Promise.all([
      CareEvent.find(iso).sort({ createdAt: -1 }).limit(40).lean(),
      CareTask.find(iso).sort({ due_at: 1, createdAt: -1 }).limit(40).lean(),
      ClinicalHandoff.find(iso)
        .populate("patient_id", "name")
        .sort({ createdAt: -1 })
        .limit(30)
        .lean(),
      ErSession.find(iso).sort({ createdAt: -1 }).limit(30).lean(),
      ErAlert.find(iso).sort({ createdAt: -1 }).limit(30).lean(),
    ]);

    return res.json({ events, tasks, handoffs, erSessions, alerts });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load clinical operations" });
  }
});

// ─── 8. Security & Audit Trail ───────────────────────────────────────────────

router.get("/audit", async (req, res) => {
  try {
    const { action = "", role = "", search = "" } = req.query;
    const filter = {};
    if (action) filter.action = new RegExp(escapeRegex(action), "i");
    if (role) filter.actorRole = String(role).trim();
    if (search) {
      const rx = new RegExp(escapeRegex(search), "i");
      filter.$or = [{ action: rx }, { actorRole: rx }, { resourceType: rx }];
    }

    const [logs, failedAuthCount, overrideCount, consentEventsCount] = await Promise.all([
      AuditLog.find(filter).sort({ createdAt: -1 }).limit(120).lean(),
      AuditLog.countDocuments({ action: /FAILED|DENIED|BLOCKED/i }),
      AuditLog.countDocuments({ action: /OVERRIDE|REASSIGNED/i }),
      AuditLog.countDocuments({ action: /CONSENT|INVITE|REVOKE/i }),
    ]);

    return res.json({
      logs,
      summary: {
        totalReturned: logs.length,
        failedAuthCount,
        overrideCount,
        consentEventsCount,
      },
    });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load security audit trail" });
  }
});

// ─── 9. Global Platform Settings (Confirmed & Audited) ───────────────────────

router.get("/settings", async (_req, res) => {
  try {
    const config = await getPlatformConfig();
    return res.json({ config, demoAllowedEnv: isDemoAllowed() });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load platform settings" });
  }
});

router.put("/settings", async (req, res) => {
  try {
    const { confirmed, reason = "", assignmentPolicy, careLoopConfig, aiConfig, notificationConfig, featureFlags } =
      req.body || {};

    if (confirmed !== true) {
      return res.status(400).json({ error: "Explicit confirmation (confirmed=true) is required to modify platform settings" });
    }
    if (!reason || String(reason).trim().length < 3) {
      return res.status(400).json({ error: "An audit reason (minimum 3 characters) is required for settings updates" });
    }

    const config = await getPlatformConfig();
    if (assignmentPolicy && typeof assignmentPolicy === "object") {
      config.assignmentPolicy = {
        ...config.assignmentPolicy.toObject(),
        ...assignmentPolicy,
        defaultNurseCapacity: Math.max(
          1,
          Number(assignmentPolicy.defaultNurseCapacity ?? config.assignmentPolicy.defaultNurseCapacity ?? 6)
        ),
      };
    }
    if (careLoopConfig && typeof careLoopConfig === "object") {
      config.careLoopConfig = {
        ...config.careLoopConfig.toObject(),
        ...careLoopConfig,
        defaultSlaMinutes: Math.max(
          1,
          Number(careLoopConfig.defaultSlaMinutes ?? config.careLoopConfig.defaultSlaMinutes ?? 15)
        ),
      };
    }
    if (aiConfig && typeof aiConfig === "object") {
      config.aiConfig = {
        ...config.aiConfig.toObject(),
        ...aiConfig,
        agentsEnabled: {
          ...(config.aiConfig?.agentsEnabled?.toObject?.() || config.aiConfig?.agentsEnabled || {}),
          ...(aiConfig.agentsEnabled || {}),
        },
      };
    }
    if (notificationConfig && typeof notificationConfig === "object") {
      config.notificationConfig = {
        ...config.notificationConfig.toObject(),
        ...notificationConfig,
      };
    }
    if (featureFlags && typeof featureFlags === "object") {
      config.featureFlags = {
        ...config.featureFlags.toObject(),
        ...featureFlags,
      };
    }

    config.updated_by_id = req.superAdmin.id;
    config.updated_by_email = req.superAdmin.email;
    await config.save();

    await logAudit({
      actorId: req.superAdmin.id,
      actorRole: "super_admin",
      action: "OWNER_UPDATED_PLATFORM_SETTINGS",
      resourceType: "PlatformConfig",
      resourceId: config._id,
      metadata: { reason: String(reason).trim() },
    });

    return res.json({ config });
  } catch (err) {
    return res.status(500).json({ error: "Failed to save platform settings" });
  }
});

module.exports = router;
