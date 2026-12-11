import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/app_route_observer.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';
import 'dart:developer' as developer;

// ── Colour palette ──────────────────────────────────────────────────────────
const Color kBg = AppColors.bgPrimary;
const Color kSurface = AppColors.bgSurface;
const Color kAccent = AppColors.brandPrimary;
const Color kAccentBright = AppColors.brandPrimary;
const Color kCardBg = AppColors.bgSurfaceElevated;
const Color kCardBorder = AppColors.borderSubtle;
const Color kEmergency = AppColors.statusDanger;
const Color kNormal = AppColors.statusSuccess;
const Color kWhite = AppColors.textPrimary;

// ── Mock data (replace with API call once backend is ready) ──────────────────
class CaseModel {
  // consultationId comes from the backend (consultation document _id)
  final String consultationId;
  final String patientName;
  final String diagnosis;
  final String date;
  final String time;
  final CaseType type;
  final String status;

  const CaseModel({
    required this.consultationId,
    required this.patientName,
    required this.diagnosis,
    required this.date,
    required this.time,
    required this.type,
    required this.status,
  });
}

enum CaseType { emergency, normal }

// ─────────────────────────────────────────────────────────────────────────────

class Dochistory extends StatefulWidget {
  final bool embedded;
  const Dochistory({super.key, this.embedded = false});

  @override
  State<Dochistory> createState() => _DochistoryState();
}

class _DochistoryState extends State<Dochistory>
    with SingleTickerProviderStateMixin, RouteAware, WidgetsBindingObserver {
  late TabController _tabController;
  bool _loading = false;
  List<CaseModel> _cases = [];

  void _refreshData() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 3, vsync: this);
    _loadHistory();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    routeObserver.unsubscribe(this);
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.unsubscribe(this);
    final route = ModalRoute.of(context);
    if (route != null && route is PageRoute) {
      routeObserver.subscribe(this, route);
    }
  }

  @override
  void didPopNext() {
    _refreshData();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshData();
    }
  }

  // ── filter cases by status tab ──────────────────────────────────────────
  // 0 = Resolved  · 1 = Unresolved  · 2 = Cancelled
  List<CaseModel> _filtered(int index) {
    const statuses = ['Resolved', 'Unresolved', 'Cancelled'];
    return _cases.where((c) => c.status == statuses[index]).toList();
  }

  int _countForTab(int index) {
    const statuses = ['Resolved', 'Unresolved', 'Cancelled'];
    return _cases.where((c) => c.status == statuses[index]).length;
  }

  Future<void> _loadHistory() async {
    setState(() => _loading = true);
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) {
        if (mounted) setState(() => _loading = false);
        return;
      }

      final results = await Future.wait([
        ApiService().get('/doctor/history', token: token),
        ApiService().get('/doctor/cases/normal', token: token),
        ApiService().get('/doctor/cases/emergency', token: token),
      ]);

      final List<dynamic> raw = [];
      for (final res in results) {
        if (res is List) {
          raw.addAll(res);
        } else if (res is Map && res['cases'] is List) {
          raw.addAll(res['cases'] as List<dynamic>);
        }
      }

      if (!mounted) return;

      final parsed = raw.map<CaseModel>((c) {
        final id = c['_id']?.toString() ?? c['id']?.toString() ?? 'unknown';
        final fullName = (c['full_name'] ?? '').toString().trim();
        final patient = fullName.isNotEmpty
            ? fullName
            : ((c['patient_id'] is Map)
                ? (c['patient_id']['name'] ?? 'Patient').toString()
                : 'Patient');

        final textResp = (c['doctorTextResponse'] ?? '').toString().trim();
        final notes = (c['doctorNotes'] ?? '').toString().trim();
        final prob = (c['Problem'] ?? '').toString().trim();
        final diag = (c['diagnosis'] ?? '').toString().trim();
        final diagnosis = textResp.isNotEmpty
            ? textResp
            : (notes.isNotEmpty
                ? notes
                : (prob.isNotEmpty ? prob : diag));

        final created = c['updatedAt']?.toString() ??
            c['createdAt']?.toString() ??
            DateTime.now().toIso8601String();
        final dt = (DateTime.tryParse(created) ?? DateTime.now()).toLocal();
        final date =
            '${dt.day.toString().padLeft(2, '0')} ${_monthName(dt.month)} ${dt.year}';
        final time = TimeOfDay.fromDateTime(dt).format(context);
        final type = (c['type']?.toString() ?? '').toLowerCase() == 'emergency'
            ? CaseType.emergency
            : CaseType.normal;

        final rawStatus = (c['status']?.toString() ?? '').toLowerCase();
        String status;
        if (rawStatus == 'responded' || rawStatus == 'resolved') {
          status = 'Resolved';
        } else if (rawStatus == 'cancelled') {
          status = 'Cancelled';
        } else {
          status = 'Unresolved';
        }

        return CaseModel(
          consultationId: id,
          patientName: patient,
          diagnosis: diagnosis,
          date: date,
          time: time,
          type: type,
          status: status,
        );
      }).toList();

      setState(() {
        _cases = parsed;
      });
      developer.log('Loaded ${_cases.length} history cases', name: 'DocHistory');
    } catch (e) {
      developer.log('Failed to load history: $e', name: 'DocHistory');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _monthName(int m) {
    const names = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return (m>=1 && m<=12) ? names[m-1] : '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          _HistorySliverAppBar(
            tabController: _tabController,
            forceElevated: innerBoxIsScrolled,
            countForTab: _countForTab,
            embedded: widget.embedded,
          ),
        ],
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                controller: _tabController,
                children: List.generate(
                  3,
                  (i) => AnimatedBuilder(
                    animation: _tabController,
                    builder: (_, __) => _CaseList(cases: _filtered(i)),
                  ),
                ),
              ),
      ),
    );
  }
}

