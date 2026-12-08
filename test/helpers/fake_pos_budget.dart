import 'package:arthava/models/budget_model.dart';
import 'package:arthava/models/budget_period_model.dart';
import 'package:arthava/models/category_model.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/services/pos_budget.dart';

const kNeed = PosModel(id: 1, name: 'Kebutuhan', kind: PosKind.spend, sortOrder: 0);
const kWant = PosModel(id: 2, name: 'Keinginan', kind: PosKind.spend, sortOrder: 1);
const kSave = PosModel(id: 3, name: 'Tabungan', kind: PosKind.save, sortOrder: 2);

final kPeriod = BudgetPeriodModel(id: 7, start: DateTime(2026, 11, 25), end: DateTime(2026, 12, 24));
final kPrevPeriod = BudgetPeriodModel(id: 6, start: DateTime(2026, 10, 25), end: DateTime(2026, 11, 24));

Map<String, dynamic> trx(int id, double amount, {int cat = 10, int? pos, String name = 'Makan', String date = '2026-12-01', String note = ''}) =>
    {'id': id, 'amount': amount, 'date': date, 'note': note, 'category_id': cat, 'pos_id': pos,
     'categories': {'name': name, 'is_expense': true}};

/// Mockup layar 1: Kebutuhan lewat 150.000, Keinginan sisa 350.000, Tabungan
/// kurang 400.000, belum diberi pos 75.000.
PeriodData samplePeriodData({List<BudgetModel>? budgets}) {
  final b = budgets ??
      const [
        BudgetModel(id: 1, periodId: 7, posId: 1, amount: 2000000),
        BudgetModel(id: 2, periodId: 7, posId: 2, amount: 1000000),
        BudgetModel(id: 3, periodId: 7, posId: 3, amount: 1000000),
        BudgetModel(id: 4, periodId: 7, posId: 1, categoryId: 10, amount: 1000000),
      ];
  final t = [
    trx(1, 900000, pos: 1),
    trx(2, 650000, pos: 1, cat: 11, name: 'Transport'),
    trx(3, 600000, pos: 1, cat: 12, name: 'Tagihan'),
    trx(4, 650000, pos: 2, cat: 13, name: 'Hiburan'),
    trx(5, 75000),
  ];
  final s = [
    {'id': 1, 'name': 'Dana Darurat', 'amount': 500000, 'pos_id': 3, 'entry_date': '2026-11-25'},
    {'id': 2, 'name': 'Liburan', 'amount': 300000, 'pos_id': 3, 'entry_date': '2026-11-25'},
    {'id': 3, 'name': 'Liburan', 'amount': -200000, 'pos_id': 3, 'entry_date': '2026-12-08'},
  ];
  return PeriodData(
    period: kPeriod,
    pos: const [kNeed, kWant, kSave],
    budgets: b,
    transactions: t,
    savings: s,
    summary: summarizePeriod(pos: const [kNeed, kWant, kSave], budgets: b, transactions: t, savings: s),
  );
}

class FakePosBudget extends PosBudgetNotifier {
  FakePosBudget(this.initial);
  final PosBudgetState initial;
  final calls = <String>[];
  final saved = <Map<String, Object?>>[];
  Object? reject;

  @override
  PosBudgetState build() => initial;

  @override
  Future<void> fetchAll({int? selectId}) async {}

  @override
  Future<void> step(int offset) async => calls.add('step:$offset');

  @override
  Future<void> select(BudgetPeriodModel period) async => calls.add('select:${period.id}');

  @override
  Future<int> savePeriod({int? id, required DateTime start, required DateTime end, required List<BudgetModel> items}) async {
    if (reject != null) throw reject!;
    saved.add({'id': id, 'start': start, 'end': end, 'items': [for (final i in items) (i.posId, i.categoryId, i.amount)]});
    return 1;
  }

  @override
  Future<List<BudgetModel>> budgetsOf(int periodId) async => const [
        BudgetModel(id: 9, periodId: 6, posId: 1, amount: 1800000),
        BudgetModel(id: 10, periodId: 6, posId: 2, amount: 700000),
        BudgetModel(id: 11, periodId: 6, posId: 1, categoryId: 10, amount: 500000),
      ];

  @override
  Future<void> setBudget({required int posId, int? categoryId, double? amount}) async {
    if (reject != null) throw reject!;
    calls.add('set:$posId:$categoryId:$amount');
  }

  @override
  Future<void> assignPos(int transactionId, int posId) async {
    if (reject != null) throw reject!;
    calls.add('assign:$transactionId:$posId');
  }

  @override
  Future<void> deletePos(int id) async => calls.add('deletePos:$id');

  @override
  Future<void> renamePos(int id, String name) async {
    if (reject != null) throw reject!;
    calls.add('rename:$id:$name');
  }

  @override
  Future<List<CategoryModel>> expenseCategories() async => [
        CategoryModel(id: 10, name: 'Makan', isExpense: true, iconName: 'tag'),
        CategoryModel(id: 11, name: 'Transport', isExpense: true, iconName: 'tag'),
      ];
}
