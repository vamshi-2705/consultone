const mongoose = require("mongoose");

const platformConfigSchema = new mongoose.Schema(
  {
    singleton_key: {
      type: String,
      default: "main_platform_config",
      unique: true,
    },
    assignmentPolicy: {
      autoAssignEnabled: { type: Boolean, default: true },
      autoAssignOnErCheckin: { type: Boolean, default: true },
      autoAssignOnDischarge: { type: Boolean, default: true },
      defaultNurseCapacity: { type: Number, default: 6, min: 1, max: 50 },
      allowOperationalAdminAssign: { type: Boolean, default: true },
      tieBreaker: {
        type: String,
        enum: ["lowest_normalized_load", "lowest_count"],
        default: "lowest_normalized_load",
      },
    },
    careLoopConfig: {
      defaultSlaMinutes: { type: Number, default: 15, min: 1, max: 1440 },
      escalationEnabled: { type: Boolean, default: true },
    },
    aiConfig: {
      primaryModel: { type: String, default: "gemini-2.5-flash" },
      fallbackModel: { type: String, default: "gemini-2.5-flash-lite" },
      agentsEnabled: {
        greeter: { type: Boolean, default: true },
        watcher: { type: Boolean, default: true },
        comforter: { type: Boolean, default: true },
        commander: { type: Boolean, default: true },
      },
    },
    notificationConfig: {
      pushEnabled: { type: Boolean, default: true },
      assignNotifyPatient: { type: Boolean, default: true },
      assignNotifyNurse: { type: Boolean, default: true },
    },
    featureFlags: {
      demoModeControlsVisible: { type: Boolean, default: true },
      operationalAdminCanVerifyDoctors: { type: Boolean, default: true },
    },
    updated_by_id: { type: String, default: null },
    updated_by_email: { type: String, default: null },
  },
  { timestamps: true }
);

const PlatformConfig = mongoose.model("PlatformConfig", platformConfigSchema);

async function getPlatformConfig() {
  return PlatformConfig.findOneAndUpdate(
    { singleton_key: "main_platform_config" },
    { $setOnInsert: { singleton_key: "main_platform_config" } },
    { upsert: true, returnDocument: "after", setDefaultsOnInsert: true }
  );
}

module.exports = { PlatformConfig, getPlatformConfig };
