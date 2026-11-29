/*==============================================================================
    Kajur Roleplay - Owner Developer Toolkit
    Developer: hotwill
    Module: modules/kajur/owner_toolkit.pwn

    Features:
      1. Owner Command Explorer & Live Search (/ownercmd, /allcmds, /cmdsearch)
         - Browse all 780+ server commands with pagination & category filters
         - Live keyword search across command name & syntax
         - Detailed view popup with category & exact syntax
      2. Complete Coordinate Utility (/getcord, /getcoord)
         - X, Y, Z, Angle, Interior, Virtual World, Zone/Location
         - Vehicle Model/Pos/Angle if inside vehicle
         - Ready-to-copy Pawn snippets + auto-save to scriptfiles/logs/saved_coords.txt
==============================================================================*/

#if defined _KAJUR_OWNER_TOOLKIT_INC
    #endinput
#endif
#define _KAJUR_OWNER_TOOLKIT_INC

#include "modules/kajur/cmd_registry.inc"

#define KAJUR_CMD_PER_PAGE  20
#define KAJUR_CAT_ALL       -1
#define KAJUR_CAT_SEARCH    -2

static const gKajurCatNames[][] = {
    "Admin & Owner",
    "Vehicle",
    "Property (House/Biz/Flat/Apart)",
    "Faction & Gate",
    "Job & Sidejob",
    "Player & RP",
    "Dynamic Creator",
    "Green Line Modern"
};

static gOwnerCmdCat[MAX_PLAYERS] = {KAJUR_CAT_ALL, ...};
static gOwnerCmdPage[MAX_PLAYERS] = {0, ...};
static gOwnerCmdQuery[MAX_PLAYERS][32];
static gOwnerCmdListed[MAX_PLAYERS][KAJUR_CMD_PER_PAGE];
static gOwnerCmdListedCount[MAX_PLAYERS];
static gOwnerCmdHasPrev[MAX_PLAYERS];
static gOwnerCmdHasNext[MAX_PLAYERS];

static bool:OwnerCmd_Match(idx, cat, const query[])
{
    if (cat == KAJUR_CAT_ALL)
        return true;

    if (cat == KAJUR_CAT_SEARCH) {
        if (strfind(gKajurCmdList[idx][eCmdName], query, true) != -1)
            return true;
        if (strfind(gKajurCmdList[idx][eCmdSyntax], query, true) != -1)
            return true;
        return false;
    }

    return (gKajurCmdList[idx][eCmdCat] == cat);
}

static OwnerCmd_ShowMainMenu(playerid)
{
    new counts[8], total = sizeof(gKajurCmdList);
    for (new i = 0; i < total; i++) {
        new c = gKajurCmdList[i][eCmdCat];
        if (c >= 0 && c < 8) counts[c]++;
    }

    new body[1024];
    format(body, sizeof(body),
        "Menu / Kategori\tJumlah\n\
        "YELLOW">> Cari Command (Search Kata Kunci)\t"WHITE"Search\n\
        "CYAN"Semua Command Server\t"WHITE"%d CMD\n\
        "RED"Admin & Owner\t"WHITE"%d CMD\n\
        "LIGHTBLUE"Vehicle & Kendaraan\t"WHITE"%d CMD\n\
        "GREEN"Property (House/Biz/Flat/Apart)\t"WHITE"%d CMD\n\
        "YELLOW"Faction & Gate\t"WHITE"%d CMD\n\
        "WHITE"Job & Sidejob\t"WHITE"%d CMD\n\
        "WHITE"Player & Roleplay\t"WHITE"%d CMD\n\
        "LIGHTBLUE"Dynamic Creator\t"WHITE"%d CMD\n\
        "GREEN"Green Line Modern (Fitur Baru)\t"WHITE"%d CMD",
        total,
        counts[0], counts[1], counts[2], counts[3],
        counts[4], counts[5], counts[6], counts[7]
    );

    Dialog_Show(playerid, KajurOwnerMenu, DIALOG_STYLE_TABLIST_HEADERS, "Green Line Owner Command Explorer", body, "Pilih", "Tutup");
    return 1;
}

