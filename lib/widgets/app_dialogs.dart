import 'package:arthava/theme/app_text_styles.dart';
import 'package:arthava/core/colors.dart';
import 'package:flutter/material.dart';

/// Dialog konfirmasi bergaya Arthava. `true` hanya bila tombol konfirmasi ditekan.
Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Hapus',
  String cancelLabel = 'Batal',
  bool destructive = true,
}) async {
  final result = await _showAppDialog<bool>(
    context,
    (dialogContext) => _AppDialogCard(
      title: title,
      message: message,
      actions: [
        _AppDialogButton(
          label: confirmLabel,
          style: destructive ? _ButtonStyle.destructive : _ButtonStyle.primary,
          onPressed: () => Navigator.of(dialogContext).pop(true),
        ),
        _AppDialogButton(
          label: cancelLabel,
          style: _ButtonStyle.plain,
          onPressed: () => Navigator.of(dialogContext).pop(false),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Satu pilihan di [showAppChoiceDialog].
class AppDialogChoice<T> {
  const AppDialogChoice({required this.label, required this.value, this.destructive = false});

  final String label;
  final T value;
  final bool destructive;
}

/// Dialog dengan beberapa pilihan (ditumpuk vertikal) + "Batal".
/// Pilihan pertama tombol utama. Mengembalikan `value` pilihan, atau null bila batal.
Future<T?> showAppChoiceDialog<T>({
  required BuildContext context,
  required String title,
  required String message,
  required List<AppDialogChoice<T>> choices,
  String cancelLabel = 'Batal',
}) {
  return _showAppDialog<T>(
    context,
    (dialogContext) => _AppDialogCard(
      title: title,
      message: message,
      actions: [
        for (var i = 0; i < choices.length; i++)
          _AppDialogButton(
            label: choices[i].label,
            style: choices[i].destructive
                ? (i == 0 ? _ButtonStyle.destructive : _ButtonStyle.destructiveSoft)
                : (i == 0 ? _ButtonStyle.primary : _ButtonStyle.soft),
            onPressed: () => Navigator.of(dialogContext).pop(choices[i].value),
          ),
        _AppDialogButton(
          label: cancelLabel,
          style: _ButtonStyle.plain,
          onPressed: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
}

/// Route dialog bersama: latar redup, kartu muncul dengan fade + sedikit membesar.
Future<T?> _showAppDialog<T>(BuildContext context, WidgetBuilder builder, {bool dismissible = true}) {
  return Navigator.of(context).push<T>(_appDialogRoute<T>(context, builder, dismissible: dismissible));
}

RawDialogRoute<T> _appDialogRoute<T>(BuildContext context, WidgetBuilder builder, {bool dismissible = true}) {
  return RawDialogRoute<T>(
    barrierDismissible: dismissible,
    barrierLabel: 'Tutup',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(curved), child: child),
      );
    },
  );
}

class _AppDialogCard extends StatelessWidget {
  const _AppDialogCard({required this.title, required this.message, required this.actions});

  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, textAlign: TextAlign.center, style: AppTextStyles.headline),
                    const SizedBox(height: 8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.subhead.copyWith(color: AppColors.textSecondary, height: 1.4),
                    ),
                    const SizedBox(height: 20),
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      actions[i],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _ButtonStyle { primary, destructive, soft, destructiveSoft, plain }

class _AppDialogButton extends StatelessWidget {
  const _AppDialogButton({required this.label, required this.style, required this.onPressed});

  final String label;
  final _ButtonStyle style;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (style) {
      _ButtonStyle.primary => (AppColors.primary, AppColors.white),
      _ButtonStyle.destructive => (AppColors.expense, AppColors.white),
      _ButtonStyle.soft => (AppColors.primarySoft, AppColors.primary),
      _ButtonStyle.destructiveSoft => (AppColors.expenseSoft, AppColors.expense),
      _ButtonStyle.plain => (Colors.transparent, AppColors.textSecondary),
    };
    return SizedBox(
      height: style == _ButtonStyle.plain ? 44 : 50,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: AppTextStyles.button.copyWith(
            color: fg,
            fontWeight: style == _ButtonStyle.plain ? FontWeight.w600 : FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// Loading (HUD) selama [task] berjalan. Tidak bisa ditutup pengguna;
/// selalu dilepas setelah [task] selesai atau gagal (error diteruskan).
/// Route dilepas lewat `removeRoute`, jadi aman walau [task] selesai sebelum
/// HUD sempat tampil atau ada route lain di atasnya.
Future<T> runWithAppLoading<T>(BuildContext context, Future<T> Function() task, {String? message}) async {
  final navigator = Navigator.of(context);
  final route = _appDialogRoute<void>(
    context,
    (_) => PopScope(canPop: false, child: _AppLoadingHud(message: message)),
    dismissible: false,
  );
  navigator.push(route);
  try {
    return await task();
  } finally {
    if (route.isActive) navigator.removeRoute(route);
  }
}

class _AppLoadingHud extends StatelessWidget {
  const _AppLoadingHud({this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          constraints: const BoxConstraints(minWidth: 120, maxWidth: 240),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.primary),
              ),
              if (message != null) ...[
                const SizedBox(height: 14),
                Text(message!, textAlign: TextAlign.center, style: AppTextStyles.subhead),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
