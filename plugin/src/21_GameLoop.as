// ============================================================================
// 21_GameLoop.as — G_Game: ticcmd, level flow, demo playback, scriptStore saves
// ============================================================================

const array<int> g_forwardmove = { 0x19, 0x32 };
const array<int> g_sidemove = { 0x18, 0x28 };
const array<int> g_angleturn = { 640, 1280, 320 };

array<bool> g_gamekeydown(256, false);
int g_turnheld = 0;

// Deferred new game / demo / save parameters
Skill g_d_skill = SK_MEDIUM;
int g_d_episode = 1;
int g_d_map = 1;
string g_defdemoname = "";
int g_savegameslot = 0;
string g_savedescription = "";

// Demo playback buffer
array<uint8> g_demobuffer;
uint g_demoPos = 0;

// Intermission stats
class WBStartStruct {
    int epsd = 0;
    int last = 0;
    int next = 0;
    int maxkills = 1;
    int maxitems = 1;
    int maxsecret = 1;
    int partime = 0;
    int skills = 0;
    int sitems = 0;
    int ssecret = 0;
    int stime = 0;
}
WBStartStruct g_wminfo;

void G_PlayerReborn() {
    g_player.playerstate = PST_LIVE;
    g_player.health = 100;
    g_player.armorpoints = 0;
    g_player.armortype = 0;
    g_player.backpack = false;
    g_player.readyweapon = WP_PISTOL;
    g_player.pendingweapon = WP_PISTOL;
    g_player.cheats = 0;
    g_player.attackdown = true;
    g_player.usedown = true;
    g_player.damagecount = 0;
    g_player.bonuscount = 0;
    g_player.extralight = 0;
    g_player.fixedcolormap = 0;
    g_player.message = "";
    @g_player.attacker = null;

    for (int i = 0; i < NUMPOWERS; ++i) g_player.powers[i] = 0;
    for (int i = 0; i < NUMCARDS; ++i) g_player.cards[i] = false;
    for (int i = 0; i < NUMWEAPONS; ++i) g_player.weaponowned[i] = false;
    g_player.weaponowned[WP_FIST] = true;
    g_player.weaponowned[WP_PISTOL] = true;
    for (int i = 0; i < NUMAMMO; ++i) {
        g_player.ammo[i] = 0;
        g_player.maxammo[i] = g_maxammo[i];
    }
    g_player.ammo[AM_CLIP] = 50;
}

void G_PlayerFinishLevel() {
    for (int i = 0; i < NUMPOWERS; ++i) g_player.powers[i] = 0;
    for (int i = 0; i < NUMCARDS; ++i) g_player.cards[i] = false;
    if (g_player.mo !is null) g_player.mo.flags &= ~MF_SHADOW;
    g_player.extralight = 0;
    g_player.fixedcolormap = 0;
    g_player.damagecount = 0;
    g_player.bonuscount = 0;
}

void G_ClearKeys() {
    for (int i = 0; i < 256; ++i) g_gamekeydown[i] = false;
    g_turnheld = 0;
}

void G_DeferedInitNew(Skill skill, int episode, int mapNum) {
    g_d_skill = skill;
    g_d_episode = episode;
    g_d_map = mapNum;
    g_gameaction = GA_NEWGAME;
}

void G_InitNew(Skill skill, int episode, int mapNum) {
    if (g_paused) g_paused = false;
    if (g_gamemode == GM_RETAIL) {
        episode = clampInt(episode, 1, 4);
        mapNum = clampInt(mapNum, 1, 9);
    } else if (g_gamemode == GM_COMMERCIAL) {
        episode = 1;
        mapNum = clampInt(mapNum, 1, 32);
    } else {
        episode = clampInt(episode, 1, g_gamemode == GM_SHAREWARE ? 1 : 3);
        mapNum = clampInt(mapNum, 1, 9);
    }

    M_ClearRandom();
    g_respawnmonsters = (skill == SK_NIGHTMARE);
    g_fastparm = (skill == SK_NIGHTMARE);
    g_player.playerstate = PST_REBORN;
    g_usergame = true;
    g_demoplayback = false;
    g_automapactive = false;
    g_gameskill = skill;
    g_gameepisode = episode;
    g_gamemap = mapNum;
    g_viewactive = true;

    G_DoLoadLevel();
}

