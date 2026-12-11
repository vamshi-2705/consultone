import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/features/careloop/careloop_api_service.dart';

class PatientConsentHubScreen extends StatefulWidget {
  final bool embedded;
  const PatientConsentHubScreen({super.key, this.embedded = false});

  @override
  State<PatientConsentHubScreen> createState() =>
      _PatientConsentHubScreenState();
}

class _PatientConsentHubScreenState extends State<PatientConsentHubScreen> {
  final CareLoopApiService _api = CareLoopApiService();
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _consents = [];
  List<Map<String, dynamic>> _familyLinks = [];
  List<Map<String, dynamic>> _accessLogs = [];

  static const _consentCategories = [
    (
      'clinical_data_sharing',
      'Hospital Clinical Data Sharing',
      'Allow doctors and nurses in your care team to view timeline, triage & lab reports.',
      'staff',
    ),
    (
      'ai_care_assistance',
      'AI Care Assistance (Greeter / Watcher / Comforter)',
      'Allow AI triage and guidance drafts (always reviewed by hospital clinicians).',
      'ai_assistant',
    ),
    (
      'family_care_access',
      'Authorized Family Care Access',
      'Permit linked family caregivers to receive care status notifications and authorized reports.',
      'family',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.getConsentOverview();
      if (!mounted) return;
      setState(() {
        _consents = ((data['consents'] as List?) ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _familyLinks = ((data['familyLinks'] as List?) ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _accessLogs = ((data['accessLogs'] as List?) ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  bool _isTypeGranted(String type) {
    final matches = _consents.where(
      (c) => c['consent_type'] == type && c['grantee_user_id'] == null,
    );
    if (matches.isEmpty) return true;
    return matches.first['granted'] == true;
  }

  Future<void> _toggleConsent(
    String type,
    String title,
    String role,
    bool grant,
  ) async {
    if (!grant) {
      final confirm = await showConsultConfirmDialog(
        context,
        title: 'Revoke $title?',
        message:
            'Revoking immediately blocks access to protected information for that category.',
        confirmLabel: 'Revoke Consent',
        destructive: true,
      );
      if (!confirm) return;
    }

    try {
      await _api.updateConsent(
        consentType: type,
        granted: grant,
        granteeRole: role,
      );
      if (!mounted) return;
      ConsultToast.show(
        context,
        grant ? 'Consent granted' : 'Consent revoked and enforced',
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ConsultToast.show(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = ConsultMaxWidthContainer(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: _loading
          ? const ConsultSkeletonList(count: 4)
          : _error != null
              ? ConsultErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    children: [
                      const ConsultPageHeader(
                        breadcrumbs: [
                          'ConsultOne AI',
                          'Privacy & Consent',
                          'Consent Intelligence',
                        ],
                        title: 'Consent & Access Governance',
                        subtitle:
                            'Manage hospital data sharing, AI care permissions, family access controls, and view audit access history.',
                      ),
                      const SizedBox(height: 18),
                      const ConsultSectionHeader(title: 'Consent Controls'),
                      const SizedBox(height: 10),
                      ..._consentCategories.map((cat) {
                        final granted = _isTypeGranted(cat.$1);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ConsultCard(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              cat.$2,
                                              style: GoogleFonts.poppins(
                                                color: AppColors.textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          ConsultStatusBadge(
                                            label: granted ? 'GRANTED' : 'REVOKED',
                                            color: granted
                                                ? AppColors.accentTeal
                                                : AppColors.statusDanger,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        cat.$3,
                                        style: GoogleFonts.manrope(
                                          color: AppColors.textSecondary,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Switch(
                                  value: granted,
                                  activeThumbColor: AppColors.accentTeal,
                                  onChanged: (v) =>
                                      _toggleConsent(cat.$1, cat.$2, cat.$4, v),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 16),
                      ConsultSectionHeader(
                        title: 'Linked Family Caregivers (${_familyLinks.length})',
                      ),
                      const SizedBox(height: 8),
                      if (_familyLinks.isEmpty)
                        const ConsultCard(
                          child: Text(
                            'No linked family caregivers. Manage caregiver invites in Family Care.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        )
                      else
                        ..._familyLinks.map(
                          (l) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ConsultCard(
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.userCheck,
                                      size: 18, color: AppColors.accentSky),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      '${l['caregiver_name']} (${l['relation'] ?? 'Family'})',
                                      style: GoogleFonts.poppins(
                                        color: AppColors.textPrimary,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  ConsultStatusBadge(
                                    label: (l['status'] ?? 'pending')
                                        .toString()
                                        .toUpperCase(),
                                    color: l['status'] == 'active'
                                        ? AppColors.accentTeal
                                        : AppColors.statusDanger,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      ConsultSectionHeader(
                        title: 'Privacy & Access Audit Trail (${_accessLogs.length})',
                      ),
                      const SizedBox(height: 8),
                      if (_accessLogs.isEmpty)
                        const ConsultCard(
                          child: Text(
                            'No access audit entries recorded yet.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        )
                      else
                        ..._accessLogs.map(
                          (log) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ConsultCard(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.shield,
                                      size: 16, color: AppColors.accentTeal),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (log['action'] ?? '').toString(),
                                          style: GoogleFonts.manrope(
                                            color: AppColors.textPrimary,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          'Actor: ${log['actorRole'] ?? 'system'} • ${log['resourceType'] ?? ''}',
                                          style: GoogleFonts.manrope(
                                            color: AppColors.textMuted,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    (log['createdAt'] ?? '')
                                        .toString()
                                        .split('T')
                                        .first,
                                    style: GoogleFonts.manrope(
                                      color: AppColors.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );

    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(title: const Text('Consent & Access')),
      body: body,
    );
  }
}
