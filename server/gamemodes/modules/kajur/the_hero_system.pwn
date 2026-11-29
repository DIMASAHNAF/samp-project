/*==============================================================================
    Green Line Roleplay - Limited Special Donate: "THE HERO" System
    Module: modules/kajur/the_hero_system.pwn

    Features:
      - Ultra-Exclusive Limited Slot Package (Max 5 Active Holders Server-Wide)
      - Highest Donate Tier: 2,500 Gold (Rp 500.000) | Probation: 30 Hari
      - Bonus Bundle: VIP Lv.4 (365 Hari), +1,000 Gold, +2 Gate, +2 Mapping, +1 CN
      - Limited Mini-Admin Utility (ONLY while /heroduty ON & logged to DB + Admins):
          * /herospec [id/off]  - Spectate terbatas (non-admin, 10s cooldown)
          * /herogoto [id]      - Teleport ke warga butuh bantuan (30s cooldown)
          * /herofix            - Repair kendaraan terdekat <= 5m (180s cooldown)
          * /herostuck [id]     - Unstuck warga nyangkut (60s cooldown)
          * /heroasks & /heroans - Lihat & jawab /ask warga (+helps_count)
          * /hc [pesan]         - Hero & Staff Chat Channel
          * /heroreport [id] [alasan] - Eskalasi prioritas ke Admin
      - Strict Anti-Abuse & Probation Path to Official Admin:
          * Admin Controls: /herolist, /herostrike, /herorevoke, /heropromote
          * 3 Strikes = Auto-Revoke + Quota Slot Opened Immediately
          * Good behavior during probation enables /heropromote -> Admin Level 1-3!
==============================================================================*/

#if defined _GL_THE_HERO_INC
    #endinput
#endif
#define _GL_THE_HERO_INC

#define GLDON_PRICE_THE_HERO    2500
#define GLHERO_MAX_SLOTS        5
#define GLHERO_PROBATION_DAYS   30
#define GLHERO_MAX_STRIKES      3

static gHero_ActiveSlotsCount = 0;

static bool:gHero_Active[MAX_PLAYERS] = {false, ...};
static bool:gHero_Duty[MAX_PLAYERS] = {false, ...};
static bool:gHero_Loaded[MAX_PLAYERS] = {false, ...};
static gHero_ExpiresAt[MAX_PLAYERS] = {0, ...};
static gHero_Helps[MAX_PLAYERS] = {0, ...};
static gHero_Strikes[MAX_PLAYERS] = {0, ...};
static gHero_SpecTarget[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};

static Float:gHero_SavedPos[MAX_PLAYERS][4];
static gHero_SavedInt[MAX_PLAYERS] = {0, ...};
static gHero_SavedVW[MAX_PLAYERS] = {0, ...};

static gHero_LastSpec[MAX_PLAYERS] = {0, ...};
static gHero_LastGoto[MAX_PLAYERS] = {0, ...};
static gHero_LastFix[MAX_PLAYERS] = {0, ...};
static gHero_LastStuck[MAX_PLAYERS] = {0, ...};
static gHero_LastReport[MAX_PLAYERS] = {0, ...};
static bool:gHero_Buying[MAX_PLAYERS] = {false, ...};

// ========================= HELPERS =========================

static GLHero_ResetPlayer(playerid)
{
    gHero_Active[playerid] = false;
    gHero_Duty[playerid] = false;
    gHero_Loaded[playerid] = false;
    gHero_ExpiresAt[playerid] = 0;
    gHero_Helps[playerid] = 0;
    gHero_Strikes[playerid] = 0;
    gHero_SpecTarget[playerid] = INVALID_PLAYER_ID;
    gHero_SavedPos[playerid][0] = 0.0;
    gHero_SavedPos[playerid][1] = 0.0;
    gHero_SavedPos[playerid][2] = 0.0;
    gHero_SavedPos[playerid][3] = 0.0;
    gHero_SavedInt[playerid] = 0;
    gHero_SavedVW[playerid] = 0;
    gHero_LastSpec[playerid] = 0;
    gHero_LastGoto[playerid] = 0;
    gHero_LastFix[playerid] = 0;
    gHero_LastStuck[playerid] = 0;
    gHero_LastReport[playerid] = 0;
    gHero_Buying[playerid] = false;
    return 1;
}

