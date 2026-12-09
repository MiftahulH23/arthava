import 'dart:convert';

import 'package:arthava/services/ai_chat.dart';
import 'package:arthava/services/gemini_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object?> _modelReply(List<Map<String, Object?>> parts) => {
      'candidates': [
        {
          'content': {'role': 'model', 'parts': parts},
        },
      ],
    };

void main() {
  test('riwayat menyimpan part model apa adanya (termasuk thoughtSignature)', () async {
    final bodies = <Map<String, dynamic>>[];
    final replies = [
      _modelReply([
        {
          'functionCall': {'name': 'posisi_keuangan', 'args': {}},
          'thoughtSignature': 'SIG-1',
        },
      ]),
      _modelReply([
        {'text': 'Saldo Rp 10.000'},
      ]),
    ];
    final client = MockClient((req) async {
      expect(req.url.path, endsWith('/models/$kGeminiModel:generateContent'));
      expect(req.headers['x-goog-api-key'], 'kunci-uji');
      bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response(jsonEncode(replies.removeAt(0)), 200);
    });
    final port = GeminiRestChatPort(systemInstruction: 'SYS', apiKey: 'kunci-uji', client: client);

    final first = await port.send(Content.text('saldo?'));
    expect(first.functionCalls.single.name, 'posisi_keuangan');

    final second = await port.send(Content('user', [FunctionResponse('posisi_keuangan', {'total': 10000})]));
    expect(second.text, 'Saldo Rp 10.000');

    expect(bodies[0]['systemInstruction'], {
      'parts': [
        {'text': 'SYS'},
      ],
    });
    expect((bodies[0]['tools'] as List).single['functionDeclarations'], isNotEmpty);
    final history = bodies[1]['contents'] as List;
    expect(history.map((c) => c['role']).toList(), ['user', 'model', 'user']);
    expect(history[1]['parts'][0]['thoughtSignature'], 'SIG-1');
    expect(history[2]['parts'][0]['functionResponse']['name'], 'posisi_keuangan');
  });

  test('error HTTP → exception berisi pesan API, pesan user dibuang dari riwayat', () async {
    var calls = 0;
    final client = MockClient((req) async {
      calls++;
      if (calls == 1) {
        return http.Response(jsonEncode({'error': {'message': 'model sibuk'}}), 503);
      }
      final history = (jsonDecode(req.body) as Map)['contents'] as List;
      expect(history.length, 1);
      return http.Response(jsonEncode(_modelReply([{'text': 'ok'}])), 200);
    });
    final port = GeminiRestChatPort(systemInstruction: 'SYS', apiKey: 'k', client: client, retryDelays: const []);
    await expectLater(port.send(Content.text('a')), throwsA(predicate((e) => '$e'.contains('model sibuk'))));
    expect((await port.send(Content.text('b'))).text, 'ok');
  });

  test('503/429 dicoba ulang dulu sebelum menyerah', () async {
    final codes = [503, 429, 200];
    final client = MockClient((req) async {
      final code = codes.removeAt(0);
      return code == 200
          ? http.Response(jsonEncode(_modelReply([{'text': 'ok'}])), 200)
          : http.Response(jsonEncode({'error': {'message': 'sibuk'}}), code);
    });
    final port = GeminiRestChatPort(systemInstruction: 'S', apiKey: 'k', client: client, retryDelays: const [Duration.zero, Duration.zero]);
    expect((await port.send(Content.text('a'))).text, 'ok');
    expect(codes, isEmpty);
  });
}
