import 'package:arthava/core/money_rejection.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/screens/budget/budget_screen.dart';
import 'package:arthava/screens/budget/unassigned_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_pos_budget.dart';
import '../../helpers/pump_app.dart';

late FakePosBudget _fake;

PeriodData _data() {
  final d = samplePeriodData();
  final rows = [
    ...d.transactions,
    trx(6, 50000, cat: 20, name: 'Zakat', note: 'Zakat fitrah'),
    trx(7, 250000, note: 'x [SAVING_ID:3]'), // mutasi tabungan: tidak ikut
  ];
  return PeriodData(period: d.period, pos: d.pos, budgets: d.budgets, transactions: rows, savings: d.savings, summary: d.summary);
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  _fake = FakePosBudget(PosBudgetState(periods: [kPeriod], data: _data(), isLoading: false));
  await pumpApp(tester, screen, overrides: [posBudgetProvider.overrideWith(() => _fake)], size: const Size(390, 1000));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hanya pengeluaran terhitung tanpa pos, termasuk Zakat', (tester) async {
    await _pump(tester, const UnassignedScreen());
    expect(find.text('Makan'), findsOneWidget);
    expect(find.text('Zakat'), findsOneWidget);
    expect(find.text('1 Des · Zakat fitrah'), findsOneWidget);
    expect(find.text('Rp 250.000'), findsNothing);
    expect(find.text('Transport'), findsNothing); // sudah berpos
  });

  testWidgets('ketuk transaksi: pilih pos Belanja saja, lalu tersimpan', (tester) async {
    await _pump(tester, const UnassignedScreen());
    await tester.tap(find.text('Zakat'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih Pos'), findsOneWidget);
    expect(find.text('Kebutuhan'), findsOneWidget);
    expect(find.text('Tabungan'), findsNothing);
    await tester.tap(find.text('Keinginan'));
    await tester.pumpAndSettle();
    expect(_fake.calls, ['assign:6:2']);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('tolakan server tampil sebagai pesan', (tester) async {
    await _pump(tester, const UnassignedScreen());
    _fake.reject = const MoneyRejection('Pos tidak ditemukan.');
    await tester.tap(find.text('Makan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kebutuhan'));
    await tester.pump();
    expect(find.text('Pos tidak ditemukan.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('kosong: tampil pesan semua sudah berpos', (tester) async {
    final d = samplePeriodData();
    final only = PeriodData(period: d.period, pos: d.pos, budgets: d.budgets,
        transactions: d.transactions.where((t) => t['pos_id'] != null).toList(), savings: d.savings, summary: d.summary);
    _fake = FakePosBudget(PosBudgetState(periods: [kPeriod], data: only, isLoading: false));
    await pumpApp(tester, const UnassignedScreen(), overrides: [posBudgetProvider.overrideWith(() => _fake)]);
    await tester.pumpAndSettle();
    expect(find.text('Semua pengeluaran sudah punya pos'), findsOneWidget);
  });

  testWidgets('dari layar Anggaran: baris Belum diberi pos membuka layarnya', (tester) async {
    await _pump(tester, const BudgetScreen());
    await tester.tap(find.text('Belum diberi pos'));
    await tester.pumpAndSettle();
    expect(find.text('1 Des · Zakat fitrah'), findsOneWidget);
  });
}
