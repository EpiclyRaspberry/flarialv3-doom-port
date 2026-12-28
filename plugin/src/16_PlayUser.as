// ============================================================================
// 16_PlayUser.as — Player struct, movement, view bobbing, weapons & psprites
// ============================================================================

const int VIEWHEIGHT = 41 * FRACUNIT;
const int MAXBOB = 0x100000;
const int WEAPONTOP = 32 * FRACUNIT;
const int WEAPONBOTTOM = 128 * FRACUNIT;
const int LOWERSPEED = 6 * FRACUNIT;
const int RAISESPEED = 6 * FRACUNIT;

const int PS_WEAPON = 0;
const int PS_FLASH = 1;
const int NUMPSPRITES = 2;

const int PST_LIVE = 0;
const int PST_DEAD = 1;
const int PST_REBORN = 2;

const int CF_NOCLIP = 1;
const int CF_GODMODE = 2;

const array<int> g_maxammo = { 200, 50, 300, 50 };
const array<int> g_clipammo = { 10, 4, 20, 1 };

class PspDef {
    int stateNum = S_NULL;
    int tics = 0;
    int sx = 0;
    int sy = WEAPONTOP;
}

class Player {
    Mobj@ mo;
    int playerstate = PST_REBORN;
    TicCmd cmd;
    int viewz = 0;
    int viewheight = VIEWHEIGHT;
    int deltaviewheight = 0;
    int bob = 0;
    int health = 100;
    int armorpoints = 0;
    int armortype = 0;
    array<int> powers(NUMPOWERS, 0);
    array<bool> cards(NUMCARDS, false);
    bool backpack = false;
    int readyweapon = WP_PISTOL;
    int pendingweapon = WP_NOCHANGE;
    array<bool> weaponowned(NUMWEAPONS, false);
    array<int> ammo(NUMAMMO, 0);
    array<int> maxammo(NUMAMMO, 0);
    bool attackdown = false;
    bool usedown = false;
    int cheats = 0;
    int refire = 0;
    int killcount = 0;
    int itemcount = 0;
    int secretcount = 0;
    string message = "";
    int damagecount = 0;
    int bonuscount = 0;
    Mobj@ attacker;
    int extralight = 0;
    int fixedcolormap = 0;
    array<PspDef> psprites(NUMPSPRITES);
    bool didsecret = false;
}

Player g_player;
int g_bulletslope = 0;

void P_Thrust(Player@ player, uint angle, int move) {
    int fine = int(angle >> ANGLETOFINESHIFT) & FINEMASK;
    player.mo.momx += FixedMul(move, finecosine(fine));
    player.mo.momy += FixedMul(move, finesine[fine]);
}

void P_CalcHeight(Player@ player) {
    bool onground = (player.mo.z <= player.mo.floorz);
    player.bob = FixedMul(player.mo.momx, player.mo.momx) + FixedMul(player.mo.momy, player.mo.momy);
    player.bob >>>= 2;
    if (player.bob > MAXBOB) player.bob = MAXBOB;

    if (!onground) {
        player.viewz = player.mo.z + VIEWHEIGHT;
        if (player.viewz > player.mo.ceilingz - 4 * FRACUNIT) {
            player.viewz = player.mo.ceilingz - 4 * FRACUNIT;
        }
        return;
    }

    int angle = (FINEANGLES / 20 * g_leveltime) & FINEMASK;
    int bob = FixedMul(player.bob / 2, finesine[angle]);

    if (player.playerstate == PST_LIVE) {
        player.viewheight += player.deltaviewheight;
        if (player.viewheight > VIEWHEIGHT) {
            player.viewheight = VIEWHEIGHT;
            player.deltaviewheight = 0;
        }
        if (player.viewheight < VIEWHEIGHT / 2) {
            player.viewheight = VIEWHEIGHT / 2;
            if (player.deltaviewheight <= 0) player.deltaviewheight = 1;
        }
        if (player.deltaviewheight != 0) {
            player.deltaviewheight += FRACUNIT / 4;
            if (player.deltaviewheight == 0) player.deltaviewheight = 1;
        }
    }

    player.viewz = player.mo.z + player.viewheight + bob;
    if (player.viewz > player.mo.ceilingz - 4 * FRACUNIT) {
        player.viewz = player.mo.ceilingz - 4 * FRACUNIT;
    }
}

