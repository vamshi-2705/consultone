const mongoose = require("mongoose");
const AiExecutionLog = require("../model/aiExecutionLogModel");

function sanitizeErrorMessage(err) {
  const raw = String(err?.message || err || "Unknown AI error");
  return raw
    .replace(/AIza[0-9A-Za-z_-]{15,}/g, "[REDACTED_KEY]")
    .replace(/Bearer\s+[0-9A-Za-z._-]+/gi, "Bearer [REDACTED]")
    .slice(0, 260);
}

async function recordAiExecution({
  agentName,
  status,
  modelUsed = "deterministic-fallback",
  latencyMs = 0,
  error = null,
  suggestionPreview = "",
  hospitalId = null,
  sessionId = null,
  isDemo = false,
}) {
  try {
    if (mongoose.connection.readyState !== 1) return null;
    return await AiExecutionLog.create({
      agent_name: agentName,
      status,
      model_used: modelUsed,
      latency_ms: Math.max(0, Math.round(Number(latencyMs) || 0)),
      error_summary: error ? sanitizeErrorMessage(error) : "",
      suggestion_preview: String(suggestionPreview || "").slice(0, 240),
      hospital_id: hospitalId || null,
      session_id: sessionId ? String(sessionId) : null,
      is_demo: Boolean(isDemo),
    });
  } catch (_) {
    return null;
  }
}

module.exports = { recordAiExecution, sanitizeErrorMessage };
