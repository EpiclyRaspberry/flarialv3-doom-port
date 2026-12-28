// ============================================================================
// 01_DoomDefs.as — Core DOOM constants, enums, keys, events, global state
// ============================================================================

const int SCREENWIDTH = 320;
const int SCREENHEIGHT = 200;
const int SCREENPIXELS = 64000;
const int MAX_FB_W = 1280;
const int MAX_FB_H = 800;
const int TICRATE = 35;

int g_resScale = 1;
int g_fbW = 320;
int g_fbH = 200;
int g_fbPixels = 64000;

const int FRACBITS = 16;
const int FRACUNIT = 65536;

const int MAXINT = 2147483647;
const int MININT = -2147483647 - 1;

// Detail modes (internal 3D & automap resolution; 2D UI auto-scales cleanly)
enum DoomDetailMode {
    DETAIL_HIGH = 0,       // 320x200 original high resolution
    DETAIL_CLASSIC_LOW = 1,// 160x200 classic DOOM F5 low-detail (2x1 pixels)
    DETAIL_FAST = 2,       // 160x100 quarter-res fast mode (2x2 pixels)
    DETAIL_HIRES_2X = 3,   // 640x400 Crispy-style 2x hi-res (4x pixels)
    DETAIL_ULTRA_3X = 4,   // 960x600 3x ultra-res (9x pixels - heavy CPU)
    DETAIL_MAX_4X = 5,     // 1280x800 4x max-res (16x pixels - extreme CPU)
    DETAIL_GPU_FLAT = 6,   // Hardware GPU 3D (flat-shaded native monitor res)
    DETAIL_GPU_TEXEL = 7   // Hardware GPU 3D (baked texel-grid native monitor res)
}

enum DoomControlPreset {
    CONTROLS_CLASSIC = 0,  // Arrows, Ctrl=Fire, Space=Use, Shift=Run
    CONTROLS_WASD = 1      // WASD, Q/E or Arrows turn, LMB/Ctrl=Fire, F/Space=Use
}

enum GameMode {
    GM_SHAREWARE = 0,      // DOOM 1 shareware, E1M1-E1M9
    GM_REGISTERED = 1,     // DOOM 1 registered, E1-E3
    GM_COMMERCIAL = 2,     // DOOM 2 retail, MAP01-MAP32
    GM_RETAIL = 3,         // Ultimate DOOM, E1-E4
    GM_INDETERMINED = 4
}

enum Skill {
    SK_BABY = 0,
    SK_EASY = 1,
    SK_MEDIUM = 2,
    SK_HARD = 3,
    SK_NIGHTMARE = 4
}

enum GameState {
    GS_LEVEL = 0,
    GS_INTERMISSION = 1,
    GS_FINALE = 2,
    GS_DEMOSCREEN = 3
}

enum GameAction {
    GA_NOTHING = 0,
    GA_LOADLEVEL = 1,
    GA_NEWGAME = 2,
    GA_LOADGAME = 3,
    GA_SAVEGAME = 4,
    GA_PLAYDEMO = 5,
    GA_COMPLETED = 6,
    GA_VICTORY = 7,
    GA_WORLDDONE = 8
}

enum Card {
    IT_BLUECARD = 0,
    IT_YELLOWCARD = 1,
    IT_REDCARD = 2,
    IT_BLUESKULL = 3,
    IT_YELLOWSKULL = 4,
    IT_REDSKULL = 5,
    NUMCARDS = 6
}

enum WeaponType {
    WP_FIST = 0,
    WP_PISTOL = 1,
    WP_SHOTGUN = 2,
    WP_CHAINGUN = 3,
    WP_MISSILE = 4,
    WP_PLASMA = 5,
    WP_BFG = 6,
    WP_CHAINSAW = 7,
    WP_SUPERSHOTGUN = 8,
    NUMWEAPONS = 9,
    WP_NOCHANGE = 10
}

enum AmmoType {
    AM_CLIP = 0,    // Pistol / chaingun ammo
    AM_SHELL = 1,   // Shotgun / double barreled shotgun
    AM_CELL = 2,    // Plasma rifle, BFG
    AM_MISL = 3,    // Missile launcher
    NUMAMMO = 4,
    AM_NOAMMO = 5   // Unlimited (chainsaw / fist)
}

enum PowerType {
    PW_INVULNERABILITY = 0,
    PW_STRENGTH = 1,
    PW_INVISIBILITY = 2,
    PW_IRONFEET = 3,
    PW_ALLMAP = 4,
    PW_INFRARED = 5,
    NUMPOWERS = 6
}

const int INVULNTICS = 30 * TICRATE;
const int INVISTICS = 60 * TICRATE;
const int INFRATICS = 120 * TICRATE;
const int IRONTICS = 60 * TICRATE;

