/*==============================================================================
    Kajur Roleplay - LS Car Steal (Boosting) & Modern Blue LSPD Speed Cameras
    (Inspired by HAPPY V2 carsteal & Dynamic_SpeedCam — Kajur Blue Edition)
    Developer: hotwill
    Module: modules/kajur/carsteal_speedcam.pwn

    Features:
      1. Los Santos Car Steal / Vehicle Boosting Mission:
           * Physical Chop Shop Broker Actor at Willowfield Garage
             (2506.40, -2118.20, 13.55 — press [L-ALT] or /carsteal)
           * Assigns random Target Car (Sultan, Elegy, Flash, Jester, Buffalo,
             Banshee) at 10 LS neighborhoods with 15-min timer
           * Hotwire via Blue Horizontal QTE ([L-ALT] or /hotwire, uses Lockpick)
             -> unlocks & fires 911 LSPD Car Theft Alert!
           * Deliver to Chop Shop (/setormobil or [L-ALT]) -> 5s Blue Loading
             Bar -> rewards $1,100-$2,400 RED Dirty Money + 40-80 Materials!
      2. Modern Blue LSPD Dynamic Speed Cameras (`kajur_speedcams` MySQL):
           * Auto-seeds 4 iconic LS Speed Cameras on first boot (object 18880)
           * 180ms Camera Flash + Shutter Sound + Realistic ETLE Fine ($45-$120)
             + Instant LSPD Radar Alert (/togspeedcam) + Live 3D Label update
           * Admin / LSPD Rank 5+: /addspeedcam [limit], /delspeedcam, /listspeedcam
==============================================================================*/

#if defined _KAJUR_CSSC_INC
    #endinput
#endif
#define _KAJUR_CSSC_INC

// ========================= 1. LS CAR STEAL (BOOSTING) =========================

#define KCS_BROKER_X        2506.40
#define KCS_BROKER_Y        -2118.20
#define KCS_BROKER_Z        13.55
#define KCS_BROKER_A        180.0
#define KCS_CONTRACT_SEC    900     // 15 menit batas waktu
#define KCS_COOLDOWN_SEC    1200    // 20 menit cooldown per player

static const gCS_Models[] = { 560, 562, 565, 559, 402, 429 }; // Sultan, Elegy, Flash, Jester, Buffalo, Banshee
static const gCS_ModelNames[][16] = { "Sultan", "Elegy", "Flash", "Jester", "Buffalo", "Banshee" };
static const gCS_Payouts[][2] = {
    {1500, 2200}, // Sultan
    {1400, 2100}, // Elegy
    {1100, 1750}, // Flash
    {1550, 2300}, // Jester
    {1250, 1900}, // Buffalo
    {1650, 2400}  // Banshee
};

static const Float:gCS_Spawns[][4] = {
    {1452.20, -1042.50, 23.65, 90.0},  // 0: Vinewood Plaza
    {745.40,  -1425.80, 13.52, 180.0}, // 1: Marina Canal
    {366.50,  -1812.30, 4.70,  90.0},  // 2: Santa Maria Beach
    {992.40,  -1575.20, 13.55, 270.0}, // 3: Verona Mall
    {528.80,  -1482.50, 14.55, 0.0},   // 4: Rodeo Blvd
    {1122.60, -1488.30, 15.79, 90.0},  // 5: Market Station
    {2796.20, -1582.40, 10.92, 0.0},   // 6: East Beach
    {1205.80, -1108.40, 25.85, 180.0}, // 7: Temple Strip
    {628.50,  -1255.60, 17.85, 270.0}, // 8: Richman Hillside
    {1356.40, -826.20,  62.40, 90.0}   // 9: Mulholland Drive
};

static const gCS_SpotNames[][24] = {
    "Vinewood Plaza", "Marina Canal", "Santa Maria Beach", "Verona Mall", "Rodeo Blvd",
    "Market Station", "East Beach", "Temple Strip", "Richman Hillside", "Mulholland Drive"
};

static gCS_BrokerActor = INVALID_STREAMER_ID;
static Text3D:gCS_BrokerLabel = Text3D:INVALID_3DTEXT_ID;

static bool:gCS_Active[MAX_PLAYERS] = {false, ...};
static bool:gCS_Unlocked[MAX_PLAYERS] = {false, ...};
static gCS_VehID[MAX_PLAYERS] = {INVALID_VEHICLE_ID, ...};
static gCS_ModelIdx[MAX_PLAYERS] = {0, ...};
static gCS_SpotIdx[MAX_PLAYERS] = {0, ...};
static gCS_Plate[MAX_PLAYERS][16];
static gCS_ExpireTime[MAX_PLAYERS] = {0, ...};
static gCS_PlayerCD[MAX_PLAYERS] = {0, ...};
static bool:gCS_Chopping[MAX_PLAYERS] = {false, ...};

