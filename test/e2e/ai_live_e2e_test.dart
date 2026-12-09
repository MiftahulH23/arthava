// Uji langsung Tanya AI ke Gemini + Supabase sungguhan. Dijalankan manual:
//   E2E_EMAIL=... E2E_PASSWORD=... flutter test test/e2e/ai_live_e2e_test.dart \
//     --dart-define-from-file=env.json
// Di-skip bila akun E2E atau GEMINI_API_KEY (di env.json) tidak ada.
// Yang dicek hanya angka & nama di jawaban, bukan kalimatnya.
import 'dart:io';

import 'package:arthava/core/env.dart';
import 'package:arthava/services/ai_chat.dart';
import 'package:arthava/services/ai_tools.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../tool/e2e/e2e_env.dart';

final _email = Platform.environment['E2E_EMAIL'];
final _password = Platform.environment['E2E_PASSWORD'];
final _env = readSupabaseEnv();
final _skip = _email == null || _password == null || _env == null || !Env.hasGemini;

final _failures = <String>[];

void check(String label, bool ok, [Object? detail]) {
  if (!ok) _failures.add(label);
  // ignore: avoid_print
  print('${ok ? 'PASS' : 'FAIL'}  $label${ok ? '' : '  ->  $detail'}');
}

/// "Rp 150.000" / "Rp150.000" / "150.000" / "150000" — cukup cari angkanya.
bool mentions(String text, int amount) {
  final dotted = amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return text.contains(dotted) || text.contains(amount.toString());
}

void main() {
  late SupabaseClient db;
  late String userId;

  setUpAll(() async {
    if (_skip) return;
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('id_ID', null);
    await Supabase.initialize(
      url: _env!.url,
      anonKey: _env!.anonKey,
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false, localStorage: EmptyLocalStorage()),
    );
    db = Supabase.instance.client;
    await db.auth.signInWithPassword(email: _email!, password: _password!);
    userId = db.auth.currentUser!.id;
  });

  test('Tanya AI menjawab rentang hari, pos, dan pertanyaan lanjutan', () async {
    final wallet = await db
        .from('wallets')
        .insert({'user_id': userId, 'name': 'E2E AI W', 'balance': 1000000, 'color': '#1E3A8A'})
        .select('id')
        .single();
    final walletId = wallet['id'] as int;
    final cats = <int>[];
    Future<int> cat(String name) async {
      final r = await db
          .from('categories')
          .insert({'user_id': userId, 'name': name, 'is_expense': true, 'icon_name': 'tag'})
          .select('id')
          .single();
      cats.add(r['id'] as int);
      return r['id'] as int;
    }

    final pos = {
      for (final r in await db.from('pos').select('id, name').eq('user_id', userId)) r['name'] as String: r['id'] as int,
    };
    try {
      final makan = await cat('E2E AI Makan');
      final ongkos = await cat('E2E AI Ongkos');
      final nonton = await cat('E2E AI Nonton');
      Future<void> trx(int categoryId, int amount, String date, String posName) => db.from('transactions').insert({
            'user_id': userId,
            'category_id': categoryId,
            'wallet_id': walletId,
            'amount': amount,
            'date': date,
            'note': 'E2E AI',
            'pos_id': pos[posName],
          });
      await trx(makan, 120000, '2099-04-10', 'Kebutuhan');
      await trx(ongkos, 30000, '2099-04-11', 'Kebutuhan');
      await trx(makan, 45000, '2099-04-12', 'Kebutuhan');
      await trx(nonton, 80000, '2099-04-12', 'Keinginan');
      await trx(makan, 999000, '2099-04-09', 'Kebutuhan'); // di luar "3 hari kebelakang"

      final source = SupabaseAiDataSource(db);
      final chat = AiChat(
        port: GeminiRestChatPort(
          systemInstruction: buildAiSystemInstruction(today: DateTime(2099, 4, 12), refs: await source.refs()),
        ),
        runner: AiToolRunner(source),
      );

      final a1 = await chat.ask('Pengeluaranku 3 hari kebelakang berapa?');
      check('L1 total 3 hari (10–12 Apr) = 275.000', mentions(a1, 275000), a1);

      final a2 = await chat.ask('Pos Kebutuhan habis berapa dalam 3 hari itu, dan kategori apa paling banyak?');
      check('L2 pos Kebutuhan 195.000 dan kategori terbesar E2E AI Makan',
          mentions(a2, 195000) && a2.contains('E2E AI Makan'), a2);

      final a3 = await chat.ask('kalau yang Keinginan?');
      check('L3 lanjutan: pos Keinginan 80.000', mentions(a3, 80000), a3);
    } finally {
      await db.from('transactions').delete().eq('wallet_id', walletId);
      await db.from('wallets').delete().eq('id', walletId);
      for (final id in cats) {
        await db.from('categories').delete().eq('id', id);
      }
      // ignore: avoid_print
      print(_failures.isEmpty ? '\nSEMUA LULUS (Tanya AI live)' : '\n${_failures.length} GAGAL: ${_failures.join(' | ')}');
    }
    expect(_failures, isEmpty);
  }, skip: _skip, timeout: const Timeout(Duration(minutes: 6)));
}
