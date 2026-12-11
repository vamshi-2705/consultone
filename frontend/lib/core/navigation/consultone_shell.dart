import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/patient/providers/auth_provider.dart';
import 'package:frontend/doctor/auth/doctor_signUp_provider.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

/// Shared responsive SaaS shell with collapsible desktop sidebar, mobile slide-out
/// drawer, consistent top header bar, notification indicator, and profile menu.
class ConsultOneShell extends ConsumerStatefulWidget {
  final String activeRoute;
  final String role;
  final String pageTitle;
  final String? userName;
  final int unreadNotifications;
  final VoidCallback? onNotificationTap;
  final List<Widget> headerActions;
  final Widget child;
  final Widget? floatingActionButton;

  const ConsultOneShell({
    super.key,
    required this.activeRoute,
    required this.role,
    required this.pageTitle,
    required this.child,
    this.userName,
    this.unreadNotifications = 0,
    this.onNotificationTap,
    this.headerActions = const [],
    this.floatingActionButton,
  });

  @override
  ConsumerState<ConsultOneShell> createState() => _ConsultOneShellState();
}

class _ConsultOneShellState extends ConsumerState<ConsultOneShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _collapsed = false;
  bool _isDemo = false;

  @override
  void initState() {
    super.initState();
    _loadDemoState();
  }

  Future<void> _loadDemoState() async {
    final demo = await TokenStorage.getIsDemo();
    if (mounted && demo != _isDemo) {
      setState(() => _isDemo = demo);
    }
  }

  void _navigateTo(String route) {
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
    if (route == widget.activeRoute) return;
    Navigator.of(context).pushNamed(route);
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showConsultConfirmDialog(
      context,
      title: 'Sign Out',
      message: 'Are you sure you want to sign out of ConsultOne AI?',
      confirmLabel: 'Sign Out',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    if (widget.role == 'doctor') {
      await ref.read(doctorAuthProvider.notifier).logout();
    } else {
      await ref.read(authProvider.notifier).logout();
    }
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.start,
      (_) => false,
    );
  }

  String _roleBadgeLabel() {
    switch (widget.role) {
      case 'doctor':
        return 'Doctor Portal';
      case 'nurse':
        return 'Nurse Station';
      case 'admin':
        return 'Hospital Admin';
      default:
        return 'Patient Portal';
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = NavConfig.forRole(widget.role);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        final isCompactHeader = constraints.maxWidth < 460;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: AppColors.bgPrimary,
          drawer: isDesktop
              ? null
              : Drawer(
                  width: 272,
                  backgroundColor: AppColors.bgSecondary,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  child: SafeArea(
                    child: _buildSidebarContent(
                      groups: groups,
                      isCollapsed: false,
                      showCollapseToggle: false,
                    ),
                  ),
                ),
          floatingActionButton: widget.floatingActionButton,
          body: Row(
            children: [
              if (isDesktop)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: _collapsed ? 72 : 250,
                  decoration: const BoxDecoration(
                    color: AppColors.bgSecondary,
                    border: Border(
                      right: BorderSide(color: AppColors.borderSubtle),
                    ),
                  ),
                  child: SafeArea(
                    child: _buildSidebarContent(
                      groups: groups,
                      isCollapsed: _collapsed,
                      showCollapseToggle: true,
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  children: [
                    _buildTopHeader(
                      isDesktop: isDesktop,
                      isCompact: isCompactHeader,
                    ),
                    Expanded(child: widget.child),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopHeader({
    required bool isDesktop,
    required bool isCompact,
  }) {
    final displayName = (widget.userName ?? '').trim().isNotEmpty
        ? widget.userName!.trim()
        : widget.role[0].toUpperCase() + widget.role.substring(1);

    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 12 : 20),
      decoration: const BoxDecoration(
        color: AppColors.bgSecondary,
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          if (!isDesktop) ...[
            IconButton(
              tooltip: 'Open navigation',
              icon: const Icon(LucideIcons.menu, color: AppColors.textPrimary),
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    widget.pageTitle,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontSize: isCompact ? 15 : 16.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brandPrimary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.brandPrimary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _roleBadgeLabel(),
                      style: GoogleFonts.manrope(
                        color: AppColors.accentTeal,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_isDemo) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.statusWarning.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.statusWarning.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        'DEMO MODE',
                        style: GoogleFonts.manrope(
                          color: AppColors.statusWarning,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          ...widget.headerActions,
          if (widget.onNotificationTap != null)
            Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  tooltip: 'Notifications',
                  icon: const Icon(
                    LucideIcons.bell,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: widget.onNotificationTap,
                ),
                if (widget.unreadNotifications > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.statusDanger,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${widget.unreadNotifications}',
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            tooltip: 'Account menu',
            color: AppColors.bgSurfaceElevated,
            offset: const Offset(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              side: const BorderSide(color: AppColors.borderSubtle),
            ),
            onSelected: (value) {
              if (value == 'profile' && widget.role != 'nurse') {
                _navigateTo(AppRoutes.profile);
              } else if (value == 'support' && widget.role != 'nurse') {
                _navigateTo(AppRoutes.support);
              } else if (value == 'logout') {
                _confirmLogout();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: GoogleFonts.poppins(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      _roleBadgeLabel(),
                      style: GoogleFonts.manrope(
                        color: AppColors.accentTeal,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              if (widget.role != 'nurse') ...[
                const PopupMenuItem<String>(
                  value: 'profile',
                  child: Row(
                    children: [
                      Icon(LucideIcons.user, size: 16),
                      SizedBox(width: 10),
                      Text('Profile'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'support',
                  child: Row(
                    children: [
                      Icon(LucideIcons.lifeBuoy, size: 16),
                      SizedBox(width: 10),
                      Text('Help & Support'),
                    ],
                  ),
                ),
              ],
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.logOut,
                      size: 16,
                      color: AppColors.statusDanger,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Sign Out',
                      style: TextStyle(color: AppColors.statusDanger),
                    ),
                  ],
                ),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.bgSurface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.brandPrimary,
                    child: Text(
                      displayName.substring(0, 1).toUpperCase(),
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!isCompact) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        displayName,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      LucideIcons.chevronDown,
                      size: 14,
                      color: AppColors.textMuted,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarContent({
    required List<NavGroup> groups,
    required bool isCollapsed,
    required bool showCollapseToggle,
  }) {
    return Column(
      children: [
        // Brand Header
        Container(
          height: 60,
          padding: EdgeInsets.symmetric(horizontal: isCollapsed ? 10 : 14),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
          ),
          child: Row(
            mainAxisAlignment: isCollapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceBetween,
            children: [
              if (!isCollapsed)
                Expanded(
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          'assets/images/logo.png',
                          width: 30,
                          height: 30,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 30,
                            height: 30,
                            color: AppColors.brandPrimary,
                            child: const Icon(
                              LucideIcons.stethoscope,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'ConsultOne AI',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (showCollapseToggle)
                Tooltip(
                  message: isCollapsed ? 'Expand sidebar' : 'Collapse sidebar',
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      isCollapsed
                          ? LucideIcons.panelLeftOpen
                          : LucideIcons.panelLeftClose,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    onPressed: () => setState(() => _collapsed = !_collapsed),
                  ),
                ),
            ],
          ),
        ),

        // Scrollable Grouped Nav Links
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            children: [
              for (final group in groups) ...[
                if (!isCollapsed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
                    child: Text(
                      group.title.toUpperCase(),
                      style: GoogleFonts.manrope(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Divider(height: 1, color: AppColors.borderSubtle),
                  ),
                for (final item in group.items)
                  _buildNavItemTile(item, isCollapsed),
              ],
            ],
          ),
        ),

        // Bottom Logout Action
        Container(
          padding: const EdgeInsets.all(10),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.borderSubtle)),
          ),
          child: Tooltip(
            message: isCollapsed ? 'Sign Out' : '',
            child: InkWell(
              onTap: _confirmLogout,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCollapsed ? 0 : 12,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisAlignment: isCollapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.logOut,
                      size: 18,
                      color: AppColors.statusDanger,
                    ),
                    if (!isCollapsed) ...[
                      const SizedBox(width: 10),
                      Text(
                        'Sign Out',
                        style: GoogleFonts.manrope(
                          color: AppColors.statusDanger,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNavItemTile(NavItem item, bool isCollapsed) {
    final active = widget.activeRoute == item.route;
    final tile = Material(
      color: active
          ? AppColors.brandPrimary.withValues(alpha: 0.22)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        onTap: () => _navigateTo(item.route),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        hoverColor: AppColors.bgSurfaceElevated.withValues(alpha: 0.6),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: EdgeInsets.symmetric(
            horizontal: isCollapsed ? 0 : 12,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: active
                ? Border.all(
                    color: AppColors.brandPrimary.withValues(alpha: 0.5),
                  )
                : null,
          ),
          child: Row(
            mainAxisAlignment:
                isCollapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Icon(
                item.icon,
                size: 18,
                color: active ? AppColors.accentTeal : AppColors.textSecondary,
              ),
              if (!isCollapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.manrope(
                      color: active
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return isCollapsed ? Tooltip(message: item.label, child: tile) : tile;
  }
}
