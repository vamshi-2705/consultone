const admin = require("firebase-admin");
const fs = require("fs");
const path = require("path");

try {
  let serviceAccount = null;

  if (process.env.FIREBASE_SERVICE_ACCOUNT && process.env.FIREBASE_SERVICE_ACCOUNT.trim()) {
    serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
  } else {
    const localKeyPath = path.resolve(__dirname, "../serviceAccountKey.json");
    if (fs.existsSync(localKeyPath)) {
      serviceAccount = require(localKeyPath);
    }
  }

  if (serviceAccount) {
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
    });
    console.log("Firebase Admin initialized successfully");
  } else {
    console.warn("Firebase Admin not configured (set FIREBASE_SERVICE_ACCOUNT or place server/serviceAccountKey.json). Push notifications disabled.");
  }
} catch (error) {
  console.error("Firebase Admin initialization error:", error.message);
}

module.exports = admin;
