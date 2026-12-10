const DischargePlan = require("../model/dischargePlanModel");
const CareReminder = require("../model/careReminderModel");
const { notifyAuthorizedFamily } = require("./familyCareService");
const {
  generateText,
  extractJson,
  getLanguageInstruction,
  isAiConfigured,
} = require("./aiService");

/**
 * Assesses a patient's post-discharge check-in and symptom changes using clinical guardrails + Gemini.
 */
async function assessPostDischargeCheckin({
  plan,
  checkinInput,
  language = "en",
}) {
  const {
    overall_feeling = "same",
    pain_score = 2,
    temperature_f = null,
    reported_changes = "",
    medication_adherence = "all_taken",
    requestEscalation = false,
  } = checkinInput;

  // Deterministic clinical safety thresholds
  const highTemp = typeof temperature_f === "number" && temperature_f >= 101.0;
  const severePain = typeof pain_score === "number" && pain_score >= 7;
  const worsening = overall_feeling === "worse";
  const ruleEscalate = Boolean(
    requestEscalation || worsening || highTemp || severePain
  );

  let aiRiskLevel = ruleEscalate ? "high" : "low";
  let aiGuidance = ruleEscalate
    ? "Your symptoms require clinical review. A nurse has been alerted and will check in shortly. Seek urgent ER care if symptoms worsen."
    : "Thank you for completing your post-discharge check-in. Continue taking medications as prescribed and watch for warning signs.";
  let escalationReason = ruleEscalate
    ? worsening
      ? "Patient reported worsening condition"
      : severePain
        ? `High pain score (${pain_score}/10)`
        : highTemp
          ? `Elevated temperature (${temperature_f}°F)`
          : "Patient requested staff review"
    : "";

  if (isAiConfigured()) {
    try {
      const systemInstruction = `You are ConsultOne's Post-Discharge Monitoring Clinical Triage Assistant.
Evaluate the discharged patient's follow-up check-in conservatively. Patient safety comes first.
Return STRICT JSON ONLY:
{
  "risk_level": "low" | "moderate" | "high" | "critical",
  "should_escalate": true or false,
  "escalation_reason": "Short reason if escalation warranted, else empty string",
  "guidance": "2-3 empathetic sentences advising the patient without prescribing new drugs or diagnosing."
}
${getLanguageInstruction(language)}`;

      const prompt = `Discharge Diagnosis: ${plan.diagnosis_summary}
Warning Signs: ${(plan.warning_signs || []).join("; ")}
Check-in Data:
- Overall feeling: ${overall_feeling}
- Pain score: ${pain_score}/10
- Temperature (°F): ${temperature_f ?? "Not provided"}
- Medication adherence: ${medication_adherence}
- Patient-reported changes: ${reported_changes || "None reported"}
- Patient requested escalation: ${Boolean(requestEscalation)}`;

      const raw = await generateText(systemInstruction, prompt, [], {
        temperature: 0.2,
      });
      const parsed = extractJson(raw);
      if (parsed) {
        const validRisks = ["low", "moderate", "high", "critical"];
        if (validRisks.includes(parsed.risk_level)) {
          aiRiskLevel = parsed.risk_level;
        }
        // Deterministic guardrails can upgrade risk, never downgrade below high if triggered
        if (ruleEscalate && (aiRiskLevel === "low" || aiRiskLevel === "moderate")) {
          aiRiskLevel = "high";
        }
        if (parsed.guidance) aiGuidance = String(parsed.guidance).trim();
        if (parsed.escalation_reason && !escalationReason) {
          escalationReason = String(parsed.escalation_reason).trim();
        }
        const shouldEscalate = Boolean(ruleEscalate || parsed.should_escalate);
        return {
          ai_risk_level: aiRiskLevel,
          ai_guidance: aiGuidance,
          should_escalate: shouldEscalate,
          escalation_reason: escalationReason,
        };
      }
    } catch (err) {
      console.warn("Post-discharge Gemini fallback:", err.message);
    }
  }

  return {
    ai_risk_level: aiRiskLevel,
    ai_guidance: aiGuidance,
    should_escalate: ruleEscalate,
    escalation_reason: escalationReason,
  };
}

/**
 * Automatically creates Follow-Up & Medication reminders linked to a Discharge Plan.
 */
async function syncDischargeReminders({
  plan,
  createdById,
  createdByRole,
}) {
  const remindersToCreate = [];

  if (plan.follow_up_date) {
    remindersToCreate.push({
      patient_id: plan.patient_id,
      created_by_id: createdById,
      created_by_role:
        ["doctor", "nurse"].includes(createdByRole) ? createdByRole : "patient",
      title: `Post-Discharge Follow-Up: ${plan.diagnosis_summary}`,
      notes: "Scheduled hospital/doctor follow-up check.",
      reminder_type: "follow_up",
      due_at: plan.follow_up_date,
    });
  }

  for (const med of plan.medications || []) {
    if (!med?.name || med.active === false) continue;
    remindersToCreate.push({
      patient_id: plan.patient_id,
      created_by_id: createdById,
      created_by_role:
        ["doctor", "nurse"].includes(createdByRole) ? createdByRole : "patient",
      title: `Medication: ${med.name} ${med.dosage || ""}`.trim(),
      notes: `Schedule: ${(med.schedule_times || ["Daily"]).join(", ")}${med.instructions ? " — " + med.instructions : ""}`,
      reminder_type: "medication",
      due_at: new Date(Date.now() + 2 * 60 * 60 * 1000),
    });
  }

  if (remindersToCreate.length) {
    await CareReminder.insertMany(remindersToCreate);
  }

  await notifyAuthorizedFamily({
    patientId: plan.patient_id,
    category: "reminder",
    title: "Post-Discharge Care Plan Started",
    body: `Monitoring plan active for ${plan.diagnosis_summary}. Check-ins every ${plan.check_in_frequency_hours}h.`,
  });
}

/**
 * Background check: sends reminder notifications for active plans whose check-in is overdue.
 */
async function runPostDischargeCronCheck() {
  const now = new Date();
  const sixHoursAgo = new Date(now.getTime() - 6 * 60 * 60 * 1000);

  const overduePlans = await DischargePlan.find({
    status: { $in: ["active", "attention_needed"] },
    next_checkin_due_at: { $lte: now },
    $or: [
      { last_reminder_sent_at: null },
      { last_reminder_sent_at: { $lte: sixHoursAgo } },
    ],
  }).limit(30);

  for (const plan of overduePlans) {
    await notifyAuthorizedFamily({
      patientId: plan.patient_id,
      category: "reminder",
      title: "Post-Discharge Check-in Due",
      body: `Please complete your recovery check-in for ${plan.diagnosis_summary}.`,
    });
    plan.last_reminder_sent_at = now;
    await plan.save();
  }
}

module.exports = {
  assessPostDischargeCheckin,
  syncDischargeReminders,
  runPostDischargeCronCheck,
};
