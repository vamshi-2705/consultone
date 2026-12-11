const mongoose = require("mongoose");

const dischargeMedicationSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true },
    dosage: { type: String, default: "", trim: true },
    schedule_times: { type: [String], default: ["Morning"] },
    instructions: { type: String, default: "", trim: true },
    active: { type: Boolean, default: true },
  },
  { _id: false }
);

const dischargePlanSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    doctor_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "doctors",
      default: null,
    },
    nurse_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Nurse",
      default: null,
    },
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      default: null,
    },
    diagnosis_summary: {
      type: String,
      required: true,
      trim: true,
    },
    discharge_date: {
      type: Date,
      default: Date.now,
    },
    follow_up_date: {
      type: Date,
      default: null,
    },
    status: {
      type: String,
      enum: ["active", "attention_needed", "escalated", "completed"],
      default: "active",
      index: true,
    },
    medications: {
      type: [dischargeMedicationSchema],
      default: [],
    },
    warning_signs: {
      type: [String],
      default: [
        "Fever above 101°F",
        "Worsening chest pain or shortness of breath",
        "Severe dizziness or persistent vomiting",
      ],
    },
    check_in_frequency_hours: {
      type: Number,
      default: 24,
    },
    next_checkin_due_at: {
      type: Date,
      default: () => new Date(Date.now() + 24 * 60 * 60 * 1000),
      index: true,
    },
    last_checkin_at: {
      type: Date,
      default: null,
    },
    last_reminder_sent_at: {
      type: Date,
      default: null,
    },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

dischargePlanSchema.index({ patient_id: 1, createdAt: -1 });

const DischargePlan = mongoose.model("DischargePlan", dischargePlanSchema);

module.exports = DischargePlan;
