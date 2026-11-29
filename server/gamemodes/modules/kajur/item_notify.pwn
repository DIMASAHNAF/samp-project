/*==============================================================================
    Kajur Roleplay - FiveM-Style 1-Column Item Transaction Popup
    Developer: hotwill
    Module: modules/kajur/item_notify.pwn

    Features:
      - Appears ONLY when an item or cash enters/leaves inventory
        (auto-hooked on Inventory_Add, Inventory_Remove, and GiveMoney)
      - Sleek 1-Column FiveM Card Design (56x72):
          * Rich Green tinted 3D preview box (+IN) when receiving items/cash
          * Rich Red tinted 3D preview box (-OUT) when losing/spending items/cash
          * Crisp 3D model preview + bold white item name + colored delta (+1x / +$500 / -3x)
      - Smart Anti-Overlap Placement:
          * Default: Bottom-Left cleanly between Minimap (x=148) and Hotbar/Speedo3 (x=214)
            at x=154..210, y=358..430 (stacks up to 2 cards vertically in 1 column on dual
            transactions like -Weed Pack & +Dirty Money)
          * When /invgrid or /meja is open: Shifts cleanly to Far-Left x=20..76 above Minimap
      - Auto-merges rapid identical transactions (+1x -> +2x -> +3x) & auto-fades after 3.5s
      - Zero permanent PlayerTextDraws (created lazily on transaction, destroyed on fade)
==============================================================================*/

#if defined _KAJUR_ITEMNOTIF_INC
    #endinput
#endif
#define _KAJUR_ITEMNOTIF_INC

#define KITEM_MAX_SLOTS     2
#define KITEM_TD_PER_SLOT   7
#define KITEM_CARD_W        56.0
#define KITEM_CARD_H        72.0
#define KITEM_DURATION_MS   3600

enum E_KITEM_SLOT {
    bool:kiActive,
    kiItem[32],
    kiModel,
    kiQty,
    kiDir,              // 1 = MASUK (+IN, Green), 0 = KELUAR (-OUT, Red)
    kiExpireTick,
    bool:kiLeftShift    // true if rendered at far-left while Inv/Table UI is open
};

static gKItemSlot[MAX_PLAYERS][KITEM_MAX_SLOTS][E_KITEM_SLOT];
static PlayerText:gKItemTD[MAX_PLAYERS][KITEM_MAX_SLOTS][KITEM_TD_PER_SLOT];
static gKItemTimer = -1;

// ========================= HELPERS =========================

static KajurItemNotif_ResolveModel(const itemName[], modelid)
{
    if (modelid > 0) return modelid;
    if (!strcmp(itemName, "Cash", true) || !strcmp(itemName, "Dirty Money", true))
        return 1212;

    for (new i = 0; i < sizeof(g_aInventoryItems); i++) {
        if (!strcmp(g_aInventoryItems[i][e_InventoryItem], itemName, true)) {
            if (g_aInventoryItems[i][e_InventoryModel] > 0)
                return g_aInventoryItems[i][e_InventoryModel];
        }
    }
    return 1279;
}

static bool:KajurItemNotif_IsMoneyItem(const itemName[])
{
    return (!strcmp(itemName, "Cash", true) || !strcmp(itemName, "Dirty Money", true));
}

static KajurItemNotif_ShortName(const itemName[], out[], len)
{
    if (!strcmp(itemName, "Marijuana Seeds", true))  format(out, len, "Weed Seed");
    else if (!strcmp(itemName, "Bottle of Water", true)) format(out, len, "Air Mineral");
    else if (!strcmp(itemName, "Cairan Ekstrak", true))  format(out, len, "Cairan Koka");
    else if (!strcmp(itemName, "Armored Vest", true))    format(out, len, "Armor Vest");
    else if (strlen(itemName) > 13) {
        strmid(out, itemName, 0, 13, len);
    } else {
        format(out, len, "%s", itemName);
    }
    return 1;
}

