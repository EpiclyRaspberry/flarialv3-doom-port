// ============================================================================
// 12_RenderThings.as — Sprites, vissprite sorting, clipping, weapon psprites
// ============================================================================

const int MAXVISSPRITES = 128;
const int MINZ = FRACUNIT * 4;

class VisSprite {
    int x1 = 0;
    int x2 = 0;
    int gx = 0;
    int gy = 0;
    int gz = 0;
    int gzt = 0;
    int startfrac = 0;
    int scale = 0;
    int xiscale = 0;
    int texturemid = 0;
    int patch = 0;         // lump index relative to g_firstspritelump
    int colormap = 0;
    uint mobjflags = 0;
}

array<VisSprite> g_vissprites(MAXVISSPRITES);
array<int> g_visspriteOrder(MAXVISSPRITES);
int g_visspriteCount = 0;

array<int16> g_mfloorclip(MAX_FB_W);
array<int16> g_mceilingclip(MAX_FB_W);

void R_ClearSprites() {
    g_visspriteCount = 0;
}

void R_ProjectSprite(Mobj@ thing, int lightIdx) {
    int tr_x = thing.x - g_viewx;
    int tr_y = thing.y - g_viewy;

    int gxt = FixedMul(tr_x, g_viewcos);
    int gyt = -FixedMul(tr_y, g_viewsin);
    int tz = gxt - gyt;
    if (tz < MINZ) return;

    int xscale = FixedDiv(g_projection, tz);

    gxt = -FixedMul(tr_x, g_viewsin);
    gyt = FixedMul(tr_y, g_viewcos);
    int tx = -(gyt + gxt);

    if (absInt(tx) > (tz << 2)) return;

    if (thing.sprite < 0 || uint(thing.sprite) >= g_sprites.length()) return;
    SpriteDef@ sprdef = g_sprites[thing.sprite];
    int frameIdx = thing.frame & FF_FRAMEMASK;
    if (frameIdx < 0 || uint(frameIdx) >= sprdef.frames.length()) return;
    SpriteFrame@ sprframe = sprdef.frames[frameIdx];
    if (sprframe is null) return;

    int lump;
    bool flip;
    if (sprframe.rotate) {
        uint ang = R_PointToAngle(thing.x, thing.y);
        uint rot = (ang - thing.angle + (ANG45 / 2) * 9) >> 29;
        lump = sprframe.lump[rot & 7];
        flip = sprframe.flip[rot & 7];
    } else {
        lump = sprframe.lump[0];
        flip = sprframe.flip[0];
    }
    if (lump < 0) return;

    tx -= g_spriteoffset[lump];
    int x1 = (g_centerxfrac + FixedMul(tx, xscale)) >>> FRACBITS;
    if (x1 > g_viewwidth) return;

    tx += g_spritewidth[lump];
    int x2 = ((g_centerxfrac + FixedMul(tx, xscale)) >>> FRACBITS) - 1;
    if (x2 < 0) return;

    if (g_visspriteCount >= MAXVISSPRITES) return;

    int idx = g_visspriteCount++;
    g_vissprites[idx].mobjflags = thing.flags;
    g_vissprites[idx].scale = xscale << g_detailshift;
    g_vissprites[idx].gx = thing.x;
    g_vissprites[idx].gy = thing.y;
    g_vissprites[idx].gz = thing.z;
    g_vissprites[idx].gzt = thing.z + g_spritetopoffset[lump];
    g_vissprites[idx].texturemid = g_vissprites[idx].gzt - g_viewz;
    g_vissprites[idx].x1 = x1 < 0 ? 0 : x1;
    g_vissprites[idx].x2 = x2 >= g_viewwidth ? g_viewwidth - 1 : x2;

    int iscale = FixedDiv(FRACUNIT, xscale);
    if (flip) {
        g_vissprites[idx].startfrac = g_spritewidth[lump] - 1;
        g_vissprites[idx].xiscale = -iscale;
    } else {
        g_vissprites[idx].startfrac = 0;
        g_vissprites[idx].xiscale = iscale;
    }

    if (g_vissprites[idx].x1 > x1) {
        g_vissprites[idx].startfrac += g_vissprites[idx].xiscale * (g_vissprites[idx].x1 - x1);
    }
    g_vissprites[idx].patch = lump;

    if ((thing.flags & MF_SHADOW) != 0) {
        g_vissprites[idx].colormap = -1; // fuzz
    } else if (g_fixedcolormap >= 0) {
        g_vissprites[idx].colormap = g_fixedcolormap;
    } else if ((thing.frame & FF_FULLBRIGHT) != 0) {
        g_vissprites[idx].colormap = 0;
    } else {
        int lidx = clampInt(((xscale << g_detailshift) / g_resScale) >>> LIGHTSCALESHIFT, 0, MAXLIGHTSCALE - 1);
        g_vissprites[idx].colormap = g_scalelight[lightIdx][lidx];
    }
}

