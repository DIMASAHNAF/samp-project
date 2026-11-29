/*==============================================================================
    Green Line Roleplay - Nexora Gameplay & RP Feature Pack
    Module: modules/kajur/greenline_nexora_pack.pwn

    Features (Ported from Nexora RP, Full Rebrand Green Line + Neon Green):
      #1  Tackle System              (/tackle, /tk)
      #2  SAPD Beanbag Shotgun       (/beanbag, /bb)
      #3  Green Line Gacha Crate     (/gacha)
      #4  Dadu RP & Duel Taruhan     (/dadu, /terimadadu)
      #5  Anti-RK Protection         (Otomatis on Death / Damage)
      #6  City CCTV Network          (/cctv, /addcctv, /delcctv + DB kajur_cctv)
      #7  Los Santos Treasure Hunt   (/treasure, /spawntreasure + Timer 60m)
==============================================================================*/

#if defined _GL_NEXORA_PACK_INC
    #endinput
#endif
#define _GL_NEXORA_PACK_INC

// ==================== CONSTANTS & THEME ====================
#define GLNP_GREEN_HEX      "{39FF14}"
#define GLNP_GREEN_COL      0x39FF14FF
#define GLNP_MINT_HEX       "{A7F3D0}"
#define GLNP_WHITE_HEX      "{FFFFFF}"
#define GLNP_GOLD_HEX       "{FACC15}"
#define GLNP_RED_HEX        "{EF4444}"
#define GLNP_GREY_HEX       "{94A3B8}"

#define GLNP_MAX_CCTV       40
#define GLNP_TREASURE_SPOTS 12

// ==================== TACKLE STATE ====================
static gTackle_Cooldown[MAX_PLAYERS] = {0, ...};

// ==================== BEANBAG SHOTGUN STATE ====================
static bool:gBeanbag_On[MAX_PLAYERS] = {false, ...};

// ==================== GACHA STATE ====================
static gGacha_Cooldown[MAX_PLAYERS] = {0, ...};

// ==================== DADU DUEL STATE ====================
static gDadu_Challenger[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gDadu_Bet[MAX_PLAYERS] = {0, ...};
static gDadu_Expire[MAX_PLAYERS] = {0, ...};
static gDadu_Cooldown[MAX_PLAYERS] = {0, ...};

// ==================== ANTI-RK STATE ====================
static Float:gRK_Pos[MAX_PLAYERS][3];
static gRK_Expire[MAX_PLAYERS] = {0, ...};
static gRK_KillerSQLID[MAX_PLAYERS] = {0, ...};
static gRK_KillerName[MAX_PLAYERS][MAX_PLAYER_NAME];
static gRK_LastWarn[MAX_PLAYERS] = {0, ...};

// ==================== CITY CCTV NETWORK STATE ====================
enum eGLCctv {
    cctvDbId,
    cctvName[48],
    Float:cctvX,
    Float:cctvY,
    Float:cctvZ,
    Float:cctvLX,
    Float:cctvLY,
    Float:cctvLZ,
    cctvInt,
    cctvVw
};
static gCctv_Data[GLNP_MAX_CCTV][eGLCctv];
static gCctv_Count = 0;

static bool:gCctv_Watching[MAX_PLAYERS] = {false, ...};
static gCctv_CurIdx[MAX_PLAYERS] = {0, ...};
static Float:gCctv_SavedPos[MAX_PLAYERS][4];
static gCctv_SavedInt[MAX_PLAYERS] = {0, ...};
static gCctv_SavedVw[MAX_PLAYERS] = {0, ...};

static const Float:gCctv_Seeds[6][9] = {
    {1481.2, -1725.4, 24.5, 1481.2, -1768.0, 14.0, 0.0, 0.0, 0.0},
    {1458.5, -1042.2, 32.0, 1458.5, -1012.0, 24.0, 0.0, 0.0, 0.0},
    {1684.0, -2288.0, 26.0, 1684.0, -2332.0, 14.0, 0.0, 0.0, 0.0},
    {388.5,  -2028.0, 18.5, 370.0,  -2065.0, 8.0,  0.0, 0.0, 0.0},
    {1192.0, -922.0,  52.0, 1192.0, -885.0,  43.0, 0.0, 0.0, 0.0},
    {1935.0, -1775.0, 22.0, 1935.0, -1795.0, 13.5, 0.0, 0.0, 0.0}
};
static const gCctv_SeedNames[6][48] = {
    "Pershing Square & LSPD",
    "Bank Sentral Los Santos",
    "Bandara Internasional LSIA",
    "Dermaga Santa Maria Pier",
    "Vinewood Boulevard",
    "Idlewood Gas & 24/7"
};

// ==================== #10 TREASURE HUNT STATE ====================
static bool:gTreasure_Active = false;
static gTreasure_Spot = -1;
static gTreasure_Obj = INVALID_STREAMER_ID;
static gTreasure_Glow = INVALID_STREAMER_ID;
static Text3D:gTreasure_Label = Text3D:INVALID_3DTEXT_ID;
static gTreasure_ClaimDelay[MAX_PLAYERS] = {0, ...};

static const Float:gTreasure_Coords[GLNP_TREASURE_SPOTS][3] = {
    {-2316.8, -1637.4, 483.7},
    {153.2,   -1951.8, 47.2},
    {1418.4,  -808.5,  85.1},
    {1174.9,  -2037.1, 69.0},
    {2281.5,  -75.2,   26.5},
    {836.2,   -1812.3, 12.6},
    {2472.1,  -1290.6, 30.8},
    {2748.4,  -2448.1, 13.6},
    {1325.4,  -889.2,  39.6},
    {2909.6,  -1958.4, 2.5},
    {319.8,   -1519.2, 24.9},
    {1379.5,  259.6,   19.6}
};
static const gTreasure_Names[GLNP_TREASURE_SPOTS][40] = {
    "Puncak Mount Chiliad",
    "Mercusuar Santa Maria",
    "Bukit Vinewood Sign",
    "Observatorium Verdant Bluffs",
    "Dermaga Palomino Creek",
    "Verona Beach Concert Stage",
    "Bukit Las Colinas",
    "Pelabuhan Ocean Docks",
    "Mulholland Intersection",
    "Pantai Playa del Seville",
    "Kanal Rodeo Market",
    "Lumbung Montgomery"
};

// ==================== SHARED UTILITY HELPERS ====================
stock static GLNP_SaveGold(playerid)
{
    if (!SQL_IsCharacterLogged(playerid)) return 0;
    new q[160];
    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `characters` SET `Gold` = '%d' WHERE `ID` = '%d'", PlayerData[playerid][pGold], PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, q);
    return 1;
}

stock static GLNP_IsPlayerAble(playerid)
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid)) return 0;
    if (PlayerData[playerid][pJailTime] > 0 || PlayerData[playerid][pPrisoned] || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pStunned]) return 0;
    if (IsPlayerInEvent(playerid)) return 0;
    return 1;
}

