/*==============================================================================
    Kajur Roleplay - Interactive Citizen Onboarding & Seasonal City Pass / Badges
    Developer: hotwill
    Module: modules/kajur/progression_ui.pwn

    Features:
      - #19 Interactive Citizen Onboarding Tutorial (/panduan):
           * 5 Guided Milestone Steps (Garkot Sanchez, Smartphone, KTP/DMV, Resto RP,
             First Job) with 1-click GPS & one-time cash + XP rewards (100% anti-farm!)
      - #20 Seasonal City Pass & Profile Achievement Badges (/citypass, /pass, /lencana):
           * 10 Non-Pay-to-Win Season Tiers (100 XP/tier, 500 XP daily cap anti-farm)
           * 6 Unlockable Profile Badges (WARGA MANDIRI, OJOL PRO, TRADER KOTA,
             TIM CO-OP, PETUGAS TELADAN, LEGEND KAJUR) persisted in MySQL!
==============================================================================*/

#if defined _KAJUR_PROGRESSION_INC
    #endinput
#endif
#define _KAJUR_PROGRESSION_INC

#define KPR_UI_NONE         0
#define KPR_UI_ONBOARD      1
#define KPR_UI_PASS         2
#define KPR_MAX_PTD         58

static gKPR_UIMode[MAX_PLAYERS] = {KPR_UI_NONE, ...};
static gKPR_OpenTick[MAX_PLAYERS] = {0, ...};
static gKPR_PassTab[MAX_PLAYERS] = {0, ...};  // 0 = Tier Rewards, 1 = Lencana Profil
static gKPR_PassPage[MAX_PLAYERS] = {0, ...}; // 0 = Tier 1-5, 1 = Tier 6-10
static gKPR_DailyXP[MAX_PLAYERS] = {0, ...};
static gKPR_DailyDay[MAX_PLAYERS] = {0, ...};
static bool:gKPR_DailyLoaded[MAX_PLAYERS] = {false, ...};

static PlayerText:gKPR_TD[MAX_PLAYERS][KPR_MAX_PTD];
static gKPR_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKPR_BtnClose[MAX_PLAYERS];
static PlayerText:gKPR_BtnRow[MAX_PLAYERS][6];
static PlayerText:gKPR_BtnTab[MAX_PLAYERS][2];
static PlayerText:gKPR_BtnPage[MAX_PLAYERS][2];

// ========================= PTD BUILDERS =========================

static PlayerText:KPR_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKPR_TDCount[playerid] >= KPR_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKPR_TD[playerid][gKPR_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KPR_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKPR_TDCount[playerid] >= KPR_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKPR_TD[playerid][gKPR_TDCount[playerid]++] = td;
    return td;
}

