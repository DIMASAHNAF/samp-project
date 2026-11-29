/*==============================================================================
    Kajur Roleplay - Sidejob Kurir Paket (Kajur Express) + Daily Login & Quest
    Developer: hotwill
    Module: modules/kajur/sidejob_delivery.pwn

    Features:
      1. Sidejob Kurir Paket / Kajur Express (/kurir, /delivery)
         - Depot di Market/Unity Hub (1765.50, -1895.80, 13.56)
         - Auto-spawn motor Pizzaboy sementara bila jalan kaki di depot, atau pakai kendaraan sendiri
         - Tujuan random ke Rumah / Bisnis nyata di seluruh kota
         - Pembayaran dinamis berdasarkan jarak + bonus selesaikan 5 paket!
      2. Daily Login Reward (/daily) - Streak 7 Hari ($250 -> $2,500)
      3. Daily Quest / Misi Harian (/quest) - Persisted otomatis ke MySQL `kajur_daily`
==============================================================================*/

#if defined _KAJUR_DELIVERY_DAILY_INCLUDED
    #endinput
#endif
#define _KAJUR_DELIVERY_DAILY_INCLUDED

#define KURIR_DEPOT_X       1765.50
#define KURIR_DEPOT_Y       -1895.80
#define KURIR_DEPOT_Z       13.56
#define KURIR_MAX_ROUND     5

// --- Daily & Quest Data ---
static gDailyLoaded[MAX_PLAYERS] = {false, ...};
static gDailyLastDay[MAX_PLAYERS] = {0, ...};
static gDailyStreak[MAX_PLAYERS] = {0, ...};
static gQuestDay[MAX_PLAYERS] = {0, ...};
static gQuestDeliveries[MAX_PLAYERS] = {0, ...};
static gQuestPlayMins[MAX_PLAYERS] = {0, ...};
static gQuestClaimed1[MAX_PLAYERS] = {0, ...};
static gQuestClaimed2[MAX_PLAYERS] = {0, ...};

static const gDailyRewards[7] = {250, 400, 600, 850, 1100, 1500, 2500};
static gDailyPlayTimer = -1;

// --- Kurir Sidejob State ---
static bool:gKurirActive[MAX_PLAYERS] = {false, ...};
static gKurirVeh[MAX_PLAYERS] = {INVALID_VEHICLE_ID, ...};
static gKurirDone[MAX_PLAYERS] = {0, ...};
static Float:gKurirTarget[MAX_PLAYERS][3];
static gKurirPay[MAX_PLAYERS] = {0, ...};
static gKurirCooldown[MAX_PLAYERS] = {0, ...};

forward KajurCourier_OwnsVeh(vehid);
public KajurCourier_OwnsVeh(vehid)
{
    if (vehid < 1 || vehid >= MAX_VEHICLES) return 0;
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && gKurirActive[p] && gKurirVeh[p] == vehid) return 1;
    }
    return 0;
}

// Fallback delivery spots if Houses/Businesses are empty
static const Float:gKurirFallback[][3] = {
    {1481.03, -1769.12, 18.79},
    {1315.48, -898.65, 39.57},
    {2104.22, -1806.51, 13.55},
    {1199.21, -918.14, 43.12},
    {1833.42, -1842.50, 13.57},
    {1544.11, -1675.56, 13.55},
    {1177.26, -1323.82, 14.08}
};

// ========================= MYSQL DAILY PERSISTENCE =========================

static KajurDaily_EnsureDay(playerid)
{
    new today = gettime() / 86400;
    if (gQuestDay[playerid] != today) {
        gQuestDay[playerid] = today;
        gQuestDeliveries[playerid] = 0;
        gQuestPlayMins[playerid] = 0;
        gQuestClaimed1[playerid] = 0;
        gQuestClaimed2[playerid] = 0;
    }
    return today;
}