// ==================== #9 CCTV DB & VIEW HELPERS ====================
stock static GLNP_ApplyCctvView(playerid, idx)
{
    if (idx < 0 || idx >= gCctv_Count) return 0;
    gCctv_CurIdx[playerid] = idx;
    SetPlayerInterior(playerid, gCctv_Data[idx][cctvInt]);
    SetPlayerVirtualWorld(playerid, gCctv_Data[idx][cctvVw]);
    SetPlayerCameraPos(playerid, gCctv_Data[idx][cctvX], gCctv_Data[idx][cctvY], gCctv_Data[idx][cctvZ]);
    SetPlayerCameraLookAt(playerid, gCctv_Data[idx][cctvLX], gCctv_Data[idx][cctvLY], gCctv_Data[idx][cctvLZ]);
    TogglePlayerControllable(playerid, 0);

    new msg[128];
    format(msg, sizeof(msg), "[CCTV #%d/%d] %s | Gunakan /cctv untuk ganti kamera atau keluar.", idx + 1, gCctv_Count, gCctv_Data[idx][cctvName]);
    ShowKajurToast(playerid, TOAST_INFO, "MONITORING CCTV", msg, 4500);
    return 1;
}

stock static GLNP_ExitCctv(playerid, bool:silent = false)
{
    if (!gCctv_Watching[playerid]) return 0;
    gCctv_Watching[playerid] = false;
    SetPlayerInterior(playerid, gCctv_SavedInt[playerid]);
    SetPlayerVirtualWorld(playerid, gCctv_SavedVw[playerid]);
    SetPlayerPos(playerid, gCctv_SavedPos[playerid][0], gCctv_SavedPos[playerid][1], gCctv_SavedPos[playerid][2]);
    SetPlayerFacingAngle(playerid, gCctv_SavedPos[playerid][3]);
    SetCameraBehindPlayer(playerid);
    TogglePlayerControllable(playerid, 1);
    if (!silent) ShowKajurToast(playerid, TOAST_INFO, "CCTV DITUTUP", "Kembali ke pandangan karakter normal.", 2500);
    return 1;
}

forward GLNP_OnCctvLoaded();
public GLNP_OnCctvLoaded()
{
    new rows = cache_num_rows();
    gCctv_Count = 0;

    if (rows == 0)
    {
        for (new i = 0; i < 6; i++)
        {
            gCctv_Data[i][cctvDbId] = i + 1;
            format(gCctv_Data[i][cctvName], 48, "%s", gCctv_SeedNames[i]);
            gCctv_Data[i][cctvX]  = gCctv_Seeds[i][0];
            gCctv_Data[i][cctvY]  = gCctv_Seeds[i][1];
            gCctv_Data[i][cctvZ]  = gCctv_Seeds[i][2];
            gCctv_Data[i][cctvLX] = gCctv_Seeds[i][3];
            gCctv_Data[i][cctvLY] = gCctv_Seeds[i][4];
            gCctv_Data[i][cctvLZ] = gCctv_Seeds[i][5];
            gCctv_Data[i][cctvInt] = 0;
            gCctv_Data[i][cctvVw]  = 0;

            new q[256];
            mysql_format(g_iHandle, q, sizeof(q),
                "INSERT INTO `kajur_cctv` (`name`,`x`,`y`,`z`,`lx`,`ly`,`lz`,`interior`,`vw`) VALUES ('%e','%.3f','%.3f','%.3f','%.3f','%.3f','%.3f',0,0)",
                gCctv_SeedNames[i], gCctv_Seeds[i][0], gCctv_Seeds[i][1], gCctv_Seeds[i][2], gCctv_Seeds[i][3], gCctv_Seeds[i][4], gCctv_Seeds[i][5]);
            mysql_tquery(g_iHandle, q);
        }
        gCctv_Count = 6;
        printf("[GreenLine Pack] Seeded 6 default Los Santos CCTV cameras.");
        return 1;
    }

    new limit = (rows > GLNP_MAX_CCTV) ? GLNP_MAX_CCTV : rows;
    for (new i = 0; i < limit; i++)
    {
        cache_get_value_name_int(i, "id", gCctv_Data[i][cctvDbId]);
        cache_get_value_name(i, "name", gCctv_Data[i][cctvName], 48);
        cache_get_value_name_float(i, "x", gCctv_Data[i][cctvX]);
        cache_get_value_name_float(i, "y", gCctv_Data[i][cctvY]);
        cache_get_value_name_float(i, "z", gCctv_Data[i][cctvZ]);
        cache_get_value_name_float(i, "lx", gCctv_Data[i][cctvLX]);
        cache_get_value_name_float(i, "ly", gCctv_Data[i][cctvLY]);
        cache_get_value_name_float(i, "lz", gCctv_Data[i][cctvLZ]);
        cache_get_value_name_int(i, "interior", gCctv_Data[i][cctvInt]);
        cache_get_value_name_int(i, "vw", gCctv_Data[i][cctvVw]);
        gCctv_Count++;
    }
    printf("[GreenLine Pack] Loaded %d City CCTV cameras from database.", gCctv_Count);
    return 1;
}

