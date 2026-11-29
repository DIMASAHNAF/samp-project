/*==============================================================================
    Kajur Roleplay - Commercial Marine Diver & Kajur Legal Pawnshop Exchange
    Developer: hotwill
    Module: modules/kajur/diver_pawnshop.pwn

    Features:
      - #1 Commercial Marine Diver & Underwater Salvage (/diverjob, /selam, /salvage):
           * Mapped Marine Salvage Dock (Santa Maria / Verona Dock) with Crane,
             Container, 3D Neon Sign, Floodlights & Captain Actor!
           * Equips Diver Costume (Skin 97, restores original skin cleanly!),
             3D Diving Goggles (19022, slot 5) & 3D Scuba Oxygen Tank (19816, slot 6)!
           * Spawns free Work Dinghy (473) -> 5 random ocean wreck zones
           * Real-Time Kajur Oxygen Bar HUD (100%->0% underwater, auto-refills at surface)
           * 5 Glowing 3D Underwater Salvage Nodes per zone -> collects real items:
             Botol Plastik, Botol Kaca Bekas, Metal Scrap, Kabel Tembaga, Barang Antik Laut!
           * Loop smoothly to next ocean zone OR return to dock (+$50 bonus)!
      - #2 Kajur Legal Pawnshop & Recycle Exchange (/pawnshop, /olahscrap, /minumwine):
           * 1 Legal Private Business Licensed by Los Santos Government (El Corona / Idlewood)
             with full 3D Storefront Mapping, Neon License Sign, Safe, Crates & Cashier Actor!
           * Live MySQL Stock (`kajur_pawnshop_stock`) + Realistic Bid/Ask Price Spread
             (Sell to Pawnshop < Buy from Pawnshop -> 0 infinite money abuse + sparks P2P RP!)
           * Dynamic City Tax (KajurGov_GetTaxRate, default 5%) automatically routed to
             Government Treasury (`KajurGov_AddTreasury`)!
           * 3-Tab Minimalist Kajur TextDraw UI:
               Tab 1: JUAL BARANG (instant payout + increases shop warehouse stock)
               Tab 2: BELI STOK (buy from real warehouse stock at retail price)
               Tab 3: DAUR ULANG LEGAL (3x Botol Kaca -> Botol Wine, 5x Botol Plastik -> $90,
                      Mechanic-only Metal Scrap / Kabel Tembaga -> Component!)
==============================================================================*/

#if defined _KAJUR_DIVERPAWN_INC
    #endinput
#endif
#define _KAJUR_DIVERPAWN_INC

// --- MARINE SALVAGE DOCK COORDS (Santa Maria / Verona Harbor) ---
#define KDIV_DOCK_X             715.20
#define KDIV_DOCK_Y             -1698.40
#define KDIV_DOCK_Z             2.45
#define KDIV_BOAT_SX            724.00
#define KDIV_BOAT_SY            -1706.50
#define KDIV_BOAT_SZ            0.25
#define KDIV_BOAT_SA            180.0

#define KDIV_MASK_SLOT          5
#define KDIV_TANK_SLOT          6
#define KDIV_ZONE_COUNT         5
#define KDIV_NODES_PER_ZONE     5

// --- KAJUR LEGAL PAWNSHOP COORDS (El Corona / Idlewood Commercial Strip) ---
#define KPAWN_X                 1832.50
#define KPAWN_Y                 -1842.00
#define KPAWN_Z                 13.58
#define KPAWN_ITEM_COUNT        5
#define KPAWN_MAX_PTD           64

// Underwater Salvage Zones (5 open-ocean LS reef & shipwreck zones)
enum eKDivZone {
    kdzName[32],
    Float:kdzX,
    Float:kdzY,
    Float:kdzZ
};
static const gKDiv_Zones[KDIV_ZONE_COUNT][eKDivZone] = {
    { "Santa Maria Reef Wreck",   240.00, -2140.00, -10.50 },
    { "Verona Trench Cargo",      780.00, -2120.00, -11.50 },
    { "LSIA Seafloor Salvage",   1490.00, -2880.00, -10.00 },
    { "Ocean Docks Shipwreck",   2650.00, -2740.00, -11.00 },
    { "East Beach Sunken Barge", 3060.00, -1820.00, -10.50 }
};

// Offsets of the 5 underwater salvage nodes around zone center
static const Float:gKDiv_NodeOff[KDIV_NODES_PER_ZONE][2] = {
    {   0.0,   0.0 },
    {  11.0,   6.0 },
    { -10.0,   8.0 },
    {   8.0, -11.0 },
    { -11.0,  -9.0 }
};

// Legal Pawnshop Catalog (Strict Sell < Buy Bid/Ask Spread!)
enum eKPawnItem {
    kpiKey[20],
    kpiName[24],
    kpiModel,
    kpiSellPrice,   // Player sells TO Pawnshop (lower)
    kpiBuyPrice,    // Player buys FROM Pawnshop (higher -> zero infinite money loop!)
    kpiMinStock,
    kpiDesc[40]
};
static const gKPawn_Items[KPAWN_ITEM_COUNT][eKPawnItem] = {
    { "plastic_bottle", "Botol Plastik",     1484,  12,  22, 12, "Olah 5x jadi Paket Daur Ulang ($90)" },
    { "glass_bottle",   "Botol Kaca Bekas",  1486,  18,  32, 12, "Olah 3x + $15 jadi Botol Wine Legal" },
    { "metal_scrap",    "Metal Scrap",       1279,  28,  50, 10, "Mekanik->Component / Geng->Materials" },
    { "copper_wire",    "Kabel Tembaga",    19816,  35,  60,  8, "Mekanik->20 Component / Elektronik" },
    { "sea_antique",    "Barang Antik Laut",19042, 160, 275,  2, "Koleksi langka & gadai bernilai tinggi" }
};
static gKPawn_Stock[KPAWN_ITEM_COUNT] = { 12, 12, 10, 8, 2 };

// --- PER-PLAYER MARINE DIVER STATE ---
static bool:gKDiv_OnDuty[MAX_PLAYERS] = {false, ...};
static gKDiv_OrigSkin[MAX_PLAYERS] = {0, ...};
static gKDiv_BoatVeh[MAX_PLAYERS] = {INVALID_VEHICLE_ID, ...};

forward KajurDiver_OwnsVeh(vehid);
public KajurDiver_OwnsVeh(vehid)
{
    if (vehid < 1 || vehid >= MAX_VEHICLES) return 0;
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && gKDiv_BoatVeh[p] == vehid) return 1;
    }
    return 0;
}
static gKDiv_ZoneIdx[MAX_PLAYERS] = {-1, ...};
static gKDiv_LastZone[MAX_PLAYERS] = {-1, ...};
static gKDiv_ZonesDone[MAX_PLAYERS] = {0, ...};
static bool:gKDiv_NodeDone[MAX_PLAYERS][KDIV_NODES_PER_ZONE];
static gKDiv_NodeObj[MAX_PLAYERS][KDIV_NODES_PER_ZONE];
static gKDiv_BuoyObj[MAX_PLAYERS] = {INVALID_OBJECT_ID, ...};
static gKDiv_PickNode[MAX_PLAYERS] = {-1, ...};
static bool:gKDiv_Busy[MAX_PLAYERS] = {false, ...};
static gKDiv_Oxygen[MAX_PLAYERS] = {100, ...};
static gKDiv_Cooldown[MAX_PLAYERS] = {0, ...};
static PlayerText:gKDiv_OxyBg[MAX_PLAYERS];
static PlayerText:gKDiv_OxyBar[MAX_PLAYERS];
static PlayerText:gKDiv_OxyTxt[MAX_PLAYERS];