// (counts are provided by the stateful widget)

// ── Responsive helpers ────────────────────────────────────────────────────────
extension _Resp on BuildContext {
  double get sw => MediaQuery.of(this).size.width;
  double get sh => MediaQuery.of(this).size.height;
  double sp(double base) => base * (sw / 390).clamp(0.82, 1.22);
}

// ── Sliver App Bar ────────────────────────────────────────────────────────────
class _HistorySliverAppBar extends StatelessWidget {
  const _HistorySliverAppBar({
    required this.tabController,
    required this.forceElevated,
    required this.countForTab,
    this.embedded = false,
  });

  final TabController tabController;
  final bool forceElevated;
  final int Function(int) countForTab;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final double expandedH = (context.sh * 0.24).clamp(190.0, 240.0);
    // Keep the SliverAppBar bottom height in sync with the actual TabBar
    // widget height + its bottom margin to prevent RenderFlex overflow.
    final double tabBarTotalHeight = context.sp(48) + context.sp(10);

    return SliverAppBar(
      automaticallyImplyLeading: !embedded,
      backgroundColor: AppColors.bgSurface,
      foregroundColor: AppColors.textPrimary,
      expandedHeight: expandedH,
      floating: false,
      pinned: true,
      elevation: forceElevated ? 2 : 0,
      shadowColor: const Color(0x140F172A),
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        // Small title that appears only when the bar is collapsed
        titlePadding: EdgeInsetsDirectional.only(start: 72, bottom: 16),
        title: Text(
          'History',
          style: GoogleFonts.poppins(
            fontSize: context.sp(18),
            fontWeight: FontWeight.w600,
            color: kWhite,
          ),
        ),
        background: _ExpandedHeader(
          expandedHeight: expandedH,
          tabController: tabController,
          countForTab: countForTab,
        ),
      ),
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(tabBarTotalHeight),
        child: _HistoryTabBar(controller: tabController),
      ),
    );
  }
}