// ==================== #10 TREASURE HUNT HELPERS ====================
stock static GLNP_DestroyTreasure()
{
    if (IsValidDynamicObject(gTreasure_Obj)) DestroyDynamicObject(gTreasure_Obj);
    if (IsValidDynamicObject(gTreasure_Glow)) DestroyDynamicObject(gTreasure_Glow);
    if (IsValidDynamic3DTextLabel(gTreasure_Label)) DestroyDynamic3DTextLabel(gTreasure_Label);
    gTreasure_Obj = INVALID_STREAMER_ID;
    gTreasure_Glow = INVALID_STREAMER_ID;
    gTreasure_Label = Text3D:INVALID_3DTEXT_ID;
    gTreasure_Active = false;
    gTreasure_Spot = -1;
}

stock static GLNP_SpawnTreasure(spot = -1)
{
    GLNP_DestroyTreasure();
    if (spot < 0 || spot >= GLNP_TREASURE_SPOTS) spot = random(GLNP_TREASURE_SPOTS);
    gTreasure_Spot = spot;
    gTreasure_Active = true;

    new Float:tx = gTreasure_Coords[spot][0];
    new Float:ty = gTreasure_Coords[spot][1];
    new Float:tz = gTreasure_Coords[spot][2];

    gTreasure_Obj = CreateDynamicObject(19918, tx, ty, tz - 0.55, 0.0, 0.0, 0.0, 0, 0, -1, 150.0);
    gTreasure_Glow = CreateDynamicObject(19130, tx, ty, tz + 0.65, 0.0, 0.0, 0.0, 0, 0, -1, 150.0);
    gTreasure_Label = CreateDynamic3DTextLabel(
        "{39FF14}[HARTA KARUN GREEN LINE]\n{FFFFFF}Ketik {FACC15}/treasure {FFFFFF}untuk mengambil hadiah!",
        GLNP_GREEN_COL, tx, ty, tz + 0.45, 18.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 1, 0, 0
    );

    SendClientMessageToAllEx(GLNP_GREEN_COL, "[TREASURE HUNT] {FFFFFF}Peti Harta Karun Green Line muncul di sekitar {39FF14}%s{FFFFFF}! Gunakan {FACC15}/treasure {FFFFFF}untuk melacak & klaim.", gTreasure_Names[spot]);
    return 1;
}

// ==================== TIMERS ====================
timer GLNP_Untackle[4000](playerid)
{
    if (!IsPlayerConnected(playerid)) return;
    if (!PlayerData[playerid][pCuffed] && !PlayerData[playerid][pInjured])
    {
        PlayerData[playerid][pStunned] = 0;
        TogglePlayerControllable(playerid, 1);
        ClearAnimations(playerid);
    }
}

timer GLNP_UnstunBeanbag[6000](playerid)
{
    if (!IsPlayerConnected(playerid)) return;
    if (!PlayerData[playerid][pCuffed] && !PlayerData[playerid][pInjured])
    {
        PlayerData[playerid][pStunned] = 0;
        TogglePlayerControllable(playerid, 1);
        ClearAnimations(playerid);
    }
}

ptask GLNP_SecondTick[1000](playerid)
{
    if (!SQL_IsCharacterLogged(playerid)) return;

    if (gRK_Expire[playerid] > 0)
    {
        new now = gettime();
        if (now >= gRK_Expire[playerid])
        {
            gRK_Expire[playerid] = 0;
            gRK_KillerSQLID[playerid] = 0;
            gRK_KillerName[playerid][0] = EOS;
        }
        else if (IsPlayerSpawned(playerid) && !PlayerData[playerid][pInjured] && !IsPlayerInEvent(playerid))
        {
            if (GetPlayerInterior(playerid) == 0 && GetPlayerVirtualWorld(playerid) == 0 && !IsPlayerDuty(playerid))
            {
                if (IsPlayerInRangeOfPoint(playerid, 55.0, gRK_Pos[playerid][0], gRK_Pos[playerid][1], gRK_Pos[playerid][2]))
                {
                    if (now - gRK_LastWarn[playerid] >= 12)
                    {
                        gRK_LastWarn[playerid] = now;
                        new rem = gRK_Expire[playerid] - now;
                        ShowKajurToast(playerid, TOAST_ERROR, "PERINGATAN ANTI-RK", sprintf("Kamu berada di area kematianmu! Jauhi lokasi ini (%d dtk tersisa).", rem), 4000);
                    }
                }
            }
        }
    }
}

task GLNP_TreasureHourly[3600000]()
{
    if (!gTreasure_Active)
    {
        GLNP_SpawnTreasure(-1);
    }
}

// ==================== LIFECYCLE HOOKS ====================
#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle, "SELECT `id`,`name`,`x`,`y`,`z`,`lx`,`ly`,`lz`,`interior`,`vw` FROM `kajur_cctv` ORDER BY `id` ASC LIMIT 40", "GLNP_OnCctvLoaded");
    printf("[Green Line Module] Nexora Feature Pack loaded (Tackle/Beanbag/Gacha/Dadu/Anti-RK/CCTV/Treasure).");
    return 1;
}

