import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/navigation/consultone_shell.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/care_coordination/care_coordination_api_service.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';

class HospitalAdminDashboardScreen extends StatefulWidget {
  final bool embedded;
  final int initialSection; // 0: Command Center, 1: Doctors, 2: Audit Logs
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
  final CareCoordinationApiService _careApi = CareCoordinationApiService();
  final TextEditingController _auditSearchCtrl = TextEditingController();

  bool _loading = true;
  String? _error;

  Map<String, dynamic> _analytics = {};
  List<Map<String, dynamic>> _unverifiedDoctors = [];
  List<Map<String, dynamic>> _auditLogs = [];
  List<Map<String, dynamic>> _careTasks = [];
  List<Map<String, dynamic>> _patientsOverview = [];
  List<Map<String, dynamic>> _nursesWorkload = [];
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
    _auditSearchCtrl.dispose();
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
        _api.getTasks().catchError((_) => <Map<String, dynamic>>[]),
        _careApi.getAllPatientsOverview().catchError((_) => <Map<String, dynamic>>[]),
        _careApi.getNurses().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _analytics = results[0] as Map<String, dynamic>;
        _unverifiedDoctors = results[1] as List<Map<String, dynamic>>;
        _auditLogs = results[2] as List<Map<String, dynamic>>;
        _careTasks = results[3] as List<Map<String, dynamic>>;
        _patientsOverview = results[4] as List<Map<String, dynamic>>;
        _nursesWorkload = results[5] as List<Map<String, dynamic>>;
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
      ConsultToast.show(context, 'Verified $name', isSuccess: true);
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

