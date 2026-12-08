# Tanya AI dengan Alat Data — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tanya AI bisa menjawab pertanyaan untuk rentang tanggal bebas dan
per pos, kategori, atau dompet dengan angka yang persis sama dengan aplikasi.
Obrolan juga mengingat pertanyaan sebelumnya.

**Architecture:** Gemini function calling dengan 4 alat baca data. Aplikasi
yang mengambil data lewat Supabase (sesi user) dan menghitung total dengan
fungsi Dart murni. Sesi chat menyimpan riwayat `Content`, dengan loop alat
maksimal 5 putaran.

**Tech Stack:** Flutter, Riverpod 2, supabase_flutter, google_generative_ai 0.4.7 (`gemini-2.5-flash`).

**Spec:** `docs/superpowers/specs/2026-12-08-ai-tanya-data-design.md`

## Global Constraints

- Tidak ada dependency baru dan model tidak diganti: `gemini-2.5-flash`.
- AI hanya membaca. Tidak ada insert, update, delete, atau RPC tulis dari
  jalur AI.
- Query memakai klien Supabase yang sedang login. Jangan pernah
  `service_role`.
- Pengeluaran dihitung bila `isCountedExpense(row)` benar
  (`lib/services/pos_budget.dart`). Pemasukan adalah kategori pemasukan yang
  bukan `isInternalMutation(note, categoryName)`
  (`lib/core/transaction_tags.dart`).
- Tanggal ditulis `YYYY-MM-DD`, dan rentang `dari`/`sampai` inklusif.
- Satu rentang diambil maksimal 5.000 baris. Kalau terpotong, hasil alat
  memuat `"terpotong": true`.
- Daftar `cari_transaksi` default 30 baris, maksimal 100.
- Teks UI dalam Bahasa Indonesia. Cek `mounted` setelah setiap `await`.
  Tidak ada `dart format` satu file penuh.
- Riwayat chat hanya di memori, dengan sesi 10 menit seperti sekarang.

## Review Focus

- **"Belum diberi pos":** transaksi pengeluaran tanpa pos harus muncul
  sebagai kelompok "Belum diberi pos" saat dikelompokkan per pos, dan tidak
  boleh hilang. Diuji di Task 1.
- **Nama tidak dikenal:** filter `pos: "Hiburan"` padahal pos itu tidak ada
  harus menghasilkan error berisi daftar nama yang ada, bukan hasil kosong
  yang terlihat seperti "Rp 0". Diuji di Task 2.
- **Rentang terbalik atau tanggal salah format:** `dari` > `sampai` atau
  `"kemarin"` harus menghasilkan error yang jelas untuk AI. Diuji di Task 2.
- **AI terus memanggil alat:** pada putaran ke-6 loop harus berhenti dan
  memberi jawaban ramah. Diuji di Task 3.
- **Mutasi tabungan atau utang di rentang:** setoran tabungan
  (`[SAVING_ID:`) dan pembayaran utang (`[DEBT_ID:`) tidak masuk total
  pengeluaran maupun pemasukan, tapi tetap muncul di `cari_transaksi` dengan
  `jenis: "mutasi"`. Diuji di Task 1.

---

## File Structure

- Create `lib/services/ai_aggregate.dart`: model `AiTxn` dan fungsi murni
  untuk filter, kelompok, dan daftar.
- Create `lib/services/ai_tools.dart`:
  - deklarasi 4 alat;
  - interface `AiDataSource` dan implementasinya `SupabaseAiDataSource`;
  - `AiToolRunner`.
- Create `lib/services/ai_chat.dart`:
  - `AiChat` (loop function calling di atas port);
  - `AiChatPort` dan implementasinya `GeminiChatPort`;
  - pembuat instruksi sistem.
- Modify `lib/services/gemini_service.dart`: hapus `askFinancialAdvisor`.
  Scan struk tidak diubah.
- Modify `lib/screens/ai_advisor/ai_advisor_screen.dart`: pakai `AiChat`,
  dan simpan `AiChat` di `AiSessionManager`.
