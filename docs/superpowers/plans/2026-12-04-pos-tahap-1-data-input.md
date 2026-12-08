# Pos Tahap 1: Data dan Input — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans
> (inline, default repo ini). Steps use checkbox (`- [ ]`) syntax.

**Goal:** Transaksi, transaksi rutin, dan tabungan bisa menyimpan pos opsional.
**Architecture:** Tabel `pos` baru dan kolom `pos_id` yang divalidasi database;
RPC uang lama menerima `p_pos_id`. Satu `posProvider` dan satu widget
`AppPosPicker` dipakai semua form.
**Tech Stack:** Flutter 3.38.5, Riverpod 2, Supabase Postgres. Tanpa dependency baru.
**Spec:** `docs/superpowers/specs/2026-12-04-pos-anggaran-design.md`

## Global Constraints

- Pos selalu opsional; tidak ada aturan saldo yang berubah.
- `kind`: `'spend'` (Belanja) untuk transaksi pengeluaran dan rutin
  pengeluaran, `'save'` (Menabung) untuk `savings`.
- Nama unik per user tanpa beda huruf besar, setelah trim.
- Budgets, layar Anggaran, dan info sisa pos tidak disentuh (tahap 2).
- SQL ke database asli hanya setelah user setuju dan cadangan dibuat.
- Aturan UI: `docs/agents/ui.md`. Commit hanya bila user minta.

## Review Focus

- Sunting transaksi `[SAVING_ID:` atau lama tanpa pos: tetap tersimpan, pos null.
- Ganti Pengeluaran → Pemasukan setelah memilih pos: pos terkirim null.
- Pos dihapus saat form terbuka: simpan tanpa pos, bukan gagal.
- Fetch pos gagal/offline: form tetap bisa dipakai tanpa pos.
- `run_due_recurring` untuk jadwal yang pos-nya sudah dihapus: tetap jalan.

---

### Task 1: Migrasi

**Files:** Create `supabase/migrations/202612040001_pos.sql`; modify
`docs/database/schema.md`; create `tool/db/test_pos.sql`, `tool/db/run.sh`.

**Produces:**
- `pos(id, user_id, name, kind, sort_order, created_at)`
- `pos_id bigint` di `transactions`, `recurring_transactions`, `savings`
- `savings.entry_date date not null`
- `save_transaction(p_id, p_category_id, p_wallet_id, p_amount, p_date, p_note, p_pos_id bigint default null)`
- `saving_transaction(..., p_date, p_pos_id bigint default null)`
- `spend_from_saving(..., p_note, p_pos_id bigint default null)`
- `edit_saving_item(..., p_notes, p_pos_id bigint default null)`

Keputusan:
- Pos awal per user: Kebutuhan (spend, 0), Keinginan (spend, 1), Tabungan
  (save, 2); dibuat untuk semua `auth.users` dan di `handle_new_user`.
- FK `(pos_id, user_id) → pos(id, user_id) on delete set null (pos_id)`, dengan
  `unique (id, user_id)` pada `pos`. Kedua kolom FK milik baris yang sama.
- Trigger `before insert or update of pos_id` menolak `kind` yang salah. Kategori
  pemasukan atau `[SAVING_ID:`/`[DEBT_ID:` di transaksi: `pos_id` dijadikan null
  (bukan ditolak). Trigger juga berjalan pada `update of category_id, note`.
- `pos_id` yang tidak ada atau milik user lain, lewat RPC: dijadikan null.
- Trigger menolak perubahan `pos.kind` bila sudah dirujuk.
- `spend_from_saving` menulis pos ke baris `savings`, bukan ke transaksi.
- `saving_transaction`/`spend_from_saving` mengisi `entry_date = p_date`.
  `deposit_to_target`: default `(now() at time zone 'Asia/Jakarta')::date`.
- Backfill `entry_date`: tanggal transaksi dengan tag `[SAVING_ID:<id>]` persis,
  kalau tidak ada `created_at` WIB.
