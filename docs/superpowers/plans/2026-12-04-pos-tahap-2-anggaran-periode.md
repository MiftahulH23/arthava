# Pos Tahap 2: Anggaran per Periode — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans
> (inline, default repo ini). Steps use checkbox (`- [ ]`) syntax.

**Goal:** Anggaran disusun per pos dalam periode tanggal bebas. Layar Anggaran,
detail pos, kelola pos, info sisa pos di form transaksi, dan kartu Beranda
memakai hitungan yang sama.
**Architecture:** Tabel `budget_periods` dan kolom `period_id`/`pos_id` di
`budgets`, divalidasi trigger. Tulisan lewat dua RPC transaksional. Hitungan
ada di satu fungsi Dart murni (`lib/services/pos_budget.dart`), dipakai
provider Anggaran, Beranda, dan form transaksi.
**Tech Stack:** Flutter 3.38.5, Riverpod 2, Supabase Postgres. Tanpa dependency
atau extension baru.
**Spec:** `docs/superpowers/specs/2026-12-04-pos-anggaran-design.md`

## Global Constraints

- Pos tetap opsional; anggaran tidak pernah memblokir transaksi atau saldo.
- Pengeluaran terhitung = kategori `is_expense`, tanggal dalam
  `[start_date, end_date]` (inklusif), bukan `[SAVING_ID:`/`[DEBT_ID:`.
- Menabung terhitung = baris `savings` berpos itu, `entry_date` dalam periode;
  ambil negatif; boleh minus.
- `Sisa untuk belanja = total anggaran Belanja − semua pengeluaran terhitung`
  (termasuk "Belum diberi pos"). Minus tampil "Lewat Rp …" (kata, bukan
  hanya warna).
- Hanya pola `docs/agents/ui.md`; tanpa mode gelap (app tidak punya).
- Commit hanya bila user minta. SQL ke database asli diuji dulu di
  `BEGIN … ROLLBACK`.

## Keputusan pelaksana

- **Tidak ada data untuk dikonversi:** `budgets` di database berisi 0 baris
  (dicek 2026-12-04). SQL konversi tetap ditulis (no-op), tapi UI pemotongan
  periode `is_migrated` dan bagian "Tanpa pos" tidak dibuat. Semua periode
  yang tumpang tindih ditolak.
- **Tumpang tindih** ditegakkan trigger dengan
  `pg_advisory_xact_lock(hashtext(user_id::text))`, bukan exclusion
  constraint (butuh `btree_gist`).
- **"Belum diberi pos"** di tahap 2 hanya menampilkan jumlah. Daftar dan
  penugasan pos menyusul di tahap 3.
- Layar `budget_detail_screen.dart` (per kategori per bulan) dan
  `budget_provider.dart` lama dihapus.

## Review Focus

- Transaksi tanggal `end_date` terhitung; `end_date + 1` tidak.
- Pos tanpa anggaran: pengeluarannya tetap dihitung, tanpa sisa/lewat.
- Batas kategori di pos tanpa anggaran ikut menambah total; batas kategori di
  pos beranggaran tidak.
- Sunting transaksi berpos di form: info sisa tidak menghitung nilai lama dua
  kali.
- Pos dihapus: anggarannya ikut hilang, transaksinya jadi "Belum diberi pos".

---

### Task 1: Migrasi periode

**Files:** Create `supabase/migrations/202612040002_budget_periods.sql`,
`supabase/tests/202612040002_budget_periods_test.sql`; modify
`docs/database/schema.md`.

**Produces:**
- `budget_periods(id, user_id default auth.uid(), start_date, end_date,
  is_migrated bool default false, created_at)`, `check (end_date >= start_date)`,
  RLS `auth.uid() = user_id`.
- `budgets`: `period_id bigint references budget_periods on delete cascade`,
  `pos_id bigint references pos on delete cascade`, `user_id` default
  `auth.uid()`; `category_id`, `month`, `year` nullable. Unique index
  `(period_id, coalesce(pos_id,0), coalesce(category_id,0))`.
- `save_budget_period(p_id bigint, p_start date, p_end date, p_items jsonb) returns bigint`:
  buat (p_id null) atau ubah periode, lalu ganti seluruh anggarannya dengan
  `p_items = [{pos_id, category_id, amount}]` (amount ≤ 0 dilewati).
