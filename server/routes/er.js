const express = require("express");
const QRCode = require("qrcode");
const { Hospital, ensureDefaultHospital } = require("../model/hospitalModel");
const ErSession = require("../model/erSessionModel");
const ErTriage = require("../model/erTriageModel");
const ErMessage = require("../model/erMessageModel");
const ErConditionCheck = require("../model/erConditionCheckModel");
const ErAlert = require("../model/erAlertModel");
const { DoctorModel } = require("../model/doctorModel");
const Consultation = require("../model/consultationModel");
const { validPatientToken } = require("../services/patientAuth");
const { validateNurseToken } = require("../services/nurseAuth");
const { validateToken: validateDoctorToken } = require("../services/doctorAuth");
const { logAudit } = require("../services/auditService");
const { generateText, isAiConfigured } = require("../services/aiService");
const admin = require("../configuration/firebase");
const { generateGreeting, handleGreeterMessage } = require("../services/er/greeterAgent");
const { sendWatcherCheckin, handleWatcherResponse } = require("../services/er/watcherAgent");
const { handleComforterMessage } = require("../services/er/comforterAgent");
const { updateQueue, getDashboardData } = require("../services/er/commanderAgent");
const { recordCareEvent } = require("../services/careLoopService");
const { autoAssignPrimaryNurse } = require("../services/careAssignmentService");
const { demoFilter } = require("../services/demoIsolation");
const CareTask = require("../model/careTaskModel");

const router = express.Router();

function generateCheckInCode() {
  const num = Math.floor(1000 + Math.random() * 9000);
  const alpha = String.fromCharCode(65 + Math.floor(Math.random() * 26));
  return `ER-${alpha}${num}`;
}

async function resolveHospitalId(requestedId) {
  if (requestedId) {
    const found = await Hospital.findById(requestedId).catch(() => null);
    if (found) return found;
  }
  return ensureDefaultHospital();
}

/**
 * Allows either a logged-in Nurse or a verified Doctor to access ER clinician routes.
 */
async function checkValidClinician(req, res, next) {
  const token = req.headers.authorization?.split(" ")[1];
  if (!token) {
    return res.status(401).json({ error: "Clinician authentication token required" });
  }

  try {
    const nursePayload = validateNurseToken(token);
    if (nursePayload && nursePayload.id && nursePayload.role === "nurse") {
      req.clinician = {
        id: String(nursePayload.id),
        name: nursePayload.name || "Nurse",
        role: "nurse",
        hospitalId: nursePayload.hospitalId,
        isDemo: Boolean(nursePayload.isDemo),
      };
      return next();
    }
  } catch (_) {
    // Try doctor token next
  }

  try {
    const docPayload = validateDoctorToken(token);
    if (docPayload && docPayload.id) {
      const doctor = await DoctorModel.findById(docPayload.id).select("name is_demo");
      if (doctor) {
        const hospital = await ensureDefaultHospital();
        req.clinician = {
          id: String(doctor._id),
          name: doctor.name,
          role: "doctor",
          hospitalId: hospital._id,
          isDemo: Boolean(docPayload.isDemo || doctor.is_demo),
        };
        return next();
      }
    }
  } catch (_) {
    // Invalid token
  }

  return res.status(401).json({ error: "Invalid or expired clinician token" });
}

// ─── Public Hospital & QR Endpoints ───────────────────────────────────────────

router.get("/hospitals", async (req, res) => {
  try {
    await ensureDefaultHospital();
    const hospitals = await Hospital.find({ isActive: true }).lean();
    return res.json({ hospitals });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load hospitals" });
  }
});

router.get(["/qr", "/qr/:hospitalId"], async (req, res) => {
  try {
    const hospital = await resolveHospitalId(req.params.hospitalId);
    const protocol = req.headers["x-forwarded-proto"] || req.protocol;
    const host = req.get("host");
    const portalUrl = `${protocol}://${host}/er/portal?hospital=${hospital._id}`;

    const qrDataUrl = await QRCode.toDataURL(portalUrl, {
      width: 400,
      margin: 2,
      color: { dark: "#1D1F8C", light: "#FFFFFF" },
    });

    return res.json({
      qrDataUrl,
      portalUrl,
      hospitalId: hospital._id,
      hospitalName: hospital.name,
    });
  } catch (err) {
    console.error("QR generation error:", err);
    return res.status(500).json({ error: "Failed to generate QR code" });
  }
});

