/*==============================================================================
    Kajur Roleplay - KajurTab OS Widescreen Shell:
      1. Tablet Warga (/tablet, /tab, /bill, /tagihan) -> Pure Citizen OS
      2. Tablet Resto (/restotab, /kasir, /pos) -> Dedicated Mapped Resto Role
         (Human-run Restaurant like JOKS Lounge — NOT NPC Clothes/24-7 stores!)
      3. Tablet MDT (/mdt, /mdc) -> Strictly Goodside Factions On-Duty
         (Rendered by modules/kajur/tablet_mdt_ui.pwn)

    Distinctive Kajur Visual Craftsmanship (Anti-AI-Slop):
      - True Rounded Widescreen Tablet Chassis (LD_BEAT:chit bezel + Midnight-Navy
        screen + front camera lens medallion + home indicator bar)
      - 3-Layer Stacked Circular Spotlight Medallion (LD_POOL:ball + Live 3D Skin,
        3D Painted Vehicle, or 3D Restaurant Food/Item Preview)
      - Dynamic Role Accent Header & Ring Tint:
          Warga (#38BDF8) | Resto (#10B981) | LSPD (#0EA5E9)
          SAFD (#F43F5E)  | GOV (#F59E0B)   | SANEWS (#A855F7)
      - Strictly Isolated Roles: Unused sidebar slots auto-hide (zero tab clutter)
      - 100% Lazy PTDs (23 PTDs while open, 0 idle PTDs!) + Physical 3D Hand Prop
    Developer: hotwill
    Module: modules/kajur/tablet_core_ui.pwn
==============================================================================*/

#if defined _KAJUR_TABLET_CORE_INC
    #endinput
#endif
#define _KAJUR_TABLET_CORE_INC

#define KTAB_MODE_CIVILIAN      0
#define KTAB_MODE_RESTO         1
#define KTAB_MODE_POS           1
#define KTAB_MODE_LSPD          2
#define KTAB_MODE_MEDIC         3
#define KTAB_MODE_GOV           4
#define KTAB_MODE_NEWS          5

#define KTAB_MAX_GLOBAL         48
#define KTAB_NAV_COUNT          6
#define KTAB_ROW_COUNT          5
#define KTAB_ACT_COUNT          3
#define KTAB_POS_MAX_CART       5
#define KTAB_PROP_SLOT          8

// ========================= GLOBAL SHARED TABLET CHASSIS =========================

static Text:gKTab_G[KTAB_MAX_GLOBAL];
static gKTab_GCount = 0;

static Text:gKTab_BtnClose;
static Text:gKTab_NavBtn[KTAB_NAV_COUNT];
static Text:gKTab_RowBtn[KTAB_ROW_COUNT];
static Text:gKTab_ActBtn[KTAB_ACT_COUNT];
static Text:gKTab_BtnPrev;
static Text:gKTab_BtnNext;
static bool:gKTab_GCreated = false;

// ========================= LAZY PER-PLAYER DYNAMIC ELEMENTS (23 PTDs MAX) =========================

static PlayerText:gKTab_AccentBar[MAX_PLAYERS];
static PlayerText:gKTab_RingTint[MAX_PLAYERS];
static PlayerText:gKTab_HdrTitle[MAX_PLAYERS];
static PlayerText:gKTab_HdrRight[MAX_PLAYERS];
static PlayerText:gKTab_NavTxt[MAX_PLAYERS][KTAB_NAV_COUNT];
static PlayerText:gKTab_Spot3D[MAX_PLAYERS];
static PlayerText:gKTab_SpotTitle[MAX_PLAYERS];
static PlayerText:gKTab_SpotBody[MAX_PLAYERS];
static PlayerText:gKTab_RightHdr[MAX_PLAYERS];
static PlayerText:gKTab_RowTxt[MAX_PLAYERS][KTAB_ROW_COUNT];
static PlayerText:gKTab_PageTxt[MAX_PLAYERS];
static PlayerText:gKTab_ActTxt[MAX_PLAYERS][KTAB_ACT_COUNT];

// ========================= SHARED RUNTIME STATE (ACCESSIBLE BY MDT MODULE) =========================

new gKTab_Mode[MAX_PLAYERS] = {KTAB_MODE_CIVILIAN, ...};
new gKTab_Tab[MAX_PLAYERS] = {0, ...};
new gKTab_Page[MAX_PLAYERS] = {0, ...};
new gKTab_SelRow[MAX_PLAYERS] = {0, ...};
new gKTab_RowID[MAX_PLAYERS][KTAB_ROW_COUNT];
new gKTab_RowCount[MAX_PLAYERS] = {0, ...};
new gKTab_TotalItems[MAX_PLAYERS] = {0, ...};
new gKTab_OpenTick[MAX_PLAYERS] = {0, ...};

static bool:gKTab_BillShowHistory[MAX_PLAYERS] = {false, ...};
static bool:gKTab_BillOnlyAccess[MAX_PLAYERS] = {false, ...};
static bool:gKTab_PropAttached[MAX_PLAYERS] = {false, ...};
static bool:gKTab_NavVisible[MAX_PLAYERS][KTAB_NAV_COUNT];
static bool:gKTab_ActVisible[MAX_PLAYERS][KTAB_ACT_COUNT];
static gKTab_TransferTick[MAX_PLAYERS] = {0, ...};
static gKTab_911Tick[MAX_PLAYERS] = {0, ...};

// Mapped Resto POS State
static gKResto_CartSlot[MAX_PLAYERS][KTAB_POS_MAX_CART];
static gKResto_CartQty[MAX_PLAYERS][KTAB_POS_MAX_CART];
static gKResto_CartCount[MAX_PLAYERS] = {0, ...};
static gKResto_NearPIDs[MAX_PLAYERS][10];
static gKResto_NearCount[MAX_PLAYERS] = {0, ...};
static gKResto_SelNearPID[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};

// ========================= GLOBAL SHAPE HELPERS =========================

static KTab_AddSpr(Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (gKTab_GCount >= KTAB_MAX_GLOBAL) return -1;
    new idx = gKTab_GCount++;
    gKTab_G[idx] = TextDrawCreate(x, y, tex);
    TextDrawFont(gKTab_G[idx], 4);
    TextDrawTextSize(gKTab_G[idx], w, h);
    TextDrawAlignment(gKTab_G[idx], 1);
    TextDrawColor(gKTab_G[idx], col);
    TextDrawSetShadow(gKTab_G[idx], 0);
    TextDrawSetOutline(gKTab_G[idx], 0);
    return idx;
}

static KTab_AddTxt(Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKTab_GCount >= KTAB_MAX_GLOBAL) return -1;
    new idx = gKTab_GCount++;
    gKTab_G[idx] = TextDrawCreate(x, y, txt);
    TextDrawFont(gKTab_G[idx], font);
    TextDrawLetterSize(gKTab_G[idx], lx, ly);
    TextDrawAlignment(gKTab_G[idx], align);
    TextDrawColor(gKTab_G[idx], col);
    TextDrawSetShadow(gKTab_G[idx], 0);
    TextDrawSetOutline(gKTab_G[idx], 0);
    TextDrawSetProportional(gKTab_G[idx], 1);
    return idx;
}