- Fungsi versi lama di-`drop` sebelum dibuat; `revoke`/`grant` diulang seperti
  baseline. RLS `pos`: `auth.uid() = user_id` untuk USING dan WITH CHECK.
- Idempotent: dijalankan dua kali tanpa error dan tanpa pos ganda.

- [x] **1.** Tulis `tool/db/run.sh`: jalankan container `postgres:17`, buat stub
  `auth.users`, `auth.uid()` (dari `request.jwt.claim.sub`), role `anon`,
  `authenticated`, `service_role`, skema `extensions`; terapkan semua migrasi
  urut nama; jalankan `tool/db/test_*.sql` dengan `ON_ERROR_STOP`; hapus
  container di akhir.
- [x] **2.** Tulis `tool/db/test_pos.sql` (gagal dengan `raise exception`), sebagai
  role `authenticated`:
  - user baru punya tepat tiga pos;
  - `save_transaction` dengan pos menyimpan pos; tanpa argumen pos tetap jalan;
    saldo dompet 100.000 − 30.000 = 70.000 pada keduanya;
  - kategori pemasukan → `pos_id` null;
  - pos `save` di transaksi → ditolak; pos user lain → tersimpan null;
  - setor 600.000 lalu ambil 200.000 dengan pos → jumlah `savings` pos = 400.000;
  - ambil melebihi saldo → `SAVING_INSUFFICIENT`;
  - `spend_from_saving` 100.000 → `savings` berkurang dan transaksinya tanpa pos;
  - `edit_saving_item` mengganti dan mengosongkan pos;
  - `run_due_recurring` meneruskan pos; pos dihapus → tetap jalan, null;
  - hapus pos → transaksi dan savings tetap ada, `pos_id` null, `user_id` utuh;
  - user lain tidak melihat pos; `anon` tidak bisa memanggil RPC;
  - satu overload saja untuk tiap RPC di `pg_proc`.
- [x] **3.** `sh tool/db/run.sh` → FAIL (`relation "pos" does not exist`).
- [x] **4.** Tulis migrasi. Salin badan fungsi dari baseline, ubah hanya bagian pos.
- [x] **5.** `sh tool/db/run.sh` → `SEMUA LULUS`; migrasi juga lulus dijalankan dua kali.
- [x] **6.** Perbarui `docs/database/schema.md`.

### Task 2: Model dan provider

**Files:** Create `lib/models/pos_model.dart`, `lib/providers/pos_provider.dart`,
`test/models/pos_model_test.dart`, `test/providers/pos_provider_test.dart`;
modify model transaksi, saving, recurring.

**Produces:**
```dart
enum PosKind { spend, save }
class PosModel { final int id; final String name; final PosKind kind; final int sortOrder; }
class PosState {
  final List<PosModel> items;
  final Map<int, int> lastByCategory;   // kategori → pos
  final Map<String, int> lastBySaving;  // nama tabungan (trim, lowercase) → pos
  List<PosModel> ofKind(PosKind kind);
}
// posProvider: NotifierProvider.autoDispose<PosNotifier, PosState>
Future<void> fetchAll();
Future<PosModel> addPos(String name, PosKind kind);
Map<int, int> lastPosByCategory(List<Map<String, dynamic>> rows);   // terbaru dulu
Map<String, int> lastPosBySaving(List<Map<String, dynamic>> rows);
```
`int? posId` ditambahkan ke `TransactionModel`, `SavingModel`,
`RecurringTransactionModel` (kunci `pos_id`); `DateTime entryDate` ke `SavingModel`
(kunci `entry_date`, cadangan `createdAt`).

- [x] **1.** Test: `fromJson` dengan dan tanpa `pos_id`; `kind` tak dikenal →
  `spend`; helper mengambil baris terbaru, melewati pos null dan pos yang sudah
  dihapus; nama " Liburan " dan "liburan" sama.
