// ============================================================================
// 17_PlayEnemy.as — Monster AI, sound propagation (P_NoiseAlert), A_* actions
// ============================================================================

const int DI_EAST = 0;
const int DI_NORTHEAST = 1;
const int DI_NORTH = 2;
const int DI_NORTHWEST = 3;
const int DI_WEST = 4;
const int DI_SOUTHWEST = 5;
const int DI_SOUTH = 6;
const int DI_SOUTHEAST = 7;
const int DI_NODIR = 8;

const array<int> g_opposite = {
    DI_WEST, DI_SOUTHWEST, DI_SOUTH, DI_SOUTHEAST,
    DI_EAST, DI_NORTHEAST, DI_NORTH, DI_NORTHWEST, DI_NODIR
};
const array<int> g_diags = { DI_NORTHWEST, DI_NORTHEAST, DI_SOUTHWEST, DI_SOUTHEAST };
const array<int> g_xspeed = { FRACUNIT, 47000, 0, -47000, -FRACUNIT, -47000, 0, 47000 };
const array<int> g_yspeed = { 0, 47000, FRACUNIT, 47000, 0, -47000, -FRACUNIT, -47000 };

Mobj@ g_soundtarget;

void P_RecursiveSound(Sector@ sec, int soundblocks) {
    if (sec.validcount == g_validcount && sec.soundtraversed <= soundblocks + 1) return;
    sec.validcount = g_validcount;
    sec.soundtraversed = soundblocks + 1;
    @sec.soundtarget = g_soundtarget;

    for (uint i = 0; i < sec.lines.length(); ++i) {
        LineDef@ check = sec.lines[i];
        if ((check.flags & ML_TWOSIDED) == 0 || check.backsector is null) continue;
        P_LineOpening(check);
        if (g_openrange <= 0) continue;
        Sector@ other = (check.frontsector is sec) ? check.backsector : check.frontsector;
        if ((check.flags & ML_SOUNDBLOCK) != 0) {
            if (soundblocks == 0) P_RecursiveSound(other, 1);
        } else {
            P_RecursiveSound(other, soundblocks);
        }
    }
}

void P_NoiseAlert(Mobj@ target, Mobj@ emmiter) {
    if (emmiter is null || emmiter.subsector is null || emmiter.subsector.sector is null) return;
    @g_soundtarget = target;
    g_validcount++;
    P_RecursiveSound(emmiter.subsector.sector, 0);
}

bool P_CheckMeleeRange(Mobj@ actor) {
    if (actor.target is null) return false;
    Mobj@ pl = actor.target;
    int dist = P_AproxDistance(pl.x - actor.x, pl.y - actor.y);
    if (dist >= MELEERANGE - 20 * FRACUNIT + pl.radius) return false;
    return P_CheckSight(actor, pl);
}

bool P_CheckMissileRange(Mobj@ actor) {
    if (actor.target is null) return false;
    if (!P_CheckSight(actor, actor.target)) return false;
    if ((actor.flags & MF_JUSTHIT) != 0) {
        actor.flags &= ~MF_JUSTHIT;
        return true;
    }
    if (actor.reactiontime > 0) return false;

    int dist = P_AproxDistance(actor.x - actor.target.x, actor.y - actor.target.y) - 64 * FRACUNIT;
    if (g_mobjinfo[actor.type].meleestate == S_NULL) dist -= 128 * FRACUNIT;
    dist >>>= FRACBITS;
    if (actor.type == MT_VILE && dist > 14 * 64) return false;
    if (actor.type == MT_UNDEAD) {
        if (dist < 196) return false;
        dist >>>= 1;
    }
    if (actor.type == MT_CYBORG || actor.type == MT_SPIDER || actor.type == MT_SKULL) dist >>>= 1;
    if (dist > 200) dist = 200;
    if (actor.type == MT_CYBORG && dist > 160) dist = 160;
    return P_Random() >= dist;
}

