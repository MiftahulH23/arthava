import 'package:arthava/core/transaction_tags.dart';
import 'package:arthava/models/budget_model.dart';
import 'package:arthava/models/pos_model.dart';

/// Pengeluaran satu kategori di satu pos, dengan batas opsional.
class CategoryUse {
  const CategoryUse({required this.categoryId, required this.name, required this.spent, this.limit});

  final int categoryId;
  final String name;
  final double spent;
  final double? limit;
}

class PosSummary {
  const PosSummary({
    required this.pos,
    this.budget,
    required this.used,
    this.categories = const [],
    this.savings = const {},
  });

  final PosModel pos;

  /// Anggaran pos periode ini; null bila tidak diberi.
  final double? budget;

  /// Belanja: pengeluaran terhitung. Menabung: setor − ambil (boleh minus).
  final double used;
  final List<CategoryUse> categories;

  /// Menabung: terkumpul per nama tabungan.
  final Map<String, double> savings;

  double? get left => budget == null ? null : budget! - used;
  bool get isOver => pos.kind == PosKind.spend && budget != null && used > budget!;
}

class PeriodSummary {
  const PeriodSummary({
    required this.spendBudget,
    required this.spent,
    required this.unassigned,
    required this.items,
  });

  /// Total anggaran pos Belanja (+ batas kategori di pos Belanja tanpa anggaran).
  final double spendBudget;

  /// Semua pengeluaran terhitung, termasuk yang belum diberi pos.
  final double spent;
  final double unassigned;
  final List<PosSummary> items;

  double get remaining => spendBudget - spent;
  int get overCount => items.where((i) => i.isOver).length;
}

/// Pengeluaran sungguhan: kategori pengeluaran, bukan mutasi tabungan/utang.
bool isCountedExpense(Map<String, dynamic> t) {
  final note = t['note']?.toString();
  if ((note ?? '').contains('[SAVING_ID:') || isDebtMutation(note)) return false;
  return (t['categories']?['is_expense'] as bool?) ?? false;
}

/// [transactions] dan [savings] sudah dibatasi tanggal periode oleh query.
PeriodSummary summarizePeriod({
  required List<PosModel> pos,
  required List<BudgetModel> budgets,
  required List<Map<String, dynamic>> transactions,
  required List<Map<String, dynamic>> savings,
}) {
  final sorted = [...pos]..sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : a.id.compareTo(b.id));
  var spent = 0.0;
  var unassigned = 0.0;
  final usedByPos = <int, double>{};
  final byCat = <int, Map<int, double>>{};
  final catNames = <int, String>{};
  for (final t in transactions) {
    if (!isCountedExpense(t)) continue;
    final amount = (t['amount'] as num).toDouble();
    spent += amount;
    final posId = t['pos_id'] as int?;
    if (posId == null) {
      unassigned += amount;
      continue;
    }
    usedByPos[posId] = (usedByPos[posId] ?? 0) + amount;
    final cat = t['category_id'] as int?;
    if (cat == null) continue;
    catNames[cat] = t['categories']?['name']?.toString() ?? 'Kategori';
    final m = byCat.putIfAbsent(posId, () => {});
    m[cat] = (m[cat] ?? 0) + amount;
  }

  final savingsByPos = <int, Map<String, double>>{};
  for (final s in savings) {
    final posId = s['pos_id'] as int?;
    if (posId == null) continue;
    final m = savingsByPos.putIfAbsent(posId, () => {});
    final name = s['name'].toString();
    m[name] = (m[name] ?? 0) + (s['amount'] as num).toDouble();
  }

  var spendBudget = 0.0;
  final items = <PosSummary>[];
  for (final p in sorted) {
    final own = budgets.where((b) => b.posId == p.id);
    final posBudget = own.where((b) => b.categoryId == null).firstOrNull?.amount;
    if (p.kind == PosKind.save) {
      final perSaving = savingsByPos[p.id] ?? const <String, double>{};
      items.add(PosSummary(
        pos: p,
        budget: posBudget,
        used: perSaving.values.fold(0.0, (a, b) => a + b),
        savings: perSaving,
      ));
      continue;
    }
    final limits = {for (final b in own) if (b.categoryId != null) b.categoryId!: b.amount};
    spendBudget += posBudget ?? limits.values.fold(0.0, (a, b) => a + b);
    final spentByCat = byCat[p.id] ?? const <int, double>{};
    final cats = [
      for (final id in {...spentByCat.keys, ...limits.keys})
        CategoryUse(categoryId: id, name: catNames[id] ?? 'Kategori', spent: spentByCat[id] ?? 0, limit: limits[id]),
    ]..sort((a, b) => b.spent.compareTo(a.spent));
    items.add(PosSummary(pos: p, budget: posBudget, used: usedByPos[p.id] ?? 0, categories: cats));
  }

  return PeriodSummary(spendBudget: spendBudget, spent: spent, unassigned: unassigned, items: items);
}