- [x] **2.** Jalankan → FAIL.
- [x] **3.** Implementasi. Riwayat dibaca dari 500 baris terakhir berpos (urut
  `date`/`entry_date`, lalu `id`, menurun). Error fetch → state kosong. Nama
  ganda → pesan "Pos dengan nama ini sudah ada."
- [x] **4.** Jalankan → PASS.

### Task 3: `AppPosPicker`

**Files:** Create `lib/widgets/app_pos_picker.dart`,
`test/widgets/app_pos_picker_test.dart`; tambah baris di `docs/agents/ui.md`.

**Produces:**
```dart
AppPosPicker({required PosKind kind, required List<PosModel> items,
  required int? selectedId, required ValueChanged<int?> onChanged,
  required Future<PosModel?> Function(String name) onCreate, bool enabled = true})
```
Chip gaya kapsul sesuai mockup, label grup "Pos". "+ Baru" membuka
`showAppFormSheet` satu isian nama. Pos terpilih punya semantik `selected`.

- [x] **1.** Test: hanya `kind` yang sesuai tampil; ketuk memilih; ketuk lagi →
  `onChanged(null)`; `+ Baru` memanggil `onCreate` lalu memilih hasilnya; nama
  kosong ditolak; `enabled: false` tidak bereaksi; daftar kosong tetap ada `+ Baru`.
- [x] **2.** FAIL → **3.** implementasi → **4.** PASS.

### Task 4: Form transaksi dan scan struk

**Files:** `lib/screens/input_transaction/input_transaction_screen.dart`,
`lib/providers/input_transaction_provider.dart`, test di
`test/screens/input_transaction/`.

**Produces:** `saveTransaction(..., int? posId)`; mengirim `p_pos_id`.

- Pengeluaran dari dompet: pos `spend`; nilai awal `lastByCategory[kategori]`.
- Dari tabungan: pos `save`; nilai awal `lastBySaving`.
- Pemasukan dan mode baca-saja: tanpa picker, `posId` null.
- Ganti kategori/tabungan mengubah pos hanya selama user belum memilih sendiri;
  ganti sumber atau tipe mengosongkan pilihan.
- Sunting: nilai awal `transactionToEdit.posId`, dianggap pilihan user.

- [x] **1.** Test tiap butir di atas (fake merekam `posId`), ditambah baris pertama
  sampai keempat Review Focus. Jalankan → FAIL.
- [x] **2.** Implementasi. Pos terpilih yang tidak lagi ada di `items` dikirim null.
- [x] **3.** PASS, termasuk test lama.

### Task 5: Form rutin dan tabungan

**Files:** `lib/screens/recurring/recurring_screen.dart`,
`lib/screens/savings/savings_screen.dart`,
`lib/screens/savings/saving_detail_screen.dart`, `lib/providers/savings_provider.dart`,
test masing-masing.

**Produces:** `processSavingTransaction(..., int? posId)`,
`editSavingItem(..., int? posId)`; data rutin memuat `pos_id`.

- [x] **1.** Test: setor, ambil, setoran awal, dan sunting mengirim pos, juga saat
  kosong; nilai awal dari `lastBySaving`; rutin pengeluaran menyimpan pos, rutin
  pemasukan menyimpan null. Jalankan → FAIL.
- [x] **2.** Implementasi → **3.** PASS.

### Task 6: E2E dan verifikasi

**Files:** Create `test/e2e/pos_e2e_test.dart` (pola `planning_e2e_test.dart`).

- [x] **1.** E2E lewat provider asli: transaksi, setor/ambil, belanja dari tabungan,
  rutin, hapus pos; saldo sesuai; data "E2E …" dibersihkan.
- [x] **2.** `flutter analyze --no-fatal-infos` dan `flutter test` → hijau.
- [x] **3.** Minta persetujuan user, cadangkan database, jalankan migrasi.
- [x] **4.** Semua `test/e2e/` → lulus (bukan skip).
- [x] **5.** `run-and-screenshot`: form transaksi, rutin, setor, ambil; mode gelap.
