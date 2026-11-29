/*==============================================================================
    Kajur Roleplay - Dynamic Garasi Kota (Public City Garage Everywhere)
                     with Kajur Rounded 3D TextDraw UI + Airport Starter Sync
    Developer: hotwill
    Module: modules/kajur/garasi_kota.pwn

    Features:
      - Admin creates Garasi Kota anywhere: /addgarkot, /setgarkotspawn, /delgarkot, /listgarkot
      - Auto-seeds Garkot #1 at LS Airport Parking (1685.50, -2248.00, 13.54)
      - MySQL persistence: `kajur_garkot` + `kajur_garkot_stored` (stored vehicles
        stay neatly inside Garasi Kota across restarts — zero parking clutter!)
      - Kajur Rounded 3D TextDraw UI (/garkot or [ALT / N]):
          * 3-Layer Circular 3D Painted Vehicle Medallion
          * Paginated Owned Vehicle Deck (5 per page)
          * KELUARKAN (withdraw to Garkot spawn) / SIMPAN MOBIL / GPS MOBIL
      - 100% Lazy PlayerTextDraw allocation (0 idle PTDs!)
==============================================================================*/

#if defined _KAJUR_GARKOT_INC
    #endinput
#endif
#define _KAJUR_GARKOT_INC

#define MAX_KAJUR_GARKOT        40
#define KGK_MAX_GLOBAL          36
#define KGK_ROW_COUNT           5
#define KGK_ACT_COUNT           3
#define KGK_MAX_OWNED           24

enum E_KAJUR_GARKOT {
    bool:gkExists,
    gkSqlId,
    gkName[40],
    Float:gkX,
    Float:gkY,
    Float:gkZ,
    Float:gkSpawnX,
    Float:gkSpawnY,
    Float:gkSpawnZ,
    Float:gkSpawnA,
    gkPickup,
    Text3D:gkLabel,
    gkMapIcon
};

static gKGK_Data[MAX_KAJUR_GARKOT][E_KAJUR_GARKOT];

// Global Shared Chassis TDs
static Text:gKGK_G[KGK_MAX_GLOBAL];
static gKGK_GCount = 0;
static Text:gKGK_BtnClose;
static Text:gKGK_RowBtn[KGK_ROW_COUNT];
static Text:gKGK_ActBtn[KGK_ACT_COUNT];
static Text:gKGK_BtnPrev;
static Text:gKGK_BtnNext;
static bool:gKGK_GCreated = false;

// Lazy Per-Player Dynamic TextDraws (14 PTDs only while open!)
static PlayerText:gKGK_HdrTitle[MAX_PLAYERS];
static PlayerText:gKGK_HdrSub[MAX_PLAYERS];
static PlayerText:gKGK_Spot3D[MAX_PLAYERS];
static PlayerText:gKGK_SpotTitle[MAX_PLAYERS];
static PlayerText:gKGK_SpotBody[MAX_PLAYERS];
static PlayerText:gKGK_RowTxt[MAX_PLAYERS][KGK_ROW_COUNT];
static PlayerText:gKGK_PageTxt[MAX_PLAYERS];
static PlayerText:gKGK_ActTxt[MAX_PLAYERS][KGK_ACT_COUNT];

// Per-player runtime UI state
static gKGK_ActiveIdx[MAX_PLAYERS] = {-1, ...};
static gKGK_OwnedCars[MAX_PLAYERS][KGK_MAX_OWNED];
static gKGK_OwnedCount[MAX_PLAYERS] = {0, ...};
static gKGK_Page[MAX_PLAYERS] = {0, ...};
static gKGK_SelRow[MAX_PLAYERS] = {0, ...};
static gKGK_OpenTick[MAX_PLAYERS] = {0, ...};
static gKGK_HornTick[MAX_PLAYERS] = {0, ...};

// ========================= WORLD ENTITY HELPERS =========================

static KGK_DestroyVisuals(idx)
{
    if (idx < 0 || idx >= MAX_KAJUR_GARKOT) return 0;
    if (IsValidDynamicPickup(gKGK_Data[idx][gkPickup])) DestroyDynamicPickup(gKGK_Data[idx][gkPickup]);
    if (IsValidDynamic3DTextLabel(gKGK_Data[idx][gkLabel])) DestroyDynamic3DTextLabel(gKGK_Data[idx][gkLabel]);
    if (IsValidDynamicMapIcon(gKGK_Data[idx][gkMapIcon])) DestroyDynamicMapIcon(gKGK_Data[idx][gkMapIcon]);
    gKGK_Data[idx][gkPickup] = -1;
    gKGK_Data[idx][gkLabel] = Text3D:INVALID_3DTEXT_ID;
    gKGK_Data[idx][gkMapIcon] = -1;
    return 1;
}

static KGK_CreateVisuals(idx)
{
    if (idx < 0 || idx >= MAX_KAJUR_GARKOT || !gKGK_Data[idx][gkExists]) return 0;
    KGK_DestroyVisuals(idx);

    new lbl[180];
    format(lbl, sizeof(lbl), "{39FF14}[GARASI KOTA #%d]\n{FFFFFF}%s\n{FDE047}[ALT / N] Keluarkan Mobil\n{86EFAC}[KLAKSON / H] Simpan Mobil",
        gKGK_Data[idx][gkSqlId], gKGK_Data[idx][gkName]);

    gKGK_Data[idx][gkPickup]  = CreateDynamicPickup(19134, 23, gKGK_Data[idx][gkX], gKGK_Data[idx][gkY], gKGK_Data[idx][gkZ] - 0.15, 0, 0);
    gKGK_Data[idx][gkLabel]   = CreateDynamic3DTextLabel(lbl, 0x52FF2EFF, gKGK_Data[idx][gkX], gKGK_Data[idx][gkY], gKGK_Data[idx][gkZ] + 0.55, 14.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0);
    gKGK_Data[idx][gkMapIcon] = CreateDynamicMapIcon(gKGK_Data[idx][gkX], gKGK_Data[idx][gkY], gKGK_Data[idx][gkZ], 55, 0, 0, 0, -1, 180.0);
    return 1;
}

stock KajurGarkot_GetNearest(playerid, Float:maxDist = 8.0)
{
    if (!IsPlayerConnected(playerid) || GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0)
        return -1;

    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);

    new bestIdx = -1;
    new Float:bestDist = maxDist;
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        if (!gKGK_Data[i][gkExists]) continue;
        new Float:d = VectorSize(px - gKGK_Data[i][gkX], py - gKGK_Data[i][gkY], pz - gKGK_Data[i][gkZ]);
        if (d <= bestDist) {
            bestDist = d;
            bestIdx = i;
        }
    }
    return bestIdx;
}

stock KajurGarkot_GetName(idx, dest[], len)
{
    if (idx < 0 || idx >= MAX_KAJUR_GARKOT || !gKGK_Data[idx][gkExists]) {
        format(dest, len, "Garasi Kota");
        return 0;
    }
    format(dest, len, "%s", gKGK_Data[idx][gkName]);
    return 1;
}

forward KajurGarkot_HasNear(playerid);
public KajurGarkot_HasNear(playerid)
{
    return (KajurGarkot_GetNearest(playerid, 10.0) != -1) ? 1 : 0;
}

forward KajurGarkot_TryOpen(playerid);
public KajurGarkot_TryOpen(playerid)
{
    new idx = KajurGarkot_GetNearest(playerid, 10.0);
    if (idx == -1) return 0;
    return KajurGarkot_Open(playerid, idx);
}

static gKGK_PendingStore[MAX_DYNAMIC_VEHICLES] = {0, ...};

forward KajurGarkot_GetDefaultId();
public KajurGarkot_GetDefaultId()
{
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        if (gKGK_Data[i][gkExists]) return gKGK_Data[i][gkSqlId];
    }
    return 1;
}

