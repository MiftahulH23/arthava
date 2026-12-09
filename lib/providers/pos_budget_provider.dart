import 'package:arthava/core/money_rejection.dart';
import 'package:arthava/models/budget_model.dart';
import 'package:arthava/models/budget_period_model.dart';
import 'package:arthava/models/category_model.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/services/pos_budget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:arthava/services/supabase_paging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// [d] + 1 bulan, tanggal dipotong ke akhir bulan tujuan (31 Jan → 28 Feb).
DateTime _addMonth(DateTime d) {
  final last = DateTime(d.year, d.month + 2, 0).day;
  return DateTime(d.year, d.month + 1, d.day > last ? last : d.day);
}

/// Saran periode baru: sehari setelah periode terakhir (atau hari ini),
/// selesai sebulan kemudian kurang sehari.
(DateTime, DateTime) nextPeriodRange(List<BudgetPeriodModel> periods, DateTime today) {
  final latest = periods.fold<DateTime?>(null, (m, p) => m == null || p.end.isAfter(m) ? p.end : m);
  final start = latest == null ? _day(today) : _day(latest).add(const Duration(days: 1));
  return (start, _addMonth(start).subtract(const Duration(days: 1)));
}

/// Periode yang memuat hari ini; kalau tidak ada, yang terakhir sudah mulai;
/// kalau semua di masa depan, yang terdekat (paling awal).
BudgetPeriodModel? pickInitialPeriod(List<BudgetPeriodModel> periods, DateTime today) {
  if (periods.isEmpty) return null;
  final sorted = [...periods]..sort((a, b) => b.start.compareTo(a.start));
  return sorted.where((p) => p.contains(today)).firstOrNull ??
      sorted.where((p) => !p.start.isAfter(_day(today))).firstOrNull ??
      sorted.last;
}

/// Isi satu periode: anggaran, data mentah, dan ringkasannya.
class PeriodData {
  const PeriodData({
    required this.period,
    required this.pos,
    required this.budgets,
    required this.transactions,
    required this.savings,
    required this.summary,
  });

  final BudgetPeriodModel period;
  final List<PosModel> pos;
  final List<BudgetModel> budgets;

  /// `id, amount, date, note, category_id, pos_id, categories(name, is_expense)`.
  final List<Map<String, dynamic>> transactions;

  /// Baris `savings` berpos dalam periode: `id, name, amount, pos_id, entry_date`.
  final List<Map<String, dynamic>> savings;
  final PeriodSummary summary;
}

final _ymd = DateFormat('yyyy-MM-dd');

Future<PeriodData> loadPeriodData(SupabaseClient db, BudgetPeriodModel period) async {
  final userId = db.auth.currentUser!.id;
  final start = _ymd.format(period.start), end = _ymd.format(period.end);
  final results = await Future.wait<dynamic>([
    db.from('pos').select().eq('user_id', userId).order('sort_order', ascending: true).order('id', ascending: true),
    db.from('budgets').select().eq('period_id', period.id),
    fetchAllPages(
      (from, to) => db
          .from('transactions')
          .select('id, amount, date, note, category_id, pos_id, categories(name, is_expense)')
          .eq('user_id', userId)
          .gte('date', start)
          .lte('date', end)
          .order('date', ascending: false)
          .order('id', ascending: false)
          .range(from, to),
    ),
    db
        .from('savings')
        .select('id, name, amount, pos_id, entry_date')
        .eq('user_id', userId)
        .not('pos_id', 'is', null)
        .gte('entry_date', start)
        .lte('entry_date', end)
        .order('entry_date', ascending: false)
        .order('id', ascending: false),
  ]);
  final pos = (results[0] as List).map((e) => PosModel.fromJson(e)).toList();
  final budgets = (results[1] as List).map((e) => BudgetModel.fromJson(e)).toList();
  final trx = List<Map<String, dynamic>>.from(results[2] as List);
  final savings = List<Map<String, dynamic>>.from(results[3] as List);
  return PeriodData(
    period: period,
    pos: pos,
    budgets: budgets,
    transactions: trx,
    savings: savings,
    summary: summarizePeriod(pos: pos, budgets: budgets, transactions: trx, savings: savings),
  );
}

