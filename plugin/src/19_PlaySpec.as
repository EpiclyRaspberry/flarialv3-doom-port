// ============================================================================
// 19_PlaySpec.as — Doors, Floors, Ceilings, Plats, Lights, Switches, Teleports
// ============================================================================

const int VDOORSPEED = FRACUNIT * 2;
const int VDOORWAIT = 150;
const int FLOORSPEED = FRACUNIT;
const int CEILSPEED = FRACUNIT;
const int PLATSPEED = FRACUNIT;
const int PLATWAIT = 3;

enum DoorType {
    DOOR_NORMAL = 0,
    DOOR_CLOSE30THENOPEN = 1,
    DOOR_CLOSE = 2,
    DOOR_OPEN = 3,
    DOOR_RAISEIN5MINS = 4,
    DOOR_BLAZERAISE = 5,
    DOOR_BLAZEOPEN = 6,
    DOOR_BLAZECLOSE = 7
}

enum FloorType {
    FL_LOWERFLOOR = 0,
    FL_LOWERTOLOWEST = 1,
    FL_TURBOLOWER = 2,
    FL_RAISEFLOOR = 3,
    FL_RAISEFLOORTONEAREST = 4,
    FL_RAISETOTEXTURE = 5,
    FL_LOWERANDCHANGE = 6,
    FL_RAISEFLOOR24 = 7,
    FL_RAISEFLOOR24ANDCHANGE = 8,
    FL_RAISEFLOORCRUSH = 9,
    FL_RAISEFLOORTURBO = 10,
    FL_DONUTRAISE = 11,
    FL_RAISEFLOOR512 = 12
}

enum PlatType {
    PLAT_PERPETUALRAISE = 0,
    PLAT_DOWNWAITUPSTAY = 1,
    PLAT_RAISEANDCHANGE = 2,
    PLAT_RAISETONEARESTANDCHANGE = 3,
    PLAT_BLAZEDWUS = 4
}

enum CeilType {
    CEIL_LOWERTOFLOOR = 0,
    CEIL_RAISETOHIGHEST = 1,
    CEIL_LOWERANDCRUSH = 2,
    CEIL_CRUSHANDRAISE = 3,
    CEIL_FASTCRUSHANDRAISE = 4,
    CEIL_SILENTCRUSHANDRAISE = 5
}

const int RES_OK = 0;
const int RES_CRUSHED = 1;
const int RES_PASTDEST = 2;

int T_MovePlane(Sector@ sector, int speed, int dest, bool crush, int floorOrCeiling, int direction) {
    if (floorOrCeiling == 0) {
        // Floor
        if (direction == -1) {
            if (sector.floorheight - speed < dest) {
                int lastpos = sector.floorheight;
                sector.floorheight = dest;
                if (P_ChangeSector(sector, crush)) {
                    sector.floorheight = lastpos;
                    P_ChangeSector(sector, crush);
                }
                return RES_PASTDEST;
            } else {
                int lastpos = sector.floorheight;
                sector.floorheight -= speed;
                if (P_ChangeSector(sector, crush)) {
                    sector.floorheight = lastpos;
                    P_ChangeSector(sector, crush);
                    return RES_CRUSHED;
                }
            }
        } else if (direction == 1) {
            if (sector.floorheight + speed > dest) {
                int lastpos = sector.floorheight;
                sector.floorheight = dest;
                if (P_ChangeSector(sector, crush)) {
                    sector.floorheight = lastpos;
                    P_ChangeSector(sector, crush);
                }
                return RES_PASTDEST;
            } else {
                int lastpos = sector.floorheight;
                sector.floorheight += speed;
                if (P_ChangeSector(sector, crush)) {
                    if (!crush) {
                        sector.floorheight = lastpos;
                        P_ChangeSector(sector, crush);
                    }
                    return RES_CRUSHED;
                }
            }
        }
    } else {
        // Ceiling
        if (direction == -1) {
            if (sector.ceilingheight - speed < dest) {
                int lastpos = sector.ceilingheight;
                sector.ceilingheight = dest;
                if (P_ChangeSector(sector, crush)) {
                    sector.ceilingheight = lastpos;
                    P_ChangeSector(sector, crush);
                }
                return RES_PASTDEST;
            } else {
                int lastpos = sector.ceilingheight;
                sector.ceilingheight -= speed;
                if (P_ChangeSector(sector, crush)) {
                    if (!crush) {
                        sector.ceilingheight = lastpos;
                        P_ChangeSector(sector, crush);
                    }
                    return RES_CRUSHED;
                }
            }
        } else if (direction == 1) {
            if (sector.ceilingheight + speed > dest) {
                sector.ceilingheight = dest;
                P_ChangeSector(sector, crush);
                return RES_PASTDEST;
            } else {
                sector.ceilingheight += speed;
                P_ChangeSector(sector, crush);
            }
        }
    }
    return RES_OK;
}

// Sector height query helpers
Sector@ getNextSector(LineDef@ line, Sector@ sec) {
    if ((line.flags & ML_TWOSIDED) == 0) return null;
    if (line.frontsector is sec) return line.backsector;
    return line.frontsector;
}

int P_FindLowestFloorSurrounding(Sector@ sec) {
    int floor = sec.floorheight;
    for (uint i = 0; i < sec.lines.length(); ++i) {
        Sector@ other = getNextSector(sec.lines[i], sec);
        if (other !is null && other.floorheight < floor) floor = other.floorheight;
    }
    return floor;
}

int P_FindHighestFloorSurrounding(Sector@ sec) {
    int floor = -500 * FRACUNIT;
    for (uint i = 0; i < sec.lines.length(); ++i) {
        Sector@ other = getNextSector(sec.lines[i], sec);
        if (other !is null && other.floorheight > floor) floor = other.floorheight;
    }
    return floor;
}

int P_FindNextHighestFloor(Sector@ sec, int currentheight) {
    int minH = MAXINT;
    for (uint i = 0; i < sec.lines.length(); ++i) {
        Sector@ other = getNextSector(sec.lines[i], sec);
        if (other !is null && other.floorheight > currentheight && other.floorheight < minH) {
            minH = other.floorheight;
        }
    }
    return (minH == MAXINT) ? currentheight : minH;
}

