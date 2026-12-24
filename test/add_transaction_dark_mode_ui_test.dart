import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finance_ai_app/l10n/app_localizations.dart';
import 'package:finance_ai_app/models/category_model.dart';
import 'package:finance_ai_app/models/quick_template.dart';
import 'package:finance_ai_app/models/receipt_info.dart';
import 'package:finance_ai_app/models/wallet_model.dart';
import 'package:finance_ai_app/screens/home/add_transaction_screen.dart';
import 'package:finance_ai_app/services/language_controller.dart';
import 'package:finance_ai_app/utils/constants.dart';
import 'package:finance_ai_app/widgets/custom_numpad.dart';
import 'package:finance_ai_app/widgets/quick_template_chip.dart';

Future<void> _pumpDarkApp(
  WidgetTester tester, {
  required String lang,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  required Widget Function(BuildContext context) builder,
  Future<void> Function(List<FlutterErrorDetails> errors)? verify,
}) async {
  await LanguageController.setLanguage(lang);
  await tester.binding.setSurfaceSize(size);

  final errors = <FlutterErrorDetails>[];
  final prevOnError = FlutterError.onError;
  FlutterError.onError = errors.add;

  try {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          locale: Locale(lang),
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: AppColors.darkBackground,
          ),
          supportedLocales: const [Locale('vi'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(builder: builder),
        ),
      ),
    );
    await tester.pumpAndSettle();

    if (verify != null) {
      await verify(errors);
    }

    expect(tester.takeException(), isNull);
    expect(errors, isEmpty, reason: 'Dark mode layout errors: $errors');
  } finally {
    FlutterError.onError = prevOnError;
    await tester.binding.setSurfaceSize(null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LanguageController.loadSavedLanguage();
  });

  final sampleWallets = [
    Wallet(
      walletId: 'w_cash',
      userId: 'u1',
      walletName: 'Tiền mặt',
      balance: 2500000,
      type: 'cash',
      createdAt: DateTime(2026, 1, 1),
    ),
    Wallet(
      walletId: 'w_credit',
      userId: 'u1',
      walletName: 'MB Bank',
      balance: -150000,
      type: 'bank',
      createdAt: DateTime(2026, 1, 1),
    ),
  ];

  final sampleCategories = [
    Category(
      categoryId: 'cat_food',
      userId: 'u1',
      name: 'Ăn uống',
      type: 'expense',
      icon: 'restaurant',
      color: 0xFFE53935,
    ),
    Category(
      categoryId: 'cat_dark_custom',
      userId: 'u1',
      name: 'Học tập',
      type: 'expense',
      icon: 'school',
      color: 0xFF1E3A8A,
    ),
    Category(
      categoryId: 'cat_salary',
      userId: 'u1',
      name: 'Lương',
      type: 'income',
      icon: 'work',
      color: 0xFF43A047,
    ),
  ];

  QuickTemplate makeTemplate(
    String id,
    String title,
    double amount, {
    String type = 'expense',
  }) {
    return QuickTemplate(
      id: id,
      title: title,
      amount: amount,
      type: type,
      walletId: 'w_cash',
      categoryId: 'cat_food',
      note: title,
      location: '',
      date: DateTime(2026, 12, 9),
    );
  }

  group('Add Transaction Dark-Mode Fintech Glassmorphism Verification', () {
    testWidgets(
      'CustomNumpad renders dark surface, Neon Cyan display/confirm with dark ink, and no light-mode fills on 320x560 @ 1.2x',
      (tester) async {
        await _pumpDarkApp(
          tester,
          lang: 'vi',
          size: const Size(320, 560),
          textScale: 1.2,
          builder: (_) => const Scaffold(
            backgroundColor: AppColors.darkBackground,
            body: CustomNumpad(
              initialValue: '150000',
              title: 'Nhập số tiền giao dịch',
            ),
          ),
          verify: (_) async {
            final amountText = tester.widget<Text>(find.text('150.000 ₫'));
            expect(amountText.style?.color, equals(AppColors.neonCyan));

            final confirmBtnFinder = find.byType(ElevatedButton);
            expect(confirmBtnFinder, findsOneWidget);
            final confirmStyle =
                tester.widget<ElevatedButton>(confirmBtnFinder).style!;
            expect(
              confirmStyle.backgroundColor?.resolve({}),
              equals(AppColors.neonCyan),
            );
            expect(
              confirmStyle.foregroundColor?.resolve({}),
              equals(AppColors.darkBackground),
            );

            // Đảm bảo không còn nền sáng #FDF2F2 trên phím C / Backspace
            final lightExpenseMaterials = tester
                .widgetList<Material>(find.byType(Material))
                .where((m) => m.color == AppColors.expenseBackground);
            expect(lightExpenseMaterials, isEmpty);

            final key000 = tester.widget<Text>(find.text('000'));
            expect(key000.style?.color, equals(AppColors.neonCyan));
          },
        );
      },
    );

    testWidgets(
      'QuickTemplatePaginatedBar & delete dialog use luminous dark tokens and dark ink on coral delete CTA',
      (tester) async {
        final templates = [
          makeTemplate('t1', 'Ăn sáng', 35000, type: 'expense'),
          makeTemplate('t2', 'Thưởng nóng', 1500000, type: 'income'),
          makeTemplate('t3', 'Cà phê văn phòng', 45000, type: 'expense'),
          makeTemplate('t4', 'Đổ xăng xe', 80000, type: 'expense'),
          makeTemplate('t5', 'Internet cáp quang', 220000, type: 'expense'),
        ];

        await _pumpDarkApp(
          tester,
          lang: 'vi',
          size: const Size(320, 640),
          textScale: 1.2,
          builder: (_) => Scaffold(
            backgroundColor: AppColors.darkBackground,
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: QuickTemplatePaginatedBar(
                templates: templates,
                onSelect: (_) {},
                onDelete: (_) async {},
              ),
            ),
          ),
          verify: (_) async {
            final expenseAmount = tester.widget<Text>(find.text('35.000 ₫'));
            expect(expenseAmount.style?.color, equals(AppColors.coralBright));

            final incomeAmount = tester.widget<Text>(find.text('1.500.000 ₫'));
            expect(incomeAmount.style?.color, equals(AppColors.emeraldBright));

            final nextBtn = find.byKey(const ValueKey('template_nav_next'));
            expect(nextBtn, findsOneWidget);
            final nextIcon = tester.widget<Icon>(
              find.descendant(of: nextBtn, matching: find.byType(Icon)),
            );
            expect(nextIcon.color, equals(AppColors.neonCyan));

            // Nhấn giữ để kiểm tra AlertDialog dark mode & nút Xóa
            await tester.longPress(find.text('Ăn sáng'));
            await tester.pumpAndSettle();

            final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
            expect(dialog.backgroundColor, equals(AppColors.darkSurface));

            final deleteBtn = tester.widget<ElevatedButton>(
              find.widgetWithText(ElevatedButton, 'Xóa'),
            );
            expect(
              deleteBtn.style?.backgroundColor?.resolve({}),
              equals(AppColors.coralBright),
            );
            expect(
              deleteBtn.style?.foregroundColor?.resolve({}),
              equals(AppColors.darkBackground),
            );

            await tester.tap(find.text('Hủy'));
            await tester.pumpAndSettle();
          },
        );
      },
    );

    testWidgets(
      'AddTransactionScreen (vi) renders Dark Aurora Hero, segmented luminance contrast, AI violet chips, and zero light boxes at 320x640 @ 1.2x',
      (tester) async {
        final ocrReceipt = ReceiptInfo(
          merchant: 'Highlands Coffee',
          total: 2500000,
          date: DateTime(2026, 12, 9),
          paymentMethod: 'MoMo',
          isLocationInferred: true,
          inferredFields: ['Địa chỉ được suy luận từ dòng mờ'],
          items: [
            ReceiptItem(
              description: 'Cà Phê Sữa Đá',
              amount: 2500000,
              isInferred: true,
            ),
          ],
        );

        await _pumpDarkApp(
          tester,
          lang: 'vi',
          size: const Size(320, 640),
          textScale: 1.2,
          builder: (_) => AddTransactionScreen(
            walletsStream: Stream.value(sampleWallets).asBroadcastStream(),
            categoriesStream: Stream.value(sampleCategories).asBroadcastStream(),
            initialOcrReceiptForTest: ocrReceipt,
          ),
          verify: (_) async {
            // Segmented active Expense tab dùng nền coralBright + chữ darkBackground
            final expenseTabText = tester.widget<Text>(find.text('Chi tiêu'));
            expect(expenseTabText.style?.color, equals(AppColors.darkBackground));

            // Hero nút Xóa dùng coralBright không dùng expenseBackground (#FDF2F2)
            final clearBtnText = tester.widget<Text>(find.text('Xóa'));
            expect(clearBtnText.style?.color, equals(AppColors.coralBright));
            final lightBoxFinder = find.byWidgetPredicate((widget) {
              if (widget is Container && widget.decoration is BoxDecoration) {
                final color = (widget.decoration as BoxDecoration).color;
                return color == AppColors.expenseBackground ||
                    color == AppColors.warningBackground;
              }
              return false;
            });
            expect(lightBoxFinder, findsNothing);

            // Cảnh báo ví OCR chưa khớp dùng AppColors.goldGlow
            final noWalletWarn = tester.widget<Text>(
              find.text(
                'Bạn không có loại ví "MoMo" như trên hóa đơn. Vui lòng chọn ví khác.',
              ),
            );
            expect(noWalletWarn.style?.color, equals(AppColors.goldGlow));

            // AI gợi ý danh mục dùng AppColors.violetTextDark
            final aiSuggestText = tester.widget<Text>(
              find.textContaining('AI gợi ý: Ăn uống'),
            );
            expect(aiSuggestText.style?.color, equals(AppColors.violetTextDark));

            // Kiểm tra boost màu danh mục tối khi xổ dropdown
            await tester.ensureVisible(
              find.byType(DropdownButtonFormField<String>).last,
            );
            await tester.tap(find.byType(DropdownButtonFormField<String>).last);
            await tester.pumpAndSettle();
            final boostedIcon = tester.widget<Icon>(
              find.byIcon(Icons.school_outlined).last,
            );
            final hsl = HSLColor.fromColor(boostedIcon.color!);
            expect(hsl.lightness, greaterThanOrEqualTo(0.62));
            await tester.tap(find.text('Học tập').last);
            await tester.pumpAndSettle();

            // Chuyển sang Chuyển tiền kiểm tra tab chữ darkBackground + Neon Cyan
            await tester.ensureVisible(find.text('Chuyển tiền'));
            await tester.tap(find.text('Chuyển tiền'));
            await tester.pumpAndSettle();
            final transferTabText = tester.widget<Text>(
              find.text('Chuyển tiền'),
            );
            expect(transferTabText.style?.color, equals(AppColors.darkBackground));
          },
        );
      },
    );

    testWidgets(
      'AddTransactionScreen (en) renders without overflow at 320x640 @ 1.2x in Dark Mode',
      (tester) async {
        await _pumpDarkApp(
          tester,
          lang: 'en',
          size: const Size(320, 640),
          textScale: 1.2,
          builder: (_) => AddTransactionScreen(
            walletsStream: Stream.value(sampleWallets).asBroadcastStream(),
            categoriesStream: Stream.value(sampleCategories).asBroadcastStream(),
          ),
          verify: (_) async {
            final todayChipText = tester.widget<Text>(find.text('Today'));
            expect(todayChipText.style?.color, equals(AppColors.darkBackground));
          },
        );
      },
    );
  });
}
