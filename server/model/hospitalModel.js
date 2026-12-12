const mongoose = require("mongoose");

const departmentSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true },
    code: { type: String, required: true, trim: true, uppercase: true },
    nurseCapacity: { type: Number, default: 6, min: 1, max: 50 },
    autoAssignEnabled: { type: Boolean, default: true },
    active: { type: Boolean, default: true },
  },
  { _id: false }
);

const hospitalSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true },
    city: { type: String, required: true, trim: true },
    code: { type: String, required: true, unique: true, trim: true },
    isActive: { type: Boolean, default: true },
    departments: {
      type: [departmentSchema],
      default: () => [
        { name: "Emergency", code: "ER", nurseCapacity: 6, autoAssignEnabled: true, active: true },
        { name: "General Care", code: "GEN", nurseCapacity: 6, autoAssignEnabled: true, active: true },
        { name: "Cardiology", code: "CARD", nurseCapacity: 5, autoAssignEnabled: true, active: true },
        { name: "Post-Discharge", code: "PDIS", nurseCapacity: 8, autoAssignEnabled: true, active: true },
      ],
    },
    settings: {
      defaultNurseCapacity: { type: Number, default: 6, min: 1, max: 50 },
      autoAssignEnabled: { type: Boolean, default: true },
      autoAssignOnErCheckin: { type: Boolean, default: true },
      autoAssignOnDischarge: { type: Boolean, default: true },
      allowOperationalAdminAssign: { type: Boolean, default: true },
    },
  },
  { timestamps: true }
);

const Hospital = mongoose.model("Hospital", hospitalSchema);

/**
 * Ensures at least one default hospital exists for ER triage and nurse staff scoping.
 */
async function ensureDefaultHospital() {
  let existing = await Hospital.findOne({ code: "DEFAULT-ER" });
  if (existing) {
    if (!existing.departments || existing.departments.length === 0) {
      existing.departments = [
        { name: "Emergency", code: "ER", nurseCapacity: 6, autoAssignEnabled: true, active: true },
        { name: "General Care", code: "GEN", nurseCapacity: 6, autoAssignEnabled: true, active: true },
        { name: "Cardiology", code: "CARD", nurseCapacity: 5, autoAssignEnabled: true, active: true },
        { name: "Post-Discharge", code: "PDIS", nurseCapacity: 8, autoAssignEnabled: true, active: true },
      ];
      await existing.save();
    }
    return existing;
  }

  return Hospital.create({
    name: "ConsultOne General Hospital",
    city: "Hyderabad",
    code: "DEFAULT-ER",
    isActive: true,
  });
}

module.exports = { Hospital, ensureDefaultHospital };
