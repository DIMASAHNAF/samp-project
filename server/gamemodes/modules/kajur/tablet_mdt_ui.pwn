/*==============================================================================
    Kajur Roleplay - Multi-Faction MDT/MDC Suite (LSPD, SAFD/Medis, GOV, SANews)
    Developer: hotwill
    Module: modules/kajur/tablet_mdt_ui.pwn

    Runs seamlessly inside the shared KajurTab OS Widescreen Chassis!
      - SAPD / LSPD MDT: Live 911 Dispatch + GPS, Citizen Lookup (Online & Offline
        + 3D Skin), Vehicle/Plate Lookup (3D Painted Car + Auto Nearby Scan),
        Active Warrants/BOLO, Incident/Arrest Reports, Digital Tilang (Cash/Bank)
      - SAFD / Medis MDT: Live EMS 911 + Injured Radar + GPS, Patient Bodypart
        Scanner, Medical Records + 7-Day Health Certificate, EMS Billing (Cash/Bank)
      - Government MDT: City & Faction Treasury Dashboard, 9-License Issuance &
        Revocation + Admin Billing, Business Tax & Seal Ops, Official Broadcasts
      - SANews MDT: Live Breaking News / VIP Ad Broadcast & Media Billing (Cash/Bank)
    All faction billings settle 100% directly into FactionData[fid][factionMoney]!
==============================================================================*/

#if defined _KAJUR_TABLET_MDT_INC
    #endinput
#endif
#define _KAJUR_TABLET_MDT_INC

// Per-player MDT working lookup state
static gMDT_TargetName[MAX_PLAYERS][MAX_PLAYER_NAME];
static gMDT_TargetCharID[MAX_PLAYERS] = {0, ...};
static gMDT_TargetPID[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gMDT_TargetSkin[MAX_PLAYERS] = {299, ...};
static gMDT_TargetPhone[MAX_PLAYERS] = {0, ...};
static gMDT_TargetWarrants[MAX_PLAYERS] = {0, ...};
static gMDT_TargetUnpaid[MAX_PLAYERS] = {0, ...};
static bool:gMDT_TargetOnline[MAX_PLAYERS] = {false, ...};

static gMDT_PlateQuery[MAX_PLAYERS][24];
static gMDT_NearCache[MAX_PLAYERS][10];
static gMDT_NearCnt[MAX_PLAYERS] = {0, ...};
static gMDT_BillTargetPID[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gMDT_BillSrcType[MAX_PLAYERS] = {0, ...};
static gMDT_BillPresetIdx[MAX_PLAYERS] = {0, ...};

// ========================= HELPER FUNCTIONS =========================

static KMDT_ScanNearby(playerid, Float:radius = 8.5)
{
    gMDT_NearCnt[playerid] = 0;
    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);
    new pint = GetPlayerInterior(playerid), pvw = GetPlayerVirtualWorld(playerid);

    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !PlayerData[i][pLogged]) continue;
        if (i == playerid && AccountData[playerid][pAdmin] < 5) continue;
        if (GetPlayerInterior(i) != pint || GetPlayerVirtualWorld(i) != pvw) continue;
        if (IsPlayerInRangeOfPoint(i, radius, x, y, z)) {
            if (gMDT_NearCnt[playerid] < 10) gMDT_NearCache[playerid][gMDT_NearCnt[playerid]++] = i;
        }
    }
    return gMDT_NearCnt[playerid];
}

static KMDT_GetFactionVault(playerid, &facSqlOut, facNameOut[], fnLen)
{
    new fid = PlayerData[playerid][pFaction];
    if (fid >= 0 && fid < MAX_FACTIONS && FactionData[fid][factionExists]) {
        facSqlOut = FactionData[fid][factionID];
        format(facNameOut, fnLen, "%s", FactionData[fid][factionName]);
        return FactionData[fid][factionMoney];
    }
    // Admin testing fallback: match first faction of active MDT mode
    new wantType = FACTION_POLICE;
    if (gKTab_Mode[playerid] == KTAB_MODE_MEDIC) wantType = FACTION_MEDIC;
    else if (gKTab_Mode[playerid] == KTAB_MODE_GOV) wantType = FACTION_GOV;
    else if (gKTab_Mode[playerid] == KTAB_MODE_NEWS) wantType = FACTION_NEWS;

    for (new i = 0; i < MAX_FACTIONS; i++) {
        if (FactionData[i][factionExists] && FactionData[i][factionType] == wantType) {
            facSqlOut = FactionData[i][factionID];
            format(facNameOut, fnLen, "%s", FactionData[i][factionName]);
            return FactionData[i][factionMoney];
        }
    }
    facSqlOut = 0;
    format(facNameOut, fnLen, "Green Line Agency");
    return 0;
}

static KMDT_LoadCitizen(playerid, const queryStr[])
{
    new targetid = INVALID_PLAYER_ID;
    if (IsNumeric(queryStr)) {
        new pid = strval(queryStr);
        if (IsPlayerConnected(pid) && PlayerData[pid][pLogged]) targetid = pid;
    } else {
        foreach (new i : Player) {
            if (IsPlayerConnected(i) && PlayerData[i][pLogged] && strfind(ReturnName(i, 0), queryStr, true) != -1) {
                targetid = i;
                break;
            }
        }
    }

    if (targetid != INVALID_PLAYER_ID) {
        gMDT_TargetOnline[playerid] = true;
        gMDT_TargetPID[playerid] = targetid;
        gMDT_TargetCharID[playerid] = PlayerData[targetid][pID];
        format(gMDT_TargetName[playerid], MAX_PLAYER_NAME, "%s", ReturnName(targetid, 0));
        gMDT_TargetSkin[playerid] = GetPlayerSkin(targetid);
        gMDT_TargetPhone[playerid] = PlayerData[targetid][pPhone];
        gMDT_TargetWarrants[playerid] = PlayerData[targetid][pWarrants];
        gMDT_TargetUnpaid[playerid] = KajurBill_SyncCount(targetid);
        return 1;
    }

    // Offline MySQL Lookup!
    new q[224];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `ID`, `Character`, `Skin`, `Phone`, `Warrants` FROM `characters` WHERE `Character` LIKE '%%%e%%' LIMIT 1",
        queryStr
    );
    new Cache:res = mysql_query(g_iHandle, q);
    if (cache_num_rows() < 1) {
        cache_delete(res);
        ShowKajurToast(playerid, TOAST_ERROR, "TIDAK DITEMUKAN", sprintf("Warga '%s' tidak ada di database kota.", queryStr), 4000);
        return 0;
    }

    gMDT_TargetOnline[playerid] = false;
    gMDT_TargetPID[playerid] = INVALID_PLAYER_ID;
    cache_get_value_name_int(0, "ID", gMDT_TargetCharID[playerid]);
    cache_get_value_name(0, "Character", gMDT_TargetName[playerid], MAX_PLAYER_NAME);
    cache_get_value_name_int(0, "Skin", gMDT_TargetSkin[playerid]);
    cache_get_value_name_int(0, "Phone", gMDT_TargetPhone[playerid]);
    cache_get_value_name_int(0, "Warrants", gMDT_TargetWarrants[playerid]);
    cache_delete(res);

    mysql_format(g_iHandle, q, sizeof(q), "SELECT COUNT(`id`) AS c FROM `kajur_invoices` WHERE `target_char_id` = %d AND `status` = 0", gMDT_TargetCharID[playerid]);
    new Cache:bRes = mysql_query(g_iHandle, q);
    gMDT_TargetUnpaid[playerid] = 0;
    if (cache_num_rows() > 0) cache_get_value_name_int(0, "c", gMDT_TargetUnpaid[playerid]);
    cache_delete(bRes);
    return 1;
}

