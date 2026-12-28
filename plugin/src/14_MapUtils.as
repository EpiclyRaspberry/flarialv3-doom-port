// ============================================================================
// 14_MapUtils.as — Blockmap iterators, intercepts, P_PathTraverse, P_CheckSight
// ============================================================================

const int MAPBLOCKSHIFT = FRACBITS + 7;
const int MAPBTOFRAC = 7;
const int MAXRADIUS = 32 * FRACUNIT;

const int PT_ADDLINES = 1;
const int PT_ADDTHINGS = 2;
const int PT_EARLYOUT = 4;

class DivLine {
    int x = 0;
    int y = 0;
    int dx = 0;
    int dy = 0;
}

class Intercept {
    int frac = 0;
    bool isaline = false;
    Mobj@ thing;
    LineDef@ line;
}

const int MAXINTERCEPTS = 128;
array<Intercept> g_intercepts(MAXINTERCEPTS);
int g_interceptCount = 0;
DivLine g_trace;

// Line opening globals
int g_opentop = 0;
int g_openbottom = 0;
int g_openrange = 0;
int g_lowfloor = 0;

funcdef bool BlockLineFunc(LineDef@ ld);
funcdef bool BlockThingFunc(Mobj@ mobj);
funcdef bool TraverseFunc(const Intercept &in inter);

int P_AproxDistance(int dx, int dy) {
    dx = absInt(dx);
    dy = absInt(dy);
    if (dx < dy) return dx + dy - (dx >>> 1);
    return dx + dy - (dy >>> 1);
}

int P_PointOnLineSide(int x, int y, LineDef@ line) {
    if (line.dx == 0) {
        if (x <= line.v1.x) return line.dy > 0 ? 1 : 0;
        return line.dy < 0 ? 1 : 0;
    }
    if (line.dy == 0) {
        if (y <= line.v1.y) return line.dx < 0 ? 1 : 0;
        return line.dx > 0 ? 1 : 0;
    }
    int dx = x - line.v1.x;
    int dy = y - line.v1.y;
    int left = FixedMul(line.dy >>> FRACBITS, dx);
    int right = FixedMul(dy, line.dx >>> FRACBITS);
    return (right < left) ? 0 : 1;
}

int P_BoxOnLineSide(const array<int> &in tmbox, LineDef@ ld) {
    int p1, p2;
    if (ld.slopetype == ST_HORIZONTAL) {
        p1 = tmbox[BOXTOP] > ld.v1.y ? 1 : 0;
        p2 = tmbox[BOXBOTTOM] > ld.v1.y ? 1 : 0;
        if (ld.dx < 0) { p1 ^= 1; p2 ^= 1; }
    } else if (ld.slopetype == ST_VERTICAL) {
        p1 = tmbox[BOXRIGHT] < ld.v1.x ? 1 : 0;
        p2 = tmbox[BOXLEFT] < ld.v1.x ? 1 : 0;
        if (ld.dy < 0) { p1 ^= 1; p2 ^= 1; }
    } else if (ld.slopetype == ST_POSITIVE) {
        p1 = P_PointOnLineSide(tmbox[BOXLEFT], tmbox[BOXTOP], ld);
        p2 = P_PointOnLineSide(tmbox[BOXRIGHT], tmbox[BOXBOTTOM], ld);
    } else {
        p1 = P_PointOnLineSide(tmbox[BOXRIGHT], tmbox[BOXTOP], ld);
        p2 = P_PointOnLineSide(tmbox[BOXLEFT], tmbox[BOXBOTTOM], ld);
    }
    return (p1 == p2) ? p1 : -1;
}

int P_PointOnDivlineSide(int x, int y, const DivLine &in line) {
    if (line.dx == 0) {
        if (x <= line.x) return line.dy > 0 ? 1 : 0;
        return line.dy < 0 ? 1 : 0;
    }
    if (line.dy == 0) {
        if (y <= line.y) return line.dx < 0 ? 1 : 0;
        return line.dx > 0 ? 1 : 0;
    }
    int dx = x - line.x;
    int dy = y - line.y;
    if ((line.dy ^ line.dx ^ dx ^ dy) < 0) {
        return ((line.dy ^ dx) < 0) ? 1 : 0;
    }
    int left = FixedMul(line.dy >>> 8, dx >>> 8);
    int right = FixedMul(dy >>> 8, line.dx >>> 8);
    return (right < left) ? 0 : 1;
}

