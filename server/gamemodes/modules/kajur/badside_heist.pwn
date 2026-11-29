/*==============================================================================
    Kajur Roleplay - Multi-Role Bank/Jewelry Heist & Upgradeable Gang HQ
    Developer: hotwill
    Module: modules/kajur/badside_heist.pwn

    Features:
      - #16 Multi-Role Heist (/heist, /setheistpd):
           * 2 Targets: Vangelico Jewelry Store & LS Central Bank Vault
           * Crew Roles (Hacker + Driller + Driver), interactive 3x3 Hex-Node Hack
             Minigame TextDraw, 6s Vault Drilling, 911 MDT Dispatch Alert, 45m Global CD!
      - #17 Crew Leveling & Upgradeable Gang HQ (/ganghq, /markas, /setmarkas):
           * Street Rep XP (Lv 1-10) + 3 Permanent HQ Upgrades (Brankas, Crafting, Garasi)
           * Persisted in MySQL `kajur_gang_hq` with Rank 4+ vault withdraw protection!
==============================================================================*/

#if defined _KAJUR_HEISTHQ_INC
    #endinput
#endif
#define _KAJUR_HEISTHQ_INC

#define KBH_UI_NONE         0
#define KBH_UI_HEIST        1
#define KBH_UI_HACK         2
#define KBH_UI_GANGHQ       3
#define KBH_MAX_PTD         54

// --- #16 Multi-Role Heist State ---
static const Float:gKHst_Spots[2][3] = {
    { 1037.90, -1028.10, 32.10 }, // 0 = Vangelico Jewelry LS
    {  595.61, -1250.49, 18.29 }  // 1 = LS Central Bank Vault
};
static const gKHst_Names[2][28] = {
    "Vangelico Jewelry LS",
    "LS Central Bank Vault"
};

static bool:gKHst_Active = false;
static gKHst_SpotIdx = 0;
static gKHst_Stage = 0;         // 0=Lobby, 1=Hacking, 2=Drilling
static gKHst_Leader = INVALID_PLAYER_ID;
static gKHst_Driller = INVALID_PLAYER_ID;
static gKHst_Crew[4] = {INVALID_PLAYER_ID, ...};
static gKHst_CrewCnt = 0;
static gKHst_GlobalCD = 0;
static gKHst_MinPD = 1;

// Interactive 3x3 Hex-Node Hack state
static gKHack_TargetNode[MAX_PLAYERS] = {0, ...};
static gKHack_Step[MAX_PLAYERS] = {0, ...}; // 0..3 (4 hits to crack!)

// --- #17 Gang HQ Cache ---
static gKGHQ_PendingDir[MAX_PLAYERS] = {0, ...}; // 1=dep, 2=wdr

// --- Shared Lazy Minimalist PTD Pool (0 idle PTDs!) ---
static gKBH_UIMode[MAX_PLAYERS] = {KBH_UI_NONE, ...};
static gKBH_OpenTick[MAX_PLAYERS] = {0, ...};
static PlayerText:gKBH_TD[MAX_PLAYERS][KBH_MAX_PTD];
static gKBH_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKBH_BtnClose[MAX_PLAYERS];
static PlayerText:gKBH_BtnAct[MAX_PLAYERS][9];

// ========================= HELPERS & PTD BUILDERS =========================

static PlayerText:KBH_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKBH_TDCount[playerid] >= KBH_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKBH_TD[playerid][gKBH_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KBH_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKBH_TDCount[playerid] >= KBH_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKBH_TD[playerid][gKBH_TDCount[playerid]++] = td;
    return td;
}

