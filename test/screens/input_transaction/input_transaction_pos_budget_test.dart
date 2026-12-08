import 'package:arthava/models/pos_model.dart';
import 'package:arthava/models/transaction_model.dart';
import 'package:arthava/providers/input_transaction_provider.dart';
import 'package:arthava/providers/pos_provider.dart';
import 'package:arthava/screens/input_transaction/input_transaction_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arthava/models/budget_model.dart';
import 'package:arthava/models/budget_period_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/services/pos_budget.dart';

import '../../helpers/pump_app.dart';

class _FakeInput extends InputTransactionNotifier {
  final calls = <Map<String, Object?>>[];

  @override
  InputTransactionState build() => const InputTransactionState(
        wallets: [
          {'id': 1, 'name': 'BCA', 'balance': 9300000, 'color': '#4A6CF7'},
        ],
        categories: [
          {'id': 1, 'name': 'Makan', 'is_expense': true},
          {'id': 3, 'name': 'Minum', 'is_expense': true},
          {'id': 2, 'name': 'Gaji', 'is_expense': false},
        ],
        savingNamesList: ['Dana Darurat'],
        savingsBalances: {'Dana Darurat': 18000000},
      );

  @override
  Future<TransactionSaveResult> saveTransaction({
    required String amountText,
    required String noteText,
    required int? selectedCategoryId,
    required int? selectedWalletId,
    required bool isExpense,
    required bool isFromSaving,
    required String? selectedSavingName,
    required DateTime selectedDate,
    required String? hiddenSavingMarker,
    required bool isReadOnly,
    required TransactionModel? transactionToEdit,
    required bool initialIsExpense,
    int? posId,
  }) async {
    calls.add({'posId': posId, 'isExpense': isExpense, 'fromSaving': isFromSaving});
    return const TransactionSaveResult(false, 'x');
  }
}

class _FakePos extends PosNotifier {
  @override
  PosState build() => const PosState(
        items: [
          PosModel(id: 10, name: 'Kebutuhan', kind: PosKind.spend),
          PosModel(id: 11, name: 'Keinginan', kind: PosKind.spend),
          PosModel(id: 12, name: 'Tabungan', kind: PosKind.save),
        ],
        lastByCategory: {1: 11},
        lastBySaving: {'dana darurat': 12},
      );
}

final _today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

/// Keinginan (11): anggaran 1.000.000, terpakai 650.000. Kebutuhan (10): tanpa anggaran.
PeriodData _data() {
  const pos = [
    PosModel(id: 10, name: 'Kebutuhan', kind: PosKind.spend),
    PosModel(id: 11, name: 'Keinginan', kind: PosKind.spend),
    PosModel(id: 12, name: 'Tabungan', kind: PosKind.save),
  ];
  const budgets = [BudgetModel(id: 1, periodId: 7, posId: 11, amount: 1000000)];
  final trx = [
    {'id': 99, 'amount': 650000, 'date': _today.toIso8601String().substring(0, 10), 'note': '', 'category_id': 1, 'pos_id': 11,
     'categories': {'name': 'Makan', 'is_expense': true}},
  ];
  return PeriodData(
    period: BudgetPeriodModel(id: 7, start: _today.subtract(const Duration(days: 5)), end: _today.add(const Duration(days: 20))),
    pos: pos,
    budgets: budgets,
    transactions: trx,
    savings: const [],
    summary: summarizePeriod(pos: pos, budgets: budgets, transactions: trx, savings: const []),
  );
}

Future<void> _pump(WidgetTester tester, InputTransactionScreen screen) async {
  await pumpApp(tester, screen, overrides: [
    inputTransactionProvider.overrideWith(_FakeInput.new),
    posProvider.overrideWith(_FakePos.new),
    posPeriodDataProvider.overrideWith((ref, date) async => _data()),
  ], size: const Size(390, 1200));
  await tester.pumpAndSettle();
}

Future<void> _pickCategory(WidgetTester tester, String name) async {
  await tester.tap(find.text('Kategori'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

Future<void> _amount(WidgetTester tester, String v) async {
  await tester.enterText(find.byType(TextField).first, v);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sisa pos setelah transaksi mengikuti nominal yang diketik', (tester) async {
    await _pump(tester, const InputTransactionScreen(initialIsExpense: true));
    await _pickCategory(tester, 'Makan'); // pos terakhir: Keinginan
    await _amount(tester, '50000');
    expect(find.text('Sisa Keinginan setelah ini: Rp 300.000'), findsOneWidget);
    await _amount(tester, '400000');
    expect(find.text('Keinginan akan lewat Rp 50.000'), findsOneWidget);
  });

  testWidgets('pos tanpa anggaran: info tidak tampil', (tester) async {
    await _pump(tester, const InputTransactionScreen(initialIsExpense: true));
    await _pickCategory(tester, 'Makan');
    await tester.tap(find.text('Kebutuhan'));
    await tester.pumpAndSettle();
    await _amount(tester, '50000');
    expect(find.textContaining('setelah ini'), findsNothing);
    expect(find.textContaining('akan lewat'), findsNothing);
  });

  testWidgets('sunting: nilai lama tidak dihitung dua kali', (tester) async {
    final trx = TransactionModel(id: 99, userId: 'u', categoryId: 1, amount: 650000, date: _today, walletId: 1, posId: 11);
    await _pump(tester, InputTransactionScreen(initialIsExpense: true, transactionToEdit: trx));
    expect(find.text('Sisa Keinginan setelah ini: Rp 350.000'), findsOneWidget);
  });
}
