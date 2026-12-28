// ============================================================================
// 10_RenderSegs.as — Wall column renderer, drawsegs, masked midtextures
// ============================================================================

const int MAXDRAWSEGS = 256;
const int MAXOPENINGS = MAX_FB_W * 64;

const int SIL_NONE = 0;
const int SIL_BOTTOM = 1;
const int SIL_TOP = 2;
const int SIL_BOTH = 3;

class DrawSeg {
    Seg@ curline;
    int x1 = 0;
    int x2 = 0;
    int scale1 = 0;
    int scale2 = 0;
    int scalestep = 0;
    int silhouette = SIL_NONE;
    int bsilheight = 0;
    int tsilheight = 0;
    int sprtopclip = -1;     // offset into g_openings (-1 = none)
    int sprbottomclip = -1;  // offset into g_openings (-1 = none)
    int maskedtexturecol = -1;
}

array<DrawSeg> g_drawsegs(MAXDRAWSEGS);
int g_ds_count = 0;
array<int16> g_openings(MAXOPENINGS);
int g_lastopening = 0;

// Wall rendering state
bool g_segtextured = false;
bool g_markfloor = false;
bool g_markceiling = false;
bool g_maskedtexture = false;
int g_toptexture = 0;
int g_bottomtexture = 0;
int g_midtexture = 0;

uint g_rw_normalangle = 0;
int g_rw_angle1 = 0;
int g_rw_x = 0;
int g_rw_stopx = 0;
uint g_rw_centerangle = 0;
int g_rw_offset = 0;
int g_rw_distance = 0;
int g_rw_scale = 0;
int g_rw_scalestep = 0;
int g_rw_midtexturemid = 0;
int g_rw_toptexturemid = 0;
int g_rw_bottomtexturemid = 0;

int g_worldtop = 0;
int g_worldbottom = 0;
int g_worldhigh = 0;
int g_worldlow = 0;

int g_pixhigh = 0;
int g_pixlow = 0;
int g_pixhighstep = 0;
int g_pixlowstep = 0;
int g_topfrac = 0;
int g_topstep = 0;
int g_bottomfrac = 0;
int g_bottomstep = 0;

int g_walllightIdx = 0;
int g_maskedtexturecolOfs = -1;

const int HEIGHTBITS = 12;
const int HEIGHTUNIT = 4096;

void R_ClearDrawSegs() {
    g_ds_count = 0;
    g_lastopening = 0;
}

