/*==============================================================================
    Green Line Roleplay - Circuit Override ATM Hacking Minigame
    Module: modules/kajur/greenline_atm_hack.pwn

    Ported & Upgraded from Nexora (Full Rebrand Green Line + Neon Green Theme):
      - Command: /bobolatm, /hackatm
      - 4x4 Interactive Circuit Board Tile Rotation Puzzle (Full TextDraw)
      - Requires Lockpick + Near ATM Machine + 15 Minute Cooldown
      - Rewards $2,500 - $6,000 Dirty Money + Alerts SAPD On-Duty
==============================================================================*/

#if defined _GL_ATM_HACK_INC
    #endinput
#endif
#define _GL_ATM_HACK_INC

#define GLAH_CELLS        16
#define GLAH_CELL_SIZE    38.0
#define GLAH_CELL_STEP    43.0
#define GLAH_BOARD_X      236.0
#define GLAH_BOARD_Y      180.0

#define GLAH_ATTEMPTS     3
#define GLAH_TIME         45
#define GLAH_REWARD_MIN   2500
#define GLAH_REWARD_MAX   6000
#define GLAH_COOLDOWN     900

// Neon Green Line Palette
#define GLAH_BG           0x07120BFF
#define GLAH_HEAD         0x0A1A10FF
#define GLAH_GAME         0x050E08FF
#define GLAH_CARD         0x0E2216FF
#define GLAH_CELLBG       0x102819FF
#define GLAH_HUB          0x1E422BFF
#define GLAH_PIPE         0x86A896FF
#define GLAH_PATH         0x39FF14FF
#define GLAH_ACCENT       0x16A34AFF
#define GLAH_GREEN        0x39FF14FF
#define GLAH_YELLOW       0xFACC15FF
#define GLAH_RED          0xEF4444FF
#define GLAH_TEXT         0xECFDF5FF
#define GLAH_MUTED        0x86A896FF
#define GLAH_DIM          0x648270FF
#define GLAH_WHITE        0xFFFFFFFF

static gAH_Mask[GLAH_CELLS];
static gAH_Rot[GLAH_CELLS];
static gAH_User = INVALID_PLAYER_ID;
static gAH_Attempts = 0;
static gAH_Time = 0;
static gAH_CloseAt = 0;
static gAH_Cooldown[MAX_PLAYERS] = {0, ...};
static bool:gAH_Active = false;
static bool:gAH_Locked = false;
static bool:gAH_Created = false;

static const gAH_Path[7] = {0, 1, 5, 6, 10, 11, 15};

static Text:gAH_Panel, Text:gAH_Head, Text:gAH_LogoBox, Text:gAH_LogoGlyph, Text:gAH_Brand, Text:gAH_BrandSub;
static Text:gAH_StatusPill, Text:gAH_Status, Text:gAH_Title, Text:gAH_Subtitle, Text:gAH_AtmId;
static Text:gAH_StatBox[3], Text:gAH_StatLabel[3], Text:gAH_StatValue[3];
static Text:gAH_Game, Text:gAH_GameTitle, Text:gAH_GameHint, Text:gAH_Help;
static Text:gAH_ProgBg, Text:gAH_ProgFill, Text:gAH_ProgLabelL, Text:gAH_ProgLabelR, Text:gAH_Message;
static Text:gAH_BtnStartBox, Text:gAH_BtnStartTxt, Text:gAH_BtnResetBox, Text:gAH_BtnResetTxt, Text:gAH_BtnCloseBox, Text:gAH_BtnCloseTxt;
static Text:gAH_FootL, Text:gAH_FootR, Text:gAH_StartLbl, Text:gAH_FinishLbl;
static Text:gAH_Cell[GLAH_CELLS], Text:gAH_Hub[GLAH_CELLS], Text:gAH_Arm[GLAH_CELLS][4];

// ========================= HELPERS =========================

static Text:GLAH_Box(Float:x, Float:y, Float:w, Float:h, color)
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
    return td;
}

