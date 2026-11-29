/*==============================================================================
    Kajur Roleplay - 7 New Citizen Sidejobs Hub & Dynamic Uranium Mining
    (Adapted & modernized from HAPPY V2 ACNL -> Kajur Midnight-Navy & Sky-Blue UI)
    Developer: hotwill
    Module: modules/kajur/nature_jobs.pwn

    Features:
      - #10 Koleksi 7 Sidejob Santai Baru (/sidejob):
           * Unified Minimalist Kajur Sidejob Hub TextDraw (Tailor, Electrician,
             Chicken Factory, Milker, Mowing Job, Oilman, Recycle Job)
           * 3 real checkpoints per job + [ALT/N] work bar + City Pass XP + 5m CD!
      - #11 Dynamic Uranium Mining (/uranium, /prosesuranium, /jualuranium):
           * 6 Radioactive Uranium Nodes in Bone County Quarry (radiation hazard
             + high-value illegal material for Black Market / Gang HQ!)
==============================================================================*/

#if defined _KAJUR_NATUREJOBS_INC
    #endinput
#endif
#define _KAJUR_NATUREJOBS_INC

#define KNJ_MAX_URANIUM     6
#define KNJ_MAX_PTD         48

// --- #11 DYNAMIC URANIUM NODES (Bone County Quarry) ---
static const Float:gKUran_Spawns[KNJ_MAX_URANIUM][3] = {
    { 595.40, 868.20, -42.96 },
    { 612.80, 882.50, -42.96 },
    { 626.10, 862.30, -42.96 },
    { 604.20, 850.90, -42.96 },
    { 584.90, 878.40, -42.96 },
    { 618.50, 894.10, -42.96 }
};
static gKUran_Obj[KNJ_MAX_URANIUM] = {INVALID_OBJECT_ID, ...};
static Text3D:gKUran_Lbl[KNJ_MAX_URANIUM] = {Text3D:INVALID_3DTEXT_ID, ...};
static gKUran_ReadyAt[KNJ_MAX_URANIUM] = {0, ...};
static gKUran_MineIdx[MAX_PLAYERS] = {-1, ...};

// --- #10 7 NEW CITIZEN SIDEJOBS ---
#define KSJ_COUNT           7
static const gKSJ_Names[KSJ_COUNT][24] = {
    "Tailor (Penjahit)",
    "Electrician (Listrik)",
    "Chicken Factory",
    "Milker (Perah Susu)",
    "Mowing Job (Rumput)",
    "Oilman (Kilang Minyak)",
    "Recycle (Daur Ulang)"
};
static const gKSJ_Pay[KSJ_COUNT] = { 160, 190, 175, 165, 155, 210, 160 };
static const Float:gKSJ_Pts[KSJ_COUNT][3][3] = {
    // 0: Tailor (Ganton / East LS Workshop)
    { {2102.50,-1806.20,13.55}, {2114.20,-1812.80,13.55}, {2098.40,-1820.10,13.55} },
    // 1: Electrician (Pershing / Commerce Utility Boxes)
    { {1462.30,-1728.50,13.55}, {1520.80,-1672.40,13.55}, {1418.60,-1648.90,13.55} },
    // 2: Chicken Factory (Willowfield Industrial)
    { {2420.10,-2098.40,13.55}, {2438.60,-2104.20,13.55}, {2412.80,-2116.50,13.55} },
    // 3: Milker (Blueberry Acres Farm)
    { { -35.20,   58.40, 3.12}, { -22.80,   72.10, 3.12}, { -48.50,   64.90, 3.12} },
    // 4: Mowing Job (Glen Park Lawn)
    { {1956.40,-1192.20,20.02}, {1985.20,-1210.80,20.02}, {1932.60,-1224.50,20.02} },
    // 5: Oilman (Ocean Docks Oil Pumps)
    { {2742.50,-2452.10,13.65}, {2768.30,-2420.80,13.65}, {2728.90,-2392.40,13.65} },
    // 6: Recycle Job (LS Recycling Yard)
    { {2192.40,-1982.50,13.55}, {2210.80,-1995.20,13.55}, {2180.60,-2008.40,13.55} }
};

