// ============================================================================
// 30_GpuRenderer.as — Hardware GPU 3D Renderer for Flarial V3
//
// Offloads 3D projection, clipping, depth-buffering, and rasterization to the
// GPU via overUiTransaction + pushProjMat/pushViewMat + cached WorldMeshes.
// Supports two GPU modes:
//   - DETAIL_GPU_FLAT  (6): Fast flat-shaded 3D geometry (1 quad/wall)
//   - DETAIL_GPU_TEXEL (7): Baked texel-grid 3D geometry (WAD textures baked
//                           into cached VRAM WorldMeshes once on level load!)
// ============================================================================

bool R_IsGpuMode() {
    return g_detailMode == DETAIL_GPU_FLAT || g_detailMode == DETAIL_GPU_TEXEL;
}

class GpuMeshChunk {
    WorldMesh@ mesh;
    array<WorldVertex> verts;
    array<uint> inds;
    bool dirty = true;
}

class GpuSpriteQuad {
    float x0 = 0.0f;
    float x1 = 0.0f;
    float y0 = 0.0f;
    float y1 = 0.0f;
    uint8 palIdx = 0;
}

class GpuSpriteCacheEntry {
    bool built = false;
    int width = 0;
    int height = 0;
    int leftoffset = 0;
    int topoffset = 0;
    array<GpuSpriteQuad> quads;
}

// Level geometry state
int g_gpuBuiltLevelKey = -1;
int g_gpuBuiltDetailMode = -1;
array<GpuMeshChunk@> g_gpuStaticChunks;
GpuMeshChunk@ g_gpuDynChunk = null;
GpuMeshChunk@ g_gpuSpriteChunk = null;
GpuMeshChunk@ g_gpuWeaponChunk = null;
GpuMeshChunk@ g_gpuStatusChunk = null;
GpuMeshChunk@ g_gpuMaskChunk = null;
uint g_gpuStatusHash = 0;

array<int> g_gpuSectorFloor;
array<int> g_gpuSectorCeil;
array<int> g_gpuSectorLight;
array<bool> g_gpuSectorDynamic;

// Cached BSP-clipped convex polygons per subsector (flat arrays of x, y)
array<array<float>> g_gpuSubPolyX;
array<array<float>> g_gpuSubPolyY;
bool g_gpuSubPolysBuilt = false;

// Average palette color cache for textures & flats (index -> Vec3 RGB 0..1)
array<Vec3> g_gpuTexAvgRgb;
array<bool> g_gpuTexAvgValid;
array<Vec3> g_gpuFlatAvgRgb;
array<bool> g_gpuFlatAvgValid;

// Sprite billboard quad cache (keyed by sprite lump index relative to g_firstspritelump)
array<GpuSpriteCacheEntry@> g_gpuSpriteCache;

// Current frame GPU render parameters (shared with overUiTransaction callback)
float g_gpuVpW = 0.0f;
float g_gpuVpH = 0.0f;
float g_gpuOriginX = 0.0f;
float g_gpuOriginY = 0.0f;
float g_gpuDispW = 0.0f;
float g_gpuDispH = 0.0f;
int g_gpuChunkStart = 0;
int g_gpuChunkEnd = 0;
Matrix g_gpuViewMat;
Matrix g_gpuProjMat;

const uint GPU_MAX_CHUNK_QUADS = 14000; // 56,000 verts / 84,000 inds (< 65,536 limit)

void R_GpuInvalidateLevel() {
    g_gpuBuiltLevelKey = -1;
    g_gpuBuiltDetailMode = -1;
    g_gpuSubPolysBuilt = false;
    g_gpuStaticChunks.resize(0);
    g_gpuSectorFloor.resize(0);
    g_gpuSectorCeil.resize(0);
    g_gpuSectorLight.resize(0);
    g_gpuSectorDynamic.resize(0);
}

Vec3 R_GpuPaletteRgb(uint8 idx) {
    const Vec4 c = g_paletteRgba[idx];
    return Vec3(c.x, c.y, c.z);
}

Vec4 R_GpuShadeColor(const Vec3 &in baseRgb, int lightLevel, float contrast) {
    // Map DOOM lightlevel (0..255) + extralight + wall contrast to brightness
    int ll = clampInt(lightLevel + (g_extralight << 4), 0, 255);
    float b = (float(ll) / 255.0f) * contrast;
    // Slight ambient floor so dark corridors remain readable like DOOM's colormap
    b = 0.08f + b * 0.92f;
    if (b > 1.0f) b = 1.0f;
    if (b < 0.04f) b = 0.04f;
    // Apply invulnerability / palette tint subtly
    float r = baseRgb.x * b;
    float g = baseRgb.y * b;
    float bl = baseRgb.z * b;
    if (g_player.fixedcolormap > 0) {
        float lum = 0.299f * r + 0.587f * g + 0.114f * bl;
        r = 1.0f - lum; g = 1.0f - lum; bl = 1.0f - lum;
    }
    return Vec4(r, g, bl, 1.0f);
}

Vec3 R_GpuGetTexAvgRgb(int texnum) {
    if (texnum <= 0 || uint(texnum) >= g_textures.length()) return Vec3(0.5f, 0.5f, 0.5f);
    if (g_gpuTexAvgValid.length() != g_textures.length()) {
        g_gpuTexAvgRgb.resize(g_textures.length());
        g_gpuTexAvgValid.resize(g_textures.length());
        for (uint i = 0; i < g_gpuTexAvgValid.length(); ++i) g_gpuTexAvgValid[i] = false;
    }
    if (g_gpuTexAvgValid[texnum]) return g_gpuTexAvgRgb[texnum];

    DoomTexture@ tex = g_textures[texnum];
    R_EnsureTextureBuilt(tex);
    float sr = 0.0f, sg = 0.0f, sb = 0.0f;
    int cnt = 0;
    int stepX = tex.width > 16 ? tex.width / 16 : 1;
    int stepY = tex.height > 16 ? tex.height / 16 : 1;
    for (int x = 0; x < tex.width; x += stepX) {
        int colOff = x * tex.height;
        for (int y = 0; y < tex.height; y += stepY) {
            if (tex.opaque[colOff + y] == 0) continue;
            uint8 p = tex.pixels[colOff + y];
            const Vec4 pc = g_paletteRgba[p];
            sr += pc.x; sg += pc.y; sb += pc.z;
            cnt++;
        }
    }
    Vec3 avg = cnt > 0 ? Vec3(sr / float(cnt), sg / float(cnt), sb / float(cnt)) : Vec3(0.45f, 0.45f, 0.45f);
    g_gpuTexAvgRgb[texnum] = avg;
    g_gpuTexAvgValid[texnum] = true;
    return avg;
}

