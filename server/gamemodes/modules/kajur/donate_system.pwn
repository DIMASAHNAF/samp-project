/*==============================================================================
    Green Line Roleplay - Integrated Donate, Gold Store, Self-CN, House & Vehicle System
    Module: modules/kajur/donate_system.pwn

    Features:
      - Unified /donate (/donasi, /donatestore) Green Neon Hub & Friendly IDR/Gold Price List
      - Rate Ramah: 1 Gold = Rp 100
      - Self-service Ganti Nama IC (/changename, /cn) via CN Ticket or 100 Gold
      - Self-service Donate Rumah (Small 250G / Medium 400G / Large 600G) at nearest state house
      - Self-service Donate Kendaraan Sport/VIP (350 Gold, curated non-OP catalog)
      - Self-service VIP activation via Gold (150G / 300G / 500G / 1200G), Gate, Mapping,
        Starter Pack, Character Story unlock, Remove Warn, Custom Mask/Plate/Phone
      - Atomic Voucher/Code Redemption (/claimdonate GLD-XXXXXX) integrated with Discord Bot DB
      - Admin Fulfillment & Audit Commands (/givedonate, /createdonatecode, /donatehistory)
      - Full SQL audit logging (`kajur_donate_logs`) + `logs/donate_log.txt`
==============================================================================*/

#if defined _GL_DONATE_SYSTEM_INC
    #endinput
#endif
#define _GL_DONATE_SYSTEM_INC

// Gold prices (1 Gold = Rp 200)
#define GLDON_PRICE_WARN            75
#define GLDON_PRICE_STORY           75
#define GLDON_PRICE_MASK            100
#define GLDON_PRICE_CN              150
#define GLDON_PRICE_PLATE           150
#define GLDON_PRICE_STARTER         150
#define GLDON_PRICE_PHONE           175
#define GLDON_PRICE_VIP1            175
#define GLDON_PRICE_RADIO           250
#define GLDON_PRICE_GATE            250
#define GLDON_PRICE_VIP2            325
#define GLDON_PRICE_HOUSE_SMALL     350
#define GLDON_PRICE_VEHICLE         450
#define GLDON_PRICE_MAPPING         500
#define GLDON_PRICE_VIP3            500
#define GLDON_PRICE_HOUSE_MED       550
#define GLDON_PRICE_BUNDLE_GM       650
#define GLDON_PRICE_HOUSE_LARGE     850
#define GLDON_PRICE_VIP4            1250
#define GLDON_PRICE_THE_HERO        2500

enum E_GLDON_VEH_CATALOG {
    gdModel,
    gdName[24],
    gdCat[16]
};

static const gDon_VehCatalog[][E_GLDON_VEH_CATALOG] = {
    { 560, "Sultan",   "Sport 4-Door" },
    { 562, "Elegy",    "Drift Coupe" },
    { 559, "Jester",   "Tuner Coupe" },
    { 402, "Buffalo",  "Muscle Sport" },
    { 415, "Cheetah",  "Super Sport" },
    { 429, "Banshee",  "Roadster" },
    { 541, "Bullet",   "Supercar" },
    { 451, "Turismo",  "Supercar" },
    { 411, "Infernus", "Flagship" },
    { 522, "NRG-500",  "Sport Bike" },
    { 521, "FCR-900",  "Sport Bike" },
    { 495, "Sandking", "4x4 Offroad" }
};

// Per-player donate state
static bool:gDon_Busy[MAX_PLAYERS] = {false, ...};
static gDon_LastCmdTick[MAX_PLAYERS] = {0, ...};
static gDon_CNTickets[MAX_PLAYERS] = {0, ...};
static bool:gDon_StarterClaimed[MAX_PLAYERS] = {false, ...};
static bool:gDon_MetaLoaded[MAX_PLAYERS] = {false, ...};
static gDon_TargetHouse[MAX_PLAYERS] = {-1, ...};
static gDon_TargetHouseCost[MAX_PLAYERS] = {0, ...};
static gDon_PendingCodeId[MAX_PLAYERS] = {0, ...};
static gDon_PendingCodeStr[MAX_PLAYERS][24];
static gDon_PendingTypeStr[MAX_PLAYERS][16];
static gDon_PendingParam1[MAX_PLAYERS] = {0, ...};
static gDon_PendingParam2[MAX_PLAYERS] = {0, ...};
static gDon_PendingNote[MAX_PLAYERS][128];

// ========================= HELPERS =========================

static GLDon_ResetPlayer(playerid)
{
    gDon_Busy[playerid] = false;
    gDon_LastCmdTick[playerid] = 0;
    gDon_CNTickets[playerid] = 0;
    gDon_StarterClaimed[playerid] = false;
    gDon_MetaLoaded[playerid] = false;
    gDon_TargetHouse[playerid] = -1;
    gDon_TargetHouseCost[playerid] = 0;
    gDon_PendingCodeId[playerid] = 0;
    gDon_PendingCodeStr[playerid][0] = EOS;
    gDon_PendingTypeStr[playerid][0] = EOS;
    gDon_PendingParam1[playerid] = 0;
    gDon_PendingParam2[playerid] = 0;
    gDon_PendingNote[playerid][0] = EOS;
    return 1;
}

static GLDon_GetMaxHouses(playerid)
{
    if (PlayerData[playerid][pVipTime] > 0) {
        if (PlayerData[playerid][pVip] == 2) return MAX_OWNABLE_HOUSES + 1;
        if (PlayerData[playerid][pVip] == 3) return MAX_OWNABLE_HOUSES + 2;
        if (PlayerData[playerid][pVip] == 4) return MAX_OWNABLE_HOUSES + 3;
    }
    return MAX_OWNABLE_HOUSES;
}

static GLDon_GetMaxVehicles(playerid)
{
    if (PlayerData[playerid][pVipTime] > 0) {
        if (PlayerData[playerid][pVip] == 3) return MAX_PLAYER_VEHICLE + 1;
        if (PlayerData[playerid][pVip] == 4) return MAX_PLAYER_VEHICLE + 2;
    }
    return MAX_PLAYER_VEHICLE;
}

static GLDon_GetHousePriceByType(htype)
{
    // HouseData[id][houseType]: 1 = Small, 2 = Medium, 3 = Large
    switch (htype) {
        case 1: return GLDON_PRICE_HOUSE_SMALL;
        case 2: return GLDON_PRICE_HOUSE_MED;
        case 3: return GLDON_PRICE_HOUSE_LARGE;
    }
    return GLDON_PRICE_HOUSE_MED;
}

static GLDon_SaveMeta(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    new query[256];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_donate_meta` (`char_id`, `cn_tickets`, `starter_claimed`) VALUES ('%d', '%d', '%d') ON DUPLICATE KEY UPDATE `cn_tickets` = '%d', `starter_claimed` = '%d'",
        PlayerData[playerid][pID],
        gDon_CNTickets[playerid],
        gDon_StarterClaimed[playerid] ? 1 : 0,
        gDon_CNTickets[playerid],
        gDon_StarterClaimed[playerid] ? 1 : 0
    );
    mysql_tquery(g_iHandle, query);
    return 1;
}

static GLDon_LoadMeta(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0 || gDon_MetaLoaded[playerid])
        return 0;

    new query[160];
    mysql_format(g_iHandle, query, sizeof(query),
        "SELECT `cn_tickets`, `starter_claimed` FROM `kajur_donate_meta` WHERE `char_id` = '%d' LIMIT 1",
        PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, query, "GLDon_OnMetaLoaded", "dd", playerid, PlayerData[playerid][pID]);
    return 1;
}

forward GLDon_OnMetaLoaded(playerid, charid);
public GLDon_OnMetaLoaded(playerid, charid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] != charid)
        return 0;

    gDon_MetaLoaded[playerid] = true;
    if (cache_num_rows() > 0) {
        new sc = 0;
        cache_get_value_int(0, "cn_tickets", gDon_CNTickets[playerid]);
        cache_get_value_int(0, "starter_claimed", sc);
        gDon_StarterClaimed[playerid] = (sc != 0);
    } else {
        gDon_CNTickets[playerid] = 0;
        gDon_StarterClaimed[playerid] = false;
    }
    return 1;
}

forward GLDonate_Log(playerid, const action[], goldDelta, const detail[], const actor[]);
public GLDonate_Log(playerid, const action[], goldDelta, const detail[], const actor[])
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    new query[512];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_donate_logs` (`char_id`, `char_name`, `action`, `detail`, `gold_delta`, `actor`, `created_at`) VALUES ('%d', '%e', '%e', '%e', '%d', '%e', '%d')",
        PlayerData[playerid][pID],
        NormalName(playerid),
        action,
        detail,
        goldDelta,
        actor,
        gettime()
    );
    mysql_tquery(g_iHandle, query);

    Log_Write("logs/donate_log.txt", "[%s] %s (SQL:%d) | %s | Gold:%d | %s | By:%s",
        ReturnDate(), NormalName(playerid), PlayerData[playerid][pID], action, goldDelta, detail, actor);
    return 1;
}

static GLDon_GrantHouse(userid, houseid, const actor[], goldSpent = 0)
{
    if (!Iter_Contains(Houses, houseid) || HouseData[houseid][houseOwner] != 0)
        return 0;

    HouseData[houseid][houseOwner] = GetPlayerSQLID(userid);
    HouseData[houseid][houseLastVisited] = gettime();
    format(HouseData[houseid][houseOwnerName], 32, "%s", NormalName(userid));

    for (new garage = 0; garage != MAX_GARAGE; garage++) {
        if (GarageData[garage][garageExists] && GarageData[garage][garageHouseLink] == HouseData[houseid][houseID]) {
            GarageData[garage][garageOwnerId] = HouseData[houseid][houseOwner];
            format(GarageData[garage][garageOwner], MAX_PLAYER_NAME, "%s", HouseData[houseid][houseOwnerName]);
            Garage_Sync(garage);
        }
    }

    House_Refresh(houseid);
    House_Save(houseid);

    GLDonate_Log(userid, "DONATE_HOUSE", -goldSpent,
        sprintf("House #%d (%s)", houseid, HouseData[houseid][houseAddress]), actor);
    return 1;
}