hook OnGameModeExit()
{
    GLNP_DestroyTreasure();
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gTackle_Cooldown[playerid] = 0;
    gBeanbag_On[playerid] = false;
    gGacha_Cooldown[playerid] = 0;

    gDadu_Challenger[playerid] = INVALID_PLAYER_ID;
    gDadu_Bet[playerid] = 0;
    gDadu_Expire[playerid] = 0;
    gDadu_Cooldown[playerid] = 0;

    gRK_Expire[playerid] = 0;
    gRK_KillerSQLID[playerid] = 0;
    gRK_KillerName[playerid][0] = EOS;
    gRK_LastWarn[playerid] = 0;

    gCctv_Watching[playerid] = false;
    gCctv_CurIdx[playerid] = 0;
    gTreasure_ClaimDelay[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    gBeanbag_On[playerid] = false;
    gCctv_Watching[playerid] = false;
    gDadu_Challenger[playerid] = INVALID_PLAYER_ID;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    if (gCctv_Watching[playerid]) GLNP_ExitCctv(playerid, true);
    gBeanbag_On[playerid] = false;

    if (SQL_IsCharacterLogged(playerid) && !IsPlayerInEvent(playerid))
    {
        if (killerid != INVALID_PLAYER_ID && killerid != playerid && SQL_IsCharacterLogged(killerid) && !AccountData[killerid][pAdminDuty])
        {
            GetPlayerPos(playerid, gRK_Pos[playerid][0], gRK_Pos[playerid][1], gRK_Pos[playerid][2]);
            gRK_Expire[playerid] = gettime() + 600;
            gRK_KillerSQLID[playerid] = PlayerData[killerid][pID];
            format(gRK_KillerName[playerid], MAX_PLAYER_NAME, "%s", ReturnName(killerid, 0));
            SendCustomMessage(playerid, "ANTI-RK", "Zona kematian tercatat (10 menit). Hindari area TKP & jangan membalas dendam ke pembunuhmu.");
        }
    }
    return 1;
}

hook OnPlayerTakeDamage(playerid, issuerid, Float:amount, weaponid, bodypart)
{
    if (issuerid != INVALID_PLAYER_ID && IsPlayerConnected(issuerid))
    {
        // #4 Beanbag Shotgun: Non-Lethal Knockdown
        if (gBeanbag_On[issuerid] && weaponid == 25 && GetFactionType(issuerid) == FACTION_POLICE && IsPlayerDuty(issuerid))
        {
            if (!AccountData[playerid][pAdminDuty] && !IsPlayerInEvent(playerid))
            {
                new Float:curHp = ReturnHealth(playerid);
                if (curHp < 100.0)
                {
                    new Float:restored = curHp + amount;
                    if (restored > 100.0) restored = 100.0;
                    SetPlayerHealth(playerid, restored);
                }

                if (GetPlayerState(playerid) == PLAYER_STATE_ONFOOT && !PlayerData[playerid][pStunned] && GetPlayerDistanceFromPlayer(issuerid, playerid) <= 20.0)
                {
                    PlayerData[playerid][pStunned] = 6;
                    TogglePlayerControllable(playerid, 0);
                    ApplyAnimation(playerid, "CRACK", "crckdeth4", 4.0, 0, 0, 0, 1, 0, 1);
                    defer GLNP_UnstunBeanbag[6000](playerid);
                    SendNearbyMessage(issuerid, 18.0, X11_PLUM, "* %s menembakkan peluru karet Beanbag ke %s hingga terjatuh lemas.", ReturnName(issuerid, 0, 1), ReturnName(playerid, 0, 1));
                    ShowKajurToast(playerid, TOAST_ERROR, "TERKENA BEANBAG", "Kamu terjatuh lemas selama 6 detik akibat peluru karet SAPD!", 3500);
                }
            }
        }

        // #7 Anti-RK Damage Monitor
        if (gRK_Expire[issuerid] > gettime() && gRK_KillerSQLID[issuerid] > 0 && PlayerData[playerid][pID] == gRK_KillerSQLID[issuerid])
        {
            if (!IsPlayerInEvent(issuerid) && !AccountData[issuerid][pAdminDuty])
            {
                SendAdminMessage(X11_TOMATO_1, "[ANTI-RK] %s (%d) terindikasi membalas dendam ke %s (%d) sebelum timer RK berakhir!", ReturnName(issuerid, 0), issuerid, ReturnName(playerid, 0), playerid);
                ShowKajurToast(issuerid, TOAST_ERROR, "PELANGGARAN ANTI-RK", "Dilarang menyerang pembunuhmu sebelum waktu RK selesai!", 4000);
            }
        }
    }
    return 1;
}

// ==================== DIALOGS ====================
Dialog:GLPack_Gacha(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!GLNP_IsPlayerAble(playerid)) return SendErrorMessage(playerid, "Kamu tidak dapat membuka gacha dalam kondisi saat ini.");

    new now = gettime();
    if (now < gGacha_Cooldown[playerid])
    {
        return SendErrorMessage(playerid, "Tunggu %d detik sebelum membuka gacha lagi.", gGacha_Cooldown[playerid] - now);
    }

    if (listitem == 0)
    {
        if (GetMoney(playerid) < 2500) return SendErrorMessage(playerid, "Uang kamu tidak cukup ($2,500 diperlukan).");
        GiveMoney(playerid, -2500);
        gGacha_Cooldown[playerid] = now + 15;

        new roll = random(100);
        if (roll < 35)
        {
            new cash = 1500 + random(2001);
            GiveMoney(playerid, cash);
            ShowKajurToast(playerid, TOAST_INFO, "SILVER CRATE", sprintf("Hadiah Tunai: %s!", FormatNumber(cash)), 4000);
            SendCustomMessage(playerid, "GACHA", "Silver Crate dibuka -> kamu mendapatkan "GREEN"%s"WHITE"!", FormatNumber(cash));
        }
        else if (roll < 65)
        {
            Inventory_Add(playerid, "Repair Kit", 19921, 1);
            Inventory_Add(playerid, "Medkit", 11738, 1);
            ShowKajurToast(playerid, TOAST_SUCCESS, "SILVER CRATE", "Mendapatkan 1x Repair Kit + 1x Medkit!", 4000);
            SendCustomMessage(playerid, "GACHA", "Silver Crate dibuka -> kamu mendapatkan "GREEN"1x Repair Kit & 1x Medkit"WHITE"!");
        }
        else if (roll < 85)
        {
            Inventory_Add(playerid, "Lockpick", 19804, 1);
            ShowKajurToast(playerid, TOAST_SUCCESS, "SILVER CRATE", "Langka! Mendapatkan 1x Lockpick.", 4000);
            SendCustomMessage(playerid, "GACHA", "Silver Crate dibuka -> kamu mendapatkan "YELLOW"1x Lockpick"WHITE"!");
        }
        else if (roll < 96)
        {
            new gold = 5 + random(11);
            PlayerData[playerid][pGold] += gold;
            GLNP_SaveGold(playerid);
            ShowKajurToast(playerid, TOAST_SUCCESS, "SILVER CRATE", sprintf("Bonus +%d Gold Coin!", gold), 4500);
            SendCustomMessage(playerid, "GACHA", "Silver Crate dibuka -> kamu mendapatkan "YELLOW"%d Gold"WHITE"!", gold);
        }
        else
        {
            GiveMoney(playerid, 15000);
            ShowKajurToast(playerid, TOAST_SUCCESS, "JACKPOT SILVER!", "Hadiah Utama $15,000 masuk dompetmu!", 5500);
            SendClientMessageToAllEx(GLNP_GREEN_COL, "[GREEN LINE GACHA] {FFFFFF}%s baru saja memenangkan {FACC15}JACKPOT $15,000 {FFFFFF}dari Silver Crate!", ReturnName(playerid, 0));
        }
    }
    else if (listitem == 1)
    {
        if (PlayerData[playerid][pGold] < 50) return SendErrorMessage(playerid, "Gold kamu tidak cukup (50 Gold diperlukan).");
        PlayerData[playerid][pGold] -= 50;
        GLNP_SaveGold(playerid);
        gGacha_Cooldown[playerid] = now + 15;

        new roll = random(100);
        if (roll < 35)
        {
            new cash = 12000 + random(18001);
            GiveMoney(playerid, cash);
            ShowKajurToast(playerid, TOAST_SUCCESS, "NEON VIP CRATE", sprintf("Hadiah Tunai: %s!", FormatNumber(cash)), 4500);
            SendCustomMessage(playerid, "GACHA", "Neon VIP Crate dibuka -> kamu mendapatkan "GREEN"%s"WHITE"!", FormatNumber(cash));
        }
        else if (roll < 65)
        {
            Inventory_Add(playerid, "Portable Radio", 18868, 1);
            Inventory_Add(playerid, "Baterai HT", 18874, 2);
            ShowKajurToast(playerid, TOAST_SUCCESS, "NEON VIP CRATE", "Paket Taktis: Portable Radio + 2x Baterai HT!", 4500);
            SendCustomMessage(playerid, "GACHA", "Neon VIP Crate dibuka -> "GREEN"1x Portable Radio & 2x Baterai HT"WHITE"!");
        }
        else if (roll < 85)
        {
            new gold = 60 + random(61);
            PlayerData[playerid][pGold] += gold;
            GLNP_SaveGold(playerid);
            ShowKajurToast(playerid, TOAST_SUCCESS, "NEON VIP CRATE", sprintf("Gold Multiplier: +%d Gold!", gold), 4500);
            SendCustomMessage(playerid, "GACHA", "Neon VIP Crate dibuka -> profit "YELLOW"%d Gold"WHITE"!", gold);
        }
        else if (roll < 95)
        {
            Inventory_Add(playerid, "Lockpick", 19804, 3);
            GiveMoney(playerid, 15000);
            ShowKajurToast(playerid, TOAST_SUCCESS, "NEON VIP CRATE", "3x Lockpick + $15,000 Tunai!", 4500);
            SendCustomMessage(playerid, "GACHA", "Neon VIP Crate dibuka -> "YELLOW"3x Lockpick + $15,000"WHITE"!");
        }
        else
        {
            GiveMoney(playerid, 75000);
            PlayerData[playerid][pGold] += 100;
            GLNP_SaveGold(playerid);
            ShowKajurToast(playerid, TOAST_SUCCESS, "GRAND JACKPOT!", "$75,000 + 100 Gold berhasil diraih!", 6000);
            SendClientMessageToAllEx(GLNP_GREEN_COL, "[GREEN LINE GACHA] {FFFFFF}%s meraih {39FF14}GRAND JACKPOT ($75,000 + 100 Gold) {FFFFFF}di Neon VIP Crate!", ReturnName(playerid, 0));
        }
    }
    return 1;
}

