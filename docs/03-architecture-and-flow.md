# 03 — Alur Project & Arsitektur Sistem

Dokumen ini memetakan arsitektur kode, siklus hidup server (startup hingga shutdown), alur pemain (koneksi hingga bermain), integrasi Discord, serta arsitektur database.

---

## 1. Arsitektur Tingkat Tinggi

Gamemode menggunakan pola **monolith + modular YSI hooks**:
- **Inti (`gamemodes/rrp.pwn`):** Berfungsi sebagai orkestrator utama (~58.727 baris) yang memuat library, definisi core (`modules/core/*`), modul legacy/dynamic (`modules/dynamic/*`, `modules/mapping/*`, `modules/misc/*`, `modules/server/*`, `modules/sidejob/*`, `modules/vehicle/*`), serta menampung callback utama SA-MP.
- **Lapisan Ekstensi Modern (`gamemodes/modules/kajur/*.pwn`):** 48 modul aktif di-include di bagian paling bawah `rrp.pwn` (baris 58681–58727). Hampir seluruh modul ini menggunakan **`YSI\y_hooks`** (`hook OnGameModeInit`, `hook OnPlayerConnect`, `hook OnPlayerDisconnect`, `hook OnPlayerKeyStateChange`, dll.) sehingga dapat menambahkan tabel database, TextDraw UI, command, dan logika baru secara terisolasi tanpa banyak menyentuh inti `rrp.pwn`.
- **Filterscript (`MarketStation`):** Berjalan terpisah hanya untuk me-load mapping bangunan Market Station dan menghapus bangunan default GTA SA saat pemain konek.

---

## 2. Alur Startup Server (`Boot Sequence`)

```mermaid
flowchart TD
    A["samp03svr membaca server.cfg"] --> B["Load 8 Plugin Native<br/>(mysql, sscanf, crashdetect, streamer, gvar, ctime, samp-compat, discord-connector)"]
    B --> C["Load Filterscript: MarketStation.amx"]
    C --> D["Load Gamemode: rrp.amx"]
    D --> E["main(): DCC_SetBotActivity('Kajur BOT')"]
    E --> F["OnGameModeInit() -> OnGameModeInit_Setup()"]
    F --> G["MySqlStartConnection()<br/>Connect localhost / root / DB 'sengper'"]
    G -->|Gagal| G1["Lock server password 'lk&iu&sds7*)'<br/>Ubah hostname error DB"]
    G -->|Berhasil| H["LoadServerConfig (server.ini)<br/>Static Pickup, MapIcon, TextDraw, Trashmaster, Forklift"]
    H --> I["Async Load ~30+ Tabel Core MySQL<br/>(server, factions, houses, businesses, atm, gates, objects, flat, aparts, dll.)"]
    I --> J{"Cek kolom server.config<br/>di Static_Load()"}
    J -->|config != 0| J1["Print unauthorized & SendRconCommand('gmx')"]
    J -->|config == 0| K["Eksekusi Hook OnGameModeInit<br/>dari 48 Modul modules/kajur/"]
    K --> L["Auto-create 48 tabel kajur_*<br/>(CREATE TABLE IF NOT EXISTS) + Seed & Load data Kajur"]
    L --> M["Timer UnlockServer() (Kajur FastBoot)<br/>Hapus password & set hostname 'Kajur Roleplay'"]
```

### Detail Penting Saat Startup
- **Koneksi Discord (`discord-connector`):** Jika `discord_bot_token` tidak valid (saat ini `"isi ini!"`), plugin memblokir proses boot selama **~20 detik** (`timeout while initializing data`), lalu terus mencoba reconnect di background setiap 1 detik dan menghasilkan spam error `4004 Authentication failed`.
- **Kill-switch Database (`rrp.pwn:18140-18146`):** Pada callback `Static_Load()`, gamemode membaca kolom `config` dari tabel `server` (`WHERE ID='1'`). Jika bernilai non-zero (`config != 0`), server mencetak `"You're not authorized to use this gamemode."` lalu menjalankan `SendRconCommand("gmx")` secara berulang.

---

## 3. Alur Koneksi, Registrasi & Login Pemain

Project memiliki **dua jalur registrasi** (jalur legacy berbasis Bot Discord + jalur baru direct in-game dari modul `kajur/spec_hud.pwn`):

