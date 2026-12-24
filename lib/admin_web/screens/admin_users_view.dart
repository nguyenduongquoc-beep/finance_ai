import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../models/admin_audit_log_model.dart';
import '../../models/support_ticket_model.dart';
import '../../models/user_model.dart';
import '../../widgets/app_snackbar.dart';
import '../services/admin_web_service.dart';
import '../widgets/admin_governance_widgets.dart';

/// 5 nhóm lý do chuẩn hóa khi Quản trị viên khóa tài khoản người dùng.
enum AdminLockReasonPreset {
  termsViolation('terms_violation', 'Vi phạm điều khoản sử dụng'),
  supportAbuse('support_abuse', 'Gửi tin nhắn rác / Lạm dụng hệ thống hỗ trợ'),
  suspiciousAccess('suspicious_access', 'Nghi vấn truy cập bất thường'),
  userRequested('user_requested', 'Khóa tạm thời theo yêu cầu chủ tài khoản'),
  other('other', 'Lý do khác');

  final String code;
  final String label;
  const AdminLockReasonPreset(this.code, this.label);
}

enum _UserRegistrationRange {
  all('all', 'Mọi thời gian'),
  last7Days('7d', '7 ngày qua'),
  last30Days('30d', '30 ngày qua');

  final String code;
  final String label;
  const _UserRegistrationRange(this.code, this.label);
}

enum _UserSortOption {
  newestRegistered('newest', 'Mới đăng ký nhất'),
  lastActive('last_active', 'Hoạt động gần nhất');

  final String code;
  final String label;
  const _UserSortOption(this.code, this.label);
}

enum _UserProviderFilter {
  all('all', 'Mọi nguồn ĐN'),
  password('password', 'Email/Mật khẩu'),
  google('google', 'Google');

  final String code;
  final String label;
  const _UserProviderFilter(this.code, this.label);
}

/// Màn hình Quản lý Tài khoản Người dùng trên Admin Web Portal (100% thuần Firebase Spark).
/// - Đọc/ghi trực tiếp qua Cloud Firestore + `WriteBatch` được bảo vệ bởi `firestore.rules`.
/// - Zero-Knowledge tuyệt đối: chỉ đọc siêu dữ liệu vận hành phi tài chính trên `users/{uid}`.
/// - Thiết kế chuẩn Blue & White mật độ cao, tự co giãn đa kích thước (không tràn layout).
class AdminUsersManagementView extends StatefulWidget {
  final AdminWebService adminService;
  final String currentAdminUid;
  final String currentAdminEmail;
  final Map<String, dynamic>? tokenClaimsOverride;
  final ValueChanged<String>? onOpenSupportTicket;

  const AdminUsersManagementView({
    super.key,
    required this.adminService,
    required this.currentAdminUid,
    required this.currentAdminEmail,
    this.tokenClaimsOverride,
    this.onOpenSupportTicket,
  });

  @override
  State<AdminUsersManagementView> createState() =>
      _AdminUsersManagementViewState();
}

class _AdminUsersManagementViewState extends State<AdminUsersManagementView> {
  static const int _pageSize = 25;

  final _searchCtrl = TextEditingController();
  late Stream<List<AppUser>> _usersStream;

