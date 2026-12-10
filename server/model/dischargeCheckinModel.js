const mongoose = require("mongoose");

const medicationLogSchema = new mongoose.Schema(
  {
    medication_name: { type: String, required: true, trim: true },
    taken: { type: Boolean, default: true },
    taken_at: { type: Date, default: Date.now },
    notes: { type: String, default: "", trim: true },
  },
  { _id: false }
);

const dischargeCheckinSchema = new mongoose.Schema(
  {
    plan_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "DischargePlan",
      required: true,
      index: true,
    },
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    overall_feeling: {
      type: String,
      enum: ["improving", "same", "worse"],
      default: "same",
    },
    pain_score: {
      type: Number,
      min: 0,
      max: 10,
      default: 2,
    },
    temperature_f: {
      type: Number,
      default: null,
    },
    reported_changes: {
      type: String,
      default: "",
      trim: true,
    },
    medication_adherence: {
      type: String,
      enum: ["all_taken", "missed_some", "none_taken"],
      default: "all_taken",
    },
    medication_logs: {
      type: [medicationLogSchema],
      default: [],
    },
    ai_risk_level: {
      type: String,
      enum: ["low", "moderate", "high", "critical"],
      default: "low",
    },
    ai_guidance: {
      type: String,
      default: "",
    },
    escalation_triggered: {
      type: Boolean,
      default: false,
      index: true,
    },
    escalation_status: {
      type: String,
      enum: [
        "none",
        "pending_staff_review",
        "acknowledged",
        "escalated_to_doctor",
        "resolved",
      ],
      default: "none",
      index: true,
    },
    escalation_reason: {
      type: String,
      default: "",
    },
    reviewed_by_id: {
      type: mongoose.Schema.Types.ObjectId,
      default: null,
    },
    reviewed_by_role: {
      type: String,
      default: "",
    },
    staff_notes: {
      type: String,
      default: "",
    },
    linked_consultation_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "consultation",
      default: null,
    },
  },
  { timestamps: true }
);

dischargeCheckinSchema.index({ plan_id: 1, createdAt: -1 });

const DischargeCheckin = mongoose.model(
  "DischargeCheckin",
  dischargeCheckinSchema
);

module.exports = DischargeCheckin;
