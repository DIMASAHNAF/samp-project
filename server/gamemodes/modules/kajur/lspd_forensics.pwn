/*==============================================================================
    Kajur Roleplay - Forensik TKP 3D, Live Bodycam, Body-Part Injury & Prison/DOJ
    Developer: hotwill
    Module: modules/kajur/lspd_forensics.pwn

    Features:
      - #1 Forensik TKP 3D Otomatis (Selongsong Peluru & Bercak Darah 15 menit):
           * Drops 3D Bullet Casing (19613) / Blood Evidence (19834) on gunfire/damage
           * Gloves (/pakaiglove, /beliglove) hide fingerprint/DNA; Bleach (/bersihkantkp,
             /belibleach) wipes crime scene evidence!
           * SAPD On-Duty [ALT/N] or /forensik -> Minimalist Kajur Forensic Scanner UI
             -> 1-click SIMPAN KE MDT (writes directly to `kajur_mdt_reports`!)
      - #2 Live Bodycam SAPD (/bodycam, /snap):
           * Minimalist AXON BODY 3 live HUD badge + /snap verified TKP Snapshot -> MDT!
      - #13 Body-Part Injury System & SAFD Medical Diagnostic UI (/cekluka, /obati):
           * Tracks 4 zones (Kepala, Badan, Tangan, Kaki) with realistic status effects
           * Minimalist Kajur Body Diagnostic TextDraw + 1-click targeted treatment!
      - #14 Interactive Prison Labor (/kerjasosial) & DOJ Appeal Court (/banding, /sidang):
           * Inmates cut 60s off jail time per task (45s anti-abuse CD)
           * DOJ/Gov/LSPD R5+ reviews appeals via Minimalist Kajur DOJ Panel TextDraw!
==============================================================================*/

#if defined _KAJUR_FORENSICS_INC
    #endinput
#endif
#define _KAJUR_FORENSICS_INC

#define KEV_MAX_DROPS       40
#define KEV_TYPE_CASING     1
#define KEV_TYPE_BLOOD      2

#define KLF_UI_NONE         0
#define KLF_UI_FORENSIC     1
#define KLF_UI_INJURY       2
#define KLF_UI_DOJ          3
#define KLF_MAX_PTD         44

// --- 1. Crime Scene 3D Evidence Pool ---
enum eKForensicDrop {
    bool:kevUsed,
    kevType,
    Float:kevX,
    Float:kevY,
    Float:kevZ,
    kevVW,
    kevInt,
    kevWeapon,
    kevSerial,
    kevSuspectCharID,
    kevSuspectName[24],
    bool:kevWoreGloves,
    kevExpireAt,
    kevObj,
    Text3D:kevLabel
};
static gKEv_Drops[KEV_MAX_DROPS][eKForensicDrop];
static gKEv_NextSlot = 0;
static gKEv_LastShotDrop[MAX_PLAYERS] = {0, ...};
static bool:gKEv_WearingGloves[MAX_PLAYERS] = {false, ...};
static gKEv_GloveUses[MAX_PLAYERS] = {0, ...};
static gKEv_CleaningIdx[MAX_PLAYERS] = {-1, ...};

// --- 2. Live Bodycam SAPD ---
static bool:gKBC_Active[MAX_PLAYERS] = {false, ...};
static PlayerText:gKBC_BoxTD[MAX_PLAYERS];
static PlayerText:gKBC_TxtTD[MAX_PLAYERS];
static gKBC_LastSnap[MAX_PLAYERS] = {0, ...};

// --- 3. Body-Part Injury (0=Head, 1=Torso, 2=Arms, 3=Legs; val 0=OK, 1=Bruise, 2=Severe) ---
static gKInj_Zone[MAX_PLAYERS][4];
static gKInj_LastLegWarn[MAX_PLAYERS] = {0, ...};
static gKInj_Target[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};

// --- 4. Prison Labor & DOJ ---
static gKPris_LastWork[MAX_PLAYERS] = {0, ...};
static bool:gKPris_Working[MAX_PLAYERS] = {false, ...};
static gKDOJ_RowID[MAX_PLAYERS][4];
static gKDOJ_RowTarget[MAX_PLAYERS][4];
static gKDOJ_SelRow[MAX_PLAYERS] = {-1, ...};

// --- Shared Minimalist Panel Lazy PTDs (0 idle PTDs!) ---
static gKLF_UIMode[MAX_PLAYERS] = {KLF_UI_NONE, ...};
static gKLF_OpenTick[MAX_PLAYERS] = {0, ...};
static gKLF_ActiveEvIdx[MAX_PLAYERS] = {-1, ...};
static PlayerText:gKLF_TD[MAX_PLAYERS][KLF_MAX_PTD];
static gKLF_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gKLF_BtnClose[MAX_PLAYERS];
static PlayerText:gKLF_BtnAct[MAX_PLAYERS][5];
static PlayerText:gKLF_BtnRow[MAX_PLAYERS][4];

static gKLF_TickTimer = -1;

// ========================= HELPERS =========================

static KLF_GetCaliber(weaponid, dest[], maxLen)
{
    switch (weaponid) {
        case 22, 23, 28, 29, 32: format(dest, maxLen, "9mm Parabellum");
        case 24: format(dest, maxLen, ".50 AE Magnum");
        case 25, 26, 27: format(dest, maxLen, "12-Gauge Buckshot");
        case 30: format(dest, maxLen, "7.62x39mm Rifle");
        case 31: format(dest, maxLen, "5.56mm NATO");
        case 33, 34: format(dest, maxLen, ".308 Winchester");
        default: format(dest, maxLen, "Trauma / Senjata Tajam");
    }
    return 1;
}

static KLF_GetWeaponLabel(weaponid, dest[], maxLen)
{
    if (weaponid >= 1 && weaponid <= 46) {
        GetWeaponName(weaponid, dest, maxLen);
        if (!isnull(dest)) return 1;
    }
    format(dest, maxLen, "Unknown");
    return 1;
}

static KLF_ClearEvidenceSlot(idx)
{
    if (idx < 0 || idx >= KEV_MAX_DROPS) return 0;
    if (gKEv_Drops[idx][kevObj] != INVALID_OBJECT_ID && IsValidDynamicObject(gKEv_Drops[idx][kevObj])) {
        DestroyDynamicObject(gKEv_Drops[idx][kevObj]);
    }
    if (gKEv_Drops[idx][kevLabel] != Text3D:INVALID_3DTEXT_ID && IsValidDynamic3DTextLabel(gKEv_Drops[idx][kevLabel])) {
        DestroyDynamic3DTextLabel(gKEv_Drops[idx][kevLabel]);
    }
    gKEv_Drops[idx][kevObj] = INVALID_OBJECT_ID;
    gKEv_Drops[idx][kevLabel] = Text3D:INVALID_3DTEXT_ID;
    gKEv_Drops[idx][kevUsed] = false;
    return 1;
}

