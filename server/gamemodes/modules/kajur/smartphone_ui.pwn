/*==============================================================================
    Kajur Roleplay - Modern Rounded iPhone Smartphone UI (Kajur OS v2.0)
    (Bezel, Dynamic Island, Status Bar & Vector App Grid adapted from
     HAPPY V2 ACNL ATRP_Phone -> Upgraded to Full In-Phone App OS!)
    Developer: hotwill
    Module: modules/kajur/smartphone_ui.pwn

    Features:
      - Authentic Rounded iPhone Frame (LD_BEAT:chit corners + Cobalt-Titanium
        rim + Deep Midnight-Navy OLED glass + Dynamic Island + Live Status Bar)
      - Realistic 3D Smartphone Prop (Model 18867) in hand + Holding/Browsing
        animation on-foot (and Ear-Call posture during active phone calls)
      - Seamless Home Screen <-> In-Phone TextDraw App Router (smartphone_apps.pwn):
          Row 1: BANK (m-Banking TD) | GPS (Public Nav)    | IKLAN (Live Ads TD)
          Row 2: DAILY (Misi Harian) | MOBIL (/myveh)      | DOC (KTP & Tablet)
          Row 3: 911 (Polisi/Medis)  | TWITTER (X Feed TD) | MENU (Settings TD)
          Dock:  CALL (Dialer/Call)  | WHATSAPP (Chat TD)  | KONTAK (Contacts TD)
      - Bottom iOS Home Indicator Swipe Bar: returns to Home from inside any app,
        or closes the iPhone when already on the Home Screen
      - Zero Idle PlayerTextDraws (all destroyed immediately on close)
      - Commands: /hp, /smartphone, /phone, /wa, /twitter, /twit
==============================================================================*/

#if defined _KAJUR_SMARTPHONE_UI_INCLUDED
    #endinput
#endif
#define _KAJUR_SMARTPHONE_UI_INCLUDED

#define KPHONE_APPS             12
#define KPHONE_MAX_DECOR        92

// Temporary hand prop slot (matches WEAPON_SLOT / JOB_SLOT = 9; never collides with Backpack slot 8 or Toys 0..3!)
#define KPHONE_ATTACH_SLOT      9
#define KPHONE_PROP_MODEL       18867

// In-Phone Screen States
#define KPHONE_SCR_HOME         0
#define KPHONE_SCR_BANK         1
#define KPHONE_SCR_ADS          2
#define KPHONE_SCR_MENU         3
#define KPHONE_SCR_WA_LIST      4
#define KPHONE_SCR_WA_CHAT      5
#define KPHONE_SCR_TWITTER      6
#define KPHONE_SCR_CALL         7
#define KPHONE_SCR_CONTACTS     8

// Shared states accessed by companion module smartphone_apps.pwn
new bool:gKPhone_Open[MAX_PLAYERS] = {false, ...};
new gKPhone_Screen[MAX_PLAYERS] = {KPHONE_SCR_HOME, ...};
new gKPhone_OpenTick[MAX_PLAYERS] = {0, ...};
new bool:gKPhone_Silent[MAX_PLAYERS] = {false, ...};
new bool:gKPhone_IsCaller[MAX_PLAYERS] = {false, ...};
new gKPhone_CallStartSec[MAX_PLAYERS] = {0, ...};

static bool:gKPhone_HasProp[MAX_PLAYERS] = {false, ...};
static bool:gKPhone_HasAnim[MAX_PLAYERS] = {false, ...};
static gKPhone_LastEmoteTick[MAX_PLAYERS] = {0, ...};
static gKPhone_SOSTick[MAX_PLAYERS] = {0, ...};

// Global static bezel, screen, status icons, app icons & micro-labels (0 idle PTDs!)
static Text:gKPhone_Decor[KPHONE_MAX_DECOR];
static gKPhone_DecorCount = 0;

static Text:gKPhone_AppBtn[KPHONE_APPS];
static Text:gKPhone_HomeHitbox;
static bool:gKPhone_GlobalCreated = false;

// Lazy Per-Player TextDraws (ONLY 3 PTDs on Home, destroyed on close!)
static PlayerText:gKPhone_MiniTime[MAX_PLAYERS];
static PlayerText:gKPhone_BigClock[MAX_PLAYERS];
static PlayerText:gKPhone_SubInfo[MAX_PLAYERS];

// ========================= HAND PROP & ANIMATION ENGINE =========================

KPhone_SyncHandProp(playerid, bool:forCall = false)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pHospital] != -1) {
        if (gKPhone_HasProp[playerid]) {
            RemovePlayerAttachedObject(playerid, KPHONE_ATTACH_SLOT);
            gKPhone_HasProp[playerid] = false;
        }
        gKPhone_HasAnim[playerid] = false;
        return 0;
    }

    if (forCall || PlayerData[playerid][pCallLine] != INVALID_PLAYER_ID) {
        // Active/ringing call: Right Hand (bone 6) + SPECIAL_ACTION_USECELLPHONE (walkable ear posture!)
        if (gKPhone_HasAnim[playerid]) {
            ClearAnimations(playerid, 1);
            gKPhone_HasAnim[playerid] = false;
        }
        if (!IsPlayerAttachedObjectSlotUsed(playerid, KPHONE_ATTACH_SLOT) || gKPhone_HasProp[playerid]) {
            SetPlayerAttachedObject(playerid, KPHONE_ATTACH_SLOT, KPHONE_PROP_MODEL, 6,
                0.085, 0.028, 0.005, -18.0, 90.0, 8.0, 0.88, 0.88, 0.88);
            gKPhone_HasProp[playerid] = true;
        }
        SetPlayerSpecialAction(playerid, SPECIAL_ACTION_USECELLPHONE);
        return 1;
    }

    if (gKPhone_Open[playerid]) {
        // Browsing / texting smartphone on-foot: Left Hand (bone 5) + Coplook_watch glancing at phone screen!
        if (!IsPlayerAttachedObjectSlotUsed(playerid, KPHONE_ATTACH_SLOT) || gKPhone_HasProp[playerid]) {
            SetPlayerAttachedObject(playerid, KPHONE_ATTACH_SLOT, KPHONE_PROP_MODEL, 5,
                0.082, 0.036, 0.005, -82.0, 12.0, 16.0, 0.88, 0.88, 0.88);
            gKPhone_HasProp[playerid] = true;
        }
        ApplyAnimation(playerid, "COP_AMBIENT", "Coplook_watch", 4.1, 0, 0, 0, 1, 0, 1);
        gKPhone_HasAnim[playerid] = true;
        return 1;
    }

    return 0;
}

KPhone_ClearHandProp(playerid, bool:keepCallProp = true)
{
    if (!IsPlayerConnected(playerid)) {
        gKPhone_HasProp[playerid] = false;
        gKPhone_HasAnim[playerid] = false;
        return 0;
    }

    if (keepCallProp && PlayerData[playerid][pCallLine] != INVALID_PLAYER_ID) {
        // Transition seamlessly back to ear-call posture if a phone call is still active
        KPhone_SyncHandProp(playerid, true);
        return 1;
    }

    if (gKPhone_HasProp[playerid]) {
        RemovePlayerAttachedObject(playerid, KPHONE_ATTACH_SLOT);
        gKPhone_HasProp[playerid] = false;
    }
    if (gKPhone_HasAnim[playerid]) {
        if (GetPlayerState(playerid) == PLAYER_STATE_ONFOOT && !PlayerData[playerid][pInjured] && !PlayerData[playerid][pCuffed]) {
            ClearAnimations(playerid, 1);
        }
        gKPhone_HasAnim[playerid] = false;
    }
    return 1;
}

// ========================= GLOBAL HELPER BUILDERS =========================

static KPhone_AddSprite(Float:x, Float:y, Float:w, Float:h, const tex[], col)
{
    if (gKPhone_DecorCount >= KPHONE_MAX_DECOR) return -1;
    new idx = gKPhone_DecorCount++;
    gKPhone_Decor[idx] = TextDrawCreate(x, y, tex);
    TextDrawFont(gKPhone_Decor[idx], 4);
    TextDrawTextSize(gKPhone_Decor[idx], w, h);
    TextDrawAlignment(gKPhone_Decor[idx], 1);
    TextDrawColor(gKPhone_Decor[idx], col);
    TextDrawSetShadow(gKPhone_Decor[idx], 0);
    TextDrawSetOutline(gKPhone_Decor[idx], 0);
    TextDrawBackgroundColor(gKPhone_Decor[idx], 255);
    TextDrawSetProportional(gKPhone_Decor[idx], 1);
    return idx;
}

