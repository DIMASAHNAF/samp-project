/*==============================================================================
    Kajur Roleplay - Modern Black Market & 3-Tier Gang Weapon Crafting
    Developer: hotwill
    Module: modules/kajur/badside_blackmarket.pwn

    Features:
      - Physical-Only RP Access (NO remote buy, NO Greenzone access!):
          * Default Broker Actor inside Black Market Interior (/goto blackmarket:
            308.21, 1121.27, 1083.88, Int 5, VW 7108)
          * Admin can place additional secret LS Black Market Brokers via
            /addbm [nama] & /delbm (persisted in MySQL `kajur_blackmarkets`)
          * Shortcut Key [L-ALT] or /blackmarket right beside a Broker Actor
      - Small-Dollar Realistic Economy & Gang Tier Gating (gang_weapons.pwn):
          * Materials Senjata: $8 / mat (payable with Cash OR Red Dirty Money!)
          * Class 1 (CS / Gang Tier 1+): Knife, Bat, 9mm Pistol, Silenced 9mm
          * Class 2 (Unofficial Gang Tier 2+): Desert Eagle, Shotgun, Micro UZI, Tec-9
          * Class 3 (Official Gang Tier 3 ONLY): MP5, AK-47, M4, Country Rifle
          * Ammo Reload Crafting for currently held firearm
          * Criminal Tools: Lockpick, Kain Penutup, Crowbar, Armored Vest
==============================================================================*/

#if defined _KAJUR_BM_INC
    #endinput
#endif
#define _KAJUR_BM_INC

#define MAX_BM_BROKERS      10
#define BM_MAT_UNIT_PRICE   8

enum E_BM_BROKER {
    bool:bmExists,
    bmSQLID,
    bmName[32],
    Float:bmPos[4],
    bmInt,
    bmVW,
    bmActor,
    Text3D:bmLabel
};

static gBMBrokers[MAX_BM_BROKERS][E_BM_BROKER];

enum E_BM_WEP_RECIPE {
    bwName[20],
    bwWeaponID,
    bwClass,       // 1=Class1, 2=Class2 (Tier2+), 3=Class3 (Tier3 ONLY)
    bwMats,
    bwCash,
    bwAmmo
};

static const gBMRecipes[][E_BM_WEP_RECIPE] = {
    {"Knife",          4,  1, 40,  150,  1},
    {"Baseball Bat",   5,  1, 30,  100,  1},
    {"9mm Pistol",     22, 1, 120, 650,  50},
    {"Silenced 9mm",   23, 1, 150, 850,  50},
    {"Desert Eagle",   24, 2, 240, 1400, 35},
    {"Shotgun",        25, 2, 280, 1650, 30},
    {"Micro UZI",      28, 2, 260, 1550, 90},
    {"Tec-9",          32, 2, 260, 1550, 90},
    {"MP5",            29, 3, 360, 2400, 120},
    {"AK-47",          30, 3, 480, 3200, 120},
    {"M4 Carbine",     31, 3, 520, 3600, 120},
    {"Country Rifle",  33, 3, 380, 2600, 35}
};

static bool:gBM_Crafting[MAX_PLAYERS] = {false, ...};
static gBM_CraftTimer[MAX_PLAYERS] = {-1, ...};
static gBM_PendingIdx[MAX_PLAYERS] = {-1, ...};
static gBM_PendingMatQty[MAX_PLAYERS] = {0, ...};

// ========================= HELPERS =========================

static bool:KajurBM_InGreenzone(playerid)
{
    for (new j = 0; j < MAX_GREENZONE; j++) {
        if (IsPlayerInDynamicArea(playerid, GreenZoneArea[j]))
            return true;
    }
    return false;
}

static KajurBM_GetPlayerAllowedClass(playerid)
{
    if (AccountData[playerid][pAdmin] >= 6) return 3;
    new fid = PlayerData[playerid][pFaction];
    if (fid == -1 || GetFactionType(playerid) != FACTION_GANG)
        return 1; // Citizens with CS can craft Class 1 only

    new tier = g_KajurGangTier[fid];
    if (tier >= GANG_TIER_OFFICIAL) return 3;
    if (tier >= GANG_TIER_UNOFFICIAL) return 2;
    return 1;
}

