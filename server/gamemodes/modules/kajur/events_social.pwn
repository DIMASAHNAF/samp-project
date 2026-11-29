/*==============================================================================
    Kajur Roleplay - Tarik Tambang, Couple/Gift, Quake/Snow & Compensation Vouchers
    (Adapted & modernized from HAPPY V2 ACNL -> Kajur Midnight-Navy & Sky-Blue UI)
    Developer: hotwill
    Module: modules/kajur/events_social.pwn

    Features:
      - #5 Event Tarik Tambang 1v1 - 5v5 (/tariktambang, /jointarik, /stoptarik):
           * Real-time Red vs Sky-Blue Tug-of-War Bar TextDraw + 150ms anti-macro guard!
      - #7 Sistem Pasangan / Couple & Gift (/lamar, /pasangan, /terimalamar):
           * MySQL `kajur_couples`, Love Meter (Lv 1-10 rises near partner), Gift & Hug!
      - #8 Event Gempa Bumi (/gempa) & Efek Salju Musiman (/salju):
           * Atmospheric server earthquake shake + winter snow particle toggle!
      - #16 Voucher Kompensasi / Redeem Event (/buatvoucher, /redeem):
           * Timed redemption codes with 1-claim-per-character DB lock (anti-farm)!
==============================================================================*/

#if defined _KAJUR_EVTSOC_INC
    #endinput
#endif
#define _KAJUR_EVTSOC_INC

#define KES_MAX_PTD         32

// --- #5 TARIK TAMBANG EVENT ---
static bool:gKTug_Open = false;
static bool:gKTug_Running = false;
static gKTug_MaxPerTeam = 3;
static gKTug_Prize = 250;
static Float:gKTug_Balance = 0.0; // -100 (Red wins) .. +100 (Blue wins)
static gKTug_TimeLeft = 0;
static gKTug_Team[MAX_PLAYERS] = {0, ...}; // 0=none, 1=Red, 2=Blue
static gKTug_LastMash[MAX_PLAYERS] = {0, ...};
static PlayerText:gKTug_TD[MAX_PLAYERS][5];

