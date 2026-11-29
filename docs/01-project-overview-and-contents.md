# 01 — Scan Isi Project & Inventaris Direktori

Dokumen ini merinci seluruh isi direktori `/home/samp/server` hasil ekstraksi dari `OCGM.rar` (~68 MB terkompresi, ~495 MB setelah diekstrak).

---

## 1. Ringkasan Ukuran Direktori & File Utama

| Path | Ukuran | Keterangan |
|---|---:|---|
| `gamemodes/` | **219 MB** | Berisi `rrp.amx` (214 MB), `rrp.pwn` (2.7 MB / 58.727 baris), `backup.rar` (2.1 MB), dan folder `modules/` (200 file) |
| `scriptfiles/` | **107 MB** | Berisi `SAfull.hmap` (69 MB, heightmap MapAndreas — **plugin tidak aktif**), `logs/` (38 MB, 48 file log historis), `handling.db` (48 KB), file `.ini`/`.cfg` |
| `dependencies/` | **67 MB** | 16 package/repo dependensi `sampctl` (termasuk folder `.git/` di dalamnya) |
| `nohup.out` | **36 MB** | Log output konsol Linux lama (Agustus 2022) — **file sampah lama** |
| `plugins/` | **25 MB** | 12 pasangan plugin `.dll` (Windows) & `.so` (Linux) + `pawnraknet.cfg` |
| `logs/` | **24 MB** | Log plugin (`errors.log`, `warnings.log`, `log-core.log`, `plugins/mysql.log`, `plugins/discord-connector.log`) |
| `pawno/` | **15 MB** | Compiler & editor Pawn Windows (`pawno.exe`, `pawncc.exe`, `libpawnc.dll`) + folder `include/` |
| `log-core2.so` / `log-core.so` | **2.8 MB** | Shared library logging 32-bit yang dibutuhkan oleh `discord-connector.so` dan `mysql.so` |
| `samp03svr`, `samp-npc`, `announce` | **2.0 MB** | Binary executable SA-MP Dedicated Server v0.3.7-R2 Linux (ELF 32-bit) |
| `*.exe`, `*.dll` (root) | **4.3 MB** | Binary & library Windows (`samp-server.exe`, `samp-npc.exe`, `announce.exe`, `libmariadb.dll`, `msvcr100d.dll`, `log-core*.dll`) |
| `includes/` & `include/` | **716 KB** | Header `.inc` tambahan untuk kompilasi Pawn |
| `filterscripts/` | **328 KB** | `MarketStation.pwn` + `MarketStation.amx` (aktif) dan `cd.pwn` (tidak aktif) |
| `id_cache.db` | **96 KB** | File cache SQLite / internal |
| `crashinfo.txt` | **80 KB** | Crash dump lama dari server Windows (`C:\FamousRoleplay\...`, Oktober 2022) |
| `server_log.txt` | **40 KB** | Log startup terbaru (Windows, 25–28 Nov 2026) |
| `database/` | **4 KB** | Hanya berisi `LINK SATUNYA.txt` yang **kosong (0 byte)** — **tidak ada file `.sql`** |
| `artifacts/`, `.pawnpro/` | **20 KB** | Folder metadata/build sementara |
| File konfigurasi root | ~24 KB | `server.cfg`, `pawn.json`, `run-server.bat`, `linux-package.txt`, `iptables.rules`, `README.md`, `.travis.yml`, `.gitignore`, `.gitattributes` |

---

## 2. Inventaris Source Code (`gamemodes/`)

Total kode sumber di `gamemodes/`: **201 file** (`.pwn`/`.inc`) dengan total **193.422 baris kode**.

| Subfolder / File | Jumlah File | Total Baris | Ukuran | Deskripsi |
|---|---:|---:|---:|---|
| `gamemodes/rrp.pwn` | 1 | 58.727 | 2.656 KB | Entry point utama, core callbacks, dialog auth/inventory/faction/admin, Discord `DCMD`, ratusan `CMD:` |
| `modules/kajur/` | 49 | 42.830 | 1.940 KB | Suite fitur modern **Kajur Roleplay** (UI TextDraw, tablet, smartphone, job, badside, garasi, heist, dll.) |
| `modules/mapping/` | 43 | 42.504 | 4.947 KB | Mapping objek interior & eksterior (bank, SAPD, SAFD, ASGH, family, gang, underground laundry, dll.) |
| `modules/dynamic/` | 61 | 30.284 | 1.332 KB | Sistem dinamis (flat, apartemen, furnstore, gate, lumber, workshop, garage, farm, actor, tags, toll, vip, dll.) |
| `modules/misc/` | 14 | 11.958 | 477 KB | Animasi, prison, racing, autorp, anti-spam, earthquake, vehicle object, tekstur |
| `modules/core/` | 6 | 2.344 | 63 KB | Konstanta (`defined.pwn`), `enums.pwn`, `enums_variable.pwn`, `variable.pwn`, `array.pwn`, `functions.pwn` |
| `modules/demo/` | 10 | 1.566 | 55 KB | Modul demo/eksperimen (mayoritas sudah tidak dipakai, kecuali `handbreak.pwn` & `anticheat.pwn`) |
| `modules/player/` | 5 | 1.288 | 47 KB | Blacklist & sistem senjata player/fraksi |
| `modules/server/` | 7 | 978 | 32 KB | Database, DMV, salary, waypoint, weather (+ 2 modul anticheat yang dikomentari) |
| `modules/sidejob/` | 3 | 942 | 39 KB | Sidejob sweeper, bus (+ miner yang tidak di-include) |
| `modules/vehicle/` | 3 | 117 | 3 KB | Anti-hopping, anti-tapping, vehicle crash |

