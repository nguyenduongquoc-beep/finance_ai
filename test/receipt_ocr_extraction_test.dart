import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:finance_ai_app/models/category_model.dart';
import 'package:finance_ai_app/models/receipt_info.dart';
import 'package:finance_ai_app/models/transaction_model.dart';
import 'package:finance_ai_app/models/wallet_model.dart';
import 'package:finance_ai_app/screens/home/transaction_detail_screen.dart';
import 'package:finance_ai_app/screens/home/transaction_list_screen.dart';
import 'package:finance_ai_app/services/ai_prompt_builder.dart';
import 'package:finance_ai_app/services/ai_service.dart';
import 'package:finance_ai_app/services/language_controller.dart';
import 'package:finance_ai_app/widgets/receipt_details_card.dart';
import 'package:finance_ai_app/widgets/transaction_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await LanguageController.setLanguage('vi');
  });

  group('AiService.extractReceiptInfo & Prompt Upgrades', () {
    test('1. Prompt includes referenceDate, availableCategories, and electronic bill rules', () {
      final prompt = AiPromptBuilder.buildReceiptExtractionPrompt(
        availableCategories: ['Ăn uống', 'Giáo dục', 'Hóa đơn'],
        referenceDate: DateTime(2026, 12, 9),
      );

      expect(prompt, contains('2026-12-09'));
      expect(prompt, contains('Ăn uống, Giáo dục, Hóa đơn'));
      expect(prompt, contains('documentType'));
      expect(prompt, contains('bank_transfer'));
      expect(prompt, contains('Số dư cuối'));
      expect(prompt, contains('transferSummary'));
    });

    test('2. extractReceiptInfo falls back to next model when first model returns invalid JSON', () async {
      final calledModels = <String>[];
      final fakeImage = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

      final ai = AiService(
        allowMissingApiKeyForTest: true,
        contentGeneratorOverride: (modelName, content, temperature) async {
          calledModels.add(modelName);
          if (calledModels.length == 1) {
            return 'Xin lỗi đây không phải JSON hợp lệ';
          }
          return '''
          {
            "documentType": "bank_transfer",
            "transactionType": "expense",
            "merchant": "Truong Dai hoc Thu Dau Mot",
            "counterpartyName": "Truong Dai hoc Thu Dau Mot",
            "counterpartyAccount": "6500465078",
            "counterpartyBank": "BIDV",
            "paymentMethod": "BIDV",
            "currency": "VND",
            "total": 14107500,
            "date": "2026-10-24T14:04",
            "receiptNumber": "055ZTTi-8D5hFwT7O",
            "transferContent": "2224802010878 NGUYEN DUONG QUOC THUHOCPHIHK120262027",
            "transferSummary": "Thu học phí HK1 2026-2027",
            "suggestedCategory": "Giáo dục",
            "items": [],
            "isLocationInferred": false,
            "inferredFields": []
          }
          ''';
        },
      );

      final result = await ai.extractReceiptInfo(
        fakeImage,
        availableCategories: ['Ăn uống', 'Giáo dục'],
        referenceDate: DateTime(2026, 12, 9),
      );

      expect(calledModels.length, equals(2));
      expect(result, isNotNull);
      expect(result!.isBankTransfer, isTrue);
      expect(result.total, equals(14107500));
      expect(result.date, equals(DateTime(2026, 10, 24, 14, 4)));
      expect(result.suggestedCategory, equals('Giáo dục'));
      expect(result.receiptNumber, equals('055ZTTi-8D5hFwT7O'));
      expect(result.hasInferredData, isFalse);
    });

    test('3. extractReceiptInfo parses PNG mime type cleanly and extracts itemized POS receipt', () async {
      DataPart? capturedImagePart;
      final pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]);

      final ai = AiService(
        allowMissingApiKeyForTest: true,
        contentGeneratorOverride: (modelName, content, temperature) async {
          for (final c in content) {
            for (final p in c.parts) {
              if (p is DataPart) capturedImagePart = p;
            }
          }
          return '''
          {
            "documentType": "retail_pos",
            "transactionType": "expense",
            "merchant": "Kang Tea & Coffee - Bạch Đằng",
            "address": "20 Bạch Đằng, Phú Cường, Tp Thủ Dầu Một, Bình Dương",
            "receiptNumber": "130080",
            "currency": "VND",
            "total": 50000,
            "date": "2026-11-13T17:20",
            "paymentMethod": "Tiền mặt",
            "suggestedCategory": "Ăn uống",
            "items": [
              {
                "description": "Cà Phê Sữa Đá Máy",
                "quantity": 2,
                "unitPrice": 25000,
                "amount": 50000,
                "isInferred": false
              }
            ],
            "isLocationInferred": false,
            "inferredFields": []
          }
          ''';
        },
      );

      final result = await ai.extractReceiptInfo(pngBytes);

      expect(capturedImagePart?.mimeType, equals('image/png'));
      expect(result, isNotNull);
      expect(result!.merchant, equals('Kang Tea & Coffee - Bạch Đằng'));
      expect(result.resolvedLocation, equals('Kang Tea & Coffee - 20 Bạch Đằng, Phú Cường, Tp Thủ Dầu Một, Bình Dương'));
      expect(result.items?.length, equals(1));
      expect(result.hasTotalMismatch, isFalse);
    });

    test('3b. REST payload omits deprecated temperature on Gemini 3.6+/3.8 and sets thinkingLevel LOW; 503 throws server-busy cleanly', () async {
      final body38 = AiService.buildGenerateContentRestBody(
        modelName: 'gemini-3.8-flash',
        contents: [
          Content.multi([
            TextPart('Extract receipt'),
            DataPart('image/jpeg', Uint8List.fromList([1, 2, 3])),
          ]),
        ],
        temperature: 0.1,
        responseMimeType: 'application/json',
      );
      final genCfg38 = body38['generationConfig'] as Map<String, dynamic>;
      expect(genCfg38.containsKey('temperature'), isFalse);
      expect(genCfg38['responseMimeType'], equals('application/json'));
      expect(genCfg38['thinkingConfig'], equals({'thinkingLevel': 'LOW'}));

      final bodyLite = AiService.buildGenerateContentRestBody(
        modelName: 'gemini-3.5-flash-lite',
        contents: [Content.text('Hello')],
        preferMinimalThinking: true,
      );
      expect(
        (bodyLite['generationConfig'] as Map)['thinkingConfig'],
        equals({'thinkingLevel': 'MINIMAL'}),
      );

      // Khi toàn bộ model trả 503 UNAVAILABLE -> ném AI_SERVER_BUSY để UI báo đúng nguyên nhân quá tải
      final busyAi = AiService(
        allowMissingApiKeyForTest: true,
        contentGeneratorOverride: (modelName, content, temperature) async {
          throw Exception('GenerativeAIException: Server Error [503]: UNAVAILABLE');
        },
      );
      await expectLater(
        () => busyAi.extractReceiptInfo(Uint8List.fromList([0xFF, 0xD8, 1, 2])),
        throwsA(predicate((e) => AiService.isServerBusyException(e as Object))),
      );
    });
  });

  group('AppTransaction ReceiptDetails Persistence, Card & Detail Rendering', () {
    test('4. AppTransaction round-trips receiptDetails and TransactionSearchFilterHelper searches inside items & ref no', () {
      final receipt = ReceiptInfo.fromJson({
        'documentType': 'retail_pos',
        'merchant': 'WinMart',
        'receiptNumber': 'WM-8899',
        'total': 86500,
        'items': [
          {'description': 'Mì Hảo Hảo', 'quantity': 5, 'unitPrice': 4500, 'amount': 22500},
          {'description': 'Sữa tươi', 'quantity': 2, 'unitPrice': 32000, 'amount': 64000},
        ],
      });

      final tx = AppTransaction(
        transactionId: 'tx_1',
        userId: 'u1',
        walletId: 'w1',
        categoryId: 'c1',
        amount: 86500,
        type: 'expense',
        note: receipt.buildSummaryTitle(),
        location: receipt.resolvedLocation,
        date: DateTime(2026, 12, 9, 18, 30),
        receiptDetails: receipt.toTransactionMetadata(),
      );

      final map = tx.toMap();
      final decoded = AppTransaction.fromMap(map, 'tx_1');
      expect(decoded.receiptDetails, isNotNull);
      expect(decoded.receiptDetails!['receiptNumber'], equals('WM-8899'));

      final cat = Category(
        categoryId: 'c1',
        userId: 'u1',
        name: 'Mua sắm',
        type: 'expense',
        icon: 'shopping_bag',
        color: 0xFF4CAF50,
      );
      final wallet = Wallet(
        walletId: 'w1',
        userId: 'u1',
        walletName: 'Tiền mặt',
        balance: 500000,
        type: 'cash',
        createdAt: DateTime(2026, 1, 1),
      );

      // Dù note chỉ là dòng tóm tắt, tìm theo tên món "Hảo Hảo" hoặc mã "WM-8899" vẫn khớp
      expect(
        TransactionSearchFilterHelper.matchesSearch(decoded, cat, wallet, null, 'hao hao'),
        isTrue,
      );
      expect(
        TransactionSearchFilterHelper.matchesSearch(decoded, cat, wallet, null, 'WM-8899'),
        isTrue,
      );
    });

    testWidgets('5. TransactionCard displays first-line summary & ReceiptDetailsCard renders both POS items and Bank Transfer details', (tester) async {
      final posReceipt = ReceiptInfo.fromJson({
        'documentType': 'retail_pos',
        'merchant': 'WinMart',
        'receiptNumber': 'WM-8899',
        'total': 76500,
        'subtotal': 86500,
        'discount': 10000,
        'paymentMethod': 'MoMo',
        'date': '2026-12-09T18:30',
        'items': [
          {'description': 'Mì Hảo Hảo', 'quantity': 5, 'unitPrice': 4500, 'amount': 22500},
          {'description': 'Sữa tươi', 'quantity': 2, 'unitPrice': 32000, 'amount': 64000},
        ],
      });

      final tx = AppTransaction(
        transactionId: 'tx_pos',
        userId: 'u1',
        walletId: 'w1',
        categoryId: 'c1',
        amount: 76500,
        type: 'expense',
        note: posReceipt.buildFormattedNote(),
        date: DateTime(2026, 12, 9, 18, 30),
        receiptDetails: posReceipt.toTransactionMetadata(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  TransactionCard(transaction: tx),
                  const SizedBox(height: 12),
                  ReceiptDetailsCard(receipt: posReceipt),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // TransactionCard chỉ hiện dòng tiêu đề gọn (WinMart (#WM-8899) (2 món · 76.500₫))
      expect(find.text('WinMart (#WM-8899) (2 món · 76.500₫)'), findsOneWidget);
      // ReceiptDetailsCard hiện rõ tên món, SL x đơn giá, tạm tính, giảm giá, tổng
      expect(find.text('1. Mì Hảo Hảo'), findsOneWidget);
      expect(find.text('SL: 5 × 4.500₫'), findsOneWidget);
      expect(find.text('22.500₫'), findsOneWidget);
      expect(find.text('2. Sữa tươi'), findsOneWidget);
      expect(find.text('-10.000₫'), findsOneWidget);
      expect(find.text('76.500₫'), findsOneWidget);
      expect(find.text('MoMo'), findsOneWidget);
    });

    testWidgets('6. TransactionDetailScreen renders structured ReceiptDetailsCard and HH:mm timestamp', (tester) async {
      final transferReceipt = ReceiptInfo.fromJson({
        'documentType': 'bank_transfer',
        'transactionType': 'expense',
        'merchant': 'Truong Dai hoc Thu Dau Mot',
        'counterpartyName': 'Truong Dai hoc Thu Dau Mot',
        'counterpartyAccount': '6500465078',
        'counterpartyBank': 'BIDV',
        'paymentMethod': 'BIDV',
        'total': 14107500,
        'date': '2026-10-24T14:04',
        'receiptNumber': '055ZTTi-8D5hFwT7O',
        'transferContent': '2224802010878 NGUYEN DUONG QUOC THUHOCPHIHK120262027',
        'transferSummary': 'Thu học phí HK1 2026-2027',
      });

      final tx = AppTransaction(
        transactionId: 'tx_bidv',
        userId: 'u1',
        walletId: '',
        categoryId: '',
        amount: 14107500,
        type: 'expense',
        note: transferReceipt.buildFormattedNote(),
        date: DateTime(2026, 10, 24, 14, 4),
        receiptDetails: transferReceipt.toTransactionMetadata(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TransactionDetailScreen(transaction: tx),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('24/10/2026 · 14:04'), findsWidgets);
      expect(find.text('Chi tiết hóa đơn / Biên lai'), findsOneWidget);
      expect(find.text('Chuyển khoản điện tử'), findsOneWidget);
      expect(find.text('6500465078'), findsOneWidget);
      expect(find.text('Thu học phí HK1 2026-2027'), findsOneWidget);
    });
  });

  group('3-Layer Zero-Cost Fallback (Groq/OpenRouter + Offline ML Kit)', () {
    test('7. buildOpenAiCompatibleChatBody formats base64 image_url, json_object, and text-only mode', () {
      final imgBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      final content = Content.multi([
        TextPart('Extract receipt JSON'),
        DataPart('image/jpeg', imgBytes),
      ]);

      final visionBody = AiService.buildOpenAiCompatibleChatBody(
        modelName: 'meta-llama/llama-4-scout-17b-16e-instruct',
        contents: [content],
        temperature: 0.1,
        responseMimeType: 'application/json',
        includeImages: true,
      );

      expect(visionBody['model'], 'meta-llama/llama-4-scout-17b-16e-instruct');
      expect(visionBody['response_format'], {'type': 'json_object'});
      final messages = visionBody['messages'] as List;
      expect(messages.length, 1);
      final parts = messages.first['content'] as List;
      expect(parts.length, 2);
      expect(parts[0], {'type': 'text', 'text': 'Extract receipt JSON'});
      expect(
        (parts[1]['image_url'] as Map)['url'],
        startsWith('data:image/jpeg;base64,'),
      );

      final textOnlyBody = AiService.buildOpenAiCompatibleChatBody(
        modelName: 'llama-3.3-70b-versatile',
        contents: [content],
        temperature: 0.1,
        responseMimeType: 'application/json',
        includeImages: false,
      );
      final textMessages = textOnlyBody['messages'] as List;
      expect(textMessages.first['content'], 'Extract receipt JSON');
    });

    test('8. ReceiptInfo.fromRawOcrTextFallback parses cropped POS bill with wrapped item name', () {
      const rawMlKitPos = '''
Mã HĐ: #C9GIS | TN: thu ngan
Bàn: THẺ A1 - BỘ THẺ A | Ngay: 05/11/2026
Giờ vào: 17:35 | Giờ ra: 17 35
STT | Tên món | SL | Đơn giá | Thành tiền
1 | Cà Phê Sữa Đá | 3 | 25,000 | 75,000
Máy
Thành tiền: | 75,000 đ
''';

      final parsed = ReceiptInfo.fromRawOcrTextFallback(rawMlKitPos);
      expect(parsed, isNotNull);
      expect(parsed!.documentType, kReceiptDocTypeRetailPos);
      expect(parsed.receiptNumber, '#C9GIS');
      expect(parsed.total, 75000);
      expect(parsed.date, DateTime(2026, 11, 5, 17, 35));
      expect(parsed.hasExplicitTime, isTrue);
      expect(parsed.items, isNotNull);
      expect(parsed.items!.length, 1);
      expect(parsed.items!.first.description, 'Cà Phê Sữa Đá Máy');
      expect(parsed.items!.first.quantity, 3);
      expect(parsed.items!.first.unitPrice, 25000);
      expect(parsed.items!.first.amount, 75000);
      expect(parsed.hasInferredData, isTrue);
    });

    test('9. ReceiptInfo.fromRawOcrTextFallback parses BIDV electronic transfer ignoring ending balance', () {
      const rawMlKitBidv = '''
Thông báo BIDV
14:04 24/10/2026 Tài khoản thanh toán: 6505089260 Số tiền: - 14,107,500 VND Số dư cuối: 97,169 VND
Giao dịch thành công
14,107,500 VND
24/10/2026 14:04:25
Đến: Truong Dai hoc Thu Dau Mot
Tài khoản định danh: V3TDM57574186239803
Đơn vị thụ hưởng: TRUONG DAI HOC THU DAU
MOT/6500465078
Tại: BIDV
Nội dung
2224802010878 NGUYEN DUONG QUOC
THUHOCPHIHK120262027
Số tham chiếu
055ZTTi-8D5hFwT7O
''';

      final parsed = ReceiptInfo.fromRawOcrTextFallback(rawMlKitBidv);
      expect(parsed, isNotNull);
      expect(parsed!.isBankTransfer, isTrue);
      expect(parsed.total, 14107500);
      expect(parsed.paymentMethod, 'BIDV');
      expect(parsed.counterpartyName, 'Truong Dai hoc Thu Dau Mot');
      expect(parsed.counterpartyAccount, 'V3TDM57574186239803');
      expect(parsed.counterpartyBank, 'BIDV');
      expect(parsed.receiptNumber, '055ZTTi-8D5hFwT7O');
      expect(
        parsed.transferContent,
        '2224802010878 NGUYEN DUONG QUOC THUHOCPHIHK120262027',
      );
      expect(parsed.date, DateTime(2026, 10, 24, 14, 4));
      expect(parsed.hasExplicitTime, isTrue);
    });

    test('10. extractReceiptInfo falls over Gemini 503 -> Groq Layer 2 -> ML Kit Layer 3', () async {
      final dummyJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);

      // Trường hợp A: Gemini quá tải 503 -> Groq cứu thành công ở Tầng 2
      final serviceLayer2 = AiService(
        allowMissingApiKeyForTest: true,
        groqApiKeyOverride: 'gsk_test_valid_key_123',
        onDeviceOcrOverride: (_) async => 'Tổng tiền: 50,000 đ',
        contentGeneratorOverride: (_, __, ___) async {
          throw Exception('GenerativeAIException: Server Error [503]: UNAVAILABLE');
        },
        externalProviderGeneratorOverride: (provider, model, _, includeImages) async {
          expect(provider, 'groq');
          expect(includeImages, isTrue);
          return '''
          {
            "documentType": "retail_pos",
            "merchant": "Kang Tea & Coffee",
            "total": 50000,
            "items": [{"description": "Cà Phê Sữa Đá Máy", "quantity": 2, "unitPrice": 25000, "amount": 50000}]
          }
          ''';
        },
      );

      final groqReceipt = await serviceLayer2.extractReceiptInfo(dummyJpeg);
      expect(groqReceipt, isNotNull);
      expect(groqReceipt!.merchant, 'Kang Tea & Coffee');
      expect(groqReceipt.total, 50000);
      expect(serviceLayer2.lastModelUsed, startsWith('groq/'));

      // Trường hợp B: Cả Gemini lẫn Groq đều 503 -> Tầng 3 Offline ML Kit cứu thành công
      final serviceLayer3 = AiService(
        allowMissingApiKeyForTest: true,
        groqApiKeyOverride: 'gsk_test_valid_key_123',
        onDeviceOcrOverride: (_) async => '''
Kang Tea & Coffee - Bạch Đằng
Số HĐ: 130080
Ngày: 13/11/2026
Giờ ra: 17:20
1 | Cà Phê Sữa Đá Máy | 2 | 25,000 | 50,000
Tổng tiền: | 50,000 đ
''',
        contentGeneratorOverride: (_, __, ___) async {
          throw Exception('GenerativeAIException: Server Error [503]: UNAVAILABLE');
        },
        externalProviderGeneratorOverride: (_, __, ___, ____) async {
          throw Exception('GROQ Server Error [503]: Service Unavailable');
        },
      );

      final localReceipt = await serviceLayer3.extractReceiptInfo(dummyJpeg);
      expect(localReceipt, isNotNull);
      expect(localReceipt!.merchant, 'Kang Tea & Coffee - Bạch Đằng');
      expect(localReceipt.total, 50000);
      expect(localReceipt.items!.first.description, 'Cà Phê Sữa Đá Máy');
      expect(serviceLayer3.lastModelUsed, 'mlkit-local-fallback');
    });
  });
}
