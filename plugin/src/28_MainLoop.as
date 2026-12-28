// ============================================================================
// 28_MainLoop.as — D_Main, attract loop, event queue, 35 Hz scheduler
// ============================================================================

const int MAXEVENTS = 64;
array<DoomEvent> g_events(MAXEVENTS);
int g_eventhead = 0;
int g_eventtail = 0;

int g_demosequence = -1;
int g_pagetic = 0;
string g_pagename = "TITLEPIC";

double g_doomNextTicTime = 0.0;

void D_PostEvent(int type, int data1, int data2 = 0, int data3 = 0) {
    g_events[g_eventhead].type = type;
    g_events[g_eventhead].data1 = data1;
    g_events[g_eventhead].data2 = data2;
    g_events[g_eventhead].data3 = data3;
    g_eventhead = (g_eventhead + 1) & (MAXEVENTS - 1);
}

void D_ProcessEvents() {
    while (g_eventtail != g_eventhead) {
        DoomEvent@ ev = g_events[g_eventtail];
        g_eventtail = (g_eventtail + 1) & (MAXEVENTS - 1);
        if (M_Responder(ev)) continue;
        G_Responder(ev);
    }
}

void D_PageTicker() {
    g_pagetic--;
    if (g_pagetic < 0) g_advancedemo = true;
}

void D_PageDrawer() {
    DoomPatch@ p = V_CachePatchName(g_pagename);
    if (p !is null) V_DrawPatch(0, 0, 0, p);
    else V_ClearScreen(0, 0);
}

void D_DoAdvanceDemo() {
    g_player.playerstate = PST_LIVE;
    g_advancedemo = false;
    g_usergame = false;
    g_paused = false;
    g_gameaction = GA_NOTHING;
    g_demoplayback = false;
    I_SetPalette(0);

    int maxSeq = (g_gamemode == GM_RETAIL) ? 7 : 6;
    g_demosequence = (g_demosequence + 1) % maxSeq;

    if (g_demosequence == 0) {
        g_pagetic = (g_gamemode == GM_COMMERCIAL) ? (TICRATE * 11) : 170;
        g_gamestate = GS_DEMOSCREEN;
        g_pagename = "TITLEPIC";
        S_ChangeMusic(g_gamemode == GM_COMMERCIAL ? "D_DM2TTL" : "D_INTRO", false);
    } else if (g_demosequence == 1) {
        G_DeferedPlayDemo("DEMO1");
    } else if (g_demosequence == 2) {
        g_pagetic = 200;
        g_gamestate = GS_DEMOSCREEN;
        g_pagename = "CREDIT";
    } else if (g_demosequence == 3) {
        G_DeferedPlayDemo("DEMO2");
    } else if (g_demosequence == 4) {
        g_gamestate = GS_DEMOSCREEN;
        g_pagetic = 200;
        if (g_gamemode == GM_COMMERCIAL) g_pagename = "TITLEPIC";
        else if (g_gamemode == GM_RETAIL) g_pagename = "CREDIT";
        else g_pagename = "HELP2";
    } else if (g_demosequence == 5) {
        G_DeferedPlayDemo("DEMO3");
    } else {
        G_DeferedPlayDemo("DEMO4");
    }
}

void D_StartTitle() {
    g_gameaction = GA_NOTHING;
    g_demosequence = -1;
    g_advancedemo = true;
    g_demoplayback = false;
    g_usergame = false;
    g_viewactive = false;
    I_SetPalette(0);
}

void D_Display() {
    if (g_wiping) {
        F_WipeTickAndDraw();
        M_Drawer();
        g_blitDirty = true;
        return;
    }

    bool wipe = (g_gamestate != g_wipegamestate);
    if (wipe) {
        if (R_IsGpuMode()) g_wipegamestate = g_gamestate;
        else F_WipeStart();
    }

    if (g_gamestate == GS_LEVEL) {
        if (g_automapactive) {
            AM_Drawer();
        } else if (!R_IsGpuMode() || g_menuactive) {
            R_RenderPlayerView(g_player);
        }
        ST_Drawer(g_screenblocks >= 11);
        HU_Drawer();
    } else if (g_gamestate == GS_INTERMISSION) {
        WI_Drawer();
    } else if (g_gamestate == GS_FINALE) {
        F_Drawer();
    } else if (g_gamestate == GS_DEMOSCREEN) {
        D_PageDrawer();
    }

    if (wipe) {
        g_wipegamestate = g_gamestate;
        F_WipeCaptureEnd();
        F_WipeTickAndDraw();
    }

    M_Drawer();
    g_blitDirty = true;
}

bool D_DoomInit() {
    g_doomFatalError = "";
    g_doomQuitRequested = false;

    InitInfoTables();
    M_InitTables();
    if (!W_InitWad()) return false;

    V_Init();
    R_Init();
    P_InitPicAnims();
    P_InitSwitchList();
    ST_Init();
    HU_Init();
    M_Init();

    g_eventhead = 0;
    g_eventtail = 0;
    g_gametic = 0;
    g_wiping = false;
    g_wipegamestate = GS_DEMOSCREEN;
    D_StartTitle();
    D_DoAdvanceDemo();
    D_Display();

    g_doomNextTicTime = monotonicSeconds();
    g_doomInitialized = true;
    g_doomRunning = true;
    return true;
}

void D_DoomStepFrame() {
    if (!g_doomInitialized || !g_doomRunning) return;

    double now = monotonicSeconds();
    const double ticStep = 1.0 / double(TICRATE);

    // Clamp if paused/stalled for a long time so we never death-spiral
    if (now - g_doomNextTicTime > 0.25) {
        g_doomNextTicTime = now;
    }

    int ranTics = 0;
    const int maxTicsPerFrame = 2;

    while (now >= g_doomNextTicTime && ranTics < maxTicsPerFrame) {
        g_doomNextTicTime += ticStep;
        ranTics++;

        D_ProcessEvents();
        if (g_advancedemo) D_DoAdvanceDemo();
        M_Ticker();
        if (!g_wiping) {
            G_Ticker();
        }
        g_gametic++;
    }

    if (ranTics > 0) {
        D_Display();
    }
}
