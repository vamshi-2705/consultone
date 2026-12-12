const mongoose = require("mongoose");

const pendingNurseAssignmentSchema = new mongoose.Schema(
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
    department: { type: String, default: "General Care", trim: true },
    trigger_source: {
      type: String,
      enum: ["er_checkin", "discharge", "nurse_unavailable", "manual_request"],
      default: "er_checkin",
    },
    status: {
      type: String,
      enum: ["pending", "resolved", "cancelled"],
      default: "pending",
      index: true,
    },
    priority: {
      type: String,
      enum: ["normal", "high", "urgent"],
      default: "normal",
    },
    reason: { type: String, default: "", trim: true },
    previous_nurse_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "nurses",
      default: null,
    },
    resolved_assignment_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "PatientNurseAssignment",
      default: null,
    },
    resolved_at: { type: Date, default: null },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

pendingNurseAssignmentSchema.index(
  { patient_id: 1 },
  {
    unique: true,
    partialFilterExpression: { status: "pending" },
  }
);

module.exports = mongoose.model(
  "PendingNurseAssignment",
  pendingNurseAssignmentSchema
);