static KajurBM_Nearest(playerid, Float:range = 3.5)
{
    new intr = GetPlayerInterior(playerid), vw = GetPlayerVirtualWorld(playerid);
    for (new i = 0; i < MAX_BM_BROKERS; i++) {
        if (gBMBrokers[i][bmExists] && gBMBrokers[i][bmInt] == intr && gBMBrokers[i][bmVW] == vw) {
            if (IsPlayerInRangeOfPoint(playerid, range, gBMBrokers[i][bmPos][0], gBMBrokers[i][bmPos][1], gBMBrokers[i][bmPos][2]))
                return i;
        }
    }
    return -1;
}

forward KajurBM_IsNear(playerid, Float:range);
public KajurBM_IsNear(playerid, Float:range)
{
    return (KajurBM_Nearest(playerid, range) != -1) ? 1 : 0;
}

static KajurBM_SpawnVisual(slot)
{
    if (!gBMBrokers[slot][bmExists]) return 0;
    if (IsValidDynamicActor(gBMBrokers[slot][bmActor])) DestroyDynamicActor(gBMBrokers[slot][bmActor]);
    if (IsValidDynamic3DTextLabel(gBMBrokers[slot][bmLabel])) DestroyDynamic3DTextLabel(gBMBrokers[slot][bmLabel]);

    gBMBrokers[slot][bmActor] = CreateDynamicActor(
        294, gBMBrokers[slot][bmPos][0], gBMBrokers[slot][bmPos][1], gBMBrokers[slot][bmPos][2], gBMBrokers[slot][bmPos][3],
        1, 100.0, gBMBrokers[slot][bmVW], gBMBrokers[slot][bmInt]
    );
    ApplyDynamicActorAnimation(gBMBrokers[slot][bmActor], "DEALER", "DEALER_IDLE", 4.1, 1, 0, 0, 0, 0);

    gBMBrokers[slot][bmLabel] = CreateDynamic3DTextLabel(
        sprintf("[BLACK MARKET - %s]\n"WHITE"Rakit Senjata Class 1-3, Ammo & Materials\n"RED"Tekan [L-ALT] "WHITE"atau "YELLOW"/blackmarket", gBMBrokers[slot][bmName]),
        X11_TOMATO_1, gBMBrokers[slot][bmPos][0], gBMBrokers[slot][bmPos][1], gBMBrokers[slot][bmPos][2] + 1.05,
        8.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, gBMBrokers[slot][bmVW], gBMBrokers[slot][bmInt]
    );
    return 1;
}