forward KajurGarkot_SetWaypointDefault(playerid);
public KajurGarkot_SetWaypointDefault(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        if (gKGK_Data[i][gkExists]) {
            SetPlayerCheckpoint(playerid, gKGK_Data[i][gkX], gKGK_Data[i][gkY], gKGK_Data[i][gkZ], 4.5);
            return 1;
        }
    }
    SetPlayerCheckpoint(playerid, KAIRPORT_GARKOT_X, KAIRPORT_GARKOT_Y, KAIRPORT_GARKOT_Z, 4.5);
    return 1;
}

forward KajurGarkot_SetPending(carIdx, garkotSqlId);
public KajurGarkot_SetPending(carIdx, garkotSqlId)
{
    if (carIdx < 0 || carIdx >= MAX_DYNAMIC_VEHICLES) return 0;
    gKGK_PendingStore[carIdx] = garkotSqlId;
    return 1;
}

forward KajurGarkot_OnCarCreated(carid);
public KajurGarkot_OnCarCreated(carid)
{
    if (carid < 0 || carid >= MAX_DYNAMIC_VEHICLES || !Iter_Contains(DynamicVehicles, carid)) return 0;
    if (gKGK_PendingStore[carid] > 0) {
        new gId = gKGK_PendingStore[carid];
        gKGK_PendingStore[carid] = 0;
        KajurGarkot_MarkStored(carid, gId);
        return 1;
    }
    return 0;
}

forward KajurGarkot_OnSyncVehStored(carIdx, expectedSqlId);
public KajurGarkot_OnSyncVehStored(carIdx, expectedSqlId)
{
    if (carIdx < 0 || carIdx >= MAX_DYNAMIC_VEHICLES || !Iter_Contains(DynamicVehicles, carIdx)) return 0;
    if (VehicleData[carIdx][cID] != expectedSqlId) return 0;
    if (cache_num_rows() > 0) {
        VehicleData[carIdx][cDespawn] = 1;
        if (IsValidVehicle(VehicleData[carIdx][cVehicle])) {
            SetVehicleVirtualWorld(VehicleData[carIdx][cVehicle], 50000 + carIdx);
        }
    }
    return 1;
}

forward KajurGarkot_SyncVehStored(carIdx);
public KajurGarkot_SyncVehStored(carIdx)
{
    if (carIdx < 0 || carIdx >= MAX_DYNAMIC_VEHICLES || !Iter_Contains(DynamicVehicles, carIdx)) return 0;
    if (VehicleData[carIdx][cID] <= 0) return 0;
    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `garkot_id` FROM `kajur_garkot_stored` WHERE `veh_sql_id` = %d LIMIT 1", VehicleData[carIdx][cID]);
    mysql_tquery(g_iHandle, q, "KajurGarkot_OnSyncVehStored", "dd", carIdx, VehicleData[carIdx][cID]);
    return 1;
}

// Persist stored status for a vehicle (also called after Starter Pack creates Sanchez!)
forward KajurGarkot_MarkStored(carIdx, garkotSqlId);
public KajurGarkot_MarkStored(carIdx, garkotSqlId)
{
    if (carIdx < 0 || carIdx >= MAX_DYNAMIC_VEHICLES || !Iter_Contains(DynamicVehicles, carIdx)) return 0;
    VehicleData[carIdx][cDespawn] = 1;
    if (IsValidVehicle(VehicleData[carIdx][cVehicle])) {
        SetVehicleVirtualWorld(VehicleData[carIdx][cVehicle], 50000 + carIdx);
    }
    if (VehicleData[carIdx][cID] > 0) {
        new q[160];
        mysql_format(g_iHandle, q, sizeof(q),
            "REPLACE INTO `kajur_garkot_stored` (`veh_sql_id`, `garkot_id`, `stored_at`) VALUES (%d, %d, %d)",
            VehicleData[carIdx][cID], garkotSqlId, gettime()
        );
        mysql_tquery(g_iHandle, q);
    }
    return 1;
}

forward KajurGarkot_SyncStoredBoot();
public KajurGarkot_SyncStoredBoot()
{
    new Cache:res = mysql_query(g_iHandle, "SELECT `veh_sql_id` FROM `kajur_garkot_stored`");
    new rows = cache_num_rows(), parked = 0;
    for (new r = 0; r < rows; r++) {
        new vsql;
        cache_get_value_name_int(r, "veh_sql_id", vsql);
        if (vsql <= 0) continue;
        foreach (new c : DynamicVehicles) {
            if (VehicleData[c][cID] == vsql) {
                VehicleData[c][cDespawn] = 1;
                if (IsValidVehicle(VehicleData[c][cVehicle])) {
                    SetVehicleVirtualWorld(VehicleData[c][cVehicle], 50000 + c);
                }
                parked++;
                break;
            }
        }
    }
    cache_delete(res);
    printf("[Green Line Garkot] Synced %d stored vehicle(s) inside Garasi Kota.", parked);
    return 1;
}

// ========================= GLOBAL TEXTDRAW CHASSIS =========================

static KGK_AddSpr(Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (gKGK_GCount >= KGK_MAX_GLOBAL) return -1;
    new idx = gKGK_GCount++;
    gKGK_G[idx] = TextDrawCreate(x, y, tex);
    TextDrawFont(gKGK_G[idx], 4);
    TextDrawTextSize(gKGK_G[idx], w, h);
    TextDrawAlignment(gKGK_G[idx], 1);
    TextDrawColor(gKGK_G[idx], col);
    return idx;
}

static KGK_AddTxt(Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKGK_GCount >= KGK_MAX_GLOBAL) return -1;
    new idx = gKGK_GCount++;
    gKGK_G[idx] = TextDrawCreate(x, y, txt);
    TextDrawFont(gKGK_G[idx], font);
    TextDrawLetterSize(gKGK_G[idx], lx, ly);
    TextDrawAlignment(gKGK_G[idx], align);
    TextDrawColor(gKGK_G[idx], col);
    TextDrawSetShadow(gKGK_G[idx], 0);
    TextDrawSetOutline(gKGK_G[idx], 0);
    TextDrawSetProportional(gKGK_G[idx], 1);
    return idx;
}

