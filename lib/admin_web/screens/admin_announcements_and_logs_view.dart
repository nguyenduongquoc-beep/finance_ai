import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../models/admin_audit_log_model.dart';
import '../../models/monthly_financial_plan.dart';
import '../../widgets/app_snackbar.dart';
import '../services/admin_web_service.dart';
import '../widgets/admin_governance_widgets.dart';

enum _AnnouncementStatusFilter {
  all('all', 'Tất cả'),
  active('active', 'Đang hiển thị'),
  paused('paused', 'Đã tạm ẩn');

  final String code;
  final String label;
  const _AnnouncementStatusFilter(this.code, this.label);
}

enum _AuditResultFilter {
  all('all', 'Mọi kết quả'),
  success('success', 'Thành công'),
  failed('failed', 'Thất bại');

  final String code;
  final String label;
  const _AuditResultFilter(this.code, this.label);
}

/// Màn hình Quản lý Thông báo Hệ thống (`system_announcements`) trên Admin Web Portal (Mục 3.4).
/// Chức năng:
/// - Tìm kiếm & lọc theo trạng thái hiển thị (Tất cả / Đang hiển thị / Đã tạm ẩn).
/// - Tạo mới, chỉnh sửa tiêu đề & nội dung thông báo (khớp giới hạn backend 150/1000 ký tự).
/// - Kích hoạt hoặc ngừng hiển thị (`isActive`) thông báo.
/// - Xóa thông báo có hộp thoại xác nhận, chống bấm đúp và xử lý lỗi an toàn.
/// - Đồng bộ realtime sang ứng dụng User (`NotificationScreen`).
class AdminAnnouncementsView extends StatefulWidget {
  final AdminWebService adminService;
  final String currentAdminUid;
  final String currentAdminEmail;
  final Map<String, dynamic>? tokenClaimsOverride;

  const AdminAnnouncementsView({
    super.key,
    required this.adminService,
    required this.currentAdminUid,
    required this.currentAdminEmail,
    this.tokenClaimsOverride,
  });

  @override
  State<AdminAnnouncementsView> createState() => _AdminAnnouncementsViewState();
}

class _AdminAnnouncementsViewState extends State<AdminAnnouncementsView> {
  static const int _kMaxTitleLength = 150;
  static const int _kMaxContentLength = 1000;

  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _AnnouncementStatusFilter _statusFilter = _AnnouncementStatusFilter.all;

  late Stream<List<SystemAnnouncement>> _announcementsStream;
  final Set<String> _busyAnnouncementIds = <String>{};

  @override
  void initState() {
    super.initState();
    _announcementsStream = widget.adminService.firestoreService
        .streamSystemAnnouncements(activeOnly: false);
  }

