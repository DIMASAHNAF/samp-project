/*==============================================================================
    Green Line Roleplay - Modern One-Step Character Creator UI (PC & Android)
    Module: modules/kajur/char_creator_ui.pwn

    Features:
      - Right-side Neon Green glass panel leaving left 2/3 clear for live 3D ped
      - Direct clickable cards (no secondary "Update -> Personal" menu)
      - Instant Gender toggle (updates 3D skin live)
      - Direct Tanggal Lahir & Asal Karakter inputs (auto-restores cursor)
      - Built-in Skin Selector (< PREV | NEXT > | PUTAR) right on the panel
      - Zero memory leaks: Global static frame + tracked PlayerTextDraws
==============================================================================*/

#if defined _GL_CHAR_CREATOR_INC
    #endinput
#endif
#define _GL_CHAR_CREATOR_INC

#define MAX_GLCHAR_PTD  24

static Text:gCharUI_G[6];
static bool:gCharUI_GlobalCreated = false;

static PlayerText:gCharUI_TD[MAX_PLAYERS][MAX_GLCHAR_PTD];
static gCharUI_TDCount[MAX_PLAYERS] = {0, ...};
static PlayerText:gCharUI_DynTxt[MAX_PLAYERS][5]; // 0=Name, 1=Gender, 2=Birth, 3=Origin, 4=Skin
static PlayerText:gCharUI_Btn[MAX_PLAYERS][7];    // 0=Gender, 1=Birth, 2=Origin, 3=Prev, 4=Next, 5=Rotate, 6=Finish

static bool:gCharUI_Open[MAX_PLAYERS] = {false, ...};
static gCharUI_SkinIdx[MAX_PLAYERS] = {0, ...};
static Float:gCharUI_RotAngle[MAX_PLAYERS] = {45.5, ...};
static gCharUI_OpenTick[MAX_PLAYERS] = {0, ...};

static const gCharUI_Origins[][32] = {
    "Indonesia",
    "United States of America",
    "United Kingdom",
    "Japan",
    "South Korea",
    "Malaysia",
    "Singapore",
    "Australia",
    "Germany",
    "Canada",
    "France",
    "Brazil",
    "Russia"
};

// ========================= GLOBAL LAYOUT =========================

static GLCharUI_CreateGlobal()
{
    if (gCharUI_GlobalCreated) return 1;

    // [0] Main dark emerald glass panel (x=420..626, y=82..408)
    gCharUI_G[0] = TextDrawCreate(420.0, 82.0, "LD_SPAC:white");
    TextDrawFont(gCharUI_G[0], 4);
    TextDrawTextSize(gCharUI_G[0], 206.0, 326.0);
    TextDrawColor(gCharUI_G[0], 0x07120BEA);

    // [1] Top neon green accent bar
    gCharUI_G[1] = TextDrawCreate(420.0, 82.0, "LD_SPAC:white");
    TextDrawFont(gCharUI_G[1], 4);
    TextDrawTextSize(gCharUI_G[1], 206.0, 3.0);
    TextDrawColor(gCharUI_G[1], 0x39FF14FF);

    // [2] Header Brand
    gCharUI_G[2] = TextDrawCreate(523.0, 91.0, "GREEN LINE ~g~~h~ROLEPLAY");
    TextDrawFont(gCharUI_G[2], 2);
    TextDrawLetterSize(gCharUI_G[2], 0.23, 1.15);
    TextDrawAlignment(gCharUI_G[2], 2);
    TextDrawColor(gCharUI_G[2], 0xF8FAFCFF);
    TextDrawSetOutline(gCharUI_G[2], 0);
    TextDrawSetShadow(gCharUI_G[2], 0);
    TextDrawSetProportional(gCharUI_G[2], 1);

    // [3] Header Subtitle
    gCharUI_G[3] = TextDrawCreate(523.0, 105.0, "PEMBUATAN KARAKTER BARU");
    TextDrawFont(gCharUI_G[3], 1);
    TextDrawLetterSize(gCharUI_G[3], 0.145, 0.72);
    TextDrawAlignment(gCharUI_G[3], 2);
    TextDrawColor(gCharUI_G[3], 0x86B896FF);
    TextDrawSetOutline(gCharUI_G[3], 0);
    TextDrawSetShadow(gCharUI_G[3], 0);
    TextDrawSetProportional(gCharUI_G[3], 1);

    // [4] Divider strip
    gCharUI_G[4] = TextDrawCreate(430.0, 118.0, "LD_SPAC:white");
    TextDrawFont(gCharUI_G[4], 4);
    TextDrawTextSize(gCharUI_G[4], 186.0, 1.0);
    TextDrawColor(gCharUI_G[4], 0x1E3A29FF);

    // [5] Bottom hint
    gCharUI_G[5] = TextDrawCreate(523.0, 393.0, "Klik kotak langsung untuk mengisi | /resetcursor");
    TextDrawFont(gCharUI_G[5], 1);
    TextDrawLetterSize(gCharUI_G[5], 0.135, 0.68);
    TextDrawAlignment(gCharUI_G[5], 2);
    TextDrawColor(gCharUI_G[5], 0x86B896FF);
    TextDrawSetOutline(gCharUI_G[5], 0);
    TextDrawSetShadow(gCharUI_G[5], 0);
    TextDrawSetProportional(gCharUI_G[5], 1);

    gCharUI_GlobalCreated = true;
    return 1;
}

