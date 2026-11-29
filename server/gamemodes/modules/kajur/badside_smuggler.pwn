/*==============================================================================
    Kajur Roleplay - Modern Los Santos Contraband Smuggling Drop Crate System
    Developer: hotwill
    Module: modules/kajur/badside_smuggler.pwn

    Features:
      - Replaces legacy open-job /findpacket smuggler with high-stakes Los Santos
        Illegal Contraband Drop Crates every 25 minutes (or Admin /startdrop)!
      - 10 Curated LS Smuggling Drop Zones (Ocean Docks, Willowfield, East Beach,
        Las Colinas, LSIA Cargo, El Corona, Marina, Commerce, etc.)
      - Visible 3D Contraband Crate (2977) + Red Smoke Flare (18728) + 3D Label
      - Discreet Underground Radio broadcast to CS / Gang players -> /cekdrop
        (alias /findpacket) sets GPS Checkpoint to crate!
      - Press [L-ALT] or /bukadrop (alias /pickpacket) -> 15-second pry-open
        countdown (triggers LSPD Scanner Dispatch for intense intercept RP!)
      - Rewards genuine badside economy supplies directly into Inventory:
          * Marijuana Seeds (2-4) + Pelarut Lab (2-3) + Katalis Lab (1-2)
            + Weapon Materials (60-130) + RED Dirty Money ($700-$1,500)!
==============================================================================*/

#if defined _KAJUR_SMUG_INC
    #endinput
#endif
#define _KAJUR_SMUG_INC

#define KDROP_INTERVAL_MS       1500000 // 25 menit
#define KDROP_PRY_SEC           15

static const Float:gDropCoords[][3] = {
    {2748.50, -2455.20, 13.65}, // 0: Ocean Docks Pier
    {2485.10, -2120.40, 13.55}, // 1: Willowfield Rail Yard
    {2812.40, -1570.30, 11.09}, // 2: East Beach Warehouse
    {2175.60, -996.80,  62.80}, // 3: Las Colinas Ridge
    {1955.20, -2642.10, 13.55}, // 4: LSIA Cargo Fence
    {1872.40, -2066.50, 13.55}, // 5: El Corona Depot
    {728.50,  -1575.40, 13.55}, // 6: Marina Canal Dock
    {1418.20, -1626.80, 13.55}, // 7: Commerce Underpass
    {2468.30, -2598.70, 13.66}, // 8: Cypress Flats Yard
    {1125.60, -2036.40, 69.00}  // 9: Verdant Bluffs Overlook
};

static const gDropZoneNames[][28] = {
    "Ocean Docks Pier",
    "Willowfield Rail Yard",
    "East Beach Warehouse",
    "Las Colinas Ridge",
    "LSIA Cargo Fence",
    "El Corona Depot",
    "Marina Canal Dock",
    "Commerce Underpass",
    "Cypress Flats Yard",
    "Verdant Bluffs Overlook"
};

static bool:gDrop_Active = false;
static gDrop_Idx = -1;
static gDrop_CrateObj = INVALID_STREAMER_ID;
static gDrop_FlareObj = INVALID_STREAMER_ID;
static Text3D:gDrop_Label = Text3D:INVALID_3DTEXT_ID;
static gDrop_Opener = INVALID_PLAYER_ID;
static gDrop_OpenRem = 0;
static gDrop_OpenTimer = -1;
static gDrop_SpawnTimer = -1;

// ========================= DROP SPAWN & CLEANUP =========================

static KajurDrop_Clear()
{
    if (gDrop_OpenTimer != -1) { KillTimer(gDrop_OpenTimer); gDrop_OpenTimer = -1; }
    if (IsValidDynamicObject(gDrop_CrateObj)) DestroyDynamicObject(gDrop_CrateObj);
    if (IsValidDynamicObject(gDrop_FlareObj)) DestroyDynamicObject(gDrop_FlareObj);
    if (IsValidDynamic3DTextLabel(gDrop_Label)) DestroyDynamic3DTextLabel(gDrop_Label);

    gDrop_CrateObj = INVALID_STREAMER_ID;
    gDrop_FlareObj = INVALID_STREAMER_ID;
    gDrop_Label = Text3D:INVALID_3DTEXT_ID;
    gDrop_Active = false;
    gDrop_Idx = -1;
    gDrop_Opener = INVALID_PLAYER_ID;
    gDrop_OpenRem = 0;
    return 1;
}