static KajurCS_ClearPlayer(playerid, bool:destroyVeh = true)
{
    if (destroyVeh && gCS_VehID[playerid] != INVALID_VEHICLE_ID && IsValidVehicle(gCS_VehID[playerid])) {
        DestroyVehicle(gCS_VehID[playerid]);
    }
    gCS_VehID[playerid] = INVALID_VEHICLE_ID;
    gCS_Active[playerid] = false;
    gCS_Unlocked[playerid] = false;
    gCS_Chopping[playerid] = false;
    gCS_ExpireTime[playerid] = 0;
    return 1;
}

static KajurCS_StartContract(playerid)
{
    if (gCS_Active[playerid])
        return ShowKajurToast(playerid, TOAST_WARNING, "KONTRAK AKTIF", "Selesaikan kontrak curanmor aktif dulu (/csinfo)!", 3500);

    if (IsPlayerDuty(playerid))
        return SendErrorMessage(playerid, "Tidak bisa mengambil kontrak ilegal saat on-duty faction!");

    if ((PlayerData[playerid][pScore] < 3 || !PlayerData[playerid][pStory]) && GetFactionType(playerid) != FACTION_GANG)
        return SendErrorMessage(playerid, "Butuh Level 3+ & Character Story aktif (atau anggota Geng)!");

    if (Inventory_Count(playerid, "Lockpick") < 1)
        return ShowKajurToast(playerid, TOAST_ERROR, "BUTUH LOCKPICK", "Beli Lockpick di Toko 24/7 (/buy) atau Black Market dulu!", 4000);

    new now = gettime();
    if (now < gCS_PlayerCD[playerid] && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN", sprintf("Tunggu %d menit lagi untuk kontrak baru.", ((gCS_PlayerCD[playerid] - now) / 60) + 1), 3500);

    new mIdx = random(sizeof(gCS_Models));
    new sIdx = random(sizeof(gCS_Spawns));

    new col1 = random(126), col2 = random(126);
    new veh = CreateVehicle(gCS_Models[mIdx], gCS_Spawns[sIdx][0], gCS_Spawns[sIdx][1], gCS_Spawns[sIdx][2], gCS_Spawns[sIdx][3], col1, col2, -1);
    if (veh == INVALID_VEHICLE_ID)
        return SendErrorMessage(playerid, "Gagal spawn mobil target (server vehicle pool penuh).");

    format(gCS_Plate[playerid], 16, "LS-%04d", RandomEx(1000, 9999));
    SetVehicleNumberPlate(veh, gCS_Plate[playerid]);
    SetVehicleParamsEx(veh, 0, 0, 0, 1, 0, 0, 0); // Engine OFF, Doors LOCKED!
    CoreVehicles[veh][vehFuel] = 100.0;
    CoreVehicles[veh][vehTemporary] = 1;

    gCS_Active[playerid] = true;
    gCS_Unlocked[playerid] = false;
    gCS_Chopping[playerid] = false;
    gCS_VehID[playerid] = veh;
    gCS_ModelIdx[playerid] = mIdx;
    gCS_SpotIdx[playerid] = sIdx;
    gCS_ExpireTime[playerid] = now + KCS_CONTRACT_SEC;

    SetPlayerCheckpoint(playerid, gCS_Spawns[sIdx][0], gCS_Spawns[sIdx][1], gCS_Spawns[sIdx][2], 5.0);
    PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);

    SendServerMessage(playerid, "[CAR STEAL] Target: "YELLOW"%s "WHITE"(Plat: "CYAN"%s"WHITE") terparkir di "GREEN"%s"WHITE"!", gCS_ModelNames[mIdx], gCS_Plate[playerid], gCS_SpotNames[sIdx]);
    SendServerMessage(playerid, "Dekati mobil lalu tekan "YELLOW"[L-ALT] "WHITE"atau "CYAN"/hotwire "WHITE"untuk membobol kontak (waktu 15 menit)!");
    ShowKajurToast(playerid, TOAST_INFO, "KONTRAK CURANMOR", sprintf("Curi %s [%s] di %s! Cek GPS.", gCS_ModelNames[mIdx], gCS_Plate[playerid], gCS_SpotNames[sIdx]), 5000);
    return 1;
}

static KajurCS_BeginHotwire(playerid)
{
    if (!gCS_Active[playerid] || gCS_Unlocked[playerid] || gCS_VehID[playerid] == INVALID_VEHICLE_ID)
        return 0;

    new Float:vx, Float:vy, Float:vz;
    GetVehiclePos(gCS_VehID[playerid], vx, vy, vz);
    if (!IsPlayerInRangeOfPoint(playerid, 4.2, vx, vy, vz))
        return 0;

    if (Inventory_Count(playerid, "Lockpick") < 1) {
        ShowKajurToast(playerid, TOAST_ERROR, "LOCKPICK HABIS", "Kamu butuh 1x Lockpick untuk membobol mobil!", 3500);
        return 1;
    }

    ApplyAnimation(playerid, "ROB_BANK", "CAT_Safe_Rob", 4.1, 1, 0, 0, 0, 0, 1);
    SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s mulai mencongkel kunci pintu & kabel kontak %s dengan Lockpick...", ReturnName(playerid, 0, 1), gCS_ModelNames[gCS_ModelIdx[playerid]]);
    KajurQTE_Start(playerid, "BOBOL KONTAK", "KajurCS_OnHotwireDone", 2);
    return 1;
}

