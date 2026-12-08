import 'package:arthava/models/pos_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Daftar pos user dan pos terakhir per kategori / per tabungan, untuk
/// mengisi nilai awal pilihan pos di form.
class PosState {
  const PosState({this.items = const [], this.lastByCategory = const {}, this.lastBySaving = const {}});

  final List<PosModel> items;

  /// Kategori → pos terakhir yang dipakai.
  final Map<int, int> lastByCategory;

  /// Nama tabungan ([savingKey]) → pos terakhir yang dipakai.
  final Map<String, int> lastBySaving;

  List<PosModel> ofKind(PosKind kind) => items.where((p) => p.kind == kind).toList();

  /// [id] bila pos itu ada dan sifatnya [kind]; selain itu null.
  int? validPosId(int? id, PosKind kind) =>
      id != null && items.any((p) => p.id == id && p.kind == kind) ? id : null;

  PosState copyWith({List<PosModel>? items, Map<int, int>? lastByCategory, Map<String, int>? lastBySaving}) =>
      PosState(
        items: items ?? this.items,
        lastByCategory: lastByCategory ?? this.lastByCategory,
        lastBySaving: lastBySaving ?? this.lastBySaving,
      );
}

String savingKey(String name) => name.trim().toLowerCase();

/// [rows] urut terbaru dulu; ambil pos pertama yang masih ada per kategori.
Map<int, int> lastPosByCategory(List<Map<String, dynamic>> rows, List<PosModel> items) {
  final spend = {for (final p in items) if (p.kind == PosKind.spend) p.id};
  final out = <int, int>{};
  for (final r in rows) {
    final cat = r['category_id'] as int?;
    final pos = r['pos_id'] as int?;
    if (cat == null || pos == null || !spend.contains(pos)) continue;
    out.putIfAbsent(cat, () => pos);
  }
  return out;
}

/// [rows] urut terbaru dulu; ambil pos Menabung pertama per nama tabungan.
Map<String, int> lastPosBySaving(List<Map<String, dynamic>> rows, List<PosModel> items) {
  final save = {for (final p in items) if (p.kind == PosKind.save) p.id};
  final out = <String, int>{};
  for (final r in rows) {
    final name = r['name'] as String?;
    final pos = r['pos_id'] as int?;
    if (name == null || pos == null || !save.contains(pos)) continue;
    out.putIfAbsent(savingKey(name), () => pos);
  }
  return out;
}

class PosNotifier extends AutoDisposeNotifier<PosState> {
  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  PosState build() {
    // Jangan sentuh `state` secara sinkron di build(); fetch pertama ditunda.
    Future.microtask(fetchAll);
    return const PosState();
  }

  Future<void> fetchAll() async {
    try {
      final userId = _supabase.auth.currentUser!.id;
      final results = await Future.wait<dynamic>([
        _supabase.from('pos').select().eq('user_id', userId).order('sort_order', ascending: true).order('id', ascending: true),
        _supabase
            .from('transactions')
            .select('category_id, pos_id')
            .eq('user_id', userId)
            .not('pos_id', 'is', null)
            .order('date', ascending: false)
            .order('id', ascending: false)
            .limit(500),
        _supabase
            .from('savings')
            .select('name, pos_id')
            .eq('user_id', userId)
            .not('pos_id', 'is', null)
            .order('entry_date', ascending: false)
            .order('id', ascending: false)
            .limit(500),
      ]);
      final items = (results[0] as List).map((e) => PosModel.fromJson(e)).toList();
      state = PosState(
        items: items,
        lastByCategory: lastPosByCategory(List<Map<String, dynamic>>.from(results[1] as List), items),
        lastBySaving: lastPosBySaving(List<Map<String, dynamic>>.from(results[2] as List), items),
      );
    } catch (e) {
      // Tanpa pos form tetap bisa dipakai.
      debugPrint("Error fetch pos: $e");
    }
  }

  /// Membuat pos baru di akhir urutan. Melempar pesan yang bisa ditampilkan.
  Future<PosModel> addPos(String name, PosKind kind) async {
    final clean = name.trim();
    if (clean.isEmpty) throw 'Nama pos wajib diisi.';
    if (state.items.any((p) => p.name.toLowerCase() == clean.toLowerCase())) {
      throw 'Pos dengan nama ini sudah ada.';
    }
    try {
      final row = await _supabase
          .from('pos')
          .insert({
            'name': clean,
            'kind': posKindValue(kind),
            'sort_order': state.items.fold<int>(0, (m, p) => p.sortOrder >= m ? p.sortOrder + 1 : m),
          })
          .select()
          .single();
      final pos = PosModel.fromJson(row);
      state = state.copyWith(items: [...state.items, pos]);
      return pos;
    } on PostgrestException catch (e) {
      if (e.code == '23505') throw 'Pos dengan nama ini sudah ada.';
      throw 'Gagal membuat pos.';
    }
  }
}

final posProvider = NotifierProvider.autoDispose<PosNotifier, PosState>(PosNotifier.new);
