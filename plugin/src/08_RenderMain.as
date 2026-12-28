// ============================================================================
// 08_RenderMain.as — View setup, projection, lighting, column & span drawers
// ============================================================================

const int LIGHTLEVELS = 16;
const int LIGHTSEGSHIFT = 4;
const int MAXLIGHTSCALE = 48;
const int LIGHTSCALESHIFT = 12;
const int MAXLIGHTZ = 128;
const int LIGHTZSHIFT = 20;
const int FIELDOFVIEW = 2048; // 90 degrees

// View geometry
int g_viewx = 0;
int g_viewy = 0;
int g_viewz = 0;
uint g_viewangle = 0;
int g_viewcos = 0;
int g_viewsin = 0;
int g_extralight = 0;
int g_fixedcolormap = -1; // -1 = normal lighting, >=0 = forced colormap index

// Viewport dimensions (in pixels; scaledviewwidth depends on detail mode)
int g_viewwidth = SCREENWIDTH;
int g_viewheight = SCREENHEIGHT - 32;
int g_viewwindowx = 0;
int g_viewwindowy = 0;
int g_centerx = 160;
int g_centery = 84;
int g_centerxfrac = 160 * FRACUNIT;
int g_centeryfrac = 84 * FRACUNIT;
int g_projection = 160 * FRACUNIT;
int g_detailshift = 0; // 0 = 320x200, 1 = 160x200 or 160x100
bool g_halfHeight = false;

bool g_setsizeneeded = true;
int g_setblocks = 10;

// Projection lookup tables (sized for up to MAX_FB_W x MAX_FB_H)
array<uint> g_viewangletox(4096);
array<uint> g_xtoviewangle(MAX_FB_W + 1);
array<int> g_yslope(MAX_FB_H);
array<int> g_distscale(MAX_FB_W);

// Lighting lookup tables (store colormap index 0..31)
array<array<int>> g_scalelight(LIGHTLEVELS);
array<array<int>> g_zlight(LIGHTLEVELS);

// Column drawer parameters
int dc_x = 0;
int dc_yl = 0;
int dc_yh = 0;
int dc_iscale = 0;
int dc_texturemid = 0;
int dc_colormap = 0;
int dc_texheight = 128;
int dc_colOffset = 0;

// Fuzz table for Spectres
const array<int> g_fuzzoffset = {
    320,-320,320,-320,320,320,-320,320,320,-320,320,320,320,-320,320,320,320,-320,-320,-320,
    -320,320,-320,-320,320,320,320,320,-320,320,-320,320,320,-320,-320,320,320,-320,-320,
    -320,-320,320,320,320,320,-320,320,320,-320,320
};
int g_fuzzpos = 0;

// Span drawer parameters
int ds_y = 0;
int ds_x1 = 0;
int ds_x2 = 0;
int ds_xfrac = 0;
int ds_yfrac = 0;
int ds_xstep = 0;
int ds_ystep = 0;
int ds_colormap = 0;

void R_InitLightTables() {
    for (int i = 0; i < LIGHTLEVELS; ++i) {
        g_scalelight[i].resize(MAXLIGHTSCALE);
        g_zlight[i].resize(MAXLIGHTZ);
        int startmap = ((LIGHTLEVELS - 1 - i) * 2) * NUMCOLORMAPS / LIGHTLEVELS;
        for (int j = 0; j < MAXLIGHTSCALE; ++j) {
            int level = startmap - j * g_fbW / (g_viewwidth << g_detailshift) / 2;
            if (level < 0) level = 0;
            if (level >= NUMCOLORMAPS) level = NUMCOLORMAPS - 1;
            g_scalelight[i][j] = level;
        }
        for (int j = 0; j < MAXLIGHTZ; ++j) {
            int scale = FixedDiv(160 * FRACUNIT, (j + 1) << LIGHTZSHIFT);
            scale >>>= LIGHTSCALESHIFT;
            int level = startmap - scale / 2;
            if (level < 0) level = 0;
            if (level >= NUMCOLORMAPS) level = NUMCOLORMAPS - 1;
            g_zlight[i][j] = level;
        }
    }
}

void R_SetViewSize(int blocks) {
    g_setsizeneeded = true;
    g_setblocks = clampInt(blocks, 3, 11);
}

