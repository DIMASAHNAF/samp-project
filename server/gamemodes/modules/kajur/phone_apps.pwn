/*==============================================================================
    Kajur Roleplay - Kajur OS v2.0 In-Phone TextDraw App Suite & iOS Pop-Out
    Developer: hotwill
    Module: modules/kajur/phone_apps.pwn (companion to smartphone_ui.pwn)

    In-Phone TextDraw Apps (rendered live inside Kajur iPhone OLED 504..604, 175..402):
      1. m-Banking       (Virtual Debit Card, live balances, Transfer, Tagihan POS, Mutasi)
      2. Iklan / Ads     (Live City Ads feed synced with /ad, tap ad to WA/Call, +Pasang Iklan)
      3. Menu / Settings (iOS toggle rows: Airplane, Modern Toast, Ring/Pop-Out, HUD, Toys)
      4. Telepon / Call  (Quick Dialer + Authentic Incoming/Active Call UI with live timer)
      5. Kontak          (Synced with ContactData/MySQL, tap to WA/Call/Delete, +Add Contact)
      6. WhatsApp        (Authentic Dark Emerald UI: Chats List + Unread Badges + Chat Room
                          with right-green outgoing bubbles + 'vv', left-slate incoming bubbles,
                          clickable ShareLoc GPS bubbles, MySQL persistence & live delivery)
      7. Twitter / X     (Authentic Dark X UI: FOR YOU / PROFIL tabs, Tweet cards, 1-click Like
                          toggle, Replies thread dialog, +Post Tweet, MySQL persistence)

    iOS Pop-Out Mini-Phone Notification Banner:
      - Slides up from bottom-right screen edge as the top-half peek of the Kajur iPhone
        with Dynamic Island + Lock-Screen Notification Card for WhatsApp, Incoming Call,
        and Twitter notifications while the phone is closed!
      - 100% Lazy PTD allocation/destruction -> ZERO idle PlayerTextDraws!
==============================================================================*/

#if defined _KAJUR_PHONE_APPS_INC
    #endinput
#endif
#define _KAJUR_PHONE_APPS_INC

#define KPA_MAX_PTD         48
#define KPOP_MAX_PTD        18
#define KPA_MAX_ADS         16

#define KPOP_APP_WA         0
#define KPOP_APP_CALL       1
#define KPOP_APP_TWITTER    2

// ========================= PER-PLAYER LAZY APP PTD POOL =========================

static PlayerText:gKPA_TD[MAX_PLAYERS][KPA_MAX_PTD];
static gKPA_Count[MAX_PLAYERS] = {0, ...};

static PlayerText:gKPA_BtnBack[MAX_PLAYERS];
static PlayerText:gKPA_BtnHeadAct[MAX_PLAYERS];
static PlayerText:gKPA_BtnRow[MAX_PLAYERS][5];
static PlayerText:gKPA_BtnFoot[MAX_PLAYERS][5];
static PlayerText:gKPA_BtnTab[MAX_PLAYERS][2];
static PlayerText:gKPA_CallTimerTD[MAX_PLAYERS];

// Per-player app navigation state
static gKPA_Page[MAX_PLAYERS] = {0, ...};
static gKPA_Selected[MAX_PLAYERS] = {0, ...};
static gKPA_WAPeerNum[MAX_PLAYERS] = {0, ...};
static gKPA_WAPeerName[MAX_PLAYERS][32];
static gKPA_WAListPeer[MAX_PLAYERS][4];
static gKPA_WAListName[MAX_PLAYERS][4][32];
static Float:gKPA_WALocPos[MAX_PLAYERS][4][3];
static bool:gKPA_WALocValid[MAX_PLAYERS][4];

static gKPA_TwitTab[MAX_PLAYERS] = {0, ...}; // 0 = For You, 1 = Profil
static gKPA_TwitRowID[MAX_PLAYERS][3];
static gKPA_TwitLastPost[MAX_PLAYERS] = {0, ...};
static gKPA_ActiveReplyTweet[MAX_PLAYERS] = {0, ...};

static gKPA_ContactSlot[MAX_PLAYERS][4];
static gKPA_ActiveContactSlot[MAX_PLAYERS] = {-1, ...};
static gKPA_NewContactName[MAX_PLAYERS][32];

static gKPA_AdSlot[MAX_PLAYERS][4];
static gKPA_ActiveAdIdx[MAX_PLAYERS] = {-1, ...};

static gKPA_TransferTick[MAX_PLAYERS] = {0, ...};
static gKPA_AdTick[MAX_PLAYERS] = {0, ...};
static gKPA_MsgTick[MAX_PLAYERS] = {0, ...};
static gKPA_ReplyTick[MAX_PLAYERS] = {0, ...};

// ========================= LIVE IN-MEMORY CITY ADS RING BUFFER =========================

enum eKPhoneAd {
    bool:kAdUsed,
    kAdPhone,
    kAdPoster[32],
    kAdText[128],
    kAdTime[8]
};
static gKPA_Ads[KPA_MAX_ADS][eKPhoneAd];
static gKPA_AdsCount = 0;

// ========================= iOS POP-OUT MINI-PHONE NOTIFICATION POOL =========================

static PlayerText:gKPop_TD[MAX_PLAYERS][KPOP_MAX_PTD];
static gKPop_Count[MAX_PLAYERS] = {0, ...};
static bool:gKPop_Active[MAX_PLAYERS] = {false, ...};
static bool:gKPop_IsCall[MAX_PLAYERS] = {false, ...};
static gKPop_ExpireTick[MAX_PLAYERS] = {0, ...};
static gKPA_TickTimer = -1;

// ========================= SAFE TEXTDRAW SANITIZER =========================

static KPA_SanitizeTD(const src[], dest[], maxLen)
{
    new j = 0, len = strlen(src);
    for (new i = 0; i < len && j < maxLen - 1; i++) {
        new ch = src[i];
        // Skip embedded {RRGGBB} color codes
        if (ch == '{' && i + 7 < len && src[i + 7] == '}') {
            i += 7;
            continue;
        }
        if (ch == '~' || ch == '|' || ch == '%' || ch == '\r' || ch == '\n' || ch == '\t') {
            ch = ' ';
        } else if (ch < 32 || ch > 126) {
            ch = ' ';
        }
        dest[j++] = ch;
    }
    dest[j] = EOS;
    if (j == 0) format(dest, maxLen, "-");
    return j;
}

static KPA_TruncateTD(const src[], dest[], maxLen, maxChars)
{
    new tmp[160];
    KPA_SanitizeTD(src, tmp, sizeof(tmp));
    if (strlen(tmp) > maxChars && maxChars > 3) {
        tmp[maxChars - 3] = '.';
        tmp[maxChars - 2] = '.';
        tmp[maxChars - 1] = '.';
        tmp[maxChars] = EOS;
    }
    format(dest, maxLen, "%s", tmp);
    return 1;
}

static KPA_ResolvePhoneLabel(playerid, number, dest[], maxLen, const fallbackName[] = "")
{
    if (number <= 0) {
        format(dest, maxLen, "Tanpa Nomor");
        return 0;
    }
    // 1. Saved contact name (highest priority)
    for (new i = 0; i < MAX_CONTACTS; i++) {
        if (ContactData[playerid][i][contactExists] && ContactData[playerid][i][contactNumber] == number) {
            KPA_SanitizeTD(ContactData[playerid][i][contactName], dest, maxLen);
            return 1;
        }
    }
    // 2. Online owner character name
    new owner = GetNumberOwner(number);
    if (owner != INVALID_PLAYER_ID && IsPlayerConnected(owner)) {
        KPA_SanitizeTD(ReturnName(owner, 0), dest, maxLen);
        return 1;
    }
    // 3. Fallback saved DB sender_name
    if (!isnull(fallbackName)) {
        KPA_SanitizeTD(fallbackName, dest, maxLen);
        return 1;
    }
    format(dest, maxLen, "#%d", number);
    return 1;
}

static KPA_GetInitials(const name[], dest[], maxLen)
{
    new c1 = '?', c2 = 0;
    new len = strlen(name);
    for (new i = 0; i < len; i++) {
        if ((name[i] >= 'A' && name[i] <= 'Z') || (name[i] >= 'a' && name[i] <= 'z') || (name[i] >= '0' && name[i] <= '9')) {
            c1 = name[i];
            if (c1 >= 'a' && c1 <= 'z') c1 -= 32;
            for (new k = i + 1; k < len; k++) {
                if ((name[k] == ' ' || name[k] == '_') && k + 1 < len) {
                    new ch = name[k + 1];
                    if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')) {
                        c2 = (ch >= 'a' && ch <= 'z') ? (ch - 32) : ch;
                        break;
                    }
                }
            }
            break;
        }
    }
    if (c2) format(dest, maxLen, "%c%c", c1, c2);
    else format(dest, maxLen, "%c", c1);
    return 1;
}

// ========================= POOL BUILDER HELPERS =========================

static PlayerText:KPA_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:selectable = false)
{
    if (gKPA_Count[playerid] >= KPA_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, tex);
    PlayerTextDrawFont(playerid, td, 4);
    PlayerTextDrawTextSize(playerid, td, w, h);
    PlayerTextDrawAlignment(playerid, td, 1);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 255);
    PlayerTextDrawSetProportional(playerid, td, 1);
    PlayerTextDrawSetSelectable(playerid, td, selectable ? 1 : 0);
    gKPA_TD[playerid][gKPA_Count[playerid]++] = td;
    return td;
}

