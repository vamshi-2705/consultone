import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/consultAi/consultAi.dart';
import 'package:frontend/core/navigation/app_router.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/navigation/consultone_shell.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/doctor/doctorHome/doctorhome.dart';
import 'package:frontend/doctor/auth/doctor_signUp.dart';
import 'package:frontend/doctor/docHistory/docHistory.dart';
import 'package:frontend/doctor/doctorProfile/profile.dart';
import 'package:frontend/doctor/doctorResponse/docChat.dart';
import 'package:frontend/features/ai_assistant/ai_healthcare_assistant_screen.dart';
import 'package:frontend/features/care_coordination/doctor_handoff_inbox_screen.dart';
import 'package:frontend/features/care_coordination/nurse_care_workspace_screen.dart';
import 'package:frontend/features/care_coordination/patient_records_screen.dart';
import 'package:frontend/features/care_coordination/private_nurse_chat_screen.dart';
import 'package:frontend/features/careloop/careloop_ops_screen.dart';
import 'package:frontend/features/careloop/hospital_admin_dashboard_screen.dart';
import 'package:frontend/features/careloop/patient_consent_hub_screen.dart';
import 'package:frontend/features/er_monitoring/er_checkin_screen.dart';
import 'package:frontend/features/er_monitoring/nurse_er_dashboard_screen.dart';
import 'package:frontend/features/family_care/family_care_hub_screen.dart';
import 'package:frontend/features/family_care/family_dashboard_screen.dart';
import 'package:frontend/features/family_care/family_invite_accept_screen.dart';
import 'package:frontend/features/family_care/nurse_family_desk_screen.dart';
import 'package:frontend/features/super_admin/super_admin_login_screen.dart';
import 'package:frontend/features/super_admin/super_admin_portal_screen.dart';
import 'package:frontend/features/health_intelligence/patient_health_hub_screen.dart';
import 'package:frontend/features/post_discharge/post_discharge_screen.dart';
import 'package:frontend/health_news/health_news_provider.dart';
import 'package:frontend/nurse/nurse_home.dart';
import 'package:frontend/nurse/nurse_signup.dart';
import 'package:frontend/patient/patienthome.dart';
import 'package:frontend/patient/profile/patient_profile.dart';
import 'package:frontend/patient/screens/bmi_calculator.dart';
import 'package:frontend/patient/screens/consultation_form_page.dart';
import 'package:frontend/patient/screens/login_screen.dart';
import 'package:frontend/patient/screens/patientHistory.dart';
import 'package:frontend/patient/screens/patient_consultation_chat_screen.dart';
import 'package:frontend/patient/screens/patient_signup.dart';
import 'package:frontend/reportAnalyzer/report_analyzer.dart';
import 'package:frontend/start_page.dart';

Widget _wrapTestApp(
  Widget child, {
  Key? appKey,
  Map<String, WidgetBuilder>? routes,
}) {
  return ProviderScope(
    overrides: [
      newsProvider.overrideWith((ref) async => const <Map<String, dynamic>>[]),
    ],
    child: MaterialApp(
      key: appKey,
      theme: AppTheme.buildDarkTheme(),
      home: child,
      routes: routes ?? const {},
    ),
  );
}