static KajurBM_OpenMain(playerid)
{
    if (gBM_Crafting[playerid])
        return SendErrorMessage(playerid, "Kamu sedang merakit senjata, tunggu selesai!");

    if (KajurBM_InGreenzone(playerid))
        return SendErrorMessage(playerid, "Akses Black Market dilarang di area Greenzone!");

    if (PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Kamu sedang On-Duty Faksi! Tidak bisa mengakses Black Market.");

    if (PlayerData[playerid][pScore] < 3 || !PlayerData[playerid][pStory])
        return SendErrorMessage(playerid, "Butuh minimal Level 3 dan Character Story aktif untuk mengakses Black Market!");

    new maxCls = KajurBM_GetPlayerAllowedClass(playerid);
    new body[512];
    format(body, sizeof(body),
        ""YELLOW"1. Beli Materials Senjata\t"GREEN"$%d / mat\n\
        "RED"2. Rakit Senjata Ilegal\t"CYAN"Akses s/d Class %d\n\
        "CYAN"3. Rakit Peluru (Senjata di Tangan)\t"WHITE"Isi Ulang Ammo\n\
        "WHITE"4. Beli Alat Kriminal Khusus\t"YELLOW"Lockpick / Tablet Balap / Vest\n\
        "YELLOW"5. Lebur Metal Scrap -> Materials\t"GREEN"2x Scrap = 12 Materials",
        BM_MAT_UNIT_PRICE, maxCls);

    Dialog_Show(playerid, KajurBMMain, DIALOG_STYLE_TABLIST, "Black Market - Green Line Underground", body, "Pilih", "Tutup");
    return 1;
}

forward KajurBM_TryInteract(playerid);
public KajurBM_TryInteract(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;
    if (IsPlayerInAnyVehicle(playerid)) return 0;

    if (KajurBM_Nearest(playerid, 3.5) == -1) return 0;

    KajurBM_OpenMain(playerid);
    return 1;
}

// ========================= DIALOGS =========================

Dialog:KajurBMMain(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (KajurBM_Nearest(playerid, 4.5) == -1 && AccountData[playerid][pAdmin] < 5)
        return SendErrorMessage(playerid, "Kamu menjauh dari Broker Black Market!");

    switch (listitem) {
        case 0: {
            Dialog_Show(playerid, KajurBMMats, DIALOG_STYLE_TABLIST_HEADERS, "Black Market - Beli Materials",
                "Paket Materials\tHarga (Cash / Dirty)\n\
                50 Materials\t"GREEN"$400\n\
                100 Materials\t"GREEN"$800\n\
                250 Materials\t"GREEN"$2,000\n\
                500 Materials\t"GREEN"$4,000",
                "Pilih Bayar", "Kembali");
        }
        case 1: {
            new maxCls = KajurBM_GetPlayerAllowedClass(playerid);
            new list[1536];
            strcat(list, "Senjata\tClass\tMaterials\tBiaya Cash\n");
            for (new i = 0; i < sizeof(gBMRecipes); i++) {
                new bool:locked = (gBMRecipes[i][bwClass] > maxCls);
                format(list, sizeof(list), "%s%s%s\t%sClass %d\t%d mats\t%s\n",
                    list,
                    locked ? RED"[LOCK] " : GREEN,
                    gBMRecipes[i][bwName],
                    locked ? RED : CYAN,
                    gBMRecipes[i][bwClass],
                    gBMRecipes[i][bwMats],
                    FormatNumber(gBMRecipes[i][bwCash]));
            }
            Dialog_Show(playerid, KajurBMCraftWep, DIALOG_STYLE_TABLIST_HEADERS, "Black Market - Rakit Senjata (Sesuai Tier Geng)", list, "Rakit", "Kembali");
        }
        case 2: {
            new wepid = GetPlayerWeapon(playerid);
            if (wepid < 22 || wepid > 34)
                return ShowKajurToast(playerid, TOAST_ERROR, "PEGANG SENJATA", "Pegang senjata api di tanganmu dulu untuk merakit peluru!", 3500);

            new slot = g_aWeaponSlots[wepid];
            if (PlayerGuns[playerid][slot][weapon_id] != wepid)
                return ShowKajurToast(playerid, TOAST_ERROR, "SENJATA TIDAK VALID", "Senjata di tangan tidak terdaftar di sistem senjata player.", 3500);

            new bool:isHeavy = (wepid == 29 || wepid == 30 || wepid == 31 || wepid == 33 || wepid == 34);
            new matCost = isHeavy ? 60 : 35;
            new cashCost = isHeavy ? 320 : 180;
            new addAmmo = isHeavy ? 45 : 30;

            if (Inventory_Count(playerid, "Materials") < matCost)
                return ShowKajurToast(playerid, TOAST_ERROR, "MATERIALS KURANG", sprintf("Butuh %d Materials untuk merakit +%d peluru %s.", matCost, addAmmo, ReturnWeaponName(wepid)), 3500);
            if (GetMoney(playerid) < cashCost)
                return ShowKajurToast(playerid, TOAST_ERROR, "CASH KURANG", sprintf("Butuh %s Cash untuk biaya perakitan peluru.", FormatNumber(cashCost)), 3500);

            Inventory_Remove(playerid, "Materials", matCost);
            GiveMoney(playerid, -cashCost);
            PlayerGuns[playerid][slot][weapon_ammo] += addAmmo;
            SavePlayerWeapon(playerid);

            ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1800, 1);
            PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);
            SendServerMessage(playerid, "Berhasil merakit "YELLOW"+%d peluru %s "WHITE"(%d Materials + %s). Total peluru: %d.", addAmmo, ReturnWeaponName(wepid), matCost, FormatNumber(cashCost), PlayerGuns[playerid][slot][weapon_ammo]);
            ShowKajurToast(playerid, TOAST_SUCCESS, "PELURU DIRAKIT", sprintf("+%d Ammo untuk %s!", addAmmo, ReturnWeaponName(wepid)), 3500);
        }
        case 3: {
            Dialog_Show(playerid, KajurBMTools, DIALOG_STYLE_TABLIST_HEADERS, "Black Market - Peralatan Kriminal",
                "Alat\tKegunaan\tHarga\n\
                Lockpick\tBuka Borgol & Rampok Brankas\t"GREEN"$220\n\
                Kain Penutup\tTutup Mata Sandera (/blindfold)\t"GREEN"$100\n\
                Crowbar\tLinggis Pembobol & Kargo\t"GREEN"$300\n\
                Armored Vest\tRompi Anti Peluru (+100 Armor)\t"GREEN"$900\n\
                Tablet Balap\tAkses Balapan Liar & Buat Track (/balapan)\t"GREEN"$1,200",
                "Beli", "Kembali");
        }
        case 4: {
            new scrap = Inventory_Count(playerid, "Metal Scrap");
            if (scrap < 2)
                return ShowKajurToast(playerid, TOAST_ERROR, "METAL SCRAP KURANG", "Butuh minimal 2x Metal Scrap (beli diam-diam dari Penyelam Laut)!", 4200);

            new pairs = scrap / 2;
            new usedScrap = pairs * 2;
            new outMats = pairs * 12;
            if (Inventory_Add(playerid, "Materials", 11746, outMats) == -1) return 1;
            Inventory_Remove(playerid, "Metal Scrap", usedScrap);

            ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 1800, 1);
            PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);
            SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s melebur potongan Metal Scrap secara rahasia menjadi bahan Materials senjata.", ReturnName(playerid, 0, 1));
            SendServerMessage(playerid, "Berhasil melebur "YELLOW"%dx Metal Scrap "WHITE"menjadi "GREEN"+%d Materials "WHITE"senjata/ammo!", usedScrap, outMats);
            ShowKajurToast(playerid, TOAST_SUCCESS, "METAL SCRAP DILEBUR!", sprintf("%dx Metal Scrap -> +%d Materials siap rakit senjata!", usedScrap, outMats), 4500);
        }
    }
    return 1;
}

