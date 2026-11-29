/*==============================================================================
    Kajur Roleplay - Modern Admin Spectate HUD & Direct In-Game Registration
    Developer: hotwill
    Module: modules/kajur/spec_hud.pwn

    Features:
      1. Sleek Glassmorphic Admin Spectate HUD (Bottom-Center)
         - Live target Name/ID/UCP, HP, Armor, Ping, Weapon/Ammo, Cash/Bank,
           Vehicle/Speed, Zone, Interior/VW, plus quick command hints
         - Auto-activates on /spectate and hides on /spectate off
         - Toggle via /spechud
      2. Direct In-Game Registration Dialogs (KajurInGameReg & KajurInGameRegConfirm)
         - Allows new public players to register directly in-game with SHA256+Salt
==============================================================================*/

#if defined _KAJUR_SPEC_HUD_INCLUDED
    #endinput
#endif
#define _KAJUR_SPEC_HUD_INCLUDED

// ========================= IN-GAME REGISTRATION =========================

Dialog:KajurInGameReg(playerid, response, listitem, inputtext[])
{
    if (!response) {
        SendServerMessage(playerid, "Registrasi dibatalkan.");
        return KickEx(playerid);
    }

    if (strlen(inputtext) < 6 || strlen(inputtext) > 32) {
        return Dialog_Show(playerid, KajurInGameReg, DIALOG_STYLE_PASSWORD, "Green Line Roleplay - Registrasi Akun",
            ""WHITE"Selamat datang di "CYAN"Green Line Roleplay"WHITE", "YELLOW"%s"WHITE"!\n\n\
            "RED"ERROR: Password harus 6 sampai 32 karakter!\n\
            "WHITE"Masukkan password baru untuk mendaftar:", "Daftar", "Keluar", ReturnName(playerid));
    }

    for (new i = 0; i < 64; i++) {
        AccountData[playerid][pSalt][i] = random(79) + 47;
    }
    AccountData[playerid][pSalt][64] = EOS;
    SHA256_PassHash(inputtext, AccountData[playerid][pSalt], AccountData[playerid][pPassword], 65);

    Dialog_Show(playerid, KajurInGameRegConfirm, DIALOG_STYLE_PASSWORD, "Konfirmasi Password",
        ""WHITE"Masukkan ulang password yang baru kamu buat untuk konfirmasi:", "Konfirmasi", "Kembali");
    return 1;
}

Dialog:KajurInGameRegConfirm(playerid, response, listitem, inputtext[])
{
    if (!response) {
        return Dialog_Show(playerid, KajurInGameReg, DIALOG_STYLE_PASSWORD, "Green Line Roleplay - Registrasi Akun",
            ""WHITE"Selamat datang di "CYAN"Green Line Roleplay"WHITE", "YELLOW"%s"WHITE"!\n\n\
            Masukkan password baru untuk mendaftar langsung:\n\
            "GREY"(Minimal 6 sampai 32 karakter)", "Daftar", "Keluar", ReturnName(playerid));
    }

    new hash[65];
    SHA256_PassHash(inputtext, AccountData[playerid][pSalt], hash, sizeof(hash));
    if (strcmp(hash, AccountData[playerid][pPassword]) != 0) {
        return Dialog_Show(playerid, KajurInGameRegConfirm, DIALOG_STYLE_PASSWORD, "Konfirmasi Password",
            ""RED"ERROR: Password tidak cocok!\n\n"WHITE"Masukkan ulang password yang sama atau klik Kembali:", "Konfirmasi", "Kembali");
    }

    GetPlayerIp(playerid, AccountData[playerid][pIP], 16);
    GetPlayerName(playerid, AccountData[playerid][pUsername], MAX_PLAYER_NAME + 1);
    AccountData[playerid][pRegisterDate] = gettime();
    AccountData[playerid][pWhiteList] = 1;
    AccountData[playerid][pAdmin] = 0;
    format(AccountData[playerid][pVerifyCode], 32, "0");

    new query[512];
    mysql_format(g_iHandle, query, sizeof(query),
        "INSERT INTO `accounts` (`Username`, `Password`, `Salt`, `IP`, `RegisterDate`, `VerifyCode`, `WhiteList`, `DiscordID`) VALUES ('%e', '%e', '%e', '%e', '%d', '0', '1', '0')",
        AccountData[playerid][pUsername],
        AccountData[playerid][pPassword],
        AccountData[playerid][pSalt],
        AccountData[playerid][pIP],
        AccountData[playerid][pRegisterDate]
    );
    mysql_tquery(g_iHandle, query, "KajurOnInGameRegistered", "d", playerid);
    return 1;
}