static GLDon_GrantVehicle(userid, modelid, const actor[], goldSpent = 0)
{
    new Float:px, Float:py, Float:pz, Float:pa;
    GetPlayerPos(userid, px, py, pz);
    GetPlayerFacingAngle(userid, pa);

    new Float:fx = px + (3.2 * floatsin(-pa, degrees));
    new Float:fy = py + (3.2 * floatcos(-pa, degrees));

    new vid = Vehicle_Create(PlayerData[userid][pID], modelid, fx, fy, pz + 0.6, pa, 1, 1, 0, "GL-DONATE");
    if (vid == cellmin)
        return cellmin;

    new vname[32];
    GetVehicleNameByModel(modelid, vname);
    GLDonate_Log(userid, "DONATE_VEHICLE", -goldSpent,
        sprintf("%s (Model:%d, DynID:%d)", vname, modelid, vid), actor);
    return vid;
}

static GLDon_ApplyNameChange(playerid, const newname[], const actor[])
{
    new oldname[MAX_PLAYER_NAME + 1];
    GetPlayerName(playerid, oldname, sizeof(oldname));

    ChangeName(playerid, newname);

    for (new id = 0; id < MAX_BUSINESSES; id++) {
        if (BusinessData[id][bizExists] && BusinessData[id][bizOwner] == GetPlayerSQLID(playerid)) {
            format(BusinessData[id][bOwnerName], MAX_PLAYER_NAME, "%s", newname);
            Business_Refresh(id);
        }
    }
    foreach (new id : Houses) {
        if (HouseData[id][houseOwner] == GetPlayerSQLID(playerid)) {
            format(HouseData[id][houseOwnerName], MAX_PLAYER_NAME, "%s", newname);
            House_Refresh(id);
        }
    }
    for (new id = 0; id < MAX_GARAGE; id++) {
        if (GarageData[id][garageExists] && GarageData[id][garageOwnerId] == GetPlayerSQLID(playerid)) {
            format(GarageData[id][garageOwner], MAX_PLAYER_NAME, "%s", newname);
            Garage_Sync(id);
        }
    }
    for (new id = 0; id < MAX_APARTMENT_ROOM; id++) {
        if (Iter_Contains(ApartRooms, id) && ApartRoom[id][rOwner] == GetPlayerSQLID(playerid)) {
            format(ApartRoom[id][rOwnerName], MAX_PLAYER_NAME, "%s", newname);
            ApartRoom_Refresh(id);
        }
    }
    for (new id = 0; id < MAX_FURNSTORE; id++) {
        if (Iter_Contains(FurnStore, id) && storeData[id][storeOwner] == GetPlayerSQLID(playerid)) {
            format(storeData[id][storeOwnerName], MAX_PLAYER_NAME, "%s", newname);
            FurnStore_Refresh(id);
        }
    }
    for (new id = 0; id < MAX_PRIVATE_FARM; id++) {
        if (Iter_Contains(Farms, id) && FarmData[id][farmOwner] == GetPlayerSQLID(playerid)) {
            format(FarmData[id][farmOwnerName], MAX_PLAYER_NAME, "%s", newname);
            Farm_Refresh(id);
        }
    }

    SQL_SaveCharacter(playerid);
    GLDonate_Log(playerid, "CHANGE_NAME", 0, sprintf("%s -> %s", oldname, newname), actor);
    Log_Write("logs/name_log.txt", "[%s] %s self-changed name from %s to %s (%s).", ReturnDate(), oldname, oldname, newname, actor);
    return 1;
}

static GLDon_GrantVipByGold(playerid, level, days, costGold)
{
    if (PlayerData[playerid][pGold] < costGold)
        return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", costGold);

    if (PlayerData[playerid][pVipTime] > gettime() && PlayerData[playerid][pVip] > level)
        return SendErrorMessage(playerid, "Kamu sudah memiliki VIP level lebih tinggi yang masih aktif!");

    PlayerData[playerid][pGold] -= costGold;
    PlayerData[playerid][pVip] = level;

    new baseTime = (PlayerData[playerid][pVipTime] > gettime() && PlayerData[playerid][pVip] == level) ? PlayerData[playerid][pVipTime] : gettime();
    PlayerData[playerid][pVipTime] = baseTime + ((24 * 3600) * days);

    new addGates = 0, addMapping = 0;
    switch (level) {
        case 1: { addGates = 1; addMapping = 0; }
        case 2: { addGates = 2; addMapping = 1; }
        case 3: { addGates = 3; addMapping = 2; }
        case 4: { addGates = 4; addMapping = 2; }
    }
    PlayerData[playerid][pClaims][0] += addGates;
    PlayerData[playerid][pClaims][1] += addMapping;

    SQL_SaveCharacter(playerid);
    GLDonate_Log(playerid, "BUY_VIP_GOLD", -costGold,
        sprintf("VIP Lv.%d (%d hari, +%d Gate, +%d Map)", level, days, addGates, addMapping), "Self");

    ShowKajurToast(playerid, TOAST_SUCCESS, "VIP AKTIF!",
        sprintf("Selamat! %s aktif sampai %s!", GetVipType(playerid), GetVipTime(playerid)), 5500);
    SendCustomMessage(playerid, "DONATE", "Kamu mengaktifkan %s "WHITE"(-%d Gold, +%d Gate, +%d Mapping).", GetVipType(playerid), costGold, addGates, addMapping);
    return 1;
}

forward GLDonate_AddCNTicket(playerid, amount);
public GLDonate_AddCNTicket(playerid, amount)
{
    if (!IsPlayerConnected(playerid) || amount < 1)
        return 0;

    gDon_CNTickets[playerid] += amount;
    GLDon_SaveMeta(playerid);
    return 1;
}

// ========================= MENUS =========================

static GLDon_ShowMain(playerid)
{
    GLDon_LoadMeta(playerid);

    static body[1024];
    format(body, sizeof(body),
        "Menu Layanan Donasi\tInfo / Saldo\n\
        {39FF14}Daftar Harga Resmi (IDR & Gold)\t{FFFFFF}Rate 1 Gold = Rp 200\n\
        {39FF14}Toko Gold, VIP & Radio Custom\t{FDE047}Gold: %d\n\
        {39FF14}Klaim Rumah Donasi (Di Depanmu)\t{FFFFFF}Mulai 350 Gold\n\
        {39FF14}Beli Kendaraan Sport / VIP\t{FFFFFF}450 Gold\n\
        {39FF14}Klaim Kode Donasi (GLD-XXXXXX)\t{FFFFFF}/claimdonate\n\
        {39FF14}Status Akun VIP & Cara Donasi\t{FFFFFF}Tiket CN: %d",
        PlayerData[playerid][pGold],
        gDon_CNTickets[playerid]
    );

    Dialog_Show(playerid, GLDon_Main, DIALOG_STYLE_TABLIST_HEADERS, "Green Line | Donate Center", body, "Pilih", "Tutup");
    return 1;
}

static GLDon_ShowPriceList(playerid)
{
    static body[2048];
    format(body, sizeof(body),
        "{39FF14}Green Line Roleplay | Daftar Harga Donasi\n\n\
        {39FF14}Paket Top-Up Gold {94A3B8}(1 Gold = Rp 200)\n\
        {FFFFFF}- 50 Gold    : {FDE047}Rp 10.000   {FFFFFF}| 125 Gold  : {FDE047}Rp 25.000\n\
        {FFFFFF}- 275 Gold   : {FDE047}Rp 50.000 {39FF14}(+10%%) {FFFFFF}| 575 Gold  : {FDE047}Rp 100.000 {39FF14}(+15%%)\n\
        {FFFFFF}- 1.200 Gold : {FDE047}Rp 200.000 {39FF14}(+20%%)\n\n\
        {39FF14}Paket VIP Donator\n\
        {FFFFFF}- Basic Lv.1 (30 Hari)        : {FDE047}Rp 35.000 {94A3B8}(175G | +150G IDR, +1 Gate)\n\
        {FFFFFF}- Advanced Lv.2 (30 Hari)     : {FDE047}Rp 65.000 {94A3B8}(325G | +300G IDR, 3 Rumah, +2 Gate, +1 Map)\n\
        {FFFFFF}- Professional Lv.3 (30 Hari) : {FDE047}Rp 100.000 {94A3B8}(500G | +500G IDR, 4 Rumah, 4 Veh, 2 Biz/WS)\n\
        {FFFFFF}- Lifetime Lv.4 (365 Hari)    : {FDE047}Rp 250.000 {94A3B8}(1250G | +1000G IDR, 5 Rumah, 5 Veh)\n\
        {FDE047}- THE HERO [LIMITED 5 SLOT]  : {FDE047}Rp 500.000 {94A3B8}(2500G | Mini-Admin 30 Hr + Peluang Admin)\n\n\
        {39FF14}Layanan Karakter, Radio & Properti\n\
        {FFFFFF}- Hapus 1 Warning / Unlock CS       : {FDE047}75 Gold  {94A3B8}(Rp 15.000)\n\
        {FFFFFF}- Custom Nomor Mask (5 Digit)       : {FDE047}100 Gold {94A3B8}(Rp 20.000)\n\
        {FFFFFF}- Ganti Nama IC (/changename)       : {FDE047}150 Gold {94A3B8}(Rp 30.000)\n\
        {FFFFFF}- Custom Plat / Paket Starter       : {FDE047}150 Gold {94A3B8}(Rp 30.000)\n\
        {FFFFFF}- Custom Nomor HP                   : {FDE047}175 Gold {94A3B8}(Rp 35.000)\n\
        {FFFFFF}- Custom Private Radio (PIN)        : {FDE047}250 Gold {94A3B8}(Rp 50.000)\n\
        {FFFFFF}- +1 Custom Gate / +1 Mapping       : {FDE047}250G / 500G {94A3B8}(Rp 50k / 100k)\n\
        {FFFFFF}- Rumah Small / Medium / Large      : {FDE047}350G / 550G / 850G {94A3B8}(Rp 70k / 110k / 170k)\n\
        {FFFFFF}- Kendaraan Sport / VIP (1 Unit)    : {FDE047}450 Gold {94A3B8}(Rp 90.000)"
    );
    Dialog_Show(playerid, GLDon_Price, DIALOG_STYLE_MSGBOX, "Green Line | Daftar Harga Resmi", body, "Toko Gold", "Kembali");
    return 1;
}

