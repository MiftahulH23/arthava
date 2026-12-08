import 'package:arthava/providers/input_transaction_provider.dart';
import 'package:arthava/screens/input_transaction/input_transaction_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _wallets = [
  {'id': 1, 'name': 'BCA', 'balance': 100000, 'min_balance': 0},
  {'id': 2, 'name': 'SeaBank', 'balance': 50000, 'min_balance': 0},
];

class _LastWalletNotifier extends InputTransactionNotifier {
  _LastWalletNotifier(this.lastWalletId);

  final int? lastWalletId;

  @override
  InputTransactionState build() {
    Future.microtask(() => state = InputTransactionState(wallets: _wallets, lastWalletId: lastWalletId));
    return const InputTransactionState();
  }
}

void main() {
  group('defaultWalletId', () {
    test('dompet transaksi terakhir bila masih ada', () {
      expect(const InputTransactionState(wallets: _wallets, lastWalletId: 2).defaultWalletId, 2);
    });

    test('dompet pertama bila belum ada transaksi atau dompetnya sudah dihapus', () {
      expect(const InputTransactionState(wallets: _wallets).defaultWalletId, 1);
      expect(const InputTransactionState(wallets: _wallets, lastWalletId: 99).defaultWalletId, 1);
    });

    test('null bila belum ada dompet', () {
      expect(const InputTransactionState().defaultWalletId, isNull);
    });
  });

  testWidgets('form baru memilih dompet yang terakhir dipakai', (tester) async {
    await pumpApp(
      tester,
      const InputTransactionScreen(initialIsExpense: true),
      overrides: [inputTransactionProvider.overrideWith(() => _LastWalletNotifier(2))],
      size: const Size(600, 1400),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('SeaBank'), findsOneWidget);
    expect(find.text('BCA'), findsNothing);
  });
}
