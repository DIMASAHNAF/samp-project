/*==============================================================================
    Kajur Roleplay - Minimalist Blue 3D Icon Radial Quick Menu
    (Handcrafted Kajur Midnight-Navy & Electric Sky-Blue Icon-First Wheel)
    Developer: hotwill
    Module: modules/kajur/radial_menu.pwn

    Features:
      - Pure 3D Object Preview Icons inside minimalist circular Midnight-Navy
        & Electric Sky-Blue rings (NO text clutter inside circles!)
      - Center glowing 'X' close hub + hover highlight across entire circle
      - Context-Aware 6-Node Layout:
          * ON-FOOT:  TAS (Inventory) | HP (Smartphone) | DOC (KTP/SIM/Stats)
                      TOYS (Aksesoris) | ANIM (Emote) | MOBIL (Vehicle/HUD)
          * IN-CAR:   MESIN | KUNCI | SABUK | HP | TAS | DOC (KTP/SIM Traffic Stop)
      - Zero TextDraw transition race bug (stays in SelectTextDraw when
        chaining into Inventory or Smartphone, plus 350ms tick guard!)
      - Shortcuts:
          * On-Foot:    Middle Mouse [MMB] (KEY_LOOK_BEHIND)
          * In-Vehicle: Key [2] (KEY_SUBMISSION)
          * Commands:   /radial, /menu
      - 27 lazy PlayerTextDraws while open, 0 when closed!
==============================================================================*/

#if defined _KAJUR_RADIAL_INC
    #endinput
#endif
#define _KAJUR_RADIAL_INC

#define KRADIAL_NODES       6

// Lazy Per-Player TextDraws (created only while Radial Menu is open)
static PlayerText:gKRad_HubRing[MAX_PLAYERS];
static PlayerText:gKRad_HubCore[MAX_PLAYERS];
static PlayerText:gKRad_HubIcon[MAX_PLAYERS];

static PlayerText:gKRad_NodeRing[MAX_PLAYERS][KRADIAL_NODES];
static PlayerText:gKRad_NodeCore[MAX_PLAYERS][KRADIAL_NODES];
static PlayerText:gKRad_NodeIcon[MAX_PLAYERS][KRADIAL_NODES];
static PlayerText:gKRad_NodeHint[MAX_PLAYERS][KRADIAL_NODES];

static bool:gKRad_Open[MAX_PLAYERS] = {false, ...};
static bool:gKRad_InVeh[MAX_PLAYERS] = {false, ...};
static gKRad_LastKeyTick[MAX_PLAYERS] = {0, ...};
static gKRad_LastHTick[MAX_PLAYERS] = {0, ...};
static gKRad_OpenTick[MAX_PLAYERS] = {0, ...};

// Balanced hexagonal circle around screen center (320, 224) with generous breathing space
static const Float:gKRad_NodePos[KRADIAL_NODES][2] = {
    {320.0, 144.0}, // 0: 12:00 Top
    {392.0, 184.0}, // 1: 02:00 Top-Right
    {392.0, 264.0}, // 2: 04:00 Bottom-Right
    {320.0, 304.0}, // 3: 06:00 Bottom
    {248.0, 264.0}, // 4: 08:00 Bottom-Left
    {248.0, 184.0}  // 5: 10:00 Top-Left
};

// Verified SA-MP 0.3.7 3D Object Preview Models
static const gKRad_FootModels[KRADIAL_NODES] = {
    19559, // 0: TAS    (HikerBackpack1)
    18867, // 1: HP     (Blue Smartphone)
    1581,  // 2: DOC    (ID Card / Keycard)
    18955, // 3: TOYS   (CapOverEye1)
    2226,  // 4: ANIM   (Boombox)
    560    // 5: MOBIL  (Sultan - Blue Vehicle Preview)
};

static const Float:gKRad_FootRot[KRADIAL_NODES][4] = {
    {-12.0, 0.0, -30.0, 1.00}, // Backpack
    {-10.0, 0.0, -25.0, 0.95}, // Smartphone
    {-18.0, 0.0, -22.0, 0.95}, // ID Card
    {-12.0, 0.0, -35.0, 0.95}, // Cap
    {-10.0, 0.0, -28.0, 1.00}, // Boombox
    {-14.0, 0.0, -40.0, 1.05}  // Sultan Car
};

static const gKRad_FootHints[KRADIAL_NODES][10] = {
    "TAS", "HP", "DOC", "TOYS", "ANIM", "MOBIL"
};

