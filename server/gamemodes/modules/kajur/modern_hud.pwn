/*==============================================================================
    Kajur Roleplay - 3-Style Modern HUD (with Player Role/ID/Money/Level)
                     & 3 Matching Dynamic Speedometers
    Developer: hotwill
    Module: modules/kajur/modern_hud.pwn

    Features:
      - Top-Center Sleek Glass Watermark: KAJUR | ROLEPLAY
      - Live Player Role Detection:
          * LSPD / EMS / GOV / SANEWS / GANG (Nama Geng) / Job (MECHANIC, TAXI, dll) / FREELANCE
      - 3 Distinct Clean HUD Modes + 3 Matching Speedometers (/hud 1 / 2 / 3):
          * Style 1: Modern Glass Card (Kanan Bawah) + Digital Card Speedometer
          * Style 2: Minimalist Radial Circles (Tengah Bawah) + Sport Racing Telemetry Speedometer
          * Style 3: Ultra-Clean Minimalist Split Pill (Pojok Kanan) + Wide Cockpit Bar Speedometer
      - Zero center-screen clutter; strictly inside 640x448 safe canvas (y <= 438)
      - Auto-Hide Suppression:
          * Automatically hides HUD, Speedo & Hotbar when opening /hp, /invgrid,
            Clothes Shop, /meja Tabletop Scene, Spectate, or /toghud
==============================================================================*/

#if defined _KAJUR_HUD_INC
    #endinput
#endif
#define _KAJUR_HUD_INC

#define KHUD_STYLE_CARD     1
#define KHUD_STYLE_RADIAL   2
#define KHUD_STYLE_MINIMAL  3
#define KHUD_STYLE_SIMPLE   4

#define KHUD1_BAR_W         80.0
#define KHUD2_BAR_W         20.0
#define KHUD3_BAR_W         36.0
#define KHUD4_MAX_G         68

#define KSPD1_BAR_W         72.0
#define KSPD2_RPM_W         112.0
#define KSPD2_SUB_W         52.0
#define KSPD3_RPM_W         82.0
#define KSPD3_SUB_W         42.0

// ===================== GLOBAL STATIC TEXTDRAWS =====================
static Text:gKajurWM[10];
static Text:gKajurHUD1_G[9];
static Text:gKajurHUD2_G[8];
static Text:gKajurHUD3_G[14];
static Text:gKajurHUD4_G[KHUD4_MAX_G];
static gKajurHUD4_GCount = 0;

static Text:gKajurSpd1_G[7];
static Text:gKajurSpd2_G[8];
static Text:gKajurSpd3_G[8];
static bool:gKajurHUD_GlobalCreated = false;

// ===================== PER-PLAYER DYNAMIC TEXTDRAWS (LAZY!) =====================
// Style 1 (Glass Card): 12 PlayerTDs
static PlayerText:gKajurHUD1_P[MAX_PLAYERS][12];
static bool:gKajurHUD1_Created[MAX_PLAYERS] = {false, ...};

// Style 2 (Radial): 4x5 circles + 2 caption lines = 22 PlayerTDs
static PlayerText:gKajurHUD2_Ring[MAX_PLAYERS][4];
static PlayerText:gKajurHUD2_Inner[MAX_PLAYERS][4];
static PlayerText:gKajurHUD2_Icon[MAX_PLAYERS][4];
static PlayerText:gKajurHUD2_Bar[MAX_PLAYERS][4];
static PlayerText:gKajurHUD2_Pct[MAX_PLAYERS][4];
static PlayerText:gKajurHUD2_Info[MAX_PLAYERS];
static PlayerText:gKajurHUD2_Loc[MAX_PLAYERS];
static bool:gKajurHUD2_Created[MAX_PLAYERS] = {false, ...};
static gKajurHUD2_LastCol[MAX_PLAYERS][4];

// Style 3 (Minimalist Split Pill): 12 PlayerTDs
static PlayerText:gKajurHUD3_P[MAX_PLAYERS][12];
static bool:gKajurHUD3_Created[MAX_PLAYERS] = {false, ...};

// Style 4 (Simple Role/Cash/Bank + Clean Status Bars): 10 PlayerTDs
static PlayerText:gKajurHUD4_P[MAX_PLAYERS][10];
static bool:gKajurHUD4_Created[MAX_PLAYERS] = {false, ...};

// Speedometer (8-9 PlayerTDs for whichever style is active!)
static PlayerText:gKajurSpd_P[MAX_PLAYERS][10];
static gKajurSpd_CreatedStyle[MAX_PLAYERS] = {0, ...}; // 0=none, 1=spd1, 2=spd2, 3=spd3

// Runtime visibility state
static gKajurHUD_ActiveStyle[MAX_PLAYERS] = {0, ...};
static gKajurSpd_ActiveStyle[MAX_PLAYERS] = {0, ...};
static bool:gKajurWM_Shown[MAX_PLAYERS] = {false, ...};

static gKajurHUD_Timer = -1;
static gKajurSpeed_Timer = -1;

// Radial circle centers (4 circles centered at x=320.0, y=410.5)
static const Float:gRadialCX[4] = { 264.5, 301.5, 338.5, 375.5 };
static const gRadialIcons[4][24] = {
    "hud:radar_girlfriend", // 0: HP / Darah
    "hud:radar_dateFood",   // 1: Makanan (Food)
    "hud:radar_dateDrink",  // 2: Minuman (Drink)
    "hud:radar_light"       // 3: Stress
};

// ========================= HELPERS =========================

static KajurColor_HP(Float:pct)
{
    if (pct <= 25.0) return 0xEF4444FF;
    if (pct <= 55.0) return 0xF59E0BFF;
    return 0xF43F5EFF;
}

static KajurColor_Food(Float:pct)
{
    if (pct <= 20.0) return 0xEF4444FF;
    if (pct <= 45.0) return 0xF59E0BFF;
    return 0x22C55EFF;
}

static KajurColor_Drink(Float:pct)
{
    if (pct <= 20.0) return 0xEF4444FF;
    if (pct <= 45.0) return 0xF59E0BFF;
    return 0x52FF2EFF;
}

static KajurColor_Stress(Float:pct)
{
    if (pct >= 80.0) return 0xEF4444FF;
    if (pct >= 55.0) return 0xF59E0BFF;
    if (pct >= 30.0) return 0xA855F7FF;
    return 0x76FF03FF;
}

static KajurHUD_FormatShortMoney(amount, out[], len)
{
    if (amount >= 1000000 || amount <= -1000000) {
        format(out, len, "$%.1fM", float(amount) / 1000000.0);
    } else if (amount >= 10000 || amount <= -10000) {
        format(out, len, "$%dk", amount / 1000);
    } else {
        format(out, len, "$%d", amount);
    }
    return 1;
}

// Returns clean role string + RGBA color + GameText color tag (~b~, ~r~, ~g~, ~y~, ~w~)
static KajurHUD_GetRole(playerid, out[], len, &outCol, gtTag[], gtLen)
{
    new fid = PlayerData[playerid][pFaction];
    if (fid >= 0 && fid < MAX_FACTIONS && FactionData[fid][factionExists]) {
        switch (FactionData[fid][factionType]) {
            case FACTION_POLICE: {
                format(out, len, PlayerData[playerid][pOnDuty] ? "SAPD - ON DUTY" : "SAPD - POLISI");
                outCol = 0x52FF2EFF;
                format(gtTag, gtLen, "~g~~h~");
                return 1;
            }
            case FACTION_MEDIC: {
                format(out, len, PlayerData[playerid][pOnDuty] ? "SAFD - ON DUTY" : "SAFD - MEDIS");
                outCol = 0xFB7185FF;
                format(gtTag, gtLen, "~r~~h~");
                return 1;
            }
            case FACTION_GOV, FACTION_SAGS: {
                format(out, len, "GOV - PEMERINTAH");
                outCol = 0xFACC15FF;
                format(gtTag, gtLen, "~y~");
                return 1;
            }
            case FACTION_NEWS: {
                format(out, len, "SANEWS - MEDIA");
                outCol = 0xC084FCFF;
                format(gtTag, gtLen, "~p~");
                return 1;
            }
            case FACTION_GANG: {
                new gshort[14];
                strmid(gshort, FactionData[fid][factionName], 0, 11);
                format(out, len, "GANG - %s", gshort);
                outCol = 0xC084FCFF;
                format(gtTag, gtLen, "~p~");
                return 1;
            }
        }
    }

    // Dedicated Mapped Resto Role!
    if (g_KajurRestoRank[playerid] > 0) {
        new rName[14];
        switch (g_KajurRestoRank[playerid]) {
            case 1: format(rName, sizeof(rName), "TRAINEE");
            case 2: format(rName, sizeof(rName), "KASIR");
            case 3: format(rName, sizeof(rName), "CHEF");
            case 4: format(rName, sizeof(rName), "MANAGER");
            default: format(rName, sizeof(rName), "OWNER");
        }
        format(out, len, "RESTO - %s", rName);
        outCol = 0xF59E0BFF;
        format(gtTag, gtLen, "~y~");
        return 1;
    }

    new job = PlayerData[playerid][pJob][0];
    if (job <= 0) job = PlayerData[playerid][pJob][1];
    switch (job) {
        case JOB_COURIER:     format(out, len, "WARGA - COURIER");
        case JOB_MECHANIC:    format(out, len, "WARGA - MECHANIC");
        case JOB_TAXI:        format(out, len, "WARGA - TAXI");
        case JOB_UNLOADER:    format(out, len, "WARGA - UNLOADER");
        case JOB_MINER:       format(out, len, "WARGA - MINER");
        case JOB_FOOD_VENDOR: format(out, len, "WARGA - VENDOR");
        case JOB_SORTER:      format(out, len, "WARGA - SORTER");
        case JOB_ARMS_DEALER: format(out, len, "WARGA - ARMS DLR");
        case JOB_LUMBERJACK:  format(out, len, "WARGA - LUMBER");
        case JOB_SMUGGLER:    format(out, len, "WARGA - SMUGGLER");
        case JOB_FARMER:      format(out, len, "WARGA - FARMER");
        case JOB_BUILDER:     format(out, len, "WARGA - BUILDER");
        default:              format(out, len, "WARGA - FREELANCER");
    }

    if (job > 0) {
        outCol = 0x4ADE80FF;
        format(gtTag, gtLen, "~g~");
    } else {
        outCol = 0xF8FAFCFF;
        format(gtTag, gtLen, "~w~");
    }
    return 1;
}

static KajurHUD_GetStyle(playerid)
{
    if (PlayerData[playerid][pHUD] == KHUD_STYLE_CARD) return KHUD_STYLE_CARD;
    if (PlayerData[playerid][pHUD] == KHUD_STYLE_RADIAL) return KHUD_STYLE_RADIAL;
    if (PlayerData[playerid][pHUD] == KHUD_STYLE_MINIMAL) return KHUD_STYLE_MINIMAL;
    return KHUD_STYLE_SIMPLE; // New clean minimalist default (Image 2 + Status Bars!)
}

new bool:g_KajurExtraUIOpen[MAX_PLAYERS] = {false, ...};
static gKajurHUD_LastStyle[MAX_PLAYERS] = {-1, ...};
static gKajurHUD_LastCash[MAX_PLAYERS];
static gKajurHUD_LastBank[MAX_PLAYERS];
static gKajurHUD_LastTime[MAX_PLAYERS];
static gKajurHUD_LastHp[MAX_PLAYERS];
static gKajurHUD_LastFood[MAX_PLAYERS];
static gKajurHUD_LastDrink[MAX_PLAYERS];
static gKajurHUD_LastStress[MAX_PLAYERS];
static gKajurHUD_LastZone[MAX_PLAYERS][24];
static gKajurHUD_RefreshCtr[MAX_PLAYERS];

static bool:KajurHUD_IsSuppressed(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || !PlayerData[playerid][pCreated])
        return true;
    if (!g_KajurHUDActive[playerid] || PlayerData[playerid][pTogHud])
        return true;
    if (g_KajurPhoneOpen[playerid] || g_KajurInvOpen[playerid] || g_KajurClothesOpen[playerid] || g_KajurTableUIOpen[playerid] || g_KajurDealerUIOpen[playerid] || g_KajurSpawnUIOpen[playerid] || g_KajurWashUIOpen[playerid] || g_KajurRobUIOpen[playerid] || g_KajurRadialOpen[playerid] || g_KajurToysEditOpen[playerid] || g_KajurSuiteUIOpen[playerid] || g_KajurTabletOpen[playerid] || g_KajurGarkotOpen[playerid] || g_KajurFacUIOpen[playerid] || g_KajurExtraUIOpen[playerid] || CallLocalFunction("GLRadioHT_IsOpen", "d", playerid))
        return true;
    if (GetPlayerState(playerid) == PLAYER_STATE_SPECTATING)
        return true;
    return false;
}

// Helper for mathematically clean rounded squares in HUD Style 4
static KHUD4_AddSpr(Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (gKajurHUD4_GCount >= KHUD4_MAX_G) return -1;
    new idx = gKajurHUD4_GCount++;
    gKajurHUD4_G[idx] = TextDrawCreate(x, y, tex);
    TextDrawFont(gKajurHUD4_G[idx], 4);
    TextDrawTextSize(gKajurHUD4_G[idx], w, h);
    TextDrawAlignment(gKajurHUD4_G[idx], 1);
    TextDrawColor(gKajurHUD4_G[idx], col);
    return idx;
}

static KHUD4_AddRoundedSq(Float:x, Float:y, Float:w, Float:h, Float:d, col)
{
    new Float:r = d * 0.5;
    KHUD4_AddSpr(x,         y,         d, d, "LD_POOL:ball", col);
    KHUD4_AddSpr(x + w - d, y,         d, d, "LD_POOL:ball", col);
    KHUD4_AddSpr(x,         y + h - d, d, d, "LD_POOL:ball", col);
    KHUD4_AddSpr(x + w - d, y + h - d, d, d, "LD_POOL:ball", col);
    KHUD4_AddSpr(x,         y + r,     w, h - d, "LD_SPAC:white", col);
    KHUD4_AddSpr(x + r,     y,         w - d, h, "LD_SPAC:white", col);
    return 1;
}

// ========================= GLOBAL CREATION =========================

