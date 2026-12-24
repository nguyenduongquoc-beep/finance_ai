import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../l10n/app_localizations.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';

/// Biểu đồ cột: Thu / Chi theo tháng (tối giản kiểu kiến trúc, có trục mốc tham chiếu)
class IncomeExpenseBarChart extends StatelessWidget {
  final List<double> incomeByMonth;
  final List<double> expenseByMonth;
  final List<String> monthLabels;
  final int selectedIndex;
  final void Function(int monthIndex) onMonthTap;

  const IncomeExpenseBarChart({
    super.key,
    required this.incomeByMonth,
    required this.expenseByMonth,
    required this.monthLabels,
    required this.selectedIndex,
    required this.onMonthTap,
  });

  double _niceChartMax(double maxVal) {
    if (maxVal <= 0) return 1.0;
    final raw = maxVal * 1.18;
    if (raw <= 1) return 1.0;
    if (raw <= 5) return (raw / 2).ceil() * 2.0;
    if (raw <= 20) return (raw / 5).ceil() * 5.0;
    if (raw <= 100) return (raw / 10).ceil() * 10.0;
    return (raw / 50).ceil() * 50.0;
  }

  String _formatAxisLabel(BuildContext context, double millionValue) {
    if (millionValue <= 0.001) return '0';
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    if (millionValue >= 1000) {
      final b = millionValue / 1000;
      final label = b == b.roundToDouble()
          ? b.toStringAsFixed(0)
          : b.toStringAsFixed(1);
      return isEn ? '${label}B' : '${label}tỷ';
    }
    if (millionValue >= 1) {
      final label = millionValue == millionValue.roundToDouble()
          ? millionValue.toStringAsFixed(0)
          : millionValue.toStringAsFixed(1);
      return isEn ? '${label}M' : '${label}tr';
    }
    return '${(millionValue * 1000).round()}k';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final maxVal = [...incomeByMonth, ...expenseByMonth]
        .fold<double>(0, (a, b) => a > b ? a : b);
    final hasAnyData = maxVal > 0;
    final chartMaxY = hasAnyData ? _niceChartMax(maxVal) : 1.0;
    final interval = chartMaxY / 2;
    final baseIncome = isDark ? AppColors.neonCyan : AppColors.income;
    final baseExpense = isDark ? AppColors.coralGlow : AppColors.expense;

    return SizedBox(
      height: 208,
      child: BarChart(
        BarChartData(
          maxY: chartMaxY,
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          barTouchData: BarTouchData(
            enabled: true,
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (group) =>
                  isDark ? const Color(0xFF16223D) : AppColors.slate900,
              tooltipBorder: isDark
                  ? BorderSide(
                      color: AppColors.neonCyan.withValues(alpha: 0.35),
                      width: 1,
                    )
                  : BorderSide.none,
              tooltipRoundedRadius: 10,
              tooltipMargin: 8,
              tooltipPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final isIncome = rodIndex == 0;
                final rawValue =
                    (isIncome ? incomeByMonth : expenseByMonth)[groupIndex] *
                        1e6;
                return BarTooltipItem(
                  '${isIncome ? context.tr('chart_income_prefix') : context.tr('chart_expense_prefix')}${AppFormatters.compactCurrency(rawValue, unit: '₫')}',
                  TextStyle(
                    color: isDark
                        ? (isIncome
                            ? AppColors.neonCyan
                            : AppColors.coralBright)
                        : Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                );
              },
            ),
            touchCallback: (event, response) {
              if (event is FlTapUpEvent && response?.spot != null) {
                onMonthTap(response!.spot!.touchedBarGroupIndex);
              }
            },
          ),
          barGroups: List.generate(monthLabels.length, (i) {
            final isSelected = i == selectedIndex;
            final incVal = incomeByMonth[i];
            final expVal = expenseByMonth[i];

            return BarChartGroupData(
              x: i,
              barsSpace: 4.5,
              barRods: [
                BarChartRodData(
                  toY: incVal > 0 ? incVal : (hasAnyData ? 0 : 0.04),
                  color: isDark
                      ? null
                      : (isSelected
                          ? baseIncome
                          : baseIncome.withValues(
                              alpha: hasAnyData ? 0.36 : 0.14)),
                  gradient: isDark
                      ? LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: isSelected
                              ? const [AppColors.neonCyan, Color(0xFF0891B2)]
                              : [
                                  AppColors.neonCyan.withValues(
                                      alpha: hasAnyData ? 0.48 : 0.16),
                                  const Color(0xFF0891B2).withValues(
                                      alpha: hasAnyData ? 0.28 : 0.10),
                                ],
                        )
                      : null,
                  width: 10,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(5),
                    bottom: Radius.zero,
                  ),
                  borderSide: BorderSide.none,
                ),
                BarChartRodData(
                  toY: expVal > 0 ? expVal : (hasAnyData ? 0 : 0.04),
                  color: isDark
                      ? null
                      : (isSelected
                          ? baseExpense
                          : baseExpense.withValues(
                              alpha: hasAnyData ? 0.34 : 0.14)),
                  gradient: isDark
                      ? LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: isSelected
                              ? const [
                                  AppColors.coralBright,
                                  Color(0xFFDC2626)
                                ]
                              : [
                                  AppColors.coralBright.withValues(
                                      alpha: hasAnyData ? 0.44 : 0.14),
                                  const Color(0xFFDC2626).withValues(
                                      alpha: hasAnyData ? 0.24 : 0.08),
                                ],
                        )
                      : null,
                  width: 10,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(5),
                    bottom: Radius.zero,
                  ),
                  borderSide: BorderSide.none,
                ),
              ],
            );
          }),
          titlesData: FlTitlesData(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 32,
                getTitlesWidget: (value, meta) {
                  final i = value.toInt();
                  if (i < 0 || i >= monthLabels.length) return const SizedBox();
                  final isSelected = i == selectedIndex;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: GestureDetector(
                      onTap: () => onMonthTap(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: EdgeInsets.symmetric(
                          horizontal: isSelected ? 8 : 3,
                          vertical: 2.5,
                        ),
                        decoration: isSelected
                            ? BoxDecoration(
                                color: isDark
                                    ? AppColors.neonCyan.withValues(alpha: 0.15)
                                    : context.appInputFill,
                                borderRadius: BorderRadius.circular(7),
                                border: isDark
                                    ? Border.all(
                                        color: AppColors.neonCyan
                                            .withValues(alpha: 0.45),
                                        width: 1,
                                      )
                                    : null,
                              )
                            : null,
                        child: Text(
                          monthLabels[i],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected
                                ? (isDark
                                    ? AppColors.neonCyan
                                    : context.appTextPrimary)
                                : context.appTextSecondary,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: hasAnyData,
                reservedSize: 36,
                interval: interval,
                getTitlesWidget: (value, meta) {
                  if (value > chartMaxY + 0.01) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      _formatAxisLabel(context, value),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: context.appTextSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  );
                },
              ),
            ),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            drawHorizontalLine: true,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (value) => FlLine(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : AppColors.slate200,
              strokeWidth: 0.85,
              dashArray: value <= 0.001 ? null : const [3, 3],
            ),
          ),
          borderData: FlBorderData(show: false),
        ),
      ),
    );
  }
}

