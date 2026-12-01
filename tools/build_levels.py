#!/usr/bin/env python3
"""Builds the story stages (levels/01..07) and their bot plans (tests/plans.json).

Every stage is laid out here by hand from axis-aligned road blocks so gaps and
pads are exact. Coordinates are plane units; stages climb upward (y shrinks).
Handy numbers (see scripts/tuning.gd): the kart is 12 x 8 u, a hop lasts 0.33 s,
so it covers about 59 u at top speed (180 u/s), 80 u off a boost strip and
less if you slow down. Braking in the air shortens a hop by up to ~13 u.

Run from the repo root:  python3 tools/build_levels.py [stage-prefix]
then verify:             godot --headless --path . -s tests/bot_run.gd -- robust=1 write=1
"""
import json
import math
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def R(x0, y0, x1, y1, style=None, **kw):
    """Axis-aligned rectangle from its bounds."""
    d = {"type": "rect", "x": (x0 + x1) / 2, "y": (y0 + y1) / 2, "w": abs(x1 - x0), "h": abs(y1 - y0), "angle": 0}
    if style:
        d["style"] = style
    d.update(kw)
    return d


def D(x0, y0, x1, y1, wid, style=None, **kw):
    """A straight road from (x0, y0) to (x1, y1), any angle, `wid` wide."""
    import math
    dx, dy = x1 - x0, y1 - y0
    d = {"type": "rect", "x": (x0 + x1) / 2, "y": (y0 + y1) / 2, "w": math.hypot(dx, dy), "h": wid,
         "angle": round(math.degrees(math.atan2(dy, dx)), 3)}
    if style:
        d["style"] = style
    d.update(kw)
    return d


def flag(x, y, w=48):
    return {"type": "rect", "x": x, "y": y, "w": 20, "h": w, "angle": -90, "style": "flag"}


def prompt(x, y, text, r=45):
    return {"x": x, "y": y, "r": r, "text": text}


def stage(sid, name, theme, start, pieces, finish, plan, cones=(), prompts=(), spikes=(), sweepers=(),
          boosts=(), targets=None, extra=None):
    lv = {"version": 1, "id": sid, "name": name, "theme": theme,
          "start": {"x": start[0], "y": start[1], "angle": start[2] if len(start) > 2 else -90},
          "pieces": list(pieces), "spikes": list(spikes), "sweepers": list(sweepers),
          "cones": [list(c) for c in cones], "boosts": list(boosts), "prompts": list(prompts),
          "finish": finish}
    if targets:
        lv["targets"] = targets
    if extra:
        lv.update(extra)
    return sid, lv, plan


def go(x, y, **kw):
    d = {"go": [x, y]}
    d.update(kw)
    return d


def hop(x, y, **kw):
    d = {"go": [x, y], "hop": True}
    d.update(kw)
    return d


S2 = 0.70710678
DIRS = {"U": (0, -1), "D": (0, 1), "L": (-1, 0), "R": (1, 0),
        "UL": (-S2, -S2), "UR": (S2, -S2), "DL": (-S2, S2), "DR": (S2, S2)}