void R_ExecuteSetViewSize() {
    g_setsizeneeded = false;

    int targetScale = 1;
    if (g_detailMode == DETAIL_HIRES_2X) targetScale = 2;
    else if (g_detailMode == DETAIL_ULTRA_3X) targetScale = 3;
    else if (g_detailMode == DETAIL_MAX_4X) targetScale = 4;
    if (targetScale != g_resScale) {
        V_ResizeFramebuffer(targetScale);
    }

    g_detailshift = (g_detailMode == DETAIL_CLASSIC_LOW || g_detailMode == DETAIL_FAST) ? 1 : 0;
    g_halfHeight = (g_detailMode == DETAIL_FAST);

    int scaledwidth = g_fbW;
    int height = g_fbH;
    int stH = 32 * g_resScale;
    if (g_setblocks >= 11) {
        scaledwidth = g_fbW;
        height = g_fbH;
    } else {
        scaledwidth = (g_setblocks * 32) * g_resScale;
        height = (((g_setblocks * 168) / 10) & ~7) * g_resScale;
    }

    g_viewwidth = scaledwidth >>> g_detailshift;
    g_viewheight = height;
    g_centery = g_viewheight / 2;
    g_centerx = g_viewwidth / 2;
    g_centerxfrac = g_centerx << FRACBITS;
    g_centeryfrac = g_centery << FRACBITS;
    g_projection = g_centerxfrac;

    g_viewwindowx = (g_fbW - scaledwidth) / 2;
    g_viewwindowy = (scaledwidth == g_fbW && g_setblocks >= 11) ? 0 : (g_fbH - stH - g_viewheight) / 2;
    if (g_viewwindowy < 0) g_viewwindowy = 0;

    // Build viewangletox & xtoviewangle
    int focallength = FixedDiv(g_centerxfrac, finetangent[FINEANGLES / 4 + FIELDOFVIEW / 2]);
    for (int i = 0; i < FINEANGLES / 2; ++i) {
        int t;
        if (finetangent[i] > FRACUNIT * 2) t = -1;
        else if (finetangent[i] < -FRACUNIT * 2) t = g_viewwidth + 1;
        else {
            t = FixedMul(finetangent[i], focallength);
            t = (g_centerxfrac - t + FRACUNIT - 1) >>> FRACBITS;
            if (t < -1) t = -1;
            else if (t > g_viewwidth + 1) t = g_viewwidth + 1;
        }
        g_viewangletox[i] = uint(t);
    }

    for (int x = 0; x <= g_viewwidth; ++x) {
        int i = 0;
        while (i < FINEANGLES / 2 && int(g_viewangletox[i]) > x) ++i;
        g_xtoviewangle[x] = (uint(i) << ANGLETOFINESHIFT) - ANG90;
    }

    for (int i = 0; i < FINEANGLES / 2; ++i) {
        if (int(g_viewangletox[i]) == -1) g_viewangletox[i] = 0;
        else if (int(g_viewangletox[i]) == g_viewwidth + 1) g_viewangletox[i] = uint(g_viewwidth);
    }

    // yslope & distscale
    for (int i = 0; i < g_viewheight; ++i) {
        int dy = ((i - g_viewheight / 2) << FRACBITS) + FRACUNIT / 2;
        dy = absInt(dy);
        int wScale = g_viewwidth << g_detailshift;
        g_yslope[i] = FixedDiv((wScale / 2) << FRACBITS, dy);
    }

    for (int i = 0; i < g_viewwidth; ++i) {
        int cosadj = absInt(finecosine(int(g_xtoviewangle[i] >> ANGLETOFINESHIFT)));
        g_distscale[i] = FixedDiv(FRACUNIT, cosadj);
    }

    R_InitLightTables();
    R_FillBackScreen();
}

void R_Init() {
    R_InitData();
    R_SetViewSize(g_screenblocks);
    R_ExecuteSetViewSize();
}