static KPR_DestroyUI(playerid)
{
    for (new i = 0; i < gKPR_TDCount[playerid]; i++) {
        if (gKPR_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKPR_TD[playerid][i]);
            gKPR_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKPR_TDCount[playerid] = 0;
    gKPR_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 6; i++) gKPR_BtnRow[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKPR_BtnTab[playerid][0] = PlayerText:INVALID_TEXT_DRAW;
    gKPR_BtnTab[playerid][1] = PlayerText:INVALID_TEXT_DRAW;
    gKPR_BtnPage[playerid][0] = PlayerText:INVALID_TEXT_DRAW;
    gKPR_BtnPage[playerid][1] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

forward KajurProg_CloseUI(playerid, bool:cancelSel);
public KajurProg_CloseUI(playerid, bool:cancelSel)
{
    if (gKPR_UIMode[playerid] == KPR_UI_NONE) return 0;
    KPR_DestroyUI(playerid);
    gKPR_UIMode[playerid] = KPR_UI_NONE;
    g_KajurSuiteUIOpen[playerid] = false;
    KajurUI_SetModalBusy(playerid, false);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KPR_ShowAll(playerid)
{
    g_KajurSuiteUIOpen[playerid] = true;
    KajurUI_SetModalBusy(playerid, true);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    for (new i = 0; i < gKPR_TDCount[playerid]; i++) {
        if (gKPR_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKPR_TD[playerid][i]);
    }
    return 1;
}

static KPR_SyncDailyXP(playerid)
{
    if (gKPR_DailyLoaded[playerid] || PlayerData[playerid][pID] <= 0) return 1;
    gKPR_DailyLoaded[playerid] = true;
    new y, mo, d;
    getdate(y, mo, d);
    new dayKey = (y * 10000) + (mo * 100) + d;
    new q[160], dbXp = 0, dbDay = 0;
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `daily_xp`, `daily_xp_day` FROM `kajur_citypass` WHERE `char_id` = %d LIMIT 1", PlayerData[playerid][pID]);
    new Cache:r = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) {
        cache_get_value_name_int(0, "daily_xp", dbXp);
        cache_get_value_name_int(0, "daily_xp_day", dbDay);
    }
    cache_delete(r);
    if (dbDay == dayKey) {
        gKPR_DailyDay[playerid] = dayKey;
        gKPR_DailyXP[playerid] = dbXp;
    } else {
        gKPR_DailyDay[playerid] = dayKey;
        gKPR_DailyXP[playerid] = 0;
    }
    return 1;
}

// ========================= PROGRESSION PUBLIC APIS =========================

forward KajurPass_AddXP(playerid, amount, const reason[]);
public KajurPass_AddXP(playerid, amount, const reason[])
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0 || amount <= 0) return 0;

    KPR_SyncDailyXP(playerid);

    new y, mo, d;
    getdate(y, mo, d);
    new dayKey = (y * 10000) + (mo * 100) + d;
    if (gKPR_DailyDay[playerid] != dayKey) { gKPR_DailyDay[playerid] = dayKey; gKPR_DailyXP[playerid] = 0; }
    if (gKPR_DailyXP[playerid] >= 500) return 0; // Anti-farm 500 XP daily cap!
    if (gKPR_DailyXP[playerid] + amount > 500) amount = 500 - gKPR_DailyXP[playerid];
    gKPR_DailyXP[playerid] += amount;

    new q[384];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_citypass` (`char_id`, `xp`, `tier`, `daily_xp`, `daily_xp_day`) VALUES (%d, %d, LEAST(10, 1 + FLOOR(%d / 100)), %d, %d) \
         ON DUPLICATE KEY UPDATE `xp` = `xp` + %d, `tier` = LEAST(10, 1 + FLOOR(`xp` / 100)), `daily_xp` = %d, `daily_xp_day` = %d",
        PlayerData[playerid][pID], amount, amount, gKPR_DailyXP[playerid], dayKey,
        amount, gKPR_DailyXP[playerid], dayKey);
    mysql_tquery(g_iHandle, q);

    ShowKajurToast(playerid, TOAST_INFO, "CITY PASS XP", sprintf("+%d XP (%s) - Cek /citypass!", amount, reason), 3500);
    return 1;
}

forward KajurOnb_Advance(playerid, stepNum);
public KajurOnb_Advance(playerid, stepNum)
{
    // stepNum: 1..5
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0 || stepNum < 1 || stepNum > 5) return 0;
    new bit = (1 << (stepNum - 1));

    new q[196], mask = 0;
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `step_mask` FROM `kajur_onboarding` WHERE `char_id` = %d LIMIT 1", PlayerData[playerid][pID]);
    new Cache:r = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "step_mask", mask);
    cache_delete(r);

    if (mask & bit) return 0; // Already claimed once!
    new newMask = mask | bit;
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_onboarding` (`char_id`, `step_mask`) VALUES (%d, %d) ON DUPLICATE KEY UPDATE `step_mask` = %d",
        PlayerData[playerid][pID], newMask, newMask);
    mysql_tquery(g_iHandle, q);

    static const stepRewards[5] = { 150, 100, 150, 150, 300 };
    static const stepTitles[5][40] = {
        "Kunjungi Garasi Kota",
        "Buka Smartphone Green Line OS",
        "Cek Identitas / DMV",
        "Kunjungi Resto RP JOKS",
        "Selesaikan Kerja Pertama"
    };
    GiveMoney(playerid, stepRewards[stepNum - 1]);
    KajurPass_AddXP(playerid, 25, stepTitles[stepNum - 1]);
    ShowKajurToast(playerid, TOAST_SUCCESS, "PANDUAN SELESAI!",
        sprintf("Misi #%d (%s) selesai -> +%s!", stepNum, stepTitles[stepNum - 1], FormatNumber(stepRewards[stepNum - 1])), 4500);
    return 1;
}

