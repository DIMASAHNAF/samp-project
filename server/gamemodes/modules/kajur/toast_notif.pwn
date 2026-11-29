/*==============================================================================
    Kajur Roleplay - Modern Rounded Multi-Stack Notification System
    (Inspired by HAPPY V2 ACNL notify_functions + Kajur Midnight Glass Theme)
    Developer: hotwill
    Module: modules/kajur/toast_notif.pwn

    Design Highlights:
      - True Rounded-Corner Dark Glass Pill Cards (4x LD_BEAT:chit corner caps
        + dual intersecting LD_SPAC:white fills -> zero boxy sharp edges!)
      - Multi-Stack Notification Queue: Displays up to 4 simultaneous stacked
        notifications vertically without overwriting previous alerts!
      - Circular Icon Medallion (LD_POOL:ball) with handcrafted vector glyphs:
          * TOAST_INFO    (Cyan-Blue): Crisp 'i' vector badge (sound 1139)
          * TOAST_SUCCESS (Emerald):   Two-stroke checkmark   (sound 5203)
          * TOAST_WARNING (Amber):     Crisp '!' vector badge (sound 4203)
          * TOAST_ERROR   (Crimson):   Two-stroke cross 'X'   (sound 1085)
      - Smart Anti-Overlap Layout:
          * Default Right Side (x=492..628, y=114+): cleanly below GTA cash HUD
            and above bottom-right HUD/Speedo
          * Auto-Shifts Left (x=18..154, y=194+) whenever a right-side panel
            (Deal UI, Washing Console, Robbery Minigame, Smartphone) is open!
      - /tognotif: Players can toggle between Modern TextDraw Cards & Chat mode
      - Zero idle PlayerTextDraws (created lazily & destroyed cleanly on expire)
==============================================================================*/

#if defined _KAJUR_TOAST_INCLUDED
    #endinput
#endif
#define _KAJUR_TOAST_INCLUDED

#define TOAST_INFO      0
#define TOAST_SUCCESS   1
#define TOAST_WARNING   2
#define TOAST_ERROR     3

#define KTOAST_MAX_STACK    4
#define KTOAST_TD_COUNT     11
#define KTOAST_CARD_W       134.0
#define KTOAST_CARD_H       42.0
#define KTOAST_GAP_Y        5.0

enum E_KTOAST_ITEM {
    bool:ktActive,
    ktType,
    ktTitle[40],
    ktMsg[160],
    ktExpireTick,
    bool:ktShiftLeft
};

// 0=MainH, 1=MainV, 2..5=4 Corner Chits, 6=Medallion Ball, 7..8=Icon Glyph (2 strokes), 9=Title, 10=Message
static PlayerText:gToastTD[MAX_PLAYERS][KTOAST_MAX_STACK][KTOAST_TD_COUNT];
static gToastSlots[MAX_PLAYERS][KTOAST_MAX_STACK][E_KTOAST_ITEM];
static bool:gToastUseChat[MAX_PLAYERS] = {false, ...};
static gToastLastExplicitTick[MAX_PLAYERS] = {0, ...};
static gToastTickTimer = -1;

// Strip {RRGGBB} tags & unsafe TextDraw chars for clean Modern Toast routing
static KajurToast_CleanMsg(const src[], dest[], maxlen)
{
    new j = 0, len = strlen(src);
    for (new i = 0; i < len && j < maxlen - 1; i++) {
        if (src[i] == '{' && i + 7 < len && src[i + 7] == '}') {
            i += 7;
            continue;
        }
        new c = src[i];
        if (c == '~' || c == '|' || c == '%' || c == '\r' || c == '\n') {
            dest[j++] = ' ';
        } else if (c >= 32 && c <= 126) {
            dest[j++] = c;
        }
    }
    dest[j] = EOS;
    return 1;
}

// ========================= INTERNAL RENDERING =========================