// ============================================================================
// Geometry helpers
// ============================================================================
int R_PointOnSide(int x, int y, BspNode@ node) {
    if (node.dx == 0) {
        if (x <= node.x) return node.dy > 0 ? 1 : 0;
        return node.dy < 0 ? 1 : 0;
    }
    if (node.dy == 0) {
        if (y <= node.y) return node.dx < 0 ? 1 : 0;
        return node.dx > 0 ? 1 : 0;
    }
    int dx = x - node.x;
    int dy = y - node.y;
    int64 left = int64(node.dy >>> FRACBITS) * int64(dx);
    int64 right = int64(dy) * int64(node.dx >>> FRACBITS);
    return (right < left) ? 0 : 1;
}

uint R_PointToAngle2(int x1, int y1, int x2, int y2) {
    int x = x2 - x1;
    int y = y2 - y1;
    if (x == 0 && y == 0) return 0;
    if (x >= 0) {
        if (y >= 0) {
            if (x > y) return tantoangle[SlopeDiv(uint(y), uint(x))];
            else return ANG90 - 1 - tantoangle[SlopeDiv(uint(x), uint(y))];
        } else {
            y = -y;
            if (x > y) return uint(0) - tantoangle[SlopeDiv(uint(y), uint(x))];
            else return ANG270 + tantoangle[SlopeDiv(uint(x), uint(y))];
        }
    } else {
        x = -x;
        if (y >= 0) {
            if (x > y) return ANG180 - 1 - tantoangle[SlopeDiv(uint(y), uint(x))];
            else return ANG90 + tantoangle[SlopeDiv(uint(x), uint(y))];
        } else {
            y = -y;
            if (x > y) return ANG180 + tantoangle[SlopeDiv(uint(y), uint(x))];
            else return ANG270 - 1 - tantoangle[SlopeDiv(uint(x), uint(y))];
        }
    }
}

uint R_PointToAngle(int x, int y) {
    return R_PointToAngle2(g_viewx, g_viewy, x, y);
}

int R_PointToDist(int x, int y) {
    int dx = absInt(x - g_viewx);
    int dy = absInt(y - g_viewy);
    if (dy > dx) {
        int t = dx;
        dx = dy;
        dy = t;
    }
    if (dx == 0) return 0;
    uint angle = (tantoangle[FixedDiv(dy, dx) >>> DBITS] + ANG90) >> ANGLETOFINESHIFT;
    return FixedDiv(dx, finesine[angle & FINEMASK]);
}

int R_ScaleFromGlobalAngle(uint visangle) {
    uint anglea = ANG90 + (visangle - g_viewangle);
    uint angleb = ANG90 + (visangle - g_rw_normalangle);
    int sinea = finesine[(anglea >> ANGLETOFINESHIFT) & FINEMASK];
    int sineb = finesine[(angleb >> ANGLETOFINESHIFT) & FINEMASK];
    int num = FixedMul(g_projection, sineb) << g_detailshift;
    int den = FixedMul(g_rw_distance, sinea);
    int maxScale = 64 * FRACUNIT * g_resScale;
    if (den > (num >>> 16)) {
        int scale = FixedDiv(num, den);
        if (scale > maxScale) return maxScale;
        if (scale < 256) return 256;
        return scale;
    }
    return maxScale;
}

SubSector@ R_PointInSubsector(int x, int y) {
    if (g_nodes.length() == 0) return g_subsectors[0];
    int nodenum = int(g_nodes.length()) - 1;
    while ((nodenum & NF_SUBSECTOR) == 0) {
        BspNode@ node = g_nodes[nodenum];
        int side = R_PointOnSide(x, y, node);
        nodenum = (side == 0) ? node.child0 : node.child1;
    }
    return g_subsectors[nodenum & ~NF_SUBSECTOR];
}

