import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../services/support_service.dart';
import '../../utils/constants.dart';
import '../services/admin_web_service.dart';
import '../widgets/admin_governance_widgets.dart';
import 'admin_announcements_and_logs_view.dart';
import 'admin_categories_view.dart';
import 'admin_login_screen.dart';
import 'admin_overview_view.dart';
import 'admin_support_center_view.dart';
import 'admin_users_view.dart';

/// Khung giao diện chính của Cổng Quản trị Web (Admin Web Portal Shell).
/// Bao gồm:
/// - Lớp bảo vệ quyền Admin theo thời gian thực (Realtime Admin Route Guard).
/// - Thanh điều hướng bên trái (Sidebar) chuẩn Web Desktop / Drawer trên màn hình hẹp.
/// - 6 khu vực quản trị vận hành & hỗ trợ:
///   0. Dashboard Tổng quan
///   1. Quản lý Người dùng
///   2. Danh mục Hệ thống
///   3. Thông báo Hệ thống
///   4. Nhật ký Quản trị
///   5. Tư vấn & Hỗ trợ
class AdminWebShellScreen extends StatefulWidget {
  final AdminWebService? adminService;
  final SupportService? supportService;
  final String? adminUidOverride;
  final Map<String, dynamic>? tokenClaimsOverride;
  final Future<void> Function()? customSignOutHandler;
  final int initialIndex;

  const AdminWebShellScreen({
    super.key,
    this.adminService,
    this.supportService,
    this.adminUidOverride,
    this.tokenClaimsOverride,
    this.customSignOutHandler,
    this.initialIndex = 0,
  });

  @override
  State<AdminWebShellScreen> createState() => _AdminWebShellScreenState();
}

class _AdminWebShellScreenState extends State<AdminWebShellScreen> {
  late final AdminWebService _adminService;
  late final SupportService _supportService;
  late final Stream<int> _supportUnreadCountStream;
  late final Stream<AppUser?>? _userProfileStream;
  final ScrollController _sidebarScrollController = ScrollController();
  late int _selectedIndex;
  String? _pendingSupportTicketId;
  bool _isSidebarCollapsed = false;
  bool _isCheckingInitialAuth = true;
  AdminAuthCheckResult? _initialAuthCheck;

  static const int _supportTabIndex = 5;
  static const double _sidebarExpandedWidth = 264.0;
  static const double _sidebarCollapsedWidth = 76.0;
  static const Duration _sidebarAnimDuration = Duration(milliseconds: 200);

  static const List<Map<String, dynamic>> _navItems = [
    {
      'title': 'Dashboard Tổng quan',
      'subtitle': 'Tổng quan hoạt động và thống kê hệ thống',
      'icon': Icons.dashboard_outlined,
      'activeIcon': Icons.dashboard_rounded,
    },
    {
      'title': 'Quản lý Người dùng',
      'subtitle': 'Tra cứu hồ sơ vận hành, trạng thái và bảo mật tài khoản',
      'icon': Icons.people_outline_rounded,
      'activeIcon': Icons.people_rounded,
    },
    {
      'title': 'Danh mục Hệ thống',
      'subtitle': 'Quản lý danh mục mặc định đồng bộ trên ứng dụng',
      'icon': Icons.category_outlined,
      'activeIcon': Icons.category_rounded,
    },
    {
      'title': 'Thông báo Hệ thống',
      'subtitle': 'Quản lý thông báo hiển thị trên toàn hệ thống',
      'icon': Icons.campaign_outlined,
      'activeIcon': Icons.campaign_rounded,
    },
    {
      'title': 'Nhật ký Quản trị',
      'subtitle': 'Lịch sử thao tác bất biến phục vụ kiểm toán vận hành',
      'icon': Icons.history_edu_outlined,
      'activeIcon': Icons.history_edu_rounded,
    },
    {
      'title': 'Tư vấn & Hỗ trợ',
      'subtitle': 'Tiếp nhận và phản hồi yêu cầu hỗ trợ người dùng',
      'icon': Icons.support_agent_outlined,
      'activeIcon': Icons.support_agent_rounded,
    },
  ];

