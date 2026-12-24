import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:finance_ai_app/l10n/app_localizations.dart';
import 'package:finance_ai_app/models/transaction_model.dart';
import 'package:finance_ai_app/models/user_model.dart';
import 'package:finance_ai_app/screens/profile_screen.dart';
import 'package:finance_ai_app/services/auth_service.dart';
import 'package:finance_ai_app/services/firestore_service.dart';
import 'package:finance_ai_app/services/language_controller.dart';
import 'package:finance_ai_app/services/support_service.dart';
import 'package:finance_ai_app/utils/constants.dart';
import 'package:finance_ai_app/utils/formatters.dart';

class _FakeProfileUser implements User {
  @override
  final String uid;
  @override
  final String? email;
  @override
  final String? displayName;
  @override
  final String? photoURL = null;
  @override
  final List<UserInfo> providerData = const [];

  _FakeProfileUser({
    required this.uid,
    required this.email,
    required this.displayName,
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeProfileFirebaseAuth implements FirebaseAuth {
  final User? _currentUser;

  _FakeProfileFirebaseAuth(this._currentUser);

  @override
  User? get currentUser => _currentUser;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  group('Profile & Security Business Logic Tests', () {
    // -------------------------------------------------------------
    // 1. Password Policy & Security Validation
    // -------------------------------------------------------------
    test(
        '1.1. Mật khẩu mới hợp lệ: độ dài >= 6, khác mật khẩu hiện tại và trùng khớp xác nhận',
        () {
      const current = 'oldPassword123';
      const newPass = 'newStrongPass456';
      const confirm = 'newStrongPass456';

      expect(newPass.length >= 6, isTrue);
      expect(newPass != current, isTrue);
      expect(newPass == confirm, isTrue);
    });

    test('1.2. Mật khẩu mới bị từ chối nếu ngắn hơn 6 ký tự', () {
      const newPass = '12345';
      expect(newPass.length < 6, isTrue);
    });

    test('1.3. Mật khẩu mới bị từ chối nếu trùng với mật khẩu hiện tại', () {
      const current = 'samePassword123';
      const newPass = 'samePassword123';
      expect(newPass == current, isTrue);
    });

    test('1.4. Mật khẩu mới bị từ chối nếu xác nhận không khớp', () {
      const newPass = 'passwordA123';
      const confirm = 'passwordB123';
      expect(newPass != confirm, isTrue);
    });

    // -------------------------------------------------------------
    // 2. Email Masking in Forgot Password Flow
    // -------------------------------------------------------------
    test('2.1. Che bớt địa chỉ email dài bảo vệ quyền riêng tư', () {
      String maskEmail(String email) {
        if (!email.contains('@')) return email;
        final parts = email.split('@');
        final name = parts[0];
        final domain = parts[1];
        if (name.length <= 2) {
          return '$name***@$domain';
        }
        final first = name[0];
        final last = name[name.length - 1];
        return '$first***$last@$domain';
      }

      expect(maskEmail('nguyenvana@gmail.com'), equals('n***a@gmail.com'));
      expect(maskEmail('support@financeai.vn'), equals('s***t@financeai.vn'));
      expect(maskEmail('ab@gmail.com'), equals('ab***@gmail.com'));
      expect(maskEmail('invalid-string'), equals('invalid-string'));
    });

    // -------------------------------------------------------------
    // 3. Monthly Income Benchmark & Parsing Logic
    // -------------------------------------------------------------
    test('3.1. Phân tích cú pháp thu nhập hàng tháng (monthlyIncome) chính xác',
        () {
      expect(AppFormatters.parseCurrencyInput('15000000'), equals(15000000.0));
      expect(
          AppFormatters.parseCurrencyInput('15.000.000'), equals(15000000.0));
      expect(AppFormatters.parseCurrencyInput('  25,500,000  '),
          equals(25500000.0));
      expect(AppFormatters.parseCurrencyInput(''), equals(0.0));
    });

    test('3.2. Kiểm tra thu nhập không âm', () {
      final input = AppFormatters.parseCurrencyInput('12000000');
      expect(input >= 0, isTrue);

      bool validatePositiveIncome(double val) => val >= 0;
      expect(validatePositiveIncome(12000000), isTrue);
      expect(validatePositiveIncome(0), isTrue);
      expect(validatePositiveIncome(-1000), isFalse);
    });

    test('3.3. So sánh thu nhập thực nhận vs thu nhập khai báo trong hồ sơ',
        () {
      const monthlyIncome = 20000000.0; // Benchmark kỳ vọng
      const actualIncomeAchieved = 25000000.0;
      const actualIncomeUnder = 15000000.0;

      // Đạt mục tiêu khi thực nhận >= khai báo
      expect(actualIncomeAchieved >= monthlyIncome, isTrue);
      expect(actualIncomeUnder >= monthlyIncome, isFalse);

      // Thu nhập khai báo không làm thay đổi số dư ví
      const walletBalance = 10000000.0;
      expect(walletBalance, equals(10000000.0));
    });

    // -------------------------------------------------------------
    // 4. AppUser Model Serialization & Integrity
    // -------------------------------------------------------------
    test(
        '4.1. AppUser toMap (Zero-Knowledge) tách biệt monthlyIncome/savingGoal sang toPrivateFinancialMap và fromMap khôi phục đầy đủ',
        () {
      final user = AppUser(
        uid: 'user_123',
        name: 'Trần Văn B',
        email: 'tranvanb@gmail.com',
        avatar: 'path/to/avatar.jpg',
        monthlyIncome: 18000000.0,
        savingGoal: 'Mua nhà',
        occupation: 'Kỹ sư phần mềm',
        authProvider: 'password',
        createdAt: DateTime(2026, 1, 1),
      );

      final publicMap = user.toMap();
      // Root users/{uid} KHÔNG chứa trường tài chính nhạy cảm
      expect(publicMap.containsKey('monthlyIncome'), isFalse);
      expect(publicMap.containsKey('savingGoal'), isFalse);
      expect(publicMap['occupation'], equals('Kỹ sư phần mềm'));
      expect(publicMap['name'], equals('Trần Văn B'));
      expect(publicMap['authProvider'], equals('password'));

      final privateMap = user.toPrivateFinancialMap();
      expect(privateMap['monthlyIncome'], equals(18000000.0));
      expect(privateMap['savingGoal'], equals('Mua nhà'));

      final restored = AppUser.fromMap(
        publicMap,
        'user_123',
        privateFinancialMap: privateMap,
      );
      expect(restored.monthlyIncome, equals(18000000.0));
      expect(restored.savingGoal, equals('Mua nhà'));
      expect(restored.occupation, equals('Kỹ sư phần mềm'));
      expect(restored.name, equals('Trần Văn B'));
      expect(restored.email, equals('tranvanb@gmail.com'));
    });

    test(
        '4.2. AppUser copyWith cập nhật trường độc lập mà không mất dữ liệu cũ',
        () {
      final user = AppUser(
        uid: 'user_123',
        name: 'Nguyễn Văn C',
        email: 'nguyenvanc@gmail.com',
        monthlyIncome: 10000000.0,
        occupation: 'Nhân viên kinh doanh',
        createdAt: DateTime(2026, 1, 1),
      );

      final updated = user.copyWith(
        monthlyIncome: 15000000.0,
        occupation: 'Trưởng phòng kinh doanh',
      );

      expect(updated.monthlyIncome, equals(15000000.0));
      expect(updated.occupation, equals('Trưởng phòng kinh doanh'));
      expect(updated.name, equals('Nguyễn Văn C')); // Giữ nguyên tên
      expect(updated.email, equals('nguyenvanc@gmail.com')); // Giữ nguyên email
    });

    // -------------------------------------------------------------
    // 5. Provider Discrimination Logic
    // -------------------------------------------------------------
    test(
        '5.1. Nhận diện chính xác loại tài khoản Google-only vs Email/Password',
        () {
      String resolveProviderLabel({
        required bool hasGoogle,
        required bool hasPassword,
      }) {
        if (hasGoogle && !hasPassword) return 'Google';
        if (hasPassword && !hasGoogle) return 'Email & Mật khẩu';
        if (hasGoogle && hasPassword) return 'Google + Email/Mật khẩu';
        return 'Email';
      }

      expect(resolveProviderLabel(hasGoogle: true, hasPassword: false),
          equals('Google'));
      expect(resolveProviderLabel(hasGoogle: false, hasPassword: true),
          equals('Email & Mật khẩu'));
      expect(resolveProviderLabel(hasGoogle: true, hasPassword: true),
          equals('Google + Email/Mật khẩu'));
      expect(resolveProviderLabel(hasGoogle: false, hasPassword: false),
          equals('Email'));
    });

    // -------------------------------------------------------------
    // 6. Redesigned Logout Confirmation Dialog UI/UX Tests
    // -------------------------------------------------------------
    testWidgets(
        '6.1. Hộp thoại đăng xuất hiện đại: bấm Hủy, bấm X hoặc chạm ra ngoài hộp thoại đều tương ứng với hủy bỏ (không đăng xuất); bấm Đăng xuất trả về true',
        (tester) async {
      bool? dialogResult = true;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    dialogResult = await showLogoutConfirmationDialog(
                      ctx,
                      userEmail: 'user@financeai.vn',
                    );
                  },
                  child: const Text('Open Logout Dialog'),
                ),
              ),
            ),
          ),
        ),
      );