void R_RenderSegLoop() {
    for (; g_rw_x < g_rw_stopx; ++g_rw_x) {
        int yl = (g_topfrac + HEIGHTUNIT - 1) >>> HEIGHTBITS;
        if (yl < g_ceilingclip[g_rw_x] + 1) yl = g_ceilingclip[g_rw_x] + 1;

        if (g_markceiling && g_ceilingplane !is null) {
            int top = g_ceilingclip[g_rw_x] + 1;
            int bottom = yl - 1;
            if (bottom >= g_floorclip[g_rw_x]) bottom = g_floorclip[g_rw_x] - 1;
            if (top <= bottom) {
                g_ceilingplane.top[g_rw_x] = int16(top);
                g_ceilingplane.bottom[g_rw_x] = int16(bottom);
            }
        }

        int yh = g_bottomfrac >>> HEIGHTBITS;
        if (yh >= g_floorclip[g_rw_x]) yh = g_floorclip[g_rw_x] - 1;

        if (g_markfloor && g_floorplane !is null) {
            int top = yh + 1;
            int bottom = g_floorclip[g_rw_x] - 1;
            if (top <= g_ceilingclip[g_rw_x]) top = g_ceilingclip[g_rw_x] + 1;
            if (top <= bottom) {
                g_floorplane.top[g_rw_x] = int16(top);
                g_floorplane.bottom[g_rw_x] = int16(bottom);
            }
        }

        int texturecolumn = 0;
        if (g_segtextured) {
            uint angle = (g_rw_centerangle + g_xtoviewangle[g_rw_x]) >> ANGLETOFINESHIFT;
            texturecolumn = g_rw_offset - FixedMul(finetangent[angle & 4095], g_rw_distance);
            texturecolumn >>>= FRACBITS;

            int index = (g_rw_scale / g_resScale) >>> LIGHTSCALESHIFT;
            if (index >= MAXLIGHTSCALE) index = MAXLIGHTSCALE - 1;
            if (index < 0) index = 0;
            dc_colormap = (g_fixedcolormap >= 0) ? g_fixedcolormap : g_scalelight[g_walllightIdx][index];
            dc_x = g_rw_x;
            dc_iscale = int(0xffffffff / uint(g_rw_scale > 0 ? g_rw_scale : 1));
        }

        if (g_midtexture != 0) {
            dc_yl = yl;
            dc_yh = yh;
            dc_texturemid = g_rw_midtexturemid;
            DoomTexture@ tex = g_textures[g_midtexture];
            R_EnsureTextureBuilt(tex);
            dc_texheight = tex.height;
            dc_colOffset = (texturecolumn & tex.widthmask) * tex.height;
            R_DrawColumn(tex.pixels);
            g_ceilingclip[g_rw_x] = int16(g_viewheight);
            g_floorclip[g_rw_x] = -1;
        } else {
            if (g_toptexture != 0) {
                int mid = g_pixhigh >>> HEIGHTBITS;
                g_pixhigh += g_pixhighstep;
                if (mid >= g_floorclip[g_rw_x]) mid = g_floorclip[g_rw_x] - 1;
                if (mid >= yl) {
                    dc_yl = yl;
                    dc_yh = mid;
                    dc_texturemid = g_rw_toptexturemid;
                    DoomTexture@ tex = g_textures[g_toptexture];
                    R_EnsureTextureBuilt(tex);
                    dc_texheight = tex.height;
                    dc_colOffset = (texturecolumn & tex.widthmask) * tex.height;
                    R_DrawColumn(tex.pixels);
                    g_ceilingclip[g_rw_x] = int16(mid);
                } else {
                    g_ceilingclip[g_rw_x] = int16(yl - 1);
                }
            } else if (g_markceiling) {
                g_ceilingclip[g_rw_x] = int16(yl - 1);
            }

            if (g_bottomtexture != 0) {
                int mid = (g_pixlow + HEIGHTUNIT - 1) >>> HEIGHTBITS;
                g_pixlow += g_pixlowstep;
                if (mid <= g_ceilingclip[g_rw_x]) mid = g_ceilingclip[g_rw_x] + 1;
                if (mid <= yh) {
                    dc_yl = mid;
                    dc_yh = yh;
                    dc_texturemid = g_rw_bottomtexturemid;
                    DoomTexture@ tex = g_textures[g_bottomtexture];
                    R_EnsureTextureBuilt(tex);
                    dc_texheight = tex.height;
                    dc_colOffset = (texturecolumn & tex.widthmask) * tex.height;
                    R_DrawColumn(tex.pixels);
                    g_floorclip[g_rw_x] = int16(mid);
                } else {
                    g_floorclip[g_rw_x] = int16(yh + 1);
                }
            } else if (g_markfloor) {
                g_floorclip[g_rw_x] = int16(yh + 1);
            }

            if (g_maskedtexture && g_maskedtexturecolOfs >= 0) {
                g_openings[g_maskedtexturecolOfs + g_rw_x] = int16(texturecolumn);
            }
        }

        g_rw_scale += g_rw_scalestep;
        g_topfrac += g_topstep;
        g_bottomfrac += g_bottomstep;
    }
}

