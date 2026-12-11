import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/patient/providers/auth_provider.dart';

class NurseSignupScreen extends ConsumerStatefulWidget {
  const NurseSignupScreen({super.key});

  @override
  ConsumerState<NurseSignupScreen> createState() => _NurseSignupScreenState();
}

class _NurseSignupScreenState extends ConsumerState<NurseSignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final success = await ref.read(authProvider.notifier).signUpWithRole(
      data: {
        'name': _nameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'password': _passwordCtrl.text,
        'phone': _phoneCtrl.text.trim(),
      },
      role: 'nurse',
    );
    if (!mounted) return;

    if (success) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.dashboard,
        (_) => false,
      );
    } else {
      final err = ref.read(authProvider).error ?? 'Nurse signup failed';
      ConsultToast.show(context, err, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authProvider);
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(title: const Text('Nurse Registration')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ConsultCard(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Create Nurse Station Account',
                      style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Access ER monitoring, family care desk & post-discharge escalations',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: _nameCtrl,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(LucideIcons.user, size: 17),
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Enter name' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(LucideIcons.mail, size: 17),
                      ),
                      validator: (v) => v == null || !v.contains('@')
                          ? 'Enter valid email'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passwordCtrl,
                      obscureText: true,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(LucideIcons.lock, size: 17),
                      ),
                      validator: (v) => v == null || v.length < 6
                          ? 'Password min 6 chars'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Phone Number (optional)',
                        prefixIcon: Icon(LucideIcons.phone, size: 17),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final clean = v.replaceAll(RegExp(r'[\s\-()]'), '');
                        if (!RegExp(r'^\+?\d{10,15}$').hasMatch(clean)) {
                          return 'Enter valid phone (10–15 digits)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    state.isLoading
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.accentTeal,
                            ),
                          )
                        : ElevatedButton(
                            onPressed: _submit,
                            child: const Text('Create Nurse Account'),
                          ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => Navigator.of(context)
                          .pushReplacementNamed('${AppRoutes.login}?role=nurse'),
                      child: Text(
                        'Already have an account? Sign In',
                        style: GoogleFonts.manrope(
                          color: AppColors.brandPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context)
                          .pushReplacementNamed(AppRoutes.start),
                      child: Text(
                        'Choose another role (Patient / Doctor / Family)',
                        style: GoogleFonts.manrope(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
