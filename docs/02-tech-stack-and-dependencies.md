# 02 — Bahasa Pemrograman, Tech Stack & Dependensi

Dokumen ini merangkum seluruh bahasa pemrograman, framework, library, plugin, dan dependensi level sistem operasi (ELF32) yang digunakan oleh project.

---

## 1. Bahasa Pemrograman & Runtime

| Komponen | Teknologi / Versi | Keterangan |
|---|---|---|
| **Bahasa Gamemode & Filterscript** | **Pawn** (Compiler `3.10.8` sesuai `pawn.json`) | 201 file `.pwn`/`.inc` (~193.422 baris kode) |
| **Game Server Engine** | **SA-MP Dedicated Server `v0.3.7-R2`** | Binary Linux 32-bit (`samp03svr`, `samp-npc`, `announce`) |
| **Database Engine** | **MySQL / MariaDB** | Koneksi via plugin `pBlueG/SA-MP-MySQL R41-4` (async `mysql_tquery` & sync `mysql_query`) |
| **Package & Build Manager** | **`sampctl`** (`pawn.json`) | Mendefinisikan dependensi, 3 runtime (`dev`, `live`, `live:debug`), dan 3 build profile |
| **Plugin Native** | **C / C++** (compiled `.so` 32-bit x86 & `.dll`) | 8 plugin aktif, 4 plugin tambahan tersimpan tapi tidak aktif |
| **Script Pendukung** | Windows Batch (`run-server.bat`), Shell/Linux (`linux-package.txt`, `iptables.rules`) | `run-server.bat` untuk Windows; belum ada script startup Linux / `systemd` |

---

## 2. Daftar Plugin Server (`plugins/`)

### A. Plugin Aktif (Dimuat di `server.cfg` & Dipakai oleh `rrp.pwn`)

| Plugin | Versi | Fungsi Utama | Status di `server.cfg` | File Linux `.so` |
|---|---|---|---|---|
| `mysql` | `R41-4` | Driver database MySQL/MariaDB (`a_mysql`), membutuhkan `log-core.so` di root server | Masih `mysql.dll` | Ada (`mysql.so`, 4.0 MB) |
| `sscanf` | `v2.8.3` | Parsing parameter command & string terstruktur | Masih `sscanf.dll` | Ada (`sscanf.so`, 71 KB) |
| `crashdetect` | `v4.19.4` | Mendeteksi runtime error AMX & stack trace saat crash | Masih `crashdetect.dll` | Ada (`crashdetect.so`, 315 KB) |
| `streamer` | `v2.9.5` | Streaming dynamic object, pickup, 3D text label, map icon, polygon area | Masih `streamer.dll` | Ada (`streamer.so`, 1.0 MB) |
| `gvar` | `v1.3` | Global variable lintas script (dipakai untuk `Countdown`, `Auction*`, dll.) | Masih `gvar.dll` | Ada (`gvar.so`, 50 KB) |
| `ctime` | `1.2.0` | Konversi timestamp Unix ke format tanggal/waktu | Masih `ctime.dll` | Ada (`ctime.so`, 23 KB) |
| `samp-compat` | `1.0.2` | Patch kompatibilitas/keamanan SA-MP 0.3.7-R2 | Masih `samp-compat.dll` | Ada (`samp-compat.so`, 165 KB) |
| `discord-connector` | `~2020 build` | Integrasi bot Discord (registrasi UCP, resend code, refund role), membutuhkan `log-core2.so` | Masih `discord-connector.dll` | Ada (`discord-connector.so`, 6.5 MB) |

> **Catatan Ketidaksinkronan `pawn.json` vs `server.cfg`:** `discord-connector` **tidak terdaftar** di array `dependencies` pada `pawn.json`, padahal di-include di `rrp.pwn:120-121` dan dimuat di `server.cfg:4`. Jika menjalankan `sampctl server run` tanpa menyinkronkan `pawn.json`, file `server.cfg` bisa tertimpa tanpa `discord-connector`.

### B. Plugin Tersedia di Folder `plugins/` Tetapi Tidak Dimuat di `server.cfg`

| Plugin | Ukuran (`.so`) | Keterangan |
|---|---|---|
| `chrono.so` | 296 KB | Library waktu/durasi (tidak di-include di `rrp.pwn`) |
| `env.so` | 3.2 MB | Pembaca environment variable `.env` (tidak dipakai; kredensial malah di-hardcode di `database.pwn`) |
| `mapandreas.so` | 45 KB | Heightmap lookup (`SAfull.hmap`), `#include <mapandreas>` dikomentari di `rrp.pwn:74,108` |
| `pawnraknet.so` | 2.6 MB | Intersepsi paket RakNet (`pawnraknet.cfg` ada), `#include <Pawn.RakNet>` dikomentari di `rrp.pwn:75` |

---

## 3. Library & Include Pawn Utama (`dependencies/`, `includes/`, `pawno/include/`)

- **Framework Core:**
  - `YSI 4.00.0001` (`y_timers`, `y_iterate`, `y_colours`, `y_hooks`) — event hooking modular (`hook OnGameModeInit`, `hook OnPlayerConnect`, dll.), iterator `foreach`, dan task/timer.
  - `I-ZCMD` — command processor untuk **1.056 command `CMD:`** di seluruh gamemode.
  - `discord-cmd` (`DCMD:`) — command processor untuk bot Discord.