static GLHero_Log(playerid, const action[], const targetName[], const detail[])
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    new q[384];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_hero_logs` (`char_id`, `char_name`, `action`, `target_name`, `detail`, `created_at`) VALUES ('%d', '%e', '%e', '%e', '%e', '%d')",
        PlayerData[playerid][pID], NormalName(playerid), action, targetName, detail, gettime());
    mysql_tquery(g_iHandle, q);

    Log_Write("logs/donate_log.txt", "[HERO %s] %s | %s -> %s (%s)", ReturnDate(), NormalName(playerid), action, targetName, detail);
    return 1;
}

static GLHero_RefreshSlotCount()
{
    mysql_tquery(g_iHandle,
        "SELECT COUNT(*) AS `cnt` FROM `kajur_hero_members` WHERE `status` = 'ACTIVE' AND `expires_at` > UNIX_TIMESTAMP()",
        "GLHero_OnSlotCountLoaded", "");
    return 1;
}

forward GLHero_OnSlotCountLoaded();
public GLHero_OnSlotCountLoaded()
{
    if (cache_num_rows() > 0) {
        cache_get_value_int(0, "cnt", gHero_ActiveSlotsCount);
    } else {
        gHero_ActiveSlotsCount = 0;
    }
    return 1;
}

static GLHero_EndSpec(playerid)
{
    if (GetPlayerState(playerid) != PLAYER_STATE_SPECTATING || gHero_SpecTarget[playerid] == INVALID_PLAYER_ID)
        return 0;

    SetPlayerHealth(playerid, PlayerData[playerid][pHealth]);
    PlayerSpectatePlayer(playerid, INVALID_PLAYER_ID);
    PlayerSpectateVehicle(playerid, INVALID_VEHICLE_ID);
    PlayerData[playerid][pSpectator] = INVALID_PLAYER_ID;
    gHero_SpecTarget[playerid] = INVALID_PLAYER_ID;

    SetSpawnInfo(playerid, NO_TEAM, PlayerData[playerid][pSkin], gHero_SavedPos[playerid][0], gHero_SavedPos[playerid][1], gHero_SavedPos[playerid][2], gHero_SavedPos[playerid][3], 0, 0, 0, 0, 0, 0);
    TogglePlayerSpectating(playerid, false);
    SetPlayerInterior(playerid, gHero_SavedInt[playerid]);
    SetPlayerVirtualWorld(playerid, gHero_SavedVW[playerid]);

    if (PlayerData[playerid][pOnDuty]) {
        SetPlayerSkinEx(playerid, PlayerData[playerid][pSkinFaction]);
    }
    if (IsPlayerDuty(playerid)) RefreshFactionWeapon(playerid);
    else RefreshWeapon(playerid);
    return 1;
}

static bool:GLHero_CheckExpiry(playerid)
{
    if (!gHero_Active[playerid]) return false;
    if (gHero_ExpiresAt[playerid] > 0 && gettime() >= gHero_ExpiresAt[playerid]) {
        GLHero_EndSpec(playerid);
        gHero_Active[playerid] = false;
        gHero_Duty[playerid] = false;

        new q[192];
        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_hero_members` SET `status` = 'EXPIRED' WHERE `char_id` = '%d' AND `status` = 'ACTIVE'", PlayerData[playerid][pID]);
        mysql_tquery(g_iHandle, q);
        GLHero_RefreshSlotCount();

        SendCustomMessage(playerid, "THE HERO", "Masa tenggang The Hero kamu telah berakhir! Terima kasih atas kontribusimu di Green Line.");
        return false;
    }
    return true;
}

static GLHero_FindNearestVehicle(playerid, Float:maxDist = 5.0)
{
    new vid = GetPlayerVehicleID(playerid);
    if (vid > 0) return vid;

    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);

    new bestVeh = INVALID_VEHICLE_ID;
    new Float:bestDist = maxDist;
    for (new v = 1; v < MAX_VEHICLES; v++) {
        if (!IsValidVehicle(v)) continue;
        new Float:d = GetVehicleDistanceFromPoint(v, px, py, pz);
        if (d <= bestDist) {
            bestDist = d;
            bestVeh = v;
        }
    }
    return bestVeh;
}

static GLHero_BroadcastHero(color, const text[])
{
    foreach (new p : Player) {
        if (!IsPlayerConnected(p) || !SQL_IsCharacterLogged(p)) continue;
        if (gHero_Active[p] || AccountData[p][pAdmin] >= 1) {
            SendClientMessage(p, color, text);
        }
    }
    return 1;
}

static GLHero_ShowDashboard(playerid)
{
    new remSec = gHero_ExpiresAt[playerid] - gettime();
    if (remSec < 0) remSec = 0;
    new remDays = remSec / 86400;
    new remHours = (remSec % 86400) / 3600;

    new dutyStr[32];
    if (gHero_Duty[playerid]) format(dutyStr, sizeof(dutyStr), "{39FF14}ON DUTY");
    else format(dutyStr, sizeof(dutyStr), "{EF4444}OFF DUTY");

    new body[768];
    format(body, sizeof(body),
        "Informasi The Hero (Limited %d/%d)\tStatus\n\
        {39FF14}Toggle Hero Duty (/heroduty)\t%s\n\
        {FFFFFF}Sisa Masa Tenggang Probation\t{FDE047}%d Hari %d Jam\n\
        {FFFFFF}Skor Bantuan Warga (Promosi Admin)\t{39FF14}%d Bantuan\n\
        {FFFFFF}Poin Peringatan Anti-Abuse (Max 3)\t%d / %d Strike\n\
        {FFFFFF}Panduan Command Mini-Admin The Hero\tLihat Daftar",
        gHero_ActiveSlotsCount, GLHERO_MAX_SLOTS,
        dutyStr,
        remDays, remHours,
        gHero_Helps[playerid],
        gHero_Strikes[playerid], GLHERO_MAX_STRIKES
    );
    Dialog_Show(playerid, GLHero_Menu, DIALOG_STYLE_TABLIST_HEADERS, "Green Line | THE HERO Dashboard", body, "Pilih", "Tutup");
    return 1;
}

// ========================= PUBLIC EXPORTS =========================

forward GLHero_GetActiveCount();
public GLHero_GetActiveCount()
{
    return gHero_ActiveSlotsCount;
}

forward GLHero_IsActive(playerid);
public GLHero_IsActive(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    return GLHero_CheckExpiry(playerid) ? 1 : 0;
}

