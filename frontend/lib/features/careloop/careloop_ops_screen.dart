import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class CareLoopOpsScreen extends StatefulWidget {
  final bool embedded;
  final int initialTab; // 0: Tasks, 1: Alerts & SLA, 2: Clinical Handoff, 3: Rules
  final bool canApproveRules;

  const CareLoopOpsScreen({
    super.key,
    this.embedded = false,
    this.initialTab = 0,
    this.canApproveRules = false,
  });

  @override
  State<CareLoopOpsScreen> createState() => _CareLoopOpsScreenState();
}

class _CareLoopOpsScreenState extends State<CareLoopOpsScreen>
    with SingleTickerProviderStateMixin {
  final CareLoopApiService _api = CareLoopApiService();
  late TabController _tabCtrl;

  bool _loading = true;
  bool _isDemo = false;
  String? _error;
  List<Map<String, dynamic>> _tasks = [];
  List<Map<String, dynamic>> _alerts = [];
  List<Map<String, dynamic>> _handoffs = [];
  List<Map<String, dynamic>> _rules = [];
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 3),
    );
    _initDemoFlag();
    _loadAll();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) _loadAll(silent: true);
    });
  }

  Future<void> _initDemoFlag() async {
    final d = await TokenStorage.getIsDemo();
    if (mounted) setState(() => _isDemo = d);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        _api.getTasks(),
        _api.getAlerts(),
        _api.getHandoffs(),
        _api.getRules(),
      ]);
      if (!mounted) return;
      setState(() {
        _tasks = results[0];
        _alerts = results[1];
        _handoffs = results[2];
        _rules = results[3];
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

  Future<void> _ackTask(String id) async {
    try {
      await _api.acknowledgeTask(id);
      if (!mounted) return;
      ConsultToast.show(context, 'Task acknowledged');
      _loadAll();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString(), isError: true);
    }
  }

  Future<void> _completeTaskDialog(String id) async {
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgSurface,
        title: const Text('Complete CareLoop Task',
            style: TextStyle(color: AppColors.textPrimary)),
        content: TextField(
          controller: notesCtrl,
          maxLines: 3,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: const InputDecoration(
            labelText: 'Resolution / Clinical Action Notes',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mark Complete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await _api.completeTask(id, resolutionNotes: notesCtrl.text.trim());
        if (!mounted) return;
        ConsultToast.show(context, 'Task completed and synced to timeline');
        _loadAll();
      } catch (e) {
        if (!mounted) return;
        ConsultToast.show(context, e.toString(), isError: true);
      }
    }
    notesCtrl.dispose();
  }

  Future<void> _reviewAlertDialog(String alertId, String action) async {
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgSurface,
        title: Text(
          action == 'resolve'
              ? 'Resolve Alert'
              : action == 'escalate_to_doctor'
                  ? 'Escalate Alert to Doctor'
                  : 'Acknowledge Alert',
          style: const TextStyle(color: AppColors.textPrimary),
        ),
        content: TextField(
          controller: notesCtrl,
          maxLines: 3,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: const InputDecoration(
            labelText: 'Clinical review / action notes',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await _api.reviewAlert(
          alertId,
          action: action,
          reviewNotes: notesCtrl.text.trim(),
        );
        if (!mounted) return;
        ConsultToast.show(context, 'Alert updated (${action.replaceAll('_', ' ')})');
        _loadAll();
      } catch (e) {
        if (!mounted) return;
        ConsultToast.show(context, e.toString(), isError: true);
      }
    }
    notesCtrl.dispose();
  }

  Future<void> _runSlaCheck() async {
    try {
      final res = await _api.runEscalations();
      if (!mounted) return;
      ConsultToast.show(
        context,
        'SLA Check: ${res['escalatedAlerts'] ?? 0} alerts, ${res['escalatedTasks'] ?? 0} tasks escalated',
      );
      _loadAll();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString(), isError: true);
    }
  }

  Future<void> _generateHandoff() async {
    try {
      await _api.generateHandoff(shiftLabel: 'Active Shift Handover');
      if (!mounted) return;
      ConsultToast.show(context, 'AI shift handoff generated (pending clinician verification)');
      _tabCtrl.animateTo(2);
      _loadAll();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString(), isError: true);
    }
  }

  Future<void> _verifyHandoffDialog(Map<String, dynamic> handoff) async {
    final corrCtrl = TextEditingController(
      text: (handoff['clinician_corrections'] ?? '').toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgSurface,
        title: const Text('Verify & Correct AI Handoff',
            style: TextStyle(color: AppColors.textPrimary)),
        content: TextField(
          controller: corrCtrl,
          maxLines: 4,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: const InputDecoration(
            labelText: 'Clinician corrections (leave empty to verify as-is)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Verify Handoff'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await _api.verifyHandoff(
          handoff['_id'].toString(),
          corrections: corrCtrl.text.trim(),
        );
        if (!mounted) return;
        ConsultToast.show(context, 'Clinical handoff verified');
        _loadAll();
      } catch (e) {
        if (!mounted) return;
        ConsultToast.show(context, e.toString(), isError: true);
      }
    }
    corrCtrl.dispose();
  }

  Color _priorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'critical':
        return AppColors.statusDanger;
      case 'high':
        return AppColors.statusWarning;
      case 'low':
        return AppColors.accentTeal;
      default:
        return AppColors.accentSky;
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = ConsultMaxWidthContainer(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConsultPageHeader(
            breadcrumbs: const ['ConsultOne AI', 'Coordination', 'CareLoop & Handoff'],
            title: 'CareLoop Operations & Clinical Handoff',
            subtitle:
                'Track automated workflow tasks, SLA alert escalations, AI shift handoffs, and approved clinical protocols.',
            primaryAction: ElevatedButton.icon(
              onPressed: _generateHandoff,
              icon: const Icon(LucideIcons.fileCheck2, size: 15),
              label: const Text('New Handoff'),
            ),
            secondaryActions: [
              if (_isDemo)
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      await _api.simulateDemoWatcher();
                      if (!mounted) return;
                      ConsultToast.show(context,
                          'Simulated Watcher alert created (15s SLA)');
                      _loadAll();
                    } catch (e) {
                      if (!mounted) return;
                      ConsultToast.show(context, e.toString(), isError: true);
                    }
                  },
                  icon: const Icon(LucideIcons.zap, size: 15),
                  label: const Text('Simulate Event'),
                ),
              OutlinedButton.icon(
                onPressed: _runSlaCheck,
                icon: const Icon(LucideIcons.clockAlert, size: 15),
                label: const Text('Check SLAs'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: AppColors.bgSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: TabBar(
              controller: _tabCtrl,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: AppColors.accentTeal,
              labelColor: AppColors.accentTeal,
              unselectedLabelColor: AppColors.textSecondary,
              tabs: [
                Tab(text: 'Care Tasks (${_tasks.length})'),
                Tab(text: 'Alerts & SLA (${_alerts.length})'),
                Tab(text: 'Clinical Handoff (${_handoffs.length})'),
                Tab(text: 'Workflow Rules (${_rules.length})'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _loading
                ? const SingleChildScrollView(
                    child: ConsultSkeletonList(count: 4),
                  )
                : _error != null
                    ? SingleChildScrollView(
                        child: ConsultErrorState(
                          message: _error!,
                          onRetry: _loadAll,
                        ),
                      )
                    : TabBarView(
                        controller: _tabCtrl,
                        children: [
                          _buildTasksTab(),
                          _buildAlertsTab(),
                          _buildHandoffsTab(),
                          _buildRulesTab(),
                        ],
                      ),
          ),
        ],
      ),
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(title: const Text('CareLoop Operations')),
      body: content,
    );
  }

  Widget _buildTasksTab() {
    if (_tasks.isEmpty) {
      return const ConsultEmptyState(
        icon: LucideIcons.checkCheck,
        title: 'No CareLoop tasks yet',
        message: 'QR check-ins, triage alerts, and post-discharge escalations appear here.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.separated(
        itemCount: _tasks.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final t = _tasks[i];
          final status = (t['status'] ?? 'pending').toString();
          final priority = (t['priority'] ?? 'medium').toString();
          final isOverdue = t['is_overdue'] == true;
          final pColor = _priorityColor(priority);
          final session = t['session_id'] is Map ? t['session_id'] as Map : null;
          final patient = t['patient_id'] is Map ? t['patient_id'] as Map : null;
          final targetName =
              patient?['name'] ?? session?['patient_name'] ?? 'Hospital Patient';

          return ConsultCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ConsultStatusBadge(
                      label: priority.toUpperCase(),
                      color: pColor,
                    ),
                    const SizedBox(width: 8),
                    ConsultStatusBadge(
                      label: isOverdue ? 'OVERDUE SLA' : status.toUpperCase(),
                      color: isOverdue
                          ? AppColors.statusDanger
                          : status == 'completed'
                              ? AppColors.accentTeal
                              : AppColors.brandPrimary,
                    ),
                    const Spacer(),
                    Text(
                      'Assigned: ${t['assigned_to_name'] ?? t['assigned_role'] ?? 'Staff'}',
                      style: GoogleFonts.manrope(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${t['title'] ?? 'Care Task'} — $targetName',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if ((t['description'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    t['description'].toString(),
                    style: GoogleFonts.manrope(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                if (status != 'completed' && status != 'cancelled') ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (status == 'pending' || status == 'escalated')
                        OutlinedButton.icon(
                          onPressed: () => _ackTask(t['_id'].toString()),
                          icon: const Icon(LucideIcons.eye, size: 14),
                          label: const Text('Acknowledge'),
                        ),
                      ElevatedButton.icon(
                        onPressed: () => _completeTaskDialog(t['_id'].toString()),
                        icon: const Icon(LucideIcons.check, size: 14),
                        label: const Text('Complete'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAlertsTab() {
    if (_alerts.isEmpty) {
      return const ConsultEmptyState(
        icon: LucideIcons.shieldCheck,
        title: 'No alerts triggered',
        message: 'Protocol-driven ER and monitoring escalations appear here with SLA timers.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.separated(
        itemCount: _alerts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final a = _alerts[i];
          final reviewStatus = (a['review_status'] ?? 'pending_review').toString();
          final escLevel = (a['escalation_level'] as num?)?.toInt() ?? 0;
          final session = a['session_id'] is Map ? a['session_id'] as Map : null;
          final isCritical = a['alert_type'] == 'critical' || escLevel > 0;

          return ConsultCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ConsultStatusBadge(
                      label: (a['alert_type'] ?? 'alert').toString().toUpperCase(),
                      color: isCritical ? AppColors.statusDanger : AppColors.statusWarning,
                      icon: LucideIcons.triangleAlert,
                    ),
                    const SizedBox(width: 8),
                    ConsultStatusBadge(
                      label: reviewStatus.replaceAll('_', ' ').toUpperCase(),
                      color: reviewStatus == 'resolved'
                          ? AppColors.accentTeal
                          : AppColors.accentSky,
                    ),
                    if (escLevel > 0) ...[
                      const SizedBox(width: 8),
                      ConsultStatusBadge(
                        label: 'SLA ESC L$escLevel',
                        color: AppColors.statusDanger,
                      ),
                    ],
                    const Spacer(),
                    if (session != null)
                      Text(
                        '${session['checkInCode'] ?? ''} • ${session['patient_name'] ?? ''}',
                        style: GoogleFonts.manrope(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  (a['message'] ?? '').toString(),
                  style: GoogleFonts.manrope(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if ((a['resolution_notes'] ?? a['review_notes'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Clinician Note: ${a['resolution_notes'] ?? a['review_notes']}',
                    style: GoogleFonts.manrope(
                      color: AppColors.accentTeal,
                      fontSize: 12,
                    ),
                  ),
                ],
                if (reviewStatus != 'resolved') ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (reviewStatus == 'pending_review')
                        OutlinedButton.icon(
                          onPressed: () =>
                              _reviewAlertDialog(a['_id'].toString(), 'acknowledge'),
                          icon: const Icon(LucideIcons.checkCheck, size: 14),
                          label: const Text('Acknowledge'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => _reviewAlertDialog(
                            a['_id'].toString(), 'escalate_to_doctor'),
                        icon: const Icon(LucideIcons.arrowUpRight, size: 14),
                        label: const Text('Escalate to Doctor'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () =>
                            _reviewAlertDialog(a['_id'].toString(), 'resolve'),
                        icon: const Icon(LucideIcons.shieldCheck, size: 14),
                        label: const Text('Resolve'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHandoffsTab() {
    if (_handoffs.isEmpty) {
      return ConsultEmptyState(
        icon: LucideIcons.fileText,
        title: 'No shift handoffs generated yet',
        message: 'Tap "New Handoff" to compile pending tasks, alerts, and patient events.',
        actionLabel: 'Generate Shift Handoff',
        onAction: _generateHandoff,
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.separated(
        itemCount: _handoffs.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final h = _handoffs[i];
          final status = (h['status'] ?? 'draft').toString();
          final struct = h['structured_summary'] is Map
              ? h['structured_summary'] as Map
              : const {};
          final pendingList = (struct['pending_tasks'] as List?) ?? [];
          final activeAlerts = (struct['active_alerts'] as List?) ?? [];
          final resolvedAlerts = (struct['resolved_alerts'] as List?) ?? [];

          return ConsultCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ConsultStatusBadge(
                      label: status.toUpperCase(),
                      color: status == 'acknowledged'
                          ? AppColors.accentTeal
                          : status == 'corrected'
                              ? AppColors.statusWarning
                              : AppColors.brandPrimary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${h['shift_label'] ?? 'Shift'} • ${h['department'] ?? ''}',
                        style: GoogleFonts.poppins(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      h['ai_source_model']?.toString() ?? 'AI Draft',
                      style: GoogleFonts.manrope(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ConsultStatusBadge(
                      label: 'Pending Tasks: ${pendingList.length}',
                      color: AppColors.accentSky,
                    ),
                    ConsultStatusBadge(
                      label: 'Active Alerts: ${activeAlerts.length}',
                      color: AppColors.statusDanger,
                    ),
                    ConsultStatusBadge(
                      label: 'Resolved: ${resolvedAlerts.length}',
                      color: AppColors.accentTeal,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  (h['summary_text'] ?? '').toString(),
                  style: GoogleFonts.manrope(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
                if ((h['clinician_corrections'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.statusWarning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      border: Border.all(
                        color: AppColors.statusWarning.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      'Clinician Correction: ${h['clinician_corrections']}',
                      style: GoogleFonts.manrope(
                        color: AppColors.statusWarning,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _verifyHandoffDialog(h),
                      icon: const Icon(LucideIcons.penLine, size: 14),
                      label: const Text('Verify / Correct AI Draft'),
                    ),
                    if (status != 'acknowledged')
                      ElevatedButton.icon(
                        onPressed: () async {
                          await _api.acknowledgeHandoff(h['_id'].toString());
                          if (!mounted) return;
                          ConsultToast.show(context, 'Shift handoff acknowledged');
                          _loadAll();
                        },
                        icon: const Icon(LucideIcons.checkCircle2, size: 14),
                        label: const Text('Acknowledge Handoff'),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRulesTab() {
    if (_rules.isEmpty) {
      return const ConsultEmptyState(
        icon: LucideIcons.slidersHorizontal,
        title: 'No workflow rules found',
        message: 'Clinician-approved CareLoop protocol rules will appear here.',
      );
    }
    return ListView.separated(
      itemCount: _rules.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final r = _rules[i];
        final isActive = r['is_active'] == true;
        return ConsultCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r['name']} (${r['rule_code']})',
                      style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Event: ${r['event_type']} • Min: ${r['min_severity']} • SLA: ${r['sla_minutes']} min • Approved by: ${r['approved_by'] ?? 'Medical Board'}',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.canApproveRules)
                Switch(
                  value: isActive,
                  activeThumbColor: AppColors.accentTeal,
                  onChanged: (val) async {
                    await _api.toggleRule(r['rule_code'].toString(), val);
                    _loadAll();
                  },
                )
              else
                ConsultStatusBadge(
                  label: isActive ? 'ACTIVE' : 'PAUSED',
                  color: isActive ? AppColors.accentTeal : AppColors.textMuted,
                ),
            ],
          ),
        );
      },
    );
  }
}