// --- PER-PLAYER PAWNSHOP 3-TAB UI STATE (0 idle PTDs!) ---
static bool:gKPawn_Open[MAX_PLAYERS] = {false, ...};
static gKPawn_OpenTick[MAX_PLAYERS] = {0, ...};
static gKPawn_Tab[MAX_PLAYERS] = {0, ...}; // 0=Jual, 1=Beli, 2=Daur Ulang Legal
static PlayerText:gKPawn_TD[MAX_PLAYERS][KPAWN_MAX_PTD];
static gKPawn_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKPawn_BtnClose[MAX_PLAYERS];
static PlayerText:gKPawn_BtnTab[MAX_PLAYERS][3];
static PlayerText:gKPawn_BtnRow1[MAX_PLAYERS][KPAWN_ITEM_COUNT];
static PlayerText:gKPawn_BtnRow2[MAX_PLAYERS][KPAWN_ITEM_COUNT];

static gKDP_Timer = -1;

// ========================= MYSQL STOCK HELPERS =========================

static KPawn_LoadStock()
{
    for (new i = 0; i < KPAWN_ITEM_COUNT; i++) {
        new q[220];
        mysql_format(g_iHandle, q, sizeof(q),
            "INSERT IGNORE INTO `kajur_pawnshop_stock` (`item_key`, `item_name`, `stock`) VALUES ('%e', '%e', %d)",
            gKPawn_Items[i][kpiKey], gKPawn_Items[i][kpiName], gKPawn_Items[i][kpiMinStock]);
        new Cache:ins = mysql_query(g_iHandle, q);
        cache_delete(ins);
    }

    new Cache:res = mysql_query(g_iHandle, "SELECT `item_key`, `stock` FROM `kajur_pawnshop_stock`");
    new rows = cache_num_rows();
    for (new r = 0; r < rows; r++) {
        new k[20], st;
        cache_get_value_name(r, "item_key", k, sizeof(k));
        cache_get_value_name_int(r, "stock", st);
        for (new i = 0; i < KPAWN_ITEM_COUNT; i++) {
            if (!strcmp(gKPawn_Items[i][kpiKey], k, true)) {
                gKPawn_Stock[i] = (st < gKPawn_Items[i][kpiMinStock]) ? gKPawn_Items[i][kpiMinStock] : st;
                break;
            }
        }
    }
    cache_delete(res);
    return 1;
}

static KPawn_SaveStockItem(idx)
{
    if (idx < 0 || idx >= KPAWN_ITEM_COUNT) return 0;
    new q[160];
    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `kajur_pawnshop_stock` SET `stock` = %d WHERE `item_key` = '%e'",
        gKPawn_Stock[idx], gKPawn_Items[idx][kpiKey]);
    mysql_tquery(g_iHandle, q);
    return 1;
}

static KPawn_GetTaxPercent()
{
    new rate = CallLocalFunction("KajurGov_GetTaxRate", "");
    if (rate < 1 || rate > 10) rate = 5;
    return rate;
}

// ========================= PART A: MARINE DIVER ENGINE =========================

