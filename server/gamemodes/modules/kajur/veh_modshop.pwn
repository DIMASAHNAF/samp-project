/*==============================================================================
    Kajur Roleplay - 3D Vehicle Modshop, Custom Text Stickers & Blinkers/Hazard
    (Inspired by HAPPY V2 ACNL vehiclemod & blinkers -> Rebuilt cleanly for Kajur)
    Developer: hotwill
    Module: modules/kajur/veh_modshop.pwn

    Features:
      - #1 3D Vehicle Accessories & Custom Text Stickers (/modshop, /stiker, /vtoy):
           * Attach up to 5 permanent 3D accessories (Spoiler, Exhaust, Neon, Roof Scoop,
             Nitro, Faction Lightbar) or Custom Text Stickers onto your personal vehicle!
           * Android + PC clickable Kajur Visual Arrow Pad (X/Y/Z/RX/RY/RZ +/-)
           * Strictly clamped offsets (anti-grief floating objects) & MySQL persisted!
      - #15 Vehicle Turn Signals & Hazard Lights (/sein, /hazard, [Q] Left / [E] Right):
           * Smooth 500ms flashing amber signal indicators auto-positioned to vehicle size
           * Auto-cleaned on exit/destroy -> ZERO leaked dynamic objects!
==============================================================================*/

#if defined _KAJUR_VMODSHOP_INC
    #endinput
#endif
#define _KAJUR_VMODSHOP_INC

#define KVM_MAX_MODS_PER_VEH    5
#define KVM_MAX_PTD             44

// Per-vehicle live attached mod objects & blinkers
static gKVM_ObjID[MAX_VEHICLES][KVM_MAX_MODS_PER_VEH];
static gKVM_ModDBID[MAX_VEHICLES][KVM_MAX_MODS_PER_VEH];
static gKVM_LoadedCarDB[MAX_VEHICLES] = {0, ...};

// Blinkers: 0=OFF, 1=Left, 2=Right, 3=Hazard
static gKBlink_Mode[MAX_VEHICLES] = {0, ...};
static bool:gKBlink_Phase = false;
static gKBlink_Obj[MAX_VEHICLES][4]; // 0=FL, 1=RL, 2=FR, 3=RR
static gKBlink_Timer = -1;

// Per-player Visual Arrow Pad Editor state
static bool:gKVM_Open[MAX_PLAYERS] = {false, ...};
static gKVM_OpenTick[MAX_PLAYERS] = {0, ...};
static gKVM_EditVeh[MAX_PLAYERS] = {INVALID_VEHICLE_ID, ...};
static gKVM_EditSlot[MAX_PLAYERS] = {-1, ...};
static Float:gKVM_Off[MAX_PLAYERS][6]; // x, y, z, rx, ry, rz
static gKVM_PendingText[MAX_PLAYERS][28];
static gKVM_DelSlotMap[MAX_PLAYERS][KVM_MAX_MODS_PER_VEH];
static gKVM_DelCount[MAX_PLAYERS] = {0, ...};

static PlayerText:gKVM_TD[MAX_PLAYERS][KVM_MAX_PTD];
static gKVM_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKVM_BtnClose[MAX_PLAYERS];
static PlayerText:gKVM_BtnAct[MAX_PLAYERS][14];

// ========================= HELPERS =========================

static KVM_ClampOffsets(playerid)
{
    if (gKVM_Off[playerid][0] >  2.2) gKVM_Off[playerid][0] =  2.2;
    if (gKVM_Off[playerid][0] < -2.2) gKVM_Off[playerid][0] = -2.2;
    if (gKVM_Off[playerid][1] >  3.8) gKVM_Off[playerid][1] =  3.8;
    if (gKVM_Off[playerid][1] < -3.8) gKVM_Off[playerid][1] = -3.8;
    if (gKVM_Off[playerid][2] >  1.8) gKVM_Off[playerid][2] =  1.8;
    if (gKVM_Off[playerid][2] < -1.2) gKVM_Off[playerid][2] = -1.2;
    return 1;
}

static KVM_ClearVehMods(vehicleid)
{
    if (vehicleid < 1 || vehicleid >= MAX_VEHICLES) return 0;
    for (new s = 0; s < KVM_MAX_MODS_PER_VEH; s++) {
        if (gKVM_ObjID[vehicleid][s] != INVALID_OBJECT_ID && IsValidDynamicObject(gKVM_ObjID[vehicleid][s])) {
            DestroyDynamicObject(gKVM_ObjID[vehicleid][s]);
        }
        gKVM_ObjID[vehicleid][s] = INVALID_OBJECT_ID;
        gKVM_ModDBID[vehicleid][s] = 0;
    }
    gKVM_LoadedCarDB[vehicleid] = 0;
    return 1;
}