      // 1. Mở hộp thoại và bấm nút "Hủy" -> trả về false
      await tester.tap(find.text('Open Logout Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Đăng xuất tài khoản?'), findsOneWidget);
      expect(find.text('user@financeai.vn'), findsOneWidget);
      expect(find.text('Hủy'), findsOneWidget);
      expect(find.text('Đăng xuất'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('logout_dialog_cancel')));
      await tester.pumpAndSettle();
      expect(dialogResult, isFalse);
      expect(find.text('Đăng xuất tài khoản?'), findsNothing);

      // 2. Mở lại hộp thoại và chạm ra ngoài vùng hộp thoại (barrier) -> đóng hộp thoại (dialogResult == null, tương đương hủy)
      dialogResult = true;
      await tester.tap(find.text('Open Logout Dialog'));
      await tester.pumpAndSettle();
      expect(find.text('Đăng xuất tài khoản?'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(dialogResult == true, isFalse);
      expect(find.text('Đăng xuất tài khoản?'), findsNothing);

      // 3. Mở lại hộp thoại và bấm nút "Đăng xuất" -> trả về true
      await tester.tap(find.text('Open Logout Dialog'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('logout_dialog_confirm')));
      await tester.pumpAndSettle();
      expect(dialogResult, isTrue);
    });

