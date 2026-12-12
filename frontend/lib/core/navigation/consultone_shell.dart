import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/patient/providers/auth_provider.dart';
import 'package:frontend/doctor/auth/doctor_signUp_provider.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

/// Shared responsive Clinical Operations Command shell with a deep navy
/// collapsible left navigation rail, mobile drawer, and crisp warm-white top bar.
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
      case 'super_admin':
        return 'Owner Super Admin';
      case 'doctor':
        return 'Doctor Portal';
      case 'nurse':
        return 'Nurse Station';
      case 'admin':
        return 'Hospital Admin';
      case 'family':
        return 'Family Portal';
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
                  backgroundColor: AppColors.navBackground,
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
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: _collapsed ? 72 : 252,
                  decoration: const BoxDecoration(
                    color: AppColors.navBackground,
                    border: Border(
                      right: BorderSide(color: AppColors.navBorder),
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
                    Expanded(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeTop: true,
                        child: widget.child,
                      ),
                    ),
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.bgSecondary,
          border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
        ),
        child: SafeArea(
          left: !isDesktop,
          top: true,
          right: true,
          bottom: false,
          child: Container(
            height: 60,
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 8 : 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (!isDesktop) ...[
                  IconButton(
                    tooltip: 'Open navigation',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      LucideIcons.menu,
                      size: 22,
                      color: AppColors.textPrimary,
                    ),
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
                      letterSpacing: -0.2,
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
                      color: AppColors.accentTeal.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      border: Border.all(
                        color: AppColors.accentTeal.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Text(
                      _roleBadgeLabel(),
                      style: GoogleFonts.manrope(
                        color: AppColors.brandPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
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
                        color: AppColors.statusWarningSoft,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        border: Border.all(
                          color: AppColors.statusWarning.withValues(alpha: 0.35),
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
                    size: 19,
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
            color: AppColors.bgSurface,
            offset: const Offset(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              side: const BorderSide(color: AppColors.borderSubtle),
            ),
            onSelected: (value) {
              if (value == 'profile' &&
                  widget.role != 'nurse' &&
                  widget.role != 'family') {
                _navigateTo(AppRoutes.profile);
              } else if (value == 'support' &&
                  widget.role != 'nurse' &&
                  widget.role != 'family') {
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
                        color: AppColors.brandPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              if (widget.role != 'nurse' && widget.role != 'family') ...[
                const PopupMenuItem<String>(
                  value: 'profile',
                  child: Row(
                    children: [
                      Icon(LucideIcons.user, size: 16, color: AppColors.textSecondary),
                      SizedBox(width: 10),
                      Text('Profile'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'support',
                  child: Row(
                    children: [
                      Icon(LucideIcons.lifeBuoy, size: 16, color: AppColors.textSecondary),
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
                      style: TextStyle(
                        color: AppColors.statusDanger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.bgSurfaceElevated,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.brandNavy,
                    child: Text(
                      displayName.substring(0, 1).toUpperCase(),
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!isCompact) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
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
      ),
      ),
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
        // Deep Navy Brand Header
        Container(
          height: 60,
          padding: EdgeInsets.symmetric(horizontal: isCollapsed ? 10 : 14),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.navBorder)),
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
                        borderRadius: BorderRadius.circular(7),
                        child: Image.asset(
                          'assets/images/logo.png',
                          width: 30,
                          height: 30,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 30,
                            height: 30,
                            color: AppColors.accentTeal,
                            child: const Icon(
                              LucideIcons.activity,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ConsultOne AI',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                color: AppColors.navTextPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                            ),
                            Text(
                              'Clinical Command',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.manrope(
                                color: const Color(0xFF5EEAD4),
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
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
                      color: AppColors.navTextMuted,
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
                    padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
                    child: Text(
                      group.title.toUpperCase(),
                      style: GoogleFonts.manrope(
                        color: AppColors.navTextMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Divider(height: 1, color: AppColors.navBorder),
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
            border: Border(top: BorderSide(color: AppColors.navBorder)),
          ),
          child: Tooltip(
            message: isCollapsed ? 'Sign Out' : '',
            child: InkWell(
              onTap: _confirmLogout,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              hoverColor: AppColors.navSurface,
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
                      size: 17,
                      color: Color(0xFFFCA5A5),
                    ),
                    if (!isCollapsed) ...[
                      const SizedBox(width: 10),
                      Text(
                        'Sign Out',
                        style: GoogleFonts.manrope(
                          color: const Color(0xFFFCA5A5),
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
    final tile = Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: active ? AppColors.navActive : Colors.transparent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: InkWell(
          onTap: () => _navigateTo(item.route),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          hoverColor: AppColors.navSurface,
          child: Row(
            children: [
              if (!isCollapsed)
                Container(
                  width: 3,
                  height: 22,
                  margin: const EdgeInsets.only(left: 2),
                  decoration: BoxDecoration(
                    color: active
                        ? const Color(0xFF2DD4BF)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCollapsed ? 0 : 10,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: isCollapsed
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    children: [
                      Icon(
                        item.icon,
                        size: 17,
                        color: active
                            ? const Color(0xFF5EEAD4)
                            : AppColors.navTextMuted,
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
                                  ? AppColors.navTextPrimary
                                  : const Color(0xFFCBD5E1),
                              fontSize: 13,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return isCollapsed ? Tooltip(message: item.label, child: tile) : tile;
  }
}
