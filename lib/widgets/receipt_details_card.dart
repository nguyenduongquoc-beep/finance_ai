import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../models/receipt_info.dart';
import '../utils/constants.dart';

/// Thẻ hiển thị cấu trúc chi tiết hóa đơn bán lẻ hoặc biên lai chuyển khoản điện tử.
/// Dùng chung cho màn hình Thêm/Sửa giao dịch (Preview OCR) và màn hình Chi tiết giao dịch.
class ReceiptDetailsCard extends StatelessWidget {
  final ReceiptInfo receipt;
  final String? titleOverride;

  const ReceiptDetailsCard({
    super.key,
    required this.receipt,
    this.titleOverride,
  });

  String _docTypeLabel(BuildContext context) {
    switch (receipt.documentType) {
      case kReceiptDocTypeBankTransfer:
        return context.tr('ocr_doc_bank_transfer');
      case kReceiptDocTypeEcommerce:
        return context.tr('ocr_doc_ecommerce');
      case kReceiptDocTypeUtilityBill:
        return context.tr('ocr_doc_utility_bill');
      case kReceiptDocTypeRetailPos:
        return context.tr('ocr_doc_retail_pos');
      default:
        return context.tr('ocr_doc_other');
    }
  }

  IconData _docTypeIcon() {
    switch (receipt.documentType) {
      case kReceiptDocTypeBankTransfer:
        return Icons.account_balance_rounded;
      case kReceiptDocTypeEcommerce:
        return Icons.local_shipping_outlined;
      case kReceiptDocTypeUtilityBill:
        return Icons.electrical_services_rounded;
      case kReceiptDocTypeRetailPos:
        return Icons.receipt_long_rounded;
      default:
        return Icons.description_outlined;
    }
  }

  String _formatQty(double q) {
    if (q == q.roundToDouble()) return q.toInt().toString();
    return q.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
  }

