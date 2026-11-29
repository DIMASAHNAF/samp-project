/*==============================================================================
    Kajur Roleplay - Interior Builder, PIN Home Safe, Co-Op Jobs, Kost & Gov Economy
    Developer: hotwill
    Module: modules/kajur/coop_property.pwn

    Features:
      - #10 Android-Friendly Home Interior Builder (/dekor) + 4-Digit PIN Home Safe (/brankas)
           * Visual Arrow Pad TextDraw (X/Y/Z/Rot +/-) persisted in `kajur_home_furn`
           * 3D Home Safe (2332) with PIN + Online-only Badside Raid (/bobolbrankas)
      - #11 Multi-Player Co-Op Jobs (/coop — Armored Truck Convoy & Lumberjack Crew):
           * 2-4 player squad lobby + 3-checkpoint route + +25% Co-Op Bonus + 10m CD!
      - #12 Kost-Kostan & Sewa Kamar Otomatis (/kost):
           * House owners open up to 4 rental rooms; citizens rent via Minimalist Kajur Card!
      - #15 Kas Pemerintahan & Pajak Kota Dinamis (/govpanel, /pajak):
           * Clamped Tax Rate (1-10%), Fuel Subsidy (0-30%), City Treasury & Public Audit Log!
==============================================================================*/

#if defined _KAJUR_COOPPROP_INC
    #endinput
#endif
#define _KAJUR_COOPPROP_INC

#define KCP_UI_NONE         0
#define KCP_UI_DECOR        1
#define KCP_UI_COOP         2
#define KCP_UI_KOST         3
#define KCP_UI_GOV          4
#define KCP_MAX_PTD         54

// --- #10 Home Furniture & Safe ---
#define KCP_MAX_SAFES       40
enum eKHomeSafe {
    bool:ksfUsed,
    ksfDBID,
    ksfHouseID,
    ksfOwnerCid,
    ksfPin,
    ksfCash,
    Float:ksfX,
    Float:ksfY,
    Float:ksfZ,
    ksfVW,
    ksfInt,
    ksfObj,
    Text3D:ksfLabel,
    ksfRaidCD
};
static gKSafes[KCP_MAX_SAFES][eKHomeSafe];
static gKDecor_EditObj[MAX_PLAYERS] = {INVALID_OBJECT_ID, ...};
static gKDecor_EditDBID[MAX_PLAYERS] = {0, ...};
static Float:gKDecor_Pos[MAX_PLAYERS][4];
static gKSafe_ActiveIdx[MAX_PLAYERS] = {-1, ...};
static gKSafe_RaidIdx[MAX_PLAYERS] = {-1, ...};

// --- #11 Multi-Player Co-Op Jobs ---
#define KCOOP_MAX_LOBBIES   8
enum eKCoopLobby {
    bool:kclUsed,
    kclJobType,     // 0 = Armored Convoy, 1 = Timber Crew
    kclLeader,
    kclMembers[4],
    kclCount,
    bool:kclActive,
    kclStage        // 0..2 checkpoints
};
static gKCoop[KCOOP_MAX_LOBBIES][eKCoopLobby];
static gKCoop_PlayerLobby[MAX_PLAYERS] = {-1, ...};
static gKCoop_PlayerCD[MAX_PLAYERS] = {0, ...};
static gKCoop_RowMap[MAX_PLAYERS][4];

// --- #12 Kost-Kostan ---
static gKKost_ActiveHouse[MAX_PLAYERS] = {-1, ...};

// --- #15 Dynamic Government Economy ---
static gKGov_Treasury = 250000;
static gKGov_TaxRate = 5;       // 1..10%
static gKGov_FuelSubsidy = 10;  // 0..30%
static gKGov_LastProject[64] = "Stabilisasi Ekonomi Kota";

// --- Shared Lazy Minimalist PTD Pool (0 idle PTDs!) ---
static gKCP_UIMode[MAX_PLAYERS] = {KCP_UI_NONE, ...};
static gKCP_OpenTick[MAX_PLAYERS] = {0, ...};
static PlayerText:gKCP_TD[MAX_PLAYERS][KCP_MAX_PTD];
static gKCP_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKCP_BtnClose[MAX_PLAYERS];
static PlayerText:gKCP_BtnAct[MAX_PLAYERS][10];
static PlayerText:gKCP_BtnRow[MAX_PLAYERS][4];

// ========================= GOVERNMENT ECONOMY API =========================

forward KajurGov_GetTaxRate();
public KajurGov_GetTaxRate() return gKGov_TaxRate;

forward KajurGov_GetFuelSubsidy();
public KajurGov_GetFuelSubsidy() return gKGov_FuelSubsidy;

