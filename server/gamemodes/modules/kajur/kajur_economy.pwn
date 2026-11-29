/*==============================================================================
    Kajur Roleplay - KajurRide/Eats (Ojol), KajurTrade (Stocks) & KajurMart (OLX Escrow)
    Developer: hotwill
    Module: modules/kajur/kajur_economy.pwn

    Features:
      - #3 KajurRide & KajurEats (/ojol, /onbid):
           * Player-to-player Ojek Online & Resto Delivery (JOKS Lounge & Resto)
           * Driver On-Bid receives Pop-Out HP order notifications, GPS routing,
             auto-payout on arrival (12m proximity check), & MySQL 1-5 Star Ratings!
      - #4 KajurTrade Dynamic Stock & Crypto Market (/saham, /trade):
           * 4 Economy-driven tickers (LS-OIL, LS-FOOD, AUTO-LS, KJR-COIN) influenced
             by REAL server activity (SPBU, Resto POS, Garkot, Crime/Heist)
           * Minimalist Kajur Dashboard + Live 8-Bar Mini Trend Chart + 2% fee anti-flip!
      - #9 KajurMart / OLX Kota (/olx, /pasar):
           * 3D Model Preview Marketplace with atomic MySQL Escrow (works offline!)
           * Instant seller payout if online or queued in `kajur_market_payout` if offline!
==============================================================================*/

#if defined _KAJUR_ECONOMY_INC
    #endinput
#endif
#define _KAJUR_ECONOMY_INC

#define KECO_UI_NONE        0
#define KECO_UI_OJOL        1
#define KECO_UI_TRADE       2
#define KECO_UI_OLX         3
#define KECO_MAX_PTD        62

// --- #3 OJOL (KajurRide & KajurEats) ---
#define KOJOL_MAX_ORDERS    12
enum eKOjolOrder {
    bool:kojUsed,
    kojType,        // 0 = Ride, 1 = Eats
    kojCustomer,
    kojDriver,      // INVALID_PLAYER_ID while pending
    kojFare,
    kojFoodIdx,     // 0..3 for Eats
    Float:kojCustX,
    Float:kojCustY,
    Float:kojCustZ,
    kojLocName[32],
    kojCreatedAt
};
static gKOjol_Orders[KOJOL_MAX_ORDERS][eKOjolOrder];
static bool:gKOjol_OnBid[MAX_PLAYERS] = {false, ...};
static gKOjol_LastOrder[MAX_PLAYERS] = {0, ...};
static gKOjol_RateDriverCid[MAX_PLAYERS] = {0, ...};
static gKOjol_RateDriverName[MAX_PLAYERS][24];
static gKOjol_RowMap[MAX_PLAYERS][4];

// --- #4 KAJURTRADE (4 Real-Economy Tickers) ---
#define KTRD_COUNT          4
enum eKStock {
    kstCode[12],
    kstName[24],
    kstPrice,
    kstPrevPrice,
    kstMinPrice,
    kstMaxPrice,
    kstSignal,      // Real RP activity delta accumulator
    kstHist[8]      // Last 8 price points for mini bar chart
};
static gKStocks[KTRD_COUNT][eKStock];
static gKTrd_SelTicker[MAX_PLAYERS] = {0, ...};
static gKTrd_LastTrade[MAX_PLAYERS] = {0, ...};
static gKTrd_PendingBuy[MAX_PLAYERS] = {0, ...}; // 1=buy, 2=sell

// --- #9 KAJURMART / OLX ESCROW ---
static gKOLX_Page[MAX_PLAYERS] = {0, ...};
static bool:gKOLX_HasNext[MAX_PLAYERS] = {false, ...};
static gKOLX_SelRow[MAX_PLAYERS] = {-1, ...};
static gKOLX_RowID[MAX_PLAYERS][4];
static gKOLX_RowSellerCid[MAX_PLAYERS][4];
static gKOLX_RowPrice[MAX_PLAYERS][4];
static gKOLX_RowQty[MAX_PLAYERS][4];
static gKOLX_RowModel[MAX_PLAYERS][4];
static gKOLX_RowItem[MAX_PLAYERS][4][36];
static gKOLX_SellInvSlots[MAX_PLAYERS][20];
static gKOLX_SellInvCnt[MAX_PLAYERS] = {0, ...};
static gKOLX_SellPickedSlot[MAX_PLAYERS] = {-1, ...};

// --- Shared Lazy Minimalist PTD Pool (0 idle PTDs!) ---
static gKEco_UIMode[MAX_PLAYERS] = {KECO_UI_NONE, ...};
static gKEco_OpenTick[MAX_PLAYERS] = {0, ...};
static PlayerText:gKEco_TD[MAX_PLAYERS][KECO_MAX_PTD];
static gKEco_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKEco_BtnClose[MAX_PLAYERS];
static PlayerText:gKEco_BtnRow[MAX_PLAYERS][4];
static PlayerText:gKEco_BtnAct[MAX_PLAYERS][5];

static gKEco_StockTimer = -1;

// ========================= HELPERS & PTD BUILDERS =========================

static KEco_Sanitize(const src[], dest[], maxLen)
{
    new j = 0, len = strlen(src);
    for (new i = 0; i < len && j < maxLen - 1; i++) {
        new ch = src[i];
        if (ch == '~' || ch == '|' || ch == '%' || ch == '\r' || ch == '\n') ch = ' ';
        else if (ch < 32 || ch > 126) ch = ' ';
        dest[j++] = ch;
    }
    dest[j] = EOS;
    if (!j) format(dest, maxLen, "-");
    return j;
}