void P_MovePlayer(Player@ player) {
    player.mo.angle += uint(int(player.cmd.angleturn)) << 16;
    bool onground = (player.mo.z <= player.mo.floorz);

    if (player.cmd.forwardmove != 0 && onground) {
        P_Thrust(player, player.mo.angle, int(player.cmd.forwardmove) * 2048);
    }
    if (player.cmd.sidemove != 0 && onground) {
        P_Thrust(player, player.mo.angle - ANG90, int(player.cmd.sidemove) * 2048);
    }
    if ((player.cmd.forwardmove != 0 || player.cmd.sidemove != 0) && player.mo.stateNum == S_PLAY) {
        P_SetMobjState(player.mo, S_PLAY_RUN1);
    }
}

void P_DeathThink(Player@ player) {
    P_MovePsprites(player);
    if (player.viewheight > 6 * FRACUNIT) player.viewheight -= FRACUNIT;
    if (player.viewheight < 6 * FRACUNIT) player.viewheight = 6 * FRACUNIT;
    player.deltaviewheight = 0;
    P_CalcHeight(player);

    if (player.attacker !is null && player.attacker !is player.mo) {
        uint angle = R_PointToAngle2(player.mo.x, player.mo.y, player.attacker.x, player.attacker.y);
        uint delta = angle - player.mo.angle;
        if (delta < ANG45 / 9 || delta > (uint(0) - ANG45 / 9)) {
            player.mo.angle = angle;
            if (player.damagecount > 0) player.damagecount--;
        } else if (delta < ANG180) {
            player.mo.angle += ANG45 / 9;
        } else {
            player.mo.angle -= ANG45 / 9;
        }
    } else if (player.damagecount > 0) {
        player.damagecount--;
    }

    if ((player.cmd.buttons & BT_USE) != 0) {
        player.playerstate = PST_REBORN;
    }
}

void P_PlayerThink(Player@ player) {
    if (player.mo is null) return;

    if ((player.cheats & CF_NOCLIP) != 0) player.mo.flags |= MF_NOCLIP;
    else player.mo.flags &= ~MF_NOCLIP;

    if (player.playerstate == PST_DEAD) {
        P_DeathThink(player);
        return;
    }

    P_MovePlayer(player);
    P_CalcHeight(player);

    if (player.mo.subsector !is null && player.mo.subsector.sector !is null && player.mo.subsector.sector.special != 0) {
        P_PlayerInSpecialSector(player);
    }

    // Weapon switching
    if ((player.cmd.buttons & BT_CHANGE) != 0) {
        int newweapon = int((player.cmd.buttons & BT_WEAPONMASK) >> BT_WEAPONSHIFT);
        if (newweapon == WP_FIST && player.weaponowned[WP_CHAINSAW] &&
            !(player.readyweapon == WP_CHAINSAW && player.powers[PW_STRENGTH] > 0)) {
            newweapon = WP_CHAINSAW;
        }
        if (g_gamemode == GM_COMMERCIAL && newweapon == WP_SHOTGUN &&
            player.weaponowned[WP_SUPERSHOTGUN] && player.readyweapon != WP_SUPERSHOTGUN) {
            newweapon = WP_SUPERSHOTGUN;
        }
        if (newweapon < NUMWEAPONS && player.weaponowned[newweapon] && newweapon != player.readyweapon) {
            player.pendingweapon = newweapon;
        }
    }

    // Use button
    if ((player.cmd.buttons & BT_USE) != 0) {
        if (!player.usedown) {
            P_UseLines(player);
            player.usedown = true;
        }
    } else {
        player.usedown = false;
    }

    P_MovePsprites(player);

    // Powerup timers
    if (player.powers[PW_STRENGTH] > 0) player.powers[PW_STRENGTH]++;
    if (player.powers[PW_INVULNERABILITY] > 0) player.powers[PW_INVULNERABILITY]--;
    if (player.powers[PW_INVISIBILITY] > 0) {
        player.powers[PW_INVISIBILITY]--;
        if (player.powers[PW_INVISIBILITY] == 0) player.mo.flags &= ~MF_SHADOW;
    }
    if (player.powers[PW_INFRARED] > 0) player.powers[PW_INFRARED]--;
    if (player.powers[PW_IRONFEET] > 0) player.powers[PW_IRONFEET]--;
    if (player.damagecount > 0) player.damagecount--;
    if (player.bonuscount > 0) player.bonuscount--;

    if (player.powers[PW_INVULNERABILITY] > 0) {
        if (player.powers[PW_INVULNERABILITY] > 4 * 32 || (player.powers[PW_INVULNERABILITY] & 8) != 0) {
            player.fixedcolormap = 32; // INVERSECOLORMAP
        } else {
            player.fixedcolormap = 0;
        }
    } else if (player.powers[PW_INFRARED] > 0) {
        if (player.powers[PW_INFRARED] > 4 * 32 || (player.powers[PW_INFRARED] & 8) != 0) {
            player.fixedcolormap = 1;
        } else {
            player.fixedcolormap = 0;
        }
    } else {
        player.fixedcolormap = 0;
    }
}

