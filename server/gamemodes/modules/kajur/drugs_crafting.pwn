/*==============================================================================
    Kajur Roleplay - Modern Drugs, Pot Farming, Visible Portable Tables,
                     Interactive Tabletop Packing & Lab Cooking Minigames
    Developer: hotwill
    Module: modules/kajur/drugs_crafting.pwn

    Features:
      1. Modern Wrapped Drugs Consumption (Weed Pack, Meth Pack, Cocaine Pack):
          * Weed Pack    : +25 Armor (max 50 tanpa Vest, max 100 dengan Armored Vest) | CD 90s
          * Meth Pack    : Stress -> 0% & Kebal Stress 15 Menit (combat/driveby/ngebut) | CD 120s
          * Cocaine Pack : +35 HP darah hingga FULL 100 HP (2-3x pakai) | CD 90s
          * Realistic side effects: pusing/kamera bergetar & blur ringan (18s auto-pulih)
          * Slow-walk animation (~3.5s: bisa jalan pelan sambil konsumsi, sprint/lompat dikunci)
      2. Weed Pot Farming (Realistic 3D Models):
          * /tanamweed (Pot Bunga 2203 + Marijuana Seeds 19837) -> /siram -> /pupuk (2060, Opsional!) -> /panenpot
          * Hasil panen: Weed Mentah (19837 daun/tunas asli, bukan bungkusan/pohon!)
      3. Visible Portable Tables + Tabletop Props + Interactive Minigame Scenes:
          * Meja Packing (2115 Meja Kayu Solid + prop bungkus kecil):
              - Kamera pindah ke atas meja!
              - Bebas pilih jumlah pack (1 s/d maksimal sesuai isi tas)
              - Klik bahan yang bertebaran di meja lalu klik Plastik Bag di kanan (4x per pack)
          * Meja Lab (2008 Meja Kerja Lab + prop bahan kimia):
              - Masak Meth 3 Tahap Manual: (1) Tuang 3 bahan ke Reaktor, (2) Kontrol Suhu Api
                manual di zona hijau + efek asap, (3) Panen 4 keping Crystal Meth ke Tray!
              - Ekstrak Kokain 2 Tahap Manual: (1) Masukkan Daun Koka & Cairan, (2) Aduk & Peras!
      4. Remote Coca Leaf Spots (/panenkoka) + Dynamic Supplier NPC (/belibahan, /belitoko, /addsupplier)
==============================================================================*/

#if defined _KAJUR_DRUGS_INC
    #endinput
#endif
#define _KAJUR_DRUGS_INC

#define MAX_KAJUR_POTS          60
#define MAX_POTS_PER_PLAYER     3
#define MAX_KAJUR_TABLES        40
#define MAX_KAJUR_SUPPLIERS     20

#define TABLE_TYPE_PACKING      1
#define TABLE_TYPE_LAB          2

// Interactive Minigame Modes
#define TUI_MODE_NONE           0
#define TUI_MODE_PACK_WEED      1
#define TUI_MODE_PACK_METH      2
#define TUI_MODE_PACK_COKE      3
#define TUI_MODE_LAB_METH       4
#define TUI_MODE_LAB_COKE       5

#define TUI_PIECES_MAX          4
#define TUI_PROG_MAX_W          96.0
#define TUI_HEAT_MAX_W          180.0

// --- Drug Pot Data ---
enum E_KAJUR_POT {
    bool:potExists,
    potOwnerCharID,
    potOwnerName[MAX_PLAYER_NAME],
    Float:potPos[3],
    potInt,
    potVW,
    bool:potWatered,
    bool:potFertilized,
    potGrowSec,
    potGrowTarget,
    potObjPot,
    potObjPlant,
    Text3D:potLabel
};
static gKajurPots[MAX_KAJUR_POTS][E_KAJUR_POT];

// --- Portable Table Data (Real Visible Table + 2 Tabletop Props + Smoke) ---
enum E_KAJUR_TABLE {
    bool:tblExists,
    tblType,
    tblOwnerPID,
    tblOwnerCharID,
    tblOwnerName[MAX_PLAYER_NAME],
    Float:tblPos[4],
    tblInt,
    tblVW,
    bool:tblBusy,
    tblObj,
    tblProp1,
    tblProp2,
    tblSmokeObj,
    Text3D:tblLabel
};
static gKajurTables[MAX_KAJUR_TABLES][E_KAJUR_TABLE];

// --- Dynamic Supplier NPC Data ---
enum E_KAJUR_SUPPLIER {
    bool:supExists,
    supSQLID,
    supName[32],
    Float:supPos[4],
    supInt,
    supVW,
    supActor,
    Text3D:supLabel
};
static gKajurSuppliers[MAX_KAJUR_SUPPLIERS][E_KAJUR_SUPPLIER];

// --- Remote Coca Leaf Harvest Spots ---
static const Float:gCocaSpots[][3] = {
    {-1998.50, -1556.80, 84.50}, // Back O Beyond Woods
    {-1630.20, -2242.10, 31.47}, // Shady Creeks Forest
    {-2318.40, -1637.60, 483.70} // Mt. Chiliad Foothills
};

// --- Per-player Drug Consumption Runtime ---
static gDrugSlowUntil[MAX_PLAYERS] = {0, ...};
static gDrugFxTimer[MAX_PLAYERS] = {-1, ...};
static gDrugSlowTimer[MAX_PLAYERS] = {-1, ...};
static gCocaHarvestCD[MAX_PLAYERS] = {0, ...};
static gPotGrowTimer = -1;

// --- Interactive Tabletop Minigame Global TDs ---
static Text:gTblUI_G[7];
static Text:gTblUI_BtnClose;
static Text:gTblUI_BtnHeatUp;
static Text:gTblUI_BtnHeatDn;
static Text:gTblUI_BtnMix;
static bool:gTblUI_GlobalCreated = false;

// --- Interactive Tabletop Minigame Per-Player State & Dynamic TDs (created ONLY while open!) ---
static PlayerText:gTblUI_Title[MAX_PLAYERS];
static PlayerText:gTblUI_Status[MAX_PLAYERS];
static PlayerText:gTblUI_Piece[MAX_PLAYERS][TUI_PIECES_MAX];
static PlayerText:gTblUI_PieceLbl[MAX_PLAYERS][TUI_PIECES_MAX];
static PlayerText:gTblUI_Target[MAX_PLAYERS];
static PlayerText:gTblUI_TargetLbl[MAX_PLAYERS];
static PlayerText:gTblUI_ProgBar[MAX_PLAYERS];
static PlayerText:gTblUI_HeatTrack[MAX_PLAYERS];
static PlayerText:gTblUI_HeatZone[MAX_PLAYERS];
static PlayerText:gTblUI_HeatFill[MAX_PLAYERS];
static PlayerText:gTblUI_HeatText[MAX_PLAYERS];
static bool:gTblUI_Created[MAX_PLAYERS] = {false, ...};

static bool:gTblUI_Open[MAX_PLAYERS] = {false, ...};
static gTblUI_TblIdx[MAX_PLAYERS] = {-1, ...};
static gTblUI_Mode[MAX_PLAYERS] = {0, ...};
static gTblUI_Stage[MAX_PLAYERS] = {0, ...};        // For Lab: 1=Pour, 2=Heat/Mix, 3=Harvest
static gTblUI_PackPendingType[MAX_PLAYERS] = {0, ...};
static gTblUI_PackGoal[MAX_PLAYERS] = {1, ...};     // How many packs user wants to make (1..max)
static gTblUI_PackDone[MAX_PLAYERS] = {0, ...};     // How many packs already completed
static gTblUI_PieceUsed[MAX_PLAYERS][TUI_PIECES_MAX];
static gTblUI_PieceModel[MAX_PLAYERS][TUI_PIECES_MAX];
static gTblUI_PieceTotal[MAX_PLAYERS] = {4, ...};
static gTblUI_PieceInBag[MAX_PLAYERS] = {0, ...};
static gTblUI_HeldPiece[MAX_PLAYERS] = {-1, ...};   // Currently selected/picked piece (0..3 or -1)
static gTblUI_HeatVal[MAX_PLAYERS] = {45, ...};     // 0..100
static gTblUI_CookProg[MAX_PLAYERS] = {0, ...};     // 0..100
static gTblUI_LabTimer[MAX_PLAYERS] = {-1, ...};

// ========================= DRUG CONSUMPTION & EFFECTS =========================

forward KajurDrugs_EndSlowWalk(playerid);
public KajurDrugs_EndSlowWalk(playerid)
{
    gDrugSlowTimer[playerid] = -1;
    gDrugSlowUntil[playerid] = 0;
    if (!IsPlayerConnected(playerid)) return 0;

    if (GetPlayerSpecialAction(playerid) == SPECIAL_ACTION_SMOKE_CIGGY) {
        SetPlayerSpecialAction(playerid, SPECIAL_ACTION_NONE);
    }
    return 1;
}

forward KajurDrugs_ClearFX(playerid);
public KajurDrugs_ClearFX(playerid)
{
    gDrugFxTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid)) return 0;

    if (GetPlayerInterior(playerid) == 0) {
        SetPlayerWeather(playerid, (current_weather > 0) ? current_weather : 2);
    }
    if (g_KajurStress[playerid] < 80.0) {
        SetPlayerDrunkLevel(playerid, 0);
    }
    return 1;
}

static KajurDrugs_ApplySideEffects(playerid, bool:isSmoke)
{
    gDrugSlowUntil[playerid] = gettime() + 4;
    if (GetPlayerState(playerid) == PLAYER_STATE_ONFOOT) {
        if (isSmoke) {
            SetPlayerSpecialAction(playerid, SPECIAL_ACTION_SMOKE_CIGGY);
            ApplyAnimation(playerid, "SMOKING", "M_smk_drag", 4.1, 0, 1, 1, 0, 3400, 1);
        } else {
            ApplyAnimation(playerid, "VENDING", "VEND_Drink2_P", 4.1, 0, 1, 1, 0, 3200, 1);
        }
    }
    if (gDrugSlowTimer[playerid] != -1) KillTimer(gDrugSlowTimer[playerid]);
    gDrugSlowTimer[playerid] = SetTimerEx("KajurDrugs_EndSlowWalk", 3600, false, "d", playerid);

    SetPlayerDrunkLevel(playerid, 3200);
    if (GetPlayerInterior(playerid) == 0) {
        SetPlayerWeather(playerid, -67);
    }
    if (gDrugFxTimer[playerid] != -1) KillTimer(gDrugFxTimer[playerid]);
    gDrugFxTimer[playerid] = SetTimerEx("KajurDrugs_ClearFX", 18000, false, "d", playerid);
    return 1;
}

// type: 1 = Weed Pack, 2 = Meth Pack, 3 = Cocaine Pack
forward KajurDrugs_Use(playerid, type);
public KajurDrugs_Use(playerid, type)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime])
        return SendErrorMessage(playerid, "Kamu tidak bisa menggunakan barang haram saat ini.");

    new now = gettime();
    if (now < g_KajurDrugCD[playerid]) {
        new rem = g_KajurDrugCD[playerid] - now;
        ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN DRUGS", sprintf("Tunggu %d detik lagi sebelum memakai barang haram!", rem), 3000);
        return SendErrorMessage(playerid, "Tubuhmu masih bereaksi! Tunggu %d detik lagi sebelum menggunakan barang haram.", rem);
    }

    switch (type) {
        case 1: { // WEED PACK (+25 Armor, max 50 tanpa Vest, max 100 dengan Vest)
            if (Inventory_Count(playerid, "Weed Pack") < 1)
                return SendErrorMessage(playerid, "Kamu tidak punya Weed Pack! Bungkus Weed Mentah dulu di Meja Packing.");

            new Float:arm;
            GetPlayerArmour(playerid, arm);
            new Float:maxCap = (g_KajurVestWorn[playerid]) ? 100.0 : 50.0;

            if (arm >= maxCap - 0.5) {
                if (!g_KajurVestWorn[playerid]) {
                    ShowKajurToast(playerid, TOAST_WARNING, "ARMOR MENTOK 50%", "Pakai Armored Vest (/vest) dulu agar Weed bisa mengisi hingga 100%!", 4500);
                    return SendErrorMessage(playerid, "Armor dari Weed mentok di 50%%! Pakai Armored Vest (/vest) dulu jika ingin mencapai 100%%.");
                }
                return SendErrorMessage(playerid, "Armor kamu sudah penuh (100%%).");
            }

            new Float:newArm = arm + 25.0;
            if (newArm > maxCap) newArm = maxCap;
            SetPlayerArmour(playerid, newArm);
            PlayerData[playerid][pArmorStatus] = newArm;

            Inventory_Remove(playerid, "Weed Pack", 1);
            g_KajurDrugCD[playerid] = now + 90;
            KajurDrugs_ApplySideEffects(playerid, true);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

            SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s menghisap lintingan Weed Pack dan menghembuskan asap tebal.", ReturnName(playerid, 0, 1));
            SendServerMessage(playerid, "Weed Pack digunakan! Armor naik ke "CYAN"%.0f%% "WHITE"(Maks saat ini: %.0f%%). Jeda: 90 detik.", newArm, maxCap);
            ShowKajurToast(playerid, TOAST_SUCCESS, "WEED PACK (+25 ARMOR)", sprintf("Armor %.0f%% (Pusing ringan 18s)", newArm), 4000);
        }
        case 2: { // METH PACK (Kebal Stress 15 Menit!)
            if (Inventory_Count(playerid, "Meth Pack") < 1)
                return SendErrorMessage(playerid, "Kamu tidak punya Meth Pack! Masak di Meja Lab lalu bungkus di Meja Packing.");

            Inventory_Remove(playerid, "Meth Pack", 1);
            g_KajurMethBuffUntil[playerid] = now + 900;
            KajurStress_Set(playerid, 0.0);
            g_KajurDrugCD[playerid] = now + 120;
            KajurDrugs_ApplySideEffects(playerid, false);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

            SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s mengonsumsi Crystal Meth Pack, matanya tampak sangat fokus.", ReturnName(playerid, 0, 1));
            SendServerMessage(playerid, "Meth Pack digunakan! "GREEN"Stress turun ke 0%% & KEBAL STRESS selama 15 menit"WHITE" (aman untuk perang/drive-by)!");
            ShowKajurToast(playerid, TOAST_SUCCESS, "METH PACK (15 MNT)", "Kebal Stress 15 Menit aktif! Fokus penuh saat perang.", 4500);
        }
        case 3: { // COCAINE PACK (+35 HP hingga FULL 100 HP)
            if (Inventory_Count(playerid, "Cocaine Pack") < 1)
                return SendErrorMessage(playerid, "Kamu tidak punya Cocaine Pack! Ekstrak di Meja Lab lalu bungkus di Meja Packing.");

            new Float:hp;
            GetPlayerHealth(playerid, hp);
            new Float:maxHP = (PlayerData[playerid][pMaxHealth] >= 100.0) ? PlayerData[playerid][pMaxHealth] : 100.0;
            if (hp >= maxHP - 0.5)
                return SendErrorMessage(playerid, "Darah kamu sudah penuh (%.0f HP).", maxHP);

            new Float:newHP = hp + 35.0;
            if (newHP > maxHP) newHP = maxHP;
            SetPlayerHealth(playerid, newHP);

            Inventory_Remove(playerid, "Cocaine Pack", 1);
            g_KajurDrugCD[playerid] = now + 90;
            KajurDrugs_ApplySideEffects(playerid, false);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

            SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s menghirup Cocaine Pack dan langsung merasa adrenalin melonjak.", ReturnName(playerid, 0, 1));
            SendServerMessage(playerid, "Cocaine Pack digunakan! Darah naik ke "GREEN"%.0f/%.0f HP"WHITE". Jeda: 90 detik.", newHP, maxHP);
            ShowKajurToast(playerid, TOAST_SUCCESS, "COCAINE PACK (+35 HP)", sprintf("Darah %.0f HP (Pusing ringan 18s)", newHP), 4000);
        }
    }
    return 1;
}