Dialog:GLPack_CctvMenu(playerid, response, listitem, inputtext[])
{
    if (!response)
    {
        if (gCctv_Watching[playerid]) GLNP_ExitCctv(playerid);
        return 1;
    }

    if (listitem == 0 && gCctv_Watching[playerid])
    {
        GLNP_ExitCctv(playerid);
        return 1;
    }

    new idx = gCctv_Watching[playerid] ? (listitem - 1) : listitem;
    if (idx < 0 || idx >= gCctv_Count) return 1;

    if (!gCctv_Watching[playerid])
    {
        GetPlayerPos(playerid, gCctv_SavedPos[playerid][0], gCctv_SavedPos[playerid][1], gCctv_SavedPos[playerid][2]);
        GetPlayerFacingAngle(playerid, gCctv_SavedPos[playerid][3]);
        gCctv_SavedInt[playerid] = GetPlayerInterior(playerid);
        gCctv_SavedVw[playerid] = GetPlayerVirtualWorld(playerid);
        gCctv_Watching[playerid] = true;
    }

    GLNP_ApplyCctvView(playerid, idx);
    return 1;
}

// ==================== COMMANDS ====================

// #1 Tackle System
CMD:tackle(playerid, params[])
{
    if (!GLNP_IsPlayerAble(playerid) || GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Tidak dapat melakukan tackle dalam posisi ini.");

    new now = gettime();
    if (now < gTackle_Cooldown[playerid])
        return SendErrorMessage(playerid, "Tunggu %d detik sebelum melakukan tackle lagi.", gTackle_Cooldown[playerid] - now);

    new targetid = INVALID_PLAYER_ID;
    if (!sscanf(params, "u", targetid))
    {
        if (targetid == playerid || !IsPlayerConnected(targetid) || !SQL_IsCharacterLogged(targetid))
            return SendErrorMessage(playerid, "Target tidak valid.");
    }
    else
    {
        new Float:best = 3.2;
        foreach (new i : Player)
        {
            if (i == playerid || !SQL_IsCharacterLogged(i) || !IsPlayerSpawned(i)) continue;
            if (GetPlayerState(i) != PLAYER_STATE_ONFOOT) continue;
            new Float:d = GetPlayerDistanceFromPlayer(playerid, i);
            if (d < best) { best = d; targetid = i; }
        }
        if (targetid == INVALID_PLAYER_ID)
            return SendErrorMessage(playerid, "Tidak ada orang di jangkauanmu (maks 3 meter).");
    }

    if (GetPlayerState(targetid) != PLAYER_STATE_ONFOOT || GetPlayerDistanceFromPlayer(playerid, targetid) > 3.2)
        return SendErrorMessage(playerid, "Target terlalu jauh atau sedang berada di kendaraan.");

    if (PlayerData[targetid][pInjured] || PlayerData[targetid][pCuffed] || PlayerData[targetid][pStunned] || AccountData[targetid][pAdminDuty])
        return SendErrorMessage(playerid, "Target tidak bisa ditackle saat ini.");

    gTackle_Cooldown[playerid] = now + 20;
    ApplyAnimation(playerid, "FIGHT_B", "FightB_G", 4.1, 0, 1, 1, 0, 0, 1);
    ApplyAnimation(targetid, "PED", "KO_shot_front", 4.1, 0, 1, 1, 1, 0, 1);

    PlayerData[targetid][pStunned] = 4;
    TogglePlayerControllable(targetid, 0);
    defer GLNP_Untackle[4000](targetid);

    SendNearbyMessage(playerid, 18.0, X11_PLUM, "* %s menerjang dan menjatuhkan %s ke tanah!", ReturnName(playerid, 0, 1), ReturnName(targetid, 0, 1));
    ShowKajurToast(targetid, TOAST_ERROR, "DITACKLE!", sprintf("%s menjatuhkanmu selama 4 detik.", ReturnName(playerid, 0)), 3000);
    return 1;
}
CMD:tk(playerid, params[]) return cmd_tackle(playerid, params);

// #4 SAPD Beanbag Shotgun
CMD:beanbag(playerid, params[])
{
    if (!GLNP_IsPlayerAble(playerid) || GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Harus dalam keadaan berdiri dan siap.");

    if (GetFactionType(playerid) != FACTION_POLICE || !IsPlayerDuty(playerid))
        return SendErrorMessage(playerid, "Khusus anggota SAPD yang sedang On-Duty.");

    if (!gBeanbag_On[playerid])
    {
        gBeanbag_On[playerid] = true;
        PlayerData[playerid][pTazer] = 0;
        ResetPlayerWeapons(playerid);
        GivePlayerWeapon(playerid, 25, 250);
        SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s mengisi Shotgun dengan peluru karet Non-Lethal (Beanbag).", ReturnName(playerid, 0, 1));
        ShowKajurToast(playerid, TOAST_SUCCESS, "BEANBAG SHOTGUN", "Mode peluru karet aktif! Tembakan melumpuhkan tanpa membunuh.", 4000);
    }
    else
    {
        gBeanbag_On[playerid] = false;
        RefreshFactionWeapon(playerid);
        SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s menyimpan Beanbag Shotgun kembali ke rak dinas.", ReturnName(playerid, 0, 1));
        ShowKajurToast(playerid, TOAST_INFO, "BEANBAG DIMATIKAN", "Senjata dinas dikembalikan ke mode standar.", 3000);
    }
    return 1;
}
CMD:bb(playerid, params[]) return cmd_beanbag(playerid, params);

// #5 Green Line Gacha
CMD:gacha(playerid, params[])
{
    if (!GLNP_IsPlayerAble(playerid)) return SendErrorMessage(playerid, "Tidak bisa membuka gacha saat ini.");

    new body[320], cap[64];
    format(cap, sizeof(cap), "Green Line - Lucky Gacha (%d Gold)", PlayerData[playerid][pGold]);
    format(body, sizeof(body),
        "Peti Gacha\tBiaya\tHadiah Utama\n" \
        GLNP_WHITE_HEX "1. Silver Crate\t" GLNP_GREEN_HEX "$2,500\t$15,000 / Lockpick / Gold\n" \
        GLNP_GREEN_HEX "2. Neon Green VIP Crate\t" GLNP_GOLD_HEX "50 Gold\t$75,000 + 100 Gold / HT Set");
    Dialog_Show(playerid, GLPack_Gacha, DIALOG_STYLE_TABLIST_HEADERS, cap, body, "Buka Crate", "Tutup");
    return 1;
}

// #6 Dadu RP & Duel Taruhan
CMD:dadu(playerid, params[])
{
    if (!GLNP_IsPlayerAble(playerid)) return SendErrorMessage(playerid, "Tidak bisa melempar dadu sekarang.");

    new now = gettime();
    if (now < gDadu_Cooldown[playerid])
        return SendErrorMessage(playerid, "Tunggu %d detik sebelum melempar dadu lagi.", gDadu_Cooldown[playerid] - now);

    new targetid, bet;
    if (sscanf(params, "ud", targetid, bet))
    {
        gDadu_Cooldown[playerid] = now + 4;
        new roll = 1 + random(6);
        SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s melempar sebuah dadu ke meja dan muncul angka [ %d ].", ReturnName(playerid, 0, 1), roll);
        return 1;
    }

    if (targetid == playerid || !IsPlayerConnected(targetid) || !GLNP_IsPlayerAble(targetid))
        return SendErrorMessage(playerid, "Target duel dadu tidak valid atau sedang tidak siap.");

    if (GetPlayerDistanceFromPlayer(playerid, targetid) > 6.0)
        return SendErrorMessage(playerid, "Kamu harus berada dalam jarak 6 meter dari target.");

    if (bet < 100 || bet > 100000)
        return SendErrorMessage(playerid, "Taruhan harus antara $100 hingga $100,000.");

    if (GetMoney(playerid) < bet)
        return SendErrorMessage(playerid, "Uang tunai kamu tidak cukup untuk taruhan %s.", FormatNumber(bet));

    if (GetMoney(targetid) < bet)
        return SendErrorMessage(playerid, "Uang tunai lawan tidak cukup untuk taruhan %s.", FormatNumber(bet));

    gDadu_Cooldown[playerid] = now + 8;
    gDadu_Challenger[targetid] = playerid;
    gDadu_Bet[targetid] = bet;
    gDadu_Expire[targetid] = now + 30;

    SendCustomMessage(playerid, "DADU DUEL", "Tantangan duel dadu %s dikirim ke %s (berlaku 30 detik).", FormatNumber(bet), ReturnName(targetid, 0));
    SendCustomMessage(targetid, "DADU DUEL", "%s menantangmu duel dadu taruhan "GREEN"%s"WHITE"! Ketik "YELLOW"/terimadadu"WHITE" untuk menerima.", ReturnName(playerid, 0), FormatNumber(bet));
    return 1;
}

CMD:terimadadu(playerid, params[])
{
    if (!GLNP_IsPlayerAble(playerid)) return SendErrorMessage(playerid, "Kamu tidak bisa menerima duel sekarang.");

    new challenger = gDadu_Challenger[playerid];
    new bet = gDadu_Bet[playerid];
    if (challenger == INVALID_PLAYER_ID || gettime() > gDadu_Expire[playerid])
    {
        gDadu_Challenger[playerid] = INVALID_PLAYER_ID;
        gDadu_Bet[playerid] = 0;
        return SendErrorMessage(playerid, "Tidak ada tantangan duel dadu yang aktif atau sudah kadaluarsa.");
    }

    if (!IsPlayerConnected(challenger) || !GLNP_IsPlayerAble(challenger) || GetPlayerDistanceFromPlayer(playerid, challenger) > 6.0)
        return SendErrorMessage(playerid, "Penantang sudah menjauh atau tidak tersedia.");

    if (bet < 100 || bet > 100000 || GetMoney(playerid) < bet || GetMoney(challenger) < bet)
    {
        gDadu_Challenger[playerid] = INVALID_PLAYER_ID;
        gDadu_Bet[playerid] = 0;
        return SendErrorMessage(playerid, "Saldo salah satu pemain tidak lagi mencukupi taruhan.");
    }

    gDadu_Challenger[playerid] = INVALID_PLAYER_ID;
    gDadu_Bet[playerid] = 0;
    gDadu_Expire[playerid] = 0;

    new r1 = (1 + random(6)) + (1 + random(6));
    new r2 = (1 + random(6)) + (1 + random(6));

    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* [DUEL DADU %s] %s mendapat [%d] vs %s mendapat [%d]!", FormatNumber(bet), ReturnName(challenger, 0), r1, ReturnName(playerid, 0), r2);
    if (r1 > r2)
    {
        GiveMoney(challenger, bet);
        GiveMoney(playerid, -bet);
        ShowKajurToast(challenger, TOAST_SUCCESS, "MENANG DUEL DADU", sprintf("Memenangkan %s melawan %s!", FormatNumber(bet), ReturnName(playerid, 0)), 4000);
        ShowKajurToast(playerid, TOAST_ERROR, "KALAH DUEL DADU", sprintf("Kehilangan %s.", FormatNumber(bet)), 3500);
    }
    else if (r2 > r1)
    {
        GiveMoney(playerid, bet);
        GiveMoney(challenger, -bet);
        ShowKajurToast(playerid, TOAST_SUCCESS, "MENANG DUEL DADU", sprintf("Memenangkan %s melawan %s!", FormatNumber(bet), ReturnName(challenger, 0)), 4000);
        ShowKajurToast(challenger, TOAST_ERROR, "KALAH DUEL DADU", sprintf("Kehilangan %s.", FormatNumber(bet)), 3500);
    }
    else
    {
        SendNearbyMessage(playerid, 15.0, X11_PLUM, "* Duel dadu berakhir SERI! Taruhan %s dikembalikan.", FormatNumber(bet));
    }
    return 1;
}

// #6 City CCTV Surveillance Network
CMD:cctv(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid)) return SendErrorMessage(playerid, "Login karakter terlebih dahulu.");

    new bool:isPolice = (GetFactionType(playerid) == FACTION_POLICE && IsPlayerDuty(playerid));
    new bool:isAdmin = (AccountData[playerid][pAdmin] >= 1);
    if (!isPolice && !isAdmin)
        return SendErrorMessage(playerid, "Akses CCTV hanya untuk SAPD On-Duty atau Staff Admin.");

    if (!gCctv_Watching[playerid] && !GLNP_IsPlayerAble(playerid))
        return SendErrorMessage(playerid, "Tidak dapat membuka CCTV dalam kondisi saat ini.");

    if (gCctv_Count <= 0)
        return SendErrorMessage(playerid, "Belum ada kamera CCTV yang terdaftar.");

    new list[1600], line[96];
    if (gCctv_Watching[playerid])
    {
        strcat(list, GLNP_RED_HEX "[0] Keluar dari Mode CCTV\n");
    }
    for (new i = 0; i < gCctv_Count; i++)
    {
        format(line, sizeof(line), "%s[#%d] %s\n", (gCctv_Watching[playerid] && gCctv_CurIdx[playerid] == i) ? GLNP_GREEN_HEX : GLNP_WHITE_HEX, gCctv_Data[i][cctvDbId], gCctv_Data[i][cctvName]);
        strcat(list, line);
    }
    Dialog_Show(playerid, GLPack_CctvMenu, DIALOG_STYLE_LIST, "Green Line - City CCTV Network", list, "Pantau", "Tutup");
    return 1;
}