### Daftar 48 Modul Aktif di `modules/kajur/` (+ 1 Unused)

Dari 49 file di `modules/kajur/`, **48 file aktif di-include** di akhir `rrp.pwn` (baris 58681–58727, termasuk `cmd_registry.inc` yang di-include oleh `owner_toolkit.pwn`), sementara **1 file (`hotbar_ui.pwn`) tidak di-include**:

- **UI & Kualitas Hidup (QoL):** `toast_notif.pwn`, `modern_hud.pwn`, `inventory_ui.pwn`, `item_notify.pwn`, `loading_qte.pwn`, `radial_menu.pwn`, `toys_editor.pwn`, `smart_shortcuts.pwn`, `documents_ui.pwn`, `profile_garage_ui.pwn`, `progression_ui.pwn`, `spawn_selector.pwn`, `spec_hud.pwn`, `owner_toolkit.pwn` + `cmd_registry.inc`, `tactical_qol.pwn`
- **Smartphone & Tablet Suite:** `smartphone_ui.pwn`, `phone_apps.pwn` (WhatsApp, Twitter/X, Call, Bank, Ads), `tablet_core_ui.pwn`, `tablet_billing.pwn`, `tablet_mdt_ui.pwn`
- **Ekonomi, Properti & Kendaraan:** `banking_spbu_ui.pwn`, `shop_dealership_ui.pwn`, `kajur_economy.pwn` (Ojol, Saham KajurTrade, KajurMart OLX), `coop_property.pwn` (Interior Builder, Safe, Kost, Gov Tax), `garasi_kota.pwn`, `asuransi_keliling.pwn`, `veh_storage.pwn`, `veh_modshop.pwn`, `diver_pawnshop.pwn`
- **Fraksi & Hukum:** `faction_armory_ui.pwn`, `lspd_forensics.pwn` (Forensik TKP, Bodycam, DOJ), `carsteal_speedcam.pwn`, `stress_system.pwn`
- **Badside / Kriminal:** `gang_weapons.pwn`, `drugs_crafting.pwn`, `street_dealer.pwn`, `underground_laundry.pwn`, `badside_blackmarket.pwn`, `badside_robbery.pwn`, `badside_smuggler.pwn`, `badside_turf.pwn`, `badside_heist.pwn`
- **Pekerjaan, Event & Sosial:** `sidejob_delivery.pwn` (Kurir, Daily Login & Quest), `nature_jobs.pwn`, `skyclean_job.pwn`, `street_fun.pwn` (Racing, Billiard, Boxing, Bom-Bom, Ferris Wheel), `events_social.pwn` (Tarik Tambang, Couple, Quake/Snow, Voucher)

---

## 3. File Tidak Terpakai (Dead Code — 65 File)

Pelacakan rekursif `#include` dari `gamemodes/rrp.pwn` menunjukkan **136 file aktif** dan **65 file tidak terpakai** (dikomentari atau digantikan oleh modul baru):

