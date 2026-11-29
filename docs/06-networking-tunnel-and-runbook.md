# 06. Topologi Jaringan, Proteksi IP Publik & Runbook Operasional (Playit.gg & Systemd)

Dokumen ini mencatat arsitektur jaringan, sistem proteksi IP publik, konfigurasi tunnel Playit.gg, dan prosedur operasional standar (SOP / Runbook) untuk server SA-MP **Green Line Roleplay (`GL:RP 3.0.0`)**.

---

## 1. Topologi Jaringan & Proteksi IP Publik (Anti-Leak & Anti-DDoS)

### Mengapa IP WAN Tidak Boleh Dibagikan Langsung?
Server ini beroperasi pada infrastruktur pribadi berbasis **Proxmox VE (PVE)** di belakang koneksi ISP rumahan/kantor (Telkom Indonesia).
- **IP Publik WAN (ISP):** `[ISP_WAN_IP_PROTECTED]` *(DILARANG dibagikan ke publik/pemain)*.
- **Risiko jika IP WAN bocor/di-forward:**
  1. Serangan DDoS UDP Amplification / Flood langsung menghantam modem/router ISP, mengakibatkan seluruh koneksi internet rumah/kantor mati total.
  2. Doxing dan risiko keamanan terhadap perangkat lain di LAN (`192.168.99.x`).

### Arsitektur Aliran Trafik (Tunnel Layer & Sinkronisasi Port Enkripsi SA-MP)
> **PENTING (Sebab-Akibat `samp_netencr`):** SA-MP 0.3.7 mengenkripsi seluruh paket game client (`gta_sa.exe`) menggunakan **nomor port tujuan** yang dilihat oleh client (`samp_netencr`). Karena Playit memberikan port publik **`20838`**, maka `server.cfg` **WAJIB** menggunakan **`port 20838`** (dan `conncookies 1`) agar kunci dekripsi server cocok dengan client. Jika Playit masih mengarahkan ke port lokal `7777`, aturan `nftables` (`ip samp_nat`) otomatis meneruskan `127.0.0.1:7777` $\rightarrow$ `127.0.0.1:20838`.

```
[ Pemain Luar / Internet ]
           │
           ▼  (UDP 20838 - Paket game dienkripsi client dengan kunci port 20838)
[ Playit.gg Global Edge Anycast (Singapore) ]  <-- Proteksi Anti-DDoS & IP Masking
  IP: 147.185.221.218:20838 / stallion-dumped.tun.ply.gg:20838
           │
           ▼  (Terkoneksi via Playit Encrypted Tunnel)
[ Server Linux Debian 12 (10.200.1.44) ]
   ├── playit.service  (Menerima UDP dari tunnel -> forward ke 127.0.0.1:7777)
   │        │
   │        ▼  (nftables DNAT: 127.0.0.1:7777 <-> 127.0.0.1:20838)
   ├── samp.service    (samp03svr - listening di UDP port 20838, dekripsi kunci 20838 OK!)
   │        │
   │        ▼  (TCP 127.0.0.1:3306)
   └── mariadb.service (Database `sengper` - 136 tabel)
```

---

## 2. Informasi Endpoint & Kredensial Layanan

| Komponen | Parameter | Nilai / Konfigurasi |
|---|---|---|
| **Alamat Publik Pemain (Aman)** | **IP & Port Playit** | **`147.185.221.218:20838`** *(Rekomendasi di SA-MP Launcher)* |
| | **Domain Host Playit** | **`stallion-dumped.tun.ply.gg:20838`** |
| **Akses Lokal / Internal Admin** | **IP Privat PVE** | `10.200.1.44:20838` *(Hanya untuk PC di subnet internal, ikuti port `server.cfg`)* |
| **Layanan SA-MP** | **Systemd Unit** | `samp.service` |
| | **User Runtime** | `samp:samp` (non-root) |
| | **Direktori Server** | `/home/samp/server` |
| | **Port Lokal** | UDP `20838` (bind: `0.0.0.0:20838`, `conncookies 1`) |
| **NAT Port Lokal** | **nftables (`/etc/nftables.conf`)** | `ip samp_nat` meneruskan `127.0.0.1:7777` $\rightarrow$ `127.0.0.1:20838` |
| **Layanan Tunnel Playit** | **Systemd Unit** | `playit.service` |
| | **Konfigurasi** | `/etc/playit/playit.toml` |
| | **Log File** | `/var/log/playit/playit.log` |
| | **Agent ID** | `6b445afb-41ca-4852-ad96-2192dec63dce` |
| **Layanan Database** | **Systemd Unit** | `mariadb.service` (MariaDB 10.11 LTS) |
| | **Database Name** | `sengper` |
| | **User Gamemode** | `root` (password: `""`, `mysql_native_password` via localhost / 127.0.0.1) |
| | **User Bot & App** | `samp` (password di `.env` eksternal `/home/samp/bot/.env`) |
| **Discord UCP Bot** | **Systemd Unit** | `kajur-bot.service` (`discord.py` 2.x, Slash Commands + Persistent Buttons, tema Neon Green `#39FF14`) |
| | **Direktori & Env** | `/home/samp/bot/` (`bot.py`, `db.py`, `samp_query.py`, `.env` chmod 600, prefix token `GLRP-`) |
| | **Bot & Guild** | `xenn#0100` (`1067447910230396969`) di Guild `1123134261424308265` |
| | **Channel & Role** | Panel Utama `#🌐・ucp` (`1576322249219117176`), Role UCP (`1138407892882571344`) + Citizen (`1131908716355137596`) |
| **Linux Compiler** | **Script Build** | `/home/samp/server/compile-linux.sh` (`pawncc` 3.10.10, 0 error) |

