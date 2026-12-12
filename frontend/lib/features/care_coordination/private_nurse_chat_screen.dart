import 'dart:async';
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

class PrivateNurseChatScreen extends StatefulWidget {
  final String? patientId;
  final String? patientName;
  final bool embedded;

  const PrivateNurseChatScreen({
    super.key,
    this.patientId,
    this.patientName,
    this.embedded = false,
  });

  @override
  State<PrivateNurseChatScreen> createState() => _PrivateNurseChatScreenState();
}

class _PrivateNurseChatScreenState extends State<PrivateNurseChatScreen> {
  final CareCoordinationApiService _api = CareCoordinationApiService();
  final FamilyCareApiService _familyApi = FamilyCareApiService();
  final ApiService _baseApi = ApiService();
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  bool _loading = true;
  bool _sending = false;
  bool _urgent = false;
  bool _saveAsReport = false;
  String? _error;
  String? _resolvedPatientId;
  String _role = 'patient';
  List<Map<String, dynamic>> _linkedPatients = [];
  Map<String, dynamic>? _assignedNurse;
  List<Map<String, dynamic>> _messages = [];

  List<int>? _pickedBytes;
  String? _pickedName;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _initAndLoad();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted && _resolvedPatientId != null) _loadMessages(silent: true);
    });
  }

  @override
  void didUpdateWidget(covariant PrivateNurseChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.patientId != oldWidget.patientId && widget.patientId != null) {
      _resolvedPatientId = widget.patientId;
      _loadMessages();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _initAndLoad() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final role = await TokenStorage.getUserRole() ?? 'patient';
      _role = role;
      if (widget.patientId != null && widget.patientId!.isNotEmpty) {
        _resolvedPatientId = widget.patientId;
      } else if (role == 'patient') {
        final token = await TokenStorage.getToken();
        final prof = await _baseApi.get('/patient/profile', token: token);
        _resolvedPatientId = prof['fullPatientInfo']?['_id']?.toString();
      } else if (role == 'family') {
        final access = await _familyApi.getAccessOverview();
        final list = List<Map<String, dynamic>>.from(access['caringFor'] ?? []);
        _linkedPatients = list;
        if (list.isNotEmpty) {
          final pat = list.first['patient_id'];
          _resolvedPatientId = pat is Map ? pat['_id']?.toString() : pat?.toString();
        }
      }
      await _loadMessages();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadMessages({bool silent = false}) async {
    final pid = _resolvedPatientId;
    if (pid == null || pid.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await _api.getPrivateMessages(pid);
      if (!mounted) return;
      setState(() {
        _messages = List<Map<String, dynamic>>.from(res['messages'] ?? []);
        _assignedNurse = res['assignedNurse'] as Map<String, dynamic>?;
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

  Future<void> _pickAttachment() async {
    try {
      final picked = await pickUploadFile(
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'txt', 'doc', 'docx'],
      );
      if (picked != null && mounted) {
        setState(() {
          _pickedBytes = picked.bytes;
          _pickedName = picked.fileName;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _send() async {
    final pid = _resolvedPatientId;
    final text = _msgCtrl.text.trim();
    if (pid == null || (text.isEmpty && _pickedBytes == null) || _sending) return;

    setState(() => _sending = true);
    try {
      await _api.sendPrivateMessage(
        patientId: pid,
        message: text,
        urgent: _urgent,
        fileBytes: _pickedBytes,
        fileName: _pickedName,
        saveAsReport: _saveAsReport,
      );
      _msgCtrl.clear();
      setState(() {
        _pickedBytes = null;
        _pickedName = null;
        _urgent = false;
        _saveAsReport = false;
      });
      await _loadMessages(silent: true);
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _fmtTime(dynamic iso) {
    final dt = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (dt == null) return '';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final header = _assignedNurse != null
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.bgSecondary,
              border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 17,
                  backgroundColor: AppColors.brandPrimary,
                  child: Icon(LucideIcons.heartPulse, size: 17, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Assigned Nurse: ${_assignedNurse!['name'] ?? 'Primary Nurse'}',
                        style: GoogleFonts.poppins(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Isolated 1-to-1 care channel • Messages & files encrypted in transit',
                        style: GoogleFonts.manrope(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const ConsultStatusBadge(
                  label: 'PRIVATE 1:1',
                  color: AppColors.statusSuccess,
                ),
              ],
            ),
          )
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.statusWarningSoft,
              border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.userCog, size: 16, color: AppColors.statusWarning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No active primary nurse assigned yet. Messages sent here will wait for your assigned nurse.',
                    style: GoogleFonts.manrope(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          );

    final body = Column(
      children: [
        if (_role == 'family' && _linkedPatients.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _linkedPatients.map((lp) {
                  final pat = lp['patient_id'];
                  final pid = pat is Map ? pat['_id']?.toString() : pat?.toString();
                  final pname = pat is Map ? pat['name']?.toString() : 'Patient';
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('$pname (${lp['relation'] ?? 'Family'})'),
                      selected: pid == _resolvedPatientId,
                      onSelected: (_) {
                        setState(() => _resolvedPatientId = pid);
                        _loadMessages();
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        if (_resolvedPatientId != null) header,
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.brandPrimary),
                )
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: ConsultInlineAlert(
                          title: 'Private Chat Access Restricted',
                          message: _error!,
                          severity: ConsultAlertSeverity.error,
                        ),
                      ),
                    )
                  : _resolvedPatientId == null
                      ? const Center(
                          child: ConsultEmptyState(
                            icon: LucideIcons.messageSquare,
                            title: 'No Care Conversation Available',
                            message:
                                'Link an active patient care circle or wait for primary nurse assignment.',
                          ),
                        )
                      : _messages.isEmpty
                          ? const Center(
                              child: ConsultEmptyState(
                                icon: LucideIcons.messageSquare,
                                title: 'Start Your Private Care Conversation',
                                message:
                                    'Only you, your assigned primary nurse, and explicitly consented family can see messages in this room.',
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollCtrl,
                              padding: const EdgeInsets.all(14),
                              itemCount: _messages.length,
                              itemBuilder: (_, idx) {
                                final m = _messages[idx];
                                final sRole = m['sender_role']?.toString() ?? '';
                                final isMine = (_role == 'nurse' && sRole == 'nurse') ||
                                    (_role == 'patient' && sRole == 'patient') ||
                                    (_role == 'family' && (sRole == 'family' || sRole == 'caregiver'));
                                final attachments = List<dynamic>.from(m['attachments'] ?? const []);
                                return Align(
                                  alignment: isMine
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(12),
                                    constraints: const BoxConstraints(maxWidth: 420),
                                    decoration: BoxDecoration(
                                      color: isMine
                                          ? AppColors.brandPrimary
                                          : AppColors.bgSurface,
                                      borderRadius:
                                          BorderRadius.circular(AppSpacing.radiusMd),
                                      border: Border.all(
                                        color: m['urgent'] == true
                                            ? AppColors.statusDanger
                                            : (isMine
                                                ? AppColors.brandPrimary
                                                : AppColors.borderSubtle),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              m['sender_name']?.toString() ?? sRole,
                                              style: GoogleFonts.manrope(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: isMine
                                                    ? Colors.white70
                                                    : AppColors.brandPrimary,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              _fmtTime(m['createdAt']),
                                              style: GoogleFonts.manrope(
                                                fontSize: 10.5,
                                                color: isMine
                                                    ? Colors.white60
                                                    : AppColors.textMuted,
                                              ),
                                            ),
                                            if (m['urgent'] == true) ...[
                                              const SizedBox(width: 6),
                                              const Icon(
                                                LucideIcons.triangleAlert,
                                                size: 13,
                                                color: AppColors.statusWarning,
                                              ),
                                            ],
                                          ],
                                        ),
                                        if ((m['message']?.toString() ?? '').isNotEmpty) ...[
                                          const SizedBox(height: 5),
                                          Text(
                                            m['message'].toString(),
                                            style: GoogleFonts.manrope(
                                              fontSize: 13.5,
                                              color: isMine
                                                  ? Colors.white
                                                  : AppColors.textPrimary,
                                            ),
                                          ),
                                        ],
                                        for (final att in attachments)
                                          if (att is Map && (att['url']?.toString() ?? '').isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 6),
                                              child: InkWell(
                                                onTap: () => launchUrl(
                                                  Uri.parse(att['url'].toString()),
                                                  mode: LaunchMode.externalApplication,
                                                ),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 10, vertical: 6),
                                                  decoration: BoxDecoration(
                                                    color: isMine
                                                        ? Colors.white12
                                                        : AppColors.bgSecondary,
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        LucideIcons.paperclip,
                                                        size: 14,
                                                        color: isMine
                                                            ? Colors.white
                                                            : AppColors.brandPrimary,
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Flexible(
                                                        child: Text(
                                                          att['fileName']?.toString() ?? 'Attachment',
                                                          overflow: TextOverflow.ellipsis,
                                                          style: GoogleFonts.manrope(
                                                            fontSize: 12,
                                                            fontWeight: FontWeight.w600,
                                                            color: isMine
                                                                ? Colors.white
                                                                : AppColors.brandPrimary,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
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
        if (_resolvedPatientId != null && _error == null)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            decoration: const BoxDecoration(
              color: AppColors.bgSurface,
              border: Border(top: BorderSide(color: AppColors.borderSubtle)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_pickedName != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.fileCheck,
                            size: 15, color: AppColors.brandPrimary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _pickedName!,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (_role == 'patient' || _role == 'nurse')
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Checkbox(
                                value: _saveAsReport,
                                onChanged: (v) =>
                                    setState(() => _saveAsReport = v ?? false),
                              ),
                              const Text('Save as Report',
                                  style: TextStyle(fontSize: 11.5)),
                            ],
                          ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 15),
                          onPressed: () => setState(() {
                            _pickedBytes = null;
                            _pickedName = null;
                          }),
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Attach report or file',
                      onPressed: _sending ? null : _pickAttachment,
                      icon: const Icon(LucideIcons.paperclip, size: 18),
                    ),
                    IconButton(
                      tooltip: 'Mark Urgent',
                      onPressed: () => setState(() => _urgent = !_urgent),
                      icon: Icon(
                        LucideIcons.triangleAlert,
                        size: 18,
                        color: _urgent ? AppColors.statusDanger : AppColors.textMuted,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _msgCtrl,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: widget.patientName != null
                              ? 'Message ${widget.patientName}...'
                              : 'Write a private care message...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _sending ? null : _send,
                      icon: _sending
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(LucideIcons.send, size: 15),
                      label: const Text('Send'),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(
        title: Text(widget.patientName != null
            ? 'Care Chat • ${widget.patientName}'
            : 'Private Care Chat'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(LucideIcons.refreshCw, size: 18),
            onPressed: _loadMessages,
          ),
        ],
      ),
      body: body,
    );
  }
}