forward KajurDrop_SpawnNew();
public KajurDrop_SpawnNew()
{
    if (gDrop_Active) return 0; // Previous drop still waiting

    new idx = random(sizeof(gDropCoords));
    gDrop_Active = true;
    gDrop_Idx = idx;
    gDrop_Opener = INVALID_PLAYER_ID;
    gDrop_OpenRem = 0;

    new Float:x = gDropCoords[idx][0], Float:y = gDropCoords[idx][1], Float:z = gDropCoords[idx][2];
    gDrop_CrateObj = CreateDynamicObject(2977, x, y, z - 0.55, 0.0, 0.0, 0.0, 0, 0, -1, 200.0, 200.0);
    gDrop_FlareObj = CreateDynamicObject(18728, x + 0.85, y, z - 0.90, 0.0, 0.0, 0.0, 0, 0, -1, 200.0, 200.0);
    gDrop_Label = CreateDynamic3DTextLabel(
        sprintf("[KARGO SELUNDUPAN ILEGAL]\n"WHITE"Zona: "YELLOW"%s\n"GREEN"Tekan [L-ALT] "WHITE"atau "CYAN"/bukadrop "WHITE"(15 detik)", gDropZoneNames[idx]),
        X11_TOMATO_1, x, y, z + 0.65, 18.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, 0, 0
    );

    // Notify players with CS / Gangs discreetly (NOT on-duty LSPD until opened!)
    foreach (new p : Player) {
        if (!IsPlayerConnected(p) || !SQL_IsCharacterLogged(p)) continue;
        if (GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) continue;
        if (PlayerData[p][pStory] || GetFactionType(p) == FACTION_GANG || AccountData[p][pAdmin] >= 4) {
            SendClientMessageEx(p, X11_TOMATO_1, "[UNDERGROUND RADIO] "WHITE"Sinyal kargo selundupan turun di area "YELLOW"%s"WHITE"! Ketik "CYAN"/cekdrop "WHITE"untuk melacak GPS.", gDropZoneNames[idx]);
            ShowKajurToast(p, TOAST_WARNING, "KARGO SELUNDUPAN!", sprintf("Drop ilegal aktif di %s! Ketik /cekdrop", gDropZoneNames[idx]), 5000);
        }
    }
    return 1;
}

// ========================= PRY-OPEN INTERACTION =========================

forward KajurDrop_TryInteract(playerid);
public KajurDrop_TryInteract(playerid)
{
    if (!gDrop_Active || gDrop_Idx < 0) return 0;
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || IsPlayerInAnyVehicle(playerid))
        return 0;

    if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0)
        return 0;

    if (!IsPlayerInRangeOfPoint(playerid, 3.6, gDropCoords[gDrop_Idx][0], gDropCoords[gDrop_Idx][1], gDropCoords[gDrop_Idx][2]))
        return 0;

    if (PlayerData[playerid][pOnDuty]) {
        if (GetFactionType(playerid) == FACTION_POLICE) {
            // LSPD On-Duty can confiscate & destroy the illegal crate!
            KajurDrop_Clear();
            SendClientMessageToAllEx(X11_LIGHTBLUE, "[LSPD DISPATCH] "WHITE"Petugas %s telah menyita & mengamankan Kargo Selundupan Ilegal!", ReturnName(playerid, 0));
            ShowKajurToast(playerid, TOAST_SUCCESS, "KARGO DIAMANKAN", "Kargo ilegal berhasil disita LSPD!", 4000);
            return 1;
        }
        SendErrorMessage(playerid, "Kamu sedang On-Duty Faksi!");
        return 1;
    }

    if (PlayerData[playerid][pScore] < 3 || !PlayerData[playerid][pStory]) {
        SendErrorMessage(playerid, "Butuh Level 3+ dan Character Story aktif untuk membuka kargo selundupan!");
        return 1;
    }

    if (gDrop_Opener != INVALID_PLAYER_ID && IsPlayerConnected(gDrop_Opener)) {
        if (gDrop_Opener == playerid) {
            ShowKajurToast(playerid, TOAST_INFO, "MEMBONGKAR KARGO", sprintf("Tahan posisi %d detik lagi...", gDrop_OpenRem), 2500);
        } else {
            ShowKajurToast(playerid, TOAST_WARNING, "SEDANG DIBONGKAR", sprintf("%s sedang membongkar peti ini!", ReturnName(gDrop_Opener, 0)), 3000);
        }
        return 1;
    }

    gDrop_Opener = playerid;
    gDrop_OpenRem = KDROP_PRY_SEC;
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 1, 0, 0, 0, 0, 1);

    // Ping On-Duty LSPD Scanner!
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && GetFactionType(p) == FACTION_POLICE && PlayerData[p][pOnDuty]) {
            SendClientMessageEx(p, X11_LIGHTBLUE, "[911 SMUGGLING] "WHITE"Pembongkaran kargo ilegal terdeteksi di "YELLOW"%s"WHITE"! Segera cek lokasi!", gDropZoneNames[gDrop_Idx]);
            SetPlayerCheckpoint(p, gDropCoords[gDrop_Idx][0], gDropCoords[gDrop_Idx][1], gDropCoords[gDrop_Idx][2], 5.0);
            PlayerPlaySound(p, 1056, 0.0, 0.0, 0.0);
        }
    }

    SendNearbyMessage(playerid, 15.0, X11_PLUM, "* %s mulai mencongkel peti kargo selundupan ilegal dengan cepat.", ReturnName(playerid, 0, 1));
    ShowKajurToast(playerid, TOAST_INFO, "MEMBONGKAR PETI...", "Tahan 15 detik di dekat peti! Sinyal terdeteksi radar LSPD!", 4500);

    if (gDrop_OpenTimer != -1) KillTimer(gDrop_OpenTimer);
    gDrop_OpenTimer = SetTimer("KajurDrop_OpenTick", 1000, true);
    return 1;
}

