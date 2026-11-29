/*==============================================================================
    Kajur Roleplay - Banking ATM, SPBU Fuel Dispenser & Paycheck Receipt UIs
    (#5 ATM & Kajur Bank | #6 Pom Bensin SPBU | #10 Struk Slip Gaji / Paycheck)
    Developer: hotwill
    Module: modules/kajur/banking_spbu_ui.pwn

    Distinctive Kajur Visual Craftsmanship (Anti-AI-Slop):
      - #5 ATM / Kajur Bank: Rounded split terminal with realistic Virtual Debit
        Card (overlapping twin Kajur logo circles + metallic EMV chip + live
        balance) & 1-tap quick cash pills ($500/$1K/$5K/$10K) + Setor/Transfer/Gaji!
      - #6 SPBU Fuel Dispenser: Rounded vertical console with Stacked 3-Layer
        Circular 3D Vehicle Medallion (actual model + real paint colors!), live
        dynamic Fuel Gauge Bar, and 1-tap +25% / +50% / FULL TANK fill pills!
      - #10 Struk Slip Gaji (Paycheck): Rounded modern digital payroll receipt
        with stacked circular '$' emblem & signature Perforated Dot-Row dividers!
      - Zero idle PlayerTextDraws (100% lazy create-on-open & destroy-on-close!)
==============================================================================*/

#if defined _KAJUR_BANKSPBU_INC
    #endinput
#endif
#define _KAJUR_BANKSPBU_INC

// ==================== #5 ATM / KAJUR BANK GLOBALS ====================
#define KBANK_MAX_G     40
static Text:gKBank_G[KBANK_MAX_G];
static gKBank_GCount = 0;
static Text:gKBank_BtnClose;
static Text:gKBank_BtnQuick[4]; // $500, $1K, $5K, $10K
static Text:gKBank_BtnAct[4];   // TARIK, SETOR, TRANSFER, SLIP GAJI
static bool:gKBank_GCreated = false;

static PlayerText:gKBank_PTD_Title[MAX_PLAYERS];
static PlayerText:gKBank_PTD_CardNum[MAX_PLAYERS];
static PlayerText:gKBank_PTD_CardBal[MAX_PLAYERS];
static PlayerText:gKBank_PTD_CardOwn[MAX_PLAYERS];
static PlayerText:gKBank_PTD_Cash[MAX_PLAYERS];
static bool:gKBank_Open[MAX_PLAYERS] = {false, ...};
static bool:gKBank_IsBank[MAX_PLAYERS] = {false, ...};
static gKBank_OpenTick[MAX_PLAYERS] = {0, ...};

// ==================== #6 SPBU FUEL DISPENSER GLOBALS ====================
#define KFUEL_MAX_G     26
static Text:gKFuel_G[KFUEL_MAX_G];
static gKFuel_GCount = 0;
static Text:gKFuel_BtnClose;
static Text:gKFuel_BtnPreset[3]; // +25%, +50%, FULL TANK
static bool:gKFuel_GCreated = false;

static PlayerText:gKFuel_PTD_Veh3D[MAX_PLAYERS];
static PlayerText:gKFuel_PTD_Info[MAX_PLAYERS];
static PlayerText:gKFuel_PTD_BarFill[MAX_PLAYERS];
static PlayerText:gKFuel_PTD_Pct[MAX_PLAYERS];
static PlayerText:gKFuel_PTD_Price[MAX_PLAYERS];
static bool:gKFuel_Open[MAX_PLAYERS] = {false, ...};
static gKFuel_PumpID[MAX_PLAYERS] = {-1, ...};
static gKFuel_OpenTick[MAX_PLAYERS] = {0, ...};

// ==================== #10 PAYCHECK RECEIPT GLOBALS ====================
#define KPAY_MAX_G      46
static Text:gKPay_G[KPAY_MAX_G];
static gKPay_GCount = 0;
static Text:gKPay_BtnClose;
static Text:gKPay_BtnClaim;
static Text:gKPay_BtnLog;
static bool:gKPay_GCreated = false;

static PlayerText:gKPay_PTD_Sub[MAX_PLAYERS];
static PlayerText:gKPay_PTD_Lines[MAX_PLAYERS];
static PlayerText:gKPay_PTD_Vals[MAX_PLAYERS];
static PlayerText:gKPay_PTD_Total[MAX_PLAYERS];
static PlayerText:gKPay_PTD_Status[MAX_PLAYERS];
static bool:gKPay_Open[MAX_PLAYERS] = {false, ...};
static gKPay_OpenTick[MAX_PLAYERS] = {0, ...};

// ==================== SHARED SHAPE HELPERS ====================

static KB_AddSpr(Text:arr[], &cnt, maxc, Float:x, Float:y, Float:w, Float:h, const tex[], col)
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

