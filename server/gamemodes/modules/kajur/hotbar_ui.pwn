/*==============================================================================
    Kajur Roleplay - 5-Slot Quick Hotbar (Inventory Tangan)
    Developer: hotwill
    Module: modules/kajur/hotbar_ui.pwn

    Features:
      - 5-Slot Compact 3D Quick Hotbar positioned cleanly at bottom-center
        (x=215..425, y=338..373 — zero overlap with Minimap, Card HUD, Radial HUD, Speedo)
      - Holds Weapons (respects Gang Class 1-3!) OR Quick Consumables
        (Weed Pack, Meth Pack, Cocaine Pack, Armored Vest, Obat Stress, Bandage, Food/Drink, etc.)
      - Persisted per character in MySQL `kajur_hotbar`
      - Instant Triggers:
          * Commands: /1, /2, /3, /4, /5 (works on-foot & inside vehicle as passenger)
          * Hotkeys (On-Foot):
              - [H] Cycles active Quick Slot (1 -> 5) when not at House/Biz/Garage door
              - [N] Immediately uses active Quick Slot when standing (not crouching)
          * Clickable Mode: /hotbar opens cursor to click Slot 1-5 directly
      - Easy Setup:
          * Click item in /invgrid -> click purple "SET HOTBAR" button -> pick Slot 1-5
          * /setslot [1-5] (interactive picker of carried Weapons & Inventory items)
          * /setslot [1-5] [nama item/senjata] (fast partial match)
          * /clearslot [1-5/all]
      - Auto-Hides immediately with HUD when opening /hp, /invgrid, Clothes Shop, Spectate, or /toghud
==============================================================================*/

#if defined _KAJUR_HOTBAR_INC
    #endinput
#endif
#define _KAJUR_HOTBAR_INC

#define KHOTBAR_SLOTS           5
#define KHOTBAR_TYPE_EMPTY      0
#define KHOTBAR_TYPE_ITEM       1
#define KHOTBAR_TYPE_WEAPON     2
#define KHOTBAR_MAX_PICK        24

// Global static TextDraws (2 backdrop + 5 clickable slot boxes)
static Text:gHotbar_BG[2];
static Text:gHotbar_ClickBox[KHOTBAR_SLOTS];
static bool:gHotbar_GlobalCreated = false;

// Per-player dynamic TextDraws (10 PlayerTDs total — LAZILY created after spawn!)
static PlayerText:gHotbar_SlotModel[MAX_PLAYERS][KHOTBAR_SLOTS];
static PlayerText:gHotbar_SlotLabel[MAX_PLAYERS][KHOTBAR_SLOTS];
static bool:gHotbar_Created[MAX_PLAYERS] = {false, ...};

// Per-player hotbar data (persisted in MySQL)
static gHotbar_Type[MAX_PLAYERS][KHOTBAR_SLOTS];
static gHotbar_Item[MAX_PLAYERS][KHOTBAR_SLOTS][32];
static gHotbar_Wep[MAX_PLAYERS][KHOTBAR_SLOTS];

// Runtime state
static gHotbar_Active[MAX_PLAYERS] = {0, ...}; // 0..4
static bool:gHotbar_Pinned[MAX_PLAYERS] = {false, ...}; // DEFAULT HIDDEN (clean screen! Auto-peeks 4s when used)
static gHotbar_PeekUntil[MAX_PLAYERS] = {0, ...};
static bool:gHotbar_Shown[MAX_PLAYERS] = {false, ...};
static bool:gHotbar_Loaded[MAX_PLAYERS] = {false, ...};
static bool:gHotbar_CursorMode[MAX_PLAYERS] = {false, ...};
static gHotbar_LastKeyTick[MAX_PLAYERS] = {0, ...};

// Dialog helper state
static gHotbar_PendingItem[MAX_PLAYERS][32];
static gHotbar_SetupSlot[MAX_PLAYERS] = {0, ...};
static gHotbar_PickType[MAX_PLAYERS][KHOTBAR_MAX_PICK];
static gHotbar_PickWep[MAX_PLAYERS][KHOTBAR_MAX_PICK];
static gHotbar_PickName[MAX_PLAYERS][KHOTBAR_MAX_PICK][32];
static gHotbar_PickCount[MAX_PLAYERS] = {0, ...};

static gHotbar_Timer = -1;

// ========================= HELPERS =========================

static KajurHotbar_GetItemModel(const itemName[])
{
    for (new i = 0; i < sizeof(g_aInventoryItems); i++) {
        if (!strcmp(g_aInventoryItems[i][e_InventoryItem], itemName, true)) {
            if (g_aInventoryItems[i][e_InventoryModel] > 0)
                return g_aInventoryItems[i][e_InventoryModel];
        }
    }
    return 1279;
}

static KajurHotbar_FindInvIndex(playerid, const itemName[])
{
    new tmp[48];
    for (new i = 0; i < MAX_INVENTORY; i++) {
        if (!InventoryData[playerid][i][invExists])
            continue;
        strunpack(tmp, InventoryData[playerid][i][invItem]);
        if (!strcmp(tmp, itemName, true))
            return i;
    }
    return -1;
}

static KajurHotbar_ShortItemTag(const itemName[], out[], len)
{
    if (!strcmp(itemName, "Weed Pack", true))          format(out, len, "WEED");
    else if (!strcmp(itemName, "Meth Pack", true))     format(out, len, "METH");
    else if (!strcmp(itemName, "Cocaine Pack", true))  format(out, len, "COKE");
    else if (!strcmp(itemName, "Armored Vest", true))  format(out, len, "VEST");
    else if (!strcmp(itemName, "Obat Stress", true))   format(out, len, "OBAT");
    else if (!strcmp(itemName, "Bottle of Water", true)) format(out, len, "AIR");
    else if (!strcmp(itemName, "Cooked Burger", true)) format(out, len, "BRGR");
    else if (!strcmp(itemName, "Cooked Pizza", true))  format(out, len, "PIZA");
    else if (!strcmp(itemName, "First Aid Kit", true)) format(out, len, "MEDK");
    else if (!strcmp(itemName, "Bandage", true))       format(out, len, "BAND");
    else if (!strcmp(itemName, "Painkillers", true))   format(out, len, "PILL");
    else if (!strcmp(itemName, "Meja Packing", true))  format(out, len, "MPACK");
    else if (!strcmp(itemName, "Meja Lab", true))      format(out, len, "MLAB");
    else if (!strcmp(itemName, "Pot Bunga", true))     format(out, len, "POT");
    else {
        strmid(out, itemName, 0, 5, len);
    }
    return 1;
}