static KPhone_AddText(Float:x, Float:y, const txt[], font, Float:lx, Float:ly, align, col)
{
    if (gKPhone_DecorCount >= KPHONE_MAX_DECOR) return -1;
    new idx = gKPhone_DecorCount++;
    gKPhone_Decor[idx] = TextDrawCreate(x, y, txt);
    TextDrawFont(gKPhone_Decor[idx], font);
    TextDrawLetterSize(gKPhone_Decor[idx], lx, ly);
    TextDrawAlignment(gKPhone_Decor[idx], align);
    TextDrawColor(gKPhone_Decor[idx], col);
    TextDrawSetShadow(gKPhone_Decor[idx], 0);
    TextDrawSetOutline(gKPhone_Decor[idx], 0);
    TextDrawBackgroundColor(gKPhone_Decor[idx], 150);
    TextDrawSetProportional(gKPhone_Decor[idx], 1);
    return idx;
}

static KPhone_CreateGlobal()
{
    if (gKPhone_GlobalCreated)
        return 1;

    gKPhone_DecorCount = 0;

    // Bottom-right ergonomic placement (x=494.7..613.7, y=149..428 — 100% inside 640x448!)
    new const Float:OX = 78.0;

    // --- 1. Outer Rounded Metallic Cobalt-Titanium Bezel (Indices 0..5) ---
    new const colBezel  = 0x12261AFF;
    new const colScreen = 0x07120BFF;
    new const colNotch  = 0x07120BFF;

    KPhone_AddSprite(423.0 + OX, 171.0, 106.0, 235.0, "LD_SPAC:white", colBezel);  // 0
    KPhone_AddSprite(416.7 + OX, 149.0,  40.0,  45.0, "LD_BEAT:chit",  colBezel);  // 1
    KPhone_AddSprite(495.7 + OX, 149.0,  40.0,  45.0, "LD_BEAT:chit",  colBezel);  // 2
    KPhone_AddSprite(495.7 + OX, 383.0,  40.0,  45.0, "LD_BEAT:chit",  colBezel);  // 3
    KPhone_AddSprite(416.7 + OX, 383.0,  40.0,  45.0, "LD_BEAT:chit",  colBezel);  // 4
    KPhone_AddSprite(438.0 + OX, 156.0,  77.0, 265.0, "LD_SPAC:white", colBezel);  // 5

    // --- 2. Inner Rounded Midnight-Navy OLED Screen (Indices 6..11) ---
    KPhone_AddSprite(419.7 + OX, 152.0,  33.0,  37.0, "LD_BEAT:chit",  colScreen); // 6
    KPhone_AddSprite(499.7 + OX, 152.0,  33.0,  37.0, "LD_BEAT:chit",  colScreen); // 7
    KPhone_AddSprite(499.7 + OX, 387.0,  33.0,  37.0, "LD_BEAT:chit",  colScreen); // 8
    KPhone_AddSprite(419.7 + OX, 387.0,  33.0,  37.0, "LD_BEAT:chit",  colScreen); // 9
    KPhone_AddSprite(438.0 + OX, 158.1,  77.0, 260.0, "LD_SPAC:white", colScreen); // 10
    KPhone_AddSprite(425.0 + OX, 169.1, 102.5, 235.0, "LD_SPAC:white", colScreen); // 11

    // --- 3. Home-Screen-ONLY Wallpaper Glow & iOS Glass Dock (Indices 12..14) ---
    KPhone_AddSprite(429.0 + OX, 179.0,  94.5,  36.0, "LD_SPAC:white", 0x22E6171E); // 12
    KPhone_AddSprite(429.0 + OX, 344.5,  94.5,  42.0, "LD_SPAC:white", 0x0E2B19C8); // 13
    KPhone_AddSprite(429.0 + OX, 344.5,  94.5,   1.0, "LD_SPAC:white", 0x52FF2E44); // 14

    // --- 4. Top Dynamic Island / Notch (Indices 15..17) ---
    KPhone_AddSprite(461.0 + OX, 164.1,  30.5,   7.0, "LD_SPAC:white", colNotch);   // 15
    KPhone_AddSprite(456.0 + OX, 162.5,  10.0,  10.5, "LD_BEAT:chit",  colNotch);   // 16
    KPhone_AddSprite(486.0 + OX, 162.5,  10.0,  10.5, "LD_BEAT:chit",  colNotch);   // 17

    // --- 5. Status Bar Right Icons: 3-Bar Electric Sky-Blue Signal + Battery Pill (Indices 18..22) ---
    KPhone_AddSprite(505.0 + OX, 167.2,   1.2,   2.8, "LD_SPAC:white", 0x52FF2EFF); // 18
    KPhone_AddSprite(506.8 + OX, 166.2,   1.2,   3.8, "LD_SPAC:white", 0x52FF2EFF); // 19
    KPhone_AddSprite(508.6 + OX, 165.2,   1.2,   4.8, "LD_SPAC:white", 0x52FF2EFF); // 20
    KPhone_AddSprite(512.5 + OX, 165.4,   9.0,   4.2, "LD_SPAC:white", 0xDCFCE7EE); // 21
    KPhone_AddSprite(513.3 + OX, 166.2,   7.0,   2.5, "LD_SPAC:white", 0x52FF2EFF); // 22

    // --- 6. Bottom iOS Home Indicator Swipe Bar (Index 23 + Hitbox) ---
    KPhone_AddSprite(449.0 + OX, 409.5,  54.0,   2.6, "LD_SPAC:white", 0x8EFF78CC); // 23

    gKPhone_HomeHitbox = TextDrawCreate(447.0 + OX, 403.0, "LD_SPAC:white");
    TextDrawFont(gKPhone_HomeHitbox, 4);
    TextDrawTextSize(gKPhone_HomeHitbox, 58.0, 12.0);
    TextDrawAlignment(gKPhone_HomeHitbox, 1);
    TextDrawColor(gKPhone_HomeHitbox, 0x00000000);
    TextDrawSetSelectable(gKPhone_HomeHitbox, 1);

    // --- 7. 12 Clickable App Icon Tiles (3x3 Main Grid + 3-Icon iOS Bottom Dock) ---
    static const Float:colX[3] = { 511.2, 542.2, 573.2 };
    static const Float:rowY[4] = { 222.0, 260.0, 298.0, 350.0 };

    static const appColors[KPHONE_APPS] = {
        0x16B81AFF, 0x16B81AFF, 0x15803DFF, // Row 1: BANK, GPS, IKLAN
        0x22E617FF, 0x14532DFF, 0x0F766EFF, // Row 2: DAILY, MOBIL, DOC
        0xDC2626FF, 0x1DA1F2FF, 0x1E3A29FF, // Row 3: 911, TWITTER (replaces TOYS!), MENU
        0x16A34AFF, 0x25D366FF, 0x16B81AFF  // Dock:  CALL, WHATSAPP (replaces SMS!), KONTAK
    };

    static const appNames[KPHONE_APPS][10] = {
        "BANK",  "GPS",     "IKLAN",
        "DAILY", "MOBIL",   "DOC",
        "911",   "TWITTER", "MENU",
        "CALL",  "WA",      "KONTAK"
    };

    // Decor index 24+ are ALL Home-Grid-ONLY labels & handcrafted vector icons!
    for (new a = 0; a < KPHONE_APPS; a++) {
        new Float:ax = colX[a % 3];
        new Float:ay = rowY[a / 3];

        gKPhone_AppBtn[a] = TextDrawCreate(ax, ay, "LD_SPAC:white");
        TextDrawFont(gKPhone_AppBtn[a], 4);
        TextDrawTextSize(gKPhone_AppBtn[a], 24.0, 24.0);
        TextDrawAlignment(gKPhone_AppBtn[a], 1);
        TextDrawColor(gKPhone_AppBtn[a], appColors[a]);
        TextDrawSetShadow(gKPhone_AppBtn[a], 0);
        TextDrawSetOutline(gKPhone_AppBtn[a], 0);
        TextDrawSetProportional(gKPhone_AppBtn[a], 1);
        TextDrawSetSelectable(gKPhone_AppBtn[a], 1);

        KPhone_AddText(ax + 12.0, ay + 25.0, appNames[a], 2, 0.092, 0.45, 2, 0xDCFCE7EE);
    }

    // --- 8. Handcrafted Crisp Vector Icons Inside Each Tile ---
    // [0] BANK (511.2, 222.0): Crisp white '$' coin emblem
    KPhone_AddText(511.2 + 12.0, 222.0 + 3.5, "$", 2, 0.34, 1.65, 2, 0xFFFFFFFF);

    // [1] GPS (542.2, 222.0): Location Pin vector
    KPhone_AddSprite(542.2 + 6.0, 222.0 + 3.0, 12.0, 12.0, "LD_BEAT:chit", 0xFFFFFFFF);
    KPhone_AddText(542.2 + 12.0, 222.0 + 8.5, "V", 2, 0.25, 1.20, 2, 0xFFFFFFFF);
    KPhone_AddSprite(542.2 + 9.0, 222.0 + 6.0, 6.0, 6.0, "LD_BEAT:chit", 0x16B81AFF);

    // [2] IKLAN (573.2, 222.0): Clean bold 'AD' badge
    KPhone_AddText(573.2 + 12.0, 222.0 + 5.2, "AD", 2, 0.23, 1.32, 2, 0xFFFFFFFF);

    // [3] DAILY (511.2, 260.0): Minimalist Calendar Card + '7'
    KPhone_AddSprite(511.2 + 5.0, 260.0 + 4.0, 14.0, 3.0, "LD_SPAC:white", 0xC2FFB5FF);
    KPhone_AddSprite(511.2 + 5.0, 260.0 + 7.5, 14.0, 12.0, "LD_SPAC:white", 0xFFFFFFFF);
    KPhone_AddText(511.2 + 12.0, 260.0 + 8.0, "7", 2, 0.22, 1.12, 2, 0x22E617FF);

    // [4] MOBIL (542.2, 260.0): Verified GTA SA Car sprite
    KPhone_AddSprite(542.2 + 4.0, 260.0 + 4.0, 16.0, 16.0, "HUD:radar_impound", 0xFFFFFFFF);

    // [5] DOC (573.2, 260.0): Minimalist ID Card vector
    KPhone_AddSprite(573.2 + 4.0, 260.0 + 5.5, 16.0, 13.0, "LD_SPAC:white", 0xFFFFFFFF);
    KPhone_AddSprite(573.2 + 5.5, 260.0 + 8.5, 4.5, 6.5, "LD_SPAC:white", 0x0F766EFF);
    KPhone_AddSprite(573.2 + 11.2, 260.0 + 9.0, 7.2, 1.8, "LD_SPAC:white", 0x0F766EFF);
    KPhone_AddSprite(573.2 + 11.2, 260.0 + 12.5, 5.5, 1.8, "LD_SPAC:white", 0x0F766EFF);

    // [6] 911 SOS (511.2, 298.0): Bold '!' Emergency emblem
    KPhone_AddText(511.2 + 12.0, 298.0 + 2.5, "!", 2, 0.42, 1.90, 2, 0xFFFFFFFF);

    // [7] TWITTER / X (542.2, 298.0): Sleek White 'X' Badge + Sky Accent Ring (Replaces TOYS!)
    KPhone_AddSprite(542.2 + 3.0, 298.0 + 3.0, 18.0, 18.0, "LD_BEAT:chit", 0x07120BEE);
    KPhone_AddText(542.2 + 12.0, 298.0 + 4.2, "X", 2, 0.34, 1.55, 2, 0xFFFFFFFF);

    // [8] MENU / SETTINGS (573.2, 298.0): Crisp 3-bar minimal settings icon
    KPhone_AddSprite(573.2 + 5.5, 298.0 + 6.5, 13.0, 2.0, "LD_SPAC:white", 0xE2E8F0FF);
    KPhone_AddSprite(573.2 + 5.5, 298.0 + 11.0, 13.0, 2.0, "LD_SPAC:white", 0xE2E8F0FF);
    KPhone_AddSprite(573.2 + 5.5, 298.0 + 15.5, 13.0, 2.0, "LD_SPAC:white", 0xE2E8F0FF);

    // [9] DOCK CALL (511.2, 350.0): Curved white Phone Handset vector
    KPhone_AddSprite(511.2 + 2.5, 350.0 + 2.0, 18.0, 19.0, "LD_BEAT:chit", 0xFFFFFFFF);
    KPhone_AddSprite(511.2 + 4.5, 350.0 + 1.5, 17.0, 15.5, "LD_BEAT:chit", 0x16A34AFF);
    KPhone_AddSprite(511.2 + 7.0, 350.0 + 6.0, 4.2, 3.5, "LD_SPAC:white", 0xFFFFFFFF);
    KPhone_AddSprite(511.2 + 13.0, 350.0 + 13.5, 4.2, 3.5, "LD_SPAC:white", 0xFFFFFFFF);

    // [10] DOCK WHATSAPP (542.2, 350.0): Authentic Handcrafted WhatsApp Bubble + Tail + Handset (Replaces SMS!)
    KPhone_AddSprite(542.2 + 3.2, 350.0 + 2.8, 17.6, 17.6, "LD_BEAT:chit", 0xFFFFFFFF); // White outer chat circle
    KPhone_AddSprite(542.2 + 3.8, 350.0 + 15.5, 5.2, 5.2, "LD_SPAC:white", 0xFFFFFFFF); // Speech tail bottom-left
    KPhone_AddSprite(542.2 + 5.2, 350.0 + 4.8, 13.6, 13.6, "LD_BEAT:chit", 0x25D366FF); // Emerald inner circle
    KPhone_AddSprite(542.2 + 7.5, 350.0 + 7.2,  9.2,  9.2, "LD_BEAT:chit", 0xFFFFFFFF); // Inner white handset curve
    KPhone_AddSprite(542.2 + 9.0, 350.0 + 6.5,  8.5,  7.5, "LD_BEAT:chit", 0x25D366FF); // Cutaway to form handset arc
    KPhone_AddSprite(542.2 + 9.2, 350.0 + 8.5,  2.2,  2.2, "LD_SPAC:white", 0xFFFFFFFF); // Upper earpiece
    KPhone_AddSprite(542.2 + 12.6, 350.0 + 12.6, 2.2, 2.2, "LD_SPAC:white", 0xFFFFFFFF); // Lower mouthpiece

    // [11] DOCK KONTAK (573.2, 350.0): Contact Person silhouette vector
    KPhone_AddSprite(573.2 + 7.5, 350.0 + 3.0, 9.0, 10.5, "LD_BEAT:chit", 0xFFFFFFFF);
    KPhone_AddSprite(573.2 + 3.5, 350.0 + 12.0, 17.0, 10.0, "LD_BEAT:chit", 0xFFFFFFFF);
    KPhone_AddSprite(573.2 + 1.0, 350.0 + 18.5, 22.0, 5.5, "LD_SPAC:white", 0x16B81AFF);

    gKPhone_GlobalCreated = true;
    return 1;
}

