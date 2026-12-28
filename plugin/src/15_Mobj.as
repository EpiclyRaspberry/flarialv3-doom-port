// ============================================================================
// 15_Mobj.as — Mobj class, spawning, movement, collision, hitscan & radius dmg
// ============================================================================

const int GRAVITY = FRACUNIT;
const int MAXMOVE = 30 * FRACUNIT;
const int STOPSPEED = 0x1000;
const int FRICTION = 0xe800;
const int ONFLOORZ = MININT;
const int ONCEILINGZ = MAXINT;
const int MELEERANGE = 64 * FRACUNIT;
const int MISSILERANGE = 32 * 64 * FRACUNIT;
const int USERANGE = 64 * FRACUNIT;
const int FLOATSPEED = 4 * FRACUNIT;

class Mobj : Thinker {
    int x = 0;
    int y = 0;
    int z = 0;
    Mobj@ snext;
    Mobj@ sprev;
    uint angle = 0;
    int sprite = 0;
    int frame = 0;
    Mobj@ bnext;
    Mobj@ bprev;
    SubSector@ subsector;
    int floorz = 0;
    int ceilingz = 0;
    int radius = 0;
    int height = 0;
    int momx = 0;
    int momy = 0;
    int momz = 0;
    int validcount = 0;
    int type = 0;
    int tics = 0;
    int stateNum = S_NULL;
    uint flags = 0;
    int health = 0;
    int movedir = 0;
    int movecount = 0;
    Mobj@ target;
    int reactiontime = 0;
    int threshold = 0;
    Player@ player;
    int lastlook = 0;
    MapThing spawnpoint;
    Mobj@ tracer;

    void tick() override {
        P_MobjThinker(this);
    }
}

bool P_SetMobjState(Mobj@ mobj, int state) {
    do {
        if (state == S_NULL) {
            mobj.stateNum = S_NULL;
            P_RemoveMobj(mobj);
            return false;
        }
        StateDef@ st = g_states[state];
        mobj.stateNum = state;
        mobj.tics = st.tics;
        mobj.sprite = st.sprite;
        mobj.frame = st.frame;

        if (st.action != ACT_NONE) {
            DispatchMobjAction(st.action, mobj);
        }
        state = st.nextstate;
    } while (mobj.tics == 0 && !mobj.removed);
    return true;
}

Mobj@ P_SpawnMobj(int x, int y, int z, int type) {
    Mobj@ mobj = Mobj();
    MobjInfo@ info = g_mobjinfo[type];

    mobj.type = type;
    mobj.x = x;
    mobj.y = y;
    mobj.radius = info.radius;
    mobj.height = info.height;
    mobj.flags = info.flags;
    mobj.health = info.spawnhealth;
    if (g_gameskill != SK_NIGHTMARE) mobj.reactiontime = info.reactiontime;
    mobj.lastlook = P_Random() % 4;

    StateDef@ st = g_states[info.spawnstate];
    mobj.stateNum = info.spawnstate;
    mobj.tics = st.tics;
    mobj.sprite = st.sprite;
    mobj.frame = st.frame;

    P_SetThingPosition(mobj);
    if (mobj.subsector !is null && mobj.subsector.sector !is null) {
        mobj.floorz = mobj.subsector.sector.floorheight;
        mobj.ceilingz = mobj.subsector.sector.ceilingheight;
    }

    if (z == ONFLOORZ) mobj.z = mobj.floorz;
    else if (z == ONCEILINGZ) mobj.z = mobj.ceilingz - mobj.height;
    else mobj.z = z;

    P_AddThinker(mobj);
    return mobj;
}

void P_RemoveMobj(Mobj@ mobj) {
    if (mobj.removed) return;
    P_UnsetThingPosition(mobj);
    P_RemoveThinker(mobj);
}

void P_SpawnPlayer(const MapThing &in mthing) {
    if (g_player.playerstate == PST_REBORN) {
        G_PlayerReborn();
    }
    int x = int(mthing.x) << FRACBITS;
    int y = int(mthing.y) << FRACBITS;
    Mobj@ mobj = P_SpawnMobj(x, y, ONFLOORZ, MT_PLAYER);
    mobj.angle = ANG45 * uint(mthing.angle / 45);
    @mobj.player = g_player;
    mobj.health = g_player.health;

    @g_player.mo = mobj;
    g_player.playerstate = PST_LIVE;
    g_player.refire = 0;
    g_player.message = "";
    g_player.damagecount = 0;
    g_player.bonuscount = 0;
    g_player.extralight = 0;
    g_player.fixedcolormap = 0;
    g_player.viewheight = VIEWHEIGHT;
    g_player.viewz = mobj.z + VIEWHEIGHT;

    P_SetupPsprites(g_player);
}

