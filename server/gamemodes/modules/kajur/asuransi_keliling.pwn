/*==============================================================================
    Kajur Roleplay - Asuransi Keliling System (Biasa & Paksa)
    Developer: hotwill
    Module: modules/kajur/asuransi_keliling.pwn

    Features:
      - Mode BIASA: Kendaraan aman jika dinaiki ATAU dikunci (/lock)
      - Mode PAKSA: Kendaraan HANYA aman jika ada player di kursi PENGEMUDI
      - Opsi A Sweep:
          * Kendaraan milik player masuk Kantor Asuransi GRATIS
            (cInsideInsurance = 1, cInsuranceTime = 0, TIDAK potong slot asuransi)
          * Kendaraan temporary (/veh) dihapus permanen
          * Kendaraan faksi / job / rental / statis di-respawn ke lokasi asal
      - Modern Glassmorphic Global TextDraw Banner + Animated Progress Bar + Sound
      - Manual Admin commands (/asuransikeliling, /ak, /cancelak) + Auto-Schedule (/autoak)
==============================================================================*/

#if defined _KAJUR_AK_INC
    #endinput
#endif
#define _KAJUR_AK_INC

#define AK_MODE_NONE    0
#define AK_MODE_BIASA   1
#define AK_MODE_PAKSA   2

#define AK_BAR_MAX_W    112.0

static Text:gAK_TD[12];
static bool:gAK_TDCreated = false;

static gAK_Active = 0;          // 0 = idle, 1 = countdown, 2 = summary display
static gAK_Mode = AK_MODE_NONE;
static gAK_TimeLeft = 0;
static gAK_TimeTotal = 60;
static gAK_Timer = -1;
static gAK_HideTimer = -1;

// Auto-schedule state
static bool:gAK_AutoEnabled = true;
static gAK_AutoIntervalMin = 60;
static gAK_AutoMode = AK_MODE_BIASA;
static gAK_AutoTimer = -1;
static bool:gAK_FreeSweep[MAX_DYNAMIC_VEHICLES] = {false, ...};

forward AK_ConsumeFreeSweep(carid);
public AK_ConsumeFreeSweep(carid)
{
    if (carid < 0 || carid >= MAX_DYNAMIC_VEHICLES) return 0;
    if (gAK_FreeSweep[carid]) {
        gAK_FreeSweep[carid] = false;
        return 1;
    }
    return 0;
}

// Helpers
static AK_GetDriver(vehicleid)
{
    foreach (new i : Player) {
        if (IsPlayerConnected(i) && GetPlayerState(i) == PLAYER_STATE_DRIVER && GetPlayerVehicleID(i) == vehicleid) {
            return i;
        }
    }
    return INVALID_PLAYER_ID;
}

static bool:AK_HasAnyOccupant(vehicleid)
{
    foreach (new i : Player) {
        if (IsPlayerConnected(i) && IsPlayerInVehicle(i, vehicleid)) {
            return true;
        }
    }
    return false;
}