forward KajurOnInGameRegistered(playerid);
public KajurOnInGameRegistered(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    AccountData[playerid][pID] = cache_insert_id();
    AccountData[playerid][pLogged] = 1;

    SendClientMessageEx(playerid, X11_LIGHTBLUE, "===============================================================");
    SendClientMessageEx(playerid, COLOR_WHITE, "Selamat datang di "CYAN"Green Line Roleplay"WHITE", "YELLOW"%s"WHITE"!", AccountData[playerid][pUsername]);
    SendClientMessageEx(playerid, COLOR_WHITE, "Akun UCP berhasil dibuat! Silakan pilih "GREEN"<New Character>"WHITE" untuk mulai bermain.");
    SendClientMessageEx(playerid, X11_LIGHTBLUE, "===============================================================");
    ShowKajurToast(playerid, TOAST_SUCCESS, "REGISTRASI BERHASIL", "Akun UCP aktif! Buat karakter RP pertamamu.", 5000);

    for (new i = 0; i < MAX_CHARACTERS; i++) {
        CharacterList[playerid][i][0] = EOS;
    }
    ShowCharacterMenu(playerid);
    return 1;
}

// ========================= MODERN ADMIN SPECTATE HUD =========================

static Text:gSpecHUD_Global[5];
static bool:gSpecHUD_GlobalCreated = false;

static PlayerText:gSpecHUD_Player[MAX_PLAYERS][4];
static bool:gSpecHUD_PlayerCreated[MAX_PLAYERS] = {false, ...};
static bool:gSpecHUD_Shown[MAX_PLAYERS] = {false, ...};
static bool:gSpecHUD_Enabled[MAX_PLAYERS] = {true, ...};
static gSpecHUD_Timer = -1;

static SpecHUD_CreateGlobal()
{
    if (gSpecHUD_GlobalCreated)
        return 1;

    // 0: Outer dark shadow (safely inside y=370..436)
    gSpecHUD_Global[0] = TextDrawCreate(148.0, 370.0, "ld_spac:white");
    TextDrawFont(gSpecHUD_Global[0], 4);
    TextDrawTextSize(gSpecHUD_Global[0], 344.0, 66.0);
    TextDrawColor(gSpecHUD_Global[0], 0x07120BBA);

    // 1: Main slate card
    gSpecHUD_Global[1] = TextDrawCreate(150.0, 372.0, "ld_spac:white");
    TextDrawFont(gSpecHUD_Global[1], 4);
    TextDrawTextSize(gSpecHUD_Global[1], 340.0, 62.0);
    TextDrawColor(gSpecHUD_Global[1], 0x0E2B19E8);

    // 2: Top crimson admin accent bar
    gSpecHUD_Global[2] = TextDrawCreate(150.0, 372.0, "ld_spac:white");
    TextDrawFont(gSpecHUD_Global[2], 4);
    TextDrawTextSize(gSpecHUD_Global[2], 340.0, 2.5);
    TextDrawColor(gSpecHUD_Global[2], 0xEF4444FF);

    // 3: Footer divider
    gSpecHUD_Global[3] = TextDrawCreate(158.0, 418.0, "ld_spac:white");
    TextDrawFont(gSpecHUD_Global[3], 4);
    TextDrawTextSize(gSpecHUD_Global[3], 324.0, 1.0);
    TextDrawColor(gSpecHUD_Global[3], 0x1E3A29AA);

    // 4: Quick command hints
    gSpecHUD_Global[4] = TextDrawCreate(320.0, 421.0, "~y~/freeze  ~w~-  ~y~/aslap  ~w~-  ~y~/jail  ~w~-  ~y~/kick  ~w~-  ~y~/check  ~w~-  ~r~/spec off");
    TextDrawFont(gSpecHUD_Global[4], 1);
    TextDrawLetterSize(gSpecHUD_Global[4], 0.18, 0.85);
    TextDrawAlignment(gSpecHUD_Global[4], 2);
    TextDrawColor(gSpecHUD_Global[4], 0xDCFCE7FF);
    TextDrawSetOutline(gSpecHUD_Global[4], 0);
    TextDrawSetShadow(gSpecHUD_Global[4], 0);
    TextDrawSetProportional(gSpecHUD_Global[4], 1);

    gSpecHUD_GlobalCreated = true;
    return 1;
}

