import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/family_care/family_care_api_service.dart';

class FamilyCareHubScreen extends StatefulWidget {
  final bool embedded;
  const FamilyCareHubScreen({super.key, this.embedded = false});

  @override
  State<FamilyCareHubScreen> createState() => _FamilyCareHubScreenState();
}

class _FamilyCareHubScreenState extends State<FamilyCareHubScreen>
    with SingleTickerProviderStateMixin {
  static const Color kPrimary = AppColors.brandPrimary;
  static const Color kBg = AppColors.bgPrimary;
  static const Color kSurface = AppColors.bgSurface;
  static const Color kSurfaceLight = AppColors.bgSurfaceElevated;
  static const Color kTeal = AppColors.statusSuccess;
  static const Color kAmber = AppColors.statusWarning;
  static const Color kRed = AppColors.statusDanger;

  final FamilyCareApiService _api = FamilyCareApiService();
  late TabController _tabCtrl;

  bool _loading = true;
  bool _busy = false;
  String? _error;

  String? _selfId;
  String? _activePatientId;
  bool _isFamilyRole = false;
  List<Map<String, dynamic>> _myCaregivers = [];
  List<Map<String, dynamic>> _caringFor = [];

  Map<String, dynamic>? _statusData;
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _reminders = [];
  List<Map<String, dynamic>> _notifications = [];

  final TextEditingController _msgCtrl = TextEditingController();
  bool _urgentMsg = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    _loadAccessAndActivePatient();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAccessAndActivePatient() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final access = await _api.getAccessOverview();
      if (!mounted) return;
      _selfId = access['selfId']?.toString();
      _isFamilyRole = access['role']?.toString() == 'family';
      _myCaregivers = List<Map<String, dynamic>>.from(
        access['myCaregivers'] ?? [],
      );
      _caringFor = List<Map<String, dynamic>>.from(access['caringFor'] ?? []);

      if (_isFamilyRole) {
        final pat = _caringFor.isNotEmpty ? _caringFor.first['patient_id'] : null;
        final firstPid = pat is Map ? pat['_id']?.toString() : null;
        _activePatientId ??= firstPid;
      } else {
        _activePatientId ??= _selfId;
      }
      await _loadActivePatientDetails();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadActivePatientDetails() async {
    final pid = _activePatientId;
    if (pid == null || pid.isEmpty) return;

    final notifsFuture = _api.getNotifications();
    Map<String, dynamic>? status;
    List<Map<String, dynamic>> msgs = [];
    List<Map<String, dynamic>> rems = [];

    try {
      status = await _api.getPatientStatus(pid);
    } catch (_) {}
    try {
      msgs = await _api.getMessages(pid);
    } catch (_) {}
    try {
      rems = await _api.getReminders(pid);
    } catch (_) {}

    final allNotifs = await notifsFuture;
    if (!mounted) return;
    setState(() {
      _statusData = status;
      _messages = msgs;
      _reminders = rems;
      _notifications = allNotifs;
    });
  }

  Future<void> _createInviteDialog() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final relCtrl = TextEditingController(text: 'Family');
    final phoneCtrl = TextEditingController();
    bool viewProfile = true;
    bool viewAppointments = true;
    bool viewReports = false;
    bool viewTimeline = true;
    bool viewNotifications = true;
    bool msgNurse = true;
    bool manageRem = true;
    bool explicitConsent = true;
    String? formErr;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: kSurface,
          title: Text(
            'Invite Family Member',
            style: GoogleFonts.poppins(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Family Member Name *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Family Member Email *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: relCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Relation (Spouse, Parent, Child)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Phone Number (optional)'),
                ),
                if (formErr != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    formErr!,
                    style: const TextStyle(color: kRed, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 10),
                SwitchListTile(
                  value: viewProfile,
                  activeThumbColor: kPrimary,
                  title: const Text('View Patient Profile & Meds',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  onChanged: (v) => setDlg(() => viewProfile = v),
                ),
                SwitchListTile(
                  value: viewAppointments,
                  activeThumbColor: kPrimary,
                  title: const Text('View Appointments & Updates',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  onChanged: (v) => setDlg(() => viewAppointments = v),
                ),
                SwitchListTile(
                  value: viewReports,
                  activeThumbColor: kPrimary,
                  title: const Text('View Permitted Medical Reports',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  onChanged: (v) => setDlg(() => viewReports = v),
                ),
                SwitchListTile(
                  value: viewTimeline,
                  activeThumbColor: kPrimary,
                  title: const Text('View Care Progress Timeline',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  onChanged: (v) => setDlg(() => viewTimeline = v),
                ),
                SwitchListTile(
                  value: msgNurse,
                  activeThumbColor: kPrimary,
                  title: const Text('Message Nursing Desk',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  onChanged: (v) => setDlg(() => msgNurse = v),
                ),
                SwitchListTile(
                  value: manageRem,
                  activeThumbColor: kPrimary,
                  title: const Text('Manage Follow-up Reminders',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  onChanged: (v) => setDlg(() => manageRem = v),
                ),
                CheckboxListTile(
                  value: explicitConsent,
                  activeColor: kPrimary,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'I explicitly approve sharing the selected scopes with this family member (revocable anytime).',
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
                  ),
                  onChanged: (v) => setDlg(() => explicitConsent = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimary,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final email = emailCtrl.text.trim();
                if (nameCtrl.text.trim().isEmpty || !email.contains('@')) {
                  setDlg(() => formErr = 'Enter both a name and valid email.');
                  return;
                }
                if (!explicitConsent) {
                  setDlg(() => formErr = 'Confirm explicit patient consent.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Send Invite & Link',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;

    setState(() => _busy = true);
    try {
      final res = await _api.createInvite(
        caregiverName: nameCtrl.text.trim(),
        caregiverEmail: emailCtrl.text.trim().toLowerCase(),
        relation: relCtrl.text.trim(),
        caregiverPhone: phoneCtrl.text.trim(),
        explicitConsent: explicitConsent,
        permissions: {
          'view_status': viewProfile || viewTimeline || viewNotifications,
          'view_profile': viewProfile,
          'view_appointments': viewAppointments,
          'view_reports': viewReports,
          'view_timeline': viewTimeline,
          'view_notifications': viewNotifications,
          'message_nurse': msgNurse,
          'manage_reminders': manageRem,
        },
      );
      if (!mounted) return;
      final code = res['link']?['invite_code']?.toString() ?? '';
      final url = res['inviteUrl']?.toString() ?? '';
      await _loadAccessAndActivePatient();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: kSurface,
          title: const Text('Time-Limited Invite Ready (48h)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Share this secure invitation link with ${emailCtrl.text.trim()} so they can create or link their own Family Portal account:',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 10),
              SelectableText(
                url.isNotEmpty ? url : code,
                style: const TextStyle(
                  color: kPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Invite Code: $code',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy Link'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: url.isNotEmpty ? url : code));
                _showSnack('Invitation link copied', kTeal);
              },
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _acceptInviteDialog() async {
    final codeCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Enter Family Invite Code',
            style: TextStyle(color: AppColors.textPrimary)),
        content: TextField(
          controller: codeCtrl,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('e.g. FAM-AB12CD'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: kPrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Connect', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (ok != true || codeCtrl.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final res = await _api.acceptInvite(codeCtrl.text.trim());
      if (!mounted) return;
      final patId = res['link']?['patient_id']?['_id']?.toString();
      if (patId != null) _activePatientId = patId;
      await _loadAccessAndActivePatient();
      if (!mounted) return;
      _showSnack('Connected to family member care!', kTeal);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeLink(String linkId) async {
    final ok = await showConsultConfirmDialog(
      context,
      title: 'Revoke Family Access',
      message:
          'This caregiver will immediately lose access to your health status, nurse messages, and reminders.',
      confirmLabel: 'Revoke Access',
      destructive: true,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await _api.updateLink(linkId, status: 'revoked');
      if (!mounted) return;
      _showSnack('Family access revoked', kAmber);
      await _loadAccessAndActivePatient();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendNurseMessage() async {
    final pid = _activePatientId;
    final text = _msgCtrl.text.trim();
    if (pid == null || text.isEmpty || _busy) return;
    _msgCtrl.clear();

    setState(() => _busy = true);
    try {
      await _api.sendMessage(patientId: pid, message: text, urgent: _urgentMsg);
      setState(() => _urgentMsg = false);
      await _loadActivePatientDetails();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addReminderDialog() async {
    final pid = _activePatientId;
    if (pid == null) return;
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String type = 'follow_up';
    int daysAhead = 1;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: kSurface,
          title: const Text('Add Follow-Up Reminder',
              style: TextStyle(color: AppColors.textPrimary)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Reminder Title'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  dropdownColor: kSurface,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Type'),
                  items: const [
                    DropdownMenuItem(value: 'follow_up', child: Text('Follow-Up Visit')),
                    DropdownMenuItem(value: 'appointment', child: Text('Appointment')),
                    DropdownMenuItem(value: 'lab_test', child: Text('Lab Test')),
                    DropdownMenuItem(value: 'medication', child: Text('Medication Check')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) => setDlg(() => type = v ?? 'follow_up'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: daysAhead,
                  dropdownColor: kSurface,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Schedule'),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Today (in 2 hours)')),
                    DropdownMenuItem(value: 1, child: Text('Tomorrow')),
                    DropdownMenuItem(value: 3, child: Text('In 3 Days')),
                    DropdownMenuItem(value: 7, child: Text('In 1 Week')),
                  ],
                  onChanged: (v) => setDlg(() => daysAhead = v ?? 1),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Notes (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (ok != true || titleCtrl.text.trim().isEmpty) return;
    final due = daysAhead == 0
        ? DateTime.now().add(const Duration(hours: 2))
        : DateTime.now().add(Duration(days: daysAhead));

    setState(() => _busy = true);
    try {
      await _api.createReminder(
        patientId: pid,
        title: titleCtrl.text.trim(),
        notes: notesCtrl.text.trim(),
        reminderType: type,
        dueAtIso: due.toIso8601String(),
      );
      await _loadActivePatientDetails();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount =
        _notifications.where((n) => n['read'] != true).length;

    final tabBar = TabBar(
      controller: _tabCtrl,
      indicatorColor: kPrimary,
      labelColor: kPrimary,
      unselectedLabelColor: AppColors.textSecondary,
      isScrollable: true,
      tabs: [
        Tab(text: unreadCount > 0 ? 'Status ($unreadCount)' : 'Status'),
        const Tab(text: 'Nurse Chat'),
        const Tab(text: 'Reminders'),
        const Tab(text: 'Family Access'),
      ],
    );

    final mainStack = Stack(
      children: [
        _loading
            ? const Padding(
                padding: EdgeInsets.all(20),
                child: ConsultSkeletonList(count: 4),
              )
            : _error != null
                ? Center(
                    child: ConsultMaxWidthContainer(
                      maxWidth: 520,
                      child: ConsultErrorState(
                        message: _error!,
                        onRetry: _loadAccessAndActivePatient,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      if (_caringFor.isNotEmpty) _buildPatientSwitcher(),
                      Expanded(
                        child: TabBarView(
                          controller: _tabCtrl,
                          children: [
                            _buildStatusTab(),
                            _buildNurseChatTab(),
                            _buildRemindersTab(),
                            _buildAccessTab(),
                          ],
                        ),
                      ),
                    ],
                  ),
        if (_busy)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(color: kTeal, backgroundColor: kBg),
          ),
      ],
    );

    if (widget.embedded) {
      return Container(
        color: kBg,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: ConsultMaxWidthContainer(
                padding: EdgeInsets.zero,
                child: ConsultPageHeader(
                  breadcrumbs: const ['ConsultOne AI', 'Patient Care', 'Family Care'],
                  title: 'Family Care Circle',
                  subtitle: _activePatientId == _selfId
                      ? 'Authorize family caregivers, share live status updates & coordinate reminders'
                      : 'Caring for ${_statusData?['patient']?['name'] ?? 'Family Member'}',
                  primaryAction: OutlinedButton.icon(
                    onPressed: _acceptInviteDialog,
                    icon: const Icon(LucideIcons.qrCode, size: 16),
                    label: const Text('Enter Invite Code'),
                  ),
                  secondaryActions: [
                    IconButton(
                      tooltip: 'Refresh',
                      icon: const Icon(LucideIcons.refreshCw, size: 18),
                      onPressed: _loadAccessAndActivePatient,
                    ),
                  ],
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
              ),
              child: tabBar,
            ),
            Expanded(child: mainStack),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kSurface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Family Care Circle',
              style: GoogleFonts.poppins(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              _activePatientId == _selfId
                  ? 'Viewing: My Care'
                  : 'Caring for: ${_statusData?['patient']?['name'] ?? 'Family Member'}',
              style: GoogleFonts.manrope(
                color: kPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Accept Invite Code',
            icon: const Icon(LucideIcons.qrCode, color: kPrimary),
            onPressed: _acceptInviteDialog,
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(LucideIcons.refreshCw, color: AppColors.textPrimary),
            onPressed: _loadAccessAndActivePatient,
          ),
        ],
        bottom: tabBar,
      ),
      body: mainStack,
    );
  }

  Widget _buildPatientSwitcher() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        color: kSurface,
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (!_isFamilyRole) ...[
              ChoiceChip(
                label: const Text('My Care'),
                selected: _activePatientId == _selfId,
                selectedColor: kPrimary,
                backgroundColor: kSurfaceLight,
                labelStyle: TextStyle(
                  color: _activePatientId == _selfId
                      ? Colors.white
                      : AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) {
                  setState(() => _activePatientId = _selfId);
                  _loadActivePatientDetails();
                },
              ),
              const SizedBox(width: 8),
            ],
            ..._caringFor.map((link) {
              final pat = link['patient_id'] as Map<String, dynamic>? ?? {};
              final pid = pat['_id']?.toString() ?? '';
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('${pat['name'] ?? 'Family'} (${link['relation']})'),
                  selected: _activePatientId == pid,
                  selectedColor: kPrimary,
                  backgroundColor: kSurfaceLight,
                  labelStyle: TextStyle(
                    color: _activePatientId == pid
                        ? Colors.white
                        : AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) {
                    setState(() => _activePatientId = pid);
                    _loadActivePatientDetails();
                  },
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusTab() {
    final activeEr = _statusData?['activeEr'] as Map<String, dynamic>?;
    final consults = List<Map<String, dynamic>>.from(
      _statusData?['recentConsultations'] ?? [],
    );

    return RefreshIndicator(
      onRefresh: _loadActivePatientDetails,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (activeEr != null)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: kSurfaceLight,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kRed.withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Active ER Check-in: ${activeEr['checkInCode']}',
                    style: GoogleFonts.poppins(
                      color: kRed,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${activeEr['hospitalName']} • Status: ${activeEr['status']}'
                    ' • Severity: ${activeEr['severity']}'
                    '${activeEr['queue_position'] != null ? " • Queue #${activeEr['queue_position']}" : ""}',
                    style: GoogleFonts.manrope(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          if (consults.isNotEmpty) ...[
            Text(
              'Recent Consultations',
              style: GoogleFonts.poppins(
                color: kPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ...consults.map(
              (c) => Card(
                color: kSurface,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.borderSubtle),
                ),
                child: ListTile(
                  leading: const Icon(Icons.medical_services, color: kPrimary),
                  title: Text(
                    'Dr. ${c['doctorName']}',
                    style: const TextStyle(color: AppColors.textPrimary),
                  ),
                  subtitle: Text(
                    '${c['type']} • Status: ${c['status']}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Text(
            'Status Notifications',
            style: GoogleFonts.poppins(
              color: kPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (_notifications.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Text(
                'No status notifications yet.',
                style: GoogleFonts.manrope(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            )
          else
            ..._notifications.map((n) {
              final read = n['read'] == true;
              return Card(
                color: read ? kSurface : AppColors.accentTealSoft,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.borderSubtle),
                ),
                child: ListTile(
                  leading: Icon(
                    Icons.notifications_active,
                    color: read ? AppColors.textMuted : kAmber,
                  ),
                  title: Text(
                    n['title']?.toString() ?? '',
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontWeight: read ? FontWeight.w500 : FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: Text(
                    n['body']?.toString() ?? '',
                    style: GoogleFonts.manrope(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: read
                      ? null
                      : TextButton(
                          onPressed: () async {
                            await _api.markNotificationRead(
                              n['_id'].toString(),
                            );
                            await _loadActivePatientDetails();
                          },
                          child: const Text('Read',
                              style: TextStyle(color: kPrimary)),
                        ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildNurseChatTab() {
    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Send a direct question or update to the on-duty nursing station.',
                      style: GoogleFonts.manrope(color: AppColors.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _messages.length,
                  itemBuilder: (_, i) {
                    final m = _messages[i];
                    final isStaff =
                        m['sender_role'] == 'nurse' ||
                        m['sender_role'] == 'doctor';
                    return Align(
                      alignment:
                          isStaff ? Alignment.centerLeft : Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.78,
                        ),
                        decoration: BoxDecoration(
                          color: isStaff ? kSurface : kPrimary,
                          borderRadius: BorderRadius.circular(14),
                          border: m['urgent'] == true
                              ? Border.all(color: kRed)
                              : (isStaff
                                  ? Border.all(color: AppColors.borderSubtle)
                                  : null),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${m['sender_name'] ?? ''}${m['urgent'] == true ? ' • URGENT' : ''}',
                              style: GoogleFonts.poppins(
                                color: m['urgent'] == true
                                    ? kRed
                                    : (isStaff ? kPrimary : AppColors.accentTealSoft),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              m['message']?.toString() ?? '',
                              style: GoogleFonts.manrope(
                                color:
                                    isStaff ? AppColors.textPrimary : Colors.white,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: kSurface,
              border: Border(top: BorderSide(color: AppColors.borderSubtle)),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mark Urgent',
                  icon: Icon(
                    Icons.priority_high,
                    color: _urgentMsg ? kRed : AppColors.textMuted,
                  ),
                  onPressed: () => setState(() => _urgentMsg = !_urgentMsg),
                ),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      hintText: 'Message nursing station...',
                      hintStyle:
                          TextStyle(color: AppColors.textMuted, fontSize: 13),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => _sendNurseMessage(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send, color: kPrimary),
                  onPressed: _sendNurseMessage,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRemindersTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          icon: const Icon(Icons.add_alarm, color: Colors.white),
          label: const Text(
            'Add Follow-Up Reminder',
            style: TextStyle(color: Colors.white),
          ),
          onPressed: _addReminderDialog,
        ),
        const SizedBox(height: 14),
        if (_reminders.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Text(
              'No follow-up reminders scheduled yet.',
              style: GoogleFonts.manrope(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          )
        else
          ..._reminders.map((r) {
            final done = r['status'] == 'completed';
            final dueStr = (r['due_at'] ?? '').toString().split('T').first;
            return Card(
              color: kSurface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.borderSubtle),
              ),
              child: ListTile(
                leading: Checkbox(
                  value: done,
                  activeColor: kPrimary,
                  side: const BorderSide(color: AppColors.borderStrong),
                  onChanged: (v) async {
                    await _api.updateReminderStatus(
                      r['_id'].toString(),
                      v == true ? 'completed' : 'pending',
                    );
                    await _loadActivePatientDetails();
                  },
                ),
                title: Text(
                  r['title']?.toString() ?? '',
                  style: GoogleFonts.poppins(
                    color: done ? AppColors.textMuted : AppColors.textPrimary,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: Text(
                  '${r['reminder_type']} • Due: $dueStr${(r['notes'] ?? '').toString().isNotEmpty ? "\n${r['notes']}" : ""}',
                  style: GoogleFonts.manrope(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: AppColors.textMuted),
                  onPressed: () async {
                    await _api.deleteReminder(r['_id'].toString());
                    await _loadActivePatientDetails();
                  },
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildAccessTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.person_add, color: Colors.white),
                label: const Text('Invite Caregiver',
                    style: TextStyle(color: Colors.white)),
                onPressed: _createInviteDialog,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: kPrimary,
                  side: const BorderSide(color: kPrimary),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.qr_code, color: kPrimary),
                label: const Text('Enter Code', style: TextStyle(color: kPrimary)),
                onPressed: _acceptInviteDialog,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Authorized Caregivers For My Account',
          style: GoogleFonts.poppins(
            color: kPrimary,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (_myCaregivers.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Text(
              'No family caregivers invited yet. Generate a code to share status updates securely.',
              style: GoogleFonts.manrope(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          )
        else
          ..._myCaregivers.map((l) {
            final code = l['invite_code']?.toString() ?? '';
            final email = l['caregiver_email']?.toString() ?? '';
            final status = l['status']?.toString() ?? 'pending';
            final perms = Map<String, dynamic>.from(l['permissions'] ?? {});
            return Card(
              color: kSurface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.borderSubtle),
              ),
              child: ListTile(
                title: Text(
                  '${l['caregiver_name']} (${l['relation']})',
                  style: const TextStyle(color: AppColors.textPrimary),
                ),
                subtitle: Text(
                  '${email.isNotEmpty ? '$email • ' : ''}Code: $code • Status: ${status.toUpperCase()}${perms['view_reports'] == true ? ' • Reports ON' : ''}',
                  style: TextStyle(
                    color: status == 'active'
                        ? kTeal
                        : status == 'revoked'
                            ? kRed
                            : kAmber,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (status != 'revoked') ...[
                      IconButton(
                        tooltip: 'Toggle Medical Reports Permission',
                        icon: Icon(
                          perms['view_reports'] == true
                              ? Icons.description
                              : Icons.description_outlined,
                          color: perms['view_reports'] == true
                              ? kTeal
                              : AppColors.textMuted,
                          size: 18,
                        ),
                        onPressed: () async {
                          await _api.updateLink(
                            l['_id'].toString(),
                            permissions: {
                              'view_reports': !(perms['view_reports'] == true),
                            },
                          );
                          await _loadAccessAndActivePatient();
                        },
                      ),
                      IconButton(
                        tooltip: 'Copy Invite Code',
                        icon: const Icon(Icons.copy, color: kPrimary, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: code));
                          _showSnack('Copied $code', kTeal);
                        },
                      ),
                      IconButton(
                        tooltip: 'Revoke Access',
                        icon: const Icon(Icons.block, color: kRed, size: 18),
                        onPressed: () => _revokeLink(l['_id'].toString()),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  InputDecoration _inputDeco(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        filled: true,
        fillColor: kSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.brandPrimary, width: 1.5),
        ),
      );

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }
}
