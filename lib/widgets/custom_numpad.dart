import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/app_localizations.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';

/// Bottom-sheet bàn phím số tùy chỉnh hiện đại, tối ưu cho nhập tiền tệ fintech.
class CustomNumpad extends StatefulWidget {
  final String initialValue;
  final String? title;

  const CustomNumpad({
    super.key,
    this.initialValue = '',
    this.title,
  });

  @override
  State<CustomNumpad> createState() => _CustomNumpadState();
}

class _CustomNumpadState extends State<CustomNumpad> {
  late String _raw; // Dạng chuỗi chỉ gồm các chữ số

  @override
  void initState() {
    super.initState();
    _raw = AppFormatters.parseCurrencyInput(widget.initialValue)
        .toStringAsFixed(0)
        .replaceAll(RegExp(r'\.0$'), '');
    if (_raw == '0') _raw = '';
  }

  double get _numericValue => double.tryParse(_raw) ?? 0;

  String get _display {
    if (_raw.isEmpty) return '0';
    return AppFormatters.number(_numericValue);
  }

  void _onKey(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (key == 'DEL') {
        if (_raw.isNotEmpty) {
          _raw = _raw.substring(0, _raw.length - 1);
        }
      } else if (key == 'C') {
        _raw = '';
      } else if (key == '000') {
        if (_raw.isNotEmpty) {
          _raw += '000';
        }
      } else if (key == '00') {
        if (_raw.isNotEmpty) {
          _raw += '00';
        }
      } else {
        if (_raw == '0') {
          _raw = key;
        } else {
          _raw += key;
        }
      }
      if (_raw.length > 15) _raw = _raw.substring(0, 15);
    });
  }

  void _addQuickAmount(double amount) {
    HapticFeedback.lightImpact();
    setState(() {
      final current = _numericValue;
      final updated = current + amount;
      _raw = updated.toStringAsFixed(0);
      if (_raw.length > 15) _raw = _raw.substring(0, 15);
    });
  }

  void _confirm() {
    HapticFeedback.mediumImpact();
    final value = _numericValue;
    if (value <= 0) {
      Navigator.of(context).pop<String>(null);
      return;
    }
    Navigator.of(context).pop<String>(AppFormatters.number(value));
  }

  @override
  Widget build(BuildContext context) {
    final value = _numericValue;
    final isDark = context.isDarkMode;
    final accentColor = context.appAccent;
    final expenseColor = context.appExpense;
    final confirmFg = accentColor.computeLuminance() > 0.24
        ? AppColors.darkBackground
        : Colors.white;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : context.appCard,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: isDark
            ? Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              )
            : null,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Thanh kéo drag handle
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.24)
                        : context.appBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // Tiêu đề nếu có
                if (widget.title != null) ...[
                  Text(
                    widget.title!,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.appTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // Khung hiển thị số tiền lớn (Chống tràn viền tự động với FittedBox)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: isDark
                        ? const LinearGradient(
                            colors: [Color(0xFF15223D), Color(0xFF0C1426)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isDark ? null : context.appInputFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? accentColor.withValues(
                              alpha: _raw.isNotEmpty ? 0.55 : 0.25,
                            )
                          : context.appBorder,
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                '$_display ₫',
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  color: accentColor,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ),
                            if (value >= 1e6) ...[
                              const SizedBox(height: 2),
                              Text(
                                '≈ ${AppFormatters.compactCurrency(value)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: context.appTextSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_raw.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: context.tr('numpad_clear_tooltip'),
                          icon: Icon(Icons.cancel_rounded,
                              color: context.appTextSecondary, size: 20),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            setState(() => _raw = '');
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Hàng nút tiền nhanh (+50.000, +100.000, +500.000, +1.000.000, +5.000.000)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _QuickAmountChip(
                        label: '+50.000',
                        onTap: () => _addQuickAmount(50000),
                      ),
                      const SizedBox(width: 6),
                      _QuickAmountChip(
                        label: '+100.000',
                        onTap: () => _addQuickAmount(100000),
                      ),
                      const SizedBox(width: 6),
                      _QuickAmountChip(
                        label: '+500.000',
                        onTap: () => _addQuickAmount(500000),
                      ),
                      const SizedBox(width: 6),
                      _QuickAmountChip(
                        label: '+1.000.000',
                        onTap: () => _addQuickAmount(1000000),
                      ),
                      const SizedBox(width: 6),
                      _QuickAmountChip(
                        label: '+5.000.000',
                        onTap: () => _addQuickAmount(5000000),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Lưới bàn phím số chuyên dụng (Có phím 000, C, DEL)
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 2.2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  children: [
                    ...[
                      '1', '2', '3',
                      '4', '5', '6',
                      '7', '8', '9',
                      'C', '0', '000',
                    ].map((key) => _NumpadKey(
                          label: key,
                          isAction: key == 'C' || key == '000',
                          onTap: () => _onKey(key),
                        )),
                  ],
                ),
                const SizedBox(height: 8),

                // Hàng nút Xóa lùi và Xác nhận
                Row(
                  children: [
                    // Nút xóa lùi (Backspace)
                    SizedBox(
                      width: 68,
                      height: 46,
                      child: Material(
                        color: isDark
                            ? expenseColor.withValues(alpha: 0.18)
                            : AppColors.expenseBackground,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: expenseColor.withValues(
                              alpha: isDark ? 0.45 : 0.25,
                            ),
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _onKey('DEL'),
                          child: Center(
                            child: Icon(Icons.backspace_outlined,
                                color: expenseColor, size: 20),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Nút xác nhận số tiền
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: _confirm,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentColor,
                            foregroundColor: confirmFg,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            value > 0
                                ? context.tr(
                                    'numpad_confirm_amount',
                                    params: {'amount': _display},
                                  )
                                : context.tr('common_confirm'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickAmountChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickAmountChip({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final accentColor = context.appAccent;

    return Material(
      color: isDark ? AppColors.darkInputFill : context.appInputFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isDark
              ? accentColor.withValues(alpha: 0.30)
              : context.appBorder,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? accentColor : context.appTextSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _NumpadKey extends StatelessWidget {
  final String label;
  final bool isAction;
  final VoidCallback onTap;

  const _NumpadKey({
    required this.label,
    required this.onTap,
    this.isAction = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final expenseColor = context.appExpense;
    final accentColor = context.appAccent;

    Color textColor = context.appTextPrimary;
    Color bgColor = isDark ? AppColors.darkInputFill : context.appInputFill;
    Color borderColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : context.appBorder.withValues(alpha: 0.65);

    if (label == 'C') {
      textColor = expenseColor;
      bgColor = isDark
          ? expenseColor.withValues(alpha: 0.18)
          : AppColors.expenseBackground;
      borderColor = expenseColor.withValues(alpha: isDark ? 0.45 : 0.25);
    } else if (label == '000') {
      textColor = accentColor;
      bgColor = isDark
          ? accentColor.withValues(alpha: 0.14)
          : context.appInputFill;
      borderColor = accentColor.withValues(alpha: isDark ? 0.42 : 0.22);
    }

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: label == '000' ? 16 : 18,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
      ),
    );
  }
}
