import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/care_coordination/care_coordination_api_service.dart';
import 'package:frontend/features/care_coordination/patient_records_screen.dart';
import 'package:frontend/features/care_coordination/private_nurse_chat_screen.dart';

class NurseCareWorkspaceScreen extends StatefulWidget {
  final String? initialPatientId;
  final int initialTab;
  final bool embedded;

  const NurseCareWorkspaceScreen({
    super.key,
    this.initialPatientId,
    this.initialTab = 0,
    this.embedded = false,
  });

  @override
  State<NurseCareWorkspaceScreen> createState() =>
      _NurseCareWorkspaceScreenState();
}

class _NurseCareWorkspaceScreenState extends State<NurseCareWorkspaceScreen>
    with SingleTickerProviderStateMixin {
  final CareCoordinationApiService _api = CareCoordinationApiService();
  final TextEditingController _searchCtrl = TextEditingController();
  late TabController _tabCtrl;

  bool _loading = true;
  bool _submittingHandoff = false;
  String? _error;

  List<Map<String, dynamic>> _patients = [];
  String _filterMode = 'all'; // all | unread | overdue
  String? _selectedPatientId;

  // Handoff tab data for selected patient
  List<Map<String, dynamic>> _doctors = [];
  List<Map<String, dynamic>> _sentHandoffs = [];
  List<Map<String, dynamic>> _patientRecords = [];
  List<Map<String, dynamic>> _patientReports = [];
  String? _selectedDoctorId;
  final Set<String> _selectedReportIds = {};
  final Set<String> _selectedRecordIds = {};
  final _obsCtrl = TextEditingController();
  final _concernsCtrl = TextEditingController();
  final _summaryCtrl = TextEditingController();
  bool _includeAiDraft = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _selectedPatientId = widget.initialPatientId;
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    _obsCtrl.dispose();
    _concernsCtrl.dispose();
    _summaryCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.getMyAssignedPatients(),
        _api.getDoctors(),
        _api.getNurseSentHandoffs(),
      ]);
      if (!mounted) return;
      final pats = results[0];
      final docs = results[1];
      final sent = results[2];

      setState(() {
        _patients = pats;
        _doctors = docs;
        _sentHandoffs = sent;
        if (_selectedPatientId == null ||
            !pats.any((p) => p['patientId'] == _selectedPatientId)) {
          _selectedPatientId =
              pats.isNotEmpty ? pats.first['patientId']?.toString() : null;
        }
        if (_selectedDoctorId == null && docs.isNotEmpty) {
          _selectedDoctorId = docs.first['_id']?.toString();
        }
        _loading = false;
      });
      await _loadSelectedPatientHandoffContext();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadSelectedPatientHandoffContext() async {
    final pid = _selectedPatientId;
    if (pid == null) return;
    try {
      final res = await _api.getPatientRecords(pid);
      if (!mounted) return;
      setState(() {
        _patientRecords =
            List<Map<String, dynamic>>.from(res['nursingRecords'] ?? []);
        _patientReports =
            List<Map<String, dynamic>>.from(res['medicalReports'] ?? []);
        _selectedRecordIds.clear();
        _selectedReportIds.clear();
      });
    } catch (_) {}
  }

  Future<void> _submitHandoff() async {
    final pid = _selectedPatientId;
    final docId = _selectedDoctorId;
    if (pid == null || docId == null) {
      ConsultToast.show(context, 'Select an assigned patient and doctor.',
          isError: true);
      return;
    }
    if (_obsCtrl.text.trim().isEmpty &&
        _concernsCtrl.text.trim().isEmpty &&
        _selectedReportIds.isEmpty &&
        _selectedRecordIds.isEmpty) {
      ConsultToast.show(
        context,
        'Include observations, pending concerns, or at least one record/report.',
        isError: true,
      );
      return;
    }

    setState(() => _submittingHandoff = true);
    try {
      await _api.submitDoctorHandoff(
        patientId: pid,
        targetDoctorId: docId,
        attachedReportIds: _selectedReportIds.toList(),
        attachedRecordIds: _selectedRecordIds.toList(),
        observationsSummary: _obsCtrl.text.trim(),
        pendingConcerns: _concernsCtrl.text.trim(),
        handoffSummary: _summaryCtrl.text.trim(),
        includeAiDraft: _includeAiDraft,
      );
      _obsCtrl.clear();
      _concernsCtrl.clear();
      _summaryCtrl.clear();
      _selectedReportIds.clear();
      _selectedRecordIds.clear();
      if (!mounted) return;
      ConsultToast.show(context, 'Clinical handoff forwarded to doctor!');
      await _load();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _submittingHandoff = false);
    }
  }

  List<Map<String, dynamic>> get _filteredPatients {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _patients.where((p) {
      if (_filterMode == 'unread' && ((p['unreadMessages'] as num?)?.toInt() ?? 0) == 0) {
        return false;
      }
      if (_filterMode == 'overdue' && ((p['overdueTasks'] as num?)?.toInt() ?? 0) == 0) {
        return false;
      }
      if (q.isNotEmpty) {
        final name = (p['name'] ?? '').toString().toLowerCase();
        final phone = (p['phoneNo'] ?? '').toString().toLowerCase();
        if (!name.contains(q) && !phone.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredPatients;
    final selectedPatient = _patients.firstWhere(
      (p) => p['patientId'] == _selectedPatientId,
      orElse: () => <String, dynamic>{},
    );
    final selectedName = selectedPatient['name']?.toString();

    final body = _loading
        ? const Center(child: CircularProgressIndicator(color: AppColors.brandPrimary))
        : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: ConsultInlineAlert(
                    title: 'Assigned Care Workspace',
                    message: _error!,
                    severity: ConsultAlertSeverity.error,
                  ),
                ),
              )
            : Column(
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    decoration: const BoxDecoration(
                      color: AppColors.bgSurface,
                      border: Border(
                        bottom: BorderSide(color: AppColors.borderSubtle),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _searchCtrl,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  hintText: 'Search assigned patients by name or phone...',
                                  prefixIcon: Icon(LucideIcons.search, size: 16),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Refresh assigned patients',
                              onPressed: _load,
                              icon: const Icon(LucideIcons.refreshCw, size: 18),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: Text('All Assigned (${_patients.length})'),
                              selected: _filterMode == 'all',
                              onSelected: (_) => setState(() => _filterMode = 'all'),
                            ),
                            ChoiceChip(
                              label: const Text('Unread Chat'),
                              selected: _filterMode == 'unread',
                              onSelected: (_) => setState(() => _filterMode = 'unread'),
                            ),
                            ChoiceChip(
                              label: const Text('Overdue Tasks'),
                              selected: _filterMode == 'overdue',
                              onSelected: (_) => setState(() => _filterMode = 'overdue'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (filtered.isEmpty)
                          Text(
                            _patients.isEmpty
                                ? 'No patients are currently assigned to you as primary nurse.'
                                : 'No assigned patients match your filter.',
                            style: GoogleFonts.manrope(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          )
                        else
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: filtered.map((p) {
                                final pid = p['patientId']?.toString() ?? '';
                                final unread = (p['unreadMessages'] as num?)?.toInt() ?? 0;
                                final overdue = (p['overdueTasks'] as num?)?.toInt() ?? 0;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    selected: pid == _selectedPatientId,
                                    label: Text(
                                      '${p['name']}'
                                      '${unread > 0 ? ' • $unread msg' : ''}'
                                      '${overdue > 0 ? ' • $overdue overdue' : ''}',
                                    ),
                                    onSelected: (_) {
                                      setState(() => _selectedPatientId = pid);
                                      _loadSelectedPatientHandoffContext();
                                    },
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                      ],
                    ),
                  ),
                  TabBar(
                    controller: _tabCtrl,
                    labelColor: AppColors.brandPrimary,
                    unselectedLabelColor: AppColors.textSecondary,
                    indicatorColor: AppColors.brandPrimary,
                    tabs: const [
                      Tab(icon: Icon(LucideIcons.messageSquare, size: 16), text: 'Private Chat'),
                      Tab(icon: Icon(LucideIcons.folderHeart, size: 16), text: 'Patient Records'),
                      Tab(icon: Icon(LucideIcons.sendToBack, size: 16), text: 'Doctor Handoff'),
                    ],
                  ),
                  Expanded(
                    child: _selectedPatientId == null
                        ? const Center(
                            child: ConsultEmptyState(
                              icon: LucideIcons.users,
                              title: 'No Assigned Patients',
                              message:
                                  'Once Hospital Admin assigns patients to you as primary nurse, their isolated private conversations, records, and handoffs appear here.',
                            ),
                          )
                        : TabBarView(
                            controller: _tabCtrl,
                            children: [
                              PrivateNurseChatScreen(
                                key: ValueKey('chat-$_selectedPatientId'),
                                patientId: _selectedPatientId,
                                patientName: selectedName,
                                embedded: true,
                              ),
                              PatientRecordsScreen(
                                key: ValueKey('rec-$_selectedPatientId'),
                                patientId: _selectedPatientId,
                                embedded: true,
                              ),
                              _buildHandoffTab(selectedName ?? 'Patient'),
                            ],
                          ),
                  ),
                ],
              );

    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(title: const Text('Assigned Patient Care')),
      body: body,
    );
  }

  Widget _buildHandoffTab(String patientName) {
    final sentForPatient = _sentHandoffs
        .where((h) => (h['patient_id'] is Map
                ? h['patient_id']['_id']?.toString()
                : h['patient_id']?.toString()) ==
            _selectedPatientId)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ConsultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConsultSectionHeader(
                title: 'Forward Records & Handoff for $patientName',
              ),
              const SizedBox(height: 12),
              if (_doctors.isEmpty)
                const ConsultInlineAlert(
                  title: 'No Verified Doctors Available',
                  message: 'A verified doctor must exist in the system to receive a handoff.',
                  severity: ConsultAlertSeverity.warning,
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _selectedDoctorId,
                  decoration: const InputDecoration(
                    labelText: 'Select Receiving Doctor *',
                    prefixIcon: Icon(LucideIcons.stethoscope, size: 17),
                  ),
                  items: _doctors
                      .map(
                        (d) => DropdownMenuItem<String>(
                          value: d['_id'].toString(),
                          child: Text(
                            '${d['name']} (${d['speciality'] ?? 'Specialist'})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedDoctorId = v),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _obsCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Nursing Observations Summary',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _concernsCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Pending Concerns / Escalation Questions',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _summaryCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Additional Handoff Notes (optional)',
                ),
              ),
              if (_patientReports.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Attach Medical Reports (${_selectedReportIds.length} selected)',
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _patientReports.map((rep) {
                    final id = rep['_id'].toString();
                    return FilterChip(
                      label: Text(rep['title']?.toString() ?? 'Report'),
                      selected: _selectedReportIds.contains(id),
                      onSelected: (v) => setState(() {
                        if (v) {
                          _selectedReportIds.add(id);
                        } else {
                          _selectedReportIds.remove(id);
                        }
                      }),
                    );
                  }).toList(),
                ),
              ],
              if (_patientRecords.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Attach Nursing Records / Vitals (${_selectedRecordIds.length} selected)',
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _patientRecords.map((rec) {
                    final id = rec['_id'].toString();
                    return FilterChip(
                      label: Text(rec['title']?.toString() ?? 'Record'),
                      selected: _selectedRecordIds.contains(id),
                      onSelected: (v) => setState(() {
                        if (v) {
                          _selectedRecordIds.add(id);
                        } else {
                          _selectedRecordIds.remove(id);
                        }
                      }),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _includeAiDraft,
                onChanged: (v) => setState(() => _includeAiDraft = v ?? false),
                title: const Text(
                  'Include clearly labelled AI handoff summary draft (requires physician verification — NOT a confirmed medical diagnosis)',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: (_submittingHandoff || _doctors.isEmpty) ? null : _submitHandoff,
                icon: _submittingHandoff
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(LucideIcons.send, size: 16),
                label: const Text('Forward Clinical Handoff to Doctor'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        ConsultSectionHeader(
          title: 'Sent Doctor Handoffs (${sentForPatient.length})',
        ),
        const SizedBox(height: 8),
        if (sentForPatient.isEmpty)
          const ConsultEmptyState(
            icon: LucideIcons.fileCheck2,
            title: 'No Doctor Handoffs Submitted Yet',
            message: 'Submitted clinical handoffs and physician responses appear here.',
          )
        else
          for (final h in sentForPatient)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ConsultCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'To: ${h['target_doctor_name'] ?? 'Doctor'}',
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        ConsultStatusBadge.fromStatus(
                          h['status']?.toString() ?? 'submitted',
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      h['observations_summary']?.toString() ??
                          h['summary_text']?.toString() ??
                          '',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    if ((h['clinician_instructions']?.toString() ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ConsultInlineAlert(
                        title: 'Physician Instructions (${h['acknowledged_by_name'] ?? 'Doctor'})',
                        message: h['clinician_instructions'].toString(),
                        severity: ConsultAlertSeverity.success,
                      ),
                    ],
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