static OwnerCmd_ShowList(playerid, cat, page, const query[] = "")
{
    gOwnerCmdCat[playerid] = cat;
    gOwnerCmdPage[playerid] = page;
    format(gOwnerCmdQuery[playerid], 32, "%s", query);

    new totalMatch = 0;
    for (new i = 0; i < sizeof(gKajurCmdList); i++) {
        if (OwnerCmd_Match(i, cat, query)) {
            totalMatch++;
        }
    }

    if (totalMatch == 0) {
        SendErrorMessage(playerid, "Tidak ditemukan command untuk kata kunci \"%s\".", query);
        OwnerCmd_ShowMainMenu(playerid);
        return 1;
    }

    new totalPages = (totalMatch + KAJUR_CMD_PER_PAGE - 1) / KAJUR_CMD_PER_PAGE;
    if (page < 0) page = 0;
    if (page >= totalPages) page = totalPages - 1;
    gOwnerCmdPage[playerid] = page;

    new startIdx = page * KAJUR_CMD_PER_PAGE;
    new endIdx = startIdx + KAJUR_CMD_PER_PAGE;
    new matchIdx = 0;
    gOwnerCmdListedCount[playerid] = 0;

    static body[2600];
    body[0] = EOS;
    strcat(body, "Command\tKategori\tSyntax\n");

    for (new i = 0; i < sizeof(gKajurCmdList); i++) {
        if (!OwnerCmd_Match(i, cat, query))
            continue;

        if (matchIdx >= startIdx && matchIdx < endIdx) {
            new c = gKajurCmdList[i][eCmdCat];
            new catShort[18];
            if (c >= 0 && c < sizeof(gKajurCatNames)) {
                strmid(catShort, gKajurCatNames[c], 0, 16);
            } else {
                format(catShort, sizeof(catShort), "Other");
            }
            strcat(body, sprintf("/%s\t%s\t%s\n", gKajurCmdList[i][eCmdName], catShort, gKajurCmdList[i][eCmdSyntax]));
            gOwnerCmdListed[playerid][gOwnerCmdListedCount[playerid]++] = i;
        }
        matchIdx++;
        if (matchIdx >= endIdx) break;
    }

    gOwnerCmdHasPrev[playerid] = (page > 0) ? 1 : 0;
    gOwnerCmdHasNext[playerid] = (page < totalPages - 1) ? 1 : 0;

    if (gOwnerCmdHasNext[playerid])
        strcat(body, YELLOW">> Halaman Berikutnya\t-\tNext Page\n");
    if (gOwnerCmdHasPrev[playerid])
        strcat(body, YELLOW"<< Halaman Sebelumnya\t-\tPrev Page\n");
    strcat(body, LIGHTBLUE"[Cari Lagi / Search]\t-\tFilter Kata Kunci\n");

    new title[72];
    if (cat == KAJUR_CAT_SEARCH)
        format(title, sizeof(title), "Search: \"%s\" (%d/%d - %d hasil)", query, page + 1, totalPages, totalMatch);
    else if (cat == KAJUR_CAT_ALL)
        format(title, sizeof(title), "Semua Command (%d/%d - %d total)", page + 1, totalPages, totalMatch);
    else
        format(title, sizeof(title), "%s (%d/%d - %d CMD)", gKajurCatNames[cat], page + 1, totalPages, totalMatch);

    Dialog_Show(playerid, KajurOwnerList, DIALOG_STYLE_TABLIST_HEADERS, title, body, "Detail", "Kembali");
    return 1;
}

Dialog:KajurOwnerMenu(playerid, response, listitem, inputtext[])
{
    if (!response)
        return 1;

    switch (listitem) {
        case 0: Dialog_Show(playerid, KajurOwnerSearch, DIALOG_STYLE_INPUT, "Search Command", WHITE"Masukkan kata kunci nama command atau fungsi:\n"GREY"Contoh: gate, house, veh, ban, asuransi, inv, kurir, vip", "Cari", "Kembali");
        case 1: OwnerCmd_ShowList(playerid, KAJUR_CAT_ALL, 0);
        default: OwnerCmd_ShowList(playerid, listitem - 2, 0);
    }
    return 1;
}