// Zero-install browser QR portal for walk-in ER patients/families
router.get("/portal", async (req, res) => {
  const hospital = await resolveHospitalId(req.query.hospital);
  const hospitalId = String(hospital._id);
  const hospitalName = String(hospital.name || "ConsultOne ER").replace(/</g, "&lt;");

  res.type("html").send(`<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>ConsultOne ER Check-In — ${hospitalName}</title>
  <style>
    body { margin: 0; font-family: system-ui, -apple-system, sans-serif; background: #0F0024; color: #fff; }
    .wrap { max-width: 520px; margin: 0 auto; min-height: 100vh; display: flex; flex-direction: column; padding: 16px; box-sizing: border-box; }
    .card { background: #1A0F32; border: 1px solid rgba(255,255,255,.12); border-radius: 16px; padding: 18px; margin-bottom: 12px; }
    h1 { margin: 0 0 6px; font-size: 20px; }
    .sub { color: #b8b5d1; font-size: 13px; margin: 0 0 14px; }
    .langs { display: flex; gap: 8px; margin-bottom: 14px; }
    .lang { flex: 1; padding: 10px; border-radius: 10px; border: 1px solid rgba(255,255,255,.2); background: #0C0B16; color: #fff; cursor: pointer; font-weight: 600; }
    .lang.active { background: #1D1F8C; border-color: #3D40CC; }
    input, button { width: 100%; box-sizing: border-box; padding: 12px; border-radius: 10px; border: 1px solid rgba(255,255,255,.18); font-size: 15px; }
    input { background: #0C0B16; color: #fff; margin-bottom: 10px; }
    .btn { background: #1D1F8C; color: #fff; font-weight: 700; border: none; cursor: pointer; }
    .chat { flex: 1; display: flex; flex-direction: column; gap: 8px; overflow-y: auto; max-height: 55vh; margin-bottom: 10px; }
    .msg { padding: 10px 14px; border-radius: 12px; max-width: 85%; line-height: 1.4; font-size: 14px; white-space: pre-wrap; }
    .msg.user { align-self: flex-end; background: #1D1F8C; }
    .msg.assistant { align-self: flex-start; background: #261947; }
    .row { display: flex; gap: 8px; }
    .quick { display: flex; gap: 6px; margin-bottom: 8px; }
    .quick button { padding: 8px; font-size: 13px; background: #261947; color: #fff; border: 1px solid rgba(255,255,255,.2); cursor: pointer; }
    .badge { display: inline-block; padding: 4px 10px; border-radius: 999px; font-size: 12px; font-weight: 700; background: #3D40CC; }
  </style>
</head>
<body>
  <div class="wrap">
    <div id="setup" class="card">
      <h1>${hospitalName}</h1>
      <p class="sub">ER Waiting Room Monitoring (No app download needed)</p>
      <div class="langs">
        <button class="lang active" onclick="setLang('te', this)">తెలుగు</button>
        <button class="lang" onclick="setLang('hi', this)">हिंदी</button>
        <button class="lang" onclick="setLang('en', this)">English</button>
      </div>
      <input id="pname" placeholder="Patient Name (optional)" />
      <button class="btn" onclick="startSession()">Start ER Check-In</button>
    </div>
    <div id="chatBox" class="card" style="display:none; flex:1; flex-direction:column;">
      <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:10px;">
        <strong id="codeLabel">ER Session</strong>
        <span id="sevBadge" class="badge">PENDING</span>
      </div>
      <div id="chat" class="chat"></div>
      <div id="quick" class="quick" style="display:none;">
        <button onclick="sendQuick('Better')">Better</button>
        <button onclick="sendQuick('Same')">Same</button>
        <button style="background:#8B1E3F;" onclick="sendQuick('Worse')">Worse</button>
      </div>
      <div class="row">
        <input id="msgInput" placeholder="Type your reply..." style="margin:0; flex:1;" onkeydown="if(event.key==='Enter') sendMsg()" />
        <button class="btn" style="width:90px;" onclick="sendMsg()">Send</button>
      </div>
    </div>
  </div>
  <script>
    let lang = 'te', sessionId = null;
    function setLang(l, el) {
      lang = l;
      document.querySelectorAll('.lang').forEach(b => b.classList.remove('active'));
      el.classList.add('active');
    }
    async function startSession() {
      const pname = document.getElementById('pname').value.trim();
      const res = await fetch('/er/session', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ hospitalId: '${hospitalId}', language: lang, patient_name: pname || 'Guest Patient' })
      });
      const data = await res.json();
      if (!data.session) return alert(data.error || 'Could not start session');
      sessionId = data.session._id;
      document.getElementById('setup').style.display = 'none';
      document.getElementById('chatBox').style.display = 'flex';
      document.getElementById('codeLabel').textContent = 'Code: ' + data.session.checkInCode;
      append('assistant', data.greeting);
      setInterval(pollSession, 6000);
    }
    function append(role, text) {
      const d = document.createElement('div');
      d.className = 'msg ' + role;
      d.textContent = text;
      const c = document.getElementById('chat');
      c.appendChild(d);
      c.scrollTop = c.scrollHeight;
    }
    async function sendMsg(overrideText, isWatcher) {
      const inp = document.getElementById('msgInput');
      const text = overrideText || inp.value.trim();
      if (!text || !sessionId) return;
      if (!overrideText) inp.value = '';
      append('user', text);
      const res = await fetch('/er/message', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ sessionId, message: text, isWatcherResponse: !!isWatcher })
      });
      const data = await res.json();
      if (data.reply) append('assistant', data.reply);
      pollSession();
    }
    function sendQuick(val) { sendMsg(val, true); }
    async function pollSession() {
      if (!sessionId) return;
      const res = await fetch('/er/session/' + sessionId);
      const data = await res.json();
      if (data.session) {
        const q = data.session.queue_position ? ' | Queue #' + data.session.queue_position : '';
        document.getElementById('sevBadge').textContent = String(data.session.severity || 'pending').toUpperCase() + q;
        document.getElementById('quick').style.display = data.session.triage_complete ? 'flex' : 'none';
      }
    }
  </script>
</body>
</html>`);
});

