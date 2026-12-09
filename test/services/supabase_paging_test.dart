import 'package:arthava/services/supabase_paging.dart';
import 'package:flutter_test/flutter_test.dart';

/// Meniru PostgREST: mengembalikan baris [from..to] dari [available] baris,
/// tapi tidak pernah lebih dari 1000 per respons (max_rows).
Future<List<Map<String, dynamic>>> Function(int, int) _server(int available, List<(int, int)> calls) =>
    (from, to) async {
      calls.add((from, to));
      final end = (to + 1).clamp(0, available);
      final capped = end - from > 1000 ? from + 1000 : end;
      return [for (var i = from; i < capped; i++) {'i': i}];
    };

void main() {
  test('mengambil semua halaman sampai halaman pendek', () async {
    final calls = <(int, int)>[];
    final rows = await fetchAllPages(_server(2500, calls));
    expect(rows.length, 2500);
    expect(rows.last['i'], 2499);
    expect(calls, [(0, 999), (1000, 1999), (2000, 2999)]);
  });

  test('berhenti di limit', () async {
    final calls = <(int, int)>[];
    final rows = await fetchAllPages(_server(9000, calls), limit: 5000);
    expect(rows.length, 5000);
    expect(calls.last, (4000, 4999));
  });

  test('tepat kelipatan 1000: satu permintaan tambahan yang kosong', () async {
    final calls = <(int, int)>[];
    final rows = await fetchAllPages(_server(2000, calls));
    expect(rows.length, 2000);
    expect(calls.length, 3);
  });

  test('tanpa data: satu permintaan', () async {
    final calls = <(int, int)>[];
    expect(await fetchAllPages(_server(0, calls)), isEmpty);
    expect(calls, [(0, 999)]);
  });
}