int P_FindLowestCeilingSurrounding(Sector@ sec) {
    int height = MAXINT;
    for (uint i = 0; i < sec.lines.length(); ++i) {
        Sector@ other = getNextSector(sec.lines[i], sec);
        if (other !is null && other.ceilingheight < height) height = other.ceilingheight;
    }
    return height;
}

int P_FindHighestCeilingSurrounding(Sector@ sec) {
    int height = 0;
    for (uint i = 0; i < sec.lines.length(); ++i) {
        Sector@ other = getNextSector(sec.lines[i], sec);
        if (other !is null && other.ceilingheight > height) height = other.ceilingheight;
    }
    return height;
}

int P_FindSectorFromLineTag(LineDef@ line, int start) {
    for (uint i = uint(start + 1); i < g_sectors.length(); ++i) {
        if (g_sectors[i].tag == line.tag) return int(i);
    }
    return -1;
}

int P_FindMinSurroundingLight(Sector@ sec, int maxL) {
    int minL = maxL;
    for (uint i = 0; i < sec.lines.length(); ++i) {
        Sector@ other = getNextSector(sec.lines[i], sec);
        if (other !is null && other.lightlevel < minL) minL = other.lightlevel;
    }
    return minL;
}

// ============================================================================
// Doors
// ============================================================================
class VLDoor : Thinker {
    int type = DOOR_NORMAL;
    Sector@ sector;
    int topheight = 0;
    int speed = VDOORSPEED;
    int direction = 1; // 1 = up, 0 = waiting, -1 = down
    int topwait = VDOORWAIT;
    int topcountdown = 0;

    void tick() override {
        if (direction == 0) {
            topcountdown--;
            if (topcountdown <= 0) {
                if (type == DOOR_BLAZERAISE || type == DOOR_NORMAL) direction = -1;
                else if (type == DOOR_CLOSE30THENOPEN) direction = 1;
            }
        } else if (direction == -1) {
            int res = T_MovePlane(sector, speed, sector.floorheight, false, 1, direction);
            if (res == RES_PASTDEST) {
                if (type == DOOR_CLOSE30THENOPEN) {
                    direction = 0;
                    topcountdown = TICRATE * 30;
                } else {
                    @sector.specialdata = null;
                    P_RemoveThinker(this);
                }
            } else if (res == RES_CRUSHED) {
                if (type != DOOR_BLAZECLOSE && type != DOOR_CLOSE) {
                    direction = 1;
                }
            }
        } else if (direction == 1) {
            int res = T_MovePlane(sector, speed, topheight, false, 1, direction);
            if (res == RES_PASTDEST) {
                if (type == DOOR_BLAZERAISE || type == DOOR_NORMAL) {
                    direction = 0;
                    topcountdown = topwait;
                } else {
                    @sector.specialdata = null;
                    P_RemoveThinker(this);
                }
            }
        }
    }
}

bool EV_DoDoor(LineDef@ line, int type) {
    int secnum = -1;
    bool rtn = false;
    while ((secnum = P_FindSectorFromLineTag(line, secnum)) >= 0) {
        Sector@ sec = g_sectors[secnum];
        if (sec.specialdata !is null) continue;
        rtn = true;
        VLDoor@ door = VLDoor();
        @sec.specialdata = door;
        @door.sector = sec;
        door.type = type;
        door.topwait = VDOORWAIT;
        door.speed = (type == DOOR_BLAZERAISE || type == DOOR_BLAZEOPEN || type == DOOR_BLAZECLOSE) ? (VDOORSPEED * 4) : VDOORSPEED;
        door.topheight = P_FindLowestCeilingSurrounding(sec) - 4 * FRACUNIT;
        if (type == DOOR_CLOSE || type == DOOR_BLAZECLOSE || type == DOOR_CLOSE30THENOPEN) {
            door.direction = -1;
            S_StartSectorSound(sec, type == DOOR_BLAZECLOSE ? "DSBDCLS" : "DSDORCLS");
        } else {
            door.direction = 1;
            S_StartSectorSound(sec, (type == DOOR_BLAZERAISE || type == DOOR_BLAZEOPEN) ? "DSBDOPN" : "DSDOROPN");
        }
        P_AddThinker(door);
    }
    return rtn;
}

void EV_VerticalDoor(LineDef@ line, Mobj@ thing) {
    Player@ player = thing.player;
    if (line.special == 26 || line.special == 32) {
        if (player is null) return;
        if (!player.cards[IT_BLUECARD] && !player.cards[IT_BLUESKULL]) {
            player.message = "You need a blue key to open this door";
            return;
        }
    } else if (line.special == 27 || line.special == 34) {
        if (player is null) return;
        if (!player.cards[IT_YELLOWCARD] && !player.cards[IT_YELLOWSKULL]) {
            player.message = "You need a yellow key to open this door";
            return;
        }
    } else if (line.special == 28 || line.special == 33) {
        if (player is null) return;
        if (!player.cards[IT_REDCARD] && !player.cards[IT_REDSKULL]) {
            player.message = "You need a red key to open this door";
            return;
        }
    }

    if (line.sidenum1 < 0) return;
    Sector@ sec = g_sides[line.sidenum1].sector;
    if (sec is null) return;

    if (sec.specialdata !is null) {
        VLDoor@ existing = cast<VLDoor>(sec.specialdata);
        if (existing !is null && (line.special == 1 || line.special == 26 || line.special == 27 || line.special == 28 || line.special == 117)) {
            if (existing.direction == -1) existing.direction = 1;
            else if (thing.player !is null) existing.direction = -1;
        }
        return;
    }

    VLDoor@ door = VLDoor();
    @sec.specialdata = door;
    @door.sector = sec;
    door.direction = 1;
    door.speed = VDOORSPEED;
    door.topwait = VDOORWAIT;
    door.topheight = P_FindLowestCeilingSurrounding(sec) - 4 * FRACUNIT;

    if (line.special == 31 || line.special == 32 || line.special == 33 || line.special == 34) {
        door.type = DOOR_OPEN;
        line.special = 0;
        S_StartSectorSound(sec, "DSDOROPN");
    } else if (line.special == 117) {
        door.type = DOOR_BLAZERAISE;
        door.speed = VDOORSPEED * 4;
        S_StartSectorSound(sec, "DSBDOPN");
    } else if (line.special == 118) {
        door.type = DOOR_BLAZEOPEN;
        door.speed = VDOORSPEED * 4;
        line.special = 0;
        S_StartSectorSound(sec, "DSBDOPN");
    } else {
        door.type = DOOR_NORMAL;
        S_StartSectorSound(sec, "DSDOROPN");
    }
    P_AddThinker(door);
}