static Text:GLAH_Text(Float:x, Float:y, const str[], color, font, Float:sx, Float:sy, align)
{
    new Text:td = TextDrawCreate(x, y, str);
    TextDrawLetterSize(td, sx, sy);
    TextDrawAlignment(td, align);
    TextDrawColor(td, color);
    TextDrawSetShadow(td, 0);
    TextDrawSetOutline(td, 0);
    TextDrawBackgroundColor(td, 255);
    TextDrawFont(td, font);
    TextDrawSetProportional(td, 1);
    return td;
}

static GLAH_GetMask(i)
{
    new m = gAH_Mask[i];
    new r = gAH_Rot[i];
    for (new k = 0; k < r; k++) m = ((m << 1) | (m >> 3)) & 15;
    return m;
}

static GLAH_Flood(seen[])
{
    new queue[GLAH_CELLS], head = 0, tail = 0, idx, r, c;
    for (new i = 0; i < GLAH_CELLS; i++) seen[i] = 0;
    seen[0] = 1;
    queue[tail++] = 0;

    while (head < tail) {
        idx = queue[head++];
        r = idx / 4;
        c = idx % 4;

        if (c < 3 && (GLAH_GetMask(idx) & 2) && (GLAH_GetMask(idx + 1) & 8) && !seen[idx + 1]) {
            seen[idx + 1] = 1; queue[tail++] = idx + 1;
        }
        if (c > 0 && (GLAH_GetMask(idx) & 8) && (GLAH_GetMask(idx - 1) & 2) && !seen[idx - 1]) {
            seen[idx - 1] = 1; queue[tail++] = idx - 1;
        }
        if (r < 3 && (GLAH_GetMask(idx) & 4) && (GLAH_GetMask(idx + 4) & 1) && !seen[idx + 4]) {
            seen[idx + 4] = 1; queue[tail++] = idx + 4;
        }
        if (r > 0 && (GLAH_GetMask(idx) & 1) && (GLAH_GetMask(idx - 4) & 4) && !seen[idx - 4]) {
            seen[idx - 4] = 1; queue[tail++] = idx - 4;
        }
    }
    return 1;
}

static GLAH_NewPuzzle()
{
    for (new i = 0; i < GLAH_CELLS; i++) {
        gAH_Mask[i] = 0;
        gAH_Rot[i] = random(4);
    }

    for (new i = 0; i < sizeof(gAH_Path) - 1; i++) {
        new a = gAH_Path[i];
        if (gAH_Path[i + 1] == a + 1) {
            gAH_Mask[a] |= 2;
            gAH_Mask[a + 1] |= 8;
        } else {
            gAH_Mask[a] |= 4;
            gAH_Mask[a + 4] |= 1;
        }
    }

    for (new i = 0; i < GLAH_CELLS; i++) {
        if (gAH_Mask[i] == 0) gAH_Mask[i] = 1 << random(4);
    }

    new seen[GLAH_CELLS];
    GLAH_Flood(seen);
    for (new tries = 0; tries < 25 && seen[15]; tries++) {
        gAH_Rot[random(GLAH_CELLS)] = random(4);
        GLAH_Flood(seen);
    }
    if (seen[15]) gAH_Rot[0] = (gAH_Rot[0] + 1) % 4;
    return 1;
}

static GLAH_SetStatus(const label[], color)
{
    TextDrawSetString(gAH_Status, label);
    TextDrawColor(gAH_Status, color);
    return 1;
}

static GLAH_SetMessage(const msg[])
{
    TextDrawSetString(gAH_Message, msg);
    return 1;
}

static GLAH_RenderBoard(playerid)
{
    new seen[GLAH_CELLS], mask, count = 0, str[32];
    GLAH_Flood(seen);

    for (new i = 0; i < GLAH_CELLS; i++) {
        if (seen[i]) count++;
        mask = GLAH_GetMask(i);
        for (new b = 0; b < 4; b++) {
            if (mask & (1 << b)) {
                TextDrawColor(gAH_Arm[i][b], seen[i] ? GLAH_PATH : GLAH_PIPE);
                TextDrawShowForPlayer(playerid, gAH_Arm[i][b]);
            } else {
                TextDrawHideForPlayer(playerid, gAH_Arm[i][b]);
            }
        }
        TextDrawColor(gAH_Hub[i], seen[i] ? GLAH_HUB : 0x0B1A11FF);
    }

    format(str, sizeof(str), "%d%%", count * 100 / GLAH_CELLS);
    TextDrawSetString(gAH_StatValue[2], str);
    format(str, sizeof(str), "%d / %d", count, GLAH_CELLS);
    TextDrawSetString(gAH_ProgLabelR, str);
    TextDrawTextSize(gAH_ProgFill, (count == 0) ? 0.5 : 336.0 * float(count) / float(GLAH_CELLS), 6.0);
    return 1;
}