// --- #7 COUPLE / RELATION ---
static gKCpl_OfferFrom[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static bool:gKCpl_UIOpen[MAX_PLAYERS] = {false, ...};
static gKCpl_OpenTick[MAX_PLAYERS] = {0, ...};
static PlayerText:gKCpl_TD[MAX_PLAYERS][KES_MAX_PTD];
static gKCpl_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKCpl_BtnClose[MAX_PLAYERS];
static PlayerText:gKCpl_BtnAct[MAX_PLAYERS][3];

// --- #8 EARTHQUAKE & SNOW ---
static gKQuake_Remain = 0;
static bool:gKSnow_Global = false;
static bool:gKSnow_Player[MAX_PLAYERS] = {false, ...};
static gKSnow_Obj[MAX_PLAYERS] = {INVALID_OBJECT_ID, ...};

static gKES_Timer = -1;

// ========================= #5 TARIK TAMBANG HUD =========================

static KTug_HideHUD(playerid)
{
    for (new i = 0; i < 5; i++) {
        if (gKTug_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKTug_TD[playerid][i]);
            gKTug_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    return 1;
}

static KTug_UpdateHUD(playerid)
{
    if (gKTug_Team[playerid] == 0 || !gKTug_Running) { KTug_HideHUD(playerid); return 0; }
    if (gKTug_TD[playerid][0] == PlayerText:INVALID_TEXT_DRAW) {
        gKTug_TD[playerid][0] = CreatePlayerTextDraw(playerid, 190.0, 358.0, "LD_SPAC:white");
        PlayerTextDrawFont(playerid, gKTug_TD[playerid][0], 4);
        PlayerTextDrawTextSize(playerid, gKTug_TD[playerid][0], 260.0, 44.0);
        PlayerTextDrawColor(playerid, gKTug_TD[playerid][0], 0x07120BE2);

        gKTug_TD[playerid][1] = CreatePlayerTextDraw(playerid, 200.0, 380.0, "LD_SPAC:white");
        PlayerTextDrawFont(playerid, gKTug_TD[playerid][1], 4);
        PlayerTextDrawTextSize(playerid, gKTug_TD[playerid][1], 240.0, 14.0);
        PlayerTextDrawColor(playerid, gKTug_TD[playerid][1], 0x22E617FF); // Blue side fill

        gKTug_TD[playerid][2] = CreatePlayerTextDraw(playerid, 200.0, 380.0, "LD_SPAC:white");
        PlayerTextDrawFont(playerid, gKTug_TD[playerid][2], 4);
        PlayerTextDrawTextSize(playerid, gKTug_TD[playerid][2], 120.0, 14.0);
        PlayerTextDrawColor(playerid, gKTug_TD[playerid][2], 0xEF4444FF); // Red side fill

        gKTug_TD[playerid][3] = CreatePlayerTextDraw(playerid, 320.0, 362.0, "TARIK TAMBANG - TEKAN [SPASI] CEPAT!");
        PlayerTextDrawFont(playerid, gKTug_TD[playerid][3], 2);
        PlayerTextDrawLetterSize(playerid, gKTug_TD[playerid][3], 0.145, 0.78);
        PlayerTextDrawAlignment(playerid, gKTug_TD[playerid][3], 2);
        PlayerTextDrawColor(playerid, gKTug_TD[playerid][3], 0xF8FAFCFF);
        PlayerTextDrawSetOutline(playerid, gKTug_TD[playerid][3], 0);
        PlayerTextDrawSetShadow(playerid, gKTug_TD[playerid][3], 0);

        gKTug_TD[playerid][4] = CreatePlayerTextDraw(playerid, 319.0, 378.0, "LD_SPAC:white");
        PlayerTextDrawFont(playerid, gKTug_TD[playerid][4], 4);
        PlayerTextDrawTextSize(playerid, gKTug_TD[playerid][4], 2.0, 18.0);
        PlayerTextDrawColor(playerid, gKTug_TD[playerid][4], 0xFFFFFFFF);
    }

    // Balance: -100 (Red 240px) .. 0 (120px) .. +100 (Red 0px)
    new Float:redW = ((100.0 - gKTug_Balance) / 200.0) * 240.0;
    if (redW < 4.0) redW = 4.0;
    if (redW > 236.0) redW = 236.0;
    PlayerTextDrawTextSize(playerid, gKTug_TD[playerid][2], redW, 14.0);
    PlayerTextDrawSetString(playerid, gKTug_TD[playerid][3],
        sprintf("TARIK TAMBANG (%d DTK) - TEKAN [SPASI] (%s)", gKTug_TimeLeft, (gKTug_Team[playerid] == 1) ? "~r~MERAH" : "~g~~h~BIRU"));

    for (new i = 0; i < 5; i++) PlayerTextDrawShow(playerid, gKTug_TD[playerid][i]);
    return 1;
}

static KTug_Finish(winTeam)
{
    gKTug_Open = false;
    gKTug_Running = false;
    foreach (new p : Player) {
        if (!IsPlayerConnected(p)) continue;
        if (gKTug_Team[p] != 0) {
            KTug_HideHUD(p);
            ClearAnimations(p, 1);
            if (gKTug_Team[p] == winTeam) {
                GiveMoney(p, gKTug_Prize);
                CallLocalFunction("KajurPass_AddXP", "dds", p, 35, "Juara Tarik Tambang");
                ShowKajurToast(p, TOAST_SUCCESS, "MENANG TARIK TAMBANG!", sprintf("Tim kamu menang! Hadiah +%s!", FormatNumber(gKTug_Prize)), 5000);
            } else if (winTeam > 0) {
                ShowKajurToast(p, TOAST_INFO, "TARIK TAMBANG SELESAI", "Tetap semangat di event berikutnya!", 4000);
            }
            gKTug_Team[p] = 0;
        }
    }
    if (winTeam > 0) {
        SendClientMessageToAllEx(X11_LIGHTBLUE, "[EVENT TARIK TAMBANG] %s "WHITE"memenangkan pertandingan Tarik Tambang! Hadiah "GREEN"%s/orang!",
            (winTeam == 1) ? (RED"TIM MERAH") : (CYAN"TIM BIRU"), FormatNumber(gKTug_Prize));
    }
    return 1;
}

// ========================= #7 COUPLE CARD TEXTDRAW =========================

static PlayerText:KCpl_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKCpl_TDCount[playerid] >= KES_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, tex);
    PlayerTextDrawFont(playerid, td, 4);
    PlayerTextDrawTextSize(playerid, td, w, h);
    PlayerTextDrawAlignment(playerid, td, 1);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 255);
    PlayerTextDrawSetProportional(playerid, td, 1);
    PlayerTextDrawSetSelectable(playerid, td, sel ? 1 : 0);
    gKCpl_TD[playerid][gKCpl_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KCpl_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKCpl_TDCount[playerid] >= KES_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKCpl_TD[playerid][gKCpl_TDCount[playerid]++] = td;
    return td;
}