static KGK_CreateGlobal()
{
    if (gKGK_GCreated) return 1;
    gKGK_GCount = 0;

    new const colRim  = 0x0E2B19EE;
    new const colBg   = 0x07120BFA;
    new const colCard = 0x0E2B19EE;

    // 1. Rounded Outer Rim (x=108..532, y=90..382)
    KGK_AddSpr(104.0,  86.0, 24.0, 26.0, "LD_BEAT:chit",  colRim);
    KGK_AddSpr(512.0,  86.0, 24.0, 26.0, "LD_BEAT:chit",  colRim);
    KGK_AddSpr(104.0, 360.0, 24.0, 26.0, "LD_BEAT:chit",  colRim);
    KGK_AddSpr(512.0, 360.0, 24.0, 26.0, "LD_BEAT:chit",  colRim);
    KGK_AddSpr(116.0,  90.0, 408.0, 292.0, "LD_SPAC:white", colRim);
    KGK_AddSpr(108.0,  99.0, 424.0, 274.0, "LD_SPAC:white", colRim);

    // 2. Rounded Midnight-Navy Body (x=111..529, y=93..379)
    KGK_AddSpr(107.0,  89.0, 22.0, 24.0, "LD_BEAT:chit",  colBg);
    KGK_AddSpr(511.0,  89.0, 22.0, 24.0, "LD_BEAT:chit",  colBg);
    KGK_AddSpr(107.0, 359.0, 22.0, 24.0, "LD_BEAT:chit",  colBg);
    KGK_AddSpr(511.0, 359.0, 22.0, 24.0, "LD_BEAT:chit",  colBg);
    KGK_AddSpr(118.0,  93.0, 404.0, 286.0, "LD_SPAC:white", colBg);
    KGK_AddSpr(111.0, 101.0, 418.0, 270.0, "LD_SPAC:white", colBg);

    // 3. Header Glass Accent & Hairline
    KGK_AddSpr(118.0,  93.0, 404.0,   3.0, "LD_SPAC:white", 0x52FF2EFF);
    KGK_AddSpr(111.0, 122.0, 418.0,   1.2, "LD_SPAC:white", 0x52FF2E55);

    // 4. Left 3D Vehicle Spotlight Card + 3-Layer Circular Medallion
    KGK_AddSpr(120.0, 130.0, 156.0, 238.0, "LD_SPAC:white", colCard);
    KGK_AddSpr(120.0, 130.0, 156.0,   1.5, "LD_SPAC:white", 0x52FF2E66);
    KGK_AddSpr(157.0, 138.0,  82.0,  86.0, "LD_POOL:ball",  0x52FF2ECC);
    KGK_AddSpr(161.0, 142.0,  74.0,  78.0, "LD_POOL:ball",  0x0E2B19FF);
    KGK_AddSpr(166.0, 147.0,  64.0,  68.0, "LD_POOL:ball",  0x07120BFF);

    // 5. Right Owned Vehicles List Card
    KGK_AddSpr(284.0, 130.0, 236.0, 238.0, "LD_SPAC:white", colCard);
    KGK_AddSpr(284.0, 130.0, 236.0,  18.0, "LD_SPAC:white", 0x22E61722);
    KGK_AddTxt(292.0, 134.0, "DAFTAR KENDARAAN PRIBADI", 2, 0.155, 0.78, 1, 0x52FF2EFF);
    KGK_AddSpr(284.0, 322.0, 236.0,   1.0, "LD_SPAC:white", 0x0E2B1977);

    // 6. Floating Close Medallion (X)
    KGK_AddSpr(512.0,  81.0,  24.0,  26.0, "LD_POOL:ball",  0x52FF2ECC);
    gKGK_BtnClose = TextDrawCreate(514.0, 83.2, "LD_POOL:ball");
    TextDrawFont(gKGK_BtnClose, 4);
    TextDrawTextSize(gKGK_BtnClose, 20.0, 21.6);
    TextDrawColor(gKGK_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKGK_BtnClose, 1);
    KGK_AddTxt(524.0,  89.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    // 7. 5 Interactive Vehicle Row Hitboxes
    for (new r = 0; r < KGK_ROW_COUNT; r++) {
        new Float:ry = 154.0 + float(r) * 29.0;
        gKGK_RowBtn[r] = TextDrawCreate(290.0, ry, "LD_SPAC:white");
        TextDrawFont(gKGK_RowBtn[r], 4);
        TextDrawTextSize(gKGK_RowBtn[r], 224.0, 24.5);
        TextDrawColor(gKGK_RowBtn[r], 0x07120BE6);
        TextDrawSetSelectable(gKGK_RowBtn[r], 1);
    }

    // 8. Pagination [< PREV] [NEXT >]
    gKGK_BtnPrev = TextDrawCreate(310.0, 304.0, "< PREV");
    TextDrawFont(gKGK_BtnPrev, 2);
    TextDrawLetterSize(gKGK_BtnPrev, 0.145, 0.72);
    TextDrawTextSize(gKGK_BtnPrev, 14.0, 38.0);
    TextDrawAlignment(gKGK_BtnPrev, 2);
    TextDrawColor(gKGK_BtnPrev, 0xE2E8F0FF);
    TextDrawUseBox(gKGK_BtnPrev, 1);
    TextDrawBoxColor(gKGK_BtnPrev, 0x0E2B19E8);
    TextDrawSetOutline(gKGK_BtnPrev, 0);
    TextDrawSetShadow(gKGK_BtnPrev, 0);
    TextDrawSetProportional(gKGK_BtnPrev, 1);
    TextDrawSetSelectable(gKGK_BtnPrev, 1);

    gKGK_BtnNext = TextDrawCreate(494.0, 304.0, "NEXT >");
    TextDrawFont(gKGK_BtnNext, 2);
    TextDrawLetterSize(gKGK_BtnNext, 0.145, 0.72);
    TextDrawTextSize(gKGK_BtnNext, 14.0, 38.0);
    TextDrawAlignment(gKGK_BtnNext, 2);
    TextDrawColor(gKGK_BtnNext, 0xE2E8F0FF);
    TextDrawUseBox(gKGK_BtnNext, 1);
    TextDrawBoxColor(gKGK_BtnNext, 0x0E2B19E8);
    TextDrawSetOutline(gKGK_BtnNext, 0);
    TextDrawSetShadow(gKGK_BtnNext, 0);
    TextDrawSetProportional(gKGK_BtnNext, 1);
    TextDrawSetSelectable(gKGK_BtnNext, 1);

    // 9. 3 Bottom Action Pills (KELUARKAN / SIMPAN MOBIL / GPS MOBIL)
    static const Float:actX[KGK_ACT_COUNT] = { 290.0, 366.0, 442.0 };
    static const actCols[KGK_ACT_COUNT] = { 0x16A34AEE, 0x16B81AEE, 0xD97706EE };
    for (new a = 0; a < KGK_ACT_COUNT; a++) {
        gKGK_ActBtn[a] = TextDrawCreate(actX[a], 330.0, "LD_SPAC:white");
        TextDrawFont(gKGK_ActBtn[a], 4);
        TextDrawTextSize(gKGK_ActBtn[a], 72.0, 29.0);
        TextDrawColor(gKGK_ActBtn[a], actCols[a]);
        TextDrawSetSelectable(gKGK_ActBtn[a], 1);
    }

    gKGK_GCreated = true;
    return 1;
}

// ========================= LAZY PTD LIFECYCLE =========================

static KGK_AllocPTDs(playerid)
{
    gKGK_HdrTitle[playerid] = CreatePlayerTextDraw(playerid, 122.0, 102.0, "GARASI KOTA");
    PlayerTextDrawFont(playerid, gKGK_HdrTitle[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKGK_HdrTitle[playerid], 0.21, 0.96);
    PlayerTextDrawColor(playerid, gKGK_HdrTitle[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetShadow(playerid, gKGK_HdrTitle[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKGK_HdrTitle[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKGK_HdrTitle[playerid], 1);

    gKGK_HdrSub[playerid] = CreatePlayerTextDraw(playerid, 504.0, 104.0, "0 KENDARAAN");
    PlayerTextDrawFont(playerid, gKGK_HdrSub[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKGK_HdrSub[playerid], 0.155, 0.78);
    PlayerTextDrawAlignment(playerid, gKGK_HdrSub[playerid], 3);
    PlayerTextDrawColor(playerid, gKGK_HdrSub[playerid], 0x52FF2EFF);
    PlayerTextDrawSetShadow(playerid, gKGK_HdrSub[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKGK_HdrSub[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKGK_HdrSub[playerid], 1);

    gKGK_Spot3D[playerid] = CreatePlayerTextDraw(playerid, 162.0, 144.0, "_");
    PlayerTextDrawFont(playerid, gKGK_Spot3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKGK_Spot3D[playerid], 72.0, 76.0);
    PlayerTextDrawColor(playerid, gKGK_Spot3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKGK_Spot3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewModel(playerid, gKGK_Spot3D[playerid], 468);
    PlayerTextDrawSetPreviewRot(playerid, gKGK_Spot3D[playerid], -14.0, 0.0, -34.0, 1.02);

    gKGK_SpotTitle[playerid] = CreatePlayerTextDraw(playerid, 198.0, 230.0, "TIDAK ADA MOBIL");
    PlayerTextDrawFont(playerid, gKGK_SpotTitle[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKGK_SpotTitle[playerid], 0.18, 0.88);
    PlayerTextDrawAlignment(playerid, gKGK_SpotTitle[playerid], 2);
    PlayerTextDrawColor(playerid, gKGK_SpotTitle[playerid], 0x52FF2EFF);
    PlayerTextDrawSetShadow(playerid, gKGK_SpotTitle[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKGK_SpotTitle[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKGK_SpotTitle[playerid], 1);

    gKGK_SpotBody[playerid] = CreatePlayerTextDraw(playerid, 127.0, 247.0, "...");
    PlayerTextDrawFont(playerid, gKGK_SpotBody[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKGK_SpotBody[playerid], 0.155, 0.78);
    PlayerTextDrawTextSize(playerid, gKGK_SpotBody[playerid], 270.0, 120.0);
    PlayerTextDrawColor(playerid, gKGK_SpotBody[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetShadow(playerid, gKGK_SpotBody[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKGK_SpotBody[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKGK_SpotBody[playerid], 1);

    for (new r = 0; r < KGK_ROW_COUNT; r++) {
        new Float:ry = 161.5 + float(r) * 29.0;
        gKGK_RowTxt[playerid][r] = CreatePlayerTextDraw(playerid, 296.0, ry, "-");
        PlayerTextDrawFont(playerid, gKGK_RowTxt[playerid][r], 1);
        PlayerTextDrawLetterSize(playerid, gKGK_RowTxt[playerid][r], 0.165, 0.82);
        PlayerTextDrawTextSize(playerid, gKGK_RowTxt[playerid][r], 510.0, 20.0);
        PlayerTextDrawColor(playerid, gKGK_RowTxt[playerid][r], 0xF1F5F9EE);
        PlayerTextDrawSetShadow(playerid, gKGK_RowTxt[playerid][r], 0);
        PlayerTextDrawSetOutline(playerid, gKGK_RowTxt[playerid][r], 0);
        PlayerTextDrawSetProportional(playerid, gKGK_RowTxt[playerid][r], 1);
    }

    gKGK_PageTxt[playerid] = CreatePlayerTextDraw(playerid, 402.0, 305.0, "Hal 1 / 1");
    PlayerTextDrawFont(playerid, gKGK_PageTxt[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKGK_PageTxt[playerid], 0.155, 0.76);
    PlayerTextDrawAlignment(playerid, gKGK_PageTxt[playerid], 2);
    PlayerTextDrawColor(playerid, gKGK_PageTxt[playerid], 0xDCFCE7FF);
    PlayerTextDrawSetShadow(playerid, gKGK_PageTxt[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKGK_PageTxt[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKGK_PageTxt[playerid], 1);

    static const Float:actMidX[KGK_ACT_COUNT] = { 326.0, 402.0, 478.0 };
    static const actLbls[KGK_ACT_COUNT][16] = { "KELUARKAN", "SIMPAN MOBIL", "GPS MOBIL" };
    for (new a = 0; a < KGK_ACT_COUNT; a++) {
        gKGK_ActTxt[playerid][a] = CreatePlayerTextDraw(playerid, actMidX[a], 339.5, actLbls[a]);
        PlayerTextDrawFont(playerid, gKGK_ActTxt[playerid][a], 2);
        PlayerTextDrawLetterSize(playerid, gKGK_ActTxt[playerid][a], 0.145, 0.76);
        PlayerTextDrawAlignment(playerid, gKGK_ActTxt[playerid][a], 2);
        PlayerTextDrawColor(playerid, gKGK_ActTxt[playerid][a], 0xFFFFFFFF);
        PlayerTextDrawSetShadow(playerid, gKGK_ActTxt[playerid][a], 0);
        PlayerTextDrawSetOutline(playerid, gKGK_ActTxt[playerid][a], 0);
        PlayerTextDrawSetProportional(playerid, gKGK_ActTxt[playerid][a], 1);
    }
    return 1;
}

static KGK_Refresh(playerid)
{
    if (!g_KajurGarkotOpen[playerid]) return 0;

    // Collect all owned vehicles
    gKGK_OwnedCount[playerid] = 0;
    foreach (new c : DynamicVehicles) {
        if (Vehicle_IsOwner(playerid, c) && gKGK_OwnedCount[playerid] < KGK_MAX_OWNED) {
            gKGK_OwnedCars[playerid][gKGK_OwnedCount[playerid]++] = c;
        }
    }

    new total = gKGK_OwnedCount[playerid];
    new maxPage = (total > 0) ? ((total - 1) / KGK_ROW_COUNT) : 0;
    if (gKGK_Page[playerid] > maxPage) gKGK_Page[playerid] = maxPage;

    new gkIdx = gKGK_ActiveIdx[playerid];
    new gkTitle[40];
    if (gkIdx >= 0 && gkIdx < MAX_KAJUR_GARKOT && gKGK_Data[gkIdx][gkExists]) {
        KajurTab_SanitizeTD(gKGK_Data[gkIdx][gkName], gkTitle, sizeof(gkTitle));
    } else {
        format(gkTitle, sizeof(gkTitle), "GARASI KOTA");
    }

    PlayerTextDrawSetString(playerid, gKGK_HdrTitle[playerid], gkTitle);
    PlayerTextDrawShow(playerid, gKGK_HdrTitle[playerid]);
    PlayerTextDrawSetString(playerid, gKGK_HdrSub[playerid], sprintf("%d KENDARAAN", total));
    PlayerTextDrawShow(playerid, gKGK_HdrSub[playerid]);

    new start = gKGK_Page[playerid] * KGK_ROW_COUNT;
    new shown = 0;
    for (new r = 0; r < KGK_ROW_COUNT; r++) {
        new idx = start + r;
        if (idx < total) {
            new c = gKGK_OwnedCars[playerid][idx];
            new stTag[16];
            if (VehicleData[c][cImpounded] != -1) format(stTag, sizeof(stTag), "~r~IMPOUND");
            else if (VehicleData[c][cInsideInsurance] != 0) format(stTag, sizeof(stTag), "~y~ASURANSI");
            else if (VehicleData[c][cDespawn] == 1) format(stTag, sizeof(stTag), "~g~GARKOT");
            else format(stTag, sizeof(stTag), "~g~~h~AKTIF");

            new bool:sel = (r == gKGK_SelRow[playerid]);
            TextDrawShowForPlayer(playerid, gKGK_RowBtn[r]);
            PlayerTextDrawColor(playerid, gKGK_RowTxt[playerid][r], sel ? 0x52FF2EFF : 0xF1F5F9EE);
            PlayerTextDrawSetString(playerid, gKGK_RowTxt[playerid][r],
                sprintf("%s%s [%s] %s", sel ? "~g~~h~> " : "", GetVehicleNameByModel(VehicleData[c][cModel]), VehicleData[c][cPlate], stTag));
            PlayerTextDrawShow(playerid, gKGK_RowTxt[playerid][r]);
            shown++;
        } else {
            TextDrawHideForPlayer(playerid, gKGK_RowBtn[r]);
            PlayerTextDrawHide(playerid, gKGK_RowTxt[playerid][r]);
        }
    }

    if (shown == 0) {
        PlayerTextDrawSetPreviewModel(playerid, gKGK_Spot3D[playerid], 468);
        PlayerTextDrawSetPreviewVehCol(playerid, gKGK_Spot3D[playerid], 79, 1);
        PlayerTextDrawShow(playerid, gKGK_Spot3D[playerid]);
        PlayerTextDrawSetString(playerid, gKGK_SpotTitle[playerid], "~y~GARASI KOSONG");
        PlayerTextDrawShow(playerid, gKGK_SpotTitle[playerid]);
        PlayerTextDrawSetString(playerid, gKGK_SpotBody[playerid],
            "~w~Kamu belum memiliki~n~kendaraan pribadi.~n~~n~~g~~h~Warga baru? Ketik~n~~y~/starterpack ~w~untuk~n~motor Sanchez gratis!");
        PlayerTextDrawShow(playerid, gKGK_SpotBody[playerid]);
    } else {
        if (gKGK_SelRow[playerid] >= shown) gKGK_SelRow[playerid] = 0;
        new sc = gKGK_OwnedCars[playerid][start + gKGK_SelRow[playerid]];
        new Float:fuel = 100.0, Float:vhp = VehicleData[sc][cHealth];
        if (IsValidVehicle(VehicleData[sc][cVehicle])) {
            fuel = CoreVehicles[VehicleData[sc][cVehicle]][vehFuel];
            GetVehicleHealth(VehicleData[sc][cVehicle], vhp);
        }
        new Float:hpPct = ((vhp - 250.0) / 750.0) * 100.0;
        if (hpPct < 0.0) hpPct = 0.0; else if (hpPct > 100.0) hpPct = 100.0;

        new statusTxt[24];
        if (VehicleData[sc][cImpounded] != -1) format(statusTxt, sizeof(statusTxt), "~r~DI IMPOUND SAPD");
        else if (VehicleData[sc][cInsideInsurance] != 0) format(statusTxt, sizeof(statusTxt), "~y~DI ASURANSI");
        else if (VehicleData[sc][cDespawn] == 1) format(statusTxt, sizeof(statusTxt), "~g~TERSIMPAN DI GARKOT");
        else format(statusTxt, sizeof(statusTxt), "~g~~h~TERPARKIR DI LUAR");

        PlayerTextDrawSetPreviewModel(playerid, gKGK_Spot3D[playerid], VehicleData[sc][cModel]);
        PlayerTextDrawSetPreviewVehCol(playerid, gKGK_Spot3D[playerid], VehicleData[sc][cColor1], VehicleData[sc][cColor2]);
        PlayerTextDrawShow(playerid, gKGK_Spot3D[playerid]);

        PlayerTextDrawSetString(playerid, gKGK_SpotTitle[playerid], sprintf("~g~~h~%s", GetVehicleNameByModel(VehicleData[sc][cModel])));
        PlayerTextDrawShow(playerid, gKGK_SpotTitle[playerid]);

        PlayerTextDrawSetString(playerid, gKGK_SpotBody[playerid],
            sprintf("~w~Plat: ~y~%s~n~~w~Bensin: ~g~%.0f%%~n~~w~Mesin: ~g~~h~%.0f%%~n~~w~Asuransi: ~w~%d~n~~w~Status:~n~%s",
                VehicleData[sc][cPlate], fuel, hpPct, VehicleData[sc][cInsurance], statusTxt));
        PlayerTextDrawShow(playerid, gKGK_SpotBody[playerid]);
    }

    PlayerTextDrawSetString(playerid, gKGK_PageTxt[playerid], sprintf("Hal %d / %d", gKGK_Page[playerid] + 1, maxPage + 1));
    PlayerTextDrawShow(playerid, gKGK_PageTxt[playerid]);
    if (maxPage > 0) {
        TextDrawShowForPlayer(playerid, gKGK_BtnPrev);
        TextDrawShowForPlayer(playerid, gKGK_BtnNext);
    } else {
        TextDrawHideForPlayer(playerid, gKGK_BtnPrev);
        TextDrawHideForPlayer(playerid, gKGK_BtnNext);
    }

    for (new a = 0; a < KGK_ACT_COUNT; a++) {
        TextDrawShowForPlayer(playerid, gKGK_ActBtn[a]);
        PlayerTextDrawShow(playerid, gKGK_ActTxt[playerid][a]);
    }
    return 1;
}

forward KajurGarkot_Close(playerid, bool:cancelSelect);
public KajurGarkot_Close(playerid, bool:cancelSelect)
{
    if (!g_KajurGarkotOpen[playerid]) return 0;

    for (new i = 0; i < gKGK_GCount; i++) TextDrawHideForPlayer(playerid, gKGK_G[i]);
    TextDrawHideForPlayer(playerid, gKGK_BtnClose);
    TextDrawHideForPlayer(playerid, gKGK_BtnPrev);
    TextDrawHideForPlayer(playerid, gKGK_BtnNext);
    for (new r = 0; r < KGK_ROW_COUNT; r++) TextDrawHideForPlayer(playerid, gKGK_RowBtn[r]);
    for (new a = 0; a < KGK_ACT_COUNT; a++) TextDrawHideForPlayer(playerid, gKGK_ActBtn[a]);

    if (gKGK_HdrTitle[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGK_HdrTitle[playerid]);  gKGK_HdrTitle[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKGK_HdrSub[playerid]    != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGK_HdrSub[playerid]);    gKGK_HdrSub[playerid]    = PlayerText:INVALID_TEXT_DRAW; }
    if (gKGK_Spot3D[playerid]    != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGK_Spot3D[playerid]);    gKGK_Spot3D[playerid]    = PlayerText:INVALID_TEXT_DRAW; }
    if (gKGK_SpotTitle[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGK_SpotTitle[playerid]); gKGK_SpotTitle[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKGK_SpotBody[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGK_SpotBody[playerid]);  gKGK_SpotBody[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKGK_PageTxt[playerid]   != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGK_PageTxt[playerid]);   gKGK_PageTxt[playerid]   = PlayerText:INVALID_TEXT_DRAW; }
    for (new r = 0; r < KGK_ROW_COUNT; r++) {
        if (gKGK_RowTxt[playerid][r] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGK_RowTxt[playerid][r]); gKGK_RowTxt[playerid][r] = PlayerText:INVALID_TEXT_DRAW; }
    }
    for (new a = 0; a < KGK_ACT_COUNT; a++) {
        if (gKGK_ActTxt[playerid][a] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKGK_ActTxt[playerid][a]); gKGK_ActTxt[playerid][a] = PlayerText:INVALID_TEXT_DRAW; }
    }

    g_KajurGarkotOpen[playerid] = false;
    gKGK_ActiveIdx[playerid] = -1;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurGarkot_Open(playerid, gkIdx);
public KajurGarkot_Open(playerid, gkIdx)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid)) return 0;
    if (gkIdx < 0 || gkIdx >= MAX_KAJUR_GARKOT || !gKGK_Data[gkIdx][gkExists]) return 0;

    if (!gKGK_GCreated) KGK_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 10);
    if (g_KajurGarkotOpen[playerid]) KajurGarkot_Close(playerid, false);

    g_KajurGarkotOpen[playerid] = true;
    gKGK_ActiveIdx[playerid] = gkIdx;
    gKGK_Page[playerid] = 0;
    gKGK_SelRow[playerid] = 0;
    gKGK_OpenTick[playerid] = GetTickCount();

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKGK_GCount; i++) TextDrawShowForPlayer(playerid, gKGK_G[i]);
    TextDrawShowForPlayer(playerid, gKGK_BtnClose);

    KGK_AllocPTDs(playerid);
    KGK_Refresh(playerid);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= WITHDRAW / STORE ACTIONS =========================

static KGK_WithdrawCar(playerid, carIdx)
{
    new gkIdx = gKGK_ActiveIdx[playerid];
    if (gkIdx < 0 || gkIdx >= MAX_KAJUR_GARKOT || !gKGK_Data[gkIdx][gkExists]) return 0;
    if (!IsPlayerInRangeOfPoint(playerid, 14.0, gKGK_Data[gkIdx][gkX], gKGK_Data[gkIdx][gkY], gKGK_Data[gkIdx][gkZ])) {
        KajurGarkot_Close(playerid, true);
        return SendErrorMessage(playerid, "Kamu terlalu jauh dari Garasi Kota!");
    }
    if (!Iter_Contains(DynamicVehicles, carIdx) || !Vehicle_IsOwner(playerid, carIdx)) return 0;

    if (VehicleData[carIdx][cImpounded] != -1)
        return ShowKajurToast(playerid, TOAST_ERROR, "DI IMPOUND", "Kendaraan ini sedang disita (Impound) oleh SAPD!", 4000);
    if (VehicleData[carIdx][cInsideInsurance] != 0)
        return ShowKajurToast(playerid, TOAST_ERROR, "DI ASURANSI", "Kendaraan ini sedang berada di gedung Asuransi!", 4000);
    if (VehicleData[carIdx][cDespawn] == 0 && IsValidVehicle(VehicleData[carIdx][cVehicle]) && GetVehicleVirtualWorld(VehicleData[carIdx][cVehicle]) == 0)
        return ShowKajurToast(playerid, TOAST_WARNING, "SUDAH DI LUAR", "Kendaraan ini sudah terparkir di luar! Klik GPS MOBIL untuk melacaknya.", 4000);

    new Float:sx = gKGK_Data[gkIdx][gkSpawnX];
    new Float:sy = gKGK_Data[gkIdx][gkSpawnY];
    new Float:sz = gKGK_Data[gkIdx][gkSpawnZ];
    new Float:sa = gKGK_Data[gkIdx][gkSpawnA];

    VehicleData[carIdx][cPos][0] = sx;
    VehicleData[carIdx][cPos][1] = sy;
    VehicleData[carIdx][cPos][2] = sz;
    VehicleData[carIdx][cPos][3] = sa;
    VehicleData[carIdx][cInt] = 0;
    VehicleData[carIdx][cVw] = 0;
    VehicleData[carIdx][cDespawn] = 0;

    if (!IsValidVehicle(VehicleData[carIdx][cVehicle])) {
        Vehicle_Spawn(carIdx);
    }
    if (IsValidVehicle(VehicleData[carIdx][cVehicle])) {
        new vid = VehicleData[carIdx][cVehicle];
        LinkVehicleToInterior(vid, 0);
        SetVehicleVirtualWorld(vid, 0);
        SetVehiclePos(vid, sx, sy, sz + 0.35);
        SetVehicleZAngle(vid, sa);
    }

    if (VehicleData[carIdx][cID] > 0) {
        new q[128];
        mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_garkot_stored` WHERE `veh_sql_id` = %d", VehicleData[carIdx][cID]);
        mysql_tquery(g_iHandle, q);
    }
    Vehicle_Save(carIdx);

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "KENDARAAN KELUAR",
        sprintf("%s (%s) berhasil dikeluarkan di %s!", GetVehicleNameByModel(VehicleData[carIdx][cModel]), VehicleData[carIdx][cPlate], gKGK_Data[gkIdx][gkName]), 4500);
    CallLocalFunction("KajurOnb_Advance", "dd", playerid, 1);
    KajurGarkot_Close(playerid, true);
    return 1;
}

static KGK_StoreNearbyCar(playerid)
{
    new gkIdx = gKGK_ActiveIdx[playerid];
    if (gkIdx < 0 || gkIdx >= MAX_KAJUR_GARKOT || !gKGK_Data[gkIdx][gkExists]) return 0;
    if (!IsPlayerInRangeOfPoint(playerid, 14.0, gKGK_Data[gkIdx][gkX], gKGK_Data[gkIdx][gkY], gKGK_Data[gkIdx][gkZ])) {
        KajurGarkot_Close(playerid, true);
        return SendErrorMessage(playerid, "Kamu terlalu jauh dari Garasi Kota!");
    }

    new targetCar = -1;
    // Priority 1: Vehicle currently driven by player
    if (IsPlayerInAnyVehicle(playerid)) {
        new vid = GetPlayerVehicleID(playerid);
        new cid = Vehicle_GetID(vid);
        if (cid != -1 && Vehicle_IsOwner(playerid, cid)) {
            targetCar = cid;
        }
    }

    // Priority 2: Nearest owned active vehicle within 18m of this Garasi Kota
    if (targetCar == -1) {
        new Float:bestD = 18.0;
        foreach (new c : DynamicVehicles) {
            if (!Vehicle_IsOwner(playerid, c) || VehicleData[c][cDespawn] == 1) continue;
            if (VehicleData[c][cImpounded] != -1 || VehicleData[c][cInsideInsurance] != 0) continue;
            if (!IsValidVehicle(VehicleData[c][cVehicle]) || GetVehicleVirtualWorld(VehicleData[c][cVehicle]) != 0) continue;
            new Float:vx, Float:vy, Float:vz;
            GetVehiclePos(VehicleData[c][cVehicle], vx, vy, vz);
            new Float:d = VectorSize(vx - gKGK_Data[gkIdx][gkX], vy - gKGK_Data[gkIdx][gkY], vz - gKGK_Data[gkIdx][gkZ]);
            if (d <= bestD) {
                bestD = d;
                targetCar = c;
            }
        }
    }

    if (targetCar == -1) {
        ShowKajurToast(playerid, TOAST_WARNING, "TIDAK ADA KENDARAAN",
            "Dekatkan kendaraan pribadimu (maks 18m) ke Garasi Kota ini untuk menyimpannya!", 4000);
        return 0;
    }
    if (VehicleData[targetCar][cImpounded] != -1 || VehicleData[targetCar][cInsideInsurance] != 0 || VehicleData[targetCar][cDespawn] == 1) {
        return SendErrorMessage(playerid, "Kendaraan tidak dalam kondisi aktif untuk disimpan di Garasi Kota!");
    }

    new vid = VehicleData[targetCar][cVehicle];
    if (IsValidVehicle(vid)) {
        new Float:vhp;
        GetVehicleHealth(vid, vhp);
        if (vhp < 300.0) {
            return ShowKajurToast(playerid, TOAST_ERROR, "KENDARAAN TERBAKAR",
                "Kendaraan terlalu rusak/hampir meledak (< 300 HP)! Perbaiki dulu sebelum disimpan.", 4500);
        }
        // Safely eject anyone sitting inside
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && GetPlayerVehicleID(p) == vid) {
                RemovePlayerFromVehicle(p);
            }
        }
        VehicleData[targetCar][cDespawn] = 1;
        Vehicle_Save(targetCar);
        SetVehicleVirtualWorld(vid, 50000 + targetCar);
    }

    VehicleData[targetCar][cDespawn] = 1;
    KajurGarkot_MarkStored(targetCar, gKGK_Data[gkIdx][gkSqlId]);

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "KENDARAAN DISIMPAN",
        sprintf("%s (%s) aman disimpan di Garasi Kota!", GetVehicleNameByModel(VehicleData[targetCar][cModel]), VehicleData[targetCar][cPlate]), 4000);
    KGK_Refresh(playerid);
    return 1;
}

// ========================= CLICK HANDLER =========================

forward KajurGarkot_OnClickTD(playerid, Text:clickedid);
public KajurGarkot_OnClickTD(playerid, Text:clickedid)
{
    if (!g_KajurGarkotOpen[playerid]) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKGK_OpenTick[playerid] < 350) return 1;
        KajurGarkot_Close(playerid, false);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }
    if (clickedid == gKGK_BtnClose) {
        KajurGarkot_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    for (new r = 0; r < KGK_ROW_COUNT; r++) {
        if (clickedid == gKGK_RowBtn[r]) {
            new idx = gKGK_Page[playerid] * KGK_ROW_COUNT + r;
            if (idx < gKGK_OwnedCount[playerid]) {
                gKGK_SelRow[playerid] = r;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                KGK_Refresh(playerid);
            }
            return 1;
        }
    }

    if (clickedid == gKGK_BtnPrev) {
        if (gKGK_Page[playerid] > 0) {
            gKGK_Page[playerid]--;
            gKGK_SelRow[playerid] = 0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KGK_Refresh(playerid);
        }
        return 1;
    }
    if (clickedid == gKGK_BtnNext) {
        new maxPage = (gKGK_OwnedCount[playerid] > 0) ? ((gKGK_OwnedCount[playerid] - 1) / KGK_ROW_COUNT) : 0;
        if (gKGK_Page[playerid] < maxPage) {
            gKGK_Page[playerid]++;
            gKGK_SelRow[playerid] = 0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KGK_Refresh(playerid);
        }
        return 1;
    }

    // Action 0: KELUARKAN
    if (clickedid == gKGK_ActBtn[0]) {
        new idx = gKGK_Page[playerid] * KGK_ROW_COUNT + gKGK_SelRow[playerid];
        if (idx >= 0 && idx < gKGK_OwnedCount[playerid]) {
            KGK_WithdrawCar(playerid, gKGK_OwnedCars[playerid][idx]);
        }
        return 1;
    }
    // Action 1: SIMPAN MOBIL
    if (clickedid == gKGK_ActBtn[1]) {
        KGK_StoreNearbyCar(playerid);
        return 1;
    }
    // Action 2: GPS MOBIL
    if (clickedid == gKGK_ActBtn[2]) {
        new idx = gKGK_Page[playerid] * KGK_ROW_COUNT + gKGK_SelRow[playerid];
        if (idx >= 0 && idx < gKGK_OwnedCount[playerid]) {
            new c = gKGK_OwnedCars[playerid][idx];
            if (VehicleData[c][cDespawn] == 1) {
                ShowKajurToast(playerid, TOAST_INFO, "DI GARASI KOTA", "Kendaraan ini sedang tersimpan aman di Garasi Kota. Klik KELUARKAN!", 4000);
            } else if (IsValidVehicle(VehicleData[c][cVehicle])) {
                new Float:vx, Float:vy, Float:vz;
                GetVehiclePos(VehicleData[c][cVehicle], vx, vy, vz);
                SetPlayerCheckpoint(playerid, vx, vy, vz, 5.0);
                ShowKajurToast(playerid, TOAST_SUCCESS, "GPS AKTIF", sprintf("Lokasi %s (%s) ditandai di peta!", GetVehicleNameByModel(VehicleData[c][cModel]), VehicleData[c][cPlate]), 4000);
                KajurGarkot_Close(playerid, true);
            }
        }
        return 1;
    }
    return 1;
}

// ========================= PLAYER & ADMIN COMMANDS =========================

CMD:garkot(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return SendErrorMessage(playerid, "Kamu belum spawn.");
    if (g_KajurGarkotOpen[playerid]) {
        KajurGarkot_Close(playerid, true);
        return 1;
    }
    new idx = KajurGarkot_GetNearest(playerid, 10.0);
    if (idx == -1) {
        return ShowKajurToast(playerid, TOAST_WARNING, "DI LUAR GARASI KOTA",
            "Kamu tidak berada di dekat Garasi Kota! Ketik /listgarkot untuk melihat lokasi & GPS.", 4500);
    }
    KajurGarkot_Open(playerid, idx);
    return 1;
}

CMD:addgarkot(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5) return PermissionError(playerid);
    if (isnull(params)) return SendSyntaxMessage(playerid, "/addgarkot [Nama Garasi Kota] (Contoh: /addgarkot Garasi Kota City Hall)");

    new slot = -1;
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        if (!gKGK_Data[i][gkExists]) { slot = i; break; }
    }
    if (slot == -1) return SendErrorMessage(playerid, "Batas maksimal Garasi Kota (%d) sudah tercapai!", MAX_KAJUR_GARKOT);

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);

    // Default spawn point 4.0m in front of admin!
    new Float:sx = x + (4.0 * floatsin(-a, degrees));
    new Float:sy = y + (4.0 * floatcos(-a, degrees));

    new cleanName[40];
    KajurTab_SanitizeTD(params, cleanName, sizeof(cleanName));

    new q[320];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_garkot` (`name`, `x`, `y`, `z`, `sx`, `sy`, `sz`, `sa`) VALUES ('%e', %.4f, %.4f, %.4f, %.4f, %.4f, %.4f, %.4f)",
        cleanName, x, y, z, sx, sy, z, a
    );
    new Cache:res = mysql_query(g_iHandle, q);
    new sqlid = cache_insert_id();
    cache_delete(res);
    if (sqlid <= 0) {
        return SendErrorMessage(playerid, "Gagal menyimpan Garasi Kota ke database!");
    }

    gKGK_Data[slot][gkExists] = true;
    gKGK_Data[slot][gkSqlId]  = sqlid;
    format(gKGK_Data[slot][gkName], 40, "%s", cleanName);
    gKGK_Data[slot][gkX] = x; gKGK_Data[slot][gkY] = y; gKGK_Data[slot][gkZ] = z;
    gKGK_Data[slot][gkSpawnX] = sx; gKGK_Data[slot][gkSpawnY] = sy; gKGK_Data[slot][gkSpawnZ] = z; gKGK_Data[slot][gkSpawnA] = a;
    KGK_CreateVisuals(slot);

    ShowKajurToast(playerid, TOAST_SUCCESS, "GARKOT DIBUAT", sprintf("Garasi Kota #%d '%s' berhasil dibuat!", sqlid, cleanName), 4500);
    SendServerMessage(playerid, "[GARKOT] Garasi Kota #%d "YELLOW"%s "WHITE"dibuat! Gunakan "CYAN"/setgarkotspawn %d "WHITE"untuk atur posisi spawn mobil.", sqlid, cleanName, sqlid);
    return 1;
}

CMD:setgarkotspawn(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5) return PermissionError(playerid);
    new sqlid;
    if (sscanf(params, "d", sqlid)) return SendSyntaxMessage(playerid, "/setgarkotspawn [ID Garasi Kota]");

    new slot = -1;
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        if (gKGK_Data[i][gkExists] && gKGK_Data[i][gkSqlId] == sqlid) { slot = i; break; }
    }
    if (slot == -1) return SendErrorMessage(playerid, "Garasi Kota #%d tidak ditemukan!", sqlid);

    new Float:x, Float:y, Float:z, Float:a;
    if (IsPlayerInAnyVehicle(playerid)) {
        new vid = GetPlayerVehicleID(playerid);
        GetVehiclePos(vid, x, y, z);
        GetVehicleZAngle(vid, a);
    } else {
        GetPlayerPos(playerid, x, y, z);
        GetPlayerFacingAngle(playerid, a);
    }

    gKGK_Data[slot][gkSpawnX] = x; gKGK_Data[slot][gkSpawnY] = y; gKGK_Data[slot][gkSpawnZ] = z; gKGK_Data[slot][gkSpawnA] = a;

    new q[224];
    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `kajur_garkot` SET `sx` = %.4f, `sy` = %.4f, `sz` = %.4f, `sa` = %.4f WHERE `id` = %d",
        x, y, z, a, sqlid
    );
    mysql_tquery(g_iHandle, q);

    ShowKajurToast(playerid, TOAST_SUCCESS, "SPAWN DIATUR", sprintf("Titik spawn kendaraan Garkot #%d (%s) berhasil disimpan!", sqlid, gKGK_Data[slot][gkName]), 4000);
    return 1;
}

CMD:delgarkot(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5) return PermissionError(playerid);
    new sqlid;
    if (sscanf(params, "d", sqlid)) return SendSyntaxMessage(playerid, "/delgarkot [ID Garasi Kota]");

    new slot = -1;
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        if (gKGK_Data[i][gkExists] && gKGK_Data[i][gkSqlId] == sqlid) { slot = i; break; }
    }
    if (slot == -1) return SendErrorMessage(playerid, "Garasi Kota #%d tidak ditemukan!", sqlid);

    KGK_DestroyVisuals(slot);
    gKGK_Data[slot][gkExists] = false;

    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_garkot` WHERE `id` = %d", sqlid);
    mysql_tquery(g_iHandle, q);

    ShowKajurToast(playerid, TOAST_INFO, "GARKOT DIHAPUS", sprintf("Garasi Kota #%d telah dihapus permanen.", sqlid), 4000);
    return 1;
}

CMD:listgarkot(playerid, params[])
{
    new str[2400], cnt = 0;
    format(str, sizeof(str), "ID\tNama Garasi Kota\tWilayah\n");
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        if (!gKGK_Data[i][gkExists]) continue;
        new line[128];
        format(line, sizeof(line), "#%d\t%s\t%s\n", gKGK_Data[i][gkSqlId], gKGK_Data[i][gkName],
            GetLocation(gKGK_Data[i][gkX], gKGK_Data[i][gkY], gKGK_Data[i][gkZ]));
        if (strlen(str) + strlen(line) + 8 < sizeof(str)) strcat(str, line);
        cnt++;
    }
    if (!cnt) strcat(str, "-\tBelum ada Garasi Kota\t-\n");
    Dialog_Show(playerid, KGarkotGPSList, DIALOG_STYLE_TABLIST_HEADERS, "Daftar Garasi Kota (Klik untuk GPS)", str, "Pasang GPS", "Tutup");
    return 1;
}

Dialog:KGarkotGPSList(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new cur = 0;
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        if (!gKGK_Data[i][gkExists]) continue;
        if (cur == listitem) {
            SetPlayerCheckpoint(playerid, gKGK_Data[i][gkX], gKGK_Data[i][gkY], gKGK_Data[i][gkZ], 4.5);
            ShowKajurToast(playerid, TOAST_SUCCESS, "GPS GARKOT AKTIF", sprintf("Rute dipasang ke %s!", gKGK_Data[i][gkName]), 4000);
            return 1;
        }
        cur++;
    }
    return 1;
}

// ========================= BOOT & LOAD HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_garkot` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `name` VARCHAR(40) NOT NULL,\
            `x` FLOAT NOT NULL,\
            `y` FLOAT NOT NULL,\
            `z` FLOAT NOT NULL,\
            `sx` FLOAT NOT NULL,\
            `sy` FLOAT NOT NULL,\
            `sz` FLOAT NOT NULL,\
            `sa` FLOAT NOT NULL DEFAULT 0,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;", false
    );

    mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_garkot_stored` (\
            `veh_sql_id` INT(11) NOT NULL,\
            `garkot_id` INT(11) NOT NULL DEFAULT 1,\
            `stored_at` INT(11) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`veh_sql_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;", false
    );

    // Seed Default Garkot #1 at LS Airport Parking if empty!
    new Cache:cRes = mysql_query(g_iHandle, "SELECT COUNT(`id`) AS c FROM `kajur_garkot`");
    new cnt = 0;
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "c", cnt);
    cache_delete(cRes);

    if (cnt == 0) {
        new sq[256];
        mysql_format(g_iHandle, sq, sizeof(sq),
            "INSERT INTO `kajur_garkot` (`id`, `name`, `x`, `y`, `z`, `sx`, `sy`, `sz`, `sa`) VALUES (1, 'Garasi Kota Bandara LS', %.4f, %.4f, %.4f, 1689.5000, -2252.0000, 13.5400, 180.0)",
            KAIRPORT_GARKOT_X, KAIRPORT_GARKOT_Y, KAIRPORT_GARKOT_Z
        );
        mysql_query(g_iHandle, sq, false);
    }

    // Load all Garasi Kota points!
    for (new i = 0; i < MAX_KAJUR_GARKOT; i++) {
        gKGK_Data[i][gkExists] = false;
        gKGK_Data[i][gkPickup] = -1;
        gKGK_Data[i][gkLabel] = Text3D:INVALID_3DTEXT_ID;
        gKGK_Data[i][gkMapIcon] = -1;
    }

    new Cache:res = mysql_query(g_iHandle, "SELECT `id`, `name`, `x`, `y`, `z`, `sx`, `sy`, `sz`, `sa` FROM `kajur_garkot` ORDER BY `id` ASC LIMIT 40");
    new rows = cache_num_rows();
    for (new r = 0; r < rows && r < MAX_KAJUR_GARKOT; r++) {
        gKGK_Data[r][gkExists] = true;
        cache_get_value_name_int(r, "id", gKGK_Data[r][gkSqlId]);
        cache_get_value_name(r, "name", gKGK_Data[r][gkName], 40);
        cache_get_value_name_float(r, "x", gKGK_Data[r][gkX]);
        cache_get_value_name_float(r, "y", gKGK_Data[r][gkY]);
        cache_get_value_name_float(r, "z", gKGK_Data[r][gkZ]);
        cache_get_value_name_float(r, "sx", gKGK_Data[r][gkSpawnX]);
        cache_get_value_name_float(r, "sy", gKGK_Data[r][gkSpawnY]);
        cache_get_value_name_float(r, "sz", gKGK_Data[r][gkSpawnZ]);
        cache_get_value_name_float(r, "sa", gKGK_Data[r][gkSpawnA]);
        KGK_CreateVisuals(r);
    }
    cache_delete(res);

    KGK_CreateGlobal();
    // Sync stored vehicles into Garkot Virtual World after dynamic vehicles finish loading!
    SetTimer("KajurGarkot_SyncStoredBoot", 5000, false);
    printf("[Green Line Module] Dynamic Garasi Kota loaded (%d lokasi aktif, Default LS Airport seeded).", rows);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    g_KajurGarkotOpen[playerid] = false;
    gKGK_ActiveIdx[playerid] = -1;
    gKGK_OwnedCount[playerid] = 0;
    gKGK_HornTick[playerid] = 0;
    gKGK_HdrTitle[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKGK_HdrSub[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gKGK_Spot3D[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gKGK_SpotTitle[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKGK_SpotBody[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKGK_PageTxt[playerid]   = PlayerText:INVALID_TEXT_DRAW;
    for (new r = 0; r < KGK_ROW_COUNT; r++) gKGK_RowTxt[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
    for (new a = 0; a < KGK_ACT_COUNT; a++) gKGK_ActTxt[playerid][a] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (g_KajurGarkotOpen[playerid]) KajurGarkot_Close(playerid, false);
    return 1;
}

// Instant Horn-to-Store at ANY Garasi Kota (PC [H/Caps] & Android Horn Button!)
hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 1;
    if (g_KajurGarkotOpen[playerid] || Dialog_Opened(playerid))
        return 1;
    if (GetPlayerState(playerid) != PLAYER_STATE_DRIVER)
        return 1;

    if ((newkeys & KEY_CROUCH) && !(oldkeys & KEY_CROUCH)) {
        new gkIdx = KajurGarkot_GetNearest(playerid, 12.0);
        if (gkIdx == -1) return 1;

        new tick = GetTickCount();
        if (tick - gKGK_HornTick[playerid] < 1500) return 1;
        gKGK_HornTick[playerid] = tick;

        new vid = GetPlayerVehicleID(playerid);
        new cid = Vehicle_GetID(vid);
        if (cid == -1 || !Vehicle_IsOwner(playerid, cid)) {
            ShowKajurToast(playerid, TOAST_WARNING, "BUKAN KENDARAANMU",
                "Hanya kendaraan pribadimu yang bisa dimasukkan ke Garasi Kota!", 3500);
            return 1;
        }
        if (VehicleData[cid][cImpounded] != -1 || VehicleData[cid][cInsideInsurance] != 0 || VehicleData[cid][cDespawn] == 1) {
            return ShowKajurToast(playerid, TOAST_ERROR, "TIDAK BISA DISIMPAN",
                "Kendaraan tidak valid untuk dimasukkan ke Garasi Kota!", 3500);
        }
        new Float:vhp;
        GetVehicleHealth(vid, vhp);
        if (vhp < 300.0) {
            return ShowKajurToast(playerid, TOAST_ERROR, "KENDARAAN TERBAKAR",
                "Kendaraan hampir meledak (< 300 HP)! Perbaiki dulu sebelum disimpan.", 4500);
        }

        // Eject driver & passengers cleanly before storing
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && GetPlayerVehicleID(p) == vid) {
                RemovePlayerFromVehicle(p);
            }
        }
        VehicleData[cid][cDespawn] = 1;
        Vehicle_Save(cid);
        SetVehicleVirtualWorld(vid, 50000 + cid);
        KajurGarkot_MarkStored(cid, gKGK_Data[gkIdx][gkSqlId]);

        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "MASUK GARASI KOTA",
            sprintf("%s (%s) otomatis tersimpan di %s!", GetVehicleNameByModel(VehicleData[cid][cModel]), VehicleData[cid][cPlate], gKGK_Data[gkIdx][gkName]), 4500);
        return 1;
    }
    return 1;
}
