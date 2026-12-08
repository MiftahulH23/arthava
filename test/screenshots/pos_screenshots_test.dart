import 'package:arthava/models/pos_model.dart';
import 'package:arthava/models/saving_model.dart';
import 'package:arthava/providers/input_transaction_provider.dart';
import 'package:arthava/providers/pos_provider.dart';
import 'package:arthava/providers/recurring_provider.dart';
import 'package:arthava/providers/savings_provider.dart';
import 'package:arthava/screens/input_transaction/input_transaction_screen.dart';
import 'package:arthava/screens/recurring/recurring_screen.dart';
import 'package:arthava/screens/savings/savings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screenshot_harness.dart';

class _Input extends InputTransactionNotifier {
  @override
  InputTransactionState build() => const InputTransactionState(
        wallets: [
          {'id': 1, 'name': 'BCA', 'balance': 9300000, 'color': '#1E3A8A'},
        ],
        categories: [
          {'id': 1, 'name': 'Makan', 'is_expense': true},
        ],
        savingNamesList: ['Dana Darurat'],
        savingsBalances: {'Dana Darurat': 1000000},
      );
}

class _Pos extends PosNotifier {
  _Pos({this.many = false});
  final bool many;
  @override
  PosState build() => PosState(
        items: [
          const PosModel(id: 1, name: 'Kebutuhan', kind: PosKind.spend),
          const PosModel(id: 2, name: 'Keinginan', kind: PosKind.spend),
          const PosModel(id: 3, name: 'Tabungan', kind: PosKind.save),
          if (many) ...const [
            PosModel(id: 4, name: 'Hiburan Akhir Pekan Bersama Keluarga', kind: PosKind.spend),
            PosModel(id: 5, name: 'Sedekah', kind: PosKind.spend),
            PosModel(id: 6, name: 'Pendidikan', kind: PosKind.spend),
          ],
        ],
        lastByCategory: const {1: 1},
        lastBySaving: const {'dana darurat': 3},
      );
}

class _Savings extends SavingsNotifier {
  @override
  SavingsState build() => SavingsState(
        isLoading: false,
        totalSavings: 1000000,
        wallets: const [
          {'id': 1, 'name': 'BCA', 'balance': 9300000},
        ],
        groupedSavings: {
          'Dana Darurat': [
            SavingModel(id: 1, userId: 'u', name: 'Dana Darurat', amount: 1000000, createdAt: DateTime(2026, 12, 1)),
          ],
        },
      );
}

class _Recurring extends RecurringNotifier {
  @override
  RecurringState build() => const RecurringState(
        isLoading: false,
        wallets: [
          {'id': 1, 'name': 'BCA'},
        ],
        categories: [
          {'id': 1, 'name': 'Kos', 'is_expense': true},
        ],
        recurringList: [],
      );
}

void main() {
  final skip = !screenshotFontsAvailable;

  Future<void> category(WidgetTester tester) async {
    await tester.tap(find.text('Kategori'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Makan').last);
    await tester.pumpAndSettle();
  }

  testWidgets('pos 01 form transaksi', (tester) async {
    await loadRealFonts(tester);
    await pumpScreen(tester, const InputTransactionScreen(initialIsExpense: true),
        overrides: [inputTransactionProvider.overrideWith(_Input.new), posProvider.overrideWith(_Pos.new)],
        size: const Size(390, 1000));
    await tester.pumpAndSettle();
    await category(tester);
    await saveScreenshot(tester, 'pos_01_transaksi');
  }, skip: skip);

  testWidgets('pos 02 banyak pos, nama panjang', (tester) async {
    await loadRealFonts(tester);
    await pumpScreen(tester, const InputTransactionScreen(initialIsExpense: true),
        overrides: [inputTransactionProvider.overrideWith(_Input.new), posProvider.overrideWith(() => _Pos(many: true))],
        size: const Size(360, 1000));
    await tester.pumpAndSettle();
    await saveScreenshot(tester, 'pos_02_banyak_pos');
  }, skip: skip);

  testWidgets('pos 03 buat pos baru', (tester) async {
    await loadRealFonts(tester);
    await pumpScreen(tester, const InputTransactionScreen(initialIsExpense: true),
        overrides: [inputTransactionProvider.overrideWith(_Input.new), posProvider.overrideWith(_Pos.new)]);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('+ Baru'));
    await tester.tap(find.text('+ Baru'));
    await tester.pumpAndSettle();
    await saveScreenshot(tester, 'pos_03_pos_baru');
  }, skip: skip);

  testWidgets('pos 04 setor tabungan', (tester) async {
    await loadRealFonts(tester);
    await pumpScreen(tester, const SavingsScreen(),
        overrides: [savingsProvider.overrideWith(_Savings.new), posProvider.overrideWith(_Pos.new)]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setor').first);
    await tester.pumpAndSettle();
    await saveScreenshot(tester, 'pos_04_setor');
  }, skip: skip);

  testWidgets('pos 05 jadwal rutin', (tester) async {
    await loadRealFonts(tester);
    await pumpScreen(tester, const RecurringScreen(),
        overrides: [recurringProvider.overrideWith(_Recurring.new), posProvider.overrideWith(_Pos.new)],
        size: const Size(390, 1100));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tambah'));
    await tester.pumpAndSettle();
    await saveScreenshot(tester, 'pos_05_rutin');
  }, skip: skip);
}

