/*==============================================================================
    Kajur Roleplay - Signature Rounded Document Cards UI
    (#1 e-KTP | #2 Kartu SIM & Lisensi | #3 STNK Kendaraan | #4 KTA Faksi/Badge)
    Developer: hotwill
    Module: modules/kajur/documents_ui.pwn

    Distinctive Kajur Visual Craftsmanship (Anti-AI-Slop):
      - True Rounded-Corner Smart Card Chassis (LD_BEAT:chit corners + Midnight-Navy)
      - 3-Layer Stacked Circular Portrait Medallion (Outer Glow Ring -> Mid Cobalt
        Ring -> Inner Obsidian Disc -> Live 3D Character Skin / 3D Painted Vehicle!)
      - Handcrafted Metallic EMV Smart-Chip Micro-Glyph
      - Circular Glowing Status Dots (Green = Valid, Red = Expired) for Licenses
      - Interactive Bottom Pill Tabs (KTP | SIM | STNK | KTA) + 1-Tap [TUNJUKKAN]
        button to display your live visual card directly on a nearby player's screen!
      - Floating Circular Close Medallion (X) + 350ms anti-race guard
      - Zero idle PlayerTextDraws (all PTDs created lazily on open, destroyed on close!)
==============================================================================*/

#if defined _KAJUR_DOCS_UI_INC
    #endinput
#endif
#define _KAJUR_DOCS_UI_INC

#define KDOC_TYPE_KTP       0
#define KDOC_TYPE_SIM       1
#define KDOC_TYPE_STNK      2
#define KDOC_TYPE_KTA       3

#define KDOC_MAX_GLOBAL     36
#define KDOC_MAX_LICDOTS    9

// Global static rounded smart-card frame, EMV chip, close (X) & tab pills
static Text:gKDoc_G[KDOC_MAX_GLOBAL];
static gKDoc_GCount = 0;

static Text:gKDoc_BtnClose;
static Text:gKDoc_BtnTab[4];
static Text:gKDoc_BtnShowNear;
static bool:gKDoc_GlobalCreated = false;

// Lazy Per-Player dynamic elements (ONLY allocated while a Document Card is open!)
static PlayerText:gKDoc_AccentBar[MAX_PLAYERS];
static PlayerText:gKDoc_RingTint[MAX_PLAYERS];
static PlayerText:gKDoc_RingMid[MAX_PLAYERS];
static PlayerText:gKDoc_RingInner[MAX_PLAYERS];
static PlayerText:gKDoc_HeaderTitle[MAX_PLAYERS];
static PlayerText:gKDoc_HeaderSub[MAX_PLAYERS];
static PlayerText:gKDoc_Portrait3D[MAX_PLAYERS];
static PlayerText:gKDoc_PhotoCaption[MAX_PLAYERS];
static PlayerText:gKDoc_BodyLeft[MAX_PLAYERS];
static PlayerText:gKDoc_BodyRight[MAX_PLAYERS];
static PlayerText:gKDoc_FooterNote[MAX_PLAYERS];
static PlayerText:gKDoc_LicDot[MAX_PLAYERS][KDOC_MAX_LICDOTS];

static bool:gKDoc_Open[MAX_PLAYERS] = {false, ...};
static bool:gKDoc_ViewingOther[MAX_PLAYERS] = {false, ...};
static gKDoc_CurType[MAX_PLAYERS] = {KDOC_TYPE_KTP, ...};
static gKDoc_OwnerID[MAX_PLAYERS] = {INVALID_PLAYER_ID, ...};
static gKDoc_VehSlot[MAX_PLAYERS] = {-1, ...};
static gKDoc_OpenTick[MAX_PLAYERS] = {0, ...};
static gKDoc_NextShowTime[MAX_PLAYERS] = {0, ...};

// ========================= GLOBAL SHAPE HELPERS =========================

static KDoc_AddSpr(Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (gKDoc_GCount >= KDOC_MAX_GLOBAL) return -1;
    new idx = gKDoc_GCount++;
    gKDoc_G[idx] = TextDrawCreate(x, y, tex);
    TextDrawFont(gKDoc_G[idx], 4);
    TextDrawTextSize(gKDoc_G[idx], w, h);
    TextDrawAlignment(gKDoc_G[idx], 1);
    TextDrawColor(gKDoc_G[idx], col);
    TextDrawSetShadow(gKDoc_G[idx], 0);
    TextDrawSetOutline(gKDoc_G[idx], 0);
    return idx;
}

static KDoc_AddTxt(Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKDoc_GCount >= KDOC_MAX_GLOBAL) return -1;
    new idx = gKDoc_GCount++;
    gKDoc_G[idx] = TextDrawCreate(x, y, txt);
    TextDrawFont(gKDoc_G[idx], font);
    TextDrawLetterSize(gKDoc_G[idx], lx, ly);
    TextDrawAlignment(gKDoc_G[idx], align);
    TextDrawColor(gKDoc_G[idx], col);
    TextDrawSetShadow(gKDoc_G[idx], 0);
    TextDrawSetOutline(gKDoc_G[idx], 0);
    TextDrawSetProportional(gKDoc_G[idx], 1);
    return idx;
}

