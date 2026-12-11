const mongoose = require("mongoose");

const nurseSchema = new mongoose.Schema(
  {
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      required: true,
    },
    name: { type: String, required: true, trim: true },
    email: { type: String, required: true, unique: true, lowercase: true, trim: true },
    password: { type: String, required: true },
    phone: { type: String, default: "", trim: true },
    fcmToken: { type: String, default: null },
    role: { type: String, default: "nurse" },
    isActive: { type: Boolean, default: true },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

const NurseModel = mongoose.model("nurses", nurseSchema);

module.exports = { NurseModel };