KajurEvtSoc_CloseUI(playerid, bool:cancelSel = true)
{
    if (!gKCpl_UIOpen[playerid]) return 0;
    for (new i = 0; i < gKCpl_TDCount[playerid]; i++) {
        if (gKCpl_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKCpl_TD[playerid][i]);
            gKCpl_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKCpl_TDCount[playerid] = 0;
    gKCpl_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 3; i++) gKCpl_BtnAct[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKCpl_UIOpen[playerid] = false;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KCpl_GetPartnerInfo(playerid, &partnerCid, partnerName[], maxLen, &loveXP)
{
    partnerCid = 0; loveXP = 0; partnerName[0] = EOS;
    new myCid = PlayerData[playerid][pID];
    new q[220];
    mysql_format(g_iHandle, q, sizeof(q),
        "SELECT `char_a`, `name_a`, `char_b`, `name_b`, `love_xp` FROM `kajur_couples` WHERE `char_a` = %d OR `char_b` = %d LIMIT 1", myCid, myCid);
    new Cache:r = mysql_query(g_iHandle, q);
    if (cache_num_rows() == 0) { cache_delete(r); return 0; }
    new ca, cb, na[24], nb[24];
    cache_get_value_name_int(0, "char_a", ca);
    cache_get_value_name_int(0, "char_b", cb);
    cache_get_value_name(0, "name_a", na, sizeof(na));
    cache_get_value_name(0, "name_b", nb, sizeof(nb));
    cache_get_value_name_int(0, "love_xp", loveXP);
    cache_delete(r);

    if (ca == myCid) { partnerCid = cb; format(partnerName, maxLen, "%s", nb); }
    else { partnerCid = ca; format(partnerName, maxLen, "%s", na); }
    return 1;
}

static KCpl_RenderCard(playerid)
{
    KajurEvtSoc_CloseUI(playerid, false);
    new pCid, pName[24], loveXP;
    if (!KCpl_GetPartnerInfo(playerid, pCid, pName, sizeof(pName), loveXP)) {
        ShowKajurToast(playerid, TOAST_INFO, "BELUM BERPASANGAN", "Kamu masih single! Ketik /lamar [ID] dekat warga yang kamu suka.", 4500);
        return 0;
    }

    gKCpl_UIOpen[playerid] = true;
    KajurUI_SetModalBusy(playerid, true);
    gKCpl_OpenTick[playerid] = GetTickCount();

    new loveLvl = 1 + (loveXP / 100);
    if (loveLvl > 10) loveLvl = 10;
    new Float:barW = (float(loveXP % 100) / 100.0) * 236.0;
    if (barW < 8.0) barW = 8.0;

    KCpl_AddSprite(playerid, 190.0, 140.0, 260.0, 174.0, "LD_SPAC:white", 0x07120BEA);
    KCpl_AddSprite(playerid, 190.0, 140.0, 260.0,  24.0, "LD_SPAC:white", 0x3B0E26F2);
    KCpl_AddSprite(playerid, 190.0, 140.0, 260.0,   2.0, "LD_SPAC:white", 0xF43F5EFF);
    KCpl_AddText(playerid, 200.0, 146.5, "GL COUPLE - STATUS PASANGAN", 2, 0.145, 0.80, 1, 0xF8FAFCFF);

    gKCpl_BtnClose[playerid] = KCpl_AddSprite(playerid, 428.0, 144.0, 16.0, 15.0, "LD_SPAC:white", 0xDC2626FF, true);
    KCpl_AddText(playerid, 436.0, 146.0, "X", 2, 0.14, 0.80, 2, 0xFFFFFFFF);

    KCpl_AddText(playerid, 202.0, 174.0, sprintf("PASANGAN: ~r~%s  ~w~(Level Kemesraan: %d/10)", pName, loveLvl), 1, 0.16, 0.84, 1, 0xF8FAFCFF);
    KCpl_AddText(playerid, 202.0, 194.0, sprintf("LOVE METER: %d XP (Naik otomatis saat berdekatan!)", loveXP), 1, 0.135, 0.70, 1, 0xFDA4AFFF);

    KCpl_AddSprite(playerid, 202.0, 212.0, 236.0, 10.0, "LD_SPAC:white", 0x12261AFF);
    KCpl_AddSprite(playerid, 202.0, 212.0, barW,  10.0, "LD_SPAC:white", 0xF43F5EFF);

    gKCpl_BtnAct[playerid][0] = KCpl_AddSprite(playerid, 202.0, 240.0, 114.0, 26.0, "LD_SPAC:white", 0xE11D48FF, true);
    KCpl_AddText(playerid, 259.0, 248.0, "KIRIM HADIAH ($100)", 2, 0.115, 0.64, 2, 0xFFFFFFFF);

    gKCpl_BtnAct[playerid][1] = KCpl_AddSprite(playerid, 324.0, 240.0, 114.0, 26.0, "LD_SPAC:white", 0x16B81AFF, true);
    KCpl_AddText(playerid, 381.0, 248.0, "PELUK PASANGAN", 2, 0.115, 0.64, 2, 0xFFFFFFFF);

    gKCpl_BtnAct[playerid][2] = KCpl_AddSprite(playerid, 202.0, 274.0, 236.0, 24.0, "LD_SPAC:white", 0x1E3A29FF, true);
    KCpl_AddText(playerid, 320.0, 281.0, "AKHIRI HUBUNGAN (PUTUS)", 2, 0.115, 0.64, 2, 0xFDA4AFFF);

    for (new i = 0; i < gKCpl_TDCount[playerid]; i++) PlayerTextDrawShow(playerid, gKCpl_TD[playerid][i]);
    SelectTextDraw(playerid, 0xF43F5EFF);
    return 1;
}

// ========================= SNOW PARTICLE HELPER (#8) =========================

static KSnow_SyncPlayer(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (gKSnow_Obj[playerid] != INVALID_OBJECT_ID && IsValidPlayerObject(playerid, gKSnow_Obj[playerid])) {
        DestroyPlayerObject(playerid, gKSnow_Obj[playerid]);
        gKSnow_Obj[playerid] = INVALID_OBJECT_ID;
    }
    if (gKSnow_Global || gKSnow_Player[playerid]) {
        new Float:px, Float:py, Float:pz;
        GetPlayerPos(playerid, px, py, pz);
        gKSnow_Obj[playerid] = CreatePlayerObject(playerid, 18864, px, py, pz + 3.0, 0.0, 0.0, 0.0, 150.0);
    }
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurEvtSoc_OnClickTD(playerid, Text:clickedid);
public KajurEvtSoc_OnClickTD(playerid, Text:clickedid)
{
    if (!gKCpl_UIOpen[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKCpl_OpenTick[playerid] < 350) return 1;
        KajurEvtSoc_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurEvtSoc_OnClickPTD(playerid, PlayerText:playertextid);
public KajurEvtSoc_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKCpl_UIOpen[playerid]) return 0;
    if (playertextid == gKCpl_BtnClose[playerid]) { KajurEvtSoc_CloseUI(playerid, true); return 1; }

    new pCid, pName[24], loveXP;
    if (!KCpl_GetPartnerInfo(playerid, pCid, pName, sizeof(pName), loveXP)) { KajurEvtSoc_CloseUI(playerid, true); return 1; }

    if (playertextid == gKCpl_BtnAct[playerid][0]) {
        if (GetMoney(playerid) < 100) return SendErrorMessage(playerid, "Biaya kirim hadiah bunga & coklat adalah $100 cash.");
        GiveMoney(playerid, -100);
        new q[196];
        mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_couples` SET `love_xp` = `love_xp` + 35 WHERE `char_a` = %d OR `char_b` = %d", PlayerData[playerid][pID], PlayerData[playerid][pID]);
        new Cache:u = mysql_query(g_iHandle, q); cache_delete(u);

        foreach (new p : Player) {
            if (IsPlayerConnected(p) && PlayerData[p][pID] == pCid) {
                Inventory_Add(p, "Snack", 2768, 1);
                ShowKajurToast(p, TOAST_SUCCESS, "HADIAH PASANGAN!", sprintf("%s mengirim buket bunga & coklat (+35 Love XP)!", ReturnName(playerid, 0)), 5000);
                break;
            }
        }
        ShowKajurToast(playerid, TOAST_SUCCESS, "HADIAH TERKIRIM", sprintf("Mengirim hadiah romantis ke %s (+35 Love XP)!", pName), 4000);
        KCpl_RenderCard(playerid);
        return 1;
    }
    if (playertextid == gKCpl_BtnAct[playerid][1]) {
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && PlayerData[p][pID] == pCid) {
                new Float:px, Float:py, Float:pz; GetPlayerPos(playerid, px, py, pz);
                if (!IsPlayerInRangeOfPoint(p, 4.0, px, py, pz)) return SendErrorMessage(playerid, "Dekati pasanganmu (maks 4m) untuk berpelukan!");
                ApplyAnimation(playerid, "KISSING", "Grlfrd_Kiss_01", 4.1, 0, 0, 0, 0, 0, 1);
                ApplyAnimation(p, "KISSING", "Playa_Kiss_01", 4.1, 0, 0, 0, 0, 0, 1);
                KajurEvtSoc_CloseUI(playerid, true);
                ShowKajurToast(playerid, TOAST_SUCCESS, "ROMANTIS", sprintf("Kamu memeluk hangat %s!", pName), 3500);
                return 1;
            }
        }
        return SendErrorMessage(playerid, "Pasanganmu sedang offline.");
    }
    if (playertextid == gKCpl_BtnAct[playerid][2]) {
        new q[160];
        mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_couples` WHERE `char_a` = %d OR `char_b` = %d", PlayerData[playerid][pID], PlayerData[playerid][pID]);
        new Cache:d = mysql_query(g_iHandle, q); cache_delete(d);
        KajurEvtSoc_CloseUI(playerid, true);
        ShowKajurToast(playerid, TOAST_WARNING, "HUBUNGAN BERAKHIR", sprintf("Kamu resmi putus dengan %s.", pName), 4500);
        return 1;
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:tariktambang(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 4) return PermissionError(playerid);
    if (gKTug_Open || gKTug_Running)
        return SendErrorMessage(playerid, "Event Tarik Tambang masih aktif! Tunggu hingga pertandingan selesai.");
    new perTeam = 3, prize = 300;
    sscanf(params, "D(3)D(300)", perTeam, prize);
    if (perTeam < 1 || perTeam > 5) perTeam = 3;
    if (prize < 50 || prize > 5000) prize = 300;

    gKTug_Open = true;
    gKTug_Running = false;
    gKTug_MaxPerTeam = perTeam;
    gKTug_Prize = prize;
    gKTug_Balance = 0.0;
    gKTug_TimeLeft = 45;
    foreach (new p : Player) gKTug_Team[p] = 0;

    SendClientMessageToAllEx(X11_LIGHTBLUE, "[EVENT TARIK TAMBANG] "WHITE"Event %dv%d dibuka! Hadiah "GREEN"%s/orang "WHITE"- Ketik "YELLOW"/jointarik"WHITE"!",
        perTeam, perTeam, FormatNumber(prize));
    return 1;
}

CMD:jointarik(playerid, params[])
{
    if (!IsPlayerSpawned(playerid) || PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0 || GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Kamu harus berdiri di luar kendaraan & tidak cedera/diborgol/penjara untuk ikut Tarik Tambang.");
    if (!gKTug_Open || gKTug_Running) return SendErrorMessage(playerid, "Tidak ada lobi Event Tarik Tambang yang terbuka.");
    if (gKTug_Team[playerid] != 0) return SendErrorMessage(playerid, "Kamu sudah tergabung di tim Tarik Tambang.");

    new redCnt = 0, blueCnt = 0;
    foreach (new p : Player) {
        if (IsPlayerConnected(p)) {
            if (gKTug_Team[p] == 1) redCnt++;
            else if (gKTug_Team[p] == 2) blueCnt++;
        }
    }
    if (redCnt >= gKTug_MaxPerTeam && blueCnt >= gKTug_MaxPerTeam)
        return SendErrorMessage(playerid, "Kuota peserta Tarik Tambang sudah penuh!");

    new myTeam = (redCnt <= blueCnt) ? 1 : 2;
    gKTug_Team[playerid] = myTeam;
    if (myTeam == 1) redCnt++; else blueCnt++;

    ShowKajurToast(playerid, TOAST_SUCCESS, "GABUNG TARIK TAMBANG",
        sprintf("Kamu masuk %s! Siap-siap tekan [SPASI] cepat saat dimulai!", (myTeam == 1) ? "TIM MERAH" : "TIM BIRU"), 4500);

    // Auto-start when both teams are full!
    if (redCnt >= gKTug_MaxPerTeam && blueCnt >= gKTug_MaxPerTeam) {
        gKTug_Running = true;
        gKTug_Open = false;
        gKTug_Balance = 0.0;
        gKTug_TimeLeft = 45;
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && gKTug_Team[p] != 0) {
                KTug_UpdateHUD(p);
                ShowKajurToast(p, TOAST_WARNING, "MULAI TARIK!!", "TEKAN [SPASI] SECEPAT MUNGKIN!!", 4000);
            }
        }
    }
    return 1;
}

CMD:stoptarik(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 4) return PermissionError(playerid);
    KTug_Finish(0);
    ShowKajurToast(playerid, TOAST_INFO, "EVENT DIHENTIKAN", "Event Tarik Tambang dihentikan paksa.", 3000);
    return 1;
}

CMD:lamar(playerid, params[])
{
    new targetid;
    if (sscanf(params, "u", targetid)) return SendSyntaxMessage(playerid, "/lamar [ID/Nama Warga]");
    if (!IsPlayerConnected(targetid) || targetid == playerid) return SendErrorMessage(playerid, "Warga tujuan tidak valid.");

    new pCid, pName[24], lxp;
    if (KCpl_GetPartnerInfo(playerid, pCid, pName, sizeof(pName), lxp))
        return SendErrorMessage(playerid, "Kamu sudah punya pasangan (%s)!", pName);
    if (KCpl_GetPartnerInfo(targetid, pCid, pName, sizeof(pName), lxp))
        return SendErrorMessage(playerid, "%s sudah memiliki pasangan!", ReturnName(targetid, 0));

    new Float:px, Float:py, Float:pz; GetPlayerPos(playerid, px, py, pz);
    if (!IsPlayerInRangeOfPoint(targetid, 6.0, px, py, pz))
        return SendErrorMessage(playerid, "Dekati dia (maks 6m) untuk melamar!");

    gKCpl_OfferFrom[targetid] = playerid;
    ShowKajurToast(playerid, TOAST_INFO, "LAMARAN TERKIRIM", sprintf("Menunggu jawaban dari %s...", ReturnName(targetid, 0)), 4500);
    ShowKajurToast(targetid, TOAST_SUCCESS, "LAMARAN PASANGAN!", sprintf("%s mengajakmu berpasangan! Ketik /terimalamar untuk menerima.", ReturnName(playerid, 0)), 6000);
    return 1;
}

CMD:terimalamar(playerid, params[])
{
    new from = gKCpl_OfferFrom[playerid];
    if (from == INVALID_PLAYER_ID || !IsPlayerConnected(from))
        return SendErrorMessage(playerid, "Tidak ada lamaran pasangan yang masuk.");

    gKCpl_OfferFrom[playerid] = INVALID_PLAYER_ID;
    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_couples` (`char_a`, `name_a`, `char_b`, `name_b`, `love_xp`) VALUES (%d, '%e', %d, '%e', 10)",
        PlayerData[from][pID], ReturnName(from, 0), PlayerData[playerid][pID], ReturnName(playerid, 0));
    new Cache:ins = mysql_query(g_iHandle, q); cache_delete(ins);

    ShowKajurToast(playerid, TOAST_SUCCESS, "RESMI BERPASANGAN!", sprintf("Selamat! Kamu & %s resmi jadian! Buka /pasangan", ReturnName(from, 0)), 5000);
    ShowKajurToast(from, TOAST_SUCCESS, "LAMARAN DITERIMA!", sprintf("%s menerima cintamu! Buka /pasangan", ReturnName(playerid, 0)), 5000);
    return 1;
}

CMD:pasangan(playerid, params[])
{
    KCpl_RenderCard(playerid);
    return 1;
}

CMD:gempa(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 5) return PermissionError(playerid);
    new secs = 12;
    sscanf(params, "D(12)", secs);
    if (secs < 5 || secs > 25) secs = 12;

    gKQuake_Remain = secs;
    foreach (new p : Player) {
        if (IsPlayerConnected(p)) {
            ShowKajurToast(p, TOAST_ERROR, "PERINGATAN GEMPA BUMI!", "BMKG Los Santos: Getaran gempa terdeteksi! Cari tempat terbuka!", 5000);
            PlayerPlaySound(p, 1159, 0.0, 0.0, 0.0);
        }
    }
    return 1;
}

CMD:salju(playerid, params[])
{
    if (AccountData[playerid][pAdmin] >= 5 && !strcmp(params, "global", true)) {
        gKSnow_Global = !gKSnow_Global;
        SetWeather(gKSnow_Global ? 9 : 1);
        foreach (new p : Player) {
            if (IsPlayerConnected(p)) {
                KSnow_SyncPlayer(p);
                ShowKajurToast(p, TOAST_INFO, "CUACA KOTA", gKSnow_Global ? "Musim Salju Los Santos dimulai!" : "Cuaca kota kembali cerah.", 4000);
            }
        }
        return 1;
    }
    gKSnow_Player[playerid] = !gKSnow_Player[playerid];
    KSnow_SyncPlayer(playerid);
    ShowKajurToast(playerid, TOAST_INFO, "EFEK SALJU", gKSnow_Player[playerid] ? "Efek hujan salju pribadi diaktifkan." : "Efek salju dimatikan.", 3000);
    return 1;
}

CMD:buatvoucher(playerid, params[])
{
    if (AccountData[playerid][pAdmin] < 6) return PermissionError(playerid);
    new code[20], reward, maxUses, mins;
    if (sscanf(params, "s[20]ddd", code, reward, maxUses, mins))
        return SendSyntaxMessage(playerid, "/buatvoucher [Kode] [Cash $10-$25000] [Maks Klaim] [Durasi Menit]");
    if (reward < 10 || reward > 25000 || maxUses < 1 || maxUses > 500 || mins < 1 || mins > 1440)
        return SendErrorMessage(playerid, "Parameter di luar batas aman.");

    new expAt = gettime() + (mins * 60);
    new q[256];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_vouchers` (`code`, `reward_cash`, `max_uses`, `used_count`, `expire_at`) VALUES ('%e', %d, %d, 0, %d) \
         ON DUPLICATE KEY UPDATE `reward_cash`=%d, `max_uses`=%d, `used_count`=0, `expire_at`=%d",
        code, reward, maxUses, expAt, reward, maxUses, expAt);
    mysql_tquery(g_iHandle, q);

    SendClientMessageToAllEx(COLOR_GREEN, "[VOUCHER GREEN LINE] "WHITE"Kode kompensasi "YELLOW"%s "WHITE"dibuka (%s, kuota %d warga, %d menit) - Ketik "CYAN"/redeem %s"WHITE"!",
        code, FormatNumber(reward), maxUses, mins, code);
    return 1;
}

CMD:redeem(playerid, params[])
{
    if (isnull(params) || strlen(params) > 20)
        return SendSyntaxMessage(playerid, "/redeem [Kode Voucher]");

    new q[220];
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `reward_cash`, `max_uses`, `used_count`, `expire_at` FROM `kajur_vouchers` WHERE `code` = '%e' LIMIT 1", params);
    new Cache:r = mysql_query(g_iHandle, q);
    if (cache_num_rows() == 0) { cache_delete(r); return SendErrorMessage(playerid, "Kode voucher tidak ditemukan!"); }

    new rew, maxU, used, expAt;
    cache_get_value_name_int(0, "reward_cash", rew);
    cache_get_value_name_int(0, "max_uses", maxU);
    cache_get_value_name_int(0, "used_count", used);
    cache_get_value_name_int(0, "expire_at", expAt);
    cache_delete(r);

    if (gettime() > expAt) return SendErrorMessage(playerid, "Masa berlaku voucher ini sudah habis.");
    if (used >= maxU) return SendErrorMessage(playerid, "Kuota voucher ini sudah habis diklaim.");

    mysql_format(g_iHandle, q, sizeof(q), "SELECT 1 FROM `kajur_voucher_claims` WHERE `code` = '%e' AND `char_id` = %d LIMIT 1", params, PlayerData[playerid][pID]);
    new Cache:chk = mysql_query(g_iHandle, q);
    new bool:done = (cache_num_rows() > 0);
    cache_delete(chk);
    if (done) return SendErrorMessage(playerid, "Kamu sudah pernah mengklaim voucher ini!");

    mysql_format(g_iHandle, q, sizeof(q), "INSERT INTO `kajur_voucher_claims` (`code`, `char_id`) VALUES ('%e', %d)", params, PlayerData[playerid][pID]);
    new Cache:i1 = mysql_query(g_iHandle, q); cache_delete(i1);
    mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_vouchers` SET `used_count` = `used_count` + 1 WHERE `code` = '%e'", params);
    mysql_tquery(g_iHandle, q);

    GiveMoney(playerid, rew);
    PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "VOUCHER BERHASIL!", sprintf("Kode [%s] diklaim -> +%s masuk dompet!", params, FormatNumber(rew)), 5000);
    return 1;
}

CMD:voucher(playerid, params[]) return cmd_redeem(playerid, params);

// ========================= TICKER & HOOKS =========================

forward KES_SecondTick();
public KES_SecondTick()
{
    // 1. Tarik Tambang timer
    if (gKTug_Running) {
        gKTug_TimeLeft--;
        if (gKTug_TimeLeft <= 0) {
            KTug_Finish((gKTug_Balance <= 0.0) ? 1 : 2);
        } else {
            foreach (new p : Player) if (IsPlayerConnected(p) && gKTug_Team[p] != 0) KTug_UpdateHUD(p);
        }
    }

    // 2. Earthquake subtle safe pulse
    if (gKQuake_Remain > 0) {
        gKQuake_Remain--;
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && IsPlayerSpawned(p)) {
                SetPlayerDrunkLevel(p, (gKQuake_Remain > 0) ? 4500 : 0);
            }
        }
    }

    // 3. Keep personal snow particles following player
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && IsPlayerSpawned(p) && (gKSnow_Global || gKSnow_Player[p]) && gKSnow_Obj[p] != INVALID_OBJECT_ID) {
            new Float:px, Float:py, Float:pz;
            GetPlayerPos(p, px, py, pz);
            SetPlayerObjectPos(p, gKSnow_Obj[p], px, py, pz + 2.5);
        }
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    new Cache:q1 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_couples` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `char_a` INT NOT NULL,\
            `name_a` VARCHAR(24) NOT NULL,\
            `char_b` INT NOT NULL,\
            `name_b` VARCHAR(24) NOT NULL,\
            `love_xp` INT NOT NULL DEFAULT 10,\
            `married_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,\
            INDEX `idx_cpl_a` (`char_a`), INDEX `idx_cpl_b` (`char_b`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q1);

    new Cache:q2 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_vouchers` (\
            `code` VARCHAR(20) PRIMARY KEY,\
            `reward_cash` INT NOT NULL DEFAULT 100,\
            `max_uses` INT NOT NULL DEFAULT 50,\
            `used_count` INT NOT NULL DEFAULT 0,\
            `expire_at` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q2);

    new Cache:q3 = mysql_query(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_voucher_claims` (\
            `code` VARCHAR(20) NOT NULL,\
            `char_id` INT NOT NULL,\
            PRIMARY KEY (`code`, `char_id`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");
    cache_delete(q3);

    if (gKES_Timer != -1) KillTimer(gKES_Timer);
    gKES_Timer = SetTimer("KES_SecondTick", 1000, true);
    print("[Green Line Module] Tarik Tambang, Couple/Gift, Quake/Snow & Compensation Vouchers loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKTug_Team[playerid] = 0;
    for (new i = 0; i < 5; i++) gKTug_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKCpl_UIOpen[playerid] = false;
    gKCpl_TDCount[playerid] = 0;
    for (new i = 0; i < KES_MAX_PTD; i++) gKCpl_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKCpl_OfferFrom[playerid] = INVALID_PLAYER_ID;
    gKSnow_Player[playerid] = false;
    gKSnow_Obj[playerid] = INVALID_OBJECT_ID;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KTug_HideHUD(playerid);
    gKTug_Team[playerid] = 0;
    KajurEvtSoc_CloseUI(playerid, false);
    if (gKSnow_Obj[playerid] != INVALID_OBJECT_ID) {
        DestroyPlayerObject(playerid, gKSnow_Obj[playerid]);
        gKSnow_Obj[playerid] = INVALID_OBJECT_ID;
    }
    return 1;
}

hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    if (gKTug_Running && gKTug_Team[playerid] != 0 && (newkeys & KEY_SPRINT) && !(oldkeys & KEY_SPRINT)) {
        new t = GetTickCount();
        if (t - gKTug_LastMash[playerid] >= 150) { // 150ms anti-macro throttle!
            gKTug_LastMash[playerid] = t;
            gKTug_Balance += (gKTug_Team[playerid] == 1) ? -5.0 : 5.0;
            if (gKTug_Balance <= -100.0) KTug_Finish(1);
            else if (gKTug_Balance >= 100.0) KTug_Finish(2);
            else KTug_UpdateHUD(playerid);
        }
    }
    return 1;
}
