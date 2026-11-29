/*==============================================================================
    Kajur Roleplay - Modern Store & Safe Robbery (Interactive Lockpick Minigame)
    Developer: hotwill
    Module: modules/kajur/badside_robbery.pwn

    Features:
      - Works inside ANY active Business (24/7, Retail, Fastfood, etc.) OR at
        Admin-placed custom robbery safes (/addrobspot, /delrobspot -> MySQL)
      - Blocked inside Greenzones, blocked for On-Duty Factions, requires Level 3+
        & Character Story + carrying Lockpick/Crowbar or holding a weapon
      - Configurable Minimum LSPD On-Duty requirement (/setrobpd [min], default 0
        for local dev testing — set /setrobpd 2 when server goes live!)
      - Interactive Right-Side Lockpick / Safe-Cracking Minigame TextDraw:
          * Moving lockpick needle across track -> hit [KUNCI PIN] inside green
            sweet-spot 3 times to crack the safe!
          * Missing a pin risks snapping Lockpick (35%) & triggers 911 LSPD Alarm!
      - Cracking all 3 pins starts a 20-second Bag-Stuffing loot timer + fires
        911 Silent Dispatch to all On-Duty LSPD -> rewards $950-$2,300 RED Dirty Money!
==============================================================================*/

#if defined _KAJUR_ROB_INC
    #endinput
#endif
#define _KAJUR_ROB_INC

#define MAX_ROB_SPOTS           20
#define KROB_TRACK_X            426.0
#define KROB_TRACK_W            184.0
#define KROB_PINS_TOTAL         3
#define KROB_LOOT_SEC           20
#define KROB_SPOT_COOLDOWN      900   // 15 min per store/spot
#define KROB_PLAYER_COOLDOWN    600   // 10 min per player

enum E_ROB_SPOT {
    bool:rsExists,
    rsSQLID,
    rsName[32],
    Float:rsPos[3],
    rsInt,
    rsVW,
    Text3D:rsLabel,
    rsNextRobTime
};

static gRobSpots[MAX_ROB_SPOTS][E_ROB_SPOT];
static gRobBizNextTime[MAX_BUSINESSES] = {0, ...};
static gRobMinLSPD = 0; // Configurable via /setrobpd [min]

// Global Minigame Frame TextDraws (x=414..622, y=156..306)
static Text:gRobG[6];
static Text:gRobBtnClose;
static Text:gRobBtnHit;
static bool:gRobGlobalCreated = false;

// Lazy Per-Player Minigame TextDraws
static PlayerText:gRobP_Header[MAX_PLAYERS];
static PlayerText:gRobP_Zone[MAX_PLAYERS];
static PlayerText:gRobP_Needle[MAX_PLAYERS];
static PlayerText:gRobP_Info[MAX_PLAYERS];
static bool:gRobP_Created[MAX_PLAYERS] = {false, ...};

// Per-Player Runtime State
static bool:gRobUI_Open[MAX_PLAYERS] = {false, ...};
static gRob_PinIdx[MAX_PLAYERS] = {0, ...};
static Float:gRob_NeedlePos[MAX_PLAYERS] = {0.0, ...};
static Float:gRob_NeedleDir[MAX_PLAYERS] = {1.0, ...};
static Float:gRob_ZoneStart[MAX_PLAYERS] = {0.0, ...};
static Float:gRob_ZoneW[MAX_PLAYERS] = {34.0, ...};

static gRob_TargetType[MAX_PLAYERS] = {0, ...}; // 1=Business, 2=CustomSpot
static gRob_TargetID[MAX_PLAYERS] = {-1, ...};
static Float:gRob_AnchorPos[MAX_PLAYERS][3];
static gRob_LocName[MAX_PLAYERS][40];
static gRob_PlayerCD[MAX_PLAYERS] = {0, ...};

// Bag-stuffing timer after cracking safe
static bool:gRob_Looting[MAX_PLAYERS] = {false, ...};
static gRob_LootRem[MAX_PLAYERS] = {0, ...};
static gRob_LootTimer[MAX_PLAYERS] = {-1, ...};
static gRob_SweepTimer = -1;

// ========================= HELPERS =========================

static bool:KajurRob_InGreenzone(playerid)
{
    for (new j = 0; j < MAX_GREENZONE; j++) {
        if (IsPlayerInDynamicArea(playerid, GreenZoneArea[j]))
            return true;
    }
    return false;
}

static KajurRob_CountLSPD()
{
    new cnt = 0;
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty])
            cnt++;
    }
    return cnt;
}