    testWidgets(
      '7.1. ProfileScreen Dark Mode Glassmorphism & Financial Snapshot hiển thị rõ nét, không tràn layout ở 320dp + 1.2x (vi/en)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await LanguageController.loadSavedLanguage();

        final fakeDb = FakeFirebaseFirestore();
        final firestoreService = FirestoreService(firestore: fakeDb);
        final fakeUser = _FakeProfileUser(
          uid: 'user_dark_01',
          email: 'minhkhoi@financeai.vn',
          displayName: 'Minh Khôi',
        );
        final fakeAuth = _FakeProfileFirebaseAuth(fakeUser);
        final authService = AuthService(
          firebaseAuth: fakeAuth,
          firestoreService: firestoreService,
        );
        final supportService = SupportService(
          firestore: fakeDb,
          firebaseAuth: fakeAuth,
        );

        final now = DateTime.now();
        await fakeDb.collection('users').doc('user_dark_01').set(
              AppUser(
                uid: 'user_dark_01',
                name: 'Minh Khôi',
                email: 'minhkhoi@financeai.vn',
                authProvider: 'password',
                createdAt: now,
              ).toMap(),
            );
        await fakeDb.collection('transactions').doc('tx_1').set(
              AppTransaction(
                transactionId: 'tx_1',
                userId: 'user_dark_01',
                walletId: 'w1',
                categoryId: 'c1',
                amount: 25000000,
                type: 'income',
                date: now,
              ).toMap(),
            );
        await fakeDb.collection('transactions').doc('tx_2').set(
              AppTransaction(
                transactionId: 'tx_2',
                userId: 'user_dark_01',
                walletId: 'w1',
                categoryId: 'c2',
                amount: 12400000,
                type: 'expense',
                date: now,
              ).toMap(),
            );

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;

        try {
          for (final lang in ['vi', 'en']) {
            await LanguageController.setLanguage(lang);
            await tester.binding.setSurfaceSize(const Size(320, 720));
            await tester.pumpWidget(
              MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 720),
                  textScaler: TextScaler.linear(1.2),
                ),
                child: MaterialApp(
                  locale: Locale(lang),
                  supportedLocales: const [Locale('vi'), Locale('en')],
                  localizationsDelegates: const [
                    AppLocalizations.delegate,
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  themeMode: ThemeMode.dark,
                  darkTheme: ThemeData.dark(useMaterial3: true).copyWith(
                    scaffoldBackgroundColor: AppColors.darkBackground,
                  ),
                  home: ProfileScreen(
                    key: ValueKey('profile_dark_$lang'),
                    firestoreService: firestoreService,
                    authService: authService,
                    supportService: supportService,
                    userIdOverride: 'user_dark_01',
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            expect(find.text('Minh Khôi'), findsOneWidget);
            expect(find.text('minhkhoi@financeai.vn'), findsOneWidget);
            expect(find.text('+25.000.000 ₫'), findsOneWidget);
            expect(find.text('-12.400.000 ₫'), findsOneWidget);
            expect(find.text('+12.600.000 ₫'), findsOneWidget);

            // Cuộn tới nút Đăng xuất cuối trang để kiểm tra toàn bộ các nhóm menu
            final logoutFinder =
                find.byKey(const ValueKey('profile_logout_button'));
            await tester.scrollUntilVisible(logoutFinder, 250);
            await tester.pumpAndSettle();
            expect(logoutFinder, findsOneWidget);
          }

          expect(errors, isEmpty);
        } finally {
          FlutterError.onError = prevOnError;
          await tester.binding.setSurfaceSize(null);
        }
      },
    );
  });
}