static KajurHotbar_ShortWepTag(weaponid, out[], len)
{
    switch (weaponid) {
        case 4:  format(out, len, "KNIFE");
        case 22: format(out, len, "9MM");
        case 23: format(out, len, "SIL9");
        case 24: format(out, len, "DE");
        case 25: format(out, len, "SG");
        case 28: format(out, len, "UZI");
        case 29: format(out, len, "MP5");
        case 30: format(out, len, "AK47");
        case 31: format(out, len, "M4");
        case 32: format(out, len, "TEC9");
        case 33: format(out, len, "RIFL");
        case 34: format(out, len, "SNIP");
        default: strmid(out, ReturnWeaponName(weaponid), 0, 5, len);
    }
    return 1;
}

static bool:KajurHotbar_IsSuppressed(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return true;
    if (!g_KajurHUDActive[playerid] || PlayerData[playerid][pTogHud])
        return true;
    if (g_KajurPhoneOpen[playerid] || g_KajurInvOpen[playerid] || g_KajurClothesOpen[playerid] || g_KajurTableUIOpen[playerid] || g_KajurDealerUIOpen[playerid] || g_KajurSpawnUIOpen[playerid] || g_KajurWashUIOpen[playerid] || g_KajurRobUIOpen[playerid] || g_KajurRadialOpen[playerid] || g_KajurToysEditOpen[playerid] || g_KajurFishGameOpen[playerid] || g_KajurQTEOpen[playerid])
        return true;
    if (GetPlayerState(playerid) == PLAYER_STATE_SPECTATING || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1)
        return true;
    // Clean default: stay hidden unless pinned via /hotbar, in click cursor mode, or briefly auto-peeking!
    if (!gHotbar_Pinned[playerid] && !gHotbar_CursorMode[playerid] && gettime() > gHotbar_PeekUntil[playerid])
        return true;
    return false;
}

static KajurHotbar_Peek(playerid, seconds = 4)
{
    gHotbar_PeekUntil[playerid] = gettime() + seconds;
    KajurHotbar_Show(playerid);
    return 1;
}

static bool:KajurHotbar_IsAtDoorH(playerid)
{
    new id;
    if (Garage_Nearest(playerid) != -1) return true;
    if ((id = Garage_Inside(playerid)) != -1 && IsPlayerInRangeOfPoint(playerid, 2.5, GarageData[id][garageLocInt][0], GarageData[id][garageLocInt][1], GarageData[id][garageLocInt][2])) return true;
    if (House_Nearest(playerid) != -1) return true;
    if ((id = House_Inside(playerid)) != -1 && IsPlayerInRangeOfPoint(playerid, 2.5, HouseData[id][houseInt][0], HouseData[id][houseInt][1], HouseData[id][houseInt][2])) return true;
    if (Business_Nearest(playerid) != -1) return true;
    if ((id = Business_Inside(playerid)) != -1 && IsPlayerInRangeOfPoint(playerid, 2.5, BusinessData[id][bizInt][0], BusinessData[id][bizInt][1], BusinessData[id][bizInt][2])) return true;
    return false;
}

// ========================= MYSQL PERSISTENCE =========================

static KajurHotbar_Load(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    gHotbar_Loaded[playerid] = true; // prevent duplicate queries while awaiting callback

    new query[160];
    mysql_format(g_iHandle, query, sizeof(query),
        "SELECT `slot_idx`, `slot_type`, `item_name`, `weapon_id` FROM `kajur_hotbar` WHERE `char_id` = '%d'",
        PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, query, "KajurHotbar_OnLoad", "dd", playerid, PlayerData[playerid][pID]);
    return 1;
}

forward KajurHotbar_OnLoad(playerid, charid);
public KajurHotbar_OnLoad(playerid, charid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] != charid)
        return 0;

    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        gHotbar_Type[playerid][s] = KHOTBAR_TYPE_EMPTY;
        gHotbar_Item[playerid][s][0] = EOS;
        gHotbar_Wep[playerid][s] = 0;
    }

    new rows = cache_num_rows();
    for (new r = 0; r < rows; r++) {
        new idx, stype, wep, iname[32];
        cache_get_value_int(r, "slot_idx", idx);
        cache_get_value_int(r, "slot_type", stype);
        cache_get_value_name(r, "item_name", iname, sizeof(iname));
        cache_get_value_int(r, "weapon_id", wep);

        if (idx >= 0 && idx < KHOTBAR_SLOTS) {
            gHotbar_Type[playerid][idx] = stype;
            format(gHotbar_Item[playerid][idx], 32, "%s", iname);
            gHotbar_Wep[playerid][idx] = wep;
        }
    }

    if (gHotbar_Shown[playerid]) {
        KajurHotbar_Refresh(playerid);
    }
    return 1;
}