static KajurDaily_Load(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    new query[160];
    mysql_format(g_iHandle, query, sizeof(query), "SELECT * FROM `kajur_daily` WHERE `char_id` = '%d' LIMIT 1", PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, query, "KajurDaily_OnLoad", "dd", playerid, g_MysqlRaceCheck[playerid]);
    return 1;
}

forward KajurDaily_OnLoad(playerid, raceCheck);
public KajurDaily_OnLoad(playerid, raceCheck)
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid])
        return 0;

    if (cache_num_rows() > 0) {
        cache_get_value_int(0, "last_daily_day", gDailyLastDay[playerid]);
        cache_get_value_int(0, "streak", gDailyStreak[playerid]);
        cache_get_value_int(0, "quest_day", gQuestDay[playerid]);
        cache_get_value_int(0, "q_deliveries", gQuestDeliveries[playerid]);
        cache_get_value_int(0, "q_playmins", gQuestPlayMins[playerid]);
        cache_get_value_int(0, "q_claimed_1", gQuestClaimed1[playerid]);
        cache_get_value_int(0, "q_claimed_2", gQuestClaimed2[playerid]);
    } else {
        gDailyLastDay[playerid] = 0;
        gDailyStreak[playerid] = 0;
        gQuestDay[playerid] = gettime() / 86400;
        gQuestDeliveries[playerid] = 0;
        gQuestPlayMins[playerid] = 0;
        gQuestClaimed1[playerid] = 0;
        gQuestClaimed2[playerid] = 0;
    }
    KajurDaily_EnsureDay(playerid);
    gDailyLoaded[playerid] = true;
    return 1;
}

