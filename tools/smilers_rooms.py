#!/usr/bin/env python3
"""Builds the hidden places under the faraway trees of Night Smilers.

Writes mods-src/NightSmilers/Scripts/rooms.lua and art/rooms.png.
    python3 tools/smilers_rooms.py [preview.png]
A room starts at the spot where you land: (0, 0, 0) is the floor below the shaft. Units are cm.
"""
import math, sys
preview = sys.argv[1] if len(sys.argv) > 1 else None
sys.argv = sys.argv[:1]
import numpy as np
from PIL import Image
import smilers_art as art
from smilers_art import fbm, mix, rgb, step, ROOT, UPSCALE

WIDTH = art.WIDTH
atlas = art.Atlas()
SHAFT, HALF = 900, 110            # how high the shaft is, and half its width
PIT, HOLE = 700, 85

def finish(color):   # like the figures, but finer in the dark
    h, w = color.shape[:2]
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - .5
    color = np.clip(np.round((color + np.tile(bayer, (h // 4 + 1, w // 4 + 1))[:h, :w, None] * 2.5) / 3) * 3, 0, 255)
    return np.dstack([color, np.full((h, w), 255.0)]).astype(np.uint8)

class Room:
    def __init__(self, high, lights, ambient, dark=(0, 0, 0)):
        self.high, self.lights, self.ambient, self.panels, self.solids, self.loot, self.marks = high, lights, ambient, [], [], [], {}
        self.hole = None

    def panel(self, corner, right, down, paint, px=4.0, light=True, glow=0):
        """A flat piece: corner is its top left seen from the room, right and down are its edges."""
        c, r, d = (np.array(v, float) for v in (corner, right, down))
        W, H = max(2, round(np.linalg.norm(r) / px)), max(2, round(np.linalg.norm(d) / px))
        v, u = np.meshgrid((np.arange(H) + .5) / H, (np.arange(W) + .5) / W, indexing="ij")
        g = art.Face(); g.u, g.v, g.W, g.H, g.cm = u, v, W, H, px
        g.p = c + u[..., None] * r + v[..., None] * d
        g.a, g.b = u * np.linalg.norm(r), v * np.linalg.norm(d)
        g.wide, g.tall = np.linalg.norm(r), np.linalg.norm(d)
        n = np.cross(d, r); n /= np.linalg.norm(n)       # toward the room
        color = paint(g)
        if light:
            total = np.ones((H, W, 3)) * np.array(self.ambient)
            for place, tone, power in self.lights:
                to = np.array(place, float) - g.p; dist = np.linalg.norm(to, axis=-1)
                facing = np.clip((to @ n) / (dist + 1e-6), 0, 1) * .85 + .15
                total += np.array(tone, float) * (power * facing / (1 + (dist / 170) ** 2))[..., None]
            edge = np.minimum(np.minimum(g.a, g.wide - g.a), np.minimum(g.b, g.tall - g.b))
            total *= (1 - .45 * np.exp(-edge / 16))[..., None] if min(g.wide, g.tall) > 90 else 1
            color = color * total
        self.panels.append((np.array([[c, c + r], [c + d, c + r + d]]), atlas.add(finish(np.clip(color * 1.55 + glow, 0, 255)))))

    def solid(self, x0, y0, z0, x1, y1, z1): self.solids.append(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, abs(x1 - x0) / 2, abs(y1 - y0) / 2, abs(z1 - z0) / 2))

    def box(self, x0, y0, z0, x1, y1, z1, paint, px=3.0, solid=True, sides="xXyYT", glow=0, front=None):
        """A piece of furniture. sides: x and y are the low ends, X and Y the high ends, T top, B bottom."""
        f = lambda s: (front or {}).get(s, paint)
        if "X" in sides: self.panel((x1, y1, z1), (0, y0 - y1, 0), (0, 0, z0 - z1), f("X"), px, glow=glow)
        if "x" in sides: self.panel((x0, y0, z1), (0, y1 - y0, 0), (0, 0, z0 - z1), f("x"), px, glow=glow)
        if "Y" in sides: self.panel((x0, y1, z1), (x1 - x0, 0, 0), (0, 0, z0 - z1), f("Y"), px, glow=glow)
        if "y" in sides: self.panel((x1, y0, z1), (x0 - x1, 0, 0), (0, 0, z0 - z1), f("y"), px, glow=glow)
        if "T" in sides: self.panel((x0, y1, z1), (0, y0 - y1, 0), (x1 - x0, 0, 0), f("T"), px, glow=glow)
        if "B" in sides: self.panel((x0, y0, z0), (0, y1 - y0, 0), (x1 - x0, 0, 0), f("B"), px, glow=glow)
        if solid: self.solid(x0, y0, z0, x1, y1, z1)

    def flat(self, x0, y0, x1, y1, z, paint, up, hole=None, px=4.0):
        """A floor (up) or a ceiling, with a square hole when there is one: (x, y, half)."""
        parts = [(x0, y0, x1, y1)]
        if hole:
            hx, hy, h = hole
            parts = [(x0, y0, hx - h, y1), (hx + h, y0, x1, y1), (hx - h, y0, hx + h, hy - h), (hx - h, hy + h, hx + h, y1)]
        for a, b, c, d in parts:
            if c - a < 1 or d - b < 1: continue
            if up: self.panel((a, d, z), (0, b - d, 0), (c - a, 0, 0), paint, px); self.solid(a, b, z - 30, c, d, z)
            else: self.panel((a, b, z), (0, d - b, 0), (c - a, 0, 0), paint, px); self.solid(a, b, z, c, d, z + 30)

    def wall(self, side, at, a, b, paint, low=0, high=None, door=None, px=4.0):
        """side: which way the wall lies seen from the room: x, X, y or Y. a to b is its length, door = (from, to, height)."""
        high = self.high if high is None else high
        pieces = [(a, b, low, high)]
        if door: d0, d1, dh = door; pieces = [(a, d0, low, high), (d1, b, low, high), (d0, d1, low + dh, high)]
        for p, q, z0, z1 in pieces:
            if q - p < 1 or z1 - z0 < 1: continue
            if side == "X": self.panel((at, p, z1), (0, q - p, 0), (0, 0, z0 - z1), paint, px); self.solid(at, p, z0, at + 20, q, z1)
            if side == "x": self.panel((at, q, z1), (0, p - q, 0), (0, 0, z0 - z1), paint, px); self.solid(at - 20, p, z0, at, q, z1)
            if side == "Y": self.panel((q, at, z1), (p - q, 0, 0), (0, 0, z0 - z1), paint, px); self.solid(p, at, z0, q, at + 20, z1)
            if side == "y": self.panel((p, at, z1), (q - p, 0, 0), (0, 0, z0 - z1), paint, px); self.solid(p, at - 20, z0, q, at, z1)

    def tunnel(self, x, y, half, z0, z1, paint, cap, solid=True):
        """Four walls going straight up or down: the shaft you fall through, and the pit that leads out."""
        for side, at, a, b in (("X", x + half, y - half, y + half), ("x", x - half, y - half, y + half), ("Y", y + half, x - half, x + half), ("y", y - half, x - half, x + half)):
            self.wall(side, at, a, b, paint, z0, z1, px=7.0)
        z = z1 if cap == "top" else z0
        self.flat(x - half, y - half, x + half, y + half, z, lambda g: np.zeros((g.H, g.W, 3)) + 4, cap != "top", px=20)

    def way_in(self, paint): self.tunnel(0, 0, HALF, self.high, self.high + SHAFT, paint, "top")
    def way_out(self, x, y, paint):
        self.hole = (x, y, HOLE)
        def fade(g): return paint(g) * np.clip(1 - g.b / 260, 0, 1)[..., None] ** 1.5
        self.tunnel(x, y, HOLE, -PIT, 0, fade, "bottom")

# --- materials ---------------------------------------------------------------------------------------------
def earth(g):
    n, big = fbm(g.p, .06, 1), fbm(g.p, .015, 2)
    c = mix(rgb(58, 42, 30), rgb(112, 84, 58), n) * (.6 + .7 * big)[..., None]
    stones = step(.70, .76, fbm(g.p, .09, 5, 2)); c = mix(c, rgb(120, 112, 100) * (.6 + .5 * n)[..., None], stones * .8)
    root = np.abs(((g.a * .010 + (fbm(g.p, .012, 7) - .5) * 5) % 1) - .5) * 2
    return mix(c, rgb(140, 108, 74) * (.5 + .7 * fbm(g.p, .2, 8))[..., None], step(.09, .03, root))
def leaves_floor(base):
    def paint(g):
        c = base(g)
        near = np.hypot(g.p[..., 0], g.p[..., 1])
        k = step(190, 60, near + (fbm(g.p, .05, 9) - .5) * 160)
        leaf = fbm(g.p, .16, 10, 2); tone = mix(rgb(60, 66, 34), rgb(140, 104, 48), step(.35, .65, fbm(g.p, .07, 11, 2)))
        return mix(c, tone * (.35 + 1.1 * leaf)[..., None], k)
    return paint
def planks(tone=(104, 76, 50), wide=16, along="b", seed=0, worn=.5):
    def paint(g):
        a, b = (g.a, g.b) if along == "b" else (g.b, g.a)
        i = np.floor(a / wide)
        shade = art.LATTICE[(i.astype(int) + seed) % 32, 3, 5]
        grain = fbm(np.stack([a * .5, b * .02, i * 3.1], -1), 1, seed + 1)
        c = rgb(*tone) * (.55 + .35 * shade + .5 * grain)[..., None]
        gap = np.minimum(a % wide, wide - a % wide)
        end = np.abs((b + shade * 300) % 190 - 95)
        c = np.where(((gap < g.cm * .5) | (end < g.cm * .5))[..., None], c * .25, c)
        return mix(c, c * .4, step(.5, .8, fbm(g.p, .02, seed + 3)) * worn)
    return paint
def bricks(tone=(112, 66, 50), h=11, w=25, seed=0):
    def paint(g):
        row = np.floor(g.b / h); a = g.a + (row % 2) * w / 2; col = np.floor(a / w)
        s = art.LATTICE[col.astype(int) % 32, row.astype(int) % 32, seed % 32]
        c = rgb(*tone) * (.5 + .55 * s + .4 * (fbm(g.p, .15, seed) - .3))[..., None]
        joint = (g.b % h < g.cm * .8) | (a % w < g.cm * .8)
        c = np.where(joint[..., None], rgb(58, 52, 46) * (.6 + .5 * fbm(g.p, .2, 3))[..., None], c)
        return mix(c, c * .3, step(.5, .75, fbm(g.p, .012, seed + 4)) * .7)
    return paint
def wallpaper(g):
    a, b = (g.a % 34) - 17, (g.b % 40) - 20
    c = np.zeros((g.H, g.W, 3)) + rgb(108, 104, 74)
    c = np.where((np.abs(a) > 14.5)[..., None], rgb(126, 112, 76), c)
    flower = (np.hypot(a, b * .8) < 6.5); petal = (np.hypot(a, b * .8) < 11) & (np.cos(np.arctan2(b, a) * 6) > .1)
    c = np.where(petal[..., None], rgb(136, 90, 66), c); c = np.where(flower[..., None], rgb(150, 124, 78), c)
    c = np.where((g.b > g.tall - 13)[..., None], rgb(64, 44, 30), c)
    c = c * (.75 + .4 * fbm(g.p, .03, 13))[..., None]
    damp = step(.55, .8, fbm(np.stack([g.a * .02, g.b * .008, g.a * 0 + 3], -1), 1, 14))
    return mix(c, rgb(52, 46, 32), damp * .7)
def parquet(g):
    i, j = np.floor(g.a / 40), np.floor(g.b / 40)
    t = np.where((i + j) % 2 == 0, g.a % 40, g.b % 40)
    k = np.floor(t / 10); s = art.LATTICE[(i * 5 + k).astype(int) % 32, (j * 3).astype(int) % 32, 9]
    c = rgb(118, 80, 48) * (.6 + .4 * s + .3 * (fbm(g.p, .2, 15) - .3))[..., None]
    c = np.where((t % 10 < g.cm * .45)[..., None], c * .4, c)
    return mix(c, c * .45, step(.55, .8, fbm(g.p, .02, 16)) * .6)
def tiles(tone=(148, 158, 146), size=20, dirt=.7, seed=0, two=None):
    def paint(g):
        i, j = np.floor(g.a / size), np.floor(g.b / size); s = art.LATTICE[i.astype(int) % 32, j.astype(int) % 32, (seed + 2) % 32]
        c = np.zeros((g.H, g.W, 3)) + rgb(*tone)
        if two is not None: c = np.where(((i + j) % 2 == 0)[..., None], rgb(*two), c)
        c = c * (.78 + .25 * s)[..., None]
        gone = s > .93; c = np.where(gone[..., None], rgb(84, 78, 68) * (.6 + .6 * fbm(g.p, .15, seed))[..., None], c)
        c = np.where(((g.a % size < g.cm * .6) | (g.b % size < g.cm * .6))[..., None], c * .45, c)
        run = step(.5, .8, fbm(np.stack([g.a * .05, g.b * .006, g.a * 0 + seed], -1), 1, seed + 17))
        return mix(c, rgb(70, 50, 30), run * dirt * .7)
    return paint
def half_painted(low, high, at=130):   # the green lower half of every old hospital
    def paint(g):
        z = g.p[..., 2]
        plaster = (.72 + .5 * (fbm(g.p, .03, 19) - .3) + .2 * (fbm(g.p, .3, 20) - .5))[..., None]
        c = np.where((z < at)[..., None], rgb(*low), rgb(*high)) * plaster
        c = np.where((np.abs(z - at) < 2)[..., None], rgb(60, 40, 30), c)
        off = step(.60, .66, fbm(g.p, .022, 21)); c = mix(c, rgb(112, 98, 80) * plaster, off)
        return mix(c, c * .35, step(60, 0, z) * .5 + step(.55, .8, fbm(np.stack([g.a * .03, g.b * .006, g.a * 0], -1), 1, 22)) * .5)
    return paint
def plaster(tone=(128, 120, 104)):
    return lambda g: mix(rgb(*tone) * (.6 + .6 * fbm(g.p, .02, 23))[..., None], rgb(50, 44, 36), step(.6, .8, fbm(g.p, .04, 24)) * .7)
def plain(tone, rough=.4, seed=25): return lambda g: rgb(*tone) * (1 - rough / 2 + rough * fbm(g.p, .2, seed))[..., None]
def wood(tone=(92, 62, 40), seed=27): return lambda g: rgb(*tone) * (.5 + .9 * fbm(np.stack([g.a * .25, g.b * .03, g.a * 0 + seed], -1), 1, seed))[..., None]
def carpet(g):   # hangs on the wall, of course
    u, v = np.abs(g.u - .5) * 2, np.abs(g.v - .5) * 2
    c = np.zeros((g.H, g.W, 3)) + rgb(112, 26, 24)
    d = u * 1.2 + v
    for a, tone in ((1.75, (38, 34, 52)), (1.35, (150, 116, 70)), (1.2, (96, 22, 22)), (.8, (40, 40, 60)), (.62, (152, 120, 74)), (.5, (112, 26, 24)), (.22, (150, 120, 76))): c = np.where((d < a)[..., None], rgb(*tone), c)
    c = np.where(((u > .88) | (v > .84))[..., None], rgb(42, 34, 48), c); c = np.where((((u > .93) | (v > .91)) & ((np.floor(g.a / 6) + np.floor(g.b / 6)) % 2 == 0))[..., None], rgb(150, 116, 70), c)
    return c * (.65 + .6 * fbm(g.p, .4, 29, 2))[..., None]
def grin(g, x, y, w, h, tone=(24, 10, 8), teeth=(196, 182, 142), eyes=True):
    """A scratched or painted smile around (x, y) on a wall. Returns the paint and where it goes."""
    dx, dy = g.a - x, g.b - y
    t = np.clip(np.abs(dx) / (w / 2), 0, 2)
    mid = -h * .9 * t ** 2 + h * .35; half = h * .42 * np.clip(1 - t ** 3, 0, 1) ** .6
    inside = (np.abs(dy - mid) < half) & (t < 1)
    gap = (np.abs(((dx + w) % (w / 9)) - w / 18) < g.cm * .5) | (np.abs(dy - mid) < g.cm * .5)
    c = np.zeros((g.H, g.W, 3)) + np.where((gap | (np.abs(dy - mid) > half - g.cm * .7))[..., None], rgb(*tone), rgb(*teeth))
    if eyes:
        for s in (-1, 1):
            e = np.hypot(dx - s * w * .24, dy + h * 1.35)
            c = np.where((e < h * .34)[..., None], np.where((e < h * .13)[..., None], rgb(230, 220, 190), rgb(*tone)), c); inside = inside | (e < h * .34)
    return c, inside
def portrait(seed):
    def paint(g):
        r = np.random.default_rng(seed)
        c = np.zeros((g.H, g.W, 3)) + rgb(66, 62, 50) * (.7 + .5 * fbm(g.p, .1, seed))[..., None]
        x, y, w = g.wide / 2, g.tall * .46, g.wide * .46
        body = (np.abs(g.a - x) < w * .85 * np.clip((g.b - g.tall * .66) / (g.tall * .2), 0, 1)) & (g.b > g.tall * .66)
        c = np.where(body[..., None], rgb(*r.choice([(40, 38, 44), (70, 60, 44), (58, 30, 28)])), c)
        face = np.hypot((g.a - x) / w, (g.b - y) / (w * 1.28)) < .92
        c = np.where(face[..., None], rgb(172, 154, 128) * (.65 + .55 * fbm(g.p, .3, seed + 1))[..., None], c)
        hair = face & (g.b < y - w * (.55 + .2 * r.random())); c = np.where(hair[..., None], rgb(*r.choice([(30, 24, 20), (90, 84, 76), (74, 48, 30)])), c)
        s, on = grin(g, x, y + w * .42, w * 1.6, w * .42); c = np.where(on[..., None], s, c)
        frame = np.minimum(np.minimum(g.a, g.wide - g.a), np.minimum(g.b, g.tall - g.b)) < 4.5
        return np.where(frame[..., None], rgb(116, 84, 44) * (.6 + .7 * fbm(g.p, .3, 31))[..., None], c)
    return paint
def static(g):
    n = np.random.default_rng(5).random((g.H, g.W))
    c = np.zeros((g.H, g.W, 3)) + (rgb(120, 140, 150) * (.25 + .9 * n)[..., None])
    s, on = grin(g, g.wide / 2, g.tall * .56, g.wide * .62, g.tall * .2, (10, 14, 18), (190, 214, 220))
    return np.where(on[..., None], mix(c, s, np.full((g.H, g.W), .75)), c)
def jars(g):
    c = wood((60, 42, 28), 33)(g) * .5
    for row in range(3):
        for i in range(int(g.wide // 17)):
            x, y = 9 + i * 17, g.tall * (row + 1) / 3 - 14
            r = art.LATTICE[i % 32, row, 7]
            if r < .2: continue
            on = (np.abs(g.a - x) < 6) & (np.abs(g.b - y) < 9); lid = (np.abs(g.a - x) < 5) & (np.abs(g.b - (y - 10)) < 2)
            tone = [(120, 60, 30), (96, 108, 50), (140, 118, 70), (90, 30, 34)][int(r * 97) % 4]
            c = np.where(on[..., None], rgb(*tone) * (.6 + .9 * np.clip(1 - np.abs(g.a - x + 2) / 6, 0, 1))[..., None], c); c = np.where(lid[..., None], rgb(130, 124, 112), c)
        c = np.where((np.abs(g.b - (g.tall * (row + 1) / 3 - 2)) < 2.4)[..., None], rgb(96, 68, 44), c)
    return c
def carved(g):   # a wall full of scratched grins
    c = bricks((94, 80, 68), 13, 30, 5)(g); r = np.random.default_rng(int(g.p[0, 0, 0] * 3 + g.p[0, 0, 1] * 7) % 9999)
    for _ in range(int(g.wide * g.tall / 7200)):
        w = r.uniform(34, 105); s, on = grin(g, r.uniform(20, g.wide - 20), r.uniform(50, g.tall - 30), w, w * .27, (12, 8, 7), (196, 184, 156))
        c = np.where(on[..., None], s, c)
    return c
def sheet(g): return mix(rgb(142, 136, 118) * (.7 + .4 * fbm(g.p, .06, 35))[..., None], rgb(84, 22, 16), step(.58, .72, fbm(g.p, .035, 36)) * .8)

# --- the rooms -------------------------------------------------------------------------------------------------
rooms = {}
def cellar():   # someone still keeps preserves down here
    r = Room(250, [((150, 150, 120), (1.0, .62, .28), 2.3), ((420, -120, 110), (1.0, .55, .22), 1.1)], (.10, .08, .07))
    r.way_in(earth); r.way_out(470, -120, earth)
    r.flat(-230, -210, 270, 230, 0, leaves_floor(earth), True); r.flat(-230, -210, 270, 230, 250, planks((82, 60, 40), 22, seed=3), False, (0, 0, HALF))
    r.wall("x", -230, -210, 230, earth); r.wall("Y", 230, -230, 270, earth); r.wall("y", -210, -230, 270, earth); r.wall("X", 270, -210, 230, earth, door=(-175, -65, 212))
    # the crawlway and the little den behind it
    r.flat(270, -230, 600, 10, 0, earth, True, r.hole); r.flat(270, -230, 600, 10, 222, earth, False)
    r.wall("X", 600, -230, 10, earth, high=222); r.wall("Y", 10, 270, 600, earth, high=222); r.wall("y", -230, 270, 600, earth, high=222)
    r.box(-60, 190, 0, 200, 230, 210, wood(), front={"y": jars}); r.box(-230, -120, 0, -190, 110, 200, wood(), front={"X": jars})
    r.box(110, 110, 0, 190, 180, 74, planks((110, 80, 52), 14)); r.box(146, 146, 74, 154, 154, 92, plain((214, 200, 160)), 2, False, glow=60)
    for y in (-120, 120): r.box(-230, y - 9, 232, 270, y + 9, 250, wood((74, 54, 36)), 5, False, "yYB")
    r.loot = [(210, -30, 0, 180), (-120, -160, 0, 90), (330, -30, 0, -90)]; r.marks["guest"] = (560, -30, 0, 90)
    return r
def apartment():   # dinner is ready, and everyone on the walls is happy to see you
    r = Room(262, [((60, 20, 200), (1.0, .82, .55), 2.4), ((-250, -60, 95), (.45, .62, .75), .9), ((640, 0, 190), (.7, .85, .8), .8)], (.13, .11, .09))
    r.way_in(earth); r.way_out(700, 60, tiles((120, 116, 104), 15))
    r.flat(-300, -240, 320, 260, 0, leaves_floor(parquet), True); r.flat(-300, -240, 320, 260, 262, plaster(), False, (0, 0, HALF))
    r.wall("x", -300, -240, 260, wallpaper); r.wall("Y", 260, -300, 320, wallpaper); r.wall("y", -240, -300, 320, wallpaper); r.wall("X", 320, -240, 260, wallpaper, door=(-60, 50, 214))
    r.flat(320, -60, 560, 50, 0, parquet, True); r.flat(320, -60, 560, 50, 230, plaster(), False); r.wall("Y", 50, 320, 560, wallpaper, high=230); r.wall("y", -60, 320, 560, wallpaper, high=230)
    r.flat(560, -130, 820, 170, 0, tiles((150, 146, 130), 15, two=(70, 78, 74)), True, r.hole, px=3.4); r.flat(560, -130, 820, 170, 230, plaster(), False)
    r.wall("X", 820, -130, 170, tiles(), high=230); r.wall("Y", 170, 560, 820, tiles(), high=230); r.wall("y", -130, 560, 820, tiles(), high=230); r.wall("x", 560, -130, 170, tiles(), high=230, door=(-60, 50, 214))
    r.panel((130, -238, 215), (-190, 0, 0), (0, 0, -125), carpet, 2.6)
    r.panel((-298, 150, 215), (0, -52, 0), (0, 0, -68), portrait(1), 1.8); r.panel((-298, 60, 200), (0, -44, 0), (0, 0, -56), portrait(2), 1.8)
    r.panel((160, 258, 210), (58, 0, 0), (0, 0, -74), portrait(3), 1.8) if False else r.panel((230, 258, 210), (-58, 0, 0), (0, 0, -74), portrait(3), 1.8)
    r.panel((130, 258, 195), (-40, 0, 0), (0, 0, -52), portrait(4), 1.8); r.panel((318, 120, 205), (0, 50, 0), (0, 0, -66), portrait(5), 1.8)
    r.box(120, 60, 70, 260, 190, 76, wood((104, 70, 44))); 
    for x, y in ((126, 66), (250, 66), (126, 180), (250, 180)): r.box(x - 4, y - 4, 0, x + 4, y + 4, 70, wood(), 4, False)
    r.solid(120, 60, 0, 260, 190, 70)
    for x, y in ((155, 90), (225, 90), (155, 160), (225, 160)): r.box(x - 11, y - 11, 76, x + 11, y + 11, 78, plain((190, 184, 164)), 2, False); r.box(x - 6, y - 6, 78, x + 6, y + 6, 80, plain((120, 40, 30)), 2, False)
    for x, y, back in ((190, 215, "Y"), (190, 32, "y")):
        r.box(x - 22, y - 20, 0, x + 22, y + 20, 45, wood((84, 54, 34))); r.box(x - 22, y + (16 if back == "Y" else -20), 45, x + 22, y + (20 if back == "Y" else -16), 98, wood((84, 54, 34)))
    r.box(-285, -110, 0, -245, -10, 60, wood((70, 46, 30))); r.box(-280, -96, 60, -236, -24, 112, wood((60, 40, 28)), front={"X": static}, glow=4)
    r.box(-250, 200, 0, -60, 258, 42, plain((92, 40, 34), .6)); r.box(-250, 240, 42, -60, 258, 90, plain((84, 36, 30), .6))
    r.loot = [(285, -190, 0, 180), (-265, -190, 0, 0), (600, -95, 0, 90)]; r.marks["guest"] = (590, 135, 0, 90)
    return r
def ward():   # the beds are made, somebody lay in them
    r = Room(270, [((60, 0, 250), (.75, .95, .85), 2.0), ((560, 0, 250), (.75, .95, .85), 1.3), ((960, 40, 120), (1.0, .45, .3), .8)], (.09, .10, .09))
    walls = half_painted((66, 92, 76), (142, 140, 122))
    r.way_in(earth); r.way_out(980, 0, bricks())
    r.flat(-180, -190, 1120, 190, 0, leaves_floor(tiles((126, 120, 104), 30, .9, 3, two=(92, 72, 60))), True, r.hole, px=4.6); r.flat(-180, -190, 1120, 190, 270, plaster((120, 118, 104)), False, (0, 0, HALF), px=6)
    r.wall("x", -180, -190, 190, walls); r.wall("X", 1120, -190, 190, walls); r.wall("Y", 190, -180, 1120, walls, px=4.8); r.wall("y", -190, -180, 1120, walls, px=4.8)
    def smear(g):
        s, on = grin(g, g.wide / 2, g.tall * .6, g.wide * .85, g.tall * .3, (70, 10, 8), (112, 20, 14)); return np.where(on[..., None], s, walls(g))
    r.panel((1118, -120, 230), (0, 240, 0), (0, 0, -150), smear, 3)
    for i, x in enumerate((210, 420, 630, 840)):
        side = -1 if i % 2 else 1; y0, y1 = (30, 186) if side > 0 else (-186, -30)
        r.box(x - 42, y0, 30, x + 42, y1, 52, plain((104, 110, 104)), 4, False, front={"T": sheet}); r.solid(x - 42, y0, 0, x + 42, y1, 52)
        for yy in (y0, y1 - 5): r.box(x - 42, yy, 0, x + 42, yy + 5, 92, plain((120, 124, 116)), 4, False)
        r.box(x - 26, (y1 - 44) if side > 0 else y0 + 8, 52, x + 26, (y1 - 8) if side > 0 else y0 + 44, 62, sheet, 3, False)
    for x in (60, 560): r.box(x - 60, -12, 262, x + 60, 12, 270, plain((210, 224, 214)), 4, False, "B", glow=70)
    r.loot = [(120, -150, 0, 90), (735, 150, 0, -90), (525, -150, 0, 90)]; r.marks["guest"] = (1080, 150, 0, 0)
    return r
def chamber():   # nobody knows who carved them all
    r = Room(400, [((250, -150, 60), (1.0, .55, .22), 1.7), ((250, 150, 60), (1.0, .55, .22), 1.7), ((520, 0, 130), (1.0, .5, .2), 1.6), ((-150, 0, 60), (1.0, .55, .22), .8)], (.07, .055, .05))
    stone = bricks((86, 78, 70), 34, 52, 9)
    r.way_in(earth); r.way_out(690, 0, bricks((70, 60, 54), 13, 30))
    r.flat(-220, -250, 600, 250, 0, leaves_floor(stone), True, px=4.6); r.flat(-220, -250, 600, 250, 400, stone, False, (0, 0, HALF), px=7)
    r.wall("x", -220, -250, 250, carved, px=3.4); r.wall("Y", 250, -220, 600, carved, px=3.4); r.wall("y", -250, -220, 600, carved, px=3.4); r.wall("X", 600, -250, 250, carved, door=(-60, 60, 210), px=3.4)
    r.flat(600, -130, 800, 130, 0, stone, True, r.hole); r.flat(600, -130, 800, 130, 230, stone, False); r.wall("X", 800, -130, 130, carved, high=230); r.wall("Y", 130, 600, 800, stone, high=230); r.wall("y", -130, 600, 800, stone, high=230)
    r.box(400, -90, 0, 470, -66, 100, stone) ; r.box(400, 66, 0, 470, 90, 100, stone); r.box(390, -100, 100, 480, 100, 118, stone); r.solid(400, -66, 0, 470, 66, 100)
    r.panel((399, 66, 100), (0, -132, 0), (0, 0, -100), stone, 4)
    for x, y, z in ((250, -190, 0), (262, -170, 0), (244, -168, 0), (250, 190, 0), (238, 172, 0), (425, -70, 118), (430, 70, 118), (440, 58, 118), (-150, 160, 0), (-160, -150, 0), (120, 215, 0), (120, -215, 0)):
        h = 14 + (x * 7 + y) % 13; r.box(x - 4, y - 4, z, x + 4, y + 4, z + h, plain((206, 190, 146)), 2.5, False, glow=70); r.box(x - 1.6, y - 1.6, z + h, x + 1.6, y + 1.6, z + h + 7, lambda g: np.zeros((g.H, g.W, 3)) + rgb(255, 190, 90), 2, False, glow=90)
    for x, y in ((160, -205), (160, 205), (-60, -205), (-60, 214)): r.box(x - 24, y - 24, 0, x + 24, y + 24, 400, bricks((78, 70, 64), 26, 48, 4), 5)
    r.loot = [(435, 0, 118, 180), (300, 215, 0, -90), (300, -215, 0, 90)]; r.marks["guest"] = (640, 100, 0, -90)
    return r
for name, make in (("cellar", cellar), ("apartment", apartment), ("ward", ward), ("chamber", chamber)): rooms[name] = make()
atlas.pack()

# --- files -------------------------------------------------------------------------------------------------------
n = art.number
out = ["-- Made by tools/smilers_rooms.py: the hidden places under the faraway trees. (0, 0, 0) is where you land.", "return {"]
for name, r in rooms.items():
    out.append(f"  {name} = {{")
    out.append(f"    high = {r.high}, shaft = {SHAFT}, hole = {{ {r.hole[0]}, {r.hole[1]}, {HOLE} }},")
    out.append("    loot = { " + ", ".join("{ " + ", ".join(n(v) for v in spot) + " }" for spot in r.loot) + " }, guest = { " + ", ".join(n(v) for v in r.marks["guest"]) + " },")
    out.append("    solids = {"); out += ["      { " + ", ".join(n(v) for v in s) + " }," for s in r.solids]; out.append("    },")
    out.append("    body = { joint = { 0, 0, 0 }, surfaces = {")
    for points, index in r.panels: out.append(f"      {{ 2, 2, {{ {', '.join(f'{x:.5f}' for x in atlas.uv[index])} }}, {{ 0, 1 }}, {{ " + ",".join(n(x) for x in points.reshape(-1)) + " } },")
    out.append("    } },\n  },")
(ROOT / "Scripts" / "rooms.lua").write_text("\n".join(out + ["}", ""]))
Image.fromarray(atlas.image[..., :3], "RGB").resize((WIDTH * UPSCALE, atlas.high * UPSCALE), Image.NEAREST).save(ROOT / "art" / "rooms.png", optimize=True)
print("rooms picture", WIDTH, "x", atlas.high, "used to row", atlas.used, "|", {k: (len(r.panels), "panels", len(r.solids), "solids") for k, r in rooms.items()})

# --- a look inside, through the eyes of a player ------------------------------------------------------------------------
def look(room, eye, yaw, pitch=0, w=640, h=400, fov=95):
    img, depth = np.zeros((h, w, 3), np.uint8), np.full((h, w), 1e9)
    c, s, cp, sp = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)), math.cos(math.radians(pitch)), math.sin(math.radians(pitch))
    f = w / 2 / math.tan(math.radians(fov / 2))
    ahead, side, up = np.array([c * cp, s * cp, sp]), np.array([-s, c, 0]), np.array([-c * sp, -s * sp, cp])
    yy, xx = np.mgrid[0:h, 0:w]; rays = ahead + ((xx + .5 - w / 2) / f)[..., None] * side + (-(yy + .5 - h / 2) / f)[..., None] * up
    e = np.array(eye, float)
    for points, index in rooms[room].panels:
        a, r_, d = points[0, 0], points[0, 1] - points[0, 0], points[1, 0] - points[0, 0]
        nrm = np.cross(r_, d); den = rays @ nrm
        t = np.where(np.abs(den) > 1e-9, ((a - e) @ nrm) / np.where(np.abs(den) > 1e-9, den, 1), -1)
        hit = e + rays * t[..., None] - a; u, v = hit @ r_ / (r_ @ r_), hit @ d / (d @ d)
        ok = (t > 1) & (t < depth) & (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
        u0, v0, u1, v1 = atlas.uv[index]
        U, V = ((u0 + (u1 - u0) * u) * WIDTH).astype(int).clip(0, WIDTH - 1), ((v0 + (v1 - v0) * v) * atlas.high).astype(int).clip(0, atlas.high - 1)
        img[ok] = atlas.image[V, U][ok][:, :3]; depth[ok] = t[ok]
    return np.clip(img.astype(float) * 1.35, 0, 255).astype(np.uint8)
if preview:
    views = [("cellar", (-190, -170, 150), 42, -8), ("cellar", (120, -120, 140), 0, -14), ("apartment", (-250, -190, 155), 44, -9), ("apartment", (250, -150, 155), 150, -6), ("ward", (-150, 60, 160), -5, -7), ("ward", (720, 20, 160), 0, -16), ("chamber", (-190, -90, 160), 14, 2), ("apartment", (590, -100, 160), 52, -34)]
    tiles_ = [look(*v) for v in views]
    Image.fromarray(np.vstack([np.hstack(tiles_[i:i + 2]) for i in range(0, 8, 2)])).save(preview)
