// ============================================================================
// 18_PlayInter.as — Pickups, weapons/ammo/keys/armor, damage & death
// ============================================================================

const int BONUSADD = 6;

bool P_GiveAmmo(Player@ player, int ammo, int num) {
    if (ammo == AM_NOAMMO) return false;
    if (player.ammo[ammo] >= player.maxammo[ammo]) return false;
    if (num > 0) num *= g_clipammo[ammo];
    else num = g_clipammo[ammo] / 2;
    if (g_gameskill == SK_BABY || g_gameskill == SK_NIGHTMARE) num <<= 1;

    int oldammo = player.ammo[ammo];
    player.ammo[ammo] += num;
    if (player.ammo[ammo] > player.maxammo[ammo]) player.ammo[ammo] = player.maxammo[ammo];
    if (oldammo > 0) return true;

    // Auto-switch from fist/pistol when picking up ammo
    if (ammo == AM_CLIP && player.readyweapon == WP_FIST) {
        player.pendingweapon = player.weaponowned[WP_CHAINGUN] ? WP_CHAINGUN : WP_PISTOL;
    } else if (ammo == AM_SHELL && (player.readyweapon == WP_FIST || player.readyweapon == WP_PISTOL)) {
        if (player.weaponowned[WP_SHOTGUN]) player.pendingweapon = WP_SHOTGUN;
    } else if (ammo == AM_CELL && (player.readyweapon == WP_FIST || player.readyweapon == WP_PISTOL)) {
        if (player.weaponowned[WP_PLASMA]) player.pendingweapon = WP_PLASMA;
    }
    return true;
}

bool P_GiveWeapon(Player@ player, int weapon, bool dropped) {
    bool gaveammo = false;
    bool gaveweapon = false;
    if (g_weaponinfo[weapon].ammo != AM_NOAMMO) {
        gaveammo = P_GiveAmmo(player, g_weaponinfo[weapon].ammo, dropped ? 1 : 2);
    }
    if (!player.weaponowned[weapon]) {
        gaveweapon = true;
        player.weaponowned[weapon] = true;
        player.pendingweapon = weapon;
    }
    return gaveweapon || gaveammo;
}

bool P_GiveBody(Player@ player, int num) {
    if (player.health >= 100) return false;
    player.health += num;
    if (player.health > 100) player.health = 100;
    player.mo.health = player.health;
    return true;
}

bool P_GiveArmor(Player@ player, int armortype) {
    int hits = armortype * 100;
    if (player.armorpoints >= hits) return false;
    player.armortype = armortype;
    player.armorpoints = hits;
    return true;
}

void P_GiveCard(Player@ player, int card) {
    if (player.cards[card]) return;
    player.bonuscount = BONUSADD;
    player.cards[card] = true;
}

bool P_GivePower(Player@ player, int power) {
    if (power == PW_INVULNERABILITY) { player.powers[power] = INVULNTICS; return true; }
    if (power == PW_INVISIBILITY) { player.powers[power] = INVISTICS; player.mo.flags |= MF_SHADOW; return true; }
    if (power == PW_INFRARED) { player.powers[power] = INFRATICS; return true; }
    if (power == PW_IRONFEET) { player.powers[power] = IRONTICS; return true; }
    if (power == PW_STRENGTH) { P_GiveBody(player, 100); player.powers[power] = 1; return true; }
    if (player.powers[power] != 0) return false;
    player.powers[power] = 1;
    return true;
}

