import 'package:intl/intl.dart';

/// Periode anggaran dengan tanggal mulai dan selesai (keduanya termasuk).
class BudgetPeriodModel {
  const BudgetPeriodModel({required this.id, required this.start, required this.end, this.isMigrated = false});

  final int id;
  final DateTime start;
  final DateTime end;
  final bool isMigrated;

  factory BudgetPeriodModel.fromJson(Map<String, dynamic> json) => BudgetPeriodModel(
        id: json['id'] as int,
        start: DateTime.parse(json['start_date'] as String),
        end: DateTime.parse(json['end_date'] as String),
        isMigrated: (json['is_migrated'] as bool?) ?? false,
      );

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  bool contains(DateTime date) {
    final d = _day(date);
    return !d.isBefore(_day(start)) && !d.isAfter(_day(end));
  }

  /// Hari tersisa termasuk hari ini; 0 bila periode sudah lewat.
  int daysLeft(DateTime today) {
    final t = _day(today);
    if (t.isAfter(_day(end))) return 0;
    return _day(end).difference(t.isBefore(_day(start)) ? _day(start) : t).inDays + 1;
  }

  /// "25 Nov – 24 Des 2026"; tahun mulai ditulis bila berbeda.
  String get label {
    final f = DateFormat('d MMM', 'id_ID');
    final y = DateFormat('d MMM yyyy', 'id_ID');
    return '${start.year == end.year ? f.format(start) : y.format(start)} – ${y.format(end)}';
  }
}