// ========================= HELPERS =========================

static PlayerText:GLCharUI_AddSprite(playerid, Float:x, Float:y, Float:w, Float:h, col, bool:selectable = false)
{
    if (gCharUI_TDCount[playerid] >= MAX_GLCHAR_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, td, 4);
    PlayerTextDrawTextSize(playerid, td, w, h);
    PlayerTextDrawColor(playerid, td, col);
    if (selectable) PlayerTextDrawSetSelectable(playerid, td, 1);
    PlayerTextDrawShow(playerid, td);
    gCharUI_TD[playerid][gCharUI_TDCount[playerid]++] = td;
    return td;
}

static PlayerText:GLCharUI_AddTxt(playerid, Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gCharUI_TDCount[playerid] >= MAX_GLCHAR_PTD) return PlayerText:INVALID_TEXT_DRAW;
    new PlayerText:td = CreatePlayerTextDraw(playerid, x, y, txt);
    PlayerTextDrawFont(playerid, td, font);
    PlayerTextDrawLetterSize(playerid, td, lx, ly);
    PlayerTextDrawAlignment(playerid, td, align);
    PlayerTextDrawColor(playerid, td, col);
    PlayerTextDrawSetOutline(playerid, td, 0);
    PlayerTextDrawSetShadow(playerid, td, 0);
    PlayerTextDrawSetProportional(playerid, td, 1);
    PlayerTextDrawShow(playerid, td);
    gCharUI_TD[playerid][gCharUI_TDCount[playerid]++] = td;
    return td;
}