static PlayerText:KPA_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col, Float:wrapX = 0.0)
{
    if (gKPA_Count[playerid] >= KPA_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    if (wrapX > 0.0 && align == 1) {
        PlayerTextDrawTextSize(playerid, td, wrapX, 0.0);
    }
    gKPA_TD[playerid][gKPA_Count[playerid]++] = td;
    return td;
}

static KPA_ShowAll(playerid)
{
    for (new i = 0; i < gKPA_Count[playerid]; i++) {
        if (gKPA_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawShow(playerid, gKPA_TD[playerid][i]);
        }
    }
    return 1;
}

static KPA_Destroy(playerid)
{
    for (new i = 0; i < gKPA_Count[playerid]; i++) {
        if (gKPA_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKPA_TD[playerid][i]);
            gKPA_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKPA_Count[playerid] = 0;
    gKPA_BtnBack[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPA_BtnHeadAct[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPA_CallTimerTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new r = 0; r < 5; r++) {
        gKPA_BtnRow[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
        gKPA_BtnFoot[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
    }
    gKPA_BtnTab[playerid][0] = PlayerText:INVALID_TEXT_DRAW;
    gKPA_BtnTab[playerid][1] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

static KPA_BuildHeader(playerid, colBg, const title[], const rightAct[] = "", colRight = 0x22E617FF)
{
    // Full app OLED backdrop (x=503.5..605.0, y=175.0..402.5)
    KPA_AddSprite(playerid, 503.5, 175.0, 101.5, 227.5, "LD_SPAC:white", 0x07120BFF);
    // Colored top App Bar
    KPA_AddSprite(playerid, 503.5, 175.0, 101.5, 18.5, "LD_SPAC:white", colBg);
    // Left Clickable '<' Back Button
    gKPA_BtnBack[playerid] = KPA_AddSprite(playerid, 505.5, 177.2, 14.0, 14.0, "LD_SPAC:white", 0xFFFFFF22, true);
    KPA_AddText(playerid, 512.5, 179.0, "<", 2, 0.16, 0.85, 2, 0xFFFFFFFF);
    // Centered App Title
    KPA_AddText(playerid, 554.2, 179.6, title, 2, 0.135, 0.72, 2, 0xFFFFFFFF);
    // Optional Top-Right Action Pill
    if (!isnull(rightAct)) {
        gKPA_BtnHeadAct[playerid] = KPA_AddSprite(playerid, 581.5, 177.5, 21.5, 13.5, "LD_SPAC:white", colRight, true);
        KPA_AddText(playerid, 592.2, 180.5, rightAct, 2, 0.095, 0.52, 2, 0xFFFFFFFF);
    }
    return 1;
}

// ========================= iOS POP-OUT MINI-PHONE NOTIFICATION BANNER =========================

static PlayerText:KPop_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (gKPop_Count[playerid] >= KPOP_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, tex);
    PlayerTextDrawFont(playerid, td, 4);
    PlayerTextDrawTextSize(playerid, td, w, h);
    PlayerTextDrawAlignment(playerid, td, 1);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 255);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKPop_TD[playerid][gKPop_Count[playerid]++] = td;
    return td;
}

static PlayerText:KPop_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col, Float:wrapX = 0.0)
{
    if (gKPop_Count[playerid] >= KPOP_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    if (wrapX > 0.0 && align == 1) {
        PlayerTextDrawTextSize(playerid, td, wrapX, 0.0);
    }
    gKPop_TD[playerid][gKPop_Count[playerid]++] = td;
    return td;
}

forward KajurPhonePop_Hide(playerid);
public KajurPhonePop_Hide(playerid)
{
    if (!gKPop_Active[playerid] && gKPop_Count[playerid] == 0)
        return 0;

    for (new i = 0; i < gKPop_Count[playerid]; i++) {
        if (gKPop_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKPop_TD[playerid][i]);
            gKPop_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKPop_Count[playerid] = 0;
    gKPop_Active[playerid] = false;
    gKPop_IsCall[playerid] = false;
    gKPop_ExpireTick[playerid] = 0;
    return 1;
}

forward KajurPhone_PopOut(playerid, appType, const sender[], const preview[]);
public KajurPhone_PopOut(playerid, appType, const sender[], const preview[])
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid))
        return 0;
    // Do not overlap full open iPhone or respect Airplane/Silent mode (except Calls override silent visually if phone is ON)
    if (gKPhone_Open[playerid] || PlayerData[playerid][pPhoneOff])
        return 0;
    if (gKPhone_Silent[playerid] && appType != KPOP_APP_CALL)
        return 0;
    if (g_KajurInvOpen[playerid] || g_KajurRadialOpen[playerid] || g_KajurTabletOpen[playerid])
        return 0;

    KajurPhonePop_Hide(playerid);

    // Top-Half Mini iPhone Sliding Up from Bottom-Right Edge (x=495..613, y=354..446)
    new const colBezel  = 0x12261AFF;
    new const colScreen = 0x07120BF2;
    new const colNotch  = 0x07120BFF;

    // 1. Rounded Top Cobalt-Titanium Bezel
    KPop_AddSprite(playerid, 495.5, 354.0,  34.0,  36.0, "LD_BEAT:chit",  colBezel);
    KPop_AddSprite(playerid, 578.5, 354.0,  34.0,  36.0, "LD_BEAT:chit",  colBezel);
    KPop_AddSprite(playerid, 513.0, 359.5,  82.0,  88.0, "LD_SPAC:white", colBezel);
    KPop_AddSprite(playerid, 501.0, 371.0, 106.0,  76.0, "LD_SPAC:white", colBezel);

    // 2. Inner Rounded Midnight-Navy OLED Top Glass
    KPop_AddSprite(playerid, 498.5, 357.0,  28.0,  30.0, "LD_BEAT:chit",  colScreen);
    KPop_AddSprite(playerid, 581.5, 357.0,  28.0,  30.0, "LD_BEAT:chit",  colScreen);
    KPop_AddSprite(playerid, 513.0, 362.0,  82.0,  85.0, "LD_SPAC:white", colScreen);
    KPop_AddSprite(playerid, 503.5, 371.5, 101.0,  76.0, "LD_SPAC:white", colScreen);

    // 3. Top Dynamic Island Pill + Mini Live Clock
    KPop_AddSprite(playerid, 539.0, 366.5,  30.0,   6.0, "LD_SPAC:white", colNotch);

    new h, m, s;
    gettime(h, m, s);
    KPop_AddText(playerid, 518.0, 366.0, sprintf("%02d:%02d", h, m), 1, 0.12, 0.62, 2, 0xDCFCE7FF);

    // 4. App Accent Colors, Badges & Hints
    new colAccent = 0x25D366FF;
    new badgeTxt[8], headerLine[44], bodyLine[80], hintTxt[40];
    new safeSender[24], safePrev[60];
    KPA_TruncateTD(sender, safeSender, sizeof(safeSender), 18);
    KPA_TruncateTD(preview, safePrev, sizeof(safePrev), 48);

    if (appType == KPOP_APP_WA) {
        colAccent = 0x25D366FF;
        format(badgeTxt, sizeof(badgeTxt), "WA");
        format(headerLine, sizeof(headerLine), "WHATSAPP - %s", safeSender);
        format(bodyLine, sizeof(bodyLine), "%s", safePrev);
        format(hintTxt, sizeof(hintTxt), "Buka /wa untuk membalas");
        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    } else if (appType == KPOP_APP_CALL) {
        colAccent = 0x16A34AFF;
        format(badgeTxt, sizeof(badgeTxt), "TELP");
        format(headerLine, sizeof(headerLine), "PANGGILAN MASUK");
        format(bodyLine, sizeof(bodyLine), "%s (%s)", safeSender, safePrev);
        format(hintTxt, sizeof(hintTxt), "/answer terima - /h tolak");
    } else {
        colAccent = 0x1DA1F2FF;
        format(badgeTxt, sizeof(badgeTxt), "X");
        format(headerLine, sizeof(headerLine), "TWITTER - @%s", safeSender);
        format(bodyLine, sizeof(bodyLine), "%s", safePrev);
        format(hintTxt, sizeof(hintTxt), "Buka /twitter untuk lihat");
        PlayerPlaySound(playerid, 1138, 0.0, 0.0, 0.0);
    }

    // 5. Lock-Screen iOS Glass Notification Card inside Pop-Out Phone (y=380..441)
    KPop_AddSprite(playerid, 506.0, 380.0,  96.0,  61.0, "LD_SPAC:white", 0x0E2B19EE);
    KPop_AddSprite(playerid, 506.0, 380.0,   2.8,  61.0, "LD_SPAC:white", colAccent);
    // Mini App Icon Square
    KPop_AddSprite(playerid, 511.0, 384.0,  15.5,  13.5, "LD_SPAC:white", colAccent);
    KPop_AddText(playerid, 518.8, 386.6, badgeTxt, 2, 0.095, 0.56, 2, 0xFFFFFFFF);
    // Header + Wrapped Preview + Quick Action Hint
    KPop_AddText(playerid, 529.0, 386.2, headerLine, 1, 0.115, 0.62, 1, 0xF8FAFCFF, 600.0);
    KPop_AddText(playerid, 511.0, 401.0, bodyLine,   1, 0.112, 0.60, 1, 0xDCFCE7FF, 599.5);
    KPop_AddText(playerid, 554.0, 429.5, hintTxt,    1, 0.105, 0.54, 2, 0x8EFF78FF);

    for (new i = 0; i < gKPop_Count[playerid]; i++) {
        if (gKPop_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawShow(playerid, gKPop_TD[playerid][i]);
        }
    }

    gKPop_Active[playerid] = true;
    gKPop_IsCall[playerid] = (appType == KPOP_APP_CALL);
    gKPop_ExpireTick[playerid] = (appType == KPOP_APP_CALL) ? (GetTickCount() + 30000) : (GetTickCount() + 5500);
    return 1;
}

// ========================= LIVE ADS RING BUFFER API =========================

forward KajurPhone_AddAdFeed(phoneNum, const poster[], const adText[]);
public KajurPhone_AddAdFeed(phoneNum, const poster[], const adText[])
{
    // Shift newest ad to index 0
    for (new i = KPA_MAX_ADS - 1; i > 0; i--) {
        gKPA_Ads[i] = gKPA_Ads[i - 1];
    }
    new h, m, s;
    gettime(h, m, s);
    gKPA_Ads[0][kAdUsed] = true;
    gKPA_Ads[0][kAdPhone] = phoneNum;
    format(gKPA_Ads[0][kAdPoster], 32, "%s", poster);
    format(gKPA_Ads[0][kAdText], 128, "%s", adText);
    format(gKPA_Ads[0][kAdTime], 8, "%02d:%02d", h, m);
    if (gKPA_AdsCount < KPA_MAX_ADS) gKPA_AdsCount++;

    // Live refresh anyone currently looking at Iklan screen inside HP
    foreach (new p : Player) {
        if (gKPhone_Open[p] && gKPhone_Screen[p] == KPHONE_SCR_ADS && !Dialog_Opened(p)) {
            CallLocalFunction("KajurPhoneApp_Refresh", "d", p);
        }
    }
    return 1;
}

// ========================= RENDERER 1: m-BANKING =========================

static KPA_RenderBank(playerid)
{
    KPA_Destroy(playerid);
    KPA_BuildHeader(playerid, 0x16B81AFF, "M-BANKING");

    // Virtual Kajur Debit Card (y=197..252)
    KPA_AddSprite(playerid, 507.0, 197.0, 94.5, 55.0, "LD_SPAC:white", 0x15803DEE);
    KPA_AddSprite(playerid, 507.0, 197.0, 94.5,  2.0, "LD_SPAC:white", 0x52FF2EFF);
    KPA_AddSprite(playerid, 512.0, 211.0,  9.5,  6.5, "LD_SPAC:white", 0xFBBF24FF); // Gold EMV Chip
    KPA_AddText(playerid, 512.0, 201.0, "GREEN LINE BANK", 2, 0.115, 0.58, 1, 0xE6FFE0FF);
    KPA_AddText(playerid, 597.0, 201.0, "DEBIT",      2, 0.105, 0.54, 3, 0x8EFF78FF);

    new balStr[32], rekStr[48];
    format(balStr, sizeof(balStr), "%s", FormatNumber(PlayerData[playerid][pBankMoney]));
    KPA_AddText(playerid, 512.0, 220.5, balStr, 1, 0.215, 1.05, 1, 0xFFFFFFFF);
    format(rekStr, sizeof(rekStr), "REK #%d  -  CASH %s", PlayerData[playerid][pRekening], FormatNumber(GetMoney(playerid)));
    KPA_AddText(playerid, 512.0, 240.0, rekStr, 1, 0.102, 0.55, 1, 0xC2FFB5FF);

    // 4 Clickable Action Rows (y=258..372)
    static const bTitles[4][24] = {
        "TRANSFER BANK",
        "BAYAR TAGIHAN POS",
        "MUTASI TRANSAKSI",
        "GPS BANK PUSAT"
    };
    static const bSubs[4][32] = {
        "Kirim saldo ke rekening warga",
        "Cek & lunasi tagihan aktif",
        "Riwayat pembayaran terbaru",
        "Rute ke Bank of Los Santos"
    };
    static const bAccents[4] = { 0x22E617FF, 0x10B981FF, 0x39FF14FF, 0xF59E0BFF };

    for (new r = 0; r < 4; r++) {
        new Float:ry = 258.0 + (float(r) * 29.0);
        gKPA_BtnRow[playerid][r] = KPA_AddSprite(playerid, 507.0, ry, 94.5, 25.0, "LD_SPAC:white", 0x0E2B19E8, true);
        KPA_AddSprite(playerid, 507.0, ry, 2.5, 25.0, "LD_SPAC:white", bAccents[r]);
        KPA_AddText(playerid, 513.0, ry + 3.0,  bTitles[r], 2, 0.112, 0.58, 1, 0xF8FAFCFF);
        KPA_AddText(playerid, 513.0, ry + 13.5, bSubs[r],   1, 0.102, 0.54, 1, 0x86B896FF);
    }

    KPA_AddText(playerid, 554.2, 383.0, "GL MOBILE BANKING - AMAN", 2, 0.088, 0.44, 2, 0x4D7C5EFF);
    KPA_ShowAll(playerid);
    return 1;
}

// ========================= RENDERER 2: IKLAN / KAJUR ADS =========================

static KPA_RenderAds(playerid)
{
    KPA_Destroy(playerid);
    KPA_BuildHeader(playerid, 0x15803DFF, "IKLAN KOTA", "+AD", 0x22E617FF);

    new totalPages = (gKPA_AdsCount > 0) ? ((gKPA_AdsCount + 3) / 4) : 1;
    if (gKPA_Page[playerid] >= totalPages) gKPA_Page[playerid] = totalPages - 1;
    if (gKPA_Page[playerid] < 0) gKPA_Page[playerid] = 0;

    new startIdx = gKPA_Page[playerid] * 4;
    for (new r = 0; r < 4; r++) gKPA_AdSlot[playerid][r] = -1;

    if (gKPA_AdsCount == 0) {
        KPA_AddText(playerid, 554.2, 265.0, "Belum ada iklan aktif", 1, 0.13, 0.70, 2, 0x86B896FF);
        KPA_AddText(playerid, 554.2, 282.0, "Klik + PASANG IKLAN di bawah", 1, 0.11, 0.58, 2, 0x8EFF78FF);
    } else {
        for (new r = 0; r < 4; r++) {
            new idx = startIdx + r;
            if (idx >= gKPA_AdsCount || !gKPA_Ads[idx][kAdUsed]) break;

            gKPA_AdSlot[playerid][r] = idx;
            new Float:ry = 197.0 + (float(r) * 42.0);
            gKPA_BtnRow[playerid][r] = KPA_AddSprite(playerid, 506.5, ry, 95.5, 38.5, "LD_SPAC:white", 0x0E2B19EC, true);
            KPA_AddSprite(playerid, 506.5, ry, 2.2, 38.5, "LD_SPAC:white", 0x52FF2EFF);

            new safePoster[20], safeBody[54], hdr[40];
            KPA_TruncateTD(gKPA_Ads[idx][kAdPoster], safePoster, sizeof(safePoster), 14);
            KPA_TruncateTD(gKPA_Ads[idx][kAdText], safeBody, sizeof(safeBody), 48);
            format(hdr, sizeof(hdr), "%s (#%d)", safePoster, gKPA_Ads[idx][kAdPhone]);

            KPA_AddText(playerid, 511.5, ry + 2.5,  hdr, 1, 0.112, 0.58, 1, 0x8EFF78FF);
            KPA_AddText(playerid, 599.5, ry + 2.5,  gKPA_Ads[idx][kAdTime], 1, 0.100, 0.52, 3, 0x4D7C5EFF);
            KPA_AddText(playerid, 511.5, ry + 13.5, safeBody, 1, 0.108, 0.56, 1, 0xF1F5F9FF, 599.0);
        }
    }

    // Bottom Dock: < | + PASANG IKLAN ($50) | >
    gKPA_BtnFoot[playerid][0] = KPA_AddSprite(playerid, 506.5, 372.0, 15.0, 22.0, "LD_SPAC:white", 0x12261AFF, true);
    KPA_AddText(playerid, 514.0, 377.5, "<", 2, 0.14, 0.72, 2, 0xDCFCE7FF);

    gKPA_BtnFoot[playerid][1] = KPA_AddSprite(playerid, 523.5, 372.0, 61.5, 22.0, "LD_SPAC:white", 0x16B81AFF, true);
    KPA_AddText(playerid, 554.2, 378.2, "+ PASANG ($50)", 2, 0.102, 0.56, 2, 0xFFFFFFFF);

    gKPA_BtnFoot[playerid][2] = KPA_AddSprite(playerid, 587.0, 372.0, 15.0, 22.0, "LD_SPAC:white", 0x12261AFF, true);
    KPA_AddText(playerid, 594.5, 377.5, ">", 2, 0.14, 0.72, 2, 0xDCFCE7FF);

    KPA_ShowAll(playerid);
    return 1;
}

// ========================= RENDERER 3: MENU / SETTINGS =========================

static KPA_RenderMenu(playerid)
{
    KPA_Destroy(playerid);
    KPA_BuildHeader(playerid, 0x12261AFF, "PENGATURAN");

    static const mLabels[5][22] = {
        "Mode Pesawat",
        "Notifikasi Toast",
        "Pop-Out & Dering",
        "Ubah Mode HUD",
        "Aksesoris (Toys)"
    };

    for (new r = 0; r < 5; r++) {
        new Float:ry = 198.0 + (float(r) * 32.5);
        gKPA_BtnRow[playerid][r] = KPA_AddSprite(playerid, 506.5, ry, 95.5, 28.0, "LD_SPAC:white", 0x0E2B19EC, true);
        KPA_AddText(playerid, 511.5, ry + 8.5, mLabels[r], 1, 0.122, 0.66, 1, 0xF1F5F9FF);

        new badgeTxt[10], badgeCol;
        switch (r) {
            case 0: {
                format(badgeTxt, sizeof(badgeTxt), PlayerData[playerid][pPhoneOff] ? "ON" : "OFF");
                badgeCol = PlayerData[playerid][pPhoneOff] ? 0xDC2626FF : 0x16A34AFF;
            }
            case 1: {
                format(badgeTxt, sizeof(badgeTxt), "UBAH");
                badgeCol = 0x16B81AFF;
            }
            case 2: {
                format(badgeTxt, sizeof(badgeTxt), gKPhone_Silent[playerid] ? "SENYAP" : "AKTIF");
                badgeCol = gKPhone_Silent[playerid] ? 0xD97706FF : 0x16A34AFF;
            }
            case 3: {
                format(badgeTxt, sizeof(badgeTxt), "GANTI");
                badgeCol = 0x22E617FF;
            }
            default: {
                format(badgeTxt, sizeof(badgeTxt), "BUKA");
                badgeCol = 0x16B81AFF;
            }
        }
        KPA_AddSprite(playerid, 571.0, ry + 6.5, 27.5, 15.0, "LD_SPAC:white", badgeCol);
        KPA_AddText(playerid, 584.7, ry + 9.2, badgeTxt, 2, 0.095, 0.52, 2, 0xFFFFFFFF);
    }

    // Bottom SIM & OS Info Card (y=364..398)
    KPA_AddSprite(playerid, 506.5, 364.0, 95.5, 34.0, "LD_SPAC:white", 0x07120BE8);
    KPA_AddText(playerid, 554.2, 369.0, sprintf("SIM #%d  -  PULSA %d", PlayerData[playerid][pPhone], Inventory_Count(playerid, "PhoneCredits")), 1, 0.115, 0.62, 2, 0x8EFF78FF);
    KPA_AddText(playerid, 554.2, 383.0, "GREEN LINE OS v2.0 - SMARTPHONE", 2, 0.088, 0.45, 2, 0x4D7C5EFF);

    KPA_ShowAll(playerid);
    return 1;
}

// ========================= RENDERER 4: PHONE CALL & DIALER =========================

static KPA_RenderCall(playerid)
{
    KPA_Destroy(playerid);

    new peer = PlayerData[playerid][pCallLine];
    if (peer == INVALID_PLAYER_ID || !IsPlayerConnected(peer)) {
        // --- MODE A: IDLE DIALER & QUICK CALLS ---
        KPA_BuildHeader(playerid, 0x14532DFF, "TELEPON");

        KPA_AddSprite(playerid, 506.5, 197.0, 95.5, 25.0, "LD_SPAC:white", 0x0B1E22EE);
        KPA_AddText(playerid, 554.2, 203.0, sprintf("NOMOR ANDA: #%d", PlayerData[playerid][pPhone]), 2, 0.115, 0.62, 2, 0x86EFACFF);

        static const cTitles[4][24] = {
            "911 - POLISI (SAPD)",
            "911 - MEDIS (SAFD)",
            "1222 - PANGGIL TAXI",
            "BUKA BUKU KONTAK"
        };
        static const cSubs[4][32] = {
            "Darurat kepolisian cepat",
            "Darurat medis & ambulans",
            "Pesan layanan taxi kota",
            "Pilih nomor tersimpan"
        };
        static const cAcc[4] = { 0x39FF14FF, 0xEF4444FF, 0xF59E0BFF, 0x39FF14FF };

        for (new r = 0; r < 4; r++) {
            new Float:ry = 228.0 + (float(r) * 33.5);
            gKPA_BtnRow[playerid][r] = KPA_AddSprite(playerid, 506.5, ry, 95.5, 29.5, "LD_SPAC:white", 0x0E2B19EC, true);
            KPA_AddSprite(playerid, 506.5, ry, 2.5, 29.5, "LD_SPAC:white", cAcc[r]);
            KPA_AddText(playerid, 513.0, ry + 4.0,  cTitles[r], 2, 0.112, 0.58, 1, 0xF8FAFCFF);
            KPA_AddText(playerid, 513.0, ry + 15.5, cSubs[r],   1, 0.102, 0.54, 1, 0x86B896FF);
        }

        // Big Green Dial Number Button
        gKPA_BtnFoot[playerid][0] = KPA_AddSprite(playerid, 506.5, 368.0, 95.5, 27.0, "LD_SPAC:white", 0x16A34AFF, true);
        KPA_AddText(playerid, 554.2, 376.0, "PANGGIL NOMOR", 2, 0.135, 0.72, 2, 0xFFFFFFFF);
    } else {
        // --- MODE B: AUTHENTIC RINGING / ACTIVE iOS CALL SCREEN ---
        KPA_BuildHeader(playerid, 0x0B2219FF, "PANGGILAN");

        // Deep gradient call stage
        KPA_AddSprite(playerid, 504.0, 194.0, 100.5, 208.0, "LD_SPAC:white", 0x07120BFF);

        new peerLabel[32], peerInits[4];
        KPA_ResolvePhoneLabel(playerid, PlayerData[peer][pPhone], peerLabel, sizeof(peerLabel), ReturnName(peer, 0));
        KPA_GetInitials(peerLabel, peerInits, sizeof(peerInits));

        // Large Circular Caller Avatar Medallion
        KPA_AddSprite(playerid, 533.0, 206.0, 42.0, 44.0, "LD_BEAT:chit", 0x16B81AFF);
        KPA_AddSprite(playerid, 536.5, 209.5, 35.0, 37.0, "LD_BEAT:chit", 0x22E617FF);
        KPA_AddText(playerid, 554.0, 219.0, peerInits, 2, 0.34, 1.55, 2, 0xFFFFFFFF);

        // Caller Name & Number
        KPA_AddText(playerid, 554.2, 258.0, peerLabel, 1, 0.175, 0.92, 2, 0xFFFFFFFF);
        KPA_AddText(playerid, 554.2, 275.0, sprintf("#%d", PlayerData[peer][pPhone]), 1, 0.130, 0.70, 2, 0x8EFF78FF);

        // Live Call Status / Duration Timer
        new statusStr[36];
        if (PlayerData[playerid][pIncomingCall]) {
            if (gKPhone_IsCaller[playerid]) {
                format(statusStr, sizeof(statusStr), "~y~MEMANGGIL...");
            } else {
                format(statusStr, sizeof(statusStr), "~g~PANGGILAN MASUK...");
            }
        } else {
            new elapsed = (gKPhone_CallStartSec[playerid] > 0) ? (gettime() - gKPhone_CallStartSec[playerid]) : 0;
            if (elapsed < 0) elapsed = 0;
            format(statusStr, sizeof(statusStr), "~g~TERHUBUNG  %02d:%02d", elapsed / 60, elapsed % 60);
        }
        gKPA_CallTimerTD[playerid] = KPA_AddText(playerid, 554.2, 297.0, statusStr, 2, 0.125, 0.68, 2, 0xE2E8F0FF);

        // Big Call Action Buttons (y=342..374)
        if (PlayerData[playerid][pIncomingCall] && !gKPhone_IsCaller[playerid]) {
            // Callee ringing: Green TERIMA + Red TOLAK
            gKPA_BtnFoot[playerid][0] = KPA_AddSprite(playerid, 509.0, 344.0, 42.0, 28.0, "LD_SPAC:white", 0x16A34AFF, true);
            KPA_AddText(playerid, 530.0, 353.0, "TERIMA", 2, 0.125, 0.68, 2, 0xFFFFFFFF);

            gKPA_BtnFoot[playerid][1] = KPA_AddSprite(playerid, 557.0, 344.0, 42.0, 28.0, "LD_SPAC:white", 0xDC2626FF, true);
            KPA_AddText(playerid, 578.0, 353.0, "TOLAK",  2, 0.125, 0.68, 2, 0xFFFFFFFF);
        } else {
            // Outgoing or Active Call: Big Red TUTUP TELPON
            gKPA_BtnFoot[playerid][1] = KPA_AddSprite(playerid, 514.0, 344.0, 80.0, 28.0, "LD_SPAC:white", 0xDC2626FF, true);
            KPA_AddText(playerid, 554.0, 353.0, "TUTUP TELPON", 2, 0.125, 0.68, 2, 0xFFFFFFFF);
        }
    }

    KPA_ShowAll(playerid);
    return 1;
}

// ========================= RENDERER 5: KONTAK =========================

static KPA_RenderContacts(playerid)
{
    KPA_Destroy(playerid);
    KPA_BuildHeader(playerid, 0x14532DFF, "KONTAK", "+ADD", 0x39FF14FF);

    new validSlots[MAX_CONTACTS], total = 0;
    for (new i = 0; i < MAX_CONTACTS; i++) {
        if (ContactData[playerid][i][contactExists]) {
            validSlots[total++] = i;
        }
    }

    new totalPages = (total > 0) ? ((total + 3) / 4) : 1;
    if (gKPA_Page[playerid] >= totalPages) gKPA_Page[playerid] = totalPages - 1;
    if (gKPA_Page[playerid] < 0) gKPA_Page[playerid] = 0;

    for (new r = 0; r < 4; r++) gKPA_ContactSlot[playerid][r] = -1;

    if (total == 0) {
        KPA_AddText(playerid, 554.2, 262.0, "Buku kontak masih kosong", 1, 0.125, 0.68, 2, 0x86B896FF);
        KPA_AddText(playerid, 554.2, 279.0, "Klik + TAMBAH di bawah", 1, 0.110, 0.58, 2, 0x8EFF78FF);
    } else {
        new startIdx = gKPA_Page[playerid] * 4;
        for (new r = 0; r < 4; r++) {
            new idx = startIdx + r;
            if (idx >= total) break;
            new slot = validSlots[idx];
            gKPA_ContactSlot[playerid][r] = slot;

            new Float:ry = 198.0 + (float(r) * 41.0);
            gKPA_BtnRow[playerid][r] = KPA_AddSprite(playerid, 506.5, ry, 95.5, 37.0, "LD_SPAC:white", 0x0E2B19EC, true);

            new safeName[24], inits[4];
            KPA_TruncateTD(ContactData[playerid][slot][contactName], safeName, sizeof(safeName), 17);
            KPA_GetInitials(safeName, inits, sizeof(inits));

            KPA_AddSprite(playerid, 510.0, ry + 9.0, 17.0, 18.0, "LD_BEAT:chit", 0x16B81AFF);
            KPA_AddText(playerid, 518.5, ry + 13.5, inits, 2, 0.120, 0.62, 2, 0xFFFFFFFF);
            KPA_AddText(playerid, 530.5, ry + 7.0,  safeName, 1, 0.130, 0.68, 1, 0xF8FAFCFF);
            KPA_AddText(playerid, 530.5, ry + 19.5, sprintf("#%d", ContactData[playerid][slot][contactNumber]), 1, 0.112, 0.58, 1, 0x8EFF78FF);
        }
    }

    // Bottom Bar: < | + TAMBAH | >
    gKPA_BtnFoot[playerid][0] = KPA_AddSprite(playerid, 506.5, 372.0, 16.0, 22.0, "LD_SPAC:white", 0x12261AFF, true);
    KPA_AddText(playerid, 514.5, 377.5, "<", 2, 0.14, 0.72, 2, 0xDCFCE7FF);

    gKPA_BtnFoot[playerid][1] = KPA_AddSprite(playerid, 524.5, 372.0, 59.5, 22.0, "LD_SPAC:white", 0x16B81AFF, true);
    KPA_AddText(playerid, 554.2, 378.2, "+ TAMBAH", 2, 0.110, 0.58, 2, 0xFFFFFFFF);

    gKPA_BtnFoot[playerid][2] = KPA_AddSprite(playerid, 586.0, 372.0, 16.0, 22.0, "LD_SPAC:white", 0x12261AFF, true);
    KPA_AddText(playerid, 594.0, 377.5, ">", 2, 0.14, 0.72, 2, 0xDCFCE7FF);

    KPA_ShowAll(playerid);
    return 1;
}

// ========================= RENDERER 6A: WHATSAPP CHATS LIST =========================

static KPA_RenderWAList(playerid)
{
    KPA_Destroy(playerid);
    KPA_BuildHeader(playerid, 0x075E54FF, "WhatsApp", "+BARU", 0x25D366FF);

    // Authentic Dark WhatsApp Canvas (#0B141A)
    KPA_AddSprite(playerid, 503.5, 193.5, 101.5, 209.0, "LD_SPAC:white", 0x0B141AFF);
    KPA_AddText(playerid, 508.0, 196.5, "OBROLAN TERBARU", 2, 0.092, 0.46, 1, 0x86B896FF);

    for (new r = 0; r < 4; r++) {
        gKPA_WAListPeer[playerid][r] = 0;
        gKPA_WAListName[playerid][r][0] = EOS;
    }

    new myNum = PlayerData[playerid][pPhone];
    if (gKPA_Page[playerid] < 0) gKPA_Page[playerid] = 0;
    new offset = gKPA_Page[playerid] * 4;

    new q[640];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT CASE WHEN `sender_num` = %d THEN `receiver_num` ELSE `sender_num` END AS `peer_num`, \
         MAX(`id`) AS `last_id`, \
         SUM(CASE WHEN `receiver_num` = %d AND `is_read` = 0 THEN 1 ELSE 0 END) AS `unread_cnt` \
         FROM `kajur_wa_messages` WHERE `sender_num` = %d OR `receiver_num` = %d \
         GROUP BY `peer_num` ORDER BY `last_id` DESC LIMIT 4 OFFSET %d",
        myNum, myNum, myNum, myNum, offset);

    new Cache:res = mysql_query(g_iHandle, q);
    new rows = cache_num_rows();

    new peerNums[4], lastIds[4], unreads[4];
    for (new r = 0; r < rows && r < 4; r++) {
        cache_get_value_name_int(r, "peer_num", peerNums[r]);
        cache_get_value_name_int(r, "last_id", lastIds[r]);
        cache_get_value_name_int(r, "unread_cnt", unreads[r]);
    }
    cache_delete(res);

    if (rows == 0 && gKPA_Page[playerid] > 0) {
        gKPA_Page[playerid] = 0;
        KPA_RenderWAList(playerid);
        return 1;
    }

    if (rows == 0) {
        KPA_AddText(playerid, 554.2, 260.0, "Belum ada obrolan WhatsApp", 1, 0.120, 0.64, 2, 0x86B896FF);
        KPA_AddText(playerid, 554.2, 277.0, "Klik + CHAT BARU di bawah", 1, 0.108, 0.56, 2, 0x25D366FF);
    } else {
        for (new r = 0; r < rows && r < 4; r++) {
            new msgSender[32], msgText[144], msgTime[8], msgSenderNum = 0;
            mysql_format(g_iHandle, q, sizeof(q),
                "SELECT `sender_num`, `sender_name`, `message`, DATE_FORMAT(`created_at`, '%%H:%%i') AS `tm` FROM `kajur_wa_messages` WHERE `id` = %d LIMIT 1",
                lastIds[r]);
            new Cache:mRes = mysql_query(g_iHandle, q);
            if (cache_num_rows() > 0) {
                cache_get_value_name_int(0, "sender_num", msgSenderNum);
                cache_get_value_name(0, "sender_name", msgSender, sizeof(msgSender));
                cache_get_value_name(0, "message", msgText, sizeof(msgText));
                cache_get_value_name(0, "tm", msgTime, sizeof(msgTime));
            }
            cache_delete(mRes);

            new peerLabel[32], inits[4], preview[36];
            KPA_ResolvePhoneLabel(playerid, peerNums[r], peerLabel, sizeof(peerLabel), (msgSenderNum == peerNums[r]) ? msgSender : "");
            KPA_GetInitials(peerLabel, inits, sizeof(inits));

            gKPA_WAListPeer[playerid][r] = peerNums[r];
            format(gKPA_WAListName[playerid][r], 32, "%s", peerLabel);

            if (!strcmp(msgText, "[LOC:", false, 5)) {
                format(preview, sizeof(preview), "Lokasi Dibagikan");
            } else {
                new cleanPrev[28];
                KPA_TruncateTD(msgText, cleanPrev, sizeof(cleanPrev), 20);
                if (msgSenderNum == myNum) format(preview, sizeof(preview), "Anda: %s", cleanPrev);
                else format(preview, sizeof(preview), "%s", cleanPrev);
            }

            new Float:ry = 207.0 + (float(r) * 39.5);
            gKPA_BtnRow[playerid][r] = KPA_AddSprite(playerid, 505.5, ry, 97.5, 36.0, "LD_SPAC:white", 0x111B21FF, true);
            // Green WhatsApp Contact Avatar
            KPA_AddSprite(playerid, 508.5, ry + 8.5, 16.5, 17.5, "LD_BEAT:chit", 0x128C7EFF);
            KPA_AddText(playerid, 516.7, ry + 13.0, inits, 2, 0.115, 0.58, 2, 0xFFFFFFFF);
            // Name + Snippet
            new shortPeer[18];
            KPA_TruncateTD(peerLabel, shortPeer, sizeof(shortPeer), 14);
            KPA_AddText(playerid, 528.0, ry + 5.5,  shortPeer, 1, 0.125, 0.66, 1, 0xE9EDEFEE);
            KPA_AddText(playerid, 528.0, ry + 19.0, preview,   1, 0.105, 0.55, 1, 0x86B896FF);
            // Right Unread Emerald Badge or Time
            if (unreads[r] > 0) {
                KPA_AddSprite(playerid, 588.5, ry + 11.0, 11.5, 12.5, "LD_BEAT:chit", 0x25D366FF);
                KPA_AddText(playerid, 594.2, ry + 13.5, sprintf("%d", (unreads[r] > 9) ? 9 : unreads[r]), 2, 0.100, 0.52, 2, 0x0B141AFF);
            } else {
                KPA_AddText(playerid, 600.0, ry + 6.5, msgTime, 1, 0.095, 0.50, 3, 0x86B896FF);
            }
        }
    }

    // Bottom Bar: < | + CHAT BARU (Emerald) | >
    gKPA_BtnFoot[playerid][0] = KPA_AddSprite(playerid, 506.0, 372.0, 15.0, 22.0, "LD_SPAC:white", 0x1F2C34FF, true);
    KPA_AddText(playerid, 513.5, 377.5, "<", 2, 0.14, 0.72, 2, 0xE9EDEFFF);

    gKPA_BtnFoot[playerid][1] = KPA_AddSprite(playerid, 523.0, 372.0, 62.5, 22.0, "LD_SPAC:white", 0x25D366FF, true);
    KPA_AddText(playerid, 554.2, 378.2, "+ CHAT BARU", 2, 0.105, 0.58, 2, 0x0B141AFF);

    gKPA_BtnFoot[playerid][2] = KPA_AddSprite(playerid, 587.5, 372.0, 15.0, 22.0, "LD_SPAC:white", 0x1F2C34FF, true);
    KPA_AddText(playerid, 595.0, 377.5, ">", 2, 0.14, 0.72, 2, 0xE9EDEFFF);

    KPA_ShowAll(playerid);
    return 1;
}

// ========================= RENDERER 6B: WHATSAPP CHAT ROOM =========================

static KPA_RenderWAChat(playerid)
{
    KPA_Destroy(playerid);

    new peerNum = gKPA_WAPeerNum[playerid];
    new peerTitle[24];
    KPA_TruncateTD(gKPA_WAPeerName[playerid], peerTitle, sizeof(peerTitle), 14);
    new bool:peerOnline = (GetNumberOwner(peerNum) != INVALID_PLAYER_ID);

    KPA_BuildHeader(playerid, 0x075E54FF, peerTitle, peerOnline ? "ON" : "OFF", peerOnline ? 0x25D366FF : 0x27593AFF);

    // Authentic Dark WhatsApp Chat Wallpaper (#0B141A)
    KPA_AddSprite(playerid, 503.5, 193.5, 101.5, 209.0, "LD_SPAC:white", 0x0B141AFF);

    new myNum = PlayerData[playerid][pPhone];

    // Mark incoming messages from this peer as READ immediately!
    new uq[160];
    mysql_format(g_iHandle, uq, sizeof(uq),
        "UPDATE `kajur_wa_messages` SET `is_read` = 1 WHERE `sender_num` = %d AND `receiver_num` = %d AND `is_read` = 0",
        peerNum, myNum);
    mysql_tquery(g_iHandle, uq);

    // Fetch 4 most recent messages between myNum & peerNum (descending, then draw bottom-to-top chronologically!)
    new q[320];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `sender_num`, `message`, `is_read`, DATE_FORMAT(`created_at`, '%%H:%%i') AS `tm` \
         FROM `kajur_wa_messages` \
         WHERE (`sender_num` = %d AND `receiver_num` = %d) OR (`sender_num` = %d AND `receiver_num` = %d) \
         ORDER BY `id` DESC LIMIT 4",
        myNum, peerNum, peerNum, myNum);

    new Cache:res = mysql_query(g_iHandle, q);
    new rows = cache_num_rows();

    new mSender[4], mRead[4], mMsg[4][144], mTime[4][8];
    for (new i = 0; i < rows && i < 4; i++) {
        cache_get_value_name_int(i, "sender_num", mSender[i]);
        cache_get_value_name_int(i, "is_read", mRead[i]);
        cache_get_value_name(i, "message", mMsg[i], 144);
        cache_get_value_name(i, "tm", mTime[i], 8);
    }
    cache_delete(res);

    for (new r = 0; r < 4; r++) gKPA_WALocValid[playerid][r] = false;

    if (rows == 0) {
        KPA_AddText(playerid, 554.2, 260.0, "Mulai chat WhatsApp", 1, 0.125, 0.66, 2, 0x86B896FF);
        KPA_AddText(playerid, 554.2, 276.0, sprintf("Tujuan: #%d", peerNum), 1, 0.115, 0.60, 2, 0x25D366FF);
    } else {
        // Draw oldest-of-the-4 at top (slot 0) down to newest at bottom (slot rows-1)
        for (new slot = 0; slot < rows; slot++) {
            new idx = (rows - 1) - slot;
            new bool:isMine = (mSender[idx] == myNum);
            new Float:by = 198.0 + (float(slot) * 42.0);
            new Float:bx = isMine ? 522.0 : 506.0;
            new Float:bw = 80.0;
            new colBub = isMine ? 0x005C4BF2 : 0x1F2C34F2;

            // Check if ShareLoc message: [LOC:X,Y,Z]
            new bool:isLoc = false;
            new dispText[58];
            if (!strcmp(mMsg[idx], "[LOC:", false, 5)) {
                new Float:lx, Float:ly, Float:lz;
                if (!sscanf(mMsg[idx][5], "p<,>fff", lx, ly, lz)) {
                    isLoc = true;
                    gKPA_WALocValid[playerid][slot] = true;
                    gKPA_WALocPos[playerid][slot][0] = lx;
                    gKPA_WALocPos[playerid][slot][1] = ly;
                    gKPA_WALocPos[playerid][slot][2] = lz;
                    format(dispText, sizeof(dispText), "GPS: %s (Klik rute)", GetLocation(lx, ly, lz));
                }
            }
            if (!isLoc) {
                KPA_TruncateTD(mMsg[idx], dispText, sizeof(dispText), 42);
            }

            // Bubble box (selectable if ShareLoc so player can tap to set GPS!)
            gKPA_BtnRow[playerid][slot] = KPA_AddSprite(playerid, bx, by, bw, 38.0, "LD_SPAC:white", colBub, isLoc);
            KPA_AddText(playerid, bx + 3.5, by + 3.0, dispText, 1, 0.106, 0.56, 1, isLoc ? 0x8EFF78FF : 0xE9EDEFFF, bx + bw - 3.0);

            // Meta footer inside bubble: timestamp + double-check 'vv' for outgoing
            if (isMine) {
                new meta[18];
                format(meta, sizeof(meta), "%s  %s", mTime[idx], mRead[idx] ? "~g~~h~vv" : "vv");
                KPA_AddText(playerid, bx + bw - 3.0, by + 27.5, meta, 1, 0.095, 0.48, 3, 0x86B896FF);
            } else {
                KPA_AddText(playerid, bx + bw - 3.0, by + 27.5, mTime[idx], 1, 0.095, 0.48, 3, 0x86B896FF);
            }
        }
    }

    // Bottom WhatsApp Action Bar: BALAS (green) | LOC (teal) | CALL (emerald)
    gKPA_BtnFoot[playerid][0] = KPA_AddSprite(playerid, 506.0, 372.0, 46.5, 22.0, "LD_SPAC:white", 0x25D366FF, true);
    KPA_AddText(playerid, 529.2, 378.2, "BALAS", 2, 0.110, 0.58, 2, 0x0B141AFF);

    gKPA_BtnFoot[playerid][1] = KPA_AddSprite(playerid, 554.5, 372.0, 23.0, 22.0, "LD_SPAC:white", 0x0D9488FF, true);
    KPA_AddText(playerid, 566.0, 378.2, "LOC", 2, 0.105, 0.56, 2, 0xFFFFFFFF);

    gKPA_BtnFoot[playerid][2] = KPA_AddSprite(playerid, 579.5, 372.0, 23.0, 22.0, "LD_SPAC:white", 0x16A34AFF, true);
    KPA_AddText(playerid, 591.0, 378.2, "CALL", 2, 0.102, 0.55, 2, 0xFFFFFFFF);

    KPA_ShowAll(playerid);
    return 1;
}

