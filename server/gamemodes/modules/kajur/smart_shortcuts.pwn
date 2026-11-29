/*==============================================================================
    Kajur Roleplay - Android + PC Universal Context Shortcuts (Zero-Typing!)
    Developer: hotwill
    Module: modules/kajur/smart_shortcuts.pwn

    Features:
      - 100% Android SA-MP Client + PC Compatible Context Actions!
          * On-Foot:    Press [ALT] (KEY_WALK) OR [N] (KEY_NO)
          * In-Vehicle: Press [N] (KEY_NO) OR [2] (KEY_SUBMISSION)
      - Replaces tedious /cmd typing for ALL major jobs & everyday services:
          * Toko / Bisnis (/buy), Drive-Thru (/buy)
          * ATM (/atm) & Menu Bank Cepat (Saldo/Deposit/Withdraw/Transfer/Paycheck/NewRek)
          * Ambil / Keluar Pekerjaan Cepat (/takejob & /quitjob via Dialog!)
          * Miner / Tambang (/mine), Mancing (/fish / /cancelfish), Toko & Jual Ikan
          * Farmer / Ladang (Tanam Bibit via Dialog & Panen /harvest)
          * Trucker Cargo (/cargo get / place / list) & Hauling (/missions / /attachtrailer)
          * Lumberjack (/loadtree, /buychainsaw, /unloadtree, /getwood, /deliverywood)
          * Forklift (/loadcrate), Kurir Paket (/kurir start), Rental (/rentveh)
          * Pom Bensin (/refuel - auto matikan mesin!) & Gerbang Tol (/paytoll)
          * Pot Weed (/siram, /pupuk, /panenpot) & Meja Lab/Packing (/meja)
      - Minimalist Kajur Blue Floating Context Prompt Pill (1 lazy PlayerTextDraw
        only when near an interactive point, 0 when away!)
      - Commands: /shortcut, /kontrol (panduan tombol Android & PC lengkap)
==============================================================================*/

#if defined _KAJUR_SHORTCUTS_INC
    #endinput
#endif
#define _KAJUR_SHORTCUTS_INC

static PlayerText:gKShort_HintTD[MAX_PLAYERS];
static gKShort_LastText[MAX_PLAYERS][64];
static gKShort_LastTick[MAX_PLAYERS] = {0, ...};
static gKShort_Timer = -1;

// Context Action IDs (On-Foot)
enum {
    KACT_NONE = 0,
    KACT_DRUGS_POT_TBL,
    KACT_BIZ_BUY,
    KACT_ATM,
    KACT_BANK,
    KACT_JOB_PICKUP,
    KACT_MINER,
    KACT_FISH_STORE,
    KACT_FISH_SELL,
    KACT_FISH_ZONE,
    KACT_FARM_HARVEST,
    KACT_FARM_PLANT,
    KACT_CARGO_GET,
    KACT_CARGO_PLACE,
    KACT_CARGO_LIST,
    KACT_LUMBER_LOAD,
    KACT_LUMBER_SAW,
    KACT_KURIR_DEPOT,
    KACT_RENTAL,
    KACT_DEALERSHIP,
    KACT_POS_CASHIER,
    KACT_GARKOT,
    KACT_FGARAGE,
    KACT_TRUNK,
    KACT_FORENSIC_SCAN,
    KACT_FORENSIC_WIPE,
    KACT_PRISON_WORK,
    KACT_HOME_SAFE,
    KACT_KOST,
    KACT_HEIST,
    KACT_BILLIARD,
    KACT_SIDEJOB_PT,
    KACT_URANIUM,
    KACT_SKYCLEAN,
    KACT_DIVER_DOCK,
    KACT_DIVER_NODE,
    KACT_PAWNSHOP
};

// Context Action IDs (In-Vehicle)
enum {
    KVACT_NONE = 0,
    KVACT_TOLL,
    KVACT_REFUEL,
    KVACT_DRIVETHRU,
    KVACT_FORKLIFT,
    KVACT_LUMBER_UNLOAD,
    KVACT_LUMBER_WOOD,
    KVACT_TRUCK_ATTACH,
    KVACT_TRUCK_MISSIONS,
    KVACT_GARKOT,
    KVACT_GLOVEBOX
};

// ========================= HELPER CHECKS =========================

static bool:KShort_IsUIBusy(playerid)
{
    return (Dialog_Opened(playerid) ||
        g_KajurPhoneOpen[playerid] ||
        g_KajurInvOpen[playerid] ||
        g_KajurClothesOpen[playerid] ||
        g_KajurTableUIOpen[playerid] ||
        g_KajurDealerUIOpen[playerid] ||
        g_KajurSpawnUIOpen[playerid] ||
        g_KajurWashUIOpen[playerid] ||
        g_KajurRobUIOpen[playerid] ||
        g_KajurRadialOpen[playerid] ||
        g_KajurToysEditOpen[playerid] ||
        g_KajurFishGameOpen[playerid] ||
        g_KajurQTEOpen[playerid] ||
        g_KajurSuiteUIOpen[playerid] ||
        g_KajurTabletOpen[playerid] ||
        g_KajurGarkotOpen[playerid] ||
        g_KajurFacUIOpen[playerid] ||
        g_KajurExtraUIOpen[playerid]);
}

forward KajurShort_IsBusy(playerid);
public KajurShort_IsBusy(playerid)
{
    if (playerid < 0 || playerid >= MAX_PLAYERS) return 0;
    return KShort_IsUIBusy(playerid) ? 1 : 0;
}