// ========================= HOME LAYER VISIBILITY ROUTER =========================

KajurPhone_SetHomeVisible(playerid, bool:vis)
{
    if (!gKPhone_Open[playerid]) return 0;

    if (vis) {
        // Show Home Wallpaper Glow, Dock, App Buttons, Vector Icons & Big Home Clock
        for (new i = 12; i <= 14 && i < gKPhone_DecorCount; i++) TextDrawShowForPlayer(playerid, gKPhone_Decor[i]);
        for (new a = 0; a < KPHONE_APPS; a++) TextDrawShowForPlayer(playerid, gKPhone_AppBtn[a]);
        for (new i = 24; i < gKPhone_DecorCount; i++) TextDrawShowForPlayer(playerid, gKPhone_Decor[i]);
        if (gKPhone_BigClock[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawShow(playerid, gKPhone_BigClock[playerid]);
        if (gKPhone_SubInfo[playerid] != PlayerText:INVALID_TEXT_DRAW)  PlayerTextDrawShow(playerid, gKPhone_SubInfo[playerid]);
    } else {
        // Hide Home Grid cleanly while preserving metallic Bezel, OLED glass, Dynamic Island & Home Swipe Bar!
        for (new i = 12; i <= 14 && i < gKPhone_DecorCount; i++) TextDrawHideForPlayer(playerid, gKPhone_Decor[i]);
        for (new a = 0; a < KPHONE_APPS; a++) TextDrawHideForPlayer(playerid, gKPhone_AppBtn[a]);
        for (new i = 24; i < gKPhone_DecorCount; i++) TextDrawHideForPlayer(playerid, gKPhone_Decor[i]);
        if (gKPhone_BigClock[playerid] != PlayerText:INVALID_TEXT_DRAW) PlayerTextDrawHide(playerid, gKPhone_BigClock[playerid]);
        if (gKPhone_SubInfo[playerid] != PlayerText:INVALID_TEXT_DRAW)  PlayerTextDrawHide(playerid, gKPhone_SubInfo[playerid]);
    }
    return 1;
}

forward KajurPhone_GoHome(playerid);
public KajurPhone_GoHome(playerid)
{
    if (!gKPhone_Open[playerid]) return 0;

    CallLocalFunction("KajurPhoneApp_Close", "d", playerid);
    gKPhone_Screen[playerid] = KPHONE_SCR_HOME;
    KajurPhone_SetHomeVisible(playerid, true);
    KajurPhone_RefreshDynamic(playerid);
    gKPhone_OpenTick[playerid] = GetTickCount();
    SelectTextDraw(playerid, 0x52FF2EFF);
    return 1;
}

// ========================= OPEN & CLOSE =========================

KajurPhone_Close(playerid, bool:cancelSelect = true)
{
    if (!gKPhone_Open[playerid])
        return 0;

    CallLocalFunction("KajurPhoneApp_Close", "d", playerid);

    for (new i = 0; i < gKPhone_DecorCount; i++) TextDrawHideForPlayer(playerid, gKPhone_Decor[i]);
    for (new a = 0; a < KPHONE_APPS; a++) TextDrawHideForPlayer(playerid, gKPhone_AppBtn[a]);
    TextDrawHideForPlayer(playerid, gKPhone_HomeHitbox);

    if (gKPhone_MiniTime[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKPhone_MiniTime[playerid]); gKPhone_MiniTime[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKPhone_BigClock[playerid] != PlayerText:INVALID_TEXT_DRAW) { PlayerTextDrawDestroy(playerid, gKPhone_BigClock[playerid]); gKPhone_BigClock[playerid] = PlayerText:INVALID_TEXT_DRAW; }
    if (gKPhone_SubInfo[playerid] != PlayerText:INVALID_TEXT_DRAW)  { PlayerTextDrawDestroy(playerid, gKPhone_SubInfo[playerid]);  gKPhone_SubInfo[playerid] = PlayerText:INVALID_TEXT_DRAW; }

    gKPhone_Open[playerid] = false;
    gKPhone_Screen[playerid] = KPHONE_SCR_HOME;
    g_KajurPhoneOpen[playerid] = false;

    KPhone_ClearHandProp(playerid, true);

    if (cancelSelect && IsPlayerConnected(playerid))
        CancelSelectTextDraw(playerid);

    KajurHUD_SyncVisibility(playerid);
    return 1;
}

forward KajurPhone_ForceClose(playerid);
public KajurPhone_ForceClose(playerid)
{
    return KajurPhone_Close(playerid, false);
}

forward KajurPhone_TryOpen(playerid);
public KajurPhone_TryOpen(playerid)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid)) {
        CancelSelectTextDraw(playerid);
        return 0;
    }
    if (PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || PlayerData[playerid][pJailTime]) {
        CancelSelectTextDraw(playerid);
        SendErrorMessage(playerid, "Kamu tidak bisa membuka HP sekarang.");
        return 0;
    }
    return KajurPhone_Open(playerid, KPHONE_SCR_HOME);
}

