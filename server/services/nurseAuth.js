const jwt = require("jsonwebtoken");

function getNurseJwtSecret() {
  const secret = process.env.JWT_SECRET_NURSE || process.env.JWT_SECRET_DOCTOR;
  if (!secret) {
    throw new Error("JWT_SECRET_NURSE is not configured");
  }
  return secret;
}

function createNurseToken(nurse) {
  return jwt.sign(
    {
      id: nurse._id,
      email: nurse.email,
      name: nurse.name,
      hospitalId: nurse.hospital_id,
      role: "nurse",
      isDemo: Boolean(nurse.is_demo),
    },
    getNurseJwtSecret(),
    { expiresIn: "12h" }
  );
}

function validateNurseToken(token) {
  return jwt.verify(token, getNurseJwtSecret());
}

module.exports = {
  createNurseToken,
  validateNurseToken,
};
