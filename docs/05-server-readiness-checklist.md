# 05 — Persiapan & Checklist Menjalankan Server di VPS Linux

Dokumen ini merangkum kondisi host VPS saat ini serta langkah-langkah persiapan yang wajib dilakukan agar server SA-MP **Kajur Roleplay** dapat berjalan stabil dan aman di Linux.

---

## 1. Kondisi VPS Saat Ini (Baseline)

| Komponen | Status Saat Ini | Kebutuhan Server SA-MP |
|---|---|---|
| **OS & Arsitektur** | Debian GNU/Linux 12 (bookworm) `x86_64` | Wajib aktifkan multiarch **`i386`** (32-bit) |
| **CPU / RAM / Swap** | 4 vCPU, 4.0 GiB RAM (3.3 GiB free), 4.0 GiB Swap | Memadai (AMX 214 MB + MariaDB + OS butuh ~0.8–1.5 GiB RAM) |
| **Disk Tersedia** | 13 GiB free (14% terpakai dari 15 GiB) | Memadai, tapi perlu rotasi log & pembersihan file lama (~170 MB) |
| **User Linux** | User non-root `samp` sudah dibuat (`/home/samp/server`) | Jalankan `samp03svr` sebagai user `samp`, **bukan `root`** |
| **Library 32-bit (`i386`)** | **Belum terinstal** (`ldd` gagal membaca binary 32-bit) | Wajib instal `libc6:i386`, `libstdc++6:i386`, `libgcc-s1:i386` |
| **Database Server** | **Belum terinstal** (tidak ada MySQL/MariaDB aktif di port 3306) | Wajib instal `mariadb-server` & import skema `.sql` |
| **Dump SQL (`sengper`)** | **TIDAK ADA** (`database/LINK SATUNYA.txt` = 0 byte) | **BLOCKER UTAMA** — wajib dapatkan file `.sql` asli |
| **Plugin `server.cfg`** | Masih memakai `.dll` (Windows) | Wajib ubah ke `.so` (Linux) |
| **Port Listening** | Hanya `22/tcp` (SSH) & `25/tcp` (lokal) | Perlu membuka **`7777/udp`** (dan `query` di port yang sama) |
| **Compiler / `sampctl`** | Belum terinstal | Diperlukan jika akan mengedit kode & kompilasi ulang `rrp.amx` |

---

## 2. Daftar Blocker Kritis Sebelum Server Bisa Jalan

### Blocker 1 — Menyediakan & Mengimpor File Database `.sql`
- Saat ini **tidak ada file `.sql`** di dalam `/home/samp/server` maupun di `gamemodes/backup.rar`.
- 48 tabel `kajur_*` memang akan dibuat otomatis saat boot, **tetapi ~100+ tabel inti** (`accounts`, `characters`, `server`, `factions`, `houses`, `businesses`, `server_vehicles`, `inventory`, dll.) **tidak memiliki `CREATE TABLE`** di kode Pawn.
- **Tindakan yang diperlukan:** Upload file `.sql` database `sengper` ke VPS, buat database di MariaDB, impor `.sql`, dan pastikan baris `ID=1` di tabel `server` memiliki **`config = 0`** (agar tidak memicu `gmx` loop di `Static_Load`).

### Blocker 2 — Instalasi Runtime 32-bit (`i386`) di Debian 12
Karena `samp03svr` dan semua `.so` adalah ELF 32-bit, jalankan:
```bash
sudo dpkg --add-architecture i386
sudo apt update
sudo apt install -y libc6:i386 libstdc++6:i386 libgcc-s1:i386
```
Setelah terinstal, verifikasi semua library terpenuhi dengan:
```bash
ldd /home/samp/server/samp03svr /home/samp/server/plugins/*.so
```
Pastikan tidak ada output `not found` (khususnya `log-core.so` untuk `mysql.so` dan `log-core2.so` untuk `discord-connector.so` — keduanya sudah berada di `/home/samp/server/`).

### Blocker 3 — Instalasi & Konfigurasi Database (MariaDB)
Di Debian 12 Bookworm, paket default adalah MariaDB:
```bash
sudo apt install -y mariadb-server
sudo systemctl enable --now mariadb
```
- **Catatan Penting soal `rrp.amx` vs `database.pwn`:**
  - Binary `gamemodes/rrp.amx` yang ada sekarang **sudah terkompilasi** dengan kredensial hardcoded dari `database.pwn`: `host=localhost`, `user=root`, `password=""`, `database=sengper`.
  - **Opsi Cepat (Testing Lokal Sementara):** Konfigurasi autentikasi DB sesuai `rrp.amx` hanya untuk uji coba terbatas pada `127.0.0.1` — **tidak disarankan untuk produksi**.
  - **Opsi Produksi (Sangat Disarankan):** Buat user MariaDB khusus (`kajur_app@localhost` dengan password kuat), ubah `database.pwn` (atau pindah ke `env.so`/config file), perbaiki bug keamanan di Dokumen 04, lalu **recompile `rrp.amx`**.