static AK_CreateTextDraws()
{
    if (gAK_TDCreated)
        return 1;

    // Sleek Compact Right-Edge Card (x=462..630, y=194..250 — clears Toast y=140..184 & Speedo y=268!)
    // 0: Outer subtle drop shadow
    gAK_TD[0] = TextDrawCreate(460.0, 192.0, "ld_spac:white");
    TextDrawFont(gAK_TD[0], 4);
    TextDrawTextSize(gAK_TD[0], 172.0, 60.0);
    TextDrawColor(gAK_TD[0], 0x07120BB5);

    // 1: Main glassmorphic card
    gAK_TD[1] = TextDrawCreate(462.0, 194.0, "ld_spac:white");
    TextDrawFont(gAK_TD[1], 4);
    TextDrawTextSize(gAK_TD[1], 168.0, 56.0);
    TextDrawColor(gAK_TD[1], 0x0E2B19E8);

    // 2: Top ultra-thin glow line
    gAK_TD[2] = TextDrawCreate(462.0, 194.0, "ld_spac:white");
    TextDrawFont(gAK_TD[2], 4);
    TextDrawTextSize(gAK_TD[2], 168.0, 1.8);
    TextDrawColor(gAK_TD[2], 0x39FF14FF);

    // 3: Left accent bar
    gAK_TD[3] = TextDrawCreate(462.0, 194.0, "ld_spac:white");
    TextDrawFont(gAK_TD[3], 4);
    TextDrawTextSize(gAK_TD[3], 3.2, 56.0);
    TextDrawColor(gAK_TD[3], 0x39FF14FF);

    // 4: Mode pill badge background
    gAK_TD[4] = TextDrawCreate(586.0, 199.0, "ld_spac:white");
    TextDrawFont(gAK_TD[4], 4);
    TextDrawTextSize(gAK_TD[4], 38.0, 11.0);
    TextDrawColor(gAK_TD[4], 0x39FF1444);

    // 5: Mode pill badge label
    gAK_TD[5] = TextDrawCreate(605.0, 199.8, "BIASA");
    TextDrawFont(gAK_TD[5], 2);
    TextDrawLetterSize(gAK_TD[5], 0.165, 0.80);
    TextDrawAlignment(gAK_TD[5], 2);
    TextDrawColor(gAK_TD[5], 0x52FF2EFF);
    TextDrawSetOutline(gAK_TD[5], 0);
    TextDrawSetShadow(gAK_TD[5], 0);
    TextDrawSetProportional(gAK_TD[5], 1);

    // 6: Header title
    gAK_TD[6] = TextDrawCreate(470.0, 199.5, "ASURANSI KELILING");
    TextDrawFont(gAK_TD[6], 2);
    TextDrawLetterSize(gAK_TD[6], 0.185, 0.88);
    TextDrawAlignment(gAK_TD[6], 1);
    TextDrawColor(gAK_TD[6], 0xF8FAFCFF);
    TextDrawSetOutline(gAK_TD[6], 0);
    TextDrawSetShadow(gAK_TD[6], 0);
    TextDrawSetProportional(gAK_TD[6], 1);

    // 7: Subtitle / instruction line (compact 1-line inside right card)
    gAK_TD[7] = TextDrawCreate(470.0, 213.0, "Kunci (/lock) atau naiki mobil!");
    TextDrawFont(gAK_TD[7], 1);
    TextDrawLetterSize(gAK_TD[7], 0.145, 0.72);
    TextDrawTextSize(gAK_TD[7], 624.0, 0.0);
    TextDrawAlignment(gAK_TD[7], 1);
    TextDrawColor(gAK_TD[7], 0xDCFCE7FF);
    TextDrawSetOutline(gAK_TD[7], 0);
    TextDrawSetShadow(gAK_TD[7], 0);
    TextDrawSetProportional(gAK_TD[7], 1);

    // 8: Progress bar track
    gAK_TD[8] = TextDrawCreate(470.0, 239.0, "ld_spac:white");
    TextDrawFont(gAK_TD[8], 4);
    TextDrawTextSize(gAK_TD[8], AK_BAR_MAX_W, 4.2);
    TextDrawColor(gAK_TD[8], 0x12261AFF);

    // 9: Progress bar fill (dynamic width)
    gAK_TD[9] = TextDrawCreate(470.0, 239.0, "ld_spac:white");
    TextDrawFont(gAK_TD[9], 4);
    TextDrawTextSize(gAK_TD[9], AK_BAR_MAX_W, 4.2);
    TextDrawColor(gAK_TD[9], 0x39FF14FF);

    // 10: Countdown digital clock
    gAK_TD[10] = TextDrawCreate(624.0, 234.5, "01:00");
    TextDrawFont(gAK_TD[10], 2);
    TextDrawLetterSize(gAK_TD[10], 0.215, 0.98);
    TextDrawAlignment(gAK_TD[10], 3);
    TextDrawColor(gAK_TD[10], 0xF8FAFCFF);
    TextDrawSetOutline(gAK_TD[10], 0);
    TextDrawSetShadow(gAK_TD[10], 0);
    TextDrawSetProportional(gAK_TD[10], 1);

    // 11: Small KAJUR RP footer badge tag
    gAK_TD[11] = TextDrawCreate(470.0, 227.5, "GREEN LINE RP - VEHICLE CLEANUP");
    TextDrawFont(gAK_TD[11], 2);
    TextDrawLetterSize(gAK_TD[11], 0.125, 0.62);
    TextDrawAlignment(gAK_TD[11], 1);
    TextDrawColor(gAK_TD[11], 0x4D7C5EFF);
    TextDrawSetOutline(gAK_TD[11], 0);
    TextDrawSetShadow(gAK_TD[11], 0);
    TextDrawSetProportional(gAK_TD[11], 1);

    gAK_TDCreated = true;
    return 1;
}