```mermaid
flowchart TD
    P1["Pemain Connect -> OnPlayerConnect()"] --> P2{"Cek GetPlayerVersion() &<br/>Rejoin Hack (<2 detik IP sama)"}
    P2 -->|Gagal| KICK["KickEx(playerid)"]
    P2 -->|Lolos| P3["ResetStatistics, RemoveBuilding,<br/>PreloadAnim, CreateTextDraws"]
    P3 --> P4["OnPlayerRequestClass() -> SafeLogin()"]
    P4 --> P5["SQL_CheckAccount():<br/>Cek tabel 'accounts' by Username"]
    P5 -->|Ditemukan| ACC1{"Blacklist_Check &<br/>Password == 'None'?"}
    ACC1 -->|Password 'None'<br/>Daftar via Discord| REG_DC["Dialog:RegisterScreen -> KonfirmasiPassword<br/>-> Dialog:PutCode (Kode DM Discord)"]
    ACC1 -->|Whitelist == 0| KICK
    ACC1 -->|Akun Aktif| LOG_UCP["Dialog:LoginScreen<br/>(SHA256_PassHash + Salt, maks 3x)"]
    P5 -->|Tidak Ditemukan| P6["SQL_CheckAccountChar():<br/>Cek tabel 'characters' by Character"]
    P6 -->|Ditemukan| LOG_CHAR["Dialog:LoginChar<br/>(Login langsung pakai nama karakter)"]
    P6 -->|Tidak Ditemukan| REG_IG["Dialog:KajurInGameReg -> KajurInGameRegConfirm<br/>(modules/kajur/spec_hud.pwn)<br/>Insert 'accounts' langsung, WhiteList=1"]
    LOG_UCP -->|Sukses| CHAR_MENU["ShowCharacterMenu()<br/>Pilih 1 dari maks 3 karakter / CreateChar"]
    REG_DC -->|Sukses| CHAR_MENU
    REG_IG -->|Sukses| CHAR_MENU
    CHAR_MENU --> LOAD_CHAR["THREAD_LOAD_CHARACTERS<br/>Load stats, inventory, weapons, vehicles, damages"]
    LOG_CHAR -->|Sukses| LOAD_CHAR
    LOAD_CHAR --> SPAWN{"Player Created?"}
    SPAWN -->|Belum (pCreated==0)| CHAR_CREATE["TextDraw Registrasi Karakter<br/>(Gender, DateBirth, Origin, Skin)"]
    SPAWN -->|Sudah| SPAWN_SEL["Kajur Spawn Selector (spawn_selector.pwn)<br/>& OnPlayerSpawn()"]
```

---

## 4. Alur Gameplay & Sistem Inti

Setelah pemain spawn (`OnPlayerSpawn`):
1. **Status & Lokasi:** Memeriksa status tahanan (`pJailTime` -> LSPD Jail / Admin Jail), rumah sakit (`pHospital`), luka (`pInjured` -> animasi CRACK & prompt `/call 911` / `/giveup`), borgol (`pCuffed`), dan duty fraksi (`pOnDuty`).
2. **Command & Interaksi (`OnPlayerCommandReceived`):**
   - Menolak command jika belum login karakter atau sedang mati (`pKilled > 0`) atau sedang mute.
   - Mencatat setiap command pemain ke `scriptfiles/logs/chatlog.txt` dan meneruskannya ke admin level 5+ yang sedang spectate.
   - Menggunakan 1.056 command `CMD:` (I-ZCMD) + pintasan tombol/radial menu (`radial_menu.pwn`, `smart_shortcuts.pwn`) yang mendukung PC maupun Android.
3. **Lapisan Fitur Roleplay Utama:**
   - **Ekonomi & Properti:** Bank/ATM/SPBU (`banking_spbu_ui`), House, Business, Flat, Apartment, Workshop, Furnstore, Private Farm, Kost, Pajak Pemerintah, Saham `KajurTrade`, Marketplace `KajurMart` OLX, Ojol `KajurRide/Eats`, Billing Tablet.
   - **Pekerjaan Legal & Sidejob:** Trucker/Cargo, Lumber, Farmer, Forager, Mechanic, Sweeper, Bus, Trashmaster, Forklift, Mining/Uranium, Kurir Paket + Daily Quest (`sidejob_delivery`), Window Washer (`skyclean_job`), Marine Diver & Pawnshop (`diver_pawnshop`).
   - **Fraksi & Pemerintahan:** SAPD/LSPD (MDT, Forensik TKP 3D, Bodycam, Drone, Speedcam, Warrant, Ticket, Impound), SAFD/SAMD (Farmasi, Rekam Medis, Injury), Government/DOJ (Sidang Banding, Pajak), News, Garage Dinas.
   - **Badside / Kriminal:** 3-Tier Gang Hierarchy & HQ Upgrade, Gang Turf War, Black Market & Weapon Crafting, Drugs Tabletop Crafting, Street Dealer NPC, Underground Money Laundry (6 mesin cuci), Store/Safe Robbery, Bank/Jewelry Multi-Role Heist, Contraband Drop Crate, Car Steal (Boosting).
   - **Sosial & Hiburan:** Kajur OS v2.0 Smartphone (WhatsApp, Twitter/X, Call, Bank, Ads), Racing Tablet, Billiard, Boxing, Bom-Bom, Ferris Wheel, Tarik Tambang, Couple/Gift, City Pass, Onboarding `/panduan`.
