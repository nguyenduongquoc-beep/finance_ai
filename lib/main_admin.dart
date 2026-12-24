import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'admin_web/screens/admin_login_screen.dart';
import 'admin_web/screens/admin_web_shell_screen.dart';
import 'admin_web/widgets/admin_governance_widgets.dart';
import 'firebase_options.dart';
import 'l10n/app_localizations.dart';
import 'services/language_controller.dart';

/// ============================================================================
/// ENTRYPOINT DÀNH RIÊNG CHO TRANG QUẢN TRỊ WEB (ADMIN WEB PORTAL)
/// Chạy thử nghiệm với Firebase Emulators cục bộ (Auth + Firestore + Functions):
///   flutter run -d chrome -t lib/main_admin.dart --web-port=5050 --dart-define=USE_FIREBASE_EMULATOR=true
/// Chạy trỏ vào Staging Cloud Functions URL tùy chỉnh:
///   flutter run -d chrome -t lib/main_admin.dart --dart-define=CLOUD_FUNCTIONS_BASE_URL=https://us-central1-<staging-id>.cloudfunctions.net
/// Build bản Web Production:
///   flutter build web -t lib/main_admin.dart
/// ============================================================================
Future<void> configureAdminFirebaseEmulatorsIfEnabled() async {
  const useFirebaseEmulator = bool.fromEnvironment(
    'USE_FIREBASE_EMULATOR',
    defaultValue: false,
  );
  if (!useFirebaseEmulator) return;

  const emulatorHost = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '127.0.0.1',
  );
  const authPort = int.fromEnvironment(
    'AUTH_EMULATOR_PORT',
    defaultValue: 9099,
  );
  const firestorePort = int.fromEnvironment(
    'FIRESTORE_EMULATOR_PORT',
    defaultValue: 8080,
  );

  await FirebaseAuth.instance.useAuthEmulator(emulatorHost, authPort);
  FirebaseFirestore.instance.useFirestoreEmulator(
    emulatorHost,
    firestorePort,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await configureAdminFirebaseEmulatorsIfEnabled();
  await initializeDateFormatting('vi_VN', null);
  await initializeDateFormatting('en_US', null);
  await LanguageController.loadSavedLanguage();
  runApp(const FinanceAiAdminWebApp());
}

class FinanceAiAdminWebApp extends StatelessWidget {
  const FinanceAiAdminWebApp({super.key});

  static ThemeData _buildAdminWebTheme() {
    const background = AdminColors.canvasBackground;
    const surface = Colors.white;
    const border = AdminColors.cardBorder;
    const textPrimary = AdminColors.inkPrimary;
    const textSecondary = AdminColors.inkSecondary;
    const accent = AdminColors.blue;

    final scheme = const ColorScheme.light().copyWith(
      primary: accent,
      onPrimary: Colors.white,
      secondary: AdminColors.indigo,
      onSecondary: Colors.white,
      error: AdminColors.crimson,
      surface: background,
      onSurface: textPrimary,
      outline: border,
      outlineVariant: border,
    );

    final baseText = GoogleFonts.interTextTheme(ThemeData.light().textTheme)
        .apply(bodyColor: textPrimary, displayColor: textPrimary);

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(11),
    );
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      textTheme: baseText,
      scaffoldBackgroundColor: background,
      dividerColor: border,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AdminColors.subtleSurface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: GoogleFonts.inter(color: AdminColors.inkMuted, fontSize: 13.5),
        labelStyle: GoogleFonts.inter(color: textSecondary, fontSize: 13.5),
        border: inputBorder(border),
        enabledBorder: inputBorder(border),
        focusedBorder: inputBorder(accent, 1.5),
        errorBorder: inputBorder(AdminColors.crimson),
        focusedErrorBorder: inputBorder(AdminColors.crimson, 1.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          shape: controlShape,
          textStyle: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: surface,
          foregroundColor: textPrimary,
          side: const BorderSide(color: border, width: 1),
          shape: controlShape,
          textStyle: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = FirebaseAuth.instance.currentUser != null;

    return MaterialApp(
      title: 'Finance AI — Cổng Quản trị Hệ thống (Admin Web)',
      debugShowCheckedModeBanner: false,
      theme: _buildAdminWebTheme(),
      supportedLocales: LanguageController.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: hasSession
          ? const AdminWebShellScreen()
          : const AdminLoginScreen(),
    );
  }
}
