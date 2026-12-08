import 'package:arthava/models/pos_model.dart';
import 'package:arthava/models/recurring_transaction_model.dart';
import 'package:arthava/providers/pos_provider.dart';
import 'package:arthava/providers/recurring_provider.dart';
import 'package:arthava/screens/recurring/recurring_screen.dart';
import 'package:arthava/widgets/app_amount_display.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

class _FakeRecurring extends RecurringNotifier {
  final saved = <Map<String, dynamic>>[];

  @override
  RecurringState build() => RecurringState(
        isLoading: false,
        wallets: const [
          {'id': 1, 'name': 'BCA'},
        ],
        categories: const [
          {'id': 1, 'name': 'Kos', 'is_expense': true},
          {'id': 2, 'name': 'Gaji', 'is_expense': false},
        ],
        recurringList: [
          _item(1, 'Kos', true, posId: 10),
          _item(2, 'Gaji', false),
        ],
      );

  @override
  Future<void> addRecurring(Map<String, dynamic> data) async => saved.add(data);

  @override
  Future<void> updateRecurring(int id, Map<String, dynamic> data) async => saved.add({...data, 'id': id});
}

RecurringTransactionModel _item(int id, String cat, bool isExpense, {int? posId}) => RecurringTransactionModel(
      id: id,
      userId: 'u1',
      categoryId: id,
      amount: 100000,
      frequency: 'Bulanan',
      startDate: DateTime(2026, 12, 1),
      nextRunDate: DateTime(2027, 1, 1),
      isActive: true,
      walletId: 1,
      posId: posId,
      category: {'id': id, 'name': cat, 'is_expense': isExpense},
    );

class _FakePos extends PosNotifier {
  @override
  PosState build() => const PosState(
        items: [
          PosModel(id: 10, name: 'Kebutuhan', kind: PosKind.spend),
          PosModel(id: 11, name: 'Keinginan', kind: PosKind.spend),
          PosModel(id: 12, name: 'Tabungan Bulanan', kind: PosKind.save),
        ],
        lastByCategory: {1: 11},
      );
}

late _FakeRecurring _fake;

Future<void> _pump(WidgetTester tester) async {
  _fake = _FakeRecurring();
  await pumpApp(tester, const RecurringScreen(), overrides: [
    recurringProvider.overrideWith(() => _fake),
    posProvider.overrideWith(_FakePos.new),
  ]);
  await tester.pumpAndSettle();
}

Future<void> _edit(WidgetTester tester, String cat) async {
  await tester.drag(find.text(cat), const Offset(-250, 0));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sunting jadwal pengeluaran: pos lama terkirim, bisa diganti', (tester) async {
    await _pump(tester);
    await _edit(tester, 'Kos');
    expect(find.text('Tabungan Bulanan'), findsNothing);
    await _tap(tester, 'Keinginan');
    await _tap(tester, 'Perbarui Jadwal');
    expect(_fake.saved.single['pos_id'], 11);
    expect(_fake.saved.single.containsKey('user_id'), isFalse);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('jadwal pemasukan: tanpa pilihan pos, pos_id null', (tester) async {
    await _pump(tester);
    await _edit(tester, 'Gaji');
    expect(find.text('POS'), findsNothing);
    await _tap(tester, 'Perbarui Jadwal');
    expect(_fake.saved.single['pos_id'], isNull);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('jadwal baru: pos mengikuti pos terakhir kategori', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Tambah'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(AppAmountField), matching: find.byType(TextField)), '50000');
    await _tap(tester, 'Pilih Kategori');
    await _tap(tester, 'Kos');
    await _tap(tester, 'Simpan Jadwal');
    expect(_fake.saved.single['pos_id'], 11);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
