/*==============================================================================
    Kajur Roleplay - Modern Blue Loading Bar, Horizontal QTE & Vertical Fishing
    (Inspired by HAPPY V2 ui_loadingbar, BarQTE & ui_minigamefish — Kajur Blue)
    Developer: hotwill
    Module: modules/kajur/loading_qte.pwn

    Features:
      1. KajurBar_Start(playerid, title, seconds, callback):
           * Sleek minimal Midnight-Navy + Electric Sky-Blue progress bar
             at bottom-center (x=246..394, y=378..406) with live % readout
           * Smooth 100ms animation ticker & automatic completion callback
      2. KajurQTE_Start(playerid, title, callback, rounds):
           * Clean Horizontal Blue QTE Timing Bar (x=236..404, y=344..394)
             with sweeping cyan marker, target sweet-spot & clickable HIT pill
           * Calls callback(playerid, 1) on success or callback(playerid, 0) fail
      3. KajurFish_Begin(playerid, zone) / KajurFish_StartGame(playerid, zone):
           * Integrates cleanly with /fish: 7s Blue Loading Bar ("MENUNGGU UMPAN")
             -> Vertical Ocean-Blue Fishing Minigame (rising tension bar +
             glowing blue circular STRIKE button) -> +25% Trophy Weight Bonus!
      4. Commands: /testbar [detik], /testqte, /testfish
==============================================================================*/

#if defined _KAJUR_LQTE_INC
    #endinput
#endif
#define _KAJUR_LQTE_INC

// ========================= 1. BLUE LOADING BAR =========================

#define KBAR_TD_COUNT   7
#define KBAR_MAX_W      136.0

static PlayerText:gKBar_TD[MAX_PLAYERS][KBAR_TD_COUNT];
static bool:gKBar_Active[MAX_PLAYERS] = {false, ...};
static gKBar_StartTick[MAX_PLAYERS] = {0, ...};
static gKBar_DurMs[MAX_PLAYERS] = {0, ...};
static gKBar_Callback[MAX_PLAYERS][40];
static gKBar_Timer = -1;

stock bool:KajurBar_IsActive(playerid)
{
    return (playerid >= 0 && playerid < MAX_PLAYERS && gKBar_Active[playerid]);
}