KajurPhone_Open(playerid, targetScreen = KPHONE_SCR_HOME)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid))
        return 0;

    if (!gKPhone_GlobalCreated) KPhone_CreateGlobal();
    CallLocalFunction("KajurPhonePop_Hide", "d", playerid);

    CallLocalFunction("KajurSuite_CloseOthers", "dd", playerid, 0);
    CallLocalFunction("KajurTab_Close", "dd", playerid, 0);
    CallLocalFunction("KajurVehStor_Close", "dd", playerid, 0);
    if (g_KajurInvOpen[playerid]) KajurInv_Close(playerid, false);
    if (g_KajurRadialOpen[playerid]) CallLocalFunction("KajurRadial_Close", "dd", playerid, 0);
    if (gKPhone_Open[playerid]) KajurPhone_Close(playerid, false);

    // Ensure every citizen automatically has an active SIM phone number
    if (PlayerData[playerid][pPhone] == 0 && PlayerData[playerid][pID] > 0) {
        PlayerData[playerid][pPhone] = 10000 + ((PlayerData[playerid][pID] * 73) % 89999);
    }

    // If a call is ringing or active and user opened /hp normally, jump straight to the Call screen!
    if (targetScreen == KPHONE_SCR_HOME && PlayerData[playerid][pCallLine] != INVALID_PLAYER_ID) {
        targetScreen = KPHONE_SCR_CALL;
    }

    g_KajurPhoneOpen[playerid] = true;
    gKPhone_Open[playerid] = true;
    gKPhone_Screen[playerid] = KPHONE_SCR_HOME;
    gKPhone_OpenTick[playerid] = GetTickCount();
    KajurHUD_SyncVisibility(playerid);

    // Attach 3D Smartphone & play realistic phone-looking animation on-foot
    KPhone_SyncHandProp(playerid, (PlayerData[playerid][pCallLine] != INVALID_PLAYER_ID));
    if (GetTickCount() - gKPhone_LastEmoteTick[playerid] > 12000 && GetPlayerState(playerid) == PLAYER_STATE_ONFOOT) {
        gKPhone_LastEmoteTick[playerid] = GetTickCount();
        cmd_ame(playerid, "mengeluarkan smartphone Green Line OS dari saku");
    }

    new h, m, s;
    gettime(h, m, s);

    // 1. Top-left Status Bar Mini Clock (always visible in frame)
    gKPhone_MiniTime[playerid] = CreatePlayerTextDraw(playerid, 519.0, 165.0, sprintf("%02d:%02d", h, m));
    PlayerTextDrawFont(playerid, gKPhone_MiniTime[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKPhone_MiniTime[playerid], 0.125, 0.68);
    PlayerTextDrawAlignment(playerid, gKPhone_MiniTime[playerid], 2);
    PlayerTextDrawColor(playerid, gKPhone_MiniTime[playerid], 0xE2E8F0FF);
    PlayerTextDrawSetOutline(playerid, gKPhone_MiniTime[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKPhone_MiniTime[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKPhone_MiniTime[playerid], 1);

    // 2. Centered iOS Large Home Clock (Home Screen only)
    gKPhone_BigClock[playerid] = CreatePlayerTextDraw(playerid, 554.2, 182.0, sprintf("%02d:%02d", h, m));
    PlayerTextDrawFont(playerid, gKPhone_BigClock[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKPhone_BigClock[playerid], 0.36, 1.50);
    PlayerTextDrawAlignment(playerid, gKPhone_BigClock[playerid], 2);
    PlayerTextDrawColor(playerid, gKPhone_BigClock[playerid], 0xF2FFF0FF);
    PlayerTextDrawSetOutline(playerid, gKPhone_BigClock[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKPhone_BigClock[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKPhone_BigClock[playerid], 1);

    // 3. Subtitle: Phone Number + Pulsa or Airplane badge
    new subStr[64];
    if (PlayerData[playerid][pPhoneOff]) {
        format(subStr, sizeof(subStr), "~r~MODE PESAWAT  ~w~(#%d)", PlayerData[playerid][pPhone]);
    } else if (PlayerData[playerid][pPhone] > 0) {
        format(subStr, sizeof(subStr), "~g~~h~#%d  ~w~-  PULSA ~g~~h~%d", PlayerData[playerid][pPhone], Inventory_Count(playerid, "PhoneCredits"));
    } else {
        format(subStr, sizeof(subStr), "~y~NO SIM  ~w~-  GREEN LINE OS");
    }

    gKPhone_SubInfo[playerid] = CreatePlayerTextDraw(playerid, 554.2, 200.5, subStr);
    PlayerTextDrawFont(playerid, gKPhone_SubInfo[playerid], 1);
    PlayerTextDrawLetterSize(playerid, gKPhone_SubInfo[playerid], 0.128, 0.68);
    PlayerTextDrawAlignment(playerid, gKPhone_SubInfo[playerid], 2);
    PlayerTextDrawColor(playerid, gKPhone_SubInfo[playerid], 0xC2FFB5FF);
    PlayerTextDrawSetOutline(playerid, gKPhone_SubInfo[playerid], 0);
    PlayerTextDrawSetShadow(playerid, gKPhone_SubInfo[playerid], 0);
    PlayerTextDrawSetProportional(playerid, gKPhone_SubInfo[playerid], 1);

    // Show permanent outer frame (0..11 Bezel+OLED, 15..23 Notch+Status+HomeBar) + MiniTime + HomeHitbox
    for (new i = 0; i <= 11 && i < gKPhone_DecorCount; i++) TextDrawShowForPlayer(playerid, gKPhone_Decor[i]);
    for (new i = 15; i <= 23 && i < gKPhone_DecorCount; i++) TextDrawShowForPlayer(playerid, gKPhone_Decor[i]);
    TextDrawShowForPlayer(playerid, gKPhone_HomeHitbox);
    PlayerTextDrawShow(playerid, gKPhone_MiniTime[playerid]);

    if (targetScreen == KPHONE_SCR_HOME) {
        KajurPhone_SetHomeVisible(playerid, true);
    } else {
        KajurPhone_SetHomeVisible(playerid, false);
        CallLocalFunction("KajurPhoneApp_Open", "dd", playerid, targetScreen);
    }

    SelectTextDraw(playerid, 0x52FF2EFF);
    PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
    return 1;
}

KajurPhone_RefreshDynamic(playerid)
{
    if (!gKPhone_Open[playerid])
        return 0;

    new h, m, s;
    gettime(h, m, s);

    if (gKPhone_MiniTime[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKPhone_MiniTime[playerid], sprintf("%02d:%02d", h, m));
    }
    if (gKPhone_BigClock[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        PlayerTextDrawSetString(playerid, gKPhone_BigClock[playerid], sprintf("%02d:%02d", h, m));
    }
    if (gKPhone_SubInfo[playerid] != PlayerText:INVALID_TEXT_DRAW) {
        new subStr[64];
        if (PlayerData[playerid][pPhoneOff]) {
            format(subStr, sizeof(subStr), "~r~MODE PESAWAT  ~w~(#%d)", PlayerData[playerid][pPhone]);
        } else if (PlayerData[playerid][pPhone] > 0) {
            format(subStr, sizeof(subStr), "~g~~h~#%d  ~w~-  PULSA ~g~~h~%d", PlayerData[playerid][pPhone], Inventory_Count(playerid, "PhoneCredits"));
        } else {
            format(subStr, sizeof(subStr), "~y~NO SIM  ~w~-  GREEN LINE OS");
        }
        PlayerTextDrawSetString(playerid, gKPhone_SubInfo[playerid], subStr);
    }
    return 1;
}

// ========================= LEGACY / UTILITY APP DIALOGS =========================

Dialog:KPhoneSOS(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    if (PlayerData[playerid][pMuted])
        return SendErrorMessage(playerid, "Kamu sedang terkena mute.");
    if (GetTickCount() - gKPhone_SOSTick[playerid] < 60000)
        return ShowKajurToast(playerid, TOAST_WARNING, "COOLDOWN 911", "Tunggu 60 detik sebelum mengirim panggilan darurat lagi.", 3500);

    gKPhone_SOSTick[playerid] = GetTickCount();
    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);
    new loc[32];
    format(loc, sizeof(loc), "%s", GetLocation(x, y, z));

    if (listitem == 0) {
        CallLocalFunction("KajurDispatch_Add", "dds", 0, playerid, "Panggilan darurat 911 Polisi via Smartphone");
        foreach (new i : Player) {
            if (IsPlayerConnected(i) && PlayerData[i][pOnDuty] && GetFactionType(i) == FACTION_POLICE) {
                SendClientMessageEx(i, X11_LIGHTBLUE, "[911 SOS - GREEN LINE OS] "YELLOW"%s (#%d) "WHITE"membutuhkan POLISI di "RED"%s"WHITE"!", ReturnName(playerid, 0), PlayerData[playerid][pPhone], loc);
            }
        }
        ShowKajurToast(playerid, TOAST_INFO, "911 POLISI", "Sinyal darurat dikirim ke seluruh unit SAPD On-Duty & MDT Dispatch!", 4500);
    } else {
        CallLocalFunction("KajurDispatch_Add", "dds", 1, playerid, "Panggilan darurat 911 Medis via Smartphone");
        foreach (new i : Player) {
            if (IsPlayerConnected(i) && PlayerData[i][pOnDuty] && GetFactionType(i) == FACTION_MEDIC) {
                SendClientMessageEx(i, COLOR_HOSPITAL, "[911 SOS - GREEN LINE OS] "YELLOW"%s (#%d) "WHITE"membutuhkan MEDIS di "RED"%s"WHITE"!", ReturnName(playerid, 0), PlayerData[playerid][pPhone], loc);
            }
        }
        ShowKajurToast(playerid, TOAST_INFO, "911 MEDIS", "Sinyal darurat dikirim ke seluruh unit SAFD On-Duty & MDT Dispatch!", 4500);
    }
    return 1;
}

Dialog:KPhoneSuperApps(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;
    KajurPhone_Close(playerid, true);
    switch (listitem) {
        case 0: CallLocalFunction("cmd_ojol", "ds", playerid, "\1");
        case 1: CallLocalFunction("cmd_trading", "ds", playerid, "\1");
        case 2: CallLocalFunction("cmd_olx", "ds", playerid, "\1");
        case 3: CallLocalFunction("cmd_citypass", "ds", playerid, "\1");
        case 4: CallLocalFunction("cmd_panduan", "ds", playerid, "\1");
        case 5: CallLocalFunction("Kajur_OpenDailyHub", "d", playerid);
    }
    return 1;
}

Dialog:KPhoneDoc(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;

    switch (listitem) {
        case 0: cmd_stats(playerid, "");
        case 1: cmd_licenses(playerid, "");
        case 2: cmd_tas(playerid, "");
        case 3: CallLocalFunction("KajurTab_Open", "ddd", playerid, 0, 0);
        case 4: CallLocalFunction("KajurTab_Open", "ddd", playerid, 0, 1);
    }
    return 1;
}

// ========================= COMPREHENSIVE PUBLIC GPS HUB (ZERO SENSITIVE/ILLEGAL SPOTS!) =========================

static gKPhone_GPSDynIDs[MAX_PLAYERS][24];
static gKPhone_GPSDynCnt[MAX_PLAYERS] = {0, ...};

forward KajurPhone_OpenGPS(playerid);
public KajurPhone_OpenGPS(playerid)
{
    if (!IsPlayerConnected(playerid) || !IsPlayerSpawned(playerid)) return 0;

    Dialog_Show(playerid, KPhoneGPSMain, DIALOG_STYLE_LIST, "Green Line OS - Navigasi GPS Publik",
        CYAN"1. "WHITE"Instansi & Layanan Publik "GREY"(LSPD, Rumah Sakit, Bank, City Hall, DMV, Asuransi)\n\
        "CYAN"2. "WHITE"Garasi Kota "GREY"(Parkir & Ambil Kendaraan Pribadi)\n\
        "CYAN"3. "WHITE"Restoran & Kuliner "GREY"(Resto RP & Fast Food)\n\
        "CYAN"4. "WHITE"Toko Publik, SPBU, Bengkel & Showroom "GREY"(Elektronik, Baju, 24/7, dll)\n\
        "CYAN"5. "WHITE"Pekerjaan Legal & Sidejob "GREY"(Mekanik, Kurir, Miner, Mancing, dll)\n\
        "CYAN"6. "WHITE"Aset Pribadi & Lokasi Tersimpan "GREY"(Mobil, Rumah, Flat, Custom Pin)\n\
        "RED"7. "WHITE"Hapus Penanda GPS (Matikan Checkpoint)",
        "Pilih", "Tutup"
    );
    return 1;
}

Dialog:KPhoneGPSMain(playerid, response, listitem, inputtext[])
{
    if (!response) return 1;

    switch (listitem) {
        case 0: {
            new str[1024];
            format(str, sizeof(str),
                "Instansi / Layanan Publik\tWilayah\n\
                "LIGHTBLUE"Kantor Polisi LSPD (SAPD HQ)\t%s\n\
                "LIGHTBLUE"Kantor Polisi Dilimore (SAPD Precinct)\t%s\n\
                "RED"Rumah Sakit All Saints (ASGH)\t%s\n\
                "RED"Pemadam Kebakaran (Fire House SAFD)\t%s\n\
                "GREEN"Bank of Los Santos (Bank Pusat)\t%s\n\
                "YELLOW"Balai Kota / City Hall (Pemerintah & Lisensi)\t%s\n\
                "CYAN"Kantor SANews (Media & Studio)\t%s\n\
                "WHITE"DMV (Pembuatan SIM & Plat)\t%s\n\
                "WHITE"Pusat Asuransi Kendaraan (Insurance)\t%s\n\
                "WHITE"Bandara Internasional LSIA\t%s\n\
                "WHITE"Lapas Los Santos (LS Prison)\t%s\n\
                "WHITE"Mechanic Center & Modshop\t%s\n\
                "WHITE"Newbie School\t%s\n\
                "WHITE"Gereja Jefferson\t%s",
                GetLocation(1554.39, -1675.56, 16.20),
                GetLocation(627.39, -571.73, 17.91),
                GetLocation(1172.50, -1323.39, 15.40),
                GetLocation(1241.74, 326.74, 19.76),
                GetLocation(595.61, -1250.49, 18.29),
                GetLocation(1481.04, -1771.87, 18.80),
                GetLocation(648.86, -1357.28, 13.57),
                GetLocation(1081.29, -1697.27, 13.59),
                GetLocation(1111.64, -1795.58, 16.59),
                GetLocation(1642.20, -2238.50, 13.49),
                GetLocation(1797.89, -1578.88, 14.09),
                GetLocation(2427.53, -2089.87, 13.55),
                GetLocation(690.52, -1275.95, 13.56),
                GetLocation(2243.95, -1322.59, 23.98)
            );
            Dialog_Show(playerid, KPhoneGPSInstansi, DIALOG_STYLE_TABLIST_HEADERS, "GPS - Instansi & Layanan Publik", str, "Pasang GPS", "Kembali");
        }
        case 1: {
            new Cache:res = mysql_query(g_iHandle, "SELECT `id`, `name`, `x`, `y`, `z` FROM `kajur_garkot` ORDER BY `id` ASC LIMIT 24");
            new rows = cache_num_rows();
            gKPhone_GPSDynCnt[playerid] = rows;
            new str[1200];
            format(str, sizeof(str), "ID\tNama Garasi Kota\tWilayah\n");
            for (new i = 0; i < rows && i < 24; i++) {
                new gid, gname[40], Float:gx, Float:gy, Float:gz;
                cache_get_value_name_int(i, "id", gid);
                cache_get_value_name(i, "name", gname, sizeof(gname));
                cache_get_value_name_float(i, "x", gx);
                cache_get_value_name_float(i, "y", gy);
                cache_get_value_name_float(i, "z", gz);
                gKPhone_GPSDynIDs[playerid][i] = gid;
                format(str, sizeof(str), "%s#%d\t%s\t%s\n", str, gid, gname, GetLocation(gx, gy, gz));
            }
            cache_delete(res);
            if (!rows) strcat(str, "-\tBelum ada Garasi Kota\t-\n");
            Dialog_Show(playerid, KPhoneGPSGarkot, DIALOG_STYLE_TABLIST_HEADERS, "GPS - Daftar Garasi Kota", str, "Pasang GPS", "Kembali");
        }
        case 2: {
            new str[1024], cnt = 0;
            format(str, sizeof(str), "Tipe\tNama Restoran\tWilayah\n");

            new Cache:rCfg = mysql_query(g_iHandle, "SELECT `name`, `pos_x`, `pos_y`, `pos_z` FROM `kajur_resto_config` WHERE `id` = 1 LIMIT 1");
            if (cache_num_rows() > 0) {
                new rn[40], Float:rx, Float:ry, Float:rz;
                cache_get_value_name(0, "name", rn, sizeof(rn));
                cache_get_value_name_float(0, "pos_x", rx);
                cache_get_value_name_float(0, "pos_y", ry);
                cache_get_value_name_float(0, "pos_z", rz);
                gKPhone_GPSDynIDs[playerid][cnt++] = -100;
                format(str, sizeof(str), "%s"GREEN"[RESTO RP]\t"WHITE"%s\t%s\n", str, rn, GetLocation(rx, ry, rz));
            }
            cache_delete(rCfg);

            for (new i = 0; i < MAX_BUSINESSES && cnt < 24; i++) {
                if (BusinessData[i][bizExists] && BusinessData[i][bizType] == 4 && !BusinessData[i][bizSeal]) {
                    gKPhone_GPSDynIDs[playerid][cnt++] = i;
                    format(str, sizeof(str), "%s"YELLOW"[FAST FOOD]\t"WHITE"%s %s\t%s\n",
                        str, BusinessData[i][bizName], BusinessData[i][bizLocked] ? (RED"(Tutup)") : (GREEN"(Buka)"),
                        GetLocation(BusinessData[i][bizPos][0], BusinessData[i][bizPos][1], BusinessData[i][bizPos][2]));
                }
            }
            gKPhone_GPSDynCnt[playerid] = cnt;
            Dialog_Show(playerid, KPhoneGPSResto, DIALOG_STYLE_TABLIST_HEADERS, "GPS - Restoran & Kuliner", str, "Pasang GPS", "Kembali");
        }
        case 3: {
            Dialog_Show(playerid, KPhoneGPSShops, DIALOG_STYLE_LIST, "GPS - Toko Publik & Fasilitas",
                CYAN"1. "WHITE"Toko Elektronik "GREY"(Beli GL Tablet, Radio, Kamera, Pulsa)\n\
                "CYAN"2. "WHITE"Minimarket 24/7 "GREY"(Makanan, Minuman, Kebutuhan Harian)\n\
                "CYAN"3. "WHITE"Toko Baju / Clothing Store\n\
                "CYAN"4. "WHITE"Pom Bensin / SPBU Terdekat\n\
                "CYAN"5. "WHITE"Showroom / Dealership Kendaraan\n\
                "CYAN"6. "WHITE"Bengkel / Workshop Resmi\n\
                "CYAN"7. "WHITE"GYM & Pusat Kebugaran\n\
                "CYAN"8. "WHITE"Toko Furniture & Dekorasi\n\
                "CYAN"9. "WHITE"Barber Salon & Tempat Hiburan Umum\n\
                "YELLOW"10. "WHITE"Green Line Legal Pawnshop & Recycle "GREY"(Izin Resmi Pemda LS)",
                "Pilih", "Kembali"
            );
        }
        case 4: {
            new str[1200], cnt = 0;
            format(str, sizeof(str), "Kategori\tNama Pekerjaan\tWilayah\n");

            for (new i = 0; i < MAX_DYNAMIC_JOBS && cnt < 16; i++) {
                if (!JobData[i][jobExists]) continue;
                if (JobData[i][jobType] == JOB_ARMS_DEALER || JobData[i][jobType] == JOB_SMUGGLER) continue;
                gKPhone_GPSDynIDs[playerid][cnt++] = i;
                format(str, sizeof(str), "%s"CYAN"[JOB]\t"WHITE"%s\t%s\n", str, Job_GetName(JobData[i][jobType]),
                    GetLocation(JobData[i][jobPos][0], JobData[i][jobPos][1], JobData[i][jobPos][2]));
            }
            static const sjNames[10][30] = {
                "Kurir Paket (Depot)", "Bus Driver", "Street Sweeper", "Trashmaster",
                "Pemancingan & Toko Ikan", "Tambang / Miner", "Package Sorter", "Cargo Unloader",
                "Pembersih Kaca Gedung", "Penyelam Komersial (Salvage)"
            };
            static const Float:sjPos[10][3] = {
                { 1765.50, -1895.80, 13.56 },
                { 1001.46, -1350.41, 13.33 },
                { 1383.34, -1573.38, 13.55 },
                { 2233.06, -2185.02, 13.54 },
                { 2842.27, -1530.27, 11.09 },
                {  647.06,   895.30, -42.33 },
                { -259.03, -2182.35, 29.01 },
                {    1.58,  -245.37,  5.42 },
                { 1365.50, -1638.00, 13.55 },
                {  715.20, -1698.40,  2.45 }
            };
            for (new s = 0; s < 10 && cnt < 24; s++) {
                gKPhone_GPSDynIDs[playerid][cnt++] = -(s + 1);
                format(str, sizeof(str), "%s"GREEN"[SIDEJOB]\t"WHITE"%s\t%s\n", str, sjNames[s], GetLocation(sjPos[s][0], sjPos[s][1], sjPos[s][2]));
            }
            gKPhone_GPSDynCnt[playerid] = cnt;
            Dialog_Show(playerid, KPhoneGPSJobs, DIALOG_STYLE_TABLIST_HEADERS, "GPS - Pekerjaan Legal & Sidejob", str, "Pasang GPS", "Kembali");
        }
        case 5: {
            Dialog_Show(playerid, KPhoneGPSAssets, DIALOG_STYLE_LIST, "GPS - Aset Pribadi & Pin Custom",
                CYAN"1. "WHITE"Lacak Kendaraan Pribadi Saya\n\
                "CYAN"2. "WHITE"Lacak Rumah Pribadi Saya\n\
                "CYAN"3. "WHITE"Lacak Flat / Apartemen\n\
                "CYAN"4. "WHITE"Lacak Garasi Pribadi Saya\n\
                "CYAN"5. "WHITE"Custom Locations (Simpan Lokasi Favorit)\n\
                "CYAN"6. "WHITE"Pusat Unimpound Kendaraan",
                "Pilih", "Kembali"
            );
        }
        case 6: {
            DisablePlayerCheckpoint(playerid);
            DisablePlayerRaceCheckpoint(playerid);
            PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_INFO, "GPS DIMATIKAN", "Penanda rute GPS berhasil dihapus dari peta.", 3000);
        }
    }
    return 1;
}

Dialog:KPhoneGPSInstansi(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurPhone_OpenGPS(playerid);

    static const instNames[14][36] = {
        "Kantor Polisi LSPD (SAPD HQ)", "Kantor Polisi Dilimore", "Rumah Sakit All Saints (ASGH)",
        "Fire House SAFD", "Bank of Los Santos", "Balai Kota / City Hall",
        "Kantor SANews Studio", "DMV (SIM & Plat)", "Pusat Asuransi Kendaraan",
        "Bandara Internasional LSIA", "Lapas Los Santos (Prison)", "Mechanic Center & Modshop",
        "Newbie School", "Gereja Jefferson"
    };
    static const Float:instPos[14][3] = {
        { 1554.39, -1675.56, 16.20 },
        {  627.39,  -571.73, 17.91 },
        { 1172.50, -1323.39, 15.40 },
        { 1241.74,   326.74, 19.76 },
        {  595.61, -1250.49, 18.29 },
        { 1481.04, -1771.87, 18.80 },
        {  648.86, -1357.28, 13.57 },
        { 1081.29, -1697.27, 13.59 },
        { 1111.64, -1795.58, 16.59 },
        { 1642.20, -2238.50, 13.49 },
        { 1797.89, -1578.88, 14.09 },
        { 2427.53, -2089.87, 13.55 },
        {  690.52, -1275.95, 13.56 },
        { 2243.95, -1322.59, 23.98 }
    };
    if (listitem < 0 || listitem >= 14) return 1;

    SetPlayerWaypoint(playerid, instNames[listitem], instPos[listitem][0], instPos[listitem][1], instPos[listitem][2]);
    PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
    ShowKajurToast(playerid, TOAST_SUCCESS, "GPS INSTANSI AKTIF", sprintf("Rute dipasang ke %s!", instNames[listitem]), 4000);
    return 1;
}

Dialog:KPhoneGPSGarkot(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurPhone_OpenGPS(playerid);
    if (listitem < 0 || listitem >= gKPhone_GPSDynCnt[playerid]) return 1;

    new gid = gKPhone_GPSDynIDs[playerid][listitem];
    new q[128];
    mysql_format(g_iHandle, q, sizeof(q), "SELECT `name`, `x`, `y`, `z` FROM `kajur_garkot` WHERE `id` = %d LIMIT 1", gid);
    new Cache:res = mysql_query(g_iHandle, q);
    if (cache_num_rows() > 0) {
        new gn[40], Float:gx, Float:gy, Float:gz;
        cache_get_value_name(0, "name", gn, sizeof(gn));
        cache_get_value_name_float(0, "x", gx);
        cache_get_value_name_float(0, "y", gy);
        cache_get_value_name_float(0, "z", gz);
        SetPlayerWaypoint(playerid, gn, gx, gy, gz);
        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "GPS GARKOT AKTIF", sprintf("Rute dipasang ke %s!", gn), 4000);
    }
    cache_delete(res);
    return 1;
}

Dialog:KPhoneGPSResto(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurPhone_OpenGPS(playerid);
    if (listitem < 0 || listitem >= gKPhone_GPSDynCnt[playerid]) return 1;

    new code = gKPhone_GPSDynIDs[playerid][listitem];
    if (code == -100) {
        new Cache:rCfg = mysql_query(g_iHandle, "SELECT `name`, `pos_x`, `pos_y`, `pos_z` FROM `kajur_resto_config` WHERE `id` = 1 LIMIT 1");
        if (cache_num_rows() > 0) {
            new rn[40], Float:rx, Float:ry, Float:rz;
            cache_get_value_name(0, "name", rn, sizeof(rn));
            cache_get_value_name_float(0, "pos_x", rx);
            cache_get_value_name_float(0, "pos_y", ry);
            cache_get_value_name_float(0, "pos_z", rz);
            SetPlayerWaypoint(playerid, rn, rx, ry, rz);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "GPS RESTO RP AKTIF", sprintf("Rute dipasang ke %s!", rn), 4000);
        }
        cache_delete(rCfg);
    } else if (code >= 0 && code < MAX_BUSINESSES && BusinessData[code][bizExists]) {
        SetPlayerWaypoint(playerid, BusinessData[code][bizName], BusinessData[code][bizPos][0], BusinessData[code][bizPos][1], BusinessData[code][bizPos][2]);
        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "GPS RESTO AKTIF", sprintf("Rute dipasang ke %s!", BusinessData[code][bizName]), 4000);
    }
    return 1;
}

Dialog:KPhoneGPSShops(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurPhone_OpenGPS(playerid);

    switch (listitem) {
        case 0: dialog_FindBusiness(playerid, 1, 7, "Electronic Store");
        case 1: dialog_FindBusiness(playerid, 1, 0, "Retail Store");
        case 2: dialog_FindBusiness(playerid, 1, 2, "Clothing Store");
        case 3: dialog_FindBusiness(playerid, 1, 5, "Gas Station");
        case 4: dialog_MainGPS(playerid, 1, 3, "\1");
        case 5: dialog_MainGPS(playerid, 1, 12, "\1");
        case 6: dialog_FindBusiness(playerid, 1, 8, "GYM");
        case 7: dialog_FindBusiness(playerid, 1, 6, "Furniture Store");
        case 8: {
            SetPlayerWaypoint(playerid, "Barber Salon", 2071.34, -1793.76, 13.55);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "GPS AKTIF", "Rute dipasang ke Barber Salon Los Santos!", 4000);
        }
        case 9: {
            SetPlayerWaypoint(playerid, "Green Line Legal Pawnshop", 1832.50, -1842.00, 13.58);
            PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
            ShowKajurToast(playerid, TOAST_SUCCESS, "GPS PAWNSHOP LEGAL", "Rute dipasang ke Green Line Legal Pawnshop (El Corona / Idlewood)!", 4000);
        }
    }
    return 1;
}

