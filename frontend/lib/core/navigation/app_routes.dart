import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class AppRoutes {
  AppRoutes._();

  static const String start = '/start';
  static const String login = '/login';
  static const String familyInvite = '/family-invite';
  static const String patientCareChat = '/patient-care-chat';
  static const String patientRecords = '/patient-records';
  static const String nurseCareWorkspace = '/nurse-care-workspace';
  static const String doctorHandoffsInbox = '/doctor-handoffs';
  static const String dashboard = '/dashboard';
  static const String erCheckin = '/er-checkin';
  static const String erDashboard = '/er-dashboard';
  static const String healthIntelligence = '/health-intelligence';
  static const String reportAnalyzer = '/report-analyzer';
  static const String voiceAssistant = '/voice-assistant';
  static const String doctorCopilot = '/doctor-copilot';
  static const String consultAi = '/consult-ai';
  static const String familyCare = '/family-care';
  static const String familyCareDesk = '/family-care-desk';
  static const String postDischarge = '/post-discharge';
  static const String careloopOps = '/careloop-ops';
  static const String clinicalHandoff = '/clinical-handoff';
  static const String consentPrivacy = '/consent-privacy';
  static const String doctorVerification = '/doctor-verification';
  static const String auditLogs = '/audit-logs';
  static const String superAdmin = '/super-admin';
  static const String superAdminLogin = '/super-admin/login';
  static const String superAdminUsers = '/super-admin/users';
  static const String superAdminHospitals = '/super-admin/hospitals';
  static const String superAdminAssignments = '/super-admin/assignments';
  static const String superAdminAiAgents = '/super-admin/ai-agents';
  static const String superAdminOperations = '/super-admin/operations';
  static const String superAdminAudit = '/super-admin/audit';
  static const String superAdminSettings = '/super-admin/settings';
  static const String history = '/history';
  static const String bmi = '/bmi';
  static const String aiCall = '/ai-call';
  static const String profile = '/profile';
  static const String support = '/support';
}

class NavItem {
  final String route;
  final String label;
  final IconData icon;
  final String? badge;

  const NavItem({
    required this.route,
    required this.label,
    required this.icon,
    this.badge,
  });
}

class NavGroup {
  final String title;
  final List<NavItem> items;

  const NavGroup({required this.title, required this.items});
}

class NavConfig {
  NavConfig._();

