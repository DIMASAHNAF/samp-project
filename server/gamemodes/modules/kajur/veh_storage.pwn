/*==============================================================================
    Kajur Roleplay - Dual-Panel 3D Trunk & Glovebox, Key Sharing, Alarm & Fake Plate
    Developer: hotwill
    Module: modules/kajur/veh_storage.pwn

    Features:
      - #6 Dual-Panel 3D Storage UI (NO /inv needed!):
           * Glovebox (Bagasi Dalam): [Y] inside cabin or /glovebox (5 slots, small items only)
           * Trunk (Bagasi Belakang): [ALT/N] behind rear bumper or /trunk (6-20 slots by class,
             opens physical trunk lid, blocked when locked or from inside cabin!)
           * Exclusive per-vehicle mutex lock -> 100% anti-duplication!
      - #7 Keyless Key Sharing (/bagikunci, /cabutkunci, /kunci) + Car Alarm Anti-Maling
           * Temporary shared keys (lock/trunk/glovebox only — never sell/give!)
           * Auto-alarm lights/horn + Owner alert when tampered/hotwired!
      - #8 Fake Plate (/pasangplatpalsu, /lepasplat, /cekplat) vs. ETLE SpeedCam
           * 30-min temporary fake plate fools ETLE SpeedCam automatic fines
           * LSPD /cekplat inspects VIN vs plate to expose Fake Plates!
==============================================================================*/

#if defined _KAJUR_VEHSTOR_INC
    #endinput
#endif
#define _KAJUR_VEHSTOR_INC

#define KVS_TYPE_GLOVEBOX       0
#define KVS_TYPE_TRUNK          1
#define KVS_MAX_PTD             84
#define KVS_ROWS_PER_PAGE       6
#define KVS_MAX_SHARED_KEYS     3

// Per-vehicle live states (0 DB overhead for temp keys/alarm/fake plate)
static gKVeh_BusyBy[MAX_VEHICLES] = {INVALID_PLAYER_ID, ...};
static gKVeh_SharedKey[MAX_VEHICLES][KVS_MAX_SHARED_KEYS];
static gKVeh_KeyDbID[MAX_VEHICLES] = {0, ...};
static gKVeh_AlarmUntil[MAX_VEHICLES] = {0, ...};
static bool:gKVeh_HasFakePlate[MAX_VEHICLES] = {false, ...};
static gKVeh_FakePlateStr[MAX_VEHICLES][16];
static gKVeh_FakePlateExp[MAX_VEHICLES] = {0, ...};

// Per-player Dual-Panel UI state
static bool:gKVS_Open[MAX_PLAYERS] = {false, ...};
static gKVS_OpenTick[MAX_PLAYERS] = {0, ...};
static gKVS_VehID[MAX_PLAYERS] = {INVALID_VEHICLE_ID, ...};
static gKVS_CarSlot[MAX_PLAYERS] = {-1, ...};
static gKVS_Type[MAX_PLAYERS] = {KVS_TYPE_TRUNK, ...};
static bool:gKVS_PoliceRaid[MAX_PLAYERS] = {false, ...};
static gKVS_LeftPage[MAX_PLAYERS] = {0, ...};
static gKVS_RightPage[MAX_PLAYERS] = {0, ...};
static gKVS_SelLeft[MAX_PLAYERS] = {-1, ...};
static gKVS_SelRight[MAX_PLAYERS] = {-1, ...};

// Mapped visible rows
static gKVS_LeftInvSlot[MAX_PLAYERS][KVS_ROWS_PER_PAGE];
static gKVS_RightDBID[MAX_PLAYERS][KVS_ROWS_PER_PAGE];
static gKVS_RightItemName[MAX_PLAYERS][KVS_ROWS_PER_PAGE][36];
static gKVS_RightItemModel[MAX_PLAYERS][KVS_ROWS_PER_PAGE];
static gKVS_RightItemQty[MAX_PLAYERS][KVS_ROWS_PER_PAGE];
static gKVS_RightTotalCount[MAX_PLAYERS] = {0, ...};

// Pending dialog transfer state
static gKVS_PendingDir[MAX_PLAYERS] = {0, ...}; // 1 = store, 2 = take
static gKVS_PendingSlot[MAX_PLAYERS] = {-1, ...};

// Lazy PlayerTextDraws (0 idle PTDs!)
static PlayerText:gKVS_TD[MAX_PLAYERS][KVS_MAX_PTD];
static gKVS_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKVS_BtnClose[MAX_PLAYERS];
static PlayerText:gKVS_BtnLeftRow[MAX_PLAYERS][KVS_ROWS_PER_PAGE];
static PlayerText:gKVS_BtnRightRow[MAX_PLAYERS][KVS_ROWS_PER_PAGE];
static PlayerText:gKVS_BtnLeftPrev[MAX_PLAYERS];
static PlayerText:gKVS_BtnLeftNext[MAX_PLAYERS];
static PlayerText:gKVS_BtnRightPrev[MAX_PLAYERS];
static PlayerText:gKVS_BtnRightNext[MAX_PLAYERS];
static PlayerText:gKVS_BtnStore[MAX_PLAYERS];
static PlayerText:gKVS_BtnTake[MAX_PLAYERS];
static PlayerText:gKVS_BtnKeys[MAX_PLAYERS];
static PlayerText:gKVS_BtnPlate[MAX_PLAYERS];

static gKVeh_TickTimer = -1;

// ========================= HELPERS & ACCESS CONTROL =========================

static KVS_Sanitize(const src[], dest[], maxLen)
{
    new j = 0, len = strlen(src);
    for (new i = 0; i < len && j < maxLen - 1; i++) {
        new ch = src[i];
        if (ch == '~' || ch == '|' || ch == '%' || ch == '\r' || ch == '\n') ch = ' ';
        else if (ch < 32 || ch > 126) ch = ' ';
        dest[j++] = ch;
    }
    dest[j] = EOS;
    if (!j) format(dest, maxLen, "-");
    return j;
}

static KVS_GetMaxSlots(modelid, storType)
{
    if (storType == KVS_TYPE_GLOVEBOX) return 5;
    // Bikes / small vehicles = 6, Trucks/Vans/SUVs = 20, Sedans/Sports = 14
    switch (modelid) {
        case 448, 461, 462, 463, 468, 471, 481, 509, 510, 521, 522, 523, 581, 586: return 6;
        case 403, 413, 414, 422, 433, 440, 455, 456, 459, 478, 482, 498, 499, 500, 505, 514, 515, 543, 554, 578, 579, 600, 605, 609: return 20;
    }
    return 14;
}

static bool:KVS_IsSmallGloveboxItem(const itemName[])
{
    // Glovebox only accepts small/quick items — blocks heavy rifles, crates, and oversized items!
    if (strfind(itemName, "AK-47", true) != -1 || strfind(itemName, "M4", true) != -1
        || strfind(itemName, "Shotgun", true) != -1 || strfind(itemName, "Rifle", true) != -1
        || strfind(itemName, "Sniper", true) != -1 || strfind(itemName, "MP5", true) != -1
        || strfind(itemName, "Chainsaw", true) != -1 || strfind(itemName, "Crate", true) != -1
        || strfind(itemName, "Backpack", true) != -1 || strfind(itemName, "Boombox", true) != -1)
    {
        return false;
    }
    return true;
}