// ============================================================================
// Floors & Stairs
// ============================================================================
class FloorMove : Thinker {
    Sector@ sector;
    int direction = 1;
    bool crush = false;
    int floordestheight = 0;
    int speed = FLOORSPEED;
    int newspecial = -1;
    int texture = -1;

    void tick() override {
        int res = T_MovePlane(sector, speed, floordestheight, crush, 0, direction);
        if (res == RES_PASTDEST) {
            if (newspecial >= 0) sector.special = newspecial;
            if (texture >= 0) sector.floorpic = texture;
            @sector.specialdata = null;
            P_RemoveThinker(this);
        }
    }
}

bool EV_DoFloor(LineDef@ line, int floortype) {
    int secnum = -1;
    bool rtn = false;
    while ((secnum = P_FindSectorFromLineTag(line, secnum)) >= 0) {
        Sector@ sec = g_sectors[secnum];
        if (sec.specialdata !is null) continue;
        rtn = true;
        FloorMove@ fl = FloorMove();
        @sec.specialdata = fl;
        @fl.sector = sec;
        fl.crush = (floortype == FL_RAISEFLOORCRUSH);
        fl.speed = (floortype == FL_TURBOLOWER || floortype == FL_RAISEFLOORTURBO) ? (FLOORSPEED * 4) : FLOORSPEED;

        if (floortype == FL_LOWERFLOOR) {
            fl.direction = -1;
            fl.floordestheight = P_FindHighestFloorSurrounding(sec);
        } else if (floortype == FL_LOWERTOLOWEST || floortype == FL_LOWERANDCHANGE) {
            fl.direction = -1;
            fl.floordestheight = P_FindLowestFloorSurrounding(sec);
        } else if (floortype == FL_TURBOLOWER) {
            fl.direction = -1;
            fl.floordestheight = P_FindHighestFloorSurrounding(sec);
            if (fl.floordestheight != sec.floorheight) fl.floordestheight += 8 * FRACUNIT;
        } else if (floortype == FL_RAISEFLOOR || floortype == FL_RAISEFLOORCRUSH) {
            fl.direction = 1;
            fl.floordestheight = P_FindLowestCeilingSurrounding(sec);
            if (fl.floordestheight > sec.ceilingheight) fl.floordestheight = sec.ceilingheight;
            if (floortype == FL_RAISEFLOORCRUSH) fl.floordestheight -= 8 * FRACUNIT;
        } else if (floortype == FL_RAISEFLOORTONEAREST || floortype == FL_RAISEFLOORTURBO) {
            fl.direction = 1;
            fl.floordestheight = P_FindNextHighestFloor(sec, sec.floorheight);
        } else if (floortype == FL_RAISEFLOOR24 || floortype == FL_RAISEFLOOR24ANDCHANGE) {
            fl.direction = 1;
            fl.floordestheight = sec.floorheight + 24 * FRACUNIT;
            if (floortype == FL_RAISEFLOOR24ANDCHANGE && line.frontsector !is null) {
                fl.texture = line.frontsector.floorpic;
                fl.newspecial = 0;
            }
        } else if (floortype == FL_RAISEFLOOR512) {
            fl.direction = 1;
            fl.floordestheight = sec.floorheight + 512 * FRACUNIT;
        } else if (floortype == FL_RAISETOTEXTURE) {
            fl.direction = 1;
            int minsize = MAXINT;
            for (uint i = 0; i < sec.lines.length(); ++i) {
                LineDef@ ld = sec.lines[i];
                if ((ld.flags & ML_TWOSIDED) != 0) {
                    if (ld.sidenum0 >= 0 && g_sides[ld.sidenum0].bottomtexture > 0) {
                        minsize = minInt(minsize, g_textureheight[g_sides[ld.sidenum0].bottomtexture]);
                    }
                    if (ld.sidenum1 >= 0 && g_sides[ld.sidenum1].bottomtexture > 0) {
                        minsize = minInt(minsize, g_textureheight[g_sides[ld.sidenum1].bottomtexture]);
                    }
                }
            }
            if (minsize == MAXINT) minsize = 0;
            fl.floordestheight = sec.floorheight + minsize;
        }
        P_AddThinker(fl);
    }
    return rtn;
}

bool EV_BuildStairs(LineDef@ line, int stepSize, int speed) {
    int secnum = -1;
    bool rtn = false;
    while ((secnum = P_FindSectorFromLineTag(line, secnum)) >= 0) {
        Sector@ sec = g_sectors[secnum];
        if (sec.specialdata !is null) continue;
        rtn = true;
        int height = sec.floorheight + stepSize;
        int texture = sec.floorpic;

        FloorMove@ fl = FloorMove();
        @sec.specialdata = fl;
        @fl.sector = sec;
        fl.direction = 1;
        fl.speed = speed;
        fl.floordestheight = height;
        P_AddThinker(fl);

        bool ok = true;
        while (ok) {
            ok = false;
            for (uint i = 0; i < sec.lines.length(); ++i) {
                LineDef@ ld = sec.lines[i];
                if ((ld.flags & ML_TWOSIDED) == 0) continue;
                if (ld.frontsector !is sec) continue;
                Sector@ nextSec = ld.backsector;
                if (nextSec is null || nextSec.floorpic != texture || nextSec.specialdata !is null) continue;
                height += stepSize;
                @sec = nextSec;
                FloorMove@ fl2 = FloorMove();
                @sec.specialdata = fl2;
                @fl2.sector = sec;
                fl2.direction = 1;
                fl2.speed = speed;
                fl2.floordestheight = height;
                P_AddThinker(fl2);
                ok = true;
                break;
            }
        }
    }
    return rtn;
}