Dialog:KPhoneGPSJobs(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurPhone_OpenGPS(playerid);
    if (listitem < 0 || listitem >= gKPhone_GPSDynCnt[playerid]) return 1;

    new code = gKPhone_GPSDynIDs[playerid][listitem];
    if (code >= 0 && code < MAX_DYNAMIC_JOBS && JobData[code][jobExists]) {
        new jn[32]; format(jn, sizeof(jn), "Job %s", Job_GetName(JobData[code][jobType]));
        SetPlayerWaypoint(playerid, jn, JobData[code][jobPos][0], JobData[code][jobPos][1], JobData[code][jobPos][2]);
        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "GPS PEKERJAAN AKTIF", sprintf("Rute dipasang ke %s!", jn), 4000);
    } else if (code < 0 && code >= -10) {
        new s = (-code) - 1;
        static const sjNames[10][30] = {
            "Kurir Paket", "Bus Driver", "Street Sweeper", "Trashmaster",
            "Pemancingan & Toko Ikan", "Tambang / Miner", "Package Sorter", "Cargo Unloader",
            "Pembersih Kaca Gedung", "Penyelam Komersial (Salvage)"
        };
        static const Float:sjPos[10][3] = {
            { 1765.50, -1895.80, 13.56 },
            { 1001.46, -1350.41, 13.33 },
            { 1383.34, -1573.38, 13.55 },
            { 2233.06, -2185.02, 13.54 },
            { 2842.27, -1530.27, 11.09 },
            {  647.06,   895.30, -42.33 },
            { -259.03, -2182.35, 29.01 },
            {    1.58,  -245.37,  5.42 },
            { 1365.50, -1638.00, 13.55 },
            {  715.20, -1698.40,  2.45 }
        };
        SetPlayerWaypoint(playerid, sjNames[s], sjPos[s][0], sjPos[s][1], sjPos[s][2]);
        PlayerPlaySound(playerid, 1057, 0.0, 0.0, 0.0);
        ShowKajurToast(playerid, TOAST_SUCCESS, "GPS SIDEJOB AKTIF", sprintf("Rute dipasang ke %s!", sjNames[s]), 4000);
    }
    return 1;
}

