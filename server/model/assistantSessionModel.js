const mongoose = require("mongoose");

const assistantMessageSchema = new mongoose.Schema(
  {
    role: {
      type: String,
      enum: ["user", "assistant"],
      required: true,
    },
    content: {
      type: String,
      required: true,
    },
  },
  { timestamps: true }
);

const assistantSessionSchema = new mongoose.Schema(
  {
    user_id: {
      type: mongoose.Schema.Types.ObjectId,
      required: true,
      index: true,
    },
    user_role: {
      type: String,
      enum: ["patient", "doctor", "nurse"],
      required: true,
    },
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      default: null,
    },
    mode: {
      type: String,
      enum: ["voice_chat", "symptom_intake", "report_explain", "doctor_assist"],
      default: "voice_chat",
    },
    language: {
      type: String,
      enum: ["te", "hi", "en"],
      default: "en",
    },
    title: {
      type: String,
      default: "Health Assistant",
    },
    messages: {
      type: [assistantMessageSchema],
      default: [],
    },
    collected_symptoms: {
      chief_complaint: { type: String, default: "" },
      duration: { type: String, default: "" },
      severity: { type: Number, default: null },
      associated_symptoms: { type: [String], default: [] },
      red_flags: { type: [String], default: [] },
      recommended_speciality: { type: String, default: "" },
      urgency_level: {
        type: String,
        enum: ["routine", "soon", "urgent", "emergency", ""],
        default: "",
      },
      ready_for_consultation: { type: Boolean, default: false },
      structured_summary: { type: String, default: "" },
    },
  },
  { timestamps: true }
);

assistantSessionSchema.index({ user_id: 1, updatedAt: -1 });

const AssistantSession = mongoose.model(
  "AssistantSession",
  assistantSessionSchema
);

module.exports = AssistantSession;