static GLCharUI_DestroyPlayerTD(playerid)
{
    for (new i = 0; i < gCharUI_TDCount[playerid]; i++) {
        if (gCharUI_TD[playerid][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gCharUI_TD[playerid][i]);
            gCharUI_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    gCharUI_TDCount[playerid] = 0;
    for (new i = 0; i < 5; i++) gCharUI_DynTxt[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 7; i++) gCharUI_Btn[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

static GLCharUI_ResetVars(playerid)
{
    gCharUI_Open[playerid] = false;
    gCharUI_SkinIdx[playerid] = 0;
    gCharUI_RotAngle[playerid] = 45.5;
    gCharUI_OpenTick[playerid] = 0;
    gCharUI_TDCount[playerid] = 0;
    for (new i = 0; i < MAX_GLCHAR_PTD; i++) gCharUI_TD[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 5; i++) gCharUI_DynTxt[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    for (new i = 0; i < 7; i++) gCharUI_Btn[playerid][i] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

static GLCharUI_ApplySkin(playerid)
{
    new maxSkins = (PlayerData[playerid][pGender] == 2) ? sizeof(g_aFemaleSkins) : sizeof(g_aMaleSkins);
    if (gCharUI_SkinIdx[playerid] < 0) gCharUI_SkinIdx[playerid] = maxSkins - 1;
    if (gCharUI_SkinIdx[playerid] >= maxSkins) gCharUI_SkinIdx[playerid] = 0;

    new modelid = (PlayerData[playerid][pGender] == 2) ? g_aFemaleSkins[gCharUI_SkinIdx[playerid]] : g_aMaleSkins[gCharUI_SkinIdx[playerid]];
    PlayerData[playerid][pSkin] = modelid;
    SetPlayerSkinEx(playerid, modelid);
    return modelid;
}

static GLCharUI_RefreshLabels(playerid)
{
    if (!gCharUI_Open[playerid]) return 0;

    new str[96];
    format(str, sizeof(str), "~g~~h~NAMA KARAKTER~n~~w~%s", ReturnName(playerid, 0));
    PlayerTextDrawSetString(playerid, gCharUI_DynTxt[playerid][0], str);

    format(str, sizeof(str), "~g~~h~GENDER ~w~(Klik Ganti)~n~%s",
        (PlayerData[playerid][pGender] == 2) ? "~p~Perempuan" : "~g~Laki-laki");
    PlayerTextDrawSetString(playerid, gCharUI_DynTxt[playerid][1], str);

    if (strlen(PlayerData[playerid][pBirthdate]) > 0)
        format(str, sizeof(str), "~g~~h~TANGGAL LAHIR~n~~w~%s", PlayerData[playerid][pBirthdate]);
    else
        format(str, sizeof(str), "~g~~h~TANGGAL LAHIR~n~~y~[Klik untuk Isi]");
    PlayerTextDrawSetString(playerid, gCharUI_DynTxt[playerid][2], str);

    if (strlen(PlayerData[playerid][pOrigin]) > 0)
        format(str, sizeof(str), "~g~~h~ASAL KARAKTER~n~~w~%s", PlayerData[playerid][pOrigin]);
    else
        format(str, sizeof(str), "~g~~h~ASAL KARAKTER~n~~y~[Klik untuk Pilih]");
    PlayerTextDrawSetString(playerid, gCharUI_DynTxt[playerid][3], str);

    new maxSkins = (PlayerData[playerid][pGender] == 2) ? sizeof(g_aFemaleSkins) : sizeof(g_aMaleSkins);
    format(str, sizeof(str), "~g~~h~SKIN (%d/%d)  ~w~ID: %d",
        gCharUI_SkinIdx[playerid] + 1, maxSkins, PlayerData[playerid][pSkin]);
    PlayerTextDrawSetString(playerid, gCharUI_DynTxt[playerid][4], str);
    return 1;
}

static GLCharUI_Close(playerid, bool:cancelCursor = true)
{
    if (gCharUI_GlobalCreated) {
        for (new i = 0; i < sizeof(gCharUI_G); i++) {
            TextDrawHideForPlayer(playerid, gCharUI_G[i]);
        }
    }
    GLCharUI_DestroyPlayerTD(playerid);
    new bool:wasOpen = gCharUI_Open[playerid];
    gCharUI_Open[playerid] = false;
    if (wasOpen && cancelCursor && IsPlayerConnected(playerid)) {
        CancelSelectTextDraw(playerid);
    }
    return 1;
}

static GLCharUI_Finalize(playerid)
{
    if (!strlen(PlayerData[playerid][pBirthdate])) {
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        return SendErrorMessage(playerid, "Tanggal lahir belum diisi! Klik kotak TANGGAL LAHIR di panel.");
    }
    if (!strlen(PlayerData[playerid][pOrigin])) {
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        return SendErrorMessage(playerid, "Asal karakter belum dipilih! Klik kotak ASAL KARAKTER di panel.");
    }

    GLCharUI_Close(playerid, true);
    SetPVarInt(playerid, "SelectDia", 0);

    for (new i = 0; i < 30; i++) SendClientMessage(playerid, -1, "");

    KajurTab_StripColorTags(PlayerData[playerid][pOrigin], PlayerData[playerid][pOrigin], 32);

    PlayerData[playerid][pCreated] = 1;
    PlayerData[playerid][pTutorialTime] = 0;
    PlayerData[playerid][pScore] = 1;
    PlayerData[playerid][pMinutes] = 0;
    PlayerData[playerid][pHour] = 0;
    PlayerData[playerid][pMinute] = 0;
    PlayerData[playerid][pSecond] = 0;
    for (new i = 0; i < 6; i++) PlayerData[playerid][pAuto][i] = 0;
    PlayerData[playerid][pLogged] = 1;
    PlayerData[playerid][pRegisterDate] = gettime();

    new q[512];
    mysql_format(g_iHandle, q, sizeof(q),
        "UPDATE `characters` SET `RegisterDate` = '%d', `Created` = 1, `Skin` = '%d', `Gender` = '%d', `Birthdate` = '%e', `Origin` = '%e' WHERE `ID` = '%d'",
        PlayerData[playerid][pRegisterDate], PlayerData[playerid][pSkin], PlayerData[playerid][pGender],
        PlayerData[playerid][pBirthdate], PlayerData[playerid][pOrigin], PlayerData[playerid][pID]);
    mysql_tquery(g_iHandle, q);

    SetPlayerSkinEx(playerid, PlayerData[playerid][pSkin]);
    TogglePlayerSpectating(playerid, false);
    SetDefaultSpawn(playerid);
    SetPlayerScore(playerid, PlayerData[playerid][pScore]);

    SendClientMessageEx(playerid, COLOR_CLIENT, "Green Line Roleplay | Selamat datang di Los Santos, %s!", ReturnName(playerid, 0));
    SendClientMessageEx(playerid, X11_WHITE, "Gunakan "YELLOW"/faq"WHITE", "YELLOW"/panduan"WHITE", "YELLOW"/gps"WHITE", "YELLOW"/hp"WHITE", dan "YELLOW"/tablet"WHITE" untuk mulai beraktivitas.");

    // Grant New Citizen Starter Pack ($500 + Sanchez di Garkot + GL Tablet + Radio + Bekal)
    CallLocalFunction("KajurStarter_Grant", "dd", playerid, 1);

    SQL_SaveCharacter(playerid);
    SQL_SaveAccounts(playerid);

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    if (!g_KajurHUDActive[playerid]) {
        TogglePlayerGUI(playerid, true);
        TextDrawShowForPlayer(playerid, gServerTextdraws[2]);
        if (PlayerData[playerid][pHUD] == 1) {
            ShowPlayerProgressBar(playerid, PlayerData[playerid][hungry]);
            ShowPlayerProgressBar(playerid, PlayerData[playerid][energy]);
        }
    }

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "KARAKTER SELESAI!", sprintf("Selamat datang di Green Line Roleplay, %s!", ReturnName(playerid, 0)), 5000);
    return 1;
}

// ========================= PUBLIC ENTRY & CLICK HOOKS =========================

forward KajurCharUI_Open(playerid);
public KajurCharUI_Open(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pCreated])
        return 0;

    if (!gCharUI_GlobalCreated) GLCharUI_CreateGlobal();
    GLCharUI_DestroyPlayerTD(playerid);

    for (new i = 0; i < 20; i++) SendClientMessage(playerid, -1, "");

    TogglePlayerGUI(playerid, false);
    HidePlayerProgressBar(playerid, PlayerData[playerid][hungry]);
    HidePlayerProgressBar(playerid, PlayerData[playerid][energy]);
    PlayerTextDrawHide(playerid, PlayerTextdraws[playerid][textdraw_spectate][1]);
    ResetWeapons(playerid);

    if (PlayerData[playerid][pGender] != 1 && PlayerData[playerid][pGender] != 2) {
        PlayerData[playerid][pGender] = 1;
    }
    PlayerData[playerid][pOrigin][0] = EOS;
    PlayerData[playerid][pBirthdate][0] = EOS;
    gCharUI_SkinIdx[playerid] = 0;
    gCharUI_RotAngle[playerid] = 45.5;
    GLCharUI_ApplySkin(playerid);

    SetPlayerPos(playerid, 258.0770, -42.3550, 1002.0234);
    SetPlayerFacingAngle(playerid, gCharUI_RotAngle[playerid]);
    SetPlayerInterior(playerid, 14);
    SetPlayerVirtualWorld(playerid, playerid + 3);
    SetPlayerCameraPos(playerid, 255.014175, -39.542194, 1002.023437);
    SetPlayerCameraLookAt(playerid, 257.987945, -42.462291, 1002.023437);
    TogglePlayerControllable(playerid, 0);

    for (new i = 0; i < sizeof(gCharUI_G); i++) {
        TextDrawShowForPlayer(playerid, gCharUI_G[i]);
    }

    // Name header strip
    GLCharUI_AddSprite(playerid, 430.0, 124.0, 186.0, 30.0, 0x0E2417E6, false);
    gCharUI_DynTxt[playerid][0] = GLCharUI_AddTxt(playerid, 436.0, 128.0, "Name", 1, 0.165, 0.84, 1, 0xF8FAFCFF);

    // Card 0: Gender (direct toggle)
    gCharUI_Btn[playerid][0]    = GLCharUI_AddSprite(playerid, 430.0, 160.0, 186.0, 34.0, 0x122B1CE6, true);
    GLCharUI_AddSprite(playerid, 430.0, 160.0, 3.0, 34.0, 0x39FF14FF, false);
    gCharUI_DynTxt[playerid][1] = GLCharUI_AddTxt(playerid, 438.0, 165.0, "Gender", 1, 0.165, 0.84, 1, 0xF8FAFCFF);

    // Card 1: Tanggal Lahir (direct input)
    gCharUI_Btn[playerid][1]    = GLCharUI_AddSprite(playerid, 430.0, 200.0, 186.0, 34.0, 0x122B1CE6, true);
    GLCharUI_AddSprite(playerid, 430.0, 200.0, 3.0, 34.0, 0x39FF14FF, false);
    gCharUI_DynTxt[playerid][2] = GLCharUI_AddTxt(playerid, 438.0, 205.0, "Birth", 1, 0.165, 0.84, 1, 0xF8FAFCFF);

    // Card 2: Asal Karakter (direct list)
    gCharUI_Btn[playerid][2]    = GLCharUI_AddSprite(playerid, 430.0, 240.0, 186.0, 34.0, 0x122B1CE6, true);
    GLCharUI_AddSprite(playerid, 430.0, 240.0, 3.0, 34.0, 0x39FF14FF, false);
    gCharUI_DynTxt[playerid][3] = GLCharUI_AddTxt(playerid, 438.0, 245.0, "Origin", 1, 0.165, 0.84, 1, 0xF8FAFCFF);

    // Card 3: Skin selector + inline < | > | Putar
    GLCharUI_AddSprite(playerid, 430.0, 282.0, 186.0, 20.0, 0x0E2417E6, false);
    gCharUI_DynTxt[playerid][4] = GLCharUI_AddTxt(playerid, 436.0, 285.0, "Skin", 1, 0.16, 0.82, 1, 0xF8FAFCFF);

    gCharUI_Btn[playerid][3] = GLCharUI_AddSprite(playerid, 430.0, 306.0, 56.0, 26.0, 0x163824F2, true);
    GLCharUI_AddTxt(playerid, 458.0, 313.0, "< PREV", 2, 0.125, 0.72, 2, 0xFFFFFFFF);

    gCharUI_Btn[playerid][5] = GLCharUI_AddSprite(playerid, 492.0, 306.0, 62.0, 26.0, 0x12261AE6, true);
    GLCharUI_AddTxt(playerid, 523.0, 313.0, "PUTAR", 2, 0.125, 0.72, 2, 0x86B896FF);

    gCharUI_Btn[playerid][4] = GLCharUI_AddSprite(playerid, 560.0, 306.0, 56.0, 26.0, 0x163824F2, true);
    GLCharUI_AddTxt(playerid, 588.0, 313.0, "NEXT >", 2, 0.125, 0.72, 2, 0xFFFFFFFF);

    // Card 4: Finish button
    gCharUI_Btn[playerid][6] = GLCharUI_AddSprite(playerid, 430.0, 348.0, 186.0, 32.0, 0x22C55EFF, true);
    GLCharUI_AddTxt(playerid, 523.0, 357.0, "SELESAI & MASUK KOTA", 2, 0.145, 0.82, 2, 0x051408FF);

    gCharUI_Open[playerid] = true;
    gCharUI_OpenTick[playerid] = GetTickCount();

    GLCharUI_RefreshLabels(playerid);
    SelectTextDraw(playerid, 0x39FF14FF);
    SendServerMessage(playerid, "Lengkapi data karakter di panel sebelah kanan secara langsung, lalu klik SELESAI.");
    return 1;
}

forward GLCharUI_ReselectTimer(playerid);
public GLCharUI_ReselectTimer(playerid)
{
    if (IsPlayerConnected(playerid) && gCharUI_Open[playerid] && !Dialog_Opened(playerid)) {
        SelectTextDraw(playerid, 0x39FF14FF);
    }
    return 1;
}

forward KajurCharUI_OnClickTD(playerid, Text:clickedid);
public KajurCharUI_OnClickTD(playerid, Text:clickedid)
{
    if (!gCharUI_Open[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gCharUI_OpenTick[playerid] < 350) return 1;
        if (!Dialog_Opened(playerid)) {
            SetTimerEx("GLCharUI_ReselectTimer", 100, false, "d", playerid);
        }
        return 1;
    }
    return 0;
}

forward KajurCharUI_OnClickPTD(playerid, PlayerText:playertextid);
public KajurCharUI_OnClickPTD(playerid, PlayerText:playertextid)
{
    if (!gCharUI_Open[playerid]) return 0;
    if (Dialog_Opened(playerid)) return 1;

    if (playertextid == gCharUI_Btn[playerid][0]) {
        // Direct toggle Gender + swap skin live
        PlayerData[playerid][pGender] = (PlayerData[playerid][pGender] == 1) ? 2 : 1;
        gCharUI_SkinIdx[playerid] = 0;
        GLCharUI_ApplySkin(playerid);
        GLCharUI_RefreshLabels(playerid);
        PlayerPlaySound(playerid, 1054, 0.0, 0.0, 0.0);
        return 1;
    }
    if (playertextid == gCharUI_Btn[playerid][1]) {
        Dialog_Show(playerid, GLChar_DateBirth, DIALOG_STYLE_INPUT, "Tanggal Lahir Karakter",
            WHITE"Masukkan tanggal lahir dengan format {39FF14}DD/MM/YYYY\n{94A3B8}Contoh: 17/08/2000", "Simpan", "Batal");
        return 1;
    }
    if (playertextid == gCharUI_Btn[playerid][2]) {
        new countries[512];
        countries[0] = EOS;
        for (new i = 0; i < sizeof(gCharUI_Origins); i++) {
            strcat(countries, gCharUI_Origins[i]);
            strcat(countries, "\n");
        }
        strcat(countries, "{39FF14}Isi Negara / Kota Sendiri...");
        Dialog_Show(playerid, GLChar_Origin, DIALOG_STYLE_LIST, "Pilih Asal Karakter", countries, "Pilih", "Batal");
        return 1;
    }
    if (playertextid == gCharUI_Btn[playerid][3]) {
        gCharUI_SkinIdx[playerid]--;
        GLCharUI_ApplySkin(playerid);
        GLCharUI_RefreshLabels(playerid);
        PlayerPlaySound(playerid, 1053, 0.0, 0.0, 0.0);
        return 1;
    }
    if (playertextid == gCharUI_Btn[playerid][4]) {
        gCharUI_SkinIdx[playerid]++;
        GLCharUI_ApplySkin(playerid);
        GLCharUI_RefreshLabels(playerid);
        PlayerPlaySound(playerid, 1052, 0.0, 0.0, 0.0);
        return 1;
    }
    if (playertextid == gCharUI_Btn[playerid][5]) {
        gCharUI_RotAngle[playerid] += 45.0;
        if (gCharUI_RotAngle[playerid] >= 360.0) gCharUI_RotAngle[playerid] -= 360.0;
        SetPlayerFacingAngle(playerid, gCharUI_RotAngle[playerid]);
        PlayerPlaySound(playerid, 1054, 0.0, 0.0, 0.0);
        return 1;
    }
    if (playertextid == gCharUI_Btn[playerid][6]) {
        GLCharUI_Finalize(playerid);
        return 1;
    }
    return 0;
}

// ========================= DIALOGS =========================

Dialog:GLChar_DateBirth(playerid, response, listitem, inputtext[])
{
    if (!gCharUI_Open[playerid]) return 1;
    if (response) {
        new iDay, iMonth, iYear, day, month, year;
        getdate(year, month, day);
        static const arrMonthDays[] = {31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};

        if (sscanf(inputtext, "p</>ddd", iDay, iMonth, iYear) || iYear < 1940 || iYear > (year - 13) || iMonth < 1 || iMonth > 12 || iDay < 1 || iDay > arrMonthDays[iMonth - 1]) {
            return Dialog_Show(playerid, GLChar_DateBirth, DIALOG_STYLE_INPUT, "Tanggal Lahir Karakter",
                RED"Format salah atau umur tidak valid (minimal 13 tahun)!\n"WHITE"Gunakan format {39FF14}DD/MM/YYYY {94A3B8}(Contoh: 17/08/2000):",
                "Simpan", "Batal");
        }
        if (iMonth == 2 && iDay == 29 && !((iYear % 4 == 0 && iYear % 100 != 0) || (iYear % 400 == 0))) {
            return Dialog_Show(playerid, GLChar_DateBirth, DIALOG_STYLE_INPUT, "Tanggal Lahir Karakter",
                RED"Tahun tersebut bukan tahun kabisat (Februari maksimal 28 hari)!\n"WHITE"Gunakan format {39FF14}DD/MM/YYYY {94A3B8}(Contoh: 17/08/2000):",
                "Simpan", "Batal");
        }
        format(PlayerData[playerid][pBirthdate], 24, "%02d/%02d/%04d", iDay, iMonth, iYear);
        GLCharUI_RefreshLabels(playerid);
        PlayerPlaySound(playerid, 1054, 0.0, 0.0, 0.0);
    }
    SetTimerEx("GLCharUI_ReselectTimer", 100, false, "d", playerid);
    return 1;
}

Dialog:GLChar_Origin(playerid, response, listitem, inputtext[])
{
    if (!gCharUI_Open[playerid]) return 1;
    if (response) {
        if (listitem == sizeof(gCharUI_Origins)) {
            return Dialog_Show(playerid, GLChar_OriginCustom, DIALOG_STYLE_INPUT, "Asal Karakter (Custom)",
                WHITE"Masukkan nama negara/kota asal karaktermu (3 - 28 karakter):", "Simpan", "Batal");
        }
        if (listitem >= 0 && listitem < sizeof(gCharUI_Origins)) {
            format(PlayerData[playerid][pOrigin], 32, "%s", gCharUI_Origins[listitem]);
            GLCharUI_RefreshLabels(playerid);
            PlayerPlaySound(playerid, 1054, 0.0, 0.0, 0.0);
        }
    }
    SetTimerEx("GLCharUI_ReselectTimer", 100, false, "d", playerid);
    return 1;
}

Dialog:GLChar_OriginCustom(playerid, response, listitem, inputtext[])
{
    if (!gCharUI_Open[playerid]) return 1;
    if (response) {
        new cleanOrigin[32];
        KajurTab_StripColorTags(inputtext, cleanOrigin, sizeof(cleanOrigin));
        if (strlen(cleanOrigin) < 3 || strlen(cleanOrigin) > 28) {
            return Dialog_Show(playerid, GLChar_OriginCustom, DIALOG_STYLE_INPUT, "Asal Karakter (Custom)",
                RED"Panjang teks harus 3 - 28 karakter!\n"WHITE"Masukkan nama negara/kota asal:", "Simpan", "Batal");
        }
        format(PlayerData[playerid][pOrigin], 32, "%s", cleanOrigin);
        GLCharUI_RefreshLabels(playerid);
        PlayerPlaySound(playerid, 1054, 0.0, 0.0, 0.0);
    }
    SetTimerEx("GLCharUI_ReselectTimer", 100, false, "d", playerid);
    return 1;
}

// ========================= Y_HOOKS LIFECYCLE =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    GLCharUI_CreateGlobal();
    printf("[Green Line Module] Modern Character Creator UI loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    GLCharUI_ResetVars(playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    GLCharUI_Close(playerid, false);
    GLCharUI_ResetVars(playerid);
    return 1;
}
