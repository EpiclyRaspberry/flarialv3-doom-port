// ============================================================================
// 27_Finale.as — Episode end finale screens & authentic F_Wipe screen melt
// ============================================================================

int g_finalecount = 0;
string g_finaletext = "";
string g_finaleflat = "FLOOR4_8";

void F_StartFinale() {
    g_gamestate = GS_FINALE;
    g_viewactive = false;
    g_automapactive = false;
    g_finalecount = 0;
    I_SetPalette(0);
    S_ChangeMusic(g_gamemode == GM_COMMERCIAL ? "D_READ_M" : "D_VICTOR", true);

    if (g_gameepisode == 1) {
        g_finaleflat = "FLOOR4_8";
        g_finaletext =
            "ONCE YOU BEAT THE BIG BADASSES AND\n" +
            "CLEAN OUT THE MOON BASE YOU'RE SUPPOSED\n" +
            "TO WIN, AREN'T YOU? AREN'T YOU? WHERE'S\n" +
            "YOUR FAT REWARD AND TICKET HOME? WHAT\n" +
            "THE HELL IS THIS? IT'S NOT SUPPOSED TO\n" +
            "END THIS WAY!\n\n" +
            "IT STINKS LIKE ROTTEN MEAT, BUT LOOKS\n" +
            "LIKE THE LOST DEIMOS BASE. LOOKS LIKE\n" +
            "YOU'RE STUCK ON THE SHORES OF HELL.\n" +
            "THE ONLY WAY OUT IS THROUGH.";
    } else if (g_gameepisode == 2) {
        g_finaleflat = "SFLR6_1";
        g_finaletext =
            "YOU'VE DONE IT! THE HIDEOUS CYBER-\n" +
            "DEMON LORD THAT RULED THE LOST DEIMOS\n" +
            "MOON BASE HAS BEEN SLAIN AND YOU\n" +
            "ARE TRIUMPHANT! BUT ... WHERE ARE\n" +
            "YOU? YOU CLAMBER TO THE EDGE OF THE\n" +
            "MOON AND LOOK DOWN TO SEE THE AWFUL\n" +
            "TRUTH: DEIMOS FLOATS ABOVE HELL ITSELF!";
    } else if (g_gameepisode == 3) {
        g_finaleflat = "MFLR8_4";
        g_finaletext =
            "THE LOATHSOME SPIDERDEMON THAT\n" +
            "MASTERMINDED THE INVASION OF THE MOON\n" +
            "BASES AND CAUSED SO MUCH DEATH HAS HAD\n" +
            "ITS ASS KICKED FOR ALL TIME.\n\n" +
            "A HIDDEN DOORWAY OPENS AND YOU ENTER.\n" +
            "YOU'VE PROVEN TOO TOUGH FOR HELL TO\n" +
            "CONTAIN, AND NOW HELL AT LAST PLAYS\n" +
            "FAIR -- FOR YOU EMERGE FROM THE DOOR\n" +
            "TO SEE THE GREEN FIELDS OF EARTH!";
    } else {
        g_finaleflat = "MFLR8_3";
        g_finaletext =
            "THE SPIDER MASTERMIND MUST HAVE SENT\n" +
            "FORTH ITS LEGIONS OF HELLSPAWN BEFORE\n" +
            "YOUR FINAL CONFRONTATION WITH THAT\n" +
            "TERRIBLE BEAST FROM HELL. BUT YOU\n" +
            "STEPPED FORWARD AND BROUGHT FORTH\n" +
            "ETERNAL DAMNATION AND SUFFERING UPON\n" +
            "THE HORDE AS A TRUE HERO WOULD!";
    }
}

bool F_Responder(DoomEvent@ ev) {
    if (ev.type == EV_KEYDOWN && g_finalecount > 50) {
        D_StartTitle();
        return true;
    }
    return false;
}

void F_Ticker() {
    g_finalecount++;
}

void F_Drawer() {
    const array<uint8>@ flat = R_GetFlatData(R_FlatNumForName(g_finaleflat));
    array<uint8>@ fb = g_screens[0];
    int fbw = g_fbW;
    int fbh = g_fbH;
    for (int y = 0; y < fbh; ++y) {
        int fy = ((y / g_resScale) & 63) << 6;
        int row = y * fbw;
        for (int x = 0; x < fbw; ++x) {
            fb[row + x] = flat[fy | ((x / g_resScale) & 63)];
        }
    }

    int count = (g_finalecount - 10) / 3;
    if (count < 0) count = 0;
    if (uint(count) > g_finaletext.length()) count = int(g_finaletext.length());
    HU_DrawText(10, 10, g_finaletext.substr(0, uint(count)));
}

// ============================================================================
// Authentic DOOM Column Melt Screen Wipe (F_Wipe)
// ============================================================================
bool g_wiping = false;
array<int> g_wipeY(MAX_FB_W, 0);

void F_WipeStart() {
    for (int i = 0; i < g_fbPixels; ++i) g_screens[2][i] = g_screens[0][i];

    g_wipeY[0] = -(M_Random() % 16);
    for (int i = 1; i < SCREENWIDTH; ++i) {
        int r = (M_Random() % 3) - 1;
        g_wipeY[i] = clampInt(g_wipeY[i - 1] + r, -15, 0);
    }
    g_wiping = true;
}

void F_WipeCaptureEnd() {
    for (int i = 0; i < g_fbPixels; ++i) g_screens[3][i] = g_screens[0][i];
}

bool F_WipeTickAndDraw() {
    bool done = true;
    array<uint8>@ dst = g_screens[0];
    array<uint8>@ srcStart = g_screens[2];
    array<uint8>@ srcEnd = g_screens[3];
    int fbw = g_fbW;
    int fbh = g_fbH;
    int sc = g_resScale;

    for (int x = 0; x < SCREENWIDTH; ++x) {
        int y = g_wipeY[x];
        if (y < 0) {
            y++;
            g_wipeY[x] = y;
            done = false;
        } else if (y < SCREENHEIGHT) {
            int dy = (y < 16) ? (y + 1) : 8;
            if (y + dy >= SCREENHEIGHT) dy = SCREENHEIGHT - y;
            y += dy;
            g_wipeY[x] = y;
            done = false;
        }

        int split = (y < 0 ? 0 : (y > SCREENHEIGHT ? SCREENHEIGHT : y)) * sc;
        for (int sx = 0; sx < sc; ++sx) {
            int cx = x * sc + sx;
            for (int row = 0; row < split; ++row) {
                dst[row * fbw + cx] = srcEnd[row * fbw + cx];
            }
            for (int row = split; row < fbh; ++row) {
                dst[row * fbw + cx] = srcStart[(row - split) * fbw + cx];
            }
        }
    }

    if (done) g_wiping = false;
    return done;
}