static KDiv_HideOxyHUD(playerid)
{
    if (gKDiv_OxyBg[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKDiv_OxyBg[playerid]);  gKDiv_OxyBg[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDiv_OxyBar[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKDiv_OxyBar[playerid]); gKDiv_OxyBar[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDiv_OxyTxt[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKDiv_OxyTxt[playerid]); gKDiv_OxyTxt[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    return 1;
}

static KDiv_UpdateOxyHUD(playerid)
{
    new oxy = gKDiv_Oxygen[playerid];
    if (oxy < 0) oxy = 0;
    if (oxy > 100) oxy = 100;

    if (gKDiv_OxyBg[playerid] == PlayerText:INVALID_TEXT_DRAW) {
        gKDiv_OxyBg[playerid] = CreatePlayerTextDraw(playerid, 250.0, 386.0, "LD_SPAC:white");
        PlayerTextDrawFont(playerid, gKDiv_OxyBg[playerid], 4);
        PlayerTextDrawTextSize(playerid, gKDiv_OxyBg[playerid], 140.0, 26.0);
        PlayerTextDrawColor(playerid, gKDiv_OxyBg[playerid], 0x07120BE2);
        PlayerTextDrawShow(playerid, gKDiv_OxyBg[playerid]);
    }
    if (gKDiv_OxyBar[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(playerid, gKDiv_OxyBar[playerid]);
    new Float:bw = (float(oxy) / 100.0) * 130.0;
    if (bw < 3.0) bw = 3.0;
    gKDiv_OxyBar[playerid] = CreatePlayerTextDraw(playerid, 255.0, 403.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKDiv_OxyBar[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKDiv_OxyBar[playerid], bw, 5.0);
    PlayerTextDrawColor(playerid, gKDiv_OxyBar[playerid], (oxy <= 25) ? 0xEF4444FF : 0x52FF2EFF);
    PlayerTextDrawShow(playerid, gKDiv_OxyBar[playerid]);

    new txt[56];
    format(txt, sizeof(txt), (oxy <= 25) ? "~r~OKSIGEN KRITIS: %d%%" : "~g~~h~TABUNG OKSIGEN: ~w~%d%%", oxy);
    if (gKDiv_OxyTxt[playerid] == PlayerText:INVALID_TEXT_DRAW) {
        gKDiv_OxyTxt[playerid] = CreatePlayerTextDraw(playerid, 320.0, 389.0, txt);
        PlayerTextDrawFont(playerid, gKDiv_OxyTxt[playerid], 2);
        PlayerTextDrawLetterSize(playerid, gKDiv_OxyTxt[playerid], 0.135, 0.72);
        PlayerTextDrawAlignment(playerid, gKDiv_OxyTxt[playerid], 2);
        PlayerTextDrawColor(playerid, gKDiv_OxyTxt[playerid], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKDiv_OxyTxt[playerid], 0);
        PlayerTextDrawSetShadow(playerid, gKDiv_OxyTxt[playerid], 0);
        PlayerTextDrawShow(playerid, gKDiv_OxyTxt[playerid]);
    } else {
        PlayerTextDrawSetString(playerid, gKDiv_OxyTxt[playerid], txt);
    }
    return 1;
}

static KDiv_DestroyZoneNodes(playerid)
{
    for (new i = 0; i < KDIV_NODES_PER_ZONE; i++) {
        if (gKDiv_NodeObj[playerid][i] != INVALID_OBJECT_ID && IsValidDynamicObject(gKDiv_NodeObj[playerid][i])) {
            DestroyDynamicObject(gKDiv_NodeObj[playerid][i]);
        }
        gKDiv_NodeObj[playerid][i] = INVALID_OBJECT_ID;
        gKDiv_NodeDone[playerid][i] = false;
    }
    if (gKDiv_BuoyObj[playerid] != INVALID_OBJECT_ID && IsValidDynamicObject(gKDiv_BuoyObj[playerid])) {
        DestroyDynamicObject(gKDiv_BuoyObj[playerid]);
    }
    gKDiv_BuoyObj[playerid] = INVALID_OBJECT_ID;
    return 1;
}

static KDiv_AssignZone(playerid)
{
    KDiv_DestroyZoneNodes(playerid);
    new z = random(KDIV_ZONE_COUNT);
    if (z == gKDiv_LastZone[playerid]) z = (z + 1) % KDIV_ZONE_COUNT;
    gKDiv_ZoneIdx[playerid] = z;
    gKDiv_LastZone[playerid] = z;

    new Float:cx = gKDiv_Zones[z][kdzX], Float:cy = gKDiv_Zones[z][kdzY], Float:cz = gKDiv_Zones[z][kdzZ];
    // Floating surface marker buoy so diver spots the wreck easily from the boat!
    gKDiv_BuoyObj[playerid] = CreateDynamicObject(1237, cx, cy, 0.05, 0.0, 0.0, 0.0, 0, 0, playerid, 220.0);

    static const nodeMdls[KDIV_NODES_PER_ZONE] = { 964, 1227, 1558, 1225, 964 };
    for (new i = 0; i < KDIV_NODES_PER_ZONE; i++) {
        gKDiv_NodeDone[playerid][i] = false;
        gKDiv_NodeObj[playerid][i] = CreateDynamicObject(nodeMdls[i],
            cx + gKDiv_NodeOff[i][0], cy + gKDiv_NodeOff[i][1], cz, 0.0, 0.0, float(random(360)), 0, 0, playerid, 180.0);
    }
    Streamer_Update(playerid);

    SetPlayerCheckpoint(playerid, cx, cy, 0.5, 10.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "ZONA SELAM BARU",
        sprintf("Menuju %s! Parkir perahu, menyelam, lalu [ALT/N] pada 5 peti salvage 3D!", gKDiv_Zones[z][kdzName]), 5500);
    return 1;
}

static KDiv_FindNearNode(playerid)
{
    if (!gKDiv_OnDuty[playerid] || gKDiv_Busy[playerid] || gKDiv_ZoneIdx[playerid] == -1) return -1;
    if (IsPlayerInAnyVehicle(playerid)) return -1;
    new z = gKDiv_ZoneIdx[playerid];
    new Float:cx = gKDiv_Zones[z][kdzX], Float:cy = gKDiv_Zones[z][kdzY], Float:cz = gKDiv_Zones[z][kdzZ];
    for (new i = 0; i < KDIV_NODES_PER_ZONE; i++) {
        if (gKDiv_NodeDone[playerid][i]) continue;
        if (IsPlayerInRangeOfPoint(playerid, 4.2, cx + gKDiv_NodeOff[i][0], cy + gKDiv_NodeOff[i][1], cz))
            return i;
    }
    return -1;
}

static KDiv_EndShift(playerid, bool:withBonus)
{
    KDiv_DestroyZoneNodes(playerid);
    KDiv_HideOxyHUD(playerid);

    if (gKDiv_BoatVeh[playerid] != INVALID_VEHICLE_ID && IsValidVehicle(gKDiv_BoatVeh[playerid])) {
        DestroyVehicle(gKDiv_BoatVeh[playerid]);
    }
    gKDiv_BoatVeh[playerid] = INVALID_VEHICLE_ID;

    new doneZones = gKDiv_ZonesDone[playerid];
    new origSkin = gKDiv_OrigSkin[playerid];
    gKDiv_OnDuty[playerid] = false;
    gKDiv_ZoneIdx[playerid] = -1;
    gKDiv_ZonesDone[playerid] = 0;
    gKDiv_Busy[playerid] = false;
    gKDiv_Oxygen[playerid] = 100;

    if (IsPlayerConnected(playerid)) {
        if (IsPlayerAttachedObjectSlotUsed(playerid, KDIV_MASK_SLOT)) RemovePlayerAttachedObject(playerid, KDIV_MASK_SLOT);
        if (IsPlayerAttachedObjectSlotUsed(playerid, KDIV_TANK_SLOT)) RemovePlayerAttachedObject(playerid, KDIV_TANK_SLOT);
        if (origSkin > 0) SetPlayerSkinEx(playerid, origSkin);
        DisablePlayerCheckpoint(playerid);

        if (withBonus && doneZones > 0) {
            GiveMoney(playerid, 50);
            PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "SHIFT SELAM SELESAI!",
                sprintf("Kostum & perahu dikembalikan (+$50)! Jual hasil salvage di /pawnshop, Mekanik, atau RP Geng!", doneZones), 5500);
        } else if (withBonus) {
            ShowKajurToast(playerid, TOAST_INFO, "SHIFT SELAM SELESAI", "Kostum penyelam & perahu kerja berhasil dikembalikan.", 3500);
        }
    }
    return 1;
}

forward KDiv_FinishSalvage(playerid);
public KDiv_FinishSalvage(playerid)
{
    gKDiv_Busy[playerid] = false;
    new idx = gKDiv_PickNode[playerid];
    gKDiv_PickNode[playerid] = -1;
    if (!IsPlayerConnected(playerid) || !gKDiv_OnDuty[playerid] || idx < 0 || idx >= KDIV_NODES_PER_ZONE) return 0;
    if (gKDiv_NodeDone[playerid][idx]) return 0;

    // Realistic Underwater Salvage Loot Drop (2 rolls per crate!)
    new picks[2], qtys[2];
    for (new r = 0; r < 2; r++) {
        new roll = random(100), pick = 0, qty = 1;
        if (roll < 32)      { pick = 0; qty = 1 + random(2); } // Botol Plastik (1-2)
        else if (roll < 56) { pick = 1; qty = 1 + random(2); } // Botol Kaca Bekas (1-2)
        else if (roll < 80) { pick = 2; qty = 1 + random(2); } // Metal Scrap (1-2)
        else if (roll < 94) { pick = 3; qty = 1; }             // Kabel Tembaga (1)
        else                { pick = 4; qty = 1; }             // Barang Antik Laut (1, rare!)
        picks[r] = pick;
        qtys[r] = qty;
    }

    if (Inventory_Add(playerid, gKPawn_Items[picks[0]][kpiName], gKPawn_Items[picks[0]][kpiModel], qtys[0]) == -1) {
        ShowKajurToast(playerid, TOAST_ERROR, "TAS PENUH!", "Peti Salvage belum diambil karena kapasitas tas penuh (/tas).", 4000);
        return 0;
    }

    gKDiv_NodeDone[playerid][idx] = true;
    if (gKDiv_NodeObj[playerid][idx] != INVALID_OBJECT_ID && IsValidDynamicObject(gKDiv_NodeObj[playerid][idx])) {
        DestroyDynamicObject(gKDiv_NodeObj[playerid][idx]);
    }
    gKDiv_NodeObj[playerid][idx] = INVALID_OBJECT_ID;

    new lootSummary[120];
    format(lootSummary, sizeof(lootSummary), "+%dx %s", qtys[0], gKPawn_Items[picks[0]][kpiName]);
    if (Inventory_Add(playerid, gKPawn_Items[picks[1]][kpiName], gKPawn_Items[picks[1]][kpiModel], qtys[1]) != -1) {
        format(lootSummary, sizeof(lootSummary), "%s, +%dx %s", lootSummary, qtys[1], gKPawn_Items[picks[1]][kpiName]);
    } else {
        format(lootSummary, sizeof(lootSummary), "%s (Item ke-2 tas penuh)", lootSummary);
    }
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

    // Count remaining salvage crates in current ocean zone
    new rem = 0;
    for (new i = 0; i < KDIV_NODES_PER_ZONE; i++) if (!gKDiv_NodeDone[playerid][i]) rem++;

    if (rem > 0) {
        ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("SALVAGE DIAMBIL (%d/%d)", KDIV_NODES_PER_ZONE - rem, KDIV_NODES_PER_ZONE),
            sprintf("Dapat: %s (Sisa %d peti di sekitar zona)", lootSummary, rem), 4200);
    } else {
        KDiv_DestroyZoneNodes(playerid);
        DisablePlayerCheckpoint(playerid);
        gKDiv_ZonesDone[playerid]++;
        GiveMoney(playerid, 140);
        CallLocalFunction("KajurPass_AddXP", "dds", playerid, 20, "Marine Salvage Diver");
        PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "ZONA SALVAGE TUNTAS!",
            sprintf("Dapat: %s + Upah Ekspedisi $140! Lanjut atau kembali ke dermaga!", lootSummary), 5500);

        Dialog_Show(playerid, KDivNextStep, DIALOG_STYLE_LIST, "LS Marine Salvage - Zona Selesai!",
            GREEN"1. Lanjut ke Zona Laut Acak Berikutnya\n\
            "CYAN"2. Kembali ke Dermaga "WHITE"(Kembalikan Perahu & Kostum + Bonus $50)\n\
            "YELLOW"3. Pasang GPS ke Green Line Legal Pawnshop "GREY"(Jual Hasil Salvage)", "Pilih", "Tutup");
    }
    return 1;
}

// ========================= PART B: KAJUR LEGAL PAWNSHOP 3-TAB UI =========================

static PlayerText:KPawn_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKPawn_TDCount[playerid] >= KPAWN_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKPawn_TD[playerid][gKPawn_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KPawn_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKPawn_TDCount[playerid] >= KPAWN_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKPawn_TD[playerid][gKPawn_TDCount[playerid]++] = td;
    return td;
}

KajurDiverPawn_CloseUI(playerid, bool:cancelSel = true)
{
    if (!gKPawn_Open[playerid]) return 0;
    for (new i = 0; i < gKPawn_TDCount[playerid]; i++) {
        if (gKPawn_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKPawn_TD[playerid][i]);
            gKPawn_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKPawn_TDCount[playerid] = 0;
    gKPawn_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new t = 0; t < 3; t++) gKPawn_BtnTab[playerid][t] = PlayerText:INVALID_TEXT_DRAW;
    for (new r = 0; r < KPAWN_ITEM_COUNT; r++) {
        gKPawn_BtnRow1[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
        gKPawn_BtnRow2[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
    }
    gKPawn_Open[playerid] = false;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KPawn_RenderUI(playerid)
{
    KajurDiverPawn_CloseUI(playerid, false);
    gKPawn_Open[playerid] = true;
    gKPawn_OpenTick[playerid] = GetTickCount();
    KajurUI_SetModalBusy(playerid, true);

    new tab = gKPawn_Tab[playerid];
    new taxPct = KPawn_GetTaxPercent();

    // Minimalist Kajur Pawnshop Frame (x=118..522, y=94..370)
    KPawn_AddSprite(playerid, 118.0,  94.0, 404.0, 276.0, "LD_SPAC:white", 0x07120BEE);
    KPawn_AddSprite(playerid, 118.0,  94.0, 404.0,  26.0, "LD_SPAC:white", 0x0E2B19F6);
    KPawn_AddSprite(playerid, 118.0,  94.0, 404.0,   2.0, "LD_SPAC:white", 0xF59E0BFF);
    KPawn_AddText(playerid, 128.0, 100.5, sprintf("GREEN LINE LEGAL PAWNSHOP  -  IZIN PEMDA LS (PAJAK %d%%)", taxPct), 2, 0.145, 0.80, 1, 0xF8FAFCFF);

    gKPawn_BtnClose[playerid] = KPawn_AddSprite(playerid, 498.0, 99.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KPawn_AddText(playerid, 507.0, 101.5, "X", 2, 0.145, 0.78, 2, 0xFFFFFFFF);

    // 3 Top Tabs (y=124..144)
    static const tabNames[3][22] = { "JUAL BARANG", "BELI STOK TOKO", "DAUR ULANG LEGAL" };
    for (new t = 0; t < 3; t++) {
        new Float:tx = 128.0 + (float(t) * 130.0);
        gKPawn_BtnTab[playerid][t] = KPawn_AddSprite(playerid, tx, 124.0, 124.0, 20.0, "LD_SPAC:white", (tab == t) ? 0x16B81AFF : 0x0E2B19DD, true);
        KPawn_AddText(playerid, tx + 62.0, 129.0, tabNames[t], 2, 0.12, 0.66, 2, (tab == t) ? 0xFFFFFFFF : 0x86B896FF);
    }

    if (tab == 0) {
        // TAB 0: SELL ITEMS TO PAWNSHOP
        KPawn_AddText(playerid, 128.0, 149.0, "Jual barang salvage / bekasmu cepat ke Pawnshop (Harga jual lebih rendah dari beli - cek P2P RP!).", 1, 0.12, 0.64, 1, 0x8EFF78FF);
        for (new i = 0; i < KPAWN_ITEM_COUNT; i++) {
            new Float:ry = 166.0 + (float(i) * 35.0);
            new owned = Inventory_Count(playerid, gKPawn_Items[i][kpiName]);
            KPawn_AddSprite(playerid, 128.0, ry, 384.0, 30.0, "LD_SPAC:white", (owned > 0) ? 0x0E2B19E6 : 0x07120BC8);
            KPawn_AddSprite(playerid, 128.0, ry,   3.0, 30.0, "LD_SPAC:white", (owned > 0) ? 0x22C55EFF : 0x1E3A29FF);
            KPawn_AddText(playerid, 136.0, ry + 4.0, sprintf("%s  ~g~~h~(Di Tas: %d)", gKPawn_Items[i][kpiName], owned), 2, 0.13, 0.70, 1, 0xF8FAFCFF);
            KPawn_AddText(playerid, 136.0, ry + 16.5, sprintf("Harga Terima: ~g~%s/pcs  ~w~-  %s", FormatNumber(gKPawn_Items[i][kpiSellPrice]), gKPawn_Items[i][kpiDesc]), 1, 0.115, 0.60, 1, 0x86B896FF);

            gKPawn_BtnRow1[playerid][i] = KPawn_AddSprite(playerid, 408.0, ry + 5.0, 48.0, 20.0, "LD_SPAC:white", (owned > 0) ? 0x16A34AFF : 0x12261AAA, (owned > 0));
            KPawn_AddText(playerid, 432.0, ry + 10.0, "JUAL 1", 2, 0.11, 0.60, 2, (owned > 0) ? 0xFFFFFFFF : 0x4D7C5EFF);

            gKPawn_BtnRow2[playerid][i] = KPawn_AddSprite(playerid, 460.0, ry + 5.0, 48.0, 20.0, "LD_SPAC:white", (owned > 0) ? 0x16B81AFF : 0x12261AAA, (owned > 0));
            KPawn_AddText(playerid, 484.0, ry + 10.0, "SEMUA", 2, 0.11, 0.60, 2, (owned > 0) ? 0xFFFFFFFF : 0x4D7C5EFF);
        }
    } else if (tab == 1) {
        // TAB 1: BUY FROM PAWNSHOP WAREHOUSE STOCK
        KPawn_AddText(playerid, 128.0, 149.0, "Beli stok gudang Pawnshop (Harga retail lebih mahal - stok bertambah dari setoran warga).", 1, 0.12, 0.64, 1, 0xFBBF24FF);
        for (new i = 0; i < KPAWN_ITEM_COUNT; i++) {
            new Float:ry = 166.0 + (float(i) * 35.0);
            new st = gKPawn_Stock[i];
            KPawn_AddSprite(playerid, 128.0, ry, 384.0, 30.0, "LD_SPAC:white", 0x0E2B19DE);
            KPawn_AddSprite(playerid, 128.0, ry,   3.0, 30.0, "LD_SPAC:white", (st > 0) ? 0xF59E0BFF : 0xDC2626FF);
            KPawn_AddText(playerid, 136.0, ry + 4.0, sprintf("%s  ~y~(Stok Gudang: %d)", gKPawn_Items[i][kpiName], st), 2, 0.13, 0.70, 1, 0xF8FAFCFF);
            KPawn_AddText(playerid, 136.0, ry + 16.5, sprintf("Harga Beli: ~r~%s/pcs  ~w~-  %s", FormatNumber(gKPawn_Items[i][kpiBuyPrice]), gKPawn_Items[i][kpiDesc]), 1, 0.115, 0.60, 1, 0x86B896FF);

            gKPawn_BtnRow1[playerid][i] = KPawn_AddSprite(playerid, 408.0, ry + 5.0, 48.0, 20.0, "LD_SPAC:white", (st >= 1) ? 0xD97706FF : 0x12261AAA, (st >= 1));
            KPawn_AddText(playerid, 432.0, ry + 10.0, "BELI 1", 2, 0.11, 0.60, 2, (st >= 1) ? 0xFFFFFFFF : 0x4D7C5EFF);

            gKPawn_BtnRow2[playerid][i] = KPawn_AddSprite(playerid, 460.0, ry + 5.0, 48.0, 20.0, "LD_SPAC:white", (st >= 5) ? 0x16B81AFF : 0x12261AAA, (st >= 5));
            KPawn_AddText(playerid, 484.0, ry + 10.0, "BELI 5", 2, 0.11, 0.60, 2, (st >= 5) ? 0xFFFFFFFF : 0x4D7C5EFF);
        }
    } else {
        // TAB 2: LEGAL RECYCLING & CRAFTING STATION
        KPawn_AddText(playerid, 128.0, 149.0, "Meja Daur Ulang Legal Berizin! (Untuk lebur Metal Scrap jadi Materials senjata -> cari Black Market!)", 1, 0.115, 0.62, 1, 0x34D399FF);
        static const recTitle[4][40] = {
            "1. Sterilisasi Botol Wine Legal",
            "2. Press Daur Ulang Botol Plastik",
            "3. Olah Metal Scrap -> Component",
            "4. Olah Kabel Tembaga -> Component"
        };
        static const recDesc[4][64] = {
            "Butuh: 3x Botol Kaca Bekas + $15  ->  1x Botol Wine",
            "Butuh: 5x Botol Plastik  ->  Upah Daur Ulang +$90",
            "Khusus Mekanik: 2x Metal Scrap  ->  15x Component",
            "Khusus Mekanik: 2x Kabel Tembaga  ->  20x Component"
        };
        for (new r = 0; r < 4; r++) {
            new Float:ry = 168.0 + (float(r) * 42.0);
            KPawn_AddSprite(playerid, 128.0, ry, 384.0, 36.0, "LD_SPAC:white", 0x0E2B19DE);
            KPawn_AddSprite(playerid, 128.0, ry,   3.0, 36.0, "LD_SPAC:white", (r < 2) ? 0x22C55EFF : 0x52FF2EFF);
            KPawn_AddText(playerid, 136.0, ry + 5.0, recTitle[r], 2, 0.13, 0.70, 1, 0xF8FAFCFF);
            KPawn_AddText(playerid, 136.0, ry + 19.0, recDesc[r], 1, 0.12, 0.62, 1, 0x86B896FF);

            gKPawn_BtnRow1[playerid][r] = KPawn_AddSprite(playerid, 426.0, ry + 7.0, 80.0, 22.0, "LD_SPAC:white", 0x16A34AFF, true);
            KPawn_AddText(playerid, 466.0, ry + 12.5, "PROSES", 2, 0.12, 0.66, 2, 0xFFFFFFFF);
        }
    }

    KPawn_AddText(playerid, 320.0, 349.0, sprintf("Cash Kamu: ~g~%s   ~w~-   Botol Wine: ~y~%d   ~w~-   Pajak Kota %d%% -> Kas Pemda", FormatNumber(GetMoney(playerid)), Inventory_Count(playerid, "Botol Wine"), taxPct), 1, 0.12, 0.62, 2, 0xDCFCE7FF);

    for (new i = 0; i < gKPawn_TDCount[playerid]; i++) {
        if (gKPawn_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKPawn_TD[playerid][i]);
    }
    SelectTextDraw(playerid, 0xF59E0BFF);
    return 1;
}

// ========================= DIALOGS & CLICK HANDLERS =========================

Dialog:KDivDockMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!gKDiv_OnDuty[playerid]) {
        if (listitem == 0) {
            if (IsPlayerInAnyVehicle(playerid)) return SendErrorMessage(playerid, "Turun dari kendaraan dulu sebelum ganti kostum selam.");
            if (gettime() < gKDiv_Cooldown[playerid])
                return SendErrorMessage(playerid, "Istirahat %d detik sebelum memulai ekspedisi selam baru.", gKDiv_Cooldown[playerid] - gettime());

            gKDiv_OrigSkin[playerid] = GetPlayerSkin(playerid);
            gKDiv_OnDuty[playerid] = true;
            gKDiv_ZonesDone[playerid] = 0;
            gKDiv_Oxygen[playerid] = 100;
            gKDiv_Busy[playerid] = false;

            SetPlayerSkinEx(playerid, 97); // Commercial Wetsuit Diver look
            // Attach 3D Diving Mask (19022) on Head + Scuba Oxygen Tank (19816) on Back!
            SetPlayerAttachedObject(playerid, KDIV_MASK_SLOT, 19022, 2, 0.080, 0.032, 0.0, 0.0, 90.0, 90.0, 1.0, 1.0, 1.0);
            SetPlayerAttachedObject(playerid, KDIV_TANK_SLOT, 19816, 1, -0.050, -0.175, 0.0, 0.0, 90.0, 0.0, 0.68, 0.68, 0.68);

            new boat = CreateVehicle(473, KDIV_BOAT_SX, KDIV_BOAT_SY, KDIV_BOAT_SZ, KDIV_BOAT_SA, 6, 1, -1);
            CoreVehicles[boat][vehTemporary] = true;
            CoreVehicles[boat][vehFuel] = 100.0;
            gKDiv_BoatVeh[playerid] = boat;
            PutPlayerInVehicle(playerid, boat, 0);
            SetEngineStatus(boat, 1);

            cmd_ame(playerid, "memakai kostum penyelam & tabung oksigen lalu menaiki perahu salvage");
            KDiv_AssignZone(playerid);
        }
    } else {
        if (listitem == 0) {
            gKDiv_Cooldown[playerid] = gettime() + 45;
            KDiv_EndShift(playerid, true);
        } else if (listitem == 1 && gKDiv_ZoneIdx[playerid] != -1) {
            new z = gKDiv_ZoneIdx[playerid];
            SetPlayerCheckpoint(playerid, gKDiv_Zones[z][kdzX], gKDiv_Zones[z][kdzY], 0.5, 10.0);
            ShowKajurToast(playerid, TOAST_INFO, "GPS ZONA SELAM", sprintf("Rute dipasang ulang ke %s!", gKDiv_Zones[z][kdzName]), 3500);
        }
    }
    return 1;
}

Dialog:KDivNextStep(playerid, response, listitem, inputtext[])
{
    if (!gKDiv_OnDuty[playerid]) return 1;
    if (!response || listitem == 1) {
        gKDiv_ZoneIdx[playerid] = -1;
        SetPlayerCheckpoint(playerid, KDIV_DOCK_X, KDIV_DOCK_Y, KDIV_DOCK_Z, 6.0);
        ShowKajurToast(playerid, TOAST_INFO, "KEMBALI KE DERMAGA", "Kembali ke Dermaga Marine Salvage untuk ganti baju & bonus +$50!", 4500);
        return 1;
    }
    if (listitem == 0) {
        KDiv_AssignZone(playerid);
    } else if (listitem == 2) {
        SetPlayerWaypoint(playerid, "Green Line Legal Pawnshop", KPAWN_X, KPAWN_Y, KPAWN_Z);
        ShowKajurToast(playerid, TOAST_INFO, "GPS PAWNSHOP LEGAL", "Rute GPS dipasang ke Green Line Legal Pawnshop (El Corona / Idlewood)!", 4500);
    }
    return 1;
}

forward KajurDiverPawn_OnClickTD(playerid, Text:clickedid);
public KajurDiverPawn_OnClickTD(playerid, Text:clickedid)
{
    if (!gKPawn_Open[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKPawn_OpenTick[playerid] < 350) return 1;
        KajurDiverPawn_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurDiverPawn_OnClickPTD(playerid, PlayerText:playertextid);
public KajurDiverPawn_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKPawn_Open[playerid]) return 0;
    if (playertextid == gKPawn_BtnClose[playerid]) {
        KajurDiverPawn_CloseUI(playerid, true);
        return 1;
    }

    for (new t = 0; t < 3; t++) {
        if (playertextid == gKPawn_BtnTab[playerid][t]) {
            gKPawn_Tab[playerid] = t;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KPawn_RenderUI(playerid);
            return 1;
        }
    }

    new tab = gKPawn_Tab[playerid];
    new taxPct = KPawn_GetTaxPercent();

    if (tab == 0) {
        // SELL TO PAWNSHOP
        for (new i = 0; i < KPAWN_ITEM_COUNT; i++) {
            new qty = 0;
            if (playertextid == gKPawn_BtnRow1[playerid][i]) qty = 1;
            else if (playertextid == gKPawn_BtnRow2[playerid][i]) qty = Inventory_Count(playerid, gKPawn_Items[i][kpiName]);
            if (qty <= 0) continue;

            new owned = Inventory_Count(playerid, gKPawn_Items[i][kpiName]);
            if (owned < qty) qty = owned;
            if (qty <= 0) return 1;

            new gross = qty * gKPawn_Items[i][kpiSellPrice];
            new tax = (gross * taxPct) / 100;
            if (tax < 1 && gross >= 20) tax = 1;
            new net = gross - tax;

            Inventory_Remove(playerid, gKPawn_Items[i][kpiName], qty);
            GiveMoney(playerid, net);
            gKPawn_Stock[i] += qty;
            KPawn_SaveStockItem(i);
            if (tax > 0) CallLocalFunction("KajurGov_AddTreasury", "d", tax);

            PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "TERJUAL KE PAWNSHOP",
                sprintf("Jual %dx %s -> +%s (Pajak Pemda: %s).", qty, gKPawn_Items[i][kpiName], FormatNumber(net), FormatNumber(tax)), 3800);
            KPawn_RenderUI(playerid);
            return 1;
        }
    } else if (tab == 1) {
        // BUY FROM PAWNSHOP STOCK
        for (new i = 0; i < KPAWN_ITEM_COUNT; i++) {
            new qty = 0;
            if (playertextid == gKPawn_BtnRow1[playerid][i]) qty = 1;
            else if (playertextid == gKPawn_BtnRow2[playerid][i]) qty = 5;
            if (qty <= 0) continue;

            if (gKPawn_Stock[i] < qty)
                return ShowKajurToast(playerid, TOAST_ERROR, "STOK KURANG", sprintf("Stok gudang %s hanya tersisa %d!", gKPawn_Items[i][kpiName], gKPawn_Stock[i]), 3200);

            new cost = qty * gKPawn_Items[i][kpiBuyPrice];
            if (GetMoney(playerid) < cost)
                return ShowKajurToast(playerid, TOAST_ERROR, "CASH KURANG", sprintf("Butuh %s Cash untuk membeli %dx %s!", FormatNumber(cost), qty, gKPawn_Items[i][kpiName]), 3200);

            if (Inventory_Add(playerid, gKPawn_Items[i][kpiName], gKPawn_Items[i][kpiModel], qty) == -1) return 1;
            GiveMoney(playerid, -cost);
            gKPawn_Stock[i] -= qty;
            KPawn_SaveStockItem(i);

            new tax = (cost * taxPct) / 100;
            if (tax > 0) CallLocalFunction("KajurGov_AddTreasury", "d", tax);

            PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "BELI STOK PAWNSHOP",
                sprintf("Membeli %dx %s seharga %s!", qty, gKPawn_Items[i][kpiName], FormatNumber(cost)), 3500);
            KPawn_RenderUI(playerid);
            return 1;
        }
    } else {
        // TAB 2: LEGAL RECYCLING CRAFTING
        if (playertextid == gKPawn_BtnRow1[playerid][0]) { // 3x Botol Kaca Bekas + $15 -> 1x Botol Wine
            if (Inventory_Count(playerid, "Botol Kaca Bekas") < 3)
                return ShowKajurToast(playerid, TOAST_ERROR, "BAHAN KURANG", "Butuh 3x Botol Kaca Bekas untuk disterilkan jadi Botol Wine!", 3500);
            if (GetMoney(playerid) < 15)
                return ShowKajurToast(playerid, TOAST_ERROR, "CASH KURANG", "Butuh biaya sterilisasi & isi anggur $15.", 3200);
            if (Inventory_Add(playerid, "Botol Wine", 1543, 1) == -1) return 1;
            Inventory_Remove(playerid, "Botol Kaca Bekas", 3);
            GiveMoney(playerid, -15);
            PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "BOTOL WINE JADI!", "+1 Botol Wine Legal! Bisa diminum (/minumwine) atau dijual ke Resto/Warga!", 4200);
            KPawn_RenderUI(playerid);
            return 1;
        }
        if (playertextid == gKPawn_BtnRow1[playerid][1]) { // 5x Botol Plastik -> +$90 Daur Ulang Legal
            if (Inventory_Count(playerid, "Botol Plastik") < 5)
                return ShowKajurToast(playerid, TOAST_ERROR, "BAHAN KURANG", "Kumpulkan 5x Botol Plastik untuk dipress jadi Paket Daur Ulang ($90)!", 3500);
            Inventory_Remove(playerid, "Botol Plastik", 5);
            new tax = (90 * taxPct) / 100;
            GiveMoney(playerid, 90 - tax);
            if (tax > 0) CallLocalFunction("KajurGov_AddTreasury", "d", tax);
            PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "DAUR ULANG PLASTIK", sprintf("5x Botol Plastik dipress -> +%s Cash Legal!", FormatNumber(90 - tax)), 3800);
            KPawn_RenderUI(playerid);
            return 1;
        }
        if (playertextid == gKPawn_BtnRow1[playerid][2]) { // Mechanic-Only: 2x Metal Scrap -> 15 Component
            if (GetPlayerJob(playerid, 0) != JOB_MECHANIC && GetPlayerJob(playerid, 1) != JOB_MECHANIC)
                return ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS MEKANIK", "Hanya Mekanik yang bisa mengolah Metal Scrap jadi Component bengkel!", 4000);
            if (Inventory_Count(playerid, "Metal Scrap") < 2)
                return ShowKajurToast(playerid, TOAST_ERROR, "SCRAP KURANG", "Butuh 2x Metal Scrap untuk diolah menjadi 15x Component.", 3500);
            if (Inventory_Add(playerid, "Component", 1279, 15) == -1) return 1;
            Inventory_Remove(playerid, "Metal Scrap", 2);
            PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "COMPONENT MEKANIK", "2x Metal Scrap berhasil diolah -> +15x Component!", 3800);
            KPawn_RenderUI(playerid);
            return 1;
        }
        if (playertextid == gKPawn_BtnRow1[playerid][3]) { // Mechanic-Only: 2x Kabel Tembaga -> 20 Component
            if (GetPlayerJob(playerid, 0) != JOB_MECHANIC && GetPlayerJob(playerid, 1) != JOB_MECHANIC)
                return ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS MEKANIK", "Hanya Mekanik yang bisa mengolah Kabel Tembaga jadi Component!", 4000);
            if (Inventory_Count(playerid, "Kabel Tembaga") < 2)
                return ShowKajurToast(playerid, TOAST_ERROR, "BAHAN KURANG", "Butuh 2x Kabel Tembaga untuk diolah menjadi 20x Component.", 3500);
            if (Inventory_Add(playerid, "Component", 1279, 20) == -1) return 1;
            Inventory_Remove(playerid, "Kabel Tembaga", 2);
            PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "COMPONENT MEKANIK", "2x Kabel Tembaga berhasil diolah -> +20x Component!", 3800);
            KPawn_RenderUI(playerid);
            return 1;
        }
    }
    return 0;
}