// ========================= RENDERER 7: TWITTER / X =========================

static KPA_RenderTwitter(playerid)
{
    KPA_Destroy(playerid);
    KPA_BuildHeader(playerid, 0x090D16FF, "X  TWITTER", "+POST", 0x1DA1F2FF);

    // Pitch-dark X / Twitter Feed Canvas + Sky-Blue Header Accent Line
    KPA_AddSprite(playerid, 503.5, 193.5, 101.5, 209.0, "LD_SPAC:white", 0x04070DFF);
    KPA_AddSprite(playerid, 503.5, 193.0, 101.5,   1.2, "LD_SPAC:white", 0x1DA1F2FF);

    // 2 Tabs: FOR YOU | PROFIL (y=195..209)
    new bool:isForYou = (gKPA_TwitTab[playerid] == 0);
    gKPA_BtnTab[playerid][0] = KPA_AddSprite(playerid, 504.0, 195.0, 50.0, 13.5, "LD_SPAC:white", isForYou ? 0x0E2B19FF : 0x080D17FF, true);
    KPA_AddText(playerid, 529.0, 198.2, "FOR YOU", 2, 0.095, 0.48, 2, isForYou ? 0xFFFFFFFF : 0x4D7C5EFF);

    gKPA_BtnTab[playerid][1] = KPA_AddSprite(playerid, 554.5, 195.0, 50.0, 13.5, "LD_SPAC:white", !isForYou ? 0x0E2B19FF : 0x080D17FF, true);
    KPA_AddText(playerid, 579.5, 198.2, "PROFIL",  2, 0.095, 0.48, 2, !isForYou ? 0xFFFFFFFF : 0x4D7C5EFF);

    // Active tab sky-blue underline indicator
    KPA_AddSprite(playerid, isForYou ? 514.0 : 564.5, 207.8, 30.0, 1.4, "LD_SPAC:white", 0x1DA1F2FF);

    for (new r = 0; r < 3; r++) gKPA_TwitRowID[playerid][r] = 0;
    if (gKPA_Page[playerid] < 0) gKPA_Page[playerid] = 0;

    new q[640];
    if (isForYou) {
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT t.`id`, t.`author_handle`, t.`content`, t.`likes`, t.`replies`, DATE_FORMAT(t.`created_at`, '%%H:%%i') AS `tm`, \
             (SELECT COUNT(*) FROM `kajur_tweet_likes` l WHERE l.`tweet_id` = t.`id` AND l.`char_id` = %d) AS `my_like` \
             FROM `kajur_tweets` t WHERE t.`parent_id` = 0 ORDER BY t.`id` DESC LIMIT 3 OFFSET %d",
            PlayerData[playerid][pID], gKPA_Page[playerid] * 3);
    } else {
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT t.`id`, t.`author_handle`, t.`content`, t.`likes`, t.`replies`, DATE_FORMAT(t.`created_at`, '%%H:%%i') AS `tm`, \
             (SELECT COUNT(*) FROM `kajur_tweet_likes` l WHERE l.`tweet_id` = t.`id` AND l.`char_id` = %d) AS `my_like` \
             FROM `kajur_tweets` t WHERE t.`parent_id` = 0 AND t.`author_char_id` = %d ORDER BY t.`id` DESC LIMIT 3 OFFSET %d",
            PlayerData[playerid][pID], PlayerData[playerid][pID], gKPA_Page[playerid] * 3);
    }

    new Cache:res = mysql_query(g_iHandle, q);
    new rows = cache_num_rows();

    if (rows == 0 && gKPA_Page[playerid] > 0) {
        cache_delete(res);
        gKPA_Page[playerid] = 0;
        KPA_RenderTwitter(playerid);
        return 1;
    }

    if (gKPA_Selected[playerid] >= rows) gKPA_Selected[playerid] = 0;
    if (gKPA_Selected[playerid] < 0) gKPA_Selected[playerid] = 0;

    if (rows == 0) {
        KPA_AddText(playerid, 554.2, 265.0, "Belum ada postingan Twitter", 1, 0.120, 0.64, 2, 0x4D7C5EFF);
        KPA_AddText(playerid, 554.2, 282.0, "Klik +POST untuk mulai tweet!", 1, 0.108, 0.56, 2, 0x1DA1F2FF);
    } else {
        for (new r = 0; r < rows && r < 3; r++) {
            new tid, tLikes, tReplies, tMyLike;
            new tHandle[32], tBody[144], tTime[8];
            cache_get_value_name_int(r, "id", tid);
            cache_get_value_name_int(r, "likes", tLikes);
            cache_get_value_name_int(r, "replies", tReplies);
            cache_get_value_name_int(r, "my_like", tMyLike);
            cache_get_value_name(r, "author_handle", tHandle, sizeof(tHandle));
            cache_get_value_name(r, "content", tBody, sizeof(tBody));
            cache_get_value_name(r, "tm", tTime, sizeof(tTime));

            gKPA_TwitRowID[playerid][r] = tid;
            new bool:sel = (r == gKPA_Selected[playerid]);
            new Float:cy = 212.0 + (float(r) * 52.0);

            gKPA_BtnRow[playerid][r] = KPA_AddSprite(playerid, 505.5, cy, 97.5, 48.5, "LD_SPAC:white", sel ? 0x0E2B19FF : 0x07120BFF, true);
            KPA_AddSprite(playerid, 505.5, cy, 2.2, 48.5, "LD_SPAC:white", sel ? 0x1DA1F2FF : 0x12261AFF);

            new safeHandle[22], safeBody[68], hdr[36], statStr[40];
            KPA_TruncateTD(tHandle, safeHandle, sizeof(safeHandle), 15);
            KPA_TruncateTD(tBody, safeBody, sizeof(safeBody), 60);
            format(hdr, sizeof(hdr), "@%s", safeHandle);
            format(statStr, sizeof(statStr), "%sLIKE %d   ~w~BALAS %d", tMyLike ? "~r~" : "~w~", tLikes, tReplies);

            KPA_AddText(playerid, 510.5, cy + 2.5,  hdr,      1, 0.115, 0.60, 1, 0x52FF2EFF);
            KPA_AddText(playerid, 600.0, cy + 2.5,  tTime,    1, 0.095, 0.50, 3, 0x4D7C5EFF);
            KPA_AddText(playerid, 510.5, cy + 13.0, safeBody, 1, 0.104, 0.54, 1, 0xF1F5F9FF, 599.5);
            KPA_AddText(playerid, 510.5, cy + 37.5, statStr,  2, 0.088, 0.45, 1, 0x86B896FF);
        }
    }
    cache_delete(res);

    // Bottom Action Bar: < | LIKE | BALAS | >
    gKPA_BtnFoot[playerid][0] = KPA_AddSprite(playerid, 505.5, 372.0, 14.0, 22.0, "LD_SPAC:white", 0x12261AFF, true);
    KPA_AddText(playerid, 512.5, 377.5, "<", 2, 0.135, 0.70, 2, 0xDCFCE7FF);

    gKPA_BtnFoot[playerid][1] = KPA_AddSprite(playerid, 521.5, 372.0, 31.5, 22.0, "LD_SPAC:white", 0xE11D48FF, true);
    KPA_AddText(playerid, 537.2, 378.2, "LIKE", 2, 0.102, 0.55, 2, 0xFFFFFFFF);

    gKPA_BtnFoot[playerid][2] = KPA_AddSprite(playerid, 555.0, 372.0, 31.5, 22.0, "LD_SPAC:white", 0x16B81AFF, true);
    KPA_AddText(playerid, 570.7, 378.2, "BALAS", 2, 0.102, 0.55, 2, 0xFFFFFFFF);

    gKPA_BtnFoot[playerid][3] = KPA_AddSprite(playerid, 588.5, 372.0, 14.0, 22.0, "LD_SPAC:white", 0x12261AFF, true);
    KPA_AddText(playerid, 595.5, 377.5, ">", 2, 0.135, 0.70, 2, 0xDCFCE7FF);

    KPA_ShowAll(playerid);
    return 1;
}