static KajurHUD_CreateGlobal()
{
    if (gKajurHUD_GlobalCreated)
        return 1;

    // ===================== MODERN WATERMARK (Top-Center Sleek Glass Badge) =====================
    // Crisp obsidian glass pill card with clean 1.8px top neon bar (no protruding circle artifacts)
    gKajurWM[0] = TextDrawCreate(253.0, 4.0, "ld_spac:white");
    TextDrawFont(gKajurWM[0], 4);
    TextDrawTextSize(gKajurWM[0], 134.0, 24.0);
    TextDrawColor(gKajurWM[0], 0x14532DAA);

    gKajurWM[1] = TextDrawCreate(254.0, 5.0, "ld_spac:white");
    TextDrawFont(gKajurWM[1], 4);
    TextDrawTextSize(gKajurWM[1], 132.0, 22.0);
    TextDrawColor(gKajurWM[1], 0x06100AE8);

    gKajurWM[2] = TextDrawCreate(254.0, 4.0, "ld_spac:white");
    TextDrawFont(gKajurWM[2], 4);
    TextDrawTextSize(gKajurWM[2], 132.0, 1.8);
    TextDrawColor(gKajurWM[2], 0x39FF14FF);

    gKajurWM[3] = TextDrawCreate(254.0, 26.5, "ld_spac:white");
    TextDrawFont(gKajurWM[3], 4);
    TextDrawTextSize(gKajurWM[3], 132.0, 0.8);
    TextDrawColor(gKajurWM[3], 0x39FF1466);

    // Subtle vertical divider between GLRP badge and brand text
    gKajurWM[4] = TextDrawCreate(283.5, 8.0, "ld_spac:white");
    TextDrawFont(gKajurWM[4], 4);
    TextDrawTextSize(gKajurWM[4], 1.0, 16.0);
    TextDrawColor(gKajurWM[4], 0x39FF1444);

    // Subtle dark highlight backing on right side
    gKajurWM[5] = TextDrawCreate(286.0, 6.2, "ld_spac:white");
    TextDrawFont(gKajurWM[5], 4);
    TextDrawTextSize(gKajurWM[5], 96.0, 19.6);
    TextDrawColor(gKajurWM[5], 0x0A1C1280);

    // Left Circular Neon Emblem ("GLRP")
    gKajurWM[6] = TextDrawCreate(257.5, 6.2, "LD_POOL:ball");
    TextDrawFont(gKajurWM[6], 4);
    TextDrawTextSize(gKajurWM[6], 21.0, 21.0);
    TextDrawColor(gKajurWM[6], 0x39FF14FF);

    gKajurWM[7] = TextDrawCreate(268.0, 12.0, "GLRP");
    TextDrawFont(gKajurWM[7], 2);
    TextDrawLetterSize(gKajurWM[7], 0.125, 0.62);
    TextDrawAlignment(gKajurWM[7], 2);
    TextDrawColor(gKajurWM[7], 0x041208FF);
    TextDrawSetOutline(gKajurWM[7], 0);
    TextDrawSetShadow(gKajurWM[7], 0);
    TextDrawSetProportional(gKajurWM[7], 1);

    // Dual-Tone Crisp Typography ("GREEN LINE" + "ROLEPLAY")
    gKajurWM[8] = TextDrawCreate(334.0, 7.2, "GREEN ~w~LINE");
    TextDrawFont(gKajurWM[8], 2);
    TextDrawLetterSize(gKajurWM[8], 0.205, 0.92);
    TextDrawAlignment(gKajurWM[8], 2);
    TextDrawColor(gKajurWM[8], 0x39FF14FF);
    TextDrawSetOutline(gKajurWM[8], 0);
    TextDrawSetShadow(gKajurWM[8], 0);
    TextDrawSetProportional(gKajurWM[8], 1);

    gKajurWM[9] = TextDrawCreate(334.0, 17.0, "ROLEPLAY");
    TextDrawFont(gKajurWM[9], 2);
    TextDrawLetterSize(gKajurWM[9], 0.130, 0.60);
    TextDrawAlignment(gKajurWM[9], 2);
    TextDrawColor(gKajurWM[9], 0x86EFACFF);
    TextDrawSetOutline(gKajurWM[9], 0);
    TextDrawSetShadow(gKajurWM[9], 0);
    TextDrawSetProportional(gKajurWM[9], 1);

    // ===================== HUD STYLE 1: MODERN CARD (Bottom-Right, y=346..438) =====================
    gKajurHUD1_G[0] = TextDrawCreate(492.0, 346.0, "ld_spac:white");
    TextDrawFont(gKajurHUD1_G[0], 4);
    TextDrawTextSize(gKajurHUD1_G[0], 136.0, 92.0);
    TextDrawColor(gKajurHUD1_G[0], 0x07120BE6);

    gKajurHUD1_G[1] = TextDrawCreate(492.0, 346.0, "ld_spac:white");
    TextDrawFont(gKajurHUD1_G[1], 4);
    TextDrawTextSize(gKajurHUD1_G[1], 136.0, 1.8);
    TextDrawColor(gKajurHUD1_G[1], 0x39FF14FF);

    gKajurHUD1_G[2] = TextDrawCreate(498.0, 385.5, "ld_spac:white");
    TextDrawFont(gKajurHUD1_G[2], 4);
    TextDrawTextSize(gKajurHUD1_G[2], 124.0, 0.8);
    TextDrawColor(gKajurHUD1_G[2], 0x1E3A2999);

    gKajurHUD1_G[3] = TextDrawCreate(498.5, 391.0, "hud:radar_dateFood");
    TextDrawFont(gKajurHUD1_G[3], 4);
    TextDrawTextSize(gKajurHUD1_G[3], 9.0, 11.2);
    TextDrawColor(gKajurHUD1_G[3], 0xFFFFFFFF);

    gKajurHUD1_G[4] = TextDrawCreate(498.5, 405.5, "hud:radar_dateDrink");
    TextDrawFont(gKajurHUD1_G[4], 4);
    TextDrawTextSize(gKajurHUD1_G[4], 9.0, 11.2);
    TextDrawColor(gKajurHUD1_G[4], 0xFFFFFFFF);

    gKajurHUD1_G[5] = TextDrawCreate(498.5, 420.0, "hud:radar_light");
    TextDrawFont(gKajurHUD1_G[5], 4);
    TextDrawTextSize(gKajurHUD1_G[5], 9.0, 11.2);
    TextDrawColor(gKajurHUD1_G[5], 0xFFFFFFFF);

    gKajurHUD1_G[6] = TextDrawCreate(512.0, 395.0, "ld_spac:white");
    TextDrawFont(gKajurHUD1_G[6], 4);
    TextDrawTextSize(gKajurHUD1_G[6], KHUD1_BAR_W, 4.0);
    TextDrawColor(gKajurHUD1_G[6], 0x12261AFF);

    gKajurHUD1_G[7] = TextDrawCreate(512.0, 409.5, "ld_spac:white");
    TextDrawFont(gKajurHUD1_G[7], 4);
    TextDrawTextSize(gKajurHUD1_G[7], KHUD1_BAR_W, 4.0);
    TextDrawColor(gKajurHUD1_G[7], 0x12261AFF);

    gKajurHUD1_G[8] = TextDrawCreate(512.0, 424.0, "ld_spac:white");
    TextDrawFont(gKajurHUD1_G[8], 4);
    TextDrawTextSize(gKajurHUD1_G[8], KHUD1_BAR_W, 4.0);
    TextDrawColor(gKajurHUD1_G[8], 0x12261AFF);

    // ===================== HUD STYLE 2: RADIAL CIRCULAR (Bottom-Center, y=369..438) =====================
    for (new k = 0; k < 4; k++) {
        new Float:cx = gRadialCX[k];
        gKajurHUD2_G[k] = TextDrawCreate(cx - 13.8, 410.5 - 17.2, "LD_BEAT:chit");
        TextDrawFont(gKajurHUD2_G[k], 4);
        TextDrawTextSize(gKajurHUD2_G[k], 27.6, 34.4);
        TextDrawColor(gKajurHUD2_G[k], 0x07120BB8);

        gKajurHUD2_G[4 + k] = TextDrawCreate(cx - (KHUD2_BAR_W * 0.5), 427.5, "ld_spac:white");
        TextDrawFont(gKajurHUD2_G[4 + k], 4);
        TextDrawTextSize(gKajurHUD2_G[4 + k], KHUD2_BAR_W, 2.2);
        TextDrawColor(gKajurHUD2_G[4 + k], 0x12261AE0);
    }

    // ===================== HUD STYLE 3: MINIMALIST SPLIT PILL (Top-Right + Slim Bottom-Right) =====================
    // 0: Top-right slim identity pill (x=492..628, y=104..132)
    gKajurHUD3_G[0] = TextDrawCreate(492.0, 104.0, "ld_spac:white");
    TextDrawFont(gKajurHUD3_G[0], 4);
    TextDrawTextSize(gKajurHUD3_G[0], 136.0, 28.0);
    TextDrawColor(gKajurHUD3_G[0], 0x07120BDC);

    // 1: Top-right left emerald-cyan accent stripe
    gKajurHUD3_G[1] = TextDrawCreate(492.0, 104.0, "ld_spac:white");
    TextDrawFont(gKajurHUD3_G[1], 4);
    TextDrawTextSize(gKajurHUD3_G[1], 2.5, 28.0);
    TextDrawColor(gKajurHUD3_G[1], 0x76FF03FF);

    // 2: Bottom-right ultra-slim dock backdrop (x=492..628, y=396..438)
    gKajurHUD3_G[2] = TextDrawCreate(492.0, 396.0, "ld_spac:white");
    TextDrawFont(gKajurHUD3_G[2], 4);
    TextDrawTextSize(gKajurHUD3_G[2], 136.0, 42.0);
    TextDrawColor(gKajurHUD3_G[2], 0x07120BDC);

    // 3: Bottom-right top hairline
    gKajurHUD3_G[3] = TextDrawCreate(492.0, 396.0, "ld_spac:white");
    TextDrawFont(gKajurHUD3_G[3], 4);
    TextDrawTextSize(gKajurHUD3_G[3], 136.0, 1.5);
    TextDrawColor(gKajurHUD3_G[3], 0x76FF03FF);

    // 4..6: 3 mini capsule boxes (x=496, 540, 584, w=40, h=22, y=412..434)
    for (new c = 0; c < 3; c++) {
        new Float:bx = 496.0 + (float(c) * 44.0);
        gKajurHUD3_G[4 + c] = TextDrawCreate(bx, 412.0, "ld_spac:white");
        TextDrawFont(gKajurHUD3_G[4 + c], 4);
        TextDrawTextSize(gKajurHUD3_G[4 + c], 40.0, 22.0);
        TextDrawColor(gKajurHUD3_G[4 + c], 0x12261AE0);

        // 7..9: micro bar tracks inside each capsule
        gKajurHUD3_G[7 + c] = TextDrawCreate(bx + 2.0, 430.5, "ld_spac:white");
        TextDrawFont(gKajurHUD3_G[7 + c], 4);
        TextDrawTextSize(gKajurHUD3_G[7 + c], KHUD3_BAR_W, 2.4);
        TextDrawColor(gKajurHUD3_G[7 + c], 0x0E2B19FF);
    }

    // 10..12: 3 crisp mini icons inside each capsule
    gKajurHUD3_G[10] = TextDrawCreate(498.5, 415.0, "hud:radar_dateFood");
    TextDrawFont(gKajurHUD3_G[10], 4);
    TextDrawTextSize(gKajurHUD3_G[10], 9.0, 11.2);
    TextDrawColor(gKajurHUD3_G[10], 0xFFFFFFFF);

    gKajurHUD3_G[11] = TextDrawCreate(542.5, 415.0, "hud:radar_dateDrink");
    TextDrawFont(gKajurHUD3_G[11], 4);
    TextDrawTextSize(gKajurHUD3_G[11], 9.0, 11.2);
    TextDrawColor(gKajurHUD3_G[11], 0xFFFFFFFF);

    gKajurHUD3_G[12] = TextDrawCreate(586.5, 415.0, "hud:radar_light");
    TextDrawFont(gKajurHUD3_G[12], 4);
    TextDrawTextSize(gKajurHUD3_G[12], 9.0, 11.2);
    TextDrawColor(gKajurHUD3_G[12], 0xFFFFFFFF);

    // 13: Slim divider between location & capsules
    gKajurHUD3_G[13] = TextDrawCreate(496.0, 409.5, "ld_spac:white");
    TextDrawFont(gKajurHUD3_G[13], 4);
    TextDrawTextSize(gKajurHUD3_G[13], 128.0, 0.7);
    TextDrawColor(gKajurHUD3_G[13], 0x1E3A2999);

    // ===================== HUD STYLE 4: SIMPLE PROFILE + CASH/BANK + STATUS BARS =====================
    gKajurHUD4_GCount = 0;

    // Compact layout BELOW the GTA money counter (y=106..162) so it never covers cash HUD or toasts!
    // 1. Rounded Plum ID Badge (x=609..625, y=106..123)
    KHUD4_AddRoundedSq(609.0, 106.0, 16.0, 17.0, 6.0, 0xBE185DEE);
    KHUD4_AddRoundedSq(610.0, 107.0, 14.0, 15.0, 5.0, 0x701A45EE);

    // 2. Rounded Green-Rimmed Cash Tile (x=609..625, y=126..143)
    KHUD4_AddRoundedSq(609.0, 126.0, 16.0, 17.0, 6.0, 0x22C55ECC);
    KHUD4_AddRoundedSq(610.0, 127.0, 14.0, 15.0, 5.0, 0x0B1D13EE);
    if (gKajurHUD4_GCount < KHUD4_MAX_G) {
        new idx = gKajurHUD4_GCount++;
        gKajurHUD4_G[idx] = TextDrawCreate(610.0, 127.0, "_");
        TextDrawFont(gKajurHUD4_G[idx], 5);
        TextDrawTextSize(gKajurHUD4_G[idx], 14.0, 15.0);
        TextDrawColor(gKajurHUD4_G[idx], 0xFFFFFFFF);
        TextDrawBackgroundColor(gKajurHUD4_G[idx], 0x00000000);
        TextDrawSetPreviewModel(gKajurHUD4_G[idx], 1212);
        TextDrawSetPreviewRot(gKajurHUD4_G[idx], -18.0, 0.0, -28.0, 0.92);
    }

    // 3. Rounded Sky-Blue-Rimmed Bank Tile (x=609..625, y=146..163) + mini temple icon
    KHUD4_AddRoundedSq(609.0, 146.0, 16.0, 17.0, 6.0, 0x52FF2ECC);
    KHUD4_AddRoundedSq(610.0, 147.0, 14.0, 15.0, 5.0, 0x0B1D13EE);
    KHUD4_AddSpr(614.0, 150.0,  6.0, 1.3, "LD_SPAC:white", 0xE6FFE0FF);
    KHUD4_AddSpr(612.5, 151.4,  9.0, 1.4, "LD_SPAC:white", 0xE6FFE0FF);
    KHUD4_AddSpr(613.3, 153.3,  1.3, 4.6, "LD_SPAC:white", 0xE6FFE0FF);
    KHUD4_AddSpr(616.3, 153.3,  1.3, 4.6, "LD_SPAC:white", 0xE6FFE0FF);
    KHUD4_AddSpr(619.3, 153.3,  1.3, 4.6, "LD_SPAC:white", 0xE6FFE0FF);
    KHUD4_AddSpr(612.5, 158.2,  9.0, 1.4, "LD_SPAC:white", 0xE6FFE0FF);

    // Static compact "Cash" & "Bank" labels
    if (gKajurHUD4_GCount < KHUD4_MAX_G) {
        new idx = gKajurHUD4_GCount++;
        gKajurHUD4_G[idx] = TextDrawCreate(605.0, 126.0, "Cash");
        TextDrawFont(gKajurHUD4_G[idx], 1);
        TextDrawLetterSize(gKajurHUD4_G[idx], 0.14, 0.66);
        TextDrawAlignment(gKajurHUD4_G[idx], 3);
        TextDrawColor(gKajurHUD4_G[idx], 0x4ADE80FF);
        TextDrawSetOutline(gKajurHUD4_G[idx], 1);
        TextDrawSetShadow(gKajurHUD4_G[idx], 0);
        TextDrawSetProportional(gKajurHUD4_G[idx], 1);
    }
    if (gKajurHUD4_GCount < KHUD4_MAX_G) {
        new idx = gKajurHUD4_GCount++;
        gKajurHUD4_G[idx] = TextDrawCreate(605.0, 146.0, "Bank");
        TextDrawFont(gKajurHUD4_G[idx], 1);
        TextDrawLetterSize(gKajurHUD4_G[idx], 0.14, 0.66);
        TextDrawAlignment(gKajurHUD4_G[idx], 3);
        TextDrawColor(gKajurHUD4_G[idx], 0x52FF2EFF);
        TextDrawSetOutline(gKajurHUD4_G[idx], 1);
        TextDrawSetShadow(gKajurHUD4_G[idx], 0);
        TextDrawSetProportional(gKajurHUD4_G[idx], 1);
    }

    // 4. Simple Bottom-Right Hunger / Thirst / Stress Capsule Bar Dock (y=412..438)
    KHUD4_AddSpr(490.0, 412.0, 136.0, 26.0, "LD_SPAC:white", 0x07120BDD);
    KHUD4_AddSpr(490.0, 412.0, 136.0,  1.4, "LD_SPAC:white", 0x52FF2EBB);
    for (new c = 0; c < 3; c++) {
        new Float:bx = 494.0 + (float(c) * 44.0);
        KHUD4_AddSpr(bx, 415.5, 40.0, 20.0, "LD_SPAC:white", 0x12261AE0);
        KHUD4_AddSpr(bx + 2.0, 431.5, KHUD3_BAR_W, 2.4, "LD_SPAC:white", 0x0E2B19FF);
    }
    KHUD4_AddSpr(496.5, 417.5, 9.0, 11.2, "hud:radar_dateFood",  0xFFFFFFFF);
    KHUD4_AddSpr(540.5, 417.5, 9.0, 11.2, "hud:radar_dateDrink", 0xFFFFFFFF);
    KHUD4_AddSpr(584.5, 417.5, 9.0, 11.2, "hud:radar_light",     0xFFFFFFFF);

    // ===================== SPEEDO 1: DIGITAL GLASS CARD (x=492..628, y=268..340) =====================
    gKajurSpd1_G[0] = TextDrawCreate(492.0, 268.0, "ld_spac:white");
    TextDrawFont(gKajurSpd1_G[0], 4);
    TextDrawTextSize(gKajurSpd1_G[0], 136.0, 72.0);
    TextDrawColor(gKajurSpd1_G[0], 0x07120BE8);

    gKajurSpd1_G[1] = TextDrawCreate(492.0, 268.0, "ld_spac:white");
    TextDrawFont(gKajurSpd1_G[1], 4);
    TextDrawTextSize(gKajurSpd1_G[1], 136.0, 1.8);
    TextDrawColor(gKajurSpd1_G[1], 0x52FF2EFF);

    gKajurSpd1_G[2] = TextDrawCreate(498.0, 323.5, "ld_spac:white");
    TextDrawFont(gKajurSpd1_G[2], 4);
    TextDrawTextSize(gKajurSpd1_G[2], 124.0, 0.8);
    TextDrawColor(gKajurSpd1_G[2], 0x1E3A2999);

    gKajurSpd1_G[3] = TextDrawCreate(498.0, 298.0, "FUEL");
    TextDrawFont(gKajurSpd1_G[3], 2);
    TextDrawLetterSize(gKajurSpd1_G[3], 0.145, 0.72);
    TextDrawAlignment(gKajurSpd1_G[3], 1);
    TextDrawColor(gKajurSpd1_G[3], 0x86B896FF);
    TextDrawSetOutline(gKajurSpd1_G[3], 0);
    TextDrawSetShadow(gKajurSpd1_G[3], 0);
    TextDrawSetProportional(gKajurSpd1_G[3], 1);

    gKajurSpd1_G[4] = TextDrawCreate(498.0, 310.5, "ENG");
    TextDrawFont(gKajurSpd1_G[4], 2);
    TextDrawLetterSize(gKajurSpd1_G[4], 0.145, 0.72);
    TextDrawAlignment(gKajurSpd1_G[4], 1);
    TextDrawColor(gKajurSpd1_G[4], 0x86B896FF);
    TextDrawSetOutline(gKajurSpd1_G[4], 0);
    TextDrawSetShadow(gKajurSpd1_G[4], 0);
    TextDrawSetProportional(gKajurSpd1_G[4], 1);

    gKajurSpd1_G[5] = TextDrawCreate(523.0, 300.5, "ld_spac:white");
    TextDrawFont(gKajurSpd1_G[5], 4);
    TextDrawTextSize(gKajurSpd1_G[5], KSPD1_BAR_W, 4.0);
    TextDrawColor(gKajurSpd1_G[5], 0x12261AFF);

    gKajurSpd1_G[6] = TextDrawCreate(523.0, 313.0, "ld_spac:white");
    TextDrawFont(gKajurSpd1_G[6], 4);
    TextDrawTextSize(gKajurSpd1_G[6], KSPD1_BAR_W, 4.0);
    TextDrawColor(gKajurSpd1_G[6], 0x12261AFF);

    // ===================== SPEEDO 2: SPORT RACING CLUSTER (Bottom-Right, x=502..628, y=354..438) =====================
    gKajurSpd2_G[0] = TextDrawCreate(502.0, 354.0, "ld_spac:white");
    TextDrawFont(gKajurSpd2_G[0], 4);
    TextDrawTextSize(gKajurSpd2_G[0], 126.0, 84.0);
    TextDrawColor(gKajurSpd2_G[0], 0x090D16EA);

    // 1: Vertical sport orange/red accent bar on left
    gKajurSpd2_G[1] = TextDrawCreate(502.0, 354.0, "ld_spac:white");
    TextDrawFont(gKajurSpd2_G[1], 4);
    TextDrawTextSize(gKajurSpd2_G[1], 3.0, 84.0);
    TextDrawColor(gKajurSpd2_G[1], 0xF97316FF);

    // 2: Wide RPM / Speed bar track
    gKajurSpd2_G[2] = TextDrawCreate(510.0, 396.0, "ld_spac:white");
    TextDrawFont(gKajurSpd2_G[2], 4);
    TextDrawTextSize(gKajurSpd2_G[2], KSPD2_RPM_W, 5.0);
    TextDrawColor(gKajurSpd2_G[2], 0x12261AFF);

    // 3: Fuel mini bar track (left half)
    gKajurSpd2_G[3] = TextDrawCreate(510.0, 417.5, "ld_spac:white");
    TextDrawFont(gKajurSpd2_G[3], 4);
    TextDrawTextSize(gKajurSpd2_G[3], KSPD2_SUB_W, 3.2);
    TextDrawColor(gKajurSpd2_G[3], 0x12261AFF);

    // 4: Eng mini bar track (right half)
    gKajurSpd2_G[4] = TextDrawCreate(570.0, 417.5, "ld_spac:white");
    TextDrawFont(gKajurSpd2_G[4], 4);
    TextDrawTextSize(gKajurSpd2_G[4], KSPD2_SUB_W, 3.2);
    TextDrawColor(gKajurSpd2_G[4], 0x12261AFF);

    // 5: KM/H static label
    gKajurSpd2_G[5] = TextDrawCreate(622.0, 384.0, "KM/H");
    TextDrawFont(gKajurSpd2_G[5], 2);
    TextDrawLetterSize(gKajurSpd2_G[5], 0.145, 0.72);
    TextDrawAlignment(gKajurSpd2_G[5], 3);
    TextDrawColor(gKajurSpd2_G[5], 0xFB923CFF);
    TextDrawSetOutline(gKajurSpd2_G[5], 0);
    TextDrawSetShadow(gKajurSpd2_G[5], 0);
    TextDrawSetProportional(gKajurSpd2_G[5], 1);

    // 6: Divider above status pills
    gKajurSpd2_G[6] = TextDrawCreate(510.0, 423.5, "ld_spac:white");
    TextDrawFont(gKajurSpd2_G[6], 4);
    TextDrawTextSize(gKajurSpd2_G[6], 112.0, 0.7);
    TextDrawColor(gKajurSpd2_G[6], 0x1E3A2999);

    // 7: Gear box backdrop
    gKajurSpd2_G[7] = TextDrawCreate(510.0, 372.0, "ld_spac:white");
    TextDrawFont(gKajurSpd2_G[7], 4);
    TextDrawTextSize(gKajurSpd2_G[7], 22.0, 19.0);
    TextDrawColor(gKajurSpd2_G[7], 0xF9731633);

    // ===================== SPEEDO 3: FUTURISTIC WIDE COCKPIT BAR (Bottom-Center, x=214..426, y=394..438) =====================
    gKajurSpd3_G[0] = TextDrawCreate(214.0, 394.0, "ld_spac:white");
    TextDrawFont(gKajurSpd3_G[0], 4);
    TextDrawTextSize(gKajurSpd3_G[0], 212.0, 44.0);
    TextDrawColor(gKajurSpd3_G[0], 0x07120BE6);

    // 1: Top violet-cyan accent line
    gKajurSpd3_G[1] = TextDrawCreate(214.0, 394.0, "ld_spac:white");
    TextDrawFont(gKajurSpd3_G[1], 4);
    TextDrawTextSize(gKajurSpd3_G[1], 212.0, 1.8);
    TextDrawColor(gKajurSpd3_G[1], 0xA855F7FF);

    // 2: Vertical divider 1 (between KMH and middle)
    gKajurSpd3_G[2] = TextDrawCreate(274.0, 400.0, "ld_spac:white");
    TextDrawFont(gKajurSpd3_G[2], 4);
    TextDrawTextSize(gKajurSpd3_G[2], 0.8, 32.0);
    TextDrawColor(gKajurSpd3_G[2], 0x1E3A2999);

    // 3: Vertical divider 2 (between middle and Fuel/Eng)
    gKajurSpd3_G[3] = TextDrawCreate(370.0, 400.0, "ld_spac:white");
    TextDrawFont(gKajurSpd3_G[3], 4);
    TextDrawTextSize(gKajurSpd3_G[3], 0.8, 32.0);
    TextDrawColor(gKajurSpd3_G[3], 0x1E3A2999);

    // 4: Static KM/H tag
    gKajurSpd3_G[4] = TextDrawCreate(244.0, 424.5, "KM/H");
    TextDrawFont(gKajurSpd3_G[4], 2);
    TextDrawLetterSize(gKajurSpd3_G[4], 0.145, 0.70);
    TextDrawAlignment(gKajurSpd3_G[4], 2);
    TextDrawColor(gKajurSpd3_G[4], 0xC084FCFF);
    TextDrawSetOutline(gKajurSpd3_G[4], 0);
    TextDrawSetShadow(gKajurSpd3_G[4], 0);
    TextDrawSetProportional(gKajurSpd3_G[4], 1);

    // 5: Center Speed Bar track
    gKajurSpd3_G[5] = TextDrawCreate(281.0, 414.5, "ld_spac:white");
    TextDrawFont(gKajurSpd3_G[5], 4);
    TextDrawTextSize(gKajurSpd3_G[5], KSPD3_RPM_W, 4.5);
    TextDrawColor(gKajurSpd3_G[5], 0x12261AFF);

    // 6: Right Fuel bar track
    gKajurSpd3_G[6] = TextDrawCreate(377.0, 412.5, "ld_spac:white");
    TextDrawFont(gKajurSpd3_G[6], 4);
    TextDrawTextSize(gKajurSpd3_G[6], KSPD3_SUB_W, 3.2);
    TextDrawColor(gKajurSpd3_G[6], 0x12261AFF);

    // 7: Right Eng bar track
    gKajurSpd3_G[7] = TextDrawCreate(377.0, 429.0, "ld_spac:white");
    TextDrawFont(gKajurSpd3_G[7], 4);
    TextDrawTextSize(gKajurSpd3_G[7], KSPD3_SUB_W, 3.2);
    TextDrawColor(gKajurSpd3_G[7], 0x12261AFF);

    gKajurHUD_GlobalCreated = true;
    return 1;
}