Dialog:KajurBMMats(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurBM_OpenMain(playerid);

    static const qtys[4] = { 50, 100, 250, 500 };
    if (listitem < 0 || listitem >= 4) return 1;

    gBM_PendingMatQty[playerid] = qtys[listitem];
    new cost = qtys[listitem] * BM_MAT_UNIT_PRICE;
    Dialog_Show(playerid, KajurBMMatsPay, DIALOG_STYLE_LIST, "Metode Pembayaran Materials",
        sprintf(""GREEN"Bayar Pakai Cash Bersih (%s)\n"RED"Bayar Pakai Dirty Money (%s)", FormatNumber(cost), FormatNumber(cost)),
        "Bayar", "Batal");
    return 1;
}

Dialog:KajurBMMatsPay(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurBM_OpenMain(playerid);
    new qty = gBM_PendingMatQty[playerid];
    gBM_PendingMatQty[playerid] = 0;
    if (qty <= 0) return 1;

    new cost = qty * BM_MAT_UNIT_PRICE;
    if (listitem == 0) {
        if (GetMoney(playerid) < cost)
            return ShowKajurToast(playerid, TOAST_ERROR, "CASH KURANG", sprintf("Butuh %s Cash Bersih!", FormatNumber(cost)), 3200);
        if (Inventory_Add(playerid, "Materials", 11746, qty) == -1) return 1;
        GiveMoney(playerid, -cost);
    } else {
        if (Inventory_Count(playerid, "Dirty Money") < cost)
            return ShowKajurToast(playerid, TOAST_ERROR, "DIRTY MONEY KURANG", sprintf("Butuh %s Dirty Money!", FormatNumber(cost)), 3200);
        if (Inventory_Add(playerid, "Materials", 11746, qty) == -1) return 1;
        Inventory_Remove(playerid, "Dirty Money", cost);
    }

    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    SendServerMessage(playerid, "Berhasil membeli "YELLOW"%d Materials "WHITE"di Black Market seharga %s.", qty, FormatNumber(cost));
    ShowKajurToast(playerid, TOAST_SUCCESS, "MATERIALS DIBELI", sprintf("+%d Materials siap rakit senjata!", qty), 3500);
    return 1;
}

