import 'package:arthava/core/app_notification.dart';
import 'package:arthava/core/colors.dart';
import 'package:arthava/core/formatters.dart';
import 'package:arthava/core/money_rejection.dart';
import 'package:arthava/core/transaction_tags.dart';
import 'package:arthava/models/category_model.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/screens/budget/pos_edit_sheet.dart';
import 'package:arthava/services/pos_budget.dart';
import 'package:arthava/theme/app_text_styles.dart';
import 'package:arthava/widgets/app_buttons.dart';
import 'package:arthava/widgets/app_create_row.dart';
import 'package:arthava/widgets/app_empty_state.dart';
import 'package:arthava/widgets/app_grouped_section.dart';
import 'package:arthava/widgets/app_hero_card.dart';
import 'package:arthava/widgets/app_list_row.dart';
import 'package:arthava/widgets/app_page_scaffold.dart';
import 'package:arthava/widgets/app_progress.dart';
import 'package:arthava/widgets/app_select_row.dart';
import 'package:arthava/widgets/app_sheet.dart';
import 'package:arthava/widgets/app_swipe_actions.dart';
import 'package:arthava/widgets/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

final _dayFmt = DateFormat('d MMM', 'id_ID');

/// Detail satu pos di periode terpilih (mockup layar 2 dan 3).
class PosDetailScreen extends ConsumerWidget {
  const PosDetailScreen({required this.posId, super.key});