/// Biểu đồ Donut: Tỷ lệ chi tiêu / thu nhập theo danh mục với vòng tròn nét mảnh tinh tế
class CategoryPieChart extends StatelessWidget {
  final Map<String, double> categoryTotals;
  final List<Color> colors;
  final Map<String, Color>? colorMap;
  final String? centerLabel;
  final String? centerValue;
  final bool showCompactAmounts;

  const CategoryPieChart({
    super.key,
    required this.categoryTotals,
    required this.colors,
    this.colorMap,
    this.centerLabel,
    this.centerValue,
    this.showCompactAmounts = false,
  });

  Color _sliceColor(int index, String categoryName) {
    return colorMap?[categoryName] ?? colors[index % colors.length];
  }

  String _compactShortAmount(BuildContext context, double amount) {
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    if (amount >= 1e9) {
      return AppFormatters.compactNumber(amount) + (isEn ? 'B' : 'tỷ');
    }
    if (amount >= 1e6) {
      final m = amount / 1e6;
      final s = m >= 100
          ? m.toStringAsFixed(0)
          : m.toStringAsFixed(m >= 10 ? 1 : 2);
      final clean = isEn ? s : s.replaceAll('.', ',');
      return isEn ? '${clean}M' : '${clean}tr';
    }
    if (amount >= 1000) {
      return '${(amount / 1000).round()}k';
    }
    return AppFormatters.number(amount);
  }

