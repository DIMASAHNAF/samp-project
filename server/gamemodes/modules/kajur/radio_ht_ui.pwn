/*==============================================================================
    Green Line Roleplay - Realistic Walkie-Talkie (HT) Full TextDraw UI
    Module: modules/kajur/radio_ht_ui.pwn

    Features:
      - Physical Handheld Transceiver (HT) Chassis on Right Viewport (640x480 safe)
      - Tactical Rubber Antenna + Top Channel/Voice Knob + Rotary PWR ON/OFF Knob
        right beside the antenna (HT starts OFF; click top knob to turn ON!)
      - Live Dynamic Digital LCD Backlight, LED Power Indicator, Signal Bars,
        Voice Mode Indicator, Frequency Readout, and Visual Battery Meter
      - Full Interactive 3x4 Keypad (0-9, CLR, OK) + Function Keys (MENU, VOICE,
        BAT+ Install Battery, EXIT)
      - 100% PC & Android Touchscreen Friendly; Zero Idle PlayerTextDraws
==============================================================================*/

#if defined _GL_RADIO_HT_UI_INC
    #endinput
#endif
#define _GL_RADIO_HT_UI_INC

#define GLHT_MAX_G      40

static Text:gHT_G[GLHT_MAX_G];
static gHT_GCount = 0;
static Text:gHT_BtnPower;
static Text:gHT_BtnModeKnob;
static Text:gHT_BtnMenu;
static Text:gHT_BtnVoice;
static Text:gHT_BtnBatt;
static Text:gHT_BtnExit;
static Text:gHT_BtnKey[12];
static bool:gHT_GCreated = false;

static PlayerText:gHT_PTD_LcdBg[MAX_PLAYERS];
static PlayerText:gHT_PTD_Led[MAX_PLAYERS];
static PlayerText:gHT_PTD_LcdTop[MAX_PLAYERS];
static PlayerText:gHT_PTD_BatLbl[MAX_PLAYERS];
static PlayerText:gHT_PTD_BatFill[MAX_PLAYERS];
static PlayerText:gHT_PTD_LcdFreq[MAX_PLAYERS];
static PlayerText:gHT_PTD_LcdSub[MAX_PLAYERS];

static bool:gHT_Open[MAX_PLAYERS] = {false, ...};
static gHT_OpenTick[MAX_PLAYERS] = {0, ...};
static gHT_Input[MAX_PLAYERS][8];

// ========================= HELPERS =========================

static GLHT_AddSpr(Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (gHT_GCount >= GLHT_MAX_G) return -1;
    new idx = gHT_GCount++;
    gHT_G[idx] = TextDrawCreate(x, y, tex);
    TextDrawFont(gHT_G[idx], 4);
    TextDrawTextSize(gHT_G[idx], w, h);
    TextDrawAlignment(gHT_G[idx], 1);
    TextDrawColor(gHT_G[idx], col);
    TextDrawSetShadow(gHT_G[idx], 0);
    TextDrawSetOutline(gHT_G[idx], 0);
    return idx;
}

static GLHT_AddTxt(Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gHT_GCount >= GLHT_MAX_G) return -1;
    new idx = gHT_GCount++;
    gHT_G[idx] = TextDrawCreate(x, y, txt);
    TextDrawFont(gHT_G[idx], font);
    TextDrawLetterSize(gHT_G[idx], lx, ly);
    TextDrawAlignment(gHT_G[idx], align);
    TextDrawColor(gHT_G[idx], col);
    TextDrawSetShadow(gHT_G[idx], 0);
    TextDrawSetOutline(gHT_G[idx], 0);
    TextDrawSetProportional(gHT_G[idx], 1);
    return idx;
}