forward GLDonate_OpenShop(playerid);
public GLDonate_OpenShop(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid))
        return 0;

    GLDon_LoadMeta(playerid);

    static body[1400];
    format(body, sizeof(body),
        "Layanan / Item\tHarga\n\
        {39FF14}Ganti Nama IC (/changename)\t{FDE047}%s\n\
        {FFFFFF}Hapus 1 Warning (-1 Warn)\t{FDE047}75 Gold\n\
        {FFFFFF}Aktifkan Character Story (Accepted)\t{FDE047}75 Gold\n\
        {FFFFFF}Custom Nomor Mask (5 Digit)\t{FDE047}100 Gold\n\
        {FFFFFF}Custom Plat Kendaraan\t{FDE047}150 Gold\n\
        {FFFFFF}Paket Starter ($15k Bank + 3 Snack/Water)\t{FDE047}%s\n\
        {FFFFFF}Custom Nomor HP (4-9 Digit)\t{FDE047}175 Gold\n\
        {39FF14}Custom Private Radio (Freq 2000-9999 + PIN)\t{FDE047}250 Gold\n\
        {FFFFFF}+1 Custom Gate Claim\t{FDE047}250 Gold\n\
        {FFFFFF}+1 Custom Exterior Mapping (Max 30 Obj)\t{FDE047}500 Gold\n\
        {39FF14}Bundle +1 Custom Gate & +1 Mapping\t{FDE047}650 Gold\n\
        {39FF14}Aktivasi Paket VIP via Gold\t{FFFFFF}175 - 1250 Gold\n\
        {FDE047}THE HERO (Limited %d/5 Slot | Mini-Admin)\t{FDE047}2500 Gold",
        (gDon_CNTickets[playerid] > 0) ? sprintf("GRATIS (%d Tiket)", gDon_CNTickets[playerid]) : "150 Gold",
        gDon_StarterClaimed[playerid] ? "SUDAH DIKLAIM" : "150 Gold",
        CallLocalFunction("GLHero_GetActiveCount", "")
    );

    Dialog_Show(playerid, GLDon_Shop, DIALOG_STYLE_TABLIST_HEADERS,
        sprintf("Toko Gold & Layanan (Saldo: %d Gold)", PlayerData[playerid][pGold]),
        body, "Beli", "Kembali");
    return 1;
}

static GLDon_ShowVipGold(playerid)
{
    static body[768];
    format(body, sizeof(body),
        "Paket VIP\tDurasi\tHarga Gold\n\
        {39FF14}Basic Donator (Lv 1)\t30 Hari\t{FDE047}175 Gold\n\
        {39FF14}Advanced Donator (Lv 2)\t30 Hari\t{FDE047}325 Gold\n\
        {39FF14}Professional Donator (Lv 3)\t30 Hari\t{FDE047}500 Gold\n\
        {39FF14}Lifetime Donator (Lv 4)\t365 Hari\t{FDE047}1250 Gold"
    );
    Dialog_Show(playerid, GLDon_VipGold, DIALOG_STYLE_TABLIST_HEADERS,
        sprintf("Aktifkan VIP dengan Gold (Saldo: %d)", PlayerData[playerid][pGold]),
        body, "Aktifkan", "Kembali");
    return 1;
}

static GLDon_ShowHouseClaim(playerid)
{
    new hid = House_Nearest(playerid);
    if (hid == -1) {
        SendErrorMessage(playerid, "Berdirilah tepat di depan pintu rumah kosong (The State) untuk klaim Rumah Donasi!");
        return 0;
    }
    if (HouseData[hid][houseOwner] != 0) {
        SendErrorMessage(playerid, "Rumah #%d (%s) sudah dimiliki oleh %s!", hid, HouseData[hid][houseAddress], HouseData[hid][houseOwnerName]);
        return 0;
    }

    new maxH = GLDon_GetMaxHouses(playerid);
    if (House_GetCount(playerid) >= maxH) {
        SendErrorMessage(playerid, "Slot rumahmu penuh (%d/%d)! Upgrade VIP untuk slot tambahan.", House_GetCount(playerid), maxH);
        return 0;
    }

    new htype = HouseData[hid][houseType];
    new typeName[20];
    switch (htype) {
        case 1: format(typeName, sizeof(typeName), "Small");
        case 2: format(typeName, sizeof(typeName), "Medium");
        case 3: format(typeName, sizeof(typeName), "Large / Mansion");
        default: format(typeName, sizeof(typeName), "Medium");
    }
    new cost = GLDon_GetHousePriceByType(htype);

    gDon_TargetHouse[playerid] = hid;
    gDon_TargetHouseCost[playerid] = cost;

    new body[512];
    format(body, sizeof(body),
        "{39FF14}Konfirmasi Klaim Rumah Donasi\n\n\
        {FFFFFF}Alamat Rumah : {39FF14}%s (ID #%d)\n\
        {FFFFFF}Tipe Interior: {FFFFFF}%s (Tipe %d)\n\
        {FFFFFF}Slot Rumah   : {FFFFFF}%d / %d\n\
        {FFFFFF}Harga Donasi : {FDE047}%d Gold\n\
        {FFFFFF}Saldo Goldmu : {39FF14}%d Gold\n\n\
        {94A3B8}Klik {39FF14}Beli {94A3B8}untuk langsung memiliki rumah ini beserta garasi terhubung (jika ada).",
        HouseData[hid][houseAddress], hid, typeName, htype,
        House_GetCount(playerid), maxH, cost, PlayerData[playerid][pGold]
    );
    Dialog_Show(playerid, GLDon_HouseConfirm, DIALOG_STYLE_MSGBOX, "Green Line | Donate Rumah", body, "Beli", "Kembali");
    return 1;
}

static GLDon_ShowVehList(playerid)
{
    new maxV = GLDon_GetMaxVehicles(playerid);
    if (Vehicle_GetCount(playerid) >= maxV) {
        SendErrorMessage(playerid, "Slot kendaraanmu penuh (%d/%d)! Upgrade VIP untuk slot tambahan.", Vehicle_GetCount(playerid), maxV);
        return 0;
    }

    static body[1024];
    body[0] = EOS;
    strcat(body, "Kendaraan\tKategori\tHarga\n");
    for (new i = 0; i < sizeof(gDon_VehCatalog); i++) {
        strcat(body, sprintf("{39FF14}%s\t{FFFFFF}%s\t{FDE047}%d Gold\n",
            gDon_VehCatalog[i][gdName], gDon_VehCatalog[i][gdCat], GLDON_PRICE_VEHICLE));
    }

    Dialog_Show(playerid, GLDon_VehList, DIALOG_STYLE_TABLIST_HEADERS,
        sprintf("Kendaraan Donasi (Saldo: %d Gold)", PlayerData[playerid][pGold]),
        body, "Beli", "Kembali");
    return 1;
}

static GLDon_ShowStatusInfo(playerid)
{
    new str[768];
    format(str, sizeof(str),
        "{39FF14}Status Donasi Akun\n\n\
        {FFFFFF}Karakter      : {39FF14}%s\n\
        {FFFFFF}Status VIP    : %s\n\
        {FFFFFF}Masa Aktif VIP: %s\n\
        {FFFFFF}Saldo Gold    : {FDE047}%d Gold\n\
        {FFFFFF}Tiket CN      : {39FF14}%d Tiket\n\
        {FFFFFF}Claim Gate    : {FFFFFF}%d  |  {FFFFFF}Claim Mapping : {FFFFFF}%d\n\
        {FFFFFF}Slot Rumah    : {FFFFFF}%d / %d  |  {FFFFFF}Slot Veh : {FFFFFF}%d / %d\n\n\
        {94A3B8}Cara Donasi: Ketik {39FF14}/donate {94A3B8}di Discord resmi dan buka Tiket Donasi.\n\
        Punya kode {39FF14}GLD-XXXXXX{94A3B8}? Gunakan {39FF14}/claimdonate [kode]{94A3B8}.",
        ReturnName(playerid, 0),
        GetVipType(playerid),
        GetVipTime(playerid),
        PlayerData[playerid][pGold],
        gDon_CNTickets[playerid],
        PlayerData[playerid][pClaims][0],
        PlayerData[playerid][pClaims][1],
        House_GetCount(playerid), GLDon_GetMaxHouses(playerid),
        Vehicle_GetCount(playerid), GLDon_GetMaxVehicles(playerid)
    );
    Dialog_Show(playerid, GLDon_StatusInfo, DIALOG_STYLE_MSGBOX, "Green Line | Status Donasi", str, "Kembali", "Tutup");
    return 1;
}

static GLDon_ShowCNDialog(playerid)
{
    GLDon_LoadMeta(playerid);
    new str[384];
    if (gDon_CNTickets[playerid] > 0) {
        format(str, sizeof(str),
            "{39FF14}Kamu memiliki %d Tiket Ganti Nama IC (GRATIS)!\n\n\
            {FFFFFF}Masukkan nama karakter Roleplay baru (format: {39FF14}Firstname_Lastname{FFFFFF}, 5-20 karakter):\n\
            {94A3B8}Contoh: {FFFFFF}Lucas_Valkyrie, Rendra_Pratama",
            gDon_CNTickets[playerid]);
    } else {
        format(str, sizeof(str),
            "{FFFFFF}Biaya Ganti Nama IC: {FDE047}%d Gold {94A3B8}(Saldo: %d Gold)\n\n\
            {FFFFFF}Masukkan nama karakter Roleplay baru (format: {39FF14}Firstname_Lastname{FFFFFF}, 5-20 karakter):\n\
            {94A3B8}Contoh: {FFFFFF}Lucas_Valkyrie, Rendra_Pratama",
            GLDON_PRICE_CN, PlayerData[playerid][pGold]);
    }
    Dialog_Show(playerid, GLDon_CNInput, DIALOG_STYLE_INPUT, "{39FF14}Ganti Nama IC (/changename)", str, "Proses", "Batal");
    return 1;
}

// ========================= ASYNC CALLBACKS =========================

