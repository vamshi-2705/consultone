const express = require("express");
const mongoose = require("mongoose");
const AssistantSession = require("../model/assistantSessionModel");
const MedicalReport = require("../model/medicalReportModel");
const { requireAnyRole } = require("../middlewares/anyAuth");
const { logAudit } = require("../services/auditService");
const {
  handlePatientChat,
  handleSymptomCollection,
  explainMedicalReport,
  handleDoctorClinicalAssist,
} = require("../services/assistantService");

const router = express.Router();

const VALID_LANGS = ["te", "hi", "en"];

// ─── Patient / General Voice Chat & Symptom Intake ────────────────────────────

router.post("/chat", requireAnyRole, async (req, res) => {
  try {
    const {
      sessionId = null,
      mode = "voice_chat",
      language = "en",
      message,
    } = req.body;

    if (!message || !String(message).trim()) {
      return res.status(400).json({ error: "message is required" });
    }

    const validLang = VALID_LANGS.includes(language) ? language : "en";
    const validMode = ["voice_chat", "symptom_intake"].includes(mode)
      ? mode
      : "voice_chat";
    const userMessage = String(message).trim();

    let session = null;
    if (sessionId && mongoose.Types.ObjectId.isValid(sessionId)) {
      session = await AssistantSession.findById(sessionId);
      if (!session) {
        return res.status(404).json({ error: "Assistant session not found" });
      }
      if (String(session.user_id) !== String(req.auth.id)) {
        return res.status(403).json({ error: "Access denied" });
      }
      session.language = validLang;
    } else {
      session = new AssistantSession({
        user_id: req.auth.id,
        user_role: req.auth.role,
        patient_id: req.auth.role === "patient" ? req.auth.id : null,
        mode: validMode,
        language: validLang,
        title:
          validMode === "symptom_intake"
            ? "Symptom Collection"
            : "Healthcare Voice Assistant",
      });
    }

    let result;
    if (session.mode === "symptom_intake") {
      result = await handleSymptomCollection({
        session,
        userMessage,
        language: validLang,
      });
      session.collected_symptoms = result.collected_symptoms;
    } else {
      result = await handlePatientChat({
        session,
        userMessage,
        language: validLang,
      });
    }

    session.messages.push({ role: "user", content: userMessage });
    session.messages.push({ role: "assistant", content: result.reply });
    await session.save();

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action:
        session.mode === "symptom_intake"
          ? "ASSISTANT_SYMPTOM_INTAKE"
          : "ASSISTANT_CHAT",
      resourceType: "AssistantSession",
      resourceId: session._id,
      patientId: session.patient_id,
      metadata: { language: validLang },
    });

    return res.json({
      sessionId: session._id,
      mode: session.mode,
      language: session.language,
      reply: result.reply,
      collected_symptoms: session.collected_symptoms,
      messages: session.messages,
    });
  } catch (err) {
    console.error("Assistant chat error:", err);
    return res
      .status(500)
      .json({ error: err.message || "Assistant request failed" });
  }
});

// ─── Session History ──────────────────────────────────────────────────────────

router.get("/sessions", requireAnyRole, async (req, res) => {
  try {
    const sessions = await AssistantSession.find({ user_id: req.auth.id })
      .select("mode language title collected_symptoms updatedAt createdAt")
      .sort({ updatedAt: -1 })
      .limit(20)
      .lean();
    return res.json({ sessions });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load assistant sessions" });
  }
});

router.get("/sessions/:id", requireAnyRole, async (req, res) => {
  try {
    const session = await AssistantSession.findById(req.params.id).lean();
    if (!session) {
      return res.status(404).json({ error: "Assistant session not found" });
    }
    if (String(session.user_id) !== String(req.auth.id)) {
      return res.status(403).json({ error: "Access denied" });
    }
    return res.json({ session });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load session" });
  }
});

// ─── Patient-Friendly Medical Report Explanation (TE / HI / EN) ───────────────

router.post("/explain-report", requireAnyRole, async (req, res) => {
  try {
    const {
      reportId = null,
      rawReportText = "",
      question = "",
      language = "en",
    } = req.body;
    const validLang = VALID_LANGS.includes(language) ? language : "en";

    let report = null;
    if (reportId) {
      if (!mongoose.Types.ObjectId.isValid(reportId)) {
        return res.status(400).json({ error: "Invalid reportId" });
      }
      report = await MedicalReport.findById(reportId).lean();
      if (!report) {
        return res.status(404).json({ error: "Medical report not found" });
      }
      if (
        !["nurse", "doctor", "admin"].includes(req.auth.role) &&
        String(report.patient_id) !== String(req.auth.id)
      ) {
        return res.status(403).json({ error: "Access denied" });
      }
    } else if (!String(rawReportText).trim()) {
      return res
        .status(400)
        .json({ error: "Provide reportId or rawReportText to explain" });
    }

    const explanation = await explainMedicalReport({
      report,
      rawReportText: String(rawReportText || "").trim(),
      question: String(question || "").trim(),
      language: validLang,
    });

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "ASSISTANT_REPORT_EXPLAINED",
      resourceType: report ? "MedicalReport" : "ReportText",
      resourceId: report?._id,
      patientId: report?.patient_id || (req.auth.role === "patient" ? req.auth.id : null),
      metadata: { language: validLang },
    });

    return res.json({
      language: validLang,
      reportTitle: report?.title || "Custom Report",
      explanation,
    });
  } catch (err) {
    console.error("Explain report error:", err);
    return res
      .status(500)
      .json({ error: err.message || "Failed to explain report" });
  }
});

// ─── Doctor / Nurse Clinical Decision Support Assistant ───────────────────────

router.post("/doctor-assist", requireAnyRole, async (req, res) => {
  try {
    if (!["doctor", "nurse", "admin"].includes(req.auth.role)) {
      return res
        .status(403)
        .json({ error: "Doctor or Nurse clinical access required" });
    }

    const {
      patientId = null,
      prompt,
      sessionId = null,
      language = "en",
    } = req.body;
    if (!prompt || !String(prompt).trim()) {
      return res.status(400).json({ error: "prompt is required" });
    }

    const validLang = VALID_LANGS.includes(language) ? language : "en";
    const cleanPrompt = String(prompt).trim();

    let session = null;
    if (sessionId && mongoose.Types.ObjectId.isValid(sessionId)) {
      session = await AssistantSession.findById(sessionId);
      if (session && String(session.user_id) !== String(req.auth.id)) {
        return res.status(403).json({ error: "Access denied" });
      }
    }
    if (!session) {
      session = new AssistantSession({
        user_id: req.auth.id,
        user_role: req.auth.role,
        patient_id: patientId || null,
        mode: "doctor_assist",
        language: validLang,
        title: "Clinical Copilot",
      });
    }

    const assist = await handleDoctorClinicalAssist({
      patientId: patientId || session.patient_id,
      prompt: cleanPrompt,
      session,
      language: validLang,
    });

    session.messages.push({ role: "user", content: cleanPrompt });
    session.messages.push({ role: "assistant", content: assist.response_text });
    await session.save();

    await logAudit({
      actorId: req.auth.id,
      actorRole: req.auth.role,
      action: "ASSISTANT_DOCTOR_QUERY",
      resourceType: "AssistantSession",
      resourceId: session._id,
      patientId: patientId || session.patient_id,
      metadata: { language: validLang },
    });

    return res.json({
      sessionId: session._id,
      language: validLang,
      assist,
    });
  } catch (err) {
    console.error("Doctor assist error:", err);
    return res
      .status(500)
      .json({ error: err.message || "Doctor clinical assist failed" });
  }
});

module.exports = router;