static KTab_CreateGlobal()
{
    if (gKTab_GCreated) return 1;
    gKTab_GCount = 0;

    new const colRim    = 0x0E2B19EE;
    new const colBezel  = 0x07120BF8;
    new const colScreen = 0x07120BFA;
    new const colRail   = 0x07120BF2;
    new const colCard   = 0x0E2B19EE;

    // --- 1. Outer Metallic Rounded Bezel Rim (x=72..568, y=74..398) ---
    KTab_AddSpr( 68.0,  70.0, 26.0, 28.0, "LD_BEAT:chit",  colRim);
    KTab_AddSpr(546.0,  70.0, 26.0, 28.0, "LD_BEAT:chit",  colRim);
    KTab_AddSpr( 68.0, 374.0, 26.0, 28.0, "LD_BEAT:chit",  colRim);
    KTab_AddSpr(546.0, 374.0, 26.0, 28.0, "LD_BEAT:chit",  colRim);
    KTab_AddSpr( 81.0,  74.0, 478.0, 324.0, "LD_SPAC:white", colRim);
    KTab_AddSpr( 72.0,  84.0, 496.0, 304.0, "LD_SPAC:white", colRim);

    // --- 2. Tablet Matte Bezel Body (x=75..565, y=77..395) ---
    KTab_AddSpr( 71.0,  73.0, 22.0, 24.0, "LD_BEAT:chit",  colBezel);
    KTab_AddSpr(547.0,  73.0, 22.0, 24.0, "LD_BEAT:chit",  colBezel);
    KTab_AddSpr( 71.0, 375.0, 22.0, 24.0, "LD_BEAT:chit",  colBezel);
    KTab_AddSpr(547.0, 375.0, 22.0, 24.0, "LD_BEAT:chit",  colBezel);
    KTab_AddSpr( 82.0,  77.0, 476.0, 318.0, "LD_SPAC:white", colBezel);
    KTab_AddSpr( 75.0,  86.0, 490.0, 300.0, "LD_SPAC:white", colBezel);

    // --- 3. Left Front Camera Lens + Bottom Home Indicator Pill ---
    KTab_AddSpr( 81.0, 228.0,  9.5, 10.5, "LD_POOL:ball",  0x12261AFF);
    KTab_AddSpr( 83.2, 230.5,  5.0,  5.5, "LD_POOL:ball",  0x52FF2EAA);
    KTab_AddSpr(282.0, 388.5, 84.0,  2.6, "LD_SPAC:white", 0x4D7C5EAA);

    // --- 4. Inner Widescreen Glass Display (x=96..554, y=86..382) ---
    KTab_AddSpr( 96.0,  86.0, 458.0, 296.0, "LD_SPAC:white", colScreen);
    KTab_AddSpr( 96.0,  86.0, 458.0,  28.0, "LD_SPAC:white", 0x0E2B19E8);
    KTab_AddSpr( 96.0, 114.0, 458.0,   1.2, "LD_SPAC:white", 0x52FF2E44);

    // --- 5. Left Navigation Sidebar Rail (x=96..170, y=116..382) ---
    KTab_AddSpr( 96.0, 116.0,  74.0, 266.0, "LD_SPAC:white", colRail);
    KTab_AddSpr(170.0, 116.0,   1.0, 266.0, "LD_SPAC:white", 0x0E2B1966);

    // --- 6. Left Bento Spotlight Card + 3-Layer Circular Medallion Pedestal ---
    KTab_AddSpr(178.0, 122.0, 140.0, 252.0, "LD_SPAC:white", colCard);
    KTab_AddSpr(178.0, 122.0, 140.0,   1.5, "LD_SPAC:white", 0x52FF2E55);
    KTab_AddSpr(213.0, 132.0,  70.0,  74.0, "LD_POOL:ball",  0x0E2B19FF);
    KTab_AddSpr(218.0, 137.0,  60.0,  64.0, "LD_POOL:ball",  0x07120BFF);

    // --- 7. Right Interactive List & Action Deck (x=325..546, y=122..374) ---
    KTab_AddSpr(325.0, 122.0, 221.0, 252.0, "LD_SPAC:white", colCard);
    KTab_AddSpr(325.0, 122.0, 221.0,  18.0, "LD_SPAC:white", 0x22E6171E);
    KTab_AddSpr(325.0, 140.0, 221.0,   1.0, "LD_SPAC:white", 0x52FF2E44);
    KTab_AddSpr(325.0, 326.0, 221.0,   1.0, "LD_SPAC:white", 0x0E2B1966);

    // --- 8. Floating Circular Close Medallion (X) ---
    KTab_AddSpr(547.0,  66.0,  24.0,  26.0, "LD_POOL:ball",  0x52FF2ECC);
    gKTab_BtnClose = TextDrawCreate(549.0, 68.2, "LD_POOL:ball");
    TextDrawFont(gKTab_BtnClose, 4);
    TextDrawTextSize(gKTab_BtnClose, 20.0, 21.6);
    TextDrawColor(gKTab_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKTab_BtnClose, 1);
    KTab_AddTxt(559.0,  74.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    // --- 9. 6 Clickable Left Sidebar Nav Pill Hitboxes ---
    for (new n = 0; n < KTAB_NAV_COUNT; n++) {
        new Float:ny = 124.0 + float(n) * 41.0;
        gKTab_NavBtn[n] = TextDrawCreate(101.0, ny, "LD_SPAC:white");
        TextDrawFont(gKTab_NavBtn[n], 4);
        TextDrawTextSize(gKTab_NavBtn[n], 64.0, 33.0);
        TextDrawColor(gKTab_NavBtn[n], 0x0E2B19D8);
        TextDrawSetSelectable(gKTab_NavBtn[n], 1);
    }

    // --- 10. 5 Clickable Interactive List Row Hitboxes ---
    for (new r = 0; r < KTAB_ROW_COUNT; r++) {
        new Float:ry = 146.0 + float(r) * 31.0;
        gKTab_RowBtn[r] = TextDrawCreate(331.0, ry, "LD_SPAC:white");
        TextDrawFont(gKTab_RowBtn[r], 4);
        TextDrawTextSize(gKTab_RowBtn[r], 209.0, 26.0);
        TextDrawColor(gKTab_RowBtn[r], 0x07120BE6);
        TextDrawSetSelectable(gKTab_RowBtn[r], 1);
    }

    // --- 11. Pagination [<] [>] Pill Buttons ---
    gKTab_BtnPrev = TextDrawCreate(345.0, 305.5, "< PREV");
    TextDrawFont(gKTab_BtnPrev, 2);
    TextDrawLetterSize(gKTab_BtnPrev, 0.145, 0.72);
    TextDrawTextSize(gKTab_BtnPrev, 14.0, 36.0);
    TextDrawAlignment(gKTab_BtnPrev, 2);
    TextDrawColor(gKTab_BtnPrev, 0xE2E8F0FF);
    TextDrawUseBox(gKTab_BtnPrev, 1);
    TextDrawBoxColor(gKTab_BtnPrev, 0x0E2B19E8);
    TextDrawSetOutline(gKTab_BtnPrev, 0);
    TextDrawSetShadow(gKTab_BtnPrev, 0);
    TextDrawSetProportional(gKTab_BtnPrev, 1);
    TextDrawSetSelectable(gKTab_BtnPrev, 1);

    gKTab_BtnNext = TextDrawCreate(522.0, 305.5, "NEXT >");
    TextDrawFont(gKTab_BtnNext, 2);
    TextDrawLetterSize(gKTab_BtnNext, 0.145, 0.72);
    TextDrawTextSize(gKTab_BtnNext, 14.0, 36.0);
    TextDrawAlignment(gKTab_BtnNext, 2);
    TextDrawColor(gKTab_BtnNext, 0xE2E8F0FF);
    TextDrawUseBox(gKTab_BtnNext, 1);
    TextDrawBoxColor(gKTab_BtnNext, 0x0E2B19E8);
    TextDrawSetOutline(gKTab_BtnNext, 0);
    TextDrawSetShadow(gKTab_BtnNext, 0);
    TextDrawSetProportional(gKTab_BtnNext, 1);
    TextDrawSetSelectable(gKTab_BtnNext, 1);

    // --- 12. 3 Bottom Action Pill Buttons ---
    static const Float:actX[KTAB_ACT_COUNT] = { 331.0, 403.0, 475.0 };
    for (new a = 0; a < KTAB_ACT_COUNT; a++) {
        gKTab_ActBtn[a] = TextDrawCreate(actX[a], 335.0, "LD_SPAC:white");
        TextDrawFont(gKTab_ActBtn[a], 4);
        TextDrawTextSize(gKTab_ActBtn[a], 66.0, 29.0);
        TextDrawColor(gKTab_ActBtn[a], 0x16B81AEE);
        TextDrawSetSelectable(gKTab_ActBtn[a], 1);
    }

    gKTab_GCreated = true;
    return 1;
}

// ========================= SHARED RENDERING API (CORE + MDT) =========================

stock KTab_SetTheme(playerid, accentCol, const hdrTitle[], const hdrRight[])
{
    if (!g_KajurTabletOpen[playerid]) return 0;

    PlayerTextDrawColor(playerid, gKTab_AccentBar[playerid], accentCol);
    PlayerTextDrawShow(playerid, gKTab_AccentBar[playerid]);

    PlayerTextDrawColor(playerid, gKTab_RingTint[playerid], accentCol);
    PlayerTextDrawShow(playerid, gKTab_RingTint[playerid]);

    PlayerTextDrawSetString(playerid, gKTab_HdrTitle[playerid], hdrTitle);
    PlayerTextDrawShow(playerid, gKTab_HdrTitle[playerid]);

    PlayerTextDrawSetString(playerid, gKTab_HdrRight[playerid], hdrRight);
    PlayerTextDrawShow(playerid, gKTab_HdrRight[playerid]);
    return 1;
}

stock KTab_SetNavLabels(playerid, const n0[], const n1[], const n2[], const n3[], const n4[], const n5[])
{
    if (!g_KajurTabletOpen[playerid]) return 0;
    new labels[KTAB_NAV_COUNT][18];
    format(labels[0], 18, "%s", n0);
    format(labels[1], 18, "%s", n1);
    format(labels[2], 18, "%s", n2);
    format(labels[3], 18, "%s", n3);
    format(labels[4], 18, "%s", n4);
    format(labels[5], 18, "%s", n5);

    for (new i = 0; i < KTAB_NAV_COUNT; i++) {
        if (labels[i][0] == EOS) {
            gKTab_NavVisible[playerid][i] = false;
            TextDrawHideForPlayer(playerid, gKTab_NavBtn[i]);
            PlayerTextDrawHide(playerid, gKTab_NavTxt[playerid][i]);
            continue;
        }
        gKTab_NavVisible[playerid][i] = true;
        TextDrawShowForPlayer(playerid, gKTab_NavBtn[i]);
        new bool:active = (gKTab_Tab[playerid] == i);
        PlayerTextDrawColor(playerid, gKTab_NavTxt[playerid][i], active ? 0x52FF2EFF : 0xDCFCE7EE);
        PlayerTextDrawSetString(playerid, gKTab_NavTxt[playerid][i], active ? sprintf("~g~~h~> %s", labels[i]) : labels[i]);
        PlayerTextDrawShow(playerid, gKTab_NavTxt[playerid][i]);
    }
    return 1;
}

stock KTab_SetSpotlight(playerid, modelid, Float:rx, Float:ry, Float:rz, Float:zoom, col1, col2, const title[], const body[])
{
    if (!g_KajurTabletOpen[playerid]) return 0;

    PlayerTextDrawSetPreviewModel(playerid, gKTab_Spot3D[playerid], (modelid > 0) ? modelid : KTAB_ITEM_MODEL);
    PlayerTextDrawSetPreviewRot(playerid, gKTab_Spot3D[playerid], rx, ry, rz, zoom);
    if (col1 >= 0 && col2 >= 0) {
        PlayerTextDrawSetPreviewVehCol(playerid, gKTab_Spot3D[playerid], col1, col2);
    }
    PlayerTextDrawShow(playerid, gKTab_Spot3D[playerid]);

    PlayerTextDrawSetString(playerid, gKTab_SpotTitle[playerid], title);
    PlayerTextDrawShow(playerid, gKTab_SpotTitle[playerid]);

    PlayerTextDrawSetString(playerid, gKTab_SpotBody[playerid], body);
    PlayerTextDrawShow(playerid, gKTab_SpotBody[playerid]);
    return 1;
}

stock KTab_SetRightHeader(playerid, const hdr[])
{
    if (!g_KajurTabletOpen[playerid]) return 0;
    PlayerTextDrawSetString(playerid, gKTab_RightHdr[playerid], hdr);
    PlayerTextDrawShow(playerid, gKTab_RightHdr[playerid]);
    return 1;
}

stock KTab_SetRow(playerid, rowIdx, const label[], bool:selected, bool:visible)
{
    if (!g_KajurTabletOpen[playerid] || rowIdx < 0 || rowIdx >= KTAB_ROW_COUNT) return 0;
    if (!visible) {
        TextDrawHideForPlayer(playerid, gKTab_RowBtn[rowIdx]);
        PlayerTextDrawHide(playerid, gKTab_RowTxt[playerid][rowIdx]);
        return 1;
    }
    TextDrawShowForPlayer(playerid, gKTab_RowBtn[rowIdx]);
    PlayerTextDrawColor(playerid, gKTab_RowTxt[playerid][rowIdx], selected ? 0x52FF2EFF : 0xF1F5F9EE);
    PlayerTextDrawSetString(playerid, gKTab_RowTxt[playerid][rowIdx], selected ? sprintf("~g~~h~> %s", label) : label);
    PlayerTextDrawShow(playerid, gKTab_RowTxt[playerid][rowIdx]);
    return 1;
}

stock KTab_SetPageText(playerid, const txt[], bool:showArrows = true)
{
    if (!g_KajurTabletOpen[playerid]) return 0;
    PlayerTextDrawSetString(playerid, gKTab_PageTxt[playerid], txt);
    PlayerTextDrawShow(playerid, gKTab_PageTxt[playerid]);
    if (showArrows) {
        TextDrawShowForPlayer(playerid, gKTab_BtnPrev);
        TextDrawShowForPlayer(playerid, gKTab_BtnNext);
    } else {
        TextDrawHideForPlayer(playerid, gKTab_BtnPrev);
        TextDrawHideForPlayer(playerid, gKTab_BtnNext);
    }
    return 1;
}

stock KTab_SetAction(playerid, actIdx, const label[], textCol, bool:visible)
{
    if (!g_KajurTabletOpen[playerid] || actIdx < 0 || actIdx >= KTAB_ACT_COUNT) return 0;
    gKTab_ActVisible[playerid][actIdx] = visible;
    if (!visible) {
        TextDrawHideForPlayer(playerid, gKTab_ActBtn[actIdx]);
        PlayerTextDrawHide(playerid, gKTab_ActTxt[playerid][actIdx]);
        return 1;
    }
    TextDrawShowForPlayer(playerid, gKTab_ActBtn[actIdx]);
    PlayerTextDrawColor(playerid, gKTab_ActTxt[playerid][actIdx], textCol);
    PlayerTextDrawSetString(playerid, gKTab_ActTxt[playerid][actIdx], label);
    PlayerTextDrawShow(playerid, gKTab_ActTxt[playerid][actIdx]);
    return 1;
}

stock KTab_ClearRows(playerid)
{
    gKTab_RowCount[playerid] = 0;
    for (new i = 0; i < KTAB_ROW_COUNT; i++) {
        gKTab_RowID[playerid][i] = -1;
        KTab_SetRow(playerid, i, "", false, false);
    }
    return 1;
}

// ========================= PHYSICAL TABLET PROP HELPER =========================

static KTab_AttachProp(playerid)
{
    if (!IsPlayerConnected(playerid) || IsPlayerInAnyVehicle(playerid)) return 0;
    if (!IsPlayerAttachedObjectSlotUsed(playerid, KTAB_PROP_SLOT)) {
        SetPlayerAttachedObject(playerid, KTAB_PROP_SLOT, KTAB_ITEM_MODEL, 6, 0.12, 0.04, -0.02, -15.0, 85.0, 15.0, 0.55, 0.55, 0.55);
        gKTab_PropAttached[playerid] = true;
    }
    return 1;
}

static KTab_DetachProp(playerid)
{
    if (gKTab_PropAttached[playerid]) {
        if (IsPlayerConnected(playerid) && IsPlayerAttachedObjectSlotUsed(playerid, KTAB_PROP_SLOT)) {
            RemovePlayerAttachedObject(playerid, KTAB_PROP_SLOT);
        }
        gKTab_PropAttached[playerid] = false;
    }
    return 1;
}

// ==============================================================================
//   1. TABLET WARGA (PURE CITIZEN OS — ZERO MDT / ZERO POS CLUTTER!)
// ==============================================================================

static KTab_RenderCiv_Home(playerid)
{
    new cntPD = 0, cntMD = 0, cntGV = 0, cntResto = 0;
    foreach (new i : Player) {
        if (!IsPlayerConnected(i)) continue;
        if (PlayerData[i][pOnDuty]) {
            switch (GetFactionType(i)) {
                case FACTION_POLICE: cntPD++;
                case FACTION_MEDIC:  cntMD++;
                case FACTION_GOV, FACTION_SAGS: cntGV++;
            }
        }
        if (g_KajurRestoRank[i] > 0 && g_KajurRestoDuty[i]) cntResto++;
    }

    new unpaid = KajurBill_SyncCount(playerid);

    new spotBody[340];
    format(spotBody, sizeof(spotBody),
        "~w~Tunai: ~g~%s~n~~w~Bank: ~b~~h~%s~n~~w~Tagihan: %s%d Belum Lunas~n~~n~~b~~h~PETUGAS KOTA AKTIF~n~~b~~h~SAPD: ~w~%d   ~r~SAFD: ~w~%d~n~~y~GOV: ~w~%d    ~g~RESTO: ~w~%d",
        FormatNumber(GetMoney(playerid)),
        FormatNumber(PlayerData[playerid][pBankMoney]),
        (unpaid > 0) ? "~r~" : "~g~", unpaid,
        cntPD, cntMD, cntGV, cntResto
    );

    KTab_SetSpotlight(playerid, GetPlayerSkin(playerid), -6.0, 0.0, -18.0, 0.96, -1, -1,
        sprintf("~g~~h~%s", ReturnName(playerid, 0)), spotBody);

    KTab_SetRightHeader(playerid, "TABLET WARGA  -  MENU UTAMA");
    KTab_ClearRows(playerid);

    gKTab_RowCount[playerid] = 5;
    KTab_SetRow(playerid, 0, sprintf("Tagihan Masuk (%d Belum Lunas)", unpaid), (gKTab_SelRow[playerid] == 0), true);
    KTab_SetRow(playerid, 1, "Dompet Bank & Transfer Rekening", (gKTab_SelRow[playerid] == 1), true);
    KTab_SetRow(playerid, 2, "Dompet Dokumen (e-KTP / SIM / STNK)", (gKTab_SelRow[playerid] == 2), true);
    KTab_SetRow(playerid, 3, "Darurat 911 & GPS Resto / Garasi", (gKTab_SelRow[playerid] == 3), true);
    KTab_SetRow(playerid, 4, "Klaim Starter Pack Warga Baru", (gKTab_SelRow[playerid] == 4), true);

    KTab_SetPageText(playerid, "Pilih menu di atas atau klik tab kiri", false);
    KTab_SetAction(playerid, 0, "BUKA MENU", 0xFFFFFFFF, true);
    KTab_SetAction(playerid, 1, "BAYAR BILL", 0x86EFACFF, true);
    KTab_SetAction(playerid, 2, "REFRESH", 0xE2E8F0FF, true);
    return 1;
}

static KTab_RenderCiv_Billing(playerid)
{
    new bool:hist = gKTab_BillShowHistory[playerid];
    new offset = gKTab_Page[playerid] * KTAB_ROW_COUNT;

    new q[256];
    if (hist) {
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT COUNT(`id`) AS c FROM `kajur_invoices` WHERE `target_char_id` = %d AND `status` IN (1, 2)",
            PlayerData[playerid][pID]
        );
    } else {
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT COUNT(`id`) AS c FROM `kajur_invoices` WHERE `target_char_id` = %d AND `status` = 0",
            PlayerData[playerid][pID]
        );
    }
    new Cache:cRes = mysql_query(g_iHandle, q);
    new total = 0;
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "c", total);
    cache_delete(cRes);

    gKTab_TotalItems[playerid] = total;
    new maxPage = (total > 0) ? ((total - 1) / KTAB_ROW_COUNT) : 0;
    if (gKTab_Page[playerid] > maxPage) {
        gKTab_Page[playerid] = maxPage;
        offset = gKTab_Page[playerid] * KTAB_ROW_COUNT;
    }

    if (hist) {
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT `id`, `issuer_name`, `source_type`, `source_name`, `amount`, `reason`, `status` \
            FROM `kajur_invoices` WHERE `target_char_id` = %d AND `status` IN (1, 2) ORDER BY `id` DESC LIMIT %d, %d",
            PlayerData[playerid][pID], offset, KTAB_ROW_COUNT
        );
    } else {
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT `id`, `issuer_name`, `source_type`, `source_name`, `amount`, `reason`, `status` \
            FROM `kajur_invoices` WHERE `target_char_id` = %d AND `status` = 0 ORDER BY `id` DESC LIMIT %d, %d",
            PlayerData[playerid][pID], offset, KTAB_ROW_COUNT
        );
    }

    new Cache:res = mysql_query(g_iHandle, q);
    new rows = cache_num_rows();

    KTab_ClearRows(playerid);
    KTab_SetRightHeader(playerid, hist ? "RIWAYAT TAGIHAN LUNAS (PAID)" : "TAGIHAN MASUK BELUM LUNAS (UNPAID)");

    if (rows == 0) {
        cache_delete(res);
        KTab_SetSpotlight(playerid, 1212, -16.0, 0.0, -30.0, 0.95, -1, -1,
            hist ? "~g~~h~BELUM ADA RIWAYAT" : "~g~SEMUA LUNAS",
            sprintf("~w~Tunai: ~g~%s~n~~w~Bank: ~g~~h~%s~n~~n~~w~%s",
                FormatNumber(GetMoney(playerid)), FormatNumber(PlayerData[playerid][pBankMoney]),
                hist ? "Belum ada transaksi tercatat." : "Tidak ada tagihan aktif saat ini."));
        KTab_SetPageText(playerid, "Halaman 1 / 1  (0 data)", false);
        KTab_SetAction(playerid, 0, "", 0xFFFFFFFF, false);
        KTab_SetAction(playerid, 1, "", 0xFFFFFFFF, false);
        KTab_SetAction(playerid, 2, hist ? "LIHAT UNPAID" : "RIWAYAT LUNAS", 0xE2E8F0FF, true);
        return 1;
    }

    if (gKTab_SelRow[playerid] >= rows) gKTab_SelRow[playerid] = 0;
    gKTab_RowCount[playerid] = rows;

    new selId = 0, selAmt = 0, selSrcType = 0, selStat = 0;
    new selIssuer[MAX_PLAYER_NAME], selSrc[40], selReason[96];

    for (new i = 0; i < rows; i++) {
        new iid, amt, stype, st;
        new src[40], rsn[96], iss[MAX_PLAYER_NAME];
        cache_get_value_name_int(i, "id", iid);
        cache_get_value_name_int(i, "amount", amt);
        cache_get_value_name_int(i, "source_type", stype);
        cache_get_value_name_int(i, "status", st);
        cache_get_value_name(i, "source_name", src, sizeof(src));
        cache_get_value_name(i, "reason", rsn, sizeof(rsn));
        cache_get_value_name(i, "issuer_name", iss, sizeof(iss));

        gKTab_RowID[playerid][i] = iid;

        new shortSrc[20];
        KajurTab_SanitizeTD(src, shortSrc, sizeof(shortSrc));
        if (strlen(shortSrc) > 15) shortSrc[15] = EOS;

        new rowLbl[72];
        if (hist) {
            format(rowLbl, sizeof(rowLbl), "#%d %s - %s (%s)", iid, shortSrc, FormatNumber(amt), (st == KBILL_STATUS_BANK) ? "BANK" : "CASH");
        } else {
            format(rowLbl, sizeof(rowLbl), "#%d %s - ~g~%s", iid, shortSrc, FormatNumber(amt));
        }
        KTab_SetRow(playerid, i, rowLbl, (i == gKTab_SelRow[playerid]), true);

        if (i == gKTab_SelRow[playerid]) {
            selId = iid; selAmt = amt; selSrcType = stype; selStat = st;
            format(selIssuer, sizeof(selIssuer), "%s", iss);
            format(selSrc, sizeof(selSrc), "%s", src);
            format(selReason, sizeof(selReason), "%s", rsn);
        }
    }
    cache_delete(res);

    new sSrc[32], sRsn[56], sIss[24];
    KajurTab_SanitizeTD(selSrc, sSrc, sizeof(sSrc));
    KajurTab_SanitizeTD(selReason, sRsn, sizeof(sRsn));
    KajurTab_SanitizeTD(selIssuer, sIss, sizeof(sIss));
    if (strlen(sRsn) > 42) sRsn[42] = EOS;

    new mdl = 1212;
    switch (selSrcType) {
        case KBILL_SRC_LSPD:  mdl = 19777;
        case KBILL_SRC_MEDIC: mdl = 11738;
        case KBILL_SRC_RESTO: mdl = 2703;
    }

    new body[320];
    format(body, sizeof(body),
        "~w~Dari: ~g~~h~%s~n~~w~Petugas: ~w~%s~n~~w~Nominal: ~g~%s~n~~w~Ket: ~y~%s~n~~n~~w~Status: %s",
        sSrc, sIss, FormatNumber(selAmt), sRsn,
        (selStat == 0) ? "~r~BELUM LUNAS" : ((selStat == KBILL_STATUS_BANK) ? "~g~~h~LUNAS (BANK)" : "~g~LUNAS (CASH)")
    );
    KTab_SetSpotlight(playerid, mdl, -15.0, 0.0, -28.0, 0.95, -1, -1, sprintf("~g~~h~INVOICE #%d", selId), body);
    KTab_SetPageText(playerid, sprintf("Hal %d / %d  (%d tagihan)", gKTab_Page[playerid] + 1, maxPage + 1, total), (maxPage > 0));

    if (!hist) {
        KTab_SetAction(playerid, 0, "BAYAR CASH", 0x86EFACFF, true);
        KTab_SetAction(playerid, 1, "BAYAR BANK", 0x8EFF78FF, true);
        KTab_SetAction(playerid, 2, "RIWAYAT", 0xE2E8F0FF, true);
    } else {
        KTab_SetAction(playerid, 0, "", 0xFFFFFFFF, false);
        KTab_SetAction(playerid, 1, "", 0xFFFFFFFF, false);
        KTab_SetAction(playerid, 2, "TAGIHAN", 0xFDE047FF, true);
    }
    return 1;
}