forward GLDonate_OnCheckPlate(playerid, vehidx, raceCheck, const newplate[]);
public GLDonate_OnCheckPlate(playerid, vehidx, raceCheck, const newplate[])
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid])
        return 0;

    if (cache_num_rows() > 0) {
        SendErrorMessage(playerid, "Plat nomor \"%s\" sudah digunakan kendaraan lain!", newplate);
        return Dialog_Show(playerid, InputPlate, DIALOG_STYLE_INPUT, "Custom Plat Kendaraan (100 Gold)", RED"ERROR: Plat nomor tersebut sudah dipakai!\n"WHITE"Masukkan plat nomor baru (2-16 karakter):", "Ubah", "Batal");
    }

    if (vehidx < 0 || vehidx >= MAX_DYNAMIC_VEHICLES || !Iter_Contains(DynamicVehicles, vehidx) || !Vehicle_IsOwner(playerid, vehidx))
        return SendErrorMessage(playerid, "Kendaraan tidak lagi valid atau bukan milikmu.");

    if (PlayerData[playerid][pGold] < GLDON_PRICE_PLATE)
        return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_PLATE);

    new vehname[32];
    GetVehicleNameByVehicle(VehicleData[vehidx][cVehicle], vehname);
    format(VehicleData[vehidx][cPlate], 24, "%s", newplate);
    RespawnVehicle(VehicleData[vehidx][cVehicle]);
    Vehicle_Save(vehidx);

    PlayerData[playerid][pGold] -= GLDON_PRICE_PLATE;
    GLDonate_Log(playerid, "CUSTOM_PLATE", -GLDON_PRICE_PLATE, sprintf("%s -> %s", vehname, newplate), "Self");

    ShowKajurToast(playerid, TOAST_SUCCESS, "PLAT DIUBAH!", sprintf("Plat %s diubah ke %s (-%d Gold)", vehname, newplate, GLDON_PRICE_PLATE), 4500);
    SendCustomMessage(playerid, "DONATE", "Plat kendaraan {39FF14}%s "WHITE"berhasil diubah menjadi {FDE047}%s"WHITE" (-%d Gold).", vehname, newplate, GLDON_PRICE_PLATE);
    return 1;
}

forward GLDon_OnCheckCN(playerid, raceCheck, const newname[]);
public GLDon_OnCheckCN(playerid, raceCheck, const newname[])
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid]) {
        gDon_Busy[playerid] = false;
        return 0;
    }
    gDon_Busy[playerid] = false;

    if (cache_num_rows() > 0) {
        SendErrorMessage(playerid, "Nama \"%s\" sudah dipakai warga lain!", newname);
        return GLDon_ShowCNDialog(playerid);
    }

    foreach (new i : Player) {
        if (IsPlayerConnected(i) && !strcmp(ReturnName(i, 0), newname, true)) {
            return SendErrorMessage(playerid, "Nama \"%s\" sedang digunakan pemain lain yang online!", newname);
        }
    }

    if (gDon_CNTickets[playerid] > 0) {
        gDon_CNTickets[playerid]--;
        GLDon_SaveMeta(playerid);
        GLDon_ApplyNameChange(playerid, newname, "CN-Ticket");
        ShowKajurToast(playerid, TOAST_SUCCESS, "NAMA DIUBAH!", sprintf("Nama IC barumu: %s (1 Tiket CN)", newname), 5000);
        SendCustomMessage(playerid, "DONATE", "Nama IC berhasil diubah menjadi {39FF14}%s "WHITE"menggunakan Tiket CN! Sisa tiket: %d.", newname, gDon_CNTickets[playerid]);
    } else {
        if (PlayerData[playerid][pGold] < GLDON_PRICE_CN)
            return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_CN);

        PlayerData[playerid][pGold] -= GLDON_PRICE_CN;
        GLDon_ApplyNameChange(playerid, newname, "Self-100Gold");
        GLDonate_Log(playerid, "CN_PURCHASE", -GLDON_PRICE_CN, sprintf("Nama baru: %s", newname), "Self");
        ShowKajurToast(playerid, TOAST_SUCCESS, "NAMA DIUBAH!", sprintf("Nama IC barumu: %s (-%d Gold)", newname, GLDON_PRICE_CN), 5000);
        SendCustomMessage(playerid, "DONATE", "Nama IC berhasil diubah menjadi {39FF14}%s "WHITE"(-%d Gold).", newname, GLDON_PRICE_CN);
    }
    return 1;
}

forward GLDon_OnLookupCode(playerid, raceCheck, const code[]);
public GLDon_OnLookupCode(playerid, raceCheck, const code[])
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid]) {
        gDon_Busy[playerid] = false;
        return 0;
    }

    if (cache_num_rows() == 0) {
        gDon_Busy[playerid] = false;
        return SendErrorMessage(playerid, "Kode donasi \"%s\" tidak valid atau tidak ditemukan!", code);
    }

    new codeId, claimed, p1, p2, rtype[16], note[128];
    cache_get_value_int(0, "id", codeId);
    cache_get_value_int(0, "claimed", claimed);
    cache_get_value_int(0, "param1", p1);
    cache_get_value_int(0, "param2", p2);
    cache_get_value(0, "reward_type", rtype, sizeof(rtype));
    cache_get_value(0, "note", note, sizeof(note));

    if (claimed != 0) {
        gDon_Busy[playerid] = false;
        return SendErrorMessage(playerid, "Kode donasi \"%s\" sudah pernah diklaim!", code);
    }

    // Pre-check vehicle slot BEFORE atomically consuming VEH code so player never loses code on full garage
    if (!strcmp(rtype, "VEH", true)) {
        if (p1 < 400 || p1 > 611) {
            gDon_Busy[playerid] = false;
            return SendErrorMessage(playerid, "Model kendaraan pada kode ini tidak valid. Hubungi Admin.");
        }
        new maxV = GLDon_GetMaxVehicles(playerid);
        if (Vehicle_GetCount(playerid) >= maxV) {
            gDon_Busy[playerid] = false;
            return SendErrorMessage(playerid, "Slot kendaraanmu penuh (%d/%d)! Kosongkan slot terlebih dahulu lalu ulangi /claimdonate %s.", Vehicle_GetCount(playerid), maxV, code);
        }
        if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0) {
            gDon_Busy[playerid] = false;
            return SendErrorMessage(playerid, "Keluar ke area terbuka (Exterior World 0) sebelum klaim kode kendaraan!");
        }
    }

    gDon_PendingCodeId[playerid] = codeId;
    format(gDon_PendingCodeStr[playerid], 24, "%s", code);
    format(gDon_PendingTypeStr[playerid], 16, "%s", rtype);
    gDon_PendingParam1[playerid] = p1;
    gDon_PendingParam2[playerid] = p2;
    format(gDon_PendingNote[playerid], 128, "%s", note);

    new query[256];
    mysql_format(g_iHandle, query, sizeof(query),
        "UPDATE `kajur_donate_codes` SET `claimed` = 1, `claimed_by_char` = '%d', `claimed_by_name` = '%e', `claimed_at` = '%d' WHERE `id` = '%d' AND `claimed` = 0",
        PlayerData[playerid][pID], NormalName(playerid), gettime(), codeId);
    mysql_tquery(g_iHandle, query, "GLDon_OnClaimAtomic", "ddd", playerid, raceCheck, codeId);
    return 1;
}

forward GLDon_OnClaimAtomic(playerid, raceCheck, codeId);
public GLDon_OnClaimAtomic(playerid, raceCheck, codeId)
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid] || gDon_PendingCodeId[playerid] != codeId) {
        gDon_Busy[playerid] = false;
        return 0;
    }

    new affected = cache_affected_rows();
    if (affected != 1) {
        gDon_Busy[playerid] = false;
        gDon_PendingCodeId[playerid] = 0;
        return SendErrorMessage(playerid, "Kode donasi gagal diklaim (sudah diklaim di waktu bersamaan)!");
    }

    new codeStr[24], rtype[16], note[128];
    format(codeStr, sizeof(codeStr), "%s", gDon_PendingCodeStr[playerid]);
    format(rtype, sizeof(rtype), "%s", gDon_PendingTypeStr[playerid]);
    new p1 = gDon_PendingParam1[playerid];
    new p2 = gDon_PendingParam2[playerid];
    format(note, sizeof(note), "%s", gDon_PendingNote[playerid]);

    gDon_PendingCodeId[playerid] = 0;
    gDon_Busy[playerid] = false;

    if (!strcmp(rtype, "GOLD", true)) {
        PlayerData[playerid][pGold] += p1;
        SQL_SaveCharacter(playerid);
        GLDonate_Log(playerid, "CLAIM_CODE_GOLD", p1, sprintf("Code %s (%s)", codeStr, note), codeStr);
        ShowKajurToast(playerid, TOAST_SUCCESS, "KODE DIKLAIM!", sprintf("+%d Gold berhasil ditambahkan!", p1), 5000);
        SendCustomMessage(playerid, "DONATE", "Kode {39FF14}%s "WHITE"berhasil diklaim: {FDE047}+%d Gold"WHITE"!", codeStr, p1);
    } else if (!strcmp(rtype, "VIP", true)) {
        new vipLvl = clamp(p1, 1, 4);
        new vipDays = clamp(p2, 1, 3650);
        if (vipLvl == 4 && vipDays < 365) vipDays = 365;

        new bonusGold = 0, addGates = 0, addMapping = 0;
        switch (vipLvl) {
            case 1: { bonusGold = 150;  addGates = 1; addMapping = 0; }
            case 2: { bonusGold = 300;  addGates = 2; addMapping = 1; }
            case 3: { bonusGold = 500;  addGates = 3; addMapping = 2; }
            case 4: { bonusGold = 1000; addGates = 4; addMapping = 2; }
        }
        PlayerData[playerid][pVip] = vipLvl;
        new baseT = (PlayerData[playerid][pVipTime] > gettime()) ? PlayerData[playerid][pVipTime] : gettime();
        PlayerData[playerid][pVipTime] = baseT + ((24 * 3600) * vipDays);
        PlayerData[playerid][pGold] += bonusGold;
        PlayerData[playerid][pClaims][0] += addGates;
        PlayerData[playerid][pClaims][1] += addMapping;
        SQL_SaveCharacter(playerid);
        GLDonate_Log(playerid, "CLAIM_CODE_VIP", bonusGold, sprintf("Code %s -> VIP Lv.%d (%d hari)", codeStr, vipLvl, vipDays), codeStr);
        ShowKajurToast(playerid, TOAST_SUCCESS, "VIP DIKLAIM!", sprintf("%s (+%d Gold) aktif!", GetVipType(playerid), bonusGold), 5500);
        SendCustomMessage(playerid, "DONATE", "Kode {39FF14}%s "WHITE"diklaim: %s (%d hari, +%d Gold, +%d Gate, +%d Mapping)!", codeStr, GetVipType(playerid), vipDays, bonusGold, addGates, addMapping);
    } else if (!strcmp(rtype, "CN", true)) {
        new addCN = clamp(p1, 1, 20);
        gDon_CNTickets[playerid] += addCN;
        GLDon_SaveMeta(playerid);
        GLDonate_Log(playerid, "CLAIM_CODE_CN", 0, sprintf("Code %s (+%d Tiket CN)", codeStr, addCN), codeStr);
        ShowKajurToast(playerid, TOAST_SUCCESS, "TIKET CN!", sprintf("+%d Tiket Ganti Nama IC diterima! Pakai /changename.", addCN), 5000);
        SendCustomMessage(playerid, "DONATE", "Kode {39FF14}%s "WHITE"diklaim: +%d Tiket Ganti Nama IC (ketik /changename)!", codeStr, addCN);
    } else if (!strcmp(rtype, "GATE", true)) {
        new addG = clamp(p1, 1, 20);
        PlayerData[playerid][pClaims][0] += addG;
        SQL_SaveCharacter(playerid);
        GLDonate_Log(playerid, "CLAIM_CODE_GATE", 0, sprintf("Code %s (+%d Gate)", codeStr, addG), codeStr);
        ShowKajurToast(playerid, TOAST_SUCCESS, "CLAIM GATE!", sprintf("+%d Claim Custom Gate ditambahkan!", addG), 5000);
        SendCustomMessage(playerid, "DONATE", "Kode {39FF14}%s "WHITE"diklaim: +%d Claim Custom Gate!", codeStr, addG);
    } else if (!strcmp(rtype, "MAPPING", true)) {
        new addM = clamp(p1, 1, 20);
        PlayerData[playerid][pClaims][1] += addM;
        SQL_SaveCharacter(playerid);
        GLDonate_Log(playerid, "CLAIM_CODE_MAPPING", 0, sprintf("Code %s (+%d Mapping)", codeStr, addM), codeStr);
        ShowKajurToast(playerid, TOAST_SUCCESS, "CLAIM MAPPING!", sprintf("+%d Claim Custom Mapping ditambahkan!", addM), 5000);
        SendCustomMessage(playerid, "DONATE", "Kode {39FF14}%s "WHITE"diklaim: +%d Claim Custom Exterior Mapping!", codeStr, addM);
    } else if (!strcmp(rtype, "VEH", true)) {
        new vid = GLDon_GrantVehicle(playerid, p1, codeStr, 0);
        if (vid == cellmin) {
            SendErrorMessage(playerid, "Limit kendaraan server tercapai! Hubungi Admin dengan kode %s.", codeStr);
        } else {
            new vname[32];
            GetVehicleNameByModel(p1, vname);
            ShowKajurToast(playerid, TOAST_SUCCESS, "KENDARAAN DIKLAIM!", sprintf("%s berhasil dibuat di dekatmu!", vname), 5500);
            SendCustomMessage(playerid, "DONATE", "Kode {39FF14}%s "WHITE"diklaim: Kendaraan {39FF14}%s "WHITE"telah di-spawn!", codeStr, vname);
        }
    } else if (!strcmp(rtype, "HERO", true)) {
        new hDays = clamp(p2, 1, 365);
        if (CallLocalFunction("GLHero_GetActiveCount", "") >= 5) {
            SendErrorMessage(playerid, "Kuota Limited THE HERO (5/5) sedang penuh! Simpan kode %s dan hubungi Admin.", codeStr);
        } else {
            CallLocalFunction("GLHero_GrantToPlayer", "ddsd", playerid, hDays, codeStr, 1);
        }
    }
    return 1;
}

