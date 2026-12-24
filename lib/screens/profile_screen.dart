import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/user_model.dart';
import '../models/support_ticket_model.dart';
import '../models/transaction_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/language_controller.dart';
import '../services/support_service.dart';
import '../l10n/app_localizations.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';
import 'auth/login_screen.dart';
import 'management/wallet_management_screen.dart';
import 'management/category_management_screen.dart';
import 'management/budget_management_screen.dart';
import 'management/saving_goal_screen.dart';
import 'management/recurring_transaction_screen.dart';
import 'ai/ai_insight_screen.dart';
import 'ai/ai_chat_screen.dart';
import 'ai/ai_report_screen.dart';
import 'notification_screen.dart';
import 'personal_info_screen.dart';
import 'account_security_screen.dart';
import 'about_app_screen.dart';
import 'support/support_center_screen.dart';
import '../widgets/stream_error_widget.dart';
import '../widgets/app_snackbar.dart';

/// Màn hình Cá nhân — Tối ưu hóa UI/UX Fintech chuyên nghiệp
/// Kết hợp Hồ sơ người dùng, Financial Snapshot thực tế và Cổng điều hướng quản lý tài chính.
class ProfileScreen extends StatefulWidget {
  final FirestoreService? firestoreService;
  final AuthService? authService;
  final SupportService? supportService;
  final String? userIdOverride;

  const ProfileScreen({
    super.key,
    this.firestoreService,
    this.authService,
    this.supportService,
    this.userIdOverride,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final FirestoreService _firestoreService;
  late final AuthService _authService;
  late final SupportService _supportService;
  late final String _uid;
  late final Stream<List<SupportTicket>> _unreadSupportTicketsStream;

  @override
  void initState() {
    super.initState();
    _firestoreService = widget.firestoreService ?? FirestoreService();
    _authService = widget.authService ?? AuthService();
    _supportService = widget.supportService ?? SupportService();
    _uid = widget.userIdOverride ?? _authService.currentUser?.uid ?? '';
    _unreadSupportTicketsStream =
        _supportService.streamUnreadUserTickets(_uid);
  }

  ImageProvider? _avatarImage(String? path) {
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) return FileImage(file);
    }
    final photoUrl = _authService.currentUser?.photoURL;
    if (photoUrl != null && photoUrl.isNotEmpty) {
      return NetworkImage(photoUrl);
    }
    return null;
  }

