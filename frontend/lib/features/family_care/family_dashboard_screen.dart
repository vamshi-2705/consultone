import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/navigation/consultone_shell.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/family_care/family_care_api_service.dart';

class FamilyDashboardScreen extends StatefulWidget {
  const FamilyDashboardScreen({super.key});

  @override
  State<FamilyDashboardScreen> createState() => _FamilyDashboardScreenState();
}

class _FamilyDashboardScreenState extends State<FamilyDashboardScreen> {
  final FamilyCareApiService _api = FamilyCareApiService();

  bool _loading = true;
  bool _busy = false;
  String? _error;

  List<Map<String, dynamic>> _linkedPatients = [];
  List<Map<String, dynamic>> _pendingInvites = [];
  String? _selectedPatientId;
  Map<String, dynamic>? _dashboard;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? patientId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.getFamilyDashboard(patientId: patientId ?? _selectedPatientId),
        _api.getPendingInvitesForMe(),
      ]);
      if (!mounted) return;
      final dashRes = results[0] as Map<String, dynamic>;
      final pending = results[1] as List<Map<String, dynamic>>;
      setState(() {
        _linkedPatients =
            List<Map<String, dynamic>>.from(dashRes['linkedPatients'] ?? []);
        _selectedPatientId = dashRes['selectedPatientId']?.toString();
        _dashboard = dashRes['dashboard'] as Map<String, dynamic>?;
        _pendingInvites = pending;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _acceptInvite(String code) async {
    setState(() => _busy = true);
    try {
      await _api.acceptInvite(code);
      if (!mounted) return;
      ConsultToast.show(context, 'Patient care access connected!');
      await _load();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _promptAcceptCode() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgSurface,
        title: const Text('Link Patient with Invite Code or Token'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'FAM-XXXXXX or invite token',
            prefixIcon: Icon(LucideIcons.keyRound, size: 17),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    final val = ctrl.text.trim();
    if (val.toUpperCase().startsWith('FAM-')) {
      await _acceptInvite(val.toUpperCase());
    } else {
      setState(() => _busy = true);
      try {
        await _api.acceptInviteByToken(val);
        if (!mounted) return;
        ConsultToast.show(context, 'Patient care access connected!');
        await _load();
      } catch (e) {
        if (!mounted) return;
        ConsultToast.show(
          context,
          e.toString().replaceFirst('Exception: ', ''),
          isError: true,
        );
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  Future<void> _markRead(String id) async {
    try {
      await _api.markNotificationRead(id);
      await _load();
    } catch (_) {}
  }

  String _fmtDate(dynamic iso) {
    if (iso == null) return '';
    final dt = DateTime.tryParse(iso.toString())?.toLocal();
    if (dt == null) return '';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final dash = _dashboard;
    final profile = dash?['profile'] as Map<String, dynamic>?;
    final consent = dash?['consentStatus'] as Map<String, dynamic>?;
    final activeEr = dash?['activeEr'] as Map<String, dynamic>?;
    final appointments = dash?['appointments'] as List<dynamic>?;
    final reports = dash?['reports'] as List<dynamic>?;
    final timeline = dash?['timeline'] as List<dynamic>?;
    final notifications = dash?['notifications'] as List<dynamic>?;
    final reminders = dash?['reminders'] as List<dynamic>?;

    final unreadCount = (notifications ?? [])
        .where((n) => n is Map && n['read'] != true)
        .length;

    return ConsultOneShell(
      activeRoute: AppRoutes.dashboard,
      role: 'family',
      pageTitle: 'Family Care Dashboard',
      userName: profile != null
          ? 'Caring for ${profile['name']}'
          : 'Family Portal',
      unreadNotifications: unreadCount,
      headerActions: [
        IconButton(
          tooltip: 'Refresh Dashboard',
          onPressed: _loading ? null : () => _load(),
          icon: const Icon(LucideIcons.refreshCw, size: 18),
        ),
      ],
      child: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.brandPrimary),
            )
          : RefreshIndicator(
              onRefresh: () => _load(),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  ConsultPageHeader(
                    breadcrumbs: const ['ConsultOne AI', 'Family Portal'],
                    title: profile != null
                        ? 'Care Circle: ${profile['name']}'
                        : 'Family Care Companion',
                    subtitle:
                        'Read-only clinical status, appointments, reports, and timeline authorized strictly by patient consent.',
                    primaryAction: dash != null
                        ? ElevatedButton.icon(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.familyCare,
                            ),
                            icon:
                                const Icon(LucideIcons.messageSquare, size: 16),
                            label: const Text('Nurse Messages & Reminders'),
                          )
                        : null,
                    secondaryActions: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _promptAcceptCode,
                        icon: const Icon(LucideIcons.userPlus, size: 16),
                        label: const Text('Accept Invite Code'),
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    ConsultInlineAlert(
                      title: 'Access or Sync Error',
                      message: _error!,
                      severity: ConsultAlertSeverity.error,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_pendingInvites.isNotEmpty) ...[
                    _buildPendingInvitesBanner(),
                    const SizedBox(height: 16),
                  ],
                  if (_linkedPatients.isNotEmpty) ...[
                    _buildPatientSwitcher(),
                    const SizedBox(height: 16),
                  ],
                  if (dash == null) ...[
                    ConsultEmptyState(
                      icon: LucideIcons.shieldAlert,
                      title: 'No Active Patient Consent Found',
                      message:
                          'Ask your family member to invite your email from their Patient Dashboard, or enter an invite code above. Any revoked access immediately hides clinical records.',
                      actionLabel: 'Enter Invite Code',
                      onAction: _promptAcceptCode,
                    ),
                  ] else ...[
                    _buildConsentBanner(consent, dash['relation']?.toString()),
                    const SizedBox(height: 18),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 960;
                        final leftCol = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildProfileAndErCard(profile, activeEr),
                            const SizedBox(height: 16),
                            _buildAppointmentsSection(appointments),
                            const SizedBox(height: 16),
                            _buildReportsSection(reports),
                          ],
                        );
                        final rightCol = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildNotificationsSection(notifications),
                            const SizedBox(height: 16),
                            _buildTimelineSection(timeline),
                            const SizedBox(height: 16),
                            _buildRemindersSection(reminders),
                          ],
                        );

                        if (!isWide) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              leftCol,
                              const SizedBox(height: 16),
                              rightCol,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 6, child: leftCol),
                            const SizedBox(width: 18),
                            Expanded(flex: 5, child: rightCol),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildPendingInvitesBanner() {
    return ConsultCard(
      backgroundColor: AppColors.statusInfoSoft,
      borderColor: AppColors.statusInfo.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.mailCheck,
                  size: 18, color: AppColors.statusInfo),
              const SizedBox(width: 8),
              Text(
                'Pending Family Invitations For You',
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final inv in _pendingInvites)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${inv['patient_id']?['name'] ?? 'Patient'} invited you (${inv['relation'] ?? 'Family'}) • Code: ${inv['invite_code']}',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: _busy
                        ? null
                        : () => _acceptInvite(inv['invite_code'].toString()),
                    child: const Text('Accept'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPatientSwitcher() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _linkedPatients.map((lp) {
          final pid = lp['patientId']?.toString() ?? '';
          final selected = pid == _selectedPatientId;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: selected,
              label: Text('${lp['patientName']} (${lp['relation']})'),
              onSelected: (_) => _load(patientId: pid),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildConsentBanner(Map<String, dynamic>? consent, String? relation) {
    final scopes = List<String>.from(consent?['grantedScopes'] ?? const []);
    final approved = consent?['approved'] == true;
    return ConsultCard(
      backgroundColor:
          approved ? AppColors.statusSuccessSoft : AppColors.statusWarningSoft,
      borderColor: (approved ? AppColors.statusSuccess : AppColors.statusWarning)
          .withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                approved ? LucideIcons.shieldCheck : LucideIcons.shieldAlert,
                size: 18,
                color:
                    approved ? AppColors.statusSuccess : AppColors.statusWarning,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  approved
                      ? 'Patient Consent Active • Relation: ${relation ?? 'Family'}'
                      : 'Consent Pending Approval',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (consent?['grantedAt'] != null)
                Text(
                  'Granted ${_fmtDate(consent!['grantedAt'])}',
                  style: GoogleFonts.manrope(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
          if (scopes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: scopes
                  .map(
                    (s) => ConsultStatusBadge(
                      label: s.replaceAll('_', ' ').toUpperCase(),
                      color: AppColors.brandPrimary,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProfileAndErCard(
    Map<String, dynamic>? profile,
    Map<String, dynamic>? activeEr,
  ) {
    final restricted = profile?['restricted'] == true;
    final allergies = List<String>.from(profile?['allergies'] ?? const []);
    final conditions =
        List<String>.from(profile?['chronic_conditions'] ?? const []);
    final meds = List<dynamic>.from(profile?['current_medications'] ?? const []);

    return ConsultCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ConsultSectionHeader(
            title: 'Linked Patient Profile & Status',
          ),
          const SizedBox(height: 12),
          if (restricted)
            _restrictedNotice('Patient profile details')
          else ...[
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _metaChip('Patient', profile?['name']?.toString() ?? '-'),
                _metaChip(
                  'Blood Group',
                  (profile?['blood_group']?.toString() ?? '').isNotEmpty
                      ? profile!['blood_group'].toString()
                      : 'Not listed',
                ),
                if ((profile?['phoneNo']?.toString() ?? '').isNotEmpty)
                  _metaChip('Contact', profile!['phoneNo'].toString()),
              ],
            ),
            if (allergies.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Allergies: ${allergies.join(', ')}',
                style: GoogleFonts.manrope(
                  color: AppColors.statusDanger,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (conditions.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Conditions: ${conditions.join(', ')}',
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ],
            if (meds.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Medications: ${meds.map((m) => m is Map ? '${m['name']} ${m['dosage'] ?? ''}'.trim() : m.toString()).join(' • ')}',
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
          if (activeEr != null) ...[
            const Divider(height: 22),
            Row(
              children: [
                ConsultStatusBadge(
                  label:
                      'ER ${activeEr['status']?.toString().toUpperCase() ?? 'ACTIVE'}',
                  color: activeEr['severity'] == 'critical'
                      ? AppColors.statusDanger
                      : AppColors.statusWarning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${activeEr['hospitalName'] ?? 'Hospital'} • Code ${activeEr['checkInCode'] ?? ''}',
                    style: GoogleFonts.manrope(
                      color: AppColors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAppointmentsSection(List<dynamic>? appointments) {
    return ConsultCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ConsultSectionHeader(
            title: 'Appointments & Consultation Updates',
          ),
          const SizedBox(height: 12),
          if (appointments == null)
            _restrictedNotice('Appointments & consultations')
          else if (appointments.isEmpty)
            Text(
              'No consultations recorded yet.',
              style: GoogleFonts.manrope(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
            )
          else
            for (final item in appointments)
              if (item is Map)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.bgSecondary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item['doctorName'] ?? 'Doctor'} (${item['speciality'] ?? 'Specialist'})',
                              style: GoogleFonts.poppins(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          ConsultStatusBadge(
                            label: (item['status'] ?? 'pending')
                                .toString()
                                .toUpperCase(),
                            color: item['status'] == 'completed' ||
                                    item['status'] == 'resolved'
                                ? AppColors.statusSuccess
                                : AppColors.brandPrimary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${(item['type'] ?? 'consultation').toString().toUpperCase()} • ${_fmtDate(item['createdAt'])}',
                        style: GoogleFonts.manrope(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                      if ((item['patientSummary']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          item['patientSummary'].toString(),
                          style: GoogleFonts.manrope(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _buildReportsSection(List<dynamic>? reports) {
    return ConsultCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ConsultSectionHeader(
            title: 'Permitted Medical Reports',
          ),
          const SizedBox(height: 12),
          if (reports == null)
            _restrictedNotice('Medical reports (require explicit view_reports consent)')
          else if (reports.isEmpty)
            Text(
              'No uploaded medical reports available.',
              style: GoogleFonts.manrope(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
            )
          else
            for (final rep in reports)
              if (rep is Map)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.bgSecondary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.fileText,
                              size: 16, color: AppColors.brandPrimary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              rep['title']?.toString() ?? 'Medical Report',
                              style: GoogleFonts.poppins(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            _fmtDate(rep['report_date'] ?? rep['createdAt']),
                            style: GoogleFonts.manrope(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                      if ((rep['patient_summary']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          rep['patient_summary'].toString(),
                          style: GoogleFonts.manrope(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      if ((rep['file_url']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 6),
                        TextButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse(rep['file_url'].toString()),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(LucideIcons.externalLink, size: 14),
                          label: const Text('Open Uploaded Report'),
                        ),
                      ],
                    ],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _buildNotificationsSection(List<dynamic>? notifications) {
    return ConsultCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ConsultSectionHeader(
            title: 'Care Notifications',
          ),
          const SizedBox(height: 12),
          if (notifications == null)
            _restrictedNotice('Care notifications')
          else if (notifications.isEmpty)
            Text(
              'No notifications right now.',
              style: GoogleFonts.manrope(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
            )
          else
            for (final n in notifications)
              if (n is Map)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    n['read'] == true
                        ? LucideIcons.bell
                        : LucideIcons.bellRing,
                    size: 18,
                    color: n['read'] == true
                        ? AppColors.textMuted
                        : AppColors.brandPrimary,
                  ),
                  title: Text(
                    n['title']?.toString() ?? 'Update',
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight:
                          n['read'] == true ? FontWeight.w500 : FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${n['body'] ?? ''}\n${_fmtDate(n['createdAt'])}',
                    style: GoogleFonts.manrope(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: n['read'] == true
                      ? null
                      : TextButton(
                          onPressed: () => _markRead(n['_id'].toString()),
                          child: const Text('Mark Read'),
                        ),
                ),
        ],
      ),
    );
  }

  Widget _buildTimelineSection(List<dynamic>? timeline) {
    return ConsultCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ConsultSectionHeader(
            title: 'Care Progress Timeline',
          ),
          const SizedBox(height: 12),
          if (timeline == null)
            _restrictedNotice('Patient care timeline')
          else if (timeline.isEmpty)
            Text(
              'No timeline milestones recorded yet.',
              style: GoogleFonts.manrope(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
            )
          else
            for (final ev in timeline.take(12))
              if (ev is Map)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Icon(
                          LucideIcons.activity,
                          size: 14,
                          color: AppColors.brandPrimary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ev['title']?.toString() ?? 'Care Event',
                              style: GoogleFonts.poppins(
                                color: AppColors.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if ((ev['subtitle']?.toString() ?? '').isNotEmpty)
                              Text(
                                ev['subtitle'].toString(),
                                style: GoogleFonts.manrope(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            Text(
                              _fmtDate(ev['timestamp']),
                              style: GoogleFonts.manrope(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _buildRemindersSection(List<dynamic>? reminders) {
    final list = (reminders ?? []).whereType<Map>().toList();
    return ConsultCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConsultSectionHeader(
            title: 'Follow-Up Reminders (${list.length})',
            actionLabel: 'Manage',
            onAction: () =>
                Navigator.pushNamed(context, AppRoutes.familyCare),
          ),
          const SizedBox(height: 8),
          if (list.isEmpty)
            Text(
              'No follow-up reminders scheduled.',
              style: GoogleFonts.manrope(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
            )
          else
            for (final r in list.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      r['status'] == 'completed'
                          ? LucideIcons.checkCircle2
                          : LucideIcons.clock,
                      size: 15,
                      color: r['status'] == 'completed'
                          ? AppColors.statusSuccess
                          : AppColors.statusWarning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${r['title'] ?? 'Reminder'} • ${_fmtDate(r['due_at'])}',
                        style: GoogleFonts.manrope(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _metaChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Text(
        '$label: $value',
        style: GoogleFonts.manrope(
          color: AppColors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _restrictedNotice(String label) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.lock, size: 15, color: AppColors.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$label disabled by patient consent settings.',
              style: GoogleFonts.manrope(
                color: AppColors.textMuted,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
