import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/services/ai_aggregate.dart';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Alat baca data untuk Tanya AI (function calling). Hanya membaca; semua
/// total dihitung di sini supaya angkanya sama dengan aplikasi.

const kAiMaxRows = 5000;
const _kListDefault = 30;
const _kListMax = 100;
const _groupings = ['hari', 'minggu', 'bulan', 'kategori', 'dompet', 'pos'];
const _kinds = ['pengeluaran', 'pemasukan', 'mutasi', 'semua'];

final _ymd = DateFormat('yyyy-MM-dd');

Map<String, Schema> _filterProps() => {
      'dari': Schema.string(description: 'Tanggal awal inklusif, format YYYY-MM-DD.'),
      'sampai': Schema.string(description: 'Tanggal akhir inklusif, format YYYY-MM-DD.'),
      'jenis': Schema.enumString(
        enumValues: _kinds,
        description: 'pengeluaran, pemasukan, mutasi (pindah ke tabungan/utang), atau semua '
            '(pengeluaran + pemasukan, tanpa mutasi). Default semua.',
      ),
      'kategori': Schema.string(description: 'Nama kategori (opsional).', nullable: true),
      'dompet': Schema.string(description: 'Nama dompet (opsional).', nullable: true),
      'pos': Schema.string(
        description: 'Nama pos (opsional). Pakai "$kUnassignedPos" untuk pengeluaran tanpa pos.',
        nullable: true,
      ),
      'kata_kunci': Schema.string(description: 'Kata yang dicari di catatan (opsional).', nullable: true),
    };

List<Tool> aiTools() => [
      Tool(functionDeclarations: [
        FunctionDeclaration(
          'cari_transaksi',
          'Daftar transaksi user dalam rentang tanggal, dengan filter opsional. '
              'Mengembalikan jumlah dan total semua yang cocok walau daftarnya dipotong.',
          Schema.object(
            properties: {
              ..._filterProps(),
              'batas': Schema.integer(description: 'Jumlah baris maksimal (default 30, maksimal 100).', nullable: true),
            },
            requiredProperties: ['dari', 'sampai'],
          ),
        ),
        FunctionDeclaration(
          'ringkas_transaksi',
          'Total transaksi dalam rentang tanggal, dikelompokkan per hari, minggu, bulan, '
              'kategori, dompet, atau pos. Pakai ini untuk semua pertanyaan "berapa".',
          Schema.object(
            properties: {
              ..._filterProps(),
              'jenis': Schema.enumString(
                enumValues: _kinds,
                description: 'Default pengeluaran. Pakai pemasukan untuk total pemasukan; '
                    'semua menjumlah pengeluaran + pemasukan (jarang berguna).',
              ),
              'kelompokkan': Schema.enumString(enumValues: _groupings, description: 'Dasar pengelompokan.'),
            },
            requiredProperties: ['dari', 'sampai', 'kelompokkan'],
          ),
        ),
        FunctionDeclaration(
          'status_anggaran',
          'Status periode anggaran yang mencakup tanggal: anggaran, terpakai, dan sisa per pos.',
          Schema.object(
            properties: {
              'tanggal': Schema.string(description: 'YYYY-MM-DD, default hari ini.', nullable: true),
            },
          ),
        ),
        FunctionDeclaration(
          'posisi_keuangan',
          'Saldo tiap dompet, tabungan, utang/piutang aktif, target, dan tagihan/pemasukan '
              'rutin 30 hari ke depan.',
          Schema.object(properties: {}),
        ),
      ]),
    ];

/// Supabase (PostgREST) memotong tiap respons di max_rows (1000) walau
/// `.limit()` lebih besar, jadi ambil per halaman sampai halaman pendek atau [limit].
Future<List<Map<String, dynamic>>> fetchPaged(
  Future<List<Map<String, dynamic>>> Function(int from, int to) page, {
  required int limit,
  int pageSize = 1000,
}) async {
  final all = <Map<String, dynamic>>[];
  while (all.length < limit) {
    final from = all.length;
    final to = (from + pageSize).clamp(0, limit) - 1;
    final rows = await page(from, to);
    all.addAll(rows);
    if (rows.length < to - from + 1) break;
  }
  return all;
}

class AiRefs {
  const AiRefs({required this.wallets, required this.categories, required this.pos});

  final List<String> wallets;
  final List<String> categories;
  final List<String> pos;
}

abstract class AiDataSource {
  /// Baris `transactions` dalam rentang, join `categories(name,is_expense)`,
  /// `wallets(name)`, `pos(name)`, urut tanggal menaik.
  Future<List<Map<String, dynamic>>> transactions(DateTime dari, DateTime sampai, {int limit = kAiMaxRows});

  Future<AiRefs> refs();

  Future<PeriodData?> period(DateTime date);

  Future<Map<String, dynamic>> position();
}

class SupabaseAiDataSource implements AiDataSource {
  SupabaseAiDataSource(this.db);

  final SupabaseClient db;