forward KajurCS_OnHotwireDone(playerid, success);
public KajurCS_OnHotwireDone(playerid, success)
{
    if (!IsPlayerConnected(playerid) || !gCS_Active[playerid]) return 0;
    ClearAnimations(playerid, 1);

    new mIdx = gCS_ModelIdx[playerid];
    new sIdx = gCS_SpotIdx[playerid];

    if (success) {
        Inventory_Remove(playerid, "Lockpick", 1);
        gCS_Unlocked[playerid] = true;
        if (IsValidVehicle(gCS_VehID[playerid])) {
            SetVehicleParamsEx(gCS_VehID[playerid], 1, 1, 0, 0, 0, 0, 0); // Engine ON, Unlocked!
        }

        SetPlayerCheckpoint(playerid, KCS_BROKER_X, KCS_BROKER_Y, KCS_BROKER_Z, 5.5);
        ShowKajurToast(playerid, TOAST_SUCCESS, "KONTAK TERBOBOL!", "Segera bawa ke Chop Shop Willowfield! LSPD telah terpicu!", 5000);
        SendServerMessage(playerid, "Mobil "YELLOW"%s "WHITE"berhasil dibobol! Bawa cepat ke Chop Shop lalu tekan "YELLOW"[L-ALT] "WHITE"atau /setormobil!", gCS_ModelNames[mIdx]);

        // Alert On-Duty LSPD!
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) {
                SendClientMessageEx(p, X11_TOMATO_1, "[911 CAR THEFT] "WHITE"Pencurian "YELLOW"%s "WHITE"[Plat: "CYAN"%s"WHITE"] dilaporkan di "GREEN"%s"WHITE"!", gCS_ModelNames[mIdx], gCS_Plate[playerid], gCS_SpotNames[sIdx]);
                PlayerPlaySound(p, 1056, 0.0, 0.0, 0.0);
            }
        }
    } else {
        if (random(100) < 50 && Inventory_Count(playerid, "Lockpick") > 0) {
            Inventory_Remove(playerid, "Lockpick", 1);
            ShowKajurToast(playerid, TOAST_ERROR, "LOCKPICK PATAH!", "Alarm mobil berbunyi & Lockpick patah! Coba lagi.", 4000);
        } else {
            ShowKajurToast(playerid, TOAST_ERROR, "HOTWIRE GAGAL", "Alarm mobil sempat berbunyi! Coba tekan [L-ALT] lagi.", 3800);
        }
        if (IsValidVehicle(gCS_VehID[playerid])) {
            SetVehicleParamsEx(gCS_VehID[playerid], 0, 0, 1, 1, 0, 0, 0); // Flash alarm!
        }
    }
    return 1;
}

static KajurCS_BeginChop(playerid)
{
    if (!gCS_Active[playerid] || !gCS_Unlocked[playerid] || gCS_Chopping[playerid])
        return 0;

    if (!IsPlayerInRangeOfPoint(playerid, 7.0, KCS_BROKER_X, KCS_BROKER_Y, KCS_BROKER_Z))
        return 0;

    if (GetPlayerVehicleID(playerid) != gCS_VehID[playerid] || GetPlayerState(playerid) != PLAYER_STATE_DRIVER) {
        ShowKajurToast(playerid, TOAST_WARNING, "BAWA MOBIL TARGET", "Kamu harus mengendarai mobil target tepat di garasi Chop Shop!", 3500);
        return 1;
    }

    gCS_Chopping[playerid] = true;
    TogglePlayerControllable(playerid, 0);
    KajurBar_Start(playerid, "BONGKAR CHOP SHOP...", 5, "KajurCS_FinishChop");
    return 1;
}

forward KajurCS_FinishChop(playerid);
public KajurCS_FinishChop(playerid)
{
    if (!IsPlayerConnected(playerid) || !gCS_Active[playerid]) return 0;

    TogglePlayerControllable(playerid, 1);
    new mIdx = gCS_ModelIdx[playerid];
    new dirtyPay = RandomEx(gCS_Payouts[mIdx][0], gCS_Payouts[mIdx][1]);
    new matsPay = RandomEx(40, 80);

    KajurCS_ClearPlayer(playerid, true);
    DisablePlayerCheckpoint(playerid);
    gCS_PlayerCD[playerid] = gettime() + KCS_COOLDOWN_SEC;

    new dSlot = Inventory_Add(playerid, "Dirty Money", 1212, dirtyPay);
    new mSlot = Inventory_Add(playerid, "Materials", 11746, matsPay);

    PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
    SendServerMessage(playerid, "[CHOP SHOP] Mobil "YELLOW"%s "WHITE"selesai dibongkar! Upah: "RED"%s Dirty Money "WHITE"+ "YELLOW"%d Materials"WHITE"!", gCS_ModelNames[mIdx], FormatNumber(dirtyPay), matsPay);
    if (dSlot == -1 || mSlot == -1) {
        ShowKajurToast(playerid, TOAST_WARNING, "CHOP SHOP (TAS PENUH!)", "Sebagian Dirty Money / Materials gagal masuk karena tas penuh!", 5000);
    } else {
        ShowKajurToast(playerid, TOAST_SUCCESS, "CHOP SHOP SUKSES!", sprintf("+%s Dirty Money & +%d Materials!", FormatNumber(dirtyPay), matsPay), 5000);
    }
    return 1;
}

