const mongoose = require("mongoose");

const structuredMetricSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true },
    value: { type: String, required: true, trim: true },
    numeric_value: { type: Number, default: null },
    unit: { type: String, default: "", trim: true },
    reference_range: { type: String, default: "", trim: true },
    status: {
      type: String,
      enum: ["normal", "high", "low", "abnormal", "unknown"],
      default: "unknown",
    },
  },
  { _id: false }
);

const medicalReportSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    uploaded_by_id: {
      type: mongoose.Schema.Types.ObjectId,
      required: true,
    },
    uploaded_by_role: {
      type: String,
      enum: ["patient", "doctor", "nurse"],
      required: true,
    },
    title: {
      type: String,
      required: true,
      trim: true,
    },
    category: {
      type: String,
      enum: ["lab", "imaging", "prescription", "discharge", "other"],
      default: "lab",
    },
    report_date: {
      type: Date,
      default: Date.now,
      index: true,
    },
    file_url: {
      type: String,
      default: "",
    },
    file_name: {
      type: String,
      default: "",
    },
    mime_type: {
      type: String,
      default: "",
    },
    extracted_text: {
      type: String,
      default: "",
    },
    structured_metrics: {
      type: [structuredMetricSchema],
      default: [],
    },
    patient_summary: {
      type: String,
      default: "",
    },
    clinician_notes: {
      type: String,
      default: "",
    },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

medicalReportSchema.index({ patient_id: 1, report_date: -1 });

const MedicalReport = mongoose.model("MedicalReport", medicalReportSchema);

module.exports = MedicalReport;