static const gKRad_VehModels[KRADIAL_NODES] = {
    19627, // 0: MESIN  (Wrench)
    560,   // 1: KUNCI  (Sultan - Lock Car)
    19515, // 2: SABUK  (Safety Vest / Seatbelt)
    18867, // 3: HP     (Blue Smartphone)
    19559, // 4: TAS    (HikerBackpack1)
    1581   // 5: DOC    (ID Card / SIM - Traffic Stop!)
};

static const Float:gKRad_VehRot[KRADIAL_NODES][4] = {
    {-15.0, 0.0, -35.0, 0.95}, // Wrench
    {-14.0, 0.0, -40.0, 1.05}, // Sultan Car
    {-10.0, 0.0, -25.0, 1.00}, // Vest
    {-10.0, 0.0, -25.0, 0.95}, // Smartphone
    {-12.0, 0.0, -30.0, 1.00}, // Backpack
    {-18.0, 0.0, -22.0, 0.95}  // ID Card
};

static const gKRad_VehHints[KRADIAL_NODES][10] = {
    "MESIN", "KUNCI", "SABUK", "HP", "TAS", "DOC"
};

// ========================= DOCUMENT & VEHICLE SUB-MENUS =========================

static KajurRadial_OpenDocMenu(playerid)
{
    new ktpStat[32];
    if (PlayerData[playerid][pIDCard]) format(ktpStat, sizeof(ktpStat), GREEN"Terdaftar (SA%07d)", PlayerData[playerid][pID]);
    else format(ktpStat, sizeof(ktpStat), RED"Belum Punya");

    new body[512];
    format(body, sizeof(body),
        ""CYAN"1. "WHITE"Lihat Profil & Stats Karakter (/stats)\n\
        "CYAN"2. "WHITE"Lihat Daftar Lisensi & SIM (/licenses)\n\
        "CYAN"3. "WHITE"Tunjukkan KTP ke Warga Sekitar  [%s"WHITE"]\n\
        "CYAN"4. "WHITE"Tunjukkan Lisensi / SIM ke Warga Sekitar\n\
        "CYAN"5. "WHITE"Cek Info Kapasitas Tas & VIP (/tas)",
        ktpStat
    );
    Dialog_Show(playerid, KajurRadialDoc, DIALOG_STYLE_LIST, "Green Line Document - KTP & Lisensi", body, "Pilih", "Tutup");
    return 1;
}

Dialog:KajurRadialDoc(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;

    switch (listitem) {
        case 0: cmd_stats(playerid, "");
        case 1: cmd_licenses(playerid, "");
        case 2: {
            if (!PlayerData[playerid][pIDCard])
                return SendErrorMessage(playerid, "Kamu belum punya KTP (ID Card). Buat terlebih dahulu di City Hall.");
            Dialog_Show(playerid, KajurRadialShowKTP, DIALOG_STYLE_INPUT, "Tunjukkan KTP (ID Card)",
                ""WHITE"Masukkan "CYAN"ID atau Nama Player "WHITE"di dekatmu untuk menunjukkan KTP:", "Kirim", "Kembali");
        }
        case 3: {
            Dialog_Show(playerid, KajurRadialShowLic, DIALOG_STYLE_INPUT, "Tunjukkan Lisensi / SIM",
                ""WHITE"Masukkan "CYAN"ID atau Nama Player "WHITE"di dekatmu untuk menunjukkan Lisensi/SIM:", "Kirim", "Kembali");
        }
        case 4: cmd_tas(playerid, "");
    }
    return 1;
}

Dialog:KajurRadialShowKTP(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurRadial_OpenDocMenu(playerid);
    if (isnull(inputtext)) return SendSyntaxMessage(playerid, "Masukkan ID atau Nama Player di dekatmu.");
    cmd_showidcard(playerid, inputtext);
    return 1;
}

Dialog:KajurRadialShowLic(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurRadial_OpenDocMenu(playerid);
    if (isnull(inputtext)) return SendSyntaxMessage(playerid, "Masukkan ID atau Nama Player di dekatmu.");
    cmd_showlicenses(playerid, inputtext);
    return 1;
}

Dialog:KajurRadialVeh(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;

    switch (listitem) {
        case 0: cmd_lock(playerid);
        case 1: cmd_myveh(playerid);
        case 2: cmd_hud(playerid, "");
        case 3: CallLocalFunction("KajurTab_Open", "ddd", playerid, 0, 0);
        case 4: CallLocalFunction("KajurTab_Open", "ddd", playerid, 0, 1);
    }
    return 1;
}