// ─── Patient / Family ER Session Endpoints ────────────────────────────────────

router.post("/session", async (req, res) => {
  try {
    const { hospitalId, language = "te", patient_name } = req.body;
    const hospital = await resolveHospitalId(hospitalId);
    const validLang = ["te", "hi", "en"].includes(language) ? language : "te";

    // Optional patient JWT linkage if called from logged-in Flutter patient
    let patientId = null;
    let patientIsDemo = false;
    const token = req.headers.authorization?.split(" ")[1];
    if (token) {
      try {
        const decoded = validPatientToken(token);
        if (decoded?.id) {
          patientId = decoded.id;
          patientIsDemo = Boolean(decoded.isDemo);
        }
      } catch (_) {
        // Walk-in anonymous session allowed
      }
    }

    let checkInCode = generateCheckInCode();
    while (await ErSession.exists({ checkInCode })) {
      checkInCode = generateCheckInCode();
    }

    const isDemoSession = Boolean(req.body.isDemo || patientIsDemo);
    const session = await ErSession.create({
      hospital_id: hospital._id,
      patient_id: patientId,
      patient_name: patient_name ? String(patient_name).trim() : "Guest Patient",
      department: req.body.department ? String(req.body.department).trim() : "Emergency",
      checkInCode,
      language: validLang,
      status: "waiting",
      is_demo: isDemoSession,
    });

    const greeting = await generateGreeting(session._id, validLang);

    // Emit normalized check-in event into CareLoop Engine (auto-creates Nurse Assessment Task)
    const careLoopResult = await recordCareEvent({
      hospitalId: hospital._id,
      patientId,
      sessionId: session._id,
      eventType: "er_checkin_created",
      sourceModule: "greeter",
      actorId: patientId ? String(patientId) : String(session._id),
      actorRole: patientId ? "patient" : "anonymous",
      title: `ER QR Check-In (${checkInCode})`,
      description: `${session.patient_name} checked in via QR portal at ${hospital.name}.`,
      severity: "info",
      payload: { checkInCode, language: validLang, department: session.department },
      idempotencyKey: `er-checkin:${session._id}`,
      isDemo: isDemoSession,
    });

    let nurseAssignment = null;
    if (patientId) {
      nurseAssignment = await autoAssignPrimaryNurse({
        patientId,
        hospitalId: hospital._id,
        department: session.department || "Emergency",
        triggerSource: "er_checkin",
        isDemo: isDemoSession,
      }).catch((e) => {
        console.warn("ER auto-assign warning:", e.message);
        return null;
      });
    }

    return res.status(201).json({
      session,
      greeting,
      hospitalName: hospital.name,
      careLoopEventId: careLoopResult.event?._id || null,
      nurseAssignment,
    });
  } catch (err) {
    console.error("ER session creation error:", err);
    return res.status(500).json({ error: "Failed to create ER session" });
  }
});

router.get("/session/by-code/:code", async (req, res) => {
  try {
    const code = String(req.params.code || "").trim().toUpperCase();
    const session = await ErSession.findOne({ checkInCode: code }).lean();
    if (!session) {
      return res.status(404).json({ error: "ER session not found for this code" });
    }
    const messages = await ErMessage.find({ session_id: session._id })
      .sort({ createdAt: 1 })
      .lean();
    return res.json({ session, messages });
  } catch (err) {
    return res.status(500).json({ error: "Failed to look up ER session" });
  }
});

