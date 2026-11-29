/*==============================================================================
    Kajur Roleplay - KajurTab OS Core Engine:
      1. Universal Billing & Invoice Engine (Cash & Bank, 100% to Faction / Resto Vault)
      2. Dedicated Mapped Resto Role System (JOKS Lounge & Custom Mapped Resto!)
         - Role Resto (Rank 1..5: Trainee, Kasir, Chef, Manager, Owner)
         - Dedicated Resto Vault & Kitchen Stock (Human-run RP Restaurant!)
         - Zero interference with NPC Clothes / 24-7 stores!
      3. Live 911 Dispatch Queue (Police SAPD & Medical SAFD with 1-Tap GPS)
      4. New Citizen Starter Pack at LS Airport (Cash + Motor Sanchez in Airport
         Garasi Kota + Makanan/Minuman + Kajur Tablet)
    Developer: hotwill
    Module: modules/kajur/tablet_billing.pwn
==============================================================================*/

#if defined _KAJUR_TABLET_BILLING_INC
    #endinput
#endif
#define _KAJUR_TABLET_BILLING_INC

// ========================= BILLING CONSTANTS =========================

#define KBILL_SRC_LSPD          1
#define KBILL_SRC_MEDIC         2
#define KBILL_SRC_GOV           3
#define KBILL_SRC_NEWS          4
#define KBILL_SRC_RESTO         5

#define KBILL_STATUS_UNPAID     0
#define KBILL_STATUS_CASH       1
#define KBILL_STATUS_BANK       2
#define KBILL_STATUS_CANCEL     3

#define KBILL_MAX_AMOUNT        250000
#define KBILL_MAX_UNPAID        25
#define KBILL_ISSUE_COOLDOWN    3500
#define KBILL_PAY_COOLDOWN      1200

#define KTAB_ITEM_MODEL         19893
#define KTAB_SHOP_PRICE         350

#define KSTART_CASH_AMOUNT      500
#define KSTART_VEH_MODEL        468 // Sanchez

// LS Airport Parking (Default Garkot #1 coordinates!)
#define KAIRPORT_GARKOT_X       1685.50
#define KAIRPORT_GARKOT_Y       -2248.00
#define KAIRPORT_GARKOT_Z       13.54
#define KAIRPORT_GARKOT_A       180.0

// ========================= DEDICATED MAPPED RESTO ROLE STATE =========================

#define KRESTO_MENU_COUNT       6

new gKResto_Name[40] = "JOKS Lounge & Resto";
new gKResto_Vault = 0;
new gKResto_Stock = 250;
new Float:gKResto_Pos[3] = { 1234.15, -1389.50, 13.55 }; // Default JOKS Lounge mapping!
static gKResto_CookTick[MAX_PLAYERS] = {0, ...};

// ========================= LIVE 911 DISPATCH QUEUE =========================

#define KDISP_POLICE            0
#define KDISP_MEDIC             1
#define KDISP_MAX_SLOTS         16

enum E_KAJUR_DISPATCH {
    bool:kdActive,
    kdCallerPID,
    kdCallerName[MAX_PLAYER_NAME],
    kdCallerPhone,
    kdLocation[36],
    kdMessage[80],
    Float:kdX,
    Float:kdY,
    Float:kdZ,
    kdTime,
    kdClaimedBy[MAX_PLAYER_NAME]
};

new gKDisp_Queue[2][KDISP_MAX_SLOTS][E_KAJUR_DISPATCH];

// Per-player billing runtime state
new gKBill_UnpaidCount[MAX_PLAYERS] = {0, ...};
new gKBill_LastPendingID[MAX_PLAYERS] = {0, ...};
static gKBill_IssueTick[MAX_PLAYERS] = {0, ...};
static gKBill_PayTick[MAX_PLAYERS] = {0, ...};
static bool:gKStarter_Lock[MAX_PLAYERS] = {false, ...};

// ========================= SANITIZATION & UTILITY HELPERS =========================

stock KajurTab_SanitizeTD(const src[], dest[], maxlen)
{
    new j = 0;
    for (new i = 0; src[i] != EOS && j < maxlen - 1; i++) {
        new c = src[i];
        if (c == '~' || c == '|' || c == '%' || c == '\r' || c == '\n' || c == '\t') {
            dest[j++] = ' ';
        } else if (c >= 32 && c <= 126) {
            dest[j++] = c;
        }
    }
    dest[j] = EOS;
    if (j == 0) format(dest, maxlen, "-");
    return 1;
}

stock KajurTab_StripColorTags(const src[], dest[], maxlen)
{
    new j = 0, len = strlen(src);
    for (new i = 0; i < len && j < maxlen - 1; i++) {
        if (src[i] == '{' && i + 7 < len && src[i + 7] == '}') {
            i += 7;
            continue;
        }
        new c = src[i];
        if (c == '~' || c == '|' || c == '%' || c == '\r' || c == '\n') continue;
        if (c >= 32 && c <= 126) dest[j++] = c;
    }
    dest[j] = EOS;
    if (j == 0) format(dest, maxlen, "Tanpa Nama");
    return 1;
}

stock KajurTab_FindFactionBySQL(sqlid)
{
    if (sqlid <= 0) return -1;
    for (new i = 0; i < MAX_FACTIONS; i++) {
        if (FactionData[i][factionExists] && FactionData[i][factionID] == sqlid)
            return i;
    }
    return -1;
}

stock KajurTab_IsGoodsideFaction(ftype)
{
    return (ftype == FACTION_POLICE || ftype == FACTION_MEDIC || ftype == FACTION_GOV || ftype == FACTION_NEWS || ftype == FACTION_SAGS);
}

stock bool:KajurTab_HasDevice(playerid)
{
    if (!IsPlayerConnected(playerid)) return false;
    if (Inventory_HasItem(playerid, "GL Tablet")) return true;
    if (AccountData[playerid][pAdmin] >= 4) return true;
    return false;
}

// ========================= DEDICATED MAPPED RESTO ROLE HELPERS =========================

stock KajurResto_GetRankName(rank, dest[], len)
{
    switch (rank) {
        case 1: format(dest, len, "TRAINEE");
        case 2: format(dest, len, "KASIR");
        case 3: format(dest, len, "CHEF");
        case 4: format(dest, len, "MANAGER");
        case 5: format(dest, len, "OWNER");
        default: format(dest, len, "NONE");
    }
    return 1;
}

stock KajurResto_GetMenuInfo(slot, name[], namelen, &modelid, &price)
{
    static const rNames[KRESTO_MENU_COUNT][24] = {
        "French Fries", "Cheeseburger", "Chicken Burger", "Nuggets", "Fresh Salad", "Sprunk"
    };
    static const rModels[KRESTO_MENU_COUNT] = { 2702, 2703, 2768, 2769, 2880, 1546 };
    static const rPrices[KRESTO_MENU_COUNT] = { 15, 25, 30, 28, 20, 12 };

    if (slot < 0 || slot >= KRESTO_MENU_COUNT) return 0;
    format(name, namelen, "%s", rNames[slot]);
    modelid = rModels[slot];
    price = rPrices[slot];
    return 1;
}

