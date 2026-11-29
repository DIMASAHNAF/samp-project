/*==============================================================================
    Kajur Roleplay - Los Santos Street Buyer NPCs (Side-Panel Volume UI + Drop Rate)
                     & Los Santos Money Laundry NPC
    Developer: hotwill
    Module: modules/kajur/street_dealer.pwn

    Features:
      1. Los Santos (v1) Dynamic Street Buyer Actors (CreateDynamicActor):
          * 18 Curated LS Spots + Custom Admin Spots (MySQL `kajur_buyers`)
          * 8 Active Buyer Actors simultaneously with random skins, random idle animations,
            random buyer archetype & random "Hot Drug" bonus (+12% price, +5% drop-rate)
          * Auto-rotates to fresh LS spots every 15 minutes or when demand runs out
      2. Side-Panel Deal UI (Right Side x=428..628 — center road stays 100% visible for LSPD!):
          * Shortcut Key: Press [L-ALT] near any Buyer NPC (or /jual /jualbarham)
          * Single panel containing Weed Pack / Meth Pack / Cocaine Pack
          * Small-Dollar Pricing: Weed ($160-$220) < Meth ($320-$420) < Cocaine ($500-$650)
          * Interactive 10-Bar Volume Equalizer Slider (slide/click right = sell up to 10x!)
          * Live Drop-Rate (Success %) & LSPD Risk readout (scales dynamically with Qty)
          * Rewards Dirty Money (Uang Kotor) directly into Inventory
      3. Los Santos Money Laundry NPC (MySQL `kajur_laundry`):
          * Default seeded in East LS / El Corona Alley (2459.50, -1978.40, 13.55)
          * Shortcut Key: Press [L-ALT] near Laundry NPC (or /cuci /laundry)
          * Washes Dirty Money -> 80% Clean Cash (20% fee) in 6 seconds
==============================================================================*/

#if defined _KAJUR_DEALER_INC
    #endinput
#endif
#define _KAJUR_DEALER_INC

#define MAX_ACTIVE_BUYERS       8
#define MAX_CUSTOM_BUYERS       20
#define MAX_LAUNDRY_NPCS        10
#define DEAL_MAX_QTY            10
#define LAUNDRY_FEE_PCT         20

// Curated Los Santos (v1) Street Buyer Pool (x, y, z, angle)
static const Float:gLSBuyerPool[][4] = {
    {1952.10, -1768.50, 13.55, 90.0},   // 0: Idlewood Gas Alley
    {2226.40, -1723.80, 13.56, 180.0},  // 1: Ganton Gym Backstreet
    {2354.20, -1358.40, 24.00, 270.0},  // 2: East LS Tenements
    {2222.80, -1156.90, 25.78, 0.0},    // 3: Jefferson Motel Corner
    {2422.50, -1954.10, 13.55, 135.0},  // 4: Willowfield Alley
    {1877.60, -2062.40, 13.55, 45.0},   // 5: El Corona Trackside
    {2154.30, -1012.80, 62.80, 210.0},  // 6: Las Colinas Hillside
    {2744.20, -2451.60, 13.65, 90.0},   // 7: Ocean Docks Corner
    {1748.90, -1862.30, 13.58, 0.0},    // 8: Little Mexico Plaza
    {712.40,  -1556.80, 14.32, 180.0},  // 9: Marina Canal Walk
    {834.60,  -1819.50, 12.60, 315.0},  // 10: Verona Beach Walk
    {372.50,  -2038.10, 7.83,  270.0},  // 11: Santa Maria Pier
    {824.90,  -1362.40, 13.54, 90.0},   // 12: Market Station Side
    {495.20,  -1488.30, 20.55, 180.0},  // 13: Rodeo Boutique Alley
    {1026.70, -942.50,  42.68, 225.0},  // 14: Vinewood Strip Side
    {1968.40, -1202.30, 20.02, 45.0},   // 15: Glen Park Edge
    {1428.50, -1622.70, 13.55, 0.0},    // 16: Commerce Back Alley
    {2778.30, -1618.40, 10.92, 90.0}    // 17: East Beach Court
};

static const gBuyerSkins[] = { 19, 21, 22, 23, 28, 29, 46, 47, 59, 60, 101, 170, 184, 240 };
static const gBuyerTypes[][20] = { "Street Local", "Night Runner", "Club Guest", "VIP Client" };

// Active Dynamic Street Buyers
enum E_ACTIVE_BUYER {
    bool:abExists,
    abPoolIdx,          // Index into gLSBuyerPool (-1 if custom SQL spot)
    abCustomSQLID,
    abSkin,
    abType,             // 0..3 archetype
    abHotDrug,          // 0=Weed, 1=Meth, 2=Cocaine (preferred bonus!)
    abDemandLeft,       // Packs remaining before NPC rotates spot
    Float:abPos[4],
    abInt,
    abVW,
    abActor,
    Text3D:abLabel,
    abLastFailTime
};
static gActiveBuyers[MAX_ACTIVE_BUYERS + MAX_CUSTOM_BUYERS][E_ACTIVE_BUYER];

// Money Laundry NPCs
enum E_LAUNDRY_NPC {
    bool:lnExists,
    lnSQLID,
    lnName[32],
    Float:lnPos[4],
    lnInt,
    lnVW,
    lnActor,
    Text3D:lnLabel
};
static gLaundryNPCs[MAX_LAUNDRY_NPCS][E_LAUNDRY_NPC];

// Side-Panel Global Static TextDraws (Right Edge x=428..628, y=118..342)
static Text:gDeal_G[6];
static Text:gDeal_BtnClose;
static Text:gDeal_BtnVolDec;
static Text:gDeal_BtnVolInc;
static Text:gDeal_BtnSell;
static bool:gDeal_GlobalCreated = false;

// Per-player Dynamic Side-Panel TextDraws (LAZY — created ONLY while panel is open!)
static PlayerText:gDeal_Title[MAX_PLAYERS];
static PlayerText:gDeal_DrugBox[MAX_PLAYERS][3];
static PlayerText:gDeal_DrugLbl[MAX_PLAYERS][3];
static PlayerText:gDeal_VolVal[MAX_PLAYERS];
static PlayerText:gDeal_VolBar[MAX_PLAYERS][DEAL_MAX_QTY];
static PlayerText:gDeal_Info[MAX_PLAYERS];
static bool:gDeal_Created[MAX_PLAYERS] = {false, ...};

// Per-player Runtime State
static bool:gDeal_Open[MAX_PLAYERS] = {false, ...};
static gDeal_BuyerIdx[MAX_PLAYERS] = {-1, ...};
static gDeal_DrugSel[MAX_PLAYERS] = {0, ...};   // 0=Weed Pack, 1=Meth Pack, 2=Cocaine Pack
static gDeal_Qty[MAX_PLAYERS] = {1, ...};       // 1..10
static gDeal_PlayerCD[MAX_PLAYERS] = {0, ...};
static gDeal_LastKeyTick[MAX_PLAYERS] = {0, ...};

// Laundry washing timer
static bool:gLaundry_Busy[MAX_PLAYERS] = {false, ...};
static gLaundry_Amount[MAX_PLAYERS] = {0, ...};
static gLaundry_Timer[MAX_PLAYERS] = {-1, ...};

// Admin /buyerlist teleport mapping
static gBuyerListMap[MAX_PLAYERS][32];
static gBuyerListKind[MAX_PLAYERS][32]; // 1=buyer, 2=laundry
static gBuyerListCnt[MAX_PLAYERS] = {0, ...};

static gBuyerRotateTimer = -1;

// ========================= PRICING & DROP-RATE HELPERS =========================

static KajurDeal_GetDrugName(drug, out[], len)
{
    if (drug == 0) format(out, len, "Weed Pack");
    else if (drug == 1) format(out, len, "Meth Pack");
    else format(out, len, "Cocaine Pack");
    return 1;
}

static KajurDeal_GetPriceRange(playerid, drug, buyerIdx, &minP, &maxP)
{
    if (drug == 0)      { minP = 160; maxP = 220; } // Weed Pack (Termurah)
    else if (drug == 1) { minP = 320; maxP = 420; } // Meth Pack (Menengah)
    else                { minP = 500; maxP = 650; } // Cocaine Pack (Termahal)

    // Hot/Preferred Drug Bonus (+12%)
    if (buyerIdx >= 0 && buyerIdx < sizeof(gActiveBuyers) && gActiveBuyers[buyerIdx][abExists] && gActiveBuyers[buyerIdx][abHotDrug] == drug) {
        minP = (minP * 112) / 100;
        maxP = (maxP * 112) / 100;
    }

    // Own Gang Turf Bonus (+15%)
    if (CallLocalFunction("KajurTurf_GetBonus", "d", playerid)) {
        minP = (minP * 115) / 100;
        maxP = (maxP * 115) / 100;
    }
    return 1;
}