static bool:KShort_IsAtCargoFactory(playerid)
{
    if (IsPlayerInRangeOfPoint(playerid, 2.5, 2845.86, -1504.80, 11.40)) return true;
    if (IsPlayerInRangeOfPoint(playerid, 2.5, -266.16, -2213.48, 29.04)) return true;
    if (IsPlayerInRangeOfPoint(playerid, 2.5, 816.66, 856.76, 12.78)) return true;
    if (IsPlayerInRangeOfPoint(playerid, 2.5, -408.53, -1426.32, 25.98)) return true;
    if (IsPlayerInRangeOfPoint(playerid, 2.5, -59.78, -223.97, 5.42)) return true;
    if (IsPlayerInRangeOfPoint(playerid, 2.5, -1425.66, -1528.52, 102.03)) return true;
    return false;
}

static bool:KShort_IsInFishZone(playerid)
{
    for (new i = 0; i < FISH_ZONE; i++) {
        if (IsPlayerInDynamicArea(playerid, fishzone[i])) return true;
    }
    return false;
}

static bool:KShort_IsInFarmArea(playerid)
{
    new fid = Farm_GetID(playerid);
    if (fid != -1 && IsPlayerInDynamicArea(playerid, pvFarmZone[fid])) return true;
    if (IsPlayerInDynamicArea(playerid, publicfarm[0]) || IsPlayerInDynamicArea(playerid, publicfarm[1])) return true;
    return false;
}

static bool:KShort_IsNearForagerTree(playerid)
{
    return (Bush_Nearest(playerid) != -1);
}