forward GLDon_OnHistoryLoaded(playerid);
public GLDon_OnHistoryLoaded(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    new rows = cache_num_rows();
    if (rows == 0)
        return SendErrorMessage(playerid, "Belum ada catatan transaksi donasi.");

    static body[2048];
    body[0] = EOS;
    strcat(body, "Karakter\tAksi\tGold\tDetail\n");

    new cname[32], act[32], det[64], gdelta;
    for (new i = 0; i < rows && i < 15; i++) {
        cache_get_value(i, "char_name", cname, sizeof(cname));
        cache_get_value(i, "action", act, sizeof(act));
        cache_get_value(i, "detail", det, sizeof(det));
        cache_get_value_int(i, "gold_delta", gdelta);
        strcat(body, sprintf("%s\t%s\t%d\t%s\n", cname, act, gdelta, det));
    }

    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, "{39FF14}Green Line - Donate History", body, "Tutup", "");
    return 1;
}

// ========================= DIALOG HANDLERS =========================

Dialog:GLDon_Main(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    switch (listitem) {
        case 0: GLDon_ShowPriceList(playerid);
        case 1: GLDonate_OpenShop(playerid);
        case 2: if (!GLDon_ShowHouseClaim(playerid)) GLDon_ShowMain(playerid);
        case 3: if (!GLDon_ShowVehList(playerid)) GLDon_ShowMain(playerid);
        case 4: Dialog_Show(playerid, GLDon_ClaimInput, DIALOG_STYLE_INPUT, "{39FF14}Klaim Kode Donasi", WHITE"Masukkan kode donasi dari Admin/Discord Bot (contoh: {39FF14}GLD-123456"WHITE"):", "Klaim", "Kembali");
        case 5: GLDon_ShowStatusInfo(playerid);
    }
    return 1;
}

Dialog:GLDon_Price(playerid, response, listitem, inputtext[])
{
    if (!response) return GLDon_ShowMain(playerid);
    return GLDonate_OpenShop(playerid);
}

Dialog:GLDon_StatusInfo(playerid, response, listitem, inputtext[])
{
    if (response) return GLDon_ShowMain(playerid);
    return 1;
}

Dialog:GLDon_ClaimInput(playerid, response, listitem, inputtext[])
{
    if (!response) return GLDon_ShowMain(playerid);
    if (isnull(inputtext))
        return Dialog_Show(playerid, GLDon_ClaimInput, DIALOG_STYLE_INPUT, "{39FF14}Klaim Kode Donasi", RED"ERROR: Kode tidak boleh kosong!\n"WHITE"Masukkan kode donasi (contoh: {39FF14}GLD-123456"WHITE"):", "Klaim", "Kembali");

    return cmd_claimdonate(playerid, inputtext);
}

