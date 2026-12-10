const AuditLog = require("../model/auditLogModel");

/**
 * Records an immutable privacy/security audit event without blocking the caller on failure.
 */
async function logAudit({
  actorId = null,
  actorRole = "system",
  action,
  resourceType,
  resourceId = null,
  patientId = null,
  metadata = {},
}) {
  try {
    await AuditLog.create({
      actorId: actorId ? String(actorId) : null,
      actorRole,
      action,
      resourceType,
      resourceId: resourceId ? String(resourceId) : null,
      patientId: patientId ? String(patientId) : null,
      metadata,
    });
  } catch (err) {
    console.error("[AuditService] Failed to write audit log:", err.message);
  }
}

module.exports = { logAudit };