Vec3 R_GpuGetFlatAvgRgb(int flatnum) {
    if (flatnum < 0 || flatnum >= g_numflats) return Vec3(0.35f, 0.35f, 0.35f);
    if (int(g_gpuFlatAvgValid.length()) != g_numflats) {
        g_gpuFlatAvgRgb.resize(g_numflats);
        g_gpuFlatAvgValid.resize(g_numflats);
        for (int i = 0; i < g_numflats; ++i) g_gpuFlatAvgValid[i] = false;
    }
    if (g_gpuFlatAvgValid[flatnum]) return g_gpuFlatAvgRgb[flatnum];

    const array<uint8>@ flat = R_GetFlatData(flatnum);
    float sr = 0.0f, sg = 0.0f, sb = 0.0f;
    int cnt = 0;
    for (int y = 0; y < 64; y += 4) {
        int row = y << 6;
        for (int x = 0; x < 64; x += 4) {
            uint8 p = flat[row | x];
            const Vec4 pc = g_paletteRgba[p];
            sr += pc.x; sg += pc.y; sb += pc.z;
            cnt++;
        }
    }
    Vec3 avg = cnt > 0 ? Vec3(sr / float(cnt), sg / float(cnt), sb / float(cnt)) : Vec3(0.35f, 0.35f, 0.35f);
    g_gpuFlatAvgRgb[flatnum] = avg;
    g_gpuFlatAvgValid[flatnum] = true;
    return avg;
}

Vec3 R_GpuSampleTexBlockRgb(DoomTexture@ tex, int u0, int u1, int v0, int v1) {
    float sr = 0.0f, sg = 0.0f, sb = 0.0f;
    int cnt = 0;
    int w = tex.width;
    int h = tex.height;
    int wmask = tex.widthmask;
    int su = (u1 - u0) > 4 ? (u1 - u0) / 4 : 1;
    int sv = (v1 - v0) > 4 ? (v1 - v0) / 4 : 1;
    if (su < 1) su = 1;
    if (sv < 1) sv = 1;
    for (int u = u0; u < u1; u += su) {
        int colOff = (u & wmask) * h;
        for (int v = v0; v < v1; v += sv) {
            int r = v % h;
            if (r < 0) r += h;
            if (tex.opaque[colOff + r] == 0) continue;
            uint8 p = tex.pixels[colOff + r];
            const Vec4 pc = g_paletteRgba[p];
            sr += pc.x; sg += pc.y; sb += pc.z;
            cnt++;
        }
    }
    if (cnt == 0) return Vec3(-1.0f, -1.0f, -1.0f);
    return Vec3(sr / float(cnt), sg / float(cnt), sb / float(cnt));
}

// ============================================================================
// Chunk Geometry Emitter Helpers
// ============================================================================
GpuMeshChunk@ R_GpuAllocChunk(array<GpuMeshChunk@>@ list) {
    if (list.length() > 0) {
        GpuMeshChunk@ last = list[list.length() - 1];
        if (last.verts.length() + 4 <= GPU_MAX_CHUNK_QUADS * 4) return last;
    }
    GpuMeshChunk@ ch = GpuMeshChunk();
    @ch.mesh = createWorldMesh();
    ch.dirty = true;
    list.insertLast(ch);
    return ch;
}

void R_GpuPushQuad(GpuMeshChunk@ ch, const Vec3 &in p0, const Vec3 &in p1, const Vec3 &in p2, const Vec3 &in p3, const Vec4 &in col) {
    uint base = ch.verts.length();
    WorldVertex v0; v0.position = p0; v0.color = col;
    WorldVertex v1; v1.position = p1; v1.color = col;
    WorldVertex v2; v2.position = p2; v2.color = col;
    WorldVertex v3; v3.position = p3; v3.color = col;
    ch.verts.insertLast(v0);
    ch.verts.insertLast(v1);
    ch.verts.insertLast(v2);
    ch.verts.insertLast(v3);
    ch.inds.insertLast(base);
    ch.inds.insertLast(base + 1);
    ch.inds.insertLast(base + 2);
    ch.inds.insertLast(base);
    ch.inds.insertLast(base + 2);
    ch.inds.insertLast(base + 3);
}

void R_GpuPushTri(GpuMeshChunk@ ch, const Vec3 &in p0, const Vec3 &in p1, const Vec3 &in p2, const Vec4 &in col) {
    uint base = ch.verts.length();
    WorldVertex v0; v0.position = p0; v0.color = col;
    WorldVertex v1; v1.position = p1; v1.color = col;
    WorldVertex v2; v2.position = p2; v2.color = col;
    ch.verts.insertLast(v0);
    ch.verts.insertLast(v1);
    ch.verts.insertLast(v2);
    ch.inds.insertLast(base);
    ch.inds.insertLast(base + 1);
    ch.inds.insertLast(base + 2);
}

// ============================================================================
// Exact BSP Convex Polygon Builder for Watertight SubSector Floors & Ceilings
// ============================================================================
void R_GpuClipPolyHalfPlane(const array<float> &in inX, const array<float> &in inY,
                            float px, float py, float dx, float dy, bool keepFront,
                            array<float> &out outX, array<float> &outY) {
    outX.resize(0);
    outY.resize(0);
    int n = int(inX.length());
    if (n < 3) return;
    // Signed distance to partition line: front (side 0) has dy*(x - px) - dx*(y - py) >= 0
    float sign = keepFront ? 1.0f : -1.0f;
    for (int i = 0; i < n; ++i) {
        int j = (i + 1) % n;
        float x0 = inX[i], y0 = inY[i];
        float x1 = inX[j], y1 = inY[j];
        float d0 = (dy * (x0 - px) - dx * (y0 - py)) * sign;
        float d1 = (dy * (x1 - px) - dx * (y1 - py)) * sign;
        bool in0 = (d0 >= -0.01f);
        bool in1 = (d1 >= -0.01f);
        if (in0) {
            outX.insertLast(x0);
            outY.insertLast(y0);
        }
        if (in0 != in1) {
            float denom = d0 - d1;
            float t = (denom > 1e-6f || denom < -1e-6f) ? (d0 / denom) : 0.5f;
            if (t < 0.0f) t = 0.0f;
            if (t > 1.0f) t = 1.0f;
            outX.insertLast(x0 + (x1 - x0) * t);
            outY.insertLast(y0 + (y1 - y0) * t);
        }
    }
}