void P_TouchSpecialThing(Mobj@ special, Mobj@ toucher) {
    int delta = special.z - toucher.z;
    if (delta > toucher.height || delta < -8 * FRACUNIT) return;
    Player@ player = toucher.player;
    if (player is null || toucher.health <= 0) return;

    switch (special.sprite) {
        case SPR_ARM1:
            if (!P_GiveArmor(player, 1)) return;
            player.message = "Picked up the armor.";
            break;
        case SPR_ARM2:
            if (!P_GiveArmor(player, 2)) return;
            player.message = "Picked up the MegaArmor!";
            break;
        case SPR_BON1:
            player.health++;
            if (player.health > 200) player.health = 200;
            player.mo.health = player.health;
            player.message = "Picked up a health bonus.";
            break;
        case SPR_BON2:
            player.armorpoints++;
            if (player.armorpoints > 200) player.armorpoints = 200;
            if (player.armortype == 0) player.armortype = 1;
            player.message = "Picked up an armor bonus.";
            break;
        case SPR_SOUL:
            player.health += 100;
            if (player.health > 200) player.health = 200;
            player.mo.health = player.health;
            player.message = "Supercharge!";
            break;
        case SPR_MEGA:
            player.health = 200;
            player.mo.health = 200;
            P_GiveArmor(player, 2);
            player.message = "MegaSphere!";
            break;
        case SPR_BKEY: P_GiveCard(player, IT_BLUECARD); player.message = "Picked up a blue keycard."; break;
        case SPR_YKEY: P_GiveCard(player, IT_YELLOWCARD); player.message = "Picked up a yellow keycard."; break;
        case SPR_RKEY: P_GiveCard(player, IT_REDCARD); player.message = "Picked up a red keycard."; break;
        case SPR_BSKU: P_GiveCard(player, IT_BLUESKULL); player.message = "Picked up a blue skull key."; break;
        case SPR_YSKU: P_GiveCard(player, IT_YELLOWSKULL); player.message = "Picked up a yellow skull key."; break;
        case SPR_RSKU: P_GiveCard(player, IT_REDSKULL); player.message = "Picked up a red skull key."; break;
        case SPR_STIM:
            if (!P_GiveBody(player, 10)) return;
            player.message = "Picked up a stimpack.";
            break;
        case SPR_MEDI:
            if (!P_GiveBody(player, 25)) return;
            player.message = (player.health < 25) ? "Picked up a medikit that you REALLY need!" : "Picked up a medikit.";
            break;
        case SPR_PINV: if (!P_GivePower(player, PW_INVULNERABILITY)) return; player.message = "Invulnerability!"; break;
        case SPR_PSTR:
            if (!P_GivePower(player, PW_STRENGTH)) return;
            player.message = "Berserk!";
            if (player.readyweapon != WP_FIST) player.pendingweapon = WP_FIST;
            break;
        case SPR_PINS: if (!P_GivePower(player, PW_INVISIBILITY)) return; player.message = "Partial Invisibility"; break;
        case SPR_SUIT: if (!P_GivePower(player, PW_IRONFEET)) return; player.message = "Radiation Shielding Suit"; break;
        case SPR_PMAP: if (!P_GivePower(player, PW_ALLMAP)) return; player.message = "Computer Area Map"; break;
        case SPR_PVIS: if (!P_GivePower(player, PW_INFRARED)) return; player.message = "Light Amplification Visor"; break;
        case SPR_CLIP:
            if (!P_GiveAmmo(player, AM_CLIP, (special.flags & MF_DROPPED) != 0 ? 0 : 1)) return;
            player.message = "Picked up a clip.";
            break;
        case SPR_AMMO:
            if (!P_GiveAmmo(player, AM_CLIP, 5)) return;
            player.message = "Picked up a box of bullets.";
            break;
        case SPR_ROCK:
            if (!P_GiveAmmo(player, AM_MISL, 1)) return;
            player.message = "Picked up a rocket.";
            break;
        case SPR_BROK:
            if (!P_GiveAmmo(player, AM_MISL, 5)) return;
            player.message = "Picked up a box of rockets.";
            break;
        case SPR_CELL:
            if (!P_GiveAmmo(player, AM_CELL, 1)) return;
            player.message = "Picked up an energy cell.";
            break;
        case SPR_CELP:
            if (!P_GiveAmmo(player, AM_CELL, 5)) return;
            player.message = "Picked up an energy cell pack.";
            break;
        case SPR_SHEL:
            if (!P_GiveAmmo(player, AM_SHELL, 1)) return;
            player.message = "Picked up 4 shotgun shells.";
            break;
        case SPR_SBOX:
            if (!P_GiveAmmo(player, AM_SHELL, 5)) return;
            player.message = "Picked up a box of shotgun shells.";
            break;
        case SPR_BPAK:
            if (!player.backpack) {
                for (int i = 0; i < NUMAMMO; ++i) player.maxammo[i] *= 2;
                player.backpack = true;
            }
            for (int i = 0; i < NUMAMMO; ++i) P_GiveAmmo(player, i, 1);
            player.message = "Picked up a backpack full of ammo!";
            break;
        case SPR_BFUG: if (!P_GiveWeapon(player, WP_BFG, false)) return; player.message = "You got the BFG9000! Oh, yes."; break;
        case SPR_MGUN: if (!P_GiveWeapon(player, WP_CHAINGUN, (special.flags & MF_DROPPED) != 0)) return; player.message = "You got the chaingun!"; break;
        case SPR_CSAW: if (!P_GiveWeapon(player, WP_CHAINSAW, false)) return; player.message = "A chainsaw! Find some meat!"; break;
        case SPR_LAUN: if (!P_GiveWeapon(player, WP_MISSILE, false)) return; player.message = "You got the rocket launcher!"; break;
        case SPR_PLAS: if (!P_GiveWeapon(player, WP_PLASMA, false)) return; player.message = "You got the plasma gun!"; break;
        case SPR_SHOT: if (!P_GiveWeapon(player, WP_SHOTGUN, (special.flags & MF_DROPPED) != 0)) return; player.message = "You got the shotgun!"; break;
        case SPR_SGN2: if (!P_GiveWeapon(player, WP_SUPERSHOTGUN, (special.flags & MF_DROPPED) != 0)) return; player.message = "You got the super shotgun!"; break;
        default: return;
    }

    if ((special.flags & MF_COUNTITEM) != 0) player.itemcount++;
    if (special.sprite == SPR_BFUG || special.sprite == SPR_MGUN || special.sprite == SPR_CSAW ||
        special.sprite == SPR_LAUN || special.sprite == SPR_PLAS || special.sprite == SPR_SHOT || special.sprite == SPR_SGN2) {
        S_StartSound(toucher, "DSWPNUP");
    } else if (special.sprite == SPR_PINV || special.sprite == SPR_PSTR || special.sprite == SPR_PINS ||
               special.sprite == SPR_SUIT || special.sprite == SPR_PMAP || special.sprite == SPR_PVIS ||
               special.sprite == SPR_SOUL || special.sprite == SPR_MEGA) {
        S_StartSound(toucher, "DSGETPOW");
    } else {
        S_StartSound(toucher, "DSITEMUP");
    }
    P_RemoveMobj(special);
    player.bonuscount += BONUSADD;
}