  static List<NavGroup> forRole(String role) {
    if (role == 'super_admin') {
      return const [
        NavGroup(
          title: 'Owner Governance',
          items: [
            NavItem(
              route: AppRoutes.superAdmin,
              label: 'Platform Overview',
              icon: LucideIcons.crown,
            ),
            NavItem(
              route: AppRoutes.superAdminUsers,
              label: 'Users & Verification',
              icon: LucideIcons.users,
            ),
            NavItem(
              route: AppRoutes.superAdminHospitals,
              label: 'Hospitals & Units',
              icon: LucideIcons.building2,
            ),
          ],
        ),
        NavGroup(
          title: 'Care Orchestration',
          items: [
            NavItem(
              route: AppRoutes.superAdminAssignments,
              label: 'Nurse Assignments',
              icon: LucideIcons.userCog,
            ),
            NavItem(
              route: AppRoutes.superAdminAiAgents,
              label: 'AI Agent Monitor',
              icon: LucideIcons.bot,
            ),
            NavItem(
              route: AppRoutes.superAdminOperations,
              label: 'CareLoop Operations',
              icon: LucideIcons.gitBranch,
            ),
          ],
        ),
        NavGroup(
          title: 'Security & Policy',
          items: [
            NavItem(
              route: AppRoutes.superAdminAudit,
              label: 'Security & Audit',
              icon: LucideIcons.shieldAlert,
            ),
            NavItem(
              route: AppRoutes.superAdminSettings,
              label: 'Platform Settings',
              icon: LucideIcons.slidersHorizontal,
            ),
          ],
        ),
      ];
    }

    if (role == 'doctor') {
      return const [
        NavGroup(
          title: 'Overview',
          items: [
            NavItem(
              route: AppRoutes.dashboard,
              label: 'Dashboard',
              icon: LucideIcons.layoutDashboard,
            ),
          ],
        ),
        NavGroup(
          title: 'Patient Care',
          items: [
            NavItem(
              route: AppRoutes.healthIntelligence,
              label: 'Health Timeline',
              icon: LucideIcons.activity,
            ),
            NavItem(
              route: AppRoutes.doctorCopilot,
              label: 'Clinical AI Copilot',
              icon: LucideIcons.sparkles,
            ),
            NavItem(
              route: AppRoutes.reportAnalyzer,
              label: 'AI Report Analyzer',
              icon: LucideIcons.fileSearch,
            ),
          ],
        ),
        NavGroup(
          title: 'Monitoring & Emergency',
          items: [
            NavItem(
              route: AppRoutes.erDashboard,
              label: 'ER Queue & Alerts',
              icon: LucideIcons.heartPulse,
            ),
            NavItem(
              route: AppRoutes.careloopOps,
              label: 'CareLoop Tasks & SLA',
              icon: LucideIcons.gitBranch,
            ),
            NavItem(
              route: AppRoutes.clinicalHandoff,
              label: 'Clinical Handoff',
              icon: LucideIcons.fileCheck2,
            ),
            NavItem(
              route: AppRoutes.doctorHandoffsInbox,
              label: 'Nurse Handoff Inbox',
              icon: LucideIcons.inbox,
            ),
            NavItem(
              route: AppRoutes.postDischarge,
              label: 'Post-Discharge Monitor',
              icon: LucideIcons.clipboardCheck,
            ),
            NavItem(
              route: AppRoutes.history,
              label: 'Case History',
              icon: LucideIcons.history,
            ),
          ],
        ),
        NavGroup(
          title: 'Account & Support',
          items: [
            NavItem(
              route: AppRoutes.profile,
              label: 'Doctor Profile',
              icon: LucideIcons.user,
            ),
            NavItem(
              route: AppRoutes.support,
              label: 'Help & Support',
              icon: LucideIcons.lifeBuoy,
            ),
          ],
        ),
      ];
    }

    if (role == 'nurse') {
      return const [
        NavGroup(
          title: 'Overview',
          items: [
            NavItem(
              route: AppRoutes.dashboard,
              label: 'Nurse Dashboard',
              icon: LucideIcons.layoutDashboard,
            ),
            NavItem(
              route: AppRoutes.nurseCareWorkspace,
              label: 'Assigned Care & Records',
              icon: LucideIcons.clipboardList,
            ),
          ],
        ),
        NavGroup(
          title: 'Monitoring & Emergency',
          items: [
            NavItem(
              route: AppRoutes.erDashboard,
              label: 'ER Monitoring & Alerts',
              icon: LucideIcons.heartPulse,
            ),
            NavItem(
              route: AppRoutes.postDischarge,
              label: 'Post-Discharge Monitor',
              icon: LucideIcons.clipboardCheck,
            ),
          ],
        ),
        NavGroup(
          title: 'Hospital Operations',
          items: [
            NavItem(
              route: AppRoutes.careloopOps,
              label: 'CareLoop Tasks & SLA',
              icon: LucideIcons.gitBranch,
            ),
            NavItem(
              route: AppRoutes.clinicalHandoff,
              label: 'Clinical Handoff',
              icon: LucideIcons.fileCheck2,
            ),
            NavItem(
              route: AppRoutes.doctorHandoffsInbox,
              label: 'Nurse Handoff Inbox',
              icon: LucideIcons.inbox,
            ),
            NavItem(
              route: AppRoutes.familyCareDesk,
              label: 'Family Care Desk',
              icon: LucideIcons.users,
            ),
            NavItem(
              route: AppRoutes.healthIntelligence,
              label: 'Patient Health Records',
              icon: LucideIcons.activity,
            ),
          ],
        ),
      ];
    }

    if (role == 'admin') {
      return const [
        NavGroup(
          title: 'Hospital Intelligence',
          items: [
            NavItem(
              route: AppRoutes.dashboard,
              label: 'Analytics Dashboard',
              icon: LucideIcons.barChart3,
            ),
            NavItem(
              route: AppRoutes.doctorVerification,
              label: 'Doctor Verification',
              icon: LucideIcons.badgeCheck,
            ),
          ],
        ),
        NavGroup(
          title: 'CareLoop Coordination',
          items: [
            NavItem(
              route: AppRoutes.careloopOps,
              label: 'Tasks, Alerts & Rules',
              icon: LucideIcons.gitBranch,
            ),
            NavItem(
              route: AppRoutes.clinicalHandoff,
              label: 'Shift Handoffs',
              icon: LucideIcons.fileCheck2,
            ),
            NavItem(
              route: AppRoutes.auditLogs,
              label: 'Privacy Audit Trail',
              icon: LucideIcons.shield,
            ),
          ],
        ),
      ];
    }

    if (role == 'family') {
      return const [
        NavGroup(
          title: 'Family Care Portal',
          items: [
            NavItem(
              route: AppRoutes.dashboard,
              label: 'Family Dashboard',
              icon: LucideIcons.layoutDashboard,
            ),
            NavItem(
              route: AppRoutes.patientCareChat,
              label: 'Private Care Chat',
              icon: LucideIcons.messageSquare,
            ),
            NavItem(
              route: AppRoutes.patientRecords,
              label: 'Patient Records',
              icon: LucideIcons.folderHeart,
            ),
            NavItem(
              route: AppRoutes.familyCare,
              label: 'Invites & Nurse Desk',
              icon: LucideIcons.users,
            ),
          ],
        ),
      ];
    }

    // Default: Patient navigation
    return const [
      NavGroup(
        title: 'Overview',
        items: [
          NavItem(
            route: AppRoutes.dashboard,
            label: 'Dashboard',
            icon: LucideIcons.layoutDashboard,
          ),
        ],
      ),
      NavGroup(
        title: 'Patient Care',
        items: [
          NavItem(
            route: AppRoutes.erCheckin,
            label: 'QR & ER Check-In',
            icon: LucideIcons.qrCode,
          ),
          NavItem(
            route: AppRoutes.patientCareChat,
            label: 'Assigned Nurse Chat',
            icon: LucideIcons.messageSquare,
          ),
          NavItem(
            route: AppRoutes.patientRecords,
            label: 'Patient Records',
            icon: LucideIcons.folderHeart,
          ),
          NavItem(
            route: AppRoutes.healthIntelligence,
            label: 'Health Timeline',
            icon: LucideIcons.activity,
          ),
          NavItem(
            route: AppRoutes.reportAnalyzer,
            label: 'AI Report Analyzer',
            icon: LucideIcons.fileSearch,
          ),
          NavItem(
            route: AppRoutes.voiceAssistant,
            label: 'Voice AI Assistant',
            icon: LucideIcons.mic,
          ),
          NavItem(
            route: AppRoutes.consultAi,
            label: 'ConsultAI Chat',
            icon: LucideIcons.bot,
          ),
          NavItem(
            route: AppRoutes.familyCare,
            label: 'Family Care',
            icon: LucideIcons.users,
          ),
          NavItem(
            route: AppRoutes.consentPrivacy,
            label: 'Consent & Privacy',
            icon: LucideIcons.shieldCheck,
          ),
          NavItem(
            route: AppRoutes.bmi,
            label: 'BMI Calculator',
            icon: LucideIcons.calculator,
          ),
          NavItem(
            route: AppRoutes.aiCall,
            label: 'AI Voice Call',
            icon: LucideIcons.phoneCall,
          ),
        ],
      ),
      NavGroup(
        title: 'Monitoring & Recovery',
        items: [
          NavItem(
            route: AppRoutes.postDischarge,
            label: 'Post-Discharge Care',
            icon: LucideIcons.clipboardCheck,
          ),
          NavItem(
            route: AppRoutes.history,
            label: 'Consultation History',
            icon: LucideIcons.history,
          ),
          NavItem(
            route: AppRoutes.profile,
            label: 'Profile & Wallet',
            icon: LucideIcons.user,
          ),
          NavItem(
            route: AppRoutes.support,
            label: 'Help & Support',
            icon: LucideIcons.lifeBuoy,
          ),
        ],
      ),
    ];
  }

  static bool isRouteAllowedForRole(String route, String role) {
    if (route == AppRoutes.start ||
        route == AppRoutes.login ||
        route == AppRoutes.familyInvite ||
        route == AppRoutes.superAdminLogin) {
      return true;
    }
    if (route == AppRoutes.dashboard) {
      return role != 'super_admin';
    }
    return forRole(role).any((g) => g.items.any((i) => i.route == route));
  }
}
