import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_provider.dart';
import 'package:arthava/widgets/app_pos_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// [AppPosPicker] yang membaca daftar pos dari [posProvider]; untuk sheet
/// yang tidak bisa `ref.watch` sendiri (StatefulBuilder).
class PosPickerField extends ConsumerWidget {
  const PosPickerField({required this.kind, required this.selectedId, required this.onChanged, super.key});

  final PosKind kind;
  final int? selectedId;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pos = ref.watch(posProvider);
    return AppPosPicker(
      kind: kind,
      items: pos.items,
      selectedId: selectedId,
      onChanged: onChanged,
      onCreate: (name) => ref.read(posProvider.notifier).addPos(name, kind),
    );
  }
}