forward KajurBar_Stop(playerid);
public KajurBar_Stop(playerid)
{
    if (!gKBar_Active[playerid]) return 0;
    for (new i = 0; i < KBAR_TD_COUNT; i++) {
        if (gKBar_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKBar_TD[playerid][i]);
            gKBar_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKBar_Active[playerid] = false;
    gKBar_Callback[playerid][0] = EOS;
    return 1;
}

forward KajurBar_Start(playerid, const title[], seconds, const callback[]);
public KajurBar_Start(playerid, const title[], seconds, const callback[])
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (gKBar_Active[playerid]) KajurBar_Stop(playerid);
    if (seconds < 1) seconds = 1;
    if (seconds > 120) seconds = 120;

    // Minimalist Midnight-Blue Glass Bar (x=246..394, y=376..406)
    // [0] Outer shadow
    gKBar_TD[playerid][0] = CreatePlayerTextDraw(playerid, 245.0, 375.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKBar_TD[playerid][0], 4);
    PlayerTextDrawTextSize(playerid, gKBar_TD[playerid][0], 150.0, 30.0);
    PlayerTextDrawColor(playerid, gKBar_TD[playerid][0], 0x07120BC4);

    // [1] Deep Midnight-Navy Card
    gKBar_TD[playerid][1] = CreatePlayerTextDraw(playerid, 246.0, 376.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKBar_TD[playerid][1], 4);
    PlayerTextDrawTextSize(playerid, gKBar_TD[playerid][1], 148.0, 28.0);
    PlayerTextDrawColor(playerid, gKBar_TD[playerid][1], 0x07120BF0);

    // [2] Thin Electric Sky-Blue Top Hairline
    gKBar_TD[playerid][2] = CreatePlayerTextDraw(playerid, 246.0, 376.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKBar_TD[playerid][2], 4);
    PlayerTextDrawTextSize(playerid, gKBar_TD[playerid][2], 148.0, 1.6);
    PlayerTextDrawColor(playerid, gKBar_TD[playerid][2], 0x52FF2EFF);

    // [3] Action Title (Left)
    gKBar_TD[playerid][3] = CreatePlayerTextDraw(playerid, 252.0, 380.0, title);
    PlayerTextDrawFont(playerid, gKBar_TD[playerid][3], 2);
    PlayerTextDrawLetterSize(playerid, gKBar_TD[playerid][3], 0.140, 0.70);
    PlayerTextDrawAlignment(playerid, gKBar_TD[playerid][3], 1);
    PlayerTextDrawColor(playerid, gKBar_TD[playerid][3], 0xE6FFE0FF);
    PlayerTextDrawSetOutline(playerid, gKBar_TD[playerid][3], 0);
    PlayerTextDrawSetShadow(playerid, gKBar_TD[playerid][3], 0);
    PlayerTextDrawSetProportional(playerid, gKBar_TD[playerid][3], 1);

    // [4] Live Percentage Readout (Right)
    gKBar_TD[playerid][4] = CreatePlayerTextDraw(playerid, 388.0, 380.0, "0%");
    PlayerTextDrawFont(playerid, gKBar_TD[playerid][4], 2);
    PlayerTextDrawLetterSize(playerid, gKBar_TD[playerid][4], 0.145, 0.70);
    PlayerTextDrawAlignment(playerid, gKBar_TD[playerid][4], 3);
    PlayerTextDrawColor(playerid, gKBar_TD[playerid][4], 0x52FF2EFF);
    PlayerTextDrawSetOutline(playerid, gKBar_TD[playerid][4], 0);
    PlayerTextDrawSetShadow(playerid, gKBar_TD[playerid][4], 0);
    PlayerTextDrawSetProportional(playerid, gKBar_TD[playerid][4], 1);

    // [5] Progress Track (Ocean-Slate)
    gKBar_TD[playerid][5] = CreatePlayerTextDraw(playerid, 252.0, 392.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKBar_TD[playerid][5], 4);
    PlayerTextDrawTextSize(playerid, gKBar_TD[playerid][5], KBAR_MAX_W, 7.0);
    PlayerTextDrawColor(playerid, gKBar_TD[playerid][5], 0x0E2B19E8);

    // [6] Animated Electric Sky-Blue Fill Bar
    gKBar_TD[playerid][6] = CreatePlayerTextDraw(playerid, 252.0, 392.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKBar_TD[playerid][6], 4);
    PlayerTextDrawTextSize(playerid, gKBar_TD[playerid][6], 2.0, 7.0);
    PlayerTextDrawColor(playerid, gKBar_TD[playerid][6], 0x22E617FF);

    for (new i = 0; i < KBAR_TD_COUNT; i++) {
        PlayerTextDrawShow(playerid, gKBar_TD[playerid][i]);
    }

    gKBar_Active[playerid] = true;
    gKBar_StartTick[playerid] = GetTickCount();
    gKBar_DurMs[playerid] = seconds * 1000;
    format(gKBar_Callback[playerid], 40, "%s", callback);
    return 1;
}

// ========================= 2. HORIZONTAL BLUE BAR QTE =========================

#define KQTE_TD_COUNT   9
#define KQTE_TRACK_X    246.0
#define KQTE_TRACK_W    148.0

static PlayerText:gKQTE_TD[MAX_PLAYERS][KQTE_TD_COUNT];
static bool:gKQTE_Active[MAX_PLAYERS] = {false, ...};
static Float:gKQTE_Pos[MAX_PLAYERS] = {0.0, ...};
static Float:gKQTE_Dir[MAX_PLAYERS] = {1.0, ...};
static Float:gKQTE_ZoneStart[MAX_PLAYERS] = {0.0, ...};
static Float:gKQTE_ZoneW[MAX_PLAYERS] = {28.0, ...};
static gKQTE_RoundCur[MAX_PLAYERS] = {0, ...};
static gKQTE_RoundMax[MAX_PLAYERS] = {1, ...};
static gKQTE_Callback[MAX_PLAYERS][40];
static gKQTE_Title[MAX_PLAYERS][32];

