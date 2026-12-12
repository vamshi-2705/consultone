const mongoose = require("mongoose");

const adminSchema = new mongoose.Schema(
  {
    hospital_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Hospital",
      required: true,
    },
    name: {
      type: String,
      required: true,
      trim: true,
    },
    email: {
      type: String,
      required: true,
      unique: true,
      lowercase: true,
      trim: true,
    },
    password: {
      type: String,
      required: true,
    },
    department: {
      type: String,
      default: "Hospital Administration",
    },
    admin_tier: {
      type: String,
      enum: ["operational", "owner_super_admin"],
      default: "operational",
    },
    is_owner_immutable: {
      type: Boolean,
      default: false,
    },
    permissions: {
      can_manage_assignments: { type: Boolean, default: true },
      can_verify_doctors: { type: Boolean, default: true },
      can_view_audit: { type: Boolean, default: true },
    },
    last_login_at: {
      type: Date,
      default: null,
    },
    isActive: {
      type: Boolean,
      default: true,
    },
    is_demo: {
      type: Boolean,
      default: false,
      index: true,
    },
  },
  { timestamps: true }
);

// Enforces AT MOST ONE Owner Super Admin account in MongoDB at the database engine level.
adminSchema.index(
  { admin_tier: 1 },
  {
    name: "unique_single_owner_super_admin",
    unique: true,
    partialFilterExpression: { admin_tier: "owner_super_admin" },
  }
);

adminSchema.pre("save", function guardOwnerDemoMismatch() {
  if (this.admin_tier === "owner_super_admin" && this.is_demo) {
    throw new Error("Owner Super Admin cannot be marked as a demo account");
  }
});

module.exports = mongoose.model("Admin", adminSchema);
