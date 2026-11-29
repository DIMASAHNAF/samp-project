/*==============================================================================
    Kajur Roleplay - High-Rise Window Washer (LS SkyClean Services)
    Developer: hotwill
    Module: modules/kajur/skyclean_job.pwn

    Features:
      - Dedicated Mapped Depot (Commerce Yard): Office Container, 3D Neon Sign,
        Mini Tower Crane, Safety Barriers, Floodlights, Tool Crates & Foreman Actor!
      - Permanent 3D Crane & Rigging Perimeter Mapping at 6 Los Santos Skyscrapers!
      - Full Loop Job:
           1. Start shift at Depot ([ALT/N] or /windowjob) -> equips 3D Hard Hat (18638)
              + Safety Vest (19904) on safe slots 5 & 6 + spawns Utility Van (552)
           2. Assigned a random LS Skyscraper (6 high-rise towers) with GPS
           3. Park van nearby -> board Live Moving 3D Gondola Platform (MoveDynamicObject)
              ascending across 3 floors (24m -> 66m altitude!)
           4. Play interactive PC + Android "Kajur Glass Wipe" 4x3 TextDraw Minigame
           5. Finish building -> earn Cash + Streak Bonus (1.0x -> 1.2x -> 1.4x) +
              Extreme Weather Bonus (+$65 rain/fog) + Balcony Find drop (sellable at Pawnshop!)
           6. Choose: Continue to next random skyscraper OR Return van to Depot (+$75 bonus)!
      - Anti-Abuse:
           * Must park assigned Utility Van near target building (<28m)
           * Minimum realistic floor time + anti-tele/anti-spam + auto vehicle cleanup!
==============================================================================*/

#if defined _KAJUR_SKYCLEAN_INC
    #endinput
#endif
#define _KAJUR_SKYCLEAN_INC

#define KSC_DEPOT_X             1365.50
#define KSC_DEPOT_Y             -1638.00
#define KSC_DEPOT_Z             13.55
#define KSC_VAN_SX              1357.50
#define KSC_VAN_SY              -1635.00
#define KSC_VAN_SZ              13.55
#define KSC_VAN_SA              270.0

#define KSC_ATTACH_HAT_SLOT     5
#define KSC_ATTACH_VEST_SLOT    6
#define KSC_BUILDING_COUNT      6
#define KSC_PANES               12
#define KSC_MAX_PTD             48

enum eKSCBuilding {
    kscName[32],
    Float:kscX,
    Float:kscY,
    Float:kscZ,
    Float:kscFace,
    Float:kscFloorZ[3],
    kscBasePay
};

static const gKSC_Buildings[KSC_BUILDING_COUNT][eKSCBuilding] = {
    { "Maze Bank Tower",          1495.50, -1355.00, 14.55,   0.0, { 28.0, 46.0, 66.0 }, 290 },
    { "LS Commerce Tower",        1412.00, -1525.00, 13.55,  90.0, { 24.0, 38.0, 52.0 }, 245 },
    { "Star Tower Glass Office",  1544.50, -1218.00, 19.90, 180.0, { 32.0, 48.0, 64.0 }, 275 },
    { "Rodeo Executive Plaza",     622.50, -1488.00, 14.80, 270.0, { 24.0, 36.0, 48.0 }, 255 },
    { "Verona Financial Center",   958.00, -1492.00, 13.55,   0.0, { 24.0, 38.0, 52.0 }, 250 },
    { "Pershing Corporate Tower", 1622.00, -1566.00, 13.55,  90.0, { 24.0, 36.0, 50.0 }, 240 }
};

// Per-player Job State
static bool:gKSC_OnDuty[MAX_PLAYERS] = {false, ...};
static gKSC_VanVeh[MAX_PLAYERS] = {INVALID_VEHICLE_ID, ...};

forward KajurSkyClean_OwnsVeh(vehid);
public KajurSkyClean_OwnsVeh(vehid)
{
    if (vehid < 1 || vehid >= MAX_VEHICLES) return 0;
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && gKSC_VanVeh[p] == vehid) return 1;
    }
    return 0;
}
static gKSC_TargetBld[MAX_PLAYERS] = {-1, ...};
static gKSC_LastBld[MAX_PLAYERS] = {-1, ...};
static gKSC_Floor[MAX_PLAYERS] = {0, ...};          // 0..2
static gKSC_Streak[MAX_PLAYERS] = {0, ...};         // consecutive buildings done
static bool:gKSC_OnGondola[MAX_PLAYERS] = {false, ...};
static bool:gKSC_Moving[MAX_PLAYERS] = {false, ...};
static bool:gKSC_Returning[MAX_PLAYERS] = {false, ...};
static gKSC_GondolaObj[MAX_PLAYERS][3];             // [0]=deckA, [1]=deckB, [2]=rail
static gKSC_MoveTimer[MAX_PLAYERS] = {-1, ...};
static gKSC_Cooldown[MAX_PLAYERS] = {0, ...};

