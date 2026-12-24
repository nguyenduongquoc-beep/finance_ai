import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finance_ai_app/models/transaction_model.dart';
import 'package:finance_ai_app/models/wallet_model.dart';
import 'package:finance_ai_app/models/saving_goal_model.dart';
import 'package:finance_ai_app/screens/home/transaction_detail_screen.dart';
import 'package:finance_ai_app/services/firestore_service.dart';
import 'package:finance_ai_app/utils/formatters.dart';
import 'package:finance_ai_app/utils/transaction_business_logic.dart';

void main() {
  group('TransactionBusinessLogic Tests', () {
    late Wallet sourceWallet;
    late Wallet targetWallet;
    late Wallet inactiveWallet;
    late SavingGoal goal;

    setUp(() {
      sourceWallet = Wallet(
        walletId: 'w_source',
        userId: 'u_1',
        walletName: 'Ví Tiền Mặt',
        type: 'cash',
        balance: 500000.0,
        createdAt: DateTime.now(),
        isActive: true,
      );

      targetWallet = Wallet(
        walletId: 'w_target',
        userId: 'u_1',
        walletName: 'Ví Ngân Hàng',
        type: 'bank',
        balance: 200000.0,
        createdAt: DateTime.now(),
        isActive: true,
      );

      inactiveWallet = Wallet(
        walletId: 'w_inactive',
        userId: 'u_1',
        walletName: 'Ví Đã Ẩn',
        type: 'cash',
        balance: 100000.0,
        createdAt: DateTime.now(),
        isActive: false,
      );

      goal = SavingGoal(
        goalId: 'g_laptop',
        userId: 'u_1',
        name: 'Mua Laptop',
        targetAmount: 1000000.0,
        savedAmount: 800000.0, // Còn thiếu 200,000đ
        months: 6,
        createdAt: DateTime.now(),
      );
    });

    test('1. Nạp mục tiêu bằng đúng số tiền còn thiếu: thành công', () {
      final tx = AppTransaction(
        transactionId: 'tx_1',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 200000.0, // Đúng 200,000đ còn thiếu
        type: 'goal_deposit',
        goalId: 'g_laptop',
        date: DateTime.now(),
      );

      final effects = TransactionBusinessLogic.processCreateTransaction(
        tx: tx,
        wallet: sourceWallet,
        goal: goal,
      );

      expect(effects.newSourceBalance, equals(300000.0)); // 500,000 - 200,000
      expect(effects.newGoalSavedAmount,
          equals(1000000.0)); // 800,000 + 200,000 = 1,000,000
    });

    test('2. Nạp vượt số tiền còn thiếu: thất bại, không trừ ví', () {
      final tx = AppTransaction(
        transactionId: 'tx_2',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 300000.0, // Vượt 200,000đ còn thiếu
        type: 'goal_deposit',
        goalId: 'g_laptop',
        date: DateTime.now(),
      );

      expect(
        () => TransactionBusinessLogic.processCreateTransaction(
          tx: tx,
          wallet: sourceWallet,
          goal: goal,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Số tiền nạp vượt quá số tiền còn thiếu'),
          ),
        ),
      );
    });

    test('3. Chi tiêu vượt số dư ví: thất bại', () {
      final tx = AppTransaction(
        transactionId: 'tx_3',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: 'cat_food',
        amount: 600000.0, // Vượt số dư 500,000đ
        type: 'expense',
        date: DateTime.now(),
      );

      expect(
        () => TransactionBusinessLogic.processCreateTransaction(
          tx: tx,
          wallet: sourceWallet,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Số dư ví không đủ để thực hiện giao dịch này'),
          ),
        ),
      );
    });

    test('4. Chuyển tiền vượt số dư ví hoặc ví trùng nhau: thất bại', () {
      final txExceed = AppTransaction(
        transactionId: 'tx_4a',
        userId: 'u_1',
        walletId: 'w_source',
        toWalletId: 'w_target',
        categoryId: '',
        amount: 600000.0, // Vượt số dư
        type: 'transfer',
        date: DateTime.now(),
      );

      expect(
        () => TransactionBusinessLogic.processCreateTransaction(
          tx: txExceed,
          wallet: sourceWallet,
          toWallet: targetWallet,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Số dư ví không đủ để thực hiện giao dịch này'),
          ),
        ),
      );

      final txSameWallet = AppTransaction(
        transactionId: 'tx_4b',
        userId: 'u_1',
        walletId: 'w_source',
        toWalletId: 'w_source',
        categoryId: '',
        amount: 100000.0,
        type: 'transfer',
        date: DateTime.now(),
      );

      expect(
        () => TransactionBusinessLogic.processCreateTransaction(
          tx: txSameWallet,
          wallet: sourceWallet,
          toWallet: sourceWallet,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Ví nguồn và ví đích không được trùng nhau'),
          ),
        ),
      );
    });

    test('5. Validate số tiền amount <= 0, NaN, Infinity: thất bại', () {
      expect(
        () => TransactionBusinessLogic.validateAmount(0),
        throwsA(isA<Exception>()),
      );
      expect(
        () => TransactionBusinessLogic.validateAmount(-50000),
        throwsA(isA<Exception>()),
      );
      expect(
        () => TransactionBusinessLogic.validateAmount(double.nan),
        throwsA(isA<Exception>()),
      );
      expect(
        () => TransactionBusinessLogic.validateAmount(double.infinity),
        throwsA(isA<Exception>()),
      );
    });

    test('6. Xóa giao dịch chi (kể cả khi ví bị ẩn): hoàn tiền chính xác về ví',
        () {
      final txExpense = AppTransaction(
        transactionId: 'tx_5',
        userId: 'u_1',
        walletId: 'w_inactive', // Ví đang bị ẩn
        categoryId: 'cat_food',
        amount: 150000.0,
        type: 'expense',
        date: DateTime.now(),
      );

      final effects = TransactionBusinessLogic.processDeleteTransaction(
        tx: txExpense,
        wallet: inactiveWallet,
      );

      expect(effects.newSourceBalance,
          equals(250000.0)); // 100,000 + 150,000 = 250,000
    });

    test('7. Xóa giao dịch chuyển tiền: hoàn lại ví nguồn và trừ ví đích', () {
      final txTransfer = AppTransaction(
        transactionId: 'tx_6',
        userId: 'u_1',
        walletId: 'w_source',
        toWalletId: 'w_target',
        categoryId: '',
        amount: 100000.0,
        type: 'transfer',
        date: DateTime.now(),
      );

      final effects = TransactionBusinessLogic.processDeleteTransaction(
        tx: txTransfer,
        wallet: sourceWallet,
        toWallet: targetWallet,
      );

      expect(effects.newSourceBalance, equals(600000.0)); // 500,000 + 100,000
      expect(effects.newTargetBalance, equals(100000.0)); // 200,000 - 100,000
    });

    test('8. Xóa nạp/rút mục tiêu: ví và savedAmount được hoàn tác chính xác',
        () {
      final txDeposit = AppTransaction(
        transactionId: 'tx_7a',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 200000.0,
        type: 'goal_deposit',
        goalId: 'g_laptop',
        date: DateTime.now(),
      );

      final effectsDep = TransactionBusinessLogic.processDeleteTransaction(
        tx: txDeposit,
        wallet: sourceWallet,
        goal: goal,
      );

      expect(
          effectsDep.newSourceBalance, equals(700000.0)); // 500,000 + 200,000
      expect(
          effectsDep.newGoalSavedAmount, equals(600000.0)); // 800,000 - 200,000

      final txWithdraw = AppTransaction(
        transactionId: 'tx_7b',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 100000.0,
        type: 'goal_withdraw',
        goalId: 'g_laptop',
        date: DateTime.now(),
      );

      final effectsWith = TransactionBusinessLogic.processDeleteTransaction(
        tx: txWithdraw,
        wallet: sourceWallet,
        goal: goal,
      );

      expect(
          effectsWith.newSourceBalance, equals(400000.0)); // 500,000 - 100,000
      expect(effectsWith.newGoalSavedAmount,
          equals(900000.0)); // 800,000 + 100,000
    });

    test('9. Khóa sửa giao dịch nạp/rút mục tiêu', () {
      final oldTx = AppTransaction(
        transactionId: 'tx_8',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 100000.0,
        type: 'goal_deposit',
        goalId: 'g_laptop',
        date: DateTime.now(),
      );

      final newTx = AppTransaction(
        transactionId: 'tx_8',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 150000.0,
        type: 'goal_deposit',
        goalId: 'g_laptop',
        date: DateTime.now(),
      );

      expect(
        () => TransactionBusinessLogic.processUpdateTransaction(
          oldTx: oldTx,
          newTx: newTx,
          oldWallet: sourceWallet,
          newWallet: sourceWallet,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Giao dịch nạp/rút mục tiêu không thể sửa'),
          ),
        ),
      );
    });

    test(
        '10. Nạp mục tiêu từ nhiều ví (Tiền mặt 10tr, MB Bank 2tr) và rút theo đúng nguồn ví',
        () {
      var cashWallet = Wallet(
        walletId: 'w_cash',
        userId: 'u_1',
        walletName: 'Tiền mặt',
        type: 'cash',
        balance: 20000000.0,
        createdAt: DateTime.now(),
        isActive: true,
      );
      var mbWallet = Wallet(
        walletId: 'w_mb',
        userId: 'u_1',
        walletName: 'MB Bank',
        type: 'bank',
        balance: 10000000.0,
        createdAt: DateTime.now(),
        isActive: true,
      );
      final zaloWallet = Wallet(
        walletId: 'w_zalo',
        userId: 'u_1',
        walletName: 'ZaloPay',
        type: 'ewallet',
        balance: 500000.0,
        createdAt: DateTime.now(),
        isActive: true,
      );

      var laptopGoal = SavingGoal(
        goalId: 'g_laptop_new',
        userId: 'u_1',
        name: 'Laptop',
        targetAmount: 30000000.0,
        savedAmount: 0.0,
        months: 12,
        createdAt: DateTime.now(),
        sourcesSynced: true,
      );

      // Lần 1: Nạp 10.000.000 từ ví Tiền mặt
      final depCash = AppTransaction(
        transactionId: 'dep_cash_1',
        userId: 'u_1',
        walletId: 'w_cash',
        categoryId: '',
        amount: 10000000.0,
        type: 'goal_deposit',
        goalId: 'g_laptop_new',
        date: DateTime(2026, 11, 10),
      );
      final eff1 = TransactionBusinessLogic.processCreateTransaction(
        tx: depCash,
        wallet: cashWallet,
        goal: laptopGoal,
      );
      cashWallet = Wallet(
        walletId: cashWallet.walletId,
        userId: cashWallet.userId,
        walletName: cashWallet.walletName,
        type: cashWallet.type,
        balance: eff1.newSourceBalance!,
        createdAt: cashWallet.createdAt,
      );
      laptopGoal = TransactionBusinessLogic.applyEffectsToGoal(laptopGoal, eff1);

      // Lần 2: Nạp 2.000.000 từ ví MB Bank
      final depMb = AppTransaction(
        transactionId: 'dep_mb_1',
        userId: 'u_1',
        walletId: 'w_mb',
        categoryId: '',
        amount: 2000000.0,
        type: 'goal_deposit',
        goalId: 'g_laptop_new',
        date: DateTime(2026, 11, 11),
      );
      final eff2 = TransactionBusinessLogic.processCreateTransaction(
        tx: depMb,
        wallet: mbWallet,
        goal: laptopGoal,
      );
      mbWallet = Wallet(
        walletId: mbWallet.walletId,
        userId: mbWallet.userId,
        walletName: mbWallet.walletName,
        type: mbWallet.type,
        balance: eff2.newSourceBalance!,
        createdAt: mbWallet.createdAt,
      );
      laptopGoal = TransactionBusinessLogic.applyEffectsToGoal(laptopGoal, eff2);

      expect(laptopGoal.savedAmount, equals(12000000.0));
      expect(laptopGoal.withdrawableForWallet('w_cash'), equals(10000000.0));
      expect(laptopGoal.withdrawableForWallet('w_mb'), equals(2000000.0));

      // Thử rút về ví ZaloPay (chưa từng nạp): phải bị chặn
      final withdrawZalo = AppTransaction(
        transactionId: 'with_zalo',
        userId: 'u_1',
        walletId: 'w_zalo',
        categoryId: '',
        amount: 1000000.0,
        type: 'goal_withdraw',
        goalId: 'g_laptop_new',
        date: DateTime(2026, 11, 12),
      );
      expect(
        () => TransactionBusinessLogic.processCreateTransaction(
          tx: withdrawZalo,
          wallet: zaloWallet,
          goal: laptopGoal,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('chưa từng nạp tiền vào mục tiêu tiết kiệm này'),
          ),
        ),
      );

      // Thử rút 3.000.000 từ MB Bank (vượt quá 2.000.000 đã nạp từ MB Bank): phải bị chặn
      final withdrawMbExceed = AppTransaction(
        transactionId: 'with_mb_exceed',
        userId: 'u_1',
        walletId: 'w_mb',
        categoryId: '',
        amount: 3000000.0,
        type: 'goal_withdraw',
        goalId: 'g_laptop_new',
        date: DateTime(2026, 11, 12),
      );
      expect(
        () => TransactionBusinessLogic.processCreateTransaction(
          tx: withdrawMbExceed,
          wallet: mbWallet,
          goal: laptopGoal,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Số tiền rút vượt quá số tiền có thể rút từ ví "MB Bank"'),
          ),
        ),
      );

      // Rút hợp lệ 5.000.000 từ nguồn ví Tiền mặt -> hoàn về đúng ví Tiền mặt
      final withdrawCash5m = AppTransaction(
        transactionId: 'with_cash_5m',
        userId: 'u_1',
        walletId: 'w_cash',
        categoryId: '',
        amount: 5000000.0,
        type: 'goal_withdraw',
        goalId: 'g_laptop_new',
        date: DateTime(2026, 11, 13),
      );
      final eff3 = TransactionBusinessLogic.processCreateTransaction(
        tx: withdrawCash5m,
        wallet: cashWallet,
        goal: laptopGoal,
      );
      expect(eff3.newSourceBalance, equals(15000000.0)); // 10tr + 5tr hoàn về
      laptopGoal = TransactionBusinessLogic.applyEffectsToGoal(laptopGoal, eff3);

      expect(laptopGoal.savedAmount, equals(7000000.0));
      expect(laptopGoal.totalDepositedForWallet('w_cash'), equals(10000000.0));
      expect(laptopGoal.withdrawableForWallet('w_cash'), equals(5000000.0));
      expect(laptopGoal.totalDepositedForWallet('w_mb'), equals(2000000.0));
      expect(laptopGoal.withdrawableForWallet('w_mb'), equals(2000000.0));

      // Rút nốt 2.000.000 từ MB Bank -> MB Bank về 0 có thể rút và không thể rút thêm
      final withdrawMbAll = AppTransaction(
        transactionId: 'with_mb_all',
        userId: 'u_1',
        walletId: 'w_mb',
        categoryId: '',
        amount: 2000000.0,
        type: 'goal_withdraw',
        goalId: 'g_laptop_new',
        date: DateTime(2026, 11, 14),
      );
      final eff4 = TransactionBusinessLogic.processCreateTransaction(
        tx: withdrawMbAll,
        wallet: mbWallet,
        goal: laptopGoal,
      );
      expect(eff4.newSourceBalance, equals(10000000.0));
      laptopGoal = TransactionBusinessLogic.applyEffectsToGoal(laptopGoal, eff4);
      expect(laptopGoal.withdrawableForWallet('w_mb'), equals(0.0));
      expect(
        laptopGoal.withdrawableSources.map((s) => s.walletId).toList(),
        equals(['w_cash']),
      );

      // Thử rút thêm từ MB Bank sau khi đã rút hết -> bị chặn
      expect(
        () => TransactionBusinessLogic.processCreateTransaction(
          tx: AppTransaction(
            transactionId: 'with_mb_again',
            userId: 'u_1',
            walletId: 'w_mb',
            categoryId: '',
            amount: 100000.0,
            type: 'goal_withdraw',
            goalId: 'g_laptop_new',
            date: DateTime(2026, 11, 14),
          ),
          wallet: mbWallet,
          goal: laptopGoal,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Nguồn tiền từ ví "MB Bank" trong mục tiêu này đã được rút hết'),
          ),
        ),
      );
    });

    test(
        '11. Khôi phục nguồn ví từ lịch sử giao dịch cho mục tiêu tiết kiệm cũ (reconstructGoalSources)',
        () {
      final legacyGoal = SavingGoal(
        goalId: 'g_legacy',
        userId: 'u_1',
        name: 'Laptop',
        targetAmount: 30000000.0,
        savedAmount: 12000000.0,
        months: 12,
        createdAt: DateTime(2026, 10, 1),
      );
      expect(legacyGoal.needsSourceSync, isTrue);

      final history = [
        AppTransaction(
          transactionId: 'h_1',
          userId: 'u_1',
          walletId: 'w_cash',
          categoryId: '',
          amount: 10000000.0,
          type: 'goal_deposit',
          goalId: 'g_legacy',
          date: DateTime(2026, 10, 5),
        ),
        AppTransaction(
          transactionId: 'h_2',
          userId: 'u_1',
          walletId: 'w_mb',
          categoryId: '',
          amount: 2000000.0,
          type: 'goal_deposit',
          goalId: 'g_legacy',
          date: DateTime(2026, 10, 10),
        ),
      ];

      final synced = TransactionBusinessLogic.reconstructGoalSources(
        goal: legacyGoal,
        goalTransactions: history,
        walletNamesById: {
          'w_cash': 'Tiền mặt',
          'w_mb': 'MB Bank',
        },
      );

      expect(synced.needsSourceSync, isFalse);
      expect(synced.withdrawableForWallet('w_cash'), equals(10000000.0));
      expect(synced.withdrawableForWallet('w_mb'), equals(2000000.0));
      expect(synced.unattributedSavedAmount, equals(0.0));
    });

    test(
        '12. Chặn xóa lệnh Rút mục tiêu nếu hoàn tác làm vượt quá targetAmount (tránh bốc hơi tiền)',
        () {
      final fullGoal = SavingGoal(
        goalId: 'g_full',
        userId: 'u_1',
        name: 'Laptop',
        targetAmount: 5000000.0,
        savedAmount: 5000000.0,
        months: 6,
        createdAt: DateTime(2026, 11, 1),
        sourcesSynced: true,
        walletSources: {
          'w_source': const GoalWalletSource(
            walletId: 'w_source',
            walletName: 'Ví Tiền Mặt',
            totalDeposited: 7000000.0,
            withdrawableAmount: 5000000.0,
          ),
        },
      );

      final richWallet = Wallet(
        walletId: 'w_source',
        userId: 'u_1',
        walletName: 'Ví Tiền Mặt',
        type: 'cash',
        balance: 5000000.0,
        createdAt: DateTime(2026, 11, 1),
        isActive: true,
      );

      final oldWithdraw = AppTransaction(
        transactionId: 'tx_wdr_over',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 2000000.0,
        type: 'goal_withdraw',
        goalId: 'g_full',
        date: DateTime(2026, 11, 5),
      );

      expect(
        () => TransactionBusinessLogic.processDeleteTransaction(
          tx: oldWithdraw,
          wallet: richWallet,
          goal: fullGoal,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('vượt quá số tiền đích'),
          ),
        ),
      );
    });

    test(
        '13. Chặn xóa giao dịch nạp/rút mục tiêu khi mục tiêu liên kết đã bị xóa (goal == null)',
        () {
      final depTx = AppTransaction(
        transactionId: 'tx_dep_orphan',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 200000.0,
        type: 'goal_deposit',
        goalId: 'g_deleted',
        date: DateTime(2026, 11, 5),
      );

      final wdrTx = AppTransaction(
        transactionId: 'tx_wdr_orphan',
        userId: 'u_1',
        walletId: 'w_source',
        categoryId: '',
        amount: 100000.0,
        type: 'goal_withdraw',
        goalId: 'g_deleted',
        date: DateTime(2026, 11, 6),
      );

      expect(
        () => TransactionBusinessLogic.processDeleteTransaction(
          tx: depTx,
          wallet: sourceWallet,
          goal: null,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Mục tiêu tiết kiệm liên kết đã bị xóa'),
          ),
        ),
      );

      expect(
        () => TransactionBusinessLogic.processDeleteTransaction(
          tx: wdrTx,
          wallet: sourceWallet,
          goal: null,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Mục tiêu tiết kiệm liên kết đã bị xóa'),
          ),
        ),
      );
    });

    test(
        '14. validateDeleteSavingGoal chặn xóa mục tiêu đang còn tiền và cho phép xóa khi đã về 0đ',
        () {
      expect(
        () => TransactionBusinessLogic.validateDeleteSavingGoal(goal),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Mục tiêu vẫn còn tiền tích lũy'),
          ),
        ),
      );

      final emptyGoal = goal.copyWith(savedAmount: 0.0);
      expect(
        () => TransactionBusinessLogic.validateDeleteSavingGoal(emptyGoal),
        returnsNormally,
      );
    });
  });

  group('FirestoreService Saving Goal & Transfer Delete Integration Tests', () {
    test(
        '1. Nạp -> Xóa Nạp; Nạp -> Rút -> Chặn xóa Nạp -> Xóa Rút -> Xóa Nạp; Chặn xóa Mục tiêu còn tiền',
        () async {
      final fakeDb = FakeFirebaseFirestore();
      final service = FirestoreService(firestore: fakeDb);

      await fakeDb.collection('wallets').doc('w_a').set(
            Wallet(
              walletId: 'w_a',
              userId: 'u_1',
              walletName: 'Ví A',
              type: 'cash',
              balance: 10000000.0,
              createdAt: DateTime(2026, 11, 1),
              isActive: true,
            ).toMap(),
          );
      await fakeDb.collection('wallets').doc('w_b').set(
            Wallet(
              walletId: 'w_b',
              userId: 'u_1',
              walletName: 'Ví B',
              type: 'bank',
              balance: 1000000.0,
              createdAt: DateTime(2026, 11, 1),
              isActive: true,
            ).toMap(),
          );
      await fakeDb.collection('savingGoals').doc('g_1').set(
            SavingGoal(
              goalId: 'g_1',
              userId: 'u_1',
              name: 'Laptop',
              targetAmount: 5000000.0,
              savedAmount: 0.0,
              months: 6,
              createdAt: DateTime(2026, 11, 1),
              sourcesSynced: true,
            ).toMap(),
          );

      // A. Nạp 2tr rồi xóa ngay -> hoàn 2tr về Ví A, mục tiêu về 0
      final dep1 = AppTransaction(
        transactionId: '',
        userId: 'u_1',
        walletId: 'w_a',
        categoryId: '',
        amount: 2000000.0,
        type: 'goal_deposit',
        goalId: 'g_1',
        date: DateTime(2026, 11, 2),
      );
      final dep1Id = await service.createTransaction(dep1);
      expect(
        ((await fakeDb.collection('wallets').doc('w_a').get()).data()!['balance']
                as num)
            .toDouble(),
        equals(8000000.0),
      );

      await service.deleteTransaction(
        AppTransaction(
          transactionId: dep1Id,
          userId: dep1.userId,
          walletId: dep1.walletId,
          categoryId: '',
          amount: dep1.amount,
          type: dep1.type,
          goalId: dep1.goalId,
          date: dep1.date,
        ),
      );
      expect(
        ((await fakeDb.collection('wallets').doc('w_a').get()).data()!['balance']
                as num)
            .toDouble(),
        equals(10000000.0),
      );
      expect(
        ((await fakeDb.collection('savingGoals').doc('g_1').get())
                .data()!['savedAmount'] as num)
            .toDouble(),
        equals(0.0),
      );

      // B. Nạp 2tr -> Chặn xóa mục tiêu đang còn tiền -> Rút 2tr -> Chặn xóa lệnh Nạp -> Xóa lệnh Rút -> Xóa lệnh Nạp
      final dep2Id = await service.createTransaction(dep1);
      await expectLater(
        () => service.deleteSavingGoal('g_1'),
        throwsA(isA<Exception>()),
      );

      final wdr1 = AppTransaction(
        transactionId: '',
        userId: 'u_1',
        walletId: 'w_a',
        categoryId: '',
        amount: 2000000.0,
        type: 'goal_withdraw',
        goalId: 'g_1',
        date: DateTime(2026, 11, 3),
      );
      final wdr1Id = await service.createTransaction(wdr1);

      // Không cho xóa lệnh nạp khi đã rút hết
      final dep2Obj = AppTransaction(
        transactionId: dep2Id,
        userId: 'u_1',
        walletId: 'w_a',
        categoryId: '',
        amount: 2000000.0,
        type: 'goal_deposit',
        goalId: 'g_1',
        date: DateTime(2026, 11, 2),
      );
      await expectLater(
        () => service.deleteTransaction(dep2Obj),
        throwsA(isA<Exception>()),
      );

      // Xóa lệnh rút trước -> mục tiêu quay lại 2tr, ví A về 8tr
      await service.deleteTransaction(
        AppTransaction(
          transactionId: wdr1Id,
          userId: 'u_1',
          walletId: 'w_a',
          categoryId: '',
          amount: 2000000.0,
          type: 'goal_withdraw',
          goalId: 'g_1',
          date: DateTime(2026, 11, 3),
        ),
      );
      expect(
        ((await fakeDb.collection('wallets').doc('w_a').get()).data()!['balance']
                as num)
            .toDouble(),
        equals(8000000.0),
      );
      expect(
        ((await fakeDb.collection('savingGoals').doc('g_1').get())
                .data()!['savedAmount'] as num)
            .toDouble(),
        equals(2000000.0),
      );

      // Sau khi xóa lệnh rút thì xóa lệnh nạp thành công -> Ví A về 10tr, Mục tiêu về 0
      await service.deleteTransaction(dep2Obj);
      expect(
        ((await fakeDb.collection('wallets').doc('w_a').get()).data()!['balance']
                as num)
            .toDouble(),
        equals(10000000.0),
      );
      expect(
        ((await fakeDb.collection('savingGoals').doc('g_1').get())
                .data()!['savedAmount'] as num)
            .toDouble(),
        equals(0.0),
      );

      // Khi mục tiêu đã về 0đ thì xóa mục tiêu thành công
      await service.deleteSavingGoal('g_1');
      expect((await fakeDb.collection('savingGoals').doc('g_1').get()).exists,
          isFalse);

      // C. Chuyển tiền Ví A -> Ví B rồi xóa -> hoàn tác đủ cả 2 ví
      final trfTx = AppTransaction(
        transactionId: '',
        userId: 'u_1',
        walletId: 'w_a',
        toWalletId: 'w_b',
        categoryId: '',
        amount: 1000000.0,
        type: 'transfer',
        date: DateTime(2026, 11, 4),
      );
      final trfId = await service.createTransaction(trfTx);
      await service.deleteTransaction(
        AppTransaction(
          transactionId: trfId,
          userId: 'u_1',
          walletId: 'w_a',
          toWalletId: 'w_b',
          categoryId: '',
          amount: 1000000.0,
          type: 'transfer',
          date: DateTime(2026, 11, 4),
        ),
      );
      expect(
        ((await fakeDb.collection('wallets').doc('w_a').get()).data()!['balance']
                as num)
            .toDouble(),
        equals(10000000.0),
      );
      expect(
        ((await fakeDb.collection('wallets').doc('w_b').get()).data()!['balance']
                as num)
            .toDouble(),
        equals(1000000.0),
      );
    });

    testWidgets(
        '2. TransactionDetailScreen hiện banner cảnh báo & hộp thoại hướng dẫn 2 cách khi bấm Xóa lệnh Nạp 100 đã rút 20',
        (tester) async {
      final fakeDb = FakeFirebaseFirestore();
      final service = FirestoreService(firestore: fakeDb);

      await fakeDb.collection('wallets').doc('w_a').set(
            Wallet(
              walletId: 'w_a',
              userId: 'u_1',
              walletName: 'Ví A',
              type: 'cash',
              balance: 100000.0,
              createdAt: DateTime(2026, 11, 1),
              isActive: true,
            ).toMap(),
          );
      await fakeDb.collection('savingGoals').doc('g_1').set(
            SavingGoal(
              goalId: 'g_1',
              userId: 'u_1',
              name: 'Tiết kiệm',
              targetAmount: 500000.0,
              savedAmount: 0.0,
              months: 6,
              createdAt: DateTime(2026, 11, 1),
              sourcesSynced: true,
            ).toMap(),
          );

      // Nạp 100.000 -> Rút 20.000 (còn 80.000 trong mục tiêu)
      final depId = await service.createTransaction(
        AppTransaction(
          transactionId: '',
          userId: 'u_1',
          walletId: 'w_a',
          categoryId: '',
          amount: 100000.0,
          type: 'goal_deposit',
          goalId: 'g_1',
          date: DateTime(2026, 11, 2),
        ),
      );
      await service.createTransaction(
        AppTransaction(
          transactionId: '',
          userId: 'u_1',
          walletId: 'w_a',
          categoryId: '',
          amount: 20000.0,
          type: 'goal_withdraw',
          goalId: 'g_1',
          date: DateTime(2026, 11, 3),
        ),
      );

      final depositTx = AppTransaction(
        transactionId: depId,
        userId: 'u_1',
        walletId: 'w_a',
        categoryId: '',
        amount: 100000.0,
        type: 'goal_deposit',
        goalId: 'g_1',
        date: DateTime(2026, 11, 2),
      );

      await tester.pumpWidget(
        MaterialApp(
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
          ),
          home: TransactionDetailScreen(
            transaction: depositTx,
            firestoreService: service,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Hiện banner cảnh báo nhẹ ngay trên màn chi tiết
      expect(
        find.byKey(const ValueKey('tx_detail_goal_dep_locked_banner')),
        findsOneWidget,
      );

      // 2. Bấm nút Xóa -> mở thẳng hộp thoại hướng dẫn 2 cách xử lý (không hiện lỗi đỏ)
      await tester.tap(find.byType(OutlinedButton));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('tx_detail_dep_blocked_dialog')),
        findsOneWidget,
      );
      expect(
        find.text('Không thể xóa trực tiếp giao dịch nạp'),
        findsOneWidget,
      );

      // Đóng hộp thoại và xác nhận dữ liệu vẫn nguyên vẹn
      await tester.tap(find.text('Đã hiểu'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('tx_detail_dep_blocked_dialog')),
        findsNothing,
      );
      expect(
        (await fakeDb.collection('transactions').doc(depId).get()).exists,
        isTrue,
      );
    });
  });

  group('CurrencyInputFormatter & AppFormatters Tests', () {
    const formatter = CurrencyInputFormatter();

    test('Định dạng chuẩn dấu chấm phân cách hàng nghìn cho mọi mệnh giá', () {
      expect(AppFormatters.formatDigitsWithDots('5000'), equals('5.000'));
      expect(AppFormatters.formatDigitsWithDots('25000'), equals('25.000'));
      expect(AppFormatters.formatDigitsWithDots('350000'), equals('350.000'));
      expect(AppFormatters.formatDigitsWithDots('1200000'), equals('1.200.000'));
      expect(
          AppFormatters.formatDigitsWithDots('30000000'), equals('30.000.000'));
      expect(AppFormatters.formatDigitsWithDots('555855588'),
          equals('555.855.588'));
    });

    test('Định dạng trực tiếp khi nhập từng chữ số 1000000 -> 1.000.000', () {
      var value = const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
      for (final ch in '1000000'.split('')) {
        final nextText = value.text + ch;
        final nextValue = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextText.length),
        );
        value = formatter.formatEditUpdate(value, nextValue);
      }
      expect(value.text, equals('1.000.000'));
      expect(value.selection.baseOffset, equals('1.000.000'.length));
    });

    test('Xử lý xóa dấu chấm (Backspace) và giữ đúng vị trí con trỏ ở giữa số',
        () {
      // Giả sử đang có '1.000.000', con trỏ đặt ngay sau dấu chấm đầu tiên (offset 2)
      // và người dùng nhấn Backspace làm mất dấu chấm -> '1000.000' (offset 1)
      const oldVal = TextEditingValue(
        text: '1.000.000',
        selection: TextSelection.collapsed(offset: 2),
      );
      const afterBackspaceDot = TextEditingValue(
        text: '1000.000',
        selection: TextSelection.collapsed(offset: 1),
      );
      final updated = formatter.formatEditUpdate(oldVal, afterBackspaceDot);
      // Chữ số '1' bị xóa, còn '000000' -> chuẩn hóa thành '0'
      expect(updated.text, equals('0'));

      // Thêm chữ số ở giữa chuỗi: '1.200.000' -> chèn '5' sau '1.2' -> '1.2500.000'
      const oldMid = TextEditingValue(
        text: '1.200.000',
        selection: TextSelection.collapsed(offset: 3),
      );
      const newMid = TextEditingValue(
        text: '1.2500.000',
        selection: TextSelection.collapsed(offset: 4),
      );
      final formattedMid = formatter.formatEditUpdate(oldMid, newMid);
      expect(formattedMid.text, equals('12.500.000'));
      // Sau 3 chữ số '1', '2', '5' -> vị trí con trỏ phải nằm ngay sau '12.5' (offset 4)
      expect(formattedMid.selection.baseOffset, equals(4));
    });

    test('AppFormatters.parseCurrencyInput loại bỏ dấu chấm để lưu số thuần',
        () {
      expect(AppFormatters.parseCurrencyInput('1.000.000'), equals(1000000.0));
      expect(
          AppFormatters.parseCurrencyInput('555.855.588 ₫'), equals(555855588.0));
      expect(
          AppFormatters.parseCurrencyInput('855.668.888 VNĐ'), equals(855668888.0));
      expect(AppFormatters.parseCurrencyInput(''), equals(0.0));
    });
  });
}
