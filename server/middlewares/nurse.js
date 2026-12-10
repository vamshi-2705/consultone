const { validateNurseToken } = require("../services/nurseAuth");

function checkValidNurse(req, res, next) {
  try {
    const token = req.headers.authorization?.split(" ")[1];
    if (!token) {
      return res.status(401).json({ error: "Nurse authentication token required" });
    }

    const decoded = validateNurseToken(token);
    if (!decoded || !decoded.id || decoded.role !== "nurse") {
      return res.status(403).json({ error: "Invalid nurse credentials" });
    }

    req.nurse = decoded;
    next();
  } catch (error) {
    return res.status(401).json({ error: "Invalid or expired nurse token" });
  }
}

module.exports = { checkValidNurse };
