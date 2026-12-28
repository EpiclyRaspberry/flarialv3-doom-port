// ============================================================================
// 29_AudioBridge.as — External Audio Helper Event Bus via scriptStore("doom_audio")
// Emits compact sequenced SFX & Music lump events (NO raw PCM streaming).
// The native Linux helper (doom_audio_helper) watches doom_audio.json,
// reads DS* DMX SFX and D_* MUS tracks from DOOM.WAD, and mixes via SDL2 Audio.
// ============================================================================

bool g_audioEnabled = true;
float g_audioSfxVol = 0.8f;
float g_audioMusVol = 0.5f;
bool g_audioPaused = false;

int g_audioSeq = 0;
string g_audioMusicLump = "";
bool g_audioMusicLoop = true;
string g_audioBusRecId = "";
bool g_audioDirty = false;

class AudioEventItem {
    int seq = 0;
    string lump;
    int vol = 127;
    int sep = 128;
}

const int AUDIO_RING_MAX = 18;
array<AudioEventItem> g_audioRing;

void S_ResetAudio() {
    g_audioRing.resize(0);
    g_audioMusicLump = "";
    g_audioMusicLoop = true;
    g_audioBusRecId = "";
    g_audioDirty = true;
}

void S_SetAudioSettings(bool enabled, float sfxVol, float musVol, bool paused) {
    if (enabled != g_audioEnabled || sfxVol != g_audioSfxVol ||
        musVol != g_audioMusVol || paused != g_audioPaused) {
        g_audioEnabled = enabled;
        g_audioSfxVol = sfxVol;
        g_audioMusVol = musVol;
        g_audioPaused = paused;
        g_audioDirty = true;
    }
}

void S_StartSoundRaw(const string &in lumpName, int vol, int sep) {
    if (!g_audioEnabled || lumpName.isEmpty()) return;
    vol = clampInt(vol, 0, 127);
    sep = clampInt(sep, 0, 255);
    if (vol <= 0) return;

    g_audioSeq++;
    AudioEventItem ev;
    ev.seq = g_audioSeq;
    ev.lump = lumpName;
    ev.vol = vol;
    ev.sep = sep;
    g_audioRing.insertLast(ev);
    while (int(g_audioRing.length()) > AUDIO_RING_MAX) {
        g_audioRing.removeAt(0);
    }
    g_audioDirty = true;
}

void S_StartSound(Mobj@ origin, const string &in lumpName) {
    if (!g_audioEnabled || lumpName.isEmpty()) return;
    if (origin is null || g_player.mo is null || origin is g_player.mo) {
        S_StartSoundRaw(lumpName, 127, 128);
        return;
    }

    int dx = origin.x - g_player.mo.x;
    int dy = origin.y - g_player.mo.y;
    int dist = P_AproxDistance(dx, dy);
    const int clipDist = 1200 * FRACUNIT;
    const int closeDist = 160 * FRACUNIT;
    if (dist >= clipDist) return;

    int vol = 127;
    if (dist > closeDist) {
        vol = 127 * ((clipDist - dist) >>> FRACBITS) / ((clipDist - closeDist) >>> FRACBITS);
    }
    if (vol <= 2) return;

    uint ang = R_PointToAngle2(g_player.mo.x, g_player.mo.y, origin.x, origin.y);
    uint delta = ang - g_player.mo.angle;
    int fine = int(delta >> ANGLETOFINESHIFT) & FINEMASK;
    int sep = 128 - (FixedMul(96 * FRACUNIT, finesine[fine]) >>> FRACBITS);
    S_StartSoundRaw(lumpName, vol, clampInt(sep, 0, 255));
}

void S_StartSectorSound(Sector@ sec, const string &in lumpName) {
    if (!g_audioEnabled || lumpName.isEmpty()) return;
    if (sec is null || g_player.mo is null) {
        S_StartSoundRaw(lumpName, 127, 128);
        return;
    }
    int dx = sec.soundorgX - g_player.mo.x;
    int dy = sec.soundorgY - g_player.mo.y;
    int dist = P_AproxDistance(dx, dy);
    const int clipDist = 1200 * FRACUNIT;
    const int closeDist = 160 * FRACUNIT;
    if (dist >= clipDist) return;
    int vol = 127;
    if (dist > closeDist) {
        vol = 127 * ((clipDist - dist) >>> FRACBITS) / ((clipDist - closeDist) >>> FRACBITS);
    }
    if (vol <= 2) return;
    uint ang = R_PointToAngle2(g_player.mo.x, g_player.mo.y, sec.soundorgX, sec.soundorgY);
    uint delta = ang - g_player.mo.angle;
    int fine = int(delta >> ANGLETOFINESHIFT) & FINEMASK;
    int sep = 128 - (FixedMul(96 * FRACUNIT, finesine[fine]) >>> FRACBITS);
    S_StartSoundRaw(lumpName, vol, clampInt(sep, 0, 255));
}