Dialog:GLDon_Shop(playerid, response, listitem, inputtext[])
{
    if (!response) return GLDon_ShowMain(playerid);

    switch (listitem) {
        case 0: { // Ganti Nama IC
            GLDon_ShowCNDialog(playerid);
        }
        case 1: { // Hapus 1 Warning (50G)
            if (PlayerData[playerid][pGold] < GLDON_PRICE_WARN)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_WARN);
            if (PlayerData[playerid][pWarnings] <= 0)
                return SendErrorMessage(playerid, "Kamu tidak memiliki warning aktif!");

            PlayerData[playerid][pWarnings]--;
            PlayerData[playerid][pGold] -= GLDON_PRICE_WARN;
            SQL_SaveCharacter(playerid);
            GLDonate_Log(playerid, "REDUCE_WARN", -GLDON_PRICE_WARN, sprintf("Sisa Warn: %d", PlayerData[playerid][pWarnings]), "Self");
            ShowKajurToast(playerid, TOAST_SUCCESS, "WARNING DIHAPUS!", sprintf("-1 Warning (-%d Gold). Sisa: %d", GLDON_PRICE_WARN, PlayerData[playerid][pWarnings]), 4000);
            SendCustomMessage(playerid, "DONATE", "Warning berhasil dikurangi -1 (-%d Gold).", GLDON_PRICE_WARN);
        }
        case 2: { // Character Story (50G)
            if (PlayerData[playerid][pStory] == 1)
                return SendErrorMessage(playerid, "Character Story karakter ini sudah berstatus Accepted!");
            if (PlayerData[playerid][pGold] < GLDON_PRICE_STORY)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_STORY);

            PlayerData[playerid][pGold] -= GLDON_PRICE_STORY;
            PlayerData[playerid][pStory] = 1;
            SQL_SaveCharacter(playerid);
            GLDonate_Log(playerid, "UNLOCK_CS", -GLDON_PRICE_STORY, "Character Story Accepted", "Self");
            ShowKajurToast(playerid, TOAST_SUCCESS, "CS ACCEPTED!", "Character Story diaktifkan! Kini kamu bisa membeli properti.", 4500);
            SendCustomMessage(playerid, "DONATE", "Character Story kamu telah berstatus {39FF14}Accepted "WHITE"(-%d Gold).", GLDON_PRICE_STORY);
        }
        case 3: { // Custom Mask (100G)
            if (PlayerData[playerid][pGold] < GLDON_PRICE_MASK)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_MASK);
            Dialog_Show(playerid, CustomMask, DIALOG_STYLE_INPUT, "Custom Mask Number (100 Gold)", WHITE"Masukkan 5 digit nomor mask baru (10000 - 99999):", "Submit", "Kembali");
        }
        case 4: { // Custom Plate (150G)
            if (PlayerData[playerid][pGold] < GLDON_PRICE_PLATE)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_PLATE);

            new count = 0, info[512];
            strcat(info, "Vehicle\tPlate\n");
            for (new i = 0; i < MAX_DYNAMIC_VEHICLES && count < (MAX_OWNABLE_CARS * 3); i++) {
                if (Iter_Contains(DynamicVehicles, i) && Vehicle_IsOwner(playerid, i) && VehicleData[i][cImpounded] == -1 && !VehicleData[i][cGarage] && !VehicleData[i][cGarageApart] && !VehicleData[i][cInsideInsurance]) {
                    strcat(info, sprintf("%s\t%s\n", GetVehicleNameByModel(VehicleData[i][cModel]), VehicleData[i][cPlate]));
                    ListedVehicles[playerid][count++] = i;
                }
            }
            if (count) Dialog_Show(playerid, CustomPlate, DIALOG_STYLE_TABLIST_HEADERS, "Custom Plat Kendaraan (150 Gold)", info, "Pilih", "Kembali");
            else SendErrorMessage(playerid, "Kamu tidak memiliki kendaraan yang sedang aktif di luar garasi/impound.");
        }
        case 5: { // Paket Starter Warga Baru (150G, 1x/char)
            if (gDon_StarterClaimed[playerid])
                return SendErrorMessage(playerid, "Paket Starter sudah pernah diklaim pada karakter ini!");
            if (PlayerData[playerid][pGold] < GLDON_PRICE_STARTER)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_STARTER);

            PlayerData[playerid][pGold] -= GLDON_PRICE_STARTER;
            AddBankMoney(playerid, 15000);
            Inventory_Add(playerid, "Snack", 2768, 3);
            Inventory_Add(playerid, "Bottle of Water", 1484, 3);
            gDon_StarterClaimed[playerid] = true;
            GLDon_SaveMeta(playerid);
            SQL_SaveCharacter(playerid);
            GLDonate_Log(playerid, "STARTER_PACK", -GLDON_PRICE_STARTER, "$15,000 Bank + 3 Snack + 3 Water", "Self");
            ShowKajurToast(playerid, TOAST_SUCCESS, "PAKET STARTER!", "+$15,000 Bank & 3 Snack/Water diterima (-150 Gold)!", 5000);
            SendCustomMessage(playerid, "DONATE", "Paket Starter berhasil dibeli: {39FF14}+$15,000 Bank + 3 Snack + 3 Water"WHITE" (-%d Gold).", GLDON_PRICE_STARTER);
        }
        case 6: { // Custom Phone Number (175G)
            if (PlayerData[playerid][pGold] < GLDON_PRICE_PHONE)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_PHONE);
            Dialog_Show(playerid, CustomNumber, DIALOG_STYLE_INPUT, "Custom Phone Number (175 Gold)", WHITE"Masukkan nomor HP baru (angka murni 4 - 9 digit):", "Submit", "Kembali");
        }
        case 7: { // Custom Private Radio (250G)
            CallLocalFunction("GLRadio_OpenBuyCustom", "d", playerid);
        }
        case 8: { // +1 Custom Gate (250G)
            if (PlayerData[playerid][pGold] < GLDON_PRICE_GATE)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_GATE);

            PlayerData[playerid][pGold] -= GLDON_PRICE_GATE;
            PlayerData[playerid][pClaims][0] += 1;
            SQL_SaveCharacter(playerid);
            GLDonate_Log(playerid, "BUY_GATE", -GLDON_PRICE_GATE, "+1 Claim Custom Gate", "Self");
            ShowKajurToast(playerid, TOAST_SUCCESS, "CLAIM GATE!", "+1 Claim Custom Gate ditambahkan (-250 Gold).", 4500);
            SendCustomMessage(playerid, "DONATE", "Berhasil membeli +1 Claim Custom Gate (-%d Gold).", GLDON_PRICE_GATE);
        }
        case 9: { // +1 Custom Mapping (500G)
            if (PlayerData[playerid][pGold] < GLDON_PRICE_MAPPING)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_MAPPING);

            PlayerData[playerid][pGold] -= GLDON_PRICE_MAPPING;
            PlayerData[playerid][pClaims][1] += 1;
            SQL_SaveCharacter(playerid);
            GLDonate_Log(playerid, "BUY_MAPPING", -GLDON_PRICE_MAPPING, "+1 Claim Custom Mapping", "Self");
            ShowKajurToast(playerid, TOAST_SUCCESS, "CLAIM MAPPING!", "+1 Claim Custom Exterior Mapping (-500 Gold).", 4500);
            SendCustomMessage(playerid, "DONATE", "Berhasil membeli +1 Claim Custom Exterior Mapping (-%d Gold).", GLDON_PRICE_MAPPING);
        }
        case 10: { // Bundle Gate + Mapping (650G)
            if (PlayerData[playerid][pGold] < GLDON_PRICE_BUNDLE_GM)
                return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_BUNDLE_GM);

            PlayerData[playerid][pGold] -= GLDON_PRICE_BUNDLE_GM;
            PlayerData[playerid][pClaims][0] += 1;
            PlayerData[playerid][pClaims][1] += 1;
            SQL_SaveCharacter(playerid);
            GLDonate_Log(playerid, "BUY_BUNDLE_GM", -GLDON_PRICE_BUNDLE_GM, "+1 Gate & +1 Mapping Bundle", "Self");
            ShowKajurToast(playerid, TOAST_SUCCESS, "BUNDLE DIBELI!", "+1 Gate & +1 Mapping ditambahkan (-650 Gold)!", 4500);
            SendCustomMessage(playerid, "DONATE", "Berhasil membeli Bundle +1 Custom Gate & +1 Custom Mapping (-%d Gold).", GLDON_PRICE_BUNDLE_GM);
        }
        case 11: { // Aktivasi VIP via Gold
            GLDon_ShowVipGold(playerid);
        }
        case 12: { // Limited Special Donate: THE HERO (2500G)
            if (CallLocalFunction("GLHero_IsActive", "d", playerid))
                return SendErrorMessage(playerid, "Kamu sudah memiliki status aktif THE HERO! Ketik /hero.");
            new slotCnt = CallLocalFunction("GLHero_GetActiveCount", "");
            new info[1024];
            format(info, sizeof(info),
                "{FDE047}PAKET LIMITED SPESIAL: THE HERO\n\n\
                {FFFFFF}- Harga          : {FDE047}2.500 Gold (Rp 500.000)\n\
                {FFFFFF}- Kuota Server   : {39FF14}%d / 5 Slot Aktif\n\
                {FFFFFF}- Masa Tenggang  : {39FF14}30 Hari Probation\n\n\
                {39FF14}Fitur Mini-Admin Terbatas (/heroduty ON):\n\
                {FFFFFF}- /herospec, /herogoto, /herofix (3 menit cd), /herostuck\n\
                {FFFFFF}- /heroasks & /heroans, /hc (Chat Staff), /heroreport\n\n\
                {39FF14}Bonus Paket:\n\
                {FFFFFF}- Lifetime VIP Lv.4 + 1.000 Gold + 2 Gate + 2 Mapping + 1 CN\n\n\
                {EF4444}Syarat Penting:\n\
                {FFFFFF}Semua aksi dipantau Admin (3 Strike = Dicabut tanpa refund).\n\
                Jika berkelakuan baik selama masa tenggang, berkesempatan diangkat\n\
                menjadi Admin resmi Green Line Roleplay!",
                slotCnt
            );
            Dialog_Show(playerid, GLDon_ConfirmHero, DIALOG_STYLE_MSGBOX, "Konfirmasi Paket Limited THE HERO", info, "Beli 2500G", "Kembali");
        }
    }
    return 1;
}

Dialog:GLDon_ConfirmHero(playerid, response, listitem, inputtext[])
{
    if (!response) return GLDonate_OpenShop(playerid);
    return CallLocalFunction("GLHero_TryBuyWithGold", "d", playerid);
}

Dialog:GLDon_VipGold(playerid, response, listitem, inputtext[])
{
    if (!response) return GLDonate_OpenShop(playerid);
    switch (listitem) {
        case 0: GLDon_GrantVipByGold(playerid, 1, 30,  GLDON_PRICE_VIP1);
        case 1: GLDon_GrantVipByGold(playerid, 2, 30,  GLDON_PRICE_VIP2);
        case 2: GLDon_GrantVipByGold(playerid, 3, 30,  GLDON_PRICE_VIP3);
        case 3: GLDon_GrantVipByGold(playerid, 4, 365, GLDON_PRICE_VIP4);
    }
    return 1;
}

Dialog:GLDon_HouseConfirm(playerid, response, listitem, inputtext[])
{
    if (!response) {
        gDon_TargetHouse[playerid] = -1;
        return GLDon_ShowMain(playerid);
    }

    new hid = gDon_TargetHouse[playerid];
    new cost = gDon_TargetHouseCost[playerid];
    gDon_TargetHouse[playerid] = -1;

    if (hid == -1 || !Iter_Contains(Houses, hid) || HouseData[hid][houseOwner] != 0)
        return SendErrorMessage(playerid, "Rumah ini sudah tidak tersedia atau baru saja dimiliki warga lain!");

    if (House_Nearest(playerid) != hid)
        return SendErrorMessage(playerid, "Kamu harus tetap berdiri di depan pintu rumah tersebut saat konfirmasi!");

    new maxH = GLDon_GetMaxHouses(playerid);
    if (House_GetCount(playerid) >= maxH)
        return SendErrorMessage(playerid, "Slot rumahmu sudah penuh (%d/%d)!", House_GetCount(playerid), maxH);

    if (PlayerData[playerid][pGold] < cost)
        return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", cost);

    PlayerData[playerid][pGold] -= cost;
    GLDon_GrantHouse(playerid, hid, "Self-Gold", cost);
    SQL_SaveCharacter(playerid);

    ShowKajurToast(playerid, TOAST_SUCCESS, "RUMAH DONASI!", sprintf("Selamat! %s kini milikmu (-%d Gold)!", HouseData[hid][houseAddress], cost), 5500);
    SendCustomMessage(playerid, "DONATE", "Selamat! Kamu memiliki Rumah Donasi {39FF14}%s (ID #%d) "WHITE"(-%d Gold).", HouseData[hid][houseAddress], hid, cost);
    return 1;
}

Dialog:GLDon_VehList(playerid, response, listitem, inputtext[])
{
    if (!response) return GLDon_ShowMain(playerid);
    if (listitem < 0 || listitem >= sizeof(gDon_VehCatalog))
        return SendErrorMessage(playerid, "Pilihan kendaraan tidak valid.");

    if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0)
        return SendErrorMessage(playerid, "Keluar ke jalan raya (Exterior World 0) sebelum membeli kendaraan donasi!");

    new maxV = GLDon_GetMaxVehicles(playerid);
    if (Vehicle_GetCount(playerid) >= maxV)
        return SendErrorMessage(playerid, "Slot kendaraanmu penuh (%d/%d)!", Vehicle_GetCount(playerid), maxV);

    if (PlayerData[playerid][pGold] < GLDON_PRICE_VEHICLE)
        return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_VEHICLE);

    new model = gDon_VehCatalog[listitem][gdModel];
    new vid = GLDon_GrantVehicle(playerid, model, "Self-Gold", GLDON_PRICE_VEHICLE);
    if (vid == cellmin)
        return SendErrorMessage(playerid, "Server mencapai batas maksimal dynamic vehicles.");

    PlayerData[playerid][pGold] -= GLDON_PRICE_VEHICLE;
    SQL_SaveCharacter(playerid);

    ShowKajurToast(playerid, TOAST_SUCCESS, "KENDARAAN DIBELI!", sprintf("%s berhasil di-spawn di depanmu (-%d Gold)!", gDon_VehCatalog[listitem][gdName], GLDON_PRICE_VEHICLE), 5000);
    SendCustomMessage(playerid, "DONATE", "Selamat! Kendaraan {39FF14}%s "WHITE"berhasil dibeli seharga {FDE047}%d Gold"WHITE".", gDon_VehCatalog[listitem][gdName], GLDON_PRICE_VEHICLE);
    return 1;
}

