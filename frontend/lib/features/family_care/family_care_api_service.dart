import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class FamilyCareApiService {
  final ApiService _api = ApiService();

  Future<String> _requireToken() async {
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Authentication required. Please log in again.');
    }
    return token;
  }

  Future<Map<String, dynamic>> getAccessOverview() async {
    final token = await _requireToken();
    return await _api.get('/family/access', token: token)
        as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createInvite({
    required String caregiverName,
    String caregiverPhone = '',
    String caregiverEmail = '',
    String relation = 'Family',
    Map<String, bool>? permissions,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/family/invites',
      {
        'caregiver_name': caregiverName,
        'caregiver_phone': caregiverPhone,
        'caregiver_email': caregiverEmail,
        'relation': relation,
        if (permissions != null) 'permissions': permissions,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> acceptInvite(String inviteCode) async {
    final token = await _requireToken();
    return _api.post(
      '/family/invites/accept',
      {'inviteCode': inviteCode},
      token: token,
    );
  }

  Future<Map<String, dynamic>> updateLink(
    String linkId, {
    String? status,
    Map<String, bool>? permissions,
  }) async {
    final token = await _requireToken();
    return _api.put(
      '/family/access/$linkId',
      {
        if (status != null) 'status': status,
        if (permissions != null) 'permissions': permissions,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> getPatientStatus(String patientId) async {
    final token = await _requireToken();
    return await _api.get('/family/patient/$patientId/status', token: token)
        as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> getNotifications() async {
    final token = await _requireToken();
    final res = await _api.get('/family/notifications', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['notifications'] ?? []);
  }

  Future<void> markNotificationRead(String id) async {
    final token = await _requireToken();
    await _api.put('/family/notifications/$id/read', {}, token: token);
  }

  Future<Map<String, dynamic>> sendStatusUpdate({
    required String patientId,
    required String title,
    required String body,
    String category = 'general',
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/family/patient/$patientId/notify',
      {'title': title, 'body': body, 'category': category},
      token: token,
    );
  }

  Future<List<Map<String, dynamic>>> getNurseThreads() async {
    final token = await _requireToken();
    final res = await _api.get('/family/nurse/threads', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['threads'] ?? []);
  }

  Future<List<Map<String, dynamic>>> getMessages(String patientId) async {
    final token = await _requireToken();
    final res = await _api.get('/family/messages/$patientId', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['messages'] ?? []);
  }

  Future<Map<String, dynamic>> sendMessage({
    required String patientId,
    required String message,
    bool urgent = false,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/family/messages/$patientId',
      {'message': message, 'urgent': urgent},
      token: token,
    );
  }

  Future<List<Map<String, dynamic>>> getReminders(String patientId) async {
    final token = await _requireToken();
    final res = await _api.get('/family/reminders/$patientId', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['reminders'] ?? []);
  }

  Future<Map<String, dynamic>> createReminder({
    required String patientId,
    required String title,
    String notes = '',
    String reminderType = 'follow_up',
    required String dueAtIso,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/family/reminders',
      {
        'patientId': patientId,
        'title': title,
        'notes': notes,
        'reminder_type': reminderType,
        'due_at': dueAtIso,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> updateReminderStatus(
    String reminderId,
    String status,
  ) async {
    final token = await _requireToken();
    return _api.put(
      '/family/reminders/$reminderId',
      {'status': status},
      token: token,
    );
  }

  Future<void> deleteReminder(String reminderId) async {
    final token = await _requireToken();
    await _api.delete('/family/reminders/$reminderId', token: token);
  }
}
