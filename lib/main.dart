import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'firebase_options.dart';
import 'routes/app_routes.dart';
import 'screens/management/recurring_transaction_screen.dart';
import 'utils/constants.dart';
import 'services/language_controller.dart';
import 'services/local_notification_service.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await initializeDateFormatting('vi_VN', null);
  await initializeDateFormatting('en_US', null);
  await LanguageController.loadSavedLanguage();
  LocalNotificationService.canNavigateToDeepLink = () =>
      FirebaseAuth.instance.currentUser != null &&
      AppRoutes.navigatorKey.currentState != null;
  LocalNotificationService.onOpenRecurringSchedule = (scheduleId) {
    if (RecurringTransactionScreen.focusActiveScheduleIfOpen(scheduleId)) {
      return;
    }
    AppRoutes.navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) =>
            RecurringTransactionScreen(targetScheduleId: scheduleId),
      ),
    );
  };
  await LocalNotificationService().initialize();
  runApp(const FinanceAiApp());
}

class FinanceAiApp extends StatelessWidget {
  const FinanceAiApp({super.key});

  /// Dựng theme từ một bộ token duy nhất để sáng/tối luôn đồng bộ.
  /// Nguyên tắc: phẳng (không elevation), viền hairline, bo góc nhỏ,
  /// một màu nhấn, chữ w400/w500/w600.
  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final background = isDark ? AppColors.darkBackground : AppColors.slate50;
    final surface = isDark ? AppColors.darkCard : Colors.white;
    final border = isDark ? AppColors.darkDivider : AppColors.slate200;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.fixedLightTextPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.fixedLightTextSecondary;
    final accent = isDark ? AppColors.neonCyan : AppColors.primary;
    final onAccent = isDark ? AppColors.darkBackground : Colors.white;

    final scheme = (isDark ? const ColorScheme.dark() : const ColorScheme.light())
        .copyWith(
      primary: accent,
      onPrimary: onAccent,
      secondary: isDark ? AppColors.violetGlow : accent,
      onSecondary: isDark ? Colors.white : onAccent,
      error: isDark ? AppColors.coralGlow : AppColors.expense,
      surface: background,
      onSurface: textPrimary,
      surfaceContainerLowest: background,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest:
          isDark ? AppColors.darkInputFill : AppColors.slate100,
      outline: isDark ? AppColors.slate600 : AppColors.slate300,
      outlineVariant: border,
    );

    final baseText = GoogleFonts.ibmPlexSansTextTheme(
      (isDark ? ThemeData.dark() : ThemeData.light()).textTheme,
    ).apply(bodyColor: textPrimary, displayColor: textPrimary);

    TextStyle plexText({
      required double size,
      FontWeight weight = FontWeight.w500,
      required Color color,
    }) =>
        GoogleFonts.ibmPlexSans(
          fontSize: size,
          fontWeight: weight,
          color: color,
        );

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppColors.radiusControl),
    );
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppColors.radiusControl),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: baseText,
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      splashFactory: InkRipple.splashFactory,
      dividerColor: border,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: plexText(
          size: 17,
          weight: FontWeight.w600,
          color: textPrimary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: plexText(size: 14, weight: FontWeight.w400, color: textSecondary),
        labelStyle: plexText(size: 14, weight: FontWeight.w400, color: textSecondary),
        border: inputBorder(border),
        enabledBorder: inputBorder(border),
        focusedBorder: inputBorder(accent, 1.5),
        errorBorder: inputBorder(AppColors.expense),
        focusedErrorBorder: inputBorder(AppColors.expense, 1.5),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppColors.radiusCard),
          side: BorderSide(color: border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppColors.radiusCard + 4),
          side: BorderSide(color: border, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 20),
          shape: controlShape,
          textStyle: plexText(
            size: 15,
            weight: FontWeight.w600,
            color: onAccent,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          minimumSize: const Size(64, 48),
          shape: controlShape,
          textStyle: plexText(
            size: 15,
            weight: FontWeight.w600,
            color: onAccent,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(64, 48),
          side: BorderSide(color: border, width: 1),
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 20),
          shape: controlShape,
          textStyle: plexText(
            size: 15,
            weight: FontWeight.w600,
            color: textPrimary,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: controlShape,
          textStyle: plexText(
            size: 14,
            weight: FontWeight.w600,
            color: accent,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: accent.withValues(alpha: isDark ? 0.24 : 0.12),
        side: BorderSide(color: border, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppColors.radiusChip),
        ),
        labelStyle: plexText(
          size: 13,
          weight: FontWeight.w500,
          color: textPrimary,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: controlShape,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? onAccent : textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent : border,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: isDark ? AppColors.slate700 : AppColors.slate100,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: accent,
        unselectedItemColor: textSecondary,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LanguageController.currentLocale,
      builder: (context, locale, _) {
        return MaterialApp(
          navigatorKey: AppRoutes.navigatorKey,
          title: AppStrings.appName,
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.dark,
          theme: _buildTheme(Brightness.light),
          darkTheme: _buildTheme(Brightness.dark),
          locale: locale,
          supportedLocales: LanguageController.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          initialRoute: AppRoutes.splash,
          routes: AppRoutes.routes,
        );
      },
    );
  }
}
