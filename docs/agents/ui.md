# UI

Material widgets styled to feel like iOS (not Cupertino): large left-aligned
titles, grouped inset lists, segmented controls, forms as bottom sheets.
Agree on a mockup with the user before a visual redesign.

## Tokens

- **Colors:** only `AppColors` (`lib/core/colors.dart`). No hex in screens or
  widgets; add a named constant. Allowed: `Colors.white`,
  `Colors.transparent`, wallet colors from data. Palette "iOS Blue"; green and
  red mean income and expense only.
- **Text:** `AppTextStyles` (`lib/theme/app_text_styles.dart`), Plus Jakarta
  Sans. Never call `GoogleFonts.*` in screens or widgets.
- **Icons:** `phosphor_flutter`, Regular inactive, Fill active. Hugeicons and
  Phosphor Duotone were tried and rejected by the user.
- **Theme:** Material 3 seeded from `AppColors.primary`; light/dark only via
  `toggleTheme(bool)` in `lib/core/theme_mode_manager.dart`.
- **forui:** `lib/theme/app_forui_theme.dart`. Build with `FThemeData(...)`;
  `.copyWith` on a preset doesn't reach per-widget styles.
- **Locale:** Bahasa Indonesia text; `id_ID` dates and Rupiah via `intl`.

## Shared widgets (`lib/widgets/`)

The constructor in code is the contract. Grep the class before using it.
Don't hand-roll an equivalent; add an optional parameter with a test.

| Need | Use |
|---|---|
| Page, nav bar, "+" | `AppPageScaffold` (`embedded: true` in Home tabs), `AppNavAction` |
| Grouped list | `AppGroupedSection`, `AppListRow`, `AppIconTile`, `AppCreateRow` |
| Pickers in a form | `AppSelectRow`, `AppWalletSelectRow`, `AppSearchableGroup` (search above 8 items) |
| Tabs | `AppSegmentedControl`, `AppChipTabs`, `AppSwipeTabs`, `AppSwipeTabBody` |
| Cards | `AppHeroCard`, `AppSurfaceCard`, `AppSummaryWidget`, `AppCallout` |
| Progress, badges | `AppProgressBar`, `AppProgressRing`, `AppChip`, `AppCountBadge` |
| Buttons, inputs | `AppPrimaryButton`, `AppPillButton`, `AppPill`, `AppSwitch`, `AppTextField`, `AppAmountField` |
| Pos | `AppPosPicker` (chip pos opsional + "+ Baru") |
| Other | `AppAmountDisplay`, `AppSwipeActions`, `AppEmptyState`, `AppBottomNav`, `AppSystemUi` |

An `AppSegmentedControl` that switches content (screen or sheet) is wrapped in
`AppSwipeTabs` so swiping also switches tabs. Filter chips (`AppChipTabs` for
periods) are not.

## Modals

All modals share one look; `test/architecture/modal_consistency_test.dart`
enforces it and its `_legacy` list stays empty.

- Confirm or choose: `showAppConfirmDialog`, `showAppChoiceDialog` (Arthava card:
  rounded white card, full-width buttons; never a Cupertino alert)
- Form or list: `showAppFormSheet` (bold title left, round × close right;
  no iOS "Batal" text link)
- Dates: `showAppDatePicker`, `showAppMonthPicker`, `showAppYearPicker`,
  `showAppDateRangePicker`, `showAppPeriodPicker`
- Blocking load: `runWithAppLoading`

Never call `showDialog`, `AlertDialog`, `showDatePicker`,
`showDateRangePicker`, `showModalBottomSheet` or `showAppBottomSheet` from a
screen.

## Layout rules

- "+" sits top right in the nav bar, not a FAB. Exceptions: the floating
  navbar and the Transfer/Tambah pill in Dompet.
- The blue hero card is only for a page's main figure.
- Delete asks for confirmation. Single-action pages use a bottom bar button.
- Empty state: `AppEmptyState`. Loading: primary `CircularProgressIndicator`.
- No unbounded `Center`/`Align`/`Expanded` in `bottomNavigationBar`; use
  `heightFactor: 1`.

## Screens and state

- `lib/screens/<feature>/<feature>_screen.dart`, a `ConsumerStatefulWidget`
  that reads a provider and runs no Supabase query itself.
- A visual change keeps every `onTap`, navigation, refresh, validation and
  toast.
- Check `mounted` after every `await`, including `Navigator.push`.
- Guard save buttons against double submit.
