const mongoose = require("mongoose");

const aiExecutionLogSchema = new mongoose.Schema(
  {
    agent_name: {
      type: String,
      enum: [
        "greeter",
        "watcher",
        "comforter",
        "commander",
        "analyzer",
        "copilot",
        "handoff",
        "discharge",
      ],
      required: true,
      index: true,
    },
    status: {
      type: String,
      enum: ["success", "fallback_deterministic", "error"],
      required: true,
      index: true,
    },
    model_used: { type: String, default: "deterministic-fallback" },
    latency_ms: { type: Number, default: 0 },
    error_summary: { type: String, default: "" },
    suggestion_preview: { type: String, default: "" },
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      default: null,
    },
    session_id: { type: String, default: null },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

aiExecutionLogSchema.index({ createdAt: -1, agent_name: 1 });

module.exports = mongoose.model("AiExecutionLog", aiExecutionLogSchema);
