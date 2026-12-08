@Tags(['screenshot'])
library;

import 'dart:async';

import 'package:arthava/widgets/app_dialogs.dart';
import 'package:arthava/widgets/app_pickers.dart';
import 'package:arthava/widgets/app_sheet.dart';
import 'package:arthava/widgets/app_text_field.dart';
import 'package:arthava/widgets/app_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screenshot_harness.dart';

/// Semua jenis modal bersama dalam satu set gambar, untuk memastikan
/// tidak ada yang masih berbentuk alert/sheet bawaan iOS.
void main() {
  final cases = <String, void Function(BuildContext)>{
    'modal_01_confirm_hapus': (c) => showAppConfirmDialog(
          context: c,
          title: 'Hapus Transaksi?',
          message: 'Data ini akan dihapus permanen dan saldo dompet dikembalikan.',
        ),
    'modal_02_confirm_biasa': (c) => showAppConfirmDialog(
          context: c,
          title: 'Tandai Lunas?',
          message: 'Utang ini akan dipindah ke riwayat.',
          confirmLabel: 'Tandai Lunas',
          destructive: false,
        ),
    'modal_03_pilihan_hapus': (c) => showAppChoiceDialog<String>(
          context: c,
          title: 'Hapus Catatan?',
          message: 'Pilih cara menghapus catatan utang ini.',
          choices: const [
            AppDialogChoice(label: 'Hapus & kembalikan saldo', value: 'refund'),
            AppDialogChoice(label: 'Hapus saja', value: 'keep', destructive: true),
          ],
        ),
    'modal_04_loading': (c) => runWithAppLoading(c, () => Completer<void>().future, message: 'Membaca struk...'),
    'modal_05_form_sheet': (c) => showAppFormSheet<void>(
          context: c,
          title: 'Pos Baru',
          builder: (_) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(controller: TextEditingController(), label: 'Nama Pos', hint: 'Contoh: Hiburan'),
              const SizedBox(height: 20),
              AppPrimaryButton(label: 'Simpan Pos', onPressed: () {}),
            ],
          ),
        ),
    'modal_06_date': (c) => showAppDatePicker(context: c, initialDate: DateTime(2026, 12, 8), firstDate: DateTime(2020), lastDate: DateTime(2030)),
    'modal_07_month': (c) => showAppMonthPicker(context: c, initialMonth: DateTime(2026, 12), firstYear: 2020, lastYear: 2030),
    'modal_08_range': (c) => showAppDateRangePicker(
          context: c,
          initialRange: DateTimeRange(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 31)),
          firstDate: DateTime(2020),
          lastDate: DateTime(2030),
        ),
    'modal_09_year': (c) => showAppYearPicker(context: c, initialYear: 2026, firstYear: 2020, lastYear: 2030),
  };

  for (final entry in cases.entries) {
    testWidgets(entry.key, (tester) async {
      await loadRealFonts(tester);
      await pumpScreen(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(child: TextButton(onPressed: () => entry.value(context), child: const Text('buka'))),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await saveScreenshot(tester, entry.key);
    }, skip: !screenshotFontsAvailable);
  }
}