static Text:GLHT_MakeBtn(Float:x, Float:y, const txt[], Float:lx, Float:ly, Float:bh, Float:bw, col, boxCol)
{
    new Text:td = TextDrawCreate(x, y, txt);
    TextDrawFont(td, 2);
    TextDrawLetterSize(td, lx, ly);
    TextDrawTextSize(td, bh, bw);
    TextDrawAlignment(td, 2);
    TextDrawColor(td, col);
    TextDrawUseBox(td, 1);
    TextDrawBoxColor(td, boxCol);
    TextDrawSetOutline(td, 0);
    TextDrawSetShadow(td, 0);
    TextDrawSetProportional(td, 1);
    TextDrawSetSelectable(td, 1);
    return td;
}

static GLHT_CreateGlobal()
{
    if (gHT_GCreated) return 1;
    gHT_GCount = 0;

    // 1. Tactical Rubber Antenna (Left Top: x=473..486, y=66..166)
    GLHT_AddSpr(473.5, 66.0, 11.0, 12.0, "LD_POOL:ball", 0x161E1AFF);
    GLHT_AddSpr(475.5, 72.0,  7.0, 82.0, "ld_spac:white", 0x1B241FFF);
    GLHT_AddSpr(474.5, 88.0,  9.0,  2.2, "ld_spac:white", 0x0C110EFF);
    GLHT_AddSpr(474.5, 108.0, 9.0,  2.2, "ld_spac:white", 0x0C110EFF);
    GLHT_AddSpr(474.5, 128.0, 9.0,  2.2, "ld_spac:white", 0x0C110EFF);
    GLHT_AddSpr(472.5, 152.0, 13.0, 15.0, "ld_spac:white", 0x26352CFF);
    GLHT_AddSpr(473.5, 154.0, 11.0,  1.5, "ld_spac:white", 0x39FF1488);

    // 2. Top Center Channel/Voice Rotary Knob Collar (x=505..526)
    GLHT_AddSpr(505.0, 152.0, 21.0, 14.0, "ld_spac:white", 0x1A261FFF);
    gHT_BtnModeKnob = GLHT_MakeBtn(515.5, 141.0, "MODE", 0.105, 0.56, 17.0, 21.0, 0xA7F3D0FF, 0x24332AFF);

    // 3. Top Right Rotary POWER ON/OFF Knob beside Antenna (x=539..576, y=134..166)
    GLHT_AddTxt(557.5, 123.5, "POWER KNOB", 2, 0.110, 0.56, 2, 0x39FF14FF);
    GLHT_AddSpr(539.0, 152.0, 37.0, 14.0, "ld_spac:white", 0x1A261FFF);
    GLHT_AddSpr(539.5, 134.5, 36.0, 20.5, "ld_spac:white", 0x283B30FF);
    gHT_BtnPower = GLHT_MakeBtn(557.5, 136.0, "ON/OFF", 0.130, 0.70, 18.0, 34.0, 0xF8FAFCFF, 0x15221AFF);

    // 4. Side Tactical PTT Grip (Left Edge) + Accessory Cover (Right Edge)
    GLHT_AddSpr(449.5, 194.0, 7.5, 56.0, "ld_spac:white", 0x16221BFF);
    GLHT_AddSpr(451.0, 200.0, 2.8, 44.0, "ld_spac:white", 0x39FF14EE);
    GLHT_AddSpr(591.0, 202.0, 3.5, 28.0, "ld_spac:white", 0x1C2B22FF);

    // 5. Rounded HT Main Body Chassis (x=456..592, y=166..428)
    new const colRim  = 0x1B2B22FA;
    new const colBody = 0x0A100DFA;
    GLHT_AddSpr(452.0, 162.0, 22.0, 24.0, "LD_BEAT:chit", colRim);
    GLHT_AddSpr(574.0, 162.0, 22.0, 24.0, "LD_BEAT:chit", colRim);
    GLHT_AddSpr(452.0, 408.0, 22.0, 24.0, "LD_BEAT:chit", colRim);
    GLHT_AddSpr(574.0, 408.0, 22.0, 24.0, "LD_BEAT:chit", colRim);
    GLHT_AddSpr(463.0, 166.0, 122.0, 262.0, "ld_spac:white", colRim);
    GLHT_AddSpr(456.0, 174.0, 136.0, 246.0, "ld_spac:white", colRim);

    GLHT_AddSpr(455.0, 165.0, 19.0, 21.0, "LD_BEAT:chit", colBody);
    GLHT_AddSpr(574.0, 165.0, 19.0, 21.0, "LD_BEAT:chit", colBody);
    GLHT_AddSpr(455.0, 408.0, 19.0, 21.0, "LD_BEAT:chit", colBody);
    GLHT_AddSpr(574.0, 408.0, 19.0, 21.0, "LD_BEAT:chit", colBody);
    GLHT_AddSpr(465.0, 168.5, 118.0, 257.0, "ld_spac:white", colBody);
    GLHT_AddSpr(458.5, 176.0, 131.0, 242.0, "ld_spac:white", colBody);

    // Top Accent + Branding ("GREEN LINE" + "GL-UV5R")
    GLHT_AddSpr(468.0, 170.0, 112.0, 2.0, "ld_spac:white", 0x39FF14D8);
    GLHT_AddTxt(482.5, 174.5, "GREEN LINE", 2, 0.140, 0.70, 1, 0x39FF14FF);
    GLHT_AddTxt(577.0, 174.5, "GL-UV5R",    2, 0.120, 0.62, 3, 0x94A3B8FF);

    // 6. Digital LCD Bezel Frame (x=469..579, y=189..257)
    GLHT_AddSpr(469.0, 189.0, 110.0, 68.0, "ld_spac:white", 0x050806FF);
    GLHT_AddSpr(471.0, 191.0, 106.0, 64.0, "ld_spac:white", 0x1E3A29B0);

    // 7. Speaker Grille Slits + Mic Hole (y=263..286)
    GLHT_AddSpr(478.0, 263.5, 92.0, 2.0, "ld_spac:white", 0x17241DFF);
    GLHT_AddSpr(478.0, 268.5, 92.0, 2.0, "ld_spac:white", 0x17241DFF);
    GLHT_AddSpr(478.0, 273.5, 92.0, 2.0, "ld_spac:white", 0x17241DFF);
    GLHT_AddSpr(478.0, 278.5, 92.0, 2.0, "ld_spac:white", 0x17241DFF);
    GLHT_AddTxt(524.0, 282.5, "MIC", 2, 0.100, 0.50, 2, 0x475569FF);

    // 8. 4 Function Buttons (MENU, VOICE, BAT+, EXIT)
    gHT_BtnMenu  = GLHT_MakeBtn(482.5, 293.0, "MENU",  0.115, 0.62, 14.0, 24.5, 0xE2E8F0FF, 0x182820EE);
    gHT_BtnVoice = GLHT_MakeBtn(510.0, 293.0, "VOICE", 0.115, 0.62, 14.0, 24.5, 0xA7F3D0FF, 0x182820EE);
    gHT_BtnBatt  = GLHT_MakeBtn(537.5, 293.0, "BAT+",  0.115, 0.62, 14.0, 24.5, 0xFDE047FF, 0x182820EE);
    gHT_BtnExit  = GLHT_MakeBtn(565.5, 293.0, "EXIT",  0.115, 0.62, 14.0, 24.5, 0xFCA5A5FF, 0x2B1416EE);

    // 9. Realistic 3x4 Numeric Keypad (1-9, CLR, 0, OK)
    static const kLbl[12][6] = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "OK" };
    for (new i = 0; i < 12; i++) {
        new col = i % 3;
        new row = i / 3;
        new Float:kx = 489.0 + (float(col) * 35.0);
        new Float:ky = 315.0 + (float(row) * 23.5);
        new txtCol = 0xF8FAFCFF;
        new boxCol = 0x15221BEE;
        if (i == 9)  { txtCol = 0xFCA5A5FF; boxCol = 0x2A1416EE; } // CLR
        if (i == 11) { txtCol = 0x052E16FF; boxCol = 0x39FF14F0; } // OK
        gHT_BtnKey[i] = GLHT_MakeBtn(kx, ky, kLbl[i], (i == 9 || i == 11) ? 0.130 : 0.175, 0.78, 17.5, 30.0, txtCol, boxCol);
    }

    // Bottom Keybind Hint
    GLHT_AddTxt(524.0, 412.5, "Z: VOICE RADIO  |  /WT: KETIK", 2, 0.105, 0.54, 2, 0x64748BFF);

    gHT_GCreated = true;
    return 1;
}