static KajurDaily_Save(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0 || !gDailyLoaded[playerid])
        return 0;

    new query[512];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_daily` (`char_id`, `last_daily_day`, `streak`, `quest_day`, `q_deliveries`, `q_playmins`, `q_claimed_1`, `q_claimed_2`) \
VALUES ('%d', '%d', '%d', '%d', '%d', '%d', '%d', '%d') \
ON DUPLICATE KEY UPDATE `last_daily_day`='%d', `streak`='%d', `quest_day`='%d', `q_deliveries`='%d', `q_playmins`='%d', `q_claimed_1`='%d', `q_claimed_2`='%d'",
        PlayerData[playerid][pID], gDailyLastDay[playerid], gDailyStreak[playerid], gQuestDay[playerid],
        gQuestDeliveries[playerid], gQuestPlayMins[playerid], gQuestClaimed1[playerid], gQuestClaimed2[playerid],
        gDailyLastDay[playerid], gDailyStreak[playerid], gQuestDay[playerid],
        gQuestDeliveries[playerid], gQuestPlayMins[playerid], gQuestClaimed1[playerid], gQuestClaimed2[playerid]
    );
    mysql_tquery(g_iHandle, query);
    return 1;
}

forward KajurDaily_PlayMinuteTick();
public KajurDaily_PlayMinuteTick()
{
    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !SQL_IsCharacterLogged(i) || !IsPlayerSpawned(i))
            continue;

        if (!gDailyLoaded[i] && PlayerData[i][pID] > 0) {
            KajurDaily_Load(i);
            continue;
        }

        KajurDaily_EnsureDay(i);
        gQuestPlayMins[i]++;
        if (gQuestPlayMins[i] == 15 && !gQuestClaimed2[i]) {
            ShowKajurToast(i, TOAST_SUCCESS, "MISI HARIAN SELESAI", "Misi Warga Aktif (15 menit) siap diklaim via /quest!", 5000);
        }
    }
    return 1;
}

// ========================= KURIR PAKET LOGIC =========================

static Kurir_AssignNextPoint(playerid)
{
    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);

    new Float:tx = 0.0, Float:ty = 0.0, Float:tz = 0.0;
    new bool:found = false;

    // Pick a random real exterior House in the map (tries up to 20 random draws)
    new houseCount = Iter_Count(Houses);
    if (houseCount > 0) {
        for (new tries = 0; tries < 20; tries++) {
            new hid = Iter_Random(Houses);
            if (Iter_Contains(Houses, hid) && HouseData[hid][houseExterior] == 0 && HouseData[hid][houseExteriorVW] == 0) {
                new Float:dist = GetPlayerDistanceFromPoint(playerid, HouseData[hid][housePos][0], HouseData[hid][housePos][1], HouseData[hid][housePos][2]);
                if (dist >= 180.0 && dist <= 2600.0) {
                    tx = HouseData[hid][housePos][0];
                    ty = HouseData[hid][housePos][1];
                    tz = HouseData[hid][housePos][2];
                    found = true;
                    break;
                }
            }
        }
    }

    if (!found) {
        new base = random(sizeof(gKurirFallback));
        for (new t = 0; t < sizeof(gKurirFallback); t++) {
            new idx = (base + t) % sizeof(gKurirFallback);
            if (GetPlayerDistanceFromPoint(playerid, gKurirFallback[idx][0], gKurirFallback[idx][1], gKurirFallback[idx][2]) >= 120.0) {
                tx = gKurirFallback[idx][0];
                ty = gKurirFallback[idx][1];
                tz = gKurirFallback[idx][2];
                found = true;
                break;
            }
        }
        if (!found) {
            tx = gKurirFallback[base][0];
            ty = gKurirFallback[base][1];
            tz = gKurirFallback[base][2];
        }
    }

    gKurirTarget[playerid][0] = tx;
    gKurirTarget[playerid][1] = ty;
    gKurirTarget[playerid][2] = tz;

    new Float:dist = GetPlayerDistanceFromPoint(playerid, tx, ty, tz);
    new pay = 120 + floatround(dist * 0.12);
    if (pay > 360) pay = 360;
    gKurirPay[playerid] = pay;

    SetPlayerCheckpoint(playerid, tx, ty, tz, 4.0);
    new loc[32];
    format(loc, sizeof(loc), "%s", GetLocation(tx, ty, tz));

    SendClientMessageEx(playerid, X11_LIGHTBLUE, "GREEN LINE EXPRESS: "WHITE"Antar paket (%d/%d) ke "YELLOW"%s "WHITE"(Jarak: %.0fm | Bayaran: "GREEN"$%d"WHITE").", gKurirDone[playerid] + 1, KURIR_MAX_ROUND, loc, dist, pay);
    ShowKajurToast(playerid, TOAST_INFO, "RUTE KURIR BARU", sprintf("Tujuan: %s (~g~$%d~w~)", loc, pay), 4500);
    return 1;
}

static Kurir_Stop(playerid, bool:notify = true)
{
    if (!gKurirActive[playerid])
        return 0;

    if (gKurirDone[playerid] > 0) gKurirCooldown[playerid] = gettime() + 60;
    gKurirActive[playerid] = false;
    gKurirDone[playerid] = 0;
    DisablePlayerCheckpoint(playerid);

    if (gKurirVeh[playerid] != INVALID_VEHICLE_ID && IsValidVehicle(gKurirVeh[playerid])) {
        CoreVehicles[gKurirVeh[playerid]][vehTemporary] = false;
        DestroyVehicle(gKurirVeh[playerid]);
    }
    gKurirVeh[playerid] = INVALID_VEHICLE_ID;

    if (notify) {
        SendCustomMessage(playerid, "GREEN LINE EXPRESS", "Pekerjaan kurir paket dihentikan.");
        ShowKajurToast(playerid, TOAST_INFO, "GREEN LINE EXPRESS", "Shift kurir selesai.", 3500);
    }
    return 1;
}

// ========================= DIALOGS & HUB =========================

forward Kajur_OpenDailyHub(playerid);
public Kajur_OpenDailyHub(playerid)
{
    if (!gDailyLoaded[playerid]) KajurDaily_Load(playerid);
    Dialog_Show(playerid, KDailyHub, DIALOG_STYLE_LIST, "Green Line Roleplay - Daily & Quest",
        ""YELLOW"Daily Login Reward (/daily)\n"CYAN"Misi Harian / Daily Quest (/quest)\n"GREEN"Sidejob Kurir Paket (/kurir)", "Pilih", "Tutup");
    return 1;
}

Dialog:KDailyHub(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    switch (listitem) {
        case 0: cmd_daily(playerid, "");
        case 1: cmd_quest(playerid, "");
        case 2: cmd_kurir(playerid, "info");
    }
    return 1;
}

Dialog:KQuestMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!gDailyLoaded[playerid]) return SendErrorMessage(playerid, "Data harian sedang dimuat dari server, coba lagi 1 detik.");
    KajurDaily_EnsureDay(playerid);

    if (listitem == 0) {
        if (gQuestClaimed1[playerid])
            return SendErrorMessage(playerid, "Hadiah Misi Kurir hari ini sudah kamu klaim!");
        if (gQuestDeliveries[playerid] < 3)
            return SendErrorMessage(playerid, "Selesaikan 3 pengantaran Kurir (/kurir start) dulu (%d/3).", gQuestDeliveries[playerid]);

        gQuestClaimed1[playerid] = 1;
        GiveMoney(playerid, 750);
        KajurDaily_Save(playerid);
        PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "HADIAH MISI DIKLAIM", "Kamu mendapatkan +$750 dari Misi Kurir Andal!", 5000);
        SendServerMessage(playerid, "[DAILY QUEST] Berhasil klaim "GREEN"$750 "WHITE"dari Misi Kurir Andal!");
    } else if (listitem == 1) {
        if (gQuestClaimed2[playerid])
            return SendErrorMessage(playerid, "Hadiah Misi Warga Aktif hari ini sudah kamu klaim!");
        if (gQuestPlayMins[playerid] < 15)
            return SendErrorMessage(playerid, "Kamu baru bermain %d/15 menit hari ini.", gQuestPlayMins[playerid]);

        gQuestClaimed2[playerid] = 1;
        GiveMoney(playerid, 500);
        KajurDaily_Save(playerid);
        PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "HADIAH MISI DIKLAIM", "Kamu mendapatkan +$500 dari Misi Warga Aktif!", 5000);
        SendServerMessage(playerid, "[DAILY QUEST] Berhasil klaim "GREEN"$500 "WHITE"dari Misi Warga Aktif!");
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    // Auto-create persistence table in database
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_daily` (\
            `char_id` INT(11) NOT NULL,\
            `last_daily_day` INT(11) NOT NULL DEFAULT 0,\
            `streak` INT(11) NOT NULL DEFAULT 0,\
            `quest_day` INT(11) NOT NULL DEFAULT 0,\
            `q_deliveries` INT(11) NOT NULL DEFAULT 0,\
            `q_playmins` INT(11) NOT NULL DEFAULT 0,\
            `q_claimed_1` TINYINT(4) NOT NULL DEFAULT 0,\
            `q_claimed_2` TINYINT(4) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    // Depot pickup & 3D text label at Los Santos Hub
    CreateDynamicPickup(1239, 23, KURIR_DEPOT_X, KURIR_DEPOT_Y, KURIR_DEPOT_Z, 0, 0);
    CreateDynamic3DTextLabel("[GREEN LINE EXPRESS - KURIR PAKET]\n"WHITE"Ketik "YELLOW"/kurir start "WHITE"untuk mulai mengantar paket!",
        COLOR_CLIENT, KURIR_DEPOT_X, KURIR_DEPOT_Y, KURIR_DEPOT_Z + 0.5, 10.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0);

    if (gDailyPlayTimer != -1) KillTimer(gDailyPlayTimer);
    gDailyPlayTimer = SetTimer("KajurDaily_PlayMinuteTick", 60000, true);

    print("[Green Line Module] Sidejob Kurir Paket + Daily Login & Daily Quest loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gDailyLoaded[playerid] = false;
    gDailyLastDay[playerid] = 0;
    gDailyStreak[playerid] = 0;
    gQuestDay[playerid] = 0;
    gQuestDeliveries[playerid] = 0;
    gQuestPlayMins[playerid] = 0;
    gQuestClaimed1[playerid] = 0;
    gQuestClaimed2[playerid] = 0;
    gKurirActive[playerid] = false;
    gKurirVeh[playerid] = INVALID_VEHICLE_ID;
    gKurirDone[playerid] = 0;
    gKurirPay[playerid] = 0;
    gKurirCooldown[playerid] = 0;
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (SQL_IsCharacterLogged(playerid) && !gDailyLoaded[playerid] && PlayerData[playerid][pID] > 0) {
        KajurDaily_Load(playerid);
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurDaily_Save(playerid);
    Kurir_Stop(playerid, false);
    gDailyLoaded[playerid] = false;
    return 1;
}

hook OnPlayerEnterCheckpoint(playerid)
{
    if (gKurirActive[playerid] && IsPlayerInRangeOfPoint(playerid, 6.0, gKurirTarget[playerid][0], gKurirTarget[playerid][1], gKurirTarget[playerid][2])) {
        new pay = gKurirPay[playerid];
        GiveMoney(playerid, pay);
        gKurirDone[playerid]++;

        KajurDaily_EnsureDay(playerid);
        gQuestDeliveries[playerid]++;
        KajurDaily_Save(playerid);

        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        SendCustomMessage(playerid, "GREEN LINE EXPRESS", "Paket diterima! Kamu dibayar "GREEN"$%d "WHITE"(%d/%d paket).", pay, gKurirDone[playerid], KURIR_MAX_ROUND);
        ShowKajurToast(playerid, TOAST_SUCCESS, "PAKET TERKIRIM", sprintf("Upah +$%d (%d/%d paket)", pay, gKurirDone[playerid], KURIR_MAX_ROUND), 3500);

        if (gQuestDeliveries[playerid] == 3 && !gQuestClaimed1[playerid]) {
            ShowKajurToast(playerid, TOAST_SUCCESS, "MISI KURIR SELESAI", "Klaim bonus $750 kamu di /quest!", 5000);
        }

        if (gKurirDone[playerid] >= KURIR_MAX_ROUND) {
            GiveMoney(playerid, 250);
            SQL_SaveCharacter(playerid);
            CallLocalFunction("KajurOnb_Advance", "dd", playerid, 5);
            PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
            SendCustomMessage(playerid, "GREEN LINE EXPRESS", "Luar biasa! Kamu menyelesaikan 1 ronde penuh dan dapat bonus "GREEN"+$250"WHITE"!");
            Kurir_Stop(playerid, false);
        } else {
            Kurir_AssignNextPoint(playerid);
        }
        return 1;
    }
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    if (gKurirActive[playerid]) Kurir_Stop(playerid, false);
    return 1;
}

hook OnVehicleDeath(vehicleid, killerid)
{
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && gKurirActive[p] && gKurirVeh[p] == vehicleid) {
            gKurirVeh[p] = INVALID_VEHICLE_ID;
            Kurir_Stop(p, true);
        }
    }
    return 1;
}

