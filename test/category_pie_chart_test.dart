import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finance_ai_app/l10n/app_localizations.dart';
import 'package:finance_ai_app/models/category_model.dart';
import 'package:finance_ai_app/models/transaction_model.dart';
import 'package:finance_ai_app/models/wallet_model.dart';
import 'package:finance_ai_app/services/language_controller.dart';
import 'package:finance_ai_app/utils/constants.dart';
import 'package:finance_ai_app/widgets/app_card.dart';
import 'package:finance_ai_app/widgets/dashboard_chart.dart';
import 'package:finance_ai_app/widgets/transaction_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LanguageController.loadSavedLanguage();
  });

  group('CategoryPieChart Extreme Ratio & Donut Ring Tests', () {
    test('resolveVisibleDonutSlices collapses sub-pixel 0% noise when < 2%', () {
      const slices = [
        DonutDisplaySlice(
          value: 10000000000000,
          color: Color(0xFF84CC16),
          percentage: 100,
        ),
        DonutDisplaySlice(
          value: 50000,
          color: Color(0xFF3B82F6),
          percentage: 0,
        ),
        DonutDisplaySlice(
          value: 50000,
          color: Color(0xFF8B5CF6),
          percentage: 0,
        ),
        DonutDisplaySlice(
          value: 50000,
          color: Color(0xFF06B6D4),
          percentage: 0,
        ),
      ];

      final visible = resolveVisibleDonutSlices(slices);
      expect(visible.length, 1);
      expect(visible.first.value, 10000000000000);
    });

    test('resolveVisibleDonutSlices preserves 1% slice alongside 99% slice', () {
      const slices = [
        DonutDisplaySlice(
          value: 99000000,
          color: Color(0xFF84CC16),
          percentage: 99,
        ),
        DonutDisplaySlice(
          value: 1000000,
          color: Color(0xFF3B82F6),
          percentage: 1,
        ),
      ];

      final visible = resolveVisibleDonutSlices(slices);
      expect(visible.length, 2);
    });

    test(
        'resolveVisibleDonutSlices keeps micro slices when their combined share >= 2%',
        () {
      final slices = <DonutDisplaySlice>[
        const DonutDisplaySlice(
          value: 950,
          color: Color(0xFF84CC16),
          percentage: 95,
        ),
        for (int i = 0; i < 50; i++)
          const DonutDisplaySlice(
            value: 1,
            color: Color(0xFF3B82F6),
            percentage: 0,
          ),
      ];

      final visible = resolveVisibleDonutSlices(slices);
      expect(visible.length, 51);
    });

    testWidgets(
      'Donut ring renders visible non-empty pixels when 1 category is 10.000 tỷ and others are tiny',
      (tester) async {
        final boundaryKey = GlobalKey();
        const dominantColor = Color(0xFF84CC16);

        await tester.binding.setSurfaceSize(const Size(600, 400));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('vi'),
            supportedLocales: const [Locale('vi'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              backgroundColor: Colors.white,
              body: Center(
                child: SizedBox(
                  width: 560,
                  child: RepaintBoundary(
                    key: boundaryKey,
                    child: const ColoredBox(
                      color: Colors.white,
                      child: CategoryPieChart(
                        categoryTotals: {
                          'Xăng xe': 10000000000000,
                          'Học tập': 50000,
                          'Giải trí': 50000,
                          'Du lịch': 50000,
                        },
                        colors: [
                          dominantColor,
                          Color(0xFF3B82F6),
                          Color(0xFF8B5CF6),
                          Color(0xFF06B6D4),
                        ],
                        colorMap: {
                          'Xăng xe': dominantColor,
                          'Học tập': Color(0xFF3B82F6),
                          'Giải trí': Color(0xFF8B5CF6),
                          'Du lịch': Color(0xFF06B6D4),
                        },
                        centerLabel: 'Tổng',
                        centerValue: '10.000 tỷ ₫',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('100%'), findsOneWidget);
        expect(find.text('0%'), findsNWidgets(3));
        expect(find.text('10.000 tỷ ₫'), findsOneWidget);

        // Render RepaintBoundary thành ảnh thật và kiểm tra có pixel màu Xăng xe trên vòng Donut
        final boundary = boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        late ui.Image image;
        late int greenPixelCount;

        await tester.runAsync(() async {
          image = await boundary.toImage(pixelRatio: 1.0);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          final bytes = byteData!.buffer.asUint8List();

          int hits = 0;
          // Quét vùng nửa trái (nơi đặt vòng Donut) tìm các pixel trùng màu 0xFF84CC16
          final halfWidth = (image.width * 5) ~/ 11;
          for (int y = 0; y < image.height; y++) {
            for (int x = 0; x < halfWidth; x++) {
              final offset = (y * image.width + x) * 4;
              final r = bytes[offset];
              final g = bytes[offset + 1];
              final b = bytes[offset + 2];
              final a = bytes[offset + 3];
              if (a > 200 && r > 110 && r < 155 && g > 185 && b < 45) {
                hits++;
              }
            }
          }
          greenPixelCount = hits;
        });

        expect(
          greenPixelCount,
          greaterThan(1500),
          reason:
              'Vòng Donut phải hiển thị rõ màu xanh danh mục Xăng xe chứ không bị biến mất',
        );
      },
    );

    testWidgets(
      'CategoryPieChart handles empty, 99%/1%, and narrow 320dp + 1.2x scale without overflow',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final oldHandler = FlutterError.onError;
        FlutterError.onError = errors.add;

        try {
          await tester.binding.setSurfaceSize(const Size(320, 700));
          await tester.pumpWidget(
            MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 700),
                textScaler: TextScaler.linear(1.2),
              ),
              child: MaterialApp(
                locale: const Locale('vi'),
                supportedLocales: const [Locale('vi'), Locale('en')],
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                home: Scaffold(
                  backgroundColor: AppColors.slate50,
                  body: ListView(
                    padding: const EdgeInsets.all(16),
                    children: const [
                      CategoryPieChart(
                        categoryTotals: {},
                        colors: [AppColors.primary],
                        centerLabel: 'Tổng',
                        centerValue: '0 ₫',
                      ),
                      SizedBox(height: 12),
                      CategoryPieChart(
                        categoryTotals: {
                          'Xăng xe': 99000000,
                          'Học tập': 1000000,
                        },
                        colors: [Color(0xFF84CC16), Color(0xFF3B82F6)],
                        centerLabel: 'Tổng',
                        centerValue: '100 tr ₫',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(errors, isEmpty);
          expect(find.text('99%'), findsOneWidget);
          expect(find.text('1%'), findsOneWidget);
        } finally {
          FlutterError.onError = oldHandler;
          await tester.binding.setSurfaceSize(null);
        }
      },
    );

    testWidgets(
      'Luxury Dark Mode glass cards, IncomeExpenseBarChart, glowing CategoryPieChart, and TransactionCard render without overflow at 320dp + 1.2x',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final oldHandler = FlutterError.onError;
        FlutterError.onError = errors.add;
        final now = DateTime(2026, 12, 9, 19, 30);

        final foodCat = Category(
          categoryId: 'c1',
          userId: 'u1',
          name: 'Ăn uống',
          type: 'expense',
          icon: 'restaurant',
          color: 0xFF00E5FF,
        );
        final wallet = Wallet(
          walletId: 'w1',
          userId: 'u1',
          walletName: 'Vietcombank Priority',
          balance: 48500000,
          type: 'bank',
          createdAt: now,
        );
        final tx = AppTransaction(
          transactionId: 't1',
          userId: 'u1',
          walletId: 'w1',
          categoryId: 'c1',
          amount: 1250000000,
          type: 'expense',
          note: 'Cơm trưa văn phòng & tiếp khách dự án dài hạn',
          date: now,
        );

        try {
          for (final lang in ['vi', 'en']) {
            await LanguageController.setLanguage(lang);
            await tester.binding.setSurfaceSize(const Size(320, 700));
            await tester.pumpWidget(
              MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 700),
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
                  home: Scaffold(
                    backgroundColor: AppColors.darkBackground,
                    body: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        AppCard(
                          child: IncomeExpenseBarChart(
                            incomeByMonth: const [12, 18, 15, 22, 19, 25],
                            expenseByMonth: const [8, 11, 10, 14, 13, 12.4],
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
                        const SizedBox(height: 12),
                        const AppCard(
                          child: CategoryPieChart(
                            categoryTotals: {
                              'Ăn uống': 4712000,
                              'Mua sắm': 2976000,
                              'Giải trí': 2480000,
                              'Di chuyển': 2232000,
                            },
                            colors: [
                              AppColors.neonCyan,
                              AppColors.violetGlow,
                              AppColors.goldGlow,
                              AppColors.emeraldGlow,
                            ],
                            centerLabel: 'Tổng',
                            centerValue: '12,4tr',
                          ),
                        ),
                        const SizedBox(height: 12),
                        AppCard(
                          padding: EdgeInsets.zero,
                          child: TransactionCard(
                            embedded: true,
                            transaction: tx,
                            category: foodCat,
                            wallet: wallet,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
          }

          expect(errors, isEmpty);
          expect(find.text('12,4tr'), findsOneWidget);
        } finally {
          FlutterError.onError = oldHandler;
          await tester.binding.setSurfaceSize(null);
        }
      },
    );
  });
}
