/*==============================================================================
    Kajur Roleplay - 3-Tier Gang Hierarchy & Curated Weapon Class 1-3 System
    Developer: hotwill
    Module: modules/kajur/gang_weapons.pwn

    Gang Tiers (persisted to MySQL `kajur_gang_tier`):
      - Tier 1: FAMILY      -> Akses Senjata Class 1 (Knife, Colt 45, Silenced 9mm)
      - Tier 2: UNOFFICIAL  -> Akses Class 1 + Class 2 (Desert Eagle, Shotgun, Micro Uzi, Tec-9)
      - Tier 3: OFFICIAL    -> Akses Class 1 + 2 + 3 (MP5, AK-47, Country Rifle)
      * SAPD On-Duty & Admin On-Duty bebas dari batas Class Geng

    Commands:
      - /ganginfo            : Info tier geng kamu & senjata yang terbuka
      - /ganglist            : Daftar semua geng kota beserta tier-nya
      - /weaponclass         : Katalog resmi senjata Class 1 / 2 / 3 kota
      - /listsenjata         : Alias /weaponclass
      - /setgangtier [id][1-3] : (Admin Lv 7+) Ubah tier geng (Family/Unoff/Official)
==============================================================================*/

#if defined _KAJUR_GANGWEP_INC
    #endinput
#endif
#define _KAJUR_GANGWEP_INC

#define GANG_TIER_FAMILY        1
#define GANG_TIER_UNOFFICIAL    2
#define GANG_TIER_OFFICIAL      3

static gGangWepWarnCD[MAX_PLAYERS] = {0, ...};
static gGangWepTimer = -1;

stock KajurGang_TierName(tier)
{
    new out[24];
    switch (tier) {
        case GANG_TIER_OFFICIAL:    format(out, sizeof(out), "Official");
        case GANG_TIER_UNOFFICIAL:  format(out, sizeof(out), "Unofficial");
        default:                    format(out, sizeof(out), "Family");
    }
    return out;
}

stock KajurGang_TierColor(tier)
{
    new out[16];
    switch (tier) {
        case GANG_TIER_OFFICIAL:    format(out, sizeof(out), RED);
        case GANG_TIER_UNOFFICIAL:  format(out, sizeof(out), YELLOW);
        default:                    format(out, sizeof(out), LIGHTBLUE);
    }
    return out;
}

static KajurGang_LoadTiers()
{
    for (new i = 0; i < MAX_FACTIONS; i++) {
        g_KajurGangTier[i] = GANG_TIER_FAMILY;
    }
    mysql_tquery(g_iHandle, "SELECT `faction_id`, `tier` FROM `kajur_gang_tier`", "KajurGang_OnLoadTiers");
    return 1;
}

forward KajurGang_OnLoadTiers();
public KajurGang_OnLoadTiers()
{
    new rows = cache_num_rows();
    for (new r = 0; r < rows; r++) {
        new fid, tier;
        cache_get_value_int(r, "faction_id", fid);
        cache_get_value_int(r, "tier", tier);
        // Match SQL factionID -> FactionData slot
        for (new i = 0; i < MAX_FACTIONS; i++) {
            if (FactionData[i][factionExists] && FactionData[i][factionID] == fid) {
                if (tier < 1 || tier > 3) tier = 1;
                g_KajurGangTier[i] = tier;
                break;
            }
        }
    }
    printf("*** [GL:RP Database: Loaded] gang tiers loaded (%d rows).", rows);
    return 1;
}

static KajurGang_SaveTier(factionIdx)
{
    if (factionIdx < 0 || factionIdx >= MAX_FACTIONS || !FactionData[factionIdx][factionExists])
        return 0;

    new query[160];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `kajur_gang_tier` (`faction_id`, `tier`) VALUES ('%d', '%d') ON DUPLICATE KEY UPDATE `tier` = '%d'",
        FactionData[factionIdx][factionID], g_KajurGangTier[factionIdx], g_KajurGangTier[factionIdx]);
    mysql_tquery(g_iHandle, query);
    return 1;
}