void P_SpawnMapThing(const MapThing &in mthing) {
    // Player 1 start
    if (mthing.type == 1) {
        P_SpawnPlayer(mthing);
        return;
    }
    // Ignore coop/DM starts and multiplayer-only things
    if (mthing.type <= 4 || mthing.type == 11) return;
    if ((mthing.options & MTF_MULTIONLY) != 0) return;

    int bit;
    if (g_gameskill == SK_BABY || g_gameskill == SK_EASY) bit = MTF_EASY;
    else if (g_gameskill == SK_MEDIUM) bit = MTF_NORMAL;
    else bit = MTF_HARD;
    if ((mthing.options & bit) == 0) return;

    int typeIdx = -1;
    for (uint i = 0; i < g_mobjinfo.length(); ++i) {
        if (mthing.type == g_mobjinfo[i].doomednum) {
            typeIdx = int(i);
            break;
        }
    }
    if (typeIdx < 0) return;
    if (g_nomonsters && (typeIdx == MT_SKULL || (g_mobjinfo[typeIdx].flags & MF_COUNTKILL) != 0)) return;

    int x = int(mthing.x) << FRACBITS;
    int y = int(mthing.y) << FRACBITS;
    int z = ((g_mobjinfo[typeIdx].flags & MF_SPAWNCEILING) != 0) ? ONCEILINGZ : ONFLOORZ;

    Mobj@ mobj = P_SpawnMobj(x, y, z, typeIdx);
    mobj.spawnpoint = mthing;
    if (mobj.tics > 0) mobj.tics = 1 + (P_Random() % mobj.tics);
    if ((mobj.flags & MF_COUNTKILL) != 0) g_totalkills++;
    if ((mobj.flags & MF_COUNTITEM) != 0) g_totalitems++;
    mobj.angle = ANG45 * uint(mthing.angle / 45);
    if ((mthing.options & MTF_AMBUSH) != 0) mobj.flags |= MF_AMBUSH;
}

void P_SpawnPuff(int x, int y, int z) {
    z += (P_SubRandom() << 10);
    Mobj@ th = P_SpawnMobj(x, y, z, MT_PUFF);
    th.momz = FRACUNIT;
    th.tics -= P_Random() & 3;
    if (th.tics < 1) th.tics = 1;
    if (g_attackrange == MELEERANGE) P_SetMobjState(th, S_PUFF3);
}

void P_SpawnBlood(int x, int y, int z, int damage) {
    z += (P_SubRandom() << 10);
    Mobj@ th = P_SpawnMobj(x, y, z, MT_BLOOD);
    th.momz = FRACUNIT * 2;
    th.tics -= P_Random() & 3;
    if (th.tics < 1) th.tics = 1;
    if (damage <= 12 && damage >= 9) P_SetMobjState(th, S_BLOOD2);
    else if (damage < 9) P_SetMobjState(th, S_BLOOD3);
}

void P_CheckMissileSpawn(Mobj@ th) {
    th.tics -= P_Random() & 3;
    if (th.tics < 1) th.tics = 1;
    th.x += (th.momx >>> 1);
    th.y += (th.momy >>> 1);
    th.z += (th.momz >>> 1);
    if (!P_TryMove(th, th.x, th.y)) P_ExplodeMissile(th);
}

Mobj@ P_SpawnMissile(Mobj@ source, Mobj@ dest, int type) {
    Mobj@ th = P_SpawnMobj(source.x, source.y, source.z + 4 * 8 * FRACUNIT, type);
    @th.target = source;
    uint an = R_PointToAngle2(source.x, source.y, dest.x, dest.y);
    if ((dest.flags & MF_SHADOW) != 0) an += uint(P_SubRandom() << 20);
    th.angle = an;
    int fine = int(an >> ANGLETOFINESHIFT) & FINEMASK;
    int spd = g_mobjinfo[type].speed;
    th.momx = FixedMul(spd, finecosine(fine));
    th.momy = FixedMul(spd, finesine[fine]);
    int dist = P_AproxDistance(dest.x - source.x, dest.y - source.y);
    dist = dist / (spd > 0 ? spd : FRACUNIT);
    if (dist < 1) dist = 1;
    th.momz = (dest.z - source.z) / dist;
    P_CheckMissileSpawn(th);
    return th;
}