  String get _uid => db.auth.currentUser!.id;

  @override
  Future<List<Map<String, dynamic>>> transactions(DateTime dari, DateTime sampai, {int limit = kAiMaxRows}) async {
    return fetchPaged(
      (from, to) async => List<Map<String, dynamic>>.from(await db
          .from('transactions')
          .select('date, amount, note, categories(name, is_expense), wallets(name), pos(name)')
          .eq('user_id', _uid)
          .gte('date', _ymd.format(dari))
          .lte('date', _ymd.format(sampai))
          .order('date', ascending: true)
          .order('id', ascending: true)
          .range(from, to)),
      limit: limit,
    );
  }

  @override
  Future<AiRefs> refs() async {
    final results = await Future.wait([
      db.from('wallets').select('name').eq('user_id', _uid).order('name', ascending: true),
      db.from('categories').select('name').or('user_id.eq.$_uid,user_id.is.null').order('name', ascending: true),
      db.from('pos').select('name').eq('user_id', _uid).order('sort_order', ascending: true),
    ]);
    List<String> names(List<dynamic> rows) => [for (final r in rows) r['name'].toString()];
    return AiRefs(
      wallets: names(results[0]),
      categories: names(results[1]).toSet().toList(),
      pos: names(results[2]),
    );
  }

  @override
  Future<PeriodData?> period(DateTime date) => loadPeriodDataFor(db, date);

  @override
  Future<Map<String, dynamic>> position() async {
    final today = DateTime.now();
    final horizon = _ymd.format(DateTime(today.year, today.month, today.day + 30));
    final results = await Future.wait([
      db.from('wallets').select('name, balance, min_balance').eq('user_id', _uid).order('name', ascending: true),
      db.from('savings').select('name, amount').eq('user_id', _uid),
      db.from('debts').select('name, type, remaining_amount, due_date').eq('user_id', _uid).eq('status', 'active'),
      db.from('targets').select('name, target_amount, saved_amount, deadline').eq('user_id', _uid),
      db
          .from('recurring_transactions')
          .select('note, amount, next_run_date, categories(name, is_expense)')
          .eq('user_id', _uid)
          .eq('is_active', true)
          .lte('next_run_date', horizon)
          .order('next_run_date', ascending: true),
    ]);
    final savings = <String, double>{};
    for (final r in results[1]) {
      final name = r['name'].toString();
      savings[name] = (savings[name] ?? 0) + (r['amount'] as num).toDouble();
    }
    return {
      'dompet': [
        for (final r in results[0])
          {'nama': r['name'], 'saldo': _int(r['balance']), 'saldo_minimal': _int(r['min_balance'])},
      ],
      'tabungan': [for (final e in savings.entries) {'nama': e.key, 'jumlah': e.value.round()}],
      'utang_piutang_aktif': [
        for (final r in results[2])
          {'nama': r['name'], 'jenis': r['type'], 'sisa': _int(r['remaining_amount']), 'jatuh_tempo': r['due_date']},
      ],
      'target': [
        for (final r in results[3])
          {
            'nama': r['name'],
            'target': _int(r['target_amount']),
            'terkumpul': _int(r['saved_amount']),
            'tenggat': r['deadline'],
          },
      ],
      'rutin_30_hari': [
        for (final r in results[4])
          {
            'catatan': r['note'],
            'kategori': r['categories']?['name'],
            'jenis': (r['categories']?['is_expense'] as bool? ?? true) ? 'pengeluaran' : 'pemasukan',
            'nominal': _int(r['amount']),
            'tanggal': r['next_run_date'],
          },
      ],
    };
  }
}

int _int(Object? v) => (v as num? ?? 0).round();

class _ToolError implements Exception {
  const _ToolError(this.message);

  final String message;
}

/// Menjalankan alat berdasarkan nama. Tidak pernah melempar; kesalahan jadi
/// `{'error': ...}` supaya AI bisa menjelaskan atau bertanya balik.
class AiToolRunner {
  AiToolRunner(this.source);

  final AiDataSource source;
  AiRefs? _refs;

  Future<Map<String, Object?>> run(String name, Map<String, Object?> args) async {
    try {
      return switch (name) {
        'cari_transaksi' => await _search(args),
        'ringkas_transaksi' => await _summarize(args),
        'status_anggaran' => await _budget(args),
        'posisi_keuangan' => await source.position(),
        _ => {'error': 'Alat "$name" tidak dikenal.'},
      };
    } on _ToolError catch (e) {
      return {'error': e.message};
    } catch (e) {
      debugPrint('AI tool $name gagal: $e');
      return {'error': 'Gagal mengambil data. Coba lagi nanti.'};
    }
  }

