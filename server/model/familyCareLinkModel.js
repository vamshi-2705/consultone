const mongoose = require("mongoose");

const familyCareLinkSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    caregiver_patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      default: null,
      index: true,
    },
    caregiver_family_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "FamilyMember",
      default: null,
      index: true,
    },
    caregiver_name: {
      type: String,
      required: true,
      trim: true,
    },
    caregiver_phone: {
      type: String,
      default: "",
      trim: true,
    },
    caregiver_email: {
      type: String,
      default: "",
      lowercase: true,
      trim: true,
      index: true,
    },
    relation: {
      type: String,
      default: "Family",
      trim: true,
    },
    invite_code: {
      type: String,
      required: true,
      unique: true,
      index: true,
    },
    invite_token_hash: {
      type: String,
      default: null,
      index: true,
    },
    invite_expires_at: {
      type: Date,
      default: null,
    },
    patient_approved: {
      type: Boolean,
      default: true,
    },
    status: {
      type: String,
      enum: ["pending", "active", "revoked"],
      default: "pending",
      index: true,
    },
    permissions: {
      view_status: { type: Boolean, default: true },
      view_profile: { type: Boolean, default: true },
      view_appointments: { type: Boolean, default: true },
      view_reports: { type: Boolean, default: false },
      view_timeline: { type: Boolean, default: true },
      view_notifications: { type: Boolean, default: true },
      message_nurse: { type: Boolean, default: true },
      manage_reminders: { type: Boolean, default: true },
    },
    accepted_at: { type: Date, default: null },
    revoked_at: { type: Date, default: null },
    is_demo: {
      type: Boolean,
      default: false,
      index: true,
    },
  },
  { timestamps: true }
);

familyCareLinkSchema.index({ patient_id: 1, caregiver_patient_id: 1 });
familyCareLinkSchema.index({ patient_id: 1, caregiver_family_id: 1 });

const FamilyCareLink = mongoose.model("FamilyCareLink", familyCareLinkSchema);

module.exports = FamilyCareLink;