static KajurRob_AlertLSPD(const locName[], Float:ax, Float:ay, Float:az, bool:alarmBreak = false)
{
    new alerted = 0;
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) {
            if (alarmBreak) {
                SendClientMessageEx(p, X11_TOMATO_1, "[911 ROBBERY ALARM] "WHITE"Sensor keamanan berbunyi di "YELLOW"%s"WHITE"! Pelaku gagal membobol brankas!", locName);
            } else {
                SendClientMessageEx(p, X11_TOMATO_1, "[911 SILENT ROBBERY] "WHITE"Perampokan brankas sedang berlangsung di "YELLOW"%s"WHITE"! Segera meluncur!", locName);
            }
            PlayerPlaySound(p, 1056, 0.0, 0.0, 0.0);
            if (ax != 0.0 || ay != 0.0) {
                SetPlayerCheckpoint(p, ax, ay, az, 4.0);
            }
            alerted++;
        }
    }
    return alerted;
}

static KajurRob_NearestSpot(playerid, Float:range = 3.2)
{
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);
    for (new i = 0; i < MAX_ROB_SPOTS; i++) {
        if (gRobSpots[i][rsExists] && gRobSpots[i][rsInt] == intr && gRobSpots[i][rsVW] == vw) {
            if (IsPlayerInRangeOfPoint(playerid, range, gRobSpots[i][rsPos][0], gRobSpots[i][rsPos][1], gRobSpots[i][rsPos][2]))
                return i;
        }
    }
    return -1;
}

static KajurRob_SpawnSpotLabel(slot)
{
    if (!gRobSpots[slot][rsExists]) return 0;
    if (IsValidDynamic3DTextLabel(gRobSpots[slot][rsLabel])) DestroyDynamic3DTextLabel(gRobSpots[slot][rsLabel]);

    gRobSpots[slot][rsLabel] = CreateDynamic3DTextLabel(
        sprintf("[BRANKAS - %s]\n"WHITE"Ketik "RED"/rob "WHITE"untuk membobol brankas", gRobSpots[slot][rsName]),
        X11_TOMATO_1, gRobSpots[slot][rsPos][0], gRobSpots[slot][rsPos][1], gRobSpots[slot][rsPos][2] + 0.4,
        7.5, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, gRobSpots[slot][rsVW], gRobSpots[slot][rsInt]
    );
    return 1;
}

// ========================= LOCKPICK MINIGAME UI =========================

static KajurRobUI_CreateGlobal()
{
    if (gRobGlobalCreated) return 1;

    // [0] Drop shadow (x=412..624, y=154..308)
    gRobG[0] = TextDrawCreate(412.0, 154.0, "ld_spac:white");
    TextDrawFont(gRobG[0], 4);
    TextDrawTextSize(gRobG[0], 212.0, 154.0);
    TextDrawColor(gRobG[0], 0x07120BC8);

    // [1] Main glass panel (x=414..622, y=156..306)
    gRobG[1] = TextDrawCreate(414.0, 156.0, "ld_spac:white");
    TextDrawFont(gRobG[1], 4);
    TextDrawTextSize(gRobG[1], 208.0, 150.0);
    TextDrawColor(gRobG[1], 0x07120BF2);

    // [2] Top crimson accent stripe
    gRobG[2] = TextDrawCreate(414.0, 156.0, "ld_spac:white");
    TextDrawFont(gRobG[2], 4);
    TextDrawTextSize(gRobG[2], 208.0, 2.2);
    TextDrawColor(gRobG[2], 0xEF4444FF);

    // [3] Header bar
    gRobG[3] = TextDrawCreate(414.0, 158.2, "ld_spac:white");
    TextDrawFont(gRobG[3], 4);
    TextDrawTextSize(gRobG[3], 208.0, 20.0);
    TextDrawColor(gRobG[3], 0x12261AEB);

    // [4] Lockpick track backdrop (x=426..610, y=206..220)
    gRobG[4] = TextDrawCreate(KROB_TRACK_X, 206.0, "ld_spac:white");
    TextDrawFont(gRobG[4], 4);
    TextDrawTextSize(gRobG[4], KROB_TRACK_W, 14.0);
    TextDrawColor(gRobG[4], 0x12261AFF);

    // [5] Track label
    gRobG[5] = TextDrawCreate(518.0, 190.0, "LOCKPICK TUMBLER - TEKAN DI ZONA HIJAU");
    TextDrawFont(gRobG[5], 2);
    TextDrawLetterSize(gRobG[5], 0.135, 0.68);
    TextDrawAlignment(gRobG[5], 2);
    TextDrawColor(gRobG[5], 0x86B896FF);
    TextDrawSetOutline(gRobG[5], 0);
    TextDrawSetShadow(gRobG[5], 0);
    TextDrawSetProportional(gRobG[5], 1);

    // Close [X] button
    gRobBtnClose = TextDrawCreate(610.0, 161.5, "X");
    TextDrawFont(gRobBtnClose, 2);
    TextDrawLetterSize(gRobBtnClose, 0.21, 0.96);
    TextDrawTextSize(gRobBtnClose, 13.0, 16.0);
    TextDrawAlignment(gRobBtnClose, 2);
    TextDrawColor(gRobBtnClose, 0xF8FAFCFF);
    TextDrawUseBox(gRobBtnClose, 1);
    TextDrawBoxColor(gRobBtnClose, 0xEF4444DD);
    TextDrawSetOutline(gRobBtnClose, 0);
    TextDrawSetShadow(gRobBtnClose, 0);
    TextDrawSetProportional(gRobBtnClose, 1);
    TextDrawSetSelectable(gRobBtnClose, 1);

    // Hit [KUNCI PIN] button
    gRobBtnHit = TextDrawCreate(518.0, 274.0, "KUNCI PIN");
    TextDrawFont(gRobBtnHit, 2);
    TextDrawLetterSize(gRobBtnHit, 0.22, 1.05);
    TextDrawTextSize(gRobBtnHit, 18.0, 184.0);
    TextDrawAlignment(gRobBtnHit, 2);
    TextDrawColor(gRobBtnHit, 0xF8FAFCFF);
    TextDrawUseBox(gRobBtnHit, 1);
    TextDrawBoxColor(gRobBtnHit, 0x16A34AE8);
    TextDrawSetOutline(gRobBtnHit, 0);
    TextDrawSetShadow(gRobBtnHit, 0);
    TextDrawSetProportional(gRobBtnHit, 1);
    TextDrawSetSelectable(gRobBtnHit, 1);

    gRobGlobalCreated = true;
    return 1;
}

