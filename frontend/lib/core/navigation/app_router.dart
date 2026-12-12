import 'package:flutter/material.dart';
import 'package:frontend/consultAi/consultAi.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/navigation/consultone_shell.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/doctor/docHistory/docHistory.dart';
import 'package:frontend/doctor/doctorHome/doctorhome.dart';
import 'package:frontend/doctor/doctorProfile/profile.dart';
import 'package:frontend/doctor/help/help_support.dart';
import 'package:frontend/features/ai_assistant/ai_healthcare_assistant_screen.dart';
import 'package:frontend/features/careloop/careloop_ops_screen.dart';
import 'package:frontend/features/careloop/hospital_admin_dashboard_screen.dart';
import 'package:frontend/features/careloop/patient_consent_hub_screen.dart';
import 'package:frontend/features/er_monitoring/er_checkin_screen.dart';
import 'package:frontend/features/er_monitoring/nurse_er_dashboard_screen.dart';
import 'package:frontend/features/care_coordination/doctor_handoff_inbox_screen.dart';
import 'package:frontend/features/care_coordination/nurse_care_workspace_screen.dart';
import 'package:frontend/features/care_coordination/patient_records_screen.dart';
import 'package:frontend/features/care_coordination/private_nurse_chat_screen.dart';
import 'package:frontend/features/family_care/family_care_hub_screen.dart';
import 'package:frontend/features/family_care/family_dashboard_screen.dart';
import 'package:frontend/features/family_care/family_invite_accept_screen.dart';
import 'package:frontend/features/family_care/nurse_family_desk_screen.dart';
import 'package:frontend/features/super_admin/super_admin_login_screen.dart';
import 'package:frontend/features/super_admin/super_admin_portal_screen.dart';
import 'package:frontend/features/health_intelligence/patient_health_hub_screen.dart';
import 'package:frontend/features/post_discharge/post_discharge_screen.dart';
import 'package:frontend/nurse/nurse_home.dart';
import 'package:frontend/patient/help/help_support.dart';
import 'package:frontend/patient/patienthome.dart';
import 'package:frontend/patient/profile/patient_profile.dart';
import 'package:frontend/patient/screens/ai_call_screen.dart';
import 'package:frontend/patient/screens/bmi_calculator.dart';
import 'package:frontend/patient/screens/login_screen.dart';
import 'package:frontend/patient/screens/patientHistory.dart';
import 'package:frontend/patient/services/tokenstorage.dart';
import 'package:frontend/reportAnalyzer/report_analyzer.dart';
import 'package:frontend/start_page.dart';

class AppRouter {
  AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final rawName = settings.name ?? AppRoutes.start;
    final parsed = Uri.tryParse(rawName);
    final name = (parsed?.path.isNotEmpty ?? false) ? parsed!.path : rawName;
    final roleParam = parsed?.queryParameters['role'];

    if (name == AppRoutes.start) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => const StartPage(),
      );
    }
    if (name == AppRoutes.login) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => LoginScreen(initialRole: roleParam),
      );
    }
    if (name == AppRoutes.superAdminLogin) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => const SuperAdminLoginScreen(),
      );
    }
    if (name == AppRoutes.familyInvite) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => FamilyInviteAcceptScreen(
          initialToken: parsed?.queryParameters['token'],
          initialCode: parsed?.queryParameters['code'],
        ),
      );
    }

    return MaterialPageRoute(
      settings: settings,
      builder: (_) => _RoleGuardedPage(routeName: name),
    );
  }
}

class _RoleGuardedPage extends StatefulWidget {
  final String routeName;

  const _RoleGuardedPage({required this.routeName});

  @override
  State<_RoleGuardedPage> createState() => _RoleGuardedPageState();
}

