const mongoose = require("mongoose");

const careTaskSchema = new mongoose.Schema(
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
    title: { type: String, required: true, trim: true },
    description: { type: String, default: "", trim: true },
    task_type: {
      type: String,
      enum: [
        "initial_assessment",
        "vital_check",
        "alert_review",
        "doctor_review",
        "discharge_followup",
        "handoff_action",
        "general",
      ],
      default: "general",
    },
    priority: {
      type: String,
      enum: ["low", "medium", "high", "critical"],
      default: "medium",
      index: true,
    },
    status: {
      type: String,
      enum: ["pending", "acknowledged", "in_progress", "escalated", "completed", "cancelled"],
      default: "pending",
      index: true,
    },
    assigned_role: {
      type: String,
      enum: ["nurse", "doctor", "admin"],
      default: "nurse",
    },
    assigned_to_id: { type: String, default: null, index: true },
    assigned_to_name: { type: String, default: "On-duty Staff" },
    due_at: { type: Date, default: null, index: true },
    acknowledged_at: { type: Date, default: null },
    acknowledged_by_id: { type: String, default: null },
    acknowledged_by_name: { type: String, default: null },
    completed_at: { type: Date, default: null },
    completed_by_id: { type: String, default: null },
    resolution_notes: { type: String, default: "" },
    escalation_level: { type: Number, default: 0 },
    last_escalated_at: { type: Date, default: null },
    escalated_to_role: { type: String, default: null },
    rule_code: { type: String, default: "" },
    triggered_by_event_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "CareEvent",
      default: null,
    },
    linked_alert_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "ErAlert",
      default: null,
    },
    idempotency_key: { type: String, trim: true },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

careTaskSchema.index({ idempotency_key: 1 }, { unique: true, sparse: true });
careTaskSchema.index({ hospital_id: 1, status: 1, due_at: 1 });

module.exports = mongoose.model("CareTask", careTaskSchema);
