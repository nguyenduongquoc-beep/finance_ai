import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/monthly_financial_plan.dart';
import '../../utils/category_icons.dart';
import '../../widgets/app_snackbar.dart';
import '../services/admin_web_service.dart';
import '../widgets/admin_governance_widgets.dart';

enum _CategoryEssentialFilter {
  all('all', 'Mọi phân loại'),
  essential('essential', 'Thiết yếu (Essential)'),
  flexible('flexible', 'Linh hoạt (Flexible)');

  final String code;
  final String label;
  const _CategoryEssentialFilter(this.code, this.label);
}

/// Màn hình Quản lý Danh mục Mặc định Hệ thống (`system_categories`) trên Admin Web Portal (Mục 3.3).
/// Chức năng:
/// - Xem danh sách danh mục hệ thống (tìm kiếm, lọc Chi tiêu/Thu nhập, Thiết yếu/Linh hoạt, Đang hiển thị/Đang ẩn).
/// - Thêm mới và chỉnh sửa đầy đủ: Tên, Loại, Icon, Màu sắc, Thiết lập Essential / Flexible (kèm Xem trước trực tiếp).
/// - Ẩn/hiện danh mục thông qua `isActive` (không xóa cứng để bảo toàn lịch sử tham chiếu).
/// - Đồng bộ trực tiếp với `category_setup_screen.dart` cho người dùng mới mà không ghi đè danh mục cá nhân của người dùng cũ.
class AdminCategoriesManagementView extends StatefulWidget {
  final AdminWebService adminService;
  final String currentAdminUid;
  final String currentAdminEmail;
  final Map<String, dynamic>? tokenClaimsOverride;

  const AdminCategoriesManagementView({
    super.key,
    required this.adminService,
    required this.currentAdminUid,
    required this.currentAdminEmail,
    this.tokenClaimsOverride,
  });

  @override
  State<AdminCategoriesManagementView> createState() =>
      _AdminCategoriesManagementViewState();
}