// ============================================================================
// Plats / Lifts
// ============================================================================
class PlatMove : Thinker {
    Sector@ sector;
    int type = PLAT_DOWNWAITUPSTAY;
    int speed = PLATSPEED * 4;
    int low = 0;
    int high = 0;
    int wait = TICRATE * PLATWAIT;
    int count = 0;
    int status = 0; // 0=up, 1=down, 2=waiting

    void tick() override {
        if (status == 0) {
            int res = T_MovePlane(sector, speed, high, false, 0, 1);
            if (res == RES_CRUSHED) {
                status = 1;
                count = wait;
            } else if (res == RES_PASTDEST) {
                count = wait;
                status = 2;
                if (type == PLAT_DOWNWAITUPSTAY || type == PLAT_BLAZEDWUS || type == PLAT_RAISEANDCHANGE) {
                    @sector.specialdata = null;
                    P_RemoveThinker(this);
                }
            }
        } else if (status == 1) {
            int res = T_MovePlane(sector, speed, low, false, 0, -1);
            if (res == RES_PASTDEST) {
                count = wait;
                status = 2;
            }
        } else if (status == 2) {
            count--;
            if (count <= 0) {
                status = (sector.floorheight == low) ? 0 : 1;
            }
        }
    }
}

bool EV_DoPlat(LineDef@ line, int type, int amount = 0) {
    int secnum = -1;
    bool rtn = false;
    while ((secnum = P_FindSectorFromLineTag(line, secnum)) >= 0) {
        Sector@ sec = g_sectors[secnum];
        if (sec.specialdata !is null) continue;
        rtn = true;
        PlatMove@ plat = PlatMove();
        @sec.specialdata = plat;
        @plat.sector = sec;
        plat.type = type;
        plat.wait = TICRATE * PLATWAIT;

        if (type == PLAT_RAISEANDCHANGE) {
            plat.speed = PLATSPEED / 2;
            plat.high = sec.floorheight + amount * FRACUNIT;
            plat.status = 0;
            if (line.frontsector !is null) sec.floorpic = line.frontsector.floorpic;
        } else if (type == PLAT_BLAZEDWUS) {
            plat.speed = PLATSPEED * 8;
            plat.low = minInt(P_FindLowestFloorSurrounding(sec), sec.floorheight);
            plat.high = sec.floorheight;
            plat.status = 1;
        } else {
            plat.speed = (type == PLAT_PERPETUALRAISE) ? PLATSPEED : (PLATSPEED * 4);
            plat.low = minInt(P_FindLowestFloorSurrounding(sec), sec.floorheight);
            plat.high = maxInt(P_FindHighestFloorSurrounding(sec), sec.floorheight);
            if (type == PLAT_DOWNWAITUPSTAY) plat.high = sec.floorheight;
            plat.status = (type == PLAT_PERPETUALRAISE) ? (P_Random() & 1) : 1;
        }
        S_StartSectorSound(sec, "DSPSTART");
        P_AddThinker(plat);
    }
    return rtn;
}

// ============================================================================
// Ceilings / Crushers
// ============================================================================
class CeilingMove : Thinker {
    Sector@ sector;
    int type = CEIL_CRUSHANDRAISE;
    int bottomheight = 0;
    int topheight = 0;
    int speed = CEILSPEED;
    bool crush = true;
    int direction = -1;

    void tick() override {
        if (direction == 1) {
            int res = T_MovePlane(sector, speed, topheight, false, 1, 1);
            if (res == RES_PASTDEST) {
                if (type == CEIL_CRUSHANDRAISE || type == CEIL_FASTCRUSHANDRAISE || type == CEIL_SILENTCRUSHANDRAISE) {
                    direction = -1;
                } else {
                    @sector.specialdata = null;
                    P_RemoveThinker(this);
                }
            }
        } else if (direction == -1) {
            int res = T_MovePlane(sector, speed, bottomheight, crush, 1, -1);
            if (res == RES_PASTDEST) {
                if (type == CEIL_CRUSHANDRAISE || type == CEIL_FASTCRUSHANDRAISE || type == CEIL_SILENTCRUSHANDRAISE) {
                    direction = 1;
                } else {
                    @sector.specialdata = null;
                    P_RemoveThinker(this);
                }
            }
        }
    }
}

bool EV_DoCeiling(LineDef@ line, int type) {
    int secnum = -1;
    bool rtn = false;
    while ((secnum = P_FindSectorFromLineTag(line, secnum)) >= 0) {
        Sector@ sec = g_sectors[secnum];
        if (sec.specialdata !is null) continue;
        rtn = true;
        CeilingMove@ c = CeilingMove();
        @sec.specialdata = c;
        @c.sector = sec;
        c.type = type;
        c.topheight = sec.ceilingheight;
        c.bottomheight = sec.floorheight + ((type == CEIL_LOWERTOFLOOR) ? 0 : 8 * FRACUNIT);
        c.speed = (type == CEIL_FASTCRUSHANDRAISE) ? (CEILSPEED * 2) : CEILSPEED;
        c.crush = (type != CEIL_LOWERTOFLOOR && type != CEIL_RAISETOHIGHEST);
        c.direction = (type == CEIL_RAISETOHIGHEST) ? 1 : -1;
        P_AddThinker(c);
    }
    return rtn;
}

