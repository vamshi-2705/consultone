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
      enum: ["critical", "no_response", "escalation"],
      required: true,
    },
    message: {
      type: String,
      required: true,
    },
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

const ErAlert = mongoose.model("ErAlert", erAlertSchema);

module.exports = ErAlert;