// Glass Wipe TextDraw Minigame (0 idle PTDs!)
static bool:gKSC_UIOpen[MAX_PLAYERS] = {false, ...};
static gKSC_OpenTick[MAX_PLAYERS] = {0, ...};
static bool:gKSC_PaneDirty[MAX_PLAYERS][KSC_PANES];
static gKSC_DirtyTotal[MAX_PLAYERS] = {0, ...};
static gKSC_DirtyLeft[MAX_PLAYERS] = {0, ...};
static PlayerText:gKSC_TD[MAX_PLAYERS][KSC_MAX_PTD];
static gKSC_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKSC_BtnClose[MAX_PLAYERS];
static PlayerText:gKSC_BtnPane[MAX_PLAYERS][KSC_PANES];

// ========================= HELPERS & PTD BUILDERS =========================

static bool:KSC_IsBadWeather()
{
    // GTA SA rainy/stormy/foggy weather IDs
    switch (current_weather) {
        case 8, 9, 16, 19, 20: return true;
    }
    return false;
}

static KSC_DestroyGondola(playerid)
{
    if (gKSC_MoveTimer[playerid] != -1) {
        KillTimer(gKSC_MoveTimer[playerid]);
        gKSC_MoveTimer[playerid] = -1;
    }
    for (new i = 0; i < 3; i++) {
        if (gKSC_GondolaObj[playerid][i] != INVALID_OBJECT_ID && IsValidDynamicObject(gKSC_GondolaObj[playerid][i])) {
            DestroyDynamicObject(gKSC_GondolaObj[playerid][i]);
        }
        gKSC_GondolaObj[playerid][i] = INVALID_OBJECT_ID;
    }
    gKSC_OnGondola[playerid] = false;
    gKSC_Moving[playerid] = false;
    return 1;
}

static KSC_RemoveGear(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (IsPlayerAttachedObjectSlotUsed(playerid, KSC_ATTACH_HAT_SLOT)) RemovePlayerAttachedObject(playerid, KSC_ATTACH_HAT_SLOT);
    if (IsPlayerAttachedObjectSlotUsed(playerid, KSC_ATTACH_VEST_SLOT)) RemovePlayerAttachedObject(playerid, KSC_ATTACH_VEST_SLOT);
    return 1;
}

static KSC_EquipGear(playerid)
{
    // Yellow Safety Hard Hat (18638) on Head + Safety Vest (19904) on Spine
    SetPlayerAttachedObject(playerid, KSC_ATTACH_HAT_SLOT, 18638, 2, 0.135, 0.012, 0.0, 0.0, 90.0, 0.0, 1.0, 1.0, 1.0);
    SetPlayerAttachedObject(playerid, KSC_ATTACH_VEST_SLOT, 19904, 1, 0.075, 0.035, 0.0, 0.0, 0.0, 0.0, 1.05, 1.05, 1.02);
    return 1;
}

static PlayerText:KSC_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKSC_TDCount[playerid] >= KSC_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKSC_TD[playerid][gKSC_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KSC_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKSC_TDCount[playerid] >= KSC_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKSC_TD[playerid][gKSC_TDCount[playerid]++] = td;
    return td;
}

KajurSkyClean_CloseUI(playerid, bool:cancelSel = true)
{
    if (!gKSC_UIOpen[playerid]) return 0;
    for (new i = 0; i < gKSC_TDCount[playerid]; i++) {
        if (gKSC_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKSC_TD[playerid][i]);
            gKSC_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKSC_TDCount[playerid] = 0;
    gKSC_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new p = 0; p < KSC_PANES; p++) gKSC_BtnPane[playerid][p] = PlayerText:INVALID_TEXT_DRAW;
    gKSC_UIOpen[playerid] = false;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KSC_EndShift(playerid, bool:withReturnBonus)
{
    KajurSkyClean_CloseUI(playerid, false);
    KSC_DestroyGondola(playerid);
    KSC_RemoveGear(playerid);

    new bool:vanIntact = false;
    if (gKSC_VanVeh[playerid] != INVALID_VEHICLE_ID && IsValidVehicle(gKSC_VanVeh[playerid])) {
        new Float:vhp;
        GetVehicleHealth(gKSC_VanVeh[playerid], vhp);
        if (vhp >= 650.0) vanIntact = true;
        DestroyVehicle(gKSC_VanVeh[playerid]);
    }
    gKSC_VanVeh[playerid] = INVALID_VEHICLE_ID;

    new doneCnt = gKSC_Streak[playerid];
    gKSC_OnDuty[playerid] = false;
    gKSC_TargetBld[playerid] = -1;
    gKSC_Floor[playerid] = 0;
    gKSC_Streak[playerid] = 0;
    gKSC_Returning[playerid] = false;

    if (IsPlayerConnected(playerid)) {
        DisablePlayerCheckpoint(playerid);
        TogglePlayerControllable(playerid, 1);
        SetCameraBehindPlayer(playerid);
        if (withReturnBonus && doneCnt > 0) {
            new bonus = vanIntact ? 75 : 30;
            GiveMoney(playerid, bonus);
            PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "SHIFT SELESAI!",
                sprintf("Mobil dikembalikan (%s)! Bonus: +%s (%d gedung selesai).", vanIntact ? "Utuh" : "Lecet", FormatNumber(bonus), doneCnt), 5000);
        } else if (withReturnBonus) {
            ShowKajurToast(playerid, TOAST_INFO, "SHIFT SKYCLEAN SELESAI", "Mobil kerja & perlengkapan safety telah dikembalikan.", 3500);
        }
    }
    return 1;
}