static KajurHotbar_SaveSlot(playerid, slot)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0 || slot < 0 || slot >= KHOTBAR_SLOTS)
        return 0;

    new query[256];
    if (gHotbar_Type[playerid][slot] == KHOTBAR_TYPE_EMPTY) {
        mysql_format(g_iHandle, query, sizeof(query),
            "DELETE FROM `kajur_hotbar` WHERE `char_id` = '%d' AND `slot_idx` = '%d'",
            PlayerData[playerid][pID], slot);
    } else {
        mysql_format(g_iHandle, query, sizeof(query),
            "INSERT INTO `kajur_hotbar` (`char_id`, `slot_idx`, `slot_type`, `item_name`, `weapon_id`) VALUES ('%d', '%d', '%d', '%e', '%d') ON DUPLICATE KEY UPDATE `slot_type` = '%d', `item_name` = '%e', `weapon_id` = '%d'",
            PlayerData[playerid][pID], slot, gHotbar_Type[playerid][slot], gHotbar_Item[playerid][slot], gHotbar_Wep[playerid][slot],
            gHotbar_Type[playerid][slot], gHotbar_Item[playerid][slot], gHotbar_Wep[playerid][slot]);
    }
    mysql_tquery(g_iHandle, query);
    return 1;
}

// ========================= TEXTDRAW CREATION & RENDERING =========================

static KajurHotbar_CreateGlobal()
{
    if (gHotbar_GlobalCreated)
        return 1;

    // 0: Outer dark glass container (centered at x=320.0, y=338..373 — cleanly above Radial HUD y=381)
    gHotbar_BG[0] = TextDrawCreate(215.0, 338.0, "ld_spac:white");
    TextDrawFont(gHotbar_BG[0], 4);
    TextDrawTextSize(gHotbar_BG[0], 210.0, 35.0);
    TextDrawColor(gHotbar_BG[0], 0x07120BB8);

    // 1: Top thin cyan glow accent line
    gHotbar_BG[1] = TextDrawCreate(215.0, 338.0, "ld_spac:white");
    TextDrawFont(gHotbar_BG[1], 4);
    TextDrawTextSize(gHotbar_BG[1], 210.0, 1.2);
    TextDrawColor(gHotbar_BG[1], 0x39FF1499);

    // 5 clickable slot backdrops (38x30.5 each, 3px gap)
    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        new Float:sx = 219.0 + (float(s) * 41.0);
        gHotbar_ClickBox[s] = TextDrawCreate(sx, 340.5, "ld_spac:white");
        TextDrawFont(gHotbar_ClickBox[s], 4);
        TextDrawTextSize(gHotbar_ClickBox[s], 38.0, 30.5);
        TextDrawColor(gHotbar_ClickBox[s], 0x0E2B19D8);
        TextDrawSetSelectable(gHotbar_ClickBox[s], 1);
    }

    gHotbar_GlobalCreated = true;
    return 1;
}

static KajurHotbar_CreatePlayer(playerid)
{
    if (gHotbar_Created[playerid])
        return 1;

    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        new Float:sx = 219.0 + (float(s) * 41.0);

        // 3D Preview Box (non-selectable so clicks pass cleanly to gHotbar_ClickBox!)
        gHotbar_SlotModel[playerid][s] = CreatePlayerTextDraw(playerid, sx + 1.0, 341.0, "_");
        PlayerTextDrawFont(playerid, gHotbar_SlotModel[playerid][s], 5);
        PlayerTextDrawTextSize(playerid, gHotbar_SlotModel[playerid][s], 36.0, 20.0);
        PlayerTextDrawColor(playerid, gHotbar_SlotModel[playerid][s], 0xFFFFFFFF);
        PlayerTextDrawBackgroundColor(playerid, gHotbar_SlotModel[playerid][s], 0x07120BB0);
        PlayerTextDrawSetPreviewModel(playerid, gHotbar_SlotModel[playerid][s], 19300);
        PlayerTextDrawSetPreviewRot(playerid, gHotbar_SlotModel[playerid][s], -15.0, 0.0, -25.0, 1.0);
        PlayerTextDrawSetSelectable(playerid, gHotbar_SlotModel[playerid][s], 0);

        // Compact bottom label (slot number + short tag + qty/ammo)
        gHotbar_SlotLabel[playerid][s] = CreatePlayerTextDraw(playerid, sx + 19.0, 362.0, "_");
        PlayerTextDrawFont(playerid, gHotbar_SlotLabel[playerid][s], 1);
        PlayerTextDrawLetterSize(playerid, gHotbar_SlotLabel[playerid][s], 0.132, 0.64);
        PlayerTextDrawAlignment(playerid, gHotbar_SlotLabel[playerid][s], 2);
        PlayerTextDrawColor(playerid, gHotbar_SlotLabel[playerid][s], 0xE2E8F0FF);
        PlayerTextDrawSetOutline(playerid, gHotbar_SlotLabel[playerid][s], 0);
        PlayerTextDrawSetShadow(playerid, gHotbar_SlotLabel[playerid][s], 0);
        PlayerTextDrawSetProportional(playerid, gHotbar_SlotLabel[playerid][s], 1);
    }

    gHotbar_Created[playerid] = true;
    return 1;
}

static KajurHotbar_DestroyPlayer(playerid)
{
    if (!gHotbar_Created[playerid])
        return 0;

    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        if (gHotbar_SlotModel[playerid][s] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gHotbar_SlotModel[playerid][s]);
            gHotbar_SlotModel[playerid][s] = PlayerText:INVALID_TEXT_DRAW;
        }
        if (gHotbar_SlotLabel[playerid][s] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gHotbar_SlotLabel[playerid][s]);
            gHotbar_SlotLabel[playerid][s] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gHotbar_Created[playerid] = false;
    return 1;
}

