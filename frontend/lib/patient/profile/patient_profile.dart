import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

const Color _primaryColor = Color(0xFF1D1F8C);
const Color _darkColor = Color(0xFF080826);
const Color _cardColor = Color(0xFF1A0F2E);

class PatientProfileScreen extends StatefulWidget {
  const PatientProfileScreen({super.key});

  @override
  State<PatientProfileScreen> createState() => _PatientProfileScreenState();
}

class _PatientProfileScreenState extends State<PatientProfileScreen> {
  final ApiService _api = ApiService();
  Map<String, dynamic>? _profile;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) throw Exception('Not authenticated');
      final res = await _api.get('/patient/profile', token: token);
      final p = res['fullPatientInfo'] as Map<String, dynamic>?;
      if (p == null) throw Exception('Profile not found');
      if (mounted) setState(() => _profile = p);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0024),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text('My Profile', style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _primaryColor))
          : _error != null
              ? Center(child: Text(_error!, style: GoogleFonts.manrope(color: Colors.white)))
              : SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [_primaryColor, _darkColor], begin: Alignment.topLeft, end: Alignment.bottomRight),
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(color: _primaryColor.withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 8)),
                          ],
                        ),
                        child: Column(
                          children: [
                            const CircleAvatar(radius: 45, backgroundColor: Colors.white24, child: Icon(Icons.person, size: 50, color: Colors.white)),
                            const SizedBox(height: 14),
                            Text(_profile?['name'] ?? 'Patient', style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                            const SizedBox(height: 6),
                            Text(_profile?['role'] ?? 'Patient', style: GoogleFonts.manrope(fontSize: 15, color: Colors.white70)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      _buildInfoCard(
                        title: 'Contact Information',
                        children: [
                          ProfileTile(icon: Icons.email_outlined, title: 'Email', value: _profile?['email'] ?? ''),
                          const SizedBox(height: 12),
                          ProfileTile(icon: Icons.phone, title: 'Phone', value: _profile?['phoneNo'] ?? ''),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _buildInfoCard(
                        title: 'Account',
                        children: [
                          ProfileTile(icon: Icons.calendar_today, title: 'Joined', value: _formatDate(_profile?['createdAt'])),
                        ],
                      ),
                    ],
                  ),
                ),
    );
  }

  String _formatDate(dynamic d) {
    if (d == null) return '';
    try {
      final dt = DateTime.parse(d.toString());
      return '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year}';
    } catch (_) {
      return d.toString();
    }
  }

  Widget _buildInfoCard({required String title, required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: _cardColor, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, 6))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white70)),
        const SizedBox(height: 14),
        ...children,
      ]),
    );
  }
}

class ProfileTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const ProfileTile({super.key, required this.icon, required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: _primaryColor.withOpacity(0.15), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: _primaryColor, size: 20)),
      const SizedBox(width: 14),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: GoogleFonts.manrope(fontSize: 12, color: Colors.white60)),
        const SizedBox(height: 4),
        Text(value, style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
      ])
    ]);
  }
}