void R_AddSprites(Sector@ sec) {
    if (sec.validcount == g_validcount) return;
    sec.validcount = g_validcount;

    int lightnum = clampInt((sec.lightlevel >>> LIGHTSEGSHIFT) + g_extralight, 0, LIGHTLEVELS - 1);
    Mobj@ thing = sec.thinglist;
    while (thing !is null) {
        R_ProjectSprite(thing, lightnum);
        @thing = thing.snext;
    }
}

void R_DrawSpriteColumn(int x, uint lumpPos, uint colOfs, int sprtopscreen, int spryscale, int iscale, int cmapIdx, bool isFuzz) {
    array<uint8>@ fb = g_screens[0];
    int topClip = int(g_mceilingclip[x]);
    int botClip = int(g_mfloorclip[x]);
    uint cpos = lumpPos + colOfs;

    while (true) {
        uint8 topdelta = wadU8(cpos);
        if (topdelta == 0xff) break;
        uint8 count = wadU8(cpos + 1);
        uint srcPos = cpos + 3;

        int topscreen = sprtopscreen + spryscale * int(topdelta);
        int bottomscreen = topscreen + spryscale * int(count);

        int yl = (topscreen + FRACUNIT - 1) >>> FRACBITS;
        int yh = (bottomscreen - 1) >>> FRACBITS;
        if (yh >= botClip) yh = botClip - 1;
        if (yl <= topClip) yl = topClip + 1;

        if (yl <= yh) {
            if (isFuzz) {
                dc_x = x;
                dc_yl = yl;
                dc_yh = yh;
                R_DrawFuzzColumn();
            } else {
                const array<uint8>@ cmap = g_colormaps[cmapIdx];
                int texmid = (g_centeryfrac - topscreen) / 1;
                int frac = FixedMul((yl << FRACBITS) - topscreen, iscale);
                int dest = (g_viewwindowy + yl) * g_fbW + g_viewwindowx + (g_detailshift == 0 ? x : (x << 1));
                for (int y = yl; y <= yh; ++y) {
                    int row = frac >>> FRACBITS;
                    if (row >= 0 && row < int(count)) {
                        uint8 px = cmap[wadU8(srcPos + uint(row))];
                        fb[dest] = px;
                        if (g_detailshift != 0) fb[dest + 1] = px;
                    }
                    dest += g_fbW;
                    frac += iscale;
                }
            }
        }
        cpos += uint(count) + 4;
    }
}

void R_DrawVisSprite(const VisSprite &in vis) {
    DoomPatch@ patch = V_CachePatchNum(g_firstspritelump + vis.patch);
    if (patch is null) return;

    int spryscale = vis.scale >>> g_detailshift;
    if (spryscale <= 0) return;
    int iscale = int(0xffffffff / uint(spryscale));
    int sprtopscreen = g_centeryfrac - FixedMul(vis.texturemid, spryscale);
    bool isFuzz = (vis.colormap < 0);
    int cmapIdx = isFuzz ? 0 : vis.colormap;

    int frac = vis.startfrac;
    for (int x = vis.x1; x <= vis.x2; ++x) {
        int texcol = frac >>> FRACBITS;
        if (texcol >= 0 && texcol < patch.width) {
            R_DrawSpriteColumn(x, patch.lumpPos, uint(patch.columnofs[texcol]), sprtopscreen, spryscale, iscale, cmapIdx, isFuzz);
        }
        frac += vis.xiscale;
    }
}