- `set_budget(p_period_id bigint, p_pos_id bigint, p_category_id bigint, p_amount numeric) returns void`:
  upsert satu baris; `p_amount` null atau ≤ 0 menghapusnya.

Keputusan:
- Trigger `budget_period_guard` (insert/update): kunci advisory per user, lalu
  tolak tumpang tindih dengan pesan `Periode bertabrakan dengan <d MMM yyyy> –
  <d MMM yyyy>.`
- Trigger `budget_guard`: `period_id` dan `pos_id` wajib milik user; kategori
  milik user atau global; ada `pos_id` → `category_id` (bila ada) harus
  pengeluaran dan pos harus `spend`; pos `save` tidak boleh punya kategori.
  Baris lama `period_id is null` dibiarkan.
- Konversi: tiap `(user_id, month, year)` di `budgets` tanpa `period_id` →
  periode tanggal 1 s/d akhir bulan, `is_migrated = true`; `period_id`
  diisi. Assert jumlah baris dan total `amount` sama sebelum/sesudah.
- RPC `security invoker`, `set search_path = public`; grant `authenticated`,
  revoke `anon`.

- [ ] **1.** Tulis test SQL (pola `202612040001_pos_test.sql`, dua user
  sementara, `FAIL` bila salah): tumpang tindih ditolak (termasuk tepat di
  `end_date`), bersebelahan boleh; RPC buat/ubah/hapus anggaran;
  `set_budget` upsert dan hapus; user B tidak bisa memakai periode/pos A;
  hapus pos menghapus anggarannya; hapus periode menghapus anggarannya;
  kategori pemasukan di batas kategori ditolak.
- [ ] **2.** Dry run migrasi + test dalam `BEGIN … ROLLBACK` → `SEMUA LULUS`.
- [ ] **3.** Terapkan migrasi (`apply_migration`, nama `arthava_budget_periods`),
  jalankan test lagi → `SEMUA LULUS`. Perbarui `schema.md`.

### Task 2: Hitungan anggaran

**Files:** Create `lib/models/budget_period_model.dart`,
`lib/services/pos_budget.dart`, `test/services/pos_budget_test.dart`; replace
`lib/models/budget_model.dart`.

**Produces:**
- `BudgetPeriodModel{id, start, end, isMigrated}` + `contains(DateTime)`,
  `label` (`25 Nov – 24 Des 2026`).
- `BudgetModel{id, periodId, posId, categoryId, amount}`.
- `PeriodSummary summarizePeriod({required List<PosModel> pos, required List<BudgetModel> budgets, required List<Map<String,dynamic>> transactions, required List<Map<String,dynamic>> savings})`
  dengan `transactions` berisi `id, amount, category_id, pos_id, note, categories(name, is_expense)`
  dan `savings` berisi `id, name, amount, pos_id, entry_date` (keduanya sudah
  dibatasi periode oleh query).
- `PeriodSummary{spendBudget, spent, remaining, unassigned, items: List<PosSummary>, overCount}`.
- `PosSummary{pos, budget (double?), used, categories: List<CategoryUse>, savings: Map<String,double>}`,
  getter `left` (`budget - used`, null tanpa anggaran), `isOver`.
- `CategoryUse{categoryId, name, spent, limit (double?)}`, urut `spent` turun.

- [ ] **1.** Test (nilai Rupiah bulat): pengeluaran tanpa pos masuk
  `unassigned` dan mengurangi `remaining`; tag `[SAVING_ID:`/`[DEBT_ID:`
  dan pemasukan diabaikan; pos tanpa anggaran `left == null`; batas kategori
  di pos tanpa anggaran menambah `spendBudget`, di pos beranggaran tidak;
  pos Menabung `used` = setor − ambil, boleh minus, `savings` per nama;
  `overCount` menghitung pos Belanja dengan `used > budget` dan pos Menabung
  tidak; urutan `items` = `sort_order`. Jalankan → FAIL.
- [ ] **2.** Implementasi → PASS.

### Task 3: Provider anggaran

**Files:** Create `lib/providers/pos_budget_provider.dart`,
`test/providers/pos_budget_provider_test.dart`; delete
`lib/providers/budget_provider.dart` (dan pemakainya di Task 4).