forward GLHero_GrantToPlayer(playerid, days, const actor[], withBonus);
public GLHero_GrantToPlayer(playerid, days, const actor[], withBonus)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    if (days < 1) days = GLHERO_PROBATION_DAYS;
    new now = gettime();
    new exp = now + (days * 86400);

    gHero_Active[playerid] = true;
    gHero_Loaded[playerid] = true;
    gHero_Duty[playerid] = false;
    gHero_ExpiresAt[playerid] = exp;
    gHero_Strikes[playerid] = 0;

    new q[512];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_hero_members` (`char_id`, `char_name`, `account_id`, `status`, `helps_count`, `strikes`, `started_at`, `expires_at`, `granted_by`, `notes`) \
        VALUES ('%d', '%e', '%d', 'ACTIVE', 0, 0, '%d', '%d', '%e', 'Probation %d hari') \
        ON DUPLICATE KEY UPDATE `char_name` = '%e', `account_id` = '%d', `status` = 'ACTIVE', `strikes` = 0, `started_at` = '%d', `expires_at` = '%d', `granted_by` = '%e'",
        PlayerData[playerid][pID], NormalName(playerid), AccountData[playerid][pID], now, exp, actor, days,
        NormalName(playerid), AccountData[playerid][pID], now, exp, actor);
    mysql_tquery(g_iHandle, q);

    if (withBonus) {
        if (PlayerData[playerid][pVip] < 4 || PlayerData[playerid][pVipTime] < now) {
            PlayerData[playerid][pVip] = 4;
            PlayerData[playerid][pVipTime] = now + (365 * 86400);
        }
        PlayerData[playerid][pGold] += 1000;
        PlayerData[playerid][pClaims][0] += 2;
        PlayerData[playerid][pClaims][1] += 2;
        CallLocalFunction("GLDonate_AddCNTicket", "dd", playerid, 1);
    }
    SQL_SaveCharacter(playerid);

    gHero_ActiveSlotsCount++;
    GLHero_RefreshSlotCount();
    GLHero_Log(playerid, "ACTIVATE_HERO", NormalName(playerid), sprintf("Durasi %d hari | By: %s", days, actor));
    CallLocalFunction("GLDonate_Log", "dsiss", playerid, "THE_HERO_GRANT", 0, sprintf("Probation %d hari (Bonus:%d)", days, withBonus), actor);

    ShowKajurToast(playerid, TOAST_SUCCESS, "THE HERO AKTIF!", "Selamat! Akses Limited THE HERO aktif! Ketik /hero untuk panel.", 6000);
    SendCustomMessage(playerid, "THE HERO", "Selamat {FDE047}%s"WHITE"! Status Limited {39FF14}THE HERO"WHITE" (%d hari) telah aktif! Ketik {39FF14}/hero"WHITE".", NormalName(playerid), days);
    SendClientMessageToAllEx(0x39FF14FF, "[THE HERO] {FFFFFF}Selamat kepada {FDE047}%s {FFFFFF}yang resmi menyandang gelar donatur eksklusif {39FF14}THE HERO{FFFFFF}!", NormalName(playerid));
    return 1;
}

forward GLHero_TryBuyWithGold(playerid);
public GLHero_TryBuyWithGold(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid))
        return 0;

    if (GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Karaktermu sudah berstatus aktif sebagai THE HERO!");

    if (gHero_Buying[playerid])
        return SendErrorMessage(playerid, "Pembelian sedang diproses, mohon tunggu sebentar.");

    if (PlayerData[playerid][pGold] < GLDON_PRICE_THE_HERO)
        return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_THE_HERO);

    if (gHero_ActiveSlotsCount >= GLHERO_MAX_SLOTS)
        return SendErrorMessage(playerid, "Kuota Limited THE HERO (%d/%d) saat ini sedang PENUH!", gHero_ActiveSlotsCount, GLHERO_MAX_SLOTS);

    gHero_Buying[playerid] = true;
    mysql_tquery(g_iHandle,
        "SELECT COUNT(*) AS `cnt` FROM `kajur_hero_members` WHERE `status` = 'ACTIVE' AND `expires_at` > UNIX_TIMESTAMP()",
        "GLHero_OnBuySlotCheck", "dd", playerid, g_MysqlRaceCheck[playerid]);
    return 1;
}

forward GLHero_OnBuySlotCheck(playerid, raceCheck);
public GLHero_OnBuySlotCheck(playerid, raceCheck)
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid]) {
        gHero_Buying[playerid] = false;
        return 0;
    }

    gHero_Buying[playerid] = false;
    new cnt = 0;
    if (cache_num_rows() > 0) cache_get_value_int(0, "cnt", cnt);
    gHero_ActiveSlotsCount = cnt;

    if (cnt >= GLHERO_MAX_SLOTS)
        return SendErrorMessage(playerid, "Maaf, kuota Limited THE HERO (%d/%d) baru saja penuh!", cnt, GLHERO_MAX_SLOTS);

    if (PlayerData[playerid][pGold] < GLDON_PRICE_THE_HERO)
        return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_THE_HERO);

    PlayerData[playerid][pGold] -= GLDON_PRICE_THE_HERO;
    CallLocalFunction("GLDonate_Log", "dsiss", playerid, "BUY_THE_HERO", -GLDON_PRICE_THE_HERO, "Limited Special Donate THE HERO (30d)", "Self");
    return GLHero_GrantToPlayer(playerid, GLHERO_PROBATION_DAYS, "Self (2500 Gold)", 1);
}

// ========================= MYSQL PLAYER LOAD =========================

forward GLHero_OnPlayerLoaded(playerid, raceCheck);
public GLHero_OnPlayerLoaded(playerid, raceCheck)
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid])
        return 0;

    gHero_Loaded[playerid] = true;
    if (cache_num_rows() == 0) {
        gHero_Active[playerid] = false;
        return 1;
    }

    new st[16], exp, helps, strikes;
    cache_get_value(0, "status", st, sizeof(st));
    cache_get_value_int(0, "expires_at", exp);
    cache_get_value_int(0, "helps_count", helps);
    cache_get_value_int(0, "strikes", strikes);

    if (!strcmp(st, "ACTIVE", true)) {
        if (exp > gettime()) {
            gHero_Active[playerid] = true;
            gHero_ExpiresAt[playerid] = exp;
            gHero_Helps[playerid] = helps;
            gHero_Strikes[playerid] = strikes;
            SendCustomMessage(playerid, "THE HERO", "Status Limited {39FF14}THE HERO"WHITE" aktif (Helps: %d | Strike: %d/%d). Ketik /hero.", helps, strikes, GLHERO_MAX_STRIKES);
        } else {
            gHero_Active[playerid] = false;
            new q[160];
            mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_hero_members` SET `status` = 'EXPIRED' WHERE `char_id` = '%d'", PlayerData[playerid][pID]);
            mysql_tquery(g_iHandle, q);
            GLHero_RefreshSlotCount();
        }
    }
    return 1;
}