Dialog:KajurBMCraftWep(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurBM_OpenMain(playerid);
    if (listitem < 0 || listitem >= sizeof(gBMRecipes)) return 1;

    new maxCls = KajurBM_GetPlayerAllowedClass(playerid);
    if (gBMRecipes[listitem][bwClass] > maxCls) {
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_ERROR, "TIER GENG TIDAK CUKUP", sprintf("%s butuh Class %d! (Aksesmu saat ini: Class %d - cek /ganginfo).", gBMRecipes[listitem][bwName], gBMRecipes[listitem][bwClass], maxCls), 4500);
        return 1;
    }

    new wepid = gBMRecipes[listitem][bwWeaponID];
    if (PlayerHasWeapon(playerid, wepid) || PlayerHasWeaponInSlot(playerid, wepid))
        return ShowKajurToast(playerid, TOAST_WARNING, "SLOT SENJATA TERISI", "Kamu sudah membawa senjata di slot yang sama! Simpan dulu.", 3500);

    new mats = gBMRecipes[listitem][bwMats];
    new cash = gBMRecipes[listitem][bwCash];
    if (Inventory_Count(playerid, "Materials") < mats)
        return ShowKajurToast(playerid, TOAST_ERROR, "MATERIALS KURANG", sprintf("Butuh %d Materials (Punya: %d).", mats, Inventory_Count(playerid, "Materials")), 3500);
    if (GetMoney(playerid) < cash)
        return ShowKajurToast(playerid, TOAST_ERROR, "CASH KURANG", sprintf("Butuh biaya perakitan %s Cash.", FormatNumber(cash)), 3500);

    Inventory_Remove(playerid, "Materials", mats);
    GiveMoney(playerid, -cash);

    gBM_Crafting[playerid] = true;
    gBM_PendingIdx[playerid] = listitem;
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 1, 0, 0, 0, 0, 1);
    ShowKajurToast(playerid, TOAST_INFO, "MERAKIT SENJATA...", sprintf("Merakit %s (4 detik)...", gBMRecipes[listitem][bwName]), 4000);
    SendNearbyMessage(playerid, 14.0, X11_PLUM, "* %s mulai merakit komponen senjata ilegal di meja Black Market.", ReturnName(playerid, 0, 1));

    if (gBM_CraftTimer[playerid] != -1) KillTimer(gBM_CraftTimer[playerid]);
    gBM_CraftTimer[playerid] = SetTimerEx("KajurBM_FinishCraft", 4000, false, "d", playerid);
    return 1;
}

forward KajurBM_FinishCraft(playerid);
public KajurBM_FinishCraft(playerid)
{
    gBM_CraftTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid) || !gBM_Crafting[playerid]) return 0;

    gBM_Crafting[playerid] = false;
    ClearAnimations(playerid, 1);

    new idx = gBM_PendingIdx[playerid];
    gBM_PendingIdx[playerid] = -1;
    if (idx < 0 || idx >= sizeof(gBMRecipes)) return 0;

    GivePlayerWeaponEx(playerid, gBMRecipes[idx][bwWeaponID], gBMRecipes[idx][bwAmmo], WEAPON_DURABILITY);
    PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);

    SendServerMessage(playerid, "Senjata "RED"%s "WHITE"(Class %d | %d peluru) selesai dirakit!", gBMRecipes[idx][bwName], gBMRecipes[idx][bwClass], gBMRecipes[idx][bwAmmo]);
    ShowKajurToast(playerid, TOAST_SUCCESS, "SENJATA SELESAI!", sprintf("%s (%d ammo) siap digunakan!", gBMRecipes[idx][bwName], gBMRecipes[idx][bwAmmo]), 4500);
    return 1;
}

