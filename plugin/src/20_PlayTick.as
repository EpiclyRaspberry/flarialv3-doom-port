// ============================================================================
// 20_PlayTick.as — Thinker base class, thinker list, P_Ticker
// ============================================================================

class Thinker {
    bool removed = false;
    void tick() {}
}

array<Thinker@> g_thinkers;

void P_InitThinkers() {
    g_thinkers.resize(0);
}

void P_AddThinker(Thinker@ th) {
    g_thinkers.insertLast(th);
}

void P_RemoveThinker(Thinker@ th) {
    if (th !is null) th.removed = true;
}

void P_RunThinkers() {
    uint i = 0;
    while (i < g_thinkers.length()) {
        Thinker@ th = g_thinkers[i];
        if (th is null || th.removed) {
            g_thinkers.removeAt(i);
            continue;
        }
        th.tick();
        if (th.removed) {
            g_thinkers.removeAt(i);
            continue;
        }
        ++i;
    }
}

void P_Ticker() {
    if (g_paused) return;
    if (g_menuactive && !g_demoplayback && g_player.viewz != 1) return;

    P_PlayerThink(g_player);
    P_RunThinkers();
    P_UpdateSpecials();
    g_leveltime++;
}
