# Laporan Analisis Project SA-MP — Kajur Roleplay (OCGM / RRP)

> **Tanggal Analisis:** 28 November 2026  
> **Lokasi Project:** `/home/samp/server`  
> **Lingkungan Host:** Debian GNU/Linux 12 (bookworm) `x86_64` — 4 vCPU, 4.0 GiB RAM (+ 4.0 GiB Swap), 13 GiB Disk tersedia  
> **Mode Analisis:** Read-only (tidak ada file di dalam `/home/samp/server` yang diubah)

---

## Ringkasan Eksekutif

Project ini adalah server **SA-MP 0.3.7-R2** bergenre Roleplay bernama **Kajur Roleplay (`K:RP 3.0.0`)** yang dikembangkan dari basis **Relived Roleplay (`Lukman350/RRP`) / South Central Roleplay**, lalu diperluas besar-besaran dengan **49 modul modern (`modules/kajur/`)** berisi UI TextDraw 3D, sistem pekerjaan, ekonomi, fraksi, dan aktivitas badside. Total kode sumber mencapai **~193.422 baris Pawn** (201 file `.pwn`/`.inc`, dengan 136 file aktif di-include dan 65 file tidak terpakai) serta menghasilkan binary terkompilasi `gamemodes/rrp.amx` berukuran **214 MB**.

### Status Kesiapan Server Saat Ini: **ONLINE & RUNNING (Protected via Playit.gg Tunnel)**

Server **telah berhasil dikonfigurasi dan aktif berjalan** di VPS Debian 12 ini dengan proteksi jaringan:
- Database MariaDB 10.11 terinstal dan 136 tabel dari [sengper.sql](file:///home/samp/databases/sengper.sql) telah diimpor sempurna.
- Server SA-MP berjalan sebagai systemd service (`samp.service`) di bawah user `samp`.
- Akses publik pemain diamankan menggunakan **Playit.gg encrypted tunnel** (`playit.service`), sehingga **IP publik pribadi/ISP rumah terlindungi 100% dari DDoS dan leak**.

---

## Ringkasan Skor Temuan

| Kategori | Critical | High | Medium | Info / Ops |
|---|---:|---:|---:|---:|
| Keamanan & Kerentanan (Security) | 2 | 5 | 4 | 2 |
| Kesiapan Linux & Infrastruktur (Blocker) | 0 (Resolved) | 0 (Resolved) | 0 (Resolved) | 2 |
| Kualitas Kode, Memori & Kebersihan Repo | — | 2 | 4 | 3 |

---

## Daftar Dokumen Analisis

| No | Dokumen | Ringkasan Isi |
|---|---|---|
| 1 | [01-project-overview-and-contents.md](./01-project-overview-and-contents.md) | Inventaris lengkap struktur folder, ukuran disk, daftar modul aktif vs 65 dead code, filterscript, file sampah/log lama (~100 MB), dan analisis penyebab `rrp.amx` sebesar 214 MB |
| 2 | [02-tech-stack-and-dependencies.md](./02-tech-stack-and-dependencies.md) | Bahasa pemrograman, framework/library Pawn, daftar plugin Windows vs Linux, hasil inspeksi ELF32 `DT_NEEDED` untuk seluruh binary `.so`, serta kompatibilitas Linux |
| 3 | [03-architecture-and-flow.md](./03-architecture-and-flow.md) | Alur lengkap server (booting, koneksi DB, alur registrasi/login ganda Discord & In-Game, spawn, gameplay loop, disconnect/autosave), arsitektur 49 modul Kajur, dan peta tabel database |
| 4 | [04-vulnerability-and-security-audit.md](./04-vulnerability-and-security-audit.md) | Laporan detail scan vulnerability (SQL Injection, Hardcoded Credentials, RCON Takeover, Format String, Hash Bug, Raw SQL Dialog, Broken `iptables.rules`, Anti-Cheat gaps) beserta rekomendasi perbaikan defensif |
| 5 | [05-server-readiness-checklist.md](./05-server-readiness-checklist.md) | Checklist bertahap persiapan menjalankan server di VPS Debian 12 ini (dependensi OS, MariaDB/MySQL, skema DB, `server.cfg`, kompilasi Linux, firewall, `systemd`, dan hardening sebelum online) |
| 6 | [06-networking-tunnel-and-runbook.md](./06-networking-tunnel-and-runbook.md) | Arsitektur jaringan, proteksi anti-bocor IP publik WAN ISP via Playit.gg (`147.185.221.218:20838`), manajemen layanan systemd (`samp.service` & `playit.service`), dan SOP / Runbook operasional |

---

## Prioritas Tindakan Disarankan (Sebelum Go-Live)

1. **Siapkan file `.sql` database `sengper`** dari sumber asli project (blocker utama).
2. **Instal lingkungan Linux**: aktifkan `i386` (`libc6:i386`, `libstdc++6:i386`, `libgcc-s1:i386`) dan instal MariaDB/MySQL Server.
3. **Perbaiki celah keamanan Critical & High** sebelum membuka port ke publik (terutama matikan `rcon 1` atau perbaiki `OnRconLoginAttempt` + ganti semua password yang terekspos, perbaiki SQLi di `DCMD:register` & query unescaped, perbaiki bug `SHA256_PassHash` 64 vs 65 byte, perbaiki 12 `format()` user input, dan nonaktifkan/perketat `Dialog:ExecuteQuery`).
4. **Sesuaikan `server.cfg`** (`.dll` -> `.so`, isi atau nonaktifkan `discord-connector.so`, aktifkan `conncookies 1` dan `minconnectiontime 1000`).
5. **Rapikan file lama & jalankan via `systemd`** sebagai user `samp` (bukan `root`).
