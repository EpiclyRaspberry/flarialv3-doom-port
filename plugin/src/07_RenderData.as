// ============================================================================
// 07_RenderData.as — Map geometry types, Textures, Flats, Sprites, Colormaps
// ============================================================================

// LineDef flags
const int ML_BLOCKING      = 1;
const int ML_BLOCKMONSTERS = 2;
const int ML_TWOSIDED      = 4;
const int ML_DONTPEGTOP    = 8;
const int ML_DONTPEGBOTTOM = 16;
const int ML_SECRET        = 32;
const int ML_SOUNDBLOCK    = 64;
const int ML_DONTDRAW      = 128;
const int ML_MAPPED        = 256;

const int NF_SUBSECTOR = 0x8000;

enum SlopeType {
    ST_HORIZONTAL = 0,
    ST_VERTICAL = 1,
    ST_POSITIVE = 2,
    ST_NEGATIVE = 3
}

class Vertex {
    int x = 0;
    int y = 0;
}

class Sector {
    int index = 0;
    int floorheight = 0;
    int ceilingheight = 0;
    int floorpic = 0;
    int ceilingpic = 0;
    int lightlevel = 160;
    int special = 0;
    int tag = 0;
    int soundtraversed = 0;
    Mobj@ soundtarget;
    array<int> blockbox(4);
    int soundorgX = 0;
    int soundorgY = 0;
    int validcount = 0;
    Mobj@ thinglist;
    Thinker@ specialdata;
    array<LineDef@> lines;
}

class SideDef {
    int textureoffset = 0;
    int rowoffset = 0;
    int toptexture = 0;
    int bottomtexture = 0;
    int midtexture = 0;
    Sector@ sector;
}

class LineDef {
    int index = 0;
    Vertex@ v1;
    Vertex@ v2;
    int dx = 0;
    int dy = 0;
    int flags = 0;
    int special = 0;
    int tag = 0;
    int sidenum0 = -1;
    int sidenum1 = -1;
    array<int> bbox(4);
    int slopetype = ST_HORIZONTAL;
    Sector@ frontsector;
    Sector@ backsector;
    int validcount = 0;
}

class Seg {
    Vertex@ v1;
    Vertex@ v2;
    int offset = 0;
    uint angle = 0;
    SideDef@ sidedef;
    LineDef@ linedef;
    Sector@ frontsector;
    Sector@ backsector;
}

class SubSector {
    Sector@ sector;
    int numlines = 0;
    int firstline = 0;
}

class BspNode {
    int x = 0;
    int y = 0;
    int dx = 0;
    int dy = 0;
    array<int> bbox0(4);
    array<int> bbox1(4);
    int child0 = 0;
    int child1 = 0;
}

// ============================================================================
// Level geometry globals (populated by P_SetupLevel in 13_MapSetup.as)
// ============================================================================
array<Vertex@> g_vertexes;
array<Sector@> g_sectors;
array<SideDef@> g_sides;
array<LineDef@> g_lines;
array<Seg@> g_segs;
array<SubSector@> g_subsectors;
array<BspNode@> g_nodes;

int g_bmaporgx = 0;
int g_bmaporgy = 0;
int g_bmapwidth = 0;
int g_bmapheight = 0;
array<int16> g_blockmapLump;
array<Mobj@> g_blocklinks;
array<uint8> g_rejectmatrix;
int g_validcount = 1;

// ============================================================================
// Textures, Flats, Sprites & Colormaps
// ============================================================================
class TexPatch {
    int originx = 0;
    int originy = 0;
    int patchLump = -1;
}

class DoomTexture {
    string name;
    int width = 0;
    int height = 0;
    int widthmask = 0;
    array<TexPatch> patches;
    bool built = false;
    array<uint8> pixels; // column-major: col * height + row
    array<uint8> opaque; // 1 = opaque, 0 = transparent
}

array<DoomTexture@> g_textures;
map<string, int> g_textureNameMap;
array<int> g_textureheight;       // in fixed_t
array<int> g_texturetranslation;  // for animated wall textures