static KShort_DetectFootAction(playerid, hint[], len)
{
    hint[0] = EOS;

    // Respect Forager tree [N] & uncut Lumber tree [N] native handlers
    if (KShort_IsNearForagerTree(playerid)) return KACT_NONE;

    // 1. Pot Weed / Meja Lab & Packing
    new dNear = CallLocalFunction("KajurDrugs_HasNearby", "d", playerid);
    if (dNear == 1) { format(hint, len, "~g~~h~[ALT / N] ~w~Rawat / Panen Pot Weed"); return KACT_DRUGS_POT_TBL; }
    if (dNear == 2) { format(hint, len, "~g~~h~[ALT / N] ~w~Pakai Meja Lab / Packing"); return KACT_DRUGS_POT_TBL; }

    // 1b. Garasi Kota, Garasi Dinas Fraksi, & Kasir Resto Mapped (Role Resto only!)
    if (CallLocalFunction("KajurGarkot_HasNear", "d", playerid)) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Buka Garasi Kota 3D");
        return KACT_GARKOT;
    }
    if (CallLocalFunction("KajurFacUI_HasNear", "d", playerid)) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Buka Garasi Kendaraan Dinas 3D");
        return KACT_FGARAGE;
    }
    if (CallLocalFunction("KajurResto_IsNear", "d", playerid)) {
        format(hint, len, "~g~[ALT / N] ~w~Buka Tablet Kasir Resto");
        return KACT_POS_CASHIER;
    }

    // 2. Inside NPC Business (Clothes, 24/7, Electronics, dll) -> Normal /buy 3D Shop!
    new bid = Business_Inside(playerid);
    if (bid != -1 && BusinessData[bid][bizOwner] && !BusinessData[bid][bizLocked]) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Beli Barang di Toko");
        return KACT_BIZ_BUY;
    }

    // 3. ATM & Bank
    if (ATM_Nearest(playerid) != -1) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Akses Mesin ATM");
        return KACT_ATM;
    }
    if (IsPlayerInBank(playerid)) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Buka Menu Bank Cepat");
        return KACT_BANK;
    }

    // 4. Job Pickup Point (/takejob /quitjob dialog!)
    if (Job_Nearest(playerid) != -1) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Ambil / Keluar Pekerjaan");
        return KACT_JOB_PICKUP;
    }

    // 5. Miner Sidejob (/mine)
    if (IsPlayerNearMine(playerid) != -1) {
        format(hint, len, PlayerData[playerid][pMining] ? "~g~~h~[ALT / N] ~w~Selesai & Ambil Gaji Mining" : "~g~~h~[ALT / N] ~w~Mulai Menambang (Miner)");
        return KACT_MINER;
    }

    // 6. Fishing Store, Fish Sell & Fishing Zone
    if (IsPlayerInRangeOfPoint(playerid, 2.5, 1359.2423, 1340.3364, 10.8862)) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Toko Pancing (Beli Rod / Umpan)");
        return KACT_FISH_STORE;
    }
    if (IsPlayerInRangeOfPoint(playerid, 2.5, 1357.1354, 1340.3186, 10.8862)) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Jual Hasil Ikan");
        return KACT_FISH_SELL;
    }
    if (KShort_IsInFishZone(playerid)) {
        if (PlayerData[playerid][pFishing]) {
            format(hint, len, "~r~[ALT / N] ~w~Batalkan Mancing");
            return KACT_FISH_ZONE;
        }
        if (Inventory_HasItem(playerid, "Fish Rod") && Inventory_HasItem(playerid, "Bait")) {
            format(hint, len, "~g~~h~[ALT / N] ~w~Mulai Mancing Ikan");
            return KACT_FISH_ZONE;
        }
    }

    // 7. Trucker Cargo (On-Foot: get / place / list)
    if (GetPlayerJob(playerid, 0) == JOB_COURIER || GetPlayerJob(playerid, 1) == JOB_COURIER) {
        if (Cargo_Hold(playerid) != -1) {
            new nearV = Vehicle_GetID(GetNearestVehicleToPlayer(playerid, 3.5, false));
            if (nearV != -1 && IsLoadableVehicle(VehicleData[nearV][cVehicle])) {
                format(hint, len, "~g~~h~[ALT / N] ~w~Muat Cargo ke Kendaraan");
                return KACT_CARGO_PLACE;
            }
        } else {
            if (KShort_IsAtCargoFactory(playerid)) {
                format(hint, len, "~g~~h~[ALT / N] ~w~Ambil Cargo Pabrik");
                return KACT_CARGO_GET;
            }
            new nearV = Vehicle_GetID(GetNearestVehicleToPlayer(playerid, 3.5, false));
            if (nearV != -1 && IsLoadableVehicle(VehicleData[nearV][cVehicle]) && Cargo_GetCount(nearV) > 0) {
                format(hint, len, "~g~~h~[ALT / N] ~w~Lihat / Ambil Cargo di Truk");
                return KACT_CARGO_LIST;
            }
        }
    }

    // 8. Lumberjack (On-Foot: load cut tree or buy chainsaw)
    if (GetPlayerJob(playerid, 0) == JOB_LUMBERJACK || GetPlayerJob(playerid, 1) == JOB_LUMBERJACK) {
        new lid = Lumber_Nearest(playerid, 2.5);
        if (lid != -1 && LumberData[lid][lumberCut]) {
            format(hint, len, "~g~~h~[ALT / N] ~w~Angkut Kayu ke Pickup");
            return KACT_LUMBER_LOAD;
        }
        if (!IsPlayerDuty(playerid) && !PlayerHasWeaponInSlot(playerid, 9)) {
            new jid = Job_NearestPoint(playerid);
            if (jid != -1 && JobData[jid][jobType] == JOB_LUMBERJACK) {
                format(hint, len, "~g~~h~[ALT / N] ~w~Beli Chainsaw ($50)");
                return KACT_LUMBER_SAW;
            }
        }
    }

    // 9. Farmer (Harvest near grown plant or Plant menu inside farm area)
    new plid = Plant_Nearest(playerid);
    if (plid != -1 && PlantData[plid][plantDrugs] >= Plant_MaxGrams(PlantData[plid][plantType])) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Panen Tanaman (Jongkok [C] dulu)");
        return KACT_FARM_HARVEST;
    }
    if ((GetPlayerJob(playerid, 0) == JOB_FARMER || GetPlayerJob(playerid, 1) == JOB_FARMER) && KShort_IsInFarmArea(playerid)) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Menu Tanam Bibit Ladang");
        return KACT_FARM_PLANT;
    }

    // 10. Kurir Paket Depot
    if (!CallLocalFunction("KajurKurir_IsActive", "d", playerid) && IsPlayerInRangeOfPoint(playerid, 4.0, KURIR_DEPOT_X, KURIR_DEPOT_Y, KURIR_DEPOT_Z)) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Mulai Kerja Kurir Paket");
        return KACT_KURIR_DEPOT;
    }

    // 11. Rental Point & Showroom Dealership
    if (GetNearestRentalPoint(playerid) != -1) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Sewa Kendaraan (Rental)");
        return KACT_RENTAL;
    }
    if (Dealer_Nearest(playerid) != -1) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Buka Showroom Dealership 3D");
        return KACT_DEALERSHIP;
    }

    // 12. Kajur Expansion Shortcuts (Forensik, Heist, Brankas, Kost, Prison Labor, Trunk!)
    new fNear = CallLocalFunction("KajurForensic_HasNear", "d", playerid);
    if (fNear == 1) { format(hint, len, "~g~~h~[ALT / N] ~w~Scan Bukti Forensik TKP"); return KACT_FORENSIC_SCAN; }
    if (fNear == 2) { format(hint, len, "~y~[ALT / N] ~w~Bersihkan Bukti TKP (Bleach)"); return KACT_FORENSIC_WIPE; }

    if (CallLocalFunction("KajurHeist_NearSpot", "d", playerid)) {
        format(hint, len, "~r~[ALT / N] ~w~Buka Panel Multi-Role Heist");
        return KACT_HEIST;
    }

    // 13. HAPPY-Adapted Shortcuts (Billiard JOKS, 7 Sidejobs, Uranium)
    if (IsPlayerInRangeOfPoint(playerid, 3.2, 1238.50, -1386.20, 13.55)) {
        format(hint, len, "~g~[ALT / N] ~w~Main Billiard 8-Ball");
        return KACT_BILLIARD;
    }
    new nNear = CallLocalFunction("KajurNature_HasNear", "d", playerid);
    if (nNear == 1) { format(hint, len, "~g~~h~[ALT / N] ~w~Kerjakan Titik Sidejob"); return KACT_SIDEJOB_PT; }
    if (nNear == 3) { format(hint, len, "~g~[ALT / N] ~w~Tambang Uranium Radioaktif"); return KACT_URANIUM; }

    // 14. SkyClean Window Washer, Marine Diver & Legal Pawnshop Shortcuts
    new scNear = CallLocalFunction("KajurSkyClean_HasNear", "d", playerid);
    if (scNear == 1) { format(hint, len, "~g~~h~[ALT / N] ~w~Depot LS SkyClean (Window Washer)"); return KACT_SKYCLEAN; }
    if (scNear == 2) { format(hint, len, "~g~[ALT / N] ~w~Naik Gondola 3D Pembersih Kaca"); return KACT_SKYCLEAN; }

    new dpNear = CallLocalFunction("KajurDiverPawn_HasNear", "d", playerid);
    if (dpNear == 3) { format(hint, len, "~y~[ALT / N] ~w~Buka Green Line Legal Pawnshop"); return KACT_PAWNSHOP; }
    if (dpNear == 1) { format(hint, len, "~g~~h~[ALT / N] ~w~Dermaga Marine Salvage (Penyelam)"); return KACT_DIVER_DOCK; }
    if (dpNear == 2) { format(hint, len, "~g~[ALT / N] ~w~Ambil Peti Salvage Bawah Laut"); return KACT_DIVER_NODE; }

    new cpNear = CallLocalFunction("KajurCoopProp_NearInteract", "d", playerid);
    if (cpNear == 1) { format(hint, len, "~g~~h~[ALT / N] ~w~Buka Brankas PIN Rumah"); return KACT_HOME_SAFE; }
    if (cpNear == 2) { format(hint, len, "~g~[ALT / N] ~w~Lihat / Sewa Kamar Kost"); return KACT_KOST; }

    if (PlayerData[playerid][pPrisoned] == 1 && PlayerData[playerid][pJailTime] > 0) {
        format(hint, len, "~g~[ALT / N] ~w~Kerja Sosial Lapas (-60 dtk)");
        return KACT_PRISON_WORK;
    }

    if (CallLocalFunction("KajurVeh_NearTrunk", "d", playerid)) {
        format(hint, len, "~g~~h~[ALT / N] ~w~Buka Bagasi Belakang 3D (Trunk)");
        return KACT_TRUNK;
    }

    return KACT_NONE;
}

