/*==============================================================================
    Kajur Roleplay - Los Santos Gang Turf War & Street Mugging RP
    Developer: hotwill
    Module: modules/kajur/badside_turf.pwn

    Features:
      - 6 Los Santos GangZone Turfs (Ganton, Idlewood, East LS, Jefferson,
        Willowfield, El Corona) persisted in MySQL `kajur_turfs`
      - Direct Economic Synergy with Street Dealer (`street_dealer.pwn`):
          * Selling drugs to Street Buyers inside YOUR Gang's Turf grants
            +15% higher payout & -5% LSPD dispatch risk via KajurTurf_GetBonus()
      - /turf: Interactive list of all 6 LS Turfs (click to set GPS waypoint!)
      - /claimturf: Gang capture (3-minute flashing GangZone war, 30-min
        protection cooldown, live alerts to rival Gangs & LSPD)
      - /resetturf [0-5/all]: Admin Lv 6+ reset tool
      - /rampok [playerid]: Realistic Street Mugging RP (requires weapon in hand,
        non-Greenzone, target handsup/cuffed/injured, anti-newbie <Lv2, max 35%
        cash capped at $1,200, robber 5m CD & victim 10m CD)
==============================================================================*/

#if defined _KAJUR_TURF_INC
    #endinput
#endif
#define _KAJUR_TURF_INC

#define MAX_KAJUR_TURFS         6
#define KTURF_CAPTURE_SEC       180     // 3 menit perebutan turf
#define KTURF_PROTECT_SEC       1800    // 30 menit proteksi pasca direbut

#define KMUG_ROBBER_CD          300     // 5 menit cooldown perampok
#define KMUG_VICTIM_CD          600     // 10 menit proteksi korban
#define KMUG_MAX_TAKE           1200    // Maksimal $1,200 per rampok (ekonomi dolar kecil)

enum E_KAJUR_TURF {
    tfName[28],
    Float:tfMinX,
    Float:tfMinY,
    Float:tfMaxX,
    Float:tfMaxY,
    tfZoneID,
    tfOwnerSQLID,
    tfOwnerName[48],
    tfColor,
    tfProtectUntil,
    bool:tfCapturing,
    tfCapturerID,
    tfCapturerFacIdx,
    tfCaptureRem
};

static gTurfs[MAX_KAJUR_TURFS][E_KAJUR_TURF];
static gTurfTimer = -1;

// Street Mugging cooldowns
static gMug_RobberCD[MAX_PLAYERS] = {0, ...};
static gMug_VictimCD[MAX_PLAYERS] = {0, ...};

static const gTurfDefaults[MAX_KAJUR_TURFS][28] = {
    "Ganton",
    "Idlewood",
    "East Los Santos",
    "Jefferson",
    "Willowfield",
    "El Corona"
};

static const Float:gTurfBounds[MAX_KAJUR_TURFS][4] = {
    {2220.0, -1845.0, 2545.0, -1620.0}, // 0: Ganton
    {1820.0, -1850.0, 2220.0, -1620.0}, // 1: Idlewood
    {2220.0, -1620.0, 2630.0, -1350.0}, // 2: East Los Santos
    {2010.0, -1450.0, 2220.0, -1100.0}, // 3: Jefferson
    {2190.0, -2140.0, 2560.0, -1845.0}, // 4: Willowfield
    {1690.0, -2160.0, 2190.0, -1850.0}  // 5: El Corona
};

// ========================= HELPERS =========================

static bool:KajurTurf_InGreenzone(playerid)
{
    for (new j = 0; j < MAX_GREENZONE; j++) {
        if (IsPlayerInDynamicArea(playerid, GreenZoneArea[j]))
            return true;
    }
    return false;
}

static KajurTurf_GetZoneColor(idx)
{
    if (gTurfs[idx][tfOwnerSQLID] <= 0)
        return 0x4D7C5E77; // Netral slate

    new rgb = (gTurfs[idx][tfColor] & 0xFFFFFF00);
    if (rgb == 0 || rgb == 0xFFFFFF00)
        return 0xE11D4888; // Default crimson gang turf

    return (rgb | 0x88);
}