Dialog:KPhoneGPSAssets(playerid, response, listitem, inputtext[])
{
    if (!response) return KajurPhone_OpenGPS(playerid);

    switch (listitem) {
        case 0: dialog_MainGPS(playerid, 1, 11, "\1");
        case 1: dialog_MainGPS(playerid, 1, 8, "\1");
        case 2: dialog_MainGPS(playerid, 1, 5, "\1");
        case 3: dialog_MainGPS(playerid, 1, 7, "\1");
        case 4: dialog_MainGPS(playerid, 1, 0, "\1");
        case 5: dialog_OtherLocation(playerid, 1, 6, "Unimpound Center");
    }
    return 1;
}

// ========================= HOOKS & CLICK HANDLER =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    KPhone_CreateGlobal();
    print("[Green Line Module] Modern Rounded iPhone UI (Green Line OS v2.0 + 3D Prop/Anim) loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gKPhone_Open[playerid] = false;
    gKPhone_Screen[playerid] = KPHONE_SCR_HOME;
    g_KajurPhoneOpen[playerid] = false;
    gKPhone_OpenTick[playerid] = 0;
    gKPhone_Silent[playerid] = false;
    gKPhone_IsCaller[playerid] = false;
    gKPhone_CallStartSec[playerid] = 0;
    gKPhone_HasProp[playerid] = false;
    gKPhone_HasAnim[playerid] = false;
    gKPhone_LastEmoteTick[playerid] = 0;
    gKPhone_SOSTick[playerid] = 0;
    gKPhone_MiniTime[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPhone_BigClock[playerid] = PlayerText:INVALID_TEXT_DRAW;
    gKPhone_SubInfo[playerid] = PlayerText:INVALID_TEXT_DRAW;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (gKPhone_Open[playerid]) KajurPhone_Close(playerid, false);
    gKPhone_HasProp[playerid] = false;
    gKPhone_HasAnim[playerid] = false;
    return 1;
}

hook OnPlayerStateChange(playerid, newstate, oldstate)
{
    // Cleanly detach hand prop when entering a vehicle, or restore if still browsing on-foot
    if (newstate == PLAYER_STATE_DRIVER || newstate == PLAYER_STATE_PASSENGER) {
        if (gKPhone_HasProp[playerid]) {
            RemovePlayerAttachedObject(playerid, KPHONE_ATTACH_SLOT);
            gKPhone_HasProp[playerid] = false;
        }
        gKPhone_HasAnim[playerid] = false;
    } else if (newstate == PLAYER_STATE_ONFOOT && (gKPhone_Open[playerid] || PlayerData[playerid][pCallLine] != INVALID_PLAYER_ID)) {
        KPhone_SyncHandProp(playerid, (PlayerData[playerid][pCallLine] != INVALID_PLAYER_ID));
    }
    return 1;
}

hook OnPlayerDeath(playerid, killerid, reason)
{
    if (gKPhone_Open[playerid]) KajurPhone_Close(playerid, true);
    KPhone_ClearHandProp(playerid, false);
    return 1;
}

// Keep Smartphone UI open & cursor active whenever any app dialog finishes or is cancelled!
hook OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (gKPhone_Open[playerid] && !Dialog_Opened(playerid)) {
        KajurPhone_RefreshDynamic(playerid);
        if (gKPhone_Screen[playerid] != KPHONE_SCR_HOME) {
            CallLocalFunction("KajurPhoneApp_Refresh", "d", playerid);
        }
        gKPhone_OpenTick[playerid] = GetTickCount();
        SelectTextDraw(playerid, 0x52FF2EFF);
    }
    return 1;
}

