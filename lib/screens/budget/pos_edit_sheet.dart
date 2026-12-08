import 'package:arthava/core/app_notification.dart';
import 'package:arthava/core/colors.dart';
import 'package:arthava/core/formatters.dart';
import 'package:arthava/core/money_rejection.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/services/pos_budget.dart';
import 'package:arthava/theme/app_text_styles.dart';
import 'package:arthava/widgets/app_buttons.dart';
import 'package:arthava/widgets/app_dialogs.dart';
import 'package:arthava/widgets/app_segmented_control.dart';
import 'package:arthava/widgets/app_swipe_tabs.dart';
import 'package:arthava/widgets/app_sheet.dart';
import 'package:arthava/widgets/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Pos baru ([item] null) atau ubah pos: nama, anggaran periode terpilih, hapus.
/// Mengembalikan true bila pos dihapus.
Future<bool?> showPosEditSheet(BuildContext context, {PosSummary? item}) {
  return showAppFormSheet<bool>(
    context: context,
    title: item == null ? 'Pos Baru' : 'Ubah Pos',
    builder: (_) => _PosForm(item: item),
  );
}

class _PosForm extends ConsumerStatefulWidget {
  const _PosForm({this.item});

  final PosSummary? item;

  @override
  ConsumerState<_PosForm> createState() => _PosFormState();
}

class _PosFormState extends ConsumerState<_PosForm> {
  late final TextEditingController _name = TextEditingController(text: widget.item?.pos.name ?? '');
  late final TextEditingController _amount = TextEditingController(
    text: widget.item?.budget == null
        ? ''
        : RupiahInputFormatter()
            .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: widget.item!.budget!.round().toString()))
            .text,
  );
  late PosKind _kind = widget.item?.pos.kind ?? PosKind.spend;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  bool get _hasPeriod => ref.read(posBudgetProvider).selected != null;

  Future<void> _save() async {
    if (_busy) return;
    final notifier = ref.read(posBudgetProvider.notifier);
    final item = widget.item;
    setState(() => _busy = true);
    try {
      var posId = item?.pos.id;
      if (item == null) {
        posId = (await notifier.addPos(_name.text, _kind)).id;
      } else if (_name.text.trim() != item.pos.name) {
        await notifier.renamePos(item.pos.id, _name.text);
      }
      final amount = parseRupiah(_amount.text).toDouble();
      if (_hasPeriod && (amount > 0 || item?.budget != null) && amount != item?.budget) {
        await notifier.setBudget(posId: posId!, amount: amount);
      }
      if (!mounted) return;
      Navigator.pop(context, false);
      AppNotification.success(context, item == null ? 'Pos dibuat!' : 'Pos disimpan!');
    } on MoneyRejection catch (e) {
      if (mounted) AppNotification.error(context, e.message);
    } catch (_) {
      if (mounted) AppNotification.error(context, 'Gagal menyimpan pos.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showAppConfirmDialog(
      context: context,
      title: 'Hapus Pos?',
      message: 'Transaksi dan tabungannya jadi tanpa pos, anggarannya ikut terhapus.',
    );
    if (!ok || !mounted) return;
    await ref.read(posBudgetProvider.notifier).deletePos(widget.item!.pos.id);
    if (!mounted) return;
    Navigator.pop(context, true);
    AppNotification.success(context, 'Pos dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final save = _kind == PosKind.save;
    final form = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.item == null) ...[
          AppSegmentedControl(
            labels: const ['Belanja', 'Menabung'],
            selectedIndex: save ? 1 : 0,
            onChanged: _setKind,
          ),
          const SizedBox(height: 14),
        ],
        AppTextField(controller: _name, label: 'Nama Pos', hint: save ? 'Contoh: Dana Darurat' : 'Contoh: Hiburan', textCapitalization: TextCapitalization.words),
        if (_hasPeriod) ...[
          const SizedBox(height: 14),
          AppTextField(
            controller: _amount,
            label: save ? 'Target periode ini' : 'Anggaran periode ini',
            hint: 'Rp 0 (kosongkan bila tanpa anggaran)',
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
          ),
        ],
        const SizedBox(height: 20),
        AppPrimaryButton(label: 'Simpan Pos', loading: _busy, onPressed: _save),
        if (widget.item != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : _delete,
            child: Text('Hapus Pos', style: AppTextStyles.bodyStrong.copyWith(color: AppColors.expense)),
          ),
        ],
      ],
    );
    if (widget.item != null) return form;
    // Geser sheet ke kiri/kanan = ganti Belanja/Menabung.
    return AppSwipeTabs(index: save ? 1 : 0, count: 2, onChanged: _setKind, child: form);
  }

  void _setKind(int i) => setState(() => _kind = i == 1 ? PosKind.save : PosKind.spend);
}

