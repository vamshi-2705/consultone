import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/care_coordination/care_coordination_api_service.dart';
import 'package:frontend/features/care_coordination/patient_records_screen.dart';

class DoctorHandoffInboxScreen extends StatefulWidget {
  final bool embedded;
  const DoctorHandoffInboxScreen({super.key, this.embedded = false});

  @override
  State<DoctorHandoffInboxScreen> createState() =>
      _DoctorHandoffInboxScreenState();
}

class _DoctorHandoffInboxScreenState extends State<DoctorHandoffInboxScreen> {
  final CareCoordinationApiService _api = CareCoordinationApiService();
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _handoffs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.getDoctorHandoffInbox();
      if (!mounted) return;
      setState(() {
        _handoffs = list;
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

  Future<void> _acknowledgeDialog(Map<String, dynamic> handoff) async {
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgSurface,
        title: const Text('Acknowledge Clinical Handoff'),
        content: TextField(
          controller: notesCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Clinician Instructions / Follow-up Notes *',
            hintText: 'Enter verified physician instructions for nursing team...',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Acknowledge & Save Instructions'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _api.doctorAcknowledgeHandoff(
        handoffId: handoff['_id'].toString(),
        clinicianInstructions: notesCtrl.text.trim(),
      );
      if (!mounted) return;
      ConsultToast.show(context, 'Handoff acknowledged & nurse notified!');
      await _load();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _loading
        ? const Center(child: CircularProgressIndicator(color: AppColors.brandPrimary))
        : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: ConsultInlineAlert(
                    title: 'Doctor Handoff Inbox',
                    message: _error!,
                    severity: ConsultAlertSeverity.error,
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    ConsultPageHeader(
                      breadcrumbs: const ['ConsultOne AI', 'Doctor Portal', 'Handoff Inbox'],
                      title: 'Received Nurse-to-Doctor Handoffs',
                      subtitle:
                          'Targeted patient reports, nursing observations, and clinical handoffs addressed to you for review and physician acknowledgement.',
                      secondaryActions: [
                        IconButton(
                          tooltip: 'Refresh Inbox',
                          onPressed: _load,
                          icon: const Icon(LucideIcons.refreshCw, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_handoffs.isEmpty)
                      const ConsultEmptyState(
                        icon: LucideIcons.inbox,
                        title: 'No Targeted Clinical Handoffs Yet',
                        message:
                            'When primary nurses forward patient records and handoff summaries to you, they will appear here.',
                      )
                    else
                      for (final h in _handoffs) _buildHandoffCard(h),
                  ],
                ),
              );

    if (widget.embedded) return content;
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(title: const Text('Doctor Handoff Inbox')),
      body: content,
    );
  }

  Widget _buildHandoffCard(Map<String, dynamic> h) {
    final pat = h['patient_id'] as Map? ?? {};
    final patId = pat['_id']?.toString() ?? '';
    final patName = pat['name']?.toString() ?? 'Patient';
    final reports = List<dynamic>.from(h['attached_report_ids'] ?? const []);
    final records = List<dynamic>.from(h['attached_record_ids'] ?? const []);
    final status = h['status']?.toString() ?? 'submitted';
    final acked = status == 'acknowledged';

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ConsultCard(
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
                        'Patient: $patName',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'From Primary Nurse: ${h['from_nurse_name'] ?? 'Nurse'} • ${h['department'] ?? ''}',
                        style: GoogleFonts.manrope(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                ConsultStatusBadge.fromStatus(status),
              ],
            ),
            if (h['ai_generated'] == true) ...[
              const SizedBox(height: 10),
              ConsultInlineAlert(
                title: 'AI-Generated Summary Draft (Unconfirmed)',
                message: h['ai_disclaimer']?.toString() ??
                    'AI-assisted handoff draft — NOT a confirmed diagnosis. Physician review required.',
                severity: ConsultAlertSeverity.warning,
              ),
            ],
            if ((h['observations_summary']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Observations: ${h['observations_summary']}',
                style: GoogleFonts.manrope(color: AppColors.textPrimary, fontSize: 13),
              ),
            ],
            if ((h['pending_concerns']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Pending Concerns: ${h['pending_concerns']}',
                style: GoogleFonts.manrope(
                  color: AppColors.statusDanger,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if ((h['summary_text']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.bgSecondary,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Text(
                  h['summary_text'].toString(),
                  style: GoogleFonts.manrope(color: AppColors.textSecondary, fontSize: 12.5),
                ),
              ),
            ],
            if (reports.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: reports.map((r) {
                  if (r is! Map) return const SizedBox.shrink();
                  final url = r['file_url']?.toString() ?? '';
                  return ActionChip(
                    avatar: const Icon(LucideIcons.fileText, size: 14),
                    label: Text(r['title']?.toString() ?? 'Report'),
                    onPressed: url.isNotEmpty
                        ? () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)
                        : null,
                  );
                }).toList(),
              ),
            ],
            if (records.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: records
                    .whereType<Map>()
                    .map(
                      (rec) => ConsultStatusBadge(
                        label: rec['title']?.toString() ?? 'Record',
                        color: AppColors.brandPrimary,
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 12),
            if (acked) ...[
              ConsultInlineAlert(
                title: 'Acknowledged by ${h['acknowledged_by_name'] ?? 'Doctor'}',
                message: (h['clinician_instructions']?.toString() ?? '').isNotEmpty
                    ? h['clinician_instructions'].toString()
                    : 'Reviewed cleanly.',
                severity: ConsultAlertSeverity.success,
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (patId.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PatientRecordsScreen(patientId: patId),
                      ),
                    ),
                    icon: const Icon(LucideIcons.folderHeart, size: 16),
                    label: const Text('Inspect Permitted Records'),
                  ),
                if (!acked)
                  ElevatedButton.icon(
                    onPressed: _busy ? null : () => _acknowledgeDialog(h),
                    icon: const Icon(LucideIcons.checkCircle2, size: 16),
                    label: const Text('Acknowledge & Add Instructions'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
