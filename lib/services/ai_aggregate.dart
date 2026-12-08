import 'package:arthava/core/transaction_tags.dart';
import 'package:arthava/services/pos_budget.dart';
import 'package:intl/intl.dart';

/// Agregasi murni untuk alat data Tanya AI. Aturan hitung sama dengan layar
/// Anggaran: pengeluaran = [isCountedExpense]; mutasi tabungan/utang tidak
/// pernah masuk total pengeluaran/pemasukan.

enum AiKind { pengeluaran, pemasukan, mutasi }

const kUnassignedPos = 'Belum diberi pos';

final _ymd = DateFormat('yyyy-MM-dd');

class AiTxn {
  const AiTxn({
    required this.date,
    required this.amount,
    required this.kind,
    required this.category,
    this.wallet,
    this.pos,
    this.note = '',
  });

  /// Baris `transactions` dengan join `categories(name,is_expense)`,
  /// `wallets(name)`, `pos(name)`.
  factory AiTxn.fromRow(Map<String, dynamic> row) {
    final category = row['categories']?['name']?.toString() ?? 'Tanpa kategori';
    final isExpense = (row['categories']?['is_expense'] as bool?) ?? false;
    final rawNote = row['note']?.toString();
    final AiKind kind;
    if (isExpense) {
      kind = isCountedExpense(row) ? AiKind.pengeluaran : AiKind.mutasi;
    } else {
      kind = isInternalMutation(rawNote, category) ? AiKind.mutasi : AiKind.pemasukan;
    }
    return AiTxn(
      date: DateTime.parse(row['date'].toString()),
      amount: (row['amount'] as num).toDouble(),
      kind: kind,
      category: category,
      wallet: row['wallets']?['name']?.toString(),
      pos: row['pos']?['name']?.toString(),
      note: stripTransactionTags(rawNote),
    );
  }

  final DateTime date;
  final double amount;
  final AiKind kind;
  final String category;
  final String? wallet;
  final String? pos;
  final String note;
}

class AiFilter {
  const AiFilter({this.jenis = 'semua', this.kategori, this.dompet, this.pos, this.kataKunci});

  /// `pengeluaran` | `pemasukan` | `mutasi` | `semua` (semua = tanpa mutasi).
  final String jenis;
  final String? kategori;
  final String? dompet;

  /// Nama pos, atau [kUnassignedPos] untuk transaksi tanpa pos.
  final String? pos;
  final String? kataKunci;

  bool matches(AiTxn t) {
    final kindOk = switch (jenis) {
      'pengeluaran' => t.kind == AiKind.pengeluaran,
      'pemasukan' => t.kind == AiKind.pemasukan,
      'mutasi' => t.kind == AiKind.mutasi,
      _ => t.kind != AiKind.mutasi,
    };
    if (!kindOk) return false;
    if (kategori != null && t.category != kategori) return false;
    if (dompet != null && t.wallet != dompet) return false;
    if (pos != null && (t.pos ?? kUnassignedPos) != pos) return false;
    final k = kataKunci?.trim().toLowerCase();
    if (k != null && k.isNotEmpty && !t.note.toLowerCase().contains(k)) return false;
    return true;
  }
}

class AiGroup {
  const AiGroup({required this.key, required this.total, required this.count, required this.percent});

  final String key;
  final double total;
  final int count;
  final double percent;
}

String _groupKey(AiTxn t, String by) => switch (by) {
      'hari' => _ymd.format(t.date),
      'minggu' => _ymd.format(DateTime(t.date.year, t.date.month, t.date.day - (t.date.weekday - 1))),
      'bulan' => DateFormat('yyyy-MM').format(t.date),
      'kategori' => t.category,
      'dompet' => t.wallet ?? 'Tanpa dompet',
      'pos' => t.pos ?? kUnassignedPos,
      _ => throw ArgumentError.value(by, 'kelompokkan'),
    };

/// Kelompok waktu (hari/minggu/bulan) urut waktu; lainnya urut total menurun.
List<AiGroup> groupTxns(List<AiTxn> txns, String by) {
  final totals = <String, double>{};
  final counts = <String, int>{};
  for (final t in txns) {
    final key = _groupKey(t, by);
    totals[key] = (totals[key] ?? 0) + t.amount;
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final grand = totals.values.fold<double>(0, (a, b) => a + b);
  final keys = totals.keys.toList();
  if (const {'hari', 'minggu', 'bulan'}.contains(by)) {
    keys.sort();
  } else {
    keys.sort((a, b) => totals[b]!.compareTo(totals[a]!));
  }
  return [
    for (final k in keys)
      AiGroup(
        key: k,
        total: totals[k]!,
        count: counts[k]!,
        percent: grand == 0 ? 0 : (totals[k]! / grand * 1000).round() / 10,
      ),
  ];
}

/// Cocokkan nama dari AI ke nama asli: persis (abaikan huruf besar), lalu
/// awalan yang unik. `null` bila tidak ada atau ambigu.
String? resolveName(String input, List<String> names) {
  final q = input.trim().toLowerCase();
  if (q.isEmpty) return null;
  for (final n in names) {
    if (n.toLowerCase() == q) return n;
  }
  final prefixed = names.where((n) => n.toLowerCase().startsWith(q)).toList();
  return prefixed.length == 1 ? prefixed.single : null;
}
