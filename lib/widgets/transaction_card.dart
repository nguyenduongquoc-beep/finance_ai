import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../models/category_model.dart';
import '../models/saving_goal_model.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../utils/category_icons.dart';
import '../utils/category_localization_helper.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';
import '../utils/transaction_note_localization_helper.dart';
import 'app_card.dart';

/// Widget hiển thị một dòng giao dịch theo phong cách sổ cái Fintech tinh gọn.
/// Khi [embedded] = true, hiển thị dạng hàng phẳng để ghép vào một danh sách hợp nhất.
class TransactionCard extends StatelessWidget {
  final AppTransaction transaction;
  final Category? category;
  final Wallet? wallet;
  final SavingGoal? goal;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;
  final bool embedded;

  const TransactionCard({
    super.key,
    required this.transaction,
    this.category,
    this.wallet,
    this.goal,
    this.onTap,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    this.embedded = false,
  });

  String _formatDateMeta(BuildContext context, DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final txDay = DateTime(date.year, date.month, date.day);
    final diffDays = today.difference(txDay).inDays;
    final hasExplicitTime = date.hour != 0 || date.minute != 0;

    if (diffDays == 0 && hasExplicitTime) {
      return context.tr(
        'home_tx_today_time',
        params: {'time': DateFormat('HH:mm').format(date)},
      );
    }
    if (diffDays == 1 && hasExplicitTime) {
      return context.tr(
        'home_tx_yesterday_time',
        params: {'time': DateFormat('HH:mm').format(date)},
      );
    }
    if (date.year == now.year) {
      return DateFormat('dd/MM').format(date);
    }
    return AppFormatters.date(date);
  }

  @override
  Widget build(BuildContext context) {
    final isGoalDeposit = transaction.type == 'goal_deposit';
    final isGoalWithdraw = transaction.type == 'goal_withdraw';
    final isTransfer =
        transaction.type == 'transfer' || isGoalDeposit || isGoalWithdraw;
    final isIncome = transaction.type == 'income';
    final isDark = context.isDarkMode;
    final amountColor = isTransfer
        ? context.appTextPrimary
        : (isIncome ? context.appIncome : context.appExpense);
    final iconAccent = (isGoalDeposit || isGoalWithdraw)
        ? AppColors.goldGlow
        : (isTransfer
            ? context.appAccent
            : (category != null
                ? Color(category!.color)
                : (isIncome ? context.appIncome : context.appExpense)));

    final localizedNote =
        TransactionNoteLocalizationHelper.localizeNoteWithContext(
      context,
      transaction,
      wallet: wallet,
      goal: goal,
    );
    final displayNoteTitle = localizedNote
        .split('\n')
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => '');
    final hasNote = displayNoteTitle.isNotEmpty;
    final categoryLabel = isGoalDeposit
        ? context.tr('tx_card_goal_deposit')
        : isGoalWithdraw
            ? context.tr('tx_card_goal_withdraw')
            : isTransfer
                ? context.tr('common_transfer')
                : (category != null
                    ? CategoryLocalizationHelper.localizeNameWithContext(
                        context, category!.name)
                    : context.tr('tx_card_unknown_category'));
    final titleText = hasNote ? displayNoteTitle : categoryLabel;
    final dateMeta = _formatDateMeta(context, transaction.date);
    final subtitleText = hasNote ? '$categoryLabel · $dateMeta' : dateMeta;

    final rowContent = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: embedded ? 16 : 14,
        vertical: embedded ? 13 : 12,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isDark
                  ? iconAccent.withValues(alpha: 0.16)
                  : context.appInputFill,
              borderRadius: isDark ? BorderRadius.circular(11) : null,
              shape: isDark ? BoxShape.rectangle : BoxShape.circle,
              border: isDark
                  ? Border.all(
                      color: iconAccent.withValues(alpha: 0.30),
                      width: 1,
                    )
                  : null,
            ),
            child: Icon(
              (isGoalDeposit || isGoalWithdraw)
                  ? Icons.savings_outlined
                  : (isTransfer
                      ? Icons.swap_horiz_rounded
                      : categoryIconData(category?.icon)),
              color: isDark ? iconAccent : context.appTextPrimary,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  titleText,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: context.appTextPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitleText,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.appTextSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 124),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                isTransfer
                    ? AppFormatters.compactCurrency(transaction.amount, unit: '₫')
                    : '${isIncome ? '+' : '-'}${AppFormatters.compactCurrency(transaction.amount, unit: '₫')}',
                style: TextStyle(
                  color: amountColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (embedded) {
      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: rowContent,
        ),
      );
    }

    return AppCard(
      onTap: onTap,
      borderRadius: AppColors.radiusCard,
      padding: EdgeInsets.zero,
      margin: margin,
      child: rowContent,
    );
  }
}