void R_GpuBuildSubPolysRec(int nodeNum, const array<float> &in polyX, const array<float> &in polyY) {
    if (polyX.length() < 3) return;
    if ((nodeNum & NF_SUBSECTOR) != 0) {
        int ssIdx = nodeNum & ~NF_SUBSECTOR;
        if (ssIdx < 0 || uint(ssIdx) >= g_subsectors.length()) return;
        SubSector@ ss = g_subsectors[ssIdx];
        array<float> cx = polyX;
        array<float> cy = polyY;
        array<float> nx, ny;

        // Clip against every seg in this subsector (front side = inside subsector)
        for (int i = 0; i < ss.numlines; ++i) {
            Seg@ seg = g_segs[ss.firstline + i];
            float x1 = float(seg.v1.x) / 65536.0f;
            float y1 = float(seg.v1.y) / 65536.0f;
            float dx = float(seg.v2.x - seg.v1.x) / 65536.0f;
            float dy = float(seg.v2.y - seg.v1.y) / 65536.0f;
            R_GpuClipPolyHalfPlane(cx, cy, x1, y1, dx, dy, true, nx, ny);
            cx = nx;
            cy = ny;
            if (cx.length() < 3) break;
        }
        g_gpuSubPolyX[ssIdx] = cx;
        g_gpuSubPolyY[ssIdx] = cy;
        return;
    }

    if (nodeNum < 0 || uint(nodeNum) >= g_nodes.length()) return;
    BspNode@ node = g_nodes[nodeNum];
    float px = float(node.x) / 65536.0f;
    float py = float(node.y) / 65536.0f;
    float dx = float(node.dx) / 65536.0f;
    float dy = float(node.dy) / 65536.0f;

    array<float> fx, fy, bx, by;
    R_GpuClipPolyHalfPlane(polyX, polyY, px, py, dx, dy, true, fx, fy);
    R_GpuClipPolyHalfPlane(polyX, polyY, px, py, dx, dy, false, bx, by);
    R_GpuBuildSubPolysRec(node.child0, fx, fy);
    R_GpuBuildSubPolysRec(node.child1, bx, by);
}

void R_GpuEnsureSubPolys() {
    if (g_gpuSubPolysBuilt) return;
    g_gpuSubPolysBuilt = true;
    uint n = g_subsectors.length();
    g_gpuSubPolyX.resize(n);
    g_gpuSubPolyY.resize(n);
    if (n == 0 || g_nodes.length() == 0) return;

    // Compute tight map AABB from vertices
    float minX = 1e9f, maxX = -1e9f, minY = 1e9f, maxY = -1e9f;
    for (uint i = 0; i < g_vertexes.length(); ++i) {
        float x = float(g_vertexes[i].x) / 65536.0f;
        float y = float(g_vertexes[i].y) / 65536.0f;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
    }
    minX -= 64.0f; maxX += 64.0f; minY -= 64.0f; maxY += 64.0f;
    array<float> rootX = { minX, maxX, maxX, minX };
    array<float> rootY = { minY, minY, maxY, maxY };
    R_GpuBuildSubPolysRec(int(g_nodes.length()) - 1, rootX, rootY);
}

// ============================================================================
// Wall & Flat Geometry Emitters (Flat-Shaded or Baked Texel-Grid)
// ============================================================================
void R_GpuEmitWall(array<GpuMeshChunk@>@ targetChunks, float x1, float y1, float x2, float y2,
                   float zBot, float zTop, int texnum, int lightLevel, float contrast,
                   float texOfsX, float texOfsY, bool useTexelGrid) {
    if (zTop <= zBot + 0.1f || texnum <= 0 || uint(texnum) >= g_textures.length()) return;

    float dx = x2 - x1;
    float dy = y2 - y1;
    float wallLen = sqrt(dx * dx + dy * dy);
    float wallH = zTop - zBot;
    if (wallLen < 0.1f) return;

    if (!useTexelGrid) {
        GpuMeshChunk@ ch = R_GpuAllocChunk(targetChunks);
        Vec4 col = R_GpuShadeColor(R_GpuGetTexAvgRgb(texnum), lightLevel, contrast);
        R_GpuPushQuad(ch, Vec3(x1, y1, zBot), Vec3(x2, y2, zBot), Vec3(x2, y2, zTop), Vec3(x1, y1, zTop), col);
        return;
    }

    // Baked Texel-Grid: subdivide wall into ~8x8 map-unit quads sampled from the WAD texture!
    DoomTexture@ tex = g_textures[texnum];
    R_EnsureTextureBuilt(tex);

    float tileW = 8.0f;
    float tileH = 8.0f;
    int cols = int(wallLen / tileW + 0.99f);
    int rows = int(wallH / tileH + 0.99f);
    if (cols < 1) cols = 1;
    if (rows < 1) rows = 1;
    if (cols > 32) cols = 32;
    if (rows > 24) rows = 24;

    for (int r = 0; r < rows; ++r) {
        float fr0 = float(r) / float(rows);
        float fr1 = float(r + 1) / float(rows);
        float zb = zBot + wallH * fr0;
        float zt = zBot + wallH * fr1;
        // DOOM texture V increases downward from zTop
        int v0 = int(texOfsY + (zTop - zt));
        int v1 = int(texOfsY + (zTop - zb));
        if (v1 <= v0) v1 = v0 + 1;

        for (int c = 0; c < cols; ++c) {
            float fc0 = float(c) / float(cols);
            float fc1 = float(c + 1) / float(cols);
            float ax = x1 + dx * fc0, ay = y1 + dy * fc0;
            float bx = x1 + dx * fc1, by = y1 + dy * fc1;
            int u0 = int(texOfsX + wallLen * fc0);
            int u1 = int(texOfsX + wallLen * fc1);
            if (u1 <= u0) u1 = u0 + 1;

            Vec3 sampleRgb = R_GpuSampleTexBlockRgb(tex, u0, u1, v0, v1);
            if (sampleRgb.x < 0.0f) continue; // transparent texel block (e.g. midtexture grate)
            GpuMeshChunk@ ch = R_GpuAllocChunk(targetChunks);
            Vec4 col = R_GpuShadeColor(sampleRgb, lightLevel, contrast);
            R_GpuPushQuad(ch, Vec3(ax, ay, zb), Vec3(bx, by, zb), Vec3(bx, by, zt), Vec3(ax, ay, zt), col);
        }
    }
}