static KajurRobUI_Close(playerid, bool:cancelSelect = true, bool:clearAnim = true)
{
    if (gRobUI_Open[playerid]) {
        for (new i = 0; i < sizeof(gRobG); i++) TextDrawHideForPlayer(playerid, gRobG[i]);
        TextDrawHideForPlayer(playerid, gRobBtnClose);
        TextDrawHideForPlayer(playerid, gRobBtnHit);
    }

    if (gRobP_Created[playerid]) {
        PlayerTextDrawDestroy(playerid, gRobP_Header[playerid]);
        PlayerTextDrawDestroy(playerid, gRobP_Zone[playerid]);
        PlayerTextDrawDestroy(playerid, gRobP_Needle[playerid]);
        PlayerTextDrawDestroy(playerid, gRobP_Info[playerid]);
        gRobP_Header[playerid] = PlayerText:INVALID_TEXT_DRAW;
        gRobP_Zone[playerid]   = PlayerText:INVALID_TEXT_DRAW;
        gRobP_Needle[playerid] = PlayerText:INVALID_TEXT_DRAW;
        gRobP_Info[playerid]   = PlayerText:INVALID_TEXT_DRAW;
        gRobP_Created[playerid] = false;
    }

    new bool:wasOpen = gRobUI_Open[playerid];
    gRobUI_Open[playerid] = false;
    g_KajurRobUIOpen[playerid] = false;

    if (wasOpen && IsPlayerConnected(playerid)) {
        if (cancelSelect) CancelSelectTextDraw(playerid);
        if (clearAnim) ClearAnimations(playerid, 1);
        CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    }
    return 1;
}

static KajurRobUI_NextPin(playerid)
{
    // Narrow sweet-spot slightly per pin (38px -> 32px -> 26px)
    new Float:zw = 38.0 - (float(gRob_PinIdx[playerid]) * 6.0);
    gRob_ZoneW[playerid] = zw;
    gRob_ZoneStart[playerid] = float(RandomEx(18, floatround(KROB_TRACK_W - zw - 18.0)));
    gRob_NeedlePos[playerid] = 2.0;
    gRob_NeedleDir[playerid] = 1.0;

    if (gRobP_Created[playerid]) {
        PlayerTextDrawDestroy(playerid, gRobP_Zone[playerid]);
        gRobP_Zone[playerid] = CreatePlayerTextDraw(playerid, KROB_TRACK_X + gRob_ZoneStart[playerid], 204.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gRobP_Zone[playerid], 4);
        PlayerTextDrawTextSize(playerid, gRobP_Zone[playerid], zw, 17.0);
        PlayerTextDrawColor(playerid, gRobP_Zone[playerid], 0x22C55ED8);
        PlayerTextDrawShow(playerid, gRobP_Zone[playerid]);

        PlayerTextDrawSetString(playerid, gRobP_Header[playerid], sprintf("~r~BOBOL BRANKAS ~w~- PIN ~y~%d / %d", gRob_PinIdx[playerid] + 1, KROB_PINS_TOTAL));
        PlayerTextDrawShow(playerid, gRobP_Header[playerid]);
    }
    return 1;
}