router.get("/session/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const session = await ErSession.findById(id)
      .populate("hospital_id", "name city")
      .lean();
    if (!session) {
      return res.status(404).json({ error: "ER session not found" });
    }

    const [triage, messages, conditionChecks, alerts] = await Promise.all([
      ErTriage.findOne({ session_id: id }).lean(),
      ErMessage.find({ session_id: id }).sort({ createdAt: 1 }).lean(),
      ErConditionCheck.find({ session_id: id }).sort({ createdAt: -1 }).lean(),
      ErAlert.find({ session_id: id }).sort({ createdAt: -1 }).lean(),
    ]);

    return res.json({ session, triage, messages, conditionChecks, alerts });
  } catch (err) {
    return res.status(500).json({ error: "Failed to fetch ER session" });
  }
});

router.get("/session/:id/chat", async (req, res) => {
  try {
    const messages = await ErMessage.find({ session_id: req.params.id })
      .sort({ createdAt: 1 })
      .lean();
    return res.json({ messages });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load ER chat" });
  }
});

const updateSessionHandler = async (req, res) => {
  try {
    const { language, patient_name } = req.body;
    const update = {};
    if (["te", "hi", "en"].includes(language)) update.language = language;
    if (patient_name) update.patient_name = String(patient_name).trim();

    const session = await ErSession.findByIdAndUpdate(
      req.params.id,
      { $set: update },
      { returnDocument: "after" }
    );
    if (!session) {
      return res.status(404).json({ error: "ER session not found" });
    }
    return res.json({ session });
  } catch (err) {
    return res.status(500).json({ error: "Failed to update ER session" });
  }
};

router.patch("/session/:id", updateSessionHandler);
router.put("/session/:id", updateSessionHandler);

router.post("/message", async (req, res) => {
  try {
    const { sessionId, message, isWatcherResponse = false } = req.body;
    if (!sessionId || !message) {
      return res.status(400).json({ error: "sessionId and message are required" });
    }

    const session = await ErSession.findById(sessionId);
    if (!session) {
      return res.status(404).json({ error: "ER session not found" });
    }
    if (session.status !== "waiting") {
      return res.status(400).json({ error: "ER session is no longer waiting" });
    }

    let result;
    if (!session.triage_complete) {
      result = await handleGreeterMessage(session._id, message, session.language);
    } else if (isWatcherResponse) {
      result = await handleWatcherResponse(session._id, message, session.language);
    } else {
      result = await handleComforterMessage(session._id, message, session.language);
    }

    const updatedSession = await ErSession.findById(sessionId).lean();
    return res.json({
      reply: result.reply,
      triageComplete: Boolean(result.triageComplete),
      escalated: Boolean(result.escalated),
      session: updatedSession,
    });
  } catch (err) {
    console.error("ER message error:", err);
    return res.status(500).json({ error: "Failed to process ER message" });
  }
});

// ─── Nurse & Clinician ER Dashboard Routes ────────────────────────────────────

router.get("/nurse/dashboard", checkValidClinician, async (req, res) => {
  try {
    const data = await getDashboardData(req.clinician.hospitalId, req.clinician.isDemo);
    return res.json(data);
  } catch (err) {
    console.error("ER dashboard error:", err);
    return res.status(500).json({ error: "Failed to load ER dashboard" });
  }
});

router.get("/nurse/doctors", checkValidClinician, async (req, res) => {
  try {
    const doctors = await DoctorModel.find({
      isVerified: true,
      ...demoFilter(req.clinician.isDemo),
    })
      .select("name speciality phone")
      .sort({ name: 1 })
      .lean();
    return res.json({ doctors });
  } catch (err) {
    return res.status(500).json({ error: "Failed to fetch doctors" });
  }
});

router.get("/nurse/patients/seen", checkValidClinician, async (req, res) => {
  try {
    const todayStart = new Date(new Date().setHours(0, 0, 0, 0));
    const sessions = await ErSession.find({
      hospital_id: req.clinician.hospitalId,
      status: "seen",
      updatedAt: { $gte: todayStart },
      ...demoFilter(req.clinician.isDemo),
    })
      .sort({ updatedAt: -1 })
      .lean();
    return res.json({ patients: sessions });
  } catch (err) {
    return res.status(500).json({ error: "Failed to fetch seen patients" });
  }
});