Dialog:KajurBMTools(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurBM_OpenMain(playerid);
    if (listitem < 0 || listitem >= 5) return 1;

    static const tNames[5][20] = { "Lockpick", "Kain Penutup", "Crowbar", "Armored Vest", "Tablet Balap" };
    static const tModels[5]    = { 19627, 18911, 18634, 19142, 19893 };
    static const tPrices[5]    = { 220, 100, 300, 900, 1200 };

    if (GetMoney(playerid) < tPrices[listitem])
        return ShowKajurToast(playerid, TOAST_ERROR, "CASH KURANG", sprintf("Butuh %s Cash!", FormatNumber(tPrices[listitem])), 3200);

    if (Inventory_Add(playerid, tNames[listitem], tModels[listitem], 1) == -1) return 1;
    GiveMoney(playerid, -tPrices[listitem]);
    PlayerPlaySound(playerid, 5201, 0.0, 0.0, 0.0);
    if (listitem == 4) {
        SendServerMessage(playerid, "Membeli "YELLOW"1x Tablet Balap "WHITE"seharga %s. Ketik "CYAN"/balapan "WHITE"untuk membuka jaringan balap liar!", FormatNumber(tPrices[listitem]));
        ShowKajurToast(playerid, TOAST_SUCCESS, "TABLET BALAP DIBELI!", "Gunakan /balapan untuk melihat Map GTA & membuat track balap liar!", 4500);
    } else {
        SendServerMessage(playerid, "Membeli "YELLOW"1x %s "WHITE"seharga %s.", tNames[listitem], FormatNumber(tPrices[listitem]));
    }
    return 1;
}

// ========================= MYSQL LOADERS & HOOKS =========================

