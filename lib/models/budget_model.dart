/// Satu baris anggaran dalam periode: anggaran pos (tanpa kategori) atau batas
/// kategori di dalam pos.
class BudgetModel {
  const BudgetModel({required this.id, required this.periodId, this.posId, this.categoryId, required this.amount});

  final int id;
  final int periodId;
  final int? posId;
  final int? categoryId;
  final double amount;

  factory BudgetModel.fromJson(Map<String, dynamic> json) => BudgetModel(
        id: json['id'] as int,
        periodId: json['period_id'] as int,
        posId: json['pos_id'] as int?,
        categoryId: json['category_id'] as int?,
        amount: (json['amount'] as num).toDouble(),
      );

  Map<String, dynamic> toItem() => {'pos_id': posId, 'category_id': categoryId, 'amount': amount};
}