stock KajurHotbar_Refresh(playerid)
{
    if (!gHotbar_Shown[playerid] || !gHotbar_Created[playerid])
        return 0;

    new curWep = GetPlayerWeapon(playerid);

    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        new bool:isActive = (gHotbar_Active[playerid] == s);
        new stype = gHotbar_Type[playerid][s];

        if (stype == KHOTBAR_TYPE_WEAPON && gHotbar_Wep[playerid][s] > 0) {
            new wep = gHotbar_Wep[playerid][s];
            new model = GetWeaponModel(wep);
            if (model <= 0) model = 346;

            new bool:owned = (PlayerHasWeapon(playerid, wep) != 0);
            new bool:armed = (owned && curWep == wep);

            new bgCol = 0x12261AE0;
            if (!owned) bgCol = 0x450A0AC8;
            else if (armed) bgCol = 0x16A34A88;
            else if (isActive) bgCol = 0x39FF1466;

            PlayerTextDrawSetPreviewModel(playerid, gHotbar_SlotModel[playerid][s], model);
            PlayerTextDrawSetPreviewRot(playerid, gHotbar_SlotModel[playerid][s], 0.0, 0.0, -35.0, 1.0);
            PlayerTextDrawBackgroundColor(playerid, gHotbar_SlotModel[playerid][s], bgCol);
            PlayerTextDrawShow(playerid, gHotbar_SlotModel[playerid][s]);

            new tag[12];
            KajurHotbar_ShortWepTag(wep, tag, sizeof(tag));

            if (!owned) {
                PlayerTextDrawSetString(playerid, gHotbar_SlotLabel[playerid][s], sprintf("%s%d ~r~HABIS", isActive ? "~g~~h~" : "~w~", s + 1));
            } else if (wep == 4) {
                PlayerTextDrawSetString(playerid, gHotbar_SlotLabel[playerid][s], sprintf("%s%d ~w~%s", isActive ? "~g~~h~" : "~y~", s + 1, tag));
            } else {
                new ammo = ReturnWeaponAmmo(playerid, wep);
                PlayerTextDrawSetString(playerid, gHotbar_SlotLabel[playerid][s], sprintf("%s%d ~w~%s ~y~%d", isActive ? "~g~~h~" : "~y~", s + 1, tag, ammo));
            }
            PlayerTextDrawShow(playerid, gHotbar_SlotLabel[playerid][s]);
        }
        else if (stype == KHOTBAR_TYPE_ITEM && gHotbar_Item[playerid][s][0] != EOS) {
            new model = KajurHotbar_GetItemModel(gHotbar_Item[playerid][s]);
            new qty = Inventory_Count(playerid, gHotbar_Item[playerid][s]);

            new bgCol = 0x12261AE0;
            if (qty <= 0) bgCol = 0x450A0AC8;
            else if (isActive) bgCol = 0x39FF1466;

            PlayerTextDrawSetPreviewModel(playerid, gHotbar_SlotModel[playerid][s], model);
            PlayerTextDrawSetPreviewRot(playerid, gHotbar_SlotModel[playerid][s], -15.0, 0.0, -25.0, 1.0);
            PlayerTextDrawBackgroundColor(playerid, gHotbar_SlotModel[playerid][s], bgCol);
            PlayerTextDrawShow(playerid, gHotbar_SlotModel[playerid][s]);

            new tag[12];
            KajurHotbar_ShortItemTag(gHotbar_Item[playerid][s], tag, sizeof(tag));

            if (qty <= 0) {
                PlayerTextDrawSetString(playerid, gHotbar_SlotLabel[playerid][s], sprintf("%s%d ~r~0", isActive ? "~g~~h~" : "~w~", s + 1));
            } else {
                PlayerTextDrawSetString(playerid, gHotbar_SlotLabel[playerid][s], sprintf("%s%d ~w~%s~g~x%d", isActive ? "~g~~h~" : "~y~", s + 1, tag, qty));
            }
            PlayerTextDrawShow(playerid, gHotbar_SlotLabel[playerid][s]);
        }
        else {
            new bgCol = isActive ? 0x16B81A55 : 0x07120BB0;
            PlayerTextDrawSetPreviewModel(playerid, gHotbar_SlotModel[playerid][s], 19300);
            PlayerTextDrawBackgroundColor(playerid, gHotbar_SlotModel[playerid][s], bgCol);
            PlayerTextDrawShow(playerid, gHotbar_SlotModel[playerid][s]);

            PlayerTextDrawSetString(playerid, gHotbar_SlotLabel[playerid][s], sprintf("%s%d ~w~-", isActive ? "~g~~h~" : "~w~", s + 1));
            PlayerTextDrawShow(playerid, gHotbar_SlotLabel[playerid][s]);
        }
    }
    return 1;
}

stock KajurHotbar_Show(playerid)
{
    if (KajurHotbar_IsSuppressed(playerid))
        return 0;

    if (!gHotbar_GlobalCreated) KajurHotbar_CreateGlobal();
    if (!gHotbar_Created[playerid]) KajurHotbar_CreatePlayer(playerid);

    if (!gHotbar_Shown[playerid]) {
        TextDrawShowForPlayer(playerid, gHotbar_BG[0]);
        TextDrawShowForPlayer(playerid, gHotbar_BG[1]);
        for (new s = 0; s < KHOTBAR_SLOTS; s++) {
            TextDrawShowForPlayer(playerid, gHotbar_ClickBox[s]);
        }
        gHotbar_Shown[playerid] = true;
    }

    KajurHotbar_Refresh(playerid);
    return 1;
}

stock KajurHotbar_Hide(playerid)
{
    if (gHotbar_CursorMode[playerid]) {
        gHotbar_CursorMode[playerid] = false;
        CancelSelectTextDraw(playerid);
    }

    if (!gHotbar_Shown[playerid])
        return 0;

    TextDrawHideForPlayer(playerid, gHotbar_BG[0]);
    TextDrawHideForPlayer(playerid, gHotbar_BG[1]);
    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        TextDrawHideForPlayer(playerid, gHotbar_ClickBox[s]);
        if (gHotbar_Created[playerid]) {
            PlayerTextDrawHide(playerid, gHotbar_SlotModel[playerid][s]);
            PlayerTextDrawHide(playerid, gHotbar_SlotLabel[playerid][s]);
        }
    }
    gHotbar_Shown[playerid] = false;
    return 1;
}