static KajurQTE_RollZone(playerid)
{
    new Float:zw = 30.0 - (float(gKQTE_RoundCur[playerid]) * 3.5);
    if (zw < 20.0) zw = 20.0;
    gKQTE_ZoneW[playerid] = zw;
    gKQTE_ZoneStart[playerid] = float(RandomEx(22, floatround(KQTE_TRACK_W - zw - 18.0)));
    gKQTE_Pos[playerid] = 2.0;
    gKQTE_Dir[playerid] = 1.0;

    if (gKQTE_TD[playerid][5] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawDestroy(playerid, gKQTE_TD[playerid][5]);
    }
    gKQTE_TD[playerid][5] = CreatePlayerTextDraw(playerid, KQTE_TRACK_X + gKQTE_ZoneStart[playerid], 363.5, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][5], 4);
    PlayerTextDrawTextSize(playerid, gKQTE_TD[playerid][5], gKQTE_ZoneW[playerid], 11.0);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][5], 0x22C55ED8);
    PlayerTextDrawShow(playerid, gKQTE_TD[playerid][5]);

    PlayerTextDrawSetString(playerid, gKQTE_TD[playerid][3], sprintf("%s  ~g~~h~(%d/%d)", gKQTE_Title[playerid], gKQTE_RoundCur[playerid] + 1, gKQTE_RoundMax[playerid]));
    PlayerTextDrawShow(playerid, gKQTE_TD[playerid][3]);
    return 1;
}