class Course:
    """Lays a road like a turtle: straight blocks, gaps to hop and square turn pads,
    writing the bot plan as it goes. `p` is the centre of the current road end."""

    def __init__(self, x, y, d="U", w=50, style=None):
        self.p = (x, y)
        self.d = d
        self.w = w
        self.style = style
        self.pieces, self.plan, self.spikes, self.cones, self.boosts = [], [], [], [], []

    def _u(self):
        return DIRS[self.d]

    def at(self, dist, side=0.0, d=None):
        ux, uy = DIRS[d or self.d]
        return (round(self.p[0] + ux * dist - uy * side, 1), round(self.p[1] + uy * dist + ux * side, 1))

    def road(self, length, speed=None, style=None, w=None, crumble=None, go=True, cone=None):
        a = self.p
        b = self.at(length)
        pc = D(a[0], a[1], b[0], b[1], w or self.w, style or self.style)
        if crumble:
            pc["crumble"] = crumble
        self.pieces.append(pc)
        if go and length > 30:
            kw = {"speed": speed} if speed else {}
            g = self.at(length - min(length / 2, 25))
            self.plan.append({"go": list(g), **kw})
        if cone is not None:
            self.cones.append(self.at(length * cone))
        self.p = b
        return self

    def gap(self, length, land=14, speed=None, early=3, **hopkw):
        """A gap to hop: the bot hops `early` u before the edge, at the speed that lands it
        `land` u into the next block (or at `speed`)."""
        h = self.at(-early)
        if speed is None:
            speed = (early + length + land) / 0.33
        kw = {"speed": round(speed)} if speed < 179 else {}
        kw.update(hopkw)
        import math
        kw["dir"] = round(math.degrees(math.atan2(self._u()[1], self._u()[0])), 1)
        self.plan.append({"go": list(h), "hop": True, **kw})
        self.p = self.at(length)
        return self

    def turn(self, nd, size=None, speed=40, style=None, crumble=None, spikes=0, cone=False):
        """A square pad straight ahead; the kart turns on it to face `nd`.
        `spikes` puts a spike strip that deep beyond the pad (punishes overshooting)."""
        s = size or self.w
        c = self.at(s / 2)
        a, b = self.at(0), self.at(s)
        pc = D(a[0], a[1], b[0], b[1], s, style or self.style)
        if crumble:
            pc["crumble"] = crumble
        self.pieces.append(pc)
        if spikes:
            e = self.at(s + spikes)
            self.spikes.append(D(b[0], b[1], e[0], e[1], s))
        if cone:
            self.cones.append(c)
        self.plan.append({"slow": speed})
        self.plan.append({"go": [round(c[0] - DIRS[self.d][0] * 10, 1), round(c[1] - DIRS[self.d][1] * 10, 1)], "speed": speed, "r": 6})
        self.d = nd
        self.p = (c[0], c[1])
        self.p = self.at(s / 2)
        self.plan.append({"face": round(math.degrees(math.atan2(self._u()[1], self._u()[0])), 1), "speed": speed})
        return self

    def arc(self, side, deg, radius, gaps=(), speed=None, style=None, cone_at=()):
        """A curved road turning `side` ("L"/"R") through `deg` degrees (a multiple of 90)
        on a centreline of `radius`. `gaps` are (start_deg, gap_deg) cut-outs to hop,
        measured from the start of the arc; `cone_at` puts cones at those degrees."""
        ux, uy = self._u()
        sgn = 1 if side == "R" else -1
        # centre is to the turning side of the current end
        nx, ny = (-uy * sgn, ux * sgn)
        cx, cy = self.p[0] + nx * radius, self.p[1] + ny * radius
        a0 = math.atan2(self.p[1] - cy, self.p[0] - cx)
        hw = self.w / 2

        def pt(t, r):
            a = a0 + sgn * math.radians(t)
            return (round(cx + math.cos(a) * r, 1), round(cy + math.sin(a) * r, 1))

        def head(t):
            return round(math.degrees(math.atan2(uy, ux)) + sgn * t, 1)

        spans, t = [], 0.0
        for gs, gl in sorted(gaps):
            spans.append((t, gs))
            t = gs + gl
        spans.append((t, deg))
        for s0, s1 in spans:
            n = max(2, int((s1 - s0) / 6) + 1)
            outer = [pt(s0 + (s1 - s0) * k / (n - 1), radius + hw) for k in range(n)]
            inner = [pt(s0 + (s1 - s0) * k / (n - 1), radius - hw) for k in range(n)]
            inner.reverse()
            pc = {"type": "poly", "points": [list(q) for q in outer + inner]}
            if style or self.style:
                pc["style"] = style or self.style
            self.pieces.append(pc)
        kw = {"speed": speed} if speed else {}
        for s0, s1 in spans:
            k = s0 + 15
            while k < s1 - 4:
                self.plan.append({"go": list(pt(k, radius)), **kw})
                k += 15
            if s1 < deg:
                h = pt(s1 - 2, radius)
                hopkw = dict(kw)
                # aim along the chord to the far side of the gap, as a player would
                travel = (speed or 180) * 0.33
                hopkw["dir"] = head(s1 - 2 + math.degrees(travel / radius) / 4)
                self.plan.append({"go": list(h), "hop": True, **hopkw})
        for t in cone_at:
            self.cones.append(pt(t, radius))
        self.p = pt(deg, radius)
        # new direction
        nd = (round(math.cos(math.radians(head(deg))), 3), round(math.sin(math.radians(head(deg))), 3))
        for k, v in DIRS.items():
            if abs(v[0] - nd[0]) < 0.01 and abs(v[1] - nd[1]) < 0.01:
                self.d = k
        return self

    def go(self, x, y, **kw):
        self.plan.append({"go": [x, y], **kw})
        return self


