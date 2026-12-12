const bcrypt = require("bcryptjs");
const Patient = require("../model/patientModel");
const FamilyMember = require("../model/familyMemberModel");
const { DoctorModel } = require("../model/doctorModel");
const { NurseModel } = require("../model/nurseModel");
const Admin = require("../model/adminModel");
const { ensureDefaultHospital } = require("../model/hospitalModel");
const ErSession = require("../model/erSessionModel");
const ErTriage = require("../model/erTriageModel");
const ErMessage = require("../model/erMessageModel");
const ErConditionCheck = require("../model/erConditionCheckModel");
const ErAlert = require("../model/erAlertModel");
const CareEvent = require("../model/careEventModel");
const CareTask = require("../model/careTaskModel");
const Consultation = require("../model/consultationModel");
const MedicalReport = require("../model/medicalReportModel");
const ConsentRecord = require("../model/consentRecordModel");
const FamilyCareLink = require("../model/familyCareLinkModel");
const PatientNurseAssignment = require("../model/patientNurseAssignmentModel");
const PendingNurseAssignment = require("../model/pendingNurseAssignmentModel");
const NursingRecord = require("../model/nursingRecordModel");
const FamilyNurseMessage = require("../model/familyNurseMessageModel");
const CareStatusNotification = require("../model/careStatusNotificationModel");
const CareReminder = require("../model/careReminderModel");
const ClinicalHandoff = require("../model/clinicalHandoffModel");
const DischargePlan = require("../model/dischargePlanModel");
const DischargeCheckin = require("../model/dischargeCheckinModel");
const { ensureDefaultWorkflowRules, recordCareEvent } = require("./careLoopService");
const { updateQueue } = require("./er/commanderAgent");

const DEMO_PASS = process.env.DEMO_ACCOUNT_PASSWORD || "DemoPass@123";

const DEMO_ACCOUNTS = {
  patient: {
    email: "demo.patient@consultone.demo",
    name: "Aarav Verma (Demo Patient)",
    phoneNo: "9876500001",
  },
  family: {
    email: "demo.family@consultone.demo",
    name: "Kavya Verma (Demo Family)",
    phoneNo: "9876500004",
  },
  nurse: {
    email: "demo.nurse@consultone.demo",
    name: "Nurse Priya (Demo Station)",
    phone: "9876500002",
  },
  doctor: {
    email: "demo.doctor@consultone.demo",
    name: "Dr Vikram Rao Demo",
    phone: "9876500003",
    licenceId: "DEMO-MED-2026",
    speciality: "Cardiology",
  },
  admin: {
    email: "demo.admin@consultone.demo",
    name: "Hospital Director (Demo)",
  },
};

function isDemoAllowed() {
  if (process.env.NODE_ENV === "production") {
    return process.env.ALLOW_DEMO_MODE === "true";
  }
  return process.env.ALLOW_DEMO_MODE !== "false";
}

/**
 * Deletes ONLY records explicitly marked { is_demo: true }. Real patient and hospital records are untouched.
 */
async function resetDemoData({ preserveAccounts = true } = {}) {
  const demoSessions = await ErSession.find({ is_demo: true }).select("_id").lean();
  const demoSessionIds = demoSessions.map((s) => s._id);
  const demoPlans = await DischargePlan.find({ is_demo: true }).select("_id").lean();
  const demoPlanIds = demoPlans.map((p) => p._id);
  const demoPatientIds = await Patient.find({ is_demo: true }).distinct("_id");

  await Promise.all([
    ErSession.deleteMany({ is_demo: true }),
    ErTriage.deleteMany({ session_id: { $in: demoSessionIds } }),
    ErMessage.deleteMany({ session_id: { $in: demoSessionIds } }),
    ErConditionCheck.deleteMany({ session_id: { $in: demoSessionIds } }),
    ErAlert.deleteMany({ is_demo: true }),
    CareEvent.deleteMany({ is_demo: true }),
    CareTask.deleteMany({ is_demo: true }),
    Consultation.deleteMany({ is_demo: true }),
    MedicalReport.deleteMany({ is_demo: true }),
    ConsentRecord.deleteMany({ is_demo: true }),
    FamilyCareLink.deleteMany({ is_demo: true }),
    PatientNurseAssignment.deleteMany({ is_demo: true }),
    PendingNurseAssignment.deleteMany({ is_demo: true }),
    NursingRecord.deleteMany({ is_demo: true }),
    FamilyNurseMessage.deleteMany({ is_demo: true }),
    CareStatusNotification.deleteMany({ patient_id: { $in: demoPatientIds } }),
    CareReminder.deleteMany({ patient_id: { $in: demoPatientIds } }),
    ClinicalHandoff.deleteMany({ is_demo: true }),
    DischargePlan.deleteMany({ is_demo: true }),
    DischargeCheckin.deleteMany({ plan_id: { $in: demoPlanIds } }),
  ]);

  if (!preserveAccounts) {
    await Promise.all([
      Patient.deleteMany({ is_demo: true }),
      FamilyMember.deleteMany({ is_demo: true }),
      NurseModel.deleteMany({ is_demo: true }),
      DoctorModel.deleteMany({ is_demo: true }),
      Admin.deleteMany({
        is_demo: true,
        admin_tier: { $ne: "owner_super_admin" },
        is_owner_immutable: { $ne: true },
      }),
    ]);
  }
}

