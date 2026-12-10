const mongoose = require("mongoose");

const erConditionCheckSchema = new mongoose.Schema(
  {
    session_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "ErSession",
      required: true,
      index: true,
    },
    reported_status: {
      type: String,
      enum: ["same", "better", "worse"],
      default: "same",
    },
    previous_severity: { type: String, default: "medium" },
    new_severity: { type: String, default: "medium" },
    escalated: { type: Boolean, default: false },
    nurse_alerted: { type: Boolean, default: false },
    clinician_reviewed: { type: Boolean, default: false },
  },
  { timestamps: true }
);

const ErConditionCheck = mongoose.model("ErConditionCheck", erConditionCheckSchema);

module.exports = ErConditionCheck;
