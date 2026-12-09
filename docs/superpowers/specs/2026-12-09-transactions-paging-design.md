# Transaksi lebih dari 1.000 baris — desain

Disetujui user 2026-12-09.

## Masalah

Supabase (PostgREST) memotong setiap respons di `max_rows` = 1000, walau
`.limit()` lebih besar, dan tidak memberi tanda. Query transaksi yang bisa
melewati 1.000 baris menghasilkan total dan daftar yang kurang tanpa ada
peringatan:

- Beranda (`home_provider.fetchHomeData`): ambil SEMUA transaksi, padahal
  yang dihitung hanya bulan ini.
- Kalender (`calendar_provider.fetchTransactions`): ambil semua transaksi,
  terbaru dulu, sehingga bulan lama hilang.
- Statistik & Riwayat (`stats_provider`, `transaction_history_provider`) pada
  filter Tahunan/Periode. Filter `categories.is_expense` di embed tidak
  menyaring baris induk, jadi pemasukan + pengeluaran sama-sama memakan kuota.
- Export (`loadExportReport`) untuk rentang panjang.
- Anggaran per periode (`pos_budget_provider`): aman untuk pemakaian normal,
  tapi ikut dipaging supaya konsisten.

## Tujuan

- Semua query transaksi di atas mengembalikan semua baris di rentangnya.
- Hasil hitungan identik dengan sekarang untuk data < 1.000 baris; rumus
  (mutasi, `isCountedExpense`, dll.) tidak berubah.
- Beranda hanya mengambil transaksi bulan berjalan.

Bukan tujuan: agregasi di SQL/RPC, Kalender per bulan, mengubah tampilan.

## Pendekatan

Dipilih: ambil per halaman di klien. Ditolak: RPC agregasi SQL (aturan
mutasi harus ditulis ulang di SQL → risiko angka berbeda antar layar);
Kalender per bulan (mengubah perilaku layar, bisa menyusul).

- `lib/services/supabase_paging.dart`: `fetchAllPages(page, {pageSize = 1000,
  int? limit})` memanggil `page(from, to)` sampai halaman pendek atau `limit`.
  Menggantikan `fetchPaged` di `ai_tools.dart`.
- Setiap query yang dipaging WAJIB punya urutan tetap: `date` lalu `id`, agar
  baris tidak terlewat atau dobel antar halaman.
- Query dibangun ulang di dalam closure per halaman.

## Verifikasi

- Unit: `fetchAllPages` (beberapa halaman, berhenti di halaman pendek, di
  `limit`, tepat kelipatan 1000).
- E2E ke Supabase: seed 1.100 pengeluaran 2099 (+ 1 pemasukan), cek total
  Statistik Tahunan, Riwayat Tahunan, Export setahun, dan jumlah hari di
  Kalender; bersihkan di `finally`.
- Suite penuh + analyze.
