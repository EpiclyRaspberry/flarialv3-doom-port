// ============================================================================
// 02_FixedMath.as — 16.16 Fixed-point math, BAM angles, trig tables, BBox
// ============================================================================

const int FINEANGLES = 8192;
const int FINEMASK = 8191;
const int ANGLETOFINESHIFT = 19;
const int SLOPERANGE = 2048;
const int SLOPEBITS = 11;
const int DBITS = FRACBITS - SLOPEBITS;

const uint ANG45  = 0x20000000;
const uint ANG90  = 0x40000000;
const uint ANG180 = 0x80000000;
const uint ANG270 = 0xc0000000;

// Bounding box indices
const int BOXTOP = 0;
const int BOXBOTTOM = 1;
const int BOXLEFT = 2;
const int BOXRIGHT = 3;

// Lookup tables (loaded from assets/tables.bin for 100% bit-exact demo sync,
// with mathematical fallback if tables.bin is absent)
array<int> finesine(10240);      // 5*FINEANGLES/4 (cosine is finesine[a + FINEANGLES/4])
array<int> finetangent(4096);    // FINEANGLES/2
array<uint> tantoangle(2049);    // SLOPERANGE + 1

int absInt(int v) {
    return v < 0 ? -v : v;
}

int minInt(int a, int b) {
    return a < b ? a : b;
}

int maxInt(int a, int b) {
    return a > b ? a : b;
}

int clampInt(int v, int lo, int hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

int FixedMul(int a, int b) {
    return int((int64(a) * int64(b)) >>> 16);
}

int FixedDiv(int a, int b) {
    int aa = a < 0 ? -a : a;
    int bb = b < 0 ? -b : b;
    if (bb == 0 || (aa >>> 14) >= bb) {
        return ((a ^ b) < 0) ? MININT : MAXINT;
    }
    return int((int64(a) << 16) / int64(b));
}

int finecosine(int fineangle) {
    return finesine[(fineangle & FINEMASK) + 2048];
}

int SlopeDiv(uint num, uint den) {
    if (den < 512) return SLOPERANGE;
    uint ans = (num << 3) / (den >> 8);
    return ans <= uint(SLOPERANGE) ? int(ans) : SLOPERANGE;
}

// Compute/load trig tables
void M_InitTables() {
    string raw = getEmbeddedData("tables");
    // Expected binary layout:
    //   10240 * 4 bytes (finesine, int32 LE)
    //   4096  * 4 bytes (finetangent, int32 LE)
    //   2049  * 4 bytes (tantoangle, uint32 LE)
    // Total = 65540 bytes
    if (raw.length() == 65540) {
        uint ofs = 0;
        for (int i = 0; i < 10240; ++i) {
            finesine[i] = int(uint(raw[ofs]) | (uint(raw[ofs + 1]) << 8) | (uint(raw[ofs + 2]) << 16) | (uint(raw[ofs + 3]) << 24));
            ofs += 4;
        }
        for (int i = 0; i < 4096; ++i) {
            finetangent[i] = int(uint(raw[ofs]) | (uint(raw[ofs + 1]) << 8) | (uint(raw[ofs + 2]) << 16) | (uint(raw[ofs + 3]) << 24));
            ofs += 4;
        }
        for (int i = 0; i < 2049; ++i) {
            tantoangle[i] = uint(raw[ofs]) | (uint(raw[ofs + 1]) << 8) | (uint(raw[ofs + 2]) << 16) | (uint(raw[ofs + 3]) << 24);
            ofs += 4;
        }
        return;
    }

    // Mathematical fallback
    const double twoPi = 6.28318530717958647692;
    for (int i = 0; i < 10240; ++i) {
        double a = (double(i) + 0.5) * twoPi / double(FINEANGLES);
        finesine[i] = int(sin(float(a)) * 65536.0f);
    }
    for (int i = 0; i < 4096; ++i) {
        double a = (double(i) - 2048.0 + 0.5) * twoPi / double(FINEANGLES);
        double t = tan(float(a)) * 65536.0;
        if (t > 2147483647.0) t = 2147483647.0;
        if (t < -2147483648.0) t = -2147483648.0;
        finetangent[i] = int(t);
    }
    for (int i = 0; i <= SLOPERANGE; ++i) {
        double a = atan(float(i) / float(SLOPERANGE)) / twoPi;
        tantoangle[i] = uint(a * 4294967296.0);
    }
}

// Bounding box helpers
void M_ClearBox(array<int> &inout box) {
    box[BOXTOP] = MININT;
    box[BOXRIGHT] = MININT;
    box[BOXBOTTOM] = MAXINT;
    box[BOXLEFT] = MAXINT;
}

void M_AddToBox(array<int> &inout box, int x, int y) {
    if (x < box[BOXLEFT]) box[BOXLEFT] = x;
    else if (x > box[BOXRIGHT]) box[BOXRIGHT] = x;
    if (y < box[BOXBOTTOM]) box[BOXBOTTOM] = y;
    else if (y > box[BOXTOP]) box[BOXTOP] = y;
}
