import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/doctor/auth/doctor_signUp_model.dart';
import 'package:frontend/doctor/auth/doctor_signUp_provider.dart';
import 'package:frontend/patient/screens/login_screen.dart';
import 'package:google_fonts/google_fonts.dart';

class DoctorSignupScreen extends ConsumerStatefulWidget {
  const DoctorSignupScreen({super.key});

  @override
  ConsumerState<DoctorSignupScreen> createState() =>
      _DoctorSignupScreenState();
}

class _DoctorSignupScreenState
    extends ConsumerState<DoctorSignupScreen> {

  final nameCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final licenseCtrl = TextEditingController();
  final specialityCtrl = TextEditingController();
  final experienceCtrl = TextEditingController();
  final feesCtrl = TextEditingController();
  bool _isSocialHelp = false;
  bool _acceptedTnC = false;

  final List<String> _specialities = [
    'Cardiologist',
    'Dermatologist',
    'General Physician',
    'Neurologist',
    'Orthopedist',
  ];
  String? _selectedSpeciality;

  TimeOfDay? startTime;
  TimeOfDay? endTime;

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.borderSubtle),
        ),
        title: Row(
          children: [
            const Icon(Icons.error_outline, color: AppColors.statusDanger),
            const SizedBox(width: 10),
            Text(
              'Error',
              style: GoogleFonts.poppins(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: GoogleFonts.manrope(
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'OK',
              style: GoogleFonts.manrope(
                color: AppColors.brandPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _validateForm() {
    final cleanName = nameCtrl.text.trim();
    if (cleanName.length < 3 || !RegExp(r'^[A-Za-z.\- ]+$').hasMatch(cleanName)) {
      _showErrorDialog(
          'Please enter a valid full name (at least 3 letters, e.g. Dr. Aarav Sharma)');
      return false;
    }
    if (emailCtrl.text.trim().isEmpty || !emailCtrl.text.contains('@')) {
      _showErrorDialog('Please enter a valid email address');
      return false;
    }
    final pass = passCtrl.text;
    if (pass.length < 8 ||
        !RegExp(r'[A-Z]').hasMatch(pass) ||
        !RegExp(r'[0-9]').hasMatch(pass) ||
        !RegExp(r'[^A-Za-z0-9]').hasMatch(pass)) {
      _showErrorDialog(
          'Password must be at least 8 characters with 1 uppercase letter, 1 number, and 1 special character');
      return false;
    }
    final normalizedPhone = phoneCtrl.text.replaceAll(RegExp(r'[\s\-()]'), '');
    if (!RegExp(r'^\+?\d{10,15}$').hasMatch(normalizedPhone)) {
      _showErrorDialog('Please enter a valid phone number (10 to 15 digits)');
      return false;
    }
    if (licenseCtrl.text.trim().length < 5) {
      _showErrorDialog('License number must be at least 5 characters');
      return false;
    }
    if (experienceCtrl.text.trim().isEmpty) {
      _showErrorDialog('Please enter your years of experience');
      return false;
    }
    final selSpeciality = _selectedSpeciality ?? specialityCtrl.text.trim();
    if (selSpeciality.isEmpty) {
      _showErrorDialog('Please select your speciality');
      return false;
    }
    if (feesCtrl.text.trim().isEmpty) {
      _showErrorDialog('Please enter consultation fees');
      return false;
    }
    try {
      final parsedFees = double.parse(feesCtrl.text.trim());
      if (parsedFees < 0) {
        _showErrorDialog('Consultation fees must be 0 or greater');
        return false;
      }
    } catch (e) {
      _showErrorDialog('Consultation fees must be a valid number');
      return false;
    }
    if (startTime == null || endTime == null) {
      _showErrorDialog('Please select your available time slots');
      return false;
    }
    return true;
  }

  Future<void> _handleSignup() async {
    if (!_validateForm()) return;

    final availTime =
        '${startTime!.format(context)} - ${endTime!.format(context)}';
    final fees = double.parse(feesCtrl.text.trim());

    final model = DoctorSignupModel(
      name: nameCtrl.text.trim(),
      email: emailCtrl.text.trim().toLowerCase(),
      password: passCtrl.text.trim(),
      phone: phoneCtrl.text.replaceAll(RegExp(r'[\s\-()]'), ''),
      licenceId: licenseCtrl.text.trim(),
      speciality: (_selectedSpeciality ?? specialityCtrl.text.trim()),
      experience: experienceCtrl.text.trim(),
      fees: fees,
      availTime: availTime,
    );

    final result = await ref
        .read(doctorAuthProvider.notifier)
        .signupDoctor(model);

    if (mounted) {
      if (result['success'] == true) {
        await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: AppColors.bgSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: AppColors.borderSubtle),
            ),
            title: Text(
              'Signup Successful',
              style: GoogleFonts.poppins(color: AppColors.textPrimary),
            ),
            content: Text(
              'Your doctor account has been created and is pending admin verification. Please sign in after verification.',
              style: GoogleFonts.manrope(color: AppColors.textSecondary),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        );
      } else {
        _showErrorDialog(result['message'] ?? 'Signup failed');
      }
    }
  }

  Future<void> pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );

    if (picked != null) {
      setState(() {
        if (isStart) {
          startTime = picked;
        } else {
          endTime = picked;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(doctorAuthProvider);

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.accentTealSoft,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.brandPrimary.withOpacity(0.25),
                          ),
                        ),
                        child: const Icon(
                          Icons.local_hospital,
                          color: AppColors.brandPrimary,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Create your doctor account",
                              style: GoogleFonts.poppins(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "Let patients find and book you easily",
                              style: GoogleFonts.manrope(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
                    decoration: BoxDecoration(
                      color: AppColors.bgSurface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.borderSubtle),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x090F1E36),
                          blurRadius: 10,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Account details",
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      const SizedBox(height: 16),

                      buildField(
                        nameCtrl,
                        "Full Name",
                        icon: Icons.person_outline,
                      ),
                      buildField(
                        emailCtrl,
                        "Email",
                        icon: Icons.email_outlined,
                      ),
                      buildField(
                        passCtrl,
                        "Password",
                        isPassword: true,
                        icon: Icons.lock_outline,
                      ),
                      buildField(
                        phoneCtrl,
                        "Phone",
                        icon: Icons.phone_outlined,
                      ),
                      buildField(
                        licenseCtrl,
                        "License Number",
                        icon: Icons.badge_outlined,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 15),
                        child: DropdownButtonFormField<String>(
                          value: _selectedSpeciality,
                          isExpanded: true,
                          items: _specialities
                              .map((s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(
                                      s,
                                      style: GoogleFonts.manrope(
                                        color: AppColors.textPrimary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) => setState(() => _selectedSpeciality = v),
                          dropdownColor: AppColors.bgSurface,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(
                              Icons.medical_information_outlined,
                              color: AppColors.textMuted,
                            ),
                            hintText: 'Speciality',
                            hintStyle: GoogleFonts.manrope(
                              color: AppColors.textMuted,
                              fontSize: 13,
                            ),
                            filled: true,
                            fillColor: AppColors.bgPrimary,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.borderStrong,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.borderStrong,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.brandPrimary,
                                width: 1.5,
                              ),
                            ),
                          ),
                          style: GoogleFonts.manrope(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      buildField(
                        experienceCtrl,
                        "Experience (e.g. 5 years)",
                        icon: Icons.work_history_outlined,
                      ),
                      buildField(
                        feesCtrl,
                        "Consultation Fees",
                        icon: Icons.currency_rupee_outlined,
                        enabled: !_isSocialHelp,
                      ),

                      Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: Row(
                          children: [
                            Checkbox(
                              value: _isSocialHelp,
                              onChanged: (v) {
                                setState(() {
                                  _isSocialHelp = v ?? false;
                                  if (_isSocialHelp) {
                                    feesCtrl.text = '0';
                                  }
                                });
                                if (_isSocialHelp) {
                                  showDialog(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: const Text('Social Help'),
                                      content: const Text(
                                          'Thank you for contributing to community health. Setting fees to 0 marks this consultation as social help.'),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(context),
                                          child: const Text('OK'),
                                        )
                                      ],
                                    ),
                                  );
                                }
                              },
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  _isSocialHelp = !_isSocialHelp;
                                  if (_isSocialHelp) feesCtrl.text = '0';
                                }),
                                child: const Text(
                                  'Offer free consultation as social help (set fees to 0)',
                                  style: TextStyle(color: AppColors.textSecondary),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        "Available time",
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textPrimary,
                                side: const BorderSide(
                                  color: AppColors.borderStrong,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () => pickTime(true),
                              icon: const Icon(Icons.schedule_outlined,
                                  size: 18),
                              label: Text(
                                startTime == null
                                    ? "Start time"
                                    : startTime!.format(context),
                                style: GoogleFonts.manrope(
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textPrimary,
                                side: const BorderSide(
                                  color: AppColors.borderStrong,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () => pickTime(false),
                              icon: const Icon(Icons.schedule,
                                  size: 18),
                              label: Text(
                                endTime == null
                                    ? "End time"
                                    : endTime!.format(context),
                                style: GoogleFonts.manrope(
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 22),

                      Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: Row(
                          children: [
                            Checkbox(
                              value: _acceptedTnC,
                              onChanged: (v) => setState(() => _acceptedTnC = v ?? false),
                            ),
                            Expanded(
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text(
                                    'I agree to the ',
                                    style: TextStyle(color: AppColors.textSecondary),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      showDialog(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: const Text('Terms & Conditions'),
                                          content: SingleChildScrollView(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: const [
                                                Text('Dummy Terms and Conditions'),
                                                SizedBox(height: 8),
                                                Text('1. You agree to provide accurate information.'),
                                                Text('2. This is a dummy T&C for demonstration purposes.'),
                                                Text('3. Replace this with real legal text before release.'),
                                              ],
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(context),
                                              child: const Text('Close'),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    child: const Text(
                                      'Terms & Conditions',
                                      style: TextStyle(
                                        color: AppColors.brandPrimary,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandPrimary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 2,
                          ),
                          onPressed: (isLoading || !_acceptedTnC) ? null : _handleSignup,
                          child: isLoading
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor:
                                        AlwaysStoppedAnimation<Color>(
                                      Colors.white,
                                    ),
                                  ),
                                )
                              : Text(
                                  "Create account",
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        "Already have an account? ",
                        style: GoogleFonts.manrope(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const LoginScreen(initialRole: 'doctor'),
                            ),
                          );
                        },
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 0),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Log in',
                          style: GoogleFonts.manrope(
                            fontSize: 13,
                            color: AppColors.brandPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context)
                        .pushReplacementNamed(AppRoutes.start),
                    child: Text(
                      'Choose another role (Patient / Nurse / Family)',
                      style: GoogleFonts.manrope(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
    phoneCtrl.dispose();
    licenseCtrl.dispose();
    specialityCtrl.dispose();
    experienceCtrl.dispose();
    feesCtrl.dispose();
    super.dispose();
  }

  Widget buildField(
    TextEditingController controller,
    String hint, {
    bool isPassword = false,
    IconData? icon,
    bool enabled = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: TextField(
        enabled: enabled,
        controller: controller,
        obscureText: isPassword,
        decoration: InputDecoration(
          prefixIcon: icon == null
              ? null
              : Icon(
                  icon,
                  color: AppColors.textMuted,
                ),
          hintText: hint,
          hintStyle: GoogleFonts.manrope(
            color: AppColors.textMuted,
            fontSize: 13,
          ),
          filled: true,
          fillColor: AppColors.bgPrimary,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: AppColors.borderStrong,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: AppColors.borderStrong,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: AppColors.brandPrimary,
              width: 1.5,
            ),
          ),
        ),
        style: GoogleFonts.manrope(
          color: AppColors.textPrimary,
          fontSize: 13,
        ),
      ),
    );
  }
}
