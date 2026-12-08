import 'package:arthava/screens/budget/pos_edit_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('sheet Pos Baru: geser kiri pindah ke Menabung, geser kanan kembali ke Belanja', (tester) async {
    await pumpApp(
      tester,
      Builder(builder: (context) => TextButton(onPressed: () => showPosEditSheet(context), child: const Text('buka'))),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    expect(find.text('Anggaran periode ini'), findsNothing); // tanpa periode: field nominal tidak tampil
    final label = find.text('Nama Pos');

    await tester.timedDrag(label, const Offset(-250, 0), const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Contoh: Dana Darurat'), findsOneWidget);

    await tester.timedDrag(label, const Offset(250, 0), const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Contoh: Hiburan'), findsOneWidget);
  });
}