**Produces:** `posBudgetProvider` (`NotifierProvider.autoDispose`) dengan
`PosBudgetState{periods (urut start turun), selected (BudgetPeriodModel?), budgets, summary (PeriodSummary?), isLoading}` dan:
- `fetchAll()`: periode + pos; pilih periode yang memuat hari ini, kalau tidak
  ada yang terbaru; muat ringkasannya.
- `select(BudgetPeriodModel)`, `step(int offset)` (panah; ke periode
  sebelum/sesudah).
- `savePeriod({int? id, required DateTime start, required DateTime end, required List<BudgetModel> items}) → Future<int>`
  (RPC `save_budget_period`; pesan server dilempar sebagai `MoneyRejection`).
- `deletePeriod(int id)`, `setBudget({required int posId, int? categoryId, double? amount})`
  untuk periode terpilih, `renamePos(int id, String name)`, `deletePos(int id)`.
- `suggestNewPeriod() → (DateTime, DateTime)`: mulai = sehari setelah
  `end` periode terakhir (atau hari ini), selesai = mulai + 1 bulan − 1 hari.
- `Future<PeriodSummary?> loadSummaryFor(DateTime date)` (top-level, untuk
  Beranda dan form transaksi): periode yang memuat `date` atau null.

- [ ] **1.** Test fungsi murni `suggestNewPeriod`-nya (diekstrak sebagai
  `nextPeriodRange(List<BudgetPeriodModel>, DateTime today)`): tanpa periode
  → hari ini s/d +1 bulan −1; setelah 25 Nov – 24 Des → 25 Des – 24 Jan;
  31 Jan → 28 Feb (akhir bulan dipotong). Dan `pickInitialPeriod`. FAIL →
  implementasi → PASS.

### Task 4: Layar Anggaran

**Files:** Rewrite `lib/screens/budget/budget_screen.dart`; create
`lib/screens/budget/budget_period_sheet.dart`; delete
`lib/screens/budget/budget_detail_screen.dart` dan test lamanya; rewrite
`test/screens/budget/budget_screen_test.dart`; update
`test/screenshots/b5_screenshots_test.dart`.

Susunan (mockup layar 1): baris periode (panah kiri/kanan, ketuk label →
daftar periode, "sisa N hari" bila berjalan), hero "Sisa untuk belanja"
(`AppHeroCard`, "Terpakai X dari Y", progress), `AppGroupedSection` pos:
Belanja "sisa Rp …"/"lewat Rp …"/"Rp … terpakai" (tanpa anggaran), Menabung
"kurang Rp …"/"tercapai"/"terkumpul Rp …"; baris "Belum diberi pos" bila
`unassigned > 0`, tanpa chevron. "+" → `showAppChoiceDialog`: Periode Baru,
Pos Baru. Tanpa periode: `AppEmptyState` dengan tombol "Buat Periode".

`budget_period_sheet.dart`: `showBudgetPeriodSheet(context, {BudgetPeriodModel? period})`
— rentang tanggal (`showAppDateRangePicker`), nominal per pos (Belanja dan
Menabung), "Salin periode lalu" (isi nominal & batas kategori periode
sebelumnya), simpan, hapus periode (konfirmasi) saat sunting. Tolakan server
tampil sebagai toast, sheet tetap terbuka.

- [ ] **1.** Widget test dengan fake notifier: empty state + "Buat
  Periode"; hero lewat tampil "Lewat Rp 150.000"; pos tanpa anggaran tampil
  "terpakai"; "Belum diberi pos" hanya bila ada; panah memanggil `step`;
  sheet periode mengirim item per pos dan tanggal saran; "Salin periode lalu"
  mengisi nominal. FAIL → implementasi → PASS.

### Task 5: Detail dan kelola pos

**Files:** Create `lib/screens/budget/pos_detail_screen.dart`,
`lib/screens/budget/pos_edit_sheet.dart`,
`test/screens/budget/pos_detail_screen_test.dart`.