static KajurDeal_GetDropRate(drug, qty, buyerIdx)
{
    new base = (drug == 0) ? 90 : ((drug == 1) ? 82 : 75);
    if (buyerIdx >= 0 && buyerIdx < sizeof(gActiveBuyers) && gActiveBuyers[buyerIdx][abExists] && gActiveBuyers[buyerIdx][abHotDrug] == drug) {
        base += 5;
    }
    // Selling more at once lowers drop rate gently (-2% per extra pack)
    new rate = base - ((qty - 1) * 2);
    if (rate < 45) rate = 45;
    if (rate > 95) rate = 95;
    return rate;
}

static KajurDeal_GetPoliceRisk(playerid, drug, qty)
{
    new base = (drug == 0) ? 6 : ((drug == 1) ? 10 : 14);
    new risk = base + ((qty - 1) * 2);
    // Own Gang Turf Bonus (-5% LSPD risk)
    if (CallLocalFunction("KajurTurf_GetBonus", "d", playerid)) {
        risk -= 5;
        if (risk < 2) risk = 2;
    }
    if (risk > 40) risk = 40;
    return risk;
}

// ========================= STREET BUYER SPAWN & ROTATION =========================

static KajurBuyer_ApplyIdleAnim(actorid, style)
{
    if (!IsValidDynamicActor(actorid)) return 0;
    switch (style % 4) {
        case 0: ApplyDynamicActorAnimation(actorid, "DEALER", "DEALER_IDLE", 4.1, 1, 0, 0, 0, 0);
        case 1: ApplyDynamicActorAnimation(actorid, "SMOKING", "M_smklean_loop", 4.1, 1, 0, 0, 0, 0);
        case 2: ApplyDynamicActorAnimation(actorid, "COP_AMBIENT", "Coplook_loop", 4.1, 1, 0, 0, 0, 0);
        default: ApplyDynamicActorAnimation(actorid, "PED", "IDLE_chat", 4.1, 1, 0, 0, 0, 0);
    }
    return 1;
}

static KajurBuyer_RefreshVisual(slot)
{
    if (!gActiveBuyers[slot][abExists]) return 0;
    if (IsValidDynamicActor(gActiveBuyers[slot][abActor])) DestroyDynamicActor(gActiveBuyers[slot][abActor]);
    if (IsValidDynamic3DTextLabel(gActiveBuyers[slot][abLabel])) DestroyDynamic3DTextLabel(gActiveBuyers[slot][abLabel]);

    gActiveBuyers[slot][abActor] = CreateDynamicActor(
        gActiveBuyers[slot][abSkin],
        gActiveBuyers[slot][abPos][0], gActiveBuyers[slot][abPos][1], gActiveBuyers[slot][abPos][2], gActiveBuyers[slot][abPos][3],
        1, 100.0, gActiveBuyers[slot][abVW], gActiveBuyers[slot][abInt]
    );
    KajurBuyer_ApplyIdleAnim(gActiveBuyers[slot][abActor], slot + gActiveBuyers[slot][abType]);

    new hotName[16];
    if (gActiveBuyers[slot][abHotDrug] == 0) hotName = "Weed Pack";
    else if (gActiveBuyers[slot][abHotDrug] == 1) hotName = "Meth Pack";
    else hotName = "Cocaine Pack";

    new lbl[196];
    format(lbl, sizeof(lbl), "[%s]\n"WHITE"Minat Tinggi: "GREEN"%s (+12%%)\n"YELLOW"Tekan [L-ALT] "WHITE"atau "CYAN"/jual "WHITE"untuk deal",
        gBuyerTypes[gActiveBuyers[slot][abType]], hotName);

    gActiveBuyers[slot][abLabel] = CreateDynamic3DTextLabel(
        lbl, X11_YELLOW_2,
        gActiveBuyers[slot][abPos][0], gActiveBuyers[slot][abPos][1], gActiveBuyers[slot][abPos][2] + 1.05,
        8.5, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, gActiveBuyers[slot][abVW], gActiveBuyers[slot][abInt]
    );
    return 1;
}

static bool:KajurBuyer_IsPoolUsed(poolIdx)
{
    for (new i = 0; i < MAX_ACTIVE_BUYERS; i++) {
        if (gActiveBuyers[i][abExists] && gActiveBuyers[i][abPoolIdx] == poolIdx)
            return true;
    }
    return false;
}

static KajurBuyer_SpawnRandomInSlot(slot)
{
    new poolSize = sizeof(gLSBuyerPool);
    new picked = -1;
    for (new tries = 0; tries < 30; tries++) {
        new r = random(poolSize);
        if (!KajurBuyer_IsPoolUsed(r)) {
            picked = r;
            break;
        }
    }
    if (picked == -1) picked = random(poolSize);

    gActiveBuyers[slot][abExists] = true;
    gActiveBuyers[slot][abPoolIdx] = picked;
    gActiveBuyers[slot][abCustomSQLID] = 0;
    gActiveBuyers[slot][abSkin] = gBuyerSkins[random(sizeof(gBuyerSkins))];
    gActiveBuyers[slot][abType] = random(sizeof(gBuyerTypes));
    gActiveBuyers[slot][abHotDrug] = random(3);
    gActiveBuyers[slot][abDemandLeft] = RandomEx(10, 25);
    gActiveBuyers[slot][abPos][0] = gLSBuyerPool[picked][0];
    gActiveBuyers[slot][abPos][1] = gLSBuyerPool[picked][1];
    gActiveBuyers[slot][abPos][2] = gLSBuyerPool[picked][2];
    gActiveBuyers[slot][abPos][3] = gLSBuyerPool[picked][3];
    gActiveBuyers[slot][abInt] = 0;
    gActiveBuyers[slot][abVW] = 0;
    gActiveBuyers[slot][abLastFailTime] = 0;

    KajurBuyer_RefreshVisual(slot);
    return 1;
}

static KajurBuyer_Nearest(playerid, Float:range = 3.2)
{
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);
    for (new i = 0; i < sizeof(gActiveBuyers); i++) {
        if (gActiveBuyers[i][abExists] && gActiveBuyers[i][abInt] == intr && gActiveBuyers[i][abVW] == vw) {
            if (IsPlayerInRangeOfPoint(playerid, range, gActiveBuyers[i][abPos][0], gActiveBuyers[i][abPos][1], gActiveBuyers[i][abPos][2]))
                return i;
        }
    }
    return -1;
}

forward KajurBuyer_RotateTick();
public KajurBuyer_RotateTick()
{
    // Gently rotate 2 random buyers every 15 minutes so LS street market feels alive!
    for (new n = 0; n < 2; n++) {
        new s = random(MAX_ACTIVE_BUYERS);
        // Skip if a player currently has this buyer's deal UI open
        new bool:inUse = false;
        foreach (new p : Player) {
            if (gDeal_Open[p] && gDeal_BuyerIdx[p] == s) { inUse = true; break; }
        }
        if (!inUse) {
            KajurBuyer_SpawnRandomInSlot(s);
        }
    }
    return 1;
}

// ========================= SIDE-PANEL DEAL UI =========================

