/*==============================================================================
    Kajur Roleplay - Underground Washing Machine Money Laundry (Interactive UI)
    Developer: hotwill
    Module: modules/kajur/underground_laundry.pwn

    Features:
      - 6 Auto-Seeded, Neatly Spaced Washing Machines (model 1208) lined up
        end-to-end along the North Wall of the Private Underground Hideout
        (1.85m spacing, exact calibrated Z=62.18, RotZ=160.6, plus MySQL support
        for extra Admin machines via /addmesincuci & /delmesincuci)
      - Shortcut Key [L-ALT] (or /cuci / /ambilcuci) opens Sleek Interactive
        Washing Machine Console TextDraw (Right Side x=402..624, y=104..372):
          * Front-load circular drum with LIVE 360-degree spinning 3D Money
            animation that transitions from RED Dirty Money -> Clean Cash!
          * Quick amount buttons (-$500, +$500, +$2K, MAX, KETIK) + live 20% fee
            & 80% Clean Cash calculator right on the console!
          * Random realistic wash duration: 7 - 10 minutes (420 - 600 sec)
          * Character plays console/wash animation ONLY while panel is open;
            closing panel immediately frees player to roam, sit on sofa, run
            other machines, or guard the door while washing runs in background!
      - Strict Per-Machine Anti-Abuse Lock:
          * While running/ready, NO other player can stack, override, or steal!
          * Crash/relog safe (bound to ownerCharID) + LSPD /sitacuci raid support
==============================================================================*/

#if defined _KAJUR_WASH_INC
    #endinput
#endif
#define _KAJUR_WASH_INC

#define MAX_WASH_MACHINES       24
#define WASH_FEE_PCT            20
#define WASH_MIN_SEC            420  // 7 menit
#define WASH_MAX_SEC            600  // 10 menit
#define WASH_STATE_IDLE         0
#define WASH_STATE_WASHING      1
#define WASH_STATE_READY        2
#define WASH_EXPIRE_READY_SEC   1200 // 20 min unclaimed timeout

// 6 Neatly Spaced Washing Machines along North Wall (ONE side, 1.85m spacing)
static const Float:gDefaultWashPos[6][4] = {
    {865.65, -10.22, 62.18, 160.6}, // Mesin #1 (West end)
    {867.40, -10.83, 62.18, 160.6}, // Mesin #2
    {869.14, -11.45, 62.18, 160.6}, // Mesin #3
    {870.89, -12.06, 62.18, 160.6}, // Mesin #4
    {872.63, -12.68, 62.18, 160.6}, // Mesin #5
    {874.38, -13.29, 62.18, 160.6}  // Mesin #6 (East end)
};

enum E_WASH_MACHINE {
    bool:wmExists,
    wmSQLID,
    wmName[32],
    Float:wmPos[4],
    wmInt,
    wmVW,
    bool:wmSpawnObj,
    wmObject,
    Text3D:wmLabel,
    // Runtime cycle state
    wmState,
    wmOwnerCharID,
    wmOwnerName[MAX_PLAYER_NAME],
    wmDirtyAmt,
    wmCleanAmt,
    wmStartTime,
    wmEndTime,
    wmReadySince
};

static gWashMachines[MAX_WASH_MACHINES][E_WASH_MACHINE];

// Global Console TextDraws (Right Side x=402..624, y=104..372)
static Text:gWashG[7];
static Text:gWashBtnClose;
static Text:gWashBtnAmt[5]; // -$500, +$500, +$2K, MAX, KETIK
static bool:gWashGlobalCreated = false;

// Lazy Per-Player Console TextDraws (created ONLY while console is open!)
static PlayerText:gWashP_Title[MAX_PLAYERS];
static PlayerText:gWashP_Water[MAX_PLAYERS];
static PlayerText:gWashP_Money3D[MAX_PLAYERS];
static PlayerText:gWashP_Bubble[MAX_PLAYERS];
static PlayerText:gWashP_ProgTrack[MAX_PLAYERS];
static PlayerText:gWashP_ProgFill[MAX_PLAYERS];
static PlayerText:gWashP_Calc[MAX_PLAYERS];
static PlayerText:gWashP_BtnAct[MAX_PLAYERS];
static bool:gWashP_Created[MAX_PLAYERS] = {false, ...};

// Per-Player UI Runtime State
static bool:gWashUI_Open[MAX_PLAYERS] = {false, ...};
static gWashUI_Slot[MAX_PLAYERS] = {-1, ...};
static gWashUI_Amount[MAX_PLAYERS] = {0, ...};
static gWashUI_AnimStep[MAX_PLAYERS] = {0, ...};
static bool:gWashUI_AmtBtnsShown[MAX_PLAYERS] = {false, ...};

static gWashListMap[MAX_PLAYERS][MAX_WASH_MACHINES];
static gWashListCount[MAX_PLAYERS] = {0, ...};
static gWashTickTimer = -1;
static gWashAnimTimer = -1;

// ========================= HELPERS =========================

static KajurWash_FindPlayerByCharID(charid)
{
    if (charid <= 0) return INVALID_PLAYER_ID;
    foreach (new i : Player) {
        if (IsPlayerConnected(i) && SQL_IsCharacterLogged(i) && PlayerData[i][pID] == charid)
            return i;
    }
    return INVALID_PLAYER_ID;
}

static KajurWash_Nearest(playerid, Float:range = 2.15)
{
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);
    new best = -1, Float:bestDist = range + 1.0;

    for (new i = 0; i < MAX_WASH_MACHINES; i++) {
        if (!gWashMachines[i][wmExists]) continue;
        if (gWashMachines[i][wmInt] != intr || gWashMachines[i][wmVW] != vw) continue;

        new Float:d = GetPlayerDistanceFromPoint(playerid, gWashMachines[i][wmPos][0], gWashMachines[i][wmPos][1], gWashMachines[i][wmPos][2]);
        if (d <= range && d < bestDist) {
            bestDist = d;
            best = i;
        }
    }
    return best;
}

static KajurWash_ResetRuntime(slot)
{
    gWashMachines[slot][wmState] = WASH_STATE_IDLE;
    gWashMachines[slot][wmOwnerCharID] = 0;
    gWashMachines[slot][wmOwnerName][0] = EOS;
    gWashMachines[slot][wmDirtyAmt] = 0;
    gWashMachines[slot][wmCleanAmt] = 0;
    gWashMachines[slot][wmStartTime] = 0;
    gWashMachines[slot][wmEndTime] = 0;
    gWashMachines[slot][wmReadySince] = 0;
    return 1;
}

static KajurWash_UpdateLabel(slot)
{
    if (!gWashMachines[slot][wmExists]) return 0;

    new lbl[240];
    new col = X11_LIGHTBLUE;

    if (gWashMachines[slot][wmState] == WASH_STATE_IDLE) {
        col = COLOR_GREEN;
        format(lbl, sizeof(lbl),
            "[%s]\n"WHITE"Status: "GREEN"TERSEDIA "WHITE"(7-10 Menit | Fee %d%%)\n"YELLOW"Tekan [L-ALT] "WHITE"atau "CYAN"/cuci",
            gWashMachines[slot][wmName], WASH_FEE_PCT);
    } else if (gWashMachines[slot][wmState] == WASH_STATE_WASHING) {
        new rem = gWashMachines[slot][wmEndTime] - gettime();
        if (rem < 0) rem = 0;
        col = X11_YELLOW_2;
        format(lbl, sizeof(lbl),
            "[%s]\n"YELLOW"BERPUTAR... "WHITE"Sisa: "CYAN"%02d:%02d\n"RED"TERKUNCI "WHITE"- Pemilik: "YELLOW"%s "WHITE"([L-ALT] Cek)",
            gWashMachines[slot][wmName], rem / 60, rem % 60, gWashMachines[slot][wmOwnerName]);
    } else {
        col = COLOR_GREEN;
        format(lbl, sizeof(lbl),
            "[%s]\n"GREEN"SELESAI! "WHITE"Siap Ambil: "GREEN"%s Cash\n"WHITE"Pemilik: "YELLOW"%s "WHITE"- Tekan "GREEN"[L-ALT]",
            gWashMachines[slot][wmName], FormatNumber(gWashMachines[slot][wmCleanAmt]), gWashMachines[slot][wmOwnerName]);
    }

    if (IsValidDynamic3DTextLabel(gWashMachines[slot][wmLabel])) {
        UpdateDynamic3DTextLabelText(gWashMachines[slot][wmLabel], col, lbl);
    } else {
        gWashMachines[slot][wmLabel] = CreateDynamic3DTextLabel(
            lbl, col,
            gWashMachines[slot][wmPos][0], gWashMachines[slot][wmPos][1], gWashMachines[slot][wmPos][2] + 1.15,
            5.5, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0,
            gWashMachines[slot][wmVW], gWashMachines[slot][wmInt]
        );
    }
    return 1;
}

