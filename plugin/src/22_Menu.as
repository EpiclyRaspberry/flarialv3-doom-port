// ============================================================================
// 22_Menu.as — Authentic DOOM interactive menu + classic cheat codes
// ============================================================================

const int LINEHEIGHT = 16;

enum MenuPage {
    MENU_MAIN = 0,
    MENU_EPISODE = 1,
    MENU_SKILL = 2,
    MENU_OPTIONS = 3,
    MENU_LOAD = 4,
    MENU_SAVE = 5,
    MENU_READ1 = 6
}

int g_menuPage = MENU_MAIN;
int g_menuItem = 0;
int g_menuEpisode = 1;
int g_skullAnimCounter = 10;
int g_whichSkull = 0;

string g_cheatBuf = "";

void M_Init() {
    g_menuactive = false;
    g_menuPage = MENU_MAIN;
    g_menuItem = 0;
}

void M_StartControlPanel() {
    if (g_menuactive) return;
    g_menuactive = true;
    g_menuPage = MENU_MAIN;
    g_menuItem = 0;
    S_StartSoundRaw("DSSWTCHN", 127, 128);
}

void M_ClearMenus() {
    if (g_menuactive) S_StartSoundRaw("DSSWTCHX", 127, 128);
    g_menuactive = false;
}

int M_CurrentPageCount() {
    if (g_menuPage == MENU_MAIN) return 6;
    if (g_menuPage == MENU_EPISODE) return (g_gamemode == GM_RETAIL) ? 4 : 3;
    if (g_menuPage == MENU_SKILL) return 5;
    if (g_menuPage == MENU_OPTIONS) return 4;
    if (g_menuPage == MENU_LOAD || g_menuPage == MENU_SAVE) return 6;
    return 1;
}

void M_Ticker() {
    g_skullAnimCounter--;
    if (g_skullAnimCounter <= 0) {
        g_whichSkull ^= 1;
        g_skullAnimCounter = 8;
    }
}

void M_HandleSelect() {
    if (g_menuPage == MENU_MAIN) {
        if (g_menuItem == 0) {
            if (g_gamemode == GM_COMMERCIAL) { g_menuPage = MENU_SKILL; g_menuItem = 2; }
            else { g_menuPage = MENU_EPISODE; g_menuItem = 0; }
        } else if (g_menuItem == 1) {
            g_menuPage = MENU_OPTIONS; g_menuItem = 0;
        } else if (g_menuItem == 2) {
            g_menuPage = MENU_LOAD; g_menuItem = 0;
        } else if (g_menuItem == 3) {
            if (g_usergame && g_gamestate == GS_LEVEL) { g_menuPage = MENU_SAVE; g_menuItem = 0; }
        } else if (g_menuItem == 4) {
            g_menuPage = MENU_READ1; g_menuItem = 0;
        } else if (g_menuItem == 5) {
            // Cleanly stop DOOM without crashing/exiting Minecraft!
            M_ClearMenus();
            g_doomQuitRequested = true;
        }
    } else if (g_menuPage == MENU_EPISODE) {
        g_menuEpisode = g_menuItem + 1;
        if (g_gamemode == GM_SHAREWARE && g_menuEpisode > 1) g_menuEpisode = 1;
        g_menuPage = MENU_SKILL;
        g_menuItem = 2; // Hurt Me Plenty default
    } else if (g_menuPage == MENU_SKILL) {
        G_DeferedInitNew(Skill(g_menuItem), g_menuEpisode, 1);
        M_ClearMenus();
    } else if (g_menuPage == MENU_OPTIONS) {
        if (g_menuItem == 0) {
            // End game -> return to title
            M_ClearMenus();
            D_StartTitle();
        } else if (g_menuItem == 1) {
            // Cycle detail mode (includes hi-res 2x/3x/4x + GPU 3D modes)
            int next = (int(g_detailMode) + 1) % 8;
            g_detailMode = DoomDetailMode(next);
            R_SetViewSize(g_screenblocks);
        } else if (g_menuItem == 2) {
            // Screen size cycle
            g_screenblocks = (g_screenblocks >= 11) ? 8 : (g_screenblocks + 1);
            R_SetViewSize(g_screenblocks);
        } else if (g_menuItem == 3) {
            // Gamma cycle
            V_UpdateGamma((g_usegamma + 1) % 5);
        }
    } else if (g_menuPage == MENU_LOAD) {
        G_LoadGame(g_menuItem);
        M_ClearMenus();
    } else if (g_menuPage == MENU_SAVE) {
        G_SaveGame(g_menuItem, P_GetMapLumpName(g_gameepisode, g_gamemap));
        M_ClearMenus();
    } else if (g_menuPage == MENU_READ1) {
        g_menuPage = MENU_MAIN;
        g_menuItem = 0;
    }
}