router.get("/nurse/patients/history", checkValidClinician, async (req, res) => {
  try {
    const days = Math.min(Number(req.query.days) || 7, 30);
    const since = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    const sessions = await ErSession.find({
      hospital_id: req.clinician.hospitalId,
      createdAt: { $gte: since },
      ...demoFilter(req.clinician.isDemo),
    })
      .sort({ createdAt: -1 })
      .limit(100)
      .lean();
    return res.json({ patients: sessions });
  } catch (err) {
    return res.status(500).json({ error: "Failed to fetch ER history" });
  }
});

router.get("/nurse/patient/:id", checkValidClinician, async (req, res) => {
  try {
    const session = await ErSession.findOne({
      _id: req.params.id,
      hospital_id: req.clinician.hospitalId,
      ...demoFilter(req.clinician.isDemo),
    }).lean();
    if (!session) return res.status(404).json({ error: "Patient session not found" });

    const [triage, checks] = await Promise.all([
      ErTriage.findOne({ session_id: session._id }).lean(),
      ErConditionCheck.find({ session_id: session._id }).sort({ createdAt: -1 }).lean(),
    ]);
    return res.json({ patient: session, triage, conditionChecks: checks });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load patient details" });
  }
});

router.get("/nurse/patient/:id/messages", checkValidClinician, async (req, res) => {
  try {
    const session = await ErSession.findOne({
      _id: req.params.id,
      hospital_id: req.clinician.hospitalId,
    }).select("_id");
    if (!session) return res.status(404).json({ error: "Patient session not found" });

    const messages = await ErMessage.find({ session_id: session._id })
      .sort({ createdAt: 1 })
      .lean();
    return res.json({ messages });
  } catch (err) {
    return res.status(500).json({ error: "Failed to load messages" });
  }
});

router.put("/nurse/patient/:id/notes", checkValidClinician, async (req, res) => {
  try {
    const notes = String(req.body.notes ?? "");
    const requiresReview = Boolean(req.body.requiresReview);
    const updated = await ErSession.findOneAndUpdate(
      { _id: req.params.id, hospital_id: req.clinician.hospitalId, ...demoFilter(req.clinician.isDemo) },
      { $set: { nurse_notes: notes } },
      { returnDocument: "after" }
    );
    if (!updated) return res.status(404).json({ error: "Patient session not found" });

    if (notes.trim()) {
      await recordCareEvent({
        hospitalId: updated.hospital_id,
        patientId: updated.patient_id,
        sessionId: updated._id,
        eventType: requiresReview ? "nurse_observation_flagged" : "nurse_observation",
        sourceModule: "nurse_station",
        actorId: req.clinician.id,
        actorRole: req.clinician.role,
        title: requiresReview ? "Flagged Clinical Observation" : "Nurse Observation Recorded",
        description: notes.trim(),
        severity: requiresReview ? "high" : "info",
        payload: { requiresReview },
        isDemo: Boolean(updated.is_demo),
      });
    }

    await logAudit({
      actorId: req.clinician.id,
      actorRole: req.clinician.role,
      action: "ER_NURSE_NOTES_UPDATED",
      resourceType: "ErSession",
      resourceId: updated._id,
      patientId: updated.patient_id,
    });
    return res.json({ patient: updated });
  } catch (err) {
    return res.status(500).json({ error: "Failed to save nurse notes" });
  }
});

// Explicit clinician confirmation or override of AI-suggested triage severity
router.put("/nurse/patient/:id/severity", checkValidClinician, async (req, res) => {
  try {
    const severity = String(req.body.severity || "").toLowerCase().trim();
    if (!["low", "medium", "high", "critical"].includes(severity)) {
      return res.status(400).json({ error: "Valid severity (low|medium|high|critical) required" });
    }
    const scoreMap = { low: 20, medium: 50, high: 75, critical: 95 };
    const updated = await ErSession.findOneAndUpdate(
      { _id: req.params.id, hospital_id: req.clinician.hospitalId, ...demoFilter(req.clinician.isDemo) },
      {
        $set: {
          severity,
          severity_score: scoreMap[severity],
          clinician_confirmed_severity: severity,
          clinician_confirmed_by: req.clinician.name,
          clinician_confirmed_at: new Date(),
        },
      },
      { returnDocument: "after" }
    );
    if (!updated) return res.status(404).json({ error: "Patient session not found" });

    await updateQueue(req.clinician.hospitalId);
    await recordCareEvent({
      hospitalId: updated.hospital_id,
      patientId: updated.patient_id,
      sessionId: updated._id,
      eventType: "clinician_severity_confirmed",
      sourceModule: "nurse_station",
      actorId: req.clinician.id,
      actorRole: req.clinician.role,
      title: `Clinician Confirmed Priority: ${severity.toUpperCase()}`,
      description: `${req.clinician.name} confirmed ER triage priority (${severity.toUpperCase()}).`,
      severity,
      payload: { aiSuggested: updated.ai_suggested_severity, confirmed: severity },
      isDemo: Boolean(updated.is_demo),
    });

    return res.json({ patient: updated });
  } catch (err) {
    return res.status(500).json({ error: "Failed to confirm severity" });
  }
});

