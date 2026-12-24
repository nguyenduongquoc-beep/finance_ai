import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finance_ai_app/l10n/app_localizations.dart';
import 'package:finance_ai_app/models/category_model.dart';
import 'package:finance_ai_app/models/transaction_model.dart';
import 'package:finance_ai_app/services/language_controller.dart';
import 'package:finance_ai_app/utils/constants.dart';
import 'package:finance_ai_app/widgets/app_card.dart';
import 'package:finance_ai_app/widgets/dashboard_chart.dart';
import 'package:finance_ai_app/widgets/transaction_card.dart';

Future<void> _pumpWithViewport(
  WidgetTester tester, {
  required String lang,
  required Size size,
  required double textScale,
  required Widget Function(BuildContext context) builder,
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
          supportedLocales: const [Locale('vi'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            backgroundColor: AppColors.slate50,
            body: Builder(builder: builder),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(errors, isEmpty);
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

  group('Refined Editorial Fintech UI Verification', () {
    test('AppColors uses refined Editorial tokens and flat light-mode shadows',
        () {
      expect(AppColors.primary, const Color(0xFF0E3A43));
      expect(AppColors.slate50, const Color(0xFFF6F6F4));
      expect(AppColors.aiAccent, const Color(0xFF43497A));
      expect(AppColors.heroShadow(), isEmpty);
    });

    testWidgets(
      'IncomeExpenseBarChart, CategoryPieChart(showCompactAmounts), and unified TransactionCard ledger render cleanly at 320dp x 1.2x',
      (tester) async {
        final now = DateTime.now();
        final lunchTime = DateTime(now.year, now.month, now.day, 12, 15);
        final salaryDay = DateTime(now.year, now.month, 1);

        final foodCat = Category(
          categoryId: 'c_food',
          userId: 'u1',
          name: 'Ăn uống',
          type: 'expense',
          icon: 'restaurant',
          color: 0xFF0E3A43,
        );
        final salaryCat = Category(
          categoryId: 'c_salary',
          userId: 'u1',
          name: 'Lương',
          type: 'income',
          icon: 'work',
          color: 0xFF157F58,
        );

        final tx1 = AppTransaction(
          transactionId: 't1',
          userId: 'u1',
          walletId: 'w1',
          categoryId: 'c_food',
          amount: 65000,
          type: 'expense',
          note: 'Cơm trưa văn phòng',
          date: lunchTime,
        );
        final tx2 = AppTransaction(
          transactionId: 't2',
          userId: 'u1',
          walletId: 'w1',
          categoryId: 'c_salary',
          amount: 25000000,
          type: 'income',
          note: 'Lương tháng 12',
          date: salaryDay,
        );

        for (final lang in ['vi', 'en']) {
          for (final vp in const [
            (size: Size(390, 844), scale: 1.0),
            (size: Size(320, 700), scale: 1.2),
          ]) {
            await _pumpWithViewport(
              tester,
              lang: lang,
              size: vp.size,
              textScale: vp.scale,
              builder: (context) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AppCard(
                    child: IncomeExpenseBarChart(
                      incomeByMonth: const [18, 22, 23, 19, 24, 25],
                      expenseByMonth: const [11, 14, 12, 11.5, 14.2, 12.4],
                      monthLabels: const [
                        'Th7',
                        'Th8',
                        'Th9',
                        'Th10',
                        'Th11',
                        'Th12',
                      ],
                      selectedIndex: 5,
                      onMonthTap: (_) {},
                    ),
                  ),
                  const SizedBox(height: 16),
                  const AppCard(
                    child: CategoryPieChart(
                      categoryTotals: {
                        'Ăn uống': 4712000,
                        'Mua sắm': 2976000,
                        'Di chuyển': 2232000,
                        'Giải trí': 2480000,
                      },
                      colors: [
                        AppColors.primary,
                        AppColors.warning,
                        AppColors.secondary,
                        Color(0xFF8E9491),
                      ],
                      centerLabel: 'Tổng',
                      centerValue: '12,4 tr ₫',
                      showCompactAmounts: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TransactionCard(
                          embedded: true,
                          transaction: tx1,
                          category: foodCat,
                          onTap: () {},
                        ),
                        const Divider(height: 1, indent: 66, endIndent: 16),
                        TransactionCard(
                          embedded: true,
                          transaction: tx2,
                          category: salaryCat,
                          onTap: () {},
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );

            expect(find.text('12,4 tr ₫'), findsOneWidget);
            expect(find.text('Cơm trưa văn phòng'), findsOneWidget);
            expect(find.text('Lương tháng 12'), findsOneWidget);
          }
        }
      },
    );
  });
}