static KMDT_LogGov(playerid, const actType[], const target[], const detail[], amt)
{
    new q[384], cDet[120], cTgt[32];
    KajurTab_SanitizeTD(detail, cDet, sizeof(cDet));
    KajurTab_SanitizeTD(target, cTgt, sizeof(cTgt));
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_gov_logs` (`actor_name`, `action_type`, `target_name`, `detail`, `amount`, `created_at`) VALUES ('%e', '%e', '%e', '%e', %d, %d)",
        ReturnName(playerid, 0), actType, cTgt, cDet, amt, gettime()
    );
    mysql_tquery(g_iHandle, q);
    return 1;
}

// ==============================================================================
//   1. SAPD / LSPD MOBILE DATA TERMINAL (MODE 2)
// ==============================================================================

static KMDT_Render_LSPD(playerid)
{
    new facSql, facName[36], vault = KMDT_GetFactionVault(playerid, facSql, facName, sizeof(facName));
    new onDuty = 0;
    foreach (new i : Player) if (IsPlayerConnected(i) && GetFactionType(i) == FACTION_POLICE && PlayerData[i][pOnDuty]) onDuty++;

    KTab_SetTheme(playerid, 0x22E617FF, "SAPD  -  MOBILE DATA TERMINAL",
        sprintf("UNIT: ~g~~h~%d  ~w~-  ~w~KAS: ~g~%s", onDuty, FormatNumber(vault)));
    KTab_SetNavLabels(playerid, "DISPATCH", "WARGA", "PLAT", "BURONAN", "TILANG", "");

    switch (gKTab_Tab[playerid]) {
        case 0: { // LIVE 911 DISPATCH
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "LIVE 911 POLICE DISPATCH QUEUE");

            new cnt = 0;
            for (new i = 0; i < KDISP_MAX_SLOTS && cnt < KTAB_ROW_COUNT; i++) {
                if (gKDisp_Queue[KDISP_POLICE][i][kdActive]) {
                    gKTab_RowID[playerid][cnt] = i;
                    new tag[12];
                    format(tag, sizeof(tag), (gKDisp_Queue[KDISP_POLICE][i][kdClaimedBy][0] == EOS) ? "~r~BARU" : "~g~UNIT");
                    KTab_SetRow(playerid, cnt, sprintf("[%s~w~] %s - %s", tag, gKDisp_Queue[KDISP_POLICE][i][kdLocation], gKDisp_Queue[KDISP_POLICE][i][kdCallerName]),
                        (cnt == gKTab_SelRow[playerid]), true);
                    cnt++;
                }
            }
            gKTab_RowCount[playerid] = cnt;

            if (cnt == 0) {
                KTab_SetRow(playerid, 0, "Tidak ada panggilan 911 aktif", false, true);
                KTab_SetSpotlight(playerid, GetPlayerSkin(playerid), -6.0, 0.0, -18.0, 0.96, -1, -1, "~g~~h~DISPATCH AMAN",
                    sprintf("~w~Petugas: ~b~~h~%s~n~~w~Unit On-Duty: ~g~%d~n~~w~Kas SAPD: ~g~%s~n~~n~~w~Panggilan 911 warga~n~masuk otomatis kesini.",
                        ReturnName(playerid, 0), onDuty, FormatNumber(vault)));
            } else {
                if (gKTab_SelRow[playerid] >= cnt) gKTab_SelRow[playerid] = 0;
                new s = gKTab_RowID[playerid][gKTab_SelRow[playerid]];
                new unitStr[MAX_PLAYER_NAME];
                if (gKDisp_Queue[KDISP_POLICE][s][kdClaimedBy][0] == EOS) format(unitStr, sizeof(unitStr), "Belum ada");
                else format(unitStr, sizeof(unitStr), "%s", gKDisp_Queue[KDISP_POLICE][s][kdClaimedBy]);
                KTab_SetSpotlight(playerid, 19777, -14.0, 0.0, -24.0, 0.95, -1, -1, "~r~PANGGILAN 911",
                    sprintf("~w~Pelapor: ~y~%s~n~~w~Telp: ~g~~h~#%d~n~~w~Lokasi: ~w~%s~n~~w~Pesan: ~y~%s~n~~w~Unit: ~g~%s",
                        gKDisp_Queue[KDISP_POLICE][s][kdCallerName], gKDisp_Queue[KDISP_POLICE][s][kdCallerPhone],
                        gKDisp_Queue[KDISP_POLICE][s][kdLocation], gKDisp_Queue[KDISP_POLICE][s][kdMessage], unitStr));
            }
            KTab_SetPageText(playerid, "Pilih panggilan lalu klik GPS TKP", false);
            KTab_SetAction(playerid, 0, "GPS TKP", 0x86EFACFF, (cnt > 0));
            KTab_SetAction(playerid, 1, "SELESAI", 0xFDA4AFFF, (cnt > 0));
            KTab_SetAction(playerid, 2, "UNIT DUTY", 0x8EFF78FF, true);
        }
        case 1: { // CITIZEN LOOKUP (Online & Offline)
            if (gMDT_TargetCharID[playerid] <= 0) KMDT_LoadCitizen(playerid, ReturnName(playerid, 0));

            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, sprintf("BERKAS WARGA: %s", gMDT_TargetName[playerid]));
            gKTab_RowCount[playerid] = 5;
            KTab_SetRow(playerid, 0, "Data Identitas & 9 Status Lisensi", (gKTab_SelRow[playerid] == 0), true);
            KTab_SetRow(playerid, 1, "Daftar Kendaraan & Nomor Plat", (gKTab_SelRow[playerid] == 1), true);
            KTab_SetRow(playerid, 2, sprintf("Warrants / Buronan (%d Aktif)", gMDT_TargetWarrants[playerid]), (gKTab_SelRow[playerid] == 2), true);
            KTab_SetRow(playerid, 3, "Riwayat Laporan Kriminal (MDT)", (gKTab_SelRow[playerid] == 3), true);
            KTab_SetRow(playerid, 4, sprintf("Tagihan / Tilang Unpaid (%d)", gMDT_TargetUnpaid[playerid]), (gKTab_SelRow[playerid] == 4), true);

            KTab_SetSpotlight(playerid, gMDT_TargetSkin[playerid], -6.0, 0.0, -18.0, 0.96, -1, -1,
                sprintf("~g~~h~%s", gMDT_TargetName[playerid]),
                sprintf("~w~ID: ~y~SA%06d~n~~w~Status: %s~n~~w~Telp: ~b~~h~#%d~n~~w~Warrants: %s%d~n~~w~Tagihan: %s%d~n~~n~~b~~h~Klik CARI WARGA~n~~w~cek online/offline!",
                    gMDT_TargetCharID[playerid],
                    gMDT_TargetOnline[playerid] ? "~g~ONLINE" : "~r~OFFLINE",
                    gMDT_TargetPhone[playerid],
                    (gMDT_TargetWarrants[playerid] > 0) ? "~r~" : "~g~", gMDT_TargetWarrants[playerid],
                    (gMDT_TargetUnpaid[playerid] > 0) ? "~y~" : "~g~", gMDT_TargetUnpaid[playerid]));

            KTab_SetPageText(playerid, "Klik baris -> BUKA DETAIL berkas", false);
            KTab_SetAction(playerid, 0, "CARI WARGA", 0x8EFF78FF, true);
            KTab_SetAction(playerid, 1, "BUKA DETAIL", 0x86EFACFF, true);
            KTab_SetAction(playerid, 2, "+ LAPORAN", 0xFDE047FF, true);
        }
        case 2: { // VEHICLE & PLATE LOOKUP (+ Auto Nearby Vehicles!)
            KTab_ClearRows(playerid);
            new Float:px, Float:py, Float:pz;
            GetPlayerPos(playerid, px, py, pz);

            new matches[KTAB_ROW_COUNT], mCnt = 0;
            new bool:searching = !isnull(gMDT_PlateQuery[playerid]);

            foreach (new i : DynamicVehicles) {
                if (mCnt >= KTAB_ROW_COUNT) break;
                if (searching) {
                    if (strfind(VehicleData[i][cPlate], gMDT_PlateQuery[playerid], true) != -1 ||
                        (IsNumeric(gMDT_PlateQuery[playerid]) && VehicleData[i][cVehicle] == strval(gMDT_PlateQuery[playerid]))) {
                        matches[mCnt++] = i;
                    }
                } else {
                    new Float:vx, Float:vy, Float:vz;
                    GetVehiclePos(VehicleData[i][cVehicle], vx, vy, vz);
                    if (VectorSize(px - vx, py - vy, pz - vz) <= 18.0) {
                        matches[mCnt++] = i;
                    }
                }
            }

            KTab_SetRightHeader(playerid, searching ? sprintf("HASIL CARI PLAT: %s", gMDT_PlateQuery[playerid]) : "KENDARAAN SEKITAR (AUTO SCAN 18M)");
            gKTab_RowCount[playerid] = mCnt;

            if (mCnt == 0) {
                KTab_SetRow(playerid, 0, searching ? "Plat kendaraan tidak ditemukan" : "Tidak ada kendaraan di dekatmu", false, true);
                KTab_SetSpotlight(playerid, 596, -14.0, 0.0, -35.0, 1.05, 0, 1, "~g~~h~PLATE SCANNER",
                    "~w~Klik CARI PLAT untuk~n~melacak nomor plat,~n~atau dekati kendaraan~n~saat traffic stop!");
            } else {
                if (gKTab_SelRow[playerid] >= mCnt) gKTab_SelRow[playerid] = 0;
                for (new r = 0; r < mCnt; r++) {
                    new ci = matches[r];
                    gKTab_RowID[playerid][r] = ci;
                    new vname[28];
                    format(vname, sizeof(vname), "%s", GetVehicleNameByModel(VehicleData[ci][cModel]));
                    KTab_SetRow(playerid, r, sprintf("[%s] %s (VID:%d)", VehicleData[ci][cPlate], vname, VehicleData[ci][cVehicle]),
                        (r == gKTab_SelRow[playerid]), true);
                }
                new sc = matches[gKTab_SelRow[playerid]];
                new ownerName[MAX_PLAYER_NAME]; format(ownerName, sizeof(ownerName), "Negara / Umum");
                if (VehicleData[sc][cOwner] > 0) {
                    new q[128];
                    mysql_format(g_iHandle, q, sizeof(q), "SELECT `Character` FROM `characters` WHERE `ID` = %d LIMIT 1", VehicleData[sc][cOwner]);
                    new Cache:ores = mysql_query(g_iHandle, q);
                    if (cache_num_rows() > 0) cache_get_value_name(0, "Character", ownerName, sizeof(ownerName));
                    cache_delete(ores);
                }
                KTab_SetSpotlight(playerid, VehicleData[sc][cModel], -14.0, 0.0, -36.0, 1.06, VehicleData[sc][cColor1], VehicleData[sc][cColor2],
                    sprintf("~g~~h~%s", GetVehicleNameByModel(VehicleData[sc][cModel])),
                    sprintf("~w~Plat: ~y~%s~n~~w~Pemilik: ~g~~h~%s~n~~w~Asuransi: ~g~%d~n~~w~Impound: %s~n~~w~Kunci: %s",
                        VehicleData[sc][cPlate], ownerName, VehicleData[sc][cInsurance],
                        (VehicleData[sc][cImpounded] != -1) ? "~r~YA" : "~g~TIDAK",
                        VehicleData[sc][cLocked] ? "~y~TERKUNCI" : "~g~TERBUKA"));
            }
            KTab_SetPageText(playerid, "Pilih mobil lalu klik CEK PEMILIK", false);
            KTab_SetAction(playerid, 0, "CARI PLAT", 0x8EFF78FF, true);
            KTab_SetAction(playerid, 1, "CEK PEMILIK", 0x86EFACFF, (mCnt > 0));
            KTab_SetAction(playerid, 2, "SCAN SEKITAR", 0xE2E8F0FF, true);
        }
        case 3: { // ACTIVE WARRANTS & BOLO
            new offset = gKTab_Page[playerid] * KTAB_ROW_COUNT;
            new Cache:cRes = mysql_query(g_iHandle, "SELECT COUNT(`ID`) AS c FROM `warrants`");
            new total = 0;
            if (cache_num_rows() > 0) cache_get_value_name_int(0, "c", total);
            cache_delete(cRes);

            gKTab_TotalItems[playerid] = total;
            new maxPage = (total > 0) ? ((total - 1) / KTAB_ROW_COUNT) : 0;
            if (gKTab_Page[playerid] > maxPage) { gKTab_Page[playerid] = maxPage; offset = maxPage * KTAB_ROW_COUNT; }

            new q[160];
            mysql_format(g_iHandle, q, sizeof(q), "SELECT `ID`, `Suspect`, `Username`, `Date`, `Description` FROM `warrants` ORDER BY `ID` DESC LIMIT %d, %d", offset, KTAB_ROW_COUNT);
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();

            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, sprintf("DAFTAR BURONAN / WARRANTS (%d AKTIF)", total));

            if (rows == 0) {
                cache_delete(res);
                KTab_SetRow(playerid, 0, "Tidak ada daftar buronan aktif", false, true);
                KTab_SetSpotlight(playerid, 19777, -14.0, 0.0, -25.0, 0.95, -1, -1, "~g~KOTA AMAN", "~w~Tidak ada Warrant aktif~n~di database SAPD.");
            } else {
                if (gKTab_SelRow[playerid] >= rows) gKTab_SelRow[playerid] = 0;
                gKTab_RowCount[playerid] = rows;
                new sSus[24], sOff[24], sDate[36], sDesc[128], sId;
                for (new i = 0; i < rows; i++) {
                    new wid, sus[24], off[24], dt[36], dsc[128];
                    cache_get_value_name_int(i, "ID", wid);
                    cache_get_value_name(i, "Suspect", sus, sizeof(sus));
                    cache_get_value_name(i, "Username", off, sizeof(off));
                    cache_get_value_name(i, "Date", dt, sizeof(dt));
                    cache_get_value_name(i, "Description", dsc, sizeof(dsc));
                    gKTab_RowID[playerid][i] = wid;

                    new sd[22]; KajurTab_SanitizeTD(dsc, sd, sizeof(sd));
                    if (strlen(sd) > 16) sd[16] = EOS;
                    KTab_SetRow(playerid, i, sprintf("~r~#%d ~w~%s - %s", wid, sus, sd), (i == gKTab_SelRow[playerid]), true);
                    if (i == gKTab_SelRow[playerid]) {
                        sId = wid; format(sSus, 24, "%s", sus); format(sOff, 24, "%s", off); format(sDate, 36, "%s", dt); format(sDesc, 128, "%s", dsc);
                    }
                }
                cache_delete(res);
                new cDesc[96]; KajurTab_SanitizeTD(sDesc, cDesc, sizeof(cDesc));
                KTab_SetSpotlight(playerid, 19777, -14.0, 0.0, -25.0, 0.95, -1, -1, sprintf("~r~WARRANT #%d", sId),
                    sprintf("~w~Tersangka: ~r~%s~n~~w~Petugas: ~g~~h~%s~n~~w~Tgl: ~y~%s~n~~w~Pasal: ~w~%s", sSus, sOff, sDate, cDesc));
            }
            KTab_SetPageText(playerid, sprintf("Hal %d / %d", gKTab_Page[playerid] + 1, maxPage + 1), (maxPage > 0));
            KTab_SetAction(playerid, 0, "+ WARRANT", 0xFDE047FF, true);
            KTab_SetAction(playerid, 1, "CABUT", 0xFDA4AFFF, (rows > 0));
            KTab_SetAction(playerid, 2, "LOG ARREST", 0x8EFF78FF, true);
        }
        case 4: { // DIGITAL TILANG & BILLING -> 100% KAS SAPD
            static const pdPresets[5][36] = {
                "Melanggar Lampu Merah",
                "Melebihi Batas Kecepatan",
                "Parkir Ilegal / Sembarangan",
                "Berkendara Tanpa SIM / STNK",
                "Pelanggaran Berat / Melawan"
            };
            static const pdFees[5] = { 100, 150, 75, 250, 500 };

            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "TILANG DIGITAL SAPD (CASH / BANK -> KAS)");
            gKTab_RowCount[playerid] = 5;
            for (new i = 0; i < 5; i++) {
                gKTab_RowID[playerid][i] = i;
                KTab_SetRow(playerid, i, sprintf("%s (~g~%s~w~)", pdPresets[i], FormatNumber(pdFees[i])), (i == gKTab_SelRow[playerid]), true);
            }
            new sr = (gKTab_SelRow[playerid] >= 0 && gKTab_SelRow[playerid] < 5) ? gKTab_SelRow[playerid] : 0;
            KTab_SetSpotlight(playerid, 19777, -14.0, 0.0, -28.0, 0.95, -1, -1, "~b~~h~E-TILANG SAPD",
                sprintf("~w~Pasal: ~y~%s~n~~w~Denda: ~g~%s~n~~w~Kas SAPD: ~g~%s~n~~n~~w~Warga bayar Cash/Bank~n~-> 100%% masuk Kas SAPD!",
                    pdPresets[sr], FormatNumber(pdFees[sr]), FormatNumber(vault)));
            KTab_SetPageText(playerid, "Pilih pasal lalu klik KIRIM TILANG", false);
            KTab_SetAction(playerid, 0, "KIRIM TILANG", 0x86EFACFF, true);
            KTab_SetAction(playerid, 1, "TILANG CUSTOM", 0x8EFF78FF, true);
            KTab_SetAction(playerid, 2, "RIWAYAT", 0xE2E8F0FF, true);
        }
    }
    return 1;
}

// ==============================================================================
//   2. SAFD / MEDIS EMS MDT (MODE 3)
// ==============================================================================

static KMDT_Render_Medic(playerid)
{
    new facSql, facName[36], vault = KMDT_GetFactionVault(playerid, facSql, facName, sizeof(facName));
    new onDuty = 0, injuredCnt = 0;
    foreach (new i : Player) {
        if (!IsPlayerConnected(i)) continue;
        if (GetFactionType(i) == FACTION_MEDIC && PlayerData[i][pOnDuty]) onDuty++;
        if (PlayerData[i][pInjured] == 1) injuredCnt++;
    }

    KTab_SetTheme(playerid, 0xF43F5EFF, "SAFD  -  MEDICAL DATA TERMINAL",
        sprintf("MEDIS: ~r~%d  ~w~-  DARURAT: ~y~%d  ~w~-  ~g~%s", onDuty, injuredCnt, FormatNumber(vault)));
    KTab_SetNavLabels(playerid, "DISPATCH", "PASIEN", "BILLING RS", "KAS & LOG", "", "");

    switch (gKTab_Tab[playerid]) {
        case 0: { // EMS 911 + INJURED RADAR
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "EMS 911 DISPATCH & RADAR PASIEN PINGSAN");

            new cnt = 0;
            // First list live 911 EMS calls (positive RowID 0..15)
            for (new i = 0; i < KDISP_MAX_SLOTS && cnt < KTAB_ROW_COUNT; i++) {
                if (gKDisp_Queue[KDISP_MEDIC][i][kdActive]) {
                    gKTab_RowID[playerid][cnt] = i;
                    KTab_SetRow(playerid, cnt, sprintf("~r~[911] ~w~%s - %s", gKDisp_Queue[KDISP_MEDIC][i][kdLocation], gKDisp_Queue[KDISP_MEDIC][i][kdCallerName]),
                        (cnt == gKTab_SelRow[playerid]), true);
                    cnt++;
                }
            }
            // Then list injured players (RowID = 1000 + playerid!)
            foreach (new p : Player) {
                if (cnt >= KTAB_ROW_COUNT) break;
                if (IsPlayerConnected(p) && PlayerData[p][pInjured] == 1) {
                    new Float:ix, Float:iy, Float:iz;
                    GetPlayerPos(p, ix, iy, iz);
                    gKTab_RowID[playerid][cnt] = 1000 + p;
                    KTab_SetRow(playerid, cnt, sprintf("~y~[LUKA] ~w~%s (%s)", ReturnName(p, 0), GetLocation(ix, iy, iz)),
                        (cnt == gKTab_SelRow[playerid]), true);
                    cnt++;
                }
            }
            gKTab_RowCount[playerid] = cnt;

            if (cnt == 0) {
                KTab_SetRow(playerid, 0, "Tidak ada panggilan 911 / pasien pingsan", false, true);
                KTab_SetSpotlight(playerid, 11738, -14.0, 0.0, -25.0, 0.95, -1, -1, "~g~EMS STANDBY",
                    sprintf("~w~Dokter: ~g~~h~%s~n~~w~Medis Duty: ~g~%d~n~~w~Kas SAFD: ~g~%s~n~~n~~w~Sinyal 911 & pasien~n~pingsan masuk otomatis!",
                        ReturnName(playerid, 0), onDuty, FormatNumber(vault)));
            } else {
                if (gKTab_SelRow[playerid] >= cnt) gKTab_SelRow[playerid] = 0;
                new rid = gKTab_RowID[playerid][gKTab_SelRow[playerid]];
                if (rid >= 1000) {
                    new p = rid - 1000;
                    new Float:ix, Float:iy, Float:iz; GetPlayerPos(p, ix, iy, iz);
                    KTab_SetSpotlight(playerid, GetPlayerSkin(p), -6.0, 0.0, -18.0, 0.96, -1, -1, "~r~PASIEN DARURAT",
                        sprintf("~w~Pasien: ~y~%s~n~~w~ID: ~w~#%d~n~~w~Lokasi: ~w~%s~n~~w~Kondisi: ~r~INJURED / PINGSAN", ReturnName(p, 0), p, GetLocation(ix, iy, iz)));
                } else {
                    KTab_SetSpotlight(playerid, 11738, -14.0, 0.0, -25.0, 0.95, -1, -1, "~r~911 MEDIS",
                        sprintf("~w~Pelapor: ~y~%s~n~~w~Telp: ~g~~h~#%d~n~~w~Lokasi: ~w~%s~n~~w~Keluhan: ~y~%s",
                            gKDisp_Queue[KDISP_MEDIC][rid][kdCallerName], gKDisp_Queue[KDISP_MEDIC][rid][kdCallerPhone],
                            gKDisp_Queue[KDISP_MEDIC][rid][kdLocation], gKDisp_Queue[KDISP_MEDIC][rid][kdMessage]));
                }
            }
            KTab_SetPageText(playerid, "Pilih pasien -> GPS untuk rute cepat", false);
            KTab_SetAction(playerid, 0, "GPS PASIEN", 0x86EFACFF, (cnt > 0));
            KTab_SetAction(playerid, 1, "SELESAI 911", 0xFDA4AFFF, (cnt > 0 && gKTab_RowID[playerid][gKTab_SelRow[playerid]] < 1000));
            KTab_SetAction(playerid, 2, "REFRESH", 0xE2E8F0FF, true);
        }
        case 1: { // PATIENT SCANNER & MEDICAL RECORDS
            new ncnt = KMDT_ScanNearby(playerid, 8.5);
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, sprintf("PASIEN SEKITAR (8.5M - %d WARGA)", ncnt));

            new shown = (ncnt > KTAB_ROW_COUNT) ? KTAB_ROW_COUNT : ncnt;
            gKTab_RowCount[playerid] = shown;
            if (shown == 0) {
                gMDT_TargetPID[playerid] = INVALID_PLAYER_ID;
                KTab_SetRow(playerid, 0, "Tidak ada pasien di dekatmu", false, true);
                KTab_SetSpotlight(playerid, 11738, -14.0, 0.0, -25.0, 0.95, -1, -1, "~r~MED SCANNER",
                    "~w~Dekati pasien (< 8.5m)~n~untuk scan luka, penyakit,~n~catat rekam medis &~n~terbitkan Surat Sehat!");
            } else {
                if (gKTab_SelRow[playerid] >= shown) gKTab_SelRow[playerid] = 0;
                for (new i = 0; i < shown; i++) {
                    new p = gMDT_NearCache[playerid][i];
                    gKTab_RowID[playerid][i] = p;
                    new Float:hp; GetPlayerHealth(p, hp);
                    KTab_SetRow(playerid, i, sprintf("[ID:%d] %s (HP %.0f)", p, ReturnName(p, 0), hp), (i == gKTab_SelRow[playerid]), true);
                }
                new tp = gMDT_NearCache[playerid][gKTab_SelRow[playerid]];
                gMDT_TargetPID[playerid] = tp;
                new Float:hp; GetPlayerHealth(tp, hp);

                new sick[48]; format(sick, sizeof(sick), "Sehat");
                if (PlayerData[tp][pInjured]) format(sick, sizeof(sick), "~r~INJURED");
                else if (PlayerData[tp][pFever]) format(sick, sizeof(sick), "~y~Demam Tinggi");
                else if (PlayerData[tp][pMigrainRate]) format(sick, sizeof(sick), "~y~Migrain");
                else if (PlayerData[tp][pCough] >= 5) format(sick, sizeof(sick), "~y~Batuk");

                // Check active Health Certificate in DB
                new q[160], certExp = 0;
                mysql_format(g_iHandle, q, sizeof(q), "SELECT MAX(`cert_expire`) AS ce FROM `kajur_med_records` WHERE `patient_char_id` = %d", PlayerData[tp][pID]);
                new Cache:cres = mysql_query(g_iHandle, q);
                if (cache_num_rows() > 0) cache_get_value_name_int(0, "ce", certExp);
                cache_delete(cres);

                KTab_SetSpotlight(playerid, GetPlayerSkin(tp), -6.0, 0.0, -18.0, 0.96, -1, -1, sprintf("~r~%s", ReturnName(tp, 0)),
                    sprintf("~w~HP: ~g~%.0f  ~w~Lapar: ~y~%.0f%%~n~~w~Kondisi: %s~n~~w~Surat Sehat: %s~n~~n~~w~Klik tombol di bawah~n~untuk Scan/Rekam Medis.",
                        hp, PlayerData[tp][pHunger], sick, (certExp > gettime()) ? "~g~AKTIF" : "~r~TIDAK ADA"));
            }
            KTab_SetPageText(playerid, "Pilih pasien -> Scan / Rekam Medis", false);
            KTab_SetAction(playerid, 0, "SCAN LUKA", 0x8EFF78FF, (shown > 0));
            KTab_SetAction(playerid, 1, "+ REKAM MED", 0x86EFACFF, (shown > 0));
            KTab_SetAction(playerid, 2, "SURAT SEHAT", 0xFDE047FF, (shown > 0));
        }
        case 2: { // EMS BILLING -> 100% KAS SAFD
            static const medPresets[5][36] = {
                "Pertolongan Pertama / P3K",
                "Evakuasi & Layanan Ambulans",
                "Operasi / Perawatan Rawat Inap",
                "Tebus Resep Obat & Vitamin",
                "Surat Keterangan Sehat (7 Hari)"
            };
            static const medFees[5] = { 75, 150, 350, 100, 200 };

            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "TARIF LAYANAN MEDIS SAFD (CASH / BANK)");
            gKTab_RowCount[playerid] = 5;
            for (new i = 0; i < 5; i++) {
                gKTab_RowID[playerid][i] = i;
                KTab_SetRow(playerid, i, sprintf("%s (~g~%s~w~)", medPresets[i], FormatNumber(medFees[i])), (i == gKTab_SelRow[playerid]), true);
            }
            new sr = (gKTab_SelRow[playerid] >= 0 && gKTab_SelRow[playerid] < 5) ? gKTab_SelRow[playerid] : 0;
            KTab_SetSpotlight(playerid, 11738, -14.0, 0.0, -25.0, 0.95, -1, -1, "~r~TAGIHAN RS",
                sprintf("~w~Tindakan: ~y~%s~n~~w~Biaya: ~g~%s~n~~w~Kas SAFD: ~g~%s~n~~n~~w~Pasien bayar Cash/Bank~n~-> 100%% masuk Kas SAFD!",
                    medPresets[sr], FormatNumber(medFees[sr]), FormatNumber(vault)));
            KTab_SetPageText(playerid, "Pilih paket layanan lalu klik TAGIH", false);
            KTab_SetAction(playerid, 0, "TAGIH PRESET", 0x86EFACFF, true);
            KTab_SetAction(playerid, 1, "TAGIH CUSTOM", 0x8EFF78FF, true);
            KTab_SetAction(playerid, 2, "RIWAYAT MED", 0xE2E8F0FF, true);
        }
        case 3: { // KAS & LOG INVOICE RS
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "5 TAGIHAN RUMAH SAKIT TERBARU");
            new q[224];
            mysql_format(g_iHandle, q, sizeof(q),
                "SELECT `id`, `target_name`, `amount`, `status` FROM `kajur_invoices` WHERE `source_type` = %d ORDER BY `id` DESC LIMIT 5",
                KBILL_SRC_MEDIC
            );
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();
            gKTab_RowCount[playerid] = rows;
            if (rows == 0) KTab_SetRow(playerid, 0, "Belum ada tagihan medis tercatat", false, true);
            else {
                for (new i = 0; i < rows; i++) {
                    new iid, amt, st, tn[24];
                    cache_get_value_name_int(i, "id", iid); cache_get_value_name_int(i, "amount", amt); cache_get_value_name_int(i, "status", st);
                    cache_get_value_name(i, "target_name", tn, sizeof(tn));
                    gKTab_RowID[playerid][i] = iid;
                    KTab_SetRow(playerid, i, sprintf("#%d %s %s %s", iid, tn, FormatNumber(amt), (st == 0) ? "~y~WAIT" : ((st == 2) ? "~g~~h~BANK" : "~g~CASH")),
                        (i == gKTab_SelRow[playerid]), true);
                }
            }
            cache_delete(res);
            KTab_SetSpotlight(playerid, 1212, -16.0, 0.0, -32.0, 0.92, -1, -1, "~r~KAS SAFD / EMS",
                sprintf("~w~Saldo Kas: ~g~%s~n~~w~Medis Duty: ~g~~h~%d~n~~n~~w~Pilih tagihan WAIT jika~n~ingin membatalkan nota.",
                    FormatNumber(vault), onDuty));
            KTab_SetPageText(playerid, "100%% pembayaran masuk Kas SAFD", false);
            KTab_SetAction(playerid, 0, "BATALKAN", 0xFDA4AFFF, (rows > 0));
            KTab_SetAction(playerid, 1, "REFRESH", 0xE2E8F0FF, true);
            KTab_SetAction(playerid, 2, "", 0xFFFFFFFF, false);
        }
    }
    return 1;
}

// ==============================================================================
//   3. GOVERNMENT MDT (MODE 4)
// ==============================================================================

static KMDT_Render_Gov(playerid)
{
    new facSql, facName[36], vault = KMDT_GetFactionVault(playerid, facSql, facName, sizeof(facName));
    new onDuty = 0;
    foreach (new i : Player) if (IsPlayerConnected(i) && (GetFactionType(i) == FACTION_GOV || GetFactionType(i) == FACTION_SAGS) && PlayerData[i][pOnDuty]) onDuty++;

    KTab_SetTheme(playerid, 0xF59E0BFF, "GOVERNMENT  -  EXECUTIVE TERMINAL",
        sprintf("PEJABAT: ~y~%d  ~w~-  KAS: ~g~%s", onDuty, FormatNumber(vault)));
    KTab_SetNavLabels(playerid, "KOTA", "LISENSI", "PAJAK BIZ", "BILLING", "", "");

    switch (gKTab_Tab[playerid]) {
        case 0: { // CITY TREASURY & FACTION VAULTS
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "KAS FRAKSI GOODSIDE & STATUS KOTA");

            new cnt = 0;
            for (new i = 0; i < MAX_FACTIONS && cnt < KTAB_ROW_COUNT; i++) {
                if (FactionData[i][factionExists] && KajurTab_IsGoodsideFaction(FactionData[i][factionType])) {
                    gKTab_RowID[playerid][cnt] = i;
                    new fn[22]; format(fn, sizeof(fn), "%s", FactionData[i][factionName]);
                    if (strlen(fn) > 20) fn[20] = EOS;
                    KTab_SetRow(playerid, cnt, sprintf("%s - ~g~%s", fn, FormatNumber(FactionData[i][factionMoney])), (cnt == gKTab_SelRow[playerid]), true);
                    cnt++;
                }
            }
            gKTab_RowCount[playerid] = cnt;

            new totalBiz = 0, sealedBiz = 0;
            for (new b = 0; b < MAX_BUSINESSES; b++) {
                if (BusinessData[b][bizExists]) {
                    totalBiz++;
                    if (BusinessData[b][bizSeal]) sealedBiz++;
                }
            }

            KTab_SetSpotlight(playerid, 1581, -14.0, 0.0, -25.0, 0.95, -1, -1, "~y~PEMERINTAH KOTA",
                sprintf("~w~Kas GOV: ~g~%s~n~~w~Total Bisnis: ~g~~h~%d~n~~w~Bisnis Segel: ~r~%d~n~~w~Pejabat Duty: ~y~%d~n~~n~~w~Kelola lisensi, pajak,~n~segel & pengumuman kota.",
                    FormatNumber(vault), totalBiz, sealedBiz, onDuty));
            KTab_SetPageText(playerid, "Pengumuman resmi tersiar ke seluruh kota", false);
            KTab_SetAction(playerid, 0, "SIARAN GOV", 0xFDE047FF, true);
            KTab_SetAction(playerid, 1, "LOG GOV", 0x8EFF78FF, true);
            KTab_SetAction(playerid, 2, "REFRESH", 0xE2E8F0FF, true);
        }
        case 1: { // LICENSE MANAGEMENT
            new ncnt = KMDT_ScanNearby(playerid, 8.5);
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, sprintf("MANAJEMEN LISENSI WARGA (8.5M - %d)", ncnt));

            new shown = (ncnt > KTAB_ROW_COUNT) ? KTAB_ROW_COUNT : ncnt;
            gKTab_RowCount[playerid] = shown;
            if (shown == 0) {
                gMDT_TargetPID[playerid] = INVALID_PLAYER_ID;
                KTab_SetRow(playerid, 0, "Tidak ada warga di dekatmu", false, true);
                KTab_SetSpotlight(playerid, 1581, -14.0, 0.0, -25.0, 0.95, -1, -1, "~y~DINAS LISENSI",
                    "~w~Minta warga berdiri di~n~depan loket / pejabat~n~untuk terbitkan atau~n~perpanjang lisensi resmi.");
            } else {
                if (gKTab_SelRow[playerid] >= shown) gKTab_SelRow[playerid] = 0;
                for (new i = 0; i < shown; i++) {
                    new p = gMDT_NearCache[playerid][i];
                    gKTab_RowID[playerid][i] = p;
                    KTab_SetRow(playerid, i, sprintf("[ID:%d] %s", p, ReturnName(p, 0)), (i == gKTab_SelRow[playerid]), true);
                }
                new tp = gMDT_NearCache[playerid][gKTab_SelRow[playerid]];
                gMDT_TargetPID[playerid] = tp;
                KTab_SetSpotlight(playerid, GetPlayerSkin(tp), -6.0, 0.0, -18.0, 0.96, -1, -1, sprintf("~y~%s", ReturnName(tp, 0)),
                    sprintf("~w~SIM: %s  ~w~Biz: %s~n~~w~WS: %s   ~w~Farm: %s~n~~w~Lumb: %s ~w~Truk: %s~n~~w~Boat: %s ~w~Fly: %s",
                        PlayerData[tp][pDrivingLicenseExpired] ? "~g~OK" : "~r~NO",
                        PlayerData[tp][pBusinessLicenseExpired] ? "~g~OK" : "~r~NO",
                        PlayerData[tp][pWorkshopLicenseExpired] ? "~g~OK" : "~r~NO",
                        PlayerData[tp][pFarmLicenseExpired] ? "~g~OK" : "~r~NO",
                        PlayerData[tp][pLumberLicenseExpired] ? "~g~OK" : "~r~NO",
                        PlayerData[tp][pTruckerLicenseExpired] ? "~g~OK" : "~r~NO",
                        PlayerData[tp][pBoatLicenseExpired] ? "~g~OK" : "~r~NO",
                        PlayerData[tp][pFlyingLicenseExpired] ? "~g~OK" : "~r~NO"));
            }
            KTab_SetPageText(playerid, "Terbitkan lisensi + tagihan admin otomatis", false);
            KTab_SetAction(playerid, 0, "+ LISENSI", 0x86EFACFF, (shown > 0));
            KTab_SetAction(playerid, 1, "CABUT LIS", 0xFDA4AFFF, (shown > 0));
            KTab_SetAction(playerid, 2, "SCAN ULANG", 0xE2E8F0FF, true);
        }
        case 2: { // BUSINESS TAX & SEAL OPS
            new listB[128], total = 0;
            for (new i = 0; i < MAX_BUSINESSES && total < 128; i++) {
                if (BusinessData[i][bizExists] && BusinessData[i][bizOwner] > 0) listB[total++] = i;
            }
            gKTab_TotalItems[playerid] = total;
            new maxPage = (total > 0) ? ((total - 1) / KTAB_ROW_COUNT) : 0;
            if (gKTab_Page[playerid] > maxPage) gKTab_Page[playerid] = maxPage;
            new start = gKTab_Page[playerid] * KTAB_ROW_COUNT;

            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, sprintf("DAFTAR BISNIS BERPEMILIK (%d AKTIF)", total));

            new shown = 0, selB = -1;
            for (new idx = start; idx < total && shown < KTAB_ROW_COUNT; idx++) {
                new b = listB[idx];
                gKTab_RowID[playerid][shown] = b;
                new bn[24]; KajurTab_StripColorTags(BusinessData[b][bizName], bn, sizeof(bn));
                if (strlen(bn) > 16) bn[16] = EOS;
                KTab_SetRow(playerid, shown, sprintf("#%d %s %s", BusinessData[b][bizID], bn, BusinessData[b][bizSeal] ? "~r~[SEGEL]" : "~g~[AKTIF]"),
                    (shown == gKTab_SelRow[playerid]), true);
                if (shown == gKTab_SelRow[playerid]) selB = b;
                shown++;
            }
            gKTab_RowCount[playerid] = shown;

            if (selB != -1) {
                new bn[32]; KajurTab_StripColorTags(BusinessData[selB][bizName], bn, sizeof(bn));
                KTab_SetSpotlight(playerid, 1212, -16.0, 0.0, -30.0, 0.95, -1, -1, sprintf("~y~%s", bn),
                    sprintf("~w~Pemilik: ~g~~h~%s~n~~w~Vault: ~g~%s~n~~w~Stok: ~w~%d~n~~w~Status: %s",
                        BusinessData[selB][bOwnerName], FormatNumber(BusinessData[selB][bizVault]),
                        BusinessData[selB][bizProducts], BusinessData[selB][bizSeal] ? "~r~TERSEGEL" : "~g~BEROPERASI"));
            } else {
                KTab_SetRow(playerid, 0, "Belum ada bisnis dimiliki warga", false, true);
                KTab_SetSpotlight(playerid, 1212, -16.0, 0.0, -30.0, 0.95, -1, -1, "~y~PAJAK BISNIS", "~w~Tidak ada bisnis aktif.");
            }
            KTab_SetPageText(playerid, sprintf("Hal %d / %d", gKTab_Page[playerid] + 1, maxPage + 1), (maxPage > 0));
            KTab_SetAction(playerid, 0, "TAGIH PAJAK", 0xFDE047FF, (selB != -1));
            KTab_SetAction(playerid, 1, "SEGEL/BUKA", 0xFDA4AFFF, (selB != -1));
            KTab_SetAction(playerid, 2, "GPS BISNIS", 0x86EFACFF, (selB != -1));
        }
        case 3: { // GOV BILLING & RECENT INVOICES
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "TAGIHAN RESMI PEMERINTAH (100%% KAS GOV)");
            new q[224];
            mysql_format(g_iHandle, q, sizeof(q),
                "SELECT `id`, `target_name`, `amount`, `status` FROM `kajur_invoices` WHERE `source_type` = %d ORDER BY `id` DESC LIMIT 5",
                KBILL_SRC_GOV
            );
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();
            gKTab_RowCount[playerid] = rows;
            if (rows == 0) KTab_SetRow(playerid, 0, "Belum ada tagihan pemerintah", false, true);
            else {
                for (new i = 0; i < rows; i++) {
                    new iid, amt, st, tn[24];
                    cache_get_value_name_int(i, "id", iid); cache_get_value_name_int(i, "amount", amt); cache_get_value_name_int(i, "status", st);
                    cache_get_value_name(i, "target_name", tn, sizeof(tn));
                    gKTab_RowID[playerid][i] = iid;
                    KTab_SetRow(playerid, i, sprintf("#%d %s %s %s", iid, tn, FormatNumber(amt), (st == 0) ? "~y~WAIT" : ((st == 2) ? "~g~~h~BANK" : "~g~CASH")),
                        (i == gKTab_SelRow[playerid]), true);
                }
            }
            cache_delete(res);
            KTab_SetSpotlight(playerid, 1212, -16.0, 0.0, -32.0, 0.92, -1, -1, "~y~BILLING GOV",
                sprintf("~w~Kas GOV: ~g~%s~n~~n~~w~Kirim tagihan pajak,~n~perizinan, atau denda~n~administrasi ke warga.", FormatNumber(vault)));
            KTab_SetPageText(playerid, "Pembayaran Cash/Bank masuk 100%% Kas GOV", false);
            KTab_SetAction(playerid, 0, "+ TAGIHAN", 0x86EFACFF, true);
            KTab_SetAction(playerid, 1, "BATALKAN", 0xFDA4AFFF, (rows > 0));
            KTab_SetAction(playerid, 2, "REFRESH", 0xE2E8F0FF, true);
        }
    }
    return 1;
}

// ==============================================================================
//   4. SANEWS STUDIO MDT (MODE 5)
// ==============================================================================

static KMDT_Render_News(playerid)
{
    new facSql, facName[36], vault = KMDT_GetFactionVault(playerid, facSql, facName, sizeof(facName));
    new onDuty = 0;
    foreach (new i : Player) if (IsPlayerConnected(i) && GetFactionType(i) == FACTION_NEWS && PlayerData[i][pOnDuty]) onDuty++;

    KTab_SetTheme(playerid, 0xA855F7FF, "SANEWS  -  BROADCAST & BILLING",
        sprintf("KRU: ~p~%d  ~w~-  KAS: ~g~%s", onDuty, FormatNumber(vault)));
    KTab_SetNavLabels(playerid, "STUDIO", "BILLING", "RIWAYAT", "", "", "");

    switch (gKTab_Tab[playerid]) {
        case 0: { // STUDIO DASHBOARD
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "SANEWS BROADCAST & LAYANAN MEDIA");
            gKTab_RowCount[playerid] = 3;
            KTab_SetRow(playerid, 0, "Siaran Breaking News Seluruh Kota", (gKTab_SelRow[playerid] == 0), true);
            KTab_SetRow(playerid, 1, "Siaran Iklan Sponsor Bisnis VIP", (gKTab_SelRow[playerid] == 1), true);
            KTab_SetRow(playerid, 2, "Kirim Tagihan Jasa Media (Cash/Bank)", (gKTab_SelRow[playerid] == 2), true);
            KTab_SetSpotlight(playerid, 367, -14.0, 0.0, -28.0, 0.96, -1, -1, "~p~SANEWS STUDIO",
                sprintf("~w~Wartawan: ~g~~h~%s~n~~w~Kru On-Duty: ~p~%d~n~~w~Kas SANews: ~g~%s~n~~n~~w~100%% pendapatan jasa~n~iklan masuk Kas SANews!",
                    ReturnName(playerid, 0), onDuty, FormatNumber(vault)));
            KTab_SetPageText(playerid, "Pilih layanan media di atas", false);
            KTab_SetAction(playerid, 0, "BREAKING NEWS", 0xD8B4FEFF, true);
            KTab_SetAction(playerid, 1, "IKLAN VIP", 0x8EFF78FF, true);
            KTab_SetAction(playerid, 2, "BILLING", 0x86EFACFF, true);
        }
        case 1: { // MEDIA BILLING PRESETS
            static const nwPresets[4][32] = { "Iklan Prioritas Kota", "Liputan Event Resmi", "Sponsor Bisnis Harian", "Wawancara Eksklusif" };
            static const nwFees[4] = { 150, 500, 1000, 300 };

            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "PAKET JASA MEDIA SANEWS (CASH / BANK)");
            gKTab_RowCount[playerid] = 4;
            for (new i = 0; i < 4; i++) {
                gKTab_RowID[playerid][i] = i;
                KTab_SetRow(playerid, i, sprintf("%s (~g~%s~w~)", nwPresets[i], FormatNumber(nwFees[i])), (i == gKTab_SelRow[playerid]), true);
            }
            new sr = (gKTab_SelRow[playerid] >= 0 && gKTab_SelRow[playerid] < 4) ? gKTab_SelRow[playerid] : 0;
            KTab_SetSpotlight(playerid, 367, -14.0, 0.0, -28.0, 0.96, -1, -1, "~p~BILLING MEDIA",
                sprintf("~w~Paket: ~y~%s~n~~w~Tarif: ~g~%s~n~~w~Kas: ~g~%s", nwPresets[sr], FormatNumber(nwFees[sr]), FormatNumber(vault)));
            KTab_SetPageText(playerid, "Kirim tagihan ke klien di sekitar", false);
            KTab_SetAction(playerid, 0, "TAGIH PRESET", 0x86EFACFF, true);
            KTab_SetAction(playerid, 1, "TAGIH CUSTOM", 0x8EFF78FF, true);
            KTab_SetAction(playerid, 2, "RIWAYAT", 0xE2E8F0FF, true);
        }
        case 2: { // RIWAYAT INVOICE SANEWS
            KTab_ClearRows(playerid);
            KTab_SetRightHeader(playerid, "5 INVOICE JASA MEDIA TERBARU");
            new q[224];
            mysql_format(g_iHandle, q, sizeof(q),
                "SELECT `id`, `target_name`, `amount`, `status` FROM `kajur_invoices` WHERE `source_type` = %d ORDER BY `id` DESC LIMIT 5",
                KBILL_SRC_NEWS
            );
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();
            gKTab_RowCount[playerid] = rows;
            if (rows == 0) KTab_SetRow(playerid, 0, "Belum ada transaksi jasa media", false, true);
            else {
                for (new i = 0; i < rows; i++) {
                    new iid, amt, st, tn[24];
                    cache_get_value_name_int(i, "id", iid); cache_get_value_name_int(i, "amount", amt); cache_get_value_name_int(i, "status", st);
                    cache_get_value_name(i, "target_name", tn, sizeof(tn));
                    gKTab_RowID[playerid][i] = iid;
                    KTab_SetRow(playerid, i, sprintf("#%d %s %s %s", iid, tn, FormatNumber(amt), (st == 0) ? "~y~WAIT" : ((st == 2) ? "~g~~h~BANK" : "~g~CASH")),
                        (i == gKTab_SelRow[playerid]), true);
                }
            }
            cache_delete(res);
            KTab_SetSpotlight(playerid, 1212, -16.0, 0.0, -32.0, 0.92, -1, -1, "~p~KAS SANEWS",
                sprintf("~w~Total Kas: ~g~%s~n~~n~~w~100%% hasil invoice media~n~masuk kas SANews.", FormatNumber(vault)));
            KTab_SetPageText(playerid, "Pilih WAIT untuk batalkan tagihan", false);
            KTab_SetAction(playerid, 0, "BATALKAN", 0xFDA4AFFF, (rows > 0));
            KTab_SetAction(playerid, 1, "REFRESH", 0xE2E8F0FF, true);
            KTab_SetAction(playerid, 2, "", 0xFFFFFFFF, false);
        }
    }
    return 1;
}

// ========================= PUBLIC MDT CALLBACKS (CALLED BY TABLET CORE) =========================

forward KajurMDT_Render(playerid);
public KajurMDT_Render(playerid)
{
    switch (gKTab_Mode[playerid]) {
        case KTAB_MODE_LSPD:  KMDT_Render_LSPD(playerid);
        case KTAB_MODE_MEDIC: KMDT_Render_Medic(playerid);
        case KTAB_MODE_GOV:   KMDT_Render_Gov(playerid);
        case KTAB_MODE_NEWS:  KMDT_Render_News(playerid);
    }
    return 1;
}

forward KajurMDT_OnRow(playerid, row);
public KajurMDT_OnRow(playerid, row)
{
    KajurMDT_Render(playerid);
    return 1;
}

// Helper: prompt nearby player selector before issuing faction billing!
static KMDT_PromptBillTarget(playerid, srcType, presetIdx, bool:isCustom)
{
    new ncnt = KMDT_ScanNearby(playerid, 8.5);
    if (ncnt < 1) {
        ShowKajurToast(playerid, TOAST_WARNING, "TIDAK ADA WARGA", "Tidak ada warga di dekatmu (radius 8.5m)!", 4000);
        return 0;
    }
    new list[512]; list[0] = EOS;
    for (new i = 0; i < ncnt; i++) {
        format(list, sizeof(list), "%s[ID:%d] %s\n", list, gMDT_NearCache[playerid][i], ReturnName(gMDT_NearCache[playerid][i], 0));
    }
    gMDT_BillSrcType[playerid] = srcType;
    gMDT_BillPresetIdx[playerid] = isCustom ? -1 : presetIdx;
    Dialog_Show(playerid, KMDTBillPickTarget, DIALOG_STYLE_LIST, "Pilih Warga Penerima Tagihan", list, "Pilih", "Batal");
    return 1;
}

forward KajurMDT_OnAct(playerid, actIdx);
public KajurMDT_OnAct(playerid, actIdx)
{
    new mode = gKTab_Mode[playerid];
    new tab = gKTab_Tab[playerid];
    new sr = gKTab_SelRow[playerid];

    // --- LSPD ACTIONS ---
    if (mode == KTAB_MODE_LSPD) {
        switch (tab) {
            case 0: { // DISPATCH
                if (actIdx == 0 && sr < gKTab_RowCount[playerid]) {
                    KajurDispatch_Claim(KDISP_POLICE, gKTab_RowID[playerid][sr], playerid);
                    KajurMDT_Render(playerid);
                } else if (actIdx == 1 && sr < gKTab_RowCount[playerid]) {
                    KajurDispatch_Clear(KDISP_POLICE, gKTab_RowID[playerid][sr]);
                    ShowKajurToast(playerid, TOAST_INFO, "DISPATCH SELESAI", "Panggilan 911 ditandai selesai.", 3000);
                    KajurMDT_Render(playerid);
                } else if (actIdx == 2) {
                    new str[768]; format(str, sizeof(str), "Unit / Petugas\tPangkat\tLokasi\n");
                    new cnt = 0;
                    foreach (new i : Player) {
                        if (IsPlayerConnected(i) && GetFactionType(i) == FACTION_POLICE && PlayerData[i][pOnDuty]) {
                            new Float:ux, Float:uy, Float:uz; GetPlayerPos(i, ux, uy, uz);
                            format(str, sizeof(str), "%s%s\t%s\t%s\n", str, ReturnName(i, 0), Faction_GetRank(i), GetLocation(ux, uy, uz));
                            cnt++;
                        }
                    }
                    if (!cnt) strcat(str, "-\tTidak ada unit On-Duty\t-\n");
                    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, "SAPD - Unit On-Duty", str, "Tutup", "");
                }
            }
            case 1: { // CITIZEN LOOKUP
                if (actIdx == 0) {
                    Dialog_Show(playerid, KMDT_LSPD_SearchCit, DIALOG_STYLE_INPUT, "SAPD MDT - Cari Warga (Online/Offline)",
                        WHITE"Masukkan ID Player atau Nama Karakter (sebagian/lengkap):", "Cari", "Batal");
                } else if (actIdx == 1) {
                    KMDT_ShowCitizenDossier(playerid, sr);
                } else if (actIdx == 2) {
                    Dialog_Show(playerid, KMDT_LSPD_AddReport, DIALOG_STYLE_INPUT,
                        sprintf("Buat Laporan Insiden - %s", gMDT_TargetName[playerid]),
                        WHITE"Format: "YELLOW"[Denda] [Menit Penjara] [Pasal / Kronologi]\n"GREY"Contoh: 500 15 Kepemilikan senjata ilegal di Idlewood",
                        "Simpan", "Batal");
                }
            }
            case 2: { // PLATE LOOKUP
                if (actIdx == 0) {
                    Dialog_Show(playerid, KMDT_LSPD_SearchPlate, DIALOG_STYLE_INPUT, "SAPD MDT - Lacak Plat Kendaraan",
                        WHITE"Masukkan Nomor Plat atau Vehicle ID (kosongkan untuk scan sekitar):", "Lacak", "Batal");
                } else if (actIdx == 1 && sr < gKTab_RowCount[playerid]) {
                    new ci = gKTab_RowID[playerid][sr];
                    if (ci >= 0 && VehicleData[ci][cOwner] > 0) {
                        new q[128], oname[24];
                        mysql_format(g_iHandle, q, sizeof(q), "SELECT `Character` FROM `characters` WHERE `ID` = %d LIMIT 1", VehicleData[ci][cOwner]);
                        new Cache:res = mysql_query(g_iHandle, q);
                        if (cache_num_rows() > 0) cache_get_value_name(0, "Character", oname, sizeof(oname));
                        cache_delete(res);
                        if (!isnull(oname) && KMDT_LoadCitizen(playerid, oname)) {
                            gKTab_Tab[playerid] = 1; gKTab_SelRow[playerid] = 0; KajurMDT_Render(playerid);
                        }
                    } else ShowKajurToast(playerid, TOAST_INFO, "KENDARAAN UMUM", "Kendaraan ini milik negara/rental (tidak berpemilik pribadi).", 3500);
                } else if (actIdx == 2) {
                    gMDT_PlateQuery[playerid][0] = EOS;
                    KajurMDT_Render(playerid);
                }
            }
            case 3: { // WARRANTS
                if (actIdx == 0) {
                    Dialog_Show(playerid, KMDT_LSPD_AddWarrant, DIALOG_STYLE_INPUT, "SAPD MDT - Tambah Warrant / Buronan",
                        WHITE"Format: "YELLOW"[ID/Nama Warga] [Alasan / Pasal Buronan]\n"GREY"Contoh: 0 Perampokan toko 24/7 Idlewood",
                        "Terbitkan", "Batal");
                } else if (actIdx == 1 && sr < gKTab_RowCount[playerid]) {
                    new wid = gKTab_RowID[playerid][sr];
                    new q[160], sus[24];
                    mysql_format(g_iHandle, q, sizeof(q), "SELECT `Suspect` FROM `warrants` WHERE `ID` = %d LIMIT 1", wid);
                    new Cache:res = mysql_query(g_iHandle, q);
                    if (cache_num_rows() > 0) cache_get_value_name(0, "Suspect", sus, sizeof(sus));
                    cache_delete(res);

                    mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `warrants` WHERE `ID` = %d", wid);
                    mysql_tquery(g_iHandle, q);

                    foreach (new i : Player) {
                        if (IsPlayerConnected(i) && !strcmp(ReturnName(i, 0), sus, true) && PlayerData[i][pWarrants] > 0) {
                            PlayerData[i][pWarrants]--;
                        }
                    }
                    ShowKajurToast(playerid, TOAST_SUCCESS, "WARRANT DICABUT", sprintf("Warrant #%d (%s) telah dihapus.", wid, sus), 3500);
                    KajurMDT_Render(playerid);
                } else if (actIdx == 2) {
                    new Cache:res = mysql_query(g_iHandle, "SELECT `id`, `suspect_name`, `officer_name`, `fine`, `jail_mins`, `charges` FROM `kajur_mdt_reports` ORDER BY `id` DESC LIMIT 12");
                    new rows = cache_num_rows(), str[1400];
                    format(str, sizeof(str), "ID\tTersangka\tPetugas\tDenda/Jail\tPasal\n");
                    for (new i = 0; i < rows; i++) {
                        new rid, fn, jm, sn[24], on[24], ch[64];
                        cache_get_value_name_int(i, "id", rid); cache_get_value_name_int(i, "fine", fn); cache_get_value_name_int(i, "jail_mins", jm);
                        cache_get_value_name(i, "suspect_name", sn, sizeof(sn)); cache_get_value_name(i, "officer_name", on, sizeof(on)); cache_get_value_name(i, "charges", ch, sizeof(ch));
                        format(str, sizeof(str), "%s#%d\t%s\t%s\t%s/%dm\t%.28s\n", str, rid, sn, on, FormatNumber(fn), jm, ch);
                    }
                    cache_delete(res);
                    if (!rows) strcat(str, "-\tBelum ada laporan\t-\t-\t-\n");
                    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, "SAPD - 12 Laporan Kriminal Terbaru", str, "Tutup", "");
                }
            }
            case 4: { // TILANG BILLING
                if (actIdx == 0) KMDT_PromptBillTarget(playerid, KBILL_SRC_LSPD, sr, false);
                else if (actIdx == 1) KMDT_PromptBillTarget(playerid, KBILL_SRC_LSPD, -1, true);
                else if (actIdx == 2) {
                    new q[224];
                    mysql_format(g_iHandle, q, sizeof(q), "SELECT `id`, `target_name`, `amount`, `status`, `reason` FROM `kajur_invoices` WHERE `source_type` = %d ORDER BY `id` DESC LIMIT 12", KBILL_SRC_LSPD);
                    new Cache:res = mysql_query(g_iHandle, q);
                    new rows = cache_num_rows(), str[1400];
                    format(str, sizeof(str), "ID\tWarga\tDenda\tStatus\tPasal\n");
                    for (new i = 0; i < rows; i++) {
                        new iid, amt, st, tn[24], rs[48];
                        cache_get_value_name_int(i, "id", iid); cache_get_value_name_int(i, "amount", amt); cache_get_value_name_int(i, "status", st);
                        cache_get_value_name(i, "target_name", tn, sizeof(tn)); cache_get_value_name(i, "reason", rs, sizeof(rs));
                        format(str, sizeof(str), "%s#%d\t%s\t%s\t%s\t%.26s\n", str, iid, tn, FormatNumber(amt), (st == 0) ? "UNPAID" : ((st == 2) ? "BANK" : "CASH"), rs);
                    }
                    cache_delete(res);
                    if (!rows) strcat(str, "-\tBelum ada tilang\t-\t-\t-\n");
                    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, "SAPD - Riwayat E-Tilang", str, "Tutup", "");
                }
            }
        }
        return 1;
    }

    // --- SAFD / MEDIC ACTIONS ---
    if (mode == KTAB_MODE_MEDIC) {
        switch (tab) {
            case 0: { // EMS DISPATCH
                if (actIdx == 0 && sr < gKTab_RowCount[playerid]) {
                    new rid = gKTab_RowID[playerid][sr];
                    if (rid >= 1000) {
                        new p = rid - 1000;
                        if (IsPlayerConnected(p)) {
                            new Float:ix, Float:iy, Float:iz; GetPlayerPos(p, ix, iy, iz);
                            SetPlayerCheckpoint(playerid, ix, iy, iz, 5.0);
                            ShowKajurToast(playerid, TOAST_SUCCESS, "GPS PASIEN AKTIF", sprintf("Rute dipasang ke %s (%s).", ReturnName(p, 0), GetLocation(ix, iy, iz)), 4500);
                        }
                    } else {
                        KajurDispatch_Claim(KDISP_MEDIC, rid, playerid);
                    }
                    KajurMDT_Render(playerid);
                } else if (actIdx == 1 && sr < gKTab_RowCount[playerid]) {
                    new rid = gKTab_RowID[playerid][sr];
                    if (rid < 1000) {
                        KajurDispatch_Clear(KDISP_MEDIC, rid);
                        ShowKajurToast(playerid, TOAST_INFO, "911 MEDIS SELESAI", "Panggilan medis ditandai selesai.", 3000);
                    }
                    KajurMDT_Render(playerid);
                } else if (actIdx == 2) KajurMDT_Render(playerid);
            }
            case 1: { // PATIENT SCANNER & RECORDS
                new tp = gMDT_TargetPID[playerid];
                if (tp == INVALID_PLAYER_ID || !IsPlayerConnected(tp)) return 1;
                if (actIdx == 0) {
                    Health_Show(playerid, tp);
                } else if (actIdx == 1) {
                    Dialog_Show(playerid, KMDT_Med_AddRec, DIALOG_STYLE_INPUT,
                        sprintf("Catat Rekam Medis - %s", ReturnName(tp, 0)),
                        WHITE"Format: "YELLOW"[Diagnosa] | [Tindakan / Obat]\n"GREY"Contoh: Luka Tembak Ringan | Jahit luka dan antibiotik",
                        "Simpan", "Batal");
                } else if (actIdx == 2) {
                    new exp = gettime() + (7 * 86400);
                    new q[320];
                    mysql_format(g_iHandle, q, sizeof(q),
                        "INSERT INTO `kajur_med_records` (`patient_char_id`, `patient_name`, `doctor_name`, `diagnosis`, `treatment`, `bill_amount`, `cert_expire`, `created_at`) \
                        VALUES (%d, '%e', '%e', 'Pemeriksaan Fisik Lengkap', 'Dinyatakan SEHAT JASMANI & ROHANI', 0, %d, %d)",
                        PlayerData[tp][pID], ReturnName(tp, 0), ReturnName(playerid, 0), exp, gettime()
                    );
                    mysql_tquery(g_iHandle, q);
                    ShowKajurToast(playerid, TOAST_SUCCESS, "SURAT SEHAT TERBIT", sprintf("Surat Sehat 7 hari diterbitkan untuk %s!", ReturnName(tp, 0)), 4500);
                    ShowKajurToast(tp, TOAST_SUCCESS, "SURAT KETERANGAN SEHAT", sprintf("Dr. %s menerbitkan Surat Sehat resmi (berlaku 7 hari)!", ReturnName(playerid, 0)), 5000);
                    KajurMDT_Render(playerid);
                }
            }
            case 2: { // EMS BILLING
                if (actIdx == 0) KMDT_PromptBillTarget(playerid, KBILL_SRC_MEDIC, sr, false);
                else if (actIdx == 1) KMDT_PromptBillTarget(playerid, KBILL_SRC_MEDIC, -1, true);
                else if (actIdx == 2) {
                    new Cache:res = mysql_query(g_iHandle, "SELECT `id`, `patient_name`, `doctor_name`, `diagnosis`, `treatment` FROM `kajur_med_records` ORDER BY `id` DESC LIMIT 12");
                    new rows = cache_num_rows(), str[1400];
                    format(str, sizeof(str), "ID\tPasien\tDokter\tDiagnosa\tTindakan\n");
                    for (new i = 0; i < rows; i++) {
                        new rid, pn[24], dn[24], dg[48], tr[48];
                        cache_get_value_name_int(i, "id", rid);
                        cache_get_value_name(i, "patient_name", pn, sizeof(pn)); cache_get_value_name(i, "doctor_name", dn, sizeof(dn));
                        cache_get_value_name(i, "diagnosis", dg, sizeof(dg)); cache_get_value_name(i, "treatment", tr, sizeof(tr));
                        format(str, sizeof(str), "%s#%d\t%s\t%s\t%.20s\t%.22s\n", str, rid, pn, dn, dg, tr);
                    }
                    cache_delete(res);
                    if (!rows) strcat(str, "-\tBelum ada rekam medis\t-\t-\t-\n");
                    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, "SAFD - 12 Rekam Medis Terbaru", str, "Tutup", "");
                }
            }
            case 3: { // KAS & LOG
                if (actIdx == 0 && sr < gKTab_RowCount[playerid]) {
                    KajurBill_Cancel(playerid, gKTab_RowID[playerid][sr]);
                    KajurMDT_Render(playerid);
                } else if (actIdx == 1) KajurMDT_Render(playerid);
            }
        }
        return 1;
    }

    // --- GOVERNMENT ACTIONS ---
    if (mode == KTAB_MODE_GOV) {
        switch (tab) {
            case 0: { // KOTA
                if (actIdx == 0) {
                    Dialog_Show(playerid, KMDT_Gov_Announce, DIALOG_STYLE_INPUT, "Government - Pengumuman Resmi Kota",
                        WHITE"Tulis isi pengumuman resmi Pemerintah untuk disiarkan ke seluruh warga:", "Siarkan", "Batal");
                } else if (actIdx == 1) {
                    new Cache:res = mysql_query(g_iHandle, "SELECT `id`, `actor_name`, `action_type`, `target_name`, `detail` FROM `kajur_gov_logs` ORDER BY `id` DESC LIMIT 12");
                    new rows = cache_num_rows(), str[1400];
                    format(str, sizeof(str), "ID\tPejabat\tAksi\tTarget\tDetail\n");
                    for (new i = 0; i < rows; i++) {
                        new rid, ac[24], tp[24], tg[24], dt[64];
                        cache_get_value_name_int(i, "id", rid);
                        cache_get_value_name(i, "actor_name", ac, sizeof(ac)); cache_get_value_name(i, "action_type", tp, sizeof(tp));
                        cache_get_value_name(i, "target_name", tg, sizeof(tg)); cache_get_value_name(i, "detail", dt, sizeof(dt));
                        format(str, sizeof(str), "%s#%d\t%s\t%s\t%s\t%.26s\n", str, rid, ac, tp, tg, dt);
                    }
                    cache_delete(res);
                    if (!rows) strcat(str, "-\tBelum ada log\t-\t-\t-\n");
                    Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, "Government - 12 Log Aktivitas", str, "Tutup", "");
                } else if (actIdx == 2) KajurMDT_Render(playerid);
            }
            case 1: { // LISENSI
                new tp = gMDT_TargetPID[playerid];
                if (actIdx == 2) { KajurMDT_Render(playerid); return 1; }
                if (tp == INVALID_PLAYER_ID || !IsPlayerConnected(tp)) return 1;
                if (actIdx == 0) {
                    if (PlayerData[playerid][pFactionRank] < 3 && AccountData[playerid][pAdmin] < 5)
                        return ShowKajurToast(playerid, TOAST_ERROR, "PANGKAT KURANG", "Minimal Rank 3 Government untuk menerbitkan lisensi!", 3500);
                    Dialog_Show(playerid, KMDT_Gov_GiveLic, DIALOG_STYLE_LIST,
                        sprintf("Terbitkan Lisensi (30 Hari) -> %s", ReturnName(tp, 0)),
                        "Business License ($500)\nWorkshop License ($500)\nFarm License ($400)\nDriving License ($200)\nLumber License ($250)\nTrucker License ($300)\nBoat License ($300)\nFlying License ($500)",
                        "Terbitkan", "Batal");
                } else if (actIdx == 1) {
                    if (PlayerData[playerid][pFactionRank] < 5 && AccountData[playerid][pAdmin] < 5)
                        return ShowKajurToast(playerid, TOAST_ERROR, "PANGKAT KURANG", "Minimal Rank 5 Government untuk mencabut lisensi!", 3500);
                    Dialog_Show(playerid, KMDT_Gov_RevokeLic, DIALOG_STYLE_LIST,
                        sprintf("Cabut Lisensi -> %s", ReturnName(tp, 0)),
                        "Business License\nWorkshop License\nFarm License\nDriving License\nLumber License\nTrucker License\nBoat License\nFlying License",
                        "Cabut", "Batal");
                }
            }
            case 2: { // PAJAK & SEGEL BISNIS
                if (sr >= gKTab_RowCount[playerid]) return 1;
                new b = gKTab_RowID[playerid][sr];
                if (b < 0 || !BusinessData[b][bizExists]) return 1;

                if (actIdx == 0) {
                    // Find online owner of this business
                    new ownerPid = INVALID_PLAYER_ID;
                    foreach (new i : Player) {
                        if (IsPlayerConnected(i) && PlayerData[i][pID] == BusinessData[b][bizOwner]) { ownerPid = i; break; }
                    }
                    if (ownerPid == INVALID_PLAYER_ID)
                        return ShowKajurToast(playerid, TOAST_WARNING, "PEMILIK OFFLINE", sprintf("Pemilik %s (%s) sedang offline.", BusinessData[b][bizName], BusinessData[b][bOwnerName]), 4000);
                    gMDT_BillTargetPID[playerid] = ownerPid;
                    gMDT_BillSrcType[playerid] = KBILL_SRC_GOV;
                    Dialog_Show(playerid, KMDTCustomBillInput, DIALOG_STYLE_INPUT,
                        sprintf("Tagih Pajak Bisnis -> %s", ReturnName(ownerPid, 0)),
                        WHITE"Masukkan nominal pajak dan keterangan:\n"YELLOW"Format: [Nominal] [Keterangan]\n"GREY"Contoh: 500 Pajak Restoran Bulanan",
                        "Kirim", "Batal");
                } else if (actIdx == 1) {
                    if (PlayerData[playerid][pFactionRank] < 5 && AccountData[playerid][pAdmin] < 5)
                        return ShowKajurToast(playerid, TOAST_ERROR, "PANGKAT KURANG", "Minimal Rank 5 Government untuk segel/buka segel bisnis!", 3500);
                    BusinessData[b][bizSeal] = !BusinessData[b][bizSeal];
                    Business_Save(b);
                    Business_Refresh(b);
                    KMDT_LogGov(playerid, BusinessData[b][bizSeal] ? "SEGEL_BIZ" : "BUKA_SEGEL", BusinessData[b][bOwnerName], BusinessData[b][bizName], 0);
                    ShowKajurToast(playerid, TOAST_SUCCESS, BusinessData[b][bizSeal] ? "BISNIS DISEGEL" : "SEGEL DIBUKA",
                        sprintf("Status %s berhasil diperbarui.", BusinessData[b][bizName]), 4000);
                    KajurMDT_Render(playerid);
                } else if (actIdx == 2) {
                    SetPlayerCheckpoint(playerid, BusinessData[b][bizPos][0], BusinessData[b][bizPos][1], BusinessData[b][bizPos][2], 4.0);
                    ShowKajurToast(playerid, TOAST_SUCCESS, "GPS BISNIS", sprintf("Rute dipasang ke %s.", BusinessData[b][bizName]), 3500);
                }
            }
            case 3: { // GOV BILLING
                if (actIdx == 0) KMDT_PromptBillTarget(playerid, KBILL_SRC_GOV, -1, true);
                else if (actIdx == 1 && sr < gKTab_RowCount[playerid]) {
                    KajurBill_Cancel(playerid, gKTab_RowID[playerid][sr]);
                    KajurMDT_Render(playerid);
                } else if (actIdx == 2) KajurMDT_Render(playerid);
            }
        }
        return 1;
    }

    // --- SANEWS ACTIONS ---
    if (mode == KTAB_MODE_NEWS) {
        switch (tab) {
            case 0, 4: {
                if (actIdx == 0) Dialog_Show(playerid, KMDT_News_Broadcast, DIALOG_STYLE_INPUT, "SANews - Breaking News", WHITE"Tulis berita breaking news untuk disiarkan ke seluruh kota:", "Siarkan", "Batal");
                else if (actIdx == 1) Dialog_Show(playerid, KMDT_News_VipAd, DIALOG_STYLE_INPUT, "SANews - Iklan Sponsor VIP", WHITE"Tulis teks iklan VIP klien:", "Siarkan", "Batal");
                else if (actIdx == 2) { gKTab_Tab[playerid] = 1; gKTab_SelRow[playerid] = 0; KajurMDT_Render(playerid); }
            }
            case 1: {
                if (actIdx == 0) KMDT_PromptBillTarget(playerid, KBILL_SRC_NEWS, sr, false);
                else if (actIdx == 1) KMDT_PromptBillTarget(playerid, KBILL_SRC_NEWS, -1, true);
                else if (actIdx == 2) { gKTab_Tab[playerid] = 2; gKTab_SelRow[playerid] = 0; KajurMDT_Render(playerid); }
            }
            case 2: {
                if (actIdx == 0 && sr < gKTab_RowCount[playerid]) {
                    KajurBill_Cancel(playerid, gKTab_RowID[playerid][sr]);
                    KajurMDT_Render(playerid);
                } else if (actIdx == 1) KajurMDT_Render(playerid);
            }
        }
    }
    return 1;
}

// ========================= CITIZEN DOSSIER DETAIL VIEWER (LSPD) =========================

static KMDT_ShowCitizenDossier(playerid, section)
{
    new str[1536]; str[0] = EOS;
    new cid = gMDT_TargetCharID[playerid];
    new pid = gMDT_TargetPID[playerid];

    switch (section) {
        case 0: { // Profile + 9 Licenses
            format(str, sizeof(str), "{39FF14}== PROFIL WARGA ==\n"WHITE"Nama: "YELLOW"%s "WHITE"(SA%06d)\nTelepon: "CYAN"#%d\n"WHITE"Status: %s\n",
                gMDT_TargetName[playerid], cid, gMDT_TargetPhone[playerid], gMDT_TargetOnline[playerid] ? GREEN"ONLINE" : GREY"OFFLINE");
            if (gMDT_TargetOnline[playerid] && IsPlayerConnected(pid)) {
                strcat(str, sprintf("\n{39FF14}== 9 LISENSI RESMI ==\n"WHITE"Driving: %s | Firearm: %s | Business: %s\nWorkshop: %s | Farm: %s | Boat: %s\nFlying: %s | Lumber: %s | Trucker: %s\n",
                    PlayerData[pid][pDrivingLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK",
                    PlayerData[pid][pFirearmLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK",
                    PlayerData[pid][pBusinessLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK",
                    PlayerData[pid][pWorkshopLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK",
                    PlayerData[pid][pFarmLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK",
                    PlayerData[pid][pBoatLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK",
                    PlayerData[pid][pFlyingLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK",
                    PlayerData[pid][pLumberLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK",
                    PlayerData[pid][pTruckerLicenseExpired] ? GREEN"AKTIF" : RED"TIDAK"
                ));
            }
            Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "SAPD MDT - Identitas & Lisensi", str, "Tutup", "");
        }
        case 1: { // Vehicles from MySQL (works Offline too!)
            new q[160];
            mysql_format(g_iHandle, q, sizeof(q), "SELECT `Model`, `Plate`, `Insurance`, `Impound` FROM `player_vehicles` WHERE `Owner` = %d LIMIT 15", cid);
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();
            format(str, sizeof(str), "Kendaraan\tPlat Nomor\tAsuransi\tStatus\n");
            for (new i = 0; i < rows; i++) {
                new mdl, ins, imp, plt[24];
                cache_get_value_name_int(i, "Model", mdl); cache_get_value_name_int(i, "Insurance", ins); cache_get_value_name_int(i, "Impound", imp);
                cache_get_value_name(i, "Plate", plt, sizeof(plt));
                format(str, sizeof(str), "%s%s\t%s\t%d\t%s\n", str, GetVehicleNameByModel(mdl), plt, ins, (imp != -1) ? "IMPOUND" : "AKTIF");
            }
            cache_delete(res);
            if (!rows) strcat(str, "Tidak ada kendaraan terdaftar\t-\t-\t-\n");
            Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, sprintf("Kendaraan - %s", gMDT_TargetName[playerid]), str, "Tutup", "");
        }
        case 2: { // Active Warrants
            new q[192];
            mysql_format(g_iHandle, q, sizeof(q), "SELECT `ID`, `Username`, `Date`, `Description` FROM `warrants` WHERE `Suspect` = '%e' ORDER BY `ID` DESC LIMIT 12", gMDT_TargetName[playerid]);
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();
            format(str, sizeof(str), "ID\tPetugas\tTanggal\tPasal\n");
            for (new i = 0; i < rows; i++) {
                new wid, off[24], dt[36], dsc[96];
                cache_get_value_name_int(i, "ID", wid); cache_get_value_name(i, "Username", off, sizeof(off));
                cache_get_value_name(i, "Date", dt, sizeof(dt)); cache_get_value_name(i, "Description", dsc, sizeof(dsc));
                format(str, sizeof(str), "%s#%d\t%s\t%s\t%.32s\n", str, wid, off, dt, dsc);
            }
            cache_delete(res);
            if (!rows) strcat(str, "-\tBersih (Tidak ada warrant)\t-\t-\n");
            Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, sprintf("Warrants - %s", gMDT_TargetName[playerid]), str, "Tutup", "");
        }
        case 3: { // Incident / Arrest Reports
            new q[192];
            mysql_format(g_iHandle, q, sizeof(q), "SELECT `id`, `officer_name`, `fine`, `jail_mins`, `charges` FROM `kajur_mdt_reports` WHERE `suspect_name` = '%e' ORDER BY `id` DESC LIMIT 12", gMDT_TargetName[playerid]);
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();
            format(str, sizeof(str), "ID\tPetugas\tDenda/Jail\tPasal / Kronologi\n");
            for (new i = 0; i < rows; i++) {
                new rid, fn, jm, off[24], ch[96];
                cache_get_value_name_int(i, "id", rid); cache_get_value_name_int(i, "fine", fn); cache_get_value_name_int(i, "jail_mins", jm);
                cache_get_value_name(i, "officer_name", off, sizeof(off)); cache_get_value_name(i, "charges", ch, sizeof(ch));
                format(str, sizeof(str), "%s#%d\t%s\t%s / %dm\t%.32s\n", str, rid, off, FormatNumber(fn), jm, ch);
            }
            cache_delete(res);
            if (!rows) strcat(str, "-\tCatatan kriminal bersih\t-\t-\n");
            Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, sprintf("Riwayat Kriminal - %s", gMDT_TargetName[playerid]), str, "Tutup", "");
        }
        case 4: { // Unpaid Invoices
            new q[192];
            mysql_format(g_iHandle, q, sizeof(q), "SELECT `id`, `source_name`, `amount`, `reason` FROM `kajur_invoices` WHERE `target_char_id` = %d AND `status` = 0 ORDER BY `id` DESC LIMIT 12", cid);
            new Cache:res = mysql_query(g_iHandle, q);
            new rows = cache_num_rows();
            format(str, sizeof(str), "ID\tLembaga\tNominal\tKeterangan\n");
            for (new i = 0; i < rows; i++) {
                new iid, amt, sn[32], rsn[64];
                cache_get_value_name_int(i, "id", iid); cache_get_value_name_int(i, "amount", amt);
                cache_get_value_name(i, "source_name", sn, sizeof(sn)); cache_get_value_name(i, "reason", rsn, sizeof(rsn));
                format(str, sizeof(str), "%s#%d\t%s\t%s\t%.30s\n", str, iid, sn, FormatNumber(amt), rsn);
            }
            cache_delete(res);
            if (!rows) strcat(str, "-\tTidak ada tunggakan tagihan\t-\t-\n");
            Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_TABLIST_HEADERS, sprintf("Tagihan Unpaid - %s", gMDT_TargetName[playerid]), str, "Tutup", "");
        }
    }
    return 1;
}

// ========================= MDT MODAL DIALOG HANDLERS =========================

Dialog:KMDTBillPickTarget(playerid, response, listitem, inputtext[])
{
    if (!response || listitem < 0 || listitem >= gMDT_NearCnt[playerid]) return 1;
    new targetid = gMDT_NearCache[playerid][listitem];
    if (!IsPlayerConnected(targetid)) return 1;

    gMDT_BillTargetPID[playerid] = targetid;
    new srcType = gMDT_BillSrcType[playerid];
    new preset = gMDT_BillPresetIdx[playerid];

    if (preset == -1) {
        Dialog_Show(playerid, KMDTCustomBillInput, DIALOG_STYLE_INPUT,
            sprintf("Tagihan Custom -> %s", ReturnName(targetid, 0)),
            WHITE"Masukkan nominal dan alasan/pasal tagihan:\n"YELLOW"Format: [Nominal] [Keterangan]",
            "Kirim", "Batal");
        return 1;
    }

    new facSql, facName[36];
    KMDT_GetFactionVault(playerid, facSql, facName, sizeof(facName));

    if (srcType == KBILL_SRC_LSPD && preset >= 0 && preset < 5) {
        static const pdPresets[5][36] = { "Melanggar Lampu Merah", "Melebihi Batas Kecepatan", "Parkir Ilegal / Sembarangan", "Berkendara Tanpa SIM / STNK", "Pelanggaran Berat / Melawan" };
        static const pdFees[5] = { 100, 150, 75, 250, 500 };
        KajurBill_Create(playerid, targetid, KBILL_SRC_LSPD, facSql, facName, pdFees[preset], pdPresets[preset]);
    } else if (srcType == KBILL_SRC_MEDIC && preset >= 0 && preset < 5) {
        static const medPresets[5][36] = { "Pertolongan Pertama / P3K", "Evakuasi & Layanan Ambulans", "Operasi / Perawatan Rawat Inap", "Tebus Resep Obat & Vitamin", "Surat Keterangan Sehat (7 Hari)" };
        static const medFees[5] = { 75, 150, 350, 100, 200 };
        KajurBill_Create(playerid, targetid, KBILL_SRC_MEDIC, facSql, facName, medFees[preset], medPresets[preset]);
    } else if (srcType == KBILL_SRC_NEWS && preset >= 0 && preset < 4) {
        static const nwPresets[4][32] = { "Iklan Prioritas Kota", "Liputan Event Resmi", "Sponsor Bisnis Harian", "Wawancara Eksklusif" };
        static const nwFees[4] = { 150, 500, 1000, 300 };
        KajurBill_Create(playerid, targetid, KBILL_SRC_NEWS, facSql, facName, nwFees[preset], nwPresets[preset]);
    }
    return 1;
}

Dialog:KMDTCustomBillInput(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new targetid = gMDT_BillTargetPID[playerid];
    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return ShowKajurToast(playerid, TOAST_ERROR, "TARGET OFFLINE", "Warga tidak ditemukan.", 3500);

    new amt, reason[80];
    if (sscanf(inputtext, "ds[80]", amt, reason))
        return ShowKajurToast(playerid, TOAST_ERROR, "FORMAT SALAH", "Format: [Nominal] [Keterangan]", 3500);

    new facSql, facName[36];
    KMDT_GetFactionVault(playerid, facSql, facName, sizeof(facName));
    KajurBill_Create(playerid, targetid, gMDT_BillSrcType[playerid], facSql, facName, amt, reason);
    return 1;
}

Dialog:KMDT_LSPD_SearchCit(playerid, response, listitem, inputtext[])
{
    if (!response || isnull(inputtext)) return 1;
    KMDT_LoadCitizen(playerid, inputtext);
    return 1;
}

Dialog:KMDT_LSPD_SearchPlate(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    KajurTab_SanitizeTD(inputtext, gMDT_PlateQuery[playerid], 24);
    if (!strcmp(gMDT_PlateQuery[playerid], "-", true)) gMDT_PlateQuery[playerid][0] = EOS;
    gKTab_SelRow[playerid] = 0;
    return 1;
}

Dialog:KMDT_LSPD_AddReport(playerid, response, listitem, inputtext[])
{
    if (!response || gMDT_TargetCharID[playerid] <= 0) return 1;
    new fine, jmins, charges[140];
    if (sscanf(inputtext, "dds[140]", fine, jmins, charges))
        return ShowKajurToast(playerid, TOAST_ERROR, "FORMAT SALAH", "Format: [Denda] [Menit Penjara] [Pasal / Kronologi]", 4000);
    if (fine < 0 || fine > 50000 || jmins < 0 || jmins > 360)
        return ShowKajurToast(playerid, TOAST_ERROR, "NILAI INVALID", "Denda 0-50000 dan Penjara 0-360 menit.", 3500);

    new q[420];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_mdt_reports` (`suspect_char_id`, `suspect_name`, `officer_name`, `title`, `charges`, `fine`, `jail_mins`, `created_at`) \
        VALUES (%d, '%e', '%e', 'Laporan Insiden SAPD', '%e', %d, %d, %d)",
        gMDT_TargetCharID[playerid], gMDT_TargetName[playerid], ReturnName(playerid, 0), charges, fine, jmins, gettime()
    );
    mysql_tquery(g_iHandle, q);
    ShowKajurToast(playerid, TOAST_SUCCESS, "LAPORAN TERSIMPAN", sprintf("Laporan kriminal untuk %s dicatat di MDT SAPD.", gMDT_TargetName[playerid]), 4000);
    return 1;
}

