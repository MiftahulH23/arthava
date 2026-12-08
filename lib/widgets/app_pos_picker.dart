import 'package:arthava/core/colors.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/theme/app_text_styles.dart';
import 'package:arthava/widgets/app_buttons.dart';
import 'package:arthava/widgets/app_sheet.dart';
import 'package:arthava/widgets/app_text_field.dart';
import 'package:flutter/material.dart';

/// Pilihan pos opsional di form (chip kapsul). Ketuk pos terpilih untuk
/// mengosongkan; "+ Baru" membuat pos lewat [onCreate] lalu memilihnya.
class AppPosPicker extends StatelessWidget {
  const AppPosPicker({
    required this.kind,
    required this.items,
    required this.selectedId,
    required this.onChanged,
    required this.onCreate,
    this.enabled = true,
    super.key,
  });

  final PosKind kind;
  final List<PosModel> items;
  final int? selectedId;
  final ValueChanged<int?> onChanged;

  /// Membuat pos bernama [name]; boleh melempar pesan (String) untuk ditampilkan.
  final Future<PosModel?> Function(String name) onCreate;
  final bool enabled;

  Future<void> _create(BuildContext context) async {
    final pos = await showAppFormSheet<PosModel>(
      context: context,
      title: kind == PosKind.save ? 'Pos Menabung Baru' : 'Pos Belanja Baru',
      builder: (_) => _CreatePosForm(onCreate: onCreate),
    );
    if (pos != null) onChanged(pos.id);
  }

  @override
  Widget build(BuildContext context) {
    final shown = items.where((p) => p.kind == kind).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), // sejajar header AppGroupedSection
          child: Text('POS', style: AppTextStyles.groupLabel),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in shown)
              _PosChip(
                label: p.name,
                selected: p.id == selectedId,
                onTap: enabled ? () => onChanged(p.id == selectedId ? null : p.id) : null,
              ),
            _PosChip(label: '+ Baru', selected: false, add: true, onTap: enabled ? () => _create(context) : null),
          ],
        ),
      ],
    );
  }
}

class _PosChip extends StatelessWidget {
  const _PosChip({required this.label, required this.selected, required this.onTap, this.add = false});

  final String label;
  final bool selected;
  final bool add;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color fg = selected ? Colors.white : (add ? AppColors.primary : AppColors.textPrimary);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          // Tanpa `alignment`: kapsul selebar teksnya, bukan selebar baris Wrap.
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.textPrimary : (add ? AppColors.primarySoft : AppColors.track),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w600, color: fg),
          ),
        ),
      ),
    );
  }
}

class _CreatePosForm extends StatefulWidget {
  const _CreatePosForm({required this.onCreate});

  final Future<PosModel?> Function(String name) onCreate;

  @override
  State<_CreatePosForm> createState() => _CreatePosFormState();
}

class _CreatePosFormState extends State<_CreatePosForm> {
  final _name = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Nama pos wajib diisi.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final pos = await widget.onCreate(name);
      if (!mounted) return;
      Navigator.pop(context, pos);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is String ? e : 'Gagal membuat pos.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _name,
          hint: 'Nama pos',
          autofocus: true,
          textCapitalization: TextCapitalization.words,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(_error!, style: AppTextStyles.caption.copyWith(color: AppColors.expense)),
          ),
        const SizedBox(height: 16),
        AppPrimaryButton(label: 'Simpan Pos', loading: _saving, onPressed: _save),
      ],
    );
  }
}