---

## 3. Aturan Wajib untuk Agent / Developer Selanjutnya

1. **JANGAN PERNAH Membocorkan IP Publik ISP kepada Pemain:**
   - Selalu berikan alamat **`147.185.221.218:20838`** atau `stallion-dumped.tun.ply.gg:20838`.
2. **JANGAN Menjalankan Binary `./samp03svr` Manual di Terminal jika Service Aktif:**
   - Server SA-MP sudah berjalan sebagai systemd service (`samp.service`).
   - Menjalankannya dobel di terminal akan menyebabkan error *Address already in use* (Port 7777 bind fail).
   - Gunakan selalu perintah systemd: `systemctl [start|stop|restart|status] samp`.
3. **Pastikan Service Playit Berjalan Bersamaan dengan SA-MP:**
   - Jika `samp.service` aktif tetapi `playit.service` mati, pemain luar tidak akan bisa konek.
   - Cek dengan `systemctl status playit samp`.

---

## 4. Runbook Operasional (Cheat Sheet Perintah)

### A. Pengelolaan Server SA-MP (`samp.service`)
```bash
# Cek status server SA-MP
systemctl status samp --no-pager

# Restart server (misal setelah compile gamemode rrp.amx)
systemctl restart samp

# Matikan server
systemctl stop samp

# Nyalakan server
systemctl start samp

# Pantau log SA-MP secara realtime
tail -f /home/samp/server/server_log.txt
```

### B. Pengelolaan Tunnel Playit (`playit.service`)
```bash
# Cek status tunnel Playit
systemctl status playit --no-pager

# Cek status detail tunnel & IPC
playit status

# Restart tunnel jika koneksi luar putus
systemctl restart playit

# Pantau log Playit
tail -f /var/log/playit/playit.log
```

### C. Pengelolaan Discord UCP Bot (`kajur-bot.service`)
Bot Discord UCP dijalankan secara terpisah menggunakan Python (`discord.py` 2.x) agar aman dari SQL Injection, mendukung Slash Commands + Tombol Interaktif, dan tidak bergantung pada plugin lama `discord-connector.so`.

```bash
# Cek status & log Discord bot
systemctl status kajur-bot --no-pager
journalctl -u kajur-bot -n 50 --no-pager

# Restart bot (misal setelah ubah token/konfigurasi di /home/samp/bot/.env)
systemctl restart kajur-bot
```

- **Alur Login & Pembuatan Karakter Terintegrasi (Code-First -> Password-Second):**
  1. Pemain klik **Daftar UCP** / `/createucp` di `#🌐・ucp` (`1576322249219117176`) dan menerima **Kode Verifikasi DM (`GLRP-XXXXXX`)**.
  2. Masuk ke SA-MP (`Green Line Roleplay`) -> masukkan **Kode Verifikasi DM** terlebih dahulu (`PutCode`) -> buat **Password Baru** + konfirmasi (`RegisterScreen` / `KonfirmasiPassword`) -> langsung masuk ke Menu Karakter.
  3. Karakter baru langsung masuk ke UI Creator modern (`modules/kajur/char_creator_ui.pwn`) dengan panel kanan klik-langsung (Gender, Tanggal Lahir, Negara Asal, Selector Skin `< PREV | PUTAR | NEXT >`, dan `SELESAI & MASUK KOTA`).
