// ============================================================================
// 09_RenderBsp.as — BSP traversal, horizontal solidsegs occlusion, R_AddLine
// ============================================================================

const int MAXSEGS = 32;

class ClipRange {
    int first = 0;
    int last = 0;
}

array<ClipRange> g_solidsegs(MAXSEGS);
int g_newend = 0;

Seg@ g_curline;
SideDef@ g_sidedef;
LineDef@ g_linedef;
Sector@ g_frontsector;
Sector@ g_backsector;

const array<int> g_checkcoord = {
    3, 0, 2, 1,
    3, 0, 2, 0,
    3, 1, 2, 0,
    0, 0, 0, 0,
    2, 0, 2, 1,
    0, 0, 0, 0,
    3, 1, 3, 0,
    0, 0, 0, 0,
    2, 0, 3, 1,
    2, 1, 3, 1,
    2, 1, 3, 0
};

void R_ClearClipSegs() {
    g_solidsegs[0].first = -0x7fffffff;
    g_solidsegs[0].last = -1;
    g_solidsegs[1].first = g_viewwidth;
    g_solidsegs[1].last = 0x7fffffff;
    g_newend = 2;
}

void R_ClipSolidWallSegment(int first, int last) {
    int start = 0;
    while (g_solidsegs[start].last < first - 1) start++;

    if (first < g_solidsegs[start].first) {
        if (last < g_solidsegs[start].first - 1) {
            // Post is entirely visible; insert a new clippost
            R_StoreWallRange(first, last);
            if (g_newend < MAXSEGS) {
                for (int i = g_newend; i > start; --i) {
                    g_solidsegs[i].first = g_solidsegs[i - 1].first;
                    g_solidsegs[i].last = g_solidsegs[i - 1].last;
                }
                g_newend++;
                g_solidsegs[start].first = first;
                g_solidsegs[start].last = last;
            }
            return;
        }
        R_StoreWallRange(first, g_solidsegs[start].first - 1);
        g_solidsegs[start].first = first;
    }

    if (last <= g_solidsegs[start].last) return;

    int next = start;
    while (last >= g_solidsegs[next + 1].first - 1) {
        R_StoreWallRange(g_solidsegs[next].last + 1, g_solidsegs[next + 1].first - 1);
        next++;
        if (last <= g_solidsegs[next].last) {
            g_solidsegs[start].last = g_solidsegs[next].last;
            // Crunch
            if (next != start) {
                int dst = start;
                while (next < g_newend - 1) {
                    dst++;
                    next++;
                    g_solidsegs[dst].first = g_solidsegs[next].first;
                    g_solidsegs[dst].last = g_solidsegs[next].last;
                }
                g_newend = dst + 1;
            }
            return;
        }
    }

    R_StoreWallRange(g_solidsegs[next].last + 1, last);
    g_solidsegs[start].last = last;

    if (next != start) {
        int dst = start;
        while (next < g_newend - 1) {
            dst++;
            next++;
            g_solidsegs[dst].first = g_solidsegs[next].first;
            g_solidsegs[dst].last = g_solidsegs[next].last;
        }
        g_newend = dst + 1;
    }
}

void R_ClipPassWallSegment(int first, int last) {
    int start = 0;
    while (g_solidsegs[start].last < first - 1) start++;

    if (first < g_solidsegs[start].first) {
        if (last < g_solidsegs[start].first - 1) {
            R_StoreWallRange(first, last);
            return;
        }
        R_StoreWallRange(first, g_solidsegs[start].first - 1);
    }

    if (last <= g_solidsegs[start].last) return;

    while (last >= g_solidsegs[start + 1].first - 1) {
        R_StoreWallRange(g_solidsegs[start].last + 1, g_solidsegs[start + 1].first - 1);
        start++;
        if (last <= g_solidsegs[start].last) return;
    }

    R_StoreWallRange(g_solidsegs[start].last + 1, last);
}

bool R_CheckBBox(const array<int> &in bspcoord) {
    int boxx;
    if (g_viewx <= bspcoord[BOXLEFT]) boxx = 0;
    else if (g_viewx < bspcoord[BOXRIGHT]) boxx = 1;
    else boxx = 2;

    int boxy;
    if (g_viewy >= bspcoord[BOXTOP]) boxy = 0;
    else if (g_viewy > bspcoord[BOXBOTTOM]) boxy = 1;
    else boxy = 2;

    int boxpos = (boxy << 2) + boxx;
    if (boxpos == 5) return true;

    int idx = boxpos * 4;
    int x1 = bspcoord[g_checkcoord[idx]];
    int y1 = bspcoord[g_checkcoord[idx + 1]];
    int x2 = bspcoord[g_checkcoord[idx + 2]];
    int y2 = bspcoord[g_checkcoord[idx + 3]];

    uint angle1 = R_PointToAngle(x1, y1) - g_viewangle;
    uint angle2 = R_PointToAngle(x2, y2) - g_viewangle;
    uint span = angle1 - angle2;
    if (span >= ANG180) return true;

    uint clipangle = g_xtoviewangle[0];
    uint tspan = angle1 + clipangle;
    if (tspan > uint(2) * clipangle) {
        tspan -= uint(2) * clipangle;
        if (tspan >= span) return false;
        angle1 = clipangle;
    }
    tspan = clipangle - angle2;
    if (tspan > uint(2) * clipangle) {
        tspan -= uint(2) * clipangle;
        if (tspan >= span) return false;
        angle2 = uint(0) - clipangle;
    }

    int sx1 = int(g_viewangletox[(angle1 + ANG90) >> ANGLETOFINESHIFT]);
    int sx2 = int(g_viewangletox[(angle2 + ANG90) >> ANGLETOFINESHIFT]);
    if (sx1 == sx2) return false;
    sx2--;

    int start = 0;
    while (g_solidsegs[start].last < sx2) start++;
    if (sx1 >= g_solidsegs[start].first && sx2 <= g_solidsegs[start].last) return false;
    return true;
}

