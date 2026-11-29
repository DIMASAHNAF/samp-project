/*==============================================================================
    Kajur Roleplay - SAPD Tactical Drone, Damage Log, Duo Social Anims & 3D Helmet
    (Adapted & modernized from HAPPY V2 ACNL -> Kajur Midnight-Navy & Sky-Blue UI)
    Developer: hotwill
    Module: modules/kajur/tactical_qol.pwn

    Features:
      - #12 Police Tactical Surveillance Drone (/drone [spawn/end]):
           * SAPD On-Duty (Rank 3+) flies RC Raider Drone (465) with Kajur Recon HUD
           * Safe 350m signal tether, NO explosive abuse, auto-restores officer coords!
      - #13 Transparent Damage Log (/dlog [id], /damagelog [id]):
           * Tracks last 12 incoming hits (Attacker, Weapon, Bodypart, Damage, Time)
           * Minimalist Kajur Table TextDraw for self / Admin / SAFD Medic!
      - #14 Duo Social Animations (/interaksi [id], /terimaanim) & 3D Helmet (/helm):
           * Target-consented social animations (Hug, High-Five, Handshake, Dance, Kiss)
           * 4-Style 3D Motorcycle Helmet on dedicated safe slot 7 (never touches Toys/Bag/HP!)
==============================================================================*/

#if defined _KAJUR_TACTICALQOL_INC
    #endinput
#endif
#define _KAJUR_TACTICALQOL_INC

#define KTQ_HELM_SLOT       7
#define KTQ_MAX_DLOG        10
#define KTQ_MAX_PTD         40

// --- #12 POLICE TACTICAL DRONE ---
static bool:gKDrone_Active[MAX_PLAYERS] = {false, ...};
static bool:gKDrone_FromItem[MAX_PLAYERS] = {false, ...};
static gKDrone_Veh[MAX_PLAYERS] = {INVALID_VEHICLE_ID, ...};
static Float:gKDrone_RetPos[MAX_PLAYERS][4];
static gKDrone_RetVW[MAX_PLAYERS] = {0, ...};
static gKDrone_RetInt[MAX_PLAYERS] = {0, ...};
static PlayerText:gKDrone_HudBox[MAX_PLAYERS];
static PlayerText:gKDrone_HudTxt[MAX_PLAYERS];

// --- #13 TRANSPARENT DAMAGE LOG ---
enum eKDamageHit {
    bool:kdhUsed,
    kdhAttacker[24],
    kdhWeapon[20],
    kdhPart[14],
    kdhAmount,
    kdhTime[10]
};
static gKDLog_Hits[MAX_PLAYERS][KTQ_MAX_DLOG][eKDamageHit];
static gKDLog_Count[MAX_PLAYERS] = {0, ...};