/// Periode yang memuat [date] beserta isinya, atau null (Beranda, form transaksi).
Future<PeriodData?> loadPeriodDataFor(SupabaseClient db, DateTime date) async {
  final d = _ymd.format(date);
  final row = await db
      .from('budget_periods')
      .select()
      .eq('user_id', db.auth.currentUser!.id)
      .lte('start_date', d)
      .gte('end_date', d)
      .maybeSingle();
  if (row == null) return null;
  return loadPeriodData(db, BudgetPeriodModel.fromJson(row));
}

/// Info sisa pos di form transaksi, per tanggal (tanpa jam).
final posPeriodDataProvider = FutureProvider.autoDispose.family<PeriodData?, DateTime>((ref, date) async {
  try {
    return await loadPeriodDataFor(Supabase.instance.client, date);
  } catch (e) {
    debugPrint('Error periode anggaran: $e');
    return null;
  }
});

class PosBudgetState {
  const PosBudgetState({this.periods = const [], this.data, this.isLoading = true, this.allPos = const []});

  /// Urut mulai terbaru dulu.
  final List<BudgetPeriodModel> periods;
  final PeriodData? data;
  final bool isLoading;

  /// Pos user, juga saat belum ada periode (form periode pertama, pos baru).
  final List<PosModel> allPos;

  List<PosModel> get pos => data?.pos ?? allPos;

  BudgetPeriodModel? get selected => data?.period;
}

class PosBudgetNotifier extends AutoDisposeNotifier<PosBudgetState> {
  SupabaseClient get _db => Supabase.instance.client;

  @override
  PosBudgetState build() {
    Future.microtask(fetchAll);
    return const PosBudgetState();
  }

  Future<void> fetchAll({int? selectId}) async {
    try {
      final rows = await _db
          .from('budget_periods')
          .select()
          .eq('user_id', _db.auth.currentUser!.id)
          .order('start_date', ascending: false);
      final periods = (rows as List).map((e) => BudgetPeriodModel.fromJson(e)).toList();
      final keep = selectId ?? state.selected?.id;
      final pick = periods.where((p) => p.id == keep).firstOrNull ?? pickInitialPeriod(periods, DateTime.now());
      final data = pick == null ? null : await loadPeriodData(_db, pick);
      final allPos = data?.pos ??
          ((await _db.from('pos').select().eq('user_id', _db.auth.currentUser!.id).order('sort_order', ascending: true).order('id', ascending: true)) as List)
              .map((e) => PosModel.fromJson(e))
              .toList();
      state = PosBudgetState(periods: periods, data: data, isLoading: false, allPos: allPos);
    } catch (e) {
      debugPrint('Error anggaran: $e');
      state = PosBudgetState(periods: state.periods, data: state.data, isLoading: false, allPos: state.allPos);
    }
  }

  Future<void> select(BudgetPeriodModel period) async {
    try {
      final data = await loadPeriodData(_db, period);
      state = PosBudgetState(periods: state.periods, data: data, isLoading: false, allPos: data.pos);
    } catch (e) {
      debugPrint('Error periode: $e');
    }
  }

  /// Panah: -1 = periode sebelumnya (lebih lama), +1 = sesudahnya.
  Future<void> step(int offset) async {
    final i = state.periods.indexWhere((p) => p.id == state.selected?.id);
    final j = i - offset; // daftar urut terbaru dulu
    if (i < 0 || j < 0 || j >= state.periods.length) return;
    await select(state.periods[j]);
  }

  bool get canStepBack {
    final i = state.periods.indexWhere((p) => p.id == state.selected?.id);
    return i >= 0 && i < state.periods.length - 1;
  }

  bool get canStepForward => state.periods.indexWhere((p) => p.id == state.selected?.id) > 0;

  (DateTime, DateTime) suggestNewPeriod() => nextPeriodRange(state.periods, DateTime.now());