static KajurToast_DestroySlotTD(playerid, slot)
{
    for (new i = 0; i < KTOAST_TD_COUNT; i++) {
        if (gToastTD[playerid][slot][i] != PlayerText:INVALID_TEXT_DRAW) {
            PlayerTextDrawDestroy(playerid, gToastTD[playerid][slot][i]);
            gToastTD[playerid][slot][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    return 1;
}

static KajurToast_DestroyAll(playerid)
{
    for (new s = 0; s < KTOAST_MAX_STACK; s++) {
        KajurToast_DestroySlotTD(playerid, s);
        gToastSlots[playerid][s][ktActive] = false;
        gToastSlots[playerid][s][ktTitle][0] = EOS;
        gToastSlots[playerid][s][ktMsg][0] = EOS;
        gToastSlots[playerid][s][ktExpireTick] = 0;
    }
    return 1;
}

static KajurToast_RenderSlot(playerid, slot)
{
    KajurToast_DestroySlotTD(playerid, slot);
    if (!gToastSlots[playerid][slot][ktActive])
        return 0;

    new type = gToastSlots[playerid][slot][ktType];
    new bool:shiftLeft = gToastSlots[playerid][slot][ktShiftLeft];

    // Right edge (x=492..626, y=170+) BELOW the compact Role/Cash/Bank HUD; shifts Left (x=18..152, y=194+) if right-side UI is open!
    new Float:bx = shiftLeft ? 18.0 : 492.0;
    new Float:by = (shiftLeft ? 194.0 : 170.0) + (float(slot) * (KTOAST_CARD_H + KTOAST_GAP_Y));

    // Green Line Midnight-Emerald pill color (rounded dark emerald glass + Neon Stabilo accent)
    new cardCol = 0x07120BE8;
    new accentCol;
    switch (type) {
        case TOAST_SUCCESS: accentCol = 0x22C55EFF; // Emerald
        case TOAST_WARNING: accentCol = 0xF59E0BFF; // Amber Gold
        case TOAST_ERROR:   accentCol = 0xDC2626FF; // Crimson Red
        default:            accentCol = 0x39FF14FF; // Neon Stabilo Green
    }

    // --- 6-Part True Rounded-Corner Card (radius 6px: 12x12 corner chits + overlapping rects) ---
    // [0] Full-width horizontal core (bx, by+6, W, H-12)
    gToastTD[playerid][slot][0] = CreatePlayerTextDraw(playerid, bx, by + 6.0, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][0], 4);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][0], KTOAST_CARD_W, KTOAST_CARD_H - 12.0);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][0], cardCol);
    PlayerTextDrawSetSelectable(playerid, gToastTD[playerid][slot][0], 0);

    // [1] Full-height vertical core (bx+6, by, W-12, H)
    gToastTD[playerid][slot][1] = CreatePlayerTextDraw(playerid, bx + 6.0, by, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][1], 4);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][1], KTOAST_CARD_W - 12.0, KTOAST_CARD_H);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][1], cardCol);
    PlayerTextDrawSetSelectable(playerid, gToastTD[playerid][slot][1], 0);

    // [2] Top-Left Rounded Corner
    gToastTD[playerid][slot][2] = CreatePlayerTextDraw(playerid, bx - 1.5, by - 1.5, "LD_BEAT:chit");
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][2], 4);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][2], 14.0, 14.0);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][2], cardCol);
    PlayerTextDrawSetSelectable(playerid, gToastTD[playerid][slot][2], 0);

    // [3] Top-Right Rounded Corner
    gToastTD[playerid][slot][3] = CreatePlayerTextDraw(playerid, bx + KTOAST_CARD_W - 12.5, by - 1.5, "LD_BEAT:chit");
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][3], 4);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][3], 14.0, 14.0);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][3], cardCol);
    PlayerTextDrawSetSelectable(playerid, gToastTD[playerid][slot][3], 0);

    // [4] Bottom-Right Rounded Corner
    gToastTD[playerid][slot][4] = CreatePlayerTextDraw(playerid, bx + KTOAST_CARD_W - 12.5, by + KTOAST_CARD_H - 12.5, "LD_BEAT:chit");
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][4], 4);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][4], 14.0, 14.0);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][4], cardCol);
    PlayerTextDrawSetSelectable(playerid, gToastTD[playerid][slot][4], 0);

    // [5] Bottom-Left Rounded Corner
    gToastTD[playerid][slot][5] = CreatePlayerTextDraw(playerid, bx - 1.5, by + KTOAST_CARD_H - 12.5, "LD_BEAT:chit");
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][5], 4);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][5], 14.0, 14.0);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][5], cardCol);
    PlayerTextDrawSetSelectable(playerid, gToastTD[playerid][slot][5], 0);

    // [6] Circular Icon Medallion (HAPPY signature LD_POOL:ball!)
    gToastTD[playerid][slot][6] = CreatePlayerTextDraw(playerid, bx + 5.0, by + 5.5, "LD_POOL:ball");
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][6], 4);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][6], 15.0, 15.0);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][6], accentCol);
    PlayerTextDrawSetSelectable(playerid, gToastTD[playerid][slot][6], 0);

    // [7] & [8] Two-Stroke Handcrafted Vector Icon inside Medallion (HAPPY style!)
    switch (type) {
        case TOAST_SUCCESS: {
            // Checkmark right stroke
            gToastTD[playerid][slot][7] = CreatePlayerTextDraw(playerid, bx + 11.0, by + 5.5, "/");
            PlayerTextDrawFont(playerid, gToastTD[playerid][slot][7], 1);
            PlayerTextDrawLetterSize(playerid, gToastTD[playerid][slot][7], 0.34, 0.94);
            PlayerTextDrawAlignment(playerid, gToastTD[playerid][slot][7], 1);
            PlayerTextDrawColor(playerid, gToastTD[playerid][slot][7], 0xFFFFFFFF);
            PlayerTextDrawSetOutline(playerid, gToastTD[playerid][slot][7], 0);
            PlayerTextDrawSetShadow(playerid, gToastTD[playerid][slot][7], 0);
            PlayerTextDrawSetProportional(playerid, gToastTD[playerid][slot][7], 1);

            // Checkmark short left tick (mirrored negative width!)
            gToastTD[playerid][slot][8] = CreatePlayerTextDraw(playerid, bx + 13.0, by + 10.2, "/");
            PlayerTextDrawFont(playerid, gToastTD[playerid][slot][8], 1);
            PlayerTextDrawLetterSize(playerid, gToastTD[playerid][slot][8], -0.26, 0.46);
            PlayerTextDrawAlignment(playerid, gToastTD[playerid][slot][8], 1);
            PlayerTextDrawColor(playerid, gToastTD[playerid][slot][8], 0xFFFFFFFF);
            PlayerTextDrawSetOutline(playerid, gToastTD[playerid][slot][8], 0);
            PlayerTextDrawSetShadow(playerid, gToastTD[playerid][slot][8], 0);
            PlayerTextDrawSetProportional(playerid, gToastTD[playerid][slot][8], 1);
        }
        case TOAST_ERROR: {
            // Cross X stroke 1
            gToastTD[playerid][slot][7] = CreatePlayerTextDraw(playerid, bx + 8.5, by + 6.5, "/");
            PlayerTextDrawFont(playerid, gToastTD[playerid][slot][7], 1);
            PlayerTextDrawLetterSize(playerid, gToastTD[playerid][slot][7], 0.37, 0.78);
            PlayerTextDrawAlignment(playerid, gToastTD[playerid][slot][7], 1);
            PlayerTextDrawColor(playerid, gToastTD[playerid][slot][7], 0xFFFFFFFF);
            PlayerTextDrawSetOutline(playerid, gToastTD[playerid][slot][7], 0);
            PlayerTextDrawSetShadow(playerid, gToastTD[playerid][slot][7], 0);
            PlayerTextDrawSetProportional(playerid, gToastTD[playerid][slot][7], 1);

            // Cross X stroke 2 (mirrored negative width!)
            gToastTD[playerid][slot][8] = CreatePlayerTextDraw(playerid, bx + 14.5, by + 6.5, "/");
            PlayerTextDrawFont(playerid, gToastTD[playerid][slot][8], 1);
            PlayerTextDrawLetterSize(playerid, gToastTD[playerid][slot][8], -0.40, 0.78);
            PlayerTextDrawAlignment(playerid, gToastTD[playerid][slot][8], 1);
            PlayerTextDrawColor(playerid, gToastTD[playerid][slot][8], 0xFFFFFFFF);
            PlayerTextDrawSetOutline(playerid, gToastTD[playerid][slot][8], 0);
            PlayerTextDrawSetShadow(playerid, gToastTD[playerid][slot][8], 0);
            PlayerTextDrawSetProportional(playerid, gToastTD[playerid][slot][8], 1);
        }
        case TOAST_WARNING: {
            // Exclamation vertical stem
            gToastTD[playerid][slot][7] = CreatePlayerTextDraw(playerid, bx + 11.7, by + 7.5, "LD_SPAC:white");
            PlayerTextDrawFont(playerid, gToastTD[playerid][slot][7], 4);
            PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][7], 1.6, 6.2);
            PlayerTextDrawColor(playerid, gToastTD[playerid][slot][7], 0xFFFFFFFF);

            // Exclamation bottom dot
            gToastTD[playerid][slot][8] = CreatePlayerTextDraw(playerid, bx + 11.0, by + 14.8, "LD_BEAT:chit");
            PlayerTextDrawFont(playerid, gToastTD[playerid][slot][8], 4);
            PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][8], 3.0, 3.0);
            PlayerTextDrawColor(playerid, gToastTD[playerid][slot][8], 0xFFFFFFFF);
        }
        default: { // TOAST_INFO
            // Info top dot
            gToastTD[playerid][slot][7] = CreatePlayerTextDraw(playerid, bx + 11.0, by + 7.2, "LD_BEAT:chit");
            PlayerTextDrawFont(playerid, gToastTD[playerid][slot][7], 4);
            PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][7], 3.0, 3.0);
            PlayerTextDrawColor(playerid, gToastTD[playerid][slot][7], 0xFFFFFFFF);

            // Info vertical stem
            gToastTD[playerid][slot][8] = CreatePlayerTextDraw(playerid, bx + 11.7, by + 11.2, "LD_SPAC:white");
            PlayerTextDrawFont(playerid, gToastTD[playerid][slot][8], 4);
            PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][8], 1.6, 6.2);
            PlayerTextDrawColor(playerid, gToastTD[playerid][slot][8], 0xFFFFFFFF);
        }
    }

    // [9] Crisp Colored Title Header (bounded to card right edge)
    gToastTD[playerid][slot][9] = CreatePlayerTextDraw(playerid, bx + 23.0, by + 5.0, gToastSlots[playerid][slot][ktTitle]);
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][9], 2);
    PlayerTextDrawLetterSize(playerid, gToastTD[playerid][slot][9], 0.140, 0.72);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][9], bx + KTOAST_CARD_W - 5.0, 0.0);
    PlayerTextDrawAlignment(playerid, gToastTD[playerid][slot][9], 1);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][9], accentCol);
    PlayerTextDrawSetOutline(playerid, gToastTD[playerid][slot][9], 0);
    PlayerTextDrawSetShadow(playerid, gToastTD[playerid][slot][9], 0);
    PlayerTextDrawSetProportional(playerid, gToastTD[playerid][slot][9], 1);

    // [10] Clean White Body Message (strict wrap inside bx+23 .. bx+129)
    gToastTD[playerid][slot][10] = CreatePlayerTextDraw(playerid, bx + 23.0, by + 15.0, gToastSlots[playerid][slot][ktMsg]);
    PlayerTextDrawFont(playerid, gToastTD[playerid][slot][10], 1);
    PlayerTextDrawLetterSize(playerid, gToastTD[playerid][slot][10], 0.132, 0.74);
    PlayerTextDrawTextSize(playerid, gToastTD[playerid][slot][10], bx + KTOAST_CARD_W - 5.0, 0.0);
    PlayerTextDrawAlignment(playerid, gToastTD[playerid][slot][10], 1);
    PlayerTextDrawColor(playerid, gToastTD[playerid][slot][10], 0xF1F5F9FF);
    PlayerTextDrawSetOutline(playerid, gToastTD[playerid][slot][10], 0);
    PlayerTextDrawSetShadow(playerid, gToastTD[playerid][slot][10], 0);
    PlayerTextDrawSetProportional(playerid, gToastTD[playerid][slot][10], 1);

    for (new i = 0; i < KTOAST_TD_COUNT; i++) {
        PlayerTextDrawShow(playerid, gToastTD[playerid][slot][i]);
    }
    return 1;
}