static GLHT_DestroyPTDs(playerid)
{
    if (gHT_PTD_LcdBg[playerid] != PlayerText:INVALID_TEXT_DRAW)   { PlayerTextDrawDestroy(playerid, gHT_PTD_LcdBg[playerid]);   gHT_PTD_LcdBg[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gHT_PTD_Led[playerid] != PlayerText:INVALID_TEXT_DRAW)     { PlayerTextDrawDestroy(playerid, gHT_PTD_Led[playerid]);     gHT_PTD_Led[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gHT_PTD_LcdTop[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gHT_PTD_LcdTop[playerid]);  gHT_PTD_LcdTop[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gHT_PTD_BatLbl[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gHT_PTD_BatLbl[playerid]);  gHT_PTD_BatLbl[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gHT_PTD_BatFill[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gHT_PTD_BatFill[playerid]); gHT_PTD_BatFill[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gHT_PTD_LcdFreq[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gHT_PTD_LcdFreq[playerid]); gHT_PTD_LcdFreq[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gHT_PTD_LcdSub[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gHT_PTD_LcdSub[playerid]);  gHT_PTD_LcdSub[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    return 1;
}

// ========================= EXPORTS =========================

forward GLRadioHT_Refresh(playerid);
public GLRadioHT_Refresh(playerid)
{
    if (!gHT_Open[playerid] || !IsPlayerConnected(playerid)) return 0;

    new bool:pwr = bool:CallLocalFunction("GLRadio_GetPower", "d", playerid);
    new batt = CallLocalFunction("GLRadio_GetBattery", "d", playerid);
    new freq = CallLocalFunction("GLRadio_GetActiveFreq", "d", playerid);
    new vmode = CallLocalFunction("GLRadio_GetVoiceMode", "d", playerid);

    // Power LED beside brand/top knob
    PlayerTextDrawColor(playerid, gHT_PTD_Led[playerid], pwr ? 0x39FF14FF : 0x7F1D1DFF);
    PlayerTextDrawShow(playerid, gHT_PTD_Led[playerid]);

    // LCD Backlight
    PlayerTextDrawColor(playerid, gHT_PTD_LcdBg[playerid], pwr ? 0x0D2E18FF : 0x0B100DFF);
    PlayerTextDrawShow(playerid, gHT_PTD_LcdBg[playerid]);

    // Battery visual bar & label
    new batCol = 0x39FF14FF;
    if (batt <= 15) batCol = 0xEF4444FF;
    else if (batt <= 40) batCol = 0xFACC15FF;

    new Float:bw = (float(clamp(batt, 0, 100)) / 100.0) * 11.0;
    if (bw < 1.2 && batt > 0) bw = 1.2;
    PlayerTextDrawTextSize(playerid, gHT_PTD_BatFill[playerid], bw, 4.5);
    PlayerTextDrawColor(playerid, gHT_PTD_BatFill[playerid], pwr ? batCol : 0x334155FF);
    PlayerTextDrawShow(playerid, gHT_PTD_BatFill[playerid]);

    PlayerTextDrawColor(playerid, gHT_PTD_BatLbl[playerid], pwr ? batCol : 0x64748BFF);
    PlayerTextDrawSetString(playerid, gHT_PTD_BatLbl[playerid], sprintf("%d%%", batt));
    PlayerTextDrawShow(playerid, gHT_PTD_BatLbl[playerid]);

    static const vTag[3][8] = { "BISIK", "NORM", "TERIAK" };
    new vm = clamp(vmode, 0, 2);

    if (!pwr) {
        PlayerTextDrawColor(playerid, gHT_PTD_LcdTop[playerid], 0x64748BFF);
        PlayerTextDrawSetString(playerid, gHT_PTD_LcdTop[playerid], "STATUS: OFF");
        PlayerTextDrawShow(playerid, gHT_PTD_LcdTop[playerid]);

        PlayerTextDrawColor(playerid, gHT_PTD_LcdFreq[playerid], 0x475569FF);
        PlayerTextDrawSetString(playerid, gHT_PTD_LcdFreq[playerid], "POWER OFF");
        PlayerTextDrawShow(playerid, gHT_PTD_LcdFreq[playerid]);

        PlayerTextDrawColor(playerid, gHT_PTD_LcdSub[playerid], 0x94A3B8FF);
        PlayerTextDrawSetString(playerid, gHT_PTD_LcdSub[playerid], (batt <= 0) ? "BAT HABIS! Klik BAT+" : "Klik kenop ON/OFF atas");
        PlayerTextDrawShow(playerid, gHT_PTD_LcdSub[playerid]);
    } else {
        PlayerTextDrawColor(playerid, gHT_PTD_LcdTop[playerid], 0x86EFACFF);
        PlayerTextDrawSetString(playerid, gHT_PTD_LcdTop[playerid], sprintf("SIG ||||  %s", vTag[vm]));
        PlayerTextDrawShow(playerid, gHT_PTD_LcdTop[playerid]);

        if (!isnull(gHT_Input[playerid])) {
            PlayerTextDrawColor(playerid, gHT_PTD_LcdFreq[playerid], 0xFDE047FF);
            PlayerTextDrawSetString(playerid, gHT_PTD_LcdFreq[playerid], sprintf("> %s_", gHT_Input[playerid]));
            PlayerTextDrawShow(playerid, gHT_PTD_LcdFreq[playerid]);

            PlayerTextDrawColor(playerid, gHT_PTD_LcdSub[playerid], 0xE2E8F0FF);
            PlayerTextDrawSetString(playerid, gHT_PTD_LcdSub[playerid], "Tekan OK untuk hubungkan");
            PlayerTextDrawShow(playerid, gHT_PTD_LcdSub[playerid]);
        } else if (freq > 0) {
            PlayerTextDrawColor(playerid, gHT_PTD_LcdFreq[playerid], 0x39FF14FF);
            PlayerTextDrawSetString(playerid, gHT_PTD_LcdFreq[playerid], sprintf("%d MHz", freq));
            PlayerTextDrawShow(playerid, gHT_PTD_LcdFreq[playerid]);

            PlayerTextDrawColor(playerid, gHT_PTD_LcdSub[playerid], 0xD1FAE5FF);
            PlayerTextDrawSetString(playerid, gHT_PTD_LcdSub[playerid], "ONLINE | Z:Voice /wt");
            PlayerTextDrawShow(playerid, gHT_PTD_LcdSub[playerid]);
        } else {
            PlayerTextDrawColor(playerid, gHT_PTD_LcdFreq[playerid], 0xA7F3D0FF);
            PlayerTextDrawSetString(playerid, gHT_PTD_LcdFreq[playerid], "STANDBY");
            PlayerTextDrawShow(playerid, gHT_PTD_LcdFreq[playerid]);

            PlayerTextDrawColor(playerid, gHT_PTD_LcdSub[playerid], 0x86EFACFF);
            PlayerTextDrawSetString(playerid, gHT_PTD_LcdSub[playerid], "Ketik angka freq + OK");
            PlayerTextDrawShow(playerid, gHT_PTD_LcdSub[playerid]);
        }
    }
    return 1;
}

forward GLRadioHT_IsOpen(playerid);
public GLRadioHT_IsOpen(playerid)
    return (IsPlayerConnected(playerid) && gHT_Open[playerid]) ? 1 : 0;

forward GLRadioHT_Close(playerid, bool:cancelSelect);
public GLRadioHT_Close(playerid, bool:cancelSelect)
{
    if (!gHT_Open[playerid]) return 0;

    for (new i = 0; i < gHT_GCount; i++) TextDrawHideForPlayer(playerid, gHT_G[i]);
    TextDrawHideForPlayer(playerid, gHT_BtnPower);
    TextDrawHideForPlayer(playerid, gHT_BtnModeKnob);
    TextDrawHideForPlayer(playerid, gHT_BtnMenu);
    TextDrawHideForPlayer(playerid, gHT_BtnVoice);
    TextDrawHideForPlayer(playerid, gHT_BtnBatt);
    TextDrawHideForPlayer(playerid, gHT_BtnExit);
    for (new i = 0; i < 12; i++) TextDrawHideForPlayer(playerid, gHT_BtnKey[i]);

    GLHT_DestroyPTDs(playerid);
    gHT_Open[playerid] = false;
    g_KajurSuiteUIOpen[playerid] = false;
    gHT_Input[playerid][0] = EOS;

    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    if (cancelSelect && IsPlayerConnected(playerid)) CancelSelectTextDraw(playerid);
    return 1;
}

forward GLRadioHT_Open(playerid);
public GLRadioHT_Open(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (!Inventory_HasItem(playerid, "Portable Radio") && PlayerData[playerid][pFaction] == -1)
        return SendErrorMessage(playerid, "Kamu harus memiliki Portable Radio terlebih dahulu (beli di 24/7 atau Elektronik)!");

    if (!gHT_GCreated) GLHT_CreateGlobal();
    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 12);
    if (gHT_Open[playerid]) GLRadioHT_Close(playerid, false);

    gHT_Open[playerid] = true;
    g_KajurSuiteUIOpen[playerid] = true;
    gHT_OpenTick[playerid] = GetTickCount();
    gHT_Input[playerid][0] = EOS;
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);

    for (new i = 0; i < gHT_GCount; i++) TextDrawShowForPlayer(playerid, gHT_G[i]);
    TextDrawShowForPlayer(playerid, gHT_BtnPower);
    TextDrawShowForPlayer(playerid, gHT_BtnModeKnob);
    TextDrawShowForPlayer(playerid, gHT_BtnMenu);
    TextDrawShowForPlayer(playerid, gHT_BtnVoice);
    TextDrawShowForPlayer(playerid, gHT_BtnBatt);
    TextDrawShowForPlayer(playerid, gHT_BtnExit);
    for (new i = 0; i < 12; i++) TextDrawShowForPlayer(playerid, gHT_BtnKey[i]);

    gHT_PTD_Led[playerid] = CreatePlayerTextDraw(playerid, 473.0, 175.0, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gHT_PTD_Led[playerid], 4);
    PlayerTextDrawTextSize(playerid, gHT_PTD_Led[playerid], 7.0, 7.6);
    PlayerTextDrawColor(playerid, gHT_PTD_Led[playerid], 0x7F1D1DFF);

    gHT_PTD_LcdBg[playerid] = CreatePlayerTextDraw(playerid, 472.5, 192.5, "ld_spac:white");
    PlayerTextDrawFont(playerid, gHT_PTD_LcdBg[playerid], 4);
    PlayerTextDrawTextSize(playerid, gHT_PTD_LcdBg[playerid], 103.0, 61.0);
    PlayerTextDrawColor(playerid, gHT_PTD_LcdBg[playerid], 0x0B100DFF);

    gHT_PTD_LcdTop[playerid] = CreatePlayerTextDraw(playerid, 475.5, 195.0, "STATUS");
    PlayerTextDrawFont(playerid, gHT_PTD_LcdTop[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gHT_PTD_LcdTop[playerid], 0.115, 0.58);
    PlayerTextDrawAlignment(playerid, gHT_PTD_LcdTop[playerid], 1);
    PlayerTextDrawColor(playerid, gHT_PTD_LcdTop[playerid], 0x86EFACFF);
    PlayerTextDrawSetOutline(playerid, gHT_PTD_LcdTop[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gHT_PTD_LcdTop[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gHT_PTD_LcdTop[playerid], 1);

    gHT_PTD_BatLbl[playerid] = CreatePlayerTextDraw(playerid, 560.5, 195.0, "100%");
    PlayerTextDrawFont(playerid, gHT_PTD_BatLbl[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gHT_PTD_BatLbl[playerid], 0.110, 0.56);
    PlayerTextDrawAlignment(playerid, gHT_PTD_BatLbl[playerid], 3);
    PlayerTextDrawColor(playerid, gHT_PTD_BatLbl[playerid], 0x39FF14FF);
    PlayerTextDrawSetOutline(playerid, gHT_PTD_BatLbl[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gHT_PTD_BatLbl[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gHT_PTD_BatLbl[playerid], 1);

    gHT_PTD_BatFill[playerid] = CreatePlayerTextDraw(playerid, 562.5, 196.0, "ld_spac:white");
    PlayerTextDrawFont(playerid, gHT_PTD_BatFill[playerid], 4);
    PlayerTextDrawTextSize(playerid, gHT_PTD_BatFill[playerid], 11.0, 4.5);
    PlayerTextDrawColor(playerid, gHT_PTD_BatFill[playerid], 0x39FF14FF);

    gHT_PTD_LcdFreq[playerid] = CreatePlayerTextDraw(playerid, 524.0, 211.0, "POWER OFF");
    PlayerTextDrawFont(playerid, gHT_PTD_LcdFreq[playerid], 2);
    PlayerTextDrawLetterSize(playerid, gHT_PTD_LcdFreq[playerid], 0.235, 1.25);
    PlayerTextDrawAlignment(playerid, gHT_PTD_LcdFreq[playerid], 2);
    PlayerTextDrawColor(playerid, gHT_PTD_LcdFreq[playerid], 0x39FF14FF);
    PlayerTextDrawSetOutline(playerid, gHT_PTD_LcdFreq[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gHT_PTD_LcdFreq[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gHT_PTD_LcdFreq[playerid], 1);

    gHT_PTD_LcdSub[playerid] = CreatePlayerTextDraw(playerid, 524.0, 237.5, "Klik kenop ON/OFF atas");
    PlayerTextDrawFont(playerid, gHT_PTD_LcdSub[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gHT_PTD_LcdSub[playerid], 0.130, 0.66);
    PlayerTextDrawAlignment(playerid, gHT_PTD_LcdSub[playerid], 2);
    PlayerTextDrawColor(playerid, gHT_PTD_LcdSub[playerid], 0xD1FAE5FF);
    PlayerTextDrawSetOutline(playerid, gHT_PTD_LcdSub[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gHT_PTD_LcdSub[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gHT_PTD_LcdSub[playerid], 1);

    GLRadioHT_Refresh(playerid);
    SelectTextDraw(playerid, 0x39FF14FF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

forward GLRadioHT_OnClickTD(playerid, Text:clickedid);
public GLRadioHT_OnClickTD(playerid, Text:clickedid)
{
    if (!gHT_Open[playerid]) return 0;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gHT_OpenTick[playerid] < 350) return 1;
        GLRadioHT_Close(playerid, false);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gHT_BtnExit) {
        GLRadioHT_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    if (clickedid == gHT_BtnPower) {
        gHT_Input[playerid][0] = EOS;
        CallLocalFunction("GLRadio_TogglePower", "d", playerid);
        PlayerPlaySound(playerid, 1145, 0.0, 0.0, 0.0);
        GLRadioHT_Refresh(playerid);
        return 1;
    }

    if (clickedid == gHT_BtnModeKnob || clickedid == gHT_BtnVoice) {
        CallLocalFunction("GLRadio_CycleVoiceMode", "d", playerid);
        PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
        GLRadioHT_Refresh(playerid);
        return 1;
    }

    if (clickedid == gHT_BtnBatt) {
        CallLocalFunction("GLRadio_InstallBattery", "d", playerid);
        GLRadioHT_Refresh(playerid);
        return 1;
    }

    if (clickedid == gHT_BtnMenu) {
        GLRadioHT_Close(playerid, true);
        CallLocalFunction("GLRadio_OpenClassicMenu", "d", playerid);
        return 1;
    }

    static const kDigits[12][2] = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "" };
    for (new i = 0; i < 12; i++) {
        if (clickedid != gHT_BtnKey[i]) continue;

        if (i == 9) { // CLR
            new len = strlen(gHT_Input[playerid]);
            if (len > 0) gHT_Input[playerid][len - 1] = EOS;
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            GLRadioHT_Refresh(playerid);
            return 1;
        }
        if (i == 11) { // OK
            if (!CallLocalFunction("GLRadio_GetPower", "d", playerid)) {
                PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
                ShowKajurToast(playerid, TOAST_ERROR, "RADIO HT MATI", "Klik kenop ON/OFF di sebelah antena terlebih dahulu!", 3500);
                return 1;
            }
            if (isnull(gHT_Input[playerid])) {
                ShowKajurToast(playerid, TOAST_INFO, "INPUT FREKUENSI", "Tekan keypad angka (1-9999) lalu tekan OK.", 3000);
                return 1;
            }
            new targetFreq = strval(gHT_Input[playerid]);
            gHT_Input[playerid][0] = EOS;
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            new res = CallLocalFunction("GLRadio_TuneFromHT", "dd", playerid, targetFreq);
            if (res == 2) {
                // Needs PIN dialog -> close HT cursor smoothly so dialog takes focus
                GLRadioHT_Close(playerid, true);
            } else {
                GLRadioHT_Refresh(playerid);
            }
            return 1;
        }
        // Digit 0-9
        if (!CallLocalFunction("GLRadio_GetPower", "d", playerid)) {
            PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_INFO, "POWER OFF", "Putar/klik kenop ON/OFF di atas untuk menyalakan HT.", 3000);
            return 1;
        }
        if (strlen(gHT_Input[playerid]) < 4) {
            strcat(gHT_Input[playerid], kDigits[i], 8);
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            GLRadioHT_Refresh(playerid);
        } else {
            PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        }
        return 1;
    }

    return 1;
}

// ========================= COMMAND =========================

CMD:ht(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");
    if (PlayerData[playerid][pInjured] || PlayerData[playerid][pCuffed] || PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pJailTime] > 0)
        return SendErrorMessage(playerid, "Kamu tidak bisa membuka Walkie-Talkie HT sekarang.");

    return GLRadioHT_Open(playerid);
}

// ========================= Y_HOOKS LIFECYCLE =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    GLHT_CreateGlobal();
    print("[Green Line Module] Realistic Walkie-Talkie HT TextDraw UI loaded (/ht, /radio).");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gHT_Open[playerid] = false;
    gHT_Input[playerid][0] = EOS;
    gHT_PTD_LcdBg[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gHT_PTD_Led[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gHT_PTD_LcdTop[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gHT_PTD_BatLbl[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gHT_PTD_BatFill[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gHT_PTD_LcdFreq[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gHT_PTD_LcdSub[playerid] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gHT_Open[playerid]) GLRadioHT_Close(playerid, false);
    return 1;
}
