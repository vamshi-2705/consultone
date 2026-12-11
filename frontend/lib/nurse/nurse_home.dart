import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/navigation/consultone_shell.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/er_monitoring/er_api_service.dart';
import 'package:frontend/features/family_care/family_care_api_service.dart';
import 'package:frontend/features/post_discharge/discharge_api_service.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class NurseHome extends ConsumerStatefulWidget {
  const NurseHome({super.key});

  @override
  ConsumerState<NurseHome> createState() => _NurseHomeState();
}

class _NurseHomeState extends ConsumerState<NurseHome> {
  final ApiService _api = ApiService();
  final ErApiService _erApi = ErApiService();
  final FamilyCareApiService _familyApi = FamilyCareApiService();
  final DischargeApiService _dischargeApi = DischargeApiService();

  Map<String, dynamic>? _nurse;
  Map<String, dynamic> _erStats = {};
  List<Map<String, dynamic>> _erAlerts = [];
  List<Map<String, dynamic>> _erPatients = [];
  int _familyUnread = 0;
  int _dischargeEscalations = 0;

  bool _loading = true;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _initNurseDashboard();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) _loadDashboard(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _initNurseDashboard() async {
    await _loadDashboard();
    await _registerFcmToken();
  }

  Future<void> _loadDashboard({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) {
        throw Exception('Not authenticated');
      }

      final profileFuture = _api.get('/nurse/profile', token: token);
      final erFuture = _erApi.getDashboard().catchError((_) => <String, dynamic>{});
      final threadsFuture = _familyApi.getNurseThreads().catchError((_) => <Map<String, dynamic>>[]);
      final dischargeFuture = _dischargeApi.getStaffEscalations().catchError((_) => <String, dynamic>{});

      final results = await Future.wait([
        profileFuture,
        erFuture,
        threadsFuture,
        dischargeFuture,
      ]);

      if (!mounted) return;
      final profileRes = results[0] as Map<String, dynamic>;
      final erRes = results[1] as Map<String, dynamic>;
      final threads = results[2] as List<Map<String, dynamic>>;
      final dischargeRes = results[3] as Map<String, dynamic>;

      final unreadSum = threads.fold<int>(
        0,
        (acc, t) => acc + ((t['unreadCount'] as num?)?.toInt() ?? 0),
      );
      final escList = List<dynamic>.from(dischargeRes['escalations'] ?? []);
      final pendingDischarge = escList
          .where((e) =>
              e is Map &&
              (e['escalation_status'] == 'pending_staff_review' ||
                  e['escalation_triggered'] == true))
          .length;

      setState(() {
        _nurse = profileRes['nurse'] as Map<String, dynamic>?;
        _erStats = Map<String, dynamic>.from(erRes['stats'] as Map? ?? {});
        _erAlerts = (erRes['alerts'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _erPatients = (erRes['patients'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _familyUnread = unreadSum;
        _dischargeEscalations = pendingDischarge;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Future<void> _registerFcmToken() async {
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) return;
      final fcm = await FirebaseMessaging.instance.getToken();
      if (fcm == null || fcm.isEmpty) return;
      await _api.post('/nurse/fcm', {'fcmToken': fcm}, token: token);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final nurseName = (_nurse?['name'] ?? 'Nurse').toString();
    final hospital = _nurse?['hospital_id'];
    final hospitalName = hospital is Map
        ? (hospital['name'] ?? 'ConsultOne General Hospital').toString()
        : 'ConsultOne General Hospital';
    final pendingAlertsCount = (_erStats['pendingAlerts'] as num?)?.toInt() ?? 0;

    return ConsultOneShell(
      activeRoute: AppRoutes.dashboard,
      role: 'nurse',
      pageTitle: 'Nurse Station',
      userName: nurseName,
      unreadNotifications: pendingAlertsCount + _familyUnread,
      onNotificationTap: () =>
          Navigator.of(context).pushNamed(AppRoutes.erDashboard),
      headerActions: [
        IconButton(
          tooltip: 'Refresh overview',
          icon: const Icon(
            LucideIcons.refreshCw,
            size: 18,
            color: AppColors.textSecondary,
          ),
          onPressed: _loadDashboard,
        ),
      ],
      child: _loading
          ? ListView(
              padding: const EdgeInsets.all(20),
              children: const [ConsultSkeletonList(count: 4)],
            )
          : _error != null
              ? Center(
                  child: ConsultMaxWidthContainer(
                    maxWidth: 520,
                    child: ConsultErrorState(
                      message: _error!,
                      onRetry: _loadDashboard,
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConsultMaxWidthContainer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildWelcomeCard(nurseName, hospitalName),
                          const SizedBox(height: 20),
                          _buildKpiGrid(),
                          const SizedBox(height: 24),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final wide = constraints.maxWidth >= 900;
                              if (wide) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: _buildLiveMonitoringPreview(),
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      flex: 2,
                                      child: _buildAlertsAndQuickActions(),
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildLiveMonitoringPreview(),
                                  const SizedBox(height: 20),
                                  _buildAlertsAndQuickActions(),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }

  Widget _buildWelcomeCard(String name, String hospitalName) {
    return ConsultCard(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final textCol = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome, $name',
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$hospitalName • Live emergency triage, family desk & recovery follow-ups',
                style: GoogleFonts.manrope(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          );

          final cta = Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.erDashboard),
                icon: const Icon(LucideIcons.heartPulse, size: 16),
                label: const Text('Open ER Queue'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.familyCareDesk),
                icon: const Icon(LucideIcons.users, size: 16),
                label: const Text('Family Desk'),
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [textCol, const SizedBox(height: 14), cta],
            );
          }
          return Row(
            children: [
              Expanded(child: textCol),
              const SizedBox(width: 16),
              cta,
            ],
          );
        },
      ),
    );
  }

  Widget _buildKpiGrid() {
    final waiting = (_erStats['totalWaiting'] ?? 0).toString();
    final alerts = (_erStats['pendingAlerts'] as num?)?.toInt() ?? 0;
    final critical = (_erStats['critical'] ?? 0).toString();

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900 ? 4 : 2;
        return GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 126,
          ),
          children: [
            ConsultStatCard(
              label: 'ER Waiting Queue',
              value: waiting,
              helper: '$critical critical priority',
              icon: LucideIcons.heartPulse,
              accentColor: AppColors.brandPrimary,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.erDashboard),
            ),
            ConsultStatCard(
              label: 'Pending ER Alerts',
              value: '$alerts',
              helper: alerts > 0 ? 'Requires nurse review' : 'All alerts clear',
              icon: LucideIcons.triangleAlert,
              accentColor:
                  alerts > 0 ? AppColors.statusDanger : AppColors.accentTeal,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.erDashboard),
            ),
            ConsultStatCard(
              label: 'Family Unread',
              value: '$_familyUnread',
              helper: 'Family-to-nurse desk',
              icon: LucideIcons.messageSquare,
              accentColor: AppColors.statusWarning,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.familyCareDesk),
            ),
            ConsultStatCard(
              label: 'Post-Discharge',
              value: '$_dischargeEscalations',
              helper: 'Flagged escalations',
              icon: LucideIcons.clipboardCheck,
              accentColor: AppColors.accentSky,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.postDischarge),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLiveMonitoringPreview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Active ER Monitoring Queue',
          actionLabel: 'Open Full ER Desk',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.erDashboard),
        ),
        const SizedBox(height: 10),
        if (_erPatients.isEmpty)
          ConsultEmptyState(
            icon: LucideIcons.heartPulse,
            title: 'No patients waiting in ER',
            message:
                'Walk-in QR check-ins and triaged patients will appear here automatically.',
            actionLabel: 'Open ER Dashboard',
            onAction: () =>
                Navigator.of(context).pushNamed(AppRoutes.erDashboard),
          )
        else
          ..._erPatients.take(5).map((p) {
            final sev = (p['severity'] ?? 'low').toString();
            final name = (p['patient_name'] ?? 'Guest Patient').toString();
            final code = (p['checkInCode'] ?? '').toString();
            final pos = p['queue_position'];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ConsultCard(
                onTap: () =>
                    Navigator.of(context).pushNamed(AppRoutes.erDashboard),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor:
                          AppColors.brandPrimary.withValues(alpha: 0.2),
                      child: Text(
                        pos != null ? '#$pos' : 'ER',
                        style: GoogleFonts.poppins(
                          color: AppColors.accentTeal,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: GoogleFonts.poppins(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            'Code: $code • Score: ${p['priority_score'] ?? 0}',
                            style: GoogleFonts.manrope(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ConsultStatusBadge.fromStatus(sev),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildAlertsAndQuickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Escalation Alerts',
          actionLabel: 'Review',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.erDashboard),
        ),
        const SizedBox(height: 10),
        if (_erAlerts.isEmpty)
          const ConsultCard(
            child: Row(
              children: [
                Icon(
                  LucideIcons.circleCheck,
                  size: 18,
                  color: AppColors.accentTeal,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No pending ER review alerts.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          )
        else
          ..._erAlerts.take(3).map((a) {
            final msg = (a['message'] ?? a['alert_type'] ?? 'Alert').toString();
            final sev = (a['severity'] ?? 'high').toString();
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ConsultCard(
                borderColor: AppColors.statusDanger.withValues(alpha: 0.5),
                onTap: () =>
                    Navigator.of(context).pushNamed(AppRoutes.erDashboard),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.triangleAlert,
                      size: 18,
                      color: AppColors.statusDanger,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            msg,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.manrope(
                              color: AppColors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ConsultStatusBadge.fromStatus(sev),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 18),
        const ConsultSectionHeader(title: 'Quick Operations'),
        const SizedBox(height: 10),
        _quickActionTile(
          icon: LucideIcons.activity,
          title: 'Patient Health Records',
          subtitle: 'Timeline, lab comparison & medical history',
          onTap: () =>
              Navigator.of(context).pushNamed(AppRoutes.healthIntelligence),
        ),
        const SizedBox(height: 8),
        _quickActionTile(
          icon: LucideIcons.clipboardCheck,
          title: 'Post-Discharge Monitor',
          subtitle: 'Check-ins, medication adherence & escalations',
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.postDischarge),
        ),
      ],
    );
  }

  Widget _quickActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ConsultCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.brandPrimary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppColors.accentTeal),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.manrope(
                    color: AppColors.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            LucideIcons.chevronRight,
            size: 16,
            color: AppColors.textMuted,
          ),
        ],
      ),
    );
  }
}