static PlayerText:KEco_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKEco_TDCount[playerid] >= KECO_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, tex);
    PlayerTextDrawFont(playerid, td, 4);
    PlayerTextDrawTextSize(playerid, td, w, h);
    PlayerTextDrawAlignment(playerid, td, 1);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 255);
    PlayerTextDrawSetProportional(playerid, td, 1);
    PlayerTextDrawSetSelectable(playerid, td, sel ? 1 : 0);
    gKEco_TD[playerid][gKEco_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KEco_AddPreview(playerid, Float:x, Float:y, Float:w, Float:h, modelid)
{
    if (gKEco_TDCount[playerid] >= KECO_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, "_");
    PlayerTextDrawFont(playerid, td, 5);
    PlayerTextDrawTextSize(playerid, td, w, h);
    PlayerTextDrawBackgroundColor(playerid, td, 0x07120B00);
    PlayerTextDrawColor(playerid, td, 0xFFFFFFFF);
    PlayerTextDrawSetPreviewModel(playerid, td, (modelid > 0) ? modelid : 1279);
    PlayerTextDrawSetPreviewRot(playerid, td, -14.0, 0.0, -25.0, 1.0);
    gKEco_TD[playerid][gKEco_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KEco_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKEco_TDCount[playerid] >= KECO_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKEco_TD[playerid][gKEco_TDCount[playerid]++] = td;
    return td;
}

static KEco_DestroyUI(playerid)
{
    for (new i = 0; i < gKEco_TDCount[playerid]; i++) {
        if (gKEco_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKEco_TD[playerid][i]);
            gKEco_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKEco_TDCount[playerid] = 0;
    gKEco_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 4; i++) gKEco_BtnRow[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 5; i++) gKEco_BtnAct[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

KajurEco_CloseUI(playerid, bool:cancelSel = true)
{
    if (gKEco_UIMode[playerid] == KECO_UI_NONE) return 0;
    KEco_DestroyUI(playerid);
    gKEco_UIMode[playerid] = KECO_UI_NONE;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KEco_ShowAll(playerid)
{
    KajurUI_SetModalBusy(playerid, true);
    for (new i = 0; i < gKEco_TDCount[playerid]; i++) {
        if (gKEco_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKEco_TD[playerid][i]);
    }
    return 1;
}

// ========================= #4 REAL-ECONOMY STOCK SIGNAL API =========================

forward KajurTrade_PushSignal(tickerIdx, delta);
public KajurTrade_PushSignal(tickerIdx, delta)
{
    if (tickerIdx < 0 || tickerIdx >= KTRD_COUNT) return 0;
    gKStocks[tickerIdx][kstSignal] += delta;
    if (gKStocks[tickerIdx][kstSignal] > 50) gKStocks[tickerIdx][kstSignal] = 50;
    if (gKStocks[tickerIdx][kstSignal] < -50) gKStocks[tickerIdx][kstSignal] = -50;
    return 1;
}

static KTrd_GetMyShares(playerid, tickerIdx, &avgPrice)
{
    avgPrice = 0;
    new q[160];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `shares`, `avg_price` FROM `kajur_stock_hold` WHERE `char_id` = %d AND `ticker_id` = %d LIMIT 1",
        PlayerData[playerid][pID], tickerIdx);
    new Cache:res = mysql_query(g_iHandle, q);
    new sh = 0;
    if (cache_num_rows() > 0) {
        cache_get_value_name_int(0, "shares", sh);
        cache_get_value_name_int(0, "avg_price", avgPrice);
    }
    cache_delete(res);
    return sh;
}

forward KEco_StockCycle();
public KEco_StockCycle()
{
    for (new t = 0; t < KTRD_COUNT; t++) {
        gKStocks[t][kstPrevPrice] = gKStocks[t][kstPrice];

        // Real activity signal + mild organic market variance + mean reversion
        new sig = gKStocks[t][kstSignal];
        gKStocks[t][kstSignal] = 0;
        new jitter = (t == 3) ? (random(21) - 10) : (random(9) - 4); // KJR-COIN more volatile
        new pct = sig + jitter;
        if (pct > 18) pct = 18;
        if (pct < -18) pct = -18;

        new nextP = gKStocks[t][kstPrice] + ((gKStocks[t][kstPrice] * pct) / 100);
        if (nextP < gKStocks[t][kstMinPrice]) nextP = gKStocks[t][kstMinPrice];
        if (nextP > gKStocks[t][kstMaxPrice]) nextP = gKStocks[t][kstMaxPrice];
        gKStocks[t][kstPrice] = nextP;

        for (new h = 0; h < 7; h++) gKStocks[t][kstHist][h] = gKStocks[t][kstHist][h + 1];
        gKStocks[t][kstHist][7] = nextP;

        new q[160];
        mysql_format(g_iHandle, q, sizeof(q),
            "UPDATE `kajur_stocks` SET `price` = %d, `prev_price` = %d WHERE `id` = %d",
            gKStocks[t][kstPrice], gKStocks[t][kstPrevPrice], t + 1);
        mysql_tquery(g_iHandle, q);
    }
    return 1;
}

// ========================= UI 1: KAJUR-RIDE & KAJUR-EATS (OJOL) =========================

static KOjol_FindActiveForPlayer(playerid)
{
    for (new i = 0; i < KOJOL_MAX_ORDERS; i++) {
        if (gKOjol_Orders[i][kojUsed] && (gKOjol_Orders[i][kojCustomer] == playerid || gKOjol_Orders[i][kojDriver] == playerid))
            return i;
    }
    return -1;
}

static KEco_RenderOjol(playerid)
{
    KEco_DestroyUI(playerid);
    gKEco_UIMode[playerid] = KECO_UI_OJOL;

    // Fetch driver's average star rating from MySQL
    new q[144], Float:avgStar = 5.0, trips = 0;
    mysql_format(g_iHandle, q, sizeof(q), "SELECT COUNT(*) AS `c`, IFNULL(AVG(`stars`), 5.0) AS `a` FROM `kajur_ojol_ratings` WHERE `driver_char_id` = %d", PlayerData[playerid][pID]);
    new Cache:rRes = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) {
        cache_get_value_name_int(0, "c", trips);
        cache_get_value_name_float(0, "a", avgStar);
    }
    cache_delete(rRes);

    // Minimalist Kajur Ojol Dashboard (x=140..500, y=110..366)
    KEco_AddSprite(playerid, 140.0, 110.0, 360.0, 256.0, "LD_SPAC:white", 0x07120BE2);
    KEco_AddSprite(playerid, 140.0, 110.0, 360.0,  26.0, "LD_SPAC:white", 0x0A2E25EE);
    KEco_AddSprite(playerid, 140.0, 110.0, 360.0,   2.0, "LD_SPAC:white", 0x22C55EFF);
    KEco_AddText(playerid, 150.0, 117.0, sprintf("GL-RIDE & GL-EATS  (Rating %.1f - %d Trip)", avgStar, trips), 2, 0.155, 0.85, 1, 0xF8FAFCFF);

    gKEco_BtnClose[playerid] = KEco_AddSprite(playerid, 476.0, 115.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KEco_AddText(playerid, 485.0, 117.5, "X", 2, 0.15, 0.85, 2, 0xFFFFFFFF);

    // Status Banner
    new actIdx = KOjol_FindActiveForPlayer(playerid);
    new stLine[96];
    if (actIdx != -1) {
        new bool:isDrv = (gKOjol_Orders[actIdx][kojDriver] == playerid);
        format(stLine, sizeof(stLine), "~g~ORDER AKTIF (%s): ~w~%s - Ongkir %s (%s)",
            gKOjol_Orders[actIdx][kojType] ? "EATS" : "RIDE",
            gKOjol_Orders[actIdx][kojLocName], FormatNumber(gKOjol_Orders[actIdx][kojFare]),
            isDrv ? "ANTAR SEKARANG" : ((gKOjol_Orders[actIdx][kojDriver] == INVALID_PLAYER_ID) ? "MENCARI DRIVER" : "DRIVER MENUJU LOKASI"));
    } else {
        format(stLine, sizeof(stLine), "STATUS DRIVER: %s  ~w~- Pilih aksi atau ambil order warga di bawah",
            gKOjol_OnBid[playerid] ? "~g~ON-BID (TERIMA ORDER)" : "~y~OFF-BID");
    }
    KEco_AddSprite(playerid, 150.0, 142.0, 340.0, 22.0, "LD_SPAC:white", 0x0E2B19D8);
    KEco_AddText(playerid, 158.0, 147.5, stLine, 1, 0.15, 0.78, 1, 0xE2E8F0FF);

    // Live Pending Orders List (up to 4)
    for (new r = 0; r < 4; r++) gKOjol_RowMap[playerid][r] = -1;
    new shown = 0;
    for (new i = 0; i < KOJOL_MAX_ORDERS && shown < 4; i++) {
        if (!gKOjol_Orders[i][kojUsed] || gKOjol_Orders[i][kojDriver] != INVALID_PLAYER_ID) continue;
        if (!IsPlayerConnected(gKOjol_Orders[i][kojCustomer])) { gKOjol_Orders[i][kojUsed] = false; continue; }

        gKOjol_RowMap[playerid][shown] = i;
        new Float:ry = 172.0 + (float(shown) * 35.0);
        gKEco_BtnRow[playerid][shown] = KEco_AddSprite(playerid, 150.0, ry, 340.0, 31.0, "LD_SPAC:white", 0x0E2B19DD, true);
        KEco_AddSprite(playerid, 150.0, ry, 3.0, 31.0, "LD_SPAC:white", gKOjol_Orders[i][kojType] ? 0xF59E0BFF : 0x22C55EFF);
        KEco_AddText(playerid, 158.0, ry + 4.0,
            sprintf("[%s] %s - Lokasi: %s", gKOjol_Orders[i][kojType] ? "GL-EATS" : "GL-RIDE", ReturnName(gKOjol_Orders[i][kojCustomer], 0), gKOjol_Orders[i][kojLocName]),
            1, 0.155, 0.80, 1, 0xF8FAFCFF);
        KEco_AddText(playerid, 158.0, ry + 16.5, sprintf("Estimasi Ongkir: ~g~%s  ~w~- Klik baris untuk TERIMA ORDER", FormatNumber(gKOjol_Orders[i][kojFare])), 1, 0.135, 0.68, 1, 0x86B896FF);
        shown++;
    }
    if (shown == 0) {
        KEco_AddText(playerid, 320.0, 232.0, "Belum ada orderan masuk saat ini.", 1, 0.16, 0.84, 2, 0x4D7C5EFF);
    }

    // Bottom 4 Action Buttons
    gKEco_BtnAct[playerid][0] = KEco_AddSprite(playerid, 150.0, 328.0, 82.0, 26.0, "LD_SPAC:white", 0x16A34AFF, true);
    KEco_AddText(playerid, 191.0, 336.0, "PESAN OJEK", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    gKEco_BtnAct[playerid][1] = KEco_AddSprite(playerid, 236.0, 328.0, 82.0, 26.0, "LD_SPAC:white", 0xD97706FF, true);
    KEco_AddText(playerid, 277.0, 336.0, "PESAN MAKAN", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    gKEco_BtnAct[playerid][2] = KEco_AddSprite(playerid, 322.0, 328.0, 82.0, 26.0, "LD_SPAC:white", gKOjol_OnBid[playerid] ? 0x22E617FF : 0x1E3A29FF, true);
    KEco_AddText(playerid, 363.0, 336.0, gKOjol_OnBid[playerid] ? "ON-BID: ON" : "ON-BID: OFF", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    gKEco_BtnAct[playerid][3] = KEco_AddSprite(playerid, 408.0, 328.0, 82.0, 26.0, "LD_SPAC:white", (actIdx != -1) ? 0x16B81AFF : 0x12261AFF, true);
    KEco_AddText(playerid, 449.0, 336.0, (actIdx != -1 && gKOjol_Orders[actIdx][kojDriver] == playerid) ? "SELESAI" : "BATALKAN", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    KEco_ShowAll(playerid);
    return 1;
}

// ========================= UI 2: KAJUR-TRADE (LIVE STOCK MARKET & CRYPTO) =========================

static KEco_RenderTrade(playerid)
{
    KEco_DestroyUI(playerid);
    gKEco_UIMode[playerid] = KECO_UI_TRADE;

    KEco_AddSprite(playerid, 128.0, 108.0, 384.0, 260.0, "LD_SPAC:white", 0x07120BE6);
    KEco_AddSprite(playerid, 128.0, 108.0, 384.0,  26.0, "LD_SPAC:white", 0x07120BF2);
    KEco_AddSprite(playerid, 128.0, 108.0, 384.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KEco_AddText(playerid, 138.0, 115.0, sprintf("GL-TRADE  -  BURSA SAHAM & KRIPTO KOTA  (Bank: %s)", FormatNumber(PlayerData[playerid][pBankMoney])), 2, 0.15, 0.82, 1, 0xF8FAFCFF);

    gKEco_BtnClose[playerid] = KEco_AddSprite(playerid, 488.0, 113.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KEco_AddText(playerid, 497.0, 115.5, "X", 2, 0.15, 0.85, 2, 0xFFFFFFFF);

    // Left Side: 4 Clickable Asset Cards (x=136..312)
    for (new t = 0; t < KTRD_COUNT; t++) {
        new Float:ry = 144.0 + (float(t) * 45.0);
        new bool:sel = (gKTrd_SelTicker[playerid] == t);
        new diff = gKStocks[t][kstPrice] - gKStocks[t][kstPrevPrice];
        new pct = (gKStocks[t][kstPrevPrice] > 0) ? ((diff * 100) / gKStocks[t][kstPrevPrice]) : 0;
        new dummyAvg, mySh = KTrd_GetMyShares(playerid, t, dummyAvg);

        gKEco_BtnRow[playerid][t] = KEco_AddSprite(playerid, 136.0, ry, 176.0, 40.0, "LD_SPAC:white", sel ? 0x0E2B19EE : 0x0E2B19D8, true);
        KEco_AddSprite(playerid, 136.0, ry, 3.0, 40.0, "LD_SPAC:white", (diff >= 0) ? 0x22C55EFF : 0xEF4444FF);
        KEco_AddText(playerid, 144.0, ry + 4.0,  sprintf("%s  -  %s", gKStocks[t][kstCode], gKStocks[t][kstName]), 2, 0.125, 0.68, 1, 0xF8FAFCFF);
        KEco_AddText(playerid, 144.0, ry + 18.0, sprintf("Harga: ~w~%s  %s(%s%d%%)  ~g~~h~Milik: %d",
            FormatNumber(gKStocks[t][kstPrice]), (diff >= 0) ? "~g~" : "~r~", (diff >= 0) ? "+" : "", pct, mySh), 1, 0.135, 0.70, 1, 0xDCFCE7FF);
    }

    // Right Side: Live 8-Bar Mini Price Trend Chart (x=322..502, y=144..284)
    new st = gKTrd_SelTicker[playerid];
    KEco_AddSprite(playerid, 322.0, 144.0, 180.0, 136.0, "LD_SPAC:white", 0x07120BE8);
    KEco_AddText(playerid, 330.0, 149.0, sprintf("GRAFIK %s (8 SIKLUS TERAKHIR)", gKStocks[st][kstCode]), 2, 0.12, 0.64, 1, 0x8EFF78FF);

    new minH = gKStocks[st][kstHist][0], maxH = gKStocks[st][kstHist][0];
    for (new h = 1; h < 8; h++) {
        if (gKStocks[st][kstHist][h] < minH) minH = gKStocks[st][kstHist][h];
        if (gKStocks[st][kstHist][h] > maxH) maxH = gKStocks[st][kstHist][h];
    }
    new span = maxH - minH;
    if (span < 10) span = 10;

    for (new h = 0; h < 8; h++) {
        new Float:norm = float(gKStocks[st][kstHist][h] - minH) / float(span);
        new Float:bh = 16.0 + (norm * 72.0);
        new Float:bx = 332.0 + (float(h) * 20.5);
        new Float:by = 266.0 - bh;
        new bCol = (h > 0 && gKStocks[st][kstHist][h] < gKStocks[st][kstHist][h - 1]) ? 0xEF4444EE : 0x22C55EEE;
        KEco_AddSprite(playerid, bx, by, 14.0, bh, "LD_SPAC:white", bCol);
    }

    new avgP, myS = KTrd_GetMyShares(playerid, st, avgP);
    new pnl = (myS > 0) ? ((gKStocks[st][kstPrice] - avgP) * myS) : 0;
    KEco_AddText(playerid, 326.0, 287.0, sprintf("PORTOFOLIO: ~g~~h~%d Lot  ~w~Avg: %s  P/L: %s%s",
        myS, FormatNumber(avgP), (pnl >= 0) ? "~g~+" : "~r~", FormatNumber(pnl)), 1, 0.14, 0.72, 1, 0xE2E8F0FF);

    // Buy & Sell Buttons
    gKEco_BtnAct[playerid][0] = KEco_AddSprite(playerid, 322.0, 326.0, 86.0, 28.0, "LD_SPAC:white", 0x16A34AFF, true);
    KEco_AddText(playerid, 365.0, 334.0, "BELI LOT", 2, 0.14, 0.76, 2, 0xFFFFFFFF);

    gKEco_BtnAct[playerid][1] = KEco_AddSprite(playerid, 416.0, 326.0, 86.0, 28.0, "LD_SPAC:white", 0xDC2626FF, true);
    KEco_AddText(playerid, 459.0, 334.0, "JUAL LOT", 2, 0.14, 0.76, 2, 0xFFFFFFFF);

    KEco_AddText(playerid, 136.0, 334.0, "Fee transaksi 2% - Harga berubah dari aktivitas SPBU/Resto/Kota!", 1, 0.13, 0.68, 1, 0x86B896FF);
    KEco_ShowAll(playerid);
    return 1;
}

// ========================= UI 3: KAJUR-MART / OLX KOTA (OFFLINE ESCROW) =========================

static KEco_RenderOLX(playerid)
{
    KEco_DestroyUI(playerid);
    gKEco_UIMode[playerid] = KECO_UI_OLX;

    if (gKOLX_Page[playerid] < 0) gKOLX_Page[playerid] = 0;

    // Check pending offline payout balance
    new pq[128], pendingPay = 0;
    mysql_format(g_iHandle, pq, sizeof(pq), "SELECT IFNULL(SUM(`amount`), 0) AS `s` FROM `kajur_market_payout` WHERE `seller_char_id` = %d", PlayerData[playerid][pID]);
    new Cache:pRes = mysql_query(g_iHandle, pq);
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "s", pendingPay);
    cache_delete(pRes);

    KEco_AddSprite(playerid, 130.0, 108.0, 380.0, 260.0, "LD_SPAC:white", 0x07120BE6);
    KEco_AddSprite(playerid, 130.0, 108.0, 380.0,  26.0, "LD_SPAC:white", 0x0E2B19F2);
    KEco_AddSprite(playerid, 130.0, 108.0, 380.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KEco_AddText(playerid, 140.0, 115.0, sprintf("GL-MART / OLX KOTA (ESCROW)  -  Saldo Klaim: %s", FormatNumber(pendingPay)), 2, 0.145, 0.80, 1, 0xF8FAFCFF);

    gKEco_BtnClose[playerid] = KEco_AddSprite(playerid, 486.0, 113.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KEco_AddText(playerid, 495.0, 115.5, "X", 2, 0.15, 0.85, 2, 0xFFFFFFFF);

    for (new r = 0; r < 4; r++) {
        gKOLX_RowID[playerid][r] = 0;
        gKOLX_RowSellerCid[playerid][r] = 0;
        gKOLX_RowPrice[playerid][r] = 0;
        gKOLX_RowQty[playerid][r] = 0;
        gKOLX_RowModel[playerid][r] = 0;
        gKOLX_RowItem[playerid][r][0] = EOS;
    }

    new q[220];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `id`, `seller_char_id`, `seller_name`, `item_name`, `item_model`, `quantity`, `price` \
         FROM `kajur_market` ORDER BY `id` DESC LIMIT 5 OFFSET %d", gKOLX_Page[playerid] * 4);
    new Cache:res = mysql_query(g_iHandle, q);
    new rows = cache_num_rows();
    gKOLX_HasNext[playerid] = (rows > 4);

    if (rows == 0 && gKOLX_Page[playerid] > 0) {
        cache_delete(res);
        gKOLX_Page[playerid] = 0;
        KEco_RenderOLX(playerid);
        return 1;
    }

    if (rows == 0) {
        KEco_AddText(playerid, 320.0, 224.0, "Pasar OLX masih kosong. Klik + JUAL BARANG untuk pasang iklan!", 1, 0.155, 0.80, 2, 0x86B896FF);
    } else {
        for (new r = 0; r < rows && r < 4; r++) {
            new sellerLbl[24], safeIt[32];
            cache_get_value_name_int(r, "id", gKOLX_RowID[playerid][r]);
            cache_get_value_name_int(r, "seller_char_id", gKOLX_RowSellerCid[playerid][r]);
            cache_get_value_name(r, "seller_name", sellerLbl, sizeof(sellerLbl));
            cache_get_value_name(r, "item_name", gKOLX_RowItem[playerid][r], 36);
            cache_get_value_name_int(r, "item_model", gKOLX_RowModel[playerid][r]);
            cache_get_value_name_int(r, "quantity", gKOLX_RowQty[playerid][r]);
            cache_get_value_name_int(r, "price", gKOLX_RowPrice[playerid][r]);

            KEco_Sanitize(gKOLX_RowItem[playerid][r], safeIt, sizeof(safeIt));
            new Float:ry = 142.0 + (float(r) * 43.0);
            new bool:sel = (gKOLX_SelRow[playerid] == r);

            gKEco_BtnRow[playerid][r] = KEco_AddSprite(playerid, 140.0, ry, 360.0, 39.0, "LD_SPAC:white", sel ? 0x0E2B19EE : 0x0E2B19DC, true);
            KEco_AddPreview(playerid, 144.0, ry + 2.0, 34.0, 34.0, gKOLX_RowModel[playerid][r]);
            KEco_AddText(playerid, 184.0, ry + 5.0,  sprintf("%s  (x%d)", safeIt, gKOLX_RowQty[playerid][r]), 2, 0.145, 0.78, 1, 0xF8FAFCFF);
            KEco_AddText(playerid, 184.0, ry + 20.0, sprintf("Penjual: %s  -  #%d", sellerLbl, gKOLX_RowID[playerid][r]), 1, 0.135, 0.68, 1, 0x86B896FF);
            KEco_AddText(playerid, 492.0, ry + 12.0, FormatNumber(gKOLX_RowPrice[playerid][r]), 2, 0.16, 0.85, 3, 0x22C55EFF);
        }
    }
    cache_delete(res);

    // Bottom Action Bar: < | BELI | + JUAL | KLAIM / BATAL | >
    gKEco_BtnAct[playerid][0] = KEco_AddSprite(playerid, 140.0, 328.0, 24.0, 26.0, "LD_SPAC:white", 0x12261AFF, true);
    KEco_AddText(playerid, 152.0, 335.5, "<", 2, 0.15, 0.80, 2, 0xE2E8F0FF);

    gKEco_BtnAct[playerid][1] = KEco_AddSprite(playerid, 168.0, 328.0, 96.0, 26.0, "LD_SPAC:white", 0x16A34AFF, true);
    KEco_AddText(playerid, 216.0, 336.0, "BELI SEKARANG", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    gKEco_BtnAct[playerid][2] = KEco_AddSprite(playerid, 268.0, 328.0, 96.0, 26.0, "LD_SPAC:white", 0x16B81AFF, true);
    KEco_AddText(playerid, 316.0, 336.0, "+ JUAL BARANG", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    gKEco_BtnAct[playerid][3] = KEco_AddSprite(playerid, 368.0, 328.0, 104.0, 26.0, "LD_SPAC:white", (pendingPay > 0) ? 0xD97706FF : 0x27593AFF, true);
    KEco_AddText(playerid, 420.0, 336.0, (pendingPay > 0) ? "KLAIM SALDO" : "BATALKAN MILIK", 2, 0.12, 0.68, 2, 0xFFFFFFFF);

    gKEco_BtnAct[playerid][4] = KEco_AddSprite(playerid, 476.0, 328.0, 24.0, 26.0, "LD_SPAC:white", 0x12261AFF, true);
    KEco_AddText(playerid, 488.0, 335.5, ">", 2, 0.15, 0.80, 2, 0xE2E8F0FF);

    KEco_ShowAll(playerid);
    return 1;
}

// ========================= DIALOGS (OJOL, STOCKS, OLX) =========================

Dialog:KOjolEatsMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (KOjol_FindActiveForPlayer(playerid) != -1)
        return SendErrorMessage(playerid, "Kamu masih memiliki order Ojol aktif.");
    if (gettime() - gKOjol_LastOrder[playerid] < 90)
        return SendErrorMessage(playerid, "Tunggu %d detik sebelum memesan lagi.", 90 - (gettime() - gKOjol_LastOrder[playerid]));

    static const foodPrice[4] = { 65, 80, 55, 110 };
    if (listitem < 0 || listitem >= 4) return 1;
    if (GetMoney(playerid) < foodPrice[listitem] && PlayerData[playerid][pBankMoney] < foodPrice[listitem])
        return SendErrorMessage(playerid, "Saldo tidak cukup (%s).", FormatNumber(foodPrice[listitem]));

    new slot = -1;
    for (new i = 0; i < KOJOL_MAX_ORDERS; i++) if (!gKOjol_Orders[i][kojUsed]) { slot = i; break; }
    if (slot == -1) return SendErrorMessage(playerid, "Antrian order penuh, coba sebentar lagi.");

    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);
    gKOjol_LastOrder[playerid] = gettime();
    gKOjol_Orders[slot][kojUsed] = true;
    gKOjol_Orders[slot][kojType] = 1;
    gKOjol_Orders[slot][kojCustomer] = playerid;
    gKOjol_Orders[slot][kojDriver] = INVALID_PLAYER_ID;
    gKOjol_Orders[slot][kojFare] = foodPrice[listitem];
    gKOjol_Orders[slot][kojFoodIdx] = listitem;
    gKOjol_Orders[slot][kojCustX] = px;
    gKOjol_Orders[slot][kojCustY] = py;
    gKOjol_Orders[slot][kojCustZ] = pz;
    format(gKOjol_Orders[slot][kojLocName], 32, "%s", GetLocation(px, py, pz));
    gKOjol_Orders[slot][kojCreatedAt] = gettime();

    ShowKajurToast(playerid, TOAST_SUCCESS, "GL-EATS DIPESAN", "Order makanan dikirim ke semua driver Ojol On-Bid!", 4500);
    foreach (new d : Player) {
        if (IsPlayerConnected(d) && d != playerid && gKOjol_OnBid[d]) {
            CallLocalFunction("KajurPhone_PopOut", "ddss", d, 0, "GL-EATS", sprintf("Order antar makanan ke %s (%s) - /ojol", gKOjol_Orders[slot][kojLocName], FormatNumber(foodPrice[listitem])));
        }
    }
    if (gKEco_UIMode[playerid] == KECO_UI_OJOL) KEco_RenderOjol(playerid);
    return 1;
}

Dialog:KOjolRate(playerid, response, listitem, inputtext[])
{
    if (!response || gKOjol_RateDriverCid[playerid] <= 0) return 1;
    new stars = listitem + 1;
    if (stars < 1 || stars > 5) stars = 5;

    new q[196];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_ojol_ratings` (`driver_char_id`, `rater_char_id`, `stars`) VALUES (%d, %d, %d)",
        gKOjol_RateDriverCid[playerid], PlayerData[playerid][pID], stars);
    mysql_tquery(g_iHandle, q);
    gKOjol_RateDriverCid[playerid] = 0;

    ShowKajurToast(playerid, TOAST_SUCCESS, "TERIMA KASIH!", sprintf("Kamu memberi rating %d Bintang untuk driver %s!", stars, gKOjol_RateDriverName[playerid]), 3500);
    return 1;
}

Dialog:KTrdQtyPrompt(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new lots = strval(inputtext);
    if (lots < 1 || lots > 200) return SendErrorMessage(playerid, "Masukkan jumlah lot antara 1 - 200.");
    if (gettime() - gKTrd_LastTrade[playerid] < 30)
        return SendErrorMessage(playerid, "Tunggu %d detik sebelum transaksi saham berikutnya.", 30 - (gettime() - gKTrd_LastTrade[playerid]));

    new t = gKTrd_SelTicker[playerid];
    new price = gKStocks[t][kstPrice];
    new curAvg, curSh = KTrd_GetMyShares(playerid, t, curAvg);
    new q[256];

    if (gKTrd_PendingBuy[playerid] == 1) {
        if (curSh + lots > 500) return SendErrorMessage(playerid, "Maksimal kepemilikan 500 Lot per saham (saat ini: %d).", curSh);
        new cost = (price * lots);
        new fee = (cost * 2) / 100;
        if (fee < 1) fee = 1;
        new total = cost + fee;
        if (PlayerData[playerid][pBankMoney] < total)
            return SendErrorMessage(playerid, "Saldo Bank kurang! Butuh %s (termasuk fee 2%%).", FormatNumber(total));

        PlayerData[playerid][pBankMoney] -= total;
        new newSh = curSh + lots;
        new newAvg = ((curSh * curAvg) + (lots * price)) / newSh;

        mysql_format(g_iHandle, q, sizeof(q),
            "INSERT INTO `kajur_stock_hold` (`char_id`, `ticker_id`, `shares`, `avg_price`) VALUES (%d, %d, %d, %d) \
             ON DUPLICATE KEY UPDATE `shares` = %d, `avg_price` = %d",
            PlayerData[playerid][pID], t, newSh, newAvg, newSh, newAvg);
        new Cache:ins = mysql_query(g_iHandle, q); cache_delete(ins);

        gKTrd_LastTrade[playerid] = gettime();
        ShowKajurToast(playerid, TOAST_SUCCESS, "BELI SAHAM SUKSES", sprintf("Membeli %d Lot %s seharga %s (via Bank).", lots, gKStocks[t][kstCode], FormatNumber(total)), 4500);
    } else {
        if (lots > curSh) return SendErrorMessage(playerid, "Kamu hanya punya %d Lot %s.", curSh, gKStocks[t][kstCode]);
        new gross = price * lots;
        new fee = (gross * 2) / 100;
        if (fee < 1) fee = 1;
        new net = gross - fee;

        PlayerData[playerid][pBankMoney] += net;
        new rem = curSh - lots;
        if (rem <= 0) {
            mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_stock_hold` WHERE `char_id` = %d AND `ticker_id` = %d", PlayerData[playerid][pID], t);
        } else {
            mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_stock_hold` SET `shares` = %d WHERE `char_id` = %d AND `ticker_id` = %d", rem, PlayerData[playerid][pID], t);
        }
        new Cache:upd = mysql_query(g_iHandle, q); cache_delete(upd);

        gKTrd_LastTrade[playerid] = gettime();
        ShowKajurToast(playerid, TOAST_SUCCESS, "JUAL SAHAM SUKSES", sprintf("Menjual %d Lot %s -> +%s masuk Bank!", lots, gKStocks[t][kstCode], FormatNumber(net)), 4500);
    }
    if (gKEco_UIMode[playerid] == KECO_UI_TRADE) KEco_RenderTrade(playerid);
    return 1;
}

Dialog:KOLXPickItem(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (listitem < 0 || listitem >= gKOLX_SellInvCnt[playerid]) return 1;
    gKOLX_SellPickedSlot[playerid] = gKOLX_SellInvSlots[playerid][listitem];
    new slot = gKOLX_SellPickedSlot[playerid];
    new nm[36]; strunpack(nm, InventoryData[playerid][slot][invItem]);
    Dialog_Show(playerid, KOLXSetPrice, DIALOG_STYLE_INPUT, "OLX Kota - Atur Jumlah & Harga",
        WHITE"Item: "CYAN"%s "GREY"(Tersedia: %d)\n\n"WHITE"Format: "YELLOW"[Jumlah] [Total Harga ($10 - $5,000,000)]\n"GREY"Contoh: 1 500", "Pasang", "Batal", nm, InventoryData[playerid][slot][invQuantity]);
    return 1;
}

Dialog:KOLXSetPrice(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new qty, price;
    if (sscanf(inputtext, "dd", qty, price))
        return SendSyntaxMessage(playerid, "Format: [Jumlah] [Total Harga]");
    if (qty < 1 || price < 10 || price > 5000000)
        return SendErrorMessage(playerid, "Jumlah min 1 & harga harus $10 - $5,000,000.");

    new slot = gKOLX_SellPickedSlot[playerid];
    if (slot < 0 || slot >= MAX_INVENTORY || !InventoryData[playerid][slot][invExists] || InventoryData[playerid][slot][invQuantity] < qty)
        return SendErrorMessage(playerid, "Item di tas tidak mencukupi.");

    new nm[36], mdl = InventoryData[playerid][slot][invModel];
    strunpack(nm, InventoryData[playerid][slot][invItem]);
    if (!strcmp(nm, "GL Tablet", true))
        return SendErrorMessage(playerid, "GL Tablet pribadi tidak bisa dijual di OLX.");

    // Check max 5 listings/player
    new q[256];
    mysql_format(g_iHandle, q, sizeof(q), "SELECT COUNT(*) AS `c` FROM `kajur_market` WHERE `seller_char_id` = %d", PlayerData[playerid][pID]);
    new Cache:cRes = mysql_query(g_iHandle, q);
    new cnt = 0;
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "c", cnt);
    cache_delete(cRes);
    if (cnt >= 5) return SendErrorMessage(playerid, "Maksimal 5 iklan aktif di OLX Kota.");

    // Atomic Escrow: remove from inventory BEFORE inserting into DB!
    Inventory_Remove(playerid, nm, qty);
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_market` (`seller_char_id`, `seller_name`, `item_name`, `item_model`, `quantity`, `price`) VALUES (%d, '%e', '%e', %d, %d, %d)",
        PlayerData[playerid][pID], ReturnName(playerid, 0), nm, mdl, qty, price);
    new Cache:ins = mysql_query(g_iHandle, q); cache_delete(ins);

    ShowKajurToast(playerid, TOAST_SUCCESS, "TAYANG DI OLX!", sprintf("%dx %s dipasang seharga %s (Escrow Aman)!", qty, nm, FormatNumber(price)), 4500);
    if (gKEco_UIMode[playerid] == KECO_UI_OLX) KEco_RenderOLX(playerid);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurEco_OnClickTD(playerid, Text:clickedid);
public KajurEco_OnClickTD(playerid, Text:clickedid)
{
    if (gKEco_UIMode[playerid] == KECO_UI_NONE) return 0;
    if (Dialog_Opened(playerid)) return 1;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKEco_OpenTick[playerid] < 350) return 1;
        KajurEco_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurEco_OnClickPTD(playerid, PlayerText:playertextid);
public KajurEco_OnClickPTD(playerid, PlayerText:playertextid)
{
    new mode = gKEco_UIMode[playerid];
    if (mode == KECO_UI_NONE) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (playertextid == gKEco_BtnClose[playerid]) {
        KajurEco_CloseUI(playerid, true);
        return 1;
    }

    if (mode == KECO_UI_OJOL) {
        // Click pending order row -> ACCEPT ORDER as Driver!
        for (new r = 0; r < 4; r++) {
            if (playertextid == gKEco_BtnRow[playerid][r] && gKOjol_RowMap[playerid][r] != -1) {
                new idx = gKOjol_RowMap[playerid][r];
                if (!gKOjol_Orders[idx][kojUsed] || gKOjol_Orders[idx][kojDriver] != INVALID_PLAYER_ID) {
                    KEco_RenderOjol(playerid);
                    return 1;
                }
                if (gKOjol_Orders[idx][kojCustomer] == playerid)
                    return SendErrorMessage(playerid, "Tidak bisa mengambil orderan sendiri!");
                if (KOjol_FindActiveForPlayer(playerid) != -1)
                    return SendErrorMessage(playerid, "Selesaikan dulu orderan aktif kamu.");

                gKOjol_Orders[idx][kojDriver] = playerid;
                gKOjol_OnBid[playerid] = true;
                SetPlayerWaypoint(playerid, "Customer Ojol", gKOjol_Orders[idx][kojCustX], gKOjol_Orders[idx][kojCustY], gKOjol_Orders[idx][kojCustZ]);

                new cust = gKOjol_Orders[idx][kojCustomer];
                if (IsPlayerConnected(cust)) {
                    ShowKajurToast(cust, TOAST_SUCCESS, "DRIVER DITEMUKAN!", sprintf("Driver %s sedang menuju lokasimu!", ReturnName(playerid, 0)), 4500);
                }
                ShowKajurToast(playerid, TOAST_SUCCESS, "ORDER DITERIMA!", "GPS dipasang! Saat tiba dekat pemesan, klik SELESAI di /ojol.", 5000);
                KEco_RenderOjol(playerid);
                return 1;
            }
        }
        // Bottom buttons
        if (playertextid == gKEco_BtnAct[playerid][0]) {
            // PESAN OJEK (KajurRide)
            if (KOjol_FindActiveForPlayer(playerid) != -1) return SendErrorMessage(playerid, "Kamu sudah punya order aktif.");
            if (gettime() - gKOjol_LastOrder[playerid] < 90) return SendErrorMessage(playerid, "Tunggu %d detik sebelum memesan lagi.", 90 - (gettime() - gKOjol_LastOrder[playerid]));
            if (GetMoney(playerid) < 40 && PlayerData[playerid][pBankMoney] < 40) return SendErrorMessage(playerid, "Minimal saldo $40 untuk memesan GLRide.");

            new slot = -1;
            for (new i = 0; i < KOJOL_MAX_ORDERS; i++) if (!gKOjol_Orders[i][kojUsed]) { slot = i; break; }
            if (slot == -1) return SendErrorMessage(playerid, "Antrian ojol penuh.");

            new Float:px, Float:py, Float:pz; GetPlayerPos(playerid, px, py, pz);
            gKOjol_LastOrder[playerid] = gettime();
            gKOjol_Orders[slot][kojUsed] = true;
            gKOjol_Orders[slot][kojType] = 0;
            gKOjol_Orders[slot][kojCustomer] = playerid;
            gKOjol_Orders[slot][kojDriver] = INVALID_PLAYER_ID;
            gKOjol_Orders[slot][kojFare] = 75;
            gKOjol_Orders[slot][kojCustX] = px; gKOjol_Orders[slot][kojCustY] = py; gKOjol_Orders[slot][kojCustZ] = pz;
            format(gKOjol_Orders[slot][kojLocName], 32, "%s", GetLocation(px, py, pz));
            gKOjol_Orders[slot][kojCreatedAt] = gettime();

            ShowKajurToast(playerid, TOAST_SUCCESS, "GL-RIDE DIPESAN", "Mencari driver Ojol terdekat di kota...", 4500);
            foreach (new d : Player) {
                if (IsPlayerConnected(d) && d != playerid && gKOjol_OnBid[d]) {
                    CallLocalFunction("KajurPhone_PopOut", "ddss", d, 0, "GL-RIDE", sprintf("Jemput %s di %s ($75) - /ojol", ReturnName(playerid, 0), gKOjol_Orders[slot][kojLocName]));
                }
            }
            KEco_RenderOjol(playerid);
            return 1;
        }
        if (playertextid == gKEco_BtnAct[playerid][1]) {
            Dialog_Show(playerid, KOjolEatsMenu, DIALOG_STYLE_LIST, "GLEats - Menu JOKS Lounge & Resto",
                WHITE"1. Paket Cheeseburger + Sprunk\t"GREEN"$65\n\
                "WHITE"2. Paket Steak Special JOKS\t"GREEN"$80\n\
                "WHITE"3. Kopi Susu + Snack Ringan\t"GREEN"$55\n\
                "WHITE"4. Paket Jumbo Keluarga (2x Makan + 2x Minum)\t"GREEN"$110", "Pesan", "Batal");
            return 1;
        }
        if (playertextid == gKEco_BtnAct[playerid][2]) {
            gKOjol_OnBid[playerid] = !gKOjol_OnBid[playerid];
            ShowKajurToast(playerid, TOAST_INFO, "DRIVER OJOL", gKOjol_OnBid[playerid] ? "Mode ON-BID aktif! Order akan muncul via Pop-Out HP." : "Mode ON-BID dimatikan.", 3500);
            KEco_RenderOjol(playerid);
            return 1;
        }
        if (playertextid == gKEco_BtnAct[playerid][3]) {
            new idx = KOjol_FindActiveForPlayer(playerid);
            if (idx == -1) return 1;
            if (gKOjol_Orders[idx][kojDriver] == playerid) {
                new cust = gKOjol_Orders[idx][kojCustomer];
                if (!IsPlayerConnected(cust)) { gKOjol_Orders[idx][kojUsed] = false; KEco_RenderOjol(playerid); return 1; }
                new Float:cx, Float:cy, Float:cz; GetPlayerPos(cust, cx, cy, cz);
                if (!IsPlayerInRangeOfPoint(playerid, 15.0, cx, cy, cz))
                    return SendErrorMessage(playerid, "Dekati pemesan (maks 15m) untuk menyelesaikan pengantaran!");

                new fare = gKOjol_Orders[idx][kojFare];
                if (GetMoney(cust) < fare && PlayerData[cust][pBankMoney] < fare) {
                    gKOjol_Orders[idx][kojUsed] = false;
                    DisablePlayerCheckpoint(playerid);
                    ShowKajurToast(cust, TOAST_ERROR, "ORDER BATAL", "Saldo Cash & Bank kamu tidak cukup untuk bayar ongkir Ojol!", 4500);
                    ShowKajurToast(playerid, TOAST_ERROR, "PEMESAN GAGAL BAYAR", sprintf("Cash & Bank %s tidak cukup! Order dibatalkan.", ReturnName(cust, 0)), 4500);
                    KEco_RenderOjol(playerid);
                    return 1;
                }
                if (GetMoney(cust) >= fare) GiveMoney(cust, -fare);
                else PlayerData[cust][pBankMoney] -= fare;
                GiveMoney(playerid, fare);

                if (gKOjol_Orders[idx][kojType] == 1) {
                    // Deliver food items to customer!
                    new foodQty = (gKOjol_Orders[idx][kojFoodIdx] == 3) ? 2 : 1;
                    new bSlot = Inventory_Add(cust, "Cheeseburger", 2703, foodQty);
                    new sSlot = Inventory_Add(cust, "Sprunk", 1546, foodQty);
                    if (bSlot == -1 || sSlot == -1) {
                        ShowKajurToast(cust, TOAST_WARNING, "TAS PENUH!", "Sebagian makanan GL-Eats tidak muat masuk ke tas kamu!", 4500);
                    }
                    KajurTrade_PushSignal(1, 2); // Boost LS-FOOD!
                }
                gKOjol_Orders[idx][kojUsed] = false;
                DisablePlayerCheckpoint(playerid);
                CallLocalFunction("KajurPass_AddXP", "dds", playerid, 30, "Pengantaran Ojol Selesai");
                CallLocalFunction("KajurOnb_Advance", "dd", playerid, 5);
                SQL_SaveCharacter(cust);
                SQL_SaveCharacter(playerid);

                ShowKajurToast(playerid, TOAST_SUCCESS, "ORDER SELESAI!", sprintf("Upah +%s diterima! (+30 City Pass XP)", FormatNumber(fare)), 4500);
                gKOjol_RateDriverCid[cust] = PlayerData[playerid][pID];
                format(gKOjol_RateDriverName[cust], 24, "%s", ReturnName(playerid, 0));
                Dialog_Show(cust, KOjolRate, DIALOG_STYLE_LIST, sprintf("Beri Rating Driver: %s", ReturnName(playerid, 0)),
                    YELLOW"1 Bintang (Kurang)\n2 Bintang (Biasa)\n3 Bintang (Bagus)\n4 Bintang (Sangat Bagus)\n"GREEN"5 Bintang (Sempurna!)", "Kirim", "Lewati");
                KEco_RenderOjol(playerid);
            } else {
                gKOjol_Orders[idx][kojUsed] = false;
                ShowKajurToast(playerid, TOAST_WARNING, "ORDER DIBATALKAN", "Order Ojol kamu telah dibatalkan.", 3000);
                KEco_RenderOjol(playerid);
            }
            return 1;
        }
    } else if (mode == KECO_UI_TRADE) {
        for (new t = 0; t < KTRD_COUNT; t++) {
            if (playertextid == gKEco_BtnRow[playerid][t]) {
                gKTrd_SelTicker[playerid] = t;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                KEco_RenderTrade(playerid);
                return 1;
            }
        }
        if (playertextid == gKEco_BtnAct[playerid][0]) {
            gKTrd_PendingBuy[playerid] = 1;
            new t = gKTrd_SelTicker[playerid];
            Dialog_Show(playerid, KTrdQtyPrompt, DIALOG_STYLE_INPUT, sprintf("Beli %s (%s/Lot)", gKStocks[t][kstCode], FormatNumber(gKStocks[t][kstPrice])),
                WHITE"Saldo Bank: "GREEN"%s\n"WHITE"Masukkan jumlah Lot yang ingin dibeli (1-200, fee 2%%):", "Beli", "Batal", FormatNumber(PlayerData[playerid][pBankMoney]));
            return 1;
        }
        if (playertextid == gKEco_BtnAct[playerid][1]) {
            gKTrd_PendingBuy[playerid] = 2;
            new t = gKTrd_SelTicker[playerid];
            new dAvg, sh = KTrd_GetMyShares(playerid, t, dAvg);
            Dialog_Show(playerid, KTrdQtyPrompt, DIALOG_STYLE_INPUT, sprintf("Jual %s (%s/Lot)", gKStocks[t][kstCode], FormatNumber(gKStocks[t][kstPrice])),
                WHITE"Kepemilikan kamu: "CYAN"%d Lot\n"WHITE"Masukkan jumlah Lot yang ingin dijual (fee 2%%):", "Jual", "Batal", sh);
            return 1;
        }
    } else if (mode == KECO_UI_OLX) {
        for (new r = 0; r < 4; r++) {
            if (playertextid == gKEco_BtnRow[playerid][r] && gKOLX_RowID[playerid][r] > 0) {
                gKOLX_SelRow[playerid] = r;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                KEco_RenderOLX(playerid);
                return 1;
            }
        }
        if (playertextid == gKEco_BtnAct[playerid][0] && gKOLX_Page[playerid] > 0) { gKOLX_Page[playerid]--; gKOLX_SelRow[playerid] = -1; KEco_RenderOLX(playerid); return 1; }
        if (playertextid == gKEco_BtnAct[playerid][4] && gKOLX_HasNext[playerid]) { gKOLX_Page[playerid]++; gKOLX_SelRow[playerid] = -1; KEco_RenderOLX(playerid); return 1; }
        if (playertextid == gKEco_BtnAct[playerid][2]) {
            // + JUAL BARANG
            new listStr[768], cnt = 0;
            for (new i = 0; i < MAX_INVENTORY && cnt < 20; i++) {
                if (InventoryData[playerid][i][invExists] && InventoryData[playerid][i][invQuantity] > 0) {
                    new nm[36]; strunpack(nm, InventoryData[playerid][i][invItem]);
                    if (!strcmp(nm, "GL Tablet", true)) continue;
                    gKOLX_SellInvSlots[playerid][cnt++] = i;
                    format(listStr, sizeof(listStr), "%s%s (x%d)\n", listStr, nm, InventoryData[playerid][i][invQuantity]);
                }
            }
            gKOLX_SellInvCnt[playerid] = cnt;
            if (!cnt) return SendErrorMessage(playerid, "Tas kamu kosong, tidak ada barang untuk dijual.");
            Dialog_Show(playerid, KOLXPickItem, DIALOG_STYLE_LIST, "OLX Kota - Pilih Item untuk Dijual", listStr, "Pilih", "Batal");
            return 1;
        }
        if (playertextid == gKEco_BtnAct[playerid][1]) {
            // BELI SEKARANG (Atomic DB Escrow Purchase!)
            new r = gKOLX_SelRow[playerid];
            if (r < 0 || r >= 4 || gKOLX_RowID[playerid][r] <= 0)
                return SendErrorMessage(playerid, "Klik dulu barang yang ingin dibeli!");
            new lid = gKOLX_RowID[playerid][r];
            if (gKOLX_RowSellerCid[playerid][r] == PlayerData[playerid][pID])
                return SendErrorMessage(playerid, "Tidak bisa membeli iklan sendiri! Gunakan tombol BATALKAN.");

            // Live DB re-verify to prevent double-buy race condition!
            new q[256];
            mysql_format(g_iHandle, q, sizeof(q), "SELECT `seller_char_id`, `item_name`, `item_model`, `quantity`, `price` FROM `kajur_market` WHERE `id` = %d LIMIT 1", lid);
            new Cache:chk = mysql_query(g_iHandle, q);
            if (cache_num_rows() == 0) {
                cache_delete(chk);
                ShowKajurToast(playerid, TOAST_ERROR, "TERJUAL", "Barang ini baru saja dibeli warga lain!", 3500);
                KEco_RenderOLX(playerid);
                return 1;
            }
            new sCid, itName[36], itMdl, itQty, itPrice;
            cache_get_value_name_int(0, "seller_char_id", sCid);
            cache_get_value_name(0, "item_name", itName, sizeof(itName));
            cache_get_value_name_int(0, "item_model", itMdl);
            cache_get_value_name_int(0, "quantity", itQty);
            cache_get_value_name_int(0, "price", itPrice);
            cache_delete(chk);

            if (GetMoney(playerid) < itPrice && PlayerData[playerid][pBankMoney] < itPrice)
                return SendErrorMessage(playerid, "Uang Cash & Bank kamu tidak cukup (%s).", FormatNumber(itPrice));

            if (Inventory_Add(playerid, itName, itMdl, itQty) == -1)
                return 1;

            if (GetMoney(playerid) >= itPrice) GiveMoney(playerid, -itPrice);
            else PlayerData[playerid][pBankMoney] -= itPrice;

            mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_market` WHERE `id` = %d", lid);
            new Cache:del = mysql_query(g_iHandle, q); cache_delete(del);

            // Credit seller immediately if online, else queue in kajur_market_payout (Offline Escrow!)
            new bool:paidOnline = false;
            foreach (new s : Player) {
                if (IsPlayerConnected(s) && PlayerData[s][pID] == sCid) {
                    PlayerData[s][pBankMoney] += itPrice;
                    ShowKajurToast(s, TOAST_SUCCESS, "OLX TERJUAL!", sprintf("%dx %s terjual -> +%s masuk Bank!", itQty, itName, FormatNumber(itPrice)), 5000);
                    paidOnline = true;
                    break;
                }
            }
            if (!paidOnline) {
                mysql_format(g_iHandle, q, sizeof(q), "INSERT INTO `kajur_market_payout` (`seller_char_id`, `amount`) VALUES (%d, %d)", sCid, itPrice);
                mysql_tquery(g_iHandle, q);
            }

            ShowKajurToast(playerid, TOAST_SUCCESS, "PEMBELIAN OLX SUKSES!", sprintf("Membeli %dx %s seharga %s!", itQty, itName, FormatNumber(itPrice)), 4500);
            gKOLX_SelRow[playerid] = -1;
            KEco_RenderOLX(playerid);
            return 1;
        }
        if (playertextid == gKEco_BtnAct[playerid][3]) {
            // Claim offline payout OR cancel selected own listing
            new q[220];
            mysql_format(g_iHandle, q, sizeof(q), "SELECT IFNULL(SUM(`amount`), 0) AS `s` FROM `kajur_market_payout` WHERE `seller_char_id` = %d", PlayerData[playerid][pID]);
            new Cache:pRes = mysql_query(g_iHandle, q);
            new pay = 0;
            if (cache_num_rows() > 0) cache_get_value_name_int(0, "s", pay);
            cache_delete(pRes);

            if (pay > 0) {
                mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_market_payout` WHERE `seller_char_id` = %d", PlayerData[playerid][pID]);
                new Cache:dRes = mysql_query(g_iHandle, q); cache_delete(dRes);
                PlayerData[playerid][pBankMoney] += pay;
                ShowKajurToast(playerid, TOAST_SUCCESS, "SALDO OLX DIKLAIM", sprintf("+%s hasil jualan offline masuk rekening Bank!", FormatNumber(pay)), 4500);
                KEco_RenderOLX(playerid);
                return 1;
            }
            new r = gKOLX_SelRow[playerid];
            if (r >= 0 && r < 4 && gKOLX_RowID[playerid][r] > 0 && gKOLX_RowSellerCid[playerid][r] == PlayerData[playerid][pID]) {
                new lid = gKOLX_RowID[playerid][r];
                mysql_format(g_iHandle, q, sizeof(q),
                    "SELECT `item_name`, `item_model`, `quantity` FROM `kajur_market` WHERE `id` = %d AND `seller_char_id` = %d LIMIT 1",
                    lid, PlayerData[playerid][pID]);
                new Cache:vRes = mysql_query(g_iHandle, q);
                if (cache_num_rows() == 0) {
                    cache_delete(vRes);
                    ShowKajurToast(playerid, TOAST_ERROR, "SUDAH TERJUAL", "Iklan ini sudah dibeli orang lain.", 3500);
                    gKOLX_SelRow[playerid] = -1;
                    KEco_RenderOLX(playerid);
                    return 1;
                }
                new olxName[36], olxModel, olxQty;
                cache_get_value_name(0, "item_name", olxName, sizeof(olxName));
                cache_get_value_name_int(0, "item_model", olxModel);
                cache_get_value_name_int(0, "quantity", olxQty);
                cache_delete(vRes);

                if (Inventory_Add(playerid, olxName, olxModel, olxQty) == -1) return 1;

                mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_market` WHERE `id` = %d AND `seller_char_id` = %d", lid, PlayerData[playerid][pID]);
                new Cache:dRes = mysql_query(g_iHandle, q); cache_delete(dRes);
                ShowKajurToast(playerid, TOAST_INFO, "IKLAN DIBATALKAN", "Barang dikembalikan utuh ke tas kamu.", 3500);
                gKOLX_SelRow[playerid] = -1;
                KEco_RenderOLX(playerid);
            } else {
                ShowKajurToast(playerid, TOAST_WARNING, "PILIH IKLANMU", "Klik salah satu iklan milikmu sendiri untuk membatalkannya.", 3500);
            }
            return 1;
        }
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:ojol(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);
    gKEco_OpenTick[playerid] = GetTickCount();
    KEco_RenderOjol(playerid);
    SelectTextDraw(playerid, 0x22C55EFF);
    return 1;
}

CMD:kajureats(playerid, params[]) return cmd_ojol(playerid, params);
CMD:kajurride(playerid, params[]) return cmd_ojol(playerid, params);

CMD:onbid(playerid, params[])
{
    gKOjol_OnBid[playerid] = !gKOjol_OnBid[playerid];
    ShowKajurToast(playerid, TOAST_INFO, "DRIVER OJOL", gKOjol_OnBid[playerid] ? "Mode ON-BID aktif! Order masuk lewat Pop-Out HP." : "Mode ON-BID dimatikan.", 3500);
    return 1;
}

CMD:saham(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);
    gKEco_OpenTick[playerid] = GetTickCount();
    KEco_RenderTrade(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

CMD:trade(playerid, params[]) return cmd_saham(playerid, params);

CMD:olx(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);
    gKOLX_Page[playerid] = 0;
    gKOLX_SelRow[playerid] = -1;
    gKEco_OpenTick[playerid] = GetTickCount();
    KEco_RenderOLX(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

CMD:pasar(playerid, params[]) return cmd_olx(playerid, params);
CMD:kajurmart(playerid, params[]) return cmd_olx(playerid, params);

// ========================= MYSQL INIT & HOOKS =========================

static KEco_InitStocks()
{
    static const codes[KTRD_COUNT][12] = { "LS-OIL", "LS-FOOD", "AUTO-LS", "KJR-COIN" };
    static const names[KTRD_COUNT][24] = { "Energi & SPBU", "Kuliner & Resto", "Otomotif LS", "Kripto Kota" };
    static const baseP[KTRD_COUNT]     = { 120, 85, 210, 350 };
    static const minP[KTRD_COUNT]      = { 50,  40, 100, 120 };
    static const maxP[KTRD_COUNT]      = { 450, 300, 750, 1500 };

    for (new t = 0; t < KTRD_COUNT; t++) {
        format(gKStocks[t][kstCode], 12, "%s", codes[t]);
        format(gKStocks[t][kstName], 24, "%s", names[t]);
        gKStocks[t][kstPrice] = baseP[t];
        gKStocks[t][kstPrevPrice] = baseP[t];
        gKStocks[t][kstMinPrice] = minP[t];
        gKStocks[t][kstMaxPrice] = maxP[t];
        gKStocks[t][kstSignal] = 0;
        for (new h = 0; h < 8; h++) gKStocks[t][kstHist][h] = baseP[t] + ((h - 4) * 3);
    }

    new Cache:res = mysql_query(g_iHandle, "SELECT `id`, `price`, `prev_price` FROM `kajur_stocks` ORDER BY `id` ASC LIMIT 4");
    new rows = cache_num_rows();
    if (rows == 0) {
        cache_delete(res);
        for (new t = 0; t < KTRD_COUNT; t++) {
            new q[160];
            mysql_format(g_iHandle, q, sizeof(q), "INSERT IGNORE INTO `kajur_stocks` (`id`, `code`, `price`, `prev_price`) VALUES (%d, '%e', %d, %d)",
                t + 1, codes[t], baseP[t], baseP[t]);
            mysql_tquery(g_iHandle, q);
        }
    } else {
        for (new r = 0; r < rows && r < KTRD_COUNT; r++) {
            new id, p, pp;
            cache_get_value_name_int(r, "id", id);
            cache_get_value_name_int(r, "price", p);
            cache_get_value_name_int(r, "prev_price", pp);
            if (id >= 1 && id <= KTRD_COUNT && p > 0) {
                gKStocks[id - 1][kstPrice] = p;
                gKStocks[id - 1][kstPrevPrice] = (pp > 0) ? pp : p;
                gKStocks[id - 1][kstHist][7] = p;
            }
        }
        cache_delete(res);
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    new Cache:t1 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_ojol_ratings` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `driver_char_id` INT NOT NULL,\
            `rater_char_id` INT NOT NULL,\
            `stars` TINYINT NOT NULL DEFAULT 5,\
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,\
            INDEX `idx_ojol_drv` (`driver_char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(t1);

    new Cache:t2 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_stocks` (\
            `id` INT PRIMARY KEY,\
            `code` VARCHAR(12) NOT NULL,\
            `price` INT NOT NULL DEFAULT 100,\
            `prev_price` INT NOT NULL DEFAULT 100\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(t2);

    new Cache:t3 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_stock_hold` (\
            `char_id` INT NOT NULL,\
            `ticker_id` TINYINT NOT NULL,\
            `shares` INT NOT NULL DEFAULT 0,\
            `avg_price` INT NOT NULL DEFAULT 0,\
            PRIMARY KEY (`char_id`, `ticker_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(t3);

    new Cache:t4 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_market` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `seller_char_id` INT NOT NULL,\
            `seller_name` VARCHAR(24) NOT NULL,\
            `item_name` VARCHAR(36) NOT NULL,\
            `item_model` INT NOT NULL DEFAULT 1279,\
            `quantity` INT NOT NULL DEFAULT 1,\
            `price` INT NOT NULL DEFAULT 100,\
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(t4);

    new Cache:t5 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_market_payout` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `seller_char_id` INT NOT NULL,\
            `amount` INT NOT NULL DEFAULT 0,\
            INDEX `idx_mpay` (`seller_char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(t5);

    KEco_InitStocks();
    for (new i = 0; i < KOJOL_MAX_ORDERS; i++) gKOjol_Orders[i][kojUsed] = false;
    if (gKEco_StockTimer != -1) KillTimer(gKEco_StockTimer);
    gKEco_StockTimer = SetTimer("KEco_StockCycle", 900000, true); // Every 15 minutes
    print("[Green Line Module] GLRide/Eats Ojol, GLTrade Stocks & GLMart OLX Escrow loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKEco_UIMode[playerid] = KECO_UI_NONE;
    gKEco_TDCount[playerid] = 0;
    for (new i = 0; i < KECO_MAX_PTD; i++) gKEco_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKOjol_OnBid[playerid] = false;
    gKOjol_RateDriverCid[playerid] = 0;
    gKTrd_SelTicker[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurEco_CloseUI(playerid, false);
    for (new i = 0; i < KOJOL_MAX_ORDERS; i++) {
        if (gKOjol_Orders[i][kojUsed] && (gKOjol_Orders[i][kojCustomer] == playerid || gKOjol_Orders[i][kojDriver] == playerid)) {
            gKOjol_Orders[i][kojUsed] = false;
        }
    }
    return 1;
}

hook OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (gKEco_UIMode[playerid] != KECO_UI_NONE && !Dialog_Opened(playerid)) {
        gKEco_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}