static KShort_DetectVehAction(playerid, hint[], len)
{
    hint[0] = EOS;
    if (GetPlayerState(playerid) != PLAYER_STATE_DRIVER) return KVACT_NONE;

    new vehid = GetPlayerVehicleID(playerid);
    new model = GetVehicleModel(vehid);

    // 0. Garasi Kota (Klakson [H] atau [N / 2] untuk menu Garasi Kota)
    if (CallLocalFunction("KajurGarkot_HasNear", "d", playerid)) {
        format(hint, len, "~g~[H / N / 2] ~w~Menu Garasi Kota (Garkot)");
        return KVACT_GARKOT;
    }

    // 1. Toll Gate (/paytoll)
    if (TollGate_Nearest(playerid) != -1) {
        format(hint, len, "~g~~h~[N / 2] ~w~Bayar Gerbang Tol");
        return KVACT_TOLL;
    }

    // 2. Gas Pump / Active Refuel (/refuel)
    if (PlayerData[playerid][pRefill] != INVALID_VEHICLE_ID) {
        format(hint, len, "~g~~h~[N / 2] ~w~Selesai Isi Bensin");
        return KVACT_REFUEL;
    }
    if (Pump_Nearest(playerid) != -1) {
        format(hint, len, "~g~~h~[N / 2] ~w~Isi Bensin Kendaraan");
        return KVACT_REFUEL;
    }

    // 3. Drive-Thru Restaurant (/buy)
    if (Business_NearestDeliver(playerid) != -1) {
        format(hint, len, "~g~~h~[N / 2] ~w~Pesan Drive-Thru");
        return KVACT_DRIVETHRU;
    }

    // 4. Forklift Sidejob (/loadcrate)
    if (model == 530 && IsPlayerInRangeOfPoint(playerid, 5.0, 0.01, -222.03, 5.42)) {
        format(hint, len, "~g~~h~[N / 2] ~w~Angkut Crate Forklift");
        return KVACT_FORKLIFT;
    }

    // 5. Lumberjack Pickup Unload / DFT Wood Load & Delivery
    new jid = Job_NearestPoint(playerid);
    if (jid != -1 && JobData[jid][jobType] == JOB_LUMBERJACK) {
        new cid = Vehicle_GetID(vehid);
        if (cid != -1 && (model == 543 || model == 554 || model == 422) && VehicleData[cid][cLumber] > 0) {
            format(hint, len, "~g~~h~[N / 2] ~w~Jual / Unload Kayu Pickup");
            return KVACT_LUMBER_UNLOAD;
        }
        if (model == 578) {
            if (CoreVehicles[vehid][vehWood] >= 5) format(hint, len, "~g~~h~[N / 2] ~w~Antar Kayu DFT (/deliverywood)");
            else format(hint, len, "~g~~h~[N / 2] ~w~Muat Kayu ke DFT (%d/5)", CoreVehicles[vehid][vehWood]);
            return KVACT_LUMBER_WOOD;
        }
    }

    // 6. Trucker Hauling Missions (/attachtrailer or /missions)
    if ((GetPlayerJob(playerid, 0) == JOB_COURIER || GetPlayerJob(playerid, 1) == JOB_COURIER) && IsATruck(vehid)) {
        if (PlayerData[playerid][pMissions] && IsValidVehicle(TrailerMission[playerid]) && !IsTrailerAttachedToVehicle(vehid)) {
            new Float:tx, Float:ty, Float:tz;
            GetVehiclePos(TrailerMission[playerid], tx, ty, tz);
            if (IsPlayerInRangeOfPoint(playerid, 10.0, tx, ty, tz)) {
                format(hint, len, "~g~~h~[N / 2] ~w~Sambungkan Trailer Misi");
                return KVACT_TRUCK_ATTACH;
            }
        }
        if (!PlayerData[playerid][pMissions] && !PlayerData[playerid][pMissionsDelay] && PlayerData[playerid][pTruckerLicenseExpired] && GetVehicleSpeed(vehid, true) < 3.0) {
            new tjid = Job_NearestPoint(playerid, 20.0);
            if (tjid != -1 && JobData[tjid][jobType] == JOB_COURIER) {
                format(hint, len, "~g~~h~[N / 2] ~w~Ambil Misi Hauling Truk");
                return KVACT_TRUCK_MISSIONS;
            }
        }
    }

    // 7. Glovebox (Bagasi Dalam) when stopped inside vehicle with key access
    if (GetVehicleSpeed(vehid, true) < 3.0 && Vehicle_GetID(vehid) != -1 && CallLocalFunction("KajurVeh_HasKeyAccessPub", "dd", playerid, vehid)) {
        format(hint, len, "~g~~h~[N / 2] ~w~Buka Glovebox (Bagasi Dalam 3D)");
        return KVACT_GLOVEBOX;
    }

    return KVACT_NONE;
}