- `modules/demo/` (8 dari 10 file tidak dipakai): `discord.pwn`, `fueltruck.pwn`, `ticket.pwn`, `weapon_demo.pwn`, `weapon_dropped.pwn`, `weapon_faction.pwn`, `weaponbuy.pwn`, `backup stock gunammo.pwn`
- `modules/dynamic/` (23 file tidak dipakai): `cargo-v2.pwn`, `farmer.inc`, `gate.pwn` (diganti folder `gate/`), `job/core.pwn`, `job/smuggler/smuggler.pwn` (diganti `kajur/badside_smuggler.pwn`), `jobdelay.pwn`, `lumber.pwn` (diganti folder `lumber/`), `object.pwn`, `rob.inc` + folder `rob/` (diganti `kajur/badside_robbery.pwn`), `tutorial.pwn`, `unfinished/*`, `vehicle/*` (6 file)
- `modules/kajur/` (1 file tidak dipakai): `hotbar_ui.pwn`
- `modules/mapping/` (24 file tidak dipakai): `allcobject.pwn`, `allworkshop.pwn`, `asghext.pwn`, `asghparklot.pwn`, `bank.pwn`, `bank_int.pwn`, `cgh_int.pwn`, `ch_lobby.pwn`, `ch_office.pwn`, `cityhallint2020.pwn`, `construction.pwn`, `exteriorfd.pwn`, `fire_dept.pwn`, `homeless.pwn`, `hospital_mall.pwn`, `hospitalinterior.pwn`, `lspd_inside.pwn`, `mc_mc.pwn`, `pdint2020.pwn`, `police_int.pwn`, `sanewsext.pwn`, `test.pwn`, `unclemap.pwn`, `worldmap.pwn` (0 byte)
- `modules/misc/` (6 file tidak dipakai): `anticheat.pwn`, `dropweapon.pwn`, `sobeprotection.pwn`, `tune.pwn`, `weap_holding.pwn`, `weaponsystem.pwn`
- `modules/server/` (2 file tidak dipakai): `aimbot_anticheat.pwn`, `anticheat_callback.pwn`
- `modules/sidejob/` (1 file tidak dipakai): `miner.pwn`

---

## 4. Filterscripts

| File | Status di `server.cfg` | Isi |
|---|---|---|
| `filterscripts/MarketStation.pwn` (+ `.amx`) | **Aktif** | Mapping statis 50+ objek bangunan "Market Station" menggunakan `CreateObject` & `RemoveBuildingForPlayer` |
| `filterscripts/cd.pwn` | **Tidak aktif** | Sistem dealership lama (4.724 baris, belum terkompilasi, **mengandung celah SQLi & bug negative withdraw** — jangan diaktifkan) |

---

## 5. Analisis Ukuran `rrp.amx` (214 MB)

Ukuran `gamemodes/rrp.amx` sebesar **214.497.856 byte (~205 MiB)** tergolong sangat besar untuk server SA-MP (umumnya 5–30 MB). Penyebab utamanya adalah deklarasi array global multidimensi besar yang dikalikan dengan `MAX_PLAYERS = 300`, `MAX_HOUSES = 1000`, dan `MAX_DYNAMIC_VEHICLES = 2000` (di Pawn, setiap cell = 4 byte, dan tanpa `#pragma compress` / dengan kompresi default yang gagal memampatkan data besar atau `#pragma dynamic 500000`, segmen DATA menjadi masif):

| Variabel Array | Lokasi | Estimasi Ukuran Memori |
|---|---|---|
| `HouseStructure[1000][300][houseStructure]` | `modules/core/enums_variable.pwn:22` | > 300.000 struct (~berpuluh-puluh MB) |
| `FurnitureData[1000][200][furnitureData]` | `rrp.pwn:630` | 200.000 × ~60 cell × 4 byte ≈ **48 MB** |
| `latestInbox[300][10][128]`, `misscallList`, `damageList` | `rrp.pwn:614-618` | 3 × 384.000 cell × 4 byte ≈ **4.6 MB** |
| Array UI TextDraw & cache di 48 modul `kajur/` | `modules/kajur/*.pwn` | Ratusan array `[MAX_PLAYERS][...]` |
| `MAX_PLAYERS = 300` di `rrp.pwn:70` | `rrp.pwn:70` | Padahal `server.cfg` hanya `maxplayers 35` (atau `200` di `pawn.json`) |

> **Dampak Operasional:** VPS ini memiliki **4.0 GiB RAM** (3.3 GiB tersedia), sehingga `rrp.amx` 214 MB masih cukup dimuat ke RAM, namun akan memperlambat proses startup/reload gamemode dan meningkatkan penggunaan memori dasar `samp03svr`.

---

## 6. File Sampah, Residual & Log Historis (Bisa Dibersihkan Nanti)

Sekitar **~170+ MB** di dalam `/home/samp/server` terdiri dari file residual/lama dari lingkungan sebelumnya:
- `nohup.out` (36 MB — log konsol tahun 2022)
- `scriptfiles/SAfull.hmap` (69 MB — data MapAndreas, sementara `mapandreas.so` tidak dimuat di `server.cfg`)
- `scriptfiles/logs/` (38 MB — 48 file log chat, ban, IP ban, RCON, admin chat lama)
- `logs/` (24 MB — log error Discord 4004 & MySQL lama)
- `gamemodes/backup.rar` (2.1 MB — backup kode lama September 2024)
- `crashinfo.txt` (80 KB — crash log Windows lama)
- `scriptfiles/initiateConnections.ini` (file konfigurasi lama berisi kredensial plaintext)
- Binary Windows (`*.exe`, `*.dll`, `run-server.bat`, `pawno/`) yang tidak digunakan di server produksi Linux
