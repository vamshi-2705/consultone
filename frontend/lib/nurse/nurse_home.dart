import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/er_monitoring/nurse_er_dashboard_screen.dart';
import 'package:frontend/features/health_intelligence/patient_health_hub_screen.dart';
import 'package:frontend/features/family_care/nurse_family_desk_screen.dart';
import 'package:frontend/features/post_discharge/post_discharge_screen.dart';
import 'package:frontend/patient/providers/auth_provider.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';
import 'package:frontend/start_page.dart';
import 'package:google_fonts/google_fonts.dart';

class NurseHome extends ConsumerStatefulWidget {
  const NurseHome({super.key});

  @override
  ConsumerState<NurseHome> createState() => _NurseHomeState();
}

class _NurseHomeState extends ConsumerState<NurseHome> {
  static const Color _primaryColor = Color(0xFF1D1F8C);
  static const Color _bgColor = Color(0xFF0F0024);
  static const Color _cardColor = Color(0xFF1A0F32);

  final ApiService _api = ApiService();
  Map<String, dynamic>? _nurse;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initNurseDashboard();
  }

  Future<void> _initNurseDashboard() async {
    await _loadProfile();
    await _registerFcmToken();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) {
        throw Exception('Not authenticated');
      }
      final res = await _api.get('/nurse/profile', token: token);
      if (mounted) {
        setState(() {
          _nurse = res['nurse'] as Map<String, dynamic>?;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Future<void> _registerFcmToken() async {
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) return;
      final fcm = await FirebaseMessaging.instance.getToken();
      if (fcm == null || fcm.isEmpty) return;
      await _api.post('/nurse/fcm', {'fcmToken': fcm}, token: token);
    } catch (_) {
      // Fail silently if Firebase is unavailable on emulator/device
    }
  }

  Future<void> _logout() async {
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const StartPage()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hospital = _nurse?['hospital_id'];
    final hospitalName = hospital is Map
        ? (hospital['name'] ?? 'ConsultOne General Hospital').toString()
        : 'ConsultOne General Hospital';

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _primaryColor,
        title: Text(
          'Nurse Station',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadProfile,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: _logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error!,
                          style: GoogleFonts.manrope(color: Colors.redAccent),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadProfile,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadProfile,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF1D1F8C), Color(0xFF3D40CC)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Welcome, ${_nurse?['name'] ?? 'Nurse'}',
                              style: GoogleFonts.poppins(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              hospitalName,
                              style: GoogleFonts.manrope(
                                fontSize: 13,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _nurse?['email']?.toString() ?? '',
                              style: GoogleFonts.manrope(
                                fontSize: 12,
                                color: Colors.white60,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Clinical Modules',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ModuleCard(
                        color: _cardColor,
                        icon: Icons.monitor_heart_outlined,
                        title: 'ER Waiting Room Monitoring',
                        subtitle: 'Live triage queue, check-ins & clinician-reviewed alerts',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const NurseErDashboardScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      _ModuleCard(
                        color: _cardColor,
                        icon: Icons.timeline,
                        title: 'Patient Health Intelligence',
                        subtitle: 'Unified patient timelines, reports & history lookup',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PatientHealthHubScreen(
                                isStaffView: true,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      _ModuleCard(
                        color: _cardColor,
                        icon: Icons.family_restroom_outlined,
                        title: 'Family Care Desk',
                        subtitle: 'Authorized family status updates, threads & messaging',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const NurseFamilyDeskScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      _ModuleCard(
                        color: _cardColor,
                        icon: Icons.assignment_turned_in_outlined,
                        title: 'Post-Discharge Monitoring',
                        subtitle: 'Follow-up check-ins, recovery & staff escalation',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PostDischargeScreen(
                                isStaffView: true,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _ModuleCard({
    required this.color,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: onTap != null ? const Color(0xFF3D40CC) : Colors.white12,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF3D40CC).withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: GoogleFonts.manrope(
                      color: Colors.white60,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(Icons.arrow_forward_ios,
                  color: Colors.white70, size: 16),
          ],
        ),
      ),
    );
  }
}