static KLF_SpawnEvidence(evType, Float:x, Float:y, Float:z, vw, intr, weaponid, suspectid)
{
    new idx = -1;
    for (new i = 0; i < KEV_MAX_DROPS; i++) {
        if (!gKEv_Drops[i][kevUsed]) { idx = i; break; }
    }
    if (idx == -1) {
        idx = gKEv_NextSlot;
        gKEv_NextSlot = (gKEv_NextSlot + 1) % KEV_MAX_DROPS;
        KLF_ClearEvidenceSlot(idx);
    }

    gKEv_Drops[idx][kevUsed] = true;
    gKEv_Drops[idx][kevType] = evType;
    gKEv_Drops[idx][kevX] = x;
    gKEv_Drops[idx][kevY] = y;
    gKEv_Drops[idx][kevZ] = z - 0.88;
    gKEv_Drops[idx][kevVW] = vw;
    gKEv_Drops[idx][kevInt] = intr;
    gKEv_Drops[idx][kevWeapon] = weaponid;
    gKEv_Drops[idx][kevSerial] = 1000 + ((PlayerData[suspectid][pID] * 37 + weaponid * 19) % 8999);
    gKEv_Drops[idx][kevSuspectCharID] = PlayerData[suspectid][pID];
    format(gKEv_Drops[idx][kevSuspectName], 24, "%s", ReturnName(suspectid, 0));
    gKEv_Drops[idx][kevWoreGloves] = gKEv_WearingGloves[suspectid];
    gKEv_Drops[idx][kevExpireAt] = gettime() + 900; // 15 minutes

    new model = (evType == KEV_TYPE_CASING) ? 19613 : 19834;
    gKEv_Drops[idx][kevObj] = CreateDynamicObject(model, x, y, z - 0.88, 0.0, 0.0, float(random(360)), vw, intr, -1, 25.0);
    gKEv_Drops[idx][kevLabel] = CreateDynamic3DTextLabel(
        (evType == KEV_TYPE_CASING) ? "[BUKTI: SELONGSONG PELURU]\n{D8F3DC}SAPD [ALT/N] Scan | Pemutih /bersihkantkp" : "[BUKTI: BERCAK DARAH TKP]\n{D8F3DC}SAPD [ALT/N] Scan | Pemutih /bersihkantkp",
        (evType == KEV_TYPE_CASING) ? 0xFBBF24CC : 0xEF4444CC,
        x, y, z - 0.60, 6.0, INVALID_PLAYER_ID, INVALID_VEHICLE_ID, 0, vw, intr);
    return idx;
}

static KLF_FindNearEvidence(playerid)
{
    new vw = GetPlayerVirtualWorld(playerid), intr = GetPlayerInterior(playerid);
    for (new i = 0; i < KEV_MAX_DROPS; i++) {
        if (!gKEv_Drops[i][kevUsed] || gKEv_Drops[i][kevVW] != vw || gKEv_Drops[i][kevInt] != intr) continue;
        if (IsPlayerInRangeOfPoint(playerid, 2.8, gKEv_Drops[i][kevX], gKEv_Drops[i][kevY], gKEv_Drops[i][kevZ] + 0.88)) {
            return i;
        }
    }
    return -1;
}

forward KajurForensic_HasNear(playerid);
public KajurForensic_HasNear(playerid)
{
    if (KLF_FindNearEvidence(playerid) != -1) {
        if (GetFactionType(playerid) == FACTION_POLICE && PlayerData[playerid][pOnDuty]) return 1;
        if (Inventory_Count(playerid, "Bleach") > 0) return 2;
    }
    return 0;
}

// ========================= LAZY PANEL BUILDERS =========================

