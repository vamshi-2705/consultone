import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/doctor/auth/doctor_signUp.dart';
import 'package:frontend/nurse/nurse_signup.dart';
import 'package:frontend/patient/screens/patient_signup.dart';

class StartPage extends StatelessWidget {
  const StartPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 860;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(wide ? 32 : 20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 980 : 460),
                  child: wide
                      ? IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 6, child: _buildCommandHero()),
                              const SizedBox(width: 24),
                              Expanded(
                                flex: 5,
                                child: _buildAccessCard(context),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildCompactHeader(),
                            const SizedBox(height: 16),
                            _buildAccessCard(context),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCompactHeader() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.navBackground,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(
              'assets/images/logo.png',
              height: 46,
              width: 46,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                height: 46,
                width: 46,
                color: AppColors.accentTeal,
                child: const Icon(
                  LucideIcons.activity,
                  size: 24,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ConsultOne AI',
                  style: GoogleFonts.poppins(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'Clinical Operations Command Center',
                  style: GoogleFonts.manrope(
                    fontSize: 12.5,
                    color: const Color(0xFF5EEAD4),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommandHero() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: AppColors.navBackground,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.navBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/images/logo.png',
                      height: 44,
                      width: 44,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 44,
                        width: 44,
                        color: AppColors.accentTeal,
                        child: const Icon(
                          LucideIcons.activity,
                          size: 22,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ConsultOne AI',
                        style: GoogleFonts.poppins(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'CLINICAL OPERATIONS COMMAND CENTER',
                        style: GoogleFonts.manrope(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: const Color(0xFF5EEAD4),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 26),
              Text(
                'Coordinated Care From Arrival to Recovery',
                style: GoogleFonts.poppins(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: Colors.white,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'One shared clinical workspace uniting Patient care journeys, Nurse ER triage, Doctor handoffs, and Hospital Operations telemetry.',
                style: GoogleFonts.manrope(
                  fontSize: 13.5,
                  height: 1.5,
                  color: const Color(0xFFCBD5E1),
                ),
              ),
              const SizedBox(height: 24),
              _heroFeatureRow(
                LucideIcons.gitBranch,
                'CareLoop Orchestration',
                'Rule-driven nurse tasks, SLA deadlines, and automated escalations.',
              ),
              const SizedBox(height: 12),
              _heroFeatureRow(
                LucideIcons.shieldCheck,
                'Consent-Governed Timeline',
                'Role-isolated access across records, ER check-ins, and AI briefs.',
              ),
              const SizedBox(height: 12),
              _heroFeatureRow(
                LucideIcons.heartPulse,
                '5 Role Workspaces',
                'Dedicated care portals for Patients, Family, Nurses, Doctors, and Admins.',
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.navSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.navBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.lock,
                  size: 14,
                  color: Color(0xFF5EEAD4),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Protected clinical portal with full audit logging',
                    style: GoogleFonts.manrope(
                      fontSize: 11.5,
                      color: const Color(0xFFCBD5E1),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
        ],
      ),
    );
  }

  Widget _heroFeatureRow(IconData icon, String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: AppColors.navSurface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            border: Border.all(color: AppColors.navBorder),
          ),
          child: Icon(icon, size: 15, color: const Color(0xFF5EEAD4)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.manrope(
                  fontSize: 12,
                  color: AppColors.navTextMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccessCard(BuildContext context) {
    return ConsultCard(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.accentTeal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: const Icon(
                  LucideIcons.stethoscope,
                  size: 20,
                  color: AppColors.brandPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome to ConsultOne',
                      style: GoogleFonts.poppins(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Access your clinical workspace or register a new account',
                      style: GoogleFonts.manrope(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            icon: const Icon(LucideIcons.logIn, size: 17),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 3),
              child: Text('Sign In'),
            ),
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.login),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(LucideIcons.userPlus, size: 17),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 3),
              child: Text('Create Account'),
            ),
            onPressed: () => _showRolePicker(context),
          ),
          const SizedBox(height: 22),
          const Divider(color: AppColors.borderSubtle),
          const SizedBox(height: 14),
          Text(
            'SUPPORTED PORTALS',
            style: GoogleFonts.manrope(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              ConsultStatusBadge(label: 'Patient', color: AppColors.brandPrimary),
              ConsultStatusBadge(label: 'Family', color: AppColors.statusSuccess),
              ConsultStatusBadge(label: 'Nurse', color: AppColors.statusInfo),
              ConsultStatusBadge(label: 'Doctor', color: AppColors.brandNavy),
              ConsultStatusBadge(label: 'Admin', color: AppColors.statusWarning),
            ],
          ),
        ],
      ),
    );
  }

  void _showRolePicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Choose account role',
                        style: GoogleFonts.poppins(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(LucideIcons.x, size: 18),
                      tooltip: 'Close',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _roleTile(
                  ctx,
                  icon: LucideIcons.user,
                  title: 'Patient Account',
                  subtitle:
                      'Consultations, ER check-in, health timeline & family care',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PatientSignupScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _roleTile(
                  ctx,
                  icon: LucideIcons.stethoscope,
                  title: 'Doctor Account',
                  subtitle:
                      'Manage patient cases, AI copilot & clinical escalations',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DoctorSignupScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _roleTile(
                  ctx,
                  icon: LucideIcons.heartPulse,
                  title: 'Nurse Account',
                  subtitle:
                      'ER queue triage, family care desk & post-discharge monitor',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const NurseSignupScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _roleTile(
                  ctx,
                  icon: LucideIcons.users,
                  title: 'Family Member Account',
                  subtitle:
                      'Accept a patient invitation link or code to join care',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).pushNamed(AppRoutes.familyInvite);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _roleTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ConsultCard(
      backgroundColor: AppColors.bgInput,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.accentTeal.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Icon(icon, size: 20, color: AppColors.brandPrimary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.manrope(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            LucideIcons.chevronRight,
            size: 16,
            color: AppColors.textMuted,
          ),
        ],
      ),
    );
  }
}