int g_firstflat = 0;
int g_lastflat = 0;
int g_numflats = 0;
array<int> g_flattranslation;     // for animated flats
array<array<uint8>> g_flatCache;  // cached 4096-byte flat data
array<bool> g_flatLoaded;
map<string, int> g_flatNameMap;

int g_skyflatnum = 0;
int g_skytexture = 0;
int g_skytexturemid = 100 * FRACUNIT;

// Colormaps: 34 tables x 256 bytes
const int NUMCOLORMAPS = 32;
array<array<uint8>> g_colormaps;

// Sprites
int g_firstspritelump = 0;
int g_lastspritelump = 0;
int g_numspritelumps = 0;
array<int> g_spritewidth;       // fixed_t
array<int> g_spriteoffset;      // fixed_t
array<int> g_spritetopoffset;   // fixed_t

class SpriteFrame {
    bool rotate = false;
    array<int> lump(8, -1);
    array<bool> flip(8, false);
}

class SpriteDef {
    array<SpriteFrame@> frames;
}

array<SpriteDef@> g_sprites;

void R_InitColormaps() {
    int lump = W_GetNumForName("COLORMAP");
    uint sz = W_LumpLength(lump);
    uint pos = W_LumpPos(lump);
    int numMaps = int(sz / 256);
    if (numMaps < 34) numMaps = 34;
    g_colormaps.resize(uint(numMaps));
    for (int m = 0; m < numMaps; ++m) {
        g_colormaps[m].resize(256);
        for (int i = 0; i < 256; ++i) {
            uint ofs = uint(m * 256 + i);
            g_colormaps[m][i] = ofs < sz ? wadU8(pos + ofs) : uint8(i);
        }
    }
}

void R_LoadTextureLump(const string &in lumpName, const array<int> &in patchLumps) {
    int lump = W_CheckNumForName(lumpName);
    if (lump < 0) return;
    uint basePos = W_LumpPos(lump);
    int count = wadI32(basePos);

    for (int i = 0; i < count; ++i) {
        uint texOfs = basePos + uint(wadI32(basePos + 4 + uint(i) * 4));
        DoomTexture@ tex = DoomTexture();
        tex.name = wadStr8(texOfs);
        tex.width = int(wadI16(texOfs + 12));
        tex.height = int(wadI16(texOfs + 14));
        int patchCount = int(wadI16(texOfs + 20));

        // Power-of-two width mask
        int j = 1;
        while (j * 2 <= tex.width) j <<= 1;
        tex.widthmask = j - 1;

        tex.patches.resize(uint(patchCount));
        uint pOfs = texOfs + 22;
        for (int p = 0; p < patchCount; ++p) {
            tex.patches[p].originx = int(wadI16(pOfs));
            tex.patches[p].originy = int(wadI16(pOfs + 2));
            int pIdx = int(wadI16(pOfs + 4));
            tex.patches[p].patchLump = (pIdx >= 0 && uint(pIdx) < patchLumps.length()) ? patchLumps[pIdx] : -1;
            pOfs += 10;
        }

        int texIdx = int(g_textures.length());
        g_textures.insertLast(tex);
        g_textureheight.insertLast(tex.height << FRACBITS);
        g_texturetranslation.insertLast(texIdx);
        if (!g_textureNameMap.contains(tex.name)) {
            g_textureNameMap.set(tex.name, texIdx);
        }
    }
}

void R_InitTextures() {
    g_textures.resize(0);
    g_textureNameMap.clear();
    g_textureheight.resize(0);
    g_texturetranslation.resize(0);

    int pnamesLump = W_GetNumForName("PNAMES");
    uint pPos = W_LumpPos(pnamesLump);
    int numPatchNames = wadI32(pPos);
    array<int> patchLumps(uint(numPatchNames), -1);
    for (int i = 0; i < numPatchNames; ++i) {
        string pname = wadStr8(pPos + 4 + uint(i) * 8);
        patchLumps[i] = W_CheckNumForName(pname);
    }

    R_LoadTextureLump("TEXTURE1", patchLumps);
    R_LoadTextureLump("TEXTURE2", patchLumps);
}