- **Command Utama Pemain (Discord):** `/createucp`, `/register`, `/resendcode`, `/cekucp`, `/refundrole`, `/resetpass`, `/status`, `/donate`, `/hero`, serta tombol interaktif pada panel `#🌐・ucp` (`1576322249219117176`).
- **Command Admin Discord (`Administrator` only):** `/panelucp`, `/adminucp [cek|whitelist|unlink|delete]`, `/paneldonate`, `/admindonate [createcode|listcodes|logs]`, `/setstatuschannel`, `/servernotif`.
- **Notifikasi Status Server & Auto-Restart 12 Jam:**
  - `samp-autorestart.timer` + `/usr/local/bin/glrp-autorestart.sh` otomatis me-restart `samp.service` setiap **06:00 WIB & 18:00 WIB** (didahului countdown in-game 10/5/1 menit + `SaveAll()`).
  - `kajur-bot` memonitor status server (`server_state.json`) dan otomatis mengirim embed **Pintu GreenLine #1 Terbuka / Ditutup** ke channel `#🟢・bmkg・server` (`1131880127396069396`).
- **Sistem SampVoice v3.1, Walkie-Talkie HT TextDraw & Baterai (`modules/kajur/voice_radio_system.pwn` + `radio_ht_ui.pwn`):**
  - Plugin `sampvoice.so` (PC + Android, bitrate `6000 bps`, mode `Voice + Ketik`) — tombol `B` proximity voice (`/vmode`), tombol `Z` PTT radio (`/wt`), `/voice`, `/vmute`. Note: `sampvoice.so` membuka socket UDP voice terpisah (port dinamis saat startup; untuk pemain eksternal via Playit membutuhkan tunnel UDP tambahan apabila port dinamis ingin diteruskan ke internet).
  - **HT TextDraw Realistis (`/ht` / `/radio`):** Pertama kali status radio **OFF**; klik kenop pemutar **`ON/OFF`** di sebelah antena untuk menyalakan. Dilengkapi keypad numerik (`0-9`, `CLR`, `OK`), kenop voice, tombol `BAT+`, serta item fisik **`Portable Radio`** (`$120`) & **`Baterai HT`** (`$35`, tahan hingga **10 jam** aktif / -1% tiap 6 menit) yang tersedia di 24/7 Market, Gas Mart, Elektronik, dan Starter Pack warga baru.
  - Radio berjenjang: Publik (`1-899`), Goodside Faction (`911/912` SAPD, `992` SAFD, `1922` GOV, `123` News, `789` SAGS, `900` Joint), Badside/Family (`1000-1999`, gratis Leader Gang + PIN), Custom Private Donate (`2000-9999`, 250 Gold via `/donate` + PIN) — `/freq`, `/setfreq`, `/channel`, `/pr`, `/wt`, `/delradio`.
- **Terminal Bursa Saham `GREEN LINE EX` (`modules/kajur/greenline_exchange.pwn`):**
  - UI Terminal Bursa tema Neon Green dengan Candlestick Chart, Order Book, Recent Trades Live Feed, serta Order Market & Limit (`/trading`, `/stock`, `/exchange`) dengan penyimpanan dompet persisten di tabel `kajur_exchange_wallets`.
- **8 Fitur Gameplay & 6 Mapping Adaptasi Nexora (Full Rebrand Green Line):**
  - **8 Fitur (`greenline_atm_hack.pwn` & `greenline_nexora_pack.pwn`):**
    1. ATM Hack Circuit Override 4x4 (`/bobolatm`, `/hackatm` — butuh `Lockpick`, alert SAPD)
    2. Tackle RP (`/tackle`, `/tk` — menjatuhkan target dari jarak dekat)
    3. SAPD Beanbag Shotgun Non-Lethal (`/beanbag`, `/bb` — peluru karet stun 6 detik)
    4. Green Line Lucky Gacha (`/gacha` — Silver Crate & Neon VIP Crate)
    5. Dadu RP & Duel Taruhan (`/dadu`, `/terimadadu` — taruhan $100-$100,000)
    6. Anti-RK Protection (deteksi kembali ke TKP kematian & balas dendam + peringatan Admin)
    7. City CCTV Surveillance Network (`/cctv`, `/addcctv`, `/delcctv` — tabel `kajur_cctv` dengan 6 kamera default LS)
    8. Los Santos Treasure Hunt (`/treasure`, `/spawntreasure` — event otomatis per 60 menit)
  - **6 Mapping Rebranded (`modules/mapping/greenline_nexora_maps.pwn`):** Spawn Bandara LSIA (Welcome Green Line), Vinewood 3D Landmark Sign (`GREEN LINE`), Area Kampus LS, Caffe Santa Maria, Panggung Konser Verona, dan Pasar Modern LS.