// ============================================================================
// Teleporters & Lights
// ============================================================================
bool EV_Teleport(LineDef@ line, int side, Mobj@ thing) {
    if ((thing.flags & MF_MISSILE) != 0 || side == 1) return false;
    int tag = line.tag;
    for (uint i = 0; i < g_sectors.length(); ++i) {
        if (g_sectors[i].tag != tag) continue;
        for (uint t = 0; t < g_thinkers.length(); ++t) {
            Mobj@ m = cast<Mobj>(g_thinkers[t]);
            if (m is null || m.type != MT_TELEPORTMAN) continue;
            if (m.subsector is null || m.subsector.sector !is g_sectors[i]) continue;
            int oldx = thing.x;
            int oldy = thing.y;
            int oldz = thing.z;
            if (!P_TeleportMove(thing, m.x, m.y)) return false;
            thing.z = thing.floorz;
            if (thing.player !is null) thing.player.viewz = thing.z + thing.player.viewheight;
            P_SpawnMobj(oldx, oldy, oldz, MT_TFOG);
            int fine = int(m.angle >> ANGLETOFINESHIFT) & FINEMASK;
            P_SpawnMobj(m.x + 20 * finecosine(fine), m.y + 20 * finesine[fine], thing.z, MT_TFOG);
            S_StartSound(thing, "DSTELEPT");
            if (thing.player !is null) thing.reactiontime = 18;
            thing.angle = m.angle;
            thing.momx = 0; thing.momy = 0; thing.momz = 0;
            return true;
        }
    }
    return false;
}

void EV_LightTurnOn(LineDef@ line, int bright) {
    for (uint i = 0; i < g_sectors.length(); ++i) {
        if (g_sectors[i].tag == line.tag) {
            int b = bright;
            if (b == 0) {
                for (uint j = 0; j < g_sectors[i].lines.length(); ++j) {
                    Sector@ other = getNextSector(g_sectors[i].lines[j], g_sectors[i]);
                    if (other !is null && other.lightlevel > b) b = other.lightlevel;
                }
            }
            g_sectors[i].lightlevel = b;
        }
    }
}

void EV_TurnTagLightsOff(LineDef@ line) {
    for (uint i = 0; i < g_sectors.length(); ++i) {
        if (g_sectors[i].tag == line.tag) {
            g_sectors[i].lightlevel = P_FindMinSurroundingLight(g_sectors[i], g_sectors[i].lightlevel);
        }
    }
}

class LightStrobe : Thinker {
    Sector@ sector;
    int minlight = 0;
    int maxlight = 0;
    int darktime = 35;
    int brighttime = 5;
    int count = 1;
    void tick() override {
        count--;
        if (count > 0) return;
        if (sector.lightlevel == minlight) { sector.lightlevel = maxlight; count = brighttime; }
        else { sector.lightlevel = minlight; count = darktime; }
    }
}

class LightGlow : Thinker {
    Sector@ sector;
    int minlight = 0;
    int maxlight = 0;
    int direction = -1;
    void tick() override {
        sector.lightlevel += direction * 8;
        if (sector.lightlevel <= minlight) { sector.lightlevel = minlight; direction = 1; }
        else if (sector.lightlevel >= maxlight) { sector.lightlevel = maxlight; direction = -1; }
    }
}

// ============================================================================
// Switches, Animated Flats/Textures & Special Sectors
// ============================================================================
class ButtonTimer {
    LineDef@ line;
    int where = 0; // 0=top, 1=mid, 2=bot
    int btexture = 0;
    int btimer = 0;
}

array<int> g_switchList;
array<ButtonTimer> g_activeButtons;
array<LineDef@> g_scrollLines;

void P_InitSwitchList() {
    g_switchList.resize(0);
    const array<string> pairs = {
        "SW1BRCOM","SW2BRCOM", "SW1BRN1","SW2BRN1", "SW1BRN2","SW2BRN2",
        "SW1BRNGN","SW2BRNGN", "SW1BROWN","SW2BROWN", "SW1COMM","SW2COMM",
        "SW1COMP","SW2COMP", "SW1DIRT","SW2DIRT", "SW1EXIT","SW2EXIT",
        "SW1GRAY","SW2GRAY", "SW1GRAY1","SW2GRAY1", "SW1METAL","SW2METAL",
        "SW1PIPE","SW2PIPE", "SW1SLAD","SW2SLAD", "SW1STARG","SW2STARG",
        "SW1STON1","SW2STON1", "SW1STON2","SW2STON2", "SW1STONE","SW2STONE",
        "SW1STRTN","SW2STRTN", "SW1BLUE","SW2BLUE", "SW1CMT","SW2CMT",
        "SW1GARG","SW2GARG", "SW1GSTON","SW2GSTON", "SW1HOT","SW2HOT",
        "SW1LION","SW2LION", "SW1SATYR","SW2SATYR", "SW1SKIN","SW2SKIN",
        "SW1VINE","SW2VINE", "SW1WOOD","SW2WOOD", "SW1PANEL","SW2PANEL",
        "SW1ROCK","SW2ROCK", "SW1MET2","SW2MET2", "SW1WDMET","SW2WDMET",
        "SW1BRIK","SW2BRIK", "SW1MOD1","SW2MOD1", "SW1ZIM","SW2ZIM",
        "SW1STON6","SW2STON6", "SW1TEK","SW2TEK", "SW1MARB","SW2MARB",
        "SW1SKULL","SW2SKULL"
    };
    for (uint i = 0; i + 1 < pairs.length(); i += 2) {
        int t1 = R_CheckTextureNumForName(pairs[i]);
        int t2 = R_CheckTextureNumForName(pairs[i + 1]);
        if (t1 >= 0 && t2 >= 0) {
            g_switchList.insertLast(t1);
            g_switchList.insertLast(t2);
        }
    }
}

