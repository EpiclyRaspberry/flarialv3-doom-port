// ============================================================================
// 05_VideoBlit.as — 320x200 indexed framebuffer, PLAYPAL, V_DrawPatch,
//                   and 4-band GPU RLE WorldMesh blitter (overUiTransaction)
// ============================================================================

// Framebuffers: screens[0] = active display, screens[1] = status bar backbuffer,
// screens[2..3] = wipe start/end buffers
array<array<uint8>> g_screens(4);
array<uint8> g_playpal;          // All 14 palettes (14 * 768 bytes)
array<Vec4> g_paletteRgba(256);  // Active palette in 0..1 RGBA
int g_currentPalette = -1;

// GPU Blitter state: dynamic horizontal bands (<= 16,000 worst-case quads/band)
int g_blitBands = 4;
int g_blitRowsPerBand = 50;
array<WorldMesh@> g_bandMeshes;
array<array<WorldVertex>> g_bandVerts;
array<array<uint>> g_bandIndices;
array<uint> g_bandHashes;
array<bool> g_bandDirty;
bool g_blitDirty = true;
bool g_blitForceRebuild = true;

// Cached layout parameters to detect window move/scale/resize
float g_lastOriginX = -1.0f;
float g_lastOriginY = -1.0f;
float g_lastPxW = -1.0f;
float g_lastPxH = -1.0f;
int g_lastBlitPalette = -1;

// Decoded patch cache (keyed by lump number)
class DoomPatch {
    int width = 0;
    int height = 0;
    int leftoffset = 0;
    int topoffset = 0;
    uint lumpPos = 0;
    array<int> columnofs;
}

map<int, DoomPatch@> g_patchCache;

// Gamma correction table (5 levels, 0..4)
array<uint8> g_gammaTable(256);

void V_BuildGammaTable(int gamma) {
    gamma = clampInt(gamma, 0, 4);
    float invG = 1.0f;
    if (gamma == 1) invG = 0.85f;
    else if (gamma == 2) invG = 0.72f;
    else if (gamma == 3) invG = 0.60f;
    else if (gamma == 4) invG = 0.50f;

    for (int i = 0; i < 256; ++i) {
        if (gamma == 0) {
            g_gammaTable[i] = uint8(i);
        } else {
            float v = pow(float(i) / 255.0f, invG) * 255.0f;
            g_gammaTable[i] = uint8(clampInt(int(v + 0.5f), 0, 255));
        }
    }
}

void V_ResizeFramebuffer(int scale) {
    scale = clampInt(scale, 1, 4);
    g_resScale = scale;
    g_fbW = SCREENWIDTH * scale;
    g_fbH = SCREENHEIGHT * scale;
    g_fbPixels = g_fbW * g_fbH;

    for (int i = 0; i < 4; ++i) {
        g_screens[i].resize(uint(g_fbPixels));
        for (int p = 0; p < g_fbPixels; ++p) g_screens[i][p] = 0;
    }

    // Choose rows/band so rows * g_fbW <= 16,000 (strictly under 65,536 verts/draw)
    if (scale == 1) g_blitRowsPerBand = 50;      // 4 bands  (16,000 max quads/band)
    else if (scale == 2) g_blitRowsPerBand = 25; // 16 bands (16,000 max quads/band)
    else if (scale == 3) g_blitRowsPerBand = 15; // 40 bands (14,400 max quads/band)
    else g_blitRowsPerBand = 10;                 // 80 bands (12,800 max quads/band)
    g_blitBands = g_fbH / g_blitRowsPerBand;

    g_bandMeshes.resize(uint(g_blitBands));
    g_bandVerts.resize(uint(g_blitBands));
    g_bandIndices.resize(uint(g_blitBands));
    g_bandHashes.resize(uint(g_blitBands));
    g_bandDirty.resize(uint(g_blitBands));

    for (int b = 0; b < g_blitBands; ++b) {
        if (g_bandMeshes[b] is null) @g_bandMeshes[b] = createWorldMesh();
        g_bandHashes[b] = 0;
        g_bandDirty[b] = true;
    }
    g_blitForceRebuild = true;
    g_blitDirty = true;
}

