import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/features/family_care/family_care_api_service.dart';

class NurseFamilyDeskScreen extends StatefulWidget {
  const NurseFamilyDeskScreen({super.key});

  @override
  State<NurseFamilyDeskScreen> createState() => _NurseFamilyDeskScreenState();
}

class _NurseFamilyDeskScreenState extends State<NurseFamilyDeskScreen> {
  static const Color kPrimary = Color(0xFF1D1F8C);
  static const Color kBg = Color(0xFF0F0024);
  static const Color kSurface = Color(0xFF1A0F32);
  static const Color kSurfaceLight = Color(0xFF231742);
  static const Color kTeal = Color(0xFF00D4AA);
  static const Color kRed = Color(0xFFFF4C6A);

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
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Family Care Desk',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadThreads,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kTeal))
          : _error != null
              ? Center(
                  child: Text(
                    _error!,
                    style: GoogleFonts.manrope(color: kRed),
                  ),
                )
              : _threads.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No active family-to-nurse messages yet. When authorized family members message the nursing station, conversations will appear here.',
                          style: GoogleFonts.manrope(color: Colors.white54),
                          textAlign: TextAlign.center,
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
                          final unread = (t['unreadCount'] as num?)?.toInt() ?? 0;
                          final urgent = t['hasUrgent'] == true;
                          return Card(
                            color: kSurface,
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: urgent ? kRed : Colors.transparent,
                              ),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: urgent ? kRed : kPrimary,
                                child: const Icon(Icons.family_restroom,
                                    color: Colors.white),
                              ),
                              title: Text(
                                t['patientName']?.toString() ?? 'Patient',
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${t['lastSenderName'] ?? ''}: ${t['lastMessage'] ?? ''}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.manrope(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              trailing: unread > 0
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: kTeal,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$unread',
                                        style: const TextStyle(
                                          color: Colors.black,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11,
                                        ),
                                      ),
                                    )
                                  : const Icon(Icons.arrow_forward_ios,
                                      color: Colors.white54, size: 15),
                              onTap: () => _openThread(
                                t['patientId'].toString(),
                                t['patientName']?.toString() ?? 'Patient',
                              ),
                            ),
                          );
                        },
                      ),
                    ),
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
  static const Color kPrimary = Color(0xFF1D1F8C);
  static const Color kBg = Color(0xFF0F0024);
  static const Color kSurface = Color(0xFF1A0F32);
  static const Color kTeal = Color(0xFF00D4AA);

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
            style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'e.g. Vitals stable, awaiting lab results',
            hintStyle: TextStyle(color: Colors.white38),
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
        backgroundColor: kBg,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Family: ${widget.patientName}',
          style: GoogleFonts.poppins(color: Colors.white, fontSize: 16),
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
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m['sender_name']?.toString() ?? '',
                                style: const TextStyle(
                                  color: kTeal,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                m['message']?.toString() ?? '',
                                style: const TextStyle(color: Colors.white),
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
              color: kSurface,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        hintText: 'Reply to family...',
                        hintStyle: TextStyle(color: Colors.white38),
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
