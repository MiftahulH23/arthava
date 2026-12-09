# Transaksi > 1.000 baris — Rencana

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans.

**Goal:** Semua query transaksi mengembalikan seluruh baris walau > 1.000.

**Spec:** `docs/superpowers/specs/2026-12-09-transactions-paging-design.md`

## Global Constraints

- Rumus hitungan tidak berubah; hanya cara mengambil baris.
- Setiap query yang dipaging diurutkan `date` lalu `id` (arah sesuai layar).
- `.order()` selalu dengan `ascending:` eksplisit.

## Review Focus

1. Query yang dipaging tanpa urutan tetap → baris dobel/hilang.
2. Builder Supabase dipakai ulang antar halaman → filter/range bertumpuk.
3. Beranda: batas akhir bulan (tanggal 31, Februari) dan zona waktu.
4. Tepat 1.000 / 2.000 baris → harus ada satu permintaan tambahan yang kosong.
5. Riwayat/Statistik: filter kategori/dompet (`inFilter`) tetap terpasang di
   setiap halaman.

---

### Task 1: `fetchAllPages`

**Files:** Create `lib/services/supabase_paging.dart`,
`test/services/supabase_paging_test.dart`; Modify `lib/services/ai_tools.dart`,
`test/services/ai_tools_test.dart` (pindahkan tes `fetchPaged`).

**Produces:** `Future<List<Map<String, dynamic>>> fetchAllPages(
Future<List<Map<String, dynamic>>> Function(int from, int to) page,
{int pageSize = 1000, int? limit})`.

Tes: 2.500 baris → 3 panggilan `(0,999) (1000,1999) (2000,2999)`; limit 5000
dari 9000 → 5000, panggilan terakhir `(4000,4999)`; tepat 2.000 → 3 panggilan,
2.000 baris; 0 baris → 1 panggilan. `ai_tools` memakai `fetchAllPages`.

Commit: `refactor(data): share Supabase paging helper`

### Task 2: Pakai di provider & export

**Files:** `home_provider.dart` (filter bulan berjalan + paging),
`calendar_provider.dart`, `stats_provider.dart`,
`transaction_history_provider.dart`, `export_report_service.dart`,
`pos_budget_provider.dart`.

Setiap query: closure `(from, to) => <query lengkap + filter>.order('date',
…).order('id', …).range(from, to)`. Arah urutan: Kalender & Anggaran desc,
lainnya asc. Beranda: `gte` tanggal 1, `lte` hari terakhir bulan ini.

Tes: suite yang ada tetap hijau (perilaku < 1.000 sama).

Commit: `fix(data): page transaction queries past 1000 rows`

### Task 3: E2E 1.100 baris

**File:** Create `test/e2e/paging_e2e_test.dart` (pola `tools_assets_e2e_test`).

Seed: dompet + kategori pengeluaran + kategori pemasukan "E2E Paging",
1.100 pengeluaran @ Rp 1.000 tersebar 2099-01-01..2099-12-31 (3 per hari),
1 pemasukan Rp 500.000. Cek:
- P1 Statistik Tahunan 2099 pengeluaran = 1.100.000 (`statsProvider`).
- P2 Riwayat Tahunan 2099 pengeluaran = 1.100.000.
- P3 Export 2099 pengeluaran 1.100.000, pemasukan 500.000, 1.101 transaksi.
- P4 Kalender memuat 1.101 transaksi 2099.
Bersihkan di `finally`. Insert dalam batch ≤ 500.

Commit: `test(data): E2E for more than 1000 transactions`

### Final

Review seluruh branch (reviewer baru), perbaiki Critical/Important dengan TDD,
suite penuh + analyze + E2E, laporkan.
