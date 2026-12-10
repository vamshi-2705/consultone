import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:frontend/features/er_monitoring/er_api_service.dart';
import 'package:frontend/features/er_monitoring/er_chat_screen.dart';
import 'package:google_fonts/google_fonts.dart';

class ErCheckinScreen extends StatefulWidget {
  final String? defaultPatientName;
  const ErCheckinScreen({super.key, this.defaultPatientName});

  @override
  State<ErCheckinScreen> createState() => _ErCheckinScreenState();
}

class _ErCheckinScreenState extends State<ErCheckinScreen> {
  static const Color _bg = Color(0xFF0F0024);
  static const Color _primary = Color(0xFF1D1F8C);
  static const Color _card = Color(0xFF1A0F32);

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
          backgroundColor: _card,
          title: Text(
            res['hospitalName']?.toString() ?? 'ER QR Check-In',
            style: GoogleFonts.poppins(color: Colors.white, fontSize: 16),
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
                style: GoogleFonts.manrope(color: Colors.white70, fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              SelectableText(
                portalUrl,
                style: GoogleFonts.manrope(
                    color: const Color(0xFF00D4AA), fontSize: 11),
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
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _primary,
        title: Text('ER Check-In & Triage',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        actions: [
          IconButton(
            tooltip: 'Hospital QR Code',
            onPressed: _showQrDialog,
            icon: const Icon(Icons.qr_code_2),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Start Emergency Waiting Room Check-In',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'AI asks 5 quick questions in your language, prioritizes the nurse queue, and checks in periodically.',
                  style:
                      GoogleFonts.manrope(color: Colors.white60, fontSize: 13),
                ),
                const SizedBox(height: 16),
                Text(
                  'Select Language',
                  style:
                      GoogleFonts.manrope(color: Colors.white70, fontSize: 13),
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
                  style: GoogleFonts.manrope(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Patient Name (optional)',
                    labelStyle: GoogleFonts.manrope(color: Colors.white60),
                    filled: true,
                    fillColor: const Color(0xFF0C0B16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _submitting ? null : _startNewCheckin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.chat_rounded, color: Colors.white),
                    label: Text(
                      _submitting ? 'Starting...' : 'Start ER Triage Chat',
                      style: GoogleFonts.poppins(
                          color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Resume Existing ER Session',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        style: GoogleFonts.manrope(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'e.g. ER-A1234',
                          hintStyle:
                              GoogleFonts.manrope(color: Colors.white38),
                          filled: true,
                          fillColor: const Color(0xFF0C0B16),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: _submitting ? null : _resumeByCode,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3D40CC),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 16),
                      ),
                      child: const Text('Join',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _langChip(String code, String label) {
    final active = _language == code;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _language = code),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? _primary : const Color(0xFF0C0B16),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? const Color(0xFF3D40CC) : Colors.white24,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.manrope(
              color: Colors.white,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