static KTab_RenderCiv_Wallet(playerid)
{
    new body[300];
    format(body, sizeof(body),
        "~w~Uang Tunai:~n~~g~%s~n~~n~~w~Saldo Bank:~n~~g~~h~%s~n~~n~~w~No. Rekening:~n~~y~#%d",
        FormatNumber(GetMoney(playerid)),
        FormatNumber(PlayerData[playerid][pBankMoney]),
        PlayerData[playerid][pRekening]
    );
    KTab_SetSpotlight(playerid, 1212, -16.0, 0.0, -32.0, 0.92, -1, -1, "~g~~h~GL E-WALLET", body);
    KTab_SetRightHeader(playerid, "MUTASI 5 TRANSAKSI TABLET TERAKHIR");
    KTab_ClearRows(playerid);

    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `id`, `source_name`, `amount`, `status` FROM `kajur_invoices` \
        WHERE `target_char_id` = %d AND `status` IN (1, 2) ORDER BY `paid_at` DESC LIMIT 5",
        PlayerData[playerid][pID]
    );
    new Cache:res = mysql_query(g_iHandle, q);
    new rows = cache_num_rows();
    gKTab_RowCount[playerid] = rows;

    if (rows == 0) {
        KTab_SetRow(playerid, 0, "Belum ada mutasi transaksi tercatat", false, true);
    } else {
        for (new i = 0; i < rows; i++) {
            new amt, st, src[40], sSrc[18];
            cache_get_value_name_int(i, "amount", amt);
            cache_get_value_name_int(i, "status", st);
            cache_get_value_name(i, "source_name", src, sizeof(src));
            KajurTab_SanitizeTD(src, sSrc, sizeof(sSrc));
            if (strlen(sSrc) > 14) sSrc[14] = EOS;
            KTab_SetRow(playerid, i, sprintf("~r~-%s ~w~%s (%s)", FormatNumber(amt), sSrc, (st == 2) ? "BANK" : "CASH"), (i == gKTab_SelRow[playerid]), true);
        }
    }
    cache_delete(res);

    KTab_SetPageText(playerid, "Transfer cepat ke sesama rekening Bank", false);
    KTab_SetAction(playerid, 0, "TRANSFER BANK", 0x8EFF78FF, true);
    KTab_SetAction(playerid, 1, "CEK TAGIHAN", 0xFDE047FF, true);
    KTab_SetAction(playerid, 2, "REFRESH", 0xE2E8F0FF, true);
    return 1;
}

static KTab_RenderCiv_Docs(playerid)
{
    KTab_SetSpotlight(playerid, 1581, -14.0, 0.0, -28.0, 0.95, -1, -1, "~g~~h~DOKUMEN DIGITAL",
        sprintf("~w~Nama: ~g~~h~%s~n~~w~ID: ~y~SA%06d~n~~w~Level: ~g~%d~n~~n~~w~Pilih kartu di kanan~n~lalu klik BUKA KARTU.",
            ReturnName(playerid, 0), PlayerData[playerid][pID], PlayerData[playerid][pScore]));

    KTab_SetRightHeader(playerid, "DOMPET DOKUMEN & ASET KARAKTER");
    KTab_ClearRows(playerid);
    gKTab_RowCount[playerid] = 5;

    KTab_SetRow(playerid, 0, "Kartu Identitas (e-KTP Digital)", (gKTab_SelRow[playerid] == 0), true);
    KTab_SetRow(playerid, 1, "Kartu SIM & 9 Lisensi Resmi", (gKTab_SelRow[playerid] == 1), true);
    KTab_SetRow(playerid, 2, "Surat Kendaraan (STNK / BPKB)", (gKTab_SelRow[playerid] == 2), true);
    KTab_SetRow(playerid, 3, "Kartu Tanda Anggota (KTA Faksi)", (gKTab_SelRow[playerid] == 3), true);
    KTab_SetRow(playerid, 4, "Profil Lengkap & Garasi 3D", (gKTab_SelRow[playerid] == 4), true);

    KTab_SetPageText(playerid, "Pilih kartu lalu klik BUKA KARTU", false);
    KTab_SetAction(playerid, 0, "BUKA KARTU", 0x8EFF78FF, true);
    KTab_SetAction(playerid, 1, "GARASI 3D", 0x86EFACFF, true);
    KTab_SetAction(playerid, 2, "STATS SHEET", 0xE2E8F0FF, true);
    return 1;
}