forward GLHero_OnListLoaded(playerid);
public GLHero_OnListLoaded(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;

    new rows = cache_num_rows();
    if (rows == 0)
        return SendErrorMessage(playerid, "Belum ada pemegang paket Limited THE HERO.");

    static body[2048];
    body[0] = EOS;
    strcat(body, "Nama Karakter\tStatus\tHelps\tStrike\tSisa\n");

    new cname[32], st[16], helps, strikes, exp, now = gettime();
    for (new i = 0; i < rows && i < 20; i++) {
        cache_get_value(i, "char_name", cname, sizeof(cname));
        cache_get_value(i, "status", st, sizeof(st));
        cache_get_value_int(i, "helps_count", helps);
        cache_get_value_int(i, "strikes", strikes);
        cache_get_value_int(i, "expires_at", exp);

        new remDays = (exp > now) ? ((exp - now) / 86400) : 0;
        strcat(body, sprintf("%s\t%s\t%d\t%d/3\t%d hr\n", cname, st, helps, strikes, remDays));
    }
    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS,
        sprintf("THE HERO Holders (%d/%d Slot Aktif)", gHero_ActiveSlotsCount, GLHERO_MAX_SLOTS), body, "Tutup", "");
    return 1;
}

// ========================= DIALOG HANDLERS =========================

Dialog:GLHero_Menu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!GLHero_CheckExpiry(playerid)) return SendErrorMessage(playerid, "Akses The Hero tidak aktif.");

    switch (listitem) {
        case 0: {
            cmd_heroduty(playerid, "");
        }
        case 1, 2, 3, 4: {
            new info[1024];
            format(info, sizeof(info),
                "{39FF14}GREEN LINE ROLEPLAY - PANDUAN THE HERO\n\n\
                {FFFFFF}Pemegang paket terbatas {FDE047}THE HERO {FFFFFF}(maks 5 orang) mendapat akses\n\
                mini-admin selama masa tenggang {39FF14}30 hari {FFFFFF}untuk membantu warga kota.\n\n\
                {39FF14}Daftar Command (Wajib /heroduty ON terlebih dahulu):\n\
                {FFFFFF}- /heroduty          : Aktifkan / matikan mode tugas The Hero\n\
                {FFFFFF}- /herospec [id/off] : Pantau/spectate warga (non-admin)\n\
                {FFFFFF}- /herogoto [id]     : Teleport bantu warga di lapangan\n\
                {FFFFFF}- /herofix           : Perbaiki mobil terdekat (cooldown 3 menit)\n\
                {FFFFFF}- /herostuck [id]    : Lepaskan warga yang nyangkut (cooldown 1 menit)\n\
                {FFFFFF}- /heroasks & /heroans : Lihat & jawab pertanyaan /ask warga\n\
                {FFFFFF}- /hc [pesan]        : Chat internal bersama The Hero & Admin\n\
                {FFFFFF}- /heroreport [id] [alasan] : Lapor cepat pelanggar ke Admin\n\n\
                {EF4444}PERINGATAN ANTI-ABUSE:\n\
                {FFFFFF}Semua aksi dicatat ke log & dipantau Admin! Melakukan penyalahgunaan akan\n\
                diberi Strike ({EF4444}3 Strike = Dicabut Tanpa Refund{FFFFFF}). Berkelakuan baik &\n\
                aktif membantu warga berpeluang diangkat Admin resmi via /heropromote!"
            );
            Dialog_Show(playerid, GLHero_HelpDlg, DIALOG_STYLE_MSGBOX, "THE HERO - Fitur & Aturan", info, "Kembali", "Tutup");
        }
    }
    return 1;
}

Dialog:GLHero_HelpDlg(playerid, response, listitem, inputtext[])
{
    if (response && GLHero_CheckExpiry(playerid)) GLHero_ShowDashboard(playerid);
    return 1;
}

// ========================= HERO COMMANDS =========================

CMD:hero(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Fitur ini khusus pemegang paket Limited THE HERO (buka /donate untuk info & kuota).");

    return GLHero_ShowDashboard(playerid);
}

CMD:heromenu(playerid, params[])
    return cmd_hero(playerid, params);

CMD:heroduty(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Hanya pemegang Limited THE HERO aktif yang bisa menggunakan command ini.");

    if (PlayerData[playerid][pJailTime] > 0 || PlayerData[playerid][pPrisoned] || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pStunned])
        return SendErrorMessage(playerid, "Kamu tidak bisa masuk Hero Duty saat jail, injured, cuffed, atau tazed!");

    if (gHero_Duty[playerid]) {
        GLHero_EndSpec(playerid);
        gHero_Duty[playerid] = false;
        GLHero_Log(playerid, "HERO_DUTY", NormalName(playerid), "OFF");
        GLHero_BroadcastHero(0x94A3B8FF, sprintf("[THE HERO] %s keluar dari Hero Duty.", NormalName(playerid)));
        ShowKajurToast(playerid, TOAST_INFO, "HERO DUTY OFF", "Mode mini-admin The Hero dinonaktifkan.", 3500);
    } else {
        gHero_Duty[playerid] = true;
        GLHero_Log(playerid, "HERO_DUTY", NormalName(playerid), "ON");
        GLHero_BroadcastHero(0x39FF14FF, sprintf("[THE HERO] %s sekarang ON DUTY membantu warga.", NormalName(playerid)));
        ShowKajurToast(playerid, TOAST_SUCCESS, "HERO DUTY ON", "Kamu sekarang ON DUTY sebagai The Hero! Hindari penyalahgunaan.", 4000);
    }
    return 1;
}