// ========================= WEED POT FARMING =========================

static KajurPot_RefreshLabel(potid)
{
    if (!gKajurPots[potid][potExists]) return 0;

    new str[196];
    if (!gKajurPots[potid][potWatered]) {
        format(str, sizeof(str), "[POT WEED #%d]\n"WHITE"Pemilik: %s\n"RED"Status: BUTUH AIR ("YELLOW"/siram"RED")\n"GREY"Opsional: /pupuk (lebih cepat & banyak)",
            potid, gKajurPots[potid][potOwnerName]);
    } else if (gKajurPots[potid][potGrowSec] >= gKajurPots[potid][potGrowTarget]) {
        format(str, sizeof(str), "[POT WEED #%d]\n"WHITE"Pemilik: %s\n"GREEN"SIAP PANEN! Ketik "YELLOW"/panenpot\n"GREY"%s",
            potid, gKajurPots[potid][potOwnerName], gKajurPots[potid][potFertilized] ? "(Pupuk: YA - Hasil 8-12g)" : "(Tanpa Pupuk - Hasil 4-6g)");
    } else {
        new pct = (gKajurPots[potid][potGrowSec] * 100) / gKajurPots[potid][potGrowTarget];
        new rem = gKajurPots[potid][potGrowTarget] - gKajurPots[potid][potGrowSec];
        format(str, sizeof(str), "[POT WEED #%d]\n"WHITE"Pemilik: %s\n"CYAN"Tumbuh: %d%% (%d detik lagi)\n"GREY"Pupuk: %s",
            potid, gKajurPots[potid][potOwnerName], pct, rem, gKajurPots[potid][potFertilized] ? (GREEN"YA") : (YELLOW"Belum (/pupuk)"));
    }

    if (IsValidDynamic3DTextLabel(gKajurPots[potid][potLabel])) {
        UpdateDynamic3DTextLabelText(gKajurPots[potid][potLabel], COLOR_GREEN, str);
    } else {
        gKajurPots[potid][potLabel] = CreateDynamic3DTextLabel(str, COLOR_GREEN,
            gKajurPots[potid][potPos][0], gKajurPots[potid][potPos][1], gKajurPots[potid][potPos][2] + 0.65,
            8.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, gKajurPots[potid][potVW], gKajurPots[potid][potInt]);
    }
    return 1;
}

static KajurPot_Destroy(potid)
{
    if (!gKajurPots[potid][potExists]) return 0;
    if (IsValidDynamicObject(gKajurPots[potid][potObjPot])) DestroyDynamicObject(gKajurPots[potid][potObjPot]);
    if (IsValidDynamicObject(gKajurPots[potid][potObjPlant])) DestroyDynamicObject(gKajurPots[potid][potObjPlant]);
    if (IsValidDynamic3DTextLabel(gKajurPots[potid][potLabel])) DestroyDynamic3DTextLabel(gKajurPots[potid][potLabel]);
    gKajurPots[potid][potObjPot] = INVALID_STREAMER_ID;
    gKajurPots[potid][potObjPlant] = INVALID_STREAMER_ID;
    gKajurPots[potid][potLabel] = Text3D:INVALID_3DTEXT_ID;
    gKajurPots[potid][potExists] = false;
    return 1;
}

static KajurPot_Nearest(playerid, Float:range = 2.8)
{
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);
    for (new i = 0; i < MAX_KAJUR_POTS; i++) {
        if (gKajurPots[i][potExists] && gKajurPots[i][potInt] == intr && gKajurPots[i][potVW] == vw) {
            if (IsPlayerInRangeOfPoint(playerid, range, gKajurPots[i][potPos][0], gKajurPots[i][potPos][1], gKajurPots[i][potPos][2]))
                return i;
        }
    }
    return -1;
}

forward KajurPot_Plant(playerid);
public KajurPot_Plant(playerid)
{
    if (!IsPlayerSpawned(playerid) || IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Kamu harus turun dari kendaraan untuk menanam pot.");

    if (Inventory_Count(playerid, "Pot Bunga") < 1)
        return SendErrorMessage(playerid, "Kamu butuh 1 Pot Bunga! Beli di toko 24/7 sungguhan (/buy).");
    if (Inventory_Count(playerid, "Marijuana Seeds") < 1)
        return SendErrorMessage(playerid, "Kamu butuh minimal 1 Bibit Weed (Marijuana Seeds)! Cari NPC Supplier Gelap (L-ALT) atau ikut Drop (/cekdrop).");

    new owned = 0, freeSlot = -1;
    for (new i = 0; i < MAX_KAJUR_POTS; i++) {
        if (gKajurPots[i][potExists]) {
            if (gKajurPots[i][potOwnerCharID] == PlayerData[playerid][pID]) owned++;
        } else if (freeSlot == -1) {
            freeSlot = i;
        }
    }
    if (owned >= MAX_POTS_PER_PLAYER)
        return SendErrorMessage(playerid, "Maksimal %d Pot Weed aktif per orang!", MAX_POTS_PER_PLAYER);
    if (freeSlot == -1)
        return SendErrorMessage(playerid, "Batas total pot di server sedang penuh.");

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);
    x += (1.0 * floatsin(-a, degrees));
    y += (1.0 * floatcos(-a, degrees));

    Inventory_Remove(playerid, "Pot Bunga", 1);
    Inventory_Remove(playerid, "Marijuana Seeds", 1);

    gKajurPots[freeSlot][potExists] = true;
    gKajurPots[freeSlot][potOwnerCharID] = PlayerData[playerid][pID];
    format(gKajurPots[freeSlot][potOwnerName], MAX_PLAYER_NAME, "%s", ReturnName(playerid, 0));
    gKajurPots[freeSlot][potPos][0] = x;
    gKajurPots[freeSlot][potPos][1] = y;
    gKajurPots[freeSlot][potPos][2] = z - 0.80;
    gKajurPots[freeSlot][potInt] = GetPlayerInterior(playerid);
    gKajurPots[freeSlot][potVW] = GetPlayerVirtualWorld(playerid);
    gKajurPots[freeSlot][potWatered] = false;
    gKajurPots[freeSlot][potFertilized] = false;
    gKajurPots[freeSlot][potGrowSec] = 0;
    gKajurPots[freeSlot][potGrowTarget] = 600;

    gKajurPots[freeSlot][potObjPot] = CreateDynamicObject(2203, x, y, z - 0.80, 0.0, 0.0, a, gKajurPots[freeSlot][potVW], gKajurPots[freeSlot][potInt], -1, 150.0, 150.0);
    gKajurPots[freeSlot][potObjPlant] = CreateDynamicObject(19473, x, y, z - 1.25, 0.0, 0.0, a, gKajurPots[freeSlot][potVW], gKajurPots[freeSlot][potInt], -1, 150.0, 150.0);
    gKajurPots[freeSlot][potLabel] = Text3D:INVALID_3DTEXT_ID;
    KajurPot_RefreshLabel(freeSlot);
    Streamer_Update(playerid);

    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1800, 1);
    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s meletakkan pot bunga dan menanam bibit Weed di dalamnya.", ReturnName(playerid, 0, 1));
    SendServerMessage(playerid, "Pot Weed #%d ditanam! Sekarang siram dengan air ("YELLOW"/siram"WHITE"), lalu opsional beri pupuk ("YELLOW"/pupuk"WHITE").", freeSlot);
    ShowKajurToast(playerid, TOAST_SUCCESS, "POT WEED DITANAM", "Siram dengan /siram agar mulai tumbuh! (/pupuk opsional)", 4000);
    return 1;
}

forward KajurPot_GrowTick();
public KajurPot_GrowTick()
{
    for (new i = 0; i < MAX_KAJUR_POTS; i++) {
        if (!gKajurPots[i][potExists] || !gKajurPots[i][potWatered])
            continue;
        if (gKajurPots[i][potGrowSec] < gKajurPots[i][potGrowTarget]) {
            gKajurPots[i][potGrowSec] += 10;
            if (gKajurPots[i][potGrowSec] > gKajurPots[i][potGrowTarget])
                gKajurPots[i][potGrowSec] = gKajurPots[i][potGrowTarget];

            new Float:ratio = float(gKajurPots[i][potGrowSec]) / float(gKajurPots[i][potGrowTarget]);
            new Float:plantZ = (gKajurPots[i][potPos][2] - 0.45) + (ratio * 0.60);
            if (IsValidDynamicObject(gKajurPots[i][potObjPlant])) {
                MoveDynamicObject(gKajurPots[i][potObjPlant], gKajurPots[i][potPos][0], gKajurPots[i][potPos][1], plantZ, 0.25);
            }
            KajurPot_RefreshLabel(i);
        }
    }
    return 1;
}

// ========================= VISIBLE PORTABLE TABLES =========================

static KajurTable_Nearest(playerid, Float:range = 3.5)
{
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);
    for (new i = 0; i < MAX_KAJUR_TABLES; i++) {
        if (gKajurTables[i][tblExists] && gKajurTables[i][tblInt] == intr && gKajurTables[i][tblVW] == vw) {
            if (IsPlayerInRangeOfPoint(playerid, range, gKajurTables[i][tblPos][0], gKajurTables[i][tblPos][1], gKajurTables[i][tblPos][2]))
                return i;
        }
    }
    return -1;
}

static KajurTable_Destroy(idx)
{
    if (!gKajurTables[idx][tblExists]) return 0;
    if (IsValidDynamicObject(gKajurTables[idx][tblObj])) DestroyDynamicObject(gKajurTables[idx][tblObj]);
    if (IsValidDynamicObject(gKajurTables[idx][tblProp1])) DestroyDynamicObject(gKajurTables[idx][tblProp1]);
    if (IsValidDynamicObject(gKajurTables[idx][tblProp2])) DestroyDynamicObject(gKajurTables[idx][tblProp2]);
    if (IsValidDynamicObject(gKajurTables[idx][tblSmokeObj])) DestroyDynamicObject(gKajurTables[idx][tblSmokeObj]);
    if (IsValidDynamic3DTextLabel(gKajurTables[idx][tblLabel])) DestroyDynamic3DTextLabel(gKajurTables[idx][tblLabel]);
    gKajurTables[idx][tblObj] = INVALID_STREAMER_ID;
    gKajurTables[idx][tblProp1] = INVALID_STREAMER_ID;
    gKajurTables[idx][tblProp2] = INVALID_STREAMER_ID;
    gKajurTables[idx][tblSmokeObj] = INVALID_STREAMER_ID;
    gKajurTables[idx][tblLabel] = Text3D:INVALID_3DTEXT_ID;
    gKajurTables[idx][tblExists] = false;
    gKajurTables[idx][tblBusy] = false;
    return 1;
}