static GLAH_CreateGlobal()
{
    if (gAH_Created) return 1;

    gAH_Panel = GLAH_Box(140.0, 52.0, 360.0, 386.0, GLAH_BG);
    gAH_Head = GLAH_Box(140.0, 52.0, 360.0, 34.0, GLAH_HEAD);
    gAH_LogoBox = GLAH_Box(148.0, 60.0, 20.0, 20.0, GLAH_ACCENT);
    gAH_LogoGlyph = GLAH_Text(158.0, 64.0, "G", GLAH_WHITE, 2, 0.20, 0.85, 2);
    gAH_Brand = GLAH_Text(174.0, 59.0, "GREEN LINE RP", GLAH_TEXT, 2, 0.105, 0.44, 1);
    gAH_BrandSub = GLAH_Text(174.0, 68.0, "CIRCUIT OVERRIDE SYSTEM", GLAH_MUTED, 1, 0.088, 0.42, 1);

    gAH_StatusPill = GLAH_Box(430.0, 60.0, 62.0, 14.0, 0x162C1EFF);
    gAH_Status = GLAH_Text(461.0, 63.5, "STANDBY", GLAH_YELLOW, 1, 0.090, 0.42, 2);

    gAH_Title = GLAH_Text(152.0, 92.0, "NETWORK BYPASS", GLAH_TEXT, 2, 0.26, 0.95, 1);
    gAH_Subtitle = GLAH_Text(152.0, 106.0, "Hubungkan jalur energi menuju terminal utama.", GLAH_MUTED, 1, 0.095, 0.44, 1);
    gAH_AtmId = GLAH_Text(488.0, 94.0, "ATM-000 / SECURE", GLAH_MUTED, 1, 0.088, 0.42, 3);

    for (new i = 0; i < 3; i++) gAH_StatBox[i] = GLAH_Box(152.0 + i * 114.0, 116.0, 106.0, 34.0, GLAH_CARD);
    gAH_StatLabel[0] = GLAH_Text(160.0, 121.0, "TIME LEFT", GLAH_MUTED, 1, 0.088, 0.42, 1);
    gAH_StatLabel[1] = GLAH_Text(274.0, 121.0, "ATTEMPTS", GLAH_MUTED, 1, 0.088, 0.42, 1);
    gAH_StatLabel[2] = GLAH_Text(388.0, 121.0, "CONNECTION", GLAH_MUTED, 1, 0.088, 0.42, 1);

    gAH_StatValue[0] = GLAH_Text(160.0, 131.0, "00:45", GLAH_RED, 2, 0.24, 0.88, 1);
    gAH_StatValue[1] = GLAH_Text(274.0, 131.0, "3 / 3", GLAH_TEXT, 2, 0.24, 0.88, 1);
    gAH_StatValue[2] = GLAH_Text(388.0, 131.0, "0%", GLAH_TEXT, 2, 0.24, 0.88, 1);

    gAH_Game = GLAH_Box(152.0, 158.0, 336.0, 206.0, GLAH_GAME);
    gAH_GameTitle = GLAH_Text(160.0, 164.0, "CIRCUIT BOARD", GLAH_TEXT, 2, 0.085, 0.38, 1);
    gAH_GameHint = GLAH_Text(480.0, 166.0, "CLICK TO ROTATE", GLAH_MUTED, 1, 0.082, 0.38, 3);
    gAH_Help = GLAH_Text(320.0, 351.0, "Putar setiap jalur untuk membentuk koneksi START -> FINISH.", GLAH_DIM, 1, 0.085, 0.40, 2);

    for (new i = 0; i < GLAH_CELLS; i++) {
        new Float:cx = GLAH_BOARD_X + (i % 4) * GLAH_CELL_STEP;
        new Float:cy = GLAH_BOARD_Y + (i / 4) * GLAH_CELL_STEP;

        gAH_Cell[i] = GLAH_Box(cx, cy, GLAH_CELL_SIZE, GLAH_CELL_SIZE, GLAH_CELLBG);
        TextDrawSetSelectable(gAH_Cell[i], true);

        gAH_Arm[i][0] = GLAH_Box(cx + 17.5, cy + 2.0, 3.0, 15.0, GLAH_PIPE);
        gAH_Arm[i][1] = GLAH_Box(cx + 21.0, cy + 17.5, 15.0, 3.0, GLAH_PIPE);
        gAH_Arm[i][2] = GLAH_Box(cx + 17.5, cy + 21.0, 3.0, 15.0, GLAH_PIPE);
        gAH_Arm[i][3] = GLAH_Box(cx + 2.0, cy + 17.5, 15.0, 3.0, GLAH_PIPE);
        gAH_Hub[i] = GLAH_Box(cx + 16.0, cy + 16.0, 6.0, 6.0, GLAH_HUB);
    }

    gAH_StartLbl = GLAH_Text(GLAH_BOARD_X + 3.0, GLAH_BOARD_Y + 2.0, "START", GLAH_GREEN, 1, 0.075, 0.34, 1);
    gAH_FinishLbl = GLAH_Text(400.0, 311.0, "FINISH", GLAH_YELLOW, 1, 0.075, 0.34, 3);

    gAH_ProgBg = GLAH_Box(152.0, 372.0, 336.0, 6.0, 0x162C1EFF);
    gAH_ProgFill = GLAH_Box(152.0, 372.0, 0.5, 6.0, GLAH_PATH);
    gAH_ProgLabelL = GLAH_Text(152.0, 381.0, "NETWORK CONNECTION", GLAH_MUTED, 1, 0.082, 0.38, 1);
    gAH_ProgLabelR = GLAH_Text(488.0, 381.0, "0 / 16", GLAH_MUTED, 1, 0.082, 0.38, 3);

    gAH_Message = GLAH_Text(320.0, 390.0, "Tekan START SYSTEM untuk memulai puzzle.", GLAH_MUTED, 1, 0.090, 0.42, 2);

    gAH_BtnStartBox = GLAH_Box(152.0, 400.0, 210.0, 16.0, GLAH_ACCENT);
    TextDrawSetSelectable(gAH_BtnStartBox, true);
    gAH_BtnStartTxt = GLAH_Text(257.0, 404.5, "START SYSTEM", GLAH_WHITE, 1, 0.080, 0.38, 2);

    gAH_BtnResetBox = GLAH_Box(370.0, 400.0, 66.0, 16.0, 0x162C1EFF);
    TextDrawSetSelectable(gAH_BtnResetBox, true);
    gAH_BtnResetTxt = GLAH_Text(403.0, 404.5, "RESET", GLAH_TEXT, 1, 0.090, 0.42, 2);

    gAH_BtnCloseBox = GLAH_Box(442.0, 400.0, 46.0, 16.0, 0x2A1B22FF);
    TextDrawSetSelectable(gAH_BtnCloseBox, true);
    gAH_BtnCloseTxt = GLAH_Text(465.0, 404.5, "TUTUP", GLAH_RED, 1, 0.082, 0.38, 2);

    gAH_FootL = GLAH_Text(152.0, 424.0, "GREEN LINE SECURITY TECHNOLOGY", GLAH_DIM, 1, 0.082, 0.38, 1);
    gAH_FootR = GLAH_Text(488.0, 424.0, "ATM OVERRIDE", GLAH_DIM, 1, 0.082, 0.38, 3);

    gAH_Created = true;
    SetTimer("GLAtmHack_Tick", 1000, true);
    return 1;
}