- Belanja (mockup layar 2): hero (periode, "Lewat/Sisa Rp …", terpakai dari
  anggaran), "PER KATEGORI": nama, `spent` atau `spent / limit`, "N% dari
  <pos>", progress bila ada batas; "+ Beri batas kategori" (sheet: kategori
  pengeluaran + nominal → `setBudget`; peringatan teks bila jumlah batas >
  anggaran pos, tetap bisa simpan). Ketuk kategori: sheet daftar transaksi
  kategori itu di pos dan periode (tanggal, catatan, nominal). Geser batas
  untuk hapus.
- Menabung (mockup layar 3): hero "Terkumpul Rp …", "Kurang Rp … dari target"
  atau "Tercapai"; "PER TABUNGAN"; "RIWAYAT" setor (+) / ambil (−) dengan
  tanggal `entry_date`.
- "Ubah" (nav bar) → `pos_edit_sheet`: nama, anggaran periode ini, "Hapus
  Pos" (konfirmasi: "Transaksi dan tabungannya jadi tanpa pos, anggarannya
  ikut terhapus.").
- Pos baru dari "+" memakai sheet yang sama, ditambah pilihan sifat
  (`AppSegmentedControl` Belanja/Menabung).

- [ ] **1.** Widget test: urutan kategori menurut `spent`; persen; peringatan
  batas melebihi anggaran tidak memblokir; ketuk kategori membuka daftar;
  Menabung minus tampil apa adanya; hapus pos minta konfirmasi lalu
  memanggil `deletePos`; ganti nama ganda menampilkan pesan. FAIL →
  implementasi → PASS.

### Task 6: Info sisa pos di form transaksi

**Files:** Modify `lib/screens/input_transaction/input_transaction_screen.dart`;
test di `test/screens/input_transaction/input_transaction_pos_test.dart`.

**Consumes:** `loadSummaryFor(DateTime)` via
`posPeriodSummaryProvider = FutureProvider.autoDispose.family<PeriodSummary?, DateTime>`
(kunci = tanggal tanpa jam), didefinisikan di `pos_budget_provider.dart`.

- Di bawah chip pos (hanya pos Belanja dari dompet): `Sisa <pos> setelah ini:
  Rp …` atau `<pos> akan lewat Rp …`. Tanpa periode/anggaran: tidak tampil.
  Simpan tetap aktif.
- Sunting: bila pos dan periode transaksi lama sama, `used` dikurangi nilai
  lama dulu.

- [ ] **1.** Test: sisa tampil dengan nominal yang diketik; "akan lewat";
  tidak tampil tanpa anggaran; sunting tidak menghitung dua kali. FAIL →
  implementasi → PASS.

### Task 7: Kartu Beranda

**Files:** Modify `lib/providers/home_summary.dart`,
`lib/providers/home_provider.dart`, `lib/screens/home/home_screen.dart`,
`test/providers/home_summary_test.dart`, test kartu Beranda yang ada.

- `HomeSummary.budget` jadi `PeriodSummary?` (+ `BudgetPeriodModel?`);
  `summarizeBudgets` dihapus. Query lama `budgets.month/year` diganti
  `loadSummaryFor(today)`.
- Kartu: "Sisa Rp …" atau "Lewat Rp …", "N pos lewat" bila > 0, progress
  `spent / spendBudget`. Tanpa periode: "Belum ada periode" + "Buat".

- [ ] **1.** Test kartu: sisa, lewat dengan kata, jumlah pos lewat, empty.
  FAIL → implementasi → PASS.

### Task 8: E2E dan verifikasi

**Files:** Modify `test/e2e/planning_e2e_test.dart` (bagian anggaran pakai
provider baru); extend `test/e2e/pos_e2e_test.dart`.

- [ ] **1.** E2E: buat periode lewat provider, tumpang tindih ditolak dengan
  pesan, ringkasan cocok dengan transaksi/tabungan sungguhan (termasuk tanggal
  akhir), batas kategori, salin periode, hapus pos & periode; data "E2E …"
  dibersihkan.
- [ ] **2.** `flutter analyze --no-fatal-infos` → 0 error/warning;
  `flutter test` → hijau; semua `test/e2e/` → `SEMUA LULUS`.
- [ ] **3.** Screenshot harness: Anggaran (berisi, kosong, lewat), detail
  Belanja, detail Menabung, sheet periode, form transaksi dengan info sisa.
  Bandingkan dengan `docs/design/pos-anggaran-mockup.html`.