void R_StoreWallRange(int start, int stop) {
    if (g_ds_count >= MAXDRAWSEGS) return;

    @g_sidedef = g_curline.sidedef;
    @g_linedef = g_curline.linedef;
    g_linedef.flags |= ML_MAPPED;

    g_rw_normalangle = g_curline.angle + ANG90;
    int offsetangle = absInt(int(g_rw_normalangle - uint(g_rw_angle1)));
    if (offsetangle > int(ANG90)) offsetangle = int(ANG90);

    uint distangle = ANG90 - uint(offsetangle);
    int hyp = R_PointToDist(g_curline.v1.x, g_curline.v1.y);
    int sineval = finesine[(distangle >> ANGLETOFINESHIFT) & FINEMASK];
    g_rw_distance = FixedMul(hyp, sineval);

    int dsIdx = g_ds_count;
    @g_drawsegs[dsIdx].curline = g_curline;
    g_drawsegs[dsIdx].x1 = start;
    g_drawsegs[dsIdx].x2 = stop;
    g_rw_x = start;
    g_rw_stopx = stop + 1;

    g_rw_scale = R_ScaleFromGlobalAngle(g_viewangle + g_xtoviewangle[start]);
    g_drawsegs[dsIdx].scale1 = g_rw_scale;

    if (stop > start) {
        g_drawsegs[dsIdx].scale2 = R_ScaleFromGlobalAngle(g_viewangle + g_xtoviewangle[stop]);
        g_rw_scalestep = (g_drawsegs[dsIdx].scale2 - g_rw_scale) / (stop - start);
        g_drawsegs[dsIdx].scalestep = g_rw_scalestep;
    } else {
        g_drawsegs[dsIdx].scale2 = g_rw_scale;
        g_rw_scalestep = 0;
        g_drawsegs[dsIdx].scalestep = 0;
    }

    g_worldtop = g_frontsector.ceilingheight - g_viewz;
    g_worldbottom = g_frontsector.floorheight - g_viewz;

    g_midtexture = 0;
    g_toptexture = 0;
    g_bottomtexture = 0;
    g_maskedtexture = false;
    g_drawsegs[dsIdx].maskedtexturecol = -1;
    g_maskedtexturecolOfs = -1;

    if (g_backsector is null) {
        // Single-sided line
        g_midtexture = g_texturetranslation[g_sidedef.midtexture];
        g_markfloor = true;
        g_markceiling = true;
        if ((g_linedef.flags & ML_DONTPEGBOTTOM) != 0) {
            int vtop = g_frontsector.floorheight + g_textureheight[g_sidedef.midtexture];
            g_rw_midtexturemid = vtop - g_viewz;
        } else {
            g_rw_midtexturemid = g_worldtop;
        }
        g_rw_midtexturemid += g_sidedef.rowoffset;
        g_drawsegs[dsIdx].silhouette = SIL_BOTH;
        g_drawsegs[dsIdx].sprtopclip = -2;    // full screen clip sentinel
        g_drawsegs[dsIdx].sprbottomclip = -2;
        g_drawsegs[dsIdx].bsilheight = MAXINT;
        g_drawsegs[dsIdx].tsilheight = MININT;
    } else {
        // Two-sided line
        g_drawsegs[dsIdx].sprtopclip = -1;
        g_drawsegs[dsIdx].sprbottomclip = -1;
        g_drawsegs[dsIdx].silhouette = SIL_NONE;

        if (g_frontsector.floorheight > g_backsector.floorheight) {
            g_drawsegs[dsIdx].silhouette = SIL_BOTTOM;
            g_drawsegs[dsIdx].bsilheight = g_frontsector.floorheight;
        } else if (g_backsector.floorheight > g_viewz) {
            g_drawsegs[dsIdx].silhouette = SIL_BOTTOM;
            g_drawsegs[dsIdx].bsilheight = MAXINT;
        }

        if (g_frontsector.ceilingheight < g_backsector.ceilingheight) {
            g_drawsegs[dsIdx].silhouette |= SIL_TOP;
            g_drawsegs[dsIdx].tsilheight = g_frontsector.ceilingheight;
        } else if (g_backsector.ceilingheight < g_viewz) {
            g_drawsegs[dsIdx].silhouette |= SIL_TOP;
            g_drawsegs[dsIdx].tsilheight = MININT;
        }

        if (g_backsector.ceilingheight <= g_frontsector.floorheight) {
            g_drawsegs[dsIdx].sprbottomclip = -2;
            g_drawsegs[dsIdx].bsilheight = MAXINT;
            g_drawsegs[dsIdx].silhouette |= SIL_BOTTOM;
        }
        if (g_backsector.floorheight >= g_frontsector.ceilingheight) {
            g_drawsegs[dsIdx].sprtopclip = -2;
            g_drawsegs[dsIdx].tsilheight = MININT;
            g_drawsegs[dsIdx].silhouette |= SIL_TOP;
        }

        g_worldhigh = g_backsector.ceilingheight - g_viewz;
        g_worldlow = g_backsector.floorheight - g_viewz;

        // Sky hack
        if (g_frontsector.ceilingpic == g_skyflatnum && g_backsector.ceilingpic == g_skyflatnum) {
            g_worldtop = g_worldhigh;
        }

        if (g_worldlow != g_worldbottom ||
            g_backsector.floorpic != g_frontsector.floorpic ||
            g_backsector.lightlevel != g_frontsector.lightlevel) {
            g_markfloor = true;
        } else {
            g_markfloor = false;
        }

        if (g_worldhigh != g_worldtop ||
            g_backsector.ceilingpic != g_frontsector.ceilingpic ||
            g_backsector.lightlevel != g_frontsector.lightlevel) {
            g_markceiling = true;
        } else {
            g_markceiling = false;
        }

        if (g_backsector.ceilingheight <= g_frontsector.floorheight ||
            g_backsector.floorheight >= g_frontsector.ceilingheight) {
            g_markceiling = true;
            g_markfloor = true;
        }

        if (g_worldhigh < g_worldtop) {
            g_toptexture = g_texturetranslation[g_sidedef.toptexture];
            if ((g_linedef.flags & ML_DONTPEGTOP) != 0) {
                g_rw_toptexturemid = g_worldtop;
            } else {
                int vtop = g_backsector.ceilingheight + g_textureheight[g_sidedef.toptexture];
                g_rw_toptexturemid = vtop - g_viewz;
            }
        }
        if (g_worldlow > g_worldbottom) {
            g_bottomtexture = g_texturetranslation[g_sidedef.bottomtexture];
            if ((g_linedef.flags & ML_DONTPEGBOTTOM) != 0) {
                g_rw_bottomtexturemid = g_worldtop;
            } else {
                g_rw_bottomtexturemid = g_worldlow;
            }
        }
        g_rw_toptexturemid += g_sidedef.rowoffset;
        g_rw_bottomtexturemid += g_sidedef.rowoffset;

        if (g_sidedef.midtexture != 0) {
            g_maskedtexture = true;
            int needed = stop - start + 1;
            if (g_lastopening + needed < MAXOPENINGS) {
                g_maskedtexturecolOfs = g_lastopening - start;
                g_drawsegs[dsIdx].maskedtexturecol = g_maskedtexturecolOfs;
                g_lastopening += needed;
            }
        }
    }

    g_segtextured = (g_midtexture != 0 || g_toptexture != 0 || g_bottomtexture != 0 || g_maskedtexture);

    if (g_segtextured) {
        uint uoa = g_rw_normalangle - uint(g_rw_angle1);
        int oa = (uoa > ANG180) ? int(uint(0) - uoa) : int(uoa);
        if (uint(oa) > ANG90) oa = int(ANG90);
        int sv = finesine[(uint(oa) >> ANGLETOFINESHIFT) & FINEMASK];
        g_rw_offset = FixedMul(hyp, sv);
        if (uoa < ANG180) g_rw_offset = -g_rw_offset;
        g_rw_offset += g_sidedef.textureoffset + g_curline.offset;
        g_rw_centerangle = ANG90 + g_viewangle - g_rw_normalangle;

        int lightnum = (g_frontsector.lightlevel >>> LIGHTSEGSHIFT) + g_extralight;
        if (g_curline.v1.y == g_curline.v2.y) lightnum--;
        else if (g_curline.v1.x == g_curline.v2.x) lightnum++;
        g_walllightIdx = clampInt(lightnum, 0, LIGHTLEVELS - 1);
    }

    if (g_frontsector.floorheight >= g_viewz) g_markfloor = false;
    if (g_frontsector.ceilingheight <= g_viewz && g_frontsector.ceilingpic != g_skyflatnum) g_markceiling = false;

    int wt = g_worldtop >>> 4;
    int wb = g_worldbottom >>> 4;
    g_topstep = -FixedMul(g_rw_scalestep, wt);
    g_topfrac = (g_centeryfrac >>> 4) - FixedMul(wt, g_rw_scale);
    g_bottomstep = -FixedMul(g_rw_scalestep, wb);
    g_bottomfrac = (g_centeryfrac >>> 4) - FixedMul(wb, g_rw_scale);

    if (g_backsector !is null) {
        int wh = g_worldhigh >>> 4;
        int wl = g_worldlow >>> 4;
        if (wh < wt) {
            g_pixhigh = (g_centeryfrac >>> 4) - FixedMul(wh, g_rw_scale);
            g_pixhighstep = -FixedMul(g_rw_scalestep, wh);
        }
        if (wl > wb) {
            g_pixlow = (g_centeryfrac >>> 4) - FixedMul(wl, g_rw_scale);
            g_pixlowstep = -FixedMul(g_rw_scalestep, wl);
        }
    }

    if (g_markceiling && g_ceilingplane !is null) {
        @g_ceilingplane = R_CheckPlane(g_ceilingplane, start, stop);
    }
    if (g_markfloor && g_floorplane !is null) {
        @g_floorplane = R_CheckPlane(g_floorplane, start, stop);
    }

    R_RenderSegLoop();

    // Save sprite clipping arrays into g_openings
    int spanLen = stop - start + 1;
    if (((g_drawsegs[dsIdx].silhouette & SIL_TOP) != 0 || g_maskedtexture) && g_drawsegs[dsIdx].sprtopclip == -1) {
        if (g_lastopening + spanLen < MAXOPENINGS) {
            int ofs = g_lastopening - start;
            for (int x = start; x <= stop; ++x) g_openings[ofs + x] = g_ceilingclip[x];
            g_drawsegs[dsIdx].sprtopclip = ofs;
            g_lastopening += spanLen;
        }
    }
    if (((g_drawsegs[dsIdx].silhouette & SIL_BOTTOM) != 0 || g_maskedtexture) && g_drawsegs[dsIdx].sprbottomclip == -1) {
        if (g_lastopening + spanLen < MAXOPENINGS) {
            int ofs = g_lastopening - start;
            for (int x = start; x <= stop; ++x) g_openings[ofs + x] = g_floorclip[x];
            g_drawsegs[dsIdx].sprbottomclip = ofs;
            g_lastopening += spanLen;
        }
    }
    if (g_maskedtexture && (g_drawsegs[dsIdx].silhouette & SIL_TOP) == 0) {
        g_drawsegs[dsIdx].silhouette |= SIL_TOP;
        g_drawsegs[dsIdx].tsilheight = MININT;
    }
    if (g_maskedtexture && (g_drawsegs[dsIdx].silhouette & SIL_BOTTOM) == 0) {
        g_drawsegs[dsIdx].silhouette |= SIL_BOTTOM;
        g_drawsegs[dsIdx].bsilheight = MAXINT;
    }

    g_ds_count++;
}

