import 'dart:async';
import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/er_monitoring/er_api_service.dart';
import 'package:google_fonts/google_fonts.dart';

class ErChatScreen extends StatefulWidget {
  final String sessionId;
  final String checkInCode;
  final String initialLanguage;
  final String? initialGreeting;

  const ErChatScreen({
    super.key,
    required this.sessionId,
    required this.checkInCode,
    this.initialLanguage = 'te',
    this.initialGreeting,
  });

  @override
  State<ErChatScreen> createState() => _ErChatScreenState();
}

class _ErChatScreenState extends State<ErChatScreen> {
  static const Color _bg = AppColors.bgPrimary;
  static const Color _primary = AppColors.navBackground;
  static const Color _surface = AppColors.bgSurface;

  final ErApiService _api = ErApiService();
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  List<Map<String, dynamic>> _messages = [];
  Map<String, dynamic>? _session;
  bool _loading = true;
  bool _sending = false;
  late String _language;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _language = widget.initialLanguage;
    if (widget.initialGreeting != null && widget.initialGreeting!.isNotEmpty) {
      _messages = [
        {
          'role': 'assistant',
          'content': widget.initialGreeting,
          'agent': 'greeter',
        }
      ];
    }
    _fetchSession();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted && !_sending) _fetchSession(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchSession({bool silent = false}) async {
    try {
      final res = await _api.getSession(widget.sessionId);
      if (!mounted) return;
      final session = res['session'] as Map<String, dynamic>?;
      final msgs = (res['messages'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        _session = session;
        if (msgs.isNotEmpty) _messages = msgs;
        if (session?['language'] != null) {
          _language = session!['language'].toString();
        }
        _loading = false;
      });
      if (!silent) _scrollToBottom();
    } catch (_) {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _sendMessage(String text, {bool isWatcher = false}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _sending) return;

    setState(() {
      _sending = true;
      _messages.add({
        'role': 'user',
        'content': trimmed,
        'agent': isWatcher ? 'watcher' : 'greeter',
      });
    });
    _msgCtrl.clear();
    _scrollToBottom();

    try {
      final res = await _api.sendMessage(
        sessionId: widget.sessionId,
        message: trimmed,
        isWatcherResponse: isWatcher,
      );
      if (!mounted) return;
      final reply = (res['reply'] ?? '').toString();
      final updatedSession = res['session'] as Map<String, dynamic>?;
      setState(() {
        if (reply.isNotEmpty) {
          _messages.add({
            'role': 'assistant',
            'content': reply,
            'agent': isWatcher ? 'watcher' : 'comforter',
          });
        }
        if (updatedSession != null) _session = updatedSession;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<Map<String, String>> _quickReplies() {
    if (_language == 'hi') {
      return [
        {'label': 'बेहतर है', 'val': 'बेहतर है'},
        {'label': 'वैसा ही है', 'val': 'वैसा ही है'},
        {'label': 'बिगड़ गया', 'val': 'बिगड़ गया', 'danger': '1'},
      ];
    }
    if (_language == 'en') {
      return [
        {'label': 'Better', 'val': 'Better'},
        {'label': 'Same', 'val': 'Same'},
        {'label': 'Getting worse', 'val': 'Getting worse', 'danger': '1'},
      ];
    }
    return [
      {'label': 'మెరుగుపడ్డారు', 'val': 'మెరుగుపడ్డారు'},
      {'label': 'అదే విధంగా', 'val': 'అదే విధంగా ఉన్నారు'},
      {'label': 'తీవ్రమయ్యారు', 'val': 'తీవ్రమయ్యారు', 'danger': '1'},
    ];
  }

  @override
  Widget build(BuildContext context) {
    final severity = (_session?['severity'] ?? 'pending').toString();
    final queuePos = _session?['queue_position'];
    final triageComplete = _session?['triage_complete'] == true;
    final status = (_session?['status'] ?? 'waiting').toString();

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ER Check-In • ${widget.checkInCode}',
              style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600),
            ),
            Text(
              queuePos != null
                  ? 'Queue #$queuePos • ${status.toUpperCase()}'
                  : status.toUpperCase(),
              style: GoogleFonts.manrope(
                  fontSize: 11, color: AppColors.navTextMuted),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
            ),
            child: Center(
              child: Text(
                severity.toUpperCase(),
                style: GoogleFonts.manrope(
                  fontSize: 11,
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (status != 'waiting')
                  Container(
                    width: double.infinity,
                    color: AppColors.accentTealSoft,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    child: Text(
                      'Session status: ${status.toUpperCase()}. Please follow clinician instructions.',
                      style: GoogleFonts.manrope(
                          color: AppColors.brandPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(14),
                    itemCount: _messages.length + (_sending ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _messages.length) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Text(
                              'Thinking...',
                              style: GoogleFonts.manrope(
                                  color: AppColors.textMuted, fontSize: 13),
                            ),
                          ),
                        );
                      }

                      final m = _messages[index];
                      final isUser = m['role'] == 'user';
                      final agent = (m['agent'] ?? '').toString();
                      final isCallback = agent == 'nurse_callback';

                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.78,
                          ),
                          decoration: BoxDecoration(
                            color: isCallback
                                ? AppColors.statusDangerSoft
                                : (isUser ? _primary : _surface),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isCallback
                                  ? AppColors.statusDanger
                                  : (isUser ? _primary : AppColors.borderSubtle),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!isUser && agent.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    agent.toUpperCase(),
                                    style: GoogleFonts.manrope(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.9,
                                      color: isCallback
                                          ? AppColors.statusDanger
                                          : AppColors.brandPrimary,
                                    ),
                                  ),
                                ),
                              Text(
                                (m['content'] ?? '').toString(),
                                style: GoogleFonts.manrope(
                                  color: isUser
                                      ? Colors.white
                                      : AppColors.textPrimary,
                                  fontSize: 14,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (triageComplete && status == 'waiting')
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: const BoxDecoration(
                      color: _surface,
                      border: Border(
                          top: BorderSide(color: AppColors.borderSubtle)),
                    ),
                    child: Row(
                      children: _quickReplies().map((q) {
                        final isDanger = q['danger'] == '1';
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: OutlinedButton(
                              onPressed: _sending
                                  ? null
                                  : () => _sendMessage(q['val']!,
                                      isWatcher: true),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: isDanger
                                    ? AppColors.statusDanger
                                    : AppColors.textPrimary,
                                side: BorderSide(
                                  color: isDanger
                                      ? AppColors.statusDanger
                                      : AppColors.borderStrong,
                                ),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                              ),
                              child: Text(
                                q['label']!,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.manrope(
                                    fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  decoration: const BoxDecoration(
                    color: _surface,
                    border:
                        Border(top: BorderSide(color: AppColors.borderSubtle)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _msgCtrl,
                          enabled: status == 'waiting',
                          style: GoogleFonts.manrope(
                              color: AppColors.textPrimary),
                          onSubmitted: (v) => _sendMessage(v),
                          decoration: InputDecoration(
                            hintText: _language == 'hi'
                                ? 'अपना संदेश लिखें...'
                                : (_language == 'te'
                                    ? 'మీ సందేశం టైప్ చేయండి...'
                                    : 'Type your message...'),
                            hintStyle:
                                GoogleFonts.manrope(color: AppColors.textMuted),
                            filled: true,
                            fillColor: AppColors.bgInput,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: const BorderSide(
                                  color: AppColors.borderSubtle),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: _primary),
                        onPressed: (_sending || status != 'waiting')
                            ? null
                            : () => _sendMessage(_msgCtrl.text),
                        icon: const Icon(Icons.send, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