void P_KillMobj(Mobj@ source, Mobj@ target) {
    target.flags &= ~(MF_SHOOTABLE | MF_FLOAT | MF_SKULLFLY);
    if (target.type != MT_SKULL) target.flags &= ~MF_NOGRAVITY;
    target.flags |= MF_CORPSE | MF_DROPOFF;
    target.height >>>= 2;

    if ((target.flags & MF_COUNTKILL) != 0) {
        g_player.killcount++;
    }

    if (target.player !is null) {
        S_StartSound(target, target.health < -50 ? "DSPDIEHI" : "DSPLDETH");
        target.flags &= ~MF_SOLID;
        target.player.playerstate = PST_DEAD;
        P_DropWeapon(target.player);
        g_automapactive = false;
    }

    if (target.health < -g_mobjinfo[target.type].spawnhealth && g_mobjinfo[target.type].xdeathstate != S_NULL) {
        P_SetMobjState(target, g_mobjinfo[target.type].xdeathstate);
    } else {
        P_SetMobjState(target, g_mobjinfo[target.type].deathstate);
    }
    target.tics -= P_Random() & 3;
    if (target.tics < 1) target.tics = 1;

    // Drop ammo/weapons from former humans
    int dropItem = -1;
    if (target.type == MT_POSSESSED) dropItem = MT_CLIP;
    else if (target.type == MT_SHOTGUY) dropItem = MT_SHOTGUN;
    else if (target.type == MT_CHAINGUY) dropItem = MT_CHAINGUN;
    if (dropItem >= 0) {
        Mobj@ mo = P_SpawnMobj(target.x, target.y, ONFLOORZ, dropItem);
        mo.flags |= MF_DROPPED;
    }
}

