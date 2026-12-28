// ============================================================================
// 11_RenderPlanes.as — Visplanes, floor/ceiling spans, sky columns
// ============================================================================

const int MAXVISPLANES = 128;
const int16 VP_EMPTY = 0x7fff;

class VisPlane {
    int height = 0;
    int picnum = 0;
    int lightlevel = 0;
    int minx = MAX_FB_W;
    int maxx = -1;
    array<int16> top(MAX_FB_W + 2, VP_EMPTY);
    array<int16> bottom(MAX_FB_W + 2, 0);
}

array<VisPlane@> g_visplanes(MAXVISPLANES);
int g_lastvisplane = 0;
VisPlane@ g_floorplane;
VisPlane@ g_ceilingplane;

array<int16> g_floorclip(MAX_FB_W);
array<int16> g_ceilingclip(MAX_FB_W);
array<int> g_spanstart(MAX_FB_H);

int g_planeheight = 0;
int g_planelightIdx = 0;
int g_basexscale = 0;
int g_baseyscale = 0;
const array<uint8>@ g_planeFlat;

void R_InitPlanesOnce() {
    for (int i = 0; i < MAXVISPLANES; ++i) {
        if (g_visplanes[i] is null) @g_visplanes[i] = VisPlane();
    }
}

void R_ClearPlanes() {
    R_InitPlanesOnce();
    for (int i = 0; i < g_viewwidth; ++i) {
        g_floorclip[i] = int16(g_viewheight);
        g_ceilingclip[i] = -1;
    }
    g_lastvisplane = 0;

    uint angle = (g_viewangle - ANG90) >> ANGLETOFINESHIFT;
    g_basexscale = FixedDiv(finecosine(int(angle)), g_centerxfrac);
    g_baseyscale = -FixedDiv(finesine[angle & FINEMASK], g_centerxfrac);
}

VisPlane@ R_FindPlane(int height, int picnum, int lightlevel) {
    if (picnum == g_skyflatnum) {
        height = 0;
        lightlevel = 0;
    }

    for (int i = 0; i < g_lastvisplane; ++i) {
        VisPlane@ pl = g_visplanes[i];
        if (height == pl.height && picnum == pl.picnum && lightlevel == pl.lightlevel) {
            return pl;
        }
    }

    if (g_lastvisplane >= MAXVISPLANES) {
        return g_visplanes[MAXVISPLANES - 1];
    }

    VisPlane@ pl = g_visplanes[g_lastvisplane++];
    pl.height = height;
    pl.picnum = picnum;
    pl.lightlevel = lightlevel;
    pl.minx = g_viewwidth;
    pl.maxx = -1;
    for (int x = 0; x < g_viewwidth + 2; ++x) {
        pl.top[x] = VP_EMPTY;
        pl.bottom[x] = 0;
    }
    return pl;
}

VisPlane@ R_CheckPlane(VisPlane@ pl, int start, int stop) {
    int intrl = (start < pl.minx) ? pl.minx : start;
    int unionl = (start < pl.minx) ? start : pl.minx;
    int intrh = (stop > pl.maxx) ? pl.maxx : stop;
    int unionh = (stop > pl.maxx) ? stop : pl.maxx;

    int x = intrl;
    while (x <= intrh) {
        if (pl.top[x] != VP_EMPTY) break;
        ++x;
    }

    if (x > intrh) {
        pl.minx = unionl;
        pl.maxx = unionh;
        return pl;
    }

    if (g_lastvisplane >= MAXVISPLANES) return pl;

    VisPlane@ np = g_visplanes[g_lastvisplane++];
    np.height = pl.height;
    np.picnum = pl.picnum;
    np.lightlevel = pl.lightlevel;
    np.minx = start;
    np.maxx = stop;
    for (int i = 0; i < g_viewwidth + 2; ++i) {
        np.top[i] = VP_EMPTY;
        np.bottom[i] = 0;
    }
    return np;
}

