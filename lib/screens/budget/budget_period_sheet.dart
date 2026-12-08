import 'package:arthava/core/app_notification.dart';
import 'package:arthava/core/colors.dart';
import 'package:arthava/core/formatters.dart';
import 'package:arthava/core/money_rejection.dart';
import 'package:arthava/models/budget_model.dart';
import 'package:arthava/models/budget_period_model.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/theme/app_text_styles.dart';
import 'package:arthava/widgets/app_buttons.dart';
import 'package:arthava/widgets/app_dialogs.dart';
import 'package:arthava/widgets/app_grouped_section.dart';
import 'package:arthava/widgets/app_list_row.dart';
import 'package:arthava/widgets/app_pickers.dart';
import 'package:arthava/widgets/app_sheet.dart';
import 'package:arthava/widgets/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Form periode: rentang tanggal dan anggaran tiap pos. [period] null = baru.
Future<void> showBudgetPeriodSheet(BuildContext context, {BudgetPeriodModel? period}) {
  return showAppFormSheet<void>(
    context: context,
    title: period == null ? 'Periode Baru' : 'Ubah Periode',
    builder: (_) => _PeriodForm(period: period),
  );
}

class _PeriodForm extends ConsumerStatefulWidget {
  const _PeriodForm({this.period});

  final BudgetPeriodModel? period;

  @override
  ConsumerState<_PeriodForm> createState() => _PeriodFormState();
}

class _PeriodFormState extends ConsumerState<_PeriodForm> {
  late DateTime _start;
  late DateTime _end;
  final _amounts = <int, TextEditingController>{};

  /// Batas kategori yang ikut tersimpan (dari periode ini, atau hasil salin).
  List<BudgetModel> _limits = const [];
  bool _busy = false;

  List<PosModel> get _pos => ref.read(posBudgetProvider).pos;

  @override
  void initState() {
    super.initState();
    final notifier = ref.read(posBudgetProvider.notifier);
    final p = widget.period;
    final (start, end) = p == null ? notifier.suggestNewPeriod() : (p.start, p.end);
    _start = start;
    _end = end;
    for (final pos in _pos) {
      _amounts[pos.id] = TextEditingController();
    }
    if (p != null && ref.read(posBudgetProvider).data?.period.id == p.id) {
      _fill(ref.read(posBudgetProvider).data!.budgets);
    }
  }

  @override
  void dispose() {
    for (final c in _amounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(List<BudgetModel> budgets) {
    final fmt = RupiahInputFormatter();
    for (final e in _amounts.entries) {
      final b = budgets.where((b) => b.posId == e.key && b.categoryId == null).firstOrNull;
      final text = b == null ? '' : b.amount.round().toString();
      e.value.value = fmt.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text));
    }
    _limits = budgets.where((b) => b.categoryId != null && _amounts.containsKey(b.posId)).toList();
  }

  Future<void> _pickRange() async {
    final range = await showAppDateRangePicker(
      context: context,
      initialRange: DateTimeRange(start: _start, end: _end),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035, 12, 31),
    );
    if (range != null && mounted) {
      setState(() {
        _start = range.start;
        _end = range.end;
      });
    }
  }

  Future<void> _copyPrevious() async {
    final notifier = ref.read(posBudgetProvider.notifier);
    final prev = notifier.previousOf(_start);
    if (prev == null) {
      AppNotification.error(context, 'Belum ada periode sebelumnya.');
      return;
    }
    final budgets = await notifier.budgetsOf(prev.id);
    if (!mounted) return;
    setState(() => _fill(budgets));
    AppNotification.success(context, 'Anggaran ${prev.label} disalin.');
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final items = [
      for (final e in _amounts.entries)
        if (parseRupiah(e.value.text) > 0)
          BudgetModel(id: 0, periodId: 0, posId: e.key, amount: parseRupiah(e.value.text).toDouble()),
      ..._limits,
    ];
    try {
      await ref.read(posBudgetProvider.notifier).savePeriod(id: widget.period?.id, start: _start, end: _end, items: items);
      if (!mounted) return;
      Navigator.pop(context);
      AppNotification.success(context, 'Periode disimpan!');
    } on MoneyRejection catch (e) {
      if (mounted) AppNotification.error(context, e.message);
    } catch (_) {
      if (mounted) AppNotification.error(context, 'Gagal menyimpan periode.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showAppConfirmDialog(
      context: context,
      title: 'Hapus Periode?',
      message: 'Anggaran periode ini ikut terhapus. Transaksi tidak berubah.',
    );
    if (!ok || !mounted) return;
    await ref.read(posBudgetProvider.notifier).deletePeriod(widget.period!.id);
    if (!mounted) return;
    Navigator.pop(context);
    AppNotification.success(context, 'Periode dihapus');
  }

  Widget _amountField(PosModel pos) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppTextField(
          controller: _amounts[pos.id]!,
          label: pos.kind == PosKind.save ? '${pos.name} (target)' : pos.name,
          hint: 'Rp 0',
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahInputFormatter()],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final range = BudgetPeriodModel(id: 0, start: _start, end: _end);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppGroupedSection(
          children: [
            AppListRow(
              leading: const AppIconTile(icon: PhosphorIconsFill.calendarBlank, color: AppColors.primary),
              title: range.label,
              subtitle: 'Tanggal mulai – selesai',
              showChevron: true,
              onTap: _pickRange,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: AppPillButton(label: 'Salin periode lalu', icon: PhosphorIconsBold.copy, onPressed: _copyPrevious),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('ANGGARAN POS', style: AppTextStyles.groupLabel),
        ),
        for (final pos in _pos) _amountField(pos),
        if (_limits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text('${_limits.length} batas kategori ikut disimpan.', style: AppTextStyles.caption),
          ),
        const SizedBox(height: 10),
        AppPrimaryButton(label: 'Simpan Periode', loading: _busy, onPressed: _save),
        if (widget.period != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : _delete,
            child: Text('Hapus Periode', style: AppTextStyles.bodyStrong.copyWith(color: AppColors.expense)),
          ),
        ],
      ],
    );
  }
}
