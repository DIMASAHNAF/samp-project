/*==============================================================================
    Green Line Roleplay - SampVoice (PC & Android), Radio Code & Auto-Restart
    Module: modules/kajur/voice_radio_system.pwn

    Features:
      - SampVoice v3.1 (Low-bandwidth 6000 bps Opus, PC & Android compatible)
      - Hybrid Voice + Ketik mode (chat commands stay 100% active; non-voice
        clients can still hear/read and type normally)
      - Local Proximity Voice (Key B) with Bisik (5m) / Normal (20m) / Teriak (45m)
      - Radio Voice (Key Z) + Radio Text (/wt, /pr) with Frequency Tiers:
          * 1-899 / 901-999 : Public Free (except Goodside locked freqs)
          * Goodside Locked : 911/912 SAPD, 992 SAFD, 1922 GOV, 123 News, 789 SAGS, 900 Dept
          * 1000-1999       : Badside / Family Radio (Free register + PIN for Gang Leader)
          * 2000-9999       : Custom Private Radio + PIN (Paid via /donate - 250 Gold)
      - 12-Hour Scheduled Auto-Restart Countdown & Safe Auto-Save (06:00 & 18:00 WIB)
==============================================================================*/

#if defined _GL_VOICE_RADIO_INC
    #endinput
#endif
#define _GL_VOICE_RADIO_INC

#define GLVOICE_BITRATE         6000
#define GLVOICE_KEY_LOCAL       0x42    // 'B'
#define GLVOICE_KEY_RADIO       0x5A    // 'Z'

#define MAX_CUSTOM_RADIOS       200
#define MAX_RADIO_STREAMS       64

#define GLDON_PRICE_CUSTOM_RADIO 250

enum E_GL_CUSTOM_RADIO {
    bool:crUsed,
    crFreq,
    crOwnerCid,
    crOwnerName[32],
    crFactionSqlId,
    crType[16],     // "FAMILY" or "CUSTOM"
    crPin[16],
    crLabel[32],
    crCreatedAt
};

enum E_GL_RADIO_STREAM {
    rsFreq,
    SV_GSTREAM:rsStream
};

static gCustomRadios[MAX_CUSTOM_RADIOS][E_GL_CUSTOM_RADIO];
static gRadioStreams[MAX_RADIO_STREAMS][E_GL_RADIO_STREAM];

// Per-player Voice & Radio state
static SV_DLSTREAM:gVoice_LocalStream[MAX_PLAYERS] = {SV_NULL, ...};
static bool:gVoice_Ready[MAX_PLAYERS] = {false, ...};
static gVoice_Mode[MAX_PLAYERS] = {1, ...}; // 0 = Bisik (5m), 1 = Normal (20m), 2 = Teriak (45m)
static bool:gVoice_SelfMuted[MAX_PLAYERS] = {false, ...};
static bool:gVoice_LocalSpeaking[MAX_PLAYERS] = {false, ...};
static bool:gVoice_RadioSpeaking[MAX_PLAYERS] = {false, ...};
static gRadio_ActiveFreq[MAX_PLAYERS] = {0, ...};
static gRadio_LastFreqMem[MAX_PLAYERS] = {0, ...};
static bool:gRadio_PowerOn[MAX_PLAYERS] = {false, ...};
static gRadio_Battery[MAX_PLAYERS] = {100, ...};
static bool:gRadio_StateLoaded[MAX_PLAYERS] = {false, ...};
static gRadio_DrainTick[MAX_PLAYERS] = {0, ...};
static gRadio_PromptFreq[MAX_PLAYERS] = {0, ...};
static gRadio_ActionMode[MAX_PLAYERS] = {0, ...}; // 1 = Family Setup, 2 = Buy Custom Radio (250G), 3 = Owner Edit Pin

static const Float:gVoice_Distances[3] = {5.0, 20.0, 45.0};
static const gVoice_ModeNames[3][16] = {"Bisik (5m)", "Normal (20m)", "Teriak (45m)"};

// ========================= RADIO POOL & AUTH HELPERS =========================

static GLRadio_FindByFreq(freq)
{
    for (new i = 0; i < MAX_CUSTOM_RADIOS; i++) {
        if (gCustomRadios[i][crUsed] && gCustomRadios[i][crFreq] == freq)
            return i;
    }
    return -1;
}

static GLRadio_FindFreeSlot()
{
    for (new i = 0; i < MAX_CUSTOM_RADIOS; i++) {
        if (!gCustomRadios[i][crUsed])
            return i;
    }
    return -1;
}

static GLRadio_FindByOwnerFaction(fsql)
{
    if (fsql <= 0) return -1;
    for (new i = 0; i < MAX_CUSTOM_RADIOS; i++) {
        if (gCustomRadios[i][crUsed] && !strcmp(gCustomRadios[i][crType], "FAMILY", true) && gCustomRadios[i][crFactionSqlId] == fsql)
            return i;
    }
    return -1;
}

static GLRadio_FindByOwnerChar(cid)
{
    if (cid <= 0) return -1;
    for (new i = 0; i < MAX_CUSTOM_RADIOS; i++) {
        if (gCustomRadios[i][crUsed] && !strcmp(gCustomRadios[i][crType], "CUSTOM", true) && gCustomRadios[i][crOwnerCid] == cid)
            return i;
    }
    return -1;
}

static GLRadio_GetOrCreateStream(freq)
{
    if (freq <= 0) return -1;
    for (new i = 0; i < MAX_RADIO_STREAMS; i++) {
        if (gRadioStreams[i][rsFreq] == freq && gRadioStreams[i][rsStream] != SV_NULL)
            return i;
    }
    for (new i = 0; i < MAX_RADIO_STREAMS; i++) {
        if (gRadioStreams[i][rsFreq] == 0) {
            new SV_GSTREAM:st = SvCreateGStream(0x39FF14FF, sprintf("Radio %d", freq));
            if (st != SV_NULL) {
                gRadioStreams[i][rsFreq] = freq;
                gRadioStreams[i][rsStream] = st;
                return i;
            }
            return -1;
        }
    }
    return -1;
}

static GLRadio_ReleaseStreamIfUnused(freq)
{
    if (freq <= 0) return 0;
    foreach (new p : Player) {
        if (IsPlayerConnected(p) && gRadio_ActiveFreq[p] == freq)
            return 0;
    }
    for (new i = 0; i < MAX_RADIO_STREAMS; i++) {
        if (gRadioStreams[i][rsFreq] == freq) {
            if (gRadioStreams[i][rsStream] != SV_NULL) {
                SvDetachAllListenersFromStream(gRadioStreams[i][rsStream]);
                SvDetachAllSpeakersFromStream(gRadioStreams[i][rsStream]);
                SvDeleteStream(gRadioStreams[i][rsStream]);
            }
            gRadioStreams[i][rsFreq] = 0;
            gRadioStreams[i][rsStream] = SV_NULL;
            return 1;
        }
    }
    return 0;
}

static GLRadio_GetStreamPtr(freq, &SV_GSTREAM:outPtr)
{
    outPtr = SV_NULL;
    if (freq <= 0) return 0;
    for (new i = 0; i < MAX_RADIO_STREAMS; i++) {
        if (gRadioStreams[i][rsFreq] == freq && gRadioStreams[i][rsStream] != SV_NULL) {
            outPtr = gRadioStreams[i][rsStream];
            return 1;
        }
    }
    return 0;
}