- Delete `lib/services/ai_context_service.dart`.
- Modify `test/e2e/tools_assets_e2e_test.dart`: ganti cek A1/A2 dengan cek
  lewat `AiToolRunner`.
- Tests:
  - `test/services/ai_aggregate_test.dart`;
  - `test/services/ai_tools_test.dart`;
  - `test/services/ai_chat_test.dart`;
  - `test/screens/ai_advisor/ai_advisor_screen_test.dart` (buat baru bila
    belum ada).

---

### Task 1: Agregasi murni (`ai_aggregate.dart`)

**Files:**
- Create: `lib/services/ai_aggregate.dart`
- Test: `test/services/ai_aggregate_test.dart`

**Interfaces:**
- Produces:
  - `enum AiKind { pengeluaran, pemasukan, mutasi }`
  - `class AiTxn`, dengan field `{DateTime date; double amount; AiKind kind; String category; String? wallet; String? pos; String note}`:
    - `note` sudah bersih dari tag lewat `stripTransactionTags`;
    - `factory AiTxn.fromRow(Map<String, dynamic> row)` membaca `date`,
      `amount`, `note`, `categories{name,is_expense}`, `wallets{name}`,
      dan `pos{name}`;
    - `kind`:
      - `pengeluaran` bila `isCountedExpense(row)`;
      - `mutasi` bila `isInternalMutation(note, category)`;
      - selain itu `pemasukan` atau `pengeluaran` sesuai `is_expense`.
  - `class AiFilter`, dengan field `{String jenis = 'semua'; String? kategori; String? dompet; String? pos; String? kataKunci}`:
    - `bool matches(AiTxn t)`;
    - `jenis: 'semua'` cocok untuk pengeluaran dan pemasukan, tapi **tidak**
      untuk mutasi;
    - `jenis: 'mutasi'` cocok hanya untuk mutasi;
    - `pos: 'Belum diberi pos'` cocok untuk transaksi tanpa pos;
    - `kataKunci` dicari tanpa membedakan huruf besar-kecil di `note`.
  - `const kUnassignedPos = 'Belum diberi pos'`
  - `class AiGroup {String key; double total; int count; double percent;}`
  - `List<AiGroup> groupTxns(List<AiTxn> txns, String by)`:
    - `by` ∈ `hari|minggu|bulan|kategori|dompet|pos`;
    - kunci hari `YYYY-MM-DD`, kunci minggu `YYYY-MM-DD` (hari Senin awal
      minggu), kunci bulan `YYYY-MM`;
    - urutan: berdasarkan waktu untuk hari, minggu, dan bulan; berdasarkan
      total menurun untuk kelompok lain;
    - `percent` = total kelompok ÷ total semua × 100, dibulatkan 1 desimal.
  - `String? resolveName(String input, List<String> names)`:
    - urutan pencocokan: sama persis tanpa membedakan huruf besar-kecil,
      lalu awalan yang unik;
    - kalau tidak ada yang cocok, atau awalannya ambigu, hasilnya `null`.

- [ ] **Step 1: Write failing tests** in `test/services/ai_aggregate_test.dart`:
  - `fromRow: setoran tabungan dan bayar utang jadi mutasi`: baris dengan
    catatan `'[SAVING_ID:3] setor'` menghasilkan `AiKind.mutasi` dan `note`
    `'setor'`.
  - `filter semua tidak memuat mutasi`: dari [expense 50.000, income
    100.000, mutasi 20.000], `jenis:'semua'` menghasilkan 2 baris.
  - `group pos: tanpa pos jadi Belum diberi pos`: expense dengan pos
    Kebutuhan 30.000 dan tanpa pos 20.000 menghasilkan
    `[('Kebutuhan',30000,1,60.0), ('Belum diberi pos',20000,1,40.0)]`.
  - `group hari urut tanggal`: transaksi tgl 8, 6, 6 menghasilkan kunci
    `['2026-12-06','2026-12-08']`, dengan count `[2,1]`.
  - `group minggu mulai Senin`: tanggal 2026-12-06 (Minggu) mendapat kunci
    `'2026-11-30'`.
  - `resolveName`:
    - `('kebutuhan', ['Kebutuhan','Keinginan'])` → `'Kebutuhan'`;
    - `('Ke', ...)` → `null` (ambigu);
    - `('Hib', ...)` → `null`.