// Periodic active weapon enforcement (blocks scrolling/drawing restricted weapons!)
forward KajurWeapon_EnforceTick();
public KajurWeapon_EnforceTick()
{
    new now = gettime();
    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !SQL_IsCharacterLogged(i) || !IsPlayerSpawned(i))
            continue;

        // Also auto-reset Vest flag if player's armor dropped to 0
        new Float:arm;
        GetPlayerArmour(i, arm);
        if (g_KajurVestWorn[i] && arm <= 0.5) {
            g_KajurVestWorn[i] = false;
        }

        new wep = GetPlayerWeapon(i);
        if (wep > 0 && !KajurWeapon_CanUse(i, wep)) {
            SetPlayerArmedWeapon(i, 0);
            if (now - gGangWepWarnCD[i] >= 3) {
                gGangWepWarnCD[i] = now;
                new cls = KajurWeapon_GetClass(wep);
                if (cls == 99) {
                    ShowKajurToast(i, TOAST_ERROR, "SENJATA TERLARANG", sprintf("%s khusus dinas SAPD / tidak tersedia di kota!", ReturnWeaponName(wep)), 3500);
                } else {
                    new reqTier[20];
                    if (cls == 1) format(reqTier, sizeof(reqTier), "Family / Lisensi");
                    else if (cls == 2) format(reqTier, sizeof(reqTier), "Unofficial");
                    else format(reqTier, sizeof(reqTier), "Official");
                    ShowKajurToast(i, TOAST_ERROR, sprintf("BUTUH CLASS %d", cls), sprintf("%s butuh tier %s!", ReturnWeaponName(wep), reqTier), 3500);
                }
            }
        }
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_gang_tier` (\
            `faction_id` INT(11) NOT NULL,\
            `tier` TINYINT(4) NOT NULL DEFAULT 1,\
            PRIMARY KEY (`faction_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;"
    );

    SetTimer("KajurGang_DelayLoad", 2500, false);

    if (gGangWepTimer != -1) KillTimer(gGangWepTimer);
    gGangWepTimer = SetTimer("KajurWeapon_EnforceTick", 500, true);

    print("[Green Line Module] 3-Tier Gang Hierarchy & Weapon Class 1-3 loaded.");
    return 1;
}

forward KajurGang_DelayLoad();
public KajurGang_DelayLoad()
{
    KajurGang_LoadTiers();
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gGangWepWarnCD[playerid] = 0;
    g_KajurVestWorn[playerid] = false;
    return 1;
}

hook OnPlayerWeaponShot(playerid, weaponid, hittype, hitid, Float:fX, Float:fY, Float:fZ)
{
    if (weaponid > 0 && !KajurWeapon_CanUse(playerid, weaponid)) {
        SetPlayerArmedWeapon(playerid, 0);
        return 0; // Block bullet sync if weapon class is restricted!
    }
    return 1;
}

// ========================= COMMANDS =========================

CMD:weaponclass(playerid, params[])
{
    new maxCls = KajurWeapon_GetMaxClass(playerid);
    new aksesStr[48];
    if (maxCls >= 99) format(aksesStr, sizeof(aksesStr), GREEN"Bebas (SAPD / Admin Duty)");
    else if (maxCls == 3) format(aksesStr, sizeof(aksesStr), RED"Class 1, 2 & 3 (Official)");
    else if (maxCls == 2) format(aksesStr, sizeof(aksesStr), YELLOW"Class 1 & 2 (Unofficial)");
    else if (maxCls == 1) format(aksesStr, sizeof(aksesStr), LIGHTBLUE"Class 1 (Family / Lisensi)");
    else format(aksesStr, sizeof(aksesStr), WHITE"Melee Dasar (Sipil)");

    new body[1024];
    format(body, sizeof(body),
        ""YELLOW"Akses Senjata Kamu:\t%s\n\n\
        "LIGHTBLUE"=== CLASS 1 (Tier: FAMILY / Pistol Rendah) ===\n\
        "WHITE"- Knife (Melee)           | 100 Materials\n\
        - Colt 45 / 9mm Pistol    | 350 Materials\n\
        - Silenced 9mm Pistol     | 500 Materials\n\n\
        "YELLOW"=== CLASS 2 (Tier: UNOFFICIAL / Street Heavy & SMG) ===\n\
        "WHITE"- Desert Eagle            | 750 Materials\n\
        - Pump Shotgun            | 1,100 Materials\n\
        - Micro Uzi               | 1,350 Materials\n\
        - Tec-9                   | 1,500 Materials\n\n\
        "RED"=== CLASS 3 (Tier: OFFICIAL / Assault & Rifle) ===\n\
        "WHITE"- MP5 Tactical            | 2,200 Materials\n\
        - Country Rifle           | 2,500 Materials\n\
        - AK-47 Assault           | 3,200 Materials\n\n\
        "GREY"Catatan: Senjata lain (M4, Sniper, dll) khusus SAPD On-Duty dan tidak beredar di kota.",
        aksesStr
    );
    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "Green Line Roleplay - Katalog Senjata Class 1-3", body, "Tutup", "");
    return 1;
}

CMD:listsenjata(playerid, params[])
    return cmd_weaponclass(playerid, params);

