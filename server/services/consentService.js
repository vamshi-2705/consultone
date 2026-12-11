const ConsentRecord = require("../model/consentRecordModel");

/**
 * Checks whether a patient has explicitly revoked a given consent category.
 * If no ConsentRecord exists yet, defaults follow patient-initiated opt-in workflows,
 * whereas an explicit record with granted: false strictly blocks access.
 */
async function isConsentActive(patientId, consentType, granteeUserId = null) {
  if (!patientId) return false;
  const query = {
    patient_id: patientId,
    consent_type: consentType,
  };
  if (granteeUserId) {
    const specific = await ConsentRecord.findOne({
      ...query,
      grantee_user_id: String(granteeUserId),
    })
      .sort({ updatedAt: -1 })
      .lean();
    if (specific) return Boolean(specific.granted);
  }

  const globalRec = await ConsentRecord.findOne({
    ...query,
    grantee_user_id: null,
  })
    .sort({ updatedAt: -1 })
    .lean();

  if (globalRec) return Boolean(globalRec.granted);
  return true;
}

module.exports = { isConsentActive };