Dialog:KajurOwnerSearch(playerid, response, listitem, inputtext[])
{
    if (!response)
        return OwnerCmd_ShowMainMenu(playerid);

    if (isnull(inputtext) || strlen(inputtext) < 2) {
        SendErrorMessage(playerid, "Masukkan minimal 2 karakter untuk pencarian.");
        return Dialog_Show(playerid, KajurOwnerSearch, DIALOG_STYLE_INPUT, "Search Command", WHITE"Masukkan kata kunci nama command atau fungsi:\n"GREY"Contoh: gate, house, veh, ban, asuransi, inv, kurir, vip", "Cari", "Kembali");
    }

    OwnerCmd_ShowList(playerid, KAJUR_CAT_SEARCH, 0, inputtext);
    return 1;
}

Dialog:KajurOwnerList(playerid, response, listitem, inputtext[])
{
    if (!response)
        return OwnerCmd_ShowMainMenu(playerid);

    new cnt = gOwnerCmdListedCount[playerid];
    if (listitem < cnt) {
        new idx = gOwnerCmdListed[playerid][listitem];
        new c = gKajurCmdList[idx][eCmdCat];
        new info[384];
        format(info, sizeof(info),
            ""YELLOW"Command:\t"WHITE"/%s\n\
            "YELLOW"Kategori:\t"WHITE"%s\n\
            "YELLOW"Syntax:\t"CYAN"%s\n\n\
            "GREY"Tip: Ketik langsung /%s di chat untuk menjalankannya.",
            gKajurCmdList[idx][eCmdName],
            (c >= 0 && c < sizeof(gKajurCatNames)) ? gKajurCatNames[c] : "Lainnya",
            gKajurCmdList[idx][eCmdSyntax],
            gKajurCmdList[idx][eCmdName]
        );
        Dialog_Show(playerid, KajurOwnerDetail, DIALOG_STYLE_MSGBOX, "Detail Command", info, "Kembali", "Tutup");
        return 1;
    }

    new offset = listitem - cnt;
    if (gOwnerCmdHasNext[playerid]) {
        if (offset == 0) return OwnerCmd_ShowList(playerid, gOwnerCmdCat[playerid], gOwnerCmdPage[playerid] + 1, gOwnerCmdQuery[playerid]);
        offset--;
    }
    if (gOwnerCmdHasPrev[playerid]) {
        if (offset == 0) return OwnerCmd_ShowList(playerid, gOwnerCmdCat[playerid], gOwnerCmdPage[playerid] - 1, gOwnerCmdQuery[playerid]);
        offset--;
    }
    // Search again option
    Dialog_Show(playerid, KajurOwnerSearch, DIALOG_STYLE_INPUT, "Search Command", WHITE"Masukkan kata kunci nama command atau fungsi:", "Cari", "Kembali");
    return 1;
}

Dialog:KajurOwnerDetail(playerid, response, listitem, inputtext[])
{
    if (response) {
        OwnerCmd_ShowList(playerid, gOwnerCmdCat[playerid], gOwnerCmdPage[playerid], gOwnerCmdQuery[playerid]);
    }
    return 1;
}

CMD:ownercmd(playerid, params[])
{
    if (CheckAdmin(playerid, 9))
        return PermissionError(playerid);

    if (!isnull(params)) {
        OwnerCmd_ShowList(playerid, KAJUR_CAT_SEARCH, 0, params);
        return 1;
    }
    OwnerCmd_ShowMainMenu(playerid);
    return 1;
}

CMD:allcmds(playerid, params[])
    return cmd_ownercmd(playerid, params);

CMD:cmdsearch(playerid, params[])
{
    if (CheckAdmin(playerid, 9))
        return PermissionError(playerid);

    if (isnull(params)) {
        return Dialog_Show(playerid, KajurOwnerSearch, DIALOG_STYLE_INPUT, "Search Command", WHITE"Masukkan kata kunci nama command atau fungsi:\n"GREY"Contoh: gate, house, veh, ban, asuransi, inv, kurir, vip", "Cari", "Tutup");
    }
    OwnerCmd_ShowList(playerid, KAJUR_CAT_SEARCH, 0, params);
    return 1;
}

// ============================= /GETCORD =============================