void P_MakeDivline(LineDef@ li, DivLine &out dl) {
    dl.x = li.v1.x;
    dl.y = li.v1.y;
    dl.dx = li.dx;
    dl.dy = li.dy;
}

int P_InterceptVector(const DivLine &in v2, const DivLine &in v1) {
    int den = FixedMul(v1.dy >>> 8, v2.dx) - FixedMul(v1.dx >>> 8, v2.dy);
    if (den == 0) return 0;
    int num = FixedMul((v1.x - v2.x) >>> 8, v1.dy) + FixedMul((v2.y - v1.y) >>> 8, v1.dx);
    return FixedDiv(num, den);
}

void P_LineOpening(LineDef@ linedef) {
    if (linedef.sidenum1 == -1 || linedef.backsector is null) {
        g_openrange = 0;
        return;
    }
    Sector@ front = linedef.frontsector;
    Sector@ back = linedef.backsector;
    g_opentop = minInt(front.ceilingheight, back.ceilingheight);
    if (front.floorheight > back.floorheight) {
        g_openbottom = front.floorheight;
        g_lowfloor = back.floorheight;
    } else {
        g_openbottom = back.floorheight;
        g_lowfloor = front.floorheight;
    }
    g_openrange = g_opentop - g_openbottom;
}

void P_UnsetThingPosition(Mobj@ thing) {
    if ((thing.flags & MF_NOSECTOR) == 0) {
        if (thing.snext !is null) @thing.snext.sprev = thing.sprev;
        if (thing.sprev !is null) @thing.sprev.snext = thing.snext;
        else if (thing.subsector !is null && thing.subsector.sector !is null) {
            @thing.subsector.sector.thinglist = thing.snext;
        }
        @thing.snext = null;
        @thing.sprev = null;
    }

    if ((thing.flags & MF_NOBLOCKMAP) == 0) {
        if (thing.bnext !is null) @thing.bnext.bprev = thing.bprev;
        if (thing.bprev !is null) {
            @thing.bprev.bnext = thing.bnext;
        } else {
            int blockx = (thing.x - g_bmaporgx) >>> MAPBLOCKSHIFT;
            int blocky = (thing.y - g_bmaporgy) >>> MAPBLOCKSHIFT;
            if (blockx >= 0 && blockx < g_bmapwidth && blocky >= 0 && blocky < g_bmapheight) {
                @g_blocklinks[blocky * g_bmapwidth + blockx] = thing.bnext;
            }
        }
        @thing.bnext = null;
        @thing.bprev = null;
    }
}

void P_SetThingPosition(Mobj@ thing) {
    SubSector@ ss = R_PointInSubsector(thing.x, thing.y);
    @thing.subsector = ss;

    if ((thing.flags & MF_NOSECTOR) == 0 && ss !is null && ss.sector !is null) {
        Sector@ sec = ss.sector;
        @thing.sprev = null;
        @thing.snext = sec.thinglist;
        if (sec.thinglist !is null) @sec.thinglist.sprev = thing;
        @sec.thinglist = thing;
    }

    if ((thing.flags & MF_NOBLOCKMAP) == 0) {
        int blockx = (thing.x - g_bmaporgx) >>> MAPBLOCKSHIFT;
        int blocky = (thing.y - g_bmaporgy) >>> MAPBLOCKSHIFT;
        if (blockx >= 0 && blockx < g_bmapwidth && blocky >= 0 && blocky < g_bmapheight) {
            int bidx = blocky * g_bmapwidth + blockx;
            @thing.bprev = null;
            @thing.bnext = g_blocklinks[bidx];
            if (g_blocklinks[bidx] !is null) @g_blocklinks[bidx].bprev = thing;
            @g_blocklinks[bidx] = thing;
        } else {
            @thing.bnext = null;
            @thing.bprev = null;
        }
    }
}