static KajurTurf_FindPlayerTurf(playerid)
{
    if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0)
        return -1;

    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);

    for (new i = 0; i < MAX_KAJUR_TURFS; i++) {
        if (x >= gTurfs[i][tfMinX] && x <= gTurfs[i][tfMaxX] && y >= gTurfs[i][tfMinY] && y <= gTurfs[i][tfMaxY])
            return i;
    }
    return -1;
}

static KajurTurf_Save(idx)
{
    if (idx < 0 || idx >= MAX_KAJUR_TURFS) return 0;

    new escName[64], q[256];
    mysql_escape_string(gTurfs[idx][tfOwnerName], escName, sizeof(escName));
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_turfs` (`turf_id`,`faction_sqlid`,`owner_name`,`color`) VALUES (%d,%d,'%s',%d) ON DUPLICATE KEY UPDATE `faction_sqlid`=%d, `owner_name`='%s', `color`=%d",
        idx, gTurfs[idx][tfOwnerSQLID], escName, gTurfs[idx][tfColor],
        gTurfs[idx][tfOwnerSQLID], escName, gTurfs[idx][tfColor]);
    mysql_tquery(g_iHandle, q);
    return 1;
}

static KajurTurf_RefreshAllZones()
{
    for (new i = 0; i < MAX_KAJUR_TURFS; i++) {
        if (gTurfs[i][tfZoneID] == -1) continue;
        GangZoneShowForAll(gTurfs[i][tfZoneID], KajurTurf_GetZoneColor(i));
        if (gTurfs[i][tfCapturing]) {
            GangZoneFlashForAll(gTurfs[i][tfZoneID], 0xEF4444AA);
        } else {
            GangZoneStopFlashForAll(gTurfs[i][tfZoneID]);
        }
    }
    return 1;
}

static KajurTurf_ShowForPlayer(playerid)
{
    for (new i = 0; i < MAX_KAJUR_TURFS; i++) {
        if (gTurfs[i][tfZoneID] == -1) continue;
        GangZoneShowForPlayer(playerid, gTurfs[i][tfZoneID], KajurTurf_GetZoneColor(i));
        if (gTurfs[i][tfCapturing]) {
            GangZoneFlashForPlayer(playerid, gTurfs[i][tfZoneID], 0xEF4444AA);
        }
    }
    return 1;
}

// Called by street_dealer.pwn via CallLocalFunction("KajurTurf_GetBonus", "d", playerid)
// Returns 1 if player is a Gang member currently standing inside THEIR OWN Gang's Turf!
forward KajurTurf_GetBonus(playerid);
public KajurTurf_GetBonus(playerid)
{
    if (!IsPlayerConnected(playerid) || GetFactionType(playerid) != FACTION_GANG)
        return 0;

    new fid = PlayerData[playerid][pFaction];
    if (fid < 0 || fid >= MAX_FACTIONS || !FactionData[fid][factionExists])
        return 0;

    new tidx = KajurTurf_FindPlayerTurf(playerid);
    if (tidx == -1) return 0;

    if (gTurfs[tidx][tfOwnerSQLID] > 0 && gTurfs[tidx][tfOwnerSQLID] == FactionData[fid][factionID])
        return 1;

    return 0;
}

// ========================= TURF CAPTURE TICK (1s) =========================

forward KajurTurf_Tick();
public KajurTurf_Tick()
{
    for (new i = 0; i < MAX_KAJUR_TURFS; i++) {
        if (!gTurfs[i][tfCapturing]) continue;

        new p = gTurfs[i][tfCapturerID];
        new bool:valid = true;

        if (!IsPlayerConnected(p) || !IsPlayerSpawned(p) || PlayerData[p][pInjured] || PlayerData[p][pCuffed]) {
            valid = false;
        } else if (KajurTurf_FindPlayerTurf(p) != i) {
            valid = false;
        }

        if (!valid) {
            gTurfs[i][tfCapturing] = false;
            gTurfs[i][tfCapturerID] = INVALID_PLAYER_ID;
            gTurfs[i][tfCapturerFacIdx] = -1;
            gTurfs[i][tfCaptureRem] = 0;
            GangZoneStopFlashForAll(gTurfs[i][tfZoneID]);
            GangZoneShowForAll(gTurfs[i][tfZoneID], KajurTurf_GetZoneColor(i));

            if (IsPlayerConnected(p)) {
                ShowKajurToast(p, TOAST_ERROR, "REBUT TURF GAGAL", sprintf("Kamu keluar/tumbang dari zona %s!", gTurfs[i][tfName]), 4000);
            }
            foreach (new m : Player) {
                if (IsPlayerConnected(m) && (GetFactionType(m) == FACTION_GANG || (GetFactionType(m) == FACTION_POLICE && PlayerData[m][pOnDuty]))) {
                    SendClientMessageEx(m, X11_LIGHTBLUE, "[TURF WAR] "WHITE"Upaya perebutan wilayah "YELLOW"%s "WHITE"gagal / dibatalkan!", gTurfs[i][tfName]);
                }
            }
            continue;
        }

        gTurfs[i][tfCaptureRem]--;
        if (gTurfs[i][tfCaptureRem] > 0) {
            if (gTurfs[i][tfCaptureRem] % 5 == 0 || gTurfs[i][tfCaptureRem] <= 10) {
                GameTextForPlayer(p, sprintf("~r~MENGUASAI %s~n~~w~Tahan posisi: ~y~%d detik", gTurfs[i][tfName], gTurfs[i][tfCaptureRem]), 2200, 3);
            }
            continue;
        }

        // CAPTURE COMPLETE!
        new fid = gTurfs[i][tfCapturerFacIdx];
        gTurfs[i][tfCapturing] = false;
        gTurfs[i][tfCapturerID] = INVALID_PLAYER_ID;
        gTurfs[i][tfCapturerFacIdx] = -1;
        gTurfs[i][tfCaptureRem] = 0;

        if (fid >= 0 && fid < MAX_FACTIONS && FactionData[fid][factionExists]) {
            gTurfs[i][tfOwnerSQLID] = FactionData[fid][factionID];
            format(gTurfs[i][tfOwnerName], 48, "%s", FactionData[fid][factionName]);
            gTurfs[i][tfColor] = FactionData[fid][factionColor];
            gTurfs[i][tfProtectUntil] = gettime() + KTURF_PROTECT_SEC;
            KajurTurf_Save(i);

            GangZoneStopFlashForAll(gTurfs[i][tfZoneID]);
            GangZoneShowForAll(gTurfs[i][tfZoneID], KajurTurf_GetZoneColor(i));

            PlayerPlaySound(p, 5201, 0.0, 0.0, 0.0);
            ShowKajurToast(p, TOAST_SUCCESS, "TURF DIKUASAI!", sprintf("%s kini milik %s! (+15%% Jual Barham)", gTurfs[i][tfName], gTurfs[i][tfOwnerName]), 5500);

            foreach (new m : Player) {
                if (IsPlayerConnected(m) && (GetFactionType(m) == FACTION_GANG || (GetFactionType(m) == FACTION_POLICE && PlayerData[m][pOnDuty]))) {
                    SendClientMessageEx(m, X11_TOMATO_1, "[TURF WAR] "YELLOW"%s "WHITE"resmi menguasai wilayah "GREEN"%s"WHITE"! (Bonus +15%% Deal & -5%% Risiko LSPD)", gTurfs[i][tfOwnerName], gTurfs[i][tfName]);
                }
            }
        }
    }
    return 1;
}

// ========================= MYSQL LOADERS & HOOKS =========================

forward KajurTurf_DelayLoad();
public KajurTurf_DelayLoad()
{
    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_turfs`", "KajurTurf_OnLoad");
    return 1;
}