// Called immediately by modern_hud.pwn whenever HUD / Phone / Inventory / Clothes / Spec toggles
forward KajurHotbar_SyncVis(playerid);
public KajurHotbar_SyncVis(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    if (KajurHotbar_IsSuppressed(playerid)) {
        KajurHotbar_Hide(playerid);
    } else {
        KajurHotbar_Show(playerid);
    }
    return 1;
}

// ========================= SLOT EXECUTION =========================

stock KajurHotbar_UseSlot(playerid, slot)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (slot < 0 || slot >= KHOTBAR_SLOTS)
        return 0;

    if (PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pStunned] || IsPlayerInEvent(playerid))
        return SendErrorMessage(playerid, "Kamu tidak bisa menggunakan Quick Hotbar saat ini!");

    gHotbar_Active[playerid] = slot;
    KajurHotbar_Peek(playerid, 4);
    new stype = gHotbar_Type[playerid][slot];

    if (stype == KHOTBAR_TYPE_EMPTY) {
        PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_INFO, sprintf("SLOT %d KOSONG", slot + 1), sprintf("Isi slot ini pakai /setslot %d atau lewat /invgrid.", slot + 1), 3200);
        KajurHotbar_Refresh(playerid);
        return 1;
    }

    if (stype == KHOTBAR_TYPE_WEAPON) {
        new wep = gHotbar_Wep[playerid][slot];
        if (wep <= 0 || !PlayerHasWeapon(playerid, wep)) {
            PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_ERROR, "SENJATA KOSONG", sprintf("Kamu tidak membawa %s saat ini.", ReturnWeaponName(wep)), 3000);
            KajurHotbar_Refresh(playerid);
            return 1;
        }

        if (!KajurWeapon_CanUse(playerid, wep)) {
            new cls = KajurWeapon_GetClass(wep);
            PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_ERROR, sprintf("BUTUH CLASS %d", cls), sprintf("%s terkunci untuk tier geng kamu saat ini!", ReturnWeaponName(wep)), 3500);
            return 1;
        }

        if (GetPlayerWeapon(playerid) == wep) {
            // Holster
            SetPlayerArmedWeapon(playerid, 0);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s menyimpan kembali %s dari tangannya.", ReturnName(playerid, 0, 1), ReturnWeaponName(wep));
            ShowKajurToast(playerid, TOAST_INFO, "HOLSTER", sprintf("%s disimpan kembali.", ReturnWeaponName(wep)), 2000);
        } else {
            // Quick draw
            SetPlayerArmedWeapon(playerid, wep);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s menarik %s dengan cepat dari slot tangannya.", ReturnName(playerid, 0, 1), ReturnWeaponName(wep));
            ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("SLOT %d - EQUIP", slot + 1), sprintf("Memegang %s.", ReturnWeaponName(wep)), 2000);
        }
        KajurHotbar_Refresh(playerid);
        return 1;
    }

    if (stype == KHOTBAR_TYPE_ITEM) {
        new itemName[32];
        format(itemName, sizeof(itemName), "%s", gHotbar_Item[playerid][slot]);

        new invIdx = KajurHotbar_FindInvIndex(playerid, itemName);
        if (invIdx == -1 || Inventory_Count(playerid, itemName) < 1) {
            PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_ERROR, "ITEM HABIS", sprintf("%s di tasmu sudah habis!", itemName), 3000);
            KajurHotbar_Refresh(playerid);
            return 1;
        }

        PlayerData[playerid][pInventoryItem] = invIdx;
        CallLocalFunction("OnPlayerUseInvItem", "dds", playerid, invIdx, itemName);
        KajurHotbar_Refresh(playerid);
        return 1;
    }

    return 1;
}

// ========================= INVGRID & INTERACTIVE ASSIGN =========================

// Called from inventory_ui.pwn when player clicks purple "SET HOTBAR" button
forward KajurHotbar_AssignItem(playerid, const itemName[]);
public KajurHotbar_AssignItem(playerid, const itemName[])
{
    if (!IsPlayerConnected(playerid) || itemName[0] == EOS)
        return 0;

    format(gHotbar_PendingItem[playerid], 32, "%s", itemName);

    new list[384], line[72];
    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        if (gHotbar_Type[playerid][s] == KHOTBAR_TYPE_WEAPON && gHotbar_Wep[playerid][s] > 0) {
            format(line, sizeof(line), ""YELLOW"Slot %d\t"CYAN"[Senjata] %s\n", s + 1, ReturnWeaponName(gHotbar_Wep[playerid][s]));
        } else if (gHotbar_Type[playerid][s] == KHOTBAR_TYPE_ITEM && gHotbar_Item[playerid][s][0] != EOS) {
            format(line, sizeof(line), ""YELLOW"Slot %d\t"GREEN"[Item] %s\n", s + 1, gHotbar_Item[playerid][s]);
        } else {
            format(line, sizeof(line), ""YELLOW"Slot %d\t"GREY"(Kosong)\n", s + 1);
        }
        strcat(list, line);
    }

    Dialog_Show(playerid, KHotbarPickSlot, DIALOG_STYLE_LIST,
        sprintf("Pasang '%s' ke Quick Hotbar", itemName), list, "Pasang", "Batal");
    return 1;
}

Dialog:KHotbarPickSlot(playerid, response, listitem, inputtext[])
{
    if (!response || listitem < 0 || listitem >= KHOTBAR_SLOTS || gHotbar_PendingItem[playerid][0] == EOS)
        return 1;

    gHotbar_Type[playerid][listitem] = KHOTBAR_TYPE_ITEM;
    format(gHotbar_Item[playerid][listitem], 32, "%s", gHotbar_PendingItem[playerid]);
    gHotbar_Wep[playerid][listitem] = 0;
    KajurHotbar_SaveSlot(playerid, listitem);
    KajurHotbar_Peek(playerid, 5);
    KajurHotbar_Refresh(playerid);

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("SLOT %d TERPASANG", listitem + 1),
        sprintf("%s dipasang di Slot %d! Pakai via /%d atau [H]+[N].", gHotbar_PendingItem[playerid], listitem + 1, listitem + 1), 4000);
    gHotbar_PendingItem[playerid][0] = EOS;
    return 1;
}