stock KajurResto_SaveConfig()
{
    new q[512];
    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `kajur_resto_config` SET `name` = '%e', `vault` = %d, `stock` = %d, `pos_x` = %.4f, `pos_y` = %.4f, `pos_z` = %.4f WHERE `id` = 1",
        gKResto_Name, gKResto_Vault, gKResto_Stock, gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2]
    );
    mysql_tquery(g_iHandle, q);
    return 1;
}

stock KajurResto_SyncPlayer(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0) return 0;
    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `rank` FROM `kajur_resto_members` WHERE `char_id` = %d LIMIT 1", PlayerData[playerid][pID]);
    new Cache:res = mysql_query(g_iHandle, q);
    g_KajurRestoRank[playerid] = 0;
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "rank", g_KajurRestoRank[playerid]);
    cache_delete(res);
    return g_KajurRestoRank[playerid];
}

forward KajurResto_IsNear(playerid);
public KajurResto_IsNear(playerid)
{
    if (!IsPlayerConnected(playerid) || g_KajurRestoRank[playerid] < 1) return 0;
    if (IsPlayerInRangeOfPoint(playerid, 10.0, gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2])) return 1;
    return 0;
}

stock KajurResto_CookStock(playerid)
{
    if (g_KajurRestoRank[playerid] < 1 && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_ERROR, "BUKAN PEGAWAI RESTO", "Hanya pegawai Role Resto yang bisa memasak stok dapur!", 3500);
    if (!IsPlayerInRangeOfPoint(playerid, 35.0, gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2]) && AccountData[playerid][pAdmin] < 5)
        return ShowKajurToast(playerid, TOAST_WARNING, "DI LUAR RESTO", "Kamu harus berada di area dapur Restoran!", 3500);
    if (GetTickCount() - gKResto_CookTick[playerid] < 8000)
        return ShowKajurToast(playerid, TOAST_WARNING, "DAPUR SIBUK", "Tunggu 8 detik sebelum memasak batch berikutnya.", 3000);

    gKResto_CookTick[playerid] = GetTickCount();
    gKResto_Stock += 25;
    if (gKResto_Stock > 5000) gKResto_Stock = 5000;
    KajurResto_SaveConfig();

    ApplyAnimation(playerid, "BD_FIRE", "wash_up", 4.1, 0, 0, 0, 0, 2500, 1);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "STOK DAPUR BERTAMBAH", sprintf("+25 porsi disiapkan! Total stok dapur: %d.", gKResto_Stock), 4000);
    SendNearbyMessage(playerid, 12.0, X11_PLUM, "* %s memasak dan menyiapkan 25 porsi makanan baru di dapur %s.", ReturnName(playerid, 0, 1), gKResto_Name);
    return 1;
}

// Parse Resto POS payload format: "RESTO;slot:qty,slot:qty,..."
static KajurResto_ParsePayload(const payload[], slots[], qtys[], &pairCount, maxPairs)
{
    pairCount = 0;
    if (isnull(payload)) return 0;

    new semi = strfind(payload, ";");
    if (semi <= 0) return 0;

    new pos = semi + 1, len = strlen(payload);
    while (pos < len && pairCount < maxPairs) {
        new comma = strfind(payload, ",", false, pos);
        new end = (comma == -1) ? len : comma;

        new token[24];
        strmid(token, payload, pos, end);
        new colon = strfind(token, ":");
        if (colon > 0) {
            new sStr[8], qStr[8];
            strmid(sStr, token, 0, colon);
            strmid(qStr, token, colon + 1, strlen(token));
            new sl = strval(sStr), qt = strval(qStr);
            if (sl >= 0 && sl < KRESTO_MENU_COUNT && qt >= 1 && qt <= 20) {
                slots[pairCount] = sl;
                qtys[pairCount] = qt;
                pairCount++;
            }
        }
        pos = end + 1;
    }
    return (pairCount > 0) ? 1 : 0;
}

// ========================= LIVE 911 DISPATCH FUNCTIONS =========================

forward KajurDispatch_Add(type, callerid, const msg[]);
public KajurDispatch_Add(type, callerid, const msg[])
{
    if (type < 0 || type > 1 || !IsPlayerConnected(callerid)) return 0;

    for (new i = KDISP_MAX_SLOTS - 1; i > 0; i--) {
        gKDisp_Queue[type][i] = gKDisp_Queue[type][i - 1];
    }

    new Float:x, Float:y, Float:z;
    GetPlayerPos(callerid, x, y, z);

    new cleanMsg[80];
    KajurTab_SanitizeTD(msg, cleanMsg, sizeof(cleanMsg));

    gKDisp_Queue[type][0][kdActive] = true;
    gKDisp_Queue[type][0][kdCallerPID] = callerid;
    format(gKDisp_Queue[type][0][kdCallerName], MAX_PLAYER_NAME, "%s", ReturnName(callerid, 0));
    gKDisp_Queue[type][0][kdCallerPhone] = PlayerData[callerid][pPhone];
    format(gKDisp_Queue[type][0][kdLocation], 36, "%s", GetLocation(x, y, z));
    format(gKDisp_Queue[type][0][kdMessage], 80, "%s", cleanMsg);
    gKDisp_Queue[type][0][kdX] = x;
    gKDisp_Queue[type][0][kdY] = y;
    gKDisp_Queue[type][0][kdZ] = z;
    gKDisp_Queue[type][0][kdTime] = gettime();
    gKDisp_Queue[type][0][kdClaimedBy][0] = EOS;

    new targetType = (type == KDISP_POLICE) ? FACTION_POLICE : FACTION_MEDIC;
    new title[28];
    format(title, sizeof(title), (type == KDISP_POLICE) ? "911 DISPATCH SAPD" : "911 DISPATCH SAFD");

    foreach (new i : Player) {
        if (IsPlayerConnected(i) && GetFactionType(i) == targetType && PlayerData[i][pOnDuty]) {
            PlayerPlaySound(i, 1085, 0.0, 0.0, 0.0);
            ShowKajurToast(i, (type == KDISP_POLICE) ? TOAST_INFO : TOAST_WARNING, title,
                sprintf("%s di %s - Buka /mdt untuk GPS!", gKDisp_Queue[type][0][kdCallerName], gKDisp_Queue[type][0][kdLocation]), 5500);
        }
    }
    return 1;
}

stock KajurDispatch_Claim(type, slot, officerid)
{
    if (type < 0 || type > 1 || slot < 0 || slot >= KDISP_MAX_SLOTS) return 0;
    if (!gKDisp_Queue[type][slot][kdActive]) return 0;

    format(gKDisp_Queue[type][slot][kdClaimedBy], MAX_PLAYER_NAME, "%s", ReturnName(officerid, 0));
    SetPlayerCheckpoint(officerid, gKDisp_Queue[type][slot][kdX], gKDisp_Queue[type][slot][kdY], gKDisp_Queue[type][slot][kdZ], 5.0);
    PlayerPlaySound(officerid, 1057, 0.0, 0.0, 0.0);

    ShowKajurToast(officerid, TOAST_SUCCESS, "GPS DISPATCH AKTIF",
        sprintf("Rute dipasang ke %s (%s).", gKDisp_Queue[type][slot][kdLocation], gKDisp_Queue[type][slot][kdCallerName]), 4500);

    new cid = gKDisp_Queue[type][slot][kdCallerPID];
    if (IsPlayerConnected(cid) && !strcmp(ReturnName(cid, 0), gKDisp_Queue[type][slot][kdCallerName], true)) {
        ShowKajurToast(cid, TOAST_SUCCESS, "911 DITANGGAPI",
            sprintf("Unit %s (%s) sedang menuju lokasimu!", ReturnName(officerid, 0), (type == KDISP_POLICE) ? "SAPD" : "SAFD"), 5000);
    }
    return 1;
}