static GLAH_Reward(playerid)
{
    new amount = GLAH_REWARD_MIN + random(GLAH_REWARD_MAX - GLAH_REWARD_MIN);
    Inventory_Add(playerid, "Dirty Money", 1212, amount);

    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);

    ShowKajurToast(playerid, TOAST_SUCCESS, "ATM DIBOBOL!", sprintf("Berhasil mengambil +%s Dirty Money!", FormatNumber(amount)), 5000);
    SendCustomMessage(playerid, "ATM HACK", "Berhasil meretas terminal ATM dan memperoleh {EF4444}%s Dirty Money"WHITE"!", FormatNumber(amount));

    new msg[128];
    format(msg, sizeof(msg), "[911 ATM ALARM] Pembobolan ATM terdeteksi di %s!", GetLocation(x, y, z));
    foreach (new i : Player) {
        if (IsPlayerConnected(i) && GetFactionType(i) == FACTION_POLICE && IsPlayerDuty(i)) {
            SendClientMessage(i, 0xEF4444FF, msg);
            ShowKajurToast(i, TOAST_WARNING, "ALARM ATM!", sprintf("Peretasan ATM di %s!", GetLocation(x, y, z)), 4500);
        }
    }

    gAH_Active = false;
    gAH_Locked = true;
    gAH_CloseAt = gettime() + 3;

    GLAH_SetStatus("CONNECTED", GLAH_GREEN);
    GLAH_SetMessage("NETWORK CONNECTED! Pembobolan berhasil.");
    TextDrawSetString(gAH_StatValue[2], "100%");
    TextDrawSetString(gAH_ProgLabelR, "16 / 16");
    TextDrawTextSize(gAH_ProgFill, 336.0, 6.0);
    return 1;
}