void M_CheckCheatChar(int ch) {
    if (g_gamestate != GS_LEVEL || g_demoplayback) return;
    if (ch < 48 || ch > 122) return;
    if (ch >= 65 && ch <= 90) ch += 32; // lowercase

    string c = " ";
    c[0] = uint8(ch);
    g_cheatBuf += c;
    if (g_cheatBuf.length() > 16) {
        g_cheatBuf = g_cheatBuf.substr(g_cheatBuf.length() - 16);
    }

    if (g_cheatBuf.findLast("iddqd") == int(g_cheatBuf.length()) - 5) {
        g_player.cheats ^= CF_GODMODE;
        if ((g_player.cheats & CF_GODMODE) != 0) {
            g_player.health = 100;
            if (g_player.mo !is null) g_player.mo.health = 100;
            g_player.message = "Degreelessness Mode On";
        } else {
            g_player.message = "Degreelessness Mode Off";
        }
    } else if (g_cheatBuf.findLast("idkfa") == int(g_cheatBuf.length()) - 5) {
        g_player.armorpoints = 200;
        g_player.armortype = 2;
        for (int i = 0; i < NUMWEAPONS; ++i) g_player.weaponowned[i] = true;
        for (int i = 0; i < NUMAMMO; ++i) g_player.ammo[i] = g_player.maxammo[i];
        for (int i = 0; i < NUMCARDS; ++i) g_player.cards[i] = true;
        g_player.message = "Very Happy Ammo Added";
    } else if (g_cheatBuf.findLast("idfa") == int(g_cheatBuf.length()) - 4) {
        g_player.armorpoints = 200;
        g_player.armortype = 2;
        for (int i = 0; i < NUMWEAPONS; ++i) g_player.weaponowned[i] = true;
        for (int i = 0; i < NUMAMMO; ++i) g_player.ammo[i] = g_player.maxammo[i];
        g_player.message = "Ammo (no keys) Added";
    } else if (g_cheatBuf.findLast("idclip") == int(g_cheatBuf.length()) - 6 ||
               g_cheatBuf.findLast("idspispopd") == int(g_cheatBuf.length()) - 10) {
        g_player.cheats ^= CF_NOCLIP;
        g_player.message = ((g_player.cheats & CF_NOCLIP) != 0) ? "No Clipping Mode ON" : "No Clipping Mode OFF";
    } else if (g_cheatBuf.findLast("idchoppers") == int(g_cheatBuf.length()) - 10) {
        g_player.weaponowned[WP_CHAINSAW] = true;
        g_player.message = "... doesn't suck - GM";
    } else if (g_cheatBuf.findLast("iddt") == int(g_cheatBuf.length()) - 4) {
        g_am_cheating = (g_am_cheating + 1) % 3;
    } else if (g_cheatBuf.length() >= 8) {
        int pos = g_cheatBuf.findLast("idclev");
        if (pos == int(g_cheatBuf.length()) - 8) {
            int d1 = int(g_cheatBuf[uint(pos + 6)]) - 48;
            int d2 = int(g_cheatBuf[uint(pos + 7)]) - 48;
            if (d1 >= 0 && d1 <= 9 && d2 >= 0 && d2 <= 9) {
                if (g_gamemode == GM_COMMERCIAL) {
                    int m = d1 * 10 + d2;
                    if (m >= 1 && m <= 32) {
                        G_DeferedInitNew(g_gameskill, 1, m);
                        g_player.message = "Changing Level...";
                    }
                } else {
                    if (d1 >= 1 && d1 <= 4 && d2 >= 1 && d2 <= 9) {
                        G_DeferedInitNew(g_gameskill, d1, d2);
                        g_player.message = "Changing Level...";
                    }
                }
            }
        }
    }
}