  DateTime _date(Object? value, String field) {
    final s = value?.toString() ?? '';
    final ok = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s);
    final d = ok ? DateTime.tryParse(s) : null;
    if (d == null) throw _ToolError('"$field" harus tanggal dengan format YYYY-MM-DD, bukan "$s".');
    return d;
  }

  (DateTime, DateTime) _range(Map<String, Object?> args) {
    final dari = _date(args['dari'], 'dari');
    final sampai = _date(args['sampai'], 'sampai');
    if (dari.isAfter(sampai)) throw const _ToolError('"dari" tidak boleh setelah "sampai".');
    return (dari, sampai);
  }

  String? _name(Object? value, List<String> names, String label, {List<String> extra = const []}) {
    final s = value?.toString().trim();
    if (s == null || s.isEmpty) return null;
    final all = [...names, ...extra];
    final hit = resolveName(s, all);
    if (hit == null) {
      throw _ToolError('$label "$s" tidak ditemukan. Yang ada: ${all.join(', ')}.');
    }
    return hit;
  }

  Future<AiFilter> _filter(Map<String, Object?> args, {String defaultJenis = 'semua'}) async {
    final refs = _refs ??= await source.refs();
    final jenis = args['jenis']?.toString() ?? defaultJenis;
    if (!_kinds.contains(jenis)) throw _ToolError('"jenis" harus salah satu: ${_kinds.join(', ')}.');
    return AiFilter(
      jenis: jenis,
      kategori: _name(args['kategori'], refs.categories, 'Kategori'),
      dompet: _name(args['dompet'], refs.wallets, 'Dompet'),
      pos: _name(args['pos'], refs.pos, 'Pos', extra: const [kUnassignedPos]),
      kataKunci: args['kata_kunci']?.toString(),
    );
  }

  Future<(List<AiTxn>, bool, AiFilter)> _load(Map<String, Object?> args, {String defaultJenis = 'semua'}) async {
    final (dari, sampai) = _range(args);
    final filter = await _filter(args, defaultJenis: defaultJenis);
    final rows = await source.transactions(dari, sampai, limit: kAiMaxRows);
    final txns = rows.map(AiTxn.fromRow).where(filter.matches).toList();
    return (txns, rows.length >= kAiMaxRows, filter);
  }

  static int _sum(Iterable<AiTxn> txns) => txns.fold<double>(0, (a, t) => a + t.amount).round();

  Future<Map<String, Object?>> _search(Map<String, Object?> args) async {
    final (txns, truncated, _) = await _load(args);
    final limit = ((args['batas'] as num?)?.toInt() ?? _kListDefault).clamp(1, _kListMax);
    return {
      'dari': args['dari'],
      'sampai': args['sampai'],
      'jumlah': txns.length,
      'total': _sum(txns),
      'total_pengeluaran': _sum(txns.where((t) => t.kind == AiKind.pengeluaran)),
      'total_pemasukan': _sum(txns.where((t) => t.kind == AiKind.pemasukan)),
      'terpotong': truncated,
      'transaksi': [
        for (final t in txns.take(limit))
          {
            'tanggal': _ymd.format(t.date),
            'jenis': t.kind.name,
            'nominal': t.amount.round(),
            'kategori': t.category,
            'dompet': t.wallet,
            'pos': t.pos,
            'catatan': t.note,
          },
      ],
    };
  }

  Future<Map<String, Object?>> _summarize(Map<String, Object?> args) async {
    final by = args['kelompokkan']?.toString() ?? '';
    if (!_groupings.contains(by)) throw _ToolError('"kelompokkan" harus salah satu: ${_groupings.join(', ')}.');
    final (txns, truncated, filter) = await _load(args, defaultJenis: 'pengeluaran');
    return {
      'dari': args['dari'],
      'sampai': args['sampai'],
      'kelompokkan': by,
      'jenis': filter.jenis,
      'total': _sum(txns),
      'jumlah': txns.length,
      'terpotong': truncated,
      'kelompok': [
        for (final g in groupTxns(txns, by))
          {'nama': g.key, 'total': g.total.round(), 'jumlah': g.count, 'persen': g.percent},
      ],
    };
  }

  Future<Map<String, Object?>> _budget(Map<String, Object?> args) async {
    final raw = args['tanggal'];
    final date = raw == null || raw.toString().isEmpty ? DateTime.now() : _date(raw, 'tanggal');
    final data = await source.period(date);
    if (data == null) return {'info': 'tidak ada periode anggaran untuk ${_ymd.format(date)}'};
    final s = data.summary;
    return {
      'periode': {'label': data.period.label, 'mulai': _ymd.format(data.period.start), 'selesai': _ymd.format(data.period.end)},
      'anggaran_belanja': s.spendBudget.round(),
      'terpakai': s.spent.round(),
      'sisa_belanja': s.remaining.round(),
      'belum_diberi_pos': s.unassigned.round(),
      'pos': [
        for (final i in s.items)
          {
            'nama': i.pos.name,
            'jenis': i.pos.kind == PosKind.save ? 'menabung' : 'belanja',
            'anggaran': i.budget?.round(),
            'terpakai': i.used.round(),
            'sisa': i.left?.round(),
          },
      ],
    };
  }
}