void P_ChangeSwitchTexture(LineDef@ line, bool useAgain) {
    S_StartSound(null, useAgain ? "DSSWTCHN" : "DSSWTCHX");
    if (!useAgain) line.special = 0;
    if (line.sidenum0 < 0) return;
    SideDef@ sd = g_sides[line.sidenum0];
    for (uint i = 0; i < g_switchList.length(); ++i) {
        int other = g_switchList[i ^ 1];
        if (g_switchList[i] == sd.toptexture) {
            int old = sd.toptexture; sd.toptexture = other;
            if (useAgain) { ButtonTimer bt; @bt.line = line; bt.where = 0; bt.btexture = old; bt.btimer = TICRATE; g_activeButtons.insertLast(bt); }
            return;
        } else if (g_switchList[i] == sd.midtexture) {
            int old = sd.midtexture; sd.midtexture = other;
            if (useAgain) { ButtonTimer bt; @bt.line = line; bt.where = 1; bt.btexture = old; bt.btimer = TICRATE; g_activeButtons.insertLast(bt); }
            return;
        } else if (g_switchList[i] == sd.bottomtexture) {
            int old = sd.bottomtexture; sd.bottomtexture = other;
            if (useAgain) { ButtonTimer bt; @bt.line = line; bt.where = 2; bt.btexture = old; bt.btimer = TICRATE; g_activeButtons.insertLast(bt); }
            return;
        }
    }
}

class AnimSeq {
    bool istexture = false;
    int basepic = 0;
    int numpics = 0;
    int speed = 8;
}
array<AnimSeq> g_anims;

void P_InitPicAnims() {
    g_anims.resize(0);
    const array<string> flatAnims = {
        "NUKAGE1","NUKAGE3", "FWATER1","FWATER4", "SWATER1","SWATER4",
        "LAVA1","LAVA4", "BLOOD1","BLOOD3", "RROCK05","RROCK08",
        "SLIME01","SLIME04", "SLIME05","SLIME08", "SLIME09","SLIME12"
    };
    for (uint i = 0; i + 1 < flatAnims.length(); i += 2) {
        int b = -1, e = -1;
        if (g_flatNameMap.get(flatAnims[i], b) && g_flatNameMap.get(flatAnims[i + 1], e) && e > b) {
            AnimSeq a; a.istexture = false; a.basepic = b; a.numpics = e - b + 1; a.speed = 8;
            g_anims.insertLast(a);
        }
    }
    const array<string> texAnims = {
        "BLODGR1","BLODGR4", "SLADRIP1","SLADRIP3", "BLODRIP1","BLODRIP4",
        "FIREWALL","FIREWALA", "GSTFONT1","GSTFONT3", "FIRELAV3","FIRELAVA",
        "FIREMAG1","FIREMAG3", "FIREBLU1","FIREBLU2", "ROCKRED1","ROCKRED3",
        "BFALL1","BFALL4", "SFALL1","SFALL4", "WFALL1","WFALL4", "DBRAIN1","DBRAIN4"
    };
    for (uint i = 0; i + 1 < texAnims.length(); i += 2) {
        int b = R_CheckTextureNumForName(texAnims[i]);
        int e = R_CheckTextureNumForName(texAnims[i + 1]);
        if (b >= 0 && e > b) {
            AnimSeq a; a.istexture = true; a.basepic = b; a.numpics = e - b + 1; a.speed = 8;
            g_anims.insertLast(a);
        }
    }
}

void P_SpawnSpecials() {
    g_activeButtons.resize(0);
    g_scrollLines.resize(0);

    for (uint i = 0; i < g_sectors.length(); ++i) {
        Sector@ sec = g_sectors[i];
        if (sec.special == 2 || sec.special == 3 || sec.special == 4 || sec.special == 12 || sec.special == 13) {
            LightStrobe@ st = LightStrobe();
            @st.sector = sec;
            st.maxlight = sec.lightlevel;
            st.minlight = P_FindMinSurroundingLight(sec, sec.lightlevel);
            if (st.minlight == st.maxlight) st.minlight = 0;
            st.darktime = (sec.special == 2 || sec.special == 4 || sec.special == 13) ? 15 : 35;
            st.brighttime = 5;
            st.count = (P_Random() & 7) + 1;
            P_AddThinker(st);
        } else if (sec.special == 8) {
            LightGlow@ gl = LightGlow();
            @gl.sector = sec;
            gl.maxlight = sec.lightlevel;
            gl.minlight = P_FindMinSurroundingLight(sec, sec.lightlevel);
            P_AddThinker(gl);
        } else if (sec.special == 9) {
            g_totalsecret++;
        }
    }

    for (uint i = 0; i < g_lines.length(); ++i) {
        if (g_lines[i].special == 48) g_scrollLines.insertLast(g_lines[i]);
    }
}

void P_UpdateSpecials() {
    for (uint i = 0; i < g_anims.length(); ++i) {
        int base = g_anims[i].basepic;
        int n = g_anims[i].numpics;
        int offset = (g_leveltime / g_anims[i].speed) % n;
        for (int j = base; j < base + n; ++j) {
            int pic = base + ((j - base + offset) % n);
            if (g_anims[i].istexture) g_texturetranslation[j] = pic;
            else g_flattranslation[j] = pic;
        }
    }

    for (uint i = 0; i < g_scrollLines.length(); ++i) {
        g_sides[g_scrollLines[i].sidenum0].textureoffset += FRACUNIT;
    }

    uint b = 0;
    while (b < g_activeButtons.length()) {
        g_activeButtons[b].btimer--;
        if (g_activeButtons[b].btimer <= 0) {
            SideDef@ sd = g_sides[g_activeButtons[b].line.sidenum0];
            if (g_activeButtons[b].where == 0) sd.toptexture = g_activeButtons[b].btexture;
            else if (g_activeButtons[b].where == 1) sd.midtexture = g_activeButtons[b].btexture;
            else sd.bottomtexture = g_activeButtons[b].btexture;
            g_activeButtons.removeAt(b);
            continue;
        }
        ++b;
    }
}

