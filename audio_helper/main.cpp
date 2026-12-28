// DOOM External Audio Helper for Flarial V3 Pure-AngelScript DOOM (Windows & Linux)
// Watches Flarial's script-store/doom-v3/doom_audio.json (inotify on Linux,
// low-latency 5 ms stat poll on Windows), looks up DS* DMX SFX lumps and
// D_* MUS music lumps directly inside your local DOOM WAD, and plays 16-channel
// stereo SFX + synthesized DOOM MUS music via SDL2 Audio.

#define SDL_MAIN_HANDLED
#include <SDL.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <regex>
#include <string>
#include <unordered_map>
#include <vector>

#if defined(__linux__)
#include <sys/inotify.h>
#include <sys/select.h>
#include <unistd.h>
#endif

namespace fs = std::filesystem;

static std::atomic<bool> g_running{true};
static void handleSig(int) { g_running = false; }

static constexpr int OUT_RATE = 44100;
static constexpr int MAX_SFX_CHANNELS = 16;
static constexpr int MAX_SYNTH_VOICES = 24;

// ============================================================================
// WAD Reader (reads DS* SFX and D_* MUS lumps directly from DOOM.WAD)
// ============================================================================
struct SfxSample {
    int sampleRate = 11025;
    std::vector<float> pcm; // -1.0 .. 1.0
};

struct WadAudio {
    std::vector<uint8_t> raw;
    std::unordered_map<std::string, std::pair<uint32_t, uint32_t>> lumps; // name -> (pos, size)
    std::unordered_map<std::string, SfxSample> sfxCache;