static KajurHotbar_OpenSlotPicker(playerid, slot)
{
    gHotbar_SetupSlot[playerid] = slot;
    gHotbar_PickCount[playerid] = 0;

    new body[1024], line[96];
    strcat(body, "Tipe\tNama Item / Senjata\tJumlah / Ammo\n");

    // 1. Carried Weapons first
    for (new i = 1; i < MAX_WEAPON_SLOT && gHotbar_PickCount[playerid] < KHOTBAR_MAX_PICK; i++) {
        new wep = PlayerGuns[playerid][i][weapon_id];
        if (wep > 0) {
            new idx = gHotbar_PickCount[playerid]++;
            gHotbar_PickType[playerid][idx] = KHOTBAR_TYPE_WEAPON;
            gHotbar_PickWep[playerid][idx] = wep;
            format(gHotbar_PickName[playerid][idx], 32, "%s", ReturnWeaponName(wep));

            if (wep == 4) {
                format(line, sizeof(line), ""CYAN"Senjata\t"WHITE"%s\t"GREY"Melee\n", ReturnWeaponName(wep));
            } else {
                format(line, sizeof(line), ""CYAN"Senjata\t"WHITE"%s\t"YELLOW"%d peluru\n", ReturnWeaponName(wep), PlayerGuns[playerid][i][weapon_ammo]);
            }
            strcat(body, line);
        }
    }

    // 2. Inventory items
    new iname[48];
    for (new i = 0; i < MAX_INVENTORY && gHotbar_PickCount[playerid] < KHOTBAR_MAX_PICK; i++) {
        if (!InventoryData[playerid][i][invExists])
            continue;
        strunpack(iname, InventoryData[playerid][i][invItem]);

        new idx = gHotbar_PickCount[playerid]++;
        gHotbar_PickType[playerid][idx] = KHOTBAR_TYPE_ITEM;
        gHotbar_PickWep[playerid][idx] = 0;
        format(gHotbar_PickName[playerid][idx], 32, "%s", iname);

        format(line, sizeof(line), ""GREEN"Item\t"WHITE"%s\t"YELLOW"x%d\n", iname, InventoryData[playerid][i][invQuantity]);
        strcat(body, line);
    }

    if (gHotbar_PickCount[playerid] == 0) {
        return SendErrorMessage(playerid, "Kamu tidak memiliki senjata maupun item di tas untuk dipasang ke Quick Hotbar!");
    }

    Dialog_Show(playerid, KHotbarPicker, DIALOG_STYLE_TABLIST_HEADERS,
        sprintf("Isi Quick Hotbar - Slot %d", slot + 1), body, "Pasang", "Batal");
    return 1;
}

Dialog:KHotbarPicker(playerid, response, listitem, inputtext[])
{
    if (!response || listitem < 0 || listitem >= gHotbar_PickCount[playerid])
        return 1;

    new slot = gHotbar_SetupSlot[playerid];
    if (slot < 0 || slot >= KHOTBAR_SLOTS)
        return 1;

    new stype = gHotbar_PickType[playerid][listitem];
    gHotbar_Type[playerid][slot] = stype;
    if (stype == KHOTBAR_TYPE_WEAPON) {
        gHotbar_Wep[playerid][slot] = gHotbar_PickWep[playerid][listitem];
        gHotbar_Item[playerid][slot][0] = EOS;
    } else {
        gHotbar_Wep[playerid][slot] = 0;
        format(gHotbar_Item[playerid][slot], 32, "%s", gHotbar_PickName[playerid][listitem]);
    }

    KajurHotbar_SaveSlot(playerid, slot);
    KajurHotbar_Peek(playerid, 5);
    KajurHotbar_Refresh(playerid);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

    ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("SLOT %d TERPASANG", slot + 1),
        sprintf("%s dipasang ke Slot %d! Pakai /%d atau [H]+[N].", gHotbar_PickName[playerid][listitem], slot + 1, slot + 1), 4000);
    return 1;
}

// ========================= TICK & CLICK HANDLER =========================

forward KajurHotbar_Tick();
public KajurHotbar_Tick()
{
    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !SQL_IsCharacterLogged(i) || !IsPlayerSpawned(i))
            continue;

        if (!gHotbar_Loaded[i] && PlayerData[i][pID] > 0) {
            KajurHotbar_Load(i);
        }

        if (KajurHotbar_IsSuppressed(i)) {
            if (gHotbar_Shown[i]) KajurHotbar_Hide(i);
            continue;
        }

        if (!gHotbar_Shown[i]) {
            KajurHotbar_Show(i);
        } else {
            KajurHotbar_Refresh(i);
        }
    }
    return 1;
}

