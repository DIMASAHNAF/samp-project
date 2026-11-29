/*==============================================================================
    Kajur Roleplay - Character Profile Bento Dashboard & 3D Vehicle Garage UI
    (#9 Character Stats / Profil Card | #11 Garage / Daftar Kendaraan 3D)
    + Centralized KajurSuite_CloseOthers Coordinator
    Developer: hotwill
    Module: modules/kajur/profile_garage_ui.pwn

    Distinctive Kajur Visual Craftsmanship (Anti-AI-Slop):
      - #9 Character Profile Bento Card: Rounded Midnight-Navy dashboard with
        Stacked 3-Layer Circular Avatar Medallion + Live 3D Skin + Emerald
        Online Status Dot tucked on the avatar rim + Glowing Level EXP Bar +
        2 Glass Bento Wells + 1-Tap Quick Jump Pills (e-KTP | SIM | GARASI | GAJI)!
      - #11 3D Vehicle Garage Gallery: 2x2 Clickable 3D Painted Vehicle Cards
        with glowing circular status dots (Spawned/Garasi/Asuransi/Impound) +
        Right Stacked Circular 3D Spotlight + 1-Tap [LACAK GPS | KUNCI | STNK]!
      - Zero idle PlayerTextDraws (100% lazy create-on-open, destroy-on-close!)
==============================================================================*/

#if defined _KAJUR_PROFGARAGE_INC
    #endinput
#endif
#define _KAJUR_PROFGARAGE_INC

// ==================== #9 CHARACTER PROFILE BENTO GLOBALS ====================
#define KSTAT_MAX_G     34
static Text:gKStat_G[KSTAT_MAX_G];
static gKStat_GCount = 0;
static Text:gKStat_BtnClose;
static Text:gKStat_BtnJump[4]; // e-KTP | SIM | GARASI | GAJI
static bool:gKStat_GCreated = false;

static PlayerText:gKStat_PTD_Skin3D[MAX_PLAYERS];
static PlayerText:gKStat_PTD_Name[MAX_PLAYERS];
static PlayerText:gKStat_PTD_ExpFill[MAX_PLAYERS];
static PlayerText:gKStat_PTD_ExpTxt[MAX_PLAYERS];
static PlayerText:gKStat_PTD_FinL[MAX_PLAYERS];
static PlayerText:gKStat_PTD_FinR[MAX_PLAYERS];
static PlayerText:gKStat_PTD_CharL[MAX_PLAYERS];
static PlayerText:gKStat_PTD_CharR[MAX_PLAYERS];