void R_GpuEmitLineWalls(array<GpuMeshChunk@>@ targetChunks, LineDef@ ld, bool useTexelGrid) {
    if (ld is null || ld.sidenum0 < 0) return;
    SideDef@ s0 = g_sides[ld.sidenum0];
    Sector@ front = s0.sector;
    if (front is null) return;

    float x1 = float(ld.v1.x) / 65536.0f;
    float y1 = float(ld.v1.y) / 65536.0f;
    float x2 = float(ld.v2.x) / 65536.0f;
    float y2 = float(ld.v2.y) / 65536.0f;

    // Classic DOOM fake contrast (N/S vs E/W walls)
    float contrast = 1.0f;
    if (ld.v1.y == ld.v2.y) contrast = 0.88f;
    else if (ld.v1.x == ld.v2.x) contrast = 1.12f;

    float fFloor = float(front.floorheight) / 65536.0f;
    float fCeil = float(front.ceilingheight) / 65536.0f;
    float ofsX0 = float(s0.textureoffset) / 65536.0f;
    float ofsY0 = float(s0.rowoffset) / 65536.0f;

    if (ld.sidenum1 < 0) {
        // 1-sided solid wall
        int mid = g_texturetranslation[s0.midtexture];
        R_GpuEmitWall(targetChunks, x1, y1, x2, y2, fFloor, fCeil, mid, front.lightlevel, contrast, ofsX0, ofsY0, useTexelGrid);
        return;
    }

    SideDef@ s1 = g_sides[ld.sidenum1];
    Sector@ back = s1.sector;
    if (back is null) return;

    float bFloor = float(back.floorheight) / 65536.0f;
    float bCeil = float(back.ceilingheight) / 65536.0f;
    float ofsX1 = float(s1.textureoffset) / 65536.0f;
    float ofsY1 = float(s1.rowoffset) / 65536.0f;

    // Front upper wall (skip sky-to-sky ceiling hack, just like DOOM!)
    if (fCeil > bCeil && !(front.ceilingpic == g_skyflatnum && back.ceilingpic == g_skyflatnum)) {
        int top = g_texturetranslation[s0.toptexture];
        R_GpuEmitWall(targetChunks, x1, y1, x2, y2, bCeil, fCeil, top, front.lightlevel, contrast, ofsX0, ofsY0, useTexelGrid);
    }
    // Front lower wall
    if (bFloor > fFloor) {
        int bot = g_texturetranslation[s0.bottomtexture];
        R_GpuEmitWall(targetChunks, x1, y1, x2, y2, fFloor, bFloor, bot, front.lightlevel, contrast, ofsX0, ofsY0, useTexelGrid);
    }
    // Back upper wall
    if (bCeil > fCeil && !(front.ceilingpic == g_skyflatnum && back.ceilingpic == g_skyflatnum)) {
        int top = g_texturetranslation[s1.toptexture];
        R_GpuEmitWall(targetChunks, x2, y2, x1, y1, fCeil, bCeil, top, back.lightlevel, contrast, ofsX1, ofsY1, useTexelGrid);
    }
    // Back lower wall
    if (fFloor > bFloor) {
        int bot = g_texturetranslation[s1.bottomtexture];
        R_GpuEmitWall(targetChunks, x2, y2, x1, y1, bFloor, fFloor, bot, back.lightlevel, contrast, ofsX1, ofsY1, useTexelGrid);
    }
    // Masked midtextures (grates / railings)
    if (s0.midtexture > 0) {
        float lo = fFloor > bFloor ? fFloor : bFloor;
        float hi = fCeil < bCeil ? fCeil : bCeil;
        R_GpuEmitWall(targetChunks, x1, y1, x2, y2, lo, hi, g_texturetranslation[s0.midtexture], front.lightlevel, contrast, ofsX0, ofsY0, true);
    }
}

void R_GpuEmitSubSectorFlats(array<GpuMeshChunk@>@ targetChunks, int ssIdx) {
    SubSector@ ss = g_subsectors[ssIdx];
    if (ss is null || ss.sector is null) return;
    const array<float>@ px = g_gpuSubPolyX[ssIdx];
    const array<float>@ py = g_gpuSubPolyY[ssIdx];
    int n = int(px.length());
    if (n < 3) return;

    Sector@ sec = ss.sector;
    float fz = float(sec.floorheight) / 65536.0f;
    float cz = float(sec.ceilingheight) / 65536.0f;

    // Floor polygon (triangle fan)
    if (sec.floorpic != g_skyflatnum) {
        Vec4 fcol = R_GpuShadeColor(R_GpuGetFlatAvgRgb(sec.floorpic), sec.lightlevel, 0.96f);
        GpuMeshChunk@ ch = R_GpuAllocChunk(targetChunks);
        Vec3 p0(px[0], py[0], fz);
        for (int i = 1; i + 1 < n; ++i) {
            if (ch.verts.length() + 3 > GPU_MAX_CHUNK_QUADS * 4) @ch = R_GpuAllocChunk(targetChunks);
            R_GpuPushTri(ch, p0, Vec3(px[i], py[i], fz), Vec3(px[i + 1], py[i + 1], fz), fcol);
        }
    }

    // Ceiling polygon (skip sky flat so GPU sky backdrop shines through!)
    if (sec.ceilingpic != g_skyflatnum) {
        Vec4 ccol = R_GpuShadeColor(R_GpuGetFlatAvgRgb(sec.ceilingpic), sec.lightlevel, 0.92f);
        GpuMeshChunk@ ch = R_GpuAllocChunk(targetChunks);
        Vec3 p0(px[0], py[0], cz);
        for (int i = 1; i + 1 < n; ++i) {
            if (ch.verts.length() + 3 > GPU_MAX_CHUNK_QUADS * 4) @ch = R_GpuAllocChunk(targetChunks);
            R_GpuPushTri(ch, p0, Vec3(px[i + 1], py[i + 1], cz), Vec3(px[i], py[i], cz), ccol);
        }
    }
}

void R_GpuBuildLevelMeshes(bool rebuildStatic, bool rebuildDyn) {
    R_GpuEnsureSubPolys();
    bool useTexelGrid = (g_detailMode == DETAIL_GPU_TEXEL);

    if (rebuildStatic) {
        g_gpuStaticChunks.resize(0);
        // Emit static walls
        for (uint i = 0; i < g_lines.length(); ++i) {
            LineDef@ ld = g_lines[i];
            if (ld.sidenum0 < 0) continue;
            int s0 = g_sides[ld.sidenum0].sector.index;
            int s1 = (ld.sidenum1 >= 0 && g_sides[ld.sidenum1].sector !is null) ? g_sides[ld.sidenum1].sector.index : -1;
            if (g_gpuSectorDynamic[s0] || (s1 >= 0 && g_gpuSectorDynamic[s1])) continue;
            R_GpuEmitLineWalls(g_gpuStaticChunks, ld, useTexelGrid);
        }
        // Emit static subsector flats
        for (uint i = 0; i < g_subsectors.length(); ++i) {
            Sector@ sec = g_subsectors[i].sector;
            if (sec is null || g_gpuSectorDynamic[sec.index]) continue;
            R_GpuEmitSubSectorFlats(g_gpuStaticChunks, int(i));
        }
        DLogInfo("gpu", "Built static GPU level meshes: chunks=" + formatUInt(g_gpuStaticChunks.length()) +
                 " mode=" + (useTexelGrid ? "TEXEL" : "FLAT"), true);
    }

    if (rebuildDyn) {
        if (g_gpuDynChunk is null) {
            @g_gpuDynChunk = GpuMeshChunk();
            @g_gpuDynChunk.mesh = createWorldMesh();
        }
        g_gpuDynChunk.verts.resize(0);
        g_gpuDynChunk.inds.resize(0);
        g_gpuDynChunk.dirty = true;

        array<GpuMeshChunk@> dynList = { g_gpuDynChunk };
        for (uint i = 0; i < g_lines.length(); ++i) {
            LineDef@ ld = g_lines[i];
            if (ld.sidenum0 < 0) continue;
            int s0 = g_sides[ld.sidenum0].sector.index;
            int s1 = (ld.sidenum1 >= 0 && g_sides[ld.sidenum1].sector !is null) ? g_sides[ld.sidenum1].sector.index : -1;
            if (!g_gpuSectorDynamic[s0] && (s1 < 0 || !g_gpuSectorDynamic[s1])) continue;
            R_GpuEmitLineWalls(dynList, ld, useTexelGrid);
        }
        for (uint i = 0; i < g_subsectors.length(); ++i) {
            Sector@ sec = g_subsectors[i].sector;
            if (sec is null || !g_gpuSectorDynamic[sec.index]) continue;
            R_GpuEmitSubSectorFlats(dynList, int(i));
        }
    }
}