void R_MapPlane(int y, int x1, int x2) {
    int distance = FixedMul(g_planeheight, g_yslope[y]);
    ds_xstep = FixedMul(distance, g_basexscale);
    ds_ystep = FixedMul(distance, g_baseyscale);

    uint angle = (g_viewangle + g_xtoviewangle[x1]) >> ANGLETOFINESHIFT;
    int length = FixedMul(distance, g_distscale[x1]);
    ds_xfrac = g_viewx + FixedMul(finecosine(int(angle)), length);
    ds_yfrac = -g_viewy - FixedMul(finesine[angle & FINEMASK], length);

    if (g_fixedcolormap >= 0) {
        ds_colormap = g_fixedcolormap;
    } else {
        int index = clampInt(distance >>> LIGHTZSHIFT, 0, MAXLIGHTZ - 1);
        ds_colormap = g_zlight[g_planelightIdx][index];
    }

    ds_y = y;
    ds_x1 = x1;
    ds_x2 = x2;
    R_DrawSpan(g_planeFlat);
}

void R_MakeSpans(int x, int t1, int b1, int t2, int b2) {
    while (t1 < t2 && t1 <= b1) {
        if (t1 >= 0 && t1 < g_viewheight) R_MapPlane(t1, g_spanstart[t1], x - 1);
        t1++;
    }
    while (b1 > b2 && b1 >= t1) {
        if (b1 >= 0 && b1 < g_viewheight) R_MapPlane(b1, g_spanstart[b1], x - 1);
        b1--;
    }
    while (t2 < t1 && t2 <= b2) {
        if (t2 >= 0 && t2 < g_viewheight) g_spanstart[t2] = x;
        t2++;
    }
    while (b2 > b1 && b2 >= t2) {
        if (b2 >= 0 && b2 < g_viewheight) g_spanstart[b2] = x;
        b2--;
    }
}

void R_DrawPlanes() {
    for (int i = 0; i < g_lastvisplane; ++i) {
        VisPlane@ pl = g_visplanes[i];
        if (pl.minx > pl.maxx) continue;

        if (pl.picnum == g_skyflatnum) {
            // Sky flat -> render sky texture columns
            dc_iscale = (FRACUNIT / g_resScale) >>> g_detailshift;
            dc_colormap = (g_fixedcolormap >= 0) ? g_fixedcolormap : 0;
            dc_texturemid = g_skytexturemid;
            DoomTexture@ skyTex = g_textures[g_skytexture];
            R_EnsureTextureBuilt(skyTex);
            dc_texheight = skyTex.height;

            for (int x = pl.minx; x <= pl.maxx; ++x) {
                dc_yl = int(pl.top[x]);
                dc_yh = int(pl.bottom[x]);
                if (dc_yl <= dc_yh && dc_yl != int(VP_EMPTY)) {
                    int angle = int((g_viewangle + g_xtoviewangle[x]) >> 22);
                    dc_x = x;
                    dc_colOffset = (angle & skyTex.widthmask) * skyTex.height;
                    R_DrawColumn(skyTex.pixels);
                }
            }
            continue;
        }

        // Regular floor / ceiling flat
        int flatIdx = (pl.picnum >= 0 && pl.picnum < g_numflats) ? g_flattranslation[pl.picnum] : 0;
        @g_planeFlat = R_GetFlatData(flatIdx);
        g_planeheight = absInt(pl.height - g_viewz);
        g_planelightIdx = clampInt((pl.lightlevel >>> LIGHTSEGSHIFT) + g_extralight, 0, LIGHTLEVELS - 1);

        int stop = pl.maxx + 1;
        pl.top[stop] = VP_EMPTY;
        pl.bottom[stop] = 0;
        if (pl.minx > 0) {
            pl.top[pl.minx - 1] = VP_EMPTY;
            pl.bottom[pl.minx - 1] = 0;
        }

        for (int x = pl.minx; x <= stop; ++x) {
            int t1 = (x == pl.minx) ? int(VP_EMPTY) : int(pl.top[x - 1]);
            int b1 = (x == pl.minx) ? 0 : int(pl.bottom[x - 1]);
            int t2 = int(pl.top[x]);
            int b2 = int(pl.bottom[x]);
            R_MakeSpans(x, t1, b1, t2, b2);
        }
    }
}
