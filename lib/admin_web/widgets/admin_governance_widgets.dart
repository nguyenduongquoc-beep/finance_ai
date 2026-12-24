import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../utils/constants.dart';
import '../services/admin_http_helper.dart';
import '../services/admin_web_service.dart';

/// Bảng màu Blue & White hiện đại dành riêng cho Cổng Quản trị Web (Admin Web Portal).
/// Giữ tách biệt với `AppColors` của Mobile App để không ảnh hưởng giao diện người dùng.
class AdminColors {
  // Nền tổng thể & thẻ nội dung
  static const Color canvasBackground = Color(0xFFF3F7FD);
  static const Color cardSurface = Colors.white;
  static const Color cardBorder = Color(0xFFE3ECF8);
  static const Color cardShadow = Color(0xFF0F294D);
  static const Color subtleSurface = Color(0xFFF7FAFF);
  static const Color controlFill = Color(0xFFEFF4FB);

  // Thanh điều hướng Navy bên trái
  static const Color sidebarTop = Color(0xFF0C2757);
  static const Color sidebarBottom = Color(0xFF081A3B);
  static const Color sidebarSurface = Color(0xFF12346E);
  static const Color sidebarBorder = Color(0x24FFFFFF);
  static const Color sidebarTextNormal = Color(0xFFE2ECF9);
  static const Color sidebarTextMuted = Color(0xFF9EB6DC);

  // Tông xanh dương chủ đạo & màu ngữ nghĩa đồng bộ
  static const Color blue = Color(0xFF2563EB);
  static const Color blueBright = Color(0xFF3B82F6);
  static const Color blueLight = Color(0xFF60A5FA);
  static const Color blueSoftBg = Color(0xFFE8F1FF);
  static const Color indigo = Color(0xFF4F46E5);
  static const Color indigoSoftBg = Color(0xFFEEF2FF);
  static const Color sky = Color(0xFF0284C7);
  static const Color skySoftBg = Color(0xFFE0F2FE);
  static const Color emerald = Color(0xFF10B981);
  static const Color emeraldSoftBg = Color(0xFFEAFBF3);
  static const Color crimson = Color(0xFFDC2626);
  static const Color crimsonSoftBg = Color(0xFFFEECEC);
  static const Color amber = Color(0xFFD97706);
  static const Color amberSoftBg = Color(0xFFFEF3C7);

  // Hệ thống chữ trung tính sắc nét (tương phản >= 4.5:1 trên nền sáng)
  static const Color inkPrimary = Color(0xFF0F1E38);
  static const Color inkSecondary = Color(0xFF5D6F8A);
  static const Color inkMuted = Color(0xFF6B7C96);

  static BoxDecoration elevatedCard({double radius = 16}) {
    return BoxDecoration(
      color: cardSurface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: cardBorder),
      boxShadow: [
        BoxShadow(
          color: cardShadow.withValues(alpha: 0.045),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  static InputDecoration searchInputDecoration({
    required String hintText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.inter(
        fontSize: 13,
        color: inkMuted,
      ),
      prefixIcon: const Icon(
        Icons.search_rounded,
        size: 19,
        color: inkSecondary,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: subtleSurface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: blue, width: 1.5),
      ),
    );
  }

  static InputDecoration formInputDecoration({
    required String labelText,
    String? hintText,
    String? errorText,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      errorText: errorText,
      labelStyle: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: inkSecondary,
      ),
      hintStyle: GoogleFonts.inter(
        fontSize: 13,
        color: inkMuted,
      ),
      filled: true,
      fillColor: subtleSurface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: blue, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: crimson, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: crimson, width: 1.5),
      ),
    );
  }
}

/// Dữ liệu thẻ chỉ số tóm tắt hiển thị trên dải KPI đầu mỗi phân hệ Admin.
class AdminMetricItem {
  final Key? key;
  final String title;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color accentColor;
  final Color iconBackgroundColor;

  const AdminMetricItem({
    this.key,
    required this.title,
    required this.value,
    this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.iconBackgroundColor,
  });
}

/// Dải thẻ KPI gọn nhẹ tự co giãn theo độ rộng màn hình (1 / 2 / 3 / 4 cột).
class AdminKpiStrip extends StatelessWidget {
  final List<AdminMetricItem> items;

