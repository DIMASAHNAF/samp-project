/*==============================================================================
    Kajur Roleplay - 3D Product Showcase Shop & Showroom Dealership 3D UI
    (#7 Toko 24/7, Restoran, Gas Mart, Ammu-Nation, Elektronik & GYM 3D Grid
     #8 Showroom Dealership 3D Turntable + Live Circular Paint Swatches!)
    Developer: hotwill
    Module: modules/kajur/shop_dealership_ui.pwn

    Distinctive Kajur Visual Craftsmanship (Anti-AI-Slop):
      - #7 Kajur 3D Shop: Rounded Midnight-Navy chassis, 5x2 Clickable 3D Item
        Showcase Grid + Right Stacked 3-Layer Circular Featured Spotlight
        Medallion + Instant 1-Tap [BELI SEKARANG] (stays open for multi-buy!).
        Delegates to exact authentic dialog_BusinessBuy purchase logic!
      - #8 Kajur Showroom 3D: Panoramic rounded showroom with Giant Stacked
        Circular Turntable Pedestal, live 360-degree Rotate [<] [>] buttons,
        8 Clickable Circular Paint Swatches (LD_POOL:ball) that paint the 3D
        preview AND spawn your purchased car in that exact color!
      - Zero idle PlayerTextDraws (100% lazy create-on-open, destroy-on-close!)
==============================================================================*/

#if defined _KAJUR_SHOPDEALER_INC
    #endinput
#endif
#define _KAJUR_SHOPDEALER_INC

// ==================== #7 3D SHOP SHOWCASE GLOBALS ====================
#define KSHOP_MAX_SLOTS     12
#define KSHOP_MAX_G         28

static Text:gKShop_G[KSHOP_MAX_G];
static gKShop_GCount = 0;
static Text:gKShop_BtnClose;
static Text:gKShop_BtnBuy;
static Text:gKShop_BtnBuyBank;
static bool:gKShop_GCreated = false;

static PlayerText:gKShop_PTD_Title[MAX_PLAYERS];
static PlayerText:gKShop_PTD_Sub[MAX_PLAYERS];
static PlayerText:gKShop_PTD_Slot3D[MAX_PLAYERS][KSHOP_MAX_SLOTS];
static PlayerText:gKShop_PTD_SlotLbl[MAX_PLAYERS][KSHOP_MAX_SLOTS];
static PlayerText:gKShop_PTD_Feat3D[MAX_PLAYERS];
static PlayerText:gKShop_PTD_FeatInfo[MAX_PLAYERS];

static bool:gKShop_Open[MAX_PLAYERS] = {false, ...};
static gKShop_BizID[MAX_PLAYERS] = {-1, ...};
static gKShop_Count[MAX_PLAYERS] = {0, ...};
static gKShop_Selected[MAX_PLAYERS] = {0, ...};
static gKShop_ItemModels[MAX_PLAYERS][KSHOP_MAX_SLOTS];
static gKShop_ItemPrices[MAX_PLAYERS][KSHOP_MAX_SLOTS];
static gKShop_ItemRealIdx[MAX_PLAYERS][KSHOP_MAX_SLOTS];
static gKShop_ItemNames[MAX_PLAYERS][KSHOP_MAX_SLOTS][28];
static gKShop_OpenTick[MAX_PLAYERS] = {0, ...};

// ==================== #8 SHOWROOM DEALERSHIP 3D GLOBALS ====================
#define KSHOW_MAX_CARS      24
#define KSHOW_SWATCHES      8
#define KSHOW_MAX_G         30

static Text:gKShow_G[KSHOW_MAX_G];
static gKShow_GCount = 0;
static Text:gKShow_BtnClose;
static Text:gKShow_BtnPrev;
static Text:gKShow_BtnNext;
static Text:gKShow_BtnRotL;
static Text:gKShow_BtnRotR;
static Text:gKShow_BtnBuy;
static Text:gKShow_BtnAdmin;
static Text:gKShow_Swatch[KSHOW_SWATCHES];
static bool:gKShow_GCreated = false;

static PlayerText:gKShow_PTD_Title[MAX_PLAYERS];
static PlayerText:gKShow_PTD_Veh3D[MAX_PLAYERS];
static PlayerText:gKShow_PTD_Spec[MAX_PLAYERS];
static PlayerText:gKShow_PTD_Counter[MAX_PLAYERS];

static bool:gKShow_Open[MAX_PLAYERS] = {false, ...};
static gKShow_DealerID[MAX_PLAYERS] = {-1, ...};
static gKShow_CarCount[MAX_PLAYERS] = {0, ...};
static gKShow_CarIdx[MAX_PLAYERS] = {0, ...};
static gKShow_CarDBID[MAX_PLAYERS][KSHOW_MAX_CARS];
static gKShow_CarModel[MAX_PLAYERS][KSHOW_MAX_CARS];
static gKShow_CarPrice[MAX_PLAYERS][KSHOW_MAX_CARS];
static gKShow_ColorIdx[MAX_PLAYERS] = {2, ...}; // Default Kajur Ocean Blue!
static Float:gKShow_RotZ[MAX_PLAYERS] = {-38.0, ...};
static gKShow_OpenTick[MAX_PLAYERS] = {0, ...};

// 8 Curated SA-MP Vehicle Paint Swatches (SA-MP Color ID + Visual RGBA)
static const gKShow_PaintID[KSHOW_SWATCHES]  = { 0,          1,          79,         93,         3,          6,          86,         149        };
static const gKShow_PaintHex[KSHOW_SWATCHES] = { 0x12261AFF, 0xF8FAFCFF, 0x16B81AFF, 0x52FF2EFF, 0xDC2626FF, 0xFACC15FF, 0x16A34AFF, 0x7C3AEDFF };

// ==================== SHAPE HELPERS ====================

static KS_AddSpr(Text:arr[], &cnt, maxc, Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (cnt >= maxc) return -1;
    new idx = cnt++;
    arr[idx] = TextDrawCreate(x, y, tex);
    TextDrawFont(arr[idx], 4);
    TextDrawTextSize(arr[idx], w, h);
    TextDrawAlignment(arr[idx], 1);
    TextDrawColor(arr[idx], col);
    TextDrawSetShadow(arr[idx], 0);
    TextDrawSetOutline(arr[idx], 0);
    return idx;
}

static KS_AddTxt(Text:arr[], &cnt, maxc, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (cnt >= maxc) return -1;
    new idx = cnt++;
    arr[idx] = TextDrawCreate(x, y, txt);
    TextDrawFont(arr[idx], font);
    TextDrawLetterSize(arr[idx], lx, ly);
    TextDrawAlignment(arr[idx], align);
    TextDrawColor(arr[idx], col);
    TextDrawSetShadow(arr[idx], 0);
    TextDrawSetOutline(arr[idx], 0);
    TextDrawSetProportional(arr[idx], 1);
    return idx;
}

// ==============================================================================
//   #7 KAJUR 3D PRODUCT SHOWCASE SHOP UI
// ==============================================================================