- **Sistem Donasi In-Game & Limited "THE HERO" (`modules/kajur/donate_system.pwn` + `the_hero_system.pwn`):**
  - Kurs baru: **1 Gold = Rp 200** (UI minimalis bersih).
  - **Paket Limited THE HERO (`2.500 Gold` / `Rp 500.000`, maks 5 slot aktif, probation 30 hari):** Bonus VIP Lv.4 + 1.000 Gold + 2 Gate + 2 Mapping + 1 CN, akses mini-admin terbatas saat `/heroduty` ON (`/herospec`, `/herogoto`, `/herofix`, `/herostuck`, `/heroasks`, `/heroans`, `/hc`, `/heroreport`). Berkelakuan baik berpeluang dipromosikan Admin resmi (`/heropromote`), 3 Strike = Cabut permanen (`/herostrike`, `/herorevoke`, `/herolist`).
  - **Pemain:** `/donate` (`/donasi`, `/donatestore`, `/usegold`), `/changename` (`/cn`), `/claimdonate [GLD-XXXXXX]`, `/vip`, `/goldstore`, `/vipcontact`, `/hero`.
  - **Admin:** `/givedonate [id] [gold/vip/house/veh/cn/gate/mapping/hero] [nilai] [hari]`, `/createdonatecode`, `/donatehistory`, `/setvip`, `/finegold`.
- **Sistem Gate Dinamis (`modules/dynamic/gate/`):**
  - **Admin:** `/creategate`, `/editgate`, `/deletegate`, `/gatemenu` (support preset model / custom model ID, 3D position editor, dan Kode PIN).
  - **Pemain:** `/gate [opt:kode]` atau tombol `N` / `H` / `C`.

### D. Kompilasi Gamemode di Linux (`compile-linux.sh`)
```bash
# Kompilasi rrp.pwn -> rrp.amx memakai pawncc 3.10.10 (tanpa -Z+)
/home/samp/server/compile-linux.sh

# Setelah sukses 0 error, restart SA-MP server
systemctl restart samp
```

### E. Pengelolaan Database MariaDB
```bash
# Cek status database
systemctl status mariadb --no-pager

# Masuk ke CLI database sengper
mariadb -u root sengper

# Backup database manual ke folder resmi
mariadb-dump -u root sengper | gzip > /home/samp/backups/sengper-$(date +%Y%m%d-%H%M).sql.gz
```

### F. Skrip Verifikasi Cepat (Healthcheck SA-MP Query Packet)
Gunakan perintah satu baris ini untuk memverifikasi apakah server lokal dan tunnel publik merespons query SA-MP:

```bash
# 1. Tes query SA-MP lokal (127.0.0.1:7777)
python3 -c "
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(2.0)
s.sendto(b'SAMP\x7f\x00\x00\x01\x61\x1ei', ('127.0.0.1', 7777))
print('Local SA-MP OK:', s.recvfrom(1024)[0][11:])"

# 2. Tes query SA-MP via tunnel publik Playit (147.185.221.218:20838)
python3 -c "
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(3.0)
s.sendto(b'SAMP\x93\xb9\xdd\xda\x66\x51i', ('147.185.221.218', 20838))
print('Public Tunnel OK:', s.recvfrom(1024)[0][11:])"
```

---

## 5. Troubleshooting Cepat

| Gejala | Penyebab Umum | Solusi |
|---|---|---|
| SA-MP Launcher `(Retrieving info...)` di alamat Playit | `playit.service` mati atau `samp.service` mati | Cek `systemctl status playit samp`, restart yang mati. |
| Server crash saat start | Port bentrok atau dependensi 32-bit hilang | Cek `tail -n 50 /home/samp/server/server_log.txt`. Pastikan tidak ada binary `samp03svr` yang berjalan di background di luar systemd (`killall -9 samp03svr && systemctl restart samp`). |
| MySQL error `Access denied` | Kredensial DB berubah | Pastikan user `root@localhost` dan `root@127.0.0.1` memakai `mysql_native_password` kosong (`mariadb -u root sengper`). |
| Perubahan kode Pawn tidak berefek | Lupa recompile `rrp.pwn` -> `rrp.amx` | Compile gamemode terlebih dahulu, pastikan 0 errors, baru jalankan `systemctl restart samp`. |
