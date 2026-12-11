const { validPatientToken } = require("../services/patientAuth");
const { validateToken: validDoctorToken } = require("../services/doctorAuth");
const { validateNurseToken } = require("../services/nurseAuth");
const { validateAdminToken } = require("../services/adminAuth");

/**
 * Shared authentication middleware accepting Patient, Doctor, Nurse, or Admin JWTs.
 * Sets req.auth = { id, role, hospitalId }.
 */
function requireAnyRole(req, res, next) {
  const token = req.headers.authorization?.split(" ")[1];
  if (!token) {
    return res.status(401).json({ error: "Authentication token required" });
  }

  for (const [role, verifyFn] of [
    ["patient", validPatientToken],
    ["doctor", validDoctorToken],
    ["nurse", validateNurseToken],
    ["admin", validateAdminToken],
  ]) {
    try {
      const payload = verifyFn(token);
      if (payload?.id) {
        if ((role === "nurse" || role === "admin") && payload.role !== role) {
          continue;
        }
        req.auth = {
          id: String(payload.id),
          role,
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