static KVM_LoadVehMods(vehicleid)
{
    if (!IsValidVehicle(vehicleid)) return 0;
    new carid = Vehicle_GetID(vehicleid);
    if (carid == -1 || VehicleData[carid][cID] <= 0) return 0;
    if (gKVM_LoadedCarDB[vehicleid] == VehicleData[carid][cID]) return 1;

    KVM_ClearVehMods(vehicleid);
    gKVM_LoadedCarDB[vehicleid] = VehicleData[carid][cID];

    new q[220];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `id`, `mod_type`, `model_id`, `label_text`, `color_hex`, `off_x`, `off_y`, `off_z`, `rot_x`, `rot_y`, `rot_z` \
         FROM `kajur_veh_mods` WHERE `veh_db_id` = %d ORDER BY `id` ASC LIMIT %d",
        VehicleData[carid][cID], KVM_MAX_MODS_PER_VEH);
    new Cache:res = mysql_query(g_iHandle, q);
    new rows = cache_num_rows();
    for (new s = 0; s < rows && s < KVM_MAX_MODS_PER_VEH; s++) {
        new dbid, mType, mdl, colHex, lbl[28];
        new Float:ox, Float:oy, Float:oz, Float:rx, Float:ry, Float:rz;
        cache_get_value_name_int(s, "id", dbid);
        cache_get_value_name_int(s, "mod_type", mType);
        cache_get_value_name_int(s, "model_id", mdl);
        cache_get_value_name(s, "label_text", lbl, sizeof(lbl));
        cache_get_value_name_int(s, "color_hex", colHex);
        cache_get_value_name_float(s, "off_x", ox);
        cache_get_value_name_float(s, "off_y", oy);
        cache_get_value_name_float(s, "off_z", oz);
        cache_get_value_name_float(s, "rot_x", rx);
        cache_get_value_name_float(s, "rot_y", ry);
        cache_get_value_name_float(s, "rot_z", rz);

        new obj = CreateDynamicObject(mdl, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1, -1, -1, 120.0);
        if (mType == 1) {
            SetDynamicObjectMaterialText(obj, 0, lbl, OBJECT_MATERIAL_SIZE_256x128, "Arial", 42, 1, colHex, 0x00000000, OBJECT_MATERIAL_TEXT_ALIGN_CENTER);
        }
        AttachDynamicObjectToVehicle(obj, vehicleid, ox, oy, oz, rx, ry, rz);
        gKVM_ObjID[vehicleid][s] = obj;
        gKVM_ModDBID[vehicleid][s] = dbid;
    }
    cache_delete(res);
    return 1;
}

// ========================= BLINKER & HAZARD ENGINE (#15) =========================

static KBlink_ClearVeh(vehicleid)
{
    if (vehicleid < 1 || vehicleid >= MAX_VEHICLES) return 0;
    for (new i = 0; i < 4; i++) {
        if (gKBlink_Obj[vehicleid][i] != INVALID_OBJECT_ID && IsValidDynamicObject(gKBlink_Obj[vehicleid][i])) {
            DestroyDynamicObject(gKBlink_Obj[vehicleid][i]);
        }
        gKBlink_Obj[vehicleid][i] = INVALID_OBJECT_ID;
    }
    gKBlink_Mode[vehicleid] = 0;
    return 1;
}

static KBlink_SetMode(playerid, vehicleid, mode)
{
    if (!IsValidVehicle(vehicleid) || !IsEngineVehicle(vehicleid)) return 0;
    if (gKBlink_Mode[vehicleid] == mode) {
        KBlink_ClearVeh(vehicleid);
        ShowKajurToast(playerid, TOAST_INFO, "LAMPU SEIN", "Lampu sein / hazard dimatikan.", 2200);
        return 1;
    }
    KBlink_ClearVeh(vehicleid);
    gKBlink_Mode[vehicleid] = mode;

    new txt[24];
    if (mode == 1) format(txt, sizeof(txt), "Sein KIRI menyala");
    else if (mode == 2) format(txt, sizeof(txt), "Sein KANAN menyala");
    else format(txt, sizeof(txt), "Lampu HAZARD menyala");
    ShowKajurToast(playerid, TOAST_INFO, "LAMPU SEIN", txt, 2200);
    PlayerPlaySound(playerid, 1138, 0.0, 0.0, 0.0);
    return 1;
}