static GLRadio_LeaveStream(playerid)
{
    new oldFreq = gRadio_ActiveFreq[playerid];
    if (oldFreq > 0) {
        new SV_GSTREAM:st = SV_NULL;
        if (GLRadio_GetStreamPtr(oldFreq, st)) {
            if (gVoice_RadioSpeaking[playerid]) {
                SvDetachSpeakerFromStream(st, playerid);
                gVoice_RadioSpeaking[playerid] = false;
            }
            if (SvHasListenerInStream(st, playerid)) {
                SvDetachListenerFromStream(st, playerid);
            }
        }
        gRadio_ActiveFreq[playerid] = 0;
        GLRadio_ReleaseStreamIfUnused(oldFreq);
    }
    gVoice_RadioSpeaking[playerid] = false;
    return 1;
}

static bool:GLRadio_IsGoodsideLocked(freq, playerid, errBuf[], errLen)
{
    new ftype = GetFactionType(playerid);
    switch (freq) {
        case 911, 912: {
            if (ftype != FACTION_POLICE) {
                format(errBuf, errLen, "Frekuensi %d MHz terkunci khusus Kepolisian (SAPD).", freq);
                return false;
            }
            return true;
        }
        case 992: {
            if (ftype != FACTION_MEDIC) {
                format(errBuf, errLen, "Frekuensi 992 MHz terkunci khusus Medis (SAFD/SAMD).");
                return false;
            }
            return true;
        }
        case 1922: {
            if (ftype != FACTION_GOV) {
                format(errBuf, errLen, "Frekuensi 1922 MHz terkunci khusus Pemerintah (GOV).");
                return false;
            }
            return true;
        }
        case 123: {
            if (ftype != FACTION_NEWS) {
                format(errBuf, errLen, "Frekuensi 123 MHz terkunci khusus SANews.");
                return false;
            }
            return true;
        }
        case 789: {
            if (ftype != FACTION_SAGS) {
                format(errBuf, errLen, "Frekuensi 789 MHz terkunci khusus SAGS.");
                return false;
            }
            return true;
        }
        case 900: {
            if (ftype != FACTION_POLICE && ftype != FACTION_MEDIC && ftype != FACTION_GOV) {
                format(errBuf, errLen, "Frekuensi 900 MHz khusus gabungan Instansi (SAPD/SAFD/GOV).");
                return false;
            }
            return true;
        }
    }
    return true;
}

static GLRadio_CheckJoinAuth(playerid, freq, const pin[], errBuf[], errLen)
{
    // Return codes: 1 = Allowed, 0 = Denied (errBuf filled), 2 = Prompt PIN required
    if (freq < 1 || freq > 9999) {
        format(errBuf, errLen, "Frekuensi radio harus antara 1 - 9999 MHz (0 untuk nonaktifkan).");
        return 0;
    }

    // Goodside faction frequency check
    if (freq == 911 || freq == 912 || freq == 992 || freq == 1922 || freq == 123 || freq == 789 || freq == 900) {
        return GLRadio_IsGoodsideLocked(freq, playerid, errBuf, errLen) ? 1 : 0;
    }

    // Badside / Family tier (1000 - 1999)
    if (freq >= 1000 && freq <= 1999) {
        new idx = GLRadio_FindByFreq(freq);
        if (idx == -1) {
            format(errBuf, errLen, "Frekuensi %d MHz (Band Family 1000-1999) belum didaftarkan Family manapun.", freq);
            return 0;
        }
        if (gCustomRadios[idx][crFactionSqlId] > 0 && GetFactionSQLID(playerid) == gCustomRadios[idx][crFactionSqlId]) {
            return 1; // Own family enters seamlessly
        }
        if (isnull(gCustomRadios[idx][crPin])) {
            format(errBuf, errLen, "Frekuensi %d MHz terkunci khusus anggota %s.", freq, gCustomRadios[idx][crLabel]);
            return 0;
        }
        if (isnull(pin)) {
            return 2; // Need PIN prompt
        }
        if (!strcmp(pin, gCustomRadios[idx][crPin], false)) {
            return 1;
        }
        format(errBuf, errLen, "Kode PIN salah untuk frekuensi Family %d MHz!", freq);
        return 0;
    }

    // Custom Private Donate Radio tier (2000 - 9999)
    if (freq >= 2000) {
        new idx = GLRadio_FindByFreq(freq);
        if (idx == -1) {
            format(errBuf, errLen, "Frekuensi %d MHz khusus Custom Private Radio. Beli lewat /donate (250 Gold)!", freq);
            return 0;
        }
        if (gCustomRadios[idx][crOwnerCid] == PlayerData[playerid][pID]) {
            return 1; // Owner enters seamlessly
        }
        if (isnull(gCustomRadios[idx][crPin])) {
            return 1;
        }
        if (isnull(pin)) {
            return 2; // Need PIN prompt
        }
        if (!strcmp(pin, gCustomRadios[idx][crPin], false)) {
            return 1;
        }
        format(errBuf, errLen, "Kode PIN salah untuk Private Radio %d MHz!", freq);
        return 0;
    }

    // Public free tier (1-899 except 123/789, 901-999 except 911/912/992)
    return 1;
}

static GLRadio_SaveState(playerid)
{
    if (!IsPlayerConnected(playerid) || PlayerData[playerid][pID] <= 0)
        return 0;

    new q[192];
    mysql_format(g_iHandle, q, sizeof(q),
        "INSERT INTO `kajur_radio_state` (`char_id`, `battery`, `last_freq`) VALUES ('%d', '%d', '%d') ON DUPLICATE KEY UPDATE `battery` = '%d', `last_freq` = '%d'",
        PlayerData[playerid][pID], gRadio_Battery[playerid], gRadio_LastFreqMem[playerid],
        gRadio_Battery[playerid], gRadio_LastFreqMem[playerid]);
    mysql_tquery(g_iHandle, q);
    return 1;
}

static GLRadio_SetPower(playerid, bool:powerOn)
{
    if (!powerOn) {
        GLRadio_LeaveStream(playerid);
        gRadio_PowerOn[playerid] = false;
        gRadio_ActiveFreq[playerid] = 0;
        gRadio_DrainTick[playerid] = 0;
        return 1;
    }

    if (!Inventory_HasItem(playerid, "Portable Radio") && PlayerData[playerid][pFaction] == -1)
        return SendErrorMessage(playerid, "Kamu harus memiliki Portable Radio terlebih dahulu (beli di 24/7 atau Elektronik)!");

    if (gRadio_Battery[playerid] <= 0)
        return SendErrorMessage(playerid, "Baterai HT habis (0%%)! Beli Baterai HT di 24/7 / Elektronik lalu klik BAT+.");

    gRadio_PowerOn[playerid] = true;
    gRadio_DrainTick[playerid] = 0;

    if (gRadio_LastFreqMem[playerid] > 0) {
        new err[128];
        if (GLRadio_CheckJoinAuth(playerid, gRadio_LastFreqMem[playerid], "", err, sizeof(err)) == 1) {
            GLRadio_TuneIn(playerid, gRadio_LastFreqMem[playerid]);
        }
    }
    ShowKajurToast(playerid, TOAST_SUCCESS, "HT MENYALA", sprintf("Radio HT aktif (Baterai: %d%%).", gRadio_Battery[playerid]), 3000);
    return 1;
}