  final int posId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(posBudgetProvider).data;
    final item = data?.summary.items.where((i) => i.pos.id == posId).firstOrNull;
    if (data == null || item == null) {
      return const AppPageScaffold(
        title: 'Pos',
        backLabel: 'Anggaran',
        children: [AppEmptyState(icon: PhosphorIconsFill.chartDonut, title: 'Pos tidak ditemukan')],
      );
    }
    final save = item.pos.kind == PosKind.save;
    return AppPageScaffold(
      title: item.pos.name,
      backLabel: 'Anggaran',
      actions: [
        AppNavAction.text('Ubah', onPressed: () async {
          final deleted = await showPosEditSheet(context, item: item);
          if (deleted == true && context.mounted) Navigator.pop(context);
        }),
      ],
      children: [
        _Hero(item: item, periodLabel: data.period.label),
        if (save) ..._saveSections(item, data) else ..._spendSections(context, ref, item, data),
      ],
    );
  }

  List<Widget> _spendSections(BuildContext context, WidgetRef ref, PosSummary item, PeriodData data) {
    final total = item.used;
    return [
      AppGroupedSection(
        header: 'Per kategori',
        children: [
          for (final c in item.categories)
            AppSwipeActions(
              key: ValueKey('cat-${c.categoryId}'),
              deleteConfirmTitle: 'Hapus batas?',
              deleteConfirmMessage: 'Batas kategori ${c.name} dihapus. Pengeluarannya tetap dihitung.',
              onDelete: c.limit == null
                  ? null
                  : () => ref.read(posBudgetProvider.notifier).setBudget(posId: item.pos.id, categoryId: c.categoryId),
              child: _CategoryRow(
                use: c,
                share: total <= 0 ? 0 : c.spent / total,
                posName: item.pos.name,
                onTap: () => _showTransactions(context, item, c, data),
              ),
            ),
          AppCreateRow(label: 'Beri batas kategori', onTap: () => _showLimitSheet(context, item)),
        ],
      ),
    ];
  }

  List<Widget> _saveSections(PosSummary item, PeriodData data) {
    final history = data.savings.where((s) => s['pos_id'] == item.pos.id).toList();
    return [
      if (item.savings.isNotEmpty)
        AppGroupedSection(
          header: 'Per tabungan',
          children: [
            for (final e in item.savings.entries) AppListRow(title: e.key, value: formatRupiah(e.value)),
          ],
        ),
      AppGroupedSection(
        header: 'Riwayat',
        children: [
          if (history.isEmpty) const AppListRow(title: 'Belum ada setoran di periode ini'),
          for (final s in history)
            AppListRow(
              title: (s['amount'] as num) >= 0 ? 'Setor ${s['name']}' : 'Ambil dari ${s['name']}',
              subtitle: _dayFmt.format(DateTime.parse(s['entry_date'] as String)),
              value: formatRupiahSigned((s['amount'] as num).abs(), isIncome: (s['amount'] as num) >= 0),
              valueColor: (s['amount'] as num) >= 0 ? AppColors.income : AppColors.expense,
            ),
        ],
      ),
    ];
  }

  void _showTransactions(BuildContext context, PosSummary item, CategoryUse c, PeriodData data) {
    final rows = data.transactions
        .where((t) => t['pos_id'] == item.pos.id && t['category_id'] == c.categoryId && isCountedExpense(t))
        .toList();
    showAppFormSheet<void>(
      context: context,
      title: '${c.name} · ${item.pos.name}',
      builder: (_) => AppGroupedSection(
        children: [
          if (rows.isEmpty) const AppListRow(title: 'Belum ada transaksi'),
          for (final t in rows)
            AppListRow(
              title: stripTransactionTags(t['note']?.toString()).isEmpty ? c.name : stripTransactionTags(t['note']?.toString()),
              subtitle: _dayFmt.format(DateTime.parse(t['date'] as String)),
              value: formatRupiah(t['amount'] as num),
            ),
        ],
      ),
    );
  }

  void _showLimitSheet(BuildContext context, PosSummary item) {
    showAppFormSheet<void>(
      context: context,
      title: 'Batas Kategori',
      builder: (_) => _LimitForm(item: item),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.item, required this.periodLabel});

  final PosSummary item;
  final String periodLabel;

  @override
  Widget build(BuildContext context) {
    final save = item.pos.kind == PosKind.save;
    final budget = item.budget;
    final String headline;
    final String detail;
    if (save) {
      headline = 'Terkumpul ${formatRupiah(item.used)}';
      detail = budget == null
          ? 'Tanpa target'
          : item.used >= budget
              ? 'Tercapai dari target ${formatRupiah(budget)}'
              : 'Kurang ${formatRupiah(budget - item.used)} dari target ${formatRupiah(budget)}';
    } else if (budget == null) {
      headline = '${formatRupiah(item.used)} terpakai';
      detail = 'Tanpa anggaran';
    } else {
      headline = item.isOver ? 'Lewat ${formatRupiah(-item.left!)}' : 'Sisa ${formatRupiah(item.left!)}';
      detail = 'Terpakai ${formatRupiah(item.used)} dari ${formatRupiah(budget)}';
    }
    return AppHeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeroLabel(periodLabel),
          const SizedBox(height: 4),
          AppHeroAmount(headline, fontSize: 24),
          const SizedBox(height: 6),
          Text(detail, style: AppTextStyles.caption.copyWith(color: AppColors.white)),
          if (budget != null && budget > 0) ...[
            const SizedBox(height: 12),
            AppProgressBar(value: item.used / budget, color: AppColors.white, onDark: true),
          ],
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.use, required this.share, required this.posName, required this.onTap});

  final CategoryUse use;
  final double share;
  final String posName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final limit = use.limit;
    final over = limit != null && use.spent > limit;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(use.name, style: AppTextStyles.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      limit == null ? formatRupiah(use.spent) : '${formatRupiah(use.spent)} / ${formatRupiah(limit)}',
                      maxLines: 1,
                      style: AppTextStyles.subhead.copyWith(
                        fontWeight: FontWeight.w600,
                        color: over ? AppColors.expense : AppColors.textPrimary,
                      ),
                    ),
                  ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(PhosphorIconsRegular.caretRight, size: 16, color: AppColors.textSecondary),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${(share * 100).round()}% dari $posName · ${limit == null ? 'tanpa batas' : (over ? 'lewat ${formatRupiah(use.spent - limit)}' : 'sisa ${formatRupiah(limit - use.spent)}')}',
              style: AppTextStyles.caption,
            ),
            if (limit != null && limit > 0) ...[
              const SizedBox(height: 8),
              AppProgressBar(value: use.spent / limit, color: over ? AppColors.expense : AppColors.primary, height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _LimitForm extends ConsumerStatefulWidget {
  const _LimitForm({required this.item});

  final PosSummary item;

  @override
  ConsumerState<_LimitForm> createState() => _LimitFormState();
}

class _LimitFormState extends ConsumerState<_LimitForm> {
  final _amount = TextEditingController();
  List<CategoryModel> _categories = const [];
  int? _categoryId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(posBudgetProvider.notifier).expenseCategories();
      if (mounted) setState(() => _categories = list);
    } catch (_) {
      if (mounted) AppNotification.error(context, 'Gagal memuat kategori.');
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// Jumlah batas setelah disimpan melebihi anggaran pos.
  bool get _exceedsPos {
    final budget = widget.item.budget;
    if (budget == null) return false;
    final others = widget.item.categories
        .where((c) => c.limit != null && c.categoryId != _categoryId)
        .fold(0.0, (a, c) => a + c.limit!);
    return others + parseRupiah(_amount.text) > budget;
  }

  Future<void> _save() async {
    if (_busy) return;
    final amount = parseRupiah(_amount.text).toDouble();
    if (_categoryId == null || amount <= 0) {
      AppNotification.error(context, 'Pilih kategori dan isi nominal batas.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(posBudgetProvider.notifier).setBudget(posId: widget.item.pos.id, categoryId: _categoryId, amount: amount);
      if (!mounted) return;
      Navigator.pop(context);
      AppNotification.success(context, 'Batas kategori disimpan!');
    } on MoneyRejection catch (e) {
      if (mounted) AppNotification.error(context, e.message);
    } catch (_) {
      if (mounted) AppNotification.error(context, 'Gagal menyimpan batas.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppGroupedSection(
          children: [
            AppSelectRow<int>(
              leading: const AppIconTile(icon: PhosphorIconsFill.tag, color: AppColors.expense),
              title: 'Kategori',
              placeholder: _categories.isEmpty ? 'Memuat...' : 'Pilih Kategori',
              value: _categoryId,
              options: [for (final c in _categories) AppSelectOption(c.id, c.name)],
              onChanged: (v) => setState(() => _categoryId = v),
            ),
          ],
        ),
        const SizedBox(height: 14),
        AppTextField(
          controller: _amount,
          label: 'Batas di ${widget.item.pos.name}',
          hint: 'Rp 0',
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahInputFormatter()],
          onChanged: (_) => setState(() {}),
        ),
        if (_exceedsPos)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              'Jumlah batas kategori melebihi anggaran ${widget.item.pos.name}. Tetap bisa disimpan.',
              style: AppTextStyles.caption.copyWith(color: AppColors.tintOrange),
            ),
          ),
        const SizedBox(height: 20),
        AppPrimaryButton(label: 'Simpan Batas', loading: _busy, onPressed: _save),
      ],
    );
  }
}