- [ ] **Step 2: Run and confirm they fail.** Jalankan
  `flutter test test/services/ai_aggregate_test.dart`. Hasil yang
  diharapkan: FAIL karena file atau simbolnya belum ada.

- [ ] **Step 3: Implement** `lib/services/ai_aggregate.dart` sesuai
  Interfaces. Pakai ulang `isCountedExpense`, `isInternalMutation`, dan
  `stripTransactionTags`; jangan menyalin logikanya.

- [ ] **Step 4: Run and confirm they pass.** Jalankan perintah yang sama.
  Hasil yang diharapkan: semua PASS.

- [ ] **Step 5: Commit.**
  `git commit -m "feat(ai): add pure aggregation for AI data tools"`

---

### Task 2: Alat dan runner (`ai_tools.dart`)

**Files:**
- Create: `lib/services/ai_tools.dart`
- Test: `test/services/ai_tools_test.dart`

**Interfaces:**
- Consumes: semua yang dihasilkan Task 1.
- Produces:
  - `List<Tool> aiTools()`: satu `Tool` berisi 4 `FunctionDeclaration`,
    yaitu `cari_transaksi`, `ringkas_transaksi`, `status_anggaran`, dan
    `posisi_keuangan`. Argumen sesuai spec; `kelompokkan` dan `jenis`
    memakai `Schema.enumString`.
  - `abstract class AiDataSource`:
    - `Future<List<Map<String, dynamic>>> transactions(DateTime dari, DateTime sampai, {int limit = 5000})`:
      baris dengan join `categories(name,is_expense), wallets(name), pos(name)`,
      urut tanggal menaik;
    - `Future<AiRefs> refs()`: nama dompet, kategori, dan pos milik user;
    - `Future<PeriodData?> period(DateTime date)`: mendelegasikan ke
      `loadPeriodDataFor`;
    - `Future<Map<String, dynamic>> position()`:
      - `wallets[{name,balance,min_balance}]`;
      - `savings[{name,amount}]` (dijumlah per nama);
      - `debts[{name,type,remaining_amount,due_date}]` dengan
        `status = 'active'`;
      - `targets[{name,target_amount,saved_amount,deadline}]`;
      - `recurring[{note,amount,category,next_run_date}]` dengan
        `is_active` dan `next_run_date` ≤ hari ini + 30.
  - `class AiRefs {List<String> wallets, categories, pos;}`
  - `class SupabaseAiDataSource implements AiDataSource`: dibuat dengan
    `SupabaseClient db`. Setiap query memakai
    `.eq('user_id', db.auth.currentUser!.id)`.
  - `class AiToolRunner`:
    - `AiToolRunner(AiDataSource source)`;
    - `Future<Map<String, Object?>> run(String name, Map<String, Object?> args)`;
    - tidak pernah melempar exception; kesalahan dikembalikan sebagai
      `{'error': '<pesan Indonesia>'}`.
  - Isi hasil per alat:
    - `cari_transaksi` → `{dari, sampai, jumlah, total, terpotong, transaksi:[{tanggal, jenis, nominal, kategori, dompet, pos, catatan}]}`.
      `total` adalah jumlah nominal semua baris yang cocok, bukan hanya yang
      dikirim. Tanpa filter `jenis`, total ini = pengeluaran + pemasukan,
      jadi hasilnya juga memuat `total_pengeluaran` dan `total_pemasukan`.
    - `ringkas_transaksi` → `{dari, sampai, kelompokkan, total, jumlah, terpotong, kelompok:[{nama,total,jumlah,persen}]}`.
    - `status_anggaran` → `{periode:{label,mulai,selesai}, sisa_belanja, terpakai, anggaran_belanja, belum_diberi_pos, pos:[{nama,jenis,anggaran,terpakai,sisa}]}`,
      atau `{info:'tidak ada periode untuk <tanggal>'}`.
    - `posisi_keuangan` → isi `position()` apa adanya.

