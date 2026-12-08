import 'package:arthava/models/pos_model.dart';
import 'package:arthava/models/recurring_transaction_model.dart';
import 'package:arthava/models/saving_model.dart';
import 'package:arthava/models/transaction_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PosModel.fromJson membaca kolom pos', () {
    final p = PosModel.fromJson({'id': 3, 'name': 'Tabungan', 'kind': 'save', 'sort_order': 2});
    expect(p.id, 3);
    expect(p.name, 'Tabungan');
    expect(p.kind, PosKind.save);
    expect(p.sortOrder, 2);
  });

  test('kind tak dikenal dan sort_order kosong jatuh ke spend dan 0', () {
    final p = PosModel.fromJson({'id': 1, 'name': 'X', 'kind': 'lain'});
    expect(p.kind, PosKind.spend);
    expect(p.sortOrder, 0);
  });

  test('model transaksi, tabungan, rutin membaca pos_id dan tanpa pos_id', () {
    final trx = {'id': 1, 'user_id': 'u', 'category_id': 2, 'amount': 5, 'date': '2026-12-01'};
    expect(TransactionModel.fromJson(trx).posId, isNull);
    expect(TransactionModel.fromJson({...trx, 'pos_id': 7}).posId, 7);

    final saving = {'id': 1, 'user_id': 'u', 'name': 'A', 'amount': 5, 'created_at': '2026-12-01T20:00:00Z'};
    expect(SavingModel.fromJson(saving).posId, isNull);
    expect(SavingModel.fromJson(saving).entryDate, DateTime(2026, 12, 1));
    final withPos = SavingModel.fromJson({...saving, 'pos_id': 9, 'entry_date': '2026-11-30'});
    expect(withPos.posId, 9);
    expect(withPos.entryDate, DateTime(2026, 11, 30));

    final rec = {
      'id': 1, 'user_id': 'u', 'category_id': 2, 'amount': 5, 'frequency': 'Bulanan',
      'start_date': '2026-12-01', 'next_run_date': '2026-12-01', 'is_active': true,
    };
    expect(RecurringTransactionModel.fromJson(rec).posId, isNull);
    expect(RecurringTransactionModel.fromJson({...rec, 'pos_id': 4}).posId, 4);
  });
}
