import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../models/admin_audit_log_model.dart';
import '../../models/monthly_financial_plan.dart';
import '../../models/user_model.dart';
import '../../utils/constants.dart';
import '../../widgets/app_snackbar.dart';
import '../services/admin_web_service.dart';
import '../widgets/admin_governance_widgets.dart';

/// Tính khoảng chia trục Y động cho biểu đồ tăng trưởng người dùng
/// nhằm tránh chồng chéo đường lưới và nhãn số khi lượng đăng ký tăng cao.
double computeAdminChartYInterval(double maxY) {
  return math.max(1, (maxY / 4).ceil()).toDouble();
}

/// Màn hình Dashboard Tổng quan (Admin Overview) trên Admin Web Portal.
/// - Lấy danh sách người dùng đã lọc sạch 7 trường phi tài chính qua `listUsersViaBackend` (Zero-Knowledge).
/// - Cache sẵn các Stream Firestore (`system_categories`, `admin_logs(limit: 25)`) trong `initState()`.
class AdminOverviewView extends StatefulWidget {
  final AdminWebService adminService;
  final String? currentAdminUid;
  final Map<String, dynamic>? tokenClaimsOverride;
  final ValueChanged<int>? onNavigateTab;

  const AdminOverviewView({
    super.key,
    required this.adminService,
    this.currentAdminUid,
    this.tokenClaimsOverride,
    this.onNavigateTab,
  });

  @override
  State<AdminOverviewView> createState() => _AdminOverviewViewState();
}

class _AdminOverviewViewState extends State<AdminOverviewView> {
  late Stream<List<SystemCategoryTemplate>> _categoriesStream;
  late Stream<List<AdminAuditLog>> _logsStream;

  List<AppUser> _users = const <AppUser>[];
  bool _isLoadingUsers = true;
  bool _isRefreshing = false;
  Object? _usersError;

