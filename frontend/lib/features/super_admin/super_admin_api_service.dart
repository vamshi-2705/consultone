import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class SuperAdminApiService {
  final ApiService _api = ApiService();

  Future<String> _requireToken() async {
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Owner Super Admin authentication required');
    }
    return token;
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final res = await _api.post('/super-admin/auth/login', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> getOverview({
    String scope = 'real',
    int days = 14,
  }) async {
    final token = await _requireToken();
    final res = await _api.get(
      '/super-admin/overview?scope=$scope&days=$days',
      token: token,
    );
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> getUsers({
    String type = 'all',
    String scope = 'all',
    String search = '',
  }) async {
    final token = await _requireToken();
    final q = Uri.encodeQueryComponent(search);
    final res = await _api.get(
      '/super-admin/users?type=$type&scope=$scope&search=$q',
      token: token,
    );
    return Map<String, dynamic>.from(res['users'] as Map? ?? {});
  }

  Future<void> setUserActiveStatus({
    required String type,
    required String id,
    required bool isActive,
  }) async {
    final token = await _requireToken();
    await _api.patch(
      '/super-admin/users/$type/$id/status',
      {'isActive': isActive},
      token: token,
    );
  }

  Future<void> verifyDoctor({
    required String doctorId,
    required bool isVerified,
  }) async {
    final token = await _requireToken();
    await _api.post(
      '/super-admin/doctors/$doctorId/verify',
      {'isVerified': isVerified},
      token: token,
    );
  }

  Future<void> updateOperationalAdminPermissions({
    required String adminId,
    required bool canManageAssignments,
    required bool canVerifyDoctors,
    required bool canViewAudit,
  }) async {
    final token = await _requireToken();
    await _api.patch(
      '/super-admin/admins/$adminId/permissions',
      {
        'can_manage_assignments': canManageAssignments,
        'can_verify_doctors': canVerifyDoctors,
        'can_view_audit': canViewAudit,
      },
      token: token,
    );
  }

  Future<List<Map<String, dynamic>>> getUserAudit({
    required String type,
    required String id,
  }) async {
    final token = await _requireToken();
    final res = await _api.get('/super-admin/users/$type/$id/audit', token: token);
    return List<Map<String, dynamic>>.from(
      (res['logs'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
    );
  }

  Future<List<Map<String, dynamic>>> getHospitals() async {
    final token = await _requireToken();
    final res = await _api.get('/super-admin/hospitals', token: token);
    return List<Map<String, dynamic>>.from(
      (res['hospitals'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
    );
  }

  Future<Map<String, dynamic>> createHospital({
    required String name,
    required String city,
    required String code,
  }) async {
    final token = await _requireToken();
    final res = await _api.post(
      '/super-admin/hospitals',
      {'name': name, 'city': city, 'code': code},
      token: token,
    );
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> updateHospital({
    required String hospitalId,
    Map<String, dynamic>? settings,
    List<Map<String, dynamic>>? departments,
    bool? isActive,
  }) async {
    final token = await _requireToken();
    final res = await _api.put(
      '/super-admin/hospitals/$hospitalId',
      {
        if (settings != null) 'settings': settings,
        if (departments != null) 'departments': departments,
        if (isActive != null) 'isActive': isActive,
      },
      token: token,
    );
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> getAssignmentsWorkspace({
    String scope = 'all',
  }) async {
    final token = await _requireToken();
    final res = await _api.get('/super-admin/assignments?scope=$scope', token: token);
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> assignOrOverrideNurse({
    required String patientId,
    required String nurseId,
    required String reason,
    String? department,
    bool confirmOverride = false,
  }) async {
    final token = await _requireToken();
    final res = await _api.post(
      '/super-admin/assignments/assign',
      {
        'patientId': patientId,
        'nurseId': nurseId,
        'reason': reason,
        if (department != null && department.isNotEmpty) 'department': department,
        'isOverride': confirmOverride,
        'confirmOverride': confirmOverride,
      },
      token: token,
    );
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> autoTriggerAssignment({
    required String patientId,
    String department = 'General Care',
  }) async {
    final token = await _requireToken();
    final res = await _api.post(
      '/super-admin/assignments/auto-trigger',
      {'patientId': patientId, 'department': department},
      token: token,
    );
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> updateNurseOperational({
    required String nurseId,
    String? availabilityStatus,
    int? maxPatientCapacity,
    String? department,
    Map<String, dynamic>? shiftSchedule,
    String reason = '',
  }) async {
    final token = await _requireToken();
    final res = await _api.put(
      '/super-admin/nurses/$nurseId/operational',
      {
        if (availabilityStatus != null) 'availabilityStatus': availabilityStatus,
        if (maxPatientCapacity != null) 'maxPatientCapacity': maxPatientCapacity,
        if (department != null && department.isNotEmpty) 'department': department,
        if (shiftSchedule != null) 'shiftSchedule': shiftSchedule,
        'reason': reason,
      },
      token: token,
    );
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> getAiAgents({String scope = 'all'}) async {
    final token = await _requireToken();
    final res = await _api.get('/super-admin/ai-agents?scope=$scope', token: token);
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> getOperations({String scope = 'all'}) async {
    final token = await _requireToken();
    final res = await _api.get('/super-admin/operations?scope=$scope', token: token);
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> getAuditLogs({
    String action = '',
    String role = '',
    String search = '',
  }) async {
    final token = await _requireToken();
    final res = await _api.get(
      '/super-admin/audit?action=${Uri.encodeQueryComponent(action)}&role=${Uri.encodeQueryComponent(role)}&search=${Uri.encodeQueryComponent(search)}',
      token: token,
    );
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> getPlatformSettings() async {
    final token = await _requireToken();
    final res = await _api.get('/super-admin/settings', token: token);
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> updatePlatformSettings({
    required String reason,
    Map<String, dynamic>? assignmentPolicy,
    Map<String, dynamic>? careLoopConfig,
    Map<String, dynamic>? aiConfig,
    Map<String, dynamic>? notificationConfig,
    Map<String, dynamic>? featureFlags,
  }) async {
    final token = await _requireToken();
    final res = await _api.put(
      '/super-admin/settings',
      {
        'confirmed': true,
        'reason': reason,
        if (assignmentPolicy != null) 'assignmentPolicy': assignmentPolicy,
        if (careLoopConfig != null) 'careLoopConfig': careLoopConfig,
        if (aiConfig != null) 'aiConfig': aiConfig,
        if (notificationConfig != null) 'notificationConfig': notificationConfig,
        if (featureFlags != null) 'featureFlags': featureFlags,
      },
      token: token,
    );
    return Map<String, dynamic>.from(res);
  }
}