Dialog:KMDT_LSPD_AddWarrant(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new targetid, desc[120];
    if (sscanf(inputtext, "us[120]", targetid, desc))
        return ShowKajurToast(playerid, TOAST_ERROR, "FORMAT SALAH", "Format: [ID/Nama Warga Online] [Pasal Buronan]", 3500);
    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return ShowKajurToast(playerid, TOAST_ERROR, "WARGA OFFLINE", "Target harus online untuk ditambahkan warrant.", 3500);

    PlayerData[targetid][pWarrants]++;
    AddWarrant(targetid, playerid, desc);
    if (PlayerData[playerid][pFaction] != -1) {
        foreach (new i : Player) {
            if (IsPlayerConnected(i) && PlayerData[i][pFaction] == PlayerData[playerid][pFaction]) {
                SendClientMessageEx(i, COLOR_RADIO, "MDT WARRANT: %s menerbitkan buronan untuk %s (%s).", ReturnName(playerid, 0), ReturnName(targetid, 0), desc);
            }
        }
    }
    ShowKajurToast(playerid, TOAST_SUCCESS, "WARRANT TERBIT", sprintf("%s ditambahkan ke Daftar Buronan SAPD.", ReturnName(targetid, 0)), 4000);
    return 1;
}

Dialog:KMDT_Med_AddRec(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new tp = gMDT_TargetPID[playerid];
    if (tp == INVALID_PLAYER_ID || !IsPlayerConnected(tp)) return 1;

    new diag[80], treat[120];
    new sep = strfind(inputtext, "|");
    if (sep > 0) {
        strmid(diag, inputtext, 0, (sep < 79) ? sep : 79);
        strmid(treat, inputtext, sep + 1, strlen(inputtext));
    } else {
        format(diag, sizeof(diag), "%s", inputtext);
        format(treat, sizeof(treat), "Perawatan medis standar SAFD");
    }

    new q[420];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_med_records` (`patient_char_id`, `patient_name`, `doctor_name`, `diagnosis`, `treatment`, `bill_amount`, `cert_expire`, `created_at`) \
        VALUES (%d, '%e', '%e', '%e', '%e', 0, 0, %d)",
        PlayerData[tp][pID], ReturnName(tp, 0), ReturnName(playerid, 0), diag, treat, gettime()
    );
    mysql_tquery(g_iHandle, q);
    ShowKajurToast(playerid, TOAST_SUCCESS, "REKAM MEDIS DISIMPAN", sprintf("Rekam medis %s berhasil disimpan di MDT SAFD.", ReturnName(tp, 0)), 4000);
    return 1;
}

Dialog:KMDT_Gov_Announce(playerid, response, listitem, inputtext[])
{
    if (!response || strlen(inputtext) < 5) return 1;
    SendClientMessageToAllEx(COLOR_DEPARTMENT, "[PEMERINTAH KOTA GREEN LINE] "WHITE"%s "YELLOW"(Pejabat: %s)", inputtext, ReturnName(playerid, 0));
    foreach (new i : Player) {
        if (IsPlayerConnected(i)) ShowKajurToast(i, TOAST_INFO, "PENGUMUMAN PEMERINTAH", inputtext, 6000);
    }
    KMDT_LogGov(playerid, "SIARAN_GOV", "Seluruh Kota", inputtext, 0);
    return 1;
}

Dialog:KMDT_Gov_GiveLic(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new tp = gMDT_TargetPID[playerid];
    if (tp == INVALID_PLAYER_ID || !IsPlayerConnected(tp)) return 1;

    static const licNames[8][24] = { "Business License", "Workshop License", "Farm License", "Driving License", "Lumber License", "Trucker License", "Boat License", "Flying License" };
    static const licFees[8] = { 500, 500, 400, 200, 250, 300, 300, 500 };
    if (listitem < 0 || listitem >= 8) return 1;

    new exp = gettime() + (30 * 86400);
    switch (listitem) {
        case 0: { PlayerData[tp][pBusinessLicense] = 1; PlayerData[tp][pBusinessLicenseExpired] = exp; }
        case 1: { PlayerData[tp][pWorkshopLicense] = 1; PlayerData[tp][pWorkshopLicenseExpired] = exp; }
        case 2: { PlayerData[tp][pFarmLicense] = 1;     PlayerData[tp][pFarmLicenseExpired] = exp; }
        case 3: { PlayerData[tp][pDrivingLicense] = 1;  PlayerData[tp][pDrivingLicenseExpired] = exp; }
        case 4: { PlayerData[tp][pLumberLicense] = 1;   PlayerData[tp][pLumberLicenseExpired] = exp; }
        case 5: { PlayerData[tp][pTruckerLicense] = 1;  PlayerData[tp][pTruckerLicenseExpired] = exp; }
        case 6: { PlayerData[tp][pBoatLicense] = 1;     PlayerData[tp][pBoatLicenseExpired] = exp; }
        case 7: { PlayerData[tp][pFlyingLicense] = 1;   PlayerData[tp][pFlyingLicenseExpired] = exp; }
    }

    new facSql, facName[36];
    KMDT_GetFactionVault(playerid, facSql, facName, sizeof(facName));
    KajurBill_Create(playerid, tp, KBILL_SRC_GOV, facSql, facName, licFees[listitem], sprintf("Biaya Administrasi %s (30 Hari)", licNames[listitem]));
    KMDT_LogGov(playerid, "TERBIT_LISENSI", ReturnName(tp, 0), licNames[listitem], licFees[listitem]);
    ShowKajurToast(tp, TOAST_SUCCESS, "LISENSI TERBIT", sprintf("%s kamu aktif selama 30 hari!", licNames[listitem]), 4500);
    return 1;
}

Dialog:KMDT_Gov_RevokeLic(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new tp = gMDT_TargetPID[playerid];
    if (tp == INVALID_PLAYER_ID || !IsPlayerConnected(tp)) return 1;

    static const licNames[8][24] = { "Business License", "Workshop License", "Farm License", "Driving License", "Lumber License", "Trucker License", "Boat License", "Flying License" };
    if (listitem < 0 || listitem >= 8) return 1;

    switch (listitem) {
        case 0: { PlayerData[tp][pBusinessLicense] = 0; PlayerData[tp][pBusinessLicenseExpired] = 0; }
        case 1: { PlayerData[tp][pWorkshopLicense] = 0; PlayerData[tp][pWorkshopLicenseExpired] = 0; }
        case 2: { PlayerData[tp][pFarmLicense] = 0;     PlayerData[tp][pFarmLicenseExpired] = 0; }
        case 3: { PlayerData[tp][pDrivingLicense] = 0;  PlayerData[tp][pDrivingLicenseExpired] = 0; }
        case 4: { PlayerData[tp][pLumberLicense] = 0;   PlayerData[tp][pLumberLicenseExpired] = 0; }
        case 5: { PlayerData[tp][pTruckerLicense] = 0;  PlayerData[tp][pTruckerLicenseExpired] = 0; }
        case 6: { PlayerData[tp][pBoatLicense] = 0;     PlayerData[tp][pBoatLicenseExpired] = 0; }
        case 7: { PlayerData[tp][pFlyingLicense] = 0;   PlayerData[tp][pFlyingLicenseExpired] = 0; }
    }
    KMDT_LogGov(playerid, "CABUT_LISENSI", ReturnName(tp, 0), licNames[listitem], 0);
    ShowKajurToast(playerid, TOAST_WARNING, "LISENSI DICABUT", sprintf("%s milik %s telah dicabut.", licNames[listitem], ReturnName(tp, 0)), 4000);
    ShowKajurToast(tp, TOAST_ERROR, "LISENSI DICABUT", sprintf("%s kamu dicabut oleh Pemerintah (%s).", licNames[listitem], ReturnName(playerid, 0)), 5000);
    return 1;
}

Dialog:KMDT_News_Broadcast(playerid, response, listitem, inputtext[])
{
    if (!response || strlen(inputtext) < 5) return 1;
    SendClientMessageToAllEx(0xC084FCFF, "[SANEWS BREAKING] "WHITE"%s "GREY"(Reporter: %s)", inputtext, ReturnName(playerid, 0));
    ShowKajurToast(playerid, TOAST_SUCCESS, "SIARAN TERKIRIM", "Breaking News telah disiarkan ke seluruh kota!", 4000);
    return 1;
}

Dialog:KMDT_News_VipAd(playerid, response, listitem, inputtext[])
{
    if (!response || strlen(inputtext) < 5) return 1;
    SendClientMessageToAllEx(COLOR_GREEN, "[SANEWS IKLAN VIP] "WHITE"%s "YELLOW"[Disiarkan oleh %s]", inputtext, ReturnName(playerid, 0));
    ShowKajurToast(playerid, TOAST_SUCCESS, "IKLAN VIP TERBIT", "Iklan VIP telah disiarkan ke seluruh kota!", 4000);
    return 1;
}

#include <YSI/y_hooks>

hook OnPlayerConnect(playerid)
{
    gMDT_TargetName[playerid][0] = EOS;
    gMDT_TargetCharID[playerid] = 0;
    gMDT_TargetPID[playerid] = INVALID_PLAYER_ID;
    gMDT_TargetSkin[playerid] = 299;
    gMDT_TargetOnline[playerid] = false;
    gMDT_PlateQuery[playerid][0] = EOS;
    gMDT_NearCnt[playerid] = 0;
    gMDT_BillTargetPID[playerid] = INVALID_PLAYER_ID;
    return 1;
}
