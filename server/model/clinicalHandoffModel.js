const mongoose = require("mongoose");

const clinicalHandoffSchema = new mongoose.Schema(
  {
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      required: true,
      index: true,
    },
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      default: null,
    },
    shift_label: {
      type: String,
      default: "Shift Handover",
      trim: true,
    },
    department: {
      type: String,
      default: "Hospital-Wide",
      trim: true,
    },
    generated_by_id: { type: String, required: true },
    generated_by_role: { type: String, required: true },
    generated_by_name: { type: String, default: "Clinician" },
    ai_generated: { type: Boolean, default: true },
    ai_source_model: { type: String, default: "Gemini / CareLoop Structured Compiler" },
    structured_summary: {
      recent_updates: { type: [String], default: [] },
      pending_tasks: { type: [mongoose.Schema.Types.Mixed], default: [] },
      active_alerts: { type: [mongoose.Schema.Types.Mixed], default: [] },
      resolved_alerts: { type: [mongoose.Schema.Types.Mixed], default: [] },
      recent_observations: { type: [String], default: [] },
      outstanding_actions: { type: [String], default: [] },
      care_plan_notes: { type: [String], default: [] },
    },
    summary_text: { type: String, required: true },
    clinician_corrections: { type: String, default: "" },
    status: {
      type: String,
      enum: ["draft", "verified", "corrected", "acknowledged"],
      default: "draft",
      index: true,
    },
    verified_by_id: { type: String, default: null },
    verified_by_name: { type: String, default: null },
    verified_at: { type: Date, default: null },
    acknowledged_by_id: { type: String, default: null },
    acknowledged_by_name: { type: String, default: null },
    acknowledged_at: { type: Date, default: null },
    acknowledgement_notes: { type: String, default: "" },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

module.exports = mongoose.model("ClinicalHandoff", clinicalHandoffSchema);