// Public Context Queries (called by hotbar_ui.pwn & rrp.pwn so [N] never conflicts!)
forward KajurShort_HasContext(playerid);
public KajurShort_HasContext(playerid)
{
    if (CallLocalFunction("KajurBadside_HasNearby", "d", playerid)) return 1;
    new dummy[64];
    if (KShort_DetectFootAction(playerid, dummy, sizeof(dummy)) != KACT_NONE) return 1;
    return 0;
}

forward KajurShort_HasVehContext(playerid);
public KajurShort_HasVehContext(playerid)
{
    new dummy[64];
    if (KShort_DetectVehAction(playerid, dummy, sizeof(dummy)) != KVACT_NONE) return 1;
    return 0;
}

// ========================= INTERACTIVE QUICK DIALOGS =========================

static KShort_OpenBankDialog(playerid)
{
    if (!PlayerData[playerid][pRekening]) {
        Dialog_Show(playerid, KShortBankMenu, DIALOG_STYLE_LIST, "Green Line Bank - Layanan Cepat",
            CYAN"1. "WHITE"Buat Rekening Bank Baru ($50)\n"GREY"Kamu belum memiliki rekening bank.",
            "Pilih", "Tutup");
        return 1;
    }

    new body[384];
    format(body, sizeof(body),
        ""CYAN"1. "WHITE"Cek Saldo & Info Rekening\t"GREEN"%s\n\
        "CYAN"2. "WHITE"Setor Tunai (Deposit)\t"YELLOW"Tunai: %s\n\
        "CYAN"3. "WHITE"Tarik Tunai (Withdraw)\t"WHITE"Maks $20,000\n\
        "CYAN"4. "WHITE"Transfer ke Rekening Lain\t"WHITE"Via No. Rekening\n\
        "CYAN"5. "WHITE"Cairkan Gaji (Paycheck)\t"GREEN"Klaim Salary",
        FormatNumber(PlayerData[playerid][pBankMoney]), FormatNumber(GetMoney(playerid)));
    Dialog_Show(playerid, KShortBankMenu, DIALOG_STYLE_TABLIST, "Green Line Bank - Layanan Cepat", body, "Pilih", "Tutup");
    return 1;
}

Dialog:KShortBankMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!PlayerData[playerid][pRekening]) {
        if (listitem == 0) cmd_newrek(playerid, "");
        return 1;
    }
    switch (listitem) {
        case 0: cmd_balance(playerid, "");
        case 1: Dialog_Show(playerid, KShortBankDep, DIALOG_STYLE_INPUT, "Bank - Setor Tunai (Deposit)",
                    sprintf(WHITE"Uang Tunai kamu: "GREEN"%s\n"WHITE"Masukkan jumlah yang ingin disetor ($1 - $100,000):", FormatNumber(GetMoney(playerid))), "Setor", "Kembali");
        case 2: Dialog_Show(playerid, KShortBankWd, DIALOG_STYLE_INPUT, "Bank - Tarik Tunai (Withdraw)",
                    sprintf(WHITE"Saldo Bank kamu: "GREEN"%s\n"WHITE"Masukkan jumlah yang ingin ditarik ($1 - $20,000):", FormatNumber(PlayerData[playerid][pBankMoney])), "Tarik", "Kembali");
        case 3: cmd_transfer(playerid, "");
        case 4: cmd_paycheck(playerid, "");
    }
    return 1;
}

Dialog:KShortBankDep(playerid, response, listitem, inputtext[])
{
    if (!response) return KShort_OpenBankDialog(playerid);
    if (isnull(inputtext)) return KShort_OpenBankDialog(playerid);
    cmd_deposit(playerid, inputtext);
    return 1;
}

Dialog:KShortBankWd(playerid, response, listitem, inputtext[])
{
    if (!response) return KShort_OpenBankDialog(playerid);
    if (isnull(inputtext)) return KShort_OpenBankDialog(playerid);
    cmd_withdraw(playerid, inputtext);
    return 1;
}