CMD:addcctv(playerid, params[])
{
    if (CheckAdmin(playerid, 5)) return PermissionError(playerid);

    if (gCctv_Count >= GLNP_MAX_CCTV)
        return SendErrorMessage(playerid, "Slot CCTV kota penuh (maksimal %d kamera).", GLNP_MAX_CCTV);

    new name[48];
    if (sscanf(params, "s[48]", name) || strlen(name) < 3)
        return SendSyntaxMessage(playerid, "/addcctv [nama lokasi kamera]");

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);
    new Float:cx = x, Float:cy = y, Float:cz = z + 3.2;
    new Float:lx = x + (8.0 * floatsin(-a, degrees));
    new Float:ly = y + (8.0 * floatcos(-a, degrees));
    new Float:lz = z + 0.5;
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);

    new q[320];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_cctv` (`name`,`x`,`y`,`z`,`lx`,`ly`,`lz`,`interior`,`vw`) VALUES ('%e','%.3f','%.3f','%.3f','%.3f','%.3f','%.3f','%d','%d')",
        name, cx, cy, cz, lx, ly, lz, intr, vw);
    mysql_tquery(g_iHandle, q, "GLNP_OnCctvAdded");

    SendAdminMessage(GLNP_GREEN_COL, "[CCTV] %s menambahkan kamera CCTV baru: %s.", ReturnAdminName(playerid), name);
    return 1;
}

forward GLNP_OnCctvAdded();
public GLNP_OnCctvAdded()
{
    mysql_tquery(g_iHandle, "SELECT `id`,`name`,`x`,`y`,`z`,`lx`,`ly`,`lz`,`interior`,`vw` FROM `kajur_cctv` ORDER BY `id` ASC LIMIT 40", "GLNP_OnCctvLoaded");
    return 1;
}

CMD:delcctv(playerid, params[])
{
    if (CheckAdmin(playerid, 5)) return PermissionError(playerid);

    new dbid;
    if (sscanf(params, "d", dbid) || dbid <= 0)
        return SendSyntaxMessage(playerid, "/delcctv [id database kamera]");

    new found = -1;
    for (new i = 0; i < gCctv_Count; i++)
    {
        if (gCctv_Data[i][cctvDbId] == dbid) { found = i; break; }
    }
    if (found == -1) return SendErrorMessage(playerid, "Kamera CCTV ID #%d tidak ditemukan.", dbid);

    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_cctv` WHERE `id` = '%d'", dbid);
    mysql_tquery(g_iHandle, q, "GLNP_OnCctvAdded");

    SendAdminMessage(GLNP_GREEN_COL, "[CCTV] %s menghapus kamera CCTV ID #%d (%s).", ReturnAdminName(playerid), dbid, gCctv_Data[found][cctvName]);
    return 1;
}