static KBH_DestroyUI(playerid)
{
    for (new i = 0; i < gKBH_TDCount[playerid]; i++) {
        if (gKBH_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKBH_TD[playerid][i]);
            gKBH_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKBH_TDCount[playerid] = 0;
    gKBH_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 9; i++) gKBH_BtnAct[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

KajurHeistHQ_CloseUI(playerid, bool:cancelSel = true)
{
    if (gKBH_UIMode[playerid] == KBH_UI_NONE) return 0;
    KBH_DestroyUI(playerid);
    gKBH_UIMode[playerid] = KBH_UI_NONE;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KBH_ShowAll(playerid)
{
    KajurUI_SetModalBusy(playerid, true);
    for (new i = 0; i < gKBH_TDCount[playerid]; i++) {
        if (gKBH_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKBH_TD[playerid][i]);
    }
    return 1;
}

static KBH_FindNearHeist(playerid)
{
    for (new s = 0; s < 2; s++) {
        if (IsPlayerInRangeOfPoint(playerid, 5.0, gKHst_Spots[s][0], gKHst_Spots[s][1], gKHst_Spots[s][2])) return s;
    }
    return -1;
}

forward KajurHeist_NearSpot(playerid);
public KajurHeist_NearSpot(playerid)
{
    return (KBH_FindNearHeist(playerid) != -1) ? 1 : 0;
}

static KBH_IsInHeistCrew(playerid)
{
    for (new i = 0; i < gKHst_CrewCnt; i++) if (gKHst_Crew[i] == playerid) return 1;
    return 0;
}

static KBH_ResetHeist()
{
    gKHst_Active = false;
    gKHst_Stage = 0;
    gKHst_Leader = INVALID_PLAYER_ID;
    gKHst_Driller = INVALID_PLAYER_ID;
    gKHst_CrewCnt = 0;
    for (new i = 0; i < 4; i++) gKHst_Crew[i] = INVALID_PLAYER_ID;
    return 1;
}

// ========================= #17 GANG STREET REP EXPORT API =========================

forward KajurGangHQ_AddRep(playerid, xp);
public KajurGangHQ_AddRep(playerid, xp)
{
    if (!IsPlayerConnected(playerid) || GetFactionType(playerid) != FACTION_GANG) return 0;
    new fid = PlayerData[playerid][pFactionID];
    if (fid <= 0 || xp <= 0) return 0;

    new q[220];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_gang_hq` (`faction_id`, `rep_xp`, `hq_level`) VALUES (%d, %d, 1) \
         ON DUPLICATE KEY UPDATE `rep_xp` = `rep_xp` + %d, `hq_level` = LEAST(10, 1 + FLOOR((`rep_xp` + %d) / 250))",
        fid, xp, xp, xp);
    mysql_tquery(g_iHandle, q);
    ShowKajurToast(playerid, TOAST_SUCCESS, "STREET REP GENG", sprintf("+%d Street Rep XP untuk markas geng!", xp), 3500);
    return 1;
}

// ========================= UI 1: HEIST BRIEFING LOBBY =========================

static KBH_RenderHeistUI(playerid, spotIdx)
{
    KBH_DestroyUI(playerid);
    gKBH_UIMode[playerid] = KBH_UI_HEIST;

    KBH_AddSprite(playerid, 168.0, 122.0, 304.0, 218.0, "LD_SPAC:white", 0x07120BEA);
    KBH_AddSprite(playerid, 168.0, 122.0, 304.0,  26.0, "LD_SPAC:white", 0x2B0C14F5);
    KBH_AddSprite(playerid, 168.0, 122.0, 304.0,   2.0, "LD_SPAC:white", 0xEF4444FF);
    KBH_AddText(playerid, 178.0, 129.0, sprintf("MULTI-ROLE HEIST - %s", gKHst_Names[spotIdx]), 2, 0.15, 0.82, 1, 0xF8FAFCFF);

    gKBH_BtnClose[playerid] = KBH_AddSprite(playerid, 448.0, 127.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KBH_AddText(playerid, 457.0, 129.5, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    new pdOn = 0;
    foreach (new p : Player) if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) pdOn++;

    KBH_AddText(playerid, 180.0, 158.0, sprintf("TARGET: ~r~%s  ~w~(SAPD On-Duty: %d/%d)", gKHst_Names[spotIdx], pdOn, gKHst_MinPD), 1, 0.155, 0.82, 1, 0xE2E8F0FF);
    KBH_AddText(playerid, 180.0, 178.0, sprintf("STATUS OPERASI: %s", gKHst_Active ? "~y~TIM BERKUMPUL / BERJALAN" : "~g~SIAP DIMULAI"), 1, 0.155, 0.82, 1, 0xDCFCE7FF);
    KBH_AddText(playerid, 180.0, 198.0, sprintf("ANGGOTA TIM HEIST: ~g~~h~%d / 4  ~w~(Min 2 Crew: Hacker + Driller + Driver)", gKHst_CrewCnt), 1, 0.145, 0.78, 1, 0x86B896FF);
    KBH_AddText(playerid, 180.0, 218.0, "TAHAP: 1. Hack Panel 3x3 -> 2. Bor Brankas -> 3. Bagi Hasil & Kabur!", 1, 0.140, 0.74, 1, 0x8EFF78FF);

    // 3 Action Buttons
    gKBH_BtnAct[playerid][0] = KBH_AddSprite(playerid, 180.0, 256.0, 134.0, 28.0, "LD_SPAC:white", 0x16B81AFF, true);
    KBH_AddText(playerid, 247.0, 264.0, gKHst_Active ? "GABUNG TIM HEIST" : "BUAT TIM HEIST", 2, 0.13, 0.72, 2, 0xFFFFFFFF);

    gKBH_BtnAct[playerid][1] = KBH_AddSprite(playerid, 324.0, 256.0, 134.0, 28.0, "LD_SPAC:white", 0xDC2626FF, true);
    KBH_AddText(playerid, 391.0, 264.0, (gKHst_Stage == 1) ? "BOR BRANKAS (DRILL)" : "MULAI HACK PANEL", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    gKBH_BtnAct[playerid][2] = KBH_AddSprite(playerid, 180.0, 294.0, 278.0, 24.0, "LD_SPAC:white", 0x1E3A29FF, true);
    KBH_AddText(playerid, 319.0, 300.5, "BATALKAN / BUBARKAN TIM", 2, 0.125, 0.68, 2, 0xE2E8F0FF);

    KBH_ShowAll(playerid);
    return 1;
}

// ========================= UI 2: 3x3 INTERACTIVE HEX-NODE HACK TERMINAL =========================

static KBH_RenderHackUI(playerid)
{
    KBH_DestroyUI(playerid);
    gKBH_UIMode[playerid] = KBH_UI_HACK;

    KBH_AddSprite(playerid, 214.0, 126.0, 212.0, 218.0, "LD_SPAC:white", 0x07120BF2);
    KBH_AddSprite(playerid, 214.0, 126.0, 212.0,  24.0, "LD_SPAC:white", 0x0E2B19F8);
    KBH_AddSprite(playerid, 214.0, 126.0, 212.0,   2.0, "LD_SPAC:white", 0x22C55EFF);
    KBH_AddText(playerid, 224.0, 132.5, sprintf("TERMINAL HACK VAULT (%d/4)", gKHack_Step[playerid]), 2, 0.145, 0.80, 1, 0x4ADE80FF);

    gKBH_BtnClose[playerid] = KBH_AddSprite(playerid, 404.0, 130.0, 16.0, 15.0, "LD_SPAC:white", 0xDC2626FF, true);
    KBH_AddText(playerid, 412.0, 132.0, "X", 2, 0.14, 0.80, 2, 0xFFFFFFFF);

    KBH_AddText(playerid, 320.0, 156.0, "KLIK NODE HIJAU YANG MENYALA!", 2, 0.125, 0.68, 2, 0x8EFF78FF);

    static const hexLbls[9][4] = { "A7", "3F", "9C", "E1", "4B", "0D", "7A", "C5", "FF" };
    for (new n = 0; n < 9; n++) {
        new Float:nx = 238.0 + (float(n % 3) * 58.0);
        new Float:ny = 176.0 + (float(n / 3) * 50.0);
        new bool:isTarget = (n == gKHack_TargetNode[playerid]);
        gKBH_BtnAct[playerid][n] = KBH_AddSprite(playerid, nx, ny, 48.0, 40.0, "LD_SPAC:white", isTarget ? 0x16A34AFF : 0x0E2B19EE, true);
        KBH_AddText(playerid, nx + 24.0, ny + 12.0, hexLbls[n], 2, 0.18, 0.96, 2, isTarget ? 0xFFFFFFFF : 0x4D7C5EFF);
    }

    KBH_ShowAll(playerid);
    return 1;
}

// ========================= UI 3: UPGRADEABLE GANG HQ DASHBOARD =========================

static KBH_RenderGangHQ(playerid)
{
    KBH_DestroyUI(playerid);
    gKBH_UIMode[playerid] = KBH_UI_GANGHQ;

    new fid = PlayerData[playerid][pFactionID];
    new rep = 0, lvl = 1, vLvl = 1, cLvl = 1, gLvl = 1, hqCash = 0;
    new q[220];
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `rep_xp`, `hq_level`, `vault_lvl`, `craft_lvl`, `garage_lvl`, `hq_cash` FROM `kajur_gang_hq` WHERE `faction_id` = %d LIMIT 1", fid);
    new Cache:res = mysql_query(g_iHandle, q);
    if (cache_num_rows() == 0) {
        cache_delete(res);
        mysql_format(g_iHandle, q, sizeof(q), "INSERT IGNORE INTO `kajur_gang_hq` (`faction_id`) VALUES (%d)", fid);
        new Cache:ins = mysql_query(g_iHandle, q); cache_delete(ins);
    } else {
        cache_get_value_name_int(0, "rep_xp", rep);
        cache_get_value_name_int(0, "hq_level", lvl);
        cache_get_value_name_int(0, "vault_lvl", vLvl);
        cache_get_value_name_int(0, "craft_lvl", cLvl);
        cache_get_value_name_int(0, "garage_lvl", gLvl);
        cache_get_value_name_int(0, "hq_cash", hqCash);
        cache_delete(res);
    }

    KBH_AddSprite(playerid, 146.0, 114.0, 348.0, 244.0, "LD_SPAC:white", 0x07120BE8);
    KBH_AddSprite(playerid, 146.0, 114.0, 348.0,  26.0, "LD_SPAC:white", 0x0E2B19F2);
    KBH_AddSprite(playerid, 146.0, 114.0, 348.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KBH_AddText(playerid, 156.0, 121.0, sprintf("MARKAS GENG HQ - LEVEL %d  (STREET REP: %d XP)", lvl, rep), 2, 0.15, 0.82, 1, 0xF8FAFCFF);

    gKBH_BtnClose[playerid] = KBH_AddSprite(playerid, 470.0, 119.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KBH_AddText(playerid, 479.0, 121.5, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    // Street Rep Progress Bar
    new xpInLvl = rep % 250;
    new Float:barW = (float(xpInLvl) / 250.0) * 324.0;
    if (barW < 6.0) barW = 6.0;
    KBH_AddSprite(playerid, 158.0, 148.0, 324.0, 10.0, "LD_SPAC:white", 0x12261AFF);
    KBH_AddSprite(playerid, 158.0, 148.0, barW,  10.0, "LD_SPAC:white", 0x39FF14FF);

    new vCap = (vLvl == 1) ? 50000 : ((vLvl == 2) ? 150000 : 500000);
    KBH_AddText(playerid, 158.0, 164.0, sprintf("KAS BRANKAS MARKAS: ~g~%s / %s", FormatNumber(hqCash), FormatNumber(vCap)), 1, 0.16, 0.84, 1, 0xE2E8F0FF);

    // 3 Upgrade Cards
    static const uTitles[3][28] = { "BRANKAS MARKAS (KAPASITAS)", "MEJA CRAFTING CEPAT", "GARASI MARKAS GENG" };
    new uLvls[3], uCosts[3];
    uLvls[0] = vLvl; uLvls[1] = cLvl; uLvls[2] = gLvl;
    for (new u = 0; u < 3; u++) {
        uCosts[u] = uLvls[u] * 5000;
        new Float:uy = 186.0 + (float(u) * 38.0);
        KBH_AddSprite(playerid, 158.0, uy, 324.0, 33.0, "LD_SPAC:white", 0x0E2B19DC);
        KBH_AddText(playerid, 166.0, uy + 5.0, sprintf("%s - ~g~~h~LV %d/3", uTitles[u], uLvls[u]), 2, 0.135, 0.72, 1, 0xF8FAFCFF);
        KBH_AddText(playerid, 166.0, uy + 18.0, (uLvls[u] >= 3) ? "~g~UPGRADE MAKSIMAL TERCAPAI" : sprintf("Biaya Upgrade: %s (Kas Markas / Cash)", FormatNumber(uCosts[u])), 1, 0.125, 0.65, 1, 0x86B896FF);

        gKBH_BtnAct[playerid][u] = KBH_AddSprite(playerid, 404.0, uy + 6.0, 72.0, 21.0, "LD_SPAC:white", (uLvls[u] >= 3) ? 0x1E3A29FF : 0x16B81AFF, (uLvls[u] < 3));
        KBH_AddText(playerid, 440.0, uy + 11.0, (uLvls[u] >= 3) ? "MAX" : "UPGRADE", 2, 0.115, 0.64, 2, 0xFFFFFFFF);
    }

    // Bottom Vault Buttons
    gKBH_BtnAct[playerid][3] = KBH_AddSprite(playerid, 158.0, 314.0, 158.0, 28.0, "LD_SPAC:white", 0x16A34AFF, true);
    KBH_AddText(playerid, 237.0, 322.0, "SIMPAN KAS MARKAS", 2, 0.13, 0.72, 2, 0xFFFFFFFF);

    gKBH_BtnAct[playerid][4] = KBH_AddSprite(playerid, 324.0, 314.0, 158.0, 28.0, "LD_SPAC:white", 0x16B81AFF, true);
    KBH_AddText(playerid, 403.0, 322.0, "AMBIL KAS (RANK 4+)", 2, 0.13, 0.72, 2, 0xFFFFFFFF);

    KBH_ShowAll(playerid);
    return 1;
}

// ========================= HEIST DRILLING FINISH =========================

forward KBH_FinishVaultDrill(playerid);
public KBH_FinishVaultDrill(playerid)
{
    if (IsPlayerConnected(playerid)) {
        TogglePlayerControllable(playerid, 1);
        ClearAnimations(playerid, 1);
    }
    if (gKHst_Driller == playerid) gKHst_Driller = INVALID_PLAYER_ID;

    new sIdx = gKHst_SpotIdx;
    if (!gKHst_Active || gKHst_Stage != 2 || !IsPlayerConnected(playerid) || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || !IsPlayerInRangeOfPoint(playerid, 12.0, gKHst_Spots[sIdx][0], gKHst_Spots[sIdx][1], gKHst_Spots[sIdx][2])) {
        if (gKHst_Active && gKHst_Stage == 2) gKHst_Stage = 1;
        if (IsPlayerConnected(playerid)) SendErrorMessage(playerid, "Pengeboran brankas gagal (jarak terlalu jauh / cedera / diborgol)!");
        return 0;
    }

    new totalLoot = (sIdx == 1) ? RandomEx(5500, 9000) : RandomEx(2500, 4500);
    new nearCnt = 0;
    for (new i = 0; i < gKHst_CrewCnt; i++) {
        new pid = gKHst_Crew[i];
        if (IsPlayerConnected(pid) && !PlayerData[pid][pInjured] && !PlayerData[pid][pCuffed] && IsPlayerInRangeOfPoint(pid, 30.0, gKHst_Spots[sIdx][0], gKHst_Spots[sIdx][1], gKHst_Spots[sIdx][2])) nearCnt++;
    }
    // Enforce >= 2 split divisor so a dispersed crew cannot funnel 100% of vault payout to 1 runner
    new divCnt = (nearCnt < 2) ? 2 : nearCnt;
    new share = totalLoot / divCnt;

    for (new i = 0; i < gKHst_CrewCnt; i++) {
        new pid = gKHst_Crew[i];
        if (IsPlayerConnected(pid) && !PlayerData[pid][pInjured] && !PlayerData[pid][pCuffed] && IsPlayerInRangeOfPoint(pid, 30.0, gKHst_Spots[sIdx][0], gKHst_Spots[sIdx][1], gKHst_Spots[sIdx][2])) {
            new rDirty = Inventory_Add(pid, "Dirty Money", 1212, share);
            new rMats = Inventory_Add(pid, "Materials", 11746, 35);
            KajurGangHQ_AddRep(pid, 60);
            CallLocalFunction("KajurPass_AddXP", "dds", pid, 50, "Operasi Heist Berhasil");
            if (rDirty == -1 || rMats == -1) {
                ShowKajurToast(pid, TOAST_WARNING, "BRANKAS TERBUKA (TAS PENUH!)", "Sebagian Dirty Money / Materials gagal masuk karena kapasitas tas penuh!", 5500);
            } else {
                ShowKajurToast(pid, TOAST_SUCCESS, "BRANKAS TERBUKA!", sprintf("Bagianmu +%s Dirty Money + 35 Mats! CEPAT KABUR!", FormatNumber(share)), 5500);
            }
        }
    }
    CallLocalFunction("KajurTrade_PushSignal", "dd", 3, -5); // Market shock to KJR-COIN!
    gKHst_GlobalCD = gettime() + 2700; // 45-min global cooldown
    KBH_ResetHeist();
    return 1;
}

// ========================= GANG HQ VAULT DIALOG =========================

Dialog:KBHGangVault(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new amt = strval(inputtext);
    if (amt < 1) return SendErrorMessage(playerid, "Masukkan jumlah minimal $1.");

    new fid = PlayerData[playerid][pFactionID];
    new q[196], curCash = 0, vLvl = 1;
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `hq_cash`, `vault_lvl` FROM `kajur_gang_hq` WHERE `faction_id` = %d LIMIT 1", fid);
    new Cache:r = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) { cache_get_value_name_int(0, "hq_cash", curCash); cache_get_value_name_int(0, "vault_lvl", vLvl); }
    cache_delete(r);

    new vCap = (vLvl == 1) ? 50000 : ((vLvl == 2) ? 150000 : 500000);
    if (gKGHQ_PendingDir[playerid] == 1) {
        if (GetMoney(playerid) < amt) return SendErrorMessage(playerid, "Uang cash kamu tidak cukup.");
        if (amt > (vCap - curCash)) return SendErrorMessage(playerid, "Kapasitas Brankas Markas penuh (Maks %s).", FormatNumber(vCap));
        GiveMoney(playerid, -amt);
        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_gang_hq` SET `hq_cash` = `hq_cash` + %d WHERE `faction_id` = %d", amt, fid);
        new Cache:u = mysql_query(g_iHandle, q); cache_delete(u);
        ShowKajurToast(playerid, TOAST_SUCCESS, "KAS MARKAS", sprintf("Menyimpan +%s ke Kas Markas Geng!", FormatNumber(amt)), 3500);
    } else {
        if (PlayerData[playerid][pFactionRank] < 4) return SendErrorMessage(playerid, "Minimal Rank 4 Geng untuk menarik Kas Markas!");
        if (amt > curCash) return SendErrorMessage(playerid, "Saldo Kas Markas tidak cukup.");
        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_gang_hq` SET `hq_cash` = `hq_cash` - %d WHERE `faction_id` = %d", amt, fid);
        new Cache:u = mysql_query(g_iHandle, q); cache_delete(u);
        GiveMoney(playerid, amt);
        ShowKajurToast(playerid, TOAST_SUCCESS, "KAS MARKAS", sprintf("Menarik %s dari Kas Markas.", FormatNumber(amt)), 3500);
    }
    if (gKBH_UIMode[playerid] == KBH_UI_GANGHQ) KBH_RenderGangHQ(playerid);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurHeistHQ_OnClickTD(playerid, Text:clickedid);
public KajurHeistHQ_OnClickTD(playerid, Text:clickedid)
{
    if (gKBH_UIMode[playerid] == KBH_UI_NONE) return 0;
    if (Dialog_Opened(playerid)) return 1;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKBH_OpenTick[playerid] < 350) return 1;
        KajurHeistHQ_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurHeistHQ_OnClickPTD(playerid, PlayerText:playertextid);
public KajurHeistHQ_OnClickPTD(playerid, PlayerText:playertextid)
{
    new mode = gKBH_UIMode[playerid];
    if (mode == KBH_UI_NONE) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (playertextid == gKBH_BtnClose[playerid]) {
        KajurHeistHQ_CloseUI(playerid, true);
        return 1;
    }

    if (mode == KBH_UI_HEIST) {
        new sIdx = KBH_FindNearHeist(playerid);
        if (sIdx == -1) { KajurHeistHQ_CloseUI(playerid, true); return 1; }

        if (playertextid == gKBH_BtnAct[playerid][0]) {
            if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0)
                return SendErrorMessage(playerid, "Tidak bisa ikut Heist dalam kondisi cedera/diborgol/penjara.");
            if (gettime() < gKHst_GlobalCD) return SendErrorMessage(playerid, "Cooldown heist global masih %d menit.", (gKHst_GlobalCD - gettime()) / 60 + 1);
            if (!gKHst_Active) {
                gKHst_Active = true;
                gKHst_SpotIdx = sIdx;
                gKHst_Stage = 0;
                gKHst_Leader = playerid;
                gKHst_Driller = INVALID_PLAYER_ID;
                gKHst_Crew[0] = playerid;
                gKHst_CrewCnt = 1;
                ShowKajurToast(playerid, TOAST_SUCCESS, "TIM HEIST DIBUAT", "Ajak minimal 1 teman klik GABUNG TIM di /heist!", 4500);
            } else if (!KBH_IsInHeistCrew(playerid) && gKHst_CrewCnt < 4) {
                gKHst_Crew[gKHst_CrewCnt++] = playerid;
                ShowKajurToast(playerid, TOAST_SUCCESS, "GABUNG TIM HEIST", sprintf("Kamu bergabung ke tim heist (%d/4)!", gKHst_CrewCnt), 4000);
            }
            KBH_RenderHeistUI(playerid, sIdx);
            return 1;
        }
        if (playertextid == gKBH_BtnAct[playerid][1]) {
            if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0)
                return SendErrorMessage(playerid, "Tidak bisa menjalankan aksi Heist dalam kondisi cedera/diborgol/penjara.");
            if (!gKHst_Active || !KBH_IsInHeistCrew(playerid)) return SendErrorMessage(playerid, "Buat atau gabung tim Heist terlebih dahulu!");
            if (gKHst_CrewCnt < 2) return SendErrorMessage(playerid, "Heist multi-peran butuh minimal 2 anggota tim (Hacker + Driller/Driver)!");

            new pdOn = 0;
            foreach (new p : Player) if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) pdOn++;
            if (pdOn < gKHst_MinPD) return SendErrorMessage(playerid, "Minimal %d petugas SAPD On-Duty untuk memulai Heist!", gKHst_MinPD);

            if (gKHst_Stage == 0) {
                // Start Stage 1: Hacker 3x3 Terminal!
                CallLocalFunction("KajurDispatch_Add", "dds", 0, playerid, sprintf("ALARM PERAMPOKAN BESAR di %s!", gKHst_Names[gKHst_SpotIdx]));
                foreach (new p : Player) {
                    if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) {
                        ShowKajurToast(p, TOAST_ERROR, "ALARM HEIST KOTA!", sprintf("Perampokan terorganisir di %s! Semua unit merapat!", gKHst_Names[gKHst_SpotIdx]), 6000);
                    }
                }
                gKHack_Step[playerid] = 0;
                gKHack_TargetNode[playerid] = random(9);
                KBH_RenderHackUI(playerid);
            } else if (gKHst_Stage == 1) {
                // Stage 2: Driller!
                gKHst_Stage = 2;
                gKHst_Driller = playerid;
                KajurHeistHQ_CloseUI(playerid, true);
                TogglePlayerControllable(playerid, 0);
                ApplyAnimation(playerid, "BOMBER", "BOM_Plant_Loop", 4.1, 1, 0, 0, 0, 0, 1);
                KajurBar_Start(playerid, "MENGEBOR BRANKAS VAULT...", 6, "KBH_FinishVaultDrill");
            }
            return 1;
        }
        if (playertextid == gKBH_BtnAct[playerid][2] && gKHst_Leader == playerid) {
            KBH_ResetHeist();
            KajurHeistHQ_CloseUI(playerid, true);
            ShowKajurToast(playerid, TOAST_INFO, "TIM DIBUBARKAN", "Rencana heist dibatalkan.", 3000);
            return 1;
        }
    } else if (mode == KBH_UI_HACK) {
        for (new n = 0; n < 9; n++) {
            if (playertextid == gKBH_BtnAct[playerid][n]) {
                if (n == gKHack_TargetNode[playerid]) {
                    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                    gKHack_Step[playerid]++;
                    if (gKHack_Step[playerid] >= 4) {
                        gKHst_Stage = 1;
                        KajurHeistHQ_CloseUI(playerid, true);
                        for (new c = 0; c < gKHst_CrewCnt; c++) {
                            if (IsPlayerConnected(gKHst_Crew[c])) {
                                ShowKajurToast(gKHst_Crew[c], TOAST_SUCCESS, "KEAMANAN JEBOL!", "Panel Vault berhasil di-hack! Driller klik BOR BRANKAS di /heist!", 5000);
                            }
                        }
                    } else {
                        gKHack_TargetNode[playerid] = random(9);
                        KBH_RenderHackUI(playerid);
                    }
                } else {
                    PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
                    gKHack_Step[playerid] = 0;
                    gKHack_TargetNode[playerid] = random(9);
                    ShowKajurToast(playerid, TOAST_ERROR, "NODE SALAH!", "Firewall mereset terminal! Ulangi klik node hijau!", 3000);
                    KBH_RenderHackUI(playerid);
                }
                return 1;
            }
        }
    } else if (mode == KBH_UI_GANGHQ) {
        new fid = PlayerData[playerid][pFactionID];
        for (new u = 0; u < 3; u++) {
            if (playertextid == gKBH_BtnAct[playerid][u]) {
                if (PlayerData[playerid][pFactionRank] < 4) return SendErrorMessage(playerid, "Minimal Rank 4 Geng untuk upgrade markas!");
                static const colNames[3][14] = { "vault_lvl", "craft_lvl", "garage_lvl" };
                new q[196], curL = 1, hqCash = 0;
                mysql_format(g_iHandle, q, sizeof(q), "SELECT `%s`, `hq_cash` FROM `kajur_gang_hq` WHERE `faction_id` = %d LIMIT 1", colNames[u], fid);
                new Cache:r = mysql_query(g_iHandle, q);
                if (cache_num_rows() > 0) { cache_get_value_name_int(0, colNames[u], curL); cache_get_value_name_int(0, "hq_cash", hqCash); }
                cache_delete(r);

                if (curL >= 3) return 1;
                new cost = curL * 5000;
                if (hqCash >= cost) {
                    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_gang_hq` SET `%s` = `%s` + 1, `hq_cash` = `hq_cash` - %d WHERE `faction_id` = %d", colNames[u], colNames[u], cost, fid);
                } else if (GetMoney(playerid) >= cost) {
                    GiveMoney(playerid, -cost);
                    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_gang_hq` SET `%s` = `%s` + 1 WHERE `faction_id` = %d", colNames[u], colNames[u], fid);
                } else {
                    return SendErrorMessage(playerid, "Kas Markas & Cash kamu tidak cukup (%s)!", FormatNumber(cost));
                }
                new Cache:up = mysql_query(g_iHandle, q); cache_delete(up);
                ShowKajurToast(playerid, TOAST_SUCCESS, "MARKAS DI-UPGRADE!", sprintf("Fasilitas markas naik ke Level %d/3!", curL + 1), 4000);
                KBH_RenderGangHQ(playerid);
                return 1;
            }
        }
        if (playertextid == gKBH_BtnAct[playerid][3]) {
            gKGHQ_PendingDir[playerid] = 1;
            Dialog_Show(playerid, KBHGangVault, DIALOG_STYLE_INPUT, "Simpan Kas Markas Geng", WHITE"Cash kamu: "GREEN"%s\n"WHITE"Masukkan jumlah simpan:", "Simpan", "Batal", FormatNumber(GetMoney(playerid)));
            return 1;
        }
        if (playertextid == gKBH_BtnAct[playerid][4]) {
            gKGHQ_PendingDir[playerid] = 2;
            Dialog_Show(playerid, KBHGangVault, DIALOG_STYLE_INPUT, "Ambil Kas Markas Geng (Rank 4+)", WHITE"Masukkan jumlah penarikan:", "Tarik", "Batal");
            return 1;
        }
    }
    return 0;
}

// ========================= COMMANDS & HOOKS =========================

CMD:heist(playerid, params[])
{
    new sIdx = KBH_FindNearHeist(playerid);
    if (sIdx == -1) return SendErrorMessage(playerid, "Datangi titik target Heist (Vangelico Jewelry atau Bank Pusat LS)!");
    gKBH_OpenTick[playerid] = GetTickCount();
    KBH_RenderHeistUI(playerid, sIdx);
    SelectTextDraw(playerid, 0xEF4444FF);
    return 1;
}

CMD:setheistpd(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 6) return PermissionError(playerid);
    new m = strval(params);
    if (isnull(params) || m < 0 || m > 10) return SendSyntaxMessage(playerid, "/setheistpd [0-10 min SAPD On-Duty]");
    gKHst_MinPD = m;
    ShowKajurToast(playerid, TOAST_SUCCESS, "HEIST CONFIG", sprintf("Syarat minimal SAPD On-Duty Heist diatur ke %d.", m), 3500);
    return 1;
}

CMD:ganghq(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_GANG)
        return SendErrorMessage(playerid, "Menu Markas Geng HQ khusus anggota Faction Badside / Geng!");
    gKBH_OpenTick[playerid] = GetTickCount();
    KBH_RenderGangHQ(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

CMD:markas(playerid, params[]) return cmd_ganghq(playerid, params);

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    new Cache:q1 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_gang_hq` (\
            `faction_id` INT PRIMARY KEY,\
            `rep_xp` INT NOT NULL DEFAULT 0,\
            `hq_level` TINYINT NOT NULL DEFAULT 1,\
            `vault_lvl` TINYINT NOT NULL DEFAULT 1,\
            `craft_lvl` TINYINT NOT NULL DEFAULT 1,\
            `garage_lvl` TINYINT NOT NULL DEFAULT 1,\
            `hq_cash` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q1);

    for (new s = 0; s < 2; s++) {
        CreateDynamic3DTextLabel(sprintf("[MULTI-ROLE HEIST: %s]\n{D8F3DC}Tekan [ALT/N] atau /heist", gKHst_Names[s]),
            0xEF4444CC, gKHst_Spots[s][0], gKHst_Spots[s][1], gKHst_Spots[s][2] + 0.3, 8.0);
    }
    print("[Green Line Module] Multi-Role Bank/Jewelry Heist & Upgradeable Gang HQ loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKBH_UIMode[playerid] = KBH_UI_NONE;
    gKBH_TDCount[playerid] = 0;
    for (new i = 0; i < KBH_MAX_PTD; i++) gKBH_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurHeistHQ_CloseUI(playerid, false);
    if (gKHst_Active) {
        if (gKHst_Driller == playerid) {
            gKHst_Driller = INVALID_PLAYER_ID;
            if (gKHst_Stage == 2) {
                gKHst_Stage = 1;
                for (new c = 0; c < gKHst_CrewCnt; c++) {
                    if (gKHst_Crew[c] != playerid && IsPlayerConnected(gKHst_Crew[c])) {
                        ShowKajurToast(gKHst_Crew[c], TOAST_WARNING, "DRILLER TERPUTUS!", "Driller terputus! Crew lain tetap bisa klik BOR BRANKAS di /heist!", 4500);
                    }
                }
            }
        }
        if (gKHst_Leader == playerid) KBH_ResetHeist();
    }
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    KajurHeistHQ_CloseUI(playerid, false);
    if (gKHst_Active && gKHst_Driller == playerid) {
        TogglePlayerControllable(playerid, 1);
        gKHst_Driller = INVALID_PLAYER_ID;
        if (gKHst_Stage == 2) {
            gKHst_Stage = 1;
            for (new c = 0; c < gKHst_CrewCnt; c++) {
                if (gKHst_Crew[c] != playerid && IsPlayerConnected(gKHst_Crew[c])) {
                    ShowKajurToast(gKHst_Crew[c], TOAST_WARNING, "DRILLER TUMBANG!", "Driller tumbang saat mengebor! Crew lain bisa ambil alih BOR BRANKAS!", 4500);
                }
            }
        }
    }
    return 1;
}

hook OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (gKBH_UIMode[playerid] != KBH_UI_NONE && !Dialog_Opened(playerid)) {
        gKBH_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}