void G_DoLoadLevel() {
    if (g_wipegamestate == GS_LEVEL) g_wipegamestate = GS_DEMOSCREEN;
    g_gamestate = GS_LEVEL;
    if (g_player.playerstate == PST_DEAD) g_player.playerstate = PST_REBORN;

    if (!P_SetupLevel(g_gameepisode, g_gamemap, g_gameskill)) return;
    g_gameaction = GA_NOTHING;
    G_ClearKeys();
    ST_Start();
    HU_Start();
    AM_LevelInit();
    S_StartLevelMusic();
}

void G_ExitLevel() {
    g_secretexit = false;
    g_gameaction = GA_COMPLETED;
}

void G_SecretExitLevel() {
    g_secretexit = true;
    g_gameaction = GA_COMPLETED;
}

void G_DoCompleted() {
    g_gameaction = GA_NOTHING;
    G_PlayerFinishLevel();
    g_automapactive = false;

    if (g_gamemode != GM_COMMERCIAL && g_gamemap == 8) {
        g_gameaction = GA_VICTORY;
        return;
    }

    g_wminfo.epsd = g_gameepisode - 1;
    g_wminfo.last = g_gamemap - 1;
    if (g_gamemode == GM_COMMERCIAL) {
        if (g_secretexit) g_wminfo.next = (g_gamemap == 15) ? 30 : 31;
        else g_wminfo.next = (g_gamemap == 31 || g_gamemap == 32) ? 15 : g_gamemap;
    } else {
        if (g_secretexit) g_wminfo.next = 8;
        else if (g_gamemap == 9) {
            if (g_gameepisode == 1) g_wminfo.next = 3;
            else if (g_gameepisode == 2) g_wminfo.next = 5;
            else if (g_gameepisode == 3) g_wminfo.next = 6;
            else g_wminfo.next = 2;
        } else {
            g_wminfo.next = g_gamemap;
        }
    }

    g_wminfo.maxkills = g_totalkills > 0 ? g_totalkills : 1;
    g_wminfo.maxitems = g_totalitems > 0 ? g_totalitems : 1;
    g_wminfo.maxsecret = g_totalsecret > 0 ? g_totalsecret : 1;
    g_wminfo.skills = g_player.killcount;
    g_wminfo.sitems = g_player.itemcount;
    g_wminfo.ssecret = g_player.secretcount;
    g_wminfo.stime = g_leveltime;
    g_wminfo.partime = TICRATE * 30 * (g_gamemap <= 9 ? g_gamemap : 3);

    g_gamestate = GS_INTERMISSION;
    g_viewactive = false;
    WI_Start(g_wminfo);
}

void G_WorldDone() {
    g_gameaction = GA_WORLDDONE;
}

void G_DoWorldDone() {
    g_gamestate = GS_LEVEL;
    g_gamemap = g_wminfo.next + 1;
    G_DoLoadLevel();
    g_gameaction = GA_NOTHING;
    g_viewactive = true;
}

void G_DeferedPlayDemo(const string &in name) {
    g_defdemoname = name;
    g_gameaction = GA_PLAYDEMO;
}

void G_DoPlayDemo() {
    g_gameaction = GA_NOTHING;
    int lump = W_CheckNumForName(g_defdemoname);
    if (lump < 0) {
        g_advancedemo = true;
        return;
    }
    W_ReadLumpBytes(lump, g_demobuffer);
    if (g_demobuffer.length() < 14) {
        g_advancedemo = true;
        return;
    }
    int version = int(g_demobuffer[0]);
    if (version < 104 || version > 110) {
        g_advancedemo = true;
        return;
    }
    Skill skill = Skill(clampInt(int(g_demobuffer[1]), 0, 4));
    int episode = int(g_demobuffer[2]);
    int mapNum = int(g_demobuffer[3]);
    g_demoPos = 13;

    G_InitNew(skill, episode, mapNum);
    g_usergame = false;
    g_demoplayback = true;
}