static KajurWash_SpawnVisual(slot)
{
    if (!gWashMachines[slot][wmExists]) return 0;

    if (IsValidDynamicObject(gWashMachines[slot][wmObject])) {
        DestroyDynamicObject(gWashMachines[slot][wmObject]);
        gWashMachines[slot][wmObject] = INVALID_STREAMER_ID;
    }
    if (IsValidDynamic3DTextLabel(gWashMachines[slot][wmLabel])) {
        DestroyDynamic3DTextLabel(gWashMachines[slot][wmLabel]);
        gWashMachines[slot][wmLabel] = Text3D:INVALID_3DTEXT_ID;
    }

    if (gWashMachines[slot][wmSpawnObj]) {
        gWashMachines[slot][wmObject] = CreateDynamicObject(
            1208,
            gWashMachines[slot][wmPos][0], gWashMachines[slot][wmPos][1], gWashMachines[slot][wmPos][2],
            0.0, 0.0, gWashMachines[slot][wmPos][3],
            gWashMachines[slot][wmVW], gWashMachines[slot][wmInt], -1, 150.0, 150.0
        );
    }

    KajurWash_UpdateLabel(slot);
    return 1;
}

// ========================= WASHING MACHINE CONSOLE UI =========================

static KajurWashUI_CreateGlobal()
{
    if (gWashGlobalCreated) return 1;

    // [0] Outer shadow (x=400..626, y=102..374)
    gWashG[0] = TextDrawCreate(400.0, 102.0, "ld_spac:white");
    TextDrawFont(gWashG[0], 4);
    TextDrawTextSize(gWashG[0], 226.0, 272.0);
    TextDrawColor(gWashG[0], 0x07120BC8);

    // [1] Main console dark slate panel (x=402..624, y=104..372)
    gWashG[1] = TextDrawCreate(402.0, 104.0, "ld_spac:white");
    TextDrawFont(gWashG[1], 4);
    TextDrawTextSize(gWashG[1], 222.0, 268.0);
    TextDrawColor(gWashG[1], 0x07120BF2);

    // [2] Top glowing cyan-emerald bar
    gWashG[2] = TextDrawCreate(402.0, 104.0, "ld_spac:white");
    TextDrawFont(gWashG[2], 4);
    TextDrawTextSize(gWashG[2], 222.0, 2.2);
    TextDrawColor(gWashG[2], 0x52FF2EFF);

    // [3] Header strip
    gWashG[3] = TextDrawCreate(402.0, 106.2, "ld_spac:white");
    TextDrawFont(gWashG[3], 4);
    TextDrawTextSize(gWashG[3], 222.0, 22.0);
    TextDrawColor(gWashG[3], 0x12261AEC);

    // [4] Circular Washing Drum - Outer Metallic Bezel (center x=513, y=178)
    gWashG[4] = TextDrawCreate(474.0, 132.0, "LD_BEAT:chit");
    TextDrawFont(gWashG[4], 4);
    TextDrawTextSize(gWashG[4], 78.0, 92.0);
    TextDrawColor(gWashG[4], 0x27593AFF);

    // [5] Circular Washing Drum - Inner Steel Ring
    gWashG[5] = TextDrawCreate(479.0, 138.0, "LD_BEAT:chit");
    TextDrawFont(gWashG[5], 4);
    TextDrawTextSize(gWashG[5], 68.0, 80.0);
    TextDrawColor(gWashG[5], 0x12261AFF);

    // [6] Calculation & Status Info Card Backdrop (x=410..616, y=260..327)
    gWashG[6] = TextDrawCreate(410.0, 260.0, "ld_spac:white");
    TextDrawFont(gWashG[6], 4);
    TextDrawTextSize(gWashG[6], 206.0, 67.0);
    TextDrawColor(gWashG[6], 0x0E2B19E6);

    // Close [X] button
    gWashBtnClose = TextDrawCreate(611.0, 110.5, "X");
    TextDrawFont(gWashBtnClose, 2);
    TextDrawLetterSize(gWashBtnClose, 0.22, 1.00);
    TextDrawTextSize(gWashBtnClose, 13.0, 16.0);
    TextDrawAlignment(gWashBtnClose, 2);
    TextDrawColor(gWashBtnClose, 0xF8FAFCFF);
    TextDrawUseBox(gWashBtnClose, 1);
    TextDrawBoxColor(gWashBtnClose, 0xEF4444DD);
    TextDrawSetOutline(gWashBtnClose, 0);
    TextDrawSetShadow(gWashBtnClose, 0);
    TextDrawSetProportional(gWashBtnClose, 1);
    TextDrawSetSelectable(gWashBtnClose, 1);

    // 5 Quick Amount Control Buttons (shown when IDLE: -$500, +$500, +$2K, MAX, KETIK)
    static const btnLabels[5][10] = { "-$500", "+$500", "+$2K", "MAX", "KETIK" };
    static const btnCols[5] = { 0x1E3A29E6, 0x12261AE6, 0x12261AE6, 0x15803DE6, 0x15803DE6 };
    for (new b = 0; b < 5; b++) {
        new Float:bx = 429.0 + (float(b) * 42.0);
        gWashBtnAmt[b] = TextDrawCreate(bx, 238.5, btnLabels[b]);
        TextDrawFont(gWashBtnAmt[b], 2);
        TextDrawLetterSize(gWashBtnAmt[b], 0.145, 0.78);
        TextDrawTextSize(gWashBtnAmt[b], 13.0, 38.0);
        TextDrawAlignment(gWashBtnAmt[b], 2);
        TextDrawColor(gWashBtnAmt[b], 0xF8FAFCFF);
        TextDrawUseBox(gWashBtnAmt[b], 1);
        TextDrawBoxColor(gWashBtnAmt[b], btnCols[b]);
        TextDrawSetOutline(gWashBtnAmt[b], 0);
        TextDrawSetShadow(gWashBtnAmt[b], 0);
        TextDrawSetProportional(gWashBtnAmt[b], 1);
        TextDrawSetSelectable(gWashBtnAmt[b], 1);
    }

    gWashGlobalCreated = true;
    return 1;
}

