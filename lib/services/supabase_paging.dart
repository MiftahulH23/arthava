/// Supabase (PostgREST) memotong setiap respons di max_rows (1000) walau
/// `.limit()` lebih besar, tanpa tanda apa pun. Fungsi ini memanggil
/// [page] per 1000 baris sampai halaman pendek (data habis) atau [limit].
///
/// Query di [page] WAJIB diurutkan tetap (mis. `date` lalu `id`) dan dibangun
/// ulang setiap panggilan, supaya baris tidak dobel/terlewat antar halaman.
Future<List<Map<String, dynamic>>> fetchAllPages(
  Future<List<Map<String, dynamic>>> Function(int from, int to) page, {
  int pageSize = 1000,
  int? limit,
}) async {
  final all = <Map<String, dynamic>>[];
  while (limit == null || all.length < limit) {
    final from = all.length;
    var to = from + pageSize - 1;
    if (limit != null && to >= limit) to = limit - 1;
    final rows = await page(from, to);
    all.addAll(rows);
    if (rows.length < to - from + 1) break;
  }
  return all;
}
