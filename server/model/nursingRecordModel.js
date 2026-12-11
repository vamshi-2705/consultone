const mongoose = require("mongoose");

const vitalsSubSchema = new mongoose.Schema(
  {
    temperature_f: { type: Number, default: null },
    bp_systolic: { type: Number, default: null },
    bp_diastolic: { type: Number, default: null },
    heart_rate: { type: Number, default: null },
    spo2: { type: Number, default: null },
    respiratory_rate: { type: Number, default: null },
  },
  { _id: false }
);

const revisionEntrySchema = new mongoose.Schema(
  {
    edited_by_id: { type: String, required: true },
    edited_by_name: { type: String, default: "Nurse" },
    edited_at: { type: Date, default: Date.now },
    previous_title: { type: String, default: "" },
    previous_notes: { type: String, default: "" },
    previous_vitals: { type: vitalsSubSchema, default: null },
    change_reason: { type: String, default: "" },
  },
  { _id: false }
);

const nursingRecordSchema = new mongoose.Schema(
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
      required: true,
      index: true,
    },
    nurse_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "nurses",
      required: true,
      index: true,
    },
    nurse_name: { type: String, default: "Assigned Nurse", trim: true },
    record_type: {
      type: String,
      enum: ["vitals", "observation", "nursing_note", "care_documentation", "report_link"],
      default: "observation",
    },
    category: {
      type: String,
      default: "general",
      trim: true,
    },
    title: { type: String, required: true, trim: true },
    notes: { type: String, default: "", trim: true },
    vitals: { type: vitalsSubSchema, default: null },
    linked_report_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "MedicalReport",
      default: null,
    },
    revision_history: {
      type: [revisionEntrySchema],
      default: [],
    },
    care_event_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "CareEvent",
      default: null,
    },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

nursingRecordSchema.index({ patient_id: 1, createdAt: -1 });

module.exports = mongoose.model("NursingRecord", nursingRecordSchema);