// ============================================================================
// Inner Software Rasterizers (Column, Fuzz, Span, View Border)
// ============================================================================
void R_DrawColumn(const array<uint8>@ srcPixels) {
    int count = dc_yh - dc_yl;
    if (count < 0) return;

    array<uint8>@ fb = g_screens[0];
    const array<uint8>@ cmap = g_colormaps[dc_colormap];
    int fracstep = dc_iscale;
    int frac = dc_texturemid + (dc_yl - g_centery) * fracstep;
    int h = dc_texheight;
    int colOff = dc_colOffset;

    int fbw = g_fbW;
    if (g_detailshift == 0) {
        int dest = (g_viewwindowy + dc_yl) * fbw + g_viewwindowx + dc_x;
        // Fast path for power-of-two 128-tall textures (most walls in DOOM)
        if (h == 128) {
            for (int i = 0; i <= count; ++i) {
                fb[dest] = cmap[srcPixels[colOff + ((frac >>> FRACBITS) & 127)]];
                dest += fbw;
                frac += fracstep;
            }
        } else {
            for (int i = 0; i <= count; ++i) {
                int r = (frac >>> FRACBITS) % h;
                if (r < 0) r += h;
                fb[dest] = cmap[srcPixels[colOff + r]];
                dest += fbw;
                frac += fracstep;
            }
        }
    } else if (!g_halfHeight) {
        // Classic DOOM Low Detail (160x200 -> 2px wide columns)
        int dest = (g_viewwindowy + dc_yl) * fbw + g_viewwindowx + (dc_x << 1);
        if (h == 128) {
            for (int i = 0; i <= count; ++i) {
                uint8 px = cmap[srcPixels[colOff + ((frac >>> FRACBITS) & 127)]];
                fb[dest] = px;
                fb[dest + 1] = px;
                dest += fbw;
                frac += fracstep;
            }
        } else {
            for (int i = 0; i <= count; ++i) {
                int r = (frac >>> FRACBITS) % h;
                if (r < 0) r += h;
                uint8 px = cmap[srcPixels[colOff + r]];
                fb[dest] = px;
                fb[dest + 1] = px;
                dest += fbw;
                frac += fracstep;
            }
        }
    } else {
        // Fast mode (160x100 -> 2x2 blocks)
        int y = dc_yl & ~1;
        int endY = dc_yh;
        frac = dc_texturemid + (y - g_centery) * fracstep;
        int step2 = fracstep << 1;
        int dest = (g_viewwindowy + y) * fbw + g_viewwindowx + (dc_x << 1);
        int row2 = fbw * 2;
        while (y <= endY) {
            int r = (h == 128) ? ((frac >>> FRACBITS) & 127) : ((frac >>> FRACBITS) % h);
            if (r < 0) r += h;
            uint8 px = cmap[srcPixels[colOff + r]];
            fb[dest] = px;
            fb[dest + 1] = px;
            if (y + 1 < g_viewheight) {
                fb[dest + fbw] = px;
                fb[dest + fbw + 1] = px;
            }
            dest += row2;
            frac += step2;
            y += 2;
        }
    }
}

void R_DrawFuzzColumn() {
    int yl = dc_yl;
    int yh = dc_yh;
    if (yl <= 0) yl = 1;
    if (yh >= g_viewheight - 1) yh = g_viewheight - 2;
    int count = yh - yl;
    if (count < 0) return;

    array<uint8>@ fb = g_screens[0];
    const array<uint8>@ cmap = g_colormaps[6];
    int fbw = g_fbW;
    int stepX = (g_detailshift == 0) ? dc_x : (dc_x << 1);
    int dest = (g_viewwindowy + yl) * fbw + g_viewwindowx + stepX;

    for (int i = 0; i <= count; ++i) {
        int off = (g_fuzzoffset[g_fuzzpos] > 0) ? fbw : -fbw;
        int srcIdx = dest + off;
        if (srcIdx >= 0 && srcIdx < g_fbPixels) {
            uint8 px = cmap[fb[srcIdx]];
            fb[dest] = px;
            if (g_detailshift != 0) fb[dest + 1] = px;
        }
        if (++g_fuzzpos == 50) g_fuzzpos = 0;
        dest += fbw;
    }
}

