const mongoose = require("mongoose");

const medicationItemSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true },
    dosage: { type: String, default: "", trim: true },
    frequency: { type: String, default: "", trim: true },
  },
  { _id: false }
);

const patientMedicalProfileSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      unique: true,
      index: true,
    },
    blood_group: {
      type: String,
      default: "",
      trim: true,
    },
    allergies: {
      type: [String],
      default: [],
    },
    chronic_conditions: {
      type: [String],
      default: [],
    },
    current_medications: {
      type: [medicationItemSchema],
      default: [],
    },
    past_surgeries: {
      type: [String],
      default: [],
    },
    family_history: {
      type: String,
      default: "",
    },
    emergency_contact: {
      name: { type: String, default: "" },
      relation: { type: String, default: "" },
      phone: { type: String, default: "" },
    },
  },
  { timestamps: true }
);

const PatientMedicalProfile = mongoose.model(
  "PatientMedicalProfile",
  patientMedicalProfileSchema
);

module.exports = PatientMedicalProfile;