// ========================= APP OPEN / REFRESH / CLOSE ROUTER =========================

forward KajurPhoneApp_Close(playerid);
public KajurPhoneApp_Close(playerid)
{
    KPA_Destroy(playerid);
    return 1;
}

forward KajurPhoneApp_Refresh(playerid);
public KajurPhoneApp_Refresh(playerid)
{
    if (!gKPhone_Open[playerid]) return 0;

    switch (gKPhone_Screen[playerid]) {
        case KPHONE_SCR_BANK:     KPA_RenderBank(playerid);
        case KPHONE_SCR_ADS:      KPA_RenderAds(playerid);
        case KPHONE_SCR_MENU:     KPA_RenderMenu(playerid);
        case KPHONE_SCR_WA_LIST:  KPA_RenderWAList(playerid);
        case KPHONE_SCR_WA_CHAT:  KPA_RenderWAChat(playerid);
        case KPHONE_SCR_TWITTER:  KPA_RenderTwitter(playerid);
        case KPHONE_SCR_CALL:     KPA_RenderCall(playerid);
        case KPHONE_SCR_CONTACTS: KPA_RenderContacts(playerid);
    }
    return 1;
}

forward KajurPhoneApp_Open(playerid, screenId);
public KajurPhoneApp_Open(playerid, screenId)
{
    if (!gKPhone_Open[playerid]) return 0;

    gKPhone_Screen[playerid] = screenId;
    gKPA_Page[playerid] = 0;
    gKPA_Selected[playerid] = 0;

    KajurPhone_SetHomeVisible(playerid, false);
    KajurPhoneApp_Refresh(playerid);
    gKPhone_OpenTick[playerid] = GetTickCount();
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

static KPA_OpenWAChatWith(playerid, targetNum, const displayName[] = "")
{
    if (targetNum <= 0) return 0;
    gKPA_WAPeerNum[playerid] = targetNum;
    if (!isnull(displayName)) {
        KPA_SanitizeTD(displayName, gKPA_WAPeerName[playerid], 32);
    } else {
        KPA_ResolvePhoneLabel(playerid, targetNum, gKPA_WAPeerName[playerid], 32);
    }
    KajurPhoneApp_Open(playerid, KPHONE_SCR_WA_CHAT);
    return 1;
}

// ========================= WHATSAPP MESSAGE DELIVERY ENGINE =========================

static KPA_SendWAMessage(playerid, targetNum, const rawMsg[])
{
    if (PlayerData[playerid][pMuted])
        return SendErrorMessage(playerid, "Kamu sedang terkena mute.");
    if (GetTickCount() - gKPA_MsgTick[playerid] < 3000)
        return SendErrorMessage(playerid, "Tunggu 3 detik sebelum mengirim pesan WhatsApp lagi.");
    if (targetNum <= 0)
        return SendErrorMessage(playerid, "Nomor WhatsApp tujuan tidak valid.");
    if (targetNum == PlayerData[playerid][pPhone])
        return SendErrorMessage(playerid, "Tidak bisa mengirim WhatsApp ke nomor sendiri.");
    if (PlayerData[playerid][pPhoneOff])
        return SendErrorMessage(playerid, "Matikan Mode Pesawat terlebih dahulu di Pengaturan HP.");

    new msg[144];
    format(msg, sizeof(msg), "%s", rawMsg);
    if (strlen(msg) < 1) return 0;

    gKPA_MsgTick[playerid] = GetTickCount();
    new myNum = PlayerData[playerid][pPhone];
    new myName[32];
    format(myName, sizeof(myName), "%s", ReturnName(playerid, 0));

    new targetid = GetNumberOwner(targetNum);
    new bool:targetViewingChat = (targetid != INVALID_PLAYER_ID && IsPlayerConnected(targetid)
        && gKPhone_Open[targetid] && gKPhone_Screen[targetid] == KPHONE_SCR_WA_CHAT && gKPA_WAPeerNum[targetid] == myNum);

    new q[768];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_wa_messages` (`sender_num`, `sender_name`, `receiver_num`, `message`, `is_read`) VALUES (%d, '%e', %d, '%e', %d)",
        myNum, myName, targetNum, msg, targetViewingChat ? 1 : 0);
    new Cache:ins = mysql_query(g_iHandle, q);
    cache_delete(ins);

    PlayerPlaySound(playerid, 1138, 0.0, 0.0, 0.0);

    // Live delivery to online recipient
    if (targetid != INVALID_PLAYER_ID && IsPlayerConnected(targetid) && !PlayerData[targetid][pPhoneOff]) {
        if (targetViewingChat) {
            PlayerPlaySound(targetid, 1138, 0.0, 0.0, 0.0);
            KajurPhoneApp_Refresh(targetid);
        } else if (gKPhone_Open[targetid] && gKPhone_Screen[targetid] == KPHONE_SCR_WA_LIST) {
            PlayerPlaySound(targetid, 1057, 0.0, 0.0, 0.0);
            KajurPhoneApp_Refresh(targetid);
        } else {
            new senderLbl[32];
            KPA_ResolvePhoneLabel(targetid, myNum, senderLbl, sizeof(senderLbl), myName);
            new popPrev[64];
            if (!strcmp(msg, "[LOC:", false, 5)) format(popPrev, sizeof(popPrev), "Membagikan lokasi GPS kepadamu.");
            else format(popPrev, sizeof(popPrev), "%s", msg);
            KajurPhone_PopOut(targetid, KPOP_APP_WA, senderLbl, popPrev);
        }
    }

    // Refresh sender's chat room immediately
    if (gKPhone_Open[playerid] && gKPhone_Screen[playerid] == KPHONE_SCR_WA_CHAT) {
        KajurPhoneApp_Refresh(playerid);
    }
    return 1;
}

// ========================= CALL EVENT BRIDGE (HOOKED FROM rrp.pwn) =========================

forward KajurPhone_OnCallEvent(callerid, targetid, callState);
public KajurPhone_OnCallEvent(callerid, targetid, callState)
{
    // callState: 0 = Ringing, 1 = Answered, 2 = Ended/HungUp
    if (callState == 0) {
        if (IsPlayerConnected(callerid)) {
            gKPhone_IsCaller[callerid] = true;
            gKPhone_CallStartSec[callerid] = 0;
            KPhone_SyncHandProp(callerid, true);
            if (gKPhone_Open[callerid]) KajurPhoneApp_Open(callerid, KPHONE_SCR_CALL);
        }
        if (IsPlayerConnected(targetid)) {
            gKPhone_IsCaller[targetid] = false;
            gKPhone_CallStartSec[targetid] = 0;
            if (gKPhone_Open[targetid]) {
                KajurPhoneApp_Open(targetid, KPHONE_SCR_CALL);
            } else {
                new callerLbl[32], numStr[16];
                KPA_ResolvePhoneLabel(targetid, PlayerData[callerid][pPhone], callerLbl, sizeof(callerLbl), ReturnName(callerid, 0));
                format(numStr, sizeof(numStr), "#%d", PlayerData[callerid][pPhone]);
                KajurPhone_PopOut(targetid, KPOP_APP_CALL, callerLbl, numStr);
            }
        }
    } else if (callState == 1) {
        new now = gettime();
        if (IsPlayerConnected(callerid)) {
            gKPhone_CallStartSec[callerid] = now;
            KPhone_SyncHandProp(callerid, true);
            if (gKPhone_Open[callerid] && gKPhone_Screen[callerid] == KPHONE_SCR_CALL) KajurPhoneApp_Refresh(callerid);
        }
        if (IsPlayerConnected(targetid)) {
            gKPhone_CallStartSec[targetid] = now;
            KajurPhonePop_Hide(targetid);
            KPhone_SyncHandProp(targetid, true);
            if (gKPhone_Open[targetid] && gKPhone_Screen[targetid] == KPHONE_SCR_CALL) KajurPhoneApp_Refresh(targetid);
        }
    } else {
        if (IsPlayerConnected(callerid)) {
            gKPhone_IsCaller[callerid] = false;
            gKPhone_CallStartSec[callerid] = 0;
            KajurPhonePop_Hide(callerid);
            KPhone_ClearHandProp(callerid, false);
            if (gKPhone_Open[callerid] && gKPhone_Screen[callerid] == KPHONE_SCR_CALL) KajurPhone_GoHome(callerid);
        }
        if (IsPlayerConnected(targetid)) {
            gKPhone_IsCaller[targetid] = false;
            gKPhone_CallStartSec[targetid] = 0;
            KajurPhonePop_Hide(targetid);
            KPhone_ClearHandProp(targetid, false);
            if (gKPhone_Open[targetid] && gKPhone_Screen[targetid] == KPHONE_SCR_CALL) KajurPhone_GoHome(targetid);
        }
    }
    return 1;
}

// ========================= IN-PHONE APP DIALOGS =========================

Dialog:KPABankTransfer(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime] > 0)
        return SendErrorMessage(playerid, "Tidak bisa transfer dalam kondisi saat ini.");
    if (PlayerData[playerid][pRekening] == 0)
        return SendErrorMessage(playerid, "Kamu belum memiliki rekening bank (/newrek di Bank).");
    if (GetTickCount() - gKPA_TransferTick[playerid] < 3000)
        return SendErrorMessage(playerid, "Tunggu 3 detik sebelum transfer berikutnya.");

    new tgtStr[32], amtStr[24], targetid, amount;
    if (sscanf(inputtext, "s[32]s[24]", tgtStr, amtStr) || !IsNumeric(amtStr) || sscanf(tgtStr, "u", targetid))
        return SendSyntaxMessage(playerid, "Format: [ID/Nama Player] [Jumlah Angka Murni]");
    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || targetid == playerid || !SQL_IsCharacterLogged(targetid))
        return SendErrorMessage(playerid, "Player tujuan tidak valid atau belum login karakter!");
    if (PlayerData[targetid][pRekening] == 0)
        return SendErrorMessage(playerid, "Player tujuan belum memiliki rekening bank!");

    amount = strval(amtStr);
    if (amount < 1 || amount > PlayerData[playerid][pBankMoney])
        return SendErrorMessage(playerid, "Saldo bank kamu tidak mencukupi.");
    if (amount > (2147483647 - PlayerData[targetid][pBankMoney]))
        return SendErrorMessage(playerid, "Nominal melebihi batas maksimal saldo bank penerima!");

    gKPA_TransferTick[playerid] = GetTickCount();
    PlayerData[playerid][pBankMoney] -= amount;
    PlayerData[targetid][pBankMoney] += amount;
    SQL_SaveCharacter(playerid);
    SQL_SaveCharacter(targetid);

    ShowKajurToast(playerid, TOAST_SUCCESS, "M-BANKING", sprintf("Transfer %s ke %s berhasil!", FormatNumber(amount), ReturnName(targetid, 0)), 4500);
    ShowKajurToast(targetid, TOAST_SUCCESS, "M-BANKING MASUK", sprintf("Terima %s dari %s.", FormatNumber(amount), ReturnName(playerid, 0)), 4500);
    Log_Write("logs/transfer_log.txt", "[%s] [MBANKING] %s (CharID:%d) transferred %s -> %s (CharID:%d)",
        ReturnDate(), ReturnName(playerid, 0), PlayerData[playerid][pID], FormatNumber(amount), ReturnName(targetid, 0), PlayerData[targetid][pID]);
    return 1;
}

Dialog:KPAPostAd(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (PlayerData[playerid][pScore] < 2)
        return SendErrorMessage(playerid, "Minimal Level 2 untuk memasang iklan!");
    if (PlayerData[playerid][pMuted])
        return SendErrorMessage(playerid, "Kamu sedang terkena mute.");
    if (GetTickCount() - gKPA_AdTick[playerid] < 60000)
        return SendErrorMessage(playerid, "Tunggu 60 detik sebelum memasang iklan lagi.");

    new cleanAd[96];
    KPA_SanitizeTD(inputtext, cleanAd, sizeof(cleanAd));
    if (strlen(cleanAd) < 5)
        return SendErrorMessage(playerid, "Teks iklan terlalu pendek (minimal 5 karakter bersih).");
    if (GetMoney(playerid) < 50)
        return SendErrorMessage(playerid, "Biaya pasang iklan dari HP adalah $50.");

    gKPA_AdTick[playerid] = GetTickCount();
    GiveMoney(playerid, -50);
    KajurPhone_AddAdFeed(PlayerData[playerid][pPhone], ReturnName(playerid, 0), cleanAd);
    SendClientMessageToAllEx(COLOR_GREEN, "[IKLAN - GREEN LINE OS] "WHITE"%s "YELLOW"[Hub: #%d - %s]", cleanAd, PlayerData[playerid][pPhone], ReturnName(playerid, 0));
    ShowKajurToast(playerid, TOAST_SUCCESS, "IKLAN TERBIT", "Iklan berhasil disiarkan ke seluruh kota ($50).", 4000);
    Log_Write("logs/ad_log.txt", "[%s] %s (#%d): %s", ReturnDate(), ReturnName(playerid, 0), PlayerData[playerid][pPhone], cleanAd);
    return 1;
}

Dialog:KPAAdAction(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new idx = gKPA_ActiveAdIdx[playerid];
    if (idx < 0 || idx >= KPA_MAX_ADS || !gKPA_Ads[idx][kAdUsed]) return 1;

    new phoneNum = gKPA_Ads[idx][kAdPhone];
    if (listitem == 0) {
        KPA_OpenWAChatWith(playerid, phoneNum, gKPA_Ads[idx][kAdPoster]);
    } else if (listitem == 1) {
        cmd_call(playerid, sprintf("%d", phoneNum));
    }
    return 1;
}

Dialog:KPACallDial(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (isnull(inputtext) || !IsNumeric(inputtext))
        return SendErrorMessage(playerid, "Masukkan nomor telepon berupa angka.");
    cmd_call(playerid, inputtext);
    return 1;
}

Dialog:KPAWANewChat(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (isnull(inputtext) || !IsNumeric(inputtext))
        return SendErrorMessage(playerid, "Masukkan nomor HP tujuan (contoh: 84265).");
    new num = strval(inputtext);
    if (num <= 0 || num == PlayerData[playerid][pPhone])
        return SendErrorMessage(playerid, "Nomor WhatsApp tujuan tidak valid.");
    KPA_OpenWAChatWith(playerid, num);
    return 1;
}

Dialog:KPAWASendMsg(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (isnull(inputtext)) return 1;
    new msg[144];
    format(msg, sizeof(msg), "%s", inputtext);
    if (!strcmp(msg, "[LOC:", true, 5)) {
        strins(msg, " ", 0);
    }
    KPA_SendWAMessage(playerid, gKPA_WAPeerNum[playerid], msg);
    return 1;
}

Dialog:KPAContactAct(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new slot = gKPA_ActiveContactSlot[playerid];
    if (slot < 0 || slot >= MAX_CONTACTS || !ContactData[playerid][slot][contactExists]) return 1;

    switch (listitem) {
        case 0: KPA_OpenWAChatWith(playerid, ContactData[playerid][slot][contactNumber], ContactData[playerid][slot][contactName]);
        case 1: cmd_call(playerid, sprintf("%d", ContactData[playerid][slot][contactNumber]));
        case 2: {
            new q[128];
            mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `contacts` WHERE `contactID` = %d AND `ID` = %d",
                ContactData[playerid][slot][contactID], PlayerData[playerid][pID]);
            mysql_tquery(g_iHandle, q);
            ContactData[playerid][slot][contactExists] = false;
            ContactData[playerid][slot][contactNumber] = 0;
            ContactData[playerid][slot][contactName][0] = EOS;
            ShowKajurToast(playerid, TOAST_INFO, "KONTAK DIHAPUS", "Kontak berhasil dihapus dari HP.", 3000);
        }
    }
    return 1;
}

Dialog:KPAContactAddName(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (isnull(inputtext) || strlen(inputtext) > 28)
        return SendErrorMessage(playerid, "Nama kontak harus 1-28 karakter.");
    format(gKPA_NewContactName[playerid], 32, "%s", inputtext);
    Dialog_Show(playerid, KPAContactAddNum, DIALOG_STYLE_INPUT, "Tambah Kontak - Nomor HP",
        WHITE"Nama Kontak: "CYAN"%s\n\n"WHITE"Masukkan nomor HP kontak ini:", "Simpan", "Batal", gKPA_NewContactName[playerid]);
    return 1;
}

Dialog:KPAContactAddNum(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (isnull(inputtext) || !IsNumeric(inputtext))
        return SendErrorMessage(playerid, "Nomor HP harus berupa angka.");

    new num = strval(inputtext);
    if (num <= 0) return SendErrorMessage(playerid, "Nomor HP tidak valid.");

    for (new i = 0; i < MAX_CONTACTS; i++) {
        if (ContactData[playerid][i][contactExists] && ContactData[playerid][i][contactNumber] == num) {
            return SendErrorMessage(playerid, "Nomor #%d sudah tersimpan atas nama %s.", num, ContactData[playerid][i][contactName]);
        }
    }

    for (new i = 0; i < MAX_CONTACTS; i++) {
        if (!ContactData[playerid][i][contactExists]) {
            ContactData[playerid][i][contactExists] = true;
            ContactData[playerid][i][contactNumber] = num;
            format(ContactData[playerid][i][contactName], 32, "%s", gKPA_NewContactName[playerid]);

            new q[196];
            mysql_format(g_iHandle, q, sizeof(q),
                "INSERT INTO `contacts` (`ID`, `contactName`, `contactNumber`) VALUES (%d, '%e', %d)",
                PlayerData[playerid][pID], gKPA_NewContactName[playerid], num);
            mysql_tquery(g_iHandle, q, "OnContactAdd", "ddd", playerid, i, g_MysqlRaceCheck[playerid]);

            ShowKajurToast(playerid, TOAST_SUCCESS, "KONTAK TERSIMPAN", sprintf("%s (#%d) ditambahkan!", gKPA_NewContactName[playerid], num), 3500);
            return 1;
        }
    }
    SendErrorMessage(playerid, "Memori kontak sudah penuh.");
    return 1;
}

Dialog:KPATwitPost(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (PlayerData[playerid][pMuted])
        return SendErrorMessage(playerid, "Kamu sedang terkena mute.");
    if (strlen(inputtext) < 2)
        return SendErrorMessage(playerid, "Tweet terlalu pendek.");
    if (strlen(inputtext) > 120)
        return SendErrorMessage(playerid, "Maksimal panjang tweet adalah 120 karakter.");
    if (gettime() - gKPA_TwitLastPost[playerid] < 15)
        return SendErrorMessage(playerid, "Tunggu %d detik sebelum posting tweet baru.", 15 - (gettime() - gKPA_TwitLastPost[playerid]));

    gKPA_TwitLastPost[playerid] = gettime();

    new handle[32];
    format(handle, sizeof(handle), "%s", ReturnName(playerid, 0));

    new q[640];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_tweets` (`author_char_id`, `author_handle`, `content`, `parent_id`) VALUES (%d, '%e', '%e', 0)",
        PlayerData[playerid][pID], handle, inputtext);
    new Cache:ins = mysql_query(g_iHandle, q);
    cache_delete(ins);

    ShowKajurToast(playerid, TOAST_SUCCESS, "TWITTER", "Postingan kamu berhasil tayang di timeline!", 3500);

    // Pop-Out Twitter notification to online citizens with active phone
    foreach (new p : Player) {
        if (!IsPlayerConnected(p) || p == playerid) continue;
        if (gKPhone_Open[p] && gKPhone_Screen[p] == KPHONE_SCR_TWITTER && !Dialog_Opened(p)) {
            KajurPhoneApp_Refresh(p);
        } else {
            KajurPhone_PopOut(p, KPOP_APP_TWITTER, handle, inputtext);
        }
    }
    return 1;
}