void P_DamageMobj(Mobj@ target, Mobj@ inflictor, Mobj@ source, int damage) {
    if (target is null || (target.flags & MF_SHOOTABLE) == 0) return;
    if (target.health <= 0) return;
    if ((target.flags & MF_SKULLFLY) != 0) {
        target.momx = 0; target.momy = 0; target.momz = 0;
    }

    Player@ player = target.player;
    if (player !is null && g_gameskill == SK_BABY) damage >>>= 1;

    // Knockback
    if (inflictor !is null && (target.flags & MF_NOCLIP) == 0 &&
        (source is null || source.player is null || source.player.readyweapon != WP_CHAINSAW)) {
        uint ang = R_PointToAngle2(inflictor.x, inflictor.y, target.x, target.y);
        int mass = g_mobjinfo[target.type].mass;
        int thrust = damage * (FRACUNIT >>> 3) * 100 / (mass > 0 ? mass : 100);
        if (damage < 40 && damage > target.health && target.z - inflictor.z > 64 * FRACUNIT && (P_Random() & 1) != 0) {
            ang += ANG180;
            thrust *= 4;
        }
        int fine = int(ang >> ANGLETOFINESHIFT) & FINEMASK;
        target.momx += FixedMul(thrust, finecosine(fine));
        target.momy += FixedMul(thrust, finesine[fine]);
    }

    if (player !is null) {
        if ((player.cheats & CF_GODMODE) != 0 || player.powers[PW_INVULNERABILITY] > 0) return;
        if (player.armortype > 0) {
            int saved = (player.armortype == 1) ? (damage / 3) : (damage / 2);
            if (player.armorpoints <= saved) {
                saved = player.armorpoints;
                player.armortype = 0;
            }
            player.armorpoints -= saved;
            damage -= saved;
        }
        player.health -= damage;
        if (player.health < 0) player.health = 0;
        @player.attacker = source;
        player.damagecount += damage;
        if (player.damagecount > 100) player.damagecount = 100;
    }

    target.health -= damage;
    if (target.health <= 0) {
        P_KillMobj(source, target);
        return;
    }

    if (P_Random() < g_mobjinfo[target.type].painchance && (target.flags & MF_SKULLFLY) == 0) {
        target.flags |= MF_JUSTHIT;
        if (target.player !is null) S_StartSound(target, "DSPLPAIN");
        else if (target.type == MT_SERGEANT || target.type == MT_SHADOWS || target.type == MT_HEAD || target.type == MT_BRUISER || target.type == MT_CYBORG || target.type == MT_SPIDER) S_StartSound(target, "DSDMPAIN");
        else S_StartSound(target, "DSPOPAIN");
        if (g_mobjinfo[target.type].painstate != S_NULL) {
            P_SetMobjState(target, g_mobjinfo[target.type].painstate);
        }
    }
    target.reactiontime = 0;

    if ((target.threshold == 0 || target.type == MT_VILE) && source !is null && source !is target && source.type != MT_VILE) {
        @target.target = source;
        target.threshold = 100;
        if (target.stateNum == g_mobjinfo[target.type].spawnstate && g_mobjinfo[target.type].seestate != S_NULL) {
            P_SetMobjState(target, g_mobjinfo[target.type].seestate);
        }
    }
}
