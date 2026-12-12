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
import 'package:frontend/features/care_coordination/care_coordination_api_service.dart';
import 'package:frontend/features/care_coordination/nurse_care_workspace_screen.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';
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
  final CareLoopApiService _careLoopApi = CareLoopApiService();
  final FamilyCareApiService _familyApi = FamilyCareApiService();
  final CareCoordinationApiService _careApi = CareCoordinationApiService();
  final DischargeApiService _dischargeApi = DischargeApiService();
  final TextEditingController _patientSearchCtrl = TextEditingController();

  Map<String, dynamic>? _nurse;
  Map<String, dynamic> _erStats = {};
  List<Map<String, dynamic>> _erAlerts = [];
  List<Map<String, dynamic>> _erPatients = [];
  List<Map<String, dynamic>> _assignedPatients = [];
  List<Map<String, dynamic>> _sentHandoffs = [];
  List<Map<String, dynamic>> _careTasks = [];
  List<Map<String, dynamic>> _careAlerts = [];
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
    _patientSearchCtrl.dispose();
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
      final erFuture =
          _erApi.getDashboard().catchError((_) => <String, dynamic>{});
      final threadsFuture = _familyApi
          .getNurseThreads()
          .catchError((_) => <Map<String, dynamic>>[]);
      final dischargeFuture = _dischargeApi
          .getStaffEscalations()
          .catchError((_) => <String, dynamic>{});
      final tasksFuture =
          _careLoopApi.getTasks().catchError((_) => <Map<String, dynamic>>[]);
      final alertsFuture =
          _careLoopApi.getAlerts().catchError((_) => <Map<String, dynamic>>[]);
      final assignedFuture = _careApi
          .getMyAssignedPatients()
          .catchError((_) => <Map<String, dynamic>>[]);
      final handoffsFuture = _careApi
          .getNurseSentHandoffs()
          .catchError((_) => <Map<String, dynamic>>[]);

      final results = await Future.wait([
        profileFuture,
        erFuture,
        threadsFuture,
        dischargeFuture,
        tasksFuture,
        alertsFuture,
        assignedFuture,
        handoffsFuture,
      ]);

      if (!mounted) return;
      final profileRes = results[0] as Map<String, dynamic>;
      final erRes = results[1] as Map<String, dynamic>;
      final threads = results[2] as List<Map<String, dynamic>>;
      final dischargeRes = results[3] as Map<String, dynamic>;
      final tasks = results[4] as List<Map<String, dynamic>>;
      final careAlerts = results[5] as List<Map<String, dynamic>>;
      final assignedPats = results[6] as List<Map<String, dynamic>>;
      final sentHandoffs = results[7] as List<Map<String, dynamic>>;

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
        _careTasks = tasks;
        _careAlerts = careAlerts;
        _assignedPatients = assignedPats;
        _sentHandoffs = sentHandoffs;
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

  Future<void> _acknowledgeTask(String taskId) async {
    try {
      await _careLoopApi.acknowledgeTask(taskId);
      if (!mounted) return;
      ConsultToast.show(context, 'Task acknowledged', isSuccess: true);
      _loadDashboard(silent: true);
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString(), isError: true);
    }
  }

  Future<void> _acknowledgeAlert(String alertId) async {
    try {
      await _careLoopApi.reviewAlert(
        alertId,
        action: 'acknowledge',
        reviewNotes: 'Acknowledged from Nurse Operations Dashboard',
      );
      if (!mounted) return;
      ConsultToast.show(context, 'Alert acknowledged', isSuccess: true);
      _loadDashboard(silent: true);
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString(), isError: true);
    }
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
      pageTitle: 'Nurse Operations',
      userName: nurseName,
      unreadNotifications: pendingAlertsCount + _familyUnread,
      onNotificationTap: () =>
          Navigator.of(context).pushNamed(AppRoutes.erDashboard),
      headerActions: [
        IconButton(
          tooltip: 'Refresh operations',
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
                          _buildShiftHeader(nurseName, hospitalName),
                          if (pendingAlertsCount > 0) ...[
                            const SizedBox(height: 14),
                            ConsultInlineAlert(
                              title:
                                  '$pendingAlertsCount Active Escalation Alert(s)',
                              message:
                                  'Pending ER/monitoring alerts require nurse review within SLA deadlines.',
                              severity: ConsultAlertSeverity.error,
                              trailing: TextButton(
                                onPressed: () => Navigator.of(context)
                                    .pushNamed(AppRoutes.erDashboard),
                                child: const Text('Open ER Desk →'),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          _buildKpiGrid(),
                          const SizedBox(height: 22),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final wide = constraints.maxWidth >= 960;
                              if (wide) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 7,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _buildAssignedPatientsSection(),
                                          const SizedBox(height: 22),
                                          _buildWaitingQueueTable(),
                                          const SizedBox(height: 22),
                                          _buildCareTasksTable(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      flex: 4,
                                      child: _buildAlertsAndQuickOperations(),
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildAssignedPatientsSection(),
                                  const SizedBox(height: 22),
                                  _buildWaitingQueueTable(),
                                  const SizedBox(height: 22),
                                  _buildCareTasksTable(),
                                  const SizedBox(height: 22),
                                  _buildAlertsAndQuickOperations(),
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

  Widget _buildShiftHeader(String name, String hospitalName) {
    final availability =
        (_nurse?['availability_status'] ?? 'available').toString();
    final department = (_nurse?['department'] ?? 'General Care').toString();
    final maxCap = (_nurse?['max_patient_capacity'] as num?)?.toInt() ?? 6;
    final activeLoad = _assignedPatients.length;
    final statusColor = availability == 'available'
        ? AppColors.statusSuccess
        : availability == 'busy' || availability == 'at_capacity'
            ? AppColors.statusWarning
            : AppColors.statusDanger;

    return ConsultCard(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          final textCol = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  const ConsultStatusBadge(
                    label: 'SHIFT TRIAGE & CARELOOP',
                    color: AppColors.brandPrimary,
                    icon: LucideIcons.activity,
                  ),
                  ConsultStatusBadge(
                    label:
                        '${availability.replaceAll('_', ' ').toUpperCase()} • $activeLoad/$maxCap PTS',
                    color: statusColor,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Welcome, $name',
                style: GoogleFonts.poppins(
                  fontSize: 20.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$hospitalName ($department) • Live emergency triage queue, CareLoop task SLAs, and family care notifications.',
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
                label: const Text('Open ER Desk'),
              ),
              OutlinedButton.icon(
                onPressed: _openAvailabilityModal,
                icon: const Icon(LucideIcons.clock, size: 16),
                label: const Text('Availability'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.careloopOps),
                icon: const Icon(LucideIcons.gitBranch, size: 16),
                label: const Text('CareLoop Ops'),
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

  Future<void> _openAvailabilityModal() async {
    String selected =
        (_nurse?['availability_status'] ?? 'available').toString();
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Update Shift & Availability'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected,
                decoration: const InputDecoration(labelText: 'Current Status'),
                items: const [
                  DropdownMenuItem(value: 'available', child: Text('Available')),
                  DropdownMenuItem(value: 'busy', child: Text('Busy')),
                  DropdownMenuItem(value: 'at_capacity', child: Text('At Capacity')),
                  DropdownMenuItem(
                      value: 'off_duty',
                      child: Text('Off Duty (flags coverage)')),
                  DropdownMenuItem(
                      value: 'on_leave',
                      child: Text('On Leave (flags coverage)')),
                  DropdownMenuItem(
                      value: 'temporarily_unavailable',
                      child: Text('Temporarily Unavailable (flags coverage)')),
                ],
                onChanged: (v) {
                  if (v != null) setD(() => selected = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Handover / Shift Note (optional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Update Status')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final token = await TokenStorage.getToken();
      if (token == null) return;
      await _api.put(
        '/nurse/availability',
        {
          'availabilityStatus': selected,
          'reason': reasonCtrl.text.trim(),
        },
        token: token,
      );
      if (mounted) {
        ConsultToast.show(context, 'Shift availability updated',
            isSuccess: true);
        _loadDashboard();
      }
    }
  }

  Widget _buildAssignedPatientsSection() {
    final q = _patientSearchCtrl.text.trim().toLowerCase();
    final filtered = _assignedPatients.where((p) {
      if (q.isEmpty) return true;
      return (p['name'] ?? '').toString().toLowerCase().contains(q) ||
          (p['phoneNo'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    final pendingHandoffCount = _sentHandoffs
        .where((h) => h['status'] == 'draft' || h['status'] == 'submitted')
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title:
              'My Assigned Patients (${_assignedPatients.length}) • Pending Handoffs ($pendingHandoffCount)',
          actionLabel: 'Open Care Workspace',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.nurseCareWorkspace),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _patientSearchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Filter assigned patients by name or phone...',
            prefixIcon: Icon(LucideIcons.search, size: 16),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          const ConsultEmptyState(
            icon: LucideIcons.users,
            title: 'No Assigned Patients Found',
            message:
                'Patients assigned to you as active primary nurse appear here with private chat, records, and doctor handoff actions.',
          )
        else
          for (final p in filtered)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ConsultCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (p['name'] ?? 'Patient').toString(),
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                '${p['phoneNo'] ?? ''}'
                                '${p['latestRecord'] is Map ? ' • Latest: ${p['latestRecord']['title']}' : ''}',
                                style: GoogleFonts.manrope(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (((p['unreadMessages'] as num?)?.toInt() ?? 0) > 0)
                          ConsultStatusBadge(
                            label: '${p['unreadMessages']} UNREAD',
                            color: AppColors.brandPrimary,
                          ),
                        if (((p['overdueTasks'] as num?)?.toInt() ?? 0) > 0) ...[
                          const SizedBox(width: 6),
                          ConsultStatusBadge(
                            label: '${p['overdueTasks']} OVERDUE',
                            color: AppColors.statusDanger,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => NurseCareWorkspaceScreen(
                                initialPatientId: p['patientId']?.toString(),
                                initialTab: 0,
                              ),
                            ),
                          ).then((_) => _loadDashboard(silent: true)),
                          icon: const Icon(LucideIcons.messageSquare, size: 14),
                          label: const Text('Private Chat'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => NurseCareWorkspaceScreen(
                                initialPatientId: p['patientId']?.toString(),
                                initialTab: 1,
                              ),
                            ),
                          ).then((_) => _loadDashboard(silent: true)),
                          icon: const Icon(LucideIcons.folderHeart, size: 14),
                          label: const Text('Records'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => NurseCareWorkspaceScreen(
                                initialPatientId: p['patientId']?.toString(),
                                initialTab: 2,
                              ),
                            ),
                          ).then((_) => _loadDashboard(silent: true)),
                          icon: const Icon(LucideIcons.sendToBack, size: 14),
                          label: const Text('Forward to Doctor'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildKpiGrid() {
    final waiting = (_erStats['totalWaiting'] ?? 0).toString();
    final alerts = (_erStats['pendingAlerts'] as num?)?.toInt() ?? 0;
    final critical = (_erStats['critical'] ?? 0).toString();
    final openTasksCount = _careTasks
        .where((t) =>
            t['status'] != 'completed' && t['status'] != 'cancelled')
        .length;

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
              label: 'ER Waiting Queue',
              value: waiting,
              helper: '$critical critical priority',
              icon: LucideIcons.heartPulse,
              accentColor: AppColors.brandPrimary,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.erDashboard),
            ),
            ConsultStatCard(
              label: 'Pending Alerts',
              value: '$alerts',
              helper: alerts > 0 ? 'Requires nurse review' : 'All alerts clear',
              icon: LucideIcons.triangleAlert,
              accentColor:
                  alerts > 0 ? AppColors.statusDanger : AppColors.statusSuccess,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.erDashboard),
            ),
            ConsultStatCard(
              label: 'Open Care Tasks',
              value: '$openTasksCount',
              helper: 'Assigned CareLoop queue',
              icon: LucideIcons.listChecks,
              accentColor: AppColors.statusWarning,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.careloopOps),
            ),
            ConsultStatCard(
              label: 'Family & Discharge',
              value: '${_familyUnread + _dischargeEscalations}',
              helper:
                  '$_familyUnread unread • $_dischargeEscalations escalations',
              icon: LucideIcons.users,
              accentColor: AppColors.statusInfo,
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.familyCareDesk),
            ),
          ],
        );
      },
    );
  }

  Widget _buildWaitingQueueTable() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'ER Patient Waiting Queue (${_erPatients.length})',
          actionLabel: 'Full ER Desk',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.erDashboard),
        ),
        const SizedBox(height: 10),
        ConsultDataTable<Map<String, dynamic>>(
          rows: _erPatients.take(8).toList(),
          emptyIcon: LucideIcons.heartPulse,
          emptyTitle: 'No patients waiting in ER',
          emptyMessage:
              'Walk-in QR check-ins and triaged patients will appear here automatically.',
          onRowTap: (_) =>
              Navigator.of(context).pushNamed(AppRoutes.erDashboard),
          columns: [
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Pos',
              flex: 1,
              cellBuilder: (_, p) {
                final pos = p['queue_position'];
                return Text(
                  pos != null ? '#$pos' : 'ER',
                  style: GoogleFonts.poppins(
                    color: AppColors.brandPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                );
              },
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Patient',
              flex: 3,
              cellBuilder: (_, p) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (p['patient_name'] ?? 'Guest Patient').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Code: ${p['checkInCode'] ?? '—'}',
                    style: GoogleFonts.manrope(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Priority Score',
              flex: 2,
              cellBuilder: (_, p) => Text(
                '${p['priority_score'] ?? 0}',
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Severity',
              flex: 2,
              cellBuilder: (_, p) => ConsultStatusBadge.fromStatus(
                (p['severity'] ?? 'low').toString(),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Action',
              flex: 2,
              alignment: Alignment.centerRight,
              cellBuilder: (_, __) => TextButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.erDashboard),
                child: const Text('Triage →'),
              ),
            ),
          ],
          mobileRowBuilder: (_, p) {
            final sev = (p['severity'] ?? 'low').toString();
            final pos = p['queue_position'];
            return Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: AppColors.navBackground,
                  child: Text(
                    pos != null ? '#$pos' : 'ER',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 11.5,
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
                        (p['patient_name'] ?? 'Guest Patient').toString(),
                        style: GoogleFonts.poppins(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Code: ${p['checkInCode'] ?? '—'} • Score: ${p['priority_score'] ?? 0}',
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
            );
          },
        ),
      ],
    );
  }

  Widget _buildCareTasksTable() {
    final openTasks = _careTasks
        .where((t) =>
            t['status'] != 'completed' && t['status'] != 'cancelled')
        .take(6)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Assigned CareLoop Tasks (${openTasks.length})',
          actionLabel: 'All Tasks',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.careloopOps),
        ),
        const SizedBox(height: 10),
        ConsultDataTable<Map<String, dynamic>>(
          rows: openTasks,
          emptyIcon: LucideIcons.circleCheck,
          emptyTitle: 'No open CareLoop tasks',
          emptyMessage:
              'Workflow-triggered nursing tasks and SLA check-ins appear here.',
          columns: [
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Task',
              flex: 4,
              cellBuilder: (_, t) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (t['title'] ?? 'Care Task').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    (t['rule_code'] ?? t['department'] ?? 'CareLoop')
                        .toString(),
                    style: GoogleFonts.manrope(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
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
              cellBuilder: (_, t) => ConsultStatusBadge.fromStatus(
                (t['status'] ?? 'pending').toString(),
              ),
            ),
            ConsultTableColumn<Map<String, dynamic>>(
              label: 'Action',
              flex: 2,
              alignment: Alignment.centerRight,
              cellBuilder: (_, t) {
                final id = (t['_id'] ?? '').toString();
                final status = (t['status'] ?? '').toString();
                if (status == 'pending' && id.isNotEmpty) {
                  return ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () => _acknowledgeTask(id),
                    child: const Text('Ack', style: TextStyle(fontSize: 12)),
                  );
                }
                return TextButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.careloopOps),
                  child: const Text('Open →'),
                );
              },
            ),
          ],
          mobileRowBuilder: (_, t) {
            final id = (t['_id'] ?? '').toString();
            final status = (t['status'] ?? 'pending').toString();
            return Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (t['title'] ?? 'Care Task').toString(),
                        style: GoogleFonts.poppins(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children: [
                          ConsultStatusBadge.fromStatus(
                            (t['priority'] ?? 'medium').toString(),
                          ),
                          ConsultStatusBadge.fromStatus(status),
                        ],
                      ),
                    ],
                  ),
                ),
                if (status == 'pending' && id.isNotEmpty)
                  ElevatedButton(
                    onPressed: () => _acknowledgeTask(id),
                    child: const Text('Ack'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildAlertsAndQuickOperations() {
    final activeCareAlerts = _careAlerts
        .where((a) => (a['review_status'] ?? '') != 'resolved')
        .toList();
    final combinedAlerts = _erAlerts.isNotEmpty ? _erAlerts : activeCareAlerts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Active & Escalation Alerts',
          actionLabel: 'ER Desk',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.erDashboard),
        ),
        const SizedBox(height: 10),
        if (combinedAlerts.isEmpty)
          const ConsultInlineAlert(
            message: 'No pending ER or SLA alerts right now.',
            severity: ConsultAlertSeverity.success,
          )
        else
          ...combinedAlerts.take(4).map((a) {
            final msg =
                (a['message'] ?? a['alert_type'] ?? 'Alert').toString();
            final sev = (a['severity'] ?? 'high').toString();
            final id = (a['_id'] ?? '').toString();
            final acked = a['acknowledged'] == true;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ConsultCard(
                borderColor: AppColors.statusDanger.withValues(alpha: 0.35),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          LucideIcons.triangleAlert,
                          size: 17,
                          color: AppColors.statusDanger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            msg,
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
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ConsultStatusBadge.fromStatus(sev),
                        if (!acked && id.isNotEmpty)
                          TextButton(
                            onPressed: () => _acknowledgeAlert(id),
                            child: const Text('Acknowledge'),
                          )
                        else
                          TextButton(
                            onPressed: () => Navigator.of(context)
                                .pushNamed(AppRoutes.erDashboard),
                            child: const Text('Review →'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 18),
        const ConsultSectionHeader(title: 'Clinical Nursing Desks'),
        const SizedBox(height: 10),
        _quickActionTile(
          icon: LucideIcons.users,
          title: 'Family Care Desk',
          subtitle: '$_familyUnread unread family message(s)',
          onTap: () =>
              Navigator.of(context).pushNamed(AppRoutes.familyCareDesk),
        ),
        const SizedBox(height: 8),
        _quickActionTile(
          icon: LucideIcons.clipboardCheck,
          title: 'Post-Discharge Monitor',
          subtitle: '$_dischargeEscalations flagged recovery alert(s)',
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.postDischarge),
        ),
        const SizedBox(height: 8),
        _quickActionTile(
          icon: LucideIcons.activity,
          title: 'Patient Health Records',
          subtitle: 'Timeline, lab comparison & observations',
          onTap: () =>
              Navigator.of(context).pushNamed(AppRoutes.healthIntelligence),
        ),
        const SizedBox(height: 8),
        _quickActionTile(
          icon: LucideIcons.arrowLeftRight,
          title: 'AI Clinical Handoff',
          subtitle: 'Prepare & acknowledge shift handovers',
          onTap: () =>
              Navigator.of(context).pushNamed(AppRoutes.clinicalHandoff),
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
