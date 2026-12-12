import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/patient/providers/auth_provider.dart';

class SuperAdminLoginScreen extends ConsumerStatefulWidget {
  const SuperAdminLoginScreen({super.key});

  @override
  ConsumerState<SuperAdminLoginScreen> createState() =>
      _SuperAdminLoginScreenState();
}

class _SuperAdminLoginScreenState extends ConsumerState<SuperAdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  String? _inlineError;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _inlineError = null);

    await ref.read(authProvider.notifier).loginWithRole(
          email: _emailCtrl.text.trim().toLowerCase(),
          password: _passwordCtrl.text,
          role: 'super_admin',
        );

    final state = ref.read(authProvider);
    if (!mounted) return;
    if (state.isAuthenticated && state.role == 'super_admin') {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.superAdmin,
        (_) => false,
      );
    } else {
      final msg =
          state.error ?? 'Access denied: exclusive Owner Super Admin required';
      setState(() => _inlineError = msg);
      ConsultToast.show(context, msg, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(authProvider).isLoading;

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: ConsultCard(
                padding: EdgeInsets.zero,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: const BoxDecoration(
                        color: AppColors.navBackground,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(AppSpacing.radiusLg - 1),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.navSurface,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusMd),
                              border: Border.all(color: AppColors.navBorder),
                            ),
                            child: const Icon(
                              LucideIcons.crown,
                              size: 21,
                              color: Color(0xFFFBBF24),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Owner Super Admin Portal',
                                  style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'ConsultOne AI • Single Immutable Owner',
                                  style: GoogleFonts.manrope(
                                    color: const Color(0xFF94A3B8),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.bgInput,
                                borderRadius:
                                    BorderRadius.circular(AppSpacing.radiusMd),
                                border:
                                    Border.all(color: AppColors.borderSubtle),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    LucideIcons.lock,
                                    size: 16,
                                    color: AppColors.brandPrimary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Restricted to the designated platform owner account. Public signup and demo access are permanently disabled.',
                                      style: GoogleFonts.manrope(
                                        color: AppColors.textSecondary,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_inlineError != null) ...[
                              const SizedBox(height: 14),
                              ConsultInlineAlert(
                                title: 'Owner Authentication Failed',
                                message: _inlineError!,
                                severity: ConsultAlertSeverity.error,
                              ),
                            ],
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              style:
                                  const TextStyle(color: AppColors.textPrimary),
                              decoration: const InputDecoration(
                                labelText: 'Owner Email Address',
                                prefixIcon: Icon(LucideIcons.mail, size: 17),
                              ),
                              validator: (v) => v == null || !v.contains('@')
                                  ? 'Enter valid owner email'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordCtrl,
                              obscureText: _obscure,
                              style:
                                  const TextStyle(color: AppColors.textPrimary),
                              decoration: InputDecoration(
                                labelText: 'Owner Password',
                                prefixIcon:
                                    const Icon(LucideIcons.keyRound, size: 17),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscure
                                        ? LucideIcons.eye
                                        : LucideIcons.eyeOff,
                                    size: 17,
                                  ),
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                ),
                              ),
                              onFieldSubmitted: (_) => busy ? null : _submit(),
                              validator: (v) => v == null || v.length < 6
                                  ? 'Enter owner password'
                                  : null,
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              onPressed: busy ? null : _submit,
                              icon: busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(LucideIcons.shieldCheck, size: 17),
                              label: Text(
                                busy
                                    ? 'Verifying Owner...'
                                    : 'Enter Super Admin Command Center',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: () => Navigator.of(context)
                                  .pushReplacementNamed(AppRoutes.login),
                              icon: const Icon(LucideIcons.arrowLeft, size: 15),
                              label: const Text('Back to Standard Portal Login'),
                            ),
                          ],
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
