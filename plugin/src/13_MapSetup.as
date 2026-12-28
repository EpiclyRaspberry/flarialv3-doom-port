// ============================================================================
// 13_MapSetup.as — P_SetupLevel (loads all map lumps from WAD)
// ============================================================================

const int ML_THINGS   = 1;
const int ML_LINEDEFS = 2;
const int ML_SIDEDEFS = 3;
const int ML_VERTEXES = 4;
const int ML_SEGS     = 5;
const int ML_SSECTORS = 6;
const int ML_NODES    = 7;
const int ML_SECTORS  = 8;
const int ML_REJECT   = 9;
const int ML_BLOCKMAP = 10;

const int MTF_EASY      = 1;
const int MTF_NORMAL    = 2;
const int MTF_HARD      = 4;
const int MTF_AMBUSH    = 8;
const int MTF_MULTIONLY = 16;

class MapThing {
    int16 x = 0;
    int16 y = 0;
    int16 angle = 0;
    int16 type = 0;
    int16 options = 0;
}

void P_LoadVertexes(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 4);
    g_vertexes.resize(uint(count));
    for (int i = 0; i < count; ++i) {
        Vertex@ v = Vertex();
        v.x = int(wadI16(pos + uint(i) * 4)) << FRACBITS;
        v.y = int(wadI16(pos + uint(i) * 4 + 2)) << FRACBITS;
        @g_vertexes[i] = v;
    }
}

void P_LoadSectors(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 26);
    g_sectors.resize(uint(count));
    for (int i = 0; i < count; ++i) {
        uint ofs = pos + uint(i) * 26;
        Sector@ s = Sector();
        s.index = i;
        s.floorheight = int(wadI16(ofs)) << FRACBITS;
        s.ceilingheight = int(wadI16(ofs + 2)) << FRACBITS;
        s.floorpic = R_FlatNumForName(wadStr8(ofs + 4));
        s.ceilingpic = R_FlatNumForName(wadStr8(ofs + 12));
        s.lightlevel = int(wadI16(ofs + 20));
        s.special = int(wadI16(ofs + 22));
        s.tag = int(wadI16(ofs + 24));
        @g_sectors[i] = s;
    }
}

void P_LoadSideDefs(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 30);
    g_sides.resize(uint(count));
    for (int i = 0; i < count; ++i) {
        uint ofs = pos + uint(i) * 30;
        SideDef@ sd = SideDef();
        sd.textureoffset = int(wadI16(ofs)) << FRACBITS;
        sd.rowoffset = int(wadI16(ofs + 2)) << FRACBITS;
        sd.toptexture = R_TextureNumForName(wadStr8(ofs + 4));
        sd.bottomtexture = R_TextureNumForName(wadStr8(ofs + 12));
        sd.midtexture = R_TextureNumForName(wadStr8(ofs + 20));
        int secNum = int(wadI16(ofs + 28));
        if (secNum >= 0 && uint(secNum) < g_sectors.length()) {
            @sd.sector = g_sectors[secNum];
        }
        @g_sides[i] = sd;
    }
}

void P_LoadLineDefs(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 14);
    g_lines.resize(uint(count));
    for (int i = 0; i < count; ++i) {
        uint ofs = pos + uint(i) * 14;
        LineDef@ ld = LineDef();
        ld.index = i;
        int v1Idx = int(wadU16(ofs));
        int v2Idx = int(wadU16(ofs + 2));
        ld.flags = int(wadI16(ofs + 4));
        ld.special = int(wadI16(ofs + 6));
        ld.tag = int(wadI16(ofs + 8));
        ld.sidenum0 = int(wadI16(ofs + 10));
        ld.sidenum1 = int(wadI16(ofs + 12));

        @ld.v1 = g_vertexes[v1Idx];
        @ld.v2 = g_vertexes[v2Idx];
        ld.dx = ld.v2.x - ld.v1.x;
        ld.dy = ld.v2.y - ld.v1.y;

        if (ld.dx == 0) ld.slopetype = ST_VERTICAL;
        else if (ld.dy == 0) ld.slopetype = ST_HORIZONTAL;
        else if (FixedDiv(ld.dy, ld.dx) > 0) ld.slopetype = ST_POSITIVE;
        else ld.slopetype = ST_NEGATIVE;

        ld.bbox[BOXLEFT] = minInt(ld.v1.x, ld.v2.x);
        ld.bbox[BOXRIGHT] = maxInt(ld.v1.x, ld.v2.x);
        ld.bbox[BOXBOTTOM] = minInt(ld.v1.y, ld.v2.y);
        ld.bbox[BOXTOP] = maxInt(ld.v1.y, ld.v2.y);

        if (ld.sidenum0 >= 0 && uint(ld.sidenum0) < g_sides.length()) {
            @ld.frontsector = g_sides[ld.sidenum0].sector;
        }
        if (ld.sidenum1 >= 0 && uint(ld.sidenum1) < g_sides.length()) {
            @ld.backsector = g_sides[ld.sidenum1].sector;
        }
        @g_lines[i] = ld;
    }
}