bool P_BlockLinesIterator(int x, int y, BlockLineFunc@ func) {
    if (x < 0 || y < 0 || x >= g_bmapwidth || y >= g_bmapheight) return true;
    int offset = int(g_blockmapLump[4 + y * g_bmapwidth + x]) & 0xffff;
    while (offset >= 0 && uint(offset) < g_blockmapLump.length()) {
        int lnum = int(g_blockmapLump[offset]);
        if (lnum == -1) break;
        offset++;
        if (lnum < 0 || uint(lnum) >= g_lines.length()) continue;
        LineDef@ ld = g_lines[lnum];
        if (ld.validcount == g_validcount) continue;
        ld.validcount = g_validcount;
        if (!func(ld)) return false;
    }
    return true;
}

bool P_BlockThingsIterator(int x, int y, BlockThingFunc@ func) {
    if (x < 0 || y < 0 || x >= g_bmapwidth || y >= g_bmapheight) return true;
    Mobj@ mobj = g_blocklinks[y * g_bmapwidth + x];
    while (mobj !is null) {
        Mobj@ next = mobj.bnext;
        if (!func(mobj)) return false;
        @mobj = next;
    }
    return true;
}

// ============================================================================
// P_PathTraverse
// ============================================================================
bool g_earlyout = false;

bool PIT_AddLineIntercepts(LineDef@ ld) {
    int s1, s2;
    if (g_trace.dx > FRACUNIT * 16 || g_trace.dy > FRACUNIT * 16 ||
        g_trace.dx < -FRACUNIT * 16 || g_trace.dy < -FRACUNIT * 16) {
        s1 = P_PointOnDivlineSide(ld.v1.x, ld.v1.y, g_trace);
        s2 = P_PointOnDivlineSide(ld.v2.x, ld.v2.y, g_trace);
    } else {
        s1 = P_PointOnLineSide(g_trace.x, g_trace.y, ld);
        s2 = P_PointOnLineSide(g_trace.x + g_trace.dx, g_trace.y + g_trace.dy, ld);
    }
    if (s1 == s2) return true;

    DivLine dl;
    P_MakeDivline(ld, dl);
    int frac = P_InterceptVector(g_trace, dl);
    if (frac < 0) return true;
    if (g_earlyout && frac < FRACUNIT && ld.backsector is null) return false;

    if (g_interceptCount < MAXINTERCEPTS) {
        g_intercepts[g_interceptCount].frac = frac;
        g_intercepts[g_interceptCount].isaline = true;
        @g_intercepts[g_interceptCount].line = ld;
        @g_intercepts[g_interceptCount].thing = null;
        g_interceptCount++;
    }
    return true;
}

bool PIT_AddThingIntercepts(Mobj@ thing) {
    int x1, y1, x2, y2;
    bool tracepositive = (g_trace.dx ^ g_trace.dy) > 0;
    if (tracepositive) {
        x1 = thing.x - thing.radius;
        y1 = thing.y + thing.radius;
        x2 = thing.x + thing.radius;
        y2 = thing.y - thing.radius;
    } else {
        x1 = thing.x - thing.radius;
        y1 = thing.y - thing.radius;
        x2 = thing.x + thing.radius;
        y2 = thing.y + thing.radius;
    }

    int s1 = P_PointOnDivlineSide(x1, y1, g_trace);
    int s2 = P_PointOnDivlineSide(x2, y2, g_trace);
    if (s1 == s2) return true;

    DivLine dl;
    dl.x = x1; dl.y = y1;
    dl.dx = x2 - x1; dl.dy = y2 - y1;
    int frac = P_InterceptVector(g_trace, dl);
    if (frac < 0) return true;

    if (g_interceptCount < MAXINTERCEPTS) {
        g_intercepts[g_interceptCount].frac = frac;
        g_intercepts[g_interceptCount].isaline = false;
        @g_intercepts[g_interceptCount].thing = thing;
        @g_intercepts[g_interceptCount].line = null;
        g_interceptCount++;
    }
    return true;
}

