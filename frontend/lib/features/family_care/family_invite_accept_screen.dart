import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/family_care/family_care_api_service.dart';
import 'package:frontend/patient/providers/auth_provider.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class FamilyInviteAcceptScreen extends ConsumerStatefulWidget {
  final String? initialToken;
  final String? initialCode;

  const FamilyInviteAcceptScreen({
    super.key,
    this.initialToken,
    this.initialCode,
  });

  @override
  ConsumerState<FamilyInviteAcceptScreen> createState() =>
      _FamilyInviteAcceptScreenState();
}

class _FamilyInviteAcceptScreenState
    extends ConsumerState<FamilyInviteAcceptScreen> {
  final FamilyCareApiService _api = FamilyCareApiService();
  final _tokenCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _validating = false;
  bool _submitting = false;
  bool _obscure = true;
  bool _existingAccountMode = false;
  String? _error;
  Map<String, dynamic>? _invite;
  String? _resolvedToken;
  String? _resolvedCode;

  @override
  void initState() {
    super.initState();
    String? token = widget.initialToken;
    String? code = widget.initialCode;
    if (kIsWeb) {
      token ??= _extractQueryParam('token');
      code ??= _extractQueryParam('code');
    }
    if (token != null && token.isNotEmpty) {
      _resolvedToken = _extractTokenFromInput(token);
      _tokenCtrl.text = _resolvedToken!;
      _validateNow(token: _resolvedToken);
    } else if (code != null && code.isNotEmpty) {
      _resolvedCode = code.trim().toUpperCase();
      _tokenCtrl.text = _resolvedCode!;
      _validateNow(code: _resolvedCode);
    }
  }

  String? _extractQueryParam(String key) {
    final direct = Uri.base.queryParameters[key];
    if (direct != null && direct.isNotEmpty) return direct;
    final frag = Uri.base.fragment;
    final idx = frag.indexOf('?');
    if (idx >= 0) {
      return Uri.splitQueryString(frag.substring(idx + 1))[key];
    }
    return null;
  }

  String _extractTokenFromInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.contains('token=')) {
      final parsed = Uri.tryParse(trimmed);
      final q = parsed?.queryParameters['token'];
      if (q != null && q.isNotEmpty) return q;
      final fragIdx = trimmed.indexOf('token=');
      if (fragIdx >= 0) {
        return trimmed.substring(fragIdx + 6).split('&').first.trim();
      }
    }
    return trimmed;
  }

  Future<void> _validateNow({String? token, String? code}) async {
    final input = _extractTokenFromInput(_tokenCtrl.text);
    final useCode = code ??
        ((token == null && input.toUpperCase().startsWith('FAM-'))
            ? input.toUpperCase()
            : null);
    final useToken = token ?? (useCode == null ? input : null);
    if ((useToken == null || useToken.isEmpty) &&
        (useCode == null || useCode.isEmpty)) {
      setState(() => _error = 'Paste your invitation link, token, or FAM code.');
      return;
    }

    setState(() {
      _validating = true;
      _error = null;
      _invite = null;
    });

    try {
      final res = await _api.validateInvite(token: useToken, code: useCode);
      final inv = res['invite'] as Map<String, dynamic>?;
      if (!mounted) return;
      setState(() {
        _invite = inv;
        _resolvedToken = useToken;
        _resolvedCode = useCode ?? inv?['inviteCode']?.toString();
        _nameCtrl.text = inv?['caregiverName']?.toString() ?? '';
        _emailCtrl.text = inv?['caregiverEmail']?.toString() ?? '';
        _existingAccountMode = inv?['accountExists'] == true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _validating = false);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      if (_existingAccountMode) {
        final loginRes = await _api.loginFamily(
          email: _emailCtrl.text.trim().toLowerCase(),
          password: _passwordCtrl.text,
        );
        final jwt = loginRes['token']?.toString() ?? '';
        if (jwt.isEmpty) {
          throw Exception('Unable to sign in with these family credentials');
        }
        await TokenStorage.clearAll();
        await TokenStorage.saveToken(jwt);
        await TokenStorage.saveUserRole('family');
        await TokenStorage.saveIsDemo(loginRes['isDemo'] == true);

        if (_resolvedToken != null && _resolvedToken!.isNotEmpty) {
          await _api.acceptInviteByToken(_resolvedToken!);
        } else if (_resolvedCode != null && _resolvedCode!.isNotEmpty) {
          await _api.acceptInvite(_resolvedCode!);
        }
      } else {
        final regRes = await _api.registerFromInvite(
          token: _resolvedToken,
          inviteCode: _resolvedCode,
          email: _emailCtrl.text.trim().toLowerCase(),
          name: _nameCtrl.text.trim(),
          phoneNo: _phoneCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
        final jwt = regRes['token']?.toString() ?? '';
        if (jwt.isEmpty) {
          throw Exception('Registration did not return a session token');
        }
        await TokenStorage.clearAll();
        await TokenStorage.saveToken(jwt);
        await TokenStorage.saveUserRole('family');
        await TokenStorage.saveIsDemo(regRes['isDemo'] == true);
      }

      await ref.read(authProvider.notifier).checkAuthStatus();
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.dashboard,
        (_) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scopes = List<String>.from(_invite?['scopes'] ?? const []);
    final expiresAt = _invite?['expiresAt']?.toString();

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: ConsultCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                      decoration: const BoxDecoration(
                        color: AppColors.navBackground,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(AppSpacing.radiusLg),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.accentTeal.withValues(alpha: 0.18),
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusMd),
                              border: Border.all(
                                color: AppColors.accentTeal.withValues(alpha: 0.45),
                              ),
                            ),
                            child: const Icon(
                              LucideIcons.users,
                              color: Color(0xFF5EEAD4),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Family Care Invitation',
                                  style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Create your own private Family Portal account',
                                  style: GoogleFonts.manrope(
                                    color: const Color(0xFF94A3B8),
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Invitation Link / Token',
                            style: GoogleFonts.manrope(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (_invite == null) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.bgInput,
                                borderRadius:
                                    BorderRadius.circular(AppSpacing.radiusMd),
                                border:
                                    Border.all(color: AppColors.borderSubtle),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    LucideIcons.info,
                                    size: 16,
                                    color: AppColors.brandPrimary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Family accounts require a patient consent invite. Ask the patient to invite your email from their Family Care Hub and share the invite link or FAM code.',
                                      style: GoogleFonts.manrope(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _tokenCtrl,
                                  style: const TextStyle(color: AppColors.textPrimary),
                                  decoration: const InputDecoration(
                                    hintText: 'Paste invite link, token, or FAM-XXXXXX',
                                    prefixIcon: Icon(LucideIcons.link2, size: 17),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: _validating ? null : () => _validateNow(),
                                child: _validating
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text('Verify'),
                              ),
                            ],
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            ConsultInlineAlert(
                              title: 'Invitation Notice',
                              message: _error!,
                              severity: ConsultAlertSeverity.error,
                            ),
                          ],
                          if (_invite != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.statusSuccessSoft,
                                borderRadius:
                                    BorderRadius.circular(AppSpacing.radiusMd),
                                border: Border.all(
                                  color: AppColors.statusSuccess.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        LucideIcons.shieldCheck,
                                        size: 16,
                                        color: AppColors.statusSuccess,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Invited by ${_invite!['patientName']} (${_invite!['relation']})',
                                          style: GoogleFonts.poppins(
                                            color: AppColors.textPrimary,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (expiresAt != null && expiresAt.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Time-limited invite expires: ${expiresAt.split('T').first}',
                                      style: GoogleFonts.manrope(
                                        color: AppColors.textSecondary,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                  if (scopes.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: scopes
                                          .map(
                                            (s) => ConsultStatusBadge(
                                              label: s.replaceAll('_', ' ').toUpperCase(),
                                              color: AppColors.brandPrimary,
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: false,
                                  label: Text('New Family Account'),
                                ),
                                ButtonSegment(
                                  value: true,
                                  label: Text('Existing Account'),
                                ),
                              ],
                              selected: {_existingAccountMode},
                              onSelectionChanged: (s) {
                                setState(() => _existingAccountMode = s.first);
                              },
                            ),
                            const SizedBox(height: 16),
                            Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (!_existingAccountMode) ...[
                                    TextFormField(
                                      controller: _nameCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Your Full Name',
                                        prefixIcon: Icon(LucideIcons.user, size: 17),
                                      ),
                                      validator: (v) =>
                                          v == null || v.trim().isEmpty
                                              ? 'Enter your name'
                                              : null,
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  TextFormField(
                                    controller: _emailCtrl,
                                    readOnly:
                                        (_invite?['caregiverEmail']?.toString() ?? '')
                                            .isNotEmpty,
                                    decoration: const InputDecoration(
                                      labelText: 'Your Invited Email Address',
                                      prefixIcon: Icon(LucideIcons.mail, size: 17),
                                    ),
                                    validator: (v) => v == null || !v.contains('@')
                                        ? 'Enter a valid email'
                                        : null,
                                  ),
                                  if (!_existingAccountMode) ...[
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      controller: _phoneCtrl,
                                      keyboardType: TextInputType.phone,
                                      decoration: const InputDecoration(
                                        labelText: 'Phone Number (Optional)',
                                        prefixIcon:
                                            Icon(LucideIcons.phone, size: 17),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _passwordCtrl,
                                    obscureText: _obscure,
                                    decoration: InputDecoration(
                                      labelText: _existingAccountMode
                                          ? 'Your Family Account Password'
                                          : 'Create Password (min 6 characters)',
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
                                    validator: (v) => v == null || v.length < 6
                                        ? 'Password must be at least 6 characters'
                                        : null,
                                  ),
                                  if (!_existingAccountMode) ...[
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      controller: _confirmCtrl,
                                      obscureText: _obscure,
                                      decoration: const InputDecoration(
                                        labelText: 'Confirm Password',
                                        prefixIcon:
                                            Icon(LucideIcons.lock, size: 17),
                                      ),
                                      validator: (v) => v != _passwordCtrl.text
                                          ? 'Passwords do not match'
                                          : null,
                                    ),
                                  ],
                                  const SizedBox(height: 18),
                                  ElevatedButton.icon(
                                    onPressed: _submitting ? null : _submit,
                                    icon: _submitting
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            LucideIcons.checkCircle2,
                                            size: 17,
                                          ),
                                    label: Text(
                                      _existingAccountMode
                                          ? 'Sign In & Accept Access'
                                          : 'Register & Open Family Portal',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              TextButton.icon(
                                onPressed: () => Navigator.of(context)
                                    .pushReplacementNamed(
                                        '${AppRoutes.login}?role=family'),
                                icon:
                                    const Icon(LucideIcons.arrowLeft, size: 15),
                                label: const Text('Back to Family Login'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.of(context)
                                    .pushReplacementNamed(AppRoutes.start),
                                child: Text(
                                  'Choose Another Role',
                                  style: GoogleFonts.manrope(
                                    color: AppColors.textMuted,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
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
