import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/category_model.dart';
import '../../models/notification_model.dart';
import '../../models/support_ticket_model.dart';
import '../../models/transaction_model.dart';
import '../../models/user_model.dart';
import '../../models/wallet_model.dart';
import '../../services/firestore_service.dart';
import '../../services/local_notification_service.dart';
import '../../services/support_service.dart';
import '../../utils/category_icons.dart';
import '../../utils/category_localization_helper.dart';
import '../../utils/constants.dart';
import '../../utils/formatters.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_empty_state.dart';
import '../../widgets/dashboard_chart.dart';
import '../../widgets/stream_error_widget.dart';
import '../../widgets/transaction_card.dart';
import '../ai/ai_insight_screen.dart';
import '../ai/ai_report_screen.dart';
import '../notification_screen.dart';
import 'add_transaction_screen.dart';
import 'transaction_detail_screen.dart';
import 'transaction_list_screen.dart';

/// Trang chủ FinAI Dashboard - Hiện đại, Khoa học, Chống tràn số tiền lớn, Hỗ trợ Danh mục Thu & Chi.
class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({super.key});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen>
    with WidgetsBindingObserver {
  late int _selectedYear;
  late int _selectedHalf;
  int _selectedMonthIndex = 0;
  String _selectedCategoryType = 'expense'; // 'expense' hoặc 'income'
  bool _isBalanceVisible = true;

  final _firestoreService = FirestoreService();
  final _supportService = SupportService();
  late final String _uid;
  late final Stream<AppUser?> _userStream;
  late final Stream<List<Wallet>> _walletsStream;
  late final Stream<List<Category>> _categoriesStream;
  late final Stream<List<AppTransaction>> _currentMonthTxStream;
  late final Stream<List<AppNotification>> _notificationsStream;
  late final Stream<List<SupportTicket>> _unreadSupportStream;
  late Stream<List<AppTransaction>> _sixMonthTxStream;

  // Cache dữ liệu lịch sử để khi đổi năm/kỳ không bao giờ bị chớp trắng màn hình
  List<AppTransaction>? _cachedHistory;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = DateTime.now();
    _selectedYear = now.year;
    _selectedHalf = now.month <= 6 ? 1 : 2;
    _selectedMonthIndex = _defaultMonthIndexFor(_selectedYear, _selectedHalf);

    _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _userStream = _firestoreService.streamUserProfile(_uid);
    _walletsStream = _firestoreService.streamWallets(_uid);
    _categoriesStream = _firestoreService.streamCategories(_uid);
    _notificationsStream = _firestoreService.streamNotifications(_uid);
    _unreadSupportStream = _supportService.streamUnreadUserTickets(_uid);
    _currentMonthTxStream = _firestoreService.streamTransactions(
      _uid,
      from: DateTime(now.year, now.month, 1),
    );
    _sixMonthTxStream = _firestoreService.streamTransactions(
      _uid,
      from: _filterFrom,
      to: _filterTo,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      LocalNotificationService().consumePendingPayloadIfAny();
      if (_uid.isNotEmpty) {
        _firestoreService.syncRecurringNotifications(_uid);
      }
    });
  }

  /// Tính toán vị trí tháng mặc định chuẩn theo thời gian thực
  int _defaultMonthIndexFor(int year, int half) {
    final now = DateTime.now();
    if (year == now.year) {
      final firstMonth = half == 1 ? 1 : 7;
      final offset = now.month - firstMonth;
      if (offset >= 0 && offset <= 5) return offset;
      return half == 1 ? 5 : 0;
    }
    return 0;
  }

  DateTime get _filterFrom =>
      DateTime(_selectedYear, _selectedHalf == 1 ? 1 : 7, 1);

  DateTime get _filterTo => _selectedHalf == 1
      ? DateTime(_selectedYear, 6, 30, 23, 59, 59)
      : DateTime(_selectedYear, 12, 31, 23, 59, 59);

  DateTime get _selectedMonthDate {
    final firstMonth = _selectedHalf == 1 ? 1 : 7;
    return DateTime(_selectedYear, firstMonth + _selectedMonthIndex, 1);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _uid.isNotEmpty) {
      _firestoreService.syncRecurringNotifications(_uid);
    }
  }

  void _refreshSixMonthStream() {
    _sixMonthTxStream = _firestoreService.streamTransactions(
      _uid,
      from: _filterFrom,
      to: _filterTo,
    );
  }

  Future<void> _handleRefresh() async {
    setState(() {
      _refreshSixMonthStream();
    });
    if (_uid.isNotEmpty) {
      await _firestoreService.syncRecurringNotifications(_uid);
    }
    await Future.delayed(const Duration(milliseconds: 350));
  }

  Map<String, List<double>> _buildSixMonthData(List<AppTransaction> txs) {
    final income = <double>[];
    final expense = <double>[];
    final firstMonth = _selectedHalf == 1 ? 1 : 7;

    for (var index = 0; index < 6; index++) {
      final from = DateTime(_selectedYear, firstMonth + index, 1);
      final to = DateTime(_selectedYear, firstMonth + index + 1, 1);
      final monthlyTx = txs.where(
        (tx) => !tx.date.isBefore(from) && tx.date.isBefore(to),
      );
      income.add(
        monthlyTx
                .where((tx) => tx.type == 'income')
                .fold<double>(0, (sum, tx) => sum + tx.amount) /
            1e6,
      );
      expense.add(
        monthlyTx
                .where((tx) => tx.type == 'expense')
                .fold<double>(0, (sum, tx) => sum + tx.amount) /
            1e6,
      );
    }
    return {'income': income, 'expense': expense};
  }

  List<String> _buildMonthLabels() {
    final firstMonth = _selectedHalf == 1 ? 1 : 7;
    return [
      for (var index = 0; index < 6; index++)
        context.tr('home_chart_month_${firstMonth + index}'),
    ];
  }

  List<AppTransaction> _transactionsForSelectedMonth(
    List<AppTransaction> txs,
  ) {
    final from = _selectedMonthDate;
    final to = DateTime(from.year, from.month + 1, 1);
    return txs
        .where((tx) => !tx.date.isBefore(from) && tx.date.isBefore(to))
        .toList();
  }

  /// Điều hướng mượt mà với hiệu ứng chuyển trang Fintech
  Future<T?> _navigateTo<T>(BuildContext context, Widget screen) {
    return Navigator.of(context).push<T>(
      PageRouteBuilder<T>(
        pageBuilder: (context, animation, secondaryAnimation) => screen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.06, 0.0),
              end: Offset.zero,
            ).animate(curved),
            child: FadeTransition(
              opacity: curved,
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    return Scaffold(
      backgroundColor: context.appBackground,
      body: Stack(
        children: [
          if (isDark)
            Positioned.fill(
              child: IgnorePointer(
                child: Stack(
                  children: [
                    Positioned(
                      top: -110,
                      left: -80,
                      child: Container(
                        width: 320,
                        height: 320,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.neonCyan.withValues(alpha: 0.13),
                              AppColors.neonCyan.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 140,
                      right: -100,
                      child: Container(
                        width: 340,
                        height: 340,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.violetGlow.withValues(alpha: 0.14),
                              AppColors.violetGlow.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: -90,
                      left: -60,
                      child: Container(
                        width: 280,
                        height: 280,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.emeraldGlow.withValues(alpha: 0.08),
                              AppColors.emeraldGlow.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SafeArea(
            child: StreamBuilder<AppUser?>(
          stream: _userStream,
          builder: (context, userSnapshot) {
            if (userSnapshot.hasError) {
              return StreamErrorWidget(error: userSnapshot.error.toString());
            }

            return StreamBuilder<List<Wallet>>(
              stream: _walletsStream,
              builder: (context, walletSnapshot) {
                if (walletSnapshot.hasError) {
                  return StreamErrorWidget(
                    error: walletSnapshot.error.toString(),
                  );
                }
                final wallets = walletSnapshot.data ?? [];
                final balance = wallets
                    .where((wallet) => wallet.isActive)
                    .fold<double>(0, (sum, wallet) => sum + wallet.balance);

                return StreamBuilder<List<Category>>(
                  stream: _categoriesStream,
                  builder: (context, categorySnapshot) {
                    if (categorySnapshot.hasError) {
                      return StreamErrorWidget(
                        error: categorySnapshot.error.toString(),
                      );
                    }

                    final categories = categorySnapshot.data ?? [];

                    return StreamBuilder<List<AppTransaction>>(
                      stream: _currentMonthTxStream,
                      builder: (context, currentMonthSnapshot) {
                        if (currentMonthSnapshot.hasError) {
                          return StreamErrorWidget(
                            error: currentMonthSnapshot.error.toString(),
                          );
                        }

                        final currentMonthTransactions =
                            currentMonthSnapshot.data ?? [];
                        final income = currentMonthTransactions
                            .where((tx) => tx.type == 'income')
                            .fold<double>(0, (sum, tx) => sum + tx.amount);
                        final expense = currentMonthTransactions
                            .where((tx) => tx.type == 'expense')
                            .fold<double>(0, (sum, tx) => sum + tx.amount);

                        // StreamBuilder riêng cho dữ liệu biểu đồ xu hướng 6 tháng
                        return StreamBuilder<List<AppTransaction>>(
                          stream: _sixMonthTxStream,
                          builder: (context, historySnapshot) {
                            if (historySnapshot.hasData) {
                              _cachedHistory = historySnapshot.data;
                            }
                            final history = _cachedHistory ?? [];

                            return _buildDashboardContent(
                              user: userSnapshot.data,
                              wallets: wallets,
                              balance: balance,
                              income: income,
                              expense: expense,
                              history: history,
                              recentTransactions: currentMonthTransactions,
                              categories: categories,
                              isHistoryLoading: !historySnapshot.hasData &&
                                  _cachedHistory == null,
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            );
          },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardContent({
    required AppUser? user,
    required List<Wallet> wallets,
    required double balance,
    required double income,
    required double expense,
    required List<AppTransaction> history,
    required List<AppTransaction> recentTransactions,
    required List<Category> categories,
    required bool isHistoryLoading,
  }) {
    final net = income - expense;
    final chartData = _buildSixMonthData(history);
    final selectedMonthTransactions = _transactionsForSelectedMonth(history);
    final selectedDate = _selectedMonthDate;
    final activeWalletsCount = wallets.where((w) => w.isActive).length;

    // Tính danh mục chi lớn nhất trong tháng hiện tại cho nhận định FinAI thực tế
    final currentExpenseTxs =
        recentTransactions.where((tx) => tx.type == 'expense');
    final currentExpTotals = <String, double>{};
    for (final tx in currentExpenseTxs) {
      final cat = categories
          .where((c) => c.categoryId == tx.categoryId)
          .firstOrNull;
      final label = cat != null
          ? CategoryLocalizationHelper.localizeNameWithContext(context, cat.name)
          : context.tr('common_other');
      currentExpTotals[label] = (currentExpTotals[label] ?? 0) + tx.amount;
    }
    String? topExpCategory;
    int topExpPct = 0;
    if (expense > 0 && currentExpTotals.isNotEmpty) {
      final topEntry = currentExpTotals.entries
          .reduce((a, b) => a.value >= b.value ? a : b);
      topExpCategory = topEntry.key;
      topExpPct = ((topEntry.value / expense) * 100).round().clamp(1, 100);
    }

    final visibleRecent = recentTransactions.take(4).toList();

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      color: context.appAccent,
      backgroundColor: context.appCard,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
        children: [
          _buildHeader(user),
          const SizedBox(height: 18),
          _buildBalanceHero(
            balance: balance,
            income: income,
            expense: expense,
            activeWalletsCount: activeWalletsCount,
          ),
          const SizedBox(height: 22),
          _sectionTitle(context.tr('home_quick_actions')),
          const SizedBox(height: 14),
          _buildQuickActions(),
          const SizedBox(height: 20),
          _buildMonthlyOverview(
            net: net,
            income: income,
            expense: expense,
            transactionCount: recentTransactions.length,
          ),
          const SizedBox(height: 18),
          _buildTrendPanel(
            chartData: chartData,
            monthLabels: _buildMonthLabels(),
            selectedTransactions: selectedMonthTransactions,
            selectedDate: selectedDate,
            isLoading: isHistoryLoading,
          ),
          const SizedBox(height: 18),
          _buildCategoryPanel(
            selectedMonthTransactions,
            categories,
            selectedDate,
          ),
          const SizedBox(height: 22),
          _sectionTitle(
            context.tr('home_recent_transactions'),
            actionText: context.tr('home_view_all'),
            onAction: () => _navigateTo(
              context,
              const TransactionListScreen(),
            ),
          ),
          const SizedBox(height: 10),
          if (visibleRecent.isEmpty)
            AppCard(
              padding: EdgeInsets.zero,
              borderRadius: AppColors.radiusCard,
              child: AppEmptyState(
                title: context.tr('home_no_transactions'),
                subtitle: context.tr('home_no_transactions_sub'),
                icon: Icons.receipt_long_outlined,
                actionText: context.tr('home_add_transaction'),
                onAction: _openNewTransaction,
              ),
            )
          else ...[
            AppCard(
              padding: EdgeInsets.zero,
              borderRadius: AppColors.radiusCard,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppColors.radiusCard),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < visibleRecent.length; i++) ...[
                      TransactionCard(
                        embedded: true,
                        transaction: visibleRecent[i],
                        wallet: wallets
                            .where((w) => w.walletId == visibleRecent[i].walletId)
                            .firstOrNull,
                        onTap: () => _navigateTo(
                          context,
                          TransactionDetailScreen(
                            transaction: visibleRecent[i],
                          ),
                        ),
                        category: categories
                            .where((category) =>
                                category.categoryId ==
                                visibleRecent[i].categoryId)
                            .firstOrNull,
                      ),
                      if (i < visibleRecent.length - 1)
                        Divider(
                          height: 1,
                          indent: 66,
                          endIndent: 16,
                          color: context.appBorder,
                        ),
                    ],
                  ],
                ),
              ),
            ),
            if (recentTransactions.length > 4)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Center(
                  child: TextButton.icon(
                    onPressed: () => _navigateTo(
                      context,
                      const TransactionListScreen(),
                    ),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 15),
                    label: Text(
                      context.tr(
                        'home_view_all_count',
                        params: {'count': '${recentTransactions.length}'},
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: context.appAccent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 18),
          _buildAiCallout(
            income: income,
            expense: expense,
            net: net,
            topCategoryName: topExpCategory,
            topCategoryPct: topExpPct,
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(AppUser? user) {
    final name = user?.name.trim();
    final hour = DateTime.now().hour;
    final greetingPrefix = hour < 12
        ? context.tr('home_greet_morning')
        : (hour < 18
            ? context.tr('home_greet_afternoon')
            : context.tr('home_greet_evening'));
    final displayName = name == null || name.isEmpty
        ? context.tr('home_greet_fallback_name')
        : name;

    return Row(
      children: [
        _buildAvatar(user),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$greetingPrefix,',
                style: TextStyle(
                  color: context.appTextSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.appTextPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
        _TactileTap(
          onTap: () => _navigateTo(context, const NotificationScreen()),
          child: StreamBuilder<List<AppNotification>>(
            stream: _notificationsStream,
            builder: (context, notifSnap) {
              return StreamBuilder<List<SupportTicket>>(
                stream: _unreadSupportStream,
                builder: (context, supportSnap) {
                  final notifications = notifSnap.data ?? [];
                  final unreadSupportCount = supportSnap.data?.length ?? 0;
                  final unreadCount =
                      notifications.where((n) => n.isUnread).length +
                          unreadSupportCount;

                  final isDark = context.isDarkMode;
                  return Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF13203A).withValues(alpha: 0.85)
                          : context.appCard,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : context.appBorder,
                        width: 1,
                      ),
                      boxShadow: isDark ? AppColors.cardShadow(context) : null,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          unreadCount > 0
                              ? Icons.notifications_outlined
                              : Icons.notifications_none_rounded,
                          color: context.appTextPrimary,
                          size: 21,
                        ),
                        if (unreadCount > 0)
                          Positioned(
                            top: -2,
                            right: -2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.coralGlow
                                    : AppColors.expense,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: context.appBackground,
                                  width: 1.5,
                                ),
                                boxShadow: isDark
                                    ? [
                                        BoxShadow(
                                          color: AppColors.coralGlow
                                              .withValues(alpha: 0.55),
                                          blurRadius: 8,
                                        ),
                                      ]
                                    : null,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 18,
                                minHeight: 18,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                unreadCount > 99 ? '99+' : '$unreadCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildAvatar(AppUser? user) {
    final path = user?.avatar;
    final hasAvatar = path != null && path.isNotEmpty;
    final isDark = context.isDarkMode;
    final trimmed = user?.name.trim() ?? '';
    String initial = 'F';
    if (trimmed.isNotEmpty) {
      final parts = trimmed.split(RegExp(r'\s+'));
      initial = parts.length >= 2
          ? '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
              .toUpperCase()
          : trimmed.substring(0, 1).toUpperCase();
    }

    final avatar = hasAvatar
        ? CircleAvatar(
            radius: 21,
            backgroundColor: context.appInputFill,
            backgroundImage: FileImage(File(path)),
            onBackgroundImageError: (_, __) {},
          )
        : Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? null : AppColors.primary,
              gradient: isDark
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF0E4A5C), Color(0xFF281D59)],
                    )
                  : null,
            ),
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                letterSpacing: 0.4,
              ),
            ),
          );

    if (!isDark) return avatar;

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.neonCyan, AppColors.violetGlow],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.neonCyan.withValues(alpha: 0.28),
            blurRadius: 12,
          ),
        ],
      ),
      child: avatar,
    );
  }

  Widget _buildBalanceHero({
    required double balance,
    required double income,
    required double expense,
    required int activeWalletsCount,
  }) {
    final expenseRatio = income > 0 ? (expense / income).clamp(0.0, 1.0) : 0.0;
    final expensePercent = income > 0 ? (expense / income * 100).toInt() : 0;
    final isDark = context.isDarkMode;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.heroStart,
            AppColors.heroMid,
            AppColors.heroEnd,
          ],
        ),
        borderRadius: BorderRadius.circular(AppColors.radiusHero),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.14),
          width: 1,
        ),
        boxShadow: isDark ? AppColors.heroShadow(isDark: true) : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppColors.radiusHero),
        child: Stack(
          children: [
            if (isDark) ...[
              Positioned(
                top: -55,
                right: 10,
                child: IgnorePointer(
                  child: Container(
                    width: 180,
                    height: 180,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.neonCyan.withValues(alpha: 0.22),
                          AppColors.neonCyan.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -65,
                right: -30,
                child: IgnorePointer(
                  child: Container(
                    width: 210,
                    height: 210,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.violetGlow.withValues(alpha: 0.24),
                          AppColors.violetGlow.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 16,
                              color: isDark
                                  ? AppColors.neonCyan
                                  : Colors.white.withValues(alpha: 0.85),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr('home_total_balance'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.92),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 130),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.11),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                              width: 1,
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              context.tr(
                                'home_wallets_count',
                                params: {'count': '$activeWalletsCount'},
                              ),
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _TactileTap(
                        onTap: () => setState(
                          () => _isBalanceVisible = !_isBalanceVisible,
                        ),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.11),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                              width: 1,
                            ),
                          ),
                          child: Icon(
                            _isBalanceVisible
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.tr('home_available_balance'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 5),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 200),
                    crossFadeState: _isBalanceVisible
                        ? CrossFadeState.showFirst
                        : CrossFadeState.showSecond,
                    firstChild: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            balance.abs() >= 1e9
                                ? AppFormatters.compactCurrency(
                                    balance,
                                    unit: context.tr('common_vnd_label'),
                                  )
                                : AppFormatters.compactCurrency(balance,
                                    unit: '₫'),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              shadows: isDark
                                  ? [
                                      Shadow(
                                        color: AppColors.neonCyan
                                            .withValues(alpha: 0.35),
                                        blurRadius: 14,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                        ),
                        if (balance.abs() >= 1e9) ...[
                          const SizedBox(height: 2),
                          Text(
                            context.tr(
                              'home_wallet_detail_bal',
                              params: {'amount': AppFormatters.currency(balance)},
                            ),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                    secondChild: const Text(
                      '•••••••• ₫',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (income > 0) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: SizedBox(
                        height: 4.5,
                        child: Row(
                          children: [
                            Expanded(
                              flex: (expenseRatio * 100).toInt().clamp(1, 100),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: expensePercent > 100
                                      ? AppColors.heroCoral
                                      : null,
                                  gradient: expensePercent > 100
                                      ? null
                                      : const LinearGradient(
                                          colors: [
                                            AppColors.emeraldGlow,
                                            AppColors.neonCyan,
                                          ],
                                        ),
                                ),
                              ),
                            ),
                            if (expenseRatio < 1.0)
                              Expanded(
                                flex: ((1.0 - expenseRatio) * 100)
                                    .toInt()
                                    .clamp(0, 100),
                                child: Container(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      expensePercent > 100
                          ? context.tr('home_spent_exceeded')
                          : context.tr(
                              'home_spent_percentage',
                              params: {'percent': '$expensePercent'},
                            ),
                      style: TextStyle(
                        color: expensePercent > 100
                            ? AppColors.heroCoral
                            : Colors.white.withValues(alpha: 0.80),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ] else
                    const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _buildHeroMetric(
                          label: context.tr('home_monthly_income'),
                          amount: income,
                          indicatorColor: AppColors.emeraldBright,
                          icon: Icons.arrow_upward_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildHeroMetric(
                          label: context.tr('home_monthly_expense'),
                          amount: expense,
                          indicatorColor: AppColors.heroCoral,
                          icon: Icons.arrow_downward_rounded,
                        ),
                      ),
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

  Widget _buildHeroMetric({
    required String label,
    required double amount,
    required Color indicatorColor,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF070D1B).withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: indicatorColor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: indicatorColor, size: 11),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _isBalanceVisible
                  ? AppFormatters.compactCurrency(amount, unit: '₫')
                  : '••••••',
              style: TextStyle(
                color: indicatorColor,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    final isDark = context.isDarkMode;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _quickActionItem(
          label: context.tr('home_action_income'),
          icon: Icons.add_circle_outline_rounded,
          accentColor: isDark ? AppColors.emeraldGlow : AppColors.income,
          onTap: () => _openTransaction(initialType: 'income'),
        ),
        const SizedBox(width: 10),
        _quickActionItem(
          label: context.tr('home_action_transfer'),
          icon: Icons.swap_horiz_rounded,
          accentColor: isDark ? AppColors.neonCyan : AppColors.primary,
          onTap: () => _openTransaction(isTransfer: true),
        ),
        const SizedBox(width: 10),
        _quickActionItem(
          label: context.tr('home_action_scan'),
          icon: Icons.document_scanner_rounded,
          accentColor: isDark ? AppColors.goldGlow : AppColors.warning,
          onTap: () => _openTransaction(autoTriggerOcr: true),
        ),
        const SizedBox(width: 10),
        _quickActionItem(
          label: context.tr('home_action_ai_report'),
          icon: Icons.auto_awesome_rounded,
          accentColor: isDark ? AppColors.violetGlow : AppColors.aiAccent,
          onTap: () => _navigateTo(context, const AiReportScreen()),
        ),
      ],
    );
  }

  Widget _quickActionItem({
    required String label,
    required IconData icon,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    final isDark = context.isDarkMode;
    return Expanded(
      child: _TactileTap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: isDark ? null : context.appCard,
            gradient: isDark
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFF15223D).withValues(alpha: 0.86),
                      const Color(0xFF0C1426).withValues(alpha: 0.92),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.11)
                  : context.appBorder,
              width: 1,
            ),
            boxShadow: isDark ? AppColors.cardShadow(context) : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(13),
                  border: isDark
                      ? Border.all(
                          color: accentColor.withValues(alpha: 0.36),
                          width: 1,
                        )
                      : null,
                  boxShadow: isDark
                      ? [
                          BoxShadow(
                            color: accentColor.withValues(alpha: 0.25),
                            blurRadius: 12,
                          ),
                        ]
                      : null,
                ),
                child: Icon(icon, color: accentColor, size: 21),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Thẻ tóm tắt dòng tiền tháng (Luxury Glass Card với icon xu hướng phát sáng)
  Widget _buildMonthlyOverview({
    required double net,
    required double income,
    required double expense,
    required int transactionCount,
  }) {
    final isPositive = net >= 0;
    final isDark = context.isDarkMode;
    final amountAccent = isPositive ? context.appIncome : context.appExpense;
    final iconAccent =
        isPositive ? context.appAccent : context.appExpense;
    final savingsRate =
        income > 0 ? ((net / income) * 100).clamp(0, 100).toInt() : 0;

    return AppCard(
      borderRadius: AppColors.radiusCard,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: iconAccent.withValues(alpha: isDark ? 0.16 : 0.10),
              borderRadius: BorderRadius.circular(12),
              border: isDark
                  ? Border.all(
                      color: iconAccent.withValues(alpha: 0.35),
                      width: 1,
                    )
                  : null,
              boxShadow: isDark
                  ? [
                      BoxShadow(
                        color: iconAccent.withValues(alpha: 0.22),
                        blurRadius: 10,
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              isPositive
                  ? Icons.trending_up_rounded
                  : Icons.trending_down_rounded,
              color: iconAccent,
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isPositive
                      ? context.tr('home_cashflow_surplus')
                      : context.tr('home_cashflow_deficit'),
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr(
                    'home_tx_count_month',
                    params: {'count': '$transactionCount'},
                  ),
                  style: TextStyle(
                    color: context.appTextSecondary,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 135),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    _isBalanceVisible
                        ? '${isPositive ? '+' : ''}${AppFormatters.compactCurrency(net, unit: context.tr('common_vnd_label'))}'
                        : '••••••',
                    style: TextStyle(
                      color: amountAccent,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              if (isPositive && income > 0) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: amountAccent.withValues(alpha: isDark ? 0.14 : 0.10),
                    borderRadius: BorderRadius.circular(999),
                    border: isDark
                        ? Border.all(
                            color: amountAccent.withValues(alpha: 0.35),
                            width: 1,
                          )
                        : null,
                  ),
                  child: Text(
                    context.tr(
                      'home_savings_rate_label',
                      params: {'rate': '$savingsRate'},
                    ),
                    style: TextStyle(
                      color: amountAccent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ] else if (!isPositive) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: amountAccent.withValues(alpha: isDark ? 0.14 : 0.10),
                    borderRadius: BorderRadius.circular(999),
                    border: isDark
                        ? Border.all(
                            color: amountAccent.withValues(alpha: 0.35),
                            width: 1,
                          )
                        : null,
                  ),
                  child: Text(
                    context.tr('home_overspending_warning'),
                    style: TextStyle(
                      color: amountAccent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrendPanel({
    required Map<String, List<double>> chartData,
    required List<String> monthLabels,
    required List<AppTransaction> selectedTransactions,
    required DateTime selectedDate,
    required bool isLoading,
  }) {
    final selectedIncome = selectedTransactions
        .where((tx) => tx.type == 'income')
        .fold<double>(0, (sum, tx) => sum + tx.amount);
    final selectedExpense = selectedTransactions
        .where((tx) => tx.type == 'expense')
        .fold<double>(0, (sum, tx) => sum + tx.amount);

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('home_monthly_cashflow_title'),
                      style: TextStyle(
                        color: context.appTextPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.tr('home_monthly_cashflow_sub'),
                      style: TextStyle(
                        color: context.appTextSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _buildYearMenu(),
            ],
          ),
          const SizedBox(height: 14),
          _buildHalfSelector(),
          const SizedBox(height: 14),
          Row(
            children: [
              _legendItem(
                context.tr('common_income'),
                context.isDarkMode ? AppColors.neonCyan : AppColors.income,
              ),
              const SizedBox(width: 14),
              _legendItem(context.tr('common_expense'), context.appExpense),
            ],
          ),
          const SizedBox(height: 12),
          IncomeExpenseBarChart(
            incomeByMonth: chartData['income']!,
            expenseByMonth: chartData['expense']!,
            monthLabels: monthLabels,
            selectedIndex: _selectedMonthIndex,
            onMonthTap: (index) => setState(() => _selectedMonthIndex = index),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: context.isDarkMode
                  ? const Color(0xFF0A1120).withValues(alpha: 0.72)
                  : context.appInputFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: context.isDarkMode
                    ? Colors.white.withValues(alpha: 0.08)
                    : context.appBorder.withValues(alpha: 0.5),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        context.tr(
                          'home_month_year',
                          params: {
                            'month': '${selectedDate.month}',
                            'year': '${selectedDate.year}',
                          },
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.appTextPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (selectedDate.year == DateTime.now().year &&
                        selectedDate.month == DateTime.now().month) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 100),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: context.appAccent
                                .withValues(alpha: context.isDarkMode ? 0.14 : 0.10),
                            borderRadius: BorderRadius.circular(999),
                            border: context.isDarkMode
                                ? Border.all(
                                    color: AppColors.neonCyan
                                        .withValues(alpha: 0.38),
                                    width: 1,
                                  )
                                : null,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              context.tr('home_current_badge'),
                              maxLines: 1,
                              style: TextStyle(
                                color: context.appAccent,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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
                      child: _buildTrendSummaryTile(
                        label: context.tr('home_total_income_short'),
                        amountText:
                            '+${AppFormatters.compactCurrency(selectedIncome, unit: '₫')}',
                        color: context.appIncome,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildTrendSummaryTile(
                        label: context.tr('home_total_expense_short'),
                        amountText:
                            '-${AppFormatters.compactCurrency(selectedExpense, unit: '₫')}',
                        color: context.appExpense,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrendSummaryTile({
    required String label,
    required String amountText,
    required Color color,
  }) {
    final isDark = context.isDarkMode;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: isDark
            ? color.withValues(alpha: 0.08)
            : context.appCard,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: isDark
              ? color.withValues(alpha: 0.22)
              : context.appBorder,
          width: 1,
        ),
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
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.appTextSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amountText,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildYearMenu() {
    final currentYear = DateTime.now().year;
    final isDark = context.isDarkMode;
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkInputFill : context.appBackground,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : context.appBorder,
          width: 1,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _selectedYear,
          isDense: true,
          dropdownColor: context.appCard,
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: context.appTextSecondary,
          ),
          style: TextStyle(
            color: context.appTextPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
          items: [
            for (var year = currentYear - 3; year <= currentYear + 1; year++)
              DropdownMenuItem(
                value: year,
                child: Text(
                  year == currentYear
                      ? context.tr(
                          'home_year_current',
                          params: {'year': '$year'},
                        )
                      : '$year',
                ),
              ),
          ],
          onChanged: (year) {
            if (year == null) return;
            setState(() {
              _selectedYear = year;
              _selectedMonthIndex = _defaultMonthIndexFor(year, _selectedHalf);
              _refreshSixMonthStream();
            });
          },
        ),
      ),
    );
  }

  Widget _buildHalfSelector() {
    final isDark = context.isDarkMode;
    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0A1120).withValues(alpha: 0.85)
            : context.appInputFill,
        borderRadius: BorderRadius.circular(AppColors.radiusControl),
        border: isDark
            ? Border.all(
                color: Colors.white.withValues(alpha: 0.08),
                width: 1,
              )
            : null,
      ),
      child: Row(
        children: [
          _halfOption(
            label: context.tr('home_half_first'),
            value: 1,
          ),
          _halfOption(
            label: context.tr('home_half_second'),
            value: 2,
          ),
        ],
      ),
    );
  }

  Widget _halfOption({
    required String label,
    required int value,
  }) {
    final isSelected = _selectedHalf == value;
    final isDark = context.isDarkMode;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () {
          if (isSelected) return;
          setState(() {
            _selectedHalf = value;
            _selectedMonthIndex = _defaultMonthIndexFor(_selectedYear, value);
            _refreshSixMonthStream();
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? const Color(0xFF1A2947) : context.appCard)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: isSelected && isDark
                ? Border.all(
                    color: AppColors.neonCyan.withValues(alpha: 0.28),
                    width: 1,
                  )
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: isSelected
                          ? context.appTextPrimary
                          : context.appTextSecondary,
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (isSelected && isDark) ...[
                    const SizedBox(width: 5),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: AppColors.neonCyan,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(color: context.appTextSecondary, fontSize: 12),
        ),
      ],
    );
  }

  /// Bảng phân loại danh mục: Hỗ trợ chuyển đổi giữa Chi tiêu & Thu nhập
  Widget _buildCategoryPanel(
    List<AppTransaction> transactions,
    List<Category> categories,
    DateTime selectedDate,
  ) {
    final isExpense = _selectedCategoryType == 'expense';
    final filteredTransactions =
        transactions.where((tx) => tx.type == _selectedCategoryType);

    final totals = <String, double>{};
    final catColorMap = <String, Color>{};
    for (final transaction in filteredTransactions) {
      final category = categories
          .where((item) => item.categoryId == transaction.categoryId)
          .firstOrNull;
      final name = category != null
          ? CategoryLocalizationHelper.localizeNameWithContext(
              context, category.name)
          : context.tr('common_other');
      totals[name] = (totals[name] ?? 0) + transaction.amount;
      if (category != null) {
        catColorMap[name] = Color(category.color);
      }
    }

    final totalAmount =
        totals.values.fold<double>(0, (sum, amount) => sum + amount);
    final sortedCategories = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final isDark = context.isDarkMode;
    final themeColor = isExpense ? context.appExpense : context.appIncome;

    // Bảng màu hài hòa dự phòng cho Dark / Light Mode
    final categoryColors = isDark
        ? (isExpense
            ? const [
                AppColors.neonCyan,
                AppColors.violetGlow,
                AppColors.goldGlow,
                AppColors.emeraldGlow,
                AppColors.coralGlow,
                Color(0xFFEC4899),
                Color(0xFF60A5FA),
              ]
            : const [
                AppColors.emeraldGlow,
                AppColors.neonCyan,
                AppColors.violetGlow,
                AppColors.goldGlow,
                Color(0xFF60A5FA),
              ])
        : (isExpense
            ? const [
                AppColors.primary,
                AppColors.warning,
                AppColors.secondary,
                Color(0xFF8E9491),
                AppColors.aiAccent,
                AppColors.expense,
                Color(0xFF64748B),
              ]
            : const [
                AppColors.income,
                AppColors.primary,
                AppColors.secondary,
                Color(0xFF8E9491),
                AppColors.aiAccent,
              ]);

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isExpense
                      ? context.tr('home_cat_expense_title')
                      : context.tr('home_cat_income_title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                context.tr(
                  'home_month_year',
                  params: {
                    'month': '${selectedDate.month}',
                    'year': '${selectedDate.year}',
                  },
                ),
                style: TextStyle(
                  color: context.appTextSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Nút chuyển đổi: Chi tiêu vs Thu nhập
          _buildCategoryTypeSelector(),
          if (totalAmount > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: themeColor.withValues(alpha: isDark ? 0.12 : 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: themeColor.withValues(alpha: isDark ? 0.28 : 0.14),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isExpense
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 16,
                    color: themeColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isExpense
                          ? context.tr('home_cat_month_expense')
                          : context.tr('home_cat_month_income'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.appTextPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        AppFormatters.compactCurrency(totalAmount, unit: '₫'),
                        style: TextStyle(
                          color: themeColor,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (totals.isEmpty)
            SizedBox(
              height: 120,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.pie_chart_outline_rounded,
                      size: 28,
                      color: context.appTextSecondary.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isExpense
                          ? context.tr(
                              'home_cat_empty_expense',
                              params: {
                                'month': '${selectedDate.month}',
                                'year': '${selectedDate.year}',
                              },
                            )
                          : context.tr(
                              'home_cat_empty_income',
                              params: {
                                'month': '${selectedDate.month}',
                                'year': '${selectedDate.year}',
                              },
                            ),
                      style: TextStyle(
                        color: context.appTextSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            CategoryPieChart(
              categoryTotals: totals,
              colors: categoryColors,
              colorMap: catColorMap,
              centerLabel: context.tr('chart_total_center'),
              centerValue: AppFormatters.compactCurrency(totalAmount, unit: '₫'),
              showCompactAmounts: false,
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: context.appBorder),
            const SizedBox(height: 12),
            Text(
              isExpense
                  ? context.tr('home_top_expense_cats')
                  : context.tr('home_top_income_cats'),
              style: TextStyle(
                color: context.appTextSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ...sortedCategories.take(3).toList().asMap().entries.map((item) {
              final index = item.key;
              final entry = item.value;
              final pct = totalAmount > 0 ? (entry.value / totalAmount) : 0.0;
              final matchedCat = categories
                  .where((c) =>
                      CategoryLocalizationHelper.localizeNameWithContext(
                          context, c.name) ==
                      entry.key)
                  .firstOrNull;
              final catColor = matchedCat != null
                  ? Color(matchedCat.color)
                  : categoryColors[index % categoryColors.length];

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: catColor.withValues(
                              alpha: isDark ? 0.16 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: isDark
                                ? Border.all(
                                    color: catColor.withValues(alpha: 0.30),
                                    width: 1,
                                  )
                                : null,
                          ),
                          child: Icon(
                            categoryIconData(matchedCat?.icon),
                            size: 14,
                            color: isDark ? catColor : context.appTextPrimary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            entry.key,
                            style: TextStyle(
                              color: context.appTextPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${(pct * 100).toStringAsFixed(0)}%',
                          style: TextStyle(
                            color: context.appTextSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 110),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              AppFormatters.compactCurrency(entry.value,
                                  unit: '₫'),
                              style: TextStyle(
                                color: context.appTextPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 3.5,
                        backgroundColor: context.appInputFill,
                        valueColor: AlwaysStoppedAnimation<Color>(catColor),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  /// Nút chọn loại danh mục: Chi tiêu vs Thu nhập
  Widget _buildCategoryTypeSelector() {
    final isDark = context.isDarkMode;
    return Container(
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0A1120).withValues(alpha: 0.85)
            : context.appInputFill,
        borderRadius: BorderRadius.circular(AppColors.radiusControl),
        border: isDark
            ? Border.all(
                color: Colors.white.withValues(alpha: 0.08),
                width: 1,
              )
            : null,
      ),
      child: Row(
        children: [
          _categoryTypeOption(
            label: context.tr('common_expense'),
            value: 'expense',
            dotColor: context.appExpense,
          ),
          _categoryTypeOption(
            label: context.tr('common_income'),
            value: 'income',
            dotColor: context.appIncome,
          ),
        ],
      ),
    );
  }

  Widget _categoryTypeOption({
    required String label,
    required String value,
    required Color dotColor,
  }) {
    final isSelected = _selectedCategoryType == value;
    final isDark = context.isDarkMode;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () {
          if (isSelected) return;
          setState(() => _selectedCategoryType = value);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? const Color(0xFF1A2947) : context.appCard)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: isSelected && isDark
                ? Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                    width: 1,
                  )
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? dotColor
                          : context.appTextSecondary.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: isSelected
                          ? context.appTextPrimary
                          : context.appTextSecondary,
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAiCallout({
    required double income,
    required double expense,
    required double net,
    required String? topCategoryName,
    required int topCategoryPct,
  }) {
    final isDark = context.isDarkMode;
    final currentMonth = DateTime.now().month;
    final savingsRate =
        income > 0 ? ((net / income) * 100).clamp(0, 100).round() : 0;

    final String insightBody;
    if (income > 0 && net >= 0 && topCategoryName != null && topCategoryPct > 0) {
      insightBody = context.tr(
        'home_finai_insight_surplus',
        params: {
          'rate': '$savingsRate',
          'net': AppFormatters.compactCurrency(net, unit: '₫'),
          'topCat': topCategoryName,
          'pct': '$topCategoryPct',
        },
      );
    } else if (income > 0 && net < 0 && topCategoryName != null && topCategoryPct > 0) {
      insightBody = context.tr(
        'home_finai_insight_deficit',
        params: {
          'net': AppFormatters.compactCurrency(net.abs(), unit: '₫'),
          'topCat': topCategoryName,
          'pct': '$topCategoryPct',
        },
      );
    } else if (income > 0 && net >= 0) {
      insightBody = context.tr(
        'home_finai_insight_simple',
        params: {
          'rate': '$savingsRate',
          'net': AppFormatters.compactCurrency(net, unit: '₫'),
        },
      );
    } else {
      insightBody = context.tr('home_finai_sub');
    }

    return _TactileTap(
      onTap: () => _navigateTo(context, const AiInsightScreen()),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
        decoration: BoxDecoration(
          color: isDark ? null : AppColors.aiBackgroundLight,
          gradient: isDark
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.violetGlow.withValues(alpha: 0.22),
                    const Color(0xFF141838).withValues(alpha: 0.92),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(AppColors.radiusCard),
          border: Border.all(
            color: isDark
                ? AppColors.violetGlow.withValues(alpha: 0.45)
                : AppColors.aiBorderLight,
            width: 1,
          ),
          boxShadow: isDark
              ? AppColors.cardShadow(context, tint: AppColors.violetGlow)
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: isDark ? null : AppColors.aiAccent,
                gradient: isDark
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.aiGradientStart,
                          AppColors.aiGradientEnd,
                        ],
                      )
                    : null,
                borderRadius: BorderRadius.circular(13),
                boxShadow: isDark
                    ? [
                        BoxShadow(
                          color: AppColors.violetGlow.withValues(alpha: 0.42),
                          blurRadius: 14,
                        ),
                      ]
                    : null,
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          context.tr('home_finai_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.appTextPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.violetGlow.withValues(alpha: 0.30)
                              : AppColors.aiAccent.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                          border: isDark
                              ? Border.all(
                                  color: AppColors.violetGlow
                                      .withValues(alpha: 0.45),
                                  width: 1,
                                )
                              : null,
                        ),
                        child: Text(
                          context.tr(
                            'home_finai_period_tag',
                            params: {'month': '$currentMonth'},
                          ),
                          maxLines: 1,
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFFEDE9FE)
                                : AppColors.aiAccent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    insightBody,
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : context.appTextSecondary,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              color: context.appAiText,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(
    String title, {
    String? actionText,
    VoidCallback? onAction,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: context.appTextPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
            ),
          ),
        ),
        if (actionText != null && onAction != null)
          _TactileTap(
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                actionText,
                style: TextStyle(
                  color: context.appAccent,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _openNewTransaction() => _openTransaction();

  void _openTransaction({
    String? initialType,
    bool isTransfer = false,
    bool autoTriggerOcr = false,
  }) {
    _navigateTo(
      context,
      AddTransactionScreen(
        initialType: initialType,
        initialIsTransfer: isTransfer ? true : null,
        autoTriggerOcr: autoTriggerOcr ? true : null,
      ),
    );
  }
}

/// Widget bọc hiệu ứng nhấn nhẹ (Tactile bounce)
class _TactileTap extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const _TactileTap({
    required this.child,
    required this.onTap,
  });

  @override
  State<_TactileTap> createState() => _TactileTapState();
}

class _TactileTapState extends State<_TactileTap> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