bool M_Responder(DoomEvent@ ev) {
    if (ev.type != EV_KEYDOWN) return false;
    int ch = ev.data1;

    // Function keys work outside menu
    if (!g_menuactive) {
        M_CheckCheatChar(ch);
        if (ch == DKEY_MINUS) {
            if (g_screenblocks > 3) { g_screenblocks--; R_SetViewSize(g_screenblocks); }
            return true;
        }
        if (ch == DKEY_EQUALS) {
            if (g_screenblocks < 11) { g_screenblocks++; R_SetViewSize(g_screenblocks); }
            return true;
        }
        if (ch == DKEY_F5) {
            int next = (int(g_detailMode) + 1) % 8;
            g_detailMode = DoomDetailMode(next);
            R_SetViewSize(g_screenblocks);
            if (g_detailMode == DETAIL_HIGH) g_player.message = "HIGH DETAIL (320X200)";
            else if (g_detailMode == DETAIL_CLASSIC_LOW) g_player.message = "LOW DETAIL (160X200)";
            else if (g_detailMode == DETAIL_FAST) g_player.message = "FAST MODE (160X100)";
            else if (g_detailMode == DETAIL_HIRES_2X) g_player.message = "HI-RES 2X (640X400) - HEAVY CPU";
            else if (g_detailMode == DETAIL_ULTRA_3X) g_player.message = "ULTRA 3X (960X600) - VERY HEAVY CPU";
            else if (g_detailMode == DETAIL_MAX_4X) g_player.message = "MAX 4X (1280X800) - EXTREME CPU";
            else if (g_detailMode == DETAIL_GPU_FLAT) g_player.message = "GPU 3D FAST (FLAT-SHADED)";
            else g_player.message = "GPU 3D TEXEL-GRID (BAKED)";
            return true;
        }
        if (ch == DKEY_F11) {
            V_UpdateGamma((g_usegamma + 1) % 5);
            g_player.message = "GAMMA CORRECTION LEVEL " + formatInt(g_usegamma);
            return true;
        }
        if (ch == DKEY_ESCAPE || (g_gamestate == GS_DEMOSCREEN && (ch == DKEY_ENTER || ch == 32))) {
            M_StartControlPanel();
            return true;
        }
        return false;
    }

    int count = M_CurrentPageCount();
    if (ch == DKEY_DOWNARROW || ch == 115) { // down / s
        g_menuItem = (g_menuItem + 1) % count;
        S_StartSoundRaw("DSPSTOP", 127, 128);
        return true;
    }
    if (ch == DKEY_UPARROW || ch == 119) { // up / w
        g_menuItem = (g_menuItem + count - 1) % count;
        S_StartSoundRaw("DSPSTOP", 127, 128);
        return true;
    }
    if (ch == DKEY_ENTER || ch == 32) {
        S_StartSoundRaw("DSPISTOL", 127, 128);
        M_HandleSelect();
        return true;
    }
    if (ch == DKEY_BACKSPACE) {
        if (g_menuPage == MENU_SKILL && g_gamemode != GM_COMMERCIAL) { g_menuPage = MENU_EPISODE; g_menuItem = 0; }
        else if (g_menuPage != MENU_MAIN) { g_menuPage = MENU_MAIN; g_menuItem = 0; }
        else M_ClearMenus();
        return true;
    }
    if (ch == DKEY_ESCAPE) {
        M_ClearMenus();
        return true;
    }
    return true;
}

void M_DrawSkull(int x, int y) {
    V_DrawPatchName(x - 32, y - 5, 0, g_whichSkull == 0 ? "M_SKULL1" : "M_SKULL2");
}