stock KajurDispatch_Clear(type, slot)
{
    if (type < 0 || type > 1 || slot < 0 || slot >= KDISP_MAX_SLOTS) return 0;
    if (!gKDisp_Queue[type][slot][kdActive]) return 0;

    for (new i = slot; i < KDISP_MAX_SLOTS - 1; i++) {
        gKDisp_Queue[type][i] = gKDisp_Queue[type][i + 1];
    }
    gKDisp_Queue[type][KDISP_MAX_SLOTS - 1][kdActive] = false;
    return 1;
}

// ========================= UNIVERSAL BILLING ENGINE =========================

stock KajurBill_SyncCount(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0) {
        gKBill_UnpaidCount[playerid] = 0;
        return 0;
    }
    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "SELECT COUNT(`id`) AS cnt FROM `kajur_invoices` WHERE `target_char_id` = %d AND `status` = 0", PlayerData[playerid][pID]);
    new Cache:res = mysql_query(g_iHandle, q);
    new cnt = 0;
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "cnt", cnt);
    cache_delete(res);
    gKBill_UnpaidCount[playerid] = cnt;
    return cnt;
}

stock KajurBill_Create(issuerid, targetid, sourceType, sourceSqlId, const sourceName[], amount, const reason[], const posPayload[] = "")
{
    if (!IsPlayerConnected(issuerid) || !IsPlayerConnected(targetid)) return 0;
    if (!PlayerData[targetid][pLogged] || PlayerData[targetid][pID] <= 0) {
        ShowKajurToast(issuerid, TOAST_ERROR, "TAGIHAN GAGAL", "Target belum login dengan karakter aktif.", 3500);
        return 0;
    }

    if (issuerid == targetid) {
        if (AccountData[issuerid][pAdmin] < 5) {
            ShowKajurToast(issuerid, TOAST_ERROR, "DITOLAK", "Kamu tidak bisa mengirim tagihan ke diri sendiri!", 3500);
            return 0;
        }
        SendAdminAction(issuerid, "[ADMIN TEST] Self-billing diizinkan khusus Admin Lv 5+ untuk pengujian.");
    }

    if (GetTickCount() - gKBill_IssueTick[issuerid] < KBILL_ISSUE_COOLDOWN && AccountData[issuerid][pAdmin] < 5) {
        ShowKajurToast(issuerid, TOAST_WARNING, "TUNGGU SEBENTAR", "Jeda 3 detik sebelum mengirim tagihan berikutnya.", 3000);
        return 0;
    }

    if (amount < 1 || amount > KBILL_MAX_AMOUNT) {
        ShowKajurToast(issuerid, TOAST_ERROR, "NOMINAL INVALID", sprintf("Nominal tagihan harus antara $1 s/d %s.", FormatNumber(KBILL_MAX_AMOUNT)), 3500);
        return 0;
    }
    if (sourceType == KBILL_SRC_LSPD && amount > 15000) {
        ShowKajurToast(issuerid, TOAST_ERROR, "BATAS TILANG", "Maksimal nominal tilang digital adalah $15,000.", 3500);
        return 0;
    }
    if (sourceType == KBILL_SRC_MEDIC && amount > 20000) {
        ShowKajurToast(issuerid, TOAST_ERROR, "BATAS TAGIHAN RS", "Maksimal nominal tagihan medis adalah $20,000.", 3500);
        return 0;
    }
    if (sourceType == KBILL_SRC_RESTO && amount > 10000) {
        ShowKajurToast(issuerid, TOAST_ERROR, "BATAS TAGIHAN RESTO", "Maksimal nominal tagihan restoran adalah $10,000.", 3500);
        return 0;
    }

    if (KajurBill_SyncCount(targetid) >= KBILL_MAX_UNPAID) {
        ShowKajurToast(issuerid, TOAST_ERROR, "TAGIHAN PENUH", "Warga tersebut sudah memiliki terlalu banyak tagihan belum dibayar!", 4000);
        return 0;
    }

    new cleanReason[96], cleanSrc[40];
    KajurTab_SanitizeTD(reason, cleanReason, sizeof(cleanReason));
    KajurTab_StripColorTags(sourceName, cleanSrc, sizeof(cleanSrc));

    new q[1024];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_invoices` (`issuer_char_id`, `issuer_name`, `target_char_id`, `target_name`, `source_type`, `source_id`, `source_name`, `amount`, `reason`, `pos_payload`, `status`, `created_at`) \
        VALUES (%d, '%e', %d, '%e', %d, %d, '%e', %d, '%e', '%e', 0, %d)",
        PlayerData[issuerid][pID], ReturnName(issuerid, 0),
        PlayerData[targetid][pID], ReturnName(targetid, 0),
        sourceType, sourceSqlId, cleanSrc, amount, cleanReason, posPayload, gettime()
    );

    new Cache:res = mysql_query(g_iHandle, q);
    new invId = cache_insert_id();
    cache_delete(res);

    if (invId <= 0) {
        ShowKajurToast(issuerid, TOAST_ERROR, "DB ERROR", "Gagal menyimpan tagihan ke database.", 3500);
        return 0;
    }

    gKBill_IssueTick[issuerid] = GetTickCount();
    gKBill_UnpaidCount[targetid]++;
    gKBill_LastPendingID[targetid] = invId;

    PlayerPlaySound(issuerid, 1057, 0.0, 0.0, 0.0);
    PlayerPlaySound(targetid, 1085, 0.0, 0.0, 0.0);

    ShowKajurToast(issuerid, TOAST_SUCCESS, "TAGIHAN TERKIRIM",
        sprintf("Invoice #%d (%s) dikirim ke %s.", invId, FormatNumber(amount), ReturnName(targetid, 0)), 4000);

    ShowKajurToast(targetid, TOAST_WARNING, "TAGIHAN MASUK",
        sprintf("%s menagih %s (%s). Ketik /bayar atau buka /tablet!", cleanSrc, FormatNumber(amount), cleanReason), 6500);

    SendServerMessage(targetid, "[TAGIHAN #%d] "YELLOW"%s "WHITE"(%s) mengirim tagihan "GREEN"%s "WHITE"- Alasan: "CYAN"%s", invId, ReturnName(issuerid, 0), cleanSrc, FormatNumber(amount), cleanReason);
    SendServerMessage(targetid, "Ketik "YELLOW"/bayar "WHITE"(Cash / Bank) atau buka tab "CYAN"TAGIHAN "WHITE"di "YELLOW"/tablet"WHITE"!");

    if (!Dialog_Opened(targetid) && !g_KajurTabletOpen[targetid] && !g_KajurInvOpen[targetid] && !g_KajurPhoneOpen[targetid] && issuerid != targetid) {
        SetPVarInt(targetid, "KBill_QuickID", invId);
        Dialog_Show(targetid, KBillQuickPay, DIALOG_STYLE_LIST,
            sprintf("Tagihan Masuk #%d - %s", invId, cleanSrc),
            sprintf(WHITE"Pengirim: "YELLOW"%s\n"WHITE"Nominal: "GREEN"%s "WHITE"| Ket: "CYAN"%s\n"GREEN">> BAYAR PAKAI CASH (Uang Tunai)\n"CYAN">> BAYAR PAKAI BANK (Rekening)\n"GREY"Tunda (Bayar nanti di /tablet)",
                ReturnName(issuerid, 0), FormatNumber(amount), cleanReason),
            "Pilih", "Tutup"
        );
    }
    return invId;
}

stock KajurBill_Pay(playerid, invoiceId, bool:useBank)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0 || invoiceId <= 0) return 0;

    if (GetTickCount() - gKBill_PayTick[playerid] < KBILL_PAY_COOLDOWN) {
        ShowKajurToast(playerid, TOAST_WARNING, "MEMPROSES", "Tunggu sebentar sebelum membayar tagihan lain.", 2500);
        return 0;
    }
    gKBill_PayTick[playerid] = GetTickCount();

    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `issuer_char_id`, `issuer_name`, `source_type`, `source_id`, `source_name`, `amount`, `reason`, `pos_payload` \
        FROM `kajur_invoices` WHERE `id` = %d AND `target_char_id` = %d AND `status` = 0 LIMIT 1",
        invoiceId, PlayerData[playerid][pID]
    );
    new Cache:res = mysql_query(g_iHandle, q);
    if (cache_num_rows() < 1) {
        cache_delete(res);
        ShowKajurToast(playerid, TOAST_ERROR, "TAGIHAN INVALID", "Tagihan sudah dibayar, dibatalkan, atau bukan milikmu.", 3500);
        KajurBill_SyncCount(playerid);
        return 0;
    }

    new issuerCharId, sourceType, sourceId, amount;
    new billIssuer[MAX_PLAYER_NAME], sourceName[40], reason[96], posPayload[128];
    cache_get_value_name_int(0, "issuer_char_id", issuerCharId);
    cache_get_value_name(0, "issuer_name", billIssuer, sizeof(billIssuer));
    cache_get_value_name_int(0, "source_type", sourceType);
    cache_get_value_name_int(0, "source_id", sourceId);
    cache_get_value_name(0, "source_name", sourceName, sizeof(sourceName));
    cache_get_value_name_int(0, "amount", amount);
    cache_get_value_name(0, "reason", reason, sizeof(reason));
    cache_get_value_name(0, "pos_payload", posPayload, sizeof(posPayload));
    cache_delete(res);

    if (amount < 1) return 0;

    // 1. Validate Buyer Balance
    if (useBank) {
        if (PlayerData[playerid][pBankMoney] < amount) {
            ShowKajurToast(playerid, TOAST_ERROR, "SALDO BANK KURANG",
                sprintf("Butuh %s di Bank (Saldo: %s).", FormatNumber(amount), FormatNumber(PlayerData[playerid][pBankMoney])), 4000);
            return 0;
        }
    } else {
        if (GetMoney(playerid) < amount) {
            ShowKajurToast(playerid, TOAST_ERROR, "UANG TUNAI KURANG",
                sprintf("Butuh %s tunai (Cash: %s).", FormatNumber(amount), FormatNumber(GetMoney(playerid))), 4000);
            return 0;
        }
    }

    // 2. If Mapped Resto POS item order, validate kitchen stock AND buyer inventory BEFORE charging!
    new posSlots[6], posQtys[6], posPairs = 0, posTotalQty = 0;
    new bool:hasRestoItems = false;
    if (sourceType == KBILL_SRC_RESTO && !isnull(posPayload) && KajurResto_ParsePayload(posPayload, posSlots, posQtys, posPairs, 6)) {
        for (new k = 0; k < posPairs; k++) posTotalQty += posQtys[k];
        if (gKResto_Stock < posTotalQty) {
            ShowKajurToast(playerid, TOAST_ERROR, "STOK DAPUR HABIS",
                sprintf("Stok dapur %s tersisa %d porsi (Pesanan: %d). Minta Chef masak dulu!", gKResto_Name, gKResto_Stock, posTotalQty), 4500);
            return 0;
        }
        new neededSlots = 0, Float:addWeight = 0.0;
        new chkName[28], chkModel, chkPrice;
        for (new k = 0; k < posPairs; k++) {
            if (KajurResto_GetMenuInfo(posSlots[k], chkName, sizeof(chkName), chkModel, chkPrice)) {
                if (!Inventory_HasItem(playerid, chkName)) neededSlots++;
                addWeight += (Inventory_GetItemWeight(chkName) * float(posQtys[k]));
            }
        }
        if (Inventory_Items(playerid) + neededSlots > Inventory_GetMaxSlots(playerid)) {
            ShowKajurToast(playerid, TOAST_ERROR, "SLOT TAS PENUH", "Kosongkan slot tas terlebih dahulu sebelum membayar pesanan makanan!", 4000);
            return 0;
        }
        if (Inventory_GetTotalWeight(playerid) + addWeight > Inventory_GetMaxWeight(playerid) + 0.001) {
            ShowKajurToast(playerid, TOAST_ERROR, "TAS TERLALU BERAT", "Kurangi beban tas terlebih dahulu sebelum membayar pesanan makanan!", 4000);
            return 0;
        }
        hasRestoItems = true;
    }

    // 3. ATOMIC DB TRANSITION — immune to double-pay & race conditions!
    new newStatus = useBank ? KBILL_STATUS_BANK : KBILL_STATUS_CASH;
    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `kajur_invoices` SET `status` = %d, `paid_at` = %d WHERE `id` = %d AND `target_char_id` = %d AND `status` = 0",
        newStatus, gettime(), invoiceId, PlayerData[playerid][pID]
    );
    new Cache:upd = mysql_query(g_iHandle, q);
    new affected = cache_affected_rows();
    cache_delete(upd);

    if (affected != 1) {
        ShowKajurToast(playerid, TOAST_ERROR, "SUDAH DIPROSES", "Tagihan ini sudah terbayar sebelumnya.", 3500);
        KajurBill_SyncCount(playerid);
        return 0;
    }

    // 4. Charge Buyer
    if (useBank) {
        PlayerData[playerid][pBankMoney] -= amount;
        CallLocalFunction("KajurItemNotif_Push", "dsddd", playerid, "Bank Debit", 1212, amount, 0);
    } else {
        GiveMoney(playerid, -amount);
    }
    SQL_SaveCharacter(playerid);

    // 5. 100% Settlement into Faction or Resto Vault!
    switch (sourceType) {
        case KBILL_SRC_LSPD, KBILL_SRC_MEDIC, KBILL_SRC_GOV, KBILL_SRC_NEWS: {
            new fac = KajurTab_FindFactionBySQL(sourceId);
            if (fac != -1) {
                if (amount > 2147483647 - FactionData[fac][factionMoney]) FactionData[fac][factionMoney] = 2147483647;
                else FactionData[fac][factionMoney] += amount;
                FactionData[fac][factionDepositMoney] = amount;
                format(FactionData[fac][factionDeposit], MAX_PLAYER_NAME, "%s", ReturnName(playerid, 0));
                Faction_Save(fac);
            }
        }
        case KBILL_SRC_RESTO: {
            if (amount > 2147483647 - gKResto_Vault) gKResto_Vault = 2147483647;
            else gKResto_Vault += amount;
            if (hasRestoItems && gKResto_Stock >= posTotalQty) {
                gKResto_Stock -= posTotalQty;
            }
            KajurResto_SaveConfig();
            CallLocalFunction("KajurOnb_Advance", "dd", playerid, 4);
        }
    }

    // 6. Auto-Deliver Resto Food/Drinks into Buyer Inventory!
    if (hasRestoItems) {
        new itName[28], itModel, itPrice, bool:anyFull = false;
        for (new k = 0; k < posPairs; k++) {
            if (KajurResto_GetMenuInfo(posSlots[k], itName, sizeof(itName), itModel, itPrice)) {
                if (Inventory_Add(playerid, itName, itModel, posQtys[k]) == -1) anyFull = true;
            }
        }
        if (anyFull) SendErrorMessage(playerid, "Kapasitas tas penuh, sebagian hidangan %s gagal diterima!", gKResto_Name);
        SendNearbyMessage(playerid, 12.0, X11_PLUM, "* %s melunasi pesanan %s dan menerima hidangan langsung dari pelayan.", ReturnName(playerid, 0, 1), gKResto_Name);
    }

    // 7. Notify Buyer & Issuer
    if (gKBill_UnpaidCount[playerid] > 0) gKBill_UnpaidCount[playerid]--;
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

    new methodStr[12];
    format(methodStr, sizeof(methodStr), useBank ? "BANK" : "CASH");

    ShowKajurToast(playerid, TOAST_SUCCESS, "PEMBAYARAN LUNAS",
        sprintf("Invoice #%d sebesar %s dibayar via %s.", invoiceId, FormatNumber(amount), methodStr), 4500);
    SendServerMessage(playerid, "[GLTAB BILLING] Tagihan #%d (%s) sebesar "GREEN"%s "WHITE"lunas via "CYAN"%s"WHITE"!", invoiceId, sourceName, FormatNumber(amount), methodStr);

    foreach (new i : Player) {
        if (IsPlayerConnected(i) && PlayerData[i][pID] == issuerCharId && i != playerid) {
            PlayerPlaySound(i, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(i, TOAST_SUCCESS, "TAGIHAN DIBAYAR",
                sprintf("%s membayar #%d (%s via %s). 100%% masuk kas!", ReturnName(playerid, 0), invoiceId, FormatNumber(amount), methodStr), 5000);
            SendServerMessage(i, "[POS/BILLING] "YELLOW"%s "WHITE"melunasi Invoice #%d sebesar "GREEN"%s "WHITE"(%s) -> 100%% masuk kas %s.", ReturnName(playerid, 0), invoiceId, FormatNumber(amount), methodStr, sourceName);
            break;
        }
    }

    Log_Write("logs/kajur_billing.txt", "[%s] Invoice #%d PAID (%s) | Buyer: %s | Issuer: %s | Source: %s | Amount: %s | Reason: %s",
        ReturnDate(), invoiceId, methodStr, ReturnName(playerid, 0), billIssuer, sourceName, FormatNumber(amount), reason);
    return 1;
}

stock KajurBill_Cancel(actorid, invoiceId)
{
    if (!IsPlayerConnected(actorid) || invoiceId <= 0) return 0;
    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `issuer_char_id`, `target_char_id`, `source_type` FROM `kajur_invoices` WHERE `id` = %d AND `status` = 0 LIMIT 1",
        invoiceId
    );
    new Cache:chk = mysql_query(g_iHandle, q);
    if (cache_num_rows() < 1) {
        cache_delete(chk);
        ShowKajurToast(actorid, TOAST_ERROR, "GAGAL BATAL", "Tagihan tidak ditemukan atau sudah diproses.", 3000);
        return 0;
    }
    new issCid, tgtCid, srcType;
    cache_get_value_name_int(0, "issuer_char_id", issCid);
    cache_get_value_name_int(0, "target_char_id", tgtCid);
    cache_get_value_name_int(0, "source_type", srcType);
    cache_delete(chk);

    new bool:canCancel = (issCid == PlayerData[actorid][pID] || AccountData[actorid][pAdmin] >= 4 || (srcType == KBILL_SRC_RESTO && g_KajurRestoRank[actorid] >= 4));
    if (!canCancel) {
        ShowKajurToast(actorid, TOAST_ERROR, "AKSES DITOLAK", "Kamu tidak punya izin membatalkan tagihan ini.", 3000);
        return 0;
    }

    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `kajur_invoices` SET `status` = %d WHERE `id` = %d AND `status` = 0",
        KBILL_STATUS_CANCEL, invoiceId
    );
    new Cache:res = mysql_query(g_iHandle, q);
    new aff = cache_affected_rows();
    cache_delete(res);
    if (aff > 0) {
        foreach (new t : Player) {
            if (IsPlayerConnected(t) && PlayerData[t][pID] == tgtCid) {
                if (gKBill_UnpaidCount[t] > 0) gKBill_UnpaidCount[t]--;
                ShowKajurToast(t, TOAST_INFO, "TAGIHAN DIBATALKAN", sprintf("Invoice #%d telah dibatalkan.", invoiceId), 3500);
                break;
            }
        }
        ShowKajurToast(actorid, TOAST_INFO, "TAGIHAN DIBATALKAN", sprintf("Invoice #%d telah dibatalkan.", invoiceId), 3500);
        return 1;
    }
    return 0;
}

Dialog:KBillQuickPay(playerid, response, listitem, inputtext[])
{
    new invId = GetPVarInt(playerid, "KBill_QuickID");
    DeletePVar(playerid, "KBill_QuickID");
    if (!response || invId <= 0) return 1;

    switch (listitem) {
        case 2: KajurBill_Pay(playerid, invId, false);
        case 3: KajurBill_Pay(playerid, invId, true);
        case 4: ShowKajurToast(playerid, TOAST_INFO, "TAGIHAN TERSIMPAN", "Bayar kapan saja lewat /bayar atau tab TAGIHAN di /tablet.", 4000);
        default: KajurBill_OpenQuickDialog(playerid, invId);
    }
    return 1;
}

stock KajurBill_OpenQuickDialog(playerid, invoiceId)
{
    new q[192];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `issuer_name`, `source_name`, `amount`, `reason` FROM `kajur_invoices` WHERE `id` = %d AND `target_char_id` = %d AND `status` = 0 LIMIT 1",
        invoiceId, PlayerData[playerid][pID]
    );
    new Cache:res = mysql_query(g_iHandle, q);
    if (cache_num_rows() < 1) {
        cache_delete(res);
        ShowKajurToast(playerid, TOAST_INFO, "TIDAK ADA TAGIHAN", "Tidak ada tagihan aktif untuk dibayar.", 3500);
        return 0;
    }
    new iss[MAX_PLAYER_NAME], src[40], rsn[96], amt;
    cache_get_value_name(0, "issuer_name", iss, sizeof(iss));
    cache_get_value_name(0, "source_name", src, sizeof(src));
    cache_get_value_name_int(0, "amount", amt);
    cache_get_value_name(0, "reason", rsn, sizeof(rsn));
    cache_delete(res);

    SetPVarInt(playerid, "KBill_QuickID", invoiceId);
    Dialog_Show(playerid, KBillQuickPay, DIALOG_STYLE_LIST,
        sprintf("Tagihan #%d - %s", invoiceId, src),
        sprintf(WHITE"Pengirim: "YELLOW"%s\n"WHITE"Nominal: "GREEN"%s "WHITE"| Ket: "CYAN"%s\n"GREEN">> BAYAR PAKAI CASH (%s)\n"CYAN">> BAYAR PAKAI BANK (%s)\n"GREY"Tunda (Bayar nanti di /tablet)",
            iss, FormatNumber(amt), rsn, FormatNumber(GetMoney(playerid)), FormatNumber(PlayerData[playerid][pBankMoney])),
        "Bayar", "Tutup"
    );
    return 1;
}

// ========================= NEW CITIZEN STARTER PACK (LSIA AIRPORT -> GARKOT!) =========================

forward KajurStarter_Grant(playerid, bool:silentIfClaimed);
public KajurStarter_Grant(playerid, bool:silentIfClaimed)
{
    if (!IsPlayerConnected(playerid) || !PlayerData[playerid][pLogged] || PlayerData[playerid][pID] <= 0 || !PlayerData[playerid][pCreated])
        return 0;
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime] > 0) {
        if (!silentIfClaimed) ShowKajurToast(playerid, TOAST_ERROR, "TIDAK VALID", "Kamu tidak dapat mengklaim Starter Pack dalam kondisi saat ini.", 3500);
        return 0;
    }

    if (gKStarter_Lock[playerid]) return 0;
    gKStarter_Lock[playerid] = true;

    // 1x per UCP check (unless Admin Lv 5+ testing)
    new q[256];
    if (AccountData[playerid][pAdmin] < 5) {
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT `char_id` FROM `kajur_starterpack` WHERE `char_id` = %d OR LOWER(`account_name`) = LOWER('%e') LIMIT 1",
            PlayerData[playerid][pID], AccountData[playerid][pUsername]
        );
        new Cache:chkUcp = mysql_query(g_iHandle, q);
        new already = cache_num_rows();
        cache_delete(chkUcp);
        if (already > 0) {
            gKStarter_Lock[playerid] = false;
            if (!silentIfClaimed) {
                ShowKajurToast(playerid, TOAST_WARNING, "SUDAH DIKLAIM", "Akun UCP / karakter kamu sudah pernah menerima Starter Pack Warga Baru!", 4500);
            }
            return 0;
        }
    }

    // Check inventory slots & weight BEFORE committing DB claim!
    static const startItems[8][24] = {
        "GL Tablet", "Portable Radio", "Baterai HT", "PhoneCredits",
        "Cheeseburger", "Snack", "Bottle of Water", "Sprunk"
    };
    static const startQtys[8] = { 1, 1, 1, 100, 3, 3, 4, 2 };
    new needSlots = 0, Float:addWeight = 0.0;
    for (new i = 0; i < 8; i++) {
        if (!Inventory_HasItem(playerid, startItems[i])) needSlots++;
        addWeight += (Inventory_GetItemWeight(startItems[i]) * float(startQtys[i]));
    }
    if (Inventory_Items(playerid) + needSlots > Inventory_GetMaxSlots(playerid) || (Inventory_GetTotalWeight(playerid) + addWeight) > Inventory_GetMaxWeight(playerid) + 0.001) {
        gKStarter_Lock[playerid] = false;
        if (!silentIfClaimed) {
            ShowKajurToast(playerid, TOAST_ERROR, "TAS PENUH", "Kosongkan minimal 7 slot & 6 kg beban tas terlebih dahulu (/tas)!", 4500);
        }
        return 0;
    }

    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT IGNORE INTO `kajur_starterpack` (`char_id`, `account_name`, `claimed_at`) VALUES (%d, '%e', %d)",
        PlayerData[playerid][pID], AccountData[playerid][pUsername], gettime()
    );
    new Cache:res = mysql_query(g_iHandle, q);
    new inserted = cache_affected_rows();
    cache_delete(res);

    if (inserted != 1) {
        gKStarter_Lock[playerid] = false;
        if (!silentIfClaimed) {
            ShowKajurToast(playerid, TOAST_WARNING, "SUDAH DIKLAIM", "Karakter kamu sudah pernah menerima Starter Pack Warga Baru!", 4000);
        }
        return 0;
    }

    // 1. Starter Cash
    GiveMoney(playerid, KSTART_CASH_AMOUNT);
    SQL_SaveCharacter(playerid);

    // 2. Inventory Items: GL Tablet, Portable Radio, Baterai HT, PhoneCredits + Makanan & Minuman
    Inventory_Add(playerid, "GL Tablet", KTAB_ITEM_MODEL, 1);
    Inventory_Add(playerid, "Portable Radio", 18868, 1);
    Inventory_Add(playerid, "Baterai HT", 18874, 1);
    Inventory_Add(playerid, "PhoneCredits", 330, 100);
    Inventory_Add(playerid, "Cheeseburger", 2703, 3);
    Inventory_Add(playerid, "Snack", 2768, 3);
    Inventory_Add(playerid, "Bottle of Water", 1484, 4);
    Inventory_Add(playerid, "Sprunk", 1546, 2);

    // 3. Permanent Starter Motor Sanchez (Model 468) parked neatly inside dynamic default Garasi Kota!
    new garkotId = CallLocalFunction("KajurGarkot_GetDefaultId", "");
    if (garkotId <= 0) garkotId = 1;

    new plate[16];
    format(plate, sizeof(plate), "GL-%03d", (PlayerData[playerid][pID] % 900) + 100);
    new carIdx = Vehicle_Create(PlayerData[playerid][pID], KSTART_VEH_MODEL, KAIRPORT_GARKOT_X, KAIRPORT_GARKOT_Y, KAIRPORT_GARKOT_Z, KAIRPORT_GARKOT_A, 79, 1, 0, plate);

    if (carIdx != cellmin) {
        VehicleData[carIdx][cDespawn] = 1;
        if (IsValidVehicle(VehicleData[carIdx][cVehicle])) {
            SetVehicleVirtualWorld(VehicleData[carIdx][cVehicle], 50000 + carIdx);
        }
        CallLocalFunction("KajurGarkot_SetPending", "dd", carIdx, garkotId);
        Vehicle_Save(carIdx);
    }

    // Point GPS directly to live Default Garasi Kota!
    CallLocalFunction("KajurGarkot_SetWaypointDefault", "d", playerid);

    gKStarter_Lock[playerid] = false;
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);

    ShowKajurToast(playerid, TOAST_SUCCESS, "STARTER PACK BANDARA",
        "Diterima: $500, GL Tablet, Radio HT+Baterai, 100 Pulsa, Bekal, & Sanchez di Garkot!", 7000);

    SendServerMessage(playerid, "============= "CYAN"STARTER PACK WARGA BARU GREEN LINE RP "WHITE"=============");
    SendServerMessage(playerid, "  - Uang Tunai Awal: "GREEN"$%d", KSTART_CASH_AMOUNT);
    SendServerMessage(playerid, "  - Perangkat & Pulsa: "CYAN"1x GL Tablet, 1x Portable Radio, 1x Baterai HT, 100x Pulsa HP");
    SendServerMessage(playerid, "  - Konsumsi: "YELLOW"3x Cheeseburger, 3x Snack, 4x Air Mineral, 2x Sprunk");
    SendServerMessage(playerid, "  - Kendaraan: "GREEN"Motor Sanchez "WHITE"(Plat: "YELLOW"%s"WHITE") tersimpan di "CYAN"Garasi Kota Bandara"WHITE"!", plate);
    SendServerMessage(playerid, "  - Ikuti tanda merah GPS ke Garasi Kota lalu tekan "YELLOW"[ALT / N] "WHITE"atau "YELLOW"/garkot "WHITE"untuk mengeluarkannya!");

    Log_Write("logs/kajur_billing.txt", "[%s] STARTERPACK claimed by %s (CharID: %d, UCP: %s, SanchezPlate: %s -> Garkot #%d)",
        ReturnDate(), ReturnName(playerid, 0), PlayerData[playerid][pID], AccountData[playerid][pUsername], plate, garkotId);
    return 1;
}

// ========================= COMMANDS (ROLE RESTO + BILLING + STARTERPACK) =========================

CMD:setresto(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5 && g_KajurRestoRank[playerid] < 5)
        return SendErrorMessage(playerid, "Hanya Admin Lv 5+ atau Owner Resto (Rank 5) yang bisa mengangkat pegawai Resto!");

    new targetid, rank;
    if (sscanf(params, "ud", targetid, rank))
        return SendSyntaxMessage(playerid, "/setresto [playerid/Nama] [rank 1-5] (1=Trainee 2=Kasir 3=Chef 4=Manager 5=Owner)");
    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !PlayerData[targetid][pLogged])
        return SendErrorMessage(playerid, "Player tidak ditemukan atau belum login.");
    if (rank < 1 || rank > 5)
        return SendErrorMessage(playerid, "Rank Resto harus antara 1 sampai 5.");

    new q[512];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_resto_members` (`char_id`, `char_name`, `rank`, `added_by`, `created_at`) VALUES (%d, '%e', %d, '%e', %d) \
        ON DUPLICATE KEY UPDATE `rank` = %d, `char_name` = '%e'",
        PlayerData[targetid][pID], ReturnName(targetid, 0), rank, ReturnName(playerid, 0), gettime(), rank, ReturnName(targetid, 0)
    );
    mysql_tquery(g_iHandle, q);

    g_KajurRestoRank[targetid] = rank;
    g_KajurRestoDuty[targetid] = true;

    new rname[16]; KajurResto_GetRankName(rank, rname, sizeof(rname));
    ShowKajurToast(playerid, TOAST_SUCCESS, "ROLE RESTO", sprintf("%s diangkat menjadi %s di %s.", ReturnName(targetid, 0), rname, gKResto_Name), 4500);
    ShowKajurToast(targetid, TOAST_SUCCESS, "ROLE RESTO AKTIF", sprintf("Kamu resmi menjadi %s di %s! Gunakan /restotab atau /kasir.", rname, gKResto_Name), 5500);
    SendServerMessage(targetid, "[ROLE RESTO] Kamu diangkat sebagai "YELLOW"%s (Rank %d) "WHITE"di "CYAN"%s"WHITE"! Ketik "GREEN"/restotab "WHITE"atau "GREEN"/kasir"WHITE".", rname, rank, gKResto_Name);
    return 1;
}

