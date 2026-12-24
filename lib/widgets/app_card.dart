import 'package:flutter/material.dart';
import '../utils/constants.dart';

/// Thẻ Fintech chuẩn Editorial: bề mặt phẳng sạch, viền hairline 1px tinh tế.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final Color? borderColor;
  final double borderRadius;
  final bool showShadow;
  final List<BoxShadow>? boxShadow;
  final VoidCallback? onTap;

  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.color,
    this.borderColor,
    this.borderRadius = AppColors.radiusCard,
    this.showShadow = false,
    this.boxShadow,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final content = Padding(
      padding: padding ?? const EdgeInsets.all(16),
      child: child,
    );

    final useDarkGlass = context.isDarkMode && color == null;
    final resolvedBorder = borderColor ??
        (context.isDarkMode
            ? Colors.white.withValues(alpha: 0.11)
            : context.appBorder);

    return Container(
      margin: margin ?? EdgeInsets.zero,
      decoration: BoxDecoration(
        color: useDarkGlass ? null : (color ?? context.appCard),
        gradient: useDarkGlass
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF15223D).withValues(alpha: 0.86),
                  const Color(0xFF0C1426).withValues(alpha: 0.92),
                ],
              )
            : null,
        borderRadius: radius,
        border: Border.all(color: resolvedBorder, width: 1),
        boxShadow: (showShadow || context.isDarkMode)
            ? (boxShadow ?? AppColors.cardShadow(context))
            : null,
      ),
      child: onTap == null
          ? content
          : Material(
              type: MaterialType.transparency,
              borderRadius: radius,
              child: InkWell(
                onTap: onTap,
                borderRadius: radius,
                child: content,
              ),
            ),
    );
  }
}
