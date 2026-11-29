/*==============================================================================
    Kajur Roleplay - Faction 3D Visual Equipment & Fleet Suite:
      1. Garasi Kendaraan Dinas (/fveh, /garasidinas) + Dynamic /addfgarasi, /delfgarasi
         (SAPD, SAFD/Medis, Government, SANews — with 3D Painted Vehicle Medallion)
      2. Gudang Senjata LSPD (/armory, /senjatalspd)
         (Rank-gated 3D Weapon & Tactical Vest Medallion + 1-Tap Paket Patroli)
      3. Farmasi Obat Medis SAFD (/farmasi, /obatmedis)
         (3D Medicine Preview: Neladryl, Kratotamax, Lazattavitus, Bandage, Obat Stress)

    Anti-AI-Slop Craftsmanship:
      - Shared Kajur Rounded 3D Chassis + Dynamic Role Accent Ring
      - Zero pipe `|` characters, zero black `~l~` text on dark backgrounds
      - 100% Lazy PlayerTextDraw lifecycle (0 idle PTDs!)
    Developer: hotwill
    Module: modules/kajur/faction_armory_ui.pwn
==============================================================================*/

#if defined _KAJUR_FAC_ARMORY_INC
    #endinput
#endif
#define _KAJUR_FAC_ARMORY_INC

#define KFACUI_MODE_VEH         1
#define KFACUI_MODE_ARMORY      2
#define KFACUI_MODE_PHARMACY    3

#define MAX_KAJUR_FGARAGES      24
#define KFAC_MAX_GLOBAL         36
#define KFAC_ROW_COUNT          5
#define KFAC_ACT_COUNT          3

// Police Armory Take Limits (Resource unlimited, anti-spam cooldown & 30-min quota!)
#define KARM_WINDOW_SEC         1800  // 30 menit rolling window
#define KARM_VEST_CD            300   // 5 menit jeda ambil Vest
#define KARM_VEST_MAX           3     // Maks 3x ambil Vest / 30 menit
#define KARM_WEP_CD             180   // 3 menit jeda ambil Senjata
#define KARM_WEP_MAX            4     // Maks 4x ambil Senjata / 30 menit
#define KARM_PACK_CD            600   // 10 menit jeda Paket Patroli
#define KARM_BAND_CD            180   // 3 menit jeda Bandage P3K

enum E_KAJUR_FGARAGE {
    bool:fgExists,
    fgSqlId,
    fgFacType, // FACTION_POLICE, FACTION_MEDIC, FACTION_GOV, FACTION_NEWS
    fgName[40],
    Float:fgX,
    Float:fgY,
    Float:fgZ,
    Float:fgSX,
    Float:fgSY,
    Float:fgSZ,
    Float:fgSA,
    fgPickup,
    Text3D:fgLabel
};

static gKFG_Data[MAX_KAJUR_FGARAGES][E_KAJUR_FGARAGE];

// Global Shared Rounded Chassis
static Text:gKFac_G[KFAC_MAX_GLOBAL];
static gKFac_GCount = 0;
static Text:gKFac_BtnClose;
static Text:gKFac_RowBtn[KFAC_ROW_COUNT];
static Text:gKFac_ActBtn[KFAC_ACT_COUNT];
static Text:gKFac_BtnPrev;
static Text:gKFac_BtnNext;
static bool:gKFac_GCreated = false;

// Lazy Per-Player Dynamic TextDraws (16 PTDs only while open!)
static PlayerText:gKFac_AccentBar[MAX_PLAYERS];
static PlayerText:gKFac_RingTint[MAX_PLAYERS];
static PlayerText:gKFac_HdrTitle[MAX_PLAYERS];
static PlayerText:gKFac_HdrSub[MAX_PLAYERS];
static PlayerText:gKFac_Spot3D[MAX_PLAYERS];
static PlayerText:gKFac_SpotTitle[MAX_PLAYERS];
static PlayerText:gKFac_SpotBody[MAX_PLAYERS];
static PlayerText:gKFac_RowTxt[MAX_PLAYERS][KFAC_ROW_COUNT];
static PlayerText:gKFac_PageTxt[MAX_PLAYERS];
static PlayerText:gKFac_ActTxt[MAX_PLAYERS][KFAC_ACT_COUNT];

// Per-player runtime state
static gKFac_Mode[MAX_PLAYERS] = {0, ...};
static gKFac_FacType[MAX_PLAYERS] = {0, ...};
static gKFac_GarageIdx[MAX_PLAYERS] = {-1, ...};
static gKFac_Page[MAX_PLAYERS] = {0, ...};
static gKFac_SelRow[MAX_PLAYERS] = {0, ...};
static gKFac_TotalItems[MAX_PLAYERS] = {0, ...};
static gKFac_OpenTick[MAX_PLAYERS] = {0, ...};
static gKFac_DutyVeh[MAX_PLAYERS] = {INVALID_VEHICLE_ID, ...};

// Per-Officer Armory Take Limit State
static gKArm_VestLast[MAX_PLAYERS] = {0, ...};
static gKArm_VestCnt[MAX_PLAYERS] = {0, ...};
static gKArm_VestWin[MAX_PLAYERS] = {0, ...};
static gKArm_WepLast[MAX_PLAYERS] = {0, ...};
static gKArm_WepCnt[MAX_PLAYERS] = {0, ...};
static gKArm_WepWin[MAX_PLAYERS] = {0, ...};
static gKArm_PackLast[MAX_PLAYERS] = {0, ...};
static gKArm_BandLast[MAX_PLAYERS] = {0, ...};
static gKArm_DroneLast[MAX_PLAYERS] = {0, ...};

// ========================= POLICE ARMORY LIMIT VALIDATORS (SHARED WITH /FLOCKER!) =========================

forward KajurArmory_CheckVest(playerid);
public KajurArmory_CheckVest(playerid)
{
    new now = gettime();
    new Float:arm;
    GetPlayerArmour(playerid, arm);
    if (arm >= 95.0) {
        ShowKajurToast(playerid, TOAST_WARNING, "VEST MASIH PENUH", "Armor/Kevlar kamu masih penuh (>= 95%)!", 3500);
        return 0;
    }
    if (now - gKArm_VestWin[playerid] >= KARM_WINDOW_SEC) {
        gKArm_VestWin[playerid] = now;
        gKArm_VestCnt[playerid] = 0;
    }
    if (gKArm_VestCnt[playerid] >= KARM_VEST_MAX) {
        new rem = KARM_WINDOW_SEC - (now - gKArm_VestWin[playerid]);
        ShowKajurToast(playerid, TOAST_ERROR, "LIMIT VEST TERCAPAI",
            sprintf("Limit ambil Vest (%d/%d per 30 mnt) habis! Tunggu %d menit lagi.", KARM_VEST_MAX, KARM_VEST_MAX, (rem / 60) + 1), 4500);
        return 0;
    }
    if (now - gKArm_VestLast[playerid] < KARM_VEST_CD) {
        new rem = KARM_VEST_CD - (now - gKArm_VestLast[playerid]);
        ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN VEST",
            sprintf("Tunggu %d detik lagi sebelum mengambil Kevlar Vest baru!", rem), 3500);
        return 0;
    }
    gKArm_VestLast[playerid] = now;
    gKArm_VestCnt[playerid]++;
    return 1;
}

forward KajurArmory_CheckWeapon(playerid, weaponid);
public KajurArmory_CheckWeapon(playerid, weaponid)
{
    #pragma unused weaponid
    new now = gettime();
    if (now - gKArm_WepWin[playerid] >= KARM_WINDOW_SEC) {
        gKArm_WepWin[playerid] = now;
        gKArm_WepCnt[playerid] = 0;
    }
    if (gKArm_WepCnt[playerid] >= KARM_WEP_MAX) {
        new rem = KARM_WINDOW_SEC - (now - gKArm_WepWin[playerid]);
        ShowKajurToast(playerid, TOAST_ERROR, "LIMIT SENJATA TERCAPAI",
            sprintf("Limit ambil senjata (%d/%d per 30 mnt) habis! Tunggu %d menit lagi.", KARM_WEP_MAX, KARM_WEP_MAX, (rem / 60) + 1), 4500);
        return 0;
    }
    if (now - gKArm_WepLast[playerid] < KARM_WEP_CD) {
        new rem = KARM_WEP_CD - (now - gKArm_WepLast[playerid]);
        ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN SENJATA",
            sprintf("Tunggu %d detik lagi sebelum mengambil senjata dinas lagi!", rem), 3500);
        return 0;
    }
    gKArm_WepLast[playerid] = now;
    gKArm_WepCnt[playerid]++;
    return 1;
}

// ========================= CATALOG DATA TABLES =========================

// 1. Faction Duty Fleet Definitions
static const gPD_VehMdl[8]    = { 596, 597, 598, 599, 523, 427, 490, 560 };
static const gPD_VehRank[8]   = { 1, 1, 1, 2, 2, 3, 4, 4 };
static const gPD_VehCol1[8]   = { 0, 0, 0, 0, 0, 0, 0, 79 };
static const gPD_VehCol2[8]   = { 1, 1, 1, 1, 1, 1, 0, 1 };
static const gPD_VehName[8][24] = {
    "Police Cruiser LS", "Police Cruiser SF", "Police Cruiser LV", "Police Ranger 4x4",
    "HPV-1000 Motor Patroli", "Enforcer SWAT", "FBI Rancher Tactical", "Sultan Unmarked"
};

static const gMD_VehMdl[5]    = { 416, 407, 544, 489, 586 };
static const gMD_VehRank[5]   = { 1, 2, 3, 2, 1 };
static const gMD_VehCol1[5]   = { 1, 3, 3, 1, 3 };
static const gMD_VehCol2[5]   = { 3, 1, 1, 3, 1 };
static const gMD_VehName[5][24] = {
    "Ambulance SAFD", "Firetruck Pemadam", "Firetruck Ladder", "Medic Rancher Rescue", "Wayfarer First Resp"
};

