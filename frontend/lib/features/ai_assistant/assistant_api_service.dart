import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class AssistantApiService {
  final ApiService _api = ApiService();

  Future<String> _requireToken() async {
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Authentication required. Please log in again.');
    }
    return token;
  }

  Future<Map<String, dynamic>> sendChat({
    String? sessionId,
    required String mode, // 'voice_chat' | 'symptom_intake'
    required String language, // 'te' | 'hi' | 'en'
    required String message,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/assistant/chat',
      {
        if (sessionId != null && sessionId.isNotEmpty) 'sessionId': sessionId,
        'mode': mode,
        'language': language,
        'message': message,
      },
      token: token,
    );
  }

  Future<List<Map<String, dynamic>>> listSessions() async {
    final token = await _requireToken();
    final res = await _api.get('/assistant/sessions', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['sessions'] ?? []);
  }

  Future<Map<String, dynamic>> explainReport({
    String? reportId,
    String rawReportText = '',
    String question = '',
    required String language,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/assistant/explain-report',
      {
        if (reportId != null && reportId.isNotEmpty) 'reportId': reportId,
        if (rawReportText.isNotEmpty) 'rawReportText': rawReportText,
        if (question.isNotEmpty) 'question': question,
        'language': language,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> doctorAssist({
    String? patientId,
    String? sessionId,
    required String prompt,
    String language = 'en',
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/assistant/doctor-assist',
      {
        if (patientId != null && patientId.isNotEmpty) 'patientId': patientId,
        if (sessionId != null && sessionId.isNotEmpty) 'sessionId': sessionId,
        'prompt': prompt,
        'language': language,
      },
      token: token,
    );
  }
}