Dialog:KPATwitReply(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (PlayerData[playerid][pMuted])
        return SendErrorMessage(playerid, "Kamu sedang terkena mute.");
    if (GetTickCount() - gKPA_ReplyTick[playerid] < 3000)
        return SendErrorMessage(playerid, "Tunggu 3 detik sebelum membalas tweet lagi.");
    new tid = gKPA_ActiveReplyTweet[playerid];
    if (tid <= 0) return 1;
    if (strlen(inputtext) < 2)
        return SendErrorMessage(playerid, "Balasan terlalu pendek.");
    if (strlen(inputtext) > 110)
        return SendErrorMessage(playerid, "Balasan maksimal 110 karakter.");

    gKPA_ReplyTick[playerid] = GetTickCount();
    new handle[32];
    format(handle, sizeof(handle), "%s", ReturnName(playerid, 0));

    new q[640];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_tweets` (`author_char_id`, `author_handle`, `content`, `parent_id`) VALUES (%d, '%e', '%e', %d)",
        PlayerData[playerid][pID], handle, inputtext, tid);
    new Cache:ins = mysql_query(g_iHandle, q);
    new err = mysql_errno(g_iHandle);
    cache_delete(ins);

    if (err == 0) {
        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_tweets` SET `replies` = `replies` + 1 WHERE `id` = %d", tid);
        new Cache:upd = mysql_query(g_iHandle, q);
        cache_delete(upd);
    }

    // Notify original tweet author via Twitter Pop-Out if online
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `author_char_id` FROM `kajur_tweets` WHERE `id` = %d LIMIT 1", tid);
    new Cache:orig = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) {
        new origCid;
        cache_get_value_name_int(0, "author_char_id", origCid);
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && p != playerid && PlayerData[p][pID] == origCid) {
                KajurPhone_PopOut(p, KPOP_APP_TWITTER, handle, sprintf("Membalas tweetmu: %s", inputtext));
                break;
            }
        }
    }
    cache_delete(orig);

    ShowKajurToast(playerid, TOAST_SUCCESS, "TWITTER", "Balasan tweet berhasil dikirim!", 3500);
    return 1;
}