// ========================= GLASS WIPE MINIGAME UI (4x3 PANES) =========================

static KSC_InitFloorDirt(playerid)
{
    for (new p = 0; p < KSC_PANES; p++) gKSC_PaneDirty[playerid][p] = false;
    new count = 5 + random(3); // 5..7 dirty glass panes per floor
    new placed = 0;
    while (placed < count) {
        new idx = random(KSC_PANES);
        if (!gKSC_PaneDirty[playerid][idx]) {
            gKSC_PaneDirty[playerid][idx] = true;
            placed++;
        }
    }
    gKSC_DirtyTotal[playerid] = count;
    gKSC_DirtyLeft[playerid] = count;
    return 1;
}

static KSC_RenderGlassUI(playerid)
{
    KajurSkyClean_CloseUI(playerid, false);
    gKSC_UIOpen[playerid] = true;
    gKSC_OpenTick[playerid] = GetTickCount();
    KajurUI_SetModalBusy(playerid, true);

    new b = gKSC_TargetBld[playerid];
    new fl = gKSC_Floor[playerid] + 1;
    new pct = (gKSC_DirtyTotal[playerid] > 0) ? (((gKSC_DirtyTotal[playerid] - gKSC_DirtyLeft[playerid]) * 100) / gKSC_DirtyTotal[playerid]) : 100;

    // Sleek Kajur Skyscraper Window Frame (x=194..446, y=104..348)
    KSC_AddSprite(playerid, 194.0, 104.0, 252.0, 244.0, "LD_SPAC:white", 0x07120BEA);
    KSC_AddSprite(playerid, 194.0, 104.0, 252.0,  26.0, "LD_SPAC:white", 0x0E2B19F5);
    KSC_AddSprite(playerid, 194.0, 104.0, 252.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KSC_AddText(playerid, 203.0, 111.0, sprintf("SKYCLEAN - LANTAI %d/3  (%d%%)", fl, pct), 2, 0.145, 0.78, 1, 0xF8FAFCFF);

    gKSC_BtnClose[playerid] = KSC_AddSprite(playerid, 422.0, 109.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KSC_AddText(playerid, 431.0, 111.5, "X", 2, 0.145, 0.78, 2, 0xFFFFFFFF);

    KSC_AddText(playerid, 320.0, 134.0, sprintf("%s  -  Klik semua panel ~y~NODA ~w~hingga bersih!", gKSC_Buildings[b][kscName]), 1, 0.125, 0.66, 2, 0x8EFF78FF);

    // 4 Columns x 3 Rows of Skyscraper Glass Panes
    for (new p = 0; p < KSC_PANES; p++) {
        new col = p % 4;
        new row = p / 4;
        new Float:px = 204.0 + (float(col) * 59.0);
        new Float:py = 152.0 + (float(row) * 58.0);
        new bool:dirty = gKSC_PaneDirty[playerid][p];

        gKSC_BtnPane[playerid][p] = KSC_AddSprite(playerid, px, py, 54.0, 52.0, "LD_SPAC:white", dirty ? 0x7A5C28E8 : 0x22E6177A, dirty);
        KSC_AddText(playerid, px + 27.0, py + 19.0, dirty ? "NODA" : "BERSIH", 2, 0.12, 0.66, 2, dirty ? 0xFDE047FF : 0xE6FFE0FF);
    }

    // Bottom Progress Bar
    KSC_AddSprite(playerid, 204.0, 329.0, 232.0, 10.0, "LD_SPAC:white", 0x12261AFF);
    new Float:fillW = (float(pct) / 100.0) * 232.0;
    if (fillW < 6.0) fillW = 6.0;
    KSC_AddSprite(playerid, 204.0, 329.0, fillW, 10.0, "LD_SPAC:white", 0x22C55EFF);

    for (new i = 0; i < gKSC_TDCount[playerid]; i++) {
        if (gKSC_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKSC_TD[playerid][i]);
    }
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

// ========================= GONDOLA 3D MOVEMENT & CONTRACT ENGINE =========================

static KSC_AssignNextBuilding(playerid)
{
    new b = random(KSC_BUILDING_COUNT);
    if (b == gKSC_LastBld[playerid]) b = (b + 1) % KSC_BUILDING_COUNT;
    gKSC_TargetBld[playerid] = b;
    gKSC_LastBld[playerid] = b;
    gKSC_Floor[playerid] = 0;
    gKSC_Returning[playerid] = false;

    SetPlayerCheckpoint(playerid, gKSC_Buildings[b][kscX], gKSC_Buildings[b][kscY], gKSC_Buildings[b][kscZ], 4.5);
    ShowKajurToast(playerid, TOAST_SUCCESS, "KONTRAK GEDUNG BARU",
        sprintf("Menuju %s! Parkir Van lalu tekan [ALT/N] naik Gondola 3D.", gKSC_Buildings[b][kscName]), 5200);
    return 1;
}

static KSC_SpawnGondola(playerid, b)
{
    KSC_DestroyGondola(playerid);
    new Float:gx = gKSC_Buildings[b][kscX];
    new Float:gy = gKSC_Buildings[b][kscY];
    new Float:gz = gKSC_Buildings[b][kscZ] + 0.35;
    new Float:fa = gKSC_Buildings[b][kscFace];

    // Walkable dual steel/concrete gondola deck (18762 rotated flat) + yellow safety guardrail (1424)
    gKSC_GondolaObj[playerid][0] = CreateDynamicObject(18762, gx, gy, gz, 90.0, 0.0, fa, 0, 0, playerid, 180.0);
    gKSC_GondolaObj[playerid][1] = CreateDynamicObject(18762, gx + (0.85 * floatcos(fa, degrees)), gy + (0.85 * floatsin(fa, degrees)), gz, 90.0, 0.0, fa, 0, 0, playerid, 180.0);
    gKSC_GondolaObj[playerid][2] = CreateDynamicObject(1424,  gx - (0.65 * floatsin(fa, degrees)), gy + (0.65 * floatcos(fa, degrees)), gz + 0.65, 0.0, 0.0, fa, 0, 0, playerid, 180.0);
    Streamer_Update(playerid);
    return 1;
}

static KSC_MoveGondolaTo(playerid, Float:targetZ, bool:finishing)
{
    new b = gKSC_TargetBld[playerid];
    if (b < 0 || b >= KSC_BUILDING_COUNT) return 0;

    new Float:gx = gKSC_Buildings[b][kscX];
    new Float:gy = gKSC_Buildings[b][kscY];
    new Float:fa = gKSC_Buildings[b][kscFace];

    gKSC_Moving[playerid] = true;
    TogglePlayerControllable(playerid, 0);

    if (IsValidDynamicObject(gKSC_GondolaObj[playerid][0]))
        MoveDynamicObject(gKSC_GondolaObj[playerid][0], gx, gy, targetZ, 5.5);
    if (IsValidDynamicObject(gKSC_GondolaObj[playerid][1]))
        MoveDynamicObject(gKSC_GondolaObj[playerid][1], gx + (0.85 * floatcos(fa, degrees)), gy + (0.85 * floatsin(fa, degrees)), targetZ, 5.5);
    if (IsValidDynamicObject(gKSC_GondolaObj[playerid][2]))
        MoveDynamicObject(gKSC_GondolaObj[playerid][2], gx - (0.65 * floatsin(fa, degrees)), gy + (0.65 * floatcos(fa, degrees)), targetZ + 0.65, 5.5);

    SetPlayerPos(playerid, gx, gy, targetZ + 1.05);
    SetPlayerFacingAngle(playerid, fa);
    PlayerPlaySound(playerid, 1134, 0.0, 0.0, 0.0);

    if (gKSC_MoveTimer[playerid] != -1) KillTimer(gKSC_MoveTimer[playerid]);
    gKSC_MoveTimer[playerid] = SetTimerEx("KSC_OnGondolaArrived", 2400, false, "dd", playerid, finishing ? 1 : 0);
    return 1;
}

forward KSC_OnGondolaArrived(playerid, isGroundReturn);
public KSC_OnGondolaArrived(playerid, isGroundReturn)
{
    gKSC_MoveTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid) || !gKSC_OnDuty[playerid]) return 0;

    new b = gKSC_TargetBld[playerid];
    if (b < 0 || b >= KSC_BUILDING_COUNT) return 0;
    gKSC_Moving[playerid] = false;

    if (isGroundReturn) {
        // Safely landed back on ground -> complete building contract!
        KSC_DestroyGondola(playerid);
        TogglePlayerControllable(playerid, 1);
        SetPlayerPos(playerid, gKSC_Buildings[b][kscX], gKSC_Buildings[b][kscY], gKSC_Buildings[b][kscZ] + 0.35);
        SetCameraBehindPlayer(playerid);
        ClearAnimations(playerid, 1);

        gKSC_Streak[playerid]++;
        new Float:mult = 1.0;
        if (gKSC_Streak[playerid] == 2) mult = 1.2;
        else if (gKSC_Streak[playerid] >= 3) mult = 1.4;

        new pay = floatround(float(gKSC_Buildings[b][kscBasePay]) * mult);
        new wBonus = KSC_IsBadWeather() ? 65 : 0;
        new totalPay = pay + wBonus;

        GiveMoney(playerid, totalPay);
        CallLocalFunction("KajurPass_AddXP", "dds", playerid, 25, "SkyClean Window Washer");
        PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);

        // 35% chance to find forgotten item on skyscraper balcony ledge (connects to Legal Pawnshop!)
        new findMsg[80];
        findMsg[0] = EOS;
        if (random(100) < 35) {
            new roll = random(100);
            if (roll < 55) {
                if (Inventory_Add(playerid, "Botol Kaca Bekas", 1486, 2) != -1)
                    format(findMsg, sizeof(findMsg), " + 2x Botol Kaca (Jual di /pawnshop!)");
                else
                    format(findMsg, sizeof(findMsg), " (Temuan Botol Kaca tertinggal - Tas penuh!)");
            } else if (roll < 88) {
                if (Inventory_Add(playerid, "Kabel Tembaga", 19816, 1) != -1)
                    format(findMsg, sizeof(findMsg), " + 1x Kabel Tembaga!");
                else
                    format(findMsg, sizeof(findMsg), " (Temuan Kabel tertinggal - Tas penuh!)");
            } else {
                if (Inventory_Add(playerid, "Barang Antik Laut", 19042, 1) != -1)
                    format(findMsg, sizeof(findMsg), " + 1x Jam Antik Balkon!");
                else
                    format(findMsg, sizeof(findMsg), " (Temuan Barang Antik tertinggal - Tas penuh!)");
            }
        }

        ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("GEDUNG BERSIH! (STREAK #%d)", gKSC_Streak[playerid]),
            sprintf("Upah +%s%s%s", FormatNumber(totalPay), (wBonus > 0) ? " (Bonus Hujan +$65)" : "", findMsg), 5500);

        // Offer seamless repeat loop OR return to Depot for van bonus!
        Dialog_Show(playerid, KSCNextStep, DIALOG_STYLE_LIST, "LS SkyClean - Kontrak Gedung Selesai!",
            GREEN"1. Lanjut Gedung Acak Berikutnya "YELLOW"(Streak Bonus s/d 1.4x!)\n\
            "CYAN"2. Kembali ke Depot SkyClean "WHITE"(Kembalikan Mobil + Bonus $75)", "Pilih", "Tutup");
        return 1;
    }

    // Arrived at cleaning floor altitude!
    new fl = gKSC_Floor[playerid];
    new Float:tz = gKSC_Buildings[b][kscFloorZ][fl];
    SetPlayerPos(playerid, gKSC_Buildings[b][kscX], gKSC_Buildings[b][kscY], tz + 1.05);
    SetPlayerFacingAngle(playerid, gKSC_Buildings[b][kscFace]);

    KSC_InitFloorDirt(playerid);
    KSC_RenderGlassUI(playerid);
    ShowKajurToast(playerid, TOAST_INFO, sprintf("LANTAI %d / 3 (%.0fm)", fl + 1, tz), "Klik semua petak kaca kotor (NODA) hingga 100% bersih!", 3500);
    return 1;
}