forward KajurTurf_OnLoad();
public KajurTurf_OnLoad()
{
    new rows = cache_num_rows();
    for (new r = 0; r < rows; r++) {
        new tid;
        cache_get_value_int(r, "turf_id", tid);
        if (tid < 0 || tid >= MAX_KAJUR_TURFS) continue;

        cache_get_value_int(r, "faction_sqlid", gTurfs[tid][tfOwnerSQLID]);
        cache_get_value_name(r, "owner_name", gTurfs[tid][tfOwnerName], 48);
        cache_get_value_int(r, "color", gTurfs[tid][tfColor]);
    }
    KajurTurf_RefreshAllZones();
    printf("*** [GL:RP Gang Turf] %d Los Santos Turf Zone(s) initialized (%d DB records).", MAX_KAJUR_TURFS, rows);
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    for (new i = 0; i < MAX_KAJUR_TURFS; i++) {
        format(gTurfs[i][tfName], 28, "%s", gTurfDefaults[i]);
        gTurfs[i][tfMinX] = gTurfBounds[i][0];
        gTurfs[i][tfMinY] = gTurfBounds[i][1];
        gTurfs[i][tfMaxX] = gTurfBounds[i][2];
        gTurfs[i][tfMaxY] = gTurfBounds[i][3];
        gTurfs[i][tfOwnerSQLID] = 0;
        format(gTurfs[i][tfOwnerName], 48, "Netral");
        gTurfs[i][tfColor] = 0;
        gTurfs[i][tfProtectUntil] = 0;
        gTurfs[i][tfCapturing] = false;
        gTurfs[i][tfCapturerID] = INVALID_PLAYER_ID;
        gTurfs[i][tfCapturerFacIdx] = -1;
        gTurfs[i][tfCaptureRem] = 0;
        gTurfs[i][tfZoneID] = GangZoneCreate(gTurfBounds[i][0], gTurfBounds[i][1], gTurfBounds[i][2], gTurfBounds[i][3]);
    }

    mysql_tquery(g_iHandle, "CREATE TABLE IF NOT EXISTS `kajur_turfs` (`turf_id` INT NOT NULL PRIMARY KEY, `faction_sqlid` INT NOT NULL DEFAULT 0, `owner_name` VARCHAR(48) NOT NULL DEFAULT 'Netral', `color` INT NOT NULL DEFAULT 0)");
    SetTimer("KajurTurf_DelayLoad", 1700, false);

    if (gTurfTimer != -1) KillTimer(gTurfTimer);
    gTurfTimer = SetTimer("KajurTurf_Tick", 1000, true);
    print("[Green Line Module] Los Santos Gang Turf War & Street Mugging RP loaded.");
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    KajurTurf_ShowForPlayer(playerid);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gMug_RobberCD[playerid] = 0;
    gMug_VictimCD[playerid] = 0;
    return 1;
}