static KShop_CreateGlobal()
{
    if (gKShop_GCreated) return 1;
    gKShop_GCount = 0;

    new const colRim = 0x0E2B19F0;
    new const colBg  = 0x07120BF6;

    // 1. Rounded Main Shop Chassis (x=116..524, y=104..342)
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 112.0, 100.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 502.0, 100.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 112.0, 318.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 502.0, 318.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 125.0, 104.0, 390.0, 238.0, "LD_SPAC:white", colRim);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 116.0, 114.0, 408.0, 218.0, "LD_SPAC:white", colRim);

    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 115.0, 103.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 503.0, 103.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 115.0, 319.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 503.0, 319.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 126.0, 106.0, 388.0, 234.0, "LD_SPAC:white", colBg);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 118.0, 115.0, 404.0, 216.0, "LD_SPAC:white", colBg);

    // Top Accent + Header Divider + Vertical Split before Featured Column
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 128.0, 108.0, 384.0, 2.5, "LD_SPAC:white", 0x22E617FF);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 128.0, 136.0, 384.0, 1.0, "LD_SPAC:white", 0x52FF2E44);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 380.0, 144.0,   1.2, 184.0, "LD_SPAC:white", 0x52FF2E33);

    // Right Featured Spotlight Stacked 3-Layer Circular Medallion (cx=450, cy=196)
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 412.0, 156.0, 76.0, 82.0, "LD_POOL:ball", 0x52FF2E48);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 416.5, 160.8, 67.0, 72.4, "LD_POOL:ball", 0x0E2B19F0);
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 421.0, 165.5, 58.0, 63.0, "LD_POOL:ball", 0x07120BFF);

    // Dual Payment Pill Buttons on Bottom-Right: [CASH] & [BANK]
    gKShop_BtnBuy = TextDrawCreate(420.0, 306.5, "CASH");
    TextDrawFont(gKShop_BtnBuy, 2);
    TextDrawLetterSize(gKShop_BtnBuy, 0.165, 0.82);
    TextDrawTextSize(gKShop_BtnBuy, 16.0, 52.0);
    TextDrawAlignment(gKShop_BtnBuy, 2);
    TextDrawColor(gKShop_BtnBuy, 0xFFFFFFFF);
    TextDrawUseBox(gKShop_BtnBuy, 1);
    TextDrawBoxColor(gKShop_BtnBuy, 0x15803DF8);
    TextDrawSetOutline(gKShop_BtnBuy, 0);
    TextDrawSetShadow(gKShop_BtnBuy, 0);
    TextDrawSetProportional(gKShop_BtnBuy, 1);
    TextDrawSetSelectable(gKShop_BtnBuy, 1);

    gKShop_BtnBuyBank = TextDrawCreate(480.0, 306.5, "BANK");
    TextDrawFont(gKShop_BtnBuyBank, 2);
    TextDrawLetterSize(gKShop_BtnBuyBank, 0.165, 0.82);
    TextDrawTextSize(gKShop_BtnBuyBank, 16.0, 52.0);
    TextDrawAlignment(gKShop_BtnBuyBank, 2);
    TextDrawColor(gKShop_BtnBuyBank, 0xFFFFFFFF);
    TextDrawUseBox(gKShop_BtnBuyBank, 1);
    TextDrawBoxColor(gKShop_BtnBuyBank, 0x16B81AF8);
    TextDrawSetOutline(gKShop_BtnBuyBank, 0);
    TextDrawSetShadow(gKShop_BtnBuyBank, 0);
    TextDrawSetProportional(gKShop_BtnBuyBank, 1);
    TextDrawSetSelectable(gKShop_BtnBuyBank, 1);

    // Floating Circular Close Medallion (X)
    KS_AddSpr(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 504.0, 99.0, 24.0, 26.0, "LD_POOL:ball", 0x52FF2EC0);
    gKShop_BtnClose = TextDrawCreate(506.0, 101.2, "LD_POOL:ball");
    TextDrawFont(gKShop_BtnClose, 4);
    TextDrawTextSize(gKShop_BtnClose, 20.0, 21.6);
    TextDrawColor(gKShop_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKShop_BtnClose, 1);
    KS_AddTxt(gKShop_G, gKShop_GCount, KSHOP_MAX_G, 516.0, 107.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    gKShop_GCreated = true;
    return 1;
}

static KShop_LoadCatalog(playerid, bizid)
{
    new btype = BusinessData[bizid][bizType];
    new cnt = 0;

    switch (btype) {
        case 1: { // 24/7 Retail (12 items — incl. Baterai HT & Portable Radio)
            static const m1[12] = { 365, 1581, 1580, 19036, 337, 2203, 2060, 1580, 19627, 18911, 18874, 18868 };
            static const n1[12][24] = { "Spray Paint", "Lottery Ticket", "Bandage", "Mask", "Farm Hoe", "Pot Bunga", "Pupuk (2x)", "Plastik Klip (5x)", "Lockpick", "Kain Penutup", "Baterai HT", "Portable Radio" };
            static const f1[7] = { 150, 80, 25, 250, 120, 35, 120 };
            for (new i = 0; i < 12; i++) {
                gKShop_ItemModels[playerid][i] = m1[i];
                gKShop_ItemRealIdx[playerid][i] = i;
                format(gKShop_ItemNames[playerid][i], 28, "%s", n1[i]);
                gKShop_ItemPrices[playerid][i] = (i < 5) ? BusinessData[bizid][bizPrices][i] : f1[i - 5];
            }
            cnt = 12;
        }
        case 2: { // Ammu-Nation
            static const m2[6] = { 2061, 2040, 19515, 348, 349, 357 };
            static const n2[6][24] = { "Magazine", "Ammo Cartridge", "Armored Vest", "Desert Eagle", "Remington 870", "M14 Rifle" };
            for (new i = 0; i < 6; i++) {
                gKShop_ItemModels[playerid][i] = m2[i];
                format(gKShop_ItemNames[playerid][i], 28, "%s", n2[i]);
                gKShop_ItemPrices[playerid][i] = BusinessData[bizid][bizPrices][i];
            }
            cnt = 6;
        }
        case 4: { // Fast Food / Restaurant
            static const m4[6] = { 2702, 2703, 2768, 2769, 2880, 1546 };
            static const n4[6][24] = { "French Fries", "Cheeseburger", "Chicken Burger", "Nuggets", "Fresh Salad", "Sprunk" };
            for (new i = 0; i < 6; i++) {
                gKShop_ItemModels[playerid][i] = m4[i];
                format(gKShop_ItemNames[playerid][i], 28, "%s", n4[i]);
                gKShop_ItemPrices[playerid][i] = BusinessData[bizid][bizPrices][i];
            }
            cnt = 6;
        }
        case 6: { // Gas Station Mart
            static const m6[7] = { 1650, 2768, 2703, 1581, 2702, 1484, 18874 };
            static const n6[7][24] = { "Can of Fuel", "Snack", "Frozen Burger", "Toll Card", "Frozen Pizza", "Bottle of Water", "Baterai HT" };
            static const p6[6] = { 0, 1, 2, 4, 5, 6 };
            static const r6[7] = { 0, 1, 2, 3, 4, 5, 7 };
            for (new i = 0; i < 7; i++) {
                gKShop_ItemModels[playerid][i] = m6[i];
                gKShop_ItemRealIdx[playerid][i] = r6[i];
                format(gKShop_ItemNames[playerid][i], 28, "%s", n6[i]);
                gKShop_ItemPrices[playerid][i] = (i < 6) ? BusinessData[bizid][bizPrices][p6[i]] : 35;
            }
            cnt = 7;
        }
        case 8: { // Electronics (Built-in HP & GPS gratis — jual Radio, Boombox, Bat, Kamera, Ganti Nomor, Pulsa, Kajur Tablet, Baterai HT!)
            static const m8[8] = { 18868, 2226, 336, 367, 1581, 1212, 19893, 18874 };
            static const r8[8] = { 2, 3, 4, 5, 6, 7, 8, 9 };
            static const n8[8][24] = { "Portable Radio", "Boombox", "Baseball Bat", "Camera", "Ganti Nomor HP", "Pulsa HP (1000)", "GL Tablet", "Baterai HT" };
            for (new i = 0; i < 8; i++) {
                gKShop_ItemModels[playerid][i] = m8[i];
                gKShop_ItemRealIdx[playerid][i] = r8[i];
                format(gKShop_ItemNames[playerid][i], 28, "%s", n8[i]);
                if (r8[i] < 8) gKShop_ItemPrices[playerid][i] = BusinessData[bizid][bizPrices][r8[i]];
                else gKShop_ItemPrices[playerid][i] = (r8[i] == 8) ? 350 : 35;
            }
            cnt = 8;
        }
        case 9: { // GYM
            static const m9[7] = { 1581, 1546, 2768, 19555, 19556, 19557, 19558 };
            static const n9[7][24] = { "GYM Member", "Sprunk", "Snack", "Boxing Style", "Kneehead Style", "Kungfu Style", "Grabkick Style" };
            for (new i = 0; i < 7; i++) {
                gKShop_ItemModels[playerid][i] = m9[i];
                format(gKShop_ItemNames[playerid][i], 28, "%s", n9[i]);
                gKShop_ItemPrices[playerid][i] = BusinessData[bizid][bizPrices][i];
            }
            cnt = 7;
        }
    }
    gKShop_Count[playerid] = cnt;
    return cnt;
}

