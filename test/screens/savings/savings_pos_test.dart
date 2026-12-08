import 'package:arthava/models/pos_model.dart';
import 'package:arthava/models/saving_model.dart';
import 'package:arthava/providers/pos_provider.dart';
import 'package:arthava/providers/savings_provider.dart';
import 'package:arthava/screens/savings/saving_detail_screen.dart';
import 'package:arthava/screens/savings/savings_screen.dart';
import 'package:arthava/widgets/app_amount_display.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

class _FakeSavings extends SavingsNotifier {
  _FakeSavings(this._initial);
  final SavingsState _initial;
  final process = <Map<String, Object?>>[];
  final edits = <Map<String, Object?>>[];

  @override
  SavingsState build() => _initial;

  @override
  Future<String?> processSavingTransaction({
    required bool isDeposit,
    required String savingName,
    required double amount,
    required int walletId,
    String? location,
    String? notes,
    int? posId,
  }) async {
    process.add({'deposit': isDeposit, 'name': savingName, 'posId': posId});
    return null;
  }

  @override
  Future<void> editSavingItem({
    required SavingModel saving,
    required double rawAmount,
    required bool isDeposit,
    required String location,
    required String notes,
    int? posId,
  }) async =>
      edits.add({'id': saving.id, 'posId': posId});
}

class _FakePos extends PosNotifier {
  @override
  PosState build() => const PosState(
        items: [
          PosModel(id: 10, name: 'Kebutuhan', kind: PosKind.spend),
          PosModel(id: 12, name: 'Tabungan Bulanan', kind: PosKind.save),
          PosModel(id: 13, name: 'Dana Pensiun', kind: PosKind.save),
        ],
        lastBySaving: {'dana darurat': 12},
      );
}

SavingModel _item(int id, double amount, {int? posId}) => SavingModel(
      id: id,
      userId: 'u1',
      name: 'Dana Darurat',
      amount: amount,
      posId: posId,
      createdAt: DateTime(2026, 12, 1, 9),
    );

SavingsState _state() => SavingsState(
      isLoading: false,
      totalSavings: 1000000,
      wallets: const [
        {'id': 1, 'name': 'BCA', 'balance': 9300000},
      ],
      groupedSavings: {
        'Dana Darurat': [_item(1, 1000000, posId: 13), _item(2, -250000)],
      },
    );

Future<_FakeSavings> _pump(WidgetTester tester, Widget screen) async {
  final fake = _FakeSavings(_state());
  await pumpApp(tester, screen, overrides: [
    savingsProvider.overrideWith(() => fake),
    posProvider.overrideWith(_FakePos.new),
  ]);
  await tester.pumpAndSettle();
  return fake;
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle(const Duration(seconds: 5));

void main() {
  testWidgets('Setor: pos Menabung terisi dari pos terakhir tabungan, hanya pos save', (tester) async {
    final fake = await _pump(tester, const SavingsScreen());
    await _tap(tester, 'Setor');
    expect(find.text('Kebutuhan'), findsNothing);
    expect(find.text('Dana Pensiun'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(AppAmountField), matching: find.byType(TextField)), '50000');
    await _tap(tester, 'Konfirmasi Setoran');
    expect(fake.process.single, {'deposit': true, 'name': 'Dana Darurat', 'posId': 12});
    await _settle(tester);
  });

  testWidgets('Tarik: pos bisa dikosongkan dan terkirim null', (tester) async {
    final fake = await _pump(tester, const SavingsScreen());
    await _tap(tester, 'Tarik');
    await _tap(tester, 'Tabungan Bulanan'); // terpilih → ketuk lagi mengosongkan
    await tester.enterText(find.descendant(of: find.byType(AppAmountField), matching: find.byType(TextField)), '50000');
    await _tap(tester, 'Konfirmasi Penarikan');
    expect(fake.process.single, {'deposit': false, 'name': 'Dana Darurat', 'posId': null});
    await _settle(tester);
  });

  testWidgets('Buat Tabungan dengan setoran awal mengirim pos pilihan', (tester) async {
    final fake = await _pump(tester, const SavingsScreen());
    await tester.tap(find.byTooltip('Tambah'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Contoh: Dana Darurat'), 'Liburan');
    await tester.enterText(find.descendant(of: find.byType(AppAmountField), matching: find.byType(TextField)), '100000');
    await _tap(tester, 'Dana Pensiun');
    await _tap(tester, 'Simpan Tabungan');
    expect(fake.process.single, {'deposit': true, 'name': 'Liburan', 'posId': 13});
    await _settle(tester);
  });

  testWidgets('Sunting riwayat: pos lama terpilih dan terkirim; bisa diganti', (tester) async {
    final fake = await _pump(tester, const SavingDetailScreen(savingName: 'Dana Darurat'));
    await tester.drag(find.text('Setoran Tabungan'), const Offset(-250, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Simpan Perubahan');
    expect(fake.edits.last, {'id': 1, 'posId': 13});
    await _settle(tester);

    await tester.drag(find.text('Penarikan Dana'), const Offset(-250, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Tabungan Bulanan');
    await _tap(tester, 'Simpan Perubahan');
    expect(fake.edits.last, {'id': 2, 'posId': 12});
    await _settle(tester);
  });
}
