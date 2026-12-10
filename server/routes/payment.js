const express = require("express");
const router = express.Router();
const crypto = require("crypto");

const Patient = require("../model/patientModel.js");
const { razorpay } = require("../configuration/razorpay.js");
const { checkValidPatient } = require("../services/patientAuth.js");

////////////////////////////////////////////////////////////
// route for order create
////////////////////////////////////////////////////////////

router.route("/").post(checkValidPatient, async (req, res) => {
  try {
    if (!razorpay) {
      return res.status(503).json({ error: "Razorpay is not configured on the server" });
    }

    const fees = Number(req.body.fees);
    if (!Number.isFinite(fees) || fees <= 0) {
      return res.status(400).json({ error: "Valid positive fee amount is required" });
    }

    const order = await razorpay.orders.create({
      amount: Math.round(fees * 100),
      currency: "INR",
      receipt: "receipt_" + Date.now(),
    });

    return res.status(200).json({
      success: true,
      order,
      key_id: process.env.RAZORPAY_KEY_ID,
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

////////////////////////////////////////////////////////////
// route for payment verification
// -> if amount/wallet credit requested -> add money to authenticated patient's balance
////////////////////////////////////////////////////////////

router.route("/verify").post(checkValidPatient, async (req, res) => {
  try {
    if (!process.env.RAZORPAY_KEY_SECRET) {
      return res.status(503).json({ success: false, message: "Razorpay is not configured on the server" });
    }

    const { rzO_ID, rzP_ID, rzSign, patientId, amount } = req.body;
    if (!rzO_ID || !rzP_ID || !rzSign) {
      return res.status(400).json({ success: false, message: "Missing payment verification fields" });
    }

    const body = rzO_ID + "|" + rzP_ID;
    const expectedSignature = crypto
      .createHmac("sha256", process.env.RAZORPAY_KEY_SECRET)
      .update(body)
      .digest("hex");

    if (expectedSignature !== rzSign) {
      return res.status(400).json({
        success: false,
        message: "Payment verification failed",
      });
    }

    if (patientId) {
      const targetId = req.patient.id;
      const creditAmount = Number(amount);
      if (!Number.isFinite(creditAmount) || creditAmount <= 0) {
        return res.status(400).json({ success: false, message: "Invalid wallet credit amount" });
      }

      const patient = await Patient.findById(targetId);
      if (!patient) {
        return res.status(404).json({ success: false, message: "Patient not found" });
      }

      patient.balance += creditAmount;
      await patient.save();

      return res.json({
        success: true,
        message: "Payment verified & wallet credited",
        balance: patient.balance,
      });
    }

    return res.json({
      success: true,
      message: "Payment verified",
    });
  } catch (error) {
    console.error("Payment verify error:", error);
    return res.status(500).json({ success: false, message: "Payment verification error" });
  }
});

////////////////////////////////////////////////////////////
// route for pay using wallet
////////////////////////////////////////////////////////////

router.route("/pay-with-wallet").post(checkValidPatient, async (req, res) => {
  try {
    const fee = Number(req.body.fee);
    if (!Number.isFinite(fee) || fee <= 0) {
      return res.status(400).json({ success: false, message: "Invalid fee amount" });
    }

    const patient = await Patient.findById(req.patient.id);
    if (!patient) {
      return res.status(404).json({ success: false, message: "Patient not found" });
    }

    if (patient.balance < fee) {
      return res.json({
        success: false,
        message: "Insufficient wallet balance",
      });
    }

    patient.balance -= fee;
    await patient.save();

    return res.json({
      success: true,
      message: "Payment done using wallet",
      balance: patient.balance,
    });
  } catch (error) {
    console.error("Wallet payment error:", error);
    return res.status(500).json({ success: false, message: "Wallet payment failed" });
  }
});

module.exports = router;