static KajurToast_CompactAndRender(playerid)
{
    // Compact active slots upward (0..3) cleanly with zero gaps
    new writeIdx = 0;
    for (new r = 0; r < KTOAST_MAX_STACK; r++) {
        if (gToastSlots[playerid][r][ktActive]) {
            if (writeIdx != r) {
                gToastSlots[playerid][writeIdx] = gToastSlots[playerid][r];
                gToastSlots[playerid][r][ktActive] = false;
            }
            writeIdx++;
        }
    }
    for (new s = 0; s < KTOAST_MAX_STACK; s++) {
        if (gToastSlots[playerid][s][ktActive]) {
            KajurToast_RenderSlot(playerid, s);
        } else {
            KajurToast_DestroySlotTD(playerid, s);
        }
    }
    return 1;
}

// ========================= PUBLIC API =========================

stock ShowKajurToast(playerid, type, const title[], const message[], duration = 4500, bool:playSound = true)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    // Optional Chat-Only Mode (/tognotif)
    if (gToastUseChat[playerid]) {
        switch (type) {
            case TOAST_SUCCESS: SendClientMessageEx(playerid, X11_LIGHTGREEN, "[%s] "WHITE"%s", title, message);
            case TOAST_WARNING: SendClientMessageEx(playerid, X11_YELLOW_2, "[%s] "WHITE"%s", title, message);
            case TOAST_ERROR:   SendClientMessageEx(playerid, X11_TOMATO_1, "[%s] "WHITE"%s", title, message);
            default:            SendClientMessageEx(playerid, X11_LIGHTBLUE, "[%s] "WHITE"%s", title, message);
        }
        return 1;
    }

    if (duration < 1800) duration = 1800;
    if (duration > 12000) duration = 12000;

    new bool:shiftLeft = (g_KajurDealerUIOpen[playerid] || g_KajurWashUIOpen[playerid] || g_KajurRobUIOpen[playerid] || g_KajurPhoneOpen[playerid] || CallLocalFunction("GLRadioHT_IsOpen", "d", playerid));

    // Shift existing stack down (slot 2->3, 1->2, 0->1) so newest alert always lands cleanly at slot 0!
    for (new s = KTOAST_MAX_STACK - 1; s > 0; s--) {
        gToastSlots[playerid][s] = gToastSlots[playerid][s - 1];
        if (gToastSlots[playerid][s][ktActive]) {
            gToastSlots[playerid][s][ktShiftLeft] = shiftLeft;
        }
    }

    gToastSlots[playerid][0][ktActive] = true;
    gToastSlots[playerid][0][ktType] = type;
    format(gToastSlots[playerid][0][ktTitle], 40, "%s", title);
    format(gToastSlots[playerid][0][ktMsg], 160, "%s", message);
    gToastSlots[playerid][0][ktExpireTick] = GetTickCount() + duration;
    gToastSlots[playerid][0][ktShiftLeft] = shiftLeft;
    gToastLastExplicitTick[playerid] = GetTickCount();

    for (new s = 0; s < KTOAST_MAX_STACK; s++) {
        if (gToastSlots[playerid][s][ktActive]) {
            KajurToast_RenderSlot(playerid, s);
        } else {
            KajurToast_DestroySlotTD(playerid, s);
        }
    }

    if (playSound) {
        switch (type) {
            case TOAST_SUCCESS: PlayerPlaySound(playerid, 5203, 0.0, 0.0, 0.0);
            case TOAST_WARNING: PlayerPlaySound(playerid, 4203, 0.0, 0.0, 0.0);
            case TOAST_ERROR:   PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
            default:            PlayerPlaySound(playerid, 1139, 0.0, 0.0, 0.0);
        }
    }
    return 1;
}

