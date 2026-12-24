import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../utils/constants.dart';

/// Bộ chọn tháng dùng cho các màn hình Ngân sách.
/// Hiển thị tháng ở giữa (một dòng, không ngắt chữ) kèm dòng chú thích tương đối
/// ("Tháng hiện tại", "Tháng trước"...). Mũi tên chuyển tháng là tùy chọn.
class BudgetMonthSelector extends StatelessWidget {
  final DateTime month;
  final VoidCallback onTap;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const BudgetMonthSelector({
    super.key,
    required this.month,
    required this.onTap,
    this.onPrevious,
    this.onNext,
  });

  String _caption(BuildContext context) {
    final now = DateTime.now();
    final diff = (month.year - now.year) * 12 + (month.month - now.month);
    if (diff == 0) return context.tr('budget_sel_current_month');
    if (diff == -1) return context.tr('budget_sel_prev_month');
    if (diff == 1) return context.tr('budget_sel_next_month');
    return diff < 0
        ? context.tr('budget_sel_months_ago', params: {'count': '${-diff}'})
        : context.tr('budget_sel_months_ahead', params: {'count': '$diff'});
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;

    Widget arrow(IconData icon, VoidCallback? onPressed, String tooltip) {
      if (onPressed == null) return const SizedBox(width: 8);
      return IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, color: context.appTextPrimary),
      );
    }

    final isDark = context.isDarkMode;
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: isDark ? null : context.appCard,
        gradient: isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF15223D).withValues(alpha: 0.88),
                  const Color(0xFF0C1426).withValues(alpha: 0.94),
                ],
              )
            : null,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : context.appBorder,
        ),
        boxShadow: isDark ? AppColors.cardShadow(context) : null,
      ),
      child: Row(
        children: [
          arrow(
            Icons.chevron_left_rounded,
            onPrevious,
            context.tr('budget_sel_prev_month'),
          ),
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.calendar_month_rounded,
                            size: 18, color: context.appAccent),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            context.tr(
                              'budget_sel_month_year',
                              params: {
                                'month': context.tr('common_month_${month.month}'),
                                'year': '${month.year}',
                              },
                            ),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: context.appTextPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(Icons.expand_more_rounded,
                            size: 20, color: context.appTextSecondary),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _caption(context),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                        color: isCurrent
                            ? context.appAccent
                            : context.appTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          arrow(
            Icons.chevron_right_rounded,
            onNext,
            context.tr('budget_sel_next_month'),
          ),
        ],
      ),
    );
  }
}