  int _limit = _pageSize;
  String _searchQuery = '';
  String _statusFilter = 'all'; // 'all' | 'active' | 'locked'
  _UserRegistrationRange _registrationRange = _UserRegistrationRange.all;
  _UserSortOption _sortOption = _UserSortOption.newestRegistered;
  _UserProviderFilter _providerFilter = _UserProviderFilter.all;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _usersStream = _buildUsersStream();
  }

  @override
  void didUpdateWidget(covariant AdminUsersManagementView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.adminService != widget.adminService ||
        oldWidget.currentAdminUid != widget.currentAdminUid) {
      _limit = _pageSize;
      _usersStream = _buildUsersStream();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Stream<List<AppUser>> _buildUsersStream() {
    return widget.adminService.streamUsersDirectoryForAdmin(limit: _limit);
  }

  void _refreshUsers() {
    setState(() {
      _usersStream = _buildUsersStream();
    });
  }

  void _loadMoreUsers() {
    setState(() {
      _limit += _pageSize;
      _usersStream = _buildUsersStream();
    });
  }

  bool get _hasActiveFilters =>
      _statusFilter != 'all' ||
      _registrationRange != _UserRegistrationRange.all ||
      _sortOption != _UserSortOption.newestRegistered ||
      _providerFilter != _UserProviderFilter.all ||
      _searchQuery.isNotEmpty;

  void _resetFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = 'all';
      _registrationRange = _UserRegistrationRange.all;
      _sortOption = _UserSortOption.newestRegistered;
      _providerFilter = _UserProviderFilter.all;
    });
  }

  Future<void> _showUserDetailsDialog(AppUser user) async {
    final selectedTicketId = await showDialog<String>(
      context: context,
      builder: (ctx) => _UserOperationalDetailDialog(
        user: user,
        adminService: widget.adminService,
      ),
    );
    if (!mounted || selectedTicketId == null || selectedTicketId.isEmpty) return;
    widget.onOpenSupportTicket?.call(selectedTicketId);
  }

  Future<void> _confirmAndToggleLock(AppUser user) async {
    if (_isSubmitting) return;
    if (user.uid == widget.currentAdminUid || user.isAdmin) return;

    final willLock = !user.isLocked;
    final String? finalReason;
    if (willLock) {
      finalReason = await showDialog<String>(
        context: context,
        builder: (_) => _LockAccountDialog(targetUser: user),
      );
    } else {
      finalReason = await showDialog<String>(
        context: context,
        builder: (_) => _UnlockAccountDialog(targetUser: user),
      );
    }

    if (finalReason == null || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      await widget.adminService.setUserAccountStatus(
        adminUid: widget.currentAdminUid,
        adminEmail: widget.currentAdminEmail,
        targetUser: user,
        lockAccount: willLock,
        reason: finalReason,
        tokenClaimsOverride: widget.tokenClaimsOverride,
      );

      if (!mounted) return;
      AppSnackbar.show(
        context,
        willLock
            ? 'Đã khóa tài khoản ${user.email} và ghi nhật ký quản trị.'
            : 'Đã mở khóa tài khoản ${user.email} thành công.',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Không thể cập nhật trạng thái tài khoản: ${formatAdminErrorMessage(e)}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  List<AppUser> _applyFiltersAndSort(List<AppUser> allUsers) {
    final now = DateTime.now();
    final q = _searchQuery.trim().toLowerCase();

    final filtered = allUsers.where((u) {
      if (_statusFilter == 'active' && u.isLocked) return false;
      if (_statusFilter == 'locked' && !u.isLocked) return false;

      if (_registrationRange == _UserRegistrationRange.last7Days) {
        if (now.difference(u.createdAt).inDays > 7) return false;
      } else if (_registrationRange == _UserRegistrationRange.last30Days) {
        if (now.difference(u.createdAt).inDays > 30) return false;
      }

      if (_providerFilter == _UserProviderFilter.password &&
          (u.authProvider ?? '').toLowerCase() != 'password') {
        return false;
      }
      if (_providerFilter == _UserProviderFilter.google &&
          (u.authProvider ?? '').toLowerCase() != 'google') {
        return false;
      }

      if (q.isNotEmpty) {
        final match = u.name.toLowerCase().contains(q) ||
            u.email.toLowerCase().contains(q) ||
            u.uid.toLowerCase().contains(q) ||
            (u.occupation ?? '').toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (_sortOption == _UserSortOption.lastActive) {
        final aActive = a.lastActiveAt;
        final bActive = b.lastActiveAt;
        if (aActive == null && bActive == null) {
          return b.createdAt.compareTo(a.createdAt);
        }
        if (aActive == null) return 1;
        if (bActive == null) return -1;
        final cmp = bActive.compareTo(aActive);
        if (cmp != 0) return cmp;
      }
      return b.createdAt.compareTo(a.createdAt);
    });

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppUser>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: AdminColors.blue),
          );
        }
        if (snapshot.hasError) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: AdminErrorStateCard(
              error: snapshot.error!,
              onRetry: _refreshUsers,
            ),
          );
        }

        final allUsers = snapshot.data ?? const <AppUser>[];
        final activeCount = allUsers.where((u) => !u.isLocked).length;
        final lockedCount = allUsers.where((u) => u.isLocked).length;
        final adminCount = allUsers.where((u) => u.isAdmin).length;
        final filteredUsers = _applyFiltersAndSort(allUsers);
        final hasMore = allUsers.length >= _limit;

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              sliver: SliverMainAxisGroup(
                slivers: [
                  // 1. Dải KPI tổng quan tài khoản
                  SliverToBoxAdapter(
                    child: AdminKpiStrip(
                      items: [
                        AdminMetricItem(
                          key: const ValueKey('users_kpi_total'),
                          title: 'Tổng số tài khoản',
                          value: '${allUsers.length}',
                          subtitle: hasMore
                              ? 'Đang tải theo lô $_limit hồ sơ'
                              : 'Toàn bộ danh bạ vận hành',
                          icon: Icons.groups_rounded,
                          accentColor: AdminColors.blue,
                          iconBackgroundColor: AdminColors.blueSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('users_kpi_active'),
                          title: 'Đang hoạt động',
                          value: '$activeCount',
                          subtitle: 'Quyền truy cập bình thường',
                          icon: Icons.verified_user_rounded,
                          accentColor: AdminColors.emerald,
                          iconBackgroundColor: AdminColors.emeraldSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('users_kpi_locked'),
                          title: 'Tài khoản bị khóa',
                          value: '$lockedCount',
                          subtitle: 'Đã vô hiệu hóa phiên đăng nhập',
                          icon: Icons.lock_rounded,
                          accentColor: AdminColors.crimson,
                          iconBackgroundColor: AdminColors.crimsonSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('users_kpi_admins'),
                          title: 'Quản trị viên (Admin)',
                          value: '$adminCount',
                          subtitle: 'Bảo vệ chỉ đọc tại Console',
                          icon: Icons.admin_panel_settings_rounded,
                          accentColor: AdminColors.indigo,
                          iconBackgroundColor: AdminColors.indigoSoftBg,
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // 2. Thanh công cụ lọc đa tầng & tìm kiếm
                  SliverToBoxAdapter(
                    child: _buildToolbarCard(
                      totalCount: allUsers.length,
                      activeCount: activeCount,
                      lockedCount: lockedCount,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // 3. Phần đầu danh sách + chỉ dẫn Zero-Knowledge
                  SliverToBoxAdapter(
                    child: _buildListHeaderBar(
                      filteredCount: filteredUsers.length,
                      totalCount: allUsers.length,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),

                  // 4. Danh sách người dùng (ảo hóa với SliverList.separated)
                  if (filteredUsers.isEmpty)
                    SliverToBoxAdapter(
                      child: AdminEmptyStateCard(
                        icon: Icons.person_search_rounded,
                        title: 'Không tìm thấy tài khoản người dùng phù hợp',
                        subtitle: _hasActiveFilters
                            ? 'Thử xóa bớt bộ lọc hoặc thay đổi từ khóa tìm kiếm theo tên, email hoặc UID.'
                            : 'Hệ thống hiện chưa ghi nhận tài khoản nào.',
                        action: _hasActiveFilters
                            ? OutlinedButton.icon(
                                onPressed: _resetFilters,
                                icon: const Icon(Icons.filter_alt_off_rounded,
                                    size: 16),
                                label: const Text('Đặt lại bộ lọc'),
                              )
                            : null,
                      ),
                    )
                  else
                    SliverList.separated(
                      itemCount: filteredUsers.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) =>
                          _buildUserCard(filteredUsers[index]),
                    ),

                  if (hasMore)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Center(
                          child: OutlinedButton.icon(
                            key: const ValueKey('admin_users_load_more_btn'),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AdminColors.blue,
                              side: const BorderSide(
                                color: AdminColors.cardBorder,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: _loadMoreUsers,
                            icon: const Icon(
                              Icons.expand_more_rounded,
                              size: 18,
                            ),
                            label: Text(
                              'Tải thêm người dùng',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildToolbarCard({
    required int totalCount,
    required int activeCount,
    required int lockedCount,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AdminFilterPill(
                    key: const ValueKey('admin_users_status_all'),
                    label: 'Tất cả ($totalCount)',
                    accentColor: AdminColors.blue,
                    selectedBackground: AdminColors.blueSoftBg,
                    selected: _statusFilter == 'all',
                    onTap: () => setState(() => _statusFilter = 'all'),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_users_status_active'),
                    label: 'Hoạt động ($activeCount)',
                    accentColor: AdminColors.emerald,
                    selectedBackground: AdminColors.emeraldSoftBg,
                    selected: _statusFilter == 'active',
                    onTap: () => setState(() => _statusFilter = 'active'),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_users_status_locked'),
                    label: 'Đã khóa ($lockedCount)',
                    accentColor: AdminColors.crimson,
                    selectedBackground: AdminColors.crimsonSoftBg,
                    selected: _statusFilter == 'locked',
                    onTap: () => setState(() => _statusFilter = 'locked'),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_hasActiveFilters)
                    TextButton.icon(
                      key: const ValueKey('admin_users_reset_filters_btn'),
                      onPressed: _resetFilters,
                      icon: const Icon(
                        Icons.filter_alt_off_outlined,
                        size: 16,
                        color: AdminColors.inkSecondary,
                      ),
                      label: Text(
                        'Đặt lại',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AdminColors.inkSecondary,
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('admin_users_refresh_btn'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AdminColors.inkPrimary,
                      side: const BorderSide(color: AdminColors.cardBorder),
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _refreshUsers,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      size: 16,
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
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AdminColors.subtleSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AdminColors.cardBorder),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Đăng ký:',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AdminColors.inkSecondary,
                      ),
                    ),
                    for (final range in _UserRegistrationRange.values)
                      _buildSubFilterChip(
                        key: ValueKey('admin_users_reg_${range.code}'),
                        label: range.label,
                        selected: _registrationRange == range,
                        onTap: () => setState(() => _registrationRange = range),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Sắp xếp:',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AdminColors.inkSecondary,
                      ),
                    ),
                    for (final sortOpt in _UserSortOption.values)
                      _buildSubFilterChip(
                        key: ValueKey('admin_users_sort_${sortOpt.code}'),
                        label: sortOpt.label,
                        selected: _sortOption == sortOpt,
                        onTap: () => setState(() => _sortOption = sortOpt),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Đăng nhập:',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AdminColors.inkSecondary,
                      ),
                    ),
                    for (final prov in _UserProviderFilter.values)
                      _buildSubFilterChip(
                        key: ValueKey('admin_users_provider_${prov.code}'),
                        label: prov.label,
                        selected: _providerFilter == prov,
                        onTap: () => setState(() => _providerFilter = prov),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AdminSearchField(
            fieldKey: const ValueKey('admin_user_search_input'),
            controller: _searchCtrl,
            hintText:
                'Tìm kiếm người dùng theo tên, địa chỉ email, UID hoặc nghề nghiệp...',
            query: _searchQuery,
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            onClear: () {
              _searchCtrl.clear();
              setState(() => _searchQuery = '');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSubFilterChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AdminColors.blue : AdminColors.inkSecondary,
        ),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: AdminColors.blueSoftBg,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected ? AdminColors.blue : AdminColors.cardBorder,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  Widget _buildListHeaderBar({
    required int filteredCount,
    required int totalCount,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: AdminColors.elevatedCard(radius: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 720;
          return Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AdminColors.blueSoftBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.people_alt_rounded,
                      size: 16,
                      color: AdminColors.blue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Danh bạ Tài khoản ($filteredCount / $totalCount)',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.inkPrimary,
                    ),
                  ),
                ],
              ),
              if (isWide)
                const AdminDotPill(
                  label: 'Zero-Knowledge · Chỉ siêu dữ liệu phi tài chính',
                  color: AdminColors.blue,
                  backgroundColor: AdminColors.blueSoftBg,
                  icon: Icons.shield_outlined,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildUserCard(AppUser u) {
    final isSelf = u.uid == widget.currentAdminUid;
    final isProtectedAdmin = isSelf || u.isAdmin;

    final createdStr = DateFormat('dd/MM/yyyy HH:mm').format(u.createdAt.toLocal());
    final lastActiveStr = u.lastActiveAt != null
        ? DateFormat('dd/MM/yyyy HH:mm').format(u.lastActiveAt!.toLocal())
        : 'Chưa ghi nhận';

    final avatarColor = u.isLocked
        ? AdminColors.crimson
        : (u.isAdmin ? AdminColors.indigo : AdminColors.blue);
    final avatarBg = u.isLocked
        ? AdminColors.crimsonSoftBg
        : (u.isAdmin ? AdminColors.indigoSoftBg : AdminColors.blueSoftBg);

    final infoBlock = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: avatarBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            u.isLocked
                ? Icons.lock_outline_rounded
                : (u.isAdmin
                    ? Icons.admin_panel_settings_rounded
                    : Icons.person_outline_rounded),
            color: avatarColor,
            size: 22,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    u.name.isNotEmpty ? u.name : 'Người dùng',
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.inkPrimary,
                    ),
                  ),
                  AdminDotPill(
                    label: u.isAdmin ? 'ADMIN' : 'USER',
                    color: u.isAdmin ? AdminColors.indigo : AdminColors.inkSecondary,
                    backgroundColor: u.isAdmin
                        ? AdminColors.indigoSoftBg
                        : AdminColors.controlFill,
                    showDot: false,
                  ),
                  AdminDotPill(
                    label: u.isLocked ? 'ĐÃ KHÓA' : 'HOẠT ĐỘNG',
                    color:
                        u.isLocked ? AdminColors.crimson : AdminColors.emerald,
                    backgroundColor: u.isLocked
                        ? AdminColors.crimsonSoftBg
                        : AdminColors.emeraldSoftBg,
                  ),
                  if (u.authProvider != null && u.authProvider!.isNotEmpty)
                    AdminDotPill(
                      label: u.authProviderLabelVi,
                      color: AdminColors.sky,
                      backgroundColor: AdminColors.skySoftBg,
                      showDot: false,
                      icon: u.authProvider == 'google'
                          ? Icons.g_mobiledata_rounded
                          : Icons.email_outlined,
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    u.email,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AdminColors.inkPrimary,
                    ),
                  ),
                  Text(
                    'UID: ${u.uid}',
                    style: GoogleFonts.robotoMono(
                      fontSize: 11.5,
                      color: AdminColors.inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'Đăng ký: $createdStr',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: AdminColors.inkSecondary,
                    ),
                  ),
                  Text(
                    'Hoạt động gần nhất: $lastActiveStr',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: AdminColors.inkMuted,
                    ),
                  ),
                ],
              ),
              if (u.isLocked &&
                  u.lockReason != null &&
                  u.lockReason!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AdminColors.crimsonSoftBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AdminColors.crimson.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    'Lý do khóa: ${u.lockReason!}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AdminColors.crimson,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final actionsWidgets = <Widget>[
      OutlinedButton.icon(
        key: ValueKey('view_user_${u.uid}'),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AdminColors.blue,
          side: const BorderSide(color: AdminColors.cardBorder),
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: () => _showUserDetailsDialog(u),
        icon: const Icon(Icons.visibility_outlined, size: 16),
        label: Text(
          'Chi tiết',
          style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
      if (!isProtectedAdmin)
        FilledButton.icon(
          key: ValueKey('toggle_lock_${u.uid}'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            backgroundColor:
                u.isLocked ? AdminColors.emerald : AdminColors.crimson,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _isSubmitting ? null : () => _confirmAndToggleLock(u),
          icon: Icon(
            u.isLocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
            size: 16,
          ),
          label: Text(
            u.isLocked ? 'Mở khóa' : 'Khóa',
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      if (isProtectedAdmin)
        Container(
          key: ValueKey('admin_readonly_badge_${u.uid}'),
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: AdminColors.indigoSoftBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: AdminColors.indigo.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 14,
                color: AdminColors.indigo,
              ),
              const SizedBox(width: 6),
              Text(
                isSelf ? 'Tài khoản của bạn (Admin)' : 'Admin (Chỉ đọc)',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AdminColors.indigo,
                ),
              ),
            ],
          ),
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AdminColors.elevatedCard(radius: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWideRow = constraints.maxWidth >= 780;
          if (isWideRow) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: infoBlock),
                const SizedBox(width: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: actionsWidgets,
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              infoBlock,
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: actionsWidgets,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Dialog Hồ sơ Vận hành Chi tiết 3 khối phi tài chính:
/// - Khối 1: Định danh & Truy cập (kèm nút sao chép UID/Email + thông tin khóa nếu có).
/// - Khối 2: Yêu cầu Hỗ trợ của người dùng (tối đa 10 vé gần nhất, bấm mở thẳng sang Tab Hỗ trợ).
/// - Khối 3: Lịch sử Tác động Quản trị (tối đa 10 bản ghi `admin_logs` gần nhất).
class _UserOperationalDetailDialog extends StatefulWidget {
  final AppUser user;
  final AdminWebService adminService;

  const _UserOperationalDetailDialog({
    required this.user,
    required this.adminService,
  });

  @override
  State<_UserOperationalDetailDialog> createState() =>
      _UserOperationalDetailDialogState();
}

class _UserOperationalDetailDialogState
    extends State<_UserOperationalDetailDialog> {
  late Future<List<SupportTicket>> _ticketsFuture;
  late Future<List<AdminAuditLog>> _logsFuture;

  @override
  void initState() {
    super.initState();
    _ticketsFuture =
        widget.adminService.fetchUserSupportTickets(widget.user.uid, limit: 10);
    _logsFuture =
        widget.adminService.fetchUserAdminLogs(widget.user.uid, limit: 10);
  }

  Future<void> _copyToClipboard(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    AppSnackbar.show(context, 'Đã sao chép $label.');
  }

  String _stageLabel(SupportTicketStatus status) {
    switch (status) {
      case SupportTicketStatus.newTicket:
        return 'Mới';
      case SupportTicketStatus.inProgress:
      case SupportTicketStatus.replied:
      case SupportTicketStatus.waitingForUser:
        return 'Đang xử lý';
      case SupportTicketStatus.resolved:
      case SupportTicketStatus.closed:
        return 'Đã giải quyết';
    }
  }

  ({Color color, Color bg}) _stageColors(SupportTicketStatus status) {
    switch (status) {
      case SupportTicketStatus.newTicket:
        return (color: AdminColors.sky, bg: AdminColors.skySoftBg);
      case SupportTicketStatus.inProgress:
      case SupportTicketStatus.replied:
      case SupportTicketStatus.waitingForUser:
        return (color: AdminColors.blue, bg: AdminColors.blueSoftBg);
      case SupportTicketStatus.resolved:
      case SupportTicketStatus.closed:
        return (color: AdminColors.emerald, bg: AdminColors.emeraldSoftBg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final fmt = DateFormat('dd/MM/yyyy HH:mm');

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: user.isLocked
                          ? AdminColors.crimsonSoftBg
                          : AdminColors.blueSoftBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      user.isLocked
                          ? Icons.lock_outline_rounded
                          : Icons.account_circle_outlined,
                      color:
                          user.isLocked ? AdminColors.crimson : AdminColors.blue,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hồ sơ Vận hành Tài khoản',
                          style: GoogleFonts.inter(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: AdminColors.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user.email,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: AdminColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminDotPill(
                    label: user.isLocked ? 'ĐÃ KHÓA' : 'HOẠT ĐỘNG',
                    color: user.isLocked
                        ? AdminColors.crimson
                        : AdminColors.emerald,
                    backgroundColor: user.isLocked
                        ? AdminColors.crimsonSoftBg
                        : AdminColors.emeraldSoftBg,
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AdminColors.inkSecondary,
                    ),
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AdminColors.cardBorder),

            // Body cuộn mượt 3 khối
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // KHỐI 1: Thông tin định danh & Truy cập
                    _buildSectionTitle(
                      '1. Thông tin định danh & Truy cập',
                      Icons.badge_outlined,
                    ),
                    const SizedBox(height: 10),
                    Container(
                      key: const ValueKey('user_detail_identity_block'),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AdminColors.subtleSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AdminColors.cardBorder),
                      ),
                      child: Column(
                        children: [
                          _buildCopyableRow(
                            'UID',
                            user.uid,
                            copyKey: const ValueKey('copy_user_uid_btn'),
                            onCopy: () => _copyToClipboard('UID', user.uid),
                          ),
                          _buildInfoRow(
                            'Họ và tên',
                            user.name.isNotEmpty ? user.name : 'Người dùng',
                          ),
                          _buildCopyableRow(
                            'Email',
                            user.email,
                            copyKey: const ValueKey('copy_user_email_btn'),
                            onCopy: () => _copyToClipboard('Email', user.email),
                          ),
                          _buildInfoRow(
                            'Nghề nghiệp',
                            (user.occupation != null &&
                                    user.occupation!.trim().isNotEmpty)
                                ? user.occupation!.trim()
                                : 'Chưa cập nhật',
                          ),
                          _buildInfoRow(
                            'Vai trò hệ thống',
                            user.isAdmin
                                ? 'Quản trị viên (Admin)'
                                : 'Người dùng (User)',
                          ),
                          _buildInfoRow(
                            'Trạng thái',
                            user.isLocked
                                ? 'Đã bị khóa (Locked)'
                                : 'Đang hoạt động (Active)',
                          ),
                          _buildInfoRow(
                            'Phương thức đăng nhập',
                            user.authProviderLabelVi,
                          ),
                          _buildInfoRow(
                            'Ngày đăng ký',
                            fmt.format(user.createdAt.toLocal()),
                          ),
                          _buildInfoRow(
                            'Hoạt động gần nhất',
                            user.lastActiveAt != null
                                ? fmt.format(user.lastActiveAt!.toLocal())
                                : 'Chưa ghi nhận',
                          ),
                        ],
                      ),
                    ),
                    if (user.isLocked) ...[
                      const SizedBox(height: 12),
                      Container(
                        key: const ValueKey('user_detail_lock_block'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AdminColors.crimsonSoftBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AdminColors.crimson.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.gpp_maybe_outlined,
                                  size: 16,
                                  color: AdminColors.crimson,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Thông tin khóa tài khoản hiện tại',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AdminColors.crimson,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            _buildInfoRow(
                              'Lý do khóa',
                              (user.lockReason != null &&
                                      user.lockReason!.isNotEmpty)
                                  ? user.lockReason!
                                  : 'Chưa ghi nhận lý do cụ thể',
                            ),
                            _buildInfoRow(
                              'Thời điểm khóa',
                              user.lockedAt != null
                                  ? fmt.format(user.lockedAt!.toLocal())
                                  : 'Chưa ghi nhận',
                            ),
                            _buildInfoRow(
                              'Người thực hiện',
                              (user.lockedBy != null &&
                                      user.lockedBy!.isNotEmpty)
                                  ? user.lockedBy!
                                  : 'Quản trị viên',
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    const AdminBannerStrip(
                      icon: Icons.privacy_tip_outlined,
                      text:
                          'Nguyên tắc Zero-Knowledge: Ví tiền, giao dịch, thu nhập dự kiến, ngân sách, mục tiêu tiết kiệm và lịch sử AI Chat của người dùng được tách biệt hoàn toàn khỏi cổng Quản trị.',
                    ),
                    const SizedBox(height: 20),

                    // KHỐI 2: Yêu cầu Hỗ trợ của người dùng
                    _buildSectionTitle(
                      '2. Yêu cầu Hỗ trợ của người dùng (10 vé gần nhất)',
                      Icons.support_agent_rounded,
                    ),
                    const SizedBox(height: 8),
                    FutureBuilder<List<SupportTicket>>(
                      future: _ticketsFuture,
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return _buildInlineLoading();
                        }
                        if (snap.hasError) {
                          return _buildEmptyBox(
                            'Không thể tải danh sách yêu cầu hỗ trợ.',
                          );
                        }
                        final tickets = snap.data ?? const <SupportTicket>[];
                        if (tickets.isEmpty) {
                          return _buildEmptyBox(
                            'Người dùng chưa gửi yêu cầu hỗ trợ nào.',
                          );
                        }
                        return Container(
                          key: const ValueKey('user_detail_tickets_block'),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AdminColors.cardBorder),
                          ),
                          child: Column(
                            children: [
                              for (int i = 0; i < tickets.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    color: AdminColors.cardBorder,
                                  ),
                                InkWell(
                                  key: ValueKey(
                                    'user_detail_ticket_${tickets[i].ticketId}',
                                  ),
                                  onTap: () => Navigator.of(context)
                                      .pop(tickets[i].ticketId),
                                  borderRadius: BorderRadius.vertical(
                                    top: i == 0
                                        ? const Radius.circular(12)
                                        : Radius.zero,
                                    bottom: i == tickets.length - 1
                                        ? const Radius.circular(12)
                                        : Radius.zero,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${tickets[i].ticketCode} · ${tickets[i].title}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.inter(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: AdminColors.inkPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Cập nhật: ${fmt.format(tickets[i].updatedAt.toLocal())}',
                                                style: GoogleFonts.inter(
                                                  fontSize: 11,
                                                  color: AdminColors.inkMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        AdminDotPill(
                                          label: _stageLabel(tickets[i].status),
                                          color: _stageColors(tickets[i].status)
                                              .color,
                                          backgroundColor:
                                              _stageColors(tickets[i].status)
                                                  .bg,
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(
                                          Icons.open_in_new_rounded,
                                          size: 16,
                                          color: AdminColors.blue,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 20),

                    // KHỐI 3: Lịch sử Tác động Quản trị
                    _buildSectionTitle(
                      '3. Lịch sử Tác động Quản trị (10 bản ghi gần nhất)',
                      Icons.history_edu_rounded,
                    ),
                    const SizedBox(height: 8),
                    FutureBuilder<List<AdminAuditLog>>(
                      future: _logsFuture,
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return _buildInlineLoading();
                        }
                        if (snap.hasError) {
                          return _buildEmptyBox(
                            'Không thể tải lịch sử tác động quản trị.',
                          );
                        }
                        final logs = snap.data ?? const <AdminAuditLog>[];
                        if (logs.isEmpty) {
                          return _buildEmptyBox(
                            'Chưa có tác động quản trị nào ghi nhận trên tài khoản này.',
                          );
                        }
                        return Container(
                          key: const ValueKey('user_detail_logs_block'),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AdminColors.cardBorder),
                          ),
                          child: Column(
                            children: [
                              for (int i = 0; i < logs.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    color: AdminColors.cardBorder,
                                  ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              logs[i].actionDisplayLabel,
                                              style: GoogleFonts.inter(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: logs[i].action ==
                                                        'LOCK_USER'
                                                    ? AdminColors.crimson
                                                    : AdminColors.blue,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            fmt.format(
                                              logs[i].createdAt.toLocal(),
                                            ),
                                            style: GoogleFonts.inter(
                                              fontSize: 11,
                                              color: AdminColors.inkMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (logs[i].details.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          logs[i].details,
                                          style: GoogleFonts.inter(
                                            fontSize: 12,
                                            color: AdminColors.inkSecondary,
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 3),
                                      Text(
                                        'Thực hiện bởi: ${logs[i].adminEmail.isNotEmpty ? logs[i].adminEmail : logs[i].adminId}',
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          color: AdminColors.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            const Divider(height: 1, color: AdminColors.cardBorder),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AdminColors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'Đóng',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineLoading() {
    return const Padding(
      padding: EdgeInsets.all(14),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AdminColors.blue,
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: AdminColors.blueSoftBg,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 15, color: AdminColors.blue),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AdminColors.inkPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyBox(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.subtleSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminColors.cardBorder),
      ),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 12.5,
          color: AdminColors.inkSecondary,
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 155,
            child: Text(
              '$label:',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AdminColors.inkSecondary,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AdminColors.inkPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCopyableRow(
    String label,
    String value, {
    required Key copyKey,
    required VoidCallback onCopy,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 155,
            child: Text(
              '$label:',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AdminColors.inkSecondary,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AdminColors.inkPrimary,
              ),
            ),
          ),
          IconButton(
            key: copyKey,
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            tooltip: 'Sao chép $label',
            onPressed: onCopy,
            icon: const Icon(Icons.copy_rounded, color: AdminColors.blue),
          ),
        ],
      ),
    );
  }
}

/// Hộp thoại Khóa tài khoản với 5 nhóm lý do chuẩn hóa & ô ghi chú (bắt buộc khi chọn Lý do khác).
class _LockAccountDialog extends StatefulWidget {
  final AppUser targetUser;

  const _LockAccountDialog({required this.targetUser});

  @override
  State<_LockAccountDialog> createState() => _LockAccountDialogState();
}

class _LockAccountDialogState extends State<_LockAccountDialog> {
  final _noteCtrl = TextEditingController();
  AdminLockReasonPreset _selectedPreset = AdminLockReasonPreset.termsViolation;
  String? _validationError;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final detail = _noteCtrl.text.trim();
    if (_selectedPreset == AdminLockReasonPreset.other && detail.isEmpty) {
      setState(() {
        _validationError =
            'Vui lòng nhập ghi chú chi tiết khi chọn "Lý do khác".';
      });
      return;
    }

    final combinedReason = _selectedPreset == AdminLockReasonPreset.other
        ? detail
        : (detail.isEmpty
            ? _selectedPreset.label
            : '${_selectedPreset.label} — $detail');

    Navigator.of(context).pop(combinedReason);
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.targetUser;
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AdminColors.crimsonSoftBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.lock_outline_rounded,
              color: AdminColors.crimson,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Xác nhận Khóa tài khoản',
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
        constraints: const BoxConstraints(maxWidth: 490),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AdminColors.subtleSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AdminColors.cardBorder),
                ),
                child: Text(
                  'Tài khoản "${user.email}" (UID: ${user.uid}) sẽ bị chặn truy cập realtime trên Mobile ngay sau khi xác nhận.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AdminColors.inkSecondary,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Chọn nhóm lý do khóa:',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AdminColors.inkPrimary,
                ),
              ),
              const SizedBox(height: 8),
              for (final preset in AdminLockReasonPreset.values) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    key: ValueKey('lock_reason_preset_${preset.code}'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() {
                      _selectedPreset = preset;
                      _validationError = null;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: _selectedPreset == preset
                            ? AdminColors.crimsonSoftBg
                            : AdminColors.subtleSurface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _selectedPreset == preset
                              ? AdminColors.crimson
                              : AdminColors.cardBorder,
                          width: _selectedPreset == preset ? 1.3 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _selectedPreset == preset
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            size: 18,
                            color: _selectedPreset == preset
                                ? AdminColors.crimson
                                : AdminColors.inkMuted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              preset.label,
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: _selectedPreset == preset
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: AdminColors.inkPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('admin_lock_reason_input'),
                controller: _noteCtrl,
                maxLines: 3,
                maxLength: 300,
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
                decoration: AdminColors.formInputDecoration(
                  labelText: _selectedPreset == AdminLockReasonPreset.other
                      ? 'Ghi chú chi tiết (bắt buộc)'
                      : 'Ghi chú bổ sung (tùy chọn)',
                  hintText:
                      'Nhập thông tin cụ thể hiển thị cho người dùng và lưu vào Nhật ký quản trị...',
                  errorText: _validationError,
                ),
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Hủy',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w600,
              color: AdminColors.inkSecondary,
            ),
          ),
        ),
        FilledButton(
          key: const ValueKey('admin_confirm_lock_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: AdminColors.crimson,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _submit,
          child: Text(
            'Xác nhận Khóa',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// Hộp thoại Mở khóa tài khoản (có ghi chú tùy chọn, hiển thị lý do khóa trước đó).
class _UnlockAccountDialog extends StatefulWidget {
  final AppUser targetUser;

  const _UnlockAccountDialog({required this.targetUser});

  @override
  State<_UnlockAccountDialog> createState() => _UnlockAccountDialogState();
}

class _UnlockAccountDialogState extends State<_UnlockAccountDialog> {
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.targetUser;
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AdminColors.emeraldSoftBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.lock_open_rounded,
              color: AdminColors.emerald,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Xác nhận Mở khóa tài khoản',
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
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Khôi phục quyền truy cập cho tài khoản "${user.email}".',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AdminColors.inkPrimary,
                height: 1.4,
              ),
            ),
            if (user.lockReason != null && user.lockReason!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AdminColors.subtleSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AdminColors.cardBorder),
                ),
                child: Text(
                  'Lý do khóa trước đó: ${user.lockReason!}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AdminColors.inkSecondary,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('admin_unlock_note_input'),
              controller: _noteCtrl,
              maxLines: 2,
              maxLength: 300,
              decoration: AdminColors.formInputDecoration(
                labelText: 'Ghi chú mở khóa (tùy chọn)',
                hintText: 'VD: Đã xác minh thông tin chủ tài khoản',
              ),
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Hủy',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w600,
              color: AdminColors.inkSecondary,
            ),
          ),
        ),
        FilledButton(
          key: const ValueKey('admin_confirm_lock_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: AdminColors.emerald,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () => Navigator.of(context).pop(_noteCtrl.text.trim()),
          child: Text(
            'Xác nhận Mở khóa',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