KajurVeh_HasKeyAccess(playerid, vehicleid)
{
    if (!IsValidVehicle(vehicleid)) return 0;
    new carid = Vehicle_GetID(vehicleid);
    if (carid != -1 && Vehicle_IsOwner(playerid, carid)) return 1;
    if (carid != -1 && VehicleData[carid][cID] > 0 && gKVeh_KeyDbID[vehicleid] == VehicleData[carid][cID]) {
        new cid = PlayerData[playerid][pID];
        if (cid > 0) {
            for (new k = 0; k < KVS_MAX_SHARED_KEYS; k++) {
                if (gKVeh_SharedKey[vehicleid][k] == cid) return 1;
            }
        }
    }
    return 0;
}

forward KajurVeh_HasKeyAccessPub(playerid, vehicleid);
public KajurVeh_HasKeyAccessPub(playerid, vehicleid)
{
    return KajurVeh_HasKeyAccess(playerid, vehicleid);
}

forward KajurVehStor_OnVehDestroy(vehid);
public KajurVehStor_OnVehDestroy(vehid)
{
    if (vehid < 1 || vehid >= MAX_VEHICLES) return 0;
    new viewer = gKVeh_BusyBy[vehid];
    if (viewer != INVALID_PLAYER_ID && IsPlayerConnected(viewer) && gKVS_Open[viewer] && gKVS_VehID[viewer] == vehid) {
        KajurVehStor_Close(viewer, true);
    }
    gKVeh_BusyBy[vehid] = INVALID_PLAYER_ID;
    gKVeh_KeyDbID[vehid] = 0;
    gKVeh_AlarmUntil[vehid] = 0;
    gKVeh_HasFakePlate[vehid] = false;
    gKVeh_FakePlateStr[vehid][0] = EOS;
    gKVeh_FakePlateExp[vehid] = 0;
    for (new k = 0; k < KVS_MAX_SHARED_KEYS; k++) gKVeh_SharedKey[vehid][k] = 0;
    return 1;
}

static KVS_FindRearBumperVeh(playerid)
{
    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT) return INVALID_VEHICLE_ID;
    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);
    new bestVeh = INVALID_VEHICLE_ID;
    new Float:bestScore = 999.0;

    for (new v = 1; v < MAX_VEHICLES; v++) {
        if (!IsValidVehicle(v)) continue;
        if (GetVehicleVirtualWorld(v) != GetPlayerVirtualWorld(playerid)) continue;
        new carid = Vehicle_GetID(v);
        if (carid == -1 || VehicleData[carid][cID] <= 0) continue;

        new Float:vx, Float:vy, Float:vz, Float:va;
        GetVehiclePos(v, vx, vy, vz);
        if (floatabs(pz - vz) > 1.50) continue;

        new Float:dx = px - vx, Float:dy = py - vy;
        if ((dx * dx + dy * dy) > 49.0) continue; // fast 7m pre-reject

        GetVehicleZAngle(v, va);
        new Float:sx, Float:sy, Float:sz;
        GetVehicleModelInfo(GetVehicleModel(v), VEHICLE_MODEL_INFO_SIZE, sx, sy, sz);
        if (sy < 1.5) sy = 4.2;
        if (sx < 0.8) sx = 1.9;

        // Project player offset into vehicle local forward/right axes
        new Float:fx = -floatsin(va, degrees);
        new Float:fy = floatcos(va, degrees);
        new Float:rx = floatcos(va, degrees);
        new Float:ry = floatsin(va, degrees);

        new Float:localFwd  = (dx * fx) + (dy * fy);
        new Float:localSide = (dx * rx) + (dy * ry);
        new Float:halfLen = sy * 0.50;
        new Float:halfWid = sx * 0.48;

        // STRICT rear-bumper box: strictly behind rear bumper, NEVER side doors or front hood!
        if (localFwd > -(halfLen - 0.15) || localFwd < -(halfLen + 1.35)) continue;
        if (floatabs(localSide) > halfWid) continue;

        new Float:score = floatabs(localFwd + halfLen) + floatabs(localSide);
        if (score < bestScore) {
            bestScore = score;
            bestVeh = v;
        }
    }
    return bestVeh;
}

forward KajurVeh_NearTrunk(playerid);
public KajurVeh_NearTrunk(playerid)
{
    return (KVS_FindRearBumperVeh(playerid) != INVALID_VEHICLE_ID) ? 1 : 0;
}

// Exported for carsteal_speedcam.pwn!
forward KajurVeh_HasFakePlate(vehicleid);
public KajurVeh_HasFakePlate(vehicleid)
{
    if (vehicleid < 1 || vehicleid >= MAX_VEHICLES) return 0;
    if (gKVeh_HasFakePlate[vehicleid] && gettime() < gKVeh_FakePlateExp[vehicleid]) return 1;
    return 0;
}

// Exported Alarm trigger (usable from carsteal / lockpick / unauthorized entry!)
forward KajurVeh_TriggerAlarm(vehicleid, const reason[]);
public KajurVeh_TriggerAlarm(vehicleid, const reason[])
{
    if (!IsValidVehicle(vehicleid)) return 0;
    new engine, lights, alarm, doors, bonnet, boot, objective;
    GetVehicleParamsEx(vehicleid, engine, lights, alarm, doors, bonnet, boot, objective);
    SetVehicleParamsEx(vehicleid, engine, 1, 1, doors, bonnet, boot, objective);
    gKVeh_AlarmUntil[vehicleid] = gettime() + 18;

    new carid = Vehicle_GetID(vehicleid);
    if (carid != -1 && VehicleData[carid][cOwner] > 0) {
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && PlayerData[p][pID] == VehicleData[carid][cOwner]) {
                new Float:vx, Float:vy, Float:vz, vname[32];
                GetVehiclePos(vehicleid, vx, vy, vz);
                GetVehicleNameByVehicle(vehicleid, vname);
                ShowKajurToast(p, TOAST_ERROR, "ALARM MOBIL BERBUNYI!",
                    sprintf("%s di %s: %s", vname, GetLocation(vx, vy, vz), reason), 5500);
                PlayerPlaySound(p, 1056, 0.0, 0.0, 0.0);
                break;
            }
        }
    }
    return 1;
}

// ========================= LAZY DUAL-PANEL PTD BUILDERS =========================