void main() {
  test('Role-based navigation rules enforce strict module boundaries', () {
    final patientRoutes =
        NavConfig.forRole('patient').expand((g) => g.items).map((i) => i.route).toSet();
    final doctorRoutes =
        NavConfig.forRole('doctor').expand((g) => g.items).map((i) => i.route).toSet();
    final nurseRoutes =
        NavConfig.forRole('nurse').expand((g) => g.items).map((i) => i.route).toSet();

    expect(patientRoutes.contains(AppRoutes.erCheckin), isTrue);
    expect(patientRoutes.contains(AppRoutes.familyCare), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.erDashboard, 'patient'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.doctorCopilot, 'patient'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.familyCareDesk, 'patient'), isFalse);

    expect(doctorRoutes.contains(AppRoutes.doctorCopilot), isTrue);
    expect(doctorRoutes.contains(AppRoutes.erDashboard), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.familyCare, 'doctor'), isFalse);

    expect(nurseRoutes.contains(AppRoutes.erDashboard), isTrue);
    expect(nurseRoutes.contains(AppRoutes.familyCareDesk), isTrue);
    expect(nurseRoutes.contains(AppRoutes.postDischarge), isTrue);
    expect(nurseRoutes.contains(AppRoutes.careloopOps), isTrue);
    expect(nurseRoutes.contains(AppRoutes.clinicalHandoff), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.erCheckin, 'nurse'), isFalse);

    final adminRoutes =
        NavConfig.forRole('admin').expand((g) => g.items).map((i) => i.route).toSet();
    expect(adminRoutes.contains(AppRoutes.doctorVerification), isTrue);
    expect(adminRoutes.contains(AppRoutes.auditLogs), isTrue);
    expect(adminRoutes.contains(AppRoutes.careloopOps), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.consentPrivacy, 'admin'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.doctorVerification, 'patient'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.doctorVerification, 'nurse'), isFalse);
    expect(patientRoutes.contains(AppRoutes.consentPrivacy), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.dashboard, 'family'), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.familyCare, 'family'), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.patientCareChat, 'family'), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.patientRecords, 'family'), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.patientCareChat, 'patient'), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.patientRecords, 'patient'), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.nurseCareWorkspace, 'nurse'), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.doctorHandoffsInbox, 'doctor'), isTrue);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.patientCareChat, 'admin'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.patientCareChat, 'doctor'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.doctorVerification, 'family'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.auditLogs, 'family'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.erDashboard, 'family'), isFalse);
    expect(NavConfig.isRouteAllowedForRole(AppRoutes.careloopOps, 'family'), isFalse);
  });

  testWidgets(
      'Desktop (1366x768 & 1920x1080) shows collapsible left sidebar without overflow',
      (WidgetTester tester) async {
    for (final size in [const Size(1366, 768), const Size(1920, 1080)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        _wrapTestApp(
          ConsultOneShell(
            activeRoute: AppRoutes.dashboard,
            role: 'patient',
            pageTitle: 'Dashboard',
            userName: 'Aarav',
            child: SingleChildScrollView(
              child: ConsultMaxWidthContainer(
                child: Column(
                  children: const [
                    ConsultPageHeader(
                      breadcrumbs: ['ConsultOne AI', 'Overview', 'Dashboard'],
                      title: 'Patient Dashboard',
                      subtitle: 'Responsive verification',
                    ),
                    SizedBox(height: 16),
                    ConsultStatCard(
                      label: 'Consultations',
                      value: '4',
                      icon: LucideIcons.stethoscope,
                    ),
                  ],
                ),
              ),
            ),
          ),
          appKey: ValueKey('desktop-${size.width}'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ConsultOne AI').first, findsOneWidget);
      expect(find.byIcon(LucideIcons.panelLeftClose), findsOneWidget);
      expect(find.byIcon(LucideIcons.menu), findsNothing);

      // Collapse sidebar and verify tooltip + expand toggle
      await tester.tap(find.byIcon(LucideIcons.panelLeftClose));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.panelLeftOpen), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'QR & ER Check-In',
        ),
        findsOneWidget,
      );
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'Mobile (360x800 & 430x932) & Tablet (768x1024) open drawer, navigate, and go back cleanly',
      (WidgetTester tester) async {
    for (final size in [
      const Size(360, 800),
      const Size(430, 932),
      const Size(768, 1024),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        _wrapTestApp(
          ConsultOneShell(
            activeRoute: AppRoutes.dashboard,
            role: 'nurse',
            pageTitle: 'Nurse Station',
            userName: 'Nurse Priya',
            child: const Center(child: Text('Nurse Body')),
          ),
          appKey: ValueKey('mobile-${size.width}'),
          routes: {
            AppRoutes.erDashboard: (ctx) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('ER Route Loaded'),
                  ),
                ),
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(LucideIcons.menu), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.menu));
      await tester.pumpAndSettle();

      expect(find.text('ER Monitoring & Alerts'), findsOneWidget);
      expect(find.text('Family Care Desk'), findsOneWidget);

      await tester.tap(find.text('ER Monitoring & Alerts'));
      await tester.pumpAndSettle();
      expect(find.text('ER Route Loaded'), findsOneWidget);

      // Verify back navigation returns cleanly to Nurse Dashboard
      await tester.tap(find.text('ER Route Loaded'));
      await tester.pumpAndSettle();
      expect(find.text('Nurse Body'), findsOneWidget);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'Redesigned Auth & Feature Pages render cleanly at 360x800, 768x1024, and 1920x1080 without overflow',
      (WidgetTester tester) async {
    final screens = <Widget>[
      const StartPage(),
      const LoginScreen(),
      const PatientSignupScreen(),
      const NurseSignupScreen(),
      const ConsultAi(embedded: true),
      const ReportAnalyzer(embedded: true),
      const ErCheckinScreen(embedded: true),
      const NurseErDashboardScreen(embedded: true),
      const PatientHealthHubScreen(embedded: true),
      const AiHealthcareAssistantScreen(embedded: true),
      const FamilyCareHubScreen(embedded: true),
      const FamilyInviteAcceptScreen(),
      const PrivateNurseChatScreen(embedded: true),
      const PatientRecordsScreen(embedded: true),
      const NurseCareWorkspaceScreen(embedded: true),
      const DoctorHandoffInboxScreen(embedded: true),
      const NurseFamilyDeskScreen(embedded: true),
      const PostDischargeScreen(embedded: true),
      const CareLoopOpsScreen(embedded: true),
      const PatientConsentHubScreen(embedded: true),
      const DoctorSignupScreen(),
      const BMICalculator(embedded: true),
      const PatientProfileScreen(embedded: true),
      const DoctorProfileScreen(embedded: true),
      const PatientHistory(embedded: true),
      const Dochistory(embedded: true),
      const DocResponseScreen(),
      const ConsultationFormPage(doctorId: 'test-doc-1'),
      const PatientConsultationChatScreen(
        consultationId: 'test-consult-1',
        isEmergency: false,
      ),
    ];

    for (final screen in screens) {
      for (final size in [
        const Size(360, 800),
        const Size(768, 1024),
        const Size(1920, 1080),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          _wrapTestApp(
            Scaffold(body: screen),
            appKey: ValueKey('${screen.runtimeType}-${size.width}'),
          ),
        );
        await tester.pump();
      }
    }

    // Unmount active timers cleanly before concluding test
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'Role Dashboards (Patient, Doctor, Nurse) render cleanly across Mobile, Tablet, and Desktop',
      (WidgetTester tester) async {
    final dashboards = <Widget>[
      const PatientHome(),
      const DoctorHome(),
      const NurseHome(),
      const HospitalAdminDashboardScreen(),
      const FamilyDashboardScreen(),
    ];

    for (final dash in dashboards) {
      for (final size in [
        const Size(360, 800),
        const Size(768, 1024),
        const Size(1920, 1080),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          _wrapTestApp(
            dash,
            appKey: ValueKey('${dash.runtimeType}-${size.width}'),
          ),
        );
        await tester.pump();
      }
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('AppRouter.onGenerateRoute handles public and guarded routes safely',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.buildDarkTheme(),
          initialRoute: AppRoutes.start,
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(StartPage), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          key: const ValueKey('login-route'),
          theme: AppTheme.buildDarkTheme(),
          initialRoute: AppRoutes.login,
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          key: const ValueKey('login-role-query-route'),
          theme: AppTheme.buildDarkTheme(),
          initialRoute: '${AppRoutes.login}?role=doctor',
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    );
    await tester.pump();
    final loginWidget = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(loginWidget.initialRole, 'doctor');

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          key: const ValueKey('family-invite-route'),
          theme: AppTheme.buildDarkTheme(),
          initialRoute: '${AppRoutes.familyInvite}?code=FAM-TEST12',
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          key: const ValueKey('guarded-route'),
          theme: AppTheme.buildDarkTheme(),
          initialRoute: AppRoutes.erDashboard,
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'Mobile hamburger button respects Android status bar / cutout insets and has >=48x48 touch target across all 4 roles',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    for (final role in ['patient', 'family', 'nurse', 'doctor', 'admin']) {
      await tester.pumpWidget(
        _wrapTestApp(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(top: 48, bottom: 24),
              viewPadding: EdgeInsets.only(top: 48, bottom: 24),
            ),
            child: ConsultOneShell(
              activeRoute: AppRoutes.dashboard,
              role: role,
              pageTitle: 'Dashboard',
              userName: 'Tester',
              child: const Center(child: Text('Body Content')),
            ),
          ),
          appKey: ValueKey('safe-area-$role'),
        ),
      );
      await tester.pumpAndSettle();

      final btnFinder = find.ancestor(
        of: find.byIcon(LucideIcons.menu),
        matching: find.byType(IconButton),
      );
      expect(btnFinder, findsOneWidget);

      final rect = tester.getRect(btnFinder);
      expect(rect.top, greaterThanOrEqualTo(48.0),
          reason: 'Hamburger button for $role must clear the 48px status bar');
      expect(rect.width, greaterThanOrEqualTo(48.0));
      expect(rect.height, greaterThanOrEqualTo(48.0));

      // Verify tapping reliably opens and closes the navigation drawer
      await tester.tap(btnFinder);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);

      // Close drawer by tapping outside barrier
      await tester.tapAt(const Offset(350, 400));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'StartPage Create Account shows Patient, Doctor, Nurse & Family Member across mobile & desktop, and LoginScreen exposes Family',
      (WidgetTester tester) async {
    for (final size in [const Size(360, 640), const Size(1280, 720)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        _wrapTestApp(
          const StartPage(),
          appKey: ValueKey('start-family-${size.width}'),
        ),
      );
      await tester.pumpAndSettle();

      if (size.width >= 860) {
        expect(find.text('5 Role Workspaces'), findsOneWidget);
      }
      expect(find.text('Family'), findsOneWidget);

      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      expect(find.text('Patient Account'), findsOneWidget);
      expect(find.text('Doctor Account'), findsOneWidget);
      expect(find.text('Nurse Account'), findsOneWidget);
      expect(find.text('Family Member Account'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      _wrapTestApp(
        const LoginScreen(initialRole: 'family'),
        appKey: const ValueKey('login-family'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Family'), findsOneWidget);
    expect(find.text('New Family Member? Accept Invite Link / Code'),
        findsOneWidget);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'Exclusive Owner Super Admin RBAC blocks non-owners and SuperAdmin portal renders cleanly across Tablet & Desktop',
      (WidgetTester tester) async {
    for (final role in ['patient', 'family', 'doctor', 'nurse', 'admin']) {
      expect(NavConfig.isRouteAllowedForRole(AppRoutes.superAdmin, role), false,
          reason: '$role must never access /super-admin');
      expect(
          NavConfig.isRouteAllowedForRole(AppRoutes.superAdminSettings, role),
          false,
          reason: '$role must never access /super-admin/settings');
    }
    expect(
        NavConfig.isRouteAllowedForRole(AppRoutes.superAdmin, 'super_admin'),
        true);
    expect(
        NavConfig.isRouteAllowedForRole(
            AppRoutes.superAdminSettings, 'super_admin'),
        true);
    expect(
        NavConfig.isRouteAllowedForRole(AppRoutes.patientCareChat, 'super_admin'),
        false,
        reason: 'Owner Super Admin must not access private patient-nurse chat');

    for (final size in [const Size(768, 1024), const Size(1920, 1080)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        _wrapTestApp(
          const SuperAdminLoginScreen(),
          appKey: ValueKey('sa-login-${size.width}'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Owner Super Admin Portal'), findsOneWidget);

      await tester.pumpWidget(
        _wrapTestApp(
          const SuperAdminPortalScreen(initialSection: 0),
          appKey: ValueKey('sa-portal-${size.width}'),
        ),
      );
      await tester.pump();
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