// Unified L-ALT hook called from street_dealer.pwn!
forward KajurCS_TryInteract(playerid);
public KajurCS_TryInteract(playerid)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid)) return 0;

    // 1. Inside target car at Chop Shop -> Deliver & Chop!
    if (gCS_Active[playerid] && gCS_Unlocked[playerid] && IsPlayerInRangeOfPoint(playerid, 7.0, KCS_BROKER_X, KCS_BROKER_Y, KCS_BROKER_Z)) {
        if (GetPlayerVehicleID(playerid) == gCS_VehID[playerid]) {
            KajurCS_BeginChop(playerid);
            return 1;
        }
    }

    // 2. On foot beside locked Target Car -> Hotwire QTE!
    if (gCS_Active[playerid] && !gCS_Unlocked[playerid] && GetPlayerState(playerid) == PLAYER_STATE_ONFOOT) {
        if (KajurCS_BeginHotwire(playerid)) return 1;
    }

    // 3. On foot beside Chop Shop Broker -> Start Contract!
    if (GetPlayerState(playerid) == PLAYER_STATE_ONFOOT && GetPlayerInterior(playerid) == 0 && GetPlayerVirtualWorld(playerid) == 0) {
        if (IsPlayerInRangeOfPoint(playerid, 3.8, KCS_BROKER_X, KCS_BROKER_Y, KCS_BROKER_Z)) {
            KajurCS_StartContract(playerid);
            return 1;
        }
    }
    return 0;
}

// ========================= 2. BLUE LSPD DYNAMIC SPEED CAMERAS =========================

#define MAX_KAJUR_SPEEDCAMS     24

enum E_KAJUR_SCAM {
    bool:kscExists,
    kscSQLID,
    Float:kscPos[4],
    kscLimit,
    kscLastInfo[64],
    kscObj,
    kscArea,
    Text3D:kscLabel
};

static gKSpeedCams[MAX_KAJUR_SPEEDCAMS][E_KAJUR_SCAM];
static bool:gKSC_ToggleAlert[MAX_PLAYERS] = {true, ...};
static gKSC_PlayerCD[MAX_PLAYERS] = {0, ...};
static PlayerText:gKSC_FlashTD[MAX_PLAYERS];
static gKSC_ListMap[MAX_PLAYERS][MAX_KAJUR_SPEEDCAMS];
static gKSC_ListCnt[MAX_PLAYERS] = {0, ...};
static gKCS_CheckTimer = -1;

static KajurSC_RefreshVisual(slot)
{
    if (!gKSpeedCams[slot][kscExists]) return 0;

    if (IsValidDynamicObject(gKSpeedCams[slot][kscObj])) DestroyDynamicObject(gKSpeedCams[slot][kscObj]);
    if (IsValidDynamicArea(gKSpeedCams[slot][kscArea])) DestroyDynamicArea(gKSpeedCams[slot][kscArea]);
    if (IsValidDynamic3DTextLabel(gKSpeedCams[slot][kscLabel])) DestroyDynamic3DTextLabel(gKSpeedCams[slot][kscLabel]);

    new Float:x = gKSpeedCams[slot][kscPos][0], Float:y = gKSpeedCams[slot][kscPos][1], Float:z = gKSpeedCams[slot][kscPos][2], Float:a = gKSpeedCams[slot][kscPos][3];

    gKSpeedCams[slot][kscObj] = CreateDynamicObject(18880, x, y, z - 1.9, 0.0, 0.0, a, 0, 0, -1, 140.0, 140.0);
    gKSpeedCams[slot][kscArea] = CreateDynamicSphere(x, y, z, 18.0, 0, 0);
    gKSpeedCams[slot][kscLabel] = CreateDynamic3DTextLabel(
        sprintf("[LSPD ETLE SPEED CAM #%d]\n"WHITE"Batas: "RED"%d KM/H\n"CYAN"[%s]", slot + 1, gKSpeedCams[slot][kscLimit], gKSpeedCams[slot][kscLastInfo]),
        X11_LIGHTBLUE, x, y, z + 1.8, 18.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0
    );
    return 1;
}

