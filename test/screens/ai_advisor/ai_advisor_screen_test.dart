import 'dart:async';

import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/screens/ai_advisor/ai_advisor_screen.dart';
import 'package:arthava/services/ai_chat.dart';
import 'package:arthava/services/ai_tools.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:arthava/widgets/app_page_scaffold.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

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

/// Port yang menjawab setelah [gate] selesai, supaya status loading bisa dicek.
class _GatedPort implements AiChatPort {
  final gate = Completer<void>();

  @override
  Future<GenerateContentResponse> send(Content content) async {
    await gate.future;
    return GenerateContentResponse([Candidate(Content.model([TextPart('Total Rp 50.000')]), null, null, null, null)], null);
  }
}

// AiChat tidak dibuat sebelum ada pesan terkirim, jadi tes tampilan awal
// tidak menyentuh Supabase/Gemini.
void main() {
  setUp(() => AiSessionManager().clearSession());

  test('ganti akun mengosongkan sesi AI (pesan dan sesi Gemini)', () {
    final session = AiSessionManager()..bindUser('user-a');
    session.messages.add({'isUser': true, 'text': 'rahasia A'});
    session.chat = AiChat(port: _GatedPort(), runner: AiToolRunner(_NoSource()));
    session.bindUser('user-a');
    expect(session.messages, isNotEmpty);
    session.bindUser('user-b');
    expect(session.messages, isEmpty);
    expect(session.chat, isNull);
  });

  testWidgets('menampilkan judul tengah dan salam asisten', (tester) async {
    await pumpApp(tester, const AiAdvisorScreen());
    await tester.pump();

    expect(find.byType(AppPageScaffold), findsOneWidget);
    // `title: 'Tanya AI'` juga bisa dirender AppPageScaffold (mis. semantics),
    // jadi cukup pastikan minimal satu.
    expect(find.text('Tanya AI'), findsAtLeastNWidgets(1));
    expect(find.text('Siap bantu atur duitmu!'), findsOneWidget);
    expect(find.textContaining('Gemi', findRichText: true), findsNothing);
    expect(find.textContaining('Aku bisa cek transaksimu', findRichText: true), findsOneWidget);
    expect(find.text('Tanya soal keuanganmu...'), findsOneWidget);
  });

  testWidgets('kirim kosong tidak menambah bubble', (tester) async {
    await pumpApp(tester, const AiAdvisorScreen());
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Kirim'));
    await tester.pump();

    expect(find.byType(MarkdownBody), findsOneWidget); // hanya salam
    expect(find.text('AI sedang menganalisa...'), findsNothing);
  });

  testWidgets('reset sesi menampilkan salam lagi dan toast', (tester) async {
    await pumpApp(tester, const AiAdvisorScreen());
    await tester.pump();

    await tester.tap(find.byTooltip('Mulai Chat Baru'));
    await tester.pump();

    expect(find.text('Sesi chat diulang!'), findsOneWidget);
    expect(find.textContaining('Aku bisa cek transaksimu', findRichText: true), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('kirim pertanyaan → loading lalu jawaban AI tampil', (tester) async {
    final port = _GatedPort();
    await pumpApp(tester, AiAdvisorScreen(chatFactory: () async => AiChat(port: port, runner: AiToolRunner(_NoSource()))));
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'Pengeluaran 3 hari kebelakang?');
    await tester.tap(find.bySemanticsLabel('Kirim'));
    await tester.pump();
    expect(find.text('AI sedang menganalisa...'), findsOneWidget);
    expect(find.text('Pengeluaran 3 hari kebelakang?'), findsOneWidget);

    port.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('AI sedang menganalisa...'), findsNothing);
    expect(find.text('Total Rp 50.000', findRichText: true), findsOneWidget);
  });

  testWidgets('sesi < 10 menit memakai AiChat yang sama', (tester) async {
    var created = 0;
    Future<AiChat> factory() async {
      created++;
      final port = _GatedPort()..gate.complete();
      return AiChat(port: port, runner: AiToolRunner(_NoSource()));
    }

    for (var i = 0; i < 2; i++) {
      await pumpApp(tester, AiAdvisorScreen(key: ValueKey(i), chatFactory: factory));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'tanya $i');
      await tester.tap(find.bySemanticsLabel('Kirim'));
      await tester.pumpAndSettle();
    }
    expect(created, 1);
  });

  testWidgets('kirim dari keyboard saat AI masih memproses diabaikan', (tester) async {
    final port = _GatedPort();
    await pumpApp(tester, AiAdvisorScreen(chatFactory: () async => AiChat(port: port, runner: AiToolRunner(_NoSource()))));
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'pertama');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'kedua');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(find.text('kedua'), findsOneWidget); // masih di kolom input, belum terkirim
    expect(find.text('pertama'), findsOneWidget);

    port.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Total Rp 50.000', findRichText: true), findsOneWidget);
  });

  testWidgets('sesi AI yang rusak dibuang, pertanyaan berikutnya memakai sesi baru', (tester) async {
    var created = 0;
    Future<AiChat> factory() async {
      created++;
      final port = _FailingPort();
      return AiChat(port: port, runner: AiToolRunner(_NoSource()));
    }

    await pumpApp(tester, AiAdvisorScreen(chatFactory: factory));
    await tester.pump();
    for (final q in ['satu', 'dua']) {
      await tester.enterText(find.byType(TextField), q);
      await tester.tap(find.bySemanticsLabel('Kirim'));
      await tester.pumpAndSettle();
    }
    expect(created, 2);
  });
}

class _FailingPort implements AiChatPort {
  @override
  Future<GenerateContentResponse> send(Content content) async => throw Exception('503');
}