static KB_AddTxt(Text:arr[], &cnt, maxc, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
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
//   #5 ATM & KAJUR BANK VISUAL TERMINAL
// ==============================================================================

static KBank_CreateGlobal()
{
    if (gKBank_GCreated) return 1;
    gKBank_GCount = 0;

    new const colRim  = 0x0E2B19F0;
    new const colBg   = 0x07120BF6;
    new const colCard = 0x0E2B19F8;

    // 1. Outer Rounded Terminal Chassis (x=148..492, y=118..326)
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 144.0, 114.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 470.0, 114.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 144.0, 302.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 470.0, 302.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 157.0, 118.0, 326.0, 208.0, "LD_SPAC:white", colRim);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 148.0, 128.0, 344.0, 188.0, "LD_SPAC:white", colRim);

    // 2. Inner Deep Obsidian Glass Body
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 147.0, 117.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 471.0, 117.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 147.0, 303.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 471.0, 303.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 158.0, 120.0, 324.0, 204.0, "LD_SPAC:white", colBg);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 150.0, 129.0, 340.0, 186.0, "LD_SPAC:white", colBg);

    // Top Electric Sky-Blue Header Accent + Divider
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 160.0, 122.0, 320.0, 2.5, "LD_SPAC:white", 0x22E617FF);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 160.0, 147.0, 320.0, 1.0, "LD_SPAC:white", 0x52FF2E38);

    // 3. Left Realistic Rounded Kajur Virtual Debit Card (x=162..318, y=156..260)
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 159.0, 153.0, 18.0, 20.0, "LD_BEAT:chit", colCard);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 303.0, 153.0, 18.0, 20.0, "LD_BEAT:chit", colCard);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 159.0, 243.0, 18.0, 20.0, "LD_BEAT:chit", colCard);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 303.0, 243.0, 18.0, 20.0, "LD_BEAT:chit", colCard);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 168.0, 156.0, 144.0, 104.0, "LD_SPAC:white", colCard);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 162.0, 163.0, 156.0,  90.0, "LD_SPAC:white", colCard);

    // Subtle sheen strip across card + Twin Overlapping Circular Kajur Logo Marks!
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 162.0, 186.0, 156.0, 24.0, "LD_SPAC:white", 0x52FF2E18);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 286.0, 162.0, 14.0, 15.0, "LD_POOL:ball", 0x52FF2ECC);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 294.0, 162.0, 14.0, 15.0, "LD_POOL:ball", 0x22E617CC);

    // Metallic Gold EMV Chip on Virtual Debit Card
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 172.0, 175.0, 19.0, 13.0, "LD_SPAC:white", 0xE2B857EE);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 178.0, 175.0,  1.2, 13.0, "LD_SPAC:white", 0x0E2B19AA);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 184.5, 175.0,  1.2, 13.0, "LD_SPAC:white", 0x0E2B19AA);
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 172.0, 181.0, 19.0,  1.2, "LD_SPAC:white", 0x0E2B19AA);

    KB_AddTxt(gKBank_G, gKBank_GCount, KBANK_MAX_G, 172.0, 162.0, "GREEN LINE ~g~~h~DEBIT", 2, 0.140, 0.68, 1, 0xF2FFF0FF);
    KB_AddTxt(gKBank_G, gKBank_GCount, KBANK_MAX_G, 332.0, 155.0, "TARIK CEPAT (1 KLIK)", 2, 0.135, 0.66, 1, 0x8EFF78FF);

    // 4. Right Quick Withdraw Rounded Pill Buttons ($500, $1K, $5K, $10K)
    static const qLabels[4][10] = { "$500", "$1,000", "$5,000", "$10,000" };
    for (new q = 0; q < 4; q++) {
        new Float:qx = (q % 2 == 0) ? 334.0 : 410.0;
        new Float:qy = (q / 2 == 0) ? 172.0 : 204.0;

        gKBank_BtnQuick[q] = TextDrawCreate(qx + 33.0, qy, qLabels[q]);
        TextDrawFont(gKBank_BtnQuick[q], 2);
        TextDrawLetterSize(gKBank_BtnQuick[q], 0.185, 0.92);
        TextDrawTextSize(gKBank_BtnQuick[q], 16.0, 66.0);
        TextDrawAlignment(gKBank_BtnQuick[q], 2);
        TextDrawColor(gKBank_BtnQuick[q], 0xF2FFF0FF);
        TextDrawUseBox(gKBank_BtnQuick[q], 1);
        TextDrawBoxColor(gKBank_BtnQuick[q], 0x0E2B19EE);
        TextDrawSetOutline(gKBank_BtnQuick[q], 0);
        TextDrawSetShadow(gKBank_BtnQuick[q], 0);
        TextDrawSetProportional(gKBank_BtnQuick[q], 1);
        TextDrawSetSelectable(gKBank_BtnQuick[q], 1);
    }

    // 5. Right Lower Action Pills (TARIK CUSTOM | SETOR | TRANSFER | SLIP GAJI)
    static const actLabels[4][16] = { "TARIK CUSTOM", "SETOR TUNAI", "TRANSFER", "SLIP GAJI" };
    static const actCols[4]       = { 0x16B81AEE, 0x059669EE, 0x22E617EE, 0x14532DEE };
    for (new a = 0; a < 4; a++) {
        new Float:ax = (a % 2 == 0) ? 334.0 : 410.0;
        new Float:ay = (a / 2 == 0) ? 242.0 : 272.0;

        gKBank_BtnAct[a] = TextDrawCreate(ax + 33.0, ay, actLabels[a]);
        TextDrawFont(gKBank_BtnAct[a], 2);
        TextDrawLetterSize(gKBank_BtnAct[a], 0.145, 0.78);
        TextDrawTextSize(gKBank_BtnAct[a], 16.0, 66.0);
        TextDrawAlignment(gKBank_BtnAct[a], 2);
        TextDrawColor(gKBank_BtnAct[a], 0xFFFFFFFF);
        TextDrawUseBox(gKBank_BtnAct[a], 1);
        TextDrawBoxColor(gKBank_BtnAct[a], actCols[a]);
        TextDrawSetOutline(gKBank_BtnAct[a], 0);
        TextDrawSetShadow(gKBank_BtnAct[a], 0);
        TextDrawSetProportional(gKBank_BtnAct[a], 1);
        TextDrawSetSelectable(gKBank_BtnAct[a], 1);
    }

    // 6. Floating Circular Close Medallion (X) at Top-Right (cx=484, cy=126)
    KB_AddSpr(gKBank_G, gKBank_GCount, KBANK_MAX_G, 472.0, 113.0, 24.0, 26.0, "LD_POOL:ball", 0x52FF2EC0);
    gKBank_BtnClose = TextDrawCreate(474.0, 115.2, "LD_POOL:ball");
    TextDrawFont(gKBank_BtnClose, 4);
    TextDrawTextSize(gKBank_BtnClose, 20.0, 21.6);
    TextDrawColor(gKBank_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKBank_BtnClose, 1);
    KB_AddTxt(gKBank_G, gKBank_GCount, KBANK_MAX_G, 484.0, 121.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    gKBank_GCreated = true;
    return 1;
}

static KBank_RefreshDynamic(playerid)
{
    if (!gKBank_Open[playerid]) return 0;

    if (gKBank_PTD_Title[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKBank_PTD_Title[playerid], gKBank_IsBank[playerid] ? "GREEN LINE ~g~~h~BANK  ~w~(TELLER)" : "GREEN LINE ~g~~h~ATM  ~w~(24 JAM)");
    }
    if (gKBank_PTD_CardNum[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKBank_PTD_CardNum[playerid], PlayerData[playerid][pRekening] ? sprintf("NO. REK  %d", PlayerData[playerid][pRekening]) : "~r~BELUM ADA REKENING");
    }
    if (gKBank_PTD_CardBal[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKBank_PTD_CardBal[playerid], sprintf("~g~%s", FormatNumber(PlayerData[playerid][pBankMoney])));
    }
    if (gKBank_PTD_CardOwn[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKBank_PTD_CardOwn[playerid], ReturnName(playerid, 0));
    }
    if (gKBank_PTD_Cash[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKBank_PTD_Cash[playerid], sprintf("~w~UANG TUNAI DI DOMPET: ~g~%s", FormatNumber(GetMoney(playerid))));
    }
    return 1;
}