forward KajurSC_EndFlash(playerid);
public KajurSC_EndFlash(playerid)
{
    if (gKSC_FlashTD[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawDestroy(playerid, gKSC_FlashTD[playerid]);
        gKSC_FlashTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    }
    return 1;
}

static KajurSC_TriggerFlash(playerid)
{
    if (gKSC_FlashTD[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawDestroy(playerid, gKSC_FlashTD[playerid]);
    }
    gKSC_FlashTD[playerid] = CreatePlayerTextDraw(playerid, 0.0, 0.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKSC_FlashTD[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKSC_FlashTD[playerid], 640.0, 480.0);
    PlayerTextDrawColor(playerid, gKSC_FlashTD[playerid], 0xE6FFE088); // Crisp Ice-White ETLE Flash!
    PlayerTextDrawShow(playerid, gKSC_FlashTD[playerid]);
    PlayerPlaySound(playerid, 1132, 0.0, 0.0, 0.0);
    SetTimerEx("KajurSC_EndFlash", 180, false, "d", playerid);
    return 1;
}

static KajurSC_SeedDefaults()
{
    static const Float:defPos[4][4] = {
        {1410.50, -956.80,  34.40, 180.0}, // Mulholland Hwy
        {1480.20, -1732.60, 13.55, 90.0},  // Pershing Square Blvd
        {542.60,  -1492.40, 14.55, 0.0},   // Rodeo Ave
        {2104.30, -1748.50, 13.55, 270.0}  // East LS Idlewood Ave
    };
    static const defLim[4] = { 85, 70, 80, 75 };

    for (new i = 0; i < 4; i++) {
        gKSpeedCams[i][kscExists] = true;
        gKSpeedCams[i][kscPos][0] = defPos[i][0];
        gKSpeedCams[i][kscPos][1] = defPos[i][1];
        gKSpeedCams[i][kscPos][2] = defPos[i][2];
        gKSpeedCams[i][kscPos][3] = defPos[i][3];
        gKSpeedCams[i][kscLimit] = defLim[i];
        format(gKSpeedCams[i][kscLastInfo], 64, "CLEAR");
        KajurSC_RefreshVisual(i);

        new q[256];
        mysql_format(g_iHandle, q, sizeof(q),
            "INSERT INTO `kajur_speedcams` (`x`,`y`,`z`,`a`,`speed_limit`) VALUES (%.3f,%.3f,%.3f,%.2f,%d)",
            defPos[i][0], defPos[i][1], defPos[i][2], defPos[i][3], defLim[i]);
        mysql_tquery(g_iHandle, q, "KajurSC_OnInserted", "d", i);
    }
    return 1;
}

forward KajurSC_OnInserted(slot);
public KajurSC_OnInserted(slot)
{
    if (slot >= 0 && slot < MAX_KAJUR_SPEEDCAMS && gKSpeedCams[slot][kscExists]) {
        gKSpeedCams[slot][kscSQLID] = cache_insert_id();
    }
    return 1;
}

forward KajurSC_DelayLoad();
public KajurSC_DelayLoad()
{
    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_speedcams`", "KajurSC_OnLoad");
    return 1;
}

forward KajurSC_OnLoad();
public KajurSC_OnLoad()
{
    new rows = cache_num_rows();
    if (rows == 0) {
        KajurSC_SeedDefaults();
        print("*** [GL:RP SpeedCam] Auto-seeded 4 default Los Santos ETLE Speed Cameras.");
        return 1;
    }

    for (new r = 0; r < rows && r < MAX_KAJUR_SPEEDCAMS; r++) {
        gKSpeedCams[r][kscExists] = true;
        cache_get_value_int(r, "id", gKSpeedCams[r][kscSQLID]);
        cache_get_value_float(r, "x", gKSpeedCams[r][kscPos][0]);
        cache_get_value_float(r, "y", gKSpeedCams[r][kscPos][1]);
        cache_get_value_float(r, "z", gKSpeedCams[r][kscPos][2]);
        cache_get_value_float(r, "a", gKSpeedCams[r][kscPos][3]);
        cache_get_value_int(r, "speed_limit", gKSpeedCams[r][kscLimit]);
        format(gKSpeedCams[r][kscLastInfo], 64, "CLEAR");
        KajurSC_RefreshVisual(r);
    }
    printf("*** [GL:RP SpeedCam] %d Dynamic LSPD Speed Camera(s) loaded.", rows);
    return 1;
}

forward KajurCS_ContractTick();
public KajurCS_ContractTick()
{
    new now = gettime();
    foreach (new p : Player) {
        if (!gCS_Active[p]) continue;
        if (now >= gCS_ExpireTime[p] || (gCS_VehID[p] != INVALID_VEHICLE_ID && !IsValidVehicle(gCS_VehID[p]))) {
            KajurCS_ClearPlayer(p, true);
            DisablePlayerCheckpoint(p);
            ShowKajurToast(p, TOAST_ERROR, "KONTRAK GAGAL", "Waktu kontrak curanmor habis atau mobil target hancur!", 4500);
        }
    }
    return 1;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    // Spawn Los Santos Chop Shop Broker Actor
    gCS_BrokerActor = CreateDynamicActor(29, KCS_BROKER_X, KCS_BROKER_Y, KCS_BROKER_Z, KCS_BROKER_A, 1, 100.0, 0, 0);
    ApplyDynamicActorAnimation(gCS_BrokerActor, "DEALER", "DEALER_IDLE", 4.1, 1, 0, 0, 0, 0);
    gCS_BrokerLabel = CreateDynamic3DTextLabel(
        "[CHOP SHOP - CAR STEAL]\n"WHITE"Kontrak Curanmor & Bongkar Mobil\n"YELLOW"Tekan [L-ALT] "WHITE"atau "CYAN"/carsteal",
        X11_LIGHTBLUE, KCS_BROKER_X, KCS_BROKER_Y, KCS_BROKER_Z + 1.05, 10.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0
    );

    // Init Speed Cameras
    for (new i = 0; i < MAX_KAJUR_SPEEDCAMS; i++) {
        gKSpeedCams[i][kscExists] = false;
        gKSpeedCams[i][kscObj] = INVALID_STREAMER_ID;
        gKSpeedCams[i][kscArea] = INVALID_STREAMER_ID;
        gKSpeedCams[i][kscLabel] = Text3D:INVALID_3DTEXT_ID;
    }

    mysql_tquery(g_iHandle, "CREATE TABLE IF NOT EXISTS `kajur_speedcams` (`id` INT AUTO_INCREMENT PRIMARY KEY, `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `a` FLOAT NOT NULL DEFAULT 0, `speed_limit` INT NOT NULL DEFAULT 80)");
    SetTimer("KajurSC_DelayLoad", 1900, false);

    if (gKCS_CheckTimer != -1) KillTimer(gKCS_CheckTimer);
    gKCS_CheckTimer = SetTimer("KajurCS_ContractTick", 5000, true);
    print("[Green Line Module] LS Car Steal (Boosting) & Blue LSPD Dynamic Speed Cameras loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKSC_FlashTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKSC_ToggleAlert[playerid] = true;
    gKSC_PlayerCD[playerid] = 0;
    gCS_Active[playerid] = false;
    gCS_Unlocked[playerid] = false;
    gCS_VehID[playerid] = INVALID_VEHICLE_ID;
    gCS_PlayerCD[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gCS_Active[playerid]) KajurCS_ClearPlayer(playerid, true);
    if (gKSC_FlashTD[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawDestroy(playerid, gKSC_FlashTD[playerid]);
        gKSC_FlashTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    }
    return 1;
}

hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    if (gCS_Active[playerid] && gCS_Unlocked[playerid] && GetPlayerState(playerid) == PLAYER_STATE_DRIVER) {
        if (((newkeys & KEY_WALK) && !(oldkeys & KEY_WALK)) || ((newkeys & KEY_NO) && !(oldkeys & KEY_NO))) {
            KajurCS_BeginChop(playerid);
        }
    }
    return 1;
}

forward KajurSC_OnEnterArea(playerid, areaid);
public KajurSC_OnEnterArea(playerid, areaid)
{
    if (GetPlayerState(playerid) != PLAYER_STATE_DRIVER) return 1;
    new vehid = GetPlayerVehicleID(playerid);
    if (!IsValidVehicle(vehid) || !IsEngineVehicle(vehid) || IsACruiser(vehid) || IsABoat(vehid) || IsAPlane(vehid) || IsAHelicopter(vehid))
        return 1;

    new now = gettime();
    if (now < gKSC_PlayerCD[playerid]) return 1;

    for (new i = 0; i < MAX_KAJUR_SPEEDCAMS; i++) {
        if (!gKSpeedCams[i][kscExists] || gKSpeedCams[i][kscArea] != areaid) continue;

        new spd = floatround(GetVehicleSpeed(vehid, true)); // KM/H!
        if (spd > gKSpeedCams[i][kscLimit]) {
            gKSC_PlayerCD[playerid] = now + 10;

            new over = spd - gKSpeedCams[i][kscLimit];
            new fine = 45 + (over * 2);
            if (fine > 120) fine = 120;

            new bool:isFakePlate = (CallLocalFunction("KajurVeh_HasFakePlate", "d", vehid) != 0);
            if (!isFakePlate) {
                if (GetMoney(playerid) >= fine) GiveMoney(playerid, -fine);
                else if (PlayerData[playerid][pBankMoney] >= fine) PlayerData[playerid][pBankMoney] -= fine;
                CallLocalFunction("KajurGov_AddTreasury", "d", fine);
            }

            new plate[24], vname[32], Float:px, Float:py, Float:pz, loc[32];
            GetPlayerPos(playerid, px, py, pz);
            format(loc, sizeof(loc), "%s", GetLocation(px, py, pz));
            GetVehicleNumberPlate(vehid, plate);
            GetVehicleNameByVehicle(vehid, vname);

            KajurSC_TriggerFlash(playerid);
            if (isFakePlate) {
                ShowKajurToast(playerid, TOAST_WARNING, "SPEEDCAM TERKECOH!", sprintf("Kecepatan %d/%d km/h - Plat Palsu meloloskanmu dari denda otomatis!", spd, gKSpeedCams[i][kscLimit]), 4500);
            } else {
                ShowKajurToast(playerid, TOAST_ERROR, "TILANG ETLE SPEEDCAM!", sprintf("Kecepatan %d/%d km/h - Denda otomatis -%s!", spd, gKSpeedCams[i][kscLimit], FormatNumber(fine)), 4500);
            }

            format(gKSpeedCams[i][kscLastInfo], 64, "%s [%s] %d km/h", vname, plate, spd);
            UpdateDynamic3DTextLabelText(gKSpeedCams[i][kscLabel], X11_LIGHTBLUE,
                sprintf("[LSPD ETLE SPEED CAM #%d]\n"WHITE"Batas: "RED"%d KM/H\n"YELLOW"[%s]", i + 1, gKSpeedCams[i][kscLimit], gKSpeedCams[i][kscLastInfo]));

            foreach (new p : Player) {
                if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty] && gKSC_ToggleAlert[p]) {
                    SendClientMessageEx(p, X11_LIGHTBLUE, "[ETLE RADAR #%d] "YELLOW"%s "WHITE"[Plat: "CYAN"%s"WHITE"] melaju "RED"%d/%d km/h "WHITE"di "GREEN"%s"WHITE"!", i + 1, vname, plate, spd, gKSpeedCams[i][kscLimit], loc);
                    PlayerPlaySound(p, 1139, 0.0, 0.0, 0.0);
                }
            }
        }
        break;
    }
    return 1;
}

// ========================= COMMANDS =========================

CMD:carsteal(playerid, params[])
{
    if (!IsPlayerInRangeOfPoint(playerid, 4.5, KCS_BROKER_X, KCS_BROKER_Y, KCS_BROKER_Z))
        return SendErrorMessage(playerid, "Datangi Broker Chop Shop di Willowfield Garage (atau Admin /goto carsteal) lalu tekan [L-ALT]!");
    return KajurCS_StartContract(playerid);
}

CMD:csinfo(playerid, params[])
{
    if (!gCS_Active[playerid])
        return SendErrorMessage(playerid, "Kamu tidak memiliki kontrak Car Steal aktif.");

    new rem = gCS_ExpireTime[playerid] - gettime();
    if (rem < 0) rem = 0;
    SendServerMessage(playerid, "[CAR STEAL] Target: "YELLOW"%s "WHITE"[%s] | Lokasi: "GREEN"%s "WHITE"| Status: %s | Sisa: "CYAN"%d mnt %d dtk", gCS_ModelNames[gCS_ModelIdx[playerid]], gCS_Plate[playerid], gCS_SpotNames[gCS_SpotIdx[playerid]], gCS_Unlocked[playerid] ? ""GREEN"TERBOBOL (Bawa ke Chop Shop!)" : ""RED"TERKUNCI (Cari & /hotwire)", rem / 60, rem % 60);
    return 1;
}

CMD:hotwire(playerid, params[])
{
    if (!KajurCS_BeginHotwire(playerid))
        return SendErrorMessage(playerid, "Kamu tidak berada di dekat mobil target kontrak curanmor (atau sudah terbuka)!");
    return 1;
}

CMD:setormobil(playerid, params[])
{
    if (!KajurCS_BeginChop(playerid))
        return SendErrorMessage(playerid, "Bawa mobil target curanmor ke garasi Chop Shop Willowfield dulu!");
    return 1;
}

CMD:cancelcarsteal(playerid, params[])
{
    if (!gCS_Active[playerid])
        return SendErrorMessage(playerid, "Tidak ada kontrak Car Steal aktif.");
    KajurCS_ClearPlayer(playerid, true);
    DisablePlayerCheckpoint(playerid);
    ShowKajurToast(playerid, TOAST_WARNING, "KONTRAK DIBATALKAN", "Kontrak Car Steal telah dibatalkan.", 3200);
    return 1;
}

CMD:togspeedcam(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_POLICE)
        return SendErrorMessage(playerid, "Command ini khusus personel LSPD!");
    gKSC_ToggleAlert[playerid] = !gKSC_ToggleAlert[playerid];
    ShowKajurToast(playerid, TOAST_INFO, "RADAR ETLE LSPD", gKSC_ToggleAlert[playerid] ? "Notifikasi radar SpeedCam AKTIF." : "Notifikasi radar SpeedCam NONAKTIF.", 3200);
    return 1;
}