stock AK_ShowForPlayer(playerid)
{
    if (!gAK_TDCreated || gAK_Active == 0)
        return 0;
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    for (new i = 0; i < sizeof(gAK_TD); i++) {
        TextDrawShowForPlayer(playerid, gAK_TD[i]);
    }
    return 1;
}

static AK_ShowForAll()
{
    if (!gAK_TDCreated)
        AK_CreateTextDraws();

    foreach (new p : Player) {
        if (IsPlayerConnected(p) && SQL_IsCharacterLogged(p) && IsPlayerSpawned(p)) {
            for (new i = 0; i < sizeof(gAK_TD); i++) {
                TextDrawShowForPlayer(p, gAK_TD[i]);
            }
        }
    }
    return 1;
}

static AK_HideForAll()
{
    if (!gAK_TDCreated)
        return 0;

    for (new i = 0; i < sizeof(gAK_TD); i++) {
        TextDrawHideForAll(gAK_TD[i]);
    }
    return 1;
}

static AK_PlaySoundAll(soundid)
{
    foreach (new i : Player) {
        if (IsPlayerConnected(i)) {
            PlayerPlaySound(i, soundid, 0.0, 0.0, 0.0);
        }
    }
    return 1;
}

static AK_ApplyTheme(mode)
{
    if (mode == AK_MODE_PAKSA) {
        TextDrawColor(gAK_TD[2], 0xFF3B5CFF);
        TextDrawColor(gAK_TD[3], 0xFF3B5CFF);
        TextDrawColor(gAK_TD[4], 0xFF3B5C40);
        TextDrawColor(gAK_TD[5], 0xFF6B81FF);
        TextDrawSetString(gAK_TD[5], "PAKSA");
        TextDrawSetString(gAK_TD[7], "~r~WAJIB~w~ duduk di kursi ~y~PENGEMUDI~w~!");
        TextDrawColor(gAK_TD[9], 0xFF3B5CFF);
    } else {
        TextDrawColor(gAK_TD[2], 0x39FF14FF);
        TextDrawColor(gAK_TD[3], 0x39FF14FF);
        TextDrawColor(gAK_TD[4], 0x39FF1438);
        TextDrawColor(gAK_TD[5], 0x52FF2EFF);
        TextDrawSetString(gAK_TD[5], "BIASA");
        TextDrawSetString(gAK_TD[7], "Kunci (~g~/lock~w~) atau naiki mobil!");
        TextDrawColor(gAK_TD[9], 0x39FF14FF);
    }
    TextDrawSetString(gAK_TD[6], "ASURANSI KELILING");
    TextDrawSetString(gAK_TD[11], "GREEN LINE RP - VEHICLE CLEANUP");
    TextDrawColor(gAK_TD[10], 0xF8FAFCFF);
    return 1;
}