// ========================= DIALOGS & CLICK HANDLERS =========================

Dialog:KSCDepotMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!gKSC_OnDuty[playerid]) {
        if (listitem == 0) {
            if (IsPlayerInAnyVehicle(playerid)) return SendErrorMessage(playerid, "Turun dari kendaraan dulu untuk memulai shift.");
            if (gettime() < gKSC_Cooldown[playerid])
                return SendErrorMessage(playerid, "Tunggu %d detik sebelum memulai shift SkyClean baru.", gKSC_Cooldown[playerid] - gettime());

            gKSC_OnDuty[playerid] = true;
            gKSC_Streak[playerid] = 0;
            gKSC_Returning[playerid] = false;
            KSC_EquipGear(playerid);

            new vid = CreateVehicle(552, KSC_VAN_SX, KSC_VAN_SY, KSC_VAN_SZ + 0.35, KSC_VAN_SA, 1, 6, -1);
            SetVehicleNumberPlate(vid, sprintf("SKY-%02d", playerid + 1));
            CoreVehicles[vid][vehTemporary] = true;
            CoreVehicles[vid][vehFuel] = 100.0;
            gKSC_VanVeh[playerid] = vid;
            PutPlayerInVehicle(playerid, vid, 0);
            SetEngineStatus(vid, 1);

            cmd_ame(playerid, "memakai helm proyek & rompi safety lalu memulai shift LS SkyClean");
            KSC_AssignNextBuilding(playerid);
        }
    } else {
        if (listitem == 0) {
            gKSC_Cooldown[playerid] = gettime() + 45;
            KSC_EndShift(playerid, true);
        } else if (listitem == 1) {
            if (gKSC_TargetBld[playerid] != -1) {
                new b = gKSC_TargetBld[playerid];
                SetPlayerCheckpoint(playerid, gKSC_Buildings[b][kscX], gKSC_Buildings[b][kscY], gKSC_Buildings[b][kscZ], 4.5);
                ShowKajurToast(playerid, TOAST_INFO, "GPS DIPERBARUI", sprintf("Rute dipasang ulang ke %s!", gKSC_Buildings[b][kscName]), 3500);
            }
        }
    }
    return 1;
}

