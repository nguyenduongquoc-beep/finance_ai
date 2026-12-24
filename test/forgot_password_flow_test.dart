import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finance_ai_app/screens/auth/forgot_password_screen.dart';
import 'package:finance_ai_app/services/language_controller.dart';
import 'package:finance_ai_app/utils/constants.dart';
import 'package:finance_ai_app/widgets/app_card.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('ForgotPasswordScreen Firebase Auth Reset Flow Tests', () {
    setUp(() async {
      await LanguageController.setLanguage('vi');
    });

    testWidgets('1. Từ chối email rỗng và email sai định dạng', (tester) async {
      bool sendCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            onSendResetEmail: (_) async {
              sendCalled = true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();
      expect(sendCalled, isFalse);

      await tester.enterText(find.byType(TextFormField), 'invalid-email');
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();
      expect(sendCalled, isFalse);
    });

    testWidgets('2. Gửi liên kết đặt lại mật khẩu thành công với email hợp lệ',
        (tester) async {
      String? sentEmail;

      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            initialEmail: 'user@financeai.vn',
            onSendResetEmail: (email) async {
              sentEmail = email;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('user@financeai.vn'), findsOneWidget);

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(sentEmail, equals('user@financeai.vn'));
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    });

    testWidgets(
        '3. Chấp nhận email có dấu + và tên miền dài hơn 4 ký tự (VD: test+tag@my.finance)',
        (tester) async {
      String? sentEmail;

      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            onSendResetEmail: (email) async {
              sentEmail = email;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byType(TextFormField), 'test+tag@my.finance');
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(sentEmail, equals('test+tag@my.finance'));
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    });

    test('4. Regex email chấp nhận biến thể hợp lệ và chặn định dạng sai', () {
      final regex = ForgotPasswordScreen.emailValidationRegex;

      expect(regex.hasMatch('test+tag@my.finance'), isTrue);
      expect(regex.hasMatch('first.last+promo@sub.company'), isTrue);
      expect(regex.hasMatch('user@financeai.vn'), isTrue);

      expect(regex.hasMatch('invalid-email'), isFalse);
      expect(regex.hasMatch('user@domain'), isFalse);
      expect(regex.hasMatch('user@domain.c'), isFalse);
      expect(regex.hasMatch('user@.com'), isFalse);
      expect(regex.hasMatch('user@domain..com'), isFalse);
      expect(regex.hasMatch('user name@gmail.com'), isFalse);
    });

    testWidgets(
        '5. Dark Mode đạt chuẩn tương phản WCAG AA (>=4.5:1) và không dùng nền sáng cứng',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1366, 768));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: AppColors.darkBackground,
          ),
          home: ForgotPasswordScreen(
            initialEmail: 'user@financeai.vn',
            onSendResetEmail: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Hero mail icon phải dùng Neon Cyan sáng rõ trên nền tối
      final heroIcon = tester.widget<Icon>(
        find.byIcon(Icons.mark_email_read_outlined),
      );
      expect(heroIcon.color, equals(AppColors.neonCyan));
      expect(
        _contrastRatio(heroIcon.color!, AppColors.darkBackground),
        greaterThanOrEqualTo(7.0),
      );

      // 2. Hộp ghi chú Spam dùng nền tối & chữ tương phản cao (>= 7:1)
      final tipContainer = tester.widget<Container>(
        find.byKey(const ValueKey('forgot_pw_spam_tip_box')),
      );
      final tipBg = (tipContainer.decoration as BoxDecoration).color!;
      expect(tipBg, isNot(equals(AppColors.slate100)));

      final infoIcon = tester.widget<Icon>(
        find.byIcon(Icons.info_outline_rounded),
      );
      expect(infoIcon.color, equals(AppColors.neonCyan));

      final tipText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('forgot_pw_spam_tip_box')),
          matching: find.byType(Text),
        ),
      );
      expect(
        _contrastRatio(tipText.style!.color!, tipBg),
        greaterThanOrEqualTo(7.0),
      );

      // 3. Nút "Quay lại đăng nhập" rõ nét cả icon lẫn chữ (Neon Cyan)
      final backText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('forgot_pw_back_login_btn')),
          matching: find.byType(Text),
        ),
      );
      expect(backText.style!.color, equals(AppColors.neonCyan));
      expect(
        _contrastRatio(backText.style!.color!, AppColors.darkBackground),
        greaterThanOrEqualTo(7.0),
      );

      // 4. Bố cục Desktop giới hạn độ rộng thẻ form tối đa 460px
      final cardSize = tester.getSize(find.byType(AppCard));
      expect(cardSize.width, lessThanOrEqualTo(460.0));

      // 5. Banner gửi thành công dùng Emerald Bright trong Dark Mode
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();
      final sentIcon = tester.widget<Icon>(
        find.byIcon(Icons.check_circle_outline_rounded),
      );
      expect(sentIcon.color, equals(AppColors.emeraldBright));
    });

    testWidgets('6. Light Mode giữ nguyên tương phản chuẩn WCAG AA (>=4.5:1)',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          themeMode: ThemeMode.light,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: AppColors.slate50,
          ),
          home: ForgotPasswordScreen(
            onSendResetEmail: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tipContainer = tester.widget<Container>(
        find.byKey(const ValueKey('forgot_pw_spam_tip_box')),
      );
      final tipBg = (tipContainer.decoration as BoxDecoration).color!;
      final tipText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('forgot_pw_spam_tip_box')),
          matching: find.byType(Text),
        ),
      );
      expect(
        _contrastRatio(tipText.style!.color!, tipBg),
        greaterThanOrEqualTo(4.5),
      );

      final backText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('forgot_pw_back_login_btn')),
          matching: find.byType(Text),
        ),
      );
      expect(backText.style!.color, equals(AppColors.primary));
      expect(
        _contrastRatio(backText.style!.color!, AppColors.slate50),
        greaterThanOrEqualTo(7.0),
      );
    });
  });
}
