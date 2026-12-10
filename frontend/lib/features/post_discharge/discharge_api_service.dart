import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class DischargeApiService {
  final ApiService _api = ApiService();

  Future<String> _requireToken() async {
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Authentication required. Please log in again.');
    }
    return token;
  }

  Future<List<Map<String, dynamic>>> listPlans({String? patientId}) async {
    final token = await _requireToken();
    final path = patientId != null && patientId.isNotEmpty
        ? '/discharge/plans?patientId=$patientId'
        : '/discharge/plans';
    final res = await _api.get(path, token: token) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(res['plans'] ?? []);
  }

  Future<Map<String, dynamic>> getPlanDetail(String planId) async {
    final token = await _requireToken();
    return await _api.get('/discharge/plans/$planId', token: token)
        as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createPlan({
    String? patientId,
    required String diagnosisSummary,
    List<Map<String, dynamic>> medications = const [],
    List<String>? warningSigns,
    int checkInFrequencyHours = 24,
    String? followUpDateIso,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/discharge/plans',
      {
        if (patientId != null && patientId.isNotEmpty) 'patientId': patientId,
        'diagnosis_summary': diagnosisSummary,
        'medications': medications,
        if (warningSigns != null) 'warning_signs': warningSigns,
        'check_in_frequency_hours': checkInFrequencyHours,
        if (followUpDateIso != null) 'follow_up_date': followUpDateIso,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> submitCheckin(
    String planId, {
    required String overallFeeling,
    required int painScore,
    double? temperatureF,
    String reportedChanges = '',
    String medicationAdherence = 'all_taken',
    bool requestEscalation = false,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/discharge/plans/$planId/checkin',
      {
        'overall_feeling': overallFeeling,
        'pain_score': painScore,
        if (temperatureF != null) 'temperature_f': temperatureF,
        'reported_changes': reportedChanges,
        'medication_adherence': medicationAdherence,
        'requestEscalation': requestEscalation,
      },
      token: token,
    );
  }

  Future<Map<String, dynamic>> logMedicationDose(
    String planId, {
    required String medicationName,
    bool taken = true,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/discharge/plans/$planId/medications/log',
      {'medication_name': medicationName, 'taken': taken},
      token: token,
    );
  }

  Future<Map<String, dynamic>> getStaffEscalations() async {
    final token = await _requireToken();
    return await _api.get('/discharge/staff/escalations', token: token)
        as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> handleEscalation(
    String checkinId, {
    required String action,
    String staffNotes = '',
    String? doctorId,
  }) async {
    final token = await _requireToken();
    return _api.post(
      '/discharge/checkins/$checkinId/escalate',
      {
        'action': action,
        if (staffNotes.isNotEmpty) 'staffNotes': staffNotes,
        if (doctorId != null && doctorId.isNotEmpty) 'doctorId': doctorId,
      },
      token: token,
    );
  }

  Future<void> completePlan(String planId) async {
    final token = await _requireToken();
    await _api.put('/discharge/plans/$planId/complete', {}, token: token);
  }
}