void R_GpuSyncLevelState() {
    int levelKey = g_gameepisode * 100 + g_gamemap;
    int numSec = int(g_sectors.length());
    bool fullRebuild = (levelKey != g_gpuBuiltLevelKey || int(g_detailMode) != g_gpuBuiltDetailMode || int(g_gpuSectorFloor.length()) != numSec);

    if (fullRebuild) {
        g_gpuBuiltLevelKey = levelKey;
        g_gpuBuiltDetailMode = int(g_detailMode);
        g_gpuSubPolysBuilt = false;
        g_gpuSectorFloor.resize(numSec);
        g_gpuSectorCeil.resize(numSec);
        g_gpuSectorLight.resize(numSec);
        g_gpuSectorDynamic.resize(numSec);
        for (int i = 0; i < numSec; ++i) {
            g_gpuSectorFloor[i] = g_sectors[i].floorheight;
            g_gpuSectorCeil[i] = g_sectors[i].ceilingheight;
            g_gpuSectorLight[i] = g_sectors[i].lightlevel;
            g_gpuSectorDynamic[i] = false;
        }
        R_GpuBuildLevelMeshes(true, true);
        return;
    }

    // Detect any moving doors, elevators, crushers, or blinking lights
    bool newlyDynamic = false;
    bool dynChanged = false;
    for (int i = 0; i < numSec; ++i) {
        Sector@ s = g_sectors[i];
        if (s.floorheight != g_gpuSectorFloor[i] || s.ceilingheight != g_gpuSectorCeil[i] || s.lightlevel != g_gpuSectorLight[i]) {
            g_gpuSectorFloor[i] = s.floorheight;
            g_gpuSectorCeil[i] = s.ceilingheight;
            g_gpuSectorLight[i] = s.lightlevel;
            if (!g_gpuSectorDynamic[i]) {
                g_gpuSectorDynamic[i] = true;
                newlyDynamic = true;
            }
            dynChanged = true;
        }
    }
    if (newlyDynamic || dynChanged) {
        R_GpuBuildLevelMeshes(newlyDynamic, true);
    }
}

// ============================================================================
// GPU World Sprites (Cached Coarse RLE Pixel-Art Billboards per Sprite Lump!)
// ============================================================================
GpuSpriteCacheEntry@ R_GpuGetSpriteTemplate(int lump) {
    if (lump < 0 || lump >= g_numspritelumps) return null;
    if (int(g_gpuSpriteCache.length()) != g_numspritelumps) {
        g_gpuSpriteCache.resize(g_numspritelumps);
    }
    if (g_gpuSpriteCache[lump] !is null && g_gpuSpriteCache[lump].built) return g_gpuSpriteCache[lump];

    GpuSpriteCacheEntry@ ent = GpuSpriteCacheEntry();
    ent.built = true;
    @g_gpuSpriteCache[lump] = ent;

    DoomPatch@ patch = V_CachePatchNum(g_firstspritelump + lump);
    if (patch is null || patch.width <= 0 || patch.height <= 0) return ent;

    ent.width = patch.width;
    ent.height = patch.height;
    ent.leftoffset = patch.leftoffset;
    ent.topoffset = patch.topoffset;

    // Decode patch into a small temporary grid (downsampled to max 20x20 for fast GPU billboards)
    int gw = patch.width > 20 ? 20 : patch.width;
    int gh = patch.height > 20 ? 20 : patch.height;
    array<int16> grid(gw * gh, -1);

    for (int gx = 0; gx < gw; ++gx) {
        int col = (gx * patch.width) / gw;
        uint cpos = patch.lumpPos + uint(patch.columnofs[col]);
        while (true) {
            uint8 topdelta = wadU8(cpos);
            if (topdelta == 0xff) break;
            uint8 count = wadU8(cpos + 1);
            uint srcPos = cpos + 3;
            for (int r = 0; r < int(count); ++r) {
                int py = int(topdelta) + r;
                int gy = (py * gh) / patch.height;
                if (gy >= 0 && gy < gh) {
                    grid[gy * gw + gx] = int16(wadU8(srcPos + uint(r)));
                }
            }
            cpos += uint(count) + 4;
        }
    }

    // Horizontal RLE merge into billboard-local quads (x in [-leftoffset, width-leftoffset], y in [topoffset-height, topoffset])
    float cellW = float(patch.width) / float(gw);
    float cellH = float(patch.height) / float(gh);
    for (int gy = 0; gy < gh; ++gy) {
        float yTop = float(patch.topoffset) - float(gy) * cellH;
        float yBot = float(patch.topoffset) - float(gy + 1) * cellH;
        int row = gy * gw;
        int gx = 0;
        while (gx < gw) {
            int16 p = grid[row + gx];
            if (p < 0) { gx++; continue; }
            int xStart = gx;
            gx++;
            while (gx < gw && grid[row + gx] == p) gx++;
            GpuSpriteQuad q;
            q.x0 = float(xStart) * cellW - float(patch.leftoffset);
            q.x1 = float(gx) * cellW - float(patch.leftoffset);
            q.y0 = yBot;
            q.y1 = yTop;
            q.palIdx = uint8(p);
            ent.quads.insertLast(q);
        }
    }
    return ent;
}