void V_Init() {
    V_ResizeFramebuffer(1);

    int palLump = W_GetNumForName("PLAYPAL");
    W_ReadLumpBytes(palLump, g_playpal);
    V_BuildGammaTable(g_usegamma);
    g_currentPalette = -1;
    I_SetPalette(0);

    g_patchCache.clear();
    g_blitForceRebuild = true;
    g_blitDirty = true;
}

void I_SetPalette(int palIndex) {
    palIndex = clampInt(palIndex, 0, 13);
    if (palIndex == g_currentPalette) return;
    uint base = uint(palIndex) * 768;
    if (base + 768 > g_playpal.length()) base = 0;
    for (int i = 0; i < 256; ++i) {
        uint8 r = g_gammaTable[g_playpal[base + uint(i) * 3]];
        uint8 g = g_gammaTable[g_playpal[base + uint(i) * 3 + 1]];
        uint8 b = g_gammaTable[g_playpal[base + uint(i) * 3 + 2]];
        g_paletteRgba[i] = Vec4(float(r) / 255.0f, float(g) / 255.0f, float(b) / 255.0f, 1.0f);
    }
    g_currentPalette = palIndex;
    g_blitForceRebuild = true;
    g_blitDirty = true;
}

void V_UpdateGamma(int gamma) {
    if (gamma == g_usegamma) return;
    g_usegamma = clampInt(gamma, 0, 4);
    V_BuildGammaTable(g_usegamma);
    int cur = g_currentPalette < 0 ? 0 : g_currentPalette;
    g_currentPalette = -1;
    I_SetPalette(cur);
}

DoomPatch@ V_CachePatchNum(int lump) {
    if (lump < 0 || lump >= g_numlumps) return null;
    DoomPatch@ cached;
    if (g_patchCache.get(lump, cached)) {
        return cached;
    }
    uint pos = g_lumpinfo[lump].position;
    DoomPatch@ p = DoomPatch();
    p.width = int(wadI16(pos));
    p.height = int(wadI16(pos + 2));
    p.leftoffset = int(wadI16(pos + 4));
    p.topoffset = int(wadI16(pos + 6));
    p.lumpPos = pos;
    if (p.width > 0 && p.width <= 1024) {
        p.columnofs.resize(uint(p.width));
        for (int i = 0; i < p.width; ++i) {
            p.columnofs[i] = wadI32(pos + 8 + uint(i) * 4);
        }
    }
    g_patchCache.set(lump, p);
    return p;
}

DoomPatch@ V_CachePatchName(const string &in name) {
    int lump = W_CheckNumForName(name);
    if (lump < 0) return null;
    return V_CachePatchNum(lump);
}

void V_DrawPatch(int x, int y, int scrn, DoomPatch@ patch) {
    if (patch is null) return;
    y -= patch.topoffset;
    x -= patch.leftoffset;

    array<uint8>@ dest = g_screens[scrn];
    int w = patch.width;
    uint lumpPos = patch.lumpPos;
    int sc = g_resScale;
    int fbw = g_fbW;

    for (int col = 0; col < w; ++col) {
        int dx = x + col;
        if (dx < 0 || dx >= SCREENWIDTH) continue;

        uint colPos = lumpPos + uint(patch.columnofs[col]);
        while (true) {
            uint8 topdelta = wadU8(colPos);
            if (topdelta == 0xff) break;
            uint8 count = wadU8(colPos + 1);
            uint srcPos = colPos + 3;
            int dy = y + int(topdelta);
            if (sc == 1) {
                for (int i = 0; i < int(count); ++i) {
                    int py = dy + i;
                    if (py >= 0 && py < SCREENHEIGHT) {
                        dest[uint(py * fbw + dx)] = wadU8(srcPos + uint(i));
                    }
                }
            } else {
                int sdx = dx * sc;
                for (int i = 0; i < int(count); ++i) {
                    int py = dy + i;
                    if (py >= 0 && py < SCREENHEIGHT) {
                        uint8 px = wadU8(srcPos + uint(i));
                        int sdy = py * sc;
                        for (int sy = 0; sy < sc; ++sy) {
                            int row = (sdy + sy) * fbw + sdx;
                            for (int sx = 0; sx < sc; ++sx) {
                                dest[uint(row + sx)] = px;
                            }
                        }
                    }
                }
            }
            colPos += uint(count) + 4;
        }
    }
}