- [ ] **Step 1: Write failing tests** di
  `test/services/ai_tools_test.dart`, memakai `_FakeSource implements AiDataSource`
  dengan baris yang memakai bentuk join yang sama:
  - `ringkas per pos sama dengan summarizePeriod`: hitung `summarizePeriod`
    dari pos dan transaksi palsu yang sama, lalu pastikan
    `kelompok['Kebutuhan'].total == summary.items[Kebutuhan].used` dan
    `kelompok['Belum diberi pos'].total == summary.unassigned`.
  - `cari: batas 2 dari 3 baris, total tetap 3 baris`: menghasilkan
    `jumlah == 3`, `transaksi.length == 2`, dan `total` = jumlah ketiga baris.
  - `batas di atas 100 dipotong ke 100`.
  - `pos tidak dikenal → error berisi daftar nama`: `run('ringkas_transaksi', {..., 'pos':'Hiburan'})`
    menghasilkan `error` yang mengandung `'Kebutuhan'` dan `'Keinginan'`.
  - `tanggal salah format → error`: `dari: 'kemarin'`.
  - `dari > sampai → error`.
  - `alat tak dikenal → error`.
  - `status_anggaran tanpa periode → info`.
  - `filter kategori dan pos digabung`: `pos:'Kebutuhan', kelompokkan:'kategori'`
    hanya berisi kategori dari transaksi pos Kebutuhan.

- [ ] **Step 2: Run and confirm they fail.** Jalankan
  `flutter test test/services/ai_tools_test.dart`. Hasil yang diharapkan:
  FAIL.

- [ ] **Step 3: Implement** `lib/services/ai_tools.dart`.
  - Nama dari AI dicocokkan dengan `resolveName` terhadap `refs()`, kecuali
    `kUnassignedPos`.
  - Untuk `status_anggaran`, angka diambil dari `PeriodData.summary`, bukan
    dihitung ulang.
  - Nominal dikirim sebagai angka bulat (`round()`), bukan string Rupiah.

- [ ] **Step 4: Run and confirm they pass.** Jalankan perintah yang sama.
  Hasil yang diharapkan: semua PASS.

- [ ] **Step 5: Commit.**
  `git commit -m "feat(ai): add read-only data tools for the advisor"`

---

### Task 3: Sesi chat dengan loop alat (`ai_chat.dart`)

**Files:**
- Create: `lib/services/ai_chat.dart`
- Modify: `lib/services/gemini_service.dart` (hapus `askFinancialAdvisor`)
- Test: `test/services/ai_chat_test.dart`

**Interfaces:**
- Consumes: `AiToolRunner`, `aiTools()`, dan `AiRefs` dari Task 2.
- Produces:
  - `abstract class AiChatPort { Future<GenerateContentResponse> send(Content content); }`
  - `class GeminiChatPort implements AiChatPort`: membungkus `ChatSession`
    dari
    `GenerativeModel(model: 'gemini-2.5-flash', apiKey: GeminiService.apiKey, tools: aiTools(), systemInstruction: Content.system(...)).startChat()`.
    Supaya ini bisa, getter privat `_apiKey` di `GeminiService` dijadikan
    publik.
  - `String buildAiSystemInstruction({required DateTime today, required AiRefs refs})`:
    - memuat tanggal `YYYY-MM-DD` dan nama hari Indonesia
      (`DateFormat('EEEE','id_ID')`);
    - memuat daftar nama dompet, kategori, dan pos;
    - memuat aturan:
      1. selalu pakai alat untuk angka;
      2. jangan menghitung sendiri;
      3. sebutkan rentang tanggal;
      4. bila data kosong atau ada error, katakan apa adanya;
      5. tolak topik di luar keuangan;
    - gaya bahasa santai seperti prompt lama.
  - `class AiChat`:
    - `AiChat({required AiChatPort port, required AiToolRunner runner, int maxRounds = 5})`;
    - `Future<String> ask(String question)`:
      - kirim `Content.text`;
      - selama respons berisi `functionCalls`, jalankan semuanya dengan
        `runner.run`, lalu kirim `Content.functionResponses(...)`;
      - kembalikan `response.text`;
      - bila putaran ke-`maxRounds` masih meminta alat, kembalikan
        `kAiTooManySteps`;
      - exception apa pun menghasilkan `kAiErrorMessage`, dicatat dengan
        `debugPrint`, dan tidak pernah memuat teks exception.
  - `const kAiErrorMessage = 'Maaf, aku lagi nggak bisa jawab sekarang. Coba lagi sebentar lagi ya.'`
  - `const kAiTooManySteps = 'Pertanyaannya terlalu rumit buatku sekaligus. Coba dipecah jadi pertanyaan yang lebih kecil ya.'`

