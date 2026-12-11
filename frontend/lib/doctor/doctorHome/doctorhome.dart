import 'dart:async';
import 'dart:developer' as developer;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:frontend/app_route_observer.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/navigation/consultone_shell.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/doctor/services/fcm_api.dart';
import 'package:frontend/features/care_coordination/care_coordination_api_service.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';
import 'package:frontend/features/er_monitoring/er_api_service.dart';
import 'package:frontend/features/post_discharge/discharge_api_service.dart';
import 'package:frontend/firebase_api.dart';
import 'package:frontend/health_news/health_news_provider.dart';
import 'package:frontend/patient/screens/patient_consultation_chat_screen.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class DoctorHome extends ConsumerStatefulWidget {
  const DoctorHome({super.key});

  @override
  ConsumerState<DoctorHome> createState() => _DoctorHomeState();
}

class _DoctorHomeState extends ConsumerState<DoctorHome>
    with RouteAware, WidgetsBindingObserver {
  final ApiService _api = ApiService();
  final ErApiService _erApi = ErApiService();
  final CareLoopApiService _careLoopApi = CareLoopApiService();
  final CareCoordinationApiService _careApi = CareCoordinationApiService();
  final DischargeApiService _dischargeApi = DischargeApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  int _selectedTabIndex = 0; // 0: All, 1: Emergency, 2: Normal
  String _doctorName = 'Doctor';
  bool _casesLoading = false;
  String? _casesError;
  List<Map<String, dynamic>> _allCases = [];
  Map<String, dynamic> _erStats = {};
  List<Map<String, dynamic>> _erAlerts = [];
  List<Map<String, dynamic>> _handoffs = [];
  List<Map<String, dynamic>> _doctorInboxHandoffs = [];
  int _dischargeEscalations = 0;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initDashboard();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) _loadDashboard(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    routeObserver.unsubscribe(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.unsubscribe(this);
    final route = ModalRoute.of(context);
    if (route != null && route is PageRoute) {
      routeObserver.subscribe(this, route);
    }
  }

  @override
  void didPopNext() {
    _loadDashboard();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _loadDashboard();
    }
  }

  Future<void> _initDashboard() async {
    try {
      await FirebaseApi().initNotifications(context);
      final token = await TokenStorage.getToken();
      if (token != null && token.isNotEmpty) {
        final fcmToken = await FirebaseMessaging.instance.getToken();
        if (fcmToken != null && fcmToken.isNotEmpty) {
          await FcmApi.registerToken(fcmToken);
        }
      }
    } catch (e) {
      developer.log('FCM Initialization Failed: $e');
    }
    await _loadDashboard();
  }

  Future<void> _loadDashboard({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) {
      setState(() {
        _casesLoading = true;
        _casesError = null;
      });
    }
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) {
        setState(() {
          _casesError = 'Authentication required. Please log in again.';
          _casesLoading = false;
        });
        return;
      }

      final results = await Future.wait([
        _api.get('/doctor/cases/normal', token: token),
        _api.get('/doctor/cases/emergency', token: token),
        _api.get('/doctor/profile', token: token).catchError((_) => {}),
        _erApi.getDashboard().catchError((_) => <String, dynamic>{}),
        _dischargeApi
            .getStaffEscalations()
            .catchError((_) => <String, dynamic>{}),
        _careLoopApi
            .getHandoffs()
            .catchError((_) => <Map<String, dynamic>>[]),
        _careApi
            .getDoctorHandoffInbox()
            .catchError((_) => <Map<String, dynamic>>[]),
      ]);

      final normalRaw = results[0] is List ? results[0] as List<dynamic> : [];
      final emergRaw = results[1] is List ? results[1] as List<dynamic> : [];
      final merged = [
        ...normalRaw.whereType<Map<String, dynamic>>(),
        ...emergRaw.whereType<Map<String, dynamic>>(),
      ];
      merged.sort((a, b) {
        final aTime =
            DateTime.tryParse(a['createdAt']?.toString() ?? '') ??
                DateTime(2000);
        final bTime =
            DateTime.tryParse(b['createdAt']?.toString() ?? '') ??
                DateTime(2000);
        return bTime.compareTo(aTime);
      });

      final profileMap = results[2] is Map ? results[2] as Map : {};
      final docInfo = profileMap['doctor'] is Map
          ? profileMap['doctor'] as Map
          : profileMap['fullDoctorInfo'] is Map
              ? profileMap['fullDoctorInfo'] as Map
              : profileMap;
      final erRes = results[3] as Map<String, dynamic>;
      final disRes = results[4] as Map<String, dynamic>;
      final handoffs = results[5] as List<Map<String, dynamic>>;
      final inboxHandoffs = results[6] as List<Map<String, dynamic>>;
      final escList = List<dynamic>.from(disRes['escalations'] ?? []);
      final pendingEsc = escList
          .where((e) =>
              e is Map &&
              (e['escalation_status'] == 'pending_staff_review' ||
                  e['escalation_triggered'] == true))
          .length;

      if (!mounted) return;
      setState(() {
        _allCases = merged;
        if ((docInfo['name'] ?? '').toString().trim().isNotEmpty) {
          _doctorName = docInfo['name'].toString().trim();
        }
        _erStats = Map<String, dynamic>.from(erRes['stats'] as Map? ?? {});
        _erAlerts = (erRes['alerts'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _handoffs = handoffs;
        _doctorInboxHandoffs = inboxHandoffs;
        _dischargeEscalations = pendingEsc;
      });
    } catch (e) {
      if (mounted) {
        setState(
            () => _casesError = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _casesLoading = false);
    }
  }

  String _formattedDoctorHeading() {
    final trimmed = _doctorName.trim();
    if (RegExp(r'^dr\.?\s', caseSensitive: false).hasMatch(trimmed)) {
      return 'Welcome back, $trimmed';
    }
    return 'Welcome back, Dr. $trimmed';
  }

  void _openConsultationChat(Map<String, dynamic> patient) {
    final isEmergency =
        (patient['type'] as String? ?? '').toLowerCase() == 'emergency';
    final consultId = patient['_id'] as String? ?? '';
    if (consultId.isEmpty) return;

    final doctorName = (patient['doctor_id'] is Map)
        ? (patient['doctor_id'] as Map)['name'] as String? ?? ''
        : '';
    final doctorSpec = (patient['doctor_id'] is Map)
        ? (patient['doctor_id'] as Map)['speciality'] as String? ?? ''
        : '';

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PatientConsultationChatScreen(
          consultationId: consultId,
          doctorName: doctorName,
          doctorSpeciality: doctorSpec,
          isEmergency: isEmergency,
          isDoctor: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final emergencyCount =
        _allCases.where((c) => c['type'] == 'emergency').length;
    final erAlertsCount = (_erStats['pendingAlerts'] as num?)?.toInt() ?? 0;

    return ConsultOneShell(
      activeRoute: AppRoutes.dashboard,
      role: 'doctor',
      pageTitle: 'Doctor Clinical Workspace',
      userName: _doctorName,
      unreadNotifications: emergencyCount + erAlertsCount,
      onNotificationTap: () =>
          Navigator.of(context).pushNamed(AppRoutes.erDashboard),
      headerActions: [
        IconButton(
          tooltip: 'Refresh workspace',
          icon: const Icon(
            LucideIcons.refreshCw,
            size: 18,
            color: AppColors.textSecondary,
          ),
          onPressed: _loadDashboard,
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.brandPrimary,
        foregroundColor: Colors.white,
        onPressed: () =>
            Navigator.of(context).pushNamed(AppRoutes.doctorCopilot),
        icon: const Icon(LucideIcons.sparkles, size: 18),
        label: const Text('AI Copilot'),
      ),
      child: RefreshIndicator(
        onRefresh: _loadDashboard,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConsultMaxWidthContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildWorkspaceHeader(),
                if (emergencyCount > 0 || erAlertsCount > 0) ...[
                  const SizedBox(height: 14),
                  ConsultInlineAlert(
                    title: 'Priority Clinical Attention Required',
                    message:
                        '$emergencyCount emergency consultation(s) and $erAlertsCount ER escalation alert(s) awaiting review.',
                    severity: ConsultAlertSeverity.error,
                    trailing: TextButton(
                      onPressed: () => setState(() => _selectedTabIndex = 1),
                      child: const Text('Filter Emergency'),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                _buildStatsGrid(),
                const SizedBox(height: 22),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 960;
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 7, child: _buildPendingCasesSection()),
                          const SizedBox(width: 20),
                          Expanded(flex: 4, child: _buildRightColumn()),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPendingCasesSection(),
                        const SizedBox(height: 24),
                        _buildRightColumn(),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 72),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspaceHeader() {
    return ConsultCard(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          final greeting = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ConsultStatusBadge(
                label: 'CLINICAL REVIEW DESK',
                color: AppColors.brandNavy,
                icon: LucideIcons.stethoscope,
              ),
              const SizedBox(height: 10),
              Text(
                _formattedDoctorHeading(),
                style: GoogleFonts.poppins(
                  fontSize: 20.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Review active patient consultations, clinical timelines, shift handoffs, and emergency escalations.',
                style: GoogleFonts.manrope(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          );

          final actions = Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.doctorCopilot),
                icon: const Icon(LucideIcons.sparkles, size: 16),
                label: const Text('Clinical Copilot'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.clinicalHandoff),
                icon: const Icon(LucideIcons.arrowLeftRight, size: 16),
                label: const Text('Handoffs'),
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [greeting, const SizedBox(height: 14), actions],
            );
          }
          return Row(
            children: [
              Expanded(child: greeting),
              const SizedBox(width: 16),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatsGrid() {
    final normalCount = _allCases.where((c) => c['type'] == 'normal').length;
    final emergCount = _allCases.where((c) => c['type'] == 'emergency').length;
    final erWaiting = (_erStats['totalWaiting'] as num?)?.toInt() ?? 0;
    final erAlerts = (_erStats['pendingAlerts'] as num?)?.toInt() ?? 0;
    final pendingHandoffs =
        _handoffs.where((h) => h['status'] != 'acknowledged').length;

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
            mainAxisExtent: 112,
          ),
          children: [
            ConsultStatCard(
              label: 'Normal Consultations',
              value: '$normalCount',
              helper: 'Awaiting response',
              icon: LucideIcons.stethoscope,
              accentColor: AppColors.brandPrimary,
              onTap: () => setState(() => _selectedTabIndex = 2),
            ),
            ConsultStatCard(
              label: 'Emergency Cases',
              value: '$emergCount',
              helper: emergCount > 0 ? 'Urgent attention' : 'None pending',
              icon: LucideIcons.triangleAlert,
              accentColor: emergCount > 0
                  ? AppColors.statusDanger
                  : AppColors.statusSuccess,
              onTap: () => setState(() => _selectedTabIndex = 1),
            ),
            ConsultStatCard(
              label: 'ER Escalations',
              value: '$erWaiting',
              helper: '$erAlerts pending ER alerts',
              icon: LucideIcons.heartPulse,
              accentColor: AppColors.statusWarning,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.erDashboard),
            ),
            ConsultStatCard(
              label: 'Handoffs & Follow-Up',
              value: '${pendingHandoffs + _dischargeEscalations}',
              helper:
                  '$pendingHandoffs handoffs • $_dischargeEscalations discharge',
              icon: LucideIcons.clipboardCheck,
              accentColor: AppColors.statusInfo,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.clinicalHandoff),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPendingCasesSection() {
    final query = _searchCtrl.text.trim().toLowerCase();
    var filtered = _selectedTabIndex == 1
        ? _allCases.where((p) => p['type'] == 'emergency').toList()
        : _selectedTabIndex == 2
            ? _allCases.where((p) => p['type'] == 'normal').toList()
            : _allCases;

    if (query.isNotEmpty) {
      filtered = filtered.where((p) {
        final name = (p['full_name'] ?? '').toString().toLowerCase();
        final prob = (p['Problem'] ?? '').toString().toLowerCase();
        return name.contains(query) || prob.contains(query);
      }).toList();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Active Consultation Queue (${filtered.length})',
          actionLabel: 'Resolved History',
          onAction: () => Navigator.of(context).pushNamed(AppRoutes.history),
        ),
        const SizedBox(height: 10),
        ConsultCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              ConsultSearchBar(
                controller: _searchCtrl,
                hintText: 'Search patient name or clinical concern...',
                onChanged: (_) => setState(() {}),
                onClear: () => setState(() => _searchCtrl.clear()),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.bgSurfaceElevated,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Row(
                  children: [
                    _tabPill('All (${_allCases.length})', 0),
                    _tabPill(
                      'Emergency (${_allCases.where((c) => c['type'] == 'emergency').length})',
                      1,
                    ),
                    _tabPill(
                      'Normal (${_allCases.where((c) => c['type'] == 'normal').length})',
                      2,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_casesLoading)
          const ConsultSkeletonList(count: 3)
        else if (_casesError != null)
          ConsultErrorState(message: _casesError!, onRetry: _loadDashboard)
        else
          ConsultDataTable<Map<String, dynamic>>(
            rows: filtered,
            emptyIcon: LucideIcons.inbox,
            emptyTitle: 'No pending consultations',
            emptyMessage:
                'New normal and emergency consultation requests will appear here.',
            onRowTap: _openConsultationChat,
            columns: [
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Patient',
                flex: 3,
                cellBuilder: (_, p) => Text(
                  (p['full_name'] ?? 'Patient').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Clinical Concern',
                flex: 4,
                cellBuilder: (_, p) => Text(
                  (p['Problem'] ?? 'Consultation').toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.manrope(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Priority',
                flex: 2,
                cellBuilder: (_, p) {
                  final isEmerg =
                      (p['type'] as String? ?? '').toLowerCase() ==
                          'emergency';
                  return ConsultStatusBadge.fromStatus(
                    isEmerg ? 'emergency' : 'normal',
                  );
                },
              ),
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Date',
                flex: 2,
                cellBuilder: (_, p) => Text(
                  (p['createdAt'] ?? '').toString().split('T').first,
                  style: GoogleFonts.manrope(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Action',
                flex: 2,
                alignment: Alignment.centerRight,
                cellBuilder: (_, p) => TextButton(
                  onPressed: () => _openConsultationChat(p),
                  child: const Text('Review →'),
                ),
              ),
            ],
            mobileRowBuilder: (_, p) {
              final isEmerg =
                  (p['type'] as String? ?? '').toLowerCase() == 'emergency';
              final dateStr =
                  (p['createdAt'] ?? '').toString().split('T').first;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          (p['full_name'] ?? 'Patient').toString(),
                          style: GoogleFonts.poppins(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      ConsultStatusBadge.fromStatus(
                        isEmerg ? 'emergency' : 'normal',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    (p['Problem'] ?? 'Consultation').toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.manrope(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        dateStr,
                        style: GoogleFonts.manrope(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                      Text(
                        'Review Case →',
                        style: GoogleFonts.manrope(
                          color: AppColors.brandPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _tabPill(String label, int index) {
    final active = _selectedTabIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedTabIndex = index),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppColors.navBackground : Colors.transparent,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.manrope(
                color: active ? Colors.white : AppColors.textSecondary,
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRightColumn() {
    final newsAsync = ref.watch(newsProvider);
    final pendingInbox = _doctorInboxHandoffs
        .where((h) => h['status'] != 'acknowledged')
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Nurse Handoffs (${_doctorInboxHandoffs.length})',
          actionLabel: 'Open Inbox',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.doctorHandoffsInbox),
        ),
        const SizedBox(height: 10),
        if (_doctorInboxHandoffs.isEmpty)
          ConsultCard(
            padding: const EdgeInsets.all(14),
            onTap: () =>
                Navigator.of(context).pushNamed(AppRoutes.doctorHandoffsInbox),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.inbox,
                  size: 17,
                  color: AppColors.brandPrimary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No nurse-to-doctor handoffs received yet.',
                    style: GoogleFonts.manrope(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (final h in _doctorInboxHandoffs.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ConsultCard(
                padding: const EdgeInsets.all(12),
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.doctorHandoffsInbox),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            h['patient_id'] is Map
                                ? (h['patient_id']['name'] ?? 'Patient').toString()
                                : 'Patient',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        ConsultStatusBadge.fromStatus(
                          h['status']?.toString() ?? 'submitted',
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'From ${h['from_nurse_name'] ?? 'Nurse'} • ${pendingInbox.length} awaiting ack',
                      style: GoogleFonts.manrope(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 18),
        ConsultSectionHeader(
          title: 'Shift Handoffs (${_handoffs.length})',
          actionLabel: 'Verify',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.clinicalHandoff),
        ),
        const SizedBox(height: 10),
        if (_handoffs.isEmpty)
          ConsultCard(
            padding: const EdgeInsets.all(14),
            onTap: () =>
                Navigator.of(context).pushNamed(AppRoutes.clinicalHandoff),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.arrowLeftRight,
                  size: 17,
                  color: AppColors.brandPrimary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No shift handoffs generated yet. Tap to prepare or verify.',
                    style: GoogleFonts.manrope(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ..._handoffs.take(3).map((h) {
            final label = (h['shift_label'] ?? 'Shift Handover').toString();
            final dept = (h['department'] ?? 'Hospital-Wide').toString();
            final status = (h['status'] ?? 'generated').toString();
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ConsultCard(
                padding: const EdgeInsets.all(13),
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.clinicalHandoff),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: GoogleFonts.poppins(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            dept,
                            style: GoogleFonts.manrope(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ConsultStatusBadge.fromStatus(status),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 20),
        ConsultSectionHeader(
          title: 'Monitoring Alerts',
          actionLabel: 'ER Desk',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.erDashboard),
        ),
        const SizedBox(height: 10),
        if (_erAlerts.isEmpty)
          const ConsultInlineAlert(
            message: 'No pending ER monitoring alerts.',
            severity: ConsultAlertSeverity.success,
          )
        else
          ..._erAlerts.take(3).map(
                (a) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ConsultCard(
                    borderColor:
                        AppColors.statusDanger.withValues(alpha: 0.35),
                    onTap: () => Navigator.of(context)
                        .pushNamed(AppRoutes.erDashboard),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.triangleAlert,
                          size: 17,
                          color: AppColors.statusDanger,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            (a['message'] ?? 'ER Alert').toString(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.manrope(
                              color: AppColors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        const SizedBox(height: 20),
        const ConsultSectionHeader(title: 'Clinical Workspace Tools'),
        const SizedBox(height: 10),
        _quickTool(
          LucideIcons.activity,
          'Patient Health Intelligence',
          'Timelines, observations & lab comparisons',
          () => Navigator.of(context).pushNamed(AppRoutes.healthIntelligence),
        ),
        const SizedBox(height: 8),
        _quickTool(
          LucideIcons.fileSearch,
          'AI Report Analyzer',
          'Extract clinical data from PDFs/images',
          () => Navigator.of(context).pushNamed(AppRoutes.reportAnalyzer),
        ),
        const SizedBox(height: 8),
        _quickTool(
          LucideIcons.clipboardCheck,
          'Post-Discharge Monitor',
          'Follow-up check-ins & escalations',
          () => Navigator.of(context).pushNamed(AppRoutes.postDischarge),
        ),
        const SizedBox(height: 20),
        const ConsultSectionHeader(title: 'Medical Briefings'),
        const SizedBox(height: 10),
        newsAsync.when(
          loading: () => const ConsultSkeletonList(count: 2, itemHeight: 68),
          error: (_, __) => const ConsultCard(
            child: Text(
              'Health news feed temporarily unavailable.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
            ),
          ),
          data: (articles) {
            if (articles.isEmpty) {
              return const ConsultCard(
                child: Text(
                  'No health news available right now.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                ),
              );
            }
            return Column(
              children: articles.take(3).map((n) {
                final title = (n['title'] ?? '').toString();
                final url = (n['url'] ?? '').toString();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ConsultCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () async {
                      if (url.startsWith('http')) {
                        await launchUrl(
                          Uri.parse(url),
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.newspaper,
                          size: 16,
                          color: AppColors.statusInfo,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.manrope(
                              color: AppColors.textPrimary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _quickTool(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    return ConsultCard(
      padding: const EdgeInsets.all(13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.accentTeal.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Icon(icon, size: 17, color: AppColors.brandPrimary),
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