CMD:addspeedcam(playerid, params[])
{
    new bool:isPDLead = (GetFactionType(playerid) == FACTION_POLICE && PlayerData[playerid][pFactionRank] >= 5);
    if (AccountData[playerid][pAdmin] < 5 && !isPDLead)
        return PermissionError(playerid);

    new limit;
    if (sscanf(params, "d", limit) || limit < 30 || limit > 200)
        return SendSyntaxMessage(playerid, "/addspeedcam [batas_kmh: 30-200]");

    new freeSlot = -1;
    for (new i = 0; i < MAX_KAJUR_SPEEDCAMS; i++) {
        if (!gKSpeedCams[i][kscExists]) { freeSlot = i; break; }
    }
    if (freeSlot == -1) return SendErrorMessage(playerid, "Batas maksimum 24 Speed Camera telah penuh.");

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);

    gKSpeedCams[freeSlot][kscExists] = true;
    gKSpeedCams[freeSlot][kscPos][0] = x;
    gKSpeedCams[freeSlot][kscPos][1] = y;
    gKSpeedCams[freeSlot][kscPos][2] = z;
    gKSpeedCams[freeSlot][kscPos][3] = a;
    gKSpeedCams[freeSlot][kscLimit] = limit;
    format(gKSpeedCams[freeSlot][kscLastInfo], 64, "CLEAR");
    KajurSC_RefreshVisual(freeSlot);

    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_speedcams` (`x`,`y`,`z`,`a`,`speed_limit`) VALUES (%.3f,%.3f,%.3f,%.2f,%d)", x, y, z, a, limit);
    mysql_tquery(g_iHandle, q, "KajurSC_OnInserted", "d", freeSlot);

    ShowKajurToast(playerid, TOAST_SUCCESS, "SPEEDCAM DIPASANG", sprintf("ETLE SpeedCam #%d (Limit %d km/h) disimpan permanen!", freeSlot + 1, limit), 4000);
    return 1;
}

CMD:delspeedcam(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5 && !(GetFactionType(playerid) == FACTION_POLICE && PlayerData[playerid][pFactionRank] >= 5))
        return PermissionError(playerid);

    new target = -1;
    for (new i = 0; i < MAX_KAJUR_SPEEDCAMS; i++) {
        if (gKSpeedCams[i][kscExists] && IsPlayerInRangeOfPoint(playerid, 6.0, gKSpeedCams[i][kscPos][0], gKSpeedCams[i][kscPos][1], gKSpeedCams[i][kscPos][2])) {
            target = i; break;
        }
    }
    if (target == -1) return SendErrorMessage(playerid, "Tidak ada Speed Camera ETLE di dekatmu (radius 6m).");

    if (IsValidDynamicObject(gKSpeedCams[target][kscObj])) DestroyDynamicObject(gKSpeedCams[target][kscObj]);
    if (IsValidDynamicArea(gKSpeedCams[target][kscArea])) DestroyDynamicArea(gKSpeedCams[target][kscArea]);
    if (IsValidDynamic3DTextLabel(gKSpeedCams[target][kscLabel])) DestroyDynamic3DTextLabel(gKSpeedCams[target][kscLabel]);
    if (gKSpeedCams[target][kscSQLID] > 0) {
        new q[96];
        mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_speedcams` WHERE `id`=%d", gKSpeedCams[target][kscSQLID]);
        mysql_tquery(g_iHandle, q);
    }
    gKSpeedCams[target][kscExists] = false;
    ShowKajurToast(playerid, TOAST_WARNING, "SPEEDCAM DIHAPUS", sprintf("ETLE SpeedCam #%d telah dihapus.", target + 1), 3500);
    return 1;
}