Dialog:GLDon_CNInput(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;

    if (gDon_Busy[playerid])
        return SendErrorMessage(playerid, "Permintaan sebelumnya masih diproses, harap tunggu.");

    if (isnull(inputtext) || strlen(inputtext) < 5 || strlen(inputtext) > 20 || !IsValidRoleplayName(inputtext)) {
        SendErrorMessage(playerid, "Format nama tidak valid! Gunakan Firstname_Lastname (5-20 huruf/underscore), contoh: Lucas_Valkyrie.");
        return GLDon_ShowCNDialog(playerid);
    }

    if (!strcmp(inputtext, ReturnName(playerid, 0), true)) {
        SendErrorMessage(playerid, "Nama baru tidak boleh sama dengan namamu saat ini!");
        return GLDon_ShowCNDialog(playerid);
    }

    if (gDon_CNTickets[playerid] <= 0 && PlayerData[playerid][pGold] < GLDON_PRICE_CN)
        return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold atau 1 Tiket CN)!", GLDON_PRICE_CN);

    gDon_Busy[playerid] = true;
    new query[192];
    mysql_format(g_iHandle, query, sizeof(query),
        "SELECT `ID` FROM `characters` WHERE LOWER(`Character`) = LOWER('%e') LIMIT 1",
        inputtext);
    mysql_tquery(g_iHandle, query, "GLDon_OnCheckCN", "dds", playerid, g_MysqlRaceCheck[playerid], inputtext);
    return 1;
}

// ========================= PLAYER COMMANDS =========================

CMD:donate(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    return GLDon_ShowMain(playerid);
}

CMD:donasi(playerid, params[])
    return cmd_donate(playerid, params);

CMD:donatestore(playerid, params[])
    return cmd_donate(playerid, params);

CMD:changename(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    if (isnull(params)) {
        return GLDon_ShowCNDialog(playerid);
    }

    if (gDon_Busy[playerid])
        return SendErrorMessage(playerid, "Permintaan sebelumnya masih diproses, harap tunggu.");

    if (strlen(params) < 5 || strlen(params) > 20 || !IsValidRoleplayName(params))
        return SendErrorMessage(playerid, "Format nama harus Roleplay (Firstname_Lastname, 5-20 karakter), contoh: Lucas_Valkyrie.");

    if (!strcmp(params, ReturnName(playerid, 0), true))
        return SendErrorMessage(playerid, "Nama baru tidak boleh sama dengan namamu saat ini!");

    if (gDon_CNTickets[playerid] <= 0 && PlayerData[playerid][pGold] < GLDON_PRICE_CN)
        return SendErrorMessage(playerid, "Gold kamu tidak cukup (butuh %d Gold atau 1 Tiket CN)!", GLDON_PRICE_CN);

    gDon_Busy[playerid] = true;
    new query[192];
    mysql_format(g_iHandle, query, sizeof(query),
        "SELECT `ID` FROM `characters` WHERE LOWER(`Character`) = LOWER('%e') LIMIT 1",
        params);
    mysql_tquery(g_iHandle, query, "GLDon_OnCheckCN", "dds", playerid, g_MysqlRaceCheck[playerid], params);
    return 1;
}

CMD:cn(playerid, params[])
    return cmd_changename(playerid, params);

CMD:claimdonate(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    new code[24];
    if (sscanf(params, "s[24]", code))
        return SendSyntaxMessage(playerid, "/claimdonate [kode GLD-XXXXXX]");

    if (gDon_Busy[playerid])
        return SendErrorMessage(playerid, "Sedang memproses klaim kode sebelumnya, harap tunggu.");

    if (GetTickCount() - gDon_LastCmdTick[playerid] < 2000)
        return SendErrorMessage(playerid, "Tunggu sebentar sebelum mencoba lagi.");
    gDon_LastCmdTick[playerid] = GetTickCount();

    if (strlen(code) < 5 || strlen(code) > 22)
        return SendErrorMessage(playerid, "Panjang kode donasi tidak valid.");

    gDon_Busy[playerid] = true;
    new query[192];
    mysql_format(g_iHandle, query, sizeof(query),
        "SELECT `id`, `reward_type`, `param1`, `param2`, `note`, `claimed` FROM `kajur_donate_codes` WHERE UPPER(`code`) = UPPER('%e') LIMIT 1",
        code);
    mysql_tquery(g_iHandle, query, "GLDon_OnLookupCode", "dds", playerid, g_MysqlRaceCheck[playerid], code);
    return 1;
}

// ========================= ADMIN COMMANDS =========================

CMD:givedonate(playerid, params[])
{
    if (CheckAdmin(playerid, 8))
        return PermissionError(playerid);

    new userid, tipe[16], nilai, hari = 30;
    if (sscanf(params, "us[16]dD(30)", userid, tipe, nilai, hari)) {
        SendSyntaxMessage(playerid, "/givedonate [playerid/nama] [gold/vip/house/veh/cn/gate/mapping/hero] [nilai] [opt:hari]");
        SendClientMessageEx(playerid, X11_GREY_80, "TIP: house nilai -1 = rumah di depan target; vip = 1..4; hero nilai = 1 (hari = durasi probation)");
        return 1;
    }

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid) || !SQL_IsCharacterLogged(userid))
        return SendErrorMessage(playerid, "Pemain tujuan tidak valid atau belum masuk karakter!");

    if (!strcmp(tipe, "gold", true)) {
        if (nilai < 1 || nilai > 100000)
            return SendErrorMessage(playerid, "Nilai Gold harus antara 1 - 100.000.");

        PlayerData[userid][pGold] += nilai;
        SQL_SaveCharacter(userid);
        GLDonate_Log(userid, "ADMIN_GIVE_GOLD", nilai, sprintf("+%d Gold", nilai), ReturnAdminName(playerid));
        SendCustomMessage(playerid, "DONATE", "Berhasil memberikan {FDE047}+%d Gold "WHITE"kepada {39FF14}%s"WHITE".", nilai, ReturnName(userid, 0));
        SendCustomMessage(userid, "DONATE", "Admin {39FF14}%s "WHITE"memberikan kamu {FDE047}+%d Gold"WHITE"!", ReturnAdminName(playerid), nilai);
        ShowKajurToast(userid, TOAST_SUCCESS, "GOLD DITERIMA!", sprintf("+%d Gold dari Admin!", nilai), 4500);
    } else if (!strcmp(tipe, "vip", true)) {
        if (nilai < 1 || nilai > 4)
            return SendErrorMessage(playerid, "Level VIP harus antara 1 - 4.");
        if (hari < 1 || hari > 3650)
            return SendErrorMessage(playerid, "Durasi hari VIP harus antara 1 - 3650.");
        if (nilai == 4 && hari < 365) hari = 365;

        new bonusGold = 0, addGates = 0, addMap = 0;
        switch (nilai) {
            case 1: { bonusGold = 150;  addGates = 1; addMap = 0; }
            case 2: { bonusGold = 300;  addGates = 2; addMap = 1; }
            case 3: { bonusGold = 500;  addGates = 3; addMap = 2; }
            case 4: { bonusGold = 1000; addGates = 4; addMap = 2; }
        }
        PlayerData[userid][pVip] = nilai;
        PlayerData[userid][pVipTime] = gettime() + ((24 * 3600) * hari);
        PlayerData[userid][pGold] += bonusGold;
        PlayerData[userid][pClaims][0] += addGates;
        PlayerData[userid][pClaims][1] += addMap;
        SQL_SaveCharacter(userid);

        GLDonate_Log(userid, "ADMIN_GIVE_VIP", bonusGold, sprintf("VIP Lv.%d (%d hari, +%dG +%dM)", nilai, hari, addGates, addMap), ReturnAdminName(playerid));
        SendCustomMessage(playerid, "DONATE", "Memberikan %s (%d hari, +%d Gold) ke {39FF14}%s"WHITE".", GetVipType(userid), hari, bonusGold, ReturnName(userid, 0));
        SendCustomMessage(userid, "DONATE", "Kamu menerima %s "WHITE"(%d hari, +%d Gold, +%d Gate, +%d Mapping)!", GetVipType(userid), hari, bonusGold, addGates, addMap);
        ShowKajurToast(userid, TOAST_SUCCESS, "VIP AKTIF!", sprintf("%s (+%d Gold) diaktifkan!", GetVipType(userid), bonusGold), 5500);
    } else if (!strcmp(tipe, "house", true)) {
        new hid = (nilai == -1) ? House_Nearest(userid) : nilai;
        if (hid < 0 || !Iter_Contains(Houses, hid))
            return SendErrorMessage(playerid, "House ID tidak ditemukan! Gunakan nilai -1 sambil target berdiri di depan rumah.");
        if (HouseData[hid][houseOwner] != 0)
            return SendErrorMessage(playerid, "Rumah #%d sudah dimiliki oleh %s.", hid, HouseData[hid][houseOwnerName]);

        new maxH = GLDon_GetMaxHouses(userid);
        if (House_GetCount(userid) >= maxH)
            return SendErrorMessage(playerid, "Slot rumah target penuh (%d/%d)!", House_GetCount(userid), maxH);

        GLDon_GrantHouse(userid, hid, ReturnAdminName(playerid), 0);
        SendCustomMessage(playerid, "DONATE", "Rumah #{39FF14}%d (%s) "WHITE"berhasil diberikan ke %s.", hid, HouseData[hid][houseAddress], ReturnName(userid, 0));
        SendCustomMessage(userid, "DONATE", "Admin {39FF14}%s "WHITE"memberikan Rumah Donasi {39FF14}%s (#%d)"WHITE"!", ReturnAdminName(playerid), HouseData[hid][houseAddress], hid);
        ShowKajurToast(userid, TOAST_SUCCESS, "RUMAH DONASI!", sprintf("Rumah %s (#%d) kini milikmu!", HouseData[hid][houseAddress], hid), 5500);
    } else if (!strcmp(tipe, "veh", true)) {
        if (nilai < 400 || nilai > 611)
            return SendErrorMessage(playerid, "Model ID kendaraan harus antara 400 - 611.");
        new maxV = GLDon_GetMaxVehicles(userid);
        if (Vehicle_GetCount(userid) >= maxV)
            return SendErrorMessage(playerid, "Slot kendaraan target penuh (%d/%d)!", Vehicle_GetCount(userid), maxV);

        new vid = GLDon_GrantVehicle(userid, nilai, ReturnAdminName(playerid), 0);
        if (vid == cellmin)
            return SendErrorMessage(playerid, "Batas dynamic vehicle server telah tercapai.");

        new vname[32];
        GetVehicleNameByModel(nilai, vname);
        SendCustomMessage(playerid, "DONATE", "Kendaraan donasi {39FF14}%s (Model %d) "WHITE"telah diberikan ke %s.", vname, nilai, ReturnName(userid, 0));
        SendCustomMessage(userid, "DONATE", "Admin {39FF14}%s "WHITE"memberikan Kendaraan Donasi {39FF14}%s"WHITE"!", ReturnAdminName(playerid), vname);
        ShowKajurToast(userid, TOAST_SUCCESS, "KENDARAAN DONASI!", sprintf("%s berhasil dikirim!", vname), 5000);
    } else if (!strcmp(tipe, "cn", true)) {
        if (nilai < 1 || nilai > 20)
            return SendErrorMessage(playerid, "Jumlah Tiket CN harus antara 1 - 20.");

        gDon_CNTickets[userid] += nilai;
        GLDon_SaveMeta(userid);
        GLDonate_Log(userid, "ADMIN_GIVE_CN", 0, sprintf("+%d Tiket CN", nilai), ReturnAdminName(playerid));
        SendCustomMessage(playerid, "DONATE", "+%d Tiket Ganti Nama IC diberikan ke %s.", nilai, ReturnName(userid, 0));
        SendCustomMessage(userid, "DONATE", "Kamu menerima {39FF14}+%d Tiket Ganti Nama IC"WHITE" (pakai /changename).", nilai);
        ShowKajurToast(userid, TOAST_SUCCESS, "TIKET CN!", sprintf("+%d Tiket /changename diterima!", nilai), 4500);
    } else if (!strcmp(tipe, "gate", true)) {
        if (nilai < 1 || nilai > 20)
            return SendErrorMessage(playerid, "Jumlah Claim Gate harus antara 1 - 20.");

        PlayerData[userid][pClaims][0] += nilai;
        SQL_SaveCharacter(userid);
        GLDonate_Log(userid, "ADMIN_GIVE_GATE", 0, sprintf("+%d Claim Gate", nilai), ReturnAdminName(playerid));
        SendCustomMessage(playerid, "DONATE", "+%d Claim Custom Gate diberikan ke %s.", nilai, ReturnName(userid, 0));
        SendCustomMessage(userid, "DONATE", "Kamu menerima {39FF14}+%d Claim Custom Gate"WHITE"!", nilai);
    } else if (!strcmp(tipe, "mapping", true)) {
        if (nilai < 1 || nilai > 20)
            return SendErrorMessage(playerid, "Jumlah Claim Mapping harus antara 1 - 20.");

        PlayerData[userid][pClaims][1] += nilai;
        SQL_SaveCharacter(userid);
        GLDonate_Log(userid, "ADMIN_GIVE_MAPPING", 0, sprintf("+%d Claim Mapping", nilai), ReturnAdminName(playerid));
        SendCustomMessage(playerid, "DONATE", "+%d Claim Custom Exterior Mapping diberikan ke %s.", nilai, ReturnName(userid, 0));
        SendCustomMessage(userid, "DONATE", "Kamu menerima {39FF14}+%d Claim Custom Exterior Mapping"WHITE"!", nilai);
    } else if (!strcmp(tipe, "hero", true)) {
        if (CallLocalFunction("GLHero_GetActiveCount", "") >= 5)
            return SendErrorMessage(playerid, "Kuota Limited THE HERO (5/5) saat ini sedang penuh!");
        if (hari < 1 || hari > 365) hari = 30;
        CallLocalFunction("GLHero_GrantToPlayer", "ddsd", userid, hari, ReturnAdminName(playerid), 1);
        SendCustomMessage(playerid, "DONATE", "Status Limited {FDE047}THE HERO (%d hari) "WHITE"diberikan kepada %s.", hari, ReturnName(userid, 0));
    } else {
        SendErrorMessage(playerid, "Tipe tidak dikenal! Pilih: gold, vip, house, veh, cn, gate, mapping, hero.");
    }
    return 1;
}