forward KajurQTE_Close(playerid, bool:cancelSelect);
public KajurQTE_Close(playerid, bool:cancelSelect)
{
    if (!gKQTE_Active[playerid]) return 0;
    for (new i = 0; i < KQTE_TD_COUNT; i++) {
        if (gKQTE_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKQTE_TD[playerid][i]);
            gKQTE_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKQTE_Active[playerid] = false;
    g_KajurQTEOpen[playerid] = false;
    gKQTE_Callback[playerid][0] = EOS;
    if (cancelSelect && IsPlayerConnected(playerid)) {
        CancelSelectTextDraw(playerid);
    }
    return 1;
}

forward KajurQTE_Start(playerid, const title[], const callback[], rounds);
public KajurQTE_Start(playerid, const title[], const callback[], rounds)
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (gKQTE_Active[playerid]) KajurQTE_Close(playerid, false);
    if (rounds < 1) rounds = 1;
    if (rounds > 3) rounds = 3;

    gKQTE_Active[playerid] = true;
    g_KajurQTEOpen[playerid] = true;
    gKQTE_RoundCur[playerid] = 0;
    gKQTE_RoundMax[playerid] = rounds;
    format(gKQTE_Title[playerid], 32, "%s", title);
    format(gKQTE_Callback[playerid], 40, "%s", callback);

    // [0] Outer shadow (x=236..404, y=344..398)
    gKQTE_TD[playerid][0] = CreatePlayerTextDraw(playerid, 235.0, 343.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][0], 4);
    PlayerTextDrawTextSize(playerid, gKQTE_TD[playerid][0], 170.0, 56.0);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][0], 0x07120BCC);

    // [1] Midnight-Navy Glass Body
    gKQTE_TD[playerid][1] = CreatePlayerTextDraw(playerid, 236.0, 344.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][1], 4);
    PlayerTextDrawTextSize(playerid, gKQTE_TD[playerid][1], 168.0, 54.0);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][1], 0x07120BF2);

    // [2] Sky-Blue Top Accent Strip
    gKQTE_TD[playerid][2] = CreatePlayerTextDraw(playerid, 236.0, 344.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][2], 4);
    PlayerTextDrawTextSize(playerid, gKQTE_TD[playerid][2], 168.0, 1.8);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][2], 0x22E617FF);

    // [3] Header Title + Round
    gKQTE_TD[playerid][3] = CreatePlayerTextDraw(playerid, 320.0, 349.0, title);
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][3], 2);
    PlayerTextDrawLetterSize(playerid, gKQTE_TD[playerid][3], 0.155, 0.76);
    PlayerTextDrawAlignment(playerid, gKQTE_TD[playerid][3], 2);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][3], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKQTE_TD[playerid][3], 0);
    PlayerTextDrawSetShadow(playerid, gKQTE_TD[playerid][3], 0);
    PlayerTextDrawSetProportional(playerid, gKQTE_TD[playerid][3], 1);

    // [4] Track Base
    gKQTE_TD[playerid][4] = CreatePlayerTextDraw(playerid, KQTE_TRACK_X, 363.5, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][4], 4);
    PlayerTextDrawTextSize(playerid, gKQTE_TD[playerid][4], KQTE_TRACK_W, 11.0);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][4], 0x0E2B19EF);

    // [5] Target Zone (created in KajurQTE_RollZone)
    gKQTE_TD[playerid][5] = PlayerText:INVALID_TEXT_DRAW;

    // [6] Moving Bright Cyan Needle
    gKQTE_TD[playerid][6] = CreatePlayerTextDraw(playerid, KQTE_TRACK_X + 2.0, 361.5, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][6], 4);
    PlayerTextDrawTextSize(playerid, gKQTE_TD[playerid][6], 3.5, 15.0);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][6], 0xFFFFFFFF);

    // [7] Clickable Electric Blue HIT Button
    gKQTE_TD[playerid][7] = CreatePlayerTextDraw(playerid, 320.0, 380.0, "TEKAN SEKARANG");
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][7], 2);
    PlayerTextDrawLetterSize(playerid, gKQTE_TD[playerid][7], 0.165, 0.80);
    PlayerTextDrawTextSize(playerid, gKQTE_TD[playerid][7], 13.0, 126.0);
    PlayerTextDrawAlignment(playerid, gKQTE_TD[playerid][7], 2);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][7], 0xF8FAFCFF);
    PlayerTextDrawUseBox(playerid, gKQTE_TD[playerid][7], 1);
    PlayerTextDrawBoxColor(playerid, gKQTE_TD[playerid][7], 0x16B81AEE);
    PlayerTextDrawSetOutline(playerid, gKQTE_TD[playerid][7], 0);
    PlayerTextDrawSetShadow(playerid, gKQTE_TD[playerid][7], 0);
    PlayerTextDrawSetProportional(playerid, gKQTE_TD[playerid][7], 1);
    PlayerTextDrawSetSelectable(playerid, gKQTE_TD[playerid][7], 1);

    // [8] Close X
    gKQTE_TD[playerid][8] = CreatePlayerTextDraw(playerid, 396.0, 347.5, "X");
    PlayerTextDrawFont(playerid, gKQTE_TD[playerid][8], 2);
    PlayerTextDrawLetterSize(playerid, gKQTE_TD[playerid][8], 0.160, 0.78);
    PlayerTextDrawTextSize(playerid, gKQTE_TD[playerid][8], 11.0, 14.0);
    PlayerTextDrawAlignment(playerid, gKQTE_TD[playerid][8], 2);
    PlayerTextDrawColor(playerid, gKQTE_TD[playerid][8], 0xF87171FF);
    PlayerTextDrawSetOutline(playerid, gKQTE_TD[playerid][8], 0);
    PlayerTextDrawSetShadow(playerid, gKQTE_TD[playerid][8], 0);
    PlayerTextDrawSetProportional(playerid, gKQTE_TD[playerid][8], 1);
    PlayerTextDrawSetSelectable(playerid, gKQTE_TD[playerid][8], 1);

    for (new i = 0; i < KQTE_TD_COUNT; i++) {
        if (gKQTE_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawShow(playerid, gKQTE_TD[playerid][i]);
        }
    }

    KajurQTE_RollZone(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

static KajurQTE_HandleStrike(playerid)
{
    if (!gKQTE_Active[playerid]) return 0;
    new Float:cur = gKQTE_Pos[playerid] + 1.75;
    new Float:zs = gKQTE_ZoneStart[playerid];
    new Float:ze = zs + gKQTE_ZoneW[playerid];

    if (cur >= (zs - 3.5) && cur <= (ze + 3.5)) {
        gKQTE_RoundCur[playerid]++;
        PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);

        if (gKQTE_RoundCur[playerid] >= gKQTE_RoundMax[playerid]) {
            new cb[40];
            format(cb, sizeof(cb), "%s", gKQTE_Callback[playerid]);
            KajurQTE_Close(playerid, true);
            if (cb[0] != EOS) CallLocalFunction(cb, "dd", playerid, 1);
        } else {
            KajurQTE_RollZone(playerid);
        }
    } else {
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        new cb[40];
        format(cb, sizeof(cb), "%s", gKQTE_Callback[playerid]);
        KajurQTE_Close(playerid, true);
        if (cb[0] != EOS) CallLocalFunction(cb, "dd", playerid, 0);
    }
    return 1;
}

// ========================= 3. VERTICAL BLUE FISHING MINIGAME =========================

#define KFISH_TD_COUNT  9
#define KFISH_TOP_Y     186.0
#define KFISH_BOT_Y     302.0
#define KFISH_TRACK_H   116.0

