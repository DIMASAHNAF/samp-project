/*==============================================================================
    Green Line Roleplay - GREEN LINE EX Candlestick Trading Terminal
    Module: modules/kajur/greenline_exchange.pwn

    Ported & Upgraded from Nexora EX (Full Rebrand Green Line + Neon Green Theme):
      - Command: /trading, /stock, /exchange
      - Pair: GLXC / USD (Green Line Coin)
      - Live Candlestick Chart (6 Timeframes: 1m, 5m, 15m, 1H, 4H, 1D)
      - Live Order Book (Ask/Bid Depth Bars), Recent Trades Feed
      - Market & Limit Buy/Sell Orders + 25%/50%/75%/100% Quick Presets
      - Persistent MariaDB Wallet (`kajur_exchange_wallets`) + Anti-Abuse Bounds
      - Zero Idle PlayerTextDraws (Lazy Create-on-Open & Destroy-on-Close)
==============================================================================*/

#if defined _GL_EXCHANGE_INC
    #endinput
#endif
#define _GL_EXCHANGE_INC

#define GLST_BG              0x060E09EE
#define GLST_HEADER          0x09140EFF
#define GLST_PANEL           0x0B1811FF
#define GLST_PANEL2          0x102218FF
#define GLST_BORDER          0x1C3B28FF
#define GLST_TEXT            0xECFDF5FF
#define GLST_MUTED           0x86A896FF
#define GLST_GREEN           0x39FF14FF
#define GLST_GREEN_SOFT      0x86EFACFF
#define GLST_GREEN_CHIP      0x39FF1433
#define GLST_RED             0xFF5470FF
#define GLST_GRID            0x12261BFF
#define GLST_RED_DIM         0x3A0E18FF
#define GLST_GREEN_DIM       0x0A3A2BFF
#define GLST_INPUT           0x08110CFF
#define GLST_QUICK           0x142B1FFF
#define GLST_AMBER           0xFACC15FF

#define GLST_CANDLES         30
#define GLST_HIST_MAX        480
#define GLST_TRADES          6
#define GLST_MAX_ORDERS      5
#define GLST_MAX_GLOBALS     200
#define GLST_MAX_PTD         64

#define GLST_CHART_X         12.0
#define GLST_CHART_Y         110.0
#define GLST_CHART_H         196.0
#define GLST_CANDLE_STEP     9.6

#define GLST_SIDE_BUY        0
#define GLST_SIDE_SELL       1

#define GLST_TYPE_MARKET     0
#define GLST_TYPE_LIMIT      1

#define GLST_ORDER_NONE      0
#define GLST_ORDER_OPEN      1
#define GLST_ORDER_FILLED    2
#define GLST_ORDER_CANCELLED 3

#define GLST_START_PRICE     2450.0
#define GLST_FEE             0.001
#define GLST_TICK_MS         2500

static Text:gGLStockTD[GLST_MAX_GLOBALS];
static gGLStockTDCount = 0;
static bool:gGLStockInited = false;

static Float:gGLStockPrice = GLST_START_PRICE;
static Float:gGLStockOpen = GLST_START_PRICE;
static Float:gGLStockHigh = GLST_START_PRICE;
static Float:gGLStockLow = GLST_START_PRICE;
static gGLStockVolume = 1250000;
static gGLStockTF = 0;
static Float:gGLStockHist[GLST_HIST_MAX];
static Float:gGLStockChart[GLST_CANDLES][4];
static Float:gGLStockTradePrice[GLST_TRADES];
static Float:gGLStockTradeAmount[GLST_TRADES];
static gGLStockTradeTime[GLST_TRADES][9];
static bool:gGLStockTradeUp[GLST_TRADES];

static Text:gGLS_Price;
static Text:gGLS_Change;
static Text:gGLS_High;
static Text:gGLS_Low;
static Text:gGLS_Vol;
static Text:gGLS_TFChip[6];
static Text:gGLS_TFLabel[6];
static Text:gGLS_Axis[5];
static Text:gGLS_Depth[2][5];
static Text:gGLS_Book[2][5][3];
static Text:gGLS_Mid;
static Text:gGLS_Trade[GLST_TRADES][3];
static Text:gGLS_BestBid;
static Text:gGLS_BestAsk;
static Text:gGLS_CandleBody[GLST_CANDLES];
static Text:gGLS_CandleWick[GLST_CANDLES];
static bool:gGLStockCandles = false;

static bool:pGLStockOpen[MAX_PLAYERS] = {false, ...};
static bool:pGLStockTDCreated[MAX_PLAYERS] = {false, ...};
static bool:pGLStockWalletLoaded[MAX_PLAYERS] = {false, ...};
static pGLStockOpenedAt[MAX_PLAYERS] = {0, ...};
static Float:pGLStockShares[MAX_PLAYERS] = {0.0, ...};
static pGLStockSide[MAX_PLAYERS] = {GLST_SIDE_BUY, ...};
static pGLStockType[MAX_PLAYERS] = {GLST_TYPE_MARKET, ...};
static Float:pGLStockPriceInput[MAX_PLAYERS] = {0.0, ...};
static Float:pGLStockQtyInput[MAX_PLAYERS] = {0.0, ...};
static pGLStockOrderSide[MAX_PLAYERS][GLST_MAX_ORDERS];
static Float:pGLStockOrderPrice[MAX_PLAYERS][GLST_MAX_ORDERS];
static Float:pGLStockOrderQty[MAX_PLAYERS][GLST_MAX_ORDERS];
static pGLStockOrderStatus[MAX_PLAYERS][GLST_MAX_ORDERS];

static PlayerText:pGLStockAll[MAX_PLAYERS][GLST_MAX_PTD];
static pGLStockAllCount[MAX_PLAYERS] = {0, ...};

static PlayerText:pGLS_Wallet[MAX_PLAYERS];
static PlayerText:pGLS_Close[MAX_PLAYERS];
static PlayerText:pGLS_TabBg[MAX_PLAYERS][2];
static PlayerText:pGLS_TabTx[MAX_PLAYERS][2];
static PlayerText:pGLS_TypeBg[MAX_PLAYERS][2];
static PlayerText:pGLS_TypeTx[MAX_PLAYERS][2];
static PlayerText:pGLS_PriceTx[MAX_PLAYERS];
static PlayerText:pGLS_QtyTx[MAX_PLAYERS];
static PlayerText:pGLS_PriceBox[MAX_PLAYERS];
static PlayerText:pGLS_QtyBox[MAX_PLAYERS];
static PlayerText:pGLS_QuickBg[MAX_PLAYERS][4];
static PlayerText:pGLS_QuickTx[MAX_PLAYERS][4];
static PlayerText:pGLS_InfoTx[MAX_PLAYERS][3];
static PlayerText:pGLS_SubmitBg[MAX_PLAYERS];
static PlayerText:pGLS_SubmitTx[MAX_PLAYERS];
static PlayerText:pGLS_OrderTx[MAX_PLAYERS][GLST_MAX_ORDERS][6];

static const gGLStockTFSteps[6] = {1, 5, 15, 60, 240, 480};
static const gGLStockTFLabels[6][4] = {"1m", "5m", "15m", "1H", "4H", "1D"};
static const gGLStockQuickLabels[4][5] = {"25%", "50%", "75%", "100%"};

// ========================= HELPERS =========================

static GLStock_FormatUSD(Float:value, dest[], size)
{
    if (value < 0.0) value = 0.0;
    if (value > 999999999.0) value = 999999999.0;

    new whole = floatround(value, floatround_floor);
    new cents = floatround((value - float(whole)) * 100.0, floatround_round);
    if (cents >= 100) {
        cents = 0;
        whole++;
    }

    new raw[16], out[24], len, pos;
    format(raw, sizeof(raw), "%d", whole);
    len = strlen(raw);
    pos = 0;

    for (new i = 0; i < len && pos < 20; i++) {
        if (i > 0 && ((len - i) % 3 == 0)) out[pos++] = ',';
        out[pos++] = raw[i];
    }
    out[pos] = EOS;
    format(dest, size, "$%s.%02d", out, cents);
    return 1;
}

static GLStock_FormatVolume(value, dest[], size)
{
    if (value >= 1000000) format(dest, size, "%.2fM GLXC", float(value) / 1000000.0);
    else if (value >= 1000) format(dest, size, "%.1fK GLXC", float(value) / 1000.0);
    else format(dest, size, "%d GLXC", value);
    return 1;
}

