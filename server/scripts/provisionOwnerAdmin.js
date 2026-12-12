require("dotenv").config();
const mongoose = require("mongoose");
const { ensureOwnerSuperAdminFromEnv } = require("../services/ownerService");

(async () => {
  const uri = process.env.MONGODB_URI;
  if (!uri) {
    console.error("MONGODB_URI missing in server/.env");
    process.exit(1);
  }
  const rotatePassword = process.argv.includes("--rotate-password");
  await mongoose.connect(uri);
  try {
    const result = await ensureOwnerSuperAdminFromEnv({ rotatePassword });
    console.log("Owner provisioning result:", result);
  } finally {
    await mongoose.disconnect();
  }
})().catch((err) => {
  console.error("Owner provisioning error:", err.message);
  process.exit(1);
});
