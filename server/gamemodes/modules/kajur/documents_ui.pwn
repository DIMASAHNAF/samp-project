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
#define KDOC_MAX_LICDOTS    6

// Global static rounded smart-card frame, stacked circular portrait rings, EMV chip, close (X) & tab pills
static Text:gKDoc_G[KDOC_MAX_GLOBAL];
static gKDoc_GCount = 0;

static Text:gKDoc_BtnClose;
static Text:gKDoc_BtnTab[4];
static Text:gKDoc_BtnShowNear;
static bool:gKDoc_GlobalCreated = false;

// Lazy Per-Player dynamic elements (ONLY allocated while a Document Card is open!)
static PlayerText:gKDoc_AccentBar[MAX_PLAYERS];
static PlayerText:gKDoc_RingTint[MAX_PLAYERS];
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

    // --- 4. Stacked Concentric Circular Portrait Medallion Base (Left side, cx=236, cy=218) ---
    // Mid Cobalt Ring + Inner Obsidian Disc (Outer dynamic color ring is lazy PTD behind these!)
    KDoc_AddSpr(203.0, 181.0, 66.0, 72.0, "LD_POOL:ball", 0x0E2B19F2);
    KDoc_AddSpr(207.0, 185.5, 58.0, 63.0, "LD_POOL:ball", 0x07120BFF);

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
    new titleStr[48], subStr[64], leftStr[256], rightStr[256], capStr[36], footStr[72];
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

            new addr[32];
            format(addr, sizeof(addr), "%s", GetPlayerHouseAddress(owner));
            if (strlen(addr) > 18) addr[18] = EOS;

            format(leftStr, sizeof(leftStr),
                "~g~~h~NAMA LENGKAP~n~~w~%s~n~~n~~g~~h~TANGGAL LAHIR~n~~w~%s~n~~n~~g~~h~ALAMAT DOMISILI~n~~w~%s",
                ReturnName(owner, 0), PlayerData[owner][pBirthdate], addr);
            format(rightStr, sizeof(rightStr),
                "~g~~h~GENDER~n~~w~%s~n~~n~~g~~h~ASAL / ORIGIN~n~~w~%s~n~~n~~g~~h~STATUS KTP~n~%s",
                (PlayerData[owner][pGender] == 2) ? "Perempuan" : "Laki-Laki",
                PlayerData[owner][pOrigin],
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

            format(leftStr, sizeof(leftStr),
                "~w~DRIVING SIM~n~~n~~w~FIREARM LIC~n~~n~~w~TRUCKER LIC~n~~n~~w~LUMBER LIC~n~~n~~w~BOATING LIC~n~~n~~w~FLYING LIC");
            format(rightStr, sizeof(rightStr),
                "%s~n~~n~%s~n~~n~%s~n~~n~%s~n~~n~%s~n~~n~%s",
                dotActive[0] ? "~g~AKTIF" : "~r~EXPIRED",
                dotActive[1] ? "~g~AKTIF" : "~r~TIDAK ADA",
                dotActive[2] ? "~g~AKTIF" : "~r~TIDAK ADA",
                dotActive[3] ? "~g~AKTIF" : "~r~TIDAK ADA",
                dotActive[4] ? "~g~AKTIF" : "~r~TIDAK ADA",
                dotActive[5] ? "~g~AKTIF" : "~r~TIDAK ADA");
        }
        case KDOC_TYPE_STNK: {
            accentCol = 0x39FF14FF;
            format(titleStr, sizeof(titleStr), "STNK KENDARAAN");
            new vslot = gKDoc_VehSlot[playerid];
            if (vslot == -1 || !Iter_Contains(DynamicVehicles, vslot)) vslot = KDoc_FindOwnerVehicle(owner);
            gKDoc_VehSlot[playerid] = vslot;

            if (vslot != -1 && Iter_Contains(DynamicVehicles, vslot)) {
                isVehModel = true;
                prevModel = VehicleData[vslot][cModel];
                vCol1 = VehicleData[vslot][cColor1];
                vCol2 = VehicleData[vslot][cColor2];

                new upg[24];
                if (VehicleData[vslot][cEngineUpgrade] && VehicleData[vslot][cBodyUpgrade]) format(upg, sizeof(upg), "Engine + Body");
                else if (VehicleData[vslot][cEngineUpgrade]) format(upg, sizeof(upg), "Engine Only");
                else if (VehicleData[vslot][cBodyUpgrade]) format(upg, sizeof(upg), "Body Only");
                else format(upg, sizeof(upg), "Standar");

                format(subStr, sizeof(subStr), "PLAT: %s  -  MODEL %d", VehicleData[vslot][cPlate], prevModel);
                format(capStr, sizeof(capStr), "%s", GetVehicleNameByModel(prevModel));
                format(leftStr, sizeof(leftStr),
                    "~g~~h~KENDARAAN~n~~w~%s~n~~n~~g~~h~PEMILIK SAH~n~~w~%s~n~~n~~g~~h~UPGRADE~n~~w~%s",
                    GetVehicleNameByModel(prevModel), ReturnName(owner, 0), upg);
                format(rightStr, sizeof(rightStr),
                    "~g~~h~NOMOR PLAT~n~~y~%s~n~~n~~g~~h~ASURANSI~n~~g~%d Tahun~n~~n~~g~~h~STATUS STNK~n~%s",
                    VehicleData[vslot][cPlate], VehicleData[vslot][cInsurance],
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

    // Outer dynamic halo ring around stacked circular portrait (cx=236, cy=217)
    gKDoc_RingTint[playerid] = CreatePlayerTextDraw(playerid, 200.0, 178.0, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gKDoc_RingTint[playerid], 4);
    PlayerTextDrawTextSize(playerid, gKDoc_RingTint[playerid], 72.0, 78.0);
    PlayerTextDrawColor(playerid, gKDoc_RingTint[playerid], (accentCol & 0xFFFFFF00) | 0x40);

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

    gKDoc_BodyLeft[playerid] = CreatePlayerTextDraw(playerid, showDots ? 302.0 : 293.0, 177.0, leftStr);
    PlayerTextDrawFont(playerid, gKDoc_BodyLeft[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKDoc_BodyLeft[playerid], 0.145, 0.76);
    PlayerTextDrawColor(playerid, gKDoc_BodyLeft[playerid], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gKDoc_BodyLeft[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKDoc_BodyLeft[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKDoc_BodyLeft[playerid], 1);

    gKDoc_BodyRight[playerid] = CreatePlayerTextDraw(playerid, showDots ? 386.0 : 374.0, 177.0, rightStr);
    PlayerTextDrawFont(playerid, gKDoc_BodyRight[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKDoc_BodyRight[playerid], 0.145, 0.76);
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
    PlayerTextDrawShow(playerid, gKDoc_HeaderTitle[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_HeaderSub[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_Portrait3D[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_PhotoCaption[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_BodyLeft[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_BodyRight[playerid]);
    PlayerTextDrawShow(playerid, gKDoc_FooterNote[playerid]);

    // Circular green/red glowing status dots for SIM card!
    if (showDots) {
        for (new d = 0; d < KDOC_MAX_LICDOTS; d++) {
            gKDoc_LicDot[playerid][d] = CreatePlayerTextDraw(playerid, 291.5, 178.5 + (float(d) * 15.2), "LD_POOL:ball");
            PlayerTextDrawFont(playerid, gKDoc_LicDot[playerid][d], 4);
            PlayerTextDrawTextSize(playerid, gKDoc_LicDot[playerid][d], 6.5, 7.0);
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

    // Show global chassis (indices 0..24 are card + close X; 25..34 are tab pill caps!)
    new maxG = gKDoc_ViewingOther[playerid] ? 25 : gKDoc_GCount;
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
    new vslot = gKDoc_VehSlot[playerid];
    if (dtype == KDOC_TYPE_KTP && !PlayerData[playerid][pIDCard]) {
        ShowKajurToast(playerid, TOAST_ERROR, "e-KTP", "Kamu belum membuat e-KTP di City Hall!", 3500);
        return 1;
    }
    if (dtype == KDOC_TYPE_STNK && vslot == -1) {
        ShowKajurToast(playerid, TOAST_ERROR, "STNK", "Kamu tidak memiliki kendaraan terdaftar.", 3500);
        return 1;
    }

    static const docTitle[4][16] = { "e-KTP", "SIM & Lisensi", "STNK Kendaraan", "KTA / Identitas" };
    SendNearbyMessage(playerid, 12.0, X11_PLUM, "* %s mengeluarkan %s dari saku dan menunjukkannya kepada %s.", ReturnName(playerid, 0, 1), docTitle[dtype], ReturnName(targetid, 0, 1));
    ShowKajurToast(playerid, TOAST_SUCCESS, "DOKUMEN", sprintf("Menunjukkan %s ke %s.", docTitle[dtype], ReturnName(targetid, 0)), 3500);
    KajurDoc_Open(targetid, playerid, dtype, vslot);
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
    gKDoc_AccentBar[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKDoc_RingTint[playerid] = PlayerText:INVALID_TEXT_DRAW;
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

CMD:ktp(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    return KajurDoc_Open(playerid, playerid, KDOC_TYPE_KTP, -1);
}

CMD:sim(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    return KajurDoc_Open(playerid, playerid, KDOC_TYPE_SIM, -1);
}

CMD:stnk(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    return KajurDoc_Open(playerid, playerid, KDOC_TYPE_STNK, KDoc_FindOwnerVehicle(playerid));
}

CMD:kta(playerid, params[])
{
    if (!IsPlayerSpawned(playerid)) return 1;
    if (!isnull(params)) {
        new targetid;
        if (!sscanf(params, "u", targetid) && targetid != INVALID_PLAYER_ID && targetid != playerid && IsPlayerNearPlayer(playerid, targetid, 5.0)) {
            SendNearbyMessage(playerid, 12.0, X11_PLUM, "* %s menunjukkan KTA / Badge resminya kepada %s.", ReturnName(playerid, 0, 1), ReturnName(targetid, 0, 1));
            return KajurDoc_Open(targetid, playerid, KDOC_TYPE_KTA, -1);
        }
    }
    return KajurDoc_Open(playerid, playerid, KDOC_TYPE_KTA, -1);
}

CMD:badge(playerid, params[])
    return cmd_kta(playerid, params);