void P_LoadSegs(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 12);
    g_segs.resize(uint(count));
    for (int i = 0; i < count; ++i) {
        uint ofs = pos + uint(i) * 12;
        Seg@ sg = Seg();
        @sg.v1 = g_vertexes[int(wadU16(ofs))];
        @sg.v2 = g_vertexes[int(wadU16(ofs + 2))];
        sg.angle = uint(int(wadI16(ofs + 4))) << 16;
        int linedefIdx = int(wadU16(ofs + 6));
        int side = int(wadI16(ofs + 8));
        sg.offset = int(wadI16(ofs + 10)) << FRACBITS;

        LineDef@ ld = g_lines[linedefIdx];
        @sg.linedef = ld;
        int snum = (side == 0) ? ld.sidenum0 : ld.sidenum1;
        @sg.sidedef = g_sides[snum];
        @sg.frontsector = sg.sidedef.sector;
        if ((ld.flags & ML_TWOSIDED) != 0) {
            int otherNum = (side == 0) ? ld.sidenum1 : ld.sidenum0;
            if (otherNum >= 0 && uint(otherNum) < g_sides.length()) {
                @sg.backsector = g_sides[otherNum].sector;
            }
        }
        @g_segs[i] = sg;
    }
}

void P_LoadSubsectors(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 4);
    g_subsectors.resize(uint(count));
    for (int i = 0; i < count; ++i) {
        uint ofs = pos + uint(i) * 4;
        SubSector@ ss = SubSector();
        ss.numlines = int(wadU16(ofs));
        ss.firstline = int(wadU16(ofs + 2));
        if (ss.firstline >= 0 && uint(ss.firstline) < g_segs.length()) {
            @ss.sector = g_segs[ss.firstline].sidedef.sector;
        }
        @g_subsectors[i] = ss;
    }
}

void P_LoadNodes(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 28);
    g_nodes.resize(uint(count));
    for (int i = 0; i < count; ++i) {
        uint ofs = pos + uint(i) * 28;
        BspNode@ n = BspNode();
        n.x = int(wadI16(ofs)) << FRACBITS;
        n.y = int(wadI16(ofs + 2)) << FRACBITS;
        n.dx = int(wadI16(ofs + 4)) << FRACBITS;
        n.dy = int(wadI16(ofs + 6)) << FRACBITS;
        for (int k = 0; k < 4; ++k) {
            n.bbox0[k] = int(wadI16(ofs + 8 + uint(k) * 2)) << FRACBITS;
            n.bbox1[k] = int(wadI16(ofs + 16 + uint(k) * 2)) << FRACBITS;
        }
        n.child0 = int(wadU16(ofs + 24));
        n.child1 = int(wadU16(ofs + 26));
        @g_nodes[i] = n;
    }
}

void P_LoadBlockMap(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 2);
    g_blockmapLump.resize(uint(count));
    for (int i = 0; i < count; ++i) {
        g_blockmapLump[i] = wadI16(pos + uint(i) * 2);
    }
    g_bmaporgx = int(g_blockmapLump[0]) << FRACBITS;
    g_bmaporgy = int(g_blockmapLump[1]) << FRACBITS;
    g_bmapwidth = int(g_blockmapLump[2]);
    g_bmapheight = int(g_blockmapLump[3]);

    int totalBlocks = g_bmapwidth * g_bmapheight;
    g_blocklinks.resize(uint(totalBlocks));
    for (int i = 0; i < totalBlocks; ++i) @g_blocklinks[i] = null;
}

void P_LoadReject(int lump) {
    W_ReadLumpBytes(lump, g_rejectmatrix);
}