stock AK_Start(mode, seconds, const triggeredBy[] = "SISTEM")
{
    if (gAK_Active == 1)
        return 0;

    if (!gAK_TDCreated)
        AK_CreateTextDraws();

    if (gAK_HideTimer != -1) {
        KillTimer(gAK_HideTimer);
        gAK_HideTimer = -1;
    }
    if (gAK_Timer != -1) {
        KillTimer(gAK_Timer);
        gAK_Timer = -1;
    }

    if (seconds < 10) seconds = 10;
    if (seconds > 300) seconds = 300;

    gAK_Mode = mode;
    gAK_TimeTotal = seconds;
    gAK_TimeLeft = seconds;
    gAK_Active = 1;

    AK_ApplyTheme(mode);

    new mins = gAK_TimeLeft / 60;
    new secs = gAK_TimeLeft % 60;
    TextDrawSetString(gAK_TD[10], sprintf("%02d:%02d", mins, secs));
    TextDrawTextSize(gAK_TD[9], AK_BAR_MAX_W, 4.2);

    AK_ShowForAll();
    AK_PlaySoundAll(1057);

    if (mode == AK_MODE_PAKSA) {
        SendClientMessageToAllEx(X11_TOMATO_1, "[ASURANSI KELILING - PAKSA] "WHITE"Dimulai oleh "YELLOW"%s"WHITE"! Semua kendaraan tanpa "RED"PENGEMUDI"WHITE" disapu dalam "YELLOW"%d detik"WHITE".", triggeredBy, seconds);
    } else {
        SendClientMessageToAllEx(X11_LIGHTBLUE, "[ASURANSI KELILING - BIASA] "WHITE"Dimulai oleh "YELLOW"%s"WHITE"! Kunci ("YELLOW"/lock"WHITE") atau naiki kendaraanmu dalam "YELLOW"%d detik"WHITE".", triggeredBy, seconds);
    }

    gAK_Timer = SetTimer("AK_OnTick", 1000, true);
    return 1;
}

