# Tanya AI yang bisa membaca data rinci

Tanggal: 2026-12-08 · Status: menunggu persetujuan

## Kenapa

Arthava dipakai sendiri oleh pemiliknya. Saat ini Tanya AI hanya memberi
rekap per bulan. Pemilik sering butuh detail, misalnya "2 hari kebelakang",
"3 hari kebelakang", atau rentang tanggal yang dia tentukan sendiri, dan juga
pertanyaan per pos, seperti "pengeluaran pos Kebutuhan berapa?" dan "kategori
apa yang paling banyak di pos ini?". AI-nya harus jauh lebih pintar untuk
pertanyaan seperti itu.

Ada tiga penyebab AI sekarang tidak bisa menjawabnya
(`lib/services/ai_context_service.dart`, `GeminiService.askFinancialAdvisor`):

- Yang dikirim ke AI hanya total kategori per bulan untuk 6 bulan, tanpa
  transaksi satuan dan tanpa pos, anggaran, utang, target, atau tagihan.
- AI tidak diberi tahu tanggal hari ini.
- Setiap pertanyaan dikirim tanpa riwayat obrolan.

## Tujuan

- Menjawab pertanyaan untuk rentang tanggal apa pun: hari ini, kemarin,
  N hari terakhir, minggu ini, rentang bebas, atau bulan tertentu.
- Memfilter dan mengelompokkan per pos, kategori, dompet, jenis
  (pengeluaran atau pemasukan), dan kata kunci catatan.
- Angka harus **persis sama** dengan yang tampil di aplikasi. Penjumlahan
  dihitung di Dart, bukan oleh AI.
- Memahami pertanyaan lanjutan dalam satu obrolan, misalnya "kalau yang
  makanan aja?".
- Tahu status anggaran, posisi dompet dan tabungan, utang dan piutang,
  target, dan tagihan rutin.

## Bukan tujuan

- AI tidak mencatat, mengubah, atau menghapus data. Untuk saat ini AI hanya
  membaca.
- Tidak mengganti model atau paket. Tetap `google_generative_ai` dengan
  `gemini-2.5-flash`. (Diperbarui 2026-12-09: model 2.5 ditutup untuk kunci
  baru; chat memakai `gemini-3.5-flash-lite` lewat REST + `http`, lihat
  `GeminiRestChatPort`.)
- Tidak menyimpan riwayat chat ke database. Riwayat tetap di memori seperti
  sekarang, dengan sesi 10 menit.
- Tidak mendesain ulang tampilan layar chat.

## Anti-tujuan

Fitur ini dianggap gagal walaupun berjalan, kalau:

- AI menyebut angka yang berbeda dengan layar Anggaran atau Riwayat untuk
  rentang dan filter yang sama;
- AI mengarang angka ketika data kosong atau alatnya gagal;
- data akun lain bisa terbaca. Semua query memakai sesi user, jadi RLS tetap
  berlaku; `service_role` tidak pernah dipakai.

## Pendekatan

- **A. Kirim semua transaksi mentah.** Cepat dibuat, tapi makin lama makin
  berat, rentang di luar jendela tidak bisa dijawab, dan totalnya dihitung
  oleh AI sehingga bisa meleset.
- **B. Alat (function calling), dipilih.** Aplikasi menyediakan alat baca
  data. AI memutuskan rentang tanggal dan filter dari pertanyaan, lalu
  aplikasi yang mengambil data dan menghitung. Rentang apa pun bisa dijawab
  dan angkanya pasti. Paket yang ada sudah mendukung `Tool` dan
  `FunctionDeclaration`.
- **C. Gabungan A dan B.** Lebih rumit, dan manfaatnya kecil untuk satu
  pengguna.

Pemilik memilih **B**.

## Desain

### Alur satu pertanyaan

1. Layar mengirim pertanyaan ke sesi chat Gemini (`startChat`) yang
   menyimpan riwayat.
2. Instruksi sistem berisi:
   - tanggal hari ini dan nama harinya (zona waktu perangkat);
   - daftar nama dompet, kategori, dan pos milik user, supaya AI memakai
     nama yang tepat;
   - aturan menjawab: selalu pakai alat untuk angka, jangan menghitung
     sendiri, sebutkan rentang tanggal yang dipakai, dan bilang terus
     terang kalau datanya kosong;
   - gaya bahasa dan aturan topik yang sudah ada sekarang.
3. Jika AI meminta alat, aplikasi menjalankannya dan mengirim hasilnya
   kembali. Ini diulang paling banyak 5 putaran per pertanyaan.
4. Jawaban akhir tampil seperti sekarang, dalam markdown.

### Alat

Nama dan argumen alat ditulis dalam bahasa Indonesia. Tanggal memakai format
`YYYY-MM-DD`, dan `dari`/`sampai` inklusif.