void R_DrawSprite(const VisSprite &in spr) {
    array<int16> clipbot(MAX_FB_W, -2);
    array<int16> cliptop(MAX_FB_W, -2);

    // Clip against drawsegs from back to front
    for (int i = g_ds_count - 1; i >= 0; --i) {
        if (g_drawsegs[i].x1 > spr.x2 || g_drawsegs[i].x2 < spr.x1) continue;
        if (g_drawsegs[i].silhouette == SIL_NONE && g_drawsegs[i].maskedtexturecol < 0) continue;

        int r1 = g_drawsegs[i].x1 < spr.x1 ? spr.x1 : g_drawsegs[i].x1;
        int r2 = g_drawsegs[i].x2 > spr.x2 ? spr.x2 : g_drawsegs[i].x2;

        int lowscale = minInt(g_drawsegs[i].scale1, g_drawsegs[i].scale2);
        int scale = maxInt(g_drawsegs[i].scale1, g_drawsegs[i].scale2);

        if (scale < spr.scale || (lowscale < spr.scale && R_PointOnSegSide(spr.gx, spr.gy, g_drawsegs[i].curline) == 0)) {
            if (g_drawsegs[i].maskedtexturecol >= 0) {
                R_RenderMaskedSegRange(g_drawsegs[i], r1, r2);
            }
            continue;
        }

        int sil = g_drawsegs[i].silhouette;
        if (spr.gz >= g_drawsegs[i].bsilheight) sil &= ~SIL_BOTTOM;
        if (spr.gzt <= g_drawsegs[i].tsilheight) sil &= ~SIL_TOP;

        if (sil == SIL_BOTTOM || sil == SIL_BOTH) {
            for (int x = r1; x <= r2; ++x) {
                if (clipbot[x] == -2) {
                    clipbot[x] = (g_drawsegs[i].sprbottomclip == -2) ? -1 :
                                 (g_drawsegs[i].sprbottomclip >= 0 ? g_openings[g_drawsegs[i].sprbottomclip + x] : int16(g_viewheight));
                }
            }
        }
        if (sil == SIL_TOP || sil == SIL_BOTH) {
            for (int x = r1; x <= r2; ++x) {
                if (cliptop[x] == -2) {
                    cliptop[x] = (g_drawsegs[i].sprtopclip == -2) ? int16(g_viewheight) :
                                 (g_drawsegs[i].sprtopclip >= 0 ? g_openings[g_drawsegs[i].sprtopclip + x] : -1);
                }
            }
        }
    }

    for (int x = spr.x1; x <= spr.x2; ++x) {
        g_mfloorclip[x] = (clipbot[x] == -2) ? int16(g_viewheight) : clipbot[x];
        g_mceilingclip[x] = (cliptop[x] == -2) ? -1 : cliptop[x];
    }

    R_DrawVisSprite(spr);
}

int R_PointOnSegSide(int x, int y, Seg@ line) {
    int lx = line.v1.x;
    int ly = line.v1.y;
    int ldx = line.v2.x - lx;
    int ldy = line.v2.y - ly;
    if (ldx == 0) {
        if (x <= lx) return ldy > 0 ? 1 : 0;
        return ldy < 0 ? 1 : 0;
    }
    if (ldy == 0) {
        if (y <= ly) return ldx < 0 ? 1 : 0;
        return ldx > 0 ? 1 : 0;
    }
    int64 left = int64(ldy >>> FRACBITS) * int64(x - lx);
    int64 right = int64(y - ly) * int64(ldx >>> FRACBITS);
    return right < left ? 0 : 1;
}

