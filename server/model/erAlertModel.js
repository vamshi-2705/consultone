const mongoose = require("mongoose");

const erAlertSchema = new mongoose.Schema(
  {
    session_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "ErSession",
      required: true,
      index: true,
    },
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      required: true,
      index: true,
    },
    alert_type: {
      type: String,
      enum: ["critical", "no_response", "escalation", "task_overdue", "observation"],
      required: true,
    },
    message: {
      type: String,
      required: true,
    },
    source_module: {
      type: String,
      enum: ["er", "discharge", "careloop"],
      default: "er",
    },
    assigned_to_id: { type: String, default: null },
    assigned_to_name: { type: String, default: null },
    response_deadline_at: { type: Date, default: null, index: true },
    escalation_level: { type: Number, default: 0 },
    escalated_at: { type: Date, default: null },
    escalated_to_role: { type: String, default: null },
    resolution_notes: { type: String, default: "" },
    care_event_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "CareEvent",
      default: null,
    },
    care_task_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "CareTask",
      default: null,
    },
    idempotency_key: { type: String, trim: true },
    is_demo: { type: Boolean, default: false, index: true },
    // Clinician-reviewed escalation state
    review_status: {
      type: String,
      enum: ["pending_review", "acknowledged", "escalated_to_doctor", "resolved"],
      default: "pending_review",
    },
    acknowledged: {
      type: Boolean,
      default: false,
    },
    reviewed_by_id: { type: String, default: null },
    reviewed_by_role: { type: String, default: null },
    reviewed_by_name: { type: String, default: null },
    review_notes: { type: String, default: "" },
    reviewed_at: { type: Date, default: null },
    escalated_doctor_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "doctors",
      default: null,
    },
    linked_consultation_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "consultation",
      default: null,
    },
  },
  { timestamps: true }
);

erAlertSchema.index({ idempotency_key: 1 }, { unique: true, sparse: true });

const ErAlert = mongoose.model("ErAlert", erAlertSchema);

module.exports = ErAlert;
