import 'package:arthava/models/budget_model.dart';
import 'package:arthava/models/budget_period_model.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/services/pos_budget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _need = PosModel(id: 1, name: 'Kebutuhan', kind: PosKind.spend, sortOrder: 0);
const _want = PosModel(id: 2, name: 'Keinginan', kind: PosKind.spend, sortOrder: 1);
const _save = PosModel(id: 3, name: 'Tabungan', kind: PosKind.save, sortOrder: 2);
const _fun = PosModel(id: 4, name: 'Hiburan', kind: PosKind.spend, sortOrder: 3);

BudgetModel _b(int? pos, double amount, {int? cat}) =>
    BudgetModel(id: 0, periodId: 1, posId: pos, categoryId: cat, amount: amount);

Map<String, dynamic> _t(double amount, {int cat = 10, int? pos, String note = '', bool expense = true, String name = 'Makan'}) =>
    {'id': 0, 'amount': amount, 'category_id': cat, 'pos_id': pos, 'note': note,
     'categories': {'name': name, 'is_expense': expense}};

Map<String, dynamic> _s(String name, double amount, int? pos) =>
    {'id': 0, 'name': name, 'amount': amount, 'pos_id': pos, 'entry_date': '2026-12-01'};

void main() {
  setUpAll(() => initializeDateFormatting('id_ID', null));

  group('BudgetPeriodModel', () {
    final p = BudgetPeriodModel.fromJson({'id': 1, 'start_date': '2026-11-25', 'end_date': '2026-12-24', 'is_migrated': false});
    test('contains inklusif kedua ujung, abaikan jam', () {
      expect(p.contains(DateTime(2026, 11, 25)), isTrue);
      expect(p.contains(DateTime(2026, 12, 24, 23, 59)), isTrue);
      expect(p.contains(DateTime(2026, 12, 25)), isFalse);
      expect(p.contains(DateTime(2026, 11, 24, 23)), isFalse);
    });
    test('label dan BudgetModel.fromJson', () {
      expect(p.label, '25 Nov – 24 Des 2026');
      final b = BudgetModel.fromJson({'id': 5, 'period_id': 1, 'pos_id': null, 'category_id': 7, 'amount': 100});
      expect((b.id, b.periodId, b.posId, b.categoryId, b.amount), (5, 1, null, 7, 100.0));
    });
  });

  test('tanpa pos masuk unassigned dan ikut mengurangi sisa', () {
    final s = summarizePeriod(
      pos: const [_need, _want],
      budgets: [_b(1, 2000000), _b(2, 1000000)],
      transactions: [_t(2150000, pos: 1), _t(650000, pos: 2), _t(75000)],
      savings: const [],
    );
    expect(s.spendBudget, 3000000);
    expect(s.spent, 2875000);
    expect(s.unassigned, 75000);
    expect(s.remaining, 125000);
    expect(s.items.first.left, -150000);
    expect(s.items.first.isOver, isTrue);
    expect(s.overCount, 1);
  });

  test('tag tabungan/utang dan pemasukan diabaikan', () {
    final s = summarizePeriod(
      pos: const [_need],
      budgets: [_b(1, 100000)],
      transactions: [
        _t(10000, pos: 1, note: 'x [SAVING_ID:4]'),
        _t(20000, note: '[DEBT_ID:2]'),
        _t(30000, expense: false, name: 'Gaji'),
        _t(5000, pos: 1),
      ],
      savings: const [],
    );
    expect(s.spent, 5000);
    expect(s.unassigned, 0);
  });

  test('pos tanpa anggaran: left null; batas kategori menambah total hanya bila pos tanpa anggaran', () {
    final s = summarizePeriod(
      pos: const [_need, _fun],
      budgets: [_b(1, 1000000), _b(1, 400000, cat: 10), _b(4, 200000, cat: 11)],
      transactions: [_t(50000, pos: 4, cat: 11, name: 'Film'), _t(300000, pos: 1)],
      savings: const [],
    );
    expect(s.spendBudget, 1200000);
    final fun = s.items.firstWhere((i) => i.pos.id == 4);
    expect(fun.budget, isNull);
    expect(fun.left, isNull);
    expect(fun.isOver, isFalse);
    expect(fun.used, 50000);
    final need = s.items.firstWhere((i) => i.pos.id == 1);
    expect(need.categories.single.limit, 400000);
    expect(need.categories.single.spent, 300000);
  });

  test('kategori urut terpakai turun; batas tanpa pengeluaran tetap tampil', () {
    final s = summarizePeriod(
      pos: const [_need],
      budgets: [_b(1, 1000000), _b(1, 50000, cat: 12)],
      transactions: [_t(100000, pos: 1, cat: 10, name: 'Makan'), _t(650000, pos: 1, cat: 11, name: 'Transport')],
      savings: const [],
    );
    final cats = s.items.single.categories;
    expect(cats.map((c) => c.categoryId), [11, 10, 12]);
    expect(cats.last.spent, 0);
    expect(cats.last.limit, 50000);
  });

  test('pos Menabung: setor − ambil, boleh minus, per nama, tidak dihitung lewat', () {
    final s = summarizePeriod(
      pos: const [_save, _need],
      budgets: [_b(3, 1000000)],
      transactions: const [],
      savings: [_s('Darurat', 500000, 3), _s('Liburan', 300000, 3), _s('Liburan', -900000, 3), _s('Lain', 999, null)],
    );
    final save = s.items.firstWhere((i) => i.pos.id == 3);
    expect(save.used, -100000);
    expect(save.savings, {'Darurat': 500000.0, 'Liburan': -600000.0});
    expect(save.isOver, isFalse);
    expect(s.spendBudget, 0);
    expect(s.overCount, 0);
    expect(s.items.map((i) => i.pos.id), [1, 3]); // sort_order
  });
}