static KTab_RenderCiv_City(playerid)
{
    // Direct GPS Directory: Mapped Resto + Airport Garasi Kota + Open Electronics/24-7 Shops + 911!
    KTab_ClearRows(playerid);
    KTab_SetRightHeader(playerid, "DARURAT 911 & GPS LOKASI PENTING");

    new elecBiz = -1, martBiz = -1;
    new Float:px, Float:py, Float:pz, Float:bestElecD = 99999.0, Float:bestMartD = 99999.0;
    GetPlayerPos(playerid, px, py, pz);
    for (new i = 0; i < MAX_BUSINESSES; i++) {
        if (!BusinessData[i][bizExists] || BusinessData[i][bizLocked] || BusinessData[i][bizSeal]) continue;
        new Float:bd = VectorSize(px - BusinessData[i][bizPos][0], py - BusinessData[i][bizPos][1], pz - BusinessData[i][bizPos][2]);
        if (BusinessData[i][bizType] == 8 && bd < bestElecD) { bestElecD = bd; elecBiz = i; }
        if (BusinessData[i][bizType] == 1 && bd < bestMartD) { bestMartD = bd; martBiz = i; }
    }

    new cleanResto[28];
    KajurTab_SanitizeTD(gKResto_Name, cleanResto, sizeof(cleanResto));

    new rows = 0;
    gKTab_RowID[playerid][rows] = -10; // Mapped Resto!
    KTab_SetRow(playerid, rows, sprintf("~g~[RESTO] ~w~%s", cleanResto), (gKTab_SelRow[playerid] == rows), true);
    rows++;

    gKTab_RowID[playerid][rows] = -11; // Airport Garasi Kota!
    KTab_SetRow(playerid, rows, "~g~~h~[GARKOT] ~w~Garasi Kota Bandara LS", (gKTab_SelRow[playerid] == rows), true);
    rows++;

    if (elecBiz != -1) {
        new bn[24]; KajurTab_StripColorTags(BusinessData[elecBiz][bizName], bn, sizeof(bn));
        gKTab_RowID[playerid][rows] = elecBiz;
        KTab_SetRow(playerid, rows, sprintf("~y~[ELEK] ~w~%s (Beli Tablet)", bn), (gKTab_SelRow[playerid] == rows), true);
        rows++;
    }
    if (martBiz != -1) {
        new bn[24]; KajurTab_StripColorTags(BusinessData[martBiz][bizName], bn, sizeof(bn));
        gKTab_RowID[playerid][rows] = martBiz;
        KTab_SetRow(playerid, rows, sprintf("~w~[24/7] %s", bn), (gKTab_SelRow[playerid] == rows), true);
        rows++;
    }
    gKTab_RowCount[playerid] = rows;
    if (gKTab_SelRow[playerid] >= rows) gKTab_SelRow[playerid] = 0;

    new selCode = gKTab_RowID[playerid][gKTab_SelRow[playerid]];
    if (selCode == -10) {
        new rDuty = 0;
        foreach (new p : Player) if (IsPlayerConnected(p) && g_KajurRestoRank[p] > 0 && g_KajurRestoDuty[p]) rDuty++;
        KTab_SetSpotlight(playerid, 2703, -15.0, 0.0, -28.0, 0.95, -1, -1, sprintf("~g~%s", cleanResto),
            sprintf("~w~Lokasi: ~y~%s~n~~w~Staf Duty: ~g~%d orang~n~~w~Stok Dapur: ~g~~h~%d~n~~n~~w~Restoran RP dilayani~n~langsung oleh warga!",
                GetLocation(gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2]), rDuty, gKResto_Stock));
    } else if (selCode == -11) {
        KTab_SetSpotlight(playerid, 468, -14.0, 0.0, -35.0, 1.05, 3, 1, "~g~~h~GARKOT BANDARA",
            "~w~Lokasi: ~y~LS Airport~n~~n~~w~Ambil motor Starter Pack~n~Sanchez atau simpan~n~kendaraan di /garkot!");
    } else if (selCode >= 0 && BusinessData[selCode][bizExists]) {
        new bn[28]; KajurTab_StripColorTags(BusinessData[selCode][bizName], bn, sizeof(bn));
        KTab_SetSpotlight(playerid, (BusinessData[selCode][bizType] == 8) ? KTAB_ITEM_MODEL : 1580, -15.0, 0.0, -28.0, 0.95, -1, -1,
            sprintf("~y~%s", bn),
            sprintf("~w~Lokasi: ~y~%s~n~~w~Stok: ~g~%d unit~n~~n~~w~Klik SET GPS untuk rute~n~atau tombol 911 darurat.",
                GetLocation(BusinessData[selCode][bizPos][0], BusinessData[selCode][bizPos][1], BusinessData[selCode][bizPos][2]),
                BusinessData[selCode][bizProducts]));
    }

    KTab_SetPageText(playerid, "Pilih lokasi -> SET GPS atau panggil 911", false);
    KTab_SetAction(playerid, 0, "SET GPS", 0x86EFACFF, (rows > 0));
    KTab_SetAction(playerid, 1, "911 POLISI", 0x8EFF78FF, true);
    KTab_SetAction(playerid, 2, "911 MEDIS", 0xFDA4AFFF, true);
    return 1;
}

// ==============================================================================
//   2. TABLET RESTO KASIR (DEDICATED MAPPED RESTAURANT ROLE ONLY!)
// ==============================================================================

static KResto_CartTotal(playerid)
{
    new total = 0, name[24], mdl, price;
    for (new i = 0; i < gKResto_CartCount[playerid]; i++) {
        if (KajurResto_GetMenuInfo(gKResto_CartSlot[playerid][i], name, sizeof(name), mdl, price)) {
            total += price * gKResto_CartQty[playerid][i];
        }
    }
    return total;
}

static KResto_BuildCartPayload(playerid, payload[], pLen, summary[], sLen)
{
    payload[0] = EOS;
    summary[0] = EOS;
    if (gKResto_CartCount[playerid] < 1) return 0;

    format(payload, pLen, "RESTO;");
    new name[24], mdl, price;
    for (new i = 0; i < gKResto_CartCount[playerid]; i++) {
        new sl = gKResto_CartSlot[playerid][i];
        new qt = gKResto_CartQty[playerid][i];
        format(payload, pLen, "%s%s%d:%d", payload, (i > 0) ? "," : "", sl, qt);

        if (KajurResto_GetMenuInfo(sl, name, sizeof(name), mdl, price)) {
            format(summary, sLen, "%s%s%dx %s", summary, (i > 0) ? ", " : "", qt, name);
        }
    }
    return 1;
}

static KResto_ScanNearbyBuyers(playerid)
{
    gKResto_NearCount[playerid] = 0;
    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);
    new pint = GetPlayerInterior(playerid), pvw = GetPlayerVirtualWorld(playerid);

    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !PlayerData[i][pLogged]) continue;
        if (i == playerid && AccountData[playerid][pAdmin] < 5) continue;
        if (GetPlayerInterior(i) != pint || GetPlayerVirtualWorld(i) != pvw) continue;
        if (IsPlayerInRangeOfPoint(i, 6.5, px, py, pz)) {
            if (gKResto_NearCount[playerid] < 10) {
                gKResto_NearPIDs[playerid][gKResto_NearCount[playerid]++] = i;
            }
        }
    }
    return gKResto_NearCount[playerid];
}

static KTab_RenderResto(playerid)
{
    new cleanResto[32];
    KajurTab_SanitizeTD(gKResto_Name, cleanResto, sizeof(cleanResto));

    KTab_SetTheme(playerid, 0x10B981FF, sprintf("RESTO KASIR  -  %s", cleanResto),
        sprintf("KAS: ~g~%s   ~w~STOK: ~y~%d", FormatNumber(gKResto_Vault), gKResto_Stock));
    // Strictly Resto Tabs only (slot 5 hidden!)
    KTab_SetNavLabels(playerid, "MENU RESTO", "KERANJANG", "PEMBELI", "DAPUR", "KAS & TIM", "");

    switch (gKTab_Tab[playerid]) {
        case 0: { // MENU RESTO
            KTab_ClearRows(playerid);
            new maxPage = (KRESTO_MENU_COUNT - 1) / KTAB_ROW_COUNT;
            if (gKTab_Page[playerid] > maxPage) gKTab_Page[playerid] = maxPage;
            new start = gKTab_Page[playerid] * KTAB_ROW_COUNT;

            KTab_SetRightHeader(playerid, "KATALOG MENU RESTO (KLIK -> +1 KERANJANG)");
            new shown = 0, selMdl = 2703, selPrice = 0;
            new selName[24]; format(selName, sizeof(selName), "Pilih Menu");

            for (new s = start; s < KRESTO_MENU_COUNT && shown < KTAB_ROW_COUNT; s++) {
                new n[24], m, p;
                if (KajurResto_GetMenuInfo(s, n, sizeof(n), m, p)) {
                    gKTab_RowID[playerid][shown] = s;
                    KTab_SetRow(playerid, shown, sprintf("%s  -  ~g~%s", n, FormatNumber(p)), (shown == gKTab_SelRow[playerid]), true);
                    if (shown == gKTab_SelRow[playerid]) {
                        selMdl = m; selPrice = p; format(selName, sizeof(selName), "%s", n);
                    }
                    shown++;
                }
            }
            gKTab_RowCount[playerid] = shown;
            gKTab_TotalItems[playerid] = KRESTO_MENU_COUNT;
            if (gKTab_SelRow[playerid] >= shown) gKTab_SelRow[playerid] = 0;

            new cartTot = KResto_CartTotal(playerid);
            KTab_SetSpotlight(playerid, selMdl, -16.0, 0.0, -28.0, 0.96, -1, -1, sprintf("~g~%s", selName),
                sprintf("~w~Harga: ~g~%s~n~~w~Stok Dapur: ~y~%d~n~~n~~g~~h~KERANJANG PESANAN~n~~w~Item: ~y~%d jenis~n~~w~Total: ~g~%s~n~~w~100%% masuk Kas Resto!",
                    FormatNumber(selPrice), gKResto_Stock, gKResto_CartCount[playerid], FormatNumber(cartTot)));
            KTab_SetPageText(playerid, sprintf("Hal %d / %d  (%d menu)", gKTab_Page[playerid] + 1, maxPage + 1, KRESTO_MENU_COUNT), (maxPage > 0));
            KTab_SetAction(playerid, 0, "+1 KERANJANG", 0x86EFACFF, (shown > 0));
            KTab_SetAction(playerid, 1, "TAGIH POS", 0x8EFF78FF, (gKResto_CartCount[playerid] > 0));
            KTab_SetAction(playerid, 2, "TAGIH CUSTOM", 0xFDE047FF, true);
        }
        case 1: { // KERANJANG
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "ISI KERANJANG PESANAN PEMBELI");
            new cnt = gKResto_CartCount[playerid];
            gKTab_RowCount[playerid] = cnt;
            if (cnt == 0) {
                KTab_SetRow(playerid, 0, "Keranjang kosong - tambah dari MENU RESTO", false, true);
            } else {
                new n[24], m, p;
                for (new i = 0; i < cnt; i++) {
                    if (KajurResto_GetMenuInfo(gKResto_CartSlot[playerid][i], n, sizeof(n), m, p)) {
                        KTab_SetRow(playerid, i, sprintf("%dx %s  -  ~g~%s", gKResto_CartQty[playerid][i], n, FormatNumber(p * gKResto_CartQty[playerid][i])),
                            (i == gKTab_SelRow[playerid]), true);
                    }
                }
            }
            new tot = KResto_CartTotal(playerid);
            KTab_SetSpotlight(playerid, 2703, -15.0, 0.0, -25.0, 0.95, -1, -1, "~g~TOTAL PESANAN",
                sprintf("~w~Jumlah Item: ~y~%d jenis~n~~w~Total Bayar: ~g~%s~n~~n~~w~Pembeli bayar CASH atau~n~BANK, makanan otomatis~n~masuk tas pembeli!",
                    cnt, FormatNumber(tot)));
            KTab_SetPageText(playerid, "Maksimal 5 jenis menu per nota", false);
            KTab_SetAction(playerid, 0, "TAGIH PEMBELI", 0x86EFACFF, (cnt > 0));
            KTab_SetAction(playerid, 1, "HAPUS BARIS", 0xFDA4AFFF, (cnt > 0));
            KTab_SetAction(playerid, 2, "KOSONGKAN", 0xE2E8F0FF, (cnt > 0));
        }
        case 2: { // PEMBELI TERDEKAT (Radius 6.5m)
            new ncnt = KResto_ScanNearbyBuyers(playerid);
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, sprintf("PEMBELI TERDEKAT (6.5M - %d WARGA)", ncnt));

            new shown = (ncnt > KTAB_ROW_COUNT) ? KTAB_ROW_COUNT : ncnt;
            gKTab_RowCount[playerid] = shown;
            if (shown == 0) {
                gKResto_SelNearPID[playerid] = INVALID_PLAYER_ID;
                KTab_SetRow(playerid, 0, "Tidak ada pembeli di dekat meja kasir", false, true);
                KTab_SetSpotlight(playerid, GetPlayerSkin(playerid), -6.0, 0.0, -18.0, 0.96, -1, -1, "~y~MENUNGGU PEMBELI",
                    "~w~Minta pembeli berdiri~n~di depan meja kasir~n~(maksimal 6.5 meter)~n~lalu klik SCAN ULANG.");
            } else {
                if (gKTab_SelRow[playerid] >= shown) gKTab_SelRow[playerid] = 0;
                for (new i = 0; i < shown; i++) {
                    new pid = gKResto_NearPIDs[playerid][i];
                    gKTab_RowID[playerid][i] = pid;
                    KTab_SetRow(playerid, i, sprintf("[ID:%d] %s", pid, ReturnName(pid, 0)), (i == gKTab_SelRow[playerid]), true);
                }
                new target = gKResto_NearPIDs[playerid][gKTab_SelRow[playerid]];
                gKResto_SelNearPID[playerid] = target;
                KTab_SetSpotlight(playerid, GetPlayerSkin(target), -6.0, 0.0, -18.0, 0.96, -1, -1,
                    sprintf("~g~%s", ReturnName(target, 0)),
                    sprintf("~w~Player ID: ~y~#%d~n~~w~Keranjang: ~g~%s~n~~n~~w~Klik TAGIH POS untuk~n~keranjang, atau CUSTOM~n~untuk paket catering!",
                        target, FormatNumber(KResto_CartTotal(playerid))));
            }
            KTab_SetPageText(playerid, "Pilih pembeli untuk kirim invoice", false);
            KTab_SetAction(playerid, 0, "TAGIH POS", 0x86EFACFF, (gKResto_SelNearPID[playerid] != INVALID_PLAYER_ID && gKResto_CartCount[playerid] > 0));
            KTab_SetAction(playerid, 1, "TAGIH CUSTOM", 0x8EFF78FF, (gKResto_SelNearPID[playerid] != INVALID_PLAYER_ID));
            KTab_SetAction(playerid, 2, "SCAN ULANG", 0xE2E8F0FF, true);
        }
        case 3: { // DAPUR & STOK RESTO
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "OPERASIONAL DAPUR & ROLE RESTO");

            new rName[16];
            KajurResto_GetRankName(g_KajurRestoRank[playerid], rName, sizeof(rName));
            new dutyCnt = 0;
            foreach (new p : Player) if (IsPlayerConnected(p) && g_KajurRestoRank[p] > 0 && g_KajurRestoDuty[p]) dutyCnt++;

            gKTab_RowCount[playerid] = 4;
            KTab_SetRow(playerid, 0, sprintf("Stok Dapur Tersedia: ~g~%d porsi", gKResto_Stock), (gKTab_SelRow[playerid] == 0), true);
            KTab_SetRow(playerid, 1, sprintf("Jabatan Kamu: ~y~RESTO - %s", rName), (gKTab_SelRow[playerid] == 1), true);
            KTab_SetRow(playerid, 2, sprintf("Status Kerja: %s", g_KajurRestoDuty[playerid] ? "~g~ON-DUTY" : "~r~OFF-DUTY"), (gKTab_SelRow[playerid] == 2), true);
            KTab_SetRow(playerid, 3, sprintf("Total Staf Resto On-Duty: ~g~~h~%d orang", dutyCnt), (gKTab_SelRow[playerid] == 3), true);

            KTab_SetSpotlight(playerid, 2768, -15.0, 0.0, -25.0, 0.95, -1, -1, "~g~DAPUR RESTO",
                sprintf("~w~Resto: ~g~~h~%s~n~~w~Stok: ~y~%d porsi~n~~w~Kas: ~g~%s~n~~n~~w~Klik MASAK +25 di area~n~dapur untuk restock!",
                    cleanResto, gKResto_Stock, FormatNumber(gKResto_Vault)));
            KTab_SetPageText(playerid, "Masak +25 porsi tersedia di area Resto", false);
            KTab_SetAction(playerid, 0, "MASAK +25", 0x86EFACFF, true);
            KTab_SetAction(playerid, 1, "TOGGLE DUTY", 0xFDE047FF, true);
            KTab_SetAction(playerid, 2, "GPS RESTO", 0x8EFF78FF, true);
        }
        case 4: { // KAS & TIM RESTO
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "RIWAYAT 5 INVOICE RESTO TERBARU");

            new q[224];
            mysql_format(g_iHandle, q, sizeof(q),
                "SELECT `id`, `target_name`, `amount`, `status` FROM `kajur_invoices` \
                WHERE `source_type` = %d ORDER BY `id` DESC LIMIT 5",
                KBILL_SRC_RESTO
            );
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();
            gKTab_RowCount[playerid] = rows;
            if (rows == 0) {
                KTab_SetRow(playerid, 0, "Belum ada transaksi Resto tercatat", false, true);
            } else {
                for (new i = 0; i < rows; i++) {
                    new iid, amt, st, tname[MAX_PLAYER_NAME];
                    cache_get_value_name_int(i, "id", iid);
                    cache_get_value_name_int(i, "amount", amt);
                    cache_get_value_name_int(i, "status", st);
                    cache_get_value_name(i, "target_name", tname, sizeof(tname));
                    gKTab_RowID[playerid][i] = iid;
                    new stTag[12];
                    format(stTag, sizeof(stTag), (st == 0) ? "~y~WAIT" : ((st == 1) ? "~g~CASH" : ((st == 2) ? "~g~~h~BANK" : "~r~VOID")));
                    KTab_SetRow(playerid, i, sprintf("#%d %s %s %s", iid, tname, FormatNumber(amt), stTag), (i == gKTab_SelRow[playerid]), true);
                }
            }
            cache_delete(res);

            KTab_SetSpotlight(playerid, 1212, -16.0, 0.0, -32.0, 0.92, -1, -1, "~g~BRANKAS RESTO",
                sprintf("~w~Resto: ~g~~h~%s~n~~w~Brankas: ~g~%s~n~~w~Stok: ~y~%d porsi~n~~n~~w~100%% pembayaran masuk~n~brankas. Owner/Manager~n~bisa TARIK KAS gaji!",
                    cleanResto, FormatNumber(gKResto_Vault), gKResto_Stock));
            KTab_SetPageText(playerid, "Owner/Manager tarik kas untuk gaji tim", false);
            KTab_SetAction(playerid, 0, "TARIK KAS", 0x86EFACFF, (g_KajurRestoRank[playerid] >= 4 || AccountData[playerid][pAdmin] >= 5));
            KTab_SetAction(playerid, 1, "BATAL BILL", 0xFDA4AFFF, (rows > 0));
            KTab_SetAction(playerid, 2, "TIM RESTO", 0x8EFF78FF, true);
        }
    }
    return 1;
}

