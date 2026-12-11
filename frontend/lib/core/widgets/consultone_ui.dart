import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/core/theme/app_theme.dart';

/// Crisp clinical surface container with hairline border and subtle elevation.
class ConsultCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? backgroundColor;

  const ConsultCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.borderColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppSpacing.radiusLg);
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.bgSurface,
        borderRadius: radius,
        border: Border.all(
          color: borderColor ?? AppColors.borderSubtle,
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x090F1E36),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          hoverColor: AppColors.bgSurfaceElevated.withValues(alpha: 0.7),
          splashColor: AppColors.accentTeal.withValues(alpha: 0.08),
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Editorial clinical page header with breadcrumbs, title, subtitle, and actions.
class ConsultPageHeader extends StatelessWidget {
  final List<String> breadcrumbs;
  final String title;
  final String subtitle;
  final Widget? primaryAction;
  final List<Widget> secondaryActions;

  const ConsultPageHeader({
    super.key,
    required this.breadcrumbs,
    required this.title,
    required this.subtitle,
    this.primaryAction,
    this.secondaryActions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 680;
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                for (int i = 0; i < breadcrumbs.length; i++) ...[
                  if (i > 0)
                    const Icon(
                      LucideIcons.chevronRight,
                      size: 13,
                      color: AppColors.textMuted,
                    ),
                  Text(
                    breadcrumbs[i],
                    style: GoogleFonts.manrope(
                      fontSize: 12,
                      color: i == breadcrumbs.length - 1
                          ? AppColors.brandPrimary
                          : AppColors.textMuted,
                      fontWeight: i == breadcrumbs.length - 1
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: compact ? 20 : 23,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: GoogleFonts.manrope(
                fontSize: 13.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        );

        final actionsRow = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ...secondaryActions,
            if (primaryAction != null) primaryAction!,
          ],
        );

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              if (primaryAction != null || secondaryActions.isNotEmpty) ...[
                const SizedBox(height: 12),
                actionsRow,
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleBlock),
            if (primaryAction != null || secondaryActions.isNotEmpty) ...[
              const SizedBox(width: 16),
              actionsRow,
            ],
          ],
        );
      },
    );
  }
}