forward KajurPhone_OnClickTD(playerid, Text:clickedid);
public KajurPhone_OnClickTD(playerid, Text:clickedid)
{
    if (!gKPhone_Open[playerid])
        return 0;

    if (Dialog_Opened(playerid))
        return 1;

    if (clickedid == Text:INVALID_TEXT_DRAW) {
        if (GetTickCount() - gKPhone_OpenTick[playerid] < 350)
            return 1;
        KajurPhone_Close(playerid, false);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    // Bottom iOS Home Indicator Swipe Bar: inside any app -> Go Home! On Home -> Close iPhone!
    if (clickedid == gKPhone_HomeHitbox) {
        if (gKPhone_Screen[playerid] != KPHONE_SCR_HOME) {
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);
            KajurPhone_GoHome(playerid);
            return 1;
        }
        KajurPhone_Close(playerid, true);
        PlayerPlaySound(playerid, 1084, 0.0, 0.0, 0.0);
        return 1;
    }

    // Ignore Home Grid icon hits if currently viewing an In-Phone App
    if (gKPhone_Screen[playerid] != KPHONE_SCR_HOME)
        return 0;

    for (new a = 0; a < KPHONE_APPS; a++) {
        if (clickedid == gKPhone_AppBtn[a]) {
            PlayerPlaySound(playerid, 1083, 0.0, 0.0, 0.0);

            switch (a) {
                case 0:  CallLocalFunction("KajurPhoneApp_Open", "dd", playerid, KPHONE_SCR_BANK);     // BANK TextDraw App
                case 1:  KajurPhone_OpenGPS(playerid);                                                  // GPS Public Hub
                case 2:  CallLocalFunction("KajurPhoneApp_Open", "dd", playerid, KPHONE_SCR_ADS);      // IKLAN TextDraw App
                case 3:  Dialog_Show(playerid, KPhoneSuperApps, DIALOG_STYLE_LIST, "Green Line OS - Super Apps & Misi",
                    GREEN"1. "WHITE"GLRide & GLEats "GREY"(Ojol & Pesan Makan Resto)\n\
                    "CYAN"2. "WHITE"GLTrade "GREY"(Bursa Saham & Kripto Kota)\n\
                    "YELLOW"3. "WHITE"GLMart / OLX Kota "GREY"(Jual-Beli Escrow 3D)\n\
                    "CYAN"4. "WHITE"Seasonal City Pass & Lencana Profil\n\
                    "GREEN"5. "WHITE"Panduan Warga Baru (Misi Pemula + Bonus)\n\
                    "WHITE"6. Daily Login & Misi Harian", "Buka", "Tutup");
                case 4:  cmd_myveh(playerid);                                                           // MOBIL
                case 5:  Dialog_Show(playerid, KPhoneDoc, DIALOG_STYLE_LIST, "Green Line OS - Dokumen & Tablet", CYAN"1. "WHITE"Profil & Stats Karakter (/stats)\n"CYAN"2. "WHITE"Daftar Lisensi & SIM (/licenses)\n"CYAN"3. "WHITE"Kapasitas Tas & Status VIP (/tas)\n"CYAN"4. "WHITE"Buka Tablet Warga (/tablet)\n"CYAN"5. "WHITE"Tagihan & Pembayaran (/bill)", "Pilih", "Tutup");
                case 6:  Dialog_Show(playerid, KPhoneSOS, DIALOG_STYLE_LIST, "911 Layanan Darurat", LIGHTBLUE"Panggil Polisi (SAPD)\n"RED"Panggil Medis (SAFD)", "Panggil", "Tutup");
                case 7:  CallLocalFunction("KajurPhoneApp_Open", "dd", playerid, KPHONE_SCR_TWITTER);  // TWITTER / X TextDraw App!
                case 8:  CallLocalFunction("KajurPhoneApp_Open", "dd", playerid, KPHONE_SCR_MENU);     // MENU / SETTINGS TextDraw App!
                case 9:  CallLocalFunction("KajurPhoneApp_Open", "dd", playerid, KPHONE_SCR_CALL);     // CALL / DIALER TextDraw App!
                case 10: CallLocalFunction("KajurPhoneApp_Open", "dd", playerid, KPHONE_SCR_WA_LIST);  // WHATSAPP TextDraw App!
                case 11: CallLocalFunction("KajurPhoneApp_Open", "dd", playerid, KPHONE_SCR_CONTACTS); // KONTAK TextDraw App!
            }
            return 1;
        }
    }
    return 0;
}