forward KajurGov_AddTreasury(amount);
public KajurGov_AddTreasury(amount)
{
    gKGov_Treasury += amount;
    if (gKGov_Treasury < 0) gKGov_Treasury = 0;
    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_gov_economy` SET `treasury` = %d WHERE `id` = 1", gKGov_Treasury);
    mysql_tquery(g_iHandle, q);
    return 1;
}

static KCP_SaveGovEconomy()
{
    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `kajur_gov_economy` SET `treasury` = %d, `tax_rate` = %d, `fuel_subsidy` = %d, `last_project` = '%e' WHERE `id` = 1",
        gKGov_Treasury, gKGov_TaxRate, gKGov_FuelSubsidy, gKGov_LastProject);
    mysql_tquery(g_iHandle, q);
    return 1;
}

// ========================= LAZY PTD BUILDERS =========================

static PlayerText:KCP_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKCP_TDCount[playerid] >= KCP_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKCP_TD[playerid][gKCP_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KCP_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKCP_TDCount[playerid] >= KCP_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKCP_TD[playerid][gKCP_TDCount[playerid]++] = td;
    return td;
}

static KCP_DestroyUI(playerid)
{
    for (new i = 0; i < gKCP_TDCount[playerid]; i++) {
        if (gKCP_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKCP_TD[playerid][i]);
            gKCP_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKCP_TDCount[playerid] = 0;
    gKCP_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 10; i++) gKCP_BtnAct[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 4; i++) gKCP_BtnRow[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

KajurCoopProp_CloseUI(playerid, bool:cancelSel = true)
{
    if (gKCP_UIMode[playerid] == KCP_UI_NONE) return 0;
    KCP_DestroyUI(playerid);
    gKCP_UIMode[playerid] = KCP_UI_NONE;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KCP_ShowAll(playerid)
{
    KajurUI_SetModalBusy(playerid, true);
    for (new i = 0; i < gKCP_TDCount[playerid]; i++) {
        if (gKCP_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKCP_TD[playerid][i]);
    }
    return 1;
}

// ========================= SAFE HELPER =========================

static KCP_FindNearSafe(playerid)
{
    new vw = GetPlayerVirtualWorld(playerid), intr = GetPlayerInterior(playerid);
    for (new i = 0; i < KCP_MAX_SAFES; i++) {
        if (!gKSafes[i][ksfUsed] || gKSafes[i][ksfVW] != vw || gKSafes[i][ksfInt] != intr) continue;
        if (IsPlayerInRangeOfPoint(playerid, 2.8, gKSafes[i][ksfX], gKSafes[i][ksfY], gKSafes[i][ksfZ])) return i;
    }
    return -1;
}

forward KajurCoopProp_NearInteract(playerid);
public KajurCoopProp_NearInteract(playerid)
{
    if (KCP_FindNearSafe(playerid) != -1) return 1; // Home Safe
    new hid = House_Nearest(playerid);
    if (hid != -1 && HouseData[hid][houseID] > 0) {
        new q[128];
        mysql_format(g_iHandle, q, sizeof(q), "SELECT 1 FROM `kajur_kost` WHERE `house_db_id` = %d AND `active` = 1 LIMIT 1", HouseData[hid][houseID]);
        new Cache:r = mysql_query(g_iHandle, q);
        new ok = (cache_num_rows() > 0);
        cache_delete(r);
        if (ok) return 2; // Kost House
    }
    return 0;
}

// ========================= UI 1: ANDROID-FRIENDLY VISUAL ARROW DECOR EDITOR =========================

static KCP_RenderDecorPad(playerid)
{
    KCP_DestroyUI(playerid);
    gKCP_UIMode[playerid] = KCP_UI_DECOR;

    // Compact bottom-right Arrow Pad (keeps 85% of screen open to see furniture move live!)
    KCP_AddSprite(playerid, 456.0, 210.0, 166.0, 172.0, "LD_SPAC:white", 0x07120BDC);
    KCP_AddSprite(playerid, 456.0, 210.0, 166.0,  22.0, "LD_SPAC:white", 0x0E2B19EE);
    KCP_AddSprite(playerid, 456.0, 210.0, 166.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KCP_AddText(playerid, 464.0, 216.0, "EDITOR FURNITUR RUMAH", 2, 0.125, 0.68, 1, 0xF8FAFCFF);

    gKCP_BtnClose[playerid] = KCP_AddSprite(playerid, 602.0, 213.0, 16.0, 15.0, "LD_SPAC:white", 0xDC2626FF, true);
    KCP_AddText(playerid, 610.0, 215.0, "X", 2, 0.14, 0.78, 2, 0xFFFFFFFF);

    static const btnLbls[8][8] = { "X -", "X +", "Y -", "Y +", "Z -", "Z +", "ROT -", "ROT +" };
    for (new b = 0; b < 8; b++) {
        new Float:bx = 464.0 + (float(b % 2) * 78.0);
        new Float:by = 238.0 + (float(b / 2) * 26.0);
        gKCP_BtnAct[playerid][b] = KCP_AddSprite(playerid, bx, by, 72.0, 22.0, "LD_SPAC:white", 0x0E2B19E8, true);
        KCP_AddText(playerid, bx + 36.0, by + 5.5, btnLbls[b], 2, 0.13, 0.72, 2, 0x8EFF78FF);
    }

    // Bottom: SIMPAN (green) | HAPUS (red)
    gKCP_BtnAct[playerid][8] = KCP_AddSprite(playerid, 464.0, 346.0, 74.0, 24.0, "LD_SPAC:white", 0x16A34AFF, true);
    KCP_AddText(playerid, 501.0, 353.0, "SIMPAN", 2, 0.13, 0.72, 2, 0xFFFFFFFF);

    gKCP_BtnAct[playerid][9] = KCP_AddSprite(playerid, 542.0, 346.0, 72.0, 24.0, "LD_SPAC:white", 0xDC2626FF, true);
    KCP_AddText(playerid, 578.0, 353.0, "HAPUS", 2, 0.13, 0.72, 2, 0xFFFFFFFF);

    KCP_ShowAll(playerid);
    return 1;
}

// ========================= UI 2: MULTI-PLAYER CO-OP JOBS LOBBY =========================

static KCP_RenderCoopUI(playerid)
{
    KCP_DestroyUI(playerid);
    gKCP_UIMode[playerid] = KCP_UI_COOP;

    KCP_AddSprite(playerid, 148.0, 114.0, 344.0, 246.0, "LD_SPAC:white", 0x07120BE6);
    KCP_AddSprite(playerid, 148.0, 114.0, 344.0,  26.0, "LD_SPAC:white", 0x0E2B19F2);
    KCP_AddSprite(playerid, 148.0, 114.0, 344.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KCP_AddText(playerid, 158.0, 121.0, "GL CO-OP JOBS  (BONUS TIM +25%)", 2, 0.155, 0.85, 1, 0xF8FAFCFF);

    gKCP_BtnClose[playerid] = KCP_AddSprite(playerid, 468.0, 119.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KCP_AddText(playerid, 477.0, 121.5, "X", 2, 0.15, 0.85, 2, 0xFFFFFFFF);

    new myLob = gKCoop_PlayerLobby[playerid];
    if (myLob != -1 && gKCoop[myLob][kclUsed]) {
        KCP_AddText(playerid, 158.0, 148.0, sprintf("~g~LOBI AKTIF #%d: ~w~%s (%d/4 Anggota) - %s",
            myLob + 1, gKCoop[myLob][kclJobType] ? "TIM LUMBERJACK CREW" : "ARMORED SECURITY CONVOY",
            gKCoop[myLob][kclCount], gKCoop[myLob][kclActive] ? "MISI BERJALAN" : "MENUNGGU START"), 1, 0.155, 0.82, 1, 0xE2E8F0FF);
    } else {
        KCP_AddText(playerid, 158.0, 148.0, "Buat lobi Co-Op baru atau klik lobi terbuka di bawah untuk gabung:", 1, 0.15, 0.78, 1, 0x86B896FF);
    }

    for (new r = 0; r < 4; r++) gKCoop_RowMap[playerid][r] = -1;
    new shown = 0;
    for (new l = 0; l < KCOOP_MAX_LOBBIES && shown < 4; l++) {
        if (!gKCoop[l][kclUsed] || gKCoop[l][kclActive]) continue;
        if (!IsPlayerConnected(gKCoop[l][kclLeader])) { gKCoop[l][kclUsed] = false; continue; }

        gKCoop_RowMap[playerid][shown] = l;
        new Float:ry = 172.0 + (float(shown) * 34.0);
        gKCP_BtnRow[playerid][shown] = KCP_AddSprite(playerid, 158.0, ry, 324.0, 30.0, "LD_SPAC:white", 0x0E2B19EE, true);
        KCP_AddText(playerid, 166.0, ry + 8.0, sprintf("Lobi #%d - %s (Leader: %s) [%d/4]  ~g~~h~KLIK GABUNG",
            l + 1, gKCoop[l][kclJobType] ? "TIM KAYU" : "ARMORED BANK", ReturnName(gKCoop[l][kclLeader], 0), gKCoop[l][kclCount]), 1, 0.145, 0.75, 1, 0xF8FAFCFF);
        shown++;
    }
    if (shown == 0) {
        KCP_AddText(playerid, 320.0, 232.0, "Belum ada lobi terbuka. Buat tim Co-Op sekarang!", 1, 0.155, 0.80, 2, 0x4D7C5EFF);
    }

    // Bottom Action Buttons
    gKCP_BtnAct[playerid][0] = KCP_AddSprite(playerid, 158.0, 322.0, 102.0, 26.0, "LD_SPAC:white", 0x16B81AFF, true);
    KCP_AddText(playerid, 209.0, 330.0, "+ ARMORED TIM", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    gKCP_BtnAct[playerid][1] = KCP_AddSprite(playerid, 266.0, 322.0, 102.0, 26.0, "LD_SPAC:white", 0xD97706FF, true);
    KCP_AddText(playerid, 317.0, 330.0, "+ TIM KAYU", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    gKCP_BtnAct[playerid][2] = KCP_AddSprite(playerid, 374.0, 322.0, 108.0, 26.0, "LD_SPAC:white", (myLob != -1) ? 0x16A34AFF : 0x1E3A29FF, true);
    KCP_AddText(playerid, 428.0, 330.0, (myLob != -1 && !gKCoop[myLob][kclActive]) ? "MULAI MISI" : "KELUAR LOBI", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    KCP_ShowAll(playerid);
    return 1;
}

// ========================= UI 3: KOST-KOSTAN CARD =========================

static KCP_RenderKostUI(playerid, hid)
{
    KCP_DestroyUI(playerid);
    gKCP_UIMode[playerid] = KCP_UI_KOST;
    gKKost_ActiveHouse[playerid] = hid;

    new hdb = HouseData[hid][houseID];
    new q[196], active = 0, rent = 0, maxT = 2, curT = 0, bool:isTenant = false;
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `active`, `daily_rent`, `max_tenants` FROM `kajur_kost` WHERE `house_db_id` = %d LIMIT 1", hdb);
    new Cache:r1 = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) {
        cache_get_value_name_int(0, "active", active);
        cache_get_value_name_int(0, "daily_rent", rent);
        cache_get_value_name_int(0, "max_tenants", maxT);
    }
    cache_delete(r1);

    mysql_format(g_iHandle, q, sizeof(q), "SELECT COUNT(*) AS `c` FROM `kajur_kost_tenants` WHERE `house_db_id` = %d", hdb);
    new Cache:r2 = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "c", curT);
    cache_delete(r2);

    mysql_format(g_iHandle, q, sizeof(q), "SELECT 1 FROM `kajur_kost_tenants` WHERE `house_db_id` = %d AND `tenant_char_id` = %d LIMIT 1", hdb, PlayerData[playerid][pID]);
    new Cache:r3 = mysql_query(g_iHandle, q);
    isTenant = (cache_num_rows() > 0);
    cache_delete(r3);

    KCP_AddSprite(playerid, 196.0, 140.0, 248.0, 184.0, "LD_SPAC:white", 0x07120BE6);
    KCP_AddSprite(playerid, 196.0, 140.0, 248.0,  24.0, "LD_SPAC:white", 0x0E2B19F2);
    KCP_AddSprite(playerid, 196.0, 140.0, 248.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KCP_AddText(playerid, 206.0, 146.5, sprintf("INFO KOST-KOSTAN - RUMAH #%d", hdb), 2, 0.15, 0.82, 1, 0xF8FAFCFF);

    gKCP_BtnClose[playerid] = KCP_AddSprite(playerid, 422.0, 144.0, 16.0, 15.0, "LD_SPAC:white", 0xDC2626FF, true);
    KCP_AddText(playerid, 430.0, 146.0, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    KCP_AddText(playerid, 208.0, 176.0, sprintf("STATUS KOST: %s", active ? "~g~TERSEDIA UNTUK SEWA" : "~r~BELUM DIBUKA PEMILIK"), 1, 0.165, 0.85, 1, 0xE2E8F0FF);
    KCP_AddText(playerid, 208.0, 196.0, sprintf("BIAYA SEWA / HARI: ~g~%s", FormatNumber(rent)), 1, 0.165, 0.85, 1, 0xDCFCE7FF);
    KCP_AddText(playerid, 208.0, 216.0, sprintf("PENGHUNI AKTIF: ~g~~h~%d / %d Kamar", curT, maxT), 1, 0.165, 0.85, 1, 0xDCFCE7FF);
    KCP_AddText(playerid, 208.0, 236.0, sprintf("STATUS KAMU: %s", isTenant ? "~g~PENGHUNI RESMI" : "~w~Pengunjung"), 1, 0.165, 0.85, 1, 0xDCFCE7FF);

    if (House_IsOwner(playerid, hid)) {
        gKCP_BtnAct[playerid][0] = KCP_AddSprite(playerid, 208.0, 278.0, 108.0, 28.0, "LD_SPAC:white", 0x16B81AFF, true);
        KCP_AddText(playerid, 262.0, 286.0, "ATUR HARGA KOST", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

        gKCP_BtnAct[playerid][1] = KCP_AddSprite(playerid, 324.0, 278.0, 108.0, 28.0, "LD_SPAC:white", active ? 0xDC2626FF : 0x16A34AFF, true);
        KCP_AddText(playerid, 378.0, 286.0, active ? "TUTUP KOST" : "BUKA KOST", 2, 0.125, 0.70, 2, 0xFFFFFFFF);
    } else if (isTenant) {
        gKCP_BtnAct[playerid][2] = KCP_AddSprite(playerid, 208.0, 278.0, 224.0, 28.0, "LD_SPAC:white", 0xDC2626FF, true);
        KCP_AddText(playerid, 320.0, 286.0, "KELUAR DARI KOST", 2, 0.135, 0.74, 2, 0xFFFFFFFF);
    } else if (active && curT < maxT) {
        gKCP_BtnAct[playerid][2] = KCP_AddSprite(playerid, 208.0, 278.0, 224.0, 28.0, "LD_SPAC:white", 0x16A34AFF, true);
        KCP_AddText(playerid, 320.0, 286.0, sprintf("SEWA KAMAR (%s)", FormatNumber(rent)), 2, 0.135, 0.74, 2, 0xFFFFFFFF);
    }

    KCP_ShowAll(playerid);
    return 1;
}

// ========================= UI 4: GOVERNOR ECONOMY & TAX PANEL =========================

static KCP_RenderGovUI(playerid)
{
    KCP_DestroyUI(playerid);
    gKCP_UIMode[playerid] = KCP_UI_GOV;

    KCP_AddSprite(playerid, 166.0, 124.0, 308.0, 212.0, "LD_SPAC:white", 0x07120BE8);
    KCP_AddSprite(playerid, 166.0, 124.0, 308.0,  26.0, "LD_SPAC:white", 0x12261AF5);
    KCP_AddSprite(playerid, 166.0, 124.0, 308.0,   2.0, "LD_SPAC:white", 0xFBBF24FF);
    KCP_AddText(playerid, 176.0, 131.0, "PANEL KAS PEMERINTAHAN & PAJAK KOTA", 2, 0.15, 0.82, 1, 0xF8FAFCFF);

    gKCP_BtnClose[playerid] = KCP_AddSprite(playerid, 450.0, 129.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KCP_AddText(playerid, 459.0, 131.5, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    KCP_AddText(playerid, 178.0, 160.0, sprintf("SALDO KAS NEGARA: ~g~%s", FormatNumber(gKGov_Treasury)), 2, 0.175, 0.94, 1, 0xF8FAFCFF);
    KCP_AddText(playerid, 178.0, 184.0, sprintf("TARIF PAJAK KOTA: ~y~%d%%  ~w~(Batas aman: 1%% - 10%%)", gKGov_TaxRate), 1, 0.16, 0.84, 1, 0xE2E8F0FF);
    KCP_AddText(playerid, 178.0, 204.0, sprintf("SUBSIDI BENSIN SPBU: ~g~~h~%d%%  ~w~(Batas aman: 0%% - 30%%)", gKGov_FuelSubsidy), 1, 0.16, 0.84, 1, 0xE2E8F0FF);
    KCP_AddText(playerid, 178.0, 224.0, sprintf("PROYEK TERAKHIR: ~w~%s", gKGov_LastProject), 1, 0.145, 0.76, 1, 0x86B896FF);

    // Controls
    gKCP_BtnAct[playerid][0] = KCP_AddSprite(playerid, 178.0, 254.0, 66.0, 24.0, "LD_SPAC:white", 0x16B81AFF, true);
    KCP_AddText(playerid, 211.0, 261.0, "PAJAK -1%", 2, 0.115, 0.65, 2, 0xFFFFFFFF);

    gKCP_BtnAct[playerid][1] = KCP_AddSprite(playerid, 248.0, 254.0, 66.0, 24.0, "LD_SPAC:white", 0x16B81AFF, true);
    KCP_AddText(playerid, 281.0, 261.0, "PAJAK +1%", 2, 0.115, 0.65, 2, 0xFFFFFFFF);

    gKCP_BtnAct[playerid][2] = KCP_AddSprite(playerid, 326.0, 254.0, 66.0, 24.0, "LD_SPAC:white", 0x0D9488FF, true);
    KCP_AddText(playerid, 359.0, 261.0, "SUBSIDI -5%", 2, 0.11, 0.62, 2, 0xFFFFFFFF);

    gKCP_BtnAct[playerid][3] = KCP_AddSprite(playerid, 396.0, 254.0, 66.0, 24.0, "LD_SPAC:white", 0x0D9488FF, true);
    KCP_AddText(playerid, 429.0, 261.0, "SUBSIDI +5%", 2, 0.11, 0.62, 2, 0xFFFFFFFF);

    gKCP_BtnAct[playerid][4] = KCP_AddSprite(playerid, 178.0, 290.0, 284.0, 28.0, "LD_SPAC:white", 0xD97706FF, true);
    KCP_AddText(playerid, 320.0, 298.0, "CAIRKAN PROYEK / BANTUAN WARGA ($150/WARGA)", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    KCP_ShowAll(playerid);
    return 1;
}

// ========================= CO-OP MISSION ENGINE =========================

static const Float:gKCoop_ConvoyPts[3][3] = {
    { 1481.04, -1771.87, 18.80 }, // City Hall
    { 1642.20, -2238.50, 13.49 }, // LSIA
    {  595.61, -1250.49, 18.29 }  // Return to Bank
};
static const Float:gKCoop_TimberPts[3][3] = {
    { -520.20,  -505.40, 25.52 }, // Fallen Tree Zone
    { -1980.10, -2435.50, 30.62 }, // Sawmill
    {  2427.53, -2089.87, 13.55 }  // LS Yard
};

static KCoop_SetStageCP(lobIdx)
{
    new st = gKCoop[lobIdx][kclStage];
    new Float:x = gKCoop[lobIdx][kclJobType] ? gKCoop_TimberPts[st][0] : gKCoop_ConvoyPts[st][0];
    new Float:y = gKCoop[lobIdx][kclJobType] ? gKCoop_TimberPts[st][1] : gKCoop_ConvoyPts[st][1];
    new Float:z = gKCoop[lobIdx][kclJobType] ? gKCoop_TimberPts[st][2] : gKCoop_ConvoyPts[st][2];

    for (new m = 0; m < gKCoop[lobIdx][kclCount]; m++) {
        new pid = gKCoop[lobIdx][kclMembers][m];
        if (IsPlayerConnected(pid)) {
            SetPlayerCheckpoint(pid, x, y, z, 6.0);
            ShowKajurToast(pid, TOAST_INFO, sprintf("CO-OP CHECKPOINT %d/3", st + 1), "Menuju titik merah di peta bersama tim!", 4000);
        }
    }
    return 1;
}

static KCoop_RemovePlayer(playerid)
{
    new l = gKCoop_PlayerLobby[playerid];
    gKCoop_PlayerLobby[playerid] = -1;
    if (l < 0 || l >= KCOOP_MAX_LOBBIES || !gKCoop[l][kclUsed]) return 0;

    if (gKCoop[l][kclLeader] == playerid) {
        for (new m = 0; m < gKCoop[l][kclCount]; m++) {
            new pid = gKCoop[l][kclMembers][m];
            if (IsPlayerConnected(pid)) { gKCoop_PlayerLobby[pid] = -1; DisablePlayerCheckpoint(pid); }
        }
        gKCoop[l][kclUsed] = false;
        gKCoop[l][kclCount] = 0;
        gKCoop[l][kclActive] = false;
    } else {
        for (new m = 0; m < gKCoop[l][kclCount]; m++) {
            if (gKCoop[l][kclMembers][m] == playerid) {
                gKCoop[l][kclMembers][m] = gKCoop[l][kclMembers][gKCoop[l][kclCount] - 1];
                gKCoop[l][kclCount]--;
                break;
            }
        }
    }
    return 1;
}

// ========================= DIALOGS (DECOR, SAFE PIN, KOST) =========================

Dialog:KCPDecorMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new hid = House_Inside(playerid);
    if (hid == -1 || !House_IsOwner(playerid, hid)) return SendErrorMessage(playerid, "Harus berada di dalam rumah milikmu.");

    static const fModels[6] = { 1702, 1790, 2299, 1742, 2075, 2205 };
    static const fPrices[6] = { 250, 350, 300, 180, 120, 280 };
    if (listitem < 0 || listitem >= 6) return 1;
    if (GetMoney(playerid) < fPrices[listitem]) return SendErrorMessage(playerid, "Uang cash tidak cukup (%s).", FormatNumber(fPrices[listitem]));

    GiveMoney(playerid, -fPrices[listitem]);
    new Float:px, Float:py, Float:pz, Float:pa;
    GetPlayerPos(playerid, px, py, pz);
    GetPlayerFacingAngle(playerid, pa);
    px += 1.4 * floatsin(-pa, degrees);
    py += 1.4 * floatcos(-pa, degrees);

    new vw = GetPlayerVirtualWorld(playerid), intr = GetPlayerInterior(playerid);
    new obj = CreateDynamicObject(fModels[listitem], px, py, pz - 0.5, 0.0, 0.0, pa, vw, intr, -1, 40.0);

    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_home_furn` (`house_db_id`, `model`, `x`, `y`, `z`, `rz`, `vw`, `intr`) VALUES (%d, %d, %.3f, %.3f, %.3f, %.2f, %d, %d)",
        HouseData[hid][houseID], fModels[listitem], px, py, pz - 0.5, pa, vw, intr);
    new Cache:ins = mysql_query(g_iHandle, q);
    gKDecor_EditDBID[playerid] = cache_insert_id();
    cache_delete(ins);

    gKDecor_EditObj[playerid] = obj;
    gKDecor_Pos[playerid][0] = px; gKDecor_Pos[playerid][1] = py;
    gKDecor_Pos[playerid][2] = pz - 0.5; gKDecor_Pos[playerid][3] = pa;

    gKCP_OpenTick[playerid] = GetTickCount();
    KCP_RenderDecorPad(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

Dialog:KCPSafeCreatePin(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new pin = strval(inputtext);
    if (strlen(inputtext) != 4 || !IsNumeric(inputtext) || pin < 1000 || pin > 9999)
        return SendErrorMessage(playerid, "PIN Brankas harus tepat 4 digit angka (1000 - 9999)!");
    new hid = House_Inside(playerid);
    if (hid == -1 || !House_IsOwner(playerid, hid)) return SendErrorMessage(playerid, "Kamu harus berada di dalam rumah milikmu.");
    if (GetMoney(playerid) < 1500) return SendErrorMessage(playerid, "Biaya pasang Brankas PIN 3D adalah $1,500 cash.");

    new slot = -1;
    for (new i = 0; i < KCP_MAX_SAFES; i++) if (!gKSafes[i][ksfUsed]) { slot = i; break; }
    if (slot == -1) return SendErrorMessage(playerid, "Slot brankas server penuh.");

    GiveMoney(playerid, -1500);
    new Float:px, Float:py, Float:pz, Float:pa;
    GetPlayerPos(playerid, px, py, pz); GetPlayerFacingAngle(playerid, pa);
    px += 1.2 * floatsin(-pa, degrees); py += 1.2 * floatcos(-pa, degrees);
    new vw = GetPlayerVirtualWorld(playerid), intr = GetPlayerInterior(playerid);

    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_home_safes` (`house_db_id`, `owner_char_id`, `pin`, `cash`, `x`, `y`, `z`, `vw`, `intr`) VALUES (%d, %d, %d, 0, %.3f, %.3f, %.3f, %d, %d)",
        HouseData[hid][houseID], PlayerData[playerid][pID], pin, px, py, pz - 0.45, vw, intr);
    new Cache:ins = mysql_query(g_iHandle, q);
    new dbid = cache_insert_id();
    cache_delete(ins);

    gKSafes[slot][ksfUsed] = true;
    gKSafes[slot][ksfDBID] = dbid;
    gKSafes[slot][ksfHouseID] = HouseData[hid][houseID];
    gKSafes[slot][ksfOwnerCid] = PlayerData[playerid][pID];
    gKSafes[slot][ksfPin] = pin;
    gKSafes[slot][ksfCash] = 0;
    gKSafes[slot][ksfX] = px; gKSafes[slot][ksfY] = py; gKSafes[slot][ksfZ] = pz - 0.45;
    gKSafes[slot][ksfVW] = vw; gKSafes[slot][ksfInt] = intr;
    gKSafes[slot][ksfRaidCD] = 0;
    gKSafes[slot][ksfObj] = CreateDynamicObject(2332, px, py, pz - 0.45, 0.0, 0.0, pa, vw, intr, -1, 30.0);
    gKSafes[slot][ksfLabel] = CreateDynamic3DTextLabel("[BRANKAS PRIBADI PIN]\n{D8F3DC}Tekan [ALT/N] atau /brankas", 0x52FF2EEE, px, py, pz + 0.15, 5.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, vw, intr);

    ShowKajurToast(playerid, TOAST_SUCCESS, "BRANKAS TERPASANG", sprintf("Brankas PIN [%d] terpasang aman di rumahmu!", pin), 4500);
    return 1;
}

Dialog:KCPSafeEnterPin(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new idx = gKSafe_ActiveIdx[playerid];
    if (idx < 0 || idx >= KCP_MAX_SAFES || !gKSafes[idx][ksfUsed]) return 1;
    if (strval(inputtext) != gKSafes[idx][ksfPin])
        return SendErrorMessage(playerid, "PIN Brankas SALAH!");

    Dialog_Show(playerid, KCPSafeMenu, DIALOG_STYLE_LIST, sprintf("Brankas Rumah (Saldo: %s)", FormatNumber(gKSafes[idx][ksfCash])),
        GREEN"1. Simpan Uang Cash ke Brankas\n"CYAN"2. Ambil Uang Cash dari Brankas", "Pilih", "Tutup");
    return 1;
}

Dialog:KCPSafeMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new idx = gKSafe_ActiveIdx[playerid];
    if (idx < 0 || idx >= KCP_MAX_SAFES || !gKSafes[idx][ksfUsed]) return 1;

    if (listitem == 0) Dialog_Show(playerid, KCPSafeDep, DIALOG_STYLE_INPUT, "Simpan Cash ke Brankas", WHITE"Cash kamu: "GREEN"%s\n"WHITE"Masukkan jumlah simpan (maks total brankas $2,000,000):", "Simpan", "Batal", FormatNumber(GetMoney(playerid)));
    else Dialog_Show(playerid, KCPSafeWdr, DIALOG_STYLE_INPUT, "Ambil Cash dari Brankas", WHITE"Saldo Brankas: "GREEN"%s\n"WHITE"Masukkan jumlah ambil:", "Ambil", "Batal", FormatNumber(gKSafes[idx][ksfCash]));
    return 1;
}

Dialog:KCPSafeDep(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new idx = gKSafe_ActiveIdx[playerid], amt = strval(inputtext);
    if (idx < 0 || !gKSafes[idx][ksfUsed] || amt < 1 || amt > GetMoney(playerid)) return SendErrorMessage(playerid, "Jumlah tidak valid.");
    if (amt > (2000000 - gKSafes[idx][ksfCash])) return SendErrorMessage(playerid, "Kapasitas maksimal brankas adalah $2,000,000.");

    GiveMoney(playerid, -amt);
    gKSafes[idx][ksfCash] += amt;
    new q[128]; mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_home_safes` SET `cash` = %d WHERE `id` = %d", gKSafes[idx][ksfCash], gKSafes[idx][ksfDBID]);
    mysql_tquery(g_iHandle, q);
    ShowKajurToast(playerid, TOAST_SUCCESS, "BRANKAS DISIMPAN", sprintf("Menyimpan %s (Total Brankas: %s).", FormatNumber(amt), FormatNumber(gKSafes[idx][ksfCash])), 4000);
    return 1;
}

Dialog:KCPSafeWdr(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new idx = gKSafe_ActiveIdx[playerid], amt = strval(inputtext);
    if (idx < 0 || !gKSafes[idx][ksfUsed] || amt < 1 || amt > gKSafes[idx][ksfCash]) return SendErrorMessage(playerid, "Saldo brankas tidak cukup.");

    gKSafes[idx][ksfCash] -= amt;
    GiveMoney(playerid, amt);
    new q[128]; mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_home_safes` SET `cash` = %d WHERE `id` = %d", gKSafes[idx][ksfCash], gKSafes[idx][ksfDBID]);
    mysql_tquery(g_iHandle, q);
    ShowKajurToast(playerid, TOAST_SUCCESS, "BRANKAS DIAMBIL", sprintf("Mengambil %s ke dompet.", FormatNumber(amt)), 4000);
    return 1;
}

Dialog:KCPKostPrice(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new hid = gKKost_ActiveHouse[playerid];
    if (hid == -1 || !House_IsOwner(playerid, hid)) return 1;
    new rent, maxT;
    if (sscanf(inputtext, "dd", rent, maxT)) return SendSyntaxMessage(playerid, "Format: [Harga Harian] [Maks Kamar 1-4]");
    if (rent < 25 || rent > 5000 || maxT < 1 || maxT > 4) return SendErrorMessage(playerid, "Harga $25-$5,000 dan maks kamar 1-4.");

    new q[220];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_kost` (`house_db_id`, `owner_char_id`, `daily_rent`, `max_tenants`, `active`) VALUES (%d, %d, %d, %d, 1) \
         ON DUPLICATE KEY UPDATE `daily_rent` = %d, `max_tenants` = %d, `active` = 1",
        HouseData[hid][houseID], PlayerData[playerid][pID], rent, maxT, rent, maxT);
    new Cache:ins = mysql_query(g_iHandle, q); cache_delete(ins);

    ShowKajurToast(playerid, TOAST_SUCCESS, "KOST DIBUKA!", sprintf("Kost dibuka: %s/hari (Maks %d penghuni).", FormatNumber(rent), maxT), 4000);
    KCP_RenderKostUI(playerid, hid);
    return 1;
}