    final isDemo = _analytics['isDemo'] == true;
    final activeAlertsCount = (alerts['activeUnresolved'] as num?)?.toInt() ?? 0;
    final overdueTasksCount = (tasks['overdueCount'] as num?)?.toInt() ?? 0;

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
                          'Command Center',
                        ],
                        title: widget.initialSection == 1
                            ? 'Clinician Verification Queue'
                            : widget.initialSection == 2
                                ? 'Hospital Security Audit Trail'
                                : 'Hospital Operations Command Center',
                        subtitle:
                            'Live operational metrics computed directly from MongoDB patient, ER, CareLoop, and discharge records.',
                        primaryAction: ElevatedButton.icon(
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.careloopOps),
                          icon: const Icon(LucideIcons.gitBranch, size: 15),
                          label: const Text('CareLoop Rules & Ops'),
                        ),
                        secondaryActions: [
                          if (isDemo)
                            OutlinedButton.icon(
                              onPressed: () async {
                                await _api.resetDemoEnvironment();
                                if (!mounted) return;
                                ConsultToast.show(
                                  context,
                                  'Demo environment reset cleanly',
                                  isSuccess: true,
                                );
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
                      if (isDemo) ...[
                        const SizedBox(height: 14),
                        const ConsultInlineAlert(
                          title: 'Isolated Demonstration Metrics',
                          message:
                              'Showing isolated fictional demo records (is_demo=true). Live hospital production data remains separated.',
                          severity: ConsultAlertSeverity.warning,
                        ),
                      ],
                      if (widget.initialSection == 0 &&
                          (activeAlertsCount > 0 || overdueTasksCount > 0)) ...[
                        const SizedBox(height: 12),
                        ConsultInlineAlert(
                          title: 'SLA Attention Required',
                          message:
                              '$activeAlertsCount active unresolved alert(s) and $overdueTasksCount overdue CareLoop task(s) across departments.',
                          severity: ConsultAlertSeverity.error,
                          trailing: TextButton(
                            onPressed: () => Navigator.of(context)
                                .pushNamed(AppRoutes.careloopOps),
                            child: const Text('Inspect CareLoop →'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      if (widget.initialSection == 0) ...[
                        _buildCommandTelemetryGrid(
                          overview,
                          alerts,
                          tasks,
                          journey,
                        ),
                        const SizedBox(height: 20),
                        _buildJourneyProgressionStrip(journey),
                        const SizedBox(height: 22),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 960;
                            if (wide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: _buildDepartmentTable(depts)),
                                  const SizedBox(width: 18),
                                  Expanded(child: _buildStaffTable(staff)),
                                ],
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildDepartmentTable(depts),
                                const SizedBox(height: 20),
                                _buildStaffTable(staff),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 22),
                        _buildNurseAssignmentOversightSection(),
                        const SizedBox(height: 22),
                        _buildActiveCareTasksSnapshot(),
                      ],
                      if (widget.initialSection == 0 ||
                          widget.initialSection == 1) ...[
                        const SizedBox(height: 22),
                        _buildVerificationTable(),
                      ],
                      if (widget.initialSection == 2) ...[
                        _buildAuditTrailSection(),
                      ],
                    ],
                  ),
                ),
    );

    if (widget.embedded) return body;

    return ConsultOneShell(
      activeRoute: AppRoutes.dashboard,
      role: 'admin',
      pageTitle: 'Hospital Command Center',
      userName: 'Hospital Admin',
      child: body,
    );
  }

  Future<void> _assignNurseDialog(Map<String, dynamic> pat) async {
    if (_nursesWorkload.isEmpty) {
      ConsultToast.show(context, 'No active nurses registered yet.', isError: true);
      return;
    }
    String selectedNurseId =
        pat['assignedNurse']?['nurseId']?.toString() ??
        _nursesWorkload.first['_id'].toString();
    final reasonCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AppColors.bgSurface,
          title: Text('Assign Primary Nurse • ${pat['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedNurseId,
                decoration: const InputDecoration(labelText: 'Primary Nurse *'),
                items: _nursesWorkload
                    .map(
                      (n) => DropdownMenuItem<String>(
                        value: n['_id'].toString(),
                        child: Text(
                          '${n['name']} (${n['activePatients'] ?? 0} assigned)',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => selectedNurseId = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Assignment / Reassignment Reason',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm Primary Nurse'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _careApi.assignPrimaryNurse(
        patientId: pat['_id'].toString(),
        nurseId: selectedNurseId,
        reason: reasonCtrl.text.trim(),
      );
      if (!mounted) return;
      ConsultToast.show(context, 'Primary nurse updated cleanly', isSuccess: true);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Widget _buildNurseAssignmentOversightSection() {
    final assignStats = _analytics['assignmentStats'] is Map
        ? _analytics['assignmentStats'] as Map
        : const {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title:
              'Primary Nurse Assignments (${assignStats['activeAssignments'] ?? 0} active • ${assignStats['unassignedPatients'] ?? 0} unassigned)',
        ),
        const SizedBox(height: 8),
        if (_nursesWorkload.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _nursesWorkload
                .map(
                  (n) => ConsultStatusBadge(
                    label: '${n['name']}: ${n['activePatients'] ?? 0} patients',
                    color: AppColors.brandPrimary,
                  ),
                )
                .toList(),
          ),
        const SizedBox(height: 10),
        if (_patientsOverview.isEmpty)
          const ConsultEmptyState(
            icon: LucideIcons.users,
            title: 'No Patients Registered',
            message: 'Primary nurse assignments appear here as patients register.',
          )
        else
          for (final p in _patientsOverview.take(12))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ConsultCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (p['name'] ?? 'Patient').toString(),
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            p['assignedNurse'] is Map
                                ? 'Primary Nurse: ${p['assignedNurse']['name']}'
                                : 'No active primary nurse assigned',
                            style: GoogleFonts.manrope(
                              fontSize: 12,
                              color: p['assignedNurse'] is Map
                                  ? AppColors.statusSuccess
                                  : AppColors.statusWarning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => _assignNurseDialog(p),
                      child: Text(
                        p['assignedNurse'] is Map ? 'Reassign' : 'Assign Nurse',
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildCommandTelemetryGrid(
    Map overview,
    Map alerts,
    Map tasks,
    Map journey,
  ) {
    final activeAlerts = (alerts['activeUnresolved'] ?? 0) as num;
    final overdueTasks = (tasks['overdueCount'] ?? 0) as num;

    return LayoutBuilder(
      builder: (ctx, c) {
        final cols = c.maxWidth >= 900 ? 4 : 2;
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
              label: 'Check-In to Review',
              value: '${overview['avgCheckinToReviewMinutes'] ?? 0}m',
              helper: 'Avg ER wait-to-care time',
              icon: LucideIcons.timer,
              accentColor: AppColors.brandPrimary,
            ),
            ConsultStatCard(
              label: 'Active / SLA Alerts',
              value: '$activeAlerts',
              helper:
                  'Avg Ack: ${alerts['avgAcknowledgementMinutes'] ?? 0}m • Escalated: ${alerts['escalatedCount'] ?? 0}',
              icon: LucideIcons.triangleAlert,
              accentColor: activeAlerts > 0
                  ? AppColors.statusDanger
                  : AppColors.statusSuccess,
            ),
            ConsultStatCard(
              label: 'Overdue Care Tasks',
              value: '$overdueTasks',
              helper:
                  '${tasks['openCount'] ?? 0} open • ${tasks['completedCount'] ?? 0} done',
              icon: LucideIcons.listChecks,
              accentColor: overdueTasks > 0
                  ? AppColors.statusWarning
                  : AppColors.brandNavy,
            ),
            ConsultStatCard(
              label: 'Journey Completion',
              value: '${journey['completionRatePercent'] ?? 0}%',
              helper:
                  '${overview['totalPatients'] ?? 0} patients • ${overview['activeNurses'] ?? 0} nurses',
              icon: LucideIcons.activity,
              accentColor: AppColors.statusInfo,
            ),
          ],
        );
      },
    );
  }

  Widget _buildJourneyProgressionStrip(Map journey) {
    final erTotal = (journey['erTotal'] as num?)?.toInt() ?? 0;
    final erDone = (journey['erCompleted'] as num?)?.toInt() ?? 0;
    final cTotal = (journey['consultationsTotal'] as num?)?.toInt() ?? 0;
    final cDone = (journey['consultationsResponded'] as num?)?.toInt() ?? 0;
    final dTotal = (journey['dischargeTotal'] as num?)?.toInt() ?? 0;
    final dDone = (journey['dischargeCompleted'] as num?)?.toInt() ?? 0;

    return ConsultCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Patient Journey Completion Breakdown',
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              ConsultStatusBadge(
                label: '${journey['completionRatePercent'] ?? 0}% OVERALL',
                color: AppColors.brandPrimary,
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (ctx, c) {
              final items = [
                _journeyMetric(
                  'ER Episodes',
                  erDone,
                  erTotal,
                  AppColors.statusDanger,
                ),
                _journeyMetric(
                  'Doctor Consults',
                  cDone,
                  cTotal,
                  AppColors.brandPrimary,
                ),
                _journeyMetric(
                  'Post-Discharge Plans',
                  dDone,
                  dTotal,
                  AppColors.statusInfo,
                ),
              ];
              if (c.maxWidth >= 680) {
                return Row(
                  children: [
                    for (int i = 0; i < items.length; i++) ...[
                      Expanded(child: items[i]),
                      if (i < items.length - 1) const SizedBox(width: 16),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  for (int i = 0; i < items.length; i++) ...[
                    items[i],
                    if (i < items.length - 1) const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _journeyMetric(String label, int done, int total, Color color) {
    final ratio = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgInput,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '$done / $total',
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: ratio,
              backgroundColor: AppColors.borderSubtle,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDepartmentTable(List<Map<String, dynamic>> depts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ConsultSectionHeader(title: 'Department Activity'),
        const SizedBox(height: 10),
        ConsultDataTable<Map<String, dynamic>>(
          rows: depts,
          emptyIcon: LucideIcons.building2,
          emptyTitle: 'No department activity yet',
          emptyMessage: 'ER & clinical department metrics will populate here.',
          columns: [
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Department',
              flex: 3,
              cellBuilder: (_, d) => Text(
                (d['department'] ?? 'Emergency').toString(),
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Wait',
              flex: 1,
              cellBuilder: (_, d) => Text(
                '${d['waitingCount'] ?? 0}',
                style: GoogleFonts.manrope(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Avg Time',
              flex: 2,
              cellBuilder: (_, d) => Text(
                '${d['avgWaitingMinutes'] ?? 0}m',
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Done',
              flex: 1,
              cellBuilder: (_, d) => Text(
                '${d['completedCount'] ?? 0}',
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Critical',
              flex: 2,
              alignment: Alignment.centerRight,
              cellBuilder: (_, d) {
                final crit = (d['criticalCount'] ?? 0) as num;
                return ConsultStatusBadge(
                  label: 'CRIT $crit',
                  color: crit > 0
                      ? AppColors.statusDanger
                      : AppColors.statusSuccess,
                );
              },
            ),
          ],
          mobileRowBuilder: (_, d) {
            final crit = (d['criticalCount'] ?? 0) as num;
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (d['department'] ?? 'Emergency').toString(),
                      style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Waiting: ${d['waitingCount']} • Avg: ${d['avgWaitingMinutes']}m • Done: ${d['completedCount']}',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                ConsultStatusBadge(
                  label: 'CRIT $crit',
                  color: crit > 0
                      ? AppColors.statusDanger
                      : AppColors.statusSuccess,
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildStaffTable(List<Map<String, dynamic>> staff) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ConsultSectionHeader(title: 'Nurse & Staff Workload'),
        const SizedBox(height: 10),
        ConsultDataTable<Map<String, dynamic>>(
          rows: staff,
          emptyIcon: LucideIcons.users,
          emptyTitle: 'No active staff records',
          emptyMessage: 'Staff task and alert response metrics appear here.',
          columns: [
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Staff Member',
              flex: 4,
              cellBuilder: (_, s) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (s['name'] ?? 'Staff').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    (s['role'] ?? 'nurse').toString().toUpperCase(),
                    style: GoogleFonts.manrope(
                      color: AppColors.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Open',
              flex: 1,
              cellBuilder: (_, s) => Text(
                '${s['openTasks'] ?? 0}',
                style: GoogleFonts.manrope(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Done',
              flex: 1,
              cellBuilder: (_, s) => Text(
                '${s['completedTasks'] ?? 0}',
                style: GoogleFonts.manrope(
                  color: AppColors.statusSuccess,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Alerts',
              flex: 2,
              alignment: Alignment.centerRight,
              cellBuilder: (_, s) => Text(
                '${s['reviewedAlerts'] ?? 0} resolved',
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
          mobileRowBuilder: (_, s) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s['name']} (${s['role']})',
                      style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Open: ${s['openTasks']} • Done: ${s['completedTasks']} • Alerts: ${s['reviewedAlerts']}',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActiveCareTasksSnapshot() {
    final activeTasks = _careTasks
        .where((t) =>
            t['status'] != 'completed' && t['status'] != 'cancelled')
        .take(5)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Active CareLoop Tasks (${activeTasks.length})',
          actionLabel: 'Manage Rules & SLAs',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.careloopOps),
        ),
        const SizedBox(height: 10),
        ConsultDataTable<Map<String, dynamic>>(
          rows: activeTasks,
          emptyIcon: LucideIcons.gitBranch,
          emptyTitle: 'No active CareLoop tasks',
          emptyMessage:
              'Automated workflow tasks generated from ER check-ins and observations appear here.',
          columns: [
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Task Title',
              flex: 4,
              cellBuilder: (_, t) => Text(
                (t['title'] ?? 'Task').toString(),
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
              label: 'Assignee / Dept',
              flex: 3,
              cellBuilder: (_, t) => Text(
                '${t['assigned_to_name'] ?? t['assigned_role'] ?? 'Staff'} • ${t['department'] ?? 'Emergency'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Priority',
              flex: 2,
              cellBuilder: (_, t) => ConsultStatusBadge.fromStatus(
                (t['priority'] ?? 'medium').toString(),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Status',
              flex: 2,
              alignment: Alignment.centerRight,
              cellBuilder: (_, t) => ConsultStatusBadge.fromStatus(
                (t['status'] ?? 'pending').toString(),
              ),
            ),
          ],
          mobileRowBuilder: (_, t) => Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (t['title'] ?? 'Task').toString(),
                      style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${t['assigned_to_name'] ?? 'Staff'} • ${t['department'] ?? 'Emergency'}',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              ConsultStatusBadge.fromStatus(
                (t['status'] ?? 'pending').toString(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVerificationTable() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Pending Doctor Verification (${_unverifiedDoctors.length})',
        ),
        const SizedBox(height: 10),
        ConsultDataTable<Map<String, dynamic>>(
          rows: _unverifiedDoctors,
          emptyIcon: LucideIcons.badgeCheck,
          emptyTitle: 'All registered doctors are verified',
          emptyMessage:
              'Newly registered clinicians awaiting licence approval will appear here.',
          columns: [
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Clinician',
              flex: 3,
              cellBuilder: (_, doc) => Text(
                doc['name']?.toString() ?? 'Doctor',
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Speciality',
              flex: 2,
              cellBuilder: (_, doc) => Text(
                doc['speciality']?.toString() ?? '—',
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Licence ID',
              flex: 2,
              cellBuilder: (_, doc) => Text(
                doc['licenceId']?.toString() ?? '—',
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
              cellBuilder: (_, doc) => ElevatedButton.icon(
                onPressed: () => _verifyDoc(
                  doc['_id'].toString(),
                  doc['name'].toString(),
                ),
                icon: const Icon(LucideIcons.badgeCheck, size: 14),
                label: const Text('Verify'),
              ),
            ),
          ],
          mobileRowBuilder: (_, doc) => Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doc['name']?.toString() ?? 'Doctor',
                      style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${doc['speciality'] ?? ''} • Lic: ${doc['licenceId'] ?? ''}',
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
                icon: const Icon(LucideIcons.badgeCheck, size: 14),
                label: const Text('Verify'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAuditTrailSection() {
    final q = _auditSearchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _auditLogs
        : _auditLogs.where((log) {
            final hay =
                '${log['action']} ${log['actorRole']} ${log['resourceType']}'
                    .toLowerCase();
            return hay.contains(q);
          }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Recent Audit Logs (${filtered.length})',
        ),
        const SizedBox(height: 10),
        ConsultSearchBar(
          controller: _auditSearchCtrl,
          hintText: 'Filter audit action, actor role, or resource...',
          onChanged: (_) => setState(() {}),
          onClear: () => setState(() => _auditSearchCtrl.clear()),
        ),
        const SizedBox(height: 12),
        ConsultDataTable<Map<String, dynamic>>(
          rows: filtered,
          emptyIcon: LucideIcons.shield,
          emptyTitle: 'No matching audit events',
          emptyMessage: 'System access and clinical audit entries appear here.',
          columns: [
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Action',
              flex: 4,
              cellBuilder: (_, log) => Row(
                children: [
                  const Icon(
                    LucideIcons.shield,
                    size: 14,
                    color: AppColors.brandPrimary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (log['action'] ?? 'EVENT').toString(),
                      maxLines: 1,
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
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Actor Role',
              flex: 2,
              cellBuilder: (_, log) => ConsultStatusBadge(
                label: (log['actorRole'] ?? 'system').toString().toUpperCase(),
                color: AppColors.brandNavy,
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Resource',
              flex: 2,
              cellBuilder: (_, log) => Text(
                (log['resourceType'] ?? '—').toString(),
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Timestamp',
              flex: 2,
              alignment: Alignment.centerRight,
              cellBuilder: (_, log) {
                final ts = (log['createdAt'] ?? '').toString();
                final formatted = ts.length >= 16
                    ? '${ts.substring(0, 10)} ${ts.substring(11, 16)}'
                    : ts;
                return Text(
                  formatted,
                  style: GoogleFonts.manrope(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                );
              },
            ),
          ],
          mobileRowBuilder: (_, log) => Row(
            children: [
              const Icon(
                LucideIcons.shield,
                size: 15,
                color: AppColors.brandPrimary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (log['action'] ?? 'EVENT').toString(),
                      style: GoogleFonts.manrope(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${log['actorRole']} • ${log['resourceType']}',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