void P_SpawnPlayerMissile(Mobj@ source, int type) {
    uint an = source.angle;
    int slope = P_AimLineAttack(source, an, 16 * 64 * FRACUNIT);
    if (g_linetarget is null) {
        an += uint(1) << 26;
        slope = P_AimLineAttack(source, an, 16 * 64 * FRACUNIT);
        if (g_linetarget is null) {
            an -= uint(2) << 26;
            slope = P_AimLineAttack(source, an, 16 * 64 * FRACUNIT);
        }
        if (g_linetarget is null) {
            an = source.angle;
            slope = 0;
        }
    }
    Mobj@ th = P_SpawnMobj(source.x, source.y, source.z + 4 * 8 * FRACUNIT, type);
    @th.target = source;
    th.angle = an;
    int spd = g_mobjinfo[type].speed;
    int fine = int(an >> ANGLETOFINESHIFT) & FINEMASK;
    th.momx = FixedMul(spd, finecosine(fine));
    th.momy = FixedMul(spd, finesine[fine]);
    th.momz = FixedMul(spd, slope);
    P_CheckMissileSpawn(th);
}

void P_ExplodeMissile(Mobj@ mo) {
    mo.momx = 0; mo.momy = 0; mo.momz = 0;
    P_SetMobjState(mo, g_mobjinfo[mo.type].deathstate);
    mo.tics -= P_Random() & 3;
    if (mo.tics < 1) mo.tics = 1;
    mo.flags &= ~MF_MISSILE;
}

// ============================================================================
// Collision & Movement (P_Map)
// ============================================================================
Mobj@ g_tmthing;
uint g_tmflags = 0;
int g_tmx = 0;
int g_tmy = 0;
array<int> g_tmbbox(4);
int g_tmfloorz = 0;
int g_tmceilingz = 0;
int g_tmdropoffz = 0;
bool g_floatok = false;
LineDef@ g_ceilingline;
array<LineDef@> g_spechit;

bool PIT_CheckThing(Mobj@ thing) {
    if ((thing.flags & (MF_SOLID | MF_SPECIAL | MF_SHOOTABLE)) == 0) return true;
    int blockdist = thing.radius + g_tmthing.radius;
    if (absInt(thing.x - g_tmx) >= blockdist || absInt(thing.y - g_tmy) >= blockdist) return true;
    if (thing is g_tmthing) return true;

    // Skull slam
    if ((g_tmthing.flags & MF_SKULLFLY) != 0) {
        int damage = ((P_Random() % 8) + 1) * g_mobjinfo[g_tmthing.type].damage;
        P_DamageMobj(thing, g_tmthing, g_tmthing, damage);
        g_tmthing.flags &= ~MF_SKULLFLY;
        g_tmthing.momx = 0; g_tmthing.momy = 0; g_tmthing.momz = 0;
        P_SetMobjState(g_tmthing, g_mobjinfo[g_tmthing.type].spawnstate);
        return false;
    }

    // Missiles
    if ((g_tmthing.flags & MF_MISSILE) != 0) {
        if (g_tmthing.z > thing.z + thing.height) return true;
        if (g_tmthing.z + g_tmthing.height < thing.z) return true;
        if (g_tmthing.target !is null && (g_tmthing.target.type == thing.type ||
            (g_tmthing.target.type == MT_KNIGHT && thing.type == MT_BRUISER) ||
            (g_tmthing.target.type == MT_BRUISER && thing.type == MT_KNIGHT))) {
            if (thing is g_tmthing.target) return true;
            if (thing.type != MT_PLAYER) return false;
        }
        if ((thing.flags & MF_SHOOTABLE) == 0) return (thing.flags & MF_SOLID) == 0;
        int damage = ((P_Random() % 8) + 1) * g_mobjinfo[g_tmthing.type].damage;
        P_DamageMobj(thing, g_tmthing, g_tmthing.target, damage);
        return false;
    }

    // Pickups
    if ((thing.flags & MF_SPECIAL) != 0) {
        bool solid = (thing.flags & MF_SOLID) != 0;
        if ((g_tmflags & MF_PICKUP) != 0) P_TouchSpecialThing(thing, g_tmthing);
        return !solid;
    }

    return (thing.flags & MF_SOLID) == 0;
}

