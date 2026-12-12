import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';
import 'package:frontend/patient/providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  final String? initialRole;
  const LoginScreen({super.key, this.initialRole});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  String _selectedRole = 'patient';
  bool _obscure = true;
  bool _showDemoPanel = false;
  bool _demoBusy = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    final candidate = widget.initialRole ??
        (kIsWeb ? _extractQueryRole() : null);
    if (candidate == 'patient' ||
        candidate == 'family' ||
        candidate == 'doctor' ||
        candidate == 'nurse' ||
        candidate == 'admin') {
      _selectedRole = candidate!;
    }
  }

  String? _extractQueryRole() {
    final direct = Uri.base.queryParameters['role'];
    if (direct != null && direct.isNotEmpty) return direct.toLowerCase();
    final frag = Uri.base.fragment;
    final qIdx = frag.indexOf('?');
    if (qIdx >= 0) {
      return Uri.splitQueryString(frag.substring(qIdx + 1))['role']?.toLowerCase();
    }
    return null;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _inlineError = null);

    final notifier = ref.read(authProvider.notifier);
    await notifier.loginWithRole(
      email: _emailCtrl.text.trim(),
      password: _passwordCtrl.text,
      role: _selectedRole,
    );

    final state = ref.read(authProvider);
    if (!mounted) return;
    if (state.isAuthenticated) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.dashboard,
        (_) => false,
      );
    } else {
      final msg = state.error ?? 'Invalid credentials or unable to sign in';
      setState(() => _inlineError = msg);
      ConsultToast.show(context, msg, isError: true);
    }
  }

  Future<void> _demoQuickLogin(String role, String email) async {
    setState(() {
      _selectedRole = role;
      _emailCtrl.text = email;
      _passwordCtrl.text = 'DemoPass@123';
      _demoBusy = true;
      _inlineError = null;
    });
    try {
      await CareLoopApiService().setupDemoEnvironment();
      await _submit();
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        setState(() => _inlineError = msg);
        ConsultToast.show(context, msg, isError: true);
      }
    } finally {
      if (mounted) setState(() => _demoBusy = false);
    }
  }

  Widget _demoChip(String role, String label, String email) {
    return ActionChip(
      backgroundColor: AppColors.bgSurface,
      side: const BorderSide(color: AppColors.borderStrong),
      label: Text(
        label,
        style: GoogleFonts.manrope(
          color: AppColors.textPrimary,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: _demoBusy ? null : () => _demoQuickLogin(role, email),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authProvider);
    final busy = state.isLoading || _demoBusy;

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
                    // Deep Navy Clinical Top Strip
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                      decoration: const BoxDecoration(
                        color: AppColors.navBackground,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(AppSpacing.radiusLg - 1),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: AppColors.navSurface,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd,
                              ),
                              border: Border.all(color: AppColors.navBorder),
                            ),
                            child: const Icon(
                              LucideIcons.shieldCheck,
                              size: 20,
                              color: Color(0xFF5EEAD4),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Sign in to ConsultOne AI',
                                  style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Select your role to continue',
                                  style: GoogleFonts.manrope(
                                    color: AppColors.navTextMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Form Body
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AppColors.bgSurfaceElevated,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                                border:
                                    Border.all(color: AppColors.borderSubtle),
                              ),
                              child: Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  _roleOption('patient', 'Patient'),
                                  _roleOption('family', 'Family'),
                                  _roleOption('doctor', 'Doctor'),
                                  _roleOption('nurse', 'Nurse'),
                                  _roleOption('admin', 'Admin'),
                                ],
                              ),
                            ),
                            if (_inlineError != null) ...[
                              const SizedBox(height: 14),
                              ConsultInlineAlert(
                                title: 'Authentication failed',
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
                                labelText: 'Email Address',
                                prefixIcon: Icon(LucideIcons.mail, size: 17),
                              ),
                              validator: (v) => v == null || !v.contains('@')
                                  ? 'Enter a valid email'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordCtrl,
                              obscureText: _obscure,
                              style:
                                  const TextStyle(color: AppColors.textPrimary),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon:
                                    const Icon(LucideIcons.lock, size: 17),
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
                                  ? 'Password must be at least 6 characters'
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
                                  : const Icon(LucideIcons.logIn, size: 17),
                              label: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 3),
                                child: Text(
                                  busy ? 'Signing In...' : 'Sign In',
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (_selectedRole == 'admin')
                              Text(
                                'Hospital Administrator accounts are provisioned by Hospital IT.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.manrope(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              )
                            else if (_selectedRole == 'family')
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextButton.icon(
                                    onPressed: () => Navigator.of(context)
                                        .pushNamed(AppRoutes.familyInvite),
                                    icon: const Icon(LucideIcons.link2, size: 15),
                                    label: Text(
                                      'New Family Member? Accept Invite Link / Code',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.manrope(
                                        color: AppColors.brandPrimary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.of(context)
                                        .pushNamed(AppRoutes.start),
                                    child: Text(
                                      'Create another role (Patient / Doctor / Nurse)',
                                      style: GoogleFonts.manrope(
                                        color: AppColors.textMuted,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextButton(
                                    onPressed: () => Navigator.of(context)
                                        .pushNamed(AppRoutes.start),
                                    child: Text(
                                      "Don't have an account? Create one (All Roles)",
                                      style: GoogleFonts.manrope(
                                        color: AppColors.textSecondary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => Navigator.of(context)
                                        .pushNamed(AppRoutes.familyInvite),
                                    icon: const Icon(LucideIcons.users, size: 14),
                                    label: Text(
                                      'Register as Family Member with Invite Code',
                                      style: GoogleFonts.manrope(
                                        color: AppColors.brandPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            const SizedBox(height: 4),
                            TextButton.icon(
                              onPressed: () => setState(
                                  () => _showDemoPanel = !_showDemoPanel),
                              icon: const Icon(
                                LucideIcons.flaskConical,
                                size: 14,
                                color: AppColors.statusWarning,
                              ),
                              label: Text(
                                _showDemoPanel
                                    ? 'Hide Judge Demo Mode'
                                    : 'Presentation / Demo Mode (Isolated Accounts)',
                                style: GoogleFonts.manrope(
                                  color: AppColors.statusWarning,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (_showDemoPanel)
                              Container(
                                margin: const EdgeInsets.only(top: 8),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.statusWarningSoft
                                      .withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusMd,
                                  ),
                                  border: Border.all(
                                    color: AppColors.statusWarning
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Isolated Demo Mode (Fictional Data • Short SLA)',
                                      style: GoogleFonts.manrope(
                                        color: AppColors.statusWarning,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                        children: [
                                          _demoChip('patient', 'Demo Patient',
                                              'demo.patient@consultone.demo'),
                                          _demoChip('family', 'Demo Family',
                                              'demo.family@consultone.demo'),
                                          _demoChip('nurse', 'Demo Nurse',
                                              'demo.nurse@consultone.demo'),
                                          _demoChip('doctor', 'Demo Doctor',
                                              'demo.doctor@consultone.demo'),
                                          _demoChip('admin', 'Demo Admin',
                                              'demo.admin@consultone.demo'),
                                        ],
                                    ),
                                  ],
                                ),
                              ),
                            if (kIsWeb) ...[
                              const SizedBox(height: 8),
                              TextButton.icon(
                                onPressed: () => launchUrl(
                                  Uri.parse('/'),
                                  webOnlyWindowName: '_self',
                                ),
                                icon: const Icon(
                                  LucideIcons.arrowLeft,
                                  size: 14,
                                  color: AppColors.textMuted,
                                ),
                                label: Text(
                                  'Back to ConsultOne Overview',
                                  style: GoogleFonts.manrope(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            TextButton.icon(
                              onPressed: () => Navigator.of(context)
                                  .pushNamed(AppRoutes.superAdminLogin),
                              icon: const Icon(
                                LucideIcons.crown,
                                size: 13,
                                color: AppColors.textMuted,
                              ),
                              label: Text(
                                'Platform Owner Portal (/super-admin)',
                                style: GoogleFonts.manrope(
                                  color: AppColors.textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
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

  Widget _roleOption(String role, String label) {
    final active = _selectedRole == role;
    return InkWell(
      onTap: () => setState(() {
        _selectedRole = role;
        _inlineError = null;
      }),
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.navBackground : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        child: Text(
          label,
          style: GoogleFonts.manrope(
            color: active ? Colors.white : AppColors.textSecondary,
            fontSize: 12.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