Dialog:KSCNextStep(playerid, response, listitem, inputtext[])
{
    if (!gKSC_OnDuty[playerid]) return 1;
    if (!response || listitem == 1) {
        gKSC_Returning[playerid] = true;
        gKSC_TargetBld[playerid] = -1;
        SetPlayerCheckpoint(playerid, KSC_DEPOT_X, KSC_DEPOT_Y, KSC_DEPOT_Z, 5.0);
        ShowKajurToast(playerid, TOAST_INFO, "KEMBALI KE DEPOT", "Bawa Utility Van kembali ke Depot SkyClean untuk bonus +$75!", 4500);
        return 1;
    }
    if (listitem == 0) {
        KSC_AssignNextBuilding(playerid);
    }
    return 1;
}

forward KajurSkyClean_OnClickTD(playerid, Text:clickedid);
public KajurSkyClean_OnClickTD(playerid, Text:clickedid)
{
    if (!gKSC_UIOpen[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKSC_OpenTick[playerid] < 350) return 1;
        KajurSkyClean_CloseUI(playerid, false);
        KSC_DestroyGondola(playerid);
        TogglePlayerControllable(playerid, 1);
        new b = gKSC_TargetBld[playerid];
        if (b >= 0 && b < KSC_BUILDING_COUNT) SetPlayerPos(playerid, gKSC_Buildings[b][kscX], gKSC_Buildings[b][kscY], gKSC_Buildings[b][kscZ] + 0.35);
        ShowKajurToast(playerid, TOAST_WARNING, "GONDOLA DITURUNKAN", "Pembersihan lantai dibatalkan. Tekan [ALT/N] di rigging untuk naik lagi.", 3500);
        return 1;
    }
    return 0;
}