// ========================= UI 1: INTERACTIVE ONBOARDING CHECKLIST (/panduan) =========================

static KPR_RenderOnboard(playerid)
{
    KPR_DestroyUI(playerid);
    gKPR_UIMode[playerid] = KPR_UI_ONBOARD;

    new q[160], mask = 0;
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `step_mask` FROM `kajur_onboarding` WHERE `char_id` = %d LIMIT 1", PlayerData[playerid][pID]);
    new Cache:r = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "step_mask", mask);
    cache_delete(r);

    new doneCnt = 0;
    for (new i = 0; i < 5; i++) if (mask & (1 << i)) doneCnt++;

    KPR_AddSprite(playerid, 150.0, 114.0, 340.0, 246.0, "LD_SPAC:white", 0x07120BEA);
    KPR_AddSprite(playerid, 150.0, 114.0, 340.0,  26.0, "LD_SPAC:white", 0x0E2B19F4);
    KPR_AddSprite(playerid, 150.0, 114.0, 340.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KPR_AddText(playerid, 160.0, 121.0, sprintf("PANDUAN WARGA BARU GREEN LINE (%d/5 SELESAI)", doneCnt), 2, 0.15, 0.82, 1, 0xF8FAFCFF);

    gKPR_BtnClose[playerid] = KPR_AddSprite(playerid, 460.0, 117.0, 26.0, 20.0, "LD_SPAC:white", 0xDC2626FF, true);
    KPR_AddText(playerid, 473.0, 121.0, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    static const oTitles[5][40] = {
        "1. Ambil Sanchez di Garasi Kota",
        "2. Buka Smartphone Green Line OS (/hp)",
        "3. Buat SIM / Cek Dokumen (/ktp)",
        "4. Kunjungi JOKS Lounge & Resto",
        "5. Selesaikan 1 Kerja (/coop/ojol)"
    };
    static const oRew[5][18] = { "+$150 + 25 XP", "+$100 + 25 XP", "+$150 + 25 XP", "+$150 + 25 XP", "+$300 + Lencana" };

    for (new s = 0; s < 5; s++) {
        new bool:done = ((mask & (1 << s)) != 0);
        new Float:sy = 148.0 + (float(s) * 38.0);
        KPR_AddSprite(playerid, 160.0, sy, 320.0, 33.0, "LD_SPAC:white", done ? 0x0B2B22DC : 0x0E2B19DD);
        KPR_AddSprite(playerid, 160.0, sy, 3.0,   33.0, "LD_SPAC:white", done ? 0x22C55EFF : 0x52FF2EFF);
        KPR_AddText(playerid, 168.0, sy + 5.0,  oTitles[s], 2, 0.135, 0.72, 1, 0xF8FAFCFF);
        KPR_AddText(playerid, 168.0, sy + 18.0, sprintf("Hadiah: ~g~%s", oRew[s]), 1, 0.125, 0.65, 1, 0x86B896FF);

        gKPR_BtnRow[playerid][s] = KPR_AddSprite(playerid, 404.0, sy + 6.0, 70.0, 21.0, "LD_SPAC:white", done ? 0x16A34AFF : 0x16B81AFF, !done);
        KPR_AddText(playerid, 439.0, sy + 11.0, done ? "SELESAI" : "GPS / CEK", 2, 0.11, 0.60, 2, 0xFFFFFFFF);
    }

    KPR_AddText(playerid, 320.0, 342.0, "Klik tombol hijau untuk memasang rute GPS atau menyelesaikan langkah!", 1, 0.125, 0.65, 2, 0x8EFF78FF);
    KPR_ShowAll(playerid);
    return 1;
}

// ========================= UI 2: SEASONAL CITY PASS & ACHIEVEMENT BADGES =========================

static KPR_RenderCityPass(playerid)
{
    KPR_DestroyUI(playerid);
    gKPR_UIMode[playerid] = KPR_UI_PASS;
    KPR_SyncDailyXP(playerid);

    new q[196], xp = 0, tier = 1, claimed = 0, badge[24];
    format(badge, sizeof(badge), "WARGA BARU");
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `xp`, `tier`, `claimed_mask`, `active_badge` FROM `kajur_citypass` WHERE `char_id` = %d LIMIT 1", PlayerData[playerid][pID]);
    new Cache:r = mysql_query(g_iHandle, q);
    if (cache_num_rows() == 0) {
        cache_delete(r);
        mysql_format(g_iHandle, q, sizeof(q), "INSERT IGNORE INTO `kajur_citypass` (`char_id`) VALUES (%d)", PlayerData[playerid][pID]);
        new Cache:ins = mysql_query(g_iHandle, q); cache_delete(ins);
    } else {
        cache_get_value_name_int(0, "xp", xp);
        cache_get_value_name_int(0, "tier", tier);
        cache_get_value_name_int(0, "claimed_mask", claimed);
        cache_get_value_name(0, "active_badge", badge, sizeof(badge));
        cache_delete(r);
    }

    KPR_AddSprite(playerid, 138.0, 108.0, 364.0, 260.0, "LD_SPAC:white", 0x07120BEA);
    KPR_AddSprite(playerid, 138.0, 108.0, 364.0,  26.0, "LD_SPAC:white", 0x0E2B19F5);
    KPR_AddSprite(playerid, 138.0, 108.0, 364.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KPR_AddText(playerid, 148.0, 115.0, sprintf("GREEN LINE CITY PASS S1 - TIER %d/10  [%s]", tier, badge), 2, 0.145, 0.80, 1, 0xF8FAFCFF);

    gKPR_BtnClose[playerid] = KPR_AddSprite(playerid, 472.0, 111.0, 26.0, 20.0, "LD_SPAC:white", 0xDC2626FF, true);
    KPR_AddText(playerid, 485.0, 115.0, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    // XP Bar
    new xpMod = xp % 100;
    new Float:barW = (float(xpMod) / 100.0) * 340.0;
    if (barW < 6.0) barW = 6.0;
    KPR_AddSprite(playerid, 150.0, 140.0, 340.0, 9.0, "LD_SPAC:white", 0x12261AFF);
    KPR_AddSprite(playerid, 150.0, 140.0, barW,  9.0, "LD_SPAC:white", 0x52FF2EFF);
    KPR_AddText(playerid, 490.0, 151.0, sprintf("XP: %d  (Harian: %d/500)", xp, gKPR_DailyXP[playerid]), 1, 0.12, 0.62, 3, 0x8EFF78FF);

    // 2 Tabs
    new bool:isTierTab = (gKPR_PassTab[playerid] == 0);
    gKPR_BtnTab[playerid][0] = KPR_AddSprite(playerid, 150.0, 154.0, 110.0, 20.0, "LD_SPAC:white", isTierTab ? 0x16B81AFF : 0x12261AFF, true);
    KPR_AddText(playerid, 205.0, 159.0, "HADIAH TIER", 2, 0.12, 0.65, 2, 0xFFFFFFFF);

    gKPR_BtnTab[playerid][1] = KPR_AddSprite(playerid, 266.0, 154.0, 110.0, 20.0, "LD_SPAC:white", !isTierTab ? 0x16B81AFF : 0x12261AFF, true);
    KPR_AddText(playerid, 321.0, 159.0, "LENCANA PROFIL", 2, 0.12, 0.65, 2, 0xFFFFFFFF);

    if (isTierTab) {
        static const tRewards[10][44] = {
            "Tier 1: Cash $200 + 2x Burger (Min 10 XP)",
            "Tier 2: 2x Medkit + 3x Sprunk",
            "Tier 3: Cash $350 + Lencana [TRADER]",
            "Tier 4: Cash $250 + Lencana [TIM CO-OP]",
            "Tier 5: Cash $500 + 2x Bandage",
            "Tier 6: Cash $600",
            "Tier 7: 3x Medkit + $400 + [ELITE KOTA]",
            "Tier 8: Bonus Cash $750",
            "Tier 9: Bonus Cash $850",
            "Tier 10: GRAND REWARD $1,500 + [LEGEND]"
        };
        new baseIdx = gKPR_PassPage[playerid] * 5;
        for (new r = 0; r < 5; r++) {
            new tIdx = baseIdx + r; // 0..9
            new bool:unlocked = (tier >= tIdx + 1) && (tIdx != 0 || xp >= 10);
            new bool:isClaimed = ((claimed & (1 << tIdx)) != 0);
            new Float:ry = 180.0 + (float(r) * 31.0);

            KPR_AddSprite(playerid, 150.0, ry, 340.0, 27.0, "LD_SPAC:white", isClaimed ? 0x0B2B22DC : 0x0E2B19DD);
            KPR_AddText(playerid, 158.0, ry + 7.5, tRewards[tIdx], 1, 0.145, 0.76, 1, unlocked ? 0xF8FAFCFF : 0x4D7C5EFF);

            new colB = isClaimed ? 0x1E3A29FF : (unlocked ? 0x16A34AFF : 0x12261AFF);
            gKPR_BtnRow[playerid][r] = KPR_AddSprite(playerid, 422.0, ry + 4.0, 62.0, 19.0, "LD_SPAC:white", colB, (unlocked && !isClaimed));
            KPR_AddText(playerid, 453.0, ry + 8.5, isClaimed ? "DIKLAIM" : (unlocked ? "KLAIM" : "TERKUNCI"), 2, 0.105, 0.58, 2, 0xFFFFFFFF);
        }

        // Page switcher (Tier 1-5 / Tier 6-10)
        gKPR_BtnPage[playerid][0] = KPR_AddSprite(playerid, 150.0, 340.0, 165.0, 20.0, "LD_SPAC:white", (gKPR_PassPage[playerid] == 0) ? 0x22E617FF : 0x12261AFF, true);
        KPR_AddText(playerid, 232.5, 345.0, "TIER 1 - 5", 2, 0.115, 0.62, 2, 0xFFFFFFFF);

        gKPR_BtnPage[playerid][1] = KPR_AddSprite(playerid, 325.0, 340.0, 165.0, 20.0, "LD_SPAC:white", (gKPR_PassPage[playerid] == 1) ? 0x22E617FF : 0x12261AFF, true);
        KPR_AddText(playerid, 407.5, 345.0, "TIER 6 - 10", 2, 0.115, 0.62, 2, 0xFFFFFFFF);
    } else {
        static const bNames[6][20] = { "WARGA MANDIRI", "OJOL PRO", "TRADER KOTA", "TIM CO-OP", "ELITE KOTA", "LEGEND GREEN LINE" };
        static const bReqTier[6] = { 1, 2, 3, 4, 7, 10 };
        for (new b = 0; b < 6; b++) {
            new bool:unl = (tier >= bReqTier[b]);
            new bool:eq = (!strcmp(badge, bNames[b], true));
            new Float:by = 180.0 + (float(b) * 29.0);
            KPR_AddSprite(playerid, 150.0, by, 340.0, 25.0, "LD_SPAC:white", eq ? 0x0E2B19EE : 0x0E2B19DD);
            KPR_AddText(playerid, 158.0, by + 6.5, sprintf("[%s]  -  Syarat: Tier %d", bNames[b], bReqTier[b]), 2, 0.125, 0.68, 1, unl ? 0xF8FAFCFF : 0x4D7C5EFF);

            gKPR_BtnRow[playerid][b] = KPR_AddSprite(playerid, 422.0, by + 3.0, 62.0, 19.0, "LD_SPAC:white", eq ? 0x16A34AFF : (unl ? 0x16B81AFF : 0x12261AFF), unl);
            KPR_AddText(playerid, 453.0, by + 7.5, eq ? "DIPAKAI" : (unl ? "PASANG" : "LOCK"), 2, 0.105, 0.58, 2, 0xFFFFFFFF);
        }
    }

    KPR_ShowAll(playerid);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurProg_OnClickTD(playerid, Text:clickedid);
public KajurProg_OnClickTD(playerid, Text:clickedid)
{
    if (gKPR_UIMode[playerid] == KPR_UI_NONE) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKPR_OpenTick[playerid] < 350) return 1;
        KajurProg_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurProg_OnClickPTD(playerid, PlayerText:playertextid);
public KajurProg_OnClickPTD(playerid, PlayerText:playertextid)
{
    new mode = gKPR_UIMode[playerid];
    if (mode == KPR_UI_NONE) return 0;

    if (playertextid == gKPR_BtnClose[playerid]) {
        KajurProg_CloseUI(playerid, true);
        return 1;
    }

    if (mode == KPR_UI_ONBOARD) {
        for (new s = 0; s < 5; s++) {
            if (playertextid == gKPR_BtnRow[playerid][s]) {
                KajurProg_CloseUI(playerid, true);
                switch (s) {
                    case 0: { CallLocalFunction("KajurGarkot_SetWaypointDefault", "d", playerid); ShowKajurToast(playerid, TOAST_INFO, "GPS PANDUAN #1", "Ikuti penanda GPS menuju Garasi Kota lalu tekan [ALT/N] atau /garkot!", 4500); }
                    case 1: { KajurOnb_Advance(playerid, 2); cmd_hp(playerid, ""); }
                    case 2: { SetPlayerWaypoint(playerid, "DMV Los Santos", 1081.29, -1697.27, 13.59); KajurOnb_Advance(playerid, 3); ShowKajurToast(playerid, TOAST_INFO, "GPS PANDUAN #3", "Rute DMV dipasang! Gunakan /ktp untuk cek identitas.", 4500); }
                    case 3: { SetPlayerWaypoint(playerid, gKResto_Name, gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2]); ShowKajurToast(playerid, TOAST_INFO, "GPS PANDUAN #4", sprintf("Rute %s dipasang! Makan/bayar tagihan di kasir.", gKResto_Name), 4500); }
                    case 4: { SetPlayerWaypoint(playerid, "Depot Kurir Paket", 1765.50, -1895.80, 13.56); ShowKajurToast(playerid, TOAST_INFO, "GPS PANDUAN #5", "Coba /kurir, /ojol, atau /coop untuk selesaikan misi!", 4500); }
                }
                return 1;
            }
        }
    } else if (mode == KPR_UI_PASS) {
        if (playertextid == gKPR_BtnTab[playerid][0]) { gKPR_PassTab[playerid] = 0; KPR_RenderCityPass(playerid); return 1; }
        if (playertextid == gKPR_BtnTab[playerid][1]) { gKPR_PassTab[playerid] = 1; KPR_RenderCityPass(playerid); return 1; }
        if (playertextid == gKPR_BtnPage[playerid][0]) { gKPR_PassPage[playerid] = 0; KPR_RenderCityPass(playerid); return 1; }
        if (playertextid == gKPR_BtnPage[playerid][1]) { gKPR_PassPage[playerid] = 1; KPR_RenderCityPass(playerid); return 1; }

        if (gKPR_PassTab[playerid] == 0) {
            for (new r = 0; r < 5; r++) {
                if (playertextid == gKPR_BtnRow[playerid][r]) {
                    new tIdx = (gKPR_PassPage[playerid] * 5) + r;
                    new q[256], xp = 0, tier = 1, claimed = 0;
                    mysql_format(g_iHandle, q, sizeof(q), "SELECT `xp`, `tier`, `claimed_mask` FROM `kajur_citypass` WHERE `char_id` = %d LIMIT 1", PlayerData[playerid][pID]);
                    new Cache:res = mysql_query(g_iHandle, q);
                    if (cache_num_rows() > 0) {
                        cache_get_value_name_int(0, "xp", xp);
                        cache_get_value_name_int(0, "tier", tier);
                        cache_get_value_name_int(0, "claimed_mask", claimed);
                    }
                    cache_delete(res);

                    new bit = (1 << tIdx);
                    if (tier < tIdx + 1 || (tIdx == 0 && xp < 10) || (claimed & bit)) return 1;

                    // Pre-check inventory slots & weight BEFORE claiming atomically in DB!
                    new needSlots = 0, Float:addW = 0.0;
                    if (tIdx == 0) {
                        if (!Inventory_HasItem(playerid, "Cheeseburger")) needSlots++;
                        addW += Inventory_GetItemWeight("Cheeseburger") * 2.0;
                    } else if (tIdx == 1) {
                        if (!Inventory_HasItem(playerid, "Medkit")) needSlots++;
                        if (!Inventory_HasItem(playerid, "Sprunk")) needSlots++;
                        addW += Inventory_GetItemWeight("Medkit") * 2.0 + Inventory_GetItemWeight("Sprunk") * 3.0;
                    } else if (tIdx == 4) {
                        if (!Inventory_HasItem(playerid, "Bandage")) needSlots++;
                        addW += Inventory_GetItemWeight("Bandage") * 2.0;
                    } else if (tIdx == 6) {
                        if (!Inventory_HasItem(playerid, "Medkit")) needSlots++;
                        addW += Inventory_GetItemWeight("Medkit") * 3.0;
                    }
                    if (needSlots > 0 || addW > 0.0) {
                        if (Inventory_Items(playerid) + needSlots > Inventory_GetMaxSlots(playerid) ||
                            Inventory_GetTotalWeight(playerid) + addW > Inventory_GetMaxWeight(playerid) + 0.001) {
                            ShowKajurToast(playerid, TOAST_ERROR, "TAS PENUH", "Kosongkan slot/beban tas sebelum mengklaim hadiah Tier ini (/tas)!", 4000);
                            return 1;
                        }
                    }

                    // Atomic compare-and-swap claim!
                    mysql_format(g_iHandle, q, sizeof(q),
                        "UPDATE `kajur_citypass` SET `claimed_mask` = `claimed_mask` | %d WHERE `char_id` = %d AND `tier` >= %d AND (`claimed_mask` & %d) = 0",
                        bit, PlayerData[playerid][pID], tIdx + 1, bit);
                    new Cache:u = mysql_query(g_iHandle, q);
                    new aff = cache_affected_rows();
                    cache_delete(u);
                    if (aff != 1) {
                        ShowKajurToast(playerid, TOAST_WARNING, "SUDAH DIKLAIM", "Hadiah Tier ini sudah diklaim sebelumnya.", 3500);
                        KPR_RenderCityPass(playerid);
                        return 1;
                    }

                    if (tIdx == 0) {
                        if (Inventory_Add(playerid, "Cheeseburger", 2703, 2) == -1) ShowKajurToast(playerid, TOAST_WARNING, "TAS PENUH", "Sebagian item tidak muat di tas!", 3500);
                    } else if (tIdx == 1) {
                        if (Inventory_Add(playerid, "Medkit", 11738, 2) == -1) ShowKajurToast(playerid, TOAST_WARNING, "TAS PENUH", "Medkit gagal masuk ke tas!", 3500);
                        if (Inventory_Add(playerid, "Sprunk", 1546, 3) == -1) ShowKajurToast(playerid, TOAST_WARNING, "TAS PENUH", "Sprunk gagal masuk ke tas!", 3500);
                    } else if (tIdx == 4) {
                        if (Inventory_Add(playerid, "Bandage", 1580, 2) == -1) ShowKajurToast(playerid, TOAST_WARNING, "TAS PENUH", "Bandage gagal masuk ke tas!", 3500);
                    } else if (tIdx == 6) {
                        if (Inventory_Add(playerid, "Medkit", 11738, 3) == -1) ShowKajurToast(playerid, TOAST_WARNING, "TAS PENUH", "Medkit gagal masuk ke tas!", 3500);
                    }

                    static const cashRew[10] = { 200, 0, 350, 250, 500, 600, 400, 750, 850, 1500 };
                    if (cashRew[tIdx] > 0) GiveMoney(playerid, cashRew[tIdx]);
                    SQL_SaveCharacter(playerid);

                    PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
                    ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("TIER %d DIKLAIM!", tIdx + 1), "Hadiah City Pass berhasil masuk ke karakter kamu!", 4500);
                    KPR_RenderCityPass(playerid);
                    return 1;
                }
            }
        } else {
            static const bNames[6][20] = { "WARGA MANDIRI", "OJOL PRO", "TRADER KOTA", "TIM CO-OP", "ELITE KOTA", "LEGEND GREEN LINE" };
            static const bReqTier[6] = { 1, 2, 3, 4, 7, 10 };
            for (new b = 0; b < 6; b++) {
                if (playertextid == gKPR_BtnRow[playerid][b]) {
                    new q[160], tier = 1;
                    mysql_format(g_iHandle, q, sizeof(q), "SELECT `tier` FROM `kajur_citypass` WHERE `char_id` = %d LIMIT 1", PlayerData[playerid][pID]);
                    new Cache:tr = mysql_query(g_iHandle, q);
                    if (cache_num_rows() > 0) cache_get_value_name_int(0, "tier", tier);
                    cache_delete(tr);

                    if (tier < bReqTier[b]) {
                        return SendErrorMessage(playerid, "Lencana [%s] masih terkunci! Butuh City Pass Tier %d.", bNames[b], bReqTier[b]);
                    }

                    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_citypass` SET `active_badge` = '%e' WHERE `char_id` = %d", bNames[b], PlayerData[playerid][pID]);
                    new Cache:u = mysql_query(g_iHandle, q); cache_delete(u);
                    ShowKajurToast(playerid, TOAST_SUCCESS, "LENCANA DIPASANG", sprintf("Lencana profil [%s] sekarang aktif!", bNames[b]), 3500);
                    KPR_RenderCityPass(playerid);
                    return 1;
                }
            }
        }
    }
    return 0;
}

// ========================= COMMANDS & HOOKS =========================

CMD:panduan(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid)) return 1;
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 15);
    gKPR_OpenTick[playerid] = GetTickCount();
    KPR_RenderOnboard(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

CMD:citypass(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid)) return 1;
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 15);
    gKPR_PassTab[playerid] = 0;
    gKPR_OpenTick[playerid] = GetTickCount();
    KPR_RenderCityPass(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

CMD:pass(playerid, params[]) return cmd_citypass(playerid, params);

CMD:lencana(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid)) return 1;
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 15);
    gKPR_PassTab[playerid] = 1;
    gKPR_OpenTick[playerid] = GetTickCount();
    KPR_RenderCityPass(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    new Cache:q1 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_onboarding` (\
            `char_id` INT PRIMARY KEY,\
            `step_mask` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q1);

    new Cache:q2 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_citypass` (\
            `char_id` INT PRIMARY KEY,\
            `xp` INT NOT NULL DEFAULT 0,\
            `tier` TINYINT NOT NULL DEFAULT 1,\
            `claimed_mask` INT NOT NULL DEFAULT 0,\
            `active_badge` VARCHAR(24) NOT NULL DEFAULT 'WARGA BARU',\
            `daily_xp` INT NOT NULL DEFAULT 0,\
            `daily_xp_day` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q2);

    print("[Green Line Module] Interactive Citizen Onboarding (/panduan) & Seasonal City Pass (/citypass) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKPR_UIMode[playerid] = KPR_UI_NONE;
    gKPR_TDCount[playerid] = 0;
    for (new i = 0; i < KPR_MAX_PTD; i++) gKPR_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKPR_DailyXP[playerid] = 0;
    gKPR_DailyDay[playerid] = 0;
    gKPR_DailyLoaded[playerid] = false;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurProg_CloseUI(playerid, false);
    return 1;
}