static KShop_Refresh(playerid)
{
    if (!gKShop_Open[playerid]) return 0;
    new bizid = gKShop_BizID[playerid];
    new cnt = gKShop_Count[playerid];
    new sel = gKShop_Selected[playerid];
    if (sel < 0 || sel >= cnt) sel = 0;
    gKShop_Selected[playerid] = sel;

    if (gKShop_PTD_Sub[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKShop_PTD_Sub[playerid], sprintf("STOK: ~g~~h~%d  ~w~-  CASH: ~g~%s  ~w~-  BANK: ~g~~h~%s", BusinessData[bizid][bizProducts], FormatNumber(GetMoney(playerid)), FormatNumber(PlayerData[playerid][pBankMoney])));
    }

    for (new i = 0; i < KSHOP_MAX_SLOTS; i++) {
        if (i < cnt) {
            PlayerTextDrawSetPreviewModel(playerid, gKShop_PTD_Slot3D[playerid][i], gKShop_ItemModels[playerid][i]);
            PlayerTextDrawBackgroundColor(playerid, gKShop_PTD_Slot3D[playerid][i], (i == sel) ? 0x16B81AB0 : 0x0E2B19E6);
            PlayerTextDrawSetSelectable(playerid, gKShop_PTD_Slot3D[playerid][i], 1);
            PlayerTextDrawShow(playerid, gKShop_PTD_Slot3D[playerid][i]);

            new sn[14];
            format(sn, sizeof(sn), "%s", gKShop_ItemNames[playerid][i]);
            if (strlen(sn) > 10) sn[10] = EOS;
            PlayerTextDrawSetString(playerid, gKShop_PTD_SlotLbl[playerid][i], sprintf("%s~n~~g~%s", sn, FormatNumber(gKShop_ItemPrices[playerid][i])));
            PlayerTextDrawShow(playerid, gKShop_PTD_SlotLbl[playerid][i]);
        } else {
            PlayerTextDrawHide(playerid, gKShop_PTD_Slot3D[playerid][i]);
            PlayerTextDrawHide(playerid, gKShop_PTD_SlotLbl[playerid][i]);
        }
    }

    // Update Featured Circular Spotlight
    PlayerTextDrawSetPreviewModel(playerid, gKShop_PTD_Feat3D[playerid], gKShop_ItemModels[playerid][sel]);
    PlayerTextDrawShow(playerid, gKShop_PTD_Feat3D[playerid]);

    PlayerTextDrawSetString(playerid, gKShop_PTD_FeatInfo[playerid],
        sprintf("~g~~h~%s~n~~g~%s~n~~w~Bayar CASH atau BANK", gKShop_ItemNames[playerid][sel], FormatNumber(gKShop_ItemPrices[playerid][sel])));
    PlayerTextDrawShow(playerid, gKShop_PTD_FeatInfo[playerid]);
    return 1;
}

