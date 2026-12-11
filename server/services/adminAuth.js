const jwt = require("jsonwebtoken");

function getAdminJwtSecret() {
  const secret = process.env.JWT_SECRET_ADMIN || process.env.JWT_SECRET_NURSE || process.env.JWT_SECRET_DOCTOR;
  if (!secret) {
    throw new Error("JWT_SECRET_ADMIN is not configured");
  }
  return secret;
}

function createAdminToken(adminDoc) {
  return jwt.sign(
    {
      id: adminDoc._id,
      email: adminDoc.email,
      name: adminDoc.name,
      hospitalId: adminDoc.hospital_id,
      role: "admin",
      isDemo: Boolean(adminDoc.is_demo),
    },
    getAdminJwtSecret(),
    { expiresIn: "12h" }
  );
}

function validateAdminToken(token) {
  return jwt.verify(token, getAdminJwtSecret());
}

function checkValidAdmin(req, res, next) {
  try {
    const token = req.headers.authorization?.split(" ")[1];
    if (!token) {
      return res.status(401).json({ error: "Admin authentication token required" });
    }
    const decoded = validateAdminToken(token);
    if (!decoded || !decoded.id || decoded.role !== "admin") {
      return res.status(403).json({ error: "Hospital Administrator privileges required" });
    }
    req.admin = decoded;
    next();
  } catch (err) {
    return res.status(401).json({ error: "Invalid or expired admin token" });
  }
}

module.exports = {
  createAdminToken,
  validateAdminToken,
  checkValidAdmin,
};
