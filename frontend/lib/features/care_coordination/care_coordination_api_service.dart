import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class CareCoordinationApiService {
  final ApiService _api = ApiService();

  Future<String> _requireToken() async {
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Authentication required. Please log in again.');
    }
    return token;
  }

  // ─── Assignments & Roster ───────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getNurses() async {
    final token = await _requireToken();
    final res = await _api.get('/care/nurses', token: token) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['nurses'] ?? []);
  }

  Future<List<Map<String, dynamic>>> getDoctors() async {
    final token = await _requireToken();
    final res = await _api.get('/care/doctors', token: token) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['doctors'] ?? []);
  }

  Future<List<Map<String, dynamic>>> getAllPatientsOverview() async {
    final token = await _requireToken();
    final res = await _api.get('/care/patients', token: token) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['patients'] ?? []);
  }

  Future<List<Map<String, dynamic>>> getAssignments({String? status}) async {
    final token = await _requireToken();
    final q = status != null ? '?status=$status' : '';
    final res = await _api.get('/care/assignments$q', token: token) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['assignments'] ?? []);
  }

  Future<Map<String, dynamic>> assignPrimaryNurse({
    required String patientId,
    required String nurseId,
    String reason = '',
    String notes = '',
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/care/assignments',
      {
        'patientId': patientId,
        'nurseId': nurseId,
        'reason': reason,
        'notes': notes,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> getMyNurse({String? patientId}) async {
    final token = await _requireToken();
    final q = patientId != null && patientId.isNotEmpty ? '?patientId=$patientId' : '';
    return await _api.get('/care/my-nurse$q', token: token) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> getMyAssignedPatients() async {
    final token = await _requireToken();
    final res = await _api.get('/care/my-patients', token: token) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['patients'] ?? []);
  }

  // ─── Private 1-to-1 Patient-Nurse Chat ──────────────────────────────────────

  Future<List<Map<String, dynamic>>> getPrivateChatThreads() async {
    final token = await _requireToken();
    final res = await _api.get('/care/chat/threads', token: token) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['threads'] ?? []);
  }

  Future<Map<String, dynamic>> getPrivateMessages(String patientId) async {
    final token = await _requireToken();
    return await _api.get('/care/chat/$patientId/messages', token: token)
        as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> sendPrivateMessage({
    required String patientId,
    required String message,
    bool urgent = false,
    List<int>? fileBytes,
    String? fileName,
    bool saveAsReport = false,
    String? reportTitle,
  }) async {
    final token = await _requireToken();
    if (fileBytes != null && fileBytes.isNotEmpty && fileName != null && fileName.isNotEmpty) {
      return _api.postForm(
        '/care/chat/$patientId/messages',
        {
          'message': message,
          'urgent': urgent ? 'true' : 'false',
          'saveAsReport': saveAsReport ? 'true' : 'false',
          if (reportTitle != null && reportTitle.isNotEmpty) 'reportTitle': reportTitle,
        },
        token: token,
        fileBytes: fileBytes,
        fileName: fileName,
        fileFieldName: 'attachment',
      );
    }
    return _api.post(
      '/care/chat/$patientId/messages',
      {'message': message, 'urgent': urgent},
      token: token,
    );
  }

  // ─── Structured Patient Records ─────────────────────────────────────────────

  Future<Map<String, dynamic>> getPatientRecords(String patientId) async {
    final token = await _requireToken();
    return await _api.get('/care/records/$patientId', token: token)
        as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createNursingRecord({
    required String patientId,
    required String title,
    String recordType = 'observation',
    String category = 'general',
    String notes = '',
    Map<String, num?>? vitals,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/care/records/$patientId',
      {
        'title': title,
        'record_type': recordType,
        'category': category,
        'notes': notes,
        if (vitals != null) 'vitals': vitals,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> updateNursingRecord({
    required String recordId,
    String? title,
    String? notes,
    String? category,
    Map<String, num?>? vitals,
    String changeReason = '',
  }) async {
    final token = await _requireToken();
    return _api.put(
      '/care/records/item/$recordId',
      {
        if (title != null) 'title': title,
        if (notes != null) 'notes': notes,
        if (category != null) 'category': category,
        if (vitals != null) 'vitals': vitals,
        'change_reason': changeReason,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> uploadNursingReport({
    required String patientId,
    required String title,
    String category = 'lab',
    String notes = '',
    String rawText = '',
    List<int>? fileBytes,
    String? fileName,
  }) async {
    final token = await _requireToken();
    return _api.postForm(
      '/care/records/$patientId/upload-report',
      {
        'title': title,
        'category': category,
        'notes': notes,
        'rawText': rawText,
      },
      token: token,
      fileBytes: fileBytes,
      fileName: fileName,
      fileFieldName: 'report',
    );
  }

  // ─── Targeted Nurse-to-Doctor Clinical Handoffs ─────────────────────────────

  Future<Map<String, dynamic>> submitDoctorHandoff({
    required String patientId,
    required String targetDoctorId,
    List<String> attachedReportIds = const [],
    List<String> attachedRecordIds = const [],
    String observationsSummary = '',
    String pendingConcerns = '',
    String handoffSummary = '',
    bool includeAiDraft = false,
  }) async {
    final token = await _requireToken();
    final response = await http
        .post(
          Uri.parse('${ApiService.baseUrl}/handoff/doctor-handoff'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'patientId': patientId,
            'targetDoctorId': targetDoctorId,
            'attachedReportIds': attachedReportIds,
            'attachedRecordIds': attachedRecordIds,
            'observationsSummary': observationsSummary,
            'pendingConcerns': pendingConcerns,
            'handoffSummary': handoffSummary,
            'includeAiDraft': includeAiDraft,
          }),
        )
        .timeout(ApiService.timeout);
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 400) {
      throw Exception(decoded['error']?.toString() ?? 'Failed to submit handoff');
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> getDoctorHandoffInbox() async {
    final token = await _requireToken();
    final res = await _api.get('/handoff/doctor/inbox', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['handoffs'] ?? []);
  }

  Future<List<Map<String, dynamic>>> getNurseSentHandoffs() async {
    final token = await _requireToken();
    final res = await _api.get('/handoff/nurse/sent', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['handoffs'] ?? []);
  }

  Future<Map<String, dynamic>> doctorAcknowledgeHandoff({
    required String handoffId,
    required String clinicianInstructions,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/handoff/$handoffId/doctor-acknowledge',
      {'clinicianInstructions': clinicianInstructions},
      token: token,
    );
  }
}
