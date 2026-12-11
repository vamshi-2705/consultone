import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class ErApiService {
  final ApiService _api = ApiService();

  Future<Map<String, dynamic>> getHospitals() async {
    final res = await _api.get('/er/hospitals');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> getHospitalQr([String? hospitalId]) async {
    final path = (hospitalId != null && hospitalId.isNotEmpty)
        ? '/er/qr/$hospitalId'
        : '/er/qr';
    final res = await _api.get(path);
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> createSession({
    required String language,
    String? patientName,
    String? hospitalId,
  }) async {
    final token = await TokenStorage.getToken();
    return _api.post(
      '/er/session',
      {
        'language': language,
        if (patientName != null && patientName.trim().isNotEmpty)
          'patient_name': patientName.trim(),
        if (hospitalId != null && hospitalId.isNotEmpty)
          'hospitalId': hospitalId,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> getSessionByCode(String code) async {
    final encoded = Uri.encodeComponent(code.trim().toUpperCase());
    final res = await _api.get('/er/session/by-code/$encoded');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> getSession(String sessionId) async {
    final res = await _api.get('/er/session/$sessionId');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> sendMessage({
    required String sessionId,
    required String message,
    bool isWatcherResponse = false,
  }) async {
    return _api.post('/er/message', {
      'sessionId': sessionId,
      'message': message,
      'isWatcherResponse': isWatcherResponse,
    });
  }

  Future<Map<String, dynamic>> updateSessionLanguage(
      String sessionId, String language) async {
    final token = await TokenStorage.getToken();
    final res = await _api.put('/er/session/$sessionId', {'language': language},
        token: token);
    return res;
  }

  // ── Clinician (Nurse / Doctor) endpoints ────────────────────────────────────

  Future<Map<String, dynamic>> getDashboard() async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/er/nurse/dashboard', token: token);
    return Map<String, dynamic>.from(res as Map);
  }

  Future<List<Map<String, dynamic>>> getVerifiedDoctors() async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/er/nurse/doctors', token: token);
    final list = (res['doctors'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> getPatientDetail(String sessionId) async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/er/nurse/patient/$sessionId', token: token);
    return Map<String, dynamic>.from(res as Map);
  }

  Future<List<Map<String, dynamic>>> getPatientMessages(String sessionId) async {
    final token = await TokenStorage.getToken();
    final res =
        await _api.get('/er/nurse/patient/$sessionId/messages', token: token);
    final list = (res['messages'] as List<dynamic>?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> saveNurseNotes(
    String sessionId,
    String notes, {
    bool requiresReview = false,
  }) async {
    final token = await TokenStorage.getToken();
    await _api.put(
      '/er/nurse/patient/$sessionId/notes',
      {'notes': notes, 'requiresReview': requiresReview},
      token: token,
    );
  }

  Future<void> callPatientToDesk(String sessionId) async {
    final token = await TokenStorage.getToken();
    await _api.post('/er/nurse/patient/$sessionId/call', {}, token: token);
  }

  Future<void> markSeen(String sessionId) async {
    final token = await TokenStorage.getToken();
    await _api.post('/er/nurse/patient/$sessionId/seen', {}, token: token);
  }

  Future<void> dischargePatient(String sessionId) async {
    final token = await TokenStorage.getToken();
    await _api.post('/er/nurse/patient/$sessionId/discharge', {}, token: token);
  }

  Future<void> triggerWatcherCheckin(String sessionId) async {
    final token = await TokenStorage.getToken();
    await _api.post(
        '/er/nurse/watcher/trigger', {'sessionId': sessionId},
        token: token);
  }

  Future<Map<String, dynamic>> reviewAlert({
    required String alertId,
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

  Future<String> getShiftHandover() async {
    final token = await TokenStorage.getToken();
    final res = await _api.get('/er/nurse/handover', token: token);
    return (res['summary'] ?? 'No summary available').toString();
  }

  Future<String> translateText(String text, String targetLang) async {
    final token = await TokenStorage.getToken();
    final res = await _api.post(
      '/er/nurse/translate',
      {'text': text, 'targetLang': targetLang},
      token: token,
    );
    return (res['translatedText'] ?? text).toString();
  }
}
