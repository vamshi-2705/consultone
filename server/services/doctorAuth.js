const jwt = require("jsonwebtoken");

function getDoctorJwtSecret() {
  const secret = process.env.JWT_SECRET_DOCTOR;
  if (!secret) {
    throw new Error("JWT_SECRET_DOCTOR is not configured");
  }
  return secret;
}

function createToken(doctor) {
  return jwt.sign(
    {
      id: doctor._id,
      isDemo: Boolean(doctor.is_demo),
    },
    getDoctorJwtSecret()
  );
}

function validateToken(token) {
  return jwt.verify(token, getDoctorJwtSecret());
}

module.exports = {
  createToken,
  validateToken,
};