bool P_TraverseIntercepts(TraverseFunc@ func, int maxfrac) {
    int count = g_interceptCount;
    for (int step = 0; step < count; ++step) {
        int dist = MAXINT;
        int best = -1;
        for (int i = 0; i < g_interceptCount; ++i) {
            if (g_intercepts[i].frac < dist) {
                dist = g_intercepts[i].frac;
                best = i;
            }
        }
        if (best < 0 || dist > maxfrac) return true;
        if (!func(g_intercepts[best])) return false;
        g_intercepts[best].frac = MAXINT;
    }
    return true;
}

bool P_PathTraverse(int x1, int y1, int x2, int y2, int flags, TraverseFunc@ trav) {
    g_earlyout = (flags & PT_EARLYOUT) != 0;
    g_validcount++;
    g_interceptCount = 0;

    if (((x1 - g_bmaporgx) & (128 * FRACUNIT - 1)) == 0) x1 += FRACUNIT;
    if (((y1 - g_bmaporgy) & (128 * FRACUNIT - 1)) == 0) y1 += FRACUNIT;

    g_trace.x = x1;
    g_trace.y = y1;
    g_trace.dx = x2 - x1;
    g_trace.dy = y2 - y1;

    x1 -= g_bmaporgx; y1 -= g_bmaporgy;
    x2 -= g_bmaporgx; y2 -= g_bmaporgy;
    int xt1 = x1 >>> MAPBLOCKSHIFT;
    int yt1 = y1 >>> MAPBLOCKSHIFT;
    int xt2 = x2 >>> MAPBLOCKSHIFT;
    int yt2 = y2 >>> MAPBLOCKSHIFT;

    int mapxstep, mapystep, xstep, ystep, partial;
    if (xt2 > xt1) {
        mapxstep = 1;
        partial = FRACUNIT - ((x1 >>> MAPBTOFRAC) & (FRACUNIT - 1));
        ystep = FixedDiv(y2 - y1, absInt(x2 - x1));
    } else if (xt2 < xt1) {
        mapxstep = -1;
        partial = (x1 >>> MAPBTOFRAC) & (FRACUNIT - 1);
        ystep = FixedDiv(y2 - y1, absInt(x2 - x1));
    } else {
        mapxstep = 0;
        partial = FRACUNIT;
        ystep = 256 * FRACUNIT;
    }
    int yintercept = (y1 >>> MAPBTOFRAC) + FixedMul(partial, ystep);

    if (yt2 > yt1) {
        mapystep = 1;
        partial = FRACUNIT - ((y1 >>> MAPBTOFRAC) & (FRACUNIT - 1));
        xstep = FixedDiv(x2 - x1, absInt(y2 - y1));
    } else if (yt2 < yt1) {
        mapystep = -1;
        partial = (y1 >>> MAPBTOFRAC) & (FRACUNIT - 1);
        xstep = FixedDiv(x2 - x1, absInt(y2 - y1));
    } else {
        mapystep = 0;
        partial = FRACUNIT;
        xstep = 256 * FRACUNIT;
    }
    int xintercept = (x1 >>> MAPBTOFRAC) + FixedMul(partial, xstep);

    int mapx = xt1;
    int mapy = yt1;
    for (int count = 0; count < 64; ++count) {
        if ((flags & PT_ADDLINES) != 0) {
            if (!P_BlockLinesIterator(mapx, mapy, @PIT_AddLineIntercepts)) return false;
        }
        if ((flags & PT_ADDTHINGS) != 0) {
            if (!P_BlockThingsIterator(mapx, mapy, @PIT_AddThingIntercepts)) return false;
        }
        if (mapx == xt2 && mapy == yt2) break;
        if ((yintercept >>> FRACBITS) == mapy) {
            yintercept += ystep;
            mapx += mapxstep;
        } else if ((xintercept >>> FRACBITS) == mapx) {
            xintercept += xstep;
            mapy += mapystep;
        }
    }

    return P_TraverseIntercepts(trav, FRACUNIT);
}