CMD:pecatresto(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5 && g_KajurRestoRank[playerid] < 4)
        return SendErrorMessage(playerid, "Hanya Admin Lv 5+ atau Manager/Owner Resto yang bisa memecat pegawai!");

    new targetid;
    if (sscanf(params, "u", targetid))
        return SendSyntaxMessage(playerid, "/pecatresto [playerid/Nama]");
    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !SQL_IsCharacterLogged(targetid))
        return SendErrorMessage(playerid, "Player tidak ditemukan atau belum login karakter.");
    if (AccountData[playerid][pAdmin] < 5 && g_KajurRestoRank[targetid] >= g_KajurRestoRank[playerid])
        return SendErrorMessage(playerid, "Kamu tidak bisa memecat atasan atau rekan setara di Resto!");

    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_resto_members` WHERE `char_id` = %d", PlayerData[targetid][pID]);
    mysql_tquery(g_iHandle, q);

    g_KajurRestoRank[targetid] = 0;
    g_KajurRestoDuty[targetid] = false;
    CallLocalFunction("KajurTab_Close", "dd", targetid, 1);
    ShowKajurToast(playerid, TOAST_INFO, "PEGAWAI RESTO", sprintf("%s telah diberhentikan dari %s.", ReturnName(targetid, 0), gKResto_Name), 4000);
    ShowKajurToast(targetid, TOAST_WARNING, "ROLE RESTO", sprintf("Kamu telah diberhentikan dari %s.", gKResto_Name), 4500);
    return 1;
}

CMD:restoduty(playerid, params[])
{
    if (g_KajurRestoRank[playerid] < 1)
        return SendErrorMessage(playerid, "Kamu bukan pegawai Role Resto!");

    g_KajurRestoDuty[playerid] = !g_KajurRestoDuty[playerid];
    ShowKajurToast(playerid, g_KajurRestoDuty[playerid] ? TOAST_SUCCESS : TOAST_INFO, "RESTO DUTY",
        g_KajurRestoDuty[playerid] ? "Kamu sekarang ON-DUTY Resto! Buka /restotab untuk melayani." : "Kamu sekarang OFF-DUTY Resto.", 4000);
    return 1;
}

CMD:setrestopos(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5) return PermissionError(playerid);
    GetPlayerPos(playerid, gKResto_Pos[0], gKResto_Pos[1], gKResto_Pos[2]);
    if (!isnull(params)) {
        KajurTab_SanitizeTD(params, gKResto_Name, sizeof(gKResto_Name));
    }
    KajurResto_SaveConfig();
    ShowKajurToast(playerid, TOAST_SUCCESS, "LOKASI RESTO DISIMPAN", sprintf("Lokasi %s ditetapkan di posisimu sekarang!", gKResto_Name), 4500);
    return 1;
}

CMD:starterpack(playerid, params[])
{
    if (!IsPlayerSpawned(playerid) || !SQL_IsCharacterLogged(playerid)) return SendErrorMessage(playerid, "Kamu belum spawn.");
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime] > 0)
        return SendErrorMessage(playerid, "Tidak dapat mengklaim Starter Pack saat sekarat/diborgol/dipenjara.");
    if (PlayerData[playerid][pScore] > 2 && AccountData[playerid][pAdmin] < 5)
        return SendErrorMessage(playerid, "Starter Pack hanya tersedia untuk warga baru (Level 1-2).");

    KajurStarter_Grant(playerid, false);
    return 1;
}

CMD:bayar(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return SendErrorMessage(playerid, "Kamu belum spawn.");

    new invId = 0;
    if (!isnull(params) && IsNumeric(params)) invId = strval(params);
    else if (gKBill_LastPendingID[playerid] > 0) invId = gKBill_LastPendingID[playerid];

    if (invId > 0 && KajurBill_OpenQuickDialog(playerid, invId)) return 1;

    new q[160];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `id` FROM `kajur_invoices` WHERE `target_char_id` = %d AND `status` = 0 ORDER BY `id` DESC LIMIT 1",
        PlayerData[playerid][pID]
    );
    new Cache:res = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) {
        cache_get_value_name_int(0, "id", invId);
        cache_delete(res);
        KajurBill_OpenQuickDialog(playerid, invId);
        return 1;
    }
    cache_delete(res);
    ShowKajurToast(playerid, TOAST_INFO, "TIDAK ADA TAGIHAN", "Semua tagihanmu sudah lunas!", 3500);
    return 1;
}

// ========================= HOOKS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_invoices` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `issuer_char_id` INT(11) NOT NULL DEFAULT 0,\
            `issuer_name` VARCHAR(24) NOT NULL,\
            `target_char_id` INT(11) NOT NULL,\
            `target_name` VARCHAR(24) NOT NULL,\
            `source_type` TINYINT(4) NOT NULL,\
            `source_id` INT(11) NOT NULL DEFAULT 0,\
            `source_name` VARCHAR(40) NOT NULL,\
            `amount` INT(11) NOT NULL,\
            `reason` VARCHAR(96) NOT NULL,\
            `pos_payload` VARCHAR(128) NOT NULL DEFAULT '',\
            `status` TINYINT(4) NOT NULL DEFAULT 0,\
            `created_at` INT(11) NOT NULL,\
            `paid_at` INT(11) NOT NULL DEFAULT 0,\
            PRIMARY KEY (`id`),\
            INDEX `idx_target_status` (`target_char_id`, `status`),\
            INDEX `idx_source` (`source_type`, `source_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_mdt_reports` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `suspect_char_id` INT(11) NOT NULL DEFAULT 0,\
            `suspect_name` VARCHAR(24) NOT NULL,\
            `officer_name` VARCHAR(24) NOT NULL,\
            `title` VARCHAR(64) NOT NULL,\
            `charges` VARCHAR(160) NOT NULL,\
            `fine` INT(11) NOT NULL DEFAULT 0,\
            `jail_mins` INT(11) NOT NULL DEFAULT 0,\
            `created_at` INT(11) NOT NULL,\
            PRIMARY KEY (`id`),\
            INDEX `idx_suspect` (`suspect_name`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_med_records` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `patient_char_id` INT(11) NOT NULL DEFAULT 0,\
            `patient_name` VARCHAR(24) NOT NULL,\
            `doctor_name` VARCHAR(24) NOT NULL,\
            `diagnosis` VARCHAR(80) NOT NULL,\
            `treatment` VARCHAR(120) NOT NULL,\
            `bill_amount` INT(11) NOT NULL DEFAULT 0,\
            `cert_expire` INT(11) NOT NULL DEFAULT 0,\
            `created_at` INT(11) NOT NULL,\
            PRIMARY KEY (`id`),\
            INDEX `idx_patient` (`patient_name`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_gov_logs` (\
            `id` INT(11) NOT NULL AUTO_INCREMENT,\
            `actor_name` VARCHAR(24) NOT NULL,\
            `action_type` VARCHAR(28) NOT NULL,\
            `target_name` VARCHAR(32) NOT NULL,\
            `detail` VARCHAR(120) NOT NULL,\
            `amount` INT(11) NOT NULL DEFAULT 0,\
            `created_at` INT(11) NOT NULL,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_starterpack` (\
            `char_id` INT(11) NOT NULL,\
            `account_name` VARCHAR(32) NOT NULL,\
            `claimed_at` INT(11) NOT NULL,\
            PRIMARY KEY (`char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_resto_members` (\
            `char_id` INT(11) NOT NULL,\
            `char_name` VARCHAR(24) NOT NULL,\
            `rank` TINYINT(4) NOT NULL DEFAULT 1,\
            `added_by` VARCHAR(24) NOT NULL DEFAULT 'System',\
            `created_at` INT(11) NOT NULL,\
            PRIMARY KEY (`char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_resto_config` (\
            `id` INT(11) NOT NULL,\
            `name` VARCHAR(40) NOT NULL DEFAULT 'JOKS Lounge & Resto',\
            `vault` INT(11) NOT NULL DEFAULT 0,\
            `stock` INT(11) NOT NULL DEFAULT 250,\
            `pos_x` FLOAT NOT NULL DEFAULT 1234.15,\
            `pos_y` FLOAT NOT NULL DEFAULT -1389.50,\
            `pos_z` FLOAT NOT NULL DEFAULT 13.55,\
            PRIMARY KEY (`id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;", false
    );

    new Cache:rCfg = mysql_query(g_iHandle, "SELECT `name`, `vault`, `stock`, `pos_x`, `pos_y`, `pos_z` FROM `kajur_resto_config` WHERE `id` = 1 LIMIT 1");
    if (cache_num_rows() > 0) {
        cache_get_value_name(0, "name", gKResto_Name, sizeof(gKResto_Name));
        cache_get_value_name_int(0, "vault", gKResto_Vault);
        cache_get_value_name_int(0, "stock", gKResto_Stock);
        cache_get_value_name_float(0, "pos_x", gKResto_Pos[0]);
        cache_get_value_name_float(0, "pos_y", gKResto_Pos[1]);
        cache_get_value_name_float(0, "pos_z", gKResto_Pos[2]);
    } else {
        mysql_query(g_iHandle, "INSERT IGNORE INTO `kajur_resto_config` (`id`, `name`, `vault`, `stock`, `pos_x`, `pos_y`, `pos_z`) VALUES (1, 'JOKS Lounge & Resto', 0, 250, 1234.15, -1389.50, 13.55)", false);
    }
    cache_delete(rCfg);

    for (new t = 0; t < 2; t++) {
        for (new s = 0; s < KDISP_MAX_SLOTS; s++) gKDisp_Queue[t][s][kdActive] = false;
    }

    printf("[Green Line Module] GLTab Billing, Mapped Resto (%s), Dispatch 911 & LSIA Starter Pack loaded.", gKResto_Name);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKBill_UnpaidCount[playerid] = 0;
    gKBill_LastPendingID[playerid] = 0;
    gKBill_IssueTick[playerid] = 0;
    gKBill_PayTick[playerid] = 0;
    gKStarter_Lock[playerid] = false;
    g_KajurRestoRank[playerid] = 0;
    g_KajurRestoDuty[playerid] = false;
    gKResto_CookTick[playerid] = 0;
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (PlayerData[playerid][pLogged] && PlayerData[playerid][pID] > 0 && g_KajurRestoRank[playerid] == 0) {
        KajurResto_SyncPlayer(playerid);
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    gKStarter_Lock[playerid] = false;
    gKBill_UnpaidCount[playerid] = 0;
    gKBill_LastPendingID[playerid] = 0;
    g_KajurRestoRank[playerid] = 0;
    g_KajurRestoDuty[playerid] = false;
    return 1;
}