static PlayerText:gKFish_TD[MAX_PLAYERS][KFISH_TD_COUNT];
static bool:gKFish_Active[MAX_PLAYERS] = {false, ...};
static gKFish_Zone[MAX_PLAYERS] = {1, ...};
static bool:gKFish_TestMode[MAX_PLAYERS] = {false, ...};
static Float:gKFish_Val[MAX_PLAYERS] = {0.0, ...};     // 0.0 (bottom) .. 116.0 (top)
static Float:gKFish_Dir[MAX_PLAYERS] = {1.0, ...};     // +1 rising, -1 falling
static Float:gKFish_TargetY[MAX_PLAYERS] = {220.0, ...};
static Float:gKFish_TargetH[MAX_PLAYERS] = {16.0, ...};

forward KajurFish_Close(playerid, bool:cancelSelect);
public KajurFish_Close(playerid, bool:cancelSelect)
{
    if (!gKFish_Active[playerid]) return 0;
    for (new i = 0; i < KFISH_TD_COUNT; i++) {
        if (gKFish_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKFish_TD[playerid][i]);
            gKFish_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKFish_Active[playerid] = false;
    g_KajurFishGameOpen[playerid] = false;
    if (cancelSelect && IsPlayerConnected(playerid)) {
        CancelSelectTextDraw(playerid);
    }
    return 1;
}

static KajurFish_CleanupFishingState(playerid)
{
    if (IsPlayerAttachedObjectSlotUsed(playerid, WEAPON_SLOT)) RemovePlayerAttachedObject(playerid, WEAPON_SLOT);
    ClearAnimations(playerid, 1);
    PlayerData[playerid][pFishing] = 0;
    return 1;
}

// Called from CMD:fish in rrp.pwn -> starts 7s Blue Loading Bar then Fishing Minigame!
forward KajurFish_Begin(playerid, zone);
public KajurFish_Begin(playerid, zone)
{
    gKFish_Zone[playerid] = zone;
    gKFish_TestMode[playerid] = false;
    KajurBar_Start(playerid, "MENUNGGU UMPAN...", 7, "KajurFish_OnBite");
    ShowKajurToast(playerid, TOAST_INFO, "MEMANCING", "Tunggu umpan disambar (7 detik), lalu tarik di zona hijau!", 4500);
    return 1;
}

forward KajurFish_OnBite(playerid);
public KajurFish_OnBite(playerid)
{
    if (!IsPlayerConnected(playerid) || !PlayerData[playerid][pFishing])
        return 0;

    KajurFish_StartGame(playerid, gKFish_Zone[playerid], false);
    return 1;
}

static KajurFish_StartGame(playerid, zone, bool:testMode)
{
    if (gKFish_Active[playerid]) KajurFish_Close(playerid, false);

    gKFish_Active[playerid] = true;
    g_KajurFishGameOpen[playerid] = true;
    gKFish_Zone[playerid] = zone;
    gKFish_TestMode[playerid] = testMode;
    gKFish_Val[playerid] = 4.0;
    gKFish_Dir[playerid] = 1.0;
    gKFish_TargetH[playerid] = (zone == 3) ? 14.0 : ((zone == 2) ? 16.0 : 18.0);
    gKFish_TargetY[playerid] = float(RandomEx(floatround(KFISH_TOP_Y + 8.0), floatround(KFISH_BOT_Y - gKFish_TargetH[playerid] - 10.0)));

    // Sleek Vertical Ocean-Blue Fishing Card (x=204..268, y=166..316)
    // [0] Outer shadow
    gKFish_TD[playerid][0] = CreatePlayerTextDraw(playerid, 203.0, 165.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][0], 4);
    PlayerTextDrawTextSize(playerid, gKFish_TD[playerid][0], 66.0, 152.0);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][0], 0x07120BCC);

    // [1] Midnight-Navy Glass Card
    gKFish_TD[playerid][1] = CreatePlayerTextDraw(playerid, 204.0, 166.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][1], 4);
    PlayerTextDrawTextSize(playerid, gKFish_TD[playerid][1], 64.0, 150.0);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][1], 0x07120BF2);

    // [2] Top Sky-Blue Strip
    gKFish_TD[playerid][2] = CreatePlayerTextDraw(playerid, 204.0, 166.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][2], 4);
    PlayerTextDrawTextSize(playerid, gKFish_TD[playerid][2], 64.0, 1.8);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][2], 0x52FF2EFF);

    // [3] Header Title
    gKFish_TD[playerid][3] = CreatePlayerTextDraw(playerid, 236.0, 171.5, "TARIK ~g~~h~IKAN");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][3], 2);
    PlayerTextDrawLetterSize(playerid, gKFish_TD[playerid][3], 0.140, 0.72);
    PlayerTextDrawAlignment(playerid, gKFish_TD[playerid][3], 2);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][3], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKFish_TD[playerid][3], 0);
    PlayerTextDrawSetShadow(playerid, gKFish_TD[playerid][3], 0);
    PlayerTextDrawSetProportional(playerid, gKFish_TD[playerid][3], 1);

    // [4] Ocean-Slate Vertical Gauge Track (x=227..245, y=186..302)
    gKFish_TD[playerid][4] = CreatePlayerTextDraw(playerid, 227.0, KFISH_TOP_Y, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][4], 4);
    PlayerTextDrawTextSize(playerid, gKFish_TD[playerid][4], 18.0, KFISH_TRACK_H);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][4], 0x0E2B19EF);

    // [5] Rising Sky-Blue Tension Fill (grows UPWARD from KFISH_BOT_Y!)
    gKFish_TD[playerid][5] = CreatePlayerTextDraw(playerid, 227.0, KFISH_BOT_Y, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][5], 4);
    PlayerTextDrawTextSize(playerid, gKFish_TD[playerid][5], 18.0, -4.0);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][5], 0x22E617FF);

    // [6] Glowing Emerald Sweet-Spot Band
    gKFish_TD[playerid][6] = CreatePlayerTextDraw(playerid, 226.0, gKFish_TargetY[playerid], "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][6], 4);
    PlayerTextDrawTextSize(playerid, gKFish_TD[playerid][6], 20.0, gKFish_TargetH[playerid]);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][6], 0x22C55ED8);

    // [7] Circular Glowing Sky-Blue Strike Button (HAPPY LD_POOL:ball signature!)
    gKFish_TD[playerid][7] = CreatePlayerTextDraw(playerid, 272.0, 276.0, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][7], 4);
    PlayerTextDrawTextSize(playerid, gKFish_TD[playerid][7], 26.0, 28.0);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][7], 0x16B81AFF);
    PlayerTextDrawSetSelectable(playerid, gKFish_TD[playerid][7], 1);

    // [8] Crisp White Label Inside Circular Strike Button
    gKFish_TD[playerid][8] = CreatePlayerTextDraw(playerid, 285.0, 286.0, "HIT");
    PlayerTextDrawFont(playerid, gKFish_TD[playerid][8], 2);
    PlayerTextDrawLetterSize(playerid, gKFish_TD[playerid][8], 0.165, 0.80);
    PlayerTextDrawAlignment(playerid, gKFish_TD[playerid][8], 2);
    PlayerTextDrawColor(playerid, gKFish_TD[playerid][8], 0xFFFFFFFF);
    PlayerTextDrawSetOutline(playerid, gKFish_TD[playerid][8], 0);
    PlayerTextDrawSetShadow(playerid, gKFish_TD[playerid][8], 0);
    PlayerTextDrawSetProportional(playerid, gKFish_TD[playerid][8], 1);

    for (new i = 0; i < KFISH_TD_COUNT; i++) {
        PlayerTextDrawShow(playerid, gKFish_TD[playerid][i]);
    }

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);
    return 1;
}

