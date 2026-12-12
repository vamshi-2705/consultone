import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/utils/file_upload_helper.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';
import 'package:frontend/features/health_intelligence/intelligence_api_service.dart';
import 'package:frontend/features/ai_assistant/ai_healthcare_assistant_screen.dart';
import 'package:frontend/patient/screens/patient_consultation_chat_screen.dart';

class PatientHealthHubScreen extends StatefulWidget {
  final String? patientId;
  final String? patientName;
  final bool isStaffView;
  final int initialTab;
  final bool embedded;

  const PatientHealthHubScreen({
    super.key,
    this.patientId,
    this.patientName,
    this.isStaffView = false,
    this.initialTab = 0,
    this.embedded = false,
  });

  @override
  State<PatientHealthHubScreen> createState() => _PatientHealthHubScreenState();
}

class _PatientHealthHubScreenState extends State<PatientHealthHubScreen>
    with SingleTickerProviderStateMixin {
  static const Color kPrimary = AppColors.brandPrimary;
  static const Color kBg = AppColors.bgPrimary;
  static const Color kSurface = AppColors.bgSurface;
  static const Color kSurfaceLight = AppColors.bgSurfaceElevated;
  static const Color kTeal = AppColors.brandPrimary;
  static const Color kAmber = AppColors.statusWarning;
  static const Color kRed = AppColors.statusDanger;

  final IntelligenceApiService _api = IntelligenceApiService();
  late TabController _tabCtrl;

  String? _activePatientId;
  String? _activePatientName;

  bool _loading = false;
  bool _submitting = false;
  String? _errorMsg;

  // Staff patient picker state
  final TextEditingController _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _patients = [];

  // Timeline & Reports state
  List<Map<String, dynamic>> _timeline = [];
  Map<String, dynamic> _counts = {};
  String _timelineFilter = 'all';
  List<Map<String, dynamic>> _reports = [];
  final Set<String> _selectedReportIds = {};
  Map<String, dynamic>? _comparisonResult;

  // Medical profile controllers
  final _bloodCtrl = TextEditingController();
  final _allergiesCtrl = TextEditingController();
  final _conditionsCtrl = TextEditingController();
  final _surgeriesCtrl = TextEditingController();
  final _familyCtrl = TextEditingController();
  final _ecNameCtrl = TextEditingController();
  final _ecRelCtrl = TextEditingController();
  final _ecPhoneCtrl = TextEditingController();
  List<Map<String, dynamic>> _medications = [];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _activePatientId = widget.patientId;
    _activePatientName = widget.patientName;

    if (widget.isStaffView && _activePatientId == null) {
      _loadPatients();
    } else {
      _loadAllData();
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    _bloodCtrl.dispose();
    _allergiesCtrl.dispose();
    _conditionsCtrl.dispose();
    _surgeriesCtrl.dispose();
    _familyCtrl.dispose();
    _ecNameCtrl.dispose();
    _ecRelCtrl.dispose();
    _ecPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPatients([String query = '']) async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });
    try {
      final list = await _api.searchPatients(query: query);
      if (!mounted) return;
      setState(() => _patients = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadAllData() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });
    try {
      final results = await Future.wait([
        _api.getTimeline(patientId: _activePatientId),
        _api.listReports(patientId: _activePatientId),
      ]);
      if (!mounted) return;

      final timelineData = results[0] as Map<String, dynamic>;
      final reportsList = results[1] as List<Map<String, dynamic>>;

      final profile =
          (timelineData['profile'] as Map<String, dynamic>?) ?? {};
      final patientInfo =
          (timelineData['patient'] as Map<String, dynamic>?) ?? {};

      _populateProfileFields(profile);

      setState(() {
        _activePatientName ??= patientInfo['name']?.toString();
        _counts = Map<String, dynamic>.from(timelineData['counts'] ?? {});
        _timeline = List<Map<String, dynamic>>.from(
          timelineData['timeline'] ?? [],
        );
        _reports = reportsList;
        _selectedReportIds.removeWhere(
          (id) => !_reports.any((r) => r['_id'] == id),
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _populateProfileFields(Map<String, dynamic> p) {
    _bloodCtrl.text = (p['blood_group'] ?? '').toString();
    _allergiesCtrl.text =
        List<String>.from(p['allergies'] ?? []).join(', ');
    _conditionsCtrl.text =
        List<String>.from(p['chronic_conditions'] ?? []).join(', ');
    _surgeriesCtrl.text =
        List<String>.from(p['past_surgeries'] ?? []).join(', ');
    _familyCtrl.text = (p['family_history'] ?? '').toString();

    final ec = (p['emergency_contact'] as Map<String, dynamic>?) ?? {};
    _ecNameCtrl.text = (ec['name'] ?? '').toString();
    _ecRelCtrl.text = (ec['relation'] ?? '').toString();
    _ecPhoneCtrl.text = (ec['phone'] ?? '').toString();

    _medications = List<Map<String, dynamic>>.from(
      p['current_medications'] ?? [],
    );
  }

  Future<void> _saveMedicalProfile() async {
    setState(() => _submitting = true);
    try {
      List<String> splitCsv(String text) => text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      await _api.updateMedicalProfile(
        {
          'blood_group': _bloodCtrl.text.trim(),
          'allergies': splitCsv(_allergiesCtrl.text),
          'chronic_conditions': splitCsv(_conditionsCtrl.text),
          'past_surgeries': splitCsv(_surgeriesCtrl.text),
          'family_history': _familyCtrl.text.trim(),
          'current_medications': _medications,
          'emergency_contact': {
            'name': _ecNameCtrl.text.trim(),
            'relation': _ecRelCtrl.text.trim(),
            'phone': _ecPhoneCtrl.text.trim(),
          },
        },
        patientId: _activePatientId,
      );
      if (!mounted) return;
      _showSnack('Medical history updated cleanly', kTeal);
      await _loadAllData();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _uploadReportFlow({bool textOnly = false}) async {
    final titleCtrl = TextEditingController();
    final textCtrl = TextEditingController();
    String category = 'lab';
    List<int>? fileBytes;
    String? fileName;

    if (!textOnly) {
      try {
        final picked = await pickUploadFile(
          allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf', 'txt'],
        );
        if (picked == null) return;
        fileBytes = picked.bytes;
        fileName = picked.fileName;
        titleCtrl.text = fileName.replaceAll(RegExp(r'\.[^.]+$'), '');
      } catch (e) {
        if (!mounted) return;
        _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
        return;
      }
    }

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: kSurface,
          title: Text(
            textOnly ? 'Enter Report Text' : 'Upload Report: $fileName',
            style: GoogleFonts.poppins(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Report Title (e.g. Lipid Panel)'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  dropdownColor: kSurface,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Category'),
                  items: const [
                    DropdownMenuItem(value: 'lab', child: Text('Lab Report')),
                    DropdownMenuItem(value: 'imaging', child: Text('Imaging')),
                    DropdownMenuItem(
                        value: 'prescription', child: Text('Prescription')),
                    DropdownMenuItem(
                        value: 'discharge', child: Text('Discharge Summary')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) => setDlg(() => category = v ?? 'lab'),
                ),
                if (textOnly) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: textCtrl,
                    maxLines: 5,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: _inputDeco(
                      'Paste lab values (e.g. Hemoglobin 11.8 g/dL, HbA1c 6.4%)',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kPrimary),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Extract & Save',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    if (textOnly && textCtrl.text.trim().isEmpty) {
      _showSnack('Please paste report text to extract', kAmber);
      return;
    }

    setState(() => _submitting = true);
    try {
      await _api.uploadReport(
        patientId: _activePatientId,
        title: titleCtrl.text.trim(),
        category: category,
        rawText: textCtrl.text.trim(),
        fileBytes: fileBytes,
        fileName: fileName,
      );
      if (!mounted) return;
      _showSnack('Report analyzed & added to timeline', kTeal);
      await _loadAllData();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _runComparison() async {
    final ids = _selectedReportIds.length >= 2
        ? _selectedReportIds.toList()
        : _reports.take(2).map((r) => r['_id'].toString()).toList();
    if (ids.length < 2) {
      _showSnack('Upload at least 2 reports to compare trends', kAmber);
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await _api.compareReports(
        reportIds: ids,
        patientId: _activePatientId,
      );
      if (!mounted) return;
      setState(() => _comparisonResult = res['comparison']);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _deleteReport(String id) async {
    final ok = await showConsultConfirmDialog(
      context,
      title: 'Delete Medical Report',
      message: 'This will remove the report and extracted parameters from your timeline.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    setState(() => _submitting = true);
    try {
      await _api.deleteReport(id);
      if (!mounted) return;
      _showSnack('Report removed', kTeal);
      await _loadAllData();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _generateSummaryForConsultation(String consultId) async {
    setState(() => _submitting = true);
    try {
      final res = await _api.generateConsultationSummary(consultId);
      if (!mounted) return;
      final summary = res['summary'] as Map<String, dynamic>?;
      await _loadAllData();
      if (!mounted || summary == null) return;
      _showConsultationSummaryDialog(summary, consultId);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showConsultationSummaryDialog(
    Map<String, dynamic> summary,
    String consultId,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text(
          'AI Clinical Consultation Summary',
          style: GoogleFonts.poppins(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _summaryBlock('Chief Complaint', summary['chief_complaint']),
              _summaryBlock('Clinical Findings', summary['clinical_findings']),
              _summaryBlock('Treatment Plan', summary['treatment_plan']),
              _summaryBlock('Patient Takeaways', summary['patient_takeaways']),
              _summaryBlock('Follow-up Notes', summary['follow_up_notes']),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PatientConsultationChatScreen(
                    consultationId: consultId,
                    isEmergency: false,
                    isDoctor: widget.isStaffView,
                  ),
                ),
              );
            },
            child: const Text('Open Full Chat'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kPrimary),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _summaryBlock(String label, dynamic val) {
    final text = (val ?? '').toString().trim();
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              color: kTeal,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            text,
            style:
                GoogleFonts.manrope(color: AppColors.textSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }

  void _showEventSheet(Map<String, dynamic> event) {
    final type = event['eventType']?.toString() ?? '';
    final meta = Map<String, dynamic>.from(event['metadata'] ?? {});

    if (type == 'consultation') {
      final existingSummary =
          meta['ai_summary'] as Map<String, dynamic>?;
      final hasGenerated = existingSummary != null &&
          existingSummary['generated_at'] != null;
      if (hasGenerated) {
        _showConsultationSummaryDialog(
          existingSummary,
          event['id'].toString(),
        );
      } else {
        showModalBottomSheet(
          context: context,
          backgroundColor: kSurface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (ctx) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event['title'] ?? 'Consultation',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Problem: ${event['subtitle'] ?? 'N/A'}',
                  style: GoogleFonts.manrope(color: AppColors.textSecondary),
                ),
                if ((meta['doctorTextResponse'] ?? '').toString().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Doctor Notes: ${meta['doctorTextResponse']}',
                      style: GoogleFonts.manrope(color: kTeal),
                    ),
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        icon: const Icon(Icons.auto_awesome, color: Colors.white),
                        label: const Text(
                          'Generate AI Summary',
                          style: TextStyle(color: Colors.white),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _generateSummaryForConsultation(
                            event['id'].toString(),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PatientConsultationChatScreen(
                              consultationId: event['id'].toString(),
                              isEmergency: meta['type'] == 'emergency',
                              isDoctor: widget.isStaffView,
                            ),
                          ),
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }
      return;
    }

    if (type == 'medical_report') {
      final metrics = List<Map<String, dynamic>>.from(
        meta['structured_metrics'] ?? [],
      );
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: kSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                event['title'] ?? 'Medical Report',
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              if ((meta['patient_summary'] ?? '').toString().isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: kSurfaceLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    meta['patient_summary'].toString(),
                    style: GoogleFonts.manrope(
                        color: AppColors.textPrimary, fontSize: 13),
                  ),
                ),
              const SizedBox(height: 14),
              if (metrics.isNotEmpty) ...[
                Text(
                  'Extracted Metrics',
                  style: GoogleFonts.poppins(
                    color: kTeal,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                ...metrics.map((m) => _metricRow(m)),
              ],
              if ((meta['extracted_text'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Clinical Extraction',
                  style: GoogleFonts.poppins(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  meta['extracted_text'].toString(),
                  style: GoogleFonts.manrope(
                      color: AppColors.textSecondary, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      );
      return;
    }

    // ER visit sheet
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              event['title'] ?? 'ER Visit',
              style: GoogleFonts.poppins(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Complaint: ${event['subtitle'] ?? 'N/A'}',
              style: GoogleFonts.manrope(color: AppColors.textSecondary),
            ),
            Text(
              'Severity: ${event['severity'] ?? 'N/A'} | Status: ${event['status'] ?? 'N/A'}',
              style: GoogleFonts.manrope(color: kAmber),
            ),
            if ((meta['clinical_summary'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  meta['clinical_summary'].toString(),
                  style: GoogleFonts.manrope(color: AppColors.textPrimary),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _metricRow(Map<String, dynamic> m) {
    final status = (m['status'] ?? 'unknown').toString();
    final color = status == 'normal'
        ? kTeal
        : (status == 'high' || status == 'abnormal')
            ? kRed
            : status == 'low'
                ? kAmber
                : AppColors.textMuted;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kSurfaceLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m['name']?.toString() ?? 'Metric',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if ((m['reference_range'] ?? '').toString().isNotEmpty)
                  Text(
                    'Ref: ${m['reference_range']}',
                    style: GoogleFonts.manrope(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            '${m['value'] ?? ''} ${m['unit'] ?? ''}'.trim(),
            style: GoogleFonts.poppins(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              status.toUpperCase(),
              style: GoogleFonts.poppins(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showingPicker = widget.isStaffView && _activePatientId == null;

    final tabBar = TabBar(
      controller: _tabCtrl,
      indicatorColor: kTeal,
      labelColor: AppColors.brandPrimary,
      unselectedLabelColor: AppColors.textMuted,
      tabs: const [
        Tab(icon: Icon(LucideIcons.activity, size: 18), text: 'Timeline'),
        Tab(icon: Icon(LucideIcons.fileSearch, size: 18), text: 'Reports'),
        Tab(icon: Icon(LucideIcons.clipboardList, size: 18), text: 'History'),
      ],
    );

    final mainStack = Stack(
      children: [
        showingPicker
            ? _buildPatientPicker()
            : _loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: ConsultSkeletonList(count: 4),
                  )
                : _errorMsg != null
                    ? Center(
                        child: ConsultMaxWidthContainer(
                          maxWidth: 520,
                          child: ConsultErrorState(
                            message: _errorMsg!,
                            onRetry: _loadAllData,
                          ),
                        ),
                      )
                    : TabBarView(
                        controller: _tabCtrl,
                        children: [
                          _buildTimelineTab(),
                          _buildReportsTab(),
                          _buildMedicalProfileTab(),
                        ],
                      ),
        if (_submitting)
          Container(
            color: Colors.black54,
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: kTeal),
                  SizedBox(height: 12),
                  Text(
                    'Processing with ConsultOne AI...',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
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
                  breadcrumbs: const [
                    'ConsultOne AI',
                    'Patient Care',
                    'Health Intelligence',
                  ],
                  title: _activePatientName != null
                      ? 'Health Timeline • $_activePatientName'
                      : 'Patient Health Intelligence',
                  subtitle:
                      'Unified chronological timeline, report metric extraction & historical comparison',
                  secondaryActions: [
                    if (widget.isStaffView && _activePatientId != null)
                      OutlinedButton.icon(
                        icon: const Icon(LucideIcons.users, size: 15),
                        label: const Text('Switch Patient'),
                        onPressed: () {
                          setState(() {
                            _activePatientId = null;
                            _activePatientName = null;
                            _comparisonResult = null;
                          });
                          _loadPatients(_searchCtrl.text.trim());
                        },
                      ),
                    if (!showingPicker)
                      IconButton(
                        tooltip: 'Refresh',
                        icon: const Icon(LucideIcons.refreshCw, size: 18),
                        onPressed: _loadAllData,
                      ),
                  ],
                ),
              ),
            ),
            if (!showingPicker)
              Container(
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppColors.borderSubtle),
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1320),
                    child: tabBar,
                  ),
                ),
              ),
            Expanded(child: mainStack),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: AppColors.bgSecondary,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Health Intelligence',
              style: GoogleFonts.poppins(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_activePatientName != null)
              Text(
                _activePatientName!,
                style: GoogleFonts.manrope(color: kTeal, fontSize: 12),
              ),
          ],
        ),
        actions: [
          if (widget.isStaffView && _activePatientId != null)
            IconButton(
              tooltip: 'Switch Patient',
              icon: const Icon(LucideIcons.users, color: AppColors.textSecondary),
              onPressed: () {
                setState(() {
                  _activePatientId = null;
                  _activePatientName = null;
                  _comparisonResult = null;
                });
                _loadPatients(_searchCtrl.text.trim());
              },
            ),
          if (!showingPicker)
            IconButton(
              icon: const Icon(LucideIcons.refreshCw, color: AppColors.textSecondary),
              onPressed: _loadAllData,
            ),
        ],
        bottom: showingPicker ? null : tabBar,
      ),
      body: mainStack,
    );
  }

  Widget _buildPatientPicker() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchCtrl,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: _inputDeco('Search patient by name, email or phone')
                .copyWith(
              suffixIcon: IconButton(
                icon: const Icon(Icons.search, color: kTeal),
                onPressed: () => _loadPatients(_searchCtrl.text.trim()),
              ),
            ),
            onSubmitted: (v) => _loadPatients(v.trim()),
          ),
          const SizedBox(height: 14),
          Text(
            'Select a patient to view timeline & clinical intelligence',
            style: GoogleFonts.manrope(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: kTeal))
                : _patients.isEmpty
                    ? Center(
                        child: Text(
                          'No matching patients found.',
                          style: GoogleFonts.manrope(color: AppColors.textMuted),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _patients.length,
                        itemBuilder: (_, i) {
                          final p = _patients[i];
                          return Card(
                            color: kSurface,
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: const BorderSide(color: AppColors.borderSubtle),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: AppColors.navBackground,
                                child: Text(
                                  (p['name'] ?? 'P')
                                      .toString()
                                      .substring(0, 1)
                                      .toUpperCase(),
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                              title: Text(
                                p['name']?.toString() ?? 'Patient',
                                style: GoogleFonts.poppins(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${p['email'] ?? ''} • ${p['phoneNo'] ?? ''}',
                                style: GoogleFonts.manrope(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              trailing: const Icon(
                                Icons.arrow_forward_ios,
                                color: kTeal,
                                size: 16,
                              ),
                              onTap: () {
                                setState(() {
                                  _activePatientId = p['_id']?.toString();
                                  _activePatientName = p['name']?.toString();
                                });
                                _loadAllData();
                              },
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Future<void> _recordClinicalActionDialog() async {
    if (_activePatientId == null) return;
    final titleCtrl = TextEditingController(text: 'Clinician Review Action');
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Record Clinical Action on Timeline',
            style: TextStyle(color: AppColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Action Title'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                  labelText: 'Clinical Review / Advice Notes'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save Action')),
        ],
      ),
    );
    if (ok == true && descCtrl.text.trim().isNotEmpty) {
      await CareLoopApiService().recordClinicalEvent(
        patientId: _activePatientId!,
        title: titleCtrl.text.trim(),
        description: descCtrl.text.trim(),
      );
      if (!mounted) return;
      _showSnack('Clinical action recorded on patient timeline', kTeal);
      await _loadAllData();
    }
    titleCtrl.dispose();
    descCtrl.dispose();
  }

  Widget _buildTimelineTab() {
    final filtered = _timelineFilter == 'all'
        ? _timeline
        : _timeline.where((e) => e['eventType'] == _timelineFilter).toList();

    return RefreshIndicator(
      onRefresh: _loadAllData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              _statChip('Total', _counts['total'] ?? 0, kPrimary),
              const SizedBox(width: 8),
              _statChip('Consults', _counts['consultations'] ?? 0, kTeal),
              const SizedBox(width: 8),
              _statChip('ER', _counts['er_visits'] ?? 0, kRed),
              const SizedBox(width: 8),
              _statChip('Reports', _counts['medical_reports'] ?? 0, kAmber),
            ],
          ),
          if (widget.isStaffView && _activePatientId != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: kPrimary),
                onPressed: _recordClinicalActionDialog,
                icon: const Icon(LucideIcons.stethoscope, size: 15),
                label: const Text('Record Clinical Action'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in const [
                  ('all', 'All Events'),
                  ('medical_report', 'Reports'),
                  ('consultation', 'Consultations'),
                  ('er_visit', 'ER Visits'),
                  ('alert', 'Alerts'),
                  ('follow_up', 'Follow-ups'),
                  ('consent_updated', 'Consent'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _timelineFilter == item.$1,
                      selectedColor: AppColors.navBackground,
                      backgroundColor: kSurface,
                      labelStyle: TextStyle(
                        color: _timelineFilter == item.$1
                            ? Colors.white
                            : AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) =>
                          setState(() => _timelineFilter = item.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Text(
                'No health events yet. Upload a medical report or complete a consultation to build your timeline.',
                style: GoogleFonts.manrope(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            )
          else
            ...filtered.map(_buildTimelineCard),
        ],
      ),
    );
  }

  Widget _statChip(String label, dynamic count, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: GoogleFonts.poppins(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              label,
              style: GoogleFonts.manrope(color: AppColors.textSecondary, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineCard(Map<String, dynamic> e) {
    final type = e['eventType']?.toString() ?? 'other';
    final dateStr = (e['timestamp'] ?? '').toString().split('T').first;
    final icon = type == 'consultation'
        ? Icons.medical_services
        : (type == 'er_visit' || type == 'alert' || type == 'er_condition_worsened')
            ? Icons.emergency
            : type == 'follow_up' || type == 'discharge'
                ? Icons.assignment_turned_in
                : type == 'consent_updated'
                    ? Icons.verified_user
                    : Icons.description;
    final accent = type == 'consultation'
        ? kTeal
        : (type == 'er_visit' || type == 'alert' || type == 'er_condition_worsened')
            ? kRed
            : type == 'consent_updated'
                ? kPrimary
                : kAmber;

    return Card(
      color: kSurface,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.borderSubtle),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _showEventSheet(e),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          type.replaceAll('_', ' ').toUpperCase(),
                          style: GoogleFonts.poppins(
                            color: accent,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          dateStr,
                          style: GoogleFonts.manrope(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      e['title']?.toString() ?? '',
                      style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      e['subtitle']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.upload_file, color: Colors.white),
                label: const Text(
                  'Upload File',
                  style: TextStyle(color: Colors.white),
                ),
                onPressed: () => _uploadReportFlow(textOnly: false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: kTeal),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.edit_note, color: kTeal),
                label: const Text('Enter Text', style: TextStyle(color: kTeal)),
                onPressed: () => _uploadReportFlow(textOnly: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: kTeal,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          icon: const Icon(Icons.compare_arrows),
          label: Text(
            _selectedReportIds.length >= 2
                ? 'Compare ${_selectedReportIds.length} Selected Reports'
                : 'Compare Latest Reports (${_reports.length >= 2 ? "Ready" : "Need 2+"})',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          onPressed: _reports.length >= 2 ? _runComparison : null,
        ),
        if (_comparisonResult != null) ...[
          const SizedBox(height: 16),
          _buildComparisonPanel(_comparisonResult!),
        ],
        const SizedBox(height: 16),
        if (_reports.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Text(
              'No saved reports yet. Upload lab results or discharge summaries to extract metrics and track changes over time.',
              style: GoogleFonts.manrope(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          )
        else
          ..._reports.map(_buildReportCard),
      ],
    );
  }

  Widget _buildComparisonPanel(Map<String, dynamic> comp) {
    final trends = List<Map<String, dynamic>>.from(comp['metric_trends'] ?? []);
    final obs = List<String>.from(comp['key_observations'] ?? []);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kSurfaceLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kTeal.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights, color: kTeal),
              const SizedBox(width: 8),
              Text(
                'Historical Report Comparison',
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            comp['comparison_summary']?.toString() ?? '',
            style: GoogleFonts.manrope(color: AppColors.textPrimary, fontSize: 13),
          ),
          if (trends.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Metric Changes',
              style: GoogleFonts.poppins(
                color: kTeal,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            ...trends.map((t) {
              final dir = t['direction']?.toString() ?? 'changed';
              final delta = t['delta'];
              final deltaTxt = delta != null
                  ? ' (${delta > 0 ? "+$delta" : delta})'
                  : '';
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${t['metric']} ${t['unit'] ?? ''}'.trim(),
                        style: GoogleFonts.manrope(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      '${t['previous_value']} → ${t['latest_value']}$deltaTxt [$dir]',
                      style: GoogleFonts.poppins(
                        color: dir == 'stable' ? kTeal : kAmber,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          if (obs.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...obs.map(
              (o) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• $o',
                  style: GoogleFonts.manrope(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReportCard(Map<String, dynamic> r) {
    final id = r['_id']?.toString() ?? '';
    final selected = _selectedReportIds.contains(id);
    final dateStr = (r['report_date'] ?? r['createdAt'] ?? '')
        .toString()
        .split('T')
        .first;
    final metrics = List<Map<String, dynamic>>.from(
      r['structured_metrics'] ?? [],
    );

    return Card(
      color: kSurface,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? kTeal : AppColors.borderSubtle,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Checkbox(
                  value: selected,
                  activeColor: kTeal,
                  side: const BorderSide(color: AppColors.borderStrong),
                  onChanged: (v) {
                    setState(() {
                      if (v == true) {
                        _selectedReportIds.add(id);
                      } else {
                        _selectedReportIds.remove(id);
                      }
                    });
                  },
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r['title']?.toString() ?? 'Report',
                        style: GoogleFonts.poppins(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${(r['category'] ?? 'lab').toString().toUpperCase()} • $dateStr',
                        style: GoogleFonts.manrope(
                          color: kTeal,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline,
                      color: AppColors.textMuted),
                  onPressed: () => _deleteReport(id),
                ),
              ],
            ),
            if ((r['patient_summary'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: Text(
                  r['patient_summary'].toString(),
                  style: GoogleFonts.manrope(
                      color: AppColors.textSecondary, fontSize: 12.5),
                ),
              ),
            if (metrics.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: metrics.take(6).map((m) {
                  final st = (m['status'] ?? 'unknown').toString();
                  final c = st == 'normal'
                      ? kTeal
                      : (st == 'high' || st == 'abnormal')
                          ? kRed
                          : kAmber;
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${m['name']}: ${m['value']} ${m['unit'] ?? ''}'.trim(),
                      style: GoogleFonts.manrope(
                        color: c,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
              ),
            if (!widget.isStaffView)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.translate, size: 16, color: kTeal),
                  label: const Text(
                    'Explain in TE / HI / EN',
                    style: TextStyle(color: kTeal, fontSize: 12),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AiHealthcareAssistantScreen(
                          initialTab: 2,
                          initialReportId: id,
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMedicalProfileTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Medical History Profile',
          style: GoogleFonts.poppins(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _bloodCtrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Blood Group (e.g. O+, A+)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _allergiesCtrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Allergies (comma separated)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _conditionsCtrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Chronic Conditions (comma separated)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _surgeriesCtrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Past Surgeries (comma separated)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _familyCtrl,
          maxLines: 2,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Family History Notes'),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Current Medications',
              style: GoogleFonts.poppins(
                color: kTeal,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.add, color: kTeal),
              label: const Text('Add', style: TextStyle(color: kTeal)),
              onPressed: _addMedicationDialog,
            ),
          ],
        ),
        ..._medications.asMap().entries.map((entry) {
          final m = entry.value;
          return Card(
            color: kSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.borderSubtle),
            ),
            child: ListTile(
              title: Text(
                m['name']?.toString() ?? '',
                style: const TextStyle(
                    color: AppColors.textPrimary, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${m['dosage'] ?? ''} • ${m['frequency'] ?? ''}',
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.close, color: kRed),
                onPressed: () =>
                    setState(() => _medications.removeAt(entry.key)),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        Text(
          'Emergency Contact',
          style: GoogleFonts.poppins(
            color: kTeal,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _ecNameCtrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Contact Name'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _ecRelCtrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Relation (e.g. Spouse, Parent)'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _ecPhoneCtrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Phone Number'),
        ),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimary,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: const Icon(Icons.save, color: Colors.white),
          label: const Text(
            'Save Medical Profile',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
          onPressed: _saveMedicalProfile,
        ),
      ],
    );
  }

  Future<void> _addMedicationDialog() async {
    final nameCtrl = TextEditingController();
    final doseCtrl = TextEditingController();
    final freqCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Add Medication',
            style: TextStyle(color: AppColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: _inputDeco('Medication Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: doseCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: _inputDeco('Dosage (e.g. 500mg)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: freqCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: _inputDeco('Frequency (e.g. Once daily)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      setState(() {
        _medications.add({
          'name': nameCtrl.text.trim(),
          'dosage': doseCtrl.text.trim(),
          'frequency': freqCtrl.text.trim(),
        });
      });
    }
  }

  InputDecoration _inputDeco(String label) => InputDecoration(
        labelText: label,
        labelStyle:
            const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        filled: true,
        fillColor: AppColors.bgInput,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
      );

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }
}