void G_BuildTiccmd(TicCmd &out cmd) {
    cmd.clear();

    if (g_demoplayback) {
        if (g_demoPos + 4 > g_demobuffer.length() || g_demobuffer[g_demoPos] == 0x80) {
            g_demoplayback = false;
            g_advancedemo = true;
            return;
        }
        cmd.forwardmove = int8(g_demobuffer[g_demoPos++]);
        cmd.sidemove = int8(g_demobuffer[g_demoPos++]);
        cmd.angleturn = int16(int(g_demobuffer[g_demoPos++]) << 8);
        cmd.buttons = g_demobuffer[g_demoPos++];
        return;
    }

    int speed = (g_gamekeydown[DKEY_RSHIFT] || g_alwaysRun) ? 1 : 0;
    bool strafe = g_gamekeydown[DKEY_RALT];

    int forward = 0;
    int side = 0;

    bool keyFwd = g_gamekeydown[DKEY_UPARROW] || (g_controlPreset == CONTROLS_WASD && g_gamekeydown[119]);   // 'w'
    bool keyBack = g_gamekeydown[DKEY_DOWNARROW] || (g_controlPreset == CONTROLS_WASD && g_gamekeydown[115]); // 's'
    bool keyLeft = g_gamekeydown[DKEY_LEFTARROW] || (g_controlPreset == CONTROLS_WASD && g_gamekeydown[113]); // 'q'
    bool keyRight = g_gamekeydown[DKEY_RIGHTARROW] || (g_controlPreset == CONTROLS_WASD && g_gamekeydown[101]); // 'e'
    bool keyStrafeL = g_gamekeydown[DKEY_STRAFE_L] || (g_controlPreset == CONTROLS_WASD && g_gamekeydown[97]);  // 'a'
    bool keyStrafeR = g_gamekeydown[DKEY_STRAFE_R] || (g_controlPreset == CONTROLS_WASD && g_gamekeydown[100]); // 'd'

    if (keyLeft || keyRight) g_turnheld++;
    else g_turnheld = 0;
    int tspeed = (g_turnheld < 6) ? 2 : speed;

    if (strafe) {
        if (keyRight) side += g_sidemove[speed];
        if (keyLeft) side -= g_sidemove[speed];
    } else {
        if (keyRight) cmd.angleturn -= int16(g_angleturn[tspeed]);
        if (keyLeft) cmd.angleturn += int16(g_angleturn[tspeed]);
    }

    if (keyFwd) forward += g_forwardmove[speed];
    if (keyBack) forward -= g_forwardmove[speed];
    if (keyStrafeR) side += g_sidemove[speed];
    if (keyStrafeL) side -= g_sidemove[speed];

    if (g_gamekeydown[DKEY_FIRE] || g_gamekeydown[DKEY_RCTRL]) cmd.buttons |= BT_ATTACK;
    if (g_gamekeydown[DKEY_USE] || g_gamekeydown[32] || (g_controlPreset == CONTROLS_WASD && g_gamekeydown[102])) {
        cmd.buttons |= BT_USE;
    }

    // Weapon keys 1..7
    for (int i = 0; i < 7; ++i) {
        if (g_gamekeydown[49 + i]) { // '1'..'7'
            cmd.buttons |= BT_CHANGE;
            cmd.buttons |= uint8(i << BT_WEAPONSHIFT);
            break;
        }
    }

    int maxM = g_forwardmove[1];
    forward = clampInt(forward, -maxM, maxM);
    side = clampInt(side, -maxM, maxM);
    cmd.forwardmove = int8(forward);
    cmd.sidemove = int8(side);
}