class _RoleGuardedPageState extends State<_RoleGuardedPage> {
  String? _role;
  bool _authenticated = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    _resolveSession();
  }

  Future<void> _resolveSession() async {
    final token = await TokenStorage.getToken();
    final role = await TokenStorage.getUserRole();
    if (!mounted) return;
    setState(() {
      _authenticated = token != null && token.isNotEmpty;
      _role = (role == 'super_admin' ||
              role == 'doctor' ||
              role == 'nurse' ||
              role == 'admin' ||
              role == 'family')
          ? role
          : 'patient';
      _checked = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) {
      return const Scaffold(
        backgroundColor: AppColors.bgPrimary,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.accentTeal),
        ),
      );
    }

    if (!_authenticated) {
      if (widget.routeName.startsWith(AppRoutes.superAdmin)) {
        return const SuperAdminLoginScreen();
      }
      return const StartPage();
    }

    final role = _role ?? 'patient';
    final requested = widget.routeName;
    final defaultHome =
        role == 'super_admin' ? AppRoutes.superAdmin : AppRoutes.dashboard;
    final effectiveRoute =
        NavConfig.isRouteAllowedForRole(requested, role)
            ? requested
            : defaultHome;

    if (effectiveRoute == AppRoutes.superAdmin) {
      return const SuperAdminPortalScreen(initialSection: 0);
    }
    if (effectiveRoute == AppRoutes.superAdminUsers) {
      return const SuperAdminPortalScreen(initialSection: 1);
    }
    if (effectiveRoute == AppRoutes.superAdminHospitals) {
      return const SuperAdminPortalScreen(initialSection: 2);
    }
    if (effectiveRoute == AppRoutes.superAdminAssignments) {
      return const SuperAdminPortalScreen(initialSection: 3);
    }
    if (effectiveRoute == AppRoutes.superAdminAiAgents) {
      return const SuperAdminPortalScreen(initialSection: 4);
    }
    if (effectiveRoute == AppRoutes.superAdminOperations) {
      return const SuperAdminPortalScreen(initialSection: 5);
    }
    if (effectiveRoute == AppRoutes.superAdminAudit) {
      return const SuperAdminPortalScreen(initialSection: 6);
    }
    if (effectiveRoute == AppRoutes.superAdminSettings) {
      return const SuperAdminPortalScreen(initialSection: 7);
    }

    if (effectiveRoute == AppRoutes.dashboard) {
      if (role == 'super_admin') return const SuperAdminPortalScreen(initialSection: 0);
      if (role == 'doctor') return const DoctorHome();
      if (role == 'nurse') return const NurseHome();
      if (role == 'admin') return const HospitalAdminDashboardScreen();
      if (role == 'family') return const FamilyDashboardScreen();
      return const PatientHome();
    }

    return ConsultOneShell(
      activeRoute: effectiveRoute,
      role: role,
      pageTitle: _titleForRoute(effectiveRoute, role),
      child: _bodyForRoute(effectiveRoute, role),
    );
  }

  String _titleForRoute(String route, String role) {
    switch (route) {
      case AppRoutes.erCheckin:
        return 'QR & ER Check-In';
      case AppRoutes.erDashboard:
        return role == 'doctor' ? 'ER Escalations & Queue' : 'ER Monitoring';
      case AppRoutes.healthIntelligence:
        return 'Health Intelligence';
      case AppRoutes.reportAnalyzer:
        return 'AI Report Analyzer';
      case AppRoutes.voiceAssistant:
        return 'Voice AI Assistant';
      case AppRoutes.doctorCopilot:
        return 'Clinical AI Copilot';
      case AppRoutes.consultAi:
        return 'ConsultAI Chat';
      case AppRoutes.familyCare:
        return 'Family Care';
      case AppRoutes.patientCareChat:
        return 'Assigned Nurse Chat';
      case AppRoutes.patientRecords:
        return 'Patient Records';
      case AppRoutes.nurseCareWorkspace:
        return 'Assigned Care & Records';
      case AppRoutes.doctorHandoffsInbox:
        return 'Nurse Handoff Inbox';
      case AppRoutes.familyCareDesk:
        return 'Family Care Desk';
      case AppRoutes.postDischarge:
        return 'Post-Discharge Monitor';
      case AppRoutes.careloopOps:
        return 'CareLoop Tasks & SLA';
      case AppRoutes.clinicalHandoff:
        return 'AI Clinical Handoff';
      case AppRoutes.consentPrivacy:
        return 'Consent & Privacy';
      case AppRoutes.doctorVerification:
        return 'Doctor Verification';
      case AppRoutes.auditLogs:
        return 'Privacy Audit Trail';
      case AppRoutes.history:
        return role == 'doctor' ? 'Case History' : 'Consultation History';
      case AppRoutes.bmi:
        return 'BMI Calculator';
      case AppRoutes.aiCall:
        return 'AI Voice Call';
      case AppRoutes.profile:
        return 'Profile';
      case AppRoutes.support:
        return 'Help & Support';
      default:
        return 'Dashboard';
    }
  }

  Widget _bodyForRoute(String route, String role) {
    switch (route) {
      case AppRoutes.erCheckin:
        return const ErCheckinScreen(embedded: true);
      case AppRoutes.erDashboard:
        return NurseErDashboardScreen(
          isDoctor: role == 'doctor',
          embedded: true,
        );
      case AppRoutes.healthIntelligence:
        return PatientHealthHubScreen(
          isStaffView: role != 'patient',
          embedded: true,
        );
      case AppRoutes.reportAnalyzer:
        return const ReportAnalyzer(embedded: true);
      case AppRoutes.voiceAssistant:
        return const AiHealthcareAssistantScreen(
          isDoctor: false,
          embedded: true,
        );
      case AppRoutes.doctorCopilot:
        return const AiHealthcareAssistantScreen(
          isDoctor: true,
          embedded: true,
        );
      case AppRoutes.consultAi:
        return const ConsultAi(embedded: true);
      case AppRoutes.familyCare:
        return const FamilyCareHubScreen(embedded: true);
      case AppRoutes.patientCareChat:
        return const PrivateNurseChatScreen(embedded: true);
      case AppRoutes.patientRecords:
        return const PatientRecordsScreen(embedded: true);
      case AppRoutes.nurseCareWorkspace:
        return const NurseCareWorkspaceScreen(embedded: true);
      case AppRoutes.doctorHandoffsInbox:
        return const DoctorHandoffInboxScreen(embedded: true);
      case AppRoutes.familyCareDesk:
        return const NurseFamilyDeskScreen(embedded: true);
      case AppRoutes.postDischarge:
        return PostDischargeScreen(
          isStaffView: role != 'patient',
          embedded: true,
        );
      case AppRoutes.careloopOps:
        return CareLoopOpsScreen(
          embedded: true,
          initialTab: 0,
          canApproveRules: role == 'doctor' || role == 'admin',
        );
      case AppRoutes.clinicalHandoff:
        return CareLoopOpsScreen(
          embedded: true,
          initialTab: 2,
          canApproveRules: role == 'doctor' || role == 'admin',
        );
      case AppRoutes.consentPrivacy:
        return const PatientConsentHubScreen(embedded: true);
      case AppRoutes.doctorVerification:
        return const HospitalAdminDashboardScreen(
          embedded: true,
          initialSection: 1,
        );
      case AppRoutes.auditLogs:
        return const HospitalAdminDashboardScreen(
          embedded: true,
          initialSection: 2,
        );
      case AppRoutes.history:
        return role == 'doctor'
            ? const Dochistory(embedded: true)
            : const PatientHistory(embedded: true);
      case AppRoutes.bmi:
        return const BMICalculator(embedded: true);
      case AppRoutes.aiCall:
        return const AICallScreen(embedded: true);
      case AppRoutes.profile:
        return role == 'doctor'
            ? const DoctorProfileScreen(embedded: true)
            : const PatientProfileScreen(embedded: true);
      case AppRoutes.support:
        return role == 'doctor'
            ? const DoctorHelpSupport(embedded: true)
            : const PatientHelpSupport(embedded: true);
      default:
        return const PatientHome();
    }
  }
}