static KPA_OpenTweetThread(playerid, tid)
{
    if (tid <= 0) return 0;
    gKPA_ActiveReplyTweet[playerid] = tid;

    new q[256], body[1024];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `author_handle`, `content`, `likes`, `replies` FROM `kajur_tweets` WHERE `id` = %d LIMIT 1", tid);
    new Cache:res = mysql_query(g_iHandle, q);
    if (cache_num_rows() == 0) {
        cache_delete(res);
        return 0;
    }
    new hdl[32], cnt[144], lk, rp;
    cache_get_value_name(0, "author_handle", hdl, sizeof(hdl));
    cache_get_value_name(0, "content", cnt, sizeof(cnt));
    cache_get_value_name_int(0, "likes", lk);
    cache_get_value_name_int(0, "replies", rp);
    cache_delete(res);

    format(body, sizeof(body), CYAN"@%s\n"WHITE"%s\n"GREY"Likes: %d  |  Balasan: %d\n\n"YELLOW"--- BALASAN TERBARU ---\n", hdl, cnt, lk, rp);

    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `author_handle`, `content` FROM `kajur_tweets` WHERE `parent_id` = %d ORDER BY `id` DESC LIMIT 5", tid);
    new Cache:rRes = mysql_query(g_iHandle, q);
    new rRows = cache_num_rows();
    if (rRows == 0) {
        strcat(body, GREY"(Belum ada balasan. Jadilah yang pertama membalas!)\n");
    } else {
        for (new i = 0; i < rRows; i++) {
            new rh[32], rc[128];
            cache_get_value_name(i, "author_handle", rh, sizeof(rh));
            cache_get_value_name(i, "content", rc, sizeof(rc));
            format(body, sizeof(body), "%s"CYAN"@%s: "WHITE"%s\n", body, rh, rc);
        }
    }
    cache_delete(rRes);
    strcat(body, "\n"WHITE"Tulis balasan kamu di bawah:");
    Dialog_Show(playerid, KPATwitReply, DIALOG_STYLE_INPUT, "Twitter / X - Thread & Balas", body, "Balas", "Tutup");
    return 1;
}