// ============================================================================
// Weapon State Machine (P_PSpr)
// ============================================================================
void P_SetPsprite(Player@ player, int position, int stnum) {
    PspDef@ psp = player.psprites[position];
    do {
        if (stnum == S_NULL) {
            psp.stateNum = S_NULL;
            break;
        }
        StateDef@ st = g_states[stnum];
        psp.stateNum = stnum;
        psp.tics = st.tics;
        if (st.misc1 != 0) {
            psp.sx = st.misc1 << FRACBITS;
            psp.sy = st.misc2 << FRACBITS;
        }
        if (st.action != ACT_NONE) {
            DispatchPsprAction(st.action, player, psp);
            if (psp.stateNum == S_NULL) break;
        }
        stnum = g_states[psp.stateNum].nextstate;
    } while (psp.tics == 0);
}

void P_BringUpWeapon(Player@ player) {
    if (player.pendingweapon == WP_NOCHANGE) player.pendingweapon = player.readyweapon;
    int newstate = g_weaponinfo[player.pendingweapon].upstate;
    player.pendingweapon = WP_NOCHANGE;
    player.psprites[PS_WEAPON].sy = WEAPONBOTTOM;
    P_SetPsprite(player, PS_WEAPON, newstate);
}

bool P_CheckAmmo(Player@ player) {
    int ammo = g_weaponinfo[player.readyweapon].ammo;
    int count = 1;
    if (player.readyweapon == WP_BFG) count = 40;
    else if (player.readyweapon == WP_SUPERSHOTGUN) count = 2;

    if (ammo == AM_NOAMMO || player.ammo[ammo] >= count) return true;

    // Out of ammo -> auto-select best owned weapon
    if (player.weaponowned[WP_PLASMA] && player.ammo[AM_CELL] > 0) player.pendingweapon = WP_PLASMA;
    else if (player.weaponowned[WP_SUPERSHOTGUN] && player.ammo[AM_SHELL] > 1) player.pendingweapon = WP_SUPERSHOTGUN;
    else if (player.weaponowned[WP_CHAINGUN] && player.ammo[AM_CLIP] > 0) player.pendingweapon = WP_CHAINGUN;
    else if (player.weaponowned[WP_SHOTGUN] && player.ammo[AM_SHELL] > 0) player.pendingweapon = WP_SHOTGUN;
    else if (player.ammo[AM_CLIP] > 0) player.pendingweapon = WP_PISTOL;
    else if (player.weaponowned[WP_CHAINSAW]) player.pendingweapon = WP_CHAINSAW;
    else if (player.weaponowned[WP_MISSILE] && player.ammo[AM_MISL] > 0) player.pendingweapon = WP_MISSILE;
    else if (player.weaponowned[WP_BFG] && player.ammo[AM_CELL] >= 40) player.pendingweapon = WP_BFG;
    else player.pendingweapon = WP_FIST;

    P_SetPsprite(player, PS_WEAPON, g_weaponinfo[player.readyweapon].downstate);
    return false;
}

void P_FireWeapon(Player@ player) {
    if (!P_CheckAmmo(player)) return;
    P_SetMobjState(player.mo, S_PLAY_ATK1);
    P_SetPsprite(player, PS_WEAPON, g_weaponinfo[player.readyweapon].atkstate);
    P_NoiseAlert(player.mo, player.mo);
}

void P_DropWeapon(Player@ player) {
    P_SetPsprite(player, PS_WEAPON, g_weaponinfo[player.readyweapon].downstate);
}

void P_SetupPsprites(Player@ player) {
    for (int i = 0; i < NUMPSPRITES; ++i) {
        player.psprites[i].stateNum = S_NULL;
        player.psprites[i].tics = 0;
    }
    player.pendingweapon = player.readyweapon;
    P_BringUpWeapon(player);
}

