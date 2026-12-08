import 'package:arthava/models/pos_model.dart';
import 'package:arthava/models/transaction_model.dart';
import 'package:arthava/providers/input_transaction_provider.dart';
import 'package:arthava/providers/pos_provider.dart';
import 'package:arthava/screens/input_transaction/input_transaction_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

late _FakeInput _input;

class _FakeInput extends InputTransactionNotifier {
  _FakeInput() {
    _input = this;
  }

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

Future<void> _pump(WidgetTester tester, InputTransactionScreen screen) async {
  await pumpApp(tester, screen, overrides: [
    inputTransactionProvider.overrideWith(_FakeInput.new),
    posProvider.overrideWith(_FakePos.new),
  ]);
  await tester.pumpAndSettle();
}

Future<void> _pickCategory(WidgetTester tester, String name) async {
  await tester.tap(find.text('Kategori'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Simpan Transaksi'));
  await tester.tap(find.text('Simpan Transaksi'));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 4)); // timer toast AppNotification
}

Future<void> _tapPos(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text(name));
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pengeluaran: pos terisi dari pos terakhir kategori, ikut ganti kategori', (tester) async {
    await _pump(tester, const InputTransactionScreen(initialIsExpense: true));
    expect(find.text('Kebutuhan'), findsOneWidget);
    expect(find.text('Tabungan'), findsWidgets); // segmen sumber dana, bukan chip pos
    await _pickCategory(tester, 'Makan');
    await _save(tester);
    expect(_input.calls.last['posId'], 11);

    await _pickCategory(tester, 'Minum'); // belum pernah berpos
    await _save(tester);
    expect(_input.calls.last['posId'], isNull);
  });

  testWidgets('pilihan user tidak ditimpa saat kategori diganti; ketuk lagi mengosongkan', (tester) async {
    await _pump(tester, const InputTransactionScreen(initialIsExpense: true));
    await _tapPos(tester, 'Kebutuhan');
    await _pickCategory(tester, 'Makan');
    await _save(tester);
    expect(_input.calls.last['posId'], 10);

    await _tapPos(tester, 'Kebutuhan');
    await _save(tester);
    expect(_input.calls.last['posId'], isNull);
  });

  testWidgets('dari tabungan: pos Menabung dengan nilai awal per tabungan', (tester) async {
    await _pump(tester, const InputTransactionScreen(initialIsExpense: true));
    await tester.tap(find.text('Tabungan').first);
    await tester.pumpAndSettle();
    expect(find.text('Kebutuhan'), findsNothing);
    await _pickCategory(tester, 'Makan');
    await _save(tester);
    expect(_input.calls.last, {'posId': 12, 'isExpense': true, 'fromSaving': true});
  });

  testWidgets('pemasukan: tanpa pilihan pos, pos terkirim null walau tadi dipilih', (tester) async {
    await _pump(tester, const InputTransactionScreen(initialIsExpense: true));
    await _tapPos(tester, 'Keinginan');
    await tester.scrollUntilVisible(find.text('Pemasukan'), -200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Pemasukan'));
    await tester.pumpAndSettle();
    expect(find.text('POS'), findsNothing);
    await _pickCategory(tester, 'Gaji');
    await _save(tester);
    expect(_input.calls.last['posId'], isNull);
  });

  testWidgets('sunting: pos lama terpilih', (tester) async {
    final trx = TransactionModel(id: 5, userId: 'u', categoryId: 3, amount: 1000, date: DateTime(2026, 12, 1), walletId: 1, posId: 10);
    await _pump(tester, InputTransactionScreen(initialIsExpense: true, transactionToEdit: trx));
    await _save(tester);
    expect(_input.calls.last['posId'], 10);
  });

  testWidgets('sunting transaksi tabungan (baca-saja) tanpa pilihan pos', (tester) async {
    final saving = TransactionModel(id: 6, userId: 'u', categoryId: 1, amount: 1000, date: DateTime(2026, 12, 1), note: 'x [SAVING_ID:4]');
    await _pump(tester, InputTransactionScreen(initialIsExpense: true, transactionToEdit: saving));
    expect(find.text('POS'), findsNothing);
  });

  testWidgets('pos yang sudah dihapus terkirim null', (tester) async {
    final trx = TransactionModel(id: 5, userId: 'u', categoryId: 3, amount: 1000, date: DateTime(2026, 12, 1), walletId: 1, posId: 99);
    await _pump(tester, InputTransactionScreen(initialIsExpense: true, transactionToEdit: trx));
    await _save(tester);
    expect(_input.calls.last['posId'], isNull);
  });
}