// ========================= COMMANDS =========================

forward KajurKurir_IsActive(playerid);
public KajurKurir_IsActive(playerid)
{
    return gKurirActive[playerid] ? 1 : 0;
}

CMD:kurir(playerid, params[])
{
    new sub[16];
    if (sscanf(params, "s[16]", sub))
        return SendSyntaxMessage(playerid, "/kurir [start/stop/gps/depot/info]");

    if (!strcmp(sub, "gps", true)) {
        if (!gKurirActive[playerid])
            return SendErrorMessage(playerid, "Kamu sedang tidak aktif bekerja sebagai Kurir.");
        SetPlayerCheckpoint(playerid, gKurirTarget[playerid][0], gKurirTarget[playerid][1], gKurirTarget[playerid][2], 4.5);
        ShowKajurToast(playerid, TOAST_INFO, "GPS KURIR DIPASANG", "Lokasi pengantaran paket aktif ditandai ulang di radar!", 3500);
        return 1;
    }

    if (!strcmp(sub, "depot", true)) {
        SetPlayerCheckpoint(playerid, KURIR_DEPOT_X, KURIR_DEPOT_Y, KURIR_DEPOT_Z, 3.0);
        SendCustomMessage(playerid, "GREEN LINE EXPRESS", "Lokasi Depot Green Line Express telah ditandai di map!");
        return 1;
    }
    if (!strcmp(sub, "info", true)) {
        Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "Green Line Express - Kurir Paket",
            ""WHITE"Sidejob modern mengantar paket ke rumah-rumah warga Los Santos!\n\n\
            "YELLOW"Cara Mulai:\n\
            "WHITE"1. Ketik "CYAN"/kurir depot"WHITE" untuk menuju Depot (atau langsung "CYAN"/kurir start"WHITE" pakai kendaraanmu).\n\
            2. Jika jalan kaki di dekat Depot, motor kurir "GREEN"Pizzaboy"WHITE" disiapkan gratis!\n\
            3. Antar "YELLOW"5 paket"WHITE" ke checkpoint untuk mendapat upah per paket + bonus ronde "GREEN"$250"WHITE".\n\
            4. Menyelesaikan 3 paket juga menuntaskan "CYAN"Misi Harian (/quest)"WHITE"!", "Tutup", "");
        return 1;
    }
    if (!strcmp(sub, "stop", true)) {
        if (!gKurirActive[playerid])
            return SendErrorMessage(playerid, "Kamu sedang tidak bekerja sebagai Kurir.");
        Kurir_Stop(playerid, true);
        return 1;
    }
    if (!strcmp(sub, "start", true)) {
        if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime] > 0)
            return SendErrorMessage(playerid, "Kamu tidak dapat memulai shift Kurir dalam kondisi saat ini.");
        if (gKurirActive[playerid])
            return SendErrorMessage(playerid, "Kamu sudah sedang mengantar paket! Gunakan /kurir stop untuk berhenti.");
        if (gettime() < gKurirCooldown[playerid])
            return SendErrorMessage(playerid, "Tunggu %d detik sebelum memulai ronde Kurir berikutnya.", gKurirCooldown[playerid] - gettime());
        if (!IsPlayerInRangeOfPoint(playerid, 25.0, KURIR_DEPOT_X, KURIR_DEPOT_Y, KURIR_DEPOT_Z))
            return SendErrorMessage(playerid, "Kamu harus berada di Depot Kurir Paket (/kurir depot) untuk memulai!");

        // On foot -> spawn temporary Pizzaboy; in vehicle -> must be driver of valid land motorized vehicle
        if (!IsPlayerInAnyVehicle(playerid)) {
            new Float:x, Float:y, Float:z, Float:a;
            GetPlayerPos(playerid, x, y, z);
            GetPlayerFacingAngle(playerid, a);
            new vid = CreateVehicle(448, x, y, z + 0.5, a, 1, 3, -1);
            if (vid == INVALID_VEHICLE_ID)
                return SendErrorMessage(playerid, "Gagal menyiapkan motor kurir (batas kendaraan server penuh).");
            CoreVehicles[vid][vehTemporary] = true;
            CoreVehicles[vid][vehFuel] = 100.0;
            PutPlayerInVehicle(playerid, vid, 0);
            SetEngineStatus(vid, 1);
            gKurirVeh[playerid] = vid;
        } else {
            if (GetPlayerState(playerid) != PLAYER_STATE_DRIVER)
                return SendErrorMessage(playerid, "Kamu harus menjadi pengemudi kendaraan!");
            new vid = GetPlayerVehicleID(playerid);
            new mdl = GetVehicleModel(vid);
            switch (mdl) {
                case 417, 425, 447, 460, 464, 465, 469, 476, 487, 488, 497, 501, 511..513, 519, 520, 548, 553, 563, 577, 592, 593,
                     430, 446, 452..454, 472, 473, 484, 493, 595, 481, 509, 510, 449, 537, 538, 569, 570, 590: {
                    return SendErrorMessage(playerid, "Jenis kendaraan ini (pesawat/heli/kapal/sepeda/kereta) tidak bisa dipakai untuk Kurir!");
                }
            }
            gKurirVeh[playerid] = INVALID_VEHICLE_ID;
        }

        gKurirActive[playerid] = true;
        gKurirDone[playerid] = 0;
        Kurir_AssignNextPoint(playerid);
        return 1;
    }
    return SendSyntaxMessage(playerid, "/kurir [start/stop/gps/depot/info]");
}