void R_EnsureTextureBuilt(DoomTexture@ tex) {
    if (tex.built) return;
    tex.built = true;
    int total = tex.width * tex.height;
    if (total <= 0) return;
    tex.pixels.resize(uint(total));
    tex.opaque.resize(uint(total));
    for (int i = 0; i < total; ++i) {
        tex.pixels[i] = 0;
        tex.opaque[i] = 0;
    }

    for (uint pi = 0; pi < tex.patches.length(); ++pi) {
        int lump = tex.patches[pi].patchLump;
        if (lump < 0) continue;
        DoomPatch@ patch = V_CachePatchNum(lump);
        if (patch is null) continue;
        int ox = tex.patches[pi].originx;
        int oy = tex.patches[pi].originy;
        uint lpos = patch.lumpPos;

        for (int col = 0; col < patch.width; ++col) {
            int tx = ox + col;
            if (tx < 0 || tx >= tex.width) continue;
            int colBase = tx * tex.height;
            uint cpos = lpos + uint(patch.columnofs[col]);
            while (true) {
                uint8 topdelta = wadU8(cpos);
                if (topdelta == 0xff) break;
                uint8 count = wadU8(cpos + 1);
                uint srcPos = cpos + 3;
                int ty = oy + int(topdelta);
                for (int r = 0; r < int(count); ++r) {
                    int y = ty + r;
                    if (y >= 0 && y < tex.height) {
                        uint dst = uint(colBase + y);
                        tex.pixels[dst] = wadU8(srcPos + uint(r));
                        tex.opaque[dst] = 1;
                    }
                }
                cpos += uint(count) + 4;
            }
        }
    }
}

int R_CheckTextureNumForName(const string &in name) {
    if (name.isEmpty() || name == "-") return 0;
    string key = doomToUpper(name);
    int idx = -1;
    if (g_textureNameMap.get(key, idx)) return idx;
    return -1;
}

int R_TextureNumForName(const string &in name) {
    int i = R_CheckTextureNumForName(name);
    if (i < 0) return 0;
    return i;
}

void R_InitFlats() {
    g_firstflat = W_GetNumForName("F_START") + 1;
    g_lastflat = W_GetNumForName("F_END") - 1;
    g_numflats = g_lastflat - g_firstflat + 1;
    if (g_numflats < 0) g_numflats = 0;

    g_flattranslation.resize(uint(g_numflats));
    g_flatCache.resize(uint(g_numflats));
    g_flatLoaded.resize(uint(g_numflats));
    g_flatNameMap.clear();

    for (int i = 0; i < g_numflats; ++i) {
        g_flattranslation[i] = i;
        g_flatLoaded[i] = false;
        int lump = g_firstflat + i;
        if (g_lumpinfo[lump].size >= 4096) {
            g_flatNameMap.set(g_lumpinfo[lump].name, i);
        }
    }
    g_skyflatnum = R_FlatNumForName("F_SKY1");
}

int R_FlatNumForName(const string &in name) {
    string key = doomToUpper(name);
    int idx = 0;
    if (g_flatNameMap.get(key, idx)) return idx;
    return 0;
}

const array<uint8>@ R_GetFlatData(int flatNum) {
    if (flatNum < 0 || flatNum >= g_numflats) flatNum = 0;
    if (!g_flatLoaded[flatNum]) {
        g_flatLoaded[flatNum] = true;
        int lump = g_firstflat + flatNum;
        uint pos = W_LumpPos(lump);
        uint sz = W_LumpLength(lump);
        g_flatCache[flatNum].resize(4096);
        for (uint i = 0; i < 4096; ++i) {
            g_flatCache[flatNum][i] = i < sz ? wadU8(pos + i) : 0;
        }
    }
    return g_flatCache[flatNum];
}

