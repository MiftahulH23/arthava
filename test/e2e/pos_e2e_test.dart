@Tags(['e2e'])
library;

// E2E pos (tahap 1) terhadap Supabase sungguhan, lewat provider ASLI app:
// transaksi, setor/ambil tabungan, belanja dari tabungan, jadwal rutin, hapus pos.
// Data sementara bernama "E2E …" dibersihkan di akhir.
//
//   E2E_EMAIL=... E2E_PASSWORD=... flutter test test/e2e/pos_e2e_test.dart
import '../../tool/e2e/e2e_env.dart';
import 'dart:io';

import 'package:arthava/models/pos_model.dart';
import 'package:arthava/models/saving_model.dart';
import 'package:arthava/providers/input_transaction_provider.dart';
import 'package:arthava/providers/pos_provider.dart';
import 'package:arthava/providers/recurring_provider.dart';
import 'package:arthava/providers/savings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _email = Platform.environment['E2E_EMAIL'];
final _password = Platform.environment['E2E_PASSWORD'];
final _env = readSupabaseEnv();
final _skip = _email == null || _password == null || _env == null;

late SupabaseClient db;
late ProviderContainer container;
late String userId;
final _failures = <String>[];

void check(String label, bool ok, [Object? detail]) {
  if (!ok) _failures.add(label);
  // ignore: avoid_print
  print('${ok ? 'PASS' : 'FAIL'}  $label${ok || detail == null ? '' : '  ->  $detail'}');
}