  late int _selectedYear;
  late int _selectedHalf;
  late int _selectedMonthIndex;
  int? _touchedBarIndex;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedYear = now.year;
    _selectedHalf = now.month <= 6 ? 1 : 2;
    _selectedMonthIndex = _defaultMonthIndexFor(_selectedYear, _selectedHalf);
    _initStreams();
    _loadUsers();
  }

  int _defaultMonthIndexFor(int year, int half) {
    final now = DateTime.now();
    if (year == now.year) {
      final currentHalf = now.month <= 6 ? 1 : 2;
      if (half == currentHalf) {
        return (now.month - 1) % 6;
      }
    }
    return 0;
  }

  @override
  void didUpdateWidget(covariant AdminOverviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.adminService != widget.adminService) {
      _initStreams();
      _loadUsers();
    }
  }

  void _initStreams() {
    final firestore = widget.adminService.firestoreService;
    _categoriesStream = firestore.streamSystemCategoryTemplates();
    _logsStream = firestore.streamAdminAuditLogs(limit: 25);
  }

  void _retryLogsStream() {
    setState(() {
      _logsStream =
          widget.adminService.firestoreService.streamAdminAuditLogs(limit: 25);
    });
  }

  Future<void> _loadUsers({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoadingUsers = true;
        _usersError = null;
      });
    } else {
      setState(() => _isRefreshing = true);
    }

    try {
      final fetched = await widget.adminService.listUsersViaBackend(
        adminUid: widget.currentAdminUid,
        tokenClaimsOverride: widget.tokenClaimsOverride,
      );
      if (!mounted) return;
      setState(() {
        _users = fetched;
        _isLoadingUsers = false;
        _isRefreshing = false;
        _usersError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingUsers = false;
        _isRefreshing = false;
        if (_users.isEmpty) {
          _usersError = e;
        }
      });
      if (silent && _users.isNotEmpty) {
        AppSnackbar.show(
          context,
          'Không thể làm mới danh sách tài khoản: ${formatAdminErrorMessage(e)}',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingUsers && _users.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_usersError != null && _users.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: AdminErrorStateCard(
          error: _usersError!,
          onRetry: _loadUsers,
        ),
      );
    }

    return StreamBuilder<List<SystemCategoryTemplate>>(
      stream: _categoriesStream,
      builder: (context, catSnap) {
        final categories = catSnap.data ?? const <SystemCategoryTemplate>[];

        return StreamBuilder<List<AdminAuditLog>>(
          stream: _logsStream,
          builder: (context, logSnap) {
            final logs = logSnap.data ?? const <AdminAuditLog>[];
            final metrics = widget.adminService.computeDashboardMetrics(
              users: _users,
              categories: categories,
              logs: logs,
              selectedYear: _selectedYear,
              selectedHalf: _selectedHalf,
            );
            final availableYears = widget.adminService.availableGrowthYears(
              users: _users,
            );

            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AdminColors.cardBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: AdminColors.emerald,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  'Dữ liệu thời gian thực · Zero-Knowledge Privacy',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: AdminColors.inkSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        key: const ValueKey('admin_overview_refresh_btn'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AdminColors.inkPrimary,
                          side: const BorderSide(color: AdminColors.cardBorder),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _isRefreshing
                            ? null
                            : () => _loadUsers(silent: true),
                        icon: _isRefreshing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AdminColors.blue,
                                ),
                              )
                            : const Icon(
                                Icons.refresh_rounded,
                                size: 17,
                                color: AdminColors.blue,
                              ),
                        label: Text(
                          'Làm mới',
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 1. 4 Thẻ KPI Tổng quan Vận hành
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 820;
                      final cardWidth = isWide
                          ? (constraints.maxWidth - 42) / 4
                          : (constraints.maxWidth >= 480
                              ? (constraints.maxWidth - 14) / 2
                              : constraints.maxWidth);

                      return Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: [
                          SizedBox(
                            width: cardWidth,
                            child: _buildKpiCard(
                              key: const ValueKey('kpi_total_users'),
                              title: 'Tổng số tài khoản',
                              value: '${metrics.totalUsers}',
                              subtitle:
                                  '${metrics.adminUsers} Quản trị viên · ${metrics.totalUsers - metrics.adminUsers} Người dùng',
                              icon: Icons.groups_rounded,
                              accentColor: AdminColors.blue,
                              iconBackgroundColor: AdminColors.blueSoftBg,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _buildKpiCard(
                              key: const ValueKey('kpi_active_users'),
                              title: 'Tài khoản hoạt động',
                              value: '${metrics.activeUsers}',
                              subtitle: 'Đang có quyền truy cập bình thường',
                              icon: Icons.verified_user_rounded,
                              accentColor: AdminColors.emerald,
                              iconBackgroundColor: AdminColors.emeraldSoftBg,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _buildKpiCard(
                              key: const ValueKey('kpi_locked_users'),
                              title: 'Tài khoản bị khóa',
                              value: '${metrics.lockedUsers}',
                              subtitle: 'Đã vô hiệu hóa quyền đăng nhập',
                              icon: Icons.lock_rounded,
                              accentColor: AdminColors.crimson,
                              iconBackgroundColor: AdminColors.crimsonSoftBg,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _buildKpiCard(
                              key: const ValueKey('kpi_system_categories'),
                              title: 'Danh mục hệ thống',
                              value: '${metrics.totalSystemCategories}',
                              subtitle:
                                  '${metrics.activeSystemCategories} hiển thị · ${metrics.hiddenSystemCategories} đang ẩn',
                              icon: Icons.grid_view_rounded,
                              accentColor: AdminColors.indigo,
                              iconBackgroundColor: AdminColors.indigoSoftBg,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 18),

                  // 2. Biểu đồ tăng trưởng người dùng theo thời gian
                  _buildUserGrowthChartCard(
                    metrics.monthlyGrowth,
                    availableYears,
                  ),
                  const SizedBox(height: 18),

                  // 3. Hai bảng dữ liệu thực tế cân đối 50/50: Tài khoản đăng ký gần đây & Nhật ký quản trị gần đây
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= 900) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 1,
                              child: _buildRecentUsersCard(
                                metrics.recentUsers,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 1,
                              child: _buildRecentAuditLogsCard(
                                metrics.recentLogs,
                                logsError: logSnap.error,
                              ),
                            ),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          _buildRecentUsersCard(metrics.recentUsers),
                          const SizedBox(height: 16),
                          _buildRecentAuditLogsCard(
                            metrics.recentLogs,
                            logsError: logSnap.error,
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildKpiCard({
    required Key key,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required Color iconBackgroundColor,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.all(18),
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: iconBackgroundColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accentColor, size: 23),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AdminColors.inkSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      value,
                      style: GoogleFonts.inter(
                        fontSize: 28,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        color: AdminColors.inkPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 1,
            color: AdminColors.cardBorder.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 9),
          Text(
            subtitle,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: AdminColors.inkSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildUserGrowthChartCard(
    List<AdminGrowthBucket> buckets,
    List<int> availableYears,
  ) {
    final maxNew = buckets.fold<int>(
      0,
      (prev, b) => b.newUsersCount > prev ? b.newUsersCount : prev,
    );
    final totalNewInHalf = buckets.fold<int>(
      0,
      (prev, b) => prev + b.newUsersCount,
    );
    final hasAnyData = maxNew > 0;
    final maxY =
        (maxNew < 4 ? 4 : maxNew + math.max(1, (maxNew * 0.2).ceil()))
            .toDouble();
    final yInterval = computeAdminChartYInterval(maxY);
    final safeSelectedIdx =
        buckets.isEmpty ? 0 : _selectedMonthIndex.clamp(0, buckets.length - 1);
    final selectedBucket =
        buckets.isEmpty ? null : buckets[safeSelectedIdx];
    final selectedMonthNumber =
        (_selectedHalf == 1 ? 1 : 7) + safeSelectedIdx;
    final now = DateTime.now();
    final isSelectedCurrentMonth =
        _selectedYear == now.year && selectedMonthNumber == now.month;

    return Container(
      key: const ValueKey('admin_user_growth_chart_card'),
      padding: const EdgeInsets.all(20),
      decoration: AdminColors.elevatedCard(radius: 16),
      child: LayoutBuilder(
        builder: (context, cardConstraints) {
          final isWideHeader = cardConstraints.maxWidth >= 680;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AdminColors.blueSoftBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.bar_chart_rounded,
                            size: 20,
                            color: AdminColors.blue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Biểu đồ tăng trưởng người dùng theo thời gian',
                                style: GoogleFonts.inter(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: AdminColors.inkPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Theo tháng đăng ký (users.createdAt) · Chạm hoặc trỏ chuột vào cột để xem chi tiết',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: AdminColors.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _buildGrowthYearMenu(availableYears),
                ],
              ),
              const SizedBox(height: 12),
              if (isWideHeader)
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AdminColors.blueSoftBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AdminColors.blue,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Đăng ký mới trong kỳ: $totalNewInHalf tài khoản',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AdminColors.blue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 360,
                      child: _buildGrowthHalfSelector(),
                    ),
                  ],
                )
              else
                _buildGrowthHalfSelector(),
              const SizedBox(height: 18),
              SizedBox(
                height: 205,
                child: BarChart(
                  BarChartData(
                    maxY: maxY,
                    minY: 0,
                    alignment: BarChartAlignment.spaceAround,
                    barTouchData: BarTouchData(
                      enabled: true,
                      handleBuiltInTouches: true,
                      allowTouchBarBackDraw: true,
                      mouseCursorResolver: (event, response) =>
                          response?.spot != null
                              ? SystemMouseCursors.click
                              : SystemMouseCursors.basic,
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => AppColors.slate900,
                        tooltipRoundedRadius: 8,
                        tooltipPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        tooltipMargin: 10,
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          if (groupIndex < 0 || groupIndex >= buckets.length) {
                            return null;
                          }
                          final b = buckets[groupIndex];
                          return BarTooltipItem(
                            'Tháng ${b.monthKey}\n',
                            GoogleFonts.inter(
                              color: AppColors.slate300,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                            children: [
                              TextSpan(
                                text: '${b.newUsersCount} tài khoản mới\n',
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text:
                                    'Tổng tích lũy: ${b.cumulativeUsersCount}',
                                style: GoogleFonts.inter(
                                  color: AdminColors.blueLight,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      touchCallback: (event, response) {
                        final touchedIndex =
                            response?.spot?.touchedBarGroupIndex;
                        if (event is FlTapUpEvent &&
                            touchedIndex != null &&
                            touchedIndex >= 0 &&
                            touchedIndex < buckets.length) {
                          setState(() {
                            _selectedMonthIndex = touchedIndex;
                            _touchedBarIndex = touchedIndex;
                          });
                        } else if (event.isInterestedForInteractions) {
                          if (_touchedBarIndex != touchedIndex) {
                            setState(() => _touchedBarIndex = touchedIndex);
                          }
                        } else if (_touchedBarIndex != null) {
                          setState(() => _touchedBarIndex = null);
                        }
                      },
                    ),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: yInterval,
                      getDrawingHorizontalLine: (_) => const FlLine(
                        color: AdminColors.cardBorder,
                        strokeWidth: 1,
                        dashArray: [4, 4],
                      ),
                    ),
                    borderData: FlBorderData(
                      show: true,
                      border: const Border(
                        bottom: BorderSide(color: AdminColors.cardBorder),
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: maxY >= 1000 ? 44 : 36,
                          interval: yInterval,
                          getTitlesWidget: (val, _) {
                            if (val % 1 != 0) return const SizedBox.shrink();
                            return Text(
                              val.toInt().toString(),
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AdminColors.inkSecondary,
                              ),
                            );
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 34,
                          getTitlesWidget: (val, _) {
                            final idx = val.toInt();
                            if (idx < 0 || idx >= buckets.length) {
                              return const SizedBox.shrink();
                            }
                            final isSelected = idx == safeSelectedIdx;
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () =>
                                    setState(() => _selectedMonthIndex = idx),
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isSelected ? 9 : 5,
                                    vertical: 3,
                                  ),
                                  decoration: isSelected
                                      ? BoxDecoration(
                                          color: AdminColors.blueSoftBg,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        )
                                      : null,
                                  child: Text(
                                    buckets[idx].monthKey,
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? AdminColors.blue
                                          : AdminColors.inkSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: List.generate(buckets.length, (index) {
                      final b = buckets[index];
                      final isHighlighted = index == safeSelectedIdx ||
                          index == _touchedBarIndex;
                      final gradientColors = isHighlighted
                          ? const [AdminColors.blueLight, AdminColors.blue]
                          : [
                              AdminColors.blueLight
                                  .withValues(alpha: hasAnyData ? 0.58 : 0.30),
                              AdminColors.blue
                                  .withValues(alpha: hasAnyData ? 0.68 : 0.35),
                            ];
                      return BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: b.newUsersCount.toDouble(),
                            width: 30,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: gradientColors,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            backDrawRodData: BackgroundBarChartRodData(
                              show: true,
                              toY: maxY,
                              color: isHighlighted
                                  ? AdminColors.blueSoftBg.withValues(alpha: 0.7)
                                  : AdminColors.subtleSurface,
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
              if (selectedBucket != null) ...[
                const SizedBox(height: 14),
                _buildSelectedMonthSummaryStrip(
                  bucket: selectedBucket,
                  isCurrentMonth: isSelectedCurrentMonth,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildGrowthYearMenu(List<int> availableYears) {
    final currentYear = DateTime.now().year;
    final years = availableYears.contains(_selectedYear)
        ? availableYears
        : (<int>{...availableYears, _selectedYear}.toList()..sort());

    return Container(
      key: const ValueKey('admin_growth_year_dropdown'),
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: AdminColors.subtleSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.calendar_month_rounded,
            size: 16,
            color: AdminColors.blue,
          ),
          const SizedBox(width: 6),
          DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _selectedYear,
              isDense: true,
              borderRadius: BorderRadius.circular(10),
              dropdownColor: Colors.white,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: AdminColors.inkSecondary,
              ),
              style: GoogleFonts.inter(
                color: AdminColors.inkPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              items: [
                for (final year in years)
                  DropdownMenuItem<int>(
                    value: year,
                    child: Text(
                      year == currentYear ? '$year (Hiện tại)' : '$year',
                    ),
                  ),
              ],
              onChanged: (year) {
                if (year == null || year == _selectedYear) return;
                setState(() {
                  _selectedYear = year;
                  _selectedMonthIndex =
                      _defaultMonthIndexFor(year, _selectedHalf);
                  _touchedBarIndex = null;
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrowthHalfSelector() {
    final now = DateTime.now();
    final isCurrentYear = _selectedYear == now.year;
    final currentHalf = now.month <= 6 ? 1 : 2;

    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AdminColors.controlFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.cardBorder),
      ),
      child: Row(
        children: [
          _buildHalfOption(
            key: const ValueKey('admin_growth_half_1'),
            label: '6 tháng đầu (T1–T6)',
            isRealtimeCurrent: isCurrentYear && currentHalf == 1,
            value: 1,
          ),
          _buildHalfOption(
            key: const ValueKey('admin_growth_half_2'),
            label: '6 tháng cuối (T7–T12)',
            isRealtimeCurrent: isCurrentYear && currentHalf == 2,
            value: 2,
          ),
        ],
      ),
    );
  }

  Widget _buildHalfOption({
    required Key key,
    required String label,
    required bool isRealtimeCurrent,
    required int value,
  }) {
    final isSelected = _selectedHalf == value;
    return Expanded(
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          if (isSelected) return;
          setState(() {
            _selectedHalf = value;
            _selectedMonthIndex = _defaultMonthIndexFor(_selectedYear, value);
            _touchedBarIndex = null;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? AdminColors.blue : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AdminColors.blue.withValues(alpha: 0.24),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: GoogleFonts.inter(
                      color:
                          isSelected ? Colors.white : AdminColors.inkSecondary,
                      fontSize: 12,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
              if (isRealtimeCurrent) ...[
                const SizedBox(width: 5),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : AdminColors.blue,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedMonthSummaryStrip({
    required AdminGrowthBucket bucket,
    required bool isCurrentMonth,
  }) {
    return Container(
      key: const ValueKey('admin_growth_selected_summary'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AdminColors.subtleSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminColors.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_today_rounded,
                size: 14,
                color: AdminColors.blue,
              ),
              const SizedBox(width: 6),
              Text(
                'Tháng ${bucket.monthKey}',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AdminColors.inkPrimary,
                ),
              ),
              if (isCurrentMonth) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AdminColors.blueSoftBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'Hiện tại',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.blue,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildGrowthMetricTile(
                  dotColor: AdminColors.blue,
                  label: 'Đăng ký mới trong tháng',
                  value: '${bucket.newUsersCount} tài khoản',
                  valueColor: AdminColors.blue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildGrowthMetricTile(
                  dotColor: AdminColors.emerald,
                  label: 'Tổng tích lũy đến cuối tháng',
                  value: '${bucket.cumulativeUsersCount} tài khoản',
                  valueColor: AdminColors.emerald,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGrowthMetricTile({
    required Color dotColor,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AdminColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AdminColors.inkSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentUsersCard(List<AppUser> recentUsers) {
    return Container(
      key: const ValueKey('admin_recent_users_card'),
      padding: const EdgeInsets.all(20),
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AdminColors.blueSoftBg,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.people_alt_rounded,
                        size: 18,
                        color: AdminColors.blue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Tài khoản đăng ký gần đây',
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AdminColors.inkPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onNavigateTab != null)
                TextButton.icon(
                  onPressed: () => widget.onNavigateTab!(1),
                  icon: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 15,
                    color: AdminColors.blue,
                  ),
                  iconAlignment: IconAlignment.end,
                  label: Text(
                    'Xem tất cả',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AdminColors.blue,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (recentUsers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'Chưa có tài khoản nào trên hệ thống.',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: AdminColors.inkSecondary,
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: recentUsers.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 18, color: AdminColors.cardBorder),
              itemBuilder: (context, index) {
                final u = recentUsers[index];
                return Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: u.isLocked
                            ? AdminColors.crimsonSoftBg
                            : AdminColors.blueSoftBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        u.isLocked
                            ? Icons.lock_outline_rounded
                            : Icons.person_rounded,
                        size: 19,
                        color: u.isLocked
                            ? AdminColors.crimson
                            : AdminColors.blue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            u.name.isNotEmpty ? u.name : 'Người dùng',
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AdminColors.inkPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            u.email,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AdminColors.inkSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: u.isLocked
                                ? AdminColors.crimsonSoftBg
                                : AdminColors.emeraldSoftBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: u.isLocked
                                      ? AdminColors.crimson
                                      : AdminColors.emerald,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                u.isLocked ? 'Đã khóa' : 'Hoạt động',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: u.isLocked
                                      ? AdminColors.crimson
                                      : AdminColors.emerald,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('dd/MM/yyyy').format(u.createdAt),
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AdminColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  ({IconData icon, Color color, Color background}) _auditLogVisual(
    String action,
  ) {
    final upper = action.toUpperCase();
    if (upper.startsWith('LOCK')) {
      return (
        icon: Icons.lock_rounded,
        color: AdminColors.crimson,
        background: AdminColors.crimsonSoftBg,
      );
    }
    if (upper.startsWith('UNLOCK')) {
      return (
        icon: Icons.lock_open_rounded,
        color: AdminColors.emerald,
        background: AdminColors.emeraldSoftBg,
      );
    }
    if (upper.startsWith('DELETE')) {
      return (
        icon: Icons.delete_outline_rounded,
        color: AdminColors.crimson,
        background: AdminColors.crimsonSoftBg,
      );
    }
    if (upper.startsWith('CREATE') || upper.startsWith('SEED')) {
      return (
        icon: Icons.add_circle_outline_rounded,
        color: AdminColors.blue,
        background: AdminColors.blueSoftBg,
      );
    }
    if (upper.startsWith('HIDE') || upper.startsWith('DEACTIVATE')) {
      return (
        icon: Icons.visibility_off_outlined,
        color: AdminColors.amber,
        background: AdminColors.amberSoftBg,
      );
    }
    return (
      icon: Icons.edit_note_rounded,
      color: AdminColors.indigo,
      background: AdminColors.indigoSoftBg,
    );
  }

  Widget _buildRecentAuditLogsCard(
    List<AdminAuditLog> recentLogs, {
    Object? logsError,
  }) {
    return Container(
      key: const ValueKey('admin_recent_logs_card'),
      padding: const EdgeInsets.all(20),
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AdminColors.blueSoftBg,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: AdminColors.blue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Nhật ký quản trị gần đây',
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AdminColors.inkPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onNavigateTab != null)
                TextButton.icon(
                  onPressed: () => widget.onNavigateTab!(4),
                  icon: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 15,
                    color: AdminColors.blue,
                  ),
                  iconAlignment: IconAlignment.end,
                  label: Text(
                    'Xem toàn bộ log',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AdminColors.blue,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (logsError != null && recentLogs.isEmpty)
            AdminErrorStateCard(
              error: logsError,
              onRetry: _retryLogsStream,
            )
          else if (recentLogs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'Chưa có thao tác quản trị nào được ghi nhận.',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: AdminColors.inkSecondary,
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: recentLogs.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 18, color: AdminColors.cardBorder),
              itemBuilder: (context, index) {
                final log = recentLogs[index];
                final visual = _auditLogVisual(log.action);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: visual.background,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        visual.icon,
                        size: 18,
                        color: visual.color,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            log.actionDisplayLabel,
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AdminColors.inkPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            log.details.isNotEmpty
                                ? log.details
                                : 'Đối tượng: ${log.targetLabel}',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AdminColors.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Admin: ${log.adminEmail.isNotEmpty ? log.adminEmail : log.adminId} · ${DateFormat('dd/MM/yyyy HH:mm').format(log.createdAt)}',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AdminColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