/**
 * Idempotently provisions all 4 demo accounts and clean baseline fictional scenario data.
 */
async function setupDemoEnvironment() {
  const hospital = await ensureDefaultHospital();
  await ensureDefaultWorkflowRules();
  await resetDemoData({ preserveAccounts: true });

  const hash = await bcrypt.hash(DEMO_PASS, 10);

  const demoPatient = await Patient.findOneAndUpdate(
    { email: DEMO_ACCOUNTS.patient.email },
    {
      $set: {
        name: DEMO_ACCOUNTS.patient.name,
        password: hash,
        phoneNo: DEMO_ACCOUNTS.patient.phoneNo,
        role: "patient",
        is_demo: true,
      },
    },
    { upsert: true, returnDocument: "after" }
  );

  const demoNurse = await NurseModel.findOneAndUpdate(
    { email: DEMO_ACCOUNTS.nurse.email },
    {
      $set: {
        hospital_id: hospital._id,
        name: DEMO_ACCOUNTS.nurse.name,
        password: hash,
        phone: DEMO_ACCOUNTS.nurse.phone,
        isActive: true,
        is_demo: true,
      },
    },
    { upsert: true, returnDocument: "after" }
  );

  const demoDoctor = await DoctorModel.findOneAndUpdate(
    { email: DEMO_ACCOUNTS.doctor.email },
    {
      $set: {
        name: DEMO_ACCOUNTS.doctor.name,
        password: hash,
        phone: DEMO_ACCOUNTS.doctor.phone,
        licenceId: DEMO_ACCOUNTS.doctor.licenceId,
        availTime: "24/7 Demo Shift",
        fees: 0,
        speciality: DEMO_ACCOUNTS.doctor.speciality,
        experience: "10 years",
        isVerified: true,
        is_demo: true,
      },
    },
    { upsert: true, returnDocument: "after" }
  );

  const demoFamily = await FamilyMember.findOneAndUpdate(
    { email: DEMO_ACCOUNTS.family.email, is_demo: true },
    {
      $set: {
        name: DEMO_ACCOUNTS.family.name,
        password: hash,
        phoneNo: DEMO_ACCOUNTS.family.phoneNo,
        role: "family",
        is_demo: true,
      },
    },
    { upsert: true, returnDocument: "after" }
  );

  const now = new Date();
  await FamilyCareLink.create({
    patient_id: demoPatient._id,
    caregiver_family_id: demoFamily._id,
    caregiver_name: demoFamily.name,
    caregiver_email: demoFamily.email,
    caregiver_phone: demoFamily.phoneNo,
    relation: "Sister",
    invite_code: `FAM-DEMO-${Math.floor(100 + Math.random() * 899)}`,
    status: "active",
    patient_approved: true,
    accepted_at: now,
    permissions: {
      view_status: true,
      view_profile: true,
      view_appointments: true,
      view_reports: true,
      view_timeline: true,
      view_notifications: true,
      message_nurse: true,
      manage_reminders: true,
    },
    is_demo: true,
  });

  await ConsentRecord.create({
    patient_id: demoPatient._id,
    consent_type: "family_care_access",
    granted: true,
    grantee_role: "family",
    grantee_user_id: String(demoFamily._id),
    scope: ["profile", "appointments", "reports", "timeline", "notifications", "nurse_chat", "reminders"],
    notes: "Demo patient authorized family caregiver access.",
    granted_at: now,
    updated_by_id: String(demoPatient._id),
    updated_by_role: "patient",
    is_demo: true,
  });

  await CareStatusNotification.create({
    patient_id: demoPatient._id,
    recipient_user_id: String(demoFamily._id),
    category: "access_update",
    title: "[DEMO] Connected to Aarav Verma's Care Circle",
    body: "You have patient-authorized access to status updates, timelines, and nurse messaging.",
  });

  const demoAdmin = await Admin.findOneAndUpdate(
    {
      email: DEMO_ACCOUNTS.admin.email,
      admin_tier: { $ne: "owner_super_admin" },
      is_owner_immutable: { $ne: true },
    },
    {
      $set: {
        hospital_id: hospital._id,
        name: DEMO_ACCOUNTS.admin.name,
        password: hash,
        admin_tier: "operational",
        is_owner_immutable: false,
        isActive: true,
        is_demo: true,
      },
    },
    { upsert: true, returnDocument: "after" }
  );

  // 1:1 Active Primary Nurse assignment + baseline NursingRecord + targeted Doctor handoff for demo
  await PatientNurseAssignment.create({
    hospital_id: hospital._id,
    patient_id: demoPatient._id,
    nurse_id: demoNurse._id,
    status: "active",
    assigned_by_id: String(demoAdmin._id),
    assigned_by_role: "admin",
    assigned_by_name: demoAdmin.name,
    notes: "Initial isolated demo primary nurse assignment.",
    assigned_at: now,
    is_demo: true,
  });

  const demoRecord = await NursingRecord.create({
    hospital_id: hospital._id,
    patient_id: demoPatient._id,
    nurse_id: demoNurse._id,
    nurse_name: demoNurse.name,
    record_type: "vitals",
    category: "vital_signs",
    title: "[DEMO] Baseline Nursing Vitals",
    notes: "Patient alert and resting comfortably. Vitals within stable monitoring range.",
    vitals: {
      temperature_f: 98.4,
      bp_systolic: 122,
      bp_diastolic: 78,
      heart_rate: 76,
      spo2: 98,
      respiratory_rate: 16,
    },
    is_demo: true,
  });

  await FamilyNurseMessage.create({
    patient_id: demoPatient._id,
    assigned_nurse_id: demoNurse._id,
    sender_id: demoNurse._id,
    sender_role: "nurse",
    sender_name: demoNurse.name,
    message: "Hello Aarav, I am your assigned primary nurse for this care episode. Message me anytime here.",
    read_by_nurse: true,
    read_by_family: false,
    is_demo: true,
  });

  await ClinicalHandoff.create({
    hospital_id: hospital._id,
    handoff_type: "nurse_to_doctor",
    patient_id: demoPatient._id,
    from_nurse_id: demoNurse._id,
    from_nurse_name: demoNurse.name,
    target_doctor_id: demoDoctor._id,
    target_doctor_name: demoDoctor.name,
    attached_record_ids: [demoRecord._id],
    observations_summary: "Baseline vitals stable (SpO2 98%, HR 76 bpm). Patient resting comfortably.",
    pending_concerns: "Ready for routine physician check-in confirmation.",
    shift_label: "Nurse-to-Doctor Clinical Handoff",
    department: "Primary Nursing",
    generated_by_id: String(demoNurse._id),
    generated_by_role: "nurse",
    generated_by_name: demoNurse.name,
    ai_generated: false,
    ai_source_model: "Nurse-Authored Clinical Summary",
    summary_text: "Baseline vitals recorded cleanly for Dr. Vikram Rao Demo review.",
    status: "submitted",
    is_demo: true,
  });

  // Baseline fictional ER session already completed so Analytics starts with clean sample context
  const sampleBaseline = await ErSession.create({
    hospital_id: hospital._id,
    patient_id: demoPatient._id,
    patient_name: "Meera Nair (Simulated Demo)",
    department: "Emergency",
    checkInCode: `ER-D${Math.floor(100 + Math.random() * 899)}`,
    language: "en",
    severity: "low",
    severity_score: 20,
    ai_suggested_severity: "low",
    ai_suggested_score: 20,
    clinician_confirmed_severity: "low",
    clinician_confirmed_by: demoNurse.name,
    clinician_confirmed_at: new Date(),
    status: "seen",
    triage_complete: true,
    nurse_notes: "[DEMO BASELINE] Initial fictional baseline check completed cleanly.",
    is_demo: true,
  });

  await recordCareEvent({
    hospitalId: hospital._id,
    patientId: demoPatient._id,
    sessionId: sampleBaseline._id,
    eventType: "demo_environment_initialized",
    sourceModule: "system",
    actorId: String(demoAdmin._id),
    actorRole: "admin",
    title: "[DEMO] Isolated CareLoop Environment Ready",
    description:
      "Fictional demo patient environment initialized. Demo SLA deadline configured to 15 seconds for live escalation testing.",
    severity: "info",
    isDemo: true,
  });

  await updateQueue(hospital._id);

  return {
    demoSlaSeconds: Number(process.env.DEMO_SLA_SECONDS) || 15,
    hospitalName: hospital.name,
    accounts: [
      { role: "patient", email: DEMO_ACCOUNTS.patient.email, passwordHint: "Configured demo password", name: demoPatient.name },
      { role: "family", email: DEMO_ACCOUNTS.family.email, passwordHint: "Configured demo password", name: demoFamily.name },
      { role: "nurse", email: DEMO_ACCOUNTS.nurse.email, passwordHint: "Configured demo password", name: demoNurse.name },
      { role: "doctor", email: DEMO_ACCOUNTS.doctor.email, passwordHint: "Configured demo password", name: demoDoctor.name },
      { role: "admin", email: DEMO_ACCOUNTS.admin.email, passwordHint: "Configured demo password", name: demoAdmin.name },
    ],
  };
}