// ========================= PLAYER TEXTDRAW LIFECYCLE =========================

static KajurHUD1_CreatePlayer(playerid)
{
    if (gKajurHUD1_Created[playerid]) return 1;

    // 0: ID & Level (Left top)
    gKajurHUD1_P[playerid][0] = CreatePlayerTextDraw(playerid, 498.0, 350.0, "ID 0 - LV 1");
    PlayerTextDrawFont(playerid, gKajurHUD1_P[playerid][0], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD1_P[playerid][0], 0.145, 0.74);
    PlayerTextDrawAlignment(playerid, gKajurHUD1_P[playerid][0], 1);
    PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][0], 0xDCFCE7FF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD1_P[playerid][0], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD1_P[playerid][0], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD1_P[playerid][0], 1);

    // 1: Role / Job / Faction Badge (Right top)
    gKajurHUD1_P[playerid][1] = CreatePlayerTextDraw(playerid, 622.0, 350.0, "FREELANCE");
    PlayerTextDrawFont(playerid, gKajurHUD1_P[playerid][1], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD1_P[playerid][1], 0.145, 0.74);
    PlayerTextDrawAlignment(playerid, gKajurHUD1_P[playerid][1], 3);
    PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][1], 0x52FF2EFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD1_P[playerid][1], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD1_P[playerid][1], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD1_P[playerid][1], 1);

    // 2: Location (Left row 2)
    gKajurHUD1_P[playerid][2] = CreatePlayerTextDraw(playerid, 498.0, 360.5, "Los Santos");
    PlayerTextDrawFont(playerid, gKajurHUD1_P[playerid][2], 1);
    PlayerTextDrawLetterSize(playerid, gKajurHUD1_P[playerid][2], 0.175, 0.84);
    PlayerTextDrawAlignment(playerid, gKajurHUD1_P[playerid][2], 1);
    PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][2], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD1_P[playerid][2], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD1_P[playerid][2], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD1_P[playerid][2], 1);

    // 3: Clock HH:MM (Right row 2)
    gKajurHUD1_P[playerid][3] = CreatePlayerTextDraw(playerid, 622.0, 360.5, "12:00");
    PlayerTextDrawFont(playerid, gKajurHUD1_P[playerid][3], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD1_P[playerid][3], 0.165, 0.82);
    PlayerTextDrawAlignment(playerid, gKajurHUD1_P[playerid][3], 3);
    PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][3], 0x52FF2EFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD1_P[playerid][3], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD1_P[playerid][3], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD1_P[playerid][3], 1);

    // 4: Cash Money (Left row 3)
    gKajurHUD1_P[playerid][4] = CreatePlayerTextDraw(playerid, 498.0, 372.0, "$0");
    PlayerTextDrawFont(playerid, gKajurHUD1_P[playerid][4], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD1_P[playerid][4], 0.145, 0.74);
    PlayerTextDrawAlignment(playerid, gKajurHUD1_P[playerid][4], 1);
    PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][4], 0x4ADE80FF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD1_P[playerid][4], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD1_P[playerid][4], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD1_P[playerid][4], 1);

    // 5: Bank Money (Right row 3)
    gKajurHUD1_P[playerid][5] = CreatePlayerTextDraw(playerid, 622.0, 372.0, "BNK $0");
    PlayerTextDrawFont(playerid, gKajurHUD1_P[playerid][5], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD1_P[playerid][5], 0.140, 0.72);
    PlayerTextDrawAlignment(playerid, gKajurHUD1_P[playerid][5], 3);
    PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][5], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD1_P[playerid][5], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD1_P[playerid][5], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD1_P[playerid][5], 1);

    // 6,7,8: Dynamic Food / Drink / Stress bars
    new Float:barY[3] = { 395.0, 409.5, 424.0 };
    new barCol[3] = { 0x22C55EFF, 0x52FF2EFF, 0x76FF03FF };
    for (new b = 0; b < 3; b++) {
        gKajurHUD1_P[playerid][6 + b] = CreatePlayerTextDraw(playerid, 512.0, barY[b], "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurHUD1_P[playerid][6 + b], 4);
        PlayerTextDrawTextSize(playerid, gKajurHUD1_P[playerid][6 + b], KHUD1_BAR_W, 4.0);
        PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][6 + b], barCol[b]);
    }

    // 9,10,11: Food / Drink / Stress %
    new Float:pctY[3] = { 392.2, 406.7, 421.2 };
    for (new p = 0; p < 3; p++) {
        gKajurHUD1_P[playerid][9 + p] = CreatePlayerTextDraw(playerid, 622.0, pctY[p], "100%");
        PlayerTextDrawFont(playerid, gKajurHUD1_P[playerid][9 + p], 2);
        PlayerTextDrawLetterSize(playerid, gKajurHUD1_P[playerid][9 + p], 0.140, 0.72);
        PlayerTextDrawAlignment(playerid, gKajurHUD1_P[playerid][9 + p], 3);
        PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][9 + p], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gKajurHUD1_P[playerid][9 + p], 0);
        PlayerTextDrawSetShadow(playerid, gKajurHUD1_P[playerid][9 + p], 0);
        PlayerTextDrawSetProportional(playerid, gKajurHUD1_P[playerid][9 + p], 1);
    }

    gKajurHUD1_Created[playerid] = true;
    return 1;
}