// ========================= PROXIMITY & COMMANDS =========================

forward KajurDiverPawn_HasNear(playerid);
public KajurDiverPawn_HasNear(playerid)
{
    if (IsPlayerInRangeOfPoint(playerid, 4.5, KPAWN_X, KPAWN_Y, KPAWN_Z)) return 3;
    if (IsPlayerInRangeOfPoint(playerid, 4.5, KDIV_DOCK_X, KDIV_DOCK_Y, KDIV_DOCK_Z)) return 1;
    if (KDiv_FindNearNode(playerid) != -1) return 2;
    return 0;
}

CMD:diverjob(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    if (IsPlayerInRangeOfPoint(playerid, 6.0, KDIV_DOCK_X, KDIV_DOCK_Y, KDIV_DOCK_Z)) {
        if (!gKDiv_OnDuty[playerid]) {
            Dialog_Show(playerid, KDivDockMenu, DIALOG_STYLE_LIST, "LS Marine Salvage - Penyelam Komersial",
                GREEN"1. Mulai Shift Penyelam "YELLOW"(Kostum + Tabung Oksigen 3D + Perahu Kerja)\n\
                "GREY"Info: Selam cari Botol, Metal Scrap & Barang Antik -> Jual di Pawnshop/Mekanik/Geng!", "Ambil Job", "Tutup");
        } else {
            Dialog_Show(playerid, KDivDockMenu, DIALOG_STYLE_LIST, "LS Marine Salvage - Shift Aktif",
                RED"1. Akhiri Shift & Kembalikan Kostum/Perahu "GREEN"(+Bonus $50 jika selesai zona)\n\
                "CYAN"2. Pasang Ulang GPS Zona Salvage Laut", "Pilih", "Tutup");
        }
        return 1;
    }
    if (KDiv_FindNearNode(playerid) != -1) return cmd_salvage(playerid, "");

    SetPlayerWaypoint(playerid, "Dermaga Marine Salvage (Diver)", KDIV_DOCK_X, KDIV_DOCK_Y, KDIV_DOCK_Z);
    ShowKajurToast(playerid, TOAST_INFO, "GPS DERMAGA PENYELAM", "Rute GPS dipasang ke Dermaga LS Marine Salvage (Santa Maria/Verona)!", 4500);
    return 1;
}