bool PIT_CheckLine(LineDef@ ld) {
    if (g_tmbbox[BOXRIGHT] <= ld.bbox[BOXLEFT] || g_tmbbox[BOXLEFT] >= ld.bbox[BOXRIGHT] ||
        g_tmbbox[BOXTOP] <= ld.bbox[BOXBOTTOM] || g_tmbbox[BOXBOTTOM] >= ld.bbox[BOXTOP]) {
        return true;
    }
    if (P_BoxOnLineSide(g_tmbbox, ld) != -1) return true;

    if (ld.backsector is null) return false;
    if ((g_tmthing.flags & MF_MISSILE) == 0) {
        if ((ld.flags & ML_BLOCKING) != 0) return false;
        if (g_tmthing.player is null && (ld.flags & ML_BLOCKMONSTERS) != 0) return false;
    }

    P_LineOpening(ld);
    if (g_opentop < g_tmceilingz) {
        g_tmceilingz = g_opentop;
        @g_ceilingline = ld;
    }
    if (g_openbottom > g_tmfloorz) g_tmfloorz = g_openbottom;
    if (g_lowfloor < g_tmdropoffz) g_tmdropoffz = g_lowfloor;

    if (ld.special != 0) g_spechit.insertLast(ld);
    return true;
}

bool P_CheckPosition(Mobj@ thing, int x, int y) {
    @g_tmthing = thing;
    g_tmflags = thing.flags;
    g_tmx = x;
    g_tmy = y;
    g_tmbbox[BOXTOP] = y + thing.radius;
    g_tmbbox[BOXBOTTOM] = y - thing.radius;
    g_tmbbox[BOXRIGHT] = x + thing.radius;
    g_tmbbox[BOXLEFT] = x - thing.radius;

    SubSector@ newsubsec = R_PointInSubsector(x, y);
    @g_ceilingline = null;
    g_tmfloorz = newsubsec.sector.floorheight;
    g_tmdropoffz = g_tmfloorz;
    g_tmceilingz = newsubsec.sector.ceilingheight;

    g_validcount++;
    g_spechit.resize(0);

    if ((g_tmflags & MF_NOCLIP) != 0) return true;

    int xl = (g_tmbbox[BOXLEFT] - g_bmaporgx - MAXRADIUS) >>> MAPBLOCKSHIFT;
    int xh = (g_tmbbox[BOXRIGHT] - g_bmaporgx + MAXRADIUS) >>> MAPBLOCKSHIFT;
    int yl = (g_tmbbox[BOXBOTTOM] - g_bmaporgy - MAXRADIUS) >>> MAPBLOCKSHIFT;
    int yh = (g_tmbbox[BOXTOP] - g_bmaporgy + MAXRADIUS) >>> MAPBLOCKSHIFT;

    for (int bx = xl; bx <= xh; ++bx) {
        for (int by = yl; by <= yh; ++by) {
            if (!P_BlockThingsIterator(bx, by, @PIT_CheckThing)) return false;
        }
    }

    xl = (g_tmbbox[BOXLEFT] - g_bmaporgx) >>> MAPBLOCKSHIFT;
    xh = (g_tmbbox[BOXRIGHT] - g_bmaporgx) >>> MAPBLOCKSHIFT;
    yl = (g_tmbbox[BOXBOTTOM] - g_bmaporgy) >>> MAPBLOCKSHIFT;
    yh = (g_tmbbox[BOXTOP] - g_bmaporgy) >>> MAPBLOCKSHIFT;

    for (int bx = xl; bx <= xh; ++bx) {
        for (int by = yl; by <= yh; ++by) {
            if (!P_BlockLinesIterator(bx, by, @PIT_CheckLine)) return false;
        }
    }
    return true;
}

bool P_TryMove(Mobj@ thing, int x, int y) {
    g_floatok = false;
    if (!P_CheckPosition(thing, x, y)) return false;

    if ((thing.flags & MF_NOCLIP) == 0) {
        if (g_tmceilingz - g_tmfloorz < thing.height) return false;
        g_floatok = true;
        if ((thing.flags & MF_TELEPORT) == 0 && g_tmceilingz - thing.z < thing.height) return false;
        if ((thing.flags & MF_TELEPORT) == 0 && g_tmfloorz - thing.z > 24 * FRACUNIT) return false;
        if ((thing.flags & (MF_DROPOFF | MF_FLOAT)) == 0 && g_tmfloorz - g_tmdropoffz > 24 * FRACUNIT) return false;
    }

    P_UnsetThingPosition(thing);
    int oldx = thing.x;
    int oldy = thing.y;
    thing.floorz = g_tmfloorz;
    thing.ceilingz = g_tmceilingz;
    thing.x = x;
    thing.y = y;
    P_SetThingPosition(thing);

    if ((thing.flags & (MF_TELEPORT | MF_NOCLIP)) == 0) {
        for (int i = int(g_spechit.length()) - 1; i >= 0; --i) {
            LineDef@ ld = g_spechit[i];
            int side = P_PointOnLineSide(thing.x, thing.y, ld);
            int oldside = P_PointOnLineSide(oldx, oldy, ld);
            if (side != oldside && ld.special != 0) {
                P_CrossSpecialLine(ld, oldside, thing);
            }
        }
    }
    return true;
}