static GLRadio_TuneIn(playerid, freq)
{
    GLRadio_LeaveStream(playerid);

    PlayerData[playerid][pChannel] = freq;
    gRadio_ActiveFreq[playerid] = freq;

    if (freq == 0) {
        SendCustomMessage(playerid, "RADIO", "Radio portabel masuk mode Standby (0 MHz).");
        return 1;
    }

    gRadio_LastFreqMem[playerid] = freq;
    GLRadio_SaveState(playerid);

    if (SvGetVersion(playerid) != 0 && gRadio_PowerOn[playerid] && gRadio_Battery[playerid] > 0 && (Inventory_HasItem(playerid, "Portable Radio") || PlayerData[playerid][pFaction] != -1)) {
        new slot = GLRadio_GetOrCreateStream(freq);
        if (slot != -1) {
            SvAttachListenerToStream(gRadioStreams[slot][rsStream], playerid);
        }
    }

    new idx = GLRadio_FindByFreq(freq);
    new tag[40];
    if (idx != -1) format(tag, sizeof(tag), " (%s)", gCustomRadios[idx][crLabel]);
    else tag[0] = EOS;

    ShowKajurToast(playerid, TOAST_SUCCESS, "RADIO TERHUBUNG", sprintf("Frekuensi %d MHz%s. Tekan Z (Voice) atau /wt (Ketik).", freq, tag), 4000);
    SendCustomMessage(playerid, "RADIO", "Tersambung ke frekuensi {39FF14}%d MHz%s"WHITE". Voice: tahan [Z] | Ketik: /wt [pesan].", freq, tag);
    return 1;
}

static GLRadio_TryTune(playerid, freq, const pin[] = "")
{
    if (!Inventory_HasItem(playerid, "Portable Radio") && PlayerData[playerid][pFaction] == -1)
        return SendErrorMessage(playerid, "Kamu harus memiliki Portable Radio terlebih dahulu (beli di 24/7)!");

    if (freq == 0) {
        return GLRadio_TuneIn(playerid, 0);
    }

    if (!gRadio_PowerOn[playerid])
        return SendErrorMessage(playerid, "HT masih MATI! Buka /radio (/ht) dan klik kenop ON/OFF di sebelah antena terlebih dahulu.");

    if (gRadio_Battery[playerid] <= 0)
        return SendErrorMessage(playerid, "Baterai HT habis (0%%)! Beli Baterai HT di 24/7 atau Elektronik lalu pasang via /radio.");

    new err[144];
    new res = GLRadio_CheckJoinAuth(playerid, freq, pin, err, sizeof(err));
    if (res == 0) {
        return SendErrorMessage(playerid, "%s", err);
    }
    if (res == 2) {
        gRadio_PromptFreq[playerid] = freq;
        Dialog_Show(playerid, GLRadio_EnterPin, DIALOG_STYLE_INPUT,
            sprintf("Frekuensi %d MHz - Masukkan Kode", freq),
            WHITE"Frekuensi ini dilindungi Kode PIN.\nMasukkan kode akses radio (atau ketik /freq <nomor> <kode>):",
            "Masuk", "Batal");
        return 2;
    }
    return GLRadio_TuneIn(playerid, freq);
}

static GLVoice_ResetPlayer(playerid)
{
    GLRadio_LeaveStream(playerid);
    if (gVoice_LocalStream[playerid] != SV_NULL) {
        SvDetachAllListenersFromStream(gVoice_LocalStream[playerid]);
        SvDetachAllSpeakersFromStream(gVoice_LocalStream[playerid]);
        SvDeleteStream(gVoice_LocalStream[playerid]);
        gVoice_LocalStream[playerid] = SV_NULL;
    }
    gVoice_Ready[playerid] = false;
    gVoice_Mode[playerid] = 1;
    gVoice_SelfMuted[playerid] = false;
    gVoice_LocalSpeaking[playerid] = false;
    gVoice_RadioSpeaking[playerid] = false;
    gRadio_ActiveFreq[playerid] = 0;
    gRadio_LastFreqMem[playerid] = 0;
    gRadio_PowerOn[playerid] = false;
    gRadio_Battery[playerid] = 100;
    gRadio_StateLoaded[playerid] = false;
    gRadio_DrainTick[playerid] = 0;
    gRadio_PromptFreq[playerid] = 0;
    gRadio_ActionMode[playerid] = 0;
    return 1;
}

static GLVoice_InitPlayer(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid))
        return 0;

    GLRadio_LeaveStream(playerid);

    if (gVoice_LocalStream[playerid] == SV_NULL && SvGetVersion(playerid) != 0) {
        gVoice_LocalStream[playerid] = SvCreateDLStreamAtPlayer(gVoice_Distances[gVoice_Mode[playerid]], SV_INFINITY, playerid, 0x39FF14FF, "Proximity");
        if (SvHasMicro(playerid)) {
            SvAddKey(playerid, GLVOICE_KEY_LOCAL);
            SvAddKey(playerid, GLVOICE_KEY_RADIO);
        }
        gVoice_Ready[playerid] = true;
    }

    // Walkie-Talkie ALWAYS starts OFF on login/first use; player turns ON via top rotary knob!
    gRadio_PowerOn[playerid] = false;
    gRadio_ActiveFreq[playerid] = 0;

    if (!gRadio_StateLoaded[playerid] && PlayerData[playerid][pID] > 0) {
        new q[144];
        mysql_format(g_iHandle, q, sizeof(q),
            "SELECT `battery`, `last_freq` FROM `kajur_radio_state` WHERE `char_id` = '%d' LIMIT 1",
            PlayerData[playerid][pID]);
        mysql_tquery(g_iHandle, q, "GLRadio_OnStateLoaded", "dd", playerid, g_MysqlRaceCheck[playerid]);
    }
    return 1;
}

forward GLRadio_OnStateLoaded(playerid, raceCheck);
public GLRadio_OnStateLoaded(playerid, raceCheck)
{
    if (!IsPlayerConnected(playerid) || raceCheck != g_MysqlRaceCheck[playerid])
        return 0;

    gRadio_StateLoaded[playerid] = true;
    if (cache_num_rows() > 0) {
        new bat, lf;
        cache_get_value_int(0, "battery", bat);
        cache_get_value_int(0, "last_freq", lf);
        gRadio_Battery[playerid] = clamp(bat, 0, 100);
        gRadio_LastFreqMem[playerid] = lf;
        if (gRadio_Battery[playerid] <= 0 && gRadio_PowerOn[playerid]) {
            GLRadio_SetPower(playerid, false);
        }
    } else {
        gRadio_Battery[playerid] = 100;
        gRadio_LastFreqMem[playerid] = PlayerData[playerid][pChannel];
        GLRadio_SaveState(playerid);
    }
    return 1;
}

// ========================= PUBLIC EXPORTS FOR RRP, HT UI & DONATE =========================

forward GLRadio_OnItemRemoved(playerid);
public GLRadio_OnItemRemoved(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (!Inventory_HasItem(playerid, "Portable Radio") && PlayerData[playerid][pFaction] == -1) {
        GLRadio_SetPower(playerid, false);
        GLRadio_LeaveStream(playerid);
        CallLocalFunction("GLRadioHT_Close", "dd", playerid, 1);
    }
    return 1;
}

forward GLRadio_IsReceivingFreq(playerid, freq);
public GLRadio_IsReceivingFreq(playerid, freq)
{
    return (IsPlayerConnected(playerid) && freq > 0 && gRadio_PowerOn[playerid] && gRadio_Battery[playerid] > 0 && gRadio_ActiveFreq[playerid] == freq) ? 1 : 0;
}

forward GLRadio_GetPower(playerid);
public GLRadio_GetPower(playerid)
    return (IsPlayerConnected(playerid) && gRadio_PowerOn[playerid]) ? 1 : 0;

forward GLRadio_GetBattery(playerid);
public GLRadio_GetBattery(playerid)
    return IsPlayerConnected(playerid) ? gRadio_Battery[playerid] : 0;

forward GLRadio_GetActiveFreq(playerid);
public GLRadio_GetActiveFreq(playerid)
    return IsPlayerConnected(playerid) ? gRadio_ActiveFreq[playerid] : 0;