4. **Disconnect & Shutdown (`OnPlayerDisconnect` & `OnGameModeExit`):**
   - `OnPlayerDisconnect`: Menambah `g_MysqlRaceCheck[playerid]`, menyimpan posisi/HP/armor/uang/akun lewat `TerminateConnection()` -> `SQL_SaveAccounts()` & `SQL_SaveCharacter()`, serta memanggil hook modul (`OnPlayerDisconnectEx`).
   - `OnGameModeExit`: Memanggil `SaveAll()`, menyimpan `server.ini` (`g_TaxVault`), memutus koneksi semua pemain secara bersih, dan menutup handle MySQL (`MySqlCloseConnection()`).

---

## 5. Integrasi Bot Discord (`rrp.pwn:26233-26436`)

Command Discord (`DCMD:`) yang aktif di `rrp.pwn`:
- `/register [username]` (hanya di channel `Whitelist` = `1285923567657156670`): membuat entri baru di tabel `accounts` dengan `VerifyCode` (`ORP-xxxx`), mengirim DM kode verifikasi, mengubah nickname guild & menambahkan role.
- `/resendcode` (channel `Whitelist`): mengirim ulang kode verifikasi via DM.
- `/refundrole` (channel `RefundRoles` = `1288941060399304787`): memberikan ulang nickname & role guild berdasarkan `DiscordID`.

> **Catatan:** Terdapat **dua pasang Guild ID & Role ID Discord berbeda** yang masih di-hardcode dari server sebelumnya (`1164343089339580479` pada `SendActivationCode` vs `1286386405966090300` pada `ReSendActivationCode` & `RefundRole`).

---

## 6. Peta Database (`sengper`)

Analisis seluruh query SQL di gamemode menemukan **2 kelompok tabel**:

1. **48 Tabel Auto-Created (`CREATE TABLE IF NOT EXISTS`)** — seluruhnya milik modul `modules/kajur/`:
   `kajur_blackmarkets`, `kajur_buyers`, `kajur_citypass`, `kajur_couples`, `kajur_daily`, `kajur_doj_appeals`, `kajur_fgarages`, `kajur_gang_hq`, `kajur_gang_tier`, `kajur_garkot`, `kajur_garkot_stored`, `kajur_gov_economy`, `kajur_gov_logs`, `kajur_home_furn`, `kajur_home_safes`, `kajur_hotbar`, `kajur_invoices`, `kajur_kost`, `kajur_kost_tenants`, `kajur_laundry`, `kajur_market`, `kajur_market_payout`, `kajur_mdt_reports`, `kajur_med_records`, `kajur_ojol_ratings`, `kajur_onboarding`, `kajur_pawnshop_stock`, `kajur_race_records`, `kajur_race_tracks`, `kajur_resto_config`, `kajur_resto_members`, `kajur_robspots`, `kajur_spawn_state`, `kajur_speedcams`, `kajur_starterpack`, `kajur_stats`, `kajur_stock_hold`, `kajur_stocks`, `kajur_suppliers`, `kajur_turfs`, `kajur_tweet_likes`, `kajur_tweets`, `kajur_veh_mods`, `kajur_veh_storage`, `kajur_voucher_claims`, `kajur_vouchers`, `kajur_wa_messages`, `kajur_wash_machines`.

2. **~100+ Tabel Inti Tanpa DDL di Kode (WAJIB Import `.sql`):**
   - **Akun & Karakter:** `accounts`, `characters`, `blacklist`, `namechanges`, `contacts`, `damages`, `inventory`, `aksesoris`, `gps`, `salary`, `tickets`, `warrants`, `wanrslog`, `vips`, `charitylog`
   - **Kendaraan & Senjata:** `server_vehicles`, `player_vehicles`, `vehiclekeys`, `carstorage`, `vehicle_object`, `vehicle_mod`, `vehicle_components`, `vehicle_cargo`, `cardestroy`, `dealership`, `dealervehicle`, `dealervehicles`, `vehspawnpoint`, `rentpoint`, `impoundlots`, `weapons`, `weapon_players`, `weapon_factions`, `weapon_houses`, `weapon_vehicles`, `weaponsettings`, `droppedweapon`, `playerweapon`, `playerammo`, `gunracks`
   - **Properti & Dunia:** `server`, `factions`, `houses`, `housestorage`, `housestruct`, `furniture`, `businesses`, `business_employee`, `pumps`, `entrances`, `flat`, `flatroom`, `flat_furniture`, `flat_storage`, `flat_structure`, `flat_weapon`, `aparts`, `apartrooms`, `apartroom_storage`, `apartroom_weapon`, `garage`, `furnstore`, `furnobject`, `workshop`, `workshop_employe`, `farms`, `farm_employe`, `plantfarm`, `plants`, `bush_forager`, `lumber`, `jobs`, `cargo`, `crates`, `dropped`, `actor`, `atm`, `gates`, `lockers`, `garbage`, `speedcameras`, `tollgate`, `payphones`, `tags`, `objects`, `vendings`, `arrestpoints`, `maps`, `auction_queue`
