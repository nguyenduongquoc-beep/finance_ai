import 'package:flutter/material.dart';

/// ============================================================
/// APP CONSTANTS & DESIGN SYSTEM TOKENS
/// Hỗ trợ song song Light Mode Editorial (#F6F6F4) cho Admin Web
/// và Luxury Dark-Mode Fintech Glassmorphism (#080D1A) chuẩn UI-UX Pro Max.
/// ============================================================
class AppColors {
  // Màu nhấn chính (Light Mode: Deep Petrol) — giữ tương phản cao trên nền sáng.
  static const Color primary = Color(0xFF0E3A43);
  static const Color primaryLight = Color(0xFF155360);
  static const Color primaryAccent = Color(0xFF0E3A43);
  static const Color secondary = Color(0xFF5A7684);

  // Bề mặt Hero Card & Aurora Dark Mode
  static const Color heroStart = Color(0xFF0A3649);
  static const Color heroMid = Color(0xFF0D2542);
  static const Color heroEnd = Color(0xFF221849);
  static const Color auroraMint = Color(0xFF10B981);
  static const Color heroCoral = Color(0xFFFF6B6B);

  // Neon Luminous Accents cho Luxury Dark Mode Fintech (WCAG AA >= 4.5:1)
  static const Color neonCyan = Color(0xFF00E5FF);
  static const Color emeraldGlow = Color(0xFF10B981);
  static const Color emeraldBright = Color(0xFF34D399);
  static const Color coralGlow = Color(0xFFFF5252);
  static const Color coralBright = Color(0xFFFF6B6B);
  static const Color violetGlow = Color(0xFF8B5CF6);
  static const Color violetTextDark = Color(0xFFC4B5FD);
  static const Color goldGlow = Color(0xFFF59E0B);

  // Semantic Light Mode: dịu mắt, đạt chuẩn tương phản WCAG AA trên nền sáng
  static const Color income = Color(0xFF157F58);
  static const Color incomeBackground = Color(0xFFEDF7F2);
  static const Color expense = Color(0xFFB93838);
  static const Color expenseBackground = Color(0xFFFDF2F2);
  static const Color warning = Color(0xFFC2823A);
  static const Color warningBackground = Color(0xFFFBF5EB);
  static const Color info = Color(0xFF0E3A43);
  static const Color infoBackground = Color(0xFFEDF3F5);

  // Điểm nhấn AI
  static const Color aiAccent = Color(0xFF43497A);
  static const Color aiGradientStart = Color(0xFF8B5CF6);
  static const Color aiGradientEnd = Color(0xFF6366F1);
  static const Color aiBackgroundLight = Color(0xFFF4F5FA);
  static const Color aiBorderLight = Color(0xFFDCE0EE);

  // Thang trung tính Warm Paper Canvas & Slate
  static const Color slate50 = Color(0xFFF6F6F4);
  static const Color slate100 = Color(0xFFF1F1EC);
  static const Color slate200 = Color(0xFFE4E5E0);
  static const Color slate300 = Color(0xFFD5D7D0);
  static const Color slate400 = Color(0xFF8C929B);
  static const Color slate500 = Color(0xFF5E6670);
  static const Color slate600 = Color(0xFF3E454D);
  static const Color slate700 = Color(0xFF22304F);
  static const Color slate800 = Color(0xFF10192E);
  static const Color slate900 = Color(0xFF080D1A);

  // Dynamic Theme Colors via BuildContext (Theme.of(context))
  static Color getBackground(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkBackground
        : slate50;
  }

  static Color getCard(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkCard
        : Colors.white;
  }

  static Color getTextPrimary(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkTextPrimary
        : const Color(0xFF14181C);
  }

  static Color getTextSecondary(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkTextSecondary
        : slate500;
  }

  static Color getBorder(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkDivider
        : slate200;
  }

  static Color getInputFill(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkInputFill
        : slate100;
  }

  static Color getAccent(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? neonCyan
        : primary;
  }

  static Color getIncome(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? emeraldBright
        : income;
  }

  static Color getExpense(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? coralBright
        : expense;
  }

  static Color getAiAccent(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? violetGlow
        : aiAccent;
  }

  static Color getAiText(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? violetTextDark
        : aiAccent;
  }

