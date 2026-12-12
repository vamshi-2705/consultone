import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/navigation/consultone_shell.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/super_admin/super_admin_api_service.dart';

class SuperAdminPortalScreen extends StatefulWidget {
  final int initialSection;
  final bool embedded;

  const SuperAdminPortalScreen({
    super.key,
    this.initialSection = 0,
    this.embedded = false,
  });

  @override
  State<SuperAdminPortalScreen> createState() => _SuperAdminPortalScreenState();
}

class _SuperAdminPortalScreenState extends State<SuperAdminPortalScreen> {
  final SuperAdminApiService _api = SuperAdminApiService();
  final TextEditingController _userSearchCtrl = TextEditingController();
  final TextEditingController _auditSearchCtrl = TextEditingController();
  final TextEditingController _settingsCapCtrl = TextEditingController(text: '6');
  final TextEditingController _settingsSlaCtrl = TextEditingController(text: '15');
  final TextEditingController _settingsReasonCtrl = TextEditingController();

  bool _settingsAutoAssign = true;
  bool _settingsAllowOpAssign = true;
  bool _settingsEscalationEnabled = true;
  Map<String, bool> _settingsAgentsEnabled = {
    'greeter': true,
    'watcher': true,
    'comforter': true,
    'commander': true,
  };

  int _section = 0;
  String _scope = 'real'; // 'real' | 'demo' | 'all'
  int _days = 14;
  String _userTypeFilter = 'all';
  bool _loading = true;
  String? _error;
  DateTime? _lastUpdated;
  Timer? _pollTimer;

  Map<String, dynamic> _overview = {};
  Map<String, dynamic> _usersData = {};
  List<Map<String, dynamic>> _hospitals = [];
  Map<String, dynamic> _assignmentsWs = {};
  Map<String, dynamic> _aiAgentsData = {};
  Map<String, dynamic> _opsData = {};
  Map<String, dynamic> _auditData = {};
  Map<String, dynamic> _settingsData = {};

  static const _sectionRoutes = [
    AppRoutes.superAdmin,
    AppRoutes.superAdminUsers,
    AppRoutes.superAdminHospitals,
    AppRoutes.superAdminAssignments,
    AppRoutes.superAdminAiAgents,
    AppRoutes.superAdminOperations,
    AppRoutes.superAdminAudit,
    AppRoutes.superAdminSettings,
  ];