CMD:selam(playerid, params[]) return cmd_diverjob(playerid, params);

CMD:salvage(playerid, params[])
{
    if (!gKDiv_OnDuty[playerid]) return SendErrorMessage(playerid, "Ambil shift Penyelam Komersial dulu di Dermaga (/diverjob).");
    new idx = KDiv_FindNearNode(playerid);
    if (idx == -1) return SendErrorMessage(playerid, "Dekati peti/objek salvage bawah laut (maks 4m)!");

    gKDiv_Busy[playerid] = true;
    gKDiv_PickNode[playerid] = idx;
    KajurBar_Start(playerid, "MENGANGKAT SALVAGE BAWAH LAUT...", 3, "KDiv_FinishSalvage");
    return 1;
}

CMD:pawnshop(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    if (!IsPlayerInRangeOfPoint(playerid, 5.5, KPAWN_X, KPAWN_Y, KPAWN_Z) && AccountData[playerid][pAdmin] < 5) {
        SetPlayerWaypoint(playerid, "Green Line Legal Pawnshop", KPAWN_X, KPAWN_Y, KPAWN_Z);
        ShowKajurToast(playerid, TOAST_INFO, "GPS PAWNSHOP LEGAL", "Rute GPS dipasang ke Green Line Legal Pawnshop (El Corona / Idlewood)!", 4500);
        return 1;
    }
    gKPawn_Tab[playerid] = 0;
    KPawn_RenderUI(playerid);
    return 1;
}

