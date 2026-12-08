import 'package:arthava/services/ai_aggregate.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> row(String date, num amount, String cat, bool expense,
        {String? note, String? wallet = 'BCA', String? pos}) =>
    {
      'date': date,
      'amount': amount,
      'note': note,
      'categories': {'name': cat, 'is_expense': expense},
      'wallets': wallet == null ? null : {'name': wallet},
      'pos': pos == null ? null : {'name': pos},
    };

void main() {
  test('fromRow: setoran tabungan dan bayar utang jadi mutasi', () {
    final saving = AiTxn.fromRow(row('2026-12-08', 20000, 'Tabungan', true, note: '[SAVING_ID:3] setor'));
    expect(saving.kind, AiKind.mutasi);
    expect(saving.note, 'setor');
    final debt = AiTxn.fromRow(row('2026-12-08', 10000, 'Utang', false, note: 'Pinjam [DEBT_ID:4]'));
    expect(debt.kind, AiKind.mutasi);
    expect(debt.note, 'Pinjam');
    final food = AiTxn.fromRow(row('2026-12-08', 15000, 'Makanan', true, pos: 'Kebutuhan'));
    expect(food.kind, AiKind.pengeluaran);
    expect(food.pos, 'Kebutuhan');
    expect(food.wallet, 'BCA');
  });

  test('filter semua tidak memuat mutasi', () {
    final txns = [
      row('2026-12-08', 50000, 'Makanan', true),
      row('2026-12-08', 100000, 'Gaji', false),
      row('2026-12-08', 20000, 'Tabungan', true, note: '[SAVING_ID:1]'),
    ].map(AiTxn.fromRow).toList();
    expect(txns.where(const AiFilter().matches).length, 2);
    expect(txns.where(const AiFilter(jenis: 'mutasi').matches).length, 1);
    expect(txns.where(const AiFilter(jenis: 'pengeluaran').matches).single.amount, 50000);
  });

  test('filter pos Belum diberi pos dan kata kunci', () {
    final txns = [
      row('2026-12-08', 30000, 'Makanan', true, pos: 'Kebutuhan', note: 'Nasi Padang'),
      row('2026-12-08', 20000, 'Jajan', true, note: 'kopi'),
    ].map(AiTxn.fromRow).toList();
    expect(txns.where(const AiFilter(pos: kUnassignedPos).matches).single.category, 'Jajan');
    expect(txns.where(const AiFilter(kataKunci: 'padang').matches).single.amount, 30000);
  });

  test('group pos: tanpa pos jadi Belum diberi pos', () {
    final txns = [
      row('2026-12-08', 30000, 'Makanan', true, pos: 'Kebutuhan'),
      row('2026-12-08', 20000, 'Jajan', true),
    ].map(AiTxn.fromRow).toList();
    final g = groupTxns(txns, 'pos');
    expect(g.map((e) => (e.key, e.total, e.count, e.percent)).toList(), [
      ('Kebutuhan', 30000.0, 1, 60.0),
      (kUnassignedPos, 20000.0, 1, 40.0),
    ]);
  });

  test('group hari urut tanggal', () {
    final txns = [
      row('2026-12-08', 1000, 'Makanan', true),
      row('2026-12-06', 2000, 'Makanan', true),
      row('2026-12-06', 3000, 'Makanan', true),
    ].map(AiTxn.fromRow).toList();
    final g = groupTxns(txns, 'hari');
    expect(g.map((e) => e.key).toList(), ['2026-12-06', '2026-12-08']);
    expect(g.map((e) => e.count).toList(), [2, 1]);
  });

  test('group minggu mulai Senin, bulan YYYY-MM', () {
    final txns = [row('2026-12-06', 1000, 'Makanan', true)].map(AiTxn.fromRow).toList();
    expect(groupTxns(txns, 'minggu').single.key, '2026-11-30');
    expect(groupTxns(txns, 'bulan').single.key, '2026-12');
  });

  test('resolveName: persis, awalan unik, ambigu, tidak ada', () {
    const names = ['Kebutuhan', 'Keinginan'];
    expect(resolveName('kebutuhan', names), 'Kebutuhan');
    expect(resolveName('Kebu', names), 'Kebutuhan');
    expect(resolveName('Ke', names), isNull);
    expect(resolveName('Hib', names), isNull);
  });
}