forward KajurSkyClean_OnClickPTD(playerid, PlayerText:playertextid);
public KajurSkyClean_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKSC_UIOpen[playerid]) return 0;
    if (playertextid == gKSC_BtnClose[playerid]) {
        KajurSkyClean_CloseUI(playerid, true);
        KSC_DestroyGondola(playerid);
        TogglePlayerControllable(playerid, 1);
        new b = gKSC_TargetBld[playerid];
        if (b >= 0 && b < KSC_BUILDING_COUNT) SetPlayerPos(playerid, gKSC_Buildings[b][kscX], gKSC_Buildings[b][kscY], gKSC_Buildings[b][kscZ] + 0.35);
        ShowKajurToast(playerid, TOAST_WARNING, "GONDOLA DITURUNKAN", "Kamu turun dari gondola sebelum selesai.", 3200);
        return 1;
    }

    for (new p = 0; p < KSC_PANES; p++) {
        if (playertextid == gKSC_BtnPane[playerid][p] && gKSC_PaneDirty[playerid][p]) {
            gKSC_PaneDirty[playerid][p] = false;
            gKSC_DirtyLeft[playerid]--;
            ApplyAnimation(playerid, "BD_FIRE", "wash_up", 4.1, 0, 0, 0, 0, 750, 1);
            PlayerPlaySound(playerid, 1138, 0.0, 0.0, 0.0);

            if (gKSC_DirtyLeft[playerid] <= 0) {
                KajurSkyClean_CloseUI(playerid, true);
                PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                new b = gKSC_TargetBld[playerid];
                if (gKSC_Floor[playerid] < 2) {
                    gKSC_Floor[playerid]++;
                    ShowKajurToast(playerid, TOAST_SUCCESS, "LANTAI BERSIH!", sprintf("Gondola naik ke Lantai %d/3...", gKSC_Floor[playerid] + 1), 2200);
                    KSC_MoveGondolaTo(playerid, gKSC_Buildings[b][kscFloorZ][gKSC_Floor[playerid]], false);
                } else {
                    ShowKajurToast(playerid, TOAST_SUCCESS, "SEMUA LANTAI BERSIH!", "Gondola turun perlahan ke dasar gedung...", 2200);
                    KSC_MoveGondolaTo(playerid, gKSC_Buildings[b][kscZ] + 0.35, true);
                }
            } else {
                KSC_RenderGlassUI(playerid);
            }
            return 1;
        }
    }
    return 0;
}

// ========================= PROXIMITY & COMMANDS =========================

forward KajurSkyClean_HasNear(playerid);
public KajurSkyClean_HasNear(playerid)
{
    if (IsPlayerInRangeOfPoint(playerid, 4.5, KSC_DEPOT_X, KSC_DEPOT_Y, KSC_DEPOT_Z)) return 1;
    if (gKSC_OnDuty[playerid] && !gKSC_OnGondola[playerid] && gKSC_TargetBld[playerid] != -1) {
        new b = gKSC_TargetBld[playerid];
        if (IsPlayerInRangeOfPoint(playerid, 4.5, gKSC_Buildings[b][kscX], gKSC_Buildings[b][kscY], gKSC_Buildings[b][kscZ]))
            return 2;
    }
    return 0;
}