static KShort_OpenJobDialog(playerid)
{
    new id = Job_Nearest(playerid);
    if (id == -1) return 0;

    new body[320];
    format(body, sizeof(body),
        ""CYAN"1. "WHITE"Ambil Pekerjaan "YELLOW"%s "GREEN"(Primary Job)\n\
        "CYAN"2. "WHITE"Ambil Pekerjaan "YELLOW"%s "CYAN"(Secondary Job)\n\
        "RED"3. "WHITE"Keluar dari Primary Job (/quitjob primary)\n\
        "RED"4. "WHITE"Keluar dari Secondary Job (/quitjob secondary)",
        Job_GetName(JobData[id][jobType]), Job_GetName(JobData[id][jobType]));
    Dialog_Show(playerid, KShortJobMenu, DIALOG_STYLE_LIST, "Green Line Job Center - Ambil Pekerjaan", body, "Pilih", "Tutup");
    return 1;
}

Dialog:KShortJobMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    switch (listitem) {
        case 0: cmd_takejob(playerid, "primary confirm");
        case 1: cmd_takejob(playerid, "secondary confirm");
        case 2: cmd_quitjob(playerid, "primary");
        case 3: cmd_quitjob(playerid, "secondary");
    }
    return 1;
}

Dialog:KShortFishShop(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    switch (listitem) {
        case 0: cmd_buyrod(playerid, "confirm");
        case 1: cmd_buybait(playerid, "");
        case 2: cmd_myfish(playerid, "");
    }
    return 1;
}

Dialog:KShortFarmMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    switch (listitem) {
        case 0: cmd_plant(playerid, "pumpkin");
        case 1: cmd_plant(playerid, "mushroom");
        case 2: cmd_plant(playerid, "cucumber");
        case 3: cmd_plant(playerid, "eggplant");
    }
    return 1;
}

// ========================= EXECUTION HANDLERS =========================

static KShort_ExecuteFoot(playerid)
{
    new dummy[64];
    new act = KShort_DetectFootAction(playerid, dummy, sizeof(dummy));
    if (act == KACT_NONE) return 0;

    switch (act) {
        case KACT_DRUGS_POT_TBL: CallLocalFunction("KajurDrugs_TryInteract", "d", playerid);
        case KACT_BIZ_BUY:       cmd_buy(playerid, "");
        case KACT_POS_CASHIER:   CallLocalFunction("KajurTab_Open", "ddd", playerid, 1, 0);
        case KACT_GARKOT:        CallLocalFunction("KajurGarkot_TryOpen", "d", playerid);
        case KACT_FGARAGE:       CallLocalFunction("KajurFacUI_TryOpenVeh", "d", playerid);
        case KACT_ATM:           cmd_atm(playerid, "");
        case KACT_BANK:          CallLocalFunction("KajurBank_Open", "dd", playerid, 1);
        case KACT_JOB_PICKUP:    KShort_OpenJobDialog(playerid);
        case KACT_MINER:         cmd_mine(playerid, "");
        case KACT_FISH_STORE:    Dialog_Show(playerid, KShortFishShop, DIALOG_STYLE_LIST, "Toko Pancing - Layanan Cepat",
                                    CYAN"1. "WHITE"Beli Pancingan / Fish Rod ("GREEN"$25"WHITE")\n"CYAN"2. "WHITE"Beli Umpan / Bait (2 Umpan / $1)\n"CYAN"3. "WHITE"Lihat Daftar Ikan Saya (/myfish)",
                                    "Pilih", "Tutup");
        case KACT_FISH_SELL:     cmd_sellfish(playerid, "");
        case KACT_FISH_ZONE:     { if (PlayerData[playerid][pFishing]) cmd_cancelfish(playerid, ""); else cmd_fish(playerid, ""); }
        case KACT_FARM_HARVEST:  cmd_harvest(playerid, "");
        case KACT_FARM_PLANT:    Dialog_Show(playerid, KShortFarmMenu, DIALOG_STYLE_LIST, "Ladang Farmer - Tanam Bibit",
                                    GREEN"1. "WHITE"Tanam Pumpkin Seeds (50 Bibit + Farm Hoe)\n"GREEN"2. "WHITE"Tanam Mushroom Seeds (50 Bibit + Farm Hoe)\n"GREEN"3. "WHITE"Tanam Cucumber Seeds (50 Bibit + Farm Hoe)\n"GREEN"4. "WHITE"Tanam Egg Plant Seeds (50 Bibit + Farm Hoe)",
                                    "Tanam", "Tutup");
        case KACT_CARGO_GET:     cmd_cargo(playerid, "get");
        case KACT_CARGO_PLACE:   cmd_cargo(playerid, "place");
        case KACT_CARGO_LIST:    cmd_cargo(playerid, "list");
        case KACT_LUMBER_LOAD:   cmd_loadtree(playerid, "");
        case KACT_LUMBER_SAW:    cmd_buychainsaw(playerid, "");
        case KACT_KURIR_DEPOT:   cmd_kurir(playerid, "start");
        case KACT_RENTAL:        cmd_rentveh(playerid, "");
        case KACT_DEALERSHIP:    cmd_buycar(playerid, "");
        case KACT_TRUNK:         CallLocalFunction("KajurVehStor_Open", "ddd", playerid, 1, 0);
        case KACT_FORENSIC_SCAN: CallLocalFunction("cmd_forensik", "ds", playerid, "\1");
        case KACT_FORENSIC_WIPE: CallLocalFunction("cmd_bersihkantkp", "ds", playerid, "\1");
        case KACT_PRISON_WORK:   CallLocalFunction("cmd_kerjasosial", "ds", playerid, "\1");
        case KACT_HOME_SAFE:     CallLocalFunction("cmd_brankas", "ds", playerid, "\1");
        case KACT_KOST:          CallLocalFunction("cmd_kost", "ds", playerid, "\1");
        case KACT_HEIST:         CallLocalFunction("cmd_heist", "ds", playerid, "\1");
        case KACT_BILLIARD:      CallLocalFunction("cmd_billiard", "ds", playerid, "\1");
        case KACT_SIDEJOB_PT:    CallLocalFunction("cmd_kerjasidejob", "ds", playerid, "\1");
        case KACT_URANIUM:       CallLocalFunction("cmd_uranium", "ds", playerid, "\1");
        case KACT_SKYCLEAN:      CallLocalFunction("cmd_windowjob", "ds", playerid, "\1");
        case KACT_DIVER_DOCK:    CallLocalFunction("cmd_diverjob", "ds", playerid, "\1");
        case KACT_DIVER_NODE:    CallLocalFunction("cmd_salvage", "ds", playerid, "\1");
        case KACT_PAWNSHOP:      CallLocalFunction("cmd_pawnshop", "ds", playerid, "\1");
    }
    return 1;
}