forward KajurTable_Place(playerid, type);
public KajurTable_Place(playerid, type)
{
    if (!IsPlayerSpawned(playerid) || IsPlayerInAnyVehicle(playerid))
        return SendErrorMessage(playerid, "Kamu harus turun dari kendaraan untuk memasang meja.");

    new itemName[24];
    format(itemName, sizeof(itemName), (type == TABLE_TYPE_LAB) ? "Meja Lab" : "Meja Packing");
    if (Inventory_Count(playerid, itemName) < 1)
        return SendErrorMessage(playerid, "Kamu tidak memiliki %s! Beli langsung di NPC Supplier Gelap (tekan [L-ALT]).", itemName);

    new freeSlot = -1;
    for (new i = 0; i < MAX_KAJUR_TABLES; i++) {
        if (gKajurTables[i][tblExists]) {
            if (gKajurTables[i][tblOwnerCharID] == PlayerData[playerid][pID])
                return SendErrorMessage(playerid, "Kamu sudah memasang 1 meja aktif! Ambil dulu dengan /ambilmeja.");
        } else if (freeSlot == -1) {
            freeSlot = i;
        }
    }
    if (freeSlot == -1)
        return SendErrorMessage(playerid, "Batas meja aktif di server penuh.");

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);
    x += (1.40 * floatsin(-a, degrees));
    y += (1.40 * floatcos(-a, degrees));

    // Side vector perpendicular to facing angle for tabletop props
    new Float:rx = floatcos(-a, degrees);
    new Float:ry = floatsin(-a, degrees);

    Inventory_Remove(playerid, itemName, 1);

    new intr = GetPlayerInterior(playerid);
    new vw = GetPlayerVirtualWorld(playerid);

    gKajurTables[freeSlot][tblExists] = true;
    gKajurTables[freeSlot][tblType] = type;
    gKajurTables[freeSlot][tblOwnerPID] = playerid;
    gKajurTables[freeSlot][tblOwnerCharID] = PlayerData[playerid][pID];
    format(gKajurTables[freeSlot][tblOwnerName], MAX_PLAYER_NAME, "%s", ReturnName(playerid, 0));
    gKajurTables[freeSlot][tblPos][0] = x;
    gKajurTables[freeSlot][tblPos][1] = y;
    gKajurTables[freeSlot][tblPos][2] = z; // Save player-level ground Z for camera/range checks
    gKajurTables[freeSlot][tblPos][3] = a;
    gKajurTables[freeSlot][tblInt] = intr;
    gKajurTables[freeSlot][tblVW] = vw;
    gKajurTables[freeSlot][tblBusy] = false;
    gKajurTables[freeSlot][tblSmokeObj] = INVALID_STREAMER_ID;

    if (type == TABLE_TYPE_LAB) {
        // 2008 = Large sturdy Metal Lab Workbench (bottom pivot -> z - 0.92 rests firmly on ground!)
        gKajurTables[freeSlot][tblObj] = CreateDynamicObject(2008, x, y, z - 0.92, 0.0, 0.0, a, vw, intr, -1, 150.0, 150.0);
        // Physical tabletop lab props (Canister + Glass Chemical Bottle)
        gKajurTables[freeSlot][tblProp1] = CreateDynamicObject(1650, x - rx * 0.35, y - ry * 0.35, z - 0.02, 0.0, 0.0, a + 20.0, vw, intr, -1, 150.0, 150.0);
        gKajurTables[freeSlot][tblProp2] = CreateDynamicObject(1950, x + rx * 0.35, y + ry * 0.35, z - 0.08, 0.0, 0.0, a - 15.0, vw, intr, -1, 150.0, 150.0);
    } else {
        // 2115 = Meja Kayu Solid Bersih (LOW_DINNING_1, bottom pivot -> z - 0.92 menempel kokoh di lantai!)
        gKajurTables[freeSlot][tblObj] = CreateDynamicObject(2115, x, y, z - 0.92, 0.0, 0.0, a, vw, intr, -1, 150.0, 150.0);
        // Physical tabletop packing props (Bungkus Herb/Klip kecil tanpa pohon/semak!)
        gKajurTables[freeSlot][tblProp1] = CreateDynamicObject(1578, x - rx * 0.35, y - ry * 0.35, z - 0.10, 0.0, 0.0, a + 15.0, vw, intr, -1, 150.0, 150.0);
        gKajurTables[freeSlot][tblProp2] = CreateDynamicObject(1580, x + rx * 0.35, y + ry * 0.35, z - 0.10, 0.0, 0.0, a - 20.0, vw, intr, -1, 150.0, 150.0);
    }

    new lbl[160];
    format(lbl, sizeof(lbl), "[%s]\n"WHITE"Pemilik: %s\n"YELLOW"/meja "WHITE"(Gunakan)  -  "CYAN"/ambilmeja "WHITE"(Ambil)",
        (type == TABLE_TYPE_LAB) ? "MEJA LAB PORTABLE" : "MEJA PACKING", gKajurTables[freeSlot][tblOwnerName]);
    gKajurTables[freeSlot][tblLabel] = CreateDynamic3DTextLabel(lbl, (type == TABLE_TYPE_LAB) ? X11_LIGHTBLUE : COLOR_GREEN,
        x, y, z + 0.35, 9.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, vw, intr);

    Streamer_Update(playerid);
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1500, 1);
    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s merakit dan memasang sebuah %s di depannya.", ReturnName(playerid, 0, 1), itemName);
    ShowKajurToast(playerid, TOAST_SUCCESS, "MEJA TERPASANG", sprintf("%s siap digunakan! Ketik /meja atau /ambilmeja.", itemName), 4000);
    return 1;
}

// ========================= INTERACTIVE TABLETOP MINIGAME UI =========================

static KajurTableUI_CreateGlobal()
{
    if (gTblUI_GlobalCreated)
        return 1;

    // 0: Main translucent tabletop dark glass panel (x=140..500, y=108..338)
    gTblUI_G[0] = TextDrawCreate(140.0, 108.0, "ld_spac:white");
    TextDrawFont(gTblUI_G[0], 4);
    TextDrawTextSize(gTblUI_G[0], 360.0, 230.0);
    TextDrawColor(gTblUI_G[0], 0x07120BCC);

    // 1: Top cyan accent bar
    gTblUI_G[1] = TextDrawCreate(140.0, 108.0, "ld_spac:white");
    TextDrawFont(gTblUI_G[1], 4);
    TextDrawTextSize(gTblUI_G[1], 360.0, 2.2);
    TextDrawColor(gTblUI_G[1], 0x39FF14FF);

    // 2: Header backdrop
    gTblUI_G[2] = TextDrawCreate(140.0, 110.2, "ld_spac:white");
    TextDrawFont(gTblUI_G[2], 4);
    TextDrawTextSize(gTblUI_G[2], 360.0, 22.0);
    TextDrawColor(gTblUI_G[2], 0x12261AD8);

    // 3: Left/Center Wooden/Lab Workspace mat (x=148..368, y=138..304)
    gTblUI_G[3] = TextDrawCreate(148.0, 138.0, "ld_spac:white");
    TextDrawFont(gTblUI_G[3], 4);
    TextDrawTextSize(gTblUI_G[3], 220.0, 166.0);
    TextDrawColor(gTblUI_G[3], 0x12261AB8);

    // 4: Right Target Bag / Reaktor Zone (x=374..492, y=138..304)
    gTblUI_G[4] = TextDrawCreate(374.0, 138.0, "ld_spac:white");
    TextDrawFont(gTblUI_G[4], 4);
    TextDrawTextSize(gTblUI_G[4], 118.0, 166.0);
    TextDrawColor(gTblUI_G[4], 0x0E2B19D0);

    // 5: Right Progress Bar Track (x=385..481, y=288)
    gTblUI_G[5] = TextDrawCreate(385.0, 288.0, "ld_spac:white");
    TextDrawFont(gTblUI_G[5], 4);
    TextDrawTextSize(gTblUI_G[5], TUI_PROG_MAX_W, 5.5);
    TextDrawColor(gTblUI_G[5], 0x12261AFF);

    // 6: Footer divider
    gTblUI_G[6] = TextDrawCreate(148.0, 310.0, "ld_spac:white");
    TextDrawFont(gTblUI_G[6], 4);
    TextDrawTextSize(gTblUI_G[6], 344.0, 1.0);
    TextDrawColor(gTblUI_G[6], 0x1E3A29AA);

    // Clickable Close button (X)
    gTblUI_BtnClose = TextDrawCreate(484.0, 114.0, "X");
    TextDrawFont(gTblUI_BtnClose, 2);
    TextDrawLetterSize(gTblUI_BtnClose, 0.24, 1.10);
    TextDrawTextSize(gTblUI_BtnClose, 14.0, 18.0);
    TextDrawAlignment(gTblUI_BtnClose, 2);
    TextDrawColor(gTblUI_BtnClose, 0xF8FAFCFF);
    TextDrawUseBox(gTblUI_BtnClose, 1);
    TextDrawBoxColor(gTblUI_BtnClose, 0xEF4444DD);
    TextDrawSetOutline(gTblUI_BtnClose, 0);
    TextDrawSetShadow(gTblUI_BtnClose, 0);
    TextDrawSetProportional(gTblUI_BtnClose, 1);
    TextDrawSetSelectable(gTblUI_BtnClose, 1);

    // Lab Stage 2: Heat Up Button ([+] NAIKKAN API)
    gTblUI_BtnHeatUp = TextDrawCreate(210.0, 266.0, "+ NAIKKAN API");
    TextDrawFont(gTblUI_BtnHeatUp, 2);
    TextDrawLetterSize(gTblUI_BtnHeatUp, 0.19, 0.96);
    TextDrawTextSize(gTblUI_BtnHeatUp, 15.0, 92.0);
    TextDrawAlignment(gTblUI_BtnHeatUp, 2);
    TextDrawColor(gTblUI_BtnHeatUp, 0xF8FAFCFF);
    TextDrawUseBox(gTblUI_BtnHeatUp, 1);
    TextDrawBoxColor(gTblUI_BtnHeatUp, 0xEA580CE6);
    TextDrawSetOutline(gTblUI_BtnHeatUp, 0);
    TextDrawSetShadow(gTblUI_BtnHeatUp, 0);
    TextDrawSetProportional(gTblUI_BtnHeatUp, 1);
    TextDrawSetSelectable(gTblUI_BtnHeatUp, 1);

    // Lab Stage 2: Cool Down Button ([-] DINGINKAN)
    gTblUI_BtnHeatDn = TextDrawCreate(308.0, 266.0, "- DINGINKAN");
    TextDrawFont(gTblUI_BtnHeatDn, 2);
    TextDrawLetterSize(gTblUI_BtnHeatDn, 0.19, 0.96);
    TextDrawTextSize(gTblUI_BtnHeatDn, 15.0, 92.0);
    TextDrawAlignment(gTblUI_BtnHeatDn, 2);
    TextDrawColor(gTblUI_BtnHeatDn, 0xF8FAFCFF);
    TextDrawUseBox(gTblUI_BtnHeatDn, 1);
    TextDrawBoxColor(gTblUI_BtnHeatDn, 0x16B81AE6);
    TextDrawSetOutline(gTblUI_BtnHeatDn, 0);
    TextDrawSetShadow(gTblUI_BtnHeatDn, 0);
    TextDrawSetProportional(gTblUI_BtnHeatDn, 1);
    TextDrawSetSelectable(gTblUI_BtnHeatDn, 1);

    // Coke Stage 2: Mix & Press Button
    gTblUI_BtnMix = TextDrawCreate(258.0, 262.0, "ADUK DAN PERAS");
    TextDrawFont(gTblUI_BtnMix, 2);
    TextDrawLetterSize(gTblUI_BtnMix, 0.22, 1.05);
    TextDrawTextSize(gTblUI_BtnMix, 16.0, 130.0);
    TextDrawAlignment(gTblUI_BtnMix, 2);
    TextDrawColor(gTblUI_BtnMix, 0xF8FAFCFF);
    TextDrawUseBox(gTblUI_BtnMix, 1);
    TextDrawBoxColor(gTblUI_BtnMix, 0x16A34AE6);
    TextDrawSetOutline(gTblUI_BtnMix, 0);
    TextDrawSetShadow(gTblUI_BtnMix, 0);
    TextDrawSetProportional(gTblUI_BtnMix, 1);
    TextDrawSetSelectable(gTblUI_BtnMix, 1);

    gTblUI_GlobalCreated = true;
    return 1;
}

static KajurTableUI_Close(playerid, bool:cancelSelect = true)
{
    if (gTblUI_LabTimer[playerid] != -1) {
        KillTimer(gTblUI_LabTimer[playerid]);
        gTblUI_LabTimer[playerid] = -1;
    }

    new idx = gTblUI_TblIdx[playerid];
    if (idx >= 0 && idx < MAX_KAJUR_TABLES && gKajurTables[idx][tblExists]) {
        gKajurTables[idx][tblBusy] = false;
        if (IsValidDynamicObject(gKajurTables[idx][tblSmokeObj])) {
            DestroyDynamicObject(gKajurTables[idx][tblSmokeObj]);
            gKajurTables[idx][tblSmokeObj] = INVALID_STREAMER_ID;
        }
    }

    if (gTblUI_Open[playerid]) {
        for (new i = 0; i < sizeof(gTblUI_G); i++) TextDrawHideForPlayer(playerid, gTblUI_G[i]);
        TextDrawHideForPlayer(playerid, gTblUI_BtnClose);
        TextDrawHideForPlayer(playerid, gTblUI_BtnHeatUp);
        TextDrawHideForPlayer(playerid, gTblUI_BtnHeatDn);
        TextDrawHideForPlayer(playerid, gTblUI_BtnMix);
    }

    if (gTblUI_Created[playerid]) {
        PlayerTextDrawDestroy(playerid, gTblUI_Title[playerid]);
        PlayerTextDrawDestroy(playerid, gTblUI_Status[playerid]);
        for (new p = 0; p < TUI_PIECES_MAX; p++) {
            PlayerTextDrawDestroy(playerid, gTblUI_Piece[playerid][p]);
            PlayerTextDrawDestroy(playerid, gTblUI_PieceLbl[playerid][p]);
        }
        PlayerTextDrawDestroy(playerid, gTblUI_Target[playerid]);
        PlayerTextDrawDestroy(playerid, gTblUI_TargetLbl[playerid]);
        PlayerTextDrawDestroy(playerid, gTblUI_ProgBar[playerid]);
        PlayerTextDrawDestroy(playerid, gTblUI_HeatTrack[playerid]);
        PlayerTextDrawDestroy(playerid, gTblUI_HeatZone[playerid]);
        PlayerTextDrawDestroy(playerid, gTblUI_HeatFill[playerid]);
        PlayerTextDrawDestroy(playerid, gTblUI_HeatText[playerid]);
        gTblUI_Created[playerid] = false;
    }

    new bool:wasOpen = gTblUI_Open[playerid];
    gTblUI_Open[playerid] = false;
    g_KajurTableUIOpen[playerid] = false;
    gTblUI_TblIdx[playerid] = -1;
    gTblUI_Mode[playerid] = TUI_MODE_NONE;
    gTblUI_Stage[playerid] = 0;
    gTblUI_HeldPiece[playerid] = -1;

    if (wasOpen && IsPlayerConnected(playerid)) {
        if (cancelSelect) CancelSelectTextDraw(playerid);
        TogglePlayerControllable(playerid, 1);
        SetCameraBehindPlayer(playerid);
        ClearAnimations(playerid, 1);
        CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    }
    return 1;
}