static PlayerText:KLF_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, const tex[], col, bool:sel = false)
{
    if (gKLF_TDCount[playerid] >= KLF_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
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
    gKLF_TD[playerid][gKLF_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:KLF_AddText(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKLF_TDCount[playerid] >= KLF_MAX_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawBackgroundColor(playerid, td, 140);
    PlayerTextDrawSetProportional(playerid, td, 1);
    gKLF_TD[playerid][gKLF_TDCount[playerid]++] = td;
    return td;
}

static KLF_DestroyUI(playerid)
{
    for (new i = 0; i < gKLF_TDCount[playerid]; i++) {
        if (gKLF_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gKLF_TD[playerid][i]);
            gKLF_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gKLF_TDCount[playerid] = 0;
    gKLF_BtnClose[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 5; i++) gKLF_BtnAct[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 4; i++) gKLF_BtnRow[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

KajurForensic_CloseUI(playerid, bool:cancelSel = true)
{
    if (gKLF_UIMode[playerid] == KLF_UI_NONE) return 0;
    KLF_DestroyUI(playerid);
    gKLF_UIMode[playerid] = KLF_UI_NONE;
    gKLF_ActiveEvIdx[playerid] = -1;
    gKInj_Target[playerid] = INVALID_PLAYER_ID;
    KajurUI_SetModalBusy(playerid, false);
    if (cancelSel && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

static KLF_ShowAll(playerid)
{
    KajurUI_SetModalBusy(playerid, true);
    for (new i = 0; i < gKLF_TDCount[playerid]; i++) {
        if (gKLF_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKLF_TD[playerid][i]);
    }
    return 1;
}

// ========================= UI 1: FORENSIC SCANNER TEXTDRAW =========================

static KLF_OpenForensicUI(playerid, evIdx)
{
    if (evIdx < 0 || evIdx >= KEV_MAX_DROPS || !gKEv_Drops[evIdx][kevUsed]) return 0;
    KajurForensic_CloseUI(playerid, false);

    gKLF_UIMode[playerid] = KLF_UI_FORENSIC;
    gKLF_ActiveEvIdx[playerid] = evIdx;
    gKLF_OpenTick[playerid] = GetTickCount();

    // Compact Minimalist Kajur Card (x=196..444, y=132..320)
    KLF_AddSprite(playerid, 196.0, 132.0, 248.0, 188.0, "LD_SPAC:white", 0x07120BE2);
    KLF_AddSprite(playerid, 196.0, 132.0, 248.0,  24.0, "LD_SPAC:white", 0x0E2B19F0);
    KLF_AddSprite(playerid, 196.0, 132.0, 248.0,   2.0, "LD_SPAC:white", 0x52FF2EFF);
    KLF_AddText(playerid, 206.0, 138.5, "SAPD FORENSIC LAB SCANNER", 2, 0.16, 0.88, 1, 0xF8FAFCFF);

    gKLF_BtnClose[playerid] = KLF_AddSprite(playerid, 422.0, 136.0, 16.0, 15.0, "LD_SPAC:white", 0xDC2626FF, true);
    KLF_AddText(playerid, 430.0, 138.0, "X", 2, 0.15, 0.85, 2, 0xFFFFFFFF);

    new wpnLbl[28], cal[28], dnaStr[48];
    KLF_GetWeaponLabel(gKEv_Drops[evIdx][kevWeapon], wpnLbl, sizeof(wpnLbl));
    KLF_GetCaliber(gKEv_Drops[evIdx][kevWeapon], cal, sizeof(cal));

    if (gKEv_Drops[evIdx][kevType] == KEV_TYPE_CASING && gKEv_Drops[evIdx][kevWoreGloves]) {
        format(dnaStr, sizeof(dnaStr), "~y~TIDAK TERDETEKSI (SARUNG TANGAN)");
    } else {
        format(dnaStr, sizeof(dnaStr), "~g~COCOK: %s", gKEv_Drops[evIdx][kevSuspectName]);
    }

    KLF_AddText(playerid, 208.0, 166.0, sprintf("JENIS SAMPEL: ~g~~h~%s", (gKEv_Drops[evIdx][kevType] == KEV_TYPE_CASING) ? "SELONGSONG PELURU" : "BERCAK DARAH TKP"), 1, 0.175, 0.90, 1, 0xE2E8F0FF);
    KLF_AddText(playerid, 208.0, 185.0, sprintf("SENJATA / KALIBER: ~w~%s (%s)", wpnLbl, cal), 1, 0.165, 0.85, 1, 0x86B896FF);
    KLF_AddText(playerid, 208.0, 204.0, sprintf("SERIAL TERCATAT: ~g~~h~WPN-%04d", gKEv_Drops[evIdx][kevSerial]), 1, 0.165, 0.85, 1, 0x86B896FF);
    KLF_AddText(playerid, 208.0, 223.0, sprintf("SIDIK JARI / DNA: %s", dnaStr), 1, 0.165, 0.85, 1, 0x86B896FF);
    KLF_AddText(playerid, 208.0, 242.0, sprintf("LOKASI TKP: ~w~%s", GetLocation(gKEv_Drops[evIdx][kevX], gKEv_Drops[evIdx][kevY], gKEv_Drops[evIdx][kevZ])), 1, 0.165, 0.85, 1, 0x86B896FF);

    gKLF_BtnAct[playerid][0] = KLF_AddSprite(playerid, 208.0, 276.0, 118.0, 28.0, "LD_SPAC:white", 0x16B81AFF, true);
    KLF_AddText(playerid, 267.0, 284.0, "SIMPAN KE MDT", 2, 0.145, 0.80, 2, 0xFFFFFFFF);

    gKLF_BtnAct[playerid][1] = KLF_AddSprite(playerid, 332.0, 276.0, 100.0, 28.0, "LD_SPAC:white", 0x1E3A29FF, true);
    KLF_AddText(playerid, 382.0, 284.0, "AMANKAN BUKTI", 2, 0.140, 0.78, 2, 0xFFFFFFFF);

    KLF_ShowAll(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

// ========================= UI 2: BODY-PART INJURY & SAFD MEDICAL DIAGNOSTIC =========================

static KLF_RenderInjuryUI(playerid)
{
    new targetid = gKInj_Target[playerid];
    if (!IsPlayerConnected(targetid)) {
        KajurForensic_CloseUI(playerid, true);
        return 0;
    }

    KLF_DestroyUI(playerid);
    gKLF_UIMode[playerid] = KLF_UI_INJURY;

    KLF_AddSprite(playerid, 190.0, 124.0, 260.0, 214.0, "LD_SPAC:white", 0x07120BE2);
    KLF_AddSprite(playerid, 190.0, 124.0, 260.0,  24.0, "LD_SPAC:white", 0x0E2B19F0);
    KLF_AddSprite(playerid, 190.0, 124.0, 260.0,   2.0, "LD_SPAC:white", 0x10B981FF);
    KLF_AddText(playerid, 200.0, 130.5, sprintf("DIAGNOSA LUKA - %s", ReturnName(targetid, 0)), 2, 0.155, 0.85, 1, 0xF8FAFCFF);

    gKLF_BtnClose[playerid] = KLF_AddSprite(playerid, 428.0, 128.0, 16.0, 15.0, "LD_SPAC:white", 0xDC2626FF, true);
    KLF_AddText(playerid, 436.0, 130.0, "X", 2, 0.15, 0.85, 2, 0xFFFFFFFF);

    static const zNames[4][18] = { "KEPALA (HEAD)", "BADAN (TORSO)", "TANGAN (ARMS)", "KAKI (LEGS)" };
    static const zCures[4][28] = { "Obat: Painkiller / Medis", "Obat: Medkit / Infus", "Obat: Perban / Bandage", "Obat: Perban / Splint" };

    for (new z = 0; z < 4; z++) {
        new Float:zy = 158.0 + (float(z) * 35.0);
        new lvl = gKInj_Zone[targetid][z];
        new colSt = (lvl == 0) ? 0x16A34AFF : ((lvl == 1) ? 0xD97706FF : 0xDC2626FF);
        new stTxt[16];
        format(stTxt, sizeof(stTxt), (lvl == 0) ? "SEHAT" : ((lvl == 1) ? "MEMAR" : "LUKA BERAT"));

        KLF_AddSprite(playerid, 200.0, zy, 240.0, 30.0, "LD_SPAC:white", 0x0E2B19CC);
        KLF_AddSprite(playerid, 200.0, zy,   3.0, 30.0, "LD_SPAC:white", colSt);
        KLF_AddText(playerid, 209.0, zy + 4.0,  zNames[z], 2, 0.135, 0.72, 1, 0xF8FAFCFF);
        KLF_AddText(playerid, 209.0, zy + 16.0, zCures[z], 1, 0.125, 0.65, 1, 0x86B896FF);

        // Status pill or clickable RAWAT button if injured
        gKLF_BtnAct[playerid][z] = KLF_AddSprite(playerid, 364.0, zy + 5.0, 70.0, 20.0, "LD_SPAC:white", colSt, (lvl > 0));
        KLF_AddText(playerid, 399.0, zy + 9.5, (lvl > 0) ? sprintf("OBATI (%s)", stTxt) : "SEHAT", 2, 0.105, 0.58, 2, 0xFFFFFFFF);
    }

    KLF_AddText(playerid, 320.0, 304.0, "Klik tombol merah/kuning untuk obati (SAFD On-Duty / pakai Bandage/Medkit)", 1, 0.125, 0.65, 2, 0x8EFF78FF);
    KLF_ShowAll(playerid);
    return 1;
}

// ========================= UI 3: DOJ COURTROOM / APPEAL PANEL =========================

static KLF_RenderDOJUI(playerid)
{
    KLF_DestroyUI(playerid);
    gKLF_UIMode[playerid] = KLF_UI_DOJ;

    KLF_AddSprite(playerid, 160.0, 120.0, 320.0, 224.0, "LD_SPAC:white", 0x07120BE6);
    KLF_AddSprite(playerid, 160.0, 120.0, 320.0,  24.0, "LD_SPAC:white", 0x12261AF2);
    KLF_AddSprite(playerid, 160.0, 120.0, 320.0,   2.0, "LD_SPAC:white", 0xF59E0BFF);
    KLF_AddText(playerid, 170.0, 126.5, "DOJ COURTROOM - PANEL BANDING & SIDANG", 2, 0.155, 0.85, 1, 0xF8FAFCFF);

    gKLF_BtnClose[playerid] = KLF_AddSprite(playerid, 458.0, 124.0, 16.0, 15.0, "LD_SPAC:white", 0xDC2626FF, true);
    KLF_AddText(playerid, 466.0, 126.0, "X", 2, 0.15, 0.85, 2, 0xFFFFFFFF);

    for (new r = 0; r < 4; r++) { gKDOJ_RowID[playerid][r] = 0; gKDOJ_RowTarget[playerid][r] = 0; }

    new Cache:res = mysql_query(g_iHandle,
        "SELECT `id`, `inmate_char_id`, `inmate_name`, `reason` FROM `kajur_doj_appeals` WHERE `status` = 0 ORDER BY `id` DESC LIMIT 4");
    new rows = cache_num_rows();
    if (rows == 0) {
        KLF_AddText(playerid, 320.0, 215.0, "Tidak ada pengajuan banding tahanan yang menunggu sidang.", 1, 0.15, 0.80, 2, 0x86B896FF);
    } else {
        for (new r = 0; r < rows && r < 4; r++) {
            new aid, cid, iname[24], reas[64];
            cache_get_value_name_int(r, "id", aid);
            cache_get_value_name_int(r, "inmate_char_id", cid);
            cache_get_value_name(r, "inmate_name", iname, sizeof(iname));
            cache_get_value_name(r, "reason", reas, sizeof(reas));

            gKDOJ_RowID[playerid][r] = aid;
            gKDOJ_RowTarget[playerid][r] = cid;

            new Float:ry = 152.0 + (float(r) * 36.0);
            new bool:sel = (gKDOJ_SelRow[playerid] == r);
            gKLF_BtnRow[playerid][r] = KLF_AddSprite(playerid, 170.0, ry, 300.0, 32.0, "LD_SPAC:white", sel ? 0x12261AEE : 0x0E2B19CC, true);
            KLF_AddText(playerid, 178.0, ry + 4.0,  sprintf("#%d  %s", aid, iname), 2, 0.135, 0.72, 1, 0xFBBF24FF);
            KLF_AddText(playerid, 178.0, ry + 16.5, reas, 1, 0.125, 0.65, 1, 0xE2E8F0FF);
        }
    }
    cache_delete(res);

    // Decision Buttons
    gKLF_BtnAct[playerid][0] = KLF_AddSprite(playerid, 170.0, 306.0, 96.0, 26.0, "LD_SPAC:white", 0x16B81AFF, true);
    KLF_AddText(playerid, 218.0, 313.5, "POTONG 50%", 2, 0.13, 0.72, 2, 0xFFFFFFFF);

    gKLF_BtnAct[playerid][1] = KLF_AddSprite(playerid, 272.0, 306.0, 96.0, 26.0, "LD_SPAC:white", 0x16A34AFF, true);
    KLF_AddText(playerid, 320.0, 313.5, "BEBAS BERSYARAT", 2, 0.12, 0.68, 2, 0xFFFFFFFF);

    gKLF_BtnAct[playerid][2] = KLF_AddSprite(playerid, 374.0, 306.0, 96.0, 26.0, "LD_SPAC:white", 0xDC2626FF, true);
    KLF_AddText(playerid, 422.0, 313.5, "TOLAK BANDING", 2, 0.125, 0.70, 2, 0xFFFFFFFF);

    KLF_ShowAll(playerid);
    return 1;
}

// ========================= LIVE BODYCAM HUD =========================

static KBC_HideHUD(playerid)
{
    if (gKBC_BoxTD[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKBC_BoxTD[playerid]); gKBC_BoxTD[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKBC_TxtTD[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKBC_TxtTD[playerid]); gKBC_TxtTD[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    gKBC_Active[playerid] = false;
    return 1;
}

static KBC_ShowHUD(playerid)
{
    KBC_HideHUD(playerid);
    gKBC_Active[playerid] = true;

    new h, m, s;
    gettime(h, m, s);

    gKBC_BoxTD[playerid] = CreatePlayerTextDraw(playerid, 492.0, 174.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKBC_BoxTD[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKBC_BoxTD[playerid], 134.0, 26.0);
    PlayerTextDrawColor(playerid, gKBC_BoxTD[playerid], 0x07120BD0);
    PlayerTextDrawShow(playerid, gKBC_BoxTD[playerid]);

    gKBC_TxtTD[playerid] = CreatePlayerTextDraw(playerid, 497.0, 177.0,
        sprintf("~r~REC ~w~AXON BODY 3 - SAPD~n~~b~~h~%s  ~w~%02d:%02d:%02d", ReturnName(playerid, 0), h, m, s));
    PlayerTextDrawFont(playerid, gKBC_TxtTD[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKBC_TxtTD[playerid], 0.135, 0.68);
    PlayerTextDrawColor(playerid, gKBC_TxtTD[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKBC_TxtTD[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKBC_TxtTD[playerid], 0);
    PlayerTextDrawShow(playerid, gKBC_TxtTD[playerid]);
    return 1;
}

// ========================= BLEACH & PRISON LABOR CALLBACKS =========================

forward KLF_FinishBleach(playerid);
public KLF_FinishBleach(playerid)
{
    new idx = gKEv_CleaningIdx[playerid];
    gKEv_CleaningIdx[playerid] = -1;
    if (!IsPlayerConnected(playerid)) return 0;
    if (idx < 0 || idx >= KEV_MAX_DROPS || !gKEv_Drops[idx][kevUsed]) return 0;
    if (Inventory_Count(playerid, "Bleach") < 1) return 0;

    Inventory_Remove(playerid, "Bleach", 1);
    KLF_ClearEvidenceSlot(idx);
    ShowKajurToast(playerid, TOAST_SUCCESS, "TKP DIBERSIHKAN", "Bukti forensik di lantai berhasil dihapus pakai Bleach!", 4000);
    return 1;
}

forward KLF_FinishPrisonWork(playerid);
public KLF_FinishPrisonWork(playerid)
{
    gKPris_Working[playerid] = false;
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pJailTime] <= 0) return 0;

    new cut = 60;
    if (PlayerData[playerid][pJailTime] > cut) PlayerData[playerid][pJailTime] -= cut;
    else PlayerData[playerid][pJailTime] = 1;
    GiveMoney(playerid, 15);
    gKPris_LastWork[playerid] = gettime() + 45;

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "KERJA SOSIAL SELESAI",
        sprintf("Masa tahanan dipotong -60 detik! Bonus kantin +$15 (Sisa: %d dtk).", PlayerData[playerid][pJailTime]), 4500);
    return 1;
}

// ========================= CLICK HANDLERS =========================

forward KajurForensic_OnClickTD(playerid, Text:clickedid);
public KajurForensic_OnClickTD(playerid, Text:clickedid)
{
    if (gKLF_UIMode[playerid] == KLF_UI_NONE) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKLF_OpenTick[playerid] < 350) return 1;
        KajurForensic_CloseUI(playerid, false);
        return 1;
    }
    return 0;
}

forward KajurForensic_OnClickPTD(playerid, PlayerText:playertextid);
public KajurForensic_OnClickPTD(playerid, PlayerText:playertextid)
{
    new mode = gKLF_UIMode[playerid];
    if (mode == KLF_UI_NONE) return 0;

    if (playertextid == gKLF_BtnClose[playerid]) {
        KajurForensic_CloseUI(playerid, true);
        return 1;
    }

    if (mode == KLF_UI_FORENSIC) {
        new idx = gKLF_ActiveEvIdx[playerid];
        if (playertextid == gKLF_BtnAct[playerid][0] && idx >= 0 && idx < KEV_MAX_DROPS && gKEv_Drops[idx][kevUsed]) {
            new wpnLbl[28], cal[28], charges[160], q[384];
            KLF_GetWeaponLabel(gKEv_Drops[idx][kevWeapon], wpnLbl, sizeof(wpnLbl));
            KLF_GetCaliber(gKEv_Drops[idx][kevWeapon], cal, sizeof(cal));
            new suspName[24];
            if (gKEv_Drops[idx][kevType] == KEV_TYPE_CASING && gKEv_Drops[idx][kevWoreGloves]) {
                format(suspName, sizeof(suspName), "UNKNOWN (GLOVES)");
            } else {
                format(suspName, sizeof(suspName), "%s", gKEv_Drops[idx][kevSuspectName]);
            }
            format(charges, sizeof(charges), "[FORENSIK] %s - Senjata: %s (%s) - Serial WPN-%04d - Lokasi: %s",
                (gKEv_Drops[idx][kevType] == KEV_TYPE_CASING) ? "Selongsong" : "Darah TKP", wpnLbl, cal, gKEv_Drops[idx][kevSerial],
                GetLocation(gKEv_Drops[idx][kevX], gKEv_Drops[idx][kevY], gKEv_Drops[idx][kevZ]));

            mysql_format(g_iHandle, q, sizeof(q),
                "INSERT INTO `kajur_mdt_reports` (`suspect_char_id`, `suspect_name`, `officer_name`, `title`, `charges`, `fine`, `jail_mins`, `created_at`) \
                 VALUES (%d, '%e', '%e', 'Bukti Forensik TKP', '%e', 0, 0, %d)",
                (gKEv_Drops[idx][kevWoreGloves] && gKEv_Drops[idx][kevType] == KEV_TYPE_CASING) ? 0 : gKEv_Drops[idx][kevSuspectCharID],
                suspName, ReturnName(playerid, 0), charges, gettime());
            mysql_tquery(g_iHandle, q);

            KLF_ClearEvidenceSlot(idx);
            KajurForensic_CloseUI(playerid, true);
            ShowKajurToast(playerid, TOAST_SUCCESS, "TERSIMPAN KE MDT", "Sampel forensik resmi tercatat di berkas MDT SAPD!", 4500);
            return 1;
        }
        if (playertextid == gKLF_BtnAct[playerid][1] && idx >= 0 && idx < KEV_MAX_DROPS) {
            KLF_ClearEvidenceSlot(idx);
            KajurForensic_CloseUI(playerid, true);
            ShowKajurToast(playerid, TOAST_INFO, "BUKTI DIAMANKAN", "Sampel TKP telah disita ke kantong bukti.", 3500);
            return 1;
        }
    } else if (mode == KLF_UI_INJURY) {
        new targetid = gKInj_Target[playerid];
        if (!IsPlayerConnected(targetid)) { KajurForensic_CloseUI(playerid, true); return 1; }
        for (new z = 0; z < 4; z++) {
            if (playertextid == gKLF_BtnAct[playerid][z] && gKInj_Zone[targetid][z] > 0) {
                new bool:isMedic = (GetFactionType(playerid) == FACTION_MEDIC && PlayerData[playerid][pOnDuty]);
                if (!isMedic) {
                    // Self / citizen first-aid requires Bandage or Medkit
                    if (Inventory_Count(playerid, "Bandage") > 0) Inventory_Remove(playerid, "Bandage", 1);
                    else if (Inventory_Count(playerid, "Medkit") > 0) Inventory_Remove(playerid, "Medkit", 1);
                    else if (Inventory_Count(playerid, "Painkiller") > 0) Inventory_Remove(playerid, "Painkiller", 1);
                    else return SendErrorMessage(playerid, "Kamu butuh item Bandage/Painkiller/Medkit (atau panggil Medis SAFD)!");
                }
                gKInj_Zone[targetid][z] = 0;
                if (z == 0) SetPlayerDrunkLevel(targetid, 0);
                new Float:hp; GetPlayerHealth(targetid, hp);
                if (hp < 100.0) SetPlayerHealth(targetid, (hp + 20.0 > 100.0) ? 100.0 : (hp + 20.0));
                PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
                ShowKajurToast(playerid, TOAST_SUCCESS, "LUKA DIOBATI", sprintf("Zona tubuh %s berhasil ditangani!", ReturnName(targetid, 0)), 3500);
                if (targetid != playerid) ShowKajurToast(targetid, TOAST_SUCCESS, "PERAWATAN MEDIS", sprintf("%s mengobati lukamu dengan baik.", ReturnName(playerid, 0)), 3500);
                KLF_RenderInjuryUI(playerid);
                return 1;
            }
        }
    } else if (mode == KLF_UI_DOJ) {
        for (new r = 0; r < 4; r++) {
            if (playertextid == gKLF_BtnRow[playerid][r] && gKDOJ_RowID[playerid][r] > 0) {
                gKDOJ_SelRow[playerid] = r;
                KLF_RenderDOJUI(playerid);
                return 1;
            }
        }
        new sel = gKDOJ_SelRow[playerid];
        if (sel >= 0 && sel < 4 && gKDOJ_RowID[playerid][sel] > 0) {
            new aid = gKDOJ_RowID[playerid][sel];
            new tcid = gKDOJ_RowTarget[playerid][sel];
            new decision = -1;
            if (playertextid == gKLF_BtnAct[playerid][0]) decision = 1; // Cut 50%
            else if (playertextid == gKLF_BtnAct[playerid][1]) decision = 2; // Parole/Release
            else if (playertextid == gKLF_BtnAct[playerid][2]) decision = 3; // Reject

            if (decision != -1) {
                new q[196];
                mysql_format(g_iHandle, q, sizeof(q), "UPDATE `kajur_doj_appeals` SET `status` = %d, `judge_name` = '%e' WHERE `id` = %d",
                    decision, ReturnName(playerid, 0), aid);
                mysql_tquery(g_iHandle, q);

                foreach (new p : Player) {
                    if (IsPlayerConnected(p) && PlayerData[p][pID] == tcid && PlayerData[p][pJailTime] > 0) {
                        if (decision == 1) {
                            PlayerData[p][pJailTime] = (PlayerData[p][pJailTime] / 2) + 1;
                            ShowKajurToast(p, TOAST_SUCCESS, "PUTUSAN DOJ", sprintf("Hakim %s memotong masa tahananmu 50%%!", ReturnName(playerid, 0)), 5000);
                        } else if (decision == 2) {
                            PlayerData[p][pJailTime] = 1;
                            ShowKajurToast(p, TOAST_SUCCESS, "PUTUSAN DOJ", sprintf("Hakim %s mengabulkan bebas bersyaratmu!", ReturnName(playerid, 0)), 5000);
                        } else {
                            ShowKajurToast(p, TOAST_ERROR, "BANDING DITOLAK", sprintf("Hakim %s menolak permohonan bandingmu.", ReturnName(playerid, 0)), 5000);
                        }
                        break;
                    }
                }
                gKDOJ_SelRow[playerid] = -1;
                ShowKajurToast(playerid, TOAST_SUCCESS, "PUTUSAN DICATAT", "Keputusan sidang DOJ telah diterapkan.", 3500);
                KLF_RenderDOJUI(playerid);
                return 1;
            }
        }
    }
    return 0;
}

// ========================= COMMANDS =========================

CMD:forensik(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_POLICE || !PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Khusus petugas SAPD On-Duty.");
    new idx = KLF_FindNearEvidence(playerid);
    if (idx == -1) return SendErrorMessage(playerid, "Tidak ada bukti forensik (selongsong/darah) di dekatmu.");
    KLF_OpenForensicUI(playerid, idx);
    return 1;
}

CMD:beliglove(playerid, params[])
{
    if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0)
        return SendErrorMessage(playerid, "Kamu tidak bisa membeli item dalam kondisi ini.");
    if (Business_Inside(playerid) == -1 && !CallLocalFunction("KajurBM_IsNear", "df", playerid, 6.0) && AccountData[playerid][pAdmin] < 5)
        return SendErrorMessage(playerid, "Kunjungi toko 24/7 atau Black Market untuk membeli Gloves!");
    if (GetMoney(playerid) < 80) return SendErrorMessage(playerid, "Harga Sarung Tangan (Gloves) adalah $80 cash.");
    if (Inventory_Add(playerid, "Gloves", 19036, 1) == -1) return 1;
    GiveMoney(playerid, -80);
    ShowKajurToast(playerid, TOAST_SUCCESS, "GLOVES DIBELI", "Ketik /pakaiglove sebelum beraksi untuk menyembunyikan sidik jari!", 4000);
    return 1;
}

CMD:pakaiglove(playerid, params[])
{
    if (gKEv_WearingGloves[playerid]) {
        gKEv_WearingGloves[playerid] = false;
        ShowKajurToast(playerid, TOAST_INFO, "GLOVES DILEPAS", "Sarung tangan dilepas.", 3000);
        return 1;
    }
    if (Inventory_Count(playerid, "Gloves") < 1)
        return SendErrorMessage(playerid, "Kamu tidak punya item Gloves (beli via /beliglove $80).");
    Inventory_Remove(playerid, "Gloves", 1);
    gKEv_WearingGloves[playerid] = true;
    gKEv_GloveUses[playerid] = 10;
    cmd_ame(playerid, "memakai sarung tangan lateks hitam");
    ShowKajurToast(playerid, TOAST_SUCCESS, "GLOVES DIPAKAI", "Sidik jari tersembunyi untuk 10 tembakan/aksi!", 4000);
    return 1;
}

CMD:belibleach(playerid, params[])
{
    if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0)
        return SendErrorMessage(playerid, "Kamu tidak bisa membeli item dalam kondisi ini.");
    if (Business_Inside(playerid) == -1 && !CallLocalFunction("KajurBM_IsNear", "df", playerid, 6.0) && AccountData[playerid][pAdmin] < 5)
        return SendErrorMessage(playerid, "Kunjungi toko 24/7 atau Black Market untuk membeli Bleach!");
    if (GetMoney(playerid) < 100) return SendErrorMessage(playerid, "Harga pemutih (Bleach) pembersih TKP adalah $100 cash.");
    if (Inventory_Add(playerid, "Bleach", 19835, 1) == -1) return 1;
    GiveMoney(playerid, -100);
    ShowKajurToast(playerid, TOAST_SUCCESS, "BLEACH DIBELI", "Gunakan /bersihkantkp (atau [ALT/N]) dekat bukti darah/selongsong!", 4000);
    return 1;
}

CMD:bersihkantkp(playerid, params[])
{
    if (Inventory_Count(playerid, "Bleach") < 1)
        return SendErrorMessage(playerid, "Kamu butuh item Bleach (/belibleach $100) untuk menghapus bukti TKP.");
    new idx = KLF_FindNearEvidence(playerid);
    if (idx == -1) return SendErrorMessage(playerid, "Tidak ada bukti darah/selongsong di dekatmu.");

    gKEv_CleaningIdx[playerid] = idx;
    cmd_ame(playerid, "menyiram cairan pemutih untuk menghapus jejak TKP");
    KajurBar_Start(playerid, "MEMBERSIHKAN BUKTI TKP...", 4, "KLF_FinishBleach");
    return 1;
}

CMD:bodycam(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_POLICE || !PlayerData[playerid][pOnDuty])
        return SendErrorMessage(playerid, "Khusus petugas SAPD On-Duty.");

    if (gKBC_Active[playerid]) {
        KBC_HideHUD(playerid);
        ShowKajurToast(playerid, TOAST_INFO, "BODYCAM OFF", "Kamera AXON BODY 3 dimatikan.", 3000);
    } else {
        KBC_ShowHUD(playerid);
        cmd_ame(playerid, "mengaktifkan kamera AXON Bodycam di seragam");
        ShowKajurToast(playerid, TOAST_SUCCESS, "BODYCAM REC AKTIF", "Ketik /snap kapan saja untuk merekam Snapshot Bukti TKP ke MDT!", 4500);
    }
    return 1;
}

CMD:snap(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_POLICE || !PlayerData[playerid][pOnDuty] || !gKBC_Active[playerid])
        return SendErrorMessage(playerid, "Aktifkan /bodycam terlebih dahulu (khusus SAPD On-Duty).");
    if (gettime() - gKBC_LastSnap[playerid] < 15)
        return SendErrorMessage(playerid, "Tunggu %d detik sebelum mengambil snapshot baru.", 15 - (gettime() - gKBC_LastSnap[playerid]));

    gKBC_LastSnap[playerid] = gettime();
    new Float:px, Float:py, Float:pz;
    GetPlayerPos(playerid, px, py, pz);

    // Find closest non-police suspect within 15m
    new suspId = INVALID_PLAYER_ID, Float:bestD = 15.0;
    foreach (new p : Player) {
        if (!IsPlayerConnected(p) || p == playerid || GetFactionType(p) == FACTION_POLICE) continue;
        new Float:d = GetPlayerDistanceFromPoint(p, px, py, pz);
        if (d < bestD) { bestD = d; suspId = p; }
    }

    new suspName[24], suspCid = 0, wpnLbl[24];
    if (suspId != INVALID_PLAYER_ID) {
        format(suspName, sizeof(suspName), "%s", ReturnName(suspId, 0));
        suspCid = PlayerData[suspId][pID];
        KLF_GetWeaponLabel(GetPlayerWeapon(suspId), wpnLbl, sizeof(wpnLbl));
    } else {
        format(suspName, sizeof(suspName), "TKP Umum");
        format(wpnLbl, sizeof(wpnLbl), "-");
    }

    new vehid = GetNearestVehicleToPlayer(playerid, 12.0, false);
    new plate[24];
    if (IsValidVehicle(vehid)) GetVehicleNumberPlate(vehid, plate);
    else format(plate, sizeof(plate), "Tidak Ada");

    new charges[160], q[384];
    format(charges, sizeof(charges), "[BODYCAM VERIFIED] Lokasi: %s - Senjata: %s - Plat Terdekat: %s",
        GetLocation(px, py, pz), wpnLbl, plate);

    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_mdt_reports` (`suspect_char_id`, `suspect_name`, `officer_name`, `title`, `charges`, `fine`, `jail_mins`, `created_at`) \
         VALUES (%d, '%e', '%e', 'Bodycam Evidence Snapshot', '%e', 0, 0, %d)",
        suspCid, suspName, ReturnName(playerid, 0), charges, gettime());
    mysql_tquery(g_iHandle, q);

    PlayerPlaySound(playerid, 1132, 0.0, 0.0, 0.0); // Camera shutter sound!
    ShowKajurToast(playerid, TOAST_SUCCESS, "BODYCAM SNAPSHOT", sprintf("Bukti [%s - Plat: %s] tersimpan otomatis ke MDT!", suspName, plate), 4500);
    return 1;
}

CMD:cekluka(playerid, params[])
{
    gKInj_Target[playerid] = playerid;
    gKLF_OpenTick[playerid] = GetTickCount();
    KLF_RenderInjuryUI(playerid);
    SelectTextDraw(playerid, 0x10B981FF);
    return 1;
}

CMD:obati(playerid, params[])
{
    new targetid = playerid;
    if (!isnull(params)) {
        if (sscanf(params, "u", targetid) || !IsPlayerConnected(targetid))
            return SendErrorMessage(playerid, "Warga tujuan tidak ditemukan.");
        new Float:px, Float:py, Float:pz;
        GetPlayerPos(playerid, px, py, pz);
        if (!IsPlayerInRangeOfPoint(targetid, 4.5, px, py, pz))
            return SendErrorMessage(playerid, "Mendekatlah ke pasien (maks 4.5m).");
    }
    gKInj_Target[playerid] = targetid;
    gKLF_OpenTick[playerid] = GetTickCount();
    KLF_RenderInjuryUI(playerid);
    SelectTextDraw(playerid, 0x10B981FF);
    return 1;
}

CMD:kerjasosial(playerid, params[])
{
    if (PlayerData[playerid][pPrisoned] != 1 || PlayerData[playerid][pJailTime] <= 0)
        return SendErrorMessage(playerid, "Kerja sosial hanya untuk tahanan lapas yang sedang menjalani masa penjara.");
    if (gKPris_Working[playerid])
        return SendErrorMessage(playerid, "Kamu sedang mengerjakan tugas kerja sosial.");
    if (gettime() < gKPris_LastWork[playerid])
        return SendErrorMessage(playerid, "Istirahat dulu %d detik sebelum tugas kerja sosial berikutnya.", gKPris_LastWork[playerid] - gettime());

    gKPris_Working[playerid] = true;
    cmd_ame(playerid, "melakukan kerja sosial bersih-bersih & laundry lapas");
    KajurBar_Start(playerid, "KERJA SOSIAL LAPAS...", 4, "KLF_FinishPrisonWork");
    return 1;
}

CMD:banding(playerid, params[])
{
    if (PlayerData[playerid][pJailTime] <= 0)
        return SendErrorMessage(playerid, "Pengajuan banding DOJ hanya untuk warga yang sedang ditahan.");
    if (isnull(params) || strlen(params) < 5)
        return SendSyntaxMessage(playerid, "/banding [alasan permohonan keringanan / pembelaan]");

    new q[512];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_doj_appeals` (`inmate_char_id`, `inmate_name`, `reason`, `status`) VALUES (%d, '%e', '%e', 0)",
        PlayerData[playerid][pID], ReturnName(playerid, 0), params);
    mysql_tquery(g_iHandle, q);

    ShowKajurToast(playerid, TOAST_SUCCESS, "BANDING DIAJUKAN", "Permohonan bandingmu masuk ke Panel Sidang DOJ (/sidang)!", 4500);
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && (GetFactionType(p) == FACTION_GOV || (GetFactionType(p) == FACTION_POLICE && PlayerData[p][pFactionRank] >= 5))) {
            ShowKajurToast(p, TOAST_INFO, "DOJ BANDING BARU", sprintf("%s mengajukan banding tahanan (/sidang).", ReturnName(playerid, 0)), 4500);
        }
    }
    return 1;
}

CMD:sidang(playerid, params[])
{
    if (GetFactionType(playerid) != FACTION_GOV && !(GetFactionType(playerid) == FACTION_POLICE && PlayerData[playerid][pFactionRank] >= 5) && AccountData[playerid][pAdmin] < 4)
        return SendErrorMessage(playerid, "Khusus Hakim DOJ / Pemerintah / Pimpinan SAPD (Rank 5+).");

    gKDOJ_SelRow[playerid] = -1;
    gKLF_OpenTick[playerid] = GetTickCount();
    KLF_RenderDOJUI(playerid);
    SelectTextDraw(playerid, 0xF59E0BFF);
    return 1;
}

// ========================= TICKER & HOOKS =========================

forward KLF_SecondTick();
public KLF_SecondTick()
{
    new now = gettime();
    // 1. Auto-clean expired 3D crime scene evidence
    for (new i = 0; i < KEV_MAX_DROPS; i++) {
        if (gKEv_Drops[i][kevUsed] && now >= gKEv_Drops[i][kevExpireAt]) {
            KLF_ClearEvidenceSlot(i);
        }
    }
    // 2. Update live Bodycam clock + Head injury subtle blur
    new h, m, s;
    gettime(h, m, s);
    foreach (new p : Player) {
        if (!IsPlayerConnected(p)) continue;
        if (gKBC_Active[p] && gKBC_TxtTD[p] != PlayerText:INVALID_TEXT_DRAW) {
            if (!PlayerData[p][pOnDuty]) { KBC_HideHUD(p); continue; }
            PlayerTextDrawSetString(p, gKBC_TxtTD[p],
                sprintf("~r~REC ~w~AXON BODY 3 - SAPD~n~~b~~h~%s  ~w~%02d:%02d:%02d", ReturnName(p, 0), h, m, s));
        }
        if (gKInj_Zone[p][0] >= 2 && IsPlayerSpawned(p) && !PlayerData[p][pInjured]) {
            if (GetPlayerDrunkLevel(p) < 2200) SetPlayerDrunkLevel(p, 2600);
        }
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_doj_appeals` (\
            `id` INT AUTO_INCREMENT PRIMARY KEY,\
            `inmate_char_id` INT NOT NULL,\
            `inmate_name` VARCHAR(24) NOT NULL,\
            `reason` VARCHAR(96) NOT NULL,\
            `status` TINYINT NOT NULL DEFAULT 0,\
            `judge_name` VARCHAR(24) NOT NULL DEFAULT '',\
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    for (new i = 0; i < KEV_MAX_DROPS; i++) {
        gKEv_Drops[i][kevUsed] = false;
        gKEv_Drops[i][kevObj] = INVALID_OBJECT_ID;
        gKEv_Drops[i][kevLabel] = Text3D:INVALID_3DTEXT_ID;
    }
    if (gKLF_TickTimer != -1) KillTimer(gKLF_TickTimer);
    gKLF_TickTimer = SetTimer("KLF_SecondTick", 1000, true);
    print("[Green Line Module] Forensik TKP 3D, Live Bodycam SAPD, Body-Part Injury & Prison/DOJ loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKLF_UIMode[playerid] = KLF_UI_NONE;
    gKLF_TDCount[playerid] = 0;
    for (new i = 0; i < KLF_MAX_PTD; i++) gKLF_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    gKBC_Active[playerid] = false;
    gKBC_BoxTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKBC_TxtTD[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKEv_WearingGloves[playerid] = false;
    gKEv_GloveUses[playerid] = 0;
    gKPris_Working[playerid] = false;
    for (new z = 0; z < 4; z++) gKInj_Zone[playerid][z] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurForensic_CloseUI(playerid, false);
    KBC_HideHUD(playerid);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    for (new z = 0; z < 4; z++) gKInj_Zone[playerid][z] = 0;
    SetPlayerDrunkLevel(playerid, 0);
    return 1;
}

hook OnPlayerWeaponShot(playerid, weaponid, hittype, hitid, Float:fX, Float:fY, Float:fZ)
{
    if (weaponid >= 22 && weaponid <= 34 && !(weaponid == 23 && PlayerData[playerid][pTazer]) && gettime() - gKEv_LastShotDrop[playerid] >= 3) {
        gKEv_LastShotDrop[playerid] = gettime();
        new Float:px, Float:py, Float:pz;
        GetPlayerPos(playerid, px, py, pz);
        KLF_SpawnEvidence(KEV_TYPE_CASING, px, py, pz, GetPlayerVirtualWorld(playerid), GetPlayerInterior(playerid), weaponid, playerid);
        if (gKEv_WearingGloves[playerid]) {
            if (--gKEv_GloveUses[playerid] <= 0) {
                gKEv_WearingGloves[playerid] = false;
                ShowKajurToast(playerid, TOAST_WARNING, "GLOVES ROBEK", "Sarung tanganmu robek! Sidik jari tidak lagi tersembunyi.", 3500);
            }
        }
    }
    return 1;
}

hook OnPlayerTakeDamage(playerid, issuerid, Float:amount, weaponid, bodypart)
{
    if (amount >= 10.0) {
        new zIdx = 1; // Torso default
        if (bodypart == 9) zIdx = 0;
        else if (bodypart == 5 || bodypart == 6) zIdx = 2;
        else if (bodypart == 7 || bodypart == 8) zIdx = 3;

        if (gKInj_Zone[playerid][zIdx] < 2) {
            gKInj_Zone[playerid][zIdx] = (amount >= 25.0) ? 2 : 1;
        }
        if (amount >= 18.0 && weaponid >= 1 && weaponid <= 34) {
            new Float:px, Float:py, Float:pz;
            GetPlayerPos(playerid, px, py, pz);
            KLF_SpawnEvidence(KEV_TYPE_BLOOD, px, py, pz, GetPlayerVirtualWorld(playerid), GetPlayerInterior(playerid), weaponid, playerid);
        }
    }
    return 1;
}

hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
    // Severe Leg injury: warn & interrupt sprint smoothly
    if (gKInj_Zone[playerid][3] >= 2 && GetPlayerState(playerid) == PLAYER_STATE_ONFOOT && (newkeys & KEY_SPRINT) && !(oldkeys & KEY_SPRINT)) {
        if (gettime() - gKInj_LastLegWarn[playerid] >= 6) {
            gKInj_LastLegWarn[playerid] = gettime();
            ApplyAnimation(playerid, "PED", "IDLE_tired", 4.1, 0, 1, 1, 0, 900, 1);
            ShowKajurToast(playerid, TOAST_WARNING, "KAKI LUKA BERAT", "Kaki terluka parah, susah berlari! Ketik /cekluka atau temui Medis.", 3500);
        }
    }
    return 1;
}