  String _buildItemSubline(BuildContext context, ReceiptItem item) {
    final hasQty = item.quantity != null && item.quantity! > 0;
    final hasUnit = item.unitPrice != null && item.unitPrice! > 0;
    if (hasQty && hasUnit) {
      return context.tr(
        'ocr_item_qty_unit',
        params: {
          'qty': _formatQty(item.quantity!),
          'unit': receipt.formatReceiptAmount(item.unitPrice!),
        },
      );
    }
    if (hasQty) {
      return context.tr(
        'ocr_item_qty_only',
        params: {'qty': _formatQty(item.quantity!)},
      );
    }
    if (hasUnit) {
      return context.tr(
        'ocr_item_unit_only',
        params: {'unit': receipt.formatReceiptAmount(item.unitPrice!)},
      );
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final accent = context.appAiText;
    final aiTint = context.appAiAccent;
    final items = receipt.items ?? const <ReceiptItem>[];
    final hasItems = items.isNotEmpty;
    final hasDiscount = receipt.discount != null && receipt.discount! > 0;
    final hasTax = receipt.tax != null && receipt.tax! > 0;
    final hasFee = receipt.serviceFee != null && receipt.serviceFee! > 0;
    final hasSubtotal = receipt.subtotal != null &&
        receipt.subtotal! > 0 &&
        (hasDiscount || hasTax || hasFee || (receipt.subtotal! - receipt.total).abs() > 1.0);
    final hasTransferDetails = receipt.isBankTransfer ||
        (receipt.counterpartyName ?? '').trim().isNotEmpty ||
        (receipt.counterpartyAccount ?? '').trim().isNotEmpty ||
        (receipt.counterpartyBank ?? '').trim().isNotEmpty ||
        (receipt.transferContent ?? '').trim().isNotEmpty;

    final hasContent = hasItems ||
        hasTransferDetails ||
        (receipt.receiptNumber ?? '').trim().isNotEmpty ||
        receipt.total > 0;
    if (!hasContent) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: isDark
            ? Color.alphaBlend(
                aiTint.withValues(alpha: 0.08),
                AppColors.darkInputFill,
              )
            : context.appInputFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? aiTint.withValues(alpha: 0.34)
              : context.appBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_docTypeIcon(), size: 16, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  titleOverride ?? context.tr('ocr_preview_title'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: context.appTextPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: aiTint.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: aiTint.withValues(alpha: isDark ? 0.42 : 0.25),
                  ),
                ),
                child: Text(
                  _docTypeLabel(context),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),

          if ((receipt.receiptNumber ?? '').trim().isNotEmpty ||
              receipt.date != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if ((receipt.receiptNumber ?? '').trim().isNotEmpty)
                  Text(
                    '${context.tr('ocr_receipt_no')}: ${receipt.receiptNumber!.trim()}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.appTextSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                if (receipt.date != null)
                  Text(
                    receipt.hasExplicitTime
                        ? DateFormat('dd/MM/yyyy · HH:mm').format(receipt.date!)
                        : DateFormat('dd/MM/yyyy').format(receipt.date!),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.appTextSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ],

          if (hasItems) ...[
            Divider(height: 18, thickness: 0.6, color: context.appBorder),
            Text(
              context.tr('ocr_items_header', params: {'count': '${items.length}'}),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: context.appTextSecondary,
              ),
            ),
            const SizedBox(height: 8),
            ...items.asMap().entries.map((entry) {
              final idx = entry.key + 1;
              final item = entry.value;
              final subline = _buildItemSubline(context, item);
              return Padding(
                padding: EdgeInsets.only(bottom: entry.key == items.length - 1 ? 0 : 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$idx. ${item.description}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.appTextPrimary,
                            ),
                          ),
                          if (subline.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subline,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.appTextSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      item.amount > 0
                          ? receipt.formatReceiptAmount(item.amount)
                          : '—',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.appTextPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],

          if (hasTransferDetails) ...[
            Divider(height: 18, thickness: 0.6, color: context.appBorder),
            if ((receipt.counterpartyName ?? '').trim().isNotEmpty)
              _buildKvRow(
                context,
                receipt.transactionType == 'income'
                    ? context.tr('ocr_counterparty_income')
                    : context.tr('ocr_counterparty_expense'),
                receipt.counterpartyName!.trim(),
              ),
            if ((receipt.counterpartyAccount ?? '').trim().isNotEmpty)
              _buildKvRow(
                context,
                context.tr('ocr_counterparty_account'),
                receipt.counterpartyAccount!.trim(),
              ),
            if ((receipt.counterpartyBank ?? '').trim().isNotEmpty)
              _buildKvRow(
                context,
                context.tr('ocr_counterparty_bank'),
                receipt.counterpartyBank!.trim(),
              ),
            if ((receipt.transferSummary ?? '').trim().isNotEmpty)
              _buildKvRow(
                context,
                context.tr('ocr_transfer_summary'),
                receipt.transferSummary!.trim(),
              ),
            if ((receipt.transferContent ?? '').trim().isNotEmpty)
              _buildKvRow(
                context,
                context.tr('ocr_transfer_content'),
                receipt.transferContent!.trim(),
              ),
          ],

          if (hasSubtotal ||
              hasDiscount ||
              hasTax ||
              hasFee ||
              receipt.total > 0 ||
              (receipt.paymentMethod ?? '').trim().isNotEmpty) ...[
            Divider(height: 18, thickness: 0.6, color: context.appBorder),
            if (hasSubtotal)
              _buildKvRow(
                context,
                context.tr('ocr_subtotal'),
                receipt.formatReceiptAmount(receipt.subtotal!),
              ),
            if (hasDiscount)
              _buildKvRow(
                context,
                context.tr('ocr_discount'),
                '-${receipt.formatReceiptAmount(receipt.discount!)}',
                valueColor: context.appIncome,
              ),
            if (hasTax)
              _buildKvRow(
                context,
                context.tr('ocr_tax'),
                receipt.formatReceiptAmount(receipt.tax!),
              ),
            if (hasFee)
              _buildKvRow(
                context,
                context.tr('ocr_service_fee'),
                receipt.formatReceiptAmount(receipt.serviceFee!),
              ),
            if (receipt.total > 0)
              _buildKvRow(
                context,
                context.tr('ocr_total'),
                receipt.formatReceiptAmount(receipt.total),
                bold: true,
              ),
            if ((receipt.paymentMethod ?? '').trim().isNotEmpty)
              _buildKvRow(
                context,
                context.tr('ocr_payment_source'),
                receipt.paymentMethod!.trim(),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildKvRow(
    BuildContext context,
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: context.appTextSecondary,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: bold ? 13 : 12,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                color: valueColor ?? context.appTextPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
