# Pos & Anggaran per Periode — Design Spec

Date: 2026-12-04
Status: Disetujui user (2026-12-04)
Mockup: `docs/design/pos-anggaran-mockup.html` (susunan; token dari `docs/agents/ui.md`)

## Tujuan

User membagi gaji ke pos (Kebutuhan 2 jt, Keinginan 1 jt, Tabungan 1 jt), tapi
app hanya tahu kategori. Makan bisa kebutuhan, bisa keinginan, jadi user tidak
tahu sisa tiap pos. Berhasil kalau user bisa melihat sisa atau lewatnya tiap
pos dalam periode yang ia tentukan sendiri.

**Non-goal:** memblokir transaksi karena pos, membawa sisa ke periode
berikutnya, pos pada pemasukan, pos pada setoran Target, batas kategori
lintas pos, perubahan Statistik dan Export.

**Gagal kalau:** uang terhitung dua kali, atau input transaksi jadi terasa
berat (pos tidak boleh wajib).

## Pendekatan

- **1 (dipilih user):** pos dan periode jadi tabel; anggaran bulanan lama
  dikonversi. Satu sistem, tapi perlu migrasi.
- **2:** sistem baru berdampingan dengan anggaran bulanan. Membingungkan.
- **3:** pos sebagai tag di catatan. Tanpa ubah skema, tapi rapuh.

Keputusan user lain: satu periode berisi semua anggaran, tidak tumpang
tindih; layar Anggaran berupa daftar pos tanpa tab; detail pos tanpa daftar
transaksi; ambil tabungan mengurangi "terkumpul" selama saldo cukup.

## Aturan

**Pos.** Nama dan sifat: **Belanja** (batas) atau **Menabung** (target). Awal:
Kebutuhan, Keinginan (Belanja), Tabungan (Menabung). Bisa ditambah, diganti
nama, dihapus; nama unik per user tanpa beda huruf besar. Sifat tidak bisa
diubah setelah dipakai. Hapus pos: transaksi dan tabungannya jadi tanpa pos,
anggarannya ikut terhapus, dengan konfirmasi.

**Periode.** Tanggal mulai dan selesai (keduanya termasuk), ditentukan user.
Form mengisi mulai = sehari setelah periode terakhir, selesai = mulai + 1
bulan − 1 hari. Bisa disunting dan dihapus. "Salin periode lalu" menyalin
anggaran dan batas kategori. Periode lama bisa dibuka dengan panah atau
daftar; periode yang berisi hari ini terbuka pertama. Tanpa periode: empty
state dengan tombol "Buat Periode".

**Anggaran.** Pos boleh tanpa anggaran di suatu periode: pengeluarannya tetap
tampil dan dihitung, tanpa sisa/lewat.

- *Anggaran pos*: pembagian utama, dasar total.
- *Batas kategori*: kategori di dalam satu pos Belanja, opsional, tidak
  menambah total. Kalau pos-nya tidak punya anggaran, batas itu dihitung ke
  total. Boleh melebihi anggaran pos, dengan peringatan.
- Batas kategori memakai pengeluaran kategori itu di pos itu saja.

**Yang dihitung, pos Belanja:** transaksi kategori pengeluaran dengan tanggal
dalam periode, kecuali `[SAVING_ID:` dan `[DEBT_ID:`. Yang tanpa pos masuk
"Belum diberi pos" dan mengurangi "Sisa untuk belanja".
`Sisa untuk belanja = total anggaran Belanja − semua pengeluaran terhitung.`
Kalau minus, tampil "Lewat Rp …".

**Yang dihitung, pos Menabung:** jumlah baris `savings` berpos itu dalam
periode, setor positif dan ambil negatif. Boleh minus dan ditampilkan apa
adanya. Tanpa pos: tidak dihitung dan tidak muncul di "Belum diberi pos".
Belanja dari tabungan mengurangi terkumpul, tidak memotong pos Belanja.

**Input.** Pos opsional di transaksi pengeluaran dan transaksi rutin; hasil
scan struk bisa diberi pos sebelum disimpan. Nilai awal = pos terakhir untuk
kategori itu; ganti kategori mengubahnya selama user belum memilih sendiri.
Ketuk lagi untuk mengosongkan. Di bawahnya tampil sisa pos setelah transaksi,
atau "akan lewat Rp …"; tombol simpan tetap aktif. Saat menyunting, nilai lama
tidak dihitung dua kali. Info ini memakai periode yang memuat tanggal
transaksi, dan disembunyikan bila tidak ada periode atau anggaran.
Saldo dompet tetap dijaga seperti sekarang.

Setor, ambil, dan belanja dari tabungan memakai pos Menabung, opsional, awal =
pos terakhir untuk nama tabungan itu. Ambil ditolak bila saldo tabungan kurang
(sudah ada).