CMD:olahscrap(playerid, params[])
{
    if (GetPlayerJob(playerid, 0) != JOB_MECHANIC && GetPlayerJob(playerid, 1) != JOB_MECHANIC)
        return SendErrorMessage(playerid, "Khusus Mekanik! Hanya Mekanik yang dapat mengolah Metal Scrap / Kabel Tembaga menjadi Component.");

    if (Inventory_Count(playerid, "Metal Scrap") >= 2) {
        if (Inventory_Add(playerid, "Component", 1279, 15) == -1) return 1;
        Inventory_Remove(playerid, "Metal Scrap", 2);
        cmd_ame(playerid, "mengolah 2x Metal Scrap menjadi komponen mesin bengkel");
        ShowKajurToast(playerid, TOAST_SUCCESS, "COMPONENT MEKANIK", "2x Metal Scrap -> +15x Component bengkel!", 3800);
        return 1;
    }
    if (Inventory_Count(playerid, "Kabel Tembaga") >= 2) {
        if (Inventory_Add(playerid, "Component", 1279, 20) == -1) return 1;
        Inventory_Remove(playerid, "Kabel Tembaga", 2);
        cmd_ame(playerid, "merakit 2x Kabel Tembaga menjadi komponen kelistrikan bengkel");
        ShowKajurToast(playerid, TOAST_SUCCESS, "COMPONENT MEKANIK", "2x Kabel Tembaga -> +20x Component bengkel!", 3800);
        return 1;
    }
    return SendErrorMessage(playerid, "Butuh minimal 2x Metal Scrap atau 2x Kabel Tembaga di tas (beli dari Penyelam atau /pawnshop)!");
}

