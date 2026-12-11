import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/er_monitoring/er_api_service.dart';
import 'package:frontend/features/er_monitoring/er_chat_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ErCheckinScreen extends StatefulWidget {
  final String? defaultPatientName;
  final bool embedded;
  const ErCheckinScreen({
    super.key,
    this.defaultPatientName,
    this.embedded = false,
  });

  @override
  State<ErCheckinScreen> createState() => _ErCheckinScreenState();
}

class _ErCheckinScreenState extends State<ErCheckinScreen> {
  static const Color _bg = AppColors.bgPrimary;

  final ErApiService _api = ErApiService();
  final _nameCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  String _language = 'te';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.defaultPatientName != null &&
        widget.defaultPatientName!.isNotEmpty) {
      _nameCtrl.text = widget.defaultPatientName!;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _startNewCheckin() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final res = await _api.createSession(
        language: _language,
        patientName: _nameCtrl.text.trim(),
      );
      final session = res['session'] as Map<String, dynamic>?;
      if (session == null) throw Exception('Invalid server response');
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ErChatScreen(
            sessionId: session['_id'].toString(),
            checkInCode: (session['checkInCode'] ?? 'ER').toString(),
            initialLanguage: _language,
            initialGreeting: res['greeting']?.toString(),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resumeByCode() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      final res = await _api.getSessionByCode(code);
      final session = res['session'] as Map<String, dynamic>?;
      if (session == null) throw Exception('Session not found');
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ErChatScreen(
            sessionId: session['_id'].toString(),
            checkInCode: (session['checkInCode'] ?? code).toString(),
            initialLanguage: (session['language'] ?? 'te').toString(),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showQrDialog() async {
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
          title: Text(
            res['hospitalName']?.toString() ?? 'ER QR Check-In',
            style: GoogleFonts.poppins(
                color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (bytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(bytes, width: 220, height: 220),
                ),
              const SizedBox(height: 12),
              Text(
                'Scan with any mobile browser for zero-app ER triage:',
                style: GoogleFonts.manrope(
                    color: AppColors.textSecondary, fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('QR error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = SingleChildScrollView(
      child: ConsultMaxWidthContainer(
        maxWidth: 880,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConsultPageHeader(
              breadcrumbs: const ['ConsultOne AI', 'Patient Care', 'QR & ER Check-In'],
              title: 'ER Check-In & AI Greeter',
              subtitle:
                  'Register for emergency waiting room monitoring in Telugu, Hindi, or English.',
              primaryAction: OutlinedButton.icon(
                onPressed: _showQrDialog,
                icon: const Icon(LucideIcons.qrCode, size: 16),
                label: const Text('Hospital QR Portal'),
              ),
            ),
            const SizedBox(height: 18),
            ConsultCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Start Emergency Waiting Room Check-In',
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'AI asks 5 quick questions in your language, prioritizes the nurse queue, and checks in periodically.',
                    style: GoogleFonts.manrope(
                        color: AppColors.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Select Language',
                    style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _langChip('te', 'తెలుగు'),
                      const SizedBox(width: 8),
                      _langChip('hi', 'हिंदी'),
                      const SizedBox(width: 8),
                      _langChip('en', 'English'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _nameCtrl,
                    style: GoogleFonts.manrope(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Patient Name (optional)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _submitting ? null : _startNewCheckin,
                      icon: const Icon(LucideIcons.messageSquare, size: 17),
                      label: Text(
                        _submitting ? 'Starting...' : 'Start ER Triage Chat',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ConsultCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Resume Existing ER Session',
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          style: GoogleFonts.manrope(color: AppColors.textPrimary),
                          decoration: const InputDecoration(
                            hintText: 'e.g. ER-A1234',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: _submitting ? null : _resumeByCode,
                        child: const Text('Join'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (widget.embedded) return Container(color: _bg, child: body);

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text('ER Check-In & Triage'),
        actions: [
          IconButton(
            tooltip: 'Hospital QR Code',
            onPressed: _showQrDialog,
            icon: const Icon(LucideIcons.qrCode),
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _langChip(String code, String label) {
    final active = _language == code;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _language = code),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? AppColors.navBackground : AppColors.bgInput,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(
              color: active ? AppColors.navBackground : AppColors.borderSubtle,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.manrope(
              color: active ? Colors.white : AppColors.textSecondary,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
