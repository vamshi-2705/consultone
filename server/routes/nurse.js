const express = require("express");
const bcrypt = require("bcryptjs");
const { NurseModel } = require("../model/nurseModel");
const { Hospital, ensureDefaultHospital } = require("../model/hospitalModel");
const { createNurseToken } = require("../services/nurseAuth");
const { checkValidNurse } = require("../middlewares/nurse");
const { logAudit } = require("../services/auditService");
const { updateNurseOperationalState } = require("../services/careAssignmentService");

const router = express.Router();

// Nurse signup (under default hospital or specified hospitalId)
router.post("/signup", async (req, res) => {
  try {
    const { name, email, password, phone, hospitalId } = req.body || {};
    if (!name || !email || !password) {
      return res.status(400).json({ error: "Name, email, and password are required" });
    }
    if (String(password).length < 6) {
      return res.status(400).json({ error: "Password must be at least 6 characters" });
    }

    const normalizedEmail = String(email).toLowerCase().trim();
    const existing = await NurseModel.findOne({ email: normalizedEmail });
    if (existing) {
      return res.status(400).json({ error: "Nurse account already exists for this email" });
    }

    let hospital = null;
    if (hospitalId) {
      hospital = await Hospital.findById(hospitalId);
    }
    if (!hospital) {
      hospital = await ensureDefaultHospital();
    }

    const hashedPassword = await bcrypt.hash(password, 10);
    const nurse = await NurseModel.create({
      hospital_id: hospital._id,
      name: String(name).trim(),
      email: normalizedEmail,
      password: hashedPassword,
      phone: phone ? String(phone).trim() : "",
    });

    const token = createNurseToken(nurse);
    await logAudit({
      actorId: nurse._id,
      actorRole: "nurse",
      action: "NURSE_SIGNUP",
      resourceType: "Nurse",
      resourceId: nurse._id,
      metadata: { hospitalId: String(hospital._id) },
    });

    return res.status(201).json({
      token,
      role: "nurse",
      nurse: {
        id: nurse._id,
        name: nurse.name,
        email: nurse.email,
        hospitalId: hospital._id,
        hospitalName: hospital.name,
      },
    });
  } catch (error) {
    console.error("Nurse signup error:", error);
    return res.status(500).json({ error: "Nurse signup failed" });
  }
});

// Nurse login
router.post("/login", async (req, res) => {
  try {
    const { email, password } = req.body;
    if (!email || !password) {
      return res.status(400).json({ error: "Email and password are required" });
    }

    const nurse = await NurseModel.findOne({
      email: String(email).toLowerCase().trim(),
    }).populate("hospital_id", "name city code");

    if (!nurse) {
      return res.status(401).json({ error: "Invalid email or password" });
    }
    if (!nurse.isActive) {
      return res.status(403).json({ error: "Nurse account is inactive" });
    }

    const match = await bcrypt.compare(password, nurse.password);
    if (!match) {
      return res.status(401).json({ error: "Invalid email or password" });
    }

    const token = createNurseToken({
      _id: nurse._id,
      email: nurse.email,
      name: nurse.name,
      hospital_id: nurse.hospital_id?._id || nurse.hospital_id,
      is_demo: Boolean(nurse.is_demo),
    });

    await logAudit({
      actorId: nurse._id,
      actorRole: "nurse",
      action: "NURSE_LOGIN",
      resourceType: "Nurse",
      resourceId: nurse._id,
    });

    return res.status(200).json({
      token,
      role: "nurse",
      isDemo: Boolean(nurse.is_demo),
      nurse: {
        id: nurse._id,
        name: nurse.name,
        email: nurse.email,
        hospitalId: nurse.hospital_id?._id || nurse.hospital_id,
        hospitalName: nurse.hospital_id?.name || "ConsultOne General Hospital",
      },
    });
  } catch (error) {
    console.error("Nurse login error:", error);
    return res.status(500).json({ error: "Nurse login failed" });
  }
});

// Nurse profile
router.get("/profile", checkValidNurse, async (req, res) => {
  try {
    const nurse = await NurseModel.findById(req.nurse.id)
      .select("-password -fcmToken")
      .populate("hospital_id", "name city code");

    if (!nurse) {
      return res.status(404).json({ error: "Nurse not found" });
    }

    return res.json({ nurse });
  } catch (error) {
    console.error("Nurse profile error:", error);
    return res.status(500).json({ error: "Failed to fetch nurse profile" });
  }
});

// Save FCM token for nurse push alerts
router.post("/fcm", checkValidNurse, async (req, res) => {
  try {
    const { fcmToken } = req.body;
    if (!fcmToken) {
      return res.status(400).json({ error: "fcmToken is required" });
    }
    await NurseModel.findByIdAndUpdate(req.nurse.id, { fcmToken });
    return res.json({ success: true, msg: "Nurse FCM token saved successfully" });
  } catch (error) {
    console.error("Nurse FCM error:", error);
    return res.status(500).json({ error: "Failed to save FCM token" });
  }
});

// List nurses in the same hospital
router.get("/team", checkValidNurse, async (req, res) => {
  try {
    const nurses = await NurseModel.find({
      hospital_id: req.nurse.hospitalId,
      isActive: true,
    })
      .select("name email phone department availability_status shift_schedule max_patient_capacity createdAt")
      .sort({ createdAt: 1 });
    return res.json({ nurses });
  } catch (error) {
    console.error("Nurse team error:", error);
    return res.status(500).json({ error: "Failed to load nurse team" });
  }
});

// Update nurse's own shift schedule / availability (flags active patients for coverage if unavailable)
router.put("/availability", checkValidNurse, async (req, res) => {
  try {
    const { availabilityStatus, shiftSchedule, reason = "" } = req.body || {};
    const validStatuses = [
      "available",
      "busy",
      "at_capacity",
      "off_duty",
      "on_leave",
      "temporarily_unavailable",
    ];
    if (availabilityStatus && !validStatuses.includes(availabilityStatus)) {
      return res.status(400).json({ error: "Invalid availability status" });
    }
    const result = await updateNurseOperationalState({
      nurseId: req.nurse.id,
      availabilityStatus: availabilityStatus || null,
      shiftSchedule: shiftSchedule || null,
      actorId: req.nurse.id,
      actorRole: "nurse",
      reason,
    });
    return res.json(result);
  } catch (err) {
    return res.status(err.status || 500).json({ error: err.message || "Failed to update availability" });
  }
});

module.exports = router;
