const jwt = require("jsonwebtoken");
const Admin = require("../model/adminModel");

function getAdminJwtSecret() {
  const secret = process.env.JWT_SECRET_ADMIN || process.env.JWT_SECRET_NURSE || process.env.JWT_SECRET_DOCTOR;
  if (!secret) {
    throw new Error("JWT_SECRET_ADMIN is not configured");
  }
  return secret;
}

function getSuperAdminJwtSecret() {
  const explicit = process.env.JWT_SECRET_SUPER_ADMIN?.trim();
  if (explicit) return explicit;
  const base = process.env.JWT_SECRET_ADMIN || process.env.JWT_SECRET_NURSE || process.env.JWT_SECRET_DOCTOR;
  if (!base) {
    throw new Error("JWT_SECRET_SUPER_ADMIN is not configured");
  }
  // Domain-separated fallback ensures operational admin JWTs cannot verify as super_admin
  return `${base}::OWNER_SUPER_ADMIN_PORTAL_KEY`;
}

function createAdminToken(adminDoc) {
  if (adminDoc?.admin_tier === "owner_super_admin") {
    throw new Error("Owner Super Admin cannot be issued an operational admin token");
  }
  return jwt.sign(
    {
      id: adminDoc._id,
      email: adminDoc.email,
      name: adminDoc.name,
      hospitalId: adminDoc.hospital_id,
      role: "admin",
      adminTier: "operational",
      isDemo: Boolean(adminDoc.is_demo),
    },
    getAdminJwtSecret(),
    { expiresIn: "12h" }
  );
}

function createSuperAdminToken(ownerDoc) {
  if (
    !ownerDoc ||
    ownerDoc.admin_tier !== "owner_super_admin" ||
    ownerDoc.is_owner_immutable !== true ||
    ownerDoc.is_demo
  ) {
    throw new Error("Super Admin token requires the single immutable owner account");
  }
  return jwt.sign(
    {
      id: ownerDoc._id,
      email: ownerDoc.email,
      name: ownerDoc.name,
      hospitalId: ownerDoc.hospital_id,
      role: "super_admin",
      adminTier: "owner_super_admin",
      isOwner: true,
      isDemo: false,
    },
    getSuperAdminJwtSecret(),
    { expiresIn: "8h" }
  );
}

function validateAdminToken(token) {
  return jwt.verify(token, getAdminJwtSecret());
}

function validateSuperAdminToken(token) {
  return jwt.verify(token, getSuperAdminJwtSecret());
}

async function checkValidAdmin(req, res, next) {
  try {
    const token = req.headers.authorization?.split(" ")[1];
    if (!token) {
      return res.status(401).json({ error: "Admin authentication token required" });
    }
    const decoded = validateAdminToken(token);
    if (!decoded || !decoded.id || decoded.role !== "admin") {
      return res.status(403).json({ error: "Hospital Administrator privileges required" });
    }
    const adminDoc = await Admin.findById(decoded.id)
      .select("isActive admin_tier is_demo permissions hospital_id name email")
      .lean();
    if (!adminDoc || !adminDoc.isActive || adminDoc.admin_tier === "owner_super_admin") {
      return res.status(403).json({ error: "Operational Hospital Administrator account required" });
    }
    req.admin = {
      ...decoded,
      adminTier: "operational",
      permissions: adminDoc.permissions || {
        can_manage_assignments: true,
        can_verify_doctors: true,
        can_view_audit: true,
      },
    };
    next();
  } catch (err) {
    return res.status(401).json({ error: "Invalid or expired admin token" });
  }
}

async function checkValidOwnerSuperAdmin(req, res, next) {
  try {
    const token = req.headers.authorization?.split(" ")[1];
    if (!token) {
      return res.status(401).json({ error: "Owner Super Admin authentication token required" });
    }
    const decoded = validateSuperAdminToken(token);
    if (
      !decoded ||
      !decoded.id ||
      decoded.role !== "super_admin" ||
      decoded.adminTier !== "owner_super_admin" ||
      decoded.isDemo === true
    ) {
      return res.status(403).json({ error: "Exclusive Owner Super Admin privileges required" });
    }

    const ownerDoc = await Admin.findById(decoded.id)
      .select("-password")
      .lean();
    if (
      !ownerDoc ||
      !ownerDoc.isActive ||
      ownerDoc.is_demo === true ||
      ownerDoc.admin_tier !== "owner_super_admin" ||
      ownerDoc.is_owner_immutable !== true
    ) {
      return res.status(403).json({ error: "Exclusive Owner Super Admin verification failed" });
    }

    const configuredEmail = process.env.OWNER_SUPER_ADMIN_EMAIL?.trim().toLowerCase();
    if (configuredEmail && ownerDoc.email !== configuredEmail) {
      return res.status(403).json({ error: "Token does not match configured platform owner" });
    }

    req.superAdmin = {
      id: String(ownerDoc._id),
      email: ownerDoc.email,
      name: ownerDoc.name,
      hospitalId: ownerDoc.hospital_id ? String(ownerDoc.hospital_id) : null,
      role: "super_admin",
      isOwner: true,
    };
    next();
  } catch (err) {
    return res.status(401).json({ error: "Invalid or expired Owner Super Admin token" });
  }
}

module.exports = {
  createAdminToken,
  createSuperAdminToken,
  validateAdminToken,
  validateSuperAdminToken,
  checkValidAdmin,
  checkValidOwnerSuperAdmin,
};
