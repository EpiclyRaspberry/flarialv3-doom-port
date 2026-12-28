// ============================================================================
// 23_StatusBar.as — Classic DOOM status bar, mugshot face & palette flashes
// ============================================================================

const int ST_Y = 168;

DoomPatch@ g_sbar;
DoomPatch@ g_armsbg;
DoomPatch@ g_tallPercent;
array<DoomPatch@> g_tallnum(10);
array<DoomPatch@> g_shortnum(10);
array<DoomPatch@> g_greynum(10);
array<DoomPatch@> g_keysPatch(6);

int g_st_faceindex = 0;
int g_st_facecount = 0;
int g_st_oldhealth = 100;

void ST_Init() {
    @g_sbar = V_CachePatchName("STBAR");
    @g_armsbg = V_CachePatchName("STARMS");
    @g_tallPercent = V_CachePatchName("STTPRCNT");
    for (int i = 0; i < 10; ++i) {
        @g_tallnum[i] = V_CachePatchName("STTNUM" + formatInt(i));
        @g_shortnum[i] = V_CachePatchName("STYSNUM" + formatInt(i));
        @g_greynum[i] = V_CachePatchName("STGNUM" + formatInt(i));
    }
    for (int i = 0; i < 6; ++i) {
        @g_keysPatch[i] = V_CachePatchName("STKEYS" + formatInt(i));
    }
}

void ST_Start() {
    g_st_facecount = 0;
    g_st_faceindex = 0;
    g_st_oldhealth = g_player.health;
}

bool ST_Responder(DoomEvent@ ev) {
    return false;
}

void ST_UpdatePalette() {
    int cnt = g_player.damagecount;
    if (g_player.powers[PW_STRENGTH] > 0) {
        int bzc = 12 - (g_player.powers[PW_STRENGTH] >>> 6);
        if (bzc > cnt) cnt = bzc;
    }

    int palette = 0;
    if (cnt > 0) {
        palette = (cnt + 7) >>> 3;
        if (palette >= 8) palette = 7;
        palette += 1; // STARTREDPALS = 1
    } else if (g_player.bonuscount > 0) {
        palette = (g_player.bonuscount + 7) >>> 3;
        if (palette >= 4) palette = 3;
        palette += 9; // STARTBONUSPALS = 9
    } else if (g_player.powers[PW_IRONFEET] > 4 * 32 || (g_player.powers[PW_IRONFEET] & 8) != 0) {
        palette = 13; // RADIATIONPAL
    }
    I_SetPalette(palette);
}

void ST_Ticker() {
    if (g_st_facecount > 0) g_st_facecount--;
    if (g_st_facecount <= 0) {
        g_st_faceindex = M_Random() % 3;
        g_st_facecount = 17;
    }
    g_st_oldhealth = g_player.health;
    ST_UpdatePalette();
}

void ST_DrawTallNum(int x, int y, int num, bool percent = false) {
    if (percent && g_tallPercent !is null) {
        V_DrawPatch(x, y, 0, g_tallPercent);
    }
    if (num < 0) num = 0;
    if (num > 999) num = 999;
    int w = (g_tallnum[0] !is null) ? g_tallnum[0].width : 14;
    if (num == 0) {
        V_DrawPatch(x - w, y, 0, g_tallnum[0]);
        return;
    }
    int cx = x;
    while (num > 0) {
        cx -= w;
        V_DrawPatch(cx, y, 0, g_tallnum[num % 10]);
        num /= 10;
    }
}

void ST_DrawShortNum(int x, int y, int num) {
    if (num < 0) num = 0;
    int w = (g_shortnum[0] !is null) ? g_shortnum[0].width : 4;
    if (num == 0) {
        V_DrawPatch(x - w, y, 0, g_shortnum[0]);
        return;
    }
    int cx = x;
    while (num > 0) {
        cx -= w;
        V_DrawPatch(cx, y, 0, g_shortnum[num % 10]);
        num /= 10;
    }
}

void ST_DrawFace() {
    string fname = "STFST01";
    if (g_player.health <= 0) {
        fname = "STFDEAD0";
    } else if ((g_player.cheats & CF_GODMODE) != 0 || g_player.powers[PW_INVULNERABILITY] > 0) {
        fname = "STFGOD0";
    } else {
        int pain = clampInt((100 - g_player.health) / 20, 0, 4);
        fname = "STFST" + formatInt(pain) + formatInt(g_st_faceindex);
    }
    V_DrawPatchName(143, 168, 0, fname);
}

void ST_Drawer(bool fullscreen) {
    if (fullscreen && !g_automapactive) return;
    if (g_sbar !is null) V_DrawPatch(0, ST_Y, 0, g_sbar);
    if (g_armsbg !is null) V_DrawPatch(104, ST_Y, 0, g_armsbg);

    // Ready weapon ammo
    int ammoType = g_weaponinfo[g_player.readyweapon].ammo;
    if (ammoType != AM_NOAMMO) {
        ST_DrawTallNum(44, 171, g_player.ammo[ammoType], false);
    }

    // Health & Armor
    ST_DrawTallNum(90, 171, g_player.health, true);
    ST_DrawTallNum(221, 171, g_player.armorpoints, true);

    // Arms (weapons 2..7)
    for (int i = 0; i < 6; ++i) {
        int wx = 111 + (i % 3) * 12;
        int wy = 172 + (i / 3) * 10;
        bool owned = g_player.weaponowned[i + 1];
        if (i == 1 && g_player.weaponowned[WP_SUPERSHOTGUN]) owned = true;
        DoomPatch@ p = owned ? g_shortnum[i + 2] : g_greynum[i + 2];
        if (p !is null) V_DrawPatch(wx, wy, 0, p);
    }

    // Face
    ST_DrawFace();

    // Keys
    if (g_player.cards[IT_BLUESKULL]) V_DrawPatch(239, 171, 0, g_keysPatch[3]);
    else if (g_player.cards[IT_BLUECARD]) V_DrawPatch(239, 171, 0, g_keysPatch[0]);

    if (g_player.cards[IT_YELLOWSKULL]) V_DrawPatch(239, 181, 0, g_keysPatch[4]);
    else if (g_player.cards[IT_YELLOWCARD]) V_DrawPatch(239, 181, 0, g_keysPatch[1]);

    if (g_player.cards[IT_REDSKULL]) V_DrawPatch(239, 191, 0, g_keysPatch[5]);
    else if (g_player.cards[IT_REDCARD]) V_DrawPatch(239, 191, 0, g_keysPatch[2]);

    // Ammo / MaxAmmo table
    const array<int> ammoY = { 173, 179, 191, 185 };
    for (int i = 0; i < 4; ++i) {
        ST_DrawShortNum(288, ammoY[i], g_player.ammo[i]);
        ST_DrawShortNum(314, ammoY[i], g_player.maxammo[i]);
    }
}