STAGES = []

# ---------------------------------------------------------------------------
# 1  Last Lap: the kart track tutorial. Drive, steer, one hop, a diagonal, one more hop.
STAGES.append(stage(
    "01_last_lap", "Last Lap", "kart", (240, 910),
    [
        R(210, 700, 270, 950, "track"),
        R(210, 520, 270, 668, "track"),
        D(240, 545, 390, 395, 60, "track"),
        R(360, 196, 420, 420, "track"),
        R(345, 40, 435, 162, "apron"),
    ],
    flag(390, 80, 76),
    [go(240, 760), hop(240, 712), go(240, 570, speed=130), go(380, 420, speed=130), go(390, 330), go(390, 260), hop(390, 205), go(390, 80)],
    cones=[(240, 600), (315, 470), (390, 300)],
    prompts=[
        prompt(240, 900, "Hold W (RT) to drive.  Steer with A / D (stick).", 40),
        prompt(240, 780, "Tap SPACE (A) to hop the gap. The marker shows where you'll land.", 60),
        prompt(240, 580, "Steer onto the diagonal. Let go and the kart runs straight.", 50),
        prompt(390, 260, "Hop as late as you dare: the closer to the edge, the further you land.", 55),
    ],
))

# ---------------------------------------------------------------------------
# 2  Broken Bend: a rhythm of hops, then a short hop onto a pad with spikes beyond it,
#    a slow turn, and a hop along a diagonal.
STAGES.append(stage(
    "02_broken_bend", "Broken Bend", "suburb", (240, 1010),
    [
        R(210, 860, 270, 1050),
        R(210, 720, 270, 830),
        R(210, 600, 270, 690),
        R(210, 510, 270, 570),
        R(200, 440, 290, 496),            # landing pad: spikes beyond, exit right
        R(290, 440, 440, 490),
        R(390, 300, 440, 490),
        D(415, 325, 330, 240, 50),
        D(308, 218, 210, 120, 50),        # 30 u gap along the diagonal
        R(120, 40, 250, 150, "apron"),
    ],
    flag(150, 80, 76),
    [go(240, 900), hop(240, 866), go(240, 760), hop(240, 728), go(240, 640), hop(240, 608),
     go(240, 550, speed=80), hop(240, 513, speed=80),
     go(240, 478, speed=50, r=4), go(330, 468, speed=60), go(415, 420, speed=110), go(415, 330, speed=120), go(330, 240),
     hop(330, 240), go(225, 135), go(150, 90)],
    cones=[(240, 775), (240, 645), (245, 465), (415, 380), (370, 280), (260, 170)],
    spikes=[R(200, 415, 290, 440)],
    prompts=[
        prompt(240, 990, "Keep it rolling: hop each gap as you reach it.", 40),
        prompt(240, 560, "Spikes past that pad! Brake (S) for a short hop, and only go when the marker is green.", 50),
        prompt(415, 340, "Line up on the diagonal, then hop the gap.", 40),
    ],
))

# ---------------------------------------------------------------------------

