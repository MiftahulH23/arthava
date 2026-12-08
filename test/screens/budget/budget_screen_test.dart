import 'package:arthava/core/money_rejection.dart';
import 'package:arthava/models/budget_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/screens/budget/budget_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../helpers/fake_pos_budget.dart';
import '../../helpers/pump_app.dart';

late FakePosBudget _fake;

Future<void> _pump(WidgetTester tester, PosBudgetState state) async {
  _fake = FakePosBudget(state);
  await pumpApp(tester, const BudgetScreen(), overrides: [posBudgetProvider.overrideWith(() => _fake)], size: const Size(390, 1000));
  await tester.pumpAndSettle();
}

PosBudgetState _filled({List<BudgetModel>? budgets}) =>
    PosBudgetState(periods: [kPeriod, kPrevPeriod], data: samplePeriodData(budgets: budgets), isLoading: false);

Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle(const Duration(seconds: 5));

void main() {
  testWidgets('tanpa periode: empty state dengan Buat Periode', (tester) async {
    await _pump(tester, const PosBudgetState(isLoading: false));
    expect(find.text('Belum ada periode anggaran'), findsOneWidget);
    expect(find.text('Buat Periode'), findsOneWidget);
  });

  testWidgets('tanpa periode: Buat Periode tetap menampilkan kolom tiap pos', (tester) async {
    await _pump(tester, const PosBudgetState(isLoading: false, allPos: [kNeed, kWant, kSave]));
    await tester.tap(find.text('Buat Periode'));
    await tester.pumpAndSettle();
    expect(find.text('Kebutuhan'), findsOneWidget);
    expect(find.text('Keinginan'), findsOneWidget);
    expect(find.text('Tabungan (target)'), findsOneWidget);
  });

  testWidgets('hero dan daftar pos sesuai mockup', (tester) async {
    await _pump(tester, _filled());
    expect(find.textContaining('Sisa untuk belanja'), findsOneWidget);
    expect(find.text('Rp 125.000'), findsOneWidget);
    expect(find.text('Terpakai Rp 2.875.000 dari Rp 3.000.000'), findsOneWidget);
    expect(find.text('lewat Rp 150.000'), findsOneWidget);
    expect(find.text('sisa Rp 350.000'), findsOneWidget);
    expect(find.text('kurang Rp 400.000'), findsOneWidget);
    expect(find.text('Terkumpul Rp 600.000 dari Rp 1.000.000'), findsOneWidget);
    expect(find.text('Belum diberi pos'), findsOneWidget);
    expect(find.text('Rp 75.000'), findsOneWidget);
  });

  testWidgets('total lewat tampil dengan kata; pos tanpa anggaran tampil terpakai', (tester) async {
    await _pump(tester, _filled(budgets: const [BudgetModel(id: 1, periodId: 7, posId: 1, amount: 1000000)]));
    expect(find.text('Lewat Rp 1.875.000'), findsOneWidget);
    expect(find.text('Rp 650.000 terpakai'), findsOneWidget); // Keinginan tanpa anggaran
    expect(find.text('terkumpul Rp 600.000'), findsOneWidget); // Tabungan tanpa target
  });

  testWidgets('panah: hanya ke periode lama yang ada', (tester) async {
    await _pump(tester, _filled());
    await tester.tap(find.byIcon(PhosphorIconsBold.caretLeft));
    await tester.tap(find.byIcon(PhosphorIconsBold.caretRight));
    expect(_fake.calls, ['step:-1']);
  });

  testWidgets('periode baru: tanggal saran, salin periode lalu, kirim item per pos', (tester) async {
    await _pump(tester, _filled());
    await tester.tap(find.byTooltip('Tambah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Periode Baru'));
    await tester.pumpAndSettle();
    expect(find.text('25 Des 2026 – 24 Jan 2027'), findsOneWidget);
    await tester.tap(find.text('Salin periode lalu'));
    await tester.pumpAndSettle();
    expect(find.text('1.800.000'), findsOneWidget);
    expect(find.text('1 batas kategori ikut disimpan.'), findsOneWidget);
    await tester.ensureVisible(find.text('Simpan Periode'));
    await tester.tap(find.text('Simpan Periode'));
    await tester.pumpAndSettle();
    final saved = _fake.saved.single;
    expect(saved['id'], isNull);
    expect(saved['start'], DateTime(2026, 12, 25));
    expect(saved['items'], [(1, null, 1800000.0), (2, null, 700000.0), (1, 10, 500000.0)]);
    await _settle(tester);
  });

  testWidgets('tolakan server tampil, sheet tetap terbuka', (tester) async {
    await _pump(tester, _filled());
    _fake.reject = const MoneyRejection('Periode bertabrakan dengan 25 Nov 2026 – 24 Des 2026.');
    await tester.tap(find.byTooltip('Tambah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Periode Baru'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan Periode'));
    await tester.tap(find.text('Simpan Periode'));
    await tester.pump();
    expect(find.text('Periode bertabrakan dengan 25 Nov 2026 – 24 Des 2026.'), findsOneWidget);
    expect(find.text('Simpan Periode'), findsOneWidget);
    await _settle(tester);
  });
}