CMD:minumwine(playerid, params[])
{
    if (Inventory_Count(playerid, "Botol Wine") < 1)
        return SendErrorMessage(playerid, "Kamu tidak memiliki Botol Wine (olah 3x Botol Kaca Bekas di /pawnshop -> Daur Ulang Legal).");
    Inventory_Remove(playerid, "Botol Wine", 1);
    SetPlayerSpecialAction(playerid, SPECIAL_ACTION_DRINK_WINE);
    CallLocalFunction("KajurStress_Reduce", "dd", playerid, 15);
    cmd_ame(playerid, "menikmati segelas Wine hasil kemasan legal");
    ShowKajurToast(playerid, TOAST_SUCCESS, "WINE DINIKMATI", "Rasa santai! Stress berkurang -15%.", 3500);
    return 1;
}

// ========================= OXYGEN TICKER & 3D WORLD MAPPING =========================

forward KDP_SecondTick();
public KDP_SecondTick()
{
    foreach (new p : Player) {
        if (!IsPlayerConnected(p) || !gKDiv_OnDuty[p]) continue;
        new Float:px, Float:py, Float:pz;
        GetPlayerPos(p, px, py, pz);

        if (pz < -0.50 && !IsPlayerInAnyVehicle(p)) {
            if (gKDiv_Oxygen[p] > 0) gKDiv_Oxygen[p]--;
            KDiv_UpdateOxyHUD(p);
            if (gKDiv_Oxygen[p] == 20) {
                ShowKajurToast(p, TOAST_WARNING, "OKSIGEN MENIPIS (20%)", "Segera naik ke permukaan / perahu untuk isi ulang oksigen!", 3500);
            } else if (gKDiv_Oxygen[p] == 0) {
                new Float:hp; GetPlayerHealth(p, hp);
                if (hp > 6.0) SetPlayerHealth(p, hp - 5.0);
                ShowKajurToast(p, TOAST_ERROR, "OKSIGEN HABIS!", "Kamu kehabisan udara! Naik ke permukaan sekarang!", 2000);
            }
        } else {
            if (gKDiv_Oxygen[p] < 100) {
                gKDiv_Oxygen[p] += 15;
                if (gKDiv_Oxygen[p] > 100) gKDiv_Oxygen[p] = 100;
                if (gKDiv_Oxygen[p] < 100) KDiv_UpdateOxyHUD(p);
                else KDiv_HideOxyHUD(p);
            } else if (gKDiv_OxyBg[p] != PlayerText:INVALID_TEXT_DRAW) {
                KDiv_HideOxyHUD(p);
            }
        }
    }
    return 1;
}