bool P_Move(Mobj@ actor) {
    if (actor.movedir == DI_NODIR) return false;
    int speed = g_mobjinfo[actor.type].speed;
    if (g_fastparm && actor.type == MT_SERGEANT) speed *= 2;
    int tryx = actor.x + speed * g_xspeed[actor.movedir];
    int tryy = actor.y + speed * g_yspeed[actor.movedir];

    if (!P_TryMove(actor, tryx, tryy)) {
        if ((actor.flags & MF_FLOAT) != 0 && g_floatok) {
            if (actor.z < g_tmfloorz) actor.z += FLOATSPEED;
            else actor.z -= FLOATSPEED;
            actor.flags |= MF_INFLOAT;
            return true;
        }
        if (g_spechit.length() == 0) return false;
        actor.movedir = DI_NODIR;
        bool good = false;
        for (int i = int(g_spechit.length()) - 1; i >= 0; --i) {
            if (P_UseSpecialLine(actor, g_spechit[i], 0)) good = true;
        }
        return good;
    } else {
        actor.flags &= ~MF_INFLOAT;
    }
    if ((actor.flags & MF_FLOAT) == 0) actor.z = actor.floorz;
    return true;
}

bool P_TryWalk(Mobj@ actor) {
    if (!P_Move(actor)) return false;
    actor.movecount = P_Random() & 15;
    return true;
}

void P_NewChaseDir(Mobj@ actor) {
    if (actor.target is null) return;
    int olddir = actor.movedir;
    int turnaround = g_opposite[olddir];
    int deltax = actor.target.x - actor.x;
    int deltay = actor.target.y - actor.y;

    int d1 = DI_NODIR;
    int d2 = DI_NODIR;
    if (deltax > 10 * FRACUNIT) d1 = DI_EAST;
    else if (deltax < -10 * FRACUNIT) d1 = DI_WEST;
    if (deltay < -10 * FRACUNIT) d2 = DI_SOUTH;
    else if (deltay > 10 * FRACUNIT) d2 = DI_NORTH;

    if (d1 != DI_NODIR && d2 != DI_NODIR) {
        int diagIdx = ((deltay < 0 ? 2 : 0) + (deltax > 0 ? 1 : 0));
        actor.movedir = g_diags[diagIdx];
        if (actor.movedir != turnaround && P_TryWalk(actor)) return;
    }

    if (P_Random() > 200 || absInt(deltay) > absInt(deltax)) {
        int t = d1; d1 = d2; d2 = t;
    }
    if (d1 == turnaround) d1 = DI_NODIR;
    if (d2 == turnaround) d2 = DI_NODIR;

    if (d1 != DI_NODIR) { actor.movedir = d1; if (P_TryWalk(actor)) return; }
    if (d2 != DI_NODIR) { actor.movedir = d2; if (P_TryWalk(actor)) return; }
    if (olddir != DI_NODIR) { actor.movedir = olddir; if (P_TryWalk(actor)) return; }

    if ((P_Random() & 1) != 0) {
        for (int tdir = DI_EAST; tdir <= DI_SOUTHEAST; ++tdir) {
            if (tdir != turnaround) { actor.movedir = tdir; if (P_TryWalk(actor)) return; }
        }
    } else {
        for (int tdir = DI_SOUTHEAST; tdir >= DI_EAST; --tdir) {
            if (tdir != turnaround) { actor.movedir = tdir; if (P_TryWalk(actor)) return; }
        }
    }

    if (turnaround != DI_NODIR) {
        actor.movedir = turnaround;
        if (P_TryWalk(actor)) return;
    }
    actor.movedir = DI_NODIR;
}

bool P_LookForPlayers(Mobj@ actor, bool allaround) {
    if (g_player.health <= 0 || g_player.mo is null) return false;
    if (!P_CheckSight(actor, g_player.mo)) return false;

    if (!allaround) {
        uint an = R_PointToAngle2(actor.x, actor.y, g_player.mo.x, g_player.mo.y) - actor.angle;
        if (an > ANG90 && an < ANG270) {
            int dist = P_AproxDistance(g_player.mo.x - actor.x, g_player.mo.y - actor.y);
            if (dist > MELEERANGE) return false;
        }
    }
    @actor.target = g_player.mo;
    return true;
}

void A_FaceTarget(Mobj@ actor) {
    if (actor.target is null) return;
    actor.flags &= ~MF_AMBUSH;
    actor.angle = R_PointToAngle2(actor.x, actor.y, actor.target.x, actor.target.y);
    if ((actor.target.flags & MF_SHADOW) != 0) {
        actor.angle += uint(P_SubRandom() << 21);
    }
}