class _AdminCategoriesManagementViewState
    extends State<AdminCategoriesManagementView> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _typeFilter = 'all'; // 'all' | 'expense' | 'income'
  _CategoryEssentialFilter _essentialFilter = _CategoryEssentialFilter.all;
  bool _showHidden = true;

  late Stream<List<SystemCategoryTemplate>> _categoriesStream;
  final Set<String> _busyCategoryIds = <String>{};
  bool _isSeeding = false;

  @override
  void initState() {
    super.initState();
    _categoriesStream =
        widget.adminService.firestoreService.streamSystemCategoryTemplates();
  }

  @override
  void didUpdateWidget(covariant AdminCategoriesManagementView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.adminService != widget.adminService) {
      _categoriesStream =
          widget.adminService.firestoreService.streamSystemCategoryTemplates();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _retryStream() {
    setState(() {
      _categoriesStream =
          widget.adminService.firestoreService.streamSystemCategoryTemplates();
    });
  }

  bool get _hasActiveFilters =>
      _typeFilter != 'all' ||
      _essentialFilter != _CategoryEssentialFilter.all ||
      !_showHidden ||
      _searchQuery.isNotEmpty;

  void _resetFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _typeFilter = 'all';
      _essentialFilter = _CategoryEssentialFilter.all;
      _showHidden = true;
    });
  }

  Future<void> _openCategoryFormDialog({
    SystemCategoryTemplate? existing,
  }) async {
    final savedName = await showDialog<String>(
      context: context,
      builder: (ctx) => _CategoryFormDialog(
        existing: existing,
        onSave: (template, isNew) => widget.adminService.saveSystemCategory(
          adminUid: widget.currentAdminUid,
          adminEmail: widget.currentAdminEmail,
          template: template,
          isNew: isNew,
          tokenClaimsOverride: widget.tokenClaimsOverride,
        ),
      ),
    );

    if (savedName == null || !mounted) return;
    AppSnackbar.show(
      context,
      existing == null
          ? 'Đã thêm danh mục hệ thống "$savedName".'
          : 'Đã cập nhật danh mục hệ thống "$savedName".',
    );
  }

  Future<void> _handleSeedDefaults() async {
    if (_isSeeding) return;
    setState(() => _isSeeding = true);
    try {
      await widget.adminService.seedInitialSystemCategories(
        adminUid: widget.currentAdminUid,
        adminEmail: widget.currentAdminEmail,
        tokenClaimsOverride: widget.tokenClaimsOverride,
      );
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Đã khởi tạo bộ danh mục hệ thống mặc định.',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Không thể khởi tạo danh mục mặc định: ${formatAdminErrorMessage(e)}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSeeding = false);
    }
  }

  Future<void> _handleToggleEssential(SystemCategoryTemplate item) async {
    if (_busyCategoryIds.contains(item.id)) return;
    setState(() => _busyCategoryIds.add(item.id));
    final nextEssential = !item.isEssential;
    try {
      await widget.adminService.saveSystemCategory(
        adminUid: widget.currentAdminUid,
        adminEmail: widget.currentAdminEmail,
        template: item.copyWith(isEssential: nextEssential),
        isNew: false,
        tokenClaimsOverride: widget.tokenClaimsOverride,
      );
      if (!mounted) return;
      AppSnackbar.show(
        context,
        nextEssential
            ? 'Đã chuyển "${item.name}" thành Khoản chi Thiết yếu.'
            : 'Đã chuyển "${item.name}" thành Khoản chi Linh hoạt.',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Không thể cập nhật phân loại Thiết yếu/Linh hoạt: ${formatAdminErrorMessage(e)}',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _busyCategoryIds.remove(item.id));
      }
    }
  }

  Future<void> _handleToggleActive(
    SystemCategoryTemplate item,
    bool nextActive,
  ) async {
    if (_busyCategoryIds.contains(item.id)) return;
    setState(() => _busyCategoryIds.add(item.id));
    try {
      await widget.adminService.toggleSystemCategoryActive(
        adminUid: widget.currentAdminUid,
        adminEmail: widget.currentAdminEmail,
        template: item,
        isActive: nextActive,
        tokenClaimsOverride: widget.tokenClaimsOverride,
      );
      if (!mounted) return;
      AppSnackbar.show(
        context,
        nextActive
            ? 'Đã hiển thị lại danh mục "${item.name}".'
            : 'Đã ẩn danh mục "${item.name}" khỏi danh sách mặc định.',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Không thể cập nhật trạng thái hiển thị: ${formatAdminErrorMessage(e)}',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _busyCategoryIds.remove(item.id));
      }
    }
  }

  List<SystemCategoryTemplate> _filterCategories(
    List<SystemCategoryTemplate> allCategories,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    return allCategories.where((c) {
      if (!_showHidden && !c.isActive) return false;
      if (_typeFilter != 'all' && c.type != _typeFilter) return false;

      if (_essentialFilter == _CategoryEssentialFilter.essential) {
        if (c.type != 'expense' || !c.isEssential) return false;
      } else if (_essentialFilter == _CategoryEssentialFilter.flexible) {
        if (c.type != 'expense' || c.isEssential) return false;
      }

      if (q.isNotEmpty) {
        final match = c.name.toLowerCase().contains(q) ||
            c.id.toLowerCase().contains(q) ||
            c.icon.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SystemCategoryTemplate>>(
      stream: _categoriesStream,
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

        final allCategories =
            snapshot.data ?? const <SystemCategoryTemplate>[];
        final expenseCats =
            allCategories.where((c) => c.type == 'expense').toList();
        final incomeCats =
            allCategories.where((c) => c.type == 'income').toList();
        final essentialCount = expenseCats.where((c) => c.isEssential).length;
        final flexibleCount = expenseCats.length - essentialCount;
        final activeCount = allCategories.where((c) => c.isActive).length;
        final hiddenCount = allCategories.length - activeCount;

        final filtered = _filterCategories(allCategories);

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              sliver: SliverMainAxisGroup(
                slivers: [
                  // 1. Dải KPI Danh mục Hệ thống
                  SliverToBoxAdapter(
                    child: AdminKpiStrip(
                      items: [
                        AdminMetricItem(
                          key: const ValueKey('cat_kpi_total'),
                          title: 'Tổng danh mục chuẩn',
                          value: '${allCategories.length}',
                          subtitle: 'Mẫu khởi tạo cho người dùng mới',
                          icon: Icons.grid_view_rounded,
                          accentColor: AdminColors.indigo,
                          iconBackgroundColor: AdminColors.indigoSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('cat_kpi_expense'),
                          title: 'Danh mục Chi tiêu',
                          value: '${expenseCats.length}',
                          subtitle:
                              '$essentialCount Thiết yếu · $flexibleCount Linh hoạt',
                          icon: Icons.trending_down_rounded,
                          accentColor: AdminColors.crimson,
                          iconBackgroundColor: AdminColors.crimsonSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('cat_kpi_income'),
                          title: 'Danh mục Thu nhập',
                          value: '${incomeCats.length}',
                          subtitle: 'Nguồn thu mặc định trên App',
                          icon: Icons.trending_up_rounded,
                          accentColor: AdminColors.emerald,
                          iconBackgroundColor: AdminColors.emeraldSoftBg,
                        ),
                        AdminMetricItem(
                          key: const ValueKey('cat_kpi_active'),
                          title: 'Đang hiển thị',
                          value: '$activeCount',
                          subtitle: '$hiddenCount danh mục đang ẩn',
                          icon: Icons.visibility_rounded,
                          accentColor: AdminColors.blue,
                          iconBackgroundColor: AdminColors.blueSoftBg,
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // 2. Thanh công cụ lọc, tìm kiếm & nút tạo mới
                  SliverToBoxAdapter(
                    child: _buildToolbarCard(
                      allCategories: allCategories,
                      expenseCount: expenseCats.length,
                      incomeCount: incomeCats.length,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // 3. Header danh sách + giải thích đồng bộ an toàn
                  SliverToBoxAdapter(
                    child: _buildListHeaderCard(
                      filteredCount: filtered.length,
                      totalCount: allCategories.length,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),

                  // 4. Danh sách danh mục
                  if (filtered.isEmpty)
                    SliverToBoxAdapter(
                      child: AdminEmptyStateCard(
                        icon: Icons.category_outlined,
                        title:
                            'Chưa có danh mục hệ thống nào trong bộ lọc này',
                        subtitle: allCategories.isEmpty
                            ? 'Nhấn "Thêm Danh mục Hệ thống" hoặc "Khởi tạo bộ mặc định" để cung cấp danh mục mẫu cho người dùng mới.'
                            : 'Không có danh mục khớp với điều kiện lọc hoặc từ khóa tìm kiếm hiện tại.',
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
                          _buildCategoryCard(filtered[index]),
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
    required List<SystemCategoryTemplate> allCategories,
    required int expenseCount,
    required int incomeCount,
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
                    key: const ValueKey('admin_cat_type_all'),
                    label: 'Tất cả (${allCategories.length})',
                    accentColor: AdminColors.blue,
                    selectedBackground: AdminColors.blueSoftBg,
                    selected: _typeFilter == 'all',
                    onTap: () => setState(() => _typeFilter = 'all'),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_cat_type_expense'),
                    label: 'Chi tiêu ($expenseCount)',
                    accentColor: AdminColors.crimson,
                    selectedBackground: AdminColors.crimsonSoftBg,
                    selected: _typeFilter == 'expense',
                    onTap: () => setState(() => _typeFilter = 'expense'),
                  ),
                  AdminFilterPill(
                    key: const ValueKey('admin_cat_type_income'),
                    label: 'Thu nhập ($incomeCount)',
                    accentColor: AdminColors.emerald,
                    selectedBackground: AdminColors.emeraldSoftBg,
                    selected: _typeFilter == 'income',
                    onTap: () => setState(() => _typeFilter = 'income'),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (allCategories.isEmpty)
                    OutlinedButton.icon(
                      key: const ValueKey('admin_seed_categories_btn'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AdminColors.blue,
                        side: const BorderSide(color: AdminColors.cardBorder),
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      onPressed: _isSeeding ? null : _handleSeedDefaults,
                      icon: _isSeeding
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AdminColors.blue,
                              ),
                            )
                          : const Icon(
                              Icons.auto_fix_high_rounded,
                              size: 18,
                            ),
                      label: Text(
                        'Khởi tạo bộ mặc định',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  FilledButton.icon(
                    key: const ValueKey('admin_add_category_btn'),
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
                    onPressed: () => _openCategoryFormDialog(),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      'Thêm Danh mục Hệ thống',
                      style: GoogleFonts.inter(
                        fontSize: 13,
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AdminColors.subtleSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AdminColors.cardBorder),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Phân loại chi:',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AdminColors.inkSecondary,
                      ),
                    ),
                    for (final opt in _CategoryEssentialFilter.values)
                      ChoiceChip(
                        key: ValueKey('admin_cat_essential_${opt.code}'),
                        label: Text(
                          opt.label,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: _essentialFilter == opt
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _essentialFilter == opt
                                ? AdminColors.blue
                                : AdminColors.inkSecondary,
                          ),
                        ),
                        selected: _essentialFilter == opt,
                        onSelected: (_) =>
                            setState(() => _essentialFilter = opt),
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        selectedColor: AdminColors.blueSoftBg,
                        backgroundColor: Colors.white,
                        side: BorderSide(
                          color: _essentialFilter == opt
                              ? AdminColors.blue
                              : AdminColors.cardBorder,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterChip(
                      key: const ValueKey('admin_cat_show_hidden_chip'),
                      label: Text(
                        'Hiển thị cả danh mục đã ẩn',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _showHidden
                              ? AdminColors.blue
                              : AdminColors.inkSecondary,
                        ),
                      ),
                      selected: _showHidden,
                      onSelected: (v) => setState(() => _showHidden = v),
                      selectedColor: AdminColors.blueSoftBg,
                      backgroundColor: Colors.white,
                      checkmarkColor: AdminColors.blue,
                      side: BorderSide(
                        color: _showHidden
                            ? AdminColors.blue
                            : AdminColors.cardBorder,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    if (_hasActiveFilters)
                      TextButton.icon(
                        key: const ValueKey('admin_cat_reset_filters_btn'),
                        onPressed: _resetFilters,
                        icon: const Icon(
                          Icons.filter_alt_off_outlined,
                          size: 16,
                          color: AdminColors.inkSecondary,
                        ),
                        label: Text(
                          'Đặt lại',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AdminColors.inkSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AdminSearchField(
            fieldKey: const ValueKey('admin_cat_search_input'),
            controller: _searchCtrl,
            hintText: 'Tìm kiếm danh mục theo tên, mã định danh hoặc icon...',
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
          final isWide = constraints.maxWidth >= 700;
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
                      color: AdminColors.indigoSoftBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.category_rounded,
                      size: 16,
                      color: AdminColors.indigo,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Danh sách Danh mục Hệ thống ($filteredCount / $totalCount)',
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
                  label: 'Chỉ áp dụng cho người dùng mới · Bảo toàn danh mục cũ',
                  color: AdminColors.blue,
                  backgroundColor: AdminColors.blueSoftBg,
                  icon: Icons.sync_alt_rounded,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCategoryCard(SystemCategoryTemplate item) {
    final isExpense = item.type == 'expense';
    final itemColor = Color(item.color);
    final isBusy = _busyCategoryIds.contains(item.id);

    final mainInfo = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: item.isActive
                ? itemColor.withValues(alpha: 0.14)
                : AdminColors.controlFill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: item.isActive
                  ? itemColor.withValues(alpha: 0.28)
                  : AdminColors.cardBorder,
            ),
          ),
          child: Icon(
            categoryIconData(item.icon),
            color: item.isActive ? itemColor : AdminColors.inkMuted,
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
                    item.name,
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: item.isActive
                          ? AdminColors.inkPrimary
                          : AdminColors.inkSecondary,
                    ),
                  ),
                  AdminDotPill(
                    label: isExpense ? 'Chi tiêu' : 'Thu nhập',
                    color: isExpense ? AdminColors.crimson : AdminColors.emerald,
                    backgroundColor: isExpense
                        ? AdminColors.crimsonSoftBg
                        : AdminColors.emeraldSoftBg,
                    showDot: false,
                  ),
                  if (isExpense)
                    AdminDotPill(
                      label: item.isEssential
                          ? 'Essential (Thiết yếu)'
                          : 'Flexible (Linh hoạt)',
                      color:
                          item.isEssential ? AdminColors.blue : AdminColors.amber,
                      backgroundColor: item.isEssential
                          ? AdminColors.blueSoftBg
                          : AdminColors.amberSoftBg,
                      showDot: false,
                    ),
                  AdminDotPill(
                    label: item.isActive ? 'Đang hiển thị' : 'Đang ẩn',
                    color: item.isActive
                        ? AdminColors.emerald
                        : AdminColors.inkSecondary,
                    backgroundColor: item.isActive
                        ? AdminColors.emeraldSoftBg
                        : AdminColors.controlFill,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                'Mã: ${item.id} · Icon: ${item.icon}',
                style: GoogleFonts.robotoMono(
                  fontSize: 11.5,
                  color: AdminColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final actionWidgets = <Widget>[
      if (isExpense)
        Tooltip(
          message: 'Chuyển đổi Thiết yếu (Essential) / Linh hoạt (Flexible)',
          child: OutlinedButton.icon(
            key: ValueKey('toggle_essential_${item.id}'),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor:
                  item.isEssential ? AdminColors.amber : AdminColors.blue,
              side: const BorderSide(color: AdminColors.cardBorder),
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: isBusy ? null : () => _handleToggleEssential(item),
            icon: Icon(
              item.isEssential
                  ? Icons.swap_horiz_rounded
                  : Icons.verified_outlined,
              size: 15,
            ),
            label: Text(
              item.isEssential ? 'Đặt Linh hoạt' : 'Đặt Thiết yếu',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      IconButton(
        key: ValueKey('edit_cat_${item.id}'),
        tooltip: 'Chỉnh sửa danh mục',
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
            isBusy ? null : () => _openCategoryFormDialog(existing: item),
      ),
      Tooltip(
        message: item.isActive
            ? 'Ẩn danh mục khỏi thiết lập người dùng mới'
            : 'Hiển thị lại danh mục',
        child: Switch(
          key: ValueKey('toggle_active_${item.id}'),
          value: item.isActive,
          activeThumbColor: Colors.white,
          activeTrackColor: AdminColors.blue,
          onChanged:
              isBusy ? null : (val) => _handleToggleActive(item, val),
        ),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: item.isActive ? Colors.white : AdminColors.subtleSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AdminColors.cardBorder),
        boxShadow: item.isActive
            ? [
                BoxShadow(
                  color: AdminColors.cardShadow.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 780;
          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: mainInfo),
                const SizedBox(width: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actionWidgets,
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mainInfo,
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actionWidgets,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Dialog Thêm / Sửa Danh mục Mặc định Hệ thống:
/// - Tự quản lý và giải phóng `TextEditingController`, `FocusNode`, `ScrollController`.
/// - Có vùng Xem trước trực tiếp (Live Preview), thanh cuộn rõ ràng, báo lỗi validation nếu bỏ trống hoặc vượt 80 ký tự.
/// - Bọc `try/catch` + trạng thái loading chống bấm đúp.
class _CategoryFormDialog extends StatefulWidget {
  final SystemCategoryTemplate? existing;
  final Future<String> Function(SystemCategoryTemplate template, bool isNew)
      onSave;

  const _CategoryFormDialog({
    required this.existing,
    required this.onSave,
  });

  @override
  State<_CategoryFormDialog> createState() => _CategoryFormDialogState();
}

class _CategoryFormDialogState extends State<_CategoryFormDialog> {
  static const int _kMaxCategoryNameLength = 80;

  late final TextEditingController _nameCtrl;
  final _nameFocusNode = FocusNode();
  final _scrollCtrl = ScrollController();

  late String _selectedType;
  late String _selectedIcon;
  late int _selectedColor;
  late bool _isEssential;
  late bool _isActive;

  bool _isSaving = false;
  String? _errorMessage;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _selectedType = widget.existing?.type ?? 'expense';
    _selectedIcon = widget.existing?.icon ?? 'restaurant';
    _selectedColor = widget.existing?.color ?? kSystemCategoryColorPalette.first;
    _isEssential = widget.existing?.isEssential ?? false;
    _isActive = widget.existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nameFocusNode.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() {
        _errorMessage = 'Vui lòng nhập tên danh mục mặc định trước khi lưu.';
      });
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
      _nameFocusNode.requestFocus();
      return;
    }
    if (name.length > _kMaxCategoryNameLength) {
      setState(() {
        _errorMessage =
            'Tên danh mục không được vượt quá $_kMaxCategoryNameLength ký tự.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final id = widget.existing?.id ??
        'sys_${DateTime.now().millisecondsSinceEpoch}';
    final template = SystemCategoryTemplate(
      id: id,
      name: name,
      type: _selectedType,
      icon: _selectedIcon,
      color: _selectedColor,
      isEssential: _selectedType == 'expense' ? _isEssential : false,
      isActive: _isActive,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );

    try {
      await widget.onSave(template, _isNew);
      if (mounted) {
        Navigator.of(context).pop(name);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = formatAdminErrorMessage(e);
      setState(() {
        _isSaving = false;
        _errorMessage = msg;
      });
      AppSnackbar.show(context, msg, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewColor = Color(_selectedColor);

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
              color: previewColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              categoryIconData(_selectedIcon),
              color: previewColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _isNew
                  ? 'Thêm Danh mục Mặc định Hệ thống'
                  : 'Chỉnh sửa Danh mục Hệ thống',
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
        constraints: const BoxConstraints(maxWidth: 500),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Khung xem trước trực tiếp (Live Preview)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AdminColors.subtleSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AdminColors.cardBorder),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: previewColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                categoryIconData(_selectedIcon),
                                color: previewColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ValueListenableBuilder<TextEditingValue>(
                                    valueListenable: _nameCtrl,
                                    builder: (_, val, __) {
                                      final previewName = val.text.trim();
                                      return Text(
                                        previewName.isNotEmpty
                                            ? previewName
                                            : 'Xem trước tên danh mục',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: AdminColors.inkPrimary,
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      AdminDotPill(
                                        label: _selectedType == 'expense'
                                            ? 'Chi tiêu'
                                            : 'Thu nhập',
                                        color: _selectedType == 'expense'
                                            ? AdminColors.crimson
                                            : AdminColors.emerald,
                                        backgroundColor:
                                            _selectedType == 'expense'
                                                ? AdminColors.crimsonSoftBg
                                                : AdminColors.emeraldSoftBg,
                                        showDot: false,
                                      ),
                                      if (_selectedType == 'expense')
                                        AdminDotPill(
                                          label: _isEssential
                                              ? 'Thiết yếu'
                                              : 'Linh hoạt',
                                          color: _isEssential
                                              ? AdminColors.blue
                                              : AdminColors.amber,
                                          backgroundColor: _isEssential
                                              ? AdminColors.blueSoftBg
                                              : AdminColors.amberSoftBg,
                                          showDot: false,
                                        ),
                                      AdminDotPill(
                                        label: _isActive ? 'Hiển thị' : 'Đang ẩn',
                                        color: _isActive
                                            ? AdminColors.emerald
                                            : AdminColors.inkSecondary,
                                        backgroundColor: _isActive
                                            ? AdminColors.emeraldSoftBg
                                            : AdminColors.controlFill,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        key: const ValueKey('admin_cat_name_input'),
                        controller: _nameCtrl,
                        focusNode: _nameFocusNode,
                        enabled: !_isSaving,
                        maxLength: _kMaxCategoryNameLength,
                        decoration: AdminColors.formInputDecoration(
                          labelText: 'Tên danh mục mặc định',
                          hintText: 'VD: Ăn uống, Di chuyển, Lương...',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: const ValueKey('admin_cat_type_dropdown'),
                        initialValue: _selectedType,
                        decoration: AdminColors.formInputDecoration(
                          labelText: 'Loại danh mục',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'expense',
                            child: Text('Chi tiêu (Expense)'),
                          ),
                          DropdownMenuItem(
                            value: 'income',
                            child: Text('Thu nhập (Income)'),
                          ),
                        ],
                        onChanged: _isSaving
                            ? null
                            : (val) {
                                setState(() {
                                  _selectedType = val ?? 'expense';
                                  if (_selectedType == 'income') {
                                    _isEssential = false;
                                  }
                                });
                              },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Biểu tượng (Icon)',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AdminColors.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: kSystemCategoryIconOptions.map((opt) {
                          final iconKey = opt['key'] as String;
                          final iconData = opt['icon'] as IconData;
                          final label = opt['label'] as String;
                          final isSelected = _selectedIcon == iconKey;

                          return Tooltip(
                            message: label,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: _isSaving
                                  ? null
                                  : () =>
                                      setState(() => _selectedIcon = iconKey),
                              child: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? previewColor.withValues(alpha: 0.15)
                                      : AdminColors.subtleSurface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSelected
                                        ? previewColor
                                        : AdminColors.cardBorder,
                                    width: isSelected ? 1.8 : 1,
                                  ),
                                ),
                                child: Icon(
                                  iconData,
                                  size: 20,
                                  color: isSelected
                                      ? previewColor
                                      : AdminColors.inkSecondary,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Màu sắc nhận diện',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AdminColors.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: kSystemCategoryColorPalette.map((colorVal) {
                          final isSelected = _selectedColor == colorVal;
                          return InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: _isSaving
                                ? null
                                : () =>
                                    setState(() => _selectedColor = colorVal),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Color(colorVal),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? AdminColors.inkPrimary
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                              child: isSelected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          );
                        }).toList(),
                      ),
                      if (_selectedType == 'expense') ...[
                        const SizedBox(height: 16),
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
                            key: const ValueKey('admin_cat_essential_switch'),
                            contentPadding: EdgeInsets.zero,
                            activeThumbColor: Colors.white,
                            activeTrackColor: AdminColors.blue,
                            title: Text(
                              'Khoản chi Thiết yếu (Essential)',
                              style: GoogleFonts.inter(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AdminColors.inkPrimary,
                              ),
                            ),
                            subtitle: Text(
                              'Bật: Thiết yếu (Ưu tiên giữ nguyên khi AI lập kế hoạch).\nTắt: Linh hoạt (Có thể điều chỉnh tiết kiệm).',
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                color: AdminColors.inkSecondary,
                              ),
                            ),
                            value: _isEssential,
                            onChanged: _isSaving
                                ? null
                                : (v) => setState(() => _isEssential = v),
                          ),
                        ),
                      ],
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
                          key: const ValueKey('admin_cat_active_switch'),
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: Colors.white,
                          activeTrackColor: AdminColors.blue,
                          title: Text(
                            'Hiển thị cho người dùng mới (isActive)',
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AdminColors.inkPrimary,
                            ),
                          ),
                          subtitle: Text(
                            'Khi tắt, danh mục sẽ được ẩn khỏi màn hình khởi tạo của người dùng mới nhưng không xóa dữ liệu lịch sử.',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              color: AdminColors.inkSecondary,
                            ),
                          ),
                          value: _isActive,
                          onChanged: _isSaving
                              ? null
                              : (v) => setState(() => _isActive = v),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                key: const ValueKey('admin_cat_form_error'),
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AdminColors.crimsonSoftBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AdminColors.crimson.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  _errorMessage!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AdminColors.crimson,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ],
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
          key: const ValueKey('admin_cat_save_btn'),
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
                  _isNew ? 'Thêm danh mục' : 'Lưu thay đổi',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                ),
        ),
      ],
    );
  }
}