void P_PlayerInSpecialSector(Player@ player) {
    Sector@ sector = player.mo.subsector.sector;
    if (player.mo.z != sector.floorheight) return;

    if (sector.special == 5) {
        if (player.powers[PW_IRONFEET] == 0 && (g_leveltime & 31) == 0) P_DamageMobj(player.mo, null, null, 10);
    } else if (sector.special == 7) {
        if (player.powers[PW_IRONFEET] == 0 && (g_leveltime & 31) == 0) P_DamageMobj(player.mo, null, null, 5);
    } else if (sector.special == 16 || sector.special == 4) {
        if ((player.powers[PW_IRONFEET] == 0 || P_Random() < 5) && (g_leveltime & 31) == 0) P_DamageMobj(player.mo, null, null, 20);
    } else if (sector.special == 9) {
        player.secretcount++;
        sector.special = 0;
    } else if (sector.special == 11) {
        player.cheats &= ~CF_GODMODE;
        if ((g_leveltime & 31) == 0) P_DamageMobj(player.mo, null, null, 20);
        if (player.health <= 10) G_ExitLevel();
    }
}

// ============================================================================
// Linedef Special Triggers (Cross / Use / Shoot)
// ============================================================================
void P_CrossSpecialLine(LineDef@ line, int side, Mobj@ thing) {
    if (thing.player is null) {
        if (line.special == 39 || line.special == 97 || line.special == 125 || line.special == 126) {
            EV_Teleport(line, side, thing);
        } else if (line.special == 4) {
            EV_DoDoor(line, DOOR_NORMAL);
        } else if (line.special == 10 || line.special == 88) {
            EV_DoPlat(line, PLAT_DOWNWAITUPSTAY);
        }
        return;
    }

    int sp = line.special;
    switch (sp) {
        case 2: EV_DoDoor(line, DOOR_OPEN); line.special = 0; break;
        case 3: EV_DoDoor(line, DOOR_CLOSE); line.special = 0; break;
        case 4: EV_DoDoor(line, DOOR_NORMAL); line.special = 0; break;
        case 5: EV_DoFloor(line, FL_RAISEFLOOR); line.special = 0; break;
        case 6: EV_DoCeiling(line, CEIL_FASTCRUSHANDRAISE); line.special = 0; break;
        case 8: EV_BuildStairs(line, 8 * FRACUNIT, FLOORSPEED / 4); line.special = 0; break;
        case 10: EV_DoPlat(line, PLAT_DOWNWAITUPSTAY); line.special = 0; break;
        case 12: EV_LightTurnOn(line, 0); line.special = 0; break;
        case 13: EV_LightTurnOn(line, 255); line.special = 0; break;
        case 19: EV_DoFloor(line, FL_LOWERFLOOR); line.special = 0; break;
        case 25: EV_DoCeiling(line, CEIL_CRUSHANDRAISE); line.special = 0; break;
        case 35: EV_LightTurnOn(line, 35); line.special = 0; break;
        case 36: EV_DoFloor(line, FL_TURBOLOWER); line.special = 0; break;
        case 37: EV_DoFloor(line, FL_LOWERANDCHANGE); line.special = 0; break;
        case 38: EV_DoFloor(line, FL_LOWERTOLOWEST); line.special = 0; break;
        case 39: EV_Teleport(line, side, thing); line.special = 0; break;
        case 52: G_ExitLevel(); break;
        case 53: EV_DoPlat(line, PLAT_PERPETUALRAISE); line.special = 0; break;
        case 58: EV_DoFloor(line, FL_RAISEFLOOR24); line.special = 0; break;
        case 75: EV_DoDoor(line, DOOR_CLOSE); break;
        case 76: EV_DoDoor(line, DOOR_CLOSE30THENOPEN); break;
        case 79: EV_LightTurnOn(line, 35); break;
        case 80: EV_LightTurnOn(line, 0); break;
        case 81: EV_LightTurnOn(line, 255); break;
        case 82: EV_DoFloor(line, FL_LOWERTOLOWEST); break;
        case 83: EV_DoFloor(line, FL_LOWERFLOOR); break;
        case 86: EV_DoDoor(line, DOOR_OPEN); break;
        case 87: EV_DoPlat(line, PLAT_PERPETUALRAISE); break;
        case 88: EV_DoPlat(line, PLAT_DOWNWAITUPSTAY); break;
        case 90: EV_DoDoor(line, DOOR_NORMAL); break;
        case 91: EV_DoFloor(line, FL_RAISEFLOOR); break;
        case 97: EV_Teleport(line, side, thing); break;
        case 98: EV_DoFloor(line, FL_TURBOLOWER); break;
        case 104: EV_TurnTagLightsOff(line); line.special = 0; break;
        case 105: EV_DoDoor(line, DOOR_BLAZERAISE); break;
        case 106: EV_DoDoor(line, DOOR_BLAZEOPEN); break;
        case 107: EV_DoDoor(line, DOOR_BLAZECLOSE); break;
        case 108: EV_DoDoor(line, DOOR_BLAZERAISE); line.special = 0; break;
        case 109: EV_DoDoor(line, DOOR_BLAZEOPEN); line.special = 0; break;
        case 110: EV_DoDoor(line, DOOR_BLAZECLOSE); line.special = 0; break;
        case 119: EV_DoFloor(line, FL_RAISEFLOORTONEAREST); line.special = 0; break;
        case 120: EV_DoPlat(line, PLAT_BLAZEDWUS); break;
        case 121: EV_DoPlat(line, PLAT_BLAZEDWUS); line.special = 0; break;
        case 124: G_SecretExitLevel(); break;
        case 126: EV_Teleport(line, side, thing); break;
        case 128: EV_DoFloor(line, FL_RAISEFLOORTONEAREST); break;
        case 129: EV_DoFloor(line, FL_RAISEFLOORTURBO); break;
        case 130: EV_DoFloor(line, FL_RAISEFLOORTURBO); line.special = 0; break;
        default: break;
    }
}