static const gGV_VehMdl[4]    = { 421, 426, 579, 409 };
static const gGV_VehRank[4]   = { 1, 1, 3, 5 };
static const gGV_VehCol1[4]   = { 0, 0, 0, 0 };
static const gGV_VehCol2[4]   = { 0, 0, 0, 0 };
static const gGV_VehName[4][24] = {
    "Washington Sedan GOV", "Premier Operasional", "Huntley Escort VIP", "Stretch Limo Resmi"
};

static const gNW_VehMdl[3]    = { 582, 551, 488 };
static const gNW_VehRank[3]   = { 1, 1, 3 };
static const gNW_VehCol1[3]   = { 1, 1, 1 };
static const gNW_VehCol2[3]   = { 3, 79, 3 };
static const gNW_VehName[3][24] = {
    "Newsvan Liputan", "Merit Press Sedan", "News Maverick Heli"
};

// 2. LSPD Weapon Armory Catalog (11 items — includes Rank 5+ Tactical Drone!)
static const gArm_Name[11][24] = {
    "Nightstick (Pentungan)", "Pepper Spray", "Tazer / Silenced 9mm", "Kevlar Vest 100%", "Bandage P3K (x3)",
    "Desert Eagle .50", "Pump Shotgun 12G", "MP5 Tactical SMG", "M4 Carbine Rifle", "Country Rifle",
    "Tactical Drone Recon"
};
static const gArm_Model[11] = { 334, 365, 347, 19515, 11736, 348, 349, 353, 356, 357, 465 };
static const gArm_WepID[11] = { 3, 41, 23, -1, -2, 24, 25, 29, 31, 33, -3 };
static const gArm_Ammo[11]  = { 1, 500, 120, 100, 3, 140, 60, 240, 250, 60, 1 };
static const gArm_Rank[11]  = { 1, 1, 1, 1, 1, 2, 2, 3, 4, 5, 5 };
static const gArm_Desc[11][36] = {
    "Alat penertiban jarak dekat", "Semprotan gas non-letal", "Pistol tazer standar patroli",
    "Pelindung tubuh anti peluru", "Perban darurat anggota SAPD", "Sidearm standar Officer",
    "Senjata anti-huru-hara 12G", "SMG pasukan khusus / SWAT", "Senapan serbu berat SWAT", "Senapan jarak jauh Marksman",
    "Drone intai SAPD (Rank 5+ /drone)"
};

// 3. SAFD Medical Pharmacy Catalog (6 items)
static const gMed_Name[6][24] = {
    "Neladryl Acetate", "Kratotamax Plus 1.0", "Lazattavitus Extra",
    "Bandage Medis", "Obat Stress", "Paket Lengkap Medis"
};
static const gMed_Model[6] = { 11738, 11738, 11738, 11736, 11738, 11738 };
static const gMed_Desc[6][36] = {
    "Obat resep penyakit Batuk", "Obat resep pusing / Migrain", "Obat resep penurun Demam",
    "Perban luka (+HP pasien)", "Terapi penenang Stress", "+5 Semua Pil & +3 Bandage"
};

// ========================= WORLD ENTITY HELPERS =========================

static KFG_DestroyVisuals(idx)
{
    if (idx < 0 || idx >= MAX_KAJUR_FGARAGES) return 0;
    if (IsValidDynamicPickup(gKFG_Data[idx][fgPickup])) DestroyDynamicPickup(gKFG_Data[idx][fgPickup]);
    if (IsValidDynamic3DTextLabel(gKFG_Data[idx][fgLabel])) DestroyDynamic3DTextLabel(gKFG_Data[idx][fgLabel]);
    gKFG_Data[idx][fgPickup] = -1;
    gKFG_Data[idx][fgLabel] = Text3D:INVALID_3DTEXT_ID;
    return 1;
}

static KFG_CreateVisuals(idx)
{
    if (idx < 0 || idx >= MAX_KAJUR_FGARAGES || !gKFG_Data[idx][fgExists]) return 0;
    KFG_DestroyVisuals(idx);

    new fTag[12], hexCol[10];
    switch (gKFG_Data[idx][fgFacType]) {
        case FACTION_POLICE: { format(fTag, sizeof(fTag), "SAPD");   format(hexCol, sizeof(hexCol), "{39FF14}"); }
        case FACTION_MEDIC:  { format(fTag, sizeof(fTag), "SAFD");   format(hexCol, sizeof(hexCol), "{FB7185}"); }
        case FACTION_GOV:    { format(fTag, sizeof(fTag), "GOV");    format(hexCol, sizeof(hexCol), "{FACC15}"); }
        default:             { format(fTag, sizeof(fTag), "SANEWS"); format(hexCol, sizeof(hexCol), "{C084FC}"); }
    }

    new lbl[160];
    format(lbl, sizeof(lbl), "%s[GARASI DINAS %s #%d]\n{FFFFFF}%s\n{FDE047}Tekan [ALT / N] atau /fveh",
        hexCol, fTag, gKFG_Data[idx][fgSqlId], gKFG_Data[idx][fgName]);

    gKFG_Data[idx][fgPickup] = CreateDynamicPickup(19134, 23, gKFG_Data[idx][fgX], gKFG_Data[idx][fgY], gKFG_Data[idx][fgZ] - 0.15, 0, 0);
    gKFG_Data[idx][fgLabel]  = CreateDynamic3DTextLabel(lbl, 0x52FF2EFF, gKFG_Data[idx][fgX], gKFG_Data[idx][fgY], gKFG_Data[idx][fgZ] + 0.55, 14.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0);
    return 1;
}

stock KajurFacUI_GetNearestGarage(playerid, Float:maxDist = 8.0)
{
    if (!IsPlayerConnected(playerid)) return -1;
    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);

    new best = -1, Float:bd = maxDist;
    for (new i = 0; i < MAX_KAJUR_FGARAGES; i++) {
        if (!gKFG_Data[i][fgExists]) continue;
        new Float:d = VectorSize(px - gKFG_Data[i][fgX], py - gKFG_Data[i][fgY], pz - gKFG_Data[i][fgZ]);
        if (d <= bd) { bd = d; best = i; }
    }
    return best;
}

forward KajurFacUI_HasNear(playerid);
public KajurFacUI_HasNear(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (!KajurTab_IsGoodsideFaction(GetFactionType(playerid)) && AccountData[playerid][pAdmin] < 5) return 0;
    if (!PlayerData[playerid][pOnDuty] && AccountData[playerid][pAdmin] < 5) return 0;
    return (KajurFacUI_GetNearestGarage(playerid, 8.0) != -1) ? 1 : 0;
}

forward KajurFacUI_TryOpenVeh(playerid);
public KajurFacUI_TryOpenVeh(playerid)
{
    return cmd_fveh(playerid, "");
}

stock bool:KajurFacUI_IsNearLocker(playerid)
{
    new fsql = GetFactionSQLID(playerid);
    if (fsql <= 0) return false;
    foreach (new i : Lockers) {
        if (LockerData[i][lFaction] == fsql && IsPlayerInRangeOfPoint(playerid, 8.0, LockerData[i][lPos][0], LockerData[i][lPos][1], LockerData[i][lPos][2])) {
            return true;
        }
    }
    return false;
}

static KFac_DestroyDutyVeh(playerid)
{
    new vid = gKFac_DutyVeh[playerid];
    if (vid != INVALID_VEHICLE_ID && IsValidVehicle(vid)) {
        CoreVehicles[vid][vehTemporary] = false;
        DestroyVehicle(vid);
    }
    gKFac_DutyVeh[playerid] = INVALID_VEHICLE_ID;
    return 1;
}

// ========================= GLOBAL TEXTDRAW CHASSIS =========================

static KFac_AddSpr(Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (gKFac_GCount >= KFAC_MAX_GLOBAL) return -1;
    new idx = gKFac_GCount++;
    gKFac_G[idx] = TextDrawCreate(x, y, tex);
    TextDrawFont(gKFac_G[idx], 4);
    TextDrawTextSize(gKFac_G[idx], w, h);
    TextDrawAlignment(gKFac_G[idx], 1);
    TextDrawColor(gKFac_G[idx], col);
    return idx;
}

static KFac_AddTxt(Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKFac_GCount >= KFAC_MAX_GLOBAL) return -1;
    new idx = gKFac_GCount++;
    gKFac_G[idx] = TextDrawCreate(x, y, txt);
    TextDrawFont(gKFac_G[idx], font);
    TextDrawLetterSize(gKFac_G[idx], lx, ly);
    TextDrawAlignment(gKFac_G[idx], align);
    TextDrawColor(gKFac_G[idx], col);
    TextDrawSetShadow(gKFac_G[idx], 0);
    TextDrawSetOutline(gKFac_G[idx], 0);
    TextDrawSetProportional(gKFac_G[idx], 1);
    return idx;
}