CMD:listspeedcam(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 4 && GetFactionType(playerid) != FACTION_POLICE)
        return PermissionError(playerid);

    new body[1024], line[112];
    strcat(body, "Kamera\tLokasi LS\tLimit\n");
    gKSC_ListCnt[playerid] = 0;

    for (new i = 0; i < MAX_KAJUR_SPEEDCAMS; i++) {
        if (!gKSpeedCams[i][kscExists]) continue;
        new loc[28];
        format(loc, sizeof(loc), "%s", GetLocation(gKSpeedCams[i][kscPos][0], gKSpeedCams[i][kscPos][1], gKSpeedCams[i][kscPos][2]));
        format(line, sizeof(line), ""CYAN"Cam #%d\t"WHITE"%s\t"RED"%d km/h\n", i + 1, loc, gKSpeedCams[i][kscLimit]);
        strcat(body, line);
        gKSC_ListMap[playerid][gKSC_ListCnt[playerid]++] = i;
    }

    if (gKSC_ListCnt[playerid] == 0)
        return SendErrorMessage(playerid, "Belum ada ETLE Speed Camera terpasang.");

    Dialog_Show(playerid, KajurSCListDlg, DIALOG_STYLE_TABLIST_HEADERS, "Daftar LSPD ETLE Speed Cameras", body, "GPS/TP", "Tutup");
    return 1;
}