void R_RenderMaskedSegRange(const DrawSeg &in ds, int x1, int x2) {
    Seg@ curline = ds.curline;
    if (curline is null) return;
    Sector@ front = curline.frontsector;
    Sector@ back = curline.backsector;
    if (front is null || back is null) return;

    int texnum = g_texturetranslation[curline.sidedef.midtexture];
    if (texnum <= 0) return;
    DoomTexture@ tex = g_textures[texnum];
    R_EnsureTextureBuilt(tex);

    int lightnum = (front.lightlevel >>> LIGHTSEGSHIFT) + g_extralight;
    if (curline.v1.y == curline.v2.y) lightnum--;
    else if (curline.v1.x == curline.v2.x) lightnum++;
    lightnum = clampInt(lightnum, 0, LIGHTLEVELS - 1);

    int scalestep = ds.scalestep;
    int spryscale = ds.scale1 + (x1 - ds.x1) * scalestep;

    int texmid;
    if ((curline.linedef.flags & ML_DONTPEGBOTTOM) != 0) {
        texmid = maxInt(front.floorheight, back.floorheight) + g_textureheight[texnum] - g_viewz;
    } else {
        texmid = minInt(front.ceilingheight, back.ceilingheight) - g_viewz;
    }
    texmid += curline.sidedef.rowoffset;

    array<uint8>@ fb = g_screens[0];
    int h = tex.height;

    for (int x = x1; x <= x2; ++x) {
        int colIdx = int(g_openings[ds.maskedtexturecol + x]);
        if (colIdx != 32767 && spryscale > 0) {
            int lidx = clampInt((spryscale / g_resScale) >>> LIGHTSCALESHIFT, 0, MAXLIGHTSCALE - 1);
            const array<uint8>@ cmap = g_colormaps[g_fixedcolormap >= 0 ? g_fixedcolormap : g_scalelight[lightnum][lidx]];

            int sprtopscreen = g_centeryfrac - FixedMul(texmid, spryscale);
            int iscale = int(0xffffffff / uint(spryscale));
            int yl = (sprtopscreen + FRACUNIT - 1) >>> FRACBITS;
            int yh = (sprtopscreen + FixedMul(h << FRACBITS, spryscale) - 1) >>> FRACBITS;

            int topClip = (ds.sprtopclip >= 0) ? int(g_openings[ds.sprtopclip + x]) : -1;
            int botClip = (ds.sprbottomclip >= 0) ? int(g_openings[ds.sprbottomclip + x]) : g_viewheight;
            if (yl <= topClip) yl = topClip + 1;
            if (yh >= botClip) yh = botClip - 1;

            if (yl <= yh) {
                int colOff = (colIdx & tex.widthmask) * h;
                int frac = (yl * FRACUNIT - sprtopscreen) / (spryscale > 0 ? 1 : 1);
                frac = FixedMul((yl << FRACBITS) - sprtopscreen, iscale);
                int dest = (g_viewwindowy + yl) * g_fbW + g_viewwindowx + (g_detailshift == 0 ? x : (x << 1));
                for (int y = yl; y <= yh; ++y) {
                    int r = frac >>> FRACBITS;
                    if (r >= 0 && r < h && tex.opaque[colOff + r] != 0) {
                        uint8 px = cmap[tex.pixels[colOff + r]];
                        fb[dest] = px;
                        if (g_detailshift != 0) fb[dest + 1] = px;
                    }
                    dest += g_fbW;
                    frac += iscale;
                }
            }
            g_openings[ds.maskedtexturecol + x] = 32767;
        }
        spryscale += scalestep;
    }
}