void P_GroupLines() {
    for (uint i = 0; i < g_lines.length(); ++i) {
        LineDef@ ld = g_lines[i];
        if (ld.frontsector !is null) ld.frontsector.lines.insertLast(ld);
        if (ld.backsector !is null && ld.backsector !is ld.frontsector) ld.backsector.lines.insertLast(ld);
    }

    array<int> bbox(4);
    for (uint i = 0; i < g_sectors.length(); ++i) {
        Sector@ sec = g_sectors[i];
        M_ClearBox(bbox);
        for (uint j = 0; j < sec.lines.length(); ++j) {
            LineDef@ ld = sec.lines[j];
            M_AddToBox(bbox, ld.v1.x, ld.v1.y);
            M_AddToBox(bbox, ld.v2.x, ld.v2.y);
        }
        sec.soundorgX = (bbox[BOXRIGHT] + bbox[BOXLEFT]) / 2;
        sec.soundorgY = (bbox[BOXTOP] + bbox[BOXBOTTOM]) / 2;

        int block = (bbox[BOXTOP] - g_bmaporgy + MAXRADIUS) >>> MAPBLOCKSHIFT;
        sec.blockbox[BOXTOP] = clampInt(block, 0, g_bmapheight - 1);
        block = (bbox[BOXBOTTOM] - g_bmaporgy - MAXRADIUS) >>> MAPBLOCKSHIFT;
        sec.blockbox[BOXBOTTOM] = clampInt(block, 0, g_bmapheight - 1);
        block = (bbox[BOXRIGHT] - g_bmaporgx + MAXRADIUS) >>> MAPBLOCKSHIFT;
        sec.blockbox[BOXRIGHT] = clampInt(block, 0, g_bmapwidth - 1);
        block = (bbox[BOXLEFT] - g_bmaporgx - MAXRADIUS) >>> MAPBLOCKSHIFT;
        sec.blockbox[BOXLEFT] = clampInt(block, 0, g_bmapwidth - 1);
    }
}

void P_LoadThings(int lump) {
    uint pos = W_LumpPos(lump);
    uint sz = W_LumpLength(lump);
    int count = int(sz / 10);
    for (int i = 0; i < count; ++i) {
        uint ofs = pos + uint(i) * 10;
        MapThing mt;
        mt.x = wadI16(ofs);
        mt.y = wadI16(ofs + 2);
        mt.angle = wadI16(ofs + 4);
        mt.type = wadI16(ofs + 6);
        mt.options = wadI16(ofs + 8);
        P_SpawnMapThing(mt);
    }
}

string P_GetMapLumpName(int episode, int mapNum) {
    if (g_gamemode == GM_COMMERCIAL) {
        return mapNum < 10 ? ("MAP0" + formatInt(mapNum)) : ("MAP" + formatInt(mapNum));
    }
    return "E" + formatInt(episode) + "M" + formatInt(mapNum);
}

bool P_SetupLevel(int episode, int mapNum, Skill skill) {
    g_totalkills = 0;
    g_totalitems = 0;
    g_totalsecret = 0;
    g_player.killcount = 0;
    g_player.itemcount = 0;
    g_player.secretcount = 0;
    g_player.viewheight = VIEWHEIGHT;

    M_ClearRandom();
    P_InitThinkers();

    string lumpname = P_GetMapLumpName(episode, mapNum);
    DLogInfo("map", "P_SetupLevel " + lumpname + " skill=" + formatInt(int(skill)), true);
    int lumpnum = W_CheckNumForName(lumpname);
    if (lumpnum < 0) {
        I_Error("Map " + lumpname + " not found in WAD!");
        return false;
    }

    g_leveltime = 0;
    R_InitSkyMap();

    P_LoadBlockMap(lumpnum + ML_BLOCKMAP);
    P_LoadVertexes(lumpnum + ML_VERTEXES);
    P_LoadSectors(lumpnum + ML_SECTORS);
    P_LoadSideDefs(lumpnum + ML_SIDEDEFS);
    P_LoadLineDefs(lumpnum + ML_LINEDEFS);
    P_LoadSegs(lumpnum + ML_SEGS);
    P_LoadSubsectors(lumpnum + ML_SSECTORS);
    P_LoadNodes(lumpnum + ML_NODES);
    P_LoadReject(lumpnum + ML_REJECT);
    P_GroupLines();

    P_LoadThings(lumpnum + ML_THINGS);
    P_SpawnSpecials();
    DLogInfo("map", "Loaded " + lumpname + ": verts=" + formatUInt(g_vertexes.length()) +
             " lines=" + formatUInt(g_lines.length()) + " sectors=" + formatUInt(g_sectors.length()) +
             " segs=" + formatUInt(g_segs.length()) + " ssecs=" + formatUInt(g_subsectors.length()) +
             " nodes=" + formatUInt(g_nodes.length()) + " thinkers=" + formatUInt(g_thinkers.length()), true);

    return true;
}
