/*==============================================================================
    Kajur Roleplay - Modern Stress & Mental Health System
    Developer: hotwill
    Module: modules/kajur/stress_system.pwn

    Features:
      - Stress meter 0% - 100%, persisted automatically to MySQL `kajur_stats`
      - Stress Triggers:
          * Ngebut / membawa kendaraan kencang (>115 KM/H & >150 KM/H)
          * Menembakkan senjata api (baku tembak)
          * Terkena damage / tabrakan
          * Lapar / haus berat (<15%)
      - Stress Relief:
          * Santai di Tempat Sepi (otomatis jika di sekitar sepi & tenang)
          * Santai di Area Umum Santai (Pantai Santa Maria, Glen Park, Pershing
            Square, Verona Beach, Mulholland Overlook, Palomino Beach)
          * Command /santai (/relax) untuk duduk/relaksasi mempercepat pemulihan
          * Terapi oleh Medis SAFD (/terapi atau /healstress) -> langsung 0%
          * Beli & minum Obat Pereda Stress (/beliobat di Rumah Sakit/Medis,
            /jualobat oleh Medis, /minumobat atau klik USE di /invgrid) -> -50%
      - Admin/Dev Testing: /setstress, /setdrink, /sethunger
==============================================================================*/

#if defined _KAJUR_STRESS_INC
    #endinput
#endif
#define _KAJUR_STRESS_INC

#define STRESS_MED_PRICE        75
#define STRESS_MED_REDUCE       50.0
#define STRESS_MED_COOLDOWN     15

// Public Relax / Chill Zones: { x, y, z, radius }
static const Float:gRelaxZones[][4] = {
    {369.50,  -2036.00, 7.83,  120.0}, // Pantai Santa Maria Beach & Pier
    {1968.00, -1198.00, 20.02,  85.0}, // Taman Glen Park
    {1480.00, -1668.00, 14.04,  65.0}, // Taman Pershing Square
    {925.00,  -1815.00, 12.50, 100.0}, // Pantai Verona Beach
    {1415.00,  -808.00, 85.00,  90.0}, // Bukit Vinewood / Mulholland
    {2135.00,  -100.00,  3.00, 100.0}  // Pantai Palomino Lagoon
};

static const gRelaxZoneNames[][32] = {
    "Pantai Santa Maria",
    "Taman Glen Park",
    "Taman Pershing Square",
    "Pantai Verona Beach",
    "Bukit Vinewood",
    "Pantai Palomino"
};

// Per-player stress runtime state
static bool:gStressLoaded[MAX_PLAYERS] = {false, ...};
static bool:gStressRelaxing[MAX_PLAYERS] = {false, ...};
static bool:gStressDrunkApplied[MAX_PLAYERS] = {false, ...};
static gStressLastShot[MAX_PLAYERS] = {0, ...};
static gStressLastWarn[MAX_PLAYERS] = {0, ...};
static gStressMedCD[MAX_PLAYERS] = {0, ...};
static gStressTimer = -1;

// ========================= HELPERS & PERSISTENCE =========================

stock Float:KajurStress_Get(playerid)
{
    if (playerid < 0 || playerid >= MAX_PLAYERS)
        return 0.0;
    return g_KajurStress[playerid];
}

stock KajurStress_Set(playerid, Float:val)
{
    if (playerid < 0 || playerid >= MAX_PLAYERS)
        return 0;

    if (val < 0.0) val = 0.0;
    if (val > 100.0) val = 100.0;
    g_KajurStress[playerid] = val;

    // Manage subtle visual stress effect cleanly
    if (val >= 80.0) {
        if (!gStressDrunkApplied[playerid] && GetPlayerDrunkLevel(playerid) < 2500) {
            SetPlayerDrunkLevel(playerid, 2800);
            gStressDrunkApplied[playerid] = true;
        }
    } else if (val < 75.0 && gStressDrunkApplied[playerid]) {
        SetPlayerDrunkLevel(playerid, 0);
        gStressDrunkApplied[playerid] = false;
    }
    return 1;
}

stock KajurStress_Add(playerid, Float:delta)
{
    // Meth Pack 15-minute Anti-Stress Immunity: blocks all stress gain during combat/speeding/drive-by!
    if (delta > 0.0 && gettime() < g_KajurMethBuffUntil[playerid])
        return 0;

    return KajurStress_Set(playerid, g_KajurStress[playerid] + delta);
}