bool P_TeleportMove(Mobj@ thing, int x, int y) {
    @g_tmthing = thing;
    g_tmflags = thing.flags;
    g_tmx = x;
    g_tmy = y;
    g_tmbbox[BOXTOP] = y + thing.radius;
    g_tmbbox[BOXBOTTOM] = y - thing.radius;
    g_tmbbox[BOXRIGHT] = x + thing.radius;
    g_tmbbox[BOXLEFT] = x - thing.radius;

    SubSector@ newsubsec = R_PointInSubsector(x, y);
    @g_ceilingline = null;
    g_tmfloorz = newsubsec.sector.floorheight;
    g_tmdropoffz = g_tmfloorz;
    g_tmceilingz = newsubsec.sector.ceilingheight;

    P_UnsetThingPosition(thing);
    thing.floorz = g_tmfloorz;
    thing.ceilingz = g_tmceilingz;
    thing.x = x;
    thing.y = y;
    P_SetThingPosition(thing);
    return true;
}

void P_SlideMove(Mobj@ mo) {
    if (!P_TryMove(mo, mo.x + mo.momx, mo.y)) {
        P_TryMove(mo, mo.x, mo.y + mo.momy);
    }
}

void P_XYMovement(Mobj@ mo) {
    if (mo.momx == 0 && mo.momy == 0) {
        if ((mo.flags & MF_SKULLFLY) != 0) {
            mo.flags &= ~MF_SKULLFLY;
            mo.momz = 0;
            P_SetMobjState(mo, g_mobjinfo[mo.type].spawnstate);
        }
        return;
    }

    if (mo.momx > MAXMOVE) mo.momx = MAXMOVE;
    else if (mo.momx < -MAXMOVE) mo.momx = -MAXMOVE;
    if (mo.momy > MAXMOVE) mo.momy = MAXMOVE;
    else if (mo.momy < -MAXMOVE) mo.momy = -MAXMOVE;

    int xmove = mo.momx;
    int ymove = mo.momy;

    do {
        int ptryx, ptryy;
        if (xmove > MAXMOVE / 2 || ymove > MAXMOVE / 2) {
            ptryx = mo.x + xmove / 2;
            ptryy = mo.y + ymove / 2;
            xmove >>>= 1;
            ymove >>>= 1;
        } else {
            ptryx = mo.x + xmove;
            ptryy = mo.y + ymove;
            xmove = 0;
            ymove = 0;
        }

        if (!P_TryMove(mo, ptryx, ptryy)) {
            if (mo.player !is null) {
                P_SlideMove(mo);
            } else if ((mo.flags & MF_MISSILE) != 0) {
                if (g_ceilingline !is null && g_ceilingline.backsector !is null &&
                    g_ceilingline.backsector.ceilingpic == g_skyflatnum) {
                    P_RemoveMobj(mo);
                    return;
                }
                P_ExplodeMissile(mo);
            } else {
                mo.momx = 0;
                mo.momy = 0;
            }
        }
    } while ((xmove != 0 || ymove != 0) && !mo.removed);

    if (mo.removed) return;
    if ((mo.flags & (MF_MISSILE | MF_SKULLFLY)) != 0) return;
    if (mo.z > mo.floorz) return;

    if ((mo.flags & MF_CORPSE) != 0) {
        if (mo.momx > FRACUNIT / 4 || mo.momx < -FRACUNIT / 4 ||
            mo.momy > FRACUNIT / 4 || mo.momy < -FRACUNIT / 4) {
            if (mo.floorz != mo.subsector.sector.floorheight) return;
        }
    }

    if (mo.momx > -STOPSPEED && mo.momx < STOPSPEED &&
        mo.momy > -STOPSPEED && mo.momy < STOPSPEED &&
        (mo.player is null || (mo.player.cmd.forwardmove == 0 && mo.player.cmd.sidemove == 0))) {
        if (mo.player !is null && (mo.stateNum - S_PLAY_RUN1) >= 0 && (mo.stateNum - S_PLAY_RUN1) < 4) {
            P_SetMobjState(mo, S_PLAY);
        }
        mo.momx = 0;
        mo.momy = 0;
    } else {
        mo.momx = FixedMul(mo.momx, FRICTION);
        mo.momy = FixedMul(mo.momy, FRICTION);
    }
}