bool P_UseSpecialLine(Mobj@ thing, LineDef@ line, int side) {
    if (side != 0) return false;
    int sp = line.special;

    if (thing.player is null) {
        if (sp == 1 || sp == 32 || sp == 33 || sp == 34) {
            if (sp == 1) EV_VerticalDoor(line, thing);
            return sp == 1;
        }
        return false;
    }

    // Manual doors
    if (sp == 1 || sp == 26 || sp == 27 || sp == 28 || sp == 31 || sp == 32 || sp == 33 || sp == 34 || sp == 117 || sp == 118) {
        EV_VerticalDoor(line, thing);
        return true;
    }

    // Switches
    switch (sp) {
        case 7: if (EV_BuildStairs(line, 8 * FRACUNIT, FLOORSPEED / 4)) P_ChangeSwitchTexture(line, false); break;
        case 11: P_ChangeSwitchTexture(line, false); G_ExitLevel(); break;
        case 14: if (EV_DoPlat(line, PLAT_RAISEANDCHANGE, 32)) P_ChangeSwitchTexture(line, false); break;
        case 15: if (EV_DoPlat(line, PLAT_RAISEANDCHANGE, 24)) P_ChangeSwitchTexture(line, false); break;
        case 18: if (EV_DoFloor(line, FL_RAISEFLOORTONEAREST)) P_ChangeSwitchTexture(line, false); break;
        case 20: if (EV_DoPlat(line, PLAT_RAISETONEARESTANDCHANGE)) P_ChangeSwitchTexture(line, false); break;
        case 21: if (EV_DoPlat(line, PLAT_DOWNWAITUPSTAY)) P_ChangeSwitchTexture(line, false); break;
        case 23: if (EV_DoFloor(line, FL_LOWERTOLOWEST)) P_ChangeSwitchTexture(line, false); break;
        case 29: if (EV_DoDoor(line, DOOR_NORMAL)) P_ChangeSwitchTexture(line, false); break;
        case 41: if (EV_DoCeiling(line, CEIL_LOWERTOFLOOR)) P_ChangeSwitchTexture(line, false); break;
        case 42: if (EV_DoDoor(line, DOOR_CLOSE)) P_ChangeSwitchTexture(line, true); break;
        case 45: if (EV_DoFloor(line, FL_LOWERFLOOR)) P_ChangeSwitchTexture(line, true); break;
        case 50: if (EV_DoDoor(line, DOOR_CLOSE)) P_ChangeSwitchTexture(line, false); break;
        case 51: P_ChangeSwitchTexture(line, false); G_SecretExitLevel(); break;
        case 55: if (EV_DoFloor(line, FL_RAISEFLOORCRUSH)) P_ChangeSwitchTexture(line, false); break;
        case 60: if (EV_DoFloor(line, FL_LOWERTOLOWEST)) P_ChangeSwitchTexture(line, true); break;
        case 61: if (EV_DoDoor(line, DOOR_OPEN)) P_ChangeSwitchTexture(line, true); break;
        case 62: if (EV_DoPlat(line, PLAT_DOWNWAITUPSTAY)) P_ChangeSwitchTexture(line, true); break;
        case 63: if (EV_DoDoor(line, DOOR_NORMAL)) P_ChangeSwitchTexture(line, true); break;
        case 64: if (EV_DoFloor(line, FL_RAISEFLOOR)) P_ChangeSwitchTexture(line, true); break;
        case 69: if (EV_DoFloor(line, FL_RAISEFLOORTONEAREST)) P_ChangeSwitchTexture(line, true); break;
        case 70: if (EV_DoFloor(line, FL_TURBOLOWER)) P_ChangeSwitchTexture(line, true); break;
        case 71: if (EV_DoFloor(line, FL_TURBOLOWER)) P_ChangeSwitchTexture(line, false); break;
        case 101: if (EV_DoFloor(line, FL_RAISEFLOOR)) P_ChangeSwitchTexture(line, false); break;
        case 102: if (EV_DoFloor(line, FL_LOWERFLOOR)) P_ChangeSwitchTexture(line, false); break;
        case 103: if (EV_DoDoor(line, DOOR_OPEN)) P_ChangeSwitchTexture(line, false); break;
        case 111: if (EV_DoDoor(line, DOOR_BLAZERAISE)) P_ChangeSwitchTexture(line, false); break;
        case 112: if (EV_DoDoor(line, DOOR_BLAZEOPEN)) P_ChangeSwitchTexture(line, false); break;
        case 113: if (EV_DoDoor(line, DOOR_BLAZECLOSE)) P_ChangeSwitchTexture(line, false); break;
        case 114: if (EV_DoDoor(line, DOOR_BLAZERAISE)) P_ChangeSwitchTexture(line, true); break;
        case 115: if (EV_DoDoor(line, DOOR_BLAZEOPEN)) P_ChangeSwitchTexture(line, true); break;
        case 116: if (EV_DoDoor(line, DOOR_BLAZECLOSE)) P_ChangeSwitchTexture(line, true); break;
        case 122: if (EV_DoPlat(line, PLAT_BLAZEDWUS)) P_ChangeSwitchTexture(line, false); break;
        case 123: if (EV_DoPlat(line, PLAT_BLAZEDWUS)) P_ChangeSwitchTexture(line, true); break;
        case 127: if (EV_BuildStairs(line, 16 * FRACUNIT, FLOORSPEED * 4)) P_ChangeSwitchTexture(line, false); break;
        case 131: if (EV_DoFloor(line, FL_RAISEFLOORTURBO)) P_ChangeSwitchTexture(line, false); break;
        case 132: if (EV_DoFloor(line, FL_RAISEFLOORTURBO)) P_ChangeSwitchTexture(line, true); break;
        case 140: if (EV_DoFloor(line, FL_RAISEFLOOR512)) P_ChangeSwitchTexture(line, false); break;
        default: return false;
    }
    return true;
}

void P_ShootSpecialLine(Mobj@ thing, LineDef@ line) {
    if (thing.player is null && line.special != 46) return;
    if (line.special == 24) { EV_DoFloor(line, FL_RAISEFLOOR); P_ChangeSwitchTexture(line, false); }
    else if (line.special == 46) { EV_DoDoor(line, DOOR_OPEN); P_ChangeSwitchTexture(line, true); }
    else if (line.special == 47) { EV_DoPlat(line, PLAT_RAISETONEARESTANDCHANGE); P_ChangeSwitchTexture(line, false); }
}
