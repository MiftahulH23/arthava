import 'package:arthava/services/ai_tools.dart';
import 'package:arthava/services/gemini_service.dart';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:intl/intl.dart';

const kAiErrorMessage = 'Maaf, aku lagi nggak bisa jawab sekarang. Coba lagi sebentar lagi ya.';
const kAiTooManySteps =
    'Pertanyaannya terlalu rumit buatku sekaligus. Coba dipecah jadi pertanyaan yang lebih kecil ya.';

/// Satu sesi obrolan dengan model (riwayat disimpan di sisi port).
abstract class AiChatPort {
  Future<GenerateContentResponse> send(Content content);
}

class GeminiChatPort implements AiChatPort {
  GeminiChatPort({required String systemInstruction})
      : _chat = GenerativeModel(
          model: 'gemini-2.5-flash',
          apiKey: GeminiService.apiKey,
          tools: aiTools(),
          systemInstruction: Content.system(systemInstruction),
        ).startChat();

  final ChatSession _chat;

  @override
  Future<GenerateContentResponse> send(Content content) => _chat.sendMessage(content);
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
        response = await port.send(Content.functionResponses(results));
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