CMD:herospec(playerid, params[])
{
    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Khusus pemegang Limited THE HERO aktif.");

    if (!gHero_Duty[playerid])
        return SendErrorMessage(playerid, "Aktifkan /heroduty terlebih dahulu!");

    if (!isnull(params) && !strcmp(params, "off", true)) {
        if (!GLHero_EndSpec(playerid))
            return SendErrorMessage(playerid, "Kamu sedang tidak melakukan herospec.");

        GLHero_Log(playerid, "HERO_SPEC_OFF", NormalName(playerid), "Stop Spectating");
        return SendCustomMessage(playerid, "THE HERO", "Mode spectate dihentikan.");
    }

    if (GetTickCount() - gHero_LastSpec[playerid] < 10000)
        return SendErrorMessage(playerid, "Tunggu 10 detik sebelum mengganti target /herospec.");

    new userid;
    if (sscanf(params, "u", userid))
        return SendSyntaxMessage(playerid, "/herospec [playerid/nama] (atau /herospec off)");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid) || !SQL_IsCharacterLogged(userid))
        return SendErrorMessage(playerid, "Pemain target tidak valid atau belum login.");

    if (userid == playerid)
        return SendErrorMessage(playerid, "Tidak bisa spectate diri sendiri.");

    if (AccountData[userid][pAdmin] >= 1)
        return SendErrorMessage(playerid, "Tidak diizinkan spectate Admin/Staff!");

    if (GetPlayerState(playerid) != PLAYER_STATE_SPECTATING) {
        GetPlayerPos(playerid, gHero_SavedPos[playerid][0], gHero_SavedPos[playerid][1], gHero_SavedPos[playerid][2]);
        GetPlayerFacingAngle(playerid, gHero_SavedPos[playerid][3]);
        gHero_SavedInt[playerid] = GetPlayerInterior(playerid);
        gHero_SavedVW[playerid] = GetPlayerVirtualWorld(playerid);
        GetPlayerHealth(playerid, PlayerData[playerid][pHealth]);
    }

    gHero_LastSpec[playerid] = GetTickCount();
    gHero_SpecTarget[playerid] = userid;
    PlayerData[playerid][pSpectator] = userid;
    TogglePlayerSpectating(playerid, 1);
    SetPlayerInterior(playerid, GetPlayerInterior(userid));
    SetPlayerVirtualWorld(playerid, GetPlayerVirtualWorld(userid));

    if (IsPlayerInAnyVehicle(userid)) PlayerSpectateVehicle(playerid, GetPlayerVehicleID(userid));
    else PlayerSpectatePlayer(playerid, userid);

    GLHero_Log(playerid, "HERO_SPEC", NormalName(userid), sprintf("Spec ID:%d", userid));
    SendAdminMessage(0x94A3B8FF, "[HERO LOG] %s mulai /herospec terhadap %s (%d).", NormalName(playerid), NormalName(userid), userid);
    SendCustomMessage(playerid, "THE HERO", "Sedang memantau {39FF14}%s (%d)"WHITE". Ketik /herospec off untuk berhenti.", NormalName(userid), userid);
    return 1;
}

CMD:herogoto(playerid, params[])
{
    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Khusus pemegang Limited THE HERO aktif.");
    if (!gHero_Duty[playerid])
        return SendErrorMessage(playerid, "Aktifkan /heroduty terlebih dahulu!");

    if (GetTickCount() - gHero_LastGoto[playerid] < 30000)
        return SendErrorMessage(playerid, "Cooldown /herogoto aktif (tunggu 30 detik antar teleport).");

    if (PlayerData[playerid][pJailTime] > 0 || PlayerData[playerid][pPrisoned] || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pStunned] || IsPlayerInEvent(playerid))
        return SendErrorMessage(playerid, "Tidak bisa menggunakan /herogoto dalam kondisi karaktermu saat ini.");

    new userid;
    if (sscanf(params, "u", userid))
        return SendSyntaxMessage(playerid, "/herogoto [playerid/nama]");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid) || !SQL_IsCharacterLogged(userid) || !IsPlayerSpawned(userid))
        return SendErrorMessage(playerid, "Pemain tujuan tidak valid atau belum spawn.");

    if (userid == playerid)
        return SendErrorMessage(playerid, "Tidak bisa teleport ke diri sendiri.");

    if (AccountData[userid][pAdmin] >= 1)
        return SendErrorMessage(playerid, "Tidak diizinkan teleport langsung ke Admin tanpa izin.");

    if (PlayerData[userid][pJailTime] > 0 || PlayerData[userid][pPrisoned] || PlayerData[userid][pInjured] || PlayerData[userid][pCuffed] || PlayerData[userid][pStunned] || IsPlayerInEvent(userid))
        return SendErrorMessage(playerid, "Target sedang berada di jail, event, injured, atau ditahan aparat.");

    if (GetPlayerState(playerid) == PLAYER_STATE_SPECTATING) GLHero_EndSpec(playerid);

    new Float:tx, Float:ty, Float:tz;
    GetPlayerPos(userid, tx, ty, tz);
    SetPlayerPosEx(playerid, tx + 1.2, ty + 1.2, tz + 0.5);
    SetPlayerInterior(playerid, GetPlayerInterior(userid));
    SetPlayerVirtualWorld(playerid, GetPlayerVirtualWorld(userid));

    gHero_LastGoto[playerid] = GetTickCount();
    GLHero_Log(playerid, "HERO_GOTO", NormalName(userid), sprintf("VW:%d Int:%d", GetPlayerVirtualWorld(userid), GetPlayerInterior(userid)));
    SendAdminMessage(0x94A3B8FF, "[HERO LOG] %s teleport /herogoto ke %s (%d).", NormalName(playerid), NormalName(userid), userid);
    SendCustomMessage(userid, "THE HERO", "Limited Donator {39FF14}%s"WHITE" datang untuk membantu permasalahanmu.", NormalName(playerid));
    SendCustomMessage(playerid, "THE HERO", "Teleport ke posisi {39FF14}%s (%d)"WHITE" berhasil.", NormalName(userid), userid);
    return 1;
}