forward KajurShop_Close(playerid, bool:cancelSelect);
public KajurShop_Close(playerid, bool:cancelSelect)
{
    if (!gKShop_Open[playerid]) return 0;

    for (new i = 0; i < gKShop_GCount; i++) TextDrawHideForPlayer(playerid, gKShop_G[i]);
    TextDrawHideForPlayer(playerid, gKShop_BtnClose);
    TextDrawHideForPlayer(playerid, gKShop_BtnBuy);
    TextDrawHideForPlayer(playerid, gKShop_BtnBuyBank);

    if (gKShop_PTD_Title[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKShop_PTD_Title[playerid]);    gKShop_PTD_Title[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKShop_PTD_Sub[playerid] != PlayerText:INVALID_TEXT_DRAW)      { PlayerTextDrawDestroy(playerid, gKShop_PTD_Sub[playerid]);      gKShop_PTD_Sub[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKShop_PTD_Feat3D[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKShop_PTD_Feat3D[playerid]);   gKShop_PTD_Feat3D[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKShop_PTD_FeatInfo[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKShop_PTD_FeatInfo[playerid]); gKShop_PTD_FeatInfo[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    for (new i = 0; i < KSHOP_MAX_SLOTS; i++) {
        if (gKShop_PTD_Slot3D[playerid][i] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKShop_PTD_Slot3D[playerid][i]);  gKShop_PTD_Slot3D[playerid][i] = PlayerText:INVALID_TEXT_DRAW; }
        if (gKShop_PTD_SlotLbl[playerid][i] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKShop_PTD_SlotLbl[playerid][i]); gKShop_PTD_SlotLbl[playerid][i] = PlayerText:INVALID_TEXT_DRAW; }
    }

    gKShop_Open[playerid] = false;
    gKShop_BizID[playerid] = -1;
    g_KajurSuiteUIOpen[playerid] = false;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurShop_Open(playerid, bizid);
public KajurShop_Open(playerid, bizid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || bizid == -1 || !BusinessData[bizid][bizExists]) return 0;

    // Only replace supported visual catalog types (1,4,6,8,9); Clothes(3) & Furniture(7) use their specialized menus!
    new btype = BusinessData[bizid][bizType];
    if (btype != 1 && btype != 4 && btype != 6 && btype != 8 && btype != 9)
        return 0;

    if (!gKShop_GCreated) KShop_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 5);
    if (gKShop_Open[playerid]) KajurShop_Close(playerid, false);

    if (KShop_LoadCatalog(playerid, bizid) == 0) return 0;

    gKShop_Open[playerid] = true;
    gKShop_BizID[playerid] = bizid;
    gKShop_Selected[playerid] = 0;
    g_KajurSuiteUIOpen[playerid] = true;
    gKShop_OpenTick[playerid] = GetTickCount();
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKShop_GCount; i++) TextDrawShowForPlayer(playerid, gKShop_G[i]);
    TextDrawShowForPlayer(playerid, gKShop_BtnClose);
    TextDrawShowForPlayer(playerid, gKShop_BtnBuy);
    TextDrawShowForPlayer(playerid, gKShop_BtnBuyBank);

    // Strip {RRGGBB} tags cleanly from bizName for TextDraw title
    new cleanName[36], ci = 0;
    for (new k = 0; BusinessData[bizid][bizName][k] != EOS && ci < 30; k++) {
        if (BusinessData[bizid][bizName][k] == '{' && strlen(BusinessData[bizid][bizName]) >= k + 7 && BusinessData[bizid][bizName][k + 7] == '}') {
            k += 7;
            continue;
        }
        cleanName[ci++] = BusinessData[bizid][bizName][k];
    }
    cleanName[ci] = EOS;
    if (ci == 0) format(cleanName, sizeof(cleanName), "GL STORE");

    gKShop_PTD_Title[playerid] = CreatePlayerTextDraw(playerid, 130.0, 114.5, sprintf("GREEN LINE ~g~~h~SHOP  ~w~-  %s", cleanName));
    PlayerTextDrawFont(playerid, gKShop_PTD_Title[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKShop_PTD_Title[playerid], 0.190, 0.92);
    PlayerTextDrawColor(playerid, gKShop_PTD_Title[playerid], 0xF2FFF0FF);
    PlayerTextDrawSetOutline(playerid, gKShop_PTD_Title[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKShop_PTD_Title[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKShop_PTD_Title[playerid], 1);

    gKShop_PTD_Sub[playerid] = CreatePlayerTextDraw(playerid, 496.0, 116.5, "STOK");
    PlayerTextDrawFont(playerid, gKShop_PTD_Sub[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKShop_PTD_Sub[playerid], 0.130, 0.65);
    PlayerTextDrawAlignment(playerid, gKShop_PTD_Sub[playerid], 3);
    PlayerTextDrawColor(playerid, gKShop_PTD_Sub[playerid], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKShop_PTD_Sub[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKShop_PTD_Sub[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKShop_PTD_Sub[playerid], 1);

    // 5 cols x 2 rows (<=10 items) or 4 cols x 3 rows (>10 items)
    new bool:useGrid4 = (gKShop_Count[playerid] > 10);
    for (new i = 0; i < KSHOP_MAX_SLOTS; i++) {
        new col = useGrid4 ? (i % 4) : (i % 5);
        new row = useGrid4 ? (i / 4) : (i / 5);
        new Float:sx = useGrid4 ? (132.0 + (float(col) * 60.0)) : (128.0 + (float(col) * 49.0));
        new Float:sy = useGrid4 ? (144.0 + (float(row) * 62.0)) : (148.0 + (float(row) * 88.0));
        new Float:tw = useGrid4 ? 52.0 : 45.0;
        new Float:th = useGrid4 ? 42.0 : 54.0;

        gKShop_PTD_Slot3D[playerid][i] = CreatePlayerTextDraw(playerid, sx, sy, "_");
        PlayerTextDrawFont(playerid, gKShop_PTD_Slot3D[playerid][i], 5);
        PlayerTextDrawTextSize(playerid, gKShop_PTD_Slot3D[playerid][i], tw, th);
        PlayerTextDrawColor(playerid, gKShop_PTD_Slot3D[playerid][i], 0xFFFFFFFF);
        PlayerTextDrawBackgroundColor(playerid, gKShop_PTD_Slot3D[playerid][i], 0x0E2B19E6);
        PlayerTextDrawSetPreviewRot(playerid, gKShop_PTD_Slot3D[playerid][i], -14.0, 0.0, -24.0, 1.0);
        PlayerTextDrawSetSelectable(playerid, gKShop_PTD_Slot3D[playerid][i], 1);

        gKShop_PTD_SlotLbl[playerid][i] = CreatePlayerTextDraw(playerid, sx + (tw * 0.5), sy + th + 1.5, "_");
        PlayerTextDrawFont(playerid, gKShop_PTD_SlotLbl[playerid][i], 1);
        PlayerTextDrawLetterSize(playerid, gKShop_PTD_SlotLbl[playerid][i], 0.120, 0.62);
        PlayerTextDrawAlignment(playerid, gKShop_PTD_SlotLbl[playerid][i], 2);
        PlayerTextDrawColor(playerid, gKShop_PTD_SlotLbl[playerid][i], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gKShop_PTD_SlotLbl[playerid][i], 0);
        PlayerTextDrawSetShadow(playerid, gKShop_PTD_SlotLbl[playerid][i], 0);
        PlayerTextDrawSetProportional(playerid, gKShop_PTD_SlotLbl[playerid][i], 1);
    }

    // Featured 3D Spotlight Preview inside stacked circle (cx=450, cy=196)
    gKShop_PTD_Feat3D[playerid] = CreatePlayerTextDraw(playerid, 421.0, 165.0, "_");
    PlayerTextDrawFont(playerid, gKShop_PTD_Feat3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKShop_PTD_Feat3D[playerid], 58.0, 62.0);
    PlayerTextDrawColor(playerid, gKShop_PTD_Feat3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKShop_PTD_Feat3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewRot(playerid, gKShop_PTD_Feat3D[playerid], -14.0, 0.0, -28.0, 0.95);

    gKShop_PTD_FeatInfo[playerid] = CreatePlayerTextDraw(playerid, 450.0, 248.0, "_");
    PlayerTextDrawFont(playerid, gKShop_PTD_FeatInfo[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKShop_PTD_FeatInfo[playerid], 0.155, 0.78);
    PlayerTextDrawAlignment(playerid, gKShop_PTD_FeatInfo[playerid], 2);
    PlayerTextDrawColor(playerid, gKShop_PTD_FeatInfo[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKShop_PTD_FeatInfo[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKShop_PTD_FeatInfo[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKShop_PTD_FeatInfo[playerid], 1);

    PlayerTextDrawShow(playerid, gKShop_PTD_Title[playerid]);
    PlayerTextDrawShow(playerid, gKShop_PTD_Sub[playerid]);
    KShop_Refresh(playerid);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ==============================================================================
//   #8 SHOWROOM DEALERSHIP 3D TURNTABLE + CIRCULAR PAINT SWATCHES
// ==============================================================================

static KShow_CreateGlobal()
{
    if (gKShow_GCreated) return 1;
    gKShow_GCount = 0;

    new const colRim = 0x0E2B19F0;
    new const colBg  = 0x07120BF6;

    // 1. Panoramic Rounded Showroom Card (x=114..526, y=102..352)
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 110.0,  98.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 504.0,  98.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 110.0, 328.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 504.0, 328.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 123.0, 102.0, 394.0, 250.0, "LD_SPAC:white", colRim);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 114.0, 112.0, 412.0, 230.0, "LD_SPAC:white", colRim);

    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 113.0, 101.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 505.0, 101.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 113.0, 329.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 505.0, 329.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 124.0, 104.0, 392.0, 246.0, "LD_SPAC:white", colBg);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 116.0, 113.0, 408.0, 228.0, "LD_SPAC:white", colBg);

    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 126.0, 106.0, 388.0, 2.5, "LD_SPAC:white", 0x22E617FF);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 126.0, 134.0, 388.0, 1.0, "LD_SPAC:white", 0x52FF2E44);

    // 2. Giant Stacked 3-Layer Circular 3D Vehicle Turntable Pedestal (cx=242, cy=224)
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 166.0, 144.0, 152.0, 160.0, "LD_POOL:ball", 0x52FF2E40);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 173.0, 151.5, 138.0, 145.0, "LD_POOL:ball", 0x0E2B19F0);
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 180.0, 159.0, 124.0, 130.0, "LD_POOL:ball", 0x07120BFF);

    // Right Spec Card Well (x=366..512, y=148..288)
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 366.0, 148.0, 146.0, 120.0, "LD_SPAC:white", 0x0E2B19EE);
    KS_AddTxt(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 242.0, 306.0, "PILIH WARNA CAT MOBIL", 2, 0.120, 0.60, 2, 0x8EFF78FF);

    // 3. Circular Rotate Controls (< and >) beside Turntable
    gKShow_BtnRotL = TextDrawCreate(143.0, 214.0, "<");
    TextDrawFont(gKShow_BtnRotL, 2);
    TextDrawLetterSize(gKShow_BtnRotL, 0.28, 1.30);
    TextDrawTextSize(gKShow_BtnRotL, 18.0, 22.0);
    TextDrawAlignment(gKShow_BtnRotL, 2);
    TextDrawColor(gKShow_BtnRotL, 0xE6FFE0FF);
    TextDrawUseBox(gKShow_BtnRotL, 1);
    TextDrawBoxColor(gKShow_BtnRotL, 0x0E2B19F0);
    TextDrawSetOutline(gKShow_BtnRotL, 0);
    TextDrawSetShadow(gKShow_BtnRotL, 0);
    TextDrawSetProportional(gKShow_BtnRotL, 1);
    TextDrawSetSelectable(gKShow_BtnRotL, 1);

    gKShow_BtnRotR = TextDrawCreate(341.0, 214.0, ">");
    TextDrawFont(gKShow_BtnRotR, 2);
    TextDrawLetterSize(gKShow_BtnRotR, 0.28, 1.30);
    TextDrawTextSize(gKShow_BtnRotR, 18.0, 22.0);
    TextDrawAlignment(gKShow_BtnRotR, 2);
    TextDrawColor(gKShow_BtnRotR, 0xE6FFE0FF);
    TextDrawUseBox(gKShow_BtnRotR, 1);
    TextDrawBoxColor(gKShow_BtnRotR, 0x0E2B19F0);
    TextDrawSetOutline(gKShow_BtnRotR, 0);
    TextDrawSetShadow(gKShow_BtnRotR, 0);
    TextDrawSetProportional(gKShow_BtnRotR, 1);
    TextDrawSetSelectable(gKShow_BtnRotR, 1);

    // 4. 8 Clickable Circular Paint Swatches (LD_POOL:ball) below Pedestal!
    for (new c = 0; c < KSHOW_SWATCHES; c++) {
        gKShow_Swatch[c] = TextDrawCreate(154.0 + (float(c) * 23.0), 319.0, "LD_POOL:ball");
        TextDrawFont(gKShow_Swatch[c], 4);
        TextDrawTextSize(gKShow_Swatch[c], 17.5, 19.0);
        TextDrawColor(gKShow_Swatch[c], gKShow_PaintHex[c]);
        TextDrawSetSelectable(gKShow_Swatch[c], 1);
    }

    // 5. Right Vehicle Switcher (< PREV | NEXT >) + BELI MOBIL + ADMIN EDIT
    gKShow_BtnPrev = TextDrawCreate(394.0, 276.0, "< PREV");
    TextDrawFont(gKShow_BtnPrev, 2);
    TextDrawLetterSize(gKShow_BtnPrev, 0.145, 0.76);
    TextDrawTextSize(gKShow_BtnPrev, 15.0, 54.0);
    TextDrawAlignment(gKShow_BtnPrev, 2);
    TextDrawColor(gKShow_BtnPrev, 0xE6FFE0FF);
    TextDrawUseBox(gKShow_BtnPrev, 1);
    TextDrawBoxColor(gKShow_BtnPrev, 0x0E2B19EE);
    TextDrawSetOutline(gKShow_BtnPrev, 0);
    TextDrawSetShadow(gKShow_BtnPrev, 0);
    TextDrawSetProportional(gKShow_BtnPrev, 1);
    TextDrawSetSelectable(gKShow_BtnPrev, 1);

    gKShow_BtnNext = TextDrawCreate(484.0, 276.0, "NEXT >");
    TextDrawFont(gKShow_BtnNext, 2);
    TextDrawLetterSize(gKShow_BtnNext, 0.145, 0.76);
    TextDrawTextSize(gKShow_BtnNext, 15.0, 54.0);
    TextDrawAlignment(gKShow_BtnNext, 2);
    TextDrawColor(gKShow_BtnNext, 0xE6FFE0FF);
    TextDrawUseBox(gKShow_BtnNext, 1);
    TextDrawBoxColor(gKShow_BtnNext, 0x0E2B19EE);
    TextDrawSetOutline(gKShow_BtnNext, 0);
    TextDrawSetShadow(gKShow_BtnNext, 0);
    TextDrawSetProportional(gKShow_BtnNext, 1);
    TextDrawSetSelectable(gKShow_BtnNext, 1);

    gKShow_BtnBuy = TextDrawCreate(439.0, 303.0, "BELI KENDARAAN");
    TextDrawFont(gKShow_BtnBuy, 2);
    TextDrawLetterSize(gKShow_BtnBuy, 0.165, 0.84);
    TextDrawTextSize(gKShow_BtnBuy, 16.0, 144.0);
    TextDrawAlignment(gKShow_BtnBuy, 2);
    TextDrawColor(gKShow_BtnBuy, 0xFFFFFFFF);
    TextDrawUseBox(gKShow_BtnBuy, 1);
    TextDrawBoxColor(gKShow_BtnBuy, 0x16B81AF8);
    TextDrawSetOutline(gKShow_BtnBuy, 0);
    TextDrawSetShadow(gKShow_BtnBuy, 0);
    TextDrawSetProportional(gKShow_BtnBuy, 1);
    TextDrawSetSelectable(gKShow_BtnBuy, 1);

    gKShow_BtnAdmin = TextDrawCreate(439.0, 326.0, "ADMIN EDIT");
    TextDrawFont(gKShow_BtnAdmin, 2);
    TextDrawLetterSize(gKShow_BtnAdmin, 0.135, 0.70);
    TextDrawTextSize(gKShow_BtnAdmin, 14.0, 144.0);
    TextDrawAlignment(gKShow_BtnAdmin, 2);
    TextDrawColor(gKShow_BtnAdmin, 0xFDE047FF);
    TextDrawUseBox(gKShow_BtnAdmin, 1);
    TextDrawBoxColor(gKShow_BtnAdmin, 0x1E3A29EE);
    TextDrawSetOutline(gKShow_BtnAdmin, 0);
    TextDrawSetShadow(gKShow_BtnAdmin, 0);
    TextDrawSetProportional(gKShow_BtnAdmin, 1);
    TextDrawSetSelectable(gKShow_BtnAdmin, 1);

    // Floating Circular Close Medallion (X)
    KS_AddSpr(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 506.0, 97.0, 24.0, 26.0, "LD_POOL:ball", 0x52FF2EC0);
    gKShow_BtnClose = TextDrawCreate(508.0, 99.2, "LD_POOL:ball");
    TextDrawFont(gKShow_BtnClose, 4);
    TextDrawTextSize(gKShow_BtnClose, 20.0, 21.6);
    TextDrawColor(gKShow_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKShow_BtnClose, 1);
    KS_AddTxt(gKShow_G, gKShow_GCount, KSHOW_MAX_G, 518.0, 105.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    gKShow_GCreated = true;
    return 1;
}

static KShow_Refresh(playerid)
{
    if (!gKShow_Open[playerid] || gKShow_CarCount[playerid] < 1) return 0;

    new idx = gKShow_CarIdx[playerid];
    new mdl = gKShow_CarModel[playerid][idx];
    new prc = gKShow_CarPrice[playerid][idx];
    new did = gKShow_DealerID[playerid];
    new pCol = gKShow_PaintID[gKShow_ColorIdx[playerid]];

    PlayerTextDrawSetPreviewModel(playerid, gKShow_PTD_Veh3D[playerid], mdl);
    PlayerTextDrawSetPreviewRot(playerid, gKShow_PTD_Veh3D[playerid], -14.0, 0.0, gKShow_RotZ[playerid], 1.00);
    PlayerTextDrawSetPreviewVehCol(playerid, gKShow_PTD_Veh3D[playerid], pCol, pCol);
    PlayerTextDrawShow(playerid, gKShow_PTD_Veh3D[playerid]);

    PlayerTextDrawSetString(playerid, gKShow_PTD_Spec[playerid],
        sprintf("~g~~h~%s~n~~w~Model ID: %d~n~~n~~g~~h~HARGA SHOWROOM~n~~g~%s~n~~n~~g~~h~STOK DEALER: ~w~%d~n~~g~~h~TUNAI: ~w~%s",
        GetVehicleNameByModel(mdl), mdl, FormatNumber(prc), DealershipData[did][dStock], FormatNumber(GetMoney(playerid))));
    PlayerTextDrawShow(playerid, gKShow_PTD_Spec[playerid]);

    PlayerTextDrawSetString(playerid, gKShow_PTD_Counter[playerid], sprintf("%d / %d", idx + 1, gKShow_CarCount[playerid]));
    PlayerTextDrawShow(playerid, gKShow_PTD_Counter[playerid]);
    return 1;
}

forward KajurShow_Close(playerid, bool:cancelSelect);
public KajurShow_Close(playerid, bool:cancelSelect)
{
    if (!gKShow_Open[playerid]) return 0;

    for (new i = 0; i < gKShow_GCount; i++) TextDrawHideForPlayer(playerid, gKShow_G[i]);
    TextDrawHideForPlayer(playerid, gKShow_BtnClose);
    TextDrawHideForPlayer(playerid, gKShow_BtnPrev);
    TextDrawHideForPlayer(playerid, gKShow_BtnNext);
    TextDrawHideForPlayer(playerid, gKShow_BtnRotL);
    TextDrawHideForPlayer(playerid, gKShow_BtnRotR);
    TextDrawHideForPlayer(playerid, gKShow_BtnBuy);
    TextDrawHideForPlayer(playerid, gKShow_BtnAdmin);
    for (new c = 0; c < KSHOW_SWATCHES; c++) TextDrawHideForPlayer(playerid, gKShow_Swatch[c]);

    if (gKShow_PTD_Title[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKShow_PTD_Title[playerid]);   gKShow_PTD_Title[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKShow_PTD_Veh3D[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKShow_PTD_Veh3D[playerid]);   gKShow_PTD_Veh3D[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKShow_PTD_Spec[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKShow_PTD_Spec[playerid]);    gKShow_PTD_Spec[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKShow_PTD_Counter[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKShow_PTD_Counter[playerid]); gKShow_PTD_Counter[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    gKShow_Open[playerid] = false;
    gKShow_DealerID[playerid] = -1;
    g_KajurSuiteUIOpen[playerid] = false;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurShow_OpenFromCache(playerid);
public KajurShow_OpenFromCache(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured]) return 0;
    new did = PlayerData[playerid][pDealerEdit];
    if (did < 0 || did >= MAX_DEALER || !DealershipData[did][dExists] || Dealer_Nearest(playerid) != did)
        return SendErrorMessage(playerid, "Kamu tidak berada di dealer kendaraan yang valid.");

    new rows = cache_num_rows();
    if (!rows) return SendErrorMessage(playerid, "Tidak ada kendaraan di showroom dealer ini.");

    if (!gKShow_GCreated) KShow_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 6);
    if (gKShow_Open[playerid]) KajurShow_Close(playerid, false);

    if (rows > KSHOW_MAX_CARS) rows = KSHOW_MAX_CARS;
    gKShow_CarCount[playerid] = rows;
    for (new i = 0; i < rows; i++) {
        cache_get_value_int(i, "ID", gKShow_CarDBID[playerid][i]);
        cache_get_value_int(i, "Model", gKShow_CarModel[playerid][i]);
        cache_get_value_int(i, "Price", gKShow_CarPrice[playerid][i]);
        ListedBuyVehicle[playerid][i] = gKShow_CarDBID[playerid][i];
    }

    gKShow_Open[playerid] = true;
    gKShow_DealerID[playerid] = PlayerData[playerid][pDealerEdit];
    gKShow_CarIdx[playerid] = 0;
    gKShow_ColorIdx[playerid] = 2; // Kajur Ocean Blue default!
    gKShow_RotZ[playerid] = -38.0;
    g_KajurSuiteUIOpen[playerid] = true;
    gKShow_OpenTick[playerid] = GetTickCount();
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKShow_GCount; i++) TextDrawShowForPlayer(playerid, gKShow_G[i]);
    TextDrawShowForPlayer(playerid, gKShow_BtnClose);
    TextDrawShowForPlayer(playerid, gKShow_BtnPrev);
    TextDrawShowForPlayer(playerid, gKShow_BtnNext);
    TextDrawShowForPlayer(playerid, gKShow_BtnRotL);
    TextDrawShowForPlayer(playerid, gKShow_BtnRotR);
    TextDrawShowForPlayer(playerid, gKShow_BtnBuy);
    if (AccountData[playerid][pAdmin] >= 5) TextDrawShowForPlayer(playerid, gKShow_BtnAdmin);
    for (new c = 0; c < KSHOW_SWATCHES; c++) TextDrawShowForPlayer(playerid, gKShow_Swatch[c]);

    gKShow_PTD_Title[playerid] = CreatePlayerTextDraw(playerid, 128.0, 113.0, DealershipData[gKShow_DealerID[playerid]][dType] ? "GREEN LINE ~y~VIP SHOWROOM  ~w~(3D TURNTABLE)" : "GREEN LINE ~g~~h~SHOWROOM  ~w~(3D TURNTABLE)");
    PlayerTextDrawFont(playerid, gKShow_PTD_Title[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKShow_PTD_Title[playerid], 0.205, 0.96);
    PlayerTextDrawColor(playerid, gKShow_PTD_Title[playerid], 0xF2FFF0FF);
    PlayerTextDrawSetOutline(playerid, gKShow_PTD_Title[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKShow_PTD_Title[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKShow_PTD_Title[playerid], 1);

    gKShow_PTD_Veh3D[playerid] = CreatePlayerTextDraw(playerid, 174.0, 154.0, "_");
    PlayerTextDrawFont(playerid, gKShow_PTD_Veh3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKShow_PTD_Veh3D[playerid], 136.0, 140.0);
    PlayerTextDrawColor(playerid, gKShow_PTD_Veh3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKShow_PTD_Veh3D[playerid], 0x00000000);

    gKShow_PTD_Spec[playerid] = CreatePlayerTextDraw(playerid, 376.0, 158.0, "_");
    PlayerTextDrawFont(playerid, gKShow_PTD_Spec[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKShow_PTD_Spec[playerid], 0.160, 0.82);
    PlayerTextDrawColor(playerid, gKShow_PTD_Spec[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKShow_PTD_Spec[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKShow_PTD_Spec[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKShow_PTD_Spec[playerid], 1);

    gKShow_PTD_Counter[playerid] = CreatePlayerTextDraw(playerid, 439.0, 278.0, "1 / 1");
    PlayerTextDrawFont(playerid, gKShow_PTD_Counter[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKShow_PTD_Counter[playerid], 0.145, 0.72);
    PlayerTextDrawAlignment(playerid, gKShow_PTD_Counter[playerid], 2);
    PlayerTextDrawColor(playerid, gKShow_PTD_Counter[playerid], 0x8EFF78FF);
    PlayerTextDrawSetOutline(playerid, gKShow_PTD_Counter[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKShow_PTD_Counter[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKShow_PTD_Counter[playerid], 1);

    PlayerTextDrawShow(playerid, gKShow_PTD_Title[playerid]);
    KShow_Refresh(playerid);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

static KShow_Purchase(playerid)
{
    if (!SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured]) return 0;
    new did = gKShow_DealerID[playerid];
    new idx = gKShow_CarIdx[playerid];
    if (did < 0 || did >= MAX_DEALER || !DealershipData[did][dExists] || Dealer_Nearest(playerid) != did || idx < 0 || idx >= gKShow_CarCount[playerid]) {
        KajurShow_Close(playerid, true);
        return 0;
    }
    if (DealershipData[did][dLock]) {
        ShowKajurToast(playerid, TOAST_ERROR, "SHOWROOM TUTUP", "Dealer ini sedang terkunci / tutup!", 3500);
        return 0;
    }
    if (DealershipData[did][dType] == 1 && Inventory_GetVipTier(playerid) == 0 && AccountData[playerid][pAdmin] < 5) {
        ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS VIP", "Dealer ini khusus untuk member VIP aktif!", 3500);
        return 0;
    }

    new mdl = gKShow_CarModel[playerid][idx];
    new prc = gKShow_CarPrice[playerid][idx];
    new pCol = gKShow_PaintID[gKShow_ColorIdx[playerid]];
    if (prc < 1) {
        ShowKajurToast(playerid, TOAST_ERROR, "HARGA INVALID", "Harga kendaraan ini tidak valid!", 3500);
        return 0;
    }

    if (DealershipData[did][dStock] < 1) {
        ShowKajurToast(playerid, TOAST_ERROR, "SHOWROOM", "Stok dealer ini sudah habis!", 3500);
        return 0;
    }
    if (GetMoney(playerid) < prc) {
        ShowKajurToast(playerid, TOAST_ERROR, "UANG KURANG", sprintf("Butuh %s tunai untuk membeli %s!", FormatNumber(prc), GetVehicleNameByModel(mdl)), 3800);
        return 0;
    }

    new maxVeh = MAX_PLAYER_VEHICLE;
    new vipTier = Inventory_GetVipTier(playerid);
    if (vipTier == 3) maxVeh = MAX_PLAYER_VEHICLE + 1;
    else if (vipTier == 4) maxVeh = MAX_PLAYER_VEHICLE + 2;

    if (Vehicle_GetCount(playerid) >= maxVeh) {
        ShowKajurToast(playerid, TOAST_ERROR, "SLOT PENUH", sprintf("Slot kendaraan kamu sudah penuh (%d/%d)!", Vehicle_GetCount(playerid), maxVeh), 4000);
        return 0;
    }

    new veh = Vehicle_Create(PlayerData[playerid][pID], mdl, DealershipData[did][dSpawnPos][0], DealershipData[did][dSpawnPos][1], DealershipData[did][dSpawnPos][2], DealershipData[did][dSpawnPos][3], pCol, pCol, 0, "NO HAVE");
    if (veh == cellmin) {
        ShowKajurToast(playerid, TOAST_ERROR, "SHOWROOM", "Server mencapai batas maksimal kendaraan dinamis.", 3500);
        return 0;
    }

    GiveMoney(playerid, -prc);
    DealershipData[did][dStock]--;
    Dealership_Save(did);
    SQL_SaveCharacter(playerid);
    SetPlayerWaypoint(playerid, "Vehicle Spawn", DealershipData[did][dSpawnPos][0], DealershipData[did][dSpawnPos][1], DealershipData[did][dSpawnPos][2]);

    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "PEMBELIAN SUKSES", sprintf("%s (%s) siap diambil di titik pickup map!", GetVehicleNameByModel(mdl), FormatNumber(prc)), 5000);
    SendServerMessage(playerid, "Anda telah membeli kendaraan "CYAN"%s "WHITE"("GREEN"%s"WHITE") dari Showroom Green Line! Cek checkpoint di map.", GetVehicleNameByModel(mdl), FormatNumber(prc));
    KajurShow_Close(playerid, true);
    return 1;
}

// ========================= CLICK HANDLERS & HOOKS =========================

forward KajurShopDealer_OnClickTD(playerid, Text:clickedid);
public KajurShopDealer_OnClickTD(playerid, Text:clickedid)
{
    // --- #7 3D SHOP ---
    if (gKShop_Open[playerid]) {
        if (Dialog_Opened(playerid)) return 1;
        if (clickedid == Text:INVALID_TEXT_DRAW) {
            if (GetTickCount() - gKShop_OpenTick[playerid] < 350) return 1;
            KajurShop_Close(playerid, false);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKShop_BtnClose) {
            KajurShop_Close(playerid, true);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKShop_BtnBuy) {
            new sel = gKShop_Selected[playerid];
            new bizid = gKShop_BizID[playerid];
            if (bizid < 0 || bizid >= MAX_BUSINESSES || !BusinessData[bizid][bizExists] || Business_Inside(playerid) != bizid) {
                KajurShop_Close(playerid, true);
                return 1;
            }
            new realSel = (BusinessData[bizid][bizType] == 6 || BusinessData[bizid][bizType] == 8) ? gKShop_ItemRealIdx[playerid][sel] : sel;
            // If Lottery Ticket (type 1, slot 1) or Change Phone Number (type 8, slot 6), close shop cleanly so input dialog works smoothly
            if ((BusinessData[bizid][bizType] == 1 && sel == 1) || (BusinessData[bizid][bizType] == 8 && realSel == 6)) {
                KajurShop_Close(playerid, true);
                CallLocalFunction("dialog_BusinessBuy", "ddds", playerid, 1, realSel, "\1");
                return 1;
            }
            CallLocalFunction("dialog_BusinessBuy", "ddds", playerid, 1, realSel, "\1");
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            if (gKShop_Open[playerid]) KShop_Refresh(playerid);
            return 1;
        }
        if (clickedid == gKShop_BtnBuyBank) {
            new sel = gKShop_Selected[playerid];
            new bizid = gKShop_BizID[playerid];
            if (bizid < 0 || bizid >= MAX_BUSINESSES || !BusinessData[bizid][bizExists] || Business_Inside(playerid) != bizid) {
                KajurShop_Close(playerid, true);
                return 1;
            }
            new realSel = (BusinessData[bizid][bizType] == 6 || BusinessData[bizid][bizType] == 8) ? gKShop_ItemRealIdx[playerid][sel] : sel;
            new price = gKShop_ItemPrices[playerid][sel];
            if (price < 1) return 1;
            if ((BusinessData[bizid][bizType] == 1 && sel == 1) || (BusinessData[bizid][bizType] == 8 && realSel == 6)) {
                ShowKajurToast(playerid, TOAST_INFO, "PEMBAYARAN TUNAI", "Layanan ini hanya dapat dibeli memakai uang tunai (CASH).", 3500);
                return 1;
            }
            if (PlayerData[playerid][pBankMoney] < price) {
                ShowKajurToast(playerid, TOAST_ERROR, "SALDO BANK KURANG", sprintf("Butuh %s di rekening Bank (Saldo: %s).", FormatNumber(price), FormatNumber(PlayerData[playerid][pBankMoney])), 4000);
                return 1;
            }
            new beforeCash = PlayerData[playerid][pMoney];
            if (price > (2147483647 - beforeCash)) {
                ShowKajurToast(playerid, TOAST_ERROR, "BATAS TRANSAKSI", "Uang tunai terlalu penuh untuk memproses debit sementara.", 3500);
                return 1;
            }
            // Atomic Bank Settlement wrapper: zero cash drift, zero dupe/loss if purchase rejects!
            PlayerData[playerid][pMoney] += price;
            CallLocalFunction("dialog_BusinessBuy", "ddds", playerid, 1, realSel, "\1");
            new spent = (beforeCash + price) - PlayerData[playerid][pMoney];
            PlayerData[playerid][pMoney] = beforeCash;
            ResetPlayerMoney(playerid);
            GivePlayerMoney(playerid, beforeCash);
            if (spent > 0) {
                if (spent > PlayerData[playerid][pBankMoney]) {
                    PlayerData[playerid][pBankMoney] = 0;
                } else {
                    PlayerData[playerid][pBankMoney] -= spent;
                }
                SQL_SaveCharacter(playerid);
                PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                ShowKajurToast(playerid, TOAST_SUCCESS, "BAYAR BANK SUKSES", sprintf("Beli %s (%s) via Bank berhasil!", gKShop_ItemNames[playerid][sel], FormatNumber(spent)), 3500);
            }
            if (gKShop_Open[playerid]) KShop_Refresh(playerid);
            return 1;
        }
        return 1;
    }

    // --- #8 SHOWROOM DEALERSHIP 3D ---
    if (gKShow_Open[playerid]) {
        if (clickedid == Text:INVALID_TEXT_DRAW) {
            if (GetTickCount() - gKShow_OpenTick[playerid] < 350) return 1;
            KajurShow_Close(playerid, false);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKShow_BtnClose) {
            KajurShow_Close(playerid, true);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKShow_BtnPrev) {
            gKShow_CarIdx[playerid] = (gKShow_CarIdx[playerid] - 1 + gKShow_CarCount[playerid]) % gKShow_CarCount[playerid];
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KShow_Refresh(playerid);
            return 1;
        }
        if (clickedid == gKShow_BtnNext) {
            gKShow_CarIdx[playerid] = (gKShow_CarIdx[playerid] + 1) % gKShow_CarCount[playerid];
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KShow_Refresh(playerid);
            return 1;
        }
        if (clickedid == gKShow_BtnRotL) {
            gKShow_RotZ[playerid] -= 45.0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KShow_Refresh(playerid);
            return 1;
        }
        if (clickedid == gKShow_BtnRotR) {
            gKShow_RotZ[playerid] += 45.0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KShow_Refresh(playerid);
            return 1;
        }
        for (new c = 0; c < KSHOW_SWATCHES; c++) {
            if (clickedid == gKShow_Swatch[c]) {
                gKShow_ColorIdx[playerid] = c;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                KShow_Refresh(playerid);
                return 1;
            }
        }
        if (clickedid == gKShow_BtnBuy) {
            KShow_Purchase(playerid);
            return 1;
        }
        if (clickedid == gKShow_BtnAdmin && AccountData[playerid][pAdmin] >= 5) {
            PlayerData[playerid][pDealerVehicle] = gKShow_CarDBID[playerid][gKShow_CarIdx[playerid]];
            KajurShow_Close(playerid, true);
            Dialog_Show(playerid, EditDealerCar, DIALOG_STYLE_LIST, "Edit Vehicle Dealer", "Model\nPrice\nMove\nDelete", "Next", "Close");
            return 1;
        }
        return 1;
    }

    return 0;
}

forward KajurShopDealer_OnClickPTD(playerid, PlayerText:playertextid);
public KajurShopDealer_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKShop_Open[playerid]) return 0;

    for (new i = 0; i < gKShop_Count[playerid]; i++) {
        if (playertextid == gKShop_PTD_Slot3D[playerid][i]) {
            gKShop_Selected[playerid] = i;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KShop_Refresh(playerid);
            return 1;
        }
    }
    return 0;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KShop_CreateGlobal();
    KShow_CreateGlobal();
    print("[Green Line Module] 3D Product Showcase Shop & Showroom 3D Turntable UI loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKShop_Open[playerid] = false;
    gKShop_BizID[playerid] = -1;
    gKShop_PTD_Title[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKShop_PTD_Sub[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKShop_PTD_Feat3D[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKShop_PTD_FeatInfo[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < KSHOP_MAX_SLOTS; i++) {
        gKShop_PTD_Slot3D[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        gKShop_PTD_SlotLbl[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    }

    gKShow_Open[playerid] = false;
    gKShow_DealerID[playerid] = -1;
    gKShow_PTD_Title[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKShow_PTD_Veh3D[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKShow_PTD_Spec[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKShow_PTD_Counter[playerid] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKShop_Open[playerid]) KajurShop_Close(playerid, false);
    if (gKShow_Open[playerid]) KajurShow_Close(playerid, false);
    return 1;
}