// ── Expanded header (visible when not scrolled) ───────────────────────────────
class _ExpandedHeader extends StatelessWidget {
  const _ExpandedHeader({
    required this.expandedHeight,
    required this.tabController,
    required this.countForTab,
  });
  final double expandedHeight;
  final TabController tabController;
  final int Function(int) countForTab;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final bottomPad = context.sp(48) + context.sp(10) + 12;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bgSurface,
        border: Border(
          bottom: BorderSide(color: AppColors.borderSubtle),
        ),
      ),
      padding: EdgeInsets.only(
        top: top + 10,
        left: context.sp(22),
        right: context.sp(22),
        bottom: bottomPad, // room for tab bar (dynamic to avoid overflow)
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // ── top row ────────────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'CASE RECORDS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.oswald(
                    fontSize: context.sp(10.5),
                    letterSpacing: 2.8,
                    color: AppColors.brandPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: tabController,
                builder: (_, __) {
                  final index = tabController.index;
                  const labels = ['Resolved', 'Unresolved', 'Cancelled'];
                  final count = countForTab(index);
                  return _PillBadge(
                    icon: Icons.folder_copy_rounded,
                    label: '$count ${labels[index]}',
                  );
                },
              ),
            ],
          ),
          SizedBox(height: context.sp(6)),
          // ── Main heading (large when expanded) ────────────────
          Text(
            'History',
            style: GoogleFonts.poppins(
              fontSize: context.sp(30),
              fontWeight: FontWeight.w700,
              color: kWhite,
              height: 1.05,
            ),
          ),
          SizedBox(height: context.sp(3)),
          Text(
            'Your complete patient case archive',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.manrope(
              fontSize: context.sp(12.5),
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.sp(10),
        vertical: context.sp(4),
      ),
      decoration: BoxDecoration(
        color: kCardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kCardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: context.sp(12), color: kNormal),
          SizedBox(width: context.sp(5)),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: context.sp(11),
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
    );
  }
}

// ── Tab bar ───────────────────────────────────────────────────────────────────
class _HistoryTabBar extends StatelessWidget {
  const _HistoryTabBar({required this.controller});

  final TabController controller;

