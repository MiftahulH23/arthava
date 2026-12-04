# Agent-First v2 — Design Spec

Date: 2026-12-04
Status: Disetujui user (2026-12-04)
Menggantikan bagian subagent/skill di `2026-09-13-agent-first-setup-design.md`.

## Tujuan

Permintaan user: project siap dikerjakan agent first, semua agent bisa
memakainya, hemat token, hasil maksimal, dan kalau bisa selalu memakai
Superpowers.

**Non-goal:** mengubah fitur, UI, skema database, atau dependency aplikasi.

**Gagal kalau:** aturan harus ditulis di lebih dari satu tempat, agent memuat
dokumen besar yang tidak dibutuhkan, atau kualitas turun demi hemat token.

## Pendekatan

- **A (dipilih user):** satu sumber netral + adaptor tipis. Perlu lapisan
  penunjuk, dijaga dengan test.
- **B:** semua aturan di `AGENTS.md`. Sederhana, tapi dibayar tiap sesi.
- **C:** salinan per tool. Fitur tool terpakai penuh, tapi cepat basi.

## Struktur

```
AGENTS.md                  peta + aturan wajib, maks 4.500 byte
CLAUDE.md                  @AGENTS.md (tetap)
docs/agents/               detail per topik, dibaca saat perlu
  workflow.md              ukuran tugas, Superpowers, batas spec/plan
  ui.md                    tema, komponen, modal, aturan state di screen
  data.md                  Supabase, migrasi, RPC uang, RLS
  testing.md               analyze, test, E2E, cek visual
  git.md                   commit, hook, PR
.agents/skills/<nama>/     isi skill (sumber tunggal)
.claude/skills/<nama>/     frontmatter + penunjuk ke .agents/skills
.claude/agents/*.md        peran, tools, dan penunjuk ke docs/agents
docs/superpowers/archive/  plan dan spec yang sudah selesai
```

Penunjuk berupa file biasa, bukan symlink (`core.symlinks=false` di Windows).

## Aturan kerja (`workflow.md`, ringkas di `AGENTS.md`)

Superpowers dipakai kalau tersedia. Instruksi repo lebih tinggi dari skill,
jadi ukuran di bawah ini yang menentukan porsinya. Agent tanpa plugin
mengikuti alur yang sama dari `workflow.md`.

| Ukuran | Contoh | Alur |
|---|---|---|
| Kecil | teks, warna, bug jelas | test → ubah → verifikasi; tanpa spec/plan |
| Sedang | satu screen/provider | desain singkat disetujui, kerjakan di sesi yang sama |
| Besar | skema, uang, banyak screen | spec + plan + review |

Perubahan uang, skema, RLS, dan auth selalu dihitung besar.

- Plan maks 15 KB: keputusan, file, antarmuka, kriteria uji. Tidak memuat
  kode lengkap, kecuali SQL dan potongan yang harus persis.
- Arsip tidak dibaca kecuali diminta atau ditunjuk tugas.
- Cari dengan grep dan baca bagian yang perlu; jangan baca file besar utuh.
- Subagent hanya untuk tugas besar atau review.
- Cek visual untuk perubahan UI; E2E untuk fitur backend yang disentuh.
- Tidak boleh mengklaim selesai tanpa output verifikasi.

## Perbaikan isi basi

- `add-feature`: ikut pola Riverpod dan path `screens/<fitur>/`.
- `supabase-schema-agent` dan skill-nya: key dari `lib/core/env.dart`,
  migrasi sesuai `supabase/migrations/`.
- `git-committer`: tidak mengunci nama model.
- `flutter-ui-builder`, reviewer, QA: aturan umum, tidak terikat Phase B.
- Kontrak komponen: sumbernya kode di `lib/widgets/`; `ui.md` berisi daftar
  satu baris per komponen. Spec Phase B tetap sebagai rujukan sejarah.
- Hook Claude: pesan dikirim dengan cara yang benar-benar sampai ke agent.
- Plan dan spec selesai dipindah ke arsip; semua rujukan ikut diperbarui.

## Penjaga

`test/architecture/agent_docs_test.dart`, ikut jalan di CI:
- `AGENTS.md` maks 4.500 byte; tiap `docs/agents/*.md` maks 8 KB;
- tiap plan di luar arsip maks 15 KB;
- path yang dirujuk dokumen agent ada;
- tiap skill `.agents` punya penunjuk `.claude` dengan nama dan deskripsi sama.

## Setup mesin

- `tool/setup.sh` dan `tool/setup.ps1`: set `core.hooksPath`, cek Flutter dan
  `env.json`, jalankan `flutter pub get`. Tidak membuat atau menulis key.
- Petunjuk memasang Superpowers per tool di `workflow.md`.
- `env.json` dan Flutter di PATH tetap disiapkan user.

## Diserahkan ke pelaksana

Susunan kalimat dokumen. Dukungan `.agents/skills` dan cara pasang Superpowers
di Codex dan Copilot dicek ke dokumentasi resmi saat pelaksanaan.

## Verifikasi

`flutter analyze` dan `flutter test` hijau (perlu Flutter tersedia), hook diuji
langsung, ukuran `AGENTS.md` sebelum/sesudah dilaporkan.