static KDP_BuildWorldMapping()
{
    // 1. LS Marine Salvage Dock Mapping (715.20, -1698.40, 2.45)
    CreateDynamicObject(2935, KDIV_DOCK_X - 4.2, KDIV_DOCK_Y + 3.0, KDIV_DOCK_Z + 0.45, 0.0, 0.0, 0.0,   0, 0, -1, 140.0); // Salvage Harbor Office
    CreateDynamicObject(1391, KDIV_DOCK_X - 8.5, KDIV_DOCK_Y - 1.5, KDIV_DOCK_Z - 0.15, 0.0, 0.0, 90.0,  0, 0, -1, 220.0); // Dock Lifting Crane
    CreateDynamicObject(964,  KDIV_DOCK_X + 2.5, KDIV_DOCK_Y + 2.2, KDIV_DOCK_Z - 0.45, 0.0, 0.0, 20.0,  0, 0, -1, 90.0);  // Diving Gear Crate
    CreateDynamicObject(1227, KDIV_DOCK_X + 3.8, KDIV_DOCK_Y + 1.0, KDIV_DOCK_Z - 0.45, 0.0, 0.0, 110.0, 0, 0, -1, 90.0);  // Salvage Storage Box
    CreateDynamicObject(1237, KDIV_DOCK_X - 2.2, KDIV_DOCK_Y - 2.8, KDIV_DOCK_Z - 0.55, 0.0, 0.0, 0.0,   0, 0, -1, 80.0);  // Harbor Warning Barrel
    CreateDynamicObject(1215, KDIV_DOCK_X + 1.2, KDIV_DOCK_Y + 4.5, KDIV_DOCK_Z - 0.25, 0.0, 0.0, 0.0,   0, 0, -1, 90.0);  // Dock Floodlight

    new dSign = CreateDynamicObject(19477, KDIV_DOCK_X - 4.2, KDIV_DOCK_Y + 1.50, KDIV_DOCK_Z + 2.65, 0.0, 0.0, 0.0, 0, 0, -1, 120.0);
    SetDynamicObjectMaterialText(dSign, 0, "LS MARINE SALVAGE\nJOB PENYELAM KOMERSIAL", OBJECT_MATERIAL_SIZE_256x128, "Arial", 23, 1, 0xFF38BDF8, 0xFF081224, OBJECT_MATERIAL_TEXT_ALIGN_CENTER);

    CreateDynamicActor(97, KDIV_DOCK_X, KDIV_DOCK_Y, KDIV_DOCK_Z, 180.0, true, 100.0, 0, 0);
    CreateDynamic3DTextLabel("{39FF14}[LS MARINE SALVAGE DOCK]\n{FFFFFF}Job Penyelam & Salvage Bawah Laut\n{FDE047}Tekan [ALT / N] atau /diverjob", 0x52FF2EFF, KDIV_DOCK_X, KDIV_DOCK_Y, KDIV_DOCK_Z + 1.05, 14.0);

    // 2. Kajur Legal Pawnshop & Recycle Exchange Mapping (El Corona / Idlewood: 1832.50, -1842.00, 13.58)
    CreateDynamicObject(2935, KPAWN_X + 3.5, KPAWN_Y + 2.8, KPAWN_Z + 0.50, 0.0, 0.0, 90.0, 0, 0, -1, 140.0); // Pawnshop Warehouse Kiosk
    CreateDynamicObject(2332, KPAWN_X + 1.8, KPAWN_Y + 0.8, KPAWN_Z - 0.45, 0.0, 0.0, 180.0, 0, 0, -1, 90.0); // Armored Pawn Safe
    CreateDynamicObject(964,  KPAWN_X - 2.6, KPAWN_Y + 2.0, KPAWN_Z - 0.45, 0.0, 0.0, 35.0,  0, 0, -1, 90.0); // Metal Scrap Sorting Bin
    CreateDynamicObject(1227, KPAWN_X - 3.6, KPAWN_Y + 0.4, KPAWN_Z - 0.45, 0.0, 0.0, 0.0,   0, 0, -1, 90.0); // Glass & Plastic Recycle Crate
    CreateDynamicObject(1424, KPAWN_X - 3.2, KPAWN_Y - 2.4, KPAWN_Z - 0.35, 0.0, 0.0, 0.0,   0, 0, -1, 90.0); // Loading Zone Barrier
    CreateDynamicObject(1238, KPAWN_X + 3.2, KPAWN_Y - 2.4, KPAWN_Z - 0.65, 0.0, 0.0, 0.0,   0, 0, -1, 80.0); // Entry Cone
    CreateDynamicObject(1215, KPAWN_X,       KPAWN_Y + 4.0, KPAWN_Z - 0.30, 0.0, 0.0, 0.0,   0, 0, -1, 90.0); // Bright Storefront Light

    new pSign = CreateDynamicObject(19477, KPAWN_X + 3.5, KPAWN_Y + 1.30, KPAWN_Z + 2.65, 0.0, 0.0, 0.0, 0, 0, -1, 120.0);
    SetDynamicObjectMaterialText(pSign, 0, "GREEN LINE LEGAL PAWNSHOP\nIZIN RESMI PEMDA LS", OBJECT_MATERIAL_SIZE_256x128, "Arial", 23, 1, 0xFFFACC15, 0xFF081224, OBJECT_MATERIAL_TEXT_ALIGN_CENTER);

    CreateDynamicActor(171, KPAWN_X, KPAWN_Y, KPAWN_Z, 180.0, true, 100.0, 0, 0);
    CreateDynamic3DTextLabel("{FACC15}[GREEN LINE LEGAL PAWNSHOP & RECYCLE]\n{FFFFFF}Jual-Beli Barang Bekas & Daur Ulang Berizin Pemda\n{39FF14}Tekan [ALT / N] atau /pawnshop", 0xFACC15FF, KPAWN_X, KPAWN_Y, KPAWN_Z + 1.05, 14.0);
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    new Cache:q1 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_pawnshop_stock` (\
            `item_key` VARCHAR(20) NOT NULL PRIMARY KEY,\
            `item_name` VARCHAR(24) NOT NULL,\
            `stock` INT NOT NULL DEFAULT 10,\
            `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q1);

    KPawn_LoadStock();
    KDP_BuildWorldMapping();

    if (gKDP_Timer != -1) KillTimer(gKDP_Timer);
    gKDP_Timer = SetTimer("KDP_SecondTick", 1000, true);
    print("[Green Line Module] Commercial Marine Diver (Mapped Dock + Scuba 3D + Oxygen HUD) & Green Line Legal Pawnshop loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKDiv_OnDuty[playerid] = false;
    gKDiv_OrigSkin[playerid] = 0;
    gKDiv_BoatVeh[playerid] = INVALID_VEHICLE_ID;
    gKDiv_ZoneIdx[playerid] = -1;
    gKDiv_LastZone[playerid] = -1;
    gKDiv_ZonesDone[playerid] = 0;
    gKDiv_PickNode[playerid] = -1;
    gKDiv_Busy[playerid] = false;
    gKDiv_Oxygen[playerid] = 100;
    gKDiv_BuoyObj[playerid] = INVALID_OBJECT_ID;
    gKDiv_OxyBg[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDiv_OxyBar[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDiv_OxyTxt[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < KDIV_NODES_PER_ZONE; i++) { gKDiv_NodeObj[playerid][i] = INVALID_OBJECT_ID; gKDiv_NodeDone[playerid][i] = false; }

    gKPawn_Open[playerid] = false;
    gKPawn_TDCount[playerid] = 0;
    for (new i = 0; i < KPAWN_MAX_PTD; i++) gKPawn_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurDiverPawn_CloseUI(playerid, false);
    if (gKDiv_OnDuty[playerid]) KDiv_EndShift(playerid, false);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    KajurDiverPawn_CloseUI(playerid, false);
    if (gKDiv_OnDuty[playerid]) KDiv_EndShift(playerid, false);
    return 1;
}
