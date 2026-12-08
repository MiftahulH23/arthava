import 'package:arthava/core/colors.dart';
import 'package:arthava/theme/app_text_styles.dart';
import 'package:arthava/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Form sheet gaya Arthava: grabber, judul tebal di kiri, tombol tutup (×) bulat di kanan.
/// [cancelLabel] jadi label aksesibilitas tombol tutup.
/// Dibangun di atas [showAppBottomSheet] (Material ancestor, batas tinggi & keyboard sudah ditangani).
Future<T?> showAppFormSheet<T>({
  required BuildContext context,
  required String title,
  String cancelLabel = 'Batal',
  Widget? trailing,
  required WidgetBuilder builder,
}) {
  return showAppBottomSheet<T>(
    context: context,
    builder: (sheetContext) => _AppFormSheet(title: title, cancelLabel: cancelLabel, trailing: trailing, builder: builder),
  );
}

class _AppFormSheet extends StatelessWidget {
  const _AppFormSheet({required this.title, required this.cancelLabel, required this.trailing, required this.builder});

  final String title;
  final String cancelLabel;

  /// Aksi opsional di kanan header (mis. "Reset"), di sebelah tombol tutup.
  final Widget? trailing;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(color: AppColors.track, borderRadius: BorderRadius.circular(3)),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 48,
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.headline.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  if (trailing != null) ...[trailing!, const SizedBox(width: 4)],
                  _CloseButton(label: cancelLabel, onTap: () => Navigator.of(context).pop()),
                ],
              ),
            ),
            const SizedBox(height: 8),
            builder(context),
          ],
        ),
      ),
    );
  }
}

/// Tombol tutup bulat (×); area sentuh 44×44, label aksesibilitas [label].
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(color: AppColors.track, shape: BoxShape.circle),
              child: const Icon(PhosphorIconsBold.x, size: 16, color: AppColors.textSecondary),
            ),
          ),
        ),
      ),
    );
  }
}
