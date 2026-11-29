/*==============================================================================
    Kajur Roleplay - Blue Visual Arrow Toys Editor (PC + Android) & /toys Alias
    (Inspired by HAPPY V2 player_toystd — Redesigned in Kajur Midnight-Blue!)
    Developer: hotwill
    Module: modules/kajur/toys_editor.pwn

    Features:
      - Adds /toys & /dyoc aliases directly to /acc (plus fixes RGB tinting)
      - Sleek Left-Sidebar Blue Visual Arrow Editor (leaves center character
        100% unobstructed so you see every tweak live in real time!):
          * Mode Toggle Pill:  POSISI (X/Y/Z) | ROTASI (RX/RY/RZ) | SKALA (SX/SY/SZ)
          * Precision Pill:    HALUS (0.005 / 1.5) | SEDANG (0.02 / 6.0) | CEPAT (0.06 / 18.0)
          * 3 Clean Axis Rows with clickable Sky-Blue Left/Right Arrows & live values
          * RESET & SIMPAN pills (persists directly to MySQL `aksesoris`)
      - Works seamlessly on BOTH PC and Android without clunky dialog typing!
==============================================================================*/

#if defined _KAJUR_TOYSED_INC
    #endinput
#endif
#define _KAJUR_TOYSED_INC

#define KTOY_MODE_POS   0
#define KTOY_MODE_ROT   1
#define KTOY_MODE_SCL   2

#define KTOY_STEP_FINE  0
#define KTOY_STEP_MED   1
#define KTOY_STEP_FAST  2

// Static Global Left-Sidebar Frame (x=18..200, y=132..354)
static Text:gKToyG[5];
static Text:gKToyBtnModePos;
static Text:gKToyBtnModeRot;
static Text:gKToyBtnModeScl;
static Text:gKToyBtnReset;
static Text:gKToyBtnSave;
static Text:gKToyBtnClose;
static Text:gKToyArrowL[3];
static Text:gKToyArrowR[3];
static bool:gKToyGlobalCreated = false;

// Lazy Per-Player Live Value Readouts (only 6 PTDs while editing!)
static PlayerText:gKToyP_Header[MAX_PLAYERS];
static PlayerText:gKToyP_StepBtn[MAX_PLAYERS];
static PlayerText:gKToyP_AxisVal[MAX_PLAYERS][3];
static PlayerText:gKToyP_ModeBar[MAX_PLAYERS];
static bool:gKToyP_Created[MAX_PLAYERS] = {false, ...};

static bool:gKToy_Open[MAX_PLAYERS] = {false, ...};
static gKToy_Slot[MAX_PLAYERS] = {-1, ...};
static gKToy_Mode[MAX_PLAYERS] = {0, ...};
static gKToy_Step[MAX_PLAYERS] = {1, ...}; // default SEDANG

// ========================= GLOBAL FRAME =========================