static GLAH_Fail(playerid)
{
    gAH_Attempts--;
    if (gAH_Attempts < 0) gAH_Attempts = 0;

    new str[32];
    format(str, sizeof(str), "%d / %d", gAH_Attempts, GLAH_ATTEMPTS);
    TextDrawSetString(gAH_StatValue[1], str);

    gAH_Active = false;
    gAH_Time = 0;
    GLAH_SetStatus("FAILED", GLAH_RED);
    TextDrawSetString(gAH_StatValue[0], "00:00");

    if (gAH_Attempts <= 0) {
        GLAH_SetMessage("Kesempatan habis. Sistem mengunci ATM.");
        gAH_Locked = true;
        gAH_CloseAt = gettime() + 3;

        new Float:x, Float:y, Float:z;
        GetPlayerPos(playerid, x, y, z);
        foreach (new i : Player) {
            if (IsPlayerConnected(i) && GetFactionType(i) == FACTION_POLICE && IsPlayerDuty(i)) {
                SendClientMessageEx(i, 0xFACC15FF, "[911 ATM ALARM] Upaya pembobolan ATM gagal di %s!", GetLocation(x, y, z));
            }
        }
        return 1;
    }

    GLAH_SetMessage("Waktu habis! Tekan RESET lalu START lagi.");
    GLAH_NewPuzzle();
    TextDrawTextSize(gAH_ProgFill, 0.5, 6.0);
    GLAH_RenderBoard(playerid);
    return 1;
}

// ========================= PUBLIC EXPORTS =========================