# 3  Switchback: technical. Square pads, short hops, 90-degree turns on the pads and
#    spikes past the turn pads, so speed has to be just right.
c = Course(240, 1070, "U", w=54)
c.road(120, cone=0.5).gap(14)
c.turn("R", spikes=20, cone=True).gap(14, land=30)
c.road(60).gap(16)
c.turn("U", spikes=20).gap(16)
c.turn("L", spikes=20, cone=True).gap(16, land=30)
c.road(90, cone=0.5).gap(16)
c.turn("U", spikes=20).gap(18, land=30)
c.road(50).gap(18)
c.turn("R", spikes=20, cone=True).gap(16, land=30)
c.road(60).gap(16)
c.turn("U", spikes=20).gap(20, land=30)
c.road(80, cone=0.4)
fx, fy = c.at(-25)
STAGES.append(stage(
    "03_switchback", "Switchback", "suburb", (240, 1040), c.pieces, flag(fx, fy, 46),
    c.plan + [{"go": [fx, fy]}], cones=c.cones, spikes=c.spikes,
    prompts=[prompt(240, 1030, "Brake before each turn pad. Too fast and you'll slide into the spikes.", 40)],
))

# 4  Half Donut: speed. Long run-ups, gaps that need full speed and a late hop,
#    and a big half-ring with gaps cut into it.
c = Course(66, 1110, "U", w=50)
c.road(280, cone=0.6).gap(40, land=20)
c.road(90).gap(48, land=12)
c.road(70)
c.arc("R", 90, 100, cone_at=(45,))
c.road(50).gap(26, land=20)
c.road(20)
c.w = 60
c.arc("L", 180, 125, gaps=((40, 12), (120, 12)), speed=150, cone_at=(20, 80, 160))
c.w = 50
c.road(60).gap(44, land=14)
c.road(40)
c.arc("R", 90, 70, speed=120)
c.road(60, cone=0.5).gap(50, land=8)
c.road(70)
fx, fy = c.at(-30)
STAGES.append(stage(
    "04_half_donut", "Half Donut", "roundabout", (66, 1080), c.pieces, flag(fx, fy, 50),
    c.plan + [{"go": [fx, fy]}], cones=c.cones,
    prompts=[prompt(66, 1060, "Speed gaps: stay flat out and hop right at the edge.", 40)],
))

# 5  Road Crew: speed with hazards. A boost-strip speed gap, sweepers crossing the road,
#    and full-speed rhythm hops at the top.
c = Course(110, 1160, "U", w=50, style=None)
c.road(220)
b0, b1 = c.at(-80), c.at(-40)
c.boosts.append(D(b0[0], b0[1], b1[0], b1[1], 44))
c.gap(70, land=8)
c.road(150, cone=0.7)
sw1 = c.at(-75)
c.turn("R", size=56).road(110, cone=0.5).gap(36, land=16)
c.road(50)
c.turn("U", size=56).road(170)
sw2 = c.at(-70)
c.gap(48, land=10).road(36, cone=0.5).gap(48, land=10).road(36).gap(48, land=10)
c.road(80)
fx, fy = c.at(-30)
STAGES.append(stage(
    "05_road_crew", "Road Crew", "roadworks", (110, 1130), c.pieces, flag(fx, fy, 50),
    c.plan + [{"go": [fx, fy]}], cones=c.cones, boosts=c.boosts,
    sweepers=[
        {"path": [[sw1[0] - 34, sw1[1]], [sw1[0] + 34, sw1[1]]], "speed": 45, "phase": 0.4, "loop": False},
        {"path": [[sw2[0] - 34, sw2[1]], [sw2[0] + 34, sw2[1]]], "speed": 55, "phase": 0.3, "loop": False},
    ],
    prompts=[
        prompt(110, 1130, "Speed gap! Hit the boost strip, then hop: the marker turns green when you're fast enough.", 45),
        prompt(sw1[0], sw1[1] + 60, "Sweeper! Time your run past it, or hop clean over it.", 40),
    ],
))