static KajurToys_CreateGlobal()
{
    if (gKToyGlobalCreated) return 1;

    // [0] Outer shadow (x=16..202, y=130..356)
    gKToyG[0] = TextDrawCreate(16.0, 130.0, "LD_SPAC:white");
    TextDrawFont(gKToyG[0], 4);
    TextDrawTextSize(gKToyG[0], 186.0, 226.0);
    TextDrawColor(gKToyG[0], 0x07120BCC);

    // [1] Main Midnight-Navy Glass Card (x=18..200, y=132..354)
    gKToyG[1] = TextDrawCreate(18.0, 132.0, "LD_SPAC:white");
    TextDrawFont(gKToyG[1], 4);
    TextDrawTextSize(gKToyG[1], 182.0, 222.0);
    TextDrawColor(gKToyG[1], 0x07120BF2);

    // [2] Top Electric Sky-Blue Glow Strip
    gKToyG[2] = TextDrawCreate(18.0, 132.0, "LD_SPAC:white");
    TextDrawFont(gKToyG[2], 4);
    TextDrawTextSize(gKToyG[2], 182.0, 2.0);
    TextDrawColor(gKToyG[2], 0x52FF2EFF);

    // [3] Header Bar
    gKToyG[3] = TextDrawCreate(18.0, 134.0, "LD_SPAC:white");
    TextDrawFont(gKToyG[3], 4);
    TextDrawTextSize(gKToyG[3], 182.0, 19.0);
    TextDrawColor(gKToyG[3], 0x0E2B19F6);

    // [4] Axis Box Backdrop
    gKToyG[4] = TextDrawCreate(25.0, 204.0, "LD_SPAC:white");
    TextDrawFont(gKToyG[4], 4);
    TextDrawTextSize(gKToyG[4], 168.0, 110.0);
    TextDrawColor(gKToyG[4], 0x0E2B19E0);

    // Close X
    gKToyBtnClose = TextDrawCreate(190.0, 138.0, "X");
    TextDrawFont(gKToyBtnClose, 2);
    TextDrawLetterSize(gKToyBtnClose, 0.18, 0.88);
    TextDrawTextSize(gKToyBtnClose, 12.0, 16.0);
    TextDrawAlignment(gKToyBtnClose, 2);
    TextDrawColor(gKToyBtnClose, 0xF87171FF);
    TextDrawSetOutline(gKToyBtnClose, 0);
    TextDrawSetShadow(gKToyBtnClose, 0);
    TextDrawSetProportional(gKToyBtnClose, 1);
    TextDrawSetSelectable(gKToyBtnClose, 1);

    // 3 Mode Tabs (POSISI | ROTASI | SKALA) at y=160
    gKToyBtnModePos = TextDrawCreate(53.0, 160.0, "POSISI");
    TextDrawFont(gKToyBtnModePos, 2);
    TextDrawLetterSize(gKToyBtnModePos, 0.145, 0.74);
    TextDrawTextSize(gKToyBtnModePos, 13.0, 52.0);
    TextDrawAlignment(gKToyBtnModePos, 2);
    TextDrawColor(gKToyBtnModePos, 0xF8FAFCFF);
    TextDrawUseBox(gKToyBtnModePos, 1);
    TextDrawBoxColor(gKToyBtnModePos, 0x0E2B19E8);
    TextDrawSetOutline(gKToyBtnModePos, 0);
    TextDrawSetShadow(gKToyBtnModePos, 0);
    TextDrawSetProportional(gKToyBtnModePos, 1);
    TextDrawSetSelectable(gKToyBtnModePos, 1);

    gKToyBtnModeRot = TextDrawCreate(109.0, 160.0, "ROTASI");
    TextDrawFont(gKToyBtnModeRot, 2);
    TextDrawLetterSize(gKToyBtnModeRot, 0.145, 0.74);
    TextDrawTextSize(gKToyBtnModeRot, 13.0, 52.0);
    TextDrawAlignment(gKToyBtnModeRot, 2);
    TextDrawColor(gKToyBtnModeRot, 0xF8FAFCFF);
    TextDrawUseBox(gKToyBtnModeRot, 1);
    TextDrawBoxColor(gKToyBtnModeRot, 0x0E2B19E8);
    TextDrawSetOutline(gKToyBtnModeRot, 0);
    TextDrawSetShadow(gKToyBtnModeRot, 0);
    TextDrawSetProportional(gKToyBtnModeRot, 1);
    TextDrawSetSelectable(gKToyBtnModeRot, 1);

    gKToyBtnModeScl = TextDrawCreate(165.0, 160.0, "SKALA");
    TextDrawFont(gKToyBtnModeScl, 2);
    TextDrawLetterSize(gKToyBtnModeScl, 0.145, 0.74);
    TextDrawTextSize(gKToyBtnModeScl, 13.0, 52.0);
    TextDrawAlignment(gKToyBtnModeScl, 2);
    TextDrawColor(gKToyBtnModeScl, 0xF8FAFCFF);
    TextDrawUseBox(gKToyBtnModeScl, 1);
    TextDrawBoxColor(gKToyBtnModeScl, 0x0E2B19E8);
    TextDrawSetOutline(gKToyBtnModeScl, 0);
    TextDrawSetShadow(gKToyBtnModeScl, 0);
    TextDrawSetProportional(gKToyBtnModeScl, 1);
    TextDrawSetSelectable(gKToyBtnModeScl, 1);

    // 3 Axis Left/Right Sky-Blue Clickable Arrows (rows y=214, 248, 282)
    for (new r = 0; r < 3; r++) {
        new Float:ry = 214.0 + (float(r) * 34.0);

        gKToyArrowL[r] = TextDrawCreate(33.0, ry, "LD_BEAT:left");
        TextDrawFont(gKToyArrowL[r], 4);
        TextDrawTextSize(gKToyArrowL[r], 24.0, 24.0);
        TextDrawColor(gKToyArrowL[r], 0x52FF2EFF);
        TextDrawSetSelectable(gKToyArrowL[r], 1);

        gKToyArrowR[r] = TextDrawCreate(161.0, ry, "LD_BEAT:right");
        TextDrawFont(gKToyArrowR[r], 4);
        TextDrawTextSize(gKToyArrowR[r], 24.0, 24.0);
        TextDrawColor(gKToyArrowR[r], 0x52FF2EFF);
        TextDrawSetSelectable(gKToyArrowR[r], 1);
    }

    // Bottom Action Buttons: RESET (left) & SIMPAN (right)
    gKToyBtnReset = TextDrawCreate(62.0, 326.0, "RESET");
    TextDrawFont(gKToyBtnReset, 2);
    TextDrawLetterSize(gKToyBtnReset, 0.165, 0.84);
    TextDrawTextSize(gKToyBtnReset, 14.0, 74.0);
    TextDrawAlignment(gKToyBtnReset, 2);
    TextDrawColor(gKToyBtnReset, 0xF8FAFCFF);
    TextDrawUseBox(gKToyBtnReset, 1);
    TextDrawBoxColor(gKToyBtnReset, 0x27593AEE);
    TextDrawSetOutline(gKToyBtnReset, 0);
    TextDrawSetShadow(gKToyBtnReset, 0);
    TextDrawSetProportional(gKToyBtnReset, 1);
    TextDrawSetSelectable(gKToyBtnReset, 1);

    gKToyBtnSave = TextDrawCreate(154.0, 326.0, "SIMPAN");
    TextDrawFont(gKToyBtnSave, 2);
    TextDrawLetterSize(gKToyBtnSave, 0.165, 0.84);
    TextDrawTextSize(gKToyBtnSave, 14.0, 78.0);
    TextDrawAlignment(gKToyBtnSave, 2);
    TextDrawColor(gKToyBtnSave, 0xF8FAFCFF);
    TextDrawUseBox(gKToyBtnSave, 1);
    TextDrawBoxColor(gKToyBtnSave, 0x16B81AF0);
    TextDrawSetOutline(gKToyBtnSave, 0);
    TextDrawSetShadow(gKToyBtnSave, 0);
    TextDrawSetProportional(gKToyBtnSave, 1);
    TextDrawSetSelectable(gKToyBtnSave, 1);

    gKToyGlobalCreated = true;
    return 1;
}

