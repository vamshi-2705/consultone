const mongoose = require("mongoose");

const patientNurseAssignmentSchema = new mongoose.Schema(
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
    },
    nurse_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "nurses",
      required: true,
      index: true,
    },
    status: {
      type: String,
      enum: ["active", "reassigned", "ended"],
      default: "active",
      index: true,
    },
    assigned_by_id: { type: String, required: true },
    assigned_by_role: { type: String, required: true },
    assigned_by_name: { type: String, default: "Coordinator" },
    assignment_source: {
      type: String,
      enum: ["auto", "manual_owner", "manual_admin", "manual_staff", "demo"],
      default: "manual_staff",
    },
    department: { type: String, default: "General Care", trim: true },
    override_flag: { type: Boolean, default: false },
    previous_nurse_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "nurses",
      default: null,
    },
    coverage_required: { type: Boolean, default: false },
    reassignment_reason: { type: String, default: "", trim: true },
    notes: { type: String, default: "", trim: true },
    assigned_at: { type: Date, default: Date.now },
    ended_at: { type: Date, default: null },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

// Guarantees at database level that a patient can have at most ONE active primary nurse at any time.
patientNurseAssignmentSchema.index(
  { patient_id: 1 },
  {
    unique: true,
    partialFilterExpression: { status: "active" },
  }
);
patientNurseAssignmentSchema.index({ nurse_id: 1, status: 1 });

module.exports = mongoose.model(
  "PatientNurseAssignment",
  patientNurseAssignmentSchema
);
