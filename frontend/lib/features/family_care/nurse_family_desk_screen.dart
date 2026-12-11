import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/family_care/family_care_api_service.dart';

class NurseFamilyDeskScreen extends StatefulWidget {
  final bool embedded;
  const NurseFamilyDeskScreen({super.key, this.embedded = false});

  @override
  State<NurseFamilyDeskScreen> createState() => _NurseFamilyDeskScreenState();
}

class _NurseFamilyDeskScreenState extends State<NurseFamilyDeskScreen> {
  static const Color kPrimary = AppColors.brandPrimary;
  static const Color kBg = AppColors.bgPrimary;
  static const Color kTeal = AppColors.brandPrimary;
  static const Color kRed = AppColors.statusDanger;

  final FamilyCareApiService _api = FamilyCareApiService();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _threads = [];

  @override
  void initState() {
    super.initState();
    _loadThreads();
  }

  Future<void> _loadThreads() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.getNurseThreads();
      if (!mounted) return;
      setState(() => _threads = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openThread(String patientId, String patientName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _NurseThreadChatScreen(
          patientId: patientId,
          patientName: patientName,
        ),
      ),
    ).then((_) => _loadThreads());
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        if (widget.embedded)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: ConsultMaxWidthContainer(
              padding: EdgeInsets.zero,
              child: ConsultPageHeader(
                breadcrumbs: const [
                  'ConsultOne AI',
                  'Hospital Operations',
                  'Family Care Desk',
                ],
                title: 'Family Care Desk',
                subtitle:
                    'Respond to authorized family caregiver messages and broadcast status updates',
                secondaryActions: [
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(LucideIcons.refreshCw, size: 18),
                    onPressed: _loadThreads,
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: ConsultSkeletonList(count: 3),
                )
              : _error != null
                  ? Center(
                      child: ConsultMaxWidthContainer(
                        maxWidth: 520,
                        child: ConsultErrorState(
                          message: _error!,
                          onRetry: _loadThreads,
                        ),
                      ),
                    )
                  : _threads.isEmpty
                      ? const Center(
                          child: ConsultMaxWidthContainer(
                            maxWidth: 520,
                            child: ConsultEmptyState(
                              icon: LucideIcons.users,
                              title: 'No family messages yet',
                              message:
                                  'When authorized family caregivers message the nursing station, conversations will appear here.',
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _loadThreads,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _threads.length,
                            itemBuilder: (_, i) {
                              final t = _threads[i];
                              final unread =
                                  (t['unreadCount'] as num?)?.toInt() ?? 0;
                              final urgent = t['hasUrgent'] == true;
                              return Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 960),
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: ConsultCard(
                                      borderColor:
                                          urgent ? kRed : AppColors.borderSubtle,
                                      onTap: () => _openThread(
                                        t['patientId'].toString(),
                                        t['patientName']?.toString() ??
                                            'Patient',
                                      ),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            backgroundColor:
                                                urgent ? kRed : kPrimary,
                                            child: const Icon(
                                              LucideIcons.users,
                                              size: 18,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  t['patientName']
                                                          ?.toString() ??
                                                      'Patient',
                                                  style: GoogleFonts.poppins(
                                                    color: AppColors.textPrimary,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                Text(
                                                  '${t['lastSenderName'] ?? ''}: ${t['lastMessage'] ?? ''}',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: GoogleFonts.manrope(
                                                    color:
                                                        AppColors.textSecondary,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (unread > 0)
                                            ConsultStatusBadge(
                                              label: '$unread UNREAD',
                                              color: kTeal,
                                            )
                                          else
                                            const Icon(
                                              LucideIcons.chevronRight,
                                              size: 16,
                                              color: AppColors.textMuted,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );

    if (widget.embedded) return Container(color: kBg, child: content);

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: AppColors.bgSecondary,
        title: const Text('Family Care Desk'),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: _loadThreads,
          ),
        ],
      ),
      body: content,
    );
  }
}

class _NurseThreadChatScreen extends StatefulWidget {
  final String patientId;
  final String patientName;

  const _NurseThreadChatScreen({
    required this.patientId,
    required this.patientName,
  });

  @override
  State<_NurseThreadChatScreen> createState() => _NurseThreadChatScreenState();
}

class _NurseThreadChatScreenState extends State<_NurseThreadChatScreen> {
  static const Color kPrimary = AppColors.navBackground;
  static const Color kBg = AppColors.bgPrimary;
  static const Color kSurface = AppColors.bgSurface;
  static const Color kTeal = AppColors.brandPrimary;

  final FamilyCareApiService _api = FamilyCareApiService();
  final TextEditingController _msgCtrl = TextEditingController();
  bool _loading = true;
  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final msgs = await _api.getMessages(widget.patientId);
      if (mounted) setState(() => _messages = msgs);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    await _api.sendMessage(patientId: widget.patientId, message: text);
    await _load();
  }

  Future<void> _sendQuickStatus() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Send Status Notification',
            style: TextStyle(color: AppColors.textPrimary)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: const InputDecoration(
            hintText: 'e.g. Vitals stable, awaiting lab results',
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
            child: const Text('Notify Family',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await _api.sendStatusUpdate(
        patientId: widget.patientId,
        title: 'Nursing Status Update',
        body: ctrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Status notification sent to authorized family'),
          backgroundColor: kTeal,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kSurface,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
        title: Text(
          'Family: ${widget.patientName}',
          style: GoogleFonts.poppins(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Send Status Notification',
            icon: const Icon(Icons.notifications_active, color: kTeal),
            onPressed: _sendQuickStatus,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: kTeal))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) {
                      final m = _messages[i];
                      final isStaff =
                          m['sender_role'] == 'nurse' ||
                          m['sender_role'] == 'doctor';
                      return Align(
                        alignment: isStaff
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isStaff ? kPrimary : kSurface,
                            borderRadius: BorderRadius.circular(14),
                            border: isStaff
                                ? null
                                : Border.all(color: AppColors.borderSubtle),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m['sender_name']?.toString() ?? '',
                                style: TextStyle(
                                  color: isStaff
                                      ? const Color(0xFF5EEAD4)
                                      : kTeal,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                m['message']?.toString() ?? '',
                                style: TextStyle(
                                  color: isStaff
                                      ? Colors.white
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: kSurface,
                border: Border(top: BorderSide(color: AppColors.borderSubtle)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(
                        hintText: 'Reply to family...',
                        border: InputBorder.none,
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send, color: kTeal),
                    onPressed: _send,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