static KajurDealUI_CreateGlobal()
{
    if (gDeal_GlobalCreated) return 1;

    // Right-side translucent glass panel (x=428..628, y=118..342) — leaves center road 100% open!
    // 0: Outer dark shadow
    gDeal_G[0] = TextDrawCreate(426.0, 116.0, "ld_spac:white");
    TextDrawFont(gDeal_G[0], 4);
    TextDrawTextSize(gDeal_G[0], 204.0, 228.0);
    TextDrawColor(gDeal_G[0], 0x07120BC0);

    // 1: Main slate glass panel
    gDeal_G[1] = TextDrawCreate(428.0, 118.0, "ld_spac:white");
    TextDrawFont(gDeal_G[1], 4);
    TextDrawTextSize(gDeal_G[1], 200.0, 224.0);
    TextDrawColor(gDeal_G[1], 0x0E2B19EE);

    // 2: Top electric cyan glow strip
    gDeal_G[2] = TextDrawCreate(428.0, 118.0, "ld_spac:white");
    TextDrawFont(gDeal_G[2], 4);
    TextDrawTextSize(gDeal_G[2], 200.0, 2.0);
    TextDrawColor(gDeal_G[2], 0x22C55EFF);

    // 3: Header bar
    gDeal_G[3] = TextDrawCreate(428.0, 120.0, "ld_spac:white");
    TextDrawFont(gDeal_G[3], 4);
    TextDrawTextSize(gDeal_G[3], 200.0, 20.0);
    TextDrawColor(gDeal_G[3], 0x12261AE8);

    // 4: Volume section backdrop (x=434..622, y=224..269)
    gDeal_G[4] = TextDrawCreate(434.0, 224.0, "ld_spac:white");
    TextDrawFont(gDeal_G[4], 4);
    TextDrawTextSize(gDeal_G[4], 188.0, 45.0);
    TextDrawColor(gDeal_G[4], 0x12261AD8);

    // 5: Volume static speaker/label header
    gDeal_G[5] = TextDrawCreate(440.0, 227.5, "VOLUME JUAL (1 - 10)");
    TextDrawFont(gDeal_G[5], 2);
    TextDrawLetterSize(gDeal_G[5], 0.145, 0.72);
    TextDrawAlignment(gDeal_G[5], 1);
    TextDrawColor(gDeal_G[5], 0x86B896FF);
    TextDrawSetOutline(gDeal_G[5], 0);
    TextDrawSetShadow(gDeal_G[5], 0);
    TextDrawSetProportional(gDeal_G[5], 1);

    // Close button (X)
    gDeal_BtnClose = TextDrawCreate(615.0, 123.5, "X");
    TextDrawFont(gDeal_BtnClose, 2);
    TextDrawLetterSize(gDeal_BtnClose, 0.22, 1.00);
    TextDrawTextSize(gDeal_BtnClose, 13.0, 16.0);
    TextDrawAlignment(gDeal_BtnClose, 2);
    TextDrawColor(gDeal_BtnClose, 0xF8FAFCFF);
    TextDrawUseBox(gDeal_BtnClose, 1);
    TextDrawBoxColor(gDeal_BtnClose, 0xEF4444DD);
    TextDrawSetOutline(gDeal_BtnClose, 0);
    TextDrawSetShadow(gDeal_BtnClose, 0);
    TextDrawSetProportional(gDeal_BtnClose, 1);
    TextDrawSetSelectable(gDeal_BtnClose, 1);

    // Volume [-] button
    gDeal_BtnVolDec = TextDrawCreate(447.0, 246.0, "-");
    TextDrawFont(gDeal_BtnVolDec, 2);
    TextDrawLetterSize(gDeal_BtnVolDec, 0.28, 1.25);
    TextDrawTextSize(gDeal_BtnVolDec, 15.0, 18.0);
    TextDrawAlignment(gDeal_BtnVolDec, 2);
    TextDrawColor(gDeal_BtnVolDec, 0xF8FAFCFF);
    TextDrawUseBox(gDeal_BtnVolDec, 1);
    TextDrawBoxColor(gDeal_BtnVolDec, 0x1E3A29E6);
    TextDrawSetOutline(gDeal_BtnVolDec, 0);
    TextDrawSetShadow(gDeal_BtnVolDec, 0);
    TextDrawSetProportional(gDeal_BtnVolDec, 1);
    TextDrawSetSelectable(gDeal_BtnVolDec, 1);

    // Volume [+] button
    gDeal_BtnVolInc = TextDrawCreate(609.0, 246.0, "+");
    TextDrawFont(gDeal_BtnVolInc, 2);
    TextDrawLetterSize(gDeal_BtnVolInc, 0.28, 1.25);
    TextDrawTextSize(gDeal_BtnVolInc, 15.0, 18.0);
    TextDrawAlignment(gDeal_BtnVolInc, 2);
    TextDrawColor(gDeal_BtnVolInc, 0xF8FAFCFF);
    TextDrawUseBox(gDeal_BtnVolInc, 1);
    TextDrawBoxColor(gDeal_BtnVolInc, 0x1E3A29E6);
    TextDrawSetOutline(gDeal_BtnVolInc, 0);
    TextDrawSetShadow(gDeal_BtnVolInc, 0);
    TextDrawSetProportional(gDeal_BtnVolInc, 1);
    TextDrawSetSelectable(gDeal_BtnVolInc, 1);

    // Big SELL Button
    gDeal_BtnSell = TextDrawCreate(528.0, 316.0, "JUAL SEKARANG");
    TextDrawFont(gDeal_BtnSell, 2);
    TextDrawLetterSize(gDeal_BtnSell, 0.21, 1.02);
    TextDrawTextSize(gDeal_BtnSell, 16.0, 186.0);
    TextDrawAlignment(gDeal_BtnSell, 2);
    TextDrawColor(gDeal_BtnSell, 0xF8FAFCFF);
    TextDrawUseBox(gDeal_BtnSell, 1);
    TextDrawBoxColor(gDeal_BtnSell, 0x16A34AE6);
    TextDrawSetOutline(gDeal_BtnSell, 0);
    TextDrawSetShadow(gDeal_BtnSell, 0);
    TextDrawSetProportional(gDeal_BtnSell, 1);
    TextDrawSetSelectable(gDeal_BtnSell, 1);

    gDeal_GlobalCreated = true;
    return 1;
}

static KajurDealUI_Close(playerid, bool:cancelSelect = true)
{
    if (gDeal_Open[playerid]) {
        for (new i = 0; i < sizeof(gDeal_G); i++) TextDrawHideForPlayer(playerid, gDeal_G[i]);
        TextDrawHideForPlayer(playerid, gDeal_BtnClose);
        TextDrawHideForPlayer(playerid, gDeal_BtnVolDec);
        TextDrawHideForPlayer(playerid, gDeal_BtnVolInc);
        TextDrawHideForPlayer(playerid, gDeal_BtnSell);
    }

    if (gDeal_Created[playerid]) {
        PlayerTextDrawDestroy(playerid, gDeal_Title[playerid]);
        for (new d = 0; d < 3; d++) {
            PlayerTextDrawDestroy(playerid, gDeal_DrugBox[playerid][d]);
            PlayerTextDrawDestroy(playerid, gDeal_DrugLbl[playerid][d]);
        }
        PlayerTextDrawDestroy(playerid, gDeal_VolVal[playerid]);
        for (new v = 0; v < DEAL_MAX_QTY; v++) {
            PlayerTextDrawDestroy(playerid, gDeal_VolBar[playerid][v]);
        }
        PlayerTextDrawDestroy(playerid, gDeal_Info[playerid]);
        gDeal_Created[playerid] = false;
    }

    new bool:wasOpen = gDeal_Open[playerid];
    gDeal_Open[playerid] = false;
    g_KajurDealerUIOpen[playerid] = false;
    gDeal_BuyerIdx[playerid] = -1;
    CallLocalFunction("KajurUI_SetModalBusy", "dd", playerid, 0);

    if (wasOpen && IsPlayerConnected(playerid)) {
        if (cancelSelect) CancelSelectTextDraw(playerid);
        CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    }
    return 1;
}