// ========================= TURF DIALOG & COMMANDS =========================

Dialog:KajurTurfList(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (listitem < 0 || listitem >= MAX_KAJUR_TURFS) return 1;

    new Float:cx = (gTurfs[listitem][tfMinX] + gTurfs[listitem][tfMaxX]) * 0.5;
    new Float:cy = (gTurfs[listitem][tfMinY] + gTurfs[listitem][tfMaxY]) * 0.5;
    SetPlayerCheckpoint(playerid, cx, cy, 13.5, 6.0);
    SendServerMessage(playerid, "GPS diarahkan ke pusat wilayah Turf "YELLOW"%s "WHITE"(Penguasa: %s). Ketik /claimturf saat berada di dalam zona!", gTurfs[listitem][tfName], gTurfs[listitem][tfOwnerName]);
    return 1;
}

CMD:turf(playerid, params[])
{
    new body[768], line[128], statusStr[36];
    new now = gettime();
    strcat(body, "Wilayah Los Santos\tPenguasa Geng\tStatus\n");

    for (new i = 0; i < MAX_KAJUR_TURFS; i++) {
        if (gTurfs[i][tfCapturing]) {
            format(statusStr, sizeof(statusStr), ""RED"PERANG (%ds)", gTurfs[i][tfCaptureRem]);
        } else if (now < gTurfs[i][tfProtectUntil]) {
            format(statusStr, sizeof(statusStr), ""YELLOW"Proteksi %dm", ((gTurfs[i][tfProtectUntil] - now) / 60) + 1);
        } else if (gTurfs[i][tfOwnerSQLID] > 0) {
            format(statusStr, sizeof(statusStr), ""GREEN"Dikuasai");
        } else {
            format(statusStr, sizeof(statusStr), ""WHITE"Bebas Direbut");
        }

        format(line, sizeof(line), ""YELLOW"%s\t"WHITE"%s\t%s\n", gTurfs[i][tfName], gTurfs[i][tfOwnerName], statusStr);
        strcat(body, line);
    }

    Dialog_Show(playerid, KajurTurfList, DIALOG_STYLE_TABLIST_HEADERS, "Los Santos Gang Turf (+15% Deal / -5% LSPD)", body, "Set GPS", "Tutup");
    return 1;
}