  @override
  void didUpdateWidget(covariant AdminAnnouncementsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.adminService != widget.adminService) {
      _announcementsStream = widget.adminService.firestoreService
          .streamSystemAnnouncements(activeOnly: false);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _retryStream() {
    setState(() {
      _announcementsStream = widget.adminService.firestoreService
          .streamSystemAnnouncements(activeOnly: false);
    });
  }

  bool get _hasActiveFilters =>
      _statusFilter != _AnnouncementStatusFilter.all || _searchQuery.isNotEmpty;

  void _resetFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = _AnnouncementStatusFilter.all;
    });
  }

  Future<void> _openAnnouncementDialog({SystemAnnouncement? existing}) async {
    final savedTitle = await showDialog<String>(
      context: context,
      builder: (ctx) => _AnnouncementFormDialog(
        existing: existing,
        maxTitleLength: _kMaxTitleLength,
        maxContentLength: _kMaxContentLength,
        onSave: (announcement, isNew) => widget.adminService.saveAnnouncement(
          adminUid: widget.currentAdminUid,
          adminEmail: widget.currentAdminEmail,
          announcement: announcement,
          isNew: isNew,
          tokenClaimsOverride: widget.tokenClaimsOverride,
        ),
      ),
    );

    if (savedTitle == null || !mounted) return;
    AppSnackbar.show(
      context,
      existing == null
          ? 'Đã đăng thông báo hệ thống "$savedTitle".'
          : 'Đã cập nhật thông báo "$savedTitle".',
    );
  }

  Future<void> _handleToggleActive(
    SystemAnnouncement announcement,
    bool nextActive,
  ) async {
    if (_busyAnnouncementIds.contains(announcement.id)) return;
    setState(() => _busyAnnouncementIds.add(announcement.id));
    try {
      await widget.adminService.toggleAnnouncementActive(
        adminUid: widget.currentAdminUid,
        adminEmail: widget.currentAdminEmail,
        announcement: announcement,
        isActive: nextActive,
        tokenClaimsOverride: widget.tokenClaimsOverride,
      );
      if (!mounted) return;
      AppSnackbar.show(
        context,
        nextActive
            ? 'Đã kích hoạt hiển thị thông báo "${announcement.title}".'
            : 'Đã tạm ẩn thông báo "${announcement.title}".',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Không thể cập nhật trạng thái thông báo: ${formatAdminErrorMessage(e)}',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _busyAnnouncementIds.remove(announcement.id));
      }
    }
  }

  Future<void> _confirmAndDeleteAnnouncement(
    SystemAnnouncement announcement,
  ) async {
    if (_busyAnnouncementIds.contains(announcement.id)) return;

    final confirm = await showAdminConfirmDialog(
      context: context,
      title: 'Xác nhận xóa thông báo hệ thống',
      message:
          'Bạn có chắc chắn muốn xóa vĩnh viễn thông báo "${announcement.title}"?\n\n'
          '• Thông báo sẽ biến mất ngay lập tức khỏi ứng dụng người dùng và không thể khôi phục.',
      confirmLabel: 'Xóa thông báo',
      confirmColor: AdminColors.crimson,
      confirmButtonKey: ValueKey('confirm_delete_ann_${announcement.id}'),
    );
    if (confirm == null || !confirm.confirmed || !mounted) return;

    setState(() => _busyAnnouncementIds.add(announcement.id));
    try {
      await widget.adminService.deleteAnnouncement(
        adminUid: widget.currentAdminUid,
        adminEmail: widget.currentAdminEmail,
        announcement: announcement,
        tokenClaimsOverride: widget.tokenClaimsOverride,
      );
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Đã xóa thông báo "${announcement.title}".',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Không thể xóa thông báo: ${formatAdminErrorMessage(e)}',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _busyAnnouncementIds.remove(announcement.id));
      }
    }
  }

  List<SystemAnnouncement> _filterItems(List<SystemAnnouncement> items) {
    final q = _searchQuery.trim().toLowerCase();
    return items.where((a) {
      if (_statusFilter == _AnnouncementStatusFilter.active && !a.isActive) {
        return false;
      }
      if (_statusFilter == _AnnouncementStatusFilter.paused && a.isActive) {
        return false;
      }
      if (q.isNotEmpty) {
        final match = a.title.toLowerCase().contains(q) ||
            a.content.toLowerCase().contains(q) ||
            a.id.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SystemAnnouncement>>(
      stream: _announcementsStream,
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
              onRetry: _retryStream,
            ),
          );
        }

        final items = snapshot.data ?? const <SystemAnnouncement>[];
        final activeCount = items.where((a) => a.isActive).length;
        final pausedCount = items.length - activeCount;
        final filtered = _filterItems(items);

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              sliver: SliverMainAxisGroup(
                slivers: [
                  // 1. Dải KPI Thông báo
                  SliverToBoxAdapter(
                    child: AdminKpiStrip(
                      items: [
                        AdminMetricItem(
                          key: const ValueKey('ann_kpi_total'),
                          title: 'Tổng thông báo hệ thống',
                          value: '${items.length}',
                          subtitle: 'Bản tin phát hành trên User App',
                          icon: Icons.campaign_rounded,
                          accentColor: AdminColors.blue,
                          iconBackgroundColor: AdminColors.blueSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('ann_kpi_active'),
                          title: 'Đang hiển thị realtime',
                          value: '$activeCount',
                          subtitle: 'Đồng bộ tức thời tới người dùng',
                          icon: Icons.notifications_active_rounded,
                          accentColor: AdminColors.emerald,
                          iconBackgroundColor: AdminColors.emeraldSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('ann_kpi_paused'),
                          title: 'Đã tạm ẩn',
                          value: '$pausedCount',
                          subtitle: 'Bản nháp hoặc đã ngừng phát hành',
                          icon: Icons.visibility_off_rounded,
                          accentColor: AdminColors.amber,
                          iconBackgroundColor: AdminColors.amberSoftBg,
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // 2. Thanh công cụ lọc, tìm kiếm & nút Tạo mới
                  SliverToBoxAdapter(
                    child: _buildToolbarCard(
                      totalCount: items.length,
                      activeCount: activeCount,
                      pausedCount: pausedCount,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // 3. Header danh sách + chỉ báo realtime
                  SliverToBoxAdapter(
                    child: _buildListHeaderCard(
                      filteredCount: filtered.length,
                      totalCount: items.length,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),

                  // 4. Danh sách thông báo
                  if (filtered.isEmpty)
                    SliverToBoxAdapter(
                      child: AdminEmptyStateCard(
                        icon: Icons.campaign_outlined,
                        title: items.isEmpty
                            ? 'Chưa có thông báo hệ thống nào.'
                            : 'Không có thông báo khớp với bộ lọc.',
                        subtitle: items.isEmpty
                            ? 'Tạo thông báo mới để gửi bản tin bảo trì, cập nhật tính năng hoặc lưu ý quan trọng tới toàn bộ người dùng.'
                            : 'Thử xóa từ khóa tìm kiếm hoặc chọn trạng thái Tất cả.',
                        action: _hasActiveFilters
                            ? OutlinedButton.icon(
                                onPressed: _resetFilters,
                                icon: const Icon(
                                  Icons.filter_alt_off_rounded,
                                  size: 16,
                                ),
                                label: const Text('Đặt lại bộ lọc'),
                              )
                            : null,
                      ),
                    )
                  else
                    SliverList.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) =>
                          _buildAnnouncementCard(filtered[index]),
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
    required int pausedCount,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AdminFilterPill(
                    key: const ValueKey('admin_ann_status_all'),
                    label: 'Tất cả ($totalCount)',
                    accentColor: AdminColors.blue,
                    selectedBackground: AdminColors.blueSoftBg,
                    selected: _statusFilter == _AnnouncementStatusFilter.all,
                    onTap: () => setState(
                      () => _statusFilter = _AnnouncementStatusFilter.all,
                    ),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_ann_status_active'),
                    label: 'Đang hiển thị ($activeCount)',
                    accentColor: AdminColors.emerald,
                    selectedBackground: AdminColors.emeraldSoftBg,
                    selected: _statusFilter == _AnnouncementStatusFilter.active,
                    onTap: () => setState(
                      () => _statusFilter = _AnnouncementStatusFilter.active,
                    ),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_ann_status_paused'),
                    label: 'Đã tạm ẩn ($pausedCount)',
                    accentColor: AdminColors.amber,
                    selectedBackground: AdminColors.amberSoftBg,
                    selected: _statusFilter == _AnnouncementStatusFilter.paused,
                    onTap: () => setState(
                      () => _statusFilter = _AnnouncementStatusFilter.paused,
                    ),
                  ),
                  if (_hasActiveFilters)
                    TextButton.icon(
                      key: const ValueKey('admin_ann_reset_filters_btn'),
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
                ],
              ),
              FilledButton.icon(
                key: const ValueKey('admin_create_announcement_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AdminColors.blue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                onPressed: () => _openAnnouncementDialog(),
                icon: const Icon(Icons.add_alert_rounded, size: 18),
                label: Text(
                  'Tạo Thông báo Mới',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AdminSearchField(
            fieldKey: const ValueKey('admin_ann_search_input'),
            controller: _searchCtrl,
            hintText: 'Tìm kiếm thông báo theo tiêu đề hoặc nội dung...',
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

  Widget _buildListHeaderCard({
    required int filteredCount,
    required int totalCount,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: AdminColors.elevatedCard(radius: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 680;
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
                      Icons.campaign_rounded,
                      size: 16,
                      color: AdminColors.blue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Thông báo Hệ thống ($totalCount)',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.inkPrimary,
                    ),
                  ),
                  if (filteredCount != totalCount) ...[
                    const SizedBox(width: 8),
                    AdminDotPill(
                      label: 'Hiển thị $filteredCount',
                      color: AdminColors.indigo,
                      backgroundColor: AdminColors.indigoSoftBg,
                      showDot: false,
                    ),
                  ],
                ],
              ),
              if (isWide)
                const AdminDotPill(
                  label: 'Đồng bộ realtime tới NotificationScreen trên User App',
                  color: AdminColors.emerald,
                  backgroundColor: AdminColors.emeraldSoftBg,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAnnouncementCard(SystemAnnouncement a) {
    final isBusy = _busyAnnouncementIds.contains(a.id);
    final createdStr = DateFormat('dd/MM/yyyy HH:mm').format(a.createdAt.toLocal());
    final updatedStr = a.updatedAt != null
        ? DateFormat('dd/MM/yyyy HH:mm').format(a.updatedAt!.toLocal())
        : null;

    final mainContent = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color:
                a.isActive ? AdminColors.blueSoftBg : AdminColors.controlFill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.campaign_rounded,
            size: 22,
            color: a.isActive ? AdminColors.blue : AdminColors.inkMuted,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    a.title,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: a.isActive
                          ? AdminColors.inkPrimary
                          : AdminColors.inkSecondary,
                    ),
                  ),
                  AdminDotPill(
                    label: a.isActive ? 'ĐANG HIỂN THỊ' : 'ĐÃ TẠM ẨN',
                    color: a.isActive
                        ? AdminColors.emerald
                        : AdminColors.inkSecondary,
                    backgroundColor: a.isActive
                        ? AdminColors.emeraldSoftBg
                        : AdminColors.controlFill,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Text(
                  a.content,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    color: a.isActive
                        ? AdminColors.inkSecondary
                        : AdminColors.inkMuted,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: AdminColors.inkMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Đăng lúc: $createdStr',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: AdminColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  if (updatedStr != null && updatedStr != createdStr)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.update_rounded,
                          size: 13,
                          color: AdminColors.inkMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Cập nhật: $updatedStr',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            color: AdminColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final actionBar = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton(
          key: ValueKey('edit_ann_${a.id}'),
          tooltip: 'Chỉnh sửa thông báo',
          style: IconButton.styleFrom(
            backgroundColor: AdminColors.subtleSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AdminColors.cardBorder),
            ),
          ),
          icon: const Icon(
            Icons.edit_outlined,
            size: 19,
            color: AdminColors.blue,
          ),
          onPressed:
              isBusy ? null : () => _openAnnouncementDialog(existing: a),
        ),
        Tooltip(
          message: a.isActive
              ? 'Tạm ẩn thông báo khỏi User App'
              : 'Kích hoạt hiển thị trên User App',
          child: Switch(
            key: ValueKey('toggle_ann_${a.id}'),
            value: a.isActive,
            activeThumbColor: Colors.white,
            activeTrackColor: AdminColors.blue,
            onChanged: isBusy ? null : (val) => _handleToggleActive(a, val),
          ),
        ),
        IconButton(
          key: ValueKey('delete_ann_${a.id}'),
          tooltip: 'Xóa thông báo',
          style: IconButton.styleFrom(
            backgroundColor: AdminColors.crimsonSoftBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: AdminColors.crimson.withValues(alpha: 0.22),
              ),
            ),
          ),
          icon: const Icon(
            Icons.delete_outline_rounded,
            color: AdminColors.crimson,
            size: 19,
          ),
          onPressed:
              isBusy ? null : () => _confirmAndDeleteAnnouncement(a),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: a.isActive ? Colors.white : AdminColors.subtleSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: a.isActive
              ? AdminColors.cardBorder
              : AdminColors.cardBorder.withValues(alpha: 0.9),
        ),
        boxShadow: a.isActive
            ? [
                BoxShadow(
                  color: AdminColors.cardShadow.withValues(alpha: 0.045),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 740;
          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: mainContent),
                const SizedBox(width: 14),
                actionBar,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mainContent,
              const SizedBox(height: 12),
              actionBar,
            ],
          );
        },
      ),
    );
  }
}

/// Dialog tạo / chỉnh sửa Thông báo Hệ thống: tự quản lý và giải phóng `TextEditingController`,
/// giới hạn độ dài khớp Backend (150/1000 ký tự), chống bấm đúp và bắt lỗi an toàn.
class _AnnouncementFormDialog extends StatefulWidget {
  final SystemAnnouncement? existing;
  final int maxTitleLength;
  final int maxContentLength;
  final Future<String> Function(SystemAnnouncement announcement, bool isNew)
      onSave;

  const _AnnouncementFormDialog({
    required this.existing,
    required this.maxTitleLength,
    required this.maxContentLength,
    required this.onSave,
  });

  @override
  State<_AnnouncementFormDialog> createState() =>
      _AnnouncementFormDialogState();
}

class _AnnouncementFormDialogState extends State<_AnnouncementFormDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _contentCtrl;
  late bool _isActive;
  bool _isSaving = false;
  String? _validationError;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    _contentCtrl = TextEditingController(text: widget.existing?.content ?? '');
    _isActive = widget.existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (title.isEmpty || content.isEmpty) {
      setState(() {
        _validationError = 'Vui lòng nhập đầy đủ tiêu đề và nội dung thông báo.';
      });
      return;
    }
    if (title.length > widget.maxTitleLength) {
      setState(() {
        _validationError =
            'Tiêu đề không được vượt quá ${widget.maxTitleLength} ký tự.';
      });
      return;
    }
    if (content.length > widget.maxContentLength) {
      setState(() {
        _validationError =
            'Nội dung không được vượt quá ${widget.maxContentLength} ký tự.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _validationError = null;
    });

    final ann = SystemAnnouncement(
      id: widget.existing?.id ?? '',
      title: title,
      content: content,
      isActive: _isActive,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );

    try {
      await widget.onSave(ann, _isNew);
      if (mounted) {
        Navigator.of(context).pop(title);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = formatAdminErrorMessage(e);
      setState(() {
        _isSaving = false;
        _validationError = msg;
      });
      AppSnackbar.show(context, msg, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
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
              color: AdminColors.blueSoftBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.campaign_rounded,
              color: AdminColors.blue,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _isNew
                  ? 'Tạo Thông báo Hệ thống'
                  : 'Chỉnh sửa Thông báo Hệ thống',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AdminColors.inkPrimary,
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('admin_ann_title_input'),
                controller: _titleCtrl,
                enabled: !_isSaving,
                maxLength: widget.maxTitleLength,
                decoration: AdminColors.formInputDecoration(
                  labelText: 'Tiêu đề thông báo',
                  hintText: 'VD: Bảo trì nâng cấp dịch vụ AI định kỳ',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('admin_ann_content_input'),
                controller: _contentCtrl,
                enabled: !_isSaving,
                maxLines: 4,
                maxLength: widget.maxContentLength,
                decoration: AdminColors.formInputDecoration(
                  labelText: 'Nội dung chi tiết',
                  hintText: 'Nhập nội dung gửi tới toàn bộ người dùng...',
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AdminColors.subtleSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AdminColors.cardBorder),
                ),
                child: SwitchListTile(
                  key: const ValueKey('admin_ann_active_switch'),
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: Colors.white,
                  activeTrackColor: AdminColors.blue,
                  title: Text(
                    'Kích hoạt hiển thị ngay trên User App',
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AdminColors.inkPrimary,
                    ),
                  ),
                  value: _isActive,
                  onChanged:
                      _isSaving ? null : (v) => setState(() => _isActive = v),
                ),
              ),
              if (_validationError != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AdminColors.crimsonSoftBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AdminColors.crimson.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _validationError!,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AdminColors.crimson,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: Text(
            'Hủy',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w600,
              color: AdminColors.inkSecondary,
            ),
          ),
        ),
        FilledButton(
          key: const ValueKey('admin_ann_save_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: AdminColors.blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  _isNew ? 'Đăng thông báo' : 'Lưu thay đổi',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                ),
        ),
      ],
    );
  }
}

/// Màn hình Nhật ký Quản trị (`admin_logs`) trên Admin Web Portal (Mục 3.5).
/// Nguyên tắc bảo mật:
/// - Chỉ hiển thị các thao tác quản trị (lọc theo đối tượng tác động, kết quả, từ khóa tìm kiếm).
/// - Admin chỉ có quyền ĐỌC (Read-Only), tuyệt đối không có chức năng sửa hoặc xóa log.
/// - Hiển thị an toàn mọi bản ghi cũ trong cơ sở dữ liệu (kể cả legacy config/AI logs).
class AdminAuditLogsView extends StatefulWidget {
  final AdminWebService adminService;

  const AdminAuditLogsView({
    super.key,
    required this.adminService,
  });

  @override
  State<AdminAuditLogsView> createState() => _AdminAuditLogsViewState();
}

class _AdminAuditLogsViewState extends State<AdminAuditLogsView> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _targetTypeFilter =
      'all'; // 'all' | 'user' | 'system_category' | 'system_announcement'
  _AuditResultFilter _resultFilter = _AuditResultFilter.all;
  late Stream<List<AdminAuditLog>> _auditLogsStream;

  @override
  void initState() {
    super.initState();
    _auditLogsStream =
        widget.adminService.firestoreService.streamAdminAuditLogs(limit: 100);
  }

  @override
  void didUpdateWidget(covariant AdminAuditLogsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.adminService != widget.adminService) {
      _auditLogsStream = widget.adminService.firestoreService
          .streamAdminAuditLogs(limit: 100);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _retryStream() {
    setState(() {
      _auditLogsStream =
          widget.adminService.firestoreService.streamAdminAuditLogs(limit: 100);
    });
  }

  bool get _hasActiveFilters =>
      _targetTypeFilter != 'all' ||
      _resultFilter != _AuditResultFilter.all ||
      _searchQuery.isNotEmpty;

  void _resetFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _targetTypeFilter = 'all';
      _resultFilter = _AuditResultFilter.all;
    });
  }

  ({IconData icon, Color color, Color background}) _auditLogVisual(
    AdminAuditLog log,
  ) {
    if (!log.isSuccess) {
      return (
        icon: Icons.error_outline_rounded,
        color: AdminColors.crimson,
        background: AdminColors.crimsonSoftBg,
      );
    }
    final upper = log.action.toUpperCase();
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
    if (upper.startsWith('PUBLISH') || upper.startsWith('VERIFY')) {
      return (
        icon: Icons.history_toggle_off_rounded,
        color: AdminColors.sky,
        background: AdminColors.skySoftBg,
      );
    }
    return (
      icon: Icons.edit_note_rounded,
      color: AdminColors.indigo,
      background: AdminColors.indigoSoftBg,
    );
  }

  ({String label, Color color, Color bg}) _targetTypeBadge(String targetType) {
    switch (targetType) {
      case 'user':
        return (
          label: 'Người dùng',
          color: AdminColors.blue,
          bg: AdminColors.blueSoftBg,
        );
      case 'system_category':
        return (
          label: 'Danh mục',
          color: AdminColors.indigo,
          bg: AdminColors.indigoSoftBg,
        );
      case 'system_announcement':
        return (
          label: 'Thông báo',
          color: AdminColors.sky,
          bg: AdminColors.skySoftBg,
        );
      default:
        return (
          label: 'Lịch sử hệ thống',
          color: AdminColors.inkSecondary,
          bg: AdminColors.controlFill,
        );
    }
  }

  List<AdminAuditLog> _filterLogs(List<AdminAuditLog> allLogs) {
    final q = _searchQuery.trim().toLowerCase();
    return allLogs.where((log) {
      if (_targetTypeFilter != 'all' && log.targetType != _targetTypeFilter) {
        return false;
      }
      if (_resultFilter == _AuditResultFilter.success && !log.isSuccess) {
        return false;
      }
      if (_resultFilter == _AuditResultFilter.failed && log.isSuccess) {
        return false;
      }
      if (q.isNotEmpty) {
        final match = log.actionDisplayLabel.toLowerCase().contains(q) ||
            log.action.toLowerCase().contains(q) ||
            log.adminEmail.toLowerCase().contains(q) ||
            log.adminId.toLowerCase().contains(q) ||
            log.targetLabel.toLowerCase().contains(q) ||
            log.targetId.toLowerCase().contains(q) ||
            log.details.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  void _openLogDetailDialog(AdminAuditLog log) {
    showDialog<void>(
      context: context,
      builder: (_) => _AuditLogDetailDialog(
        log: log,
        targetBadge: _targetTypeBadge(log.targetType),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AdminAuditLog>>(
      stream: _auditLogsStream,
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
              onRetry: _retryStream,
            ),
          );
        }

        final allLogs = snapshot.data ?? const <AdminAuditLog>[];
        final successCount = allLogs.where((l) => l.isSuccess).length;
        final failedCount = allLogs.length - successCount;
        final now = DateTime.now();
        final todayCount = allLogs.where((l) {
          final d = l.createdAt.toLocal();
          return d.year == now.year && d.month == now.month && d.day == now.day;
        }).length;

        final filtered = _filterLogs(allLogs);

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              sliver: SliverMainAxisGroup(
                slivers: [
                  // 1. Dải KPI Nhật ký Quản trị
                  SliverToBoxAdapter(
                    child: AdminKpiStrip(
                      items: [
                        AdminMetricItem(
                          key: const ValueKey('audit_kpi_total'),
                          title: 'Tổng bản ghi gần đây',
                          value: '${allLogs.length}',
                          subtitle: 'Tối đa 100 nhật ký mới nhất',
                          icon: Icons.history_edu_rounded,
                          accentColor: AdminColors.blue,
                          iconBackgroundColor: AdminColors.blueSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('audit_kpi_success'),
                          title: 'Thao tác thành công',
                          value: '$successCount',
                          subtitle: 'Ghi nhận hoàn tất trên Firestore',
                          icon: Icons.verified_rounded,
                          accentColor: AdminColors.emerald,
                          iconBackgroundColor: AdminColors.emeraldSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('audit_kpi_failed'),
                          title: 'Thất bại / Cảnh báo',
                          value: '$failedCount',
                          subtitle: 'Yêu cầu cần kiểm tra lại',
                          icon: Icons.error_outline_rounded,
                          accentColor: AdminColors.crimson,
                          iconBackgroundColor: AdminColors.crimsonSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('audit_kpi_today'),
                          title: 'Ghi nhận hôm nay',
                          value: '$todayCount',
                          subtitle: 'Hoạt động trong ngày hiện tại',
                          icon: Icons.today_rounded,
                          accentColor: AdminColors.indigo,
                          iconBackgroundColor: AdminColors.indigoSoftBg,
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 14)),

                  // 2. Banner Bất biến (Read-only / Append-Only)
                  const SliverToBoxAdapter(
                    child: AdminBannerStrip(
                      icon: Icons.shield_outlined,
                      text:
                          'Nhật ký Quản trị Bất biến (Immutable Audit Logs) — Chỉ đọc, không cho phép chỉnh sửa hoặc xóa bản ghi.',
                      trailing: AdminDotPill(
                        label: 'Read-Only',
                        color: AdminColors.blue,
                        backgroundColor: Colors.white,
                        icon: Icons.lock_outline_rounded,
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // 3. Thanh lọc đa điều kiện & tìm kiếm
                  SliverToBoxAdapter(
                    child: _buildFilterCard(
                      totalCount: allLogs.length,
                      successCount: successCount,
                      failedCount: failedCount,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // 4. Header danh sách đối soát
                  SliverToBoxAdapter(
                    child: _buildLedgerHeaderCard(
                      filteredCount: filtered.length,
                      totalCount: allLogs.length,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),

                  // 5. Dòng thời gian Nhật ký
                  if (filtered.isEmpty)
                    SliverToBoxAdapter(
                      child: AdminEmptyStateCard(
                        icon: Icons.manage_search_rounded,
                        title: 'Không có bản ghi nhật ký quản trị nào phù hợp.',
                        subtitle: _hasActiveFilters
                            ? 'Thử xóa bớt bộ lọc đối tượng, kết quả hoặc từ khóa tìm kiếm.'
                            : 'Chưa có thao tác quản trị nào được ghi nhận trên hệ thống.',
                        action: _hasActiveFilters
                            ? OutlinedButton.icon(
                                onPressed: _resetFilters,
                                icon: const Icon(
                                  Icons.filter_alt_off_rounded,
                                  size: 16,
                                ),
                                label: const Text('Đặt lại bộ lọc'),
                              )
                            : null,
                      ),
                    )
                  else
                    SliverList.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) =>
                          _buildAuditLogCard(filtered[index]),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterCard({
    required int totalCount,
    required int successCount,
    required int failedCount,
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
                    key: const ValueKey('admin_audit_target_all'),
                    label: 'Tất cả ($totalCount)',
                    accentColor: AdminColors.blue,
                    selectedBackground: AdminColors.blueSoftBg,
                    selected: _targetTypeFilter == 'all',
                    onTap: () => setState(() => _targetTypeFilter = 'all'),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_audit_target_user'),
                    label: 'Tài khoản User',
                    accentColor: AdminColors.blue,
                    selectedBackground: AdminColors.blueSoftBg,
                    selected: _targetTypeFilter == 'user',
                    onTap: () => setState(() => _targetTypeFilter = 'user'),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_audit_target_category'),
                    label: 'Danh mục hệ thống',
                    accentColor: AdminColors.indigo,
                    selectedBackground: AdminColors.indigoSoftBg,
                    selected: _targetTypeFilter == 'system_category',
                    onTap: () =>
                        setState(() => _targetTypeFilter = 'system_category'),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_audit_target_announcement'),
                    label: 'Thông báo hệ thống',
                    accentColor: AdminColors.sky,
                    selectedBackground: AdminColors.skySoftBg,
                    selected: _targetTypeFilter == 'system_announcement',
                    onTap: () => setState(
                      () => _targetTypeFilter = 'system_announcement',
                    ),
                  ),
                ],
              ),
              if (_hasActiveFilters)
                TextButton.icon(
                  key: const ValueKey('admin_audit_reset_filters_btn'),
                  onPressed: _resetFilters,
                  icon: const Icon(
                    Icons.filter_alt_off_outlined,
                    size: 16,
                    color: AdminColors.inkSecondary,
                  ),
                  label: Text(
                    'Đặt lại bộ lọc',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AdminColors.inkSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AdminColors.subtleSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AdminColors.cardBorder),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Kết quả:',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AdminColors.inkSecondary,
                  ),
                ),
                for (final r in _AuditResultFilter.values)
                  ChoiceChip(
                    key: ValueKey('admin_audit_result_${r.code}'),
                    label: Text(
                      r == _AuditResultFilter.success
                          ? '${r.label} ($successCount)'
                          : (r == _AuditResultFilter.failed
                              ? '${r.label} ($failedCount)'
                              : r.label),
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: _resultFilter == r
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _resultFilter == r
                            ? AdminColors.blue
                            : AdminColors.inkSecondary,
                      ),
                    ),
                    selected: _resultFilter == r,
                    onSelected: (_) => setState(() => _resultFilter = r),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    selectedColor: AdminColors.blueSoftBg,
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: _resultFilter == r
                          ? AdminColors.blue
                          : AdminColors.cardBorder,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AdminSearchField(
            fieldKey: const ValueKey('admin_audit_search_input'),
            controller: _searchCtrl,
            hintText:
                'Tìm theo hành động, email Admin, mã đối tượng hoặc chi tiết thao tác...',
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

  Widget _buildLedgerHeaderCard({
    required int filteredCount,
    required int totalCount,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: AdminColors.elevatedCard(radius: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 660;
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
                      Icons.fact_check_outlined,
                      size: 16,
                      color: AdminColors.blue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Bản ghi đối soát ($filteredCount / $totalCount)',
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
                  label: 'Bấm vào bản ghi để xem & sao chép mã đối soát',
                  color: AdminColors.inkSecondary,
                  backgroundColor: AdminColors.subtleSurface,
                  showDot: false,
                  icon: Icons.info_outline_rounded,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAuditLogCard(AdminAuditLog log) {
    final visual = _auditLogVisual(log);
    final targetBadge = _targetTypeBadge(log.targetType);
    final localCreated = log.createdAt.toLocal();
    final dateStr = DateFormat('dd/MM/yyyy').format(localCreated);
    final timeStr = DateFormat('HH:mm:ss').format(localCreated);

    final mainInfo = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: visual.background,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            visual.icon,
            color: visual.color,
            size: 20,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 7,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    log.actionDisplayLabel,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.inkPrimary,
                    ),
                  ),
                  AdminDotPill(
                    label: log.isSuccess ? 'THÀNH CÔNG' : 'THẤT BẠI',
                    color: log.isSuccess
                        ? AdminColors.emerald
                        : AdminColors.crimson,
                    backgroundColor: log.isSuccess
                        ? AdminColors.emeraldSoftBg
                        : AdminColors.crimsonSoftBg,
                  ),
                  AdminDotPill(
                    label: targetBadge.label,
                    color: targetBadge.color,
                    backgroundColor: targetBadge.bg,
                    showDot: false,
                  ),
                  AdminDotPill(
                    label: log.source == 'cloud_function'
                        ? 'Cloud Function'
                        : 'Admin Web',
                    color: AdminColors.inkSecondary,
                    backgroundColor: AdminColors.controlFill,
                    showDot: false,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                log.details.isNotEmpty
                    ? log.details
                    : 'Đối tượng: ${log.targetLabel} (${log.targetId})',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AdminColors.inkPrimary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text(
                    'Thực hiện bởi: ${log.adminEmail.isNotEmpty ? log.adminEmail : log.adminId} (UID: ${log.adminId})',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: AdminColors.inkSecondary,
                    ),
                  ),
                  if (log.targetLabel.isNotEmpty || log.targetId.isNotEmpty)
                    Text(
                      'Đối tượng: ${log.targetLabel.isNotEmpty ? log.targetLabel : log.targetId}',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        color: AdminColors.inkMuted,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final timestampBox = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              dateStr,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AdminColors.inkPrimary,
              ),
            ),
            Text(
              timeStr,
              style: GoogleFonts.robotoMono(
                fontSize: 11.5,
                color: AdminColors.inkMuted,
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),
        const Icon(
          Icons.chevron_right_rounded,
          size: 18,
          color: AdminColors.inkMuted,
        ),
      ],
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('inspect_log_${log.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openLogDetailDialog(log),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: AdminColors.elevatedCard(radius: 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 700;
              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: mainInfo),
                    const SizedBox(width: 14),
                    timestampBox,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  mainInfo,
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: timestampBox,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Dialog xem chi tiết bản ghi Nhật ký Quản trị (Read-Only, hỗ trợ sao chép mã đối soát).
class _AuditLogDetailDialog extends StatelessWidget {
  final AdminAuditLog log;
  final ({String label, Color color, Color bg}) targetBadge;

  const _AuditLogDetailDialog({
    required this.log,
    required this.targetBadge,
  });

  Future<void> _copy(BuildContext context, String label, String val) async {
    await Clipboard.setData(ClipboardData(text: val));
    if (!context.mounted) return;
    AppSnackbar.show(context, 'Đã sao chép $label.');
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy HH:mm:ss');

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AdminColors.blueSoftBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.history_edu_rounded,
                      color: AdminColors.blue,
                      size: 20,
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
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AdminColors.inkPrimary,
                          ),
                        ),
                        Text(
                          'Mã thao tác: ${log.action}',
                          style: GoogleFonts.robotoMono(
                            fontSize: 11.5,
                            color: AdminColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AdminColors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AdminColors.cardBorder),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        AdminDotPill(
                          label: log.isSuccess ? 'THÀNH CÔNG' : 'THẤT BẠI',
                          color: log.isSuccess
                              ? AdminColors.emerald
                              : AdminColors.crimson,
                          backgroundColor: log.isSuccess
                              ? AdminColors.emeraldSoftBg
                              : AdminColors.crimsonSoftBg,
                        ),
                        AdminDotPill(
                          label: targetBadge.label,
                          color: targetBadge.color,
                          backgroundColor: targetBadge.bg,
                          showDot: false,
                        ),
                        AdminDotPill(
                          label: log.source,
                          color: AdminColors.inkSecondary,
                          backgroundColor: AdminColors.controlFill,
                          showDot: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AdminColors.subtleSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AdminColors.cardBorder),
                      ),
                      child: Column(
                        children: [
                          _row(
                            context,
                            'Log ID',
                            log.id,
                            canCopy: log.id.isNotEmpty,
                          ),
                          _row(
                            context,
                            'Thời gian',
                            fmt.format(log.createdAt.toLocal()),
                          ),
                          _row(
                            context,
                            'Admin Email',
                            log.adminEmail.isNotEmpty
                                ? log.adminEmail
                                : 'Chưa ghi nhận',
                            canCopy: log.adminEmail.isNotEmpty,
                          ),
                          _row(
                            context,
                            'Admin UID',
                            log.adminId,
                            canCopy: log.adminId.isNotEmpty,
                          ),
                          _row(
                            context,
                            'Target ID',
                            log.targetId,
                            canCopy: log.targetId.isNotEmpty,
                          ),
                          if (log.targetLabel.isNotEmpty)
                            _row(context, 'Đối tượng', log.targetLabel),
                        ],
                      ),
                    ),
                    if (log.details.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Nội dung chi tiết',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AdminColors.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AdminColors.subtleSurface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AdminColors.cardBorder),
                        ),
                        child: SelectableText(
                          log.details,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AdminColors.inkPrimary,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: AdminColors.cardBorder),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Bản ghi bất biến (Không thể chỉnh sửa/xóa)',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        color: AdminColors.inkMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AdminColors.blue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Đóng'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool canCopy = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              '$label:',
              style: GoogleFonts.inter(
                fontSize: 12,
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
          if (canCopy)
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 15,
              tooltip: 'Sao chép $label',
              onPressed: () => _copy(context, label, value),
              icon: const Icon(Icons.copy_rounded, color: AdminColors.blue),
            ),
        ],
      ),
    );
  }
}