static SpecHUD_CreatePlayer(playerid)
{
    if (gSpecHUD_PlayerCreated[playerid])
        return 1;

    // 0: Target title (Left)
    gSpecHUD_Player[playerid][0] = CreatePlayerTextDraw(playerid, 158.0, 377.0, "SPECTATING: -");
    PlayerTextDrawFont(playerid, gSpecHUD_Player[playerid][0], 2);
    PlayerTextDrawLetterSize(playerid, gSpecHUD_Player[playerid][0], 0.22, 1.00);
    PlayerTextDrawAlignment(playerid, gSpecHUD_Player[playerid][0], 1);
    PlayerTextDrawColor(playerid, gSpecHUD_Player[playerid][0], 0xF8FAFCFF);
    PlayerTextDrawSetOutline(playerid, gSpecHUD_Player[playerid][0], 0);
    PlayerTextDrawSetShadow(playerid, gSpecHUD_Player[playerid][0], 0);
    PlayerTextDrawSetProportional(playerid, gSpecHUD_Player[playerid][0], 1);

    // 1: State / Ping badge (Right)
    gSpecHUD_Player[playerid][1] = CreatePlayerTextDraw(playerid, 482.0, 377.0, "ONFOOT - PING 0ms");
    PlayerTextDrawFont(playerid, gSpecHUD_Player[playerid][1], 2);
    PlayerTextDrawLetterSize(playerid, gSpecHUD_Player[playerid][1], 0.19, 0.92);
    PlayerTextDrawAlignment(playerid, gSpecHUD_Player[playerid][1], 3);
    PlayerTextDrawColor(playerid, gSpecHUD_Player[playerid][1], 0x52FF2EFF);
    PlayerTextDrawSetOutline(playerid, gSpecHUD_Player[playerid][1], 0);
    PlayerTextDrawSetShadow(playerid, gSpecHUD_Player[playerid][1], 0);
    PlayerTextDrawSetProportional(playerid, gSpecHUD_Player[playerid][1], 1);

    // 2: Line 1 stats (HP, Armor, Weapon, Cash/Bank)
    gSpecHUD_Player[playerid][2] = CreatePlayerTextDraw(playerid, 158.0, 392.0, "_");
    PlayerTextDrawFont(playerid, gSpecHUD_Player[playerid][2], 1);
    PlayerTextDrawLetterSize(playerid, gSpecHUD_Player[playerid][2], 0.19, 0.90);
    PlayerTextDrawAlignment(playerid, gSpecHUD_Player[playerid][2], 1);
    PlayerTextDrawColor(playerid, gSpecHUD_Player[playerid][2], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gSpecHUD_Player[playerid][2], 0);
    PlayerTextDrawSetShadow(playerid, gSpecHUD_Player[playerid][2], 0);
    PlayerTextDrawSetProportional(playerid, gSpecHUD_Player[playerid][2], 1);

    // 3: Line 2 stats (Vehicle/Speed, Zone, Int/VW)
    gSpecHUD_Player[playerid][3] = CreatePlayerTextDraw(playerid, 158.0, 404.0, "_");
    PlayerTextDrawFont(playerid, gSpecHUD_Player[playerid][3], 1);
    PlayerTextDrawLetterSize(playerid, gSpecHUD_Player[playerid][3], 0.19, 0.90);
    PlayerTextDrawAlignment(playerid, gSpecHUD_Player[playerid][3], 1);
    PlayerTextDrawColor(playerid, gSpecHUD_Player[playerid][3], 0x86B896FF);
    PlayerTextDrawSetOutline(playerid, gSpecHUD_Player[playerid][3], 0);
    PlayerTextDrawSetShadow(playerid, gSpecHUD_Player[playerid][3], 0);
    PlayerTextDrawSetProportional(playerid, gSpecHUD_Player[playerid][3], 1);

    gSpecHUD_PlayerCreated[playerid] = true;
    gSpecHUD_Shown[playerid] = false;
    return 1;
}