static KFac_CreateGlobal()
{
    if (gKFac_GCreated) return 1;
    gKFac_GCount = 0;

    new const colRim  = 0x0E2B19EE;
    new const colBg   = 0x07120BFA;
    new const colCard = 0x0E2B19EE;

    // Rounded Outer Rim (x=108..532, y=90..382)
    KFac_AddSpr(104.0,  86.0, 24.0, 26.0, "LD_BEAT:chit",  colRim);
    KFac_AddSpr(512.0,  86.0, 24.0, 26.0, "LD_BEAT:chit",  colRim);
    KFac_AddSpr(104.0, 360.0, 24.0, 26.0, "LD_BEAT:chit",  colRim);
    KFac_AddSpr(512.0, 360.0, 24.0, 26.0, "LD_BEAT:chit",  colRim);
    KFac_AddSpr(116.0,  90.0, 408.0, 292.0, "LD_SPAC:white", colRim);
    KFac_AddSpr(108.0,  99.0, 424.0, 274.0, "LD_SPAC:white", colRim);

    // Rounded Midnight-Navy Body
    KFac_AddSpr(107.0,  89.0, 22.0, 24.0, "LD_BEAT:chit",  colBg);
    KFac_AddSpr(511.0,  89.0, 22.0, 24.0, "LD_BEAT:chit",  colBg);
    KFac_AddSpr(107.0, 359.0, 22.0, 24.0, "LD_BEAT:chit",  colBg);
    KFac_AddSpr(511.0, 359.0, 22.0, 24.0, "LD_BEAT:chit",  colBg);
    KFac_AddSpr(118.0,  93.0, 404.0, 286.0, "LD_SPAC:white", colBg);
    KFac_AddSpr(111.0, 101.0, 418.0, 270.0, "LD_SPAC:white", colBg);

    KFac_AddSpr(111.0, 122.0, 418.0,   1.2, "LD_SPAC:white", 0x52FF2E55);

    // Left 3D Spotlight Card + Inner Medallion Pedestal (Outer Glow Ring is dynamic PTD!)
    KFac_AddSpr(120.0, 130.0, 156.0, 238.0, "LD_SPAC:white", colCard);
    KFac_AddSpr(120.0, 130.0, 156.0,   1.5, "LD_SPAC:white", 0x52FF2E55);
    KFac_AddSpr(161.0, 142.0,  74.0,  78.0, "LD_POOL:ball",  0x0E2B19FF);
    KFac_AddSpr(166.0, 147.0,  64.0,  68.0, "LD_POOL:ball",  0x07120BFF);

    // Right List Card
    KFac_AddSpr(284.0, 130.0, 236.0, 238.0, "LD_SPAC:white", colCard);
    KFac_AddSpr(284.0, 130.0, 236.0,  18.0, "LD_SPAC:white", 0x22E61722);
    KFac_AddTxt(292.0, 134.0, "PILIH ITEM / UNIT DINAS", 2, 0.155, 0.78, 1, 0x52FF2EFF);
    KFac_AddSpr(284.0, 322.0, 236.0,   1.0, "LD_SPAC:white", 0x0E2B1977);

    // Floating Close Medallion (X)
    KFac_AddSpr(512.0,  81.0,  24.0,  26.0, "LD_POOL:ball",  0x52FF2ECC);
    gKFac_BtnClose = TextDrawCreate(514.0, 83.2, "LD_POOL:ball");
    TextDrawFont(gKFac_BtnClose, 4);
    TextDrawTextSize(gKFac_BtnClose, 20.0, 21.6);
    TextDrawColor(gKFac_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKFac_BtnClose, 1);
    KFac_AddTxt(524.0,  89.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    for (new r = 0; r < KFAC_ROW_COUNT; r++) {
        new Float:ry = 154.0 + float(r) * 29.0;
        gKFac_RowBtn[r] = TextDrawCreate(290.0, ry, "LD_SPAC:white");
        TextDrawFont(gKFac_RowBtn[r], 4);
        TextDrawTextSize(gKFac_RowBtn[r], 224.0, 24.5);
        TextDrawColor(gKFac_RowBtn[r], 0x07120BE6);
        TextDrawSetSelectable(gKFac_RowBtn[r], 1);
    }

    gKFac_BtnPrev = TextDrawCreate(310.0, 304.0, "< PREV");
    TextDrawFont(gKFac_BtnPrev, 2);
    TextDrawLetterSize(gKFac_BtnPrev, 0.145, 0.72);
    TextDrawTextSize(gKFac_BtnPrev, 14.0, 38.0);
    TextDrawAlignment(gKFac_BtnPrev, 2);
    TextDrawColor(gKFac_BtnPrev, 0xE2E8F0FF);
    TextDrawUseBox(gKFac_BtnPrev, 1);
    TextDrawBoxColor(gKFac_BtnPrev, 0x0E2B19E8);
    TextDrawSetOutline(gKFac_BtnPrev, 0);
    TextDrawSetShadow(gKFac_BtnPrev, 0);
    TextDrawSetProportional(gKFac_BtnPrev, 1);
    TextDrawSetSelectable(gKFac_BtnPrev, 1);

    gKFac_BtnNext = TextDrawCreate(494.0, 304.0, "NEXT >");
    TextDrawFont(gKFac_BtnNext, 2);
    TextDrawLetterSize(gKFac_BtnNext, 0.145, 0.72);
    TextDrawTextSize(gKFac_BtnNext, 14.0, 38.0);
    TextDrawAlignment(gKFac_BtnNext, 2);
    TextDrawColor(gKFac_BtnNext, 0xE2E8F0FF);
    TextDrawUseBox(gKFac_BtnNext, 1);
    TextDrawBoxColor(gKFac_BtnNext, 0x0E2B19E8);
    TextDrawSetOutline(gKFac_BtnNext, 0);
    TextDrawSetShadow(gKFac_BtnNext, 0);
    TextDrawSetProportional(gKFac_BtnNext, 1);
    TextDrawSetSelectable(gKFac_BtnNext, 1);

    static const Float:actX[KFAC_ACT_COUNT] = { 290.0, 366.0, 442.0 };
    static const actCols[KFAC_ACT_COUNT] = { 0x16A34AEE, 0x16B81AEE, 0xDC2626EE };
    for (new a = 0; a < KFAC_ACT_COUNT; a++) {
        gKFac_ActBtn[a] = TextDrawCreate(actX[a], 330.0, "LD_SPAC:white");
        TextDrawFont(gKFac_ActBtn[a], 4);
        TextDrawTextSize(gKFac_ActBtn[a], 72.0, 29.0);
        TextDrawColor(gKFac_ActBtn[a], actCols[a]);
        TextDrawSetSelectable(gKFac_ActBtn[a], 1);
    }

    gKFac_GCreated = true;
    return 1;
}

// ========================= LAZY PTD ALLOC & RENDER =========================

static KFac_AllocPTDs(playerid)
{
    gKFac_AccentBar[playerid] = CreatePlayerTextDraw(playerid, 118.0, 93.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKFac_AccentBar[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKFac_AccentBar[playerid], 404.0, 3.0);
    PlayerTextDrawColor(playerid, gKFac_AccentBar[playerid], 0x22E617FF);

    gKFac_RingTint[playerid] = CreatePlayerTextDraw(playerid, 157.0, 138.0, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKFac_RingTint[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKFac_RingTint[playerid], 82.0, 86.0);
    PlayerTextDrawColor(playerid, gKFac_RingTint[playerid], 0x22E617CC);

    gKFac_HdrTitle[playerid] = CreatePlayerTextDraw(playerid, 122.0, 102.0, "FACTION EQUIPMENT");
    PlayerTextDrawFont(playerid, gKFac_HdrTitle[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKFac_HdrTitle[playerid], 0.21, 0.96);
    PlayerTextDrawColor(playerid, gKFac_HdrTitle[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetShadow(playerid, gKFac_HdrTitle[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKFac_HdrTitle[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKFac_HdrTitle[playerid], 1);

    gKFac_HdrSub[playerid] = CreatePlayerTextDraw(playerid, 504.0, 104.0, "ON-DUTY");
    PlayerTextDrawFont(playerid, gKFac_HdrSub[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKFac_HdrSub[playerid], 0.155, 0.78);
    PlayerTextDrawAlignment(playerid, gKFac_HdrSub[playerid], 3);
    PlayerTextDrawColor(playerid, gKFac_HdrSub[playerid], 0x52FF2EFF);
    PlayerTextDrawSetShadow(playerid, gKFac_HdrSub[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKFac_HdrSub[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKFac_HdrSub[playerid], 1);

    gKFac_Spot3D[playerid] = CreatePlayerTextDraw(playerid, 162.0, 144.0, "_");
    PlayerTextDrawFont(playerid, gKFac_Spot3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKFac_Spot3D[playerid], 72.0, 76.0);
    PlayerTextDrawColor(playerid, gKFac_Spot3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKFac_Spot3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewModel(playerid, gKFac_Spot3D[playerid], 596);
    PlayerTextDrawSetPreviewRot(playerid, gKFac_Spot3D[playerid], -14.0, 0.0, -34.0, 1.02);

    gKFac_SpotTitle[playerid] = CreatePlayerTextDraw(playerid, 198.0, 230.0, "ITEM");
    PlayerTextDrawFont(playerid, gKFac_SpotTitle[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKFac_SpotTitle[playerid], 0.175, 0.86);
    PlayerTextDrawAlignment(playerid, gKFac_SpotTitle[playerid], 2);
    PlayerTextDrawColor(playerid, gKFac_SpotTitle[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetShadow(playerid, gKFac_SpotTitle[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKFac_SpotTitle[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKFac_SpotTitle[playerid], 1);

    gKFac_SpotBody[playerid] = CreatePlayerTextDraw(playerid, 127.0, 247.0, "...");
    PlayerTextDrawFont(playerid, gKFac_SpotBody[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKFac_SpotBody[playerid], 0.152, 0.76);
    PlayerTextDrawTextSize(playerid, gKFac_SpotBody[playerid], 270.0, 120.0);
    PlayerTextDrawColor(playerid, gKFac_SpotBody[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetShadow(playerid, gKFac_SpotBody[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKFac_SpotBody[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKFac_SpotBody[playerid], 1);

    for (new r = 0; r < KFAC_ROW_COUNT; r++) {
        new Float:ry = 161.5 + float(r) * 29.0;
        gKFac_RowTxt[playerid][r] = CreatePlayerTextDraw(playerid, 296.0, ry, "-");
        PlayerTextDrawFont(playerid, gKFac_RowTxt[playerid][r], 1);
        PlayerTextDrawLetterSize(playerid, gKFac_RowTxt[playerid][r], 0.165, 0.82);
        PlayerTextDrawTextSize(playerid, gKFac_RowTxt[playerid][r], 510.0, 20.0);
        PlayerTextDrawColor(playerid, gKFac_RowTxt[playerid][r], 0xF1F5F9EE);
        PlayerTextDrawSetShadow(playerid, gKFac_RowTxt[playerid][r], 0);
        PlayerTextDrawSetOutline(playerid, gKFac_RowTxt[playerid][r], 0);
        PlayerTextDrawSetProportional(playerid, gKFac_RowTxt[playerid][r], 1);
    }

    gKFac_PageTxt[playerid] = CreatePlayerTextDraw(playerid, 402.0, 305.0, "Hal 1 / 1");
    PlayerTextDrawFont(playerid, gKFac_PageTxt[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKFac_PageTxt[playerid], 0.155, 0.76);
    PlayerTextDrawAlignment(playerid, gKFac_PageTxt[playerid], 2);
    PlayerTextDrawColor(playerid, gKFac_PageTxt[playerid], 0xDCFCE7FF);
    PlayerTextDrawSetShadow(playerid, gKFac_PageTxt[playerid], 0);
    PlayerTextDrawSetOutline(playerid, gKFac_PageTxt[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKFac_PageTxt[playerid], 1);

    static const Float:actMidX[KFAC_ACT_COUNT] = { 326.0, 402.0, 478.0 };
    for (new a = 0; a < KFAC_ACT_COUNT; a++) {
        gKFac_ActTxt[playerid][a] = CreatePlayerTextDraw(playerid, actMidX[a], 339.5, "AKSI");
        PlayerTextDrawFont(playerid, gKFac_ActTxt[playerid][a], 2);
        PlayerTextDrawLetterSize(playerid, gKFac_ActTxt[playerid][a], 0.145, 0.76);
        PlayerTextDrawAlignment(playerid, gKFac_ActTxt[playerid][a], 2);
        PlayerTextDrawColor(playerid, gKFac_ActTxt[playerid][a], 0xFFFFFFFF);
        PlayerTextDrawSetShadow(playerid, gKFac_ActTxt[playerid][a], 0);
        PlayerTextDrawSetOutline(playerid, gKFac_ActTxt[playerid][a], 0);
        PlayerTextDrawSetProportional(playerid, gKFac_ActTxt[playerid][a], 1);
    }
    return 1;
}

static KFac_Refresh(playerid)
{
    if (!g_KajurFacUIOpen[playerid]) return 0;

    new mode = gKFac_Mode[playerid];
    new ftype = gKFac_FacType[playerid];
    new myRank = (AccountData[playerid][pAdmin] >= 5) ? 10 : PlayerData[playerid][pFactionRank];

    new accent = 0x22E617FF;
    if (mode == KFACUI_MODE_PHARMACY || ftype == FACTION_MEDIC) accent = 0xF43F5EFF;
    else if (ftype == FACTION_GOV || ftype == FACTION_SAGS) accent = 0xF59E0BFF;
    else if (ftype == FACTION_NEWS) accent = 0xA855F7FF;

    PlayerTextDrawColor(playerid, gKFac_AccentBar[playerid], accent);
    PlayerTextDrawShow(playerid, gKFac_AccentBar[playerid]);
    PlayerTextDrawColor(playerid, gKFac_RingTint[playerid], accent);
    PlayerTextDrawShow(playerid, gKFac_RingTint[playerid]);

    if (mode == KFACUI_MODE_VEH) {
        new total = 0, hdr[36];
        switch (ftype) {
            case FACTION_POLICE: { total = 8; format(hdr, sizeof(hdr), "GARASI DINAS  -  SAPD"); }
            case FACTION_MEDIC:  { total = 5; format(hdr, sizeof(hdr), "GARASI DINAS  -  SAFD"); }
            case FACTION_GOV, FACTION_SAGS: { total = 4; format(hdr, sizeof(hdr), "GARASI DINAS  -  GOVERNMENT"); }
            default:             { total = 3; format(hdr, sizeof(hdr), "GARASI DINAS  -  SANEWS"); }
        }
        gKFac_TotalItems[playerid] = total;
        new maxPage = (total - 1) / KFAC_ROW_COUNT;
        if (gKFac_Page[playerid] > maxPage) gKFac_Page[playerid] = maxPage;
        new start = gKFac_Page[playerid] * KFAC_ROW_COUNT;

        PlayerTextDrawSetString(playerid, gKFac_HdrTitle[playerid], hdr);
        PlayerTextDrawShow(playerid, gKFac_HdrTitle[playerid]);
        PlayerTextDrawSetString(playerid, gKFac_HdrSub[playerid], sprintf("RANK %d  -  %d UNIT", PlayerData[playerid][pFactionRank], total));
        PlayerTextDrawShow(playerid, gKFac_HdrSub[playerid]);

        new shown = 0, selMdl = 596, selCol1 = 0, selCol2 = 1, selRk = 1, selNm[24];
        for (new r = 0; r < KFAC_ROW_COUNT; r++) {
            new idx = start + r;
            if (idx < total) {
                new nm[24], mdl, rk, c1, c2;
                if (ftype == FACTION_POLICE) { format(nm, 24, "%s", gPD_VehName[idx]); mdl = gPD_VehMdl[idx]; rk = gPD_VehRank[idx]; c1 = gPD_VehCol1[idx]; c2 = gPD_VehCol2[idx]; }
                else if (ftype == FACTION_MEDIC) { format(nm, 24, "%s", gMD_VehName[idx]); mdl = gMD_VehMdl[idx]; rk = gMD_VehRank[idx]; c1 = gMD_VehCol1[idx]; c2 = gMD_VehCol2[idx]; }
                else if (ftype == FACTION_GOV || ftype == FACTION_SAGS) { format(nm, 24, "%s", gGV_VehName[idx]); mdl = gGV_VehMdl[idx]; rk = gGV_VehRank[idx]; c1 = gGV_VehCol1[idx]; c2 = gGV_VehCol2[idx]; }
                else { format(nm, 24, "%s", gNW_VehName[idx]); mdl = gNW_VehMdl[idx]; rk = gNW_VehRank[idx]; c1 = gNW_VehCol1[idx]; c2 = gNW_VehCol2[idx]; }

                new bool:sel = (r == gKFac_SelRow[playerid]);
                TextDrawShowForPlayer(playerid, gKFac_RowBtn[r]);
                PlayerTextDrawColor(playerid, gKFac_RowTxt[playerid][r], sel ? 0x52FF2EFF : 0xF1F5F9EE);
                PlayerTextDrawSetString(playerid, gKFac_RowTxt[playerid][r], sprintf("%s%s %s(Min R%d)", sel ? "~g~~h~> " : "", nm, (myRank >= rk) ? "~g~" : "~r~", rk));
                PlayerTextDrawShow(playerid, gKFac_RowTxt[playerid][r]);
                if (sel) { selMdl = mdl; selCol1 = c1; selCol2 = c2; selRk = rk; format(selNm, 24, "%s", nm); }
                shown++;
            } else {
                TextDrawHideForPlayer(playerid, gKFac_RowBtn[r]);
                PlayerTextDrawHide(playerid, gKFac_RowTxt[playerid][r]);
            }
        }

        PlayerTextDrawSetPreviewModel(playerid, gKFac_Spot3D[playerid], selMdl);
        PlayerTextDrawSetPreviewRot(playerid, gKFac_Spot3D[playerid], -14.0, 0.0, -34.0, 1.04);
        PlayerTextDrawSetPreviewVehCol(playerid, gKFac_Spot3D[playerid], selCol1, selCol2);
        PlayerTextDrawShow(playerid, gKFac_Spot3D[playerid]);

        PlayerTextDrawSetString(playerid, gKFac_SpotTitle[playerid], sprintf("~g~~h~%s", selNm));
        PlayerTextDrawShow(playerid, gKFac_SpotTitle[playerid]);
        PlayerTextDrawSetString(playerid, gKFac_SpotBody[playerid],
            sprintf("~w~Model ID: ~y~#%d~n~~w~Min Pangkat: %sRank %d~n~~w~Bensin: ~g~100%% Penuh~n~~w~Unit Aktif: %s~n~~n~~w~Maks 1 unit per petugas!",
                selMdl, (myRank >= selRk) ? "~g~" : "~r~", selRk, (gKFac_DutyVeh[playerid] != INVALID_VEHICLE_ID) ? "~y~ADA" : "~g~BELUM"));
        PlayerTextDrawShow(playerid, gKFac_SpotBody[playerid]);

        PlayerTextDrawSetString(playerid, gKFac_PageTxt[playerid], sprintf("Hal %d / %d", gKFac_Page[playerid] + 1, maxPage + 1));
        PlayerTextDrawShow(playerid, gKFac_PageTxt[playerid]);
        if (maxPage > 0) { TextDrawShowForPlayer(playerid, gKFac_BtnPrev); TextDrawShowForPlayer(playerid, gKFac_BtnNext); }
        else { TextDrawHideForPlayer(playerid, gKFac_BtnPrev); TextDrawHideForPlayer(playerid, gKFac_BtnNext); }

        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][0], "SPAWN UNIT");
        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][1], "REPAIR UNIT");
        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][2], "KEMBALIKAN");
        for (new a = 0; a < KFAC_ACT_COUNT; a++) { TextDrawShowForPlayer(playerid, gKFac_ActBtn[a]); PlayerTextDrawShow(playerid, gKFac_ActTxt[playerid][a]); }
    }
    else if (mode == KFACUI_MODE_ARMORY) {
        new total = 11;
        gKFac_TotalItems[playerid] = total;
        new maxPage = (total - 1) / KFAC_ROW_COUNT;
        if (gKFac_Page[playerid] > maxPage) gKFac_Page[playerid] = maxPage;
        new start = gKFac_Page[playerid] * KFAC_ROW_COUNT;

        PlayerTextDrawSetString(playerid, gKFac_HdrTitle[playerid], "ARMORY SENJATA  -  SAPD");
        PlayerTextDrawShow(playerid, gKFac_HdrTitle[playerid]);
        PlayerTextDrawSetString(playerid, gKFac_HdrSub[playerid], sprintf("RANK %d  -  11 PERALATAN", PlayerData[playerid][pFactionRank]));
        PlayerTextDrawShow(playerid, gKFac_HdrSub[playerid]);

        new shown = 0;
        for (new r = 0; r < KFAC_ROW_COUNT; r++) {
            new idx = start + r;
            if (idx < total) {
                new bool:sel = (r == gKFac_SelRow[playerid]);
                TextDrawShowForPlayer(playerid, gKFac_RowBtn[r]);
                PlayerTextDrawColor(playerid, gKFac_RowTxt[playerid][r], sel ? 0x52FF2EFF : 0xF1F5F9EE);
                PlayerTextDrawSetString(playerid, gKFac_RowTxt[playerid][r],
                    sprintf("%s%s %s(R%d+)", sel ? "~g~~h~> " : "", gArm_Name[idx], (myRank >= gArm_Rank[idx]) ? "~g~" : "~r~", gArm_Rank[idx]));
                PlayerTextDrawShow(playerid, gKFac_RowTxt[playerid][r]);
                shown++;
            } else {
                TextDrawHideForPlayer(playerid, gKFac_RowBtn[r]);
                PlayerTextDrawHide(playerid, gKFac_RowTxt[playerid][r]);
            }
        }
        if (gKFac_SelRow[playerid] >= shown) gKFac_SelRow[playerid] = 0;
        new si = start + gKFac_SelRow[playerid];

        PlayerTextDrawSetPreviewModel(playerid, gKFac_Spot3D[playerid], gArm_Model[si]);
        PlayerTextDrawSetPreviewRot(playerid, gKFac_Spot3D[playerid], -12.0, 0.0, -32.0, 0.96);
        PlayerTextDrawShow(playerid, gKFac_Spot3D[playerid]);

        new now = gettime();
        new wRem = (now - gKArm_WepWin[playerid] >= KARM_WINDOW_SEC) ? KARM_WEP_MAX : (KARM_WEP_MAX - gKArm_WepCnt[playerid]);
        new vRem = (now - gKArm_VestWin[playerid] >= KARM_WINDOW_SEC) ? KARM_VEST_MAX : (KARM_VEST_MAX - gKArm_VestCnt[playerid]);
        if (wRem < 0) wRem = 0;
        if (vRem < 0) vRem = 0;

        PlayerTextDrawSetString(playerid, gKFac_SpotTitle[playerid], sprintf("~g~~h~%s", gArm_Name[si]));
        PlayerTextDrawShow(playerid, gKFac_SpotTitle[playerid]);
        PlayerTextDrawSetString(playerid, gKFac_SpotBody[playerid],
            sprintf("~w~Min Pangkat: %sRank %d~n~~w~Ammo / Qty: ~y~%d~n~~w~Kuota 30m Senjata: ~g~%d/%d~n~~w~Kuota 30m Vest: ~g~~h~%d/%d~n~~w~Info: ~w~%s",
                (myRank >= gArm_Rank[si]) ? "~g~" : "~r~", gArm_Rank[si], gArm_Ammo[si],
                wRem, KARM_WEP_MAX, vRem, KARM_VEST_MAX, gArm_Desc[si]));
        PlayerTextDrawShow(playerid, gKFac_SpotBody[playerid]);

        PlayerTextDrawSetString(playerid, gKFac_PageTxt[playerid], sprintf("Hal %d / %d", gKFac_Page[playerid] + 1, maxPage + 1));
        PlayerTextDrawShow(playerid, gKFac_PageTxt[playerid]);
        TextDrawShowForPlayer(playerid, gKFac_BtnPrev);
        TextDrawShowForPlayer(playerid, gKFac_BtnNext);

        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][0], "AMBIL ITEM");
        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][1], "PAKET PATROLI");
        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][2], "TUTUP");
        for (new a = 0; a < KFAC_ACT_COUNT; a++) { TextDrawShowForPlayer(playerid, gKFac_ActBtn[a]); PlayerTextDrawShow(playerid, gKFac_ActTxt[playerid][a]); }
    }
    else if (mode == KFACUI_MODE_PHARMACY) {
        new total = 6;
        gKFac_TotalItems[playerid] = total;
        new maxPage = (total - 1) / KFAC_ROW_COUNT;
        if (gKFac_Page[playerid] > maxPage) gKFac_Page[playerid] = maxPage;
        new start = gKFac_Page[playerid] * KFAC_ROW_COUNT;

        PlayerTextDrawSetString(playerid, gKFac_HdrTitle[playerid], "FARMASI OBAT  -  SAFD MEDIS");
        PlayerTextDrawShow(playerid, gKFac_HdrTitle[playerid]);
        PlayerTextDrawSetString(playerid, gKFac_HdrSub[playerid], "GUDANG RESEP RS");
        PlayerTextDrawShow(playerid, gKFac_HdrSub[playerid]);

        new shown = 0;
        for (new r = 0; r < KFAC_ROW_COUNT; r++) {
            new idx = start + r;
            if (idx < total) {
                new bool:sel = (r == gKFac_SelRow[playerid]);
                new curOwned = 0;
                if (idx == 0) curOwned = PlayerData[playerid][pCoughPills];
                else if (idx == 1) curOwned = PlayerData[playerid][pMigrainPills];
                else if (idx == 2) curOwned = PlayerData[playerid][pFiverPills];

                TextDrawShowForPlayer(playerid, gKFac_RowBtn[r]);
                PlayerTextDrawColor(playerid, gKFac_RowTxt[playerid][r], sel ? 0xFB7185FF : 0xF1F5F9EE);
                if (idx <= 2) {
                    PlayerTextDrawSetString(playerid, gKFac_RowTxt[playerid][r], sprintf("%s%s (~g~%d~w~)", sel ? "~r~> " : "", gMed_Name[idx], curOwned));
                } else {
                    PlayerTextDrawSetString(playerid, gKFac_RowTxt[playerid][r], sprintf("%s%s", sel ? "~r~> " : "", gMed_Name[idx]));
                }
                PlayerTextDrawShow(playerid, gKFac_RowTxt[playerid][r]);
                shown++;
            } else {
                TextDrawHideForPlayer(playerid, gKFac_RowBtn[r]);
                PlayerTextDrawHide(playerid, gKFac_RowTxt[playerid][r]);
            }
        }
        if (gKFac_SelRow[playerid] >= shown) gKFac_SelRow[playerid] = 0;
        new si = start + gKFac_SelRow[playerid];

        PlayerTextDrawSetPreviewModel(playerid, gKFac_Spot3D[playerid], gMed_Model[si]);
        PlayerTextDrawSetPreviewRot(playerid, gKFac_Spot3D[playerid], -14.0, 0.0, -28.0, 0.96);
        PlayerTextDrawShow(playerid, gKFac_Spot3D[playerid]);

        PlayerTextDrawSetString(playerid, gKFac_SpotTitle[playerid], sprintf("~r~%s", gMed_Name[si]));
        PlayerTextDrawShow(playerid, gKFac_SpotTitle[playerid]);
        PlayerTextDrawSetString(playerid, gKFac_SpotBody[playerid],
            sprintf("~w~Kegunaan: ~y~%s~n~~n~~w~Stok Kamu Sekarang:~n~~w~Batuk: ~g~%d  ~w~Migrain: ~g~%d~n~~w~Demam: ~g~%d",
                gMed_Desc[si], PlayerData[playerid][pCoughPills], PlayerData[playerid][pMigrainPills], PlayerData[playerid][pFiverPills]));
        PlayerTextDrawShow(playerid, gKFac_SpotBody[playerid]);

        PlayerTextDrawSetString(playerid, gKFac_PageTxt[playerid], sprintf("Hal %d / %d", gKFac_Page[playerid] + 1, maxPage + 1));
        PlayerTextDrawShow(playerid, gKFac_PageTxt[playerid]);
        TextDrawShowForPlayer(playerid, gKFac_BtnPrev);
        TextDrawShowForPlayer(playerid, gKFac_BtnNext);

        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][0], "AMBIL +1");
        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][1], "AMBIL +5");
        PlayerTextDrawSetString(playerid, gKFac_ActTxt[playerid][2], "TUTUP");
        for (new a = 0; a < KFAC_ACT_COUNT; a++) { TextDrawShowForPlayer(playerid, gKFac_ActBtn[a]); PlayerTextDrawShow(playerid, gKFac_ActTxt[playerid][a]); }
    }
    return 1;
}

// ========================= OPEN & CLOSE LIFECYCLE =========================

forward KajurFacUI_Close(playerid, bool:cancelSelect);
public KajurFacUI_Close(playerid, bool:cancelSelect)
{
    if (!g_KajurFacUIOpen[playerid]) return 0;

    for (new i = 0; i < gKFac_GCount; i++) TextDrawHideForPlayer(playerid, gKFac_G[i]);
    TextDrawHideForPlayer(playerid, gKFac_BtnClose);
    TextDrawHideForPlayer(playerid, gKFac_BtnPrev);
    TextDrawHideForPlayer(playerid, gKFac_BtnNext);
    for (new r = 0; r < KFAC_ROW_COUNT; r++) TextDrawHideForPlayer(playerid, gKFac_RowBtn[r]);
    for (new a = 0; a < KFAC_ACT_COUNT; a++) TextDrawHideForPlayer(playerid, gKFac_ActBtn[a]);

    if (gKFac_AccentBar[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_AccentBar[playerid]); gKFac_AccentBar[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFac_RingTint[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_RingTint[playerid]);  gKFac_RingTint[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFac_HdrTitle[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_HdrTitle[playerid]);  gKFac_HdrTitle[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFac_HdrSub[playerid]    != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_HdrSub[playerid]);    gKFac_HdrSub[playerid]    = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFac_Spot3D[playerid]    != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_Spot3D[playerid]);    gKFac_Spot3D[playerid]    = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFac_SpotTitle[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_SpotTitle[playerid]); gKFac_SpotTitle[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFac_SpotBody[playerid]  != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_SpotBody[playerid]);  gKFac_SpotBody[playerid]  = PlayerText:INVALID_TEXT_DRAW; }
    if (gKFac_PageTxt[playerid]   != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_PageTxt[playerid]);   gKFac_PageTxt[playerid]   = PlayerText:INVALID_TEXT_DRAW; }
    for (new r = 0; r < KFAC_ROW_COUNT; r++) {
        if (gKFac_RowTxt[playerid][r] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_RowTxt[playerid][r]); gKFac_RowTxt[playerid][r] = PlayerText:INVALID_TEXT_DRAW; }
    }
    for (new a = 0; a < KFAC_ACT_COUNT; a++) {
        if (gKFac_ActTxt[playerid][a] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKFac_ActTxt[playerid][a]); gKFac_ActTxt[playerid][a] = PlayerText:INVALID_TEXT_DRAW; }
    }

    g_KajurFacUIOpen[playerid] = false;
    gKFac_Mode[playerid] = 0;
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurFacUI_Open(playerid, mode, facType, garageIdx);
public KajurFacUI_Open(playerid, mode, facType, garageIdx)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid)) return 0;
    if (!gKFac_GCreated) KFac_CreateGlobal();

    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 11);
    if (g_KajurFacUIOpen[playerid]) KajurFacUI_Close(playerid, false);

    g_KajurFacUIOpen[playerid] = true;
    gKFac_Mode[playerid] = mode;
    gKFac_FacType[playerid] = facType;
    gKFac_GarageIdx[playerid] = garageIdx;
    gKFac_Page[playerid] = 0;
    gKFac_SelRow[playerid] = 0;
    gKFac_OpenTick[playerid] = GetTickCount();

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gKFac_GCount; i++) TextDrawShowForPlayer(playerid, gKFac_G[i]);
    TextDrawShowForPlayer(playerid, gKFac_BtnClose);

    KFac_AllocPTDs(playerid);
    KFac_Refresh(playerid);

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= CLICK HANDLER =========================

forward KajurFacUI_OnClickTD(playerid, Text:clickedid);
public KajurFacUI_OnClickTD(playerid, Text:clickedid)
{
    if (!g_KajurFacUIOpen[playerid]) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKFac_OpenTick[playerid] < 350) return 1;
        KajurFacUI_Close(playerid, false);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }
    if (clickedid == gKFac_BtnClose) {
        KajurFacUI_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    for (new r = 0; r < KFAC_ROW_COUNT; r++) {
        if (clickedid == gKFac_RowBtn[r]) {
            new idx = gKFac_Page[playerid] * KFAC_ROW_COUNT + r;
            if (idx < gKFac_TotalItems[playerid]) {
                gKFac_SelRow[playerid] = r;
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                KFac_Refresh(playerid);
            }
            return 1;
        }
    }

    if (clickedid == gKFac_BtnPrev) {
        if (gKFac_Page[playerid] > 0) {
            gKFac_Page[playerid]--;
            gKFac_SelRow[playerid] = 0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KFac_Refresh(playerid);
        }
        return 1;
    }
    if (clickedid == gKFac_BtnNext) {
        new maxPage = (gKFac_TotalItems[playerid] > 0) ? ((gKFac_TotalItems[playerid] - 1) / KFAC_ROW_COUNT) : 0;
        if (gKFac_Page[playerid] < maxPage) {
            gKFac_Page[playerid]++;
            gKFac_SelRow[playerid] = 0;
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KFac_Refresh(playerid);
        }
        return 1;
    }

    new mode = gKFac_Mode[playerid];
    new si = gKFac_Page[playerid] * KFAC_ROW_COUNT + gKFac_SelRow[playerid];
    new myRank = (AccountData[playerid][pAdmin] >= 5) ? 10 : PlayerData[playerid][pFactionRank];

    // --- MODE 1: FACTION DUTY VEHICLES ---
    if (mode == KFACUI_MODE_VEH) {
        if (clickedid == gKFac_ActBtn[0]) { // SPAWN UNIT
            new ftype = gKFac_FacType[playerid];
            new mdl = 596, rk = 1, c1 = 0, c2 = 1, nm[24], plate[16], siren = 0;

            if (ftype == FACTION_POLICE && si < 8) {
                mdl = gPD_VehMdl[si]; rk = gPD_VehRank[si]; c1 = gPD_VehCol1[si]; c2 = gPD_VehCol2[si];
                format(nm, 24, "%s", gPD_VehName[si]); format(plate, 16, "SAPD-%02d", playerid + 1); siren = 1;
            } else if (ftype == FACTION_MEDIC && si < 5) {
                mdl = gMD_VehMdl[si]; rk = gMD_VehRank[si]; c1 = gMD_VehCol1[si]; c2 = gMD_VehCol2[si];
                format(nm, 24, "%s", gMD_VehName[si]); format(plate, 16, "SAFD-%02d", playerid + 1); siren = 1;
            } else if ((ftype == FACTION_GOV || ftype == FACTION_SAGS) && si < 4) {
                mdl = gGV_VehMdl[si]; rk = gGV_VehRank[si]; c1 = gGV_VehCol1[si]; c2 = gGV_VehCol2[si];
                format(nm, 24, "%s", gGV_VehName[si]); format(plate, 16, "GOV-%02d", playerid + 1);
            } else if (si < 3) {
                mdl = gNW_VehMdl[si]; rk = gNW_VehRank[si]; c1 = gNW_VehCol1[si]; c2 = gNW_VehCol2[si];
                format(nm, 24, "%s", gNW_VehName[si]); format(plate, 16, "NEWS-%02d", playerid + 1);
            } else return 1;

            if (myRank < rk)
                return ShowKajurToast(playerid, TOAST_ERROR, "PANGKAT KURANG", sprintf("Unit %s membutuhkan minimal Rank %d!", nm, rk), 3500);

            KFac_DestroyDutyVeh(playerid);

            new Float:sx, Float:sy, Float:sz, Float:sa;
            new gi = gKFac_GarageIdx[playerid];
            if (gi >= 0 && gi < MAX_KAJUR_FGARAGES && gKFG_Data[gi][fgExists]) {
                sx = gKFG_Data[gi][fgSX]; sy = gKFG_Data[gi][fgSY]; sz = gKFG_Data[gi][fgSZ]; sa = gKFG_Data[gi][fgSA];
            } else {
                GetPlayerPos(playerid, sx, sy, sz);
                GetPlayerFacingAngle(playerid, sa);
                sx += 3.5 * floatsin(-sa, degrees);
                sy += 3.5 * floatcos(-sa, degrees);
            }

            new vid = CreateVehicle(mdl, sx, sy, sz + 0.35, sa, c1, c2, -1, siren);
            if (IsValidVehicle(vid)) {
                LinkVehicleToInterior(vid, GetPlayerInterior(playerid));
                SetVehicleVirtualWorld(vid, GetPlayerVirtualWorld(playerid));
                SetVehicleNumberPlate(vid, plate);
                CoreVehicles[vid][vehTemporary] = true;
                CoreVehicles[vid][vehFuel] = 100.0;
                gKFac_DutyVeh[playerid] = vid;
                PutPlayerInVehicle(playerid, vid, 0);
                PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                ShowKajurToast(playerid, TOAST_SUCCESS, "UNIT DINAS SIAP", sprintf("%s (%s) berhasil di-spawn!", nm, plate), 4000);
                KajurFacUI_Close(playerid, true);
            }
            return 1;
        }
        if (clickedid == gKFac_ActBtn[1]) { // REPAIR UNIT
            new vid = gKFac_DutyVeh[playerid];
            if (vid == INVALID_VEHICLE_ID || !IsValidVehicle(vid))
                return ShowKajurToast(playerid, TOAST_WARNING, "BELUM ADA UNIT", "Kamu belum mengeluarkan kendaraan dinas!", 3500);
            RepairVehicle(vid);
            SetVehicleHealth(vid, 1000.0);
            CoreVehicles[vid][vehFuel] = 100.0;
            PlayerPlaySound(playerid, 1133, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "UNIT DIPERBAIKI", "Kendaraan dinas diperbaiki & bensin 100%!", 3500);
            return 1;
        }
        if (clickedid == gKFac_ActBtn[2]) { // KEMBALIKAN
            if (gKFac_DutyVeh[playerid] == INVALID_VEHICLE_ID)
                return ShowKajurToast(playerid, TOAST_INFO, "TIDAK ADA UNIT", "Tidak ada kendaraan dinas aktif milikmu.", 3000);
            KFac_DestroyDutyVeh(playerid);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_INFO, "UNIT DIKEMBALIKAN", "Kendaraan dinas telah dikembalikan ke garasi.", 3500);
            KFac_Refresh(playerid);
            return 1;
        }
        return 1;
    }

    // --- MODE 2: LSPD WEAPON ARMORY (WITH ANTI-SPAM LIMITS & FULL CARRY RIGHT) ---
    if (mode == KFACUI_MODE_ARMORY) {
        if (clickedid == gKFac_ActBtn[0] && si < 11) { // AMBIL ITEM
            if (myRank < gArm_Rank[si])
                return ShowKajurToast(playerid, TOAST_ERROR, "PANGKAT KURANG", sprintf("%s membutuhkan minimal Rank %d SAPD!", gArm_Name[si], gArm_Rank[si]), 3500);

            new wid = gArm_WepID[si];
            if (wid == -1) {
                if (!KajurArmory_CheckVest(playerid)) return 1;
                SetPlayerArmour(playerid, 100.0);
                ShowKajurToast(playerid, TOAST_SUCCESS, "ARMOR PENUH", sprintf("Kevlar Vest 100%% terpasang! (Kuota 30m: %d/%d)", gKArm_VestCnt[playerid], KARM_VEST_MAX), 3500);
            } else if (wid == -2) {
                new now = gettime();
                if (Inventory_Count(playerid, "Bandage") >= 6)
                    return ShowKajurToast(playerid, TOAST_WARNING, "STOK PENUH", "Kamu sudah membawa maksimal 6 Bandage P3K!", 3500);
                if (now - gKArm_BandLast[playerid] < KARM_BAND_CD)
                    return ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN P3K", sprintf("Tunggu %d detik lagi untuk ambil Bandage P3K!", KARM_BAND_CD - (now - gKArm_BandLast[playerid])), 3500);
                if (Inventory_Add(playerid, "Bandage", 11736, 3) == -1) return 1;
                gKArm_BandLast[playerid] = now;
                ShowKajurToast(playerid, TOAST_SUCCESS, "P3K DITERIMA", "+3x Bandage P3K masuk inventory!", 3500);
            } else if (wid == -3) {
                new now = gettime();
                if (Inventory_Count(playerid, "Tactical Drone") >= 1)
                    return ShowKajurToast(playerid, TOAST_WARNING, "SUDAH BAWA DRONE", "Kamu sudah membawa 1x Tactical Drone di tas! Gunakan /drone.", 3500);
                if (now - gKArm_DroneLast[playerid] < 300)
                    return ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN LOCKER DRONE", sprintf("Tunggu %d detik lagi sebelum ambil Tactical Drone baru.", 300 - (now - gKArm_DroneLast[playerid])), 3800);
                if (Inventory_Add(playerid, "Tactical Drone", 19942, 1) == -1) return 1;
                gKArm_DroneLast[playerid] = now;
                cmd_ame(playerid, "mengambil unit SAPD Tactical Drone dari loker armory");
                ShowKajurToast(playerid, TOAST_SUCCESS, "DRONE DIAMBIL", "1x Tactical Drone diambil dari Locker! Gunakan /drone saat bertugas.", 4200);
            } else {
                if (!KajurArmory_CheckWeapon(playerid, wid)) return 1;
                GivePlayerWeaponEx(playerid, wid, gArm_Ammo[si], 1000);
                ShowKajurToast(playerid, TOAST_SUCCESS, "SENJATA DIAMBIL", sprintf("%s (%d ammo) siap bertugas! (Kuota 30m: %d/%d)", gArm_Name[si], gArm_Ammo[si], gKArm_WepCnt[playerid], KARM_WEP_MAX), 3500);
            }
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            KFac_Refresh(playerid);
            return 1;
        }
        if (clickedid == gKFac_ActBtn[1]) { // PAKET PATROLI (10-min cooldown + consumes 1 weapon & 1 vest quota!)
            new now = gettime();
            if (now - gKArm_PackLast[playerid] < KARM_PACK_CD) {
                new rem = KARM_PACK_CD - (now - gKArm_PackLast[playerid]);
                return ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN PAKET PATROLI", sprintf("Tunggu %d menit %d detik sebelum ambil Paket Patroli lagi!", rem / 60, rem % 60), 4000);
            }
            if (!KajurArmory_CheckWeapon(playerid, 23)) return 1;
            new Float:arm; GetPlayerArmour(playerid, arm);
            if (arm < 95.0 && KajurArmory_CheckVest(playerid)) {
                SetPlayerArmour(playerid, 100.0);
            }
            gKArm_PackLast[playerid] = now;
            GivePlayerWeaponEx(playerid, 3, 1, 1000);     // Nightstick
            GivePlayerWeaponEx(playerid, 23, 120, 1000);  // Tazer
            if (myRank >= 2) GivePlayerWeaponEx(playerid, 24, 140, 1000); // Deagle
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "PAKET PATROLI SIAP", "Nightstick, Tazer, Sidearm & Kevlar siap bertugas!", 4000);
            KFac_Refresh(playerid);
            return 1;
        }
        if (clickedid == gKFac_ActBtn[2]) { // TUTUP (Polisi berhak tetap memegang senjata!)
            KajurFacUI_Close(playerid, true);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            return 1;
        }
        return 1;
    }

    // --- MODE 3: SAFD MEDICAL PHARMACY ---
    if (mode == KFACUI_MODE_PHARMACY) {
        if (clickedid == gKFac_ActBtn[2]) { // TUTUP
            KajurFacUI_Close(playerid, true);
            return 1;
        }
        if ((clickedid == gKFac_ActBtn[0] || clickedid == gKFac_ActBtn[1]) && si < 6) {
            new qty = (clickedid == gKFac_ActBtn[1]) ? 5 : 1;
            switch (si) {
                case 0: {
                    if (PlayerData[playerid][pCoughPills] + qty > 50) qty = 50 - PlayerData[playerid][pCoughPills];
                    if (qty <= 0) return ShowKajurToast(playerid, TOAST_WARNING, "STOK PENUH", "Maksimal bawa 50 pil Neladryl Acetate.", 3000);
                    PlayerData[playerid][pCoughPills] += qty;
                    ShowKajurToast(playerid, TOAST_SUCCESS, "OBAT DIAMBIL", sprintf("+%dx Neladryl Acetate (Batuk).", qty), 3000);
                }
                case 1: {
                    if (PlayerData[playerid][pMigrainPills] + qty > 50) qty = 50 - PlayerData[playerid][pMigrainPills];
                    if (qty <= 0) return ShowKajurToast(playerid, TOAST_WARNING, "STOK PENUH", "Maksimal bawa 50 pil Kratotamax Plus.", 3000);
                    PlayerData[playerid][pMigrainPills] += qty;
                    ShowKajurToast(playerid, TOAST_SUCCESS, "OBAT DIAMBIL", sprintf("+%dx Kratotamax Plus (Migrain).", qty), 3000);
                }
                case 2: {
                    if (PlayerData[playerid][pFiverPills] + qty > 50) qty = 50 - PlayerData[playerid][pFiverPills];
                    if (qty <= 0) return ShowKajurToast(playerid, TOAST_WARNING, "STOK PENUH", "Maksimal bawa 50 pil Lazattavitus Extra.", 3000);
                    PlayerData[playerid][pFiverPills] += qty;
                    ShowKajurToast(playerid, TOAST_SUCCESS, "OBAT DIAMBIL", sprintf("+%dx Lazattavitus Extra (Demam).", qty), 3000);
                }
                case 3: {
                    if (Inventory_Add(playerid, "Bandage", 11736, qty) == -1) return 1;
                    ShowKajurToast(playerid, TOAST_SUCCESS, "PERBAN DIAMBIL", sprintf("+%dx Bandage Medis masuk tas!", qty), 3000);
                }
                case 4: {
                    if (Inventory_Add(playerid, "Obat Stress", 11738, qty) == -1) return 1;
                    ShowKajurToast(playerid, TOAST_SUCCESS, "OBAT DIAMBIL", sprintf("+%dx Obat Stress masuk tas!", qty), 3000);
                }
                case 5: {
                    PlayerData[playerid][pCoughPills]   = (PlayerData[playerid][pCoughPills] + 5 > 50) ? 50 : (PlayerData[playerid][pCoughPills] + 5);
                    PlayerData[playerid][pMigrainPills] = (PlayerData[playerid][pMigrainPills] + 5 > 50) ? 50 : (PlayerData[playerid][pMigrainPills] + 5);
                    PlayerData[playerid][pFiverPills]   = (PlayerData[playerid][pFiverPills] + 5 > 50) ? 50 : (PlayerData[playerid][pFiverPills] + 5);
                    new bSlot = Inventory_Add(playerid, "Bandage", 11736, 3);
                    new sSlot = Inventory_Add(playerid, "Obat Stress", 11738, 2);
                    if (bSlot == -1 || sSlot == -1) {
                        ShowKajurToast(playerid, TOAST_WARNING, "PAKET MEDIS (TAS PENUH)", "+5 Pil Resep diambil, tapi Bandage/Obat Stress tidak muat di tas!", 4000);
                    } else {
                        ShowKajurToast(playerid, TOAST_SUCCESS, "PAKET MEDIS SIAP", "+5 Semua Pil Resep, +3 Bandage, +2 Obat Stress!", 4000);
                    }
                }
            }
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            KFac_Refresh(playerid);
        }
    }
    return 1;
}