static KajurFish_HandleStrike(playerid)
{
    if (!gKFish_Active[playerid]) return 0;

    new Float:tipY = KFISH_BOT_Y - gKFish_Val[playerid];
    new Float:tTop = gKFish_TargetY[playerid];
    new Float:tBot = tTop + gKFish_TargetH[playerid];
    new zone = gKFish_Zone[playerid];
    new bool:testMode = gKFish_TestMode[playerid];

    KajurFish_Close(playerid, true);

    if (tipY >= (tTop - 3.0) && tipY <= (tBot + 3.0)) {
        // PERFECT CATCH (+25% Trophy Weight Bonus!)
        PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
        if (testMode) {
            ShowKajurToast(playerid, TOAST_SUCCESS, "TANGKAPAN SEMPURNA!", "Minigame mancing berhasil tepat di zona hijau!", 4000);
        } else {
            new Float:w = 15.0;
            if (zone == 1) w = RandomFloat(12.0, 24.0);
            else if (zone == 2) w = RandomFloat(22.0, 36.0);
            else w = RandomFloat(32.0, 48.0);

            new fidx = random(sizeof(fishNames));
            AddFish(playerid, fishNames[fidx], w);
            ShowKajurToast(playerid, TOAST_SUCCESS, "IKAN TERTANGKAP!", sprintf("Dapat %s (%.1f lb - Bonus Skill)!", fishNames[fidx], w), 4500);
            KajurFish_CleanupFishingState(playerid);
        }
    } else {
        // MISSED
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_ERROR, "IKAN LEPAS!", "Tarikan meleset dari zona target, senar kendor!", 3800);
        if (!testMode) {
            KajurFish_CleanupFishingState(playerid);
        }
    }
    return 1;
}

