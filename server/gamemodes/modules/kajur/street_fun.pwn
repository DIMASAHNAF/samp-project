/*==============================================================================
    Kajur Roleplay - Racing Tablet (GTA SA Map + Red Route + Custom Track Builder),
    Interactive Billiard, Arena Boxing, Bom-Bom Car & Ferris Wheel
    (Adapted & modernized from HAPPY V2 ACNL -> Kajur Midnight-Navy & Sky-Blue UI)
    Developer: hotwill
    Module: modules/kajur/street_fun.pwn

    Features:
      - #2 Illegal Street Racing Tablet (/balapan, /streetrace, /buattrack):
           * Requires RP item "Tablet Balap" (buy at Black Market or via Car Gangs)
           * Authentic GTA San Andreas Map (auto 2x Los Santos Zoom via samaps:gtasamapbit4
             or Full SA 2x2 via samaps:gtasamapbit1..4) with live glowing Red Route Line!
           * 3 realistic wide-road Los Santos default tracks + Custom Track Builder
             (/buattrack -> /addcp -> /savetrack [Nama] -> persistent MySQL kajur_race_tracks!)
           * 2-8 racers, optional Escrow Bet ($0-$2,000), countdown & MySQL fastest records!
      - #3 Interactive 8-Ball Billiard / Pool (/billiard, /pool — at JOKS Lounge & Resto!):
           * Real 3D Pool Table (2964) + sliding Cue & 6 Object Balls + pocket scoring!
           * Android + PC clickable Kajur Pool HUD (< KIRI | KANAN > | POWER | PUKUL)
      - #4 Arena Boxing 1v1 Taruhan (/boxing [id] [taruhan]):
           * Escrow bet ($0-$5,000), saves/restores HP & Armour, anti-combat-log payout!
      - #6 Wahana Bom-Bom Car (/bombom) & Rotating 3D Bianglala / Ferris Wheel (/bianglala):
           * Santa Maria Beach Pier amusement rides with clean auto-despawn!
==============================================================================*/

#if defined _KAJUR_STREETFUN_INC
    #endinput
#endif
#define _KAJUR_STREETFUN_INC

#define KSF_UI_NONE             0
#define KSF_UI_RACE             1
#define KSF_UI_POOL             2
#define KSF_MAX_PTD             168

#define KRACE_MAX_TRACKS        20
#define KRACE_MAX_CPS           12
#define KRACE_DEFAULT_TRACKS    3
#define KRACE_ROWS_PER_PAGE     4

// Map Canvas Geometry (640x480 SA-MP virtual coords)
#define KRMAP_X                 111.0
#define KRMAP_Y                 117.0
#define KRMAP_W                 200.0
#define KRMAP_H                 214.0

// --- #2 STREET RACE TRACK STORAGE (DEFAULT + MYSQL CUSTOM TRACKS) ---
enum eKRaceTrack {
    bool:krtUsed,
    bool:krtIsCustom,
    krtDBID,            // 0..2 for default, 100+sqlid for custom tracks (for records)
    krtSQLID,           // kajur_race_tracks.id (0 for defaults)
    krtName[28],
    krtCreator[24],
    krtCPCount,
    Float:krtDistKm,
    Float:krtX[KRACE_MAX_CPS],
    Float:krtY[KRACE_MAX_CPS],
    Float:krtZ[KRACE_MAX_CPS]
};
static gKRace_Tracks[KRACE_MAX_TRACKS][eKRaceTrack];
static gKRace_TrackCount = 0;

// Live Race Lobby / Run State
static bool:gKRace_LobbyOpen = false;
static bool:gKRace_Running = false;
static gKRace_TrackIdx = 0;
static gKRace_Bet = 0;
static gKRace_Pot = 0;
static gKRace_Host = INVALID_PLAYER_ID;
static gKRace_StartTick = 0;
static gKRace_CountDown = 0;
static bool:gKRace_InRace[MAX_PLAYERS] = {false, ...};
static gKRace_PlayerCP[MAX_PLAYERS] = {0, ...};
static gKRace_SelTrack[MAX_PLAYERS] = {0, ...};
static gKRace_ListPage[MAX_PLAYERS] = {0, ...};

// Per-player Custom Track Builder State
static bool:gKRace_BuildActive[MAX_PLAYERS] = {false, ...};
static gKRace_BuildCount[MAX_PLAYERS] = {0, ...};
static Float:gKRace_BuildX[MAX_PLAYERS][KRACE_MAX_CPS];
static Float:gKRace_BuildY[MAX_PLAYERS][KRACE_MAX_CPS];
static Float:gKRace_BuildZ[MAX_PLAYERS][KRACE_MAX_CPS];
static PlayerText:gKRace_BuildHudBg[MAX_PLAYERS];
static PlayerText:gKRace_BuildHudTxt[MAX_PLAYERS];

// --- #3 BILLIARD AT JOKS LOUNGE & RESTO ---
#define KPOOL_TX            1238.50
#define KPOOL_TY            -1386.20
#define KPOOL_TZ            13.55
static gKPool_CueObj = INVALID_OBJECT_ID;
static gKPool_BallObj[6] = {INVALID_OBJECT_ID, ...};
static Float:gKPool_BallPos[6][2];
static bool:gKPool_BallAlive[6] = {true, ...};
static Float:gKPool_CueX = 1238.50;
static Float:gKPool_CueY = -1386.75;
static gKPool_Player = INVALID_PLAYER_ID;
static Float:gKPool_AimDeg[MAX_PLAYERS] = {0.0, ...};
static gKPool_PowerIdx[MAX_PLAYERS] = {1, ...}; // 0=Low, 1=Med, 2=High
static gKPool_Score[MAX_PLAYERS] = {0, ...};