Dialog:KajurSCListDlg(playerid, response, listitem, inputtext[])
{
    if (!response || listitem < 0 || listitem >= gKSC_ListCnt[playerid]) return 1;
    new slot = gKSC_ListMap[playerid][listitem];
    if (!gKSpeedCams[slot][kscExists]) return 1;

    if (AccountData[playerid][pAdmin] >= 4) {
        SetPlayerInterior(playerid, 0);
        SetPlayerVirtualWorld(playerid, 0);
        SetPlayerPosEx(playerid, gKSpeedCams[slot][kscPos][0] + 2.0, gKSpeedCams[slot][kscPos][1], gKSpeedCams[slot][kscPos][2] + 0.5, 1000);
        SendServerMessage(playerid, "Teleport ke ETLE SpeedCam #%d (%d km/h).", slot + 1, gKSpeedCams[slot][kscLimit]);
    } else {
        SetPlayerCheckpoint(playerid, gKSpeedCams[slot][kscPos][0], gKSpeedCams[slot][kscPos][1], gKSpeedCams[slot][kscPos][2], 5.0);
        SendServerMessage(playerid, "GPS diarahkan ke ETLE SpeedCam #%d (%d km/h).", slot + 1, gKSpeedCams[slot][kscLimit]);
    }
    return 1;
}