// ========================= COMMANDS =========================

CMD:fveh(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return SendErrorMessage(playerid, "Kamu belum spawn.");
    if (g_KajurFacUIOpen[playerid]) { KajurFacUI_Close(playerid, true); return 1; }

    new ftype = GetFactionType(playerid);
    if (!KajurTab_IsGoodsideFaction(ftype) && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS FRAKSI", "Garasi Dinas hanya untuk SAPD, SAFD, Government & SANews!", 4000);
    if (!PlayerData[playerid][pOnDuty] && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_WARNING, "WAJIB ON-DUTY", "Kamu harus On-Duty untuk mengambil kendaraan dinas!", 3500);

    new gi = KajurFacUI_GetNearestGarage(playerid, 14.0);
    if (gi == -1 && !KajurFacUI_IsNearLocker(playerid) && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_WARNING, "DI LUAR GARASI DINAS", "Pergi ke titik Garasi Dinas fraksimu untuk spawn kendaraan!", 4000);

    new useType = ftype;
    if (!KajurTab_IsGoodsideFaction(useType)) {
        useType = (gi != -1) ? gKFG_Data[gi][fgFacType] : FACTION_POLICE;
    }
    KajurFacUI_Open(playerid, KFACUI_MODE_VEH, useType, gi);
    return 1;
}
CMD:garasidinas(playerid, params[]) return cmd_fveh(playerid, params);

CMD:armory(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return SendErrorMessage(playerid, "Kamu belum spawn.");
    if (g_KajurFacUIOpen[playerid]) { KajurFacUI_Close(playerid, true); return 1; }

    if (GetFactionType(playerid) != FACTION_POLICE && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS SAPD", "Armory Senjata 3D khusus untuk anggota SAPD!", 3500);
    if (!PlayerData[playerid][pOnDuty] && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_WARNING, "WAJIB ON-DUTY", "Kamu harus On-Duty SAPD untuk mengakses Armory!", 3500);

    if (!KajurFacUI_IsNearLocker(playerid) && KajurFacUI_GetNearestGarage(playerid, 25.0) == -1 && GetPlayerInterior(playerid) != 6 && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_WARNING, "DI LUAR ARMORY", "Pergi ke Locker / Kantor SAPD untuk membuka Armory Senjata!", 4000);

    KajurFacUI_Open(playerid, KFACUI_MODE_ARMORY, FACTION_POLICE, -1);
    return 1;
}
CMD:senjatalspd(playerid, params[]) return cmd_armory(playerid, params);

CMD:farmasi(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return SendErrorMessage(playerid, "Kamu belum spawn.");
    if (g_KajurFacUIOpen[playerid]) { KajurFacUI_Close(playerid, true); return 1; }

    if (GetFactionType(playerid) != FACTION_MEDIC && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_ERROR, "KHUSUS SAFD MEDIS", "Farmasi Obat 3D khusus untuk tim medis SAFD!", 3500);
    if (!PlayerData[playerid][pOnDuty] && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_WARNING, "WAJIB ON-DUTY", "Kamu harus On-Duty Medis untuk mengambil obat Farmasi!", 3500);

    KajurFacUI_Open(playerid, KFACUI_MODE_PHARMACY, FACTION_MEDIC, -1);
    return 1;
}
CMD:obatmedis(playerid, params[]) return cmd_farmasi(playerid, params);

CMD:addfgarasi(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5) return PermissionError(playerid);
    new fstr[12], gname[40];
    if (sscanf(params, "s[12]s[40]", fstr, gname))
        return SendSyntaxMessage(playerid, "/addfgarasi [pd / md / gov / news] [Nama Garasi Dinas]");

    new ftype = 0;
    if (!strcmp(fstr, "pd", true) || !strcmp(fstr, "sapd", true)) ftype = FACTION_POLICE;
    else if (!strcmp(fstr, "md", true) || !strcmp(fstr, "safd", true) || !strcmp(fstr, "medis", true)) ftype = FACTION_MEDIC;
    else if (!strcmp(fstr, "gov", true)) ftype = FACTION_GOV;
    else if (!strcmp(fstr, "news", true) || !strcmp(fstr, "sanews", true)) ftype = FACTION_NEWS;
    else return SendErrorMessage(playerid, "Tipe fraksi harus: pd, md, gov, atau news!");

    new slot = -1;
    for (new i = 0; i < MAX_KAJUR_FGARAGES; i++) {
        if (!gKFG_Data[i][fgExists]) { slot = i; break; }
    }
    if (slot == -1) return SendErrorMessage(playerid, "Batas maksimal Garasi Dinas (%d) tercapai.", MAX_KAJUR_FGARAGES);

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);
    new Float:sx = x + (4.0 * floatsin(-a, degrees));
    new Float:sy = y + (4.0 * floatcos(-a, degrees));

    new cleanNm[40];
    KajurTab_SanitizeTD(gname, cleanNm, sizeof(cleanNm));

    new q[320];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_fgarages` (`fac_type`, `name`, `x`, `y`, `z`, `sx`, `sy`, `sz`, `sa`) VALUES (%d, '%e', %.4f, %.4f, %.4f, %.4f, %.4f, %.4f, %.4f)",
        ftype, cleanNm, x, y, z, sx, sy, z, a
    );
    new Cache:res = mysql_query(g_iHandle, q);
    new sqlid = cache_insert_id();
    cache_delete(res);

    gKFG_Data[slot][fgExists] = true;
    gKFG_Data[slot][fgSqlId] = sqlid;
    gKFG_Data[slot][fgFacType] = ftype;
    format(gKFG_Data[slot][fgName], 40, "%s", cleanNm);
    gKFG_Data[slot][fgX] = x; gKFG_Data[slot][fgY] = y; gKFG_Data[slot][fgZ] = z;
    gKFG_Data[slot][fgSX] = sx; gKFG_Data[slot][fgSY] = sy; gKFG_Data[slot][fgSZ] = z; gKFG_Data[slot][fgSA] = a;
    KFG_CreateVisuals(slot);

    ShowKajurToast(playerid, TOAST_SUCCESS, "GARASI DINAS DIBUAT", sprintf("Garasi Dinas #%d '%s' berhasil dipasang!", sqlid, cleanNm), 4000);
    return 1;
}

CMD:delfgarasi(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5) return PermissionError(playerid);
    new sqlid;
    if (sscanf(params, "d", sqlid)) return SendSyntaxMessage(playerid, "/delfgarasi [ID Garasi Dinas]");

    new slot = -1;
    for (new i = 0; i < MAX_KAJUR_FGARAGES; i++) {
        if (gKFG_Data[i][fgExists] && gKFG_Data[i][fgSqlId] == sqlid) { slot = i; break; }
    }
    if (slot == -1) return SendErrorMessage(playerid, "Garasi Dinas #%d tidak ditemukan!", sqlid);

    KFG_DestroyVisuals(slot);
    gKFG_Data[slot][fgExists] = false;

    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_fgarages` WHERE `id` = %d", sqlid);
    mysql_tquery(g_iHandle, q);

    ShowKajurToast(playerid, TOAST_INFO, "GARASI DINAS DIHAPUS", sprintf("Garasi Dinas #%d telah dihapus.", sqlid), 3500);
    return 1;
}

