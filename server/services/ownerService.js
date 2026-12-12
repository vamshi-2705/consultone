const bcrypt = require("bcryptjs");
const Admin = require("../model/adminModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");

/**
 * Controlled single-owner Super Admin bootstrapper.
 * Never exposes public signup, never allows creating a second owner_super_admin,
 * and reads credentials strictly from environment variables.
 */
async function ensureOwnerSuperAdminFromEnv({
  email = process.env.OWNER_SUPER_ADMIN_EMAIL,
  password = process.env.OWNER_SUPER_ADMIN_PASSWORD,
  name = process.env.OWNER_SUPER_ADMIN_NAME || "ConsultOne Platform Owner",
  rotatePassword = false,
} = {}) {
  const cleanEmail = email?.trim().toLowerCase();
  if (!cleanEmail || !password) {
    return { status: "skipped", reason: "OWNER_SUPER_ADMIN_EMAIL or PASSWORD not set" };
  }
  if (cleanEmail.endsWith("@consultone.demo")) {
    throw new Error("Owner Super Admin cannot use a demo domain email");
  }

  const existingOwner = await Admin.findOne({ admin_tier: "owner_super_admin" });
  if (existingOwner) {
    if (existingOwner.email !== cleanEmail) {
      throw new Error(
        `Single-owner invariant: an Owner Super Admin already exists (${existingOwner.email}). Refusing to create another.`
      );
    }
    if (rotatePassword) {
      existingOwner.password = await bcrypt.hash(String(password), 12);
      existingOwner.name = String(name).trim() || existingOwner.name;
      existingOwner.isActive = true;
      existingOwner.is_demo = false;
      existingOwner.is_owner_immutable = true;
      await existingOwner.save();
      return { status: "updated", ownerId: String(existingOwner._id), email: existingOwner.email };
    }
    return { status: "exists", ownerId: String(existingOwner._id), email: existingOwner.email };
  }

  const hospital = await ensureDefaultHospital();
  const collision = await Admin.findOne({ email: cleanEmail });
  if (collision) {
    throw new Error(
      `Email ${cleanEmail} already belongs to an operational admin record; provision a distinct owner email or clear collision first.`
    );
  }

  const hashedPassword = await bcrypt.hash(String(password), 12);
  const created = await Admin.create({
    hospital_id: hospital._id,
    name: String(name).trim() || "ConsultOne Platform Owner",
    email: cleanEmail,
    password: hashedPassword,
    department: "Platform Governance",
    admin_tier: "owner_super_admin",
    is_owner_immutable: true,
    permissions: {
      can_manage_assignments: true,
      can_verify_doctors: true,
      can_view_audit: true,
    },
    isActive: true,
    is_demo: false,
  });

  return { status: "created", ownerId: String(created._id), email: created.email };
}

module.exports = { ensureOwnerSuperAdminFromEnv };