  static const _sectionTitles = [
    'Platform Overview',
    'User Management',
    'Hospitals & Units',
    'Nurse Assignments',
    'AI Agent Monitor',
    'CareLoop Operations',
    'Security & Audit',
    'Platform Settings',
  ];

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection.clamp(0, 7);
    _loadCurrentSection();
    _pollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (mounted) _loadCurrentSection(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _userSearchCtrl.dispose();
    _auditSearchCtrl.dispose();
    _settingsCapCtrl.dispose();
    _settingsSlaCtrl.dispose();
    _settingsReasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentSection({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      switch (_section) {
        case 0:
          _overview = await _api.getOverview(scope: _scope, days: _days);
          break;
        case 1:
          _usersData = await _api.getUsers(
            type: _userTypeFilter,
            scope: _scope,
            search: _userSearchCtrl.text.trim(),
          );
          break;
        case 2:
          _hospitals = await _api.getHospitals();
          break;
        case 3:
          _assignmentsWs = await _api.getAssignmentsWorkspace(scope: _scope);
          break;
        case 4:
          _aiAgentsData = await _api.getAiAgents(scope: _scope);
          break;
        case 5:
          _opsData = await _api.getOperations(scope: _scope);
          break;
        case 6:
          _auditData = await _api.getAuditLogs(
            search: _auditSearchCtrl.text.trim(),
          );
          break;
        case 7:
          _settingsData = await _api.getPlatformSettings();
          if (!silent) {
            final cfg = Map<String, dynamic>.from(
                _settingsData['config'] as Map? ?? {});
            final ap = Map<String, dynamic>.from(
                cfg['assignmentPolicy'] as Map? ?? {});
            final cc = Map<String, dynamic>.from(
                cfg['careLoopConfig'] as Map? ?? {});
            final ac =
                Map<String, dynamic>.from(cfg['aiConfig'] as Map? ?? {});
            final ae = Map<String, dynamic>.from(
                ac['agentsEnabled'] as Map? ?? {});
            _settingsAutoAssign = ap['autoAssignEnabled'] != false;
            _settingsAllowOpAssign = ap['allowOperationalAdminAssign'] != false;
            _settingsEscalationEnabled = cc['escalationEnabled'] != false;
            _settingsCapCtrl.text = '${ap['defaultNurseCapacity'] ?? 6}';
            _settingsSlaCtrl.text = '${cc['defaultSlaMinutes'] ?? 15}';
            _settingsAgentsEnabled = {
              'greeter': ae['greeter'] != false,
              'watcher': ae['watcher'] != false,
              'comforter': ae['comforter'] != false,
              'commander': ae['commander'] != false,
            };
          }
          break;
      }
      if (!mounted) return;
      setState(() {
        _lastUpdated = DateTime.now();
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _switchSection(int idx) {
    setState(() => _section = idx.clamp(0, 7));
    _loadCurrentSection();
  }

  String _fmtTime(DateTime? dt) {
    if (dt == null) return '--:--:--';
    final l = dt.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}:${l.second.toString().padLeft(2, '0')}';
  }

  String _fmtIso(dynamic iso) {
    if (iso == null) return '';
    final dt = DateTime.tryParse(iso.toString());
    if (dt == null) return iso.toString();
    final l = dt.toLocal();
    return '${l.month}/${l.day} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildContent(context);
    if (widget.embedded) return content;

    return ConsultOneShell(
      activeRoute: _sectionRoutes[_section],
      role: 'super_admin',
      pageTitle: 'Owner Command Center • ${_sectionTitles[_section]}',
      userName: 'Platform Owner',
      headerActions: [
        IconButton(
          tooltip: 'Refresh Telemetry',
          onPressed: () => _loadCurrentSection(),
          icon: const Icon(LucideIcons.refreshCw, size: 18),
        ),
      ],
      child: content,
    );
  }

  Widget _buildContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopControlBar(),
        const SizedBox(height: 14),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.accentTeal),
            ),
          )
        else if (_error != null)
          ConsultInlineAlert(
            title: 'Owner Telemetry Error',
            message: _error!,
            severity: ConsultAlertSeverity.error,
          )
        else
          _buildActiveSection(),
      ],
    );
  }

  Widget _buildTopControlBar() {
    return ConsultCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const ConsultStatusBadge(
                label: 'SINGLE IMMUTABLE OWNER',
                color: AppColors.statusWarning,
              ),
              Text(
                'Last sync: ${_fmtTime(_lastUpdated)}',
                style: GoogleFonts.manrope(
                  fontSize: 12,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'real', label: Text('Real Prod')),
                  ButtonSegment(value: 'demo', label: Text('Demo')),
                  ButtonSegment(value: 'all', label: Text('All')),
                ],
                selected: {_scope},
                onSelectionChanged: (s) {
                  setState(() => _scope = s.first);
                  _loadCurrentSection();
                },
              ),
              if (_section == 0)
                DropdownButton<int>(
                  value: _days,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 7, child: Text('7d')),
                    DropdownMenuItem(value: 14, child: Text('14d')),
                    DropdownMenuItem(value: 30, child: Text('30d')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _days = v);
                      _loadCurrentSection();
                    }
                  },
                ),
              OutlinedButton.icon(
                onPressed: () => _loadCurrentSection(),
                icon: const Icon(LucideIcons.refreshCw, size: 14),
                label: const Text('Refresh'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveSection() {
    switch (_section) {
      case 0:
        return _buildOverviewSection();
      case 1:
        return _buildUsersSection();
      case 2:
        return _buildHospitalsSection();
      case 3:
        return _buildAssignmentsSection();
      case 4:
        return _buildAiAgentsSection();
      case 5:
        return _buildOperationsSection();
      case 6:
        return _buildAuditSection();
      case 7:
        return _buildSettingsSection();
      default:
        return _buildOverviewSection();
    }
  }

  // ─── SECTION 0: PLATFORM OVERVIEW ───────────────────────────────────────────

  Widget _buildOverviewSection() {
    final users = Map<String, dynamic>.from(_overview['users'] as Map? ?? {});
    final ops = Map<String, dynamic>.from(_overview['operations'] as Map? ?? {});
    final assign =
        Map<String, dynamic>.from(_overview['assignments'] as Map? ?? {});
    final ai = Map<String, dynamic>.from(_overview['aiHealth'] as Map? ?? {});
    final health =
        Map<String, dynamic>.from(_overview['platformHealth'] as Map? ?? {});
    final sep =
        Map<String, dynamic>.from(_overview['dataSeparation'] as Map? ?? {});
    final depts =
        List<Map<String, dynamic>>.from(_overview['departmentWorkload'] ?? []);
    final nurses =
        List<Map<String, dynamic>>.from(_overview['nurseWorkload'] ?? []);
    final doctors =
        List<Map<String, dynamic>>.from(_overview['doctorWorkload'] ?? []);
    final events =
        List<Map<String, dynamic>>.from(_overview['recentEvents'] ?? []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConsultInlineAlert(
          title: 'Production vs Demo Data Isolation',
          message:
              'Viewing scope: "${_scope.toUpperCase()}". Real Patients in DB: ${sep['realPatients'] ?? 0} | Isolated Demo Patients: ${sep['demoPatients'] ?? 0}. Platform DB: ${health['dbConnected'] == true ? 'Connected' : 'Offline'} | Auto-Assign: ${health['autoAssignEnabled'] == true ? 'ON' : 'OFF'}.',
          severity: _scope == 'demo'
              ? ConsultAlertSeverity.warning
              : ConsultAlertSeverity.info,
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (ctx, c) {
            final cols = c.maxWidth >= 1100
                ? 4
                : c.maxWidth >= 680
                    ? 2
                    : 1;
            const gap = 12.0;
            final cardW = (c.maxWidth - (cols - 1) * gap) / cols;
            final cards = <Widget>[
              ConsultStatCard(
                label: 'Patients (24h Active)',
                value:
                    '${users['totalPatients'] ?? 0} (${users['activePatients24h'] ?? 0})',
                icon: LucideIcons.users,
                accentColor: AppColors.brandPrimary,
              ),
              ConsultStatCard(
                label: 'Doctors (Verified / Pending)',
                value:
                    '${users['verifiedDoctors'] ?? 0} / ${users['unverifiedDoctors'] ?? 0}',
                icon: LucideIcons.stethoscope,
                accentColor: AppColors.brandNavy,
              ),
              ConsultStatCard(
                label: 'Nurses (Avail / Over-Cap)',
                value:
                    '${users['availableNurses'] ?? 0} / ${users['overCapacityNurses'] ?? 0}',
                icon: LucideIcons.heartPulse,
                accentColor: (users['overCapacityNurses'] ?? 0) > 0
                    ? AppColors.statusDanger
                    : AppColors.statusSuccess,
              ),
              ConsultStatCard(
                label: 'Family Accounts / Admins',
                value:
                    '${users['familyAccounts'] ?? 0} / ${users['operationalAdmins'] ?? 0}',
                icon: LucideIcons.shieldCheck,
                accentColor: AppColors.statusInfo,
              ),
              ConsultStatCard(
                label: 'Appointments / ER Waiting',
                value:
                    '${ops['totalAppointments'] ?? 0} / ${ops['activeErSessions'] ?? 0}',
                icon: LucideIcons.calendarClock,
                accentColor: AppColors.statusInfo,
              ),
              ConsultStatCard(
                label: 'Tasks (Open / Overdue)',
                value:
                    '${ops['pendingTasks'] ?? 0} / ${ops['overdueTasks'] ?? 0}',
                icon: LucideIcons.listTodo,
                accentColor: (ops['overdueTasks'] ?? 0) > 0
                    ? AppColors.statusDanger
                    : AppColors.statusWarning,
              ),
              ConsultStatCard(
                label: 'Assignments (Active / Pending)',
                value:
                    '${assign['activeAssignments'] ?? 0} / ${assign['pendingAssignments'] ?? 0}',
                icon: LucideIcons.userCheck,
                accentColor: (assign['pendingAssignments'] ?? 0) > 0
                    ? AppColors.statusWarning
                    : AppColors.statusSuccess,
              ),
              ConsultStatCard(
                label: 'AI Runs / Fallbacks / Alerts',
                value:
                    '${ai['executionsTotal'] ?? 0} / ${ai['deterministicFallbacks'] ?? 0} / ${ops['unacknowledgedAlerts'] ?? 0}',
                icon: LucideIcons.bot,
                accentColor: AppColors.brandPrimary,
              ),
            ];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children:
                  cards.map((w) => SizedBox(width: cardW, child: w)).toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (ctx, c) {
            final wide = c.maxWidth >= 900;
            final left = ConsultCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Nurse Capacity & Workload',
                          style: GoogleFonts.poppins(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                      TextButton(
                        onPressed: () => _switchSection(3),
                        child: const Text('Manage Assignments'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (nurses.isEmpty)
                    Text('No active nurses in current scope.',
                        style: GoogleFonts.manrope(color: AppColors.textMuted))
                  else
                    ...nurses.take(8).map((n) {
                      final active = (n['activePatients'] as num?)?.toInt() ?? 0;
                      final cap =
                          (n['effectiveCapacity'] as num?)?.toInt() ?? 6;
                      final ratio =
                          cap > 0 ? (active / cap).clamp(0.0, 1.0) : 0.0;
                      final over = n['overCapacity'] == true;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${n['name']} • ${n['department']} (${n['availability_status']})',
                                    style: GoogleFonts.manrope(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                ConsultStatusBadge(
                                  label: over
                                      ? 'OVER $active/$cap'
                                      : '$active/$cap',
                                  color: over
                                      ? AppColors.statusDanger
                                      : active >= cap
                                          ? AppColors.statusWarning
                                          : AppColors.statusSuccess,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 6,
                                backgroundColor: AppColors.bgInput,
                                color: over
                                    ? AppColors.statusDanger
                                    : AppColors.brandPrimary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            );

            final right = ConsultCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Departments & Doctor Activity',
                      style: GoogleFonts.poppins(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  if (depts.isEmpty)
                    Text('No ER department traffic recorded in window.',
                        style: GoogleFonts.manrope(
                            fontSize: 12.5, color: AppColors.textMuted))
                  else
                    ...depts.map((d) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${d['department']}'),
                          trailing: Text(
                            'Total ${d['total']} • Wait ${d['waiting']} • Crit ${d['critical']}',
                            style: GoogleFonts.manrope(fontSize: 12),
                          ),
                        )),
                  const Divider(),
                  ...doctors.take(5).map((doc) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(LucideIcons.stethoscope, size: 15),
                        title: Text('${doc['name']} (${doc['speciality']})',
                            style: const TextStyle(fontSize: 13)),
                        trailing: Text('${doc['consultations']} consults',
                            style: const TextStyle(fontSize: 12)),
                      )),
                ],
              ),
            );

            if (!wide) {
              return Column(children: [left, const SizedBox(height: 14), right]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: left),
                const SizedBox(width: 14),
                Expanded(flex: 5, child: right),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        ConsultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Recent Platform CareLoop Events',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              if (events.isEmpty)
                const Text('No CareLoop events recorded for this scope.')
              else
                ...events.take(8).map((ev) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        LucideIcons.activity,
                        size: 16,
                        color: ev['severity'] == 'critical'
                            ? AppColors.statusDanger
                            : AppColors.brandPrimary,
                      ),
                      title: Text(ev['title']?.toString() ?? 'Event',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(ev['description']?.toString() ?? '',
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: Text(_fmtIso(ev['createdAt']),
                          style: const TextStyle(fontSize: 11.5)),
                    )),
            ],
          ),
        ),
      ],
    );
  }

  // ─── SECTION 1: USER MANAGEMENT ─────────────────────────────────────────────

  Widget _buildUsersSection() {
    final patients =
        List<Map<String, dynamic>>.from(_usersData['patients'] ?? []);
    final doctors =
        List<Map<String, dynamic>>.from(_usersData['doctors'] ?? []);
    final nurses = List<Map<String, dynamic>>.from(_usersData['nurses'] ?? []);
    final families =
        List<Map<String, dynamic>>.from(_usersData['families'] ?? []);
    final admins = List<Map<String, dynamic>>.from(_usersData['admins'] ?? []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConsultCard(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _userSearchCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Search user by name or email',
                    prefixIcon: Icon(LucideIcons.search, size: 16),
                  ),
                  onSubmitted: (_) => _loadCurrentSection(),
                ),
              ),
              DropdownButton<String>(
                value: _userTypeFilter,
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All Roles')),
                  DropdownMenuItem(value: 'patient', child: Text('Patients')),
                  DropdownMenuItem(value: 'doctor', child: Text('Doctors')),
                  DropdownMenuItem(value: 'nurse', child: Text('Nurses')),
                  DropdownMenuItem(value: 'family', child: Text('Family')),
                  DropdownMenuItem(value: 'admin', child: Text('Admins')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _userTypeFilter = v);
                    _loadCurrentSection();
                  }
                },
              ),
              ElevatedButton(
                onPressed: () => _loadCurrentSection(),
                child: const Text('Apply Filter'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (doctors.isNotEmpty)
          _userGroupCard('Doctors (${doctors.length})', 'doctor', doctors,
              isDoctorGroup: true),
        if (nurses.isNotEmpty)
          _userGroupCard('Nurses (${nurses.length})', 'nurse', nurses),
        if (patients.isNotEmpty)
          _userGroupCard('Patients (${patients.length})', 'patient', patients),
        if (families.isNotEmpty)
          _userGroupCard(
              'Family Caregivers (${families.length})', 'family', families),
        if (admins.isNotEmpty)
          _userGroupCard(
              'Administrators (${admins.length})', 'admin', admins,
              isAdminGroup: true),
      ],
    );
  }

  Widget _userGroupCard(
    String title,
    String userType,
    List<Map<String, dynamic>> list, {
    bool isDoctorGroup = false,
    bool isAdminGroup = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ConsultCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            ...list.map((u) {
              final id = u['_id'].toString();
              final active = u['isActive'] != false;
              final isOwner = u['admin_tier'] == 'owner_super_admin' ||
                  u['is_owner_immutable'] == true;
              final verified = u['isVerified'] == true;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.bgInput,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              u['name']?.toString() ?? 'User',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600, fontSize: 13.5),
                            ),
                            const SizedBox(width: 8),
                            if (u['is_demo'] == true)
                              const ConsultStatusBadge(
                                  label: 'DEMO', color: AppColors.statusWarning),
                            if (isOwner)
                              const ConsultStatusBadge(
                                  label: 'IMMUTABLE OWNER',
                                  color: AppColors.brandPrimary),
                            if (isDoctorGroup)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: ConsultStatusBadge(
                                  label: verified ? 'VERIFIED' : 'UNVERIFIED',
                                  color: verified
                                      ? AppColors.statusSuccess
                                      : AppColors.statusWarning,
                                ),
                              ),
                          ],
                        ),
                        Text(
                          '${u['email'] ?? ''}${u['department'] != null ? ' • ${u['department']}' : ''}${u['speciality'] != null ? ' • ${u['speciality']}' : ''}',
                          style: GoogleFonts.manrope(
                              fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (isDoctorGroup)
                          OutlinedButton(
                            onPressed: () async {
                              await _api.verifyDoctor(
                                  doctorId: id, isVerified: !verified);
                              _loadCurrentSection();
                            },
                            child: Text(verified ? 'Unverify' : 'Verify'),
                          ),
                        if (isAdminGroup && !isOwner)
                          OutlinedButton(
                            onPressed: () => _openOperationalAdminPermsDialog(u),
                            child: const Text('Permissions'),
                          ),
                        OutlinedButton(
                          onPressed: () => _openUserAuditDialog(
                              userType, id, u['name']?.toString() ?? 'User'),
                          child: const Text('Audit'),
                        ),
                        if (!isOwner)
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: active
                                  ? AppColors.statusDanger
                                  : AppColors.statusSuccess,
                            ),
                            onPressed: () async {
                              await _api.setUserActiveStatus(
                                type: userType,
                                id: id,
                                isActive: !active,
                              );
                              _loadCurrentSection();
                            },
                            child: Text(active ? 'Deactivate' : 'Activate'),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _openUserAuditDialog(
      String type, String id, String name) async {
    final logs = await _api.getUserAudit(type: type, id: id);
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Activity Audit • $name'),
        content: SizedBox(
          width: 480,
          height: 320,
          child: logs.isEmpty
              ? const Center(child: Text('No recent audit entries.'))
              : ListView.builder(
                  itemCount: logs.length,
                  itemBuilder: (_, i) {
                    final l = logs[i];
                    return ListTile(
                      dense: true,
                      title: Text('${l['action']}'),
                      subtitle: Text(
                          'Role: ${l['actorRole'] ?? ''} • Resource: ${l['resourceType'] ?? ''}'),
                      trailing: Text(_fmtIso(l['createdAt'])),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close'))
        ],
      ),
    );
  }

  Future<void> _openOperationalAdminPermsDialog(
      Map<String, dynamic> admin) async {
    final perms = Map<String, dynamic>.from(admin['permissions'] as Map? ?? {});
    bool canAssign = perms['can_manage_assignments'] != false;
    bool canVerify = perms['can_verify_doctors'] != false;
    bool canAudit = perms['can_view_audit'] != false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Operational Permissions • ${admin['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                value: canAssign,
                title: const Text('Allow Nurse Assignment Management'),
                onChanged: (v) => setD(() => canAssign = v),
              ),
              SwitchListTile(
                value: canVerify,
                title: const Text('Allow Doctor Verification'),
                onChanged: (v) => setD(() => canVerify = v),
              ),
              SwitchListTile(
                value: canAudit,
                title: const Text('Allow Audit Log Viewing'),
                onChanged: (v) => setD(() => canAudit = v),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save Permissions')),
          ],
        ),
      ),
    );
    if (saved == true) {
      await _api.updateOperationalAdminPermissions(
        adminId: admin['_id'].toString(),
        canManageAssignments: canAssign,
        canVerifyDoctors: canVerify,
        canViewAudit: canAudit,
      );
      if (mounted) {
        ConsultToast.show(context, 'Operational Admin permissions updated',
            isSuccess: true);
        _loadCurrentSection();
      }
    }
  }

  // ─── SECTION 2: HOSPITAL & DEPARTMENT MANAGEMENT ────────────────────────────

  Widget _buildHospitalsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton.icon(
            onPressed: _openCreateHospitalDialog,
            icon: const Icon(LucideIcons.plus, size: 15),
            label: const Text('Add Hospital'),
          ),
        ),
        const SizedBox(height: 12),
        ..._hospitals.map((h) {
          final stats = Map<String, dynamic>.from(h['stats'] as Map? ?? {});
          final settings =
              Map<String, dynamic>.from(h['settings'] as Map? ?? {});
          final depts =
              List<Map<String, dynamic>>.from(h['departments'] ?? []);
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ConsultCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${h['name']} (${h['code']}) • ${h['city']}',
                          style: GoogleFonts.poppins(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _openEditHospitalDialog(h),
                        icon: const Icon(LucideIcons.settings2, size: 15),
                        label: const Text('Configure Policies & Units'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ConsultStatusBadge(
                        label:
                            'Nurses: ${stats['activeNurses'] ?? 0} | Active Assign: ${stats['activeAssignments'] ?? 0}',
                        color: AppColors.brandPrimary,
                      ),
                      ConsultStatusBadge(
                        label:
                            'Default Cap: ${settings['defaultNurseCapacity'] ?? 6} • Auto-Assign: ${settings['autoAssignEnabled'] != false ? 'ON' : 'OFF'}',
                        color: AppColors.statusInfo,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: depts
                        .map((d) => Chip(
                              label: Text(
                                '${d['name']} (${d['code']}) • Cap ${d['nurseCapacity']} • ${d['autoAssignEnabled'] != false ? 'Auto' : 'Manual'}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Future<void> _openCreateHospitalDialog() async {
    final nameCtrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Hospital'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Hospital Name')),
            const SizedBox(height: 8),
            TextField(
                controller: cityCtrl,
                decoration: const InputDecoration(labelText: 'City')),
            const SizedBox(height: 8),
            TextField(
                controller: codeCtrl,
                decoration:
                    const InputDecoration(labelText: 'Unique Code (e.g. HYD-2)')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create')),
        ],
      ),
    );
    if (ok == true &&
        nameCtrl.text.trim().isNotEmpty &&
        codeCtrl.text.trim().isNotEmpty) {
      await _api.createHospital(
        name: nameCtrl.text.trim(),
        city: cityCtrl.text.trim().isEmpty ? 'Hyderabad' : cityCtrl.text.trim(),
        code: codeCtrl.text.trim(),
      );
      _loadCurrentSection();
    }
  }

  Future<void> _openEditHospitalDialog(Map<String, dynamic> h) async {
    final settings = Map<String, dynamic>.from(h['settings'] as Map? ?? {});
    final depts = List<Map<String, dynamic>>.from(
        (h['departments'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final capCtrl = TextEditingController(
        text: '${settings['defaultNurseCapacity'] ?? 6}');
    bool autoAssign = settings['autoAssignEnabled'] != false;
    bool allowOpAssign = settings['allowOperationalAdminAssign'] != false;
    final newDeptCtrl = TextEditingController();
    final newDeptCapCtrl = TextEditingController(text: '6');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Policies & Units • ${h['name']}'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: capCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Default Hospital Nurse Capacity'),
                  ),
                  SwitchListTile(
                    value: autoAssign,
                    title: const Text('Enable Hybrid Auto-Assignment'),
                    onChanged: (v) => setD(() => autoAssign = v),
                  ),
                  SwitchListTile(
                    value: allowOpAssign,
                    title: const Text('Permit Operational Admin Assignment'),
                    onChanged: (v) => setD(() => allowOpAssign = v),
                  ),
                  const Divider(),
                  ...depts.asMap().entries.map((entry) {
                    final d = entry.value;
                    return Row(
                      children: [
                        Expanded(child: Text('${d['name']} (${d['code']})')),
                        SizedBox(
                          width: 70,
                          child: TextFormField(
                            initialValue: '${d['nurseCapacity'] ?? 6}',
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Cap'),
                            onChanged: (val) {
                              d['nurseCapacity'] = int.tryParse(val) ?? 6;
                            },
                          ),
                        ),
                      ],
                    );
                  }),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: newDeptCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Add Care Unit / Dept'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 65,
                        child: TextField(
                          controller: newDeptCapCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Cap'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.plus),
                        onPressed: () {
                          final nm = newDeptCtrl.text.trim();
                          if (nm.isEmpty) return;
                          setD(() {
                            depts.add({
                              'name': nm,
                              'code': nm
                                  .toUpperCase()
                                  .replaceAll(RegExp(r'[^A-Z0-9]'), '')
                                  .padRight(3, 'X')
                                  .substring(0, 4),
                              'nurseCapacity':
                                  int.tryParse(newDeptCapCtrl.text) ?? 6,
                              'autoAssignEnabled': true,
                              'active': true,
                            });
                            newDeptCtrl.clear();
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save Hospital Config')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _api.updateHospital(
        hospitalId: h['_id'].toString(),
        settings: {
          ...settings,
          'defaultNurseCapacity': int.tryParse(capCtrl.text) ?? 6,
          'autoAssignEnabled': autoAssign,
          'allowOperationalAdminAssign': allowOpAssign,
        },
        departments: depts,
      );
      if (mounted) {
        ConsultToast.show(context, 'Hospital configuration updated',
            isSuccess: true);
        _loadCurrentSection();
      }
    }
  }

  // ─── SECTION 3: NURSE ASSIGNMENT COMMAND & OVERRIDES ────────────────────────

  Widget _buildAssignmentsSection() {
    final assignments = List<Map<String, dynamic>>.from(
        _assignmentsWs['assignments'] ?? []);
    final pending = List<Map<String, dynamic>>.from(
        _assignmentsWs['pendingAssignments'] ?? []);
    final nurses =
        List<Map<String, dynamic>>.from(_assignmentsWs['nurses'] ?? []);
    final patients =
        List<Map<String, dynamic>>.from(_assignmentsWs['patients'] ?? []);

    final activeList =
        assignments.where((a) => a['status'] == 'active').toList();
    final historyList =
        assignments.where((a) => a['status'] != 'active').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConsultCard(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Pending Queue: ${pending.length} • Active 1:1 Assignments: ${activeList.length} • Reassignment History: ${historyList.length}',
                  style: GoogleFonts.poppins(
                      fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _openManualOverrideDialog(
                  patients: patients,
                  nurses: nurses,
                ),
                icon: const Icon(LucideIcons.userCog, size: 15),
                label: const Text('Assign / Override Nurse'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (pending.isNotEmpty)
          ConsultCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pending & Coverage-Requested Patients',
                    style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.statusDanger)),
                const SizedBox(height: 8),
                ...pending.map((p) {
                  final pat =
                      p['patient_id'] as Map<String, dynamic>? ?? {};
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                        '${pat['name'] ?? 'Patient'} • ${p['department']} (${p['trigger_source']})'),
                    subtitle: Text('${p['reason'] ?? ''}'),
                    trailing: Wrap(
                      spacing: 6,
                      children: [
                        OutlinedButton(
                          onPressed: () async {
                            await _api.autoTriggerAssignment(
                              patientId: pat['_id'].toString(),
                              department:
                                  p['department']?.toString() ?? 'General Care',
                            );
                            _loadCurrentSection();
                          },
                          child: const Text('Auto-Try'),
                        ),
                        ElevatedButton(
                          onPressed: () => _openManualOverrideDialog(
                            patients: patients,
                            nurses: nurses,
                            preselectedPatientId: pat['_id']?.toString(),
                          ),
                          child: const Text('Assign'),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        if (pending.isNotEmpty) const SizedBox(height: 14),
        ConsultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nurse Roster, Shifts & Configurable Capacity',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              ...nurses.map((n) {
                final over = n['overCapacity'] == true;
                final sched =
                    Map<String, dynamic>.from(n['shift_schedule'] as Map? ?? {});
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.bgInput,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(
                      color: over
                          ? AppColors.statusDanger
                          : AppColors.borderSubtle,
                    ),
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${n['name']} • ${n['department']}',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600, fontSize: 13.5),
                          ),
                          Text(
                            'Load: ${n['activePatients']}/${n['effectiveCapacity']} • Shift: ${sched['shift_name'] ?? 'Day'} • Status: ${n['availability_status']}',
                            style: GoogleFonts.manrope(
                                fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (over)
                            const ConsultStatusBadge(
                                label: 'OVER CAPACITY',
                                color: AppColors.statusDanger),
                          OutlinedButton.icon(
                            onPressed: () => _openNurseConfigDialog(n),
                            icon: const Icon(LucideIcons.slidersHorizontal,
                                size: 14),
                            label: const Text('Capacity & Shift'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ConsultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Active 1:1 Assignments (${activeList.length})',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              if (activeList.isEmpty)
                const Text('No active assignments in this scope.')
              else
                ...activeList.map((a) {
                  final pat = a['patient_id'] as Map<String, dynamic>? ?? {};
                  final nur = a['nurse_id'] as Map<String, dynamic>? ?? {};
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${pat['name'] ?? ''}  →  ${nur['name'] ?? ''}'),
                    subtitle: Text(
                      'Source: ${a['assignment_source']} • Dept: ${a['department']}${a['override_flag'] == true ? ' • OVERRIDE' : ''}${a['coverage_required'] == true ? ' • COVERAGE NEEDED' : ''}',
                    ),
                    trailing: TextButton(
                      onPressed: () => _openManualOverrideDialog(
                        patients: patients,
                        nurses: nurses,
                        preselectedPatientId: pat['_id']?.toString(),
                        hasActiveAssignment: true,
                      ),
                      child: const Text('Override'),
                    ),
                  );
                }),
              if (historyList.isNotEmpty) ...[
                const Divider(),
                Text('Reassignment Audit History (${historyList.length})',
                    style: GoogleFonts.poppins(
                        fontSize: 13.5, fontWeight: FontWeight.w600)),
                ...historyList.take(8).map((h) {
                  final pat = h['patient_id'] as Map<String, dynamic>? ?? {};
                  final nur = h['nurse_id'] as Map<String, dynamic>? ?? {};
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${pat['name']} (prev: ${nur['name']})'),
                    subtitle: Text('Reason: ${h['reassignment_reason'] ?? ''}'),
                    trailing: Text(_fmtIso(h['ended_at'] ?? h['assigned_at'])),
                  );
                }),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openManualOverrideDialog({
    required List<Map<String, dynamic>> patients,
    required List<Map<String, dynamic>> nurses,
    String? preselectedPatientId,
    bool hasActiveAssignment = false,
  }) async {
    String? selPat = preselectedPatientId ??
        (patients.isNotEmpty ? patients.first['_id']?.toString() : null);
    String? selNurse =
        nurses.isNotEmpty ? nurses.first['_id']?.toString() : null;
    final reasonCtrl = TextEditingController();
    bool confirmed = !hasActiveAssignment;

    final submit = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(hasActiveAssignment
              ? 'Owner Override Primary Nurse'
              : 'Assign Primary Nurse'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selPat,
                  decoration: const InputDecoration(labelText: 'Patient'),
                  items: patients
                      .map((p) => DropdownMenuItem(
                            value: p['_id'].toString(),
                            child: Text('${p['name']} (${p['email']})'),
                          ))
                      .toList(),
                  onChanged: (v) => setD(() => selPat = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selNurse,
                  decoration: const InputDecoration(labelText: 'Target Nurse'),
                  items: nurses
                      .map((n) => DropdownMenuItem(
                            value: n['_id'].toString(),
                            child: Text(
                              '${n['name']} (${n['activePatients']}/${n['effectiveCapacity']} • ${n['availability_status']})',
                            ),
                          ))
                      .toList(),
                  onChanged: (v) => setD(() => selNurse = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Mandatory Reason (logged to AuditLog)',
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: confirmed,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Confirm Owner override (notifies patient & affected nurses)',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  onChanged: (v) => setD(() => confirmed = v == true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: (!confirmed ||
                      selPat == null ||
                      selNurse == null ||
                      reasonCtrl.text.trim().length < 3)
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Apply Assignment'),
            ),
          ],
        ),
      ),
    );
    if (submit == true && selPat != null && selNurse != null) {
      await _api.assignOrOverrideNurse(
        patientId: selPat!,
        nurseId: selNurse!,
        reason: reasonCtrl.text.trim(),
        confirmOverride: true,
      );
      if (mounted) {
        ConsultToast.show(context, 'Owner assignment updated & audited',
            isSuccess: true);
        _loadCurrentSection();
      }
    }
  }

  Future<void> _openNurseConfigDialog(Map<String, dynamic> nurse) async {
    String status =
        nurse['availability_status']?.toString() ?? 'available';
    final capCtrl = TextEditingController(
        text: '${nurse['max_patient_capacity'] ?? nurse['effectiveCapacity'] ?? 6}');
    final deptCtrl = TextEditingController(
        text: nurse['department']?.toString() ?? 'General Care');
    final reasonCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Nurse Capacity & Shift • ${nurse['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Availability Status'),
                items: const [
                  DropdownMenuItem(value: 'available', child: Text('Available')),
                  DropdownMenuItem(value: 'busy', child: Text('Busy')),
                  DropdownMenuItem(value: 'at_capacity', child: Text('At Capacity')),
                  DropdownMenuItem(value: 'off_duty', child: Text('Off Duty (flags coverage)')),
                  DropdownMenuItem(value: 'on_leave', child: Text('On Leave (flags coverage)')),
                  DropdownMenuItem(
                      value: 'temporarily_unavailable',
                      child: Text('Temporarily Unavailable (flags coverage)')),
                ],
                onChanged: (v) {
                  if (v != null) setD(() => status = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: capCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Max Patient Capacity'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: deptCtrl,
                decoration: const InputDecoration(labelText: 'Department / Unit'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'Audit Note'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _api.updateNurseOperational(
        nurseId: nurse['_id'].toString(),
        availabilityStatus: status,
        maxPatientCapacity: int.tryParse(capCtrl.text),
        department: deptCtrl.text.trim(),
        reason: reasonCtrl.text.trim(),
      );
      if (mounted) {
        ConsultToast.show(context, 'Nurse shift & capacity updated',
            isSuccess: true);
        _loadCurrentSection();
      }
    }
  }

  // ─── SECTION 4: AI AGENT MONITORING ─────────────────────────────────────────

  Widget _buildAiAgentsSection() {
    final cards = List<Map<String, dynamic>>.from(
        _aiAgentsData['agentCards'] ?? []);
    final logs = List<Map<String, dynamic>>.from(
        _aiAgentsData['recentLogs'] ?? []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConsultInlineAlert(
          title:
              'Gemini API: ${_aiAgentsData['geminiConfigured'] == true ? 'Configured & Live' : 'Offline — Deterministic Safety Fallback Active'}',
          message: _aiAgentsData['safetyNotice']?.toString() ??
              'AI agents never replace clinicians.',
          severity: _aiAgentsData['geminiConfigured'] == true
              ? ConsultAlertSeverity.info
              : ConsultAlertSeverity.warning,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((a) {
            return SizedBox(
              width: 260,
              child: ConsultCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(a['agent'].toString().toUpperCase(),
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w700)),
                        ConsultStatusBadge(
                          label: a['enabled'] == true ? 'ACTIVE' : 'FALLBACK',
                          color: a['enabled'] == true
                              ? AppColors.statusSuccess
                              : AppColors.statusWarning,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('Total Runs: ${a['totalExecutions']}'),
                    Text('AI Success: ${a['successCount']}'),
                    Text('Deterministic Fallbacks: ${a['fallbackCount']}'),
                    Text('Avg Latency: ${a['avgLatencyMs']} ms'),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        ConsultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Recent AI Execution Logs (${logs.length})',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              if (logs.isEmpty)
                const Text('No agent execution logs yet.')
              else
                ...logs.take(20).map((l) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          '${l['agent_name']} • ${l['status']} (${l['model_used']})'),
                      subtitle: Text('${l['suggestion_preview'] ?? ''}',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Text('${l['latency_ms']}ms'),
                    )),
            ],
          ),
        ),
      ],
    );
  }

  // ─── SECTION 5: CARELOOP OPERATIONS ─────────────────────────────────────────

  Widget _buildOperationsSection() {
    final tasks = List<Map<String, dynamic>>.from(_opsData['tasks'] ?? []);
    final handoffs =
        List<Map<String, dynamic>>.from(_opsData['handoffs'] ?? []);
    final er = List<Map<String, dynamic>>.from(_opsData['erSessions'] ?? []);
    final alerts = List<Map<String, dynamic>>.from(_opsData['alerts'] ?? []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConsultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CareLoop Tasks (${tasks.length}) & ER Alerts (${alerts.length})',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              ...tasks.take(15).map((t) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${t['title']} (${t['status']})'),
                    subtitle: Text(
                        'Assigned: ${t['assigned_to_name'] ?? t['assigned_role']} • Priority: ${t['priority']}'),
                    trailing: Text(_fmtIso(t['due_at'])),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ConsultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Clinical Handoffs (${handoffs.length}) & ER Queue (${er.length})',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              ...handoffs.take(10).map((h) {
                final pat = h['patient_id'] as Map<String, dynamic>? ?? {};
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                      '${pat['name'] ?? 'Patient'} • ${h['status']} (${h['handoff_type'] ?? 'shift'})'),
                  subtitle: Text(
                      'From: ${h['from_nurse_name'] ?? h['generated_by_name'] ?? ''} → To: ${h['target_doctor_name'] ?? 'Shift'}'),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  // ─── SECTION 6: SECURITY & AUDIT CENTER ─────────────────────────────────────

  Widget _buildAuditSection() {
    final summary =
        Map<String, dynamic>.from(_auditData['summary'] as Map? ?? {});
    final logs = List<Map<String, dynamic>>.from(_auditData['logs'] ?? []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 220,
              child: ConsultStatCard(
                label: 'Failed / Denied Auth',
                value: '${summary['failedAuthCount'] ?? 0}',
                icon: LucideIcons.shieldAlert,
                accentColor: AppColors.statusDanger,
              ),
            ),
            SizedBox(
              width: 220,
              child: ConsultStatCard(
                label: 'Assignment Overrides',
                value: '${summary['overrideCount'] ?? 0}',
                icon: LucideIcons.userCog,
                accentColor: AppColors.statusWarning,
              ),
            ),
            SizedBox(
              width: 220,
              child: ConsultStatCard(
                label: 'Consent & Access Changes',
                value: '${summary['consentEventsCount'] ?? 0}',
                icon: LucideIcons.shieldCheck,
                accentColor: AppColors.brandPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ConsultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _auditSearchCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Search Audit Actions / Roles',
                        prefixIcon: Icon(LucideIcons.search, size: 16),
                      ),
                      onSubmitted: (_) => _loadCurrentSection(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => _loadCurrentSection(),
                    child: const Text('Filter'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...logs.take(40).map((l) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${l['action']}',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        'Actor Role: ${l['actorRole'] ?? ''} • Resource: ${l['resourceType'] ?? ''}'),
                    trailing: Text(_fmtIso(l['createdAt']),
                        style: const TextStyle(fontSize: 11.5)),
                  )),
            ],
          ),
        ),
      ],
    );
  }

  // ─── SECTION 7: PLATFORM SETTINGS ───────────────────────────────────────────

  Widget _buildSettingsSection() {
    return ConsultCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Owner-Controlled Global Platform Policies',
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _settingsAutoAssign,
            title: const Text('Enable Automatic Nurse Assignment Engine'),
            onChanged: (v) => setState(() => _settingsAutoAssign = v),
          ),
          SwitchListTile(
            value: _settingsAllowOpAssign,
            title: const Text(
                'Permit Operational Hospital Admins to Assign Nurses'),
            onChanged: (v) => setState(() => _settingsAllowOpAssign = v),
          ),
          SwitchListTile(
            value: _settingsEscalationEnabled,
            title: const Text('Enable Automated CareLoop SLA Escalations'),
            onChanged: (v) => setState(() => _settingsEscalationEnabled = v),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _settingsCapCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Default Global Nurse Capacity'),
                ),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _settingsSlaCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Default CareLoop SLA (minutes)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('AI Agent Enable Toggles (Clinical Fallback Always Active)',
              style: GoogleFonts.manrope(
                  fontSize: 12.5, fontWeight: FontWeight.w700)),
          Wrap(
            spacing: 10,
            children: ['greeter', 'watcher', 'comforter', 'commander']
                .map((ag) => FilterChip(
                      label: Text(ag.toUpperCase()),
                      selected: _settingsAgentsEnabled[ag] != false,
                      onSelected: (v) =>
                          setState(() => _settingsAgentsEnabled[ag] = v),
                    ))
                .toList(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _settingsReasonCtrl,
            decoration: const InputDecoration(
              labelText: 'Mandatory Audit Reason for Settings Change',
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () async {
              if (_settingsReasonCtrl.text.trim().length < 3) {
                ConsultToast.show(
                  context,
                  'Enter an audit reason (min 3 chars) to confirm policy update.',
                  isError: true,
                );
                return;
              }
              final ok = await showConsultConfirmDialog(
                context,
                title: 'Confirm Platform Settings Update',
                message:
                    'Apply these owner-level policies across ConsultOne AI?',
                confirmLabel: 'Confirm & Audit',
              );
              if (!ok || !mounted) return;
              await _api.updatePlatformSettings(
                reason: _settingsReasonCtrl.text.trim(),
                assignmentPolicy: {
                  'autoAssignEnabled': _settingsAutoAssign,
                  'allowOperationalAdminAssign': _settingsAllowOpAssign,
                  'defaultNurseCapacity':
                      int.tryParse(_settingsCapCtrl.text) ?? 6,
                },
                careLoopConfig: {
                  'escalationEnabled': _settingsEscalationEnabled,
                  'defaultSlaMinutes':
                      int.tryParse(_settingsSlaCtrl.text) ?? 15,
                },
                aiConfig: {
                  'agentsEnabled': _settingsAgentsEnabled,
                },
              );
              if (!mounted) return;
              _settingsReasonCtrl.clear();
              ConsultToast.show(context, 'Platform settings saved & audited',
                  isSuccess: true);
              _loadCurrentSection();
            },
            icon: const Icon(LucideIcons.save, size: 16),
            label: const Text('Save Confirmed Owner Settings'),
          ),
        ],
      ),
    );
  }
}
