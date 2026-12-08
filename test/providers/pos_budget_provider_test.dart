import 'package:arthava/models/budget_period_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:flutter_test/flutter_test.dart';

BudgetPeriodModel _p(int id, DateTime s, DateTime e) => BudgetPeriodModel(id: id, start: s, end: e);

void main() {
  group('nextPeriodRange', () {
    test('tanpa periode: hari ini s/d sebulan kurang sehari', () {
      expect(nextPeriodRange(const [], DateTime(2026, 12, 4, 15)), (DateTime(2026, 12, 4), DateTime(2027, 1, 3)));
    });
    test('setelah periode terakhir', () {
      final list = [_p(1, DateTime(2026, 10, 25), DateTime(2026, 11, 24)), _p(2, DateTime(2026, 11, 25), DateTime(2026, 12, 24))];
      expect(nextPeriodRange(list, DateTime(2026, 12, 4)), (DateTime(2026, 12, 25), DateTime(2027, 1, 24)));
    });
    test('mulai 31 Jan: selesai 27 Feb (akhir bulan dipotong lalu kurang sehari)', () {
      final list = [_p(1, DateTime(2027, 1, 1), DateTime(2027, 1, 30))];
      expect(nextPeriodRange(list, DateTime(2027, 1, 5)), (DateTime(2027, 1, 31), DateTime(2027, 2, 27)));
    });
  });

  group('pickInitialPeriod', () {
    final list = [
      _p(3, DateTime(2027, 1, 1), DateTime(2027, 1, 31)),
      _p(2, DateTime(2026, 11, 25), DateTime(2026, 12, 24)),
      _p(1, DateTime(2026, 10, 25), DateTime(2026, 11, 24)),
    ];
    test('periode yang memuat hari ini', () => expect(pickInitialPeriod(list, DateTime(2026, 12, 4))!.id, 2));
    test('tidak ada: periode terakhir yang sudah mulai, lalu yang terdekat', () {
      expect(pickInitialPeriod(list, DateTime(2026, 12, 28))!.id, 2);
      expect(pickInitialPeriod(list, DateTime(2026, 1, 1))!.id, 1); // semua di depan: yang terdekat
      expect(pickInitialPeriod(const [], DateTime(2026, 1, 1)), isNull);
    });
  });
}
