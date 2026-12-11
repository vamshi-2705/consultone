const jwt = require("jsonwebtoken");

function getFamilyJwtSecret() {
  const secret = process.env.JWT_SECRET_FAMILY || process.env.JWT_SECRET_PATIENT;
  if (!secret) {
    throw new Error("JWT_SECRET_FAMILY or JWT_SECRET_PATIENT is not configured");
  }
  return secret;
}

function createFamilyToken(familyMember) {
  const payload = {
    id: familyMember._id,
    email: familyMember.email,
    name: familyMember.name,
    role: "family",
    isDemo: Boolean(familyMember.is_demo),
  };
  return jwt.sign(payload, getFamilyJwtSecret(), { expiresIn: "7d" });
}

function validFamilyToken(token) {
  const payload = jwt.verify(token, getFamilyJwtSecret());
  if (payload?.role !== "family") {
    throw new Error("Not a family token");
  }
  return payload;
}

module.exports = {
  createFamilyToken,
  validFamilyToken,
};