forward GLRadio_GetVoiceMode(playerid);
public GLRadio_GetVoiceMode(playerid)
    return IsPlayerConnected(playerid) ? gVoice_Mode[playerid] : 1;

forward GLRadio_IsReceivingActive(playerid);
public GLRadio_IsReceivingActive(playerid)
    return (IsPlayerConnected(playerid) && gRadio_PowerOn[playerid] && gRadio_Battery[playerid] > 0) ? 1 : 0;

forward GLRadio_CycleVoiceMode(playerid);
public GLRadio_CycleVoiceMode(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    gVoice_Mode[playerid] = (gVoice_Mode[playerid] + 1) % 3;
    if (gVoice_LocalStream[playerid] != SV_NULL) {
        SvUpdateDistanceForLStream(gVoice_LocalStream[playerid], gVoice_Distances[gVoice_Mode[playerid]]);
    }
    ShowKajurToast(playerid, TOAST_INFO, "JARAK VOICE", sprintf("Mode suara: %s.", gVoice_ModeNames[gVoice_Mode[playerid]]), 2500);
    return 1;
}

forward GLRadio_TogglePower(playerid);
public GLRadio_TogglePower(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid)) return 0;
    if (gRadio_PowerOn[playerid]) {
        GLRadio_SetPower(playerid, false);
        ShowKajurToast(playerid, TOAST_INFO, "HT DIMATIKAN", "Kenop power diputar ke OFF.", 2500);
        return 1;
    }
    return GLRadio_SetPower(playerid, true);
}

forward GLRadio_InstallBattery(playerid);
public GLRadio_InstallBattery(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid)) return 0;

    if (!Inventory_HasItem(playerid, "Baterai HT"))
        return SendErrorMessage(playerid, "Kamu tidak memiliki Baterai HT! Beli di Market 24/7, Gas Mart, atau Elektronik.");

    if (gRadio_Battery[playerid] >= 100)
        return SendErrorMessage(playerid, "Baterai HT saat ini masih penuh (100%%)!");

    Inventory_Remove(playerid, "Baterai HT", 1);
    gRadio_Battery[playerid] = 100;
    gRadio_DrainTick[playerid] = 0;
    GLRadio_SaveState(playerid);

    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "BATERAI DIGANTI!", "Baterai HT terisi penuh 100% (tahan hingga 10 jam aktif)!", 4500);
    SendCustomMessage(playerid, "RADIO", "Baterai HT baru dipasang: {39FF14}100%%"WHITE".");
    return 1;
}

forward GLRadio_TuneFromHT(playerid, freq);
public GLRadio_TuneFromHT(playerid, freq)
{
    return GLRadio_TryTune(playerid, freq, "");
}

forward GLRadio_OpenClassicMenu(playerid);
public GLRadio_OpenClassicMenu(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    new curStr[48];
    if (!gRadio_PowerOn[playerid]) format(curStr, sizeof(curStr), "OFF (Bat: %d%%)", gRadio_Battery[playerid]);
    else if (gRadio_ActiveFreq[playerid] > 0) format(curStr, sizeof(curStr), "%d MHz (%d%%)", gRadio_ActiveFreq[playerid], gRadio_Battery[playerid]);
    else format(curStr, sizeof(curStr), "Standby (%d%%)", gRadio_Battery[playerid]);

    static body[1024];
    format(body, sizeof(body),
        "Menu Radio & Walkie-Talkie\tStatus\n\
        {39FF14}1. Masuk Frekuensi Radio (/freq)\t{FFFFFF}%s\n\
        {FFFFFF}2. Daftar Frekuensi Resmi & Publik\t{94A3B8}Info Channel\n\
        {FFFFFF}3. Kelola Radio Family / Badside (1000-1999)\t{39FF14}Gratis Gang\n\
        {FFFFFF}4. Kelola Private Radio Custom (2000-9999)\t{FDE047}Donate / Owner\n\
        {FFFFFF}5. Pengaturan Voice Chat (/voice)\t{FFFFFF}%s\n\
        {EF4444}6. Matikan Power HT\t{94A3B8}OFF",
        curStr,
        gVoice_ModeNames[gVoice_Mode[playerid]]
    );
    Dialog_Show(playerid, GLRadio_MainMenu, DIALOG_STYLE_TABLIST_HEADERS, "Green Line - Radio Control", body, "Pilih", "Kembali HT");
    return 1;
}

forward GLRadio_OpenMenu(playerid);
public GLRadio_OpenMenu(playerid)
{
    return CallLocalFunction("GLRadioHT_Open", "d", playerid);
}

forward GLRadio_SetChannelCmd(playerid, const params[]);
public GLRadio_SetChannelCmd(playerid, const params[])
{
    if (isnull(params) || params[0] == '\1') {
        return GLRadio_OpenMenu(playerid);
    }
    new freq, pin[16];
    if (sscanf(params, "dS()[16]", freq, pin))
        return SendSyntaxMessage(playerid, "/freq [frekuensi 0-9999] [opt:kode_pin]");

    return GLRadio_TryTune(playerid, freq, pin);
}

forward GLRadio_OpenBuyCustom(playerid);
public GLRadio_OpenBuyCustom(playerid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid))
        return 0;

    if (GLRadio_FindByOwnerChar(PlayerData[playerid][pID]) != -1) {
        return SendErrorMessage(playerid, "Karaktermu sudah memiliki Private Radio Custom! Kelola di /radio menu.");
    }
    if (PlayerData[playerid][pGold] < GLDON_PRICE_CUSTOM_RADIO) {
        return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_CUSTOM_RADIO);
    }

    gRadio_ActionMode[playerid] = 2;
    Dialog_Show(playerid, GLRadio_SetupInput, DIALOG_STYLE_INPUT,
        "Beli Custom Private Radio (250 Gold)",
        WHITE"Masukkan pengaturan Private Radio barumu dengan format:\n{39FF14}Frekuensi KodePIN NamaChannel\n\n\
        {FFFFFF}Ketentuan:\n\
        - Frekuensi: angka bebas antara {39FF14}2000 - 9999\n\
        - Kode PIN : 4 - 12 huruf/angka (tanpa spasi)\n\
        - Nama     : opsional, tanpa spasi/pendek\n\n\
        {94A3B8}Contoh: {FFFFFF}2525 rahasia99 SquadElit",
        "Buat (250G)", "Batal");
    return 1;
}

forward GLRadio_CanSpeakOnFreq(playerid, freq);
public GLRadio_CanSpeakOnFreq(playerid, freq)
{
    new err[128];
    new auth = GLRadio_CheckJoinAuth(playerid, freq, "", err, sizeof(err));
    if (auth == 1) return 1;
    if (auth == 2 && gRadio_ActiveFreq[playerid] == freq) return 1; // Already unlocked via PIN in session
    return 0;
}

// ========================= MYSQL LOAD & CREATE =========================

forward GLRadio_OnLoaded();
public GLRadio_OnLoaded()
{
    new rows = cache_num_rows();
    for (new i = 0; i < rows && i < MAX_CUSTOM_RADIOS; i++) {
        gCustomRadios[i][crUsed] = true;
        cache_get_value_int(i, "freq", gCustomRadios[i][crFreq]);
        cache_get_value_int(i, "owner_char_id", gCustomRadios[i][crOwnerCid]);
        cache_get_value(i, "owner_name", gCustomRadios[i][crOwnerName], 32);
        cache_get_value_int(i, "faction_id", gCustomRadios[i][crFactionSqlId]);
        cache_get_value(i, "radio_type", gCustomRadios[i][crType], 16);
        cache_get_value(i, "pin_code", gCustomRadios[i][crPin], 16);
        cache_get_value(i, "label", gCustomRadios[i][crLabel], 32);
        cache_get_value_int(i, "created_at", gCustomRadios[i][crCreatedAt]);
    }
    printf("*** [GL:RP Database: Loaded] custom/family radios (%d count).", rows);
    return 1;
}