CMD:herofix(playerid, params[])
{
    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Khusus pemegang Limited THE HERO aktif.");
    if (!gHero_Duty[playerid])
        return SendErrorMessage(playerid, "Aktifkan /heroduty terlebih dahulu!");

    if (GetTickCount() - gHero_LastFix[playerid] < 180000)
        return SendErrorMessage(playerid, "Cooldown /herofix adalah 3 menit (180 detik) untuk mencegah abuse RP Mekanik.");

    if (PlayerData[playerid][pJailTime] > 0 || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pStunned] || IsPlayerInEvent(playerid))
        return SendErrorMessage(playerid, "Kamu tidak bisa memperbaiki kendaraan saat ini.");

    new vid = GLHero_FindNearestVehicle(playerid, 5.0);
    if (vid == INVALID_VEHICLE_ID || !IsValidVehicle(vid))
        return SendErrorMessage(playerid, "Tidak ada kendaraan dalam jarak 5 meter dari posisimu!");

    RepairVeh(vid);
    gHero_LastFix[playerid] = GetTickCount();
    GLHero_Log(playerid, "HERO_FIX", sprintf("Veh:%d", vid), "Repair nearest vehicle");
    SendAdminMessage(0x94A3B8FF, "[HERO LOG] %s memperbaiki kendaraan ID %d via /herofix.", NormalName(playerid), vid);
    SendCustomMessage(playerid, "THE HERO", "Kendaraan ID {39FF14}%d"WHITE" telah diperbaiki (Cooldown berikutnya: 3 menit).", vid);
    return 1;
}

CMD:herostuck(playerid, params[])
{
    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Khusus pemegang Limited THE HERO aktif.");
    if (!gHero_Duty[playerid])
        return SendErrorMessage(playerid, "Aktifkan /heroduty terlebih dahulu!");

    if (GetTickCount() - gHero_LastStuck[playerid] < 60000)
        return SendErrorMessage(playerid, "Cooldown /herostuck aktif (tunggu 60 detik).");

    new userid;
    if (sscanf(params, "u", userid))
        return SendSyntaxMessage(playerid, "/herostuck [playerid/nama]");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid) || !SQL_IsCharacterLogged(userid) || !IsPlayerSpawned(userid))
        return SendErrorMessage(playerid, "Pemain tidak valid atau belum spawn.");

    if (PlayerData[userid][pJailTime] > 0 || PlayerData[userid][pPrisoned] || PlayerData[userid][pCuffed] || PlayerData[userid][pStunned] || PlayerData[userid][pInjured])
        return SendErrorMessage(playerid, "Target sedang dalam status jail/injured/cuffed/tazed, tidak bisa /herostuck!");

    new Float:x, Float:y, Float:z;
    GetPlayerPos(userid, x, y, z);
    SetPlayerPosEx(userid, x, y, z + 1.5);
    TogglePlayerControllable(userid, 1);
    SetCameraBehindPlayer(userid);

    gHero_LastStuck[playerid] = GetTickCount();
    gHero_Helps[playerid]++;
    new q[160];
    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_hero_members` SET `helps_count` = '%d' WHERE `char_id` = '%d'", gHero_Helps[playerid], PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, q);

    GLHero_Log(playerid, "HERO_STUCK", NormalName(userid), sprintf("Helps:%d", gHero_Helps[playerid]));
    SendAdminMessage(0x94A3B8FF, "[HERO LOG] %s membantu /herostuck kepada %s (%d).", NormalName(playerid), NormalName(userid), userid);
    SendCustomMessage(userid, "THE HERO", "Kamu telah dibantu keluar dari posisi nyangkut oleh {39FF14}%s"WHITE".", NormalName(playerid));
    SendCustomMessage(playerid, "THE HERO", "Berhasil unstuck {39FF14}%s"WHITE" (+1 Skor Bantuan -> Total: %d).", NormalName(userid), gHero_Helps[playerid]);
    return 1;
}

CMD:heroasks(playerid, params[])
{
    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Khusus pemegang Limited THE HERO aktif.");

    new body[1024], text[128], cnt = 0;
    strcat(body, "ID\tPemain\tPertanyaan\n");
    for (new i = 0; i != MAX_ASK; i++) {
        if (AskData[i][askExists]) {
            strunpack(text, AskData[i][askQuestion]);
            strcat(body, sprintf("%d\t%s\t%.48s\n", AskData[i][askPlayer], ReturnName(AskData[i][askPlayer], 0), text));
            cnt++;
        }
    }
    if (cnt == 0)
        return SendErrorMessage(playerid, "Saat ini tidak ada pertanyaan /ask warga yang menunggu jawaban.");

    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, "Daftar /ask Warga (Jawab via /heroans)", body, "Tutup", "");
    return 1;
}

CMD:heroans(playerid, params[])
{
    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Khusus pemegang Limited THE HERO aktif.");

    new userid, text[128];
    if (sscanf(params, "us[128]", userid, text))
        return SendSyntaxMessage(playerid, "/heroans [playerid/nama] [jawaban]");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid))
        return SendErrorMessage(playerid, "Pemain tujuan tidak ditemukan.");

    if (!PlayerData[userid][pAsk])
        return SendErrorMessage(playerid, "Pemain tersebut sedang tidak memiliki pertanyaan /ask aktif.");

    SendClientMessageEx(userid, 0x39FF14FF, "[HERO HELP - %s]: {FFFFFF}%s", NormalName(playerid), text);
    GLHero_BroadcastHero(0x86EFACFF, sprintf("[HERO ANS] %s menjawab %s (%d): %s", NormalName(playerid), NormalName(userid), userid, text));

    PlayerData[userid][pAsk] = false;
    PlayerData[userid][pAskQ][0] = EOS;
    stop PlayerData[userid][pAskTime];
    Ask_Clear(userid);

    gHero_Helps[playerid]++;
    new q[160];
    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_hero_members` SET `helps_count` = '%d' WHERE `char_id` = '%d'", gHero_Helps[playerid], PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, q);

    GLHero_Log(playerid, "HERO_ANS", NormalName(userid), text);
    return 1;
}

