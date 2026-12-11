const mongoose = require("mongoose");

const workflowRuleSchema = new mongoose.Schema(
  {
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      default: null,
    },
    rule_code: {
      type: String,
      required: true,
      unique: true,
      trim: true,
      uppercase: true,
    },
    name: { type: String, required: true, trim: true },
    description: { type: String, default: "" },
    event_type: { type: String, required: true, trim: true, index: true },
    min_severity: {
      type: String,
      enum: ["info", "low", "medium", "high", "critical"],
      default: "info",
    },
    action_type: {
      type: String,
      enum: ["create_task", "create_alert", "create_task_and_alert"],
      required: true,
    },
    task_title: { type: String, default: "" },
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
    assigned_role: {
      type: String,
      enum: ["nurse", "doctor", "admin"],
      default: "nurse",
    },
    alert_type: {
      type: String,
      enum: ["critical", "no_response", "escalation", "task_overdue", "observation"],
      default: "escalation",
    },
    sla_minutes: { type: Number, default: 15, min: 1 },
    escalate_to_role: {
      type: String,
      enum: ["nurse", "doctor", "admin"],
      default: "doctor",
    },
    clinician_approved: { type: Boolean, default: true },
    approved_by: { type: String, default: "Hospital Medical Board" },
    is_active: { type: Boolean, default: true },
  },
  { timestamps: true }
);

module.exports = mongoose.model("WorkflowRule", workflowRuleSchema);