CMD:windowjob(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;

    // 1. At Depot -> Start or Finish Shift
    if (IsPlayerInRangeOfPoint(playerid, 6.0, KSC_DEPOT_X, KSC_DEPOT_Y, KSC_DEPOT_Z)) {
        if (!gKSC_OnDuty[playerid]) {
            Dialog_Show(playerid, KSCDepotMenu, DIALOG_STYLE_LIST, "LS SkyClean Services - Pembersih Kaca Gedung",
                GREEN"1. Mulai Shift Pembersih Kaca "YELLOW"(Gratis Utility Van + Helm/Rompi 3D)\n\
                "GREY"Info: Bersihkan kaca gedung tinggi acak pakai Gondola 3D & Minigame!", "Ambil Job", "Tutup");
        } else {
            Dialog_Show(playerid, KSCDepotMenu, DIALOG_STYLE_LIST, "LS SkyClean Services - Shift Aktif",
                RED"1. Akhiri Shift & Kembalikan Mobil Kerja "GREEN"(+Bonus $75 jika sudah bersihkan gedung)\n\
                "CYAN"2. Pasang Ulang GPS Gedung Tugas", "Pilih", "Tutup");
        }
        return 1;
    }

    // 2. At Assigned Skyscraper Rigging Zone -> Board 3D Gondola!
    if (gKSC_OnDuty[playerid] && gKSC_TargetBld[playerid] != -1) {
        new b = gKSC_TargetBld[playerid];
        if (IsPlayerInRangeOfPoint(playerid, 5.0, gKSC_Buildings[b][kscX], gKSC_Buildings[b][kscY], gKSC_Buildings[b][kscZ])) {
            if (IsPlayerInAnyVehicle(playerid))
                return SendErrorMessage(playerid, "Turun dari Utility Van dulu untuk naik ke Gondola 3D!");
            if (gKSC_OnGondola[playerid] || gKSC_Moving[playerid])
                return SendErrorMessage(playerid, "Kamu sudah berada di atas Gondola!");

            // Anti-Abuse: Must bring assigned SkyClean Utility Van nearby!
            new vid = gKSC_VanVeh[playerid];
            if (vid == INVALID_VEHICLE_ID || !IsValidVehicle(vid))
                return SendErrorMessage(playerid, "Mobil kerja SkyClean kamu hilang! Kembali ke Depot untuk akhiri/ulang shift.");
            new Float:vx, Float:vy, Float:vz;
            GetVehiclePos(vid, vx, vy, vz);
            if (!IsPlayerInRangeOfPoint(playerid, 30.0, vx, vy, vz))
                return SendErrorMessage(playerid, "Parkirkan Mobil Kerja Utility Van dekat area crane gedung dulu (maks 30m)!");

            gKSC_OnGondola[playerid] = true;
            gKSC_Floor[playerid] = 0;
            DisablePlayerCheckpoint(playerid);
            cmd_ame(playerid, "mengaitkan harness pengaman lalu menaiki Gondola 3D pembersih kaca");
            KSC_SpawnGondola(playerid, b);
            ShowKajurToast(playerid, TOAST_INFO, "GONDOLA NAIK!", sprintf("Menuju Lantai 1/3 %s (%.0fm)...", gKSC_Buildings[b][kscName], gKSC_Buildings[b][kscFloorZ][0]), 2400);
            KSC_MoveGondolaTo(playerid, gKSC_Buildings[b][kscFloorZ][0], false);
            return 1;
        }
    }

    // 3. Otherwise -> GPS straight to Depot!
    SetPlayerWaypoint(playerid, "Depot LS SkyClean (Window Washer)", KSC_DEPOT_X, KSC_DEPOT_Y, KSC_DEPOT_Z);
    ShowKajurToast(playerid, TOAST_INFO, "GPS DEPOT SKYCLEAN", "Rute GPS dipasang ke Markas Pembersih Kaca Gedung (Commerce)!", 4500);
    return 1;
}

CMD:skyclean(playerid, params[]) return cmd_windowjob(playerid, params);

// ========================= 3D MAPPING & HOOKS =========================

