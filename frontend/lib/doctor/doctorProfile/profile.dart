import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

const Color _primaryColor = AppColors.brandPrimary;

class DoctorProfileScreen extends StatefulWidget {
  final VoidCallback? onProfileUpdated;
  final bool embedded;
  const DoctorProfileScreen({
    super.key,
    this.onProfileUpdated,
    this.embedded = false,
  });

  @override
  State<DoctorProfileScreen> createState() => _DoctorProfileScreenState();
}

class _DoctorProfileScreenState extends State<DoctorProfileScreen> {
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
      
      final res = await _api.get('/doctor/profile', token: token);
      final p = res['doctor'] as Map<String, dynamic>?;
      if (p == null) throw Exception('Profile not found');
      
      if (mounted) setState(() => _profile = p);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updateProfile(String name, String phone, String availTime, String feesText, String speciality) async {
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) throw Exception('Not authenticated');

      int fees = int.tryParse(feesText) ?? 0;

      final payload = {
        "name": name,
        "phone": phone,
        "availTime": availTime,
        "fees": fees,
        "speciality": speciality
      };

      final res = await _api.post('/doctor/edit', payload, token: token);
      
      if (res['doctor'] != null) {
        if (mounted) {
          setState(() {
            _profile = res['doctor'] as Map<String, dynamic>;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile updated successfully'), backgroundColor: Colors.green),
          );
          if (widget.onProfileUpdated != null) {
            widget.onProfileUpdated!();
          }
        }
      } else {
        throw Exception('Failed to update profile');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showEditDialog() {
    final nameCtrl = TextEditingController(text: _profile?['name'] ?? '');
    final phoneCtrl = TextEditingController(text: _profile?['phone'] ?? '');
    final tempFees = _profile?['fees']?.toString() ?? '0';
    final feesCtrl = TextEditingController(text: tempFees);
    final availCtrl = TextEditingController(text: _profile?['availTime'] ?? '');
    final specCtrl = TextEditingController(text: _profile?['speciality'] ?? '');

    bool isSubmitting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.bgSurface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(
                'Edit Profile',
                style: GoogleFonts.poppins(
                    color: AppColors.textPrimary, fontWeight: FontWeight.w600),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Name'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Phone'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: specCtrl,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Speciality'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: availCtrl,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      decoration:
                          const InputDecoration(labelText: 'Availability Time'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: feesCtrl,
                      keyboardType: TextInputType.number,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Fees (₹)'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                  child: Text('Cancel',
                      style: GoogleFonts.manrope(color: AppColors.statusDanger)),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          setDialogState(() => isSubmitting = true);
                          await _updateProfile(
                            nameCtrl.text.trim(),
                            phoneCtrl.text.trim(),
                            availCtrl.text.trim(),
                            feesCtrl.text.trim(),
                            specCtrl.text.trim(),
                          );
                          if (mounted && Navigator.canPop(ctx)) {
                            Navigator.pop(ctx);
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation(Colors.white)))
                      : Text('Save',
                          style: GoogleFonts.manrope(
                              color: Colors.white,
                              fontWeight: FontWeight.w600)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: widget.embedded
          ? null
          : AppBar(
              centerTitle: true,
              title: Text(
                'My Profile',
                style: GoogleFonts.poppins(
                    color: AppColors.textPrimary, fontWeight: FontWeight.w600),
              ),
              actions: [
                if (!_loading && _profile != null)
                  IconButton(
                    icon: const Icon(Icons.edit, color: AppColors.textPrimary),
                    onPressed: _showEditDialog,
                    tooltip: 'Edit Profile',
                  ),
              ],
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _primaryColor))
          : _error != null
              ? Center(
                  child: Text(_error!,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary)))
              : SingleChildScrollView(
                  child: ConsultMaxWidthContainer(
                    maxWidth: 820,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: AppColors.navBackground,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              const CircleAvatar(
                                  radius: 40,
                                  backgroundColor: AppColors.navSurface,
                                  child: Icon(Icons.person,
                                      size: 44, color: Colors.white)),
                              const SizedBox(height: 12),
                              Text(
                                _profile?['name'] ?? 'Doctor',
                                style: GoogleFonts.poppins(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _profile?['speciality'] ?? 'Specialist',
                                style: GoogleFonts.manrope(
                                    fontSize: 14,
                                    color: const Color(0xFF5EEAD4)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildInfoCard(
                          title: "Contact Information",
                          children: [
                            ProfileTile(
                                icon: Icons.email_outlined,
                                title: "Email",
                                value: _profile?['email'] ?? "N/A"),
                            const SizedBox(height: 12),
                            ProfileTile(
                                icon: Icons.phone_outlined,
                                title: "Phone",
                                value: _profile?['phone'] ?? "N/A"),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildInfoCard(
                          title: "Professional Details",
                          children: [
                            ProfileTile(
                                icon: Icons.badge_outlined,
                                title: "Licence ID",
                                value: _profile?['licenceId'] ?? "N/A"),
                            const SizedBox(height: 12),
                            ProfileTile(
                                icon: Icons.access_time_outlined,
                                title: "Sitting Time",
                                value: _profile?['availTime'] ?? "N/A"),
                            const SizedBox(height: 12),
                            ProfileTile(
                                icon: Icons.currency_rupee,
                                title: "Consultation Fees",
                                value: "₹${_profile?['fees'] ?? 0}"),
                          ],
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildInfoCard({required String title, required List<Widget> children}) {
    return ConsultCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary)),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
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
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: _primaryColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: _primaryColor, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: GoogleFonts.manrope(
                      fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 2),
              Text(value,
                  style: GoogleFonts.manrope(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary)),
            ],
          ),
        )
      ],
    );
  }
}