forward KajurDrop_OpenTick();
public KajurDrop_OpenTick()
{
    if (!gDrop_Active || gDrop_Opener == INVALID_PLAYER_ID || !IsPlayerConnected(gDrop_Opener)) {
        if (gDrop_OpenTimer != -1) { KillTimer(gDrop_OpenTimer); gDrop_OpenTimer = -1; }
        gDrop_Opener = INVALID_PLAYER_ID;
        return 0;
    }

    new p = gDrop_Opener;
    if (!IsPlayerInRangeOfPoint(p, 4.5, gDropCoords[gDrop_Idx][0], gDropCoords[gDrop_Idx][1], gDropCoords[gDrop_Idx][2]) || PlayerData[p][pInjured] || PlayerData[p][pCuffed]) {
        KillTimer(gDrop_OpenTimer);
        gDrop_OpenTimer = -1;
        gDrop_Opener = INVALID_PLAYER_ID;
        ClearAnimations(p, 1);
        ShowKajurToast(p, TOAST_ERROR, "BONGKAR BATAL", "Kamu menjauh/tumbang sebelum peti terbuka!", 3500);
        return 0;
    }

    gDrop_OpenRem--;
    if (gDrop_OpenRem > 0) {
        GameTextForPlayer(p, sprintf("~y~MENCONGKEL PETI...~n~~w~Sisa: ~g~%d detik", gDrop_OpenRem), 1100, 3);
        return 1;
    }

    // CRATE OPENED -> GRANT BADSIDE CONTRABAND BUNDLE!
    ClearAnimations(p, 1);
    KajurDrop_Clear();

    new seeds = RandomEx(2, 4);
    new pelarut = RandomEx(2, 3);
    new katalis = RandomEx(1, 2);
    new mats = RandomEx(60, 130);
    new dirty = RandomEx(700, 1500);

    new lost = 0;
    if (Inventory_Add(p, "Marijuana Seeds", 19837, seeds) == -1) lost++;
    if (Inventory_Add(p, "Pelarut Lab", 1950, pelarut) == -1) lost++;
    if (Inventory_Add(p, "Katalis Lab", 1951, katalis) == -1) lost++;
    if (Inventory_Add(p, "Materials", 11746, mats) == -1) lost++;
    if (Inventory_Add(p, "Dirty Money", 1212, dirty) == -1) lost++;

    PlayerPlaySound(p, 5201, 0.0, 0.0, 0.0);
    SendServerMessage(p, "Kargo Selundupan berhasil dijarah! Dapat: "GREEN"%d Weed Seed"WHITE", "CYAN"%d Pelarut"WHITE", "CYAN"%d Katalis"WHITE", "YELLOW"%d Materials"WHITE", & "RED"%s Dirty Money"WHITE"!", seeds, pelarut, katalis, mats, FormatNumber(dirty));
    if (lost > 0) {
        SendErrorMessage(p, "PERHATIAN: %d item kargo selundupan tidak muat karena kapasitas tas penuh (/tas)!", lost);
    }
    ShowKajurToast(p, TOAST_SUCCESS, "KARGO DIJARAH!", sprintf("+%d Seed, +%d Mats & +%s Dirty Money!", seeds, mats, FormatNumber(dirty)), 5500);
    return 1;
}