static KajurRobUI_Open(playerid)
{
    if (!gRobGlobalCreated) KajurRobUI_CreateGlobal();
    if (gRobUI_Open[playerid]) KajurRobUI_Close(playerid, false, false);
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);

    g_KajurRobUIOpen[playerid] = true;
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    gRobUI_Open[playerid] = true;
    gRob_PinIdx[playerid] = 0;

    gRobP_Header[playerid] = CreatePlayerTextDraw(playerid, 422.0, 162.5, "BOBOL BRANKAS");
    PlayerTextDrawFont(playerid, gRobP_Header[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gRobP_Header[playerid], 0.18, 0.86);
    PlayerTextDrawAlignment(playerid, gRobP_Header[playerid], 1);
    PlayerTextDrawColor(playerid, gRobP_Header[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gRobP_Header[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gRobP_Header[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gRobP_Header[playerid], 1);

    gRobP_Zone[playerid] = CreatePlayerTextDraw(playerid, KROB_TRACK_X + 60.0, 204.5, "ld_spac:white");
    PlayerTextDrawFont(playerid, gRobP_Zone[playerid], 4);
    PlayerTextDrawTextSize(playerid, gRobP_Zone[playerid], 36.0, 17.0);
    PlayerTextDrawColor(playerid, gRobP_Zone[playerid], 0x22C55ED8);

    gRobP_Needle[playerid] = CreatePlayerTextDraw(playerid, KROB_TRACK_X + 2.0, 202.0, "ld_spac:white");
    PlayerTextDrawFont(playerid, gRobP_Needle[playerid], 4);
    PlayerTextDrawTextSize(playerid, gRobP_Needle[playerid], 4.5, 22.0);
    PlayerTextDrawColor(playerid, gRobP_Needle[playerid], 0xFACC15FF);

    gRobP_Info[playerid] = CreatePlayerTextDraw(playerid, 518.0, 234.0, "~w~Target: ~y~Brankas~n~~w~Klik KUNCI PIN saat jarum kuning di zona hijau!~n~~r~Salah = Alarm LSPD & Lockpick rawan patah!");
    PlayerTextDrawFont(playerid, gRobP_Info[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gRobP_Info[playerid], 0.148, 0.74);
    PlayerTextDrawAlignment(playerid, gRobP_Info[playerid], 2);
    PlayerTextDrawColor(playerid, gRobP_Info[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gRobP_Info[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gRobP_Info[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gRobP_Info[playerid], 1);

    gRobP_Created[playerid] = true;

    for (new i = 0; i < sizeof(gRobG); i++) TextDrawShowForPlayer(playerid, gRobG[i]);
    TextDrawShowForPlayer(playerid, gRobBtnClose);
    TextDrawShowForPlayer(playerid, gRobBtnHit);

    KajurRobUI_NextPin(playerid);
    PlayerTextDrawShow(playerid, gRobP_Needle[playerid]);
    PlayerTextDrawShow(playerid, gRobP_Info[playerid]);

    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 1, 0, 0, 0, 0, 1);
    SelectTextDraw(playerid, 0x22C55EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= SWEEP & LOOT TIMERS =========================

forward KajurRob_SweepTick();
public KajurRob_SweepTick()
{
    foreach (new p : Player) {
        if (!gRobUI_Open[p] || !gRobP_Created[p]) continue;

        if (GetPlayerDistanceFromPoint(p, gRob_AnchorPos[p][0], gRob_AnchorPos[p][1], gRob_AnchorPos[p][2]) > 5.0) {
            KajurRobUI_Close(p, true, true);
            ShowKajurToast(p, TOAST_WARNING, "PERAMPOKAN BATAL", "Kamu menjauh dari brankas!", 3000);
            continue;
        }

        // Sweep speed increases slightly per pin (6.2 -> 7.6 -> 9.0 px per 90ms)
        new Float:spd = 6.2 + (float(gRob_PinIdx[p]) * 1.4);
        gRob_NeedlePos[p] += (gRob_NeedleDir[p] * spd);
        if (gRob_NeedlePos[p] >= (KROB_TRACK_W - 5.0)) {
            gRob_NeedlePos[p] = KROB_TRACK_W - 5.0;
            gRob_NeedleDir[p] = -1.0;
        } else if (gRob_NeedlePos[p] <= 1.0) {
            gRob_NeedlePos[p] = 1.0;
            gRob_NeedleDir[p] = 1.0;
        }

        PlayerTextDrawDestroy(p, gRobP_Needle[p]);
        gRobP_Needle[p] = CreatePlayerTextDraw(p, KROB_TRACK_X + gRob_NeedlePos[p], 202.0, "ld_spac:white");
        PlayerTextDrawFont(p, gRobP_Needle[p], 4);
        PlayerTextDrawTextSize(p, gRobP_Needle[p], 4.5, 22.0);
        PlayerTextDrawColor(p, gRobP_Needle[p], 0xFACC15FF);
        PlayerTextDrawShow(p, gRobP_Needle[p]);
    }
    return 1;
}

forward KajurRob_LootTick(playerid);
public KajurRob_LootTick(playerid)
{
    if (!IsPlayerConnected(playerid) || !gRob_Looting[playerid]) {
        if (gRob_LootTimer[playerid] != -1) { KillTimer(gRob_LootTimer[playerid]); gRob_LootTimer[playerid] = -1; }
        return 0;
    }

    if (GetPlayerDistanceFromPoint(playerid, gRob_AnchorPos[playerid][0], gRob_AnchorPos[playerid][1], gRob_AnchorPos[playerid][2]) > 8.5 || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed]) {
        KillTimer(gRob_LootTimer[playerid]);
        gRob_LootTimer[playerid] = -1;
        gRob_Looting[playerid] = false;
        ClearAnimations(playerid, 1);
        ShowKajurToast(playerid, TOAST_ERROR, "PERAMPOKAN GAGAL", "Kamu meninggalkan area brankas sebelum selesai mengambil uang!", 4000);
        return 0;
    }

    gRob_LootRem[playerid]--;
    if (gRob_LootRem[playerid] > 0) {
        GameTextForPlayer(playerid, sprintf("~r~MENGURAS BRANKAS...~n~~w~Tahan posisi: ~y~%d detik", gRob_LootRem[playerid]), 1100, 3);
        return 1;
    }

    // LOOT COMPLETE!
    KillTimer(gRob_LootTimer[playerid]);
    gRob_LootTimer[playerid] = -1;
    gRob_Looting[playerid] = false;
    ClearAnimations(playerid, 1);

    new reward = RandomEx(950, 2300);
    if (Inventory_Add(playerid, "Dirty Money", 1212, reward) == -1) {
        GiveMoney(playerid, reward / 2);
        SendServerMessage(playerid, "Tas penuh! Kamu hanya berhasil membawa sebagian uang tunai (%s).", FormatNumber(reward / 2));
    } else {
        SendServerMessage(playerid, "Brankas terkuras! Kamu membawa kabur "RED"%s Dirty Money"WHITE"! Cuci di Mesin Cuci Underground (/cuci).", FormatNumber(reward));
        ShowKajurToast(playerid, TOAST_SUCCESS, "BRANKAS TERKURAS!", sprintf("+%s Dirty Money! Segera kabur dari LSPD!", FormatNumber(reward)), 5000);
    }
    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    return 1;
}

forward KajurRob_OnClickTD(playerid, Text:clickedid);
public KajurRob_OnClickTD(playerid, Text:clickedid)
{
    if (!gRobUI_Open[playerid]) return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW || clickedid == gRobBtnClose) {
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        KajurRobUI_Close(playerid, (clickedid == gRobBtnClose), true);
        ShowKajurToast(playerid, TOAST_INFO, "DIBATALKAN", "Kamu berhenti membobol brankas.", 2500);
        return 1;
    }

    if (clickedid == gRobBtnHit) {
        new Float:np = gRob_NeedlePos[playerid] + 2.2;
        if (np >= gRob_ZoneStart[playerid] && np <= (gRob_ZoneStart[playerid] + gRob_ZoneW[playerid])) {
            // PIN CRACKED!
            gRob_PinIdx[playerid]++;
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

            if (gRob_PinIdx[playerid] >= KROB_PINS_TOTAL) {
                // ALL 3 PINS CRACKED -> START 20s BAG-STUFFING + 911 SILENT ALARM!
                KajurRobUI_Close(playerid, true, false);

                new now = gettime();
                gRob_PlayerCD[playerid] = now + KROB_PLAYER_COOLDOWN;
                if (gRob_TargetType[playerid] == 1 && gRob_TargetID[playerid] >= 0 && gRob_TargetID[playerid] < MAX_BUSINESSES) {
                    gRobBizNextTime[gRob_TargetID[playerid]] = now + KROB_SPOT_COOLDOWN;
                } else if (gRob_TargetType[playerid] == 2 && gRob_TargetID[playerid] >= 0 && gRob_TargetID[playerid] < MAX_ROB_SPOTS) {
                    gRobSpots[gRob_TargetID[playerid]][rsNextRobTime] = now + KROB_SPOT_COOLDOWN;
                }

                // Get exterior coordinates for LSPD GPS checkpoint if inside a business
                new Float:ax = gRob_AnchorPos[playerid][0], Float:ay = gRob_AnchorPos[playerid][1], Float:az = gRob_AnchorPos[playerid][2];
                if (gRob_TargetType[playerid] == 1 && gRob_TargetID[playerid] != -1) {
                    ax = BusinessData[gRob_TargetID[playerid]][bizPos][0];
                    ay = BusinessData[gRob_TargetID[playerid]][bizPos][1];
                    az = BusinessData[gRob_TargetID[playerid]][bizPos][2];
                }
                KajurRob_AlertLSPD(gRob_LocName[playerid], ax, ay, az, false);

                gRob_Looting[playerid] = true;
                gRob_LootRem[playerid] = KROB_LOOT_SEC;
                ApplyAnimation(playerid, "ROB_BANK", "CAT_Safe_Rob", 4.1, 1, 0, 0, 0, 0, 1);
                if (gRob_LootTimer[playerid] != -1) KillTimer(gRob_LootTimer[playerid]);
                gRob_LootTimer[playerid] = SetTimerEx("KajurRob_LootTick", 1000, true, "d", playerid);

                SendNearbyMessage(playerid, 15.0, X11_TOMATO_1, "* %s berhasil membobol brankas dan mulai memasukkan uang kotor ke tas!", ReturnName(playerid, 0, 1));
                ShowKajurToast(playerid, TOAST_WARNING, "BRANKAS TERBUKA!", "Bertahan 20 detik untuk menguras uang! Alarm 911 berbunyi!", 4500);
            } else {
                KajurRobUI_NextPin(playerid);
            }
        } else {
            // MISSED PIN -> Alarm + Lockpick snap risk!
            PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
            new Float:ax = gRob_AnchorPos[playerid][0], Float:ay = gRob_AnchorPos[playerid][1], Float:az = gRob_AnchorPos[playerid][2];
            if (gRob_TargetType[playerid] == 1 && gRob_TargetID[playerid] != -1) {
                ax = BusinessData[gRob_TargetID[playerid]][bizPos][0];
                ay = BusinessData[gRob_TargetID[playerid]][bizPos][1];
                az = BusinessData[gRob_TargetID[playerid]][bizPos][2];
            }
            KajurRob_AlertLSPD(gRob_LocName[playerid], ax, ay, az, true);

            if (Inventory_HasItem(playerid, "Lockpick") && random(100) < 35) {
                Inventory_Remove(playerid, "Lockpick", 1);
                KajurRobUI_Close(playerid, true, true);
                ShowKajurToast(playerid, TOAST_ERROR, "LOCKPICK PATAH!", "Lockpick patah & alarm LSPD aktif! Segera kabur!", 4500);
            } else {
                gRob_PinIdx[playerid] = 0;
                KajurRobUI_NextPin(playerid);
                ShowKajurToast(playerid, TOAST_WARNING, "MELESET!", "Pin reset ke 1 & alarm 911 berbunyi! Hati-hati LSPD!", 3500);
            }
        }
        return 1;
    }
    return 1;
}

// ========================= MYSQL LOADERS & HOOKS =========================

forward KajurRob_DelayLoad();
public KajurRob_DelayLoad()
{
    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_robspots`", "KajurRob_OnLoad");
    return 1;
}

forward KajurRob_OnLoad();
public KajurRob_OnLoad()
{
    new rows = cache_num_rows();
    for (new r = 0; r < rows && r < MAX_ROB_SPOTS; r++) {
        gRobSpots[r][rsExists] = true;
        cache_get_value_int(r, "id", gRobSpots[r][rsSQLID]);
        cache_get_value_name(r, "name", gRobSpots[r][rsName], 32);
        cache_get_value_float(r, "x", gRobSpots[r][rsPos][0]);
        cache_get_value_float(r, "y", gRobSpots[r][rsPos][1]);
        cache_get_value_float(r, "z", gRobSpots[r][rsPos][2]);
        cache_get_value_int(r, "interior", gRobSpots[r][rsInt]);
        cache_get_value_int(r, "vw", gRobSpots[r][rsVW]);
        gRobSpots[r][rsNextRobTime] = 0;
        KajurRob_SpawnSpotLabel(r);
    }
    printf("*** [GL:RP Robbery] %d custom robbery safe(s) loaded (all Business interiors also robbable).", rows);
    return 1;
}

forward KajurRob_OnCreated(slot);
public KajurRob_OnCreated(slot)
{
    if (slot >= 0 && slot < MAX_ROB_SPOTS && gRobSpots[slot][rsExists]) {
        gRobSpots[slot][rsSQLID] = cache_insert_id();
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    for (new i = 0; i < MAX_ROB_SPOTS; i++) {
        gRobSpots[i][rsExists] = false;
        gRobSpots[i][rsLabel] = Text3D:INVALID_3DTEXT_ID;
    }

    KajurRobUI_CreateGlobal();

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_robspots` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `name` VARCHAR(32) NOT NULL DEFAULT 'Brankas Toko',\
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,\
            `interior` INT(11) NOT NULL DEFAULT 0, `vw` INT(11) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    SetTimer("KajurRob_DelayLoad", 2800, false);
    if (gRob_SweepTimer != -1) KillTimer(gRob_SweepTimer);
    gRob_SweepTimer = SetTimer("KajurRob_SweepTick", 90, true);

    print("[Green Line Module] Modern Store & Safe Robbery (Lockpick Minigame) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gRobUI_Open[playerid] = false;
    g_KajurRobUIOpen[playerid] = false;
    gRobP_Created[playerid] = false;
    gRobP_Header[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gRobP_Zone[playerid]   = PlayerText:INVALID_TEXT_DRAW;
    gRobP_Needle[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gRobP_Info[playerid]   = PlayerText:INVALID_TEXT_DRAW;
    gRob_Looting[playerid] = false;
    gRob_LootTimer[playerid] = -1;
    gRob_PlayerCD[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurRobUI_Close(playerid, false, false);
    if (gRob_LootTimer[playerid] != -1) { KillTimer(gRob_LootTimer[playerid]); gRob_LootTimer[playerid] = -1; }
    gRob_Looting[playerid] = false;
    return 1;
}

// ========================= COMMANDS =========================

CMD:rob(playerid, params[])
{
    if (!IsPlayerSpawned(playerid) || IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Turun dari kendaraan dulu untuk merampok!");

    if (gRobUI_Open[playerid] || gRob_Looting[playerid])
        return SendErrorMessage(playerid, "Kamu sedang dalam proses perampokan!");

    if (PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Anggota faksi on-duty tidak bisa merampok!");

    if (KajurRob_InGreenzone(playerid))
        return SendErrorMessage(playerid, "Dilarang melakukan perampokan di area Greenzone!");

    if (PlayerData[playerid][pScore] < 3 || !PlayerData[playerid][pStory])
        return SendErrorMessage(playerid, "Butuh minimal Level 3 dan Character Story aktif untuk merampok!");

    new lspd = KajurRob_CountLSPD();
    if (lspd < gRobMinLSPD && AccountData[playerid][pAdmin] < 5)
        return SendErrorMessage(playerid, "Butuh minimal %d LSPD on-duty untuk merampok (Saat ini: %d).", gRobMinLSPD, lspd);

    new now = gettime();
    if (now < gRob_PlayerCD[playerid] && AccountData[playerid][pAdmin] < 5)
        return SendErrorMessage(playerid, "Tunggu %d detik sebelum melakukan perampokan lagi.", gRob_PlayerCD[playerid] - now);

    new wep = GetPlayerWeapon(playerid);
    if (wep < 22 && !Inventory_HasItem(playerid, "Lockpick") && !Inventory_HasItem(playerid, "Crowbar"))
        return SendErrorMessage(playerid, "Kamu butuh Lockpick, Crowbar, atau Senjata Api di tangan untuk merampok!");

    new spot = KajurRob_NearestSpot(playerid, 3.2);
    new biz = Business_Inside(playerid);

    if (spot != -1) {
        if (now < gRobSpots[spot][rsNextRobTime] && AccountData[playerid][pAdmin] < 5)
            return SendErrorMessage(playerid, "Brankas ini baru dirampok! Tunggu %d detik.", gRobSpots[spot][rsNextRobTime] - now);

        gRob_TargetType[playerid] = 2;
        gRob_TargetID[playerid] = spot;
        format(gRob_LocName[playerid], 40, "%s", gRobSpots[spot][rsName]);
    } else if (biz != -1) {
        if (now < gRobBizNextTime[biz] && AccountData[playerid][pAdmin] < 5)
            return SendErrorMessage(playerid, "Toko ini baru saja dirampok! Tunggu %d detik.", gRobBizNextTime[biz] - now);

        gRob_TargetType[playerid] = 1;
        gRob_TargetID[playerid] = biz;
        format(gRob_LocName[playerid], 40, "%s", BusinessData[biz][bizName]);
    } else {
        return SendErrorMessage(playerid, "Masuk ke dalam toko/bisnis atau dekati titik Brankas (/addrobspot) untuk merampok!");
    }

    GetPlayerPos(playerid, gRob_AnchorPos[playerid][0], gRob_AnchorPos[playerid][1], gRob_AnchorPos[playerid][2]);
    KajurRobUI_Open(playerid);
    return 1;
}

CMD:setrobpd(playerid, params[])
{
    if (CheckAdmin(playerid, 6)) return PermissionError(playerid);
    new minpd;
    if (sscanf(params, "d", minpd) || minpd < 0 || minpd > 10)
        return SendSyntaxMessage(playerid, "/setrobpd [minimal LSPD on-duty 0-10] (Saat ini: %d)", gRobMinLSPD);

    gRobMinLSPD = minpd;
    SendServerMessage(playerid, "Syarat minimal LSPD on-duty untuk /rob diubah menjadi "YELLOW"%d petugas"WHITE".", gRobMinLSPD);
    return 1;
}

CMD:addrobspot(playerid, params[])
{
    if (CheckAdmin(playerid, 6)) return PermissionError(playerid);
    new sname[32];
    if (sscanf(params, "S(Brankas Toko)[32]", sname))
        return SendSyntaxMessage(playerid, "/addrobspot [nama brankas]");

    new slot = -1;
    for (new i = 0; i < MAX_ROB_SPOTS; i++) {
        if (!gRobSpots[i][rsExists]) { slot = i; break; }
    }
    if (slot == -1) return SendErrorMessage(playerid, "Slot brankas penuh (maks %d).", MAX_ROB_SPOTS);

    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);
    gRobSpots[slot][rsExists] = true;
    format(gRobSpots[slot][rsName], 32, "%s", sname);
    gRobSpots[slot][rsPos][0] = x;
    gRobSpots[slot][rsPos][1] = y;
    gRobSpots[slot][rsPos][2] = z;
    gRobSpots[slot][rsInt] = GetPlayerInterior(playerid);
    gRobSpots[slot][rsVW] = GetPlayerVirtualWorld(playerid);
    gRobSpots[slot][rsNextRobTime] = 0;
    KajurRob_SpawnSpotLabel(slot);

    new query[220];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_robspots` (`name`,`x`,`y`,`z`,`interior`,`vw`) VALUES ('%e','%.4f','%.4f','%.4f','%d','%d')",
        sname, x, y, z, gRobSpots[slot][rsInt], gRobSpots[slot][rsVW]);
    mysql_tquery(g_iHandle, query, "KajurRob_OnCreated", "d", slot);

    SendServerMessage(playerid, "Titik Brankas #%d (%s) berhasil dibuat di posisimu!", slot + 1, sname);
    return 1;
}

CMD:delrobspot(playerid, params[])
{
    if (CheckAdmin(playerid, 6)) return PermissionError(playerid);
    new slot = KajurRob_NearestSpot(playerid, 4.0);
    if (slot == -1) return SendErrorMessage(playerid, "Tidak ada titik brankas di dekatmu.");

    if (gRobSpots[slot][rsSQLID] > 0) {
        new query[96];
        mysql_format(g_iHandle, query, sizeof(query), "DELETE FROM `kajur_robspots` WHERE `id` = '%d'", gRobSpots[slot][rsSQLID]);
        mysql_tquery(g_iHandle, query);
    }
    if (IsValidDynamic3DTextLabel(gRobSpots[slot][rsLabel])) DestroyDynamic3DTextLabel(gRobSpots[slot][rsLabel]);
    gRobSpots[slot][rsExists] = false;
    SendServerMessage(playerid, "Titik Brankas #%d berhasil dihapus.", slot + 1);
    return 1;
}