static KajurItemNotif_GetRot(modelid, &Float:rx, &Float:ry, &Float:rz, &Float:zoom)
{
    switch (modelid) {
        case 1212: { rx = -14.0; ry = 0.0; rz = -32.0; zoom = 0.90; } // Money bundle (FiveM Cash style)
        case 1578, 1579, 1279: { rx = -18.0; ry = 0.0; rz = -26.0; zoom = 0.96; } // Drug packs
        case 19837, 861, 862, 19473, 859: { rx = -12.0; ry = 0.0; rz = 20.0; zoom = 1.00; } // Seeds / Weed / Coca leaf
        case 1433, 2115, 2008: { rx = -18.0; ry = 0.0; rz = -38.0; zoom = 1.15; } // Packing / Lab tables
        case 1484, 1486, 1950, 1951: { rx = -10.0; ry = 0.0; rz = 0.0; zoom = 1.00; } // Bottles & lab vials
        default: { rx = -16.0; ry = 0.0; rz = -25.0; zoom = 1.00; }
    }
    return 1;
}

static KajurItemNotif_DestroySlot(playerid, slot)
{
    for (new i = 0; i < KITEM_TD_PER_SLOT; i++) {
        if (gKItemTD[playerid][slot][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKItemTD[playerid][slot][i]);
            gKItemTD[playerid][slot][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKItemSlot[playerid][slot][kiActive] = false;
    gKItemSlot[playerid][slot][kiItem][0] = EOS;
    gKItemSlot[playerid][slot][kiModel] = 0;
    gKItemSlot[playerid][slot][kiQty] = 0;
    gKItemSlot[playerid][slot][kiDir] = 0;
    gKItemSlot[playerid][slot][kiExpireTick] = 0;
    return 1;
}

static KajurItemNotif_DestroyAll(playerid)
{
    for (new s = 0; s < KITEM_MAX_SLOTS; s++) {
        KajurItemNotif_DestroySlot(playerid, s);
    }
    return 1;
}

static KajurItemNotif_RenderSlot(playerid, slot)
{
    // Destroy existing TDs for this slot before recreating cleanly at target position
    for (new i = 0; i < KITEM_TD_PER_SLOT; i++) {
        if (gKItemTD[playerid][slot][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKItemTD[playerid][slot][i]);
            gKItemTD[playerid][slot][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }

    if (!gKItemSlot[playerid][slot][kiActive])
        return 0;

    new bool:isIn = (gKItemSlot[playerid][slot][kiDir] == 1);
    new bool:leftShift = gKItemSlot[playerid][slot][kiLeftShift];

    // 1-Column vertical coordinates:
    //   Normal:     x = 154..210 (fits cleanly between Minimap 148 & Hotbar/Speedo3 214!)
    //   Inv/Table:  x = 20..76   (far-left edge completely clear of center UI!)
    new Float:cx = leftShift ? 20.0 : 154.0;
    new Float:baseY = leftShift ? 242.0 : 358.0;
    new Float:cy = baseY - (float(slot) * (KITEM_CARD_H + 6.0));

    new accentCol = isIn ? 0x22C55EFF : 0xEF4444FF;
    new boxTint   = isIn ? 0x166534EE : 0x991B1BEE;
    new qtyCol    = isIn ? 0x22C55EFF : 0xF87171FF;

    // [0] Dark Navy Base Card
    gKItemTD[playerid][slot][0] = CreatePlayerTextDraw(playerid, cx, cy, "ld_spac:white");
    PlayerTextDrawFont(playerid, gKItemTD[playerid][slot][0], 4);
    PlayerTextDrawTextSize(playerid, gKItemTD[playerid][slot][0], KITEM_CARD_W, KITEM_CARD_H);
    PlayerTextDrawColor(playerid, gKItemTD[playerid][slot][0], 0x07120BEE);
    PlayerTextDrawSetSelectable(playerid, gKItemTD[playerid][slot][0], 0);

    // [1] Thin Top Accent Line (Green = IN, Red = OUT)
    gKItemTD[playerid][slot][1] = CreatePlayerTextDraw(playerid, cx, cy, "ld_spac:white");
    PlayerTextDrawFont(playerid, gKItemTD[playerid][slot][1], 4);
    PlayerTextDrawTextSize(playerid, gKItemTD[playerid][slot][1], KITEM_CARD_W, 1.8);
    PlayerTextDrawColor(playerid, gKItemTD[playerid][slot][1], accentCol);
    PlayerTextDrawSetSelectable(playerid, gKItemTD[playerid][slot][1], 0);

    // [2] Tinted Square 3D Model Preview Box (FiveM style! Dirty Money tinted vivid crimson red!)
    new Float:rx, Float:ry, Float:rz, Float:zoom;
    KajurItemNotif_GetRot(gKItemSlot[playerid][slot][kiModel], rx, ry, rz, zoom);
    new bool:isDirty = !strcmp(gKItemSlot[playerid][slot][kiItem], "Dirty Money", true);

    gKItemTD[playerid][slot][2] = CreatePlayerTextDraw(playerid, cx + 4.0, cy + 5.0, "_");
    PlayerTextDrawFont(playerid, gKItemTD[playerid][slot][2], 5);
    PlayerTextDrawTextSize(playerid, gKItemTD[playerid][slot][2], 48.0, 42.0);
    PlayerTextDrawColor(playerid, gKItemTD[playerid][slot][2], isDirty ? 0xFF3838FF : 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKItemTD[playerid][slot][2], boxTint);
    PlayerTextDrawSetPreviewModel(playerid, gKItemTD[playerid][slot][2], gKItemSlot[playerid][slot][kiModel]);
    PlayerTextDrawSetPreviewRot(playerid, gKItemTD[playerid][slot][2], rx, ry, rz, zoom);
    PlayerTextDrawSetSelectable(playerid, gKItemTD[playerid][slot][2], 0);

    // [3] Top-Left Micro Badge Backdrop
    gKItemTD[playerid][slot][3] = CreatePlayerTextDraw(playerid, cx + 5.5, cy + 6.5, "ld_spac:white");
    PlayerTextDrawFont(playerid, gKItemTD[playerid][slot][3], 4);
    PlayerTextDrawTextSize(playerid, gKItemTD[playerid][slot][3], 18.0, 8.2);
    PlayerTextDrawColor(playerid, gKItemTD[playerid][slot][3], 0x07120BC8);
    PlayerTextDrawSetSelectable(playerid, gKItemTD[playerid][slot][3], 0);

    // [4] Top-Left Micro Badge Text (+IN / -OUT)
    gKItemTD[playerid][slot][4] = CreatePlayerTextDraw(playerid, cx + 14.5, cy + 7.2, isIn ? "~g~+IN" : "~r~-OUT");
    PlayerTextDrawFont(playerid, gKItemTD[playerid][slot][4], 2);
    PlayerTextDrawLetterSize(playerid, gKItemTD[playerid][slot][4], 0.115, 0.56);
    PlayerTextDrawAlignment(playerid, gKItemTD[playerid][slot][4], 2);
    PlayerTextDrawColor(playerid, gKItemTD[playerid][slot][4], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKItemTD[playerid][slot][4], 0);
    PlayerTextDrawSetShadow(playerid, gKItemTD[playerid][slot][4], 0);
    PlayerTextDrawSetProportional(playerid, gKItemTD[playerid][slot][4], 1);
    PlayerTextDrawSetSelectable(playerid, gKItemTD[playerid][slot][4], 0);

    // [5] Bold White Item Name
    new shortName[20];
    KajurItemNotif_ShortName(gKItemSlot[playerid][slot][kiItem], shortName, sizeof(shortName));
    gKItemTD[playerid][slot][5] = CreatePlayerTextDraw(playerid, cx + (KITEM_CARD_W * 0.5), cy + 49.0, shortName);
    PlayerTextDrawFont(playerid, gKItemTD[playerid][slot][5], 1);
    PlayerTextDrawLetterSize(playerid, gKItemTD[playerid][slot][5], 0.150, 0.76);
    PlayerTextDrawAlignment(playerid, gKItemTD[playerid][slot][5], 2);
    PlayerTextDrawColor(playerid, gKItemTD[playerid][slot][5], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKItemTD[playerid][slot][5], 0);
    PlayerTextDrawSetShadow(playerid, gKItemTD[playerid][slot][5], 0);
    PlayerTextDrawSetProportional(playerid, gKItemTD[playerid][slot][5], 1);
    PlayerTextDrawSetSelectable(playerid, gKItemTD[playerid][slot][5], 0);

    // [6] Colored Quantity / Money Value (+$1,240 / -3x)
    new valStr[24];
    if (KajurItemNotif_IsMoneyItem(gKItemSlot[playerid][slot][kiItem])) {
        format(valStr, sizeof(valStr), "%s%s", isIn ? "+" : "-", FormatNumber(gKItemSlot[playerid][slot][kiQty]));
    } else {
        format(valStr, sizeof(valStr), "%s%dx", isIn ? "+" : "-", gKItemSlot[playerid][slot][kiQty]);
    }
    gKItemTD[playerid][slot][6] = CreatePlayerTextDraw(playerid, cx + (KITEM_CARD_W * 0.5), cy + 59.0, valStr);
    PlayerTextDrawFont(playerid, gKItemTD[playerid][slot][6], 2);
    PlayerTextDrawLetterSize(playerid, gKItemTD[playerid][slot][6], 0.180, 0.88);
    PlayerTextDrawAlignment(playerid, gKItemTD[playerid][slot][6], 2);
    PlayerTextDrawColor(playerid, gKItemTD[playerid][slot][6], qtyCol);
    PlayerTextDrawSetOutline(playerid, gKItemTD[playerid][slot][6], 0);
    PlayerTextDrawSetShadow(playerid, gKItemTD[playerid][slot][6], 0);
    PlayerTextDrawSetProportional(playerid, gKItemTD[playerid][slot][6], 1);
    PlayerTextDrawSetSelectable(playerid, gKItemTD[playerid][slot][6], 0);

    for (new i = 0; i < KITEM_TD_PER_SLOT; i++) {
        PlayerTextDrawShow(playerid, gKItemTD[playerid][slot][i]);
    }
    return 1;
}

// ========================= PUBLIC ENTRYPOINT =========================

forward KajurItemNotif_Push(playerid, const itemName[], modelid, qty, dir);
public KajurItemNotif_Push(playerid, const itemName[], modelid, qty, dir)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    // Never spam popups during Login Spawn Selector or Spectating
    if (g_KajurSpawnUIOpen[playerid] || GetPlayerState(playerid) == PLAYER_STATE_SPECTATING)
        return 0;

    if (qty <= 0 || isnull(itemName))
        return 0;

    new resolvedModel = KajurItemNotif_ResolveModel(itemName, modelid);
    new now = GetTickCount();
    new bool:leftShift = (g_KajurInvOpen[playerid] || g_KajurTableUIOpen[playerid]);

    // 1. Auto-merge if same item & same direction is already visible in column
    for (new s = 0; s < KITEM_MAX_SLOTS; s++) {
        if (gKItemSlot[playerid][s][kiActive] && gKItemSlot[playerid][s][kiDir] == dir && !strcmp(gKItemSlot[playerid][s][kiItem], itemName, true)) {
            gKItemSlot[playerid][s][kiQty] += qty;
            gKItemSlot[playerid][s][kiExpireTick] = now + KITEM_DURATION_MS;
            gKItemSlot[playerid][s][kiLeftShift] = leftShift;
            KajurItemNotif_RenderSlot(playerid, s);
            return 1;
        }
    }

    // 2. If Slot 0 is active, shift it cleanly up to Slot 1 (1-column vertical stack!)
    if (gKItemSlot[playerid][0][kiActive]) {
        gKItemSlot[playerid][1][kiActive] = true;
        format(gKItemSlot[playerid][1][kiItem], 32, "%s", gKItemSlot[playerid][0][kiItem]);
        gKItemSlot[playerid][1][kiModel] = gKItemSlot[playerid][0][kiModel];
        gKItemSlot[playerid][1][kiQty] = gKItemSlot[playerid][0][kiQty];
        gKItemSlot[playerid][1][kiDir] = gKItemSlot[playerid][0][kiDir];
        gKItemSlot[playerid][1][kiExpireTick] = gKItemSlot[playerid][0][kiExpireTick];
        gKItemSlot[playerid][1][kiLeftShift] = leftShift;
        KajurItemNotif_RenderSlot(playerid, 1);
    }

    // 3. Place newest transaction cleanly at Slot 0 (primary bottom card)
    gKItemSlot[playerid][0][kiActive] = true;
    format(gKItemSlot[playerid][0][kiItem], 32, "%s", itemName);
    gKItemSlot[playerid][0][kiModel] = resolvedModel;
    gKItemSlot[playerid][0][kiQty] = qty;
    gKItemSlot[playerid][0][kiDir] = (dir != 0) ? 1 : 0;
    gKItemSlot[playerid][0][kiExpireTick] = now + KITEM_DURATION_MS;
    gKItemSlot[playerid][0][kiLeftShift] = leftShift;
    KajurItemNotif_RenderSlot(playerid, 0);
    return 1;
}

forward KajurItemNotif_Tick();
public KajurItemNotif_Tick()
{
    new now = GetTickCount();
    foreach (new p : Player) {
        for (new s = 0; s < KITEM_MAX_SLOTS; s++) {
            if (!gKItemSlot[p][s][kiActive]) continue;

            if ((now - gKItemSlot[p][s][kiExpireTick]) >= 0) {
                KajurItemNotif_DestroySlot(p, s);
            }
        }
    }
    return 1;
}

// ========================= HOOKS & TEST COMMAND =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    if (gKItemTimer != -1) KillTimer(gKItemTimer);
    gKItemTimer = SetTimer("KajurItemNotif_Tick", 250, true);
    print("[Green Line Module] FiveM 1-Column Item Transaction Popup loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    for (new s = 0; s < KITEM_MAX_SLOTS; s++) {
        gKItemSlot[playerid][s][kiActive] = false;
        gKItemSlot[playerid][s][kiItem][0] = EOS;
        gKItemSlot[playerid][s][kiModel] = 0;
        gKItemSlot[playerid][s][kiQty] = 0;
        gKItemSlot[playerid][s][kiDir] = 0;
        gKItemSlot[playerid][s][kiExpireTick] = 0;
        for (new i = 0; i < KITEM_TD_PER_SLOT; i++) {
            gKItemTD[playerid][s][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurItemNotif_DestroyAll(playerid);
    return 1;
}

CMD:testitem(playerid, params[])
{
    if (CheckAdmin(playerid, 1))
        return PermissionError(playerid);

    new mode = 3;
    if (!isnull(params)) mode = strval(params);

    if (mode == 1) {
        KajurItemNotif_Push(playerid, "Cash", 1212, 1250, 1);
    } else if (mode == 2) {
        KajurItemNotif_Push(playerid, "Weed Pack", 1578, 3, 0);
    } else {
        KajurItemNotif_Push(playerid, "Weed Pack", 1578, 5, 0);
        KajurItemNotif_Push(playerid, "Dirty Money", 1212, 950, 1);
    }
    return 1;
}