static KajurHUD1_DestroyPlayer(playerid)
{
    if (!gKajurHUD1_Created[playerid]) return 0;
    for (new i = 0; i < 12; i++) PlayerTextDrawDestroy(playerid, gKajurHUD1_P[playerid][i]);
    gKajurHUD1_Created[playerid] = false;
    return 1;
}

static KajurHUD2_CreatePlayer(playerid)
{
    if (gKajurHUD2_Created[playerid]) return 1;

    for (new k = 0; k < 4; k++) {
        new Float:cx = gRadialCX[k];

        gKajurHUD2_Ring[playerid][k] = CreatePlayerTextDraw(playerid, cx - 12.6, 410.5 - 15.8, "LD_BEAT:chit");
        PlayerTextDrawFont(playerid, gKajurHUD2_Ring[playerid][k], 4);
        PlayerTextDrawTextSize(playerid, gKajurHUD2_Ring[playerid][k], 25.2, 31.6);
        PlayerTextDrawColor(playerid, gKajurHUD2_Ring[playerid][k], 0x22C55EFF);

        gKajurHUD2_Inner[playerid][k] = CreatePlayerTextDraw(playerid, cx - 10.6, 410.5 - 13.3, "LD_BEAT:chit");
        PlayerTextDrawFont(playerid, gKajurHUD2_Inner[playerid][k], 4);
        PlayerTextDrawTextSize(playerid, gKajurHUD2_Inner[playerid][k], 21.2, 26.6);
        PlayerTextDrawColor(playerid, gKajurHUD2_Inner[playerid][k], 0x07120BF4);

        gKajurHUD2_Icon[playerid][k] = CreatePlayerTextDraw(playerid, cx - 4.4, 401.2, gRadialIcons[k]);
        PlayerTextDrawFont(playerid, gKajurHUD2_Icon[playerid][k], 4);
        PlayerTextDrawTextSize(playerid, gKajurHUD2_Icon[playerid][k], 8.8, 10.8);
        PlayerTextDrawColor(playerid, gKajurHUD2_Icon[playerid][k], 0xFFFFFFFF);

        gKajurHUD2_Bar[playerid][k] = CreatePlayerTextDraw(playerid, cx - (KHUD2_BAR_W * 0.5), 427.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurHUD2_Bar[playerid][k], 4);
        PlayerTextDrawTextSize(playerid, gKajurHUD2_Bar[playerid][k], KHUD2_BAR_W, 2.2);
        PlayerTextDrawColor(playerid, gKajurHUD2_Bar[playerid][k], 0x22C55EFF);

        gKajurHUD2_Pct[playerid][k] = CreatePlayerTextDraw(playerid, cx, 412.2, "100%");
        PlayerTextDrawFont(playerid, gKajurHUD2_Pct[playerid][k], 2);
        PlayerTextDrawLetterSize(playerid, gKajurHUD2_Pct[playerid][k], 0.135, 0.70);
        PlayerTextDrawAlignment(playerid, gKajurHUD2_Pct[playerid][k], 2);
        PlayerTextDrawColor(playerid, gKajurHUD2_Pct[playerid][k], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurHUD2_Pct[playerid][k], 0);
        PlayerTextDrawSetShadow(playerid, gKajurHUD2_Pct[playerid][k], 0);
        PlayerTextDrawSetProportional(playerid, gKajurHUD2_Pct[playerid][k], 1);

        gKajurHUD2_LastCol[playerid][k] = 0;
    }

    // Floating slim Player Identity Line above circles
    gKajurHUD2_Info[playerid] = CreatePlayerTextDraw(playerid, 320.0, 369.5, "ID 0 - LV 1 - FREELANCE - $0");
    PlayerTextDrawFont(playerid, gKajurHUD2_Info[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD2_Info[playerid], 0.145, 0.74);
    PlayerTextDrawAlignment(playerid, gKajurHUD2_Info[playerid], 2);
    PlayerTextDrawColor(playerid, gKajurHUD2_Info[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD2_Info[playerid], 1);
    PlayerTextDrawSetShadow(playerid, gKajurHUD2_Info[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD2_Info[playerid], 1);

    // Floating Location & Clock line
    gKajurHUD2_Loc[playerid] = CreatePlayerTextDraw(playerid, 320.0, 380.0, "Los Santos - 12:00");
    PlayerTextDrawFont(playerid, gKajurHUD2_Loc[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKajurHUD2_Loc[playerid], 0.155, 0.76);
    PlayerTextDrawAlignment(playerid, gKajurHUD2_Loc[playerid], 2);
    PlayerTextDrawColor(playerid, gKajurHUD2_Loc[playerid], 0xDCFCE7EE);
    PlayerTextDrawSetOutline(playerid, gKajurHUD2_Loc[playerid], 1);
    PlayerTextDrawSetShadow(playerid, gKajurHUD2_Loc[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD2_Loc[playerid], 1);

    gKajurHUD2_Created[playerid] = true;
    return 1;
}

static KajurHUD2_DestroyPlayer(playerid)
{
    if (!gKajurHUD2_Created[playerid]) return 0;
    for (new k = 0; k < 4; k++) {
        PlayerTextDrawDestroy(playerid, gKajurHUD2_Ring[playerid][k]);
        PlayerTextDrawDestroy(playerid, gKajurHUD2_Inner[playerid][k]);
        PlayerTextDrawDestroy(playerid, gKajurHUD2_Icon[playerid][k]);
        PlayerTextDrawDestroy(playerid, gKajurHUD2_Bar[playerid][k]);
        PlayerTextDrawDestroy(playerid, gKajurHUD2_Pct[playerid][k]);
    }
    PlayerTextDrawDestroy(playerid, gKajurHUD2_Info[playerid]);
    PlayerTextDrawDestroy(playerid, gKajurHUD2_Loc[playerid]);
    gKajurHUD2_Created[playerid] = false;
    return 1;
}

static KajurHUD3_CreatePlayer(playerid)
{
    if (gKajurHUD3_Created[playerid]) return 1;

    // 0: Top-right ID & LV
    gKajurHUD3_P[playerid][0] = CreatePlayerTextDraw(playerid, 499.0, 107.0, "ID 0 - LV 1");
    PlayerTextDrawFont(playerid, gKajurHUD3_P[playerid][0], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD3_P[playerid][0], 0.145, 0.74);
    PlayerTextDrawAlignment(playerid, gKajurHUD3_P[playerid][0], 1);
    PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][0], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD3_P[playerid][0], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD3_P[playerid][0], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD3_P[playerid][0], 1);

    // 1: Top-right Role Badge
    gKajurHUD3_P[playerid][1] = CreatePlayerTextDraw(playerid, 623.0, 107.0, "FREELANCE");
    PlayerTextDrawFont(playerid, gKajurHUD3_P[playerid][1], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD3_P[playerid][1], 0.145, 0.74);
    PlayerTextDrawAlignment(playerid, gKajurHUD3_P[playerid][1], 3);
    PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][1], 0x52FF2EFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD3_P[playerid][1], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD3_P[playerid][1], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD3_P[playerid][1], 1);

    // 2: Top-right Cash
    gKajurHUD3_P[playerid][2] = CreatePlayerTextDraw(playerid, 499.0, 118.5, "$0");
    PlayerTextDrawFont(playerid, gKajurHUD3_P[playerid][2], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD3_P[playerid][2], 0.145, 0.74);
    PlayerTextDrawAlignment(playerid, gKajurHUD3_P[playerid][2], 1);
    PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][2], 0x4ADE80FF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD3_P[playerid][2], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD3_P[playerid][2], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD3_P[playerid][2], 1);

    // 3: Top-right Bank
    gKajurHUD3_P[playerid][3] = CreatePlayerTextDraw(playerid, 623.0, 118.5, "BNK $0");
    PlayerTextDrawFont(playerid, gKajurHUD3_P[playerid][3], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD3_P[playerid][3], 0.140, 0.72);
    PlayerTextDrawAlignment(playerid, gKajurHUD3_P[playerid][3], 3);
    PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][3], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD3_P[playerid][3], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD3_P[playerid][3], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD3_P[playerid][3], 1);

    // 4: Bottom-right Location
    gKajurHUD3_P[playerid][4] = CreatePlayerTextDraw(playerid, 497.0, 399.0, "Los Santos");
    PlayerTextDrawFont(playerid, gKajurHUD3_P[playerid][4], 1);
    PlayerTextDrawLetterSize(playerid, gKajurHUD3_P[playerid][4], 0.160, 0.78);
    PlayerTextDrawAlignment(playerid, gKajurHUD3_P[playerid][4], 1);
    PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][4], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD3_P[playerid][4], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD3_P[playerid][4], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD3_P[playerid][4], 1);

    // 5: Bottom-right Clock
    gKajurHUD3_P[playerid][5] = CreatePlayerTextDraw(playerid, 623.0, 399.0, "12:00");
    PlayerTextDrawFont(playerid, gKajurHUD3_P[playerid][5], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD3_P[playerid][5], 0.150, 0.76);
    PlayerTextDrawAlignment(playerid, gKajurHUD3_P[playerid][5], 3);
    PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][5], 0x76FF03FF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD3_P[playerid][5], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD3_P[playerid][5], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD3_P[playerid][5], 1);

    // 6..8: 3 mini capsule bars (Food, Drink, Stress)
    // 9..11: 3 mini capsule percentages
    new barCols[3] = { 0x22C55EFF, 0x52FF2EFF, 0x76FF03FF };
    for (new c = 0; c < 3; c++) {
        new Float:bx = 496.0 + (float(c) * 44.0);
        gKajurHUD3_P[playerid][6 + c] = CreatePlayerTextDraw(playerid, bx + 2.0, 430.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurHUD3_P[playerid][6 + c], 4);
        PlayerTextDrawTextSize(playerid, gKajurHUD3_P[playerid][6 + c], KHUD3_BAR_W, 2.4);
        PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][6 + c], barCols[c]);

        gKajurHUD3_P[playerid][9 + c] = CreatePlayerTextDraw(playerid, bx + 37.5, 417.0, "100%");
        PlayerTextDrawFont(playerid, gKajurHUD3_P[playerid][9 + c], 2);
        PlayerTextDrawLetterSize(playerid, gKajurHUD3_P[playerid][9 + c], 0.138, 0.72);
        PlayerTextDrawAlignment(playerid, gKajurHUD3_P[playerid][9 + c], 3);
        PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][9 + c], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurHUD3_P[playerid][9 + c], 0);
        PlayerTextDrawSetShadow(playerid, gKajurHUD3_P[playerid][9 + c], 0);
        PlayerTextDrawSetProportional(playerid, gKajurHUD3_P[playerid][9 + c], 1);
    }

    gKajurHUD3_Created[playerid] = true;
    return 1;
}