// ========================= OPEN & CLOSE =========================

forward KajurRadial_Close(playerid, bool:cancelSelect);
public KajurRadial_Close(playerid, bool:cancelSelect)
{
    if (!gKRad_Open[playerid]) return 0;

    if (gKRad_HubRing[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKRad_HubRing[playerid]); gKRad_HubRing[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKRad_HubCore[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKRad_HubCore[playerid]); gKRad_HubCore[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKRad_HubIcon[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKRad_HubIcon[playerid]); gKRad_HubIcon[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    for (new i = 0; i < KRADIAL_NODES; i++) {
        if (gKRad_NodeRing[playerid][i] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKRad_NodeRing[playerid][i]); gKRad_NodeRing[playerid][i] = PlayerText:INVALID_TEXT_DRAW; }
        if (gKRad_NodeCore[playerid][i] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKRad_NodeCore[playerid][i]); gKRad_NodeCore[playerid][i] = PlayerText:INVALID_TEXT_DRAW; }
        if (gKRad_NodeIcon[playerid][i] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKRad_NodeIcon[playerid][i]); gKRad_NodeIcon[playerid][i] = PlayerText:INVALID_TEXT_DRAW; }
        if (gKRad_NodeHint[playerid][i] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKRad_NodeHint[playerid][i]); gKRad_NodeHint[playerid][i] = PlayerText:INVALID_TEXT_DRAW; }
    }

    gKRad_Open[playerid] = false;
    g_KajurRadialOpen[playerid] = false;

    if (cancelSelect && IsPlayerConnected(playerid)) {
        CancelSelectTextDraw(playerid);
    }
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

stock KajurRadial_Open(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0)
        return SendErrorMessage(playerid, "Tidak dapat membuka Radial Menu dalam kondisi ini.");

    if (gKRad_Open[playerid]) {
        KajurRadial_Close(playerid, true);
        return 1;
    }

    if (Dialog_Opened(playerid) || g_KajurInvOpen[playerid] || g_KajurPhoneOpen[playerid] || g_KajurClothesOpen[playerid] || g_KajurTableUIOpen[playerid] || g_KajurDealerUIOpen[playerid] || g_KajurWashUIOpen[playerid] || g_KajurRobUIOpen[playerid] || g_KajurSpawnUIOpen[playerid] || g_KajurToysEditOpen[playerid] || g_KajurFishGameOpen[playerid] || g_KajurQTEOpen[playerid] || g_KajurSuiteUIOpen[playerid] || g_KajurTabletOpen[playerid] || g_KajurGarkotOpen[playerid] || g_KajurFacUIOpen[playerid] || g_KajurExtraUIOpen[playerid] || CallLocalFunction("GLRadioHT_IsOpen", "d", playerid))
        return 0;

    gKRad_Open[playerid] = true;
    g_KajurRadialOpen[playerid] = true;
    gKRad_InVeh[playerid] = (IsPlayerInAnyVehicle(playerid) != 0);
    gKRad_OpenTick[playerid] = GetTickCount();

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    // --- Minimalist Center Close Hub (320, 224) ---
    gKRad_HubRing[playerid] = CreatePlayerTextDraw(playerid, 299.0, 201.0, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKRad_HubRing[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKRad_HubRing[playerid], 42.0, 46.0);
    PlayerTextDrawColor(playerid, gKRad_HubRing[playerid], 0x52FF2EC8);

    gKRad_HubCore[playerid] = CreatePlayerTextDraw(playerid, 301.2, 203.4, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKRad_HubCore[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKRad_HubCore[playerid], 37.6, 41.2);
    PlayerTextDrawColor(playerid, gKRad_HubCore[playerid], 0x07120BF6);
    PlayerTextDrawSetSelectable(playerid, gKRad_HubCore[playerid], 1);

    gKRad_HubIcon[playerid] = CreatePlayerTextDraw(playerid, 320.0, 216.2, "X");
    PlayerTextDrawFont(playerid, gKRad_HubIcon[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKRad_HubIcon[playerid], 0.30, 1.42);
    PlayerTextDrawAlignment(playerid, gKRad_HubIcon[playerid], 2);
    PlayerTextDrawColor(playerid, gKRad_HubIcon[playerid], 0xE6FFE0FF);
    PlayerTextDrawSetOutline(playerid, gKRad_HubIcon[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKRad_HubIcon[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKRad_HubIcon[playerid], 1);

    PlayerTextDrawShow(playerid, gKRad_HubRing[playerid]);
    PlayerTextDrawShow(playerid, gKRad_HubCore[playerid]);
    PlayerTextDrawShow(playerid, gKRad_HubIcon[playerid]);

    // --- 6 Minimalist Circular 3D Icon Nodes ---
    for (new i = 0; i < KRADIAL_NODES; i++) {
        new Float:cx = gKRad_NodePos[i][0];
        new Float:cy = gKRad_NodePos[i][1];
        new mdl = gKRad_InVeh[playerid] ? gKRad_VehModels[i] : gKRad_FootModels[i];

        // 1. Outer soft electric-blue border ring
        gKRad_NodeRing[playerid][i] = CreatePlayerTextDraw(playerid, cx - 25.0, cy - 27.0, "LD_POOL:ball");
        PlayerTextDrawFont(playerid, gKRad_NodeRing[playerid][i], 4);
        PlayerTextDrawTextSize(playerid, gKRad_NodeRing[playerid][i], 50.0, 54.0);
        PlayerTextDrawColor(playerid, gKRad_NodeRing[playerid][i], 0x22E617C8);

        // 2. Inner clickable Midnight-Navy glass circle (hover illuminates full circle in sky-blue!)
        gKRad_NodeCore[playerid][i] = CreatePlayerTextDraw(playerid, cx - 22.8, cy - 24.6, "LD_POOL:ball");
        PlayerTextDrawFont(playerid, gKRad_NodeCore[playerid][i], 4);
        PlayerTextDrawTextSize(playerid, gKRad_NodeCore[playerid][i], 45.6, 49.2);
        PlayerTextDrawColor(playerid, gKRad_NodeCore[playerid][i], 0x07120BF4);
        PlayerTextDrawSetSelectable(playerid, gKRad_NodeCore[playerid][i], 1);

        // 3. Pure centered 3D Object Preview Icon (non-selectable -> click/hover passes cleanly to circular core!)
        gKRad_NodeIcon[playerid][i] = CreatePlayerTextDraw(playerid, cx - 18.0, cy - 19.5, "_");
        PlayerTextDrawFont(playerid, gKRad_NodeIcon[playerid][i], 5);
        PlayerTextDrawTextSize(playerid, gKRad_NodeIcon[playerid][i], 36.0, 39.0);
        PlayerTextDrawColor(playerid, gKRad_NodeIcon[playerid][i], 0xFFFFFFFF);
        PlayerTextDrawBackgroundColor(playerid, gKRad_NodeIcon[playerid][i], 0x00000000);
        PlayerTextDrawSetPreviewModel(playerid, gKRad_NodeIcon[playerid][i], mdl);
        if (gKRad_InVeh[playerid]) {
            PlayerTextDrawSetPreviewRot(playerid, gKRad_NodeIcon[playerid][i], gKRad_VehRot[i][0], gKRad_VehRot[i][1], gKRad_VehRot[i][2], gKRad_VehRot[i][3]);
        } else {
            PlayerTextDrawSetPreviewRot(playerid, gKRad_NodeIcon[playerid][i], gKRad_FootRot[i][0], gKRad_FootRot[i][1], gKRad_FootRot[i][2], gKRad_FootRot[i][3]);
        }
        if (mdl == 560) {
            PlayerTextDrawSetPreviewVehCol(playerid, gKRad_NodeIcon[playerid][i], 79, 79); // Kajur Ocean Blue Sultan
        }

        // 4. Tiny discrete 1-word micro-tag floating neatly below the ring (keeps circles pure icon-only!)
        gKRad_NodeHint[playerid][i] = CreatePlayerTextDraw(playerid, cx, cy + 27.2, gKRad_InVeh[playerid] ? gKRad_VehHints[i] : gKRad_FootHints[i]);
        PlayerTextDrawFont(playerid, gKRad_NodeHint[playerid][i], 2);
        PlayerTextDrawLetterSize(playerid, gKRad_NodeHint[playerid][i], 0.130, 0.62);
        PlayerTextDrawAlignment(playerid, gKRad_NodeHint[playerid][i], 2);
        PlayerTextDrawColor(playerid, gKRad_NodeHint[playerid][i], 0xC2FFB5E0);
        PlayerTextDrawSetOutline(playerid, gKRad_NodeHint[playerid][i], 1);
        PlayerTextDrawSetShadow(playerid, gKRad_NodeHint[playerid][i], 0);
        PlayerTextDrawBackgroundColor(playerid, gKRad_NodeHint[playerid][i], 0x07120BB8);
        PlayerTextDrawSetProportional(playerid, gKRad_NodeHint[playerid][i], 1);

        PlayerTextDrawShow(playerid, gKRad_NodeRing[playerid][i]);
        PlayerTextDrawShow(playerid, gKRad_NodeCore[playerid][i]);
        PlayerTextDrawShow(playerid, gKRad_NodeIcon[playerid][i]);
        PlayerTextDrawShow(playerid, gKRad_NodeHint[playerid][i]);
    }

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

static KajurRadial_Execute(playerid, idx)
{
    new bool:inVeh = gKRad_InVeh[playerid];

    // CRITICAL: When chaining into another SelectTextDraw UI (Inventory, Smartphone, or Visual Documents),
    // do NOT send CancelSelectTextDraw(playerid)!
    new bool:chainsToTD = (!inVeh && (idx == 0 || idx == 1 || idx == 2)) || (inVeh && (idx == 3 || idx == 4 || idx == 5));
    KajurRadial_Close(playerid, !chainsToTD);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);

    new opened = 1;
    if (!inVeh) {
        switch (idx) {
            case 0: opened = KajurInv_Open(playerid);                                    // TAS (Inventory)
            case 1: opened = CallLocalFunction("KajurPhone_TryOpen", "d", playerid);     // HP  (Smartphone)
            case 2: opened = CallLocalFunction("KajurDoc_Open", "dddd", playerid, playerid, 0, -1); // DOC (Visual e-KTP/SIM/STNK/KTA Card!)
            case 3: cmd_acc(playerid);                                          // TOYS / Aksesoris
            case 4: cmd_animlist(playerid);                                     // ANIM / Emote
            case 5: Dialog_Show(playerid, KajurRadialVeh, DIALOG_STYLE_LIST, "Green Line - Kendaraan, Tablet & HUD",
                        CYAN"1. "WHITE"Kunci / Buka Kendaraan Terdekat (/lock)\n"CYAN"2. "WHITE"Garasi 3D Kendaraan Saya (/myveh)\n"CYAN"3. "WHITE"Ubah Mode Tampilan HUD (/hud)\n"CYAN"4. "WHITE"Buka Tablet Warga (/tablet)\n"CYAN"5. "WHITE"Bayar Tagihan Masuk Cash / Bank (/bill)",
                        "Pilih", "Tutup");
        }
    } else {
        switch (idx) {
            case 0: cmd_engine(playerid);                                       // MESIN
            case 1: cmd_lock(playerid);                                         // KUNCI
            case 2: cmd_seatbelt(playerid, "");                                 // SABUK
            case 3: opened = CallLocalFunction("KajurPhone_TryOpen", "d", playerid);     // HP  (Smartphone)
            case 4: opened = KajurInv_Open(playerid);                                    // TAS (Inventory)
            case 5: opened = CallLocalFunction("KajurDoc_Open", "dddd", playerid, playerid, 1, -1); // DOC (Visual SIM & KTP Traffic Stop!)
        }
    }
    if (chainsToTD && !opened) {
        CancelSelectTextDraw(playerid);
    }
    return 1;
}

// ========================= CLICK HANDLERS & HOOKS =========================

forward KajurRadial_OnClickTD(playerid, Text:clickedid);
public KajurRadial_OnClickTD(playerid, Text:clickedid)
{
    if (!gKRad_Open[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKRad_OpenTick[playerid] < 350)
            return 1;
        KajurRadial_Close(playerid, false);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }
    return 0;
}

forward KajurRadial_OnClickPTD(playerid, PlayerText:playertextid);
public KajurRadial_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKRad_Open[playerid]) return 0;

    if (playertextid == gKRad_HubCore[playerid]) {
        KajurRadial_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    for (new i = 0; i < KRADIAL_NODES; i++) {
        if (playertextid == gKRad_NodeCore[playerid][i]) {
            KajurRadial_Execute(playerid, i);
            return 1;
        }
    }
    return 0;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    print("[Green Line Module] Minimalist Blue 3D-Icon Radial Menu loaded ([MMB] On-Foot, [2] In-Car, /radial, /menu).");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKRad_Open[playerid] = false;
    g_KajurRadialOpen[playerid] = false;
    gKRad_OpenTick[playerid] = 0;
    gKRad_HubRing[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKRad_HubCore[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKRad_HubIcon[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < KRADIAL_NODES; i++) {
        gKRad_NodeRing[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        gKRad_NodeCore[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        gKRad_NodeIcon[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        gKRad_NodeHint[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKRad_Open[playerid]) KajurRadial_Close(playerid, false);
    return 1;
}

static bool:KajurRad_IsAtDoor(playerid)
{
    if (Garage_Nearest(playerid) != -1) return true;
    new gid = Garage_Inside(playerid);
    if (gid != -1 && IsPlayerInRangeOfPoint(playerid, 2.5, GarageData[gid][garageLocInt][0], GarageData[gid][garageLocInt][1], GarageData[gid][garageLocInt][2])) return true;
    if (House_Nearest(playerid) != -1) return true;
    new hid = House_Inside(playerid);
    if (hid != -1 && IsPlayerInRangeOfPoint(playerid, 2.5, HouseData[hid][houseInt][0], HouseData[hid][houseInt][1], HouseData[hid][houseInt][2])) return true;
    if (Business_Nearest(playerid) != -1) return true;
    new bid = Business_Inside(playerid);
    if (bid != -1 && IsPlayerInRangeOfPoint(playerid, 2.5, BusinessData[bid][bizInt][0], BusinessData[bid][bizInt][1], BusinessData[bid][bizInt][2])) return true;
    return false;
}

// Android + PC Friendly Shortcuts:
//   - On-Foot:    Double-Tap [H] (Android + PC!) or [MMB] (PC)
//   - In-Vehicle: Double-Tap [H] (Android + PC! except at garage door) or [2] (PC)
//   - Commands:   /r, /radial, /menu
hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 1;

    if (Dialog_Opened(playerid))
        return 1;

    new pState = GetPlayerState(playerid);
    new tick = GetTickCount();

    if (pState == PLAYER_STATE_ONFOOT) {
        // PC shortcut: Middle Mouse [MMB]
        if ((newkeys & KEY_LOOK_BEHIND) && !(oldkeys & KEY_LOOK_BEHIND)) {
            if (tick - gKRad_LastKeyTick[playerid] >= 350) {
                gKRad_LastKeyTick[playerid] = tick;
                KajurRadial_Open(playerid);
            }
            return 1;
        }
        // Android + PC native shortcut: Double-Tap [H] (KEY_CTRL_BACK) within 450ms when away from doors!
        if ((newkeys & KEY_CTRL_BACK) && !(oldkeys & KEY_CTRL_BACK)) {
            if (!KajurRad_IsAtDoor(playerid)) {
                if (tick - gKRad_LastHTick[playerid] <= 450 && tick - gKRad_LastKeyTick[playerid] >= 400) {
                    gKRad_LastHTick[playerid] = 0;
                    gKRad_LastKeyTick[playerid] = tick;
                    KajurRadial_Open(playerid);
                } else {
                    gKRad_LastHTick[playerid] = tick;
                }
            }
        }
    } else if (pState == PLAYER_STATE_DRIVER || pState == PLAYER_STATE_PASSENGER) {
        // Android + PC native in-car shortcut: Double-Tap [H] (KEY_CTRL_BACK) when not at garage/garkot, or [2] (KEY_SUBMISSION) when not at a vehicle job/service spot
        if ((newkeys & KEY_CTRL_BACK) && !(oldkeys & KEY_CTRL_BACK)) {
            if (!KajurRad_IsAtDoor(playerid) && !CallLocalFunction("KajurGarkot_HasNear", "d", playerid)) {
                if (tick - gKRad_LastHTick[playerid] <= 450 && tick - gKRad_LastKeyTick[playerid] >= 400) {
                    gKRad_LastHTick[playerid] = 0;
                    gKRad_LastKeyTick[playerid] = tick;
                    KajurRadial_Open(playerid);
                } else {
                    gKRad_LastHTick[playerid] = tick;
                }
            }
        } else if ((newkeys & KEY_SUBMISSION) && !(oldkeys & KEY_SUBMISSION) && !CallLocalFunction("KajurShort_HasVehContext", "d", playerid)) {
            if (tick - gKRad_LastKeyTick[playerid] >= 350) {
                gKRad_LastKeyTick[playerid] = tick;
                KajurRadial_Open(playerid);
            }
        }
    }
    return 1;
}

CMD:rad(playerid, params[])
    return KajurRadial_Open(playerid);

CMD:radial(playerid, params[])
    return KajurRadial_Open(playerid);

CMD:menu(playerid, params[])
    return KajurRadial_Open(playerid);
