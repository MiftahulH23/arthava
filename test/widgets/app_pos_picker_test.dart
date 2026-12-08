import 'package:arthava/models/pos_model.dart';
import 'package:arthava/widgets/app_pos_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

const _items = [
  PosModel(id: 1, name: 'Kebutuhan', kind: PosKind.spend),
  PosModel(id: 2, name: 'Keinginan', kind: PosKind.spend),
  PosModel(id: 3, name: 'Tabungan', kind: PosKind.save),
];

Future<List<int?>> _pump(
  WidgetTester tester, {
  PosKind kind = PosKind.spend,
  List<PosModel> items = _items,
  int? selectedId,
  bool enabled = true,
  Future<PosModel?> Function(String name)? onCreate,
}) async {
  final calls = <int?>[];
  await pumpApp(
    tester,
    Scaffold(
      body: AppPosPicker(
        kind: kind,
        items: items,
        selectedId: selectedId,
        onChanged: calls.add,
        onCreate: onCreate ?? (_) async => null,
        enabled: enabled,
      ),
    ),
  );
  return calls;
}

void main() {
  testWidgets('hanya pos dengan sifat yang diminta yang tampil', (tester) async {
    await _pump(tester);
    expect(find.text('Kebutuhan'), findsOneWidget);
    expect(find.text('Keinginan'), findsOneWidget);
    expect(find.text('Tabungan'), findsNothing);
    expect(find.text('POS'), findsOneWidget);
  });

  testWidgets('ketuk memilih, ketuk pos terpilih mengosongkan', (tester) async {
    final calls = await _pump(tester, selectedId: 1);
    await tester.tap(find.text('Keinginan'));
    await tester.tap(find.text('Kebutuhan'));
    expect(calls, [2, null]);
    expect(tester.getSemantics(find.text('Kebutuhan')), containsSemantics(isSelected: true));
  });

  testWidgets('+ Baru membuat pos lalu memilihnya; nama kosong ditolak', (tester) async {
    final created = <String>[];
    final calls = await _pump(tester, onCreate: (name) async {
      created.add(name);
      return PosModel(id: 9, name: name, kind: PosKind.spend);
    });
    await tester.tap(find.text('+ Baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Pos'));
    await tester.pumpAndSettle();
    expect(find.text('Nama pos wajib diisi.'), findsOneWidget);
    expect(created, isEmpty);

    await tester.enterText(find.byType(TextField), 'Hiburan');
    await tester.tap(find.text('Simpan Pos'));
    await tester.pumpAndSettle();
    expect(created, ['Hiburan']);
    expect(calls, [9]);
    expect(find.text('Simpan Pos'), findsNothing);
  });

  testWidgets('pesan dari onCreate ditampilkan dan sheet tetap terbuka', (tester) async {
    final calls = await _pump(tester, onCreate: (_) async => throw 'Pos dengan nama ini sudah ada.');
    await tester.tap(find.text('+ Baru'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kebutuhan');
    await tester.tap(find.text('Simpan Pos'));
    await tester.pumpAndSettle();
    expect(find.text('Pos dengan nama ini sudah ada.'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('enabled false tidak bereaksi; daftar kosong tetap punya + Baru', (tester) async {
    final calls = await _pump(tester, enabled: false, items: const []);
    expect(find.text('+ Baru'), findsOneWidget);
    await tester.tap(find.text('+ Baru'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan Pos'), findsNothing);
    expect(calls, isEmpty);
  });
}