static SpecHUD_Show(playerid)
{
    if (!gSpecHUD_GlobalCreated) SpecHUD_CreateGlobal();
    if (!gSpecHUD_PlayerCreated[playerid]) SpecHUD_CreatePlayer(playerid);

    // Hide old ugly spectate boxes
    PlayerTextDrawHide(playerid, PlayerTextdraws[playerid][textdraw_spectate][0]);
    PlayerTextDrawHide(playerid, PlayerTextdraws[playerid][textdraw_spectate][1]);

    for (new i = 0; i < sizeof(gSpecHUD_Global); i++)
        TextDrawShowForPlayer(playerid, gSpecHUD_Global[i]);
    for (new i = 0; i < 4; i++)
        PlayerTextDrawShow(playerid, gSpecHUD_Player[playerid][i]);

    gSpecHUD_Shown[playerid] = true;
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

static SpecHUD_Hide(playerid)
{
    if (!gSpecHUD_Shown[playerid])
        return 0;

    for (new i = 0; i < sizeof(gSpecHUD_Global); i++)
        TextDrawHideForPlayer(playerid, gSpecHUD_Global[i]);
    if (gSpecHUD_PlayerCreated[playerid]) {
        for (new i = 0; i < 4; i++)
            PlayerTextDrawHide(playerid, gSpecHUD_Player[playerid][i]);
    }
    gSpecHUD_Shown[playerid] = false;
    CallLocalFunction("KajurHUD_SyncVisibility", "d", playerid);
    return 1;
}

forward KajurSpecHUD_Update();
public KajurSpecHUD_Update()
{
    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || AccountData[i][pAdmin] < 1)
            continue;

        new target = PlayerData[i][pSpectator];
        if (gSpecHUD_Enabled[i] && GetPlayerState(i) == PLAYER_STATE_SPECTATING && target != INVALID_PLAYER_ID && IsPlayerConnected(target)) {
            if (!gSpecHUD_Shown[i])
                SpecHUD_Show(i);

            new Float:hp, Float:arm, Float:x, Float:y, Float:z;
            GetPlayerHealth(target, hp);
            GetPlayerArmour(target, arm);
            GetPlayerPos(target, x, y, z);

            new wep = GetPlayerWeapon(target);
            new ammo = GetPlayerAmmo(target);
            new ping = GetPlayerPing(target);
            new stateStr[16];
            switch (GetPlayerState(target)) {
                case PLAYER_STATE_DRIVER: format(stateStr, sizeof(stateStr), "DRIVER");
                case PLAYER_STATE_PASSENGER: format(stateStr, sizeof(stateStr), "PASSENGER");
                default: format(stateStr, sizeof(stateStr), "ONFOOT");
            }

            PlayerTextDrawSetString(i, gSpecHUD_Player[i][0], sprintf("~r~SPEC ~w~%s (ID: %d)  ~g~[%s]", ReturnName(target, 0), target, ReturnAdminName(target)));
            PlayerTextDrawSetString(i, gSpecHUD_Player[i][1], sprintf("%s - PING %dms", stateStr, ping));
            PlayerTextDrawSetString(i, gSpecHUD_Player[i][2], sprintf("~r~HP: ~w~%.0f   ~g~ARMOR: ~w~%.0f   ~y~WEP: ~w~%d (%d)   ~g~CASH: ~w~$%d   ~g~BANK: ~w~$%d",
                hp, arm, wep, ammo, GetMoney(target), PlayerData[target][pBankMoney]));

            if (IsPlayerInAnyVehicle(target)) {
                new vid = GetPlayerVehicleID(target);
                new Float:vhp;
                GetVehicleHealth(vid, vhp);
                new spd = floatround(GetVehicleSpeed(vid, true));
                PlayerTextDrawSetString(i, gSpecHUD_Player[i][3], sprintf("~g~VEH: ~w~%s (%d KM/H - %.0f HP)   ~y~LOC: ~w~%s   ~w~INT:%d VW:%d",
                    GetVehicleNameByModel(GetVehicleModel(vid)), spd, vhp, GetLocation(x, y, z), GetPlayerInterior(target), GetPlayerVirtualWorld(target)));
            } else {
                PlayerTextDrawSetString(i, gSpecHUD_Player[i][3], sprintf("~y~LOC: ~w~%s  -  ~w~INT: %d  VW: %d  -  POS: %.1f, %.1f, %.1f",
                    GetLocation(x, y, z), GetPlayerInterior(target), GetPlayerVirtualWorld(target), x, y, z));
            }
        } else if (gSpecHUD_Shown[i]) {
            SpecHUD_Hide(i);
        }
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    SpecHUD_CreateGlobal();
    if (gSpecHUD_Timer != -1) KillTimer(gSpecHUD_Timer);
    gSpecHUD_Timer = SetTimer("KajurSpecHUD_Update", 500, true);
    print("[Green Line Module] Modern Admin Spec HUD & In-Game Register loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gSpecHUD_PlayerCreated[playerid] = false;
    gSpecHUD_Shown[playerid] = false;
    gSpecHUD_Enabled[playerid] = true;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gSpecHUD_PlayerCreated[playerid]) {
        for (new i = 0; i < 4; i++)
            PlayerTextDrawDestroy(playerid, gSpecHUD_Player[playerid][i]);
        gSpecHUD_PlayerCreated[playerid] = false;
    }
    gSpecHUD_Shown[playerid] = false;
    return 1;
}

CMD:spechud(playerid, params[])
{
    if (CheckAdmin(playerid, 1))
        return PermissionError(playerid);

    gSpecHUD_Enabled[playerid] = !gSpecHUD_Enabled[playerid];
    if (!gSpecHUD_Enabled[playerid]) SpecHUD_Hide(playerid);

    ShowKajurToast(playerid, TOAST_INFO, "ADMIN SPEC HUD", gSpecHUD_Enabled[playerid] ? "Modern Spectate HUD diaktifkan." : "Modern Spectate HUD dimatikan.", 3000);
    return 1;
}
