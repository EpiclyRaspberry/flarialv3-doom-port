// ============================================================================
// 24_HudMessages.as — STCFN font & top-left HUD messages
// ============================================================================

const int HU_FONTSTART = 33; // '!'
const int HU_FONTEND = 95;   // '_'
const int HU_FONTSIZE = 63;

array<DoomPatch@> g_huFont(HU_FONTSIZE);
string g_huMessage = "";
int g_huCounter = 0;

void HU_Init() {
    for (int i = 0; i < HU_FONTSIZE; ++i) {
        int code = HU_FONTSTART + i;
        string num = (code < 100) ? ("0" + formatInt(code)) : formatInt(code);
        @g_huFont[i] = V_CachePatchName("STCFN" + num);
    }
}

void HU_Start() {
    g_huMessage = "";
    g_huCounter = 0;
}

bool HU_Responder(DoomEvent@ ev) {
    return false;
}

void HU_Ticker() {
    if (!g_player.message.isEmpty()) {
        g_huMessage = g_player.message;
        g_player.message = "";
        g_huCounter = TICRATE * 4;
    }
    if (g_huCounter > 0) {
        g_huCounter--;
        if (g_huCounter == 0) g_huMessage = "";
    }
}

void HU_DrawText(int x, int y, const string &in text) {
    int cx = x;
    int cy = y;
    for (uint i = 0; i < text.length(); ++i) {
        uint8 c = text[i];
        if (c == 10) { // '\n'
            cx = x;
            cy += 9;
            continue;
        }
        if (c >= 97 && c <= 122) c -= 32; // uppercase
        if (c < uint8(HU_FONTSTART) || c > uint8(HU_FONTEND)) {
            cx += 4;
            continue;
        }
        DoomPatch@ p = g_huFont[int(c) - HU_FONTSTART];
        if (p !is null) {
            if (cx + p.width <= SCREENWIDTH) {
                V_DrawPatch(cx, cy, 0, p);
            }
            cx += p.width;
        } else {
            cx += 4;
        }
    }
}

void HU_Drawer() {
    if (g_huCounter > 0 && !g_huMessage.isEmpty()) {
        HU_DrawText(0, 0, g_huMessage);
    }
    if (g_automapactive) {
        HU_DrawText(0, 158, P_GetMapLumpName(g_gameepisode, g_gamemap));
    }
}