static AK_ExecuteSweep()
{
    new sweptPlayer = 0, sweptTemp = 0, sweptOther = 0;
    new bool:attachedTrailer[MAX_VEHICLES];
    new maxv = GetVehiclePoolSize();
    if (maxv >= MAX_VEHICLES) maxv = MAX_VEHICLES - 1;

    for (new tv = 1; tv <= maxv; tv++) {
        if (!IsValidVehicle(tv) || GetVehicleVirtualWorld(tv) != 0) continue;
        if (IsTrailerAttachedToVehicle(tv)) {
            new tr = GetVehicleTrailer(tv);
            if (tr >= 1 && tr < MAX_VEHICLES) attachedTrailer[tr] = true;
        }
    }

    for (new vid = 1; vid <= maxv; vid++) {
        if (!IsValidVehicle(vid))
            continue;
        if (GetVehicleVirtualWorld(vid) != 0 || attachedTrailer[vid])
            continue;

        // Driver seated -> ALWAYS SAFE in both BIASA and PAKSA
        if (AK_GetDriver(vid) != INVALID_PLAYER_ID)
            continue;

        // Protect active Diver, SkyClean, and Courier temp job vehicles while worker is in shift
        if (CallLocalFunction("KajurSkyClean_OwnsVeh", "d", vid) || CallLocalFunction("KajurDiver_OwnsVeh", "d", vid) || CallLocalFunction("KajurCourier_OwnsVeh", "d", vid))
            continue;

        new id = Vehicle_GetID(vid);

        // Case 1: Dynamic server/player vehicle
        if (id != -1) {
            // Skip already stored/impounded/insured/despawned/static display vehicles
            if (VehicleData[id][cInsideInsurance] || VehicleData[id][cImpounded] != -1 || VehicleData[id][cDespawn])
                continue;
            if (VehicleData[id][cGarage] || VehicleData[id][cGarageApart] || VehicleData[id][cGarageFlat])
                continue;
            if (VehicleData[id][cStatic])
                continue;

            // Player-owned vehicle
            if (VehicleData[id][cOwner] > 0) {
                // Mode BIASA: safe if locked OR anyone is inside
                if (gAK_Mode == AK_MODE_BIASA) {
                    if (VehicleData[id][cLocked] || GetDoorStatus(vid) || AK_HasAnyOccupant(vid))
                        continue;
                }
                // Mode PAKSA: driver check already done above; kick out passengers if any
                else {
                    foreach (new p : Player) {
                        if (IsPlayerConnected(p) && IsPlayerInVehicle(p, vid)) {
                            RemovePlayerFromVehicle(p);
                            ShowKajurToast(p, TOAST_WARNING, "ASURANSI PAKSA", "Kamu diturunkan karena tidak ada pengemudi!", 4000);
                        }
                    }
                }

                // OPSI A: Move to Insurance Center FREE (no 1h cooldown, no insurance slot cut!)
                new vehname[32];
                GetVehicleNameByVehicle(vid, vehname);

                VehicleData[id][cInsideInsurance] = 1;
                VehicleData[id][cInsuranceTime]   = 0;
                VehicleData[id][cLocked]          = 1;
                gAK_FreeSweep[id] = true;

                DisableVehicleSpeedCap(vid);
                Vehicle_Save(id);

                // Notify owner if online
                new ownerid = Vehicle_GetOwner(id);
                if (ownerid != INVALID_PLAYER_ID && IsPlayerConnected(ownerid)) {
                    SendClientMessageEx(ownerid, X11_LIGHTBLUE, "[ASURANSI] "WHITE"%s masuk Kantor Asuransi ("GREEN"GRATIS"WHITE", langsung "YELLOW"/claiminsurance"WHITE").", vehname);
                    ShowKajurToast(ownerid, TOAST_WARNING, "KENDARAAN DISAPU", sprintf("%s masuk Kantor Asuransi (GRATIS, /claiminsurance).", vehname), 5500);
                }

                CallLocalFunction("KajurVehStor_OnVehDestroy", "d", vid);
                DestroyVehicle(vid);
                VehicleData[id][cVehicle] = INVALID_VEHICLE_ID;
                sweptPlayer++;
            }
            // Non-player dynamic vehicle (faction, job, rental, biz, workshop)
            else {
                if (gAK_Mode == AK_MODE_BIASA) {
                    if (VehicleData[id][cLocked] || GetDoorStatus(vid) || AK_HasAnyOccupant(vid))
                        continue;
                } else {
                    foreach (new p : Player) {
                        if (IsPlayerConnected(p) && IsPlayerInVehicle(p, vid)) {
                            RemovePlayerFromVehicle(p);
                            ShowKajurToast(p, TOAST_WARNING, "ASURANSI PAKSA", "Kamu diturunkan karena kendaraan di-respawn!", 4000);
                        }
                    }
                }
                RespawnVehicle(vid);
                sweptOther++;
            }
        }
        // Case 2: Non-dynamic vehicle (admin /veh temp or static sidejob/map vehicle)
        else {
            if (gAK_Mode == AK_MODE_BIASA) {
                if (GetDoorStatus(vid) || AK_HasAnyOccupant(vid))
                    continue;
            } else {
                foreach (new p : Player) {
                    if (IsPlayerConnected(p) && IsPlayerInVehicle(p, vid)) {
                        RemovePlayerFromVehicle(p);
                        ShowKajurToast(p, TOAST_WARNING, "ASURANSI PAKSA", "Kamu diturunkan karena tidak ada pengemudi!", 4000);
                    }
                }
            }

            if (CoreVehicles[vid][vehTemporary]) {
                CoreVehicles[vid][vehTemporary] = false;
                CallLocalFunction("KajurVehStor_OnVehDestroy", "d", vid);
                DestroyVehicle(vid);
                sweptTemp++;
            } else {
                SetVehicleToRespawn(vid);
                sweptOther++;
            }
        }
    }

    // Update banner to sleek green summary card for 6 seconds
    gAK_Active = 2;
    TextDrawColor(gAK_TD[2], 0x22C55EFF);
    TextDrawColor(gAK_TD[3], 0x22C55EFF);
    TextDrawColor(gAK_TD[4], 0x22C55E44);
    TextDrawColor(gAK_TD[5], 0x4ADE80FF);
    TextDrawSetString(gAK_TD[5], "DONE");
    TextDrawSetString(gAK_TD[6], "CLEANUP SELESAI");
    TextDrawSetString(gAK_TD[7], sprintf("~y~%d ~w~Player - ~y~%d ~w~Temp - ~y~%d ~w~Job", sweptPlayer, sweptTemp, sweptOther));
    TextDrawColor(gAK_TD[9], 0x22C55EFF);
    TextDrawTextSize(gAK_TD[9], AK_BAR_MAX_W, 4.2);
    TextDrawColor(gAK_TD[10], 0x4ADE80FF);
    TextDrawSetString(gAK_TD[10], "DONE");
    AK_ShowForAll();
    AK_PlaySoundAll(5201);

    SendClientMessageToAllEx(X11_LIGHTBLUE, "[ASURANSI KELILING] "WHITE"Selesai! Disapu: "YELLOW"%d "WHITE"Player (Gratis), "YELLOW"%d "WHITE"Temp, "YELLOW"%d "WHITE"Faksi/Job.", sweptPlayer, sweptTemp, sweptOther);

    gAK_HideTimer = SetTimer("AK_HideSummary", 6000, false);
    return 1;
}