/// Restrained KPI metric card using tabular figures and crisp semantic accent.
class ConsultStatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? helper;
  final IconData icon;
  final Color accentColor;
  final VoidCallback? onTap;

  const ConsultStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.helper,
    this.accentColor = AppColors.brandPrimary,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ConsultCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.manrope(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Icon(icon, size: 15, color: accentColor),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: GoogleFonts.poppins(
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  color: AppColors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          if (helper != null && helper!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              helper!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.manrope(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// High-contrast semantic status pill for light clinical surfaces.
class ConsultStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const ConsultStatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  factory ConsultStatusBadge.fromStatus(String status) {
    final s = status.toLowerCase();
    if (s.contains('critical') ||
        s.contains('emerg') ||
        s.contains('escalat') ||
        s.contains('high')) {
      return ConsultStatusBadge(
        label: status.replaceAll('_', ' ').toUpperCase(),
        color: AppColors.statusDanger,
        icon: LucideIcons.triangleAlert,
      );
    }
    if (s.contains('pending') ||
        s.contains('attention') ||
        s.contains('moderate') ||
        s.contains('warn') ||
        s.contains('waiting') ||
        s.contains('overdue')) {
      return ConsultStatusBadge(
        label: status.replaceAll('_', ' ').toUpperCase(),
        color: AppColors.statusWarning,
        icon: LucideIcons.clock,
      );
    }
    if (s.contains('respond') ||
        s.contains('active') ||
        s.contains('normal') ||
        s.contains('complet') ||
        s.contains('low') ||
        s.contains('resolv') ||
        s.contains('verif')) {
      return ConsultStatusBadge(
        label: status.replaceAll('_', ' ').toUpperCase(),
        color: AppColors.statusSuccess,
        icon: LucideIcons.circleCheck,
      );
    }
    return ConsultStatusBadge(
      label: status.replaceAll('_', ' ').toUpperCase(),
      color: AppColors.statusInfo,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.manrope(
                color: color,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum ConsultAlertSeverity { info, success, warning, error }

/// Persistent inline clinical alert banner for forms, SLAs, and triage warnings.
class ConsultInlineAlert extends StatelessWidget {
  final String message;
  final String? title;
  final ConsultAlertSeverity severity;
  final Widget? trailing;

  const ConsultInlineAlert({
    super.key,
    required this.message,
    this.title,
    this.severity = ConsultAlertSeverity.info,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final (Color accent, Color bg, IconData icon) = switch (severity) {
      ConsultAlertSeverity.error => (
          AppColors.statusDanger,
          AppColors.statusDangerSoft,
          LucideIcons.circleAlert,
        ),
      ConsultAlertSeverity.warning => (
          AppColors.statusWarning,
          AppColors.statusWarningSoft,
          LucideIcons.triangleAlert,
        ),
      ConsultAlertSeverity.success => (
          AppColors.statusSuccess,
          AppColors.statusSuccessSoft,
          LucideIcons.circleCheck,
        ),
      ConsultAlertSeverity.info => (
          AppColors.statusInfo,
          AppColors.statusInfoSoft,
          LucideIcons.info,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 17, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null && title!.isNotEmpty) ...[
                  Text(
                    title!,
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
                  style: GoogleFonts.manrope(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Column definition for [ConsultDataTable].
class ConsultTableColumn<T> {
  final String label;
  final int flex;
  final Alignment alignment;
  final Widget Function(BuildContext context, T row) cellBuilder;

  const ConsultTableColumn({
    required this.label,
    required this.cellBuilder,
    this.flex = 1,
    this.alignment = Alignment.centerLeft,
  });
}

/// Structured clinical data table for desktop/tablet with clean mobile cards.
class ConsultDataTable<T> extends StatelessWidget {
  final List<ConsultTableColumn<T>> columns;
  final List<T> rows;
  final void Function(T row)? onRowTap;
  final Widget Function(BuildContext context, T row)? mobileRowBuilder;
  final String emptyTitle;
  final String emptyMessage;
  final IconData emptyIcon;

  const ConsultDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.onRowTap,
    this.mobileRowBuilder,
    this.emptyTitle = 'No records yet',
    this.emptyMessage = 'Operational entries will appear here once recorded.',
    this.emptyIcon = LucideIcons.table2,
  });

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return ConsultEmptyState(
        icon: emptyIcon,
        title: emptyTitle,
        message: emptyMessage,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final useMobileList =
            constraints.maxWidth < 680 && mobileRowBuilder != null;
        if (useMobileList) {
          return Column(
            children: [
              for (int i = 0; i < rows.length; i++) ...[
                ConsultCard(
                  padding: const EdgeInsets.all(14),
                  onTap: onRowTap != null ? () => onRowTap!(rows[i]) : null,
                  child: mobileRowBuilder!(context, rows[i]),
                ),
                if (i < rows.length - 1) const SizedBox(height: 8),
              ],
            ],
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: AppColors.bgSurface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(color: AppColors.borderSubtle),
            boxShadow: const [
              BoxShadow(
                color: Color(0x090F1E36),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Container(
                color: AppColors.bgTableHeader,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    for (final col in columns)
                      Expanded(
                        flex: col.flex,
                        child: Align(
                          alignment: col.alignment,
                          child: Text(
                            col.label.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.manrope(
                              color: AppColors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.borderSubtle),
              for (int i = 0; i < rows.length; i++) ...[
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onRowTap != null ? () => onRowTap!(rows[i]) : null,
                    hoverColor:
                        AppColors.bgSurfaceElevated.withValues(alpha: 0.7),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          for (final col in columns)
                            Expanded(
                              flex: col.flex,
                              child: Align(
                                alignment: col.alignment,
                                child: col.cellBuilder(context, rows[i]),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (i < rows.length - 1)
                  const Divider(height: 1, color: AppColors.borderSubtle),
              ],
            ],
          ),
        );
      },
    );
  }
}

class ConsultSectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const ConsultSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  actionLabel!,
                  style: GoogleFonts.manrope(
                    color: AppColors.brandPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  LucideIcons.arrowRight,
                  size: 14,
                  color: AppColors.brandPrimary,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class ConsultSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;

  const ConsultSearchBar({
    super.key,
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: GoogleFonts.manrope(color: AppColors.textPrimary, fontSize: 13.5),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: const Icon(
          LucideIcons.search,
          size: 17,
          color: AppColors.textMuted,
        ),
        suffixIcon: controller.text.isNotEmpty
            ? IconButton(
                icon: const Icon(
                  LucideIcons.x,
                  size: 16,
                  color: AppColors.textMuted,
                ),
                onPressed: onClear,
              )
            : null,
      ),
    );
  }
}

class ConsultEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const ConsultEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return ConsultCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.accentTeal.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24, color: AppColors.brandPrimary),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.manrope(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class ConsultErrorState extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const ConsultErrorState({
    super.key,
    required this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return ConsultCard(
      borderColor: AppColors.statusDanger.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            LucideIcons.circleAlert,
            size: 28,
            color: AppColors.statusDanger,
          ),
          const SizedBox(height: 10),
          Text(
            'Unable to load data',
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.manrope(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(LucideIcons.refreshCw, size: 15),
              label: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Clean neutral loading skeleton placeholder for light clinical cards and tables.
class ConsultSkeletonList extends StatelessWidget {
  final int count;
  final double itemHeight;

  const ConsultSkeletonList({
    super.key,
    this.count = 3,
    this.itemHeight = 80,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        count,
        (i) => Container(
          height: itemHeight,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.bgSurface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.bgSurfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      height: 12,
                      width: 160,
                      decoration: BoxDecoration(
                        color: AppColors.bgSurfaceElevated,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 10,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AppColors.bgSurfaceElevated.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ConsultToast {
  ConsultToast._();

  static void show(
    BuildContext context,
    String message, {
    bool isError = false,
    bool isSuccess = false,
  }) {
    final accent = isError
        ? const Color(0xFFFCA5A5)
        : isSuccess
            ? const Color(0xFF6EE7B7)
            : const Color(0xFF7DD3FC);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.navBackground,
        content: Row(
          children: [
            Icon(
              isError
                  ? LucideIcons.circleAlert
                  : isSuccess
                      ? LucideIcons.circleCheck
                      : LucideIcons.info,
              color: accent,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.manrope(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> showConsultConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Icon(
            destructive ? LucideIcons.triangleAlert : LucideIcons.circleHelp,
            size: 20,
            color:
                destructive ? AppColors.statusDanger : AppColors.brandPrimary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.poppins(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: GoogleFonts.manrope(
          color: AppColors.textSecondary,
          fontSize: 13.5,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: destructive
                ? AppColors.statusDanger
                : AppColors.brandPrimary,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return res == true;
}

/// Constrains page content cleanly for wide viewports (1366px / 1920px).
class ConsultMaxWidthContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  const ConsultMaxWidthContainer({
    super.key,
    required this.child,
    this.maxWidth = 1360,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