void R_AddLine(Seg@ line) {
    @g_curline = line;
    uint angle1 = R_PointToAngle(line.v1.x, line.v1.y);
    uint angle2 = R_PointToAngle(line.v2.x, line.v2.y);

    uint span = angle1 - angle2;
    if (span >= ANG180) return; // Back side

    g_rw_angle1 = angle1;
    angle1 -= g_viewangle;
    angle2 -= g_viewangle;

    uint clipangle = g_xtoviewangle[0];
    uint tspan = angle1 + clipangle;
    if (tspan > uint(2) * clipangle) {
        tspan -= uint(2) * clipangle;
        if (tspan >= span) return;
        angle1 = clipangle;
    }
    tspan = clipangle - angle2;
    if (tspan > uint(2) * clipangle) {
        tspan -= uint(2) * clipangle;
        if (tspan >= span) return;
        angle2 = uint(0) - clipangle;
    }

    int x1 = int(g_viewangletox[(angle1 + ANG90) >> ANGLETOFINESHIFT]);
    int x2 = int(g_viewangletox[(angle2 + ANG90) >> ANGLETOFINESHIFT]);
    if (x1 == x2) return;

    @g_backsector = line.backsector;

    // Single-sided line
    if (g_backsector is null) {
        R_ClipSolidWallSegment(x1, x2 - 1);
        return;
    }

    // Closed door
    if (g_backsector.ceilingheight <= g_frontsector.floorheight ||
        g_backsector.floorheight >= g_frontsector.ceilingheight) {
        R_ClipSolidWallSegment(x1, x2 - 1);
        return;
    }

    // Window
    if (g_backsector.ceilingheight != g_frontsector.ceilingheight ||
        g_backsector.floorheight != g_frontsector.floorheight) {
        R_ClipPassWallSegment(x1, x2 - 1);
        return;
    }

    // Reject empty lines used for triggers
    if (g_backsector.ceilingpic == g_frontsector.ceilingpic &&
        g_backsector.floorpic == g_frontsector.floorpic &&
        g_backsector.lightlevel == g_frontsector.lightlevel &&
        g_curline.sidedef.midtexture == 0) {
        return;
    }

    R_ClipPassWallSegment(x1, x2 - 1);
}

void R_Subsector(int num) {
    SubSector@ sub = g_subsectors[num];
    @g_frontsector = sub.sector;

    if (g_frontsector.floorheight < g_viewz) {
        @g_floorplane = R_FindPlane(g_frontsector.floorheight, g_frontsector.floorpic, g_frontsector.lightlevel);
    } else {
        @g_floorplane = null;
    }

    if (g_frontsector.ceilingheight > g_viewz || g_frontsector.ceilingpic == g_skyflatnum) {
        @g_ceilingplane = R_FindPlane(g_frontsector.ceilingheight, g_frontsector.ceilingpic, g_frontsector.lightlevel);
    } else {
        @g_ceilingplane = null;
    }

    R_AddSprites(g_frontsector);

    int first = sub.firstline;
    int count = sub.numlines;
    for (int i = 0; i < count; ++i) {
        R_AddLine(g_segs[first + i]);
    }
}

void R_RenderBSPNode(int bspnum) {
    if ((bspnum & NF_SUBSECTOR) != 0) {
        int ssec = (bspnum == -1) ? 0 : (bspnum & ~NF_SUBSECTOR);
        R_Subsector(ssec);
        return;
    }

    BspNode@ bsp = g_nodes[bspnum];
    int side = R_PointOnSide(g_viewx, g_viewy, bsp);

    // Traverse front side first
    R_RenderBSPNode(side == 0 ? bsp.child0 : bsp.child1);

    // Possibly traverse back side
    if (R_CheckBBox(side == 0 ? bsp.bbox1 : bsp.bbox0)) {
        R_RenderBSPNode(side == 0 ? bsp.child1 : bsp.child0);
    }
}
