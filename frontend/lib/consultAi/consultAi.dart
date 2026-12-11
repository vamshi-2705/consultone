import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/config/app_config.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class ConsultAi extends StatefulWidget {
  final bool embedded;
  const ConsultAi({super.key, this.embedded = false});

  @override
  State<ConsultAi> createState() => _ConsultAiState();
}

class _Msg {
  final bool isBot;
  final String text;
  _Msg({required this.isBot, required this.text});
}

class _ConsultAiState extends State<ConsultAi> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final Dio _dio = Dio();
  bool _loading = false;

  final List<_Msg> _messages = [
    _Msg(
      isBot: true,
      text:
          'Hello! I am ConsultAI.\n\nAsk about symptoms, medication information, preventive wellness, or when to consult a specialist.',
    ),
  ];

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _loading) return;
    setState(() {
      _messages.add(_Msg(isBot: false, text: text));
      _loading = true;
    });
    _input.clear();
    _scrollToBottom();

    try {
      final token = await TokenStorage.getToken();
      final res = await _dio.post(
        '${AppConfig.baseUrl}/home/gemini',
        data: {'prompt': text},
        options: Options(
          contentType: Headers.jsonContentType,
          headers: {
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        ),
      );
      final reply = (res.data['reply'] as String?) ?? 'No response received.';
      setState(() => _messages.add(_Msg(isBot: true, text: reply)));
    } catch (_) {
      setState(() => _messages.add(
            _Msg(isBot: true, text: 'Unable to reach ConsultAI right now. Please retry.'),
          ));
    } finally {
      setState(() => _loading = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        if (widget.embedded)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: ConsultMaxWidthContainer(
              padding: EdgeInsets.zero,
              child: ConsultPageHeader(
                breadcrumbs: ['ConsultOne AI', 'Patient Care', 'ConsultAI'],
                title: 'ConsultAI Chat',
                subtitle: 'Fast health guidance powered by ConsultOne AI',
              ),
            ),
          ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                itemCount: _messages.length + (_loading ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i == _messages.length) return _typingBubble();
                  return _bubble(_messages[i]);
                },
              ),
            ),
          ),
        ),
        _inputBar(),
      ],
    );

    if (widget.embedded) {
      return Container(color: AppColors.bgPrimary, child: content);
    }

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppColors.brandPrimary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                LucideIcons.bot,
                size: 18,
                color: AppColors.accentTeal,
              ),
            ),
            const SizedBox(width: 10),
            const Text('ConsultAI'),
          ],
        ),
      ),
      body: content,
    );
  }

  Widget _bubble(_Msg m) {
    return Align(
      alignment: m.isBot ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.72,
        ),
        decoration: BoxDecoration(
          color: m.isBot ? AppColors.bgSurface : AppColors.brandPrimary,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: m.isBot ? AppColors.borderSubtle : Colors.transparent,
          ),
        ),
        child: Text(
          m.text,
          style: GoogleFonts.manrope(
            fontSize: 13.5,
            color: AppColors.textPrimary,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  Widget _typingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.bgSurface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Text(
          'ConsultAI is thinking...',
          style: GoogleFonts.manrope(
            fontSize: 13,
            color: AppColors.textMuted,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }

  Widget _inputBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: const BoxDecoration(
          color: AppColors.bgSecondary,
          border: Border(top: BorderSide(color: AppColors.borderSubtle)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    onSubmitted: (_) => _send(),
                    textInputAction: TextInputAction.send,
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Ask a health-related question...',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  onPressed: _send,
                  child: const Icon(LucideIcons.send, size: 18),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
