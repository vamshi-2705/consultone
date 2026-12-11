const mongoose = require("mongoose");

const familyMemberSchema = new mongoose.Schema(
  {
    name: {
      type: String,
      required: true,
      trim: true,
    },
    email: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
      index: true,
    },
    password: {
      type: String,
      required: true,
    },
    phoneNo: {
      type: String,
      default: "",
      trim: true,
    },
    fcmToken: {
      type: String,
      default: null,
    },
    role: {
      type: String,
      default: "family",
      immutable: true,
    },
    is_demo: {
      type: Boolean,
      default: false,
      index: true,
    },
  },
  { timestamps: true }
);

familyMemberSchema.index({ email: 1, is_demo: 1 }, { unique: true });

module.exports = mongoose.model("FamilyMember", familyMemberSchema);