CMD:getcord(playerid, params[])
{
    if (CheckAdmin(playerid, 1))
        return PermissionError(playerid);

    new Float:x, Float:y, Float:z, Float:a;
    new interior = GetPlayerInterior(playerid);
    new vw = GetPlayerVirtualWorld(playerid);
    new label[48];
    if (isnull(params)) format(label, sizeof(label), "NoLabel");
    else format(label, sizeof(label), "%s", params);

    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);

    new zone[32];
    format(zone, sizeof(zone), "%s", GetLocation(x, y, z));

    new inVeh = IsPlayerInAnyVehicle(playerid);
    new Float:vx, Float:vy, Float:vz, Float:va, vmodel = 0, vname[32];
    if (inVeh) {
        new vid = GetPlayerVehicleID(playerid);
        GetVehiclePos(vid, vx, vy, vz);
        GetVehicleZAngle(vid, va);
        vmodel = GetVehicleModel(vid);
        format(vname, sizeof(vname), "%s", GetVehicleNameByModel(vmodel));
    }

    // Print crisp lines to chat
    SendClientMessageEx(playerid, X11_LIGHTBLUE, "================ [ /GETCORD - %s ] ================", label);
    SendClientMessageEx(playerid, COLOR_WHITE, "Pos: "YELLOW"%.4f, %.4f, %.4f "WHITE"| Angle: "YELLOW"%.4f", x, y, z, a);
    SendClientMessageEx(playerid, COLOR_WHITE, "Interior: "CYAN"%d "WHITE"| Virtual World: "CYAN"%d "WHITE"| Zona: "GREEN"%s", interior, vw, zone);
    if (inVeh) {
        SendClientMessageEx(playerid, COLOR_WHITE, "Vehicle (%s | Model %d): "YELLOW"%.4f, %.4f, %.4f, %.4f", vname, vmodel, vx, vy, vz, va);
    }
    SendClientMessageEx(playerid, X11_GREY_80, "Tersimpan otomatis di: scriptfiles/logs/saved_coords.txt");

    // Auto-log to file for instant copy-paste during development!
    if (inVeh) {
        Log_Write("logs/saved_coords.txt", "[%s] [%s] [VEH:%s(%d)] Pos: %.4f, %.4f, %.4f, %.4f | Int: %d | VW: %d | Zone: %s",
            ReturnDate(), label, vname, vmodel, vx, vy, vz, va, interior, vw, zone);
    } else {
        Log_Write("logs/saved_coords.txt", "[%s] [%s] [ONFOOT] Pos: %.4f, %.4f, %.4f, %.4f | Int: %d | VW: %d | Zone: %s",
            ReturnDate(), label, x, y, z, a, interior, vw, zone);
    }

    // Show clean dialog box for quick reading
    new dlg[512];
    if (inVeh) {
        format(dlg, sizeof(dlg),
            ""YELLOW"Label:\t"WHITE"%s\n\
            "YELLOW"Zona:\t"GREEN"%s\n\
            "YELLOW"Player X, Y, Z:\t"WHITE"%.4f, %.4f, %.4f\n\
            "YELLOW"Player Angle:\t"WHITE"%.4f\n\
            "YELLOW"Interior / VW:\t"CYAN"%d / %d\n\n\
            "LIGHTBLUE"Vehicle:\t"WHITE"%s (Model %d)\n\
            "LIGHTBLUE"Veh X, Y, Z, A:\t"WHITE"%.4f, %.4f, %.4f, %.4f\n\n\
            "GREY"Otomatis disimpan ke: scriptfiles/logs/saved_coords.txt",
            label, zone, x, y, z, a, interior, vw, vname, vmodel, vx, vy, vz, va);
    } else {
        format(dlg, sizeof(dlg),
            ""YELLOW"Label:\t"WHITE"%s\n\
            "YELLOW"Zona:\t"GREEN"%s\n\
            "YELLOW"X, Y, Z:\t"WHITE"%.4f, %.4f, %.4f\n\
            "YELLOW"Facing Angle:\t"WHITE"%.4f\n\
            "YELLOW"Interior / VW:\t"CYAN"%d / %d\n\n\
            "LIGHTBLUE"Pawn Snippet:\n"WHITE"SetPlayerPos(playerid, %.4f, %.4f, %.4f);\n\n\
            "GREY"Otomatis disimpan ke: scriptfiles/logs/saved_coords.txt",
            label, zone, x, y, z, a, interior, vw, x, y, z);
    }
    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "Green Line Dev - /getcord", dlg, "Tutup", "");
    ShowKajurToast(playerid, TOAST_SUCCESS, "KOORDINAT DISIMPAN", sprintf("Saved [%s] ke saved_coords.txt", label), 3500);
    return 1;
}

CMD:getcoord(playerid, params[])
    return cmd_getcord(playerid, params);
