import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class CareLoopApiService {
  final ApiService _api = ApiService();

  // ── CareLoop Events, Tasks, Alerts, Rules ─────────────────────────────────

  Future<List<Map<String, dynamic>>> getEvents({
    String? patientId,
    String? sessionId,
  }) async {
    final token = await TokenStorage.getToken();
    final params = <String>[];
    if (patientId != null && patientId.isNotEmpty) {
      params.add('patientId=${Uri.encodeQueryComponent(patientId)}');
    }
    if (sessionId != null && sessionId.isNotEmpty) {
      params.add('sessionId=${Uri.encodeQueryComponent(sessionId)}');
    }
    final qs = params.isEmpty ? '' : '?${params.join('&')}';
    final res = await _api.get('/careloop/events$qs', token: token);
    final list = (res['events'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> getTasks({String? status}) async {
    final token = await TokenStorage.getToken();
    final qs = (status != null && status.isNotEmpty)
        ? '?status=${Uri.encodeQueryComponent(status)}'
        : '';
    final res = await _api.get('/careloop/tasks$qs', token: token);
    final list = (res['tasks'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> acknowledgeTask(String taskId) async {
    final token = await TokenStorage.getToken();
    return _api.post('/careloop/tasks/$taskId/acknowledge', {}, token: token);
  }

  Future<Map<String, dynamic>> completeTask(
    String taskId, {
    String resolutionNotes = '',
  }) async {
    final token = await TokenStorage.getToken();
    return _api.post(
      '/careloop/tasks/$taskId/complete',
      {'resolutionNotes': resolutionNotes},
      token: token,
    );
  }

  Future<List<Map<String, dynamic>>> getAlerts({String? status}) async {
    final token = await TokenStorage.getToken();
    final qs = (status != null && status.isNotEmpty)
        ? '?status=${Uri.encodeQueryComponent(status)}'
        : '';
    final res = await _api.get('/careloop/alerts$qs', token: token);
    final list = (res['alerts'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> reviewAlert(
    String alertId, {
    required String action,
    String reviewNotes = '',
    String? doctorId,
  }) async {
    final token = await TokenStorage.getToken();
    return _api.post(
      '/er/nurse/alerts/$alertId/review',
      {
        'action': action,
        'reviewNotes': reviewNotes,
        if (doctorId != null && doctorId.isNotEmpty) 'doctorId': doctorId,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> runEscalations() async {
    final token = await TokenStorage.getToken();
    return _api.post('/careloop/escalations/run', {}, token: token);
  }

  Future<List<Map<String, dynamic>>> getRules() async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/careloop/rules', token: token);
    final list = (res['rules'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> toggleRule(String code, bool isActive) async {
    final token = await TokenStorage.getToken();
    return _api.put(
      '/careloop/rules/$code',
      {'is_active': isActive},
      token: token,
    );
  }

  Future<Map<String, dynamic>> confirmErSeverity(
    String sessionId,
    String severity,
  ) async {
    final token = await TokenStorage.getToken();
    return _api.put(
      '/er/nurse/patient/$sessionId/severity',
      {'severity': severity},
      token: token,
    );
  }

  // ── Consent & Access Intelligence ─────────────────────────────────────────

  Future<Map<String, dynamic>> getConsentOverview({String? patientId}) async {
    final token = await TokenStorage.getToken();
    final qs = (patientId != null && patientId.isNotEmpty)
        ? '?patientId=${Uri.encodeQueryComponent(patientId)}'
        : '';
    final res = await _api.get('/consent$qs', token: token);
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> updateConsent({
    required String consentType,
    required bool granted,
    String granteeRole = 'staff',
    String? granteeUserId,
    List<String> scope = const ['status', 'timeline'],
    String notes = '',
  }) async {
    final token = await TokenStorage.getToken();
    return _api.post(
      '/consent',
      {
        'consent_type': consentType,
        'granted': granted,
        'grantee_role': granteeRole,
        if (granteeUserId != null) 'grantee_user_id': granteeUserId,
        'scope': scope,
        'notes': notes,
      },
      token: token,
    );
  }

  // ── Clinical Handoff ──────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getHandoffs() async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/handoff', token: token);
    final list = (res['handoffs'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> generateHandoff({
    String shiftLabel = 'Shift Handover',
    String department = 'Hospital-Wide',
    String? patientId,
  }) async {
    final token = await TokenStorage.getToken();
    return _api.post(
      '/handoff/generate',
      {
        'shiftLabel': shiftLabel,
        'department': department,
        if (patientId != null && patientId.isNotEmpty) 'patientId': patientId,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> verifyHandoff(
    String handoffId, {
    String corrections = '',
  }) async {
    final token = await TokenStorage.getToken();
    return _api.put(
      '/handoff/$handoffId/verify',
      {'corrections': corrections},
      token: token,
    );
  }

  Future<Map<String, dynamic>> acknowledgeHandoff(
    String handoffId, {
    String notes = '',
  }) async {
    final token = await TokenStorage.getToken();
    return _api.post(
      '/handoff/$handoffId/acknowledge',
      {'notes': notes},
      token: token,
    );
  }

  // ── Hospital Admin Analytics & Governance ─────────────────────────────────

  Future<Map<String, dynamic>> getAdminAnalytics() async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/admin-api/analytics', token: token);
    return Map<String, dynamic>.from(res as Map);
  }

  Future<List<Map<String, dynamic>>> getUnverifiedDoctors() async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/admin-api/doctors/unverified', token: token);
    final list = (res['doctors'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> verifyDoctor(String doctorId) async {
    final token = await TokenStorage.getToken();
    return _api.post('/admin-api/doctors/$doctorId/verify', {}, token: token);
  }

  Future<List<Map<String, dynamic>>> getAuditLogs() async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/admin-api/audit-logs', token: token);
    final list = (res['logs'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> recordClinicalEvent({
    required String patientId,
    required String title,
    required String description,
    String eventType = 'clinician_action',
    String severity = 'info',
  }) async {
    final token = await TokenStorage.getToken();
    return _api.post(
      '/careloop/events',
      {
        'patientId': patientId,
        'eventType': eventType,
        'sourceModule': 'nurse_station',
        'title': title,
        'description': description,
        'severity': severity,
      },
      token: token,
    );
  }

  // ── Isolated Demo Mode APIs ───────────────────────────────────────────────

  Future<Map<String, dynamic>> setupDemoEnvironment() async {
    return _api.post('/demo/setup', {});
  }

  Future<Map<String, dynamic>> resetDemoEnvironment() async {
    final token = await TokenStorage.getToken();
    return _api.post('/demo/reset', {}, token: token);
  }

  Future<Map<String, dynamic>> simulateDemoWatcher({
    String? sessionId,
    String? patientId,
  }) async {
    final token = await TokenStorage.getToken();
    return _api.post(
      '/demo/simulate-watcher',
      {
        if (sessionId != null) 'sessionId': sessionId,
        if (patientId != null) 'patientId': patientId,
      },
      token: token,
    );
  }
}