// ========================= SAMPVOICE CALLBACKS =========================

public SV_VOID:OnPlayerActivationKeyPress(SV_UINT:playerid, SV_UINT:keyid)
{
    if (!IsPlayerConnected(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return;

    if (PlayerData[playerid][pMuted] || gVoice_SelfMuted[playerid] || PlayerData[playerid][pInjured])
        return;

    if (keyid == GLVOICE_KEY_LOCAL && gVoice_LocalStream[playerid] != SV_NULL) {
        if (!gVoice_LocalSpeaking[playerid]) {
            SvAttachSpeakerToStream(gVoice_LocalStream[playerid], playerid);
            gVoice_LocalSpeaking[playerid] = true;
        }
    } else if (keyid == GLVOICE_KEY_RADIO && gRadio_PowerOn[playerid] && gRadio_Battery[playerid] > 0 && gRadio_ActiveFreq[playerid] > 0) {
        if (PlayerData[playerid][pCuffed] || PlayerData[playerid][pJailTime] > 0)
            return;
        if (!Inventory_HasItem(playerid, "Portable Radio") && PlayerData[playerid][pFaction] == -1)
            return;
        if (!GLRadio_CanSpeakOnFreq(playerid, gRadio_ActiveFreq[playerid]))
            return;

        new SV_GSTREAM:st = SV_NULL;
        if (GLRadio_GetStreamPtr(gRadio_ActiveFreq[playerid], st)) {
            if (!gVoice_RadioSpeaking[playerid]) {
                SvAttachSpeakerToStream(st, playerid);
                gVoice_RadioSpeaking[playerid] = true;
            }
        }
    }
}

public SV_VOID:OnPlayerActivationKeyRelease(SV_UINT:playerid, SV_UINT:keyid)
{
    if (!IsPlayerConnected(playerid))
        return;

    if (keyid == GLVOICE_KEY_LOCAL && gVoice_LocalStream[playerid] != SV_NULL && gVoice_LocalSpeaking[playerid]) {
        SvDetachSpeakerFromStream(gVoice_LocalStream[playerid], playerid);
        gVoice_LocalSpeaking[playerid] = false;
    } else if (keyid == GLVOICE_KEY_RADIO && gVoice_RadioSpeaking[playerid]) {
        new SV_GSTREAM:st = SV_NULL;
        if (GLRadio_GetStreamPtr(gRadio_ActiveFreq[playerid], st)) {
            SvDetachSpeakerFromStream(st, playerid);
        }
        gVoice_RadioSpeaking[playerid] = false;
    }
}

// ========================= DIALOGS =========================

Dialog:GLVoice_Menu(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    switch (listitem) {
        case 0, 1, 2: {
            gVoice_Mode[playerid] = listitem;
            if (gVoice_LocalStream[playerid] != SV_NULL) {
                SvUpdateDistanceForLStream(gVoice_LocalStream[playerid], gVoice_Distances[listitem]);
            }
            ShowKajurToast(playerid, TOAST_SUCCESS, "MODE SUARA", sprintf("Jarak suara diubah ke %s.", gVoice_ModeNames[listitem]), 3500);
            SendCustomMessage(playerid, "VOICE", "Jarak suara lokal disetel ke {39FF14}%s"WHITE".", gVoice_ModeNames[listitem]);
        }
        case 3: {
            gVoice_SelfMuted[playerid] = !gVoice_SelfMuted[playerid];
            SendCustomMessage(playerid, "VOICE", "Mikrofon pribadi sekarang %s"WHITE". Chat ketik tetap aktif.", gVoice_SelfMuted[playerid] ? RED"DIMATIKAN (MUTE)" : GREEN"AKTIF");
        }
        case 4: {
            GLRadio_OpenMenu(playerid);
        }
    }
    return 1;
}

Dialog:GLRadio_MainMenu(playerid, response, listitem, inputtext[])
{
    if (!response) return CallLocalFunction("GLRadioHT_Open", "d", playerid);
    switch (listitem) {
        case 0: {
            Dialog_Show(playerid, GLRadio_EnterFreq, DIALOG_STYLE_INPUT,
                "Masuk Frekuensi Radio",
                WHITE"Masukkan nomor frekuensi (contoh: {39FF14}100 {FFFFFF}atau {39FF14}2525 kodepin{FFFFFF}):\n\
                {94A3B8}1-899: Publik | 1000-1999: Family | 2000-9999: Private Donate",
                "Hubungkan", "Kembali");
        }
        case 1: {
            new info[768];
            format(info, sizeof(info),
                "{39FF14}ALOKASI FREKUENSI RADIO GREEN LINE\n\n\
                {FFFFFF}1 - 899 MHz   : {39FF14}Publik Gratis {FFFFFF}(kecuali 123 SANews, 789 SAGS)\n\
                {FFFFFF}911 / 912 MHz : {FFFFFF}SAPD Kepolisian (Khusus On-Duty/Faksi)\n\
                {FFFFFF}992 MHz       : {FFFFFF}SAFD / SAMD Medis\n\
                {FFFFFF}1922 / 900    : {FFFFFF}Government / Gabungan Instansi\n\
                {FFFFFF}1000 - 1999   : {39FF14}Badside / Family Radio {FFFFFF}(Gratis + Kode PIN via Menu)\n\
                {FFFFFF}2000 - 9999   : {FDE047}Custom Private Radio + PIN {FFFFFF}(250 Gold di /donate)\n\n\
                {94A3B8}Cara Pakai: Tekan Z (Voice) atau /wt [pesan] (Ketik).");
            Dialog_Show(playerid, GLRadio_FreqInfo, DIALOG_STYLE_MSGBOX, "Daftar Frekuensi Radio", info, "Kembali", "Tutup");
        }
        case 2: {
            if (PlayerData[playerid][pFaction] == -1 || GetFactionType(playerid) != FACTION_GANG)
                return SendErrorMessage(playerid, "Khusus anggota Family / Badside resmi (FACTION_GANG)!");
            if (PlayerData[playerid][pFactionRank] < FactionData[PlayerData[playerid][pFaction]][factionRanks] - 1)
                return SendErrorMessage(playerid, "Hanya Leader / Wakil Family yang dapat mengatur frekuensi & kode PIN Family.");

            gRadio_ActionMode[playerid] = 1;
            Dialog_Show(playerid, GLRadio_SetupInput, DIALOG_STYLE_INPUT,
                "Kelola Radio Family (Gratis)",
                WHITE"Atur frekuensi Family (1000 - 1999) + Kode PIN.\nFormat: {39FF14}Frekuensi KodePIN NamaFamily\n\n\
                {94A3B8}Contoh: {FFFFFF}1450 gangpin99 RedDragon",
                "Simpan", "Kembali");
        }
        case 3: {
            new owned = GLRadio_FindByOwnerChar(PlayerData[playerid][pID]);
            if (owned != -1) {
                gRadio_ActionMode[playerid] = 3;
                Dialog_Show(playerid, GLRadio_SetupInput, DIALOG_STYLE_INPUT,
                    sprintf("Edit Private Radio (%d MHz)", gCustomRadios[owned][crFreq]),
                    WHITE"Kamu sudah memiliki Private Radio di frekuensi tersebut.\nMasukkan Kode PIN & Nama baru dengan format:\n{39FF14}KodePINBaru NamaBaru\n\n\
                    {94A3B8}Contoh: {FFFFFF}pinbaru88 VIPCrew",
                    "Perbarui", "Kembali");
            } else {
                GLRadio_OpenBuyCustom(playerid);
            }
        }
        case 4: {
            cmd_voice(playerid, "");
        }
        case 5: {
            GLRadio_SetPower(playerid, false);
            SendCustomMessage(playerid, "RADIO", "Power HT dimatikan (OFF).");
        }
    }
    return 1;
}

Dialog:GLRadio_FreqInfo(playerid, response, listitem, inputtext[])
{
    if (response) return GLRadio_OpenClassicMenu(playerid);
    return 1;
}

Dialog:GLRadio_EnterFreq(playerid, response, listitem, inputtext[])
{
    if (!response) return GLRadio_OpenClassicMenu(playerid);
    new freq, pin[16];
    if (sscanf(inputtext, "dS()[16]", freq, pin))
        return SendErrorMessage(playerid, "Format salah! Masukkan nomor frekuensi (contoh: 100 atau 2525 rahasia99).");

    return GLRadio_TryTune(playerid, freq, pin);
}

Dialog:GLRadio_EnterPin(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    new freq = gRadio_PromptFreq[playerid];
    gRadio_PromptFreq[playerid] = 0;

    if (freq <= 0 || isnull(inputtext))
        return SendErrorMessage(playerid, "Kode PIN tidak valid.");

    return GLRadio_TryTune(playerid, freq, inputtext);
}

Dialog:GLRadio_SetupInput(playerid, response, listitem, inputtext[])
{
    if (!response) {
        gRadio_ActionMode[playerid] = 0;
        return 1;
    }

    new mode = gRadio_ActionMode[playerid];
    gRadio_ActionMode[playerid] = 0;

    if (mode == 3) {
        new owned = GLRadio_FindByOwnerChar(PlayerData[playerid][pID]);
        if (owned == -1) return SendErrorMessage(playerid, "Private Radio tidak ditemukan.");

        new newPin[16], newLabel[32];
        if (sscanf(inputtext, "s[16]S(Private Radio)[32]", newPin, newLabel))
            return SendErrorMessage(playerid, "Format: KodePINBaru NamaBaru");

        if (strlen(newPin) < 4 || strlen(newPin) > 12)
            return SendErrorMessage(playerid, "Kode PIN harus 4 - 12 karakter.");

        format(gCustomRadios[owned][crPin], 16, "%s", newPin);
        format(gCustomRadios[owned][crLabel], 32, "%s", newLabel);

        new q[512];
        mysql_format(g_iHandle, q, sizeof(q),
            "UPDATE `kajur_custom_radios` SET `pin_code` = '%e', `label` = '%e' WHERE `freq` = '%d'",
            newPin, newLabel, gCustomRadios[owned][crFreq]);
        mysql_tquery(g_iHandle, q);

        // Kick other active listeners on the changed PIN frequency so they must re-authenticate
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && p != playerid && gRadio_ActiveFreq[p] == gCustomRadios[owned][crFreq] && AccountData[p][pAdmin] < 5) {
                GLRadio_TuneIn(p, 0);
                ShowKajurToast(p, TOAST_WARNING, "PIN RADIO DIUBAH", "Pemilik mengubah PIN frekuensi ini. Silakan masukkan PIN baru!", 4000);
            }
        }

        SendCustomMessage(playerid, "RADIO", "Private Radio %d MHz diperbarui | PIN: {39FF14}%s"WHITE" | Label: %s.", gCustomRadios[owned][crFreq], newPin, newLabel);
        return 1;
    }

    new freq, pin[16], label[32];
    if (sscanf(inputtext, "ds[16]S(Private Radio)[32]", freq, pin, label))
        return SendErrorMessage(playerid, "Format salah! Gunakan: Frekuensi KodePIN NamaChannel");

    if (strlen(pin) < 4 || strlen(pin) > 12)
        return SendErrorMessage(playerid, "Panjang Kode PIN harus antara 4 - 12 karakter!");

    if (mode == 1) {
        // Family radio (1000 - 1999 except 1922 GOV, free for Gang leader)
        if (PlayerData[playerid][pFaction] == -1 || GetFactionType(playerid) != FACTION_GANG)
            return SendErrorMessage(playerid, "Khusus Family resmi (Badside).");
        if (PlayerData[playerid][pFactionRank] < FactionData[PlayerData[playerid][pFaction]][factionRanks] - 1)
            return SendErrorMessage(playerid, "Hanya Leader / Wakil Family yang dapat mengatur frekuensi & kode PIN Family.");

        if (freq < 1000 || freq > 1999 || freq == 1922)
            return SendErrorMessage(playerid, "Frekuensi Family harus antara 1000 - 1999 MHz (selain 1922 GOV)!");

        new fsql = GetFactionSQLID(playerid);
        new taken = GLRadio_FindByFreq(freq);
        if (taken != -1 && gCustomRadios[taken][crFactionSqlId] != fsql)
            return SendErrorMessage(playerid, "Frekuensi %d MHz sudah dipakai Family lain!", freq);

        new existingFam = GLRadio_FindByOwnerFaction(fsql);
        new q[512];
        if (existingFam != -1 && existingFam != taken) {
            mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_custom_radios` WHERE `freq` = '%d'", gCustomRadios[existingFam][crFreq]);
            mysql_tquery(g_iHandle, q);
            gCustomRadios[existingFam][crUsed] = false;
        }

        new slot = (taken != -1) ? taken : GLRadio_FindFreeSlot();
        if (slot == -1)
            return SendErrorMessage(playerid, "Kapasitas slot custom radio server penuh.");

        gCustomRadios[slot][crUsed] = true;
        gCustomRadios[slot][crFreq] = freq;
        gCustomRadios[slot][crOwnerCid] = PlayerData[playerid][pID];
        format(gCustomRadios[slot][crOwnerName], 32, "%s", NormalName(playerid));
        gCustomRadios[slot][crFactionSqlId] = fsql;
        format(gCustomRadios[slot][crType], 16, "FAMILY");
        format(gCustomRadios[slot][crPin], 16, "%s", pin);
        format(gCustomRadios[slot][crLabel], 32, "%s", label);
        gCustomRadios[slot][crCreatedAt] = gettime();

        mysql_format(g_iHandle, q, sizeof(q),
            "REPLACE INTO `kajur_custom_radios` (`freq`, `owner_char_id`, `owner_name`, `faction_id`, `radio_type`, `pin_code`, `label`, `created_at`) VALUES ('%d', '%d', '%e', '%d', 'FAMILY', '%e', '%e', '%d')",
            freq, PlayerData[playerid][pID], NormalName(playerid), fsql, pin, label, gettime());
        mysql_tquery(g_iHandle, q);

        GLRadio_TuneIn(playerid, freq);
        SendCustomMessage(playerid, "RADIO", "Radio Family %d MHz berhasil disetel (PIN Sekutu: {39FF14}%s"WHITE").", freq, pin);
    } else if (mode == 2) {
        // Custom Private Radio (2000 - 9999, 250 Gold)
        if (GLRadio_FindByOwnerChar(PlayerData[playerid][pID]) != -1)
            return SendErrorMessage(playerid, "Kamu sudah memiliki Private Radio! Gunakan menu Edit untuk mengganti PIN/Nama.");
        if (freq < 2000 || freq > 9999)
            return SendErrorMessage(playerid, "Frekuensi Private Radio harus antara 2000 - 9999 MHz!");

        if (GLRadio_FindByFreq(freq) != -1)
            return SendErrorMessage(playerid, "Frekuensi %d MHz sudah dipakai pemain lain! Pilih angka lain.", freq);

        if (PlayerData[playerid][pGold] < GLDON_PRICE_CUSTOM_RADIO)
            return SendErrorMessage(playerid, "Gold kamu tidak mencukupi (butuh %d Gold)!", GLDON_PRICE_CUSTOM_RADIO);

        new slot = GLRadio_FindFreeSlot();
        if (slot == -1)
            return SendErrorMessage(playerid, "Kapasitas slot custom radio server penuh.");

        PlayerData[playerid][pGold] -= GLDON_PRICE_CUSTOM_RADIO;

        gCustomRadios[slot][crUsed] = true;
        gCustomRadios[slot][crFreq] = freq;
        gCustomRadios[slot][crOwnerCid] = PlayerData[playerid][pID];
        format(gCustomRadios[slot][crOwnerName], 32, "%s", NormalName(playerid));
        gCustomRadios[slot][crFactionSqlId] = -1;
        format(gCustomRadios[slot][crType], 16, "CUSTOM");
        format(gCustomRadios[slot][crPin], 16, "%s", pin);
        format(gCustomRadios[slot][crLabel], 32, "%s", label);
        gCustomRadios[slot][crCreatedAt] = gettime();

        new q[512];
        mysql_format(g_iHandle, q, sizeof(q),
            "INSERT INTO `kajur_custom_radios` (`freq`, `owner_char_id`, `owner_name`, `faction_id`, `radio_type`, `pin_code`, `label`, `created_at`) VALUES ('%d', '%d', '%e', -1, 'CUSTOM', '%e', '%e', '%d')",
            freq, PlayerData[playerid][pID], NormalName(playerid), pin, label, gettime());
        mysql_tquery(g_iHandle, q);

        SQL_SaveCharacter(playerid);
        CallLocalFunction("GLDonate_Log", "dsiss", playerid, "BUY_CUSTOM_RADIO", -GLDON_PRICE_CUSTOM_RADIO, sprintf("Freq %d MHz (%s)", freq, label), "Self");

        GLRadio_TuneIn(playerid, freq);
        ShowKajurToast(playerid, TOAST_SUCCESS, "RADIO CUSTOM AKTIF!", sprintf("Freq %d MHz | PIN: %s (-%d Gold)", freq, pin, GLDON_PRICE_CUSTOM_RADIO), 5500);
        SendCustomMessage(playerid, "DONATE", "Private Radio {39FF14}%d MHz "WHITE"(PIN: {FDE047}%s"WHITE") aktif (-%d Gold)! Bagikan PIN ke rekanmu untuk /freq %d %s.", freq, pin, GLDON_PRICE_CUSTOM_RADIO, freq, pin);
    }
    return 1;
}

// ========================= COMMANDS =========================

CMD:voice(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    new ver = SvGetVersion(playerid);
    new hasMic = (ver != 0 && SvHasMicro(playerid));

    new body[512];
    format(body, sizeof(body),
        "Pengaturan Voice Chat (PC & Android)\tStatus\n\
        {39FF14}Set Mode: Bisik (5 Meter)\t%s\n\
        {39FF14}Set Mode: Normal (20 Meter)\t%s\n\
        {39FF14}Set Mode: Teriak (45 Meter)\t%s\n\
        {FFFFFF}Toggle Mute Mikrofon Pribadi\t%s\n\
        {FFFFFF}Buka Menu Radio & Frekuensi\t%s\n\
        {94A3B8}Status Client Voice\t%s\n\
        {94A3B8}Kontrol Tombol / Mode\tB=Bicara, Z=Radio (Ketik Tetap Aktif)",
        (gVoice_Mode[playerid] == 0) ? "{39FF14}[AKTIF]" : "",
        (gVoice_Mode[playerid] == 1) ? "{39FF14}[AKTIF]" : "",
        (gVoice_Mode[playerid] == 2) ? "{39FF14}[AKTIF]" : "",
        gVoice_SelfMuted[playerid] ? "{EF4444}MUTED" : "{39FF14}ON",
        (gRadio_ActiveFreq[playerid] > 0) ? sprintf("%d MHz", gRadio_ActiveFreq[playerid]) : "Off",
        (ver != 0) ? (hasMic ? "{39FF14}Voice+Mic OK" : "{FDE047}Dengar Saja") : "{94A3B8}Mode Ketik"
    );
    Dialog_Show(playerid, GLVoice_Menu, DIALOG_STYLE_TABLIST_HEADERS, "Green Line - Pengaturan Voice Chat", body, "Pilih", "Tutup");
    return 1;
}

CMD:vmode(playerid, params[])
    return cmd_voice(playerid, params);

CMD:vmute(playerid, params[])
{
    if (CheckAdmin(playerid, 2))
        return PermissionError(playerid);

    new userid;
    if (sscanf(params, "u", userid))
        return SendSyntaxMessage(playerid, "/vmute [playerid/nama]");

    if (userid == INVALID_PLAYER_ID || !IsPlayerConnected(userid))
        return SendErrorMessage(playerid, "Pemain tidak ditemukan.");

    if (SvMutePlayerStatus(userid)) {
        SvMutePlayerDisable(userid);
        SendCustomMessage(playerid, "VOICE", "Voice mute untuk %s dicabut.", ReturnName(userid, 0));
        SendCustomMessage(userid, "VOICE", "Voice mute kamu dicabut oleh Admin %s.", ReturnAdminName(playerid));
    } else {
        SvMutePlayerEnable(userid);
        SendCustomMessage(playerid, "VOICE", "%s telah di-voice mute.", ReturnName(userid, 0));
        SendCustomMessage(userid, "VOICE", "Voice chat kamu dibisukan oleh Admin %s.", ReturnAdminName(playerid));
    }
    return 1;
}

CMD:freq(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    return GLRadio_SetChannelCmd(playerid, params);
}

CMD:setfreq(playerid, params[])
    return cmd_freq(playerid, params);

CMD:wt(playerid, params[])
{
    if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
        return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

    if (isnull(params))
        return SendSyntaxMessage(playerid, "/wt [pesan walkie-talkie]");

    if (!Inventory_HasItem(playerid, "Portable Radio") && PlayerData[playerid][pFaction] == -1)
        return SendErrorMessage(playerid, "Kamu harus memiliki Portable Radio!");

    if (!gRadio_PowerOn[playerid])
        return SendErrorMessage(playerid, "HT masih MATI! Ketik /radio (/ht) dan klik kenop ON/OFF di sebelah antena.");

    if (gRadio_Battery[playerid] <= 0)
        return SendErrorMessage(playerid, "Baterai HT habis (0%%)! Beli Baterai HT di 24/7 atau Elektronik.");

    new freq = gRadio_ActiveFreq[playerid];
    if (freq <= 0)
        return SendErrorMessage(playerid, "HT berada dalam mode Standby! Pilih frekuensi dulu di /radio atau /freq [nomor].");

    if (PlayerData[playerid][pJailTime] > 0 || PlayerData[playerid][pMuted])
        return SendErrorMessage(playerid, "Kamu tidak bisa menggunakan radio saat ini.");

    if (!GLRadio_CanSpeakOnFreq(playerid, freq))
        return SendErrorMessage(playerid, "Akses ke frekuensi %d MHz ditolak! Masukkan kode via /freq.", freq);

    foreach (new i : Player) {
        if (!IsPlayerConnected(i) || !SQL_IsCharacterLogged(i)) continue;
        if (gRadio_PowerOn[i] && gRadio_Battery[i] > 0 && gRadio_ActiveFreq[i] == freq && (Inventory_HasItem(i, "Portable Radio") || PlayerData[i][pFaction] != -1)) {
            SendClientMessageEx(i, 0x39FF14FF, "[WT:%d MHz] {FFFFFF}%s: %s", freq, ReturnName(playerid, 0), params);
        } else if (AccountData[i][pAdmin] >= 5 && !PlayerData[i][pDisableWT]) {
            SendClientMessageEx(i, X11_GREEN_YELLOW, "PlyrRadio: [WT:%d] %s: %s", freq, ReturnName(playerid, 0), params);
        }
    }
    return 1;
}

CMD:delradio(playerid, params[])
{
    if (CheckAdmin(playerid, 7))
        return PermissionError(playerid);

    new freq;
    if (sscanf(params, "d", freq))
        return SendSyntaxMessage(playerid, "/delradio [frekuensi]");

    new idx = GLRadio_FindByFreq(freq);
    if (idx == -1)
        return SendErrorMessage(playerid, "Frekuensi %d MHz tidak terdaftar di database.", freq);

    gCustomRadios[idx][crUsed] = false;
    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "DELETE FROM `kajur_custom_radios` WHERE `freq` = '%d'", freq);
    mysql_tquery(g_iHandle, q);

    foreach (new p : Player) {
        if (IsPlayerConnected(p) && gRadio_ActiveFreq[p] == freq) {
            GLRadio_TuneIn(p, 0);
            SendErrorMessage(p, "Frekuensi %d MHz telah ditutup oleh Admin.", freq);
        }
    }
    SendCustomMessage(playerid, "RADIO", "Frekuensi %d MHz berhasil dihapus.", freq);
    return 1;
}

// ========================= DURABLE HT BATTERY DRAIN (10 HOURS = 1%/6 MIN) =========================

task GLRadio_BatteryTick[60000]()
{
    foreach (new p : Player) {
        if (!IsPlayerConnected(p) || !SQL_IsCharacterLogged(p) || !IsPlayerSpawned(p))
            continue;
        if (!gRadio_PowerOn[p] || gRadio_Battery[p] <= 0)
            continue;

        gRadio_DrainTick[p]++;
        if (gRadio_DrainTick[p] < 6) // 6 minutes per 1% => 600 mins (10 hours active!)
            continue;

        gRadio_DrainTick[p] = 0;
        gRadio_Battery[p]--;
        if (gRadio_Battery[p] < 0) gRadio_Battery[p] = 0;
        GLRadio_SaveState(p);

        if (gRadio_Battery[p] == 15 || gRadio_Battery[p] == 5) {
            PlayerPlaySound(p, 1085, 0.0, 0.0, 0.0);
            ShowKajurToast(p, TOAST_WARNING, "BATERAI HT LEMAH", sprintf("Sisa baterai HT tinggal %d%%. Siapkan Baterai HT di 24/7.", gRadio_Battery[p]), 4500);
        } else if (gRadio_Battery[p] <= 0) {
            GLRadio_SetPower(p, false);
            PlayerPlaySound(p, 1085, 0.0, 0.0, 0.0);
            ShowKajurToast(p, TOAST_ERROR, "BATERAI HT HABIS!", "HT mati (0%)! Beli Baterai HT di 24/7/Elektronik lalu klik BAT+.", 5500);
            SendCustomMessage(p, "RADIO", "Baterai HT habis (0%%). Beli {FDE047}Baterai HT"WHITE" di Market 24/7 / Elektronik!");
        }
        CallLocalFunction("GLRadioHT_Refresh", "d", p);
    }
    return 1;
}

// ========================= 12-HOUR AUTO-RESTART COUNTDOWN =========================

task GL_AutoRestartCheck[60000]()
{
    static lastWarnKey = -1;
    new wib = gettime() + (7 * 3600);
    new dayNum = wib / 86400;
    new hm = (wib % 86400) / 60; // minutes from 00:00 WIB

    new key = dayNum * 2000 + hm;
    if (key == lastWarnKey) return 1;

    if (hm == 350 || hm == 1070) { // 05:50 or 17:50 WIB
        lastWarnKey = key;
        SendClientMessageToAllEx(0x39FF14FF, "[SERVER RESTART] {FFFFFF}Pintu kota akan ditutup dalam {FDE047}10 MENIT {FFFFFF}(Restart Otomatis 06:00 / 18:00 WIB).");
    } else if (hm == 355 || hm == 1075) { // 05:55 or 17:55 WIB
        lastWarnKey = key;
        SendClientMessageToAllEx(0x39FF14FF, "[SERVER RESTART] {FFFFFF}Pintu kota akan ditutup dalam {FDE047}5 MENIT {FFFFFF}untuk penyegaran cache. Harap amankan posisi!");
    } else if (hm == 359 || hm == 1079) { // 05:59 or 17:59 WIB
        lastWarnKey = key;
        SaveAll();
        SendClientMessageToAllEx(0xEF4444FF, "[SERVER RESTART] {FFFFFF}Server restart dalam {EF4444}1 MENIT{FFFFFF}! Semua data karakter & properti telah disimpan otomatis.");
        foreach (new p : Player) {
            if (IsPlayerConnected(p) && SQL_IsCharacterLogged(p)) {
                ShowKajurToast(p, TOAST_ERROR, "RESTART 1 MENIT", "Server restart otomatis dalam 1 menit. Data kamu sudah tersimpan!", 6000);
            }
        }
    }
    return 1;
}

// ========================= Y_HOOKS LIFECYCLE =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    SvInit(GLVOICE_BITRATE);

    for (new i = 0; i < MAX_RADIO_STREAMS; i++) {
        gRadioStreams[i][rsFreq] = 0;
        gRadioStreams[i][rsStream] = SV_NULL;
    }

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_custom_radios` (\
            `freq` INT NOT NULL PRIMARY KEY,\
            `owner_char_id` INT NOT NULL DEFAULT 0,\
            `owner_name` VARCHAR(32) NOT NULL DEFAULT '',\
            `faction_id` INT NOT NULL DEFAULT -1,\
            `radio_type` VARCHAR(16) NOT NULL DEFAULT 'CUSTOM',\
            `pin_code` VARCHAR(16) NOT NULL DEFAULT '',\
            `label` VARCHAR(32) NOT NULL DEFAULT 'Private Radio',\
            `created_at` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    mysql_tquery(g_iHandle,
        "CREATE TABLE IF NOT EXISTS `kajur_radio_state` (\
            `char_id` INT NOT NULL PRIMARY KEY,\
            `battery` TINYINT NOT NULL DEFAULT 100,\
            `last_freq` INT NOT NULL DEFAULT 0\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;");

    mysql_tquery(g_iHandle, "SELECT * FROM `kajur_custom_radios`", "GLRadio_OnLoaded", "");
    printf("[Green Line Module] Voice & Radio System loaded (SampVoice v3.1 PC+Android, HT Power/Battery, 12h Countdown).");
    return 1;
}

hook OnGameModeExit()
{
    for (new i = 0; i < MAX_RADIO_STREAMS; i++) {
        if (gRadioStreams[i][rsStream] != SV_NULL) {
            SvDeleteStream(gRadioStreams[i][rsStream]);
            gRadioStreams[i][rsStream] = SV_NULL;
            gRadioStreams[i][rsFreq] = 0;
        }
    }
    foreach (new p : Player) {
        if (gVoice_LocalStream[p] != SV_NULL) {
            SvDeleteStream(gVoice_LocalStream[p]);
            gVoice_LocalStream[p] = SV_NULL;
        }
    }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    GLVoice_ResetPlayer(playerid);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    GLVoice_InitPlayer(playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    GLVoice_ResetPlayer(playerid);
    return 1;
}