CMD:ganginfo(playerid, params[])
{
    new fid = PlayerData[playerid][pFaction];
    if (fid == -1 || FactionData[fid][factionType] != FACTION_GANG)
        return SendErrorMessage(playerid, "Kamu bukan anggota geng/family! Ketik /weaponclass untuk melihat daftar class senjata.");

    new tier = KajurGang_GetPlayerTier(playerid);
    new wepList[160];
    switch (tier) {
        case GANG_TIER_OFFICIAL:   format(wepList, sizeof(wepList), "Class 1, 2 & 3 (9mm, Silenced, DE, Shotgun, Uzi, Tec-9, MP5, Rifle, AK-47)");
        case GANG_TIER_UNOFFICIAL: format(wepList, sizeof(wepList), "Class 1 & 2 (9mm, Silenced, Desert Eagle, Pump Shotgun, Micro Uzi, Tec-9)");
        default:                   format(wepList, sizeof(wepList), "Class 1 saja (Knife, Colt 45 / 9mm, Silenced 9mm)");
    }

    new body[512];
    format(body, sizeof(body),
        ""YELLOW"Nama Geng/Family:\t"WHITE"%s (Faction ID: %d)\n\
        "YELLOW"Tier Badside:\t\t%s%s (Tier %d/3)\n\
        "YELLOW"Pangkat Kamu:\t\t"WHITE"%s\n\n\
        "CYAN"Akses Senjata Terbuka:\n"WHITE"%s\n\n\
        "GREY"Ketik /weaponclass untuk katalog lengkap senjata kota.",
        FactionData[fid][factionName], fid,
        KajurGang_TierColor(tier), KajurGang_TierName(tier), tier,
        Faction_GetRank(playerid),
        wepList
    );
    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "Green Line Roleplay - Info Geng", body, "Tutup", "");
    return 1;
}

CMD:ganglist(playerid, params[])
{
    new body[1024], count = 0;
    strcat(body, "ID\tNama Geng/Family\tTier\tMax Class\n");

    for (new i = 0; i < MAX_FACTIONS; i++) {
        if (FactionData[i][factionExists] && FactionData[i][factionType] == FACTION_GANG) {
            new t = g_KajurGangTier[i];
            if (t < 1 || t > 3) t = 1;
            strcat(body, sprintf("%d\t%s\t%s%s\tClass %d\n", i, FactionData[i][factionName], KajurGang_TierColor(t), KajurGang_TierName(t), t));
            count++;
        }
    }

    if (!count)
        return SendServerMessage(playerid, "Belum ada geng/family yang terdaftar di kota.");

    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, "Daftar Hierarki Geng Kota", body, "Tutup", "");
    return 1;
}

CMD:setgangtier(playerid, params[])
{
    if (CheckAdmin(playerid, 7))
        return PermissionError(playerid);

    new fid, tier;
    if (sscanf(params, "dd", fid, tier))
        return SendSyntaxMessage(playerid, "/setgangtier [factionid] [1=Family, 2=Unofficial, 3=Official] (cek ID via /ganglist)");

    if (fid < 0 || fid >= MAX_FACTIONS || !FactionData[fid][factionExists])
        return SendErrorMessage(playerid, "Faction ID %d tidak ditemukan.", fid);

    if (FactionData[fid][factionType] != FACTION_GANG)
        return SendErrorMessage(playerid, "Faction %s bukan bertipe Gang/Family!", FactionData[fid][factionName]);

    if (tier < 1 || tier > 3)
        return SendErrorMessage(playerid, "Tier harus antara 1 (Family), 2 (Unofficial), atau 3 (Official).");

    g_KajurGangTier[fid] = tier;
    KajurGang_SaveTier(fid);

    SendServerMessage(playerid, "Tier geng "YELLOW"%s (ID %d) "WHITE"berhasil diubah menjadi %s%s "WHITE"(Akses s/d Class %d).", FactionData[fid][factionName], fid, KajurGang_TierColor(tier), KajurGang_TierName(tier), tier);

    foreach (new i : Player) {
        if (IsPlayerConnected(i) && PlayerData[i][pFaction] == fid) {
            SendCustomMessage(i, "GANG TIER", "Status geng kamu sekarang adalah %s%s "WHITE"(Akses Senjata hingga Class %d)!", KajurGang_TierColor(tier), KajurGang_TierName(tier), tier);
            ShowKajurToast(i, TOAST_SUCCESS, "TIER GENG UPDATE", sprintf("Geng kamu sekarang berstatus %s (Class %d)!", KajurGang_TierName(tier), tier), 5000);
        }
    }
    return 1;
}