// --- #4 ARENA BOXING 1v1 ---
static gKBox_OfferFrom[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gKBox_OfferBet[MAX_PLAYERS] = {0, ...};
static gKBox_Opponent[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gKBox_ActiveBet[MAX_PLAYERS] = {0, ...};
static Float:gKBox_SavedHP[MAX_PLAYERS] = {100.0, ...};
static Float:gKBox_SavedArm[MAX_PLAYERS] = {0.0, ...};

// --- #6 BOM-BOM CAR & FERRIS WHEEL (Santa Maria Pier) ---
#define KBOM_MAX_SLOTS      4
static const Float:gKBom_Spawns[KBOM_MAX_SLOTS][4] = {
    { 386.74, -2018.17, 7.84, 180.0 },
    { 393.68, -2018.92, 7.84, 180.0 },
    { 393.74, -2041.38, 7.84,   0.0 },
    { 386.68, -2040.63, 7.84,   0.0 }
};
static gKBom_Veh[KBOM_MAX_SLOTS] = {INVALID_VEHICLE_ID, ...};
static gKBom_Rider[KBOM_MAX_SLOTS] = {INVALID_PLAYER_ID, ...};
static gKBom_EndAt[KBOM_MAX_SLOTS] = {0, ...};
static gKWheel_Obj = INVALID_OBJECT_ID;
static Float:gKWheel_RotX = 0.0;

// --- Shared Lazy Minimalist Kajur PTD Pool (0 idle PTDs!) ---
static gKSF_UIMode[MAX_PLAYERS] = {KSF_UI_NONE, ...};
static gKSF_OpenTick[MAX_PLAYERS] = {0, ...};
static PlayerText:gKSF_TD[MAX_PLAYERS][KSF_MAX_PTD];
static gKSF_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKSF_BtnClose[MAX_PLAYERS];
static PlayerText:gKSF_BtnRow[MAX_PLAYERS][KRACE_ROWS_PER_PAGE];
static PlayerText:gKSF_BtnPrev[MAX_PLAYERS];
static PlayerText:gKSF_BtnNext[MAX_PLAYERS];
static PlayerText:gKSF_BtnAct[MAX_PLAYERS][6];

static gKSF_Timer = -1;

// ========================= HELPERS & PTD BUILDERS =========================

static KRace_Sanitize(const src[], dest[], maxLen)
{
    new j = 0, len = strlen(src);
    for (new i = 0; i < len && j < maxLen - 1; i++) {
        new ch = src[i];
        if (ch == '~' || ch == '|' || ch == '%' || ch == ';' || ch == '\r' || ch == '\n') ch = ' ';
        else if (ch < 32 || ch > 126) ch = ' ';
        dest[j++] = ch;
    }
    dest[j] = EOS;
    if (!j) format(dest, maxLen, "Track");
    return j;
}

static bool:KRace_HasTablet(playerid)
{
    if (AccountData[playerid][pAdmin] >= 5) return true;
    return (Inventory_Count(playerid, "Tablet Balap") >= 1);
}

static Float:KRace_ComputeDistKm(const Float:xs[], const Float:ys[], count)
{
    new Float:tot = 0.0;
    for (new i = 0; i < count - 1; i++) {
        new Float:dx = xs[i + 1] - xs[i];
        new Float:dy = ys[i + 1] - ys[i];
        tot += floatsqroot((dx * dx) + (dy * dy));
    }
    return tot / 1000.0;
}

static KRace_InitDefaults()
{
    for (new t = 0; t < KRACE_MAX_TRACKS; t++) {
        gKRace_Tracks[t][krtUsed] = false;
        gKRace_Tracks[t][krtIsCustom] = false;
        gKRace_Tracks[t][krtDBID] = 0;
        gKRace_Tracks[t][krtSQLID] = 0;
        gKRace_Tracks[t][krtCPCount] = 0;
    }

    // Track 0: LSIA - Ocean Docks - East Beach Wide Freeway Sprint (7 CPs)
    static const Float:tr0[7][3] = {
        { 1765.0, -2284.0, 13.4 },
        { 2005.0, -2492.0, 13.5 },
        { 2360.0, -2475.0, 13.5 },
        { 2742.0, -2455.0, 13.6 },
        { 2776.0, -1965.0, 13.5 },
        { 2824.0, -1420.0, 16.0 },
        { 2480.0, -1668.0, 13.3 }
    };
    gKRace_Tracks[0][krtUsed] = true;
    gKRace_Tracks[0][krtIsCustom] = false;
    gKRace_Tracks[0][krtDBID] = 0;
    format(gKRace_Tracks[0][krtName], 28, "LSIA - Ocean Docks Sprint");
    format(gKRace_Tracks[0][krtCreator], 24, "Underground LS");
    gKRace_Tracks[0][krtCPCount] = 7;
    for (new i = 0; i < 7; i++) { gKRace_Tracks[0][krtX][i] = tr0[i][0]; gKRace_Tracks[0][krtY][i] = tr0[i][1]; gKRace_Tracks[0][krtZ][i] = tr0[i][2]; }
    gKRace_Tracks[0][krtDistKm] = KRace_ComputeDistKm(gKRace_Tracks[0][krtX], gKRace_Tracks[0][krtY], 7);

    // Track 1: Santa Maria - Rodeo - Vinewood Boulevard Run (7 CPs)
    static const Float:tr1[7][3] = {
        {  378.0, -1905.0,  7.8 },
        {  388.0, -1550.0, 32.0 },
        {  540.0, -1240.0, 17.0 },
        { 1030.0,  -942.0, 42.5 },
        { 1465.0,  -958.0, 36.2 },
        { 1815.0, -1100.0, 24.0 },
        { 1480.0, -1660.0, 13.5 }
    };
    gKRace_Tracks[1][krtUsed] = true;
    gKRace_Tracks[1][krtIsCustom] = false;
    gKRace_Tracks[1][krtDBID] = 1;
    format(gKRace_Tracks[1][krtName], 28, "Santa Maria - Vinewood Run");
    format(gKRace_Tracks[1][krtCreator], 24, "Underground LS");
    gKRace_Tracks[1][krtCPCount] = 7;
    for (new i = 0; i < 7; i++) { gKRace_Tracks[1][krtX][i] = tr1[i][0]; gKRace_Tracks[1][krtY][i] = tr1[i][1]; gKRace_Tracks[1][krtZ][i] = tr1[i][2]; }
    gKRace_Tracks[1][krtDistKm] = KRace_ComputeDistKm(gKRace_Tracks[1][krtX], gKRace_Tracks[1][krtY], 7);

    // Track 2: Downtown LS - Commerce - Pershing Midnight Loop (7 CPs)
    static const Float:tr2[7][3] = {
        { 1480.0, -1725.0, 13.5 },
        { 1825.0, -1725.0, 13.5 },
        { 1825.0, -1350.0, 13.5 },
        { 1475.0, -1210.0, 17.0 },
        { 1185.0, -1355.0, 13.5 },
        { 1185.0, -1690.0, 13.5 },
        { 1480.0, -1725.0, 13.5 }
    };
    gKRace_Tracks[2][krtUsed] = true;
    gKRace_Tracks[2][krtIsCustom] = false;
    gKRace_Tracks[2][krtDBID] = 2;
    format(gKRace_Tracks[2][krtName], 28, "Downtown LS Midnight Loop");
    format(gKRace_Tracks[2][krtCreator], 24, "Underground LS");
    gKRace_Tracks[2][krtCPCount] = 7;
    for (new i = 0; i < 7; i++) { gKRace_Tracks[2][krtX][i] = tr2[i][0]; gKRace_Tracks[2][krtY][i] = tr2[i][1]; gKRace_Tracks[2][krtZ][i] = tr2[i][2]; }
    gKRace_Tracks[2][krtDistKm] = KRace_ComputeDistKm(gKRace_Tracks[2][krtX], gKRace_Tracks[2][krtY], 7);

    gKRace_TrackCount = KRACE_DEFAULT_TRACKS;
    return 1;
}

static KRace_ParseCPData(slot, const cpData[])
{
    new pos = 0, len = strlen(cpData), cnt = 0;
    while (pos < len && cnt < KRACE_MAX_CPS) {
        new semi = strfind(cpData, ";", false, pos);
        new seg[48];
        if (semi == -1) {
            strmid(seg, cpData, pos, len, sizeof(seg));
            pos = len;
        } else {
            strmid(seg, cpData, pos, semi, sizeof(seg));
            pos = semi + 1;
        }
        if (!isnull(seg)) {
            new Float:cx, Float:cy, Float:cz;
            if (!sscanf(seg, "p<,>fff", cx, cy, cz)) {
                gKRace_Tracks[slot][krtX][cnt] = cx;
                gKRace_Tracks[slot][krtY][cnt] = cy;
                gKRace_Tracks[slot][krtZ][cnt] = cz;
                cnt++;
            }
        }
    }
    gKRace_Tracks[slot][krtCPCount] = cnt;
    gKRace_Tracks[slot][krtDistKm] = (cnt >= 2) ? KRace_ComputeDistKm(gKRace_Tracks[slot][krtX], gKRace_Tracks[slot][krtY], cnt) : 0.0;
    return cnt;
}

static KRace_LoadCustomTracks()
{
    KRace_InitDefaults();
    new Cache:res = mysql_query(g_iHandle, "SELECT `id`, `name`, `creator_name`, `cp_data` FROM `kajur_race_tracks` ORDER BY `id` ASC LIMIT 17");
    new rows = cache_num_rows();
    for (new r = 0; r < rows && gKRace_TrackCount < KRACE_MAX_TRACKS; r++) {
        new sqlid, tname[28], cname[24], cpData[512];
        cache_get_value_name_int(r, "id", sqlid);
        cache_get_value_name(r, "name", tname, sizeof(tname));
        cache_get_value_name(r, "creator_name", cname, sizeof(cname));
        cache_get_value_name(r, "cp_data", cpData, sizeof(cpData));

        new s = gKRace_TrackCount;
        new parsed = KRace_ParseCPData(s, cpData);
        if (parsed >= 3) {
            gKRace_Tracks[s][krtUsed] = true;
            gKRace_Tracks[s][krtIsCustom] = true;
            gKRace_Tracks[s][krtSQLID] = sqlid;
            gKRace_Tracks[s][krtDBID] = 100 + sqlid;
            format(gKRace_Tracks[s][krtName], 28, "%s", tname);
            format(gKRace_Tracks[s][krtCreator], 24, "%s", cname);
            gKRace_TrackCount++;
        }
    }
    cache_delete(res);
    return 1;
}

static PlayerText:KSF_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKSF_TDCount[playerid] >= KSF_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKSF_TD[playerid][gKSF_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KSF_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKSF_TDCount[playerid] >= KSF_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKSF_TD[playerid][gKSF_TDCount[playerid]++] = td;
    return td;
}

static KSF_DestroyUI(playerid)
{
    for (new i = 0; i < gKSF_TDCount[playerid]; i++) {
        if (gKSF_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKSF_TD[playerid][i]);
            gKSF_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKSF_TDCount[playerid] = 0;
    gKSF_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKSF_BtnPrev[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKSF_BtnNext[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new r = 0; r < KRACE_ROWS_PER_PAGE; r++) gKSF_BtnRow[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 6; i++) gKSF_BtnAct[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

KajurStreetFun_CloseUI(playerid, bool:cancelSel = true)
{
    if (gKSF_UIMode[playerid] == KSF_UI_NONE) return 0;
    if (gKSF_UIMode[playerid] == KSF_UI_POOL && gKPool_Player == playerid) {
        gKPool_Player = INVALID_PLAYER_ID;
        SetCameraBehindPlayer(playerid);
    }
    KSF_DestroyUI(playerid);
    gKSF_UIMode[playerid] = KSF_UI_NONE;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KSF_ShowAll(playerid)
{
    for (new i = 0; i < gKSF_TDCount[playerid]; i++) {
        if (gKSF_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKSF_TD[playerid][i]);
    }
    return 1;
}

// ========================= CUSTOM TRACK BUILDER HUD =========================

static KRace_StopBuilder(playerid)
{
    if (gKRace_BuildHudBg[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawDestroy(playerid, gKRace_BuildHudBg[playerid]);
        gKRace_BuildHudBg[playerid] = PlayerText:INVALID_TEXT_DRAW;
    }
    if (gKRace_BuildHudTxt[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawDestroy(playerid, gKRace_BuildHudTxt[playerid]);
        gKRace_BuildHudTxt[playerid] = PlayerText:INVALID_TEXT_DRAW;
    }
    gKRace_BuildActive[playerid] = false;
    gKRace_BuildCount[playerid] = 0;
    if (IsPlayerConnected(playerid) && !gKRace_InRace[playerid]) DisablePlayerRaceCheckpoint(playerid);
    return 1;
}

static KRace_UpdateBuilderHUD(playerid)
{
    if (!gKRace_BuildActive[playerid]) return 0;
    if (gKRace_BuildHudBg[playerid] == PlayerText:INVALID_TEXT_DRAW) {
        gKRace_BuildHudBg[playerid] = CreatePlayerTextDraw(playerid, 150.0, 380.0, "LD_SPAC:white");
        PlayerTextDrawFont(playerid, gKRace_BuildHudBg[playerid], 4);
        PlayerTextDrawTextSize(playerid, gKRace_BuildHudBg[playerid], 340.0, 34.0);
        PlayerTextDrawColor(playerid, gKRace_BuildHudBg[playerid], 0x07120BE2);
        PlayerTextDrawShow(playerid, gKRace_BuildHudBg[playerid]);
    }
    new cnt = gKRace_BuildCount[playerid];
    new Float:km = (cnt >= 2) ? KRace_ComputeDistKm(gKRace_BuildX[playerid], gKRace_BuildY[playerid], cnt) : 0.0;
    new hudStr[144];
    format(hudStr, sizeof(hudStr),
        "~y~TRACK BUILDER  ~w~(%d/%d CP - %.2f km)~n~~g~~h~/addcp ~w~Tambah Titik  -  ~g~/savetrack [Nama]  ~w~-  ~r~/bataltrack",
        cnt, KRACE_MAX_CPS, km);

    if (gKRace_BuildHudTxt[playerid] == PlayerText:INVALID_TEXT_DRAW) {
        gKRace_BuildHudTxt[playerid] = CreatePlayerTextDraw(playerid, 320.0, 385.0, hudStr);
        PlayerTextDrawFont(playerid, gKRace_BuildHudTxt[playerid], 1);
        PlayerTextDrawLetterSize(playerid, gKRace_BuildHudTxt[playerid], 0.145, 0.76);
        PlayerTextDrawAlignment(playerid, gKRace_BuildHudTxt[playerid], 2);
        PlayerTextDrawColor(playerid, gKRace_BuildHudTxt[playerid], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKRace_BuildHudTxt[playerid], 0);
        PlayerTextDrawSetShadow(playerid, gKRace_BuildHudTxt[playerid], 0);
        PlayerTextDrawShow(playerid, gKRace_BuildHudTxt[playerid]);
    } else {
        PlayerTextDrawSetString(playerid, gKRace_BuildHudTxt[playerid], hudStr);
    }
    return 1;
}

// ========================= #2 RACING TABLET UI (GTA SA MAP + RED ROUTE!) =========================

static KRace_CountRacers()
{
    new c = 0;
    foreach (new p : Player) if (IsPlayerConnected(p) && gKRace_InRace[p]) c++;
    return c;
}

static KRace_CancelAll(bool:refund)
{
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && gKRace_InRace[p]) {
            if (refund && gKRace_Bet > 0) GiveMoney(p, gKRace_Bet);
            gKRace_InRace[p] = false;
            gKRace_PlayerCP[p] = 0;
            DisablePlayerRaceCheckpoint(p);
        }
    }
    gKRace_LobbyOpen = false;
    gKRace_Running = false;
    gKRace_Host = INVALID_PLAYER_ID;
    gKRace_Pot = 0;
    gKRace_Bet = 0;
    gKRace_CountDown = 0;
    return 1;
}

static KRace_WorldToMap(Float:wx, Float:wy, Float:xMin, Float:xMax, Float:yMin, Float:yMax, &Float:sx, &Float:sy)
{
    new Float:u = (wx - xMin) / (xMax - xMin);
    new Float:v = (yMax - wy) / (yMax - yMin);
    if (u < 0.03) u = 0.03; else if (u > 0.97) u = 0.97;
    if (v < 0.03) v = 0.03; else if (v > 0.97) v = 0.97;
    sx = KRMAP_X + (u * KRMAP_W);
    sy = KRMAP_Y + (v * KRMAP_H);
    return 1;
}

static KSF_RenderRaceUI(playerid)
{
    KSF_DestroyUI(playerid);
    gKSF_UIMode[playerid] = KSF_UI_RACE;
    KajurUI_SetModalBusy(playerid, true);

    if (gKRace_TrackCount <= 0) KRace_InitDefaults();
    if (gKRace_SelTrack[playerid] < 0 || gKRace_SelTrack[playerid] >= gKRace_TrackCount) gKRace_SelTrack[playerid] = 0;

    new maxPage = (gKRace_TrackCount - 1) / KRACE_ROWS_PER_PAGE;
    if (gKRace_ListPage[playerid] > maxPage) gKRace_ListPage[playerid] = maxPage;
    if (gKRace_ListPage[playerid] < 0) gKRace_ListPage[playerid] = 0;

    new selIdx = gKRace_SelTrack[playerid];
    new cpCnt = gKRace_Tracks[selIdx][krtCPCount];
    if (cpCnt < 2) cpCnt = 2;

    // --- OUTER TABLET CHASSIS (x=96..544, y=78..376) ---
    KSF_AddSprite(playerid, 96.0,  78.0, 448.0, 298.0, "LD_SPAC:white", 0x07120BF2);
    KSF_AddSprite(playerid, 99.0,  81.0, 442.0, 292.0, "LD_SPAC:white", 0x07120BF0);
    KSF_AddSprite(playerid, 99.0,  81.0, 442.0,  26.0, "LD_SPAC:white", 0x0E2B19F6);
    KSF_AddSprite(playerid, 99.0,  81.0, 221.0,   2.0, "LD_SPAC:white", 0xEF4444FF);
    KSF_AddSprite(playerid, 320.0, 81.0, 221.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KSF_AddText(playerid, 108.0, 87.5, "GL RACING TABLET  -  UNDERGROUND STREET GPS", 2, 0.148, 0.80, 1, 0xF8FAFCFF);

    gKSF_BtnClose[playerid] = KSF_AddSprite(playerid, 518.0, 86.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KSF_AddText(playerid, 527.0, 88.5, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    // --- LEFT SIDE: REAL GTA SAN ANDREAS MAP + LIVE RED ROUTE LINE ---
    KSF_AddSprite(playerid, KRMAP_X - 3.0, KRMAP_Y - 3.0, KRMAP_W + 6.0, KRMAP_H + 6.0, "LD_SPAC:white", 0x12261AFF);

    // Auto-select crisp 2x Los Santos Zoom (gtasamapbit4) if track is inside LS, else Full 2x2 SA Map!
    new bool:useLSZoom = true;
    for (new i = 0; i < cpCnt; i++) {
        if (gKRace_Tracks[selIdx][krtX][i] < 0.0 || gKRace_Tracks[selIdx][krtX][i] > 3000.0
            || gKRace_Tracks[selIdx][krtY][i] > 0.0 || gKRace_Tracks[selIdx][krtY][i] < -3000.0)
        {
            useLSZoom = false;
            break;
        }
    }

    new Float:xMin = -3000.0, Float:xMax = 3000.0, Float:yMin = -3000.0, Float:yMax = 3000.0;
    if (useLSZoom) {
        xMin = 0.0; xMax = 3000.0; yMin = -3000.0; yMax = 0.0;
        KSF_AddSprite(playerid, KRMAP_X, KRMAP_Y, KRMAP_W, KRMAP_H, "samaps:gtasamapbit4", 0xFFFFFFFF);
    } else {
        new Float:hw = KRMAP_W * 0.5, Float:hh = KRMAP_H * 0.5;
        KSF_AddSprite(playerid, KRMAP_X,      KRMAP_Y,      hw, hh, "samaps:gtasamapbit1", 0xFFFFFFFF);
        KSF_AddSprite(playerid, KRMAP_X + hw, KRMAP_Y,      hw, hh, "samaps:gtasamapbit2", 0xFFFFFFFF);
        KSF_AddSprite(playerid, KRMAP_X,      KRMAP_Y + hh, hw, hh, "samaps:gtasamapbit3", 0xFFFFFFFF);
        KSF_AddSprite(playerid, KRMAP_X + hw, KRMAP_Y + hh, hw, hh, "samaps:gtasamapbit4", 0xFFFFFFFF);
    }

    // Draw Live Red Route Line connecting CP[0] -> CP[1] -> ... -> CP[cpCnt-1]
    new segs = cpCnt - 1;
    new maxPerSeg = 66 / segs;
    if (maxPerSeg < 3) maxPerSeg = 3;
    if (maxPerSeg > 12) maxPerSeg = 12;

    for (new i = 0; i < segs; i++) {
        new Float:sx1, Float:sy1, Float:sx2, Float:sy2;
        KRace_WorldToMap(gKRace_Tracks[selIdx][krtX][i],     gKRace_Tracks[selIdx][krtY][i],     xMin, xMax, yMin, yMax, sx1, sy1);
        KRace_WorldToMap(gKRace_Tracks[selIdx][krtX][i + 1], gKRace_Tracks[selIdx][krtY][i + 1], xMin, xMax, yMin, yMax, sx2, sy2);

        new Float:segPx = floatsqroot(((sx2 - sx1) * (sx2 - sx1)) + ((sy2 - sy1) * (sy2 - sy1)));
        new steps = floatround(segPx / 3.2);
        if (steps < 3) steps = 3;
        if (steps > maxPerSeg) steps = maxPerSeg;

        for (new k = 1; k < steps; k++) {
            new Float:t = float(k) / float(steps);
            new Float:dx = sx1 + ((sx2 - sx1) * t);
            new Float:dy = sy1 + ((sy2 - sy1) * t);
            KSF_AddSprite(playerid, dx - 2.3, dy - 2.3, 4.6, 4.6, "LD_BEAT:chit", 0xEF4444FF);
        }
    }

    // Draw Checkpoint Nodes + Start (Green S) & Finish (Gold F)
    for (new i = 1; i < cpCnt - 1; i++) {
        new Float:cx, Float:cy;
        KRace_WorldToMap(gKRace_Tracks[selIdx][krtX][i], gKRace_Tracks[selIdx][krtY][i], xMin, xMax, yMin, yMax, cx, cy);
        KSF_AddSprite(playerid, cx - 2.8, cy - 2.8, 5.6, 5.6, "LD_BEAT:chit", 0xFCA5A5FF);
    }
    new Float:stX, Float:stY, Float:fnX, Float:fnY;
    KRace_WorldToMap(gKRace_Tracks[selIdx][krtX][0],         gKRace_Tracks[selIdx][krtY][0],         xMin, xMax, yMin, yMax, stX, stY);
    KRace_WorldToMap(gKRace_Tracks[selIdx][krtX][cpCnt - 1], gKRace_Tracks[selIdx][krtY][cpCnt - 1], xMin, xMax, yMin, yMax, fnX, fnY);

    KSF_AddSprite(playerid, fnX - 4.5, fnY - 4.5, 9.0, 9.0, "LD_BEAT:chit", 0xFACC15FF);
    KSF_AddText(playerid,   fnX,       fnY - 4.0, "F", 2, 0.11, 0.58, 2, 0x07120BFF);

    KSF_AddSprite(playerid, stX - 4.5, stY - 4.5, 9.0, 9.0, "LD_BEAT:chit", 0x22C55EFF);
    KSF_AddText(playerid,   stX,       stY - 4.0, "S", 2, 0.11, 0.58, 2, 0x07120BFF);

    // Map Legend Bar
    KSF_AddSprite(playerid, 108.0, 338.0, 206.0, 26.0, "LD_SPAC:white", 0x07120BEB);
    KSF_AddText(playerid, 114.0, 340.5, useLSZoom ? "MAP GTA: LOS SANTOS (ZOOM 2X)" : "MAP GTA: FULL SAN ANDREAS", 2, 0.11, 0.60, 1, 0x8EFF78FF);
    KSF_AddText(playerid, 114.0, 352.0, "~g~S: Start   ~r~Merah: Rute   ~y~F: Finish", 1, 0.115, 0.60, 1, 0xDCFCE7FF);

    // --- RIGHT SIDE: TRACK CATALOG, TELEMETRY & CONTROLS (x=322..532) ---
    KSF_AddText(playerid, 322.0, 116.0, sprintf("SIRKUIT BALAP (%d/%d)", gKRace_ListPage[playerid] + 1, maxPage + 1), 2, 0.125, 0.68, 1, 0x8EFF78FF);

    gKSF_BtnPrev[playerid] = KSF_AddSprite(playerid, 492.0, 114.0, 18.0, 15.0, "LD_SPAC:white", 0x12261AEE, true);
    KSF_AddText(playerid, 501.0, 116.0, "<", 2, 0.125, 0.68, 2, 0xE2E8F0FF);

    gKSF_BtnNext[playerid] = KSF_AddSprite(playerid, 514.0, 114.0, 18.0, 15.0, "LD_SPAC:white", 0x12261AEE, true);
    KSF_AddText(playerid, 523.0, 116.0, ">", 2, 0.125, 0.68, 2, 0xE2E8F0FF);

    new start = gKRace_ListPage[playerid] * KRACE_ROWS_PER_PAGE;
    for (new r = 0; r < KRACE_ROWS_PER_PAGE; r++) {
        new Float:ry = 133.0 + (float(r) * 23.5);
        new tidx = start + r;
        if (tidx < gKRace_TrackCount && gKRace_Tracks[tidx][krtUsed]) {
            new bool:isSel = (tidx == selIdx);
            gKSF_BtnRow[playerid][r] = KSF_AddSprite(playerid, 322.0, ry, 210.0, 20.5, "LD_SPAC:white", isSel ? 0x0E2B19EE : 0x0E2B19DC, true);
            KSF_AddSprite(playerid, 322.0, ry, 3.0, 20.5, "LD_SPAC:white", isSel ? 0xEF4444FF : (gKRace_Tracks[tidx][krtIsCustom] ? 0xF59E0BFF : 0x1E3A29FF));
            KSF_AddText(playerid, 329.0, ry + 4.5,
                sprintf("%s %s", gKRace_Tracks[tidx][krtIsCustom] ? "~y~[CST]~w~" : "~g~~h~[LS]~w~", gKRace_Tracks[tidx][krtName]),
                1, 0.125, 0.66, 1, 0xF8FAFCFF);
            KSF_AddText(playerid, 528.0, ry + 5.0, sprintf("%d CP", gKRace_Tracks[tidx][krtCPCount]), 2, 0.105, 0.58, 3, 0x8EFF78FF);
        } else {
            KSF_AddSprite(playerid, 322.0, ry, 210.0, 20.5, "LD_SPAC:white", 0x07120B66);
        }
    }

    // Selected Track Telemetry & MySQL Fastest Record Card
    new q[160], recHolder[24], bestMs = 0;
    format(recHolder, sizeof(recHolder), "Belum Ada");
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `racer_name`, `best_ms` FROM `kajur_race_records` WHERE `track_id` = %d ORDER BY `best_ms` ASC LIMIT 1",
        gKRace_Tracks[selIdx][krtDBID]);
    new Cache:rc = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) {
        cache_get_value_name(0, "racer_name", recHolder, sizeof(recHolder));
        cache_get_value_name_int(0, "best_ms", bestMs);
    }
    cache_delete(rc);

    KSF_AddSprite(playerid, 322.0, 230.0, 210.0, 72.0, "LD_SPAC:white", 0x07120BE8);
    KSF_AddSprite(playerid, 322.0, 230.0, 210.0,  2.0, "LD_SPAC:white", 0x52FF2EFF);
    KSF_AddText(playerid, 329.0, 236.0, gKRace_Tracks[selIdx][krtName], 2, 0.135, 0.72, 1, 0xF8FAFCFF);
    KSF_AddText(playerid, 329.0, 250.0,
        sprintf("Pembuat: ~w~%s  -  ~g~~h~%d CP (%.2f km)", gKRace_Tracks[selIdx][krtCreator], cpCnt, gKRace_Tracks[selIdx][krtDistKm]),
        1, 0.12, 0.64, 1, 0x86B896FF);
    if (bestMs > 0) {
        KSF_AddText(playerid, 329.0, 262.0, sprintf("Rekor: ~y~%s ~w~(%d.%02d dtk)", recHolder, bestMs / 1000, (bestMs % 1000) / 10), 1, 0.12, 0.64, 1, 0xDCFCE7FF);
    } else {
        KSF_AddText(playerid, 329.0, 262.0, "Rekor: Belum ada (Jadilah yang tercepat!)", 1, 0.12, 0.64, 1, 0x86B896FF);
    }

    new stLine[84];
    if (gKRace_Running) format(stLine, sizeof(stLine), "~y~LIVE RACE: ~w~%s (%s)", gKRace_Tracks[gKRace_TrackIdx][krtName], FormatNumber(gKRace_Pot));
    else if (gKRace_LobbyOpen) format(stLine, sizeof(stLine), "~g~LOBI AKTIF: ~w~%d Pembalap (Bet %s)", KRace_CountRacers(), FormatNumber(gKRace_Bet));
    else format(stLine, sizeof(stLine), "~g~~h~Siap: ~w~Klik BUAT LOBI atau + BUAT TRACK!");
    KSF_AddText(playerid, 329.0, 276.0, stLine, 1, 0.12, 0.64, 1, 0x8EFF78FF);
    KSF_AddText(playerid, 329.0, 288.0, "Jaringan: ~g~Tablet Balap Terkoneksi", 1, 0.115, 0.60, 1, 0x86B896FF);

    // Bottom Right Action Buttons Row 1 (y=308)
    gKSF_BtnAct[playerid][0] = KSF_AddSprite(playerid, 322.0, 308.0, 72.0, 24.0, "LD_SPAC:white", 0x16B81AFF, true);
    KSF_AddText(playerid, 358.0, 314.5, gKRace_LobbyOpen ? "GABUNG" : "BUAT LOBI", 2, 0.115, 0.64, 2, 0xFFFFFFFF);

    gKSF_BtnAct[playerid][1] = KSF_AddSprite(playerid, 398.0, 308.0, 68.0, 24.0, "LD_SPAC:white", 0x16A34AFF, true);
    KSF_AddText(playerid, 432.0, 314.5, "MULAI", 2, 0.115, 0.64, 2, 0xFFFFFFFF);

    gKSF_BtnAct[playerid][2] = KSF_AddSprite(playerid, 470.0, 308.0, 62.0, 24.0, "LD_SPAC:white", 0xDC2626FF, true);
    KSF_AddText(playerid, 501.0, 314.5, "BATAL", 2, 0.115, 0.64, 2, 0xFFFFFFFF);

    // Bottom Right Action Buttons Row 2 (y=338)
    gKSF_BtnAct[playerid][3] = KSF_AddSprite(playerid, 322.0, 338.0, 122.0, 26.0, "LD_SPAC:white", 0xD97706FF, true);
    KSF_AddText(playerid, 383.0, 345.0, "+ BUAT TRACK", 2, 0.125, 0.68, 2, 0xFFFFFFFF);

    new bool:canDel = (gKRace_Tracks[selIdx][krtIsCustom] && (!strcmp(gKRace_Tracks[selIdx][krtCreator], ReturnName(playerid, 0), true) || AccountData[playerid][pAdmin] >= 4));
    gKSF_BtnAct[playerid][4] = KSF_AddSprite(playerid, 448.0, 338.0, 84.0, 26.0, "LD_SPAC:white", canDel ? 0x991B1BFF : 0x12261ADD, true);
    KSF_AddText(playerid, 490.0, 345.0, "HAPUS TRACK", 2, 0.11, 0.62, 2, canDel ? 0xFFFFFFFF : 0x4D7C5EFF);

    KSF_ShowAll(playerid);
    return 1;
}

// ========================= #3 INTERACTIVE 8-BALL BILLIARD (JOKS LOUNGE & RESTO) =========================

static KPool_ResetBalls()
{
    gKPool_CueX = KPOOL_TX;
    gKPool_CueY = KPOOL_TY - 0.55;
    if (gKPool_CueObj != INVALID_OBJECT_ID) SetDynamicObjectPos(gKPool_CueObj, gKPool_CueX, gKPool_CueY, KPOOL_TZ + 0.02);

    static const Float:triOff[6][2] = {
        {  0.00, 0.25 },
        { -0.10, 0.42 }, {  0.10, 0.42 },
        { -0.19, 0.58 }, {  0.00, 0.58 }, {  0.19, 0.58 }
    };
    for (new b = 0; b < 6; b++) {
        gKPool_BallAlive[b] = true;
        gKPool_BallPos[b][0] = KPOOL_TX + triOff[b][0];
        gKPool_BallPos[b][1] = KPOOL_TY + triOff[b][1];
        if (gKPool_BallObj[b] != INVALID_OBJECT_ID) {
            SetDynamicObjectPos(gKPool_BallObj[b], gKPool_BallPos[b][0], gKPool_BallPos[b][1], KPOOL_TZ + 0.02);
        }
    }
    return 1;
}

static KSF_RenderPoolHUD(playerid)
{
    KSF_DestroyUI(playerid);
    gKSF_UIMode[playerid] = KSF_UI_POOL;
    KajurUI_SetModalBusy(playerid, true);

    SetPlayerCameraPos(playerid, KPOOL_TX, KPOOL_TY - 1.65, KPOOL_TZ + 2.35);
    SetPlayerCameraLookAt(playerid, KPOOL_TX, KPOOL_TY + 0.15, KPOOL_TZ);

    KSF_AddSprite(playerid, 140.0, 354.0, 360.0, 62.0, "LD_SPAC:white", 0x07120BE2);
    KSF_AddSprite(playerid, 140.0, 354.0, 360.0,  2.0, "LD_SPAC:white", 0x22C55EFF);

    static const pNames[3][10] = { "PELAN", "SEDANG", "KERAS" };
    KSF_AddText(playerid, 150.0, 360.0,
        sprintf("BILLIARD JOKS LOUNGE  -  SKOR: ~g~%d  ~w~-  SUDUT: ~g~~h~%.0f  ~w~-  POWER: ~y~%s",
            gKPool_Score[playerid], gKPool_AimDeg[playerid], pNames[gKPool_PowerIdx[playerid]]),
        1, 0.145, 0.76, 1, 0xF8FAFCFF);

    gKSF_BtnAct[playerid][0] = KSF_AddSprite(playerid, 150.0, 382.0, 56.0, 26.0, "LD_SPAC:white", 0x0E2B19EE, true);
    KSF_AddText(playerid, 178.0, 390.0, "< KIRI", 2, 0.125, 0.68, 2, 0x8EFF78FF);

    gKSF_BtnAct[playerid][1] = KSF_AddSprite(playerid, 210.0, 382.0, 56.0, 26.0, "LD_SPAC:white", 0x0E2B19EE, true);
    KSF_AddText(playerid, 238.0, 390.0, "KANAN >", 2, 0.125, 0.68, 2, 0x8EFF78FF);

    gKSF_BtnAct[playerid][2] = KSF_AddSprite(playerid, 270.0, 382.0, 64.0, 26.0, "LD_SPAC:white", 0xD97706FF, true);
    KSF_AddText(playerid, 302.0, 390.0, "POWER", 2, 0.125, 0.68, 2, 0xFFFFFFFF);

    gKSF_BtnAct[playerid][3] = KSF_AddSprite(playerid, 338.0, 382.0, 68.0, 26.0, "LD_SPAC:white", 0x16A34AFF, true);
    KSF_AddText(playerid, 372.0, 390.0, "PUKUL!", 2, 0.135, 0.74, 2, 0xFFFFFFFF);

    gKSF_BtnAct[playerid][4] = KSF_AddSprite(playerid, 410.0, 382.0, 42.0, 26.0, "LD_SPAC:white", 0x1E3A29FF, true);
    KSF_AddText(playerid, 431.0, 390.0, "RESET", 2, 0.11, 0.62, 2, 0xE2E8F0FF);

    gKSF_BtnClose[playerid] = KSF_AddSprite(playerid, 456.0, 382.0, 36.0, 26.0, "LD_SPAC:white", 0xDC2626FF, true);
    KSF_AddText(playerid, 474.0, 390.0, "EXIT", 2, 0.115, 0.64, 2, 0xFFFFFFFF);

    KSF_ShowAll(playerid);
    return 1;
}

static KPool_Shoot(playerid)
{
    static const Float:pDist[3] = { 0.55, 1.05, 1.55 };
    new Float:dist = pDist[gKPool_PowerIdx[playerid]];
    new Float:ang = gKPool_AimDeg[playerid];

    new Float:nx = gKPool_CueX + (dist * floatsin(ang, degrees));
    new Float:ny = gKPool_CueY + (dist * floatcos(ang, degrees));

    if (nx < KPOOL_TX - 0.52) nx = KPOOL_TX - 0.52;
    if (nx > KPOOL_TX + 0.52) nx = KPOOL_TX + 0.52;
    if (ny < KPOOL_TY - 1.05) ny = KPOOL_TY - 1.05;
    if (ny > KPOOL_TY + 1.05) ny = KPOOL_TY + 1.05;

    MoveDynamicObject(gKPool_CueObj, nx, ny, KPOOL_TZ + 0.02, 2.2);
    gKPool_CueX = nx; gKPool_CueY = ny;
    ApplyAnimation(playerid, "POOL", "POOL_Med_Shot", 4.1, 0, 0, 0, 0, 0, 1);
    PlayerPlaySound(playerid, 31800, 0.0, 0.0, 0.0);

    new potted = 0;
    for (new b = 0; b < 6; b++) {
        if (!gKPool_BallAlive[b]) continue;
        new Float:dx = gKPool_BallPos[b][0] - nx, Float:dy = gKPool_BallPos[b][1] - ny;
        if (floatsqroot((dx * dx) + (dy * dy)) < 0.34) {
            new Float:bx = gKPool_BallPos[b][0] + (0.65 * floatsin(ang, degrees));
            new Float:by = gKPool_BallPos[b][1] + (0.65 * floatcos(ang, degrees));
            if (bx <= KPOOL_TX - 0.45 || bx >= KPOOL_TX + 0.45 || by <= KPOOL_TY - 0.95 || by >= KPOOL_TY + 0.95) {
                gKPool_BallAlive[b] = false;
                MoveDynamicObject(gKPool_BallObj[b], bx, by, KPOOL_TZ - 0.35, 2.5);
                gKPool_Score[playerid] += 10;
                potted++;
            } else {
                gKPool_BallPos[b][0] = bx; gKPool_BallPos[b][1] = by;
                MoveDynamicObject(gKPool_BallObj[b], bx, by, KPOOL_TZ + 0.02, 1.9);
            }
        }
    }
    if (potted > 0) {
        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "BOLA MASUK LUBANG!", sprintf("+%d Poin Billiard! Total Skor: %d", potted * 10, gKPool_Score[playerid]), 3000);
    }
    KSF_RenderPoolHUD(playerid);
    return 1;
}

// ========================= #6 BOM-BOM CAR HELPER =========================

static KBom_ClearSlot(slot)
{
    if (slot < 0 || slot >= KBOM_MAX_SLOTS) return 0;
    if (gKBom_Veh[slot] != INVALID_VEHICLE_ID && IsValidVehicle(gKBom_Veh[slot])) {
        DestroyVehicle(gKBom_Veh[slot]);
    }
    gKBom_Veh[slot] = INVALID_VEHICLE_ID;
    gKBom_Rider[slot] = INVALID_PLAYER_ID;
    gKBom_EndAt[slot] = 0;
    return 1;
}

// ========================= DIALOGS & CLICK HANDLERS =========================

Dialog:KRaceSetBet(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new bet = strval(inputtext);
    if (bet < 0 || bet > 2000) return SendErrorMessage(playerid, "Taruhan Street Race harus $0 - $2,000.");
    if (bet > 0 && GetMoney(playerid) < bet) return SendErrorMessage(playerid, "Uang cash kamu tidak cukup.");
    if (gKRace_LobbyOpen || gKRace_Running) return SendErrorMessage(playerid, "Sudah ada lobi balapan aktif!");

    new tr = gKRace_SelTrack[playerid];
    if (tr < 0 || tr >= gKRace_TrackCount || !gKRace_Tracks[tr][krtUsed]) return 1;

    if (bet > 0) GiveMoney(playerid, -bet);
    gKRace_LobbyOpen = true;
    gKRace_Running = false;
    gKRace_TrackIdx = tr;
    gKRace_Bet = bet;
    gKRace_Pot = bet;
    gKRace_Host = playerid;
    gKRace_InRace[playerid] = true;
    gKRace_PlayerCP[playerid] = 0;

    SetPlayerWaypoint(playerid, "Start Street Race", gKRace_Tracks[tr][krtX][0], gKRace_Tracks[tr][krtY][0], gKRace_Tracks[tr][krtZ][0]);
    // Concise broadcast (<= 115 chars) so SA-MP chat never clips hex color tags!
    SendClientMessageToAllEx(X11_LIGHTBLUE, "[RACE] "YELLOW"%s "WHITE"buka balapan "CYAN"%s "WHITE"(Bet %s) - "YELLOW"/balapan",
        ReturnName(playerid, 0), gKRace_Tracks[tr][krtName], FormatNumber(bet));
    if (gKSF_UIMode[playerid] == KSF_UI_RACE) KSF_RenderRaceUI(playerid);
    return 1;
}

forward KajurStreetFun_OnClickTD(playerid, Text:clickedid);
public KajurStreetFun_OnClickTD(playerid, Text:clickedid)
{
    if (gKSF_UIMode[playerid] == KSF_UI_NONE) return 0;
    if (Dialog_Opened(playerid)) return 1;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKSF_OpenTick[playerid] < 350) return 1;
        KajurStreetFun_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurStreetFun_OnClickPTD(playerid, PlayerText:playertextid);
public KajurStreetFun_OnClickPTD(playerid, PlayerText:playertextid)
{
    new mode = gKSF_UIMode[playerid];
    if (mode == KSF_UI_NONE) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (playertextid == gKSF_BtnClose[playerid]) {
        KajurStreetFun_CloseUI(playerid, true);
        return 1;
    }

    if (mode == KSF_UI_RACE) {
        if (playertextid == gKSF_BtnPrev[playerid]) {
            if (gKRace_ListPage[playerid] > 0) {
                gKRace_ListPage[playerid]--;
                gKRace_SelTrack[playerid] = gKRace_ListPage[playerid] * KRACE_ROWS_PER_PAGE;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                KSF_RenderRaceUI(playerid);
            }
            return 1;
        }
        if (playertextid == gKSF_BtnNext[playerid]) {
            new maxPage = (gKRace_TrackCount - 1) / KRACE_ROWS_PER_PAGE;
            if (gKRace_ListPage[playerid] < maxPage) {
                gKRace_ListPage[playerid]++;
                gKRace_SelTrack[playerid] = gKRace_ListPage[playerid] * KRACE_ROWS_PER_PAGE;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                KSF_RenderRaceUI(playerid);
            }
            return 1;
        }
        for (new r = 0; r < KRACE_ROWS_PER_PAGE; r++) {
            if (playertextid == gKSF_BtnRow[playerid][r]) {
                new tidx = (gKRace_ListPage[playerid] * KRACE_ROWS_PER_PAGE) + r;
                if (tidx < gKRace_TrackCount && gKRace_Tracks[tidx][krtUsed]) {
                    gKRace_SelTrack[playerid] = tidx;
                    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                    KSF_RenderRaceUI(playerid);
                }
                return 1;
            }
        }
        if (playertextid == gKSF_BtnAct[playerid][0]) { // BUAT LOBI / GABUNG
            if (gKRace_Running) return SendErrorMessage(playerid, "Balapan sedang berjalan, tunggu selesai!");
            if (!gKRace_LobbyOpen) {
                new tr = gKRace_SelTrack[playerid];
                Dialog_Show(playerid, KRaceSetBet, DIALOG_STYLE_INPUT, "Tablet Balap - Atur Taruhan",
                    WHITE"Sirkuit: "CYAN"%s "GREY"(%d CP - %.2f km)\n\n"WHITE"Masukkan biaya taruhan masuk ($0 - $2,000, pemenang ambil semua):",
                    "Buat Lobi", "Batal", gKRace_Tracks[tr][krtName], gKRace_Tracks[tr][krtCPCount], gKRace_Tracks[tr][krtDistKm]);
            } else {
                if (gKRace_InRace[playerid]) return SendErrorMessage(playerid, "Kamu sudah terdaftar di balapan ini.");
                if (KRace_CountRacers() >= 8) return SendErrorMessage(playerid, "Lobi balapan sudah penuh (maks 8 pembalap).");
                if (gKRace_Bet > 0 && GetMoney(playerid) < gKRace_Bet) return SendErrorMessage(playerid, "Cash kurang untuk taruhan %s.", FormatNumber(gKRace_Bet));
                if (gKRace_Bet > 0) { GiveMoney(playerid, -gKRace_Bet); gKRace_Pot += gKRace_Bet; }
                gKRace_InRace[playerid] = true;
                gKRace_PlayerCP[playerid] = 0;
                new tr = gKRace_TrackIdx;
                SetPlayerWaypoint(playerid, "Start Street Race", gKRace_Tracks[tr][krtX][0], gKRace_Tracks[tr][krtY][0], gKRace_Tracks[tr][krtZ][0]);
                ShowKajurToast(playerid, TOAST_SUCCESS, "GABUNG BALAPAN", "GPS dipasang ke titik Start! Bawa kendaraanmu kesana!", 4500);
                KSF_RenderRaceUI(playerid);
            }
            return 1;
        }
        if (playertextid == gKSF_BtnAct[playerid][1]) { // MULAI RACE
            if (!gKRace_LobbyOpen || gKRace_Running || gKRace_Host != playerid)
                return SendErrorMessage(playerid, "Hanya pembuat lobi yang bisa memulai balapan!");
            gKRace_Running = true;
            gKRace_LobbyOpen = false;
            gKRace_CountDown = 4;
            KajurStreetFun_CloseUI(playerid, true);
            new tr = gKRace_TrackIdx;
            foreach (new p : Player) {
                if (IsPlayerConnected(p) && gKRace_InRace[p]) {
                    gKRace_PlayerCP[p] = 0;
                    SetPlayerRaceCheckpoint(p, 0,
                        gKRace_Tracks[tr][krtX][0], gKRace_Tracks[tr][krtY][0], gKRace_Tracks[tr][krtZ][0],
                        gKRace_Tracks[tr][krtX][1], gKRace_Tracks[tr][krtY][1], gKRace_Tracks[tr][krtZ][1], 9.0);
                    ShowKajurToast(p, TOAST_WARNING, "BERSIAP!", "Balapan dimulai dalam 3 detik! Gas menuju CP merah!", 3500);
                }
            }
            return 1;
        }
        if (playertextid == gKSF_BtnAct[playerid][2]) { // BATAL / KELUAR
            if (gKRace_Host == playerid) {
                KRace_CancelAll(true);
                ShowKajurToast(playerid, TOAST_INFO, "RACE DIBATALKAN", "Lobi dibubarkan & uang taruhan dikembalikan utuh.", 3500);
            } else if (gKRace_InRace[playerid] && !gKRace_Running) {
                gKRace_InRace[playerid] = false;
                if (gKRace_Bet > 0) { GiveMoney(playerid, gKRace_Bet); gKRace_Pot -= gKRace_Bet; }
                ShowKajurToast(playerid, TOAST_INFO, "KELUAR RACE", "Kamu keluar lobi & taruhan dikembalikan.", 3500);
            }
            KSF_RenderRaceUI(playerid);
            return 1;
        }
        if (playertextid == gKSF_BtnAct[playerid][3]) { // + BUAT TRACK
            KajurStreetFun_CloseUI(playerid, true);
            cmd_buattrack(playerid, "");
            return 1;
        }
        if (playertextid == gKSF_BtnAct[playerid][4]) { // HAPUS TRACK
            new selIdx = gKRace_SelTrack[playerid];
            if (selIdx < 0 || selIdx >= gKRace_TrackCount || !gKRace_Tracks[selIdx][krtIsCustom])
                return ShowKajurToast(playerid, TOAST_WARNING, "TRACK BAWAAN", "Track bawaan kota tidak bisa dihapus (hanya track custom [CST]).", 3500);
            if (strcmp(gKRace_Tracks[selIdx][krtCreator], ReturnName(playerid, 0), true) != 0 && AccountData[playerid][pAdmin] < 4)
                return ShowKajurToast(playerid, TOAST_ERROR, "BUKAN PEMBUAT", "Hanya pembuat track atau Admin yang bisa menghapus track ini.", 3500);
            if ((gKRace_LobbyOpen || gKRace_Running) && gKRace_TrackIdx == selIdx)
                return ShowKajurToast(playerid, TOAST_ERROR, "SEDANG DIPAKAI", "Track sedang digunakan balapan, tidak bisa dihapus sekarang.", 3500);

            new q[160];
            mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_race_tracks` WHERE `id` = %d", gKRace_Tracks[selIdx][krtSQLID]);
            new Cache:dc = mysql_query(g_iHandle, q);
            cache_delete(dc);

            KRace_LoadCustomTracks();
            gKRace_SelTrack[playerid] = 0;
            gKRace_ListPage[playerid] = 0;
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_INFO, "TRACK DIHAPUS", "Track custom berhasil dihapus dari Tablet Balap.", 3500);
            KSF_RenderRaceUI(playerid);
            return 1;
        }
    } else if (mode == KSF_UI_POOL) {
        if (playertextid == gKSF_BtnAct[playerid][0]) { gKPool_AimDeg[playerid] -= 12.0; if (gKPool_AimDeg[playerid] < 0.0) gKPool_AimDeg[playerid] += 360.0; KSF_RenderPoolHUD(playerid); return 1; }
        if (playertextid == gKSF_BtnAct[playerid][1]) { gKPool_AimDeg[playerid] += 12.0; if (gKPool_AimDeg[playerid] >= 360.0) gKPool_AimDeg[playerid] -= 360.0; KSF_RenderPoolHUD(playerid); return 1; }
        if (playertextid == gKSF_BtnAct[playerid][2]) { gKPool_PowerIdx[playerid] = (gKPool_PowerIdx[playerid] + 1) % 3; KSF_RenderPoolHUD(playerid); return 1; }
        if (playertextid == gKSF_BtnAct[playerid][3]) { KPool_Shoot(playerid); return 1; }
        if (playertextid == gKSF_BtnAct[playerid][4]) { KPool_ResetBalls(); gKPool_Score[playerid] = 0; KSF_RenderPoolHUD(playerid); return 1; }
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:balapan(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    if (!KRace_HasTablet(playerid)) {
        ShowKajurToast(playerid, TOAST_ERROR, "BUTUH TABLET BALAP", "Beli Tablet Balap di Black Market atau lewat jaringan Geng Mobil!", 4800);
        return SendErrorMessage(playerid, "Kamu tidak memiliki item Tablet Balap! Beli di Black Market ($1,200) atau hubungi Geng Mobil.");
    }
    cmd_ame(playerid, "mengeluarkan Tablet Balap ilegal untuk mengecek rute jalanan");
    gKSF_OpenTick[playerid] = GetTickCount();
    KSF_RenderRaceUI(playerid);
    SelectTextDraw(playerid, 0xEF4444FF);
    return 1;
}

CMD:streetrace(playerid, params[]) return cmd_balapan(playerid, params);

CMD:buattrack(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    if (!KRace_HasTablet(playerid)) {
        ShowKajurToast(playerid, TOAST_ERROR, "BUTUH TABLET BALAP", "Beli Tablet Balap di Black Market atau lewat Geng Mobil untuk membuat track!", 4500);
        return SendErrorMessage(playerid, "Kamu membutuhkan Tablet Balap untuk membuat track balap liar!");
    }
    if (gKRace_TrackCount >= KRACE_MAX_TRACKS)
        return SendErrorMessage(playerid, "Kapasitas track custom sudah penuh (%d/%d). Hapus track lama di Tablet Balap dulu.", gKRace_TrackCount, KRACE_MAX_TRACKS);
    if (gKRace_InRace[playerid])
        return SendErrorMessage(playerid, "Selesaikan balapan aktif terlebih dahulu.");

    gKRace_BuildActive[playerid] = true;
    gKRace_BuildCount[playerid] = 0;
    KRace_UpdateBuilderHUD(playerid);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_INFO, "MODE BUAT TRACK", "Kendarai mobil di jalan -> ketik /addcp (min 3 CP) lalu /savetrack [Nama]!", 5500);
    return 1;
}

CMD:addcp(playerid, params[])
{
    if (!gKRace_BuildActive[playerid])
        return SendErrorMessage(playerid, "Aktifkan mode buat track dulu lewat /buattrack atau tombol + BUAT TRACK di /balapan.");
    if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0)
        return SendErrorMessage(playerid, "Checkpoint track balap hanya bisa dipasang di jalanan luar (World 0)!");

    new cnt = gKRace_BuildCount[playerid];
    if (cnt >= KRACE_MAX_CPS)
        return SendErrorMessage(playerid, "Maksimal %d checkpoint tercapai! Ketik /savetrack [Nama Track] untuk menyimpan.", KRACE_MAX_CPS);

    new Float:px, Float:py, Float:pz;
    if (IsPlayerInAnyVehicle(playerid)) GetVehiclePos(GetPlayerVehicleID(playerid), px, py, pz);
    else GetPlayerPos(playerid, px, py, pz);

    if (cnt > 0) {
        new Float:dx = px - gKRace_BuildX[playerid][cnt - 1];
        new Float:dy = py - gKRace_BuildY[playerid][cnt - 1];
        if (floatsqroot((dx * dx) + (dy * dy)) < 25.0)
            return SendErrorMessage(playerid, "Jarak dari CP sebelumnya terlalu dekat (minimal 25 meter di jalan)!");
    }

    gKRace_BuildX[playerid][cnt] = px;
    gKRace_BuildY[playerid][cnt] = py;
    gKRace_BuildZ[playerid][cnt] = pz;
    gKRace_BuildCount[playerid]++;

    SetPlayerRaceCheckpoint(playerid, 0, px, py, pz, px, py, pz, 7.5);
    KRace_UpdateBuilderHUD(playerid);
    PlayerPlaySound(playerid, 1138, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("CHECKPOINT #%d DIPASANG", gKRace_BuildCount[playerid]),
        (gKRace_BuildCount[playerid] >= 3) ? "Lanjut /addcp atau ketik /savetrack [Nama] untuk simpan!" : "Tambah minimal 3 titik CP sebelum menyimpan.", 3500);
    return 1;
}

CMD:savetrack(playerid, params[])
{
    if (!gKRace_BuildActive[playerid])
        return SendErrorMessage(playerid, "Kamu tidak sedang dalam mode buat track (/buattrack).");
    if (gKRace_BuildCount[playerid] < 3)
        return SendErrorMessage(playerid, "Minimal butuh 3 checkpoint sebelum menyimpan track! (Saat ini: %d CP)", gKRace_BuildCount[playerid]);
    if (gKRace_TrackCount >= KRACE_MAX_TRACKS)
        return SendErrorMessage(playerid, "Slot track custom sudah penuh.");

    new rawName[28], cleanName[28];
    if (sscanf(params, "s[28]", rawName) || strlen(rawName) < 3 || strlen(rawName) > 24)
        return SendSyntaxMessage(playerid, "/savetrack [Nama Track 3-24 huruf] (Contoh: /savetrack Grove Drift Run)");

    KRace_Sanitize(rawName, cleanName, sizeof(cleanName));

    new cpData[512], cnt = gKRace_BuildCount[playerid];
    cpData[0] = EOS;
    for (new i = 0; i < cnt; i++) {
        format(cpData, sizeof(cpData), "%s%.1f,%.1f,%.1f%s",
            cpData, gKRace_BuildX[playerid][i], gKRace_BuildY[playerid][i], gKRace_BuildZ[playerid][i], (i < cnt - 1) ? ";" : "");
    }

    new q[720];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_race_tracks` (`name`, `creator_name`, `cp_count`, `cp_data`) VALUES ('%e', '%e', %d, '%e')",
        cleanName, ReturnName(playerid, 0), cnt, cpData);
    new Cache:ins = mysql_query(g_iHandle, q);
    cache_delete(ins);

    KRace_StopBuilder(playerid);
    KRace_LoadCustomTracks();

    // Jump straight to the newly saved custom track in the Racing Tablet!
    new newIdx = gKRace_TrackCount - 1;
    if (newIdx < 0) newIdx = 0;
    gKRace_SelTrack[playerid] = newIdx;
    gKRace_ListPage[playerid] = newIdx / KRACE_ROWS_PER_PAGE;
    gKSF_OpenTick[playerid] = GetTickCount();
    KSF_RenderRaceUI(playerid);
    SelectTextDraw(playerid, 0xEF4444FF);
    PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "TRACK CUSTOM TERSIMPAN!", sprintf("Track '%s' (%d CP) siap dipakai balapan di Map GTA!", cleanName, cnt), 5000);
    return 1;
}

CMD:bataltrack(playerid, params[])
{
    if (!gKRace_BuildActive[playerid]) return SendErrorMessage(playerid, "Kamu tidak sedang membuat track.");
    KRace_StopBuilder(playerid);
    ShowKajurToast(playerid, TOAST_INFO, "TRACK DIBATALKAN", "Pembuatan track custom dibatalkan.", 3000);
    return 1;
}

CMD:billiard(playerid, params[])
{
    if (!IsPlayerInRangeOfPoint(playerid, 4.5, KPOOL_TX, KPOOL_TY, KPOOL_TZ)) {
        SetPlayerWaypoint(playerid, "Billiard JOKS Lounge", KPOOL_TX, KPOOL_TY, KPOOL_TZ);
        return SendErrorMessage(playerid, "Datangi meja Billiard di JOKS Lounge & Resto (GPS dipasang!).");
    }
    if (gKPool_Player != INVALID_PLAYER_ID && gKPool_Player != playerid && IsPlayerConnected(gKPool_Player))
        return SendErrorMessage(playerid, "Meja Billiard sedang dipakai oleh %s!", ReturnName(gKPool_Player, 0));

    gKPool_Player = playerid;
    gKSF_OpenTick[playerid] = GetTickCount();
    KSF_RenderPoolHUD(playerid);
    SelectTextDraw(playerid, 0x22C55EFF);
    return 1;
}

CMD:pool(playerid, params[]) return cmd_billiard(playerid, params);

CMD:boxing(playerid, params[])
{
    new targetid, bet = 0;
    if (sscanf(params, "uD(0)", targetid, bet))
        return SendSyntaxMessage(playerid, "/boxing [ID/Nama Lawan] [Taruhan $0-$5000] (atau /terimaboxing)");
    if (!IsPlayerConnected(targetid) || targetid == playerid)
        return SendErrorMessage(playerid, "Lawan duel boxing tidak valid.");
    if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pOnDuty] || PlayerData[playerid][pJailTime] > 0 || GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Kamu harus berdiri On-Foot, Off-Duty & tidak cedera/diborgol/penjara.");
    if (PlayerData[targetid][pInjured] || PlayerData[targetid][pCuffed] || PlayerData[targetid][pOnDuty] || PlayerData[targetid][pJailTime] > 0 || GetPlayerState(targetid) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Lawan harus berdiri On-Foot, Off-Duty & tidak cedera/diborgol/penjara.");
    if (GetPlayerInterior(playerid) != GetPlayerInterior(targetid) || GetPlayerVirtualWorld(playerid) != GetPlayerVirtualWorld(targetid))
        return SendErrorMessage(playerid, "Lawan harus berada di interior dan dunia yang sama.");
    if (bet < 0 || bet > 5000) return SendErrorMessage(playerid, "Taruhan boxing maksimal $5,000.");
    if (GetMoney(playerid) < bet) return SendErrorMessage(playerid, "Uang cash kamu tidak cukup.");
    if (gKBox_Opponent[playerid] != INVALID_PLAYER_ID || gKBox_Opponent[targetid] != INVALID_PLAYER_ID)
        return SendErrorMessage(playerid, "Salah satu peserta sedang dalam pertandingan boxing!");

    new Float:px, Float:py, Float:pz; GetPlayerPos(playerid, px, py, pz);
    if (!IsPlayerInRangeOfPoint(targetid, 8.0, px, py, pz))
        return SendErrorMessage(playerid, "Lawan harus berada dekat denganmu (maks 8m).");

    gKBox_OfferFrom[targetid] = playerid;
    gKBox_OfferBet[targetid] = bet;
    ShowKajurToast(playerid, TOAST_INFO, "TANTANGAN BOXING", sprintf("Menantang %s duel tinju (Taruhan: %s).", ReturnName(targetid, 0), FormatNumber(bet)), 4500);
    ShowKajurToast(targetid, TOAST_WARNING, "TANTANGAN BOXING!", sprintf("%s menantangmu boxing (Taruhan %s)! Ketik /terimaboxing", ReturnName(playerid, 0), FormatNumber(bet)), 6000);
    return 1;
}

CMD:terimaboxing(playerid, params[])
{
    new opp = gKBox_OfferFrom[playerid];
    new bet = gKBox_OfferBet[playerid];
    if (opp == INVALID_PLAYER_ID || !IsPlayerConnected(opp)) {
        gKBox_OfferFrom[playerid] = INVALID_PLAYER_ID;
        return SendErrorMessage(playerid, "Tidak ada tantangan boxing yang aktif.");
    }
    if (gKBox_Opponent[playerid] != INVALID_PLAYER_ID || gKBox_Opponent[opp] != INVALID_PLAYER_ID) {
        gKBox_OfferFrom[playerid] = INVALID_PLAYER_ID;
        return SendErrorMessage(playerid, "Salah satu peserta sudah berada dalam pertandingan boxing lain!");
    }
    if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pOnDuty] || PlayerData[playerid][pJailTime] > 0 || GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Kamu harus berdiri On-Foot, Off-Duty & tidak cedera/diborgol/penjara.");
    if (PlayerData[opp][pInjured] || PlayerData[opp][pCuffed] || PlayerData[opp][pOnDuty] || PlayerData[opp][pJailTime] > 0 || GetPlayerState(opp) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Penantang saat ini tidak siap bertarung On-Foot/Off-Duty.");
    if (GetPlayerInterior(playerid) != GetPlayerInterior(opp) || GetPlayerVirtualWorld(playerid) != GetPlayerVirtualWorld(opp))
        return SendErrorMessage(playerid, "Kamu dan penantang harus berada di ruangan yang sama.");
    new Float:ox, Float:oy, Float:oz; GetPlayerPos(opp, ox, oy, oz);
    if (!IsPlayerInRangeOfPoint(playerid, 8.0, ox, oy, oz))
        return SendErrorMessage(playerid, "Dekati penantang (maks 8m) untuk memulai duel boxing!");
    if (bet > 0 && (GetMoney(playerid) < bet || GetMoney(opp) < bet))
        return SendErrorMessage(playerid, "Salah satu petarung tidak memiliki cukup uang taruhan.");

    if (bet > 0) { GiveMoney(playerid, -bet); GiveMoney(opp, -bet); }
    gKBox_OfferFrom[playerid] = INVALID_PLAYER_ID;
    gKBox_Opponent[playerid] = opp;
    gKBox_Opponent[opp] = playerid;
    gKBox_ActiveBet[playerid] = bet;
    gKBox_ActiveBet[opp] = bet;

    GetPlayerHealth(playerid, gKBox_SavedHP[playerid]); GetPlayerArmour(playerid, gKBox_SavedArm[playerid]);
    GetPlayerHealth(opp, gKBox_SavedHP[opp]); GetPlayerArmour(opp, gKBox_SavedArm[opp]);

    SetPlayerHealth(playerid, 100.0); SetPlayerArmour(playerid, 0.0); SetPlayerFightingStyle(playerid, FIGHT_STYLE_BOXING); SetPlayerArmedWeapon(playerid, 0);
    SetPlayerHealth(opp, 100.0); SetPlayerArmour(opp, 0.0); SetPlayerFightingStyle(opp, FIGHT_STYLE_BOXING); SetPlayerArmedWeapon(opp, 0);

    ShowKajurToast(playerid, TOAST_SUCCESS, "DUEL BOXING DIMULAI!", sprintf("Hajar %s dengan tangan kosong! (Pot: %s)", ReturnName(opp, 0), FormatNumber(bet * 2)), 4500);
    ShowKajurToast(opp, TOAST_SUCCESS, "DUEL BOXING DIMULAI!", sprintf("Hajar %s dengan tangan kosong! (Pot: %s)", ReturnName(playerid, 0), FormatNumber(bet * 2)), 4500);
    return 1;
}

CMD:bombom(playerid, params[])
{
    if (!IsPlayerInRangeOfPoint(playerid, 20.0, 390.0, -2030.0, 7.84)) {
        SetPlayerWaypoint(playerid, "Arena Bom-Bom Car Pier", 390.0, -2030.0, 7.84);
        return SendErrorMessage(playerid, "Datangi Arena Bom-Bom Car di Santa Maria Pier (GPS dipasang!).");
    }
    if (IsPlayerInAnyVehicle(playerid)) return SendErrorMessage(playerid, "Turun dari kendaraan dulu.");
    if (GetMoney(playerid) < 25) return SendErrorMessage(playerid, "Tiket main Bom-Bom Car (3 menit) adalah $25.");

    new slot = -1;
    for (new i = 0; i < KBOM_MAX_SLOTS; i++) if (gKBom_Rider[i] == INVALID_PLAYER_ID) { slot = i; break; }
    if (slot == -1) return SendErrorMessage(playerid, "Semua 4 mobil Bom-Bom Car sedang dipakai!");

    GiveMoney(playerid, -25);
    gKBom_Veh[slot] = CreateVehicle(571, gKBom_Spawns[slot][0], gKBom_Spawns[slot][1], gKBom_Spawns[slot][2], gKBom_Spawns[slot][3], random(120), random(120), 600);
    gKBom_Rider[slot] = playerid;
    gKBom_EndAt[slot] = gettime() + 180;
    PutPlayerInVehicle(playerid, gKBom_Veh[slot], 0);
    SetEngineStatus(gKBom_Veh[slot], 1);
    ShowKajurToast(playerid, TOAST_SUCCESS, "BOM-BOM CAR!", "Selamat bermain 3 menit di Arena Bom-Bom Car Pier!", 4000);
    return 1;
}

CMD:bianglala(playerid, params[])
{
    SetPlayerWaypoint(playerid, "Bianglala Santa Maria Pier", 389.77, -2028.46, 7.84);
    ShowKajurToast(playerid, TOAST_INFO, "WAHANA BIANGLALA", "Rute GPS dipasang ke Bianglala & Bom-Bom Car Santa Maria Pier!", 4000);
    return 1;
}

// ========================= TICKER & HOOKS =========================

forward KSF_SecondTick();
public KSF_SecondTick()
{
    new now = gettime();

    if (gKWheel_Obj != INVALID_OBJECT_ID) {
        gKWheel_RotX += 4.5;
        if (gKWheel_RotX >= 360.0) gKWheel_RotX -= 360.0;
        MoveDynamicObject(gKWheel_Obj, 389.77, -2028.46, 22.00 + 0.001, 0.01, gKWheel_RotX, 0.0, 0.0);
    }

    if (gKRace_Running && gKRace_CountDown > 0) {
        gKRace_CountDown--;
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && gKRace_InRace[p]) {
                if (gKRace_CountDown > 0) GameTextForPlayer(p, sprintf("~y~%d", gKRace_CountDown), 900, 3);
                else {
                    GameTextForPlayer(p, "~g~GO!!", 1500, 3);
                    PlayerPlaySound(p, 1057, 0.0, 0.0, 0.0);
                }
            }
        }
        if (gKRace_CountDown == 0) gKRace_StartTick = GetTickCount();
    }

    for (new i = 0; i < KBOM_MAX_SLOTS; i++) {
        if (gKBom_Rider[i] != INVALID_PLAYER_ID) {
            new r = gKBom_Rider[i];
            if (!IsPlayerConnected(r) || now >= gKBom_EndAt[i] || GetPlayerVehicleID(r) != gKBom_Veh[i]) {
                if (IsPlayerConnected(r) && now >= gKBom_EndAt[i]) ShowKajurToast(r, TOAST_INFO, "WAKTU HABIS", "Sesi bermain Bom-Bom Car selesai!", 3000);
                KBom_ClearSlot(i);
            }
        }
    }
    return 1;
}

static KBox_FinishMatch(winner, loser, bool:byDisconnect)
{
    new pot = gKBox_ActiveBet[winner] * 2;
    gKBox_Opponent[winner] = INVALID_PLAYER_ID;
    gKBox_Opponent[loser] = INVALID_PLAYER_ID;
    gKBox_ActiveBet[winner] = 0;
    gKBox_ActiveBet[loser] = 0;

    if (IsPlayerConnected(winner)) {
        if (pot > 0) GiveMoney(winner, pot);
        SetPlayerHealth(winner, gKBox_SavedHP[winner]);
        SetPlayerArmour(winner, gKBox_SavedArm[winner]);
        SetPlayerFightingStyle(winner, FIGHT_STYLE_NORMAL);
        ShowKajurToast(winner, TOAST_SUCCESS, "MENANG BOXING!",
            sprintf("Kamu mengalahkan %s%s! Hadiah: +%s", ReturnName(loser, 0), byDisconnect ? " (WO)" : "", FormatNumber(pot)), 5000);
    }
    if (IsPlayerConnected(loser) && !byDisconnect) {
        SetPlayerHealth(loser, gKBox_SavedHP[loser]);
        SetPlayerArmour(loser, gKBox_SavedArm[loser]);
        SetPlayerFightingStyle(loser, FIGHT_STYLE_NORMAL);
        ShowKajurToast(loser, TOAST_ERROR, "KALAH BOXING", sprintf("Kamu dikalahkan %s di ronde tinju.", ReturnName(winner, 0)), 4500);
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    new Cache:q1 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_race_records` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `track_id` INT NOT NULL,\
            `racer_name` VARCHAR(24) NOT NULL,\
            `best_ms` INT NOT NULL,\
            INDEX `idx_race_tr` (`track_id`, `best_ms`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q1);

    // Upgrade existing track_id column safely from TINYINT to INT for custom tracks!
    new Cache:q1b = mysql_query(g_iHandle, "ALTER TABLE `kajur_race_records` MODIFY COLUMN `track_id` INT NOT NULL;");
    cache_delete(q1b);

    new Cache:q2 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_race_tracks` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `name` VARCHAR(28) NOT NULL,\
            `creator_name` VARCHAR(24) NOT NULL,\
            `cp_count` TINYINT NOT NULL DEFAULT 3,\
            `cp_data` TEXT NOT NULL,\
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q2);

    KRace_LoadCustomTracks();

    // Spawn 3D Pool Table & Balls at JOKS Lounge & Resto
    CreateDynamicObject(2964, KPOOL_TX, KPOOL_TY, KPOOL_TZ - 0.90, 0.0, 0.0, 0.0, 0, 0, -1, 40.0);
    CreateDynamic3DTextLabel("[MEJA BILLIARD 8-BALL]\n{D8F3DC}Tekan [ALT/N] atau /billiard", 0x22C55EEE, KPOOL_TX, KPOOL_TY, KPOOL_TZ + 0.50, 6.0);
    gKPool_CueObj = CreateDynamicObject(3003, KPOOL_TX, KPOOL_TY - 0.55, KPOOL_TZ + 0.02, 0.0, 0.0, 0.0, 0, 0, -1, 30.0);
    for (new b = 0; b < 6; b++) {
        gKPool_BallObj[b] = CreateDynamicObject(3100 + b, KPOOL_TX, KPOOL_TY, KPOOL_TZ + 0.02, 0.0, 0.0, 0.0, 0, 0, -1, 30.0);
    }
    KPool_ResetBalls();

    // Spawn Santa Maria Pier Ferris Wheel & Bom-Bom Car Label
    CreateDynamicObject(18878, 389.77, -2028.46, 22.00, 0.0, 0.0, 0.0, 0, 0, -1, 250.0);
    gKWheel_Obj = CreateDynamicObject(18877, 389.77, -2028.46, 22.00, 0.0, 0.0, 0.0, 0, 0, -1, 250.0);
    CreateDynamic3DTextLabel("[ARENA BOM-BOM CAR PIER]\n{D8F3DC}Tiket $25 (3 Menit) - Ketik /bombom", 0x52FF2EEE, 390.0, -2028.0, 8.80, 12.0);

    if (gKSF_Timer != -1) KillTimer(gKSF_Timer);
    gKSF_Timer = SetTimer("KSF_SecondTick", 1000, true);
    printf("[Green Line Module] Racing Tablet (%d Tracks loaded), Billiard, Boxing, Bom-Bom & Ferris Wheel loaded.", gKRace_TrackCount);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKSF_UIMode[playerid] = KSF_UI_NONE;
    gKSF_TDCount[playerid] = 0;
    for (new i = 0; i < KSF_MAX_PTD; i++) gKSF_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKRace_InRace[playerid] = false;
    gKRace_SelTrack[playerid] = 0;
    gKRace_ListPage[playerid] = 0;
    gKRace_BuildActive[playerid] = false;
    gKRace_BuildCount[playerid] = 0;
    gKRace_BuildHudBg[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKRace_BuildHudTxt[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKBox_OfferFrom[playerid] = INVALID_PLAYER_ID;
    gKBox_Opponent[playerid] = INVALID_PLAYER_ID;
    gKPool_AimDeg[playerid] = 0.0;
    gKPool_Score[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurStreetFun_CloseUI(playerid, false);
    KRace_StopBuilder(playerid);
    gKBox_OfferFrom[playerid] = INVALID_PLAYER_ID;
    foreach (new p : Player) {
        if (gKBox_OfferFrom[p] == playerid) gKBox_OfferFrom[p] = INVALID_PLAYER_ID;
    }
    if (gKBox_Opponent[playerid] != INVALID_PLAYER_ID) {
        KBox_FinishMatch(gKBox_Opponent[playerid], playerid, true);
    }
    if (gKRace_Host == playerid && gKRace_LobbyOpen) KRace_CancelAll(true);
    gKRace_InRace[playerid] = false;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    KajurStreetFun_CloseUI(playerid, false);
    KRace_StopBuilder(playerid);
    gKBox_OfferFrom[playerid] = INVALID_PLAYER_ID;
    if (gKBox_Opponent[playerid] != INVALID_PLAYER_ID) {
        KBox_FinishMatch(gKBox_Opponent[playerid], playerid, false);
    }
    if (gKRace_Host == playerid && gKRace_LobbyOpen) KRace_CancelAll(true);
    return 1;
}

hook OnPlayerEnterRaceCP(playerid)
{
    if (gKRace_Running && gKRace_InRace[playerid] && GetPlayerState(playerid) == PLAYER_STATE_DRIVER) {
        new tr = gKRace_TrackIdx;
        new lastCP = gKRace_Tracks[tr][krtCPCount] - 1;
        new cp = gKRace_PlayerCP[playerid];
        if (cp < lastCP) {
            gKRace_PlayerCP[playerid]++;
            new nxt = gKRace_PlayerCP[playerid];
            new type = (nxt == lastCP) ? 1 : 0;
            new nxt2 = (nxt < lastCP) ? (nxt + 1) : lastCP;
            SetPlayerRaceCheckpoint(playerid, type,
                gKRace_Tracks[tr][krtX][nxt],  gKRace_Tracks[tr][krtY][nxt],  gKRace_Tracks[tr][krtZ][nxt],
                gKRace_Tracks[tr][krtX][nxt2], gKRace_Tracks[tr][krtY][nxt2], gKRace_Tracks[tr][krtZ][nxt2], 9.0);
            PlayerPlaySound(playerid, 1138, 0.0, 0.0, 0.0);
        } else {
            new elapsed = GetTickCount() - gKRace_StartTick;
            if (elapsed < 1000) elapsed = 1000;
            new winPot = gKRace_Pot;
            new dbTrackID = gKRace_Tracks[tr][krtDBID];
            new trName[28];
            format(trName, sizeof(trName), "%s", gKRace_Tracks[tr][krtName]);
            KRace_CancelAll(false);

            if (winPot > 0) GiveMoney(playerid, winPot);
            CallLocalFunction("KajurPass_AddXP", "dds", playerid, 45, "Juara Street Race");

            new q[220];
            mysql_format(g_iHandle, q, sizeof(q), "INSERT INTO `kajur_race_records` (`track_id`, `racer_name`, `best_ms`) VALUES (%d, '%e', %d)",
                dbTrackID, ReturnName(playerid, 0), elapsed);
            mysql_tquery(g_iHandle, q);

            SendClientMessageToAllEx(COLOR_GREEN, "[RACE] "YELLOW"%s "WHITE"juara %s (%d.%02d dtk, Pot "GREEN"%s"WHITE")!",
                ReturnName(playerid, 0), trName, elapsed / 1000, (elapsed % 1000) / 10, FormatNumber(winPot));
        }
    }
    return 1;
}

hook OnPlayerTakeDamage(playerid, issuerid, Float:amount, weaponid, bodypart)
{
    if (gKBox_Opponent[playerid] != INVALID_PLAYER_ID && issuerid == gKBox_Opponent[playerid]) {
        if (weaponid > 1) {
            SetPlayerArmedWeapon(issuerid, 0);
            return 1;
        }
        new Float:hp; GetPlayerHealth(playerid, hp);
        if (hp - amount <= 12.0) {
            KBox_FinishMatch(issuerid, playerid, false);
        }
    }
    return 1;
}

hook OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (gKSF_UIMode[playerid] != KSF_UI_NONE && !Dialog_Opened(playerid)) {
        gKSF_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, (gKSF_UIMode[playerid] == KSF_UI_RACE) ? 0xEF4444FF : 0x22C55EFF);
    }
    return 1;
}
