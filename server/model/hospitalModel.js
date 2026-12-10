const mongoose = require("mongoose");

const hospitalSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true },
    city: { type: String, required: true, trim: true },
    code: { type: String, required: true, unique: true, trim: true },
    isActive: { type: Boolean, default: true },
  },
  { timestamps: true }
);

const Hospital = mongoose.model("Hospital", hospitalSchema);

/**
 * Ensures at least one default hospital exists for ER triage and nurse staff scoping.
 */
async function ensureDefaultHospital() {
  const existing = await Hospital.findOne({ code: "DEFAULT-ER" });
  if (existing) return existing;

  return Hospital.create({
    name: "ConsultOne General Hospital",
    city: "Hyderabad",
    code: "DEFAULT-ER",
    isActive: true,
  });
}

module.exports = { Hospital, ensureDefaultHospital };