- [ ] **Step 1: Write failing tests** di `test/services/ai_chat_test.dart`.
  Pakai `_ScriptedPort` yang mengembalikan respons berurutan, dibuat dengan
  `GenerateContentResponse([Candidate(Content.model([...]), null, null, null, null)], null)`,
  dan `_RecordingRunner`.
  - `menjalankan alat lalu mengembalikan teks`: port mengembalikan
    functionCall `ringkas_transaksi` lalu teks `'Total Rp 50.000'`. Runner
    harus dipanggil sekali dengan argumen yang sama, dan `ask` menghasilkan
    `'Total Rp 50.000'`.
  - `beberapa functionCall dalam satu respons dijalankan semua`.
  - `berhenti setelah 5 putaran` dan menghasilkan `kAiTooManySteps`.
  - `exception port → pesan ramah tanpa isi error`: hasilnya sama dengan
    `kAiErrorMessage` dan tidak mengandung `'Exception'`.
  - `instruksi sistem memuat tanggal, hari, dan nama pos`:
    `buildAiSystemInstruction(today: DateTime(2026,12,8), refs: ...)`
    mengandung `'2026-12-08'`, `'Selasa'`, dan `'Kebutuhan'`.

- [ ] **Step 2: Run and confirm they fail.** Jalankan
  `flutter test test/services/ai_chat_test.dart`. Hasil yang diharapkan:
  FAIL.

- [ ] **Step 3: Implement** `lib/services/ai_chat.dart`, lalu hapus
  `askFinancialAdvisor` dari `gemini_service.dart`.

- [ ] **Step 4: Run and confirm they pass.** Jalankan perintah yang sama.
  Hasil yang diharapkan: semua PASS.

- [ ] **Step 5: Commit.**
  `git commit -m "feat(ai): add chat session with tool-calling loop"`

---

### Task 4: Hubungkan ke layar dan bersihkan konteks lama

**Files:**
- Modify: `lib/screens/ai_advisor/ai_advisor_screen.dart`
- Delete: `lib/services/ai_context_service.dart`
- Modify: `test/e2e/tools_assets_e2e_test.dart` (cek A1/A2)
- Test: `test/screens/ai_advisor/ai_advisor_screen_test.dart`

**Interfaces:**
- Consumes: `AiChat`, `GeminiChatPort`, `buildAiSystemInstruction`,
  `SupabaseAiDataSource`, `AiToolRunner`.
- Produces:
  - `AiSessionManager` mendapat field `AiChat? chat`. Field ini direset oleh
    `clearSession()`, yang sudah dipanggil ketika sesi lebih dari 10 menit.
  - `AiAdvisorScreen({AiChat Function()? chatFactory})`:
    - parameter opsional untuk test;
    - default-nya membuat `SupabaseAiDataSource(Supabase.instance.client)`;
    - `refs()` dibaca satu kali saat chat dibuat, lalu dipakai oleh
      `buildAiSystemInstruction(today: DateTime.now(), refs: ...)` dan
      `GeminiChatPort`.

