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

  Future<Map<String, dynamic>> validateInvite({
    String? token,
    String? code,
  }) async {
    final query = (token != null && token.trim().isNotEmpty)
        ? 'token=${Uri.encodeQueryComponent(token.trim())}'
        : 'code=${Uri.encodeQueryComponent((code ?? '').trim())}';
    return await _api.get('/family/invites/validate?$query')
        as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> registerFromInvite({
    String? token,
    String? inviteCode,
    required String email,
    required String name,
    required String password,
    String phoneNo = '',
  }) async {
    return _api.post('/family/auth/register-invite', {
      if (token != null && token.trim().isNotEmpty) 'token': token.trim(),
      if (inviteCode != null && inviteCode.trim().isNotEmpty)
        'inviteCode': inviteCode.trim(),
      'email': email.trim().toLowerCase(),
      'name': name.trim(),
      'password': password,
      'phoneNo': phoneNo.trim(),
    });
  }

  Future<Map<String, dynamic>> loginFamily({
    required String email,
    required String password,
  }) async {
    return _api.post('/family/auth/login', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
  }

  Future<List<Map<String, dynamic>>> getPendingInvitesForMe() async {
    final token = await _requireToken();
    final res = await _api.get('/family/invites/pending-for-me', token: token)
        as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['pendingInvites'] ?? []);
  }

  Future<Map<String, dynamic>> getFamilyDashboard({String? patientId}) async {
    final token = await _requireToken();
    final path = (patientId != null && patientId.isNotEmpty)
        ? '/family/dashboard/$patientId'
        : '/family/dashboard';
    return await _api.get(path, token: token) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getAccessOverview() async {
    final token = await _requireToken();
    return await _api.get('/family/access', token: token)
        as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createInvite({
    required String caregiverName,
    String caregiverPhone = '',
    required String caregiverEmail,
    String relation = 'Family',
    Map<String, bool>? permissions,
    bool explicitConsent = true,
    int ttlHours = 48,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/family/invites',
      {
        'caregiver_name': caregiverName,
        'caregiver_phone': caregiverPhone,
        'caregiver_email': caregiverEmail.trim().toLowerCase(),
        'relation': relation,
        'explicitConsent': explicitConsent,
        'ttlHours': ttlHours,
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

  Future<Map<String, dynamic>> acceptInviteByToken(String inviteToken) async {
    final token = await _requireToken();
    return _api.post(
      '/family/invites/accept',
      {'token': inviteToken},
      token: token,
    );
  }

  Future<Map<String, dynamic>> updateLink(
    String linkId, {
    String? status,
    bool? patientApproved,
    Map<String, bool>? permissions,
  }) async {
    final token = await _requireToken();
    return _api.put(
      '/family/access/$linkId',
      {
        if (status != null) 'status': status,
        if (patientApproved != null) 'patient_approved': patientApproved,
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
    String id,
    String status,
  ) {
    return updateReminder(id, status: status);
  }

  Future<Map<String, dynamic>> updateReminder(
    String id, {
    String? status,
    String? title,
    String? notes,
  }) async {
    final token = await _requireToken();
    return _api.put(
      '/family/reminders/$id',
      {
        if (status != null) 'status': status,
        if (title != null) 'title': title,
        if (notes != null) 'notes': notes,
      },
      token: token,
    );
  }

  Future<void> deleteReminder(String id) async {
    final token = await _requireToken();
    await _api.delete('/family/reminders/$id', token: token);
  }
}