static GLStock_FormatClock(dest[], size)
{
    new h, m, s;
    gettime(h, m, s);
    format(dest, size, "%02d:%02d:%02d", h, m, s);
    return 1;
}

static GLStock_SaveWallet(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    new q[192];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_exchange_wallets` (`char_id`, `shares`) VALUES ('%d', '%.4f') ON DUPLICATE KEY UPDATE `shares` = '%.4f'",
        PlayerData[playerid][pID], pGLStockShares[playerid], pGLStockShares[playerid]);
    mysql_tquery(g_iHandle, q);
    return 1;
}

static Text:GLStock_Reg(Text:td)
{
    if (gGLStockTDCount < GLST_MAX_GLOBALS) gGLStockTD[gGLStockTDCount++] = td;
    return td;
}

static Text:GLStockG_Box(Float:x, Float:y, Float:w, Float:h, color)
{
    new Text:td = TextDrawCreate(x, y, "LD_SPAC:white");
    TextDrawTextSize(td, w, h);
    TextDrawAlignment(td, 1);
    TextDrawColor(td, color);
    TextDrawSetShadow(td, 0);
    TextDrawSetOutline(td, 0);
    TextDrawBackgroundColor(td, 255);
    TextDrawFont(td, 4);
    TextDrawSetProportional(td, 1);
    return GLStock_Reg(td);
}

static Text:GLStockG_Text(Float:x, Float:y, const text[], Float:sx, Float:sy, color, font, align)
{
    new Text:td = TextDrawCreate(x, y, text);
    TextDrawLetterSize(td, sx, sy);
    TextDrawAlignment(td, align);
    TextDrawColor(td, color);
    TextDrawSetShadow(td, 1);
    TextDrawSetOutline(td, 0);
    TextDrawBackgroundColor(td, 255);
    TextDrawFont(td, font);
    TextDrawSetProportional(td, 1);
    return GLStock_Reg(td);
}

static PlayerText:GLStock_PReg(playerid, PlayerText:td)
{
    if (pGLStockAllCount[playerid] < GLST_MAX_PTD)
        pGLStockAll[playerid][pGLStockAllCount[playerid]++] = td;
    return td;
}

static PlayerText:GLStockP_Box(playerid, Float:x, Float:y, Float:w, Float:h, color, bool:selectable)
{
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, "LD_SPAC:white");
    PlayerTextDrawTextSize(playerid, td, w, h);
    PlayerTextDrawAlignment(playerid, td, 1);
    PlayerTextDrawColor(playerid, td, color);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 255);
    PlayerTextDrawFont(playerid, td, 4);
    PlayerTextDrawSetProportional(playerid, td, 1);
    PlayerTextDrawSetSelectable(playerid, td, selectable);
    return GLStock_PReg(playerid, td);
}

static PlayerText:GLStockP_Text(playerid, Float:x, Float:y, const text[], Float:sx, Float:sy, color, font, align, bool:selectable = false, Float:clickW = 0.0, Float:clickH = 0.0)
{
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, text);
    PlayerTextDrawLetterSize(playerid, td, sx, sy);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, color);
    PlayerTextDrawSetShadow(playerid, td, 1);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 255);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawSetProportional(playerid, td, 1);
    PlayerTextDrawSetSelectable(playerid, td, selectable);
    if (clickW > 0.0) PlayerTextDrawTextSize(playerid, td, clickW, clickH);
    return GLStock_PReg(playerid, td);
}

static bool:GLStock_HasViewers()
{
    foreach (new i : Player) if (pGLStockOpen[i]) return true;
    return false;
}

static GLStock_DestroyPlayerTD(playerid)
{
    if (!pGLStockTDCreated[playerid]) return 0;
    for (new i = 0; i < pGLStockAllCount[playerid]; i++) {
        if (pGLStockAll[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, pGLStockAll[playerid][i]);
            pGLStockAll[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    pGLStockAllCount[playerid] = 0;
    pGLStockTDCreated[playerid] = false;
    return 1;
}

static GLStock_CreatePlayerTD(playerid)
{
    if (pGLStockTDCreated[playerid]) return 1;
    pGLStockAllCount[playerid] = 0;

    pGLS_Wallet[playerid] = GLStockP_Text(playerid, 632.0, 7.0, "$0.00", 0.10, 0.72, -1, 1, 3);
    pGLS_Close[playerid] = GLStockP_Text(playerid, 630.0, 74.0, "X", 0.10, 0.70, GLST_RED, 1, 3, true, 16.0, 16.0);

    pGLS_TabBg[playerid][0] = GLStockP_Box(playerid, 498.0, 90.0, 68.0, 14.0, GLST_PANEL2, true);
    pGLS_TabBg[playerid][1] = GLStockP_Box(playerid, 566.0, 90.0, 68.0, 14.0, GLST_PANEL2, true);
    pGLS_TabTx[playerid][0] = GLStockP_Text(playerid, 532.0, 92.0, "BUY / LONG", 0.075, 0.55, GLST_MUTED, 1, 2, true, 14.0, 68.0);
    pGLS_TabTx[playerid][1] = GLStockP_Text(playerid, 600.0, 92.0, "SELL", 0.075, 0.55, GLST_MUTED, 1, 2, true, 14.0, 68.0);

    pGLS_TypeBg[playerid][0] = GLStockP_Box(playerid, 502.0, 120.0, 61.0, 12.0, GLST_PANEL2, true);
    pGLS_TypeBg[playerid][1] = GLStockP_Box(playerid, 567.0, 120.0, 61.0, 12.0, GLST_PANEL2, true);
    pGLS_TypeTx[playerid][0] = GLStockP_Text(playerid, 532.0, 121.0, "Market", 0.075, 0.55, GLST_MUTED, 1, 2, true, 12.0, 61.0);
    pGLS_TypeTx[playerid][1] = GLStockP_Text(playerid, 597.0, 121.0, "Limit", 0.075, 0.55, GLST_MUTED, 1, 2, true, 12.0, 61.0);

    pGLS_PriceTx[playerid] = GLStockP_Text(playerid, 507.0, 148.0, "0.00", 0.10, 0.70, -1, 1, 1);
    pGLS_QtyTx[playerid] = GLStockP_Text(playerid, 507.0, 176.0, "0.00", 0.10, 0.70, -1, 1, 1);
    pGLS_PriceBox[playerid] = GLStockP_Box(playerid, 502.0, 146.0, 128.0, 15.0, 0x00000000, true);
    pGLS_QtyBox[playerid] = GLStockP_Box(playerid, 502.0, 174.0, 128.0, 15.0, 0x00000000, true);

    for (new i = 0; i < 4; i++) {
        pGLS_QuickBg[playerid][i] = GLStockP_Box(playerid, 502.0 + i * 33.0, 194.0, 31.0, 12.0, GLST_QUICK, true);
        pGLS_QuickTx[playerid][i] = GLStockP_Text(playerid, 517.5 + i * 33.0, 195.0, gGLStockQuickLabels[i], 0.075, 0.55, 0xA7F3D0FF, 1, 2, true, 12.0, 31.0);
    }

    for (new i = 0; i < 3; i++)
        pGLS_InfoTx[playerid][i] = GLStockP_Text(playerid, 630.0, 213.0 + i * 12.0, "$0.00", 0.085, 0.58, -1, 1, 3);

    pGLS_SubmitBg[playerid] = GLStockP_Box(playerid, 502.0, 252.0, 128.0, 17.0, GLST_GREEN, true);
    pGLS_SubmitTx[playerid] = GLStockP_Text(playerid, 566.0, 256.0, "BUY GLXC", 0.10, 0.70, 0x052E16FF, 2, 2, true, 17.0, 128.0);

    for (new r = 0; r < GLST_MAX_ORDERS; r++) {
        pGLS_OrderTx[playerid][r][0] = GLStockP_Text(playerid, 10.0, 356.0 + r * 16.0, "", 0.075, 0.55, -1, 1, 1);
        pGLS_OrderTx[playerid][r][1] = GLStockP_Text(playerid, 70.0, 356.0 + r * 16.0, "", 0.075, 0.55, -1, 1, 1);
        pGLS_OrderTx[playerid][r][2] = GLStockP_Text(playerid, 130.0, 356.0 + r * 16.0, "", 0.075, 0.55, -1, 1, 1);
        pGLS_OrderTx[playerid][r][3] = GLStockP_Text(playerid, 200.0, 356.0 + r * 16.0, "", 0.075, 0.55, -1, 1, 1);
        pGLS_OrderTx[playerid][r][4] = GLStockP_Text(playerid, 270.0, 356.0 + r * 16.0, "", 0.075, 0.55, -1, 1, 1);
        pGLS_OrderTx[playerid][r][5] = GLStockP_Text(playerid, 348.0, 356.0 + r * 16.0, "", 0.075, 0.55, GLST_RED, 1, 3, true, 16.0, 18.0);
    }

    pGLStockTDCreated[playerid] = true;
    return 1;
}

static GLStock_ResetPlayer(playerid)
{
    GLStock_DestroyPlayerTD(playerid);
    pGLStockOpen[playerid] = false;
    pGLStockWalletLoaded[playerid] = false;
    pGLStockSide[playerid] = GLST_SIDE_BUY;
    pGLStockType[playerid] = GLST_TYPE_MARKET;
    pGLStockPriceInput[playerid] = 0.0;
    pGLStockQtyInput[playerid] = 0.0;
    pGLStockShares[playerid] = 0.0;

    for (new r = 0; r < GLST_MAX_ORDERS; r++) {
        pGLStockOrderSide[playerid][r] = GLST_SIDE_BUY;
        pGLStockOrderPrice[playerid][r] = 0.0;
        pGLStockOrderQty[playerid][r] = 0.0;
        pGLStockOrderStatus[playerid][r] = GLST_ORDER_NONE;
    }
    return 1;
}

static GLStock_UpdateTFLabels()
{
    for (new i = 0; i < 6; i++) {
        TextDrawColor(gGLS_TFLabel[i], (i == gGLStockTF) ? GLST_GREEN_SOFT : GLST_MUTED);
        TextDrawColor(gGLS_TFChip[i], (i == gGLStockTF) ? GLST_GREEN_CHIP : GLST_PANEL2);
    }
    return 1;
}

static GLStock_BuildChart()
{
    new step = gGLStockTFSteps[gGLStockTF];
    new need = step * GLST_CANDLES;
    while (step > 1 && need > GLST_HIST_MAX) {
        step /= 2;
        if (step < 1) step = 1;
        need = step * GLST_CANDLES;
    }

    new start = GLST_HIST_MAX - need;
    if (start < 0) start = 0;

    for (new c = 0; c < GLST_CANDLES; c++) {
        new from = start + (c * step);
        new to = from + step - 1;
        if (from >= GLST_HIST_MAX) from = GLST_HIST_MAX - 1;
        if (to >= GLST_HIST_MAX) to = GLST_HIST_MAX - 1;

        gGLStockChart[c][0] = gGLStockHist[from];
        gGLStockChart[c][3] = gGLStockHist[to];
        gGLStockChart[c][1] = gGLStockHist[from];
        gGLStockChart[c][2] = gGLStockHist[from];

        for (new h = from; h <= to; h++) {
            if (gGLStockHist[h] > gGLStockChart[c][1]) gGLStockChart[c][1] = gGLStockHist[h];
            if (gGLStockHist[h] < gGLStockChart[c][2]) gGLStockChart[c][2] = gGLStockHist[h];
        }
    }
    return 1;
}

static GLStock_ChartRedraw()
{
    if (!GLStock_HasViewers()) return 0;

    if (gGLStockCandles) {
        for (new i = 0; i < GLST_CANDLES; i++) {
            TextDrawDestroy(gGLS_CandleBody[i]);
            TextDrawDestroy(gGLS_CandleWick[i]);
        }
        gGLStockCandles = false;
    }

    new Float:minP = gGLStockChart[0][2], Float:maxP = gGLStockChart[0][1];
    for (new i = 1; i < GLST_CANDLES; i++) {
        if (gGLStockChart[i][1] > maxP) maxP = gGLStockChart[i][1];
        if (gGLStockChart[i][2] < minP) minP = gGLStockChart[i][2];
    }

    new Float:pad = (maxP - minP) * 0.08;
    if (pad < 1.0) pad = 1.0;
    minP -= pad;
    maxP += pad;

    new Float:range = maxP - minP;
    if (range < 1.0) range = 1.0;

    new str[24];
    for (new i = 0; i < 5; i++) {
        GLStock_FormatUSD(maxP - (range * float(i) / 4.0), str, sizeof(str));
        TextDrawSetString(gGLS_Axis[i], str);
    }

    for (new c = 0; c < GLST_CANDLES; c++) {
        new Float:x = GLST_CHART_X + float(c) * GLST_CANDLE_STEP;
        new Float:open = gGLStockChart[c][0];
        new Float:close = gGLStockChart[c][3];
        new Float:high = gGLStockChart[c][1];
        new Float:low = gGLStockChart[c][2];

        new Float:yWickTop = GLST_CHART_Y + ((maxP - high) / range) * GLST_CHART_H;
        new Float:yWickBot = GLST_CHART_Y + ((maxP - low) / range) * GLST_CHART_H;
        new Float:bodyTop = (open > close) ? open : close;
        new Float:bodyBot = (open > close) ? close : open;
        new Float:yBodyTop = GLST_CHART_Y + ((maxP - bodyTop) / range) * GLST_CHART_H;
        new Float:yBodyBot = GLST_CHART_Y + ((maxP - bodyBot) / range) * GLST_CHART_H;

        new Float:wickH = yWickBot - yWickTop;
        if (wickH < 1.0) wickH = 1.0;

        new Float:bodyH = yBodyBot - yBodyTop;
        if (bodyH < 2.0) bodyH = 2.0;

        new color = (close >= open) ? GLST_GREEN : GLST_RED;

        gGLS_CandleWick[c] = TextDrawCreate(x + 1.5, yWickTop, "LD_SPAC:white");
        TextDrawTextSize(gGLS_CandleWick[c], 1.0, wickH);
        TextDrawAlignment(gGLS_CandleWick[c], 1);
        TextDrawColor(gGLS_CandleWick[c], color);
        TextDrawSetShadow(gGLS_CandleWick[c], 0);
        TextDrawSetOutline(gGLS_CandleWick[c], 0);
        TextDrawBackgroundColor(gGLS_CandleWick[c], 255);
        TextDrawFont(gGLS_CandleWick[c], 4);
        TextDrawSetProportional(gGLS_CandleWick[c], 1);

        gGLS_CandleBody[c] = TextDrawCreate(x, yBodyTop, "LD_SPAC:white");
        TextDrawTextSize(gGLS_CandleBody[c], 4.0, bodyH);
        TextDrawAlignment(gGLS_CandleBody[c], 1);
        TextDrawColor(gGLS_CandleBody[c], color);
        TextDrawSetShadow(gGLS_CandleBody[c], 0);
        TextDrawSetOutline(gGLS_CandleBody[c], 0);
        TextDrawBackgroundColor(gGLS_CandleBody[c], 255);
        TextDrawFont(gGLS_CandleBody[c], 4);
        TextDrawSetProportional(gGLS_CandleBody[c], 1);
    }

    gGLStockCandles = true;

    foreach (new i : Player) {
        if (!pGLStockOpen[i]) continue;
        for (new c = 0; c < GLST_CANDLES; c++) {
            TextDrawShowForPlayer(i, gGLS_CandleWick[c]);
            TextDrawShowForPlayer(i, gGLS_CandleBody[c]);
        }
    }
    return 1;
}

static GLStock_MarketStep()
{
    new Float:delta = float(random(1601) - 800) / 100.0;
    delta += (GLST_START_PRICE - gGLStockPrice) * 0.002;
    gGLStockPrice += delta;

    if (gGLStockPrice < 500.0) gGLStockPrice = 500.0;
    if (gGLStockPrice > 90000.0) gGLStockPrice = 90000.0;

    if (gGLStockPrice > gGLStockHigh) gGLStockHigh = gGLStockPrice;
    if (gGLStockPrice < gGLStockLow) gGLStockLow = gGLStockPrice;

    gGLStockVolume += 500 + random(4500);

    for (new i = 0; i < GLST_HIST_MAX - 1; i++)
        gGLStockHist[i] = gGLStockHist[i + 1];
    gGLStockHist[GLST_HIST_MAX - 1] = gGLStockPrice;

    for (new i = GLST_TRADES - 1; i > 0; i--) {
        gGLStockTradePrice[i] = gGLStockTradePrice[i - 1];
        gGLStockTradeAmount[i] = gGLStockTradeAmount[i - 1];
        gGLStockTradeUp[i] = gGLStockTradeUp[i - 1];
        gGLStockTradeTime[i] = gGLStockTradeTime[i - 1];
    }

    gGLStockTradePrice[0] = gGLStockPrice;
    gGLStockTradeAmount[0] = float(random(300) + 10) / 100.0;
    gGLStockTradeUp[0] = (delta >= 0.0);
    GLStock_FormatClock(gGLStockTradeTime[0], sizeof(gGLStockTradeTime[]));
    return 1;
}

static GLStock_UpdateGlobals()
{
    new str[64];
    GLStock_FormatUSD(gGLStockPrice, str, sizeof(str));
    TextDrawSetString(gGLS_Price, str);

    new Float:change = 0.0;
    if (gGLStockOpen > 0.0) change = (gGLStockPrice - gGLStockOpen) / gGLStockOpen * 100.0;

    format(str, sizeof(str), "%s%.2f%%", (change >= 0.0) ? "+" : "", change);
    TextDrawSetString(gGLS_Change, str);
    TextDrawColor(gGLS_Change, (change >= 0.0) ? GLST_GREEN : GLST_RED);
    TextDrawColor(gGLS_Price, (change >= 0.0) ? GLST_GREEN : GLST_RED);

    GLStock_FormatUSD(gGLStockHigh, str, sizeof(str));
    TextDrawSetString(gGLS_High, str);
    GLStock_FormatUSD(gGLStockLow, str, sizeof(str));
    TextDrawSetString(gGLS_Low, str);

    GLStock_FormatVolume(gGLStockVolume, str, sizeof(str));
    TextDrawSetString(gGLS_Vol, str);

    for (new r = 0; r < 5; r++) {
        new Float:p = gGLStockPrice + float((5 - r) * 25) / 10.0;
        new Float:amount = float(random(800) + 100) / 100.0;
        GLStock_FormatUSD(p, str, sizeof(str));
        TextDrawSetString(gGLS_Book[0][r][0], str);
        format(str, sizeof(str), "%.2f", amount);
        TextDrawSetString(gGLS_Book[0][r][1], str);
        GLStock_FormatUSD(p * amount, str, sizeof(str));
        TextDrawSetString(gGLS_Book[0][r][2], str);
        TextDrawTextSize(gGLS_Depth[0][r], 12.0 + float(random(80)), 12.0);
    }

    for (new r = 0; r < 5; r++) {
        new Float:p = gGLStockPrice - float((r + 1) * 25) / 10.0;
        new Float:amount = float(random(800) + 100) / 100.0;
        GLStock_FormatUSD(p, str, sizeof(str));
        TextDrawSetString(gGLS_Book[1][r][0], str);
        format(str, sizeof(str), "%.2f", amount);
        TextDrawSetString(gGLS_Book[1][r][1], str);
        GLStock_FormatUSD(p * amount, str, sizeof(str));
        TextDrawSetString(gGLS_Book[1][r][2], str);
        TextDrawTextSize(gGLS_Depth[1][r], 12.0 + float(random(80)), 12.0);
    }

    GLStock_FormatUSD(gGLStockPrice, str, sizeof(str));
    TextDrawSetString(gGLS_Mid, str);

    GLStock_FormatUSD(gGLStockPrice - 2.5, str, sizeof(str));
    TextDrawSetString(gGLS_BestBid, str);
    GLStock_FormatUSD(gGLStockPrice + 2.5, str, sizeof(str));
    TextDrawSetString(gGLS_BestAsk, str);

    for (new r = 0; r < GLST_TRADES; r++) {
        GLStock_FormatUSD(gGLStockTradePrice[r], str, sizeof(str));
        TextDrawSetString(gGLS_Trade[r][0], str);
        TextDrawColor(gGLS_Trade[r][0], gGLStockTradeUp[r] ? GLST_GREEN : GLST_RED);
        format(str, sizeof(str), "%.2f", gGLStockTradeAmount[r]);
        TextDrawSetString(gGLS_Trade[r][1], str);
        TextDrawSetString(gGLS_Trade[r][2], gGLStockTradeTime[r]);
    }
    return 1;
}

static GLStock_UpdateOrderRow(playerid, r)
{
    if (!pGLStockTDCreated[playerid]) return 0;
    if (pGLStockOrderStatus[playerid][r] == GLST_ORDER_NONE) {
        for (new c = 0; c < 6; c++) PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][c], "");
        return 1;
    }

    new str[48];
    new bool:isBuy = (pGLStockOrderSide[playerid][r] == GLST_SIDE_BUY);
    PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][0], isBuy ? "BUY" : "SELL");
    PlayerTextDrawColor(playerid, pGLS_OrderTx[playerid][r][0], isBuy ? GLST_GREEN : GLST_RED);

    GLStock_FormatUSD(pGLStockOrderPrice[playerid][r], str, sizeof(str));
    PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][1], str);

    format(str, sizeof(str), "%.2f", pGLStockOrderQty[playerid][r]);
    PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][2], str);

    GLStock_FormatUSD(pGLStockOrderPrice[playerid][r] * pGLStockOrderQty[playerid][r], str, sizeof(str));
    PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][3], str);

    switch (pGLStockOrderStatus[playerid][r]) {
        case GLST_ORDER_OPEN: {
            PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][4], "OPEN");
            PlayerTextDrawColor(playerid, pGLS_OrderTx[playerid][r][4], GLST_AMBER);
            PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][5], "X");
            PlayerTextDrawColor(playerid, pGLS_OrderTx[playerid][r][5], GLST_RED);
        }
        case GLST_ORDER_FILLED: {
            PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][4], "FILLED");
            PlayerTextDrawColor(playerid, pGLS_OrderTx[playerid][r][4], GLST_GREEN);
            PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][5], "");
        }
        default: {
            PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][4], "CANCELLED");
            PlayerTextDrawColor(playerid, pGLS_OrderTx[playerid][r][4], GLST_RED);
            PlayerTextDrawSetString(playerid, pGLS_OrderTx[playerid][r][5], "");
        }
    }
    return 1;
}

static GLStock_UpdatePlayer(playerid)
{
    if (!pGLStockOpen[playerid] || !pGLStockTDCreated[playerid]) return 0;

    new str[64];
    new money = GetMoney(playerid);
    GLStock_FormatUSD(float(money), str, sizeof(str));
    PlayerTextDrawSetString(playerid, pGLS_Wallet[playerid], str);

    new Float:price = (pGLStockType[playerid] == GLST_TYPE_MARKET) ? gGLStockPrice : pGLStockPriceInput[playerid];
    new Float:qty = pGLStockQtyInput[playerid];
    new Float:total = qty * price;
    new fee = floatround(total * GLST_FEE, floatround_ceil);

    if (pGLStockSide[playerid] == GLST_SIDE_BUY) GLStock_FormatUSD(float(money), str, sizeof(str));
    else format(str, sizeof(str), "%.2f GLXC", pGLStockShares[playerid]);
    PlayerTextDrawSetString(playerid, pGLS_InfoTx[playerid][0], str);

    GLStock_FormatUSD(total, str, sizeof(str));
    PlayerTextDrawSetString(playerid, pGLS_InfoTx[playerid][1], str);
    GLStock_FormatUSD(float(fee), str, sizeof(str));
    PlayerTextDrawSetString(playerid, pGLS_InfoTx[playerid][2], str);

    GLStock_FormatUSD(price, str, sizeof(str));
    PlayerTextDrawSetString(playerid, pGLS_PriceTx[playerid], str);
    format(str, sizeof(str), "%.2f", qty);
    PlayerTextDrawSetString(playerid, pGLS_QtyTx[playerid], str);

    if (pGLStockSide[playerid] == GLST_SIDE_BUY) {
        PlayerTextDrawColor(playerid, pGLS_TabBg[playerid][0], 0x39FF1422);
        PlayerTextDrawColor(playerid, pGLS_TabTx[playerid][0], GLST_GREEN);
        PlayerTextDrawColor(playerid, pGLS_TabBg[playerid][1], GLST_PANEL2);
        PlayerTextDrawColor(playerid, pGLS_TabTx[playerid][1], GLST_MUTED);
    } else {
        PlayerTextDrawColor(playerid, pGLS_TabBg[playerid][0], GLST_PANEL2);
        PlayerTextDrawColor(playerid, pGLS_TabTx[playerid][0], GLST_MUTED);
        PlayerTextDrawColor(playerid, pGLS_TabBg[playerid][1], 0xFF547022);
        PlayerTextDrawColor(playerid, pGLS_TabTx[playerid][1], GLST_RED);
    }

    for (new i = 0; i < 2; i++) {
        if (pGLStockType[playerid] == i) {
            PlayerTextDrawColor(playerid, pGLS_TypeBg[playerid][i], GLST_GREEN_CHIP);
            PlayerTextDrawColor(playerid, pGLS_TypeTx[playerid][i], GLST_GREEN_SOFT);
        } else {
            PlayerTextDrawColor(playerid, pGLS_TypeBg[playerid][i], GLST_PANEL2);
            PlayerTextDrawColor(playerid, pGLS_TypeTx[playerid][i], GLST_MUTED);
        }
    }

    PlayerTextDrawColor(playerid, pGLS_SubmitBg[playerid], (pGLStockSide[playerid] == GLST_SIDE_BUY) ? GLST_GREEN : GLST_RED);
    PlayerTextDrawSetString(playerid, pGLS_SubmitTx[playerid], (pGLStockSide[playerid] == GLST_SIDE_BUY) ? "BUY GLXC" : "SELL GLXC");
    PlayerTextDrawColor(playerid, pGLS_SubmitTx[playerid], (pGLStockSide[playerid] == GLST_SIDE_BUY) ? 0x052E16FF : -1);

    for (new r = 0; r < GLST_MAX_ORDERS; r++) GLStock_UpdateOrderRow(playerid, r);
    return 1;
}

static GLStock_PushOrder(playerid, side, Float:price, Float:qty, status)
{
    for (new i = GLST_MAX_ORDERS - 1; i > 0; i--) {
        pGLStockOrderSide[playerid][i] = pGLStockOrderSide[playerid][i - 1];
        pGLStockOrderPrice[playerid][i] = pGLStockOrderPrice[playerid][i - 1];
        pGLStockOrderQty[playerid][i] = pGLStockOrderQty[playerid][i - 1];
        pGLStockOrderStatus[playerid][i] = pGLStockOrderStatus[playerid][i - 1];
    }
    pGLStockOrderSide[playerid][0] = side;
    pGLStockOrderPrice[playerid][0] = price;
    pGLStockOrderQty[playerid][0] = qty;
    pGLStockOrderStatus[playerid][0] = status;
    return 1;
}

static GLStock_ApplyPercent(playerid, percent)
{
    if (!pGLStockWalletLoaded[playerid])
        return ShowKajurToast(playerid, TOAST_WARNING, "MEMUAT DOMPET", "Data saham masih dimuat dari server...", 3000);
    new Float:price = (pGLStockType[playerid] == GLST_TYPE_MARKET) ? gGLStockPrice : pGLStockPriceInput[playerid];
    if (price <= 0.0) return 0;

    new Float:maxQty;
    if (pGLStockSide[playerid] == GLST_SIDE_BUY)
        maxQty = float(GetMoney(playerid)) / (price * (1.0 + GLST_FEE));
    else
        maxQty = pGLStockShares[playerid];

    if (maxQty > 10000.0) maxQty = 10000.0;
    pGLStockQtyInput[playerid] = maxQty * float(percent) / 100.0;
    GLStock_UpdatePlayer(playerid);
    return 1;
}

static GLStock_FillLimit(playerid, idx)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid)) return 0;

    new Float:price = pGLStockOrderPrice[playerid][idx];
    new Float:qty = pGLStockOrderQty[playerid][idx];
    new Float:total = price * qty;
    if (total > 50000000.0) {
        pGLStockOrderStatus[playerid][idx] = GLST_ORDER_CANCELLED;
        return 0;
    }
    new cost = floatround(total) + floatround(total * GLST_FEE, floatround_ceil);
    new payout = floatround(total) - floatround(total * GLST_FEE, floatround_ceil);

    if (pGLStockOrderSide[playerid][idx] == GLST_SIDE_BUY) {
        if (cost < 1 || GetMoney(playerid) < cost) {
            pGLStockOrderStatus[playerid][idx] = GLST_ORDER_CANCELLED;
            ShowKajurToast(playerid, TOAST_ERROR, "ORDER BATAL", "Limit buy dibatalkan: saldo tidak mencukupi.", 3500);
            return 0;
        }
        GiveMoney(playerid, -cost);
        pGLStockShares[playerid] += qty;
        pGLStockOrderStatus[playerid][idx] = GLST_ORDER_FILLED;
        GLStock_SaveWallet(playerid);
        ShowKajurToast(playerid, TOAST_SUCCESS, "LIMIT BUY TERISI", sprintf("+%.2f GLXC @ $%.2f", qty, price), 4000);
    } else {
        if (payout < 1 || pGLStockShares[playerid] < qty) {
            pGLStockOrderStatus[playerid][idx] = GLST_ORDER_CANCELLED;
            ShowKajurToast(playerid, TOAST_ERROR, "ORDER BATAL", "Limit sell dibatalkan: GLXC tidak mencukupi.", 3500);
            return 0;
        }
        pGLStockShares[playerid] -= qty;
        GiveMoney(playerid, payout);
        pGLStockOrderStatus[playerid][idx] = GLST_ORDER_FILLED;
        GLStock_SaveWallet(playerid);
        ShowKajurToast(playerid, TOAST_SUCCESS, "LIMIT SELL TERISI", sprintf("-%.2f GLXC (+%s)", qty, FormatNumber(payout)), 4000);
    }
    return 1;
}

static GLStock_MatchOrders()
{
    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !SQL_IsCharacterLogged(i)) continue;
        for (new o = 0; o < GLST_MAX_ORDERS; o++) {
            if (pGLStockOrderStatus[i][o] != GLST_ORDER_OPEN) continue;
            if (pGLStockOrderSide[i][o] == GLST_SIDE_BUY) {
                if (gGLStockPrice <= pGLStockOrderPrice[i][o]) GLStock_FillLimit(i, o);
            } else {
                if (gGLStockPrice >= pGLStockOrderPrice[i][o]) GLStock_FillLimit(i, o);
            }
        }
    }
    return 1;
}

static GLStock_Submit(playerid)
{
    if (!pGLStockWalletLoaded[playerid])
        return ShowKajurToast(playerid, TOAST_WARNING, "MEMUAT DOMPET", "Tunggu data dompet saham selesai dimuat terlebih dahulu.", 3500);
    new Float:qty = pGLStockQtyInput[playerid];
    if (qty < 0.01 || qty > 10000.0)
        return ShowKajurToast(playerid, TOAST_ERROR, "QTY TIDAK VALID", "Jumlah GLXC harus antara 0.01 - 10,000.", 3500);

    new Float:price = (pGLStockType[playerid] == GLST_TYPE_MARKET) ? gGLStockPrice : pGLStockPriceInput[playerid];
    if (price < 1.0 || price > 1000000.0)
        return ShowKajurToast(playerid, TOAST_ERROR, "HARGA TIDAK VALID", "Harga order tidak valid.", 3500);

    new Float:total = qty * price;
    if (total > 50000000.0)
        return ShowKajurToast(playerid, TOAST_ERROR, "MELEBIHI BATAS", "Maksimal nilai transaksi per order adalah $50,000,000.", 3500);

    new fee = floatround(total * GLST_FEE, floatround_ceil);
    new cost = floatround(total) + fee;
    new payout = floatround(total) - fee;

    if (pGLStockType[playerid] == GLST_TYPE_LIMIT) {
        if (pGLStockSide[playerid] == GLST_SIDE_BUY) {
            if (cost < 1 || GetMoney(playerid) < cost)
                return ShowKajurToast(playerid, TOAST_ERROR, "SALDO KURANG", "Cash tidak mencukupi untuk Limit Buy.", 3500);
        } else {
            if (pGLStockShares[playerid] < qty)
                return ShowKajurToast(playerid, TOAST_ERROR, "GLXC KURANG", "Saldo GLXC tidak cukup untuk Limit Sell.", 3500);
        }
        GLStock_PushOrder(playerid, pGLStockSide[playerid], price, qty, GLST_ORDER_OPEN);
        ShowKajurToast(playerid, TOAST_SUCCESS, "LIMIT ORDER DIPASANG", sprintf("%.2f GLXC @ $%.2f", qty, price), 3500);
        GLStock_UpdatePlayer(playerid);
        return 1;
    }

    if (pGLStockSide[playerid] == GLST_SIDE_BUY) {
        if (cost < 1 || GetMoney(playerid) < cost)
            return ShowKajurToast(playerid, TOAST_ERROR, "SALDO KURANG", "Uang tunai tidak cukup untuk membeli GLXC.", 3500);

        GiveMoney(playerid, -cost);
        pGLStockShares[playerid] += qty;
        GLStock_SaveWallet(playerid);
        GLStock_PushOrder(playerid, GLST_SIDE_BUY, price, qty, GLST_ORDER_FILLED);
        ShowKajurToast(playerid, TOAST_SUCCESS, "BUY BERHASIL", sprintf("+%.2f GLXC @ $%.2f (-%s)", qty, price, FormatNumber(cost)), 4000);
    } else {
        if (payout < 1 || pGLStockShares[playerid] < qty)
            return ShowKajurToast(playerid, TOAST_ERROR, "GLXC KURANG", "Saldo GLXC kamu tidak mencukupi.", 3500);

        pGLStockShares[playerid] -= qty;
        GiveMoney(playerid, payout);
        GLStock_SaveWallet(playerid);
        GLStock_PushOrder(playerid, GLST_SIDE_SELL, price, qty, GLST_ORDER_FILLED);
        ShowKajurToast(playerid, TOAST_SUCCESS, "SELL BERHASIL", sprintf("-%.2f GLXC (+%s)", qty, FormatNumber(payout)), 4000);
    }

    pGLStockQtyInput[playerid] = 0.0;
    GLStock_UpdatePlayer(playerid);
    return 1;
}

static GLStock_Init()
{
    if (gGLStockInited) return 0;
    gGLStockInited = true;

    gGLStockPrice = GLST_START_PRICE;
    gGLStockOpen = GLST_START_PRICE;
    gGLStockHigh = GLST_START_PRICE;
    gGLStockLow = GLST_START_PRICE;
    gGLStockVolume = 1250000;
    gGLStockTF = 0;

    new Float:p = GLST_START_PRICE;
    for (new i = 0; i < GLST_HIST_MAX; i++) {
        p += float(random(1601) - 800) / 100.0;
        if (p < 500.0) p = 500.0;
        gGLStockHist[i] = p;
    }

    gGLStockPrice = gGLStockHist[GLST_HIST_MAX - 1];
    gGLStockHigh = gGLStockPrice + 60.0;
    gGLStockLow = gGLStockPrice - 70.0;

    for (new i = 0; i < GLST_TRADES; i++) {
        gGLStockTradePrice[i] = gGLStockPrice + float(random(1200) - 600) / 100.0;
        gGLStockTradeAmount[i] = float(random(300) + 10) / 100.0;
        gGLStockTradeUp[i] = (gGLStockTradePrice[i] >= gGLStockPrice);
        GLStock_FormatClock(gGLStockTradeTime[i], sizeof(gGLStockTradeTime[]));
    }

    // Background & Panels
    GLStockG_Box(0.0, 0.0, 640.0, 480.0, GLST_BG);
    GLStockG_Box(0.0, 0.0, 640.0, 26.0, GLST_HEADER);
    GLStockG_Box(0.0, 25.0, 640.0, 1.0, GLST_BORDER);
    GLStockG_Box(0.0, 26.0, 640.0, 42.0, GLST_PANEL);
    GLStockG_Box(0.0, 67.0, 640.0, 1.0, GLST_BORDER);

    GLStockG_Box(6.0, 72.0, 348.0, 248.0, GLST_PANEL);
    GLStockG_Box(6.0, 72.0, 348.0, 15.0, GLST_PANEL2);
    GLStockG_Box(358.0, 72.0, 136.0, 248.0, GLST_PANEL);
    GLStockG_Box(358.0, 72.0, 136.0, 15.0, GLST_PANEL2);
    GLStockG_Box(498.0, 72.0, 136.0, 248.0, GLST_PANEL);
    GLStockG_Box(498.0, 72.0, 136.0, 15.0, GLST_PANEL2);
    GLStockG_Box(6.0, 324.0, 348.0, 148.0, GLST_PANEL);
    GLStockG_Box(6.0, 324.0, 348.0, 15.0, GLST_PANEL2);
    GLStockG_Box(358.0, 324.0, 280.0, 148.0, GLST_PANEL);
    GLStockG_Box(358.0, 324.0, 280.0, 15.0, GLST_PANEL2);

    // Header Branding ("GREEN LINE EX")
    GLStockG_Text(10.0, 3.0, "GREEN LINE", 0.21, 1.05, GLST_GREEN, 2, 1);
    GLStockG_Text(84.0, 3.0, "EX", 0.21, 1.05, -1, 2, 1);
    GLStockG_Text(10.0, 16.0, "GREEN LINE TRADING TERMINAL", 0.07, 0.45, GLST_MUTED, 1, 1);
    GLStockG_Text(292.0, 7.0, "EXCHANGE", 0.11, 0.70, -1, 1, 1);
    GLStockG_Text(344.0, 7.0, "MARKETS       PORTFOLIO", 0.11, 0.70, GLST_MUTED, 1, 1);
    GLStockG_Box(458.0, 9.0, 4.0, 4.0, GLST_GREEN);
    GLStockG_Text(465.0, 7.0, "MARKET LIVE", 0.09, 0.65, GLST_GREEN, 1, 1);
    GLStockG_Box(546.0, 4.0, 88.0, 18.0, GLST_BORDER);
    GLStockG_Box(547.0, 5.0, 86.0, 16.0, GLST_HEADER);

    // Market Bar
    GLStockG_Text(10.0, 28.0, "GLXC", 0.21, 1.10, -1, 2, 1);
    GLStockG_Text(44.0, 32.0, "/ USD", 0.09, 0.65, GLST_MUTED, 1, 1);
    gGLS_Price = GLStockG_Text(10.0, 41.0, "$2,450.00", 0.25, 1.25, -1, 2, 1);
    GLStockG_Text(120.0, 29.0, "24H CHANGE", 0.07, 0.50, GLST_MUTED, 1, 1);
    gGLS_Change = GLStockG_Text(120.0, 37.0, "+0.00%", 0.11, 0.75, GLST_GREEN, 1, 1);
    GLStockG_Text(186.0, 29.0, "24H HIGH", 0.07, 0.50, GLST_MUTED, 1, 1);
    gGLS_High = GLStockG_Text(186.0, 37.0, "$0.00", 0.11, 0.75, -1, 1, 1);
    GLStockG_Text(246.0, 29.0, "24H LOW", 0.07, 0.50, GLST_MUTED, 1, 1);
    gGLS_Low = GLStockG_Text(246.0, 37.0, "$0.00", 0.11, 0.75, -1, 1, 1);
    GLStockG_Text(306.0, 29.0, "24H VOLUME", 0.07, 0.50, GLST_MUTED, 1, 1);
    gGLS_Vol = GLStockG_Text(306.0, 37.0, "0 GLXC", 0.11, 0.75, -1, 1, 1);
    GLStockG_Text(392.0, 29.0, "MARKET STATUS", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(392.0, 37.0, "OPEN", 0.11, 0.75, GLST_GREEN, 1, 1);

    // Chart Header & Toolbar
    GLStockG_Text(10.0, 74.0, "GLXC / USD", 0.10, 0.70, -1, 1, 1);
    GLStockG_Text(348.0, 75.0, "PRICE CHART", 0.07, 0.50, GLST_MUTED, 1, 3);

    for (new i = 0; i < 6; i++) {
        gGLS_TFChip[i] = GLStockG_Box(10.0 + i * 24.0, 90.0, 22.0, 12.0, GLST_PANEL2);
        TextDrawSetSelectable(gGLS_TFChip[i], 1);
        gGLS_TFLabel[i] = GLStockG_Text(21.0 + i * 24.0, 91.0, gGLStockTFLabels[i], 0.075, 0.55, GLST_MUTED, 1, 2);
    }

    GLStockG_Box(210.0, 94.0, 4.0, 4.0, GLST_MUTED);
    GLStockG_Text(217.0, 91.0, "CANDLESTICK", 0.07, 0.50, GLST_MUTED, 1, 1);

    for (new i = 0; i < 4; i++) GLStockG_Box(12.0, 148.0 + i * 38.0, 288.0, 1.0, GLST_GRID);
    for (new i = 0; i < 4; i++) GLStockG_Box(80.0 + i * 70.0, 110.0, 1.0, 196.0, GLST_GRID);
    for (new i = 0; i < 5; i++) gGLS_Axis[i] = GLStockG_Text(352.0, 106.0 + i * 48.0, "$0.00", 0.07, 0.50, GLST_MUTED, 1, 3);

    // Order Book
    GLStockG_Text(362.0, 74.0, "ORDER BOOK", 0.09, 0.70, -1, 1, 1);
    GLStockG_Text(490.0, 75.0, "GLXC/USD", 0.07, 0.50, GLST_MUTED, 1, 3);
    GLStockG_Text(362.0, 90.0, "PRICE", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(445.0, 90.0, "AMOUNT", 0.07, 0.50, GLST_MUTED, 1, 3);
    GLStockG_Text(490.0, 90.0, "TOTAL", 0.07, 0.50, GLST_MUTED, 1, 3);

    for (new r = 0; r < 5; r++) gGLS_Depth[0][r] = GLStockG_Box(362.0, 101.0 + r * 14.0, 12.0, 12.0, GLST_RED_DIM);
    for (new r = 0; r < 5; r++) {
        gGLS_Book[0][r][0] = GLStockG_Text(362.0, 102.0 + r * 14.0, "-", 0.075, 0.55, GLST_RED, 1, 1);
        gGLS_Book[0][r][1] = GLStockG_Text(445.0, 102.0 + r * 14.0, "-", 0.075, 0.55, GLST_RED, 1, 3);
        gGLS_Book[0][r][2] = GLStockG_Text(490.0, 102.0 + r * 14.0, "-", 0.075, 0.55, GLST_RED, 1, 3);
    }

    GLStockG_Box(362.0, 172.0, 132.0, 1.0, GLST_BORDER);
    gGLS_Mid = GLStockG_Text(427.0, 174.0, "$0.00", 0.15, 1.05, -1, 2, 2);
    GLStockG_Box(362.0, 190.0, 132.0, 1.0, GLST_BORDER);

    for (new r = 0; r < 5; r++) gGLS_Depth[1][r] = GLStockG_Box(362.0, 193.0 + r * 14.0, 12.0, 12.0, GLST_GREEN_DIM);
    for (new r = 0; r < 5; r++) {
        gGLS_Book[1][r][0] = GLStockG_Text(362.0, 194.0 + r * 14.0, "-", 0.075, 0.55, GLST_GREEN, 1, 1);
        gGLS_Book[1][r][1] = GLStockG_Text(445.0, 194.0 + r * 14.0, "-", 0.075, 0.55, GLST_GREEN, 1, 3);
        gGLS_Book[1][r][2] = GLStockG_Text(490.0, 194.0 + r * 14.0, "-", 0.075, 0.55, GLST_GREEN, 1, 3);
    }

    GLStockG_Text(362.0, 270.0, "PRICE", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(445.0, 270.0, "AMOUNT", 0.07, 0.50, GLST_MUTED, 1, 3);
    GLStockG_Text(490.0, 270.0, "TOTAL", 0.07, 0.50, GLST_MUTED, 1, 3);

    // Trade Panel Static
    GLStockG_Text(502.0, 74.0, "PLACE ORDER", 0.09, 0.70, -1, 1, 1);
    GLStockG_Text(502.0, 110.0, "ORDER TYPE", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(502.0, 138.0, "PRICE (USD)", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Box(502.0, 146.0, 128.0, 15.0, GLST_INPUT);
    GLStockG_Text(627.0, 148.0, "USD", 0.07, 0.50, GLST_MUTED, 1, 3);
    GLStockG_Text(502.0, 166.0, "QUANTITY (GLXC)", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Box(502.0, 174.0, 128.0, 15.0, GLST_INPUT);
    GLStockG_Text(627.0, 176.0, "GLXC", 0.07, 0.50, GLST_MUTED, 1, 3);
    GLStockG_Text(502.0, 212.0, "Available Balance", 0.07, 0.48, GLST_MUTED, 1, 1);
    GLStockG_Text(502.0, 224.0, "Estimated Total", 0.07, 0.48, GLST_MUTED, 1, 1);
    GLStockG_Text(502.0, 236.0, "Fee (0.1%)", 0.07, 0.48, GLST_MUTED, 1, 1);
    GLStockG_Text(502.0, 284.0, "BEST BID", 0.07, 0.50, GLST_MUTED, 1, 1);
    gGLS_BestBid = GLStockG_Text(502.0, 294.0, "$0.00", 0.09, 0.62, GLST_GREEN, 1, 1);
    GLStockG_Text(568.0, 284.0, "BEST ASK", 0.07, 0.50, GLST_MUTED, 1, 1);
    gGLS_BestAsk = GLStockG_Text(568.0, 294.0, "$0.00", 0.09, 0.62, GLST_RED, 1, 1);

    // Open Orders
    GLStockG_Text(10.0, 327.0, "OPEN ORDERS", 0.09, 0.70, -1, 1, 1);
    GLStockG_Text(348.0, 328.0, "YOUR ACTIVE ORDERS", 0.07, 0.50, GLST_MUTED, 1, 3);
    GLStockG_Text(10.0, 342.0, "TYPE", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(70.0, 342.0, "PRICE", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(130.0, 342.0, "AMOUNT", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(200.0, 342.0, "TOTAL", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(270.0, 342.0, "STATUS", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(348.0, 342.0, "CLOSE", 0.07, 0.50, GLST_MUTED, 1, 3);

    // Recent Trades
    GLStockG_Text(362.0, 327.0, "RECENT TRADES", 0.09, 0.70, -1, 1, 1);
    GLStockG_Text(628.0, 328.0, "LIVE FEED", 0.07, 0.50, GLST_MUTED, 1, 3);
    GLStockG_Text(362.0, 342.0, "PRICE", 0.07, 0.50, GLST_MUTED, 1, 1);
    GLStockG_Text(500.0, 342.0, "AMOUNT", 0.07, 0.50, GLST_MUTED, 1, 3);
    GLStockG_Text(628.0, 342.0, "TIME", 0.07, 0.50, GLST_MUTED, 1, 3);

    for (new r = 0; r < GLST_TRADES; r++) {
        gGLS_Trade[r][0] = GLStockG_Text(362.0, 356.0 + r * 15.0, "-", 0.075, 0.55, GLST_GREEN, 1, 1);
        gGLS_Trade[r][1] = GLStockG_Text(500.0, 356.0 + r * 15.0, "-", 0.075, 0.55, 0x9CA6BAFF, 1, 3);
        gGLS_Trade[r][2] = GLStockG_Text(628.0, 356.0 + r * 15.0, "-", 0.075, 0.55, GLST_MUTED, 1, 3);
    }

    GLStock_UpdateTFLabels();
    GLStock_BuildChart();
    GLStock_UpdateGlobals();
    SetTimer("GLStock_Tick", GLST_TICK_MS, true);
    return 1;
}

static GLStock_Open(playerid)
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return ShowKajurToast(playerid, TOAST_ERROR, "BELUM SIAP", "Kamu harus spawn terlebih dahulu.", 3000);

    if (pGLStockOpen[playerid]) return 1;

    if (!gGLStockInited) GLStock_Init();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 13);

    GLStock_CreatePlayerTD(playerid);
    pGLStockOpen[playerid] = true;
    pGLStockOpenedAt[playerid] = GetTickCount();
    g_KajurSuiteUIOpen[playerid] = true;
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    if (pGLStockPriceInput[playerid] <= 0.0) pGLStockPriceInput[playerid] = gGLStockPrice;

    for (new i = 0; i < gGLStockTDCount; i++) TextDrawShowForPlayer(playerid, gGLStockTD[i]);
    for (new i = 0; i < pGLStockAllCount[playerid]; i++) PlayerTextDrawShow(playerid, pGLStockAll[playerid][i]);

    GLStock_UpdateGlobals();
    GLStock_UpdatePlayer(playerid);
    GLStock_ChartRedraw();

    SelectTextDraw(playerid, 0x39FF14AA);
    return 1;
}

// ========================= PUBLIC EXPORTS =========================

forward GLStock_ForceClose(playerid, bool:cancelSelect);
public GLStock_ForceClose(playerid, bool:cancelSelect)
{
    if (!pGLStockOpen[playerid]) return 0;

    pGLStockOpen[playerid] = false;
    g_KajurSuiteUIOpen[playerid] = false;

    for (new i = 0; i < gGLStockTDCount; i++) TextDrawHideForPlayer(playerid, gGLStockTD[i]);
    if (gGLStockCandles) {
        for (new i = 0; i < GLST_CANDLES; i++) {
            TextDrawHideForPlayer(playerid, gGLS_CandleWick[i]);
            TextDrawHideForPlayer(playerid, gGLS_CandleBody[i]);
        }
    }
    GLStock_DestroyPlayerTD(playerid);

    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward GLStock_Tick();
public GLStock_Tick()
{
    GLStock_MarketStep();
    GLStock_MatchOrders();
    GLStock_BuildChart();
    GLStock_UpdateGlobals();
    GLStock_ChartRedraw();

    foreach (new i : Player) {
        if (pGLStockOpen[i]) GLStock_UpdatePlayer(i);
    }
    return 1;
}

forward GLStock_OnWalletLoaded(playerid, raceCheck);
public GLStock_OnWalletLoaded(playerid, raceCheck)
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid]) return 0;
    pGLStockWalletLoaded[playerid] = true;
    if (cache_num_rows() > 0) {
        cache_get_value_float(0, "shares", pGLStockShares[playerid]);
    } else {
        pGLStockShares[playerid] = 0.0;
    }
    return 1;
}

forward GLStock_OnClickTD(playerid, Text:clickedid);
public GLStock_OnClickTD(playerid, Text:clickedid)
{
    if (!pGLStockOpen[playerid]) return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - pGLStockOpenedAt[playerid] < 600) return 1;
        GLStock_ForceClose(playerid, false);
        return 1;
    }

    for (new i = 0; i < 6; i++) {
        if (clickedid == gGLS_TFChip[i] || clickedid == gGLS_TFLabel[i]) {
            gGLStockTF = i;
            GLStock_BuildChart();
            GLStock_UpdateTFLabels();
            GLStock_ChartRedraw();
            return 1;
        }
    }
    return 0;
}

forward GLStock_OnClickPTD(playerid, PlayerText:clickedid);
public GLStock_OnClickPTD(playerid, PlayerText:clickedid)
{
    if (!pGLStockOpen[playerid] || clickedid == PlayerText:INVALID_TEXT_DRAW) return 0;

    if (clickedid == pGLS_Close[playerid]) {
        GLStock_ForceClose(playerid, true);
        return 1;
    }

    for (new i = 0; i < 2; i++) {
        if (clickedid == pGLS_TabBg[playerid][i] || clickedid == pGLS_TabTx[playerid][i]) {
            pGLStockSide[playerid] = i;
            GLStock_UpdatePlayer(playerid);
            return 1;
        }
    }

    for (new i = 0; i < 2; i++) {
        if (clickedid == pGLS_TypeBg[playerid][i] || clickedid == pGLS_TypeTx[playerid][i]) {
            pGLStockType[playerid] = i;
            if (i == GLST_TYPE_MARKET || pGLStockPriceInput[playerid] <= 0.0)
                pGLStockPriceInput[playerid] = gGLStockPrice;
            GLStock_UpdatePlayer(playerid);
            return 1;
        }
    }

    for (new i = 0; i < 4; i++) {
        if (clickedid == pGLS_QuickBg[playerid][i] || clickedid == pGLS_QuickTx[playerid][i]) {
            GLStock_ApplyPercent(playerid, (i + 1) * 25);
            return 1;
        }
    }

    if (clickedid == pGLS_PriceBox[playerid]) {
        Dialog_Show(playerid, GLStockPriceInput, DIALOG_STYLE_INPUT, "{39FF14}Green Line EX - Harga Order",
            WHITE"Masukkan harga limit order (USD):", "Set", "Batal");
        return 1;
    }

    if (clickedid == pGLS_QtyBox[playerid]) {
        Dialog_Show(playerid, GLStockQtyInput, DIALOG_STYLE_INPUT, "{39FF14}Green Line EX - Jumlah GLXC",
            WHITE"Masukkan jumlah GLXC yang ingin di-order (0.01 - 10,000):", "Set", "Batal");
        return 1;
    }

    if (clickedid == pGLS_SubmitBg[playerid] || clickedid == pGLS_SubmitTx[playerid]) {
        GLStock_Submit(playerid);
        return 1;
    }

    for (new r = 0; r < GLST_MAX_ORDERS; r++) {
        if (clickedid == pGLS_OrderTx[playerid][r][5] && pGLStockOrderStatus[playerid][r] == GLST_ORDER_OPEN) {
            pGLStockOrderStatus[playerid][r] = GLST_ORDER_CANCELLED;
            GLStock_UpdatePlayer(playerid);
            ShowKajurToast(playerid, TOAST_INFO, "ORDER BATAL", "Limit order berhasil dibatalkan.", 3000);
            return 1;
        }
    }
    return 0;
}

// ========================= DIALOGS & COMMANDS =========================

Dialog:GLStockPriceInput(playerid, response, listitem, inputtext[])
{
    if (!pGLStockOpen[playerid]) return 1;
    if (response) {
        new Float:val;
        if (sscanf(inputtext, "f", val) || val <= 0.0) {
            ShowKajurToast(playerid, TOAST_ERROR, "INPUT SALAH", "Harga order tidak valid.", 3000);
        } else {
            if (val > 1000000.0) val = 1000000.0;
            pGLStockPriceInput[playerid] = val;
            pGLStockType[playerid] = GLST_TYPE_LIMIT;
            GLStock_UpdatePlayer(playerid);
        }
    }
    if (pGLStockOpen[playerid]) SelectTextDraw(playerid, 0x39FF14AA);
    return 1;
}

Dialog:GLStockQtyInput(playerid, response, listitem, inputtext[])
{
    if (!pGLStockOpen[playerid]) return 1;
    if (response) {
        new Float:val;
        if (sscanf(inputtext, "f", val) || val < 0.01 || val > 10000.0) {
            ShowKajurToast(playerid, TOAST_ERROR, "INPUT SALAH", "Jumlah GLXC harus 0.01 - 10,000.", 3000);
        } else {
            pGLStockQtyInput[playerid] = val;
            GLStock_UpdatePlayer(playerid);
        }
    }
    if (pGLStockOpen[playerid]) SelectTextDraw(playerid, 0x39FF14AA);
    return 1;
}

CMD:trading(playerid, params[])
    return GLStock_Open(playerid);

CMD:stock(playerid, params[])
    return GLStock_Open(playerid);

CMD:exchange(playerid, params[])
    return GLStock_Open(playerid);

// ========================= Y_HOOKS LIFECYCLE =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_exchange_wallets` (\
            `char_id` INT NOT NULL PRIMARY KEY,\
            `shares` FLOAT NOT NULL DEFAULT 0.0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    GLStock_Init();
    printf("[Green Line Module] GREEN LINE EX Trading Terminal loaded (/trading, /stock, /exchange).");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    pGLStockTDCreated[playerid] = false;
    pGLStockAllCount[playerid] = 0;
    for (new i = 0; i < GLST_MAX_PTD; i++) pGLStockAll[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    GLStock_ResetPlayer(playerid);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (SQL_IsCharacterLogged(playerid) && PlayerData[playerid][pID] > 0 && !pGLStockWalletLoaded[playerid]) {
        new q[128];
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT `shares` FROM `kajur_exchange_wallets` WHERE `char_id` = '%d' LIMIT 1",
            PlayerData[playerid][pID]);
        mysql_tquery(g_iHandle, q, "GLStock_OnWalletLoaded", "dd", playerid, g_MysqlRaceCheck[playerid]);
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    GLStock_ResetPlayer(playerid);
    return 1;
}