CMD:delivery(playerid, params[])
    return cmd_kurir(playerid, params);

CMD:daily(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pID] <= 0)
        return SendErrorMessage(playerid, "Kamu harus login terlebih dahulu.");

    if (!gDailyLoaded[playerid]) {
        KajurDaily_Load(playerid);
        return SendErrorMessage(playerid, "Data harian sedang dimuat dari server, coba lagi 1 detik.");
    }

    new today = gettime() / 86400;
    if (gDailyLastDay[playerid] == today) {
        ShowKajurToast(playerid, TOAST_WARNING, "DAILY LOGIN", "Kamu sudah klaim hadiah harian hari ini!", 3500);
        return SendErrorMessage(playerid, "Kamu sudah mengklaim Daily Login hari ini. Kembali lagi besok! (Streak: %d hari)", gDailyStreak[playerid]);
    }

    if (gDailyLastDay[playerid] == today - 1) {
        gDailyStreak[playerid]++;
        if (gDailyStreak[playerid] > 7) gDailyStreak[playerid] = 1;
    } else {
        gDailyStreak[playerid] = 1;
    }

    gDailyLastDay[playerid] = today;
    new reward = gDailyRewards[gDailyStreak[playerid] - 1];
    GiveMoney(playerid, reward);
    KajurDaily_Save(playerid);

    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("DAILY STREAK HARI %d", gDailyStreak[playerid]), sprintf("Selamat! Kamu dapat +$%d!", reward), 5500);
    SendServerMessage(playerid, "[DAILY LOGIN] Streak Hari ke-"YELLOW"%d/7"WHITE"! Kamu menerima hadiah "GREEN"$%d"WHITE".", gDailyStreak[playerid], reward);
    return 1;
}

