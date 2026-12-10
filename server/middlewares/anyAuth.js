const { validPatientToken } = require("../services/patientAuth");
const { validateToken: validDoctorToken } = require("../services/doctorAuth");
const { validateNurseToken } = require("../services/nurseAuth");

/**
 * Shared authentication middleware accepting Patient, Doctor, or Nurse JWTs.
 * Sets req.auth = { id, role }.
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
  ]) {
    try {
      const payload = verifyFn(token);
      if (payload?.id) {
        req.auth = { id: String(payload.id), role };
        return next();
      }
    } catch (_) {
      // Try next role secret
    }
  }

  return res.status(401).json({ error: "Invalid or expired token" });
}

module.exports = { requireAnyRole };
