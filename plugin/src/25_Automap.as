// ============================================================================
// 25_Automap.as — Classic DOOM vector automap (Tab)
// ============================================================================

const int AM_H = 168;
int g_am_cheating = 0;
bool g_am_follow = true;
float g_am_scale = 0.08f; // pixels per map unit
float g_am_cx = 0.0f;
float g_am_cy = 0.0f;

void AM_LevelInit() {
    g_am_follow = true;
    g_am_scale = 0.08f;
    if (g_player.mo !is null) {
        g_am_cx = float(g_player.mo.x >>> FRACBITS);
        g_am_cy = float(g_player.mo.y >>> FRACBITS);
    }
}

bool AM_Responder(DoomEvent@ ev) {
    if (ev.type != EV_KEYDOWN) return false;
    if (ev.data1 == DKEY_TAB) {
        g_automapactive = !g_automapactive;
        if (g_automapactive) AM_LevelInit();
        return true;
    }
    if (!g_automapactive) return false;
    if (ev.data1 == DKEY_EQUALS || ev.data1 == 43) {
        g_am_scale *= 1.25f;
        if (g_am_scale > 0.6f) g_am_scale = 0.6f;
        return true;
    }
    if (ev.data1 == DKEY_MINUS) {
        g_am_scale *= 0.8f;
        if (g_am_scale < 0.015f) g_am_scale = 0.015f;
        return true;
    }
    if (ev.data1 == 102) { // 'f'
        g_am_follow = !g_am_follow;
        g_player.message = g_am_follow ? "Follow Mode ON" : "Follow Mode OFF";
        return true;
    }
    return false;
}

void AM_Ticker() {
    if (!g_automapactive) return;
    if (g_am_follow && g_player.mo !is null) {
        g_am_cx = float(g_player.mo.x >>> FRACBITS);
        g_am_cy = float(g_player.mo.y >>> FRACBITS);
    }
}

void AM_DrawLine(int x0, int y0, int x1, int y1, uint8 color) {
    int amW = g_fbW;
    int amH = AM_H * g_resScale;
    if ((x0 < 0 && x1 < 0) || (x0 >= amW && x1 >= amW)) return;
    if ((y0 < 0 && y1 < 0) || (y0 >= amH && y1 >= amH)) return;

    int dx = absInt(x1 - x0);
    int dy = absInt(y1 - y0);
    int sx = (x0 < x1) ? 1 : -1;
    int sy = (y0 < y1) ? 1 : -1;
    int err = dx - dy;

    array<uint8>@ fb = g_screens[0];
    int steps = 0;
    int maxSteps = amW * 2;
    while (steps < maxSteps) {
        if (x0 >= 0 && x0 < amW && y0 >= 0 && y0 < amH) {
            fb[uint(y0 * amW + x0)] = color;
        }
        if (x0 == x1 && y0 == y1) break;
        int e2 = err * 2;
        if (e2 > -dy) { err -= dy; x0 += sx; }
        if (e2 < dx) { err += dx; y0 += sy; }
        steps++;
    }
}

int AM_ToScrX(float mx) {
    return int((160.0f + (mx - g_am_cx) * g_am_scale) * float(g_resScale));
}

int AM_ToScrY(float my) {
    return int((84.0f - (my - g_am_cy) * g_am_scale) * float(g_resScale));
}

void AM_Drawer() {
    if (!g_automapactive) return;

    // Clear automap region to black
    array<uint8>@ fb = g_screens[0];
    int clearCount = g_fbW * (AM_H * g_resScale);
    for (int i = 0; i < clearCount; ++i) fb[i] = 0;

    bool allmap = (g_player.powers[PW_ALLMAP] > 0);
    for (uint i = 0; i < g_lines.length(); ++i) {
        LineDef@ ld = g_lines[i];
        if ((ld.flags & ML_DONTDRAW) != 0 && g_am_cheating == 0) continue;
        bool mapped = (ld.flags & ML_MAPPED) != 0;
        if (!mapped && !allmap && g_am_cheating == 0) continue;

        uint8 col = 176; // red = solid wall
        if (!mapped && g_am_cheating == 0) {
            col = 96; // grey = computer map unvisited
        } else if (ld.backsector !is null) {
            if ((ld.flags & ML_SECRET) != 0) col = 176;
            else if (ld.frontsector.floorheight != ld.backsector.floorheight) col = 64; // brown = step
            else if (ld.frontsector.ceilingheight != ld.backsector.ceilingheight) col = 231; // yellow = ceiling
            else if (g_am_cheating > 0) col = 96;
            else continue;
        }

        int x0 = AM_ToScrX(float(ld.v1.x >>> FRACBITS));
        int y0 = AM_ToScrY(float(ld.v1.y >>> FRACBITS));
        int x1 = AM_ToScrX(float(ld.v2.x >>> FRACBITS));
        int y1 = AM_ToScrY(float(ld.v2.y >>> FRACBITS));
        AM_DrawLine(x0, y0, x1, y1, col);
    }

    // IDDT level 2: show things
    if (g_am_cheating >= 2) {
        for (uint i = 0; i < g_thinkers.length(); ++i) {
            Mobj@ mo = cast<Mobj>(g_thinkers[i]);
            if (mo is null || mo.player !is null) continue;
            int sx = AM_ToScrX(float(mo.x >>> FRACBITS));
            int sy = AM_ToScrY(float(mo.y >>> FRACBITS));
            AM_DrawLine(sx - 2, sy, sx + 2, sy, 112);
            AM_DrawLine(sx, sy - 2, sx, sy + 2, 112);
        }
    }

    // Player arrow (white = 4)
    if (g_player.mo !is null) {
        float px = float(g_player.mo.x >>> FRACBITS);
        float py = float(g_player.mo.y >>> FRACBITS);
        int fine = int(g_player.mo.angle >> ANGLETOFINESHIFT) & FINEMASK;
        float ca = float(finecosine(fine)) / 65536.0f;
        float sa = float(finesine[fine]) / 65536.0f;
        int sx = AM_ToScrX(px);
        int sy = AM_ToScrY(py);
        int fx = AM_ToScrX(px + ca * 48.0f);
        int fy = AM_ToScrY(py + sa * 48.0f);
        int bx = AM_ToScrX(px - ca * 24.0f);
        int by = AM_ToScrY(py - sa * 24.0f);
        AM_DrawLine(bx, by, fx, fy, 4);
        AM_DrawLine(fx, fy, AM_ToScrX(px + (ca * 16.0f - sa * 16.0f)), AM_ToScrY(py + (sa * 16.0f + ca * 16.0f)), 4);
        AM_DrawLine(fx, fy, AM_ToScrX(px + (ca * 16.0f + sa * 16.0f)), AM_ToScrY(py + (sa * 16.0f - ca * 16.0f)), 4);
    }
}