  @override
  Widget build(BuildContext context) {
    final total = categoryTotals.values.fold<double>(0, (a, b) => a + b);
    final entries = categoryTotals.entries.toList();

    entries.sort((a, b) => b.value.compareTo(a.value));

    final List<int> percentages = List.filled(entries.length, 0);
    if (total > 0) {
      final List<double> rawPercentages =
          entries.map((e) => (e.value / total) * 100).toList();
      final List<int> floors = rawPercentages.map((p) => p.floor()).toList();
      final List<double> remainders =
          List.generate(entries.length, (i) => rawPercentages[i] - floors[i]);

      final int sumFloors = floors.fold<int>(0, (a, b) => a + b);
      final int difference = 100 - sumFloors;

      final List<int> indices = List.generate(entries.length, (i) => i);
      indices.sort((a, b) {
        final cmp = remainders[b].compareTo(remainders[a]);
        if (cmp != 0) return cmp;
        return entries[b].value.compareTo(entries[a].value);
      });

      for (int i = 0; i < difference; i++) {
        if (i < indices.length) {
          floors[indices[i]] += 1;
        }
      }

      for (int i = 0; i < entries.length; i++) {
        percentages[i] = floors[i];
      }
    }

    final List<DonutDisplaySlice> slices = [];
    for (int i = 0; i < entries.length; i++) {
      final val = entries[i].value;
      if (val.isFinite && val > 0) {
        slices.add(
          DonutDisplaySlice(
            value: val,
            color: _sliceColor(i, entries[i].key),
            percentage: percentages[i],
          ),
        );
      }
    }

    return SizedBox(
      height: 184,
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CustomPaint(
                    painter: _DonutRingPainter(
                      slices: resolveVisibleDonutSlices(slices),
                      emptyRingColor: context.isDarkMode
                          ? AppColors.slate700
                          : AppColors.slate200,
                      centerSpaceRadius: 42,
                      ringWidth: 19,
                      gapWidth: 3.0,
                      enableGlow: context.isDarkMode,
                    ),
                  ),
                ),
                SizedBox(
                  width: 72,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          centerValue ?? '100%',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.appTextPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          centerLabel ?? context.tr('chart_total_center'),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: context.appTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final canInlineAmount =
                    !showCompactAmounts || constraints.maxWidth >= 160;
                return Center(
                  child: ListView.builder(
                    shrinkWrap: true,
                    physics: const BouncingScrollPhysics(),
                    itemCount: entries.length,
                    itemBuilder: (context, i) {
                      final percent = percentages[i];
                      final shortAmount =
                          _compactShortAmount(context, entries[i].value);
                      final inlineText =
                          showCompactAmounts ? '$shortAmount · $percent%' : '$percent%';

                      if (!canInlineAmount) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: _sliceColor(i, entries[i].key),
                                  borderRadius: BorderRadius.circular(2.5),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      entries[i].key,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: context.appTextPrimary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      shortAmount,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: context.appTextSecondary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures()
                                        ],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '$percent%',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: context.appTextPrimary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.5),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: _sliceColor(i, entries[i].key),
                                borderRadius: BorderRadius.circular(2.5),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                entries[i].key,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: context.appTextPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: constraints.maxWidth * 0.50,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  inlineText,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: context.appTextPrimary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Dữ liệu từng phần hiển thị trên vòng Donut (được kiểm thử độc lập).
@visibleForTesting
class DonutDisplaySlice {
  final double value;
  final Color color;
  final int percentage;

  const DonutDisplaySlice({
    required this.value,
    required this.color,
    required this.percentage,
  });
}

/// Lọc nhiễu dưới ngưỡng hiển thị (< 0.3% và làm tròn 0%) khi tổng phần nhiễu < 2%,
/// giúp các trường hợp chênh lệch cực lớn (ví dụ 10.000 tỷ vs vài chục nghìn)
/// vẽ thành vòng tròn 100% trọn vẹn thay vì bị suy biến hình học.
@visibleForTesting
List<DonutDisplaySlice> resolveVisibleDonutSlices(
  List<DonutDisplaySlice> slices,
) {
  final valid = slices.where((s) => s.value.isFinite && s.value > 0).toList();
  if (valid.length <= 1) return valid;

  final total = valid.fold<double>(0, (sum, s) => sum + s.value);
  if (total <= 0) return const [];

  final meaningful = <DonutDisplaySlice>[];
  double microSum = 0;

  for (final slice in valid) {
    final share = slice.value / total;
    if (slice.percentage == 0 && share < 0.003) {
      microSum += slice.value;
    } else {
      meaningful.add(slice);
    }
  }

  if (meaningful.isNotEmpty && (microSum / total) < 0.02) {
    return meaningful;
  }
  return valid;
}

/// CustomPainter vẽ vòng Donut bằng `drawCircle` / `drawArc` chuẩn xác,
/// tránh lỗi `Path.combine` làm biến mất biểu đồ trên Flutter Web/Skia khi tỷ lệ lệch lớn.
class _DonutRingPainter extends CustomPainter {
  final List<DonutDisplaySlice> slices;
  final Color emptyRingColor;
  final double centerSpaceRadius;
  final double ringWidth;
  final double gapWidth;
  final bool enableGlow;

  const _DonutRingPainter({
    required this.slices,
    required this.emptyRingColor,
    required this.centerSpaceRadius,
    required this.ringWidth,
    required this.gapWidth,
    this.enableGlow = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final maxOuterRadius = (math.min(size.width, size.height) / 2) - 2.0;
    if (maxOuterRadius <= 0) return;

    final targetOuterRadius = centerSpaceRadius + ringWidth;
    final scale = maxOuterRadius < targetOuterRadius
        ? maxOuterRadius / targetOuterRadius
        : 1.0;

    final effectiveRingWidth = ringWidth * scale;
    final effectiveInnerRadius = centerSpaceRadius * scale;
    final midRadius = effectiveInnerRadius + effectiveRingWidth / 2;
    if (midRadius <= 0 || effectiveRingWidth <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);

    if (slices.isEmpty) {
      final emptyPaint = Paint()
        ..color = emptyRingColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = effectiveRingWidth;
      canvas.drawCircle(center, midRadius, emptyPaint);
      return;
    }

    final total = slices.fold<double>(0, (sum, s) => sum + s.value);
    if (total <= 0) {
      final emptyPaint = Paint()
        ..color = emptyRingColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = effectiveRingWidth;
      canvas.drawCircle(center, midRadius, emptyPaint);
      return;
    }

    if (slices.length == 1) {
      if (enableGlow) {
        final haloPaint = Paint()
          ..color = slices.first.color.withValues(alpha: 0.34)
          ..style = PaintingStyle.stroke
          ..strokeWidth = effectiveRingWidth + 2.5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
        canvas.drawCircle(center, midRadius, haloPaint);
      }
      final singlePaint = Paint()
        ..color = slices.first.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = effectiveRingWidth;
      canvas.drawCircle(center, midRadius, singlePaint);
      return;
    }

    final rect = Rect.fromCircle(center: center, radius: midRadius);
    final targetGapAngle = (gapWidth * scale) / midRadius;
    var startAngle = -math.pi / 2;

    for (final slice in slices) {
      final rawSweep = 2 * math.pi * (slice.value / total);
      final halfGap = math.min(targetGapAngle / 2, rawSweep * 0.25);
      final visibleSweep = rawSweep - (halfGap * 2);
      if (visibleSweep > 0.0001) {
        if (enableGlow) {
          final haloPaint = Paint()
            ..color = slice.color.withValues(alpha: 0.32)
            ..style = PaintingStyle.stroke
            ..strokeWidth = effectiveRingWidth + 2
            ..strokeCap = StrokeCap.butt
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
          canvas.drawArc(
            rect,
            startAngle + halfGap,
            visibleSweep,
            false,
            haloPaint,
          );
        }
        final slicePaint = Paint()
          ..color = slice.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = effectiveRingWidth
          ..strokeCap = StrokeCap.butt;
        canvas.drawArc(
          rect,
          startAngle + halfGap,
          visibleSweep,
          false,
          slicePaint,
        );
      }
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutRingPainter oldDelegate) {
    if (oldDelegate.emptyRingColor != emptyRingColor ||
        oldDelegate.centerSpaceRadius != centerSpaceRadius ||
        oldDelegate.ringWidth != ringWidth ||
        oldDelegate.gapWidth != gapWidth ||
        oldDelegate.enableGlow != enableGlow ||
        oldDelegate.slices.length != slices.length) {
      return true;
    }
    for (int i = 0; i < slices.length; i++) {
      if (oldDelegate.slices[i].value != slices[i].value ||
          oldDelegate.slices[i].color != slices[i].color ||
          oldDelegate.slices[i].percentage != slices[i].percentage) {
        return true;
      }
    }
    return false;
  }
}
