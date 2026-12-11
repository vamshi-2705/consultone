const mongoose = require("mongoose");

const attachmentSchema = new mongoose.Schema(
  {
    url: { type: String, required: true },
    fileName: { type: String, default: "attachment" },
    mimeType: { type: String, default: "" },
    sizeBytes: { type: Number, default: 0 },
    reportId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "MedicalReport",
      default: null,
    },
  },
  { _id: false }
);

const familyNurseMessageSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    assigned_nurse_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "nurses",
      default: null,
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
      enum: ["caregiver", "family", "patient", "nurse", "doctor"],
      required: true,
    },
    sender_name: {
      type: String,
      default: "Family Member",
      trim: true,
    },
    message: {
      type: String,
      default: "",
      trim: true,
    },
    attachments: {
      type: [attachmentSchema],
      default: [],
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
    is_demo: {
      type: Boolean,
      default: false,
      index: true,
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
