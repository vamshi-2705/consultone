const mongoose = require("mongoose");

const careReminderSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    created_by_id: {
      type: mongoose.Schema.Types.ObjectId,
      required: true,
    },
    created_by_role: {
      type: String,
      enum: ["patient", "caregiver", "nurse", "doctor"],
      required: true,
    },
    title: {
      type: String,
      required: true,
      trim: true,
    },
    notes: {
      type: String,
      default: "",
      trim: true,
    },
    reminder_type: {
      type: String,
      enum: ["follow_up", "appointment", "lab_test", "medication", "other"],
      default: "follow_up",
    },
    due_at: {
      type: Date,
      required: true,
      index: true,
    },
    status: {
      type: String,
      enum: ["pending", "completed", "missed"],
      default: "pending",
      index: true,
    },
    completed_at: {
      type: Date,
      default: null,
    },
  },
  { timestamps: true }
);

careReminderSchema.index({ patient_id: 1, due_at: 1 });

const CareReminder = mongoose.model("CareReminder", careReminderSchema);

module.exports = CareReminder;
