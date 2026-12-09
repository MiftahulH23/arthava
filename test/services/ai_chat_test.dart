import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/services/ai_chat.dart';
import 'package:arthava/services/ai_tools.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:intl/date_symbol_data_local.dart';

GenerateContentResponse _resp(List<Part> parts) =>
    GenerateContentResponse([Candidate(Content.model(parts), null, null, null, null)], null);

GenerateContentResponse _text(String t) => _resp([TextPart(t)]);

GenerateContentResponse _call(String name, Map<String, Object?> args) => _resp([FunctionCall(name, args)]);

class _ScriptedPort implements AiChatPort {
  _ScriptedPort(this.script);

  final List<Object> script;
  final sent = <Content>[];

  @override
  Future<GenerateContentResponse> send(Content content) async {
    sent.add(content);
    final next = script.length > 1 ? script.removeAt(0) : script.first;
    if (next is Exception) throw next;
    return next as GenerateContentResponse;
  }
}

class _NoSource implements AiDataSource {
  @override
  Future<PeriodData?> period(DateTime date) async => null;
  @override
  Future<Map<String, dynamic>> position() async => {};
  @override
  Future<AiRefs> refs() async => const AiRefs(wallets: [], categories: [], pos: []);
  @override
  Future<List<Map<String, dynamic>>> transactions(DateTime dari, DateTime sampai, {int limit = kAiMaxRows}) async => [];
}

class _RecordingRunner extends AiToolRunner {
  _RecordingRunner() : super(_NoSource());

  final calls = <(String, Map<String, Object?>)>[];

  @override
  Future<Map<String, Object?>> run(String name, Map<String, Object?> args) async {
    calls.add((name, args));
    return {'total': 50000};
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('menjalankan alat lalu mengembalikan teks', () async {
    final args = {'dari': '2026-12-06', 'sampai': '2026-12-08', 'kelompokkan': 'hari'};
    final port = _ScriptedPort([_call('ringkas_transaksi', args), _text('Total Rp 50.000')]);
    final runner = _RecordingRunner();
    final answer = await AiChat(port: port, runner: runner).ask('3 hari kebelakang?');
    expect(answer, 'Total Rp 50.000');
    expect(runner.calls.single.$1, 'ringkas_transaksi');
    expect(runner.calls.single.$2, args);
    // Model Gemini baru menolak role 'function' (yang dipakai Content.functionResponses).
    expect(port.sent[1].role, 'user');
    final reply = port.sent[1].parts.single as FunctionResponse;
    expect(reply.name, 'ringkas_transaksi');
    expect(reply.response, {'total': 50000});
  });

  test('beberapa functionCall dalam satu respons dijalankan semua', () async {
    final port = _ScriptedPort([
      _resp([FunctionCall('posisi_keuangan', {}), FunctionCall('status_anggaran', {})]),
      _text('ok'),
    ]);
    final runner = _RecordingRunner();
    await AiChat(port: port, runner: runner).ask('ringkasan');
    expect(runner.calls.map((c) => c.$1).toList(), ['posisi_keuangan', 'status_anggaran']);
    expect(port.sent[1].parts.length, 2);
  });

  test('berhenti setelah 5 putaran', () async {
    final port = _ScriptedPort([_call('posisi_keuangan', {})]);
    final runner = _RecordingRunner();
    final answer = await AiChat(port: port, runner: runner).ask('loop');
    expect(answer, kAiTooManySteps);
    expect(runner.calls.length, 5);
  });

  test('exception port → pesan ramah tanpa isi error', () async {
    final port = _ScriptedPort([Exception('API key invalid 403')]);
    final answer = await AiChat(port: port, runner: _RecordingRunner()).ask('halo');
    expect(answer, kAiErrorMessage);
    expect(answer, isNot(contains('Exception')));
  });

  test('respons tanpa teks → pesan ramah', () async {
    final port = _ScriptedPort([_resp([])]);
    expect(await AiChat(port: port, runner: _RecordingRunner()).ask('halo'), kAiErrorMessage);
  });

  test('instruksi sistem memuat tanggal, hari, dan nama pos', () {
    final s = buildAiSystemInstruction(
      today: DateTime(2026, 12, 8),
      refs: const AiRefs(wallets: ['BCA'], categories: ['Makanan'], pos: ['Kebutuhan']),
    );
    expect(s, allOf(contains('2026-12-08'), contains('Selasa'), contains('Kebutuhan'), contains('BCA'), contains('Makanan')));
  });

  test('sesi sehat setelah jawaban teks, rusak setelah batas putaran atau error', () async {
    final ok = AiChat(port: _ScriptedPort([_text('ok')]), runner: _RecordingRunner());
    await ok.ask('a');
    expect(ok.isHealthy, isTrue);

    final loop = AiChat(port: _ScriptedPort([_call('posisi_keuangan', {})]), runner: _RecordingRunner());
    await loop.ask('b');
    expect(loop.isHealthy, isFalse);

    final failing = AiChat(port: _ScriptedPort([_call('posisi_keuangan', {}), Exception('503')]), runner: _RecordingRunner());
    await failing.ask('c');
    expect(failing.isHealthy, isFalse);
  });
}
