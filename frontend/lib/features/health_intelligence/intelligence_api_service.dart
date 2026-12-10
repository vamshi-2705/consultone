import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class IntelligenceApiService {
  final ApiService _api = ApiService();

  Future<String> _requireToken() async {
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Authentication required. Please log in again.');
    }
    return token;
  }

  Future<List<Map<String, dynamic>>> searchPatients({String query = ''}) async {
    final token = await _requireToken();
    final encoded = Uri.encodeQueryComponent(query);
    final res = await _api.get('/intelligence/patients?q=$encoded', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['patients'] ?? []);
  }

  Future<Map<String, dynamic>> getTimeline({String? patientId}) async {
    final token = await _requireToken();
    final path = patientId != null && patientId.isNotEmpty
        ? '/intelligence/timeline/$patientId'
        : '/intelligence/timeline';
    return await _api.get(path, token: token) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getMedicalProfile({String? patientId}) async {
    final token = await _requireToken();
    final path = patientId != null && patientId.isNotEmpty
        ? '/intelligence/profile/$patientId'
        : '/intelligence/profile';
    return await _api.get(path, token: token) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateMedicalProfile(
    Map<String, dynamic> payload, {
    String? patientId,
  }) async {
    final token = await _requireToken();
    final path = patientId != null && patientId.isNotEmpty
        ? '/intelligence/profile/$patientId'
        : '/intelligence/profile';
    return await _api.put(path, payload, token: token);
  }

  Future<Map<String, dynamic>> uploadReport({
    String? patientId,
    String title = '',
    String category = 'lab',
    String language = 'en',
    String rawText = '',
    String? reportDateIso,
    List<int>? fileBytes,
    String? fileName,
  }) async {
    final token = await _requireToken();
    final fields = <String, String>{
      if (patientId != null && patientId.isNotEmpty) 'patientId': patientId,
      if (title.isNotEmpty) 'title': title,
      'category': category,
      'language': language,
      if (rawText.isNotEmpty) 'rawText': rawText,
      if (reportDateIso != null && reportDateIso.isNotEmpty)
        'reportDate': reportDateIso,
    };

    return _api.postForm(
      '/intelligence/reports/upload',
      fields,
      token: token,
      fileBytes: fileBytes,
      fileName: fileName,
      fileFieldName: 'report',
    );
  }

  Future<List<Map<String, dynamic>>> listReports({String? patientId}) async {
    final token = await _requireToken();
    final path = patientId != null && patientId.isNotEmpty
        ? '/intelligence/reports?patientId=$patientId'
        : '/intelligence/reports';
    final res = await _api.get(path, token: token) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['reports'] ?? []);
  }

  Future<void> deleteReport(String reportId) async {
    final token = await _requireToken();
    await _api.delete('/intelligence/reports/$reportId', token: token);
  }

  Future<Map<String, dynamic>> compareReports({
    required List<String> reportIds,
    String? patientId,
    String focusMetric = '',
    String language = 'en',
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/intelligence/reports/compare',
      {
        'reportIds': reportIds,
        if (patientId != null && patientId.isNotEmpty) 'patientId': patientId,
        if (focusMetric.isNotEmpty) 'focusMetric': focusMetric,
        'language': language,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> generateConsultationSummary(
    String consultationId, {
    String language = 'en',
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/intelligence/consultations/$consultationId/summary',
      {'language': language},
      token: token,
    );
  }
}
