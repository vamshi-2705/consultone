import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';
import 'package:frontend/features/er_monitoring/er_api_service.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class NurseErDashboardScreen extends StatefulWidget {
  final bool isDoctor;
  final bool embedded;
  const NurseErDashboardScreen({
    super.key,
    this.isDoctor = false,
    this.embedded = false,
  });

  @override
  State<NurseErDashboardScreen> createState() => _NurseErDashboardScreenState();
}

class _NurseErDashboardScreenState extends State<NurseErDashboardScreen> {
  static const Color _bg = AppColors.bgPrimary;
  static const Color _primary = AppColors.brandPrimary;
  static const Color _card = AppColors.bgSurface;

  final ErApiService _api = ErApiService();
  List<Map<String, dynamic>> _patients = [];
  List<Map<String, dynamic>> _alerts = [];
  Map<String, dynamic> _stats = {};
  bool _loading = true;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
    _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted) _loadDashboard(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDashboard({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await _api.getDashboard();
      if (!mounted) return;
      setState(() {
        _patients = (data['patients'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _alerts = (data['alerts'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _stats = Map<String, dynamic>.from(data['stats'] as Map? ?? {});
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

  Color _sevColor(String sev) {
    switch (sev.toLowerCase()) {
      case 'critical':
        return AppColors.statusDanger;
      case 'high':
        return AppColors.statusWarning;
      case 'medium':
        return AppColors.statusInfo;
      case 'low':
        return AppColors.statusSuccess;
      default:
        return AppColors.textMuted;
    }
  }

  Future<void> _showHandover() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final summary = await _api.getShiftHandover();
      if (!mounted) return;
      Navigator.pop(context);
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.bgSurface,
          title: Text('Shift Handover Summary',
              style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
          content: SingleChildScrollView(
            child: Text(summary,
                style: GoogleFonts.manrope(
                    color: AppColors.textSecondary, fontSize: 13)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Handover failed: $e')));
    }
  }

  Future<void> _showQr() async {
    try {
      final res = await _api.getHospitalQr();
      final dataUrl = (res['qrDataUrl'] ?? '').toString();
      final portalUrl = (res['portalUrl'] ?? '').toString();
      final base64Str = dataUrl.contains(',') ? dataUrl.split(',').last : '';
      final bytes = base64Str.isNotEmpty ? base64Decode(base64Str) : null;
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.bgSurface,
          title: Text('ER Check-In QR',
              style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (bytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(bytes, width: 220, height: 220),
                ),
              const SizedBox(height: 10),
              SelectableText(
                portalUrl,
                style: GoogleFonts.manrope(
                    color: AppColors.brandPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('QR error: $e')));
    }
  }

  Future<void> _openReviewDialog(Map<String, dynamic> alert) async {
    final alertId = alert['_id'].toString();
    final notesCtrl = TextEditingController();
    String selectedAction = 'acknowledge';
    String? selectedDoctorId;
    List<Map<String, dynamic>> doctors = [];
    try {
      doctors = await _api.getVerifiedDoctors();
      if (doctors.isNotEmpty) {
        selectedDoctorId = doctors.first['_id'].toString();
      }
    } catch (_) {}

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: AppColors.bgSurface,
          title: Text(
            'Clinician Review Alert',
            style: GoogleFonts.poppins(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (alert['message'] ?? '').toString(),
                  style: GoogleFonts.manrope(
                      color: AppColors.statusDanger,
                      fontSize: 13,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedAction,
                  dropdownColor: AppColors.bgSurface,
                  style: GoogleFonts.manrope(color: AppColors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Action',
                    filled: true,
                    fillColor: AppColors.bgInput,
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'acknowledge', child: Text('Acknowledge')),
                    DropdownMenuItem(
                        value: 'escalate_to_doctor',
                        child: Text('Escalate to Doctor')),
                    DropdownMenuItem(value: 'resolve', child: Text('Resolve')),
                  ],
                  onChanged: (v) {
                    if (v != null) setS(() => selectedAction = v);
                  },
                ),
                if (selectedAction == 'escalate_to_doctor' &&
                    doctors.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedDoctorId,
                    dropdownColor: AppColors.bgSurface,
                    style: GoogleFonts.manrope(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Assign Doctor',
                      filled: true,
                      fillColor: AppColors.bgInput,
                    ),
                    items: doctors
                        .map((d) => DropdownMenuItem<String>(
                              value: d['_id'].toString(),
                              child: Text(
                                '${d['name']} (${d['speciality']})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (v) => setS(() => selectedDoctorId = v),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  style: GoogleFonts.manrope(color: AppColors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Clinician Review Notes',
                    filled: true,
                    fillColor: AppColors.bgInput,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _primary),
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await _api.reviewAlert(
                    alertId: alertId,
                    action: selectedAction,
                    reviewNotes: notesCtrl.text.trim(),
                    doctorId: selectedAction == 'escalate_to_doctor'
                        ? selectedDoctorId
                        : null,
                  );
                  await _loadDashboard();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Alert review saved')),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Review failed: $e')),
                  );
                }
              },
              child:
                  const Text('Submit', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPatientDetail(Map<String, dynamic> session) async {
    final sessionId = session['_id'].toString();
    final notesCtrl =
        TextEditingController(text: (session['nurse_notes'] ?? '').toString());
    List<Map<String, dynamic>> messages = [];
    try {
      messages = await _api.getPatientMessages(sessionId);
    } catch (_) {}

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.95,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(18),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '${session['patient_name'] ?? 'Guest'} (${session['checkInCode'] ?? ''})',
                    style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                ConsultStatusBadge.fromStatus(
                  (session['severity'] ?? 'pending').toString(),
                ),
              ],
            ),
            if (session['triage'] is Map) ...[
              const SizedBox(height: 8),
              Text(
                'Complaint: ${session['triage']['main_complaint'] ?? 'N/A'} | Pain: ${session['triage']['pain_level'] ?? 'N/A'}/10',
                style: GoogleFonts.manrope(
                    color: AppColors.textSecondary, fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () async {
                    await _api.triggerWatcherCheckin(sessionId);
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadDashboard();
                  },
                  icon: const Icon(Icons.health_and_safety, size: 16),
                  label: const Text('Send Check-In'),
                ),
                ElevatedButton.icon(
                  onPressed: () async {
                    await _api.callPatientToDesk(sessionId);
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadDashboard();
                  },
                  icon: const Icon(Icons.campaign, size: 16),
                  label: const Text('Call to Desk'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.statusSuccess),
                  onPressed: () async {
                    await _api.markSeen(sessionId);
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadDashboard();
                  },
                  icon: const Icon(Icons.check, size: 16, color: Colors.white),
                  label: const Text('Mark Seen',
                      style: TextStyle(color: Colors.white)),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await _api.dischargePatient(sessionId);
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadDashboard();
                  },
                  icon: const Icon(Icons.exit_to_app, size: 16),
                  label: const Text('Discharge'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Clinician Priority Confirmation (overrides AI suggestion)',
              style: GoogleFonts.manrope(
                  color: AppColors.textSecondary, fontSize: 11.5),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: ['low', 'medium', 'high', 'critical'].map((sev) {
                return ActionChip(
                  backgroundColor: _sevColor(sev).withValues(alpha: 0.1),
                  side: BorderSide(color: _sevColor(sev).withValues(alpha: 0.4)),
                  label: Text(
                    sev.toUpperCase(),
                    style: GoogleFonts.manrope(
                      color: _sevColor(sev),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () async {
                    await CareLoopApiService().confirmErSeverity(sessionId, sev);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (!mounted) return;
                    ConsultToast.show(
                        context, 'Priority confirmed: ${sev.toUpperCase()}');
                    _loadDashboard();
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: notesCtrl,
              maxLines: 2,
              style: GoogleFonts.manrope(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Clinician / Nurse Notes',
                labelStyle: GoogleFonts.manrope(color: AppColors.textSecondary),
                filled: true,
                fillColor: AppColors.bgInput,
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Save observation',
                      icon: const Icon(Icons.save, color: AppColors.brandPrimary),
                      onPressed: () async {
                        await _api.saveNurseNotes(
                            sessionId, notesCtrl.text.trim());
                        if (!mounted) return;
                        ConsultToast.show(
                            context, 'Observation saved to timeline');
                        _loadDashboard(silent: true);
                      },
                    ),
                    IconButton(
                      tooltip: 'Save & Flag Alert for Review',
                      icon: const Icon(Icons.notification_important,
                          color: AppColors.statusWarning),
                      onPressed: () async {
                        await _api.saveNurseNotes(
                          sessionId,
                          notesCtrl.text.trim(),
                          requiresReview: true,
                        );
                        if (!mounted) return;
                        ConsultToast.show(context,
                            'Observation saved & flagged alert created');
                        _loadDashboard(silent: true);
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Triage & Monitoring Chat (${messages.length})',
              style: GoogleFonts.poppins(
                  color: AppColors.textPrimary, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ...messages.map((m) {
              final isUser = m['role'] == 'user';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isUser
                      ? AppColors.statusInfoSoft
                      : AppColors.bgSurfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${(m['role'] ?? '').toString().toUpperCase()} • ${(m['agent'] ?? '').toString()}',
                          style: GoogleFonts.manrope(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700),
                        ),
                        if (isUser)
                          InkWell(
                            onTap: () async {
                              final tr = await _api.translateText(
                                  (m['content'] ?? '').toString(), 'en');
                              if (!mounted) return;
                              showDialog(
                                context: context,
                                builder: (c) => AlertDialog(
                                  backgroundColor: AppColors.bgSurface,
                                  title: const Text('English Translation',
                                      style: TextStyle(
                                          color: AppColors.textPrimary)),
                                  content: Text(tr,
                                      style: const TextStyle(
                                          color: AppColors.textSecondary)),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(c),
                                        child: const Text('OK'))
                                  ],
                                ),
                              );
                            },
                            child: Text('Translate EN',
                                style: GoogleFonts.manrope(
                                    color: AppColors.brandPrimary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text((m['content'] ?? '').toString(),
                        style: GoogleFonts.manrope(
                            color: AppColors.textPrimary, fontSize: 13)),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        if (widget.embedded)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: ConsultMaxWidthContainer(
              padding: EdgeInsets.zero,
              child: ConsultPageHeader(
                breadcrumbs: [
                  'ConsultOne AI',
                  'Monitoring & Emergency',
                  widget.isDoctor ? 'ER Escalations' : 'ER Nurse Dashboard',
                ],
                title: widget.isDoctor
                    ? 'ER Escalations & Queue'
                    : 'ER Nurse Monitoring Dashboard',
                subtitle:
                    'Prioritized emergency triage queue, repeated Watcher check-ins & clinician alerts',
                primaryAction: ElevatedButton.icon(
                  onPressed: _showHandover,
                  icon: const Icon(LucideIcons.fileText, size: 16),
                  label: const Text('Shift Handover'),
                ),
                secondaryActions: [
                  OutlinedButton.icon(
                    onPressed: _showQr,
                    icon: const Icon(LucideIcons.qrCode, size: 16),
                    label: const Text('QR Portal'),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: _loadDashboard,
                    icon: const Icon(LucideIcons.refreshCw, size: 18),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: _loading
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
                          onRetry: _loadDashboard,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadDashboard,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1280),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      _statBox(
                                        'Waiting',
                                        (_stats['waiting'] ?? 0).toString(),
                                        AppColors.accentSky,
                                      ),
                                      const SizedBox(width: 8),
                                      _statBox(
                                        'Critical',
                                        (_stats['critical'] ?? 0).toString(),
                                        AppColors.statusDanger,
                                      ),
                                      const SizedBox(width: 8),
                                      _statBox(
                                        'Seen Today',
                                        (_stats['seenToday'] ?? 0).toString(),
                                        AppColors.accentTeal,
                                      ),
                                    ],
                                  ),
                                  if (_alerts.isNotEmpty) ...[
                                    const SizedBox(height: 16),
                                    Text(
                                      'Clinician-Reviewed Escalation Alerts (${_alerts.length})',
                                      style: GoogleFonts.poppins(
                                        color: AppColors.statusDanger,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ..._alerts.map((a) => Container(
                                          margin:
                                              const EdgeInsets.only(bottom: 10),
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: AppColors.statusDangerSoft
                                                .withValues(alpha: 0.7),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                                color: AppColors.statusDanger
                                                    .withValues(alpha: 0.45)),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${(a['alert_type'] ?? 'ALERT').toString().toUpperCase()} • ${(a['review_status'] ?? 'pending_review').toString().toUpperCase()}',
                                                style: GoogleFonts.manrope(
                                                  color: AppColors.statusDanger,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                (a['message'] ?? '').toString(),
                                                style: GoogleFonts.manrope(
                                                    color:
                                                        AppColors.textPrimary,
                                                    fontSize: 13),
                                              ),
                                              const SizedBox(height: 8),
                                              Align(
                                                alignment:
                                                    Alignment.centerRight,
                                                child: ElevatedButton(
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        AppColors.statusDanger,
                                                  ),
                                                  onPressed: () =>
                                                      _openReviewDialog(a),
                                                  child: const Text(
                                                      'Review / Escalate',
                                                      style: TextStyle(
                                                          color: Colors.white)),
                                                ),
                                              ),
                                            ],
                                          ),
                                        )),
                                  ],
                                  const SizedBox(height: 16),
                                  Text(
                                    'Waiting Queue (${_patients.length})',
                                    style: GoogleFonts.poppins(
                                      color: AppColors.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  if (_patients.isEmpty)
                                    const ConsultEmptyState(
                                      icon: LucideIcons.heartPulse,
                                      title: 'No patients waiting in ER queue',
                                      message:
                                          'Incoming QR check-ins and triaged cases appear here.',
                                    )
                                  else
                                    ..._patients.map((p) {
                                      final sev =
                                          (p['severity'] ?? 'pending')
                                              .toString();
                                      final color = _sevColor(sev);
                                      final triage =
                                          p['triage'] as Map<String, dynamic>?;
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: ConsultCard(
                                          borderColor:
                                              color.withValues(alpha: 0.4),
                                          padding: const EdgeInsets.all(12),
                                          onTap: () => _openPatientDetail(p),
                                          child: Row(
                                            children: [
                                              CircleAvatar(
                                                backgroundColor: color
                                                    .withValues(alpha: 0.14),
                                                child: Text(
                                                  '#${p['queue_position'] ?? '-'}',
                                                  style: GoogleFonts.poppins(
                                                      color: color,
                                                      fontWeight:
                                                          FontWeight.w700),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      '${p['patient_name'] ?? 'Guest'} • ${p['checkInCode'] ?? ''}',
                                                      style:
                                                          GoogleFonts.poppins(
                                                              color: AppColors
                                                                  .textPrimary,
                                                              fontSize: 14,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600),
                                                    ),
                                                    Text(
                                                      '${sev.toUpperCase()} (${p['severity_score'] ?? 0}/100) • ${triage?['main_complaint'] ?? 'Triage in progress'}',
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style:
                                                          GoogleFonts.manrope(
                                                              color: AppColors
                                                                  .textSecondary,
                                                              fontSize: 12),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const Icon(
                                                  LucideIcons.chevronRight,
                                                  size: 16,
                                                  color: AppColors.textMuted),
                                            ],
                                          ),
                                        ),
                                      );
                                    }),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
        ),
      ],
    );

    if (widget.embedded) return Container(color: _bg, child: content);

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: AppColors.bgSecondary,
        title: Text(
          widget.isDoctor ? 'ER Escalations & Queue' : 'ER Nurse Dashboard',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 17),
        ),
        actions: [
          IconButton(
            tooltip: 'Shift Handover Summary',
            onPressed: _showHandover,
            icon: const Icon(LucideIcons.fileText),
          ),
          IconButton(
            tooltip: 'Hospital QR Portal',
            onPressed: _showQr,
            icon: const Icon(LucideIcons.qrCode),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadDashboard,
            icon: const Icon(LucideIcons.refreshCw),
          ),
        ],
      ),
      body: content,
    );
  }

  Widget _statBox(String label, String val, Color c) {
    return Expanded(
      child: ConsultCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        borderColor: c.withValues(alpha: 0.35),
        child: Column(
          children: [
            Text(val,
                style: GoogleFonts.poppins(
                    color: c,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()])),
            Text(label,
                style: GoogleFonts.manrope(
                    color: AppColors.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