void R_GpuBuildSprites(float eyeX, float eyeY, float rightX, float rightY, float fwdX, float fwdY) {
    if (g_gpuSpriteChunk is null) {
        @g_gpuSpriteChunk = GpuMeshChunk();
        @g_gpuSpriteChunk.mesh = createWorldMesh();
    }
    g_gpuSpriteChunk.verts.resize(0);
    g_gpuSpriteChunk.inds.resize(0);
    g_gpuSpriteChunk.dirty = true;

    for (uint s = 0; s < g_sectors.length(); ++s) {
        Mobj@ mo = g_sectors[s].thinglist;
        while (mo !is null) {
            Mobj@ nextMo = mo.snext;
            if (mo is g_player.mo || mo.sprite < 0 || uint(mo.sprite) >= g_sprites.length()) { @mo = nextMo; continue; }

            float mx = float(mo.x) / 65536.0f;
            float my = float(mo.y) / 65536.0f;
            float mz = float(mo.z) / 65536.0f;
            float dx = mx - eyeX;
            float dy = my - eyeY;
            float depth = dx * fwdX + dy * fwdY;
            if (depth < 8.0f || depth > 2200.0f) { @mo = nextMo; continue; }

            float side = dx * rightX + dy * rightY;
            if (side > depth * 1.4f || side < -depth * 1.4f) { @mo = nextMo; continue; }

            SpriteDef@ sprdef = g_sprites[mo.sprite];
            int frameIdx = mo.frame & FF_FRAMEMASK;
            if (frameIdx < 0 || uint(frameIdx) >= sprdef.frames.length()) { @mo = nextMo; continue; }
            SpriteFrame@ sprframe = sprdef.frames[frameIdx];
            if (sprframe is null) { @mo = nextMo; continue; }

            int lump;
            bool flip;
            if (sprframe.rotate) {
                uint ang = R_PointToAngle2(g_player.mo.x, g_player.mo.y, mo.x, mo.y);
                uint rot = (ang - mo.angle + (ANG45 / 2) * 9) >> 29;
                lump = sprframe.lump[rot & 7];
                flip = sprframe.flip[rot & 7];
            } else {
                lump = sprframe.lump[0];
                flip = sprframe.flip[0];
            }
            GpuSpriteCacheEntry@ ent = R_GpuGetSpriteTemplate(lump);
            if (ent is null || ent.quads.length() == 0) { @mo = nextMo; continue; }

            int light = 255;
            if ((mo.frame & FF_FULLBRIGHT) == 0 && mo.subsector !is null && mo.subsector.sector !is null) {
                light = mo.subsector.sector.lightlevel;
            }
            bool shadow = ((mo.flags & MF_SHADOW) != 0);

            for (uint q = 0; q < ent.quads.length(); ++q) {
                if (g_gpuSpriteChunk.verts.length() + 4 > GPU_MAX_CHUNK_QUADS * 4) return;
                const GpuSpriteQuad@ sq = ent.quads[q];
                float u0 = flip ? -sq.x1 : sq.x0;
                float u1 = flip ? -sq.x0 : sq.x1;
                Vec3 p0(mx + rightX * u0, my + rightY * u0, mz + sq.y0);
                Vec3 p1(mx + rightX * u1, my + rightY * u1, mz + sq.y0);
                Vec3 p2(mx + rightX * u1, my + rightY * u1, mz + sq.y1);
                Vec3 p3(mx + rightX * u0, my + rightY * u0, mz + sq.y1);
                Vec4 col = R_GpuShadeColor(R_GpuPaletteRgb(sq.palIdx), light, 1.0f);
                if (shadow) { col = Vec4(col.x * 0.25f, col.y * 0.25f, col.z * 0.25f, col.w); }
                R_GpuPushQuad(g_gpuSpriteChunk, p0, p1, p2, p3, col);
            }
            @mo = nextMo;
        }
    }
}

// ============================================================================
// GPU 2D Weapon PSprite Overlay (Direct RLE from WAD Patch, Zero FB Clear!)
// ============================================================================
void R_GpuBuildWeaponOverlay(float originX, float originY, float dispW, float dispH) {
    if (g_gpuWeaponChunk is null) {
        @g_gpuWeaponChunk = GpuMeshChunk();
        @g_gpuWeaponChunk.mesh = createWorldMesh();
    }
    g_gpuWeaponChunk.verts.resize(0);
    g_gpuWeaponChunk.inds.resize(0);
    g_gpuWeaponChunk.dirty = true;

    if (g_player.mo is null || g_player.mo.subsector is null) return;
    int light = g_player.mo.subsector.sector.lightlevel;
    float sx = dispW / 320.0f;
    float sy = dispH / 200.0f;
    int maxY = (g_screenblocks >= 11) ? 200 : 168;

    for (int i = 0; i < NUMPSPRITES; ++i) {
        PspDef@ psp = g_player.psprites[i];
        if (psp.stateNum <= S_NULL) continue;
        StateDef@ st = g_states[psp.stateNum];
        if (st.sprite < 0 || uint(st.sprite) >= g_sprites.length()) continue;
        SpriteDef@ sprdef = g_sprites[st.sprite];
        int frameIdx = st.frame & FF_FRAMEMASK;
        if (frameIdx < 0 || uint(frameIdx) >= sprdef.frames.length()) continue;
        SpriteFrame@ sprframe = sprdef.frames[frameIdx];
        if (sprframe is null) continue;
        int lump = sprframe.lump[0];
        if (lump < 0) continue;

        DoomPatch@ patch = V_CachePatchNum(g_firstspritelump + lump);
        if (patch is null) continue;

        int drawX = (psp.sx >>> FRACBITS) - patch.leftoffset;
        int drawY = (psp.sy >>> FRACBITS) - patch.topoffset + (maxY / 2) - 100;
        int pLight = ((st.frame & FF_FULLBRIGHT) != 0) ? 255 : light;

        // Decode into compact per-patch pixel array for fast horizontal RLE
        int pw = patch.width;
        int ph = patch.height;
        array<int16> buf(pw * ph, -1);
        for (int col = 0; col < pw; ++col) {
            uint cpos = patch.lumpPos + uint(patch.columnofs[col]);
            while (true) {
                uint8 topdelta = wadU8(cpos);
                if (topdelta == 0xff) break;
                uint8 count = wadU8(cpos + 1);
                uint srcPos = cpos + 3;
                for (int r = 0; r < int(count); ++r) {
                    int py = int(topdelta) + r;
                    if (py >= 0 && py < ph) buf[py * pw + col] = int16(wadU8(srcPos + uint(r)));
                }
                cpos += uint(count) + 4;
            }
        }

        for (int py = 0; py < ph; ++py) {
            int sy320 = drawY + py;
            if (sy320 < 0 || sy320 >= maxY) continue;
            float yTop = originY + float(200 - sy320) * sy;
            float yBot = yTop - sy;
            int row = py * pw;
            int px = 0;
            while (px < pw) {
                int16 p = buf[row + px];
                if (p < 0) { px++; continue; }
                int xStart = px;
                px++;
                while (px < pw && buf[row + px] == p) px++;
                int sx0 = drawX + xStart;
                int sx1 = drawX + px;
                if (sx1 <= 0 || sx0 >= 320) continue;
                if (sx0 < 0) sx0 = 0;
                if (sx1 > 320) sx1 = 320;
                float qx0 = originX + float(sx0) * sx;
                float qx1 = originX + float(sx1) * sx;
                Vec4 col = R_GpuShadeColor(R_GpuPaletteRgb(uint8(p)), pLight, 1.0f);
                R_GpuPushQuad(g_gpuWeaponChunk, Vec3(qx0, yBot, 0.0f), Vec3(qx1, yBot, 0.0f),
                              Vec3(qx1, yTop, 0.0f), Vec3(qx0, yTop, 0.0f), col);
            }
        }
    }
}