static KajurHUD3_DestroyPlayer(playerid)
{
    if (!gKajurHUD3_Created[playerid]) return 0;
    for (new i = 0; i < 12; i++) PlayerTextDrawDestroy(playerid, gKajurHUD3_P[playerid][i]);
    gKajurHUD3_Created[playerid] = false;
    return 1;
}

static KajurHUD4_CreatePlayer(playerid)
{
    if (gKajurHUD4_Created[playerid]) return 1;

    // 0: Role Title (compact, right-aligned next to ID Badge)
    gKajurHUD4_P[playerid][0] = CreatePlayerTextDraw(playerid, 605.0, 110.0, "WARGA - FREELANCER");
    PlayerTextDrawFont(playerid, gKajurHUD4_P[playerid][0], 2);
    PlayerTextDrawLetterSize(playerid, gKajurHUD4_P[playerid][0], 0.135, 0.68);
    PlayerTextDrawAlignment(playerid, gKajurHUD4_P[playerid][0], 3);
    PlayerTextDrawColor(playerid, gKajurHUD4_P[playerid][0], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD4_P[playerid][0], 1);
    PlayerTextDrawSetShadow(playerid, gKajurHUD4_P[playerid][0], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD4_P[playerid][0], 1);

    // 1: Player ID inside Plum Badge (font 1 so digits stay crisp, never a box glyph)
    gKajurHUD4_P[playerid][1] = CreatePlayerTextDraw(playerid, 617.0, 109.5, "0");
    PlayerTextDrawFont(playerid, gKajurHUD4_P[playerid][1], 1);
    PlayerTextDrawLetterSize(playerid, gKajurHUD4_P[playerid][1], 0.16, 0.80);
    PlayerTextDrawAlignment(playerid, gKajurHUD4_P[playerid][1], 2);
    PlayerTextDrawColor(playerid, gKajurHUD4_P[playerid][1], 0xFFFFFFFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD4_P[playerid][1], 0);
    PlayerTextDrawSetShadow(playerid, gKajurHUD4_P[playerid][1], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD4_P[playerid][1], 1);

    // 2: Cash Amount
    gKajurHUD4_P[playerid][2] = CreatePlayerTextDraw(playerid, 605.0, 133.5, "$0");
    PlayerTextDrawFont(playerid, gKajurHUD4_P[playerid][2], 1);
    PlayerTextDrawLetterSize(playerid, gKajurHUD4_P[playerid][2], 0.15, 0.72);
    PlayerTextDrawAlignment(playerid, gKajurHUD4_P[playerid][2], 3);
    PlayerTextDrawColor(playerid, gKajurHUD4_P[playerid][2], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD4_P[playerid][2], 1);
    PlayerTextDrawSetShadow(playerid, gKajurHUD4_P[playerid][2], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD4_P[playerid][2], 1);

    // 3: Bank Amount
    gKajurHUD4_P[playerid][3] = CreatePlayerTextDraw(playerid, 605.0, 153.5, "$0");
    PlayerTextDrawFont(playerid, gKajurHUD4_P[playerid][3], 1);
    PlayerTextDrawLetterSize(playerid, gKajurHUD4_P[playerid][3], 0.15, 0.72);
    PlayerTextDrawAlignment(playerid, gKajurHUD4_P[playerid][3], 3);
    PlayerTextDrawColor(playerid, gKajurHUD4_P[playerid][3], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKajurHUD4_P[playerid][3], 1);
    PlayerTextDrawSetShadow(playerid, gKajurHUD4_P[playerid][3], 0);
    PlayerTextDrawSetProportional(playerid, gKajurHUD4_P[playerid][3], 1);

    // 4..6: Dynamic Food / Drink / Stress bars
    // 7..9: Dynamic Food / Drink / Stress percentages
    new barCols[3] = { 0x22C55EFF, 0x52FF2EFF, 0x76FF03FF };
    for (new c = 0; c < 3; c++) {
        new Float:bx = 494.0 + (float(c) * 44.0);
        gKajurHUD4_P[playerid][4 + c] = CreatePlayerTextDraw(playerid, bx + 2.0, 431.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurHUD4_P[playerid][4 + c], 4);
        PlayerTextDrawTextSize(playerid, gKajurHUD4_P[playerid][4 + c], KHUD3_BAR_W, 2.4);
        PlayerTextDrawColor(playerid, gKajurHUD4_P[playerid][4 + c], barCols[c]);

        gKajurHUD4_P[playerid][7 + c] = CreatePlayerTextDraw(playerid, bx + 37.5, 419.0, "100%");
        PlayerTextDrawFont(playerid, gKajurHUD4_P[playerid][7 + c], 2);
        PlayerTextDrawLetterSize(playerid, gKajurHUD4_P[playerid][7 + c], 0.138, 0.72);
        PlayerTextDrawAlignment(playerid, gKajurHUD4_P[playerid][7 + c], 3);
        PlayerTextDrawColor(playerid, gKajurHUD4_P[playerid][7 + c], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurHUD4_P[playerid][7 + c], 0);
        PlayerTextDrawSetShadow(playerid, gKajurHUD4_P[playerid][7 + c], 0);
        PlayerTextDrawSetProportional(playerid, gKajurHUD4_P[playerid][7 + c], 1);
    }

    gKajurHUD4_Created[playerid] = true;
    return 1;
}

static KajurHUD4_DestroyPlayer(playerid)
{
    if (!gKajurHUD4_Created[playerid]) return 0;
    for (new i = 0; i < 10; i++) PlayerTextDrawDestroy(playerid, gKajurHUD4_P[playerid][i]);
    gKajurHUD4_Created[playerid] = false;
    return 1;
}

// --- Matching Speedometer Player Creation (3 distinct designs!) ---

static KajurSpeed_DestroyPlayer(playerid)
{
    if (gKajurSpd_CreatedStyle[playerid] == 0) return 0;
    for (new i = 0; i < 10; i++) {
        if (gKajurSpd_P[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKajurSpd_P[playerid][i]);
            gKajurSpd_P[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKajurSpd_CreatedStyle[playerid] = 0;
    return 1;
}

static KajurSpeed_CreatePlayer(playerid, style)
{
    if (gKajurSpd_CreatedStyle[playerid] == style) return 1;
    if (gKajurSpd_CreatedStyle[playerid] != 0) KajurSpeed_DestroyPlayer(playerid);

    for (new i = 0; i < 10; i++) gKajurSpd_P[playerid][i] = PlayerText:INVALID_TEXT_DRAW;

    if (style == KHUD_STYLE_CARD) {
        // SPEEDO 1: Digital Glass Card
        gKajurSpd_P[playerid][0] = CreatePlayerTextDraw(playerid, 498.0, 273.0, "Infernus");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][0], 1);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][0], 0.18, 0.86);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][0], 1);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][0], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][0], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][0], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][0], 1);

        gKajurSpd_P[playerid][1] = CreatePlayerTextDraw(playerid, 622.0, 270.0, "0");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][1], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][1], 0.36, 1.48);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][1], 3);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][1], 0x52FF2EFF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][1], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][1], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][1], 1);

        gKajurSpd_P[playerid][2] = CreatePlayerTextDraw(playerid, 622.0, 286.0, "KM/H");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][2], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][2], 0.135, 0.68);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][2], 3);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][2], 0x86B896FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][2], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][2], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][2], 1);

        gKajurSpd_P[playerid][3] = CreatePlayerTextDraw(playerid, 523.0, 300.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][3], 4);
        PlayerTextDrawTextSize(playerid, gKajurSpd_P[playerid][3], KSPD1_BAR_W, 4.0);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][3], 0xF59E0BFF);

        gKajurSpd_P[playerid][4] = CreatePlayerTextDraw(playerid, 523.0, 313.0, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][4], 4);
        PlayerTextDrawTextSize(playerid, gKajurSpd_P[playerid][4], KSPD1_BAR_W, 4.0);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][4], 0x22C55EFF);

        gKajurSpd_P[playerid][5] = CreatePlayerTextDraw(playerid, 622.0, 297.8, "100%");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][5], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][5], 0.135, 0.68);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][5], 3);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][5], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][5], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][5], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][5], 1);

        gKajurSpd_P[playerid][6] = CreatePlayerTextDraw(playerid, 622.0, 310.3, "100%");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][6], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][6], 0.135, 0.68);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][6], 3);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][6], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][6], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][6], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][6], 1);

        gKajurSpd_P[playerid][7] = CreatePlayerTextDraw(playerid, 560.0, 326.8, "~g~ENG  ~y~LGT  ~g~OPN  ~g~BLT");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][7], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][7], 0.155, 0.76);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][7], 2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][7], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][7], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][7], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][7], 1);
    }
    else if (style == KHUD_STYLE_RADIAL) {
        // SPEEDO 2: Sport Racing Telemetry Cluster (Bottom-Right)
        // 0: Vehicle Name
        gKajurSpd_P[playerid][0] = CreatePlayerTextDraw(playerid, 510.0, 358.5, "Infernus");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][0], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][0], 0.160, 0.78);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][0], 1);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][0], 0xDCFCE7FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][0], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][0], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][0], 1);

        // 1: Gear indicator inside orange box (N / D1..D5)
        gKajurSpd_P[playerid][1] = CreatePlayerTextDraw(playerid, 521.0, 375.5, "N");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][1], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][1], 0.24, 1.12);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][1], 2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][1], 0xFB923CFF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][1], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][1], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][1], 1);

        // 2: Huge Italic Racing Speed Number (Font 3!)
        gKajurSpd_P[playerid][2] = CreatePlayerTextDraw(playerid, 598.0, 366.0, "000");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][2], 3);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][2], 0.44, 1.75);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][2], 3);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][2], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][2], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][2], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][2], 1);

        // 3: Live RPM / Speed Neon Bar
        gKajurSpd_P[playerid][3] = CreatePlayerTextDraw(playerid, 510.0, 396.0, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][3], 4);
        PlayerTextDrawTextSize(playerid, gKajurSpd_P[playerid][3], 2.0, 5.0);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][3], 0xF97316FF);

        // 4: Fuel Label + %
        gKajurSpd_P[playerid][4] = CreatePlayerTextDraw(playerid, 510.0, 406.0, "FUEL 100%");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][4], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][4], 0.132, 0.66);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][4], 1);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][4], 0xFACC15FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][4], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][4], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][4], 1);

        // 5: Eng Label + %
        gKajurSpd_P[playerid][5] = CreatePlayerTextDraw(playerid, 570.0, 406.0, "ENG 100%");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][5], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][5], 0.132, 0.66);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][5], 1);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][5], 0x4ADE80FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][5], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][5], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][5], 1);

        // 6: Fuel fill
        gKajurSpd_P[playerid][6] = CreatePlayerTextDraw(playerid, 510.0, 417.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][6], 4);
        PlayerTextDrawTextSize(playerid, gKajurSpd_P[playerid][6], KSPD2_SUB_W, 3.2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][6], 0xF59E0BFF);

        // 7: Eng fill
        gKajurSpd_P[playerid][7] = CreatePlayerTextDraw(playerid, 570.0, 417.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][7], 4);
        PlayerTextDrawTextSize(playerid, gKajurSpd_P[playerid][7], KSPD2_SUB_W, 3.2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][7], 0x22C55EFF);

        // 8: Status Pills
        gKajurSpd_P[playerid][8] = CreatePlayerTextDraw(playerid, 566.0, 426.5, "~g~ENG  ~y~LGT  ~g~OPN  ~g~BLT");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][8], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][8], 0.148, 0.74);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][8], 2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][8], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][8], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][8], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][8], 1);
    }
    else {
        // SPEEDO 3: Futuristic Wide Horizontal Cockpit Bar (Bottom-Center)
        // 0: Large Speed Value (Left box)
        gKajurSpd_P[playerid][0] = CreatePlayerTextDraw(playerid, 244.0, 400.5, "0");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][0], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][0], 0.42, 1.72);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][0], 2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][0], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][0], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][0], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][0], 1);

        // 1: Vehicle Name (Center top)
        gKajurSpd_P[playerid][1] = CreatePlayerTextDraw(playerid, 322.0, 400.0, "Infernus");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][1], 1);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][1], 0.165, 0.80);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][1], 2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][1], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][1], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][1], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][1], 1);

        // 2: Center Speed Bar fill
        gKajurSpd_P[playerid][2] = CreatePlayerTextDraw(playerid, 281.0, 414.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][2], 4);
        PlayerTextDrawTextSize(playerid, gKajurSpd_P[playerid][2], 2.0, 4.5);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][2], 0xA855F7FF);

        // 3: Center status pills
        gKajurSpd_P[playerid][3] = CreatePlayerTextDraw(playerid, 322.0, 423.5, "~g~ENG ~y~LGT ~g~OPN ~g~BLT");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][3], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][3], 0.132, 0.68);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][3], 2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][3], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][3], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][3], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][3], 1);

        // 4: Right Fuel text
        gKajurSpd_P[playerid][4] = CreatePlayerTextDraw(playerid, 377.0, 401.5, "F 100%");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][4], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][4], 0.130, 0.66);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][4], 1);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][4], 0xFACC15FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][4], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][4], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][4], 1);

        // 5: Right Fuel bar fill
        gKajurSpd_P[playerid][5] = CreatePlayerTextDraw(playerid, 377.0, 412.5, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][5], 4);
        PlayerTextDrawTextSize(playerid, gKajurSpd_P[playerid][5], KSPD3_SUB_W, 3.2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][5], 0xF59E0BFF);

        // 6: Right Eng text
        gKajurSpd_P[playerid][6] = CreatePlayerTextDraw(playerid, 377.0, 418.0, "E 100%");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][6], 2);
        PlayerTextDrawLetterSize(playerid, gKajurSpd_P[playerid][6], 0.130, 0.66);
        PlayerTextDrawAlignment(playerid, gKajurSpd_P[playerid][6], 1);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][6], 0x4ADE80FF);
        PlayerTextDrawSetOutline(playerid, gKajurSpd_P[playerid][6], 0);
        PlayerTextDrawSetShadow(playerid, gKajurSpd_P[playerid][6], 0);
        PlayerTextDrawSetProportional(playerid, gKajurSpd_P[playerid][6], 1);

        // 7: Right Eng bar fill
        gKajurSpd_P[playerid][7] = CreatePlayerTextDraw(playerid, 377.0, 429.0, "ld_spac:white");
        PlayerTextDrawFont(playerid, gKajurSpd_P[playerid][7], 4);
        PlayerTextDrawTextSize(playerid, gKajurSpd_P[playerid][7], KSPD3_SUB_W, 3.2);
        PlayerTextDrawColor(playerid, gKajurSpd_P[playerid][7], 0x22C55EFF);
    }

    gKajurSpd_CreatedStyle[playerid] = style;
    return 1;
}