// ============================================================================
// P_Sight: BSP line-of-sight check
// ============================================================================
int g_sightzstart = 0;
int g_topslope = 0;
int g_bottomslope = 0;
DivLine g_strace;
int g_t2x = 0;
int g_t2y = 0;

bool P_CrossSubsector(int num) {
    SubSector@ sub = g_subsectors[num];
    for (int i = 0; i < sub.numlines; ++i) {
        Seg@ seg = g_segs[sub.firstline + i];
        LineDef@ line = seg.linedef;
        if (line.validcount == g_validcount) continue;
        line.validcount = g_validcount;

        int s1 = P_PointOnDivlineSide(line.v1.x, line.v1.y, g_strace);
        int s2 = P_PointOnDivlineSide(line.v2.x, line.v2.y, g_strace);
        if (s1 == s2) continue;

        DivLine divl;
        P_MakeDivline(line, divl);
        s1 = P_PointOnDivlineSide(g_strace.x, g_strace.y, divl);
        s2 = P_PointOnDivlineSide(g_t2x, g_t2y, divl);
        if (s1 == s2) continue;

        if ((line.flags & ML_TWOSIDED) == 0 || line.backsector is null) return false;

        Sector@ front = seg.frontsector;
        Sector@ back = seg.backsector;
        if (front.floorheight == back.floorheight && front.ceilingheight == back.ceilingheight) continue;

        int opentop = minInt(front.ceilingheight, back.ceilingheight);
        int openbottom = maxInt(front.floorheight, back.floorheight);
        if (openbottom >= opentop) return false;

        int frac = P_InterceptVector(g_strace, divl);
        if (frac == 0) continue;

        if (front.floorheight != back.floorheight) {
            int slope = FixedDiv(openbottom - g_sightzstart, frac);
            if (slope > g_bottomslope) g_bottomslope = slope;
        }
        if (front.ceilingheight != back.ceilingheight) {
            int slope = FixedDiv(opentop - g_sightzstart, frac);
            if (slope < g_topslope) g_topslope = slope;
        }
        if (g_topslope <= g_bottomslope) return false;
    }
    return true;
}

bool P_CrossBSPNode(int bspnum) {
    if ((bspnum & NF_SUBSECTOR) != 0) {
        return P_CrossSubsector(bspnum == -1 ? 0 : (bspnum & ~NF_SUBSECTOR));
    }
    BspNode@ bsp = g_nodes[bspnum];
    DivLine dl;
    dl.x = bsp.x; dl.y = bsp.y; dl.dx = bsp.dx; dl.dy = bsp.dy;
    int side = P_PointOnDivlineSide(g_strace.x, g_strace.y, dl);
    if (!P_CrossBSPNode(side == 0 ? bsp.child0 : bsp.child1)) return false;
    if (side == P_PointOnDivlineSide(g_t2x, g_t2y, dl)) return true;
    return P_CrossBSPNode(side == 0 ? bsp.child1 : bsp.child0);
}

bool P_CheckSight(Mobj@ t1, Mobj@ t2) {
    if (t1 is null || t2 is null || t1.subsector is null || t2.subsector is null) return false;
    int s1 = t1.subsector.sector.index;
    int s2 = t2.subsector.sector.index;
    int pnum = s1 * int(g_sectors.length()) + s2;
    int bytenum = pnum >>> 3;
    int bitnum = 1 << (pnum & 7);
    if (bytenum >= 0 && uint(bytenum) < g_rejectmatrix.length()) {
        if ((g_rejectmatrix[bytenum] & uint8(bitnum)) != 0) return false;
    }

    g_validcount++;
    g_sightzstart = t1.z + t1.height - (t1.height >>> 2);
    g_topslope = (t2.z + t2.height) - g_sightzstart;
    g_bottomslope = t2.z - g_sightzstart;
    g_strace.x = t1.x;
    g_strace.y = t1.y;
    g_t2x = t2.x;
    g_t2y = t2.y;
    g_strace.dx = t2.x - t1.x;
    g_strace.dy = t2.y - t1.y;

    if (g_nodes.length() == 0) return P_CrossSubsector(0);
    return P_CrossBSPNode(int(g_nodes.length()) - 1);
}