void V_DrawPatchDirect(int x, int y, DoomPatch@ patch) {
    V_DrawPatch(x, y, 0, patch);
}

void V_DrawPatchName(int x, int y, int scrn, const string &in name) {
    DoomPatch@ p = V_CachePatchName(name);
    if (p !is null) V_DrawPatch(x, y, scrn, p);
}

void V_CopyRect(int srcx, int srcy, int srcscrn, int width, int height, int destx, int desty, int destscrn) {
    array<uint8>@ src = g_screens[srcscrn];
    array<uint8>@ dst = g_screens[destscrn];
    int fbw = g_fbW;
    int fbh = g_fbH;
    for (int row = 0; row < height; ++row) {
        int sy = srcy + row;
        int dy = desty + row;
        if (sy < 0 || sy >= fbh || dy < 0 || dy >= fbh) continue;
        int sBase = sy * fbw + srcx;
        int dBase = dy * fbw + destx;
        for (int col = 0; col < width; ++col) {
            int sx = srcx + col;
            int dx = destx + col;
            if (sx >= 0 && sx < fbw && dx >= 0 && dx < fbw) {
                dst[uint(dBase + col)] = src[uint(sBase + col)];
            }
        }
    }
}

void V_ClearScreen(int scrn, uint8 color = 0) {
    array<uint8>@ dst = g_screens[scrn];
    for (int i = 0; i < g_fbPixels; ++i) dst[i] = color;
}

void V_DrawPixel(int x, int y, uint8 color) {
    if (x >= 0 && x < g_fbW && y >= 0 && y < g_fbH) {
        g_screens[0][uint(y * g_fbW + x)] = color;
    }
}

// ============================================================================
// GPU RLE Span-to-Quad Blitter (overUiTransaction + WorldMesh)
// ============================================================================

uint V_HashBand(int band) {
    array<uint8>@ fb = g_screens[0];
    int yStart = band * g_blitRowsPerBand;
    int yEnd = yStart + g_blitRowsPerBand;
    uint h = uint(2166136261);
    int idx = yStart * g_fbW;
    int endIdx = yEnd * g_fbW;
    while (idx + 4 <= endIdx) {
        uint packed = uint(fb[idx]) | (uint(fb[idx + 1]) << 8) | (uint(fb[idx + 2]) << 16) | (uint(fb[idx + 3]) << 24);
        h = (h ^ packed) * uint(16777619);
        idx += 4;
    }
    return h;
}