// ========================= SHOW / HIDE HELPERS =========================

static KajurHUD_HideLegacy(playerid)
{
    TextDrawHideForPlayer(playerid, gServerTextdraws[2]);
    TextDrawHideForPlayer(playerid, gServerTextdraws[3]);
    TogglePlayerGUI(playerid, false);
    if (PlayerData[playerid][hungry] != INVALID_PLAYER_BAR_ID)
        HidePlayerProgressBar(playerid, PlayerData[playerid][hungry]);
    if (PlayerData[playerid][energy] != INVALID_PLAYER_BAR_ID)
        HidePlayerProgressBar(playerid, PlayerData[playerid][energy]);
    if (PlayerTextdraws[playerid][textdraw_map] != PlayerText:INVALID_TEXT_DRAW)
        PlayerTextDrawHide(playerid, PlayerTextdraws[playerid][textdraw_map]);
    if (PlayerTextdraws[playerid][textdraw_timegui][0] != PlayerText:INVALID_TEXT_DRAW)
        PlayerTextDrawHide(playerid, PlayerTextdraws[playerid][textdraw_timegui][0]);
    if (PlayerTextdraws[playerid][textdraw_timegui][1] != PlayerText:INVALID_TEXT_DRAW)
        PlayerTextDrawHide(playerid, PlayerTextdraws[playerid][textdraw_timegui][1]);
    return 1;
}

static KajurSpeed_HideLegacy(playerid)
{
    ToggleSpeedometer(playerid, false);
    if (PlayerData[playerid][fuelbar] != INVALID_PLAYER_BAR_ID)
        HidePlayerProgressBar(playerid, PlayerData[playerid][fuelbar]);
    return 1;
}

static KajurWM_Show(playerid)
{
    if (gKajurWM_Shown[playerid]) return 1;
    if (!gKajurHUD_GlobalCreated) KajurHUD_CreateGlobal();
    for (new i = 0; i < sizeof(gKajurWM); i++) TextDrawShowForPlayer(playerid, gKajurWM[i]);
    gKajurWM_Shown[playerid] = true;
    return 1;
}

static KajurWM_Hide(playerid)
{
    if (!gKajurWM_Shown[playerid]) return 0;
    for (new i = 0; i < sizeof(gKajurWM); i++) TextDrawHideForPlayer(playerid, gKajurWM[i]);
    gKajurWM_Shown[playerid] = false;
    return 1;
}

stock KajurHUD_Hide(playerid)
{
    KajurWM_Hide(playerid);

    if (gKajurHUD_ActiveStyle[playerid] == KHUD_STYLE_CARD) {
        for (new i = 0; i < sizeof(gKajurHUD1_G); i++) TextDrawHideForPlayer(playerid, gKajurHUD1_G[i]);
        if (gKajurHUD1_Created[playerid]) {
            for (new i = 0; i < 12; i++) PlayerTextDrawHide(playerid, gKajurHUD1_P[playerid][i]);
        }
    } else if (gKajurHUD_ActiveStyle[playerid] == KHUD_STYLE_RADIAL) {
        for (new i = 0; i < sizeof(gKajurHUD2_G); i++) TextDrawHideForPlayer(playerid, gKajurHUD2_G[i]);
        if (gKajurHUD2_Created[playerid]) {
            for (new k = 0; k < 4; k++) {
                PlayerTextDrawHide(playerid, gKajurHUD2_Ring[playerid][k]);
                PlayerTextDrawHide(playerid, gKajurHUD2_Inner[playerid][k]);
                PlayerTextDrawHide(playerid, gKajurHUD2_Icon[playerid][k]);
                PlayerTextDrawHide(playerid, gKajurHUD2_Bar[playerid][k]);
                PlayerTextDrawHide(playerid, gKajurHUD2_Pct[playerid][k]);
            }
            PlayerTextDrawHide(playerid, gKajurHUD2_Info[playerid]);
            PlayerTextDrawHide(playerid, gKajurHUD2_Loc[playerid]);
        }
    } else if (gKajurHUD_ActiveStyle[playerid] == KHUD_STYLE_MINIMAL) {
        for (new i = 0; i < sizeof(gKajurHUD3_G); i++) TextDrawHideForPlayer(playerid, gKajurHUD3_G[i]);
        if (gKajurHUD3_Created[playerid]) {
            for (new i = 0; i < 12; i++) PlayerTextDrawHide(playerid, gKajurHUD3_P[playerid][i]);
        }
    } else if (gKajurHUD_ActiveStyle[playerid] == KHUD_STYLE_SIMPLE) {
        for (new i = 0; i < gKajurHUD4_GCount; i++) TextDrawHideForPlayer(playerid, gKajurHUD4_G[i]);
        if (gKajurHUD4_Created[playerid]) {
            for (new i = 0; i < 10; i++) PlayerTextDrawHide(playerid, gKajurHUD4_P[playerid][i]);
        }
    }

    gKajurHUD_ActiveStyle[playerid] = 0;
    gKajurHUD_LastStyle[playerid] = -1;
    return 1;
}

stock KajurHUD_Show(playerid)
{
    if (KajurHUD_IsSuppressed(playerid))
        return 0;

    gKajurHUD_LastStyle[playerid] = -1;

    if (!gKajurHUD_GlobalCreated) KajurHUD_CreateGlobal();

    new style = KajurHUD_GetStyle(playerid);
    if (gKajurHUD_ActiveStyle[playerid] != 0 && gKajurHUD_ActiveStyle[playerid] != style) {
        KajurHUD_Hide(playerid);
    }

    KajurHUD_HideLegacy(playerid);
    KajurWM_Show(playerid);

    if (style == KHUD_STYLE_CARD) {
        if (gKajurHUD2_Created[playerid]) KajurHUD2_DestroyPlayer(playerid);
        if (gKajurHUD3_Created[playerid]) KajurHUD3_DestroyPlayer(playerid);
        if (gKajurHUD4_Created[playerid]) KajurHUD4_DestroyPlayer(playerid);
        if (!gKajurHUD1_Created[playerid]) KajurHUD1_CreatePlayer(playerid);

        for (new i = 0; i < sizeof(gKajurHUD1_G); i++) TextDrawShowForPlayer(playerid, gKajurHUD1_G[i]);
        for (new i = 0; i < 12; i++) PlayerTextDrawShow(playerid, gKajurHUD1_P[playerid][i]);
    } else if (style == KHUD_STYLE_RADIAL) {
        if (gKajurHUD1_Created[playerid]) KajurHUD1_DestroyPlayer(playerid);
        if (gKajurHUD3_Created[playerid]) KajurHUD3_DestroyPlayer(playerid);
        if (gKajurHUD4_Created[playerid]) KajurHUD4_DestroyPlayer(playerid);
        if (!gKajurHUD2_Created[playerid]) KajurHUD2_CreatePlayer(playerid);

        for (new i = 0; i < sizeof(gKajurHUD2_G); i++) TextDrawShowForPlayer(playerid, gKajurHUD2_G[i]);
        for (new k = 0; k < 4; k++) {
            PlayerTextDrawShow(playerid, gKajurHUD2_Ring[playerid][k]);
            PlayerTextDrawShow(playerid, gKajurHUD2_Inner[playerid][k]);
            PlayerTextDrawShow(playerid, gKajurHUD2_Icon[playerid][k]);
            PlayerTextDrawShow(playerid, gKajurHUD2_Bar[playerid][k]);
            PlayerTextDrawShow(playerid, gKajurHUD2_Pct[playerid][k]);
        }
        PlayerTextDrawShow(playerid, gKajurHUD2_Info[playerid]);
        PlayerTextDrawShow(playerid, gKajurHUD2_Loc[playerid]);
    } else if (style == KHUD_STYLE_MINIMAL) {
        if (gKajurHUD1_Created[playerid]) KajurHUD1_DestroyPlayer(playerid);
        if (gKajurHUD2_Created[playerid]) KajurHUD2_DestroyPlayer(playerid);
        if (gKajurHUD4_Created[playerid]) KajurHUD4_DestroyPlayer(playerid);
        if (!gKajurHUD3_Created[playerid]) KajurHUD3_CreatePlayer(playerid);

        for (new i = 0; i < sizeof(gKajurHUD3_G); i++) TextDrawShowForPlayer(playerid, gKajurHUD3_G[i]);
        for (new i = 0; i < 12; i++) PlayerTextDrawShow(playerid, gKajurHUD3_P[playerid][i]);
    } else {
        if (gKajurHUD1_Created[playerid]) KajurHUD1_DestroyPlayer(playerid);
        if (gKajurHUD2_Created[playerid]) KajurHUD2_DestroyPlayer(playerid);
        if (gKajurHUD3_Created[playerid]) KajurHUD3_DestroyPlayer(playerid);
        if (!gKajurHUD4_Created[playerid]) KajurHUD4_CreatePlayer(playerid);

        for (new i = 0; i < gKajurHUD4_GCount; i++) TextDrawShowForPlayer(playerid, gKajurHUD4_G[i]);
        for (new i = 0; i < 10; i++) PlayerTextDrawShow(playerid, gKajurHUD4_P[playerid][i]);
    }

    gKajurHUD_ActiveStyle[playerid] = style;
    return 1;
}