void P_ZMovement(Mobj@ mo) {
    if (mo.player !is null && mo.z < mo.floorz) {
        mo.player.viewheight -= mo.floorz - mo.z;
        mo.player.deltaviewheight = (VIEWHEIGHT - mo.player.viewheight) >>> 3;
    }

    mo.z += mo.momz;

    if ((mo.flags & MF_FLOAT) != 0 && mo.target !is null) {
        if ((mo.flags & MF_SKULLFLY) == 0 && (mo.flags & MF_INFLOAT) == 0) {
            int dist = P_AproxDistance(mo.x - mo.target.x, mo.y - mo.target.y);
            int delta = (mo.target.z + (mo.height >>> 1)) - mo.z;
            if (delta < 0 && dist < -(delta * 3)) mo.z -= FLOATSPEED;
            else if (delta > 0 && dist < (delta * 3)) mo.z += FLOATSPEED;
        }
    }

    if (mo.z <= mo.floorz) {
        if ((mo.flags & MF_SKULLFLY) != 0) mo.momz = -mo.momz;
        if (mo.momz < 0) {
            if (mo.player !is null && mo.momz < -GRAVITY * 8) {
                mo.player.deltaviewheight = mo.momz >>> 3;
            }
            mo.momz = 0;
        }
        mo.z = mo.floorz;
        if ((mo.flags & MF_MISSILE) != 0 && (mo.flags & MF_NOCLIP) == 0) {
            P_ExplodeMissile(mo);
            return;
        }
    } else if ((mo.flags & MF_NOGRAVITY) == 0) {
        if (mo.momz == 0) mo.momz = -GRAVITY * 2;
        else mo.momz -= GRAVITY;
    }

    if (mo.z + mo.height > mo.ceilingz) {
        if (mo.momz > 0) mo.momz = 0;
        mo.z = mo.ceilingz - mo.height;
        if ((mo.flags & MF_SKULLFLY) != 0) mo.momz = -mo.momz;
        if ((mo.flags & MF_MISSILE) != 0 && (mo.flags & MF_NOCLIP) == 0) {
            P_ExplodeMissile(mo);
            return;
        }
    }
}

void P_MobjThinker(Mobj@ mobj) {
    if (mobj.momx != 0 || mobj.momy != 0 || (mobj.flags & MF_SKULLFLY) != 0) {
        P_XYMovement(mobj);
        if (mobj.removed) return;
    }
    if (mobj.z != mobj.floorz || mobj.momz != 0) {
        P_ZMovement(mobj);
        if (mobj.removed) return;
    }
    if (mobj.tics != -1) {
        mobj.tics--;
        if (mobj.tics == 0) {
            P_SetMobjState(mobj, g_states[mobj.stateNum].nextstate);
        }
    }
}

// ============================================================================
// Hitscan (P_AimLineAttack / P_LineAttack), UseLines, RadiusAttack
// ============================================================================
Mobj@ g_linetarget;
Mobj@ g_shootthing;
int g_shootz = 0;
int g_la_damage = 0;
int g_attackrange = 0;
int g_aimslope = 0;

bool PTR_AimTraverse(const Intercept &in inter) {
    if (inter.isaline) {
        LineDef@ li = inter.line;
        if ((li.flags & ML_TWOSIDED) == 0) return false;
        P_LineOpening(li);
        if (g_openbottom >= g_opentop) return false;
        int dist = FixedMul(g_attackrange, inter.frac);
        if (li.frontsector.floorheight != li.backsector.floorheight) {
            int slope = FixedDiv(g_openbottom - g_shootz, dist);
            if (slope > g_bottomslope) g_bottomslope = slope;
        }
        if (li.frontsector.ceilingheight != li.backsector.ceilingheight) {
            int slope = FixedDiv(g_opentop - g_shootz, dist);
            if (slope < g_topslope) g_topslope = slope;
        }
        return g_topslope > g_bottomslope;
    }
    Mobj@ th = inter.thing;
    if (th is g_shootthing) return true;
    if ((th.flags & MF_SHOOTABLE) == 0) return true;
    int dist = FixedMul(g_attackrange, inter.frac);
    int thingtopslope = FixedDiv(th.z + th.height - g_shootz, dist);
    if (thingtopslope < g_bottomslope) return true;
    int thingbottomslope = FixedDiv(th.z - g_shootz, dist);
    if (thingbottomslope > g_topslope) return true;
    if (thingtopslope > g_topslope) thingtopslope = g_topslope;
    if (thingbottomslope < g_bottomslope) thingbottomslope = g_bottomslope;
    g_aimslope = (thingtopslope + thingbottomslope) / 2;
    @g_linetarget = th;
    return false;
}

