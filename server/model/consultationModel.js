const mongoose = require("mongoose");
const Schema = mongoose.Schema;

const consultSchema = new mongoose.Schema(
  {
    full_name: {
      type: String,
      required: true,
    },

    age: {
      type: String,
      required: true,
    },

    gender: {
      type: String,
      required: true,
    },

    contactNo: {
      type: String,
      required: true,
    },

    Problem: {
      type: String,
    },

    life_style: {
      type: String,
    },

    // patient reference
    patient_id: {
      type: Schema.Types.ObjectId,
      ref: "patient",
    },

    // patient uploaded file (stored on Cloudinary)
    patientFileUrl: {
      type: String,
    },

    // doctor reference
    doctor_id: {
      type: Schema.Types.ObjectId,
      ref: "doctors",
    },

    // doctor uploaded prescription file
    doctorFileUrl: {
      type: String,
    },

    // doctor text prescription / response
    doctorTextResponse: {
      type: String,
    },

    // consultation type
    type: {
      type: String,
      enum: ["normal", "emergency"],
    },

    // consultation status
    status: {
      type: String,
      enum: ["pending", "responded"],
      default: "pending",
    },

    // Module 2: AI-assisted structured consultation summary
    ai_summary: {
      chief_complaint: { type: String, default: "" },
      clinical_findings: { type: String, default: "" },
      treatment_plan: { type: String, default: "" },
      patient_takeaways: { type: String, default: "" },
      follow_up_notes: { type: String, default: "" },
      language: { type: String, default: "en" },
      generated_at: { type: Date, default: null },
      generated_by_role: { type: String, default: "" },
    },
    is_demo: { type: Boolean, default: false, index: true },
  },
  {
    timestamps: true,
  }
);

const Consultation = mongoose.model("consultation", consultSchema);

module.exports = Consultation;