forward KBlink_Tick();
public KBlink_Tick()
{
    gKBlink_Phase = !gKBlink_Phase;
    for (new v = 1; v < MAX_VEHICLES; v++) {
        if (gKBlink_Mode[v] == 0) continue;
        if (!IsValidVehicle(v)) { KBlink_ClearVeh(v); continue; }

        if (!gKBlink_Phase) {
            for (new i = 0; i < 4; i++) {
                if (gKBlink_Obj[v][i] != INVALID_OBJECT_ID && IsValidDynamicObject(gKBlink_Obj[v][i])) {
                    DestroyDynamicObject(gKBlink_Obj[v][i]);
                    gKBlink_Obj[v][i] = INVALID_OBJECT_ID;
                }
            }
        } else {
            new Float:sx, Float:sy, Float:sz;
            GetVehicleModelInfo(GetVehicleModel(v), VEHICLE_MODEL_INFO_SIZE, sx, sy, sz);
            new Float:hw = (sx * 0.44), Float:hl = (sy * 0.46);
            if (hw < 0.35) hw = 0.35;
            if (hl < 0.80) hl = 0.80;

            new m = gKBlink_Mode[v];
            if (m == 1 || m == 3) { // Left side (FL + RL)
                gKBlink_Obj[v][0] = CreateDynamicObject(19294, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1, -1, -1, 80.0);
                AttachDynamicObjectToVehicle(gKBlink_Obj[v][0], v, -hw,  hl, 0.05, 0.0, 0.0, 0.0);
                gKBlink_Obj[v][1] = CreateDynamicObject(19294, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1, -1, -1, 80.0);
                AttachDynamicObjectToVehicle(gKBlink_Obj[v][1], v, -hw, -hl, 0.08, 0.0, 0.0, 0.0);
            }
            if (m == 2 || m == 3) { // Right side (FR + RR)
                gKBlink_Obj[v][2] = CreateDynamicObject(19294, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1, -1, -1, 80.0);
                AttachDynamicObjectToVehicle(gKBlink_Obj[v][2], v,  hw,  hl, 0.05, 0.0, 0.0, 0.0);
                gKBlink_Obj[v][3] = CreateDynamicObject(19294, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1, -1, -1, 80.0);
                AttachDynamicObjectToVehicle(gKBlink_Obj[v][3], v,  hw, -hl, 0.08, 0.0, 0.0, 0.0);
            }
        }
    }
    return 1;
}

// ========================= LAZY MODSHOP VISUAL ARROW PAD =========================

static PlayerText:KVM_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKVM_TDCount[playerid] >= KVM_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKVM_TD[playerid][gKVM_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KVM_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKVM_TDCount[playerid] >= KVM_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKVM_TD[playerid][gKVM_TDCount[playerid]++] = td;
    return td;
}