    bool load(const fs::path &wadPath) {
        std::ifstream f(wadPath, std::ios::binary);
        if (!f) {
            fprintf(stderr, "[doom_audio_helper] Cannot open WAD: %s\n", wadPath.string().c_str());
            return false;
        }
        raw.assign((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
        if (raw.size() < 12) return false;
        uint32_t numLumps = readU32(4);
        uint32_t dirOfs = readU32(8);
        if (dirOfs + numLumps * 16 > raw.size()) return false;

        for (uint32_t i = 0; i < numLumps; ++i) {
            uint32_t e = dirOfs + i * 16;
            uint32_t pos = readU32(e);
            uint32_t sz = readU32(e + 4);
            std::string name;
            for (int k = 0; k < 8; ++k) {
                char c = (char)raw[e + 8 + k];
                if (c == 0) break;
                if (c >= 'a' && c <= 'z') c -= 32;
                name.push_back(c);
            }
            lumps[name] = {pos, sz};
        }
        fprintf(stderr, "[doom_audio_helper] Loaded WAD %s (%zu bytes, %u lumps)\n",
                wadPath.filename().string().c_str(), raw.size(), numLumps);
        return true;
    }

    uint16_t readU16(uint32_t ofs) const {
        return (uint16_t)(raw[ofs] | (raw[ofs + 1] << 8));
    }
    uint32_t readU32(uint32_t ofs) const {
        return (uint32_t)raw[ofs] | ((uint32_t)raw[ofs + 1] << 8) |
               ((uint32_t)raw[ofs + 2] << 16) | ((uint32_t)raw[ofs + 3] << 24);
    }

    const SfxSample *getSfx(const std::string &name) {
        auto it = sfxCache.find(name);
        if (it != sfxCache.end()) return &it->second;
        auto lit = lumps.find(name);
        if (lit == lumps.end()) return nullptr;
        uint32_t pos = lit->second.first;
        uint32_t sz = lit->second.second;
        if (sz < 8 || pos + sz > raw.size()) return nullptr;

        uint16_t fmt = readU16(pos);
        uint16_t rate = readU16(pos + 2);
        uint32_t count = readU32(pos + 4);
        if (fmt != 3 || rate == 0) return nullptr;
        if (count > sz - 8) count = sz - 8;

        // DMX format has 16 pad bytes at start and 16 at end when count > 32
        uint32_t start = (count > 32) ? 16 : 0;
        uint32_t end = (count > 32) ? (count - 16) : count;

        SfxSample samp;
        samp.sampleRate = (int)rate;
        samp.pcm.reserve(end - start);
        for (uint32_t i = start; i < end; ++i) {
            samp.pcm.push_back(((float)raw[pos + 8 + i] - 128.0f) / 128.0f);
        }
        auto [ins, _] = sfxCache.emplace(name, std::move(samp));
        return &ins->second;
    }

    bool getLumpBytes(const std::string &name, std::vector<uint8_t> &out) const {
        auto it = lumps.find(name);
        if (it == lumps.end()) return false;
        uint32_t pos = it->second.first;
        uint32_t sz = it->second.second;
        if (pos + sz > raw.size()) return false;
        out.assign(raw.begin() + pos, raw.begin() + pos + sz);
        return true;
    }
};

// ============================================================================
// Built-in DOOM MUS Sequencer & Retro FM Synth (zero external dependencies)
// ============================================================================
struct SynthVoice {
    bool active = false;
    int channel = 0;
    int note = 0;
    bool percussion = false;
    float phase = 0.0f;
    float modPhase = 0.0f;
    float freq = 440.0f;
    float env = 0.0f;
    float vel = 1.0f;
    bool releasing = false;
    uint32_t rng = 1234567u;
};

struct MusPlayer {
    std::vector<uint8_t> data;
    std::string currentTrack;
    bool playing = false;
    bool looping = true;
    uint32_t scoreStart = 0;
    uint32_t scoreLen = 0;
    uint32_t pos = 0;
    double samplesUntilNext = 0.0;
    int chanVol[16];
    int chanPatch[16];
    float chanBend[16];
    SynthVoice voices[MAX_SYNTH_VOICES];

    MusPlayer() { resetChannels(); }

    void resetChannels() {
        for (int i = 0; i < 16; ++i) {
            chanVol[i] = 100;
            chanPatch[i] = 0;
            chanBend[i] = 0.0f;
        }
        for (auto &v : voices) v.active = false;
    }

    void stop() {
        playing = false;
        currentTrack.clear();
        resetChannels();
    }

    bool start(const WadAudio &wad, const std::string &lumpName, bool loop) {
        if (lumpName.empty()) { stop(); return false; }
        if (lumpName == currentTrack && playing) { looping = loop; return true; }
        std::vector<uint8_t> bytes;
        if (!wad.getLumpBytes(lumpName, bytes)) return false;
        if (bytes.size() < 16 || memcmp(bytes.data(), "MUS\x1a", 4) != 0) return false;

        data = std::move(bytes);
        scoreLen = (uint32_t)(data[4] | (data[5] << 8));
        scoreStart = (uint32_t)(data[6] | (data[7] << 8));
        if (scoreStart >= data.size()) return false;
        pos = scoreStart;
        samplesUntilNext = 0.0;
        looping = loop;
        currentTrack = lumpName;
        resetChannels();
        playing = true;
        fprintf(stderr, "[doom_audio_helper] Music -> %s (loop=%d)\n", lumpName.c_str(), loop ? 1 : 0);
        return true;
    }

    void noteOn(int ch, int note, int vel) {
        int slot = -1;
        float quietest = 1e9f;
        for (int i = 0; i < MAX_SYNTH_VOICES; ++i) {
            if (!voices[i].active) { slot = i; break; }
            if (voices[i].env < quietest) { quietest = voices[i].env; slot = i; }
        }
        if (slot < 0) return;
        auto &v = voices[slot];
        v.active = true;
        v.channel = ch;
        v.note = note;
        v.percussion = (ch == 15);
        v.phase = 0.0f;
        v.modPhase = 0.0f;
        v.freq = 440.0f * std::pow(2.0f, ((float)note - 69.0f) / 12.0f);
        v.env = 1.0f;
        v.vel = std::clamp((float)vel / 127.0f, 0.05f, 1.0f);
        v.releasing = false;
        v.rng = (uint32_t)(note * 2654435761u + ch * 97u + 1u);
    }

    void noteOff(int ch, int note) {
        for (auto &v : voices) {
            if (v.active && v.channel == ch && v.note == note) v.releasing = true;
        }
    }

    void stepEvents() {
        while (playing && samplesUntilNext <= 0.0) {
            if (pos >= data.size() || pos >= scoreStart + scoreLen) {
                if (looping) { pos = scoreStart; resetChannels(); }
                else { playing = false; return; }
            }
            uint8_t ev = data[pos++];
            bool last = (ev & 0x80) != 0;
            int evType = (ev >> 4) & 0x07;
            int ch = ev & 0x0F;

            if (evType == 0) { // Release note
                if (pos < data.size()) noteOff(ch, data[pos++] & 0x7F);
            } else if (evType == 1) { // Play note
                if (pos < data.size()) {
                    uint8_t b = data[pos++];
                    int note = b & 0x7F;
                    int vel = chanVol[ch];
                    if ((b & 0x80) != 0 && pos < data.size()) {
                        vel = data[pos++] & 0x7F;
                        chanVol[ch] = vel;
                    }
                    noteOn(ch, note, vel);
                }
            } else if (evType == 2) { // Pitch wheel
                if (pos < data.size()) {
                    uint8_t b = data[pos++];
                    chanBend[ch] = ((float)b - 128.0f) / 64.0f; // +-2 semitones
                }
            } else if (evType == 3) { // System event
                if (pos < data.size()) pos++;
            } else if (evType == 4) { // Controller
                if (pos + 1 < data.size()) {
                    uint8_t ctrl = data[pos++];
                    uint8_t val = data[pos++];
                    if (ctrl == 0) chanPatch[ch] = val;
                    else if (ctrl == 3) chanVol[ch] = val & 0x7F;
                }
            } else if (evType == 6) { // End of score
                if (looping) { pos = scoreStart; resetChannels(); continue; }
                else { playing = false; return; }
            }

            if (last) {
                uint32_t ticks = 0;
                while (pos < data.size()) {
                    uint8_t b = data[pos++];
                    ticks = (ticks << 7) | (b & 0x7F);
                    if ((b & 0x80) == 0) break;
                }
                // DOOM MUS runs at 140 Hz ticks
                samplesUntilNext += (double)ticks * ((double)OUT_RATE / 140.0);
            }
        }
    }

    float renderSample() {
        if (!playing) return 0.0f;
        stepEvents();
        samplesUntilNext -= 1.0;

        float mix = 0.0f;
        const float dt = 1.0f / (float)OUT_RATE;
        for (auto &v : voices) {
            if (!v.active) continue;
            float s = 0.0f;
            if (v.percussion) {
                // Simple retro drum: kick (<45) vs snare/hat
                v.rng = v.rng * 1664525u + 1013904223u;
                float noise = ((float)(int32_t)v.rng) / 2147483648.0f;
                if (v.note < 40) {
                    v.phase += (55.0f + 90.0f * v.env) * dt;
                    s = std::sin(v.phase * 6.2831853f) * 0.9f + noise * 0.15f;
                    v.env *= 0.9992f;
                } else {
                    s = noise * 0.5f;
                    v.env *= 0.9985f;
                }
            } else {
                float bendMul = std::pow(2.0f, chanBend[v.channel] / 12.0f);
                float f = v.freq * bendMul;
                v.phase += f * dt;
                if (v.phase >= 1.0f) v.phase -= 1.0f;
                v.modPhase += (f * 2.0f) * dt;
                if (v.modPhase >= 1.0f) v.modPhase -= 1.0f;
                // 2-op FM tone (AdLib/OPL2 inspired)
                float mod = std::sin(v.modPhase * 6.2831853f) * (1.2f * v.env);
                s = std::sin(v.phase * 6.2831853f + mod);
                // Slight sawtooth grit for guitar/bass patches
                if (chanPatch[v.channel] >= 24 && chanPatch[v.channel] <= 40) {
                    s = s * 0.65f + (2.0f * v.phase - 1.0f) * 0.35f;
                }
                v.env *= v.releasing ? 0.9980f : 0.99993f;
            }
            if (v.env < 0.002f) { v.active = false; continue; }
            float gain = v.env * v.vel * ((float)chanVol[v.channel] / 127.0f) * 0.14f;
            mix += s * gain;
        }
        return mix;
    }
};

// ============================================================================
// Stereo SDL2 Mixer
// ============================================================================
struct ActiveSfx {
    bool active = false;
    const SfxSample *sample = nullptr;
    double pos = 0.0;
    double step = 0.25;
    float leftGain = 1.0f;
    float rightGain = 1.0f;
};

struct AudioEngine {
    std::mutex mtx;
    WadAudio wad;
    ActiveSfx channels[MAX_SFX_CHANNELS];
    MusPlayer mus;
    float sfxVolume = 0.8f;
    float musVolume = 0.5f;
    bool paused = false;

    void playSfx(const std::string &lumpName, int vol, int sep) {
        const SfxSample *samp = wad.getSfx(lumpName);
        if (!samp || samp->pcm.empty()) return;

        std::lock_guard<std::mutex> lk(mtx);
        int slot = -1;
        for (int i = 0; i < MAX_SFX_CHANNELS; ++i) {
            if (!channels[i].active) { slot = i; break; }
        }
        if (slot < 0) slot = 0; // steal oldest

        float v = std::clamp((float)vol / 127.0f, 0.0f, 1.0f);
        float pan = std::clamp((float)sep / 255.0f, 0.0f, 1.0f); // 0=left, 0.5=center, 1=right
        channels[slot].active = true;
        channels[slot].sample = samp;
        channels[slot].pos = 0.0;
        channels[slot].step = (double)samp->sampleRate / (double)OUT_RATE;
        channels[slot].leftGain = v * std::cos(pan * 1.5707963f);
        channels[slot].rightGain = v * std::sin(pan * 1.5707963f);
    }

    void setMusic(const std::string &lumpName, bool loop) {
        std::lock_guard<std::mutex> lk(mtx);
        mus.start(wad, lumpName, loop);
    }

    void callback(int16_t *out, int frames) {
        std::lock_guard<std::mutex> lk(mtx);
        if (paused) {
            std::memset(out, 0, (size_t)frames * 2 * sizeof(int16_t));
            return;
        }
        for (int i = 0; i < frames; ++i) {
            float m = mus.renderSample() * musVolume;
            float l = m;
            float r = m;

            for (int c = 0; c < MAX_SFX_CHANNELS; ++c) {
                auto &ch = channels[c];
                if (!ch.active || !ch.sample) continue;
                size_t idx = (size_t)ch.pos;
                if (idx >= ch.sample->pcm.size()) {
                    ch.active = false;
                    continue;
                }
                float s0 = ch.sample->pcm[idx];
                float s1 = (idx + 1 < ch.sample->pcm.size()) ? ch.sample->pcm[idx + 1] : s0;
                float frac = (float)(ch.pos - (double)idx);
                float sample = (s0 + (s1 - s0) * frac) * sfxVolume;
                l += sample * ch.leftGain;
                r += sample * ch.rightGain;
                ch.pos += ch.step;
            }

            // Soft clip
            l = std::tanh(l);
            r = std::tanh(r);
            out[i * 2 + 0] = (int16_t)std::clamp((int)(l * 32000.0f), -32767, 32767);
            out[i * 2 + 1] = (int16_t)std::clamp((int)(r * 32000.0f), -32767, 32767);
        }
    }
};

static void sdlAudioCb(void *userdata, Uint8 *stream, int len) {
    auto *eng = static_cast<AudioEngine *>(userdata);
    eng->callback(reinterpret_cast<int16_t *>(stream), len / (2 * (int)sizeof(int16_t)));
}

// ============================================================================
// JSON Event Bus Parser (reads script-store/doom-v3/doom_audio.json)
// ============================================================================
static std::string extractJsonString(const std::string &json, const std::string &key) {
    // Matches Flarial scriptStore format: "key":{"t":"s","v":"value"}
    std::regex rx("\"" + key + "\"\\s*:\\s*\\{\\s*\"t\"\\s*:\\s*\"s\"\\s*,\\s*\"v\"\\s*:\\s*\"([^\"]*)\"");
    std::smatch m;
    return std::regex_search(json, m, rx) ? m[1].str() : "";
}

static double extractJsonNum(const std::string &json, const std::string &key, double def) {
    // Matches Flarial scriptStore format: "key":{"t":"i"|"f","v":123.45}
    std::regex rx("\"" + key + "\"\\s*:\\s*\\{\\s*\"t\"\\s*:\\s*\"[if]\"\\s*,\\s*\"v\"\\s*:\\s*(-?[0-9]+(?:\\.[0-9]+)?)");
    std::smatch m;
    return std::regex_search(json, m, rx) ? std::stod(m[1].str()) : def;
}

static bool extractJsonBool(const std::string &json, const std::string &key, bool def) {
    // Matches Flarial scriptStore format: "key":{"t":"b","v":true|false}
    std::regex rx("\"" + key + "\"\\s*:\\s*\\{\\s*\"t\"\\s*:\\s*\"b\"\\s*,\\s*\"v\"\\s*:\\s*(true|false)");
    std::smatch m;
    return std::regex_search(json, m, rx) ? (m[1].str() == "true") : def;
}

static int g_lastPlayedSeq = 0;

static void processBusFile(AudioEngine &eng, const fs::path &busFile) {
    std::ifstream f(busFile);
    if (!f) return;
    std::string json((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
    if (json.empty()) return;

    int busSeq = (int)extractJsonNum(json, "seq", 0);
    if (busSeq < g_lastPlayedSeq - 100) {
        // Plugin reloaded -> reset sequence counter
        g_lastPlayedSeq = 0;
    }

    {
        std::lock_guard<std::mutex> lk(eng.mtx);
        eng.sfxVolume = (float)extractJsonNum(json, "sfx_vol", 0.8);
        eng.musVolume = (float)extractJsonNum(json, "mus_vol", 0.5);
        eng.paused = extractJsonBool(json, "paused", false);
    }

    std::string musStr = extractJsonString(json, "music");
    if (!musStr.empty()) {
        auto comma = musStr.find(',');
        std::string lump = (comma == std::string::npos) ? musStr : musStr.substr(0, comma);
        bool loop = (comma == std::string::npos) ? true : (musStr.substr(comma + 1) != "0");
        eng.setMusic(lump, loop);
    }

    // Parse SFX queue chunks q0, q1, q2 ("seq,LUMP,vol,sep;...")
    std::vector<std::tuple<int, std::string, int, int>> pending;
    for (int qi = 0; qi < 3; ++qi) {
        std::string q = extractJsonString(json, "q" + std::to_string(qi));
        if (q.empty()) continue;
        size_t start = 0;
        while (start < q.size()) {
            size_t end = q.find(';', start);
            if (end == std::string::npos) end = q.size();
            std::string tok = q.substr(start, end - start);
            start = end + 1;
            if (tok.empty()) continue;

            size_t c1 = tok.find(',');
            size_t c2 = (c1 != std::string::npos) ? tok.find(',', c1 + 1) : std::string::npos;
            size_t c3 = (c2 != std::string::npos) ? tok.find(',', c2 + 1) : std::string::npos;
            if (c1 != std::string::npos && c2 != std::string::npos && c3 != std::string::npos) {
                int seq = atoi(tok.substr(0, c1).c_str());
                std::string lump = tok.substr(c1 + 1, c2 - c1 - 1);
                int vol = atoi(tok.substr(c2 + 1, c3 - c2 - 1).c_str());
                int sep = atoi(tok.substr(c3 + 1).c_str());
                if (seq > g_lastPlayedSeq) {
                    pending.emplace_back(seq, lump, vol, sep);
                }
            }
        }
    }

    std::sort(pending.begin(), pending.end(), [](const auto &a, const auto &b) {
        return std::get<0>(a) < std::get<0>(b);
    });

    for (const auto &[seq, lump, vol, sep] : pending) {
        if (seq > g_lastPlayedSeq) {
            fprintf(stderr, "[doom_audio_helper] SFX #%d -> %s (vol=%d sep=%d)\n", seq, lump.c_str(), vol, sep);
            eng.playSfx(lump, vol, sep);
            g_lastPlayedSeq = seq;
        }
    }
}

static fs::path defaultBusPath() {
#if defined(_WIN32)
    const char *appdata = std::getenv("APPDATA");
    if (appdata && *appdata) {
        return fs::path(appdata) / "flarial" / "script-store" / "doom-v3" / "doom_audio.json";
    }
    return fs::path("doom_audio.json");
#else
    const char *home = std::getenv("HOME");
    const char *user = std::getenv("USER");
    if (home && *home && user && *user) {
        return fs::path(home) / ".local" / "share" / "bedrock-on-linux" / "compatdata" / "pfx" /
               "drive_c" / "users" / user / "AppData" / "Roaming" / "flarial" / "script-store" /
               "doom-v3" / "doom_audio.json";
    }
    return fs::path("doom_audio.json");
#endif
}

static void printUsage(const char *prog) {
    fprintf(stderr,
            "Usage: %s --iwad <path/to/DOOM.WAD> [--watch <path/to/doom_audio.json>]\n"
            "          [--test-sfx <DSPISTOL>] [--test-mus <D_E1M1>]\n\n"
            "Options:\n"
            "  --iwad <file>     Path to your local DOOM IWAD (default: ./DOOM.WAD)\n"
            "  --watch <file>    Path to Flarial's doom_audio.json\n"
            "                    (Windows default: %%APPDATA%%\\flarial\\script-store\\doom-v3\\doom_audio.json)\n"
            "  --test-sfx <lump> Play a single SFX lump and exit (e.g. DSPISTOL)\n"
            "  --test-mus <lump> Play a single MUS lump for 1.5s and exit (e.g. D_E1M1)\n",
            prog);
}

int main(int argc, char **argv) {
    fs::path iwad = "DOOM.WAD";
    fs::path busFile = defaultBusPath();
    std::string testSfx = "";
    std::string testMus = "";

    for (int i = 1; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "-h" || a == "--help") {
            printUsage(argv[0]);
            return 0;
        }
        if (a == "--iwad" && i + 1 < argc) iwad = argv[++i];
        else if (a == "--watch" && i + 1 < argc) busFile = argv[++i];
        else if (a == "--test-sfx" && i + 1 < argc) testSfx = argv[++i];
        else if (a == "--test-mus" && i + 1 < argc) testMus = argv[++i];
    }

    std::signal(SIGINT, handleSig);
    std::signal(SIGTERM, handleSig);

    AudioEngine engine;
    if (!engine.wad.load(iwad)) {
        printUsage(argv[0]);
        return 1;
    }

    SDL_SetMainReady();
    if (SDL_Init(SDL_INIT_AUDIO) != 0) {
        fprintf(stderr, "[doom_audio_helper] SDL_Init(AUDIO) failed: %s\n", SDL_GetError());
        return 1;
    }

    SDL_AudioSpec want{}, have{};
    want.freq = OUT_RATE;
    want.format = AUDIO_S16SYS;
    want.channels = 2;
    want.samples = 512; // ~11.6 ms buffer latency
    want.callback = sdlAudioCb;
    want.userdata = &engine;

    SDL_AudioDeviceID dev = SDL_OpenAudioDevice(nullptr, 0, &want, &have, 0);
    if (dev == 0) {
        fprintf(stderr, "[doom_audio_helper] SDL_OpenAudioDevice failed: %s\n", SDL_GetError());
        SDL_Quit();
        return 1;
    }
    SDL_PauseAudioDevice(dev, 0);

    // Quick standalone self-test mode
    if (!testSfx.empty() || !testMus.empty()) {
        if (!testSfx.empty()) {
            fprintf(stderr, "[doom_audio_helper] Self-test SFX: %s\n", testSfx.c_str());
            engine.playSfx(testSfx, 127, 128);
        }
        if (!testMus.empty()) {
            fprintf(stderr, "[doom_audio_helper] Self-test Music: %s\n", testMus.c_str());
            engine.setMusic(testMus, false);
        }
        SDL_Delay(1500);
        SDL_CloseAudioDevice(dev);
        SDL_Quit();
        return 0;
    }

    fs::path watchDir = busFile.parent_path();
    std::error_code ec;
    if (!watchDir.empty()) fs::create_directories(watchDir, ec);

#if defined(__linux__)
    int inotifyFd = inotify_init1(IN_NONBLOCK);
    if (inotifyFd >= 0) {
        inotify_add_watch(inotifyFd, watchDir.c_str(), IN_MOVED_TO | IN_CLOSE_WRITE | IN_MODIFY | IN_CREATE);
    }
#endif

    fprintf(stderr, "[doom_audio_helper] Watching %s (Ctrl+C to quit)\n", busFile.string().c_str());

    fs::file_time_type lastMtime{};
    uintmax_t lastSize = 0;

    while (g_running) {
#if defined(__linux__)
        if (inotifyFd >= 0) {
            fd_set rfds;
            FD_ZERO(&rfds);
            FD_SET(inotifyFd, &rfds);
            timeval tv{0, 10000}; // 10 ms poll fallback
            if (select(inotifyFd + 1, &rfds, nullptr, nullptr, &tv) > 0) {
                char buf[4096];
                while (read(inotifyFd, buf, sizeof(buf)) > 0) {}
                processBusFile(engine, busFile);
            }
        } else {
            SDL_Delay(5);
        }
#else
        SDL_Delay(5);
#endif

        // Stat check (primary watcher on Windows; fallback on Linux/Wine)
        std::error_code sec;
        if (fs::is_regular_file(busFile, sec)) {
            auto mt = fs::last_write_time(busFile, sec);
            auto sz = fs::file_size(busFile, sec);
            if (!sec && (mt != lastMtime || sz != lastSize)) {
                lastMtime = mt;
                lastSize = sz;
                processBusFile(engine, busFile);
            }
        }
    }

#if defined(__linux__)
    if (inotifyFd >= 0) close(inotifyFd);
#endif
    SDL_CloseAudioDevice(dev);
    SDL_Quit();
    fprintf(stderr, "[doom_audio_helper] Stopped cleanly.\n");
    return 0;
}