// ========================= RENDER & LIVE APPLY =========================

static KajurToys_Render(playerid)
{
    if (!gKToy_Open[playerid] || !gKToyP_Created[playerid]) return 0;
    new id = gKToy_Slot[playerid];
    if (id < 0 || id >= MAX_ACC || !AccData[playerid][id][accExists]) return 0;

    // Header
    PlayerTextDrawSetString(playerid, gKToyP_Header[playerid], sprintf("TOYS ~g~~h~#%d ~w~%s", id, AccData[playerid][id][accName]));
    PlayerTextDrawShow(playerid, gKToyP_Header[playerid]);

    // Active mode underline indicator (x=27, 83, or 139)
    new Float:mx = (gKToy_Mode[playerid] == KTOY_MODE_POS) ? 27.0 : ((gKToy_Mode[playerid] == KTOY_MODE_ROT) ? 83.0 : 139.0);
    if (gKToyP_ModeBar[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(playerid, gKToyP_ModeBar[playerid]);
    gKToyP_ModeBar[playerid] = CreatePlayerTextDraw(playerid, mx, 173.5, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKToyP_ModeBar[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKToyP_ModeBar[playerid], 52.0, 2.2);
    PlayerTextDrawColor(playerid, gKToyP_ModeBar[playerid], 0x52FF2EFF);
    PlayerTextDrawShow(playerid, gKToyP_ModeBar[playerid]);

    // Step Precision Pill
    new stepLbl[32];
    if (gKToy_Step[playerid] == KTOY_STEP_FINE) format(stepLbl, sizeof(stepLbl), "PRESISI: ~g~~h~HALUS");
    else if (gKToy_Step[playerid] == KTOY_STEP_MED) format(stepLbl, sizeof(stepLbl), "PRESISI: ~g~SEDANG");
    else format(stepLbl, sizeof(stepLbl), "PRESISI: ~y~CEPAT");
    PlayerTextDrawSetString(playerid, gKToyP_StepBtn[playerid], stepLbl);
    PlayerTextDrawShow(playerid, gKToyP_StepBtn[playerid]);

    // 3 Axis Live Values
    for (new r = 0; r < 3; r++) {
        new valStr[28];
        if (gKToy_Mode[playerid] == KTOY_MODE_POS) {
            static const ax[3][4] = { "X", "Y", "Z" };
            format(valStr, sizeof(valStr), "~g~~h~%s~n~~w~%.3f", ax[r], AccData[playerid][id][accOffset][r]);
        } else if (gKToy_Mode[playerid] == KTOY_MODE_ROT) {
            static const ax[3][4] = { "RX", "RY", "RZ" };
            format(valStr, sizeof(valStr), "~g~~h~%s~n~~w~%.1f", ax[r], AccData[playerid][id][accRot][r]);
        } else {
            static const ax[3][4] = { "SX", "SY", "SZ" };
            format(valStr, sizeof(valStr), "~g~~h~%s~n~~w~%.3f", ax[r], AccData[playerid][id][accScale][r]);
        }
        PlayerTextDrawSetString(playerid, gKToyP_AxisVal[playerid][r], valStr);
        PlayerTextDrawShow(playerid, gKToyP_AxisVal[playerid][r]);
    }
    return 1;
}

static KajurToys_ApplyAxis(playerid, axis, dir)
{
    new id = gKToy_Slot[playerid];
    if (id < 0 || id >= MAX_ACC || !AccData[playerid][id][accExists]) return 0;

    new Float:delta;
    if (gKToy_Mode[playerid] == KTOY_MODE_POS) {
        delta = (gKToy_Step[playerid] == KTOY_STEP_FINE) ? 0.005 : ((gKToy_Step[playerid] == KTOY_STEP_MED) ? 0.020 : 0.060);
        AccData[playerid][id][accOffset][axis] += float(dir) * delta;
        if (AccData[playerid][id][accOffset][axis] > 1.0) AccData[playerid][id][accOffset][axis] = 1.0;
        if (AccData[playerid][id][accOffset][axis] < -1.0) AccData[playerid][id][accOffset][axis] = -1.0;
    } else if (gKToy_Mode[playerid] == KTOY_MODE_ROT) {
        delta = (gKToy_Step[playerid] == KTOY_STEP_FINE) ? 1.5 : ((gKToy_Step[playerid] == KTOY_STEP_MED) ? 6.0 : 18.0);
        AccData[playerid][id][accRot][axis] += float(dir) * delta;
        if (AccData[playerid][id][accRot][axis] >= 360.0) AccData[playerid][id][accRot][axis] -= 360.0;
        if (AccData[playerid][id][accRot][axis] < 0.0) AccData[playerid][id][accRot][axis] += 360.0;
    } else {
        delta = (gKToy_Step[playerid] == KTOY_STEP_FINE) ? 0.015 : ((gKToy_Step[playerid] == KTOY_STEP_MED) ? 0.050 : 0.120);
        AccData[playerid][id][accScale][axis] += float(dir) * delta;
        if (AccData[playerid][id][accScale][axis] > 2.0) AccData[playerid][id][accScale][axis] = 2.0;
        if (AccData[playerid][id][accScale][axis] < 0.15) AccData[playerid][id][accScale][axis] = 0.15;
    }

    Aksesoris_Attach(playerid, id);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    KajurToys_Render(playerid);
    return 1;
}

forward KajurToys_CloseEditor(playerid, bool:cancelSelect, bool:saveNow);
public KajurToys_CloseEditor(playerid, bool:cancelSelect, bool:saveNow)
{
    if (!gKToy_Open[playerid]) return 0;

    if (saveNow && gKToy_Slot[playerid] >= 0 && gKToy_Slot[playerid] < MAX_ACC && AccData[playerid][gKToy_Slot[playerid]][accExists]) {
        Aksesoris_Save(playerid, gKToy_Slot[playerid]);
        ShowKajurToast(playerid, TOAST_SUCCESS, "TOYS DISIMPAN", "Posisi & ukuran aksesoris berhasil disimpan permanen!", 3500);
    }

    for (new i = 0; i < sizeof(gKToyG); i++) TextDrawHideForPlayer(playerid, gKToyG[i]);
    TextDrawHideForPlayer(playerid, gKToyBtnModePos);
    TextDrawHideForPlayer(playerid, gKToyBtnModeRot);
    TextDrawHideForPlayer(playerid, gKToyBtnModeScl);
    TextDrawHideForPlayer(playerid, gKToyBtnReset);
    TextDrawHideForPlayer(playerid, gKToyBtnSave);
    TextDrawHideForPlayer(playerid, gKToyBtnClose);
    for (new r = 0; r < 3; r++) {
        TextDrawHideForPlayer(playerid, gKToyArrowL[r]);
        TextDrawHideForPlayer(playerid, gKToyArrowR[r]);
    }

    if (gKToyP_Created[playerid]) {
        if (gKToyP_Header[playerid] != PlayerText:INVALID_TEXT_DRAW)  PlayerTextDrawDestroy(playerid, gKToyP_Header[playerid]);
        if (gKToyP_StepBtn[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(playerid, gKToyP_StepBtn[playerid]);
        if (gKToyP_ModeBar[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(playerid, gKToyP_ModeBar[playerid]);
        for (new r = 0; r < 3; r++) {
            if (gKToyP_AxisVal[playerid][r] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(playerid, gKToyP_AxisVal[playerid][r]);
        }
        gKToyP_Created[playerid] = false;
    }

    gKToy_Open[playerid] = false;
    g_KajurToysEditOpen[playerid] = false;
    gKToy_Slot[playerid] = -1;

    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurToys_OpenEditor(playerid, slot);
public KajurToys_OpenEditor(playerid, slot)
{
    if (!IsPlayerConnected(playerid) || slot < 0 || slot >= MAX_ACC || !AccData[playerid][slot][accExists])
        return 0;

    if (!gKToyGlobalCreated) KajurToys_CreateGlobal();
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);
    if (gKToy_Open[playerid]) KajurToys_CloseEditor(playerid, false, false);

    // Ensure toy is attached before visual editing
    if (!IsPlayerAttachedObjectSlotUsed(playerid, slot)) {
        Aksesoris_Attach(playerid, slot);
    }

    gKToy_Open[playerid] = true;
    g_KajurToysEditOpen[playerid] = true;
    gKToy_Slot[playerid] = slot;
    gKToy_Mode[playerid] = KTOY_MODE_POS;
    gKToy_Step[playerid] = KTOY_STEP_MED;

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    // Create 6 Lazy PlayerTextDraws
    gKToyP_Header[playerid] = CreatePlayerTextDraw(playerid, 25.0, 139.0, "TOYS EDITOR");
    PlayerTextDrawFont(playerid, gKToyP_Header[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKToyP_Header[playerid], 0.145, 0.76);
    PlayerTextDrawAlignment(playerid, gKToyP_Header[playerid], 1);
    PlayerTextDrawColor(playerid, gKToyP_Header[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKToyP_Header[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKToyP_Header[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKToyP_Header[playerid], 1);

    gKToyP_ModeBar[playerid] = PlayerText:INVALID_TEXT_DRAW;

    // Clickable Step Precision Pill (y=182)
    gKToyP_StepBtn[playerid] = CreatePlayerTextDraw(playerid, 109.0, 182.0, "PRESISI: SEDANG");
    PlayerTextDrawFont(playerid, gKToyP_StepBtn[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKToyP_StepBtn[playerid], 0.145, 0.76);
    PlayerTextDrawTextSize(playerid, gKToyP_StepBtn[playerid], 13.0, 164.0);
    PlayerTextDrawAlignment(playerid, gKToyP_StepBtn[playerid], 2);
    PlayerTextDrawColor(playerid, gKToyP_StepBtn[playerid], 0xF8FAFCFF);
    PlayerTextDrawUseBox(playerid, gKToyP_StepBtn[playerid], 1);
    PlayerTextDrawBoxColor(playerid, gKToyP_StepBtn[playerid], 0x0E2B19E8);
    PlayerTextDrawSetOutline(playerid, gKToyP_StepBtn[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKToyP_StepBtn[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKToyP_StepBtn[playerid], 1);
    PlayerTextDrawSetSelectable(playerid, gKToyP_StepBtn[playerid], 1);

    for (new r = 0; r < 3; r++) {
        new Float:ry = 216.0 + (float(r) * 34.0);
        gKToyP_AxisVal[playerid][r] = CreatePlayerTextDraw(playerid, 109.0, ry, "X~n~0.000");
        PlayerTextDrawFont(playerid, gKToyP_AxisVal[playerid][r], 2);
        PlayerTextDrawLetterSize(playerid, gKToyP_AxisVal[playerid][r], 0.150, 0.76);
        PlayerTextDrawAlignment(playerid, gKToyP_AxisVal[playerid][r], 2);
        PlayerTextDrawColor(playerid, gKToyP_AxisVal[playerid][r], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKToyP_AxisVal[playerid][r], 0);
        PlayerTextDrawSetShadow(playerid, gKToyP_AxisVal[playerid][r], 0);
        PlayerTextDrawSetProportional(playerid, gKToyP_AxisVal[playerid][r], 1);
    }

    gKToyP_Created[playerid] = true;

    for (new i = 0; i < sizeof(gKToyG); i++) TextDrawShowForPlayer(playerid, gKToyG[i]);
    TextDrawShowForPlayer(playerid, gKToyBtnModePos);
    TextDrawShowForPlayer(playerid, gKToyBtnModeRot);
    TextDrawShowForPlayer(playerid, gKToyBtnModeScl);
    TextDrawShowForPlayer(playerid, gKToyBtnReset);
    TextDrawShowForPlayer(playerid, gKToyBtnSave);
    TextDrawShowForPlayer(playerid, gKToyBtnClose);
    for (new r = 0; r < 3; r++) {
        TextDrawShowForPlayer(playerid, gKToyArrowL[r]);
        TextDrawShowForPlayer(playerid, gKToyArrowR[r]);
    }

    KajurToys_Render(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= CLICK HANDLERS & HOOKS =========================

forward KajurToys_OnClickTD(playerid, Text:clickedid);
public KajurToys_OnClickTD(playerid, Text:clickedid)
{
    if (!gKToy_Open[playerid]) return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW || clickedid == gKToyBtnClose) {
        KajurToys_CloseEditor(playerid, (clickedid == gKToyBtnClose), true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gKToyBtnSave) {
        KajurToys_CloseEditor(playerid, true, true);
        PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gKToyBtnReset) {
        new id = gKToy_Slot[playerid];
        if (id >= 0 && id < MAX_ACC && AccData[playerid][id][accExists]) {
            AccData[playerid][id][accOffset][0] = 0.0; AccData[playerid][id][accOffset][1] = 0.0; AccData[playerid][id][accOffset][2] = 0.0;
            AccData[playerid][id][accRot][0] = 0.0;    AccData[playerid][id][accRot][1] = 0.0;    AccData[playerid][id][accRot][2] = 0.0;
            AccData[playerid][id][accScale][0] = 1.0;  AccData[playerid][id][accScale][1] = 1.0;  AccData[playerid][id][accScale][2] = 1.0;
            Aksesoris_Attach(playerid, id);
            KajurToys_Render(playerid);
            PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_INFO, "TOYS RESET", "Koordinat dikembalikan ke posisi default.", 2500);
        }
        return 1;
    }

    if (clickedid == gKToyBtnModePos) { gKToy_Mode[playerid] = KTOY_MODE_POS; PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0); KajurToys_Render(playerid); return 1; }
    if (clickedid == gKToyBtnModeRot) { gKToy_Mode[playerid] = KTOY_MODE_ROT; PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0); KajurToys_Render(playerid); return 1; }
    if (clickedid == gKToyBtnModeScl) { gKToy_Mode[playerid] = KTOY_MODE_SCL; PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0); KajurToys_Render(playerid); return 1; }

    for (new r = 0; r < 3; r++) {
        if (clickedid == gKToyArrowL[r]) { KajurToys_ApplyAxis(playerid, r, -1); return 1; }
        if (clickedid == gKToyArrowR[r]) { KajurToys_ApplyAxis(playerid, r, 1);  return 1; }
    }
    return 1;
}

forward KajurToys_OnClickPTD(playerid, PlayerText:playertextid);
public KajurToys_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKToy_Open[playerid]) return 0;

    if (playertextid == gKToyP_StepBtn[playerid]) {
        gKToy_Step[playerid] = (gKToy_Step[playerid] + 1) % 3;
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        KajurToys_Render(playerid);
        return 1;
    }
    return 0;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KajurToys_CreateGlobal();
    print("[Green Line Module] Blue Visual Arrow Toys Editor (PC/Android) + /toys loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKToy_Open[playerid] = false;
    g_KajurToysEditOpen[playerid] = false;
    gKToyP_Created[playerid] = false;
    gKToy_Slot[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKToy_Open[playerid]) KajurToys_CloseEditor(playerid, false, false);
    return 1;
}

// Convenient /toys and /dyoc aliases -> opens Kajur Accessories menu!
CMD:toys(playerid, params[])
    return cmd_acc(playerid);

CMD:dyoc(playerid, params[])
    return cmd_acc(playerid);
