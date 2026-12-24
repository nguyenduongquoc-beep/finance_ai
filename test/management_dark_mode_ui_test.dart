import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finance_ai_app/l10n/app_localizations.dart';
import 'package:finance_ai_app/models/budget_model.dart';
import 'package:finance_ai_app/models/category_model.dart';
import 'package:finance_ai_app/models/recurring_transaction_model.dart';
import 'package:finance_ai_app/models/wallet_model.dart';
import 'package:finance_ai_app/screens/management/recurring_transaction_screen.dart';
import 'package:finance_ai_app/services/language_controller.dart';
import 'package:finance_ai_app/utils/constants.dart';
import 'package:finance_ai_app/widgets/app_button.dart';
import 'package:finance_ai_app/widgets/app_empty_state.dart';
import 'package:finance_ai_app/widgets/budget_month_selector.dart';
import 'package:finance_ai_app/widgets/budget_progress_card.dart';
import 'package:finance_ai_app/widgets/stream_error_widget.dart';
import 'package:finance_ai_app/widgets/wallet_card.dart';

Future<void> _pumpDarkApp(
  WidgetTester tester, {
  required String lang,
  Size size = const Size(390, 844),
  double textScale = 1.0,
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
          home: Scaffold(
            backgroundColor: AppColors.darkBackground,
            body: Builder(builder: builder),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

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

  group('Management UI Dark Mode Contrast & Glassmorphism Verification', () {
    testWidgets(
      'AppButton & AppOutlinedButton use high-contrast Neon Cyan & Obsidian Ink in Dark Mode',
      (tester) async {
        await _pumpDarkApp(
          tester,
          lang: 'vi',
          builder: (context) => Column(
            children: [
              AppButton(
                text: 'Lưu thay đổi',
                icon: Icons.check_rounded,
                onPressed: () {},
              ),
              const SizedBox(height: 12),
              AppButton(
                text: 'Rút tiền',
                backgroundColor: context.appExpense,
                onPressed: () {},
              ),
              const SizedBox(height: 12),
              AppOutlinedButton(
                text: 'Hủy',
                onPressed: () {},
              ),
            ],
          ),
        );

        final elevatedButtons = tester.widgetList<ElevatedButton>(
          find.byType(ElevatedButton),
        ).toList();
        expect(elevatedButtons.length, 2);

        final primaryStyle = elevatedButtons[0].style!;
        expect(
          primaryStyle.backgroundColor?.resolve({}),
          equals(AppColors.neonCyan),
        );
        expect(
          primaryStyle.foregroundColor?.resolve({}),
          equals(AppColors.darkBackground),
        );

        final expenseStyle = elevatedButtons[1].style!;
        expect(
          expenseStyle.backgroundColor?.resolve({}),
          equals(AppColors.coralBright),
        );
        expect(
          expenseStyle.foregroundColor?.resolve({}),
          equals(AppColors.darkBackground),
        );

        final outlined = tester.widget<OutlinedButton>(
          find.byType(OutlinedButton),
        );
        expect(
          outlined.style?.foregroundColor?.resolve({}),
          equals(AppColors.darkTextPrimary),
        );
      },
    );

    testWidgets(
      'AppEmptyState, BudgetMonthSelector & StreamErrorWidget apply bright Neon Cyan & Dark tokens',
      (tester) async {
        final now = DateTime.now();
        await _pumpDarkApp(
          tester,
          lang: 'vi',
          builder: (context) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              BudgetMonthSelector(
                month: DateTime(now.year, now.month, 1),
                onTap: () {},
                onPrevious: () {},
                onNext: () {},
              ),
              const SizedBox(height: 16),
              AppEmptyState(
                icon: Icons.savings_outlined,
                title: 'Chưa có mục tiêu',
                subtitle: 'Hãy tạo mục tiêu tiết kiệm đầu tiên.',
                actionText: 'Tạo mục tiêu',
                onAction: () {},
              ),
              const SizedBox(height: 16),
              StreamErrorWidget(
                error: 'Không thể tải dữ liệu',
                onRetry: () {},
              ),
            ],
          ),
        );

        final calendarIcon = tester.widget<Icon>(
          find.byIcon(Icons.calendar_month_rounded),
        );
        expect(calendarIcon.color, equals(AppColors.neonCyan));

        final emptyIcon = tester.widget<Icon>(
          find.byIcon(Icons.savings_outlined),
        );
        expect(emptyIcon.color, equals(AppColors.neonCyan));

        final errorIcon = tester.widget<Icon>(
          find.byIcon(Icons.wifi_off_rounded),
        );
        expect(errorIcon.color, equals(AppColors.coralBright));
      },
    );

    testWidgets(
      'WalletCard, BudgetProgressCard & RecurringHeroCard render crisp contrast & zero overflow on 320dp @ 1.2x in VI and EN',
      (tester) async {
        final now = DateTime(2026, 12, 9);
        final negativeWallet = Wallet(
          walletId: 'w_cash',
          userId: 'u1',
          walletName: 'Tiền mặt',
          balance: -250000,
          type: 'cash',
          description: 'Ví tiền mặt thử nghiệm',
          createdAt: now,
        );
        final style = WalletTypeStyle.of('cash');

        final darkCat = Category(
          categoryId: 'c_dark',
          userId: 'u1',
          name: 'Ăn uống',
          type: 'expense',
          icon: 'restaurant',
          color: AppColors.primary.toARGB32(), // #0E3A43 dark color
        );
        final overBudget = Budget(
          budgetId: 'b_over',
          userId: 'u1',
          categoryId: 'c_missing',
          limit: 1000000,
          month: '12/2026',
        );
        final okBudget = Budget(
          budgetId: 'b_ok',
          userId: 'u1',
          categoryId: 'c_dark',
          limit: 5000000,
          month: '12/2026',
        );
        final schedules = [
          RecurringTransactionSchedule(
            scheduleId: 's_1',
            userId: 'u1',
            type: 'expense',
            walletId: 'w_cash',
            categoryId: 'c_dark',
            amount: 1200000,
            frequency: 'weekly',
            startDate: DateTime(2026, 11, 1),
            nextDueDate: DateTime(2026, 12, 9),
            isActive: true,
            createdAt: DateTime(2026, 11, 1),
          ),
        ];

        for (final lang in ['vi', 'en']) {
          await _pumpDarkApp(
            tester,
            lang: lang,
            size: const Size(320, 640),
            textScale: 1.2,
            builder: (context) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                RecurringHeroCard(
                  schedules: schedules,
                  dueCount: 1,
                  onTapDueBadge: () {},
                ),
                const SizedBox(height: 12),
                WalletCard(
                  wallet: negativeWallet,
                  shareOfTotal: 0.5,
                  onMore: () {},
                ),
                const SizedBox(height: 12),
                BudgetProgressCard(
                  budget: overBudget,
                  spentAmount: 1500000,
                  category: null,
                ),
                const SizedBox(height: 12),
                BudgetProgressCard(
                  budget: okBudget,
                  spentAmount: 1000000,
                  category: darkCat,
                ),
              ],
            ),
          );

          final walletIcon = tester.widget<Icon>(
            find.byIcon(style.icon).first,
          );
          expect(walletIcon.color, equals(style.onDarkColor));

          final boostedCatIcon = tester.widget<Icon>(
            find.byIcon(Icons.restaurant_rounded),
          );
          final hsl = HSLColor.fromColor(boostedCatIcon.color!);
          expect(hsl.lightness, greaterThanOrEqualTo(0.60));

          expect(find.byWidgetPredicate((w) {
            if (w is Container && w.decoration is BoxDecoration) {
              return (w.decoration as BoxDecoration).color ==
                  AppColors.expenseBackground;
            }
            return false;
          }), findsNothing);
        }
      },
    );
  });
}
