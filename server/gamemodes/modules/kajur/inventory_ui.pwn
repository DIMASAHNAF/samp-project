/*==============================================================================
    Kajur Roleplay - Modern 5x4 Clickable 3D Inventory + 3D Character Preview
    (Layout inspired by HAPPY V2 ACNL + Kajur Midnight-Glass & Cyan Theme)
    Developer: hotwill
    Module: modules/kajur/inventory_ui.pwn

    Features:
      - 5x4 Clickable 3D Model Preview Grid (20 items per page + Pagination!)
      - Top-left qty & weight micro-readout + bottom centered item name per slot
      - Center Vertical Weight Progress Divider (Green -> Amber -> Red)
      - Right Full-Body 3D Character Skin Preview + Character Name + ID &
        Selected Item Detail Footer
      - Bottom Detached Rounded-Pill Action Dock:
          * USE | AMOUNT (quick qty preset!) | GIVE | DROP | HOTBAR | < > | CLOSE
      - Built-in Synced "Cash (Uang Tunai)" (Slot #1, Model 1212, No Drop)
      - Vivid Crimson Red Tint (0xFF3838FF) for "Dirty Money"
      - Live VIP Backpack Capacity & Weight System (/tas, /kapasitas, /baginfo)
      - Zero idle PlayerTextDraws (all 67 PTDs created lazily on open & destroyed
        cleanly on close; auto-hides HUD & Speedometer while open)
==============================================================================*/

#if defined _KAJUR_INV_INC
    #endinput
#endif
#define _KAJUR_INV_INC

#define KINV_SLOTS_PAGE     20
#define KINV_SLOT_CASH      -2
#define KINV_WBAR_MAX_H     187.5
#define KINV_PILL_COUNT     5

// Global static frames, pill decorations & clickable buttons
static Text:gKInv_BG[11];
static Text:gKInv_PillDecor[KINV_PILL_COUNT * 3]; // 3 parts per rounded pill (left cap, right cap, fill)
static Text:gKInv_BtnUse;
static Text:gKInv_BtnGive;
static Text:gKInv_BtnDrop;
static Text:gKInv_BtnPrev;
static Text:gKInv_BtnNext;
static Text:gKInv_BtnClose;
static bool:gKInv_GlobalCreated = false;

// Per-player dynamic elements (ONLY allocated while Inventory UI is open!)
static PlayerText:gKInv_SlotModel[MAX_PLAYERS][KINV_SLOTS_PAGE];
static PlayerText:gKInv_SlotQty[MAX_PLAYERS][KINV_SLOTS_PAGE];
static PlayerText:gKInv_SlotName[MAX_PLAYERS][KINV_SLOTS_PAGE];
static PlayerText:gKInv_HeaderInfo[MAX_PLAYERS];
static PlayerText:gKInv_WeightText[MAX_PLAYERS];
static PlayerText:gKInv_WeightBar[MAX_PLAYERS];
static PlayerText:gKInv_SkinPreview[MAX_PLAYERS];
static PlayerText:gKInv_CharName[MAX_PLAYERS];
static PlayerText:gKInv_DetailText[MAX_PLAYERS];
static PlayerText:gKInv_BtnAmt[MAX_PLAYERS];