static KShort_ExecuteVeh(playerid)
{
    new dummy[64];
    new act = KShort_DetectVehAction(playerid, dummy, sizeof(dummy));
    if (act == KVACT_NONE) return 0;

    switch (act) {
        case KVACT_GARKOT: CallLocalFunction("KajurGarkot_TryOpen", "d", playerid);
        case KVACT_TOLL: cmd_paytoll(playerid, "");
        case KVACT_REFUEL: {
            new vehid = GetPlayerVehicleID(playerid);
            if (PlayerData[playerid][pRefill] == INVALID_VEHICLE_ID && GetEngineStatus(vehid)) {
                SetEngineStatus(vehid, 0);
                ShowKajurToast(playerid, TOAST_INFO, "POM BENSIN", "Mesin dimatikan otomatis untuk mengisi bahan bakar.", 2800);
            }
            cmd_refuel(playerid, "");
        }
        case KVACT_DRIVETHRU:     cmd_buy(playerid, "");
        case KVACT_FORKLIFT:      cmd_loadcrate(playerid, "");
        case KVACT_LUMBER_UNLOAD: cmd_unloadtree(playerid, "");
        case KVACT_LUMBER_WOOD: {
            new vehid = GetPlayerVehicleID(playerid);
            if (CoreVehicles[vehid][vehWood] >= 5) cmd_deliverywood(playerid, "");
            else cmd_getwood(playerid, "");
        }
        case KVACT_TRUCK_ATTACH:   cmd_attachtrailer(playerid, "");
        case KVACT_TRUCK_MISSIONS: cmd_missions(playerid);
        case KVACT_GLOVEBOX:       CallLocalFunction("KajurVehStor_Open", "ddd", playerid, 0, 0);
    }
    return 1;
}

// ========================= LIVE FLOATING CONTEXT PILL =========================

static KShort_HideHint(playerid)
{
    if (gKShort_HintTD[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawDestroy(playerid, gKShort_HintTD[playerid]);
        gKShort_HintTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    }
    gKShort_LastText[playerid][0] = EOS;
    return 1;
}

forward KajurUI_SetModalBusy(playerid, bool:busy);
public KajurUI_SetModalBusy(playerid, bool:busy)
{
    if (playerid < 0 || playerid >= MAX_PLAYERS) return 0;
    g_KajurExtraUIOpen[playerid] = busy;
    if (busy) KShort_HideHint(playerid);
    return 1;
}

static KShort_ShowHint(playerid, const text[])
{
    if (!strcmp(gKShort_LastText[playerid], text, false) && gKShort_HintTD[playerid] != PlayerText:INVALID_TEXT_DRAW)
        return 1;

    format(gKShort_LastText[playerid], 64, "%s", text);

    if (gKShort_HintTD[playerid] == PlayerText:INVALID_TEXT_DRAW) {
        gKShort_HintTD[playerid] = CreatePlayerTextDraw(playerid, 320.0, 344.0, text);
        PlayerTextDrawFont(playerid, gKShort_HintTD[playerid], 1);
        PlayerTextDrawLetterSize(playerid, gKShort_HintTD[playerid], 0.175, 0.88);
        PlayerTextDrawAlignment(playerid, gKShort_HintTD[playerid], 2);
        PlayerTextDrawColor(playerid, gKShort_HintTD[playerid], 0xF8FAFCFF);
        PlayerTextDrawUseBox(playerid, gKShort_HintTD[playerid], 1);
        PlayerTextDrawBoxColor(playerid, gKShort_HintTD[playerid], 0x07120BD8);
        PlayerTextDrawTextSize(playerid, gKShort_HintTD[playerid], 0.0, 210.0);
        PlayerTextDrawSetOutline(playerid, gKShort_HintTD[playerid], 0);
        PlayerTextDrawSetShadow(playerid, gKShort_HintTD[playerid], 0);
        PlayerTextDrawSetProportional(playerid, gKShort_HintTD[playerid], 1);
        PlayerTextDrawShow(playerid, gKShort_HintTD[playerid]);
    } else {
        PlayerTextDrawSetString(playerid, gKShort_HintTD[playerid], text);
        PlayerTextDrawShow(playerid, gKShort_HintTD[playerid]);
    }
    return 1;
}

forward KajurShort_HintTick();
public KajurShort_HintTick()
{
    new hint[64];
    foreach (new p : Player) {
        if (!IsPlayerConnected(p) || !SQL_IsCharacterLogged(p) || !IsPlayerSpawned(p)) {
            KShort_HideHint(p);
            continue;
        }
        if (KShort_IsUIBusy(p) || PlayerData[p][pInjured] || PlayerData[p][pHospital] != -1) {
            KShort_HideHint(p);
            continue;
        }

        new pState = GetPlayerState(p);
        hint[0] = EOS;
        if (pState == PLAYER_STATE_ONFOOT) {
            KShort_DetectFootAction(p, hint, sizeof(hint));
        } else if (pState == PLAYER_STATE_DRIVER) {
            KShort_DetectVehAction(p, hint, sizeof(hint));
        }

        if (hint[0] != EOS) KShort_ShowHint(p, hint);
        else KShort_HideHint(p);
    }
    return 1;
}

// ========================= HOOKS & HELP COMMAND =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    gKShort_Timer = SetTimer("KajurShort_HintTick", 900, true);
    print("[Green Line Module] Android+PC Universal Job & Service Shortcuts loaded (/shortcut, /kontrol).");
    return 1;
}

