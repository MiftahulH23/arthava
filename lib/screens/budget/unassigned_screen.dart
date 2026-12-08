import 'package:arthava/core/app_notification.dart';
import 'package:arthava/core/colors.dart';
import 'package:arthava/core/formatters.dart';
import 'package:arthava/core/money_rejection.dart';
import 'package:arthava/core/transaction_tags.dart';
import 'package:arthava/models/pos_model.dart';
import 'package:arthava/providers/pos_budget_provider.dart';
import 'package:arthava/services/pos_budget.dart';
import 'package:arthava/widgets/app_empty_state.dart';
import 'package:arthava/widgets/app_grouped_section.dart';
import 'package:arthava/widgets/app_list_row.dart';
import 'package:arthava/widgets/app_page_scaffold.dart';
import 'package:arthava/widgets/app_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

final _dayFmt = DateFormat('d MMM', 'id_ID');

/// Pengeluaran periode terpilih yang belum diberi pos; ketuk untuk memberi pos.
class UnassignedScreen extends ConsumerWidget {
  const UnassignedScreen({super.key});

  Future<void> _assign(BuildContext context, WidgetRef ref, Map<String, dynamic> t, List<PosModel> pos) async {
    final picked = await showAppFormSheet<int>(
      context: context,
      title: 'Pilih Pos',
      builder: (sheet) => AppGroupedSection(
        children: [
          for (final p in pos)
            AppListRow(
              leading: const AppIconTile(icon: PhosphorIconsFill.chartDonut, color: AppColors.primary),
              title: p.name,
              showChevron: true,
              onTap: () => Navigator.pop(sheet, p.id),
            ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    try {
      await ref.read(posBudgetProvider.notifier).assignPos(t['id'] as int, picked);
      if (context.mounted) AppNotification.success(context, 'Pos diberikan!');
    } on MoneyRejection catch (e) {
      if (context.mounted) AppNotification.error(context, e.message);
    } catch (_) {
      if (context.mounted) AppNotification.error(context, 'Gagal memberi pos.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(posBudgetProvider).data;
    final rows = data == null
        ? const <Map<String, dynamic>>[]
        : data.transactions.where((t) => t['pos_id'] == null && isCountedExpense(t)).toList();
    final spendPos = data?.pos.where((p) => p.kind == PosKind.spend).toList() ?? const <PosModel>[];
    return AppPageScaffold(
      title: 'Belum diberi pos',
      backLabel: 'Anggaran',
      children: [
        if (rows.isEmpty)
          const AppEmptyState(icon: PhosphorIconsFill.checkCircle, title: 'Semua pengeluaran sudah punya pos')
        else
          AppGroupedSection(
            header: data!.period.label,
            children: [
              for (final t in rows)
                AppListRow(
                  title: (t['categories']?['name'] as String?) ?? 'Umum',
                  subtitle: [
                    _dayFmt.format(DateTime.parse(t['date'] as String)),
                    if (stripTransactionTags(t['note']?.toString()).isNotEmpty) stripTransactionTags(t['note']?.toString()),
                  ].join(' · '),
                  value: formatRupiah(t['amount'] as num),
                  showChevron: true,
                  onTap: spendPos.isEmpty ? null : () => _assign(context, ref, t, spendPos),
                ),
            ],
          ),
      ],
    );
  }
}