CMD:claimturf(playerid, params[])
{
    if (!IsPlayerSpawned(playerid) || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed])
        return SendErrorMessage(playerid, "Kamu tidak bisa merebut turf dalam kondisi ini.");

    if (IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Turun dari kendaraan dulu untuk merebut wilayah turf!");

    if (GetFactionType(playerid) != FACTION_GANG)
        return SendErrorMessage(playerid, "Hanya anggota Geng / Family yang dapat menguasai wilayah Turf!");

    new fid = PlayerData[playerid][pFaction];
    if (fid < 0 || fid >= MAX_FACTIONS || !FactionData[fid][factionExists])
        return SendErrorMessage(playerid, "Data geng kamu tidak valid.");

    new tidx = KajurTurf_FindPlayerTurf(playerid);
    if (tidx == -1)
        return SendErrorMessage(playerid, "Kamu tidak berada di dalam wilayah Turf Los Santos! Cek lokasi lewat /turf.");

    if (gTurfs[tidx][tfOwnerSQLID] == FactionData[fid][factionID] && gTurfs[tidx][tfOwnerSQLID] > 0)
        return SendErrorMessage(playerid, "Wilayah %s sudah dikuasai oleh geng kamu sendiri!", gTurfs[tidx][tfName]);

    if (gTurfs[tidx][tfCapturing])
        return SendErrorMessage(playerid, "Wilayah %s sedang diperebutkan saat ini (sisa %d detik)!", gTurfs[tidx][tfName], gTurfs[tidx][tfCaptureRem]);

    new now = gettime();
    if (now < gTurfs[tidx][tfProtectUntil])
        return SendErrorMessage(playerid, "Wilayah %s masih dalam masa proteksi (%d menit lagi).", gTurfs[tidx][tfName], ((gTurfs[tidx][tfProtectUntil] - now) / 60) + 1);

    // Ensure player isn't already capturing another turf
    for (new i = 0; i < MAX_KAJUR_TURFS; i++) {
        if (gTurfs[i][tfCapturing] && gTurfs[i][tfCapturerID] == playerid)
            return SendErrorMessage(playerid, "Kamu sedang merebut turf lain!");
    }

    gTurfs[tidx][tfCapturing] = true;
    gTurfs[tidx][tfCapturerID] = playerid;
    gTurfs[tidx][tfCapturerFacIdx] = fid;
    gTurfs[tidx][tfCaptureRem] = KTURF_CAPTURE_SEC;

    GangZoneFlashForAll(gTurfs[tidx][tfZoneID], 0xEF4444AA);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

    SendServerMessage(playerid, "Perebutan Turf "YELLOW"%s "WHITE"dimulai! Bertahanlah di dalam zona selama "GREEN"3 menit "WHITE"(jangan kabur/tumbang)!", gTurfs[tidx][tfName]);
    ShowKajurToast(playerid, TOAST_WARNING, "PEREBUTAN TURF!", sprintf("Tahan posisi di %s selama 3 menit! Waspada rival & LSPD!", gTurfs[tidx][tfName]), 5000);

    foreach (new m : Player) {
        if (IsPlayerConnected(m) && (GetFactionType(m) == FACTION_GANG || (GetFactionType(m) == FACTION_POLICE && PlayerData[m][pOnDuty]))) {
            SendClientMessageEx(m, X11_TOMATO_1, "[TURF WAR ALERT] "YELLOW"%s "WHITE"mulai merebut wilayah "RED"%s "WHITE"(Milik: %s)! Zona berkedip di radar!", FactionData[fid][factionName], gTurfs[tidx][tfName], gTurfs[tidx][tfOwnerName]);
            PlayerPlaySound(m, 1056, 0.0, 0.0, 0.0);
        }
    }
    return 1;
}