static KDoc_CreateGlobal()
{
    if (gKDoc_GlobalCreated) return 1;
    gKDoc_GCount = 0;

    // --- 1. Outer Luminous Electric-Blue Rounded Border (x=184..456, y=126..306) ---
    new const colRim  = 0x0E2B19F0;
    new const colBody = 0x07120BF6;
    new const colCard = 0x0E2B19EE;

    KDoc_AddSpr(180.0, 122.0, 26.0, 28.0, "LD_BEAT:chit",  colRim);
    KDoc_AddSpr(434.0, 122.0, 26.0, 28.0, "LD_BEAT:chit",  colRim);
    KDoc_AddSpr(180.0, 282.0, 26.0, 28.0, "LD_BEAT:chit",  colRim);
    KDoc_AddSpr(434.0, 282.0, 26.0, 28.0, "LD_BEAT:chit",  colRim);
    KDoc_AddSpr(193.0, 126.0, 254.0, 180.0, "LD_SPAC:white", colRim);
    KDoc_AddSpr(184.0, 136.0, 272.0, 160.0, "LD_SPAC:white", colRim);

    // --- 2. Inner Midnight-Navy Glass Card Surface ---
    KDoc_AddSpr(183.0, 125.0, 22.0, 24.0, "LD_BEAT:chit",  colBody);
    KDoc_AddSpr(435.0, 125.0, 22.0, 24.0, "LD_BEAT:chit",  colBody);
    KDoc_AddSpr(183.0, 283.0, 22.0, 24.0, "LD_BEAT:chit",  colBody);
    KDoc_AddSpr(435.0, 283.0, 22.0, 24.0, "LD_BEAT:chit",  colBody);
    KDoc_AddSpr(194.0, 128.0, 252.0, 176.0, "LD_SPAC:white", colBody);
    KDoc_AddSpr(186.0, 137.0, 268.0, 158.0, "LD_SPAC:white", colBody);

    // --- 3. Holographic Subtle Security Wave & Right Bento Info Well ---
    KDoc_AddSpr(194.0, 133.0, 252.0, 28.0, "LD_SPAC:white", 0x22E6171A);
    KDoc_AddSpr(194.0, 162.0, 252.0,  1.2, "LD_SPAC:white", 0x52FF2E44);
    KDoc_AddSpr(286.0, 170.0, 158.0, 118.0, "LD_SPAC:white", colCard);

    // --- 4. Portrait Medallion Base Rings are created per-player after gKDoc_RingTint for proper Z-order ---

    // --- 5. Handcrafted Metallic EMV Smart-Chip Micro-Glyph (bottom-left of portrait) ---
    KDoc_AddSpr(200.0, 266.0, 20.0, 14.0, "LD_SPAC:white", 0xE2B857E0);
    KDoc_AddSpr(206.0, 266.0,  1.2, 14.0, "LD_SPAC:white", 0x07120BAA);
    KDoc_AddSpr(213.0, 266.0,  1.2, 14.0, "LD_SPAC:white", 0x07120BAA);
    KDoc_AddSpr(200.0, 272.5, 20.0,  1.2, "LD_SPAC:white", 0x07120BAA);

    // Subtle Kajur Republic Hologram Micro-Rings (stacked decorative circles in bottom-right corner!)
    KDoc_AddSpr(424.0, 268.0, 14.0, 15.0, "LD_POOL:ball", 0x52FF2E30);
    KDoc_AddSpr(431.0, 268.0, 14.0, 15.0, "LD_POOL:ball", 0x22E61744);

    // --- 6. Floating Circular Close Medallion (X) at Top-Right (cx=448, cy=134) ---
    KDoc_AddSpr(436.0, 121.0, 24.0, 26.0, "LD_POOL:ball", 0x52FF2EC0);
    gKDoc_BtnClose = TextDrawCreate(438.0, 123.2, "LD_POOL:ball");
    TextDrawFont(gKDoc_BtnClose, 4);
    TextDrawTextSize(gKDoc_BtnClose, 20.0, 21.6);
    TextDrawColor(gKDoc_BtnClose, 0x07120BF8);
    TextDrawSetSelectable(gKDoc_BtnClose, 1);
    KDoc_AddTxt(448.0, 129.0, "X", 2, 0.21, 0.98, 2, 0xF8FAFCFF);

    // --- 7. Bottom Detached Rounded Pill Tabs (KTP | SIM | STNK | KTA | TUNJUKKAN) ---
    static const tabLabels[4][8] = { "e-KTP", "SIM", "STNK", "KTA" };
    for (new t = 0; t < 4; t++) {
        new Float:tx = 192.0 + (float(t) * 44.0);
        KDoc_AddSpr(tx - 5.0, 312.0, 13.0, 16.0, "LD_BEAT:chit", 0x0E2B19F0);
        KDoc_AddSpr(tx + 30.0, 312.0, 13.0, 16.0, "LD_BEAT:chit", 0x0E2B19F0);

        gKDoc_BtnTab[t] = TextDrawCreate(tx + 19.0, 315.2, tabLabels[t]);
        TextDrawFont(gKDoc_BtnTab[t], 2);
        TextDrawLetterSize(gKDoc_BtnTab[t], 0.145, 0.72);
        TextDrawTextSize(gKDoc_BtnTab[t], 14.0, 38.0);
        TextDrawAlignment(gKDoc_BtnTab[t], 2);
        TextDrawColor(gKDoc_BtnTab[t], 0xE6FFE0FF);
        TextDrawUseBox(gKDoc_BtnTab[t], 1);
        TextDrawBoxColor(gKDoc_BtnTab[t], 0x0E2B19F0);
        TextDrawSetOutline(gKDoc_BtnTab[t], 0);
        TextDrawSetShadow(gKDoc_BtnTab[t], 0);
        TextDrawSetProportional(gKDoc_BtnTab[t], 1);
        TextDrawSetSelectable(gKDoc_BtnTab[t], 1);
    }

    // Rounded Electric Sky-Blue [TUNJUKKAN] Pill on bottom-right
    KDoc_AddSpr(367.0, 312.0, 13.0, 16.0, "LD_BEAT:chit", 0x16B81AF0);
    KDoc_AddSpr(435.0, 312.0, 13.0, 16.0, "LD_BEAT:chit", 0x16B81AF0);

    gKDoc_BtnShowNear = TextDrawCreate(407.5, 315.2, "TUNJUKKAN");
    TextDrawFont(gKDoc_BtnShowNear, 2);
    TextDrawLetterSize(gKDoc_BtnShowNear, 0.145, 0.72);
    TextDrawTextSize(gKDoc_BtnShowNear, 14.0, 68.0);
    TextDrawAlignment(gKDoc_BtnShowNear, 2);
    TextDrawColor(gKDoc_BtnShowNear, 0xFFFFFFFF);
    TextDrawUseBox(gKDoc_BtnShowNear, 1);
    TextDrawBoxColor(gKDoc_BtnShowNear, 0x16B81AF0);
    TextDrawSetOutline(gKDoc_BtnShowNear, 0);
    TextDrawSetShadow(gKDoc_BtnShowNear, 0);
    TextDrawSetProportional(gKDoc_BtnShowNear, 1);
    TextDrawSetSelectable(gKDoc_BtnShowNear, 1);

    gKDoc_GlobalCreated = true;
    return 1;
}

// ========================= INTERNAL HELPERS =========================

static KDoc_FindOwnerVehicle(ownerid)
{
    // Prefer vehicle player is currently sitting in, else nearest owned, else first owned!
    if (IsPlayerInAnyVehicle(ownerid)) {
        new cur = Vehicle_GetID(GetPlayerVehicleID(ownerid));
        if (cur != -1 && Vehicle_IsOwner(ownerid, cur)) return cur;
    }
    new nearVeh = GetNearestVehicleToPlayer(ownerid, 12.0, false);
    if (nearVeh != INVALID_VEHICLE_ID) {
        new nid = Vehicle_GetID(nearVeh);
        if (nid != -1 && Vehicle_IsOwner(ownerid, nid)) return nid;
    }
    for (new i = 0; i < MAX_DYNAMIC_VEHICLES; i++) {
        if (Iter_Contains(DynamicVehicles, i) && Vehicle_IsOwner(ownerid, i)) return i;
    }
    return -1;
}

