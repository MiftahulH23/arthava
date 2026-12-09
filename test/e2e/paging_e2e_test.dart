// E2E: data transaksi lebih dari 1.000 baris (batas max_rows Supabase).
// Dijalankan manual:
//   E2E_EMAIL=... E2E_PASSWORD=... flutter test test/e2e/paging_e2e_test.dart \
//     --dart-define-from-file=env.json
// Seed 1.100 pengeluaran + 1 pemasukan di tahun 2097, cek total Statistik,
// Riwayat, Export, dan Kalender, lalu hapus semua di `finally`.
import 'dart:io';

import 'package:arthava/providers/calendar_provider.dart';
import 'package:arthava/providers/stats_provider.dart';
import 'package:arthava/providers/transaction_history_provider.dart';
import 'package:arthava/services/export_report_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../tool/e2e/e2e_env.dart';

final _email = Platform.environment['E2E_EMAIL'];
final _password = Platform.environment['E2E_PASSWORD'];
final _env = readSupabaseEnv();
final _skip = _email == null || _password == null || _env == null;

const _expenseCount = 1100;
const _expenseAmount = 1000;
const _incomeAmount = 500000;

late SupabaseClient db;
late String userId;
final _failures = <String>[];

void check(String label, bool ok, [Object? detail]) {
  if (!ok) _failures.add(label);
  // ignore: avoid_print
  print('${ok ? 'PASS' : 'FAIL'}  $label${ok ? '' : '  ->  $detail'}');
}

/// Setter provider memicu fetch tanpa ditunggu; tunggu yang itu selesai,
/// lalu fetch sekali lagi dengan await supaya state pasti dari filter akhir.
Future<void> settle(Future<void> Function() fetch) async {
  await Future<void>.delayed(const Duration(seconds: 4));
  await fetch();
}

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
  });

  test('lebih dari 1.000 transaksi: Statistik, Riwayat, Export, Kalender lengkap', () async {
    final before = await db
        .from('transactions')
        .select('id')
        .eq('user_id', userId)
        .gte('date', '2097-01-01')
        .lte('date', '2097-12-31')
        .limit(1);
    expect(before, isEmpty, reason: 'akun E2E masih punya transaksi 2097 dari uji lain');

    final cats = <int>[];
    Future<int> cat(String name, bool isExpense) async {
      final r = await db
          .from('categories')
          .insert({'user_id': userId, 'name': name, 'is_expense': isExpense, 'icon_name': 'tag'})
          .select('id')
          .single();
      cats.add(r['id'] as int);
      return r['id'] as int;
    }

    final container = ProviderContainer();
    try {
      final expenseCat = await cat('E2E Paging Belanja', true);
      final incomeCat = await cat('E2E Paging Gaji', false);
      final start = DateTime(2097, 1, 1);
      final rows = [
        for (var i = 0; i < _expenseCount; i++)
          {
            'user_id': userId,
            'category_id': expenseCat,
            'amount': _expenseAmount,
            'date': start.add(Duration(days: i % 365)).toIso8601String().substring(0, 10),
            'note': 'E2E Paging',
          },
        {'user_id': userId, 'category_id': incomeCat, 'amount': _incomeAmount, 'date': '2097-06-15', 'note': 'E2E Paging'},
      ];
      for (var i = 0; i < rows.length; i += 500) {
        await db.from('transactions').insert(rows.sublist(i, (i + 500).clamp(0, rows.length)));
      }
      const expectedExpense = _expenseCount * _expenseAmount;

      // P1 Statistik Tahunan 2097, difilter ke kategori uji (inFilter di setiap halaman).
      container.listen(statsProvider, (_, _) {});
      final stats = container.read(statsProvider.notifier);
      stats
        ..setIsExpense(true)
        ..setFilterType('Tahunan')
        ..setSelectedDate(DateTime(2097, 6, 1))
        ..toggleCategoryFilter(expenseCat, true);
      await settle(stats.fetchStats);
      final statsTotal = container.read(statsProvider).totalAmount;
      check('P1 Statistik Tahunan 2097 = ${expectedExpense.toDouble()}', statsTotal == expectedExpense, statsTotal);

      // P5 Ganti Tahunan → Bulanan saat data tahunan (2 halaman) masih dimuat:
      // hasil Tahunan yang selesai belakangan tidak boleh menimpa Bulanan.
      // Juni 2097 = hari ke-151..180, terisi 3 kali (i % 365) → 90 transaksi.
      final slowYearly = stats.fetchStats();
      stats.setFilterType('Bulanan');
      await slowYearly;
      await Future<void>.delayed(const Duration(seconds: 4));
      final monthly = container.read(statsProvider);
      check('P5 Tahunan→Bulanan: total Juni 90000.0', monthly.filterType == 'Bulanan' && monthly.totalAmount == 90000,
          '${monthly.filterType} ${monthly.totalAmount}');

      // P2 Riwayat Tahunan 2097 pengeluaran.
      final historyProvider = transactionHistoryProvider(true);
      container.listen(historyProvider, (_, _) {});
      final history = container.read(historyProvider.notifier);
      history
        ..setFilterType('Tahunan')
        ..setSelectedDate(DateTime(2097, 6, 1));
      await settle(history.fetchTransactions);
      final historyTotal = container.read(historyProvider).totalAmount;
      check('P2 Riwayat Tahunan 2097 = ${expectedExpense.toDouble()}', historyTotal == expectedExpense, historyTotal);

      // P3 Export setahun.
      final export = await loadExportReport(db, startDate: DateTime(2097, 1, 1), endDate: DateTime(2097, 12, 31, 23, 59, 59));
      check(
        'P3 Export 2097: ${_expenseCount + 1} transaksi, keluar $expectedExpense, masuk $_incomeAmount',
        export.transactions.length == _expenseCount + 1 &&
            export.totalExpense == expectedExpense &&
            export.totalIncome == _incomeAmount,
        '${export.transactions.length} trx, keluar ${export.totalExpense}, masuk ${export.totalIncome}',
      );

      // P4 Kalender memuat semua transaksi 2097.
      container.listen(calendarProvider, (_, _) {});
      final calendar = container.read(calendarProvider.notifier);
      await settle(calendar.fetchTransactions);
      final in2097 = container
          .read(calendarProvider)
          .groupedTransactions
          .entries
          .where((e) => e.key.year == 2097)
          .fold<int>(0, (n, e) => n + e.value.length);
      check('P4 Kalender 2097 = ${_expenseCount + 1} transaksi', in2097 == _expenseCount + 1, in2097);
    } finally {
      container.dispose();
      await db.from('transactions').delete().eq('user_id', userId).eq('note', 'E2E Paging');
      for (final id in cats) {
        await db.from('categories').delete().eq('id', id);
      }
      // ignore: avoid_print
      print(_failures.isEmpty ? '\nSEMUA LULUS (paging)' : '\n${_failures.length} GAGAL: ${_failures.join(' | ')}');
    }
    expect(_failures, isEmpty);
  }, skip: _skip, timeout: const Timeout(Duration(minutes: 5)));
}