forward KajurBM_DelayLoad();
public KajurBM_DelayLoad()
{
    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_blackmarkets`", "KajurBM_OnLoad");
    return 1;
}

forward KajurBM_OnLoad();
public KajurBM_OnLoad()
{
    // Always spawn default Black Market Broker inside /goto blackmarket interior
    gBMBrokers[0][bmExists] = true;
    gBMBrokers[0][bmSQLID] = 0;
    format(gBMBrokers[0][bmName], 32, "Underground Arms");
    gBMBrokers[0][bmPos][0] = 309.85;
    gBMBrokers[0][bmPos][1] = 1121.25;
    gBMBrokers[0][bmPos][2] = 1083.88;
    gBMBrokers[0][bmPos][3] = 90.0;
    gBMBrokers[0][bmInt] = 5;
    gBMBrokers[0][bmVW] = 7108;
    KajurBM_SpawnVisual(0);

    new rows = cache_num_rows();
    for (new r = 0; r < rows && (r + 1) < MAX_BM_BROKERS; r++) {
        new s = r + 1;
        gBMBrokers[s][bmExists] = true;
        cache_get_value_int(r, "id", gBMBrokers[s][bmSQLID]);
        cache_get_value_name(r, "name", gBMBrokers[s][bmName], 32);
        cache_get_value_float(r, "x", gBMBrokers[s][bmPos][0]);
        cache_get_value_float(r, "y", gBMBrokers[s][bmPos][1]);
        cache_get_value_float(r, "z", gBMBrokers[s][bmPos][2]);
        cache_get_value_float(r, "a", gBMBrokers[s][bmPos][3]);
        cache_get_value_int(r, "interior", gBMBrokers[s][bmInt]);
        cache_get_value_int(r, "vw", gBMBrokers[s][bmVW]);
        KajurBM_SpawnVisual(s);
    }
    printf("*** [GL:RP Black Market] %d Black Market Broker(s) loaded.", rows + 1);
    return 1;
}

forward KajurBM_OnCreated(slot);
public KajurBM_OnCreated(slot)
{
    if (slot >= 0 && slot < MAX_BM_BROKERS && gBMBrokers[slot][bmExists]) {
        gBMBrokers[slot][bmSQLID] = cache_insert_id();
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    for (new i = 0; i < MAX_BM_BROKERS; i++) {
        gBMBrokers[i][bmExists] = false;
        gBMBrokers[i][bmActor] = INVALID_STREAMER_ID;
        gBMBrokers[i][bmLabel] = Text3D:INVALID_3DTEXT_ID;
    }

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_blackmarkets` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `name` VARCHAR(32) NOT NULL DEFAULT 'Underground Arms',\
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `a` FLOAT NOT NULL,\
            `interior` INT(11) NOT NULL DEFAULT 0, `vw` INT(11) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    SetTimer("KajurBM_DelayLoad", 2600, false);
    print("[Green Line Module] Modern Black Market & 3-Tier Weapon Crafting loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gBM_Crafting[playerid] = false;
    gBM_CraftTimer[playerid] = -1;
    gBM_PendingIdx[playerid] = -1;
    gBM_PendingMatQty[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gBM_CraftTimer[playerid] != -1) { KillTimer(gBM_CraftTimer[playerid]); gBM_CraftTimer[playerid] = -1; }
    gBM_Crafting[playerid] = false;
    return 1;
}

// ========================= COMMANDS =========================

CMD:blackmarket(playerid, params[])
{
    if (KajurBM_Nearest(playerid, 4.0) == -1 && AccountData[playerid][pAdmin] < 5)
        return SendErrorMessage(playerid, "Kamu harus berada di depan Broker Black Market (tekan [L-ALT])!");

    return KajurBM_OpenMain(playerid);
}

CMD:bmcraft(playerid, params[])
    return cmd_blackmarket(playerid, params);

CMD:addbm(playerid, params[])
{
    if (CheckAdmin(playerid, 7)) return PermissionError(playerid);
    if (KajurBM_InGreenzone(playerid))
        return SendErrorMessage(playerid, "Tidak boleh memasang Black Market di dalam area Greenzone!");

    new bname[32];
    if (sscanf(params, "S(Black Market)[32]", bname))
        return SendSyntaxMessage(playerid, "/addbm [nama broker]");

    new slot = -1;
    for (new i = 1; i < MAX_BM_BROKERS; i++) {
        if (!gBMBrokers[i][bmExists]) { slot = i; break; }
    }
    if (slot == -1) return SendErrorMessage(playerid, "Slot Black Market penuh (maks %d).", MAX_BM_BROKERS);

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);

    gBMBrokers[slot][bmExists] = true;
    format(gBMBrokers[slot][bmName], 32, "%s", bname);
    gBMBrokers[slot][bmPos][0] = x;
    gBMBrokers[slot][bmPos][1] = y;
    gBMBrokers[slot][bmPos][2] = z;
    gBMBrokers[slot][bmPos][3] = a;
    gBMBrokers[slot][bmInt] = GetPlayerInterior(playerid);
    gBMBrokers[slot][bmVW] = GetPlayerVirtualWorld(playerid);
    KajurBM_SpawnVisual(slot);

    new query[256];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_blackmarkets` (`name`,`x`,`y`,`z`,`a`,`interior`,`vw`) VALUES ('%e','%.4f','%.4f','%.4f','%.4f','%d','%d')",
        bname, x, y, z, a, gBMBrokers[slot][bmInt], gBMBrokers[slot][bmVW]);
    mysql_tquery(g_iHandle, query, "KajurBM_OnCreated", "d", slot);

    SendServerMessage(playerid, "Broker Black Market #%d (%s) berhasil dipasang di posisimu!", slot, bname);
    return 1;
}

CMD:delbm(playerid, params[])
{
    if (CheckAdmin(playerid, 7)) return PermissionError(playerid);

    new slot = KajurBM_Nearest(playerid, 4.5);
    if (slot == -1) return SendErrorMessage(playerid, "Tidak ada Broker Black Market di dekatmu.");
    if (slot == 0) return SendErrorMessage(playerid, "Broker Black Market default interior tidak dapat dihapus.");

    if (gBMBrokers[slot][bmSQLID] > 0) {
        new query[96];
        mysql_format(g_iHandle, query, sizeof(query), "DELETE FROM `kajur_blackmarkets` WHERE `id` = '%d'", gBMBrokers[slot][bmSQLID]);
        mysql_tquery(g_iHandle, query);
    }
    if (IsValidDynamicActor(gBMBrokers[slot][bmActor])) DestroyDynamicActor(gBMBrokers[slot][bmActor]);
    if (IsValidDynamic3DTextLabel(gBMBrokers[slot][bmLabel])) DestroyDynamic3DTextLabel(gBMBrokers[slot][bmLabel]);
    gBMBrokers[slot][bmExists] = false;

    SendServerMessage(playerid, "Broker Black Market #%d berhasil dihapus.", slot);
    return 1;
}