stock ShowKajurToastAll(type, const title[], const message[], duration = 4500, bool:playSound = true)
{
    foreach (new i : Player) {
        if (IsPlayerConnected(i)) {
            ShowKajurToast(i, type, title, message, duration, playSound);
        }
    }
    return 1;
}

forward KajurToast_Show(playerid, type, const title[], const message[], duration);
public KajurToast_Show(playerid, type, const title[], const message[], duration)
{
    return ShowKajurToast(playerid, type, title, message, duration, true);
}

// Global Command Alert -> Modern Toast Router (keeps RP/IC/Radio/Admin/Summary in Chatbox!)
// Returns 1 if handled as Modern Toast, 0 if it should remain in Chatbox.
forward KajurToast_RouteChatAlert(playerid, color, const rawMsg[]);
public KajurToast_RouteChatAlert(playerid, color, const rawMsg[])
{
    if (!IsPlayerConnected(playerid) || gToastUseChat[playerid])
        return 0;

    new len = strlen(rawMsg);
    if (len < 4) return 0;

    // Keep detailed multi-line lists, headers & summaries cleanly in Chatbox
    if (strfind(rawMsg, "===", false) != -1 || strfind(rawMsg, "___", false) != -1 || strfind(rawMsg, "  - ", false) != -1)
        return 0;

    new clean[160];

    // 1. ERROR: ... -> Red Modern Toast!
    if (!strcmp(rawMsg, "ERROR: ", false, 7)) {
        KajurToast_CleanMsg(rawMsg[7], clean, sizeof(clean));
        ShowKajurToast(playerid, TOAST_ERROR, "ERROR", clean, 4500, true);
        return 1;
    }

    // 2. USAGE: ... -> Amber Modern Toast!
    if (!strcmp(rawMsg, "USAGE: ", false, 7)) {
        KajurToast_CleanMsg(rawMsg[7], clean, sizeof(clean));
        ShowKajurToast(playerid, TOAST_WARNING, "FORMAT CMD", clean, 4500, true);
        return 1;
    }

    // 3. SERVER: ... -> Cyan Modern Toast (skip if explicit Kajur Toast already fired this tick!)
    if (!strcmp(rawMsg, "SERVER: ", false, 8)) {
        if (strfind(rawMsg, "[TAGIHAN", false) != -1) return 0; // Keep invoice receipt in chat log
        KajurToast_CleanMsg(rawMsg[8], clean, sizeof(clean));
        if (strlen(clean) > 120) return 0; // Very long info stays in chatbox
        if (GetTickCount() - gToastLastExplicitTick[playerid] < 120) return 1; // Deduplicate echo
        ShowKajurToast(playerid, TOAST_INFO, "INFO KOTA", clean, 4500, true);
        return 1;
    }

    // 4. SendCustomMessage ("TAG: ...") where color == X11_LIGHTBLUE
    if (color == X11_LIGHTBLUE) {
        new colon = strfind(rawMsg, ": ", false);
        if (colon >= 2 && colon <= 18) {
            // Verify prefix is clean uppercase/tag (not IC dialogue or [OPERATOR])
            new bool:isTag = true;
            for (new i = 0; i < colon; i++) {
                new c = rawMsg[i];
                if (!((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == ' ' || c == '_' || c == '-')) {
                    isTag = false;
                    break;
                }
            }
            if (isTag) {
                new tag[24];
                strmid(tag, rawMsg, 0, colon);
                // Keep PM/Admin/OOC/Radio tags in chatbox
                if (!strcmp(tag, "ADMIN", true) || !strcmp(tag, "PM", true) || !strcmp(tag, "RADIO", true))
                    return 0;

                KajurToast_CleanMsg(rawMsg[colon + 2], clean, sizeof(clean));
                if (strlen(clean) > 120) return 0;
                if (GetTickCount() - gToastLastExplicitTick[playerid] < 120) return 1;
                ShowKajurToast(playerid, TOAST_INFO, tag, clean, 4500, true);
                return 1;
            }
        }
    }
    return 0;
}

// Smooth 250ms auto-expiry & upward stack compaction
forward KajurToast_UpdateTick();
public KajurToast_UpdateTick()
{
    new now = GetTickCount();
    foreach (new p : Player) {
        new bool:changed = false;
        for (new s = 0; s < KTOAST_MAX_STACK; s++) {
            if (!gToastSlots[p][s][ktActive]) continue;
            if ((now - gToastSlots[p][s][ktExpireTick]) >= 0) {
                gToastSlots[p][s][ktActive] = false;
                changed = true;
            }
        }
        if (changed) {
            KajurToast_CompactAndRender(p);
        }
    }
    return 1;
}

// ========================= HOOKS & COMMANDS =========================

#include <YSI/y_hooks>

hook OnGameModeInitEx()
{
    if (gToastTickTimer != -1) KillTimer(gToastTickTimer);
    gToastTickTimer = SetTimer("KajurToast_UpdateTick", 250, true);
    print("[Green Line Module] Modern Rounded Multi-Stack Notification System loaded.");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    gToastUseChat[playerid] = false;
    for (new s = 0; s < KTOAST_MAX_STACK; s++) {
        gToastSlots[playerid][s][ktActive] = false;
        for (new i = 0; i < KTOAST_TD_COUNT; i++) {
            gToastTD[playerid][s][i] = PlayerText:INVALID_TEXT_DRAW;
        }
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    KajurToast_DestroyAll(playerid);
    return 1;
}

CMD:tognotif(playerid, params[])
{
    gToastUseChat[playerid] = !gToastUseChat[playerid];
    if (gToastUseChat[playerid]) {
        KajurToast_DestroyAll(playerid);
        SendServerMessage(playerid, "Gaya notifikasi diubah ke mode "YELLOW"Chat Klasik"WHITE". Ketik /tognotif lagi untuk kembali ke Kartu Rounded.");
    } else {
        ShowKajurToast(playerid, TOAST_SUCCESS, "NOTIFIKASI MODERN", "Gaya notifikasi Kartu Rounded aktif kembali!", 3800);
    }
    return 1;
}

CMD:testnotif(playerid, params[])
{
    if (CheckAdmin(playerid, 1)) return PermissionError(playerid);
    ShowKajurToast(playerid, TOAST_INFO, "INFO SERVER", "Notifikasi informasi warna cyan aktif.", 5500);
    ShowKajurToast(playerid, TOAST_SUCCESS, "TRANSAKSI SUKSES", "Berhasil menerima pembayaran +$1,250.", 6000);
    ShowKajurToast(playerid, TOAST_WARNING, "PERINGATAN", "Stok bahan hampir habis, cek tas kamu.", 6500);
    ShowKajurToast(playerid, TOAST_ERROR, "AKSES DITOLAK", "Dilarang melakukan aksi ilegal di Greenzone!", 7000);
    return 1;
}