CMD:quest(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pID] <= 0)
        return SendErrorMessage(playerid, "Kamu harus login terlebih dahulu.");

    if (!gDailyLoaded[playerid]) {
        KajurDaily_Load(playerid);
        return SendErrorMessage(playerid, "Data misi harian sedang dimuat dari server, coba lagi 1 detik.");
    }
    KajurDaily_EnsureDay(playerid);

    new s1[32], s2[32];
    if (gQuestClaimed1[playerid]) format(s1, sizeof(s1), GREEN"[SELESAI]");
    else if (gQuestDeliveries[playerid] >= 3) format(s1, sizeof(s1), YELLOW"[SIAP KLAIM]");
    else format(s1, sizeof(s1), WHITE"%d / 3 Paket", gQuestDeliveries[playerid]);

    if (gQuestClaimed2[playerid]) format(s2, sizeof(s2), GREEN"[SELESAI]");
    else if (gQuestPlayMins[playerid] >= 15) format(s2, sizeof(s2), YELLOW"[SIAP KLAIM]");
    else format(s2, sizeof(s2), WHITE"%d / 15 Menit", gQuestPlayMins[playerid]);

    new body[512];
    format(body, sizeof(body),
        "Misi Harian\tProgress\tHadiah\n\
        Kurir Andal (Antar 3 Paket /kurir)\t%s\t"GREEN"$750\n\
        Warga Aktif (Online 15 Menit)\t%s\t"GREEN"$500",
        s1, s2
    );
    Dialog_Show(playerid, KQuestMenu, DIALOG_STYLE_TABLIST_HEADERS, "Green Line Roleplay - Misi Harian", body, "Klaim", "Tutup");
    return 1;
}