static KajurTableUI_SetupPieces(playerid)
{
    // Scatter pieces cleanly in 4 non-overlapping tabletop quadrants so they feel natural!
    static const Float:baseX[4] = { 160.0, 268.0, 174.0, 280.0 };
    static const Float:baseY[4] = { 150.0, 152.0, 224.0, 226.0 };

    new mode = gTblUI_Mode[playerid];
    new stage = gTblUI_Stage[playerid];

    gTblUI_HeldPiece[playerid] = -1;
    gTblUI_PieceInBag[playerid] = 0;

    if (mode == TUI_MODE_LAB_METH && stage == 1) {
        gTblUI_PieceTotal[playerid] = 3;
        gTblUI_PieceModel[playerid][0] = 1650; // Bahan Lab
        gTblUI_PieceModel[playerid][1] = 1950; // Pelarut Lab
        gTblUI_PieceModel[playerid][2] = 1951; // Katalis Lab
        gTblUI_PieceModel[playerid][3] = 19300;
    } else if (mode == TUI_MODE_LAB_METH && stage == 3) {
        gTblUI_PieceTotal[playerid] = 4;
        for (new p = 0; p < 4; p++) gTblUI_PieceModel[playerid][p] = 1575; // Crystal Meth chunks
    } else if (mode == TUI_MODE_LAB_COKE && stage == 1) {
        gTblUI_PieceTotal[playerid] = 4;
        gTblUI_PieceModel[playerid][0] = 859;  // Daun Koka 1
        gTblUI_PieceModel[playerid][1] = 859;  // Daun Koka 2
        gTblUI_PieceModel[playerid][2] = 859;  // Daun Koka 3
        gTblUI_PieceModel[playerid][3] = 1486; // Cairan Ekstrak
    } else {
        // Packing Modes (1=Weed, 2=Meth, 3=Coke) -> 4 scattered raw pieces per pack
        gTblUI_PieceTotal[playerid] = 4;
        new mdl = (mode == TUI_MODE_PACK_WEED) ? 19837 : ((mode == TUI_MODE_PACK_METH) ? 1575 : 1577);
        for (new p = 0; p < 4; p++) gTblUI_PieceModel[playerid][p] = mdl;
    }

    for (new p = 0; p < TUI_PIECES_MAX; p++) {
        gTblUI_PieceUsed[playerid][p] = (p >= gTblUI_PieceTotal[playerid]) ? 1 : 0;

        // Destroy and re-create at jittered tabletop coordinates for fresh scattered feel!
        if (gTblUI_Piece[playerid][p] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gTblUI_Piece[playerid][p]);
            gTblUI_Piece[playerid][p] = PlayerText:INVALID_TEXT_DRAW;
        }
        if (gTblUI_PieceLbl[playerid][p] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gTblUI_PieceLbl[playerid][p]);
            gTblUI_PieceLbl[playerid][p] = PlayerText:INVALID_TEXT_DRAW;
        }

        new Float:px = baseX[p] + float(random(18) - 9);
        new Float:py = baseY[p] + float(random(14) - 7);

        gTblUI_Piece[playerid][p] = CreatePlayerTextDraw(playerid, px, py, "_");
        PlayerTextDrawFont(playerid, gTblUI_Piece[playerid][p], 5);
        PlayerTextDrawTextSize(playerid, gTblUI_Piece[playerid][p], 64.0, 52.0);
        PlayerTextDrawColor(playerid, gTblUI_Piece[playerid][p], 0xFFFFFFFF);
        PlayerTextDrawBackgroundColor(playerid, gTblUI_Piece[playerid][p], 0x12261ACC);
        PlayerTextDrawSetPreviewModel(playerid, gTblUI_Piece[playerid][p], gTblUI_PieceModel[playerid][p]);
        PlayerTextDrawSetPreviewRot(playerid, gTblUI_Piece[playerid][p], -12.0, 0.0, float(random(60) - 30), 1.0);
        PlayerTextDrawSetSelectable(playerid, gTblUI_Piece[playerid][p], 1);

        gTblUI_PieceLbl[playerid][p] = CreatePlayerTextDraw(playerid, px + 32.0, py + 53.0, "_");
        PlayerTextDrawFont(playerid, gTblUI_PieceLbl[playerid][p], 1);
        PlayerTextDrawLetterSize(playerid, gTblUI_PieceLbl[playerid][p], 0.145, 0.70);
        PlayerTextDrawAlignment(playerid, gTblUI_PieceLbl[playerid][p], 2);
        PlayerTextDrawColor(playerid, gTblUI_PieceLbl[playerid][p], 0xDCFCE7FF);
        PlayerTextDrawSetOutline(playerid, gTblUI_PieceLbl[playerid][p], 0);
        PlayerTextDrawSetShadow(playerid, gTblUI_PieceLbl[playerid][p], 0);
        PlayerTextDrawSetProportional(playerid, gTblUI_PieceLbl[playerid][p], 1);
    }
    return 1;
}

static KajurTableUI_Render(playerid)
{
    if (!gTblUI_Open[playerid] || !gTblUI_Created[playerid])
        return 0;

    new mode = gTblUI_Mode[playerid];
    new stage = gTblUI_Stage[playerid];

    // Hide lab stage 2 buttons by default
    TextDrawHideForPlayer(playerid, gTblUI_BtnHeatUp);
    TextDrawHideForPlayer(playerid, gTblUI_BtnHeatDn);
    TextDrawHideForPlayer(playerid, gTblUI_BtnMix);
    PlayerTextDrawHide(playerid, gTblUI_HeatTrack[playerid]);
    PlayerTextDrawHide(playerid, gTblUI_HeatZone[playerid]);
    PlayerTextDrawHide(playerid, gTblUI_HeatFill[playerid]);
    PlayerTextDrawHide(playerid, gTblUI_HeatText[playerid]);

    // Check if we are in Lab Stage 2 (Heat Control OR Cocaine Stir/Press)
    if ((mode == TUI_MODE_LAB_METH || mode == TUI_MODE_LAB_COKE) && stage == 2) {
        // Hide left scattered pieces
        for (new p = 0; p < TUI_PIECES_MAX; p++) {
            PlayerTextDrawHide(playerid, gTblUI_Piece[playerid][p]);
            PlayerTextDrawHide(playerid, gTblUI_PieceLbl[playerid][p]);
        }

        if (mode == TUI_MODE_LAB_METH) {
            PlayerTextDrawSetString(playerid, gTblUI_Title[playerid], "MEJA LAB  ~g~~h~MASAK METH (TAHAP 2/3 - KONTROL SUHU)");
            PlayerTextDrawSetString(playerid, gTblUI_Status[playerid], "Jaga bar SUHU tetap di ~g~ZONA HIJAU (55%-80%) ~w~dengan klik tombol + / - !");

            PlayerTextDrawShow(playerid, gTblUI_HeatTrack[playerid]);
            PlayerTextDrawShow(playerid, gTblUI_HeatZone[playerid]);

            new Float:hw = (TUI_HEAT_MAX_W * float(gTblUI_HeatVal[playerid])) / 100.0;
            if (hw < 2.0) hw = 2.0;
            new hCol = 0x52FF2EFF;
            if (gTblUI_HeatVal[playerid] >= 55 && gTblUI_HeatVal[playerid] <= 80) hCol = 0x22C55EFF;
            else if (gTblUI_HeatVal[playerid] > 80) hCol = 0xEF4444FF;
            PlayerTextDrawTextSize(playerid, gTblUI_HeatFill[playerid], hw, 10.0);
            PlayerTextDrawColor(playerid, gTblUI_HeatFill[playerid], hCol);
            PlayerTextDrawShow(playerid, gTblUI_HeatFill[playerid]);

            new zoneStr[28];
            if (gTblUI_HeatVal[playerid] >= 55 && gTblUI_HeatVal[playerid] <= 80) format(zoneStr, sizeof(zoneStr), "~g~SUHU IDEAL!");
            else if (gTblUI_HeatVal[playerid] > 80) format(zoneStr, sizeof(zoneStr), "~r~TERLALU PANAS!");
            else format(zoneStr, sizeof(zoneStr), "~g~TERLALU DINGIN!");

            PlayerTextDrawSetString(playerid, gTblUI_HeatText[playerid], sprintf("SUHU REAKTOR: ~y~%d%%~n~%s", gTblUI_HeatVal[playerid], zoneStr));
            PlayerTextDrawShow(playerid, gTblUI_HeatText[playerid]);

            TextDrawShowForPlayer(playerid, gTblUI_BtnHeatUp);
            TextDrawShowForPlayer(playerid, gTblUI_BtnHeatDn);

            PlayerTextDrawSetPreviewModel(playerid, gTblUI_Target[playerid], 19835);
            PlayerTextDrawBackgroundColor(playerid, gTblUI_Target[playerid], (gTblUI_HeatVal[playerid] >= 55 && gTblUI_HeatVal[playerid] <= 80) ? 0x16A34A66 : 0xEA580C55);
            PlayerTextDrawSetSelectable(playerid, gTblUI_Target[playerid], 0);
            PlayerTextDrawShow(playerid, gTblUI_Target[playerid]);
            PlayerTextDrawSetString(playerid, gTblUI_TargetLbl[playerid], sprintf("REAKTOR METH~n~~y~PROGRES %d%%", gTblUI_CookProg[playerid]));
            PlayerTextDrawShow(playerid, gTblUI_TargetLbl[playerid]);
        } else {
            PlayerTextDrawSetString(playerid, gTblUI_Title[playerid], "MEJA LAB  ~g~EKSTRAK KOKAIN (TAHAP 2/2 - PERAS)");
            PlayerTextDrawSetString(playerid, gTblUI_Status[playerid], "Klik tombol ~g~ADUK DAN PERAS ~w~berulang kali sampai ekstraksi 100%!");

            PlayerTextDrawSetString(playerid, gTblUI_HeatText[playerid], sprintf("PROGRES EKSTRAK~n~~g~%d%%", gTblUI_CookProg[playerid]));
            PlayerTextDrawShow(playerid, gTblUI_HeatText[playerid]);
            TextDrawShowForPlayer(playerid, gTblUI_BtnMix);

            PlayerTextDrawSetPreviewModel(playerid, gTblUI_Target[playerid], 1577);
            PlayerTextDrawBackgroundColor(playerid, gTblUI_Target[playerid], 0x16A34A55);
            PlayerTextDrawSetSelectable(playerid, gTblUI_Target[playerid], 0);
            PlayerTextDrawShow(playerid, gTblUI_Target[playerid]);
            PlayerTextDrawSetString(playerid, gTblUI_TargetLbl[playerid], sprintf("EKSTRAKTOR~n~~g~%d%%", gTblUI_CookProg[playerid]));
            PlayerTextDrawShow(playerid, gTblUI_TargetLbl[playerid]);
        }

        new Float:pw = (TUI_PROG_MAX_W * float(gTblUI_CookProg[playerid])) / 100.0;
        if (pw < 2.0) pw = 2.0;
        PlayerTextDrawTextSize(playerid, gTblUI_ProgBar[playerid], pw, 5.5);
        PlayerTextDrawColor(playerid, gTblUI_ProgBar[playerid], 0x22C55EFF);
        PlayerTextDrawShow(playerid, gTblUI_ProgBar[playerid]);
        return 1;
    }

    // --- PIECE PICK -> TARGET BAG/REAKTOR MODES ---
    if (mode >= TUI_MODE_PACK_WEED && mode <= TUI_MODE_PACK_COKE) {
        new pname[20];
        if (mode == TUI_MODE_PACK_WEED) pname = "WEED";
        else if (mode == TUI_MODE_PACK_METH) pname = "METH";
        else pname = "COCAINE";
        PlayerTextDrawSetString(playerid, gTblUI_Title[playerid], sprintf("MEJA PACKING  ~g~%s PACK  ~w~(%d / %d SELESAI)", pname, gTblUI_PackDone[playerid], gTblUI_PackGoal[playerid]));
    } else if (mode == TUI_MODE_LAB_METH && stage == 1) {
        PlayerTextDrawSetString(playerid, gTblUI_Title[playerid], "MEJA LAB  ~g~~h~MASAK METH (TAHAP 1/3 - TUANG BAHAN)");
    } else if (mode == TUI_MODE_LAB_METH && stage == 3) {
        PlayerTextDrawSetString(playerid, gTblUI_Title[playerid], "MEJA LAB  ~g~~h~MASAK METH (TAHAP 3/3 - PANEN KRISTAL)");
    } else {
        PlayerTextDrawSetString(playerid, gTblUI_Title[playerid], "MEJA LAB  ~g~EKSTRAK KOKAIN (TAHAP 1/2 - MASUKKAN BAHAN)");
    }

    if (gTblUI_HeldPiece[playerid] != -1) {
        PlayerTextDrawSetString(playerid, gTblUI_Status[playerid], "~g~BAHAN DIPEGANG! ~w~Sekarang klik kotak ~y~TARGET DI KANAN ~w~untuk memasukkan!");
    } else {
        PlayerTextDrawSetString(playerid, gTblUI_Status[playerid], "Klik ~g~~h~BAHAN DI KIRI ~w~untuk mengambil, lalu klik ~y~BAG / TARGET DI KANAN~w~!");
    }

    // Render scattered clickable pieces
    for (new p = 0; p < TUI_PIECES_MAX; p++) {
        if (gTblUI_PieceUsed[playerid][p]) {
            PlayerTextDrawHide(playerid, gTblUI_Piece[playerid][p]);
            PlayerTextDrawHide(playerid, gTblUI_PieceLbl[playerid][p]);
        } else {
            new bool:held = (gTblUI_HeldPiece[playerid] == p);
            PlayerTextDrawBackgroundColor(playerid, gTblUI_Piece[playerid][p], held ? 0x39FF1488 : 0x12261AD8);
            PlayerTextDrawSetSelectable(playerid, gTblUI_Piece[playerid][p], 1);
            PlayerTextDrawShow(playerid, gTblUI_Piece[playerid][p]);

            new lbl[24];
            if (mode == TUI_MODE_LAB_METH && stage == 1) {
                if (p == 0) lbl = "Bahan Lab";
                else if (p == 1) lbl = "Pelarut";
                else lbl = "Katalis";
            } else if (mode == TUI_MODE_LAB_METH && stage == 3) {
                lbl = "Crystal";
            } else if (mode == TUI_MODE_LAB_COKE && stage == 1) {
                lbl = (p == 3) ? "Cairan" : "Daun Koka";
            } else if (mode == TUI_MODE_PACK_WEED) {
                lbl = "Weed Daun";
            } else if (mode == TUI_MODE_PACK_METH) {
                lbl = "Crystal";
            } else {
                lbl = "Kokain";
            }

            PlayerTextDrawSetString(playerid, gTblUI_PieceLbl[playerid][p], held ? "~g~~h~[DIPEGANG]" : lbl);
            PlayerTextDrawShow(playerid, gTblUI_PieceLbl[playerid][p]);
        }
    }

    // Render Right Target Bag / Reaktor
    new targetModel = 1580;
    new tName[28];
    if (mode >= TUI_MODE_PACK_WEED && mode <= TUI_MODE_PACK_COKE) {
        targetModel = (mode == TUI_MODE_PACK_WEED) ? 1578 : ((mode == TUI_MODE_PACK_METH) ? 1579 : 1279);
        format(tName, sizeof(tName), "PLASTIK BAG");
    } else if (mode == TUI_MODE_LAB_METH && stage == 1) {
        targetModel = 19835;
        format(tName, sizeof(tName), "REAKTOR LAB");
    } else if (mode == TUI_MODE_LAB_METH && stage == 3) {
        targetModel = 1579;
        format(tName, sizeof(tName), "TRAY HASIL");
    } else {
        targetModel = 19835;
        format(tName, sizeof(tName), "EKSTRAKTOR");
    }

    PlayerTextDrawSetPreviewModel(playerid, gTblUI_Target[playerid], targetModel);
    PlayerTextDrawBackgroundColor(playerid, gTblUI_Target[playerid], (gTblUI_HeldPiece[playerid] != -1) ? 0x16A34A99 : 0x12261AE0);
    PlayerTextDrawSetSelectable(playerid, gTblUI_Target[playerid], 1);
    PlayerTextDrawShow(playerid, gTblUI_Target[playerid]);

    if (mode >= TUI_MODE_PACK_WEED && mode <= TUI_MODE_PACK_COKE) {
        PlayerTextDrawSetString(playerid, gTblUI_TargetLbl[playerid], sprintf("~g~%s~n~~y~ISI: %d / %d~n~~w~PACK: ~g~~h~%d/%d",
            tName, gTblUI_PieceInBag[playerid], gTblUI_PieceTotal[playerid], gTblUI_PackDone[playerid] + 1, gTblUI_PackGoal[playerid]));
    } else {
        PlayerTextDrawSetString(playerid, gTblUI_TargetLbl[playerid], sprintf("~g~~h~%s~n~~y~%d / %d",
            tName, gTblUI_PieceInBag[playerid], gTblUI_PieceTotal[playerid]));
    }
    PlayerTextDrawShow(playerid, gTblUI_TargetLbl[playerid]);

    new Float:ratio = (gTblUI_PieceTotal[playerid] > 0) ? (float(gTblUI_PieceInBag[playerid]) / float(gTblUI_PieceTotal[playerid])) : 0.0;
    new Float:pw = TUI_PROG_MAX_W * ratio;
    if (pw < 2.0) pw = 2.0;
    PlayerTextDrawTextSize(playerid, gTblUI_ProgBar[playerid], pw, 5.5);
    PlayerTextDrawColor(playerid, gTblUI_ProgBar[playerid], 0x22C55EFF);
    PlayerTextDrawShow(playerid, gTblUI_ProgBar[playerid]);
    return 1;
}

