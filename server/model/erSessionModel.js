const mongoose = require("mongoose");

const erSessionSchema = new mongoose.Schema(
  {
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      required: true,
    },
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      default: null,
    },
    patient_name: {
      type: String,
      default: "Guest Patient",
      trim: true,
    },
    checkInCode: {
      type: String,
      required: true,
      unique: true,
      uppercase: true,
      trim: true,
    },
    language: {
      type: String,
      enum: ["te", "hi", "en"],
      default: "te",
    },
    severity: {
      type: String,
      enum: ["pending", "low", "medium", "high", "critical"],
      default: "pending",
    },
    severity_score: {
      type: Number,
      default: 0,
      min: 0,
      max: 100,
    },
    department: {
      type: String,
      default: "Emergency",
      trim: true,
    },
    ai_suggested_severity: {
      type: String,
      enum: ["low", "medium", "high", "critical", null],
      default: null,
    },
    ai_suggested_score: {
      type: Number,
      default: null,
    },
    clinician_confirmed_severity: {
      type: String,
      enum: ["low", "medium", "high", "critical", null],
      default: null,
    },
    clinician_confirmed_by: {
      type: String,
      default: null,
    },
    clinician_confirmed_at: {
      type: Date,
      default: null,
    },
    queue_position: {
      type: Number,
      default: null,
    },
    status: {
      type: String,
      enum: ["waiting", "seen", "discharged"],
      default: "waiting",
    },
    triage_complete: {
      type: Boolean,
      default: false,
    },
    nurse_notes: {
      type: String,
      default: "",
    },
    last_check_in: {
      type: Date,
      default: Date.now,
    },
    called_at: {
      type: Date,
      default: null,
    },
    is_demo: {
      type: Boolean,
      default: false,
      index: true,
    },
  },
  { timestamps: true }
);

erSessionSchema.index({ hospital_id: 1, status: 1, severity_score: -1 });

const ErSession = mongoose.model("ErSession", erSessionSchema);

module.exports = ErSession;