static gKSJ_ActiveJob[MAX_PLAYERS] = {-1, ...};
static gKSJ_Stage[MAX_PLAYERS] = {0, ...};
static bool:gKSJ_Working[MAX_PLAYERS] = {false, ...};
static gKSJ_Cooldown[MAX_PLAYERS] = {0, ...};

// Lazy Minimalist Kajur Sidejob Hub TextDraw (0 idle PTDs!)
static bool:gKNJ_UIOpen[MAX_PLAYERS] = {false, ...};
static gKNJ_OpenTick[MAX_PLAYERS] = {0, ...};
static PlayerText:gKNJ_TD[MAX_PLAYERS][KNJ_MAX_PTD];
static gKNJ_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKNJ_BtnClose[MAX_PLAYERS];
static PlayerText:gKNJ_BtnJob[MAX_PLAYERS][KSJ_COUNT];

static gKNJ_Timer = -1;

// ========================= HELPERS & PTD BUILDERS =========================

static PlayerText:KNJ_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKNJ_TDCount[playerid] >= KNJ_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKNJ_TD[playerid][gKNJ_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KNJ_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKNJ_TDCount[playerid] >= KNJ_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKNJ_TD[playerid][gKNJ_TDCount[playerid]++] = td;
    return td;
}

KajurNatureJobs_CloseUI(playerid, bool:cancelSel = true)
{
    if (!gKNJ_UIOpen[playerid]) return 0;
    for (new i = 0; i < gKNJ_TDCount[playerid]; i++) {
        if (gKNJ_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKNJ_TD[playerid][i]);
            gKNJ_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKNJ_TDCount[playerid] = 0;
    gKNJ_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new j = 0; j < KSJ_COUNT; j++) gKNJ_BtnJob[playerid][j] = PlayerText:INVALID_TEXT_DRAW;
    gKNJ_UIOpen[playerid] = false;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KNJ_RenderSidejobHub(playerid)
{
    KajurNatureJobs_CloseUI(playerid, false);
    gKNJ_UIOpen[playerid] = true;
    KajurUI_SetModalBusy(playerid, true);
    gKNJ_OpenTick[playerid] = GetTickCount();

    KNJ_AddSprite(playerid, 146.0, 102.0, 348.0, 272.0, "LD_SPAC:white", 0x07120BEA);
    KNJ_AddSprite(playerid, 146.0, 102.0, 348.0,  26.0, "LD_SPAC:white", 0x0E2B19F5);
    KNJ_AddSprite(playerid, 146.0, 102.0, 348.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KNJ_AddText(playerid, 156.0, 109.0, "GL SIDEJOB HUB - 7 KERJA SANTAI BARU", 2, 0.15, 0.82, 1, 0xF8FAFCFF);

    gKNJ_BtnClose[playerid] = KNJ_AddSprite(playerid, 470.0, 107.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KNJ_AddText(playerid, 479.0, 109.5, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    for (new j = 0; j < KSJ_COUNT; j++) {
        new Float:jy = 135.0 + (float(j) * 31.0);
        new bool:act = (gKSJ_ActiveJob[playerid] == j);
        gKNJ_BtnJob[playerid][j] = KNJ_AddSprite(playerid, 156.0, jy, 328.0, 27.0, "LD_SPAC:white", act ? 0x0E2B19EE : 0x0E2B19DD, true);
        KNJ_AddSprite(playerid, 156.0, jy, 3.0, 27.0, "LD_SPAC:white", act ? 0x22C55EFF : 0x52FF2EFF);
        KNJ_AddText(playerid, 165.0, jy + 7.0, sprintf("%d. %s  (3 Tugas)", j + 1, gKSJ_Names[j]), 2, 0.13, 0.70, 1, 0xF8FAFCFF);
        KNJ_AddText(playerid, 476.0, jy + 7.0, act ? "~g~SEDANG AKTIF" : sprintf("~g~+%s ~g~~h~[MULAI]", FormatNumber(gKSJ_Pay[j])), 2, 0.125, 0.68, 3, 0x8EFF78FF);
    }

    KNJ_AddText(playerid, 320.0, 355.0, "Pilih kerja di atas -> Ikuti GPS -> Tekan [ALT/N] di setiap titik (+25 Pass XP)!", 1, 0.125, 0.65, 2, 0x8EFF78FF);
    for (new i = 0; i < gKNJ_TDCount[playerid]; i++) PlayerTextDrawShow(playerid, gKNJ_TD[playerid][i]);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

// ========================= PROXIMITY DETECTORS FOR SMART SHORTCUTS =========================

static KNJ_FindNearUranium(playerid)
{
    new now = gettime();
    for (new i = 0; i < KNJ_MAX_URANIUM; i++) {
        if (now >= gKUran_ReadyAt[i] && IsPlayerInRangeOfPoint(playerid, 3.2, gKUran_Spawns[i][0], gKUran_Spawns[i][1], gKUran_Spawns[i][2]))
            return i;
    }
    return -1;
}

forward KajurNature_HasNear(playerid);
public KajurNature_HasNear(playerid)
{
    if (gKSJ_ActiveJob[playerid] != -1 && !gKSJ_Working[playerid]) {
        new j = gKSJ_ActiveJob[playerid], st = gKSJ_Stage[playerid];
        if (IsPlayerInRangeOfPoint(playerid, 4.0, gKSJ_Pts[j][st][0], gKSJ_Pts[j][st][1], gKSJ_Pts[j][st][2]))
            return 1; // Sidejob task point!
    }
    if (KNJ_FindNearUranium(playerid) != -1) return 3; // Radioactive uranium node!
    return 0;
}

// ========================= PROGRESS BAR FINISH CALLBACKS =========================

forward KNJ_FinishSidejobStep(playerid);
public KNJ_FinishSidejobStep(playerid)
{
    gKSJ_Working[playerid] = false;
    new j = gKSJ_ActiveJob[playerid];
    if (!IsPlayerConnected(playerid) || j < 0 || j >= KSJ_COUNT) return 0;

    if (gKSJ_Stage[playerid] < 2) {
        gKSJ_Stage[playerid]++;
        new st = gKSJ_Stage[playerid];
        SetPlayerCheckpoint(playerid, gKSJ_Pts[j][st][0], gKSJ_Pts[j][st][1], gKSJ_Pts[j][st][2], 3.5);
        ShowKajurToast(playerid, TOAST_INFO, sprintf("%s (%d/3)", gKSJ_Names[j], st), "Lanjut ke titik kerja berikutnya!", 3500);
    } else {
        new pay = gKSJ_Pay[j];
        gKSJ_ActiveJob[playerid] = -1;
        gKSJ_Stage[playerid] = 0;
        gKSJ_Cooldown[playerid] = gettime() + 300; // 5-min anti-farm cooldown
        DisablePlayerCheckpoint(playerid);
        GiveMoney(playerid, pay);
        if (j == 5) CallLocalFunction("KajurTrade_PushSignal", "dd", 0, 3); // Oilman boosts LS-OIL!
        CallLocalFunction("KajurPass_AddXP", "dds", playerid, 25, gKSJ_Names[j]);
        CallLocalFunction("KajurOnb_Advance", "dd", playerid, 5);
        PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "SIDEJOB SELESAI!", sprintf("Upah %s: +%s (+25 City Pass XP)!", gKSJ_Names[j], FormatNumber(pay)), 5000);
    }
    return 1;
}

forward KNJ_FinishUranium(playerid);
public KNJ_FinishUranium(playerid)
{
    new idx = gKUran_MineIdx[playerid];
    gKUran_MineIdx[playerid] = -1;
    if (!IsPlayerConnected(playerid) || idx < 0 || idx >= KNJ_MAX_URANIUM) return 0;

    if (Inventory_Add(playerid, "Raw Uranium", 1279, 1) == -1) {
        ShowKajurToast(playerid, TOAST_ERROR, "TAS PENUH!", "Kosongkan slot tas dulu sebelum menambang Uranium!", 4000);
        return 0;
    }

    gKUran_ReadyAt[idx] = gettime() + 240; // 4-min node respawn
    UpdateDynamic3DTextLabelText(gKUran_Lbl[idx], 0x4D7C5E99, "[URANIUM KOSONG - REGENERASI]");

    // Radiation hazard (-8 HP)
    new Float:hp; GetPlayerHealth(playerid, hp);
    if (hp > 15.0) SetPlayerHealth(playerid, hp - 8.0);

    if (random(100) < 25) {
        CallLocalFunction("KajurDispatch_Add", "dds", 0, playerid, "Sensor Radiasi Uranium Terdeteksi di Tambang Quarry!");
    }
    ShowKajurToast(playerid, TOAST_WARNING, "URANIUM DITAMBANG!", "+1 Raw Uranium (Radiasi -8 HP)! Olah via /prosesuranium", 4500);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurNatureJobs_OnClickTD(playerid, Text:clickedid);
public KajurNatureJobs_OnClickTD(playerid, Text:clickedid)
{
    if (!gKNJ_UIOpen[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKNJ_OpenTick[playerid] < 350) return 1;
        KajurNatureJobs_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurNatureJobs_OnClickPTD(playerid, PlayerText:playertextid);
public KajurNatureJobs_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKNJ_UIOpen[playerid]) return 0;
    if (playertextid == gKNJ_BtnClose[playerid]) { KajurNatureJobs_CloseUI(playerid, true); return 1; }

    for (new j = 0; j < KSJ_COUNT; j++) {
        if (playertextid == gKNJ_BtnJob[playerid][j]) {
            if (gettime() < gKSJ_Cooldown[playerid])
                return SendErrorMessage(playerid, "Istirahat %d detik sebelum mengambil sidejob baru.", gKSJ_Cooldown[playerid] - gettime());
            gKSJ_ActiveJob[playerid] = j;
            gKSJ_Stage[playerid] = 0;
            gKSJ_Working[playerid] = false;
            SetPlayerCheckpoint(playerid, gKSJ_Pts[j][0][0], gKSJ_Pts[j][0][1], gKSJ_Pts[j][0][2], 3.5);
            KajurNatureJobs_CloseUI(playerid, true);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, gKSJ_Names[j], "Rute GPS dipasang! Tiba di titik merah lalu tekan [ALT/N]!", 4500);
            return 1;
        }
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:sidejob(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    KNJ_RenderSidejobHub(playerid);
    return 1;
}

CMD:kerjasidejob(playerid, params[])
{
    new j = gKSJ_ActiveJob[playerid];
    if (j == -1 || gKSJ_Working[playerid]) return 0;
    new st = gKSJ_Stage[playerid];
    if (!IsPlayerInRangeOfPoint(playerid, 4.2, gKSJ_Pts[j][st][0], gKSJ_Pts[j][st][1], gKSJ_Pts[j][st][2]))
        return SendErrorMessage(playerid, "Dekati titik checkpoint sidejob terlebih dahulu.");
    gKSJ_Working[playerid] = true;
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant_Loop", 4.1, 1, 0, 0, 0, 0, 1);
    KajurBar_Start(playerid, sprintf("BEKERJA: %s...", gKSJ_Names[j]), 3, "KNJ_FinishSidejobStep");
    return 1;
}

CMD:uranium(playerid, params[])
{
    new idx = KNJ_FindNearUranium(playerid);
    if (idx == -1) {
        SetPlayerWaypoint(playerid, "Tambang Uranium Quarry", gKUran_Spawns[0][0], gKUran_Spawns[0][1], gKUran_Spawns[0][2]);
        return SendErrorMessage(playerid, "Datangi titik batu Uranium hijau di Tambang Quarry (GPS dipasang!).");
    }
    gKUran_MineIdx[playerid] = idx;
    ApplyAnimation(playerid, "BASEBALL", "Bat_4", 4.1, 1, 0, 0, 0, 0, 1);
    KajurBar_Start(playerid, "MENAMBANG URANIUM RADIOAKTIF...", 6, "KNJ_FinishUranium");
    return 1;
}

CMD:prosesuranium(playerid, params[])
{
    if (Inventory_Count(playerid, "Raw Uranium") < 1)
        return SendErrorMessage(playerid, "Kamu butuh minimal 1 Raw Uranium (/uranium di Quarry).");
    Inventory_Remove(playerid, "Raw Uranium", 1);
    if (Inventory_Add(playerid, "Enriched Uranium", 1279, 1) == -1) {
        Inventory_Add(playerid, "Raw Uranium", 1279, 1);
        return 1;
    }
    ShowKajurToast(playerid, TOAST_SUCCESS, "URANIUM DIOLAH", "1 Raw Uranium -> 1 Enriched Uranium! Jual via /jualuranium ($450 Dirty).", 4500);
    return 1;
}

CMD:jualuranium(playerid, params[])
{
    new cnt = Inventory_Count(playerid, "Enriched Uranium");
    if (cnt < 1) return SendErrorMessage(playerid, "Kamu tidak punya Enriched Uranium (olah dulu pakai /prosesuranium).");
    new pay = cnt * 450;
    Inventory_Remove(playerid, "Enriched Uranium", cnt);
    if (Inventory_Add(playerid, "Dirty Money", 1212, pay) == -1) {
        Inventory_Add(playerid, "Enriched Uranium", 1279, cnt);
        return 1;
    }
    CallLocalFunction("KajurGangHQ_AddRep", "dd", playerid, cnt * 20);
    ShowKajurToast(playerid, TOAST_SUCCESS, "URANIUM TERJUAL!", sprintf("Menjual %d Enriched Uranium -> +%s Dirty Money!", cnt, FormatNumber(pay)), 4500);
    return 1;
}

// ========================= TICKER & HOOKS =========================

forward KNJ_RespawnTick();
public KNJ_RespawnTick()
{
    new now = gettime();
    for (new i = 0; i < KNJ_MAX_URANIUM; i++) {
        if (gKUran_ReadyAt[i] > 0 && now >= gKUran_ReadyAt[i]) {
            gKUran_ReadyAt[i] = 0;
            UpdateDynamic3DTextLabelText(gKUran_Lbl[i], 0x22C55EEE, "[BATU URANIUM RADIOAKTIF]\n{D8F3DC}Tekan [ALT/N] atau /uranium");
        }
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    for (new i = 0; i < KNJ_MAX_URANIUM; i++) {
        gKUran_ReadyAt[i] = 0;
        gKUran_Obj[i] = CreateDynamicObject(3930, gKUran_Spawns[i][0], gKUran_Spawns[i][1], gKUran_Spawns[i][2] - 0.5, 0.0, 0.0, 0.0, 0, 0, -1, 80.0);
        gKUran_Lbl[i] = CreateDynamic3DTextLabel("[BATU URANIUM RADIOAKTIF]\n{D8F3DC}Tekan [ALT/N] atau /uranium", 0x22C55EEE, gKUran_Spawns[i][0], gKUran_Spawns[i][1], gKUran_Spawns[i][2] + 0.5, 10.0);
    }
    if (gKNJ_Timer != -1) KillTimer(gKNJ_Timer);
    gKNJ_Timer = SetTimer("KNJ_RespawnTick", 5000, true);
    print("[Green Line Module] 7 Sidejobs Hub (/sidejob) & Uranium Mining loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKNJ_UIOpen[playerid] = false;
    gKNJ_TDCount[playerid] = 0;
    for (new i = 0; i < KNJ_MAX_PTD; i++) gKNJ_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKSJ_ActiveJob[playerid] = -1;
    gKSJ_Stage[playerid] = 0;
    gKSJ_Working[playerid] = false;
    gKUran_MineIdx[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurNatureJobs_CloseUI(playerid, false);
    gKSJ_ActiveJob[playerid] = -1;
    return 1;
}