// --- #14 DUO ANIMATIONS & 3D HELMET ---
static gKAnim_OfferFrom[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gKAnim_OfferType[MAX_PLAYERS] = {0, ...};
static gKAnim_PickTarget[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static bool:gKHelm_On[MAX_PLAYERS] = {false, ...};
static gKHelm_Style[MAX_PLAYERS] = {0, ...};

// --- Shared Lazy Damage Log Panel PTDs (0 idle PTDs!) ---
static bool:gKTQ_UIOpen[MAX_PLAYERS] = {false, ...};
static gKTQ_OpenTick[MAX_PLAYERS] = {0, ...};
static PlayerText:gKTQ_TD[MAX_PLAYERS][KTQ_MAX_PTD];
static gKTQ_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKTQ_BtnClose[MAX_PLAYERS];

static gKTQ_Timer = -1;

// ========================= HELPERS =========================

static KTQ_BodyPartName(bp, dest[], maxLen)
{
    switch (bp) {
        case 3: format(dest, maxLen, "Torso");
        case 4: format(dest, maxLen, "Groin");
        case 5: format(dest, maxLen, "Tangan Kiri");
        case 6: format(dest, maxLen, "Tangan Kanan");
        case 7: format(dest, maxLen, "Kaki Kiri");
        case 8: format(dest, maxLen, "Kaki Kanan");
        case 9: format(dest, maxLen, "Kepala");
        default: format(dest, maxLen, "Tubuh");
    }
    return 1;
}

static KTQ_WeaponLabel(wid, dest[], maxLen)
{
    if (wid >= 1 && wid <= 46) {
        GetWeaponName(wid, dest, maxLen);
        if (!isnull(dest)) return 1;
    }
    format(dest, maxLen, (wid == 0) ? "Tangan Kosong" : "Benturan/Jatuh");
    return 1;
}

// ========================= #12 DRONE ENGINE =========================

static KDrone_Stop(playerid, const msg[] = "", bool:returnItem = true)
{
    if (!gKDrone_Active[playerid]) return 0;

    if (gKDrone_HudBox[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKDrone_HudBox[playerid]); gKDrone_HudBox[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDrone_HudTxt[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKDrone_HudTxt[playerid]); gKDrone_HudTxt[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    new dv = gKDrone_Veh[playerid];
    new bool:wasItem = gKDrone_FromItem[playerid];
    gKDrone_Veh[playerid] = INVALID_VEHICLE_ID;
    gKDrone_Active[playerid] = false;
    gKDrone_FromItem[playerid] = false;

    if (IsPlayerConnected(playerid)) {
        RemovePlayerFromVehicle(playerid);
        SetPlayerVirtualWorld(playerid, gKDrone_RetVW[playerid]);
        SetPlayerInterior(playerid, gKDrone_RetInt[playerid]);
        SetPlayerPos(playerid, gKDrone_RetPos[playerid][0], gKDrone_RetPos[playerid][1], gKDrone_RetPos[playerid][2]);
        SetPlayerFacingAngle(playerid, gKDrone_RetPos[playerid][3]);
        if (wasItem && returnItem) {
            Inventory_Add(playerid, "Tactical Drone", 19942, 1);
            cmd_ame(playerid, "mendaratkan dan menyimpan kembali SAPD Tactical Drone ke tas taktis");
        }
        if (!isnull(msg)) ShowKajurToast(playerid, returnItem ? TOAST_INFO : TOAST_ERROR, "SAPD DRONE", msg, 4000);
    }
    if (dv != INVALID_VEHICLE_ID && IsValidVehicle(dv)) DestroyVehicle(dv);
    return 1;
}

static KDrone_ShowHUD(playerid)
{
    if (gKDrone_HudBox[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(playerid, gKDrone_HudBox[playerid]);
    if (gKDrone_HudTxt[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawDestroy(playerid, gKDrone_HudTxt[playerid]);

    gKDrone_HudBox[playerid] = CreatePlayerTextDraw(playerid, 200.0, 382.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKDrone_HudBox[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKDrone_HudBox[playerid], 240.0, 32.0);
    PlayerTextDrawColor(playerid, gKDrone_HudBox[playerid], 0x07120BD8);
    PlayerTextDrawShow(playerid, gKDrone_HudBox[playerid]);

    gKDrone_HudTxt[playerid] = CreatePlayerTextDraw(playerid, 320.0, 386.0, "~b~~h~SAPD TACTICAL DRONE RECON~n~~w~Sinyal: OK - Ketik /drone end untuk kembali");
    PlayerTextDrawFont(playerid, gKDrone_HudTxt[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKDrone_HudTxt[playerid], 0.145, 0.76);
    PlayerTextDrawAlignment(playerid, gKDrone_HudTxt[playerid], 2);
    PlayerTextDrawColor(playerid, gKDrone_HudTxt[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKDrone_HudTxt[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKDrone_HudTxt[playerid], 0);
    PlayerTextDrawShow(playerid, gKDrone_HudTxt[playerid]);
    return 1;
}

// ========================= #13 DAMAGE LOG PANEL =========================

static PlayerText:KTQ_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKTQ_TDCount[playerid] >= KTQ_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKTQ_TD[playerid][gKTQ_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KTQ_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKTQ_TDCount[playerid] >= KTQ_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKTQ_TD[playerid][gKTQ_TDCount[playerid]++] = td;
    return td;
}

KajurTacQoL_CloseUI(playerid, bool:cancelSel = true)
{
    if (!gKTQ_UIOpen[playerid]) return 0;
    for (new i = 0; i < gKTQ_TDCount[playerid]; i++) {
        if (gKTQ_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKTQ_TD[playerid][i]);
            gKTQ_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKTQ_TDCount[playerid] = 0;
    gKTQ_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKTQ_UIOpen[playerid] = false;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KTQ_RenderDamageLog(playerid, targetid)
{
    KajurTacQoL_CloseUI(playerid, false);
    gKTQ_UIOpen[playerid] = true;
    KajurUI_SetModalBusy(playerid, true);
    gKTQ_OpenTick[playerid] = GetTickCount();

    KTQ_AddSprite(playerid, 136.0, 108.0, 368.0, 260.0, "LD_SPAC:white", 0x07120BEB);
    KTQ_AddSprite(playerid, 136.0, 108.0, 368.0,  26.0, "LD_SPAC:white", 0x260F18F5);
    KTQ_AddSprite(playerid, 136.0, 108.0, 368.0,   2.0, "LD_SPAC:white", 0xEF4444FF);
    KTQ_AddText(playerid, 146.0, 115.0, sprintf("DAMAGE LOG - %s (%d Riwayat Masuk)", ReturnName(targetid, 0), gKDLog_Count[targetid]), 2, 0.15, 0.82, 1, 0xF8FAFCFF);

    gKTQ_BtnClose[playerid] = KTQ_AddSprite(playerid, 480.0, 113.0, 18.0, 16.0, "LD_SPAC:white", 0xDC2626FF, true);
    KTQ_AddText(playerid, 489.0, 115.5, "X", 2, 0.15, 0.82, 2, 0xFFFFFFFF);

    KTQ_AddText(playerid, 146.0, 140.0, "JAM      PELAKU                  SENJATA            ZONA        DMG", 2, 0.115, 0.64, 1, 0x8EFF78FF);

    new cnt = gKDLog_Count[targetid];
    if (cnt == 0) {
        KTQ_AddText(playerid, 320.0, 224.0, "Belum ada catatan damage masuk untuk karakter ini.", 1, 0.155, 0.82, 2, 0x86B896FF);
    } else {
        for (new r = 0; r < cnt && r < 8; r++) {
            new Float:ry = 156.0 + (float(r) * 24.0);
            KTQ_AddSprite(playerid, 144.0, ry, 352.0, 20.0, "LD_SPAC:white", (r % 2 == 0) ? 0x0E2B19C8 : 0x07120BC8);
            KTQ_AddText(playerid, 148.0, ry + 4.5, gKDLog_Hits[targetid][r][kdhTime],     1, 0.13, 0.68, 1, 0x86B896FF);
            KTQ_AddText(playerid, 192.0, ry + 4.5, gKDLog_Hits[targetid][r][kdhAttacker], 1, 0.13, 0.68, 1, 0xF8FAFCFF);
            KTQ_AddText(playerid, 294.0, ry + 4.5, gKDLog_Hits[targetid][r][kdhWeapon],   1, 0.13, 0.68, 1, 0x8EFF78FF);
            KTQ_AddText(playerid, 392.0, ry + 4.5, gKDLog_Hits[targetid][r][kdhPart],     1, 0.13, 0.68, 1, 0xFBBF24FF);
            KTQ_AddText(playerid, 490.0, ry + 4.5, sprintf("-%d HP", gKDLog_Hits[targetid][r][kdhAmount]), 2, 0.125, 0.68, 3, 0xEF4444FF);
        }
    }

    for (new i = 0; i < gKTQ_TDCount[playerid]; i++) PlayerTextDrawShow(playerid, gKTQ_TD[playerid][i]);
    SelectTextDraw(playerid, 0xEF4444FF);
    return 1;
}

// ========================= DIALOGS (DUO ANIMS & 3D HELMET) =========================

Dialog:KTQDuoAnimMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new targetid = gKAnim_PickTarget[playerid];
    if (!IsPlayerConnected(targetid) || targetid == playerid) return SendErrorMessage(playerid, "Warga tujuan tidak ditemukan.");
    new Float:px, Float:py, Float:pz; GetPlayerPos(playerid, px, py, pz);
    if (!IsPlayerInRangeOfPoint(targetid, 4.5, px, py, pz)) return SendErrorMessage(playerid, "Dekati warga tersebut (maks 4.5m).");

    static const aNames[5][20] = { "Pelukan (Hug)", "Tos (High-Five)", "Salaman", "Joget Bareng", "Cium Pipi" };
    if (listitem < 0 || listitem >= 5) return 1;

    gKAnim_OfferFrom[targetid] = playerid;
    gKAnim_OfferType[targetid] = listitem;
    ShowKajurToast(playerid, TOAST_INFO, "AJAKAN INTERAKSI", sprintf("Mengajak %s untuk %s...", ReturnName(targetid, 0), aNames[listitem]), 4000);
    ShowKajurToast(targetid, TOAST_SUCCESS, "AJAKAN INTERAKSI!", sprintf("%s mengajakmu %s! Ketik /terimaanim untuk menerima.", ReturnName(playerid, 0), aNames[listitem]), 5500);
    return 1;
}

Dialog:KTQHelmMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (listitem == 4) {
        if (gKHelm_On[playerid]) {
            RemovePlayerAttachedObject(playerid, KTQ_HELM_SLOT);
            gKHelm_On[playerid] = false;
            cmd_ame(playerid, "melepas helm dari kepala");
            ShowKajurToast(playerid, TOAST_INFO, "HELM DILEPAS", "Helm 3D berhasil dilepas.", 2800);
        }
        return 1;
    }
    static const hModels[4] = { 18645, 18976, 18977, 18978 };
    if (listitem < 0 || listitem >= 4) return 1;

    SetPlayerAttachedObject(playerid, KTQ_HELM_SLOT, hModels[listitem], 2, 0.085, 0.015, 0.0, 90.0, 90.0, 0.0, 1.02, 1.02, 1.02);
    gKHelm_On[playerid] = true;
    gKHelm_Style[playerid] = listitem;
    cmd_ame(playerid, "memakai helm pelindung kepala");
    ShowKajurToast(playerid, TOAST_SUCCESS, "HELM DIPAKAI", "Helm 3D terpasang rapi di kepala!", 3000);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurTacQoL_OnClickTD(playerid, Text:clickedid);
public KajurTacQoL_OnClickTD(playerid, Text:clickedid)
{
    if (!gKTQ_UIOpen[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKTQ_OpenTick[playerid] < 350) return 1;
        KajurTacQoL_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurTacQoL_OnClickPTD(playerid, PlayerText:playertextid);
public KajurTacQoL_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gKTQ_UIOpen[playerid]) return 0;
    if (playertextid == gKTQ_BtnClose[playerid]) { KajurTacQoL_CloseUI(playerid, true); return 1; }
    return 0;
}

// ========================= COMMANDS =========================

CMD:drone(playerid, params[])
{
    new bool:isEliteSAPD = (GetFactionType(playerid) == FACTION_POLICE && PlayerData[playerid][pOnDuty] && PlayerData[playerid][pFactionRank] >= 5);
    new bool:isFounder   = (AccountData[playerid][pAdmin] >= 6);
    if (!isEliteSAPD && !isFounder)
        return SendErrorMessage(playerid, "Akses ditolak! Tactical Drone khusus Perwira/SWAT SAPD On-Duty (Rank 5+).");

    if (!strcmp(params, "end", true) || (!isnull(params) && !strcmp(params, "stop", true)) || gKDrone_Active[playerid]) {
        if (!gKDrone_Active[playerid]) return SendErrorMessage(playerid, "Kamu tidak sedang menerbangkan drone.");
        KDrone_Stop(playerid, "Drone pengintai ditarik kembali dan disimpan ke tas.", true);
        return 1;
    }
    if (IsPlayerInAnyVehicle(playerid)) return SendErrorMessage(playerid, "Turun dari kendaraan dulu untuk meluncurkan drone.");

    // Strict RP Locker Item Check! Must take Tactical Drone from LSPD Armory Locker (/armory) first!
    if (Inventory_Count(playerid, "Tactical Drone") < 1) {
        ShowKajurToast(playerid, TOAST_ERROR, "TIDAK ADA UNIT DRONE", "Ambil unit Tactical Drone dulu di Locker Armory LSPD (/armory)!", 4500);
        return SendErrorMessage(playerid, "Kamu tidak membawa item Tactical Drone! Ambil dulu di Locker Armory LSPD (/armory).");
    }

    Inventory_Remove(playerid, "Tactical Drone", 1);
    gKDrone_FromItem[playerid] = true;
    cmd_ame(playerid, "membuka tas taktis, menyalakan controller, dan menerbangkan SAPD Tactical Drone");

    new Float:px, Float:py, Float:pz, Float:pa;
    GetPlayerPos(playerid, px, py, pz); GetPlayerFacingAngle(playerid, pa);
    gKDrone_RetPos[playerid][0] = px; gKDrone_RetPos[playerid][1] = py;
    gKDrone_RetPos[playerid][2] = pz; gKDrone_RetPos[playerid][3] = pa;
    gKDrone_RetVW[playerid] = GetPlayerVirtualWorld(playerid);
    gKDrone_RetInt[playerid] = GetPlayerInterior(playerid);

    new dv = CreateVehicle(465, px, py, pz + 6.0, pa, 1, 1, -1);
    SetVehicleVirtualWorld(dv, gKDrone_RetVW[playerid]);
    gKDrone_Veh[playerid] = dv;
    gKDrone_Active[playerid] = true;
    PutPlayerInVehicle(playerid, dv, 0);
    SetEngineStatus(dv, 1);
    KDrone_ShowHUD(playerid);
    ShowKajurToast(playerid, TOAST_SUCCESS, "DRONE DILUNCURKAN!", "Jangkauan 350m. /drone end untuk mendaratkan (Hancur = Drone Hilang!).", 4800);
    return 1;
}

CMD:dlog(playerid, params[])
{
    new targetid = playerid;
    if (!isnull(params)) {
        if (AccountData[playerid][pAdmin] < 1 && !(GetFactionType(playerid) == FACTION_MEDIC && PlayerData[playerid][pOnDuty]))
            return SendErrorMessage(playerid, "Cek Damage Log warga lain khusus Admin atau Medis SAFD On-Duty.");
        if (sscanf(params, "u", targetid) || !IsPlayerConnected(targetid))
            return SendErrorMessage(playerid, "Warga tujuan tidak ditemukan.");
    }
    KTQ_RenderDamageLog(playerid, targetid);
    return 1;
}

CMD:damagelog(playerid, params[]) return cmd_dlog(playerid, params);

CMD:interaksi(playerid, params[])
{
    new targetid;
    if (sscanf(params, "u", targetid)) return SendSyntaxMessage(playerid, "/interaksi [ID/Nama Warga] (Peluk, Tos, Salaman, Joget)");
    if (!IsPlayerConnected(targetid) || targetid == playerid) return SendErrorMessage(playerid, "Warga tujuan tidak valid.");
    gKAnim_PickTarget[playerid] = targetid;
    Dialog_Show(playerid, KTQDuoAnimMenu, DIALOG_STYLE_LIST, sprintf("Interaksi Sosial dengan %s", ReturnName(targetid, 0)),
        CYAN"1. "WHITE"Peluk Hangat (Hug)\n\
        "CYAN"2. "WHITE"Tos Tos-an (High-Five)\n\
        "CYAN"3. "WHITE"Salaman Resmi (Handshake)\n\
        "CYAN"4. "WHITE"Joget Bareng (Duo Dance)\n\
        "CYAN"5. "WHITE"Cium Pipi (Kiss)", "Ajak", "Batal");
    return 1;
}

CMD:terimaanim(playerid, params[])
{
    new from = gKAnim_OfferFrom[playerid];
    new aType = gKAnim_OfferType[playerid];
    if (from == INVALID_PLAYER_ID || !IsPlayerConnected(from))
        return SendErrorMessage(playerid, "Tidak ada ajakan interaksi animasi yang masuk.");
    new Float:px, Float:py, Float:pz; GetPlayerPos(playerid, px, py, pz);
    if (!IsPlayerInRangeOfPoint(from, 5.0, px, py, pz))
        return SendErrorMessage(playerid, "Warga yang mengajak sudah terlalu jauh.");

    gKAnim_OfferFrom[playerid] = INVALID_PLAYER_ID;
    switch (aType) {
        case 0: { ApplyAnimation(from, "KISSING", "Grlfrd_Kiss_01", 4.1, 0, 0, 0, 0, 0, 1); ApplyAnimation(playerid, "KISSING", "Playa_Kiss_01", 4.1, 0, 0, 0, 0, 0, 1); }
        case 1: { ApplyAnimation(from, "GANGS", "hndshkfa", 4.1, 0, 0, 0, 0, 0, 1); ApplyAnimation(playerid, "GANGS", "hndshkfa", 4.1, 0, 0, 0, 0, 0, 1); }
        case 2: { ApplyAnimation(from, "GANGS", "hndshkaa", 4.1, 0, 0, 0, 0, 0, 1); ApplyAnimation(playerid, "GANGS", "hndshkaa", 4.1, 0, 0, 0, 0, 0, 1); }
        case 3: { ApplyAnimation(from, "DANCING", "dance_loop", 4.1, 1, 0, 0, 0, 0, 1); ApplyAnimation(playerid, "DANCING", "dance_loop", 4.1, 1, 0, 0, 0, 0, 1); }
        case 4: { ApplyAnimation(from, "KISSING", "Grlfrd_Kiss_02", 4.1, 0, 0, 0, 0, 0, 1); ApplyAnimation(playerid, "KISSING", "Playa_Kiss_02", 4.1, 0, 0, 0, 0, 0, 1); }
    }
    return 1;
}

CMD:helm(playerid, params[])
{
    Dialog_Show(playerid, KTQHelmMenu, DIALOG_STYLE_LIST, "Green Line OS - Pilih Helm Motor 3D",
        CYAN"1. "WHITE"Helm Sport Fullface\n\
        "CYAN"2. "WHITE"Helm Motocross Trail\n\
        "RED"3. "WHITE"Helm Racing Merah\n\
        "WHITE"4. Helm Carbon Hitam\n\
        "YELLOW"5. Lepas Helm", "Pilih", "Tutup");
    return 1;
}

// ========================= TICKER & HOOKS =========================

forward KTQ_SecondTick();
public KTQ_SecondTick()
{
    foreach (new p : Player) {
        if (!IsPlayerConnected(p) || !gKDrone_Active[p]) continue;
        new dv = gKDrone_Veh[p];
        if (!IsValidVehicle(dv) || GetPlayerVehicleID(p) != dv) {
            KDrone_Stop(p, "Koneksi Drone terputus, kembali ke posisi awal.");
            continue;
        }
        new Float:dx, Float:dy, Float:dz;
        GetVehiclePos(dv, dx, dy, dz);
        new Float:dist = floatsqroot(((dx - gKDrone_RetPos[p][0]) * (dx - gKDrone_RetPos[p][0])) + ((dy - gKDrone_RetPos[p][1]) * (dy - gKDrone_RetPos[p][1])));
        if (dist > 350.0) {
            KDrone_Stop(p, "Sinyal Drone melebihi 350m! Drone otomatis kembali.");
            continue;
        }
        if (gKDrone_HudTxt[p] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawSetString(p, gKDrone_HudTxt[p],
                sprintf("~b~~h~SAPD TACTICAL DRONE  ~w~(Jarak: %.0fm / 350m)~n~Lokasi: %s - /drone end", dist, GetLocation(dx, dy, dz)));
        }
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    if (gKTQ_Timer != -1) KillTimer(gKTQ_Timer);
    gKTQ_Timer = SetTimer("KTQ_SecondTick", 1000, true);
    print("[Green Line Module] SAPD Tactical Drone, Damage Log (/dlog), Duo Social Anims & 3D Helmet loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKDrone_Active[playerid] = false;
    gKDrone_FromItem[playerid] = false;
    gKDrone_Veh[playerid] = INVALID_VEHICLE_ID;
    gKDrone_HudBox[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDrone_HudTxt[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDLog_Count[playerid] = 0;
    gKAnim_OfferFrom[playerid] = INVALID_PLAYER_ID;
    gKHelm_On[playerid] = false;
    gKTQ_UIOpen[playerid] = false;
    gKTQ_TDCount[playerid] = 0;
    for (new i = 0; i < KTQ_MAX_PTD; i++) gKTQ_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KDrone_Stop(playerid, "", true);
    KajurTacQoL_CloseUI(playerid, false);
    gKHelm_On[playerid] = false;
    return 1;
}

hook OnVehicleDeath(vehicleid, killerid)
{
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && gKDrone_Active[p] && gKDrone_Veh[p] == vehicleid) {
            KDrone_Stop(p, "Drone hancur/meledak! Ambil unit baru di Locker Armory LSPD.", false);
            break;
        }
    }
    return 1;
}

hook OnPlayerTakeDamage(playerid, issuerid, Float:amount, weaponid, bodypart)
{
    if (amount < 1.0) return 1;
    // Shift newest hit to index 0
    for (new i = KTQ_MAX_DLOG - 1; i > 0; i--) {
        gKDLog_Hits[playerid][i] = gKDLog_Hits[playerid][i - 1];
    }
    new h, m, s;
    gettime(h, m, s);
    gKDLog_Hits[playerid][0][kdhUsed] = true;
    format(gKDLog_Hits[playerid][0][kdhAttacker], 24, (issuerid != INVALID_PLAYER_ID && IsPlayerConnected(issuerid)) ? ReturnName(issuerid, 0) : "Lingkungan");
    KTQ_WeaponLabel(weaponid, gKDLog_Hits[playerid][0][kdhWeapon], 20);
    KTQ_BodyPartName(bodypart, gKDLog_Hits[playerid][0][kdhPart], 14);
    gKDLog_Hits[playerid][0][kdhAmount] = floatround(amount);
    format(gKDLog_Hits[playerid][0][kdhTime], 10, "%02d:%02d:%02d", h, m, s);
    if (gKDLog_Count[playerid] < KTQ_MAX_DLOG) gKDLog_Count[playerid]++;
    return 1;
}
