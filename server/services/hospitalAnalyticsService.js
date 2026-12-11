const ErSession = require("../model/erSessionModel");
const ErAlert = require("../model/erAlertModel");
const CareTask = require("../model/careTaskModel");
const Consultation = require("../model/consultationModel");
const DischargePlan = require("../model/dischargePlanModel");
const { DoctorModel } = require("../model/doctorModel");
const { NurseModel } = require("../model/nurseModel");
const Patient = require("../model/patientModel");
const PatientNurseAssignment = require("../model/patientNurseAssignmentModel");
const NursingRecord = require("../model/nursingRecordModel");
const ClinicalHandoff = require("../model/clinicalHandoffModel");
const { demoFilter } = require("./demoIsolation");

/**
 * Computes real-time operational & clinical coordination metrics directly from MongoDB collections.
 * Strictly isolates demo records (isDemo=true) from live production metrics (isDemo=false).
 */
async function computeHospitalAnalytics(hospitalId, isDemo = false) {
  const now = new Date();
  const iso = demoFilter(isDemo);
  const [
    erSessions,
    alerts,
    tasks,
    consultations,
    dischargePlans,
    nurses,
    totalDoctors,
    unverifiedDoctors,
    totalPatients,
    activeAssignmentsCount,
    nurseAssignAgg,
    nursingRecordsCount,
    pendingDoctorHandoffs,
  ] = await Promise.all([
    ErSession.find(hospitalId ? { hospital_id: hospitalId, ...iso } : iso)
      .select("department status severity createdAt updatedAt called_at")
      .lean(),
    ErAlert.find(hospitalId ? { hospital_id: hospitalId, ...iso } : iso)
      .select("alert_type review_status acknowledged escalation_level assigned_to_id assigned_to_name createdAt reviewed_at")
      .lean(),
    CareTask.find(hospitalId ? { hospital_id: hospitalId, ...iso } : iso)
      .select("status priority assigned_role assigned_to_id assigned_to_name due_at createdAt completed_at escalation_level")
      .lean(),
    Consultation.find(iso).select("status type createdAt updatedAt").lean(),
    DischargePlan.find(iso).select("status createdAt").lean(),
    NurseModel.find(hospitalId ? { hospital_id: hospitalId, isActive: true, ...iso } : { isActive: true, ...iso })
      .select("_id name department")
      .lean(),
    DoctorModel.countDocuments(iso),
    DoctorModel.countDocuments({ isVerified: false, ...iso }),
    Patient.countDocuments(iso),
    PatientNurseAssignment.countDocuments({ status: "active", ...iso }),
    PatientNurseAssignment.aggregate([
      { $match: { status: "active", ...iso } },
      { $group: { _id: "$nurse_id", activePatients: { $sum: 1 } } },
    ]),
    NursingRecord.countDocuments(iso),
    ClinicalHandoff.countDocuments({
      handoff_type: "nurse_to_doctor",
      status: { $in: ["draft", "submitted"] },
      ...iso,
    }),
  ]);

  // 1. Check-in-to-review & waiting times
  const reviewedSessions = erSessions.filter((s) => s.status === "seen" || s.status === "discharged" || s.called_at);
  const reviewDurationsMins = reviewedSessions
    .map((s) => {
      const end = s.called_at ? new Date(s.called_at) : new Date(s.updatedAt);
      return Math.max(0, (end.getTime() - new Date(s.createdAt).getTime()) / 60000);
    })
    .filter(Number.isFinite);
  const avgCheckinToReviewMinutes = reviewDurationsMins.length
    ? Number((reviewDurationsMins.reduce((a, b) => a + b, 0) / reviewDurationsMins.length).toFixed(1))
    : 0;

  // 2. Department-wise wait times & load
  const deptMap = new Map();
  for (const s of erSessions) {
    const dept = s.department || "Emergency";
    if (!deptMap.has(dept)) {
      deptMap.set(dept, { department: dept, waitingCount: 0, completedCount: 0, totalWaitMins: 0, criticalCount: 0 });
    }
    const row = deptMap.get(dept);
    if (s.status === "waiting") {
      row.waitingCount += 1;
      row.totalWaitMins += Math.max(0, (now.getTime() - new Date(s.createdAt).getTime()) / 60000);
      if (s.severity === "critical" || s.severity === "high") row.criticalCount += 1;
    } else {
      row.completedCount += 1;
    }
  }
  const departmentWorkload = Array.from(deptMap.values()).map((d) => ({
    department: d.department,
    waitingCount: d.waitingCount,
    completedCount: d.completedCount,
    criticalCount: d.criticalCount,
    avgWaitingMinutes: d.waitingCount ? Number((d.totalWaitMins / d.waitingCount).toFixed(1)) : 0,
  }));

  // 3. Alert acknowledgement & escalation metrics
  const activeAlerts = alerts.filter((a) => a.review_status !== "resolved");
  const escalatedAlerts = alerts.filter((a) => (a.escalation_level || 0) > 0 || a.review_status === "escalated_to_doctor");
  const ackedAlerts = alerts.filter((a) => a.reviewed_at && a.createdAt);
  const ackMins = ackedAlerts.map((a) => Math.max(0, (new Date(a.reviewed_at) - new Date(a.createdAt)) / 60000));
  const avgAlertAckMinutes = ackMins.length
    ? Number((ackMins.reduce((a, b) => a + b, 0) / ackMins.length).toFixed(1))
    : 0;

  // 4. Task & overdue counts
  const openTasks = tasks.filter((t) => !["completed", "cancelled"].includes(t.status));
  const overdueTasks = openTasks.filter((t) => t.due_at && new Date(t.due_at) < now);
  const completedTasks = tasks.filter((t) => t.status === "completed");

  // 5. Patient journey completion metrics
  const completedEr = erSessions.filter((s) => s.status === "seen" || s.status === "discharged").length;
  const respondedConsults = consultations.filter((c) => c.status === "responded").length;
  const completedPlans = dischargePlans.filter((p) => p.status === "completed").length;
  const totalJourneys = erSessions.length + consultations.length + dischargePlans.length;
  const finishedJourneys = completedEr + respondedConsults + completedPlans;

  // 6. Staff workload breakdown
  const staffMap = new Map(
    nurses.map((n) => [
      String(n._id),
      { staffId: String(n._id), name: n.name, role: "nurse", openTasks: 0, completedTasks: 0, reviewedAlerts: 0 },
    ])
  );
  for (const t of tasks) {
    if (!t.assigned_to_id) continue;
    const key = String(t.assigned_to_id);
    if (!staffMap.has(key)) {
      staffMap.set(key, {
        staffId: key,
        name: t.assigned_to_name || "Staff",
        role: t.assigned_role || "nurse",
        openTasks: 0,
        completedTasks: 0,
        reviewedAlerts: 0,
      });
    }
    const entry = staffMap.get(key);
    if (t.status === "completed") entry.completedTasks += 1;
    else if (t.status !== "cancelled") entry.openTasks += 1;
  }
  for (const a of alerts) {
    if (a.assigned_to_id && staffMap.has(String(a.assigned_to_id)) && a.review_status === "resolved") {
      staffMap.get(String(a.assigned_to_id)).reviewedAlerts += 1;
    }
  }

  return {
    dataSource: isDemo ? "demo_simulated" : "mongodb_live",
    isDemo,
    generatedAt: now.toISOString(),
    overview: {
      totalPatients,
      totalDoctors,
      unverifiedDoctors,
      activeNurses: nurses.length,
      avgCheckinToReviewMinutes,
      avgAlertAckMinutes,
    },
    alerts: {
      total: alerts.length,
      activeUnresolved: activeAlerts.length,
      escalatedCount: escalatedAlerts.length,
      resolvedCount: alerts.length - activeAlerts.length,
      avgAcknowledgementMinutes: avgAlertAckMinutes,
    },
    tasks: {
      total: tasks.length,
      openCount: openTasks.length,
      overdueCount: overdueTasks.length,
      completedCount: completedTasks.length,
    },
    patientJourney: {
      erTotal: erSessions.length,
      erCompleted: completedEr,
      consultationsTotal: consultations.length,
      consultationsResponded: respondedConsults,
      dischargeTotal: dischargePlans.length,
      dischargeCompleted: completedPlans,
      completionRatePercent: totalJourneys ? Number(((finishedJourneys / totalJourneys) * 100).toFixed(1)) : 0,
    },
    departmentWorkload,
    staffWorkload: Array.from(staffMap.values()),
    assignmentStats: {
      activeAssignments: activeAssignmentsCount,
      unassignedPatients: Math.max(0, totalPatients - activeAssignmentsCount),
      nursingRecordsCount,
      pendingDoctorHandoffs,
      assignedByNurse: nurses.map((n) => ({
        nurseId: String(n._id),
        name: n.name,
        activePatients:
          nurseAssignAgg.find((a) => String(a._id) === String(n._id))?.activePatients || 0,
      })),
    },
  };
}

module.exports = { computeHospitalAnalytics };
