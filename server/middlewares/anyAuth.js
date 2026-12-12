const { validPatientToken } = require("../services/patientAuth");
const { validateToken: validDoctorToken } = require("../services/doctorAuth");
const { validateNurseToken } = require("../services/nurseAuth");
const { validateAdminToken, validateSuperAdminToken } = require("../services/adminAuth");
const { validFamilyToken } = require("../services/familyAuth");

/**
 * Shared authentication middleware accepting Patient, Family, Doctor, Nurse, Admin, or Super Admin JWTs.
 * Sets req.auth = { id, role, email, name, hospitalId, isDemo }.
 */
function requireAnyRole(req, res, next) {
  const token = req.headers.authorization?.split(" ")[1];
  if (!token) {
    return res.status(401).json({ error: "Authentication token required" });
  }

  for (const [role, verifyFn] of [
    ["family", validFamilyToken],
    ["patient", validPatientToken],
    ["doctor", validDoctorToken],
    ["nurse", validateNurseToken],
    ["admin", validateAdminToken],
    ["super_admin", validateSuperAdminToken],
  ]) {
    try {
      const payload = verifyFn(token);
      if (payload?.id) {
        if ((role === "nurse" || role === "admin" || role === "family" || role === "super_admin") && payload.role !== role) {
          continue;
        }
        if (role === "patient" && payload.role && payload.role !== "patient") {
          continue;
        }
        req.auth = {
          id: String(payload.id),
          role,
          email: payload.email || null,
          name: payload.name || null,
          hospitalId: payload.hospitalId || null,
          isDemo: Boolean(payload.isDemo),
        };
        return next();
      }
    } catch (_) {
      // Try next role secret
    }
  }

  return res.status(401).json({ error: "Invalid or expired token" });
}

module.exports = { requireAnyRole };
