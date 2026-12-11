import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/navigation/consultone_shell.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';

class HospitalAdminDashboardScreen extends StatefulWidget {
  final bool embedded;
  final int initialSection; // 0: Analytics Overview, 1: Doctors, 2: Audit Logs
  const HospitalAdminDashboardScreen({
    super.key,
    this.embedded = false,
    this.initialSection = 0,
  });

  @override
  State<HospitalAdminDashboardScreen> createState() =>
      _HospitalAdminDashboardScreenState();
}

class _HospitalAdminDashboardScreenState
    extends State<HospitalAdminDashboardScreen> {
  final CareLoopApiService _api = CareLoopApiService();
  bool _loading = true;
  String? _error;

  Map<String, dynamic> _analytics = {};
  List<Map<String, dynamic>> _unverifiedDoctors = [];
  List<Map<String, dynamic>> _auditLogs = [];
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        _api.getAdminAnalytics(),
        _api.getUnverifiedDoctors(),
        _api.getAuditLogs(),
      ]);
      if (!mounted) return;
      setState(() {
        _analytics = results[0] as Map<String, dynamic>;
        _unverifiedDoctors = results[1] as List<Map<String, dynamic>>;
        _auditLogs = results[2] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _verifyDoc(String doctorId, String name) async {
    try {
      await _api.verifyDoctor(doctorId);
      if (!mounted) return;
      ConsultToast.show(context, 'Verified $name');
      _load();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = _analytics['overview'] is Map
        ? _analytics['overview'] as Map
        : const {};
    final alerts = _analytics['alerts'] is Map
        ? _analytics['alerts'] as Map
        : const {};
    final tasks = _analytics['tasks'] is Map
        ? _analytics['tasks'] as Map
        : const {};
    final journey = _analytics['patientJourney'] is Map
        ? _analytics['patientJourney'] as Map
        : const {};
    final depts = ((_analytics['departmentWorkload'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final staff = ((_analytics['staffWorkload'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final body = ConsultMaxWidthContainer(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: _loading
          ? const ConsultSkeletonList(count: 5)
          : _error != null
              ? ConsultErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    children: [
                      ConsultPageHeader(
                        breadcrumbs: const [
                          'ConsultOne AI',
                          'Hospital Admin',
                          'Hospital Intelligence',
                        ],
                        title: widget.initialSection == 1
                            ? 'Clinician Verification Queue'
                            : widget.initialSection == 2
                                ? 'Hospital Security Audit Trail'
                                : 'Hospital Intelligence & Operations',
                        subtitle:
                            'Live operational metrics computed directly from MongoDB patient, ER, CareLoop, and discharge records.',
                        primaryAction: ElevatedButton.icon(
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.careloopOps),
                          icon: const Icon(LucideIcons.gitBranch, size: 15),
                          label: const Text('CareLoop Rules'),
                        ),
                        secondaryActions: [
                          if (_analytics['isDemo'] == true)
                            OutlinedButton.icon(
                              onPressed: () async {
                                await _api.resetDemoEnvironment();
                                if (!mounted) return;
                                ConsultToast.show(context, 'Demo environment reset');
                                _load();
                              },
                              icon: const Icon(LucideIcons.rotateCcw, size: 15),
                              label: const Text('Reset Demo'),
                            ),
                          OutlinedButton.icon(
                            onPressed: _load,
                            icon: const Icon(LucideIcons.refreshCw, size: 15),
                            label: const Text('Refresh'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      if (widget.initialSection == 0) ...[
                        LayoutBuilder(
                          builder: (ctx, c) {
                            final cols = c.maxWidth >= 900 ? 4 : 2;
                            return GridView(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                mainAxisExtent: 126,
                              ),
                              children: [
                                ConsultStatCard(
                                  label: 'Check-In to Review',
                                  value:
                                      '${overview['avgCheckinToReviewMinutes'] ?? 0}m',
                                  helper: 'Avg ER wait-to-care',
                                  icon: LucideIcons.timer,
                                  accentColor: AppColors.accentTeal,
                                ),
                                ConsultStatCard(
                                  label: 'Active / SLA Alerts',
                                  value: '${alerts['activeUnresolved'] ?? 0}',
                                  helper:
                                      'Avg Ack: ${alerts['avgAcknowledgementMinutes'] ?? 0}m',
                                  icon: LucideIcons.triangleAlert,
                                  accentColor:
                                      ((alerts['activeUnresolved'] ?? 0) as num) >
                                              0
                                          ? AppColors.statusDanger
                                          : AppColors.accentTeal,
                                ),
                                ConsultStatCard(
                                  label: 'Overdue Care Tasks',
                                  value: '${tasks['overdueCount'] ?? 0}',
                                  helper: '${tasks['openCount'] ?? 0} open total',
                                  icon: LucideIcons.listChecks,
                                  accentColor:
                                      ((tasks['overdueCount'] ?? 0) as num) > 0
                                          ? AppColors.statusWarning
                                          : AppColors.brandPrimary,
                                ),
                                ConsultStatCard(
                                  label: 'Journey Completion',
                                  value:
                                      '${journey['completionRatePercent'] ?? 0}%',
                                  helper:
                                      '${overview['totalPatients'] ?? 0} patients • ${overview['activeNurses'] ?? 0} nurses',
                                  icon: LucideIcons.activity,
                                  accentColor: AppColors.accentSky,
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 22),
                        const ConsultSectionHeader(title: 'Department Workload'),
                        const SizedBox(height: 10),
                        if (depts.isEmpty)
                          const ConsultCard(
                            child: Text(
                              'No ER/Department sessions recorded yet.',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          )
                        else
                          ...depts.map(
                            (d) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: ConsultCard(
                                child: Row(
                                  children: [
                                    const Icon(LucideIcons.building2,
                                        size: 18, color: AppColors.brandPrimary),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            d['department']?.toString() ??
                                                'Emergency',
                                            style: GoogleFonts.poppins(
                                              color: AppColors.textPrimary,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            'Waiting: ${d['waitingCount']} • Avg Wait: ${d['avgWaitingMinutes']}m • Completed: ${d['completedCount']}',
                                            style: GoogleFonts.manrope(
                                              color: AppColors.textSecondary,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ConsultStatusBadge(
                                      label: 'CRIT ${d['criticalCount'] ?? 0}',
                                      color: ((d['criticalCount'] ?? 0) as num) >
                                              0
                                          ? AppColors.statusDanger
                                          : AppColors.accentTeal,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 18),
                        const ConsultSectionHeader(
                            title: 'Staff Response & Task Load'),
                        const SizedBox(height: 10),
                        if (staff.isEmpty)
                          const ConsultCard(
                            child: Text(
                              'No staff workload records yet.',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          )
                        else
                          ...staff.map(
                            (s) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: ConsultCard(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${s['name']} (${s['role']})',
                                        style: GoogleFonts.poppins(
                                          color: AppColors.textPrimary,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'Open: ${s['openTasks']} • Done: ${s['completedTasks']} • Alerts Resolved: ${s['reviewedAlerts']}',
                                      style: GoogleFonts.manrope(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                      if (widget.initialSection == 0 ||
                          widget.initialSection == 1) ...[
                        const SizedBox(height: 18),
                        ConsultSectionHeader(
                          title:
                              'Pending Doctor Verification (${_unverifiedDoctors.length})',
                        ),
                        const SizedBox(height: 10),
                        if (_unverifiedDoctors.isEmpty)
                          const ConsultCard(
                            child: Text(
                              'All registered doctors are verified.',
                              style: TextStyle(color: AppColors.accentTeal),
                            ),
                          )
                        else
                          ..._unverifiedDoctors.map(
                            (doc) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: ConsultCard(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            doc['name']?.toString() ?? 'Doctor',
                                            style: GoogleFonts.poppins(
                                              color: AppColors.textPrimary,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            '${doc['speciality'] ?? ''} • Licence: ${doc['licenceId'] ?? ''}',
                                            style: GoogleFonts.manrope(
                                              color: AppColors.textSecondary,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () => _verifyDoc(
                                        doc['_id'].toString(),
                                        doc['name'].toString(),
                                      ),
                                      icon: const Icon(LucideIcons.badgeCheck,
                                          size: 15),
                                      label: const Text('Verify'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                      if (widget.initialSection == 2) ...[
                        ConsultSectionHeader(
                          title: 'Recent Audit Logs (${_auditLogs.length})',
                        ),
                        const SizedBox(height: 10),
                        ..._auditLogs.map(
                          (log) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ConsultCard(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.shield,
                                      size: 15, color: AppColors.accentTeal),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '${log['action']} (${log['actorRole']} • ${log['resourceType']})',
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
                      ],
                    ],
                  ),
                ),
    );

    if (widget.embedded) return body;

    return ConsultOneShell(
      activeRoute: AppRoutes.dashboard,
      role: 'admin',
      pageTitle: 'Hospital Intelligence',
      userName: 'Hospital Admin',
      child: body,
    );
  }
}