static bool:gKInv_Open[MAX_PLAYERS] = {false, ...};
static bool:gKInv_UseModern[MAX_PLAYERS] = {true, ...};
static gKInv_Page[MAX_PLAYERS] = {0, ...};
static gKInv_SelectedSlot[MAX_PLAYERS] = {-1, ...}; // 0..19 on current page
static gKInv_MapIndex[MAX_PLAYERS][KINV_SLOTS_PAGE]; // >=0 InventoryData idx, -2 = Cash, -1 = empty
static gKInv_PresetAmt[MAX_PLAYERS] = {0, ...};      // Quick AMOUNT preset (0 = ask via dialog)
static gKInv_CashTarget[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gKInv_OpenTick[MAX_PLAYERS] = {0, ...};       // Anti-CancelSelectTextDraw race guard

// ========================= GLOBAL LAYOUT BUILDER =========================

static KInv_CreatePillBg(pillIdx, Float:x, Float:y, Float:w, col)
{
    new base = pillIdx * 3;
    // Left rounded cap
    gKInv_PillDecor[base] = TextDrawCreate(x - 6.0, y - 2.5, "LD_BEAT:chit");
    TextDrawFont(gKInv_PillDecor[base], 4);
    TextDrawTextSize(gKInv_PillDecor[base], 14.0, 17.5);
    TextDrawColor(gKInv_PillDecor[base], col);

    // Right rounded cap
    gKInv_PillDecor[base + 1] = TextDrawCreate(x + w - 8.0, y - 2.5, "LD_BEAT:chit");
    TextDrawFont(gKInv_PillDecor[base + 1], 4);
    TextDrawTextSize(gKInv_PillDecor[base + 1], 14.0, 17.5);
    TextDrawColor(gKInv_PillDecor[base + 1], col);

    // Center bar connecting caps
    gKInv_PillDecor[base + 2] = TextDrawCreate(x + 1.0, y, "LD_SPAC:white");
    TextDrawFont(gKInv_PillDecor[base + 2], 4);
    TextDrawTextSize(gKInv_PillDecor[base + 2], w - 2.0, 12.5);
    TextDrawColor(gKInv_PillDecor[base + 2], col);
    return 1;
}

static KInv_CreateGlobal()
{
    if (gKInv_GlobalCreated)
        return 1;

    // 0: Main Window Subtle Translucent Shadow (x=142..506, y=104..332)
    gKInv_BG[0] = TextDrawCreate(142.0, 104.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[0], 4);
    TextDrawTextSize(gKInv_BG[0], 364.0, 228.0);
    TextDrawColor(gKInv_BG[0], 0x07120B68);

    // 1: Main Smoked-Glass Translucent Body (x=144..504, y=106..330)
    gKInv_BG[1] = TextDrawCreate(144.0, 106.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[1], 4);
    TextDrawTextSize(gKInv_BG[1], 360.0, 224.0);
    TextDrawColor(gKInv_BG[1], 0x07120B98);

    // 2: Sleek Translucent Header Bar (x=144..504, y=106..122)
    gKInv_BG[2] = TextDrawCreate(144.0, 106.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[2], 4);
    TextDrawTextSize(gKInv_BG[2], 360.0, 16.5);
    TextDrawColor(gKInv_BG[2], 0x0B1D13C4);

    // 3: Electric Cyan Left Vertical Header Strip (HAPPY signature in Kajur Cyan!)
    gKInv_BG[3] = TextDrawCreate(144.0, 106.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[3], 4);
    TextDrawTextSize(gKInv_BG[3], 2.5, 16.5);
    TextDrawColor(gKInv_BG[3], 0x39FF14FF);

    // 4: Header Title
    gKInv_BG[4] = TextDrawCreate(150.5, 109.5, "GREEN LINE  ~g~~h~INVENTORY");
    TextDrawFont(gKInv_BG[4], 2);
    TextDrawLetterSize(gKInv_BG[4], 0.19, 0.88);
    TextDrawAlignment(gKInv_BG[4], 1);
    TextDrawColor(gKInv_BG[4], 0xF8FAFCFF);
    TextDrawSetOutline(gKInv_BG[4], 0);
    TextDrawSetShadow(gKInv_BG[4], 0);
    TextDrawSetProportional(gKInv_BG[4], 1);

    // 5: Vertical Weight Meter Track (x=373, y=135..322.5 — separates Grid & 3D Skin!)
    gKInv_BG[5] = TextDrawCreate(373.0, 135.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[5], 4);
    TextDrawTextSize(gKInv_BG[5], 3.0, KINV_WBAR_MAX_H);
    TextDrawColor(gKInv_BG[5], 0x12261AFF);

    // 6: Right Character Preview Translucent Backdrop (x=380..500, y=126..326)
    gKInv_BG[6] = TextDrawCreate(380.0, 126.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[6], 4);
    TextDrawTextSize(gKInv_BG[6], 120.0, 200.0);
    TextDrawColor(gKInv_BG[6], 0x0E2B1988);

    // 7: Right-Edge Thin Cyan Accent Line (HAPPY right accent bar in Kajur Cyan!)
    gKInv_BG[7] = TextDrawCreate(501.5, 126.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[7], 4);
    TextDrawTextSize(gKInv_BG[7], 2.5, 200.0);
    TextDrawColor(gKInv_BG[7], 0x39FF14CC);

    // 8: Detached Bottom Action Dock Shadow (x=142..506, y=334..363)
    gKInv_BG[8] = TextDrawCreate(142.0, 334.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[8], 4);
    TextDrawTextSize(gKInv_BG[8], 364.0, 29.0);
    TextDrawColor(gKInv_BG[8], 0x07120B68);

    // 9: Detached Bottom Action Dock Smoked Glass Bar (x=144..504, y=336..361)
    gKInv_BG[9] = TextDrawCreate(144.0, 336.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[9], 4);
    TextDrawTextSize(gKInv_BG[9], 360.0, 25.0);
    TextDrawColor(gKInv_BG[9], 0x07120BA4);

    // 10: Top Electric Cyan Hairline on Action Dock
    gKInv_BG[10] = TextDrawCreate(144.0, 336.0, "LD_SPAC:white");
    TextDrawFont(gKInv_BG[10], 4);
    TextDrawTextSize(gKInv_BG[10], 360.0, 1.5);
    TextDrawColor(gKInv_BG[10], 0x39FF14CC);

    // --- 5 Rounded Pill Button Backdrops (y=342.5, height 12.5) ---
    KInv_CreatePillBg(0, 155.0, 342.5, 38.0, 0x16A34AE8); // USE (Emerald)
    KInv_CreatePillBg(1, 205.0, 342.5, 48.0, 0x16B81AE8); // AMOUNT (Kajur Cyan)
    KInv_CreatePillBg(2, 265.0, 342.5, 38.0, 0x22E617E8); // GIVE (Royal Blue)
    KInv_CreatePillBg(3, 315.0, 342.5, 38.0, 0xDC2626E8); // DROP (Crimson)
    KInv_CreatePillBg(4, 460.0, 342.5, 36.0, 0xEF4444E8); // CLOSE (Red)

    // --- Clickable Pill Labels (Alignment 2 -> TextSize(height, width)) ---
    gKInv_BtnUse = TextDrawCreate(174.0, 344.2, "USE");
    TextDrawFont(gKInv_BtnUse, 2);
    TextDrawLetterSize(gKInv_BtnUse, 0.165, 0.80);
    TextDrawTextSize(gKInv_BtnUse, 14.0, 42.0);
    TextDrawAlignment(gKInv_BtnUse, 2);
    TextDrawColor(gKInv_BtnUse, 0xF8FAFCFF);
    TextDrawSetOutline(gKInv_BtnUse, 0);
    TextDrawSetShadow(gKInv_BtnUse, 0);
    TextDrawSetProportional(gKInv_BtnUse, 1);
    TextDrawSetSelectable(gKInv_BtnUse, 1);

    gKInv_BtnGive = TextDrawCreate(284.0, 344.2, "GIVE");
    TextDrawFont(gKInv_BtnGive, 2);
    TextDrawLetterSize(gKInv_BtnGive, 0.165, 0.80);
    TextDrawTextSize(gKInv_BtnGive, 14.0, 42.0);
    TextDrawAlignment(gKInv_BtnGive, 2);
    TextDrawColor(gKInv_BtnGive, 0xF8FAFCFF);
    TextDrawSetOutline(gKInv_BtnGive, 0);
    TextDrawSetShadow(gKInv_BtnGive, 0);
    TextDrawSetProportional(gKInv_BtnGive, 1);
    TextDrawSetSelectable(gKInv_BtnGive, 1);

    gKInv_BtnDrop = TextDrawCreate(334.0, 344.2, "DROP");
    TextDrawFont(gKInv_BtnDrop, 2);
    TextDrawLetterSize(gKInv_BtnDrop, 0.165, 0.80);
    TextDrawTextSize(gKInv_BtnDrop, 14.0, 42.0);
    TextDrawAlignment(gKInv_BtnDrop, 2);
    TextDrawColor(gKInv_BtnDrop, 0xF8FAFCFF);
    TextDrawSetOutline(gKInv_BtnDrop, 0);
    TextDrawSetShadow(gKInv_BtnDrop, 0);
    TextDrawSetProportional(gKInv_BtnDrop, 1);
    TextDrawSetSelectable(gKInv_BtnDrop, 1);

    gKInv_BtnPrev = TextDrawCreate(427.0, 344.0, "<");
    TextDrawFont(gKInv_BtnPrev, 2);
    TextDrawLetterSize(gKInv_BtnPrev, 0.20, 0.88);
    TextDrawTextSize(gKInv_BtnPrev, 13.0, 14.0);
    TextDrawAlignment(gKInv_BtnPrev, 2);
    TextDrawColor(gKInv_BtnPrev, 0xE2E8F0FF);
    TextDrawUseBox(gKInv_BtnPrev, 1);
    TextDrawBoxColor(gKInv_BtnPrev, 0x12261AE8);
    TextDrawSetOutline(gKInv_BtnPrev, 0);
    TextDrawSetShadow(gKInv_BtnPrev, 0);
    TextDrawSetProportional(gKInv_BtnPrev, 1);
    TextDrawSetSelectable(gKInv_BtnPrev, 1);

    gKInv_BtnNext = TextDrawCreate(443.0, 344.0, ">");
    TextDrawFont(gKInv_BtnNext, 2);
    TextDrawLetterSize(gKInv_BtnNext, 0.20, 0.88);
    TextDrawTextSize(gKInv_BtnNext, 13.0, 14.0);
    TextDrawAlignment(gKInv_BtnNext, 2);
    TextDrawColor(gKInv_BtnNext, 0xE2E8F0FF);
    TextDrawUseBox(gKInv_BtnNext, 1);
    TextDrawBoxColor(gKInv_BtnNext, 0x12261AE8);
    TextDrawSetOutline(gKInv_BtnNext, 0);
    TextDrawSetShadow(gKInv_BtnNext, 0);
    TextDrawSetProportional(gKInv_BtnNext, 1);
    TextDrawSetSelectable(gKInv_BtnNext, 1);

    gKInv_BtnClose = TextDrawCreate(478.0, 344.2, "CLOSE");
    TextDrawFont(gKInv_BtnClose, 2);
    TextDrawLetterSize(gKInv_BtnClose, 0.165, 0.80);
    TextDrawTextSize(gKInv_BtnClose, 14.0, 40.0);
    TextDrawAlignment(gKInv_BtnClose, 2);
    TextDrawColor(gKInv_BtnClose, 0xF8FAFCFF);
    TextDrawSetOutline(gKInv_BtnClose, 0);
    TextDrawSetShadow(gKInv_BtnClose, 0);
    TextDrawSetProportional(gKInv_BtnClose, 1);
    TextDrawSetSelectable(gKInv_BtnClose, 1);

    gKInv_GlobalCreated = true;
    return 1;
}

// ========================= CLOSE & POPULATE =========================

stock KajurInv_Close(playerid, bool:cancelSelect = true)
{
    if (!gKInv_Open[playerid])
        return 0;

    for (new i = 0; i < sizeof(gKInv_BG); i++) TextDrawHideForPlayer(playerid, gKInv_BG[i]);
    for (new p = 0; p < sizeof(gKInv_PillDecor); p++) TextDrawHideForPlayer(playerid, gKInv_PillDecor[p]);
    TextDrawHideForPlayer(playerid, gKInv_BtnUse);
    TextDrawHideForPlayer(playerid, gKInv_BtnGive);
    TextDrawHideForPlayer(playerid, gKInv_BtnDrop);
    TextDrawHideForPlayer(playerid, gKInv_BtnPrev);
    TextDrawHideForPlayer(playerid, gKInv_BtnNext);
    TextDrawHideForPlayer(playerid, gKInv_BtnClose);

    for (new s = 0; s < KINV_SLOTS_PAGE; s++) {
        if (gKInv_SlotModel[playerid][s] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_SlotModel[playerid][s]); gKInv_SlotModel[playerid][s] = PlayerText:INVALID_TEXT_DRAW; }
        if (gKInv_SlotQty[playerid][s] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_SlotQty[playerid][s]); gKInv_SlotQty[playerid][s] = PlayerText:INVALID_TEXT_DRAW; }
        if (gKInv_SlotName[playerid][s] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_SlotName[playerid][s]); gKInv_SlotName[playerid][s] = PlayerText:INVALID_TEXT_DRAW; }
    }
    if (gKInv_HeaderInfo[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_HeaderInfo[playerid]); gKInv_HeaderInfo[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKInv_WeightText[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_WeightText[playerid]); gKInv_WeightText[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKInv_WeightBar[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_WeightBar[playerid]); gKInv_WeightBar[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKInv_SkinPreview[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_SkinPreview[playerid]); gKInv_SkinPreview[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKInv_CharName[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_CharName[playerid]); gKInv_CharName[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKInv_DetailText[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_DetailText[playerid]); gKInv_DetailText[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKInv_BtnAmt[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKInv_BtnAmt[playerid]); gKInv_BtnAmt[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    gKInv_Open[playerid] = false;
    g_KajurInvOpen[playerid] = false;
    gKInv_SelectedSlot[playerid] = -1;
    gKInv_PresetAmt[playerid] = 0;

    if (cancelSelect)
        CancelSelectTextDraw(playerid);

    KajurHUD_SyncVisibility(playerid);
    return 1;
}

static KajurInv_ShortMoney(val, out[], len)
{
    if (val >= 1000000) format(out, len, "$%.1fM", float(val) / 1000000.0);
    else if (val >= 10000) format(out, len, "$%dk", val / 1000);
    else format(out, len, "$%d", val);
    return 1;
}

static KajurInv_PopulatePage(playerid)
{
    // Build display list: slot 0 = Live Synced Cash, followed by real inventory items
    new allIdx[MAX_INVENTORY + 1], totalDisplay = 0, realSlots = 0;

    allIdx[totalDisplay++] = KINV_SLOT_CASH;
    for (new i = 0; i < MAX_INVENTORY; i++) {
        if (InventoryData[playerid][i][invExists]) {
            allIdx[totalDisplay++] = i;
            realSlots++;
        }
    }

    new totalPages = (totalDisplay == 0) ? 1 : ((totalDisplay + KINV_SLOTS_PAGE - 1) / KINV_SLOTS_PAGE);
    if (gKInv_Page[playerid] < 0) gKInv_Page[playerid] = 0;
    if (gKInv_Page[playerid] >= totalPages) gKInv_Page[playerid] = totalPages - 1;

    new maxSlots = Inventory_GetMaxSlots(playerid);
    new Float:curWeight = Inventory_GetTotalWeight(playerid);
    new Float:maxWeight = Inventory_GetMaxWeight(playerid);
    new vipTier = Inventory_GetVipTier(playerid);

    if (vipTier > 0) {
        PlayerTextDrawSetString(playerid, gKInv_HeaderInfo[playerid], sprintf("~y~VIP%d  ~w~SLOT %d/%d - HAL %d/%d", vipTier, realSlots, maxSlots, gKInv_Page[playerid] + 1, totalPages));
    } else {
        PlayerTextDrawSetString(playerid, gKInv_HeaderInfo[playerid], sprintf("SLOT %d/%d - HAL %d/%d - /tas", realSlots, maxSlots, gKInv_Page[playerid] + 1, totalPages));
    }
    PlayerTextDrawShow(playerid, gKInv_HeaderInfo[playerid]);

    PlayerTextDrawSetString(playerid, gKInv_WeightText[playerid], sprintf("~g~~h~BERAT TAS: ~w~%.1f / %.0f.0 KG", curWeight, maxWeight));
    PlayerTextDrawShow(playerid, gKInv_WeightText[playerid]);

    // Update Center Vertical Weight Progress Divider (HAPPY style!)
    new Float:wRatio = (maxWeight > 0.0) ? (curWeight / maxWeight) : 0.0;
    if (wRatio > 1.0) wRatio = 1.0;
    new Float:wBarH = KINV_WBAR_MAX_H * wRatio;
    if (wBarH < 3.0 && curWeight > 0.0) wBarH = 3.0;
    if (curWeight <= 0.0) wBarH = 1.0;

    new wBarCol = 0x39FF14FF; // Kajur Electric Cyan default
    if (wRatio >= 0.90) wBarCol = 0xEF4444FF;
    else if (wRatio >= 0.70) wBarCol = 0xF59E0BFF;
    else if (wRatio >= 0.35) wBarCol = 0x22C55EFF;

    PlayerTextDrawTextSize(playerid, gKInv_WeightBar[playerid], 3.0, wBarH);
    PlayerTextDrawColor(playerid, gKInv_WeightBar[playerid], wBarCol);
    PlayerTextDrawShow(playerid, gKInv_WeightBar[playerid]);

    // Update Quick AMOUNT Pill Button
    if (gKInv_PresetAmt[playerid] > 0) {
        PlayerTextDrawSetString(playerid, gKInv_BtnAmt[playerid], sprintf("~y~AMT:%d", gKInv_PresetAmt[playerid]));
    } else {
        PlayerTextDrawSetString(playerid, gKInv_BtnAmt[playerid], "AMOUNT");
    }
    PlayerTextDrawShow(playerid, gKInv_BtnAmt[playerid]);

    // Populate 5x4 = 20-Slot 3D Grid
    new start = gKInv_Page[playerid] * KINV_SLOTS_PAGE;
    for (new s = 0; s < KINV_SLOTS_PAGE; s++) {
        new pos = start + s;
        new bool:isSel = (gKInv_SelectedSlot[playerid] == s);

        if (pos < totalDisplay) {
            new idx = allIdx[pos];
            gKInv_MapIndex[playerid][s] = idx;

            if (idx == KINV_SLOT_CASH) {
                new mShort[16];
                KajurInv_ShortMoney(GetMoney(playerid), mShort, sizeof(mShort));

                PlayerTextDrawSetPreviewModel(playerid, gKInv_SlotModel[playerid][s], 1212);
                PlayerTextDrawColor(playerid, gKInv_SlotModel[playerid][s], 0xFFFFFFFF);
                PlayerTextDrawBackgroundColor(playerid, gKInv_SlotModel[playerid][s], isSel ? 0x16A34A88 : 0x064E3BA8);
                PlayerTextDrawSetSelectable(playerid, gKInv_SlotModel[playerid][s], 1);
                PlayerTextDrawShow(playerid, gKInv_SlotModel[playerid][s]);

                PlayerTextDrawSetString(playerid, gKInv_SlotQty[playerid][s], sprintf("~g~%s", mShort));
                PlayerTextDrawShow(playerid, gKInv_SlotQty[playerid][s]);

                PlayerTextDrawSetString(playerid, gKInv_SlotName[playerid][s], "Cash");
                PlayerTextDrawShow(playerid, gKInv_SlotName[playerid][s]);
            } else {
                new model = InventoryData[playerid][idx][invModel];
                if (model <= 0) model = 1279;

                new name[32], shortName[12];
                strunpack(name, InventoryData[playerid][idx][invItem]);
                strmid(shortName, name, 0, 9);
                new bool:isDirty = !strcmp(name, "Dirty Money", true);
                new qty = InventoryData[playerid][idx][invQuantity];
                new Float:totW = Inventory_GetItemWeight(name) * float(qty);

                PlayerTextDrawSetPreviewModel(playerid, gKInv_SlotModel[playerid][s], model);
                PlayerTextDrawColor(playerid, gKInv_SlotModel[playerid][s], isDirty ? 0xFF3838FF : 0xFFFFFFFF);
                PlayerTextDrawBackgroundColor(playerid, gKInv_SlotModel[playerid][s], isSel ? 0x39FF1466 : (isDirty ? 0x450A0AA8 : 0x12261AA8));
                PlayerTextDrawSetSelectable(playerid, gKInv_SlotModel[playerid][s], 1);
                PlayerTextDrawShow(playerid, gKInv_SlotModel[playerid][s]);

                if (isDirty) {
                    new dShort[16];
                    KajurInv_ShortMoney(qty, dShort, sizeof(dShort));
                    PlayerTextDrawSetString(playerid, gKInv_SlotQty[playerid][s], sprintf("~r~%s", dShort));
                    PlayerTextDrawSetString(playerid, gKInv_SlotName[playerid][s], "Uang Merah");
                } else {
                    PlayerTextDrawSetString(playerid, gKInv_SlotQty[playerid][s], sprintf("%dx ~w~(%.1f)", qty, totW));
                    PlayerTextDrawSetString(playerid, gKInv_SlotName[playerid][s], shortName);
                }
                PlayerTextDrawShow(playerid, gKInv_SlotQty[playerid][s]);
                PlayerTextDrawShow(playerid, gKInv_SlotName[playerid][s]);
            }
        } else {
            gKInv_MapIndex[playerid][s] = -1;
            PlayerTextDrawSetPreviewModel(playerid, gKInv_SlotModel[playerid][s], 19300);
            PlayerTextDrawColor(playerid, gKInv_SlotModel[playerid][s], 0xFFFFFFFF);
            PlayerTextDrawBackgroundColor(playerid, gKInv_SlotModel[playerid][s], 0x0E2B1958);
            PlayerTextDrawSetSelectable(playerid, gKInv_SlotModel[playerid][s], 0);
            PlayerTextDrawShow(playerid, gKInv_SlotModel[playerid][s]);

            PlayerTextDrawHide(playerid, gKInv_SlotQty[playerid][s]);
            PlayerTextDrawHide(playerid, gKInv_SlotName[playerid][s]);
        }
    }

    // Update Right 3D Character Skin Panel + Selected Item Detail Footer
    PlayerTextDrawSetPreviewModel(playerid, gKInv_SkinPreview[playerid], GetPlayerSkin(playerid));
    PlayerTextDrawShow(playerid, gKInv_SkinPreview[playerid]);

    PlayerTextDrawSetString(playerid, gKInv_CharName[playerid], ReturnName(playerid, 0));
    PlayerTextDrawShow(playerid, gKInv_CharName[playerid]);

    new sel = gKInv_SelectedSlot[playerid];
    if (sel >= 0 && sel < KINV_SLOTS_PAGE && gKInv_MapIndex[playerid][sel] != -1) {
        new idx = gKInv_MapIndex[playerid][sel];
        if (idx == KINV_SLOT_CASH) {
            PlayerTextDrawSetString(playerid, gKInv_DetailText[playerid],
                sprintf("~g~~h~ID: %d  ~w~-  ~g~Cash~n~~g~%s ~w~(No Drop)", playerid, FormatNumber(GetMoney(playerid))));
        } else {
            new name[48];
            strunpack(name, InventoryData[playerid][idx][invItem]);
            new qty = InventoryData[playerid][idx][invQuantity];
            new Float:totW = Inventory_GetItemWeight(name) * float(qty);
            if (!strcmp(name, "Dirty Money", true)) {
                PlayerTextDrawSetString(playerid, gKInv_DetailText[playerid],
                    sprintf("~g~~h~ID: %d  ~w~-  ~r~Dirty Money~n~~r~%s ~w~(%.1f kg)", playerid, FormatNumber(qty), totW));
            } else {
                PlayerTextDrawSetString(playerid, gKInv_DetailText[playerid],
                    sprintf("~g~~h~ID: %d  ~w~-  ~y~%s~n~~w~Qty: ~y~%dx ~w~(%.2f kg)", playerid, name, qty, totW));
            }
        }
    } else {
        PlayerTextDrawSetString(playerid, gKInv_DetailText[playerid],
            sprintf("~g~~h~ID: %d~n~~w~Klik item di kiri", playerid));
    }
    PlayerTextDrawShow(playerid, gKInv_DetailText[playerid]);
    return 1;
}

stock KajurInv_Open(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || PlayerData[playerid][pCuffed])
        return 0;

    if (!gKInv_GlobalCreated) KInv_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 0);
    CallLocalFunction("KajurVehStor_Close", "dd", playerid, 0);
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);
    if (gKInv_Open[playerid]) KajurInv_Close(playerid, false);

    // Hide HUD & Speedometer cleanly before showing Inventory
    g_KajurInvOpen[playerid] = true;
    KajurHUD_SyncVisibility(playerid);

    // 1. Header right status (VIP / Slot / Page)
    gKInv_HeaderInfo[playerid] = CreatePlayerTextDraw(playerid, 498.0, 110.5, "SLOT 0/12");
    PlayerTextDrawFont(playerid, gKInv_HeaderInfo[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKInv_HeaderInfo[playerid], 0.145, 0.72);
    PlayerTextDrawAlignment(playerid, gKInv_HeaderInfo[playerid], 3);
    PlayerTextDrawColor(playerid, gKInv_HeaderInfo[playerid], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKInv_HeaderInfo[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKInv_HeaderInfo[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKInv_HeaderInfo[playerid], 1);

    // 2. Weight readout above 5x4 grid (HAPPY style!)
    gKInv_WeightText[playerid] = CreatePlayerTextDraw(playerid, 149.0, 125.0, "0.0 / 25.0 KG");
    PlayerTextDrawFont(playerid, gKInv_WeightText[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKInv_WeightText[playerid], 0.130, 0.68);
    PlayerTextDrawAlignment(playerid, gKInv_WeightText[playerid], 1);
    PlayerTextDrawColor(playerid, gKInv_WeightText[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gKInv_WeightText[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKInv_WeightText[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKInv_WeightText[playerid], 1);

    // 3. Center Vertical Weight Fill Bar
    gKInv_WeightBar[playerid] = CreatePlayerTextDraw(playerid, 373.0, 135.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKInv_WeightBar[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKInv_WeightBar[playerid], 3.0, 2.0);
    PlayerTextDrawColor(playerid, gKInv_WeightBar[playerid], 0x39FF14FF);

    // 4. 5 columns x 4 rows = 20 Clickable 3D Item Tiles (x=148..368, y=135..322.5)
    for (new s = 0; s < KINV_SLOTS_PAGE; s++) {
        new col = s % 5;
        new row = s / 5;
        new Float:sx = 148.0 + (float(col) * 44.5);
        new Float:sy = 135.0 + (float(row) * 47.5);

        gKInv_SlotModel[playerid][s] = CreatePlayerTextDraw(playerid, sx, sy, "_");
        PlayerTextDrawFont(playerid, gKInv_SlotModel[playerid][s], 5);
        PlayerTextDrawTextSize(playerid, gKInv_SlotModel[playerid][s], 42.0, 45.0);
        PlayerTextDrawColor(playerid, gKInv_SlotModel[playerid][s], 0xFFFFFFFF);
        PlayerTextDrawBackgroundColor(playerid, gKInv_SlotModel[playerid][s], 0x12261AE6);
        PlayerTextDrawSetPreviewRot(playerid, gKInv_SlotModel[playerid][s], -15.0, 0.0, -24.0, 1.0);
        PlayerTextDrawSetSelectable(playerid, gKInv_SlotModel[playerid][s], 1);

        // Top-left Qty & Weight label (HAPPY signature!)
        gKInv_SlotQty[playerid][s] = CreatePlayerTextDraw(playerid, sx + 2.0, sy + 1.5, "_");
        PlayerTextDrawFont(playerid, gKInv_SlotQty[playerid][s], 1);
        PlayerTextDrawLetterSize(playerid, gKInv_SlotQty[playerid][s], 0.105, 0.56);
        PlayerTextDrawAlignment(playerid, gKInv_SlotQty[playerid][s], 1);
        PlayerTextDrawColor(playerid, gKInv_SlotQty[playerid][s], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKInv_SlotQty[playerid][s], 0);
        PlayerTextDrawSetShadow(playerid, gKInv_SlotQty[playerid][s], 0);
        PlayerTextDrawSetProportional(playerid, gKInv_SlotQty[playerid][s], 1);

        // Bottom centered Item Name inside tile (HAPPY signature!)
        gKInv_SlotName[playerid][s] = CreatePlayerTextDraw(playerid, sx + 21.0, sy + 36.5, "_");
        PlayerTextDrawFont(playerid, gKInv_SlotName[playerid][s], 1);
        PlayerTextDrawLetterSize(playerid, gKInv_SlotName[playerid][s], 0.112, 0.58);
        PlayerTextDrawAlignment(playerid, gKInv_SlotName[playerid][s], 2);
        PlayerTextDrawColor(playerid, gKInv_SlotName[playerid][s], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gKInv_SlotName[playerid][s], 0);
        PlayerTextDrawSetShadow(playerid, gKInv_SlotName[playerid][s], 0);
        PlayerTextDrawSetProportional(playerid, gKInv_SlotName[playerid][s], 1);
    }

    // 5. Right Panel: Character Name (top) + Full 3D Character Skin (center) + ID/Item Detail (bottom)
    gKInv_CharName[playerid] = CreatePlayerTextDraw(playerid, 440.0, 129.0, "_");
    PlayerTextDrawFont(playerid, gKInv_CharName[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKInv_CharName[playerid], 0.165, 0.80);
    PlayerTextDrawAlignment(playerid, gKInv_CharName[playerid], 2);
    PlayerTextDrawColor(playerid, gKInv_CharName[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKInv_CharName[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKInv_CharName[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKInv_CharName[playerid], 1);

    gKInv_SkinPreview[playerid] = CreatePlayerTextDraw(playerid, 375.0, 138.0, "_");
    PlayerTextDrawFont(playerid, gKInv_SkinPreview[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKInv_SkinPreview[playerid], 130.0, 152.0);
    PlayerTextDrawColor(playerid, gKInv_SkinPreview[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKInv_SkinPreview[playerid], 0x00000000);
    PlayerTextDrawSetPreviewModel(playerid, gKInv_SkinPreview[playerid], GetPlayerSkin(playerid));
    PlayerTextDrawSetPreviewRot(playerid, gKInv_SkinPreview[playerid], 0.0, 0.0, -24.0, 1.0);

    gKInv_DetailText[playerid] = CreatePlayerTextDraw(playerid, 440.0, 298.0, "_");
    PlayerTextDrawFont(playerid, gKInv_DetailText[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKInv_DetailText[playerid], 0.145, 0.72);
    PlayerTextDrawAlignment(playerid, gKInv_DetailText[playerid], 2);
    PlayerTextDrawColor(playerid, gKInv_DetailText[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKInv_DetailText[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKInv_DetailText[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKInv_DetailText[playerid], 1);

    // 6. Clickable Dynamic AMOUNT Pill TextDraw (x=229, y=344.2)
    gKInv_BtnAmt[playerid] = CreatePlayerTextDraw(playerid, 229.0, 344.2, "AMOUNT");
    PlayerTextDrawFont(playerid, gKInv_BtnAmt[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKInv_BtnAmt[playerid], 0.160, 0.80);
    PlayerTextDrawTextSize(playerid, gKInv_BtnAmt[playerid], 14.0, 52.0);
    PlayerTextDrawAlignment(playerid, gKInv_BtnAmt[playerid], 2);
    PlayerTextDrawColor(playerid, gKInv_BtnAmt[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKInv_BtnAmt[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKInv_BtnAmt[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKInv_BtnAmt[playerid], 1);
    PlayerTextDrawSetSelectable(playerid, gKInv_BtnAmt[playerid], 1);

    // Show global frame, rounded pill dock & buttons
    for (new i = 0; i < sizeof(gKInv_BG); i++) TextDrawShowForPlayer(playerid, gKInv_BG[i]);
    for (new p = 0; p < sizeof(gKInv_PillDecor); p++) TextDrawShowForPlayer(playerid, gKInv_PillDecor[p]);
    TextDrawShowForPlayer(playerid, gKInv_BtnUse);
    TextDrawShowForPlayer(playerid, gKInv_BtnGive);
    TextDrawShowForPlayer(playerid, gKInv_BtnDrop);
    TextDrawShowForPlayer(playerid, gKInv_BtnPrev);
    TextDrawShowForPlayer(playerid, gKInv_BtnNext);
    TextDrawShowForPlayer(playerid, gKInv_BtnClose);

    gKInv_Open[playerid] = true;
    gKInv_OpenTick[playerid] = GetTickCount();
    gKInv_Page[playerid] = 0;
    gKInv_SelectedSlot[playerid] = 0;
    gKInv_PresetAmt[playerid] = 0;

    KajurInv_PopulatePage(playerid);
    SelectTextDraw(playerid, 0x39FF14FF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= QUICK AMOUNT PRESET DIALOG =========================

Dialog:KInvSetAmount(playerid, response, listitem, inputtext[])
{
    if (response) {
        if (isnull(inputtext) || !IsNumeric(inputtext)) {
            ShowKajurToast(playerid, TOAST_ERROR, "INPUT INVALID", "Masukkan angka murni (0 untuk reset).", 3000);
        } else {
            new amt = strval(inputtext);
            if (amt < 0) amt = 0;
            if (amt > 500000) amt = 500000;
            gKInv_PresetAmt[playerid] = amt;
            if (amt > 0) {
                ShowKajurToast(playerid, TOAST_INFO, "AMOUNT DIATUR", sprintf("Jumlah cepat diatur ke %d (berlaku untuk Drop/Give).", amt), 3000);
            } else {
                ShowKajurToast(playerid, TOAST_INFO, "AMOUNT RESET", "Jumlah cepat direset ke mode tanya otomatis.", 2800);
            }
        }
    }

    if (gKInv_Open[playerid]) {
        KajurInv_PopulatePage(playerid);
        SelectTextDraw(playerid, 0x39FF14FF);
    }
    return 1;
}

// ========================= CASH GIFT & WALLET DIALOGS =========================

static KajurInv_ShowWalletInfo(playerid)
{
    new dirty = Inventory_Count(playerid, "Dirty Money");
    new info[384];
    format(info, sizeof(info),
        ""YELLOW"Uang Tunai (Cash):\t"GREEN"%s\n\
        "YELLOW"Saldo Bank:\t"CYAN"%s\n\
        "YELLOW"Uang Kotor (Dirty Money):\t"RED"%s\n\n\
        "WHITE"Catatan:\n\
        - Uang Tunai bisa diberikan ke warga sekitar melalui tombol "CYAN"GIVE"WHITE".\n\
        - Uang Tunai "RED"tidak dapat di-drop"WHITE" ke tanah demi keamanan.",
        FormatNumber(GetMoney(playerid)),
        FormatNumber(PlayerData[playerid][pBankMoney]),
        FormatNumber(dirty)
    );
    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "Dompet - Cash (Uang Tunai)", info, "Tutup", "");
    return 1;
}

static KajurInv_PromptGiveCash(playerid)
{
    if (GetMoney(playerid) < 1) {
        ShowKajurToast(playerid, TOAST_ERROR, "UANG KOSONG", "Kamu tidak memiliki uang tunai untuk diberikan.", 3000);
        return SendErrorMessage(playerid, "Kamu tidak memiliki uang tunai ($0).");
    }

    Dialog_Show(playerid, KInvGiveCashTarget, DIALOG_STYLE_INPUT, "Give Cash (Uang Tunai)",
        ""WHITE"Saldo Cash kamu: "GREEN"%s\n\n"WHITE"Masukkan "YELLOW"ID atau Nama Player"WHITE" di sekitarmu yang ingin diberi uang:",
        "Lanjut", "Batal", FormatNumber(GetMoney(playerid)));
    return 1;
}

forward KajurInv_OpenCashDialog(playerid);
public KajurInv_OpenCashDialog(playerid)
{
    Dialog_Show(playerid, KInvCashMenu, DIALOG_STYLE_LIST, "Cash (Uang Tunai)",
        ""GREEN"Info Dompet (Cash / Bank / Dirty Money)\n"CYAN"Give Cash ke Player Sekitar\n"RED"Drop (Tidak Bisa Di-Drop)",
        "Pilih", "Tutup");
    return 1;
}

Dialog:KInvCashMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    switch (listitem) {
        case 0: KajurInv_ShowWalletInfo(playerid);
        case 1: KajurInv_PromptGiveCash(playerid);
        case 2: {
            ShowKajurToast(playerid, TOAST_ERROR, "TIDAK BISA DI-DROP", "Uang tunai (Cash) tidak dapat di-drop ke tanah!", 3500);
            SendErrorMessage(playerid, "Uang tunai (Cash) tidak bisa di-drop! Gunakan opsi Give untuk memberikannya ke player lain.");
        }
    }
    return 1;
}

Dialog:KInvGiveCashTarget(playerid, response, listitem, inputtext[])
{
    if (!response)
        return 1;

    new targetid;
    if (sscanf(inputtext, "u", targetid))
        return Dialog_Show(playerid, KInvGiveCashTarget, DIALOG_STYLE_INPUT, "Give Cash (Uang Tunai)",
            ""RED"Error: Input tidak valid!\n\n"WHITE"Masukkan "YELLOW"ID atau Nama Player"WHITE" di sekitarmu:", "Lanjut", "Batal");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !SQL_IsCharacterLogged(targetid))
        return Dialog_Show(playerid, KInvGiveCashTarget, DIALOG_STYLE_INPUT, "Give Cash (Uang Tunai)",
            ""RED"Error: Player tidak ditemukan atau belum login!\n\n"WHITE"Masukkan "YELLOW"ID atau Nama Player"WHITE" yang valid:", "Lanjut", "Batal");

    if (targetid == playerid)
        return Dialog_Show(playerid, KInvGiveCashTarget, DIALOG_STYLE_INPUT, "Give Cash (Uang Tunai)",
            ""RED"Error: Tidak bisa memberi uang ke diri sendiri!\n\n"WHITE"Masukkan "YELLOW"ID atau Nama Player"WHITE" lain:", "Lanjut", "Batal");

    if (!IsPlayerNearPlayer(playerid, targetid, 6.0))
        return Dialog_Show(playerid, KInvGiveCashTarget, DIALOG_STYLE_INPUT, "Give Cash (Uang Tunai)",
            ""RED"Error: Player terlalu jauh (harus dalam jarak 6 meter)!\n\n"WHITE"Masukkan "YELLOW"ID atau Nama Player"WHITE" di dekatmu:", "Lanjut", "Batal");

    gKInv_CashTarget[playerid] = targetid;
    Dialog_Show(playerid, KInvGiveCashAmount, DIALOG_STYLE_INPUT, "Give Cash - Nominal",
        ""WHITE"Penerima: "YELLOW"%s\n"WHITE"Saldo Cash kamu: "GREEN"%s\n\n"WHITE"Masukkan jumlah uang yang ingin kamu berikan:",
        "Berikan", "Batal", ReturnName(targetid, 0), FormatNumber(GetMoney(playerid)));
    return 1;
}

Dialog:KInvGiveCashAmount(playerid, response, listitem, inputtext[])
{
    new targetid = gKInv_CashTarget[playerid];
    gKInv_CashTarget[playerid] = INVALID_PLAYER_ID;

    if (!response)
        return 1;

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !SQL_IsCharacterLogged(targetid) || !IsPlayerNearPlayer(playerid, targetid, 6.0))
        return SendErrorMessage(playerid, "Player tujuan sudah pergi atau terlalu jauh.");
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || !SQL_IsCharacterLogged(playerid))
        return SendErrorMessage(playerid, "Kamu tidak bisa memberikan uang dalam kondisi saat ini.");
    if (isnull(inputtext) || !IsNumeric(inputtext))
        return SendErrorMessage(playerid, "Masukkan nominal angka murni.");

    new amount = strval(inputtext);
    if (amount < 1 || amount > GetMoney(playerid))
        return SendErrorMessage(playerid, "Nominal tidak valid atau uang tunai kamu tidak mencukupi (Cash: %s).", FormatNumber(GetMoney(playerid)));
    if (amount > (2147483647 - GetMoney(targetid)))
        return SendErrorMessage(playerid, "Nominal melebihi batas uang tunai maksimal penerima.");

    GiveMoney(playerid, -amount);
    GiveMoney(targetid, amount);
    SQL_SaveCharacter(playerid);
    SQL_SaveCharacter(targetid);

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    PlayerPlaySound(targetid, 1057, 0.0, 0.0, 0.0);

    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s mengambil sejumlah uang tunai dari dompet dan memberikannya kepada %s.", ReturnName(playerid, 0, 1), ReturnName(targetid, 0, 1));
    SendServerMessage(playerid, "Kamu memberikan uang tunai "GREEN"%s "WHITE"kepada "YELLOW"%s"WHITE".", FormatNumber(amount), ReturnName(targetid, 0));
    SendServerMessage(targetid, "Kamu menerima uang tunai "GREEN"%s "WHITE"dari "YELLOW"%s"WHITE".", FormatNumber(amount), ReturnName(playerid, 0));

    ShowKajurToast(playerid, TOAST_SUCCESS, "GIVE CASH", sprintf("Berikan %s ke %s.", FormatNumber(amount), ReturnName(targetid, 0)), 3500);
    ShowKajurToast(targetid, TOAST_SUCCESS, "TERIMA CASH", sprintf("Terima %s dari %s.", FormatNumber(amount), ReturnName(playerid, 0)), 3500);

    Log_Write("logs/give_log.txt", "[%s] %s (%s) gave Cash %s to %s (%s) via Inventory.", ReturnDate(), ReturnName(playerid, 0), AccountData[playerid][pIP], FormatNumber(amount), ReturnName(targetid, 0), AccountData[targetid][pIP]);
    return 1;
}

// ========================= HOOKS & CLICK HANDLERS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KInv_CreateGlobal();
    print("[Green Line Module] Modern 5x4 Inventory + 3D Character Skin + Rounded Pill Dock loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKInv_Open[playerid] = false;
    g_KajurInvOpen[playerid] = false;
    gKInv_UseModern[playerid] = true;
    gKInv_Page[playerid] = 0;
    gKInv_SelectedSlot[playerid] = -1;
    gKInv_PresetAmt[playerid] = 0;
    gKInv_CashTarget[playerid] = INVALID_PLAYER_ID;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKInv_Open[playerid]) KajurInv_Close(playerid, false);
    gKInv_CashTarget[playerid] = INVALID_PLAYER_ID;
    return 1;
}

forward KajurInv_OnClickTD(playerid, Text:clickedid);
public KajurInv_OnClickTD(playerid, Text:clickedid)
{
    if (!gKInv_Open[playerid])
        return 0;
    if (Dialog_Opened(playerid))
        return 1;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        // Ignore stale CancelSelectTextDraw bounce packets from a previous TextDraw UI (e.g. Radial Menu)
        if (GetTickCount() - gKInv_OpenTick[playerid] < 350)
            return 1;
        KajurInv_Close(playerid, false);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gKInv_BtnClose) {
        KajurInv_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gKInv_BtnPrev) {
        if (gKInv_Page[playerid] > 0) {
            gKInv_Page[playerid]--;
            gKInv_SelectedSlot[playerid] = 0;
            KajurInv_PopulatePage(playerid);
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        }
        return 1;
    }

    if (clickedid == gKInv_BtnNext) {
        gKInv_Page[playerid]++;
        gKInv_SelectedSlot[playerid] = 0;
        KajurInv_PopulatePage(playerid);
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gKInv_BtnUse || clickedid == gKInv_BtnGive || clickedid == gKInv_BtnDrop) {
        new sel = gKInv_SelectedSlot[playerid];
        if (sel < 0 || sel >= KINV_SLOTS_PAGE || gKInv_MapIndex[playerid][sel] == -1) {
            ShowKajurToast(playerid, TOAST_WARNING, "INVENTORY", "Pilih item terlebih dahulu!", 2500);
            return 1;
        }

        new itemid = gKInv_MapIndex[playerid][sel];

        // Special handling for Synced Cash (Uang Tunai)
        if (itemid == KINV_SLOT_CASH) {
            if (clickedid == gKInv_BtnUse) {
                KajurInv_Close(playerid, true);
                KajurInv_ShowWalletInfo(playerid);
            } else if (clickedid == gKInv_BtnGive) {
                KajurInv_Close(playerid, true);
                KajurInv_PromptGiveCash(playerid);
            } else if (clickedid == gKInv_BtnDrop) {
                PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
                ShowKajurToast(playerid, TOAST_ERROR, "TIDAK BISA DI-DROP", "Uang tunai (Cash) tidak dapat di-drop ke tanah! Pakai tombol GIVE.", 4000);
                SendErrorMessage(playerid, "Uang tunai (Cash) tidak bisa di-drop ke tanah! Gunakan tombol GIVE untuk memberikannya ke player lain.");
            }
            return 1;
        }

        if (!InventoryData[playerid][itemid][invExists]) {
            KajurInv_PopulatePage(playerid);
            return 1;
        }

        new itemName[64];
        strunpack(itemName, InventoryData[playerid][itemid][invItem]);
        PlayerData[playerid][pInventoryItem] = itemid;

        if (clickedid == gKInv_BtnUse) {
            if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured]) return SendErrorMessage(playerid, "Kamu tidak bisa menggunakan item sekarang.");
            new bool:opensPhone = (!strcmp(itemName, "Cellphone", true) || !strcmp(itemName, "GL Tablet", true) || !strcmp(itemName, "Portable Radio", true));
            KajurInv_Close(playerid, !opensPhone);
            CallLocalFunction("OnPlayerUseInvItem", "dds", playerid, itemid, itemName);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        } else if (clickedid == gKInv_BtnGive) {
            if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured]) return SendErrorMessage(playerid, "Kamu tidak bisa memberikan item sekarang.");
            if (!strcmp(itemName, "Kunci Gubuk")) return 1;
            if (!strcmp(itemName, "Mask") && PlayerData[playerid][pMaskOn])
                return SendErrorMessage(playerid, "Lepas terlebih dahulu masker yang anda gunakan.");

            KajurInv_Close(playerid, true);
            Dialog_Show(playerid, GiveItem, DIALOG_STYLE_INPUT, "Give Item", "Please enter the name or the ID of the player:", "Submit", "Cancel");
        } else if (clickedid == gKInv_BtnDrop) {
            if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured]) return SendErrorMessage(playerid, "Kamu tidak bisa membuang item sekarang.");
            for (new i = 0; i < sizeof(g_aInventoryItems); i++) {
                if (!strcmp(g_aInventoryItems[i][e_InventoryItem], itemName, true)) {
                    if (g_aInventoryItems[i][e_InventoryDrop] == false) {
                        ShowKajurToast(playerid, TOAST_ERROR, "TIDAK BISA DI-DROP", sprintf("Item %s tidak dapat di-drop!", itemName), 3500);
                        return SendErrorMessage(playerid, "You can't drop this item (%s).", itemName);
                    }
                }
            }
            if (!strcmp(itemName, "Mask") && PlayerData[playerid][pMaskOn])
                return SendErrorMessage(playerid, "Lepas terlebih dahulu masker yang anda gunakan.");
            if (IsPlayerInAnyVehicle(playerid) || !IsPlayerSpawned(playerid))
                return SendErrorMessage(playerid, "You can't drop items right now.");

            new preset = gKInv_PresetAmt[playerid];
            new curQty = InventoryData[playerid][itemid][invQuantity];

            if (curQty == 1) {
                KajurInv_Close(playerid, true);
                DropPlayerItem(playerid, itemid, 1);
            } else if (preset > 0 && preset <= curQty) {
                // Fast Drop using HAPPY-style AMOUNT preset!
                DropPlayerItem(playerid, itemid, preset);
                gKInv_PresetAmt[playerid] = 0;
                KajurInv_PopulatePage(playerid);
            } else {
                KajurInv_Close(playerid, true);
                Dialog_Show(playerid, DropItem, DIALOG_STYLE_INPUT, "Drop Item", "Item: %s - Quantity: %d\n\nPlease specify how much of this item you wish to drop:", "Drop", "Cancel", itemName, curQty);
            }
        }
        return 1;
    }
    return 0;
}

forward KajurInv_OnClickPlayerTD(playerid, PlayerText:playertextid);
public KajurInv_OnClickPlayerTD(playerid, PlayerText:playertextid)
{
    if (!gKInv_Open[playerid])
        return 0;

    // Quick AMOUNT Pill Button (HAPPY style!)
    if (playertextid == gKInv_BtnAmt[playerid]) {
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        Dialog_Show(playerid, KInvSetAmount, DIALOG_STYLE_INPUT, "Inventory - Set Quick Amount",
            ""WHITE"Masukkan jumlah preset cepat untuk tombol "RED"DROP"WHITE":\n"GREY"(Ketik 0 untuk kembali ke mode tanya otomatis)",
            "Terapkan", "Batal");
        return 1;
    }

    // 5x4 Grid Slot Selection
    for (new s = 0; s < KINV_SLOTS_PAGE; s++) {
        if (playertextid == gKInv_SlotModel[playerid][s] && gKInv_MapIndex[playerid][s] != -1) {
            gKInv_SelectedSlot[playerid] = s;
            KajurInv_PopulatePage(playerid);
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            return 1;
        }
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:invgrid(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pInjured] || !IsPlayerSpawned(playerid) || IsPlayerInEvent(playerid))
        return SendErrorMessage(playerid, "You can't open your inventory right now.");

    KajurInv_Open(playerid);
    return 1;
}

forward KajurInv_TryOpen(playerid);
public KajurInv_TryOpen(playerid)
{
    if (!gKInv_UseModern[playerid])
        return 0;

    KajurInv_Open(playerid);
    return 1;
}

CMD:invclassic(playerid, params[])
{
    gKInv_UseModern[playerid] = !gKInv_UseModern[playerid];
    ShowKajurToast(playerid, TOAST_INFO, "INVENTORY MODE", gKInv_UseModern[playerid] ? "Mode Inventory 3D Grid 5x4 diaktifkan." : "Mode Inventory Klasik (Dialog) diaktifkan.", 3500);
    return 1;
}

CMD:tas(playerid, params[])
{
    new slots = Inventory_Items(playerid);
    new maxSlots = Inventory_GetMaxSlots(playerid);
    new Float:weight = Inventory_GetTotalWeight(playerid);
    new Float:maxWeight = Inventory_GetMaxWeight(playerid);
    new tier = Inventory_GetVipTier(playerid);

    new tierName[32];
    switch (tier) {
        case 1: format(tierName, sizeof(tierName), GREEN"VIP 1 (Basic)");
        case 2: format(tierName, sizeof(tierName), GREEN"VIP 2 (Advanced)");
        case 3: format(tierName, sizeof(tierName), YELLOW"VIP 3 (Professional)");
        case 4: format(tierName, sizeof(tierName), CYAN"VIP 4 (Lifetime)");
        default: format(tierName, sizeof(tierName), WHITE"Warga Biasa (Non-VIP)");
    }

    new body[768];
    format(body, sizeof(body),
        ""YELLOW"Status Tas Kamu:\t%s\n\
        "YELLOW"Slot Terpakai:\t"WHITE"%d / %d slot\n\
        "YELLOW"Berat Tas:\t"WHITE"%.2f / %.1f kg\n\
        "YELLOW"Cash di Dompet:\t"GREEN"%s "GREY"(0.0 kg - No Drop)\n\n\
        "CYAN"=== Daftar Kapasitas Tas VIP ===\n\
        "WHITE"Warga Biasa (Non-VIP):\t12 Slot  |  25.0 kg\n\
        "GREEN"VIP 1 (Basic):\t\t18 Slot  |  40.0 kg\n\
        "GREEN"VIP 2 (Advanced):\t\t22 Slot  |  55.0 kg\n\
        "YELLOW"VIP 3 (Professional):\t27 Slot  |  75.0 kg\n\
        "CYAN"VIP 4 (Lifetime):\t\t32 Slot  |  100.0 kg\n\n\
        "GREY"Tip: Upgrade VIP untuk membawa hasil tambang, panen, dan barang lebih banyak!",
        tierName, slots, maxSlots, weight, maxWeight, FormatNumber(GetMoney(playerid))
    );
    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "Green Line Roleplay - Info Kapasitas Tas", body, "Tutup", "");
    return 1;
}

CMD:kapasitas(playerid, params[])
    return cmd_tas(playerid, params);

CMD:baginfo(playerid, params[])
    return cmd_tas(playerid, params);