void P_MovePsprites(Player@ player) {
    for (int i = 0; i < NUMPSPRITES; ++i) {
        PspDef@ psp = player.psprites[i];
        if (psp.stateNum != S_NULL && psp.tics != -1) {
            psp.tics--;
            if (psp.tics == 0) {
                P_SetPsprite(player, i, g_states[psp.stateNum].nextstate);
            }
        }
    }
    player.psprites[PS_FLASH].sx = player.psprites[PS_WEAPON].sx;
    player.psprites[PS_FLASH].sy = player.psprites[PS_WEAPON].sy;
}

void P_BulletSlope(Mobj@ mo) {
    uint an = mo.angle;
    g_bulletslope = P_AimLineAttack(mo, an, 16 * 64 * FRACUNIT);
    if (g_linetarget is null) {
        an += uint(1) << 26;
        g_bulletslope = P_AimLineAttack(mo, an, 16 * 64 * FRACUNIT);
        if (g_linetarget is null) {
            an -= uint(2) << 26;
            g_bulletslope = P_AimLineAttack(mo, an, 16 * 64 * FRACUNIT);
        }
    }
}

void P_GunShot(Mobj@ mo, bool accurate) {
    int damage = 5 * (P_Random() % 3 + 1);
    uint angle = mo.angle;
    if (!accurate) angle += uint(P_SubRandom() << 18);
    P_LineAttack(mo, angle, MISSILERANGE, g_bulletslope, damage);
}