hook OnGameModeExit()
{
    if (gKShort_Timer != -1) { KillTimer(gKShort_Timer); gKShort_Timer = -1; }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKShort_HintTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKShort_LastText[playerid][0] = EOS;
    gKShort_LastTick[playerid] = 0;
    g_KajurExtraUIOpen[playerid] = false;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    g_KajurExtraUIOpen[playerid] = false;
    KShort_HideHint(playerid);
    return 1;
}

hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 1;

    if (KShort_IsUIBusy(playerid) || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pCuffed])
        return 1;

    new pState = GetPlayerState(playerid);
    new tick = GetTickCount();

    if (pState == PLAYER_STATE_ONFOOT) {
        new bool:altP = ((newkeys & KEY_WALK) && !(oldkeys & KEY_WALK));
        new bool:nP   = ((newkeys & KEY_NO) && !(oldkeys & KEY_NO) && (GetPlayerSpecialAction(playerid) != SPECIAL_ACTION_DUCK || Plant_Nearest(playerid) != -1));

        if (altP || nP) {
            if (tick - gKShort_LastTick[playerid] < 450) return 1;
            // Let Badside interact handler take priority if standing right at a Badside NPC/machine
            if (CallLocalFunction("KajurBadside_HasNearby", "d", playerid)) return 1;

            if (KShort_ExecuteFoot(playerid)) {
                gKShort_LastTick[playerid] = tick;
                return 1;
            }
        }
    } else if (pState == PLAYER_STATE_DRIVER) {
        new bool:nVeh = ((newkeys & KEY_NO) && !(oldkeys & KEY_NO));
        new bool:twoV = ((newkeys & KEY_SUBMISSION) && !(oldkeys & KEY_SUBMISSION));

        if (nVeh || twoV) {
            if (tick - gKShort_LastTick[playerid] < 450) return 1;
            if (KShort_ExecuteVeh(playerid)) {
                gKShort_LastTick[playerid] = tick;
                return 1;
            }
        }
    }
    return 1;
}

CMD:shortcut(playerid, params[])
{
    new body[1024];
    format(body, sizeof(body),
        ""CYAN"=== PANDUAN KONTROL SIMPEL (PC & ANDROID) ===\n\n\
        "YELLOW"[TOMBOL UTAMA - JALAN KAKI]\n\
        "WHITE"- "CYAN"[ALT] (PC) / [N] (Android)"WHITE"\tSatu Tombol Interaksi (Garkot, Toko, Bank, Kerja)\n\
        - "CYAN"[Y]"WHITE"\t\t\tBuka Tas / Inventory 3D\n\
        - "CYAN"[H]"WHITE"\t\t\tMasuk / Keluar Pintu Bangunan\n\
        - "CYAN"[H] 2x Cepat / [MMB]"WHITE"\tBuka Radial Menu Cepat (/rad)\n\n\
        "YELLOW"[TOMBOL DALAM KENDARAAN]\n\
        "WHITE"- "CYAN"[Y]"WHITE"\t\t\tMenu Kendaraan (Mesin / Kunci / Lampu)\n\
        - "CYAN"[N] / [2]"WHITE"\t\tSimpan Garkot, Isi Bensin, Tol, Drive-Thru, Kerja\n\n\
        "YELLOW"[3 TABLET TERPISAH SESUAI ROLE]\n\
        "WHITE"- "CYAN"/tablet"WHITE"\t\tTablet Warga (Tagihan Cash/Bank, Wallet, Dokumen, 911)\n\
        - "GREEN"/restotab (/kasir)"WHITE"\tTablet Kasir Resto (Khusus Pegawai Role Resto)\n\
        - "YELLOW"/mdt (/mdc)"WHITE"\t\tTablet MDT Dinas (Khusus Fraksi Goodside On-Duty)\n\
        - "CYAN"/garkot"WHITE"\t\tBuka Garasi Kota 3D | "CYAN"/fveh /armory /farmasi"WHITE" (Fraksi)");
    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "Green Line Roleplay - Panduan Tombol & Tablet", body, "Mengerti", "");
    return 1;
}

CMD:kontrol(playerid, params[])
    return cmd_shortcut(playerid, params);