1. **`cari_transaksi`**
   - Argumen:
     - `dari`, `sampai`;
     - `jenis` (`pengeluaran` | `pemasukan` | `semua`, default `semua`);
     - opsional `kategori`, `dompet`, `pos`, `kata_kunci` (dicari di
       catatan);
     - `batas` (default 30, maksimal 100).
   - Hasil:
     - daftar transaksi: tanggal, jenis, nominal, kategori, dompet, pos, dan
       catatan tanpa tag internal;
     - jumlah dan total untuk semua yang cocok, walaupun daftarnya dipotong
       sesuai batas.
2. **`ringkas_transaksi`**
   - Argumen: filter yang sama dengan `cari_transaksi`, ditambah
     `kelompokkan` (`hari` | `minggu` | `bulan` | `kategori` | `dompet` |
     `pos`).
   - Hasil:
     - per kelompok: nama, total, jumlah transaksi, dan persen dari total;
     - total keseluruhan.
   - Transaksi pengeluaran tanpa pos dikelompokkan sebagai
     "Belum diberi pos".
3. **`status_anggaran`**
   - Argumen: `tanggal` (default hari ini).
   - Hasil: periode yang mencakup tanggal itu, dengan anggaran, terpakai,
     dan sisa per pos, ditambah "belum diberi pos" dan sisa untuk belanja.
     Dihitung ulang dari `loadPeriodDataFor` dan `summarizePeriod`, jadi
     sama dengan layar Anggaran.
   - Kalau tidak ada periode, alat menjawab "tidak ada periode".
4. **`posisi_keuangan`**
   - Argumen: tidak ada.
   - Hasil:
     - saldo per dompet dan saldo minimalnya;
     - tabungan per nama;
     - utang dan piutang yang belum lunas;
     - progres target;
     - tagihan dan pemasukan rutin yang jatuh tempo 30 hari ke depan.

### Aturan hitung (wajib sama dengan aplikasi)

- **Pengeluaran:** dihitung bila `isCountedExpense` (`lib/services/pos_budget.dart`)
  bernilai benar. Setoran tabungan dan mutasi utang tidak ikut dihitung.
- **Pemasukan:** kategori pemasukan yang **bukan** `isInternalMutation`.
- Mutasi internal tidak pernah masuk total pengeluaran atau pemasukan.
- **Nama filter:** dicocokkan tanpa membedakan huruf besar-kecil, dengan
  urutan sama persis, lalu awalan.
- **Nama tidak cocok:** alat mengembalikan pesan "tidak ditemukan" berisi
  daftar nama yang ada, supaya AI bisa bertanya balik dan tidak menebak.

### Pembagian kode

- `lib/services/ai_tools.dart`
  - Deklarasi alat untuk Gemini, dan `AiToolRunner` yang menjalankan alat
    berdasarkan nama dan argumen.
  - Query ke Supabase memakai klien yang sedang login.
- `lib/services/ai_aggregate.dart`
  - Fungsi murni tanpa I/O: filter, pengelompokan, dan total dari daftar
    transaksi.
  - Diuji dengan unit test.
- `GeminiService`
  - `askFinancialAdvisor` diganti sesi chat dengan riwayat dan loop
    function calling.
  - Bila gagal, pesan errornya ramah, tanpa menampilkan isi exception ke
    user.
- `ai_advisor_screen.dart`
  - Tidak lagi membangun "kertas contekan".
  - Riwayat `Content` disimpan di `AiSessionManager` bersama pesan yang
    tampil.
  - Selama AI bekerja, indikator loading tetap tampil.
- `ai_context_service.dart`
  - Dihapus bila sudah tidak dipakai, beserta test-nya, termasuk E2E yang
    memanggil `buildFinancialContext`.

## Batasan

- Hard rules di AGENTS.md: tanpa dependency baru, tanpa `service_role`,
  cek `mounted` setelah `await`, dan teks UI dalam Bahasa Indonesia.
- Query satu rentang diambil maksimal 5.000 baris. Kalau lebih, alat
  memberi tahu bahwa datanya terpotong.

## Pengujian

- **Unit:** `ai_aggregate`
  - setiap pengelompokan;
  - pengecualian mutasi;
  - "Belum diberi pos";
  - kecocokan nama;
  - batas daftar.
- **Unit:** `AiToolRunner` dengan data palsu, termasuk argumen salah dan
  nama yang tidak ditemukan.
- **E2E** ke Supabase dengan akun tes:
  - `ringkas_transaksi` per pos sama dengan `summarizePeriod` untuk periode
    yang sama;
  - rentang 3 hari hanya berisi transaksi di rentang itu.
- **Uji manual** dengan Gemini sungguhan (butuh kunci di `env.json`):
  - "pengeluaran 3 hari kebelakang";
  - "pos Kebutuhan berapa, kategori apa paling banyak";
  - pertanyaan lanjutan;
  - rentang tanpa data.

## Diserahkan ke pembangun

Hal berikut boleh diputuskan pembangun, selama tujuan dan aturan hitung di
atas tetap terpenuhi:

- teks persis instruksi sistem;
- format JSON hasil alat;
- cara potong daftar transaksi.