void A_Look(Mobj@ actor) {
    actor.threshold = 0;
    Mobj@ targ = (actor.subsector !is null && actor.subsector.sector !is null) ? actor.subsector.sector.soundtarget : null;
    bool seeyou = false;

    if (targ !is null && (targ.flags & MF_SHOOTABLE) != 0) {
        @actor.target = targ;
        if ((actor.flags & MF_AMBUSH) != 0) {
            if (P_CheckSight(actor, actor.target)) seeyou = true;
        } else {
            seeyou = true;
        }
    }

    if (!seeyou) {
        if (!P_LookForPlayers(actor, false)) return;
    }

    if (actor.type == MT_POSSESSED || actor.type == MT_SHOTGUY || actor.type == MT_CHAINGUY) S_StartSound(actor, "DSPOSIT1");
    else if (actor.type == MT_TROOP) S_StartSound(actor, "DSBGSIT1");
    else if (actor.type == MT_SERGEANT || actor.type == MT_SHADOWS) S_StartSound(actor, "DSSGTSIT");
    else if (actor.type == MT_HEAD) S_StartSound(actor, "DSCACSIT");
    else if (actor.type == MT_BRUISER || actor.type == MT_KNIGHT) S_StartSound(actor, "DSBRSSIT");
    else if (actor.type == MT_CYBORG) S_StartSound(actor, "DSCYBSIT");
    else if (actor.type == MT_SPIDER) S_StartSound(actor, "DSSPISIT");

    P_SetMobjState(actor, g_mobjinfo[actor.type].seestate);
}

void A_Chase(Mobj@ actor) {
    if (actor.reactiontime > 0) actor.reactiontime--;
    if (actor.threshold > 0) {
        if (actor.target is null || actor.target.health <= 0) actor.threshold = 0;
        else actor.threshold--;
    }

    if (actor.movedir < 8) {
        actor.angle &= (uint(7) << 29);
        int delta = int(actor.angle - (uint(actor.movedir) << 29));
        if (delta > 0) actor.angle -= ANG45;
        else if (delta < 0) actor.angle += ANG45;
    }

    if (actor.target is null || (actor.target.flags & MF_SHOOTABLE) == 0) {
        if (P_LookForPlayers(actor, true)) return;
        P_SetMobjState(actor, g_mobjinfo[actor.type].spawnstate);
        return;
    }

    if ((actor.flags & MF_JUSTATTACKED) != 0) {
        actor.flags &= ~MF_JUSTATTACKED;
        if (g_gameskill != SK_NIGHTMARE && !g_fastparm) P_NewChaseDir(actor);
        return;
    }

    if (g_mobjinfo[actor.type].meleestate != S_NULL && P_CheckMeleeRange(actor)) {
        P_SetMobjState(actor, g_mobjinfo[actor.type].meleestate);
        return;
    }

    if (g_mobjinfo[actor.type].missilestate != S_NULL) {
        if (g_gameskill >= SK_NIGHTMARE || g_fastparm || actor.movecount <= 0) {
            if (P_CheckMissileRange(actor)) {
                P_SetMobjState(actor, g_mobjinfo[actor.type].missilestate);
                actor.flags |= MF_JUSTATTACKED;
                return;
            }
        }
    }

    actor.movecount--;
    if (actor.movecount < 0 || !P_Move(actor)) {
        P_NewChaseDir(actor);
    }
}

void A_BossDeath(Mobj@ mo) {
    if (g_gamemode == GM_COMMERCIAL) {
        if (g_gamemap != 7) return;
        if (mo.type != MT_FATSO && mo.type != MT_BABY) return;
    } else {
        if (g_gameepisode == 1 && (g_gamemap != 8 || mo.type != MT_BRUISER)) return;
        if (g_gameepisode == 2 && (g_gamemap != 8 || mo.type != MT_CYBORG)) return;
        if (g_gameepisode == 3 && (g_gamemap != 8 || mo.type != MT_SPIDER)) return;
        if (g_gameepisode == 4) {
            if (g_gamemap == 6 && mo.type != MT_CYBORG) return;
            else if (g_gamemap == 8 && mo.type != MT_SPIDER) return;
            else if (g_gamemap != 6 && g_gamemap != 8) return;
        }
    }

    if (g_player.health <= 0) return;

    // Check if any other living boss of the same type remains
    for (uint i = 0; i < g_thinkers.length(); ++i) {
        Mobj@ mo2 = cast<Mobj>(g_thinkers[i]);
        if (mo2 !is null && mo2 !is mo && mo2.type == mo.type && mo2.health > 0) return;
    }

    LineDef junk;
    if (g_gamemode == GM_COMMERCIAL && g_gamemap == 7) {
        if (mo.type == MT_FATSO) { junk.tag = 666; EV_DoFloor(junk, FL_LOWERTOLOWEST); return; }
        if (mo.type == MT_BABY) { junk.tag = 667; EV_DoFloor(junk, FL_RAISETOTEXTURE); return; }
    } else {
        if (g_gameepisode == 1) { junk.tag = 666; EV_DoFloor(junk, FL_LOWERTOLOWEST); return; }
        if (g_gameepisode == 4 && g_gamemap == 6) { junk.tag = 666; EV_DoDoor(junk, DOOR_BLAZEOPEN); return; }
        if (g_gameepisode == 4 && g_gamemap == 8) { junk.tag = 666; EV_DoFloor(junk, FL_LOWERTOLOWEST); return; }
        G_ExitLevel();
    }
}