forward KCP_FinishSafeRaid(playerid);
public KCP_FinishSafeRaid(playerid)
{
    new idx = gKSafe_RaidIdx[playerid];
    gKSafe_RaidIdx[playerid] = -1;
    if (!IsPlayerConnected(playerid) || idx < 0 || idx >= KCP_MAX_SAFES || !gKSafes[idx][ksfUsed]) return 0;

    gKSafes[idx][ksfRaidCD] = gettime() + 1800; // 30m safe protection
    new loot = (gKSafes[idx][ksfCash] * 35) / 100;
    if (loot < 1) {
        ShowKajurToast(playerid, TOAST_WARNING, "BRANKAS KOSONG", "Brankas terbuka tapi tidak ada uang di dalamnya!", 4000);
        return 1;
    }
    if (Inventory_Add(playerid, "Dirty Money", 1212, loot) == -1) return 1;

    gKSafes[idx][ksfCash] -= loot;
    new q[128]; mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_home_safes` SET `cash` = %d WHERE `id` = %d", gKSafes[idx][ksfCash], gKSafes[idx][ksfDBID]);
    mysql_tquery(g_iHandle, q);

    ShowKajurToast(playerid, TOAST_SUCCESS, "BRANKAS DIBOBOL!", sprintf("Berhasil menggasak %s Dirty Money! Segera kabur!", FormatNumber(loot)), 5000);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurCoopProp_OnClickTD(playerid, Text:clickedid);
public KajurCoopProp_OnClickTD(playerid, Text:clickedid)
{
    if (gKCP_UIMode[playerid] == KCP_UI_NONE) return 0;
    if (Dialog_Opened(playerid)) return 1;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKCP_OpenTick[playerid] < 350) return 1;
        KajurCoopProp_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurCoopProp_OnClickPTD(playerid, PlayerText:playertextid);
public KajurCoopProp_OnClickPTD(playerid, PlayerText:playertextid)
{
    new mode = gKCP_UIMode[playerid];
    if (mode == KCP_UI_NONE) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (playertextid == gKCP_BtnClose[playerid]) {
        KajurCoopProp_CloseUI(playerid, true);
        return 1;
    }

    if (mode == KCP_UI_DECOR) {
        new obj = gKDecor_EditObj[playerid];
        if (obj == INVALID_OBJECT_ID || !IsValidDynamicObject(obj)) { KajurCoopProp_CloseUI(playerid, true); return 1; }

        new bool:moved = false;
        if (playertextid == gKCP_BtnAct[playerid][0]) { gKDecor_Pos[playerid][0] -= 0.12; moved = true; }
        else if (playertextid == gKCP_BtnAct[playerid][1]) { gKDecor_Pos[playerid][0] += 0.12; moved = true; }
        else if (playertextid == gKCP_BtnAct[playerid][2]) { gKDecor_Pos[playerid][1] -= 0.12; moved = true; }
        else if (playertextid == gKCP_BtnAct[playerid][3]) { gKDecor_Pos[playerid][1] += 0.12; moved = true; }
        else if (playertextid == gKCP_BtnAct[playerid][4]) { gKDecor_Pos[playerid][2] -= 0.08; moved = true; }
        else if (playertextid == gKCP_BtnAct[playerid][5]) { gKDecor_Pos[playerid][2] += 0.08; moved = true; }
        else if (playertextid == gKCP_BtnAct[playerid][6]) { gKDecor_Pos[playerid][3] -= 15.0; moved = true; }
        else if (playertextid == gKCP_BtnAct[playerid][7]) { gKDecor_Pos[playerid][3] += 15.0; moved = true; }

        if (moved) {
            SetDynamicObjectPos(obj, gKDecor_Pos[playerid][0], gKDecor_Pos[playerid][1], gKDecor_Pos[playerid][2]);
            SetDynamicObjectRot(obj, 0.0, 0.0, gKDecor_Pos[playerid][3]);
            Streamer_Update(playerid);
            return 1;
        }
        if (playertextid == gKCP_BtnAct[playerid][8]) {
            new q[200];
            mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_home_furn` SET `x` = %.3f, `y` = %.3f, `z` = %.3f, `rz` = %.2f WHERE `id` = %d",
                gKDecor_Pos[playerid][0], gKDecor_Pos[playerid][1], gKDecor_Pos[playerid][2], gKDecor_Pos[playerid][3], gKDecor_EditDBID[playerid]);
            mysql_tquery(g_iHandle, q);
            gKDecor_EditObj[playerid] = INVALID_OBJECT_ID;
            KajurCoopProp_CloseUI(playerid, true);
            ShowKajurToast(playerid, TOAST_SUCCESS, "FURNITUR DISIMPAN", "Posisi furnitur tersimpan permanen di rumahmu!", 3500);
            return 1;
        }
        if (playertextid == gKCP_BtnAct[playerid][9]) {
            DestroyDynamicObject(obj);
            new q[128]; mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_home_furn` WHERE `id` = %d", gKDecor_EditDBID[playerid]);
            mysql_tquery(g_iHandle, q);
            gKDecor_EditObj[playerid] = INVALID_OBJECT_ID;
            KajurCoopProp_CloseUI(playerid, true);
            ShowKajurToast(playerid, TOAST_INFO, "FURNITUR DIHAPUS", "Furnitur telah dihapus dari interior.", 3000);
            return 1;
        }
    } else if (mode == KCP_UI_COOP) {
        // Click open lobby row -> JOIN
        for (new r = 0; r < 4; r++) {
            if (playertextid == gKCP_BtnRow[playerid][r] && gKCoop_RowMap[playerid][r] != -1) {
                new l = gKCoop_RowMap[playerid][r];
                if (gKCoop_PlayerLobby[playerid] != -1) return SendErrorMessage(playerid, "Kamu sudah tergabung di lobi Co-Op.");
                if (!gKCoop[l][kclUsed] || gKCoop[l][kclActive] || gKCoop[l][kclCount] >= 4) return SendErrorMessage(playerid, "Lobi penuh atau sudah dimulai.");
                gKCoop[l][kclMembers][gKCoop[l][kclCount]++] = playerid;
                gKCoop_PlayerLobby[playerid] = l;
                ShowKajurToast(playerid, TOAST_SUCCESS, "GABUNG TIM CO-OP", sprintf("Bergabung ke Lobi #%d! Tunggu leader mulai misi.", l + 1), 4000);
                KCP_RenderCoopUI(playerid);
                return 1;
            }
        }
        // Create Armored (0) or Timber (1) lobby
        if (playertextid == gKCP_BtnAct[playerid][0] || playertextid == gKCP_BtnAct[playerid][1]) {
            if (gKCoop_PlayerLobby[playerid] != -1) return SendErrorMessage(playerid, "Kamu sudah punya lobi Co-Op aktif.");
            if (gettime() < gKCoop_PlayerCD[playerid]) return SendErrorMessage(playerid, "Cooldown Co-Op %d detik lagi.", gKCoop_PlayerCD[playerid] - gettime());
            new slot = -1;
            for (new l = 0; l < KCOOP_MAX_LOBBIES; l++) if (!gKCoop[l][kclUsed]) { slot = l; break; }
            if (slot == -1) return SendErrorMessage(playerid, "Semua slot lobi Co-Op sedang penuh.");

            gKCoop[slot][kclUsed] = true;
            gKCoop[slot][kclJobType] = (playertextid == gKCP_BtnAct[playerid][1]) ? 1 : 0;
            gKCoop[slot][kclLeader] = playerid;
            gKCoop[slot][kclMembers][0] = playerid;
            gKCoop[slot][kclCount] = 1;
            gKCoop[slot][kclActive] = false;
            gKCoop[slot][kclStage] = 0;
            gKCoop_PlayerLobby[playerid] = slot;
            ShowKajurToast(playerid, TOAST_SUCCESS, "LOBI CO-OP DIBUAT", "Ajak teman klik /coop untuk bonus +25%, lalu klik MULAI MISI!", 4500);
            KCP_RenderCoopUI(playerid);
            return 1;
        }
        if (playertextid == gKCP_BtnAct[playerid][2]) {
            new l = gKCoop_PlayerLobby[playerid];
            if (l == -1) return 1;
            if (!gKCoop[l][kclActive] && gKCoop[l][kclLeader] == playerid) {
                if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0)
                    return SendErrorMessage(playerid, "Tidak bisa memulai misi dalam kondisi cedera/diborgol/penjara.");
                gKCoop[l][kclActive] = true;
                gKCoop[l][kclStage] = 0;
                KajurCoopProp_CloseUI(playerid, true);
                KCoop_SetStageCP(l);
            } else {
                KCoop_RemovePlayer(playerid);
                ShowKajurToast(playerid, TOAST_INFO, "KELUAR CO-OP", "Kamu keluar dari lobi Co-Op.", 3000);
                KCP_RenderCoopUI(playerid);
            }
            return 1;
        }
    } else if (mode == KCP_UI_KOST) {
        new hid = gKKost_ActiveHouse[playerid];
        if (hid == -1) { KajurCoopProp_CloseUI(playerid, true); return 1; }
        new hdb = HouseData[hid][houseID];

        if (playertextid == gKCP_BtnAct[playerid][0] && House_IsOwner(playerid, hid)) {
            Dialog_Show(playerid, KCPKostPrice, DIALOG_STYLE_INPUT, "Pengaturan Kost-Kostan",
                WHITE"Masukkan harga sewa harian & jumlah kamar (1-4):\n"YELLOW"Format: [Harga $25-$5000] [Maks Kamar]\n"GREY"Contoh: 150 3", "Simpan", "Batal");
            return 1;
        }
        if (playertextid == gKCP_BtnAct[playerid][1] && House_IsOwner(playerid, hid)) {
            new q[160];
            mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_kost` SET `active` = 1 - `active` WHERE `house_db_id` = %d", hdb);
            new Cache:u = mysql_query(g_iHandle, q); cache_delete(u);
            KCP_RenderKostUI(playerid, hid);
            return 1;
        }
        if (playertextid == gKCP_BtnAct[playerid][2]) {
            new q[220];
            mysql_format(g_iHandle, q, sizeof(q), "SELECT 1 FROM `kajur_kost_tenants` WHERE `house_db_id` = %d AND `tenant_char_id` = %d LIMIT 1", hdb, PlayerData[playerid][pID]);
            new Cache:c = mysql_query(g_iHandle, q);
            new bool:isT = (cache_num_rows() > 0);
            cache_delete(c);

            if (isT) {
                mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_kost_tenants` WHERE `house_db_id` = %d AND `tenant_char_id` = %d", hdb, PlayerData[playerid][pID]);
                new Cache:d = mysql_query(g_iHandle, q); cache_delete(d);
                ShowKajurToast(playerid, TOAST_INFO, "KELUAR KOST", "Kamu resmi berhenti menyewa kamar kost ini.", 3500);
            } else {
                mysql_format(g_iHandle, q, sizeof(q), "SELECT `owner_char_id`, `daily_rent`, `max_tenants` FROM `kajur_kost` WHERE `house_db_id` = %d AND `active` = 1 LIMIT 1", hdb);
                new Cache:kr = mysql_query(g_iHandle, q);
                if (cache_num_rows() > 0) {
                    new ownCid, rent, maxT;
                    cache_get_value_name_int(0, "owner_char_id", ownCid);
                    cache_get_value_name_int(0, "daily_rent", rent);
                    cache_get_value_name_int(0, "max_tenants", maxT);
                    cache_delete(kr);

                    if (ownCid == PlayerData[playerid][pID])
                        return SendErrorMessage(playerid, "Pemilik rumah tidak perlu menyewa kamar kost sendiri.");

                    mysql_format(g_iHandle, q, sizeof(q), "SELECT COUNT(*) AS `c` FROM `kajur_kost_tenants` WHERE `house_db_id` = %d", hdb);
                    new Cache:tc = mysql_query(g_iHandle, q);
                    new curT = 0;
                    if (cache_num_rows() > 0) cache_get_value_name_int(0, "c", curT);
                    cache_delete(tc);
                    if (curT >= maxT)
                        return SendErrorMessage(playerid, "Kamar kost ini sudah penuh (%d/%d).", curT, maxT);

                    if (GetMoney(playerid) >= rent) GiveMoney(playerid, -rent);
                    else if (PlayerData[playerid][pBankMoney] >= rent) PlayerData[playerid][pBankMoney] -= rent;
                    else return SendErrorMessage(playerid, "Saldo tidak cukup untuk bayar sewa (%s).", FormatNumber(rent));

                    mysql_format(g_iHandle, q, sizeof(q), "INSERT INTO `kajur_kost_tenants` (`house_db_id`, `tenant_char_id`, `tenant_name`) VALUES (%d, %d, '%e')",
                        hdb, PlayerData[playerid][pID], ReturnName(playerid, 0));
                    new Cache:ins = mysql_query(g_iHandle, q); cache_delete(ins);

                    new bool:ownerPaid = false;
                    foreach (new o : Player) {
                        if (IsPlayerConnected(o) && PlayerData[o][pID] == ownCid) {
                            PlayerData[o][pBankMoney] += rent;
                            ShowKajurToast(o, TOAST_SUCCESS, "PENYEWA KOST BARU!", sprintf("%s menyewa kamar (+%s masuk Bank)!", ReturnName(playerid, 0), FormatNumber(rent)), 4500);
                            ownerPaid = true;
                            break;
                        }
                    }
                    if (!ownerPaid && ownCid > 0) {
                        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `characters` SET `BankMoney` = `BankMoney` + %d WHERE `ID` = %d", rent, ownCid);
                        mysql_tquery(g_iHandle, q);
                    }
                    ShowKajurToast(playerid, TOAST_SUCCESS, "SEWA KOST BERHASIL", sprintf("Kamu resmi menghuni Kost Rumah #%d!", hdb), 4000);
                } else cache_delete(kr);
            }
            KCP_RenderKostUI(playerid, hid);
            return 1;
        }
    } else if (mode == KCP_UI_GOV) {
        if (playertextid == gKCP_BtnAct[playerid][0] && gKGov_TaxRate > 1) { gKGov_TaxRate--; KCP_SaveGovEconomy(); KCP_RenderGovUI(playerid); return 1; }
        if (playertextid == gKCP_BtnAct[playerid][1] && gKGov_TaxRate < 10) { gKGov_TaxRate++; KCP_SaveGovEconomy(); KCP_RenderGovUI(playerid); return 1; }
        if (playertextid == gKCP_BtnAct[playerid][2] && gKGov_FuelSubsidy >= 5) { gKGov_FuelSubsidy -= 5; KCP_SaveGovEconomy(); KCP_RenderGovUI(playerid); return 1; }
        if (playertextid == gKCP_BtnAct[playerid][3] && gKGov_FuelSubsidy <= 25) { gKGov_FuelSubsidy += 5; KCP_SaveGovEconomy(); KCP_RenderGovUI(playerid); return 1; }
        if (playertextid == gKCP_BtnAct[playerid][4]) {
            new onlineCnt = 0;
            foreach (new p : Player) if (IsPlayerConnected(p) && IsPlayerSpawned(p)) onlineCnt++;
            new totalCost = onlineCnt * 150;
            if (totalCost < 150 || gKGov_Treasury < totalCost)
                return SendErrorMessage(playerid, "Saldo Kas Negara tidak mencukupi (Butuh %s).", FormatNumber(totalCost));

            gKGov_Treasury -= totalCost;
            format(gKGov_LastProject, sizeof(gKGov_LastProject), "Bantuan Warga oleh %s", ReturnName(playerid, 0));
            KCP_SaveGovEconomy();

            foreach (new p : Player) {
                if (IsPlayerConnected(p) && IsPlayerSpawned(p)) {
                    PlayerData[p][pBankMoney] += 150;
                    ShowKajurToast(p, TOAST_SUCCESS, "BANTUAN PEMERINTAH", "Kas Kota mencairkan stimulus +$150 ke rekening Bankmu!", 5000);
                }
            }
            KCP_RenderGovUI(playerid);
            return 1;
        }
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:dekor(playerid, params[])
{
    new hid = House_Inside(playerid);
    if (hid == -1 || !House_IsOwner(playerid, hid))
        return SendErrorMessage(playerid, "Kamu harus berada di dalam rumah milikmu untuk mendekorasi interior!");

    Dialog_Show(playerid, KCPDecorMenu, DIALOG_STYLE_LIST, "Interior Builder - Katalog Furnitur",
        WHITE"1. Sofa Modern Ruang Tamu\t"GREEN"$250\n\
        "WHITE"2. Kasur King Size\t"GREEN"$350\n\
        "WHITE"3. Meja TV & Hiburan\t"GREEN"$300\n\
        "WHITE"4. Rak Buku Minimalis\t"GREEN"$180\n\
        "WHITE"5. Lampu Berdiri Estetik\t"GREEN"$120\n\
        "WHITE"6. Meja Makan Keluarga\t"GREEN"$280", "Pasang & Atur", "Tutup");
    return 1;
}

CMD:brankas(playerid, params[])
{
    new idx = KCP_FindNearSafe(playerid);
    if (idx != -1) {
        gKSafe_ActiveIdx[playerid] = idx;
        if (gKSafes[idx][ksfOwnerCid] == PlayerData[playerid][pID]) {
            Dialog_Show(playerid, KCPSafeMenu, DIALOG_STYLE_LIST, sprintf("Brankas Rumah (Saldo: %s)", FormatNumber(gKSafes[idx][ksfCash])),
                GREEN"1. Simpan Uang Cash ke Brankas\n"CYAN"2. Ambil Uang Cash dari Brankas", "Pilih", "Tutup");
        } else {
            Dialog_Show(playerid, KCPSafeEnterPin, DIALOG_STYLE_PASSWORD, "Brankas PIN 4-Digit", WHITE"Masukkan 4 digit PIN brankas:", "Buka", "Batal");
        }
        return 1;
    }

    new hid = House_Inside(playerid);
    if (hid == -1 || !House_IsOwner(playerid, hid))
        return SendErrorMessage(playerid, "Berdiri dekat brankas atau masuk ke dalam rumah milikmu untuk memasang brankas ($1,500).");

    Dialog_Show(playerid, KCPSafeCreatePin, DIALOG_STYLE_INPUT, "Pasang Brankas PIN 3D ($1,500)",
        WHITE"Tentukan 4 digit angka PIN untuk brankas rumahmu (contoh: 4829):", "Pasang", "Batal");
    return 1;
}

CMD:bobolbrankas(playerid, params[])
{
    new idx = KCP_FindNearSafe(playerid);
    if (idx == -1) return SendErrorMessage(playerid, "Berdiri di depan brankas rumah target.");
    if (gKSafes[idx][ksfOwnerCid] == PlayerData[playerid][pID]) return SendErrorMessage(playerid, "Itu brankas milikmu sendiri!");
    if (gettime() < gKSafes[idx][ksfRaidCD]) return SendErrorMessage(playerid, "Brankas ini baru saja dibobol, coba lagi nanti.");
    if (Inventory_Count(playerid, "Lockpick") < 1) return SendErrorMessage(playerid, "Kamu butuh item Lockpick!");

    // Anti-offline-raid protection: owner must be online + min 1 SAPD On-Duty!
    new bool:ownerOn = false, pdOn = 0;
    foreach (new p : Player) {
        if (!IsPlayerConnected(p)) continue;
        if (PlayerData[p][pID] == gKSafes[idx][ksfOwnerCid]) ownerOn = true;
        if (GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) pdOn++;
    }
    if (!ownerOn) return SendErrorMessage(playerid, "Pemilik rumah sedang offline (anti offline-raid)!");
    if (pdOn < 1) return SendErrorMessage(playerid, "Minimal 1 petugas SAPD On-Duty untuk membobol brankas rumah.");

    Inventory_Remove(playerid, "Lockpick", 1);
    gKSafe_RaidIdx[playerid] = idx;
    CallLocalFunction("KajurDispatch_Add", "dds", 0, playerid, "Alarm Pembobolan Brankas Rumah!");
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && PlayerData[p][pID] == gKSafes[idx][ksfOwnerCid]) {
            ShowKajurToast(p, TOAST_ERROR, "ALARM BRANKAS RUMAH!", "Seseorang sedang membobol brankas di rumahmu!", 6000);
        }
    }
    KajurBar_Start(playerid, "MEMBOBOL PIN BRANKAS...", 5, "KCP_FinishSafeRaid");
    return 1;
}

CMD:coop(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    gKCP_OpenTick[playerid] = GetTickCount();
    KCP_RenderCoopUI(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

CMD:kost(playerid, params[])
{
    new hid = House_Inside(playerid);
    if (hid == -1) hid = House_Nearest(playerid);
    if (hid == -1 || HouseData[hid][houseID] <= 0)
        return SendErrorMessage(playerid, "Berdiri di depan pintu atau di dalam rumah untuk membuka menu Kost-Kostan!");

    gKCP_OpenTick[playerid] = GetTickCount();
    KCP_RenderKostUI(playerid, hid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

CMD:govpanel(playerid, params[])
{
    if (!(GetFactionType(playerid) == FACTION_GOV && PlayerData[playerid][pFactionRank] >= 5) && AccountData[playerid][pAdmin] < 6)
        return SendErrorMessage(playerid, "Khusus Gubernur / Pejabat Pemerintah (Rank 5+) atau Admin Lv6+.");

    gKCP_OpenTick[playerid] = GetTickCount();
    KCP_RenderGovUI(playerid);
    SelectTextDraw(playerid, 0xFBBF24FF);
    return 1;
}

CMD:pajak(playerid, params[])
{
    ShowKajurToast(playerid, TOAST_INFO, "EKONOMI KOTA GREEN LINE",
        sprintf("Pajak: %d%% - Subsidi SPBU: %d%% - Kas Negara: %s", gKGov_TaxRate, gKGov_FuelSubsidy, FormatNumber(gKGov_Treasury)), 5500);
    return 1;
}

// ========================= LOADERS & HOOKS =========================

static KCP_LoadPersistent()
{
    // Load Gov Economy
    new Cache:gRes = mysql_query(g_iHandle, "SELECT `treasury`, `tax_rate`, `fuel_subsidy`, `last_project` FROM `kajur_gov_economy` WHERE `id` = 1 LIMIT 1");
    if (cache_num_rows() == 0) {
        cache_delete(gRes);
        mysql_tquery(g_iHandle, "INSERT IGNORE INTO `kajur_gov_economy` (`id`, `treasury`, `tax_rate`, `fuel_subsidy`, `last_project`) VALUES (1, 250000, 5, 10, 'Stabilisasi Ekonomi Kota')");
    } else {
        cache_get_value_name_int(0, "treasury", gKGov_Treasury);
        cache_get_value_name_int(0, "tax_rate", gKGov_TaxRate);
        cache_get_value_name_int(0, "fuel_subsidy", gKGov_FuelSubsidy);
        cache_get_value_name(0, "last_project", gKGov_LastProject, sizeof(gKGov_LastProject));
        cache_delete(gRes);
    }

    // Load Home Furniture
    new Cache:fRes = mysql_query(g_iHandle, "SELECT `model`, `x`, `y`, `z`, `rz`, `vw`, `intr` FROM `kajur_home_furn` LIMIT 300");
    new fRows = cache_num_rows();
    for (new i = 0; i < fRows; i++) {
        new mdl, vw, intr, Float:fx, Float:fy, Float:fz, Float:frz;
        cache_get_value_name_int(i, "model", mdl);
        cache_get_value_name_float(i, "x", fx); cache_get_value_name_float(i, "y", fy);
        cache_get_value_name_float(i, "z", fz); cache_get_value_name_float(i, "rz", frz);
        cache_get_value_name_int(i, "vw", vw); cache_get_value_name_int(i, "intr", intr);
        CreateDynamicObject(mdl, fx, fy, fz, 0.0, 0.0, frz, vw, intr, -1, 40.0);
    }
    cache_delete(fRes);

    // Load Home Safes
    new Cache:sRes = mysql_query(g_iHandle, "SELECT `id`, `house_db_id`, `owner_char_id`, `pin`, `cash`, `x`, `y`, `z`, `vw`, `intr` FROM `kajur_home_safes` LIMIT 40");
    new sRows = cache_num_rows();
    for (new i = 0; i < sRows && i < KCP_MAX_SAFES; i++) {
        gKSafes[i][ksfUsed] = true;
        cache_get_value_name_int(i, "id", gKSafes[i][ksfDBID]);
        cache_get_value_name_int(i, "house_db_id", gKSafes[i][ksfHouseID]);
        cache_get_value_name_int(i, "owner_char_id", gKSafes[i][ksfOwnerCid]);
        cache_get_value_name_int(i, "pin", gKSafes[i][ksfPin]);
        cache_get_value_name_int(i, "cash", gKSafes[i][ksfCash]);
        cache_get_value_name_float(i, "x", gKSafes[i][ksfX]);
        cache_get_value_name_float(i, "y", gKSafes[i][ksfY]);
        cache_get_value_name_float(i, "z", gKSafes[i][ksfZ]);
        cache_get_value_name_int(i, "vw", gKSafes[i][ksfVW]);
        cache_get_value_name_int(i, "intr", gKSafes[i][ksfInt]);
        gKSafes[i][ksfRaidCD] = 0;
        gKSafes[i][ksfObj] = CreateDynamicObject(2332, gKSafes[i][ksfX], gKSafes[i][ksfY], gKSafes[i][ksfZ], 0.0, 0.0, 0.0, gKSafes[i][ksfVW], gKSafes[i][ksfInt], -1, 30.0);
        gKSafes[i][ksfLabel] = CreateDynamic3DTextLabel("[BRANKAS PRIBADI PIN]\n{D8F3DC}Tekan [ALT/N] atau /brankas", 0x52FF2EEE,
            gKSafes[i][ksfX], gKSafes[i][ksfY], gKSafes[i][ksfZ] + 0.60, 5.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, gKSafes[i][ksfVW], gKSafes[i][ksfInt]);
    }
    cache_delete(sRes);
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    new Cache:q1 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_home_furn` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `house_db_id` INT NOT NULL,\
            `model` INT NOT NULL,\
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `rz` FLOAT NOT NULL,\
            `vw` INT NOT NULL DEFAULT 0, `intr` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q1);

    new Cache:q2 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_home_safes` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `house_db_id` INT NOT NULL,\
            `owner_char_id` INT NOT NULL,\
            `pin` INT NOT NULL DEFAULT 1234,\
            `cash` INT NOT NULL DEFAULT 0,\
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,\
            `vw` INT NOT NULL DEFAULT 0, `intr` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q2);

    new Cache:q3 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_kost` (\
            `house_db_id` INT PRIMARY KEY,\
            `owner_char_id` INT NOT NULL,\
            `daily_rent` INT NOT NULL DEFAULT 100,\
            `max_tenants` TINYINT NOT NULL DEFAULT 2,\
            `active` TINYINT NOT NULL DEFAULT 1\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q3);

    new Cache:q4 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_kost_tenants` (\
            `house_db_id` INT NOT NULL,\
            `tenant_char_id` INT NOT NULL,\
            `tenant_name` VARCHAR(24) NOT NULL,\
            PRIMARY KEY (`house_db_id`, `tenant_char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q4);

    new Cache:q5 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_gov_economy` (\
            `id` INT PRIMARY KEY,\
            `treasury` INT NOT NULL DEFAULT 250000,\
            `tax_rate` TINYINT NOT NULL DEFAULT 5,\
            `fuel_subsidy` TINYINT NOT NULL DEFAULT 10,\
            `last_project` VARCHAR(64) NOT NULL DEFAULT 'Stabilisasi Ekonomi Kota'\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q5);

    for (new i = 0; i < KCP_MAX_SAFES; i++) gKSafes[i][ksfUsed] = false;
    for (new l = 0; l < KCOOP_MAX_LOBBIES; l++) gKCoop[l][kclUsed] = false;
    KCP_LoadPersistent();
    print("[Green Line Module] Interior Builder, PIN Home Safe, Co-Op Jobs, Kost & Gov Tax Panel loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKCP_UIMode[playerid] = KCP_UI_NONE;
    gKCP_TDCount[playerid] = 0;
    for (new i = 0; i < KCP_MAX_PTD; i++) gKCP_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKDecor_EditObj[playerid] = INVALID_OBJECT_ID;
    gKCoop_PlayerLobby[playerid] = -1;
    gKSafe_ActiveIdx[playerid] = -1;
    gKSafe_RaidIdx[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurCoopProp_CloseUI(playerid, false);
    KCoop_RemovePlayer(playerid);
    return 1;
}

hook OnPlayerEnterCheckpoint(playerid)
{
    new l = gKCoop_PlayerLobby[playerid];
    if (l != -1 && gKCoop[l][kclUsed] && gKCoop[l][kclActive] && gKCoop[l][kclLeader] == playerid) {
        new st = gKCoop[l][kclStage];
        new Float:cx = gKCoop[l][kclJobType] ? gKCoop_TimberPts[st][0] : gKCoop_ConvoyPts[st][0];
        new Float:cy = gKCoop[l][kclJobType] ? gKCoop_TimberPts[st][1] : gKCoop_ConvoyPts[st][1];
        new Float:cz = gKCoop[l][kclJobType] ? gKCoop_TimberPts[st][2] : gKCoop_ConvoyPts[st][2];

        if (IsPlayerInRangeOfPoint(playerid, 10.0, cx, cy, cz)) {
            if (st < 2) {
                gKCoop[l][kclStage]++;
                KCoop_SetStageCP(l);
            } else {
                // Complete mission & reward all teammates within 45m (anti-AFK/farm!)
                new nearCount = 0;
                for (new m = 0; m < gKCoop[l][kclCount]; m++) {
                    new pid = gKCoop[l][kclMembers][m];
                    if (IsPlayerConnected(pid) && IsPlayerInRangeOfPoint(pid, 45.0, cx, cy, cz)) nearCount++;
                }
                new basePay = gKCoop[l][kclJobType] ? 280 : 340;
                new finalPay = (nearCount >= 2) ? ((basePay * 125) / 100) : basePay; // +25% Co-Op Bonus!

                for (new m = 0; m < gKCoop[l][kclCount]; m++) {
                    new pid = gKCoop[l][kclMembers][m];
                    if (IsPlayerConnected(pid)) {
                        DisablePlayerCheckpoint(pid);
                        gKCoop_PlayerLobby[pid] = -1;
                        gKCoop_PlayerCD[pid] = gettime() + 600; // 10 min CD
                        if (IsPlayerInRangeOfPoint(pid, 45.0, cx, cy, cz)) {
                            GiveMoney(pid, finalPay);
                            CallLocalFunction("KajurPass_AddXP", "dds", pid, 40, "Misi Co-Op Tim Selesai");
                            CallLocalFunction("KajurOnb_Advance", "dd", pid, 5);
                            ShowKajurToast(pid, TOAST_SUCCESS, "MISI CO-OP SELESAI!",
                                sprintf("Upah +%s %s (+40 Pass XP)!", FormatNumber(finalPay), (nearCount >= 2) ? "(Bonus Tim +25%)" : ""), 5000);
                        }
                    }
                }
                gKCoop[l][kclUsed] = false;
                gKCoop[l][kclActive] = false;
                gKCoop[l][kclCount] = 0;
            }
        }
    }
    return 1;
}

hook OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (gKCP_UIMode[playerid] != KCP_UI_NONE && !Dialog_Opened(playerid)) {
        gKCP_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}
