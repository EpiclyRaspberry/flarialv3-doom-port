// ============================================================================
// 00_Logger.as — Persistent in-module debug logger via scriptStore("doom_log")
// Writes to: %APPDATA%/flarial/script-store/doom-v3/doom_log.json
// ============================================================================

const int DLOG_MAX_RECORDS = 400;

int g_dlogSeq = 0;
int g_dlogSession = 0;
double g_dlogLastFlush = 0.0;
double g_dlogLastHeartbeat = 0.0;
bool g_dlogEnabled = true;
array<string> g_dlogRecordIds;

string _dlogSafeStr(const string &in s) {
    string outStr = s;
    if (outStr.length() > 240) {
        outStr = outStr.substr(0, 240);
    }
    // Strip any NUL bytes (disallowed by scriptStore)
    for (uint i = 0; i < outStr.length(); ++i) {
        if (outStr[i] == 0) outStr[i] = 32;
    }
    return outStr;
}

void DLogInitSession() {
    StoreCollection@ store = scriptStore("doom_log");
    if (store is null || !store.available()) return;

    // Clear previous session records so doom_log.json stays clean & readable
    array<StoreRecord>@ oldRecs = store.recordsIn("log");
    for (uint i = 0; i < oldRecs.length(); ++i) {
        store.remove(oldRecs[i].id);
    }
    g_dlogRecordIds.resize(0);
    g_dlogSeq = 0;
    g_dlogSession++;
    g_dlogLastFlush = monotonicSeconds();
    g_dlogLastHeartbeat = g_dlogLastFlush;

    LocalDateTime dt = localDateTime();
    string stamp = formatInt(int(dt.year)) + "-" + formatInt(int(dt.month)) + "-" + formatInt(int(dt.day)) + " " +
                   formatInt(int(dt.hour)) + ":" + formatInt(int(dt.minute)) + ":" + formatInt(int(dt.second));
    DLogWrite("INFO", "init", "Session #" + formatInt(g_dlogSession) + " started at " + stamp +
              " renderer=" + rendererName(), true);
}

void DLogWrite(const string &in level, const string &in tag, const string &in msg, bool flushNow = false) {
    if (!g_dlogEnabled) return;
    StoreCollection@ store = scriptStore("doom_log");
    if (store is null || !store.available()) return;

    g_dlogSeq++;
    StoreRecord rec;
    rec.scope = "log";
    rec.setInt("seq", g_dlogSeq);
    rec.setFloat("t", float(monotonicSeconds()));
    rec.setInt("tic", g_gametic);
    rec.setString("lvl", _dlogSafeStr(level));
    rec.setString("tag", _dlogSafeStr(tag));
    rec.setString("msg", _dlogSafeStr(msg));

    string id = store.insert(rec);
    if (!id.isEmpty()) {
        g_dlogRecordIds.insertLast(id);
        while (int(g_dlogRecordIds.length()) > DLOG_MAX_RECORDS) {
            store.remove(g_dlogRecordIds[0]);
            g_dlogRecordIds.removeAt(0);
        }
    }

    double now = monotonicSeconds();
    if (flushNow || (now - g_dlogLastFlush) >= 1.5) {
        store.flush();
        g_dlogLastFlush = now;
    }
}

void DLogInfo(const string &in tag, const string &in msg, bool flushNow = false) {
    DLogWrite("INFO", tag, msg, flushNow);
}

void DLogWarn(const string &in tag, const string &in msg, bool flushNow = true) {
    DLogWrite("WARN", tag, msg, flushNow);
}

void DLogError(const string &in tag, const string &in msg) {
    DLogWrite("ERROR", tag, msg, true);
}

void DLogFlush() {
    StoreCollection@ store = scriptStore("doom_log");
    if (store !is null && store.available()) {
        store.flush();
        g_dlogLastFlush = monotonicSeconds();
    }
}

void DLogHeartbeat(const Vec2 &in vp, uint totalInds) {
    if (!g_dlogEnabled) return;
    double now = monotonicSeconds();
    if ((now - g_dlogLastHeartbeat) < 2.0) return;
    g_dlogLastHeartbeat = now;

    string stateStr = "gs=" + formatInt(int(g_gamestate)) +
        " ga=" + formatInt(int(g_gameaction)) +
        " ep=" + formatInt(g_gameepisode) + "M" + formatInt(g_gamemap) +
        " menu=" + (g_menuactive ? "1" : "0") +
        " demo=" + (g_demoplayback ? "1" : "0") +
        " wipe=" + (g_wiping ? "1" : "0") +
        " inds=" + formatUInt(totalInds) +
        " vp=" + formatInt(int(vp.x)) + "x" + formatInt(int(vp.y)) +
        " pal=" + formatInt(g_currentPalette) +
        " th=" + formatUInt(g_thinkers.length());
    DLogInfo("hb", stateStr, true);
}