void DispatchPsprAction(int actionId, Player@ player, PspDef@ psp) {
    switch (actionId) {
        case ACT_A_WeaponReady: {
            if (player.mo.stateNum == S_PLAY_ATK1 || player.mo.stateNum == S_PLAY_ATK2) {
                P_SetMobjState(player.mo, S_PLAY);
            }
            if (player.pendingweapon != WP_NOCHANGE || player.health <= 0) {
                P_SetPsprite(player, PS_WEAPON, g_weaponinfo[player.readyweapon].downstate);
                return;
            }
            if ((player.cmd.buttons & BT_ATTACK) != 0) {
                if (!player.attackdown || (player.readyweapon != WP_MISSILE && player.readyweapon != WP_BFG)) {
                    player.attackdown = true;
                    P_FireWeapon(player);
                    return;
                }
            } else {
                player.attackdown = false;
            }
            int angle = (128 * g_leveltime) & FINEMASK;
            psp.sx = FRACUNIT + FixedMul(player.bob, finecosine(angle));
            angle &= FINEANGLES / 2 - 1;
            psp.sy = WEAPONTOP + FixedMul(player.bob, finesine[angle]);
            break;
        }
        case ACT_A_ReFire: {
            if ((player.cmd.buttons & BT_ATTACK) != 0 && player.pendingweapon == WP_NOCHANGE && player.health > 0) {
                player.refire++;
                P_FireWeapon(player);
            } else {
                player.refire = 0;
                P_CheckAmmo(player);
            }
            break;
        }
        case ACT_A_CheckReload:
            P_CheckAmmo(player);
            break;
        case ACT_A_Lower: {
            psp.sy += LOWERSPEED;
            if (psp.sy < WEAPONBOTTOM) return;
            if (player.playerstate == PST_DEAD) {
                psp.sy = WEAPONBOTTOM;
                return;
            }
            if (player.health <= 0) {
                P_SetPsprite(player, PS_WEAPON, S_NULL);
                return;
            }
            player.readyweapon = player.pendingweapon;
            P_BringUpWeapon(player);
            break;
        }
        case ACT_A_Raise: {
            psp.sy -= RAISESPEED;
            if (psp.sy > WEAPONTOP) return;
            psp.sy = WEAPONTOP;
            P_SetPsprite(player, PS_WEAPON, g_weaponinfo[player.readyweapon].readystate);
            break;
        }
        case ACT_A_GunFlash:
            P_SetMobjState(player.mo, S_PLAY_ATK2);
            P_SetPsprite(player, PS_FLASH, g_weaponinfo[player.readyweapon].flashstate);
            break;
        case ACT_A_Punch: {
            int damage = (P_Random() % 10 + 1) << 1;
            if (player.powers[PW_STRENGTH] > 0) damage *= 10;
            uint angle = player.mo.angle + uint(P_SubRandom() << 18);
            int slope = P_AimLineAttack(player.mo, angle, MELEERANGE);
            P_LineAttack(player.mo, angle, MELEERANGE, slope, damage);
            if (g_linetarget !is null) {
                S_StartSound(player.mo, "DSPUNCH");
                player.mo.angle = R_PointToAngle2(player.mo.x, player.mo.y, g_linetarget.x, g_linetarget.y);
            }
            break;
        }
        case ACT_A_Saw: {
            int damage = 2 * (P_Random() % 10 + 1);
            uint angle = player.mo.angle + uint(P_SubRandom() << 18);
            int slope = P_AimLineAttack(player.mo, angle, MELEERANGE + 1);
            P_LineAttack(player.mo, angle, MELEERANGE + 1, slope, damage);
            if (g_linetarget !is null) {
                S_StartSound(player.mo, "DSSAWHIT");
                uint targetAng = R_PointToAngle2(player.mo.x, player.mo.y, g_linetarget.x, g_linetarget.y);
                if (targetAng - player.mo.angle > ANG180) {
                    if (int(targetAng - player.mo.angle) < -int(ANG90 / 20)) player.mo.angle = targetAng + ANG90 / 21;
                    else player.mo.angle -= ANG90 / 20;
                } else {
                    if (targetAng - player.mo.angle > ANG90 / 20) player.mo.angle = targetAng - ANG90 / 21;
                    else player.mo.angle += ANG90 / 20;
                }
            }
            break;
        }
        case ACT_A_FirePistol: {
            S_StartSound(player.mo, "DSPISTOL");
            P_SetMobjState(player.mo, S_PLAY_ATK2);
            player.ammo[g_weaponinfo[player.readyweapon].ammo]--;
            P_SetPsprite(player, PS_FLASH, g_weaponinfo[player.readyweapon].flashstate);
            P_BulletSlope(player.mo);
            P_GunShot(player.mo, player.refire == 0);
            break;
        }
        case ACT_A_FireShotgun: {
            S_StartSound(player.mo, "DSSHOTGN");
            P_SetMobjState(player.mo, S_PLAY_ATK2);
            player.ammo[g_weaponinfo[player.readyweapon].ammo]--;
            P_SetPsprite(player, PS_FLASH, g_weaponinfo[player.readyweapon].flashstate);
            P_BulletSlope(player.mo);
            for (int i = 0; i < 7; ++i) P_GunShot(player.mo, false);
            break;
        }
        case ACT_A_FireShotgun2: {
            S_StartSound(player.mo, "DSDSHTGN");
            P_SetMobjState(player.mo, S_PLAY_ATK2);
            player.ammo[g_weaponinfo[player.readyweapon].ammo] -= 2;
            P_SetPsprite(player, PS_FLASH, g_weaponinfo[player.readyweapon].flashstate);
            P_BulletSlope(player.mo);
            for (int i = 0; i < 20; ++i) {
                int damage = 5 * (P_Random() % 3 + 1);
                uint angle = player.mo.angle + uint(P_SubRandom() << 19);
                P_LineAttack(player.mo, angle, MISSILERANGE, g_bulletslope + (P_SubRandom() << 5), damage);
            }
            break;
        }
        case ACT_A_FireCGun: {
            if (player.ammo[g_weaponinfo[player.readyweapon].ammo] <= 0) return;
            S_StartSound(player.mo, "DSPISTOL");
            P_SetMobjState(player.mo, S_PLAY_ATK2);
            player.ammo[g_weaponinfo[player.readyweapon].ammo]--;
            P_SetPsprite(player, PS_FLASH, g_weaponinfo[player.readyweapon].flashstate + psp.stateNum - S_CHAIN1);
            P_BulletSlope(player.mo);
            P_GunShot(player.mo, player.refire == 0);
            break;
        }
        case ACT_A_FireMissile:
            S_StartSound(player.mo, "DSRLAUNC");
            player.ammo[g_weaponinfo[player.readyweapon].ammo]--;
            P_SpawnPlayerMissile(player.mo, MT_ROCKET);
            break;
        case ACT_A_FirePlasma:
            S_StartSound(player.mo, "DSPLASMA");
            player.ammo[g_weaponinfo[player.readyweapon].ammo]--;
            P_SetPsprite(player, PS_FLASH, g_weaponinfo[player.readyweapon].flashstate + (P_Random() & 1));
            P_SpawnPlayerMissile(player.mo, MT_PLASMA);
            break;
        case ACT_A_FireBFG:
            S_StartSound(player.mo, "DSBFG");
            player.ammo[g_weaponinfo[player.readyweapon].ammo] -= 40;
            P_SpawnPlayerMissile(player.mo, MT_BFG);
            break;
        case ACT_A_Light0: player.extralight = 0; break;
        case ACT_A_Light1: player.extralight = 1; break;
        case ACT_A_Light2: player.extralight = 2; break;
        default: break;
    }
}
