import 'package:arthava/core/money_rejection.dart';
import 'package:arthava/models/budget_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/screens/budget/pos_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_pos_budget.dart';
import '../../helpers/pump_app.dart';

late FakePosBudget _fake;

Future<void> _pump(WidgetTester tester, int posId) async {
  _fake = FakePosBudget(PosBudgetState(periods: [kPeriod], data: samplePeriodData(), isLoading: false));
  await pumpApp(tester, PosDetailScreen(posId: posId),
      overrides: [posBudgetProvider.overrideWith(() => _fake)], size: const Size(390, 1000));
  await tester.pumpAndSettle();
}

Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle(const Duration(seconds: 5));

void main() {
  testWidgets('Belanja: hero lewat, kategori urut terpakai dengan persen dan batas', (tester) async {
    await _pump(tester, 1);
    expect(find.text('Lewat Rp 150.000'), findsOneWidget);
    expect(find.text('Terpakai Rp 2.150.000 dari Rp 2.000.000'), findsOneWidget);
    final names = ['Makan', 'Transport', 'Tagihan'];
    final ys = [for (final n in names) tester.getTopLeft(find.text(n)).dy];
    expect(ys, [...ys]..sort());
    expect(find.text('Rp 900.000 / Rp 1.000.000'), findsOneWidget);
    expect(find.text('42% dari Kebutuhan · sisa Rp 100.000'), findsOneWidget);
    expect(find.text('30% dari Kebutuhan · tanpa batas'), findsOneWidget);
  });

  testWidgets('ketuk kategori membuka daftar transaksinya', (tester) async {
    await _pump(tester, 1);
    await tester.tap(find.text('Transport'));
    await tester.pumpAndSettle();
    expect(find.text('Transport · Kebutuhan'), findsOneWidget);
    expect(find.text('Rp 650.000'), findsWidgets);
  });

  testWidgets('batas kategori melebihi anggaran pos: peringatan, tetap bisa simpan', (tester) async {
    await _pump(tester, 1);
    await tester.tap(find.text('Beri batas kategori'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih Kategori'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transport').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Rp 0'), '1500000');
    await tester.pump();
    expect(find.textContaining('melebihi anggaran Kebutuhan'), findsOneWidget);
    await tester.tap(find.text('Simpan Batas'));
    await tester.pumpAndSettle();
    expect(_fake.calls, ['set:1:11:1500000.0']);
    await _settle(tester);
  });

  testWidgets('Menabung: terkumpul, kurang dari target, per tabungan, riwayat ambil', (tester) async {
    await _pump(tester, 3);
    expect(find.text('Terkumpul Rp 600.000'), findsOneWidget);
    expect(find.text('Kurang Rp 400.000 dari target Rp 1.000.000'), findsOneWidget);
    expect(find.text('Liburan'), findsOneWidget);
    expect(find.text('Rp 100.000'), findsOneWidget);
    expect(find.text('Ambil dari Liburan'), findsOneWidget);
    expect(find.text('Setor Dana Darurat'), findsOneWidget);
  });

  testWidgets('Ubah → Hapus Pos minta konfirmasi lalu menghapus', (tester) async {
    await _pump(tester, 2);
    await tester.tap(find.text('Ubah'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Hapus Pos'));
    await tester.tap(find.text('Hapus Pos'));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi dan tabungannya jadi tanpa pos, anggarannya ikut terhapus.'), findsOneWidget);
    await tester.tap(find.text('Hapus').last);
    await tester.pumpAndSettle();
    expect(_fake.calls, ['deletePos:2']);
    await _settle(tester);
  });

  testWidgets('ganti nama ke nama yang sudah ada: pesan tampil, sheet tetap terbuka', (tester) async {
    await _pump(tester, 2);
    _fake.reject = const MoneyRejection('Pos dengan nama ini sudah ada.');
    await tester.tap(find.text('Ubah'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Keinginan'), 'Kebutuhan');
    await tester.tap(find.text('Simpan Pos'));
    await tester.pump();
    expect(find.text('Pos dengan nama ini sudah ada.'), findsOneWidget);
    expect(find.text('Simpan Pos'), findsOneWidget);
    await _settle(tester);
  });

  testWidgets('kategori melewati batasnya menampilkan lewat berapa', (tester) async {
    _fake = FakePosBudget(PosBudgetState(
      periods: [kPeriod],
      data: samplePeriodData(budgets: [
        BudgetModel(id: 1, periodId: 7, posId: 1, amount: 2000000),
        BudgetModel(id: 5, periodId: 7, posId: 1, categoryId: 11, amount: 500000),
      ]),
      isLoading: false,
    ));
    await pumpApp(tester, const PosDetailScreen(posId: 1),
        overrides: [posBudgetProvider.overrideWith(() => _fake)], size: const Size(390, 1000));
    await tester.pumpAndSettle();
    expect(find.text('Rp 650.000 / Rp 500.000'), findsOneWidget);
    expect(find.textContaining('· lewat Rp 150.000'), findsOneWidget);
  });
}