// ========================= BOOT & HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_fgarages` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `fac_type` TINYINT(4) NOT NULL,\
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

    // Auto-seed Default SAPD & SAFD Duty Garages if empty!
    new Cache:cRes = mysql_query(g_iHandle, "SELECT COUNT(`id`) AS c FROM `kajur_fgarages`");
    new cnt = 0;
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "c", cnt);
    cache_delete(cRes);

    if (cnt == 0) {
        new q1[256], q2[256];
        mysql_format(g_iHandle, q1, sizeof(q1),
            "INSERT INTO `kajur_fgarages` (`fac_type`, `name`, `x`, `y`, `z`, `sx`, `sy`, `sz`, `sa`) VALUES (%d, 'Garasi Patroli LSPD HQ', 1568.50, -1690.50, 5.89, 1564.50, -1694.50, 5.89, 180.0)",
            FACTION_POLICE);
        mysql_format(g_iHandle, q2, sizeof(q2),
            "INSERT INTO `kajur_fgarages` (`fac_type`, `name`, `x`, `y`, `z`, `sx`, `sy`, `sz`, `sa`) VALUES (%d, 'Garasi Ambulans All Saints', 1180.50, -1309.50, 13.78, 1178.00, -1314.00, 13.78, 270.0)",
            FACTION_MEDIC);
        mysql_query(g_iHandle, q1, false);
        mysql_query(g_iHandle, q2, false);
    }

    for (new i = 0; i < MAX_KAJUR_FGARAGES; i++) {
        gKFG_Data[i][fgExists] = false;
        gKFG_Data[i][fgPickup] = -1;
        gKFG_Data[i][fgLabel] = Text3D:INVALID_3DTEXT_ID;
    }

    new Cache:res = mysql_query(g_iHandle, "SELECT `id`, `fac_type`, `name`, `x`, `y`, `z`, `sx`, `sy`, `sz`, `sa` FROM `kajur_fgarages` ORDER BY `id` ASC LIMIT 24");
    new rows = cache_num_rows();
    for (new r = 0; r < rows && r < MAX_KAJUR_FGARAGES; r++) {
        gKFG_Data[r][fgExists] = true;
        cache_get_value_name_int(r, "id", gKFG_Data[r][fgSqlId]);
        cache_get_value_name_int(r, "fac_type", gKFG_Data[r][fgFacType]);
        cache_get_value_name(r, "name", gKFG_Data[r][fgName], 40);
        cache_get_value_name_float(r, "x", gKFG_Data[r][fgX]);
        cache_get_value_name_float(r, "y", gKFG_Data[r][fgY]);
        cache_get_value_name_float(r, "z", gKFG_Data[r][fgZ]);
        cache_get_value_name_float(r, "sx", gKFG_Data[r][fgSX]);
        cache_get_value_name_float(r, "sy", gKFG_Data[r][fgSY]);
        cache_get_value_name_float(r, "sz", gKFG_Data[r][fgSZ]);
        cache_get_value_name_float(r, "sa", gKFG_Data[r][fgSA]);
        KFG_CreateVisuals(r);
    }
    cache_delete(res);

    KFac_CreateGlobal();
    printf("[Green Line Module] Faction 3D Suite (Garasi Dinas [%d], Armory LSPD, Farmasi SAFD) loaded.", rows);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    g_KajurFacUIOpen[playerid] = false;
    gKFac_Mode[playerid] = 0;
    gKFac_DutyVeh[playerid] = INVALID_VEHICLE_ID;
    gKArm_VestLast[playerid] = 0;
    gKArm_VestCnt[playerid] = 0;
    gKArm_VestWin[playerid] = 0;
    gKArm_WepLast[playerid] = 0;
    gKArm_WepCnt[playerid] = 0;
    gKArm_WepWin[playerid] = 0;
    gKArm_PackLast[playerid] = 0;
    gKArm_BandLast[playerid] = 0;
    gKArm_DroneLast[playerid] = 0;

    gKFac_AccentBar[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKFac_RingTint[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKFac_HdrTitle[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKFac_HdrSub[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gKFac_Spot3D[playerid]    = PlayerText:INVALID_TEXT_DRAW;
    gKFac_SpotTitle[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKFac_SpotBody[playerid]  = PlayerText:INVALID_TEXT_DRAW;
    gKFac_PageTxt[playerid]   = PlayerText:INVALID_TEXT_DRAW;
    for (new r = 0; r < KFAC_ROW_COUNT; r++) gKFac_RowTxt[playerid][r] = PlayerText:INVALID_TEXT_DRAW;
    for (new a = 0; a < KFAC_ACT_COUNT; a++) gKFac_ActTxt[playerid][a] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (g_KajurFacUIOpen[playerid]) KajurFacUI_Close(playerid, false);
    KFac_DestroyDutyVeh(playerid);
    return 1;
}