CMD:createdonatecode(playerid, params[])
{
    if (CheckAdmin(playerid, 8))
        return PermissionError(playerid);

    new tipe[16], nilai, hari = 30;
    if (sscanf(params, "s[16]dD(30)", tipe, nilai, hari))
        return SendSyntaxMessage(playerid, "/createdonatecode [gold/vip/cn/veh/gate/mapping/hero] [nilai] [opt:hari]");

    new dbType[16];
    if (!strcmp(tipe, "gold", true)) {
        if (nilai < 1 || nilai > 100000) return SendErrorMessage(playerid, "Nilai Gold harus 1 - 100.000.");
        format(dbType, sizeof(dbType), "GOLD");
    } else if (!strcmp(tipe, "vip", true)) {
        if (nilai < 1 || nilai > 4) return SendErrorMessage(playerid, "Level VIP harus 1 - 4.");
        if (hari < 1 || hari > 3650) return SendErrorMessage(playerid, "Durasi hari harus 1 - 3650.");
        format(dbType, sizeof(dbType), "VIP");
    } else if (!strcmp(tipe, "cn", true)) {
        if (nilai < 1 || nilai > 20) return SendErrorMessage(playerid, "Jumlah Tiket CN harus 1 - 20.");
        format(dbType, sizeof(dbType), "CN");
    } else if (!strcmp(tipe, "veh", true)) {
        if (nilai < 400 || nilai > 611) return SendErrorMessage(playerid, "Model ID kendaraan harus 400 - 611.");
        format(dbType, sizeof(dbType), "VEH");
    } else if (!strcmp(tipe, "gate", true)) {
        if (nilai < 1 || nilai > 20) return SendErrorMessage(playerid, "Jumlah Gate harus 1 - 20.");
        format(dbType, sizeof(dbType), "GATE");
    } else if (!strcmp(tipe, "mapping", true)) {
        if (nilai < 1 || nilai > 20) return SendErrorMessage(playerid, "Jumlah Mapping harus 1 - 20.");
        format(dbType, sizeof(dbType), "MAPPING");
    } else if (!strcmp(tipe, "hero", true)) {
        if (hari < 1 || hari > 365) hari = 30;
        nilai = 1;
        format(dbType, sizeof(dbType), "HERO");
    } else {
        return SendErrorMessage(playerid, "Tipe harus: gold, vip, cn, veh, gate, mapping, atau hero.");
    }

    new code[24];
    format(code, sizeof(code), "GLD-%06d", RandomEx(100000, 999999));

    new query[384];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_donate_codes` (`code`, `reward_type`, `param1`, `param2`, `note`, `created_by`, `created_at`, `claimed`) VALUES ('%e', '%e', '%d', '%d', 'In-Game Admin', '%e', '%d', 0)",
        code, dbType, nilai, hari, ReturnAdminName(playerid), gettime());
    mysql_tquery(g_iHandle, query);

    SendCustomMessage(playerid, "DONATE", "Kode Donasi dibuat: {39FF14}%s {FFFFFF}| Tipe: {FDE047}%s {FFFFFF}(Val:%d, Hari:%d). Pemain klaim via {39FF14}/claimdonate %s", code, dbType, nilai, hari, code);
    return 1;
}

CMD:donatehistory(playerid, params[])
{
    if (CheckAdmin(playerid, 7))
        return PermissionError(playerid);

    new query[256];
    if (isnull(params)) {
        format(query, sizeof(query), "SELECT `char_name`, `action`, `detail`, `gold_delta` FROM `kajur_donate_logs` ORDER BY `id` DESC LIMIT 15");
    } else {
        mysql_format(g_iHandle, query, sizeof(query),
            "SELECT `char_name`, `action`, `detail`, `gold_delta` FROM `kajur_donate_logs` WHERE `char_name` LIKE '%%%e%%' ORDER BY `id` DESC LIMIT 15",
            params);
    }
    mysql_tquery(g_iHandle, query, "GLDon_OnHistoryLoaded", "d", playerid);
    return 1;
}

// ========================= Y_HOOKS LIFECYCLE =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_donate_codes` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `code` VARCHAR(24) NOT NULL UNIQUE,\
            `reward_type` VARCHAR(16) NOT NULL,\
            `param1` INT NOT NULL DEFAULT 0,\
            `param2` INT NOT NULL DEFAULT 0,\
            `note` VARCHAR(128) NOT NULL DEFAULT '',\
            `created_by` VARCHAR(64) NOT NULL DEFAULT 'System',\
            `created_at` INT NOT NULL DEFAULT 0,\
            `claimed` TINYINT NOT NULL DEFAULT 0,\
            `claimed_by_char` INT NOT NULL DEFAULT 0,\
            `claimed_by_name` VARCHAR(32) NOT NULL DEFAULT '',\
            `claimed_at` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_donate_logs` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `char_id` INT NOT NULL DEFAULT 0,\
            `char_name` VARCHAR(32) NOT NULL DEFAULT '',\
            `action` VARCHAR(32) NOT NULL DEFAULT '',\
            `detail` VARCHAR(128) NOT NULL DEFAULT '',\
            `gold_delta` INT NOT NULL DEFAULT 0,\
            `actor` VARCHAR(64) NOT NULL DEFAULT 'Self',\
            `created_at` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_donate_meta` (\
            `char_id` INT NOT NULL PRIMARY KEY,\
            `cn_tickets` INT NOT NULL DEFAULT 0,\
            `starter_claimed` TINYINT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    printf("[Green Line Module] Donate System loaded (Friendly Pricing, Self-CN, House/Veh, Codes & Audit Logs).");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    GLDon_ResetPlayer(playerid);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (SQL_IsCharacterLogged(playerid) && PlayerData[playerid][pID] > 0 && !gDon_MetaLoaded[playerid]) {
        GLDon_LoadMeta(playerid);
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    GLDon_ResetPlayer(playerid);
    return 1;
}