  /// Bóng đổ sang trọng nhẹ cho thẻ kính Dark Mode; Light Mode giữ phẳng hairline.
  static List<BoxShadow> cardShadow(BuildContext context, {Color? tint}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return [
        BoxShadow(
          color: (tint ?? Colors.black).withValues(alpha: tint != null ? 0.22 : 0.34),
          blurRadius: 18,
          spreadRadius: -2,
          offset: const Offset(0, 8),
        ),
      ];
    }
    return const <BoxShadow>[];
  }

  /// Bóng đổ phát sáng dịu nhẹ cho Hero Card Dark Mode; Light Mode giữ phẳng.
  static List<BoxShadow> heroShadow({bool isDark = false}) {
    if (!isDark) return const <BoxShadow>[];
    return [
      BoxShadow(
        color: neonCyan.withValues(alpha: 0.14),
        blurRadius: 28,
        spreadRadius: -4,
        offset: const Offset(0, 12),
      ),
      BoxShadow(
        color: violetGlow.withValues(alpha: 0.14),
        blurRadius: 24,
        spreadRadius: -6,
        offset: const Offset(10, 14),
      ),
    ];
  }

  // Màn Auth & Fixed Light/Dark Themes
  static const Color fixedLightBackground = Color(0xFFF6F6F4);
  static const Color fixedLightCard = Colors.white;
  static const Color fixedLightTextPrimary = Color(0xFF14181C);
  static const Color fixedLightTextSecondary = Color(0xFF5E6670);

  static const Color darkBackground = Color(0xFF080D1A);
  static const Color darkSurface = Color(0xFF0F172A);
  static const Color darkCard = Color(0xFF10192E);
  static const Color darkInputFill = Color(0xFF16223D);
  static const Color accentGreen = Color(0xFF10B981);
  static const Color glowGreen = Color(0xFF34D399);
  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkDivider = Color(0xFF22304F);

  // Màn Báo cáo AI (Hero card)
  static const Color reportDark = Color(0xFF10192E);
  static const Color reportDarkGreenText = Color(0xFF34D399);

  // Bo góc chuẩn toàn app
  static const double radiusHero = 24;
  static const double radiusCard = 18;
  static const double radiusControl = 12;
  static const double radiusChip = 10;
}

/// Extension tiện ích truy xuất màu & theme ngắn gọn trong BuildContext
extension ContextThemeExtension on BuildContext {
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get typography => Theme.of(this).textTheme;

  Color get appBackground => AppColors.getBackground(this);
  Color get appCard => AppColors.getCard(this);
  Color get appTextPrimary => AppColors.getTextPrimary(this);
  Color get appTextSecondary => AppColors.getTextSecondary(this);
  Color get appBorder => AppColors.getBorder(this);
  Color get appInputFill => AppColors.getInputFill(this);
  Color get appAccent => AppColors.getAccent(this);
  Color get appIncome => AppColors.getIncome(this);
  Color get appExpense => AppColors.getExpense(this);
  Color get appAiAccent => AppColors.getAiAccent(this);
  Color get appAiText => AppColors.getAiText(this);
}

class AppStrings {
  static const String appName = 'Finance AI';
  static const String appVersion = '1.0.0+1';
}

/// Danh mục mặc định - Thu
class DefaultIncomeCategories {
  static const List<Map<String, dynamic>> categories = [
    {'name': 'Lương', 'icon': 'work', 'color': 0xFF10B981},
    {'name': 'Thưởng', 'icon': 'card_giftcard', 'color': 0xFFF59E0B},
    {'name': 'Bán hàng', 'icon': 'storefront', 'color': 0xFF3B82F6},
  ];
}

/// Danh mục mặc định - Chi
class DefaultExpenseCategories {
  static const List<Map<String, dynamic>> categories = [
    {
      'name': 'Ăn uống',
      'icon': 'restaurant',
      'color': 0xFFEF4444,
      'isEssential': false,
    },
    {
      'name': 'Mua sắm',
      'icon': 'shopping_bag',
      'color': 0xFFF97316,
      'isEssential': false,
    },
    {
      'name': 'Xăng xe',
      'icon': 'local_gas_station',
      'color': 0xFF84CC16,
      'isEssential': true,
    },
    {
      'name': 'Học tập',
      'icon': 'school',
      'color': 0xFF3B82F6,
      'isEssential': true,
    },
    {
      'name': 'Giải trí',
      'icon': 'movie',
      'color': 0xFF8B5CF6,
      'isEssential': false,
    },
    {
      'name': 'Du lịch',
      'icon': 'flight',
      'color': 0xFF06B6D4,
      'isEssential': false,
    },
    {
      'name': 'Y tế',
      'icon': 'local_hospital',
      'color': 0xFFEC4899,
      'isEssential': true,
    },
  ];
}
