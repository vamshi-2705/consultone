const cron = require("node-cron");
const { runWatcherCheckins } = require("./watcherAgent");
const { checkNoResponse } = require("./commanderAgent");
const { runPostDischargeCronCheck } = require("../dischargeService");
const { runCareLoopEscalations } = require("../careLoopService");

let started = false;

function startErCronJobs() {
  if (started) return;
  started = true;

  // Every 15 minutes: send Watcher check-in to waiting triaged sessions
  cron.schedule("*/15 * * * *", async () => {
    try {
      await runWatcherCheckins();
    } catch (err) {
      console.error("[ER CRON] Watcher check-in error:", err.message);
    }
  });

  // Every 30 minutes: create pending_review alert for unresponsive sessions
  cron.schedule("*/30 * * * *", async () => {
    try {
      await checkNoResponse();
    } catch (err) {
      console.error("[ER CRON] No-response check error:", err.message);
    }
  });

  // Every hour: notify overdue post-discharge patient check-ins
  cron.schedule("0 * * * *", async () => {
    try {
      await runPostDischargeCronCheck();
    } catch (err) {
      console.error("[DISCHARGE CRON] Reminder check error:", err.message);
    }
  });

  // Every 2 minutes: CareLoop SLA alert & task escalation check (deduplicated)
  cron.schedule("*/2 * * * *", async () => {
    try {
      await runCareLoopEscalations();
    } catch (err) {
      console.error("[CARELOOP CRON] Escalation check error:", err.message);
    }
  });

  // Fast 10-second watcher specifically for active Demo SLA expirations (15s demo window)
  const demoTimer = setInterval(async () => {
    try {
      await runCareLoopEscalations();
    } catch (_) {}
  }, 10000);
  if (demoTimer.unref) demoTimer.unref();

  console.log("[ER CRON] Scheduled CareLoop SLA (2m + 10s demo check), Watcher (15m), No-Response (30m) & Post-Discharge (60m) jobs.");
}

module.exports = { startErCronJobs };
