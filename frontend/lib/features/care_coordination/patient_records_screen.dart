import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/utils/file_upload_helper.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/care_coordination/care_coordination_api_service.dart';
import 'package:frontend/features/family_care/family_care_api_service.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class PatientRecordsScreen extends StatefulWidget {
  final String? patientId;
  final bool embedded;

  const PatientRecordsScreen({
    super.key,
    this.patientId,
    this.embedded = false,
  });

  @override
  State<PatientRecordsScreen> createState() => _PatientRecordsScreenState();
}

class _PatientRecordsScreenState extends State<PatientRecordsScreen> {
  final CareCoordinationApiService _api = CareCoordinationApiService();
  final FamilyCareApiService _familyApi = FamilyCareApiService();
  final ApiService _baseApi = ApiService();

  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _resolvedPatientId;
  String _role = 'patient';
  bool _canEdit = false;
  List<Map<String, dynamic>> _linkedPatients = [];
  Map<String, dynamic>? _patient;
  Map<String, dynamic>? _assignedNurse;
  List<Map<String, dynamic>> _nursingRecords = [];
  List<Map<String, dynamic>> _medicalReports = [];

  @override
  void initState() {
    super.initState();
    _initAndLoad();
  }

  @override
  void didUpdateWidget(covariant PatientRecordsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.patientId != oldWidget.patientId && widget.patientId != null) {
      _resolvedPatientId = widget.patientId;
      _loadRecords();
    }
  }

  Future<void> _initAndLoad() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _role = await TokenStorage.getUserRole() ?? 'patient';
      if (widget.patientId != null && widget.patientId!.isNotEmpty) {
        _resolvedPatientId = widget.patientId;
      } else if (_role == 'patient') {
        final token = await TokenStorage.getToken();
        final prof = await _baseApi.get('/patient/profile', token: token);
        _resolvedPatientId = prof['fullPatientInfo']?['_id']?.toString();
      } else if (_role == 'family') {
        final access = await _familyApi.getAccessOverview();
        _linkedPatients = List<Map<String, dynamic>>.from(access['caringFor'] ?? []);
        if (_linkedPatients.isNotEmpty) {
          final pat = _linkedPatients.first['patient_id'];
          _resolvedPatientId = pat is Map ? pat['_id']?.toString() : pat?.toString();
        }
      }
      await _loadRecords();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadRecords() async {
    final pid = _resolvedPatientId;
    if (pid == null || pid.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _api.getPatientRecords(pid);
      if (!mounted) return;
      setState(() {
        _canEdit = res['canEdit'] == true;
        _patient = res['patient'] as Map<String, dynamic>?;
        _assignedNurse = res['assignedNurse'] as Map<String, dynamic>?;
        _nursingRecords = List<Map<String, dynamic>>.from(res['nursingRecords'] ?? []);
        _medicalReports = List<Map<String, dynamic>>.from(res['medicalReports'] ?? []);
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

  Future<void> _openRecordDialog({Map<String, dynamic>? existing}) async {
    final pid = _resolvedPatientId;
    if (pid == null) return;
    final titleCtrl = TextEditingController(text: existing?['title']?.toString() ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes']?.toString() ?? '');
    final existingVitals = existing?['vitals'] as Map? ?? {};
    final tempCtrl = TextEditingController(text: existingVitals['temperature_f']?.toString() ?? '');
    final sysCtrl = TextEditingController(text: existingVitals['bp_systolic']?.toString() ?? '');
    final diaCtrl = TextEditingController(text: existingVitals['bp_diastolic']?.toString() ?? '');
    final hrCtrl = TextEditingController(text: existingVitals['heart_rate']?.toString() ?? '');
    final spo2Ctrl = TextEditingController(text: existingVitals['spo2']?.toString() ?? '');
    final reasonCtrl = TextEditingController();
    String recordType = existing?['record_type']?.toString() ?? 'vitals';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AppColors.bgSurface,
          title: Text(existing == null ? 'Log Patient Record / Vitals' : 'Update Nursing Documentation'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (existing == null)
                  DropdownButtonFormField<String>(
                    initialValue: recordType,
                    decoration: const InputDecoration(labelText: 'Record Type'),
                    items: const [
                      DropdownMenuItem(value: 'vitals', child: Text('Vitals & Monitoring')),
                      DropdownMenuItem(value: 'observation', child: Text('Clinical Observation')),
                      DropdownMenuItem(value: 'nursing_note', child: Text('Nursing Note')),
                      DropdownMenuItem(value: 'care_documentation', child: Text('Care Plan Documentation')),
                    ],
                    onChanged: (v) => setDlg(() => recordType = v ?? 'observation'),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Clinical Notes / Observations'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: tempCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Temp (°F)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: spo2Ctrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'SpO₂ (%)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: hrCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'HR (bpm)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: sysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'BP Systolic'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: diaCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'BP Diastolic'),
                      ),
                    ),
                  ],
                ),
                if (existing != null) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(labelText: 'Revision Reason'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: Text(existing == null ? 'Save Record' : 'Update Record'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    final vitalsMap = <String, num?>{
      if (num.tryParse(tempCtrl.text.trim()) != null) 'temperature_f': num.parse(tempCtrl.text.trim()),
      if (num.tryParse(spo2Ctrl.text.trim()) != null) 'spo2': num.parse(spo2Ctrl.text.trim()),
      if (num.tryParse(hrCtrl.text.trim()) != null) 'heart_rate': num.parse(hrCtrl.text.trim()),
      if (num.tryParse(sysCtrl.text.trim()) != null) 'bp_systolic': num.parse(sysCtrl.text.trim()),
      if (num.tryParse(diaCtrl.text.trim()) != null) 'bp_diastolic': num.parse(diaCtrl.text.trim()),
    };

    setState(() => _busy = true);
    try {
      if (existing == null) {
        await _api.createNursingRecord(
          patientId: pid,
          recordType: recordType,
          category: recordType == 'vitals' ? 'vital_signs' : 'general',
          title: titleCtrl.text.trim(),
          notes: notesCtrl.text.trim(),
          vitals: vitalsMap.isNotEmpty ? vitalsMap : null,
        );
      } else {
        await _api.updateNursingRecord(
          recordId: existing['_id'].toString(),
          title: titleCtrl.text.trim(),
          notes: notesCtrl.text.trim(),
          vitals: vitalsMap.isNotEmpty ? vitalsMap : null,
          changeReason: reasonCtrl.text.trim(),
        );
      }
      if (!mounted) return;
      ConsultToast.show(context, 'Patient record saved cleanly');
      await _loadRecords();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openUploadReportDialog() async {
    final pid = _resolvedPatientId;
    if (pid == null) return;
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final textCtrl = TextEditingController();
    String category = 'lab';
    List<int>? pickedBytes;
    String? pickedName;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AppColors.bgSurface,
          title: const Text('Upload & Categorize Medical Report'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Report Title *'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(value: 'lab', child: Text('Lab Report')),
                    DropdownMenuItem(value: 'imaging', child: Text('Imaging / Radiology')),
                    DropdownMenuItem(value: 'prescription', child: Text('Prescription')),
                    DropdownMenuItem(value: 'discharge', child: Text('Discharge Summary')),
                    DropdownMenuItem(value: 'other', child: Text('Other Document')),
                  ],
                  onChanged: (v) => setDlg(() => category = v ?? 'lab'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Nursing Context / Notes'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: textCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Report Summary Text (optional if attaching file)'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final picked = await pickUploadFile(
                        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'txt', 'doc', 'docx'],
                      );
                      if (picked != null) {
                        setDlg(() {
                          pickedBytes = picked.bytes;
                          pickedName = picked.fileName;
                        });
                      }
                    } catch (e) {
                      if (!ctx.mounted) return;
                      ConsultToast.show(ctx, e.toString().replaceFirst('Exception: ', ''), isError: true);
                    }
                  },
                  icon: const Icon(LucideIcons.upload, size: 16),
                  label: Text(pickedName ?? 'Choose Report File (PDF / Image)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (pickedBytes == null && textCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Upload & Categorize'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _api.uploadNursingReport(
        patientId: pid,
        title: titleCtrl.text.trim().isEmpty ? (pickedName ?? 'Report') : titleCtrl.text.trim(),
        category: category,
        notes: notesCtrl.text.trim(),
        rawText: textCtrl.text.trim(),
        fileBytes: pickedBytes,
        fileName: pickedName,
      );
      if (!mounted) return;
      ConsultToast.show(context, 'Report uploaded and categorized cleanly');
      await _loadRecords();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _fmtDate(dynamic iso) {
    final dt = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (dt == null) return '';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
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
                    title: 'Patient Records Notice',
                    message: _error!,
                    severity: ConsultAlertSeverity.error,
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: _loadRecords,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_role == 'family' && _linkedPatients.length > 1) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _linkedPatients.map((lp) {
                            final pat = lp['patient_id'];
                            final pid = pat is Map ? pat['_id']?.toString() : pat?.toString();
                            final pname = pat is Map ? pat['name']?.toString() : 'Patient';
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(pname ?? 'Patient'),
                                selected: pid == _resolvedPatientId,
                                onSelected: (_) {
                                  setState(() => _resolvedPatientId = pid);
                                  _loadRecords();
                                },
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_canEdit)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: _busy ? null : () => _openRecordDialog(),
                              icon: const Icon(LucideIcons.plus, size: 16),
                              label: const Text('Add Vitals / Observation'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _openUploadReportDialog,
                              icon: const Icon(LucideIcons.upload, size: 16),
                              label: const Text('Upload & Categorize Report'),
                            ),
                          ],
                        ),
                      ),
                    if (_patient != null)
                      ConsultCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.folderHeart, color: AppColors.brandPrimary),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Structured Clinical Records • ${_patient!['name']}'
                                '${_assignedNurse != null ? ' • Primary Nurse: ${_assignedNurse!['name']}' : ''}',
                                style: GoogleFonts.poppins(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            ConsultStatusBadge(
                              label: _canEdit ? 'NURSE AUTHOR' : 'READ ONLY',
                              color: _canEdit ? AppColors.statusSuccess : AppColors.brandNavy,
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    const ConsultSectionHeader(
                      title: 'Nursing Vitals, Observations & Care Documentation',
                    ),
                    const SizedBox(height: 10),
                    if (_nursingRecords.isEmpty)
                      const ConsultEmptyState(
                        icon: LucideIcons.clipboardList,
                        title: 'No Nursing Records Logged Yet',
                        message:
                            'Structured vitals, clinical observations, and nursing documentation will appear here separately from chat messages.',
                      )
                    else
                      for (final r in _nursingRecords) _buildRecordCard(r),
                    const SizedBox(height: 18),
                    const ConsultSectionHeader(title: 'Categorized Medical Reports'),
                    const SizedBox(height: 10),
                    if (_medicalReports.isEmpty)
                      const ConsultEmptyState(
                        icon: LucideIcons.fileText,
                        title: 'No Medical Reports Attached',
                        message: 'Uploaded lab and imaging reports appear here.',
                      )
                    else
                      for (final rep in _medicalReports) _buildReportCard(rep),
                  ],
                ),
              );

    if (widget.embedded) return content;
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(
        title: const Text('Patient Records'),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw, size: 18),
            onPressed: _loadRecords,
          ),
        ],
      ),
      body: content,
    );
  }

  Widget _buildRecordCard(Map<String, dynamic> r) {
    final vitals = r['vitals'] as Map?;
    final revs = List<dynamic>.from(r['revision_history'] ?? const []);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ConsultCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ConsultStatusBadge(
                  label: (r['record_type'] ?? 'observation').toString().toUpperCase(),
                  color: AppColors.brandPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    r['title']?.toString() ?? 'Record',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (_canEdit)
                  IconButton(
                    tooltip: 'Edit Documentation',
                    icon: const Icon(LucideIcons.pencil, size: 16),
                    onPressed: () => _openRecordDialog(existing: r),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Recorded by ${r['nurse_name'] ?? 'Nurse'} • ${_fmtDate(r['createdAt'])}'
              '${revs.isNotEmpty ? ' • ${revs.length} revision(s)' : ''}',
              style: GoogleFonts.manrope(color: AppColors.textMuted, fontSize: 11.5),
            ),
            if ((r['notes']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                r['notes'].toString(),
                style: GoogleFonts.manrope(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
            if (vitals != null &&
                vitals.values.any((v) => v != null)) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (vitals['temperature_f'] != null)
                    _vitalChip('Temp', '${vitals['temperature_f']} °F'),
                  if (vitals['spo2'] != null)
                    _vitalChip('SpO₂', '${vitals['spo2']}%'),
                  if (vitals['heart_rate'] != null)
                    _vitalChip('HR', '${vitals['heart_rate']} bpm'),
                  if (vitals['bp_systolic'] != null && vitals['bp_diastolic'] != null)
                    _vitalChip('BP', '${vitals['bp_systolic']}/${vitals['bp_diastolic']}'),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReportCard(Map<String, dynamic> rep) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ConsultCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ConsultStatusBadge(
                  label: (rep['category'] ?? 'lab').toString().toUpperCase(),
                  color: AppColors.statusInfo,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    rep['title']?.toString() ?? 'Report',
                    style: GoogleFonts.poppins(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  _fmtDate(rep['report_date'] ?? rep['createdAt']),
                  style: GoogleFonts.manrope(color: AppColors.textMuted, fontSize: 11.5),
                ),
              ],
            ),
            if ((rep['patient_summary']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                rep['patient_summary'].toString(),
                style: GoogleFonts.manrope(color: AppColors.textSecondary, fontSize: 12.5),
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
                label: Text(rep['file_name']?.toString() ?? 'Open Attachment'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _vitalChip(String label, String val) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Text(
        '$label: $val',
        style: GoogleFonts.manrope(
          color: AppColors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
