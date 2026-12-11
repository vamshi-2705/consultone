import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/health_intelligence/intelligence_api_service.dart';
import 'package:frontend/features/post_discharge/discharge_api_service.dart';

class PostDischargeScreen extends StatefulWidget {
  final bool isStaffView;
  final bool embedded;

  const PostDischargeScreen({
    super.key,
    this.isStaffView = false,
    this.embedded = false,
  });

  @override
  State<PostDischargeScreen> createState() => _PostDischargeScreenState();
}

class _PostDischargeScreenState extends State<PostDischargeScreen>
    with SingleTickerProviderStateMixin {
  static const Color kPrimary = AppColors.brandPrimary;
  static const Color kBg = AppColors.bgPrimary;
  static const Color kSurface = AppColors.bgSurface;
  static const Color kSurfaceLight = AppColors.bgSurfaceElevated;
  static const Color kTeal = AppColors.brandPrimary;
  static const Color kAmber = AppColors.statusWarning;
  static const Color kRed = AppColors.statusDanger;

  final DischargeApiService _api = DischargeApiService();
  final IntelligenceApiService _intelApi = IntelligenceApiService();
  late TabController _staffTabCtrl;

  bool _loading = true;
  bool _busy = false;
  String? _error;

  // Patient state
  List<Map<String, dynamic>> _plans = [];
  Map<String, dynamic>? _activePlan;
  List<Map<String, dynamic>> _checkins = [];

  // Check-in form state
  String _feeling = 'improving';
  int _painScore = 2;
  final TextEditingController _tempCtrl = TextEditingController();
  final TextEditingController _changesCtrl = TextEditingController();
  String _adherence = 'all_taken';
  bool _requestEscalation = false;

  // Staff state
  List<Map<String, dynamic>> _escalations = [];
  List<Map<String, dynamic>> _activeCaseload = [];
  List<Map<String, dynamic>> _patients = [];

  @override
  void initState() {
    super.initState();
    _staffTabCtrl = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _staffTabCtrl.dispose();
    _tempCtrl.dispose();
    _changesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.isStaffView) {
        final results = await Future.wait([
          _api.getStaffEscalations(),
          _intelApi.searchPatients(),
        ]);
        if (!mounted) return;
        final staffRes = results[0] as Map<String, dynamic>;
        setState(() {
          _escalations = List<Map<String, dynamic>>.from(
            staffRes['escalations'] ?? [],
          );
          _activeCaseload = List<Map<String, dynamic>>.from(
            staffRes['activePlans'] ?? [],
          );
          _patients = results[1] as List<Map<String, dynamic>>;
        });
      } else {
        final plans = await _api.listPlans();
        if (!mounted) return;
        _plans = plans;
        if (plans.isNotEmpty) {
          final targetId =
              _activePlan?['_id']?.toString() ?? plans.first['_id'].toString();
          final detail = await _api.getPlanDetail(targetId);
          if (!mounted) return;
          setState(() {
            _activePlan = detail['plan'] as Map<String, dynamic>?;
            _checkins = List<Map<String, dynamic>>.from(
              detail['checkins'] ?? [],
            );
          });
        } else {
          setState(() {
            _activePlan = null;
            _checkins = [];
          });
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitCheckin() async {
    final plan = _activePlan;
    if (plan == null || _busy) return;

    setState(() => _busy = true);
    try {
      final parsedTemp = double.tryParse(_tempCtrl.text.trim());
      final res = await _api.submitCheckin(
        plan['_id'].toString(),
        overallFeeling: _feeling,
        painScore: _painScore,
        temperatureF: parsedTemp,
        reportedChanges: _changesCtrl.text.trim(),
        medicationAdherence: _adherence,
        requestEscalation: _requestEscalation,
      );
      if (!mounted) return;
      _tempCtrl.clear();
      _changesCtrl.clear();
      setState(() => _requestEscalation = false);
      final escalated = res['checkin']?['escalation_triggered'] == true;
      _showSnack(
        escalated
            ? 'Check-in saved — healthcare staff alerted for review'
            : 'Check-in recorded cleanly',
        escalated ? kRed : kTeal,
      );
      await _loadData();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logDose(String medName) async {
    final plan = _activePlan;
    if (plan == null || _busy) return;
    setState(() => _busy = true);
    try {
      await _api.logMedicationDose(plan['_id'].toString(), medicationName: medName);
      if (!mounted) return;
      _showSnack('Logged dose: $medName', kTeal);
      await _loadData();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createPlanDialog() async {
    String? pickedPatientId =
        widget.isStaffView && _patients.isNotEmpty
            ? _patients.first['_id']?.toString()
            : null;
    final diagCtrl = TextEditingController();
    final medNameCtrl = TextEditingController();
    final medDoseCtrl = TextEditingController();
    int freqHours = 24;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: kSurface,
          title: Text(
            'Create Post-Discharge Plan',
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
                if (widget.isStaffView && _patients.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    initialValue: pickedPatientId,
                    dropdownColor: kSurface,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: _inputDeco('Patient'),
                    items: _patients
                        .map(
                          (p) => DropdownMenuItem<String>(
                            value: p['_id']?.toString(),
                            child: Text(
                              '${p['name']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setDlg(() => pickedPatientId = v),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: diagCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Diagnosis / Recovery Plan'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: medNameCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Primary Medication (optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: medDoseCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Dosage (e.g. 500mg Twice Daily)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: freqHours,
                  dropdownColor: kSurface,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco('Check-in Cadence'),
                  items: const [
                    DropdownMenuItem(value: 12, child: Text('Every 12 hours')),
                    DropdownMenuItem(value: 24, child: Text('Every 24 hours')),
                    DropdownMenuItem(value: 48, child: Text('Every 48 hours')),
                  ],
                  onChanged: (v) => setDlg(() => freqHours = v ?? 24),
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
              style: ElevatedButton.styleFrom(backgroundColor: kPrimary),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create Plan',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (ok != true || diagCtrl.text.trim().isEmpty) return;

    setState(() => _busy = true);
    try {
      final meds = medNameCtrl.text.trim().isNotEmpty
          ? [
              {
                'name': medNameCtrl.text.trim(),
                'dosage': medDoseCtrl.text.trim(),
                'schedule_times': ['Morning', 'Night'],
              }
            ]
          : <Map<String, dynamic>>[];

      await _api.createPlan(
        patientId: widget.isStaffView ? pickedPatientId : null,
        diagnosisSummary: diagCtrl.text.trim(),
        medications: meds,
        checkInFrequencyHours: freqHours,
      );
      if (!mounted) return;
      _showSnack('Post-discharge care plan activated!', kTeal);
      await _loadData();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _staffEscalationAction(String checkinId, String action) async {
    if (action == 'escalate_to_doctor') {
      final ok = await showConsultConfirmDialog(
        context,
        title: 'Escalate to Doctor Consultation',
        message:
            'This will create an urgent Doctor Consultation and alert the patient and authorized family caregivers.',
        confirmLabel: 'Escalate',
        destructive: true,
      );
      if (!ok) return;
    }
    setState(() => _busy = true);
    try {
      await _api.handleEscalation(checkinId, action: action);
      if (!mounted) return;
      _showSnack('Updated escalation: $action', kTeal);
      await _loadData();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabBar = TabBar(
      controller: _staffTabCtrl,
      indicatorColor: kTeal,
      labelColor: AppColors.brandPrimary,
      unselectedLabelColor: AppColors.textMuted,
      tabs: [
        Tab(text: 'Escalations (${_escalations.length})'),
        Tab(text: 'Caseload (${_activeCaseload.length})'),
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
                        onRetry: _loadData,
                      ),
                    ),
                  )
                : widget.isStaffView
                    ? TabBarView(
                        controller: _staffTabCtrl,
                        children: [
                          _buildStaffEscalationsTab(),
                          _buildStaffCaseloadTab(),
                        ],
                      )
                    : _buildPatientBody(),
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
                  breadcrumbs: [
                    'ConsultOne AI',
                    'Monitoring',
                    widget.isStaffView
                        ? 'Post-Discharge Monitor'
                        : 'Post-Discharge Recovery',
                  ],
                  title: widget.isStaffView
                      ? 'Post-Discharge Monitoring'
                      : 'Post-Discharge Recovery',
                  subtitle: widget.isStaffView
                      ? 'Review patient-reported symptom changes and escalate high-risk cases'
                      : 'Medication dose adherence, daily check-ins & staff escalation',
                  primaryAction: ElevatedButton.icon(
                    onPressed: _createPlanDialog,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('New Recovery Plan'),
                  ),
                  secondaryActions: [
                    IconButton(
                      tooltip: 'Refresh',
                      icon: const Icon(LucideIcons.refreshCw, size: 18),
                      onPressed: _loadData,
                    ),
                  ],
                ),
              ),
            ),
            if (widget.isStaffView)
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
        backgroundColor: AppColors.bgSecondary,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.isStaffView
                  ? 'Post-Discharge Monitor'
                  : 'Post-Discharge Recovery',
              style: GoogleFonts.poppins(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              widget.isStaffView
                  ? 'Follow-up escalations & active home care caseload'
                  : 'Medication tracking, check-ins & staff escalation',
              style: GoogleFonts.manrope(color: kTeal, fontSize: 11.5),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'New Care Plan',
            icon: const Icon(LucideIcons.plus, color: kTeal),
            onPressed: _createPlanDialog,
          ),
          IconButton(
            icon: const Icon(LucideIcons.refreshCw,
                color: AppColors.textSecondary),
            onPressed: _loadData,
          ),
        ],
        bottom: widget.isStaffView ? tabBar : null,
      ),
      body: mainStack,
    );
  }

  Widget _buildPatientBody() {
    if (_activePlan == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.assignment_turned_in, color: kTeal, size: 54),
              const SizedBox(height: 14),
              Text(
                'No active Post-Discharge Care Plan yet.',
                style: GoogleFonts.poppins(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'When your clinician discharges you — or if you start a home recovery plan — your medication reminders and daily check-ins appear here.',
                style: GoogleFonts.manrope(
                    color: AppColors.textSecondary, fontSize: 13),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: kPrimary),
                icon: const Icon(Icons.add, color: Colors.white),
                label: const Text('Start Recovery Plan',
                    style: TextStyle(color: Colors.white)),
                onPressed: _createPlanDialog,
              ),
            ],
          ),
        ),
      );
    }

    final plan = _activePlan!;
    final meds = List<Map<String, dynamic>>.from(plan['medications'] ?? []);
    final warnings = List<String>.from(plan['warning_signs'] ?? []);
    final status = (plan['status'] ?? 'active').toString();

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_plans.length > 1) ...[
            DropdownButtonFormField<String>(
              initialValue: plan['_id']?.toString(),
              dropdownColor: kSurface,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: _inputDeco('Selected Recovery Plan'),
              items: _plans
                  .map(
                    (p) => DropdownMenuItem<String>(
                      value: p['_id']?.toString(),
                      child: Text(p['diagnosis_summary']?.toString() ?? 'Plan'),
                    ),
                  )
                  .toList(),
              onChanged: (v) async {
                if (v == null) return;
                setState(() => _activePlan =
                    _plans.firstWhere((p) => p['_id'] == v));
                await _loadData();
              },
            ),
            const SizedBox(height: 12),
          ],
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: status == 'active'
                    ? kTeal.withValues(alpha: 0.35)
                    : kRed.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        plan['diagnosis_summary']?.toString() ?? 'Recovery Plan',
                        style: GoogleFonts.poppins(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (status == 'active' ? kTeal : kRed)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        status.toUpperCase(),
                        style: GoogleFonts.poppins(
                          color: status == 'active' ? kTeal : kRed,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Check-in every ${plan['check_in_frequency_hours'] ?? 24}h'
                  ' • Follow-up: ${(plan['follow_up_date'] ?? '').toString().split('T').first}',
                  style: GoogleFonts.manrope(
                      color: AppColors.textSecondary, fontSize: 12.5),
                ),
                if (warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Watch for: ${warnings.join(" • ")}',
                    style: GoogleFonts.manrope(color: kAmber, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          if (meds.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Medication Reminders',
              style: GoogleFonts.poppins(
                color: kTeal,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ...meds.map((m) => Card(
                  color: kSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: AppColors.borderSubtle),
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.medication, color: kAmber),
                    title: Text(
                      '${m['name']} ${m['dosage'] ?? ''}'.trim(),
                      style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Schedule: ${(m['schedule_times'] as List?)?.join(', ') ?? 'Daily'}',
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12),
                    ),
                    trailing: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kTeal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => _logDose(m['name'].toString()),
                      child: const Text('Taken',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                )),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Submit Recovery Check-In',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final f in const [
                      ('improving', 'Improving'),
                      ('same', 'Same'),
                      ('worse', 'Worse'),
                    ])
                      ChoiceChip(
                        label: Text(f.$2),
                        selected: _feeling == f.$1,
                        selectedColor:
                            f.$1 == 'worse' ? kRed : AppColors.navBackground,
                        backgroundColor: kSurfaceLight,
                        labelStyle: TextStyle(
                          color: _feeling == f.$1
                              ? Colors.white
                              : AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) => setState(() => _feeling = f.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Pain Score: $_painScore / 10',
                  style: GoogleFonts.manrope(color: AppColors.textSecondary),
                ),
                Slider(
                  value: _painScore.toDouble(),
                  min: 0,
                  max: 10,
                  divisions: 10,
                  activeColor: _painScore >= 7 ? kRed : kTeal,
                  onChanged: (v) => setState(() => _painScore = v.round()),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _tempCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: AppColors.textPrimary),
                        decoration: _inputDeco('Temp °F (optional)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _adherence,
                        dropdownColor: kSurface,
                        style: const TextStyle(color: AppColors.textPrimary),
                        decoration: _inputDeco('Medications'),
                        items: const [
                          DropdownMenuItem(
                              value: 'all_taken', child: Text('All Taken')),
                          DropdownMenuItem(
                              value: 'missed_some', child: Text('Missed Some')),
                          DropdownMenuItem(
                              value: 'none_taken', child: Text('None Taken')),
                        ],
                        onChanged: (v) =>
                            setState(() => _adherence = v ?? 'all_taken'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _changesCtrl,
                  maxLines: 2,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _inputDeco(
                      'Report any new or changing symptoms (fever, swelling, pain...)'),
                ),
                SwitchListTile(
                  value: _requestEscalation,
                  activeThumbColor: kRed,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Request urgent nurse/doctor escalation',
                    style: GoogleFonts.manrope(color: kRed, fontSize: 13),
                  ),
                  onChanged: (v) => setState(() => _requestEscalation = v),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.check_circle, color: Colors.white),
                    label: const Text(
                      'Submit Check-In',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: _submitCheckin,
                  ),
                ),
              ],
            ),
          ),
          if (_checkins.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Check-In History',
              style: GoogleFonts.poppins(
                color: kTeal,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ..._checkins.map(_buildCheckinCard),
          ],
        ],
      ),
    );
  }

  Widget _buildCheckinCard(Map<String, dynamic> c) {
    final risk = (c['ai_risk_level'] ?? 'low').toString();
    final escStatus = (c['escalation_status'] ?? 'none').toString();
    final riskColor = (risk == 'high' || risk == 'critical')
        ? kRed
        : risk == 'moderate'
            ? kAmber
            : kTeal;
    return Card(
      color: kSurface,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: riskColor.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Feeling: ${(c['overall_feeling'] ?? 'same').toString().toUpperCase()} • Pain ${c['pain_score'] ?? 0}/10',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'RISK: ${risk.toUpperCase()}',
                  style: GoogleFonts.poppins(
                    color: riskColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if ((c['reported_changes'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Reported: ${c['reported_changes']}',
                  style: GoogleFonts.manrope(
                      color: AppColors.textPrimary, fontSize: 12.5),
                ),
              ),
            if ((c['ai_guidance'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  c['ai_guidance'].toString(),
                  style: GoogleFonts.manrope(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
            if (escStatus != 'none')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Escalation status: ${escStatus.replaceAll('_', ' ').toUpperCase()}',
                  style: GoogleFonts.poppins(
                    color: kAmber,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStaffEscalationsTab() {
    if (_escalations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No post-discharge escalations flagged right now.',
            style: GoogleFonts.manrope(color: AppColors.textMuted),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _escalations.length,
        itemBuilder: (_, i) {
          final e = _escalations[i];
          final pat = e['patient_id'] as Map<String, dynamic>? ?? {};
          final plan = e['plan_id'] as Map<String, dynamic>? ?? {};
          final escStatus = (e['escalation_status'] ?? '').toString();
          return Card(
            color: kSurface,
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: kRed.withValues(alpha: 0.45)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${pat['name'] ?? 'Patient'} — ${plan['diagnosis_summary'] ?? 'Recovery'}',
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Feeling: ${e['overall_feeling']} • Pain: ${e['pain_score']}/10'
                    '${e['temperature_f'] != null ? " • Temp: ${e['temperature_f']}°F" : ""}',
                    style: GoogleFonts.manrope(color: kAmber, fontSize: 12.5),
                  ),
                  if ((e['reported_changes'] ?? '').toString().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Changes: ${e['reported_changes']}',
                        style: GoogleFonts.manrope(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Status: ${escStatus.replaceAll('_', ' ').toUpperCase()}',
                    style: GoogleFonts.poppins(
                      color: kTeal,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () => _staffEscalationAction(
                          e['_id'].toString(),
                          'acknowledge',
                        ),
                        child: const Text('Acknowledge'),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: kRed),
                        onPressed: () => _staffEscalationAction(
                          e['_id'].toString(),
                          'escalate_to_doctor',
                        ),
                        child: const Text('Escalate to Doctor',
                            style: TextStyle(color: Colors.white)),
                      ),
                      TextButton(
                        onPressed: () => _staffEscalationAction(
                          e['_id'].toString(),
                          'resolve',
                        ),
                        child: const Text('Resolve',
                            style: TextStyle(color: kTeal)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStaffCaseloadTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimary,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          icon: const Icon(Icons.add, color: Colors.white),
          label: const Text(
            'Enroll Patient in Post-Discharge Monitoring',
            style: TextStyle(color: Colors.white),
          ),
          onPressed: _createPlanDialog,
        ),
        const SizedBox(height: 12),
        if (_activeCaseload.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'No active post-discharge plans.',
                style: GoogleFonts.manrope(color: AppColors.textMuted),
              ),
            ),
          )
        else
          ..._activeCaseload.map((p) {
            final pat = p['patient_id'] as Map<String, dynamic>? ?? {};
            return Card(
              color: kSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.borderSubtle),
              ),
              child: ListTile(
                leading: const Icon(Icons.assignment_turned_in, color: kTeal),
                title: Text(
                  '${pat['name'] ?? 'Patient'} — ${p['diagnosis_summary'] ?? ''}',
                  style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Status: ${(p['status'] ?? 'active').toString().toUpperCase()} • Cadence: ${p['check_in_frequency_hours']}h',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
                trailing: TextButton(
                  onPressed: () async {
                    await _api.completePlan(p['_id'].toString());
                    await _loadData();
                  },
                  child: const Text('Complete', style: TextStyle(color: kTeal)),
                ),
              ),
            );
          }),
      ],
    );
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