Future<double> balance(int walletId) async =>
    ((await db.from('wallets').select('balance').eq('id', walletId).single())['balance'] as num).toDouble();

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 1500));

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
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
    container = ProviderContainer();
  });

  test('pos: transaksi, tabungan, belanja dari tabungan, rutin, hapus pos', () async {
    _failures.clear();
    container.listen(posProvider, (_, _) {});
    container.listen(inputTransactionProvider, (_, _) {});
    container.listen(savingsProvider, (_, _) {});
    container.listen(recurringProvider, (_, _) {});
    await settle();
    final pos = container.read(posProvider.notifier);
    final input = container.read(inputTransactionProvider.notifier);
    final savings = container.read(savingsProvider.notifier);
    final recurring = container.read(recurringProvider.notifier);

    final today = DateTime.now();
    final walletIds = <int>[];
    final catIds = <int>[];
    final posIds = <int>[];
    final recurringIds = <int>[];
    const savingName = 'E2E Pos Tabungan';
    try {
      final w = await db
          .from('wallets')
          .insert({'user_id': userId, 'name': 'E2E Pos W', 'balance': 1000000, 'color': '#1E3A8A'})
          .select('id')
          .single();
      final walletId = w['id'] as int;
      walletIds.add(walletId);
      for (final (name, exp) in [('E2E Pos Makan', true), ('E2E Pos Gaji', false)]) {
        final c = await db
            .from('categories')
            .insert({'user_id': userId, 'name': name, 'is_expense': exp, 'icon_name': 'tag'})
            .select('id')
            .single();
        catIds.add(c['id'] as int);
      }
      final makan = catIds[0], gaji = catIds[1];
      await input.fetchCategories();
      await input.fetchWallets();

      // P1 pos awal & membuat pos
      check('P1 pos awal Kebutuhan/Keinginan/Tabungan ada',
          {'Kebutuhan', 'Keinginan', 'Tabungan'}.every((n) => container.read(posProvider).items.any((p) => p.name == n)),
          container.read(posProvider).items.map((p) => p.name).toList());
      final spend = await pos.addPos('E2E Pos Belanja', PosKind.spend);
      final save = await pos.addPos('E2E Pos Nabung', PosKind.save);
      posIds.addAll([spend.id, save.id]);
      String? dup;
      try {
        await pos.addPos('e2e pos belanja', PosKind.spend);
      } catch (e) {
        dup = '$e';
      }
      check('P1 nama pos ganda ditolak', dup == 'Pos dengan nama ini sudah ada.', dup);

      Future<TransactionSaveResult> trx({required int cat, required bool expense, int? posId, bool fromSaving = false}) =>
          input.saveTransaction(
            amountText: '10.000',
            noteText: 'E2E pos',
            selectedCategoryId: cat,
            selectedWalletId: fromSaving ? null : walletId,
            isExpense: expense,
            isFromSaving: fromSaving,
            selectedSavingName: fromSaving ? savingName : null,
            selectedDate: today,
            hiddenSavingMarker: null,
            isReadOnly: false,
            transactionToEdit: null,
            initialIsExpense: expense,
            posId: posId,
          );

      // P2 pengeluaran berpos, pemasukan berpos → null
      final r1 = await trx(cat: makan, expense: true, posId: spend.id);
      final t1 = await db.from('transactions').select('pos_id').eq('category_id', makan).single();
      check('P2 pengeluaran menyimpan pos', r1.success && t1['pos_id'] == spend.id, (r1.message, t1));
      check('P2 saldo dompet 1.000.000 → 990.000', await balance(walletId) == 990000, await balance(walletId));
      await trx(cat: gaji, expense: false, posId: spend.id);
      final t2 = await db.from('transactions').select('pos_id').eq('category_id', gaji).single();
      check('P2 pemasukan: pos dikosongkan server', t2['pos_id'] == null, t2);
      final r3 = await trx(cat: makan, expense: true, posId: save.id);
      check('P2 pos Menabung untuk pengeluaran ditolak', !r3.success, r3.message);

      // P3 setor/ambil tabungan berpos
      final d1 = await savings.processSavingTransaction(
          isDeposit: true, savingName: savingName, amount: 300000, walletId: walletId, posId: save.id);
      final w1 = await savings.processSavingTransaction(
          isDeposit: false, savingName: savingName, amount: 50000, walletId: walletId, posId: save.id);
      final rows = await db.from('savings').select().eq('user_id', userId).eq('name', savingName).order('id');
      check('P3 setor & ambil menyimpan pos', d1 == null && w1 == null && rows.length == 2 && rows.every((r) => r['pos_id'] == save.id),
          (d1, w1, rows));
      check('P3 entry_date = hari ini', rows.every((r) => r['entry_date'] == _day(today)), rows.map((r) => r['entry_date']).toList());
      check('P3 saldo dompet 1.000.000 − 300.000 + 50.000 (setelah ±10.000 di P2)', await balance(walletId) == 750000, await balance(walletId));
      final deposit = SavingModel.fromJson(rows.first);
      await savings.editSavingItem(saving: deposit, rawAmount: 300000, isDeposit: true, location: '', notes: '', posId: null);
      final edited = await db.from('savings').select('pos_id').eq('id', deposit.id).single();
      check('P3 sunting tanpa pos mengosongkan pos', edited['pos_id'] == null, edited);

      // P4 belanja dari tabungan: pos di baris tabungan (form memuat saldo saat dibuka)
      await input.fetchSavingsBalances();
      final r4 = await trx(cat: makan, expense: true, posId: save.id, fromSaving: true);
      final spendRow = await db
          .from('savings')
          .select('amount, pos_id')
          .eq('user_id', userId)
          .eq('name', savingName)
          .order('id', ascending: false)
          .limit(1)
          .single();
      check('P4 belanja dari tabungan: baris tabungan berpos', r4.success && spendRow['pos_id'] == save.id && (spendRow['amount'] as num) < 0,
          (r4.message, spendRow));

      // P5 rutin berpos dijalankan → transaksi berpos
      await recurring.addRecurring({
        'category_id': makan, 'wallet_id': walletId, 'amount': 5000, 'frequency': 'Bulanan',
        'start_date': _day(today), 'next_run_date': _day(today), 'note': 'E2E pos rutin', 'pos_id': spend.id,
      });
      final rec = await db.from('recurring_transactions').select().eq('category_id', makan).single();
      recurringIds.add(rec['id'] as int);
      check('P5 jadwal menyimpan pos', rec['pos_id'] == spend.id, rec);
      await db.rpc('run_due_recurring', params: {'p_today': _day(today)});
      final ran = await db.from('transactions').select('pos_id').eq('category_id', makan).eq('amount', 5000);
      check('P5 transaksi rutin membawa pos', ran.length == 1 && ran.single['pos_id'] == spend.id, ran);

      // P6 pos terakhir per kategori & per tabungan
      await pos.fetchAll();
      final st = container.read(posProvider);
      check('P6 pos terakhir kategori', st.lastByCategory[makan] == spend.id, st.lastByCategory[makan]);
      check('P6 pos terakhir tabungan', st.lastBySaving[savingKey(savingName)] == save.id, st.lastBySaving[savingKey(savingName)]);

      // P7 hapus pos: transaksi & jadwal kehilangan pos, tetap ada
      await db.from('pos').delete().eq('id', spend.id);
      posIds.remove(spend.id);
      final after = await db.from('transactions').select('pos_id').eq('category_id', makan);
      final recAfter = await db.from('recurring_transactions').select('pos_id').eq('id', rec['id']).single();
      check('P7 hapus pos: transaksi tetap, pos kosong', after.isNotEmpty && after.every((r) => r['pos_id'] == null), after);
      check('P7 hapus pos: jadwal tetap, pos kosong', recAfter['pos_id'] == null, recAfter);
      await db.from('recurring_transactions').update({'next_run_date': _day(today)}).eq('id', rec['id']);
      await db.rpc('run_due_recurring', params: {'p_today': _day(today)});
      final ran2 = await db.from('transactions').select('id').eq('category_id', makan).eq('amount', 5000);
      check('P7 jadwal tanpa pos tetap jalan', ran2.length == 2, ran2.length);
    } finally {
      for (final id in recurringIds) {
        await db.from('recurring_transactions').delete().eq('id', id);
      }
      final sv = await db.from('savings').select('id').eq('user_id', userId).eq('name', savingName);
      for (final r in sv) {
        await db.from('transactions').delete().eq('user_id', userId).like('note', '%[SAVING_ID:${r['id']}]%');
      }
      await db.from('savings').delete().eq('user_id', userId).eq('name', savingName);
      for (final id in walletIds) {
        await db.from('transactions').delete().eq('wallet_id', id);
        await db.from('wallets').delete().eq('id', id);
      }
      for (final id in catIds) {
        await db.from('transactions').delete().eq('category_id', id);
        await db.from('categories').delete().eq('id', id);
      }
      for (final id in posIds) {
        await db.from('pos').delete().eq('id', id);
      }
      // ignore: avoid_print
      print(_failures.isEmpty ? '\nSEMUA LULUS (pos)' : '\n${_failures.length} GAGAL (pos): ${_failures.join(' | ')}');
    }
    expect(_failures, isEmpty);
  }, skip: _skip, timeout: const Timeout(Duration(minutes: 3)));

  tearDownAll(() async {
    if (_skip) return;
    container.dispose();
    await db.auth.signOut();
  });
}