  /// Quy trình đăng xuất an toàn: Hộp thoại xác nhận hiện đại, đóng khi chạm ra ngoài (tương đương Hủy),
  /// ngăn double submit, làm sạch ngăn xếp điều hướng và bảo toàn dữ liệu Firebase.
  Future<void> _handleLogout() async {
    final email = _authService.currentUser?.email;
    final shouldLogout = await showLogoutConfirmationDialog(
      context,
      userEmail: email,
    );

    if (shouldLogout == true && mounted) {
      try {
        // Thực hiện signOut qua AuthService (GoogleSignIn + FirebaseAuth)
        // Không xóa bất kỳ dữ liệu nào trong Firestore
        await _authService.signOut();

        if (mounted) {
          // Xóa toàn bộ stack và đưa về LoginScreen để không thể Back lại
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const LoginScreen()),
            (route) => false,
          );
        }
      } catch (e) {
        if (mounted) {
          AppSnackbar.show(
            context,
            context.tr('profile_logout_failed'),
            isError: true,
          );
        }
      }
    }
  }

  /// Hộp thoại chọn ngôn ngữ hiển thị (Tiếng Việt & English)
  void _showLanguagePicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        final currentCode = LanguageController.currentLanguageCode;

        Widget buildOption({
          required String code,
          required String flag,
          required String title,
          required String subtitle,
        }) {
          final isSelected = currentCode == code;
          final isDark = sheetContext.isDarkMode;
          final activeAccent = sheetContext.appAccent;
          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                await LanguageController.setLanguage(code);
                try {
                  final uid = _authService.currentUser?.uid ?? '';
                  if (uid.isNotEmpty) {
                    unawaited(
                      _firestoreService.resyncLocalNotifications(
                        uid,
                        force: true,
                      ),
                    );
                  }
                } catch (_) {}
                if (sheetContext.mounted) {
                  Navigator.of(sheetContext).pop();
                }
                if (context.mounted) {
                  AppSnackbar.show(
                    context,
                    code == 'en'
                        ? context.tr('profile_lang_changed_en')
                        : context.tr('profile_lang_changed_vi'),
                  );
                }
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected
                      ? activeAccent.withValues(alpha: isDark ? 0.14 : 0.10)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? activeAccent.withValues(alpha: isDark ? 0.45 : 0.35)
                        : sheetContext.appBorder.withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      flag,
                      style: const TextStyle(fontSize: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: isSelected
                                  ? activeAccent
                                  : sheetContext.appTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              color: sheetContext.appTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isSelected)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: activeAccent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          color: isDark ? AppColors.darkBackground : Colors.white,
                          size: 16,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.appBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color:
                            const Color(0xFF26A69A).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.language_rounded,
                        color: Color(0xFF26A69A),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('lang_picker_title'),
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: context.appTextPrimary,
                            ),
                          ),
                          Text(
                            context.tr('lang_picker_subtitle'),
                            style: TextStyle(
                              fontSize: 12,
                              color: context.appTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                buildOption(
                  code: 'vi',
                  flag: '🇻🇳',
                  title: context.tr('lang_vi'),
                  subtitle: context.tr('lang_vi_desc'),
                ),
                buildOption(
                  code: 'en',
                  flag: '🇺🇸',
                  title: context.tr('lang_en'),
                  subtitle: context.tr('lang_en_desc'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    final now = DateTime.now();
    final startOfMonth = DateTime(now.year, now.month, 1);
    final endOfMonth = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    final isDark = context.isDarkMode;

    return Scaffold(
      backgroundColor: context.appBackground,
      appBar: AppBar(
        backgroundColor: isDark ? Colors.transparent : context.appBackground,
        elevation: 0,
        title: Text(
          context.tr('profile_title'),
          style: GoogleFonts.inter(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: context.appTextPrimary,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const PersonalInfoScreen()),
                );
              },
              child: Tooltip(
                message: context.tr('profile_edit_tooltip'),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.neonCyan.withValues(alpha: 0.14)
                        : context.appInputFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? AppColors.neonCyan.withValues(alpha: 0.35)
                          : context.appBorder,
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.manage_accounts_rounded,
                    color: context.appAccent,
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          if (isDark)
            Positioned.fill(
              child: IgnorePointer(
                child: Stack(
                  children: [
                    Positioned(
                      top: -90,
                      right: -70,
                      child: Container(
                        width: 280,
                        height: 280,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.neonCyan.withValues(alpha: 0.11),
                              AppColors.neonCyan.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 200,
                      left: -100,
                      child: Container(
                        width: 320,
                        height: 320,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.violetGlow.withValues(alpha: 0.12),
                              AppColors.violetGlow.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          StreamBuilder<AppUser?>(
            stream: _firestoreService.streamUserProfile(uid),
            builder: (context, userSnap) {
              if (userSnap.hasError) {
                return StreamErrorWidget(error: userSnap.error.toString());
              }
              final user = userSnap.data;

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                children: [
                  // 1. Profile Header (Glassmorphic Card nổi bật đồng bộ Dashboard)
                  _buildProfileHeader(user),
                  const SizedBox(height: 16),

                  // 2. Financial Snapshot (Bảng tình hình & thông tin tháng sắc nét)
                  _buildFinancialSnapshot(
                    uid,
                    now,
                    startOfMonth,
                    endOfMonth,
                  ),
                  const SizedBox(height: 22),

                  // 3. QUẢN LÝ TÀI CHÍNH
                  _buildSectionTitle(context.tr('profile_sec_financial_mgmt')),
                  _buildGroupContainer([
                    _buildMenuItem(
                      icon: Icons.account_balance_wallet_rounded,
                      iconColor: isDark
                          ? AppColors.neonCyan
                          : AppColors.primaryLight,
                      title: context.tr('profile_menu_wallets'),
                      subtitle: context.tr('profile_menu_wallets_sub'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const WalletManagementScreen()),
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.pie_chart_rounded,
                      iconColor: isDark
                          ? AppColors.coralBright
                          : const Color(0xFFE57373),
                      title: context.tr('profile_menu_budgets'),
                      subtitle: context.tr('profile_menu_budgets_sub'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const BudgetManagementScreen()),
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.flag_rounded,
                      iconColor: isDark
                          ? AppColors.emeraldBright
                          : const Color(0xFF26A69A),
                      title: context.tr('profile_menu_savings'),
                      subtitle: context.tr('profile_menu_savings_sub'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const SavingGoalScreen()),
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.category_rounded,
                      iconColor: isDark
                          ? AppColors.goldGlow
                          : const Color(0xFFEA580C),
                      title: context.tr('profile_menu_categories'),
                      subtitle: context.tr('profile_menu_categories_sub'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const CategoryManagementScreen()),
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.repeat_rounded,
                      iconColor: const Color(0xFF38BDF8),
                      title: context.tr('profile_menu_recurring'),
                      subtitle: context.tr('profile_menu_recurring_sub'),
                      showDivider: false,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) =>
                                  const RecurringTransactionScreen()),
                        );
                      },
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // 4. PHÂN TÍCH & HỖ TRỢ AI
                  _buildSectionTitle(context.tr('profile_sec_ai_insights')),
                  _buildGroupContainer([
                    _buildMenuItem(
                      icon: Icons.insights_rounded,
                      iconColor: isDark
                          ? const Color(0xFFA78BFA)
                          : const Color(0xFF7C3AED),
                      title: context.tr('profile_menu_ai_insight'),
                      subtitle: context.tr('profile_menu_ai_insight_sub'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const AiInsightScreen()),
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.auto_awesome_rounded,
                      iconColor: isDark ? AppColors.neonCyan : AppColors.primary,
                      title: context.tr('profile_menu_ai_chat'),
                      subtitle: context.tr('profile_menu_ai_chat_sub'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const AiChatScreen()),
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.assessment_rounded,
                      iconColor: const Color(0xFF818CF8),
                      title: context.tr('profile_menu_ai_report'),
                      subtitle: context.tr('profile_menu_ai_report_sub'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const AiReportScreen()),
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.notifications_active_rounded,
                      iconColor: const Color(0xFFFB923C),
                      title: context.tr('profile_menu_notifications'),
                      subtitle: context.tr('profile_menu_notifications_sub'),
                      showDivider: false,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const NotificationScreen()),
                        );
                      },
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // 5. TÀI KHOẢN & BẢO MẬT
                  _buildSectionTitle(
                      context.tr('profile_sec_account_security')),
                  _buildGroupContainer([
                    _buildMenuItem(
                      icon: Icons.person_rounded,
                      iconColor: isDark
                          ? AppColors.neonCyan
                          : AppColors.primaryLight,
                      title: context.tr('profile_menu_personal_info'),
                      subtitle: context.tr('profile_menu_personal_info_sub'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const PersonalInfoScreen()),
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.verified_user_rounded,
                      iconColor: isDark
                          ? AppColors.emeraldBright
                          : const Color(0xFF0D9488),
                      title: context.tr('profile_menu_security'),
                      subtitle: context.tr('profile_menu_security_sub'),
                      showDivider: false,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const AccountSecurityScreen()),
                        );
                      },
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // 6. CÀI ĐẶT & HỆ THỐNG
                  _buildSectionTitle(
                      context.tr('profile_sec_system_settings')),
                  _buildGroupContainer([
                    _buildMenuItem(
                      icon: Icons.language_rounded,
                      iconColor: const Color(0xFF2DD4BF),
                      title: context.tr('profile_menu_language'),
                      subtitle: LanguageController.currentLanguageName,
                      trailingText: LanguageController.isVietnamese ? 'VN' : 'EN',
                      onTap: () => _showLanguagePicker(context),
                    ),
                    _buildMenuItem(
                      icon: Icons.payments_rounded,
                      iconColor: const Color(0xFFFBBF24),
                      title: context.tr('profile_menu_currency'),
                      subtitle: context.tr('profile_menu_currency_name'),
                      trailingText: context.tr('profile_menu_currency_sub'),
                      showDivider: false,
                      onTap: () {
                        AppSnackbar.show(
                          context,
                          context.tr('profile_menu_currency_default'),
                        );
                      },
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // 7. HỖ TRỢ & THÔNG TIN ỨNG DỤNG
                  _buildSectionTitle(context.tr('profile_sec_about')),
                  _buildGroupContainer([
                    StreamBuilder<List<SupportTicket>>(
                      stream: _unreadSupportTicketsStream,
                      builder: (context, supportSnap) {
                        final unreadSupportCount = supportSnap.data?.length ?? 0;
                        return _buildMenuItem(
                          icon: Icons.support_agent_rounded,
                          iconColor: const Color(0xFF38BDF8),
                          title: context.tr('profile_menu_support'),
                          subtitle: context.tr('profile_menu_support_sub'),
                          trailingText: unreadSupportCount > 0
                              ? '$unreadSupportCount · ${context.tr('support_unread_badge')}'
                              : null,
                          highlightTrailing: unreadSupportCount > 0,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const SupportCenterScreen(),
                              ),
                            );
                          },
                        );
                      },
                    ),
                    _buildMenuItem(
                      icon: Icons.info_rounded,
                      iconColor: const Color(0xFFC084FC),
                      title: context.tr('profile_menu_about'),
                      subtitle: context.tr('profile_menu_about_sub'),
                      trailingText: 'v1.0.0',
                      showDivider: false,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const AboutAppScreen()),
                        );
                      },
                    ),
                  ]),
                  const SizedBox(height: 24),

                  // 8. ĐĂNG XUẤT
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? null : context.appCard,
                      gradient: isDark
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppColors.coralGlow.withValues(alpha: 0.14),
                                const Color(0xFF1A1020).withValues(alpha: 0.90),
                              ],
                            )
                          : null,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: context.appExpense.withValues(
                          alpha: isDark ? 0.38 : 0.25,
                        ),
                      ),
                      boxShadow: isDark
                          ? AppColors.cardShadow(
                              context,
                              tint: AppColors.coralGlow,
                            )
                          : null,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('profile_logout_button'),
                        borderRadius: BorderRadius.circular(18),
                        onTap: _handleLogout,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 13),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: context.appExpense.withValues(
                                    alpha: isDark ? 0.18 : 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  border: isDark
                                      ? Border.all(
                                          color: context.appExpense
                                              .withValues(alpha: 0.38),
                                          width: 1,
                                        )
                                      : null,
                                  boxShadow: isDark
                                      ? [
                                          BoxShadow(
                                            color: context.appExpense
                                                .withValues(alpha: 0.25),
                                            blurRadius: 10,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Icon(
                                  Icons.logout_rounded,
                                  color: context.appExpense,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      context.tr('profile_logout_btn'),
                                      style: TextStyle(
                                        color: context.appExpense,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      context.tr('profile_logout_sub'),
                                      style: TextStyle(
                                        color: context.appTextSecondary,
                                        fontSize: 12,
                                        height: 1.25,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: context.appExpense.withValues(
                                    alpha: isDark ? 0.16 : 0.08,
                                  ),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  Icons.chevron_right_rounded,
                                  color: context.appExpense,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),
                  Center(
                    child: Text(
                      'Finance AI • ${context.tr('app_name')}',
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// 1. Profile Header
  Widget _buildProfileHeader(AppUser? user) {
    final avatar = _avatarImage(user?.avatar);
    final isDark = context.isDarkMode;
    final initial =
        (user?.name.isNotEmpty == true) ? user!.name[0].toUpperCase() : 'U';

    return Container(
      decoration: BoxDecoration(
        color: isDark ? null : context.appCard,
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF122342),
                  Color(0xFF0E1830),
                  Color(0xFF1B153A),
                ],
              )
            : null,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : context.appBorder,
        ),
        boxShadow: isDark ? AppColors.cardShadow(context) : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PersonalInfoScreen()),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Avatar với vòng gradient phát sáng dịu giống màn Home
                Container(
                  padding: const EdgeInsets.all(2.2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: isDark
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AppColors.neonCyan, AppColors.violetGlow],
                          )
                        : null,
                    color: isDark ? null : AppColors.primary.withAlpha(25),
                    boxShadow: isDark
                        ? [
                            BoxShadow(
                              color: AppColors.neonCyan.withValues(alpha: 0.25),
                              blurRadius: 12,
                            ),
                          ]
                        : null,
                  ),
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: isDark
                        ? const Color(0xFF0E3548)
                        : AppColors.primaryLight.withAlpha(25),
                    backgroundImage: avatar,
                    child: avatar == null
                        ? Text(
                            initial,
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white
                                  : AppColors.primaryLight,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 14),

                // Tên, Email & Huy hiệu nhà cung cấp đăng nhập
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.name.isNotEmpty == true
                            ? user!.name
                            : context.tr('common_user'),
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: context.appTextPrimary,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        user?.email.isNotEmpty == true
                            ? user!.email
                            : (_authService.currentUser?.email ?? ''),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.appTextSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: context.appAccent.withValues(
                            alpha: isDark ? 0.14 : 0.10,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: context.appAccent.withValues(
                              alpha: isDark ? 0.36 : 0.22,
                            ),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 12,
                              color: context.appAccent,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _authService.authProviderLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: context.appAccent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Nút chevron nổi bật
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : context.appInputFill,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: context.appTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 2. Financial Snapshot (Bảng tình hình & thông tin tháng sắc nét, tương phản cao)
  Widget _buildFinancialSnapshot(
    String uid,
    DateTime now,
    DateTime startOfMonth,
    DateTime endOfMonth,
  ) {
    return StreamBuilder<List<AppTransaction>>(
      stream: _firestoreService.streamTransactions(
        uid,
        from: startOfMonth,
        to: endOfMonth,
      ),
      builder: (context, snapshot) {
        final transactions = snapshot.data ?? [];
        final isDark = context.isDarkMode;

        double income = 0;
        double expense = 0;

        for (final t in transactions) {
          if (t.type == 'income') {
            income += t.amount;
          } else if (t.type == 'expense') {
            expense += t.amount;
          }
        }

        final remaining = income - expense;
        final savingsRate = income > 0 && remaining > 0
            ? ((remaining / income) * 100).clamp(0, 100).round()
            : 0;
        final expenseRatio =
            income > 0 ? (expense / income).clamp(0.0, 1.0) : 0.0;
        final isOverBudget = expense > income && income > 0;
        final cashflowColor =
            remaining >= 0 ? context.appIncome : context.appExpense;

        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark ? null : context.appCard,
            gradient: isDark
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFF152544).withValues(alpha: 0.92),
                      const Color(0xFF0C1426).withValues(alpha: 0.96),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? AppColors.neonCyan.withValues(alpha: 0.24)
                  : context.appBorder,
              width: 1,
            ),
            boxShadow: isDark ? AppColors.cardShadow(context) : null,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header của Bảng tình hình tháng
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: context.appAccent.withValues(
                          alpha: isDark ? 0.16 : 0.10,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: isDark
                            ? Border.all(
                                color:
                                    AppColors.neonCyan.withValues(alpha: 0.36),
                                width: 1,
                              )
                            : null,
                        boxShadow: isDark
                            ? [
                                BoxShadow(
                                  color: AppColors.neonCyan
                                      .withValues(alpha: 0.22),
                                  blurRadius: 10,
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        Icons.insights_rounded,
                        size: 18,
                        color: context.appAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.tr(
                          'profile_month_status',
                          params: {
                            'month': '${now.month}',
                            'year': '${now.year}',
                          },
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                          color: context.appTextPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 145),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: cashflowColor.withValues(
                            alpha: isDark ? 0.16 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: cashflowColor.withValues(
                              alpha: isDark ? 0.42 : 0.25,
                            ),
                            width: 1,
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            context.tr(
                              'profile_savings_rate',
                              params: {'pct': '$savingsRate'},
                            ),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: cashflowColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 3 ô thẻ kính tài chính tách lớp rõ ràng, chữ số sáng sắc nét
                Row(
                  children: [
                    Expanded(
                      child: _buildSnapshotColumn(
                        label: context.tr('common_income'),
                        amountStr: '+${AppFormatters.compactCurrency(income)}',
                        color: context.appIncome,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSnapshotColumn(
                        label: context.tr('common_expense'),
                        amountStr:
                            '-${AppFormatters.compactCurrency(expense)}',
                        color: context.appExpense,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSnapshotColumn(
                        label: context.tr('profile_cash_flow'),
                        amountStr:
                            '${remaining >= 0 ? '+' : ''}${AppFormatters.compactCurrency(remaining)}',
                        color: remaining >= 0
                            ? context.appAccent
                            : context.appExpense,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Thanh tiến độ chi/thu phát sáng hai tông màu
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 6,
                    child: Row(
                      children: [
                        if (expenseRatio > 0)
                          Expanded(
                            flex: (expenseRatio * 100).round().clamp(1, 100),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isOverBudget
                                    ? context.appExpense
                                    : null,
                                gradient: isOverBudget
                                    ? null
                                    : LinearGradient(
                                        colors: isDark
                                            ? const [
                                                AppColors.emeraldGlow,
                                                AppColors.neonCyan,
                                              ]
                                            : [
                                                AppColors.income,
                                                AppColors.primaryLight,
                                              ],
                                      ),
                              ),
                            ),
                          ),
                        if (expenseRatio < 1.0)
                          Expanded(
                            flex: ((1.0 - expenseRatio) * 100)
                                .round()
                                .clamp(1, 100),
                            child: Container(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.10)
                                  : context.appInputFill,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Nút mở nhanh AI Insight nổi bật sắc nét
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const AiInsightScreen()),
                      );
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.violetGlow.withValues(alpha: 0.15)
                            : AppColors.aiBackgroundLight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? AppColors.violetGlow.withValues(alpha: 0.34)
                              : AppColors.aiBorderLight,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 16,
                            color: context.appAiText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.tr('profile_view_ai_analysis'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? AppColors.darkTextPrimary
                                    : context.appAiText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                            color: context.appAccent,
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
      },
    );
  }

  Widget _buildSnapshotColumn({
    required String label,
    required String amountStr,
    required Color color,
  }) {
    final isDark = context.isDarkMode;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? color.withValues(alpha: 0.10)
            : context.appInputFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? color.withValues(alpha: 0.28)
              : context.appBorder,
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.appTextSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amountStr,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Tiêu đề phân mục rõ nét kèm vạch nhấn đồng bộ màu chủ đạo
  Widget _buildSectionTitle(String title) {
    final isDark = context.isDarkMode;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 9),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: context.appAccent,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : context.appTextSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Khung gom nhóm các thiết lập dạng Glassmorphism
  Widget _buildGroupContainer(List<Widget> children) {
    final isDark = context.isDarkMode;
    return Container(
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
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.11)
              : context.appBorder,
        ),
        boxShadow: isDark ? AppColors.cardShadow(context) : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: children,
        ),
      ),
    );
  }

  /// Item menu chuẩn Luxury Fintech: Squircle phát sáng + Title/Subtitle sắc nét + Trailing Pill
  Widget _buildMenuItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    String? trailingText,
    bool highlightTrailing = false,
    VoidCallback? onTap,
    bool showDivider = true,
  }) {
    final isDark = context.isDarkMode;
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  // Squircle Icon phát sáng dịu & độ tương phản cao
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: isDark ? 0.18 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: isDark
                          ? Border.all(
                              color: iconColor.withValues(alpha: 0.38),
                              width: 1,
                            )
                          : null,
                      boxShadow: isDark
                          ? [
                              BoxShadow(
                                color: iconColor.withValues(alpha: 0.24),
                                blurRadius: 10,
                              ),
                            ]
                          : null,
                    ),
                    child: Icon(icon, color: iconColor, size: 20),
                  ),
                  const SizedBox(width: 13),

                  // Title + Subtitle
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: context.appTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.appTextSecondary,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Trailing capsule pill
                  if (trailingText != null) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: highlightTrailing
                              ? context.appAccent.withValues(alpha: 0.16)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : context.appInputFill),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: highlightTrailing
                                ? context.appAccent.withValues(alpha: 0.42)
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.10)
                                    : context.appBorder),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          trailingText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: highlightTrailing
                                ? context.appAccent
                                : context.appTextSecondary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: context.appTextSecondary,
                    ),
                  ] else
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: context.appTextSecondary,
                    ),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: 67,
            endIndent: 16,
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : context.appBorder,
          ),
      ],
    );
  }
}

/// Hiển thị hộp thoại xác nhận đăng xuất phong cách Fintech hiện đại.
/// - Cho phép chạm ra ngoài vùng hộp thoại (`barrierDismissible: true`) hoặc bấm nút `X` / `Hủy` để đóng (tương đương hủy bỏ).
/// - Hai nút hành động cân đối nằm ngang, có thẻ cam kết an toàn dữ liệu đám mây để giao diện thân thiện, bớt khô khan.
Future<bool?> showLogoutConfirmationDialog(
  BuildContext context, {
  String? userEmail,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withAlpha(135),
    builder: (ctx) {
      bool isLoggingOut = false;
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final isDark = dialogContext.isDarkMode;
          return Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                decoration: BoxDecoration(
                  color: dialogContext.appCard,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: dialogContext.appBorder,
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(isDark ? 90 : 35),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Hàng nút đóng nhanh góc phải trên cùng
                    Align(
                      alignment: Alignment.topRight,
                      child: Material(
                        color: dialogContext.appInputFill,
                        shape: const CircleBorder(),
                        child: InkWell(
                          key: const ValueKey('logout_dialog_close'),
                          customBorder: const CircleBorder(),
                          onTap: isLoggingOut
                              ? null
                              : () => Navigator.of(ctx).pop(false),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: dialogContext.appTextSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Biểu tượng trung tâm nhiều lớp hiện đại kèm huy hiệu đám mây
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                dialogContext.appExpense.withAlpha(38),
                                dialogContext.appExpense.withAlpha(14),
                              ],
                            ),
                            border: Border.all(
                              color: dialogContext.appExpense.withAlpha(65),
                              width: 1.2,
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: dialogContext.appExpense.withAlpha(32),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.logout_rounded,
                                color: dialogContext.appExpense,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: dialogContext.appCard,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: dialogContext.appBorder,
                                width: 1,
                              ),
                            ),
                            child: Icon(
                              Icons.cloud_done_rounded,
                              size: 14,
                              color: dialogContext.appIncome,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Tiêu đề thân thiện
                    Text(
                      dialogContext.tr('profile_logout_dialog_title'),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: dialogContext.appTextPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (userEmail != null && userEmail.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: dialogContext.appInputFill,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: dialogContext.appBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.person_outline_rounded,
                              size: 13,
                              color: dialogContext.appTextSecondary,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                userEmail.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: dialogContext.appTextSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),

                    // Nội dung mô tả nhẹ nhàng, tự nhiên
                    Text(
                      dialogContext.tr('profile_logout_dialog_sub'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: dialogContext.appTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Hộp cam kết đồng bộ đám mây tạo điểm nhấn thị giác
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: dialogContext.appIncome
                            .withAlpha(isDark ? 24 : 15),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: dialogContext.appIncome.withAlpha(65),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: dialogContext.appIncome.withAlpha(32),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.verified_user_outlined,
                              size: 16,
                              color: dialogContext.appIncome,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              dialogContext.tr('profile_logout_dialog_content'),
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.35,
                                fontWeight: FontWeight.w600,
                                color: dialogContext.appTextPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Hàng 2 nút hành động cân xứng 50/50
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: const ValueKey('logout_dialog_cancel'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 12),
                              backgroundColor: dialogContext.appInputFill,
                              foregroundColor: dialogContext.appTextPrimary,
                              side: BorderSide(color: dialogContext.appBorder),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            onPressed: isLoggingOut
                                ? null
                                : () => Navigator.of(ctx).pop(false),
                            child: Text(
                              dialogContext.tr('profile_logout_dialog_cancel'),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: dialogContext.appTextPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            key: const ValueKey('logout_dialog_confirm'),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 12),
                              backgroundColor: dialogContext.appExpense,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            onPressed: isLoggingOut
                                ? null
                                : () {
                                    setDialogState(() => isLoggingOut = true);
                                    Navigator.of(ctx).pop(true);
                                  },
                            child: isLoggingOut
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                          Colors.white),
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.logout_rounded, size: 16),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          dialogContext.tr('profile_logout_dialog_action'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
