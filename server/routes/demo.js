const express = require("express");
const {
  DEMO_ACCOUNTS,
  isDemoAllowed,
  setupDemoEnvironment,
  resetDemoData,
  simulateDemoMonitoringAlert,
} = require("../services/demoService");
const { requireAnyRole } = require("../middlewares/anyAuth");

const router = express.Router();

function requireDemoEnabled(req, res, next) {
  if (!isDemoAllowed()) {
    return res.status(403).json({
      error: "Demo mode is disabled in production unless ALLOW_DEMO_MODE=true",
    });
  }
  next();
}

router.get("/status", requireDemoEnabled, (req, res) => {
  return res.json({
    demoEnabled: true,
    demoSlaSeconds: Number(process.env.DEMO_SLA_SECONDS) || 15,
    accounts: Object.entries(DEMO_ACCOUNTS).map(([role, cfg]) => ({
      role,
      email: cfg.email,
      name: cfg.name,
    })),
  });
});

router.post("/setup", requireDemoEnabled, async (req, res) => {
  try {
    const result = await setupDemoEnvironment();
    return res.json({ ok: true, ...result });
  } catch (err) {
    console.error("Demo setup error:", err.message);
    return res.status(500).json({ error: "Failed to initialize demo environment" });
  }
});

router.post("/reset", requireDemoEnabled, requireAnyRole, async (req, res) => {
  try {
    if (!req.auth.isDemo && req.auth.role !== "admin") {
      return res.status(403).json({ error: "Demo reset requires a Demo session or Hospital Admin" });
    }
    const result = await setupDemoEnvironment();
    return res.json({ ok: true, reset: true, ...result });
  } catch (err) {
    console.error("Demo reset error:", err.message);
    return res.status(500).json({ error: "Failed to reset demo environment" });
  }
});

router.post("/simulate-watcher", requireDemoEnabled, requireAnyRole, async (req, res) => {
  try {
    if (!req.auth.isDemo) {
      return res.status(403).json({ error: "Simulation is restricted strictly to Demo Mode accounts" });
    }
    const outcome = await simulateDemoMonitoringAlert({
      sessionId: req.body?.sessionId || null,
      patientId: req.auth.role === "patient" ? req.auth.id : (req.body?.patientId || null),
      hospitalId: req.auth.hospitalId || null,
    });
    return res.status(201).json({ ok: true, ...outcome });
  } catch (err) {
    return res.status(400).json({ error: err.message || "Failed to run simulated event" });
  }
});

module.exports = router;