forward AK_OnTick();
public AK_OnTick()
{
    if (gAK_Active != 1) {
        if (gAK_Timer != -1) {
            KillTimer(gAK_Timer);
            gAK_Timer = -1;
        }
        return 0;
    }

    gAK_TimeLeft--;

    if (gAK_TimeLeft <= 0) {
        KillTimer(gAK_Timer);
        gAK_Timer = -1;
        AK_ExecuteSweep();
        return 1;
    }

    // Update countdown timer & progress bar smoothly
    new mins = gAK_TimeLeft / 60;
    new secs = gAK_TimeLeft % 60;
    new Float:ratio = float(gAK_TimeLeft) / float(gAK_TimeTotal);
    new Float:barW = AK_BAR_MAX_W * ratio;
    if (barW < 2.0) barW = 2.0;

    TextDrawSetString(gAK_TD[10], sprintf("%02d:%02d", mins, secs));
    TextDrawTextSize(gAK_TD[9], barW, 4.2);

    // Urgent pulse & countdown sounds in last 10 seconds
    if (gAK_TimeLeft <= 10) {
        TextDrawColor(gAK_TD[9], (gAK_TimeLeft <= 5) ? 0xEF4444FF : 0xF59E0BFF);
        TextDrawColor(gAK_TD[10], (gAK_TimeLeft <= 5) ? 0xFF4D6DFF : 0xFACC15FF);
        AK_PlaySoundAll((gAK_TimeLeft <= 3) ? 1057 : 1056);
    } else if (gAK_TimeLeft == 30 || gAK_TimeLeft == 15) {
        AK_PlaySoundAll(1056);
    }

    // Re-show bar & timer so color/width update renders cleanly on all clients
    TextDrawShowForAll(gAK_TD[9]);
    TextDrawShowForAll(gAK_TD[10]);
    return 1;
}

forward AK_HideSummary();
public AK_HideSummary()
{
    gAK_HideTimer = -1;
    gAK_Active = 0;
    gAK_Mode = AK_MODE_NONE;
    AK_HideForAll();
    return 1;
}

forward AK_AutoTrigger();
public AK_AutoTrigger()
{
    if (!gAK_AutoEnabled || gAK_Active != 0)
        return 0;

    // Only run auto cleanup if at least 1 player is online
    new online = 0;
    foreach (new i : Player) {
        if (IsPlayerConnected(i)) {
            online++;
            break;
        }
    }
    if (online > 0) {
        AK_Start(gAK_AutoMode, 60, "AUTO SCHEDULE");
    }
    return 1;
}

static AK_RestartAutoTimer()
{
    if (gAK_AutoTimer != -1) {
        KillTimer(gAK_AutoTimer);
        gAK_AutoTimer = -1;
    }
    if (gAK_AutoEnabled && gAK_AutoIntervalMin >= 5) {
        gAK_AutoTimer = SetTimer("AK_AutoTrigger", gAK_AutoIntervalMin * 60000, true);
    }
    return 1;
}

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    AK_CreateTextDraws();
    AK_RestartAutoTimer();
    print("[Green Line Module] Asuransi Keliling (Biasa & Paksa) loaded.");
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (gAK_Active != 0) {
        AK_ShowForPlayer(playerid);
    }
    return 1;
}

// ============================= COMMANDS =============================

CMD:asuransikeliling(playerid, params[])
{
    if (CheckAdmin(playerid, 4))
        return PermissionError(playerid);

    new modeStr[16], seconds;
    if (sscanf(params, "s[16]D(60)", modeStr, seconds))
        return SendSyntaxMessage(playerid, "/asuransikeliling [biasa/paksa] [detik (10-300, default 60)]");

    if (gAK_Active == 1)
        return SendErrorMessage(playerid, "Asuransi Keliling sedang berjalan! Gunakan /cancelak untuk membatalkan.");

    if (!strcmp(modeStr, "biasa", true)) {
        AK_Start(AK_MODE_BIASA, seconds, ReturnAdminName(playerid));
    } else if (!strcmp(modeStr, "paksa", true)) {
        AK_Start(AK_MODE_PAKSA, seconds, ReturnAdminName(playerid));
    } else {
        return SendSyntaxMessage(playerid, "/asuransikeliling [biasa/paksa] [detik]");
    }
    return 1;
}

