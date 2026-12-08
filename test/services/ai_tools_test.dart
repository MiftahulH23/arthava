import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/services/ai_tools.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../helpers/fake_pos_budget.dart';

/// Transaksi periode contoh (fake_pos_budget) dalam bentuk join yang dipakai
/// alat AI: pos_id → pos{name}, plus dompet.
List<Map<String, dynamic>> _rowsFrom(PeriodData data) {
  final names = {for (final p in data.pos) p.id: p.name};
  return [
    for (final t in data.transactions)
      {
        ...t,
        'wallets': {'name': 'BCA'},
        'pos': t['pos_id'] == null ? null : {'name': names[t['pos_id']]},
      },
  ];
}

class _FakeSource implements AiDataSource {
  _FakeSource(this.rows, {this.periodData});

  final List<Map<String, dynamic>> rows;
  final PeriodData? periodData;
  final calls = <(DateTime, DateTime)>[];

  @override
  Future<List<Map<String, dynamic>>> transactions(DateTime dari, DateTime sampai, {int limit = 5000}) async {
    calls.add((dari, sampai));
    return rows.where((r) {
      final d = DateTime.parse(r['date'] as String);
      return !d.isBefore(dari) && !d.isAfter(sampai);
    }).take(limit).toList();
  }

  @override
  Future<AiRefs> refs() async => const AiRefs(
        wallets: ['BCA'],
        categories: ['Makan', 'Transport', 'Tagihan', 'Hiburan'],
        pos: ['Kebutuhan', 'Keinginan', 'Tabungan'],
      );

  @override
  Future<PeriodData?> period(DateTime date) async => periodData;

  @override
  Future<Map<String, dynamic>> position() async => {'wallets': [{'name': 'BCA', 'balance': 1000}]};
}