  const AdminKpiStrip({
    super.key,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final int cols;
        if (maxW >= 940) {
          cols = items.length >= 4 ? 4 : items.length;
        } else if (maxW >= 540) {
          cols = items.length == 1 ? 1 : 2;
        } else {
          cols = 1;
        }

        const spacing = 12.0;
        final cardWidth = (maxW - spacing * (cols - 1)) / cols;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final item in items)
              SizedBox(
                width: cardWidth,
                child: Container(
                  key: item.key,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: AdminColors.elevatedCard(radius: 14),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: item.iconBackgroundColor,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          item.icon,
                          color: item.accentColor,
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
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AdminColors.inkSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 22,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                                color: AdminColors.inkPrimary,
                                letterSpacing: -0.4,
                              ),
                            ),
                            if (item.subtitle != null &&
                                item.subtitle!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                item.subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: AdminColors.inkMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Chip lọc Blue & White đồng bộ dùng cho các thanh bộ lọc ở màn hình quản trị.
class AdminFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color accentColor;
  final Color? selectedBackground;
  final IconData? icon;

  const AdminFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor = AdminColors.blue,
    this.selectedBackground,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final activeBg =
        selectedBackground ?? accentColor.withValues(alpha: 0.11);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? activeBg : AdminColors.subtleSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? accentColor : AdminColors.cardBorder,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? accentColor : AdminColors.inkSecondary,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? accentColor : AdminColors.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dải thông báo nghiệp vụ/bảo mật gọn gàng đồng bộ trên các màn hình Admin.
class AdminBannerStrip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color accentColor;
  final Color backgroundColor;
  final Widget? trailing;

  const AdminBannerStrip({
    super.key,
    required this.icon,
    required this.text,
    this.accentColor = AdminColors.blue,
    this.backgroundColor = AdminColors.blueSoftBg,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: accentColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AdminColors.inkPrimary,
                height: 1.35,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Huy hiệu trạng thái dạng dot + text có độ tương phản cao, tránh chỉ báo bằng màu đơn thuần.
class AdminDotPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color backgroundColor;
  final bool showDot;
  final IconData? icon;

  const AdminDotPill({
    super.key,
    required this.label,
    required this.color,
    required this.backgroundColor,
    this.showDot = true,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ] else if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ô tìm kiếm dùng chung cho các danh sách quản trị Web Admin.
class AdminSearchField extends StatelessWidget {
  final Key? fieldKey;
  final TextEditingController controller;
  final String hintText;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const AdminSearchField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.hintText,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      onChanged: onChanged,
      style: GoogleFonts.inter(
        fontSize: 13,
        color: AdminColors.inkPrimary,
      ),
      decoration: AdminColors.searchInputDecoration(
        hintText: hintText,
        suffixIcon: query.isNotEmpty
            ? IconButton(
                tooltip: 'Xóa từ khóa tìm kiếm',
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AdminColors.inkSecondary,
                ),
                onPressed: onClear,
              )
            : null,
      ),
    );
  }
}

bool isAdminPermissionDeniedError(Object error) {
  if (error is AdminPermissionException) return true;
  if (error is AdminCloudCallException && error.isAuthOrPermissionError) {
    return true;
  }
  if (error is FirebaseException) {
    return error.code == 'permission-denied' || error.code == 'unauthenticated';
  }
  final lower = error.toString().toLowerCase();
  return lower.contains('permission-denied') ||
      lower.contains('truy cập bị từ chối') ||
      lower.contains('không có quyền');
}

String formatAdminErrorMessage(Object error) {
  if (error is AdminCloudCallException) {
    if (error.validationErrors.isEmpty) return error.message;
    return '${error.message}\n• ${error.validationErrors.join('\n• ')}';
  }
  if (error is AdminPermissionException) return error.message;
  if (error is FirebaseException) {
    if (error.code == 'permission-denied') {
      return 'Permission Denied: Tài khoản hiện tại không có quyền đọc/ghi dữ liệu quản trị này trên Firestore.';
    }
    return error.message ?? 'Lỗi Firestore (${error.code}).';
  }
  return error.toString().replaceFirst('Exception: ', '');
}

void showAdminSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: isError ? AdminColors.crimson : AdminColors.emerald,
      behavior: SnackBarBehavior.floating,
      duration: Duration(seconds: isError ? 5 : 3),
    ),
  );
}

class AdminConfirmResult {
  final bool confirmed;
  final String note;

  const AdminConfirmResult({
    required this.confirmed,
    required this.note,
  });
}