void V_BuildBandMesh(int band, float originX, float originY, float pxW, float pxH) {
    array<uint8>@ fb = g_screens[0];
    array<WorldVertex>@ verts = g_bandVerts[band];
    array<uint>@ inds = g_bandIndices[band];

    int yStart = band * g_blitRowsPerBand;
    int yEnd = yStart + g_blitRowsPerBand;
    int fbw = g_fbW;
    int fbh = g_fbH;

    uint vCount = 0;
    uint iCount = 0;
    uint vCap = verts.length();
    uint iCap = inds.length();

    if (vCap < 8192) {
        verts.resize(8192);
        vCap = 8192;
    }
    if (iCap < 12288) {
        inds.resize(12288);
        iCap = 12288;
    }

    const float z = 50.0f;

    for (int y = yStart; y < yEnd; ++y) {
        int rowBase = y * fbw;
        float syTop = originY + float(fbh - y) * pxH;
        float syBot = originY + float(fbh - y - 1) * pxH;

        int x = 0;
        while (x < fbw) {
            uint8 c = fb[uint(rowBase + x)];
            int x0 = x;
            ++x;
            while (x < fbw && fb[uint(rowBase + x)] == c) {
                ++x;
            }

            if (vCount + 4 > vCap) {
                vCap = minInt(int(vCap * 2), 65536);
                verts.resize(vCap);
            }
            if (iCount + 6 > iCap) {
                iCap = minInt(int(iCap * 2), 98304);
                inds.resize(iCap);
            }

            float sx0 = originX + float(x0) * pxW;
            float sx1 = originX + float(x) * pxW;
            Vec4 col = g_paletteRgba[c];

            verts[vCount].position.x = sx0;
            verts[vCount].position.y = syBot;
            verts[vCount].position.z = z;
            verts[vCount].color = col;

            verts[vCount + 1].position.x = sx1;
            verts[vCount + 1].position.y = syBot;
            verts[vCount + 1].position.z = z;
            verts[vCount + 1].color = col;

            verts[vCount + 2].position.x = sx1;
            verts[vCount + 2].position.y = syTop;
            verts[vCount + 2].position.z = z;
            verts[vCount + 2].color = col;

            verts[vCount + 3].position.x = sx0;
            verts[vCount + 3].position.y = syTop;
            verts[vCount + 3].position.z = z;
            verts[vCount + 3].color = col;

            inds[iCount]     = vCount;
            inds[iCount + 1] = vCount + 1;
            inds[iCount + 2] = vCount + 2;
            inds[iCount + 3] = vCount;
            inds[iCount + 4] = vCount + 2;
            inds[iCount + 5] = vCount + 3;

            vCount += 4;
            iCount += 6;
        }
    }

    verts.resize(vCount);
    inds.resize(iCount);
}

int g_blitBandStart = 0;
int g_blitBandEnd = 4;

void V_PrepareBlit(float originX, float originY, float pxW, float pxH) {
    bool layoutChanged = (originX != g_lastOriginX || originY != g_lastOriginY ||
                          pxW != g_lastPxW || pxH != g_lastPxH ||
                          g_currentPalette != g_lastBlitPalette);

    if (layoutChanged || g_blitForceRebuild) {
        g_lastOriginX = originX;
        g_lastOriginY = originY;
        g_lastPxW = pxW;
        g_lastPxH = pxH;
        g_lastBlitPalette = g_currentPalette;
        g_blitForceRebuild = false;
        g_blitDirty = true;
        for (int b = 0; b < g_blitBands; ++b) {
            g_bandDirty[b] = true;
        }
    }

    if (!g_blitDirty) return;
    g_blitDirty = false;

    for (int b = 0; b < g_blitBands; ++b) {
        uint h = V_HashBand(b);
        if (g_bandDirty[b] || h != g_bandHashes[b]) {
            g_bandHashes[b] = h;
            V_BuildBandMesh(b, originX, originY, pxW, pxH);
            g_bandDirty[b] = true;
        }
    }
}

void V_ExecuteBlitBandRange(Transaction@ t, int bStart, int bEnd) {
    WorldDrawStyle style;
    style.depthTest = false;
    style.depthWrite = false;
    style.alphaBlend = false;
    style.cullBack = false;
    style.lineList = false;
    style.color = Vec4(1.0f, 1.0f, 1.0f, 1.0f);

    for (int b = bStart; b < bEnd; ++b) {
        if (g_bandDirty[b]) {
            t.drawMeshGeometry(g_bandMeshes[b], g_bandVerts[b], g_bandIndices[b], style);
            g_bandDirty[b] = false;
        } else {
            if (!t.drawCachedMesh(g_bandMeshes[b], style)) {
                t.drawMeshGeometry(g_bandMeshes[b], g_bandVerts[b], g_bandIndices[b], style);
            }
        }
    }
}

uint V_TotalIndicesCount() {
    uint total = 0;
    for (int b = 0; b < g_blitBands; ++b) total += g_bandIndices[b].length();
    return total;
}