// Button / action flags for ticcmd
const uint8 BT_ATTACK = 1;
const uint8 BT_USE = 2;
const uint8 BT_SPECIAL = 128;
const uint8 BT_CHANGE = 4;
const uint8 BT_WEAPONMASK = 8 + 16 + 32;
const int BT_WEAPONSHIFT = 3;
const uint8 BTS_PAUSE = 1;
const uint8 BTS_SAVEGAME = 2;

// DOOM key codes (matching doomkeys.h)
const int DKEY_RIGHTARROW = 0xae;
const int DKEY_LEFTARROW = 0xac;
const int DKEY_UPARROW = 0xad;
const int DKEY_DOWNARROW = 0xaf;
const int DKEY_STRAFE_L = 0xa0;
const int DKEY_STRAFE_R = 0xa1;
const int DKEY_USE = 0xa2;
const int DKEY_FIRE = 0xa3;
const int DKEY_ESCAPE = 27;
const int DKEY_ENTER = 13;
const int DKEY_TAB = 9;
const int DKEY_F1 = 0x80 + 0x3b;
const int DKEY_F2 = 0x80 + 0x3c;
const int DKEY_F3 = 0x80 + 0x3d;
const int DKEY_F4 = 0x80 + 0x3e;
const int DKEY_F5 = 0x80 + 0x3f;
const int DKEY_F6 = 0x80 + 0x40;
const int DKEY_F7 = 0x80 + 0x41;
const int DKEY_F8 = 0x80 + 0x42;
const int DKEY_F9 = 0x80 + 0x43;
const int DKEY_F10 = 0x80 + 0x44;
const int DKEY_F11 = 0x80 + 0x45;
const int DKEY_F12 = 0x80 + 0x58;
const int DKEY_BACKSPACE = 0x7f;
const int DKEY_PAUSE = 0xff;
const int DKEY_EQUALS = 0x3d;
const int DKEY_MINUS = 0x2d;
const int DKEY_RSHIFT = 0x80 + 0x36;
const int DKEY_RCTRL = 0x80 + 0x1d;
const int DKEY_RALT = 0x80 + 0x38;

enum DoomEventType {
    EV_KEYDOWN = 0,
    EV_KEYUP = 1,
    EV_MOUSE = 2
}

class DoomEvent {
    int type = 0;
    int data1 = 0;
    int data2 = 0;
    int data3 = 0;
}

class TicCmd {
    int8 forwardmove = 0;
    int8 sidemove = 0;
    int16 angleturn = 0;
    uint8 buttons = 0;

    void clear() {
        forwardmove = 0;
        sidemove = 0;
        angleturn = 0;
        buttons = 0;
    }
}

// ============================================================================
// Global DOOM engine state
// ============================================================================
bool g_doomInitialized = false;
bool g_doomRunning = false;
bool g_doomQuitRequested = false;
bool g_doomControlReleased = false; // Driven by companion "DOOM Control Release" module
string g_doomFatalError = "";

GameMode g_gamemode = GM_RETAIL;
GameState g_gamestate = GS_DEMOSCREEN;
GameState g_wipegamestate = GS_DEMOSCREEN;
GameAction g_gameaction = GA_NOTHING;
Skill g_gameskill = SK_MEDIUM;

int g_gameepisode = 1;
int g_gamemap = 1;
int g_gametic = 0;
int g_leveltime = 0;
int g_totalkills = 0;
int g_totalitems = 0;
int g_totalsecret = 0;
bool g_paused = false;
bool g_menuactive = false;
bool g_automapactive = false;
bool g_usergame = false;
bool g_demoplayback = false;
bool g_advancedemo = false;
bool g_respawnmonsters = false;
bool g_fastparm = false;
bool g_nomonsters = false;
bool g_viewactive = false;
bool g_secretexit = false;

// Screen / display settings synced from module
DoomDetailMode g_detailMode = DETAIL_HIGH;
DoomControlPreset g_controlPreset = CONTROLS_CLASSIC;
int g_screenblocks = 10; // 3..11 (10 = full with status bar, 11 = fullscreen no status bar)
int g_usegamma = 0;      // 0..4
bool g_alwaysRun = false;

// ============================================================================
// ASCII helpers (AngelScript string has no toUpper/toLower)
// ============================================================================
string doomToUpper(const string &in s) {
    string outStr = s;
    for (uint i = 0; i < outStr.length(); ++i) {
        uint8 c = outStr[i];
        if (c >= 97 && c <= 122) {
            outStr[i] = c - 32;
        }
    }
    return outStr;
}

bool doomStrEqIgnoreCase(const string &in a, const string &in b) {
    if (a.length() != b.length()) return false;
    for (uint i = 0; i < a.length(); ++i) {
        uint8 ca = a[i];
        uint8 cb = b[i];
        if (ca >= 97 && ca <= 122) ca -= 32;
        if (cb >= 97 && cb <= 122) cb -= 32;
        if (ca != cb) return false;
    }
    return true;
}

void I_Error(const string &in msg) {
    g_doomFatalError = msg;
    g_doomRunning = false;
    DLogError("I_Error", msg);
    print("[DOOM Error] " + msg);
    notify("DOOM Error", msg);
}