CMD:resetturf(playerid, params[])
{
    if (CheckAdmin(playerid, 6)) return PermissionError(playerid);

    if (isnull(params))
        return SendSyntaxMessage(playerid, "/resetturf [0-5 | all]");

    if (!strcmp(params, "all", true)) {
        for (new i = 0; i < MAX_KAJUR_TURFS; i++) {
            gTurfs[i][tfOwnerSQLID] = 0;
            format(gTurfs[i][tfOwnerName], 48, "Netral");
            gTurfs[i][tfColor] = 0;
            gTurfs[i][tfProtectUntil] = 0;
            gTurfs[i][tfCapturing] = false;
            gTurfs[i][tfCapturerID] = INVALID_PLAYER_ID;
            gTurfs[i][tfCapturerFacIdx] = -1;
            gTurfs[i][tfCaptureRem] = 0;
            KajurTurf_Save(i);
        }
        KajurTurf_RefreshAllZones();
        SendServerMessage(playerid, "Seluruh 6 wilayah Turf Los Santos telah direset ke Netral!");
        return 1;
    }

    new idx = strval(params);
    if (idx < 0 || idx >= MAX_KAJUR_TURFS)
        return SendErrorMessage(playerid, "ID Turf tidak valid (0 - 5 atau all).");

    gTurfs[idx][tfOwnerSQLID] = 0;
    format(gTurfs[idx][tfOwnerName], 48, "Netral");
    gTurfs[idx][tfColor] = 0;
    gTurfs[idx][tfProtectUntil] = 0;
    gTurfs[idx][tfCapturing] = false;
    gTurfs[idx][tfCapturerID] = INVALID_PLAYER_ID;
    gTurfs[idx][tfCapturerFacIdx] = -1;
    gTurfs[idx][tfCaptureRem] = 0;
    KajurTurf_Save(idx);
    KajurTurf_RefreshAllZones();
    SendServerMessage(playerid, "Wilayah Turf #%d (%s) berhasil direset ke Netral!", idx, gTurfs[idx][tfName]);
    return 1;
}

// ========================= STREET MUGGING RP (/rampok) =========================