Future<AdminConfirmResult?> showAdminConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Xác nhận',
  String cancelLabel = 'Hủy',
  Color confirmColor = AdminColors.blue,
  bool showNoteField = false,
  String noteLabel = 'Ghi chú thay đổi (Change Note)',
  String noteHint = 'Mô tả ngắn lý do thay đổi để lưu Audit Log...',
  String initialNote = '',
  bool noteRequired = false,
  Key? confirmButtonKey,
  Key? noteFieldKey,
}) {
  return showDialog<AdminConfirmResult>(
    context: context,
    builder: (ctx) => _AdminConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      confirmColor: confirmColor,
      showNoteField: showNoteField,
      noteLabel: noteLabel,
      noteHint: noteHint,
      initialNote: initialNote,
      noteRequired: noteRequired,
      confirmButtonKey: confirmButtonKey,
      noteFieldKey: noteFieldKey,
    ),
  );
}

class _AdminConfirmDialog extends StatefulWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final Color confirmColor;
  final bool showNoteField;
  final String noteLabel;
  final String noteHint;
  final String initialNote;
  final bool noteRequired;
  final Key? confirmButtonKey;
  final Key? noteFieldKey;

  const _AdminConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.confirmColor,
    required this.showNoteField,
    required this.noteLabel,
    required this.noteHint,
    required this.initialNote,
    required this.noteRequired,
    this.confirmButtonKey,
    this.noteFieldKey,
  });

  @override
  State<_AdminConfirmDialog> createState() => _AdminConfirmDialogState();
}

class _AdminConfirmDialogState extends State<_AdminConfirmDialog> {
  late final TextEditingController _noteController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDanger = widget.confirmColor == AdminColors.crimson ||
        widget.confirmColor == AppColors.expense;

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
              color: isDanger
                  ? AdminColors.crimsonSoftBg
                  : AdminColors.blueSoftBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isDanger
                  ? Icons.warning_amber_rounded
                  : Icons.help_outline_rounded,
              color: isDanger ? AdminColors.crimson : AdminColors.blue,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.title,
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
              widget.message,
              style: GoogleFonts.inter(
                fontSize: 13.5,
                color: AdminColors.inkSecondary,
                height: 1.48,
              ),
            ),
            if (widget.showNoteField) ...[
              const SizedBox(height: 14),
              TextField(
                key: widget.noteFieldKey,
                controller: _noteController,
                maxLines: 2,
                maxLength: 200,
                decoration: AdminColors.formInputDecoration(
                  labelText: widget.noteLabel,
                  hintText: widget.noteHint,
                  errorText: _validationError,
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(
            widget.cancelLabel,
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w600,
              color: AdminColors.inkSecondary,
            ),
          ),
        ),
        FilledButton(
          key: widget.confirmButtonKey,
          style: FilledButton.styleFrom(
            backgroundColor: widget.confirmColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () {
            final text = _noteController.text.trim();
            if (widget.showNoteField && widget.noteRequired && text.isEmpty) {
              setState(() {
                _validationError = 'Vui lòng nhập lý do/ghi chú bắt buộc.';
              });
              return;
            }
            Navigator.of(context).pop(
              AdminConfirmResult(confirmed: true, note: text),
            );
          },
          child: Text(
            widget.confirmLabel,
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class AdminStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final Color backgroundColor;
  final IconData? icon;

  const AdminStatusBadge({
    super.key,
    required this.label,
    required this.color,
    required this.backgroundColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class AdminSectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AdminSectionCard({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AdminColors.elevatedCard(radius: 16),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AdminColors.inkPrimary,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          color: AdminColors.inkSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 12),
                trailing!,
              ],
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class AdminLoadingCard extends StatelessWidget {
  final String message;

  const AdminLoadingCard({
    super.key,
    this.message = 'Đang tải dữ liệu quản trị...',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AdminColors.blue,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AdminColors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class AdminEmptyStateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  const AdminEmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: AdminColors.blueSoftBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: AdminColors.blue),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AdminColors.inkPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(
              subtitle,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: AdminColors.inkSecondary,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 14),
            action!,
          ],
        ],
      ),
    );
  }
}

class AdminErrorStateCard extends StatelessWidget {
  final Object error;
  final VoidCallback? onRetry;

  const AdminErrorStateCard({
    super.key,
    required this.error,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isPerm = isAdminPermissionDeniedError(error);
    final accent = isPerm ? AdminColors.amber : AdminColors.crimson;
    final bg = isPerm ? AdminColors.amberSoftBg : AdminColors.crimsonSoftBg;

    return Container(
      key: isPerm ? const ValueKey('admin_permission_denied_card') : null,
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isPerm ? Icons.gpp_maybe_outlined : Icons.error_outline_rounded,
            color: accent,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPerm
                      ? 'Không đủ quyền truy cập dữ liệu'
                      : 'Đã xảy ra lỗi tải dữ liệu',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatAdminErrorMessage(error),
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AdminColors.inkPrimary,
                    height: 1.4,
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Thử lại'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