static KajurStress_GetRelaxZone(playerid)
{
    if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0)
        return -1;

    for (new i = 0; i < sizeof(gRelaxZones); i++) {
        if (IsPlayerInRangeOfPoint(playerid, gRelaxZones[i][3], gRelaxZones[i][0], gRelaxZones[i][1], gRelaxZones[i][2])) {
            return i;
        }
    }
    return -1;
}

static bool:KajurStress_IsQuietSpot(playerid)
{
    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);
    new vw = GetPlayerVirtualWorld(playerid);
    new intr = GetPlayerInterior(playerid);

    new nearby = 0;
    foreach (new i : Player) {
        if (i == playerid || !IsPlayerConnected(i) || !IsPlayerSpawned(i))
            continue;
        if (GetPlayerVirtualWorld(i) == vw && GetPlayerInterior(i) == intr) {
            if (IsPlayerInRangeOfPoint(i, 45.0, x, y, z)) {
                nearby++;
            }
        }
    }
    return (nearby <= 1);
}

static bool:KajurStress_IsNearPharmacy(playerid)
{
    // Inside hospital pharmacy interior spot
    if (IsPlayerInRangeOfPoint(playerid, 6.0, -1265.45, -418.82, 14.17))
        return true;

    // Exterior hospital delivery / reception points
    for (new i = 0; i < sizeof(arrHospitalDeliver); i++) {
        if (IsPlayerInRangeOfPoint(playerid, 10.0, arrHospitalDeliver[i][0], arrHospitalDeliver[i][1], arrHospitalDeliver[i][2]))
            return true;
    }

    // Near an on-duty Medic
    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);
    foreach (new m : Player) {
        if (m != playerid && IsPlayerConnected(m) && GetFactionType(m) == FACTION_MEDIC && PlayerData[m][pOnDuty]) {
            if (IsPlayerInRangeOfPoint(m, 8.0, x, y, z) && GetPlayerVirtualWorld(m) == GetPlayerVirtualWorld(playerid))
                return true;
        }
    }
    return false;
}

static KajurStress_Load(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    new query[128];
    mysql_format(g_iHandle, query, sizeof(query), "SELECT `stress` FROM `kajur_stats` WHERE `char_id` = '%d' LIMIT 1", PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, query, "KajurStress_OnLoad", "d", playerid);
    return 1;
}

forward KajurStress_OnLoad(playerid);
public KajurStress_OnLoad(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    new Float:val = 0.0;
    if (cache_num_rows() > 0) {
        cache_get_value_float(0, "stress", val);
    }
    gStressLoaded[playerid] = true;
    KajurStress_Set(playerid, val);
    return 1;
}

