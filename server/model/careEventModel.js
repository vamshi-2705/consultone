const mongoose = require("mongoose");

const careEventSchema = new mongoose.Schema(
  {
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      default: null,
      index: true,
    },
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      default: null,
      index: true,
    },
    session_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "ErSession",
      default: null,
      index: true,
    },
    consultation_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "consultation",
      default: null,
    },
    event_type: {
      type: String,
      required: true,
      trim: true,
      index: true,
    },
    source_module: {
      type: String,
      enum: [
        "greeter",
        "watcher",
        "comforter",
        "commander",
        "consultation",
        "report",
        "discharge",
        "family",
        "consent",
        "handoff",
        "nurse_station",
        "system",
      ],
      default: "system",
      index: true,
    },
    actor_id: { type: String, default: null },
    actor_role: {
      type: String,
      enum: ["patient", "family", "caregiver", "nurse", "doctor", "admin", "anonymous", "system"],
      default: "system",
    },
    title: { type: String, required: true, trim: true },
    description: { type: String, default: "", trim: true },
    severity: {
      type: String,
      enum: ["info", "low", "medium", "high", "critical"],
      default: "info",
      index: true,
    },
    payload: { type: mongoose.Schema.Types.Mixed, default: {} },
    status: {
      type: String,
      enum: ["recorded", "processed", "failed"],
      default: "recorded",
    },
    idempotency_key: {
      type: String,
      trim: true,
    },
    audit_log_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "AuditLog",
      default: null,
    },
    retries: { type: Number, default: 0 },
    last_error: { type: String, default: "" },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

careEventSchema.index({ idempotency_key: 1 }, { unique: true, sparse: true });
careEventSchema.index({ patient_id: 1, createdAt: -1 });
careEventSchema.index({ hospital_id: 1, createdAt: -1 });

module.exports = mongoose.model("CareEvent", careEventSchema);