void R_DrawSpan(const array<uint8>@ flat) {
    int count = ds_x2 - ds_x1;
    if (count < 0) return;
    if (g_halfHeight && ((ds_y & 1) != 0)) return;

    array<uint8>@ fb = g_screens[0];
    const array<uint8>@ cmap = g_colormaps[ds_colormap];
    int xfrac = ds_xfrac;
    int yfrac = ds_yfrac;
    int xstep = ds_xstep;
    int ystep = ds_ystep;
    int fbw = g_fbW;

    if (g_detailshift == 0) {
        int dest = (g_viewwindowy + ds_y) * fbw + g_viewwindowx + ds_x1;
        for (int i = 0; i <= count; ++i) {
            int spot = ((yfrac >>> 10) & 4032) | ((xfrac >>> 16) & 63);
            fb[dest++] = cmap[flat[spot]];
            xfrac += xstep;
            yfrac += ystep;
        }
    } else if (!g_halfHeight) {
        int dest = (g_viewwindowy + ds_y) * fbw + g_viewwindowx + (ds_x1 << 1);
        for (int i = 0; i <= count; ++i) {
            int spot = ((yfrac >>> 10) & 4032) | ((xfrac >>> 16) & 63);
            uint8 px = cmap[flat[spot]];
            fb[dest] = px;
            fb[dest + 1] = px;
            dest += 2;
            xfrac += xstep;
            yfrac += ystep;
        }
    } else {
        int dest = (g_viewwindowy + ds_y) * fbw + g_viewwindowx + (ds_x1 << 1);
        bool hasNextRow = (ds_y + 1 < g_viewheight);
        for (int i = 0; i <= count; ++i) {
            int spot = ((yfrac >>> 10) & 4032) | ((xfrac >>> 16) & 63);
            uint8 px = cmap[flat[spot]];
            fb[dest] = px;
            fb[dest + 1] = px;
            if (hasNextRow) {
                fb[dest + fbw] = px;
                fb[dest + fbw + 1] = px;
            }
            dest += 2;
            xfrac += xstep;
            yfrac += ystep;
        }
    }
}

void R_FillBackScreen() {
    if (g_setblocks >= 11) return;
    string flatName = (g_gamemode == GM_COMMERCIAL) ? "GRNROCK" : "FLOOR7_2";
    const array<uint8>@ flat = R_GetFlatData(R_FlatNumForName(flatName));
    array<uint8>@ dst = g_screens[1];
    int fbw = g_fbW;
    int maxY = g_fbH - 32 * g_resScale;
    for (int y = 0; y < maxY; ++y) {
        int fy = ((y / g_resScale) & 63) << 6;
        int row = y * fbw;
        for (int x = 0; x < fbw; ++x) {
            dst[row + x] = flat[fy | ((x / g_resScale) & 63)];
        }
    }
}

void R_DrawViewBorder() {
    if (g_setblocks >= 10) return;
    int scaledW = g_viewwidth << g_detailshift;
    int top = g_viewwindowy;
    int side = g_viewwindowx;
    int stH = 32 * g_resScale;
    V_CopyRect(0, 0, 1, g_fbW, top, 0, 0, 0);
    V_CopyRect(0, top + g_viewheight, 1, g_fbW, g_fbH - stH - (top + g_viewheight), 0, top + g_viewheight, 0);
    V_CopyRect(0, top, 1, side, g_viewheight, 0, top, 0);
    V_CopyRect(side + scaledW, top, 1, side, g_viewheight, side + scaledW, top, 0);
}

void R_SetupFrame(Player@ player) {
    if (player is null || player.mo is null) return;
    g_viewx = player.mo.x;
    g_viewy = player.mo.y;
    g_viewangle = player.mo.angle;
    g_extralight = player.extralight;
    g_viewz = player.viewz;

    int fine = int(g_viewangle >> ANGLETOFINESHIFT) & FINEMASK;
    g_viewsin = finesine[fine];
    g_viewcos = finecosine(fine);

    if (player.fixedcolormap > 0) {
        g_fixedcolormap = clampInt(player.fixedcolormap, 0, 33);
    } else {
        g_fixedcolormap = -1;
    }

    g_validcount++;
}

void R_RenderPlayerView(Player@ player) {
    if (g_setsizeneeded) {
        R_ExecuteSetViewSize();
    }
    R_SetupFrame(player);
    R_ClearClipSegs();
    R_ClearDrawSegs();
    R_ClearPlanes();
    R_ClearSprites();

    if (g_nodes.length() > 0) {
        R_RenderBSPNode(int(g_nodes.length()) - 1);
    } else if (g_subsectors.length() > 0) {
        R_Subsector(0);
    }

    R_DrawPlanes();
    R_DrawMasked();
    R_DrawViewBorder();
}