static KajurDealUI_Render(playerid)
{
    if (!gDeal_Open[playerid] || !gDeal_Created[playerid]) return 0;

    new bidx = gDeal_BuyerIdx[playerid];
    if (bidx < 0 || bidx >= sizeof(gActiveBuyers) || !gActiveBuyers[bidx][abExists]) {
        KajurDealUI_Close(playerid, true);
        return 0;
    }

    new bType = gActiveBuyers[bidx][abType];
    new hotDrug = gActiveBuyers[bidx][abHotDrug];
    PlayerTextDrawSetString(playerid, gDeal_Title[playerid], sprintf("~g~DEAL ~w~%s", gBuyerTypes[bType]));
    PlayerTextDrawShow(playerid, gDeal_Title[playerid]);

    static const dNames[3][12] = { "WEED", "METH", "COKE" };
    static const dInv[3][16] = { "Weed Pack", "Meth Pack", "Cocaine Pack" };

    new sel = gDeal_DrugSel[playerid];
    new stockSel = Inventory_Count(playerid, dInv[sel]);

    // Render 3 Drug Selection Cards in ONE panel
    for (new d = 0; d < 3; d++) {
        new qtyHave = Inventory_Count(playerid, dInv[d]);
        new bool:isSel = (sel == d);
        new bool:isHot = (hotDrug == d);

        new bgCol = 0x12261AE0;
        if (isSel) bgCol = 0x16A34A88;
        else if (isHot) bgCol = 0x16B81A66;
        else if (qtyHave <= 0) bgCol = 0x07120BB8;

        PlayerTextDrawBackgroundColor(playerid, gDeal_DrugBox[playerid][d], bgCol);
        PlayerTextDrawShow(playerid, gDeal_DrugBox[playerid][d]);

        new pMin, pMax;
        KajurDeal_GetPriceRange(playerid, d, bidx, pMin, pMax);
        PlayerTextDrawSetString(playerid, gDeal_DrugLbl[playerid][d], sprintf("%s%s%s~n~~y~x%d ~w~$%d",
            isSel ? "~g~" : (isHot ? "~g~~h~" : "~w~"),
            dNames[d],
            isHot ? " ~y~HOT" : "",
            qtyHave, pMin));
        PlayerTextDrawShow(playerid, gDeal_DrugLbl[playerid][d]);
    }

    // Clamp Volume Quantity (1..10)
    if (gDeal_Qty[playerid] < 1) gDeal_Qty[playerid] = 1;
    if (gDeal_Qty[playerid] > DEAL_MAX_QTY) gDeal_Qty[playerid] = DEAL_MAX_QTY;

    PlayerTextDrawSetString(playerid, gDeal_VolVal[playerid], sprintf("~g~~h~%d / 10 PACK", gDeal_Qty[playerid]));
    PlayerTextDrawShow(playerid, gDeal_VolVal[playerid]);

    // Render 10 Ascending Clickable Volume Equalizer Bars!
    for (new v = 0; v < DEAL_MAX_QTY; v++) {
        new bool:active = ((v + 1) <= gDeal_Qty[playerid]);
        new col = 0x12261AFF;
        if (active) {
            if (v >= 7) col = 0xF59E0BFF;      // 8-10 high volume amber-gold!
            else if (v >= 4) col = 0x52FF2EFF; // 5-7 mid volume cyan!
            else col = 0x22C55EFF;             // 1-4 safe volume green!
        }
        PlayerTextDrawColor(playerid, gDeal_VolBar[playerid][v], col);
        PlayerTextDrawShow(playerid, gDeal_VolBar[playerid][v]);
    }

    // Live Drop-Rate, Estimated Dirty Money & Police Risk readout
    new pMin, pMax;
    KajurDeal_GetPriceRange(playerid, sel, bidx, pMin, pMax);
    new estAvg = ((pMin + pMax) / 2) * gDeal_Qty[playerid];
    new dropRate = KajurDeal_GetDropRate(sel, gDeal_Qty[playerid], bidx);
    new pdRisk = KajurDeal_GetPoliceRisk(playerid, sel, gDeal_Qty[playerid]);
    new bool:turfBonus = (CallLocalFunction("KajurTurf_GetBonus", "d", playerid) != 0);

    new stockWarn[42];
    if (stockSel < gDeal_Qty[playerid]) {
        format(stockWarn, sizeof(stockWarn), "~r~(Stok kurang: x%d)", stockSel);
    } else if (turfBonus) {
        format(stockWarn, sizeof(stockWarn), "~g~(Siap x%d - TURF +15%%)", gDeal_Qty[playerid]);
    } else {
        format(stockWarn, sizeof(stockWarn), "~g~(Siap Jual x%d)", gDeal_Qty[playerid]);
    }

    PlayerTextDrawSetString(playerid, gDeal_Info[playerid], sprintf(
        "DROP RATE: ~g~%d%%  ~w~-  LSPD: ~r~%d%%~n~~w~ESTIMASI: ~y~+$%d DIRTY~n~%s",
        dropRate, pdRisk, estAvg, stockWarn));
    PlayerTextDrawShow(playerid, gDeal_Info[playerid]);
    return 1;
}