CMD:rampok(playerid, params[])
{
    if (!IsPlayerSpawned(playerid) || IsPlayerInAnyVehicle(playerid) || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed])
        return SendErrorMessage(playerid, "Kamu tidak bisa merampok dalam kondisi ini.");

    if (IsPlayerDuty(playerid))
        return SendErrorMessage(playerid, "Kamu sedang on-duty faction!");

    if (KajurTurf_InGreenzone(playerid))
        return SendErrorMessage(playerid, "Dilarang merampok di area Greenzone!");

    if ((PlayerData[playerid][pScore] < 3 || !PlayerData[playerid][pStory]) && GetFactionType(playerid) != FACTION_GANG)
        return SendErrorMessage(playerid, "Butuh Level 3+ & Character Story aktif (atau anggota Geng) untuk merampok!");

    if (GetPlayerWeapon(playerid) <= 0)
        return SendErrorMessage(playerid, "Kamu harus memegang senjata (melee / senjata api) untuk mengancam korban!");

    new targetid;
    if (sscanf(params, "u", targetid))
        return SendSyntaxMessage(playerid, "/rampok [playerid/PartOfName]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !IsPlayerSpawned(targetid))
        return SendErrorMessage(playerid, "Target tidak ditemukan / belum spawn.");

    if (targetid == playerid)
        return SendErrorMessage(playerid, "Kamu tidak bisa merampok dirimu sendiri!");

    if (AccountData[targetid][pAdminDuty])
        return SendErrorMessage(playerid, "Tidak bisa merampok Admin yang sedang on-duty!");

    if (PlayerData[targetid][pScore] < 2)
        return SendErrorMessage(playerid, "Target masih warga baru (dibawah Level 2) — dilarang dirampok!");

    if (!IsPlayerNearPlayer(playerid, targetid, 3.5) || IsPlayerInAnyVehicle(targetid))
        return SendErrorMessage(playerid, "Target terlalu jauh atau masih di dalam kendaraan (maks 3.5m)!");

    if (KajurTurf_InGreenzone(targetid))
        return SendErrorMessage(playerid, "Target berada di area Greenzone!");

    // Target MUST be surrendered (handsup), cuffed, or injured
    if (GetPlayerSpecialAction(targetid) != SPECIAL_ACTION_HANDSUP && !PlayerData[targetid][pCuffed] && !PlayerData[targetid][pInjured])
        return SendErrorMessage(playerid, "Korban harus mengangkat tangan (/handsup), terborgol, atau tumbang dulu!");

    new now = gettime();
    if (now < gMug_RobberCD[playerid])
        return SendErrorMessage(playerid, "Tunggu %d detik lagi sebelum merampok warga lain.", gMug_RobberCD[playerid] - now);

    if (now < gMug_VictimCD[targetid])
        return SendErrorMessage(playerid, "Warga ini baru saja dirampok! Hormati jeda proteksi korban (%d menit lagi).", ((gMug_VictimCD[targetid] - now) / 60) + 1);

    new victimCash = GetMoney(targetid);
    if (victimCash < 20)
        return SendErrorMessage(playerid, "Kantong korban kosong / tidak membawa uang tunai yang cukup!");

    new take = (victimCash * 35) / 100;
    if (take < 10) take = victimCash;
    if (take > KMUG_MAX_TAKE) take = KMUG_MAX_TAKE;
    if (take > victimCash) take = victimCash;

    GiveMoney(targetid, -take);
    GiveMoney(playerid, take);

    gMug_RobberCD[playerid] = now + KMUG_ROBBER_CD;
    gMug_VictimCD[targetid] = now + KMUG_VICTIM_CD;

    ApplyAnimation(playerid, "ROB_BANK", "CAT_Safe_Rob", 4.1, 0, 0, 0, 0, 2200, 1);
    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    PlayerPlaySound(targetid, 1055, 0.0, 0.0, 0.0);

    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s menggeledah paksa saku %s dan merampas segepok uang tunai!", ReturnName(playerid, 0, 1), ReturnName(targetid, 0, 1));
    SendServerMessage(playerid, "Rampok berhasil! Kamu merampas "GREEN"%s "WHITE"dari %s (Cooldown 5 menit).", FormatNumber(take), ReturnName(targetid, 0, 1));
    SendServerMessage(targetid, "Kamu dirampok oleh %s sebesar "RED"%s"WHITE"! (Proteksi korban aktif 10 menit).", ReturnName(playerid, 0, 1), FormatNumber(take));

    ShowKajurToast(playerid, TOAST_SUCCESS, "RAMPOK SUKSES", sprintf("Merampas +%s Cash! Segera tinggalkan lokasi!", FormatNumber(take)), 4000);
    ShowKajurToast(targetid, TOAST_ERROR, "KAMU DIRAMPOK!", sprintf("Kehilangan %s Cash! Kamu bisa lapor 911 setelah aman.", FormatNumber(take)), 4500);

    // 25% silent witness report to On-Duty LSPD
    if (random(100) < 25) {
        new Float:x, Float:y, Float:z;
        GetPlayerPos(playerid, x, y, z);
        new loc[32];
        format(loc, sizeof(loc), "%s", GetLocation(x, y, z));
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) {
                SendClientMessageEx(p, X11_LIGHTBLUE, "[911 WITNESS] "WHITE"Saksi mata melaporkan aksi penodongan/perampokan jalanan di "YELLOW"%s"WHITE"!", loc);
                PlayerPlaySound(p, 1056, 0.0, 0.0, 0.0);
            }
        }
    }
    return 1;
}
