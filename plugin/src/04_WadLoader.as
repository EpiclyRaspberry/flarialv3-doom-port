// ============================================================================
// 04_WadLoader.as — Chunked binary WAD loader (4 MiB resource chunks)
// ============================================================================

const uint WAD_CHUNK_SHIFT = 22;          // 4,194,304 bytes per chunk
const uint WAD_CHUNK_MASK = 0x3FFFFF;

class LumpInfo {
    string name;
    uint position = 0;
    uint size = 0;
}

array<string> g_wadChunks;
uint g_wadTotalSize = 0;
array<LumpInfo> g_lumpinfo;
int g_numlumps = 0;
map<string, int> g_lumpHash; // Last-wins lookup matching DOOM's backwards scan

uint8 wadU8(uint ofs) {
    return g_wadChunks[ofs >> WAD_CHUNK_SHIFT][ofs & WAD_CHUNK_MASK];
}

int16 wadI16(uint ofs) {
    uint b0 = wadU8(ofs);
    uint b1 = wadU8(ofs + 1);
    int v = int(b0 | (b1 << 8));
    return (v >= 32768) ? (v - 65536) : v;
}

uint16 wadU16(uint ofs) {
    return uint16(uint(wadU8(ofs)) | (uint(wadU8(ofs + 1)) << 8));
}

int wadI32(uint ofs) {
    return int(
        uint(wadU8(ofs)) |
        (uint(wadU8(ofs + 1)) << 8) |
        (uint(wadU8(ofs + 2)) << 16) |
        (uint(wadU8(ofs + 3)) << 24)
    );
}

uint wadU32(uint ofs) {
    return uint(wadU8(ofs)) |
        (uint(wadU8(ofs + 1)) << 8) |
        (uint(wadU8(ofs + 2)) << 16) |
        (uint(wadU8(ofs + 3)) << 24);
}

string wadStr8(uint ofs) {
    string s = "";
    for (uint i = 0; i < 8; ++i) {
        uint8 c = wadU8(ofs + i);
        if (c == 0) break;
        if (c >= 97 && c <= 122) c -= 32;
        s.resize(s.length() + 1);
        s[s.length() - 1] = c;
    }
    return s;
}

bool W_InitWad() {
    g_wadChunks.resize(0);
    g_wadTotalSize = 0;
    g_lumpinfo.resize(0);
    g_lumpHash.clear();
    g_numlumps = 0;

    // Load sequential wad_0, wad_1, ... chunks from meta.json resources
    for (int idx = 0; idx < 32; ++idx) {
        string chunk = getEmbeddedData("wad_" + formatInt(idx));
        if (chunk.isEmpty()) break;
        g_wadChunks.insertLast(chunk);
        g_wadTotalSize += chunk.length();
    }

    if (g_wadTotalSize < 12) {
        I_Error("No WAD chunks found in plugin resources (wad_0..). Run tools/pack_wad.py.");
        return false;
    }

    string sig = "";
    for (uint i = 0; i < 4; ++i) {
        sig.resize(i + 1);
        sig[i] = wadU8(i);
    }
    if (sig != "IWAD" && sig != "PWAD") {
        I_Error("Invalid WAD signature: " + sig);
        return false;
    }

    g_numlumps = wadI32(4);
    uint infotableofs = wadU32(8);

    if (g_numlumps <= 0 || infotableofs + uint(g_numlumps) * 16 > g_wadTotalSize) {
        I_Error("Corrupt WAD directory");
        return false;
    }

    g_lumpinfo.resize(uint(g_numlumps));
    for (int i = 0; i < g_numlumps; ++i) {
        uint entryOfs = infotableofs + uint(i) * 16;
        g_lumpinfo[i].position = wadU32(entryOfs);
        g_lumpinfo[i].size = wadU32(entryOfs + 4);
        string name = wadStr8(entryOfs + 8);
        g_lumpinfo[i].name = name;
        g_lumpHash.set(name, i);
    }

    // Identify game mode
    if (W_CheckNumForName("MAP01") >= 0) {
        g_gamemode = GM_COMMERCIAL;
    } else if (W_CheckNumForName("E4M1") >= 0) {
        g_gamemode = GM_RETAIL;
    } else if (W_CheckNumForName("E3M1") >= 0) {
        g_gamemode = GM_REGISTERED;
    } else if (W_CheckNumForName("E1M1") >= 0) {
        g_gamemode = GM_SHAREWARE;
    } else {
        g_gamemode = GM_INDETERMINED;
    }

    return true;
}

int W_CheckNumForName(const string &in name) {
    string key = doomToUpper(name);
    if (key.length() > 8) key = key.substr(0, 8);
    int idx = -1;
    if (g_lumpHash.get(key, idx)) {
        return idx;
    }
    return -1;
}

int W_GetNumForName(const string &in name) {
    int i = W_CheckNumForName(name);
    if (i < 0) {
        I_Error("W_GetNumForName: " + name + " not found!");
    }
    return i;
}

uint W_LumpLength(int lump) {
    if (lump < 0 || lump >= g_numlumps) return 0;
    return g_lumpinfo[lump].size;
}

uint W_LumpPos(int lump) {
    if (lump < 0 || lump >= g_numlumps) return 0;
    return g_lumpinfo[lump].position;
}

void W_ReadLumpBytes(int lump, array<uint8> &out dest) {
    if (lump < 0 || lump >= g_numlumps) {
        dest.resize(0);
        return;
    }
    uint pos = g_lumpinfo[lump].position;
    uint sz = g_lumpinfo[lump].size;
    dest.resize(sz);
    for (uint i = 0; i < sz; ++i) {
        dest[i] = wadU8(pos + i);
    }
}