static KajurWashUI_DestroyPlayerTD(playerid)
{
    if (!gWashP_Created[playerid]) return 0;

    if (gWashP_Title[playerid] != PlayerText:INVALID_TEXT_DRAW)     PlayerTextDrawDestroy(playerid, gWashP_Title[playerid]);
    if (gWashP_Water[playerid] != PlayerText:INVALID_TEXT_DRAW)     PlayerTextDrawDestroy(playerid, gWashP_Water[playerid]);
    if (gWashP_Money3D[playerid] != PlayerText:INVALID_TEXT_DRAW)   PlayerTextDrawDestroy(playerid, gWashP_Money3D[playerid]);
    if (gWashP_Bubble[playerid] != PlayerText:INVALID_TEXT_DRAW)    PlayerTextDrawDestroy(playerid, gWashP_Bubble[playerid]);
    if (gWashP_ProgTrack[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(playerid, gWashP_ProgTrack[playerid]);
    if (gWashP_ProgFill[playerid] != PlayerText:INVALID_TEXT_DRAW)  PlayerTextDrawDestroy(playerid, gWashP_ProgFill[playerid]);
    if (gWashP_Calc[playerid] != PlayerText:INVALID_TEXT_DRAW)      PlayerTextDrawDestroy(playerid, gWashP_Calc[playerid]);
    if (gWashP_BtnAct[playerid] != PlayerText:INVALID_TEXT_DRAW)    PlayerTextDrawDestroy(playerid, gWashP_BtnAct[playerid]);

    gWashP_Title[playerid]     = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Water[playerid]     = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Money3D[playerid]   = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Bubble[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gWashP_ProgTrack[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gWashP_ProgFill[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Calc[playerid]      = PlayerText:INVALID_TEXT_DRAW;
    gWashP_BtnAct[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Created[playerid]   = false;
    return 1;
}

static KajurWashUI_Close(playerid, bool:cancelSelect = true, bool:clearAnim = true)
{
    if (gWashUI_Open[playerid]) {
        for (new i = 0; i < sizeof(gWashG); i++) TextDrawHideForPlayer(playerid, gWashG[i]);
        TextDrawHideForPlayer(playerid, gWashBtnClose);
        for (new b = 0; b < 5; b++) TextDrawHideForPlayer(playerid, gWashBtnAmt[b]);
    }

    KajurWashUI_DestroyPlayerTD(playerid);

    new bool:wasOpen = gWashUI_Open[playerid];
    gWashUI_Open[playerid] = false;
    g_KajurWashUIOpen[playerid] = false;
    gWashUI_Slot[playerid] = -1;
    gWashUI_AmtBtnsShown[playerid] = false;

    if (wasOpen && IsPlayerConnected(playerid)) {
        if (cancelSelect) CancelSelectTextDraw(playerid);
        if (clearAnim) ClearAnimations(playerid, 1);
        CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    }
    return 1;
}

static KajurWashUI_Render(playerid)
{
    if (!gWashUI_Open[playerid] || !gWashP_Created[playerid]) return 0;

    new slot = gWashUI_Slot[playerid];
    if (slot < 0 || slot >= MAX_WASH_MACHINES || !gWashMachines[slot][wmExists]) {
        KajurWashUI_Close(playerid, true, true);
        return 0;
    }

    new mState = gWashMachines[slot][wmState];
    new bool:isOwner = (gWashMachines[slot][wmOwnerCharID] == PlayerData[playerid][pID]);
    new step = gWashUI_AnimStep[playerid];

    if (mState == WASH_STATE_IDLE) {
        new dirty = Inventory_Count(playerid, "Dirty Money");
        if (gWashUI_Amount[playerid] > dirty) gWashUI_Amount[playerid] = dirty;
        if (gWashUI_Amount[playerid] < 100 && dirty >= 100) gWashUI_Amount[playerid] = (dirty >= 1000) ? 1000 : dirty;
        if (dirty < 100) gWashUI_Amount[playerid] = 0;

        new amt = gWashUI_Amount[playerid];
        new fee = (amt * WASH_FEE_PCT) / 100;
        new clean = amt - fee;

        PlayerTextDrawSetString(playerid, gWashP_Title[playerid], sprintf("~g~~h~%s ~w~- ~g~TERSEDIA", gWashMachines[slot][wmName]));
        PlayerTextDrawShow(playerid, gWashP_Title[playerid]);

        // Drum IDLE: dark chamber + red dirty money waiting inside
        PlayerTextDrawColor(playerid, gWashP_Water[playerid], 0x0E2B19E6);
        PlayerTextDrawShow(playerid, gWashP_Water[playerid]);

        PlayerTextDrawColor(playerid, gWashP_Money3D[playerid], 0xFF3838FF);
        PlayerTextDrawSetPreviewRot(playerid, gWashP_Money3D[playerid], -14.0, 0.0, -30.0, 0.88);
        PlayerTextDrawShow(playerid, gWashP_Money3D[playerid]);

        PlayerTextDrawSetString(playerid, gWashP_Bubble[playerid], (dirty >= 100) ? "~r~UANG KOTOR SIAP DICUCI" : "~y~DIRTY MONEY MIN $100");
        PlayerTextDrawShow(playerid, gWashP_Bubble[playerid]);

        // Show 5 Quick-Amount Buttons, hide progress bar
        PlayerTextDrawHide(playerid, gWashP_ProgTrack[playerid]);
        PlayerTextDrawHide(playerid, gWashP_ProgFill[playerid]);
        if (!gWashUI_AmtBtnsShown[playerid]) {
            for (new b = 0; b < 5; b++) TextDrawShowForPlayer(playerid, gWashBtnAmt[b]);
            gWashUI_AmtBtnsShown[playerid] = true;
        }

        // Live Fee & Cash Calculator
        PlayerTextDrawSetString(playerid, gWashP_Calc[playerid], sprintf(
            "~w~DIRTY DI TAS: ~r~%s~n~~w~KIRIM CUCI: ~y~%s  ~w~-  FEE 20%%: ~r~-%s~n~~w~HASIL BERSIH: ~g~+%s CASH~n~~g~~h~Durasi acak 7-10 menit (bisa ditinggal)",
            FormatNumber(dirty), FormatNumber(amt), FormatNumber(fee), FormatNumber(clean)));
        PlayerTextDrawShow(playerid, gWashP_Calc[playerid]);

        PlayerTextDrawBoxColor(playerid, gWashP_BtnAct[playerid], (amt >= 100) ? 0x16A34AE8 : 0x1E3A29D8);
        PlayerTextDrawSetString(playerid, gWashP_BtnAct[playerid], "CUCI SEKARANG");
        PlayerTextDrawShow(playerid, gWashP_BtnAct[playerid]);
    }
    else if (mState == WASH_STATE_WASHING) {
        new now = gettime();
        new totalDur = gWashMachines[slot][wmEndTime] - gWashMachines[slot][wmStartTime];
        if (totalDur < 1) totalDur = 1;
        new elapsed = now - gWashMachines[slot][wmStartTime];
        if (elapsed < 0) elapsed = 0;
        if (elapsed > totalDur) elapsed = totalDur;

        new pct = (elapsed * 100) / totalDur;
        new rem = gWashMachines[slot][wmEndTime] - now;
        if (rem < 0) rem = 0;

        PlayerTextDrawSetString(playerid, gWashP_Title[playerid], sprintf("~g~~h~%s ~w~- %s", gWashMachines[slot][wmName], isOwner ? "~y~BERPUTAR" : "~r~TERKUNCI"));
        PlayerTextDrawShow(playerid, gWashP_Title[playerid]);

        // Hide amount buttons, show live progress bar
        if (gWashUI_AmtBtnsShown[playerid]) {
            for (new b = 0; b < 5; b++) TextDrawHideForPlayer(playerid, gWashBtnAmt[b]);
            gWashUI_AmtBtnsShown[playerid] = false;
        }

        // Animated soapy cyan water pulsing inside drum!
        new waterCol = ((step % 2) == 0) ? 0x16B81AD8 : 0x15803DCC;
        PlayerTextDrawColor(playerid, gWashP_Water[playerid], waterCol);
        PlayerTextDrawShow(playerid, gWashP_Water[playerid]);

        // LIVE SPINNING 3D MONEY inside drum — smoothly washes from RED Dirty -> Clean White/Green Cash!
        new Float:spinZ = float((step * 36) % 360);
        new Float:tiltX = ((step % 4) < 2) ? -22.0 : 12.0;
        new moneyCol = 0xFF3838FF;      // 0-34% Deep Red Dirty Money
        if (pct >= 80) moneyCol = 0xDCFCE7FF;      // 80-99% Almost crisp clean cash
        else if (pct >= 55) moneyCol = 0xFEF08AFF; // 55-79% Rinsing tint
        else if (pct >= 35) moneyCol = 0xFCA5A5FF; // 35-54% Fading red

        PlayerTextDrawColor(playerid, gWashP_Money3D[playerid], moneyCol);
        PlayerTextDrawSetPreviewRot(playerid, gWashP_Money3D[playerid], tiltX, 18.0, spinZ, 0.88);
        PlayerTextDrawShow(playerid, gWashP_Money3D[playerid]);

        // Animated soap bubbles caption
        static const bubbleFrames[4][42] = {
            "~g~~h~o O .  ~w~MENCUCI UANG  ~g~~h~. O o",
            "~g~~h~. o O  ~w~MENCUCI UANG  ~g~~h~O o .",
            "~g~~h~O . o  ~w~MENCUCI UANG  ~g~~h~o . O",
            "~g~~h~o . O  ~w~MENCUCI UANG  ~g~~h~O . o"
        };
        PlayerTextDrawSetString(playerid, gWashP_Bubble[playerid], bubbleFrames[step % 4]);
        PlayerTextDrawShow(playerid, gWashP_Bubble[playerid]);

        // Live Progress Bar (width 198.0)
        new Float:pw = (198.0 * float(pct)) / 100.0;
        if (pw < 2.0) pw = 2.0;
        PlayerTextDrawShow(playerid, gWashP_ProgTrack[playerid]);
        PlayerTextDrawTextSize(playerid, gWashP_ProgFill[playerid], pw, 6.0);
        PlayerTextDrawColor(playerid, gWashP_ProgFill[playerid], 0x52FF2EFF);
        PlayerTextDrawShow(playerid, gWashP_ProgFill[playerid]);

        if (isOwner) {
            PlayerTextDrawSetString(playerid, gWashP_Calc[playerid], sprintf(
                "~w~SISA WAKTU: ~g~~h~%02d:%02d  ~w~-  PROGRESS: ~g~%d%%~n~~w~DIPROSES: ~r~%s ~w~-> ~g~+%s CASH~n~~g~~h~Mesin jalan otomatis! Tutup panel~n~~g~~h~ini untuk bebas bergerak / jaga pintu.",
                rem / 60, rem % 60, pct, FormatNumber(gWashMachines[slot][wmDirtyAmt]), FormatNumber(gWashMachines[slot][wmCleanAmt])));
        } else {
            PlayerTextDrawSetString(playerid, gWashP_Calc[playerid], sprintf(
                "~r~MESIN SEDANG DIPAKAI ORANG LAIN!~n~~w~PEMILIK: ~y~%s~n~~w~SISA WAKTU: ~g~~h~%02d:%02d  ~w~(~g~%d%%~w~)~n~~g~~h~Tidak bisa ditumpuk - pakai mesin lain!",
                gWashMachines[slot][wmOwnerName], rem / 60, rem % 60, pct));
        }
        PlayerTextDrawShow(playerid, gWashP_Calc[playerid]);

        PlayerTextDrawBoxColor(playerid, gWashP_BtnAct[playerid], 0x1E3A29E8);
        PlayerTextDrawSetString(playerid, gWashP_BtnAct[playerid], isOwner ? "TUTUP & TINGGALKAN" : "TUTUP PANEL");
        PlayerTextDrawShow(playerid, gWashP_BtnAct[playerid]);
    }
    else { // WASH_STATE_READY
        PlayerTextDrawSetString(playerid, gWashP_Title[playerid], sprintf("~g~~h~%s ~w~- ~g~SELESAI!", gWashMachines[slot][wmName]));
        PlayerTextDrawShow(playerid, gWashP_Title[playerid]);

        if (gWashUI_AmtBtnsShown[playerid]) {
            for (new b = 0; b < 5; b++) TextDrawHideForPlayer(playerid, gWashBtnAmt[b]);
            gWashUI_AmtBtnsShown[playerid] = false;
        }

        // Drum READY: glowing emerald chamber + clean crisp green cash!
        PlayerTextDrawColor(playerid, gWashP_Water[playerid], 0x15803DD8);
        PlayerTextDrawShow(playerid, gWashP_Water[playerid]);

        PlayerTextDrawColor(playerid, gWashP_Money3D[playerid], 0xFFFFFFFF);
        PlayerTextDrawSetPreviewRot(playerid, gWashP_Money3D[playerid], -14.0, 0.0, -30.0, 0.88);
        PlayerTextDrawShow(playerid, gWashP_Money3D[playerid]);

        PlayerTextDrawSetString(playerid, gWashP_Bubble[playerid], "~g~CUCIAN SELESAI - 100% BERSIH!");
        PlayerTextDrawShow(playerid, gWashP_Bubble[playerid]);

        PlayerTextDrawShow(playerid, gWashP_ProgTrack[playerid]);
        PlayerTextDrawTextSize(playerid, gWashP_ProgFill[playerid], 198.0, 6.0);
        PlayerTextDrawColor(playerid, gWashP_ProgFill[playerid], 0x22C55EFF);
        PlayerTextDrawShow(playerid, gWashP_ProgFill[playerid]);

        if (isOwner) {
            PlayerTextDrawSetString(playerid, gWashP_Calc[playerid], sprintf(
                "~g~UANG BERSIH SIAP DIAMBIL!~n~~w~HASIL BERSIH: ~g~+%s CASH~n~~w~DARI DIRTY: ~r~%s ~w~(Fee %d%%)~n~~g~~h~Klik tombol hijau di bawah untuk ambil.",
                FormatNumber(gWashMachines[slot][wmCleanAmt]), FormatNumber(gWashMachines[slot][wmDirtyAmt]), WASH_FEE_PCT));
            PlayerTextDrawBoxColor(playerid, gWashP_BtnAct[playerid], 0x16A34AE8);
            PlayerTextDrawSetString(playerid, gWashP_BtnAct[playerid], "AMBIL UANG BERSIH");
        } else {
            PlayerTextDrawSetString(playerid, gWashP_Calc[playerid], sprintf(
                "~r~TERKUNCI - BUKAN MILIKMU!~n~~w~PEMILIK: ~y~%s~n~~w~STATUS: ~g~MENUNGGU DIAMBIL~n~~g~~h~Gunakan mesin cuci lain yang tersedia.",
                gWashMachines[slot][wmOwnerName]));
            PlayerTextDrawBoxColor(playerid, gWashP_BtnAct[playerid], 0x991B1BE8);
            PlayerTextDrawSetString(playerid, gWashP_BtnAct[playerid], "TERKUNCI (TUTUP)");
        }
        PlayerTextDrawShow(playerid, gWashP_Calc[playerid]);
        PlayerTextDrawShow(playerid, gWashP_BtnAct[playerid]);
    }
    return 1;
}

static KajurWashUI_Open(playerid, slot)
{
    if (!gWashGlobalCreated) KajurWashUI_CreateGlobal();
    if (gWashUI_Open[playerid]) KajurWashUI_Close(playerid, false, false);
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);

    g_KajurWashUIOpen[playerid] = true;
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    gWashUI_Open[playerid] = true;
    gWashUI_Slot[playerid] = slot;
    gWashUI_AnimStep[playerid] = 0;
    gWashUI_AmtBtnsShown[playerid] = false;

    new dirty = Inventory_Count(playerid, "Dirty Money");
    gWashUI_Amount[playerid] = (dirty >= 1000) ? 1000 : ((dirty >= 100) ? dirty : 0);

    // Create Lazy Per-Player TextDraws
    gWashP_Title[playerid] = CreatePlayerTextDraw(playerid, 412.0, 111.5, "MESIN CUCI");
    PlayerTextDrawFont(playerid, gWashP_Title[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gWashP_Title[playerid], 0.185, 0.88);
    PlayerTextDrawAlignment(playerid, gWashP_Title[playerid], 1);
    PlayerTextDrawColor(playerid, gWashP_Title[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gWashP_Title[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gWashP_Title[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gWashP_Title[playerid], 1);

    // Inner circular drum water
    gWashP_Water[playerid] = CreatePlayerTextDraw(playerid, 483.0, 143.0, "LD_BEAT:chit");
    PlayerTextDrawFont(playerid, gWashP_Water[playerid], 4);
    PlayerTextDrawTextSize(playerid, gWashP_Water[playerid], 60.0, 70.0);
    PlayerTextDrawColor(playerid, gWashP_Water[playerid], 0x0E2B19E6);

    // 3D Money Stack inside drum (transparent background so circular water shows behind!)
    gWashP_Money3D[playerid] = CreatePlayerTextDraw(playerid, 492.0, 159.0, "_");
    PlayerTextDrawFont(playerid, gWashP_Money3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gWashP_Money3D[playerid], 42.0, 38.0);
    PlayerTextDrawColor(playerid, gWashP_Money3D[playerid], 0xFF3838FF);
    PlayerTextDrawBackgroundColor(playerid, gWashP_Money3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewModel(playerid, gWashP_Money3D[playerid], 1212);
    PlayerTextDrawSetPreviewRot(playerid, gWashP_Money3D[playerid], -14.0, 0.0, -30.0, 0.88);

    // Bubble / Drum Caption
    gWashP_Bubble[playerid] = CreatePlayerTextDraw(playerid, 513.0, 224.0, "_");
    PlayerTextDrawFont(playerid, gWashP_Bubble[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gWashP_Bubble[playerid], 0.145, 0.72);
    PlayerTextDrawAlignment(playerid, gWashP_Bubble[playerid], 2);
    PlayerTextDrawColor(playerid, gWashP_Bubble[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gWashP_Bubble[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gWashP_Bubble[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gWashP_Bubble[playerid], 1);

    // Progress bar track & fill (y=242)
    gWashP_ProgTrack[playerid] = CreatePlayerTextDraw(playerid, 414.0, 242.0, "ld_spac:white");
    PlayerTextDrawFont(playerid, gWashP_ProgTrack[playerid], 4);
    PlayerTextDrawTextSize(playerid, gWashP_ProgTrack[playerid], 198.0, 6.0);
    PlayerTextDrawColor(playerid, gWashP_ProgTrack[playerid], 0x12261AFF);

    gWashP_ProgFill[playerid] = CreatePlayerTextDraw(playerid, 414.0, 242.0, "ld_spac:white");
    PlayerTextDrawFont(playerid, gWashP_ProgFill[playerid], 4);
    PlayerTextDrawTextSize(playerid, gWashP_ProgFill[playerid], 2.0, 6.0);
    PlayerTextDrawColor(playerid, gWashP_ProgFill[playerid], 0x52FF2EFF);

    // Live Calculation / Status Info Block
    gWashP_Calc[playerid] = CreatePlayerTextDraw(playerid, 513.0, 265.0, "_");
    PlayerTextDrawFont(playerid, gWashP_Calc[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gWashP_Calc[playerid], 0.155, 0.78);
    PlayerTextDrawTextSize(playerid, gWashP_Calc[playerid], 200.0, 64.0);
    PlayerTextDrawAlignment(playerid, gWashP_Calc[playerid], 2);
    PlayerTextDrawColor(playerid, gWashP_Calc[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gWashP_Calc[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gWashP_Calc[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gWashP_Calc[playerid], 1);

    // Big Clickable Action Button (CUCI SEKARANG / TUTUP & TINGGALKAN / AMBIL UANG BERSIH)
    gWashP_BtnAct[playerid] = CreatePlayerTextDraw(playerid, 513.0, 338.0, "CUCI SEKARANG");
    PlayerTextDrawFont(playerid, gWashP_BtnAct[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gWashP_BtnAct[playerid], 0.21, 1.05);
    PlayerTextDrawTextSize(playerid, gWashP_BtnAct[playerid], 18.0, 206.0);
    PlayerTextDrawAlignment(playerid, gWashP_BtnAct[playerid], 2);
    PlayerTextDrawColor(playerid, gWashP_BtnAct[playerid], 0xF8FAFCFF);
    PlayerTextDrawUseBox(playerid, gWashP_BtnAct[playerid], 1);
    PlayerTextDrawBoxColor(playerid, gWashP_BtnAct[playerid], 0x16A34AE8);
    PlayerTextDrawSetOutline(playerid, gWashP_BtnAct[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gWashP_BtnAct[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gWashP_BtnAct[playerid], 1);
    PlayerTextDrawSetSelectable(playerid, gWashP_BtnAct[playerid], 1);

    gWashP_Created[playerid] = true;

    for (new i = 0; i < sizeof(gWashG); i++) TextDrawShowForPlayer(playerid, gWashG[i]);
    TextDrawShowForPlayer(playerid, gWashBtnClose);

    KajurWashUI_Render(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);

    // Character animation ONLY while checking/operating the washing machine TextDraw!
    ApplyAnimation(playerid, "CRIB", "PED_Console_Loop", 4.1, 1, 0, 0, 0, 0, 1);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= ACTIONS: START WASH & COLLECT =========================

static KajurWash_StartCycle(playerid, slot, amt)
{
    if (gWashMachines[slot][wmState] != WASH_STATE_IDLE) {
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_ERROR, "MESIN DIPAKAI", "Mesin ini sudah dipakai player lain! Tidak bisa ditumpuk.", 3500);
        KajurWashUI_Render(playerid);
        return 0;
    }

    new dirty = Inventory_Count(playerid, "Dirty Money");
    if (amt < 100 || amt > dirty) {
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_ERROR, "NOMINAL TIDAK VALID", sprintf("Butuh minimal $100 Dirty Money (Kamu punya: $%d).", dirty), 3500);
        return 0;
    }

    // Random duration: 7 to 10 minutes (420..600 seconds)!
    new durSec = RandomEx(WASH_MIN_SEC, WASH_MAX_SEC);
    new cleanAmt = amt - ((amt * WASH_FEE_PCT) / 100);
    new now = gettime();

    Inventory_Remove(playerid, "Dirty Money", amt); // Triggers FiveM Red -OUT Dirty Money card!

    gWashMachines[slot][wmState] = WASH_STATE_WASHING;
    gWashMachines[slot][wmOwnerCharID] = PlayerData[playerid][pID];
    format(gWashMachines[slot][wmOwnerName], MAX_PLAYER_NAME, "%s", ReturnName(playerid, 0));
    gWashMachines[slot][wmDirtyAmt] = amt;
    gWashMachines[slot][wmCleanAmt] = cleanAmt;
    gWashMachines[slot][wmStartTime] = now;
    gWashMachines[slot][wmEndTime] = now + durSec;
    gWashMachines[slot][wmReadySince] = 0;

    KajurWash_UpdateLabel(slot);
    KajurWashUI_Render(playerid);

    PlayerPlaySound(playerid, 1130, 0.0, 0.0, 0.0);
    SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s memasukkan tumpukan uang kotor merah ke dalam %s dan menyalakan siklus cuci.", ReturnName(playerid, 0, 1), gWashMachines[slot][wmName]);
    SendServerMessage(playerid, "%s mulai berputar (%s Dirty -> %s Cash)! Durasi acak: "YELLOW"%d menit %02d detik"WHITE". Tutup panel untuk bebas bergerak.", gWashMachines[slot][wmName], FormatNumber(amt), FormatNumber(cleanAmt), durSec / 60, durSec % 60);
    ShowKajurToast(playerid, TOAST_INFO, "MESIN BERPUTAR", sprintf("Durasi %d:%02d! Tutup panel kapan saja untuk bebas bergerak.", durSec / 60, durSec % 60), 4500);
    return 1;
}

static KajurWash_Collect(playerid, slot)
{
    if (gWashMachines[slot][wmOwnerCharID] != PlayerData[playerid][pID]) {
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_ERROR, "BUKAN MILIKMU", sprintf("Mesin ini berisi uang milik %s!", gWashMachines[slot][wmOwnerName]), 3500);
        return 0;
    }

    new clean = gWashMachines[slot][wmCleanAmt];
    new dirty = gWashMachines[slot][wmDirtyAmt];
    KajurWash_ResetRuntime(slot);
    KajurWash_UpdateLabel(slot);
    KajurWashUI_Close(playerid, true, true);

    ApplyAnimation(playerid, "DEALER", "DEALER_DEAL", 4.1, 0, 0, 0, 0, 1400, 1);
    GiveMoney(playerid, clean); // Triggers FiveM Green +IN Cash card!

    SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s mengeluarkan tumpukan uang bersih dari %s.", ReturnName(playerid, 0, 1), gWashMachines[slot][wmName]);
    SendServerMessage(playerid, "Berhasil mengambil "GREEN"%s Cash Bersih "WHITE"(dari %s Dirty Money, fee %d%%).", FormatNumber(clean), FormatNumber(dirty), WASH_FEE_PCT);
    ShowKajurToast(playerid, TOAST_SUCCESS, "UANG BERSIH DIAMBIL", sprintf("+%s Cash Bersih dari %s!", FormatNumber(clean), gWashMachines[slot][wmName]), 4500);
    return 1;
}

// ========================= PUBLIC ENTRY & CLICK CALLBACKS =========================

forward KajurWash_TryInteract(playerid);
public KajurWash_TryInteract(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (IsPlayerInAnyVehicle(playerid) || gWashUI_Open[playerid])
        return 0;

    new slot = KajurWash_Nearest(playerid, 2.25);
    if (slot == -1)
        return 0;

    KajurWashUI_Open(playerid, slot);
    return 1;
}

forward KajurWash_OnClickTD(playerid, Text:clickedid);
public KajurWash_OnClickTD(playerid, Text:clickedid)
{
    if (!gWashUI_Open[playerid]) return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW || clickedid == gWashBtnClose) {
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        KajurWashUI_Close(playerid, (clickedid == gWashBtnClose), true);
        return 1;
    }

    new slot = gWashUI_Slot[playerid];
    if (slot < 0 || slot >= MAX_WASH_MACHINES || gWashMachines[slot][wmState] != WASH_STATE_IDLE)
        return 1;

    new dirty = Inventory_Count(playerid, "Dirty Money");

    // 5 Quick Amount Buttons: -$500, +$500, +$2K, MAX, KETIK
    if (clickedid == gWashBtnAmt[0]) { // -$500
        gWashUI_Amount[playerid] -= 500;
        if (gWashUI_Amount[playerid] < 100) gWashUI_Amount[playerid] = (dirty >= 100) ? 100 : 0;
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        KajurWashUI_Render(playerid);
        return 1;
    }
    if (clickedid == gWashBtnAmt[1]) { // +$500
        gWashUI_Amount[playerid] += 500;
        if (gWashUI_Amount[playerid] > dirty) gWashUI_Amount[playerid] = dirty;
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        KajurWashUI_Render(playerid);
        return 1;
    }
    if (clickedid == gWashBtnAmt[2]) { // +$2,000
        gWashUI_Amount[playerid] += 2000;
        if (gWashUI_Amount[playerid] > dirty) gWashUI_Amount[playerid] = dirty;
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        KajurWashUI_Render(playerid);
        return 1;
    }
    if (clickedid == gWashBtnAmt[3]) { // MAX
        gWashUI_Amount[playerid] = dirty;
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        KajurWashUI_Render(playerid);
        return 1;
    }
    if (clickedid == gWashBtnAmt[4]) { // KETIK (Custom input)
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        Dialog_Show(playerid, KajurWashCustomAmt, DIALOG_STYLE_INPUT, "Input Nominal Dirty Money",
            ""WHITE"Dirty Money di tas kamu: "RED"%s\n"WHITE"Masukkan jumlah tepat yang ingin dicuci (min $100, atau ketik "YELLOW"all"WHITE"):",
            "Terapkan", "Batal", FormatNumber(dirty));
        return 1;
    }
    return 1;
}

forward KajurWash_OnClickPTD(playerid, PlayerText:playertextid);
public KajurWash_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gWashUI_Open[playerid]) return 0;

    if (playertextid == gWashP_BtnAct[playerid]) {
        new slot = gWashUI_Slot[playerid];
        if (slot < 0 || slot >= MAX_WASH_MACHINES || !gWashMachines[slot][wmExists]) {
            KajurWashUI_Close(playerid, true, true);
            return 1;
        }

        if (gWashMachines[slot][wmState] == WASH_STATE_IDLE) {
            KajurWash_StartCycle(playerid, slot, gWashUI_Amount[playerid]);
        } else if (gWashMachines[slot][wmState] == WASH_STATE_READY) {
            if (gWashMachines[slot][wmOwnerCharID] == PlayerData[playerid][pID]) {
                KajurWash_Collect(playerid, slot);
            } else {
                PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
                ShowKajurToast(playerid, TOAST_ERROR, "TERKUNCI", sprintf("Cucian ini milik %s! Gunakan mesin lain.", gWashMachines[slot][wmOwnerName]), 3500);
                KajurWashUI_Close(playerid, true, true);
            }
        } else {
            // WASHING -> Close & let player roam freely!
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            KajurWashUI_Close(playerid, true, true);
        }
        return 1;
    }
    return 0;
}

Dialog:KajurWashCustomAmt(playerid, response, listitem, inputtext[])
{
    if (!gWashUI_Open[playerid]) return 1;

    if (response) {
        new dirty = Inventory_Count(playerid, "Dirty Money");
        new val = (!strcmp(inputtext, "all", true)) ? dirty : strval(inputtext);
        if (val < 100 || val > dirty) {
            ShowKajurToast(playerid, TOAST_ERROR, "NOMINAL SALAH", sprintf("Masukkan antara $100 s/d $%d Dirty Money.", dirty), 3500);
        } else {
            gWashUI_Amount[playerid] = val;
            KajurWashUI_Render(playerid);
        }
    }
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

// ========================= TIMERS (1s MACHINE + 250ms DRUM SPIN) =========================

forward KajurWash_Tick();
public KajurWash_Tick()
{
    new now = gettime();
    for (new i = 0; i < MAX_WASH_MACHINES; i++) {
        if (!gWashMachines[i][wmExists]) continue;

        if (gWashMachines[i][wmState] == WASH_STATE_WASHING) {
            if (now >= gWashMachines[i][wmEndTime]) {
                gWashMachines[i][wmState] = WASH_STATE_READY;
                gWashMachines[i][wmReadySince] = now;
                KajurWash_UpdateLabel(i);

                new ownerid = KajurWash_FindPlayerByCharID(gWashMachines[i][wmOwnerCharID]);
                if (ownerid != INVALID_PLAYER_ID) {
                    ShowKajurToast(ownerid, TOAST_SUCCESS, "CUCI UANG SELESAI!", sprintf("%s selesai! Ambil %s Cash Bersih sekarang!", gWashMachines[i][wmName], FormatNumber(gWashMachines[i][wmCleanAmt])), 6000);
                    SendServerMessage(ownerid, "%s sudah selesai! Segera ambil "GREEN"%s Cash Bersih "WHITE"dengan [L-ALT] atau /ambilcuci.", gWashMachines[i][wmName], FormatNumber(gWashMachines[i][wmCleanAmt]));
                }
            } else {
                KajurWash_UpdateLabel(i);
            }
        } else if (gWashMachines[i][wmState] == WASH_STATE_READY) {
            if (gWashMachines[i][wmReadySince] > 0 && (now - gWashMachines[i][wmReadySince]) >= WASH_EXPIRE_READY_SEC) {
                KajurWash_ResetRuntime(i);
                KajurWash_UpdateLabel(i);
            }
        }
    }
    return 1;
}

forward KajurWash_AnimTick();
public KajurWash_AnimTick()
{
    foreach (new p : Player) {
        if (!gWashUI_Open[p]) continue;

        new slot = gWashUI_Slot[p];
        if (slot < 0 || slot >= MAX_WASH_MACHINES || !gWashMachines[slot][wmExists]) {
            KajurWashUI_Close(p, true, true);
            continue;
        }

        // Auto-close if player somehow moved far from the washing machine
        if (GetPlayerDistanceFromPoint(p, gWashMachines[slot][wmPos][0], gWashMachines[slot][wmPos][1], gWashMachines[slot][wmPos][2]) > 4.2) {
            KajurWashUI_Close(p, true, true);
            continue;
        }

        if (gWashMachines[slot][wmState] == WASH_STATE_WASHING) {
            gWashUI_AnimStep[p]++;
            KajurWashUI_Render(p);
        } else if (gWashMachines[slot][wmState] == WASH_STATE_READY && gWashUI_AnimStep[p] != -1) {
            gWashUI_AnimStep[p] = -1;
            KajurWashUI_Render(p);
        }
    }
    return 1;
}

// ========================= MYSQL LOADERS & AUTO-SEEDER =========================

forward KajurWash_DelayLoad();
public KajurWash_DelayLoad()
{
    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_wash_machines`", "KajurWash_OnLoad");
    return 1;
}

forward KajurWash_OnLoad();
public KajurWash_OnLoad()
{
    new rows = cache_num_rows();
    if (rows == 0) {
        // Auto-seed 6 cleanly spaced Washing Machines along the Underground North Wall!
        new query[256];
        for (new i = 0; i < sizeof(gDefaultWashPos); i++) {
            gWashMachines[i][wmExists] = true;
            gWashMachines[i][wmSQLID] = 0;
            format(gWashMachines[i][wmName], 32, "Mesin Cuci #%d", i + 1);
            gWashMachines[i][wmPos][0] = gDefaultWashPos[i][0];
            gWashMachines[i][wmPos][1] = gDefaultWashPos[i][1];
            gWashMachines[i][wmPos][2] = gDefaultWashPos[i][2];
            gWashMachines[i][wmPos][3] = gDefaultWashPos[i][3];
            gWashMachines[i][wmInt] = 0;
            gWashMachines[i][wmVW] = 0;
            gWashMachines[i][wmSpawnObj] = true;
            gWashMachines[i][wmObject] = INVALID_STREAMER_ID;
            gWashMachines[i][wmLabel] = Text3D:INVALID_3DTEXT_ID;
            KajurWash_ResetRuntime(i);
            KajurWash_SpawnVisual(i);

            mysql_format(g_iHandle, query, sizeof(query),
                "INSERT INTO `kajur_wash_machines` (`name`,`x`,`y`,`z`,`a`,`interior`,`vw`,`spawn_obj`) VALUES ('%e','%.4f','%.4f','%.4f','%.4f','0','0','1')",
                gWashMachines[i][wmName], gDefaultWashPos[i][0], gDefaultWashPos[i][1], gDefaultWashPos[i][2], gDefaultWashPos[i][3]);
            mysql_tquery(g_iHandle, query, "KajurWash_OnCreated", "d", i);
        }
        printf("*** [GL:RP Underground Laundry] Auto-seeded %d spaced washing machines along North Wall!", sizeof(gDefaultWashPos));
        return 1;
    }

    for (new r = 0; r < rows && r < MAX_WASH_MACHINES; r++) {
        gWashMachines[r][wmExists] = true;
        cache_get_value_int(r, "id", gWashMachines[r][wmSQLID]);
        cache_get_value_name(r, "name", gWashMachines[r][wmName], 32);
        cache_get_value_float(r, "x", gWashMachines[r][wmPos][0]);
        cache_get_value_float(r, "y", gWashMachines[r][wmPos][1]);
        cache_get_value_float(r, "z", gWashMachines[r][wmPos][2]);
        cache_get_value_float(r, "a", gWashMachines[r][wmPos][3]);
        cache_get_value_int(r, "interior", gWashMachines[r][wmInt]);
        cache_get_value_int(r, "vw", gWashMachines[r][wmVW]);
        new spObj = 0;
        cache_get_value_int(r, "spawn_obj", spObj);
        gWashMachines[r][wmSpawnObj] = (spObj != 0);
        gWashMachines[r][wmObject] = INVALID_STREAMER_ID;
        gWashMachines[r][wmLabel] = Text3D:INVALID_3DTEXT_ID;
        KajurWash_ResetRuntime(r);
        KajurWash_SpawnVisual(r);
    }
    printf("*** [GL:RP Underground Laundry] %d washing machine station(s) loaded.", rows);
    return 1;
}

forward KajurWash_OnCreated(slot);
public KajurWash_OnCreated(slot)
{
    if (slot >= 0 && slot < MAX_WASH_MACHINES && gWashMachines[slot][wmExists]) {
        gWashMachines[slot][wmSQLID] = cache_insert_id();
    }
    return 1;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    for (new i = 0; i < MAX_WASH_MACHINES; i++) {
        gWashMachines[i][wmExists] = false;
        gWashMachines[i][wmObject] = INVALID_STREAMER_ID;
        gWashMachines[i][wmLabel] = Text3D:INVALID_3DTEXT_ID;
        KajurWash_ResetRuntime(i);
    }

    KajurWashUI_CreateGlobal();

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_wash_machines` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `name` VARCHAR(32) NOT NULL DEFAULT 'Mesin Cuci',\
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `a` FLOAT NOT NULL,\
            `interior` INT(11) NOT NULL DEFAULT 0, `vw` INT(11) NOT NULL DEFAULT 0,\
            `spawn_obj` TINYINT(1) NOT NULL DEFAULT 1,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    SetTimer("KajurWash_DelayLoad", 2400, false);

    if (gWashTickTimer != -1) KillTimer(gWashTickTimer);
    if (gWashAnimTimer != -1) KillTimer(gWashAnimTimer);
    gWashTickTimer = SetTimer("KajurWash_Tick", 1000, true);
    gWashAnimTimer = SetTimer("KajurWash_AnimTick", 250, true);

    print("[Green Line Module] Interactive Underground Washing Machine Console (7-10m + 6 Machines) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gWashUI_Open[playerid] = false;
    g_KajurWashUIOpen[playerid] = false;
    gWashUI_Slot[playerid] = -1;
    gWashUI_Amount[playerid] = 0;
    gWashUI_AnimStep[playerid] = 0;
    gWashUI_AmtBtnsShown[playerid] = false;
    gWashP_Created[playerid] = false;
    gWashP_Title[playerid]     = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Water[playerid]     = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Money3D[playerid]   = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Bubble[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gWashP_ProgTrack[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gWashP_ProgFill[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gWashP_Calc[playerid]      = PlayerText:INVALID_TEXT_DRAW;
    gWashP_BtnAct[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gWashListCount[playerid]   = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurWashUI_Close(playerid, false, false);
    return 1;
}

// ========================= COMMANDS =========================

CMD:ambilcuci(playerid, params[])
{
    if (!KajurWash_TryInteract(playerid))
        return SendErrorMessage(playerid, "Tidak ada Mesin Cuci Uang di dekatmu! Dekati mesin lalu tekan [L-ALT].");
    return 1;
}

CMD:sitacuci(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_POLICE || !PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Hanya anggota LSPD on-duty yang bisa menyita uang kotor dari mesin cuci!");

    new slot = KajurWash_Nearest(playerid, 2.8);
    if (slot == -1)
        return SendErrorMessage(playerid, "Tidak ada Mesin Cuci Uang di dekatmu.");

    if (gWashMachines[slot][wmState] == WASH_STATE_IDLE)
        return SendErrorMessage(playerid, "Mesin cuci ini sedang kosong.");

    new seized = gWashMachines[slot][wmDirtyAmt];
    new ownerid = KajurWash_FindPlayerByCharID(gWashMachines[slot][wmOwnerCharID]);
    KajurWash_ResetRuntime(slot);
    KajurWash_UpdateLabel(slot);

    SendNearbyMessage(playerid, 15.0, X11_LIGHTBLUE, "* Petugas %s mematikan mesin cuci ilegal dan menyita %s uang kotor sebagai barang bukti!", ReturnName(playerid, 0, 1), FormatNumber(seized));
    ShowKajurToast(playerid, TOAST_SUCCESS, "BARANG BUKTI DISITA", sprintf("Menyita %s Dirty Money dari %s!", FormatNumber(seized), gWashMachines[slot][wmName]), 4500);

    if (ownerid != INVALID_PLAYER_ID) {
        ShowKajurToast(ownerid, TOAST_ERROR, "DIGEREBEK LSPD!", sprintf("%s digerebek polisi! %s Dirty Money disita!", gWashMachines[slot][wmName], FormatNumber(seized)), 5500);
    }
    return 1;
}

CMD:addmesincuci(playerid, params[])
{
    if (CheckAdmin(playerid, 5))
        return PermissionError(playerid);

    new mname[32], spawnObj = 1;
    if (sscanf(params, "s[32]D(1)", mname, spawnObj))
        return SendSyntaxMessage(playerid, "/addmesincuci [nama mesin] [opsional: 1=auto spawn 1208 | 0=tanpa object]");

    new slot = -1;
    for (new i = 0; i < MAX_WASH_MACHINES; i++) {
        if (!gWashMachines[i][wmExists]) { slot = i; break; }
    }
    if (slot == -1)
        return SendErrorMessage(playerid, "Slot mesin cuci sudah penuh (maks %d).", MAX_WASH_MACHINES);

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);

    gWashMachines[slot][wmExists] = true;
    gWashMachines[slot][wmSQLID] = 0;
    format(gWashMachines[slot][wmName], 32, "%s", mname);
    gWashMachines[slot][wmPos][0] = x;
    gWashMachines[slot][wmPos][1] = y;
    gWashMachines[slot][wmPos][2] = (spawnObj != 0) ? (z - 0.95) : z;
    gWashMachines[slot][wmPos][3] = a;
    gWashMachines[slot][wmInt] = intr;
    gWashMachines[slot][wmVW] = vw;
    gWashMachines[slot][wmSpawnObj] = (spawnObj != 0);
    gWashMachines[slot][wmObject] = INVALID_STREAMER_ID;
    gWashMachines[slot][wmLabel] = Text3D:INVALID_3DTEXT_ID;
    KajurWash_ResetRuntime(slot);
    KajurWash_SpawnVisual(slot);
    Streamer_Update(playerid);

    new query[256];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_wash_machines` (`name`,`x`,`y`,`z`,`a`,`interior`,`vw`,`spawn_obj`) VALUES ('%e','%.4f','%.4f','%.4f','%.4f','%d','%d','%d')",
        mname, x, y, gWashMachines[slot][wmPos][2], a, intr, vw, (spawnObj != 0) ? 1 : 0);
    mysql_tquery(g_iHandle, query, "KajurWash_OnCreated", "d", slot);

    SendServerMessage(playerid, "Mesin Cuci #%d (%s) berhasil dibuat di %.2f, %.2f, %.2f (Int:%d VW:%d)!", slot + 1, mname, x, y, gWashMachines[slot][wmPos][2], intr, vw);
    return 1;
}

CMD:delmesincuci(playerid, params[])
{
    if (CheckAdmin(playerid, 5))
        return PermissionError(playerid);

    new slot = KajurWash_Nearest(playerid, 3.5);
    if (slot == -1)
        return SendErrorMessage(playerid, "Tidak ada Mesin Cuci Uang dalam radius 3.5 meter.");

    if (gWashMachines[slot][wmSQLID] > 0) {
        new query[96];
        mysql_format(g_iHandle, query, sizeof(query), "DELETE FROM `kajur_wash_machines` WHERE `id` = '%d'", gWashMachines[slot][wmSQLID]);
        mysql_tquery(g_iHandle, query);
    }

    if (IsValidDynamicObject(gWashMachines[slot][wmObject])) DestroyDynamicObject(gWashMachines[slot][wmObject]);
    if (IsValidDynamic3DTextLabel(gWashMachines[slot][wmLabel])) DestroyDynamic3DTextLabel(gWashMachines[slot][wmLabel]);
    gWashMachines[slot][wmObject] = INVALID_STREAMER_ID;
    gWashMachines[slot][wmLabel] = Text3D:INVALID_3DTEXT_ID;
    gWashMachines[slot][wmExists] = false;
    KajurWash_ResetRuntime(slot);

    SendServerMessage(playerid, "Mesin Cuci #%d berhasil dihapus permanen.", slot + 1);
    return 1;
}

CMD:listmesincuci(playerid, params[])
{
    if (CheckAdmin(playerid, 4))
        return PermissionError(playerid);

    new str[1536], cnt = 0;
    strcat(str, "Nama Mesin\tStatus\tLokasi (Int/VW)\n");

    for (new i = 0; i < MAX_WASH_MACHINES; i++) {
        if (!gWashMachines[i][wmExists]) continue;
        new st[24];
        if (gWashMachines[i][wmState] == WASH_STATE_IDLE) format(st, sizeof(st), ""GREEN"TERSEDIA");
        else if (gWashMachines[i][wmState] == WASH_STATE_WASHING) format(st, sizeof(st), ""YELLOW"BERPUTAR");
        else format(st, sizeof(st), ""CYAN"SIAP AMBIL");

        format(str, sizeof(str), "%s#%d %s\t%s\tInt:%d VW:%d\n", str, i + 1, gWashMachines[i][wmName], st, gWashMachines[i][wmInt], gWashMachines[i][wmVW]);
        gWashListMap[playerid][cnt++] = i;
    }

    gWashListCount[playerid] = cnt;
    if (cnt == 0)
        return SendErrorMessage(playerid, "Belum ada Mesin Cuci terdaftar!");

    Dialog_Show(playerid, KajurWashListDlg, DIALOG_STYLE_TABLIST_HEADERS, "Daftar Mesin Cuci Underground (Klik untuk TP)", str, "Teleport", "Tutup");
    return 1;
}

Dialog:KajurWashListDlg(playerid, response, listitem, inputtext[])
{
    if (!response || listitem < 0 || listitem >= gWashListCount[playerid]) return 1;
    new slot = gWashListMap[playerid][listitem];
    if (!gWashMachines[slot][wmExists]) return 1;

    SetPlayerInterior(playerid, gWashMachines[slot][wmInt]);
    SetPlayerVirtualWorld(playerid, gWashMachines[slot][wmVW]);
    SetPlayerPosEx(playerid, gWashMachines[slot][wmPos][0] - 0.5, gWashMachines[slot][wmPos][1] - 1.3, gWashMachines[slot][wmPos][2] + 0.8, 1000);
    SendServerMessage(playerid, "Teleport ke %s.", gWashMachines[slot][wmName]);
    return 1;
}

CMD:givedirty(playerid, params[])
{
    if (CheckAdmin(playerid, 5))
        return PermissionError(playerid);

    new userid, amount;
    if (sscanf(params, "ud", userid, amount))
        return SendSyntaxMessage(playerid, "/givedirty [playerid/PartOfName] [jumlah] (alias: /adddirty, /uangmerah)");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid) || !SQL_IsCharacterLogged(userid))
        return SendErrorMessage(playerid, "Player tidak ditemukan / belum login.");

    if (amount < 1 || amount > 500000)
        return SendErrorMessage(playerid, "Jumlah uang kotor harus antara $1 - $500,000 per pemberian.");

    if (Inventory_Add(userid, "Dirty Money", 1212, amount) == -1)
        return SendErrorMessage(playerid, "Slot/kapasitas tas %s penuh!", ReturnName(userid, 0));

    PlayerPlaySound(userid, 5201, 0.0, 0.0, 0.0);
    SendServerMessage(playerid, "Berhasil menambahkan "RED"%s Dirty Money "WHITE"(Uang Merah) ke kantong "YELLOW"%s"WHITE"!", FormatNumber(amount), ReturnName(userid, 0));
    if (userid != playerid) {
        SendServerMessage(userid, "Admin %s menambahkan "RED"%s Dirty Money "WHITE"(Uang Merah) ke inventory kamu!", ReturnName(playerid, 0), FormatNumber(amount));
    }
    ShowKajurToast(userid, TOAST_SUCCESS, "UANG MERAH MASUK", sprintf("+%s Dirty Money ditambahkan ke kantong!", FormatNumber(amount)), 3800);
    return 1;
}

CMD:adddirty(playerid, params[])
    return cmd_givedirty(playerid, params);

CMD:uangmerah(playerid, params[])
    return cmd_givedirty(playerid, params);
