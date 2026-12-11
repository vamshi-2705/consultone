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
  final DischargeApiService _dischargeApi = DischargeApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  int _selectedTabIndex = 0; // 0: All, 1: Emergency, 2: Normal
  String _doctorName = 'Doctor';
  bool _casesLoading = false;
  String? _casesError;
  List<Map<String, dynamic>> _allCases = [];
  Map<String, dynamic> _erStats = {};
  List<Map<String, dynamic>> _erAlerts = [];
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
        _dischargeApi.getStaffEscalations().catchError((_) => <String, dynamic>{}),
      ]);

      final normalRaw = results[0] is List ? results[0] as List<dynamic> : [];
      final emergRaw = results[1] is List ? results[1] as List<dynamic> : [];
      final merged = [
        ...normalRaw.whereType<Map<String, dynamic>>(),
        ...emergRaw.whereType<Map<String, dynamic>>(),
      ];
      merged.sort((a, b) {
        final aTime =
            DateTime.tryParse(a['createdAt']?.toString() ?? '') ?? DateTime(2000);
        final bTime =
            DateTime.tryParse(b['createdAt']?.toString() ?? '') ?? DateTime(2000);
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
        _dischargeEscalations = pendingEsc;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _casesError = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _casesLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final emergencyCount =
        _allCases.where((c) => c['type'] == 'emergency').length;
    final erAlertsCount = (_erStats['pendingAlerts'] as num?)?.toInt() ?? 0;

    return ConsultOneShell(
      activeRoute: AppRoutes.dashboard,
      role: 'doctor',
      pageTitle: 'Doctor Dashboard',
      userName: _doctorName,
      unreadNotifications: emergencyCount + erAlertsCount,
      onNotificationTap: () =>
          Navigator.of(context).pushNamed(AppRoutes.erDashboard),
      headerActions: [
        IconButton(
          tooltip: 'Refresh dashboard',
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
                _buildWelcomeCard(),
                const SizedBox(height: 20),
                _buildStatsGrid(),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 960;
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: _buildPendingCasesSection()),
                          const SizedBox(width: 20),
                          Expanded(flex: 2, child: _buildRightColumn()),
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

  Widget _buildWelcomeCard() {
    return ConsultCard(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final greeting = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome back, Dr. $_doctorName',
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Review active patient consultations, clinical timelines, and emergency escalations.',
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
                    Navigator.of(context).pushNamed(AppRoutes.erDashboard),
                icon: const Icon(LucideIcons.heartPulse, size: 16),
                label: const Text('ER Queue'),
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
              label: 'Normal Pending',
              value: '$normalCount',
              helper: 'Awaiting response',
              icon: LucideIcons.stethoscope,
              accentColor: AppColors.accentTeal,
              onTap: () => setState(() => _selectedTabIndex = 2),
            ),
            ConsultStatCard(
              label: 'Emergency Cases',
              value: '$emergCount',
              helper: emergCount > 0 ? 'Urgent attention' : 'None pending',
              icon: LucideIcons.triangleAlert,
              accentColor: emergCount > 0
                  ? AppColors.statusDanger
                  : AppColors.textMuted,
              onTap: () => setState(() => _selectedTabIndex = 1),
            ),
            ConsultStatCard(
              label: 'ER Queue',
              value: '$erWaiting',
              helper: '$erAlerts pending ER alerts',
              icon: LucideIcons.heartPulse,
              accentColor: AppColors.brandPrimary,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.erDashboard),
            ),
            ConsultStatCard(
              label: 'Post-Discharge',
              value: '$_dischargeEscalations',
              helper: 'Escalations to review',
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
          title: 'Pending Consultations',
          actionLabel: 'Case History',
          onAction: () => Navigator.of(context).pushNamed(AppRoutes.history),
        ),
        const SizedBox(height: 10),
        ConsultSearchBar(
          controller: _searchCtrl,
          hintText: 'Search patient name or symptoms...',
          onChanged: (_) => setState(() {}),
          onClear: () => setState(() => _searchCtrl.clear()),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.bgSurface,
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
        const SizedBox(height: 14),
        if (_casesLoading)
          const ConsultSkeletonList(count: 3)
        else if (_casesError != null)
          ConsultErrorState(message: _casesError!, onRetry: _loadDashboard)
        else if (filtered.isEmpty)
          const ConsultEmptyState(
            icon: LucideIcons.inbox,
            title: 'No pending consultations',
            message:
                'New normal and emergency consultation requests will appear here.',
          )
        else
          ...filtered.map(_buildCaseCard),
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
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? AppColors.brandPrimary : Colors.transparent,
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

  Widget _buildCaseCard(Map<String, dynamic> patient) {
    final isEmergency =
        (patient['type'] as String? ?? '').toLowerCase() == 'emergency';
    final consultId = patient['_id'] as String? ?? '';
    final patientName = patient['full_name'] as String? ?? 'Patient';
    final problem = patient['Problem'] as String? ?? 'Consultation';
    final doctorName = (patient['doctor_id'] is Map)
        ? (patient['doctor_id'] as Map)['name'] as String? ?? ''
        : '';
    final doctorSpec = (patient['doctor_id'] is Map)
        ? (patient['doctor_id'] as Map)['speciality'] as String? ?? ''
        : '';
    final dateStr = (patient['createdAt'] ?? '').toString().split('T').first;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ConsultCard(
        borderColor: isEmergency
            ? AppColors.statusDanger.withValues(alpha: 0.45)
            : AppColors.borderSubtle,
        onTap: consultId.isEmpty
            ? null
            : () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PatientConsultationChatScreen(
                      consultationId: consultId,
                      doctorName: doctorName,
                      doctorSpeciality: doctorSpec,
                      isEmergency: isEmergency,
                      isDoctor: true,
                    ),
                  ),
                ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (isEmergency
                        ? AppColors.statusDanger
                        : AppColors.accentTeal)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isEmergency
                    ? LucideIcons.triangleAlert
                    : LucideIcons.stethoscope,
                size: 18,
                color:
                    isEmergency ? AppColors.statusDanger : AppColors.accentTeal,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          patientName,
                          style: GoogleFonts.poppins(
                            color: AppColors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      ConsultStatusBadge.fromStatus(
                        isEmergency ? 'emergency' : 'normal',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    problem,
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
                          color: AppColors.accentTeal,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightColumn() {
    final newsAsync = ref.watch(newsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Monitoring Alerts',
          actionLabel: 'ER Desk',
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
                    'No pending ER alerts right now.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          )
        else
          ..._erAlerts.take(3).map(
                (a) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ConsultCard(
                    borderColor:
                        AppColors.statusDanger.withValues(alpha: 0.45),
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
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        const SizedBox(height: 20),
        const ConsultSectionHeader(title: 'Clinical Workspace'),
        const SizedBox(height: 10),
        _quickTool(
          LucideIcons.activity,
          'Patient Health Intelligence',
          'Timelines, lab comparisons & profiles',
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
                          color: AppColors.accentSky,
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
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.brandPrimary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: AppColors.accentTeal),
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