  @override
  void initState() {
    super.initState();
    _adminService = widget.adminService ?? AdminWebService();
    _supportService = widget.supportService ??
        SupportService(
          firestore: _adminService.firestoreService.firestoreInstance,
        );
    _supportUnreadCountStream = _supportService.streamAdminUnreadCount();
    final initialUid = _resolvedAdminUid;
    _userProfileStream = initialUid.isNotEmpty
        ? _adminService.firestoreService.streamUserProfile(initialUid)
        : null;
    _selectedIndex = widget.initialIndex.clamp(0, _navItems.length - 1);
    _verifyInitialAccess();
  }

  @override
  void dispose() {
    _sidebarScrollController.dispose();
    super.dispose();
  }

  String get _resolvedAdminUid =>
      widget.adminUidOverride ?? FirebaseAuth.instance.currentUser?.uid ?? '';

  Future<void> _verifyInitialAccess() async {
    final res = await _adminService.verifyAdminAccess(
      uidOverride: _resolvedAdminUid,
      tokenClaimsOverride: widget.tokenClaimsOverride,
    );
    if (!mounted) return;
    setState(() {
      _initialAuthCheck = res;
      _isCheckingInitialAuth = false;
    });
  }

  Future<void> _handleLogout() async {
    if (widget.customSignOutHandler != null) {
      await widget.customSignOutHandler!();
    } else {
      try {
        await AuthService().signOut();
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => AdminLoginScreen(
          adminService: _adminService,
          tokenClaimsOverride: widget.tokenClaimsOverride,
        ),
      ),
      (route) => false,
    );
  }