void R_DrawPSprite(PspDef@ psp, int lightIdx, bool invisible) {
    if (psp is null || psp.stateNum <= S_NULL) return;
    StateDef@ st = g_states[psp.stateNum];
    if (st.sprite < 0 || uint(st.sprite) >= g_sprites.length()) return;
    SpriteDef@ sprdef = g_sprites[st.sprite];
    int frameIdx = st.frame & FF_FRAMEMASK;
    if (frameIdx < 0 || uint(frameIdx) >= sprdef.frames.length()) return;
    SpriteFrame@ sprframe = sprdef.frames[frameIdx];
    if (sprframe is null) return;

    int lump = sprframe.lump[0];
    if (lump < 0) return;

    int pspritescale = FixedDiv(g_viewwidth, 320);
    int pspriteiscale = FixedDiv(320, g_viewwidth);

    int tx = psp.sx - 160 * FRACUNIT;
    tx -= g_spriteoffset[lump];
    int x1 = (g_centerxfrac + FixedMul(tx, pspritescale)) >>> FRACBITS;
    if (x1 > g_viewwidth) return;

    tx += g_spritewidth[lump];
    int x2 = ((g_centerxfrac + FixedMul(tx, pspritescale)) >>> FRACBITS) - 1;
    if (x2 < 0) return;

    VisSprite vis;
    vis.patch = lump;
    vis.texturemid = (100 * FRACUNIT) + FRACUNIT / 2 - (psp.sy - g_spritetopoffset[lump]);
    vis.x1 = x1 < 0 ? 0 : x1;
    vis.x2 = x2 >= g_viewwidth ? g_viewwidth - 1 : x2;
    vis.scale = pspritescale << g_detailshift;
    vis.xiscale = pspriteiscale;
    vis.startfrac = (vis.x1 > x1) ? pspriteiscale * (vis.x1 - x1) : 0;

    if (invisible) {
        vis.colormap = -1;
    } else if (g_fixedcolormap >= 0) {
        vis.colormap = g_fixedcolormap;
    } else if ((st.frame & FF_FULLBRIGHT) != 0) {
        vis.colormap = 0;
    } else {
        vis.colormap = g_scalelight[lightIdx][MAXLIGHTSCALE - 1];
    }

    for (int x = vis.x1; x <= vis.x2; ++x) {
        g_mfloorclip[x] = int16(g_viewheight);
        g_mceilingclip[x] = -1;
    }
    R_DrawVisSprite(vis);
}

void R_DrawPlayerSprites() {
    if (g_player.mo is null || g_player.mo.subsector is null) return;
    Sector@ sec = g_player.mo.subsector.sector;
    int lightnum = clampInt((sec.lightlevel >>> LIGHTSEGSHIFT) + g_extralight, 0, LIGHTLEVELS - 1);
    bool invis = g_player.powers[PW_INVISIBILITY] > 0;
    for (int i = 0; i < NUMPSPRITES; ++i) {
        if (g_player.psprites[i].stateNum > S_NULL) {
            R_DrawPSprite(g_player.psprites[i], lightnum, invis);
        }
    }
}

void R_DrawMasked() {
    // Sort vissprites back-to-front (insertion sort — small N, allocation-free)
    for (int i = 0; i < g_visspriteCount; ++i) g_visspriteOrder[i] = i;
    for (int i = 1; i < g_visspriteCount; ++i) {
        int key = g_visspriteOrder[i];
        int keyScale = g_vissprites[key].scale;
        int j = i - 1;
        while (j >= 0 && g_vissprites[g_visspriteOrder[j]].scale > keyScale) {
            g_visspriteOrder[j + 1] = g_visspriteOrder[j];
            --j;
        }
        g_visspriteOrder[j + 1] = key;
    }

    for (int i = 0; i < g_visspriteCount; ++i) {
        R_DrawSprite(g_vissprites[g_visspriteOrder[i]]);
    }

    // Remaining unclipped masked midtextures
    for (int i = g_ds_count - 1; i >= 0; --i) {
        if (g_drawsegs[i].maskedtexturecol >= 0) {
            R_RenderMaskedSegRange(g_drawsegs[i], g_drawsegs[i].x1, g_drawsegs[i].x2);
        }
    }

    // First-person weapon sprites
    R_DrawPlayerSprites();
}
