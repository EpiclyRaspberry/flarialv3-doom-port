// ============================================================================
// 26_Intermission.as — WI_Stuff: Episode/Map intermission & score tallies
// ============================================================================

int g_wi_state = 0; // 0 = stat count, 1 = wait next
int g_wi_cnt_kills = 0;
int g_wi_cnt_items = 0;
int g_wi_cnt_secret = 0;
int g_wi_cnt_time = 0;
int g_wi_target_kills = 0;
int g_wi_target_items = 0;
int g_wi_target_secret = 0;
int g_wi_target_time = 0;
int g_wi_bcnt = 0;
bool g_wi_accel = false;

void WI_Start(const WBStartStruct &in wbs) {
    g_wi_state = 0;
    g_wi_bcnt = 0;
    g_wi_accel = false;
    g_wi_cnt_kills = 0;
    g_wi_cnt_items = 0;
    g_wi_cnt_secret = 0;
    g_wi_cnt_time = 0;
    g_wi_target_kills = (wbs.skills * 100) / (wbs.maxkills > 0 ? wbs.maxkills : 1);
    g_wi_target_items = (wbs.sitems * 100) / (wbs.maxitems > 0 ? wbs.maxitems : 1);
    g_wi_target_secret = (wbs.ssecret * 100) / (wbs.maxsecret > 0 ? wbs.maxsecret : 1);
    g_wi_target_time = wbs.stime / TICRATE;
    I_SetPalette(0);
    S_ChangeMusic(g_gamemode == GM_COMMERCIAL ? "D_DM2INT" : "D_INTER", true);
}

void WI_Ticker() {
    g_wi_bcnt++;

    bool pressed = ((g_player.cmd.buttons & (BT_ATTACK | BT_USE)) != 0);
    if (pressed && g_wi_bcnt > 15) {
        if (g_wi_state == 0) {
            g_wi_cnt_kills = g_wi_target_kills;
            g_wi_cnt_items = g_wi_target_items;
            g_wi_cnt_secret = g_wi_target_secret;
            g_wi_cnt_time = g_wi_target_time;
            g_wi_state = 1;
            g_wi_bcnt = 0;
        } else {
            G_WorldDone();
        }
        return;
    }

    if (g_wi_state == 0) {
        if (g_wi_cnt_kills < g_wi_target_kills) g_wi_cnt_kills = minInt(g_wi_cnt_kills + 2, g_wi_target_kills);
        else if (g_wi_cnt_items < g_wi_target_items) g_wi_cnt_items = minInt(g_wi_cnt_items + 2, g_wi_target_items);
        else if (g_wi_cnt_secret < g_wi_target_secret) g_wi_cnt_secret = minInt(g_wi_cnt_secret + 2, g_wi_target_secret);
        else if (g_wi_cnt_time < g_wi_target_time) g_wi_cnt_time = minInt(g_wi_cnt_time + 3, g_wi_target_time);
        else { g_wi_state = 1; g_wi_bcnt = 0; }
    }
}

void WI_Drawer() {
    string bg = "INTERPIC";
    if (g_gamemode != GM_COMMERCIAL && g_wminfo.epsd < 3) {
        bg = "WIMAP" + formatInt(g_wminfo.epsd);
    }
    DoomPatch@ bgPatch = V_CachePatchName(bg);
    if (bgPatch !is null) V_DrawPatch(0, 0, 0, bgPatch);
    else V_ClearScreen(0, 0);

    V_DrawPatchName(110, 12, 0, "WIF");

    V_DrawPatchName(50, 50, 0, "WIOSTK");
    HU_DrawText(220, 54, formatInt(g_wi_cnt_kills) + "%");

    V_DrawPatchName(50, 74, 0, "WIOSTI");
    HU_DrawText(220, 78, formatInt(g_wi_cnt_items) + "%");

    V_DrawPatchName(50, 98, 0, "WIOSTS");
    HU_DrawText(220, 102, formatInt(g_wi_cnt_secret) + "%");

    V_DrawPatchName(50, 130, 0, "WITIME");
    int mins = g_wi_cnt_time / 60;
    int secs = g_wi_cnt_time % 60;
    string sStr = secs < 10 ? ("0" + formatInt(secs)) : formatInt(secs);
    HU_DrawText(160, 134, formatInt(mins) + ":" + sStr);

    if (g_wi_state == 1) {
        HU_DrawText(70, 174, "PRESS FIRE OR USE TO CONTINUE");
    }
}
