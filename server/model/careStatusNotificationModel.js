const mongoose = require("mongoose");

const careStatusNotificationSchema = new mongoose.Schema(
  {
    patient_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    recipient_user_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "patient",
      required: true,
      index: true,
    },
    category: {
      type: String,
      enum: [
        "er_update",
        "consultation_update",
        "nurse_message",
        "reminder",
        "access_update",
        "assignment",
        "handoff",
        "general",
      ],
      default: "general",
    },
    title: {
      type: String,
      required: true,
      trim: true,
    },
    body: {
      type: String,
      required: true,
      trim: true,
    },
    read: {
      type: Boolean,
      default: false,
      index: true,
    },
    metadata: {
      type: mongoose.Schema.Types.Mixed,
      default: {},
    },
  },
  { timestamps: true }
);

careStatusNotificationSchema.index({ recipient_user_id: 1, createdAt: -1 });

const CareStatusNotification = mongoose.model(
  "CareStatusNotification",
  careStatusNotificationSchema
);

module.exports = CareStatusNotification;