// ========================= MASTER REFRESH ROUTER =========================

forward KajurTab_Refresh(playerid);
public KajurTab_Refresh(playerid)
{
    if (!g_KajurTabletOpen[playerid]) return 0;

    new hh, mm;
    gettime(hh, mm);

    if (gKTab_Mode[playerid] == KTAB_MODE_CIVILIAN) {
        KTab_SetTheme(playerid, 0x52FF2EFF, "TABLET WARGA  -  GREEN LINE OS",
            sprintf("%02d:%02d   ~g~%s  ~w~-  ~g~~h~%s", hh, mm, FormatNumber(GetMoney(playerid)), FormatNumber(PlayerData[playerid][pBankMoney])));

        // Pure 5 Citizen Tabs ONLY (slot 5 hidden — zero MDT/Resto mixing!)
        KTab_SetNavLabels(playerid, "HOME", "TAGIHAN", "WALLET", "DOKUMEN", "911 & GPS", "");

        switch (gKTab_Tab[playerid]) {
            case 0: KTab_RenderCiv_Home(playerid);
            case 1: KTab_RenderCiv_Billing(playerid);
            case 2: KTab_RenderCiv_Wallet(playerid);
            case 3: KTab_RenderCiv_Docs(playerid);
            case 4: KTab_RenderCiv_City(playerid);
        }
        return 1;
    }

    if (gKTab_Mode[playerid] == KTAB_MODE_RESTO) {
        KTab_RenderResto(playerid);
        return 1;
    }

    // Modes 2..5 (LSPD / MEDIC / GOV / NEWS MDT) delegated cleanly to tablet_mdt_ui.pwn!
    CallLocalFunction("KajurMDT_Render", "d", playerid);
    return 1;
}

// ========================= OPEN & CLOSE LIFECYCLE =========================