void DispatchMobjAction(int actionId, Mobj@ actor) {
    switch (actionId) {
        case ACT_A_Look: A_Look(actor); break;
        case ACT_A_Chase: A_Chase(actor); break;
        case ACT_A_FaceTarget: A_FaceTarget(actor); break;
        case ACT_A_PosAttack: {
            if (actor.target is null) return;
            S_StartSound(actor, "DSPISTOL");
            A_FaceTarget(actor);
            uint angle = actor.angle + uint(P_SubRandom() << 20);
            int slope = P_AimLineAttack(actor, actor.angle, MISSILERANGE);
            int damage = ((P_Random() % 5) + 1) * 3;
            P_LineAttack(actor, angle, MISSILERANGE, slope, damage);
            break;
        }
        case ACT_A_SPosAttack: {
            if (actor.target is null) return;
            S_StartSound(actor, "DSSHOTGN");
            A_FaceTarget(actor);
            int slope = P_AimLineAttack(actor, actor.angle, MISSILERANGE);
            for (int i = 0; i < 3; ++i) {
                uint angle = actor.angle + uint(P_SubRandom() << 20);
                int damage = ((P_Random() % 5) + 1) * 3;
                P_LineAttack(actor, angle, MISSILERANGE, slope, damage);
            }
            break;
        }
        case ACT_A_CPosAttack: {
            if (actor.target is null) return;
            A_FaceTarget(actor);
            int slope = P_AimLineAttack(actor, actor.angle, MISSILERANGE);
            uint angle = actor.angle + uint(P_SubRandom() << 20);
            int damage = ((P_Random() % 5) + 1) * 3;
            P_LineAttack(actor, angle, MISSILERANGE, slope, damage);
            break;
        }
        case ACT_A_CPosRefire:
        case ACT_A_SpidRefire: {
            A_FaceTarget(actor);
            if (P_Random() < (actionId == ACT_A_CPosRefire ? 40 : 10)) return;
            if (actor.target is null || actor.target.health <= 0 || !P_CheckSight(actor, actor.target)) {
                P_SetMobjState(actor, g_mobjinfo[actor.type].seestate);
            }
            break;
        }
        case ACT_A_TroopAttack: {
            if (actor.target is null) return;
            A_FaceTarget(actor);
            if (P_CheckMeleeRange(actor)) {
                S_StartSound(actor, "DSCLAW");
                int damage = (P_Random() % 8 + 1) * 3;
                P_DamageMobj(actor.target, actor, actor, damage);
                return;
            }
            S_StartSound(actor, "DSFIRSHT");
            P_SpawnMissile(actor, actor.target, MT_TROOPSHOT);
            break;
        }
        case ACT_A_SargAttack: {
            if (actor.target is null) return;
            A_FaceTarget(actor);
            if (P_CheckMeleeRange(actor)) {
                S_StartSound(actor, "DSSGTATK");
                int damage = ((P_Random() % 10) + 1) * 4;
                P_DamageMobj(actor.target, actor, actor, damage);
            }
            break;
        }
        case ACT_A_HeadAttack: {
            if (actor.target is null) return;
            A_FaceTarget(actor);
            if (P_CheckMeleeRange(actor)) {
                int damage = (P_Random() % 6 + 1) * 10;
                P_DamageMobj(actor.target, actor, actor, damage);
                return;
            }
            P_SpawnMissile(actor, actor.target, MT_HEADSHOT);
            break;
        }
        case ACT_A_BruisAttack: {
            if (actor.target is null) return;
            if (P_CheckMeleeRange(actor)) {
                int damage = (P_Random() % 8 + 1) * 10;
                P_DamageMobj(actor.target, actor, actor, damage);
                return;
            }
            P_SpawnMissile(actor, actor.target, MT_BRUISERSHOT);
            break;
        }
        case ACT_A_SkullAttack: {
            if (actor.target is null) return;
            Mobj@ dest = actor.target;
            actor.flags |= MF_SKULLFLY;
            A_FaceTarget(actor);
            int fine = int(actor.angle >> ANGLETOFINESHIFT) & FINEMASK;
            int skullspeed = 20 * FRACUNIT;
            actor.momx = FixedMul(skullspeed, finecosine(fine));
            actor.momy = FixedMul(skullspeed, finesine[fine]);
            int dist = P_AproxDistance(dest.x - actor.x, dest.y - actor.y) / skullspeed;
            if (dist < 1) dist = 1;
            actor.momz = (dest.z + (dest.height >>> 1) - actor.z) / dist;
            break;
        }
        case ACT_A_CyberAttack:
            if (actor.target is null) return;
            A_FaceTarget(actor);
            P_SpawnMissile(actor, actor.target, MT_ROCKET);
            break;
        case ACT_A_BspiAttack:
            if (actor.target is null) return;
            A_FaceTarget(actor);
            P_SpawnMissile(actor, actor.target, MT_ARACHPLAZ);
            break;
        case ACT_A_FatAttack1:
        case ACT_A_FatAttack2:
        case ACT_A_FatAttack3:
            if (actor.target is null) return;
            A_FaceTarget(actor);
            P_SpawnMissile(actor, actor.target, MT_FATSHOT);
            P_SpawnMissile(actor, actor.target, MT_FATSHOT);
            break;
        case ACT_A_SkelFist:
            if (actor.target is null) return;
            A_FaceTarget(actor);
            if (P_CheckMeleeRange(actor)) P_DamageMobj(actor.target, actor, actor, ((P_Random() % 10) + 1) * 6);
            break;
        case ACT_A_SkelMissile:
            if (actor.target is null) return;
            A_FaceTarget(actor);
            actor.z += 16 * FRACUNIT;
            { Mobj@ mo = P_SpawnMissile(actor, actor.target, MT_TRACER); @mo.tracer = actor.target; }
            actor.z -= 16 * FRACUNIT;
            break;
        case ACT_A_PainAttack:
            if (actor.target is null) return;
            A_FaceTarget(actor);
            P_SpawnMobj(actor.x, actor.y, actor.z + 8 * FRACUNIT, MT_SKULL);
            break;
        case ACT_A_Explode:
            S_StartSound(actor, "DSBAREXP");
            P_RadiusAttack(actor, actor.target, 128);
            break;
        case ACT_A_BFGSpray: {
            if (actor.target is null) return;
            for (int i = 0; i < 40; ++i) {
                uint an = actor.angle - ANG90 / 2 + (ANG90 / 40) * uint(i);
                P_AimLineAttack(actor.target, an, 16 * 64 * FRACUNIT);
                if (g_linetarget is null) continue;
                P_SpawnMobj(g_linetarget.x, g_linetarget.y, g_linetarget.z + (g_linetarget.height >>> 2), MT_EXTRABFG);
                int damage = 0;
                for (int j = 0; j < 15; ++j) damage += (P_Random() & 7) + 1;
                P_DamageMobj(g_linetarget, actor.target, actor.target, damage);
            }
            break;
        }
        case ACT_A_Fall:
            actor.flags &= ~MF_SOLID;
            break;
        case ACT_A_Scream:
            if (actor.type == MT_POSSESSED || actor.type == MT_SHOTGUY || actor.type == MT_CHAINGUY) S_StartSound(actor, "DSPODTH1");
            else if (actor.type == MT_TROOP) S_StartSound(actor, "DSBGDTH1");
            else if (actor.type == MT_SERGEANT || actor.type == MT_SHADOWS) S_StartSound(actor, "DSSGTDTH");
            else if (actor.type == MT_HEAD) S_StartSound(actor, "DSCACDTH");
            else if (actor.type == MT_BRUISER || actor.type == MT_KNIGHT) S_StartSound(actor, "DSBRSDTH");
            else if (actor.type == MT_CYBORG) S_StartSound(actor, "DSCYBDTH");
            else if (actor.type == MT_SPIDER) S_StartSound(actor, "DSSPIDTH");
            break;
        case ACT_A_XScream:
            S_StartSound(actor, "DSSLOP");
            break;
        case ACT_A_BossDeath:
            A_BossDeath(actor);
            break;
        case ACT_A_BrainDie:
            G_ExitLevel();
            break;
        default:
            break;
    }
}
