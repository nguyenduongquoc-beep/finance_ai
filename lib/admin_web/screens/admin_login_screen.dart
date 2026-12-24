import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/auth_service.dart';
import '../services/admin_web_service.dart';
import '../widgets/admin_governance_widgets.dart';
import 'admin_web_shell_screen.dart';

/// Màn hình Đăng nhập dành riêng cho Cổng Quản trị Web (Admin Web Portal).
/// Phong cách Blue & White + Deep Navy đồng bộ với Sidebar & Dashboard Tổng quan:
/// - Desktop (>= 880px, height >= 560px): Bố cục Split-Panel (Brand/Security Navy bên trái + Form đăng nhập trắng bên phải).
/// - Laptop thấp / màn hình hẹp: Card đơn tập trung rõ ràng, không tràn viền.
/// - Nguyên tắc bảo mật:
///   - Không có chức năng đăng ký công khai.
///   - Hỗ trợ Autofill / Trình quản lý mật khẩu chuẩn WCAG (Accessible Authentication).
///   - Kiểm tra nghiêm ngặt quyền Admin & trạng thái khóa; nếu không hợp lệ lập tức signOut & từ chối truy cập.
class AdminLoginScreen extends StatefulWidget {
  final AdminWebService? adminService;
  final Future<String?> Function(String email, String password)?
      customSignInUidProvider;
  final Future<void> Function()? customSignOutHandler;
  final Map<String, dynamic>? tokenClaimsOverride;

  const AdminLoginScreen({
    super.key,
    this.adminService,
    this.customSignInUidProvider,
    this.customSignOutHandler,
    this.tokenClaimsOverride,
  });

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();

  late final AdminWebService _adminService;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _hasAttemptedSubmit = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _adminService = widget.adminService ?? AdminWebService();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _signOutSafely() async {
    if (widget.customSignOutHandler != null) {
      await widget.customSignOutHandler!();
      return;
    }
    try {
      await AuthService().signOut();
    } catch (_) {}
  }