stock KajurSpeed_Hide(playerid)
{
    new cur = gKajurSpd_ActiveStyle[playerid];
    if (cur == 0) return 0;

    if (cur == KHUD_STYLE_CARD) {
        for (new i = 0; i < sizeof(gKajurSpd1_G); i++) TextDrawHideForPlayer(playerid, gKajurSpd1_G[i]);
    } else if (cur == KHUD_STYLE_RADIAL) {
        for (new i = 0; i < sizeof(gKajurSpd2_G); i++) TextDrawHideForPlayer(playerid, gKajurSpd2_G[i]);
    } else {
        for (new i = 0; i < sizeof(gKajurSpd3_G); i++) TextDrawHideForPlayer(playerid, gKajurSpd3_G[i]);
    }

    if (gKajurSpd_CreatedStyle[playerid] != 0) {
        for (new i = 0; i < 10; i++) {
            if (gKajurSpd_P[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
                PlayerTextDrawHide(playerid, gKajurSpd_P[playerid][i]);
            }
        }
    }
    gKajurSpd_ActiveStyle[playerid] = 0;
    return 1;
}

stock KajurSpeed_Show(playerid)
{
    if (!IsPlayerConnected(playerid) || !g_KajurSpeedActive[playerid] || KajurHUD_IsSuppressed(playerid))
        return 0;

    if (!gKajurHUD_GlobalCreated) KajurHUD_CreateGlobal();

    new style = KajurHUD_GetStyle(playerid);
    if (gKajurSpd_ActiveStyle[playerid] != 0 && gKajurSpd_ActiveStyle[playerid] != style) {
        KajurSpeed_Hide(playerid);
    }

    KajurSpeed_CreatePlayer(playerid, style);
    KajurSpeed_HideLegacy(playerid);

    if (style == KHUD_STYLE_CARD) {
        for (new i = 0; i < sizeof(gKajurSpd1_G); i++) TextDrawShowForPlayer(playerid, gKajurSpd1_G[i]);
    } else if (style == KHUD_STYLE_RADIAL) {
        for (new i = 0; i < sizeof(gKajurSpd2_G); i++) TextDrawShowForPlayer(playerid, gKajurSpd2_G[i]);
    } else {
        for (new i = 0; i < sizeof(gKajurSpd3_G); i++) TextDrawShowForPlayer(playerid, gKajurSpd3_G[i]);
    }

    for (new i = 0; i < 10; i++) {
        if (gKajurSpd_P[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawShow(playerid, gKajurSpd_P[playerid][i]);
        }
    }

    gKajurSpd_ActiveStyle[playerid] = style;
    return 1;
}

forward KajurHUD_SyncVisibility(playerid);
public KajurHUD_SyncVisibility(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    if (KajurHUD_IsSuppressed(playerid)) {
        KajurHUD_Hide(playerid);
        KajurSpeed_Hide(playerid);
        KajurHUD_HideLegacy(playerid);
        KajurSpeed_HideLegacy(playerid);
    } else {
        KajurHUD_Show(playerid);
        KajurHUD_UpdatePlayer(playerid);
        // Also immediately resync Speedometer style if inside vehicle!
        new pstate = GetPlayerState(playerid);
        if (g_KajurSpeedActive[playerid] && (pstate == PLAYER_STATE_DRIVER || pstate == PLAYER_STATE_PASSENGER)) {
            if (gKajurSpd_ActiveStyle[playerid] != KajurHUD_GetStyle(playerid)) {
                KajurSpeed_Show(playerid);
            }
        }
    }
    return 1;
}

// ========================= DATA UPDATE =========================

static KajurHUD_UpdatePlayer(playerid)
{
    new h, m, s;
    gettime(h, m, s);

    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);

    new zone[24];
    strmid(zone, GetLocation(x, y, z), 0, 18);

    new Float:hpPct;
    GetPlayerHealth(playerid, hpPct);
    if (hpPct < 0.0) hpPct = 0.0; else if (hpPct > 100.0) hpPct = 100.0;

    new Float:foodPct = PlayerData[playerid][pHunger];
    new Float:drinkPct = PlayerData[playerid][pEnergy];
    new Float:stressPct = g_KajurStress[playerid];
    if (foodPct < 0.0) foodPct = 0.0; else if (foodPct > 100.0) foodPct = 100.0;
    if (drinkPct < 0.0) drinkPct = 0.0; else if (drinkPct > 100.0) drinkPct = 100.0;
    if (stressPct < 0.0) stressPct = 0.0; else if (stressPct > 100.0) stressPct = 100.0;

    new roleName[20], roleCol, roleTag[10];
    KajurHUD_GetRole(playerid, roleName, sizeof(roleName), roleCol, roleTag, sizeof(roleTag));

    new cashStr[20], bankStr[20];
    KajurHUD_FormatShortMoney(GetMoney(playerid), cashStr, sizeof(cashStr));
    KajurHUD_FormatShortMoney(PlayerData[playerid][pBankMoney], bankStr, sizeof(bankStr));

    new lv = PlayerData[playerid][pScore];
    new style = gKajurHUD_ActiveStyle[playerid];

    if (style == KHUD_STYLE_CARD && gKajurHUD1_Created[playerid]) {
        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][0], sprintf("ID %d  ~y~LV %d", playerid, lv));
        PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][1], roleCol);
        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][1], roleName);
        PlayerTextDrawShow(playerid, gKajurHUD1_P[playerid][1]);

        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][2], zone);
        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][3], sprintf("%02d:%02d", h, m));
        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][4], cashStr);
        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][5], sprintf("~g~BNK ~w~%s", bankStr));

        new Float:fW = (KHUD1_BAR_W * foodPct) / 100.0;
        new Float:dW = (KHUD1_BAR_W * drinkPct) / 100.0;
        new Float:sW = (KHUD1_BAR_W * stressPct) / 100.0;
        if (fW < 1.5) fW = 1.5;
        if (dW < 1.5) dW = 1.5;
        if (sW < 1.5) sW = 1.5;

        PlayerTextDrawTextSize(playerid, gKajurHUD1_P[playerid][6], fW, 4.0);
        PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][6], KajurColor_Food(foodPct));
        PlayerTextDrawShow(playerid, gKajurHUD1_P[playerid][6]);

        PlayerTextDrawTextSize(playerid, gKajurHUD1_P[playerid][7], dW, 4.0);
        PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][7], KajurColor_Drink(drinkPct));
        PlayerTextDrawShow(playerid, gKajurHUD1_P[playerid][7]);

        PlayerTextDrawTextSize(playerid, gKajurHUD1_P[playerid][8], sW, 4.0);
        PlayerTextDrawColor(playerid, gKajurHUD1_P[playerid][8], KajurColor_Stress(stressPct));
        PlayerTextDrawShow(playerid, gKajurHUD1_P[playerid][8]);

        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][9], sprintf("%.0f%%", foodPct));
        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][10], sprintf("%.0f%%", drinkPct));
        PlayerTextDrawSetString(playerid, gKajurHUD1_P[playerid][11], sprintf("%.0f%%", stressPct));
    }
    else if (style == KHUD_STYLE_RADIAL && gKajurHUD2_Created[playerid]) {
        new Float:vals[4];
        new cols[4];
        vals[0] = hpPct;      cols[0] = KajurColor_HP(hpPct);
        vals[1] = foodPct;    cols[1] = KajurColor_Food(foodPct);
        vals[2] = drinkPct;   cols[2] = KajurColor_Drink(drinkPct);
        vals[3] = stressPct;  cols[3] = KajurColor_Stress(stressPct);

        for (new k = 0; k < 4; k++) {
            if (gKajurHUD2_LastCol[playerid][k] != cols[k]) {
                gKajurHUD2_LastCol[playerid][k] = cols[k];
                PlayerTextDrawColor(playerid, gKajurHUD2_Ring[playerid][k], cols[k]);
                PlayerTextDrawShow(playerid, gKajurHUD2_Ring[playerid][k]);
            }

            new Float:bw = (KHUD2_BAR_W * vals[k]) / 100.0;
            if (bw < 1.2) bw = 1.2;
            PlayerTextDrawTextSize(playerid, gKajurHUD2_Bar[playerid][k], bw, 2.2);
            PlayerTextDrawColor(playerid, gKajurHUD2_Bar[playerid][k], cols[k]);
            PlayerTextDrawShow(playerid, gKajurHUD2_Bar[playerid][k]);

            PlayerTextDrawSetString(playerid, gKajurHUD2_Pct[playerid][k], sprintf("%.0f%%", vals[k]));
        }

        PlayerTextDrawSetString(playerid, gKajurHUD2_Info[playerid], sprintf("ID %d  ~y~LV %d  %s%s  ~g~%s", playerid, lv, roleTag, roleName, cashStr));
        PlayerTextDrawSetString(playerid, gKajurHUD2_Loc[playerid], sprintf("%s  ~g~%02d:%02d  ~w~BNK %s", zone, h, m, bankStr));
    }
    else if (style == KHUD_STYLE_MINIMAL && gKajurHUD3_Created[playerid]) {
        PlayerTextDrawSetString(playerid, gKajurHUD3_P[playerid][0], sprintf("ID %d  ~y~LV %d", playerid, lv));
        PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][1], roleCol);
        PlayerTextDrawSetString(playerid, gKajurHUD3_P[playerid][1], roleName);
        PlayerTextDrawShow(playerid, gKajurHUD3_P[playerid][1]);

        PlayerTextDrawSetString(playerid, gKajurHUD3_P[playerid][2], cashStr);
        PlayerTextDrawSetString(playerid, gKajurHUD3_P[playerid][3], sprintf("~g~BNK ~w~%s", bankStr));

        PlayerTextDrawSetString(playerid, gKajurHUD3_P[playerid][4], zone);
        PlayerTextDrawSetString(playerid, gKajurHUD3_P[playerid][5], sprintf("%02d:%02d", h, m));

        new Float:vals[3];
        new cols[3];
        vals[0] = foodPct;   cols[0] = KajurColor_Food(foodPct);
        vals[1] = drinkPct;  cols[1] = KajurColor_Drink(drinkPct);
        vals[2] = stressPct; cols[2] = KajurColor_Stress(stressPct);

        for (new c = 0; c < 3; c++) {
            new Float:bw = (KHUD3_BAR_W * vals[c]) / 100.0;
            if (bw < 1.5) bw = 1.5;
            PlayerTextDrawTextSize(playerid, gKajurHUD3_P[playerid][6 + c], bw, 2.4);
            PlayerTextDrawColor(playerid, gKajurHUD3_P[playerid][6 + c], cols[c]);
            PlayerTextDrawShow(playerid, gKajurHUD3_P[playerid][6 + c]);

            PlayerTextDrawSetString(playerid, gKajurHUD3_P[playerid][9 + c], sprintf("%.0f%%", vals[c]));
        }
    }
    else if (style == KHUD_STYLE_SIMPLE && gKajurHUD4_Created[playerid]) {
        PlayerTextDrawSetString(playerid, gKajurHUD4_P[playerid][0], roleName);
        PlayerTextDrawSetString(playerid, gKajurHUD4_P[playerid][1], sprintf("%d", playerid));
        PlayerTextDrawSetString(playerid, gKajurHUD4_P[playerid][2], sprintf("%s", FormatNumber(GetMoney(playerid))));
        PlayerTextDrawSetString(playerid, gKajurHUD4_P[playerid][3], sprintf("%s", FormatNumber(PlayerData[playerid][pBankMoney])));

        new Float:vals[3];
        new cols[3];
        vals[0] = foodPct;   cols[0] = KajurColor_Food(foodPct);
        vals[1] = drinkPct;  cols[1] = KajurColor_Drink(drinkPct);
        vals[2] = stressPct; cols[2] = KajurColor_Stress(stressPct);

        for (new c = 0; c < 3; c++) {
            new Float:bw = (KHUD3_BAR_W * vals[c]) / 100.0;
            if (bw < 1.5) bw = 1.5;
            PlayerTextDrawTextSize(playerid, gKajurHUD4_P[playerid][4 + c], bw, 2.4);
            PlayerTextDrawColor(playerid, gKajurHUD4_P[playerid][4 + c], cols[c]);
            PlayerTextDrawShow(playerid, gKajurHUD4_P[playerid][4 + c]);

            PlayerTextDrawSetString(playerid, gKajurHUD4_P[playerid][7 + c], sprintf("%.0f%%", vals[c]));
        }
    }
    return 1;
}

forward KajurHUD_Tick();
public KajurHUD_Tick()
{
    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !SQL_IsCharacterLogged(i) || !IsPlayerSpawned(i))
            continue;

        if (KajurHUD_IsSuppressed(i)) {
            if (gKajurHUD_ActiveStyle[i] != 0 || gKajurWM_Shown[i]) KajurHUD_Hide(i);
            if (gKajurSpd_ActiveStyle[i] != 0) KajurSpeed_Hide(i);
            KajurHUD_HideLegacy(i);
            continue;
        }

        new targetStyle = KajurHUD_GetStyle(i);
        new bool:forceUpd = (gKajurHUD_LastStyle[i] != targetStyle);
        if (gKajurHUD_ActiveStyle[i] != targetStyle) {
            KajurHUD_Show(i);
            forceUpd = true;
        }
        new h, m, s;
        gettime(h, m, s);
        new curTime = h * 60 + m;
        new Float:hpPct, Float:armPct;
        GetPlayerHealth(i, hpPct);
        GetPlayerArmour(i, armPct);
        new curHp = floatround(hpPct) + (floatround(armPct) << 8);
        new curFood = floatround(PlayerData[i][pHunger]);
        new curDrink = floatround(PlayerData[i][pEnergy]);
        new curStress = floatround(g_KajurStress[i]);
        new curCash = GetMoney(i);
        new curBank = PlayerData[i][pBankMoney];
        new Float:px, Float:py, Float:pz;
        GetPlayerPos(i, px, py, pz);
        new curZone[24];
        strmid(curZone, GetLocation(px, py, pz), 0, 18);
        if (forceUpd || ++gKajurHUD_RefreshCtr[i] >= 5
            || curCash != gKajurHUD_LastCash[i] || curBank != gKajurHUD_LastBank[i]
            || curTime != gKajurHUD_LastTime[i] || curHp != gKajurHUD_LastHp[i]
            || curFood != gKajurHUD_LastFood[i] || curDrink != gKajurHUD_LastDrink[i]
            || curStress != gKajurHUD_LastStress[i] || strcmp(curZone, gKajurHUD_LastZone[i], false) != 0)
        {
            gKajurHUD_LastStyle[i] = targetStyle;
            gKajurHUD_LastCash[i] = curCash;
            gKajurHUD_LastBank[i] = curBank;
            gKajurHUD_LastTime[i] = curTime;
            gKajurHUD_LastHp[i] = curHp;
            gKajurHUD_LastFood[i] = curFood;
            gKajurHUD_LastDrink[i] = curDrink;
            gKajurHUD_LastStress[i] = curStress;
            format(gKajurHUD_LastZone[i], 24, "%s", curZone);
            gKajurHUD_RefreshCtr[i] = 0;
            KajurHUD_UpdatePlayer(i);
        }
    }
    return 1;
}

forward KajurSpeed_Tick();
public KajurSpeed_Tick()
{
    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !SQL_IsCharacterLogged(i))
            continue;

        new pstate = GetPlayerState(i);
        if (g_KajurSpeedActive[i] && !KajurHUD_IsSuppressed(i) && (pstate == PLAYER_STATE_DRIVER || pstate == PLAYER_STATE_PASSENGER)) {
            new vid = GetPlayerVehicleID(i);
            if (!IsValidVehicle(vid) || !IsSpeedoVehicle(vid)) {
                if (gKajurSpd_ActiveStyle[i] != 0) KajurSpeed_Hide(i);
                continue;
            }

            new targetStyle = KajurHUD_GetStyle(i);
            if (gKajurSpd_ActiveStyle[i] != targetStyle) {
                KajurSpeed_Show(i);
            }

            new spd = floatround(GetVehicleSpeed(vid, true));
            new Float:fuel = CoreVehicles[vid][vehFuel];
            if (fuel < 0.0) fuel = 0.0; else if (fuel > 100.0) fuel = 100.0;

            new Float:vhp;
            GetVehicleHealth(vid, vhp);
            new Float:hpPct = ((vhp - 250.0) / 750.0) * 100.0;
            if (hpPct < 0.0) hpPct = 0.0; else if (hpPct > 100.0) hpPct = 100.0;

            new vname[24];
            strmid(vname, GetVehicleNameByModel(GetVehicleModel(vid)), 0, 15);

            new bool:eng = (GetEngineStatus(vid) != 0);
            new bool:lgt = (GetLightStatus(vid) != 0);
            new bool:lck = (GetDoorStatus(vid) != 0);
            new bool:blt = (Seatbelt{i} == 1);

            new Float:spdRatio = float(spd) / 200.0;
            if (spdRatio > 1.0) spdRatio = 1.0;

            new rpmCol = 0x52FF2EFF;
            if (spd >= 150) rpmCol = 0xEF4444FF;
            else if (spd >= 100) rpmCol = 0xF97316FF;

            if (targetStyle == KHUD_STYLE_CARD) {
                PlayerTextDrawSetString(i, gKajurSpd_P[i][0], vname);
                PlayerTextDrawSetString(i, gKajurSpd_P[i][1], sprintf("%d", spd));

                new Float:fW = (KSPD1_BAR_W * fuel) / 100.0;
                new Float:vW = (KSPD1_BAR_W * hpPct) / 100.0;
                if (fW < 1.5) fW = 1.5;
                if (vW < 1.5) vW = 1.5;

                PlayerTextDrawTextSize(i, gKajurSpd_P[i][3], fW, 4.0);
                PlayerTextDrawColor(i, gKajurSpd_P[i][3], (fuel <= 20.0) ? 0xEF4444FF : 0xF59E0BFF);
                PlayerTextDrawShow(i, gKajurSpd_P[i][3]);

                PlayerTextDrawTextSize(i, gKajurSpd_P[i][4], vW, 4.0);
                PlayerTextDrawColor(i, gKajurSpd_P[i][4], KajurColor_Food(hpPct));
                PlayerTextDrawShow(i, gKajurSpd_P[i][4]);

                PlayerTextDrawSetString(i, gKajurSpd_P[i][5], sprintf("%.0f%%", fuel));
                PlayerTextDrawSetString(i, gKajurSpd_P[i][6], sprintf("%.0f%%", hpPct));
                PlayerTextDrawSetString(i, gKajurSpd_P[i][7], sprintf("%sENG  %sLGT  %s%s  %sBLT",
                    eng ? "~g~" : "~r~", lgt ? "~y~" : "~w~", lck ? "~r~" : "~g~", lck ? "LCK" : "OPN", blt ? "~g~" : "~w~"));
            }
            else if (targetStyle == KHUD_STYLE_RADIAL) {
                new gearStr[4];
                if (!eng || spd <= 1) gearStr = "N";
                else if (spd < 35) gearStr = "1";
                else if (spd < 70) gearStr = "2";
                else if (spd < 110) gearStr = "3";
                else if (spd < 150) gearStr = "4";
                else gearStr = "5";

                PlayerTextDrawSetString(i, gKajurSpd_P[i][0], vname);
                PlayerTextDrawSetString(i, gKajurSpd_P[i][1], gearStr);
                PlayerTextDrawSetString(i, gKajurSpd_P[i][2], sprintf("%03d", spd));

                new Float:rW = KSPD2_RPM_W * spdRatio;
                if (rW < 2.0) rW = 2.0;
                PlayerTextDrawTextSize(i, gKajurSpd_P[i][3], rW, 5.0);
                PlayerTextDrawColor(i, gKajurSpd_P[i][3], (spd >= 145) ? 0xEF4444FF : 0xF97316FF);
                PlayerTextDrawShow(i, gKajurSpd_P[i][3]);

                PlayerTextDrawSetString(i, gKajurSpd_P[i][4], sprintf("FUEL %.0f%%", fuel));
                PlayerTextDrawSetString(i, gKajurSpd_P[i][5], sprintf("ENG %.0f%%", hpPct));

                new Float:fW = (KSPD2_SUB_W * fuel) / 100.0;
                new Float:vW = (KSPD2_SUB_W * hpPct) / 100.0;
                if (fW < 1.5) fW = 1.5;
                if (vW < 1.5) vW = 1.5;
                PlayerTextDrawTextSize(i, gKajurSpd_P[i][6], fW, 3.2);
                PlayerTextDrawColor(i, gKajurSpd_P[i][6], (fuel <= 20.0) ? 0xEF4444FF : 0xF59E0BFF);
                PlayerTextDrawShow(i, gKajurSpd_P[i][6]);

                PlayerTextDrawTextSize(i, gKajurSpd_P[i][7], vW, 3.2);
                PlayerTextDrawColor(i, gKajurSpd_P[i][7], KajurColor_Food(hpPct));
                PlayerTextDrawShow(i, gKajurSpd_P[i][7]);

                PlayerTextDrawSetString(i, gKajurSpd_P[i][8], sprintf("%sENG  %sLGT  %s%s  %sBLT",
                    eng ? "~g~" : "~r~", lgt ? "~y~" : "~w~", lck ? "~r~" : "~g~", lck ? "LCK" : "OPN", blt ? "~g~" : "~w~"));
            }
            else {
                PlayerTextDrawSetString(i, gKajurSpd_P[i][0], sprintf("%d", spd));
                PlayerTextDrawSetString(i, gKajurSpd_P[i][1], vname);

                new Float:rW = KSPD3_RPM_W * spdRatio;
                if (rW < 2.0) rW = 2.0;
                PlayerTextDrawTextSize(i, gKajurSpd_P[i][2], rW, 4.5);
                PlayerTextDrawColor(i, gKajurSpd_P[i][2], (spd >= 150) ? 0xEF4444FF : ((spd >= 100) ? 0x52FF2EFF : 0xA855F7FF));
                PlayerTextDrawShow(i, gKajurSpd_P[i][2]);

                PlayerTextDrawSetString(i, gKajurSpd_P[i][3], sprintf("%sENG %sLGT %s%s %sBLT",
                    eng ? "~g~" : "~r~", lgt ? "~y~" : "~w~", lck ? "~r~" : "~g~", lck ? "LCK" : "OPN", blt ? "~g~" : "~w~"));

                PlayerTextDrawSetString(i, gKajurSpd_P[i][4], sprintf("F %.0f%%", fuel));
                PlayerTextDrawSetString(i, gKajurSpd_P[i][6], sprintf("E %.0f%%", hpPct));

                new Float:fW = (KSPD3_SUB_W * fuel) / 100.0;
                new Float:vW = (KSPD3_SUB_W * hpPct) / 100.0;
                if (fW < 1.5) fW = 1.5;
                if (vW < 1.5) vW = 1.5;
                PlayerTextDrawTextSize(i, gKajurSpd_P[i][5], fW, 3.2);
                PlayerTextDrawColor(i, gKajurSpd_P[i][5], (fuel <= 20.0) ? 0xEF4444FF : 0xF59E0BFF);
                PlayerTextDrawShow(i, gKajurSpd_P[i][5]);

                PlayerTextDrawTextSize(i, gKajurSpd_P[i][7], vW, 3.2);
                PlayerTextDrawColor(i, gKajurSpd_P[i][7], KajurColor_Food(hpPct));
                PlayerTextDrawShow(i, gKajurSpd_P[i][7]);
            }
            #pragma unused rpmCol
        } else if (gKajurSpd_ActiveStyle[i] != 0) {
            KajurSpeed_Hide(i);
        }
    }
    return 1;
}

