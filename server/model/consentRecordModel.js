const mongoose = require("mongoose");

const consentRecordSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    consent_type: {
      type: String,
      enum: [
        "clinical_data_sharing",
        "ai_care_assistance",
        "family_care_access",
        "research_anonymized",
      ],
      required: true,
    },
    granted: {
      type: Boolean,
      required: true,
      default: true,
    },
    grantee_role: {
      type: String,
      enum: ["staff", "family", "ai_assistant", "hospital"],
      default: "staff",
    },
    grantee_user_id: { type: String, default: null },
    scope: { type: [String], default: ["status", "timeline"] },
    notes: { type: String, default: "", trim: true },
    granted_at: { type: Date, default: null },
    revoked_at: { type: Date, default: null },
    updated_by_id: { type: String, default: null },
    updated_by_role: { type: String, default: "patient" },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

consentRecordSchema.index({ patient_id: 1, consent_type: 1, grantee_user_id: 1 });

module.exports = mongoose.model("ConsentRecord", consentRecordSchema);
