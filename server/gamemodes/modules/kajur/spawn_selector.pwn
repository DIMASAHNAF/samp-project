/*==============================================================================
    Kajur Roleplay - Modern Login Spawn Selector + Server Restart ("Badai") Rule
    Developer: hotwill
    Module: modules/kajur/spawn_selector.pwn

    Features:
      - Appears seamlessly upon character login/loading (skips Jail, Hospital,
        Injured, Cuffed, and New Character Registration automatically)
      - Smooth cinematic aerial camera over Los Santos / Bandara LSIA
      - 4 Sleek 2x2 Clickable Glass Cards:
          [0] LAST LOCATION   -> Saved last coordinates + interior/VW (normal relog)
          [1] RUMAH SAYA      -> Owned house exterior + address (normal relog)
          [2] BANDARA LSIA    -> Los Santos International Airport (always active)
          [3] MARKAS / KOTA   -> Faction Locker (if in faction) or City Hall LS
      - STRICT SERVER RESTART ("BADAI") RULE:
          * Tracks g_KajurServerBootTime on server start & per-character
            last_logout timestamp in MySQL `kajur_spawn_state`.
          * If server restarted / "badai" since player's last logout
            (last_logout < g_KajurServerBootTime):
              - ALL players MUST spawn at Bandara LSIA!
              - Last Location automatically redirects to Bandara LSIA.
              - Rumah Saya & Markas/Kota are LOCKED (cannot spawn at house).
          * Normal relogs (no server restart): all unlocked options work!
          * Anti-exploit: disconnecting while on Spawn Selector does NOT
            overwrite saved player position or bypass Badai status.
      - Admin Test Commands:
          * /testspawn [0=normal | 1=badai]  (Admin Lv 4+)
          * /setbadai                        (Admin Lv 7+)
==============================================================================*/

#if defined _KAJUR_SPAWN_INC
    #endinput
#endif
#define _KAJUR_SPAWN_INC

// Los Santos v1 Fixed Spawn Coordinates
#define KSPAWN_LSIA_X       1642.2000
#define KSPAWN_LSIA_Y       -2238.5000
#define KSPAWN_LSIA_Z       13.4900
#define KSPAWN_LSIA_A       180.0000

#define KSPAWN_CITY_X       1481.0400
#define KSPAWN_CITY_Y       -1768.0000
#define KSPAWN_CITY_Z       18.7900
#define KSPAWN_CITY_A       0.0000

#define KSPAWN_CARD_LAST    0
#define KSPAWN_CARD_HOUSE   1
#define KSPAWN_CARD_AIRPORT 2
#define KSPAWN_CARD_EXTRA   3

// Server boot timestamp (updated on startup or via /setbadai)
static g_KajurServerBootTime = 0;

// Global static TextDraws (Backdrop, Header, Footer)
static Text:gSpawn_G[6];
static bool:gSpawn_GlobalCreated = false;

// Per-player lazy TextDraws (created ONLY while selector is open, destroyed on close!)
static PlayerText:gSpawn_Banner[MAX_PLAYERS];
static PlayerText:gSpawn_CardBg[MAX_PLAYERS][4];
static PlayerText:gSpawn_CardBar[MAX_PLAYERS][4];
static PlayerText:gSpawn_CardTxt[MAX_PLAYERS][4];
static bool:gSpawn_TDCreated[MAX_PLAYERS] = {false, ...};

// Per-player spawn selector runtime state
static bool:gSpawn_UIActive[MAX_PLAYERS] = {false, ...};
static bool:gSpawn_StormMode[MAX_PLAYERS] = {false, ...};
static bool:gSpawn_IsPreview[MAX_PLAYERS] = {false, ...};
static bool:gSpawn_SkipSave[MAX_PLAYERS] = {false, ...};
static bool:gSpawn_PendingFirstSpawn[MAX_PLAYERS] = {false, ...};
static gSpawn_ShowTimer[MAX_PLAYERS] = {-1, ...};
static gSpawn_TimeoutTimer[MAX_PLAYERS] = {-1, ...};
static gSpawn_OpenTick[MAX_PLAYERS] = {0, ...};
static gSpawn_QueryToken[MAX_PLAYERS] = {0, ...};

// Captured saved coordinates before camera switch
static Float:gSpawn_LastPos[MAX_PLAYERS][4];
static gSpawn_LastInt[MAX_PLAYERS] = {0, ...};
static gSpawn_LastVW[MAX_PLAYERS] = {0, ...};

// Resolved optional spawn targets
static gSpawn_HouseIdx[MAX_PLAYERS] = {-1, ...};
static gSpawn_LockerIdx[MAX_PLAYERS] = {-1, ...};

// ========================= HELPERS =========================

static KajurSpawn_FindHouse(playerid)
{
    foreach (new i : Houses) {
        if (House_IsOwner(playerid, i))
            return i;
    }
    return -1;
}