// ============================================================================
// Camera Matrices + Hardware Depth-Scissor Mask Setup
// ============================================================================
void R_GpuPrepareFrame(float vpW, float vpH, float originX, float originY, float dispW, float dispH) {
    g_gpuVpW = vpW;
    g_gpuVpH = vpH;
    g_gpuOriginX = originX;
    g_gpuOriginY = originY;
    g_gpuDispW = dispW;
    g_gpuDispH = dispH;

    R_GpuSyncLevelState();

    // 3D viewport box in overUiTransaction bottom-left screen coordinates
    float stRatio = (g_screenblocks >= 11) ? 0.0f : (32.0f / 200.0f);
    float vx0 = originX;
    float vx1 = originX + dispW;
    float vy0 = originY + dispH * stRatio;
    float vy1 = originY + dispH;

    // Build 4 invisible depth-scissor quads OUTSIDE [vx0,vx1]x[vy0,vy1] at z=0.01 (z_ndc=0.0001)
    // + 1 sky backdrop quad INSIDE [vx0,vx1]x[vy0,vy1] at z=99.9 (z_ndc=0.999)
    if (g_gpuMaskChunk is null) {
        @g_gpuMaskChunk = GpuMeshChunk();
        @g_gpuMaskChunk.mesh = createWorldMesh();
    }
    g_gpuMaskChunk.verts.resize(0);
    g_gpuMaskChunk.inds.resize(0);
    g_gpuMaskChunk.dirty = true;

    Vec4 invis(0.0f, 0.0f, 0.0f, 0.0f);
    // Left mask
    if (vx0 > 0.0f) R_GpuPushQuad(g_gpuMaskChunk, Vec3(0.0f, 0.0f, 0.01f), Vec3(vx0, 0.0f, 0.01f), Vec3(vx0, vpH, 0.01f), Vec3(0.0f, vpH, 0.01f), invis);
    // Right mask
    if (vx1 < vpW) R_GpuPushQuad(g_gpuMaskChunk, Vec3(vx1, 0.0f, 0.01f), Vec3(vpW, 0.0f, 0.01f), Vec3(vpW, vpH, 0.01f), Vec3(vx1, vpH, 0.01f), invis);
    // Bottom mask
    if (vy0 > 0.0f) R_GpuPushQuad(g_gpuMaskChunk, Vec3(vx0, 0.0f, 0.01f), Vec3(vx1, 0.0f, 0.01f), Vec3(vx1, vy0, 0.01f), Vec3(vx0, vy0, 0.01f), invis);
    // Top mask
    if (vy1 < vpH) R_GpuPushQuad(g_gpuMaskChunk, Vec3(vx0, vy1, 0.01f), Vec3(vx1, vy1, 0.01f), Vec3(vx1, vpH, 0.01f), Vec3(vx0, vpH, 0.01f), invis);

    // Sky backdrop quad inside viewport at z=99.9 (clears viewport depth to 0.999 and paints DOOM sky!)
    Vec3 skyTop = Vec3(0.45f, 0.50f, 0.56f);
    Vec3 skyBot = Vec3(0.68f, 0.70f, 0.72f);
    if (g_skytexture > 0 && uint(g_skytexture) < g_textures.length()) {
        Vec3 avgSky = R_GpuGetTexAvgRgb(g_skytexture);
        skyTop = Vec3(avgSky.x * 0.85f, avgSky.y * 0.88f, avgSky.z * 0.95f);
        skyBot = Vec3(avgSky.x * 1.15f > 1.0f ? 1.0f : avgSky.x * 1.15f,
                      avgSky.y * 1.12f > 1.0f ? 1.0f : avgSky.y * 1.12f,
                      avgSky.z * 1.08f > 1.0f ? 1.0f : avgSky.z * 1.08f);
    }
    uint sbase = g_gpuMaskChunk.verts.length();
    WorldVertex sv0; sv0.position = Vec3(vx0, vy0, 99.9f); sv0.color = Vec4(skyBot.x, skyBot.y, skyBot.z, 1.0f);
    WorldVertex sv1; sv1.position = Vec3(vx1, vy0, 99.9f); sv1.color = Vec4(skyBot.x, skyBot.y, skyBot.z, 1.0f);
    WorldVertex sv2; sv2.position = Vec3(vx1, vy1, 99.9f); sv2.color = Vec4(skyTop.x, skyTop.y, skyTop.z, 1.0f);
    WorldVertex sv3; sv3.position = Vec3(vx0, vy1, 99.9f); sv3.color = Vec4(skyTop.x, skyTop.y, skyTop.z, 1.0f);
    g_gpuMaskChunk.verts.insertLast(sv0);
    g_gpuMaskChunk.verts.insertLast(sv1);
    g_gpuMaskChunk.verts.insertLast(sv2);
    g_gpuMaskChunk.verts.insertLast(sv3);
    g_gpuMaskChunk.inds.insertLast(sbase);
    g_gpuMaskChunk.inds.insertLast(sbase + 1);
    g_gpuMaskChunk.inds.insertLast(sbase + 2);
    g_gpuMaskChunk.inds.insertLast(sbase);
    g_gpuMaskChunk.inds.insertLast(sbase + 2);
    g_gpuMaskChunk.inds.insertLast(sbase + 3);

    // Build LH_ZO View Matrix from player camera
    float ex = float(g_player.mo.x) / 65536.0f;
    float ey = float(g_player.mo.y) / 65536.0f;
    float ez = float(g_player.viewz) / 65536.0f;
    float angRad = float(g_player.mo.angle >> ANGLETOFINESHIFT) * (6.28318530718f / 8192.0f);
    float cosA = cos(angRad);
    float sinA = sin(angRad);

    g_gpuViewMat = Matrix(
        Vec4(sinA, 0.0f, cosA, 0.0f),
        Vec4(-cosA, 0.0f, sinA, 0.0f),
        Vec4(0.0f, 1.0f, 0.0f, 0.0f),
        Vec4(-(sinA * ex - cosA * ey), -ez, -(cosA * ex + sinA * ey), 1.0f)
    );

    // Build LH_ZO Perspective Matrix mapped directly into [vx0, vx1] x [vy0, vy1] and z_ndc in [0.01, 0.99]
    float cx = (vx0 + vx1) / vpW - 1.0f;
    float cy = (vy0 + vy1) / vpH - 1.0f;
    float sx = (vx1 - vx0) / vpW;
    float sy = (vy1 - vy0) / vpH;
    float viewH320 = (g_screenblocks >= 11) ? 200.0f : 168.0f;
    float focalX = 1.0f;
    float focalY = 320.0f / viewH320;
    float zn = 4.0f;
    float zf = 8192.0f;
    float zMin = 0.01f;
    float zMax = 0.99f;
    float A = zMin + (zMax - zMin) * (zf / (zf - zn));
    float B = -(zMax - zMin) * (zf * zn) / (zf - zn);

    g_gpuProjMat = Matrix(
        Vec4(sx * focalX, 0.0f, 0.0f, 0.0f),
        Vec4(0.0f, sy * focalY, 0.0f, 0.0f),
        Vec4(cx, cy, A, 1.0f),
        Vec4(0.0f, 0.0f, B, 0.0f)
    );

    // Build per-frame GPU world sprites, 2D weapon overlay & 32px status bar
    R_GpuBuildSprites(ex, ey, sinA, -cosA, cosA, sinA);
    R_GpuBuildWeaponOverlay(originX, originY, dispW, dispH);
    if (g_screenblocks < 11) {
        R_GpuBuildStatusBarOverlay(originX, originY, dispW, dispH);
    }
}

