const mongoose = require("mongoose");

const clinicalHandoffSchema = new mongoose.Schema(
  {
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      required: true,
      index: true,
    },
    handoff_type: {
      type: String,
      enum: ["shift", "nurse_to_doctor"],
      default: "shift",
      index: true,
    },
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      default: null,
      index: true,
    },
    from_nurse_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "nurses",
      default: null,
      index: true,
    },
    from_nurse_name: { type: String, default: "", trim: true },
    target_doctor_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "doctors",
      default: null,
      index: true,
    },
    target_doctor_name: { type: String, default: "", trim: true },
    attached_report_ids: [
      {
        type: mongoose.Schema.Types.ObjectId,
        ref: "MedicalReport",
      },
    ],
    attached_record_ids: [
      {
        type: mongoose.Schema.Types.ObjectId,
        ref: "NursingRecord",
      },
    ],
    observations_summary: { type: String, default: "", trim: true },
    pending_concerns: { type: String, default: "", trim: true },
    clinician_instructions: { type: String, default: "", trim: true },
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
    ai_disclaimer: {
      type: String,
      default:
        "AI-generated handoff draft for care coordination only — NOT a confirmed medical diagnosis. Clinician verification required.",
    },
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
      enum: ["draft", "submitted", "verified", "corrected", "acknowledged"],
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
    care_task_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "CareTask",
      default: null,
    },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

module.exports = mongoose.model("ClinicalHandoff", clinicalHandoffSchema);