forward KajurTab_Close(playerid, bool:cancelSelect);
public KajurTab_Close(playerid, bool:cancelSelect)
{
    if (!g_KajurTabletOpen[playerid]) return 0;

    for (new i = 0; i < gKTab_GCount; i++) TextDrawHideForPlayer(playerid, gKTab_G[i]);
    TextDrawHideForPlayer(playerid, gKTab_BtnClose);
    TextDrawHideForPlayer(playerid, gKTab_BtnPrev);
    TextDrawHideForPlayer(playerid, gKTab_BtnNext);
    for (new n = 0; n < KTAB_NAV_COUNT; n++) TextDrawHideForPlayer(playerid, gKTab_NavBtn[n]);
    for (new r = 0; r < KTAB_ROW_COUNT; r++) TextDrawHideForPlayer(playerid, gKTab_RowBtn[r]);
    for (new a = 0; a < KTAB_ACT_COUNT; a++) TextDrawHideForPlayer(playerid, gKTab_ActBtn[a]);

    // Destroy ALL 23 lazy PlayerTextDraws (0 idle PTD leak!)
    if (gKTab_AccentBar[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_AccentBar[playerid]); gKTab_AccentBar[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKTab_RingTint[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_RingTint[playerid]);  gKTab_RingTint[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKTab_HdrTitle[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_HdrTitle[playerid]);  gKTab_HdrTitle[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKTab_HdrRight[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_HdrRight[playerid]);  gKTab_HdrRight[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKTab_Spot3D[playerid]    != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_Spot3D[playerid]);    gKTab_Spot3D[playerid]    = PlayerText:INVALID_TEXT_DRAW; }
    if (gKTab_SpotTitle[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_SpotTitle[playerid]); gKTab_SpotTitle[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKTab_SpotBody[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_SpotBody[playerid]);  gKTab_SpotBody[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKTab_RightHdr[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_RightHdr[playerid]);  gKTab_RightHdr[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKTab_PageTxt[playerid]   != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_PageTxt[playerid]);   gKTab_PageTxt[playerid]   = PlayerText:INVALID_TEXT_DRAW; }

    for (new n = 0; n < KTAB_NAV_COUNT; n++) {
        if (gKTab_NavTxt[playerid][n] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_NavTxt[playerid][n]); gKTab_NavTxt[playerid][n] = PlayerText:INVALID_TEXT_DRAW; }
    }
    for (new r = 0; r < KTAB_ROW_COUNT; r++) {
        if (gKTab_RowTxt[playerid][r] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_RowTxt[playerid][r]); gKTab_RowTxt[playerid][r] = PlayerText:INVALID_TEXT_DRAW; }
    }
    for (new a = 0; a < KTAB_ACT_COUNT; a++) {
        if (gKTab_ActTxt[playerid][a] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKTab_ActTxt[playerid][a]); gKTab_ActTxt[playerid][a] = PlayerText:INVALID_TEXT_DRAW; }
    }

    g_KajurTabletOpen[playerid] = false;
    gKTab_BillOnlyAccess[playerid] = false;
    KTab_DetachProp(playerid);

    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

static KTab_AllocPTDs(playerid)
{
    gKTab_AccentBar[playerid] = CreatePlayerTextDraw(playerid, 96.0, 86.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKTab_AccentBar[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKTab_AccentBar[playerid], 458.0, 3.0);
    PlayerTextDrawColor(playerid, gKTab_AccentBar[playerid], 0x52FF2EFF);

    gKTab_RingTint[playerid] = CreatePlayerTextDraw(playerid, 209.5, 128.5, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKTab_RingTint[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKTab_RingTint[playerid], 77.0, 81.0);
    PlayerTextDrawColor(playerid, gKTab_RingTint[playerid], 0x52FF2ECC);

    gKTab_HdrTitle[playerid] = CreatePlayerTextDraw(playerid, 104.0, 95.0, "TABLET WARGA");
    PlayerTextDrawFont(playerid, gKTab_HdrTitle[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKTab_HdrTitle[playerid], 0.21, 0.96);
    PlayerTextDrawColor(playerid, gKTab_HdrTitle[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetShadow(playerid, gKTab_HdrTitle[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKTab_HdrTitle[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKTab_HdrTitle[playerid], 1);

    gKTab_HdrRight[playerid] = CreatePlayerTextDraw(playerid, 542.0, 96.5, "00:00");
    PlayerTextDrawFont(playerid, gKTab_HdrRight[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKTab_HdrRight[playerid], 0.175, 0.86);
    PlayerTextDrawAlignment(playerid, gKTab_HdrRight[playerid], 3);
    PlayerTextDrawColor(playerid, gKTab_HdrRight[playerid], 0xDCFCE7FF);
    PlayerTextDrawSetShadow(playerid, gKTab_HdrRight[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKTab_HdrRight[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKTab_HdrRight[playerid], 1);

    for (new n = 0; n < KTAB_NAV_COUNT; n++) {
        new Float:ny = 135.5 + float(n) * 41.0;
        gKTab_NavTxt[playerid][n] = CreatePlayerTextDraw(playerid, 133.0, ny, "TAB");
        PlayerTextDrawFont(playerid, gKTab_NavTxt[playerid][n], 2);
        PlayerTextDrawLetterSize(playerid, gKTab_NavTxt[playerid][n], 0.145, 0.78);
        PlayerTextDrawAlignment(playerid, gKTab_NavTxt[playerid][n], 2);
        PlayerTextDrawColor(playerid, gKTab_NavTxt[playerid][n], 0xDCFCE7EE);
        PlayerTextDrawSetShadow(playerid, gKTab_NavTxt[playerid][n], 0);
        PlayerTextDrawSetOutline(playerid, gKTab_NavTxt[playerid][n], 0);
        PlayerTextDrawSetProportional(playerid, gKTab_NavTxt[playerid][n], 1);
    }

    gKTab_Spot3D[playerid] = CreatePlayerTextDraw(playerid, 217.0, 136.0, "_");
    PlayerTextDrawFont(playerid, gKTab_Spot3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKTab_Spot3D[playerid], 62.0, 66.0);
    PlayerTextDrawColor(playerid, gKTab_Spot3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKTab_Spot3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewModel(playerid, gKTab_Spot3D[playerid], KTAB_ITEM_MODEL);
    PlayerTextDrawSetPreviewRot(playerid, gKTab_Spot3D[playerid], -12.0, 0.0, -25.0, 0.95);

    gKTab_SpotTitle[playerid] = CreatePlayerTextDraw(playerid, 248.0, 211.0, "TITLE");
    PlayerTextDrawFont(playerid, gKTab_SpotTitle[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKTab_SpotTitle[playerid], 0.175, 0.86);
    PlayerTextDrawAlignment(playerid, gKTab_SpotTitle[playerid], 2);
    PlayerTextDrawColor(playerid, gKTab_SpotTitle[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetShadow(playerid, gKTab_SpotTitle[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKTab_SpotTitle[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKTab_SpotTitle[playerid], 1);

    // Crisp compact font size so Spotlight text NEVER clips or wraps badly!
    gKTab_SpotBody[playerid] = CreatePlayerTextDraw(playerid, 184.0, 227.0, "...");
    PlayerTextDrawFont(playerid, gKTab_SpotBody[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKTab_SpotBody[playerid], 0.148, 0.76);
    PlayerTextDrawTextSize(playerid, gKTab_SpotBody[playerid], 316.0, 145.0);
    PlayerTextDrawColor(playerid, gKTab_SpotBody[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetShadow(playerid, gKTab_SpotBody[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKTab_SpotBody[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKTab_SpotBody[playerid], 1);

    gKTab_RightHdr[playerid] = CreatePlayerTextDraw(playerid, 333.0, 126.0, "PANEL");
    PlayerTextDrawFont(playerid, gKTab_RightHdr[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKTab_RightHdr[playerid], 0.155, 0.78);
    PlayerTextDrawColor(playerid, gKTab_RightHdr[playerid], 0x52FF2EFF);
    PlayerTextDrawSetShadow(playerid, gKTab_RightHdr[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKTab_RightHdr[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKTab_RightHdr[playerid], 1);

    for (new r = 0; r < KTAB_ROW_COUNT; r++) {
        new Float:ry = 154.0 + float(r) * 31.0;
        gKTab_RowTxt[playerid][r] = CreatePlayerTextDraw(playerid, 337.0, ry, "-");
        PlayerTextDrawFont(playerid, gKTab_RowTxt[playerid][r], 1);
        PlayerTextDrawLetterSize(playerid, gKTab_RowTxt[playerid][r], 0.165, 0.82);
        PlayerTextDrawTextSize(playerid, gKTab_RowTxt[playerid][r], 537.0, 20.0);
        PlayerTextDrawColor(playerid, gKTab_RowTxt[playerid][r], 0xF1F5F9EE);
        PlayerTextDrawSetShadow(playerid, gKTab_RowTxt[playerid][r], 0);
        PlayerTextDrawSetOutline(playerid, gKTab_RowTxt[playerid][r], 0);
        PlayerTextDrawSetProportional(playerid, gKTab_RowTxt[playerid][r], 1);
    }

    gKTab_PageTxt[playerid] = CreatePlayerTextDraw(playerid, 434.0, 306.5, "Hal 1 / 1");
    PlayerTextDrawFont(playerid, gKTab_PageTxt[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKTab_PageTxt[playerid], 0.155, 0.76);
    PlayerTextDrawAlignment(playerid, gKTab_PageTxt[playerid], 2);
    PlayerTextDrawColor(playerid, gKTab_PageTxt[playerid], 0x86B896FF);
    PlayerTextDrawSetShadow(playerid, gKTab_PageTxt[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKTab_PageTxt[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKTab_PageTxt[playerid], 1);

    static const Float:actMidX[KTAB_ACT_COUNT] = { 364.0, 436.0, 508.0 };
    for (new a = 0; a < KTAB_ACT_COUNT; a++) {
        gKTab_ActTxt[playerid][a] = CreatePlayerTextDraw(playerid, actMidX[a], 344.5, "AKSI");
        PlayerTextDrawFont(playerid, gKTab_ActTxt[playerid][a], 2);
        PlayerTextDrawLetterSize(playerid, gKTab_ActTxt[playerid][a], 0.145, 0.76);
        PlayerTextDrawAlignment(playerid, gKTab_ActTxt[playerid][a], 2);
        PlayerTextDrawColor(playerid, gKTab_ActTxt[playerid][a], 0xFFFFFFFF);
        PlayerTextDrawSetShadow(playerid, gKTab_ActTxt[playerid][a], 0);
        PlayerTextDrawSetOutline(playerid, gKTab_ActTxt[playerid][a], 0);
        PlayerTextDrawSetProportional(playerid, gKTab_ActTxt[playerid][a], 1);
    }
    return 1;
}

forward KajurTab_Open(playerid, mode, startTab);
public KajurTab_Open(playerid, mode, startTab)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid)) return 0;
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime] > 0) {
        ShowKajurToast(playerid, TOAST_ERROR, "AKSES DIBLOKIR", "Tidak bisa membuka Tablet saat sekarat, diborgol, atau dipenjara!", 3500);
        return 0;
    }

    // Strictly Isolated Role Access Gates:
    //  1. Tablet Warga (Mode 0): Requires Kajur Tablet item (except Tab 1 Billing which is always open)
    //  2. Tablet Resto (Mode 1): Strictly Role Resto employees (On-Duty) or Admin Lv 5+
    //  3. Tablet MDT (Modes 2..5): Strictly Goodside Factions On-Duty or Admin Lv 5+
    new bool:billOnly = false;
    if (mode == KTAB_MODE_CIVILIAN && startTab == 1 && !KajurTab_HasDevice(playerid)) {
        billOnly = true;
    } else if (mode == KTAB_MODE_CIVILIAN && !KajurTab_HasDevice(playerid)) {
        ShowKajurToast(playerid, TOAST_WARNING, "BUTUH GL TABLET",
            "Kamu belum punya GL Tablet! Beli di Toko Elektronik ($350) atau ketik /bayar.", 5000);
        return 0;
    }

    if (mode == KTAB_MODE_RESTO) {
        if (g_KajurRestoRank[playerid] < 1 && AccountData[playerid][pAdmin] < 5) {
            ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS ROLE RESTO",
                sprintf("Tablet Kasir hanya untuk karyawan %s! Minta Owner/Admin /setresto.", gKResto_Name), 4500);
            return 0;
        }
        if (!g_KajurRestoDuty[playerid] && AccountData[playerid][pAdmin] < 5) {
            ShowKajurToast(playerid, TOAST_WARNING, "WAJIB RESTO ON-DUTY",
                "Ketik /restoduty terlebih dahulu sebelum menggunakan Tablet Kasir Resto!", 4000);
            return 0;
        }
    }

    if (mode >= KTAB_MODE_LSPD && mode <= KTAB_MODE_NEWS) {
        new ftype = GetFactionType(playerid);
        if (!PlayerData[playerid][pOnDuty] && AccountData[playerid][pAdmin] < 5) {
            ShowKajurToast(playerid, TOAST_ERROR, "WAJIB ON-DUTY", "Kamu harus On-Duty terlebih dahulu untuk mengakses Tablet MDT!", 4000);
            return 0;
        }
        if ((mode == KTAB_MODE_LSPD  && ftype != FACTION_POLICE) ||
            (mode == KTAB_MODE_MEDIC && ftype != FACTION_MEDIC) ||
            (mode == KTAB_MODE_GOV   && ftype != FACTION_GOV && ftype != FACTION_SAGS) ||
            (mode == KTAB_MODE_NEWS  && ftype != FACTION_NEWS)) {
            if (AccountData[playerid][pAdmin] < 5) {
                ShowKajurToast(playerid, TOAST_ERROR, "AKSES MDT DITOLAK", "Kamu tidak memiliki akses ke MDT divisi ini.", 4000);
                return 0;
            }
        }
    }

    if (!gKTab_GCreated) KTab_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 9);
    if (g_KajurTabletOpen[playerid]) KajurTab_Close(playerid, false);

    g_KajurTabletOpen[playerid] = true;
    gKTab_Mode[playerid] = mode;
    gKTab_Tab[playerid] = startTab;
    gKTab_Page[playerid] = 0;
    gKTab_SelRow[playerid] = 0;
    gKTab_BillOnlyAccess[playerid] = billOnly;
    gKTab_OpenTick[playerid] = GetTickCount();

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    KTab_AttachProp(playerid);

    for (new i = 0; i < gKTab_GCount; i++) TextDrawShowForPlayer(playerid, gKTab_G[i]);
    TextDrawShowForPlayer(playerid, gKTab_BtnClose);

    KTab_AllocPTDs(playerid);
    KajurTab_Refresh(playerid);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

forward KajurTab_OpenAutoMDT(playerid);
public KajurTab_OpenAutoMDT(playerid)
{
    new ftype = GetFactionType(playerid);
    switch (ftype) {
        case FACTION_POLICE: return KajurTab_Open(playerid, KTAB_MODE_LSPD, 0);
        case FACTION_MEDIC:  return KajurTab_Open(playerid, KTAB_MODE_MEDIC, 0);
        case FACTION_GOV, FACTION_SAGS: return KajurTab_Open(playerid, KTAB_MODE_GOV, 0);
        case FACTION_NEWS:   return KajurTab_Open(playerid, KTAB_MODE_NEWS, 0);
    }
    if (AccountData[playerid][pAdmin] >= 5) {
        Dialog_Show(playerid, KTabAdminMDT, DIALOG_STYLE_LIST, "Admin - Pilih Tablet MDT Divisi",
            LIGHTBLUE"1. SAPD / LSPD Police MDT\n"RED"2. SAFD / Medis EMS MDT\n"YELLOW"3. Government MDT\n"CYAN"4. SANews Studio MDT",
            "Buka", "Batal");
        return 1;
    }
    ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS FRAKSI GOODSIDE", "Tablet MDT hanya untuk SAPD, SAFD, Government & SANews.", 4000);
    return 0;
}

Dialog:KTabAdminMDT(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    KajurTab_Open(playerid, KTAB_MODE_LSPD + listitem, 0);
    return 1;
}

// ========================= CIVILIAN & RESTO DIALOG HANDLERS =========================

Dialog:KTabTransfer(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime] > 0)
        return ShowKajurToast(playerid, TOAST_ERROR, "TIDAK VALID", "Tidak bisa transfer dalam kondisi saat ini.", 3500);
    if (PlayerData[playerid][pRekening] == 0)
        return ShowKajurToast(playerid, TOAST_ERROR, "TANPA REKENING", "Kamu belum memiliki rekening bank (/newrek di Bank).", 3500);
    if (GetTickCount() - gKTab_TransferTick[playerid] < 3000)
        return ShowKajurToast(playerid, TOAST_WARNING, "TERLALU CEPAT", "Tunggu 3 detik sebelum transfer berikutnya.", 3000);

    new tgtStr[32], amtStr[24], targetid, amount;
    if (sscanf(inputtext, "s[32]s[24]", tgtStr, amtStr) || !IsNumeric(amtStr) || sscanf(tgtStr, "u", targetid))
        return ShowKajurToast(playerid, TOAST_ERROR, "FORMAT SALAH", "Format: [ID/Nama Player] [Nominal Angka Murni]", 3500);
    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || targetid == playerid || !SQL_IsCharacterLogged(targetid))
        return ShowKajurToast(playerid, TOAST_ERROR, "TARGET INVALID", "Player tujuan tidak valid atau belum login karakter.", 3500);
    if (PlayerData[targetid][pRekening] == 0)
        return ShowKajurToast(playerid, TOAST_ERROR, "TARGET TANPA REK", "Player tujuan belum memiliki rekening bank.", 3500);

    amount = strval(amtStr);
    if (amount < 1 || amount > PlayerData[playerid][pBankMoney])
        return ShowKajurToast(playerid, TOAST_ERROR, "SALDO KURANG", "Saldo rekening bank kamu tidak mencukupi.", 3500);
    if (amount > (2147483647 - PlayerData[targetid][pBankMoney]))
        return ShowKajurToast(playerid, TOAST_ERROR, "BATAS SALDO", "Nominal melebihi batas maksimal saldo bank penerima.", 3500);

    gKTab_TransferTick[playerid] = GetTickCount();
    PlayerData[playerid][pBankMoney] -= amount;
    PlayerData[targetid][pBankMoney] += amount;
    SQL_SaveCharacter(playerid);
    SQL_SaveCharacter(targetid);

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    PlayerPlaySound(targetid, 1057, 0.0, 0.0, 0.0);

    CallLocalFunction("KajurItemNotif_Push", "dsddd", playerid, "Transfer Bank", 1212, amount, 0);
    CallLocalFunction("KajurItemNotif_Push", "dsddd", targetid, "Transfer Masuk", 1212, amount, 1);

    ShowKajurToast(playerid, TOAST_SUCCESS, "TRANSFER SUKSES", sprintf("Transfer %s ke %s berhasil!", FormatNumber(amount), ReturnName(targetid, 0)), 4000);
    ShowKajurToast(targetid, TOAST_SUCCESS, "DANA MASUK BANK", sprintf("Terima transfer %s dari %s.", FormatNumber(amount), ReturnName(playerid, 0)), 4500);
    Log_Write("logs/transfer_log.txt", "[%s] [GLTAB] %s (CharID:%d) transferred %s -> %s (CharID:%d)",
        ReturnDate(), ReturnName(playerid, 0), PlayerData[playerid][pID], FormatNumber(amount), ReturnName(targetid, 0), PlayerData[targetid][pID]);
    return 1;
}

Dialog:KTab911Msg(playerid, response, listitem, inputtext[])
{
    new dtype = GetPVarInt(playerid, "KTab_911Type");
    DeletePVar(playerid, "KTab_911Type");
    if (!response) return 1;
    if (PlayerData[playerid][pMuted])
        return ShowKajurToast(playerid, TOAST_ERROR, "DIMUTE", "Kamu sedang terkena mute.", 3500);
    if (GetTickCount() - gKTab_911Tick[playerid] < 60000)
        return ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN 911", "Tunggu 60 detik sebelum mengirim panggilan darurat lagi.", 3500);

    gKTab_911Tick[playerid] = GetTickCount();
    new msg[80];
    format(msg, sizeof(msg), "%s", isnull(inputtext) ? "Butuh bantuan darurat segera!" : inputtext);
    KajurDispatch_Add(dtype, playerid, msg);
    ShowKajurToast(playerid, TOAST_SUCCESS, (dtype == KDISP_POLICE) ? "911 POLISI TERKIRIM" : "911 MEDIS TERKIRIM",
        "Panggilan darurat & lokasi GPS kamu telah masuk ke layar MDT Dispatch!", 5000);
    return 1;
}

static KResto_PromptSendCart(playerid, targetid)
{
    if (gKResto_CartCount[playerid] < 1) return 0;

    if (targetid != INVALID_PLAYER_ID && IsPlayerConnected(targetid)) {
        if (!IsPlayerNearPlayer(playerid, targetid, 6.5) && targetid != playerid)
            return ShowKajurToast(playerid, TOAST_ERROR, "TERLALU JAUH", "Pembeli harus berada dalam radius 6.5 meter dari kasir!", 3500);

        new payload[128], summary[96], total = KResto_CartTotal(playerid);
        KResto_BuildCartPayload(playerid, payload, sizeof(payload), summary, sizeof(summary));

        new invId = KajurBill_Create(playerid, targetid, KBILL_SRC_RESTO, 1, gKResto_Name, total, summary, payload);
        if (invId > 0) {
            gKResto_CartCount[playerid] = 0;
        }
        return 1;
    }

    new ncnt = KResto_ScanNearbyBuyers(playerid);
    if (ncnt < 1) {
        ShowKajurToast(playerid, TOAST_WARNING, "TIDAK ADA PEMBELI", "Tidak ada pembeli di sekitar kasir (radius 6.5m)!", 4000);
        return 0;
    }
    new list[512]; list[0] = EOS;
    for (new i = 0; i < ncnt; i++) {
        new pid = gKResto_NearPIDs[playerid][i];
        format(list, sizeof(list), "%s[ID:%d] %s\n", list, pid, ReturnName(pid, 0));
    }
    SetPVarInt(playerid, "KResto_SendMode", 1);
    Dialog_Show(playerid, KRestoPickBuyer, DIALOG_STYLE_LIST, "Pilih Pembeli - Kirim Nota Resto", list, "Kirim", "Batal");
    return 1;
}

Dialog:KRestoPickBuyer(playerid, response, listitem, inputtext[])
{
    new mode = GetPVarInt(playerid, "KResto_SendMode");
    DeletePVar(playerid, "KResto_SendMode");
    if (!response) return 1;
    if (listitem < 0 || listitem >= gKResto_NearCount[playerid]) return 1;

    new targetid = gKResto_NearPIDs[playerid][listitem];
    if (!IsPlayerConnected(targetid)) return 1;
    gKResto_SelNearPID[playerid] = targetid;

    if (mode == 1) {
        KResto_PromptSendCart(playerid, targetid);
    } else if (mode == 2) {
        Dialog_Show(playerid, KRestoCustomBill, DIALOG_STYLE_INPUT,
            sprintf("Tagihan Custom Resto -> %s", ReturnName(targetid, 0)),
            WHITE"Masukkan nominal dan keterangan pesanan:\n"YELLOW"Format: [Nominal] [Keterangan]\n"GREY"Contoh: 250 Paket Catering Event",
            "Kirim", "Batal");
    }
    return 1;
}

Dialog:KRestoCustomBill(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if ((g_KajurRestoRank[playerid] < 1 || !g_KajurRestoDuty[playerid]) && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_ERROR, "AKSES DITOLAK", "Kamu harus On-Duty Resto!", 3500);
    new targetid = gKResto_SelNearPID[playerid];
    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !SQL_IsCharacterLogged(targetid))
        return ShowKajurToast(playerid, TOAST_ERROR, "PEMBELI OFFLINE", "Pembeli tidak ditemukan.", 3500);
    if (!IsPlayerNearPlayer(playerid, targetid, 6.5) && targetid != playerid)
        return ShowKajurToast(playerid, TOAST_ERROR, "TERLALU JAUH", "Pembeli sudah menjauh (> 6.5 meter)!", 3500);

    new amtStr[24], reason[80];
    if (sscanf(inputtext, "s[24]s[80]", amtStr, reason) || !IsNumeric(amtStr))
        return ShowKajurToast(playerid, TOAST_ERROR, "FORMAT SALAH", "Format: [Nominal Angka] [Keterangan]", 3500);
    new amt = strval(amtStr);
    if (amt < 1 || amt > 10000)
        return ShowKajurToast(playerid, TOAST_ERROR, "BATAS NOMINAL", "Tagihan custom Resto antara $1 - $10,000.", 3500);

    KajurBill_Create(playerid, targetid, KBILL_SRC_RESTO, 1, gKResto_Name, amt, reason);
    return 1;
}

Dialog:KRestoWithdraw(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if ((g_KajurRestoRank[playerid] < 4 || !g_KajurRestoDuty[playerid]) && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_ERROR, "AKSES DITOLAK", "Hanya Manager/Owner Resto yang sedang On-Duty yang bisa menarik Kas!", 3500);
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pJailTime] > 0)
        return ShowKajurToast(playerid, TOAST_ERROR, "TIDAK VALID", "Tidak bisa menarik kas saat sekarat/diborgol/dipenjara!", 3500);
    if (!IsPlayerInRangeOfPoint(playerid, 35.0, gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2]) && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_ERROR, "DI LUAR RESTO", "Kamu harus berada di area Restoran!", 3500);
    if (isnull(inputtext) || !IsNumeric(inputtext))
        return ShowKajurToast(playerid, TOAST_ERROR, "INPUT INVALID", "Masukkan nominal angka murni!", 3500);

    new amt = strval(inputtext);
    if (amt < 1 || amt > gKResto_Vault)
        return ShowKajurToast(playerid, TOAST_ERROR, "NOMINAL INVALID", sprintf("Saldo brankas saat ini hanya %s.", FormatNumber(gKResto_Vault)), 3500);
    if (amt > (2147483647 - GetMoney(playerid)))
        return ShowKajurToast(playerid, TOAST_ERROR, "BATAS UANG", "Nominal melebihi batas uang tunai maksimal.", 3500);

    gKResto_Vault -= amt;
    KajurResto_SaveConfig();
    GiveMoney(playerid, amt);
    SQL_SaveCharacter(playerid);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "KAS DITARIK", sprintf("Berhasil menarik %s dari Brankas %s!", FormatNumber(amt), gKResto_Name), 4500);
    SendServerMessage(playerid, "[RESTO] Kamu menarik "GREEN"%s "WHITE"dari brankas "YELLOW"%s "WHITE"(sisa: "GREEN"%s"WHITE").", FormatNumber(amt), gKResto_Name, FormatNumber(gKResto_Vault));
    Log_Write("logs/kajur_billing.txt", "[%s] RESTO WITHDRAW by %s (CharID:%d, Rank:%d) | Amount: %s | RemVault: %s",
        ReturnDate(), ReturnName(playerid, 0), PlayerData[playerid][pID], g_KajurRestoRank[playerid], FormatNumber(amt), FormatNumber(gKResto_Vault));
    return 1;
}

// ========================= CLICK HANDLERS =========================

static KTab_HandleCivAction(playerid, actIdx)
{
    new tab = gKTab_Tab[playerid];
    new sr = gKTab_SelRow[playerid];

    switch (tab) {
        case 0: { // HOME
            if (actIdx == 0) {
                switch (sr) {
                    case 0: { gKTab_Tab[playerid] = 1; gKTab_Page[playerid] = 0; gKTab_SelRow[playerid] = 0; KajurTab_Refresh(playerid); }
                    case 1: { gKTab_Tab[playerid] = 2; gKTab_Page[playerid] = 0; gKTab_SelRow[playerid] = 0; KajurTab_Refresh(playerid); }
                    case 2: { gKTab_Tab[playerid] = 3; gKTab_Page[playerid] = 0; gKTab_SelRow[playerid] = 0; KajurTab_Refresh(playerid); }
                    case 3: { gKTab_Tab[playerid] = 4; gKTab_Page[playerid] = 0; gKTab_SelRow[playerid] = 0; KajurTab_Refresh(playerid); }
                    case 4: { cmd_starterpack(playerid, ""); }
                }
            } else if (actIdx == 1) {
                gKTab_Tab[playerid] = 1; gKTab_Page[playerid] = 0; gKTab_SelRow[playerid] = 0; KajurTab_Refresh(playerid);
            } else if (actIdx == 2) {
                KajurTab_Refresh(playerid);
            }
        }
        case 1: { // BILLING
            if (actIdx == 2) {
                gKTab_BillShowHistory[playerid] = !gKTab_BillShowHistory[playerid];
                gKTab_Page[playerid] = 0;
                gKTab_SelRow[playerid] = 0;
                KajurTab_Refresh(playerid);
            } else if (!gKTab_BillShowHistory[playerid] && sr >= 0 && sr < gKTab_RowCount[playerid]) {
                new invId = gKTab_RowID[playerid][sr];
                if (invId > 0) {
                    KajurBill_Pay(playerid, invId, (actIdx == 1));
                    KajurTab_Refresh(playerid);
                }
            }
        }
        case 2: { // WALLET
            if (actIdx == 0) {
                Dialog_Show(playerid, KTabTransfer, DIALOG_STYLE_INPUT, "Tablet Warga - Transfer Bank",
                    WHITE"Masukkan ID/Nama tujuan dan jumlah transfer dari rekening Bank:\n"YELLOW"Format: [ID/Nama] [Nominal]",
                    "Transfer", "Batal");
            } else if (actIdx == 1) {
                gKTab_Tab[playerid] = 1; gKTab_Page[playerid] = 0; gKTab_SelRow[playerid] = 0; KajurTab_Refresh(playerid);
            } else if (actIdx == 2) {
                KajurTab_Refresh(playerid);
            }
        }
        case 3: { // DOCUMENTS
            if (actIdx == 0) {
                if (sr >= 0 && sr <= 3) {
                    KajurTab_Close(playerid, false);
                    CallLocalFunction("KajurDoc_Open", "dddd", playerid, playerid, sr, -1);
                } else {
                    KajurTab_Close(playerid, false);
                    CallLocalFunction("KajurStats_Open", "dd", playerid, playerid);
                }
            } else if (actIdx == 1) {
                KajurTab_Close(playerid, false);
                CallLocalFunction("KajurGarage_Open", "d", playerid);
            } else if (actIdx == 2) {
                KajurTab_Close(playerid, false);
                CallLocalFunction("KajurStats_Open", "dd", playerid, playerid);
            }
        }
        case 4: { // 911 & GPS
            if (actIdx == 0 && sr >= 0 && sr < gKTab_RowCount[playerid]) {
                new code = gKTab_RowID[playerid][sr];
                if (code == -10) {
                    SetPlayerWaypoint(playerid, gKResto_Name, gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2]);
                    ShowKajurToast(playerid, TOAST_SUCCESS, "GPS RESTO AKTIF", sprintf("Rute dipasang ke %s!", gKResto_Name), 4000);
                } else if (code == -11) {
                    CallLocalFunction("KajurGarkot_SetWaypointDefault", "d", playerid);
                    ShowKajurToast(playerid, TOAST_SUCCESS, "GPS GARKOT AKTIF", "Rute dipasang ke Garasi Kota Bandara LS!", 4000);
                } else if (code >= 0 && BusinessData[code][bizExists]) {
                    SetPlayerWaypoint(playerid, BusinessData[code][bizName], BusinessData[code][bizPos][0], BusinessData[code][bizPos][1], BusinessData[code][bizPos][2]);
                    ShowKajurToast(playerid, TOAST_SUCCESS, "GPS TERPASANG", sprintf("Rute dipasang ke %s.", BusinessData[code][bizName]), 4000);
                }
            } else if (actIdx == 1) {
                SetPVarInt(playerid, "KTab_911Type", KDISP_POLICE);
                Dialog_Show(playerid, KTab911Msg, DIALOG_STYLE_INPUT, "911 Darurat - Panggil Polisi (SAPD)",
                    WHITE"Tuliskan situasi darurat singkat untuk dikirim ke MDT Dispatch SAPD:", "Kirim 911", "Batal");
            } else if (actIdx == 2) {
                SetPVarInt(playerid, "KTab_911Type", KDISP_MEDIC);
                Dialog_Show(playerid, KTab911Msg, DIALOG_STYLE_INPUT, "911 Darurat - Panggil Medis (SAFD)",
                    WHITE"Tuliskan kondisi medis/luka singkat untuk dikirim ke MDT Dispatch SAFD:", "Kirim 911", "Batal");
            }
        }
    }
    return 1;
}

static KTab_HandleRestoAction(playerid, actIdx)
{
    new tab = gKTab_Tab[playerid];
    new sr = gKTab_SelRow[playerid];

    switch (tab) {
        case 0: { // MENU RESTO
            if (actIdx == 0 && sr >= 0 && sr < gKTab_RowCount[playerid]) {
                new slot = gKTab_RowID[playerid][sr];
                new found = -1;
                for (new c = 0; c < gKResto_CartCount[playerid]; c++) {
                    if (gKResto_CartSlot[playerid][c] == slot) { found = c; break; }
                }
                if (found != -1) {
                    if (gKResto_CartQty[playerid][found] < 20) gKResto_CartQty[playerid][found]++;
                } else if (gKResto_CartCount[playerid] < KTAB_POS_MAX_CART) {
                    new c = gKResto_CartCount[playerid]++;
                    gKResto_CartSlot[playerid][c] = slot;
                    gKResto_CartQty[playerid][c] = 1;
                } else {
                    ShowKajurToast(playerid, TOAST_WARNING, "KERANJANG PENUH", "Maksimal 5 jenis menu per nota Resto.", 3000);
                }
                PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                KajurTab_Refresh(playerid);
            } else if (actIdx == 1) {
                KResto_PromptSendCart(playerid, INVALID_PLAYER_ID);
            } else if (actIdx == 2) {
                new ncnt = KResto_ScanNearbyBuyers(playerid);
                if (ncnt < 1) return ShowKajurToast(playerid, TOAST_WARNING, "TIDAK ADA PEMBELI", "Tidak ada warga di sekitar kasir (radius 6.5m)!", 3500);
                new list[512]; list[0] = EOS;
                for (new i = 0; i < ncnt; i++) format(list, sizeof(list), "%s[ID:%d] %s\n", list, gKResto_NearPIDs[playerid][i], ReturnName(gKResto_NearPIDs[playerid][i], 0));
                SetPVarInt(playerid, "KResto_SendMode", 2);
                Dialog_Show(playerid, KRestoPickBuyer, DIALOG_STYLE_LIST, "Pilih Pembeli - Tagihan Custom", list, "Pilih", "Batal");
            }
        }
        case 1: { // KERANJANG
            if (actIdx == 0) {
                KResto_PromptSendCart(playerid, INVALID_PLAYER_ID);
            } else if (actIdx == 1 && sr >= 0 && sr < gKResto_CartCount[playerid]) {
                for (new c = sr; c < gKResto_CartCount[playerid] - 1; c++) {
                    gKResto_CartSlot[playerid][c] = gKResto_CartSlot[playerid][c + 1];
                    gKResto_CartQty[playerid][c]  = gKResto_CartQty[playerid][c + 1];
                }
                gKResto_CartCount[playerid]--;
                gKTab_SelRow[playerid] = 0;
                KajurTab_Refresh(playerid);
            } else if (actIdx == 2) {
                gKResto_CartCount[playerid] = 0;
                KajurTab_Refresh(playerid);
            }
        }
        case 2: { // PEMBELI TERDEKAT
            new target = gKResto_SelNearPID[playerid];
            if (actIdx == 0 && target != INVALID_PLAYER_ID) {
                KResto_PromptSendCart(playerid, target);
                KajurTab_Refresh(playerid);
            } else if (actIdx == 1 && target != INVALID_PLAYER_ID) {
                Dialog_Show(playerid, KRestoCustomBill, DIALOG_STYLE_INPUT,
                    sprintf("Tagihan Custom Resto -> %s", ReturnName(target, 0)),
                    WHITE"Masukkan nominal dan keterangan pesanan:\n"YELLOW"Format: [Nominal] [Keterangan]",
                    "Kirim", "Batal");
            } else if (actIdx == 2) {
                KajurTab_Refresh(playerid);
            }
        }
        case 3: { // DAPUR
            if (actIdx == 0) {
                KajurResto_CookStock(playerid);
                KajurTab_Refresh(playerid);
            } else if (actIdx == 1) {
                cmd_restoduty(playerid, "");
                if (!g_KajurRestoDuty[playerid] && AccountData[playerid][pAdmin] < 5) KajurTab_Close(playerid, true);
                else KajurTab_Refresh(playerid);
            } else if (actIdx == 2) {
                SetPlayerCheckpoint(playerid, gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2], 4.0);
                ShowKajurToast(playerid, TOAST_SUCCESS, "GPS RESTO", sprintf("Rute dipasang ke %s!", gKResto_Name), 3500);
            }
        }
        case 4: { // KAS & TIM
            if (actIdx == 0) {
                if (g_KajurRestoRank[playerid] < 4 && AccountData[playerid][pAdmin] < 5)
                    return ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS MANAGER/OWNER", "Minimal Rank 4 (Manager) untuk menarik kas gaji!", 3500);
                Dialog_Show(playerid, KRestoWithdraw, DIALOG_STYLE_INPUT,
                    sprintf("Tarik Brankas %s", gKResto_Name),
                    sprintf(WHITE"Saldo Brankas Resto: "GREEN"%s\n\n"WHITE"Masukkan nominal yang ingin ditarik (untuk gaji staf/operasional):", FormatNumber(gKResto_Vault)),
                    "Tarik", "Batal");
            } else if (actIdx == 1 && sr >= 0 && sr < gKTab_RowCount[playerid]) {
                new iid = gKTab_RowID[playerid][sr];
                if (iid > 0) KajurBill_Cancel(playerid, iid);
                KajurTab_Refresh(playerid);
            } else if (actIdx == 2) {
                new Cache:res = mysql_query(g_iHandle, "SELECT `char_name`, `rank` FROM `kajur_resto_members` ORDER BY `rank` DESC LIMIT 20");
                new rows = cache_num_rows(), str[1200];
                format(str, sizeof(str), "Nama Pegawai\tJabatan\tStatus\n");
                for (new i = 0; i < rows; i++) {
                    new cn[24], rk, rn[16];
                    cache_get_value_name(i, "char_name", cn, sizeof(cn));
                    cache_get_value_name_int(i, "rank", rk);
                    KajurResto_GetRankName(rk, rn, sizeof(rn));
                    new bool:isOn = false;
                    foreach (new p : Player) {
                        if (IsPlayerConnected(p) && !strcmp(ReturnName(p, 0), cn, true)) { isOn = true; break; }
                    }
                    format(str, sizeof(str), "%s%s\tRESTO - %s\t%s\n", str, cn, rn, isOn ? GREEN"ONLINE" : GREY"OFFLINE");
                }
                cache_delete(res);
                if (!rows) strcat(str, "Belum ada pegawai\t-\t-\n");
                Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, sprintf("Daftar Tim - %s", gKResto_Name), str, "Tutup", "");
            }
        }
    }
    return 1;
}

forward KajurTab_OnClickTD(playerid, Text:clickedid);
public KajurTab_OnClickTD(playerid, Text:clickedid)
{
    if (!g_KajurTabletOpen[playerid]) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKTab_OpenTick[playerid] < 350) return 1;
        KajurTab_Close(playerid, false);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gKTab_BtnClose) {
        KajurTab_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    // Sidebar Nav Pills (Only visible slots respond — strictly isolated!)
    for (new n = 0; n < KTAB_NAV_COUNT; n++) {
        if (clickedid == gKTab_NavBtn[n]) {
            if (!gKTab_NavVisible[playerid][n]) return 1;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);

            if (gKTab_Mode[playerid] == KTAB_MODE_CIVILIAN && gKTab_BillOnlyAccess[playerid] && n != 1) {
                ShowKajurToast(playerid, TOAST_WARNING, "MODE TAGIHAN SAJA",
                    "Beli GL Tablet di Toko Elektronik ($350) untuk membuka fitur Tablet Warga lengkap!", 4000);
                return 1;
            }
            gKTab_Tab[playerid] = n;
            gKTab_Page[playerid] = 0;
            gKTab_SelRow[playerid] = 0;
            KajurTab_Refresh(playerid);
            return 1;
        }
    }

    // 5 Interactive List Rows
    for (new r = 0; r < KTAB_ROW_COUNT; r++) {
        if (clickedid == gKTab_RowBtn[r]) {
            if (r < gKTab_RowCount[playerid]) {
                gKTab_SelRow[playerid] = r;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                if (gKTab_Mode[playerid] >= KTAB_MODE_LSPD) {
                    CallLocalFunction("KajurMDT_OnRow", "dd", playerid, r);
                } else {
                    KajurTab_Refresh(playerid);
                }
            }
            return 1;
        }
    }

    // Pagination Prev / Next
    if (clickedid == gKTab_BtnPrev) {
        if (gKTab_Page[playerid] > 0) {
            gKTab_Page[playerid]--;
            gKTab_SelRow[playerid] = 0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurTab_Refresh(playerid);
        }
        return 1;
    }
    if (clickedid == gKTab_BtnNext) {
        new maxPage = (gKTab_TotalItems[playerid] > 0) ? ((gKTab_TotalItems[playerid] - 1) / KTAB_ROW_COUNT) : 0;
        if (gKTab_Page[playerid] < maxPage) {
            gKTab_Page[playerid]++;
            gKTab_SelRow[playerid] = 0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurTab_Refresh(playerid);
        }
        return 1;
    }

    // 3 Bottom Action Buttons
    for (new a = 0; a < KTAB_ACT_COUNT; a++) {
        if (clickedid == gKTab_ActBtn[a] && gKTab_ActVisible[playerid][a]) {
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            if (gKTab_Mode[playerid] == KTAB_MODE_CIVILIAN) KTab_HandleCivAction(playerid, a);
            else if (gKTab_Mode[playerid] == KTAB_MODE_RESTO) KTab_HandleRestoAction(playerid, a);
            else CallLocalFunction("KajurMDT_OnAct", "dd", playerid, a);
            return 1;
        }
    }
    return 1;
}

// ========================= SEPARATE ROLE COMMANDS =========================

// 1. Tablet Warga (Pure Citizen)
CMD:tablet(playerid, params[])
{
    if (g_KajurTabletOpen[playerid] && gKTab_Mode[playerid] == KTAB_MODE_CIVILIAN) {
        KajurTab_Close(playerid, true);
        return 1;
    }
    KajurTab_Open(playerid, KTAB_MODE_CIVILIAN, 0);
    return 1;
}
CMD:tab(playerid, params[]) return cmd_tablet(playerid, params);

CMD:bill(playerid, params[])
{
    if (g_KajurTabletOpen[playerid] && gKTab_Mode[playerid] == KTAB_MODE_CIVILIAN && gKTab_Tab[playerid] == 1) {
        KajurTab_Close(playerid, true);
        return 1;
    }
    KajurTab_Open(playerid, KTAB_MODE_CIVILIAN, 1);
    return 1;
}
CMD:tagihan(playerid, params[]) return cmd_bill(playerid, params);

// 2. Tablet Resto (Dedicated Mapped Resto Role)
CMD:restotab(playerid, params[])
{
    if (g_KajurTabletOpen[playerid] && gKTab_Mode[playerid] == KTAB_MODE_RESTO) {
        KajurTab_Close(playerid, true);
        return 1;
    }
    KajurTab_Open(playerid, KTAB_MODE_RESTO, 0);
    return 1;
}
CMD:kasir(playerid, params[]) return cmd_restotab(playerid, params);
CMD:pos(playerid, params[]) return cmd_restotab(playerid, params);

// 3. Tablet MDT (Strictly Goodside Factions On-Duty)
CMD:mdt(playerid, params[])
{
    if (g_KajurTabletOpen[playerid] && gKTab_Mode[playerid] >= KTAB_MODE_LSPD) {
        KajurTab_Close(playerid, true);
        return 1;
    }
    KajurTab_OpenAutoMDT(playerid);
    return 1;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KTab_CreateGlobal();
    print("[Green Line Module] Isolated GLTab Suite (Tablet Warga / Resto / MDT) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    g_KajurTabletOpen[playerid] = false;
    gKTab_PropAttached[playerid] = false;
    gKTab_BillShowHistory[playerid] = false;
    gKTab_BillOnlyAccess[playerid] = false;
    gKResto_CartCount[playerid] = 0;
    gKResto_NearCount[playerid] = 0;
    gKResto_SelNearPID[playerid] = INVALID_PLAYER_ID;
    gKTab_TransferTick[playerid] = 0;
    gKTab_911Tick[playerid] = 0;

    gKTab_AccentBar[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKTab_RingTint[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKTab_HdrTitle[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKTab_HdrRight[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKTab_Spot3D[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gKTab_SpotTitle[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKTab_SpotBody[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKTab_RightHdr[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKTab_PageTxt[playerid]   = PlayerText:INVALID_TEXT_DRAW;
    for (new n = 0; n < KTAB_NAV_COUNT; n++) {
        gKTab_NavTxt[playerid][n] = PlayerText:INVALID_TEXT_DRAW;
        gKTab_NavVisible[playerid][n] = false;
    }
    for (new r = 0; r < KTAB_ROW_COUNT; r++) gKTab_RowTxt[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
    for (new a = 0; a < KTAB_ACT_COUNT; a++) gKTab_ActTxt[playerid][a] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (g_KajurTabletOpen[playerid]) KajurTab_Close(playerid, false);
    KTab_DetachProp(playerid);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    if (g_KajurTabletOpen[playerid]) KajurTab_Close(playerid, true);
    return 1;
}

hook OnPlayerStateChange(playerid, newstate, oldstate)
{
    if (newstate == PLAYER_STATE_DRIVER || newstate == PLAYER_STATE_PASSENGER) {
        KTab_DetachProp(playerid);
    }
    return 1;
}

hook OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (g_KajurTabletOpen[playerid] && !Dialog_Opened(playerid)) {
        KajurTab_Refresh(playerid);
        gKTab_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}