  Widget _buildUnauthorizedBlockScreen(String message) {
    return Scaffold(
      backgroundColor: AdminColors.canvasBackground,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            key: const ValueKey('admin_unauthorized_guard_view'),
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.gpp_bad_rounded,
                  size: 56,
                  color: AppColors.expense,
                ),
                const SizedBox(height: 16),
                Text(
                  'Truy cập bị từ chối',
                  style: GoogleFonts.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    color: AppColors.slate600,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  key: const ValueKey('admin_guard_back_to_login_btn'),
                  onPressed: _handleLogout,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Quay lại Đăng nhập Quản trị'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingInitialAuth) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final initialCheck = _initialAuthCheck;
    if (initialCheck == null || !initialCheck.isAuthorized) {
      return _buildUnauthorizedBlockScreen(
        initialCheck?.errorMessage ??
            'Tài khoản hiện tại không có quyền Quản trị viên (Admin).',
      );
    }

    final uid = _resolvedAdminUid;

    return StreamBuilder<AppUser?>(
      stream: _userProfileStream,
      builder: (context, snapshot) {
        final hasLiveSnapshot =
            snapshot.connectionState == ConnectionState.active ||
                snapshot.connectionState == ConnectionState.done;
        final liveUser =
            hasLiveSnapshot ? snapshot.data : initialCheck.userProfile;

        if (liveUser != null && liveUser.isLocked) {
          return _buildUnauthorizedBlockScreen(
            'Tài khoản quản trị viên này vừa bị khóa. Phiên làm việc đã bị thu hồi.',
          );
        }

        if (liveUser == null || !liveUser.isAdmin) {
          return _buildUnauthorizedBlockScreen(
            'Tài khoản không có quyền Quản trị viên (Admin) để truy cập trang này.',
          );
        }

        final adminEmail = liveUser.email;
        final adminName = liveUser.name.isNotEmpty
            ? liveUser.name
            : 'Quản trị viên';

        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 860;

            return Scaffold(
              backgroundColor: AdminColors.canvasBackground,
              drawer: isDesktop
                  ? null
                  : Drawer(
                      child: _buildSidebarContent(
                        adminName: adminName,
                        adminEmail: adminEmail,
                        closeDrawerOnTap: true,
                        isCollapsed: false,
                        allowCollapseToggle: false,
                      ),
                    ),
              body: Row(
                children: [
                  if (isDesktop)
                    AnimatedContainer(
                      key: const ValueKey('admin_sidebar_container'),
                      duration: _sidebarAnimDuration,
                      curve: Curves.fastOutSlowIn,
                      width: _isSidebarCollapsed
                          ? _sidebarCollapsedWidth
                          : _sidebarExpandedWidth,
                      child: ClipRect(
                        child: _buildSidebarContent(
                          adminName: adminName,
                          adminEmail: adminEmail,
                          closeDrawerOnTap: false,
                          isCollapsed: _isSidebarCollapsed,
                          allowCollapseToggle: true,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        _buildTopBar(
                          isDesktop: isDesktop,
                          adminName: adminName,
                          adminEmail: adminEmail,
                        ),
                        Expanded(
                          child: _buildActiveView(
                            adminUid: uid,
                            adminEmail: adminEmail,
                            adminName: adminName,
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
      },
    );
  }

  Widget _buildSidebarBrandLogoIcon({bool showExpandCue = false}) {
    final logoBox = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AdminColors.blueBright, AdminColors.blue],
        ),
        borderRadius: BorderRadius.circular(11),
        boxShadow: [
          BoxShadow(
            color: AdminColors.blueBright.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: const Icon(
        Icons.account_balance_wallet_rounded,
        color: Colors.white,
        size: 22,
      ),
    );

    if (!showExpandCue) return logoBox;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        logoBox,
        Positioned(
          right: -6,
          bottom: -4,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: AdminColors.sidebarSurface,
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            child: const Icon(
              Icons.chevron_right_rounded,
              key: ValueKey('admin_sidebar_chevron_expand'),
              size: 13,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showZeroKnowledgePrivacyDialog() {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
          contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AdminColors.blueSoftBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.privacy_tip_rounded,
                  color: AdminColors.blue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Bảo mật Dữ liệu Riêng tư',
                  style: GoogleFonts.inter(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: AdminColors.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hệ thống Admin Web Portal tuân thủ tuyệt đối nguyên tắc Zero-Knowledge Privacy:',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AdminColors.inkSecondary,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AdminColors.subtleSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AdminColors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dữ liệu cá nhân được bảo vệ (Admin không truy cập):',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AdminColors.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Admin không truy cập ví, giao dịch, ngân sách, mục tiêu tiết kiệm, lịch định kỳ, kế hoạch tháng hay nội dung chat AI của User.',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          color: AdminColors.inkSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Quản trị viên chỉ tiếp cận siêu dữ liệu vận hành tài khoản (tên, email, UID, trạng thái hoạt động/khóa), danh mục hệ thống, thông báo, nhật ký quản trị bất biến và yêu cầu CSKH người dùng gửi lên.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AdminColors.inkSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AdminColors.blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Đã hiểu'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSidebarContent({
    required String adminName,
    required String adminEmail,
    required bool closeDrawerOnTap,
    required bool isCollapsed,
    required bool allowCollapseToggle,
  }) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AdminColors.sidebarTop, AdminColors.sidebarBottom],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, sideConstraints) {
            // Neo cố định tọa độ trục dọc của Logo (x = 18px) và các Icon điều hướng (x = 28px)
            // trong suốt quá trình thu phóng 76px <-> 264px để hoàn toàn không bị giật hay nhảy vị trí.
            final showExpandedLabels =
                !isCollapsed &&
                (!allowCollapseToggle || sideConstraints.maxWidth >= 145);
            final textAreaWidth =
                (sideConstraints.maxWidth - 78).clamp(0.0, 186.0);
            final availableHeight = sideConstraints.maxHeight;

            // Khi chiều cao màn hình đủ thoáng (>= 520px), hiển thị thẻ Bảo mật dạng pill thu gọn
            // ở khu vực đáy. Khi màn hình thấp (< 520px), ưu tiên toàn bộ không gian cho danh sách
            // chức năng và giữ mục xem Bảo mật ngay trong menu tài khoản để không che khuất điều hướng.
            final showPrivacyBannerInFooter =
                showExpandedLabels &&
                sideConstraints.maxWidth >= 210 &&
                availableHeight >= 520;
            final showCollapsedPrivacyIcon =
                !showExpandedLabels && availableHeight >= 460;
            final showAccountBarInFooter = availableHeight >= 300;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // KHU VỰC 1 (TRÊN - CỐ ĐỊNH): Logo Finance AI & nút thu gọn/mở rộng Sidebar
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                  child: Tooltip(
                    message: allowCollapseToggle
                        ? (isCollapsed
                            ? 'Mở rộng thanh điều hướng'
                            : 'Thu gọn thanh điều hướng')
                        : 'Finance AI Admin Web Portal',
                    waitDuration: const Duration(milliseconds: 220),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        key: const ValueKey('admin_sidebar_logo_toggle'),
                        borderRadius: BorderRadius.circular(12),
                        mouseCursor: allowCollapseToggle
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.basic,
                        hoverColor: Colors.white.withValues(alpha: 0.08),
                        highlightColor: Colors.white.withValues(alpha: 0.10),
                        splashColor:
                            AdminColors.blueBright.withValues(alpha: 0.22),
                        onTap: allowCollapseToggle
                            ? () {
                                setState(() {
                                  _isSidebarCollapsed = !_isSidebarCollapsed;
                                });
                              }
                            : null,
                        child: SizedBox(
                          height: 48,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              children: [
                                _buildSidebarBrandLogoIcon(
                                  showExpandCue:
                                      allowCollapseToggle &&
                                      !showExpandedLabels,
                                ),
                                if (showExpandedLabels &&
                                    textAreaWidth > 20) ...[
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: ClipRect(
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  'Finance AI',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: GoogleFonts.inter(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.white,
                                                    letterSpacing: -0.2,
                                                  ),
                                                ),
                                                Text(
                                                  'Admin Web Portal',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: GoogleFonts.inter(
                                                    fontSize: 11.5,
                                                    color: AdminColors
                                                        .sidebarTextMuted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (allowCollapseToggle &&
                                              sideConstraints.maxWidth >=
                                                  210) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              width: 26,
                                              height: 26,
                                              decoration: BoxDecoration(
                                                color: Colors.white
                                                    .withValues(alpha: 0.08),
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                border: Border.all(
                                                  color:
                                                      AdminColors.sidebarBorder,
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.chevron_left_rounded,
                                                key: ValueKey(
                                                  'admin_sidebar_chevron_collapse',
                                                ),
                                                size: 18,
                                                color: AdminColors
                                                    .sidebarTextNormal,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  color: AdminColors.sidebarBorder,
                ),
                const SizedBox(height: 8),

                // KHU VỰC 2 (GIỮA - CUỘN ĐỘC LẬP): Danh sách chức năng quản trị
                Expanded(
                  child: ScrollbarTheme(
                    data: ScrollbarThemeData(
                      thumbColor: WidgetStatePropertyAll(
                        Colors.white.withValues(alpha: 0.28),
                      ),
                      thickness: const WidgetStatePropertyAll(4),
                      radius: const Radius.circular(999),
                    ),
                    child: Scrollbar(
                      key: const ValueKey('admin_sidebar_nav_scroll'),
                      controller: _sidebarScrollController,
                      interactive: true,
                      child: ListView.builder(
                        controller: _sidebarScrollController,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        itemCount: _navItems.length,
                        itemBuilder: (context, index) {
                          final item = _navItems[index];
                          final title = item['title'] as String;
                          final isSelected = _selectedIndex == index;
                          final iconData = isSelected
                              ? item['activeIcon'] as IconData
                              : item['icon'] as IconData;

                          Widget navButton = Container(
                            decoration: isSelected
                                ? BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                      colors: [
                                        AdminColors.blue,
                                        AdminColors.blueBright,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(11),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AdminColors.blueBright
                                            .withValues(alpha: 0.30),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  )
                                : BoxDecoration(
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                            child: Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                              child: InkWell(
                                key: ValueKey('admin_nav_tab_$index'),
                                borderRadius: BorderRadius.circular(11),
                                hoverColor: isSelected
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : Colors.white.withValues(alpha: 0.08),
                                onTap: () {
                                  setState(() => _selectedIndex = index);
                                  if (closeDrawerOnTap &&
                                      Navigator.canPop(context)) {
                                    Navigator.pop(context);
                                  }
                                },
                                child: SizedBox(
                                  height: 44,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    child: Row(
                                      children: [
                                        index == _supportTabIndex &&
                                                !showExpandedLabels
                                            ? StreamBuilder<int>(
                                                stream:
                                                    _supportUnreadCountStream,
                                                builder: (context, snap) {
                                                  final unread = snap.data ?? 0;
                                                  return Stack(
                                                    clipBehavior: Clip.none,
                                                    children: [
                                                      Icon(
                                                        iconData,
                                                        size: 20,
                                                        color: isSelected
                                                            ? Colors.white
                                                            : AdminColors
                                                                .sidebarTextMuted,
                                                      ),
                                                      if (unread > 0)
                                                        Positioned(
                                                          right: -8,
                                                          top: -6,
                                                          child: Container(
                                                            key: const ValueKey(
                                                              'admin_support_sidebar_badge',
                                                            ),
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              horizontal: 5,
                                                              vertical: 1.5,
                                                            ),
                                                            decoration:
                                                                BoxDecoration(
                                                              color:
                                                                  const Color(
                                                                0xFFEF4444,
                                                              ),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          999),
                                                            ),
                                                            child: Text(
                                                              unread > 49
                                                                  ? '49+'
                                                                  : '$unread',
                                                              style:
                                                                  const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 9.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  );
                                                },
                                              )
                                            : Icon(
                                                iconData,
                                                size: 20,
                                                color: isSelected
                                                    ? Colors.white
                                                    : AdminColors
                                                        .sidebarTextMuted,
                                              ),
                                        if (showExpandedLabels) ...[
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.inter(
                                                fontSize: 13.5,
                                                fontWeight: isSelected
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                                color: isSelected
                                                    ? Colors.white
                                                    : AdminColors
                                                        .sidebarTextNormal,
                                              ),
                                            ),
                                          ),
                                          if (index == _supportTabIndex &&
                                              sideConstraints.maxWidth >= 210)
                                            StreamBuilder<int>(
                                              stream:
                                                  _supportUnreadCountStream,
                                              builder: (context, snap) {
                                                final unread = snap.data ?? 0;
                                                if (unread <= 0) {
                                                  return const SizedBox
                                                      .shrink();
                                                }
                                                return Container(
                                                  key: const ValueKey(
                                                    'admin_support_sidebar_badge',
                                                  ),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0xFFEF4444,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            999),
                                                  ),
                                                  child: Text(
                                                    unread > 49
                                                        ? '49+'
                                                        : '$unread',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );

                          if (!showExpandedLabels) {
                            navButton = Tooltip(
                              message: title,
                              preferBelow: false,
                              waitDuration: const Duration(milliseconds: 120),
                              child: navButton,
                            );
                          }

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: navButton,
                          );
                        },
                      ),
                    ),
                  ),
                ),

                // KHU VỰC 3 (DƯỚI - CỐ ĐỊNH GỌN): Bảo mật thu gọn (nhấn xem chi tiết) & Menu tài khoản Admin
                if (showPrivacyBannerInFooter ||
                    showCollapsedPrivacyIcon ||
                    showAccountBarInFooter) ...[
                  Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    color: AdminColors.sidebarBorder,
                  ),
                  if (showExpandedLabels)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showPrivacyBannerInFooter) ...[
                            Tooltip(
                              message: 'Nhấn để xem chi tiết nguyên tắc bảo mật',
                              child: Material(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                                child: InkWell(
                                  key: const ValueKey(
                                    'admin_sidebar_privacy_card',
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  hoverColor:
                                      Colors.white.withValues(alpha: 0.11),
                                  onTap: _showZeroKnowledgePrivacyDialog,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: AdminColors.sidebarBorder,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.privacy_tip_outlined,
                                          size: 15,
                                          color: AdminColors.blueLight,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Bảo mật Dữ liệu Riêng tư',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.inter(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  AdminColors.sidebarTextNormal,
                                            ),
                                          ),
                                        ),
                                        const Icon(
                                          Icons.info_outline_rounded,
                                          size: 14,
                                          color: AdminColors.sidebarTextMuted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                          if (showAccountBarInFooter)
                            _buildSidebarAccountMenuButton(
                              adminName: adminName,
                              adminEmail: adminEmail,
                              isCollapsed: false,
                            ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showCollapsedPrivacyIcon) ...[
                            Tooltip(
                              message:
                                  'Bảo mật Dữ liệu Riêng tư (Nhấn để xem)',
                              preferBelow: false,
                              child: Material(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  hoverColor:
                                      Colors.white.withValues(alpha: 0.12),
                                  onTap: _showZeroKnowledgePrivacyDialog,
                                  child: const SizedBox(
                                    width: 40,
                                    height: 36,
                                    child: Center(
                                      child: Icon(
                                        Icons.privacy_tip_outlined,
                                        size: 18,
                                        color: AdminColors.blueLight,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                          if (showAccountBarInFooter)
                            _buildSidebarAccountMenuButton(
                              adminName: adminName,
                              adminEmail: adminEmail,
                              isCollapsed: true,
                            ),
                        ],
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSidebarAccountMenuButton({
    required String adminName,
    required String adminEmail,
    required bool isCollapsed,
  }) {
    return PopupMenuButton<String>(
      key: const ValueKey('admin_sidebar_account_menu'),
      tooltip: isCollapsed
          ? '$adminName${adminEmail.isNotEmpty ? ' · $adminEmail' : ''}'
          : 'Tùy chọn tài khoản quản trị',
      color: Colors.white,
      elevation: 8,
      offset: const Offset(0, -10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AdminColors.cardBorder),
      ),
      onSelected: (value) {
        if (value == 'privacy') {
          _showZeroKnowledgePrivacyDialog();
        } else if (value == 'logout') {
          _handleLogout();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: AdminColors.blueSoftBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_rounded,
                  size: 18,
                  color: AdminColors.blue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      adminName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AdminColors.inkPrimary,
                      ),
                    ),
                    if (adminEmail.isNotEmpty)
                      Text(
                        adminEmail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: AdminColors.inkSecondary,
                        ),
                      ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: AdminColors.blueSoftBg,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Quản trị viên',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AdminColors.blue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          key: const ValueKey('admin_sidebar_menu_privacy'),
          value: 'privacy',
          child: Row(
            children: [
              const Icon(
                Icons.privacy_tip_outlined,
                size: 17,
                color: AdminColors.blue,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bảo mật Dữ liệu Riêng tư',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AdminColors.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          key: const ValueKey('admin_sidebar_logout_btn'),
          value: 'logout',
          child: Row(
            children: [
              const Icon(
                Icons.logout_rounded,
                size: 17,
                color: AdminColors.crimson,
              ),
              const SizedBox(width: 10),
              Text(
                'Đăng xuất',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AdminColors.crimson,
                ),
              ),
            ],
          ),
        ),
      ],
      child: isCollapsed
          ? Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AdminColors.blueLight.withValues(alpha: 0.45),
                ),
              ),
              child: const Icon(
                Icons.person_rounded,
                size: 19,
                color: Colors.white,
              ),
            )
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: AdminColors.sidebarBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AdminColors.blueBright.withValues(alpha: 0.28),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AdminColors.blueLight.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          adminName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        if (adminEmail.isNotEmpty)
                          Text(
                            adminEmail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              color: AdminColors.sidebarTextMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.unfold_more_rounded,
                    size: 16,
                    color: AdminColors.sidebarTextMuted,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildTopBar({
    required bool isDesktop,
    required String adminName,
    required String adminEmail,
  }) {
    final currentItem = _navItems[_selectedIndex];
    final currentTitle = currentItem['title'] as String;
    final currentSubtitle = currentItem['subtitle'] as String? ?? '';

    return Container(
      height: 68,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 24 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(bottom: BorderSide(color: AdminColors.cardBorder)),
        boxShadow: [
          BoxShadow(
            color: AdminColors.cardShadow.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          if (!isDesktop) ...[
            Builder(
              builder: (ctx) => IconButton(
                icon: const Icon(
                  Icons.menu_rounded,
                  color: AdminColors.inkPrimary,
                ),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
            const SizedBox(width: 6),
          ] else ...[
            Tooltip(
              message: _isSidebarCollapsed
                  ? 'Mở rộng thanh điều hướng'
                  : 'Thu gọn thanh điều hướng',
              child: InkWell(
                key: const ValueKey('admin_topbar_sidebar_toggle'),
                borderRadius: BorderRadius.circular(999),
                onTap: () =>
                    setState(() => _isSidebarCollapsed = !_isSidebarCollapsed),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AdminColors.blueSoftBg,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AdminColors.blue.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Icon(
                    _isSidebarCollapsed
                        ? Icons.format_indent_increase_rounded
                        : Icons.format_indent_decrease_rounded,
                    size: 18,
                    color: AdminColors.blue,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  currentTitle,
                  style: GoogleFonts.inter(
                    fontSize: isDesktop ? 18 : 16,
                    fontWeight: FontWeight.w700,
                    color: AdminColors.inkPrimary,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (currentSubtitle.isNotEmpty)
                  Text(
                    currentSubtitle,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AdminColors.inkSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AdminColors.subtleSurface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AdminColors.cardBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      color: AdminColors.blueSoftBg,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      size: 14,
                      color: AdminColors.blue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      adminEmail.isNotEmpty
                          ? '$adminName · $adminEmail'
                          : adminName,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AdminColors.inkPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 22, color: AdminColors.cardBorder),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            key: const ValueKey('admin_shell_logout_btn'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              foregroundColor: AdminColors.inkSecondary,
              backgroundColor: Colors.white,
              side: const BorderSide(color: AdminColors.cardBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _handleLogout,
            icon: const Icon(Icons.logout_rounded, size: 16),
            label: Text(
              'Đăng xuất',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openSupportTicketFromUserDetail(String ticketId) {
    final cleanId = ticketId.trim();
    if (cleanId.isEmpty) return;
    setState(() {
      _pendingSupportTicketId = cleanId;
      _selectedIndex = _supportTabIndex;
    });
  }

  Widget _buildActiveView({
    required String adminUid,
    required String adminEmail,
    required String adminName,
  }) {
    switch (_selectedIndex) {
      case 0:
        return AdminOverviewView(
          adminService: _adminService,
          currentAdminUid: adminUid,
          tokenClaimsOverride: widget.tokenClaimsOverride,
          onNavigateTab: (idx) => setState(() => _selectedIndex = idx),
        );
      case 1:
        return AdminUsersManagementView(
          adminService: _adminService,
          currentAdminUid: adminUid,
          currentAdminEmail: adminEmail,
          tokenClaimsOverride: widget.tokenClaimsOverride,
          onOpenSupportTicket: _openSupportTicketFromUserDetail,
        );
      case 2:
        return AdminCategoriesManagementView(
          adminService: _adminService,
          currentAdminUid: adminUid,
          currentAdminEmail: adminEmail,
          tokenClaimsOverride: widget.tokenClaimsOverride,
        );
      case 3:
        return AdminAnnouncementsView(
          adminService: _adminService,
          currentAdminUid: adminUid,
          currentAdminEmail: adminEmail,
          tokenClaimsOverride: widget.tokenClaimsOverride,
        );
      case 4:
        return AdminAuditLogsView(
          adminService: _adminService,
        );
      case _supportTabIndex:
        return AdminSupportCenterView(
          supportService: _supportService,
          currentAdminUid: adminUid,
          currentAdminName: adminName,
          initialTicketId: _pendingSupportTicketId,
          onInitialTicketHandled: () {
            if (mounted && _pendingSupportTicketId != null) {
              setState(() => _pendingSupportTicketId = null);
            }
          },
        );
      default:
        return AdminOverviewView(
          adminService: _adminService,
          currentAdminUid: adminUid,
          tokenClaimsOverride: widget.tokenClaimsOverride,
          onNavigateTab: (idx) => setState(() => _selectedIndex = idx),
        );
    }
  }
}
