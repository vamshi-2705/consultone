const { validateToken } = require("../services/doctorAuth");

function doctorMiddleware(req, res, next) {
  try {
    const token = req.headers.authorization?.split(" ")[1];

    if (!token) {
      return res.status(403).json({
        error: "You are not signed in",
      });
    }

    const decoded = validateToken(token);

    if (!decoded || !decoded.id) {
      return res.status(403).json({
        error: "You are not signed in",
      });
    }

    req.doctorId = decoded.id;
    req.doctorIsDemo = Boolean(decoded.isDemo);
    next();
  } catch (error) {
    console.error("Doctor middleware error:", error.message);
    return res.status(403).json({
      error: "Invalid or expired token",
    });
  }
}

module.exports = {
  doctorMiddleware,
};