router.post("/nurse/patient/:id/call", checkValidClinician, async (req, res) => {
  try {
    const session = await ErSession.findOne({
      _id: req.params.id,
      hospital_id: req.clinician.hospitalId,
    });
    if (!session) return res.status(404).json({ error: "Patient session not found" });

    const lang = session.language || "en";
    const staffName = req.clinician.name || "On-duty Nurse";
    const patientName = session.patient_name || "Patient";
    const content =
      lang === "hi"
        ? `📢 ${patientName}, कृपया तुरंत नर्स डेस्क पर आएं। ${staffName} आपको बुला रही हैं।`
        : lang === "en"
        ? `📢 ${patientName}, please come to the nurse's desk now. ${staffName} is calling you.`
        : `📢 ${patientName}, దయచేసి ఇప్పుడే నర్సు డెస్క్‌కి రండి. ${staffName} మిమ్మల్ని పిలుస్తున్నారు.`;

    const msg = await ErMessage.create({
      session_id: session._id,
      role: "assistant",
      content,
      agent: "nurse_callback",
    });
    session.called_at = new Date();
    await session.save();

    return res.json({ success: true, message: msg });
  } catch (err) {
    return res.status(500).json({ error: "Failed to send nurse call-back" });
  }
});

router.post("/nurse/patient/:id/seen", checkValidClinician, async (req, res) => {
  try {
    const updated = await ErSession.findOneAndUpdate(
      { _id: req.params.id, hospital_id: req.clinician.hospitalId },
      { $set: { status: "seen" } },
      { returnDocument: "after" }
    );
    if (!updated) return res.status(404).json({ error: "Patient session not found" });
    await updateQueue(req.clinician.hospitalId);
    await CareTask.updateMany(
      { session_id: updated._id, status: { $in: ["pending", "acknowledged", "in_progress", "escalated"] } },
      { $set: { status: "completed", completed_at: new Date(), completed_by_id: req.clinician.id, resolution_notes: "Patient seen by clinician" } }
    );
    await recordCareEvent({
      hospitalId: updated.hospital_id,
      patientId: updated.patient_id,
      sessionId: updated._id,
      eventType: "er_patient_seen",
      sourceModule: "nurse_station",
      actorId: req.clinician.id,
      actorRole: req.clinician.role,
      title: "Patient Seen by Clinician",
      description: `${updated.patient_name || "Patient"} marked seen by ${req.clinician.name}.`,
      severity: "info",
      isDemo: Boolean(updated.is_demo),
    });

    await logAudit({
      actorId: req.clinician.id,
      actorRole: req.clinician.role,
      action: "ER_PATIENT_MARKED_SEEN",
      resourceType: "ErSession",
      resourceId: updated._id,
      patientId: updated.patient_id,
    });
    return res.json({ patient: updated });
  } catch (err) {
    return res.status(500).json({ error: "Failed to mark patient as seen" });
  }
});

router.post("/nurse/patient/:id/discharge", checkValidClinician, async (req, res) => {
  try {
    const updated = await ErSession.findOneAndUpdate(
      { _id: req.params.id, hospital_id: req.clinician.hospitalId },
      { $set: { status: "discharged" } },
      { returnDocument: "after" }
    );
    if (!updated) return res.status(404).json({ error: "Patient session not found" });
    await updateQueue(req.clinician.hospitalId);
    await CareTask.updateMany(
      { session_id: updated._id, status: { $in: ["pending", "acknowledged", "in_progress", "escalated"] } },
      { $set: { status: "completed", completed_at: new Date(), completed_by_id: req.clinician.id, resolution_notes: "Patient discharged from ER" } }
    );
    await recordCareEvent({
      hospitalId: updated.hospital_id,
      patientId: updated.patient_id,
      sessionId: updated._id,
      eventType: "er_patient_discharged",
      sourceModule: "nurse_station",
      actorId: req.clinician.id,
      actorRole: req.clinician.role,
      title: "Patient Discharged from ER",
      description: `${updated.patient_name || "Patient"} discharged by ${req.clinician.name}.`,
      severity: "info",
      isDemo: Boolean(updated.is_demo),
    });

    await logAudit({
      actorId: req.clinician.id,
      actorRole: req.clinician.role,
      action: "ER_PATIENT_DISCHARGED",
      resourceType: "ErSession",
      resourceId: updated._id,
      patientId: updated.patient_id,
    });
    return res.json({ patient: updated });
  } catch (err) {
    return res.status(500).json({ error: "Failed to discharge patient" });
  }
});