// #10 Los Santos Treasure Hunt
CMD:spawntreasure(playerid, params[])
{
    if (CheckAdmin(playerid, 4)) return PermissionError(playerid);

    new spot = -1;
    if (!sscanf(params, "d", spot))
    {
        if (spot < 0 || spot >= GLNP_TREASURE_SPOTS)
            return SendSyntaxMessage(playerid, "/spawntreasure [opsional spot 0-11]");
    }
    GLNP_SpawnTreasure(spot);
    SendAdminMessage(GLNP_GREEN_COL, "[EVENT] %s memicu event Harta Karun Green Line.", ReturnAdminName(playerid));
    return 1;
}

CMD:treasure(playerid, params[])
{
    if (!GLNP_IsPlayerAble(playerid)) return SendErrorMessage(playerid, "Tidak bisa menggunakan perintah ini sekarang.");

    if (!gTreasure_Active || gTreasure_Spot < 0 || gTreasure_Spot >= GLNP_TREASURE_SPOTS)
        return SendCustomMessage(playerid, "TREASURE", "Saat ini belum ada peti harta karun aktif. Nantikan event setiap jam!");

    new Float:tx = gTreasure_Coords[gTreasure_Spot][0];
    new Float:ty = gTreasure_Coords[gTreasure_Spot][1];
    new Float:tz = gTreasure_Coords[gTreasure_Spot][2];

    if (GetPlayerInterior(playerid) == 0 && GetPlayerVirtualWorld(playerid) == 0 && IsPlayerInRangeOfPoint(playerid, 3.2, tx, ty, tz))
    {
        new now = gettime();
        if (now < gTreasure_ClaimDelay[playerid]) return 1;
        gTreasure_ClaimDelay[playerid] = now + 5;

        new cash = 7500 + random(12501);
        new gold = 10 + random(16);
        GiveMoney(playerid, cash);
        PlayerData[playerid][pGold] += gold;
        GLNP_SaveGold(playerid);
        Inventory_Add(playerid, "Lockpick", 19804, 1);

        new spotName[40];
        format(spotName, sizeof(spotName), "%s", gTreasure_Names[gTreasure_Spot]);
        GLNP_DestroyTreasure();

        ShowKajurToast(playerid, TOAST_SUCCESS, "HARTA KARUN DIKLAIM!", sprintf("%s + %d Gold + 1 Lockpick!", FormatNumber(cash), gold), 6000);
        SendClientMessageToAllEx(GLNP_GREEN_COL, "[TREASURE HUNT] {FFFFFF}%s menemukan peti di {39FF14}%s {FFFFFF}& membawa pulang {FACC15}%s + %d Gold{FFFFFF}!", ReturnName(playerid, 0), spotName, FormatNumber(cash), gold);
        return 1;
    }

    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);
    new Float:dist = floatsqroot((tx - px)*(tx - px) + (ty - py)*(ty - py) + (tz - pz)*(tz - pz));
    new dir[16];
    if (ty > py + 80.0) format(dir, sizeof(dir), "Utara");
    else if (ty < py - 80.0) format(dir, sizeof(dir), "Selatan");
    else format(dir, sizeof(dir), "");

    if (tx > px + 80.0) strcat(dir, strlen(dir) ? " Timur" : "Timur");
    else if (tx < px - 80.0) strcat(dir, strlen(dir) ? " Barat" : "Barat");
    if (!strlen(dir)) format(dir, sizeof(dir), "Dekat");

    SendCustomMessage(playerid, "TREASURE", "Petunjuk radar: Sekitar "GREEN"%s"WHITE" | Arah: "YELLOW"%s"WHITE" (~%d meter).", gTreasure_Names[gTreasure_Spot], dir, floatround(dist));
    return 1;
}