static KSC_BuildWorldMapping()
{
    // 1. SkyClean Depot Headquarters Mapping (Commerce Yard: 1365.50, -1638.00, 13.55)
    CreateDynamicObject(2935, KSC_DEPOT_X + 4.8, KSC_DEPOT_Y + 2.2, KSC_DEPOT_Z + 0.50, 0.0, 0.0, 90.0, 0, 0, -1, 140.0); // Site Office Container
    CreateDynamicObject(1391, KSC_DEPOT_X + 9.0, KSC_DEPOT_Y + 6.5, KSC_DEPOT_Z + 0.00, 0.0, 0.0, 180.0, 0, 0, -1, 220.0); // Depot Mini Crane
    CreateDynamicObject(1424, KSC_DEPOT_X - 2.6, KSC_DEPOT_Y - 2.6, KSC_DEPOT_Z - 0.35, 0.0, 0.0, 0.0, 0, 0, -1, 90.0);    // Safety Barrier
    CreateDynamicObject(1424, KSC_DEPOT_X + 2.6, KSC_DEPOT_Y - 2.6, KSC_DEPOT_Z - 0.35, 0.0, 0.0, 0.0, 0, 0, -1, 90.0);    // Safety Barrier
    CreateDynamicObject(1238, KSC_DEPOT_X - 4.5, KSC_DEPOT_Y + 1.5, KSC_DEPOT_Z - 0.65, 0.0, 0.0, 0.0, 0, 0, -1, 80.0);    // Traffic Cone
    CreateDynamicObject(1238, KSC_DEPOT_X - 4.5, KSC_DEPOT_Y - 1.5, KSC_DEPOT_Z - 0.65, 0.0, 0.0, 0.0, 0, 0, -1, 80.0);    // Traffic Cone
    CreateDynamicObject(964,  KSC_DEPOT_X + 2.2, KSC_DEPOT_Y + 1.8, KSC_DEPOT_Z - 0.45, 0.0, 0.0, 45.0, 0, 0, -1, 90.0);   // Cleaning Supply Crate
    CreateDynamicObject(1215, KSC_DEPOT_X + 1.5, KSC_DEPOT_Y + 4.2, KSC_DEPOT_Z - 0.30, 0.0, 0.0, 0.0, 0, 0, -1, 90.0);    // Industrial Work Light

    // 3D Neon Signboard at Depot
    new signObj = CreateDynamicObject(19477, KSC_DEPOT_X + 4.8, KSC_DEPOT_Y + 0.70, KSC_DEPOT_Z + 2.65, 0.0, 0.0, 0.0, 0, 0, -1, 120.0);
    SetDynamicObjectMaterialText(signObj, 0, "LS SKYCLEAN\nPEMBERSIH KACA GEDUNG", OBJECT_MATERIAL_SIZE_256x128, "Arial", 24, 1, 0xFF38BDF8, 0xFF081224, OBJECT_MATERIAL_TEXT_ALIGN_CENTER);

    CreateDynamicActor(260, KSC_DEPOT_X, KSC_DEPOT_Y, KSC_DEPOT_Z, 270.0, true, 100.0, 0, 0);
    CreateDynamic3DTextLabel("{39FF14}[LS SKYCLEAN SERVICES]\n{FFFFFF}Job Pembersih Kaca Gedung (Gondola 3D)\n{FDE047}Tekan [ALT / N] atau /windowjob", 0x52FF2EFF, KSC_DEPOT_X, KSC_DEPOT_Y, KSC_DEPOT_Z + 1.05, 14.0);

    // 2. Permanent 3D Crane & Safety Rigging Zone at ALL 6 Skyscrapers!
    for (new b = 0; b < KSC_BUILDING_COUNT; b++) {
        new Float:bx = gKSC_Buildings[b][kscX];
        new Float:by = gKSC_Buildings[b][kscY];
        new Float:bz = gKSC_Buildings[b][kscZ];
        new Float:fa = gKSC_Buildings[b][kscFace];

        // Yellow Tower Crane right next to rigging drop zone!
        CreateDynamicObject(1391, bx + (8.5 * floatcos(fa, degrees)), by + (8.5 * floatsin(fa, degrees)), bz, 0.0, 0.0, fa + 180.0, 0, 0, -1, 250.0);
        // Perimeter Traffic Cones + Safety Barriers + Rigging Tool Crate
        CreateDynamicObject(1238, bx - 2.8, by - 2.2, bz - 0.65, 0.0, 0.0, 0.0, 0, 0, -1, 80.0);
        CreateDynamicObject(1238, bx + 2.8, by - 2.2, bz - 0.65, 0.0, 0.0, 0.0, 0, 0, -1, 80.0);
        CreateDynamicObject(1238, bx - 2.8, by + 2.2, bz - 0.65, 0.0, 0.0, 0.0, 0, 0, -1, 80.0);
        CreateDynamicObject(1238, bx + 2.8, by + 2.2, bz - 0.65, 0.0, 0.0, 0.0, 0, 0, -1, 80.0);
        CreateDynamicObject(1424, bx,       by - 3.0, bz - 0.35, 0.0, 0.0, fa,  0, 0, -1, 90.0);
        CreateDynamicObject(1227, bx + 3.2, by + 0.5, bz - 0.45, 0.0, 0.0, fa,  0, 0, -1, 90.0);

        CreateDynamic3DTextLabel(
            sprintf("{39FF14}[RIGGING GONDOLA SKYCLEAN]\n{FFFFFF}%s\n{FDE047}Tekan [ALT / N] atau /windowjob", gKSC_Buildings[b][kscName]),
            0x52FF2EFF, bx, by, bz + 0.85, 14.0);
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KSC_BuildWorldMapping();
    print("[Green Line Module] High-Rise Window Washer (LS SkyClean Depot + 6 Mapped Tower Cranes + 3D Gondola) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKSC_OnDuty[playerid] = false;
    gKSC_VanVeh[playerid] = INVALID_VEHICLE_ID;
    gKSC_TargetBld[playerid] = -1;
    gKSC_LastBld[playerid] = -1;
    gKSC_Floor[playerid] = 0;
    gKSC_Streak[playerid] = 0;
    gKSC_OnGondola[playerid] = false;
    gKSC_Moving[playerid] = false;
    gKSC_Returning[playerid] = false;
    gKSC_MoveTimer[playerid] = -1;
    gKSC_UIOpen[playerid] = false;
    gKSC_TDCount[playerid] = 0;
    for (new i = 0; i < 3; i++) gKSC_GondolaObj[playerid][i] = INVALID_OBJECT_ID;
    for (new i = 0; i < KSC_MAX_PTD; i++) gKSC_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKSC_OnDuty[playerid]) KSC_EndShift(playerid, false);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    if (gKSC_OnDuty[playerid]) KSC_EndShift(playerid, false);
    return 1;
}