// ========================= UNIFIED 100ms ENGINE TICK =========================

forward KajurLQTE_Tick();
public KajurLQTE_Tick()
{
    new now = GetTickCount();
    foreach (new p : Player) {
        // 1. Loading Bar Smooth Fill
        if (gKBar_Active[p]) {
            new elapsed = now - gKBar_StartTick[p];
            if (elapsed >= gKBar_DurMs[p]) {
                new cb[40];
                format(cb, sizeof(cb), "%s", gKBar_Callback[p]);
                KajurBar_Stop(p);
                if (cb[0] != EOS) CallLocalFunction(cb, "d", p);
            } else {
                new pct = (elapsed * 100) / gKBar_DurMs[p];
                if (pct < 0) pct = 0;
                if (pct > 100) pct = 100;
                new Float:w = (KBAR_MAX_W * float(elapsed)) / float(gKBar_DurMs[p]);
                if (w < 2.0) w = 2.0;
                if (w > KBAR_MAX_W) w = KBAR_MAX_W;

                PlayerTextDrawTextSize(p, gKBar_TD[p][6], w, 7.0);
                PlayerTextDrawShow(p, gKBar_TD[p][6]);
                PlayerTextDrawSetString(p, gKBar_TD[p][4], sprintf("%d%%", pct));
                PlayerTextDrawShow(p, gKBar_TD[p][4]);
            }
        }

        // 2. Horizontal QTE Needle Sweep
        if (gKQTE_Active[p]) {
            new Float:spd = 7.0 + (float(gKQTE_RoundCur[p]) * 1.6);
            gKQTE_Pos[p] += gKQTE_Dir[p] * spd;
            if (gKQTE_Pos[p] >= (KQTE_TRACK_W - 4.0)) {
                gKQTE_Pos[p] = KQTE_TRACK_W - 4.0;
                gKQTE_Dir[p] = -1.0;
            } else if (gKQTE_Pos[p] <= 1.0) {
                gKQTE_Pos[p] = 1.0;
                gKQTE_Dir[p] = 1.0;
            }
            if (gKQTE_TD[p][6] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(p, gKQTE_TD[p][6]);
            gKQTE_TD[p][6] = CreatePlayerTextDraw(p, KQTE_TRACK_X + gKQTE_Pos[p], 361.5, "LD_SPAC:white");
            PlayerTextDrawFont(p, gKQTE_TD[p][6], 4);
            PlayerTextDrawTextSize(p, gKQTE_TD[p][6], 3.5, 15.0);
            PlayerTextDrawColor(p, gKQTE_TD[p][6], 0xFFFFFFFF);
            PlayerTextDrawShow(p, gKQTE_TD[p][6]);
        }

        // 3. Vertical Fishing Bar Sweep
        if (gKFish_Active[p]) {
            new Float:fspd = 6.2 + (float(gKFish_Zone[p] - 1) * 1.4);
            gKFish_Val[p] += gKFish_Dir[p] * fspd;
            if (gKFish_Val[p] >= KFISH_TRACK_H) {
                gKFish_Val[p] = KFISH_TRACK_H;
                gKFish_Dir[p] = -1.0;
            } else if (gKFish_Val[p] <= 2.0) {
                gKFish_Val[p] = 2.0;
                gKFish_Dir[p] = 1.0;
            }
            PlayerTextDrawTextSize(p, gKFish_TD[p][5], 18.0, -gKFish_Val[p]);
            PlayerTextDrawShow(p, gKFish_TD[p][5]);
            PlayerTextDrawShow(p, gKFish_TD[p][6]); // keep emerald target visible on top
        }
    }
    return 1;
}

// ========================= CLICK HANDLERS & HOOKS =========================

forward KajurLQTE_OnClickTD(playerid, Text:clickedid);
public KajurLQTE_OnClickTD(playerid, Text:clickedid)
{
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (gKQTE_Active[playerid]) {
            new cb[40];
            format(cb, sizeof(cb), "%s", gKQTE_Callback[playerid]);
            KajurQTE_Close(playerid, false);
            if (cb[0] != EOS) CallLocalFunction(cb, "dd", playerid, 0);
            return 1;
        }
        if (gKFish_Active[playerid]) {
            new bool:tm = gKFish_TestMode[playerid];
            KajurFish_Close(playerid, false);
            if (!tm) KajurFish_CleanupFishingState(playerid);
            return 1;
        }
    }
    return 0;
}

