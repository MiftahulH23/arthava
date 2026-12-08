import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const items = [
    PosModel(id: 1, name: 'Kebutuhan', kind: PosKind.spend, sortOrder: 0),
    PosModel(id: 2, name: 'Keinginan', kind: PosKind.spend, sortOrder: 1),
    PosModel(id: 3, name: 'Tabungan', kind: PosKind.save, sortOrder: 2),
  ];

  test('lastPosByCategory mengambil baris terbaru, melewati pos kosong dan pos terhapus', () {
    // Baris sudah urut terbaru dulu (query mengurutkan menurun).
    final map = lastPosByCategory([
      {'category_id': 10, 'pos_id': null},
      {'category_id': 10, 'pos_id': 99}, // pos sudah dihapus
      {'category_id': 10, 'pos_id': 2},
      {'category_id': 10, 'pos_id': 1},
      {'category_id': 11, 'pos_id': 1},
    ], items);
    expect(map, {10: 2, 11: 1});
  });

  test('lastPosBySaving menyamakan nama tanpa beda spasi dan huruf besar', () {
    final map = lastPosBySaving([
      {'name': ' Liburan ', 'pos_id': 3},
      {'name': 'liburan', 'pos_id': null},
      {'name': 'Darurat', 'pos_id': 2}, // pos Belanja: bukan pos tabungan
    ], items);
    expect(map, {'liburan': 3});
    expect(savingKey(' LIBURAN'), 'liburan');
  });

  test('ofKind memisah pos Belanja dan Menabung sesuai urutan', () {
    const state = PosState(items: items);
    expect(state.ofKind(PosKind.spend).map((p) => p.id), [1, 2]);
    expect(state.ofKind(PosKind.save).map((p) => p.id), [3]);
  });

  test('validPosId mengosongkan pos yang tidak ada atau sifatnya salah', () {
    const state = PosState(items: items);
    expect(state.validPosId(2, PosKind.spend), 2);
    expect(state.validPosId(3, PosKind.spend), isNull);
    expect(state.validPosId(99, PosKind.spend), isNull);
    expect(state.validPosId(null, PosKind.save), isNull);
  });
}