CMD:hc(playerid, params[])
{
    if (!GLHero_CheckExpiry(playerid) && CheckAdmin(playerid, 1))
        return SendErrorMessage(playerid, "Channel ini khusus pemegang THE HERO dan Staff Admin.");

    if (isnull(params))
        return SendSyntaxMessage(playerid, "/hc [pesan]");

    new prefix[48];
    if (AccountData[playerid][pAdmin] >= 1) format(prefix, sizeof(prefix), "[STAFF %s]", ReturnAdminName(playerid));
    else format(prefix, sizeof(prefix), "[THE HERO %s]", NormalName(playerid));

    GLHero_BroadcastHero(0xFDE047FF, sprintf("%s: {FFFFFF}%s", prefix, params));
    return 1;
}

CMD:heroreport(playerid, params[])
{
    if (!GLHero_CheckExpiry(playerid))
        return SendErrorMessage(playerid, "Khusus pemegang Limited THE HERO aktif.");

    if (GetTickCount() - gHero_LastReport[playerid] < 30000)
        return SendErrorMessage(playerid, "Cooldown /heroreport adalah 30 detik.");

    new userid, reason[96];
    if (sscanf(params, "us[96]", userid, reason))
        return SendSyntaxMessage(playerid, "/heroreport [playerid/nama] [alasan eskalasi ke Admin]");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid))
        return SendErrorMessage(playerid, "Pemain target tidak ditemukan.");

    gHero_LastReport[playerid] = GetTickCount();
    GLHero_Log(playerid, "HERO_REPORT", NormalName(userid), reason);
    SendAdminMessage(0xEF4444FF, "[HERO ESCALATION] %s melaporkan %s (%d): {FFFFFF}%s", NormalName(playerid), NormalName(userid), userid, reason);
    SendCustomMessage(playerid, "THE HERO", "Laporan eskalasi terhadap {FDE047}%s"WHITE" telah dikirim ke seluruh Admin online.", NormalName(userid));
    return 1;
}

// ========================= ADMIN CONTROL COMMANDS =========================

CMD:herolist(playerid, params[])
{
    if (CheckAdmin(playerid, 5))
        return PermissionError(playerid);

    mysql_tquery(g_iHandle,
        "SELECT `char_name`, `status`, `helps_count`, `strikes`, `expires_at` FROM `kajur_hero_members` ORDER BY (`status` = 'ACTIVE') DESC, `id` DESC LIMIT 20",
        "GLHero_OnListLoaded", "d", playerid);
    return 1;
}

CMD:herostrike(playerid, params[])
{
    if (CheckAdmin(playerid, 7))
        return PermissionError(playerid);

    new userid, reason[96];
    if (sscanf(params, "us[96]", userid, reason))
        return SendSyntaxMessage(playerid, "/herostrike [playerid/nama] [alasan pelanggaran]");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid) || !SQL_IsCharacterLogged(userid))
        return SendErrorMessage(playerid, "Pemain target tidak ditemukan atau belum masuk karakter.");

    if (!GLHero_CheckExpiry(userid))
        return SendErrorMessage(playerid, "Pemain tersebut bukan pemegang status THE HERO aktif.");

    gHero_Strikes[userid]++;
    new q[256];
    if (gHero_Strikes[userid] >= GLHERO_MAX_STRIKES) {
        GLHero_EndSpec(userid);
        gHero_Active[userid] = false;
        gHero_Duty[userid] = false;

        mysql_format(g_iHandle, q, sizeof(q),
            "UPDATE `kajur_hero_members` SET `strikes` = '%d', `status` = 'REVOKED', `notes` = '%e' WHERE `char_id` = '%d'",
            gHero_Strikes[userid], reason, PlayerData[userid][pID]);
        mysql_tquery(g_iHandle, q);
        GLHero_RefreshSlotCount();

        GLHero_Log(userid, "AUTO_REVOKE_3STRIKE", ReturnAdminName(playerid), reason);
        SendCustomMessage(playerid, "THE HERO", "{EF4444}%s"WHITE" mencapai 3/3 Strike! Status THE HERO dicabut otomatis (%s).", NormalName(userid), reason);
        SendCustomMessage(userid, "THE HERO", "{EF4444}PERINGATAN 3/3: Status THE HERO kamu dicabut permanen oleh %s (%s)!", ReturnAdminName(playerid), reason);
    } else {
        mysql_format(g_iHandle, q, sizeof(q),
            "UPDATE `kajur_hero_members` SET `strikes` = '%d', `notes` = '%e' WHERE `char_id` = '%d'",
            gHero_Strikes[userid], reason, PlayerData[userid][pID]);
        mysql_tquery(g_iHandle, q);

        GLHero_Log(userid, "STRIKE_ADDED", ReturnAdminName(playerid), sprintf("%d/3: %s", gHero_Strikes[userid], reason));
        SendCustomMessage(playerid, "THE HERO", "Memberikan Strike %d/%d ke {FDE047}%s"WHITE" (%s).", gHero_Strikes[userid], GLHERO_MAX_STRIKES, NormalName(userid), reason);
        SendCustomMessage(userid, "THE HERO", "{EF4444}Kamu menerima Strike %d/%d dari Admin %s! Alasan: %s", gHero_Strikes[userid], GLHERO_MAX_STRIKES, ReturnAdminName(playerid), reason);
        ShowKajurToast(userid, TOAST_ERROR, "STRIKE THE HERO!", sprintf("Strike %d/%d: %s", gHero_Strikes[userid], GLHERO_MAX_STRIKES, reason), 6000);
    }
    return 1;
}

