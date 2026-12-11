/**
 * Safe one-time Hospital Administrator bootstrap script.
 * Usage: node scripts/create_admin.js <email> <password> [name]
 */
require("dotenv").config();
const bcrypt = require("bcryptjs");
const mongoose = require("mongoose");
const Admin = require("../model/adminModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");

async function main() {
  const email = (process.argv[2] || process.env.ADMIN_SEED_EMAIL || "").trim().toLowerCase();
  const password = process.argv[3] || process.env.ADMIN_SEED_PASSWORD || "";
  const name = process.argv[4] || process.env.ADMIN_SEED_NAME || "Hospital Administrator";

  if (!email || !password || password.length < 8) {
    console.error("Usage: node scripts/create_admin.js <email> <password(min 8 chars)> [name]");
    process.exit(1);
  }

  await mongoose.connect(process.env.MONGODB_URI);
  const hospital = await ensureDefaultHospital();
  const existing = await Admin.findOne({ email });
  const hash = await bcrypt.hash(password, 10);

  if (existing) {
    existing.password = hash;
    existing.name = name;
    existing.isActive = true;
    await existing.save();
    console.log(`Updated Hospital Admin account: ${email}`);
  } else {
    await Admin.create({
      hospital_id: hospital._id,
      name,
      email,
      password: hash,
    });
    console.log(`Created Hospital Admin account: ${email} under ${hospital.name}`);
  }
  await mongoose.disconnect();
}

main().catch((err) => {
  console.error("Admin bootstrap error:", err.message);
  process.exit(1);
});
