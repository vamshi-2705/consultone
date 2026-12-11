import 'dart:async';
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
import 'package:frontend/features/care_coordination/care_coordination_api_service.dart';
import 'package:frontend/features/health_intelligence/intelligence_api_service.dart';
import 'package:frontend/health_news/health_news_provider.dart';
import 'package:frontend/patient/screens/consultation_form_page.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/soctype-symptom.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class PatientHome extends ConsumerStatefulWidget {
  const PatientHome({super.key});

  @override
  ConsumerState<PatientHome> createState() => _PatientHomeState();
}

class _PatientHomeState extends ConsumerState<PatientHome>
    with RouteAware, WidgetsBindingObserver {
  final TextEditingController _searchCtrl = TextEditingController();
  final ApiService _api = ApiService();
  final IntelligenceApiService _intelApi = IntelligenceApiService();
  final CareCoordinationApiService _careApi = CareCoordinationApiService();

  String _patientName = 'Patient';
  Map<String, dynamic>? _assignedNurseAssignment;
  List<String> _allSymptoms = [];
  List<String> _filteredSymptoms = [];
  final Set<String> _selectedSymptoms = {};
  Map<String, String> _symptomToSpeciality = {};

  List<Map<String, dynamic>> _doctors = [];
  int _doctorTabIndex = 0; // 0: Free, 1: Paid
  bool _doctorsLoading = false;

  Map<String, dynamic> _timelineCounts = {};
  List<Map<String, dynamic>> _recentActivity = [];

  List<Map<String, dynamic>> _notifications = [];
  Timer? _notificationCheckTimer;
  Timer? _notificationDismissTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initSymptomsAndData();
    _notificationCheckTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _fetchNotifications(),
    );
  }

  void _initSymptomsAndData() {
    try {
      final dt = doctypesymptom();
      final merged = <String>{};
      final specMap = <String, String>{};
      for (final e in dt.symptoms.entries) {
        for (final s in e.value) {
          if (merged.add(s)) {
            specMap[s] = e.key;
          }
        }
      }
      _allSymptoms = merged.toList()..sort();
      _filteredSymptoms = List.from(_allSymptoms);
      _symptomToSpeciality = specMap;
      _loadDoctorsBySpecialities(dt.symptoms.keys.toList());
    } catch (_) {
      _allSymptoms = [];
      _filteredSymptoms = [];
      _symptomToSpeciality = {};
    }
    _loadOverviewStats();
    _fetchNotifications();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    routeObserver.unsubscribe(this);
    _searchCtrl.dispose();
    _notificationCheckTimer?.cancel();
    _notificationDismissTimer?.cancel();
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
    _refreshData();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshData();
    }
  }

  void _refreshData() {
    ref.invalidate(newsProvider);
    try {
      final dt = doctypesymptom();
      final specs = _selectedSymptoms.isEmpty
          ? dt.symptoms.keys.toList()
          : _selectedSymptoms
              .map((s) => _symptomToSpeciality[s] ?? '')
              .where((sp) => sp.isNotEmpty)
              .toSet()
              .toList();
      _loadDoctorsBySpecialities(specs);
    } catch (_) {}
    _loadOverviewStats();
    _fetchNotifications();
  }

  Future<void> _loadOverviewStats() async {
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) return;

      final results = await Future.wait([
        _api.get('/patient/profile', token: token).catchError((_) => {}),
        _intelApi.getTimeline().catchError((_) => <String, dynamic>{}),
        _careApi.getMyNurse().catchError((_) => <String, dynamic>{}),
      ]);

      final profileRes = results[0] as Map? ?? {};
      final pInfo = profileRes['fullPatientInfo'] as Map? ?? {};
      final timelineRes = results[1] as Map<String, dynamic>;
      final nurseRes = results[2] as Map<String, dynamic>;

      if (!mounted) return;
      setState(() {
        final name = (pInfo['name'] ?? '').toString().trim();
        if (name.isNotEmpty) _patientName = name;
        _timelineCounts = Map<String, dynamic>.from(timelineRes['counts'] ?? {});
        _recentActivity = List<Map<String, dynamic>>.from(
          timelineRes['timeline'] ?? [],
        ).take(5).toList();
        _assignedNurseAssignment = nurseRes['assignment'] as Map<String, dynamic>?;
      });
    } catch (_) {}
  }

  Future<void> _loadDoctorsBySpecialities(List<String> specialities) async {
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) return;
    if (mounted) setState(() => _doctorsLoading = true);
    try {
      final allDocs = <Map<String, dynamic>>[];
      final seenIds = <String>{};
      for (final spec in specialities) {
        try {
          final encoded = Uri.encodeComponent(spec);
          final res = await _api.get('/patient/$encoded', token: token);
          final list = res['Doclist'] as List<dynamic>?;
          if (list != null) {
            for (final d in list) {
              final m = Map<String, dynamic>.from(d as Map);
              final id = (m['_id'] ?? '').toString();
              if (seenIds.add(id)) {
                allDocs.add({
                  'id': id,
                  'name': m['name'] ?? 'Doctor',
                  'speciality': m['speciality'] ?? 'General',
                  'fee': m['fees'] ?? 0,
                  'regId': m['licenceId'] ?? '',
                  'availTime': m['availTime'] ?? '',
                });
              }
            }
          }
        } catch (_) {}
      }
      if (mounted) setState(() => _doctors = allDocs);
    } finally {
      if (mounted) setState(() => _doctorsLoading = false);
    }
  }

  bool _isDoctorAvailable(String availTime) {
    if (availTime.isEmpty) return true;
    try {
      final parts = availTime.split(' - ');
      if (parts.length != 2) return true;
      final start = _parseTime(parts[0].trim());
      final end = _parseTime(parts[1].trim());
      if (start == null || end == null) return true;
      final now = DateTime.now();
      final nowMins = now.hour * 60 + now.minute;
      if (start <= end) {
        return nowMins >= start && nowMins <= end;
      }
      return nowMins >= start || nowMins <= end;
    } catch (_) {
      return true;
    }
  }

  int? _parseTime(String s) {
    final m24 = RegExp(r'^(\d{1,2}):(\d{2})$');
    final m12 = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false);
    var m = m12.firstMatch(s);
    if (m != null) {
      var h = int.parse(m.group(1)!);
      final mins = int.parse(m.group(2)!);
      final ampm = (m.group(3) ?? '').toUpperCase();
      if (ampm == 'PM' && h != 12) h += 12;
      if (ampm == 'AM' && h == 12) h = 0;
      return h * 60 + mins;
    }
    m = m24.firstMatch(s);
    if (m != null) {
      final h = int.parse(m.group(1)!);
      final mins = int.parse(m.group(2)!);
      return h * 60 + mins;
    }
    return null;
  }

  Future<void> _fetchNotifications() async {
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) return;
    try {
      final res = await _api.get('/patient/notifications', token: token);
      List<dynamic> notifList = [];
      if (res is Map) {
        if (res.containsKey('notifications')) {
          notifList = res['notifications'] as List<dynamic>? ?? [];
        } else if (res.containsKey('data')) {
          notifList = res['data'] as List<dynamic>? ?? [];
        } else if (res.containsKey('alert') || res.containsKey('alerts')) {
          notifList = res['alert'] ?? res['alerts'] ?? [];
        }
      }

      final newNotifications = <Map<String, dynamic>>[];
      final readIds = await TokenStorage.getReadNotificationIds();
      for (final notif in notifList) {
        final m = Map<String, dynamic>.from(notif as Map);
        final String notifId =
            m['_id']?.toString() ?? m['id']?.toString() ?? '';
        newNotifications.add({
          'id': notifId,
          'title': m['title'] ?? m['subject'] ?? 'Notification',
          'message': m['message'] ?? m['content'] ?? m['body'] ?? '',
          'type': m['type'] ?? 'alert',
          'createdAt': m['createdAt'] ?? m['createddate'] ?? '',
          'read': readIds.contains(notifId),
        });
      }

      if (!mounted) return;
      setState(() => _notifications = newNotifications);
      final unread = newNotifications.where((n) => n['read'] == false).toList();
      if (unread.isNotEmpty) {
        final firstId = unread.first['id'] as String;
        if (firstId.isNotEmpty) {
          readIds.add(firstId);
          await TokenStorage.saveReadNotificationIds(readIds);
          _showNotificationPopup(unread.first);
        }
      }
    } catch (_) {}
  }

  void _showNotificationPopup(Map<String, dynamic> notification) {
    _notificationDismissTimer?.cancel();
    ConsultToast.show(
      context,
      '${notification['title'] ?? 'Alert'}: ${notification['message'] ?? ''}',
    );
  }

  void _showNotificationModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  'Notifications',
                  style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(LucideIcons.x, color: AppColors.textMuted),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_notifications.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: ConsultEmptyState(
                  icon: LucideIcons.bell,
                  title: 'No notifications yet',
                  message: 'Consultation and status updates will appear here.',
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _notifications.length,
                  separatorBuilder: (_, __) =>
                      const Divider(color: AppColors.borderSubtle),
                  itemBuilder: (_, idx) {
                    final n = _notifications[idx];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.accentTeal.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.bell,
                          size: 17,
                          color: AppColors.brandPrimary,
                        ),
                      ),
                      title: Text(
                        (n['title'] ?? '').toString(),
                        style: GoogleFonts.poppins(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        (n['message'] ?? '').toString(),
                        style: GoogleFonts.manrope(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _fetchNotifications,
                icon: const Icon(LucideIcons.refreshCw, size: 16),
                label: const Text('Refresh Notifications'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openConsultationForm(Map<String, dynamic> doc) {
    final docId = (doc['id'] ?? doc['_id'] ?? '') as String;
    final name = (doc['name'] as String?) ?? 'Doctor';
    final speciality = (doc['speciality'] as String?) ?? 'General';
    final fee = ((doc['fee'] as num?) ?? 0).toInt();

    if (docId.isEmpty) {
      ConsultToast.show(
        context,
        'Please log in to book a consultation',
        isError: true,
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConsultationFormPage(
          doctorId: docId,
          doctorName: name,
          doctorSpeciality: speciality,
          fee: fee,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount =
        _notifications.where((n) => n['read'] == false).length;

    return ConsultOneShell(
      activeRoute: AppRoutes.dashboard,
      role: 'patient',
      pageTitle: 'Patient Health Companion',
      userName: _patientName,
      unreadNotifications: unreadCount,
      onNotificationTap: _showNotificationModal,
      headerActions: [
        IconButton(
          tooltip: 'Refresh dashboard',
          icon: const Icon(
            LucideIcons.refreshCw,
            size: 18,
            color: AppColors.textSecondary,
          ),
          onPressed: _refreshData,
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.brandPrimary,
        foregroundColor: Colors.white,
        onPressed: () =>
            Navigator.of(context).pushNamed(AppRoutes.voiceAssistant),
        icon: const Icon(LucideIcons.mic, size: 18),
        label: const Text('Voice AI'),
      ),
      child: RefreshIndicator(
        onRefresh: () async => _refreshData(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConsultMaxWidthContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCompanionBanner(),
                const SizedBox(height: 16),
                _buildStatsGrid(unreadCount),
                const SizedBox(height: 16),
                _buildAssignedNurseCard(),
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
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildDoctorFinderSection(),
                                const SizedBox(height: 22),
                                _buildRecentActivitySection(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(flex: 4, child: _buildRightPanel()),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDoctorFinderSection(),
                        const SizedBox(height: 22),
                        _buildRecentActivitySection(),
                        const SizedBox(height: 22),
                        _buildRightPanel(),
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

  Widget _buildCompanionBanner() {
    return ConsultCard(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 780;
          final greeting = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ConsultStatusBadge(
                label: 'PERSONAL CARE',
                color: AppColors.brandPrimary,
                icon: LucideIcons.heartPulse,
              ),
              const SizedBox(height: 10),
              Text(
                'Welcome back, $_patientName',
                style: GoogleFonts.poppins(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Book verified specialists by symptoms, track your clinical timeline, check into ER via QR, or review family consent.',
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
                    Navigator.of(context).pushNamed(AppRoutes.erCheckin),
                icon: const Icon(LucideIcons.qrCode, size: 16),
                label: const Text('QR / ER Check-In'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context)
                    .pushNamed(AppRoutes.healthIntelligence),
                icon: const Icon(LucideIcons.activity, size: 16),
                label: const Text('Health Timeline'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.familyCare),
                icon: const Icon(LucideIcons.users, size: 16),
                label: const Text('Family Access'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.consentPrivacy),
                icon: const Icon(LucideIcons.shieldCheck, size: 16),
                label: const Text('Privacy & Consent'),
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
              const SizedBox(width: 20),
              ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: constraints.maxWidth * 0.45),
                child: actions,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAssignedNurseCard() {
    final nurse = _assignedNurseAssignment?['nurse_id'] as Map<String, dynamic>?;
    final nurseName = nurse?['name']?.toString() ?? '';
    final nursePhone = nurse?['phone']?.toString() ?? '';
    return ConsultCard(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (ctx, c) {
          final compact = c.maxWidth < 680;
          final info = Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: nurse != null
                    ? AppColors.brandPrimary.withValues(alpha: 0.14)
                    : AppColors.bgSecondary,
                child: Icon(
                  LucideIcons.heartPulse,
                  size: 20,
                  color: nurse != null ? AppColors.brandPrimary : AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          nurse != null
                              ? 'Primary Nurse: $nurseName'
                              : 'Primary Nurse: Pending Assignment',
                          style: GoogleFonts.poppins(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        ConsultStatusBadge(
                          label: nurse != null ? '1:1 ASSIGNED' : 'UNASSIGNED',
                          color: nurse != null
                              ? AppColors.statusSuccess
                              : AppColors.statusWarning,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      nurse != null
                          ? 'Private 1-to-1 care conversation & structured nursing records${nursePhone.isNotEmpty ? ' • $nursePhone' : ''}'
                          : 'Hospital Admin assigns one active primary nurse per patient for private care messaging and clinical documentation.',
                      style: GoogleFonts.manrope(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final actions = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.patientCareChat),
                icon: const Icon(LucideIcons.messageSquare, size: 15),
                label: const Text('Private Nurse Chat'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.patientRecords),
                icon: const Icon(LucideIcons.folderHeart, size: 15),
                label: const Text('Patient Records'),
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [info, const SizedBox(height: 12), actions],
            );
          }
          return Row(
            children: [
              Expanded(child: info),
              const SizedBox(width: 16),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatsGrid(int unreadCount) {
    final consultCount = (_timelineCounts['consultations'] ?? 0).toString();
    final recordCount =
        (((_timelineCounts['medical_reports'] as num?)?.toInt() ?? 0) +
                ((_timelineCounts['er_visits'] as num?)?.toInt() ?? 0))
            .toString();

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
              label: 'Available Doctors',
              value: '${_doctors.length}',
              helper: 'Matched to filters',
              icon: LucideIcons.stethoscope,
              accentColor: AppColors.brandPrimary,
            ),
            ConsultStatCard(
              label: 'Consultations',
              value: consultCount,
              helper: 'Appointments & chats',
              icon: LucideIcons.history,
              accentColor: AppColors.brandNavy,
              onTap: () => Navigator.of(context).pushNamed(AppRoutes.history),
            ),
            ConsultStatCard(
              label: 'Records & ER Visits',
              value: recordCount,
              helper: 'Unified timeline',
              icon: LucideIcons.fileText,
              accentColor: AppColors.statusInfo,
              onTap: () => Navigator.of(context)
                  .pushNamed(AppRoutes.healthIntelligence),
            ),
            ConsultStatCard(
              label: 'Unread Alerts',
              value: '$unreadCount',
              helper: unreadCount > 0 ? 'Tap to inspect' : 'Up to date',
              icon: LucideIcons.bell,
              accentColor: unreadCount > 0
                  ? AppColors.statusDanger
                  : AppColors.statusSuccess,
              onTap: _showNotificationModal,
            ),
          ],
        );
      },
    );
  }

  Widget _buildDoctorFinderSection() {
    var filteredDocs = _doctorTabIndex == 0
        ? _doctors.where((d) => ((d['fee'] ?? 0) as num) == 0)
        : _doctors.where((d) => ((d['fee'] ?? 0) as num) > 0);
    filteredDocs = filteredDocs.where(
      (d) => _isDoctorAvailable((d['availTime'] ?? '') as String),
    );
    final list = filteredDocs.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Find & Book a Doctor',
          actionLabel: 'Past Visits',
          onAction: () => Navigator.of(context).pushNamed(AppRoutes.history),
        ),
        const SizedBox(height: 10),
        ConsultCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConsultSearchBar(
                controller: _searchCtrl,
                hintText:
                    'Search symptoms (fever, chest pain, skin, headache...)',
                onChanged: (v) {
                  setState(() {
                    final q = v.trim().toLowerCase();
                    _filteredSymptoms = q.isEmpty
                        ? List.from(_allSymptoms)
                        : _allSymptoms
                            .where((s) => s.toLowerCase().contains(q))
                            .toList();
                  });
                },
                onClear: () => setState(() {
                  _searchCtrl.clear();
                  _filteredSymptoms = List.from(_allSymptoms);
                }),
              ),
              const SizedBox(height: 12),
              if (_filteredSymptoms.isNotEmpty)
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _filteredSymptoms.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final sym = _filteredSymptoms[i];
                      final selected = _selectedSymptoms.contains(sym);
                      return FilterChip(
                        label: Text(sym),
                        selected: selected,
                        selectedColor: AppColors.navBackground,
                        checkmarkColor: Colors.white,
                        backgroundColor: AppColors.bgInput,
                        side: BorderSide(
                          color: selected
                              ? AppColors.navBackground
                              : AppColors.borderSubtle,
                        ),
                        labelStyle: GoogleFonts.manrope(
                          color:
                              selected ? Colors.white : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                        onSelected: (_) {
                          setState(() {
                            if (selected) {
                              _selectedSymptoms.remove(sym);
                            } else {
                              _selectedSymptoms.add(sym);
                            }
                          });
                          final specs = _selectedSymptoms.isEmpty
                              ? doctypesymptom().symptoms.keys.toList()
                              : _selectedSymptoms
                                  .map((s) => _symptomToSpeciality[s] ?? '')
                                  .where((sp) => sp.isNotEmpty)
                                  .toSet()
                                  .toList();
                          _loadDoctorsBySpecialities(specs);
                        },
                      );
                    },
                  ),
                ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.bgSurfaceElevated,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Row(
                  children: [
                    _feeTab('Free Consultations', 0),
                    _feeTab('Paid Specialists', 1),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_doctorsLoading)
          const ConsultSkeletonList(count: 2, itemHeight: 72)
        else
          ConsultDataTable<Map<String, dynamic>>(
            rows: list,
            emptyIcon: LucideIcons.stethoscope,
            emptyTitle: _doctorTabIndex == 0
                ? 'No free doctors available right now'
                : 'No paid specialists available right now',
            emptyMessage:
                'Try clearing symptom filters or switch consultation type.',
            onRowTap: _openConsultationForm,
            columns: [
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Clinician',
                flex: 3,
                cellBuilder: (_, doc) {
                  final name = (doc['name'] ?? 'Doctor').toString();
                  final regId = (doc['regId'] ?? '').toString();
                  return Row(
                    children: [
                      CircleAvatar(
                        radius: 15,
                        backgroundColor: AppColors.navBackground,
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : 'D',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (regId.isNotEmpty)
                              Text(
                                'Lic: $regId',
                                style: GoogleFonts.manrope(
                                  color: AppColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Speciality',
                flex: 2,
                cellBuilder: (_, doc) => Text(
                  (doc['speciality'] ?? 'General').toString(),
                  style: GoogleFonts.manrope(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Hours',
                flex: 2,
                cellBuilder: (_, doc) {
                  final avail = (doc['availTime'] ?? '').toString();
                  return Text(
                    avail.isEmpty ? 'On Duty' : avail,
                    style: GoogleFonts.manrope(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  );
                },
              ),
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Fee',
                flex: 1,
                cellBuilder: (_, doc) {
                  final fee = ((doc['fee'] as num?) ?? 0).toInt();
                  final isFree = fee == 0;
                  return ConsultStatusBadge(
                    label: isFree ? 'FREE' : '₹$fee',
                    color:
                        isFree ? AppColors.statusSuccess : AppColors.statusInfo,
                  );
                },
              ),
              ConsultTableColumn<Map<String, dynamic>>(
                label: 'Action',
                flex: 2,
                alignment: Alignment.centerRight,
                cellBuilder: (_, doc) => TextButton(
                  onPressed: () => _openConsultationForm(doc),
                  child: const Text('Book →'),
                ),
              ),
            ],
            mobileRowBuilder: (_, doc) {
              final name = (doc['name'] ?? 'Doctor').toString();
              final spec = (doc['speciality'] ?? 'General').toString();
              final fee = ((doc['fee'] as num?) ?? 0).toInt();
              final isFree = fee == 0;
              return Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: AppColors.navBackground,
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'D',
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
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
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          spec,
                          style: GoogleFonts.manrope(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      ConsultStatusBadge(
                        label: isFree ? 'FREE' : '₹$fee',
                        color: isFree
                            ? AppColors.statusSuccess
                            : AppColors.statusInfo,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Book →',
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

  Widget _feeTab(String label, int idx) {
    final active = _doctorTabIndex == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _doctorTabIndex = idx),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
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
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecentActivitySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsultSectionHeader(
          title: 'Recent Health Timeline',
          actionLabel: 'Full Timeline',
          onAction: () =>
              Navigator.of(context).pushNamed(AppRoutes.healthIntelligence),
        ),
        const SizedBox(height: 10),
        if (_recentActivity.isEmpty)
          ConsultEmptyState(
            icon: LucideIcons.activity,
            title: 'No health timeline activity yet',
            message:
                'Consultations, ER check-ins, and uploaded reports appear chronologically here.',
            actionLabel: 'Open Timeline',
            onAction: () =>
                Navigator.of(context).pushNamed(AppRoutes.healthIntelligence),
          )
        else
          ConsultCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                for (int i = 0; i < _recentActivity.length; i++) ...[
                  _timelineRow(
                    _recentActivity[i],
                    isLast: i == _recentActivity.length - 1,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _timelineRow(Map<String, dynamic> e, {required bool isLast}) {
    final type = (e['eventType'] ?? '').toString();
    final dateStr = (e['timestamp'] ?? '').toString().split('T').first;
    final dotColor = type == 'consultation'
        ? AppColors.brandPrimary
        : type == 'er_visit'
            ? AppColors.statusDanger
            : AppColors.statusInfo;

    return InkWell(
      onTap: () =>
          Navigator.of(context).pushNamed(AppRoutes.healthIntelligence),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: AppColors.borderSubtle,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (e['title'] ?? '').toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              color: AppColors.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${e['subtitle'] ?? ''} • $dateStr',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.manrope(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConsultStatusBadge.fromStatus(
                      (e['status'] ?? 'active').toString(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightPanel() {
    final newsAsync = ref.watch(newsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ConsultSectionHeader(title: 'Care Companion Tools'),
        const SizedBox(height: 10),
        _quickTile(
          LucideIcons.fileSearch,
          'AI Report Analyzer',
          'Upload lab PDF or image for instant summary',
          () => Navigator.of(context).pushNamed(AppRoutes.reportAnalyzer),
        ),
        const SizedBox(height: 8),
        _quickTile(
          LucideIcons.mic,
          'Voice AI Assistant (TE / HI / EN)',
          'Speak symptoms or get reports explained simply',
          () => Navigator.of(context).pushNamed(AppRoutes.voiceAssistant),
        ),
        const SizedBox(height: 8),
        _quickTile(
          LucideIcons.users,
          'Family Care & Reminders',
          'Share status updates & message nursing desk',
          () => Navigator.of(context).pushNamed(AppRoutes.familyCare),
        ),
        const SizedBox(height: 8),
        _quickTile(
          LucideIcons.clipboardCheck,
          'Post-Discharge Recovery',
          'Log medications & submit daily check-ins',
          () => Navigator.of(context).pushNamed(AppRoutes.postDischarge),
        ),
        const SizedBox(height: 20),
        const ConsultSectionHeader(title: 'Health News'),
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

  Widget _quickTile(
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