static KajurDealUI_Open(playerid, buyerIdx)
{
    if (!gDeal_GlobalCreated) KajurDealUI_CreateGlobal();
    if (gDeal_Open[playerid]) KajurDealUI_Close(playerid, false);
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);

    g_KajurDealerUIOpen[playerid] = true;
    CallLocalFunction("KajurUI_SetModalBusy", "dd", playerid, 1);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    // Auto-select the first drug the player actually carries (or buyer's preferred drug)
    new defDrug = gActiveBuyers[buyerIdx][abHotDrug];
    if (Inventory_Count(playerid, "Weed Pack") > 0 && defDrug == 0) defDrug = 0;
    else if (Inventory_Count(playerid, "Meth Pack") > 0 && defDrug == 1) defDrug = 1;
    else if (Inventory_Count(playerid, "Cocaine Pack") > 0 && defDrug == 2) defDrug = 2;
    else if (Inventory_Count(playerid, "Weed Pack") > 0) defDrug = 0;
    else if (Inventory_Count(playerid, "Meth Pack") > 0) defDrug = 1;
    else if (Inventory_Count(playerid, "Cocaine Pack") > 0) defDrug = 2;

    gDeal_Open[playerid] = true;
    gDeal_BuyerIdx[playerid] = buyerIdx;
    gDeal_DrugSel[playerid] = defDrug;
    gDeal_Qty[playerid] = 1;

    // Create dynamic PlayerTDs lazily
    gDeal_Title[playerid] = CreatePlayerTextDraw(playerid, 436.0, 124.0, "DEAL JALANAN");
    PlayerTextDrawFont(playerid, gDeal_Title[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gDeal_Title[playerid], 0.19, 0.90);
    PlayerTextDrawAlignment(playerid, gDeal_Title[playerid], 1);
    PlayerTextDrawColor(playerid, gDeal_Title[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gDeal_Title[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gDeal_Title[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gDeal_Title[playerid], 1);

    // 3 Side-by-side clickable 3D Drug Cards (Weed, Meth, Cocaine)
    static const dModels[3] = { 1578, 1579, 1279 };
    for (new d = 0; d < 3; d++) {
        new Float:dx = 434.0 + (float(d) * 64.0);
        gDeal_DrugBox[playerid][d] = CreatePlayerTextDraw(playerid, dx, 146.0, "_");
        PlayerTextDrawFont(playerid, gDeal_DrugBox[playerid][d], 5);
        PlayerTextDrawTextSize(playerid, gDeal_DrugBox[playerid][d], 60.0, 48.0);
        PlayerTextDrawColor(playerid, gDeal_DrugBox[playerid][d], 0xFFFFFFFF);
        PlayerTextDrawBackgroundColor(playerid, gDeal_DrugBox[playerid][d], 0x12261AE0);
        PlayerTextDrawSetPreviewModel(playerid, gDeal_DrugBox[playerid][d], dModels[d]);
        PlayerTextDrawSetPreviewRot(playerid, gDeal_DrugBox[playerid][d], -15.0, 0.0, -25.0, 1.0);
        PlayerTextDrawSetSelectable(playerid, gDeal_DrugBox[playerid][d], 1);

        gDeal_DrugLbl[playerid][d] = CreatePlayerTextDraw(playerid, dx + 30.0, 196.0, "_");
        PlayerTextDrawFont(playerid, gDeal_DrugLbl[playerid][d], 1);
        PlayerTextDrawLetterSize(playerid, gDeal_DrugLbl[playerid][d], 0.145, 0.72);
        PlayerTextDrawAlignment(playerid, gDeal_DrugLbl[playerid][d], 2);
        PlayerTextDrawColor(playerid, gDeal_DrugLbl[playerid][d], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gDeal_DrugLbl[playerid][d], 0);
        PlayerTextDrawSetShadow(playerid, gDeal_DrugLbl[playerid][d], 0);
        PlayerTextDrawSetProportional(playerid, gDeal_DrugLbl[playerid][d], 1);
    }

    // Volume Value Readout (right side of volume header)
    gDeal_VolVal[playerid] = CreatePlayerTextDraw(playerid, 616.0, 227.5, "1 / 10 PACK");
    PlayerTextDrawFont(playerid, gDeal_VolVal[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gDeal_VolVal[playerid], 0.145, 0.72);
    PlayerTextDrawAlignment(playerid, gDeal_VolVal[playerid], 3);
    PlayerTextDrawColor(playerid, gDeal_VolVal[playerid], 0x52FF2EFF);
    PlayerTextDrawSetOutline(playerid, gDeal_VolVal[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gDeal_VolVal[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gDeal_VolVal[playerid], 1);

    // 10 Ascending Clickable Volume Equalizer Bars (x=462..594, baseline y=264.0)
    // Left bar = shortest (1), Right bar = tallest (10)! Clicking bar k immediately sets Volume Qty = k+1!
    for (new v = 0; v < DEAL_MAX_QTY; v++) {
        new Float:vx = 463.0 + (float(v) * 13.2);
        new Float:vh = 6.5 + (float(v) * 1.45); // 6.5px up to 19.55px
        new Float:vy = 264.0 - vh;
        gDeal_VolBar[playerid][v] = CreatePlayerTextDraw(playerid, vx, vy, "ld_spac:white");
        PlayerTextDrawFont(playerid, gDeal_VolBar[playerid][v], 4);
        PlayerTextDrawTextSize(playerid, gDeal_VolBar[playerid][v], 10.0, vh);
        PlayerTextDrawColor(playerid, gDeal_VolBar[playerid][v], 0x12261AFF);
        PlayerTextDrawSetSelectable(playerid, gDeal_VolBar[playerid][v], 1);
    }

    // Drop Rate & Payout Info Block
    gDeal_Info[playerid] = CreatePlayerTextDraw(playerid, 528.0, 274.0, "_");
    PlayerTextDrawFont(playerid, gDeal_Info[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gDeal_Info[playerid], 0.160, 0.78);
    PlayerTextDrawAlignment(playerid, gDeal_Info[playerid], 2);
    PlayerTextDrawColor(playerid, gDeal_Info[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gDeal_Info[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gDeal_Info[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gDeal_Info[playerid], 1);

    gDeal_Created[playerid] = true;

    for (new i = 0; i < sizeof(gDeal_G); i++) TextDrawShowForPlayer(playerid, gDeal_G[i]);
    TextDrawShowForPlayer(playerid, gDeal_BtnClose);
    TextDrawShowForPlayer(playerid, gDeal_BtnVolDec);
    TextDrawShowForPlayer(playerid, gDeal_BtnVolInc);
    TextDrawShowForPlayer(playerid, gDeal_BtnSell);

    KajurDealUI_Render(playerid);
    SelectTextDraw(playerid, 0x39FF14FF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

static KajurDeal_Execute(playerid)
{
    new bidx = gDeal_BuyerIdx[playerid];
    if (bidx < 0 || bidx >= sizeof(gActiveBuyers) || !gActiveBuyers[bidx][abExists]) {
        KajurDealUI_Close(playerid, true);
        return 0;
    }

    if (!IsPlayerInRangeOfPoint(playerid, 4.5, gActiveBuyers[bidx][abPos][0], gActiveBuyers[bidx][abPos][1], gActiveBuyers[bidx][abPos][2])) {
        ShowKajurToast(playerid, TOAST_ERROR, "TERLALU JAUH", "Kamu menjauh dari pembeli!", 2500);
        KajurDealUI_Close(playerid, true);
        return 0;
    }

    new now = gettime();
    if (now < gDeal_PlayerCD[playerid]) {
        PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_WARNING, "TUNGGU SEBENTAR", sprintf("Tunggu %d detik sebelum transaksi lagi.", gDeal_PlayerCD[playerid] - now), 2500);
        return 0;
    }

    new drug = gDeal_DrugSel[playerid];
    new qty = gDeal_Qty[playerid];
    new itemName[20];
    KajurDeal_GetDrugName(drug, itemName, sizeof(itemName));

    new have = Inventory_Count(playerid, itemName);
    if (have < qty) {
        PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_ERROR, "STOK KURANG", sprintf("Kamu hanya punya %d %s (geser volume ke kiri).", have, itemName), 3200);
        return 0;
    }

    new dropRate = KajurDeal_GetDropRate(drug, qty, bidx);
    new roll = random(100);
    gDeal_PlayerCD[playerid] = now + 4;

    if (roll < dropRate) {
        // --- DEAL SUCCESS! ---
        new pMin, pMax;
        KajurDeal_GetPriceRange(playerid, drug, bidx, pMin, pMax);
        new unitPrice = RandomEx(pMin, pMax);
        new totalDirty = unitPrice * qty;

        Inventory_Remove(playerid, itemName, qty);
        if (Inventory_Add(playerid, "Dirty Money", 1212, totalDirty) == -1) {
            new mdl = (drug == 0) ? 1578 : ((drug == 1) ? 1579 : 1279);
            Inventory_Add(playerid, itemName, mdl, qty);
            ShowKajurToast(playerid, TOAST_ERROR, "TAS PENUH", "Slot/berat tas penuh untuk menampung Dirty Money!", 3500);
            return 0;
        }

        ApplyAnimation(playerid, "DEALER", "DEALER_DEAL", 4.1, 0, 0, 0, 0, 1500, 1);
        ApplyDynamicActorAnimation(gActiveBuyers[bidx][abActor], "DEALER", "DEALER_DEAL", 4.1, 0, 0, 0, 0, 1500);
        PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);

        SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s menyerahkan bungkusan kecil dan menerima segepok uang kotor dengan cepat.", ReturnName(playerid, 0, 1));
        SendServerMessage(playerid, "Deal sukses! Menjual "YELLOW"%dx %s "WHITE"-> dapat "RED"$%d Dirty Money "WHITE"($%d/pack). Cuci di NPC Laundry (/cuci)!", qty, itemName, totalDirty, unitPrice);
        ShowKajurToast(playerid, TOAST_SUCCESS, "DEAL SUKSES!", sprintf("+%s Dirty Money (%dx %s)", FormatNumber(totalDirty), qty, itemName), 4000);

        gActiveBuyers[bidx][abDemandLeft] -= qty;
        KajurDealUI_Close(playerid, true);

        // Rotate dynamic LS buyer to a fresh spot once demand runs out!
        if (gActiveBuyers[bidx][abDemandLeft] <= 0 && bidx < MAX_ACTIVE_BUYERS) {
            SendServerMessage(playerid, "Pembeli sudah merasa cukup dan segera pergi dari lokasi ini...");
            KajurBuyer_SpawnRandomInSlot(bidx);
        }
    } else {
        // --- DEAL FAILED (Drop Rate Miss — goods kept, possible LSPD 911 alert!) ---
        PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
        SendServerMessage(playerid, "Pembeli ragu dan menolak transaksi! (Barangmu tetap aman, cari pembeli lain atau kurangi volume).");
        ShowKajurToast(playerid, TOAST_WARNING, "DEAL DITOLAK", "Pembeli ragu/panik! Kurangi volume atau cari pembeli lain.", 3500);
        KajurDealUI_Close(playerid, true);

        new pdRisk = KajurDeal_GetPoliceRisk(playerid, drug, qty);
        if (random(100) < pdRisk) {
            new Float:x, Float:y, Float:z;
            GetPlayerPos(playerid, x, y, z);
            new loc[32];
            format(loc, sizeof(loc), "%s", GetLocation(x, y, z));

            new alerted = 0;
            foreach (new p : Player) {
                if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) {
                    SendClientMessageEx(p, X11_LIGHTBLUE, "[911 DISPATCH] "WHITE"Warga melaporkan transaksi barang mencurigakan di area "YELLOW"%s"WHITE"!", loc);
                    PlayerPlaySound(p, 1056, 0.0, 0.0, 0.0);
                    alerted++;
                }
            }
            if (alerted > 0) {
                ShowKajurToast(playerid, TOAST_ERROR, "WASPADA LSPD!", "Seseorang melihat gerak-gerikmu dan melapor ke 911! Segera kabur!", 4500);
            }
        }
    }
    return 1;
}

forward KajurDealer_OnClickTD(playerid, Text:clickedid);
public KajurDealer_OnClickTD(playerid, Text:clickedid)
{
    if (!gDeal_Open[playerid]) return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW || clickedid == gDeal_BtnClose) {
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        KajurDealUI_Close(playerid, (clickedid == gDeal_BtnClose));
        return 1;
    }

    if (clickedid == gDeal_BtnVolDec) {
        if (gDeal_Qty[playerid] > 1) {
            gDeal_Qty[playerid]--;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurDealUI_Render(playerid);
        }
        return 1;
    }

    if (clickedid == gDeal_BtnVolInc) {
        if (gDeal_Qty[playerid] < DEAL_MAX_QTY) {
            gDeal_Qty[playerid]++;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurDealUI_Render(playerid);
        }
        return 1;
    }

    if (clickedid == gDeal_BtnSell) {
        KajurDeal_Execute(playerid);
        return 1;
    }
    return 1;
}

forward KajurDealer_OnClickPTD(playerid, PlayerText:playertextid);
public KajurDealer_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gDeal_Open[playerid]) return 0;

    // 1. Select Weed / Meth / Cocaine card
    for (new d = 0; d < 3; d++) {
        if (playertextid == gDeal_DrugBox[playerid][d]) {
            gDeal_DrugSel[playerid] = d;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurDealUI_Render(playerid);
            return 1;
        }
    }

    // 2. Click directly on any of the 10 Volume Bars (Bar 1 -> Qty 1 ... Bar 10 -> Qty 10!)
    for (new v = 0; v < DEAL_MAX_QTY; v++) {
        if (playertextid == gDeal_VolBar[playerid][v]) {
            gDeal_Qty[playerid] = v + 1;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurDealUI_Render(playerid);
            return 1;
        }
    }
    return 0;
}

// ========================= LOS SANTOS MONEY LAUNDRY NPC =========================

static KajurLaundry_SpawnVisual(slot)
{
    if (!gLaundryNPCs[slot][lnExists]) return 0;
    if (IsValidDynamicActor(gLaundryNPCs[slot][lnActor])) DestroyDynamicActor(gLaundryNPCs[slot][lnActor]);
    if (IsValidDynamic3DTextLabel(gLaundryNPCs[slot][lnLabel])) DestroyDynamic3DTextLabel(gLaundryNPCs[slot][lnLabel]);

    gLaundryNPCs[slot][lnActor] = CreateDynamicActor(113, gLaundryNPCs[slot][lnPos][0], gLaundryNPCs[slot][lnPos][1], gLaundryNPCs[slot][lnPos][2], gLaundryNPCs[slot][lnPos][3], 1, 100.0, gLaundryNPCs[slot][lnVW], gLaundryNPCs[slot][lnInt]);
    ApplyDynamicActorAnimation(gLaundryNPCs[slot][lnActor], "DEALER", "DEALER_IDLE", 4.1, 1, 0, 0, 0, 0);

    gLaundryNPCs[slot][lnLabel] = CreateDynamic3DTextLabel(
        sprintf("[MONEY LAUNDRY - %s]\n"WHITE"Potongan Cuci: "YELLOW"%d%%\n"GREEN"Tekan [L-ALT] "WHITE"atau "CYAN"/cuci", gLaundryNPCs[slot][lnName], LAUNDRY_FEE_PCT),
        COLOR_GREEN, gLaundryNPCs[slot][lnPos][0], gLaundryNPCs[slot][lnPos][1], gLaundryNPCs[slot][lnPos][2] + 1.05,
        9.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, gLaundryNPCs[slot][lnVW], gLaundryNPCs[slot][lnInt]);
    return 1;
}

static KajurLaundry_Nearest(playerid, Float:range = 3.8)
{
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);
    for (new i = 0; i < MAX_LAUNDRY_NPCS; i++) {
        if (gLaundryNPCs[i][lnExists] && gLaundryNPCs[i][lnInt] == intr && gLaundryNPCs[i][lnVW] == vw) {
            if (IsPlayerInRangeOfPoint(playerid, range, gLaundryNPCs[i][lnPos][0], gLaundryNPCs[i][lnPos][1], gLaundryNPCs[i][lnPos][2]))
                return i;
        }
    }
    return -1;
}

static KajurLaundry_OpenMenu(playerid)
{
    if (gLaundry_Busy[playerid])
        return SendErrorMessage(playerid, "Proses cuci uangmu masih berjalan!");

    new dirty = Inventory_Count(playerid, "Dirty Money");
    if (dirty < 100)
        return SendErrorMessage(playerid, "Kamu butuh minimal $100 Dirty Money untuk dicuci (Kamu punya: $%d).", dirty);

    new cleanAll = (dirty * (100 - LAUNDRY_FEE_PCT)) / 100;
    Dialog_Show(playerid, KajurLaundryDlg, DIALOG_STYLE_INPUT, "Money Laundry - Cuci Uang Kotor",
        ""WHITE"Uang Kotor (Dirty Money) kamu: "RED"%s\n"WHITE"Biaya Pencucian (Fee): "YELLOW"%d%%\n"WHITE"Jika cuci semua akan terima: "GREEN"%s Cash Bersih\n\n"WHITE"Masukkan nominal Dirty Money yang ingin dicuci (min $100, atau ketik "YELLOW"all"WHITE"):",
        "Cuci Uang", "Batal", FormatNumber(dirty), LAUNDRY_FEE_PCT, FormatNumber(cleanAll));
    return 1;
}

Dialog:KajurLaundryDlg(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (KajurLaundry_Nearest(playerid, 4.5) == -1 && AccountData[playerid][pAdmin] < 4)
        return SendErrorMessage(playerid, "Kamu terlalu jauh dari NPC Money Laundry.");

    new dirty = Inventory_Count(playerid, "Dirty Money");
    new amt = (!strcmp(inputtext, "all", true)) ? dirty : strval(inputtext);

    if (amt < 100 || amt > dirty)
        return SendErrorMessage(playerid, "Nominal tidak valid! Masukkan antara $100 sampai $%d.", dirty);

    gLaundry_Busy[playerid] = true;
    gLaundry_Amount[playerid] = amt;
    ApplyAnimation(playerid, "BD_FIRE", "wash_up", 4.1, 1, 0, 0, 0, 0, 1);
    ShowKajurToast(playerid, TOAST_INFO, "MENCUCI UANG...", sprintf("Memproses %s Dirty Money (6 detik)...", FormatNumber(amt)), 5500);
    SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s menyerahkan setumpuk uang kotor kepada broker pencuci uang.", ReturnName(playerid, 0, 1));

    if (gLaundry_Timer[playerid] != -1) KillTimer(gLaundry_Timer[playerid]);
    gLaundry_Timer[playerid] = SetTimerEx("KajurLaundry_Finish", 6000, false, "d", playerid);
    return 1;
}

forward KajurLaundry_Finish(playerid);
public KajurLaundry_Finish(playerid)
{
    gLaundry_Timer[playerid] = -1;
    if (!IsPlayerConnected(playerid) || !gLaundry_Busy[playerid]) return 0;

    gLaundry_Busy[playerid] = false;
    ClearAnimations(playerid, 1);

    new amt = gLaundry_Amount[playerid];
    gLaundry_Amount[playerid] = 0;

    if (Inventory_Count(playerid, "Dirty Money") < amt)
        return SendErrorMessage(playerid, "Dirty Money kamu tidak cukup saat proses selesai.");

    new clean = (amt * (100 - LAUNDRY_FEE_PCT)) / 100;
    Inventory_Remove(playerid, "Dirty Money", amt);
    GiveMoney(playerid, clean);

    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    SendServerMessage(playerid, "Cuci uang selesai! "RED"%s Dirty Money "WHITE"-> "GREEN"+%s Cash Bersih "WHITE"(Potongan %d%%).", FormatNumber(amt), FormatNumber(clean), LAUNDRY_FEE_PCT);
    ShowKajurToast(playerid, TOAST_SUCCESS, "UANG BERSIH DITERIMA", sprintf("+%s Cash Bersih (Fee %d%%)", FormatNumber(clean), LAUNDRY_FEE_PCT), 4500);
    return 1;
}

// ========================= DB LOADERS =========================

forward KajurDealer_DelayLoad();
public KajurDealer_DelayLoad()
{
    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_buyers`", "KajurBuyer_OnLoad");
    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_laundry`", "KajurLaundry_OnLoad");
    return 1;
}

forward KajurBuyer_OnLoad();
public KajurBuyer_OnLoad()
{
    // Spawn 8 default rotating Los Santos Street Buyers
    for (new i = 0; i < MAX_ACTIVE_BUYERS; i++) {
        KajurBuyer_SpawnRandomInSlot(i);
    }

    // Also load any custom admin-placed buyer spots into slots MAX_ACTIVE_BUYERS..
    new rows = cache_num_rows();
    for (new r = 0; r < rows && r < MAX_CUSTOM_BUYERS; r++) {
        new slot = MAX_ACTIVE_BUYERS + r;
        gActiveBuyers[slot][abExists] = true;
        gActiveBuyers[slot][abPoolIdx] = -1;
        cache_get_value_int(r, "id", gActiveBuyers[slot][abCustomSQLID]);
        gActiveBuyers[slot][abSkin] = gBuyerSkins[random(sizeof(gBuyerSkins))];
        gActiveBuyers[slot][abType] = random(sizeof(gBuyerTypes));
        gActiveBuyers[slot][abHotDrug] = random(3);
        gActiveBuyers[slot][abDemandLeft] = 999;
        cache_get_value_float(r, "x", gActiveBuyers[slot][abPos][0]);
        cache_get_value_float(r, "y", gActiveBuyers[slot][abPos][1]);
        cache_get_value_float(r, "z", gActiveBuyers[slot][abPos][2]);
        cache_get_value_float(r, "a", gActiveBuyers[slot][abPos][3]);
        cache_get_value_int(r, "interior", gActiveBuyers[slot][abInt]);
        cache_get_value_int(r, "vw", gActiveBuyers[slot][abVW]);
        KajurBuyer_RefreshVisual(slot);
    }
    printf("*** [GL:RP Street Market] %d rotating LS buyers + %d custom buyers loaded.", MAX_ACTIVE_BUYERS, rows);
    return 1;
}

forward KajurLaundry_OnLoad();
public KajurLaundry_OnLoad()
{
    new rows = cache_num_rows();
    // Temporary street alley Laundry NPC is retired by default now that Underground Washing Machines are live!
    // Admin can still manually spawn one via /addlaundry if needed.
    for (new r = 0; r < rows && r < MAX_LAUNDRY_NPCS; r++) {
        gLaundryNPCs[r][lnExists] = true;
        cache_get_value_int(r, "id", gLaundryNPCs[r][lnSQLID]);
        cache_get_value(r, "name", gLaundryNPCs[r][lnName], 32);
        cache_get_value_float(r, "x", gLaundryNPCs[r][lnPos][0]);
        cache_get_value_float(r, "y", gLaundryNPCs[r][lnPos][1]);
        cache_get_value_float(r, "z", gLaundryNPCs[r][lnPos][2]);
        cache_get_value_float(r, "a", gLaundryNPCs[r][lnPos][3]);
        cache_get_value_int(r, "interior", gLaundryNPCs[r][lnInt]);
        cache_get_value_int(r, "vw", gLaundryNPCs[r][lnVW]);
        KajurLaundry_SpawnVisual(r);
    }
    printf("*** [GL:RP Money Laundry] %d custom LS Laundry NPC(s) loaded (Primary: Underground Machines).", rows);
    return 1;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_buyers` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `name` VARCHAR(32) NOT NULL DEFAULT 'Street Buyer',\
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `a` FLOAT NOT NULL,\
            `interior` INT(11) NOT NULL DEFAULT 0, `vw` INT(11) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_laundry` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `name` VARCHAR(32) NOT NULL DEFAULT 'LS Laundromat',\
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `a` FLOAT NOT NULL,\
            `interior` INT(11) NOT NULL DEFAULT 0, `vw` INT(11) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    KajurDealUI_CreateGlobal();
    SetTimer("KajurDealer_DelayLoad", 2200, false);

    if (gBuyerRotateTimer != -1) KillTimer(gBuyerRotateTimer);
    gBuyerRotateTimer = SetTimer("KajurBuyer_RotateTick", 900000, true); // 15 min rotation

    print("[Green Line Module] LS Street Buyer NPCs (Side-Panel Volume UI) & Money Laundry loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gDeal_Open[playerid] = false;
    gDeal_Created[playerid] = false;
    g_KajurDealerUIOpen[playerid] = false;
    gDeal_BuyerIdx[playerid] = -1;
    gDeal_DrugSel[playerid] = 0;
    gDeal_Qty[playerid] = 1;
    gDeal_PlayerCD[playerid] = 0;
    gDeal_LastKeyTick[playerid] = 0;
    gLaundry_Busy[playerid] = false;
    gLaundry_Amount[playerid] = 0;
    gLaundry_Timer[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gDeal_Open[playerid]) KajurDealUI_Close(playerid, false);
    if (gLaundry_Timer[playerid] != -1) { KillTimer(gLaundry_Timer[playerid]); gLaundry_Timer[playerid] = -1; }
    gLaundry_Busy[playerid] = false;
    return 1;
}

forward KajurBadside_HasNearby(playerid);
public KajurBadside_HasNearby(playerid)
{
    if (KajurBuyer_Nearest(playerid, 3.2) != -1) return 1;
    if (KajurLaundry_Nearest(playerid, 3.8) != -1) return 1;
    return 0;
}

// Fast Shortcut Key [L-ALT] (KEY_WALK) or Android-Friendly [N] (KEY_NO) — zero typing!
hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 1;

    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT || Dialog_Opened(playerid) || gDeal_Open[playerid] || CallLocalFunction("KajurShort_IsBusy", "d", playerid))
        return 1;

    new bool:altPressed = ((newkeys & KEY_WALK) && !(oldkeys & KEY_WALK));
    new bool:nPressed   = ((newkeys & KEY_NO) && !(oldkeys & KEY_NO) && GetPlayerSpecialAction(playerid) != SPECIAL_ACTION_DUCK);

    if (altPressed || nPressed) {
        new tick = GetTickCount();
        if (tick - gDeal_LastKeyTick[playerid] < 400) return 1;

        new bidx = KajurBuyer_Nearest(playerid, 3.2);
        if (bidx != -1) {
            gDeal_LastKeyTick[playerid] = tick;
            KajurDealUI_Open(playerid, bidx);
            return 1;
        }

        if (CallLocalFunction("KajurWash_TryInteract", "d", playerid)) {
            gDeal_LastKeyTick[playerid] = tick;
            return 1;
        }

        if (CallLocalFunction("KajurBM_TryInteract", "d", playerid)) {
            gDeal_LastKeyTick[playerid] = tick;
            return 1;
        }

        if (CallLocalFunction("KajurDrop_TryInteract", "d", playerid)) {
            gDeal_LastKeyTick[playerid] = tick;
            return 1;
        }

        if (CallLocalFunction("KajurSup_TryInteract", "d", playerid)) {
            gDeal_LastKeyTick[playerid] = tick;
            return 1;
        }

        if (CallLocalFunction("KajurCS_TryInteract", "d", playerid)) {
            gDeal_LastKeyTick[playerid] = tick;
            return 1;
        }

        new lidx = KajurLaundry_Nearest(playerid, 3.8);
        if (lidx != -1) {
            gDeal_LastKeyTick[playerid] = tick;
            KajurLaundry_OpenMenu(playerid);
            return 1;
        }
    }
    return 1;
}

// ========================= COMMANDS =========================

CMD:jual(playerid, params[])
{
    if (!IsPlayerSpawned(playerid) || IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Turun dari kendaraan dulu untuk bertransaksi!");

    new bidx = KajurBuyer_Nearest(playerid, 3.5);
    if (bidx == -1)
        return SendErrorMessage(playerid, "Tidak ada Pembeli Jalanan (Street Buyer) di dekatmu! (Tips: tekan [L-ALT] di dekat pembeli).");

    KajurDealUI_Open(playerid, bidx);
    return 1;
}

CMD:jualbarham(playerid, params[])
    return cmd_jual(playerid, params);

CMD:cuci(playerid, params[])
{
    if (!IsPlayerSpawned(playerid) || IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Turun dari kendaraan dulu untuk mencuci uang!");

    if (CallLocalFunction("KajurWash_TryInteract", "d", playerid))
        return 1;

    if (KajurLaundry_Nearest(playerid, 4.0) == -1 && AccountData[playerid][pAdmin] < 4)
        return SendErrorMessage(playerid, "Kamu harus berada di dekat Mesin Cuci Underground atau NPC Money Laundry!");

    return KajurLaundry_OpenMenu(playerid);
}

CMD:laundry(playerid, params[])
    return cmd_cuci(playerid, params);

CMD:buyerlist(playerid, params[])
{
    if (CheckAdmin(playerid, 4)) return PermissionError(playerid);

    new body[1024], line[96];
    strcat(body, "Tipe\tLokasi Los Santos\tInfo\n");
    gBuyerListCnt[playerid] = 0;

    for (new i = 0; i < sizeof(gActiveBuyers) && gBuyerListCnt[playerid] < 24; i++) {
        if (!gActiveBuyers[i][abExists]) continue;
        new hotStr[12];
        if (gActiveBuyers[i][abHotDrug] == 0) hotStr = "Weed";
        else if (gActiveBuyers[i][abHotDrug] == 1) hotStr = "Meth";
        else hotStr = "Cocaine";

        new loc[24];
        format(loc, sizeof(loc), "%s", GetLocation(gActiveBuyers[i][abPos][0], gActiveBuyers[i][abPos][1], gActiveBuyers[i][abPos][2]));
        format(line, sizeof(line), ""YELLOW"Buyer #%d\t"WHITE"%s\t"GREEN"Hot: %s\n", i, loc, hotStr);
        strcat(body, line);
        gBuyerListMap[playerid][gBuyerListCnt[playerid]] = i;
        gBuyerListKind[playerid][gBuyerListCnt[playerid]] = 1;
        gBuyerListCnt[playerid]++;
    }

    for (new j = 0; j < MAX_LAUNDRY_NPCS && gBuyerListCnt[playerid] < 32; j++) {
        if (!gLaundryNPCs[j][lnExists]) continue;
        new loc[24];
        format(loc, sizeof(loc), "%s", GetLocation(gLaundryNPCs[j][lnPos][0], gLaundryNPCs[j][lnPos][1], gLaundryNPCs[j][lnPos][2]));
        format(line, sizeof(line), ""CYAN"Laundry #%d\t"WHITE"%s\t"GREEN"%s\n", j, loc, gLaundryNPCs[j][lnName]);
        strcat(body, line);
        gBuyerListMap[playerid][gBuyerListCnt[playerid]] = j;
        gBuyerListKind[playerid][gBuyerListCnt[playerid]] = 2;
        gBuyerListCnt[playerid]++;
    }

    Dialog_Show(playerid, KajurBuyerListDlg, DIALOG_STYLE_TABLIST_HEADERS, "Daftar NPC Buyer & Laundry (Klik = Teleport)", body, "Teleport", "Tutup");
    return 1;
}

Dialog:KajurBuyerListDlg(playerid, response, listitem, inputtext[])
{
    if (!response || listitem < 0 || listitem >= gBuyerListCnt[playerid]) return 1;
    new idx = gBuyerListMap[playerid][listitem];
    if (gBuyerListKind[playerid][listitem] == 1 && gActiveBuyers[idx][abExists]) {
        SetPlayerPos(playerid, gActiveBuyers[idx][abPos][0] + 1.2, gActiveBuyers[idx][abPos][1], gActiveBuyers[idx][abPos][2] + 0.3);
        SetPlayerInterior(playerid, gActiveBuyers[idx][abInt]);
        SetPlayerVirtualWorld(playerid, gActiveBuyers[idx][abVW]);
        SendServerMessage(playerid, "Teleport ke Street Buyer #%d. Tekan "YELLOW"[L-ALT] "WHITE"untuk buka panel deal!", idx);
    } else if (gBuyerListKind[playerid][listitem] == 2 && gLaundryNPCs[idx][lnExists]) {
        SetPlayerPos(playerid, gLaundryNPCs[idx][lnPos][0] + 1.2, gLaundryNPCs[idx][lnPos][1], gLaundryNPCs[idx][lnPos][2] + 0.3);
        SetPlayerInterior(playerid, gLaundryNPCs[idx][lnInt]);
        SetPlayerVirtualWorld(playerid, gLaundryNPCs[idx][lnVW]);
        SendServerMessage(playerid, "Teleport ke Money Laundry #%d (%s). Tekan "YELLOW"[L-ALT] "WHITE"atau /cuci!", idx, gLaundryNPCs[idx][lnName]);
    }
    return 1;
}

CMD:addbuyer(playerid, params[])
{
    if (CheckAdmin(playerid, 7)) return PermissionError(playerid);
    new freeSlot = -1;
    for (new i = MAX_ACTIVE_BUYERS; i < sizeof(gActiveBuyers); i++) {
        if (!gActiveBuyers[i][abExists]) { freeSlot = i; break; }
    }
    if (freeSlot == -1) return SendErrorMessage(playerid, "Slot custom buyer penuh.");

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);

    gActiveBuyers[freeSlot][abExists] = true;
    gActiveBuyers[freeSlot][abPoolIdx] = -1;
    gActiveBuyers[freeSlot][abSkin] = gBuyerSkins[random(sizeof(gBuyerSkins))];
    gActiveBuyers[freeSlot][abType] = random(sizeof(gBuyerTypes));
    gActiveBuyers[freeSlot][abHotDrug] = random(3);
    gActiveBuyers[freeSlot][abDemandLeft] = 999;
    gActiveBuyers[freeSlot][abPos][0] = x;
    gActiveBuyers[freeSlot][abPos][1] = y;
    gActiveBuyers[freeSlot][abPos][2] = z;
    gActiveBuyers[freeSlot][abPos][3] = a;
    gActiveBuyers[freeSlot][abInt] = GetPlayerInterior(playerid);
    gActiveBuyers[freeSlot][abVW] = GetPlayerVirtualWorld(playerid);
    KajurBuyer_RefreshVisual(freeSlot);

    new query[256];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_buyers` (`x`, `y`, `z`, `a`, `interior`, `vw`) VALUES ('%.4f', '%.4f', '%.4f', '%.4f', '%d', '%d')",
        x, y, z, a, gActiveBuyers[freeSlot][abInt], gActiveBuyers[freeSlot][abVW]);
    mysql_tquery(g_iHandle, query, "KajurBuyer_OnCreated", "d", freeSlot);
    SendServerMessage(playerid, "Custom Street Buyer #%d berhasil ditambahkan di posisimu!", freeSlot);
    return 1;
}

forward KajurBuyer_OnCreated(slot);
public KajurBuyer_OnCreated(slot)
{
    gActiveBuyers[slot][abCustomSQLID] = cache_insert_id();
    return 1;
}

CMD:delbuyer(playerid, params[])
{
    if (CheckAdmin(playerid, 7)) return PermissionError(playerid);
    new slot;
    if (sscanf(params, "d", slot)) return SendSyntaxMessage(playerid, "/delbuyer [id] (cek via /buyerlist)");
    if (slot < MAX_ACTIVE_BUYERS || slot >= sizeof(gActiveBuyers) || !gActiveBuyers[slot][abExists])
        return SendErrorMessage(playerid, "Hanya custom buyer (ID >= %d) yang bisa dihapus permanen.", MAX_ACTIVE_BUYERS);

    if (IsValidDynamicActor(gActiveBuyers[slot][abActor])) DestroyDynamicActor(gActiveBuyers[slot][abActor]);
    if (IsValidDynamic3DTextLabel(gActiveBuyers[slot][abLabel])) DestroyDynamic3DTextLabel(gActiveBuyers[slot][abLabel]);
    if (gActiveBuyers[slot][abCustomSQLID] > 0) {
        mysql_tquery(g_iHandle, sprintf("DELETE FROM `kajur_buyers` WHERE `id` = '%d'", gActiveBuyers[slot][abCustomSQLID]));
    }
    gActiveBuyers[slot][abExists] = false;
    SendServerMessage(playerid, "Custom Street Buyer #%d dihapus.", slot);
    return 1;
}

CMD:addlaundry(playerid, params[])
{
    if (CheckAdmin(playerid, 7)) return PermissionError(playerid);
    new name[32];
    if (sscanf(params, "S(LS Laundromat)[32]", name))
        return SendSyntaxMessage(playerid, "/addlaundry [nama NPC]");

    new freeSlot = -1;
    for (new i = 0; i < MAX_LAUNDRY_NPCS; i++) {
        if (!gLaundryNPCs[i][lnExists]) { freeSlot = i; break; }
    }
    if (freeSlot == -1) return SendErrorMessage(playerid, "Slot Money Laundry penuh.");

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);

    gLaundryNPCs[freeSlot][lnExists] = true;
    format(gLaundryNPCs[freeSlot][lnName], 32, "%s", name);
    gLaundryNPCs[freeSlot][lnPos][0] = x;
    gLaundryNPCs[freeSlot][lnPos][1] = y;
    gLaundryNPCs[freeSlot][lnPos][2] = z;
    gLaundryNPCs[freeSlot][lnPos][3] = a;
    gLaundryNPCs[freeSlot][lnInt] = GetPlayerInterior(playerid);
    gLaundryNPCs[freeSlot][lnVW] = GetPlayerVirtualWorld(playerid);
    KajurLaundry_SpawnVisual(freeSlot);

    new query[256];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_laundry` (`name`, `x`, `y`, `z`, `a`, `interior`, `vw`) VALUES ('%e', '%.4f', '%.4f', '%.4f', '%.4f', '%d', '%d')",
        name, x, y, z, a, gLaundryNPCs[freeSlot][lnInt], gLaundryNPCs[freeSlot][lnVW]);
    mysql_tquery(g_iHandle, query, "KajurLaundry_OnCreated", "d", freeSlot);
    SendServerMessage(playerid, "NPC Money Laundry #%d (%s) berhasil dibuat di posisimu!", freeSlot, name);
    return 1;
}

forward KajurLaundry_OnCreated(slot);
public KajurLaundry_OnCreated(slot)
{
    gLaundryNPCs[slot][lnSQLID] = cache_insert_id();
    return 1;
}

CMD:dellaundry(playerid, params[])
{
    if (CheckAdmin(playerid, 7)) return PermissionError(playerid);
    new slot;
    if (sscanf(params, "d", slot)) return SendSyntaxMessage(playerid, "/dellaundry [id] (cek via /buyerlist)");
    if (slot < 0 || slot >= MAX_LAUNDRY_NPCS || !gLaundryNPCs[slot][lnExists])
        return SendErrorMessage(playerid, "Laundry ID %d tidak ditemukan.", slot);

    if (IsValidDynamicActor(gLaundryNPCs[slot][lnActor])) DestroyDynamicActor(gLaundryNPCs[slot][lnActor]);
    if (IsValidDynamic3DTextLabel(gLaundryNPCs[slot][lnLabel])) DestroyDynamic3DTextLabel(gLaundryNPCs[slot][lnLabel]);
    if (gLaundryNPCs[slot][lnSQLID] > 0) {
        mysql_tquery(g_iHandle, sprintf("DELETE FROM `kajur_laundry` WHERE `id` = '%d'", gLaundryNPCs[slot][lnSQLID]));
    }
    gLaundryNPCs[slot][lnExists] = false;
    SendServerMessage(playerid, "Money Laundry #%d dihapus.", slot);
    return 1;
}