forward KajurHotbar_OnClickTD(playerid, Text:clickedid);
public KajurHotbar_OnClickTD(playerid, Text:clickedid)
{
    if (!gHotbar_CursorMode[playerid])
        return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        gHotbar_CursorMode[playerid] = false;
        KajurHotbar_SyncVis(playerid);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        if (clickedid == gHotbar_ClickBox[s]) {
            gHotbar_CursorMode[playerid] = false;
            CancelSelectTextDraw(playerid);
            KajurHotbar_UseSlot(playerid, s);
            return 1;
        }
    }
    return 0;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_hotbar` (\
            `char_id` INT(11) NOT NULL,\
            `slot_idx` TINYINT(4) NOT NULL,\
            `slot_type` TINYINT(4) NOT NULL DEFAULT 0,\
            `item_name` VARCHAR(32) NOT NULL DEFAULT '',\
            `weapon_id` INT(11) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`char_id`, `slot_idx`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    KajurHotbar_CreateGlobal();

    if (gHotbar_Timer != -1) KillTimer(gHotbar_Timer);
    gHotbar_Timer = SetTimer("KajurHotbar_Tick", 1200, true);

    print("[Green Line Module] 5-Slot Quick Hotbar (Inventory Tangan) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    // NEVER create PlayerTextDraws here! Only initialize handles safely.
    for (new s = 0; s < KHOTBAR_SLOTS; s++) {
        gHotbar_SlotModel[playerid][s] = PlayerText:INVALID_TEXT_DRAW;
        gHotbar_SlotLabel[playerid][s] = PlayerText:INVALID_TEXT_DRAW;
        gHotbar_Type[playerid][s] = KHOTBAR_TYPE_EMPTY;
        gHotbar_Item[playerid][s][0] = EOS;
        gHotbar_Wep[playerid][s] = 0;
    }
    gHotbar_Created[playerid] = false;
    gHotbar_Shown[playerid] = false;
    gHotbar_Loaded[playerid] = false;
    gHotbar_Pinned[playerid] = false;
    gHotbar_PeekUntil[playerid] = 0;
    gHotbar_Active[playerid] = 0;
    gHotbar_CursorMode[playerid] = false;
    gHotbar_LastKeyTick[playerid] = 0;
    gHotbar_PendingItem[playerid][0] = EOS;
    gHotbar_PickCount[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurHotbar_Hide(playerid);
    KajurHotbar_DestroyPlayer(playerid);
    gHotbar_Loaded[playerid] = false;
    gHotbar_CursorMode[playerid] = false;
    return 1;
}

hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 1;

    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT || Dialog_Opened(playerid) || g_KajurPhoneOpen[playerid] || g_KajurInvOpen[playerid] || g_KajurClothesOpen[playerid] || g_KajurTableUIOpen[playerid] || g_KajurDealerUIOpen[playerid] || g_KajurSpawnUIOpen[playerid] || g_KajurWashUIOpen[playerid] || g_KajurRobUIOpen[playerid] || g_KajurRadialOpen[playerid] || g_KajurToysEditOpen[playerid] || g_KajurFishGameOpen[playerid] || g_KajurQTEOpen[playerid] || g_KajurSuiteUIOpen[playerid])
        return 1;

    // [H] Cycle active Quick Hotbar slot (1 -> 2 -> 3 -> 4 -> 5) & auto-peek 4s when not at House/Biz/Garage door
    if ((newkeys & KEY_CTRL_BACK) && !(oldkeys & KEY_CTRL_BACK)) {
        if (!KajurHotbar_IsAtDoorH(playerid)) {
            new tick = GetTickCount();
            if (tick - gHotbar_LastKeyTick[playerid] >= 180) {
                gHotbar_LastKeyTick[playerid] = tick;
                gHotbar_Active[playerid] = (gHotbar_Active[playerid] + 1) % KHOTBAR_SLOTS;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                KajurHotbar_Peek(playerid, 4);
            }
        }
    }

    // [N] Use active Quick Hotbar slot when standing (yields to Android/PC job & badside context shortcuts + crouching item pickup!)
    if ((newkeys & KEY_NO) && !(oldkeys & KEY_NO)) {
        if (GetPlayerSpecialAction(playerid) != SPECIAL_ACTION_DUCK) {
            if (CallLocalFunction("KajurShort_HasContext", "d", playerid))
                return 1;
            new tick = GetTickCount();
            if (tick - gHotbar_LastKeyTick[playerid] >= 350) {
                gHotbar_LastKeyTick[playerid] = tick;
                KajurHotbar_UseSlot(playerid, gHotbar_Active[playerid]);
            }
        }
    }
    return 1;
}

// ========================= COMMANDS =========================

CMD:1(playerid, params[]) return KajurHotbar_UseSlot(playerid, 0);
CMD:2(playerid, params[]) return KajurHotbar_UseSlot(playerid, 1);
CMD:3(playerid, params[]) return KajurHotbar_UseSlot(playerid, 2);
CMD:4(playerid, params[]) return KajurHotbar_UseSlot(playerid, 3);
CMD:5(playerid, params[]) return KajurHotbar_UseSlot(playerid, 4);

CMD:setslot(playerid, params[])
{
    if (!IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu belum spawn.");

    new slot, query[32];
    if (sscanf(params, "dS()[32]", slot, query))
        return SendSyntaxMessage(playerid, "/setslot [1-5] [opsional: nama item/senjata] (Kosongkan argumen ke-2 untuk pilih via menu!)");

    if (slot < 1 || slot > KHOTBAR_SLOTS)
        return SendErrorMessage(playerid, "Nomor slot harus antara 1 sampai 5!");

    new idx = slot - 1;

    // No 2nd argument -> open interactive picker dialog!
    if (query[0] == EOS) {
        return KajurHotbar_OpenSlotPicker(playerid, idx);
    }

    // 1. Try partial match against carried weapons
    for (new i = 1; i < MAX_WEAPON_SLOT; i++) {
        new wep = PlayerGuns[playerid][i][weapon_id];
        if (wep > 0) {
            new wname[32];
            format(wname, sizeof(wname), "%s", ReturnWeaponName(wep));
            if (strfind(wname, query, true) != -1 ||
                (!strcmp(query, "de", true) && wep == 24) ||
                (!strcmp(query, "sg", true) && wep == 25) ||
                (!strcmp(query, "ak", true) && wep == 30) ||
                (!strcmp(query, "9mm", true) && wep == 22))
            {
                gHotbar_Type[playerid][idx] = KHOTBAR_TYPE_WEAPON;
                gHotbar_Wep[playerid][idx] = wep;
                gHotbar_Item[playerid][idx][0] = EOS;
                KajurHotbar_SaveSlot(playerid, idx);
                KajurHotbar_Peek(playerid, 4);
                KajurHotbar_Refresh(playerid);
                PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("SLOT %d - SENJATA", slot), sprintf("%s dipasang ke Slot %d! Pakai /%d.", wname, slot, slot), 3500);
                return 1;
            }
        }
    }

    // 2. Try partial match against carried inventory items
    new iname[48];
    for (new i = 0; i < MAX_INVENTORY; i++) {
        if (!InventoryData[playerid][i][invExists])
            continue;
        strunpack(iname, InventoryData[playerid][i][invItem]);
        if (strfind(iname, query, true) != -1) {
            gHotbar_Type[playerid][idx] = KHOTBAR_TYPE_ITEM;
            format(gHotbar_Item[playerid][idx], 32, "%s", iname);
            gHotbar_Wep[playerid][idx] = 0;
            KajurHotbar_SaveSlot(playerid, idx);
            KajurHotbar_Peek(playerid, 4);
            KajurHotbar_Refresh(playerid);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("SLOT %d - ITEM", slot), sprintf("%s dipasang ke Slot %d! Pakai /%d.", iname, slot, slot), 3500);
            return 1;
        }
    }

    SendErrorMessage(playerid, "Senjata/Item '%s' tidak ditemukan di karaktermu! Ketik /setslot %d tanpa teks untuk memilih lewat menu.", query, slot);
    return 1;
}

CMD:clearslot(playerid, params[])
{
    if (isnull(params))
        return SendSyntaxMessage(playerid, "/clearslot [1-5 / all]");

    if (!strcmp(params, "all", true)) {
        for (new s = 0; s < KHOTBAR_SLOTS; s++) {
            gHotbar_Type[playerid][s] = KHOTBAR_TYPE_EMPTY;
            gHotbar_Item[playerid][s][0] = EOS;
            gHotbar_Wep[playerid][s] = 0;
            KajurHotbar_SaveSlot(playerid, s);
        }
        KajurHotbar_Refresh(playerid);
        ShowKajurToast(playerid, TOAST_INFO, "HOTBAR DIBERSIHKAN", "Semua 5 slot Quick Hotbar telah dikosongkan.", 3000);
        return 1;
    }

    new slot = strval(params);
    if (slot < 1 || slot > KHOTBAR_SLOTS)
        return SendErrorMessage(playerid, "Gunakan angka 1-5 atau 'all'.");

    new idx = slot - 1;
    gHotbar_Type[playerid][idx] = KHOTBAR_TYPE_EMPTY;
    gHotbar_Item[playerid][idx][0] = EOS;
    gHotbar_Wep[playerid][idx] = 0;
    KajurHotbar_SaveSlot(playerid, idx);
    KajurHotbar_Refresh(playerid);

    ShowKajurToast(playerid, TOAST_INFO, sprintf("SLOT %d KOSONG", slot), sprintf("Slot %d Quick Hotbar berhasil dikosongkan.", slot), 2800);
    return 1;
}

CMD:hotbar(playerid, params[])
{
    if (!IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu belum spawn.");

    if (isnull(params) || !strcmp(params, "toggle", true)) {
        gHotbar_Pinned[playerid] = !gHotbar_Pinned[playerid];
        gHotbar_PeekUntil[playerid] = 0;
        KajurHotbar_SyncVis(playerid);
        PlayerPlaySound(playerid, gHotbar_Pinned[playerid] ? 1083 : 1084, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_INFO, "QUICK HOTBAR", gHotbar_Pinned[playerid] ? "Quick Hotbar DITAMPILKAN. Ketik /hotbar lagi untuk sembunyikan." : "Quick Hotbar DISEMBUNYIKAN (Auto-Peek 4 dtk saat pakai /1-/5 atau H).", 4000);
        return 1;
    }

    if (!strcmp(params, "show", true) || !strcmp(params, "on", true)) {
        gHotbar_Pinned[playerid] = true;
        KajurHotbar_SyncVis(playerid);
        ShowKajurToast(playerid, TOAST_SUCCESS, "QUICK HOTBAR", "5-Slot Quick Hotbar ditampilkan permanen.", 3000);
        return 1;
    }

    if (!strcmp(params, "hide", true) || !strcmp(params, "off", true)) {
        gHotbar_Pinned[playerid] = false;
        gHotbar_PeekUntil[playerid] = 0;
        KajurHotbar_Hide(playerid);
        ShowKajurToast(playerid, TOAST_INFO, "QUICK HOTBAR", "Quick Hotbar disembunyikan (Auto-Peek saat pakai /1-/5 atau H).", 3500);
        return 1;
    }

    if (!strcmp(params, "click", true) || !strcmp(params, "klik", true)) {
        if (g_KajurPhoneOpen[playerid] || g_KajurInvOpen[playerid] || g_KajurClothesOpen[playerid] || g_KajurTableUIOpen[playerid] || g_KajurDealerUIOpen[playerid] || g_KajurSpawnUIOpen[playerid] || g_KajurWashUIOpen[playerid] || g_KajurRobUIOpen[playerid] || g_KajurRadialOpen[playerid] || g_KajurToysEditOpen[playerid] || g_KajurFishGameOpen[playerid] || g_KajurQTEOpen[playerid])
            return SendErrorMessage(playerid, "Tutup overlay lain terlebih dahulu.");

        if (gHotbar_CursorMode[playerid]) {
            gHotbar_CursorMode[playerid] = false;
            CancelSelectTextDraw(playerid);
            KajurHotbar_SyncVis(playerid);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        } else {
            gHotbar_CursorMode[playerid] = true;
            KajurHotbar_Show(playerid);
            SelectTextDraw(playerid, 0x39FF14FF);
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            SendServerMessage(playerid, "Mode Klik Hotbar aktif! Klik Slot "YELLOW"1-5 "WHITE"langsung di layar (ESC untuk batal).");
        }
        return 1;
    }

    return SendSyntaxMessage(playerid, "/hotbar (toggle Show/Hide) | /hotbar [show/hide/click]");
}