  @override
  Widget build(BuildContext context) {
    final h = context.sp(48);
    return Container(
      height: h,
      margin: EdgeInsets.fromLTRB(
        context.sp(14),
        0,
        context.sp(14),
        context.sp(10),
      ),
      decoration: BoxDecoration(
        color: AppColors.bgSurfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: TabBar(
        controller: controller,
        isScrollable: context.sw < 420,
        tabAlignment: context.sw < 420 ? TabAlignment.start : TabAlignment.fill,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: AppColors.brandPrimary,
          borderRadius: BorderRadius.circular(12),
        ),
        labelStyle: GoogleFonts.manrope(
          fontSize: context.sp(11.5),
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: GoogleFonts.manrope(
          fontSize: context.sp(11.5),
          fontWeight: FontWeight.w500,
        ),
        labelColor: Colors.white,
        unselectedLabelColor: AppColors.textSecondary,
        tabs: [
          Tab(
            child: _TabItem(
              icon: Icons.check_circle_outline_rounded,
              label: 'Resolved',
              sp: context.sp,
            ),
          ),
          Tab(
            child: _TabItem(
              icon: Icons.pending_outlined,
              label: 'Unresolved',
              sp: context.sp,
            ),
          ),
          Tab(
            child: _TabItem(
              icon: Icons.cancel_outlined,
              label: 'Cancelled',
              sp: context.sp,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({required this.icon, required this.label, required this.sp});

  final IconData icon;
  final String label;
  final double Function(double) sp;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: sp(13)),
        SizedBox(width: sp(4)),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

// ── Case list ─────────────────────────────────────────────────────────────────
class _CaseList extends StatelessWidget {
  const _CaseList({required this.cases});

  final List<CaseModel> cases;

  @override
  Widget build(BuildContext context) {
    if (cases.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_open_rounded,
              size: context.sp(52),
              color: AppColors.textMuted,
            ),
            SizedBox(height: context.sp(12)),
            Text(
              'No cases found',
              style: GoogleFonts.manrope(
                fontSize: context.sp(15),
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        context.sp(14),
        context.sp(10),
        context.sp(14),
        context.sp(32),
      ),
      itemCount: cases.length,
      itemBuilder: (context, i) => _CaseCard(caseModel: cases[i]),
    );
  }
}

// ── Case card ─────────────────────────────────────────────────────────────────
class _CaseCard extends StatelessWidget {
  const _CaseCard({required this.caseModel});

  final CaseModel caseModel;

  Color get _typeColor =>
      caseModel.type == CaseType.emergency ? kEmergency : kNormal;

  IconData get _typeIcon => caseModel.type == CaseType.emergency
      ? Icons.local_hospital_rounded
      : Icons.healing_rounded;

  String get _typeLabel =>
      caseModel.type == CaseType.emergency ? 'Emergency' : 'Normal';

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: context.sp(13)),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(context.sp(18)),
        border: Border.all(color: kCardBorder, width: 1.1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x090F1E36),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.sp(18)),
        child: Stack(
          children: [
            // ── colour strip ──────────────────────────────────
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(
                width: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_typeColor, _typeColor.withOpacity(0.2)],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                context.sp(20),
                context.sp(14),
                context.sp(14),
                context.sp(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Row 1: ID + badge ─────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        caseModel.consultationId,
                        style: GoogleFonts.oswald(
                          fontSize: context.sp(11.5),
                          letterSpacing: 1.5,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      _Badge(
                        icon: _typeIcon,
                        label: _typeLabel,
                        color: _typeColor,
                      ),
                    ],
                  ),
                  SizedBox(height: context.sp(7)),
                  // ── Patient name ───────────────────────────────
                  Text(
                    caseModel.patientName,
                    style: GoogleFonts.poppins(
                      fontSize: context.sp(16.5),
                      fontWeight: FontWeight.w600,
                      color: kWhite,
                    ),
                  ),
                  SizedBox(height: context.sp(3)),
                  // ── Diagnosis ──────────────────────────────────
                  Text(
                    caseModel.diagnosis,
                    style: GoogleFonts.manrope(
                      fontSize: context.sp(12.5),
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  SizedBox(height: context.sp(13)),
                  // ── Row 3: date + time + status ────────────────
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: context.sp(12),
                        color: AppColors.textMuted,
                      ),
                      SizedBox(width: context.sp(5)),
                      Text(
                        caseModel.date,
                        style: GoogleFonts.inter(
                          fontSize: context.sp(11.5),
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(width: context.sp(12)),
                      Icon(
                        Icons.access_time_rounded,
                        size: context.sp(12),
                        color: AppColors.textMuted,
                      ),
                      SizedBox(width: context.sp(5)),
                      Text(
                        caseModel.time,
                        style: GoogleFonts.inter(
                          fontSize: context.sp(11.5),
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      _StatusChip(status: caseModel.status),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Small badge (Emergency / Normal) ─────────────────────────────────────────
class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.sp(9),
        vertical: context.sp(3.5),
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: context.sp(10.5), color: color),
          SizedBox(width: context.sp(4)),
          Text(
            label,
            style: GoogleFonts.oswald(
              fontSize: context.sp(10.5),
              letterSpacing: 0.8,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Status chip ───────────────────────────────────────────────────────────────
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  // Resolved  → teal green
  // Unresolved → amber
  // Cancelled  → soft red-pink
  Color get _color {
    switch (status) {
      case 'Resolved':
        return AppColors.statusSuccess;
      case 'Unresolved':
        return AppColors.statusWarning;
      case 'Cancelled':
        return AppColors.statusDanger;
      default:
        return AppColors.textSecondary;
    }
  }

  Color get _bgColor => _color.withOpacity(0.12);
  Color get _borderColor => _color.withOpacity(0.35);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.sp(8),
        vertical: context.sp(3),
      ),
      decoration: BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: context.sp(6),
            height: context.sp(6),
            decoration: BoxDecoration(
              color: _color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _color.withOpacity(0.6),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          SizedBox(width: context.sp(5)),
          Text(
            status,
            style: GoogleFonts.inter(
              fontSize: context.sp(10.5),
              fontWeight: FontWeight.w600,
              color: _color,
            ),
          ),
        ],
      ),
    );
  }
}
