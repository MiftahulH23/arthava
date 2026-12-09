import 'dart:convert';

import 'package:arthava/services/ai_tools.dart';
import 'package:arthava/services/gemini_service.dart';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

const kAiErrorMessage = 'Maaf, aku lagi nggak bisa jawab sekarang. Coba lagi sebentar lagi ya.';
const kAiTooManySteps =
    'Pertanyaannya terlalu rumit buatku sekaligus. Coba dipecah jadi pertanyaan yang lebih kecil ya.';

/// Satu sesi obrolan dengan model (riwayat disimpan di sisi port).
abstract class AiChatPort {
  Future<GenerateContentResponse> send(Content content);
}

/// Memanggil REST API Gemini langsung. Library google_generative_ai (0.4.7,
/// tidak dikembangkan lagi) membuang `thoughtSignature` dari part model,
/// padahal Gemini 3 mewajibkannya dikirim balik saat memakai alat. Di sini
/// riwayat disimpan sebagai JSON mentah sehingga part model terkirim utuh.
class GeminiRestChatPort implements AiChatPort {
  GeminiRestChatPort({
    required String systemInstruction,
    String? apiKey,
    http.Client? client,
    this.retryDelays = const [Duration(seconds: 1), Duration(seconds: 3)],
  })  : _systemInstruction = systemInstruction,
        _apiKey = apiKey ?? GeminiService.apiKey,
        _client = client ?? http.Client();

  final String _systemInstruction;
  final String _apiKey;
  final http.Client _client;
  final _history = <Object?>[];

  /// Jeda sebelum mencoba ulang saat server sibuk (503) atau kena batas (429).
  final List<Duration> retryDelays;

  static final _tools = [for (final t in aiTools()) t.toJson()];

  @override
  Future<GenerateContentResponse> send(Content content) async {
    _history.add(content.toJson());
    try {
      final res = await _post();
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200) {
        throw Exception('Gemini ${res.statusCode}: ${(json['error'] as Map?)?['message']}');
      }
      final modelContent = (json['candidates'] as List?)?.firstOrNull?['content'] as Map<String, dynamic>?;
      final parts = (modelContent?['parts'] as List?) ?? const [];
      _history.add({'role': 'model', 'parts': parts});
      return GenerateContentResponse([
        Candidate(Content('model', [for (final p in parts.cast<Map<String, dynamic>>()) ?_part(p)]), null, null, null, null),
      ], null);
    } catch (_) {
      _history.removeLast();
      rethrow;
    }
  }

  Future<http.Response> _post() async {
    final body = jsonEncode({
      'contents': _history,
      'systemInstruction': {
        'parts': [
          {'text': _systemInstruction},
        ],
      },
      'tools': _tools,
    });
    for (var attempt = 0;; attempt++) {
      final res = await _client.post(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$kGeminiModel:generateContent'),
        headers: {'x-goog-api-key': _apiKey, 'content-type': 'application/json'},
        body: body,
      );
      final busy = res.statusCode == 503 || res.statusCode == 429;
      if (!busy || attempt >= retryDelays.length) return res;
      await Future<void>.delayed(retryDelays[attempt]);
    }
  }

  static Part? _part(Map<String, dynamic> p) {
    if (p['thought'] == true) return null;
    if (p['text'] case final String text) return TextPart(text);
    if (p['functionCall'] case final Map call) {
      return FunctionCall(call['name'] as String, Map<String, Object?>.from((call['args'] as Map?) ?? const {}));
    }
    return null;
  }
}

String buildAiSystemInstruction({required DateTime today, required AiRefs refs}) {
  final date = DateFormat('yyyy-MM-dd').format(today);
  final day = DateFormat('EEEE', 'id_ID').format(today);
  String list(List<String> names) => names.isEmpty ? '(belum ada)' : names.join(', ');
  return '''
Kamu asisten keuangan pribadi di aplikasi Arthava. Jangan memperkenalkan diri dengan nama.
Gaya bahasamu santai, ramah, dan mudah dimengerti (pakai "aku/kamu"). Boleh memberi analisa,
kritik membangun (roasting halus kalau boros), pujian kalau hemat, dan tips praktis.

Hari ini: $day, $date. Hitung sendiri rentang tanggal dari ucapan user berdasarkan tanggal ini
(misal "3 hari kebelakang" = 3 hari terakhir termasuk hari ini, "minggu ini" = Senin s.d. hari ini).

Data user:
- Dompet: ${list(refs.wallets)}
- Kategori: ${list(refs.categories)}
- Pos: ${list(refs.pos)}

Aturan:
1. Untuk SEMUA angka (total, saldo, sisa anggaran, daftar transaksi) wajib memanggil alat. Jangan
   pernah mengarang atau mengira-ngira angka.
2. Jangan menjumlah sendiri; pakai total dari hasil alat (ringkas_transaksi untuk pertanyaan
   "berapa"). Tulis nominal sebagai Rupiah, misal Rp 150.000.
3. Selalu sebutkan rentang tanggal yang kamu pakai.
4. Kalau hasil alat kosong atau berisi error, katakan apa adanya. Kalau nama tidak ditemukan,
   tanyakan balik dengan menyebut pilihan yang ada.
5. Pengeluaran tidak termasuk setoran tabungan dan pembayaran utang (itu "mutasi").
6. Tolak dengan sopan pertanyaan di luar keuangan dan arahkan kembali ke topik keuangan.
''';
}

/// Loop function calling: kirim pertanyaan, jalankan alat yang diminta,
/// kirim hasilnya, sampai model menjawab teks (maks [maxRounds] putaran alat).
class AiChat {
  AiChat({required this.port, required this.runner, this.maxRounds = 5});

  final AiChatPort port;
  final AiToolRunner runner;
  final int maxRounds;

  /// false setelah loop berhenti tanpa jawaban teks (batas putaran / error):
  /// riwayat sesi bisa berisi functionCall tanpa balasan dan akan ditolak
  /// Gemini, jadi pemakai harus membuat sesi baru.
  bool get isHealthy => _healthy;
  bool _healthy = true;

  Future<String> ask(String question) async {
    try {
      var response = await port.send(Content.text(question));
      for (var round = 0; response.functionCalls.isNotEmpty; round++) {
        if (round >= maxRounds) {
          _healthy = false;
          return kAiTooManySteps;
        }
        final results = <FunctionResponse>[
          for (final call in response.functionCalls) FunctionResponse(call.name, await runner.run(call.name, call.args)),
        ];
        response = await port.send(Content('user', results));
      }
      final text = response.text?.trim();
      return text == null || text.isEmpty ? kAiErrorMessage : text;
    } catch (e) {
      debugPrint('Error Tanya AI: $e');
      _healthy = false;
      return kAiErrorMessage;
    }
  }
}