  /// Periode tepat sebelum [start] (untuk "Salin periode lalu").
  BudgetPeriodModel? previousOf(DateTime start) =>
      state.periods.where((p) => p.start.isBefore(start)).firstOrNull;

  Future<List<BudgetModel>> budgetsOf(int periodId) async {
    final rows = await _db.from('budgets').select().eq('period_id', periodId);
    return (rows as List).map((e) => BudgetModel.fromJson(e)).toList();
  }

  /// Kategori pengeluaran milik user dan global (untuk batas kategori).
  Future<List<CategoryModel>> expenseCategories() async {
    final rows = await _db
        .from('categories')
        .select()
        .eq('is_expense', true)
        .or('user_id.is.null,user_id.eq.${_db.auth.currentUser!.id}')
        .order('name', ascending: true);
    return (rows as List).map((e) => CategoryModel.fromJson(e)).toList();
  }

  Future<T> _call<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      if (e.code == 'P0001') throw MoneyRejection(e.message);
      if (e.code == '23505') throw const MoneyRejection('Anggaran ganda untuk pos atau kategori yang sama.');
      rethrow;
    }
  }

  /// Membuat ([id] null) atau mengubah periode beserta seluruh anggarannya.
  Future<int> savePeriod({int? id, required DateTime start, required DateTime end, required List<BudgetModel> items}) async {
    final newId = await _call(() => _db.rpc('save_budget_period', params: {
          'p_id': id,
          'p_start': _ymd.format(start),
          'p_end': _ymd.format(end),
          'p_items': [for (final b in items) b.toItem()],
        }));
    await fetchAll(selectId: (newId as num).toInt());
    return newId.toInt();
  }

  Future<void> deletePeriod(int id) async {
    await _db.from('budget_periods').delete().eq('id', id);
    await fetchAll(selectId: -1);
  }

  /// Anggaran pos ([categoryId] null) atau batas kategori di periode terpilih;
  /// [amount] null/≤ 0 menghapus.
  Future<void> setBudget({required int posId, int? categoryId, double? amount}) async {
    final period = state.selected;
    if (period == null) return;
    await _call(() => _db.rpc('set_budget', params: {
          'p_period_id': period.id,
          'p_pos_id': posId,
          'p_category_id': categoryId,
          'p_amount': amount,
        }));
    await select(period);
  }

  Future<PosModel> addPos(String name, PosKind kind) async {
    final clean = name.trim();
    if (clean.isEmpty) throw const MoneyRejection('Nama pos wajib diisi.');
    final pos = state.pos;
    final row = await _call(() => _db
        .from('pos')
        .insert({
          'name': clean,
          'kind': posKindValue(kind),
          'sort_order': pos.fold<int>(0, (m, p) => p.sortOrder >= m ? p.sortOrder + 1 : m),
        })
        .select()
        .single());
    await fetchAll();
    return PosModel.fromJson(row);
  }

  Future<void> renamePos(int id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) throw const MoneyRejection('Nama pos wajib diisi.');
    try {
      await _db.from('pos').update({'name': clean}).eq('id', id);
    } on PostgrestException catch (e) {
      if (e.code == '23505') throw const MoneyRejection('Pos dengan nama ini sudah ada.');
      rethrow;
    }
    await fetchAll();
  }

  /// Memberi pos pada satu transaksi; hanya `pos_id` yang berubah (saldo
  /// tidak tersentuh). Trigger `pos_guard` memvalidasi pemilik dan jenis pos.
  Future<void> assignPos(int transactionId, int posId) async {
    await _call(() => _db.from('transactions').update({'pos_id': posId}).eq('id', transactionId));
    final period = state.selected;
    if (period != null) await select(period);
  }

  /// Transaksi dan tabungannya jadi tanpa pos; anggarannya ikut terhapus (FK).
  Future<void> deletePos(int id) async {
    await _db.from('pos').delete().eq('id', id);
    await fetchAll();
  }
}

final posBudgetProvider = NotifierProvider.autoDispose<PosBudgetNotifier, PosBudgetState>(PosBudgetNotifier.new);