bool PTR_ShootTraverse(const Intercept &in inter) {
    if (inter.isaline) {
        LineDef@ li = inter.line;
        if (li.special != 0) P_ShootSpecialLine(g_shootthing, li);
        bool hitWall = (li.flags & ML_TWOSIDED) == 0;
        if (!hitWall) {
            P_LineOpening(li);
            int dist = FixedMul(g_attackrange, inter.frac);
            if (li.frontsector.floorheight != li.backsector.floorheight) {
                if (FixedDiv(g_openbottom - g_shootz, dist) > g_aimslope) hitWall = true;
            }
            if (!hitWall && li.frontsector.ceilingheight != li.backsector.ceilingheight) {
                if (FixedDiv(g_opentop - g_shootz, dist) < g_aimslope) hitWall = true;
            }
        }
        if (!hitWall) return true;

        int frac = inter.frac - FixedDiv(4 * FRACUNIT, g_attackrange);
        int x = g_trace.x + FixedMul(g_trace.dx, frac);
        int y = g_trace.y + FixedMul(g_trace.dy, frac);
        int z = g_shootz + FixedMul(g_aimslope, FixedMul(frac, g_attackrange));
        if (li.frontsector.ceilingpic == g_skyflatnum) {
            if (z > li.frontsector.ceilingheight) return false;
            if (li.backsector !is null && li.backsector.ceilingpic == g_skyflatnum) return false;
        }
        P_SpawnPuff(x, y, z);
        return false;
    }

    Mobj@ th = inter.thing;
    if (th is g_shootthing) return true;
    if ((th.flags & MF_SHOOTABLE) == 0) return true;

    int dist = FixedMul(g_attackrange, inter.frac);
    int thingtopslope = FixedDiv(th.z + th.height - g_shootz, dist);
    if (thingtopslope < g_aimslope) return true;
    int thingbottomslope = FixedDiv(th.z - g_shootz, dist);
    if (thingbottomslope > g_aimslope) return true;

    int frac = inter.frac - FixedDiv(10 * FRACUNIT, g_attackrange);
    int x = g_trace.x + FixedMul(g_trace.dx, frac);
    int y = g_trace.y + FixedMul(g_trace.dy, frac);
    int z = g_shootz + FixedMul(g_aimslope, FixedMul(frac, g_attackrange));

    if ((th.flags & MF_NOBLOOD) != 0) P_SpawnPuff(x, y, z);
    else P_SpawnBlood(x, y, z, g_la_damage);

    if (g_la_damage > 0) P_DamageMobj(th, g_shootthing, g_shootthing, g_la_damage);
    return false;
}

int P_AimLineAttack(Mobj@ t1, uint angle, int distance) {
    int fine = int(angle >> ANGLETOFINESHIFT) & FINEMASK;
    @g_shootthing = t1;
    int x2 = t1.x + (distance >>> FRACBITS) * finecosine(fine);
    int y2 = t1.y + (distance >>> FRACBITS) * finesine[fine];
    g_shootz = t1.z + (t1.height >>> 1) + 8 * FRACUNIT;
    g_topslope = 100 * FRACUNIT / 160;
    g_bottomslope = -100 * FRACUNIT / 160;
    g_attackrange = distance;
    @g_linetarget = null;
    P_PathTraverse(t1.x, t1.y, x2, y2, PT_ADDLINES | PT_ADDTHINGS, @PTR_AimTraverse);
    return (g_linetarget !is null) ? g_aimslope : 0;
}

void P_LineAttack(Mobj@ t1, uint angle, int distance, int slope, int damage) {
    int fine = int(angle >> ANGLETOFINESHIFT) & FINEMASK;
    @g_shootthing = t1;
    g_la_damage = damage;
    int x2 = t1.x + (distance >>> FRACBITS) * finecosine(fine);
    int y2 = t1.y + (distance >>> FRACBITS) * finesine[fine];
    g_shootz = t1.z + (t1.height >>> 1) + 8 * FRACUNIT;
    g_attackrange = distance;
    g_aimslope = slope;
    P_PathTraverse(t1.x, t1.y, x2, y2, PT_ADDLINES | PT_ADDTHINGS, @PTR_ShootTraverse);
}