bool G_Responder(DoomEvent@ ev) {
    if (g_gamestate == GS_LEVEL && ev.type == EV_KEYDOWN && ev.data1 == DKEY_PAUSE) {
        g_paused = !g_paused;
        return true;
    }

    if (g_gamestate == GS_LEVEL) {
        if (HU_Responder(ev)) return true;
        if (ST_Responder(ev)) return true;
        if (AM_Responder(ev)) return true;
    } else if (g_gamestate == GS_FINALE) {
        if (F_Responder(ev)) return true;
    }

    if (ev.type == EV_KEYDOWN) {
        if (ev.data1 >= 0 && ev.data1 < 256) g_gamekeydown[ev.data1] = true;
        return true;
    } else if (ev.type == EV_KEYUP) {
        if (ev.data1 >= 0 && ev.data1 < 256) g_gamekeydown[ev.data1] = false;
        return false;
    }
    return false;
}

// ============================================================================
// Persistent Save / Load via Flarial V3 scriptStore("doom_saves")
// ============================================================================
void G_SaveGame(int slot, const string &in desc) {
    g_savegameslot = slot;
    g_savedescription = desc;
    g_gameaction = GA_SAVEGAME;
}

void G_LoadGame(int slot) {
    g_savegameslot = slot;
    g_gameaction = GA_LOADGAME;
}

void G_DoSaveGame() {
    g_gameaction = GA_NOTHING;
    if (!g_usergame || g_gamestate != GS_LEVEL || g_player.mo is null) return;

    StoreCollection@ store = scriptStore("doom_saves");
    if (store is null || !store.available()) {
        g_player.message = "SAVE FAILED (STORE UNAVAILABLE)";
        return;
    }

    string scope = "slot_" + formatInt(g_savegameslot);
    array<StoreRecord>@ oldRecs = store.recordsIn(scope);
    for (uint i = 0; i < oldRecs.length(); ++i) {
        store.remove(oldRecs[i].id);
    }

    StoreRecord rec;
    rec.scope = scope;
    rec.setString("desc", g_savedescription.isEmpty() ? (P_GetMapLumpName(g_gameepisode, g_gamemap)) : g_savedescription);
    rec.setInt("skill", int(g_gameskill));
    rec.setInt("episode", g_gameepisode);
    rec.setInt("map", g_gamemap);
    rec.setInt("health", g_player.health);
    rec.setInt("armor", g_player.armorpoints);
    rec.setInt("armortype", g_player.armortype);
    rec.setInt("readyweapon", g_player.readyweapon);
    rec.setInt("px", g_player.mo.x);
    rec.setInt("py", g_player.mo.y);
    rec.setInt("pz", g_player.mo.z);
    rec.setInt("pangle", int(g_player.mo.angle));
    rec.setInt("ammo0", g_player.ammo[0]);
    rec.setInt("ammo1", g_player.ammo[1]);
    rec.setInt("ammo2", g_player.ammo[2]);
    rec.setInt("ammo3", g_player.ammo[3]);

    int wmask = 0;
    for (int i = 0; i < NUMWEAPONS; ++i) if (g_player.weaponowned[i]) wmask |= (1 << i);
    // Store weapon/card bitmask in a second compact record
    store.insert(rec);

    StoreRecord rec2;
    rec2.scope = scope;
    rec2.setInt("wmask", wmask);
    int cmask = 0;
    for (int i = 0; i < NUMCARDS; ++i) if (g_player.cards[i]) cmask |= (1 << i);
    rec2.setInt("cmask", cmask);
    rec2.setBool("backpack", g_player.backpack);
    store.insert(rec2);
    store.flush();

    g_player.message = "GAME SAVED.";
}