CMD:hp(playerid, params[])
{
    if (PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || !IsPlayerSpawned(playerid) || PlayerData[playerid][pJailTime])
        return SendErrorMessage(playerid, "Kamu tidak bisa membuka HP sekarang.");

    KajurPhone_Open(playerid, KPHONE_SCR_HOME);
    return 1;
}

CMD:smartphone(playerid, params[])
    return cmd_hp(playerid, params);

CMD:wa(playerid, params[])
{
    if (PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || !IsPlayerSpawned(playerid) || PlayerData[playerid][pJailTime])
        return SendErrorMessage(playerid, "Kamu tidak bisa membuka HP sekarang.");

    KajurPhone_Open(playerid, KPHONE_SCR_WA_LIST);
    return 1;
}

CMD:twitter(playerid, params[])
{
    if (PlayerData[playerid][pHospital] != -1 || PlayerData[playerid][pCuffed] || PlayerData[playerid][pInjured] || !IsPlayerSpawned(playerid) || PlayerData[playerid][pJailTime])
        return SendErrorMessage(playerid, "Kamu tidak bisa membuka HP sekarang.");

    KajurPhone_Open(playerid, KPHONE_SCR_TWITTER);
    return 1;
}

CMD:twit(playerid, params[])
    return cmd_twitter(playerid, params);