## Data

- `pos`: `user_id, name, kind ('spend'|'save'), sort_order`. Pos awal dibuat
  untuk user lama lewat migrasi dan user baru lewat `handle_new_user`.
- `budget_periods`: `user_id, start_date, end_date, is_migrated`; constraint
  database menolak tumpang tindih per user, juga pada input bersamaan.
- `budgets`: tambah `period_id` dan `pos_id`; `category_id` boleh null.
  Unik per (periode, pos, kategori) termasuk saat salah satunya null.
  `month`/`year` jadi nullable dan dibuang di migrasi terpisah nanti.
- `transactions.pos_id`, `recurring_transactions.pos_id`, `savings.pos_id`.
- `savings.entry_date`: tanggal setor/ambil, karena sekarang hanya ada
  `created_at`. Diisi dari transaksi terkait, atau `created_at` (WIB).
- Pos, periode, dan kategori yang dirujuk harus milik user sendiri (kategori
  global boleh), ditegakkan database. Pos Belanja hanya untuk transaksi, pos
  Menabung hanya untuk tabungan. RLS ke `auth.uid()` untuk kedua tabel baru.
- RPC yang menerima `p_pos_id` (default null): `save_transaction`,
  `saving_transaction`, `spend_from_saving`, `edit_saving_item`.
  `run_due_recurring` meneruskan pos. Versi lama di-drop agar tidak ada
  overload ganda. Aturan saldo tidak berubah.
- Membuat, menyunting, dan menyalin periode beserta anggarannya lewat satu RPC
  transaksional.
- **Konversi:** tiap (user, bulan, tahun) jadi periode tanggal 1 sampai akhir
  bulan dengan `is_migrated`, anggarannya tetap tanpa pos dan tampil di bagian
  "Tanpa pos" memakai pengeluaran kategori lintas pos. Jumlah dan nilai
  sebelum/sesudah harus sama. Transaksi lama tetap tanpa pos.
- Periode baru yang menabrak periode `is_migrated` (mis. 25 Nov – 24 Des
  melawan 1–30 Nov): tampilkan daftar yang terdampak; setelah konfirmasi,
  periode lama dipotong, dan yang tertutup seluruhnya dihapus. Tabrakan dengan
  periode biasa ditolak.

## UI

- **Anggaran:** periode, hero "Sisa untuk belanja", daftar pos (urut
  `sort_order`), "Belum diberi pos" bila ada, "Tanpa pos" bila
  ada. "+" membuka pilihan: periode baru atau pos baru.
- **Detail pos Belanja:** hero, kategori dari pengeluaran terbesar, dengan
  persentase dan batas bila ada, "+ Beri batas kategori". Tanpa transaksi
  terakhir. Ketuk kategori: daftar transaksinya pada pos dan periode itu.
- **Detail pos Menabung:** hero, terkumpul per tabungan, riwayat setor/ambil.
- **"Ubah"** di detail: nama, anggaran periode ini, hapus pos.
- **Belum diberi pos:** daftar transaksi; ketuk untuk memilih pos tanpa
  mengubah isi lain, termasuk Zakat dan Sedekah.
- **Beranda:** kartu anggaran menampilkan sisa belanja periode berjalan dan
  jumlah pos yang lewat; tanpa periode, ajakan membuat periode.
- Riwayat dan detail transaksi menampilkan nama pos. Lewat selalu memakai kata,
  tidak hanya warna merah.

## Testing

- Unit: aturan hitung di atas (batas tanggal, minus, tanpa pos, batas kategori
  tanpa anggaran pos, sunting transaksi).
- Widget: empat layar, empty state, chip pos, peringatan tanpa memblokir.
- E2E: tiap RPC dengan dan tanpa pos, saldo dompet dan tabungan tidak berubah
  dari aturan lama, tumpang tindih, konversi, transaksi rutin, dan user lain
  tidak bisa membaca/memakai pos.

## Tahap

1. **Data dan input:** migrasi tambahan (belum mengonversi anggaran), pos di
   form transaksi, rutin, dan tabungan. Info sisa pos menyusul di tahap 2.
2. **Anggaran per periode:** konversi, layar Anggaran, detail, kelola pos.
   Kartu Beranda ikut disesuaikan agar tidak rusak.
3. **Rekap:** Beranda lengkap, riwayat, penugasan "Belum diberi pos".

Tiap tahap punya plan sendiri. SQL dijalankan hanya setelah user setuju dan
database dicadangkan; aplikasi versi lama tidak dipakai setelah tahap 2.

## Diserahkan ke pelaksana

Nama RPC dan provider, indeks, bentuk constraint, teks kecil dan animasi.
