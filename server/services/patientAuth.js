const jwt = require("jsonwebtoken");

function getPatientJwtSecret() {
  const secret = process.env.JWT_SECRET_PATIENT;
  if (!secret) {
    throw new Error("JWT_SECRET_PATIENT is not configured");
  }
  return secret;
}

// Creating token for patient
function createPatientToken(patient) {
  const payload = {
    id: patient._id,
    email: patient.email,
    role: patient.role,
    isDemo: Boolean(patient.is_demo),
  };
  return jwt.sign(payload, getPatientJwtSecret());
}

// Token validity checking
function validPatientToken(token) {
  return jwt.verify(token, getPatientJwtSecret());
}

// Middleware for token checking
function checkValidPatient(req, res, next) {
  const token = req.headers.authorization?.split(" ")[1];
  if (!token) {
    return res.status(401).json({
      message: "Authentication token required",
    });
  }
  try {
    const patientPayload = validPatientToken(token);
    req.patient = patientPayload;
    next();
  } catch (error) {
    return res.status(401).json({
      message: "Invalid or expired token",
    });
  }
}

module.exports = {
  createPatientToken,
  validPatientToken,
  checkValidPatient,
};