// ========================= HOOKS & COMMANDS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    if (gDrop_SpawnTimer != -1) KillTimer(gDrop_SpawnTimer);
    gDrop_SpawnTimer = SetTimer("KajurDrop_SpawnNew", KDROP_INTERVAL_MS, true);
    print("[Green Line Module] Modern LS Contraband Drop Crate Smuggling loaded (25 min cycle).");
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gDrop_Opener == playerid) {
        if (gDrop_OpenTimer != -1) { KillTimer(gDrop_OpenTimer); gDrop_OpenTimer = -1; }
        gDrop_Opener = INVALID_PLAYER_ID;
    }
    return 1;
}

CMD:cekdrop(playerid, params[])
{
    if (!gDrop_Active || gDrop_Idx < 0)
        return SendErrorMessage(playerid, "Belum ada sinyal Kargo Selundupan aktif saat ini (muncul otomatis tiap 25 menit).");

    if (!PlayerData[playerid][pStory] && GetFactionType(playerid) != FACTION_GANG && AccountData[playerid][pAdmin] < 4)
        return SendErrorMessage(playerid, "Butuh Character Story aktif atau anggota Geng untuk melacak sinyal kargo ilegal!");

    SetPlayerCheckpoint(playerid, gDropCoords[gDrop_Idx][0], gDropCoords[gDrop_Idx][1], gDropCoords[gDrop_Idx][2], 4.5);
    SendServerMessage(playerid, "GPS diarahkan ke sinyal Kargo Selundupan di "YELLOW"%s"WHITE"! Dekati peti lalu tekan [L-ALT] atau /bukadrop.", gDropZoneNames[gDrop_Idx]);
    ShowKajurToast(playerid, TOAST_INFO, "GPS KARGO AKTIF", sprintf("Menuju %s - Waspada rival & LSPD!", gDropZoneNames[gDrop_Idx]), 4000);
    return 1;
}

CMD:findpacket(playerid, params[])
    return cmd_cekdrop(playerid, params);

CMD:bukadrop(playerid, params[])
{
    if (!KajurDrop_TryInteract(playerid))
        return SendErrorMessage(playerid, "Tidak ada peti Kargo Selundupan di dekatmu! Ketik /cekdrop untuk melacak.");
    return 1;
}

CMD:pickpacket(playerid, params[])
    return cmd_bukadrop(playerid, params);

CMD:startdrop(playerid, params[])
{
    if (CheckAdmin(playerid, 5)) return PermissionError(playerid);
    KajurDrop_Clear();
    KajurDrop_SpawnNew();
    SendServerMessage(playerid, "Contraband Drop baru berhasil dipicu di "YELLOW"%s"WHITE"!", gDropZoneNames[gDrop_Idx]);
    return 1;
}

forward KajurDrop_DestroyByPD(playerid);
public KajurDrop_DestroyByPD(playerid)
{
    if (!gDrop_Active || gDrop_Idx < 0)
        return SendErrorMessage(playerid, "Tidak ada peti Kargo Selundupan aktif saat ini.");

    if (!IsPlayerInRangeOfPoint(playerid, 4.0, gDropCoords[gDrop_Idx][0], gDropCoords[gDrop_Idx][1], gDropCoords[gDrop_Idx][2]))
        return SendErrorMessage(playerid, "Kamu tidak berada di dekat peti Kargo Selundupan.");

    new zName[28];
    format(zName, sizeof(zName), "%s", gDropZoneNames[gDrop_Idx]);
    KajurDrop_Clear();

    GiveMoney(playerid, 350);
    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    SendCustomMessage(playerid, "LSPD", "Peti Kargo Selundupan di "YELLOW"%s "WHITE"berhasil disita & dimusnahkan! Bonus dinas: "GREEN"$350"WHITE".", zName);
    ShowKajurToast(playerid, TOAST_SUCCESS, "KARGO DISITA!", "Peti selundupan berhasil diamankan (+$350 bonus).", 4500);
    return 1;
}
