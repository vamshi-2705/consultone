const mongoose = require("mongoose");

const familyNurseMessageSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    care_link_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "FamilyCareLink",
      default: null,
    },
    sender_id: {
      type: mongoose.Schema.Types.ObjectId,
      required: true,
    },
    sender_role: {
      type: String,
      enum: ["caregiver", "patient", "nurse", "doctor"],
      required: true,
    },
    sender_name: {
      type: String,
      default: "Family Member",
      trim: true,
    },
    message: {
      type: String,
      required: true,
      trim: true,
    },
    urgent: {
      type: Boolean,
      default: false,
    },
    read_by_nurse: {
      type: Boolean,
      default: false,
    },
    read_by_family: {
      type: Boolean,
      default: false,
    },
  },
  { timestamps: true }
);

familyNurseMessageSchema.index({ patient_id: 1, createdAt: 1 });

const FamilyNurseMessage = mongoose.model(
  "FamilyNurseMessage",
  familyNurseMessageSchema
);

module.exports = FamilyNurseMessage;