// ========================= HUD STYLE SELECTOR MENU (3 MODES) =========================

forward KajurHUD_OpenMenu(playerid);
public KajurHUD_OpenMenu(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;
    new cur = KajurHUD_GetStyle(playerid);
    new body[768];
    format(body, sizeof(body),
        "Mode HUD & Speedometer\tStatus\n\
        "GREEN"Style 4: Simple Role/Cash/Bank + Status Bar (Default)\t%s\n\
        "CYAN"Style 1: Modern Glass Card + Digital Card Speedo\t%s\n\
        "YELLOW"Style 2: Radial Circles (Tengah) + Sport Racing Speedo\t%s\n\
        "LIGHTBLUE"Style 3: Minimalist Split Pill + Wide Cockpit Speedo\t%s\n\
        "WHITE"Tampilkan / Sembunyikan HUD\t%s\n\
        "WHITE"Tampilkan / Matikan Speedometer\t%s",
        (cur == KHUD_STYLE_SIMPLE && g_KajurHUDActive[playerid]) ? (GREEN"[AKTIF]") : (GREY"Pilih"),
        (cur == KHUD_STYLE_CARD && g_KajurHUDActive[playerid]) ? (GREEN"[AKTIF]") : (GREY"Pilih"),
        (cur == KHUD_STYLE_RADIAL && g_KajurHUDActive[playerid]) ? (GREEN"[AKTIF]") : (GREY"Pilih"),
        (cur == KHUD_STYLE_MINIMAL && g_KajurHUDActive[playerid]) ? (GREEN"[AKTIF]") : (GREY"Pilih"),
        (g_KajurHUDActive[playerid] && !PlayerData[playerid][pTogHud]) ? (GREEN"ON") : (RED"HIDDEN"),
        g_KajurSpeedActive[playerid] ? (GREEN"ON") : (RED"OFF")
    );
    Dialog_Show(playerid, KajurHUDMenu, DIALOG_STYLE_TABLIST_HEADERS, "Green Line Roleplay - Pengaturan HUD & Speedo (4 Mode)", body, "Pilih", "Tutup");
    return 1;
}

Dialog:KajurHUDMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;

    switch (listitem) {
        case 0: {
            PlayerData[playerid][pHUD] = KHUD_STYLE_SIMPLE;
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "HUD SIMPLE AKTIF", "HUD Simple (Role/Cash/Bank + Status Bar) aktif!", 3500);
        }
        case 1: {
            PlayerData[playerid][pHUD] = KHUD_STYLE_CARD;
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "HUD & SPEEDO MODE 1", "Modern Glass Card + Digital Speedo aktif!", 3500);
        }
        case 2: {
            PlayerData[playerid][pHUD] = KHUD_STYLE_RADIAL;
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "HUD & SPEEDO MODE 2", "Radial Circles + Sport Racing Speedo aktif!", 3500);
        }
        case 3: {
            PlayerData[playerid][pHUD] = KHUD_STYLE_MINIMAL;
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "HUD & SPEEDO MODE 3", "Minimalist Split Pill + Wide Cockpit Speedo aktif!", 3500);
        }
        case 4: {
            if (!g_KajurHUDActive[playerid] || PlayerData[playerid][pTogHud]) {
                g_KajurHUDActive[playerid] = true;
                PlayerData[playerid][pTogHud] = 0;
                KajurHUD_SyncVisibility(playerid);
                ShowKajurToast(playerid, TOAST_INFO, "GL HUD", "HUD ditampilkan kembali.", 3000);
            } else {
                PlayerData[playerid][pTogHud] = 1;
                KajurHUD_SyncVisibility(playerid);
                ShowKajurToast(playerid, TOAST_INFO, "GL HUD", "HUD disembunyikan (ketik /hud untuk menampilkan).", 3000);
            }
        }
        case 5: {
            g_KajurSpeedActive[playerid] = !g_KajurSpeedActive[playerid];
            if (!g_KajurSpeedActive[playerid]) KajurSpeed_Hide(playerid);
            ShowKajurToast(playerid, TOAST_INFO, "SPEEDOMETER", g_KajurSpeedActive[playerid] ? "Speedometer diaktifkan." : "Speedometer dimatikan.", 3000);
        }
    }
    return 1;
}

// ========================= HOOKS & COMMANDS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KajurHUD_CreateGlobal();
    if (gKajurHUD_Timer != -1) KillTimer(gKajurHUD_Timer);
    if (gKajurSpeed_Timer != -1) KillTimer(gKajurSpeed_Timer);

    gKajurHUD_Timer = SetTimer("KajurHUD_Tick", 1000, true);
    gKajurSpeed_Timer = SetTimer("KajurSpeed_Tick", 250, true);
    print("[Green Line Module] 4-Style Modern HUD (Simple Default + Card/Radial/Minimal) + Speedometers loaded.");
    return 1;
}

hook OnGameModeExit()
{
    if (gKajurHUD_Timer != -1) { KillTimer(gKajurHUD_Timer); gKajurHUD_Timer = -1; }
    if (gKajurSpeed_Timer != -1) { KillTimer(gKajurSpeed_Timer); gKajurSpeed_Timer = -1; }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKajurHUD1_Created[playerid] = false;
    gKajurHUD2_Created[playerid] = false;
    gKajurHUD3_Created[playerid] = false;
    gKajurHUD4_Created[playerid] = false;
    gKajurSpd_CreatedStyle[playerid] = 0;
    for (new i = 0; i < 10; i++) gKajurSpd_P[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKajurHUD_ActiveStyle[playerid] = 0;
    gKajurSpd_ActiveStyle[playerid] = 0;
    gKajurWM_Shown[playerid] = false;
    g_KajurHUDActive[playerid] = true;
    g_KajurSpeedActive[playerid] = true;
    g_KajurClothesOpen[playerid] = false;
    g_KajurPhoneOpen[playerid] = false;
    g_KajurInvOpen[playerid] = false;
    g_KajurDealerUIOpen[playerid] = false;
    g_KajurWashUIOpen[playerid] = false;
    g_KajurRobUIOpen[playerid] = false;
    g_KajurRadialOpen[playerid] = false;
    g_KajurToysEditOpen[playerid] = false;
    g_KajurFishGameOpen[playerid] = false;
    g_KajurQTEOpen[playerid] = false;
    g_KajurSuiteUIOpen[playerid] = false;
    g_KajurTabletOpen[playerid] = false;
    g_KajurGarkotOpen[playerid] = false;
    g_KajurFacUIOpen[playerid] = false;
    g_KajurExtraUIOpen[playerid] = false;
    gKajurHUD_LastStyle[playerid] = -1;
    gKajurHUD_RefreshCtr[playerid] = 0;
    gKajurHUD_LastZone[playerid][0] = EOS;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurHUD1_DestroyPlayer(playerid);
    KajurHUD2_DestroyPlayer(playerid);
    KajurHUD3_DestroyPlayer(playerid);
    KajurHUD4_DestroyPlayer(playerid);
    KajurSpeed_DestroyPlayer(playerid);
    gKajurHUD_ActiveStyle[playerid] = 0;
    gKajurSpd_ActiveStyle[playerid] = 0;
    gKajurWM_Shown[playerid] = false;
    g_KajurClothesOpen[playerid] = false;
    g_KajurPhoneOpen[playerid] = false;
    g_KajurInvOpen[playerid] = false;
    g_KajurDealerUIOpen[playerid] = false;
    g_KajurWashUIOpen[playerid] = false;
    g_KajurRobUIOpen[playerid] = false;
    g_KajurRadialOpen[playerid] = false;
    g_KajurToysEditOpen[playerid] = false;
    g_KajurFishGameOpen[playerid] = false;
    g_KajurQTEOpen[playerid] = false;
    g_KajurSuiteUIOpen[playerid] = false;
    g_KajurTabletOpen[playerid] = false;
    g_KajurGarkotOpen[playerid] = false;
    g_KajurFacUIOpen[playerid] = false;
    g_KajurExtraUIOpen[playerid] = false;
    gKajurHUD_LastStyle[playerid] = -1;
    gKajurHUD_RefreshCtr[playerid] = 0;
    gKajurHUD_LastZone[playerid][0] = EOS;
    return 1;
}

CMD:hud(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus spawn terlebih dahulu.");
    if (!isnull(params)) {
        if (!strcmp(params, "4", true) || !strcmp(params, "simple", true)) {
            PlayerData[playerid][pHUD] = KHUD_STYLE_SIMPLE;
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            ShowKajurToast(playerid, TOAST_SUCCESS, "HUD SIMPLE AKTIF", "HUD Simple (Role/Cash/Bank + Status Bar) aktif!", 3000);
            return 1;
        } else if (!strcmp(params, "1", true) || !strcmp(params, "card", true)) {
            PlayerData[playerid][pHUD] = KHUD_STYLE_CARD;
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            ShowKajurToast(playerid, TOAST_SUCCESS, "HUD & SPEEDO MODE 1", "Modern Glass Card + Digital Speedo aktif!", 3000);
            return 1;
        } else if (!strcmp(params, "2", true) || !strcmp(params, "radial", true)) {
            PlayerData[playerid][pHUD] = KHUD_STYLE_RADIAL;
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            ShowKajurToast(playerid, TOAST_SUCCESS, "HUD & SPEEDO MODE 2", "Radial Circles + Sport Racing Speedo aktif!", 3000);
            return 1;
        } else if (!strcmp(params, "3", true) || !strcmp(params, "minimal", true)) {
            PlayerData[playerid][pHUD] = KHUD_STYLE_MINIMAL;
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            ShowKajurToast(playerid, TOAST_SUCCESS, "HUD & SPEEDO MODE 3", "Minimalist Split Pill + Wide Cockpit Speedo aktif!", 3000);
            return 1;
        } else if (!strcmp(params, "off", true) || !strcmp(params, "hide", true)) {
            PlayerData[playerid][pTogHud] = 1;
            KajurHUD_SyncVisibility(playerid);
            ShowKajurToast(playerid, TOAST_INFO, "GL HUD", "HUD disembunyikan.", 2500);
            return 1;
        } else if (!strcmp(params, "on", true) || !strcmp(params, "show", true)) {
            PlayerData[playerid][pTogHud] = 0;
            g_KajurHUDActive[playerid] = true;
            KajurHUD_SyncVisibility(playerid);
            ShowKajurToast(playerid, TOAST_INFO, "GL HUD", "HUD ditampilkan.", 2500);
            return 1;
        }
    }
    KajurHUD_OpenMenu(playerid);
    return 1;
}

CMD:hudstyle(playerid, params[])
    return cmd_hud(playerid, params);

CMD:kajurhud(playerid, params[])
    return cmd_hud(playerid, params);

CMD:speedomod(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus spawn terlebih dahulu.");
    g_KajurSpeedActive[playerid] = !g_KajurSpeedActive[playerid];
    if (!g_KajurSpeedActive[playerid]) KajurSpeed_Hide(playerid);
    ShowKajurToast(playerid, TOAST_INFO, "SPEEDOMETER", g_KajurSpeedActive[playerid] ? "Speedometer diaktifkan." : "Speedometer dimatikan.", 3000);
    return 1;
}
