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
    department: { type: String, default: "General Care", trim: true },
    availability_status: {
      type: String,
      enum: [
        "available",
        "busy",
        "at_capacity",
        "off_duty",
        "on_leave",
        "temporarily_unavailable",
      ],
      default: "available",
      index: true,
    },
    shift_schedule: {
      shift_name: { type: String, default: "Day Shift (08:00-20:00)" },
      start_time: { type: String, default: "08:00" },
      end_time: { type: String, default: "20:00" },
      days: {
        type: [String],
        default: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
      },
    },
    max_patient_capacity: { type: Number, default: null, min: 1, max: 50 },
    coverage_flagged: { type: Boolean, default: false },
    last_login_at: { type: Date, default: null },
    isActive: { type: Boolean, default: true },
    is_demo: { type: Boolean, default: false, index: true },
  },
  { timestamps: true }
);

const NurseModel = mongoose.model("nurses", nurseSchema);

module.exports = { NurseModel };