/**
 * Fires a safe, clearly labelled simulated monitoring deterioration event for an active Demo ER session.
 */
async function simulateDemoMonitoringAlert({ sessionId = null, patientId = null, hospitalId = null }) {
  const filter = { is_demo: true, status: "waiting" };
  if (sessionId) filter._id = sessionId;
  else if (patientId) filter.patient_id = patientId;
  if (hospitalId) filter.hospital_id = hospitalId;

  const session = await ErSession.findOne(filter).sort({ createdAt: -1 });
  if (!session) {
    throw new Error("No active waiting Demo ER session found. Check in via QR first.");
  }

  const checkDoc = await ErConditionCheck.create({
    session_id: session._id,
    reported_status: "worse",
    previous_severity: session.severity || "medium",
    new_severity: "critical",
    escalated: true,
    nurse_alerted: true,
    clinician_reviewed: false,
  });

  session.ai_suggested_severity = "critical";
  session.ai_suggested_score = 92;
  session.severity = session.clinician_confirmed_severity || "critical";
  session.severity_score = Math.max(session.severity_score || 0, 92);
  session.last_check_in = new Date();
  await session.save();
  await updateQueue(session.hospital_id);

  const result = await recordCareEvent({
    hospitalId: session.hospital_id,
    patientId: session.patient_id,
    sessionId: session._id,
    eventType: "er_condition_worsened",
    sourceModule: "watcher",
    actorId: session.patient_id ? String(session.patient_id) : String(session._id),
    actorRole: "system",
    title: "[SIMULATED DEMO] Watcher Deterioration Alert",
    description:
      "[SIMULATED DEMO EVENT — NOT A CLINICAL DIAGNOSIS] Simulated patient update reported increased dizziness and chest tightness (8/10).",
    severity: "critical",
    payload: { simulated: true, checkId: String(checkDoc._id) },
    isDemo: true,
  });

  return { session, check: checkDoc, careLoop: result };
}

module.exports = {
  DEMO_ACCOUNTS,
  DEMO_PASS,
  isDemoAllowed,
  setupDemoEnvironment,
  resetDemoData,
  simulateDemoMonitoringAlert,
};