CMD:herorevoke(playerid, params[])
{
    if (CheckAdmin(playerid, 8))
        return PermissionError(playerid);

    new userid, reason[96];
    if (sscanf(params, "us[96]", userid, reason))
        return SendSyntaxMessage(playerid, "/herorevoke [playerid/nama] [alasan]");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid) || !SQL_IsCharacterLogged(userid))
        return SendErrorMessage(playerid, "Pemain target tidak ditemukan atau belum masuk karakter.");

    if (!gHero_Active[userid])
        return SendErrorMessage(playerid, "Pemain tersebut tidak sedang memegang status THE HERO aktif.");

    GLHero_EndSpec(userid);
    gHero_Active[userid] = false;
    gHero_Duty[userid] = false;

    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `kajur_hero_members` SET `status` = 'REVOKED', `notes` = '%e' WHERE `char_id` = '%d'",
        reason, PlayerData[userid][pID]);
    mysql_tquery(g_iHandle, q);
    GLHero_RefreshSlotCount();

    GLHero_Log(userid, "ADMIN_REVOKE", ReturnAdminName(playerid), reason);
    SendCustomMessage(playerid, "THE HERO", "Status THE HERO milik {FDE047}%s"WHITE" telah dicabut (%s). Kuota dibuka kembali.", NormalName(userid), reason);
    SendCustomMessage(userid, "THE HERO", "{EF4444}Status THE HERO kamu dicabut oleh Admin %s. Alasan: %s", ReturnAdminName(playerid), reason);
    return 1;
}

CMD:heropromote(playerid, params[])
{
    if (CheckAdmin(playerid, 8))
        return PermissionError(playerid);

    new userid, admLevel = 1;
    if (sscanf(params, "uD(1)", userid, admLevel))
        return SendSyntaxMessage(playerid, "/heropromote [playerid/nama] [opt:admin_level 1-3]");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid) || !SQL_IsCharacterLogged(userid))
        return SendErrorMessage(playerid, "Pemain target tidak ditemukan atau belum masuk karakter.");

    if (!GLHero_CheckExpiry(userid))
        return SendErrorMessage(playerid, "Pemain tersebut harus berstatus THE HERO aktif selama masa tenggang sebelum dipromosikan.");

    if (gHero_Strikes[userid] >= GLHERO_MAX_STRIKES)
        return SendErrorMessage(playerid, "Pemain ini sudah mencapai 3 Strike dan tidak layak dipromosikan.");

    admLevel = clamp(admLevel, 1, 3);
    GLHero_EndSpec(userid);
    gHero_Active[userid] = false;
    gHero_Duty[userid] = false;

    AccountData[userid][pAdmin] = admLevel;
    SQL_SaveAccounts(userid);

    new q[256];
    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `accounts` SET `Admin` = '%d' WHERE `ID` = '%d'", admLevel, AccountData[userid][pID]);
    mysql_tquery(g_iHandle, q);

    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `kajur_hero_members` SET `status` = 'PROMOTED', `notes` = 'Promoted to Admin Lv.%d by %e' WHERE `char_id` = '%d'",
        admLevel, ReturnAdminName(playerid), PlayerData[userid][pID]);
    mysql_tquery(g_iHandle, q);
    GLHero_RefreshSlotCount();

    GLHero_Log(userid, "PROMOTED_ADMIN", ReturnAdminName(playerid), sprintf("Admin Level %d (Helps: %d)", admLevel, gHero_Helps[userid]));
    SendClientMessageToAllEx(0x39FF14FF, "[THE HERO PROMOTION] {FFFFFF}Berkat kinerja baiknya, {FDE047}%s {FFFFFF}resmi diangkat menjadi {39FF14}Admin Level %d{FFFFFF}!", NormalName(userid), admLevel);
    ShowKajurToast(userid, TOAST_SUCCESS, "NAIK JADI ADMIN!", sprintf("Selamat! Kamu resmi dipromosikan ke Admin Level %d!", admLevel), 6500);
    return 1;
}

// ========================= Y_HOOKS LIFECYCLE =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_hero_members` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `char_id` INT NOT NULL UNIQUE,\
            `char_name` VARCHAR(32) NOT NULL DEFAULT '',\
            `account_id` INT NOT NULL DEFAULT 0,\
            `status` VARCHAR(16) NOT NULL DEFAULT 'ACTIVE',\
            `helps_count` INT NOT NULL DEFAULT 0,\
            `strikes` TINYINT NOT NULL DEFAULT 0,\
            `started_at` INT NOT NULL DEFAULT 0,\
            `expires_at` INT NOT NULL DEFAULT 0,\
            `granted_by` VARCHAR(64) NOT NULL DEFAULT 'Self',\
            `notes` VARCHAR(128) NOT NULL DEFAULT ''\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_hero_logs` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `char_id` INT NOT NULL DEFAULT 0,\
            `char_name` VARCHAR(32) NOT NULL DEFAULT '',\
            `action` VARCHAR(32) NOT NULL DEFAULT '',\
            `target_name` VARCHAR(32) NOT NULL DEFAULT '',\
            `detail` VARCHAR(128) NOT NULL DEFAULT '',\
            `created_at` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    mysql_tquery(g_iHandle, "UPDATE `kajur_hero_members` SET `status` = 'EXPIRED' WHERE `status` = 'ACTIVE' AND `expires_at` <= UNIX_TIMESTAMP()");
    GLHero_RefreshSlotCount();
    printf("[Green Line Module] Limited Special Donate 'The Hero' System loaded (Max %d slots, Probation %dd).", GLHERO_MAX_SLOTS, GLHERO_PROBATION_DAYS);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    GLHero_ResetPlayer(playerid);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (SQL_IsCharacterLogged(playerid) && PlayerData[playerid][pID] > 0 && !gHero_Loaded[playerid]) {
        new q[160];
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT `status`, `expires_at`, `helps_count`, `strikes` FROM `kajur_hero_members` WHERE `char_id` = '%d' LIMIT 1",
            PlayerData[playerid][pID]);
        mysql_tquery(g_iHandle, q, "GLHero_OnPlayerLoaded", "dd", playerid, g_MysqlRaceCheck[playerid]);
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    GLHero_ResetPlayer(playerid);
    return 1;
}