static KajurTableUI_Open(playerid, tblIdx, mode, packGoal = 1)
{
    if (!gTblUI_GlobalCreated) KajurTableUI_CreateGlobal();
    if (gTblUI_Open[playerid]) KajurTableUI_Close(playerid, false);
    if (g_KajurPhoneOpen[playerid]) CallLocalFunction("KajurPhone_ForceClose", "d", playerid);

    g_KajurTableUIOpen[playerid] = true;
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    gKajurTables[tblIdx][tblBusy] = true;
    gTblUI_Open[playerid] = true;
    gTblUI_TblIdx[playerid] = tblIdx;
    gTblUI_Mode[playerid] = mode;
    gTblUI_Stage[playerid] = 1;
    gTblUI_PackGoal[playerid] = packGoal;
    gTblUI_PackDone[playerid] = 0;
    gTblUI_HeatVal[playerid] = 45;
    gTblUI_CookProg[playerid] = 0;

    // Move camera smoothly into Tabletop Scene looking directly at the table!
    new Float:tx = gKajurTables[tblIdx][tblPos][0];
    new Float:ty = gKajurTables[tblIdx][tblPos][1];
    new Float:tz = gKajurTables[tblIdx][tblPos][2];
    new Float:ta = gKajurTables[tblIdx][tblPos][3];

    TogglePlayerControllable(playerid, 0);
    SetPlayerFacingAngle(playerid, ta);
    ApplyAnimation(playerid, "BD_FIRE", "wash_up", 4.1, 1, 0, 0, 0, 0, 1);

    new Float:camX = tx - (1.25 * floatsin(-ta, degrees));
    new Float:camY = ty - (1.25 * floatcos(-ta, degrees));
    SetPlayerCameraPos(playerid, camX, camY, tz + 1.15);
    SetPlayerCameraLookAt(playerid, tx, ty, tz - 0.15);

    // Create dynamic PlayerTDs lazily
    gTblUI_Title[playerid] = CreatePlayerTextDraw(playerid, 150.0, 114.5, "_");
    PlayerTextDrawFont(playerid, gTblUI_Title[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gTblUI_Title[playerid], 0.20, 0.96);
    PlayerTextDrawAlignment(playerid, gTblUI_Title[playerid], 1);
    PlayerTextDrawColor(playerid, gTblUI_Title[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gTblUI_Title[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gTblUI_Title[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gTblUI_Title[playerid], 1);

    gTblUI_Status[playerid] = CreatePlayerTextDraw(playerid, 320.0, 317.0, "_");
    PlayerTextDrawFont(playerid, gTblUI_Status[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gTblUI_Status[playerid], 0.175, 0.86);
    PlayerTextDrawAlignment(playerid, gTblUI_Status[playerid], 2);
    PlayerTextDrawColor(playerid, gTblUI_Status[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gTblUI_Status[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gTblUI_Status[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gTblUI_Status[playerid], 1);

    for (new p = 0; p < TUI_PIECES_MAX; p++) {
        gTblUI_Piece[playerid][p] = PlayerText:INVALID_TEXT_DRAW;
        gTblUI_PieceLbl[playerid][p] = PlayerText:INVALID_TEXT_DRAW;
    }

    gTblUI_Target[playerid] = CreatePlayerTextDraw(playerid, 392.0, 152.0, "_");
    PlayerTextDrawFont(playerid, gTblUI_Target[playerid], 5);
    PlayerTextDrawTextSize(playerid, gTblUI_Target[playerid], 82.0, 74.0);
    PlayerTextDrawColor(playerid, gTblUI_Target[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gTblUI_Target[playerid], 0x12261AE0);
    PlayerTextDrawSetPreviewModel(playerid, gTblUI_Target[playerid], 1580);
    PlayerTextDrawSetPreviewRot(playerid, gTblUI_Target[playerid], -15.0, 0.0, -25.0, 1.0);
    PlayerTextDrawSetSelectable(playerid, gTblUI_Target[playerid], 1);

    gTblUI_TargetLbl[playerid] = CreatePlayerTextDraw(playerid, 433.0, 232.0, "_");
    PlayerTextDrawFont(playerid, gTblUI_TargetLbl[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gTblUI_TargetLbl[playerid], 0.17, 0.84);
    PlayerTextDrawAlignment(playerid, gTblUI_TargetLbl[playerid], 2);
    PlayerTextDrawColor(playerid, gTblUI_TargetLbl[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gTblUI_TargetLbl[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gTblUI_TargetLbl[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gTblUI_TargetLbl[playerid], 1);

    gTblUI_ProgBar[playerid] = CreatePlayerTextDraw(playerid, 385.0, 288.0, "ld_spac:white");
    PlayerTextDrawFont(playerid, gTblUI_ProgBar[playerid], 4);
    PlayerTextDrawTextSize(playerid, gTblUI_ProgBar[playerid], 2.0, 5.5);
    PlayerTextDrawColor(playerid, gTblUI_ProgBar[playerid], 0x22C55EFF);

    // Lab Stage 2 Heat Gauge elements (x=168..348, y=214)
    gTblUI_HeatTrack[playerid] = CreatePlayerTextDraw(playerid, 168.0, 214.0, "ld_spac:white");
    PlayerTextDrawFont(playerid, gTblUI_HeatTrack[playerid], 4);
    PlayerTextDrawTextSize(playerid, gTblUI_HeatTrack[playerid], TUI_HEAT_MAX_W, 10.0);
    PlayerTextDrawColor(playerid, gTblUI_HeatTrack[playerid], 0x12261AFF);

    // Ideal Green Zone Marker (55%..80% -> x = 168 + 0.55*180 = 267, w = 0.25*180 = 45)
    gTblUI_HeatZone[playerid] = CreatePlayerTextDraw(playerid, 267.0, 210.0, "ld_spac:white");
    PlayerTextDrawFont(playerid, gTblUI_HeatZone[playerid], 4);
    PlayerTextDrawTextSize(playerid, gTblUI_HeatZone[playerid], 45.0, 18.0);
    PlayerTextDrawColor(playerid, gTblUI_HeatZone[playerid], 0x22C55E55);

    gTblUI_HeatFill[playerid] = CreatePlayerTextDraw(playerid, 168.0, 214.0, "ld_spac:white");
    PlayerTextDrawFont(playerid, gTblUI_HeatFill[playerid], 4);
    PlayerTextDrawTextSize(playerid, gTblUI_HeatFill[playerid], 50.0, 10.0);
    PlayerTextDrawColor(playerid, gTblUI_HeatFill[playerid], 0x52FF2EFF);

    gTblUI_HeatText[playerid] = CreatePlayerTextDraw(playerid, 258.0, 162.0, "_");
    PlayerTextDrawFont(playerid, gTblUI_HeatText[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gTblUI_HeatText[playerid], 0.22, 1.05);
    PlayerTextDrawAlignment(playerid, gTblUI_HeatText[playerid], 2);
    PlayerTextDrawColor(playerid, gTblUI_HeatText[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gTblUI_HeatText[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gTblUI_HeatText[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gTblUI_HeatText[playerid], 1);

    gTblUI_Created[playerid] = true;

    for (new i = 0; i < sizeof(gTblUI_G); i++) TextDrawShowForPlayer(playerid, gTblUI_G[i]);
    TextDrawShowForPlayer(playerid, gTblUI_BtnClose);
    PlayerTextDrawShow(playerid, gTblUI_Title[playerid]);
    PlayerTextDrawShow(playerid, gTblUI_Status[playerid]);

    KajurTableUI_SetupPieces(playerid);
    KajurTableUI_Render(playerid);
    SelectTextDraw(playerid, 0x39FF14FF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// Live heat-control timer during Meth Lab Stage 2
forward KajurTableUI_HeatTick(playerid);
public KajurTableUI_HeatTick(playerid)
{
    if (!IsPlayerConnected(playerid) || !gTblUI_Open[playerid] || gTblUI_Mode[playerid] != TUI_MODE_LAB_METH || gTblUI_Stage[playerid] != 2) {
        if (gTblUI_LabTimer[playerid] != -1) {
            KillTimer(gTblUI_LabTimer[playerid]);
            gTblUI_LabTimer[playerid] = -1;
        }
        return 0;
    }

    // Natural temperature drift (cools down gently so player must actively manage flame!)
    gTblUI_HeatVal[playerid] -= RandomEx(4, 7);
    if (gTblUI_HeatVal[playerid] < 5) gTblUI_HeatVal[playerid] = 5;

    if (gTblUI_HeatVal[playerid] >= 55 && gTblUI_HeatVal[playerid] <= 80) {
        gTblUI_CookProg[playerid] += 12;
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    } else if (gTblUI_HeatVal[playerid] > 85) {
        gTblUI_CookProg[playerid] += 2;
        PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
    }

    if (gTblUI_CookProg[playerid] >= 100) {
        gTblUI_CookProg[playerid] = 100;
        KillTimer(gTblUI_LabTimer[playerid]);
        gTblUI_LabTimer[playerid] = -1;

        // Advance to Stage 3: Harvest Crystal Meth chunks!
        gTblUI_Stage[playerid] = 3;
        PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
        KajurTableUI_SetupPieces(playerid);
        KajurTableUI_Render(playerid);
        return 1;
    }

    KajurTableUI_Render(playerid);
    return 1;
}

static KajurTableUI_HandleDrop(playerid)
{
    new p = gTblUI_HeldPiece[playerid];
    if (p < 0 || p >= TUI_PIECES_MAX || gTblUI_PieceUsed[playerid][p]) {
        PlayerPlaySound(playerid, 1055, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_INFO, "AMBIL BAHAN DULU", "Klik dulu salah satu bahan di sisi kiri meja!", 2500);
        return 1;
    }

    gTblUI_PieceUsed[playerid][p] = 1;
    gTblUI_HeldPiece[playerid] = -1;
    gTblUI_PieceInBag[playerid]++;
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

    // Trigger short hand motion on character
    ApplyAnimation(playerid, "BD_FIRE", "wash_up", 4.1, 1, 0, 0, 0, 0, 1);

    new mode = gTblUI_Mode[playerid];
    new stage = gTblUI_Stage[playerid];

    // Check if all pieces for current stage/pack are placed into target!
    if (gTblUI_PieceInBag[playerid] >= gTblUI_PieceTotal[playerid]) {
        // --- A. PACKING MODES (Weed / Meth / Cocaine Pack) ---
        if (mode >= TUI_MODE_PACK_WEED && mode <= TUI_MODE_PACK_COKE) {
            new rawName[24], packName[24], packModel;
            if (mode == TUI_MODE_PACK_WEED)      { rawName = "Weed Mentah";  packName = "Weed Pack";    packModel = 1578; }
            else if (mode == TUI_MODE_PACK_METH) { rawName = "Crystal Meth"; packName = "Meth Pack";    packModel = 1579; }
            else                                 { rawName = "Bubuk Kokain"; packName = "Cocaine Pack"; packModel = 1279; }

            if (Inventory_Count(playerid, rawName) < 2 || Inventory_Count(playerid, "Plastik Klip") < 1) {
                SendErrorMessage(playerid, "Bahan habis di tas! Total berhasil dibungkus: %d %s.", gTblUI_PackDone[playerid], packName);
                KajurTableUI_Close(playerid, true);
                return 1;
            }

            Inventory_Remove(playerid, rawName, 2);
            Inventory_Remove(playerid, "Plastik Klip", 1);
            if (Inventory_Add(playerid, packName, packModel, 1) == -1) {
                // Refund if bag full
                new rawMdl = (mode == TUI_MODE_PACK_WEED) ? 19473 : ((mode == TUI_MODE_PACK_METH) ? 1575 : 1577);
                Inventory_Add(playerid, rawName, rawMdl, 2);
                Inventory_Add(playerid, "Plastik Klip", 1580, 1);
                KajurTableUI_Close(playerid, true);
                return 1;
            }

            gTblUI_PackDone[playerid]++;
            PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, sprintf("PACK %d/%d SELESAI", gTblUI_PackDone[playerid], gTblUI_PackGoal[playerid]), sprintf("+1 %s masuk ke Inventory!", packName), 2800);

            if (gTblUI_PackDone[playerid] >= gTblUI_PackGoal[playerid] || Inventory_Count(playerid, rawName) < 2 || Inventory_Count(playerid, "Plastik Klip") < 1) {
                SendServerMessage(playerid, "Packing selesai! Total berhasil membungkus "GREEN"%d %s"WHITE" ke dalam Inventory.", gTblUI_PackDone[playerid], packName);
                KajurTableUI_Close(playerid, true);
                return 1;
            }

            // Spawn next batch of scattered pieces for next pack!
            KajurTableUI_SetupPieces(playerid);
            KajurTableUI_Render(playerid);
            return 1;
        }

        // --- B. LAB METH STAGE 1 -> STAGE 2 (Manual Temperature Control + Smoke!) ---
        if (mode == TUI_MODE_LAB_METH && stage == 1) {
            gTblUI_Stage[playerid] = 2;
            gTblUI_HeatVal[playerid] = 48;
            gTblUI_CookProg[playerid] = 0;

            new idx = gTblUI_TblIdx[playerid];
            if (idx >= 0 && idx < MAX_KAJUR_TABLES && gKajurTables[idx][tblExists] && !IsValidDynamicObject(gKajurTables[idx][tblSmokeObj])) {
                gKajurTables[idx][tblSmokeObj] = CreateDynamicObject(18725, gKajurTables[idx][tblPos][0], gKajurTables[idx][tblPos][1], gKajurTables[idx][tblPos][2] + 0.10, 0.0, 0.0, 0.0, gKajurTables[idx][tblVW], gKajurTables[idx][tblInt], -1, 150.0, 150.0);
                Streamer_Update(playerid);
            }

            PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
            if (gTblUI_LabTimer[playerid] != -1) KillTimer(gTblUI_LabTimer[playerid]);
            gTblUI_LabTimer[playerid] = SetTimerEx("KajurTableUI_HeatTick", 700, true, "d", playerid);
            KajurTableUI_Render(playerid);
            return 1;
        }

        // --- C. LAB METH STAGE 3 COMPLETE -> AWARD CRYSTAL METH! ---
        if (mode == TUI_MODE_LAB_METH && stage == 3) {
            if (Inventory_Count(playerid, "Bahan Lab") < 1 || Inventory_Count(playerid, "Pelarut Lab") < 1 || Inventory_Count(playerid, "Katalis Lab") < 1) {
                SendErrorMessage(playerid, "Bahan Lab kamu tidak mencukupi saat panen.");
                KajurTableUI_Close(playerid, true);
                return 1;
            }
            Inventory_Remove(playerid, "Bahan Lab", 1);
            Inventory_Remove(playerid, "Pelarut Lab", 1);
            Inventory_Remove(playerid, "Katalis Lab", 1);

            new yield = RandomEx(4, 6);
            if (Inventory_Add(playerid, "Crystal Meth", 1575, yield) != -1) {
                PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
                SendCustomMessage(playerid, "MEJA LAB", "Sukses memasak sendiri! Kamu mendapatkan "CYAN"%d Crystal Meth"WHITE". Bungkus di Meja Packing!", yield);
                ShowKajurToast(playerid, TOAST_SUCCESS, "CRYSTAL METH JADI", sprintf("+%d Crystal Meth masuk ke Inventory!", yield), 4000);
            }
            KajurTableUI_Close(playerid, true);
            return 1;
        }

        // --- D. LAB COKE STAGE 1 -> STAGE 2 (Manual Mix & Press) ---
        if (mode == TUI_MODE_LAB_COKE && stage == 1) {
            gTblUI_Stage[playerid] = 2;
            gTblUI_CookProg[playerid] = 0;
            PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
            KajurTableUI_Render(playerid);
            return 1;
        }
    }

    KajurTableUI_Render(playerid);
    return 1;
}

forward KajurTable_OnClickTD(playerid, Text:clickedid);
public KajurTable_OnClickTD(playerid, Text:clickedid)
{
    if (!gTblUI_Open[playerid])
        return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW || clickedid == gTblUI_BtnClose) {
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        KajurTableUI_Close(playerid, (clickedid == gTblUI_BtnClose));
        return 1;
    }

    if (gTblUI_Mode[playerid] == TUI_MODE_LAB_METH && gTblUI_Stage[playerid] == 2) {
        if (clickedid == gTblUI_BtnHeatUp) {
            gTblUI_HeatVal[playerid] += 14;
            if (gTblUI_HeatVal[playerid] > 100) gTblUI_HeatVal[playerid] = 100;
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            KajurTableUI_Render(playerid);
            return 1;
        }
        if (clickedid == gTblUI_BtnHeatDn) {
            gTblUI_HeatVal[playerid] -= 14;
            if (gTblUI_HeatVal[playerid] < 0) gTblUI_HeatVal[playerid] = 0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurTableUI_Render(playerid);
            return 1;
        }
    }

    if (gTblUI_Mode[playerid] == TUI_MODE_LAB_COKE && gTblUI_Stage[playerid] == 2 && clickedid == gTblUI_BtnMix) {
        gTblUI_CookProg[playerid] += 18;
        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        if (gTblUI_CookProg[playerid] >= 100) {
            if (Inventory_Count(playerid, "Daun Koka") < 3 || Inventory_Count(playerid, "Cairan Ekstrak") < 1) {
                SendErrorMessage(playerid, "Bahan Kokain di tas tidak mencukupi.");
                KajurTableUI_Close(playerid, true);
                return 1;
            }
            Inventory_Remove(playerid, "Daun Koka", 3);
            Inventory_Remove(playerid, "Cairan Ekstrak", 1);

            new yield = RandomEx(4, 6);
            if (Inventory_Add(playerid, "Bubuk Kokain", 1577, yield) != -1) {
                PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
                SendCustomMessage(playerid, "MEJA LAB", "Sukses mengekstrak sendiri! Kamu mendapatkan "GREEN"%d Bubuk Kokain"WHITE". Bungkus di Meja Packing!", yield);
                ShowKajurToast(playerid, TOAST_SUCCESS, "BUBUK KOKAIN JADI", sprintf("+%d Bubuk Kokain masuk ke Inventory!", yield), 4000);
            }
            KajurTableUI_Close(playerid, true);
            return 1;
        }
        KajurTableUI_Render(playerid);
        return 1;
    }

    return 1;
}

forward KajurTable_OnClickPTD(playerid, PlayerText:playertextid);
public KajurTable_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gTblUI_Open[playerid])
        return 0;

    // 1. Clicking any scattered piece on left workspace -> Pick up!
    for (new p = 0; p < TUI_PIECES_MAX; p++) {
        if (playertextid == gTblUI_Piece[playerid][p] && !gTblUI_PieceUsed[playerid][p]) {
            gTblUI_HeldPiece[playerid] = p;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurTableUI_Render(playerid);
            return 1;
        }
    }

    // 2. Clicking the Right Target Bag / Reaktor / Tray -> Drop picked piece inside!
    if (playertextid == gTblUI_Target[playerid]) {
        KajurTableUI_HandleDrop(playerid);
        return 1;
    }

    return 0;
}

// --- Table Selection Dialogs ---

Dialog:KajurPackMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new idx = KajurTable_Nearest(playerid, 3.8);
    if (idx == -1 || gKajurTables[idx][tblType] != TABLE_TYPE_PACKING)
        return SendErrorMessage(playerid, "Kamu terlalu jauh dari Meja Packing.");
    if (gKajurTables[idx][tblBusy] || gTblUI_Open[playerid])
        return SendErrorMessage(playerid, "Meja sedang digunakan.");

    new rawName[24];
    if (listitem == 0) rawName = "Weed Mentah";
    else if (listitem == 1) rawName = "Crystal Meth";
    else rawName = "Bubuk Kokain";

    new rawHave = Inventory_Count(playerid, rawName);
    new bagHave = Inventory_Count(playerid, "Plastik Klip");
    new maxPacks = rawHave / 2;
    if (bagHave < maxPacks) maxPacks = bagHave;

    if (maxPacks < 1)
        return SendErrorMessage(playerid, "Bahan kurang! Butuh minimal 2 %s & 1 Plastik Klip per Pack (Kamu punya: %d %s, %d Plastik Klip).", rawName, rawHave, rawName, bagHave);

    gTblUI_PackPendingType[playerid] = listitem + 1;
    Dialog_Show(playerid, KajurPackAmount, DIALOG_STYLE_INPUT, "Meja Packing - Jumlah Pack",
        ""WHITE"Bahan tersedia untuk "GREEN"%s"WHITE":\n- %s: "YELLOW"%d\n"WHITE"- Plastik Klip: "YELLOW"%d\n\n"WHITE"Maksimal bisa bungkus: "CYAN"%d Pack\n\n"WHITE"Masukkan jumlah Pack yang ingin kamu bungkus sendiri (minimal "YELLOW"1"WHITE", bebas sesuai tas):",
        "Mulai Packing", "Batal", rawName, rawName, rawHave, bagHave, maxPacks);
    return 1;
}

Dialog:KajurPackAmount(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new idx = KajurTable_Nearest(playerid, 3.8);
    if (idx == -1 || gKajurTables[idx][tblType] != TABLE_TYPE_PACKING)
        return SendErrorMessage(playerid, "Kamu terlalu jauh dari Meja Packing.");
    if (gKajurTables[idx][tblBusy] || gTblUI_Open[playerid])
        return SendErrorMessage(playerid, "Meja sedang digunakan.");

    new pType = gTblUI_PackPendingType[playerid];
    new rawName[24];
    if (pType == TUI_MODE_PACK_WEED) rawName = "Weed Mentah";
    else if (pType == TUI_MODE_PACK_METH) rawName = "Crystal Meth";
    else rawName = "Bubuk Kokain";

    new maxPacks = Inventory_Count(playerid, rawName) / 2;
    new bags = Inventory_Count(playerid, "Plastik Klip");
    if (bags < maxPacks) maxPacks = bags;

    new want = strval(inputtext);
    if (want < 1 || want > maxPacks)
        return SendErrorMessage(playerid, "Jumlah tidak valid! Masukkan angka antara 1 sampai %d sesuai stok di tasmu.", maxPacks);

    KajurTableUI_Open(playerid, idx, pType, want);
    return 1;
}

Dialog:KajurLabMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new idx = KajurTable_Nearest(playerid, 3.8);
    if (idx == -1 || gKajurTables[idx][tblType] != TABLE_TYPE_LAB)
        return SendErrorMessage(playerid, "Kamu terlalu jauh dari Meja Lab.");
    if (gKajurTables[idx][tblBusy] || gTblUI_Open[playerid])
        return SendErrorMessage(playerid, "Meja Lab sedang dipakai.");

    if (listitem == 0) { // Masak Crystal Meth Manual
        if (Inventory_Count(playerid, "Bahan Lab") < 1 || Inventory_Count(playerid, "Pelarut Lab") < 1 || Inventory_Count(playerid, "Katalis Lab") < 1)
            return SendErrorMessage(playerid, "Bahan kurang! Butuh: 1 Bahan Lab + 1 Pelarut Lab + 1 Katalis Lab (beli di NPC Supplier Gelap [L-ALT]).");

        KajurTableUI_Open(playerid, idx, TUI_MODE_LAB_METH, 1);
    } else { // Ekstrak Bubuk Kokain Manual
        if (Inventory_Count(playerid, "Daun Koka") < 3 || Inventory_Count(playerid, "Cairan Ekstrak") < 1)
            return SendErrorMessage(playerid, "Bahan kurang! Butuh: 3 Daun Koka (/panenkoka) + 1 Cairan Ekstrak (beli di NPC Supplier Gelap [L-ALT]).");

        KajurTableUI_Open(playerid, idx, TUI_MODE_LAB_COKE, 1);
    }
    return 1;
}

// ========================= SUPPLIER NPCs & SHOPS =========================

static KajurSup_SpawnVisual(slot)
{
    if (!gKajurSuppliers[slot][supExists]) return 0;
    if (IsValidDynamicActor(gKajurSuppliers[slot][supActor])) DestroyDynamicActor(gKajurSuppliers[slot][supActor]);
    if (IsValidDynamic3DTextLabel(gKajurSuppliers[slot][supLabel])) DestroyDynamic3DTextLabel(gKajurSuppliers[slot][supLabel]);

    gKajurSuppliers[slot][supActor] = CreateDynamicActor(29, gKajurSuppliers[slot][supPos][0], gKajurSuppliers[slot][supPos][1], gKajurSuppliers[slot][supPos][2], gKajurSuppliers[slot][supPos][3], 1, 100.0, gKajurSuppliers[slot][supVW], gKajurSuppliers[slot][supInt]);
    gKajurSuppliers[slot][supLabel] = CreateDynamic3DTextLabel(
        sprintf("[SUPPLIER GELAP #%d - %s]\n"WHITE"Transaksi Bahan Ilegal & Meja\n"YELLOW"Tekan [L-ALT] "WHITE"untuk bertransaksi", slot, gKajurSuppliers[slot][supName]),
        X11_YELLOW_2, gKajurSuppliers[slot][supPos][0], gKajurSuppliers[slot][supPos][1], gKajurSuppliers[slot][supPos][2] + 1.1,
        9.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, gKajurSuppliers[slot][supVW], gKajurSuppliers[slot][supInt]);
    return 1;
}

static bool:KajurSup_IsNear(playerid)
{
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);
    for (new i = 0; i < MAX_KAJUR_SUPPLIERS; i++) {
        if (gKajurSuppliers[i][supExists] && gKajurSuppliers[i][supInt] == intr && gKajurSuppliers[i][supVW] == vw) {
            if (IsPlayerInRangeOfPoint(playerid, 4.5, gKajurSuppliers[i][supPos][0], gKajurSuppliers[i][supPos][1], gKajurSuppliers[i][supPos][2]))
                return true;
        }
    }
    return false;
}

forward KajurSup_OnLoad();
public KajurSup_OnLoad()
{
    new rows = cache_num_rows();
    if (rows == 0) {
        gKajurSuppliers[0][supExists] = true;
        gKajurSuppliers[0][supSQLID] = 0;
        format(gKajurSuppliers[0][supName], 32, "Black Supplier");
        gKajurSuppliers[0][supPos][0] = 2351.80;
        gKajurSuppliers[0][supPos][1] = -1169.40;
        gKajurSuppliers[0][supPos][2] = 27.97;
        gKajurSuppliers[0][supPos][3] = 180.0;
        gKajurSuppliers[0][supInt] = 0;
        gKajurSuppliers[0][supVW] = 0;
        KajurSup_SpawnVisual(0);
    } else {
        for (new r = 0; r < rows && r < MAX_KAJUR_SUPPLIERS; r++) {
            gKajurSuppliers[r][supExists] = true;
            cache_get_value_int(r, "id", gKajurSuppliers[r][supSQLID]);
            cache_get_value(r, "name", gKajurSuppliers[r][supName], 32);
            cache_get_value_float(r, "x", gKajurSuppliers[r][supPos][0]);
            cache_get_value_float(r, "y", gKajurSuppliers[r][supPos][1]);
            cache_get_value_float(r, "z", gKajurSuppliers[r][supPos][2]);
            cache_get_value_float(r, "a", gKajurSuppliers[r][supPos][3]);
            cache_get_value_int(r, "interior", gKajurSuppliers[r][supInt]);
            cache_get_value_int(r, "vw", gKajurSuppliers[r][supVW]);
            KajurSup_SpawnVisual(r);
        }
    }
    printf("*** [GL:RP Database: Loaded] badside suppliers loaded (%d count).", (rows == 0) ? 1 : rows);
    return 1;
}

Dialog:KajurShopGeneral(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    static const names[][24] = {"Pot Bunga", "Pupuk", "Plastik Klip", "Bottle of Water"};
    static const models[] = {2203, 2060, 1580, 1484};
    static const prices[] = {150, 80, 25, 20};
    static const qtys[] = {1, 2, 5, 2};

    if (listitem < 0 || listitem >= sizeof(prices)) return 1;
    if (GetMoney(playerid) < prices[listitem])
        return SendErrorMessage(playerid, "Uang tunai tidak cukup (butuh $%d).", prices[listitem]);

    if (Inventory_Add(playerid, names[listitem], models[listitem], qtys[listitem]) == -1)
        return 1;

    GiveMoney(playerid, -prices[listitem]);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    SendServerMessage(playerid, "Kamu membeli "YELLOW"%dx %s "WHITE"seharga "GREEN"$%d"WHITE".", qtys[listitem], names[listitem], prices[listitem]);
    ShowKajurToast(playerid, TOAST_SUCCESS, "PEMBELIAN SUKSES", sprintf("+%dx %s (-$%d)", qtys[listitem], names[listitem], prices[listitem]), 3000);
    return 1;
}

Dialog:KajurShopSupplier(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    static const names[][24] = {"Marijuana Seeds", "Bahan Lab", "Pelarut Lab", "Katalis Lab", "Cairan Ekstrak", "Meja Packing", "Meja Lab"};
    static const models[] = {19837, 1650, 1950, 1951, 1486, 2115, 2008};
    static const prices[] = {350, 250, 200, 250, 300, 1500, 3500};
    static const qtys[] = {2, 2, 2, 2, 2, 1, 1};

    if (listitem < 0 || listitem >= sizeof(prices)) return 1;
    if (GetMoney(playerid) < prices[listitem])
        return SendErrorMessage(playerid, "Uang tunai tidak cukup (butuh $%d).", prices[listitem]);

    if (Inventory_Add(playerid, names[listitem], models[listitem], qtys[listitem]) == -1)
        return 1;

    GiveMoney(playerid, -prices[listitem]);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    SendServerMessage(playerid, "Membeli "YELLOW"%dx %s "WHITE"dari Supplier seharga "GREEN"$%d"WHITE".", qtys[listitem], names[listitem], prices[listitem]);
    ShowKajurToast(playerid, TOAST_SUCCESS, "SUPPLIER GELAP", sprintf("+%dx %s (-$%d)", qtys[listitem], names[listitem], prices[listitem]), 3500);
    return 1;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_suppliers` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `name` VARCHAR(32) NOT NULL,\
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `a` FLOAT NOT NULL,\
            `interior` INT(11) NOT NULL DEFAULT 0, `vw` INT(11) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    KajurTableUI_CreateGlobal();

    for (new c = 0; c < sizeof(gCocaSpots); c++) {
        CreateDynamicObject(859, gCocaSpots[c][0], gCocaSpots[c][1], gCocaSpots[c][2] - 0.7, 0.0, 0.0, 0.0, 0, 0, -1, 150.0, 150.0);
        CreateDynamic3DTextLabel("[LADANG DAUN KOKA]\n"WHITE"Ketik "YELLOW"/panenkoka "WHITE"untuk memetik Daun Koka",
            COLOR_GREEN, gCocaSpots[c][0], gCocaSpots[c][1], gCocaSpots[c][2] + 0.4, 15.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0);
    }

    SetTimer("KajurSup_DelayLoad", 2000, false);

    if (gPotGrowTimer != -1) KillTimer(gPotGrowTimer);
    gPotGrowTimer = SetTimer("KajurPot_GrowTick", 10000, true);

    print("[Green Line Module] Drugs, Visible Tables & Interactive Tabletop Minigames loaded.");
    return 1;
}

forward KajurSup_DelayLoad();
public KajurSup_DelayLoad()
{
    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_suppliers`", "KajurSup_OnLoad");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    g_KajurMethBuffUntil[playerid] = 0;
    g_KajurDrugCD[playerid] = 0;
    g_KajurTableUIOpen[playerid] = false;
    gDrugSlowUntil[playerid] = 0;
    gDrugFxTimer[playerid] = -1;
    gDrugSlowTimer[playerid] = -1;
    gCocaHarvestCD[playerid] = 0;

    gTblUI_Open[playerid] = false;
    gTblUI_Created[playerid] = false;
    gTblUI_TblIdx[playerid] = -1;
    gTblUI_Mode[playerid] = TUI_MODE_NONE;
    gTblUI_Stage[playerid] = 0;
    gTblUI_HeldPiece[playerid] = -1;
    gTblUI_LabTimer[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gDrugFxTimer[playerid] != -1) { KillTimer(gDrugFxTimer[playerid]); gDrugFxTimer[playerid] = -1; }
    if (gDrugSlowTimer[playerid] != -1) { KillTimer(gDrugSlowTimer[playerid]); gDrugSlowTimer[playerid] = -1; }
    if (gTblUI_Open[playerid]) KajurTableUI_Close(playerid, false);

    // Safely return any placed portable table back to owner's inventory on disconnect!
    for (new i = 0; i < MAX_KAJUR_TABLES; i++) {
        if (gKajurTables[i][tblExists] && gKajurTables[i][tblOwnerPID] == playerid) {
            new itemName[24], model;
            if (gKajurTables[i][tblType] == TABLE_TYPE_LAB) { itemName = "Meja Lab"; model = 2008; }
            else { itemName = "Meja Packing"; model = 2115; }
            Inventory_Add(playerid, itemName, model, 1);
            KajurTable_Destroy(i);
        }
    }
    return 1;
}

hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    if (gDrugSlowUntil[playerid] > gettime() && GetPlayerState(playerid) == PLAYER_STATE_ONFOOT) {
        if ((newkeys & KEY_JUMP) || (newkeys & KEY_SPRINT)) {
            ApplyAnimation(playerid, "PED", "WALK_player", 4.1, 0, 1, 1, 0, 500, 1);
        }
    }
    return 1;
}

forward KajurDrugs_HasNearby(playerid);
public KajurDrugs_HasNearby(playerid)
{
    if (KajurPot_Nearest(playerid, 2.8) != -1) return 1;
    if (KajurTable_Nearest(playerid, 3.8) != -1) return 2;
    return 0;
}

forward KajurDrugs_TryInteract(playerid);
public KajurDrugs_TryInteract(playerid)
{
    new pid = KajurPot_Nearest(playerid, 2.8);
    if (pid != -1) {
        if (!gKajurPots[pid][potWatered]) {
            cmd_siram(playerid, "");
        } else if (gKajurPots[pid][potGrowSec] >= gKajurPots[pid][potGrowTarget]) {
            cmd_panenpot(playerid, "");
        } else if (!gKajurPots[pid][potFertilized] && Inventory_Count(playerid, "Pupuk") > 0) {
            cmd_pupuk(playerid, "");
        } else {
            new rem = gKajurPots[pid][potGrowTarget] - gKajurPots[pid][potGrowSec];
            if (rem < 0) rem = 0;
            ShowKajurToast(playerid, TOAST_INFO, "POT WEED", sprintf("Sedang tumbuh! Sisa %d mnt %02d dtk (atau beri /pupuk).", rem / 60, rem % 60), 3500);
        }
        return 1;
    }

    if (KajurTable_Nearest(playerid, 3.8) != -1) {
        cmd_meja(playerid, "");
        return 1;
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:tanamweed(playerid, params[])
    return KajurPot_Plant(playerid);

CMD:siram(playerid, params[])
{
    new id = KajurPot_Nearest(playerid);
    if (id == -1) return SendErrorMessage(playerid, "Tidak ada Pot Weed di dekatmu.");
    if (gKajurPots[id][potWatered]) return SendErrorMessage(playerid, "Pot Weed ini sudah disiram!");
    if (Inventory_Count(playerid, "Bottle of Water") < 1)
        return SendErrorMessage(playerid, "Kamu butuh 1 Bottle of Water untuk menyiram! Beli di toko 24/7 (/buy).");

    Inventory_Remove(playerid, "Bottle of Water", 1);
    gKajurPots[id][potWatered] = true;
    KajurPot_RefreshLabel(id);
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1500, 1);
    SendServerMessage(playerid, "Pot Weed #%d berhasil disiram! Tanaman mulai tumbuh (%d menit).", id, gKajurPots[id][potGrowTarget] / 60);
    ShowKajurToast(playerid, TOAST_SUCCESS, "POT DISIRAM", "Tanaman mulai tumbuh! Tambah /pupuk (opsional) agar lebih cepat.", 3500);
    return 1;
}

CMD:pupuk(playerid, params[])
{
    new id = KajurPot_Nearest(playerid);
    if (id == -1) return SendErrorMessage(playerid, "Tidak ada Pot Weed di dekatmu.");
    if (gKajurPots[id][potFertilized]) return SendErrorMessage(playerid, "Pot Weed ini sudah diberi pupuk!");
    if (Inventory_Count(playerid, "Pupuk") < 1)
        return SendErrorMessage(playerid, "Kamu butuh 1 Pupuk! Beli di toko 24/7 (/buy).");

    Inventory_Remove(playerid, "Pupuk", 1);
    gKajurPots[id][potFertilized] = true;
    gKajurPots[id][potGrowTarget] = 360;
    KajurPot_RefreshLabel(id);
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1500, 1);
    SendServerMessage(playerid, "Pupuk diberikan ke Pot #%d! Waktu tumbuh dipercepat jadi 6 menit & hasil panen 8-12g!", id);
    ShowKajurToast(playerid, TOAST_SUCCESS, "PUPUK DIBERIKAN", "Tumbuh lebih cepat (6 mnt) & panen 8-12g Weed Mentah!", 3500);
    return 1;
}

CMD:panenpot(playerid, params[])
{
    new id = KajurPot_Nearest(playerid);
    if (id == -1) return SendErrorMessage(playerid, "Tidak ada Pot Weed di dekatmu.");
    if (!gKajurPots[id][potWatered] || gKajurPots[id][potGrowSec] < gKajurPots[id][potGrowTarget])
        return SendErrorMessage(playerid, "Pot Weed #%d belum siap dipanen!", id);

    new yield = gKajurPots[id][potFertilized] ? RandomEx(8, 12) : RandomEx(4, 6);
    if (Inventory_Add(playerid, "Weed Mentah", 19473, yield) == -1)
        return 1;

    KajurPot_Destroy(id);
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1500, 1);
    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    SendServerMessage(playerid, "Berhasil memanen "GREEN"%d Weed Mentah (Daun)"WHITE"! Bungkus dengan Plastik Klip di "YELLOW"Meja Packing"WHITE".", yield);
    ShowKajurToast(playerid, TOAST_SUCCESS, "PANEN WEED", sprintf("+%d Weed Mentah! Bungkus di Meja Packing.", yield), 4000);
    return 1;
}

CMD:growpot(playerid, params[])
{
    if (CheckAdmin(playerid, 4)) return PermissionError(playerid);
    new id = KajurPot_Nearest(playerid, 5.0);
    if (id == -1) return SendErrorMessage(playerid, "Tidak ada Pot Weed di dekatmu.");
    gKajurPots[id][potWatered] = true;
    gKajurPots[id][potGrowSec] = gKajurPots[id][potGrowTarget];
    if (IsValidDynamicObject(gKajurPots[id][potObjPlant])) {
        MoveDynamicObject(gKajurPots[id][potObjPlant], gKajurPots[id][potPos][0], gKajurPots[id][potPos][1], gKajurPots[id][potPos][2] + 0.15, 2.0);
    }
    KajurPot_RefreshLabel(id);
    SendServerMessage(playerid, "[ADMIN] Pot Weed #%d langsung siap panen (/panenpot).", id);
    return 1;
}

CMD:pasangmeja(playerid, params[])
{
    if (!strcmp(params, "lab", true)) return KajurTable_Place(playerid, TABLE_TYPE_LAB);
    if (!strcmp(params, "packing", true)) return KajurTable_Place(playerid, TABLE_TYPE_PACKING);
    return SendSyntaxMessage(playerid, "/pasangmeja [packing/lab] (atau klik USE Meja di /invgrid)");
}

CMD:meja(playerid, params[])
{
    if (gTblUI_Open[playerid])
        return SendErrorMessage(playerid, "Kamu sedang membuka tampilan meja!");

    new idx = KajurTable_Nearest(playerid, 3.8);
    if (idx == -1)
        return SendErrorMessage(playerid, "Tidak ada Meja Packing atau Meja Lab di dekatmu.");
    if (gKajurTables[idx][tblBusy])
        return SendErrorMessage(playerid, "Meja ini sedang dipakai orang lain.");

    if (gKajurTables[idx][tblType] == TABLE_TYPE_PACKING) {
        new wMax = Inventory_Count(playerid, "Weed Mentah") / 2;
        new mMax = Inventory_Count(playerid, "Crystal Meth") / 2;
        new cMax = Inventory_Count(playerid, "Bubuk Kokain") / 2;
        new bags = Inventory_Count(playerid, "Plastik Klip");
        if (bags < wMax) wMax = bags;
        if (bags < mMax) mMax = bags;
        if (bags < cMax) cMax = bags;

        Dialog_Show(playerid, KajurPackMenu, DIALOG_STYLE_TABLIST_HEADERS, "Meja Packing - Pilih Barang (Manual)",
            "Produk\tSyarat per Pack\tBisa Dibuat\n\
            "GREEN"Weed Pack\t"WHITE"2 Weed Mentah + 1 Klip\t"YELLOW"%d Pack\n\
            "CYAN"Meth Pack\t"WHITE"2 Crystal Meth + 1 Klip\t"YELLOW"%d Pack\n\
            "YELLOW"Cocaine Pack\t"WHITE"2 Bubuk Kokain + 1 Klip\t"YELLOW"%d Pack",
            "Pilih", "Tutup", wMax, mMax, cMax);
    } else {
        Dialog_Show(playerid, KajurLabMenu, DIALOG_STYLE_TABLIST_HEADERS, "Meja Lab Portable - Masak Manual",
            "Proses Lab\tBahan & Hasil\n\
            "CYAN"Masak Crystal Meth (3 Tahap Manual)\t"WHITE"1 Bahan + 1 Pelarut + 1 Katalis -> 4-6 Meth\n\
            "GREEN"Ekstrak Bubuk Kokain (2 Tahap Manual)\t"WHITE"3 Daun Koka + 1 Cairan Ekstrak -> 4-6 Kokain",
            "Mulai", "Tutup");
    }
    return 1;
}

CMD:ambilmeja(playerid, params[])
{
    if (gTblUI_Open[playerid])
        return SendErrorMessage(playerid, "Tutup dulu layar kerja meja (ESC / X)!");

    new idx = KajurTable_Nearest(playerid, 3.8);
    if (idx == -1) return SendErrorMessage(playerid, "Tidak ada meja di dekatmu.");
    if (gKajurTables[idx][tblOwnerCharID] != PlayerData[playerid][pID] && AccountData[playerid][pAdmin] < 4)
        return SendErrorMessage(playerid, "Hanya pemilik meja yang bisa mengambilnya!");
    if (gKajurTables[idx][tblBusy])
        return SendErrorMessage(playerid, "Tunggu proses di meja selesai dulu!");

    new itemName[24], model;
    if (gKajurTables[idx][tblType] == TABLE_TYPE_LAB) { itemName = "Meja Lab"; model = 2008; }
    else { itemName = "Meja Packing"; model = 2115; }

    if (Inventory_Add(playerid, itemName, model, 1) == -1)
        return 1;

    KajurTable_Destroy(idx);
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1200, 1);
    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s melipat %s dan memasukkannya kembali ke dalam tas.", ReturnName(playerid, 0, 1), itemName);
    ShowKajurToast(playerid, TOAST_SUCCESS, "MEJA DIAMBIL", sprintf("%s kembali ke Inventory.", itemName), 3000);
    return 1;
}

CMD:sitameja(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_POLICE || !PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Hanya petugas Polisi (SAPD) On-Duty yang bisa menyita meja ilegal.");

    new idx = KajurTable_Nearest(playerid, 4.0);
    if (idx == -1) return SendErrorMessage(playerid, "Tidak ada meja ilegal di dekatmu.");

    new ownerName[MAX_PLAYER_NAME];
    format(ownerName, sizeof(ownerName), "%s", gKajurTables[idx][tblOwnerName]);
    KajurTable_Destroy(idx);
    SendNearbyMessage(playerid, 15.0, X11_LIGHTBLUE, "* Petugas %s menyita dan memusnahkan meja ilegal milik %s.", ReturnName(playerid, 0, 1), ownerName);
    ShowKajurToast(playerid, TOAST_SUCCESS, "SAPD SITA MEJA", sprintf("Meja ilegal milik %s berhasil dimusnahkan.", ownerName), 4000);
    return 1;
}

CMD:panenkoka(playerid, params[])
{
    if (IsPlayerInAnyVehicle(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Turun dari kendaraan dulu untuk memetik Daun Koka.");

    new bool:near = false;
    for (new c = 0; c < sizeof(gCocaSpots); c++) {
        if (IsPlayerInRangeOfPoint(playerid, 8.0, gCocaSpots[c][0], gCocaSpots[c][1], gCocaSpots[c][2])) {
            near = true;
            break;
        }
    }
    if (!near)
        return SendErrorMessage(playerid, "Kamu tidak berada di Ladang Daun Koka (hutan Back O Beyond / Shady Creeks / Mt. Chiliad)!");

    new now = gettime();
    if (now < gCocaHarvestCD[playerid])
        return SendErrorMessage(playerid, "Tunggu %d detik lagi sebelum memetik Daun Koka lagi.", gCocaHarvestCD[playerid] - now);

    new qty = RandomEx(2, 4);
    if (Inventory_Add(playerid, "Daun Koka", 859, qty) == -1)
        return 1;

    gCocaHarvestCD[playerid] = now + 15;
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1800, 1);
    SendServerMessage(playerid, "Kamu memetik "GREEN"%d Daun Koka"WHITE"! Olah di Meja Lab dengan Cairan Ekstrak.", qty);
    ShowKajurToast(playerid, TOAST_SUCCESS, "DAUN KOKA", sprintf("+%d Daun Koka! Ekstrak di Meja Lab.", qty), 3500);
    return 1;
}

forward KajurSup_TryInteract(playerid);
public KajurSup_TryInteract(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (IsPlayerInAnyVehicle(playerid) || !KajurSup_IsNear(playerid))
        return 0;

    for (new j = 0; j < MAX_GREENZONE; j++) {
        if (IsPlayerInDynamicArea(playerid, GreenZoneArea[j])) {
            SendErrorMessage(playerid, "Transaksi ilegal tidak boleh dilakukan di area Greenzone!");
            return 1;
        }
    }

    if (!PlayerData[playerid][pStory]) {
        SendErrorMessage(playerid, "Kamu butuh Character Story aktif untuk bertransaksi dengan Supplier Gelap!");
        return 1;
    }

    Dialog_Show(playerid, KajurShopSupplier, DIALOG_STYLE_TABLIST_HEADERS, "Supplier Gelap - Bahan & Meja",
        "Barang\tJumlah\tHarga\n\
        "GREEN"Bibit Weed (Marijuana Seeds)\t2 pcs\t"GREEN"$350\n\
        "CYAN"Bahan Lab (Meth)\t2 pcs\t"GREEN"$250\n\
        "CYAN"Pelarut Lab (Meth)\t2 pcs\t"GREEN"$200\n\
        "CYAN"Katalis Lab (Meth)\t2 pcs\t"GREEN"$250\n\
        "YELLOW"Cairan Ekstrak (Kokain)\t2 pcs\t"GREEN"$300\n\
        "WHITE"Meja Packing Portable (5 kg)\t1 unit\t"GREEN"$1,500\n\
        "WHITE"Meja Lab Portable (7.5 kg)\t1 unit\t"GREEN"$3,500",
        "Beli", "Tutup");
    return 1;
}

CMD:belitoko(playerid, params[])
{
    if (CheckAdmin(playerid, 5))
        return SendErrorMessage(playerid, "Command ini khusus Admin! Silakan masuk ke toko 24/7 sungguhan lalu ketik /buy.");

    Dialog_Show(playerid, KajurShopGeneral, DIALOG_STYLE_TABLIST_HEADERS, "[ADMIN] Toko Perlengkapan - Bahan Umum",
        "Item\tJumlah\tHarga\n\
        Pot Bunga (Tanam Weed)\t1 pcs\t"GREEN"$150\n\
        Pupuk Tanaman (Opsional)\t2 pcs\t"GREEN"$80\n\
        Plastik Klip (Packing)\t5 pcs\t"GREEN"$25\n\
        Bottle of Water (Air Siram)\t2 pcs\t"GREEN"$20",
        "Beli", "Tutup");
    return 1;
}

CMD:belibahan(playerid, params[])
{
    if (CheckAdmin(playerid, 5))
        return SendErrorMessage(playerid, "Command ini khusus Admin! Cari NPC Supplier Gelap secara RP (tekan [L-ALT]) atau ikut Contraband Drop (/cekdrop).");

    Dialog_Show(playerid, KajurShopSupplier, DIALOG_STYLE_TABLIST_HEADERS, "[ADMIN] Supplier Gelap - Bahan & Meja",
        "Barang\tJumlah\tHarga\n\
        "GREEN"Bibit Weed (Marijuana Seeds)\t2 pcs\t"GREEN"$350\n\
        "CYAN"Bahan Lab (Meth)\t2 pcs\t"GREEN"$250\n\
        "CYAN"Pelarut Lab (Meth)\t2 pcs\t"GREEN"$200\n\
        "CYAN"Katalis Lab (Meth)\t2 pcs\t"GREEN"$250\n\
        "YELLOW"Cairan Ekstrak (Kokain)\t2 pcs\t"GREEN"$300\n\
        "WHITE"Meja Packing Portable (5 kg)\t1 unit\t"GREEN"$1,500\n\
        "WHITE"Meja Lab Portable (7.5 kg)\t1 unit\t"GREEN"$3,500",
        "Beli", "Tutup");
    return 1;
}

CMD:addsupplier(playerid, params[])
{
    if (CheckAdmin(playerid, 7)) return PermissionError(playerid);

    new name[32];
    if (sscanf(params, "S(Black Supplier)[32]", name))
        return SendSyntaxMessage(playerid, "/addsupplier [nama NPC]");

    new freeSlot = -1;
    for (new i = 0; i < MAX_KAJUR_SUPPLIERS; i++) {
        if (!gKajurSuppliers[i][supExists]) { freeSlot = i; break; }
    }
    if (freeSlot == -1) return SendErrorMessage(playerid, "Slot supplier penuh.");

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);

    gKajurSuppliers[freeSlot][supExists] = true;
    format(gKajurSuppliers[freeSlot][supName], 32, "%s", name);
    gKajurSuppliers[freeSlot][supPos][0] = x;
    gKajurSuppliers[freeSlot][supPos][1] = y;
    gKajurSuppliers[freeSlot][supPos][2] = z;
    gKajurSuppliers[freeSlot][supPos][3] = a;
    gKajurSuppliers[freeSlot][supInt] = GetPlayerInterior(playerid);
    gKajurSuppliers[freeSlot][supVW] = GetPlayerVirtualWorld(playerid);
    KajurSup_SpawnVisual(freeSlot);

    new query[256];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_suppliers` (`name`, `x`, `y`, `z`, `a`, `interior`, `vw`) VALUES ('%e', '%.4f', '%.4f', '%.4f', '%.4f', '%d', '%d')",
        name, x, y, z, a, gKajurSuppliers[freeSlot][supInt], gKajurSuppliers[freeSlot][supVW]);
    mysql_tquery(g_iHandle, query, "KajurSup_OnCreated", "d", freeSlot);

    SendServerMessage(playerid, "NPC Supplier #%d (%s) berhasil dibuat di posisimu!", freeSlot, name);
    return 1;
}

forward KajurSup_OnCreated(slot);
public KajurSup_OnCreated(slot)
{
    gKajurSuppliers[slot][supSQLID] = cache_insert_id();
    return 1;
}

CMD:delsupplier(playerid, params[])
{
    if (CheckAdmin(playerid, 7)) return PermissionError(playerid);
    new slot;
    if (sscanf(params, "d", slot)) return SendSyntaxMessage(playerid, "/delsupplier [id]");
    if (slot < 0 || slot >= MAX_KAJUR_SUPPLIERS || !gKajurSuppliers[slot][supExists])
        return SendErrorMessage(playerid, "Supplier ID %d tidak ditemukan.", slot);

    if (IsValidDynamicActor(gKajurSuppliers[slot][supActor])) DestroyDynamicActor(gKajurSuppliers[slot][supActor]);
    if (IsValidDynamic3DTextLabel(gKajurSuppliers[slot][supLabel])) DestroyDynamic3DTextLabel(gKajurSuppliers[slot][supLabel]);
    if (gKajurSuppliers[slot][supSQLID] > 0) {
        mysql_tquery(g_iHandle, sprintf("DELETE FROM `kajur_suppliers` WHERE `id` = '%d'", gKajurSuppliers[slot][supSQLID]));
    }
    gKajurSuppliers[slot][supExists] = false;
    SendServerMessage(playerid, "Supplier #%d dihapus.", slot);
    return 1;
}