static PlayerText:KVS_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKVS_TDCount[playerid] >= KVS_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKVS_TD[playerid][gKVS_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KVS_AddPreview(playerid, Float:x, Float:y, Float:w, Float:h, modelid)
{
    if (gKVS_TDCount[playerid] >= KVS_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, "_");
    PlayerTextDrawFont(playerid, td, 5);
    PlayerTextDrawTextSize(playerid, td, w, h);
    PlayerTextDrawBackgroundColor(playerid, td, 0x07120B00);
    PlayerTextDrawColor(playerid, td, 0xFFFFFFFF);
    PlayerTextDrawSetPreviewModel(playerid, td, (modelid > 0) ? modelid : 1279);
    PlayerTextDrawSetPreviewRot(playerid, td, -12.0, 0.0, -25.0, 1.0);
    gKVS_TD[playerid][gKVS_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KVS_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKVS_TDCount[playerid] >= KVS_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKVS_TD[playerid][gKVS_TDCount[playerid]++] = td;
    return td;
}

static KVS_DestroyUI(playerid)
{
    for (new i = 0; i < gKVS_TDCount[playerid]; i++) {
        if (gKVS_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKVS_TD[playerid][i]);
            gKVS_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKVS_TDCount[playerid] = 0;
    gKVS_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_BtnLeftPrev[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_BtnLeftNext[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_BtnRightPrev[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_BtnRightNext[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_BtnStore[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_BtnTake[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_BtnKeys[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_BtnPlate[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new r = 0; r < KVS_ROWS_PER_PAGE; r++) {
        gKVS_BtnLeftRow[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
        gKVS_BtnRightRow[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
    }
    return 1;
}

static KVS_SetBootLid(vehicleid, bool:openLid)
{
    if (!IsValidVehicle(vehicleid)) return 0;
    new engine, lights, alarm, doors, bonnet, boot, objective;
    GetVehicleParamsEx(vehicleid, engine, lights, alarm, doors, bonnet, boot, objective);
    SetVehicleParamsEx(vehicleid, engine, lights, alarm, doors, bonnet, openLid ? 1 : 0, objective);
    return 1;
}

static KVS_Render(playerid)
{
    if (!gKVS_Open[playerid]) return 0;
    new vehid = gKVS_VehID[playerid];
    new carid = gKVS_CarSlot[playerid];
    if (!IsValidVehicle(vehid) || carid == -1 || VehicleData[carid][cID] <= 0) {
        KajurVehStor_Close(playerid, true);
        return 0;
    }

    KVS_DestroyUI(playerid);

    new sType = gKVS_Type[playerid];
    new maxSlots = KVS_GetMaxSlots(GetVehicleModel(vehid), sType);

    // Collect player's inventory items (Left Column)
    new leftSlots[MAX_INVENTORY], leftTotal = 0;
    for (new i = 0; i < MAX_INVENTORY; i++) {
        if (InventoryData[playerid][i][invExists] && InventoryData[playerid][i][invQuantity] > 0) {
            leftSlots[leftTotal++] = i;
        }
    }
    new leftPages = (leftTotal > 0) ? ((leftTotal + KVS_ROWS_PER_PAGE - 1) / KVS_ROWS_PER_PAGE) : 1;
    if (gKVS_LeftPage[playerid] >= leftPages) gKVS_LeftPage[playerid] = leftPages - 1;
    if (gKVS_LeftPage[playerid] < 0) gKVS_LeftPage[playerid] = 0;

    // Fetch stored items from MySQL (Right Column)
    new q[220];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `id`, `item_name`, `item_model`, `quantity` FROM `kajur_veh_storage` WHERE `veh_db_id` = %d AND `stor_type` = %d ORDER BY `id` ASC",
        VehicleData[carid][cID], sType);
    new Cache:res = mysql_query(g_iHandle, q);
    new rightTotal = cache_num_rows();
    gKVS_RightTotalCount[playerid] = rightTotal;

    new rightPages = (rightTotal > 0) ? ((rightTotal + KVS_ROWS_PER_PAGE - 1) / KVS_ROWS_PER_PAGE) : 1;
    if (gKVS_RightPage[playerid] >= rightPages) gKVS_RightPage[playerid] = rightPages - 1;
    if (gKVS_RightPage[playerid] < 0) gKVS_RightPage[playerid] = 0;

    for (new r = 0; r < KVS_ROWS_PER_PAGE; r++) {
        gKVS_LeftInvSlot[playerid][r] = -1;
        gKVS_RightDBID[playerid][r] = 0;
        gKVS_RightItemName[playerid][r][0] = EOS;
        gKVS_RightItemModel[playerid][r] = 0;
        gKVS_RightItemQty[playerid][r] = 0;
    }

    new rightStart = gKVS_RightPage[playerid] * KVS_ROWS_PER_PAGE;
    for (new r = 0; r < KVS_ROWS_PER_PAGE; r++) {
        new idx = rightStart + r;
        if (idx >= rightTotal) break;
        cache_get_value_name_int(idx, "id", gKVS_RightDBID[playerid][r]);
        cache_get_value_name(idx, "item_name", gKVS_RightItemName[playerid][r], 36);
        cache_get_value_name_int(idx, "item_model", gKVS_RightItemModel[playerid][r]);
        cache_get_value_name_int(idx, "quantity", gKVS_RightItemQty[playerid][r]);
    }
    cache_delete(res);

    // --- Minimalist Kajur Glass Frame (x=124..516, y=106..372) ---
    KVS_AddSprite(playerid, 124.0, 106.0, 392.0, 266.0, "LD_SPAC:white", 0x07120BCC); // Glass Navy Body
    KVS_AddSprite(playerid, 124.0, 106.0, 392.0,  26.0, "LD_SPAC:white", 0x0E2B19E6); // Top Header Bar
    KVS_AddSprite(playerid, 124.0, 106.0, 392.0,   2.0, "LD_SPAC:white", 0x52FF2EFF); // Top Electric Sky Accent

    new vname[32], hdr[72];
    GetVehicleNameByVehicle(vehid, vname);
    format(hdr, sizeof(hdr), "%s - %s (%d/%d SLOT)",
        (sType == KVS_TYPE_GLOVEBOX) ? "BAGASI DALAM (GLOVEBOX)" : "BAGASI BELAKANG (TRUNK)",
        vname, rightTotal, maxSlots);
    KVS_AddText(playerid, 134.0, 113.5, hdr, 2, 0.165, 0.90, 1, 0xF8FAFCFF);

    // Red Close [X] Button
    gKVS_BtnClose[playerid] = KVS_AddSprite(playerid, 492.0, 111.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KVS_AddText(playerid, 501.0, 113.5, "X", 2, 0.16, 0.90, 2, 0xFFFFFFFF);

    // Column Subheaders
    KVS_AddText(playerid, 134.0, 137.0, sprintf("TAS KAMU (Hal %d/%d)", gKVS_LeftPage[playerid] + 1, leftPages), 2, 0.135, 0.72, 1, 0x8EFF78FF);
    KVS_AddText(playerid, 326.0, 137.0, sprintf("%s (Hal %d/%d)", (sType == KVS_TYPE_GLOVEBOX) ? "GLOVEBOX" : "BAGASI MOBIL", gKVS_RightPage[playerid] + 1, rightPages), 2, 0.135, 0.72, 1, 0x34D399FF);
    KVS_AddSprite(playerid, 319.5, 136.0, 1.2, 194.0, "LD_SPAC:white", 0x52FF2E44); // Center Divider

    // --- LEFT COLUMN: PLAYER INVENTORY (6 Rows with 3D Thumbnails) ---
    new leftStart = gKVS_LeftPage[playerid] * KVS_ROWS_PER_PAGE;
    for (new r = 0; r < KVS_ROWS_PER_PAGE; r++) {
        new Float:ry = 151.0 + (float(r) * 28.5);
        new idx = leftStart + r;
        if (idx < leftTotal) {
            new invSlot = leftSlots[idx];
            gKVS_LeftInvSlot[playerid][r] = invSlot;
            new bool:sel = (gKVS_SelLeft[playerid] == r);
            gKVS_BtnLeftRow[playerid][r] = KVS_AddSprite(playerid, 132.0, ry, 182.0, 25.0, "LD_SPAC:white", sel ? 0x0E2B19EE : 0x0E2B19C8, true);
            KVS_AddPreview(playerid, 134.0, ry + 1.0, 22.0, 23.0, InventoryData[playerid][invSlot][invModel]);

            new rawName[36], safeName[28];
            strunpack(rawName, InventoryData[playerid][invSlot][invItem]);
            KVS_Sanitize(rawName, safeName, sizeof(safeName));
            KVS_AddText(playerid, 159.0, ry + 7.0, safeName, 1, 0.16, 0.85, 1, 0xF8FAFCFF);
            KVS_AddText(playerid, 309.0, ry + 7.0, sprintf("x%d", InventoryData[playerid][invSlot][invQuantity]), 2, 0.135, 0.72, 3, 0x8EFF78FF);
        } else {
            KVS_AddSprite(playerid, 132.0, ry, 182.0, 25.0, "LD_SPAC:white", 0x07120B66);
        }
    }

    // --- RIGHT COLUMN: VEHICLE STORAGE (6 Rows with 3D Thumbnails) ---
    for (new r = 0; r < KVS_ROWS_PER_PAGE; r++) {
        new Float:ry = 151.0 + (float(r) * 28.5);
        if (gKVS_RightDBID[playerid][r] > 0) {
            new bool:sel = (gKVS_SelRight[playerid] == r);
            gKVS_BtnRightRow[playerid][r] = KVS_AddSprite(playerid, 326.0, ry, 182.0, 25.0, "LD_SPAC:white", sel ? 0x0B3D32EE : 0x0E2B19C8, true);
            KVS_AddPreview(playerid, 328.0, ry + 1.0, 22.0, 23.0, gKVS_RightItemModel[playerid][r]);

            new safeName[28];
            KVS_Sanitize(gKVS_RightItemName[playerid][r], safeName, sizeof(safeName));
            KVS_AddText(playerid, 353.0, ry + 7.0, safeName, 1, 0.16, 0.85, 1, 0xF8FAFCFF);
            KVS_AddText(playerid, 503.0, ry + 7.0, sprintf("x%d", gKVS_RightItemQty[playerid][r]), 2, 0.135, 0.72, 3, 0x34D399FF);
        } else {
            KVS_AddSprite(playerid, 326.0, ry, 182.0, 25.0, "LD_SPAC:white", 0x07120B66);
        }
    }

    // --- BOTTOM ACTION DOCK (y=338..363) ---
    gKVS_BtnLeftPrev[playerid] = KVS_AddSprite(playerid, 132.0, 338.0, 20.0, 22.0, "LD_SPAC:white", 0x12261AEE, true);
    KVS_AddText(playerid, 142.0, 343.0, "<", 2, 0.15, 0.82, 2, 0xE2E8F0FF);

    gKVS_BtnLeftNext[playerid] = KVS_AddSprite(playerid, 155.0, 338.0, 20.0, 22.0, "LD_SPAC:white", 0x12261AEE, true);
    KVS_AddText(playerid, 165.0, 343.0, ">", 2, 0.15, 0.82, 2, 0xE2E8F0FF);

    gKVS_BtnStore[playerid] = KVS_AddSprite(playerid, 181.0, 338.0, 74.0, 22.0, "LD_SPAC:white", 0x16A34AFF, true);
    KVS_AddText(playerid, 218.0, 344.0, "SIMPAN ->", 2, 0.135, 0.74, 2, 0xFFFFFFFF);

    gKVS_BtnTake[playerid] = KVS_AddSprite(playerid, 260.0, 338.0, 74.0, 22.0, "LD_SPAC:white", 0x16B81AFF, true);
    KVS_AddText(playerid, 297.0, 344.0, "<- AMBIL", 2, 0.135, 0.74, 2, 0xFFFFFFFF);

    gKVS_BtnKeys[playerid] = KVS_AddSprite(playerid, 339.0, 338.0, 62.0, 22.0, "LD_SPAC:white", 0x16B81AFF, true);
    KVS_AddText(playerid, 370.0, 344.0, "KUNCI", 2, 0.135, 0.74, 2, 0xFFFFFFFF);

    gKVS_BtnPlate[playerid] = KVS_AddSprite(playerid, 405.0, 338.0, 56.0, 22.0, "LD_SPAC:white", gKVeh_HasFakePlate[vehid] ? 0xD97706FF : 0x1E3A29FF, true);
    KVS_AddText(playerid, 433.0, 344.0, gKVeh_HasFakePlate[vehid] ? "LEPAS" : "PLAT", 2, 0.130, 0.72, 2, 0xFFFFFFFF);

    gKVS_BtnRightPrev[playerid] = KVS_AddSprite(playerid, 465.0, 338.0, 20.0, 22.0, "LD_SPAC:white", 0x12261AEE, true);
    KVS_AddText(playerid, 475.0, 343.0, "<", 2, 0.15, 0.82, 2, 0xE2E8F0FF);

    gKVS_BtnRightNext[playerid] = KVS_AddSprite(playerid, 488.0, 338.0, 20.0, 22.0, "LD_SPAC:white", 0x12261AEE, true);
    KVS_AddText(playerid, 498.0, 343.0, ">", 2, 0.15, 0.82, 2, 0xE2E8F0FF);

    for (new i = 0; i < gKVS_TDCount[playerid]; i++) {
        if (gKVS_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKVS_TD[playerid][i]);
    }
    return 1;
}

// ========================= OPEN / CLOSE DUAL-PANEL STORAGE =========================

forward KajurVehStor_Close(playerid, bool:cancelSel);
public KajurVehStor_Close(playerid, bool:cancelSel)
{
    if (!gKVS_Open[playerid]) return 0;

    new vehid = gKVS_VehID[playerid];
    if (vehid >= 1 && vehid < MAX_VEHICLES) {
        if (gKVeh_BusyBy[vehid] == playerid) gKVeh_BusyBy[vehid] = INVALID_PLAYER_ID;
        if (gKVS_Type[playerid] == KVS_TYPE_TRUNK && IsValidVehicle(vehid)) {
            KVS_SetBootLid(vehid, false);
        }
    }

    KVS_DestroyUI(playerid);
    if (gKVS_Type[playerid] == KVS_TYPE_TRUNK && IsPlayerConnected(playerid) && GetPlayerState(playerid) == PLAYER_STATE_ONFOOT) {
        ClearAnimations(playerid, 1);
    }
    gKVS_Open[playerid] = false;
    gKVS_VehID[playerid] = INVALID_VEHICLE_ID;
    gKVS_CarSlot[playerid] = -1;
    gKVS_PoliceRaid[playerid] = false;
    KajurUI_SetModalBusy(playerid, false);

    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

forward KajurVehStor_Open(playerid, storType, bool:policeRaid);
public KajurVehStor_Open(playerid, storType, bool:policeRaid)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid)) return 0;
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1)
        return SendErrorMessage(playerid, "Kamu tidak bisa membuka bagasi sekarang.");

    new vehid = INVALID_VEHICLE_ID;
    if (storType == KVS_TYPE_GLOVEBOX) {
        if (!IsPlayerInAnyVehicle(playerid))
            return SendErrorMessage(playerid, "Kamu harus duduk di dalam kabin kendaraan untuk membuka Glovebox!");
        if (GetPlayerVehicleSeat(playerid) > 1)
            return SendErrorMessage(playerid, "Glovebox hanya bisa dijangkau dari kursi depan (Supir / Penumpang Depan).");
        vehid = GetPlayerVehicleID(playerid);
    } else {
        if (IsPlayerInAnyVehicle(playerid))
            return SendErrorMessage(playerid, "Keluar dari kendaraan dan berdiri di belakang bemper untuk membuka Bagasi Belakang!");
        vehid = KVS_FindRearBumperVeh(playerid);
        if (vehid == INVALID_VEHICLE_ID)
            return SendErrorMessage(playerid, "Berdirilah tepat di belakang bemper kendaraan milikmu untuk membuka Bagasi!");
    }

    new carid = Vehicle_GetID(vehid);
    if (carid == -1 || VehicleData[carid][cID] <= 0 || (!policeRaid && VehicleData[carid][cOwner] <= 0))
        return SendErrorMessage(playerid, "Kendaraan ini tidak memiliki bagasi permanen.");

    // Security & anti-abuse checks
    if (!policeRaid) {
        if (storType == KVS_TYPE_TRUNK && VehicleData[carid][cLocked] && !KajurVeh_HasKeyAccess(playerid, vehid))
            return SendErrorMessage(playerid, "Bagasi terkunci! Buka kunci mobil dulu (/kunci) atau minta kunci ke pemilik.");
        if (!KajurVeh_HasKeyAccess(playerid, vehid) && VehicleData[carid][cLocked])
            return SendErrorMessage(playerid, "Kamu tidak memiliki kunci kendaraan ini.");
    }

    // Exclusive vehicle storage lock (anti-duplication!)
    if (gKVeh_BusyBy[vehid] != INVALID_PLAYER_ID && gKVeh_BusyBy[vehid] != playerid && IsPlayerConnected(gKVeh_BusyBy[vehid]))
        return SendErrorMessage(playerid, "Bagasi kendaraan ini sedang dibuka oleh warga lain!");

    if (g_KajurInvOpen[playerid]) KajurInv_Close(playerid, false);
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);
    if (gKVS_Open[playerid]) KajurVehStor_Close(playerid, false);

    gKVeh_BusyBy[vehid] = playerid;
    gKVS_Open[playerid] = true;
    KajurUI_SetModalBusy(playerid, true);
    gKVS_OpenTick[playerid] = GetTickCount();
    gKVS_VehID[playerid] = vehid;
    gKVS_CarSlot[playerid] = carid;
    gKVS_Type[playerid] = storType;
    gKVS_PoliceRaid[playerid] = policeRaid;
    gKVS_LeftPage[playerid] = 0;
    gKVS_RightPage[playerid] = 0;
    gKVS_SelLeft[playerid] = -1;
    gKVS_SelRight[playerid] = -1;

    if (storType == KVS_TYPE_TRUNK) {
        new Float:va;
        GetVehicleZAngle(vehid, va);
        SetPlayerFacingAngle(playerid, va);
        ApplyAnimation(playerid, "BD_FIRE", "wash_up", 4.1, 1, 0, 0, 0, 0, 1);
        KVS_SetBootLid(vehid, true);
        cmd_ame(playerid, "membuka pintu bagasi belakang dan memeriksa isi bagasi");
    } else {
        cmd_ame(playerid, "membuka laci dashboard (glovebox) kendaraan");
    }

    KVS_Render(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= TRANSFER EXECUTION (ANTI-DUPE ATOMIC) =========================

static bool:KVS_RevalidateSession(playerid)
{
    if (!gKVS_Open[playerid] || !IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid)) return false;
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1) {
        KajurVehStor_Close(playerid, true);
        SendErrorMessage(playerid, "Akses bagasi dibatalkan karena kondisi karakter.");
        return false;
    }
    new carid = gKVS_CarSlot[playerid];
    new vehid = gKVS_VehID[playerid];
    if (carid < 0 || !Iter_Contains(DynamicVehicles, carid) || !IsValidVehicle(vehid) || VehicleData[carid][cVehicle] != vehid) {
        KajurVehStor_Close(playerid, true);
        SendErrorMessage(playerid, "Kendaraan bagasi tidak lagi valid.");
        return false;
    }
    if (GetVehicleVirtualWorld(vehid) != GetPlayerVirtualWorld(playerid)) {
        KajurVehStor_Close(playerid, true);
        SendErrorMessage(playerid, "Kendaraan berpindah virtual world.");
        return false;
    }
    if (gKVS_Type[playerid] == KVS_TYPE_GLOVEBOX) {
        if (!IsPlayerInVehicle(playerid, vehid) || GetPlayerVehicleSeat(playerid) > 1) {
            KajurVehStor_Close(playerid, true);
            SendErrorMessage(playerid, "Kamu harus duduk di kursi depan kendaraan ini.");
            return false;
        }
    } else {
        new Float:vx, Float:vy, Float:vz;
        GetVehiclePos(vehid, vx, vy, vz);
        if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT || !IsPlayerInRangeOfPoint(playerid, 7.0, vx, vy, vz)) {
            KajurVehStor_Close(playerid, true);
            SendErrorMessage(playerid, "Kamu terlalu jauh dari bagasi kendaraan.");
            return false;
        }
    }
    if (!gKVS_PoliceRaid[playerid]) {
        if (VehicleData[carid][cOwner] <= 0 || (VehicleData[carid][cLocked] && !KajurVeh_HasKeyAccess(playerid, vehid))) {
            KajurVehStor_Close(playerid, true);
            SendErrorMessage(playerid, "Bagasi terkunci atau kamu tidak punya kunci.");
            return false;
        }
    }
    return true;
}

static KVS_ExecuteStore(playerid, invSlot, qty)
{
    if (!KVS_RevalidateSession(playerid)) return 0;
    if (invSlot < 0 || invSlot >= MAX_INVENTORY) return 0;
    if (!InventoryData[playerid][invSlot][invExists] || InventoryData[playerid][invSlot][invQuantity] < qty || qty < 1)
        return SendErrorMessage(playerid, "Jumlah item di tas tidak mencukupi!");

    new carid = gKVS_CarSlot[playerid];
    new vehid = gKVS_VehID[playerid];

    new itemName[36], itemModel = InventoryData[playerid][invSlot][invModel];
    strunpack(itemName, InventoryData[playerid][invSlot][invItem]);

    // Block storing bound items or heavy items in Glovebox
    if (!strcmp(itemName, "GL Tablet", true) || !strcmp(itemName, "Kunci Gubuk", true))
        return SendErrorMessage(playerid, "Item pribadi (%s) tidak bisa disimpan ke bagasi.", itemName);
    if (!strcmp(itemName, "Mask", true) && PlayerData[playerid][pMaskOn])
        return SendErrorMessage(playerid, "Lepas terlebih dahulu masker yang sedang dipakai.");
    if (gKVS_Type[playerid] == KVS_TYPE_GLOVEBOX && !KVS_IsSmallGloveboxItem(itemName))
        return SendErrorMessage(playerid, "Item terlalu besar untuk Glovebox! Simpan di Bagasi Belakang (Trunk).");

    new maxSlots = KVS_GetMaxSlots(GetVehicleModel(vehid), gKVS_Type[playerid]);
    // Check if item already exists in storage (stackable) or needs a new slot
    new q[512];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `id` FROM `kajur_veh_storage` WHERE `veh_db_id` = %d AND `stor_type` = %d AND `item_name` = '%e' LIMIT 1",
        VehicleData[carid][cID], gKVS_Type[playerid], itemName);
    new Cache:chk = mysql_query(g_iHandle, q);
    new bool:hasStack = (cache_num_rows() > 0);
    cache_delete(chk);

    if (!hasStack && gKVS_RightTotalCount[playerid] >= maxSlots)
        return SendErrorMessage(playerid, "Slot %s sudah penuh (%d/%d)!", (gKVS_Type[playerid] == KVS_TYPE_GLOVEBOX) ? "Glovebox" : "Bagasi", gKVS_RightTotalCount[playerid], maxSlots);

    // Insert/update MySQL FIRST and verify no SQL error BEFORE removing from player!
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_veh_storage` (`veh_db_id`, `stor_type`, `item_name`, `item_model`, `quantity`) VALUES (%d, %d, '%e', %d, %d) \
         ON DUPLICATE KEY UPDATE `quantity` = `quantity` + %d",
        VehicleData[carid][cID], gKVS_Type[playerid], itemName, itemModel, qty, qty);
    new Cache:ins = mysql_query(g_iHandle, q);
    new err = mysql_errno(g_iHandle);
    cache_delete(ins);
    if (err != 0)
        return SendErrorMessage(playerid, "Gagal menyimpan item ke bagasi (DB Error).");

    Inventory_Remove(playerid, itemName, qty);

    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "ITEM DISIMPAN", sprintf("Menyimpan %dx %s ke %s.", qty, itemName, (gKVS_Type[playerid] == KVS_TYPE_GLOVEBOX) ? "Glovebox" : "Bagasi"), 3000);
    gKVS_SelLeft[playerid] = -1;
    KVS_Render(playerid);
    return 1;
}

static KVS_ExecuteTake(playerid, rowIdx, qty)
{
    if (!KVS_RevalidateSession(playerid)) return 0;
    if (rowIdx < 0 || rowIdx >= KVS_ROWS_PER_PAGE) return 0;
    new dbid = gKVS_RightDBID[playerid][rowIdx];
    new carid = gKVS_CarSlot[playerid];
    if (dbid <= 0 || qty < 1) return 0;

    // Live DB verify exact quantity AND ownership (prevents stale UI exploit)
    new q[512];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `item_name`, `item_model`, `quantity` FROM `kajur_veh_storage` WHERE `id` = %d AND `veh_db_id` = %d LIMIT 1",
        dbid, VehicleData[carid][cID]);
    new Cache:res = mysql_query(g_iHandle, q);
    if (cache_num_rows() == 0) {
        cache_delete(res);
        KVS_Render(playerid);
        return 0;
    }
    new itName[36], itModel, dbQty;
    cache_get_value_name(0, "item_name", itName, sizeof(itName));
    cache_get_value_name_int(0, "item_model", itModel);
    cache_get_value_name_int(0, "quantity", dbQty);
    cache_delete(res);

    if (qty > dbQty) qty = dbQty;
    if (qty <= 0) return 0;

    if (Inventory_Add(playerid, itName, itModel, qty) == -1) {
        return 0;
    }

    if (qty >= dbQty) {
        mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_veh_storage` WHERE `id` = %d AND `veh_db_id` = %d", dbid, VehicleData[carid][cID]);
    } else {
        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_veh_storage` SET `quantity` = `quantity` - %d WHERE `id` = %d AND `veh_db_id` = %d", qty, dbid, VehicleData[carid][cID]);
    }
    new Cache:upd = mysql_query(g_iHandle, q);
    cache_delete(upd);

    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "ITEM DIAMBIL", sprintf("Mengambil %dx %s ke tas.", qty, itName), 3000);
    gKVS_SelRight[playerid] = -1;
    KVS_Render(playerid);
    return 1;
}

// ========================= DIALOGS =========================

Dialog:KVSQtyPrompt(playerid, response, listitem, inputtext[])
{
    if (!response || !gKVS_Open[playerid]) return 1;
    if (isnull(inputtext) || !IsNumeric(inputtext))
        return SendErrorMessage(playerid, "Masukkan angka jumlah yang valid!");
    new qty = strval(inputtext);
    if (qty < 1) return SendErrorMessage(playerid, "Masukkan jumlah minimal 1.");

    if (gKVS_PendingDir[playerid] == 1) KVS_ExecuteStore(playerid, gKVS_PendingSlot[playerid], qty);
    else if (gKVS_PendingDir[playerid] == 2) KVS_ExecuteTake(playerid, gKVS_PendingSlot[playerid], qty);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurVehStor_OnClickTD(playerid, Text:clickedid);
public KajurVehStor_OnClickTD(playerid, Text:clickedid)
{
    if (!gKVS_Open[playerid]) return 0;
    if (Dialog_Opened(playerid)) return 1;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKVS_OpenTick[playerid] < 350) return 1;
        KajurVehStor_Close(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurVehStor_OnClickPTD(playerid, PlayerText:playertextid);
public KajurVehStor_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKVS_Open[playerid]) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (playertextid == gKVS_BtnClose[playerid]) {
        KajurVehStor_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    // Left / Right pagination
    if (playertextid == gKVS_BtnLeftPrev[playerid])  { if (gKVS_LeftPage[playerid] > 0) { gKVS_LeftPage[playerid]--; gKVS_SelLeft[playerid] = -1; KVS_Render(playerid); } return 1; }
    if (playertextid == gKVS_BtnLeftNext[playerid])  { gKVS_LeftPage[playerid]++; gKVS_SelLeft[playerid] = -1; KVS_Render(playerid); return 1; }
    if (playertextid == gKVS_BtnRightPrev[playerid]) { if (gKVS_RightPage[playerid] > 0) { gKVS_RightPage[playerid]--; gKVS_SelRight[playerid] = -1; KVS_Render(playerid); } return 1; }
    if (playertextid == gKVS_BtnRightNext[playerid]) { gKVS_RightPage[playerid]++; gKVS_SelRight[playerid] = -1; KVS_Render(playerid); return 1; }

    // Select Left (Tas) row
    for (new r = 0; r < KVS_ROWS_PER_PAGE; r++) {
        if (playertextid == gKVS_BtnLeftRow[playerid][r] && gKVS_LeftInvSlot[playerid][r] != -1) {
            gKVS_SelLeft[playerid] = r;
            gKVS_SelRight[playerid] = -1;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KVS_Render(playerid);
            return 1;
        }
        if (playertextid == gKVS_BtnRightRow[playerid][r] && gKVS_RightDBID[playerid][r] > 0) {
            gKVS_SelRight[playerid] = r;
            gKVS_SelLeft[playerid] = -1;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KVS_Render(playerid);
            return 1;
        }
    }

    // SIMPAN ->
    if (playertextid == gKVS_BtnStore[playerid]) {
        new r = gKVS_SelLeft[playerid];
        if (r < 0 || r >= KVS_ROWS_PER_PAGE || gKVS_LeftInvSlot[playerid][r] == -1)
            return SendErrorMessage(playerid, "Klik dulu item di kolom TAS KAMU (kiri)!");
        new slot = gKVS_LeftInvSlot[playerid][r];
        if (InventoryData[playerid][slot][invQuantity] == 1) {
            KVS_ExecuteStore(playerid, slot, 1);
        } else {
            gKVS_PendingDir[playerid] = 1;
            gKVS_PendingSlot[playerid] = slot;
            new nm[36]; strunpack(nm, InventoryData[playerid][slot][invItem]);
            Dialog_Show(playerid, KVSQtyPrompt, DIALOG_STYLE_INPUT, "Simpan ke Bagasi",
                WHITE"Item: "CYAN"%s "GREY"(Tersedia: %d)\n\n"WHITE"Masukkan jumlah yang ingin disimpan:", "Simpan", "Batal", nm, InventoryData[playerid][slot][invQuantity]);
        }
        return 1;
    }

    // <- AMBIL
    if (playertextid == gKVS_BtnTake[playerid]) {
        new r = gKVS_SelRight[playerid];
        if (r < 0 || r >= KVS_ROWS_PER_PAGE || gKVS_RightDBID[playerid][r] <= 0)
            return SendErrorMessage(playerid, "Klik dulu item di kolom BAGASI (kanan)!");
        if (gKVS_RightItemQty[playerid][r] == 1) {
            KVS_ExecuteTake(playerid, r, 1);
        } else {
            gKVS_PendingDir[playerid] = 2;
            gKVS_PendingSlot[playerid] = r;
            Dialog_Show(playerid, KVSQtyPrompt, DIALOG_STYLE_INPUT, "Ambil dari Bagasi",
                WHITE"Item: "CYAN"%s "GREY"(Tersedia: %d)\n\n"WHITE"Masukkan jumlah yang ingin diambil:", "Ambil", "Batal", gKVS_RightItemName[playerid][r], gKVS_RightItemQty[playerid][r]);
        }
        return 1;
    }

    // Quick Key Sharing hint / Fake Plate button
    if (playertextid == gKVS_BtnKeys[playerid]) {
        ShowKajurToast(playerid, TOAST_INFO, "BAGI KUNCI MOBIL", "Gunakan /bagikunci [ID] untuk pinjamkan kunci atau /cabutkunci.", 4500);
        return 1;
    }
    if (playertextid == gKVS_BtnPlate[playerid]) {
        new vehid = gKVS_VehID[playerid];
        KajurVehStor_Close(playerid, true);
        if (gKVeh_HasFakePlate[vehid]) cmd_lepasplat(playerid, "");
        else cmd_pasangplatpalsu(playerid, "");
        return 1;
    }
    return 0;
}

// ========================= COMMANDS: TRUNK, GLOVEBOX, KEYS & FAKE PLATE =========================

CMD:glovebox(playerid, params[])
{
    KajurVehStor_Open(playerid, KVS_TYPE_GLOVEBOX, false);
    return 1;
}

CMD:bagasidalam(playerid, params[])
    return cmd_glovebox(playerid, params);

CMD:bagasi(playerid, params[])
{
    if (IsPlayerInAnyVehicle(playerid)) KajurVehStor_Open(playerid, KVS_TYPE_GLOVEBOX, false);
    else KajurVehStor_Open(playerid, KVS_TYPE_TRUNK, false);
    return 1;
}

CMD:geledahveh(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_POLICE || !PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Khusus petugas SAPD On-Duty.");
    if (IsPlayerInAnyVehicle(playerid)) KajurVehStor_Open(playerid, KVS_TYPE_GLOVEBOX, true);
    else KajurVehStor_Open(playerid, KVS_TYPE_TRUNK, true);
    return 1;
}

CMD:bagikunci(playerid, params[])
{
    new targetid;
    if (sscanf(params, "u", targetid))
        return SendSyntaxMessage(playerid, "/bagikunci [ID/Nama Warga]");
    if (!IsPlayerConnected(targetid) || targetid == playerid)
        return SendErrorMessage(playerid, "Warga tujuan tidak valid.");

    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);
    if (!IsPlayerInRangeOfPoint(targetid, 6.0, px, py, pz))
        return SendErrorMessage(playerid, "Warga tujuan harus berada dekat denganmu (maks 6m).");

    new vehid = IsPlayerInAnyVehicle(playerid) ? GetPlayerVehicleID(playerid) : GetNearestVehicleToPlayer(playerid, 5.0, false);
    new carid = Vehicle_GetID(vehid);
    if (carid == -1 || !Vehicle_IsOwner(playerid, carid))
        return SendErrorMessage(playerid, "Kamu harus berada di dekat/dalam kendaraan milikmu sendiri.");

    new tcid = PlayerData[targetid][pID];
    for (new k = 0; k < KVS_MAX_SHARED_KEYS; k++) {
        if (gKVeh_SharedKey[vehid][k] == tcid)
            return SendErrorMessage(playerid, "%s sudah memegang duplikat kunci kendaraan ini.", ReturnName(targetid, 0));
    }
    for (new k = 0; k < KVS_MAX_SHARED_KEYS; k++) {
        if (gKVeh_SharedKey[vehid][k] == 0) {
            gKVeh_SharedKey[vehid][k] = tcid;
            gKVeh_KeyDbID[vehid] = VehicleData[carid][cID];
            ShowKajurToast(playerid, TOAST_SUCCESS, "KUNCI DIBAGIKAN", sprintf("Kunci cadangan diserahkan ke %s (tidak bisa jual mobil).", ReturnName(targetid, 0)), 4500);
            ShowKajurToast(targetid, TOAST_SUCCESS, "TERIMA KUNCI MOBIL", sprintf("%s meminjamkan kunci mobil padamu (/kunci, /bagasi).", ReturnName(playerid, 0)), 4500);
            return 1;
        }
    }
    return SendErrorMessage(playerid, "Maksimal %d duplikat kunci aktif per kendaraan (/cabutkunci untuk reset).", KVS_MAX_SHARED_KEYS);
}

CMD:cabutkunci(playerid, params[])
{
    new vehid = IsPlayerInAnyVehicle(playerid) ? GetPlayerVehicleID(playerid) : GetNearestVehicleToPlayer(playerid, 5.0, false);
    new carid = Vehicle_GetID(vehid);
    if (carid == -1 || !Vehicle_IsOwner(playerid, carid))
        return SendErrorMessage(playerid, "Berdiri dekat/di dalam kendaraan milikmu untuk mencabut kunci pinjaman.");

    for (new k = 0; k < KVS_MAX_SHARED_KEYS; k++) gKVeh_SharedKey[vehid][k] = 0;
    ShowKajurToast(playerid, TOAST_INFO, "KUNCI DICABUT", "Semua kunci duplikat kendaraan ini berhasil dinonaktifkan.", 3500);
    return 1;
}

CMD:kunci(playerid, params[])
{
    new vehid = IsPlayerInAnyVehicle(playerid) ? GetPlayerVehicleID(playerid) : GetNearestVehicleToPlayer(playerid, 6.0, false);
    if (!IsValidVehicle(vehid)) return SendErrorMessage(playerid, "Tidak ada kendaraan di sekitarmu.");
    new carid = Vehicle_GetID(vehid);
    if (carid == -1) return SendErrorMessage(playerid, "Kendaraan ini tidak bisa dikunci.");
    if (!KajurVeh_HasKeyAccess(playerid, vehid))
        return SendErrorMessage(playerid, "Kamu tidak memiliki kunci kendaraan ini.");

    VehicleData[carid][cLocked] = !VehicleData[carid][cLocked];
    new engine, lights, alarm, doors, bonnet, boot, objective;
    GetVehicleParamsEx(vehid, engine, lights, alarm, doors, bonnet, boot, objective);
    SetVehicleParamsEx(vehid, engine, lights, alarm, VehicleData[carid][cLocked], bonnet, boot, objective);

    PlayerPlaySound(playerid, 1145, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, VehicleData[carid][cLocked] ? TOAST_WARNING : TOAST_SUCCESS,
        VehicleData[carid][cLocked] ? "MOBIL TERKUNCI" : "MOBIL TERBUKA",
        VehicleData[carid][cLocked] ? "Pintu & bagasi kendaraan dikunci rapat." : "Pintu & bagasi kendaraan dibuka.", 2800);
    return 1;
}

CMD:belifakeplate(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0)
        return SendErrorMessage(playerid, "Kamu tidak bisa membeli Fake Plate dalam kondisi ini.");
    if (CallLocalFunction("KajurBM_IsNear", "df", playerid, 8.0) == 0 && AccountData[playerid][pAdmin] < 5)
        return SendErrorMessage(playerid, "Item Fake Plate hanya dapat dibeli di dekat Broker Black Market!");
    if (GetMoney(playerid) < 350)
        return SendErrorMessage(playerid, "Harga item Fake Plate di pasar gelap adalah $350 cash.");
    if (Inventory_Add(playerid, "Fake Plate", 19942, 1) == -1)
        return 1;
    GiveMoney(playerid, -350);
    ShowKajurToast(playerid, TOAST_SUCCESS, "FAKE PLATE DIBELI", "Item Fake Plate masuk tas! Gunakan /pasangplatpalsu dekat mobil.", 4500);
    return 1;
}

CMD:pasangplatpalsu(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured])
        return SendErrorMessage(playerid, "Kamu tidak bisa memasang plat palsu saat ini.");
    if (IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Turun dulu dari kendaraan untuk memasang plat palsu.");
    if (Inventory_Count(playerid, "Fake Plate") < 1)
        return SendErrorMessage(playerid, "Kamu butuh item Fake Plate (beli di Black Market via /belifakeplate).");

    new vehid = GetNearestVehicleToPlayer(playerid, 4.5, false);
    new carid = Vehicle_GetID(vehid);
    if (carid == -1 || !IsValidVehicle(vehid))
        return SendErrorMessage(playerid, "Berdiri dekat kendaraan untuk memasang plat palsu.");
    if (!KajurVeh_HasKeyAccess(playerid, vehid))
        return SendErrorMessage(playerid, "Kamu harus menjadi pemilik atau memegang kunci kendaraan ini!");

    new fPlate[12];
    if (!isnull(params) && strlen(params) >= 3 && strlen(params) <= 8) {
        KVS_Sanitize(params, fPlate, sizeof(fPlate));
    } else {
        format(fPlate, sizeof(fPlate), "LS%d%c%c", 100 + random(899), 'A' + random(26), 'A' + random(26));
    }

    Inventory_Remove(playerid, "Fake Plate", 1);
    gKVeh_HasFakePlate[vehid] = true;
    format(gKVeh_FakePlateStr[vehid], 16, "%s", fPlate);
    gKVeh_FakePlateExp[vehid] = gettime() + 1800; // 30 minutes
    SetVehicleNumberPlate(vehid, fPlate);

    cmd_ame(playerid, "memasang plat nomor palsu pada kendaraan");
    ShowKajurToast(playerid, TOAST_WARNING, "PLAT PALSU TERPASANG", sprintf("Plat [%s] aktif 30 menit (kebal denda otomatis ETLE!).", fPlate), 5000);
    return 1;
}

CMD:lepasplat(playerid, params[])
{
    if (!SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured])
        return SendErrorMessage(playerid, "Kamu tidak bisa melepas plat saat ini.");
    if (IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Turun dulu dari kendaraan untuk melepas plat nomor.");

    new vehid = GetNearestVehicleToPlayer(playerid, 4.5, false);
    new carid = Vehicle_GetID(vehid);
    if (carid == -1 || !gKVeh_HasFakePlate[vehid])
        return SendErrorMessage(playerid, "Kendaraan ini tidak memakai plat palsu.");
    if (!KajurVeh_HasKeyAccess(playerid, vehid) && !(GetFactionType(playerid) == FACTION_POLICE && PlayerData[playerid][pOnDuty]))
        return SendErrorMessage(playerid, "Kamu tidak memiliki izin untuk melepas plat kendaraan ini!");

    gKVeh_HasFakePlate[vehid] = false;
    gKVeh_FakePlateStr[vehid][0] = EOS;
    gKVeh_FakePlateExp[vehid] = 0;
    SetVehicleNumberPlate(vehid, VehicleData[carid][cPlate]);
    ShowKajurToast(playerid, TOAST_INFO, "PLAT ASLI DIPULIHKAN", sprintf("Plat asli [%s] terpasang kembali.", VehicleData[carid][cPlate]), 3500);
    return 1;
}

CMD:cekplat(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_POLICE || !PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Khusus petugas SAPD On-Duty.");

    new vehid = GetNearestVehicleToPlayer(playerid, 5.5, false);
    new carid = Vehicle_GetID(vehid);
    if (carid == -1 || !IsValidVehicle(vehid))
        return SendErrorMessage(playerid, "Tidak ada kendaraan warga di dekatmu.");

    if (gKVeh_HasFakePlate[vehid]) {
        ShowKajurToast(playerid, TOAST_ERROR, "PLAT PALSU TERDETEKSI!",
            sprintf("Plat Terpasang: %s - VIN Asli: %s!", gKVeh_FakePlateStr[vehid], VehicleData[carid][cPlate]), 6000);
    } else {
        ShowKajurToast(playerid, TOAST_SUCCESS, "PLAT RESMI VALID",
            sprintf("Plat [%s] cocok dengan nomor rangka VIN #%d.", VehicleData[carid][cPlate], VehicleData[carid][cID]), 4500);
    }
    return 1;
}

// ========================= TIMER & HOOKS =========================

forward KVeh_SecondTick();
public KVeh_SecondTick()
{
    new now = gettime();
    for (new v = 1; v < MAX_VEHICLES; v++) {
        if (gKVeh_AlarmUntil[v] > 0 && now >= gKVeh_AlarmUntil[v]) {
            gKVeh_AlarmUntil[v] = 0;
            if (IsValidVehicle(v)) {
                new engine, lights, alarm, doors, bonnet, boot, objective;
                GetVehicleParamsEx(v, engine, lights, alarm, doors, bonnet, boot, objective);
                SetVehicleParamsEx(v, engine, 0, 0, doors, bonnet, boot, objective);
            }
        }
        if (gKVeh_HasFakePlate[v] && now >= gKVeh_FakePlateExp[v]) {
            gKVeh_HasFakePlate[v] = false;
            gKVeh_FakePlateStr[v][0] = EOS;
            gKVeh_FakePlateExp[v] = 0;
            new cid = Vehicle_GetID(v);
            if (cid != -1 && IsValidVehicle(v)) SetVehicleNumberPlate(v, VehicleData[cid][cPlate]);
        }
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_veh_storage` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `veh_db_id` INT NOT NULL,\
            `stor_type` TINYINT NOT NULL DEFAULT 1,\
            `item_name` VARCHAR(36) NOT NULL,\
            `item_model` INT NOT NULL DEFAULT 1279,\
            `quantity` INT NOT NULL DEFAULT 1,\
            UNIQUE KEY `uk_veh_stor_item` (`veh_db_id`, `stor_type`, `item_name`),\
            INDEX `idx_veh_stor` (`veh_db_id`, `stor_type`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    for (new v = 0; v < MAX_VEHICLES; v++) {
        gKVeh_BusyBy[v] = INVALID_PLAYER_ID;
        gKVeh_AlarmUntil[v] = 0;
        gKVeh_HasFakePlate[v] = false;
        for (new k = 0; k < KVS_MAX_SHARED_KEYS; k++) gKVeh_SharedKey[v][k] = 0;
    }
    if (gKVeh_TickTimer != -1) KillTimer(gKVeh_TickTimer);
    gKVeh_TickTimer = SetTimer("KVeh_SecondTick", 2000, true);
    print("[Green Line Module] Dual-Panel 3D Trunk/Glovebox, Key Sharing, Alarm & Fake Plate loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKVS_Open[playerid] = false;
    gKVS_TDCount[playerid] = 0;
    for (new i = 0; i < KVS_MAX_PTD; i++) gKVS_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKVS_VehID[playerid] = INVALID_VEHICLE_ID;
    gKVS_CarSlot[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKVS_Open[playerid]) KajurVehStor_Close(playerid, false);
    return 1;
}

hook OnPlayerEnterVehicle(playerid, vehicleid, ispassenger)
{
    // Trigger Anti-Theft Alarm if stranger tries to force a locked owned vehicle!
    new carid = Vehicle_GetID(vehicleid);
    if (carid != -1 && VehicleData[carid][cLocked] && !KajurVeh_HasKeyAccess(playerid, vehicleid) && GetFactionType(playerid) != FACTION_POLICE) {
        if (gKVeh_AlarmUntil[vehicleid] == 0) {
            KajurVeh_TriggerAlarm(vehicleid, "Seseorang mencoba membuka paksa pintu!");
        }
    }
    return 1;
}

hook OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (gKVS_Open[playerid] && !Dialog_Opened(playerid)) {
        gKVS_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}

hook OnVehicleDeath(vehicleid, killerid)
{
    KajurVehStor_OnVehDestroy(vehicleid);
    return 1;
}