Mobj@ g_usething;
bool PTR_UseTraverse(const Intercept &in inter) {
    if (inter.line.special == 0) {
        P_LineOpening(inter.line);
        if (g_openrange <= 0) return false;
        return true;
    }
    int side = (P_PointOnLineSide(g_usething.x, g_usething.y, inter.line) == 1) ? 1 : 0;
    P_UseSpecialLine(g_usething, inter.line, side);
    return false;
}

void P_UseLines(Player@ player) {
    @g_usething = player.mo;
    int fine = int(player.mo.angle >> ANGLETOFINESHIFT) & FINEMASK;
    int x1 = player.mo.x;
    int y1 = player.mo.y;
    int x2 = x1 + (USERANGE >>> FRACBITS) * finecosine(fine);
    int y2 = y1 + (USERANGE >>> FRACBITS) * finesine[fine];
    P_PathTraverse(x1, y1, x2, y2, PT_ADDLINES, @PTR_UseTraverse);
}

Mobj@ g_bombspot;
Mobj@ g_bombsource;
int g_bombdamage = 0;

bool PIT_RadiusAttack(Mobj@ thing) {
    if ((thing.flags & MF_SHOOTABLE) == 0) return true;
    if (thing.type == MT_CYBORG || thing.type == MT_SPIDER) return true;
    int dx = absInt(thing.x - g_bombspot.x);
    int dy = absInt(thing.y - g_bombspot.y);
    int dist = ((dx > dy ? dx : dy) - thing.radius) >>> FRACBITS;
    if (dist < 0) dist = 0;
    if (dist >= g_bombdamage) return true;
    if (P_CheckSight(thing, g_bombspot)) {
        P_DamageMobj(thing, g_bombspot, g_bombsource, g_bombdamage - dist);
    }
    return true;
}

void P_RadiusAttack(Mobj@ spot, Mobj@ source, int damage) {
    int dist = (damage + MAXRADIUS) << FRACBITS;
    int yh = (spot.y + dist - g_bmaporgy) >>> MAPBLOCKSHIFT;
    int yl = (spot.y - dist - g_bmaporgy) >>> MAPBLOCKSHIFT;
    int xh = (spot.x + dist - g_bmaporgx) >>> MAPBLOCKSHIFT;
    int xl = (spot.x - dist - g_bmaporgx) >>> MAPBLOCKSHIFT;
    @g_bombspot = spot;
    @g_bombsource = source;
    g_bombdamage = damage;
    for (int y = yl; y <= yh; ++y) {
        for (int x = xl; x <= xh; ++x) {
            P_BlockThingsIterator(x, y, @PIT_RadiusAttack);
        }
    }
}

bool g_nofit = false;
bool g_crushchange = false;

bool P_ThingHeightClip(Mobj@ thing) {
    bool onfloor = (thing.z == thing.floorz);
    P_CheckPosition(thing, thing.x, thing.y);
    thing.floorz = g_tmfloorz;
    thing.ceilingz = g_tmceilingz;
    if (onfloor) {
        thing.z = thing.floorz;
    } else if (thing.z + thing.height > thing.ceilingz) {
        thing.z = thing.ceilingz - thing.height;
    }
    return (thing.ceilingz - thing.floorz >= thing.height);
}

bool PIT_ChangeSector(Mobj@ thing) {
    if (P_ThingHeightClip(thing)) return true;
    if (thing.health <= 0) {
        P_SetMobjState(thing, S_GIBS);
        thing.flags &= ~MF_SOLID;
        thing.height = 0;
        thing.radius = 0;
        return true;
    }
    if ((thing.flags & MF_DROPPED) != 0) {
        P_RemoveMobj(thing);
        return true;
    }
    if ((thing.flags & MF_SHOOTABLE) == 0) return true;
    g_nofit = true;
    if (g_crushchange && (g_leveltime & 3) == 0) {
        P_DamageMobj(thing, null, null, 10);
    }
    return true;
}

bool P_ChangeSector(Sector@ sector, bool crunch) {
    g_nofit = false;
    g_crushchange = crunch;
    for (int x = sector.blockbox[BOXLEFT]; x <= sector.blockbox[BOXRIGHT]; ++x) {
        for (int y = sector.blockbox[BOXBOTTOM]; y <= sector.blockbox[BOXTOP]; ++y) {
            P_BlockThingsIterator(x, y, @PIT_ChangeSector);
        }
    }
    return g_nofit;
}