static KDoc_DestroyDynamic(playerid)
{
    if (gKDoc_AccentBar[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKDoc_AccentBar[playerid]);    gKDoc_AccentBar[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_RingTint[playerid] != PlayerText:INVALID_TEXT_DRAW)     { PlayerTextDrawDestroy(playerid, gKDoc_RingTint[playerid]);     gKDoc_RingTint[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_RingMid[playerid] != PlayerText:INVALID_TEXT_DRAW)      { PlayerTextDrawDestroy(playerid, gKDoc_RingMid[playerid]);      gKDoc_RingMid[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_RingInner[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKDoc_RingInner[playerid]);    gKDoc_RingInner[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_HeaderTitle[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKDoc_HeaderTitle[playerid]);  gKDoc_HeaderTitle[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_HeaderSub[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKDoc_HeaderSub[playerid]);    gKDoc_HeaderSub[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_Portrait3D[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKDoc_Portrait3D[playerid]);   gKDoc_Portrait3D[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_PhotoCaption[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKDoc_PhotoCaption[playerid]); gKDoc_PhotoCaption[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_BodyLeft[playerid] != PlayerText:INVALID_TEXT_DRAW)     { PlayerTextDrawDestroy(playerid, gKDoc_BodyLeft[playerid]);     gKDoc_BodyLeft[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_BodyRight[playerid] != PlayerText:INVALID_TEXT_DRAW)    { PlayerTextDrawDestroy(playerid, gKDoc_BodyRight[playerid]);    gKDoc_BodyRight[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKDoc_FooterNote[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gKDoc_FooterNote[playerid]);   gKDoc_FooterNote[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    for (new d = 0; d < KDOC_MAX_LICDOTS; d++) {
        if (gKDoc_LicDot[playerid][d] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKDoc_LicDot[playerid][d]); gKDoc_LicDot[playerid][d] = PlayerText:INVALID_TEXT_DRAW; }
    }
    return 1;
}

// ========================= CLOSE & OPEN =========================

forward KajurDoc_Close(playerid, bool:cancelSelect);
public KajurDoc_Close(playerid, bool:cancelSelect)
{
    if (!gKDoc_Open[playerid]) return 0;

    for (new i = 0; i < gKDoc_GCount; i++) TextDrawHideForPlayer(playerid, gKDoc_G[i]);
    TextDrawHideForPlayer(playerid, gKDoc_BtnClose);
    for (new t = 0; t < 4; t++) TextDrawHideForPlayer(playerid, gKDoc_BtnTab[t]);
    TextDrawHideForPlayer(playerid, gKDoc_BtnShowNear);

    KDoc_DestroyDynamic(playerid);

    gKDoc_Open[playerid] = false;
    gKDoc_ViewingOther[playerid] = false;
    gKDoc_OwnerID[playerid] = INVALID_PLAYER_ID;
    gKDoc_VehSlot[playerid] = -1;
    g_KajurSuiteUIOpen[playerid] = false;

    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

static KDoc_SanitizeText(const src[], dst[], len)
{
    new j = 0;
    for (new i = 0; src[i] != EOS && j < len - 1; i++) {
        dst[j++] = (src[i] == '~') ? ' ' : src[i];
    }
    dst[j] = EOS;
    return 1;
}

static KDoc_FormatLicLine(hasLic, expTime, dst[], len)
{
    if (!hasLic) {
        format(dst, len, "~r~TIDAK ADA");
    } else if (expTime <= 0) {
        format(dst, len, "~r~EXPIRED");
    } else {
        new dt[32];
        format(dt, sizeof(dt), "%s", ConvertTimestamp(Time:expTime, false, false, true));
        format(dst, len, "~g~%s", dt);
    }
    return 1;
}

static bool:KDoc_CanShowVisualToTarget(targetid)
{
    if (!IsPlayerConnected(targetid) || !SQL_IsCharacterLogged(targetid) || !IsPlayerSpawned(targetid))
        return false;
    if (IsPlayerInAnyVehicle(targetid) || Dialog_Opened(targetid))
        return false;
    if (PlayerData[targetid][pCuffed] || PlayerData[targetid][pInjured] || PlayerData[targetid][pHospital] != -1)
        return false;
    if (g_KajurSuiteUIOpen[targetid] || g_KajurInvOpen[targetid] || g_KajurPhoneOpen[targetid] || g_KajurTabletOpen[targetid] || g_KajurClothesOpen[targetid] || g_KajurDealerUIOpen[targetid] || g_KajurSpawnUIOpen[targetid] || g_KajurRobUIOpen[targetid] || g_KajurRadialOpen[targetid] || g_KajurGarkotOpen[targetid] || g_KajurFacUIOpen[targetid] || g_KajurExtraUIOpen[targetid])
        return false;
    return true;
}

static KDoc_SendChatSummary(targetid, ownerid, dtype, vslot)
{
    SendClientMessage(targetid, X11_GREY_60, "-----------------------------------------------------------");
    switch (dtype) {
        case KDOC_TYPE_KTP: {
            SendClientMessageEx(targetid, X11_WHITE, "* [e-KTP] Nama: %s | Tgl Lahir: %s | Gender: %s | Asal: %s | Status: %s",
                ReturnName(ownerid, 0), PlayerData[ownerid][pBirthdate],
                (PlayerData[ownerid][pGender] == 2) ? "Perempuan" : "Laki-Laki",
                PlayerData[ownerid][pOrigin],
                PlayerData[ownerid][pIDCard] ? (GREEN"SAH") : (RED"BELUM PUNYA"));
        }
        case KDOC_TYPE_SIM: {
            SendClientMessageEx(targetid, X11_WHITE, "* [SIM/Lisensi %s] Driving: %s | Firearm: %s (%s) | Trucker: %s | Lumber: %s",
                ReturnName(ownerid, 0),
                PlayerData[ownerid][pDrivingLicense] ? (PlayerData[ownerid][pDrivingLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada",
                PlayerData[ownerid][pFirearmLicense] ? (PlayerData[ownerid][pFirearmLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada",
                PlayerData[ownerid][pFirearmLicense] ? GetFirearmLicType(ownerid) : "-",
                PlayerData[ownerid][pTruckerLicense] ? (PlayerData[ownerid][pTruckerLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada",
                PlayerData[ownerid][pLumberLicense] ? (PlayerData[ownerid][pLumberLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada");
            SendClientMessageEx(targetid, X11_WHITE, "* [Lisensi Lanjutan] Boat: %s | Flying: %s | Farm: %s | Business: %s | Workshop: %s",
                PlayerData[ownerid][pBoatLicense] ? (PlayerData[ownerid][pBoatLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada",
                PlayerData[ownerid][pFlyingLicense] ? (PlayerData[ownerid][pFlyingLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada",
                PlayerData[ownerid][pFarmLicense] ? (PlayerData[ownerid][pFarmLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada",
                PlayerData[ownerid][pBusinessLicense] ? (PlayerData[ownerid][pBusinessLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada",
                PlayerData[ownerid][pWorkshopLicense] ? (PlayerData[ownerid][pWorkshopLicenseExpired] ? "Valid" : "Expired") : "Tidak Ada");
        }
        case KDOC_TYPE_STNK: {
            if (vslot >= 0 && vslot < MAX_DYNAMIC_VEHICLES && Iter_Contains(DynamicVehicles, vslot) && Vehicle_IsOwner(ownerid, vslot)) {
                SendClientMessageEx(targetid, X11_WHITE, "* [STNK] Pemilik: %s | Kendaraan: %s | Plat: %s | Asuransi: %d Thn | Status: %s",
                    ReturnName(ownerid, 0), GetVehicleNameByModel(VehicleData[vslot][cModel]),
                    VehicleData[vslot][cPlate], VehicleData[vslot][cInsurance],
                    VehicleData[vslot][cSTNK] ? (GREEN"TERDAFTAR") : (RED"EXPIRED"));
            } else {
                SendClientMessageEx(targetid, X11_WHITE, "* [STNK] %s tidak memiliki STNK kendaraan valid.", ReturnName(ownerid, 0));
            }
        }
        case KDOC_TYPE_KTA: {
            if (PlayerData[ownerid][pFaction] != -1) {
                SendClientMessageEx(targetid, X11_WHITE, "* [KTA] Personel: %s | Instansi: %s | Rank: %s | ID: KJR-%04d",
                    ReturnName(ownerid, 0), Faction_GetName(ownerid), Faction_GetRank(ownerid), PlayerData[ownerid][pID]);
            } else {
                SendClientMessageEx(targetid, X11_WHITE, "* [Kartu Sipil] Warga: %s | Pekerjaan: %s | Level: %d",
                    ReturnName(ownerid, 0), GetPlayerJobName(ownerid), PlayerData[ownerid][pScore]);
            }
        }
    }
    SendClientMessage(targetid, X11_GREY_60, "-----------------------------------------------------------");
    return 1;
}

static KDoc_Populate(playerid)
{
    new owner = gKDoc_OwnerID[playerid];
    if (!IsPlayerConnected(owner)) {
        KajurDoc_Close(playerid, true);
        return 0;
    }

    KDoc_DestroyDynamic(playerid);

    new dtype = gKDoc_CurType[playerid];
    new accentCol = 0x22E617FF;
    new titleStr[48], subStr[64], leftStr[384], rightStr[512], capStr[36], footStr[72];
    new prevModel = GetPlayerSkin(owner);
    new bool:isVehModel = false;
    new vCol1 = 0, vCol2 = 0;
    new bool:dotActive[KDOC_MAX_LICDOTS] = {false, ...};
    new bool:showDots = false;

    switch (dtype) {
        case KDOC_TYPE_KTP: {
            accentCol = 0x22E617FF;
            format(titleStr, sizeof(titleStr), "e-KTP  SAN ANDREAS");
            format(subStr, sizeof(subStr), PlayerData[owner][pIDCard] ? sprintf("NO. REG: SA%07d", PlayerData[owner][pID]) : "BELUM TERDAFTAR (CITY HALL)");
            format(capStr, sizeof(capStr), "ID #%d", owner);

            new addr[32], bdate[32], orig[32];
            KDoc_SanitizeText(GetPlayerHouseAddress(owner), addr, sizeof(addr));
            if (strlen(addr) > 18) addr[18] = EOS;
            KDoc_SanitizeText(PlayerData[owner][pBirthdate], bdate, sizeof(bdate));
            KDoc_SanitizeText(PlayerData[owner][pOrigin], orig, sizeof(orig));

            format(leftStr, sizeof(leftStr),
                "~g~~h~NAMA LENGKAP~n~~w~%s~n~~n~~g~~h~TANGGAL LAHIR~n~~w~%s~n~~n~~g~~h~ALAMAT DOMISILI~n~~w~%s",
                ReturnName(owner, 0), bdate, addr);
            format(rightStr, sizeof(rightStr),
                "~g~~h~GENDER~n~~w~%s~n~~n~~g~~h~ASAL / ORIGIN~n~~w~%s~n~~n~~g~~h~STATUS KTP~n~%s",
                (PlayerData[owner][pGender] == 2) ? "Perempuan" : "Laki-Laki",
                orig,
                PlayerData[owner][pIDCard] ? "~g~SAH & AKTIF" : "~r~BELUM PUNYA");
        }
        case KDOC_TYPE_SIM: {
            accentCol = 0x39FF14FF;
            format(titleStr, sizeof(titleStr), "KARTU SIM & LISENSI");
            format(subStr, sizeof(subStr), "PEMEGANG: %s", ReturnName(owner, 0));
            format(capStr, sizeof(capStr), "SA%07d", PlayerData[owner][pID]);
            showDots = true;

            dotActive[0] = (PlayerData[owner][pDrivingLicense] && PlayerData[owner][pDrivingLicenseExpired] != 0);
            dotActive[1] = (PlayerData[owner][pFirearmLicense] && PlayerData[owner][pFirearmLicenseExpired] != 0);
            dotActive[2] = (PlayerData[owner][pTruckerLicense] && PlayerData[owner][pTruckerLicenseExpired] != 0);
            dotActive[3] = (PlayerData[owner][pLumberLicense] && PlayerData[owner][pLumberLicenseExpired] != 0);
            dotActive[4] = (PlayerData[owner][pBoatLicense] && PlayerData[owner][pBoatLicenseExpired] != 0);
            dotActive[5] = (PlayerData[owner][pFlyingLicense] && PlayerData[owner][pFlyingLicenseExpired] != 0);
            dotActive[6] = (PlayerData[owner][pFarmLicense] && PlayerData[owner][pFarmLicenseExpired] != 0);
            dotActive[7] = (PlayerData[owner][pBusinessLicense] && PlayerData[owner][pBusinessLicenseExpired] != 0);
            dotActive[8] = (PlayerData[owner][pWorkshopLicense] && PlayerData[owner][pWorkshopLicenseExpired] != 0);

            new s0[40], s1[48], s2[40], s3[40], s4[40], s5[40], s6[40], s7[40], s8[40];
            KDoc_FormatLicLine(PlayerData[owner][pDrivingLicense], PlayerData[owner][pDrivingLicenseExpired], s0, sizeof(s0));
            if (PlayerData[owner][pFirearmLicense] && PlayerData[owner][pFirearmLicenseExpired] > 0) {
                new fShort[12];
                switch (PlayerData[owner][pFirearmLicenseType]) {
                    case 1: format(fShort, sizeof(fShort), "Small");
                    case 2: format(fShort, sizeof(fShort), "Heavy");
                    case 3: format(fShort, sizeof(fShort), "Auto");
                    default: format(fShort, sizeof(fShort), "Std");
                }
                format(s1, sizeof(s1), "~g~%s %s", fShort, ConvertTimestamp(Time:PlayerData[owner][pFirearmLicenseExpired], false, false, true));
            } else {
                KDoc_FormatLicLine(PlayerData[owner][pFirearmLicense], PlayerData[owner][pFirearmLicenseExpired], s1, sizeof(s1));
            }
            KDoc_FormatLicLine(PlayerData[owner][pTruckerLicense], PlayerData[owner][pTruckerLicenseExpired], s2, sizeof(s2));
            KDoc_FormatLicLine(PlayerData[owner][pLumberLicense], PlayerData[owner][pLumberLicenseExpired], s3, sizeof(s3));
            KDoc_FormatLicLine(PlayerData[owner][pBoatLicense], PlayerData[owner][pBoatLicenseExpired], s4, sizeof(s4));
            KDoc_FormatLicLine(PlayerData[owner][pFlyingLicense], PlayerData[owner][pFlyingLicenseExpired], s5, sizeof(s5));
            KDoc_FormatLicLine(PlayerData[owner][pFarmLicense], PlayerData[owner][pFarmLicenseExpired], s6, sizeof(s6));
            KDoc_FormatLicLine(PlayerData[owner][pBusinessLicense], PlayerData[owner][pBusinessLicenseExpired], s7, sizeof(s7));
            KDoc_FormatLicLine(PlayerData[owner][pWorkshopLicense], PlayerData[owner][pWorkshopLicenseExpired], s8, sizeof(s8));

            format(leftStr, sizeof(leftStr),
                "~w~DRIVING~n~~w~FIREARM~n~~w~TRUCKER~n~~w~LUMBER~n~~w~BOATING~n~~w~FLYING~n~~w~FARMING~n~~w~BUSINESS~n~~w~WORKSHOP");
            format(rightStr, sizeof(rightStr),
                "%s~n~%s~n~%s~n~%s~n~%s~n~%s~n~%s~n~%s~n~%s",
                s0, s1, s2, s3, s4, s5, s6, s7, s8);
        }
        case KDOC_TYPE_STNK: {
            accentCol = 0x39FF14FF;
            format(titleStr, sizeof(titleStr), "STNK KENDARAAN");
            new vslot = gKDoc_VehSlot[playerid];
            if (vslot < 0 || vslot >= MAX_DYNAMIC_VEHICLES || !Iter_Contains(DynamicVehicles, vslot) || !Vehicle_IsOwner(owner, vslot))
                vslot = KDoc_FindOwnerVehicle(owner);
            gKDoc_VehSlot[playerid] = vslot;

            if (vslot >= 0 && vslot < MAX_DYNAMIC_VEHICLES && Iter_Contains(DynamicVehicles, vslot) && Vehicle_IsOwner(owner, vslot)) {
                isVehModel = true;
                prevModel = VehicleData[vslot][cModel];
                vCol1 = VehicleData[vslot][cColor1];
                vCol2 = VehicleData[vslot][cColor2];

                new upg[24], safePlate[24];
                if (VehicleData[vslot][cEngineUpgrade] && VehicleData[vslot][cBodyUpgrade]) format(upg, sizeof(upg), "Engine + Body");
                else if (VehicleData[vslot][cEngineUpgrade]) format(upg, sizeof(upg), "Engine Only");
                else if (VehicleData[vslot][cBodyUpgrade]) format(upg, sizeof(upg), "Body Only");
                else format(upg, sizeof(upg), "Standar");
                KDoc_SanitizeText(VehicleData[vslot][cPlate], safePlate, sizeof(safePlate));

                format(subStr, sizeof(subStr), "PLAT: %s  -  MODEL %d", safePlate, prevModel);
                format(capStr, sizeof(capStr), "%s", GetVehicleNameByModel(prevModel));
                format(leftStr, sizeof(leftStr),
                    "~g~~h~KENDARAAN~n~~w~%s~n~~n~~g~~h~PEMILIK SAH~n~~w~%s~n~~n~~g~~h~UPGRADE~n~~w~%s",
                    GetVehicleNameByModel(prevModel), ReturnName(owner, 0), upg);
                format(rightStr, sizeof(rightStr),
                    "~g~~h~NOMOR PLAT~n~~y~%s~n~~n~~g~~h~ASURANSI~n~~g~%d Tahun~n~~n~~g~~h~STATUS STNK~n~%s",
                    safePlate, VehicleData[vslot][cInsurance],
                    VehicleData[vslot][cSTNK] ? "~g~TERDAFTAR" : "~r~EXPIRED");
            } else {
                format(subStr, sizeof(subStr), "TIDAK ADA KENDARAAN TERDAFTAR");
                format(capStr, sizeof(capStr), "KOSONG");
                format(leftStr, sizeof(leftStr), "~g~~h~INFO STNK~n~~w~Belum ada kendaraan~n~pribadi yang dimiliki.");
                format(rightStr, sizeof(rightStr), "~g~~h~TIPS~n~~w~Beli kendaraan di~n~Showroom Dealership.");
            }
        }
        case KDOC_TYPE_KTA: {
            new fac = PlayerData[owner][pFaction];
            new ftype = GetFactionType(owner);
            if (fac != -1) {
                switch (ftype) {
                    case FACTION_POLICE: accentCol = 0x16B81AFF;
                    case FACTION_MEDIC:  accentCol = 0xDC2626FF;
                    case FACTION_GOV:    accentCol = 0xD97706FF;
                    case FACTION_NEWS:   accentCol = 0x16B81AFF;
                    default:             accentCol = 0x7C3AEDFF;
                }
                format(titleStr, sizeof(titleStr), "KTA RESMI INSTANSI");
                format(subStr, sizeof(subStr), "%s", Faction_GetName(owner));
                format(capStr, sizeof(capStr), PlayerData[owner][pOnDuty] ? "~g~ON DUTY" : "~y~OFF DUTY");
                format(leftStr, sizeof(leftStr),
                    "~g~~h~NAMA PERSONEL~n~~w~%s~n~~n~~g~~h~INSTANSI / KORPS~n~~w~%s~n~~n~~g~~h~NO. ANGGOTA~n~~w~KJR-%04d",
                    ReturnName(owner, 0), Faction_GetName(owner), PlayerData[owner][pID]);
                format(rightStr, sizeof(rightStr),
                    "~g~~h~PANGKAT / RANK~n~~y~%s~n~~n~~g~~h~STATUS TUGAS~n~%s~n~~n~~g~~h~VALIDASI~n~~g~VERIFIED",
                    Faction_GetRank(owner), PlayerData[owner][pOnDuty] ? "~g~SEDANG BERTUGAS" : "~w~OFF DUTY");
            } else {
                accentCol = 0x27593AFF;
                format(titleStr, sizeof(titleStr), "KARTU WARGA SIPIL");
                format(subStr, sizeof(subStr), "GREEN LINE ROLEPLAY - CIVILIAN PASS");
                format(capStr, sizeof(capStr), "SIPIL");
                format(leftStr, sizeof(leftStr),
                    "~g~~h~NAMA WARGA~n~~w~%s~n~~n~~g~~h~PEKERJAAN~n~~w~%s",
                    ReturnName(owner, 0), GetPlayerJobName(owner));
                format(rightStr, sizeof(rightStr),
                    "~g~~h~STATUS FAKSI~n~~w~Non-Faksi (Sipil)~n~~n~~g~~h~LEVEL WARGA~n~~g~~h~Level %d",
                    PlayerData[owner][pScore]);
            }
        }
    }

    if (gKDoc_ViewingOther[playerid]) {
        format(footStr, sizeof(footStr), "~g~~h~DITUNJUKKAN OLEH: ~w~%s  (Klik X atau ESC untuk tutup)", ReturnName(owner, 0));
    } else {
        format(footStr, sizeof(footStr), "~w~GREEN LINE SMART-ID  -  Klik Tab di bawah untuk ganti kartu");
    }

    // --- Create Dynamic Accent & Content PTDs ---
    gKDoc_AccentBar[playerid] = CreatePlayerTextDraw(playerid, 194.0, 130.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gKDoc_AccentBar[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKDoc_AccentBar[playerid], 252.0, 3.0);
    PlayerTextDrawColor(playerid, gKDoc_AccentBar[playerid], accentCol);

    // Outer dynamic halo ring + Mid Cobalt Ring + Inner Obsidian Disc (proper PTD Z-order!)
    gKDoc_RingTint[playerid] = CreatePlayerTextDraw(playerid, 200.0, 178.0, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKDoc_RingTint[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKDoc_RingTint[playerid], 72.0, 78.0);
    PlayerTextDrawColor(playerid, gKDoc_RingTint[playerid], (accentCol & 0xFFFFFF00) | 0x40);

    gKDoc_RingMid[playerid] = CreatePlayerTextDraw(playerid, 203.0, 181.0, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKDoc_RingMid[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKDoc_RingMid[playerid], 66.0, 72.0);
    PlayerTextDrawColor(playerid, gKDoc_RingMid[playerid], 0x0E2B19F2);

    gKDoc_RingInner[playerid] = CreatePlayerTextDraw(playerid, 207.0, 185.5, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKDoc_RingInner[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKDoc_RingInner[playerid], 58.0, 63.0);
    PlayerTextDrawColor(playerid, gKDoc_RingInner[playerid], 0x07120BFF);

    gKDoc_HeaderTitle[playerid] = CreatePlayerTextDraw(playerid, 198.0, 136.5, titleStr);
    PlayerTextDrawFont(playerid, gKDoc_HeaderTitle[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKDoc_HeaderTitle[playerid], 0.22, 1.05);
    PlayerTextDrawColor(playerid, gKDoc_HeaderTitle[playerid], 0xF2FFF0FF);
    PlayerTextDrawSetOutline(playerid, gKDoc_HeaderTitle[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKDoc_HeaderTitle[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKDoc_HeaderTitle[playerid], 1);

    gKDoc_HeaderSub[playerid] = CreatePlayerTextDraw(playerid, 198.0, 149.5, subStr);
    PlayerTextDrawFont(playerid, gKDoc_HeaderSub[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKDoc_HeaderSub[playerid], 0.145, 0.72);
    PlayerTextDrawColor(playerid, gKDoc_HeaderSub[playerid], 0x8EFF78FF);
    PlayerTextDrawSetOutline(playerid, gKDoc_HeaderSub[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKDoc_HeaderSub[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKDoc_HeaderSub[playerid], 1);

    // 3D Preview Model centered inside stacked circular medallion
    gKDoc_Portrait3D[playerid] = CreatePlayerTextDraw(playerid, 206.0, 185.0, "_");
    PlayerTextDrawFont(playerid, gKDoc_Portrait3D[playerid], 5);
    PlayerTextDrawTextSize(playerid, gKDoc_Portrait3D[playerid], 60.0, 64.0);
    PlayerTextDrawColor(playerid, gKDoc_Portrait3D[playerid], 0xFFFFFFFF);
    PlayerTextDrawBackgroundColor(playerid, gKDoc_Portrait3D[playerid], 0x00000000);
    PlayerTextDrawSetPreviewModel(playerid, gKDoc_Portrait3D[playerid], prevModel);
    if (isVehModel) {
        PlayerTextDrawSetPreviewRot(playerid, gKDoc_Portrait3D[playerid], -14.0, 0.0, -38.0, 1.02);
        PlayerTextDrawSetPreviewVehCol(playerid, gKDoc_Portrait3D[playerid], vCol1, vCol2);
    } else {
        PlayerTextDrawSetPreviewRot(playerid, gKDoc_Portrait3D[playerid], -4.0, 0.0, -18.0, 0.90);
    }

    gKDoc_PhotoCaption[playerid] = CreatePlayerTextDraw(playerid, 236.0, 255.0, capStr);
    PlayerTextDrawFont(playerid, gKDoc_PhotoCaption[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gKDoc_PhotoCaption[playerid], 0.135, 0.68);
    PlayerTextDrawAlignment(playerid, gKDoc_PhotoCaption[playerid], 2);
    PlayerTextDrawColor(playerid, gKDoc_PhotoCaption[playerid], 0xC2FFB5FF);
    PlayerTextDrawSetOutline(playerid, gKDoc_PhotoCaption[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKDoc_PhotoCaption[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKDoc_PhotoCaption[playerid], 1);

    gKDoc_BodyLeft[playerid] = CreatePlayerTextDraw(playerid, showDots ? 299.5 : 293.0, showDots ? 174.0 : 177.0, leftStr);
    PlayerTextDrawFont(playerid, gKDoc_BodyLeft[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKDoc_BodyLeft[playerid], showDots ? 0.125 : 0.145, showDots ? 0.60 : 0.76);
    PlayerTextDrawColor(playerid, gKDoc_BodyLeft[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKDoc_BodyLeft[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKDoc_BodyLeft[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKDoc_BodyLeft[playerid], 1);

    gKDoc_BodyRight[playerid] = CreatePlayerTextDraw(playerid, showDots ? 352.0 : 374.0, showDots ? 174.0 : 177.0, rightStr);
    PlayerTextDrawFont(playerid, gKDoc_BodyRight[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKDoc_BodyRight[playerid], showDots ? 0.125 : 0.145, showDots ? 0.60 : 0.76);
    PlayerTextDrawColor(playerid, gKDoc_BodyRight[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKDoc_BodyRight[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKDoc_BodyRight[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKDoc_BodyRight[playerid], 1);

    gKDoc_FooterNote[playerid] = CreatePlayerTextDraw(playerid, 320.0, 293.5, footStr);
    PlayerTextDrawFont(playerid, gKDoc_FooterNote[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKDoc_FooterNote[playerid], 0.120, 0.62);
    PlayerTextDrawAlignment(playerid, gKDoc_FooterNote[playerid], 2);
    PlayerTextDrawColor(playerid, gKDoc_FooterNote[playerid], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gKDoc_FooterNote[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKDoc_FooterNote[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKDoc_FooterNote[playerid], 1);

    PlayerTextDrawShow(playerid, gKDoc_AccentBar[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_RingTint[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_RingMid[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_RingInner[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_HeaderTitle[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_HeaderSub[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_Portrait3D[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_PhotoCaption[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_BodyLeft[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_BodyRight[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_FooterNote[playerid]);

    // Circular green/red glowing status dots for SIM & all 9 licenses!
    if (showDots) {
        for (new d = 0; d < KDOC_MAX_LICDOTS; d++) {
            gKDoc_LicDot[playerid][d] = CreatePlayerTextDraw(playerid, 291.0, 175.0 + (float(d) * 11.4), "LD_POOL:ball");
            PlayerTextDrawFont(playerid, gKDoc_LicDot[playerid][d], 4);
            PlayerTextDrawTextSize(playerid, gKDoc_LicDot[playerid][d], 5.5, 6.0);
            PlayerTextDrawColor(playerid, gKDoc_LicDot[playerid][d], dotActive[d] ? 0x22C55EFF : 0xEF4444EE);
            PlayerTextDrawShow(playerid, gKDoc_LicDot[playerid][d]);
        }
    }
    return 1;
}

forward KajurDoc_Open(playerid, ownerid, docType, vehSlot);
public KajurDoc_Open(playerid, ownerid, docType, vehSlot)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerConnected(ownerid)) return 0;
    if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || !SQL_IsCharacterLogged(ownerid) || !IsPlayerSpawned(ownerid))
        return 0;
    if (playerid == ownerid) {
        if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1) {
            SendErrorMessage(playerid, "Kamu tidak bisa membuka dokumen dalam kondisi ini.");
            return 0;
        }
    } else {
        if (!KDoc_CanShowVisualToTarget(playerid))
            return 0;
    }
    if (!gKDoc_GlobalCreated) KDoc_CreateGlobal();

    // Close competing UIs cleanly (no CancelSelectTextDraw bounce!)
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 1);
    if (gKDoc_Open[playerid]) KajurDoc_Close(playerid, false);

    gKDoc_Open[playerid] = true;
    g_KajurSuiteUIOpen[playerid] = true;
    gKDoc_ViewingOther[playerid] = (playerid != ownerid);
    gKDoc_OwnerID[playerid] = ownerid;
    gKDoc_CurType[playerid] = docType;
    gKDoc_VehSlot[playerid] = vehSlot;
    gKDoc_OpenTick[playerid] = GetTickCount();

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    // Show global chassis (indices 0..22 are card + close X; 23..32 are tab pill caps!)
    new maxG = gKDoc_ViewingOther[playerid] ? 23 : gKDoc_GCount;
    for (new i = 0; i < maxG && i < gKDoc_GCount; i++) TextDrawShowForPlayer(playerid, gKDoc_G[i]);
    TextDrawShowForPlayer(playerid, gKDoc_BtnClose);

    if (!gKDoc_ViewingOther[playerid]) {
        for (new t = 0; t < 4; t++) TextDrawShowForPlayer(playerid, gKDoc_BtnTab[t]);
        TextDrawShowForPlayer(playerid, gKDoc_BtnShowNear);
    }

    KDoc_Populate(playerid);
    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

// ========================= SHOW TO NEARBY DIALOG =========================

Dialog:KDocShowNearby(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1)
        return SendErrorMessage(playerid, "Tidak bisa menunjukkan dokumen dalam kondisi ini.");
    if (gettime() < gKDoc_NextShowTime[playerid]) {
        ShowKajurToast(playerid, TOAST_WARNING, "DOKUMEN", sprintf("Tunggu %d detik sebelum menunjukkan dokumen lagi.", gKDoc_NextShowTime[playerid] - gettime()), 3000);
        return 1;
    }

    new targetid;
    if (sscanf(inputtext, "u", targetid) || targetid == INVALID_PLAYER_ID || !IsPlayerNearPlayer(playerid, targetid, 5.0)) {
        ShowKajurToast(playerid, TOAST_ERROR, "DOKUMEN", "Player tidak ditemukan atau terlalu jauh (>5m)!", 3500);
        return 1;
    }
    if (targetid == playerid) {
        ShowKajurToast(playerid, TOAST_WARNING, "DOKUMEN", "Masukkan ID player lain di dekatmu.", 3000);
        return 1;
    }

    new dtype = gKDoc_CurType[playerid];
    if (dtype < 0 || dtype > 3) dtype = KDOC_TYPE_KTP;
    new vslot = gKDoc_VehSlot[playerid];
    if (dtype == KDOC_TYPE_KTP && !PlayerData[playerid][pIDCard]) {
        ShowKajurToast(playerid, TOAST_ERROR, "e-KTP", "Kamu belum membuat e-KTP di City Hall!", 3500);
        return 1;
    }
    if (dtype == KDOC_TYPE_STNK && (vslot < 0 || vslot >= MAX_DYNAMIC_VEHICLES || !Iter_Contains(DynamicVehicles, vslot) || !Vehicle_IsOwner(playerid, vslot))) {
        ShowKajurToast(playerid, TOAST_ERROR, "STNK", "Kamu tidak memiliki STNK kendaraan terdaftar.", 3500);
        return 1;
    }

    new titleLabel[24];
    switch (dtype) {
        case KDOC_TYPE_KTP:  format(titleLabel, sizeof(titleLabel), "e-KTP");
        case KDOC_TYPE_SIM:  format(titleLabel, sizeof(titleLabel), "SIM & Lisensi");
        case KDOC_TYPE_STNK: format(titleLabel, sizeof(titleLabel), "STNK Kendaraan");
        case KDOC_TYPE_KTA:  format(titleLabel, sizeof(titleLabel), (PlayerData[playerid][pFaction] != -1) ? "KTA Resmi" : "Kartu Warga Sipil");
    }

    gKDoc_NextShowTime[playerid] = gettime() + 10;
    SendNearbyMessage(playerid, 12.0, X11_PLUM, "* %s mengeluarkan %s dari saku dan menunjukkannya kepada %s.", ReturnName(playerid, 0, 1), titleLabel, ReturnName(targetid, 0, 1));
    if (KDoc_CanShowVisualToTarget(targetid) && KajurDoc_Open(targetid, playerid, dtype, vslot)) {
        ShowKajurToast(playerid, TOAST_SUCCESS, "DOKUMEN", sprintf("Menunjukkan %s ke %s.", titleLabel, ReturnName(targetid, 0)), 3500);
    } else {
        KDoc_SendChatSummary(targetid, playerid, dtype, vslot);
        ShowKajurToast(targetid, TOAST_INFO, "DOKUMEN DITERIMA", sprintf("%s menunjukkan %s (detail tertulis di chat).", ReturnName(playerid, 0), titleLabel), 4000);
        ShowKajurToast(playerid, TOAST_INFO, "DOKUMEN", sprintf("%s sedang sibuk/berkendara; ringkasan %s dikirim ke chat.", ReturnName(targetid, 0), titleLabel), 3500);
    }
    return 1;
}

// ========================= CLICK HANDLER & HOOKS =========================

forward KajurDoc_OnClickTD(playerid, Text:clickedid);
public KajurDoc_OnClickTD(playerid, Text:clickedid)
{
    if (!gKDoc_Open[playerid]) return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKDoc_OpenTick[playerid] < 350) return 1;
        KajurDoc_Close(playerid, false);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gKDoc_BtnClose) {
        KajurDoc_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    if (!gKDoc_ViewingOther[playerid]) {
        for (new t = 0; t < 4; t++) {
            if (clickedid == gKDoc_BtnTab[t]) {
                gKDoc_CurType[playerid] = t;
                KDoc_Populate(playerid);
                PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
                return 1;
            }
        }
        if (clickedid == gKDoc_BtnShowNear) {
            new dtype = gKDoc_CurType[playerid];
            new vslot = gKDoc_VehSlot[playerid];
            KajurDoc_Close(playerid, true);
            gKDoc_CurType[playerid] = dtype;
            gKDoc_VehSlot[playerid] = vslot;
            Dialog_Show(playerid, KDocShowNearby, DIALOG_STYLE_INPUT, "Tunjukkan Dokumen",
                ""WHITE"Masukkan "CYAN"ID atau Nama Player "WHITE"di dekatmu (maks 5 meter) untuk menunjukkan kartu dokumen ini:",
                "Tunjukkan", "Batal");
            return 1;
        }
    }
    return 0;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KDoc_CreateGlobal();
    print("[Green Line Module] Signature Rounded Document Cards UI (e-KTP, SIM, STNK, KTA) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKDoc_Open[playerid] = false;
    gKDoc_ViewingOther[playerid] = false;
    gKDoc_OwnerID[playerid] = INVALID_PLAYER_ID;
    gKDoc_VehSlot[playerid] = -1;
    gKDoc_OpenTick[playerid] = 0;
    gKDoc_NextShowTime[playerid] = 0;
    gKDoc_AccentBar[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_RingTint[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_RingMid[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_RingInner[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_HeaderTitle[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_HeaderSub[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_Portrait3D[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_PhotoCaption[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_BodyLeft[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_BodyRight[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_FooterNote[playerid] = PlayerText:INVALID_TEXT_DRAW;
    for (new d = 0; d < KDOC_MAX_LICDOTS; d++) gKDoc_LicDot[playerid][d] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKDoc_Open[playerid]) KajurDoc_Close(playerid, false);
    return 1;
}

// ========================= COMMANDS =========================

static bool:KDoc_CanUseDocCommand(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return false;
    if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1) {
        SendErrorMessage(playerid, "Tidak dapat membuka dokumen dalam kondisi ini.");
        return false;
    }
    return true;
}

CMD:ktp(playerid, params[])
{
    if (!KDoc_CanUseDocCommand(playerid)) return 1;
    return KajurDoc_Open(playerid, playerid, KDOC_TYPE_KTP, -1);
}

CMD:sim(playerid, params[])
{
    if (!KDoc_CanUseDocCommand(playerid)) return 1;
    return KajurDoc_Open(playerid, playerid, KDOC_TYPE_SIM, -1);
}

CMD:stnk(playerid, params[])
{
    if (!KDoc_CanUseDocCommand(playerid)) return 1;
    return KajurDoc_Open(playerid, playerid, KDOC_TYPE_STNK, KDoc_FindOwnerVehicle(playerid));
}

CMD:kta(playerid, params[])
{
    if (!KDoc_CanUseDocCommand(playerid)) return 1;
    if (!isnull(params)) {
        new targetid;
        if (!sscanf(params, "u", targetid) && targetid != INVALID_PLAYER_ID && targetid != playerid && IsPlayerNearPlayer(playerid, targetid, 5.0)) {
            if (gettime() < gKDoc_NextShowTime[playerid])
                return SendErrorMessage(playerid, "Tunggu %d detik sebelum menunjukkan kartu lagi.", gKDoc_NextShowTime[playerid] - gettime());

            gKDoc_NextShowTime[playerid] = gettime() + 10;
            if (PlayerData[playerid][pFaction] != -1) {
                SendNearbyMessage(playerid, 12.0, X11_PLUM, "* %s menunjukkan KTA / Badge resminya kepada %s.", ReturnName(playerid, 0, 1), ReturnName(targetid, 0, 1));
            } else {
                SendNearbyMessage(playerid, 12.0, X11_PLUM, "* %s menunjukkan Kartu Warga Sipil kepada %s.", ReturnName(playerid, 0, 1), ReturnName(targetid, 0, 1));
            }
            if (KDoc_CanShowVisualToTarget(targetid) && KajurDoc_Open(targetid, playerid, KDOC_TYPE_KTA, -1))
                return 1;

            KDoc_SendChatSummary(targetid, playerid, KDOC_TYPE_KTA, -1);
            ShowKajurToast(playerid, TOAST_INFO, "DOKUMEN", sprintf("%s sedang sibuk/berkendara; ringkasan dikirim ke chat.", ReturnName(targetid, 0)), 3500);
            return 1;
        }
    }
    return KajurDoc_Open(playerid, playerid, KDOC_TYPE_KTA, -1);
}

CMD:badge(playerid, params[])
{
    if (!KDoc_CanUseDocCommand(playerid)) return 1;
    if (PlayerData[playerid][pFaction] == -1)
        return SendErrorMessage(playerid, "Hanya anggota instansi/faksi resmi yang memiliki Badge. Gunakan /ktp atau /kta.");
    return cmd_kta(playerid, params);
}