static KVM_DestroyPad(playerid)
{
    for (new i = 0; i < gKVM_TDCount[playerid]; i++) {
        if (gKVM_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKVM_TD[playerid][i]);
            gKVM_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKVM_TDCount[playerid] = 0;
    gKVM_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 14; i++) gKVM_BtnAct[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

KajurModshop_Close(playerid, bool:cancelSel = true)
{
    if (!gKVM_Open[playerid]) return 0;
    KVM_DestroyPad(playerid);
    gKVM_Open[playerid] = false;
    gKVM_EditVeh[playerid] = INVALID_VEHICLE_ID;
    gKVM_EditSlot[playerid] = -1;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KVM_RenderArrowPad(playerid)
{
    KVM_DestroyPad(playerid);
    gKVM_Open[playerid] = true;
    KajurUI_SetModalBusy(playerid, true);

    // Compact bottom-right Kajur Modshop Arrow Pad (x=446..626, y=170..394)
    KVM_AddSprite(playerid, 446.0, 170.0, 180.0, 224.0, "LD_SPAC:white", 0x07120BE2);
    KVM_AddSprite(playerid, 446.0, 170.0, 180.0,  22.0, "LD_SPAC:white", 0x0E2B19F2);
    KVM_AddSprite(playerid, 446.0, 170.0, 180.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KVM_AddText(playerid, 454.0, 176.0, "GL MODSHOP EDITOR", 2, 0.125, 0.68, 1, 0xF8FAFCFF);

    gKVM_BtnClose[playerid] = KVM_AddSprite(playerid, 606.0, 173.0, 16.0, 15.0, "LD_SPAC:white", 0xDC2626FF, true);
    KVM_AddText(playerid, 614.0, 175.0, "X", 2, 0.14, 0.78, 2, 0xFFFFFFFF);

    static const lbls[12][8] = {
        "X -", "X +",
        "Y -", "Y +",
        "Z -", "Z +",
        "RX -", "RX +",
        "RY -", "RY +",
        "RZ -", "RZ +"
    };
    for (new b = 0; b < 12; b++) {
        new Float:bx = 454.0 + (float(b % 2) * 84.0);
        new Float:by = 198.0 + (float(b / 2) * 26.0);
        gKVM_BtnAct[playerid][b] = KVM_AddSprite(playerid, bx, by, 78.0, 22.0, "LD_SPAC:white", 0x0E2B19E8, true);
        KVM_AddText(playerid, bx + 39.0, by + 5.5, lbls[b], 2, 0.125, 0.68, 2, 0x8EFF78FF);
    }

    // Bottom: SIMPAN (green) | HAPUS (red)
    gKVM_BtnAct[playerid][12] = KVM_AddSprite(playerid, 454.0, 358.0, 80.0, 26.0, "LD_SPAC:white", 0x16A34AFF, true);
    KVM_AddText(playerid, 494.0, 366.0, "SIMPAN", 2, 0.13, 0.72, 2, 0xFFFFFFFF);

    gKVM_BtnAct[playerid][13] = KVM_AddSprite(playerid, 538.0, 358.0, 80.0, 26.0, "LD_SPAC:white", 0xDC2626FF, true);
    KVM_AddText(playerid, 578.0, 366.0, "HAPUS", 2, 0.13, 0.72, 2, 0xFFFFFFFF);

    for (new i = 0; i < gKVM_TDCount[playerid]; i++) {
        if (gKVM_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKVM_TD[playerid][i]);
    }
    return 1;
}

// ========================= MODSHOP DIALOGS (MECHANIC-ONLY RP) =========================

static bool:KVM_IsMechanic(playerid)
{
    return (GetPlayerJob(playerid, 0) == JOB_MECHANIC || GetPlayerJob(playerid, 1) == JOB_MECHANIC);
}

static bool:KVM_CanModVehicle(playerid, vehicleid)
{
    if (!IsValidVehicle(vehicleid)) return false;
    new carid = Vehicle_GetID(vehicleid);
    if (carid == -1 || VehicleData[carid][cID] <= 0) return false;
    // Mechanics may customize their own personal car OR any unlocked customer personal vehicle!
    if (VehicleData[carid][cLocked] && !Vehicle_IsOwner(playerid, carid)) return false;
    return true;
}

static KVM_CreateMod(playerid, vehicleid, mType, modelid, const lbl[], colHex)
{
    if (!KVM_IsMechanic(playerid))
        return SendErrorMessage(playerid, "Khusus Mekanik! Kunjungi bengkel atau panggil Mekanik untuk memasang aksesoris/stiker.");
    if (!KVM_CanModVehicle(playerid, vehicleid))
        return SendErrorMessage(playerid, "Kendaraan pribadi tidak valid atau dalam keadaan terkunci (minta pemilik buka kunci).");
    new carid = Vehicle_GetID(vehicleid);
    KVM_LoadVehMods(vehicleid);

    new slot = -1;
    for (new s = 0; s < KVM_MAX_MODS_PER_VEH; s++) if (gKVM_ModDBID[vehicleid][s] == 0) { slot = s; break; }
    if (slot == -1) return SendErrorMessage(playerid, "Maksimal %d aksesoris/stiker per kendaraan!", KVM_MAX_MODS_PER_VEH);
    if (GetMoney(playerid) < 250) return SendErrorMessage(playerid, "Biaya pasang aksesoris/stiker Modshop adalah $250 cash.");

    GiveMoney(playerid, -250);
    new Float:ox = 0.0, Float:oy = 0.0, Float:oz = 0.85, Float:rx = 0.0, Float:ry = 0.0, Float:rz = 0.0;
    if (mType == 0 && (modelid == 18648 || modelid == 18649 || modelid == 18647 || modelid == 18650)) {
        oz = -0.55; // Neon underglow default underneath car!
    } else if (mType == 1) {
        ox = 0.92; oz = 0.15; rz = 90.0; // Sticker default on side door!
    }

    new q[320];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_veh_mods` (`veh_db_id`, `mod_type`, `model_id`, `label_text`, `color_hex`, `off_x`, `off_y`, `off_z`, `rot_x`, `rot_y`, `rot_z`) \
         VALUES (%d, %d, %d, '%e', %d, %.3f, %.3f, %.3f, %.2f, %.2f, %.2f)",
        VehicleData[carid][cID], mType, modelid, lbl, colHex, ox, oy, oz, rx, ry, rz);
    new Cache:ins = mysql_query(g_iHandle, q);
    new dbid = cache_insert_id();
    cache_delete(ins);

    new obj = CreateDynamicObject(modelid, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1, -1, -1, 120.0);
    if (mType == 1) {
        SetDynamicObjectMaterialText(obj, 0, lbl, OBJECT_MATERIAL_SIZE_256x128, "Arial", 42, 1, colHex, 0x00000000, OBJECT_MATERIAL_TEXT_ALIGN_CENTER);
    }
    AttachDynamicObjectToVehicle(obj, vehicleid, ox, oy, oz, rx, ry, rz);

    gKVM_ObjID[vehicleid][slot] = obj;
    gKVM_ModDBID[vehicleid][slot] = dbid;

    gKVM_EditVeh[playerid] = vehicleid;
    gKVM_EditSlot[playerid] = slot;
    gKVM_Off[playerid][0] = ox; gKVM_Off[playerid][1] = oy; gKVM_Off[playerid][2] = oz;
    gKVM_Off[playerid][3] = rx; gKVM_Off[playerid][4] = ry; gKVM_Off[playerid][5] = rz;

    gKVM_OpenTick[playerid] = GetTickCount();
    KVM_RenderArrowPad(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    cmd_ame(playerid, "mulai memasang aksesoris modshop pada kendaraan menggunakan perkakas mekanik");
    ShowKajurToast(playerid, TOAST_SUCCESS, "MODSHOP MEKANIK", "Geser posisi pakai panah di kanan, lalu klik SIMPAN!", 4000);
    return 1;
}

Dialog:KVMMainMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!KVM_IsMechanic(playerid))
        return SendErrorMessage(playerid, "Khusus Mekanik! Kunjungi bengkel atau panggil Mekanik untuk Modshop.");
    new vehid = IsPlayerInAnyVehicle(playerid) ? GetPlayerVehicleID(playerid) : GetNearestVehicleToPlayer(playerid, 5.0, false);
    if (!KVM_CanModVehicle(playerid, vehid)) return SendErrorMessage(playerid, "Kendaraan pribadi tidak ditemukan atau terkunci.");

    switch (listitem) {
        case 0: {
            Dialog_Show(playerid, KVMObjCatalog, DIALOG_STYLE_LIST, "Green Line Modshop - Pilih Aksesoris 3D ($250)",
                WHITE"1. Spoiler Racing GT\n\
                "WHITE"2. Knalpot Twin Racing\n\
                "CYAN"3. Lampu Neon Underglow Biru\n\
                "RED"4. Lampu Neon Underglow Merah\n\
                "GREEN"5. Lampu Neon Underglow Hijau\n\
                "WHITE"6. Roof Scoop / Air Vent\n\
                "YELLOW"7. Tabung NOS / Nitro 3D\n\
                "LIGHTBLUE"8. Sirine Lightbar (Khusus Fraksi Goodside)", "Pasang ($250)", "Kembali");
        }
        case 1: {
            Dialog_Show(playerid, KVMStickerTxt, DIALOG_STYLE_INPUT, "Green Line Modshop - Stiker Teks Custom ($250)",
                WHITE"Masukkan tulisan stiker bodi mobil (maks 24 karakter):\n"GREY"Contoh: GL DRIFT TEAM", "Lanjut", "Kembali");
        }
        case 2: {
            KVM_LoadVehMods(vehid);
            new listStr[384], cnt = 0;
            for (new s = 0; s < KVM_MAX_MODS_PER_VEH; s++) {
                if (gKVM_ModDBID[vehid][s] > 0) {
                    gKVM_DelSlotMap[playerid][cnt++] = s;
                    format(listStr, sizeof(listStr), "%sSlot #%d - Mod DB #%d (Klik untuk Hapus)\n", listStr, s + 1, gKVM_ModDBID[vehid][s]);
                }
            }
            gKVM_DelCount[playerid] = cnt;
            if (!cnt) return SendErrorMessage(playerid, "Kendaraan ini belum memiliki aksesoris/stiker.");
            Dialog_Show(playerid, KVMDeleteList, DIALOG_STYLE_LIST, "Hapus Aksesoris / Stiker Mobil", listStr, "Hapus", "Batal");
        }
    }
    return 1;
}

Dialog:KVMObjCatalog(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new vehid = IsPlayerInAnyVehicle(playerid) ? GetPlayerVehicleID(playerid) : GetNearestVehicleToPlayer(playerid, 5.0, false);
    if (!IsValidVehicle(vehid)) return 1;

    static const models[8] = { 1147, 1028, 18648, 18647, 18649, 1006, 1010, 18646 };
    if (listitem < 0 || listitem >= 8) return 1;
    if (listitem == 7 && GetFactionType(playerid) != FACTION_POLICE && GetFactionType(playerid) != FACTION_MEDIC && GetFactionType(playerid) != FACTION_GOV)
        return SendErrorMessage(playerid, "Lightbar Sirine khusus anggota fraksi resmi (SAPD/SAFD/GOV)!");

    KVM_CreateMod(playerid, vehid, 0, models[listitem], "", -1);
    return 1;
}

Dialog:KVMStickerTxt(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (strlen(inputtext) < 2 || strlen(inputtext) > 24)
        return SendErrorMessage(playerid, "Tulisan stiker harus 2 - 24 karakter.");
    format(gKVM_PendingText[playerid], 28, "%s", inputtext);
    Dialog_Show(playerid, KVMStickerCol, DIALOG_STYLE_LIST, "Pilih Warna Stiker Mobil",
        WHITE"1. Putih Bersih\n"CYAN"2. Biru Sky-Blue Green Line\n"YELLOW"3. Kuning Emas\n"RED"4. Merah Racing\n"GREEN"5. Hijau Neon", "Pasang ($250)", "Batal");
    return 1;
}

Dialog:KVMStickerCol(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new vehid = IsPlayerInAnyVehicle(playerid) ? GetPlayerVehicleID(playerid) : GetNearestVehicleToPlayer(playerid, 5.0, false);
    if (!IsValidVehicle(vehid)) return 1;

    static const cols[5] = { 0xFFFFFFFF, 0xFF38BDF8, 0xFFFBBF24, 0xFFEF4444, 0xFF22C55E }; // ARGB for MaterialText!
    if (listitem < 0 || listitem >= 5) return 1;
    KVM_CreateMod(playerid, vehid, 1, 19477, gKVM_PendingText[playerid], cols[listitem]);
    return 1;
}

Dialog:KVMDeleteList(playerid, response, listitem, inputtext[])
{
    if (!response || listitem < 0 || listitem >= gKVM_DelCount[playerid]) return 1;
    if (!KVM_IsMechanic(playerid))
        return SendErrorMessage(playerid, "Khusus Mekanik! Hanya Mekanik yang dapat melepas aksesoris/stiker.");
    new vehid = IsPlayerInAnyVehicle(playerid) ? GetPlayerVehicleID(playerid) : GetNearestVehicleToPlayer(playerid, 5.0, false);
    if (!KVM_CanModVehicle(playerid, vehid)) return 1;
    new s = gKVM_DelSlotMap[playerid][listitem];
    if (gKVM_ModDBID[vehid][s] <= 0) return 1;

    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_veh_mods` WHERE `id` = %d", gKVM_ModDBID[vehid][s]);
    mysql_tquery(g_iHandle, q);
    if (gKVM_ObjID[vehid][s] != INVALID_OBJECT_ID && IsValidDynamicObject(gKVM_ObjID[vehid][s])) DestroyDynamicObject(gKVM_ObjID[vehid][s]);
    gKVM_ObjID[vehid][s] = INVALID_OBJECT_ID;
    gKVM_ModDBID[vehid][s] = 0;

    ShowKajurToast(playerid, TOAST_INFO, "MOD DIHAPUS", "Aksesoris/stiker berhasil dilepas dari kendaraan.", 3000);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurModshop_OnClickTD(playerid, Text:clickedid);
public KajurModshop_OnClickTD(playerid, Text:clickedid)
{
    if (!gKVM_Open[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKVM_OpenTick[playerid] < 350) return 1;
        KajurModshop_Close(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurModshop_OnClickPTD(playerid, PlayerText:playertextid);
public KajurModshop_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKVM_Open[playerid]) return 0;

    if (playertextid == gKVM_BtnClose[playerid]) {
        KajurModshop_Close(playerid, true);
        return 1;
    }

    new vehid = gKVM_EditVeh[playerid], slot = gKVM_EditSlot[playerid];
    if (!IsValidVehicle(vehid) || slot < 0 || slot >= KVM_MAX_MODS_PER_VEH || gKVM_ObjID[vehid][slot] == INVALID_OBJECT_ID) {
        KajurModshop_Close(playerid, true);
        return 1;
    }

    new bool:moved = false;
    if (playertextid == gKVM_BtnAct[playerid][0])  { gKVM_Off[playerid][0] -= 0.08; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][1])  { gKVM_Off[playerid][0] += 0.08; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][2])  { gKVM_Off[playerid][1] -= 0.10; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][3])  { gKVM_Off[playerid][1] += 0.10; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][4])  { gKVM_Off[playerid][2] -= 0.06; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][5])  { gKVM_Off[playerid][2] += 0.06; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][6])  { gKVM_Off[playerid][3] -= 10.0; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][7])  { gKVM_Off[playerid][3] += 10.0; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][8])  { gKVM_Off[playerid][4] -= 10.0; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][9])  { gKVM_Off[playerid][4] += 10.0; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][10]) { gKVM_Off[playerid][5] -= 15.0; moved = true; }
    else if (playertextid == gKVM_BtnAct[playerid][11]) { gKVM_Off[playerid][5] += 15.0; moved = true; }

    if (moved) {
        KVM_ClampOffsets(playerid);
        AttachDynamicObjectToVehicle(gKVM_ObjID[vehid][slot], vehid,
            gKVM_Off[playerid][0], gKVM_Off[playerid][1], gKVM_Off[playerid][2],
            gKVM_Off[playerid][3], gKVM_Off[playerid][4], gKVM_Off[playerid][5]);
        return 1;
    }

    if (playertextid == gKVM_BtnAct[playerid][12]) {
        new q[240];
        mysql_format(g_iHandle, q, sizeof(q),
            "UPDATE `kajur_veh_mods` SET `off_x`=%.3f, `off_y`=%.3f, `off_z`=%.3f, `rot_x`=%.2f, `rot_y`=%.2f, `rot_z`=%.2f WHERE `id`=%d",
            gKVM_Off[playerid][0], gKVM_Off[playerid][1], gKVM_Off[playerid][2],
            gKVM_Off[playerid][3], gKVM_Off[playerid][4], gKVM_Off[playerid][5], gKVM_ModDBID[vehid][slot]);
        mysql_tquery(g_iHandle, q);
        KajurModshop_Close(playerid, true);
        ShowKajurToast(playerid, TOAST_SUCCESS, "MODSHOP DISIMPAN", "Aksesoris/stiker tersimpan permanen di kendaraanmu!", 3500);
        return 1;
    }

    if (playertextid == gKVM_BtnAct[playerid][13]) {
        new q[128];
        mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_veh_mods` WHERE `id` = %d", gKVM_ModDBID[vehid][slot]);
        mysql_tquery(g_iHandle, q);
        DestroyDynamicObject(gKVM_ObjID[vehid][slot]);
        gKVM_ObjID[vehid][slot] = INVALID_OBJECT_ID;
        gKVM_ModDBID[vehid][slot] = 0;
        KajurModshop_Close(playerid, true);
        ShowKajurToast(playerid, TOAST_INFO, "MOD DIHAPUS", "Aksesoris/stiker dibatalkan dan dihapus.", 3000);
        return 1;
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:modshop(playerid, params[])
{
    if (!KVM_IsMechanic(playerid))
        return SendErrorMessage(playerid, "Khusus Mekanik! Warga biasa dan aparat tanpa pekerjaan Mekanik harus ke bengkel.");

    new vehid = IsPlayerInAnyVehicle(playerid) ? GetPlayerVehicleID(playerid) : GetNearestVehicleToPlayer(playerid, 5.0, false);
    if (!KVM_CanModVehicle(playerid, vehid))
        return SendErrorMessage(playerid, "Berdiri dekat/dalam kendaraan pribadi yang tidak terkunci untuk membuka Modshop Mekanik!");

    Dialog_Show(playerid, KVMMainMenu, DIALOG_STYLE_LIST, "Green Line Modshop Mekanik - Aksesoris 3D & Stiker",
        CYAN"1. "WHITE"Pasang Aksesoris 3D "GREY"(Spoiler, Neon, Knalpot, NOS, Sirine) - "GREEN"$250\n\
        "CYAN"2. "WHITE"Pasang Stiker Teks Custom di Bodi Mobil - "GREEN"$250\n\
        "RED"3. "WHITE"Hapus Aksesoris / Stiker Terpasang", "Pilih", "Tutup");
    return 1;
}

CMD:stiker(playerid, params[]) return cmd_modshop(playerid, params);
CMD:vtoy(playerid, params[])   return cmd_modshop(playerid, params);

CMD:sein(playerid, params[])
{
    if (GetPlayerState(playerid) != PLAYER_STATE_DRIVER)
        return SendErrorMessage(playerid, "Kamu harus mengemudikan kendaraan.");
    new vehid = GetPlayerVehicleID(playerid);
    if (!strcmp(params, "kiri", true)) KBlink_SetMode(playerid, vehid, 1);
    else if (!strcmp(params, "kanan", true)) KBlink_SetMode(playerid, vehid, 2);
    else if (!strcmp(params, "off", true)) { KBlink_ClearVeh(vehid); ShowKajurToast(playerid, TOAST_INFO, "LAMPU SEIN", "Sein dimatikan.", 2000); }
    else SendSyntaxMessage(playerid, "/sein [kiri/kanan/off] (Shortcut: [Q] Kiri, [E] Kanan, /hazard)");
    return 1;
}

CMD:hazard(playerid, params[])
{
    if (GetPlayerState(playerid) != PLAYER_STATE_DRIVER)
        return SendErrorMessage(playerid, "Kamu harus mengemudikan kendaraan.");
    KBlink_SetMode(playerid, GetPlayerVehicleID(playerid), 3);
    return 1;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    new Cache:q1 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_veh_mods` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `veh_db_id` INT NOT NULL,\
            `mod_type` TINYINT NOT NULL DEFAULT 0,\
            `model_id` INT NOT NULL,\
            `label_text` VARCHAR(28) NOT NULL DEFAULT '',\
            `color_hex` INT NOT NULL DEFAULT -1,\
            `off_x` FLOAT NOT NULL DEFAULT 0,\
            `off_y` FLOAT NOT NULL DEFAULT 0,\
            `off_z` FLOAT NOT NULL DEFAULT 0,\
            `rot_x` FLOAT NOT NULL DEFAULT 0,\
            `rot_y` FLOAT NOT NULL DEFAULT 0,\
            `rot_z` FLOAT NOT NULL DEFAULT 0,\
            INDEX `idx_vmod_car` (`veh_db_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q1);

    for (new v = 0; v < MAX_VEHICLES; v++) {
        gKVM_LoadedCarDB[v] = 0;
        gKBlink_Mode[v] = 0;
        for (new s = 0; s < KVM_MAX_MODS_PER_VEH; s++) { gKVM_ObjID[v][s] = INVALID_OBJECT_ID; gKVM_ModDBID[v][s] = 0; }
        for (new b = 0; b < 4; b++) gKBlink_Obj[v][b] = INVALID_OBJECT_ID;
    }
    if (gKBlink_Timer != -1) KillTimer(gKBlink_Timer);
    gKBlink_Timer = SetTimer("KBlink_Tick", 520, true);
    print("[Green Line Module] 3D Vehicle Modshop, Custom Text Stickers & Blinkers/Hazard loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKVM_Open[playerid] = false;
    gKVM_TDCount[playerid] = 0;
    for (new i = 0; i < KVM_MAX_PTD; i++) gKVM_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurModshop_Close(playerid, false);
    return 1;
}

hook OnPlayerStateChange(playerid, newstate, oldstate)
{
    if (newstate == PLAYER_STATE_DRIVER) {
        KVM_LoadVehMods(GetPlayerVehicleID(playerid));
    }
    return 1;
}

hook OnVehicleDeath(vehicleid, killerid)
{
    KBlink_ClearVeh(vehicleid);
    return 1;
}

hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    // [Q] = Turn Left, [E] = Turn Right while driving!
    if (GetPlayerState(playerid) == PLAYER_STATE_DRIVER && !Dialog_Opened(playerid)) {
        new vehid = GetPlayerVehicleID(playerid);
        if ((newkeys & KEY_LOOK_LEFT) && !(oldkeys & KEY_LOOK_LEFT)) {
            KBlink_SetMode(playerid, vehid, 1);
        } else if ((newkeys & KEY_LOOK_RIGHT) && !(oldkeys & KEY_LOOK_RIGHT)) {
            KBlink_SetMode(playerid, vehid, 2);
        }
    }
    return 1;
}