void S_ChangeMusic(const string &in lumpName, bool looping = true) {
    if (lumpName == g_audioMusicLump && looping == g_audioMusicLoop) return;
    g_audioMusicLump = lumpName;
    g_audioMusicLoop = looping;
    g_audioDirty = true;
}

void S_StartLevelMusic() {
    if (g_gamemode == GM_COMMERCIAL) {
        const array<string> d2mus = {
            "D_RUNNIN","D_STALKS","D_COUNTD","D_BETWEE","D_DOOM","D_THE_DA","D_SHAWN","D_DDTBLU",
            "D_IN_CIT","D_DEAD","D_STLKS2","D_THEDA2","D_DOOM2","D_DDTBL2","D_RUNNI2","D_DEAD2",
            "D_STLKS3","D_ROMERO","D_SHAWN2","D_MESSAG","D_COUNT2","D_DDTBL3","D_AMPIE","D_THEDA3",
            "D_ADRIAN","D_MESSG2","D_ROMER2","D_TENSE","D_SHAWN3","D_OPENIN","D_EVIL","D_ULTIMA"
        };
        int idx = clampInt(g_gamemap - 1, 0, int(d2mus.length()) - 1);
        S_ChangeMusic(d2mus[idx], true);
    } else {
        int ep = clampInt(g_gameepisode, 1, 4);
        int mp = clampInt(g_gamemap, 1, 9);
        if (ep == 4) {
            // Ultimate DOOM Episode 4 reuses E1-E3 tracks
            const array<string> e4mus = {
                "D_E3M4","D_E3M2","D_E3M3","D_E1M5","D_E2M7","D_E2M4","D_E2M6","D_E2M5","D_E1M9"
            };
            S_ChangeMusic(e4mus[mp - 1], true);
        } else {
            S_ChangeMusic("D_E" + formatInt(ep) + "M" + formatInt(mp), true);
        }
    }
}

void S_FlushAudio() {
    if (!g_audioDirty) return;
    g_audioDirty = false;

    StoreCollection@ store = scriptStore("doom_audio");
    if (store is null || !store.available()) return;

    if (g_audioBusRecId.isEmpty()) {
        array<StoreRecord>@ existing = store.recordsIn("bus");
        if (existing.length() > 0) {
            g_audioBusRecId = existing[0].id;
            for (uint i = 1; i < existing.length(); ++i) store.remove(existing[i].id);
        }
    }

    StoreRecord rec;
    rec.id = g_audioBusRecId;
    rec.scope = "bus";
    rec.setInt("seq", g_audioSeq);
    rec.setFloat("sfx_vol", g_audioEnabled ? g_audioSfxVol : 0.0f);
    rec.setFloat("mus_vol", g_audioEnabled ? g_audioMusVol : 0.0f);
    rec.setBool("paused", g_audioPaused || !g_audioEnabled);
    rec.setString("music", g_audioMusicLump.isEmpty() ? "" : (g_audioMusicLump + "," + (g_audioMusicLoop ? "1" : "0")));

    // Pack up to 18 events across q0, q1, q2 (<= 240 bytes each)
    array<string> qs(3, "");
    int qi = 0;
    for (uint i = 0; i < g_audioRing.length(); ++i) {
        string tok = formatInt(g_audioRing[i].seq) + "," + g_audioRing[i].lump + "," +
                     formatInt(g_audioRing[i].vol) + "," + formatInt(g_audioRing[i].sep) + ";";
        if (qs[qi].length() + tok.length() > 240) {
            qi++;
            if (qi >= 3) break;
        }
        qs[qi] += tok;
    }
    rec.setString("q0", qs[0]);
    rec.setString("q1", qs[1]);
    rec.setString("q2", qs[2]);

    if (g_audioBusRecId.isEmpty()) {
        g_audioBusRecId = store.insert(rec);
    } else {
        if (!store.update(rec)) {
            g_audioBusRecId = store.insert(rec);
        }
    }
    store.flush();
}