### Blocker 4 — Penyesuaian `server.cfg` untuk Linux
Perubahan wajib pada `/home/samp/server/server.cfg`:
1. Ubah baris `plugins` dari `.dll` menjadi `.so`:
   ```ini
   plugins mysql.so sscanf.so crashdetect.so streamer.so gvar.so ctime.so samp-compat.so discord-connector.so
   ```
   *(Jika bot Discord belum akan digunakan, hapus `discord-connector.so` dan `discord_bot_token` — atau isi token bot valid — agar startup tidak tertahan 20 detik dan tidak membanjiri `logs/errors.log` setiap detik. Catatan: jika `discord-connector.so` dilepas, cek apakah `rrp.amx` memerlukan native `DCC_*`; jika iya, tetap muat plugin atau hapus include `discord-connector` lalu recompile.)*
2. Hardening konfigurasi `server.cfg`:
   - Ubah `rcon_password` dari `notallowed` menjadi password acak kuat, dan set `rcon 0` jika RCON jarak jauh tidak dibutuhkan.
   - Ubah `conncookies 1` dan `minconnectiontime 1000`.
   - Sesuaikan `maxplayers` (saat ini `35`, sementara `rrp.pwn` mengkompilasi `MAX_PLAYERS 300`).
   - Pastikan `bind` (opsional) dan `port 7777` sesuai kebutuhan.

---

## 3. Persiapan Jika Ingin Recompile `rrp.pwn` di Linux

Karena banyak perbaikan penting memerlukan kompilasi ulang (`database.pwn`, SQLi Discord, bug hash password 64->65 byte, format string, buffer `query[320]` di `sidejob_delivery.pwn`, Guild/Channel ID Discord):
1. **Instal `sampctl`** (atau compiler `pawncc` 3.10.8 versi Linux) sesuai `pawn.json`.
2. **Normalisasi 161 `#include` backslash (`\`) -> slash (`/`)** di seluruh `gamemodes/rrp.pwn` dan `gamemodes/modules/**`.
3. **Verifikasi case-sensitivity nama file/folder** pada `#include` (misal `modules/dynamic/Rent/main.pwn`, folder `YSI/` di `pawno/include/` atau `dependencies/YSI-Includes/`).
4. **Sinkronkan `pawn.json`**: tambahkan `discord-connector` & `discord-cmd` (atau include path yang tepat) dan hapus password lama dari `pawn.json` sebelum menjalankan `sampctl`.
5. **Opsional — Optimasi Ukuran AMX:** Turunkan `MAX_PLAYERS` dari `300` sesuai kebutuhan kapasitas server (misal `100` atau `200`) untuk memangkas ukuran `rrp.amx` (214 MB) dan konsumsi RAM.

---

## 4. Persiapan Jaringan, Firewall & Process Manager

1. **Firewall VPS (`ufw`):**
   - **JANGAN** gunakan file `iptables.rules` bawaan project (logikanya rusak dan memblokir pemain).
   - Gunakan aturan bersih, misalnya dengan `ufw`:
     - Izinkan `22/tcp` (SSH)
     - Izinkan `7777/udp` (SA-MP Game & Query port)
     - Pastikan `3306/tcp` (MariaDB) **hanya bind ke `127.0.0.1`** dan **tidak** dibuka ke internet publik.
   - Pastikan juga firewall panel hosting/cloud provider (jika ada) mengizinkan `7777/udp` inbound.
2. **Process Manager (`systemd`):**
   - Buat unit service `/etc/systemd/system/samp-kajur.service` dengan:
     - `User=samp`, `Group=samp`
     - `WorkingDirectory=/home/samp/server`
     - `ExecStart=/home/samp/server/samp03svr`
     - `Restart=on-failure`, `RestartSec=5`
     - `LimitNOFILE=65535`
   - Hindari menjalankan server dengan `nohup` sebagai `root`.
3. **Log Rotation & Backup Otomatis:**
   - Siapkan `logrotate` untuk `server_log.txt`, `logs/*.log`, dan `scriptfiles/logs/*.txt` karena disk VPS hanya **15 GiB** (13 GiB tersisa).
   - Jadwalkan backup harian `mysqldump` database `sengper` ke `/home/samp/backups/` (dengan retensi misal 7 hari agar disk tidak penuh).

---

## 5. Checklist Ringkas Urutan Eksekusi (Setelah Disetujui)

- [ ] **Step 1:** Dapatkan dan upload file `.sql` database `sengper`.
- [ ] **Step 2:** Instal dependensi OS (`i386` libs, `mariadb-server`, `ufw`, opsional `sampctl`/`pawncc`).
- [ ] **Step 3:** Buat database `sengper`, user MariaDB non-root + password kuat, impor `.sql`, verifikasi `server.config = 0`.
- [ ] **Step 4:** Perbaiki temuan keamanan Critical & High di source code (SQLi Discord & in-game, hash 64->65 byte, format string, `OnRconLoginAttempt`, `ExecuteQuery`, `sidejob_delivery.pwn` buffer 320->512, kredensial DB) + normalisasi `#include` backslash -> recompile `rrp.amx`.
- [ ] **Step 5:** Update `server.cfg` (`.so`, `rcon 0`, `conncookies 1`, `minconnectiontime 1000`, token Discord valid / nonaktif).
- [ ] **Step 6:** Bersihkan file sampah/log lama (`nohup.out`, `crashinfo.txt`, `initiateConnections.ini`, log historis, `backup.rar`).
- [ ] **Step 7:** Konfigurasi firewall (`7777/udp`), pasang `systemd` service sebagai user `samp`, uji startup & cek `server_log.txt` serta `logs/plugins/mysql.log`.
- [ ] **Step 8:** Setup backup `mysqldump` otomatis ke `/home/samp/backups/` dan `logrotate`.
