import 'package:arthava/core/colors.dart';
import 'package:arthava/core/formatters.dart';
import 'package:arthava/models/budget_period_model.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/screens/budget/budget_period_sheet.dart';
import 'package:arthava/screens/budget/pos_detail_screen.dart';
import 'package:arthava/screens/budget/pos_edit_sheet.dart';
import 'package:arthava/screens/budget/unassigned_screen.dart';
import 'package:arthava/services/pos_budget.dart';
import 'package:arthava/theme/app_text_styles.dart';
import 'package:arthava/widgets/app_buttons.dart';
import 'package:arthava/widgets/app_dialogs.dart';
import 'package:arthava/widgets/app_empty_state.dart';
import 'package:arthava/widgets/app_grouped_section.dart';
import 'package:arthava/widgets/app_hero_card.dart';
import 'package:arthava/widgets/app_list_row.dart';
import 'package:arthava/widgets/app_page_scaffold.dart';
import 'package:arthava/widgets/app_progress.dart';
import 'package:arthava/widgets/app_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Status singkat satu pos untuk baris daftar dan detail.
({String text, Color color}) posStatus(PosSummary s) {
  if (s.pos.kind == PosKind.save) {
    if (s.budget == null) return (text: 'terkumpul ${formatRupiah(s.used)}', color: AppColors.textSecondary);
    final short = s.budget! - s.used;
    return short <= 0
        ? (text: 'tercapai', color: AppColors.primary)
        : (text: 'kurang ${formatRupiah(short)}', color: AppColors.textPrimary);
  }
  if (s.budget == null) return (text: '${formatRupiah(s.used)} terpakai', color: AppColors.textSecondary);
  return s.isOver
      ? (text: 'lewat ${formatRupiah(-s.left!)}', color: AppColors.expense)
      : (text: 'sisa ${formatRupiah(s.left!)}', color: AppColors.textPrimary);
}

class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final choice = await showAppChoiceDialog<String>(
      context: context,
      title: 'Tambah',
      message: 'Buat periode anggaran atau pos baru.',
      choices: const [
        AppDialogChoice(label: 'Periode Baru', value: 'period'),
        AppDialogChoice(label: 'Pos Baru', value: 'pos'),
      ],
    );
    if (!context.mounted) return;
    if (choice == 'period') {
      await showBudgetPeriodSheet(context);
    } else if (choice == 'pos') {
      await showPosEditSheet(context);
    }
  }

  void _openPeriods(BuildContext context, WidgetRef ref) {
    final state = ref.read(posBudgetProvider);
    showAppFormSheet<void>(
      context: context,
      title: 'Periode',
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppGroupedSection(
            children: [
              for (final p in state.periods)
                AppListRow(
                  title: p.label,
                  trailing: p.id == state.selected?.id
                      ? const Icon(PhosphorIconsBold.check, color: AppColors.primary, size: 20)
                      : null,
                  onTap: () {
                    Navigator.pop(sheet);
                    ref.read(posBudgetProvider.notifier).select(p);
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (state.selected != null)
            AppPrimaryButton(
              label: 'Ubah Periode Ini',
              onPressed: () {
                Navigator.pop(sheet);
                showBudgetPeriodSheet(context, period: state.selected);
              },
            ),
        ],
      ),
    );
  }

  Widget _periodBar(BuildContext context, WidgetRef ref, PosBudgetState state) {
    final notifier = ref.read(posBudgetProvider.notifier);
    final period = state.selected!;
    return Row(
      children: [
        AppPill(
          label: '',
          icon: PhosphorIconsBold.caretLeft,
          onTap: notifier.canStepBack ? () => notifier.step(-1) : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AppPill(
            label: period.label,
            icon: PhosphorIconsFill.calendarBlank,
            trailing: const Icon(PhosphorIconsRegular.caretDown, size: 16, color: AppColors.textSecondary),
            expand: true,
            onTap: () => _openPeriods(context, ref),
          ),
        ),
        const SizedBox(width: 8),
        AppPill(
          label: '',
          icon: PhosphorIconsBold.caretRight,
          onTap: notifier.canStepForward ? () => notifier.step(1) : null,
        ),
      ],
    );
  }

  Widget _hero(PeriodSummary s, BudgetPeriodModel period) {
    final over = s.remaining < 0;
    final now = DateTime.now();
    return AppHeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeroLabel(period.contains(now) ? 'Sisa untuk belanja · ${period.daysLeft(now)} hari lagi' : 'Sisa untuk belanja'),
          const SizedBox(height: 4),
          AppHeroAmount(over ? 'Lewat ${formatRupiah(-s.remaining)}' : formatRupiah(s.remaining), fontSize: 26),
          const SizedBox(height: 6),
          Text(
            'Terpakai ${formatRupiah(s.spent)} dari ${formatRupiah(s.spendBudget)}',
            style: AppTextStyles.caption.copyWith(color: AppColors.white),
          ),
          const SizedBox(height: 12),
          AppProgressBar(
            value: s.spendBudget <= 0 ? (s.spent > 0 ? 1 : 0) : s.spent / s.spendBudget,
            color: over ? AppColors.expense : AppColors.white,
            onDark: true,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(posBudgetProvider);
    final data = state.data;
    return AppPageScaffold(
      title: 'Anggaran',
      backLabel: 'Beranda',
      actions: [AppNavAction.add(onPressed: () => _add(context))],
      children: [
        if (state.isLoading)
          const Padding(
            padding: EdgeInsets.only(top: 60),
            child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
          )
        else if (data == null)
          AppEmptyState(
            icon: PhosphorIconsFill.chartDonut,
            title: 'Belum ada periode anggaran',
            subtitle: 'Tentukan tanggal mulai dan selesai, lalu bagi uangmu ke tiap pos.',
            action: AppPillButton(
              label: 'Buat Periode',
              icon: PhosphorIconsBold.plus,
              onPressed: () => showBudgetPeriodSheet(context),
            ),
          )
        else ...[
          _periodBar(context, ref, state),
          _hero(data.summary, data.period),
          AppGroupedSection(
            header: 'Pos',
            children: [
              for (final item in data.summary.items) _PosRow(item: item),
              if (data.summary.unassigned > 0)
                AppListRow(
                  title: 'Belum diberi pos',
                  value: formatRupiah(data.summary.unassigned),
                  showChevron: true,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UnassignedScreen())),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PosRow extends StatelessWidget {
  const _PosRow({required this.item});

  final PosSummary item;

  @override
  Widget build(BuildContext context) {
    final status = posStatus(item);
    final save = item.pos.kind == PosKind.save;
    final budget = item.budget;
    final subtitle = budget == null
        ? (save ? 'Tanpa target' : 'Tanpa anggaran')
        : save
            ? 'Terkumpul ${formatRupiah(item.used)} dari ${formatRupiah(budget)}'
            : '${formatRupiah(item.used)} dari ${formatRupiah(budget)}';
    final progress = budget == null || budget <= 0 ? null : item.used / budget;
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PosDetailScreen(posId: item.pos.id)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(item.pos.name, style: AppTextStyles.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      status.text,
                      maxLines: 1,
                      style: AppTextStyles.subhead.copyWith(color: status.color, fontWeight: FontWeight.w700),
                    ),
                  ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(PhosphorIconsRegular.caretRight, size: 16, color: AppColors.textSecondary),
              ],
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: AppTextStyles.caption),
            if (progress != null) ...[
              const SizedBox(height: 8),
              AppProgressBar(
                value: progress,
                color: item.isOver ? AppColors.expense : AppColors.primary,
                height: 6,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