router.post("/nurse/watcher/trigger", checkValidClinician, async (req, res) => {
  try {
    const { sessionId } = req.body;
    if (!sessionId) return res.status(400).json({ error: "sessionId is required" });

    const session = await ErSession.findOne({
      _id: sessionId,
      hospital_id: req.clinician.hospitalId,
    });
    if (!session) return res.status(404).json({ error: "Patient session not found" });

    const message = await sendWatcherCheckin(session._id, session.language);
    return res.json({ success: true, message });
  } catch (err) {
    return res.status(500).json({ error: "Failed to trigger check-in" });
  }
});

// Clinician-reviewed escalation alert endpoint
router.post("/nurse/alerts/:id/review", checkValidClinician, async (req, res) => {
  try {
    const { action = "acknowledge", reviewNotes = "", doctorId = null } = req.body;
    const alert = await ErAlert.findOne({
      _id: req.params.id,
      hospital_id: req.clinician.hospitalId,
      ...demoFilter(req.clinician.isDemo),
    });
    if (!alert) return res.status(404).json({ error: "Alert not found" });

    let reviewStatus = "acknowledged";
    if (action === "escalate_to_doctor") reviewStatus = "escalated_to_doctor";
    else if (action === "resolve") reviewStatus = "resolved";

    let linkedConsultationId = alert.linked_consultation_id;
    let escalatedDoctor = null;

    if (reviewStatus === "escalated_to_doctor" && doctorId) {
      escalatedDoctor = await DoctorModel.findById(doctorId).select("name fcmToken");
      if (escalatedDoctor) {
        const [session, triage] = await Promise.all([
          ErSession.findById(alert.session_id).lean(),
          ErTriage.findOne({ session_id: alert.session_id }).lean(),
        ]);

        const consult = await Consultation.create({
          full_name: session?.patient_name || "ER Walk-in Patient",
          age: "N/A",
          gender: "Unspecified",
          contactNo: "ER-DESK",
          Problem: `[ER Escalation] ${triage?.main_complaint || alert.message}${reviewNotes ? " | Clinician Note: " + reviewNotes : ""}`,
          life_style: `Pain: ${triage?.pain_level ?? "N/A"}/10 | History: ${triage?.previous_conditions || "none"}`,
          patient_id: session?.patient_id || undefined,
          doctor_id: escalatedDoctor._id,
          type: "emergency",
          status: "pending",
          is_demo: Boolean(session?.is_demo || alert.is_demo),
        });
        linkedConsultationId = consult._id;

        if (escalatedDoctor.fcmToken && admin.apps && admin.apps.length > 0) {
          await admin
            .messaging()
            .send({
              token: escalatedDoctor.fcmToken,
              notification: {
                title: "ER Escalation Assigned",
                body: `${session?.patient_name || "ER Patient"} escalated by ${req.clinician.name}`,
              },
              data: {
                type: "er_escalation",
                consultationId: String(consult._id),
              },
            })
            .catch(() => {});
        }
      }
    }

    alert.review_status = reviewStatus;
    alert.acknowledged = reviewStatus === "acknowledged" || reviewStatus === "resolved";
    alert.reviewed_by_id = req.clinician.id;
    alert.reviewed_by_role = req.clinician.role;
    alert.reviewed_by_name = req.clinician.name;
    alert.review_notes = String(reviewNotes || "");
    if (reviewStatus === "resolved") {
      alert.resolution_notes = String(reviewNotes || "Resolved by clinician");
    }
    alert.reviewed_at = new Date();
    if (escalatedDoctor) alert.escalated_doctor_id = escalatedDoctor._id;
    if (linkedConsultationId) alert.linked_consultation_id = linkedConsultationId;
    await alert.save();

    if (alert.care_task_id) {
      await CareTask.updateOne(
        { _id: alert.care_task_id },
        {
          $set:
            reviewStatus === "resolved"
              ? {
                  status: "completed",
                  completed_at: new Date(),
                  completed_by_id: req.clinician.id,
                  resolution_notes: alert.resolution_notes,
                }
              : {
                  status: "acknowledged",
                  acknowledged_at: new Date(),
                  acknowledged_by_id: req.clinician.id,
                  acknowledged_by_name: req.clinician.name,
                },
        }
      );
    }

    const sessionDoc = await ErSession.findById(alert.session_id).lean();
    await recordCareEvent({
      hospitalId: alert.hospital_id,
      patientId: sessionDoc?.patient_id || null,
      sessionId: alert.session_id,
      consultationId: linkedConsultationId || null,
      eventType: `alert_${reviewStatus}`,
      sourceModule: "commander",
      actorId: req.clinician.id,
      actorRole: req.clinician.role,
      title: `Alert ${reviewStatus.replace(/_/g, " ")}`,
      description: `${req.clinician.name}: ${reviewNotes || alert.message}`,
      severity: reviewStatus === "resolved" ? "info" : "medium",
      payload: { alertId: String(alert._id), reviewStatus },
      isDemo: Boolean(sessionDoc?.is_demo || alert.is_demo),
    });

    await ErConditionCheck.updateMany(
      { session_id: alert.session_id, clinician_reviewed: false },
      { $set: { clinician_reviewed: true } }
    );

    await logAudit({
      actorId: req.clinician.id,
      actorRole: req.clinician.role,
      action: `ER_ALERT_${reviewStatus.toUpperCase()}`,
      resourceType: "ErAlert",
      resourceId: alert._id,
      metadata: {
        sessionId: String(alert.session_id),
        doctorId: doctorId ? String(doctorId) : null,
        linkedConsultationId: linkedConsultationId ? String(linkedConsultationId) : null,
      },
    });

    return res.json({ alert, linkedConsultationId });
  } catch (err) {
    console.error("ER alert review error:", err);
    return res.status(500).json({ error: "Failed to review ER alert" });
  }
});