static KPA_ToggleTweetLike(playerid, tid)
{
    if (tid <= 0) return 0;

    new q[196];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT 1 FROM `kajur_tweet_likes` WHERE `tweet_id` = %d AND `char_id` = %d LIMIT 1",
        tid, PlayerData[playerid][pID]);
    new Cache:chk = mysql_query(g_iHandle, q);
    new bool:liked = (cache_num_rows() > 0);
    cache_delete(chk);

    if (liked) {
        mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_tweet_likes` WHERE `tweet_id` = %d AND `char_id` = %d", tid, PlayerData[playerid][pID]);
        new Cache:d1 = mysql_query(g_iHandle, q); cache_delete(d1);
        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_tweets` SET `likes` = GREATEST(0, `likes` - 1) WHERE `id` = %d", tid);
        new Cache:d2 = mysql_query(g_iHandle, q); cache_delete(d2);
    } else {
        mysql_format(g_iHandle, q, sizeof(q), "INSERT IGNORE INTO `kajur_tweet_likes` (`tweet_id`, `char_id`) VALUES (%d, %d)", tid, PlayerData[playerid][pID]);
        new Cache:i1 = mysql_query(g_iHandle, q); cache_delete(i1);
        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_tweets` SET `likes` = `likes` + 1 WHERE `id` = %d", tid);
        new Cache:i2 = mysql_query(g_iHandle, q); cache_delete(i2);
    }
    PlayerPlaySound(playerid, 1138, 0.0, 0.0, 0.0);
    KajurPhoneApp_Refresh(playerid);
    return 1;
}

// ========================= IN-PHONE CLICK DISPATCHER =========================

forward KajurPhone_OnClickPTD(playerid, PlayerText:playertextid);
public KajurPhone_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKPhone_Open[playerid] || gKPhone_Screen[playerid] == KPHONE_SCR_HOME)
        return 0;
    if (Dialog_Opened(playerid))
        return 1;

    new scr = gKPhone_Screen[playerid];

    // 1. Header '<' Back Button
    if (playertextid == gKPA_BtnBack[playerid] && playertextid != PlayerText:INVALID_TEXT_DRAW) {
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        if (scr == KPHONE_SCR_WA_CHAT) {
            KajurPhoneApp_Open(playerid, KPHONE_SCR_WA_LIST);
        } else {
            KajurPhone_GoHome(playerid);
        }
        return 1;
    }

    // 2. Header Top-Right Action Button (+AD / +BARU / +POST / +ADD)
    if (playertextid == gKPA_BtnHeadAct[playerid] && playertextid != PlayerText:INVALID_TEXT_DRAW) {
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        switch (scr) {
            case KPHONE_SCR_ADS:      Dialog_Show(playerid, KPAPostAd, DIALOG_STYLE_INPUT, "Green Line OS - Pasang Iklan ($50)", WHITE"Tulis teks iklan yang ingin disiarkan ke seluruh kota:", "Pasang", "Batal");
            case KPHONE_SCR_WA_LIST:  Dialog_Show(playerid, KPAWANewChat, DIALOG_STYLE_INPUT, "WhatsApp - Chat Baru", WHITE"Masukkan nomor HP warga yang ingin kamu chat:\n"GREY"(Contoh: 84265)", "Buka Chat", "Batal");
            case KPHONE_SCR_TWITTER:  Dialog_Show(playerid, KPATwitPost, DIALOG_STYLE_INPUT, "Twitter / X - Post Baru", WHITE"Apa yang sedang terjadi di kota? (Maks 120 karakter):", "Post", "Batal");
            case KPHONE_SCR_CONTACTS: Dialog_Show(playerid, KPAContactAddName, DIALOG_STYLE_INPUT, "Tambah Kontak Baru", WHITE"Masukkan nama kontak yang ingin disimpan:", "Lanjut", "Batal");
        }
        return 1;
    }

    // 3. Tabs (Twitter: FOR YOU / PROFIL)
    for (new t = 0; t < 2; t++) {
        if (playertextid == gKPA_BtnTab[playerid][t] && playertextid != PlayerText:INVALID_TEXT_DRAW) {
            if (scr == KPHONE_SCR_TWITTER) {
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                gKPA_TwitTab[playerid] = t;
                gKPA_Page[playerid] = 0;
                gKPA_Selected[playerid] = 0;
                KajurPhoneApp_Refresh(playerid);
            }
            return 1;
        }
    }

    // 4. Interactive Row / Card / Bubble Clicks
    for (new r = 0; r < 5; r++) {
        if (playertextid == gKPA_BtnRow[playerid][r] && playertextid != PlayerText:INVALID_TEXT_DRAW) {
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            switch (scr) {
                case KPHONE_SCR_BANK: {
                    switch (r) {
                        case 0: Dialog_Show(playerid, KPABankTransfer, DIALOG_STYLE_INPUT, "m-Banking - Transfer", WHITE"Saldo Bank: "GREEN"%s\n\n"WHITE"Format: "YELLOW"[ID/Nama Player] [Jumlah]", "Kirim", "Batal", FormatNumber(PlayerData[playerid][pBankMoney]));
                        case 1: {
                            KajurPhone_Close(playerid, true);
                            CallLocalFunction("KajurTab_Open", "ddd", playerid, 0, 1);
                        }
                        case 2: {
                            new q[220], mutasi[768];
                            mysql_format(g_iHandle, q, sizeof(q),
                                "SELECT `source_name`, `reason`, `amount`, `status` FROM `kajur_invoices` WHERE `target_char_id` = %d ORDER BY `id` DESC LIMIT 6",
                                PlayerData[playerid][pID]);
                            new Cache:mRes = mysql_query(g_iHandle, q);
                            new mRows = cache_num_rows();
                            format(mutasi, sizeof(mutasi), "Sumber\tNominal\tStatus\n");
                            if (!mRows) strcat(mutasi, "Belum ada mutasi tagihan\t-\t-\n");
                            else {
                                for (new k = 0; k < mRows; k++) {
                                    new sLbl[40], amt, st;
                                    cache_get_value_name(k, "source_name", sLbl, sizeof(sLbl));
                                    cache_get_value_name_int(k, "amount", amt);
                                    cache_get_value_name_int(k, "status", st);
                                    format(mutasi, sizeof(mutasi), "%s%s\t"GREEN"%s\t%s\n", mutasi, sLbl, FormatNumber(amt),
                                        (st == 1) ? GREEN"LUNAS CASH" : ((st == 2) ? CYAN"LUNAS BANK" : ((st == 3) ? RED"BATAL" : YELLOW"UNPAID")));
                                }
                            }
                            cache_delete(mRes);
                            Dialog_Show(playerid, Dialog_None, DIALOG_STYLE_TABLIST_HEADERS, "m-Banking - Mutasi Terakhir", mutasi, "Tutup", "");
                        }
                        case 3: {
                            SetPlayerWaypoint(playerid, "Bank of Los Santos", 595.61, -1250.49, 18.29);
                            ShowKajurToast(playerid, TOAST_SUCCESS, "GPS BANK", "Rute dipasang ke Bank of Los Santos!", 3500);
                        }
                    }
                }
                case KPHONE_SCR_ADS: {
                    new idx = (r < 4) ? gKPA_AdSlot[playerid][r] : -1;
                    if (idx >= 0 && idx < KPA_MAX_ADS && gKPA_Ads[idx][kAdUsed]) {
                        gKPA_ActiveAdIdx[playerid] = idx;
                        Dialog_Show(playerid, KPAAdAction, DIALOG_STYLE_LIST,
                            sprintf("Iklan: %s (#%d)", gKPA_Ads[idx][kAdPoster], gKPA_Ads[idx][kAdPhone]),
                            GREEN"1. Chat via WhatsApp Pengiklan\n"CYAN"2. Telpon Pengiklan Sekarang",
                            "Pilih", "Tutup");
                        ShowKajurToast(playerid, TOAST_INFO, gKPA_Ads[idx][kAdPoster], gKPA_Ads[idx][kAdText], 5500);
                    }
                }
                case KPHONE_SCR_MENU: {
                    switch (r) {
                        case 0: {
                            PlayerData[playerid][pPhoneOff] = !PlayerData[playerid][pPhoneOff];
                            ShowKajurToast(playerid, TOAST_INFO, "GREEN LINE OS", PlayerData[playerid][pPhoneOff] ? "Mode Pesawat AKTIF (HP Offline)." : "Sinyal HP kembali AKTIF.", 3000);
                            KajurPhone_RefreshDynamic(playerid);
                            KajurPhoneApp_Refresh(playerid);
                        }
                        case 1: cmd_tognotif(playerid, "");
                        case 2: {
                            gKPhone_Silent[playerid] = !gKPhone_Silent[playerid];
                            ShowKajurToast(playerid, TOAST_INFO, "GREEN LINE OS", gKPhone_Silent[playerid] ? "Mode Senyap AKTIF (Pop-Out dimatikan)." : "Pop-Out & Dering HP AKTIF.", 3000);
                            KajurPhoneApp_Refresh(playerid);
                        }
                        case 3: cmd_hud(playerid, "");
                        case 4: {
                            KajurPhone_Close(playerid, true);
                            CallLocalFunction("cmd_toys", "ds", playerid, "\1");
                        }
                    }
                }
                case KPHONE_SCR_CALL: {
                    switch (r) {
                        case 0: dialog_KPhoneSOS(playerid, 1, 0, "");
                        case 1: dialog_KPhoneSOS(playerid, 1, 1, "");
                        case 2: cmd_call(playerid, "1222");
                        case 3: KajurPhoneApp_Open(playerid, KPHONE_SCR_CONTACTS);
                    }
                }
                case KPHONE_SCR_CONTACTS: {
                    new slot = (r < 4) ? gKPA_ContactSlot[playerid][r] : -1;
                    if (slot >= 0 && slot < MAX_CONTACTS && ContactData[playerid][slot][contactExists]) {
                        gKPA_ActiveContactSlot[playerid] = slot;
                        Dialog_Show(playerid, KPAContactAct, DIALOG_STYLE_LIST,
                            sprintf("Kontak: %s (#%d)", ContactData[playerid][slot][contactName], ContactData[playerid][slot][contactNumber]),
                            GREEN"1. Chat via WhatsApp\n"CYAN"2. Telpon Sekarang\n"RED"3. Hapus Kontak",
                            "Pilih", "Batal");
                    }
                }
                case KPHONE_SCR_WA_LIST: {
                    if (r < 4 && gKPA_WAListPeer[playerid][r] > 0) {
                        KPA_OpenWAChatWith(playerid, gKPA_WAListPeer[playerid][r], gKPA_WAListName[playerid][r]);
                    }
                }
                case KPHONE_SCR_WA_CHAT: {
                    if (r < 4 && gKPA_WALocValid[playerid][r]) {
                        SetPlayerWaypoint(playerid, "Lokasi WhatsApp", gKPA_WALocPos[playerid][r][0], gKPA_WALocPos[playerid][r][1], gKPA_WALocPos[playerid][r][2]);
                        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                        ShowKajurToast(playerid, TOAST_SUCCESS, "WHATSAPP GPS", "Rute GPS dipasang ke lokasi kiriman WhatsApp!", 4000);
                    }
                }
                case KPHONE_SCR_TWITTER: {
                    if (r < 3 && gKPA_TwitRowID[playerid][r] > 0) {
                        gKPA_Selected[playerid] = r;
                        KajurPhoneApp_Refresh(playerid);
                    }
                }
            }
            return 1;
        }
    }

    // 5. Bottom Footer Action Buttons
    for (new f = 0; f < 5; f++) {
        if (playertextid == gKPA_BtnFoot[playerid][f] && playertextid != PlayerText:INVALID_TEXT_DRAW) {
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            switch (scr) {
                case KPHONE_SCR_ADS: {
                    if (f == 0 && gKPA_Page[playerid] > 0) { gKPA_Page[playerid]--; KajurPhoneApp_Refresh(playerid); }
                    else if (f == 1) Dialog_Show(playerid, KPAPostAd, DIALOG_STYLE_INPUT, "Green Line OS - Pasang Iklan ($50)", WHITE"Tulis teks iklan yang ingin disiarkan ke seluruh kota:", "Pasang", "Batal");
                    else if (f == 2 && (gKPA_Page[playerid] + 1) * 4 < gKPA_AdsCount) { gKPA_Page[playerid]++; KajurPhoneApp_Refresh(playerid); }
                }
                case KPHONE_SCR_CALL: {
                    if (PlayerData[playerid][pCallLine] == INVALID_PLAYER_ID) {
                        if (f == 0) Dialog_Show(playerid, KPACallDial, DIALOG_STYLE_INPUT, "Green Line OS - Panggil Nomor", WHITE"Masukkan nomor telepon tujuan:", "Panggil", "Batal");
                    } else {
                        if (f == 0) cmd_answer(playerid, "");
                        else if (f == 1) cmd_hangup(playerid);
                    }
                }
                case KPHONE_SCR_CONTACTS: {
                    if (f == 0 && gKPA_Page[playerid] > 0) { gKPA_Page[playerid]--; KajurPhoneApp_Refresh(playerid); }
                    else if (f == 1) Dialog_Show(playerid, KPAContactAddName, DIALOG_STYLE_INPUT, "Tambah Kontak Baru", WHITE"Masukkan nama kontak yang ingin disimpan:", "Lanjut", "Batal");
                    else if (f == 2) { gKPA_Page[playerid]++; KajurPhoneApp_Refresh(playerid); }
                }
                case KPHONE_SCR_WA_LIST: {
                    if (f == 0 && gKPA_Page[playerid] > 0) { gKPA_Page[playerid]--; KajurPhoneApp_Refresh(playerid); }
                    else if (f == 1) Dialog_Show(playerid, KPAWANewChat, DIALOG_STYLE_INPUT, "WhatsApp - Chat Baru", WHITE"Masukkan nomor HP tujuan (contoh: 84265):", "Buka Chat", "Batal");
                    else if (f == 2) { gKPA_Page[playerid]++; KajurPhoneApp_Refresh(playerid); }
                }
                case KPHONE_SCR_WA_CHAT: {
                    if (f == 0) {
                        Dialog_Show(playerid, KPAWASendMsg, DIALOG_STYLE_INPUT,
                            sprintf("WhatsApp - %s", gKPA_WAPeerName[playerid]),
                            WHITE"Tulis pesan WhatsApp kamu:", "Kirim", "Batal");
                    } else if (f == 1) {
                        new Float:px, Float:py, Float:pz;
                        GetPlayerPos(playerid, px, py, pz);
                        KPA_SendWAMessage(playerid, gKPA_WAPeerNum[playerid], sprintf("[LOC:%.1f,%.1f,%.1f]", px, py, pz));
                        ShowKajurToast(playerid, TOAST_SUCCESS, "WHATSAPP SHARELOC", "Lokasi GPS kamu berhasil dikirim!", 3000);
                    } else if (f == 2) {
                        cmd_call(playerid, sprintf("%d", gKPA_WAPeerNum[playerid]));
                    }
                }
                case KPHONE_SCR_TWITTER: {
                    new selTid = gKPA_TwitRowID[playerid][gKPA_Selected[playerid]];
                    if (f == 0 && gKPA_Page[playerid] > 0) { gKPA_Page[playerid]--; gKPA_Selected[playerid] = 0; KajurPhoneApp_Refresh(playerid); }
                    else if (f == 1 && selTid > 0) KPA_ToggleTweetLike(playerid, selTid);
                    else if (f == 2 && selTid > 0) KPA_OpenTweetThread(playerid, selTid);
                    else if (f == 3) { gKPA_Page[playerid]++; gKPA_Selected[playerid] = 0; KajurPhoneApp_Refresh(playerid); }
                }
            }
            return 1;
        }
    }
    return 0;
}

// ========================= 1-SECOND TICKER (POP-OUT AUTO-DISMISS + LIVE CALL TIMER) =========================

forward KPA_SecondTick();
public KPA_SecondTick()
{
    new nowTick = GetTickCount();
    new nowSec = gettime();

    foreach (new p : Player) {
        if (!IsPlayerConnected(p)) continue;

        // 1. Auto-dismiss expired Pop-Out Mini-Phone banners
        if (gKPop_Active[p]) {
            if (gKPop_IsCall[p] && PlayerData[p][pCallLine] == INVALID_PLAYER_ID) {
                KajurPhonePop_Hide(p);
            } else if ((nowTick - gKPop_ExpireTick[p]) >= 0) {
                KajurPhonePop_Hide(p);
            }
        }

        // 2. Update live Call Duration timer on active Call Screen
        if (gKPhone_Open[p] && gKPhone_Screen[p] == KPHONE_SCR_CALL
            && PlayerData[p][pCallLine] != INVALID_PLAYER_ID
            && !PlayerData[p][pIncomingCall]
            && gKPhone_CallStartSec[p] > 0
            && gKPA_CallTimerTD[p] != PlayerText:INVALID_TEXT_DRAW)
        {
            new el = nowSec - gKPhone_CallStartSec[p];
            if (el < 0) el = 0;
            PlayerTextDrawSetString(p, gKPA_CallTimerTD[p], sprintf("~g~TERHUBUNG  %02d:%02d", el / 60, el % 60));
        }
    }
    return 1;
}

// ========================= MYSQL SCHEMA & MODULE HOOKS =========================

static KPA_EnsureTables()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_wa_messages` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `sender_num` INT NOT NULL,\
            `sender_name` VARCHAR(32) NOT NULL DEFAULT '',\
            `receiver_num` INT NOT NULL,\
            `message` VARCHAR(144) NOT NULL DEFAULT '',\
            `is_read` TINYINT NOT NULL DEFAULT 0,\
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,\
            INDEX `idx_wa_pair` (`sender_num`, `receiver_num`),\
            INDEX `idx_wa_recv` (`receiver_num`, `is_read`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_tweets` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `author_char_id` INT NOT NULL,\
            `author_handle` VARCHAR(32) NOT NULL DEFAULT '',\
            `content` VARCHAR(144) NOT NULL DEFAULT '',\
            `likes` INT NOT NULL DEFAULT 0,\
            `replies` INT NOT NULL DEFAULT 0,\
            `parent_id` INT NOT NULL DEFAULT 0,\
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,\
            INDEX `idx_twit_parent` (`parent_id`, `id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_tweet_likes` (\
            `tweet_id` INT NOT NULL,\
            `char_id` INT NOT NULL,\
            PRIMARY KEY (`tweet_id`, `char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KPA_EnsureTables();
    if (gKPA_TickTimer != -1) KillTimer(gKPA_TickTimer);
    gKPA_TickTimer = SetTimer("KPA_SecondTick", 1000, true);
    print("[Green Line Module] Green Line OS v2.0 App Suite (WhatsApp, Twitter/X, Call, Bank, Ads, Menu, Pop-Out) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKPA_Count[playerid] = 0;
    for (new i = 0; i < KPA_MAX_PTD; i++) gKPA_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKPA_BtnBack[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPA_BtnHeadAct[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPA_CallTimerTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new r = 0; r < 5; r++) {
        gKPA_BtnRow[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
        gKPA_BtnFoot[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
    }
    gKPA_BtnTab[playerid][0] = PlayerText:INVALID_TEXT_DRAW;
    gKPA_BtnTab[playerid][1] = PlayerText:INVALID_TEXT_DRAW;

    gKPop_Count[playerid] = 0;
    for (new i = 0; i < KPOP_MAX_PTD; i++) gKPop_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKPop_Active[playerid] = false;
    gKPop_IsCall[playerid] = false;
    gKPop_ExpireTick[playerid] = 0;

    gKPA_Page[playerid] = 0;
    gKPA_Selected[playerid] = 0;
    gKPA_WAPeerNum[playerid] = 0;
    gKPA_WAPeerName[playerid][0] = EOS;
    gKPA_TwitTab[playerid] = 0;
    gKPA_TwitLastPost[playerid] = 0;
    gKPA_ActiveReplyTweet[playerid] = 0;
    gKPA_ActiveContactSlot[playerid] = -1;
    gKPA_ActiveAdIdx[playerid] = -1;
    gKPA_TransferTick[playerid] = 0;
    gKPA_AdTick[playerid] = 0;
    gKPA_MsgTick[playerid] = 0;
    gKPA_ReplyTick[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KPA_Destroy(playerid);
    KajurPhonePop_Hide(playerid);
    return 1;
}