# 6  Emergency Stop: everything together. Boost gap, crumbling rhythm pads, technical
#    turn pads with spikes, a sweeper, and a final hop onto the machine's red button.
c = Course(250, 1190, "U", w=50, style="pad")
c.road(170)
b0, b1 = c.at(-80), c.at(-40)
c.boosts.append(D(b0[0], b0[1], b1[0], b1[1], 44))
c.gap(66, land=10)
c.road(60).gap(40, land=12)
c.road(40, crumble=0.5, cone=0.5).gap(40, land=12)
c.road(40, crumble=0.5, cone=0.5).gap(40, land=14)
c.road(60)
c.turn("L", spikes=20, cone=True).gap(16)
c.turn("U", spikes=20).gap(16, land=30)
c.road(110, cone=0.3)
sw = c.at(-50)
c.gap(44, land=14).road(40)
c.turn("R", spikes=20, cone=True).gap(18)
c.turn("U", spikes=20).gap(18, land=30)
c.road(70)
c.gap(30, land=24)
bx, by = c.at(24)
c.pieces.append({"type": "disc", "x": bx, "y": by, "r": 30, "style": "button"})
c.plan.append({"go": [bx, by], "r": 4})
STAGES.append(stage(
    "06_emergency_stop", "Emergency Stop", "machine", (250, 1160), c.pieces,
    {"type": "disc", "x": bx, "y": by, "r": 17, "style": "button"},
    c.plan, cones=c.cones, boosts=c.boosts, spikes=c.spikes,
    sweepers=[{"path": [[sw[0] - 34, sw[1]], [sw[0] + 34, sw[1]]], "speed": 50, "phase": 0.35, "loop": False}],
    extra={"decor": "machine", "decor_at": [bx, by - 40]},
))

# 7  Detour (bonus): boost gap, crumbling road and a swinging sweeper arm to time.
c = Course(370, 1000, "U", w=50)
c.road(150)
b0, b1 = c.at(-80), c.at(-40)
c.boosts.append(D(b0[0], b0[1], b1[0], b1[1], 44))
c.gap(70, land=10)
c.road(70, crumble=0.6, cone=0.5).gap(40, land=14)
c.road(30)
c.turn("L", size=56).road(150, cone=0.8)
hub = c.at(-90, side=-34)
c.gap(40, land=14).road(40)
c.turn("U", size=56).road(110, crumble=0.7, cone=0.5).gap(44, land=14)
c.road(80)
fx, fy = c.at(-30)
STAGES.append(stage(
    "07_detour", "Detour", "roadworks", (370, 970), c.pieces, flag(fx, fy, 50),
    c.plan + [{"go": [fx, fy]}], cones=c.cones, boosts=c.boosts,
    sweepers=[{"type": "arm", "x": hub[0], "y": hub[1], "len": 52, "speed": -90, "phase": 0.0}],
    prompts=[prompt(370, 970, "Bonus! Boost strips, crumbling road and a swinging sweeper arm.", 40)],
))


# Medal times (gold, silver, bronze) from the bot's line: gold matches the bot, which drives
# carefully, so a tidy human run beats it. Re-set these after changing a stage.
BOT_TIMES = {"01_last_lap": 5.68, "02_broken_bend": 8.83, "03_switchback": 10.60, "04_half_donut": 9.82,
             "05_road_crew": 8.47, "06_emergency_stop": 9.83, "07_detour": 6.45}


def write():
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    plans_path = os.path.join(ROOT, "tests", "plans.json")
    plans = json.load(open(plans_path))
    for sid, lv, plan in STAGES:
        if only and not sid.startswith(only):
            continue
        if sid in BOT_TIMES and "targets" not in lv:
            t = BOT_TIMES[sid]
            lv["targets"] = [round(t + 0.05, 1), round(t * 1.15, 1), round(t * 1.4, 1)]
        path = os.path.join(ROOT, "levels", sid + ".json")
        old = json.load(open(path)) if os.path.exists(path) else {}
        for k in ("decor", "decor_at"):
            if k in old and k not in lv:
                lv[k] = old[k]
        json.dump(lv, open(path, "w"), indent=1)
        plans[sid] = {"main": plan}
        print("wrote", sid)
    json.dump(plans, open(plans_path, "w"), indent=1)


if __name__ == "__main__":
    write()