void R_InitSprites() {
    g_firstspritelump = W_GetNumForName("S_START") + 1;
    g_lastspritelump = W_GetNumForName("S_END") - 1;
    g_numspritelumps = g_lastspritelump - g_firstspritelump + 1;

    g_spritewidth.resize(uint(g_numspritelumps));
    g_spriteoffset.resize(uint(g_numspritelumps));
    g_spritetopoffset.resize(uint(g_numspritelumps));

    for (int i = 0; i < g_numspritelumps; ++i) {
        int lump = g_firstspritelump + i;
        if (W_LumpLength(lump) >= 8) {
            uint pos = W_LumpPos(lump);
            g_spritewidth[i] = int(wadI16(pos)) << FRACBITS;
            g_spriteoffset[i] = int(wadI16(pos + 4)) << FRACBITS;
            g_spritetopoffset[i] = int(wadI16(pos + 6)) << FRACBITS;
        }
    }

    // Build SpriteDefs for all 138 sprite prefixes
    uint numSpr = g_sprnames.length();
    g_sprites.resize(numSpr);
    for (uint s = 0; s < numSpr; ++s) {
        @g_sprites[s] = SpriteDef();
        g_sprites[s].frames.resize(29);
    }

    map<string, int> prefixMap;
    for (uint s = 0; s < numSpr; ++s) {
        prefixMap.set(g_sprnames[s], int(s));
    }

    for (int i = 0; i < g_numspritelumps; ++i) {
        int lump = g_firstspritelump + i;
        string lname = g_lumpinfo[lump].name;
        if (lname.length() < 6) continue;
        string prefix = lname.substr(0, 4);
        int sprIdx = -1;
        if (!prefixMap.get(prefix, sprIdx)) continue;

        SpriteDef@ def = g_sprites[sprIdx];
        // First frame/rot pair (chars 4, 5)
        int fr1 = int(lname[4]) - 65; // 'A' = 65
        int rot1 = int(lname[5]) - 48; // '0' = 48
        if (fr1 >= 0 && fr1 < 29) {
            if (def.frames[fr1] is null) @def.frames[fr1] = SpriteFrame();
            if (rot1 == 0) {
                def.frames[fr1].rotate = false;
                for (int r = 0; r < 8; ++r) {
                    def.frames[fr1].lump[r] = i;
                    def.frames[fr1].flip[r] = false;
                }
            } else if (rot1 >= 1 && rot1 <= 8) {
                def.frames[fr1].rotate = true;
                def.frames[fr1].lump[rot1 - 1] = i;
                def.frames[fr1].flip[rot1 - 1] = false;
            }
        }

        // Optional mirrored frame/rot pair (chars 6, 7)
        if (lname.length() >= 8) {
            int fr2 = int(lname[6]) - 65;
            int rot2 = int(lname[7]) - 48;
            if (fr2 >= 0 && fr2 < 29) {
                if (def.frames[fr2] is null) @def.frames[fr2] = SpriteFrame();
                if (rot2 == 0) {
                    def.frames[fr2].rotate = false;
                    for (int r = 0; r < 8; ++r) {
                        def.frames[fr2].lump[r] = i;
                        def.frames[fr2].flip[r] = true;
                    }
                } else if (rot2 >= 1 && rot2 <= 8) {
                    def.frames[fr2].rotate = true;
                    def.frames[fr2].lump[rot2 - 1] = i;
                    def.frames[fr2].flip[rot2 - 1] = true;
                }
            }
        }
    }
}

void R_InitSkyMap() {
    if (g_gamemode == GM_COMMERCIAL) {
        if (g_gamemap < 12) g_skytexture = R_TextureNumForName("SKY1");
        else if (g_gamemap < 21) g_skytexture = R_TextureNumForName("SKY2");
        else g_skytexture = R_TextureNumForName("SKY3");
    } else {
        if (g_gameepisode == 1) g_skytexture = R_TextureNumForName("SKY1");
        else if (g_gameepisode == 2) g_skytexture = R_TextureNumForName("SKY2");
        else if (g_gameepisode == 3) g_skytexture = R_TextureNumForName("SKY3");
        else g_skytexture = R_TextureNumForName("SKY4");
    }
    g_skytexturemid = 100 * FRACUNIT;
}

void R_InitData() {
    R_InitColormaps();
    R_InitTextures();
    R_InitFlats();
    R_InitSprites();
    R_InitSkyMap();
}
