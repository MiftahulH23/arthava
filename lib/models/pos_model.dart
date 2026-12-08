/// Pos tempat uang dialokasikan (Kebutuhan, Keinginan, Tabungan, ...).
/// `spend` = Belanja (batas), `save` = Menabung (target).
enum PosKind { spend, save }

class PosModel {
  const PosModel({required this.id, required this.name, required this.kind, this.sortOrder = 0});

  final int id;
  final String name;
  final PosKind kind;
  final int sortOrder;

  factory PosModel.fromJson(Map<String, dynamic> json) => PosModel(
        id: json['id'] as int,
        name: json['name'] as String,
        kind: json['kind'] == 'save' ? PosKind.save : PosKind.spend,
        sortOrder: (json['sort_order'] as int?) ?? 0,
      );
}

/// Nilai kolom `pos.kind` di database.
String posKindValue(PosKind kind) => kind == PosKind.save ? 'save' : 'spend';
