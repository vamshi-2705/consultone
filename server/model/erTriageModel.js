const mongoose = require("mongoose");

const erTriageSchema = new mongoose.Schema(
  {
    session_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "ErSession",
      required: true,
      index: true,
    },
    main_complaint: { type: String, default: "" },
    pain_level: { type: Number, min: 0, max: 10, default: 0 },
    duration_hours: { type: Number, default: 0 },
    previous_conditions: { type: String, default: "none" },
    current_medications: { type: String, default: "none" },
    summary: { type: String, default: "" },
    raw_responses: { type: mongoose.Schema.Types.Mixed, default: {} },
  },
  { timestamps: true }
);

const ErTriage = mongoose.model("ErTriage", erTriageSchema);

module.exports = ErTriage;