void R_GpuBuildStatusBarOverlay(float originX, float originY, float dispW, float dispH) {
    if (g_gpuStatusChunk is null) {
        @g_gpuStatusChunk = GpuMeshChunk();
        @g_gpuStatusChunk.mesh = createWorldMesh();
    }
    // Hash rows 168..199 of g_screens[0] + layout so static status bar is 100% cached
    const array<uint8>@ fb = g_screens[0];
    uint h = uint(2166136261) ^ uint(g_currentPalette * 16777619) ^ uint(int(originX * 10.0f) * 31) ^ uint(int(dispW * 10.0f) * 131);
    int startRow = 168 * g_resScale;
    int endRow = 200 * g_resScale;
    for (int y = startRow; y < endRow; ++y) {
        int row = y * g_fbW;
        for (int x = 0; x < g_fbW; x += 2) {
            h = (h ^ uint(fb[row + x])) * uint(16777619);
        }
    }
    if (h == g_gpuStatusHash && g_gpuStatusChunk.verts.length() > 0) return;
    g_gpuStatusHash = h;

    g_gpuStatusChunk.verts.resize(0);
    g_gpuStatusChunk.inds.resize(0);
    g_gpuStatusChunk.dirty = true;

    float pxW = dispW / float(g_fbW);
    float pxH = dispH / float(g_fbH);
    for (int y = startRow; y < endRow; ++y) {
        float yTop = originY + float(g_fbH - y) * pxH;
        float yBot = yTop - pxH;
        int row = y * g_fbW;
        int x = 0;
        while (x < g_fbW) {
            uint8 c = fb[row + x];
            int xStart = x;
            x++;
            while (x < g_fbW && fb[row + x] == c) x++;
            float x0 = originX + float(xStart) * pxW;
            float x1 = originX + float(x) * pxW;
            R_GpuPushQuad(g_gpuStatusChunk, Vec3(x0, yBot, 0.0f), Vec3(x1, yBot, 0.0f),
                          Vec3(x1, yTop, 0.0f), Vec3(x0, yTop, 0.0f), g_paletteRgba[c]);
        }
    }
}

// Execute GPU 3D pass inside overUiTransaction
void R_GpuExecutePass(Transaction@ t, bool isFirstPass, bool isLastPass) {
    if (isFirstPass && g_gpuMaskChunk !is null && g_gpuMaskChunk.verts.length() > 0) {
        WorldDrawStyle maskStyle;
        maskStyle.depthTest = false;
        maskStyle.depthWrite = true;
        maskStyle.alphaBlend = true;
        maskStyle.cullBack = false;
        t.drawMeshGeometry(g_gpuMaskChunk.mesh, g_gpuMaskChunk.verts, g_gpuMaskChunk.inds, maskStyle);
    }

    // Push 3D camera matrices
    t.pushProjMat(g_gpuProjMat);
    t.pushViewMat(g_gpuViewMat);

    WorldDrawStyle style3D;
    style3D.depthTest = true;
    style3D.depthWrite = true;
    style3D.alphaBlend = false;
    style3D.cullBack = false;

    for (int i = g_gpuChunkStart; i < g_gpuChunkEnd; ++i) {
        GpuMeshChunk@ ch = g_gpuStaticChunks[i];
        if (ch.verts.length() == 0) continue;
        if (ch.dirty) {
            if (t.drawMeshGeometry(ch.mesh, ch.verts, ch.inds, style3D)) ch.dirty = false;
        } else {
            if (!t.drawCachedMesh(ch.mesh, style3D)) {
                t.drawMeshGeometry(ch.mesh, ch.verts, ch.inds, style3D);
            }
        }
    }

    if (isLastPass) {
        if (g_gpuDynChunk !is null && g_gpuDynChunk.verts.length() > 0) {
            if (g_gpuDynChunk.dirty) {
                if (t.drawMeshGeometry(g_gpuDynChunk.mesh, g_gpuDynChunk.verts, g_gpuDynChunk.inds, style3D)) g_gpuDynChunk.dirty = false;
            } else {
                if (!t.drawCachedMesh(g_gpuDynChunk.mesh, style3D)) {
                    t.drawMeshGeometry(g_gpuDynChunk.mesh, g_gpuDynChunk.verts, g_gpuDynChunk.inds, style3D);
                }
            }
        }
        if (g_gpuSpriteChunk !is null && g_gpuSpriteChunk.verts.length() > 0) {
            t.drawMeshGeometry(g_gpuSpriteChunk.mesh, g_gpuSpriteChunk.verts, g_gpuSpriteChunk.inds, style3D);
        }
    }

    t.popViewMat();
    t.popProjMat();

    // Draw 2D weapon PSprite + 32px status bar in ortho space on top of 3D view
    if (isLastPass) {
        WorldDrawStyle uiStyle;
        uiStyle.depthTest = false;
        uiStyle.depthWrite = false;
        uiStyle.alphaBlend = false;
        uiStyle.cullBack = false;
        if (g_gpuWeaponChunk !is null && g_gpuWeaponChunk.verts.length() > 0) {
            t.drawMeshGeometry(g_gpuWeaponChunk.mesh, g_gpuWeaponChunk.verts, g_gpuWeaponChunk.inds, uiStyle);
        }
        if (g_screenblocks < 11 && g_gpuStatusChunk !is null && g_gpuStatusChunk.verts.length() > 0) {
            if (g_gpuStatusChunk.dirty) {
                if (t.drawMeshGeometry(g_gpuStatusChunk.mesh, g_gpuStatusChunk.verts, g_gpuStatusChunk.inds, uiStyle)) g_gpuStatusChunk.dirty = false;
            } else {
                if (!t.drawCachedMesh(g_gpuStatusChunk.mesh, uiStyle)) {
                    t.drawMeshGeometry(g_gpuStatusChunk.mesh, g_gpuStatusChunk.verts, g_gpuStatusChunk.inds, uiStyle);
                }
            }
        }
    }
}