static bool:gKStat_Open[MAX_PLAYERS] = {false, ...};
static gKStat_Target[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gKStat_OpenTick[MAX_PLAYERS] = {0, ...};

// ==================== #11 3D VEHICLE GARAGE GALLERY GLOBALS ====================
#define KGAR_PAGE_SLOTS     4
#define KGAR_MAX_OWNED      12
#define KGAR_MAX_G          28

static Text:gKGar_G[KGAR_MAX_G];
static gKGar_GCount = 0;
static Text:gKGar_BtnClose;
static Text:gKGar_BtnGPS;
static Text:gKGar_BtnLock;
static Text:gKGar_BtnSTNK;
static Text:gKGar_BtnPage;
static bool:gKGar_GCreated = false;

static PlayerText:gKGar_PTD_Sub[MAX_PLAYERS];
static PlayerText:gKGar_PTD_Card3D[MAX_PLAYERS][KGAR_PAGE_SLOTS];
static PlayerText:gKGar_PTD_CardDot[MAX_PLAYERS][KGAR_PAGE_SLOTS];
static PlayerText:gKGar_PTD_CardLbl[MAX_PLAYERS][KGAR_PAGE_SLOTS];
static PlayerText:gKGar_PTD_Spot3D[MAX_PLAYERS];
static PlayerText:gKGar_PTD_SpotInfo[MAX_PLAYERS];

static bool:gKGar_Open[MAX_PLAYERS] = {false, ...};
static gKGar_List[MAX_PLAYERS][KGAR_MAX_OWNED];
static gKGar_Total[MAX_PLAYERS] = {0, ...};
static gKGar_Page[MAX_PLAYERS] = {0, ...};
static gKGar_SelIdx[MAX_PLAYERS] = {0, ...};
static gKGar_OpenTick[MAX_PLAYERS] = {0, ...};

// ==================== SHAPE HELPERS ====================

static KP_AddSpr(Text:arr[], &cnt, maxc, Float:x, Float:y, Float:w, Float:h, const tex[], col)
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

static KP_AddTxt(Text:arr[], &cnt, maxc, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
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
//   CENTRALIZED SUITE COORDINATOR (Zero Overlapping UIs!)
//   exceptId: 1=Doc, 2=Bank, 3=Fuel, 4=Pay, 5=Shop, 6=Showroom, 7=Stats, 8=Garage
// ==============================================================================

forward KajurSuite_CloseOthers(playerid, exceptId);
public KajurSuite_CloseOthers(playerid, exceptId)
{
    if (g_KajurInvOpen[playerid])    KajurInv_Close(playerid, false);
    if (g_KajurPhoneOpen[playerid])  CallLocalFunction("KajurPhone_ForceClose", "d", playerid);
    if (g_KajurRadialOpen[playerid]) CallLocalFunction("KajurRadial_Close", "dd", playerid, 0);

    if (exceptId != 1) CallLocalFunction("KajurDoc_Close", "dd", playerid, 0);
    if (exceptId != 2) CallLocalFunction("KajurBank_Close", "dd", playerid, 0);
    if (exceptId != 3) CallLocalFunction("KajurFuel_Close", "dd", playerid, 0);
    if (exceptId != 4) CallLocalFunction("KajurPay_Close", "dd", playerid, 0);
    if (exceptId != 5) CallLocalFunction("KajurShop_Close", "dd", playerid, 0);
    if (exceptId != 6) CallLocalFunction("KajurShow_Close", "dd", playerid, 0);
    if (exceptId != 7 && gKStat_Open[playerid]) KajurStats_Close(playerid, false);
    if (exceptId != 8 && gKGar_Open[playerid])  KajurGarage_Close(playerid, false);
    if (exceptId != 9 && g_KajurTabletOpen[playerid]) CallLocalFunction("KajurTab_Close", "dd", playerid, 0);
    if (exceptId != 10 && g_KajurGarkotOpen[playerid]) CallLocalFunction("KajurGarkot_Close", "dd", playerid, 0);
    if (exceptId != 11 && g_KajurFacUIOpen[playerid])  CallLocalFunction("KajurFacUI_Close", "dd", playerid, 0);
    if (exceptId != 12) CallLocalFunction("GLRadioHT_Close", "dd", playerid, 0);
    if (exceptId != 13) CallLocalFunction("GLStock_ForceClose", "dd", playerid, 0);
    if (exceptId != 14) CallLocalFunction("GLAtmHack_ForceClose", "dd", playerid, 0);
    if (exceptId != 15) CallLocalFunction("KajurProg_CloseUI", "dd", playerid, 0);
    if (exceptId != 16) CallLocalFunction("KajurVehStor_Close", "dd", playerid, 0);
    return 1;
}

static KPG_SanitizeTD(const src[], dest[], maxlen)
{
    new j = 0, len = strlen(src);
    for (new i = 0; i < len && j < maxlen - 1; i++) {
        if (src[i] == '{' && i + 7 < len && src[i + 7] == '}') { i += 7; continue; }
        new c = src[i];
        if (c == '~' || c == '|' || c == '%' || c == '\r' || c == '\n') c = ' ';
        else if (c < 32 || c > 126) c = ' ';
        dest[j++] = c;
    }
    dest[j] = EOS;
    if (j == 0) format(dest, maxlen, "-");
    return 1;
}

// ==============================================================================
//   #9 CHARACTER PROFILE BENTO DASHBOARD
// ==============================================================================

static KStat_CreateGlobal()
{
    if (gKStat_GCreated) return 1;
    gKStat_GCount = 0;

    new const colRim   = 0x0E2B19F0;
    new const colBg    = 0x07120BF6;
    new const colBento = 0x0E2B19EE;

    // 1. Rounded Main Dashboard Frame (x=114..526, y=98..354)
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 110.0,  94.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 504.0,  94.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 110.0, 330.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 504.0, 330.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 123.0,  98.0, 394.0, 256.0, "LD_SPAC:white", colRim);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 114.0, 108.0, 412.0, 236.0, "LD_SPAC:white", colRim);

    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 113.0,  97.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 505.0,  97.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 113.0, 331.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 505.0, 331.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 124.0, 100.0, 392.0, 252.0, "LD_SPAC:white", colBg);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 116.0, 109.0, 408.0, 234.0, "LD_SPAC:white", colBg);

    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 126.0, 102.0, 388.0, 2.5, "LD_SPAC:white", 0x22E617FF);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 126.0, 130.0, 388.0, 1.0, "LD_SPAC:white", 0x52FF2E44);
    KP_AddTxt(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 130.0, 109.0, "PROFIL KARAKTER  ~g~~h~GREEN LINE", 2, 0.21, 0.98, 1, 0xF2FFF0FF);

    // 2. Left Profile Column Well + Stacked 3-Layer Circular Avatar Medallion (cx=184, cy=186)
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 126.0, 139.0, 116.0, 200.0, "LD_SPAC:white", colBento);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 142.0, 144.0,  84.0,  90.0, "LD_POOL:ball", 0x52FF2E55);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 146.5, 148.8,  75.0,  80.4, "LD_POOL:ball", 0x0E2B19F2);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 151.0, 153.6,  66.0,  70.8, "LD_POOL:ball", 0x07120BFF);

    // Signature Emerald Online Status Dot tucked on Bottom-Right Rim of Circular Avatar!
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 206.0, 212.0, 14.0, 15.0, "LD_POOL:ball", 0x07120BFF);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 208.5, 214.6,  9.0,  9.8, "LD_POOL:ball", 0x22C55EFF);

    // EXP Bar Track inside Left Column (x=136..232, y=268)
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 136.0, 268.0, 96.0, 5.5, "LD_SPAC:white", 0x12261AE8);

    // 3. Right Two Bento Glass Cards (Top: FINANSIAL & ASET, Bottom: IDENTITAS & KARIR)
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 250.0, 139.0, 264.0, 95.0, "LD_SPAC:white", colBento);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 250.0, 139.0,   2.8, 95.0, "LD_SPAC:white", 0x22E617FF);
    KP_AddTxt(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 259.0, 144.0, "FINANSIAL & ASET", 2, 0.145, 0.72, 1, 0x8EFF78FF);

    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 250.0, 241.0, 264.0, 98.0, "LD_SPAC:white", colBento);
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 250.0, 241.0,   2.8, 98.0, "LD_SPAC:white", 0x52FF2EFF);
    KP_AddTxt(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 259.0, 246.0, "IDENTITAS & KARAKTER", 2, 0.145, 0.72, 1, 0x8EFF78FF);

    // 4. Quick Jump Mini-Pills at Bottom of Left Column (e-KTP | SIM | GARASI | GAJI)
    static const jLbl[4][8] = { "e-KTP", "SIM", "GARASI", "GAJI" };
    for (new j = 0; j < 4; j++) {
        new Float:jx = (j % 2 == 0) ? 156.0 : 212.0;
        new Float:jy = (j / 2 == 0) ? 290.0 : 314.0;
        gKStat_BtnJump[j] = TextDrawCreate(jx, jy, jLbl[j]);
        TextDrawFont(gKStat_BtnJump[j], 2);
        TextDrawLetterSize(gKStat_BtnJump[j], 0.130, 0.68);
        TextDrawTextSize(gKStat_BtnJump[j], 14.0, 48.0);
        TextDrawAlignment(gKStat_BtnJump[j], 2);
        TextDrawColor(gKStat_BtnJump[j], 0xE6FFE0FF);
        TextDrawUseBox(gKStat_BtnJump[j], 1);
        TextDrawBoxColor(gKStat_BtnJump[j], 0x0E2B19EE);
        TextDrawSetOutline(gKStat_BtnJump[j], 0);
        TextDrawSetShadow(gKStat_BtnJump[j], 0);
        TextDrawSetProportional(gKStat_BtnJump[j], 1);
        TextDrawSetSelectable(gKStat_BtnJump[j], 1);
    }

    // 5. Floating Circular Close Medallion (X)
    KP_AddSpr(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 506.0, 93.0, 24.0, 26.0, "LD_POOL:ball", 0x52FF2EC0);
    gKStat_BtnClose = TextDrawCreate(508.0, 95.2, "LD_POOL:ball");
    TextDrawFont(gKStat_BtnClose, 4);
    TextDrawTextSize(gKStat_BtnClose, 20.0, 21.6);
    TextDrawColor(gKStat_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKStat_BtnClose, 1);
    KP_AddTxt(gKStat_G, gKStat_GCount, KSTAT_MAX_G, 518.0, 101.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    gKStat_GCreated = true;
    return 1;
}