- [ ] **Step 1: Write failing widget tests** dengan `chatFactory` yang
  mengembalikan `AiChat` berisi port dan runner palsu:
  - `kirim pertanyaan → jawaban AI tampil`;
  - `saat menunggu, indikator loading tampil dan tombol kirim nonaktif`;
  - `sesi < 10 menit memakai AiChat yang sama`: buka layar dua kali, dan
    factory hanya dipanggil sekali.

- [ ] **Step 2: Run and confirm they fail.** Jalankan
  `flutter test test/screens/ai_advisor/`. Hasil yang diharapkan: FAIL.

- [ ] **Step 3: Implement.**
  - Ganti `_fetchFinancialContext` dan `GeminiService.askFinancialAdvisor`
    dengan `session.chat ??= await factory()` lalu `chat.ask(text)`.
  - Cek `mounted` setelah setiap `await`.
  - Teks sapaan diganti jadi:
    `'Halo! 👋 Aku bisa cek transaksimu untuk tanggal berapa pun, per pos, kategori, atau dompet. Mau tanya apa?'`
  - Hapus `ai_context_service.dart`.

- [ ] **Step 4: Update E2E.** Di `test/e2e/tools_assets_e2e_test.dart`,
  ganti A1/A2:
  - **A1:** `runner.run('posisi_keuangan', {})` memuat dompet
    `E2E Export W` dengan saldo `750000`.
  - **A2:** `runner.run('ringkas_transaksi', {'dari':'2099-04-01','sampai':'2099-04-30','kelompokkan':'kategori'})`
    menghasilkan:
    - dengan `jenis:'pengeluaran'`: total `250000` dan kategori
      `E2E Makan` = `250000`;
    - dengan `jenis:'pemasukan'`: total `1000000`;
    - mutasi tidak ikut terhitung.
  - Tambahkan **A3:** rentang 3 hari (`2099-04-10`..`2099-04-12`) hanya
    berisi transaksi bertanggal di rentang itu. Sisipkan satu transaksi di
    `2099-04-09` dan satu di `2099-04-13` sebagai penjaga.

- [ ] **Step 5: Verify.** Jalankan:
  - `flutter analyze --no-fatal-infos`: tidak ada issue baru di atas 20
    info lama;
  - `flutter test`: semua lulus;
  - `set -a && . <e2e.env> && set +a; flutter test test/e2e/tools_assets_e2e_test.dart --concurrency=1`:
    harus `SEMUA LULUS`.

- [ ] **Step 6: Commit.**
  `git commit -m "feat(ai): let the advisor query data by date range and pos"`

---

### Task 5: Uji langsung dengan Gemini

**Files:**
- Create: `test/e2e/ai_live_e2e_test.dart`
  - di-skip tanpa `E2E_EMAIL`, `E2E_PASSWORD`, dan kunci Gemini;
  - kunci Gemini dibaca dari `--dart-define-from-file=env.json`.

- [ ] **Step 1:** Tulis test dengan akun tes yang berisi data seed 2099 (pola
  sama dengan E2E lain; `today` disetel ke `2099-04-12` lewat
  `buildAiSystemInstruction`). Pertanyaan dan hasil yang diharapkan:
  - `'Pengeluaranku 3 hari kebelakang berapa?'`: jawaban memuat total yang
    sama dengan `ringkas_transaksi` untuk `2099-04-10`..`2099-04-12`;
  - `'Pos Kebutuhan habis berapa dan kategori apa paling banyak?'`: memuat
    nama kategori terbesar;
  - lanjutan `'kalau yang Keinginan?'`: memuat total pos Keinginan.

  Yang dicek hanya angka dan nama di teks jawaban, bukan kalimatnya.
- [ ] **Step 2:** Jalankan
  `flutter test test/e2e/ai_live_e2e_test.dart --dart-define-from-file=env.json`
  dengan env E2E. Hasil yang diharapkan: 3 cek lulus. Bersihkan data seed di
  `finally`.
- [ ] **Step 3: Commit.**
  `git commit -m "test(ai): live check of tool answers against Gemini"`