forward GLAtmHack_ForceClose(playerid, bool:cancelSelect);
public GLAtmHack_ForceClose(playerid, bool:cancelSelect)
{
    if (gAH_User != playerid) return 0;

    TextDrawHideForPlayer(playerid, gAH_Panel);
    TextDrawHideForPlayer(playerid, gAH_Head);
    TextDrawHideForPlayer(playerid, gAH_LogoBox);
    TextDrawHideForPlayer(playerid, gAH_LogoGlyph);
    TextDrawHideForPlayer(playerid, gAH_Brand);
    TextDrawHideForPlayer(playerid, gAH_BrandSub);
    TextDrawHideForPlayer(playerid, gAH_StatusPill);
    TextDrawHideForPlayer(playerid, gAH_Status);
    TextDrawHideForPlayer(playerid, gAH_Title);
    TextDrawHideForPlayer(playerid, gAH_Subtitle);
    TextDrawHideForPlayer(playerid, gAH_AtmId);
    TextDrawHideForPlayer(playerid, gAH_Game);
    TextDrawHideForPlayer(playerid, gAH_GameTitle);
    TextDrawHideForPlayer(playerid, gAH_GameHint);
    TextDrawHideForPlayer(playerid, gAH_Help);
    TextDrawHideForPlayer(playerid, gAH_ProgBg);
    TextDrawHideForPlayer(playerid, gAH_ProgFill);
    TextDrawHideForPlayer(playerid, gAH_ProgLabelL);
    TextDrawHideForPlayer(playerid, gAH_ProgLabelR);
    TextDrawHideForPlayer(playerid, gAH_Message);
    TextDrawHideForPlayer(playerid, gAH_BtnStartBox);
    TextDrawHideForPlayer(playerid, gAH_BtnStartTxt);
    TextDrawHideForPlayer(playerid, gAH_BtnResetBox);
    TextDrawHideForPlayer(playerid, gAH_BtnResetTxt);
    TextDrawHideForPlayer(playerid, gAH_BtnCloseBox);
    TextDrawHideForPlayer(playerid, gAH_BtnCloseTxt);
    TextDrawHideForPlayer(playerid, gAH_FootL);
    TextDrawHideForPlayer(playerid, gAH_FootR);
    TextDrawHideForPlayer(playerid, gAH_StartLbl);
    TextDrawHideForPlayer(playerid, gAH_FinishLbl);

    for (new i = 0; i < 3; i++) {
        TextDrawHideForPlayer(playerid, gAH_StatBox[i]);
        TextDrawHideForPlayer(playerid, gAH_StatLabel[i]);
        TextDrawHideForPlayer(playerid, gAH_StatValue[i]);
    }
    for (new i = 0; i < GLAH_CELLS; i++) {
        TextDrawHideForPlayer(playerid, gAH_Cell[i]);
        TextDrawHideForPlayer(playerid, gAH_Hub[i]);
        for (new b = 0; b < 4; b++) TextDrawHideForPlayer(playerid, gAH_Arm[i][b]);
    }

    gAH_User = INVALID_PLAYER_ID;
    gAH_Active = false;
    gAH_Locked = false;
    gAH_Time = 0;
    gAH_Attempts = GLAH_ATTEMPTS;
    gAH_CloseAt = 0;
    g_KajurSuiteUIOpen[playerid] = false;

    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward GLAtmHack_Tick();
public GLAtmHack_Tick()
{
    if (gAH_User == INVALID_PLAYER_ID) return 1;
    if (!IsPlayerConnected(gAH_User)) {
        gAH_User = INVALID_PLAYER_ID;
        gAH_Active = false;
        return 1;
    }

    if (gAH_CloseAt && gettime() >= gAH_CloseAt) {
        GLAtmHack_ForceClose(gAH_User, true);
        return 1;
    }

    if (!gAH_Active) return 1;

    gAH_Time--;
    if (gAH_Time <= 0) {
        GLAH_Fail(gAH_User);
        return 1;
    }

    new str[16];
    format(str, sizeof(str), "00:%02d", gAH_Time);
    TextDrawSetString(gAH_StatValue[0], str);
    return 1;
}

forward GLAtmHack_OnClickTD(playerid, Text:clickedid);
public GLAtmHack_OnClickTD(playerid, Text:clickedid)
{
    if (gAH_User != playerid) return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW || clickedid == gAH_BtnCloseBox) {
        GLAtmHack_ForceClose(playerid, (clickedid == gAH_BtnCloseBox));
        return 1;
    }

    if (clickedid == gAH_BtnResetBox) {
        if (gAH_Locked) {
            GLAH_SetMessage("Mesin terkunci, sesi ini akan ditutup.");
            return 1;
        }
        gAH_Active = false;
        gAH_Time = GLAH_TIME;
        gAH_Attempts = GLAH_ATTEMPTS;
        gAH_CloseAt = 0;

        GLAH_NewPuzzle();
        GLAH_SetStatus("STANDBY", GLAH_YELLOW);
        GLAH_SetMessage("Puzzle diacak ulang. Tekan START untuk bermain.");
        TextDrawSetString(gAH_StatValue[0], "00:45");
        TextDrawSetString(gAH_StatValue[1], "3 / 3");
        TextDrawTextSize(gAH_ProgFill, 0.5, 6.0);
        GLAH_RenderBoard(playerid);
        return 1;
    }

    if (clickedid == gAH_BtnStartBox) {
        if (gAH_Locked) {
            GLAH_SetMessage("Mesin terkunci, sesi ini akan ditutup.");
            return 1;
        }
        if (gAH_Active) {
            GLAH_SetMessage("System sedang berjalan, putar jalurnya!");
            return 1;
        }
        if (gAH_Attempts <= 0) {
            GLAH_SetMessage("Kesempatan habis. Silakan reset.");
            return 1;
        }

        new seen[GLAH_CELLS];
        GLAH_Flood(seen);
        if (seen[15]) {
            GLAH_NewPuzzle();
            GLAH_RenderBoard(playerid);
        }

        gAH_Attempts--;
        gAH_Active = true;
        gAH_Time = GLAH_TIME;
        gAH_CloseAt = 0;

        new str[32];
        format(str, sizeof(str), "%d / %d", gAH_Attempts, GLAH_ATTEMPTS);
        TextDrawSetString(gAH_StatValue[1], str);
        TextDrawSetString(gAH_StatValue[0], "00:45");
        GLAH_SetStatus("SYSTEM ACTIVE", GLAH_YELLOW);
        GLAH_SetMessage("Sambungkan START menuju FINISH!");
        return 1;
    }

    for (new i = 0; i < GLAH_CELLS; i++) {
        if (clickedid != gAH_Cell[i]) continue;
        if (!gAH_Active) {
            GLAH_SetMessage("Tekan START SYSTEM untuk memulai puzzle.");
            return 1;
        }

        gAH_Rot[i] = (gAH_Rot[i] + 1) % 4;
        GLAH_RenderBoard(playerid);
        PlayerPlaySound(playerid, 1053, 0.0, 0.0, 0.0);

        new seen[GLAH_CELLS];
        GLAH_Flood(seen);
        if (seen[15]) GLAH_Reward(playerid);
        return 1;
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:bobolatm(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Turun dari kendaraan terlebih dahulu.");

    if (PlayerData[playerid][pJailTime] > 0 || PlayerData[playerid][pPrisoned] || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pStunned])
        return SendErrorMessage(playerid, "Kamu tidak bisa mengakses terminal ATM saat ini.");

    if (GetFactionType(playerid) == FACTION_POLICE || GetFactionType(playerid) == FACTION_MEDIC || GetFactionType(playerid) == FACTION_GOV)
        return SendErrorMessage(playerid, "Petugas instansi resmi (Goodside) tidak diizinkan membobol ATM!");

    if (gAH_User == playerid) return 1;
    if (gAH_User != INVALID_PLAYER_ID && IsPlayerConnected(gAH_User))
        return SendErrorMessage(playerid, "Terminal ATM ini sedang diretas oleh %s!", ReturnName(gAH_User, 0));

    new atmid = ATM_Nearest(playerid);
    if (atmid == -1)
        return SendErrorMessage(playerid, "Berdirilah tepat di depan mesin ATM!");

    if (!Inventory_HasItem(playerid, "Lockpick"))
        return SendErrorMessage(playerid, "Kamu membutuhkan Lockpick (beli di 24/7) untuk membobol ATM!");

    if (gAH_Cooldown[playerid] > gettime())
        return SendErrorMessage(playerid, "ATM masih terkunci pengaman! Tunggu %d detik lagi.", gAH_Cooldown[playerid] - gettime());

    if (!gAH_Created) GLAH_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 14);

    Inventory_Remove(playerid, "Lockpick", 1);
    gAH_Cooldown[playerid] = gettime() + GLAH_COOLDOWN;

    gAH_User = playerid;
    gAH_Active = false;
    gAH_Locked = false;
    gAH_Time = GLAH_TIME;
    gAH_Attempts = GLAH_ATTEMPTS;
    gAH_CloseAt = 0;
    g_KajurSuiteUIOpen[playerid] = true;
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    GLAH_NewPuzzle();

    TextDrawShowForPlayer(playerid, gAH_Panel);
    TextDrawShowForPlayer(playerid, gAH_Head);
    TextDrawShowForPlayer(playerid, gAH_LogoBox);
    TextDrawShowForPlayer(playerid, gAH_LogoGlyph);
    TextDrawShowForPlayer(playerid, gAH_Brand);
    TextDrawShowForPlayer(playerid, gAH_BrandSub);
    TextDrawShowForPlayer(playerid, gAH_StatusPill);
    TextDrawShowForPlayer(playerid, gAH_Status);
    TextDrawShowForPlayer(playerid, gAH_Title);
    TextDrawShowForPlayer(playerid, gAH_Subtitle);
    TextDrawShowForPlayer(playerid, gAH_AtmId);
    TextDrawShowForPlayer(playerid, gAH_Game);
    TextDrawShowForPlayer(playerid, gAH_GameTitle);
    TextDrawShowForPlayer(playerid, gAH_GameHint);
    TextDrawShowForPlayer(playerid, gAH_Help);
    TextDrawShowForPlayer(playerid, gAH_ProgBg);
    TextDrawShowForPlayer(playerid, gAH_ProgFill);
    TextDrawShowForPlayer(playerid, gAH_ProgLabelL);
    TextDrawShowForPlayer(playerid, gAH_ProgLabelR);
    TextDrawShowForPlayer(playerid, gAH_Message);
    TextDrawShowForPlayer(playerid, gAH_BtnStartBox);
    TextDrawShowForPlayer(playerid, gAH_BtnStartTxt);
    TextDrawShowForPlayer(playerid, gAH_BtnResetBox);
    TextDrawShowForPlayer(playerid, gAH_BtnResetTxt);
    TextDrawShowForPlayer(playerid, gAH_BtnCloseBox);
    TextDrawShowForPlayer(playerid, gAH_BtnCloseTxt);
    TextDrawShowForPlayer(playerid, gAH_FootL);
    TextDrawShowForPlayer(playerid, gAH_FootR);
    TextDrawShowForPlayer(playerid, gAH_StartLbl);
    TextDrawShowForPlayer(playerid, gAH_FinishLbl);

    for (new i = 0; i < 3; i++) {
        TextDrawShowForPlayer(playerid, gAH_StatBox[i]);
        TextDrawShowForPlayer(playerid, gAH_StatLabel[i]);
        TextDrawShowForPlayer(playerid, gAH_StatValue[i]);
    }
    for (new i = 0; i < GLAH_CELLS; i++) {
        TextDrawShowForPlayer(playerid, gAH_Cell[i]);
        TextDrawShowForPlayer(playerid, gAH_Hub[i]);
    }

    GLAH_SetStatus("STANDBY", GLAH_YELLOW);
    TextDrawSetString(gAH_StatValue[0], "00:45");
    TextDrawSetString(gAH_StatValue[1], "3 / 3");
    TextDrawSetString(gAH_AtmId, sprintf("ATM-%03d / SECURE", atmid));
    GLAH_SetMessage("Tekan START SYSTEM untuk memulai puzzle.");
    GLAH_RenderBoard(playerid);

    SelectTextDraw(playerid, 0x39FF14AA);
    return 1;
}

CMD:hackatm(playerid, params[])
    return cmd_bobolatm(playerid, params);

// ========================= Y_HOOKS LIFECYCLE =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    GLAH_CreateGlobal();
    printf("[Green Line Module] ATM Hack Minigame Circuit Override loaded (/bobolatm, /hackatm).");
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    if (gAH_User == playerid) GLAtmHack_ForceClose(playerid, true);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gAH_User == playerid) {
        gAH_User = INVALID_PLAYER_ID;
        gAH_Active = false;
        gAH_Time = 0;
        gAH_Attempts = GLAH_ATTEMPTS;
        gAH_CloseAt = 0;
    }
    gAH_Cooldown[playerid] = 0;
    return 1;
}