- **UI & Interaksi:**
  - `easyDialog` (`Dialog:NamaDialog(...)`) — manajemen dialog tanpa konflik numeric ID.
  - `eSelection` & `eSelectionv2` + `PreviewModelDialog` — menu pemilihan model/skin 3D.
  - `progress2` — player progress bar (lapar/energi).
  - `editing` — helper editor objek.
- **Anti-Cheat & Utilitas:**
  - `Nex-AC v1.9.59` — anti-cheat bawaan (konfigurasi di `scriptfiles/nex-ac_settings.cfg`).
  - `strlib`, `lookup`, `vehicleplus`, `evi`, `cb`, `garage_block`, `vending`.
  - Dependensi internal `sampctl`: `amx_assembly`, `code-parse.inc`, `indirection`, `md-sort`, `pawn-stdlib`, `samp-stdlib`.

---

## 4. Analisis Dependensi Binary Linux (ELF32 `DT_NEEDED`)

Seluruh executable dan plugin Linux adalah **ELF 32-bit Intel 80386 (`i386`)**. Hasil parsing langsung header ELF `SHT_DYNAMIC` (`DT_NEEDED`, `RPATH`, `RUNPATH`):

| Binary / Shared Object | Shared Library yang Dibutuhkan (`DT_NEEDED`) | RPATH / RUNPATH |
|---|---|---|
| `samp03svr`, `samp-npc` | `libdl.so.2`, `libpthread.so.0`, `libstdc++.so.6`, `libm.so.6`, `libgcc_s.so.1`, `libc.so.6` | — |
| `announce` | `libstdc++.so.6`, `libm.so.6`, `libgcc_s.so.1`, `libc.so.6` | — |
| `log-core.so` | `librt.so.1`, `libstdc++.so.6`, `libm.so.6`, `libgcc_s.so.1`, `libc.so.6` | — |
| `log-core2.so` | `libm.so.6`, `libc.so.6`, `ld-linux.so.2` | — |
| `mysql.so` | **`log-core.so`**, `librt.so.1`, `libstdc++.so.6`, `libm.so.6`, `libgcc_s.so.1`, `libc.so.6`, `ld-linux.so.2` | `RPATH=$ORIGIN/..:$ORIGIN/` |
| `discord-connector.so` | **`log-core2.so`**, `libpthread.so.0`, `libdl.so.2`, `libm.so.6`, `libc.so.6`, `ld-linux.so.2` | `RUNPATH=$ORIGIN/..:$ORIGIN/` |
| `sscanf.so`, `streamer.so`, `gvar.so`, `chrono.so` | `libstdc++.so.6`, `libm.so.6`, `libc.so.6` | — |
| `crashdetect.so`, `ctime.so`, `mapandreas.so` | `libstdc++.so.6`, `libm.so.6`, `libgcc_s.so.1`, `libc.so.6` | — |
| `samp-compat.so` | `libc.so.6`, `ld-linux.so.2` | — |
| `pawnraknet.so` | `libm.so.6`, `libc.so.6`, `ld-linux.so.2` | — |
| `env.so` | `libdl.so.2`, `librt.so.1`, `libpthread.so.0`, `libgcc_s.so.1`, `libc.so.6`, `ld-linux.so.2` | — |

### Temuan Penting Kompatibilitas Debian 12 (Bookworm)
1. **Kabar baik untuk runtime plugin:** Baik `mysql.so` maupun `discord-connector.so` sudah **statically linked** terhadap libmariadb/OpenSSL/Boost — keduanya **tidak** membutuhkan `libssl.so.1.1` atau `libmysqlclient.so.18` (yang sudah dihapus di Debian 12). Cukup memasang runtime standar 32-bit (`libc6:i386`, `libstdc++6:i386`, `libgcc-s1:i386`), dan memastikan `log-core.so` serta `log-core2.so` tetap berada di `/home/samp/server/` (karena `RPATH=$ORIGIN/..`).
2. **Kendala kompilasi ulang (`pawncc`) di Linux:** Terdapat **161 directive `#include`** yang menggunakan pemisah direktori Windows backslash (`\`), misalnya:
   - `rrp.pwn:87-89`: `#include <YSI\y_timers>`, `<YSI\y_iterate>`, `<YSI\y_colours>`
   - `rrp.pwn:188-189, 247`: `"modules\player\blacklist\core.pwn"`, `"modules\dynamic\flat.pwn"`
   - Mayoritas modul di `modules/kajur/*.pwn` & `modules/server/*.pwn`: `#include <YSI\y_hooks>`
   
   Pada compiler Pawn di Linux (`sampctl` / `pawncc`), path dengan `\` dan perbedaan huruf besar/kecil (case-sensitive filesystem Linux) akan gagal dicompile sebelum dinormalisasi ke `/` dan diverifikasi case-nya.
3. **Catatan `linux-package.txt`:** File panduan lama menyarankan `sudo apt install mysql-server`, namun di **Debian 12 (Bookworm)** paket resmi yang tersedia di repositori default adalah **`mariadb-server`** (kompatibel penuh dengan `mysql.so R41-4`).
