import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/ai_assistant/assistant_api_service.dart';
import 'package:frontend/features/health_intelligence/intelligence_api_service.dart';

class AiHealthcareAssistantScreen extends StatefulWidget {
  final bool isDoctor;
  final String? initialReportId;
  final String initialLanguage;
  final int initialTab; // 0: Voice Chat, 1: Symptoms, 2: Explain Report
  final bool embedded;

  const AiHealthcareAssistantScreen({
    super.key,
    this.isDoctor = false,
    this.initialReportId,
    this.initialLanguage = 'en',
    this.initialTab = 0,
    this.embedded = false,
  });

  @override
  State<AiHealthcareAssistantScreen> createState() =>
      _AiHealthcareAssistantScreenState();
}

class _AiHealthcareAssistantScreenState
    extends State<AiHealthcareAssistantScreen>
    with SingleTickerProviderStateMixin {
  static const Color kPrimary = AppColors.brandPrimary;
  static const Color kBg = AppColors.bgPrimary;
  static const Color kSurface = AppColors.bgSurface;
  static const Color kSurfaceLight = AppColors.bgSurfaceElevated;
  static const Color kTeal = AppColors.statusSuccess;
  static const Color kAmber = AppColors.statusWarning;
  static const Color kRed = AppColors.statusDanger;

  final AssistantApiService _api = AssistantApiService();
  final IntelligenceApiService _intelApi = IntelligenceApiService();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  late String _language;
  bool _autoSpeak = true;
  bool _speechReady = false;
  bool _isListening = false;
  bool _sending = false;

  late TabController _tabCtrl;

  // Voice / General Chat state
  String? _chatSessionId;
  final List<Map<String, String>> _chatMessages = [];
  final TextEditingController _chatCtrl = TextEditingController();
  final ScrollController _chatScroll = ScrollController();

  // Symptom Intake state
  String? _symptomSessionId;
  final List<Map<String, String>> _symptomMessages = [];
  Map<String, dynamic>? _collectedSymptoms;
  final TextEditingController _symptomCtrl = TextEditingController();

  // Report Explanation state
  List<Map<String, dynamic>> _reports = [];
  String? _selectedReportId;
  final TextEditingController _rawReportCtrl = TextEditingController();
  final TextEditingController _reportQuestionCtrl = TextEditingController();
  Map<String, dynamic>? _reportExplanation;

  // Doctor Copilot state
  String? _docSessionId;
  List<Map<String, dynamic>> _patients = [];
  String? _selectedPatientId;
  final TextEditingController _docPromptCtrl = TextEditingController();
  final List<Map<String, dynamic>> _docReplies = [];

  @override
  void initState() {
    super.initState();
    _language =
        ['te', 'hi', 'en'].contains(widget.initialLanguage)
            ? widget.initialLanguage
            : 'en';
    _tabCtrl = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _selectedReportId = widget.initialReportId;
    _initVoice();

    if (widget.isDoctor) {
      _loadPatientsForDoctor();
    } else {
      _loadReportsForExplain();
      _chatMessages.add({
        'role': 'assistant',
        'content': _welcomeText(_language),
      });
    }
  }

  String _welcomeText(String lang) {
    if (lang == 'te') {
      return 'నమస్కారం! నేను మీ ConsultOne ఆరోగ్య సహాయకుడిని. మైక్ నొక్కి మాట్లాడండి లేదా మీ ఆరోగ్య ప్రశ్నను టైప్ చేయండి.';
    }
    if (lang == 'hi') {
      return 'नमस्ते! मैं आपका ConsultOne स्वास्थ्य सहायक हूँ। माइक दबाकर बोलें या अपना स्वास्थ्य प्रश्न लिखें।';
    }
    return 'Hello! I am your ConsultOne AI Assistant. Tap the mic to speak in Telugu, Hindi, or English, or type your health question below.';
  }

  Future<void> _initVoice() async {
    try {
      await _applyTtsLanguage(_language);
      await _tts.setSpeechRate(0.48);
    } catch (_) {}
    try {
      final avail = await _speech.initialize();
      if (mounted) setState(() => _speechReady = avail);
    } catch (_) {}
  }

  Future<void> _applyTtsLanguage(String lang) async {
    final locale = lang == 'te'
        ? 'te-IN'
        : lang == 'hi'
            ? 'hi-IN'
            : 'en-IN';
    try {
      await _tts.setLanguage(locale);
    } catch (_) {}
  }

  String _sttLocale(String lang) {
    if (lang == 'te') return 'te_IN';
    if (lang == 'hi') return 'hi_IN';
    return 'en_IN';
  }

  Future<void> _speak(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await _tts.stop();
      await _applyTtsLanguage(_language);
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> _toggleListen(TextEditingController targetCtrl, VoidCallback onFinal) async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    if (!_speechReady) {
      _showSnack('Microphone unavailable on this device. Please type below.', kAmber);
      return;
    }

    setState(() => _isListening = true);
    try {
      await _speech.listen(
        localeId: _sttLocale(_language),
        onResult: (result) {
          if (!mounted) return;
          setState(() => targetCtrl.text = result.recognizedWords);
          if (result.finalResult) {
            _speech.stop();
            setState(() => _isListening = false);
            if (result.recognizedWords.trim().isNotEmpty) {
              onFinal();
            }
          }
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isListening = false);
        _showSnack('Voice recognition unavailable. Please type your query.', kAmber);
      }
    }
  }

  Future<void> _loadReportsForExplain() async {
    try {
      final list = await _intelApi.listReports();
      if (!mounted) return;
      setState(() {
        _reports = list;
        if (_selectedReportId == null && list.isNotEmpty) {
          _selectedReportId = list.first['_id']?.toString();
        }
      });
    } catch (_) {}
  }

  Future<void> _loadPatientsForDoctor() async {
    try {
      final list = await _intelApi.searchPatients();
      if (!mounted) return;
      setState(() => _patients = list);
    } catch (_) {}
  }

  Future<void> _sendVoiceChat() async {
    final msg = _chatCtrl.text.trim();
    if (msg.isEmpty || _sending) return;
    _chatCtrl.clear();
    setState(() {
      _chatMessages.add({'role': 'user', 'content': msg});
      _sending = true;
    });
    _scrollChat();

    try {
      final res = await _api.sendChat(
        sessionId: _chatSessionId,
        mode: 'voice_chat',
        language: _language,
        message: msg,
      );
      if (!mounted) return;
      final reply = (res['reply'] ?? '').toString();
      setState(() {
        _chatSessionId = res['sessionId']?.toString();
        _chatMessages.add({'role': 'assistant', 'content': reply});
      });
      _scrollChat();
      if (_autoSpeak) _speak(reply);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendSymptomMessage() async {
    final msg = _symptomCtrl.text.trim();
    if (msg.isEmpty || _sending) return;
    _symptomCtrl.clear();
    setState(() {
      _symptomMessages.add({'role': 'user', 'content': msg});
      _sending = true;
    });

    try {
      final res = await _api.sendChat(
        sessionId: _symptomSessionId,
        mode: 'symptom_intake',
        language: _language,
        message: msg,
      );
      if (!mounted) return;
      final reply = (res['reply'] ?? '').toString();
      setState(() {
        _symptomSessionId = res['sessionId']?.toString();
        _symptomMessages.add({'role': 'assistant', 'content': reply});
        _collectedSymptoms =
            res['collected_symptoms'] as Map<String, dynamic>?;
      });
      if (_autoSpeak) _speak(reply);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _explainSelectedReport() async {
    if (_sending) return;
    final rawText = _rawReportCtrl.text.trim();
    if ((_selectedReportId == null || _selectedReportId!.isEmpty) &&
        rawText.isEmpty) {
      _showSnack('Select a saved report or paste report text below', kAmber);
      return;
    }

    setState(() => _sending = true);
    try {
      final res = await _api.explainReport(
        reportId: rawText.isNotEmpty ? null : _selectedReportId,
        rawReportText: rawText,
        question: _reportQuestionCtrl.text.trim(),
        language: _language,
      );
      if (!mounted) return;
      final exp = res['explanation'] as Map<String, dynamic>?;
      setState(() => _reportExplanation = exp);
      final spoken = (exp?['simple_explanation'] ?? '').toString();
      if (_autoSpeak && spoken.isNotEmpty) _speak(spoken);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendDoctorAssist([String? quickPrompt]) async {
    final prompt = (quickPrompt ?? _docPromptCtrl.text).trim();
    if (prompt.isEmpty || _sending) return;
    if (quickPrompt == null) _docPromptCtrl.clear();

    setState(() => _sending = true);
    try {
      final res = await _api.doctorAssist(
        patientId: _selectedPatientId,
        sessionId: _docSessionId,
        prompt: prompt,
        language: _language,
      );
      if (!mounted) return;
      setState(() {
        _docSessionId = res['sessionId']?.toString();
        _docReplies.insert(0, {
          'prompt': prompt,
          'assist': res['assist'] as Map<String, dynamic>? ?? {},
        });
      });
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), kRed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollChat() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScroll.hasClients) {
        _chatScroll.animateTo(
          _chatScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _speech.stop();
    _tts.stop();
    _tabCtrl.dispose();
    _chatCtrl.dispose();
    _chatScroll.dispose();
    _symptomCtrl.dispose();
    _rawReportCtrl.dispose();
    _reportQuestionCtrl.dispose();
    _docPromptCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabBar = TabBar(
      controller: _tabCtrl,
      indicatorColor: kPrimary,
      labelColor: kPrimary,
      unselectedLabelColor: AppColors.textSecondary,
      tabs: const [
        Tab(icon: Icon(LucideIcons.mic, size: 17), text: 'Voice Chat'),
        Tab(icon: Icon(LucideIcons.clipboardCheck, size: 17), text: 'Symptoms'),
        Tab(icon: Icon(LucideIcons.fileText, size: 17), text: 'Explain Report'),
      ],
    );

    final mainStack = Stack(
      children: [
        widget.isDoctor
            ? _buildDoctorCopilot()
            : TabBarView(
                controller: _tabCtrl,
                children: [
                  _buildVoiceChatTab(),
                  _buildSymptomTab(),
                  _buildExplainReportTab(),
                ],
              ),
        if (_sending)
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
                    'Patient Care',
                    widget.isDoctor
                        ? 'Clinical AI Copilot'
                        : 'Voice AI Assistant',
                  ],
                  title: widget.isDoctor
                      ? 'Doctor Clinical Copilot'
                      : 'Multilingual AI Healthcare Assistant',
                  subtitle: widget.isDoctor
                      ? 'Patient-history aware differential support, workup & red-flag checks'
                      : 'Voice & text assistant in Telugu, Hindi & English with simple report explanations',
                  secondaryActions: [
                    _buildLangSwitch(),
                    if (!widget.isDoctor)
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() => _autoSpeak = !_autoSpeak);
                          if (!_autoSpeak) _tts.stop();
                        },
                        icon: Icon(
                          _autoSpeak
                              ? LucideIcons.volume2
                              : LucideIcons.volumeX,
                          size: 16,
                          color: _autoSpeak ? kTeal : AppColors.textMuted,
                        ),
                        label: Text(_autoSpeak ? 'TTS On' : 'TTS Off'),
                      ),
                  ],
                ),
              ),
            ),
            if (!widget.isDoctor)
              Container(
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppColors.borderSubtle),
                  ),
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
              widget.isDoctor
                  ? 'Doctor Clinical Copilot'
                  : 'AI Healthcare Assistant',
              style: GoogleFonts.poppins(
                color: AppColors.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              widget.isDoctor
                  ? 'Patient-context decision support'
                  : 'Voice & Chat in Telugu • Hindi • English',
              style: GoogleFonts.manrope(
                color: kPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          _buildLangSwitch(),
          if (!widget.isDoctor)
            IconButton(
              tooltip: _autoSpeak ? 'Voice playback ON' : 'Voice playback OFF',
              icon: Icon(
                _autoSpeak ? LucideIcons.volume2 : LucideIcons.volumeX,
                color: _autoSpeak ? kPrimary : AppColors.textMuted,
              ),
              onPressed: () {
                setState(() => _autoSpeak = !_autoSpeak);
                if (!_autoSpeak) _tts.stop();
              },
            ),
        ],
        bottom: widget.isDoctor ? null : tabBar,
      ),
      body: mainStack,
    );
  }

  Widget _buildLangSwitch() {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderStrong),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _language,
          dropdownColor: kSurface,
          style: GoogleFonts.poppins(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          items: const [
            DropdownMenuItem(value: 'te', child: Text('TE తెలుగు')),
            DropdownMenuItem(value: 'hi', child: Text('HI हिन्दी')),
            DropdownMenuItem(value: 'en', child: Text('EN English')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _language = v);
            await _applyTtsLanguage(v);
          },
        ),
      ),
    );
  }

  Widget _buildVoiceChatTab() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _chatScroll,
            padding: const EdgeInsets.all(16),
            itemCount: _chatMessages.length,
            itemBuilder: (_, i) {
              final m = _chatMessages[i];
              final isBot = m['role'] == 'assistant';
              return Align(
                alignment:
                    isBot ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.8,
                  ),
                  decoration: BoxDecoration(
                    color: isBot ? kSurface : kPrimary,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isBot
                          ? AppColors.borderSubtle
                          : Colors.transparent,
                    ),
                    boxShadow: isBot
                        ? const [
                            BoxShadow(
                              color: Color(0x090F1E36),
                              blurRadius: 10,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m['content'] ?? '',
                        style: GoogleFonts.manrope(
                          color: isBot ? AppColors.textPrimary : Colors.white,
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                      if (isBot)
                        Align(
                          alignment: Alignment.centerRight,
                          child: InkWell(
                            onTap: () => _speak(m['content'] ?? ''),
                            child: const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Icon(
                                Icons.volume_up,
                                size: 16,
                                color: kPrimary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        _voiceInputBar(
          ctrl: _chatCtrl,
          hint: _language == 'te'
              ? 'మీ ఆరోగ్య సమస్యను చెప్పండి లేదా టైప్ చేయండి...'
              : _language == 'hi'
                  ? 'अपना स्वास्थ्य सवाल बोलें या लिखें...'
                  : 'Speak or type your health question...',
          onSend: _sendVoiceChat,
        ),
      ],
    );
  }

  Widget _buildSymptomTab() {
    final cs = _collectedSymptoms;
    return Column(
      children: [
        if (cs != null && (cs['chief_complaint'] ?? '').toString().isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: kSurfaceLight,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kTeal.withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Collected Symptom Summary',
                      style: GoogleFonts.poppins(
                        color: kTeal,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: kAmber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        (cs['urgency_level'] ?? 'routine')
                            .toString()
                            .toUpperCase(),
                        style: GoogleFonts.poppins(
                          color: kAmber,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Complaint: ${cs['chief_complaint']}'
                  '${(cs['duration'] ?? '').toString().isNotEmpty ? " • Duration: ${cs['duration']}" : ""}'
                  '${cs['severity'] != null ? " • Pain: ${cs['severity']}/10" : ""}',
                  style: GoogleFonts.manrope(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                  ),
                ),
                if ((cs['recommended_speciality'] ?? '').toString().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Suggested Doctor: ${cs['recommended_speciality']}',
                      style: GoogleFonts.manrope(
                        color: kPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if ((cs['structured_summary'] ?? '').toString().isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      icon: const Icon(Icons.copy, size: 15, color: kPrimary),
                      label: const Text(
                        'Copy for Consultation Form',
                        style: TextStyle(color: kPrimary, fontSize: 12),
                      ),
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(
                            text: cs['structured_summary'].toString(),
                          ),
                        );
                        _showSnack('Symptom summary copied!', kTeal);
                      },
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: _symptomMessages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Describe how you are feeling (or tap the mic). I will organize your symptoms, urgency level, and recommended doctor speciality.',
                      style: GoogleFonts.manrope(color: AppColors.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _symptomMessages.length,
                  itemBuilder: (_, i) {
                    final m = _symptomMessages[i];
                    final isBot = m['role'] == 'assistant';
                    return Align(
                      alignment:
                          isBot ? Alignment.centerLeft : Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isBot ? kSurface : kPrimary,
                          borderRadius: BorderRadius.circular(14),
                          border: isBot
                              ? Border.all(color: AppColors.borderSubtle)
                              : null,
                        ),
                        child: Text(
                          m['content'] ?? '',
                          style: GoogleFonts.manrope(
                            color: isBot ? AppColors.textPrimary : Colors.white,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        _voiceInputBar(
          ctrl: _symptomCtrl,
          hint: 'Describe symptoms, duration, severity...',
          onSend: _sendSymptomMessage,
        ),
      ],
    );
  }

  Widget _buildExplainReportTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_reports.isNotEmpty) ...[
          Text(
            'Select Saved Medical Report',
            style: GoogleFonts.poppins(
              color: kPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _reports.any((r) => r['_id'] == _selectedReportId)
                ? _selectedReportId
                : null,
            dropdownColor: kSurface,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: _inputDeco('Saved Report'),
            items: _reports
                .map(
                  (r) => DropdownMenuItem<String>(
                    value: r['_id']?.toString(),
                    child: Text(
                      r['title']?.toString() ?? 'Report',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => _selectedReportId = v),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _rawReportCtrl,
          maxLines: 3,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Or paste report text directly (optional)'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _reportQuestionCtrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: _inputDeco('Specific question (optional)'),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimary,
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
          icon: const Icon(Icons.translate, color: Colors.white),
          label: Text(
            'Explain Simply (${_language.toUpperCase()})',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
          onPressed: _explainSelectedReport,
        ),
        if (_reportExplanation != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kTeal.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Simple Explanation',
                      style: GoogleFonts.poppins(
                        color: kPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.volume_up, color: kPrimary),
                      onPressed: () => _speak(
                        (_reportExplanation?['simple_explanation'] ?? '')
                            .toString(),
                      ),
                    ),
                  ],
                ),
                Text(
                  (_reportExplanation?['simple_explanation'] ?? '').toString(),
                  style: GoogleFonts.manrope(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
                ...List<Map<String, dynamic>>.from(
                  _reportExplanation?['metric_explanations'] ?? [],
                ).map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: kSurfaceLight,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: '${m['name'] ?? ''}: ',
                              style: GoogleFonts.poppins(
                                color: kPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                            TextSpan(
                              text: (m['meaning'] ?? '').toString(),
                              style: GoogleFonts.manrope(
                                color: AppColors.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDoctorCopilot() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_patients.isNotEmpty) ...[
          DropdownButtonFormField<String?>(
            initialValue: _selectedPatientId,
            dropdownColor: kSurface,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: _inputDeco('Optional Patient Context'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('General Clinical Query (No patient selected)'),
              ),
              ..._patients.map(
                (p) => DropdownMenuItem<String?>(
                  value: p['_id']?.toString(),
                  child: Text('${p['name']} (${p['phoneNo'] ?? ''})'),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _selectedPatientId = v),
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final preset in const [
              'Review red flags and differential considerations',
              'Suggest focused lab workup based on recent reports',
              'Summarize follow-up points for patient counseling',
            ])
              ActionChip(
                backgroundColor: kSurface,
                side: const BorderSide(color: AppColors.borderSubtle),
                label: Text(
                  preset,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
                onPressed: () => _sendDoctorAssist(preset),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _docPromptCtrl,
                maxLines: 2,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: _inputDeco('Ask clinical copilot...'),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
              ),
              onPressed: () => _sendDoctorAssist(),
              child: const Icon(Icons.send, color: Colors.white),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ..._docReplies.map((item) {
          final a = item['assist'] as Map<String, dynamic>;
          final diffs =
              List<String>.from(a['differential_considerations'] ?? []);
          final workup = List<String>.from(a['suggested_workup'] ?? []);
          final flags = List<String>.from(a['red_flags_to_rule_out'] ?? []);
          return Card(
            color: kSurface,
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: AppColors.borderSubtle),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['prompt'].toString(),
                    style: GoogleFonts.poppins(
                      color: kPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    (a['response_text'] ?? '').toString(),
                    style: GoogleFonts.manrope(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                  if (diffs.isNotEmpty)
                    _bulletGroup('Differentials', diffs, kAmber),
                  if (workup.isNotEmpty)
                    _bulletGroup('Suggested Workup', workup, kTeal),
                  if (flags.isNotEmpty)
                    _bulletGroup('Red Flags to Rule Out', flags, kRed),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _bulletGroup(String title, List<String> items, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.poppins(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          ...items.map(
            (x) => Text(
              '• $x',
              style: GoogleFonts.manrope(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _voiceInputBar({
    required TextEditingController ctrl,
    required String hint,
    required VoidCallback onSend,
  }) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: const BoxDecoration(
          color: kSurface,
          border: Border(top: BorderSide(color: AppColors.borderSubtle)),
        ),
        child: Row(
          children: [
            IconButton(
              icon: Icon(
                _isListening ? Icons.stop_circle : Icons.mic,
                color: _isListening ? kRed : kPrimary,
                size: 28,
              ),
              onPressed: () => _toggleListen(ctrl, onSend),
            ),
            Expanded(
              child: TextField(
                controller: ctrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                  ),
                  border: InputBorder.none,
                ),
                onSubmitted: (_) => onSend(),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.send, color: kPrimary),
              onPressed: onSend,
            ),
          ],
        ),
      ),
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