Map<String, Object?> _group(Map<String, Object?> res, String name) =>
    (res['kelompok'] as List).cast<Map<String, Object?>>().firstWhere((g) => g['nama'] == name);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  final data = samplePeriodData();
  final range = {'dari': '2026-11-25', 'sampai': '2026-12-24'};

  test('ringkas per pos sama dengan summarizePeriod', () async {
    final runner = AiToolRunner(_FakeSource(_rowsFrom(data)));
    final res = await runner.run('ringkas_transaksi', {...range, 'jenis': 'pengeluaran', 'kelompokkan': 'pos'});
    final need = data.summary.items.firstWhere((i) => i.pos.name == 'Kebutuhan');
    expect(_group(res, 'Kebutuhan')['total'], need.used.round());
    expect(_group(res, 'Belum diberi pos')['total'], data.summary.unassigned.round());
    expect(res['total'], data.summary.spent.round());
  });

  test('filter pos + kelompok kategori hanya berisi kategori pos itu', () async {
    final runner = AiToolRunner(_FakeSource(_rowsFrom(data)));
    final res = await runner.run('ringkas_transaksi', {...range, 'pos': 'kebutuhan', 'kelompokkan': 'kategori'});
    final names = (res['kelompok'] as List).map((g) => (g as Map)['nama']).toList();
    expect(names, ['Makan', 'Transport', 'Tagihan']);
  });

  test('cari: batas 2 dari 5 baris, jumlah dan total tetap semua', () async {
    final runner = AiToolRunner(_FakeSource(_rowsFrom(data)));
    final res = await runner.run('cari_transaksi', {...range, 'batas': 2});
    expect(res['jumlah'], 5);
    expect((res['transaksi'] as List).length, 2);
    expect(res['total_pengeluaran'], 2875000);
    expect(res['terpotong'], false);
  });

  test('batas di atas 100 dipotong ke 100', () async {
    final rows = [
      for (var i = 0; i < 120; i++)
        {'date': '2026-12-01', 'amount': 1000, 'note': '', 'categories': {'name': 'Makan', 'is_expense': true}},
    ];
    final res = await AiToolRunner(_FakeSource(rows)).run('cari_transaksi', {...range, 'batas': 500});
    expect((res['transaksi'] as List).length, 100);
    expect(res['jumlah'], 120);
  });

  test('pos tidak dikenal → error berisi daftar nama', () async {
    final res = await AiToolRunner(_FakeSource(_rowsFrom(data)))
        .run('ringkas_transaksi', {...range, 'pos': 'Hiburan', 'kelompokkan': 'kategori'});
    expect(res['error'], allOf(contains('Kebutuhan'), contains('Keinginan')));
  });

  test('tanggal salah format → error', () async {
    final res = await AiToolRunner(_FakeSource(const [])).run('cari_transaksi', {'dari': 'kemarin', 'sampai': '2026-12-08'});
    expect(res['error'], contains('YYYY-MM-DD'));
  });

  test('dari > sampai → error', () async {
    final res = await AiToolRunner(_FakeSource(const [])).run('cari_transaksi', {'dari': '2026-12-08', 'sampai': '2026-12-01'});
    expect(res['error'], isNotNull);
  });

  test('alat tak dikenal → error', () async {
    final res = await AiToolRunner(_FakeSource(const [])).run('hapus_semua', {});
    expect(res['error'], isNotNull);
  });

  test('status_anggaran tanpa periode → info', () async {
    final res = await AiToolRunner(_FakeSource(const [])).run('status_anggaran', {'tanggal': '2026-12-08'});
    expect(res['info'], contains('tidak ada periode'));
  });

  test('status_anggaran memakai angka summary periode', () async {
    final res = await AiToolRunner(_FakeSource(const [], periodData: data)).run('status_anggaran', {});
    expect(res['terpakai'], data.summary.spent.round());
    expect(res['belum_diberi_pos'], data.summary.unassigned.round());
    final need = (res['pos'] as List).cast<Map>().firstWhere((p) => p['nama'] == 'Kebutuhan');
    expect(need['anggaran'], 2000000);
  });

  test('deklarasi berisi 4 alat', () {
    expect(aiTools().single.functionDeclarations!.map((f) => f.name).toList(),
        ['cari_transaksi', 'ringkas_transaksi', 'status_anggaran', 'posisi_keuangan']);
  });

  test('ringkas tanpa jenis = pengeluaran saja (pemasukan tidak masuk Belum diberi pos)', () async {
    final rows = [
      ..._rowsFrom(data),
      {'date': '2026-12-01', 'amount': 5000000, 'note': 'gaji', 'categories': {'name': 'Gaji', 'is_expense': false}},
    ];
    final res = await AiToolRunner(_FakeSource(rows)).run('ringkas_transaksi', {...range, 'kelompokkan': 'pos'});
    expect(res['jenis'], 'pengeluaran');
    expect(res['total'], data.summary.spent.round());
    expect(_group(res, 'Belum diberi pos')['total'], data.summary.unassigned.round());
  });

  group('fetchPaged (batas max_rows Supabase 1000/permintaan)', () {
    Future<List<Map<String, dynamic>>> Function(int, int) source(int available, List<(int, int)> calls) =>
        (from, to) async {
          calls.add((from, to));
          final end = (to + 1).clamp(0, available);
          final capped = end - from > 1000 ? from + 1000 : end; // server memotong di 1000
          return [for (var i = from; i < capped; i++) {'i': i}];
        };

    test('mengambil semua halaman sampai halaman pendek', () async {
      final calls = <(int, int)>[];
      final rows = await fetchPaged(source(2500, calls), limit: 5000);
      expect(rows.length, 2500);
      expect(calls, [(0, 999), (1000, 1999), (2000, 2999)]);
    });

    test('berhenti di limit', () async {
      final calls = <(int, int)>[];
      final rows = await fetchPaged(source(9000, calls), limit: 5000);
      expect(rows.length, 5000);
      expect(calls.last, (4000, 4999));
    });
  });
}
