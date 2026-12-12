const express = require("express");
const bcrypt = require("bcryptjs");
const Admin = require("../model/adminModel");
const { DoctorModel } = require("../model/doctorModel");
const AuditLog = require("../model/auditLogModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");
const { createAdminToken, checkValidAdmin } = require("../services/adminAuth");
const { computeHospitalAnalytics } = require("../services/hospitalAnalyticsService");
const { logAudit } = require("../services/auditService");

const router = express.Router();

/**
 * Env-based Hospital Admin bootstrap: only provisions if ADMIN_SEED_EMAIL & ADMIN_SEED_PASSWORD are explicitly configured.
 */
async function ensureSeededAdminFromEnv() {
  const email = process.env.ADMIN_SEED_EMAIL?.trim().toLowerCase();
  const password = process.env.ADMIN_SEED_PASSWORD;
  if (!email || !password) return null;

  const existing = await Admin.findOne({ email });
  if (existing) return existing;

  const hospital = await ensureDefaultHospital();
  const hashedPassword = await bcrypt.hash(password, 10);
  return Admin.create({
    hospital_id: hospital._id,
    name: process.env.ADMIN_SEED_NAME?.trim() || "Hospital Administrator",
    email,
    password: hashedPassword,
  });
}

router.post("/login", async (req, res) => {
  try {
    await ensureSeededAdminFromEnv();
    const { email, password } = req.body;
    if (!email || !password) {
      return res.status(400).json({ error: "Email and password are required" });
    }

    const adminDoc = await Admin.findOne({
      email: String(email).toLowerCase().trim(),
    }).populate("hospital_id", "name city code");

    if (!adminDoc || !adminDoc.isActive) {
      await logAudit({
        actorRole: "anonymous",
        action: "ADMIN_LOGIN_FAILED",
        resourceType: "Admin",
        metadata: { email: String(email).toLowerCase().trim(), reason: "inactive_or_not_found" },
      });
      return res.status(401).json({ error: "Invalid administrator credentials" });
    }

    if (adminDoc.admin_tier === "owner_super_admin" || adminDoc.is_owner_immutable) {
      await logAudit({
        actorId: adminDoc._id,
        actorRole: "admin",
        action: "OWNER_BLOCKED_ON_OPERATIONAL_ADMIN_LOGIN",
        resourceType: "Admin",
        resourceId: adminDoc._id,
      });
      return res.status(403).json({
        error: "Platform Owner Super Admin must sign in through the protected /super-admin portal",
      });
    }

    const valid = await bcrypt.compare(String(password), adminDoc.password);
    if (!valid) {
      await logAudit({
        actorId: adminDoc._id,
        actorRole: "admin",
        action: "ADMIN_LOGIN_FAILED",
        resourceType: "Admin",
        resourceId: adminDoc._id,
        metadata: { reason: "bad_password" },
      });
      return res.status(401).json({ error: "Invalid administrator credentials" });
    }

    await Admin.updateOne({ _id: adminDoc._id }, { $set: { last_login_at: new Date() } });
    const token = createAdminToken(adminDoc);
    await logAudit({
      actorId: adminDoc._id,
      actorRole: "admin",
      action: "ADMIN_LOGIN",
      resourceType: "Admin",
      resourceId: adminDoc._id,
    });

    return res.json({
      token,
      role: "admin",
      isDemo: Boolean(adminDoc.is_demo),
      admin: {
        id: adminDoc._id,
        name: adminDoc.name,
        email: adminDoc.email,
        hospitalId: adminDoc.hospital_id?._id || adminDoc.hospital_id,
        hospitalName: adminDoc.hospital_id?.name || "ConsultOne General Hospital",
      },
    });
  } catch (err) {
    console.error("Admin login error:", err.message);
    return res.status(500).json({ error: "Administrator login failed" });
  }
});

router.get("/profile", checkValidAdmin, async (req, res) => {
  try {
    const adminDoc = await Admin.findById(req.admin.id)
      .select("-password")
      .populate("hospital_id", "name city code")
      .lean();
    if (!adminDoc) return res.status(404).json({ error: "Admin not found" });
    return res.json({ admin: adminDoc });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load admin profile" });
  }
});

router.get("/analytics", checkValidAdmin, async (req, res) => {
  try {
    const hospital = await ensureDefaultHospital();
    const analytics = await computeHospitalAnalytics(
      req.admin.hospitalId || hospital._id,
      Boolean(req.admin?.isDemo)
    );
    return res.json(analytics);
  } catch (err) {
    console.error("Hospital analytics error:", err.message);
    return res.status(500).json({ error: "Failed to compute hospital analytics" });
  }
});

router.get("/doctors/unverified", checkValidAdmin, async (req, res) => {
  try {
    const isDemo = Boolean(req.admin?.isDemo);
    const doctors = await DoctorModel.find({
      isVerified: false,
      ...(isDemo ? { is_demo: true } : { is_demo: { $ne: true } }),
    })
      .select("-password -fcmToken")
      .sort({ createdAt: -1 })
      .lean();
    return res.json({ doctors });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load unverified doctors" });
  }
});

router.post("/doctors/:id/verify", checkValidAdmin, async (req, res) => {
  try {
    const doctor = await DoctorModel.findByIdAndUpdate(
      req.params.id,
      { $set: { isVerified: true } },
      { returnDocument: "after" }
    ).select("-password -fcmToken");
    if (!doctor) return res.status(404).json({ error: "Doctor not found" });

    await logAudit({
      actorId: req.admin.id,
      actorRole: "admin",
      action: "ADMIN_VERIFIED_DOCTOR",
      resourceType: "Doctor",
      resourceId: doctor._id,
    });
    return res.json({ doctor });
  } catch (err) {
    return res.status(500).json({ error: "Failed to verify doctor" });
  }
});

router.get("/audit-logs", checkValidAdmin, async (req, res) => {
  try {
    const logs = await AuditLog.find().sort({ createdAt: -1 }).limit(80).lean();
    return res.json({ logs });
  } catch (err) {
    return res.status(500).json({ error: "Failed to fetch audit logs" });
  }
});

module.exports = router;