forward KajurLQTE_OnClickPTD(playerid, PlayerText:playertextid);
public KajurLQTE_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (gKQTE_Active[playerid]) {
        if (playertextid == gKQTE_TD[playerid][7]) {
            KajurQTE_HandleStrike(playerid);
            return 1;
        }
        if (playertextid == gKQTE_TD[playerid][8]) {
            new cb[40];
            format(cb, sizeof(cb), "%s", gKQTE_Callback[playerid]);
            KajurQTE_Close(playerid, true);
            if (cb[0] != EOS) CallLocalFunction(cb, "dd", playerid, 0);
            return 1;
        }
    }

    if (gKFish_Active[playerid]) {
        if (playertextid == gKFish_TD[playerid][7]) {
            KajurFish_HandleStrike(playerid);
            return 1;
        }
    }
    return 0;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    if (gKBar_Timer != -1) KillTimer(gKBar_Timer);
    gKBar_Timer = SetTimer("KajurLQTE_Tick", 100, true);
    print("[Green Line Module] Modern Blue Loading Bar, Horizontal QTE & Vertical Fishing loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKBar_Active[playerid] = false;
    gKQTE_Active[playerid] = false;
    gKFish_Active[playerid] = false;
    g_KajurQTEOpen[playerid] = false;
    g_KajurFishGameOpen[playerid] = false;
    for (new i = 0; i < KBAR_TD_COUNT; i++) gKBar_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    for (new j = 0; j < KQTE_TD_COUNT; j++) gKQTE_TD[playerid][j] = PlayerText:INVALID_TEXT_DRAW;
    for (new k = 0; k < KFISH_TD_COUNT; k++) gKFish_TD[playerid][k] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKBar_Active[playerid]) KajurBar_Stop(playerid);
    if (gKQTE_Active[playerid]) KajurQTE_Close(playerid, false);
    if (gKFish_Active[playerid]) KajurFish_Close(playerid, false);
    return 1;
}

// ========================= TEST COMMANDS =========================

forward KajurTest_OnBarDone(playerid);
public KajurTest_OnBarDone(playerid)
{
    ShowKajurToast(playerid, TOAST_SUCCESS, "PROGRESS SELESAI", "Blue Loading Bar berhasil mencapai 100%!", 3500);
    return 1;
}

forward KajurTest_OnQTEDone(playerid, success);
public KajurTest_OnQTEDone(playerid, success)
{
    if (success) ShowKajurToast(playerid, TOAST_SUCCESS, "QTE BERHASIL!", "Timing QTE 2 ronde sempurna!", 3800);
    else ShowKajurToast(playerid, TOAST_ERROR, "QTE GAGAL", "Meleset dari zona target.", 3500);
    return 1;
}

CMD:testbar(playerid, params[])
{
    if (CheckAdmin(playerid, 1)) return PermissionError(playerid);
    new sec = strval(params);
    if (sec < 1 || sec > 30) sec = 5;
    KajurBar_Start(playerid, "MEMPROSES AKSI...", sec, "KajurTest_OnBarDone");
    return 1;
}

CMD:testqte(playerid, params[])
{
    if (CheckAdmin(playerid, 1)) return PermissionError(playerid);
    KajurQTE_Start(playerid, "BOBOL PENGAMAN", "KajurTest_OnQTEDone", 2);
    return 1;
}

CMD:testfish(playerid, params[])
{
    if (CheckAdmin(playerid, 1)) return PermissionError(playerid);
    KajurFish_StartGame(playerid, 2, true);
    return 1;
}