static KajurStress_Save(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0 || !gStressLoaded[playerid])
        return 0;

    new query[196];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_stats` (`char_id`, `stress`) VALUES ('%d', '%.2f') ON DUPLICATE KEY UPDATE `stress` = '%.2f'",
        PlayerData[playerid][pID], g_KajurStress[playerid], g_KajurStress[playerid]);
    mysql_tquery(g_iHandle, query);
    return 1;
}

// Called from rrp.pwn OnPlayerUseInvItem ("Obat Stress") and /minumobat
forward KajurStress_UseMedicine(playerid);
public KajurStress_UseMedicine(playerid)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (Inventory_Count(playerid, "Obat Stress") < 1)
        return SendErrorMessage(playerid, "Kamu tidak memiliki Obat Stress! Beli di Rumah Sakit / Medis (/beliobat).");

    if (g_KajurStress[playerid] <= 1.0)
        return SendErrorMessage(playerid, "Pikiranmu sudah tenang (Stress 0%%), tidak perlu minum obat sekarang.");

    new now = gettime();
    if (now < gStressMedCD[playerid]) {
        return SendErrorMessage(playerid, "Tunggu %d detik lagi sebelum minum Obat Stress berikutnya.", gStressMedCD[playerid] - now);
    }

    Inventory_Remove(playerid, "Obat Stress", 1);
    gStressMedCD[playerid] = now + STRESS_MED_COOLDOWN;

    new Float:before = g_KajurStress[playerid];
    KajurStress_Add(playerid, -STRESS_MED_REDUCE);
    KajurStress_Save(playerid);

    if (!IsPlayerInAnyVehicle(playerid)) {
        ApplyAnimation(playerid, "VENDING", "VEND_Drink2_P", 4.1, 0, 0, 0, 0, 0, 1);
    }
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s meminum sebutir Obat Pereda Stress dan menarik napas panjang.", ReturnName(playerid, 0, 1));
    SendServerMessage(playerid, "Obat Stress diminum! Tingkat stress turun dari "YELLOW"%.0f%% "WHITE"menjadi "GREEN"%.0f%%"WHITE".", before, g_KajurStress[playerid]);
    ShowKajurToast(playerid, TOAST_SUCCESS, "OBAT STRESS", sprintf("Stress turun ke %.0f%%! Pikiran terasa lebih tenang.", g_KajurStress[playerid]), 4000);
    return 1;
}

// ========================= MAIN STRESS TICK (3s) =========================

forward KajurStress_Tick();
public KajurStress_Tick()
{
    new now = gettime();

    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !SQL_IsCharacterLogged(i) || !IsPlayerSpawned(i))
            continue;

        if (!gStressLoaded[i] && PlayerData[i][pID] > 0) {
            KajurStress_Load(i);
            continue;
        }

        // Skip dead / hospitalized / jailed players from gaining stress
        if (PlayerData[i][pInjured] || PlayerData[i][pHospital] != -1)
            continue;

        new bool:adminExempt = (AccountData[i][pAdmin] > 0 && AccountData[i][pAdminDuty]);
        new pstate = GetPlayerState(i);
        new Float:delta = 0.0;

        // 1. Driving fast increases stress
        if (pstate == PLAYER_STATE_DRIVER) {
            if (gStressRelaxing[i]) gStressRelaxing[i] = false;

            new vid = GetPlayerVehicleID(i);
            if (IsValidVehicle(vid) && IsSpeedoVehicle(vid) && !adminExempt) {
                new spd = floatround(GetVehicleSpeed(vid, true));
                if (spd >= 155) {
                    delta += 2.4;
                } else if (spd >= 115) {
                    delta += 1.2;
                }
            }
        }
        // 2. On-foot stress relief (Public Relax Zone OR Quiet Place)
        else if (pstate == PLAYER_STATE_ONFOOT) {
            // Stop relaxing if player moves away / jumps / fights
            new keys, ud, lr;
            GetPlayerKeys(i, keys, ud, lr);
            if (gStressRelaxing[i] && (ud != 0 || lr != 0 || (keys & KEY_JUMP) || (keys & KEY_SPRINT))) {
                gStressRelaxing[i] = false;
                ClearAnimations(i, 1);
            }

            // Only relieve stress if didn't just shoot in the last 10s
            if (g_KajurStress[i] > 0.0 && (now - gStressLastShot[i]) >= 10) {
                new zoneIdx = KajurStress_GetRelaxZone(i);
                if (zoneIdx != -1) {
                    delta -= gStressRelaxing[i] ? 4.2 : 2.0;
                } else if (KajurStress_IsQuietSpot(i)) {
                    delta -= gStressRelaxing[i] ? 2.8 : 1.0;
                } else if (gStressRelaxing[i]) {
                    delta -= 1.4;
                }
            }
        }

        // 3. Severe hunger or thirst adds mild stress
        if (!adminExempt && (PlayerData[i][pHunger] < 15.0 || PlayerData[i][pEnergy] < 15.0)) {
            delta += 0.6;
        }

        if (delta != 0.0) {
            if (delta > 0.0 && now < g_KajurMethBuffUntil[i]) {
                // Immune to stress while Meth buff is active
                if (g_KajurStress[i] > 0.0) KajurStress_Set(i, 0.0);
            } else {
                KajurStress_Add(i, delta);
            }
        }

        // 4. Maintain/clear subtle screen effect & periodic gentle warning
        if (g_KajurStress[i] >= 80.0) {
            if (!gStressDrunkApplied[i] && GetPlayerDrunkLevel(i) < 2500) {
                SetPlayerDrunkLevel(i, 2800);
                gStressDrunkApplied[i] = true;
            }
            if (now - gStressLastWarn[i] >= 45) {
                gStressLastWarn[i] = now;
                ShowKajurToast(i, TOAST_ERROR, "STRESS TINGGI", "Pikiran sangat tegang! Cari tempat santai (/santai) atau minum Obat Stress.", 4500);
            }
        } else if (g_KajurStress[i] >= 60.0) {
            if (now - gStressLastWarn[i] >= 60) {
                gStressLastWarn[i] = now;
                ShowKajurToast(i, TOAST_WARNING, "MULAI STRESS", "Stress meningkat! Santai di taman/pantai (/santai) atau beli obat di RS.", 4500);
            }
        }
    }
    return 1;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_stats` (\
            `char_id` INT(11) NOT NULL,\
            `stress` FLOAT NOT NULL DEFAULT 0.0,\
            PRIMARY KEY (`char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    // Create Pharmacy / Apotek Stress pickups & labels at hospitals
    for (new i = 0; i < sizeof(arrHospitalDeliver); i++) {
        CreateDynamic3DTextLabel("[APOTEK RUMAH SAKIT]\n"WHITE"Ketik "YELLOW"/beliobat "WHITE"untuk beli Obat Pereda Stress ("GREEN"$75"WHITE")",
            X11_LIGHTBLUE, arrHospitalDeliver[i][0], arrHospitalDeliver[i][1], arrHospitalDeliver[i][2] + 1.0, 12.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0);
    }
    CreateDynamicPickup(1241, 23, -1265.45, -418.82, 14.17, -1, -1);
    CreateDynamic3DTextLabel("[APOTEK FARMASI]\n"WHITE"Ketik "YELLOW"/beliobat "WHITE"untuk beli Obat Stress ("GREEN"$75"WHITE")",
        X11_LIGHTBLUE, -1265.45, -418.82, 14.67, 10.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, -1, -1);

    // Subtle 3D landmarks at main Public Relax Zones
    for (new r = 0; r < sizeof(gRelaxZones); r++) {
        CreateDynamic3DTextLabel(sprintf("[AREA SANTAI - %s]\n"WHITE"Ketik "YELLOW"/santai "WHITE"untuk meredakan stress lebih cepat!", gRelaxZoneNames[r]),
            COLOR_GREEN, gRelaxZones[r][0], gRelaxZones[r][1], gRelaxZones[r][2] + 0.6, 20.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0);
    }

    if (gStressTimer != -1) KillTimer(gStressTimer);
    gStressTimer = SetTimer("KajurStress_Tick", 3000, true);

    print("[Green Line Module] Stress System, Relax Zones & Medical Pharmacy loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    g_KajurStress[playerid] = 0.0;
    gStressLoaded[playerid] = false;
    gStressRelaxing[playerid] = false;
    gStressDrunkApplied[playerid] = false;
    gStressLastShot[playerid] = 0;
    gStressLastWarn[playerid] = 0;
    gStressMedCD[playerid] = 0;
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (SQL_IsCharacterLogged(playerid) && !gStressLoaded[playerid] && PlayerData[playerid][pID] > 0) {
        KajurStress_Load(playerid);
    }
    gStressRelaxing[playerid] = false;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurStress_Save(playerid);
    gStressLoaded[playerid] = false;
    gStressRelaxing[playerid] = false;
    gStressDrunkApplied[playerid] = false;
    return 1;
}

hook OnPlayerWeaponShot(playerid, weaponid, hittype, hitid, Float:fX, Float:fY, Float:fZ)
{
    if (AccountData[playerid][pAdmin] > 0 && AccountData[playerid][pAdminDuty])
        return 1;

    new now = gettime();
    if (now != gStressLastShot[playerid]) {
        gStressLastShot[playerid] = now;
        new Float:gain = (GetFactionType(playerid) == FACTION_POLICE && PlayerData[playerid][pOnDuty]) ? 0.35 : 0.9;
        KajurStress_Add(playerid, gain);
    }
    return 1;
}

hook OnPlayerTakeDamage(playerid, issuerid, Float:amount, weaponid, bodypart)
{
    if (AccountData[playerid][pAdmin] > 0 && AccountData[playerid][pAdminDuty])
        return 1;

    if (amount >= 5.0 && IsPlayerSpawned(playerid)) {
        new Float:gain = amount * 0.12;
        if (gain > 4.0) gain = 4.0;
        KajurStress_Add(playerid, gain);
    }
    return 1;
}

// ========================= COMMANDS =========================

CMD:santai(playerid, params[])
{
    if (IsPlayerInAnyVehicle(playerid) || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus turun dari kendaraan dan dalam kondisi normal untuk bersantai.");

    if (gStressRelaxing[playerid]) {
        gStressRelaxing[playerid] = false;
        ClearAnimations(playerid, 1);
        SendServerMessage(playerid, "Kamu berhenti bersantai.");
        return 1;
    }

    gStressRelaxing[playerid] = true;
    ApplyAnimation(playerid, "BEACH", "Lay_Bac_Loop", 4.1, 1, 0, 0, 0, 0, 1);

    new zoneIdx = KajurStress_GetRelaxZone(playerid);
    if (zoneIdx != -1) {
        SendServerMessage(playerid, "Kamu bersantai di "GREEN"%s"WHITE"! Stress akan turun jauh lebih cepat. (Ketik /santai atau bergerak untuk berhenti)", gRelaxZoneNames[zoneIdx]);
        ShowKajurToast(playerid, TOAST_SUCCESS, "RELAKSASI CEPAT", sprintf("Bersantai di %s! Stress cepat mereda.", gRelaxZoneNames[zoneIdx]), 4000);
    } else if (KajurStress_IsQuietSpot(playerid)) {
        SendServerMessage(playerid, "Kamu bersantai di "CYAN"tempat sepi"WHITE". Stress perlahan menurun. (Bergerak atau /santai untuk berhenti)");
        ShowKajurToast(playerid, TOAST_INFO, "SANTAI DI TEMPAT SEPI", "Suasana tenang, stress berkurang perlahan.", 3500);
    } else {
        SendServerMessage(playerid, "Kamu mencoba menenangkan diri. Cari "YELLOW"tempat sepi"WHITE" atau "GREEN"taman/pantai"WHITE" agar stress turun lebih cepat!");
        ShowKajurToast(playerid, TOAST_INFO, "RELAKSASI", "Menenangkan pikiran... (Lebih cepat di pantai/taman/tempat sepi)", 3500);
    }
    return 1;
}

CMD:relax(playerid, params[])
    return cmd_santai(playerid, params);

CMD:beliobat(playerid, params[])
{
    if (!IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus spawn terlebih dahulu.");

    if (!KajurStress_IsNearPharmacy(playerid)) {
        return SendErrorMessage(playerid, "Kamu harus berada di Rumah Sakit (Apotek) atau di dekat petugas Medis (SAFD) untuk membeli Obat Stress!");
    }

    new qty = 1;
    sscanf(params, "D(1)", qty);
    if (qty < 1 || qty > 5)
        return SendSyntaxMessage(playerid, "/beliobat [jumlah 1-5] ($75/pil)");

    new total = qty * STRESS_MED_PRICE;
    if (GetMoney(playerid) < total)
        return SendErrorMessage(playerid, "Uang kamu tidak cukup! Butuh $%d untuk %d Obat Stress.", total, qty);

    new id = Inventory_Add(playerid, "Obat Stress", 1241, qty);
    if (id == -1)
        return SendErrorMessage(playerid, "Inventory kamu penuh atau sudah mencapai batas maksimal Obat Stress (10)!");

    GiveMoney(playerid, -total);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    SendServerMessage(playerid, "Kamu membeli "YELLOW"%d Obat Stress "WHITE"seharga "GREEN"$%d"WHITE". Gunakan "CYAN"/minumobat "WHITE"atau buka "CYAN"/invgrid"WHITE"!", qty, total);
    ShowKajurToast(playerid, TOAST_SUCCESS, "APOTEK RUMAH SAKIT", sprintf("Beli %d Obat Stress (-$%d). Pakai via /minumobat!", qty, total), 4500);
    return 1;
}

CMD:minumobat(playerid, params[])
{
    return KajurStress_UseMedicine(playerid);
}

// Medic Command: Terapi Relaksasi (Menyembuhkan Stress 100%)
CMD:terapi(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_MEDIC)
        return SendErrorMessage(playerid, "Hanya petugas Medis (SAFD) yang bisa memberikan terapi stress.");

    if (!PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Kamu harus sedang On-Duty Medis.");

    new targetid;
    if (sscanf(params, "u", targetid))
        return SendSyntaxMessage(playerid, "/terapi [playerid/PartOfName]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !IsPlayerNearPlayer(playerid, targetid, 5.0))
        return SendErrorMessage(playerid, "Player tersebut tidak online atau tidak berada di dekatmu.");

    KajurStress_Set(targetid, 0.0);
    KajurStress_Save(targetid);

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    PlayerPlaySound(targetid, 5201, 0.0, 0.0, 0.0);

    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s memberikan terapi relaksasi medis kepada %s hingga pikirannya kembali tenang.", ReturnName(playerid, 0, 1), ReturnName(targetid, 0, 1));
    SendCustomMessage(playerid, "MEDIS TERAPI", "Kamu menyembuhkan stress milik "YELLOW"%s "WHITE"(Stress kini "GREEN"0%%"WHITE").", ReturnName(targetid, 0));
    SendCustomMessage(targetid, "MEDIS TERAPI", "Medis "CYAN"%s "WHITE"memberikan terapi relaksasi! Tingkat stress kamu kini "GREEN"0%%"WHITE".", ReturnName(playerid, 0));
    ShowKajurToast(targetid, TOAST_SUCCESS, "TERAPI MEDIS", "Stress kamu sembuh total (0%) berkat perawatan Medis!", 4500);
    return 1;
}

CMD:healstress(playerid, params[])
    return cmd_terapi(playerid, params);

// Medic Command: Jual / Berikan Obat Stress langsung ke warga
CMD:jualobat(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_MEDIC)
        return SendErrorMessage(playerid, "Hanya petugas Medis (SAFD) yang bisa menjual Obat Stress.");

    if (!PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Kamu harus sedang On-Duty Medis.");

    new targetid, qty;
    if (sscanf(params, "uD(1)", targetid, qty))
        return SendSyntaxMessage(playerid, "/jualobat [playerid/PartOfName] [jumlah 1-5]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !IsPlayerNearPlayer(playerid, targetid, 5.0))
        return SendErrorMessage(playerid, "Player tersebut tidak online atau tidak di dekatmu.");

    if (qty < 1 || qty > 5)
        return SendErrorMessage(playerid, "Jumlah obat harus antara 1 sampai 5.");

    new total = qty * STRESS_MED_PRICE;
    if (GetMoney(targetid) < total)
        return SendErrorMessage(playerid, "Uang pasien tidak cukup (butuh $%d).", total);

    if (Inventory_Add(targetid, "Obat Stress", 1241, qty) == -1)
        return SendErrorMessage(playerid, "Inventory pasien penuh atau sudah batas maksimal Obat Stress.");

    GiveMoney(targetid, -total);
    GiveMoney(playerid, total);

    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s menyerahkan %d Obat Pereda Stress kepada %s.", ReturnName(playerid, 0, 1), qty, ReturnName(targetid, 0, 1));
    SendCustomMessage(playerid, "MEDIS FARMASI", "Kamu menjual "YELLOW"%d Obat Stress "WHITE"ke %s ("GREEN"+$%d"WHITE").", qty, ReturnName(targetid, 0), total);
    SendCustomMessage(targetid, "MEDIS FARMASI", "Kamu membeli "YELLOW"%d Obat Stress "WHITE"dari Medis %s (-$%d). Gunakan "CYAN"/minumobat"WHITE"!", qty, ReturnName(playerid, 0), total);
    ShowKajurToast(targetid, TOAST_SUCCESS, "OBAT STRESS DITERIMA", sprintf("Terima %d Obat Stress dari Medis. Pakai via /minumobat!", qty), 4500);
    return 1;
}

// ========================= ADMIN / DEV COMMANDS =========================

CMD:setstress(playerid, params[])
{
    if (CheckAdmin(playerid, 4))
        return PermissionError(playerid);

    new targetid, Float:amount;
    if (sscanf(params, "uf", targetid, amount))
        return SendSyntaxMessage(playerid, "/setstress [playerid/PartOfName] [0-100]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendErrorMessage(playerid, "Player tidak valid.");

    KajurStress_Set(targetid, amount);
    KajurStress_Save(targetid);
    SendServerMessage(playerid, "Stress milik %s diatur ke "YELLOW"%.0f%%"WHITE".", ReturnName(targetid, 0), g_KajurStress[targetid]);
    return 1;
}

CMD:setdrink(playerid, params[])
{
    if (CheckAdmin(playerid, 4))
        return PermissionError(playerid);

    new targetid, Float:amount;
    if (sscanf(params, "uf", targetid, amount))
        return SendSyntaxMessage(playerid, "/setdrink [playerid/PartOfName] [0-100]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendErrorMessage(playerid, "Player tidak valid.");

    SetPlayerEnergy(targetid, amount);
    SendServerMessage(playerid, "Minuman (Thirst/Energy) milik %s diatur ke "CYAN"%.0f%%"WHITE".", ReturnName(targetid, 0), PlayerData[targetid][pEnergy]);
    return 1;
}

CMD:sethunger(playerid, params[])
{
    if (CheckAdmin(playerid, 4))
        return PermissionError(playerid);

    new targetid, Float:amount;
    if (sscanf(params, "uf", targetid, amount))
        return SendSyntaxMessage(playerid, "/sethunger [playerid/PartOfName] [0-100]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendErrorMessage(playerid, "Player tidak valid.");

    SetPlayerHunger(targetid, amount);
    SendServerMessage(playerid, "Makanan (Hunger) milik %s diatur ke "GREEN"%.0f%%"WHITE".", ReturnName(targetid, 0), PlayerData[targetid][pHunger]);
    return 1;
}