void M_Drawer() {
    if (!g_menuactive) return;

    if (g_menuPage == MENU_MAIN) {
        V_DrawPatchName(94, 2, 0, "M_DOOM");
        const array<string> items = { "M_NGAME", "M_OPTION", "M_LOADG", "M_SAVEG", "M_RDTHIS", "M_QUITG" };
        for (int i = 0; i < 6; ++i) {
            V_DrawPatchName(97, 64 + i * LINEHEIGHT, 0, items[i]);
        }
        M_DrawSkull(97, 64 + g_menuItem * LINEHEIGHT);
    } else if (g_menuPage == MENU_EPISODE) {
        V_DrawPatchName(54, 38, 0, "M_EPISOD");
        const array<string> eps = { "M_EPI1", "M_EPI2", "M_EPI3", "M_EPI4" };
        int n = (g_gamemode == GM_RETAIL) ? 4 : 3;
        for (int i = 0; i < n; ++i) {
            V_DrawPatchName(48, 63 + i * LINEHEIGHT, 0, eps[i]);
        }
        M_DrawSkull(48, 63 + g_menuItem * LINEHEIGHT);
    } else if (g_menuPage == MENU_SKILL) {
        V_DrawPatchName(96, 14, 0, "M_NEWG");
        V_DrawPatchName(54, 38, 0, "M_SKILL");
        const array<string> sks = { "M_JKILL", "M_ROUGH", "M_HURT", "M_ULTRA", "M_NMARE" };
        for (int i = 0; i < 5; ++i) {
            V_DrawPatchName(48, 63 + i * LINEHEIGHT, 0, sks[i]);
        }
        M_DrawSkull(48, 63 + g_menuItem * LINEHEIGHT);
    } else if (g_menuPage == MENU_OPTIONS) {
        V_DrawPatchName(108, 15, 0, "M_OPTTTL");
        HU_DrawText(60, 50, "END GAME");
        string det = "HIGH 320X200";
        if (g_detailMode == DETAIL_CLASSIC_LOW) det = "LOW 160X200";
        else if (g_detailMode == DETAIL_FAST) det = "FAST 160X100";
        else if (g_detailMode == DETAIL_HIRES_2X) det = "2X 640X400";
        else if (g_detailMode == DETAIL_ULTRA_3X) det = "3X 960X600";
        else if (g_detailMode == DETAIL_MAX_4X) det = "4X 1280X800";
        else if (g_detailMode == DETAIL_GPU_FLAT) det = "GPU 3D FLAT";
        else if (g_detailMode == DETAIL_GPU_TEXEL) det = "GPU 3D TEXEL";
        HU_DrawText(60, 50 + LINEHEIGHT, "DETAIL: " + det);
        HU_DrawText(60, 50 + LINEHEIGHT * 2, "SCREEN SIZE: " + formatInt(g_screenblocks));
        HU_DrawText(60, 50 + LINEHEIGHT * 3, "GAMMA: " + formatInt(g_usegamma));
        M_DrawSkull(60, 50 + g_menuItem * LINEHEIGHT);
    } else if (g_menuPage == MENU_LOAD || g_menuPage == MENU_SAVE) {
        V_DrawPatchName(72, 28, 0, g_menuPage == MENU_LOAD ? "M_LOADG" : "M_SAVEG");
        for (int i = 0; i < 6; ++i) {
            int y = 54 + i * LINEHEIGHT;
            V_DrawPatchName(80, y - 2, 0, "M_LSLEFT");
            HU_DrawText(86, y, formatInt(i + 1) + ": " + G_GetSaveSlotLabel(i));
        }
        M_DrawSkull(80, 54 + g_menuItem * LINEHEIGHT);
    } else if (g_menuPage == MENU_READ1) {
        int lump = W_CheckNumForName("HELP1");
        if (lump < 0) lump = W_CheckNumForName("HELP");
        if (lump >= 0) V_DrawPatch(0, 0, 0, V_CachePatchNum(lump));
    }
}