void G_DoLoadGame() {
    g_gameaction = GA_NOTHING;
    StoreCollection@ store = scriptStore("doom_saves");
    if (store is null || !store.available()) return;

    string scope = "slot_" + formatInt(g_savegameslot);
    array<StoreRecord>@ recs = store.recordsIn(scope);
    if (recs.length() == 0) return;

    StoreRecord r = recs[0];
    Skill sk = Skill(clampInt(r.getInt("skill", int(SK_MEDIUM)), 0, 4));
    int ep = r.getInt("episode", 1);
    int mp = r.getInt("map", 1);

    G_InitNew(sk, ep, mp);

    g_player.health = r.getInt("health", 100);
    g_player.armorpoints = r.getInt("armor", 0);
    g_player.armortype = r.getInt("armortype", 0);
    g_player.readyweapon = clampInt(r.getInt("readyweapon", WP_PISTOL), 0, NUMWEAPONS - 1);
    g_player.pendingweapon = g_player.readyweapon;
    g_player.ammo[0] = r.getInt("ammo0", 50);
    g_player.ammo[1] = r.getInt("ammo1", 0);
    g_player.ammo[2] = r.getInt("ammo2", 0);
    g_player.ammo[3] = r.getInt("ammo3", 0);

    if (recs.length() >= 2) {
        int wmask = recs[1].getInt("wmask", 3);
        for (int i = 0; i < NUMWEAPONS; ++i) g_player.weaponowned[i] = ((wmask & (1 << i)) != 0);
        int cmask = recs[1].getInt("cmask", 0);
        for (int i = 0; i < NUMCARDS; ++i) g_player.cards[i] = ((cmask & (1 << i)) != 0);
        g_player.backpack = recs[1].getBool("backpack", false);
        if (g_player.backpack) {
            for (int i = 0; i < NUMAMMO; ++i) g_player.maxammo[i] = g_maxammo[i] * 2;
        }
    }

    if (g_player.mo !is null) {
        g_player.mo.health = g_player.health;
        P_TeleportMove(g_player.mo, r.getInt("px", g_player.mo.x), r.getInt("py", g_player.mo.y));
        g_player.mo.z = r.getInt("pz", g_player.mo.floorz);
        g_player.mo.angle = uint(r.getInt("pangle", int(g_player.mo.angle)));
        g_player.viewz = g_player.mo.z + VIEWHEIGHT;
    }
    P_SetupPsprites(g_player);
    g_player.message = "GAME LOADED.";
}

string G_GetSaveSlotLabel(int slot) {
    StoreCollection@ store = scriptStore("doom_saves");
    if (store is null || !store.available()) return "EMPTY SLOT";
    array<StoreRecord>@ recs = store.recordsIn("slot_" + formatInt(slot));
    if (recs.length() == 0) return "EMPTY SLOT";
    return recs[0].getString("desc", "SAVED GAME");
}

void G_Ticker() {
    if (g_player.playerstate == PST_REBORN && g_gamestate == GS_LEVEL) {
        G_DoLoadLevel();
    }

    while (g_gameaction != GA_NOTHING) {
        if (g_gameaction == GA_LOADLEVEL) G_DoLoadLevel();
        else if (g_gameaction == GA_NEWGAME) G_InitNew(g_d_skill, g_d_episode, g_d_map);
        else if (g_gameaction == GA_LOADGAME) G_DoLoadGame();
        else if (g_gameaction == GA_SAVEGAME) G_DoSaveGame();
        else if (g_gameaction == GA_PLAYDEMO) G_DoPlayDemo();
        else if (g_gameaction == GA_COMPLETED) G_DoCompleted();
        else if (g_gameaction == GA_VICTORY) { g_gameaction = GA_NOTHING; F_StartFinale(); }
        else if (g_gameaction == GA_WORLDDONE) G_DoWorldDone();
        else g_gameaction = GA_NOTHING;
    }

    G_BuildTiccmd(g_player.cmd);

    if (g_gamestate == GS_LEVEL) {
        P_Ticker();
        ST_Ticker();
        AM_Ticker();
        HU_Ticker();
    } else if (g_gamestate == GS_INTERMISSION) {
        WI_Ticker();
    } else if (g_gamestate == GS_FINALE) {
        F_Ticker();
    } else if (g_gamestate == GS_DEMOSCREEN) {
        D_PageTicker();
    }
}