  Future<void> _handleAdminLogin() async {
    setState(() => _hasAttemptedSubmit = true);
    if (!_formKey.currentState!.validate()) {
      final emailInvalid = !_emailCtrl.text.trim().contains('@');
      if (emailInvalid) {
        _emailFocusNode.requestFocus();
      } else {
        _passwordFocusNode.requestFocus();
      }
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      String? uid;
      if (widget.customSignInUidProvider != null) {
        uid = await widget.customSignInUidProvider!(
          _emailCtrl.text.trim(),
          _passwordCtrl.text,
        );
      } else {
        final credential = await AuthService().loginWithEmail(
          email: _emailCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
        uid = credential.user?.uid;
      }

      if (uid == null || uid.isEmpty) {
        setState(() {
          _errorMessage = 'Xác thực không thành công. Vui lòng thử lại.';
        });
        return;
      }

      final accessCheck = await _adminService.verifyAdminAccess(
        uidOverride: uid,
        tokenClaimsOverride: widget.tokenClaimsOverride,
      );

      if (!accessCheck.isAuthorized) {
        await _signOutSafely();
        if (!mounted) return;
        setState(() {
          _errorMessage = accessCheck.errorMessage ??
              'Tài khoản không có quyền truy cập Cổng Quản trị Hệ thống.';
        });
        return;
      }

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => AdminWebShellScreen(
            adminService: _adminService,
            adminUidOverride: uid,
            tokenClaimsOverride: widget.tokenClaimsOverride,
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-disabled') {
        setState(() {
          _errorMessage =
              'Tài khoản này đã bị vô hiệu hóa trên Firebase Authentication.';
        });
      } else {
        setState(() {
          _errorMessage = 'Email hoặc mật khẩu quản trị không chính xác.';
        });
      }
    } catch (_) {
      setState(() {
        _errorMessage = 'Email hoặc mật khẩu quản trị không chính xác.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdminColors.canvasBackground,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFEEF4FF),
              AdminColors.canvasBackground,
              Color(0xFFE7EFFC),
            ],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPad = constraints.maxWidth < 520 ? 16.0 : 28.0;
            final verticalPad = constraints.maxHeight < 520 ? 16.0 : 28.0;
            final useSplitLayout =
                constraints.maxWidth >= 880 && constraints.maxHeight >= 540;
            final maxCardWidth = useSplitLayout ? 960.0 : 460.0;
            final availableWidth =
                (constraints.maxWidth - horizontalPad * 2).clamp(260.0, maxCardWidth);

            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPad,
                  vertical: verticalPad,
                ),
                child: SizedBox(
                  width: availableWidth,
                  child: useSplitLayout
                      ? _buildSplitPortalCard(availableWidth)
                      : _buildSinglePortalCard(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSplitPortalCard(double cardWidth) {
    // Trừ đi viền 2px để tránh làm tròn pixel gây tràn ngang;
    // dùng SizedBox(width:) thay cho Expanded bên trong IntrinsicHeight
    // để IntrinsicHeight đo đúng chiều cao sau khi Text xuống dòng theo chiều rộng thực.
    final innerWidth = (cardWidth - 2).clamp(200.0, 960.0);
    final leftWidth = (innerWidth * 0.45).floorToDouble();
    final rightWidth = innerWidth - leftWidth;

    return Container(
      key: const ValueKey('admin_login_split_card'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AdminColors.cardBorder),
        boxShadow: [
          BoxShadow(
            color: AdminColors.cardShadow.withValues(alpha: 0.08),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: leftWidth,
              child: _buildBrandSecurityPanel(),
            ),
            SizedBox(
              width: rightWidth,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(34, 34, 34, 30),
                child: _buildLoginFormSection(showInlineBrandHeader: false),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSinglePortalCard() {
    return Container(
      key: const ValueKey('admin_login_compact_card'),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AdminColors.cardBorder),
        boxShadow: [
          BoxShadow(
            color: AdminColors.cardShadow.withValues(alpha: 0.07),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: _buildLoginFormSection(showInlineBrandHeader: true),
    );
  }

  Widget _buildBrandLogoBox({double size = 46}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AdminColors.blueBright, AdminColors.blue],
        ),
        borderRadius: BorderRadius.circular(13),
        boxShadow: [
          BoxShadow(
            color: AdminColors.blueBright.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(
        Icons.account_balance_wallet_rounded,
        color: Colors.white,
        size: size * 0.52,
      ),
    );
  }

  Widget _buildBrandSecurityPanel() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AdminColors.sidebarTop, AdminColors.sidebarBottom],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -54,
            right: -46,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AdminColors.blueBright.withValues(alpha: 0.14),
              ),
            ),
          ),
          Positioned(
            bottom: -68,
            left: -40,
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AdminColors.blue.withValues(alpha: 0.12),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(30, 30, 28, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _buildBrandLogoBox(size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Finance AI',
                                style: GoogleFonts.inter(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              Text(
                                'Admin Web Portal',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AdminColors.sidebarTextMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Cổng Quản trị &\nVận hành Hệ thống',
                      style: GoogleFonts.inter(
                        fontSize: 22,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Text(
                      'Trung tâm giám sát tăng trưởng tài khoản, danh mục chuẩn, thông báo hệ thống và tiếp nhận hỗ trợ người dùng.',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        height: 1.48,
                        color: AdminColors.sidebarTextMuted,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _buildSecurityFeatureTile(
                      icon: Icons.verified_user_outlined,
                      title: 'Kiểm soát quyền 3 lớp',
                      subtitle:
                          'Xác thực phiên Admin & thu hồi truy cập theo thời gian thực.',
                    ),
                    const SizedBox(height: 12),
                    _buildSecurityFeatureTile(
                      icon: Icons.privacy_tip_outlined,
                      title: 'Nguyên tắc Zero-Knowledge',
                      subtitle:
                          'Tách biệt tuyệt đối ví tiền, giao dịch và lịch sử AI cá nhân.',
                    ),
                    const SizedBox(height: 12),
                    _buildSecurityFeatureTile(
                      icon: Icons.history_edu_outlined,
                      title: 'Nhật ký Quản trị Bất biến',
                      subtitle:
                          'Mọi tác động quản trị đều được đối soát minh bạch trên Firestore.',
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AdminColors.sidebarSurface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: AdminColors.sidebarBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 16,
                        color: AdminColors.blueLight,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Phiên quản trị được bảo vệ bởi Firestore Security Rules',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: AdminColors.sidebarTextNormal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityFeatureTile({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AdminColors.sidebarSurface,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AdminColors.sidebarBorder),
          ),
          child: Icon(icon, size: 17, color: AdminColors.blueLight),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  height: 1.4,
                  color: AdminColors.sidebarTextMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLoginFormSection({required bool showInlineBrandHeader}) {
    return Form(
      key: _formKey,
      autovalidateMode: _hasAttemptedSubmit
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showInlineBrandHeader) ...[
              Row(
                children: [
                  _buildBrandLogoBox(size: 46),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Finance AI — Admin Portal',
                          style: GoogleFonts.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AdminColors.inkPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Cổng quản trị & vận hành hệ thống',
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: AdminColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
            ] else ...[
              const Row(
                children: [
                  AdminDotPill(
                    label: 'ADMIN ACCESS',
                    color: AdminColors.blue,
                    backgroundColor: AdminColors.blueSoftBg,
                    icon: Icons.admin_panel_settings_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Đăng nhập Quản trị viên',
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AdminColors.inkPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Vui lòng xác thực tài khoản quản trị để tiếp tục điều hành hệ thống.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AdminColors.inkSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
            ],
            const AdminBannerStrip(
              icon: Icons.verified_user_outlined,
              text:
                  'Khu vực giới hạn quyền hạn. Chỉ tài khoản được cấp quyền Quản trị viên (Admin) mới được phép truy cập.',
            ),
            const SizedBox(height: 22),
            Text(
              'Email Quản trị viên',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AdminColors.inkPrimary,
              ),
            ),
            const SizedBox(height: 7),
            TextFormField(
              key: const ValueKey('admin_login_email'),
              controller: _emailCtrl,
              focusNode: _emailFocusNode,
              enabled: !_isLoading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              onFieldSubmitted: (_) => _passwordFocusNode.requestFocus(),
              style: GoogleFonts.inter(
                fontSize: 13.5,
                color: AdminColors.inkPrimary,
              ),
              decoration: _authInputDecoration(
                hintText: 'admin@financeai.vn',
                prefixIcon: Icons.email_outlined,
              ),
              validator: (v) {
                if (v == null || !v.trim().contains('@')) {
                  return 'Vui lòng nhập email hợp lệ';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Mật khẩu',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AdminColors.inkPrimary,
              ),
            ),
            const SizedBox(height: 7),
            TextFormField(
              key: const ValueKey('admin_login_password'),
              controller: _passwordCtrl,
              focusNode: _passwordFocusNode,
              enabled: !_isLoading,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _isLoading ? null : _handleAdminLogin(),
              style: GoogleFonts.inter(
                fontSize: 13.5,
                color: AdminColors.inkPrimary,
              ),
              decoration: _authInputDecoration(
                hintText: '••••••••',
                prefixIcon: Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  tooltip:
                      _obscurePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                    color: AdminColors.inkSecondary,
                  ),
                  onPressed: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                ),
              ),
              validator: (v) {
                if (v == null || v.length < 6) {
                  return 'Mật khẩu tối thiểu 6 ký tự';
                }
                return null;
              },
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Container(
                  key: const ValueKey('admin_login_error_banner'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AdminColors.crimsonSoftBg,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: AdminColors.crimson.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AdminColors.crimson,
                        size: 18,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: AdminColors.crimson,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                key: const ValueKey('admin_login_submit_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AdminColors.blue,
                  disabledBackgroundColor:
                      AdminColors.blue.withValues(alpha: 0.65),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                onPressed: _isLoading ? null : _handleAdminLogin,
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.login_rounded, size: 19),
                label: Text(
                  _isLoading
                      ? 'Đang xác thực quyền Admin...'
                      : 'Đăng nhập Quản trị',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Không hỗ trợ đăng ký công khai. Cấp hoặc thu hồi quyền Admin được quản lý tập trung qua Firebase Console.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: AdminColors.inkMuted,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _authInputDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.inter(
        fontSize: 13.5,
        color: AdminColors.inkMuted,
      ),
      prefixIcon: Icon(
        prefixIcon,
        size: 19,
        color: AdminColors.inkSecondary,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AdminColors.subtleSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AdminColors.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AdminColors.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AdminColors.blue, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AdminColors.crimson, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AdminColors.crimson, width: 1.6),
      ),
    );
  }
}