forward KajurBank_Close(playerid, bool:cancelSelect);
public KajurBank_Close(playerid, bool:cancelSelect)
{
    if (!gKBank_Open[playerid]) return 0;

    for (new i = 0; i < gKBank_GCount; i++) TextDrawHideForPlayer(playerid, gKBank_G[i]);
    TextDrawHideForPlayer(playerid, gKBank_BtnClose);
    for (new q = 0; q < 4; q++) TextDrawHideForPlayer(playerid, gKBank_BtnQuick[q]);
    for (new a = 0; a < 4; a++) TextDrawHideForPlayer(playerid, gKBank_BtnAct[a]);

    if (gKBank_PTD_Title[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKBank_PTD_Title[playerid]);   gKBank_PTD_Title[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKBank_PTD_CardNum[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKBank_PTD_CardNum[playerid]); gKBank_PTD_CardNum[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKBank_PTD_CardBal[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKBank_PTD_CardBal[playerid]); gKBank_PTD_CardBal[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKBank_PTD_CardOwn[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKBank_PTD_CardOwn[playerid]); gKBank_PTD_CardOwn[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKBank_PTD_Cash[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKBank_PTD_Cash[playerid]);    gKBank_PTD_Cash[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    gKBank_Open[playerid] = false;
    g_KajurSuiteUIOpen[playerid] = false;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurBank_Open(playerid, bool:isBank);
public KajurBank_Open(playerid, bool:isBank)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid)) return 0;
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime] > 0)
        return SendErrorMessage(playerid, "Tidak bisa mengakses Bank/ATM dalam kondisi saat ini.");
    if (isBank && !IsPlayerInBank(playerid))
        return SendErrorMessage(playerid, "Kamu tidak sedang berada di dalam Bank.");
    if (!isBank && !IsPlayerInBank(playerid) && ATM_Nearest(playerid) == -1)
        return SendErrorMessage(playerid, "Kamu tidak berada di dekat mesin ATM.");

    if (!PlayerData[playerid][pRekening]) {
        if (isBank) {
            Dialog_Show(playerid, KBankNewRek, DIALOG_STYLE_MSGBOX, "Green Line Bank - Buka Rekening",
                ""WHITE"Kamu belum memiliki rekening bank.\nIngin membuka rekening Green Line Bank baru dengan biaya "GREEN"$50"WHITE"?", "Buat ($50)", "Batal");
            return 1;
        }
        ShowKajurToast(playerid, TOAST_ERROR, "ATM GREEN LINE", "Kamu belum punya rekening bank! Buat dulu di Bank (/newrek).", 4000);
        return 1;
    }

    if (!gKBank_GCreated) KBank_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 2);
    if (gKBank_Open[playerid]) KajurBank_Close(playerid, false);

    gKBank_Open[playerid] = true;
    gKBank_IsBank[playerid] = isBank;
    g_KajurSuiteUIOpen[playerid] = true;
    gKBank_OpenTick[playerid] = GetTickCount();
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKBank_GCount; i++) TextDrawShowForPlayer(playerid, gKBank_G[i]);
    TextDrawShowForPlayer(playerid, gKBank_BtnClose);
    for (new q = 0; q < 4; q++) TextDrawShowForPlayer(playerid, gKBank_BtnQuick[q]);
    for (new a = 0; a < 4; a++) TextDrawShowForPlayer(playerid, gKBank_BtnAct[a]);

    gKBank_PTD_Title[playerid] = CreatePlayerTextDraw(playerid, 162.0, 129.0, "GREEN LINE BANK");
    PlayerTextDrawFont(playerid, gKBank_PTD_Title[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKBank_PTD_Title[playerid], 0.22, 1.05);
    PlayerTextDrawColor(playerid, gKBank_PTD_Title[playerid], 0xF2FFF0FF);
    PlayerTextDrawSetOutline(playerid, gKBank_PTD_Title[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKBank_PTD_Title[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKBank_PTD_Title[playerid], 1);

    gKBank_PTD_CardNum[playerid] = CreatePlayerTextDraw(playerid, 172.0, 195.0, "NO. REK");
    PlayerTextDrawFont(playerid, gKBank_PTD_CardNum[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKBank_PTD_CardNum[playerid], 0.165, 0.82);
    PlayerTextDrawColor(playerid, gKBank_PTD_CardNum[playerid], 0xC2FFB5FF);
    PlayerTextDrawSetOutline(playerid, gKBank_PTD_CardNum[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKBank_PTD_CardNum[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKBank_PTD_CardNum[playerid], 1);

    gKBank_PTD_CardBal[playerid] = CreatePlayerTextDraw(playerid, 172.0, 212.0, "$0");
    PlayerTextDrawFont(playerid, gKBank_PTD_CardBal[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKBank_PTD_CardBal[playerid], 0.30, 1.38);
    PlayerTextDrawColor(playerid, gKBank_PTD_CardBal[playerid], 0x4ADE80FF);
    PlayerTextDrawSetOutline(playerid, gKBank_PTD_CardBal[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKBank_PTD_CardBal[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKBank_PTD_CardBal[playerid], 1);

    gKBank_PTD_CardOwn[playerid] = CreatePlayerTextDraw(playerid, 172.0, 240.0, "NAME");
    PlayerTextDrawFont(playerid, gKBank_PTD_CardOwn[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKBank_PTD_CardOwn[playerid], 0.145, 0.72);
    PlayerTextDrawColor(playerid, gKBank_PTD_CardOwn[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gKBank_PTD_CardOwn[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKBank_PTD_CardOwn[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKBank_PTD_CardOwn[playerid], 1);

    gKBank_PTD_Cash[playerid] = CreatePlayerTextDraw(playerid, 240.0, 276.0, "CASH");
    PlayerTextDrawFont(playerid, gKBank_PTD_Cash[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKBank_PTD_Cash[playerid], 0.165, 0.82);
    PlayerTextDrawAlignment(playerid, gKBank_PTD_Cash[playerid], 2);
    PlayerTextDrawColor(playerid, gKBank_PTD_Cash[playerid], 0xDCFCE7FF);
    PlayerTextDrawSetOutline(playerid, gKBank_PTD_Cash[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKBank_PTD_Cash[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKBank_PTD_Cash[playerid], 1);

    KBank_RefreshDynamic(playerid);
    PlayerTextDrawShow(playerid, gKBank_PTD_Title[playerid]);
    PlayerTextDrawShow(playerid, gKBank_PTD_CardNum[playerid]);
    PlayerTextDrawShow(playerid, gKBank_PTD_CardBal[playerid]);
    PlayerTextDrawShow(playerid, gKBank_PTD_CardOwn[playerid]);
    PlayerTextDrawShow(playerid, gKBank_PTD_Cash[playerid]);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

static KBank_DoWithdraw(playerid, amount)
{
    if (!gKBank_Open[playerid] || !SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pJailTime] > 0) {
        KajurBank_Close(playerid, true);
        return 0;
    }
    if (!IsPlayerInBank(playerid) && ATM_Nearest(playerid) == -1) {
        KajurBank_Close(playerid, true);
        return SendErrorMessage(playerid, "Kamu sudah menjauh dari Bank/ATM.");
    }
    if (amount < 1 || amount > 20000) {
        ShowKajurToast(playerid, TOAST_ERROR, "TARIK TUNAI", "Batas tarik tunai per transaksi adalah $1 - $20,000.", 3500);
        return 0;
    }
    if (PlayerData[playerid][pBankMoney] < amount) {
        ShowKajurToast(playerid, TOAST_ERROR, "SALDO KURANG", "Saldo rekening bank kamu tidak mencukupi!", 3500);
        return 0;
    }
    if (amount > (2147483647 - GetMoney(playerid))) {
        ShowKajurToast(playerid, TOAST_ERROR, "BATAS TUNAI", "Uang tunai sudah mendekati batas maksimal.", 3500);
        return 0;
    }
    PlayerData[playerid][pBankMoney] -= amount;
    GiveMoney(playerid, amount);
    SQL_SaveCharacter(playerid);
    Log_Write("logs/bank_log.txt", "[%s] WITHDRAW %s (CharID:%d): %s | BankRem: %s",
        ReturnDate(), ReturnName(playerid, 0), PlayerData[playerid][pID], FormatNumber(amount), FormatNumber(PlayerData[playerid][pBankMoney]));
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "TARIK TUNAI", sprintf("Berhasil tarik %s! Saldo: %s.", FormatNumber(amount), FormatNumber(PlayerData[playerid][pBankMoney])), 3500);
    KBank_RefreshDynamic(playerid);
    return 1;
}

Dialog:KBankNewRek(playerid, response, listitem, inputtext[])
{
    if (response) cmd_newrek(playerid, "");
    return 1;
}

Dialog:KBankCustomWd(playerid, response, listitem, inputtext[])
{
    if (response && !isnull(inputtext)) {
        if (!IsNumeric(inputtext)) ShowKajurToast(playerid, TOAST_ERROR, "TARIK TUNAI", "Masukkan nominal angka murni!", 3500);
        else KBank_DoWithdraw(playerid, strval(inputtext));
    }
    if (gKBank_Open[playerid]) {
        gKBank_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}

Dialog:KBankCustomDep(playerid, response, listitem, inputtext[])
{
    if (response && !isnull(inputtext)) {
        if (!gKBank_Open[playerid] || !SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pJailTime] > 0) {
            KajurBank_Close(playerid, true);
            return 1;
        }
        if (!gKBank_IsBank[playerid] || !IsPlayerInBank(playerid)) {
            ShowKajurToast(playerid, TOAST_ERROR, "SETOR TUNAI", "Setor tunai hanya bisa dilakukan di kantor Bank!", 3500);
        } else if (!IsNumeric(inputtext)) {
            ShowKajurToast(playerid, TOAST_ERROR, "SETOR TUNAI", "Masukkan nominal angka murni!", 3500);
        } else {
            new amt = strval(inputtext);
            if (amt < 1 || amt > 100000) ShowKajurToast(playerid, TOAST_ERROR, "SETOR TUNAI", "Jumlah setor harus antara $1 - $100,000.", 3500);
            else if (GetMoney(playerid) < amt) ShowKajurToast(playerid, TOAST_ERROR, "UANG KURANG", "Uang tunai di dompetmu tidak mencukupi.", 3500);
            else if (amt > (2147483647 - PlayerData[playerid][pBankMoney])) ShowKajurToast(playerid, TOAST_ERROR, "BATAS SALDO", "Nominal melebihi batas saldo rekening.", 3500);
            else {
                GiveMoney(playerid, -amt);
                PlayerData[playerid][pBankMoney] += amt;
                SQL_SaveCharacter(playerid);
                Log_Write("logs/bank_log.txt", "[%s] DEPOSIT %s (CharID:%d): %s | BankNow: %s",
                    ReturnDate(), ReturnName(playerid, 0), PlayerData[playerid][pID], FormatNumber(amt), FormatNumber(PlayerData[playerid][pBankMoney]));
                PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                ShowKajurToast(playerid, TOAST_SUCCESS, "SETOR TUNAI", sprintf("Berhasil setor %s! Saldo: %s.", FormatNumber(amt), FormatNumber(PlayerData[playerid][pBankMoney])), 3500);
                KBank_RefreshDynamic(playerid);
            }
        }
    }
    if (gKBank_Open[playerid]) {
        gKBank_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}

Dialog:KBankTransfer(playerid, response, listitem, inputtext[])
{
    if (response && !isnull(inputtext)) {
        if (!gKBank_Open[playerid] || !SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pJailTime] > 0) {
            KajurBank_Close(playerid, true);
            return 1;
        }
        if (!IsPlayerInBank(playerid) && ATM_Nearest(playerid) == -1) {
            ShowKajurToast(playerid, TOAST_ERROR, "TRANSFER", "Kamu harus berada di Bank atau dekat ATM.", 3500);
        } else {
            new tgtStr[32], amtStr[24], targetid, amt;
            if (sscanf(inputtext, "s[32]s[24]", tgtStr, amtStr) || !IsNumeric(amtStr) || sscanf(tgtStr, "u", targetid)
                || targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || targetid == playerid || !SQL_IsCharacterLogged(targetid)) {
                ShowKajurToast(playerid, TOAST_ERROR, "TRANSFER", "Format: [ID/Nama Player Online] [Angka Murni]", 3500);
            } else if (PlayerData[targetid][pRekening] == 0) {
                ShowKajurToast(playerid, TOAST_ERROR, "TRANSFER", "Penerima belum memiliki rekening bank.", 3500);
            } else {
                amt = strval(amtStr);
                if (amt < 1 || amt > PlayerData[playerid][pBankMoney]) {
                    ShowKajurToast(playerid, TOAST_ERROR, "TRANSFER", "Saldo bank tidak mencukupi!", 3500);
                } else if (amt > (2147483647 - PlayerData[targetid][pBankMoney])) {
                    ShowKajurToast(playerid, TOAST_ERROR, "TRANSFER", "Nominal melebihi batas saldo bank penerima!", 3500);
                } else {
                    PlayerData[playerid][pBankMoney] -= amt;
                    PlayerData[targetid][pBankMoney] += amt;
                    SQL_SaveCharacter(playerid);
                    SQL_SaveCharacter(targetid);
                    Log_Write("logs/transfer_log.txt", "[%s] [ATM/BANK] %s (CharID:%d) transferred %s -> %s (CharID:%d)",
                        ReturnDate(), ReturnName(playerid, 0), PlayerData[playerid][pID], FormatNumber(amt), ReturnName(targetid, 0), PlayerData[targetid][pID]);
                    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                    ShowKajurToast(playerid, TOAST_SUCCESS, "TRANSFER BERHASIL", sprintf("Kirim %s ke %s.", FormatNumber(amt), ReturnName(targetid, 0)), 4000);
                    ShowKajurToast(targetid, TOAST_SUCCESS, "TRANSFER MASUK", sprintf("Terima %s dari %s.", FormatNumber(amt), ReturnName(playerid, 0)), 4000);
                    KBank_RefreshDynamic(playerid);
                }
            }
        }
    }
    if (gKBank_Open[playerid]) {
        gKBank_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}

// ==============================================================================
//   #6 SPBU / FUEL DISPENSER VISUAL CONSOLE
// ==============================================================================

static KFuel_CreateGlobal()
{
    if (gKFuel_GCreated) return 1;
    gKFuel_GCount = 0;

    new const colRim = 0x0E2B19F0;
    new const colBg  = 0x07120BF6;

    // 1. Vertical Rounded Dispenser Console on Right Side (x=448..614, y=126..364)
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 444.0, 122.0, 24.0, 26.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 594.0, 122.0, 24.0, 26.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 444.0, 342.0, 24.0, 26.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 594.0, 342.0, 24.0, 26.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 456.0, 126.0, 150.0, 238.0, "LD_SPAC:white", colRim);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 448.0, 135.0, 166.0, 220.0, "LD_SPAC:white", colRim);

    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 447.0, 125.0, 20.0, 22.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 595.0, 125.0, 20.0, 22.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 447.0, 343.0, 20.0, 22.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 595.0, 343.0, 20.0, 22.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 457.0, 128.0, 148.0, 234.0, "LD_SPAC:white", colBg);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 450.0, 136.0, 162.0, 218.0, "LD_SPAC:white", colBg);

    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 460.0, 130.0, 142.0, 2.5, "LD_SPAC:white", 0x22E617FF);
    KB_AddTxt(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 462.0, 136.0, "GREEN LINE ~g~~h~SPBU", 2, 0.21, 0.98, 1, 0xF2FFF0FF);

    // 2. Stacked 3-Layer Circular Vehicle Preview Medallion (cx=531, cy=188)
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 495.0, 152.0, 72.0, 78.0, "LD_POOL:ball", 0x52FF2E55);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 499.0, 156.2, 64.0, 69.5, "LD_POOL:ball", 0x0E2B19F0);
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 503.0, 160.5, 56.0, 61.0, "LD_POOL:ball", 0x07120BFF);

    // 3. Horizontal Fuel Gauge Track (x=464..598, y=246)
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 464.0, 246.0, 134.0, 8.0, "LD_SPAC:white", 0x12261AE8);

    // 4. 3 Quick-Fill Preset Pills (+25% | +50% | FULL TANK)
    static const fLabels[3][14] = { "ISI +25%", "ISI +50%", "FULL TANK" };
    static const fCols[3]       = { 0x0E2B19EE, 0x15803DEE, 0x16B81AF8 };
    for (new p = 0; p < 3; p++) {
        gKFuel_BtnPreset[p] = TextDrawCreate(531.0, 279.0 + (float(p) * 25.0), fLabels[p]);
        TextDrawFont(gKFuel_BtnPreset[p], 2);
        TextDrawLetterSize(gKFuel_BtnPreset[p], 0.165, 0.82);
        TextDrawTextSize(gKFuel_BtnPreset[p], 16.0, 128.0);
        TextDrawAlignment(gKFuel_BtnPreset[p], 2);
        TextDrawColor(gKFuel_BtnPreset[p], 0xFFFFFFFF);
        TextDrawUseBox(gKFuel_BtnPreset[p], 1);
        TextDrawBoxColor(gKFuel_BtnPreset[p], fCols[p]);
        TextDrawSetOutline(gKFuel_BtnPreset[p], 0);
        TextDrawSetShadow(gKFuel_BtnPreset[p], 0);
        TextDrawSetProportional(gKFuel_BtnPreset[p], 1);
        TextDrawSetSelectable(gKFuel_BtnPreset[p], 1);
    }

    // 5. Floating Circular Close Medallion (X)
    KB_AddSpr(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 594.0, 121.0, 22.0, 24.0, "LD_POOL:ball", 0x52FF2EC0);
    gKFuel_BtnClose = TextDrawCreate(596.0, 123.0, "LD_POOL:ball");
    TextDrawFont(gKFuel_BtnClose, 4);
    TextDrawTextSize(gKFuel_BtnClose, 18.0, 20.0);
    TextDrawColor(gKFuel_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKFuel_BtnClose, 1);
    KB_AddTxt(gKFuel_G, gKFuel_GCount, KFUEL_MAX_G, 605.0, 128.5, "X", 2, 0.19, 0.90, 2, 0xF8FAFCFF);

    gKFuel_GCreated = true;
    return 1;
}

static KFuel_Refresh(playerid)
{
    if (!gKFuel_Open[playerid]) return 0;
    new vehid = GetPlayerVehicleID(playerid);
    new pumpid = gKFuel_PumpID[playerid];
    if (!IsValidVehicle(vehid) || pumpid == -1) return 0;

    new Float:fuel = CoreVehicles[vehid][vehFuel];
    if (fuel < 0.0) fuel = 0.0;
    if (fuel > 100.0) fuel = 100.0;

    new bizid = PumpData[pumpid][pumpBusiness];
    new pricePer2L = BusinessData[bizid][bizPrices][3];
    if (pricePer2L < 1) pricePer2L = 5;
    new needFull = floatround(100.0 - fuel, floatround_ceil);
    new costFull = ((needFull + 1) / 2) * pricePer2L;

    if (gKFuel_PTD_Info[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKFuel_PTD_Info[playerid], sprintf("~g~~h~%s  ~w~-  STOK %dL", GetVehicleNameByModel(GetVehicleModel(vehid)), PumpData[pumpid][pumpFuel]));
    }
    if (gKFuel_PTD_BarFill[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        new Float:fw = (fuel / 100.0) * 134.0;
        if (fw < 2.0) fw = 2.0;
        PlayerTextDrawTextSize(playerid, gKFuel_PTD_BarFill[playerid], fw, 8.0);
        PlayerTextDrawColor(playerid, gKFuel_PTD_BarFill[playerid], (fuel < 25.0) ? 0xEF4444FF : ((fuel < 55.0) ? 0xF59E0BFF : 0x52FF2EFF));
        PlayerTextDrawShow(playerid, gKFuel_PTD_BarFill[playerid]);
    }
    if (gKFuel_PTD_Pct[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKFuel_PTD_Pct[playerid], sprintf("BBM: ~g~~h~%.0f%%", fuel));
    }
    if (gKFuel_PTD_Price[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKFuel_PTD_Price[playerid], sprintf("~w~Harga: ~g~%s/2L  ~w~- Full: ~y~%s", FormatNumber(pricePer2L), FormatNumber(costFull)));
    }
    return 1;
}

forward KajurFuel_Close(playerid, bool:cancelSelect);
public KajurFuel_Close(playerid, bool:cancelSelect)
{
    if (!gKFuel_Open[playerid]) return 0;

    for (new i = 0; i < gKFuel_GCount; i++) TextDrawHideForPlayer(playerid, gKFuel_G[i]);
    TextDrawHideForPlayer(playerid, gKFuel_BtnClose);
    for (new p = 0; p < 3; p++) TextDrawHideForPlayer(playerid, gKFuel_BtnPreset[p]);

    if (gKFuel_PTD_Veh3D[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKFuel_PTD_Veh3D[playerid]);   gKFuel_PTD_Veh3D[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFuel_PTD_Info[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKFuel_PTD_Info[playerid]);    gKFuel_PTD_Info[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFuel_PTD_BarFill[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFuel_PTD_BarFill[playerid]); gKFuel_PTD_BarFill[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFuel_PTD_Pct[playerid] != PlayerText:INVALID_TEXT_DRAW)     { PlayerTextDrawDestroy(playerid, gKFuel_PTD_Pct[playerid]);     gKFuel_PTD_Pct[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFuel_PTD_Price[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKFuel_PTD_Price[playerid]);   gKFuel_PTD_Price[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    gKFuel_Open[playerid] = false;
    gKFuel_PumpID[playerid] = -1;
    g_KajurSuiteUIOpen[playerid] = false;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurFuel_Open(playerid, pumpid);
public KajurFuel_Open(playerid, pumpid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || GetPlayerState(playerid) != PLAYER_STATE_DRIVER || pumpid == -1) return 0;

    new vehid = GetPlayerVehicleID(playerid);
    new mdl = GetVehicleModel(vehid);
    if (mdl == 481 || mdl == 509 || mdl == 510) return SendErrorMessage(playerid, "Sepeda tidak memerlukan bahan bakar!");

    new bizid = PumpData[pumpid][pumpBusiness];
    if (BusinessData[bizid][bizSeal] == 1) return SendErrorMessage(playerid, "SPBU ini sedang disegel oleh pihak berwenang.");
    if (PumpData[pumpid][pumpRefilled]) return SendErrorMessage(playerid, "Pompa ini sedang dalam pengisian/maintenance.");
    if (PumpData[pumpid][pumpFuel] < 1) return SendErrorMessage(playerid, "Stok bensin di pompa ini sedang habis.");
    if (CoreVehicles[vehid][vehFuel] >= 99.0) {
        ShowKajurToast(playerid, TOAST_INFO, "SPBU GREEN LINE", "Tangki bahan bakar kendaraanmu sudah penuh!", 3000);
        return 1;
    }

    if (GetEngineStatus(vehid)) {
        SetEngineStatus(vehid, 0);
        ShowKajurToast(playerid, TOAST_INFO, "SPBU GREEN LINE", "Mesin dimatikan otomatis demi keamanan pengisian BBM.", 2600);
    }

    if (!gKFuel_GCreated) KFuel_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 3);
    if (gKFuel_Open[playerid]) KajurFuel_Close(playerid, false);

    gKFuel_Open[playerid] = true;
    gKFuel_PumpID[playerid] = pumpid;
    g_KajurSuiteUIOpen[playerid] = true;
    gKFuel_OpenTick[playerid] = GetTickCount();
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKFuel_GCount; i++) TextDrawShowForPlayer(playerid, gKFuel_G[i]);
    TextDrawShowForPlayer(playerid, gKFuel_BtnClose);
    for (new p = 0; p < 3; p++) TextDrawShowForPlayer(playerid, gKFuel_BtnPreset[p]);

    new vslot = Vehicle_GetID(vehid);
    new c1 = (vslot != -1) ? VehicleData[vslot][cColor1] : 79;
    new c2 = (vslot != -1) ? VehicleData[vslot][cColor2] : 79;

    gKFuel_PTD_Veh3D[playerid] = CreatePlayerTextDraw(playerid, 502.0, 159.0, "_");
    PlayerTextDrawFont(playerid, gKFuel_PTD_Veh3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKFuel_PTD_Veh3D[playerid], 58.0, 62.0);
    PlayerTextDrawColor(playerid, gKFuel_PTD_Veh3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKFuel_PTD_Veh3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewModel(playerid, gKFuel_PTD_Veh3D[playerid], GetVehicleModel(vehid));
    PlayerTextDrawSetPreviewRot(playerid, gKFuel_PTD_Veh3D[playerid], -14.0, 0.0, -38.0, 1.02);
    PlayerTextDrawSetPreviewVehCol(playerid, gKFuel_PTD_Veh3D[playerid], c1, c2);

    gKFuel_PTD_Info[playerid] = CreatePlayerTextDraw(playerid, 531.0, 232.0, "VEH");
    PlayerTextDrawFont(playerid, gKFuel_PTD_Info[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKFuel_PTD_Info[playerid], 0.130, 0.65);
    PlayerTextDrawAlignment(playerid, gKFuel_PTD_Info[playerid], 2);
    PlayerTextDrawColor(playerid, gKFuel_PTD_Info[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gKFuel_PTD_Info[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKFuel_PTD_Info[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKFuel_PTD_Info[playerid], 1);

    gKFuel_PTD_BarFill[playerid] = CreatePlayerTextDraw(playerid, 464.0, 246.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKFuel_PTD_BarFill[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKFuel_PTD_BarFill[playerid], 60.0, 8.0);
    PlayerTextDrawColor(playerid, gKFuel_PTD_BarFill[playerid], 0x52FF2EFF);

    gKFuel_PTD_Pct[playerid] = CreatePlayerTextDraw(playerid, 531.0, 256.5, "BBM");
    PlayerTextDrawFont(playerid, gKFuel_PTD_Pct[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKFuel_PTD_Pct[playerid], 0.160, 0.78);
    PlayerTextDrawAlignment(playerid, gKFuel_PTD_Pct[playerid], 2);
    PlayerTextDrawColor(playerid, gKFuel_PTD_Pct[playerid], 0xF2FFF0FF);
    PlayerTextDrawSetOutline(playerid, gKFuel_PTD_Pct[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKFuel_PTD_Pct[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKFuel_PTD_Pct[playerid], 1);

    gKFuel_PTD_Price[playerid] = CreatePlayerTextDraw(playerid, 531.0, 267.0, "HARGA");
    PlayerTextDrawFont(playerid, gKFuel_PTD_Price[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKFuel_PTD_Price[playerid], 0.125, 0.64);
    PlayerTextDrawAlignment(playerid, gKFuel_PTD_Price[playerid], 2);
    PlayerTextDrawColor(playerid, gKFuel_PTD_Price[playerid], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKFuel_PTD_Price[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKFuel_PTD_Price[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKFuel_PTD_Price[playerid], 1);

    KFuel_Refresh(playerid);
    PlayerTextDrawShow(playerid, gKFuel_PTD_Veh3D[playerid]);
    PlayerTextDrawShow(playerid, gKFuel_PTD_Info[playerid]);
    PlayerTextDrawShow(playerid, gKFuel_PTD_BarFill[playerid]);
    PlayerTextDrawShow(playerid, gKFuel_PTD_Pct[playerid]);
    PlayerTextDrawShow(playerid, gKFuel_PTD_Price[playerid]);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

static KFuel_DoFill(playerid, Float:addPct)
{
    if (!gKFuel_Open[playerid] || GetPlayerState(playerid) != PLAYER_STATE_DRIVER) {
        KajurFuel_Close(playerid, true);
        return 0;
    }
    new vehid = GetPlayerVehicleID(playerid);
    new pumpid = gKFuel_PumpID[playerid];
    if (!IsValidVehicle(vehid) || pumpid == -1 || Pump_Nearest(playerid) != pumpid || PumpData[pumpid][pumpRefilled]) {
        KajurFuel_Close(playerid, true);
        return 0;
    }

    new Float:cur = CoreVehicles[vehid][vehFuel];
    if (cur < 0.0) cur = 0.0;
    new Float:need = 100.0 - cur;
    if (need <= 0.5) {
        ShowKajurToast(playerid, TOAST_INFO, "SPBU GREEN LINE", "Tangki bensin sudah penuh (100%)!", 2800);
        return 0;
    }
    if (addPct > need) addPct = need;

    new liters = floatround(addPct, floatround_ceil);
    if (liters > PumpData[pumpid][pumpFuel]) liters = PumpData[pumpid][pumpFuel];
    if (liters < 1) {
        ShowKajurToast(playerid, TOAST_ERROR, "STOK HABIS", "Stok BBM pompa ini sudah habis!", 3200);
        return 0;
    }

    new bizid = PumpData[pumpid][pumpBusiness];
    new pricePer2L = BusinessData[bizid][bizPrices][3];
    if (pricePer2L < 1) pricePer2L = 5;
    new totalCost = ((liters + 1) / 2) * pricePer2L;

    if (GetMoney(playerid) < totalCost) {
        ShowKajurToast(playerid, TOAST_ERROR, "UANG KURANG", sprintf("Butuh %s tunai untuk mengisi %dL bensin!", FormatNumber(totalCost), liters), 3500);
        return 0;
    }

    GiveMoney(playerid, -totalCost);
    CoreVehicles[vehid][vehFuel] += float(liters);
    if (CoreVehicles[vehid][vehFuel] > 100.0) CoreVehicles[vehid][vehFuel] = 100.0;

    PumpData[pumpid][pumpFuel] -= liters;
    BusinessData[bizid][bizVault] += totalCost;
    Business_Save(bizid);
    Pump_Save(pumpid);
    Pump_Refresh(pumpid);

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s mengisi %d liter bahan bakar ke kendaraannya (%s).", ReturnName(playerid, 0, 1), liters, FormatNumber(totalCost));
    ShowKajurToast(playerid, TOAST_SUCCESS, "ISI BENSIN", sprintf("+%dL berhasil (%s). BBM kini %.0f%%!", liters, FormatNumber(totalCost), CoreVehicles[vehid][vehFuel]), 3500);
    KFuel_Refresh(playerid);

    if (CoreVehicles[vehid][vehFuel] >= 99.5) {
        KajurFuel_Close(playerid, true);
    }
    return 1;
}

// ==============================================================================
//   #10 STRUK SLIP GAJI / PAYCHECK VISUAL RECEIPT CARD
// ==============================================================================

static KPay_CreateGlobal()
{
    if (gKPay_GCreated) return 1;
    gKPay_GCount = 0;

    new const colRim = 0x0E2B19F0;
    new const colBg  = 0x07120BF6;

    // 1. Rounded Vertical Digital Receipt Card (x=212..428, y=104..346)
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 208.0, 100.0, 24.0, 26.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 408.0, 100.0, 24.0, 26.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 208.0, 324.0, 24.0, 26.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 408.0, 324.0, 24.0, 26.0, "LD_BEAT:chit", colRim);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 220.0, 104.0, 200.0, 242.0, "LD_SPAC:white", colRim);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 212.0, 113.0, 216.0, 224.0, "LD_SPAC:white", colRim);

    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 211.0, 103.0, 20.0, 22.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 409.0, 103.0, 20.0, 22.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 211.0, 325.0, 20.0, 22.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 409.0, 325.0, 20.0, 22.0, "LD_BEAT:chit", colBg);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 221.0, 106.0, 198.0, 238.0, "LD_SPAC:white", colBg);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 214.0, 114.0, 212.0, 222.0, "LD_SPAC:white", colBg);

    // 2. Top Stacked 3-Layer Circular '$' Payroll Medallion (cx=320, cy=130)
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 302.0, 111.0, 36.0, 39.0, "LD_POOL:ball", 0x52FF2E55);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 305.0, 114.2, 30.0, 32.5, "LD_POOL:ball", 0x16B81AF0);
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 308.0, 117.5, 24.0, 26.0, "LD_POOL:ball", 0x07120BFF);
    KB_AddTxt(gKPay_G, gKPay_GCount, KPAY_MAX_G, 320.0, 121.0, "$", 2, 0.32, 1.50, 2, 0x52FF2EFF);
    KB_AddTxt(gKPay_G, gKPay_GCount, KPAY_MAX_G, 320.0, 151.0, "SLIP GAJI ~g~~h~GREEN LINE", 2, 0.195, 0.92, 2, 0xF2FFF0FF);

    // 3. Signature Perforated Receipt Dot-Rows (10 circular micro-dots top + 10 bottom!)
    for (new d = 0; d < 10; d++) {
        new Float:dx = 228.0 + (float(d) * 19.6);
        KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, dx, 173.0, 4.5, 4.8, "LD_POOL:ball", 0x52FF2E55);
        KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, dx, 267.0, 4.5, 4.8, "LD_POOL:ball", 0x52FF2E55);
    }

    // 4. Bottom Action Pills (CAIRKAN GAJI | RIWAYAT)
    gKPay_BtnClaim = TextDrawCreate(278.0, 315.0, "CAIRKAN GAJI");
    TextDrawFont(gKPay_BtnClaim, 2);
    TextDrawLetterSize(gKPay_BtnClaim, 0.155, 0.78);
    TextDrawTextSize(gKPay_BtnClaim, 16.0, 102.0);
    TextDrawAlignment(gKPay_BtnClaim, 2);
    TextDrawColor(gKPay_BtnClaim, 0xFFFFFFFF);
    TextDrawUseBox(gKPay_BtnClaim, 1);
    TextDrawBoxColor(gKPay_BtnClaim, 0x059669F0);
    TextDrawSetOutline(gKPay_BtnClaim, 0);
    TextDrawSetShadow(gKPay_BtnClaim, 0);
    TextDrawSetProportional(gKPay_BtnClaim, 1);
    TextDrawSetSelectable(gKPay_BtnClaim, 1);

    gKPay_BtnLog = TextDrawCreate(373.0, 315.0, "RIWAYAT");
    TextDrawFont(gKPay_BtnLog, 2);
    TextDrawLetterSize(gKPay_BtnLog, 0.155, 0.78);
    TextDrawTextSize(gKPay_BtnLog, 16.0, 74.0);
    TextDrawAlignment(gKPay_BtnLog, 2);
    TextDrawColor(gKPay_BtnLog, 0xE6FFE0FF);
    TextDrawUseBox(gKPay_BtnLog, 1);
    TextDrawBoxColor(gKPay_BtnLog, 0x0E2B19EE);
    TextDrawSetOutline(gKPay_BtnLog, 0);
    TextDrawSetShadow(gKPay_BtnLog, 0);
    TextDrawSetProportional(gKPay_BtnLog, 1);
    TextDrawSetSelectable(gKPay_BtnLog, 1);

    // 5. Floating Circular Close Medallion (X)
    KB_AddSpr(gKPay_G, gKPay_GCount, KPAY_MAX_G, 408.0, 99.0, 22.0, 24.0, "LD_POOL:ball", 0x52FF2EC0);
    gKPay_BtnClose = TextDrawCreate(410.0, 101.0, "LD_POOL:ball");
    TextDrawFont(gKPay_BtnClose, 4);
    TextDrawTextSize(gKPay_BtnClose, 18.0, 20.0);
    TextDrawColor(gKPay_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKPay_BtnClose, 1);
    KB_AddTxt(gKPay_G, gKPay_GCount, KPAY_MAX_G, 419.0, 106.5, "X", 2, 0.19, 0.90, 2, 0xF8FAFCFF);

    gKPay_GCreated = true;
    return 1;
}

static KPay_Refresh(playerid)
{
    if (!gKPay_Open[playerid]) return 0;

    new sal = 0;
    GetSalaryMoney(playerid, sal);
    new facSal = (GetFactionType(playerid) != FACTION_GANG && PlayerData[playerid][pFaction] != -1 && PlayerData[playerid][pDutyTime] > 0) ? (PlayerData[playerid][pDutyTime] * 5) : 0;
    new parkFee = (!House_GetCount(playerid) && Vehicle_GetCount(playerid) > 0) ? (Vehicle_GetCount(playerid) * 10) : 0;
    new estNet = sal + facSal + 20 - parkFee - 10;

    if (gKPay_PTD_Sub[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKPay_PTD_Sub[playerid], sprintf("%s  -  REK #%d", ReturnName(playerid, 0), PlayerData[playerid][pRekening]));
    }
    if (gKPay_PTD_Lines[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKPay_PTD_Lines[playerid], "Gaji Kerja / Sidejob~n~~n~Gaji Faksi (Duty)~n~~n~Bunga Bank (Est.)~n~~n~Parkir & Pajak~n~~n~Saldo Bank Saat Ini");
    }
    if (gKPay_PTD_Vals[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKPay_PTD_Vals[playerid],
            sprintf("~g~%s~n~~n~~g~%s~n~~n~~g~~h~+$10 - $50~n~~n~~r~-%s (+Pajak)~n~~n~~w~%s",
            FormatNumber(sal), FormatNumber(facSal), FormatNumber(parkFee), FormatNumber(PlayerData[playerid][pBankMoney])));
    }
    if (gKPay_PTD_Total[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKPay_PTD_Total[playerid], sprintf("EST. BERSIH: ~g~%s", FormatNumber(estNet > 0 ? estNet : 0)));
    }
    if (gKPay_PTD_Status[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKPay_PTD_Status[playerid], PlayerData[playerid][pCanPaycheck] ? "~g~STATUS: SIAP DICAIRKAN SEKARANG" : sprintf("~y~STATUS: TUNGGU WAKTU PAYCHECK (%d/60 MNT)", PlayerData[playerid][pMinutes]));
    }
    return 1;
}

forward KajurPay_Close(playerid, bool:cancelSelect);
public KajurPay_Close(playerid, bool:cancelSelect)
{
    if (!gKPay_Open[playerid]) return 0;

    for (new i = 0; i < gKPay_GCount; i++) TextDrawHideForPlayer(playerid, gKPay_G[i]);
    TextDrawHideForPlayer(playerid, gKPay_BtnClose);
    TextDrawHideForPlayer(playerid, gKPay_BtnClaim);
    TextDrawHideForPlayer(playerid, gKPay_BtnLog);

    if (gKPay_PTD_Sub[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKPay_PTD_Sub[playerid]);    gKPay_PTD_Sub[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKPay_PTD_Lines[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKPay_PTD_Lines[playerid]);  gKPay_PTD_Lines[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKPay_PTD_Vals[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKPay_PTD_Vals[playerid]);   gKPay_PTD_Vals[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKPay_PTD_Total[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKPay_PTD_Total[playerid]);  gKPay_PTD_Total[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKPay_PTD_Status[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKPay_PTD_Status[playerid]); gKPay_PTD_Status[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    gKPay_Open[playerid] = false;
    g_KajurSuiteUIOpen[playerid] = false;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurPay_Open(playerid);
public KajurPay_Open(playerid)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid)) return 0;
    if (!gKPay_GCreated) KPay_CreateGlobal();

    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 4);
    if (gKPay_Open[playerid]) KajurPay_Close(playerid, false);

    gKPay_Open[playerid] = true;
    g_KajurSuiteUIOpen[playerid] = true;
    gKPay_OpenTick[playerid] = GetTickCount();
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKPay_GCount; i++) TextDrawShowForPlayer(playerid, gKPay_G[i]);
    TextDrawShowForPlayer(playerid, gKPay_BtnClose);
    TextDrawShowForPlayer(playerid, gKPay_BtnClaim);
    TextDrawShowForPlayer(playerid, gKPay_BtnLog);

    gKPay_PTD_Sub[playerid] = CreatePlayerTextDraw(playerid, 320.0, 161.5, "SUB");
    PlayerTextDrawFont(playerid, gKPay_PTD_Sub[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKPay_PTD_Sub[playerid], 0.130, 0.66);
    PlayerTextDrawAlignment(playerid, gKPay_PTD_Sub[playerid], 2);
    PlayerTextDrawColor(playerid, gKPay_PTD_Sub[playerid], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKPay_PTD_Sub[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKPay_PTD_Sub[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKPay_PTD_Sub[playerid], 1);

    gKPay_PTD_Lines[playerid] = CreatePlayerTextDraw(playerid, 228.0, 184.0, "LINES");
    PlayerTextDrawFont(playerid, gKPay_PTD_Lines[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKPay_PTD_Lines[playerid], 0.150, 0.78);
    PlayerTextDrawAlignment(playerid, gKPay_PTD_Lines[playerid], 1);
    PlayerTextDrawColor(playerid, gKPay_PTD_Lines[playerid], 0xDCFCE7FF);
    PlayerTextDrawSetOutline(playerid, gKPay_PTD_Lines[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKPay_PTD_Lines[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKPay_PTD_Lines[playerid], 1);

    gKPay_PTD_Vals[playerid] = CreatePlayerTextDraw(playerid, 412.0, 184.0, "VALS");
    PlayerTextDrawFont(playerid, gKPay_PTD_Vals[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKPay_PTD_Vals[playerid], 0.150, 0.78);
    PlayerTextDrawAlignment(playerid, gKPay_PTD_Vals[playerid], 3);
    PlayerTextDrawColor(playerid, gKPay_PTD_Vals[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKPay_PTD_Vals[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKPay_PTD_Vals[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKPay_PTD_Vals[playerid], 1);

    gKPay_PTD_Total[playerid] = CreatePlayerTextDraw(playerid, 320.0, 277.0, "TOTAL");
    PlayerTextDrawFont(playerid, gKPay_PTD_Total[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKPay_PTD_Total[playerid], 0.21, 1.00);
    PlayerTextDrawAlignment(playerid, gKPay_PTD_Total[playerid], 2);
    PlayerTextDrawColor(playerid, gKPay_PTD_Total[playerid], 0xF2FFF0FF);
    PlayerTextDrawSetOutline(playerid, gKPay_PTD_Total[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKPay_PTD_Total[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKPay_PTD_Total[playerid], 1);

    gKPay_PTD_Status[playerid] = CreatePlayerTextDraw(playerid, 320.0, 294.5, "STATUS");
    PlayerTextDrawFont(playerid, gKPay_PTD_Status[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKPay_PTD_Status[playerid], 0.130, 0.66);
    PlayerTextDrawAlignment(playerid, gKPay_PTD_Status[playerid], 2);
    PlayerTextDrawColor(playerid, gKPay_PTD_Status[playerid], 0xC2FFB5FF);
    PlayerTextDrawSetOutline(playerid, gKPay_PTD_Status[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKPay_PTD_Status[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKPay_PTD_Status[playerid], 1);

    KPay_Refresh(playerid);
    PlayerTextDrawShow(playerid, gKPay_PTD_Sub[playerid]);
    PlayerTextDrawShow(playerid, gKPay_PTD_Lines[playerid]);
    PlayerTextDrawShow(playerid, gKPay_PTD_Vals[playerid]);
    PlayerTextDrawShow(playerid, gKPay_PTD_Total[playerid]);
    PlayerTextDrawShow(playerid, gKPay_PTD_Status[playerid]);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

static KPay_ExecuteClaim(playerid)
{
    if (!SQL_IsCharacterLogged(playerid)) return 0;
    if (PlayerData[playerid][pRekening] == 0) {
        ShowKajurToast(playerid, TOAST_ERROR, "SLIP GAJI", "Buat rekening bank terlebih dahulu (/newrek) untuk mencairkan gaji!", 4000);
        return 0;
    }
    if (!PlayerData[playerid][pCanPaycheck]) {
        ShowKajurToast(playerid, TOAST_WARNING, "SLIP GAJI", sprintf("Belum waktunya paycheck (%d/60 menit bermain).", PlayerData[playerid][pMinutes]), 3500);
        return 0;
    }
    if (Inventory_GetVipTier(playerid) == 0 && !IsPlayerInBank(playerid) && ATM_Nearest(playerid) == -1) {
        ShowKajurToast(playerid, TOAST_ERROR, "SLIP GAJI", "Kunjungi Bank atau ATM untuk mencairkan gaji (kecuali VIP).", 4000);
        return 0;
    }

    new sal = 0;
    GetSalaryMoney(playerid, sal);
    new paycheck = RandomEx(10, 50);
    new facSal = (GetFactionType(playerid) != FACTION_GANG && PlayerData[playerid][pFaction] != -1) ? (PlayerData[playerid][pDutyTime] * 5) : 0;
    new parkFee = (!House_GetCount(playerid) && Vehicle_GetCount(playerid) > 0) ? (Vehicle_GetCount(playerid) * 10) : 0;
    new tax = paycheck - RandomEx(5, 15);
    if (tax < 0) tax = 0;

    PlayerData[playerid][pMinutes] = 0;
    PlayerData[playerid][pCanPaycheck] = 0;
    new delta = (paycheck + facSal) - (parkFee + tax);
    if (delta < 0 && PlayerData[playerid][pBankMoney] + delta < 0) {
        PlayerData[playerid][pBankMoney] = 0;
    } else {
        PlayerData[playerid][pBankMoney] += delta;
    }
    GivePlayerSalary(playerid);
    if (--PlayerData[playerid][pJobLeave] <= 0) PlayerData[playerid][pJobLeave] = 0;
    PlayerData[playerid][pDutyTime] = 0;
    Tax_AddPercent(parkFee + tax);
    SQL_SaveCharacter(playerid);

    new totalGain = sal + paycheck + facSal - parkFee - tax;
    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "GAJI CAIR", sprintf("Total %s masuk ke rekening bank! Saldo: %s.", FormatNumber(totalGain), FormatNumber(PlayerData[playerid][pBankMoney])), 5000);
    SendServerMessage(playerid, "[PAYCHECK] Gaji sebesar "GREEN"%s "WHITE"telah ditransfer ke rekening bank kamu (Saldo: "GREEN"%s"WHITE").", FormatNumber(totalGain), FormatNumber(PlayerData[playerid][pBankMoney]));
    KPay_Refresh(playerid);
    return 1;
}

// ========================= UNIFIED CLICK HANDLER & HOOKS =========================

forward KajurBankSpbu_OnClickTD(playerid, Text:clickedid);
public KajurBankSpbu_OnClickTD(playerid, Text:clickedid)
{
    // --- #5 ATM / BANK ---
    if (gKBank_Open[playerid]) {
        if (Dialog_Opened(playerid)) return 1;
        if (clickedid == Text:INVALID_TEXT_DRAW) {
            if (GetTickCount() - gKBank_OpenTick[playerid] < 350) return 1;
            KajurBank_Close(playerid, false);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKBank_BtnClose) {
            KajurBank_Close(playerid, true);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        static const quickAmts[4] = { 500, 1000, 5000, 10000 };
        for (new q = 0; q < 4; q++) {
            if (clickedid == gKBank_BtnQuick[q]) {
                KBank_DoWithdraw(playerid, quickAmts[q]);
                return 1;
            }
        }
        if (clickedid == gKBank_BtnAct[0]) {
            Dialog_Show(playerid, KBankCustomWd, DIALOG_STYLE_INPUT, "Green Line Bank - Tarik Tunai",
                sprintf(WHITE"Saldo Bank: "GREEN"%s\n"WHITE"Masukkan nominal tarik tunai ($1 - $20,000):", FormatNumber(PlayerData[playerid][pBankMoney])), "Tarik", "Batal");
            return 1;
        }
        if (clickedid == gKBank_BtnAct[1]) {
            if (!gKBank_IsBank[playerid]) {
                ShowKajurToast(playerid, TOAST_WARNING, "SETOR TUNAI", "Setor tunai hanya bisa dilakukan di Teller Bank!", 3500);
                return 1;
            }
            Dialog_Show(playerid, KBankCustomDep, DIALOG_STYLE_INPUT, "Green Line Bank - Setor Tunai",
                sprintf(WHITE"Uang Tunai: "GREEN"%s\n"WHITE"Masukkan nominal setor tunai ($1 - $100,000):", FormatNumber(GetMoney(playerid))), "Setor", "Batal");
            return 1;
        }
        if (clickedid == gKBank_BtnAct[2]) {
            Dialog_Show(playerid, KBankTransfer, DIALOG_STYLE_INPUT, "Green Line Bank - Transfer Cepat",
                sprintf(WHITE"Saldo Bank: "GREEN"%s\n"WHITE"Masukkan tujuan dan jumlah transfer:\n"YELLOW"Format: [ID/Nama Player] [Jumlah]", FormatNumber(PlayerData[playerid][pBankMoney])), "Kirim", "Batal");
            return 1;
        }
        if (clickedid == gKBank_BtnAct[3]) {
            KajurBank_Close(playerid, false);
            KajurPay_Open(playerid);
            return 1;
        }
        return 1;
    }

    // --- #6 SPBU FUEL DISPENSER ---
    if (gKFuel_Open[playerid]) {
        if (clickedid == Text:INVALID_TEXT_DRAW) {
            if (GetTickCount() - gKFuel_OpenTick[playerid] < 350) return 1;
            KajurFuel_Close(playerid, false);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKFuel_BtnClose) {
            KajurFuel_Close(playerid, true);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKFuel_BtnPreset[0]) { KFuel_DoFill(playerid, 25.0); return 1; }
        if (clickedid == gKFuel_BtnPreset[1]) { KFuel_DoFill(playerid, 50.0); return 1; }
        if (clickedid == gKFuel_BtnPreset[2]) { KFuel_DoFill(playerid, 100.0); return 1; }
        return 1;
    }

    // --- #10 SLIP GAJI / PAYCHECK ---
    if (gKPay_Open[playerid]) {
        if (clickedid == Text:INVALID_TEXT_DRAW) {
            if (GetTickCount() - gKPay_OpenTick[playerid] < 350) return 1;
            KajurPay_Close(playerid, false);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKPay_BtnClose) {
            KajurPay_Close(playerid, true);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKPay_BtnClaim) {
            KPay_ExecuteClaim(playerid);
            return 1;
        }
        if (clickedid == gKPay_BtnLog) {
            KajurPay_Close(playerid, true);
            ShowPlayerSalary(playerid);
            return 1;
        }
        return 1;
    }

    return 0;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KBank_CreateGlobal();
    KFuel_CreateGlobal();
    KPay_CreateGlobal();
    print("[Green Line Module] Banking ATM, SPBU Fuel Dispenser & Paycheck Receipt UIs loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKBank_Open[playerid] = false;
    gKBank_PTD_Title[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKBank_PTD_CardNum[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKBank_PTD_CardBal[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKBank_PTD_CardOwn[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKBank_PTD_Cash[playerid] = PlayerText:INVALID_TEXT_DRAW;

    gKFuel_Open[playerid] = false;
    gKFuel_PumpID[playerid] = -1;
    gKFuel_PTD_Veh3D[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKFuel_PTD_Info[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKFuel_PTD_BarFill[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKFuel_PTD_Pct[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKFuel_PTD_Price[playerid] = PlayerText:INVALID_TEXT_DRAW;

    gKPay_Open[playerid] = false;
    gKPay_PTD_Sub[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPay_PTD_Lines[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPay_PTD_Vals[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPay_PTD_Total[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPay_PTD_Status[playerid] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKBank_Open[playerid]) KajurBank_Close(playerid, false);
    if (gKFuel_Open[playerid]) KajurFuel_Close(playerid, false);
    if (gKPay_Open[playerid])  KajurPay_Close(playerid, false);
    return 1;
}

CMD:slipgaji(playerid, params[])
    return KajurPay_Open(playerid);

CMD:gaji(playerid, params[])
    return KajurPay_Open(playerid);

CMD:bank(playerid, params[])
{
    if (!IsPlayerInBank(playerid))
        return SendErrorMessage(playerid, "Kamu tidak sedang berada di dalam Bank.");
    return KajurBank_Open(playerid, true);
}