CMD:ak(playerid, params[])
    return cmd_asuransikeliling(playerid, params);

CMD:cancelak(playerid, params[])
{
    if (CheckAdmin(playerid, 4))
        return PermissionError(playerid);

    if (gAK_Active != 1)
        return SendErrorMessage(playerid, "Tidak ada Asuransi Keliling yang sedang berjalan.");

    if (gAK_Timer != -1) {
        KillTimer(gAK_Timer);
        gAK_Timer = -1;
    }
    gAK_Active = 0;
    gAK_Mode = AK_MODE_NONE;
    AK_HideForAll();
    AK_PlaySoundAll(1055);

    SendClientMessageToAllEx(X11_YELLOW_2, "[ASURANSI KELILING] "WHITE"Dibatalkan oleh Admin "YELLOW"%s"WHITE".", ReturnAdminName(playerid));
    ShowKajurToastAll(TOAST_INFO, "ASURANSI DIBATALKAN", sprintf("Dibatalkan oleh %s.", ReturnAdminName(playerid)), 4000);
    return 1;
}

CMD:autoak(playerid, params[])
{
    if (CheckAdmin(playerid, 7))
        return PermissionError(playerid);

    new status[8], minutes, modeStr[16];
    if (sscanf(params, "s[8]D(60)S(biasa)[16]", status, minutes, modeStr)) {
        SendSyntaxMessage(playerid, "/autoak [on/off/status] [menit (min 5)] [biasa/paksa]");
        SendClientMessageEx(playerid, X11_LIGHTBLUE, "SERVER: "WHITE"Auto Asuransi Keliling: %s "WHITE"| Interval: %d menit | Mode: %s", gAK_AutoEnabled ? (GREEN"ON") : (RED"OFF"), gAK_AutoIntervalMin, (gAK_AutoMode == AK_MODE_PAKSA) ? ("PAKSA") : ("BIASA"));
        return 1;
    }

    if (!strcmp(status, "status", true)) {
        SendClientMessageEx(playerid, X11_LIGHTBLUE, "SERVER: "WHITE"Auto Asuransi Keliling: %s "WHITE"| Interval: %d menit | Mode: %s", gAK_AutoEnabled ? (GREEN"ON") : (RED"OFF"), gAK_AutoIntervalMin, (gAK_AutoMode == AK_MODE_PAKSA) ? ("PAKSA") : ("BIASA"));
        return 1;
    } else if (!strcmp(status, "off", true)) {
        gAK_AutoEnabled = false;
        AK_RestartAutoTimer();
        SendServerMessage(playerid, "Jadwal otomatis Asuransi Keliling telah "RED"DIMATIKAN"WHITE".");
    } else if (!strcmp(status, "on", true)) {
        if (minutes < 5 || minutes > 720)
            return SendErrorMessage(playerid, "Interval menit harus antara 5 sampai 720 menit.");

        gAK_AutoEnabled = true;
        gAK_AutoIntervalMin = minutes;
        gAK_AutoMode = (!strcmp(modeStr, "paksa", true)) ? AK_MODE_PAKSA : AK_MODE_BIASA;
        AK_RestartAutoTimer();

        SendClientMessageEx(playerid, X11_LIGHTBLUE, "SERVER: "WHITE"Jadwal otomatis Asuransi Keliling "GREEN"AKTIF"WHITE" setiap "YELLOW"%d menit "WHITE"(Mode: "CYAN"%s"WHITE").", gAK_AutoIntervalMin, (gAK_AutoMode == AK_MODE_PAKSA) ? ("PAKSA") : ("BIASA"));
    } else {
        return SendSyntaxMessage(playerid, "/autoak [on/off/status] [menit] [biasa/paksa]");
    }
    return 1;
}
