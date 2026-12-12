import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/config/app_config.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/utils/file_upload_helper.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class ReportAnalyzer extends StatefulWidget {
  final bool embedded;
  const ReportAnalyzer({super.key, this.embedded = false});

  @override
  State<ReportAnalyzer> createState() => _ReportAnalyzerState();
}

class _Msg {
  final bool isBot;
  final String text;
  _Msg({required this.isBot, required this.text});
}

class _ReportAnalyzerState extends State<ReportAnalyzer> {
  final ScrollController _scroll = ScrollController();
  final Dio _dio = Dio();
  bool _loading = false;

  final List<_Msg> _messages = [
    _Msg(
      isBot: true,
      text:
          'Upload a medical report (JPG, PNG, or PDF). ConsultOne AI will systematically extract and organize key clinical findings.',
    ),
  ];

  Future<void> _pickAndUpload() async {
    if (_loading) return;
    PickedUploadFile? picked;
    try {
      picked = await pickUploadFile(
        allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf', 'txt'],
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          _Msg(isBot: true, text: e.toString().replaceFirst('Exception: ', '')),
        );
      });
      return;
    }
    if (picked == null || !mounted) return;

    final fileBytes = picked.bytes;
    final fileName = picked.fileName;

    setState(() {
      _messages.add(_Msg(isBot: false, text: 'Uploaded: $fileName'));
      _messages.add(_Msg(isBot: true, text: 'Analyzing report...'));
      _loading = true;
    });
    _scrollToBottom();

    try {
      final token = await TokenStorage.getToken();
      final formData = FormData.fromMap({
        'report': MultipartFile.fromBytes(
          fileBytes,
          filename: fileName,
          contentType: DioMediaType.parse(picked.mimeType),
        ),
      });
      final res = await _dio.post(
        '${AppConfig.baseUrl}/home/analyze-Report',
        data: formData,
        options: Options(
          headers: {
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        ),
      );
      final resultText =
          (res.data['result'] as String?) ?? 'No response received.';
      setState(() {
        _messages.removeLast();
        _messages.add(_Msg(isBot: true, text: resultText));
      });
    } on DioException catch (e) {
      final errBody = e.response?.data;
      final errMsg = (errBody is Map && errBody['error'] != null)
          ? errBody['error'].toString()
          : 'Unable to analyze report right now. Please retry.';
      setState(() {
        _messages.removeLast();
        _messages.add(_Msg(isBot: true, text: errMsg));
      });
    } catch (_) {
      setState(() {
        _messages.removeLast();
        _messages.add(
          _Msg(isBot: true, text: 'Unable to analyze report right now. Please retry.'),
        );
      });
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
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: ConsultMaxWidthContainer(
            padding: EdgeInsets.zero,
            child: ConsultPageHeader(
              breadcrumbs: const [
                'ConsultOne AI',
                'Patient Care',
                'AI Report Analyzer',
              ],
              title: 'Medical Report Analyzer',
              subtitle:
                  'Supported formats: JPG, PNG, PDF • Extracts structured clinical data',
              primaryAction: ElevatedButton.icon(
                onPressed: _loading ? null : _pickAndUpload,
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(LucideIcons.upload, size: 16),
                label: Text(_loading ? 'Analyzing...' : 'Select Report'),
              ),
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                itemCount: _messages.length,
                itemBuilder: (_, i) => _bubble(_messages[i]),
              ),
            ),
          ),
        ),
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
                LucideIcons.fileSearch,
                size: 18,
                color: AppColors.accentTeal,
              ),
            ),
            const SizedBox(width: 10),
            const Text('AI Report Analyzer'),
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
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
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
}