forward KajurStats_Close(playerid, bool:cancelSelect);
public KajurStats_Close(playerid, bool:cancelSelect)
{
    if (!gKStat_Open[playerid]) return 0;

    for (new i = 0; i < gKStat_GCount; i++) TextDrawHideForPlayer(playerid, gKStat_G[i]);
    TextDrawHideForPlayer(playerid, gKStat_BtnClose);
    for (new j = 0; j < 4; j++) TextDrawHideForPlayer(playerid, gKStat_BtnJump[j]);

    if (gKStat_PTD_Skin3D[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKStat_PTD_Skin3D[playerid]);  gKStat_PTD_Skin3D[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKStat_PTD_Name[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKStat_PTD_Name[playerid]);    gKStat_PTD_Name[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKStat_PTD_ExpFill[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKStat_PTD_ExpFill[playerid]); gKStat_PTD_ExpFill[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKStat_PTD_ExpTxt[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKStat_PTD_ExpTxt[playerid]);  gKStat_PTD_ExpTxt[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKStat_PTD_FinL[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKStat_PTD_FinL[playerid]);    gKStat_PTD_FinL[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKStat_PTD_FinR[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKStat_PTD_FinR[playerid]);    gKStat_PTD_FinR[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKStat_PTD_CharL[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKStat_PTD_CharL[playerid]);   gKStat_PTD_CharL[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKStat_PTD_CharR[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKStat_PTD_CharR[playerid]);   gKStat_PTD_CharR[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    gKStat_Open[playerid] = false;
    gKStat_Target[playerid] = INVALID_PLAYER_ID;
    g_KajurSuiteUIOpen[playerid] = false;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurStats_Open(playerid, targetid);
public KajurStats_Open(playerid, targetid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || !IsPlayerConnected(targetid) || !SQL_IsCharacterLogged(targetid)) return 0;
    if (!gKStat_GCreated) KStat_CreateGlobal();

    KajurSuite_CloseOthers(playerid, 7);
    if (gKStat_Open[playerid]) KajurStats_Close(playerid, false);

    gKStat_Open[playerid] = true;
    gKStat_Target[playerid] = targetid;
    g_KajurSuiteUIOpen[playerid] = true;
    gKStat_OpenTick[playerid] = GetTickCount();
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKStat_GCount; i++) TextDrawShowForPlayer(playerid, gKStat_G[i]);
    TextDrawShowForPlayer(playerid, gKStat_BtnClose);
    if (playerid == targetid) {
        for (new j = 0; j < 4; j++) TextDrawShowForPlayer(playerid, gKStat_BtnJump[j]);
    }

    // 3D Character Skin inside Stacked Circular Medallion
    gKStat_PTD_Skin3D[playerid] = CreatePlayerTextDraw(playerid, 150.0, 152.0, "_");
    PlayerTextDrawFont(playerid, gKStat_PTD_Skin3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKStat_PTD_Skin3D[playerid], 68.0, 74.0);
    PlayerTextDrawColor(playerid, gKStat_PTD_Skin3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKStat_PTD_Skin3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewModel(playerid, gKStat_PTD_Skin3D[playerid], GetPlayerSkin(targetid));
    PlayerTextDrawSetPreviewRot(playerid, gKStat_PTD_Skin3D[playerid], -4.0, 0.0, -18.0, 0.90);

    new vipTier = Inventory_GetVipTier(targetid);
    new vipLbl[16];
    if (vipTier > 0) format(vipLbl, sizeof(vipLbl), "~y~VIP TIER %d", vipTier);
    else format(vipLbl, sizeof(vipLbl), "~w~WARGA REGULER");

    gKStat_PTD_Name[playerid] = CreatePlayerTextDraw(playerid, 184.0, 238.0, sprintf("~w~%s~n~~g~~h~LV %d  ~w~-  %s", ReturnName(targetid, 0), PlayerData[targetid][pScore], vipLbl));
    PlayerTextDrawFont(playerid, gKStat_PTD_Name[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKStat_PTD_Name[playerid], 0.135, 0.68);
    PlayerTextDrawAlignment(playerid, gKStat_PTD_Name[playerid], 2);
    PlayerTextDrawColor(playerid, gKStat_PTD_Name[playerid], 0xF2FFF0FF);
    PlayerTextDrawSetOutline(playerid, gKStat_PTD_Name[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKStat_PTD_Name[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKStat_PTD_Name[playerid], 1);

    new reqExp = PlayerData[targetid][pScore] * 4;
    if (reqExp < 4) reqExp = 4;
    new Float:pct = float(PlayerData[targetid][pPlayingHours]) / float(reqExp);
    if (pct > 1.0) pct = 1.0;
    if (pct < 0.05) pct = 0.05;

    gKStat_PTD_ExpFill[playerid] = CreatePlayerTextDraw(playerid, 136.0, 268.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKStat_PTD_ExpFill[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKStat_PTD_ExpFill[playerid], 96.0 * pct, 5.5);
    PlayerTextDrawColor(playerid, gKStat_PTD_ExpFill[playerid], 0x52FF2EFF);

    gKStat_PTD_ExpTxt[playerid] = CreatePlayerTextDraw(playerid, 184.0, 276.0, sprintf("EXP: ~g~~h~%d / %d  ~w~(%dh %dm)", PlayerData[targetid][pPlayingHours], reqExp, PlayerData[targetid][pHour], PlayerData[targetid][pMinute]));
    PlayerTextDrawFont(playerid, gKStat_PTD_ExpTxt[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKStat_PTD_ExpTxt[playerid], 0.120, 0.60);
    PlayerTextDrawAlignment(playerid, gKStat_PTD_ExpTxt[playerid], 2);
    PlayerTextDrawColor(playerid, gKStat_PTD_ExpTxt[playerid], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKStat_PTD_ExpTxt[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKStat_PTD_ExpTxt[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKStat_PTD_ExpTxt[playerid], 1);

    // Top Bento Card: Finansial & Aset (2 columns)
    new finL[220], finR[220];
    format(finL, sizeof(finL),
        "~g~~h~UANG TUNAI~n~~g~%s~n~~n~~g~~h~NO. REKENING~n~~w~#%d~n~~n~~g~~h~SLOT KENDARAAN~n~~w~%d / %d Unit",
        FormatNumber(GetMoney(targetid)), PlayerData[targetid][pRekening], Vehicle_GetCount(targetid), GetPlayerVehicle(targetid));
    format(finR, sizeof(finR),
        "~g~~h~SALDO BANK~n~~g~%s~n~~n~~g~~h~NO. HP & PULSA~n~~w~#%d ~w~(%d)~n~~n~~g~~h~TAS & GOLD~n~~w~%d/%d Slot  ~y~%dG",
        FormatNumber(PlayerData[targetid][pBankMoney]), PlayerData[targetid][pPhone], Inventory_Count(targetid, "PhoneCredits"),
        Inventory_Items(targetid), Inventory_GetMaxSlots(targetid), PlayerData[targetid][pGold]);

    gKStat_PTD_FinL[playerid] = CreatePlayerTextDraw(playerid, 259.0, 159.0, finL);
    PlayerTextDrawFont(playerid, gKStat_PTD_FinL[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKStat_PTD_FinL[playerid], 0.145, 0.74);
    PlayerTextDrawColor(playerid, gKStat_PTD_FinL[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKStat_PTD_FinL[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKStat_PTD_FinL[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKStat_PTD_FinL[playerid], 1);

    gKStat_PTD_FinR[playerid] = CreatePlayerTextDraw(playerid, 388.0, 159.0, finR);
    PlayerTextDrawFont(playerid, gKStat_PTD_FinR[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKStat_PTD_FinR[playerid], 0.145, 0.74);
    PlayerTextDrawColor(playerid, gKStat_PTD_FinR[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKStat_PTD_FinR[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKStat_PTD_FinR[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKStat_PTD_FinR[playerid], 1);

    // Bottom Bento Card: Identitas & Karakter (2 columns)
    new facStr[24], cleanOrigin[32], cleanRank[32];
    if (PlayerData[targetid][pFaction] != -1) KPG_SanitizeTD(GetInitials(Faction_GetName(targetid)), facStr, sizeof(facStr));
    else format(facStr, sizeof(facStr), "Sipil");
    KPG_SanitizeTD(PlayerData[targetid][pOrigin], cleanOrigin, sizeof(cleanOrigin));
    KPG_SanitizeTD(Faction_GetRank(targetid), cleanRank, sizeof(cleanRank));

    new charL[220], charR[220];
    format(charL, sizeof(charL),
        "~g~~h~PEKERJAAN~n~~w~%s~n~~n~~g~~h~GENDER / ASAL~n~~w~%s - %s~n~~n~~g~~h~HEALTH / ARMOUR~n~~r~%.0f HP  ~g~~h~%.0f AP",
        GetPlayerJobName(targetid), (PlayerData[targetid][pGender] == 2) ? "Wanita" : "Pria", cleanOrigin,
        ReturnHealth2(targetid), ReturnArmour2(targetid));
    format(charR, sizeof(charR),
        "~g~~h~FAKSI / PANGKAT~n~~w~%s (%s)~n~~n~~g~~h~TANGGAL LAHIR~n~~w~%s~n~~n~~g~~h~STORY / WARN~n~%s  ~r~%d/20",
        facStr, cleanRank, PlayerData[targetid][pBirthdate],
        PlayerData[targetid][pStory] ? "~g~Accepted" : "~r~None", PlayerData[targetid][pWarnings]);

    gKStat_PTD_CharL[playerid] = CreatePlayerTextDraw(playerid, 259.0, 261.0, charL);
    PlayerTextDrawFont(playerid, gKStat_PTD_CharL[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKStat_PTD_CharL[playerid], 0.145, 0.74);
    PlayerTextDrawColor(playerid, gKStat_PTD_CharL[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKStat_PTD_CharL[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKStat_PTD_CharL[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKStat_PTD_CharL[playerid], 1);

    gKStat_PTD_CharR[playerid] = CreatePlayerTextDraw(playerid, 388.0, 261.0, charR);
    PlayerTextDrawFont(playerid, gKStat_PTD_CharR[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKStat_PTD_CharR[playerid], 0.145, 0.74);
    PlayerTextDrawColor(playerid, gKStat_PTD_CharR[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKStat_PTD_CharR[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKStat_PTD_CharR[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKStat_PTD_CharR[playerid], 1);

    PlayerTextDrawShow(playerid, gKStat_PTD_Skin3D[playerid]);
    PlayerTextDrawShow(playerid, gKStat_PTD_Name[playerid]);
    PlayerTextDrawShow(playerid, gKStat_PTD_ExpFill[playerid]);
    PlayerTextDrawShow(playerid, gKStat_PTD_ExpTxt[playerid]);
    PlayerTextDrawShow(playerid, gKStat_PTD_FinL[playerid]);
    PlayerTextDrawShow(playerid, gKStat_PTD_FinR[playerid]);
    PlayerTextDrawShow(playerid, gKStat_PTD_CharL[playerid]);
    PlayerTextDrawShow(playerid, gKStat_PTD_CharR[playerid]);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ==============================================================================
//   #11 3D VEHICLE GARAGE GALLERY (/myveh, /garasi)
// ==============================================================================

static KGar_CreateGlobal()
{
    if (gKGar_GCreated) return 1;
    gKGar_GCount = 0;

    new const colRim = 0x0E2B19F0;
    new const colBg  = 0x07120BF6;

    // 1. Rounded Main Gallery Frame (x=114..526, y=102..348)
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 110.0,  98.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 504.0,  98.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 110.0, 324.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 504.0, 324.0, 26.0, 28.0, "LD_BEAT:chit", colRim);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 123.0, 102.0, 394.0, 246.0, "LD_SPAC:white", colRim);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 114.0, 112.0, 412.0, 226.0, "LD_SPAC:white", colRim);

    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 113.0, 101.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 505.0, 101.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 113.0, 325.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 505.0, 325.0, 22.0, 24.0, "LD_BEAT:chit", colBg);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 124.0, 104.0, 392.0, 242.0, "LD_SPAC:white", colBg);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 116.0, 113.0, 408.0, 224.0, "LD_SPAC:white", colBg);

    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 126.0, 106.0, 388.0, 2.5, "LD_SPAC:white", 0x22E617FF);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 126.0, 134.0, 388.0, 1.0, "LD_SPAC:white", 0x52FF2E44);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 356.0, 142.0,   1.2, 192.0, "LD_SPAC:white", 0x52FF2E33);
    KP_AddTxt(gKGar_G, gKGar_GCount, KGAR_MAX_G, 130.0, 113.0, "GARASI KENDARAAN  ~g~~h~GREEN LINE", 2, 0.20, 0.94, 1, 0xF2FFF0FF);

    // 2. Right Stacked 3-Layer Circular Vehicle Spotlight Medallion (cx=438, cy=182)
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 398.0, 142.0, 80.0, 86.0, "LD_POOL:ball", 0x52FF2E48);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 402.5, 146.8, 71.0, 76.4, "LD_POOL:ball", 0x0E2B19F0);
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 407.0, 151.6, 62.0, 66.8, "LD_POOL:ball", 0x07120BFF);

    // 3. Right Action Buttons (LACAK GPS | KUNCI | LIHAT STNK | HALAMAN >)
    gKGar_BtnGPS = TextDrawCreate(401.0, 294.0, "LACAK GPS");
    TextDrawFont(gKGar_BtnGPS, 2);
    TextDrawLetterSize(gKGar_BtnGPS, 0.145, 0.76);
    TextDrawTextSize(gKGar_BtnGPS, 15.0, 68.0);
    TextDrawAlignment(gKGar_BtnGPS, 2);
    TextDrawColor(gKGar_BtnGPS, 0xFFFFFFFF);
    TextDrawUseBox(gKGar_BtnGPS, 1);
    TextDrawBoxColor(gKGar_BtnGPS, 0x16B81AF8);
    TextDrawSetOutline(gKGar_BtnGPS, 0);
    TextDrawSetShadow(gKGar_BtnGPS, 0);
    TextDrawSetProportional(gKGar_BtnGPS, 1);
    TextDrawSetSelectable(gKGar_BtnGPS, 1);

    gKGar_BtnLock = TextDrawCreate(476.0, 294.0, "KUNCI");
    TextDrawFont(gKGar_BtnLock, 2);
    TextDrawLetterSize(gKGar_BtnLock, 0.145, 0.76);
    TextDrawTextSize(gKGar_BtnLock, 15.0, 68.0);
    TextDrawAlignment(gKGar_BtnLock, 2);
    TextDrawColor(gKGar_BtnLock, 0xE6FFE0FF);
    TextDrawUseBox(gKGar_BtnLock, 1);
    TextDrawBoxColor(gKGar_BtnLock, 0x0E2B19EE);
    TextDrawSetOutline(gKGar_BtnLock, 0);
    TextDrawSetShadow(gKGar_BtnLock, 0);
    TextDrawSetProportional(gKGar_BtnLock, 1);
    TextDrawSetSelectable(gKGar_BtnLock, 1);

    gKGar_BtnSTNK = TextDrawCreate(401.0, 318.0, "LIHAT STNK");
    TextDrawFont(gKGar_BtnSTNK, 2);
    TextDrawLetterSize(gKGar_BtnSTNK, 0.145, 0.76);
    TextDrawTextSize(gKGar_BtnSTNK, 15.0, 68.0);
    TextDrawAlignment(gKGar_BtnSTNK, 2);
    TextDrawColor(gKGar_BtnSTNK, 0xE6FFE0FF);
    TextDrawUseBox(gKGar_BtnSTNK, 1);
    TextDrawBoxColor(gKGar_BtnSTNK, 0x14532DEE);
    TextDrawSetOutline(gKGar_BtnSTNK, 0);
    TextDrawSetShadow(gKGar_BtnSTNK, 0);
    TextDrawSetProportional(gKGar_BtnSTNK, 1);
    TextDrawSetSelectable(gKGar_BtnSTNK, 1);

    gKGar_BtnPage = TextDrawCreate(476.0, 318.0, "HALAMAN >");
    TextDrawFont(gKGar_BtnPage, 2);
    TextDrawLetterSize(gKGar_BtnPage, 0.145, 0.76);
    TextDrawTextSize(gKGar_BtnPage, 15.0, 68.0);
    TextDrawAlignment(gKGar_BtnPage, 2);
    TextDrawColor(gKGar_BtnPage, 0xC2FFB5FF);
    TextDrawUseBox(gKGar_BtnPage, 1);
    TextDrawBoxColor(gKGar_BtnPage, 0x0E2B19EE);
    TextDrawSetOutline(gKGar_BtnPage, 0);
    TextDrawSetShadow(gKGar_BtnPage, 0);
    TextDrawSetProportional(gKGar_BtnPage, 1);
    TextDrawSetSelectable(gKGar_BtnPage, 1);

    // Floating Circular Close Medallion (X)
    KP_AddSpr(gKGar_G, gKGar_GCount, KGAR_MAX_G, 506.0, 97.0, 24.0, 26.0, "LD_POOL:ball", 0x52FF2EC0);
    gKGar_BtnClose = TextDrawCreate(508.0, 99.2, "LD_POOL:ball");
    TextDrawFont(gKGar_BtnClose, 4);
    TextDrawTextSize(gKGar_BtnClose, 20.0, 21.6);
    TextDrawColor(gKGar_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKGar_BtnClose, 1);
    KP_AddTxt(gKGar_G, gKGar_GCount, KGAR_MAX_G, 518.0, 105.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    gKGar_GCreated = true;
    return 1;
}

static KGar_Refresh(playerid)
{
    if (!gKGar_Open[playerid]) return 0;

    new total = gKGar_Total[playerid];
    new start = gKGar_Page[playerid] * KGAR_PAGE_SLOTS;
    if (start >= total && total > 0) {
        gKGar_Page[playerid] = 0;
        start = 0;
    }

    PlayerTextDrawSetString(playerid, gKGar_PTD_Sub[playerid], sprintf("UNIT: ~g~~h~%d / %d", total, GetPlayerVehicle(playerid)));
    PlayerTextDrawShow(playerid, gKGar_PTD_Sub[playerid]);

    for (new s = 0; s < KGAR_PAGE_SLOTS; s++) {
        new idx = start + s;
        if (idx < total) {
            new vid = gKGar_List[playerid][idx];
            new mdl = VehicleData[vid][cModel];
            new dotCol = 0x22C55EFF; // Spawned green
            new statTxt[16];
            if (VehicleData[vid][cInsideInsurance]) { dotCol = 0xF59E0BFF; format(statTxt, sizeof(statTxt), "~y~ASURANSI"); }
            else if (VehicleData[vid][cImpounded] != -1) { dotCol = 0xEF4444FF; format(statTxt, sizeof(statTxt), "~r~IMPOUND"); }
            else if (VehicleData[vid][cDespawn] == 1) { dotCol = 0x52FF2EFF; format(statTxt, sizeof(statTxt), "~g~~h~GARKOT"); }
            else if (IsVehicleOnGarage(vid)) { dotCol = 0x52FF2EFF; format(statTxt, sizeof(statTxt), "~g~~h~GARASI"); }
            else { dotCol = 0x22C55EFF; format(statTxt, sizeof(statTxt), "~g~SPAWNED"); }

            PlayerTextDrawSetPreviewModel(playerid, gKGar_PTD_Card3D[playerid][s], mdl);
            PlayerTextDrawSetPreviewVehCol(playerid, gKGar_PTD_Card3D[playerid][s], VehicleData[vid][cColor1], VehicleData[vid][cColor2]);
            PlayerTextDrawBackgroundColor(playerid, gKGar_PTD_Card3D[playerid][s], (idx == gKGar_SelIdx[playerid]) ? 0x16B81AA8 : 0x0E2B19E8);
            PlayerTextDrawSetSelectable(playerid, gKGar_PTD_Card3D[playerid][s], 1);
            PlayerTextDrawShow(playerid, gKGar_PTD_Card3D[playerid][s]);

            PlayerTextDrawColor(playerid, gKGar_PTD_CardDot[playerid][s], dotCol);
            PlayerTextDrawShow(playerid, gKGar_PTD_CardDot[playerid][s]);

            PlayerTextDrawSetString(playerid, gKGar_PTD_CardLbl[playerid][s], sprintf("~w~%s~n~%s  ~w~%s", GetVehicleNameByModel(mdl), statTxt, VehicleData[vid][cPlate]));
            PlayerTextDrawShow(playerid, gKGar_PTD_CardLbl[playerid][s]);
        } else {
            PlayerTextDrawHide(playerid, gKGar_PTD_Card3D[playerid][s]);
            PlayerTextDrawHide(playerid, gKGar_PTD_CardDot[playerid][s]);
            PlayerTextDrawHide(playerid, gKGar_PTD_CardLbl[playerid][s]);
        }
    }

    if (total > 0) {
        new sel = gKGar_SelIdx[playerid];
        if (sel < 0 || sel >= total) sel = 0;
        gKGar_SelIdx[playerid] = sel;
        new vid = gKGar_List[playerid][sel];

        PlayerTextDrawSetPreviewModel(playerid, gKGar_PTD_Spot3D[playerid], VehicleData[vid][cModel]);
        PlayerTextDrawSetPreviewVehCol(playerid, gKGar_PTD_Spot3D[playerid], VehicleData[vid][cColor1], VehicleData[vid][cColor2]);
        PlayerTextDrawShow(playerid, gKGar_PTD_Spot3D[playerid]);

        new Float:vx, Float:vy, Float:vz, Float:vhp = 1000.0, Float:vfuel = 100.0;
        new locStr[32];
        if (IsValidVehicle(VehicleData[vid][cVehicle]) && VehicleData[vid][cDespawn] == 0) {
            GetVehiclePos(VehicleData[vid][cVehicle], vx, vy, vz);
            GetVehicleHealth(VehicleData[vid][cVehicle], vhp);
            vfuel = CoreVehicles[VehicleData[vid][cVehicle]][vehFuel];
            format(locStr, sizeof(locStr), "%s (%.0fm)", GetLocation(vx, vy, vz), GetPlayerDistanceFromPoint(playerid, vx, vy, vz));
        } else {
            format(locStr, sizeof(locStr), "Tersimpan / Tidak Spawn");
        }

        PlayerTextDrawSetString(playerid, gKGar_PTD_SpotInfo[playerid],
            sprintf("~g~~h~%s ~w~(%s)~n~~w~BBM: ~g~~h~%.0f%%  ~w~- ~w~HP: ~g~%.0f%%~n~~w~Asuransi: ~y~%d Thn  ~w~- %s~n~~w~%s",
            GetVehicleNameByModel(VehicleData[vid][cModel]), VehicleData[vid][cPlate],
            vfuel, (vhp / 10.0), VehicleData[vid][cInsurance],
            VehicleData[vid][cLocked] ? "~r~LOCKED" : "~g~UNLOCK", locStr));
        PlayerTextDrawShow(playerid, gKGar_PTD_SpotInfo[playerid]);
    } else {
        PlayerTextDrawHide(playerid, gKGar_PTD_Spot3D[playerid]);
        PlayerTextDrawSetString(playerid, gKGar_PTD_SpotInfo[playerid], "~w~Kamu belum memiliki~n~kendaraan pribadi.");
        PlayerTextDrawShow(playerid, gKGar_PTD_SpotInfo[playerid]);
    }
    return 1;
}

forward KajurGarage_Close(playerid, bool:cancelSelect);
public KajurGarage_Close(playerid, bool:cancelSelect)
{
    if (!gKGar_Open[playerid]) return 0;

    for (new i = 0; i < gKGar_GCount; i++) TextDrawHideForPlayer(playerid, gKGar_G[i]);
    TextDrawHideForPlayer(playerid, gKGar_BtnClose);
    TextDrawHideForPlayer(playerid, gKGar_BtnGPS);
    TextDrawHideForPlayer(playerid, gKGar_BtnLock);
    TextDrawHideForPlayer(playerid, gKGar_BtnSTNK);
    TextDrawHideForPlayer(playerid, gKGar_BtnPage);

    if (gKGar_PTD_Sub[playerid] != PlayerText:INVALID_TEXT_DRAW)      { PlayerTextDrawDestroy(playerid, gKGar_PTD_Sub[playerid]);      gKGar_PTD_Sub[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKGar_PTD_Spot3D[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKGar_PTD_Spot3D[playerid]);   gKGar_PTD_Spot3D[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKGar_PTD_SpotInfo[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGar_PTD_SpotInfo[playerid]); gKGar_PTD_SpotInfo[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    for (new s = 0; s < KGAR_PAGE_SLOTS; s++) {
        if (gKGar_PTD_Card3D[playerid][s] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKGar_PTD_Card3D[playerid][s]);  gKGar_PTD_Card3D[playerid][s] = PlayerText:INVALID_TEXT_DRAW; }
        if (gKGar_PTD_CardDot[playerid][s] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGar_PTD_CardDot[playerid][s]); gKGar_PTD_CardDot[playerid][s] = PlayerText:INVALID_TEXT_DRAW; }
        if (gKGar_PTD_CardLbl[playerid][s] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGar_PTD_CardLbl[playerid][s]); gKGar_PTD_CardLbl[playerid][s] = PlayerText:INVALID_TEXT_DRAW; }
    }

    gKGar_Open[playerid] = false;
    g_KajurSuiteUIOpen[playerid] = false;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurGarage_Open(playerid);
public KajurGarage_Open(playerid)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid)) return 0;
    if (!gKGar_GCreated) KGar_CreateGlobal();

    KajurSuite_CloseOthers(playerid, 8);
    if (gKGar_Open[playerid]) KajurGarage_Close(playerid, false);

    new cnt = 0;
    for (new i = 0; i < MAX_DYNAMIC_VEHICLES && cnt < KGAR_MAX_OWNED; i++) {
        if (Iter_Contains(DynamicVehicles, i) && Vehicle_IsOwner(playerid, i)) {
            gKGar_List[playerid][cnt++] = i;
        }
    }
    gKGar_Total[playerid] = cnt;
    gKGar_Page[playerid] = 0;
    gKGar_SelIdx[playerid] = 0;

    gKGar_Open[playerid] = true;
    g_KajurSuiteUIOpen[playerid] = true;
    gKGar_OpenTick[playerid] = GetTickCount();
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKGar_GCount; i++) TextDrawShowForPlayer(playerid, gKGar_G[i]);
    TextDrawShowForPlayer(playerid, gKGar_BtnClose);
    TextDrawShowForPlayer(playerid, gKGar_BtnGPS);
    TextDrawShowForPlayer(playerid, gKGar_BtnLock);
    TextDrawShowForPlayer(playerid, gKGar_BtnSTNK);
    TextDrawShowForPlayer(playerid, gKGar_BtnPage);

    gKGar_PTD_Sub[playerid] = CreatePlayerTextDraw(playerid, 496.0, 114.5, "UNIT");
    PlayerTextDrawFont(playerid, gKGar_PTD_Sub[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKGar_PTD_Sub[playerid], 0.145, 0.72);
    PlayerTextDrawAlignment(playerid, gKGar_PTD_Sub[playerid], 3);
    PlayerTextDrawColor(playerid, gKGar_PTD_Sub[playerid], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKGar_PTD_Sub[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKGar_PTD_Sub[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKGar_PTD_Sub[playerid], 1);

    // 2x2 Clickable 3D Vehicle Cards (x=128..348, y=146..332)
    for (new s = 0; s < KGAR_PAGE_SLOTS; s++) {
        new col = s % 2;
        new row = s / 2;
        new Float:cx = 128.0 + (float(col) * 112.0);
        new Float:cy = 146.0 + (float(row) * 94.0);

        gKGar_PTD_Card3D[playerid][s] = CreatePlayerTextDraw(playerid, cx, cy, "_");
        PlayerTextDrawFont(playerid, gKGar_PTD_Card3D[playerid][s], 5);
        PlayerTextDrawTextSize(playerid, gKGar_PTD_Card3D[playerid][s], 104.0, 64.0);
        PlayerTextDrawColor(playerid, gKGar_PTD_Card3D[playerid][s], 0xFFFFFFFF);
        PlayerTextDrawBackgroundColor(playerid, gKGar_PTD_Card3D[playerid][s], 0x0E2B19E8);
        PlayerTextDrawSetPreviewRot(playerid, gKGar_PTD_Card3D[playerid][s], -14.0, 0.0, -38.0, 1.02);
        PlayerTextDrawSetSelectable(playerid, gKGar_PTD_Card3D[playerid][s], 1);

        // Glowing Circular Status Dot in top-right corner of vehicle card!
        gKGar_PTD_CardDot[playerid][s] = CreatePlayerTextDraw(playerid, cx + 92.0, cy + 5.0, "LD_POOL:ball");
        PlayerTextDrawFont(playerid, gKGar_PTD_CardDot[playerid][s], 4);
        PlayerTextDrawTextSize(playerid, gKGar_PTD_CardDot[playerid][s], 7.5, 8.0);
        PlayerTextDrawColor(playerid, gKGar_PTD_CardDot[playerid][s], 0x22C55EFF);

        gKGar_PTD_CardLbl[playerid][s] = CreatePlayerTextDraw(playerid, cx + 52.0, cy + 66.0, "_");
        PlayerTextDrawFont(playerid, gKGar_PTD_CardLbl[playerid][s], 1);
        PlayerTextDrawLetterSize(playerid, gKGar_PTD_CardLbl[playerid][s], 0.130, 0.66);
        PlayerTextDrawAlignment(playerid, gKGar_PTD_CardLbl[playerid][s], 2);
        PlayerTextDrawColor(playerid, gKGar_PTD_CardLbl[playerid][s], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gKGar_PTD_CardLbl[playerid][s], 0);
        PlayerTextDrawSetShadow(playerid, gKGar_PTD_CardLbl[playerid][s], 0);
        PlayerTextDrawSetProportional(playerid, gKGar_PTD_CardLbl[playerid][s], 1);
    }

    // Right Stacked Circular 3D Vehicle Spotlight
    gKGar_PTD_Spot3D[playerid] = CreatePlayerTextDraw(playerid, 405.0, 150.0, "_");
    PlayerTextDrawFont(playerid, gKGar_PTD_Spot3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKGar_PTD_Spot3D[playerid], 66.0, 70.0);
    PlayerTextDrawColor(playerid, gKGar_PTD_Spot3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKGar_PTD_Spot3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewRot(playerid, gKGar_PTD_Spot3D[playerid], -14.0, 0.0, -38.0, 1.00);

    gKGar_PTD_SpotInfo[playerid] = CreatePlayerTextDraw(playerid, 438.0, 236.0, "_");
    PlayerTextDrawFont(playerid, gKGar_PTD_SpotInfo[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKGar_PTD_SpotInfo[playerid], 0.138, 0.72);
    PlayerTextDrawAlignment(playerid, gKGar_PTD_SpotInfo[playerid], 2);
    PlayerTextDrawColor(playerid, gKGar_PTD_SpotInfo[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKGar_PTD_SpotInfo[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKGar_PTD_SpotInfo[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKGar_PTD_SpotInfo[playerid], 1);

    KGar_Refresh(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= CLICK HANDLERS & HOOKS =========================

forward KajurProfGar_OnClickTD(playerid, Text:clickedid);
public KajurProfGar_OnClickTD(playerid, Text:clickedid)
{
    // --- #9 CHARACTER PROFILE STATS ---
    if (gKStat_Open[playerid]) {
        if (clickedid == Text:INVALID_TEXT_DRAW) {
            if (GetTickCount() - gKStat_OpenTick[playerid] < 350) return 1;
            KajurStats_Close(playerid, false);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKStat_BtnClose) {
            KajurStats_Close(playerid, true);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (gKStat_Target[playerid] == playerid) {
            if (clickedid == gKStat_BtnJump[0]) { KajurStats_Close(playerid, false); CallLocalFunction("KajurDoc_Open", "dddd", playerid, playerid, 0, -1); return 1; }
            if (clickedid == gKStat_BtnJump[1]) { KajurStats_Close(playerid, false); CallLocalFunction("KajurDoc_Open", "dddd", playerid, playerid, 1, -1); return 1; }
            if (clickedid == gKStat_BtnJump[2]) { KajurStats_Close(playerid, false); KajurGarage_Open(playerid); return 1; }
            if (clickedid == gKStat_BtnJump[3]) { KajurStats_Close(playerid, false); CallLocalFunction("KajurPay_Open", "d", playerid); return 1; }
        }
        return 1;
    }

    // --- #11 3D VEHICLE GARAGE GALLERY ---
    if (gKGar_Open[playerid]) {
        if (clickedid == Text:INVALID_TEXT_DRAW) {
            if (GetTickCount() - gKGar_OpenTick[playerid] < 350) return 1;
            KajurGarage_Close(playerid, false);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKGar_BtnClose) {
            KajurGarage_Close(playerid, true);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        if (clickedid == gKGar_BtnPage && gKGar_Total[playerid] > KGAR_PAGE_SLOTS) {
            gKGar_Page[playerid]++;
            if (gKGar_Page[playerid] * KGAR_PAGE_SLOTS >= gKGar_Total[playerid]) gKGar_Page[playerid] = 0;
            gKGar_SelIdx[playerid] = gKGar_Page[playerid] * KGAR_PAGE_SLOTS;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KGar_Refresh(playerid);
            return 1;
        }
        if (gKGar_Total[playerid] < 1) return 1;
        new vid = gKGar_List[playerid][gKGar_SelIdx[playerid]];
        if (!Iter_Contains(DynamicVehicles, vid) || !Vehicle_IsOwner(playerid, vid)) {
            KajurGarage_Close(playerid, true);
            return 1;
        }

        if (clickedid == gKGar_BtnGPS) {
            if (!IsValidVehicle(VehicleData[vid][cVehicle]) || VehicleData[vid][cDespawn] == 1 || VehicleData[vid][cInsideInsurance] || VehicleData[vid][cImpounded] != -1 || IsVehicleOnGarage(vid)) {
                ShowKajurToast(playerid, TOAST_WARNING, "LACAK GPS", "Kendaraan ini sedang di Garasi / Garkot / Asuransi / Impound.", 3500);
                return 1;
            }
            new Float:vx, Float:vy, Float:vz;
            GetVehiclePos(VehicleData[vid][cVehicle], vx, vy, vz);
            SetPlayerWaypoint(playerid, GetVehicleNameByModel(VehicleData[vid][cModel]), vx, vy, vz);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "GPS AKTIF", sprintf("Lokasi %s (%s) ditandai di map!", GetVehicleNameByModel(VehicleData[vid][cModel]), GetLocation(vx, vy, vz)), 4000);
            return 1;
        }
        if (clickedid == gKGar_BtnLock) {
            if (!IsValidVehicle(VehicleData[vid][cVehicle]) || VehicleData[vid][cDespawn] == 1) {
                ShowKajurToast(playerid, TOAST_WARNING, "KUNCI", "Kendaraan tidak sedang spawn di luar.", 3000);
                return 1;
            }
            if (GetVehicleVirtualWorld(VehicleData[vid][cVehicle]) != GetPlayerVirtualWorld(playerid)) {
                ShowKajurToast(playerid, TOAST_WARNING, "KUNCI", "Kendaraan berada di Virtual World yang berbeda.", 3000);
                return 1;
            }
            new Float:vx, Float:vy, Float:vz;
            GetVehiclePos(VehicleData[vid][cVehicle], vx, vy, vz);
            if (!IsPlayerInRangeOfPoint(playerid, 20.0, vx, vy, vz)) {
                ShowKajurToast(playerid, TOAST_WARNING, "KUNCI", "Kamu terlalu jauh (>20m) dari kendaraan ini!", 3200);
                return 1;
            }
            if (VehicleData[vid][cTireLock]) {
                ShowKajurToast(playerid, TOAST_ERROR, "KUNCI", "Kendaraan ini sedang dikunci roda (Tire Lock)!", 3200);
                return 1;
            }
            VehicleData[vid][cLocked] = !VehicleData[vid][cLocked];
            SetDoorStatus(VehicleData[vid][cVehicle], bool:VehicleData[vid][cLocked]);
            PlayerPlaySound(playerid, 1145, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_INFO, "KUNCI MOBIL", VehicleData[vid][cLocked] ? "Kendaraan berhasil DIKUNCI." : "Kendaraan berhasil DIBUKA.", 3000);
            KGar_Refresh(playerid);
            return 1;
        }
        if (clickedid == gKGar_BtnSTNK) {
            KajurGarage_Close(playerid, false);
            CallLocalFunction("KajurDoc_Open", "dddd", playerid, playerid, 2, vid);
            return 1;
        }
        return 1;
    }

    return 0;
}

forward KajurProfGar_OnClickPTD(playerid, PlayerText:playertextid);
public KajurProfGar_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKGar_Open[playerid]) return 0;

    new start = gKGar_Page[playerid] * KGAR_PAGE_SLOTS;
    for (new s = 0; s < KGAR_PAGE_SLOTS; s++) {
        if (playertextid == gKGar_PTD_Card3D[playerid][s] && (start + s) < gKGar_Total[playerid]) {
            gKGar_SelIdx[playerid] = start + s;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KGar_Refresh(playerid);
            return 1;
        }
    }
    return 0;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KStat_CreateGlobal();
    KGar_CreateGlobal();
    print("[Green Line Module] Character Profile Bento Dashboard & 3D Vehicle Garage Gallery loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKStat_Open[playerid] = false;
    gKStat_Target[playerid] = INVALID_PLAYER_ID;
    gKStat_PTD_Skin3D[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKStat_PTD_Name[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKStat_PTD_ExpFill[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKStat_PTD_ExpTxt[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKStat_PTD_FinL[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKStat_PTD_FinR[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKStat_PTD_CharL[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKStat_PTD_CharR[playerid] = PlayerText:INVALID_TEXT_DRAW;

    gKGar_Open[playerid] = false;
    gKGar_PTD_Sub[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKGar_PTD_Spot3D[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKGar_PTD_SpotInfo[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new s = 0; s < KGAR_PAGE_SLOTS; s++) {
        gKGar_PTD_Card3D[playerid][s] = PlayerText:INVALID_TEXT_DRAW;
        gKGar_PTD_CardDot[playerid][s] = PlayerText:INVALID_TEXT_DRAW;
        gKGar_PTD_CardLbl[playerid][s] = PlayerText:INVALID_TEXT_DRAW;
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKStat_Open[playerid]) KajurStats_Close(playerid, false);
    if (gKGar_Open[playerid])  KajurGarage_Close(playerid, false);
    return 1;
}

CMD:profil(playerid, params[])
    return KajurStats_Open(playerid, playerid);

CMD:garasi(playerid, params[])
    return KajurGarage_Open(playerid);