router.get("/nurse/handover", checkValidClinician, async (req, res) => {
  try {
    const waiting = await ErSession.find({
      hospital_id: req.clinician.hospitalId,
      status: "waiting",
      ...demoFilter(req.clinician.isDemo),
    })
      .sort({ severity_score: -1 })
      .lean();

    if (waiting.length === 0) {
      return res.json({
        summary: "No active patients currently waiting in the ER. Handover clean.",
      });
    }

    const triages = await ErTriage.find({
      session_id: { $in: waiting.map((w) => w._id) },
    }).lean();
    const tMap = new Map(triages.map((t) => [String(t.session_id), t]));

    const details = waiting
      .map((p, idx) => {
        const t = tMap.get(String(p._id)) || {};
        const waitMins = Math.floor((Date.now() - new Date(p.createdAt)) / 60000);
        return `${idx + 1}. ${p.patient_name || "Guest"} (${p.checkInCode})
- Severity: ${String(p.severity).toUpperCase()} (${p.severity_score}/100)
- Wait: ${waitMins} mins
- Complaint: ${t.main_complaint || "Pending triage"}
- Pain: ${t.pain_level ?? "N/A"}/10
- Nurse Notes: ${p.nurse_notes || "None"}`;
      })
      .join("\n\n");

    const systemPrompt = `You are a Chief ER Clinician writing a concise Shift Handover Summary.
Use plain text with clear UPPERCASE sections (EXECUTIVE SUMMARY, HIGH PRIORITY CASES, WAITING QUEUE). Do not use markdown hashtags.`;
    let summary = `EXECUTIVE SUMMARY\nWaiting ER Patients: ${waiting.length} (Clinician Deterministic Handover)\n\nWAITING QUEUE\n${details}`;
    if (isAiConfigured()) {
      try {
        const aiText = await generateText(
          systemPrompt,
          `Generate shift handover summary for these waiting ER patients:\n\n${details}`,
          [],
          { temperature: 0.25 }
        );
        if (aiText && aiText.trim()) summary = aiText.trim();
      } catch (aiErr) {
        console.warn("[ER Handover] AI unavailable, serving deterministic summary:", aiErr.message);
      }
    }

    return res.json({ summary });
  } catch (err) {
    console.error("Handover error:", err);
    return res.status(500).json({ error: "Failed to generate handover summary" });
  }
});

router.post("/nurse/translate", checkValidClinician, async (req, res) => {
  try {
    const { text, targetLang = "en" } = req.body;
    if (!text) return res.status(400).json({ error: "Text is required" });
    if (!isAiConfigured()) return res.status(503).json({ error: "Gemini AI is not configured" });

    const langName =
      targetLang === "hi" ? "Hindi" : targetLang === "te" ? "Telugu" : "English";
    const systemPrompt = `You are a medical translator at an Indian hospital ER. Translate the provided patient message into accurate, clear ${langName}. Output ONLY the translated text.`;
    const translatedText = await generateText(systemPrompt, text, [], { temperature: 0.1 });
    return res.json({ translatedText: translatedText.trim() });
  } catch (err) {
    console.error("ER translation error:", err.message);
    return res.status(500).json({ error: "Translation failed" });
  }
});

module.exports = router;