static KajurSpawn_FindFactionLocker(playerid)
{
    if (PlayerData[playerid][pFaction] == -1)
        return -1;

    new fsql = GetFactionSQLID(playerid);
    if (fsql <= 0)
        return -1;

    foreach (new i : Lockers) {
        if (LockerData[i][lFaction] == fsql)
            return i;
    }
    return -1;
}

static KajurSpawn_SaveTimestamp(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    new query[192];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_spawn_state` (`char_id`, `last_logout`) VALUES ('%d', '%d') ON DUPLICATE KEY UPDATE `last_logout` = '%d'",
        PlayerData[playerid][pID], gettime(), gettime());
    mysql_tquery(g_iHandle, query);
    return 1;
}

static KSpawn_SanitizeTD(const src[], dest[], maxlen)
{
    new j = 0;
    for (new i = 0; src[i] != EOS && j < maxlen - 1; i++) {
        new c = src[i];
        if (c == '~' || c == '|' || c == '%' || c == '\r' || c == '\n' || c == '\t') {
            dest[j++] = ' ';
        } else if (c >= 32 && c <= 126) {
            dest[j++] = c;
        }
    }
    dest[j] = EOS;
    if (j == 0) format(dest, maxlen, "-");
    return 1;
}

static KajurSpawn_ResetVars(playerid)
{
    if (gSpawn_ShowTimer[playerid] != -1) {
        KillTimer(gSpawn_ShowTimer[playerid]);
        gSpawn_ShowTimer[playerid] = -1;
    }
    if (gSpawn_TimeoutTimer[playerid] != -1) {
        KillTimer(gSpawn_TimeoutTimer[playerid]);
        gSpawn_TimeoutTimer[playerid] = -1;
    }
    gSpawn_OpenTick[playerid] = 0;
    gSpawn_QueryToken[playerid] = 0;
    gSpawn_UIActive[playerid] = false;
    g_KajurSpawnUIOpen[playerid] = false;
    gSpawn_StormMode[playerid] = false;
    gSpawn_IsPreview[playerid] = false;
    gSpawn_SkipSave[playerid] = false;
    gSpawn_PendingFirstSpawn[playerid] = false;
    gSpawn_HouseIdx[playerid] = -1;
    gSpawn_LockerIdx[playerid] = -1;
    gSpawn_TDCreated[playerid] = false;
    gSpawn_Banner[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 4; i++) {
        gSpawn_CardBg[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        gSpawn_CardBar[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        gSpawn_CardTxt[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    }
    return 1;
}

// ========================= GLOBAL TEXTDRAWS =========================

static KajurSpawn_CreateGlobal()
{
    if (gSpawn_GlobalCreated) return 1;

    // [0] Main Dark Glass Panel (x=120..520, y=94..342)
    gSpawn_G[0] = TextDrawCreate(120.0, 94.0, "LD_SPAC:white");
    TextDrawFont(gSpawn_G[0], 4);
    TextDrawTextSize(gSpawn_G[0], 400.0, 248.0);
    TextDrawColor(gSpawn_G[0], 0x07120BE6);

    // [1] Top Accent Stripe
    gSpawn_G[1] = TextDrawCreate(120.0, 94.0, "LD_SPAC:white");
    TextDrawFont(gSpawn_G[1], 4);
    TextDrawTextSize(gSpawn_G[1], 400.0, 2.5);
    TextDrawColor(gSpawn_G[1], 0x52FF2EFF);

    // [2] Header Brand
    gSpawn_G[2] = TextDrawCreate(320.0, 102.0, "GREEN LINE ~g~~h~ROLEPLAY");
    TextDrawFont(gSpawn_G[2], 2);
    TextDrawLetterSize(gSpawn_G[2], 0.30, 1.35);
    TextDrawAlignment(gSpawn_G[2], 2);
    TextDrawColor(gSpawn_G[2], 0xF8FAFCFF);
    TextDrawSetOutline(gSpawn_G[2], 0);
    TextDrawSetShadow(gSpawn_G[2], 0);
    TextDrawSetProportional(gSpawn_G[2], 1);

    // [3] Header Subtitle
    gSpawn_G[3] = TextDrawCreate(320.0, 117.0, "PILIH LOKASI SPAWN - LOS SANTOS V1");
    TextDrawFont(gSpawn_G[3], 1);
    TextDrawLetterSize(gSpawn_G[3], 0.16, 0.78);
    TextDrawAlignment(gSpawn_G[3], 2);
    TextDrawColor(gSpawn_G[3], 0x86B896FF);
    TextDrawSetOutline(gSpawn_G[3], 0);
    TextDrawSetShadow(gSpawn_G[3], 0);
    TextDrawSetProportional(gSpawn_G[3], 1);

    // [4] Banner Strip Backdrop
    gSpawn_G[4] = TextDrawCreate(132.0, 131.0, "LD_SPAC:white");
    TextDrawFont(gSpawn_G[4], 4);
    TextDrawTextSize(gSpawn_G[4], 376.0, 16.0);
    TextDrawColor(gSpawn_G[4], 0x0E2B19E6);

    // [5] Bottom Footer Hint
    gSpawn_G[5] = TextDrawCreate(320.0, 323.0, "Klik kartu lokasi untuk spawn - Tekan ESC untuk spawn otomatis");
    TextDrawFont(gSpawn_G[5], 1);
    TextDrawLetterSize(gSpawn_G[5], 0.155, 0.78);
    TextDrawAlignment(gSpawn_G[5], 2);
    TextDrawColor(gSpawn_G[5], 0x86B896FF);
    TextDrawSetOutline(gSpawn_G[5], 0);
    TextDrawSetShadow(gSpawn_G[5], 0);
    TextDrawSetProportional(gSpawn_G[5], 1);

    gSpawn_GlobalCreated = true;
    return 1;
}

// ========================= SHOW & CLOSE UI =========================

static KajurSpawn_DestroyPlayerTD(playerid)
{
    if (!gSpawn_TDCreated[playerid]) return 0;

    if (gSpawn_Banner[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawDestroy(playerid, gSpawn_Banner[playerid]);
        gSpawn_Banner[playerid] = PlayerText:INVALID_TEXT_DRAW;
    }
    for (new i = 0; i < 4; i++) {
        if (gSpawn_CardBg[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gSpawn_CardBg[playerid][i]);
            gSpawn_CardBg[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
        if (gSpawn_CardBar[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gSpawn_CardBar[playerid][i]);
            gSpawn_CardBar[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
        if (gSpawn_CardTxt[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gSpawn_CardTxt[playerid][i]);
            gSpawn_CardTxt[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gSpawn_TDCreated[playerid] = false;
    return 1;
}

static KajurSpawn_CloseUI(playerid, bool:cancelSelect = true)
{
    if (gSpawn_ShowTimer[playerid] != -1) {
        KillTimer(gSpawn_ShowTimer[playerid]);
        gSpawn_ShowTimer[playerid] = -1;
    }
    if (gSpawn_TimeoutTimer[playerid] != -1) {
        KillTimer(gSpawn_TimeoutTimer[playerid]);
        gSpawn_TimeoutTimer[playerid] = -1;
    }

    if (gSpawn_GlobalCreated) {
        for (new i = 0; i < sizeof(gSpawn_G); i++) {
            TextDrawHideForPlayer(playerid, gSpawn_G[i]);
        }
    }

    KajurSpawn_DestroyPlayerTD(playerid);

    new bool:wasOpen = gSpawn_UIActive[playerid] || g_KajurSpawnUIOpen[playerid];
    gSpawn_UIActive[playerid] = false;
    g_KajurSpawnUIOpen[playerid] = false;
    gSpawn_IsPreview[playerid] = false;
    gSpawn_PendingFirstSpawn[playerid] = false;

    if (wasOpen && IsPlayerConnected(playerid) && cancelSelect) {
        CancelSelectTextDraw(playerid);
    }
    return 1;
}

static KajurSpawn_ShowUI(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid))
        return 0;

    if (!gSpawn_GlobalCreated) KajurSpawn_CreateGlobal();
    if (gSpawn_TDCreated[playerid]) KajurSpawn_DestroyPlayerTD(playerid);

    // Suppress HUD/Hotbar cleanly while picking spawn
    g_KajurSpawnUIOpen[playerid] = true;
    gSpawn_UIActive[playerid] = true;
    gSpawn_OpenTick[playerid] = GetTickCount();
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    // Resolve House & Faction Locker targets
    gSpawn_HouseIdx[playerid] = KajurSpawn_FindHouse(playerid);
    gSpawn_LockerIdx[playerid] = KajurSpawn_FindFactionLocker(playerid);

    // Isolate player visually & show smooth cinematic Los Santos / LSIA aerial camera
    if (!gSpawn_PendingFirstSpawn[playerid]) {
        TogglePlayerControllable(playerid, 0);
        SetPlayerInterior(playerid, 0);
        SetPlayerVirtualWorld(playerid, 9000 + playerid);
        InterpolateCameraPos(playerid, 1525.0, -2318.0, 56.0, 1692.0, -2256.0, 32.0, 18000, CAMERA_MOVE);
        InterpolateCameraLookAt(playerid, KSPAWN_LSIA_X, KSPAWN_LSIA_Y, KSPAWN_LSIA_Z + 1.5, KSPAWN_LSIA_X, KSPAWN_LSIA_Y, KSPAWN_LSIA_Z + 1.0, 18000, CAMERA_MOVE);
    }

    new bool:storm = gSpawn_StormMode[playerid];
    new hid = gSpawn_HouseIdx[playerid];
    new lid = gSpawn_LockerIdx[playerid];

    // Show Global Panel
    for (new i = 0; i < sizeof(gSpawn_G); i++) {
        TextDrawShowForPlayer(playerid, gSpawn_G[i]);
    }

    // Dynamic Status Banner
    new bannerStr[128];
    if (storm) {
        format(bannerStr, sizeof(bannerStr), "~r~BADAI / SERVER RESTART! ~w~Semua warga dialihkan ke ~g~Bandara LSIA");
    } else {
        format(bannerStr, sizeof(bannerStr), "~g~KOTA AMAN ~w~- Pilih lokasi spawn untuk melanjutkan aktivitas");
    }
    gSpawn_Banner[playerid] = CreatePlayerTextDraw(playerid, 320.0, 134.5, bannerStr);
    PlayerTextDrawFont(playerid, gSpawn_Banner[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gSpawn_Banner[playerid], 0.16, 0.80);
    PlayerTextDrawAlignment(playerid, gSpawn_Banner[playerid], 2);
    PlayerTextDrawColor(playerid, gSpawn_Banner[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gSpawn_Banner[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gSpawn_Banner[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gSpawn_Banner[playerid], 1);
    PlayerTextDrawShow(playerid, gSpawn_Banner[playerid]);

    // 2x2 Card Grid coordinates
    static const Float:cardX[4] = { 132.0, 326.0, 132.0, 326.0 };
    static const Float:cardY[4] = { 155.0, 155.0, 238.0, 238.0 };

    new cardBgCol[4];
    new cardBarCol[4];
    new cardText[4][128];

    // [0] LAST LOCATION
    if (storm) {
        cardBgCol[0] = 0x26151CE6;
        cardBarCol[0] = 0xF59E0BFF;
        format(cardText[0], sizeof(cardText[]),
            "~y~LAST LOCATION~n~~w~Dialihkan ke Bandara LSIA~n~~y~[BADAI - KE BANDARA]");
    } else {
        new lastZone[36];
        if (gSpawn_LastPos[playerid][0] == 0.0 && gSpawn_LastPos[playerid][1] == 0.0 && gSpawn_LastPos[playerid][2] == 0.0) {
            format(lastZone, sizeof(lastZone), "Bandara LS (LSIA)");
        } else {
            KSpawn_SanitizeTD(GetLocation(gSpawn_LastPos[playerid][0], gSpawn_LastPos[playerid][1], gSpawn_LastPos[playerid][2]), lastZone, sizeof(lastZone));
        }
        cardBgCol[0] = 0x12261AE6;
        cardBarCol[0] = 0x52FF2EFF;
        format(cardText[0], sizeof(cardText[]),
            "~g~~h~LAST LOCATION~n~~w~%s~n~~g~[TERSEDIA]", lastZone);
    }

    // [1] RUMAH SAYA
    if (storm) {
        cardBgCol[1] = 0x261318E6;
        cardBarCol[1] = 0xEF4444FF;
        format(cardText[1], sizeof(cardText[]),
            "~r~RUMAH SAYA~n~~w~Tidak bisa spawn rumah~n~~r~[TERKUNCI PASCA BADAI]");
    } else if (hid != -1) {
        new cleanAddr[40];
        KSpawn_SanitizeTD(HouseData[hid][houseAddress], cleanAddr, sizeof(cleanAddr));
        cardBgCol[1] = 0x122622E6;
        cardBarCol[1] = 0x10B981FF;
        format(cardText[1], sizeof(cardText[]),
            "~g~RUMAH SAYA~n~~w~%s~n~~g~[TERSEDIA]", cleanAddr);
    } else {
        cardBgCol[1] = 0x131926E0;
        cardBarCol[1] = 0x27593AFF;
        format(cardText[1], sizeof(cardText[]),
            "~w~RUMAH SAYA~n~~w~Belum memiliki rumah~n~~r~[TIDAK ADA]");
    }

    // [2] BANDARA LS (LSIA) — Always Active!
    if (storm) {
        cardBgCol[2] = 0x102E24EE;
        cardBarCol[2] = 0x22C55EFF;
        format(cardText[2], sizeof(cardText[]),
            "~g~BANDARA LS (LSIA)~n~~w~Los Santos Intl Airport~n~~g~[WAJIB PASCA BADAI]");
    } else {
        cardBgCol[2] = 0x12261AE6;
        cardBarCol[2] = 0x22C55EFF;
        format(cardText[2], sizeof(cardText[]),
            "~g~BANDARA LS (LSIA)~n~~w~Los Santos Intl Airport~n~~g~[SELALU AKTIF]");
    }

    // [3] MARKAS FAKSI / PUSAT KOTA
    if (storm) {
        cardBgCol[3] = 0x261318E6;
        cardBarCol[3] = 0xEF4444FF;
        format(cardText[3], sizeof(cardText[]),
            "~r~%s~n~~w~Dialihkan ke Bandara LSIA~n~~r~[TERKUNCI PASCA BADAI]",
            (lid != -1) ? "MARKAS FAKSI" : "PUSAT KOTA LS");
    } else if (lid != -1 && PlayerData[playerid][pFaction] != -1) {
        new facName[32], cleanFac[32];
        strmid(facName, FactionData[PlayerData[playerid][pFaction]][factionName], 0, 24, sizeof(facName));
        KSpawn_SanitizeTD(facName, cleanFac, sizeof(cleanFac));
        cardBgCol[3] = 0x1D1A36E6;
        cardBarCol[3] = 0xA855F7FF;
        format(cardText[3], sizeof(cardText[]),
            "~p~MARKAS FAKSI~n~~w~%s~n~~g~[TERSEDIA]", cleanFac);
    } else {
        cardBgCol[3] = 0x12261AE6;
        cardBarCol[3] = 0x52FF2EFF;
        format(cardText[3], sizeof(cardText[]),
            "~g~~h~PUSAT KOTA LS~n~~w~Pershing Square - City Hall~n~~g~[TERSEDIA]");
    }

    // Build the 4 Clickable Cards
    for (new c = 0; c < 4; c++) {
        // Clickable card surface (182 x 72)
        gSpawn_CardBg[playerid][c] = CreatePlayerTextDraw(playerid, cardX[c], cardY[c], "LD_SPAC:white");
        PlayerTextDrawFont(playerid, gSpawn_CardBg[playerid][c], 4);
        PlayerTextDrawTextSize(playerid, gSpawn_CardBg[playerid][c], 182.0, 72.0);
        PlayerTextDrawColor(playerid, gSpawn_CardBg[playerid][c], cardBgCol[c]);
        PlayerTextDrawSetSelectable(playerid, gSpawn_CardBg[playerid][c], 1);
        PlayerTextDrawShow(playerid, gSpawn_CardBg[playerid][c]);

        // Left colored status accent bar
        gSpawn_CardBar[playerid][c] = CreatePlayerTextDraw(playerid, cardX[c], cardY[c], "LD_SPAC:white");
        PlayerTextDrawFont(playerid, gSpawn_CardBar[playerid][c], 4);
        PlayerTextDrawTextSize(playerid, gSpawn_CardBar[playerid][c], 3.5, 72.0);
        PlayerTextDrawColor(playerid, gSpawn_CardBar[playerid][c], cardBarCol[c]);
        PlayerTextDrawShow(playerid, gSpawn_CardBar[playerid][c]);

        // Card Text Content
        gSpawn_CardTxt[playerid][c] = CreatePlayerTextDraw(playerid, cardX[c] + 12.0, cardY[c] + 11.0, cardText[c]);
        PlayerTextDrawFont(playerid, gSpawn_CardTxt[playerid][c], 1);
        PlayerTextDrawLetterSize(playerid, gSpawn_CardTxt[playerid][c], 0.19, 0.96);
        PlayerTextDrawTextSize(playerid, gSpawn_CardTxt[playerid][c], cardX[c] + 176.0, 68.0);
        PlayerTextDrawAlignment(playerid, gSpawn_CardTxt[playerid][c], 1);
        PlayerTextDrawColor(playerid, gSpawn_CardTxt[playerid][c], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gSpawn_CardTxt[playerid][c], 0);
        PlayerTextDrawSetShadow(playerid, gSpawn_CardTxt[playerid][c], 0);
        PlayerTextDrawSetProportional(playerid, gSpawn_CardTxt[playerid][c], 1);
        PlayerTextDrawShow(playerid, gSpawn_CardTxt[playerid][c]);
    }

    gSpawn_TDCreated[playerid] = true;
    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1054, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= EXECUTE SPAWN =========================

static KajurSpawn_Execute(playerid, cardIdx)
{
    if (!IsPlayerConnected(playerid)) return 0;

    new bool:storm = gSpawn_StormMode[playerid];
    new bool:isPreview = gSpawn_IsPreview[playerid];
    new Float:tx = KSPAWN_LSIA_X;
    new Float:ty = KSPAWN_LSIA_Y;
    new Float:tz = KSPAWN_LSIA_Z;
    new Float:ta = KSPAWN_LSIA_A;
    new tint = 0, tvw = 0;
    new toastTitle[36], toastBody[108];

    switch (cardIdx) {
        case KSPAWN_CARD_LAST: {
            if (storm || (gSpawn_LastPos[playerid][0] == 0.0 && gSpawn_LastPos[playerid][1] == 0.0 && gSpawn_LastPos[playerid][2] == 0.0)) {
                // Badai / Server Restart or unset origin -> Bandara LSIA fallback!
                format(toastTitle, sizeof(toastTitle), "SPAWN BANDARA LSIA");
                format(toastBody, sizeof(toastBody), storm ? "Server baru saja badai/restart! Last Location dialihkan ke Bandara LSIA." : "Koordinat terakhir belum tercatat, dialihkan aman ke Bandara LSIA.");
            } else {
                tx = gSpawn_LastPos[playerid][0];
                ty = gSpawn_LastPos[playerid][1];
                tz = gSpawn_LastPos[playerid][2];
                ta = gSpawn_LastPos[playerid][3];
                tint = gSpawn_LastInt[playerid];
                tvw = gSpawn_LastVW[playerid];
                format(toastTitle, sizeof(toastTitle), "LAST LOCATION");
                format(toastBody, sizeof(toastBody), "Kamu melanjutkan perjalanan di lokasi terakhir (%s).", GetLocation(tx, ty, tz));
            }
        }
        case KSPAWN_CARD_HOUSE: {
            if (storm) {
                PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
                SendErrorMessage(playerid, "Tidak bisa spawn di rumah pasca badai/restart! Pilih Bandara LS (LSIA).");
                return 0;
            }
            new hid = gSpawn_HouseIdx[playerid];
            if (hid == -1 || !House_IsOwner(playerid, hid)) {
                PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
                SendErrorMessage(playerid, "Kamu belum memiliki rumah! Pilih Bandara LSIA atau Last Location.");
                return 0;
            }
            tx = HouseData[hid][housePos][0];
            ty = HouseData[hid][housePos][1];
            tz = HouseData[hid][housePos][2];
            ta = HouseData[hid][housePos][3];
            tint = HouseData[hid][houseExterior];
            tvw = HouseData[hid][houseExteriorVW];
            format(toastTitle, sizeof(toastTitle), "SPAWN RUMAH");
            format(toastBody, sizeof(toastBody), "Selamat datang kembali di rumahmu (%s).", HouseData[hid][houseAddress]);
        }
        case KSPAWN_CARD_AIRPORT: {
            format(toastTitle, sizeof(toastTitle), "BANDARA LS (LSIA)");
            format(toastBody, sizeof(toastBody), storm ? "Mendarat aman di Bandara Los Santos pasca badai/restart!" : "Kamu mendarat di Bandara Internasional Los Santos.");
        }
        case KSPAWN_CARD_EXTRA: {
            if (storm) {
                PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
                SendErrorMessage(playerid, "Lokasi ini terkunci pasca badai/restart! Pilih Bandara LS (LSIA).");
                return 0;
            }
            new lid = gSpawn_LockerIdx[playerid];
            if (lid != -1 && Iter_Contains(Lockers, lid) && PlayerData[playerid][pFaction] != -1) {
                tx = LockerData[lid][lPos][0];
                ty = LockerData[lid][lPos][1];
                tz = LockerData[lid][lPos][2];
                ta = 0.0;
                tint = LockerData[lid][lInterior];
                tvw = LockerData[lid][lWorld];
                format(toastTitle, sizeof(toastTitle), "MARKAS FAKSI");
                format(toastBody, sizeof(toastBody), "Kamu spawn di markas %s.", FactionData[PlayerData[playerid][pFaction]][factionName]);
            } else {
                tx = KSPAWN_CITY_X;
                ty = KSPAWN_CITY_Y;
                tz = KSPAWN_CITY_Z;
                ta = KSPAWN_CITY_A;
                tint = 0;
                tvw = 0;
                format(toastTitle, sizeof(toastTitle), "PUSAT KOTA LS");
                format(toastBody, sizeof(toastBody), "Kamu spawn di Pershing Square - City Hall Los Santos.");
            }
        }
        default: {
            format(toastTitle, sizeof(toastTitle), "BANDARA LS (LSIA)");
            format(toastBody, sizeof(toastBody), "Kamu mendarat di Bandara Internasional Los Santos.");
        }
    }

    new bool:isFirstSpawn = gSpawn_PendingFirstSpawn[playerid];

    // Close UI & unlock controls
    KajurSpawn_CloseUI(playerid, true);

    // Sync saved PlayerData coords before placing player
    PlayerData[playerid][pPos][0] = tx;
    PlayerData[playerid][pPos][1] = ty;
    PlayerData[playerid][pPos][2] = tz;
    PlayerData[playerid][pPos][3] = ta;
    PlayerData[playerid][pInterior] = tint;
    PlayerData[playerid][pWorld] = tvw;

    if (isFirstSpawn) {
        new spawnSkin = (PlayerData[playerid][pOnDuty] && PlayerData[playerid][pSkinFaction] > 0) ? PlayerData[playerid][pSkinFaction] : PlayerData[playerid][pSkin];
        SetSpawnInfo(playerid, NO_TEAM, spawnSkin, tx, ty, tz + 0.5, ta, 0, 0, 0, 0, 0, 0);
        Streamer_UpdateEx(playerid, tx, ty, tz, tvw, tint);
        Player_ToggleTelportAntiCheat(playerid, false);
        Streamer_ToggleIdleUpdate(playerid, 1);
        SetPlayerInterior(playerid, tint);
        SetPlayerVirtualWorld(playerid, tvw);
        SetPVarInt(playerid, "GL_SpawnSelectorJustSpawned", 1);
        TogglePlayerSpectating(playerid, 0);
        Player_ToggleTelportAntiCheat(playerid, true);
        SetTimerEx("SpawnTimer", 600, false, "d", playerid);
    } else {
        SetPlayerInterior(playerid, tint);
        SetPlayerVirtualWorld(playerid, tvw);
        SetPlayerFacingAngle(playerid, ta);
        SetPlayerPosEx(playerid, tx, ty, tz, 1200);
    }

    // Record valid spawn timestamp so normal relogs unlock Last Loc & Rumah (until next server restart!)
    if (!isPreview) {
        gSpawn_SkipSave[playerid] = false;
        KajurSpawn_SaveTimestamp(playerid);
    }

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, toastTitle, toastBody, 4500);
    return 1;
}

// ========================= PUBLIC ENTRY & CALLBACKS =========================

forward KajurSpawn_Begin(playerid);
public KajurSpawn_Begin(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    // Never override Jail, Hospital, Injured, Cuffed, or New Character creation
    if (!PlayerData[playerid][pCreated] || PlayerData[playerid][pJailTime] > 0 || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pWorld] == PRISON_WORLD)
        return 0;

    // Capture real last saved position BEFORE anything modifies interior/VW
    gSpawn_LastPos[playerid][0] = PlayerData[playerid][pPos][0];
    gSpawn_LastPos[playerid][1] = PlayerData[playerid][pPos][1];
    gSpawn_LastPos[playerid][2] = PlayerData[playerid][pPos][2];
    gSpawn_LastPos[playerid][3] = PlayerData[playerid][pPos][3];
    gSpawn_LastInt[playerid] = PlayerData[playerid][pInterior];
    gSpawn_LastVW[playerid] = PlayerData[playerid][pWorld];

    // Immediately mark UI open so HUD stays hidden and SetPlayerToUnfreeze won't unfreeze early
    g_KajurSpawnUIOpen[playerid] = true;
    gSpawn_IsPreview[playerid] = false;
    gSpawn_PendingFirstSpawn[playerid] = true;

    // Immediately keep player in spectating with aerial camera so Last Location never flashes
    TogglePlayerSpectating(playerid, 1);
    SetPlayerInterior(playerid, 0);
    SetPlayerVirtualWorld(playerid, 9000 + playerid);
    InterpolateCameraPos(playerid, 1525.0, -2318.0, 56.0, 1692.0, -2256.0, 32.0, 18000, CAMERA_MOVE);
    InterpolateCameraLookAt(playerid, KSPAWN_LSIA_X, KSPAWN_LSIA_Y, KSPAWN_LSIA_Z + 1.5, KSPAWN_LSIA_X, KSPAWN_LSIA_Y, KSPAWN_LSIA_Z + 1.0, 18000, CAMERA_MOVE);

    new tok = ++gSpawn_QueryToken[playerid];
    if (gSpawn_TimeoutTimer[playerid] != -1) KillTimer(gSpawn_TimeoutTimer[playerid]);
    gSpawn_TimeoutTimer[playerid] = SetTimerEx("KajurSpawn_TimeoutFallback", 6000, false, "ddd", playerid, PlayerData[playerid][pID], tok);

    new query[128];
    mysql_format(g_iHandle, query, sizeof(query),
        "SELECT `last_logout` FROM `kajur_spawn_state` WHERE `char_id` = '%d' LIMIT 1",
        PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, query, "KajurSpawn_OnQuery", "ddd", playerid, PlayerData[playerid][pID], tok);
    return 1;
}

forward KajurSpawn_TimeoutFallback(playerid, charid, tok);
public KajurSpawn_TimeoutFallback(playerid, charid, tok)
{
    gSpawn_TimeoutTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] != charid || !g_KajurSpawnUIOpen[playerid] || gSpawn_QueryToken[playerid] != tok)
        return 0;
    if (gSpawn_UIActive[playerid]) return 0;

    gSpawn_StormMode[playerid] = true;
    KajurSpawn_ShowUI(playerid);
    return 1;
}

forward KajurSpawn_OnQuery(playerid, charid, tok);
public KajurSpawn_OnQuery(playerid, charid, tok)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] != charid || !g_KajurSpawnUIOpen[playerid] || gSpawn_QueryToken[playerid] != tok)
        return 0;

    if (gSpawn_TimeoutTimer[playerid] != -1) {
        KillTimer(gSpawn_TimeoutTimer[playerid]);
        gSpawn_TimeoutTimer[playerid] = -1;
    }

    new lastLogout = 0;
    if (cache_num_rows() > 0) {
        cache_get_value_int(0, "last_logout", lastLogout);
    }

    // If last logout was BEFORE server boot (or first time), trigger Storm/Restart -> Bandara LSIA rule!
    gSpawn_StormMode[playerid] = (lastLogout < g_KajurServerBootTime);

    if (gSpawn_ShowTimer[playerid] != -1) {
        KillTimer(gSpawn_ShowTimer[playerid]);
    }
    // Short delay so client spectate camera settles cleanly before showing cards
    gSpawn_ShowTimer[playerid] = SetTimerEx("KajurSpawn_ShowUICb", 150, false, "d", playerid);
    return 1;
}

forward KajurSpawn_ShowUICb(playerid);
public KajurSpawn_ShowUICb(playerid)
{
    gSpawn_ShowTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !g_KajurSpawnUIOpen[playerid])
        return 0;

    KajurSpawn_ShowUI(playerid);
    return 1;
}

forward KajurSpawn_OnClickTD(playerid, Text:clickedid);
public KajurSpawn_OnClickTD(playerid, Text:clickedid)
{
    if (!gSpawn_UIActive[playerid])
        return 0;

    // Pressing ESC automatically spawns player safely (Bandara if badai, Last Loc if normal)
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gSpawn_OpenTick[playerid] < 350) return 1;
        KajurSpawn_Execute(playerid, gSpawn_StormMode[playerid] ? KSPAWN_CARD_AIRPORT : KSPAWN_CARD_LAST);
        return 1;
    }
    return 0;
}

forward KajurSpawn_OnClickPTD(playerid, PlayerText:playertextid);
public KajurSpawn_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gSpawn_UIActive[playerid])
        return 0;

    for (new c = 0; c < 4; c++) {
        if (playertextid == gSpawn_CardBg[playerid][c]) {
            KajurSpawn_Execute(playerid, c);
            return 1;
        }
    }
    return 0;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    g_KajurServerBootTime = gettime();
    KajurSpawn_CreateGlobal();

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_spawn_state` (\
            `char_id` INT NOT NULL PRIMARY KEY,\
            `last_logout` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    printf("[Green Line Module] Login Spawn Selector + Storm/Restart Bandara Rule loaded (BootTime: %d).", g_KajurServerBootTime);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    KajurSpawn_ResetVars(playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    // Save last_logout ONLY if player actually spawned into the city (prevents bypassing Badai by /q on spawn screen!)
    if (SQL_IsCharacterLogged(playerid) && PlayerData[playerid][pID] > 0 && !g_KajurSpawnUIOpen[playerid] && !gSpawn_SkipSave[playerid]) {
        KajurSpawn_SaveTimestamp(playerid);
    }

    DeletePVar(playerid, "GL_SpawnSelectorJustSpawned");
    KajurSpawn_CloseUI(playerid, false);
    KajurSpawn_ResetVars(playerid);
    return 1;
}

// ========================= ADMIN TEST COMMANDS =========================

CMD:testspawn(playerid, params[])
{
    if (CheckAdmin(playerid, 4))
        return PermissionError(playerid);

    if (gSpawn_UIActive[playerid]) {
        KajurSpawn_Execute(playerid, KSPAWN_CARD_LAST);
        return 1;
    }

    if (IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Turun dari kendaraan terlebih dahulu sebelum /testspawn.");

    new mode = 0;
    if (!isnull(params)) {
        if (!strcmp(params, "badai", true) || !strcmp(params, "1", true)) mode = 1;
        else mode = 0;
    }

    GetPlayerPos(playerid, gSpawn_LastPos[playerid][0], gSpawn_LastPos[playerid][1], gSpawn_LastPos[playerid][2]);
    GetPlayerFacingAngle(playerid, gSpawn_LastPos[playerid][3]);
    gSpawn_LastInt[playerid] = GetPlayerInterior(playerid);
    gSpawn_LastVW[playerid] = GetPlayerVirtualWorld(playerid);
    gSpawn_StormMode[playerid] = (mode == 1);
    gSpawn_IsPreview[playerid] = true;

    KajurSpawn_ShowUI(playerid);
    SendServerMessage(playerid, "Preview Spawn Selector dibuka (Mode: %s"WHITE"). Gunakan /testspawn 0 (Normal) atau /testspawn 1 (Badai).", mode ? RED"BADAI / RESTART" : GREEN"NORMAL");
    return 1;
}

CMD:setbadai(playerid, params[])
{
    if (CheckAdmin(playerid, 7))
        return PermissionError(playerid);

    g_KajurServerBootTime = gettime();
    mysql_tquery(g_iHandle, "UPDATE `kajur_spawn_state` SET `last_logout` = 0");

    // Mark online players so if they relog right now, they get the Badai -> Bandara screen!
    foreach (new i : Player) {
        if (SQL_IsCharacterLogged(i)) {
            gSpawn_SkipSave[i] = true;
        }
    }

    SendClientMessageToAllEx(X11_TOMATO_1, "[GREEN LINE RP]: "WHITE"Status "RED"BADAI KOTA"WHITE" diaktifkan oleh Admin! Saat login berikutnya semua warga akan mendarat di "GREEN"Bandara LSIA"WHITE".");
    return 1;
}
