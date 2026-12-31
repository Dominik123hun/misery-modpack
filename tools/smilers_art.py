#!/usr/bin/env python3
"""Draws the creatures and the trees of Night Smilers: every shape and every pixel is made here.

Writes mods-src/NightSmilers/Scripts/models.lua (shapes) and art/smilers.png (picture).
    python3 tools/smilers_art.py [preview.png]

The look follows the game: few sides, limbs in separate tapered pieces, blotchy photo-like pictures
with big pixels, and light and dirt painted in. Units are cm, X is forward, Y is right, Z is up.
"""
import math, pathlib, sys
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent / "mods-src" / "NightSmilers"
WIDTH, UPSCALE = 1024, 2
rng = np.random.default_rng(11)

# --- noise and small helpers --------------------------------------------------------------------
LATTICE = rng.random((32, 32, 32))
def noise(p):
    i = np.floor(p).astype(int); f = p - i; f = f * f * (3 - 2 * f)
    out = 0
    for c in range(8):
        d = [(c >> k) & 1 for k in range(3)]
        w = np.prod([f[..., k] if d[k] else 1 - f[..., k] for k in range(3)], axis=0)
        out = out + w * LATTICE[(i[..., 0] + d[0]) % 32, (i[..., 1] + d[1]) % 32, (i[..., 2] + d[2]) % 32]
    return out
def fbm(p, scale, seed=0, octaves=4):
    p = np.asarray(p) * scale + seed * 7.31
    return sum(noise(p * 2 ** o + o * 3.7) / 2 ** o for o in range(octaves)) / sum(1 / 2 ** o for o in range(octaves))
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def mix(a, b, k): return a + (b - a) * np.asarray(k)[..., None]
def rgb(*c): return np.array(c, float)

class Face:
    """What a painter gets: for every pixel its place (p), across and up in cm, along (0 to 1) and which way it looks."""

def smooth_light(g, bump):
    n = g.normal.copy()
    if bump is not None:   # small dents and folds catch the light too
        n[..., 2] += np.gradient(bump, axis=0) * 1.0
        n[..., 1] += np.gradient(bump, axis=1) * 1.0
    n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9
    key = np.clip(n @ (rgb(.50, .22, .72) / np.linalg.norm(rgb(.50, .22, .72))), 0, 1)
    fill = np.clip(n @ rgb(.8, -.6, 0), 0, 1)
    return .34 + .72 * key + .14 * fill

LEAVES = []
class Atlas:
    def __init__(self): self.faces = []
    def add(self, art):
        self.faces.append(art); return len(self.faces) - 1
    def pack(self):
        x, y, row, places = 1, 1, 0, {}
        for index in sorted(range(len(self.faces)), key=lambda i: (-self.faces[i].shape[0], i)):
            h, w = self.faces[index].shape[:2]
            if x + w + 1 > WIDTH: x, y, row = 1, y + row + 2, 0
            places[index], row = (x, y), max(row, h)
            x += w + 2
        self.used = y + row
        self.high = next(size for size in (256, 512, 1024, 2048) if self.used + 1 <= size)
        self.image, self.uv = np.zeros((self.high, WIDTH, 4), np.uint8), {}
        for index, (x, y) in places.items():
            h, w = self.faces[index].shape[:2]
            self.image[y - 1:y + h + 1, x - 1:x + w + 1] = np.pad(self.faces[index], ((1, 1), (1, 1), (0, 0)), "edge")
            self.uv[index] = (x / WIDTH, y / self.high, (x + w) / WIDTH, (y + h) / self.high)
atlas = Atlas()

def finish(color, alpha=None):   # few colors with a little dither, like an old picture
    h, w = color.shape[:2]
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - .5
    dither = np.tile(bayer, (h // 4 + 1, w // 4 + 1))[:h, :w, None]
    color = np.clip(np.round((color + dither * 5) / 7) * 7, 0, 255)
    a = np.full((h, w), 255.0) if alpha is None else alpha * 255.0
    return np.dstack([color, a]).astype(np.uint8)

class Part:
    def __init__(self, joint, parent=None): self.joint, self.parent, self.grids = joint, parent, []

    def tube(self, rings, paint, px=1.3, sides=8, axis="z", ends=(.5, .5), reuse=None, square=2.4):
        """A lofted shape. rings from top to bottom (axis z) or back to front (axis x):
        (along, cx, cy, rx, ry): centre and half sizes. The first column of the picture is the back seam."""
        points = np.zeros((len(rings), sides + 1, 3))
        for r, ring in enumerate(rings):
            along, cx, cy, rx, ry = ring[:5]
            push = ring[5] if len(ring) > 5 else {}
            for k in range(sides + 1):
                a = math.pi - 2 * math.pi * k / sides
                c, s = math.cos(a), math.sin(a)
                c, s = math.copysign(abs(c) ** (2 / square), c), math.copysign(abs(s) ** (2 / square), s)
                q = push.get(k % sides, 0)
                if axis == "z": points[r, k] = (cx + c * rx + q, cy + s * ry, along)
                else: points[r, k] = (along, cy + s * ry, cx + c * rx + q)
        if reuse is not None: index = reuse
        else: index = atlas.add(self.picture(points, paint, px, ends))
        self.grids.append((points, index)); return index

    def picture(self, points, paint, px, ends):
        rows, cols = points.shape[0], points.shape[1]
        steps = np.linalg.norm(np.diff(points, axis=0), axis=2).mean(axis=1)
        around = np.linalg.norm(np.diff(points, axis=1), axis=2).sum(axis=1).max()
        long = steps.sum()
        W, H = max(6, int(round(around / px))), max(3, int(round(long / px)))
        v = np.concatenate([[0], np.cumsum(steps)]) / long
        jj, ii = np.meshgrid((np.arange(H) + .5) / H, (np.arange(W) + .5) / W, indexing="ij")
        r = np.clip(np.searchsorted(v, jj, side="right") - 1, 0, rows - 2)
        fr = (jj - v[r]) / np.maximum(v[r + 1] - v[r], 1e-9)
        c = np.clip((ii * (cols - 1)).astype(int), 0, cols - 2); fc = ii * (cols - 1) - c
        P = lambda rr, cc: points[rr, cc]
        w = lambda k: k[..., None]
        top, low = P(r, c) * w(1 - fc) + P(r, c + 1) * w(fc), P(r + 1, c) * w(1 - fc) + P(r + 1, c + 1) * w(fc)
        g = Face()
        g.p = top * w(1 - fr) + low * w(fr)
        # each flat side keeps its own shade, softened a little toward its neighbours
        e1 = (P(r, c + 1) - P(r, c)) + (P(r + 1, c + 1) - P(r + 1, c)); e2 = (P(r + 1, c) - P(r, c)) + (P(r + 1, c + 1) - P(r, c + 1))
        flat = np.cross(e2, e1); flat /= np.linalg.norm(flat, axis=-1, keepdims=True) + 1e-9
        mid = points.mean(axis=1); centre = mid[r] * w(1 - fr) + mid[r + 1] * w(fr)
        out = g.p - centre; out /= np.linalg.norm(out, axis=-1, keepdims=True) + 1e-9
        flat = np.where((np.sum(flat * out, axis=-1) < 0)[..., None], -flat, flat)
        g.normal = flat * .7 + out * .3
        g.across, g.up, g.along = -g.p[..., 1], g.p[..., 2], jj
        seg = np.linalg.norm(np.diff(g.p, axis=1), axis=-1)
        arc = np.concatenate([np.zeros((H, 1)), np.cumsum(seg, axis=1)], axis=1); g.arc = arc - arc[:, W // 2:W // 2 + 1]
        g.front = g.normal[..., 0]
        g.W, g.H, g.cm, g.long = W, H, px, long
        color, bump = paint(g)
        d0, d1 = jj * long, (1 - jj) * long
        dark = 1 - ends[0] * np.exp(-d0 / 3.2) - ends[1] * np.exp(-d1 / 3.2)
        light = smooth_light(g, bump) * np.clip(dark, .15, 1)
        return finish(np.clip(color * light[..., None], 0, 255))

    def card(self, centre, right, up, index):
        c, r, u = (np.array(v, float) for v in (centre, right, up))
        self.grids.append((np.array([[c - r + u, c + r + u], [c - r - u, c + r - u]]), index))

# --- materials ------------------------------------------------------------------------------------
def grime(g, color, amount=.55, seed=3):
    k = step(.50, .72, fbm(g.p, .055, seed)) * amount + step(.55, .7, fbm(g.p, .22, seed + 1)) * amount * .5
    return mix(color, color * .28, np.clip(k, 0, 1))
def blood(g, color, amount, seed=9):
    k = step(1 - amount, 1.06 - amount, fbm(g.p, .09, seed) * .7 + fbm(g.p, .4, seed + 2) * .3)
    return mix(color, rgb(74, 14, 9) * (.6 + .8 * fbm(g.p, .3, seed + 1))[..., None], k * .92)
def skin(tone=(172, 146, 122), dirt=.5):
    def paint(g):
        blotch, fine = fbm(g.p, .10, 1), fbm(g.p, .5, 2)
        color = mix(rgb(*tone), rgb(112, 74, 58), step(.42, .75, blotch) * .75)
        color = color * (.72 + .56 * fine)[..., None]
        streak = fbm(np.stack([g.arc * .35, g.up * .05, g.arc * 0 + 4], -1), 1, 5)
        color = mix(color, color * .5, step(.52, .72, streak) * .5)
        return grime(g, color, dirt, 6), blotch * 2.5 + fine * 1.2
    return paint
def cloth(color, folds=1.0, worn=.35, dirt=.6, seed=0):
    def paint(g):
        weave, blotch = fbm(g.p, .9, seed + 1, 2), fbm(g.p, .07, seed + 2)
        drape = np.sin(g.up * .42 + fbm(g.p, .06, seed + 3) * 9 + np.abs(g.arc) * .22) * .5 + .5
        c = rgb(*color) * (.62 + .5 * blotch + .28 * (weave - .5))[..., None]
        c = mix(c, c * 1.45 + 10, step(.66, .95, drape * .6 + weave * .5) * worn)
        return grime(g, c, dirt, seed + 5), drape * 2.4 * folds + weave * .8
    return paint
def leather(color, seed=0):
    def paint(g):
        crease = 1 - np.abs(fbm(g.p, .16, seed + 1) * 2 - 1); fine = fbm(g.p, .7, seed + 2, 2)
        c = rgb(*color) * (.5 + .8 * fbm(g.p, .1, seed + 3) + .2 * (fine - .5))[..., None]
        c = mix(c, rgb(150, 104, 80), step(.86, .99, crease) * .35)
        return grime(g, c, .5, seed + 4), crease * 3 + fine
    return paint
def with_(base, *layers):
    def paint(g):
        color, bump = base(g); bump = bump + 0.0
        for layer in layers: color, bump = layer(g, color, bump)
        return color, bump
    return paint
def line(g, dist, wide): return np.clip(1 - np.abs(dist) / max(wide, g.cm * .55), 0, 1)

def quilt(gap=6.5):   # a padded winter jacket: stitched vertical channels
    def layer(g, color, bump):
        k = np.abs(((g.arc + gap / 2) % gap) - gap / 2)
        return color * (.45 + .55 * step(0, 1.6, k))[..., None], bump + step(0, gap / 2, k) * 4
    return layer
def opening(color=(40, 32, 24), buttons=(120, 104, 70), every=9, side=1.2):
    def layer(g, color_, bump):
        on = g.front > .1
        color_ = mix(color_, rgb(*color) * .5, line(g, g.across - side * .0, 1.0) * on * .9)
        z = ((g.up + 100) % every) - every / 2
        dot = (np.hypot(g.across - side * 2.2, z) < 1.25) & on
        return np.where(dot[..., None], rgb(*buttons), color_), bump - line(g, g.across, 1.2) * 3
    return layer
def pocket(x, z, w, h):
    def layer(g, color, bump):
        on = g.front > .1
        edge = np.maximum(np.abs(g.across - x) - w / 2, np.abs(g.up - z) - h / 2)
        flap = np.maximum(np.abs(g.across - x) - w / 2, np.abs(g.up - (z + h * .32)) - h * .2)
        dark = np.maximum(line(g, edge, .9), line(g, flap, .9)) * on
        return mix(color, color * .3, dark), bump - dark * 2
    return layer
def shirt_tie(g, color, bump):
    drop = 148 - g.up
    half = 7.5 * (1 - drop / 26)
    inside = (np.abs(g.across) < half) & (g.front > 0) & (drop < 26)
    color = np.where(inside[..., None], rgb(164, 156, 134) * (.6 + .5 * fbm(g.p, .3, 4))[..., None], color)
    lapel = np.maximum(line(g, np.abs(g.across) - half, 1.2), 0) * (g.front > 0) * (drop < 27)
    color = mix(color, color * .3, lapel)
    tie = (np.abs(g.across) < 1.3 + drop * .035) & (g.front > 0) & (drop < 27)
    return np.where(tie[..., None], rgb(104, 20, 18) * (.6 + .6 * fbm(g.p, .5, 8))[..., None], color), bump
def flowers(g, color, bump):
    cell = 5.2
    a, z = g.arc / cell, g.up / cell
    i, j = np.floor(a).astype(int), np.floor(z).astype(int)
    pick = LATTICE[i % 32, j % 32, 3]; dx, dz = a - i - .3 - pick * .4, z - j - .3 - LATTICE[j % 32, i % 32, 5] * .4
    near = np.hypot(dx, dz) < .24
    tone = np.where((pick > .6)[..., None], rgb(112, 86, 50), np.where((pick > .3)[..., None], rgb(98, 46, 40), rgb(84, 86, 76)))
    return np.where((near & (pick > .22))[..., None], tone * (.7 + .5 * fbm(g.p, .6, 2))[..., None], color), bump
def fingers(g, color, bump):
    low = step(.42, .5, g.along)
    gap = line(g, ((g.arc + 1.05) % 2.1) - 1.05, .35) * low
    return mix(color, color * .3, gap * .8), bump - gap * 2
def cuff(at, wide, tone):
    def layer(g, color, bump):
        on = np.abs(g.along - at) < wide
        return np.where(on[..., None], rgb(*tone) * (.55 + .7 * fbm(g.p, .5, 3))[..., None], color), bump + on * 1.5
    return layer
def laces(g, color, bump):
    k = line(g, ((g.up + g.across * .35) % 2.6) - 1.3, .4) * (np.abs(g.across) < 2.6) * (g.front > .2)
    return mix(color, rgb(110, 96, 74), k * .8), bump
def tears(tone, start=.35, ragged=.35, seed=0):   # what is left of a sleeve
    def layer(g, color, bump):
        edge = start + (fbm(np.stack([g.arc * .33, g.arc * 0, g.arc * 0 + seed], -1), 1, seed) - .5) * ragged * 2
        on = g.along < edge
        c, b = cloth(tone, seed=seed)(g)
        rim = np.exp(-np.abs(g.along - edge) * g.long / 1.5)
        return mix(np.where(on[..., None], c, color), rgb(20, 14, 10), rim * .7), np.where(on, b + 2, bump)
    return layer

# --- the faces ------------------------------------------------------------------------------------
def spot(g, x, z, rx, rz, soft=.35, use=None):   # 1 inside an oval, fading at its edge
    d = np.hypot(((g.across if use is None else use) - x) / rx, (g.up - z) / rz)
    return 1 - step(1 - soft, 1 + soft, d)
def grin_face(tone=(186, 164, 142), eyes=1.0, apart=3.7, brow=(52, 36, 28), brows=1.0, tilt=.25, wide=1.0, tall=1.0, tooth=1.25, missing=(), gold=None,
              beard=None, moustache=None, stubble=0, soot=0, old=0, lips=None, freckles=0, seed=0):
    def paint(g):
        color, bump = skin(tone, .25)(g)
        on = step(-.05, .25, g.front)
        color = mix(color, color * rgb(1.12, .80, .74), (spot(g, -5.2, 8.5, 3.2, 2.6, .8) + spot(g, 5.2, 8.5, 3.2, 2.6, .8)) * on * .6)
        if stubble: color = mix(color, rgb(58, 48, 42), step(9.5, 5, g.up) * step(.35, .6, fbm(g.p, 1.1, seed + 40, 2)) * stubble)
        for s in (-1, 1):
            ex = s * apart
            color = mix(color, rgb(46, 26, 22), spot(g, ex, 14.0, 3.1, 2.7, .55) * on * .93)      # sunken sockets
            color = mix(color, rgb(206, 200, 182), spot(g, ex, 13.9, 1.55 * eyes, 1.35 * eyes, .25) * on)  # wide open
            color = mix(color, rgb(8, 5, 5), spot(g, ex * .96, 13.9, .62, .66, .2) * on)
            color = mix(color, rgb(*brow), line(g, g.up - (17.4 + tilt * (np.abs(g.across - s * 4.6) if tilt < .5 else (s * g.across - 2) * .55)), .55 * brows) * (np.abs(g.across - ex * 1.05) < 2.7) * on * .85)
            color = mix(color, color * .35, spot(g, s * 1.1, 9.2, .7, .55, .4) * on)                      # nostrils
            if old:
                for k in range(3): color = mix(color, color * .5, line(g, g.up - (12.6 - k * 1.2 - .12 * (np.abs(g.across) - 5) ** 2), .35) * (np.abs(g.across - s * 5.4) < 2.6) * on * old)
        if old:
            for z in (19.2, 20.6, 22.0): color = mix(color, color * .55, line(g, g.up - z - np.sin(g.across * .7) * .3, .4) * (np.abs(g.across) < 6) * on * old)
        color = mix(color, color * .55, spot(g, 0, 8.6, 2.0, .7, .6) * on * .8)
        if freckles: color = mix(color, rgb(112, 62, 44), step(.60, .72, fbm(g.p, 1.4, seed + 50, 2)) * spot(g, 0, 10, 8, 3.4, .5) * on * freckles)
        if soot: color = mix(color, rgb(26, 24, 24), step(.42, .66, fbm(g.p, .16, seed + 60)) * soot)
        # the grin, measured around the head: from ear to ear and far too wide
        a = np.abs(g.arc) / (12.0 * wide)
        middle = 3.3 + 7.2 * a ** 2.1
        half = 2.15 * tall * np.clip(1 - a ** 3.2, 0, 1) ** .6
        d = g.up - middle
        if beard is not None:
            fluff = fbm(g.p, .7, seed + 70, 3)
            full = step(1.05, .85, np.abs(g.arc) / 14) * step(middle + 1.8, middle - .5, g.up + (fluff - .5) * 3)
            color = mix(color, rgb(*beard) * (.45 + 1.1 * fluff)[..., None], full); bump = bump + full * fluff * 5
        if moustache is not None:
            hair = spot(g, 0, 7.4, 5.4, 1.5, .4) * on
            color = mix(color, rgb(*moustache) * (.5 + .9 * fbm(g.p, .9, seed + 80, 2))[..., None], hair)
        inside = (np.abs(d) < half) & (a < 1)
        rim = np.exp(-np.clip(np.abs(d) - half, 0, None) / .8) * (a < 1.04)
        color = mix(color, rgb(*(lips or (86, 22, 18))), rim * (.95 if lips else .85))
        cell = np.abs(((g.arc + tooth / 2) % tooth) - tooth / 2) / (tooth / 2)
        which = np.floor((g.arc + tooth / 2) / tooth).astype(int)
        bite = np.abs(d - .12 * np.sin(g.arc * 2.1)) / np.maximum(half, .01)
        ivory = rgb(214, 198, 152) * (1.05 - .45 * step(.4, 1, bite) - .2 * fbm(g.p, .9, seed + 3))[..., None]
        teeth = mix(ivory, rgb(26, 8, 6), np.maximum(step(.62, .95, cell), 1 - step(.04, .2, bite)))
        for gone, upper in missing: teeth = np.where(((which == gone) & ((d > 0) == upper))[..., None], rgb(20, 6, 5), teeth)
        if gold: teeth = np.where(((which == gold) & (d > 0) & (cell < .75))[..., None], rgb(188, 140, 52), teeth)
        color = np.where(inside[..., None], teeth, color)
        for o, k in ((1.5, .5), (2.9, .3)):   # skin pushed up in folds beside it
            color = mix(color, color * .35, line(g, d - half - o, .4) * (a > .35) * (a < .95) * k * (0 if beard is not None else 1))
        return color, bump
    return paint
def scream_face(g):   # the upper half of the split head
    color, bump = skin((150, 132, 108), .7)(g)
    on = step(-.1, .2, g.front)
    color = blood(g, color, .33, 4)
    for s in (-1, 1):
        color = mix(color, color * .4, spot(g, s * 4.6, 13.8, 5.0, 5.4, .5) * on)
        color = mix(color, rgb(10, 6, 5), spot(g, s * 4.6, 13.6, 3.7, 4.3, .3) * on)
        color = mix(color, rgb(214, 208, 180), spot(g, s * 4.1, 13.2, .55, .55, .3) * on)
    color = mix(color, rgb(14, 7, 6), (spot(g, -1.0, 8.4, .8, 1.5, .4) + spot(g, 1.0, 8.4, .8, 1.5, .4)) * on)
    gum = step(4.6, 3.6, g.up)
    color = mix(color, rgb(92, 26, 22) * (.6 + .7 * fbm(g.p, .5, 7))[..., None], gum)
    return color, bump * 1.4
def throat(g):
    return rgb(66, 12, 10) * (.35 + .9 * fbm(g.p, .3, 5))[..., None], fbm(g.p, .4, 6) * 3
def fang(g): return mix(rgb(206, 190, 146), rgb(92, 52, 30), step(.35, 0, g.along) * .9), None
def ribs(g, color, bump):
    drop = 160 - g.up
    k = np.sin((drop + np.abs(g.across) * .55) * 1.02)
    zone = step(4, 9, drop) * step(44, 34, drop) * step(1.5, 4, np.abs(g.across))
    color = mix(color, color * .32, step(.1, .9, k) * zone * .85)
    color = mix(color, color * .4, line(g, g.across, 1.4) * step(2, 8, drop) * (g.front > 0) * .8)
    torn = spot(g, 1.5, 116, 8.5, 6.5, .4, g.across + (fbm(g.p, .25, 8) - .5) * 8) * (g.front > 0)
    color = mix(color, rgb(58, 9, 7) * (.4 + 1.1 * fbm(g.p, .5, 3))[..., None], torn)
    return color, bump + k * zone * 3 - torn * 4
def bloody(amount, seed=1): return lambda g, color, bump: (blood(g, color, amount, seed), bump)

# --- the people -------------------------------------------------------------------------------------
def person(coat, sleeve, legs, face, boots=leather((52, 40, 32), 5), skirt=None, extra=None, wide=1.0, hair=(24, 18, 15), low_sleeve=None, head_shape=(1.1, 1.1, 1.1), tail=None):
    parts = {}
    body = parts["body"] = Part((0, 0, 0))
    if skirt is None:
        body.tube([(101, 0, 0, 11, 16), (94, 0, 0, 13, 18.5), (85, 0, 0, 12, 17), (75, 1, 0, 5, 6)], legs, ends=(.6, .5))
        body.tube([(113, 0, 0, 12.5, 18), (104, 0, 0, 14.5, 20.5), (93, 0, 0, 14.5, 21), (91, 0, 0, 11, 17)], coat, ends=(.75, .5))
    else:
        body.tube([(110, 0, 0, 12, 17), (96, 0, 0, 17, 21), (62, 0, 0, 22, 26), (34, 0, 0, 25, 28), (33, 0, 0, 18, 20)], skirt, sides=10, ends=(.6, .4))
    body.tube([(153, -1, 0, 5, 7), (149, -1, 0, 9, 17), (145, 0, 0, 11.5, 24 * wide), (130, 2, 0, 15, 23 * wide), (112, 1, 0, 13.5, 19.5), (106, 0, 0, 12.5, 18.5), (105, 0, 0, 9, 14)], coat, ends=(.15, .7))
    body.tube([(163, 1.5, 0, 5, 5), (147, 0, 0, 6, 6.5)], skin((150, 122, 102), .8), ends=(.9, .3), sides=6)
    head = parts["head"] = Part((2, 0, 157))
    # a narrow egg with a chin and a ridge for the nose
    head.tube([(24.5, -2, 0, 4, 4), (22, -1.5, 0, 9, 7.6), (16.5, -1, 0, 11, 9.3, {4: .6}), (12.5, -.6, 0, 10.6, 9.4, {4: 1.0}), (9.4, -.4, 0, 10.6, 9.0, {4: 2.6}), (7.4, -.2, 0, 10.4, 8.6, {4: .8}),
               (2.5, .4, 0, 9.4, 7.2, {4: 1.0}), (-1.2, 2, 0, 6.6, 4.4, {4: 1.4}), (-1.8, 2, 0, 3, 2)], face, px=.62, ends=(0, .35), sides=8)
    if tail:   # the skirt of a long coat over the legs
        body.tube([(110, 0, 0, 13, 19), (92, 0, 0, 16.5, 23), (70, 0, 0, 18.5, 25), (52, 0, 0, 20, 27), (51, 0, 0, 14, 20)], tail, sides=8, ends=(.4, .45))
    if hair:
        dark = with_(cloth(hair, .4, .2, .2, 7))
        head.tube([(27, -3, 0, 3, 3), (25, -2.6, 0, 9.5, 8.6), (20, -2.2, 0, 12, 10.6), (17.2, -2.6, 0, 11.6, 10.4)], dark, ends=(0, .3))
        head.tube([(18, -7, 0, 6.6, 10.2), (8, -7, 0, 6.2, 9.7), (2, -7, 0, 4, 7)], dark, ends=(0, .4), sides=6)
    if extra: extra(head)
    head.grids = [(points * np.array(head_shape), index) for points, index in head.grids]
    seen = {}
    for name, side in (("L", -1), ("R", 1)):
        def tube(part, key, rings, *a, **k):
            seen[key] = part.tube(rings, *a, reuse=seen.get(key), **k)
        up = parts["arm" + name] = Part((-.5, side * 23.5 * wide, 143))
        tube(up, "arm", [(5, 0, side * -2, 5, 4), (2, 0, 0, 8.6, 6.6), (-12, 0, side * 2.2, 9.2, 7.6), (-26, 0, side * 2.8, 8.4, 7.2), (-31, 0, side * 2.8, 5.4, 4.6)], sleeve, ends=(.25, .8), sides=7)
        low = parts["fore" + name] = Part((0, side * 3, -28), "arm" + name)
        tube(low, "fore", [(2, 0, 0, 5.4, 5), (-3, 0, 0, 8.4, 7.4), (-16, 1, 0, 7.8, 7.0), (-24, 1.4, 0, 6.0, 5.4), (-25, 1.4, 0, 3.5, 3)], low_sleeve or sleeve, ends=(.8, .6), sides=7)
        tube(low, "hand", [(-23, 1.4, 0, 3, 2.6), (-28, 2, 0, 4.6, 2.5), (-34, 2.6, 0, 5.2, 2.4), (-41, 3, 0, 4.2, 1.8), (-45, 3, 0, 2.2, .9)], with_(skin((178, 150, 130), .45), fingers), px=.8, sides=6, ends=(.7, .1))
        tube(low, "thumb", [(-27, 5.5, side * -1, 1.6, 1.4), (-33, 8.4, side * -1.6, 1.5, 1.3), (-37, 9, side * -1.6, .6, .6)], skin((170, 142, 122), .4), px=.9, sides=5, ends=(.3, 0))
        thigh = parts["leg" + name] = Part((0, side * 9.6, 88))
        tube(thigh, "leg", [(4, 0, 0, 8, 6), (0, 0, 0, 10.5, 9), (-18, .8, 0, 10.8, 9.4), (-36, .8, 0, 9.0, 8.2), (-42, .4, 0, 5.4, 5)], legs, ends=(.5, .8), sides=7)
        shin = parts["shin" + name] = Part((.4, 0, -40), "leg" + name)
        tube(shin, "shin", [(2, 0, 0, 5.6, 5.2), (-3, 0, 0, 8.6, 7.8), (-16, -.6, 0, 9.0, 8.0), (-27, -.4, 0, 7.6, 7.0), (-30, -.4, 0, 5, 4.8)], legs, ends=(.8, .7), sides=7)
        tube(shin, "boot", [(-26, -.4, 0, 6, 5.6), (-31, -.2, 0, 6.6, 6.0), (-40, .4, 0, 7.0, 6.2), (-48, .6, 0, 7.0, 6.2)], with_(boots, laces), ends=(.75, .3), sides=7)
        tube(shin, "foot", [(-7.6, -44, 0, 3.6, 5.2), (-6.4, -43, 0, 5, 6), (6, -42.5, 0, 5.6, 6.6), (14, -44.2, 0, 3.8, 6.8), (19, -45.4, 0, 2.2, 5)], boots, axis="x", ends=(.4, .2), sides=8)
    return parts

def fur_hat(head):
    fur = with_(cloth((58, 48, 40), .8, .5, .5, 13), lambda g, c, b: (c * (.55 + .9 * fbm(g.p, .9, 3, 2))[..., None], b + fbm(g.p, .8, 4) * 6))
    head.tube([(33, -3, 0, 4, 4), (31.5, -2.4, 0, 10.5, 9.4), (25, -1.6, 0, 12.6, 11.4), (17.6, -1.4, 0, 12.8, 11.6), (17, -1.4, 0, 9, 8)], fur, ends=(0, .5))
    head.tube([(27, 11.0, 0, 1.6, 6), (22.5, 12.2, 0, 2.6, 8.8), (17.6, 12.0, 0, 1.8, 8.4)], fur, ends=(.1, .4), sides=6)
    seen = None
    for side in (-1, 1):
        seen = head.tube([(19, -2, side * 10.6, 6, 2.2), (9, -2.4, side * 11.2, 5.4, 2.2), (0, -1.6, side * 10.4, 3.2, 1.6), (-1, -1.6, side * 10.4, 1.4, .8)], fur, ends=(.4, .2), sides=6, reuse=seen)
def headscarf(head):
    red = with_(cloth((96, 26, 24), .9, .3, .55, 17), flowers)
    # open at the front: it goes around the face like a hood
    head.tube([(27.5, -3, 0, 4, 4), (26, -2.8, 0, 10.4, 9.4), (20.5, -2.2, 0, 13.0, 11.4), (17.6, -2.2, 0, 12.6, 11.6)], red, ends=(0, .4))
    head.tube([(19, -6.2, 0, 7.6, 11.8), (9, -6.6, 0, 7.8, 11.8), (-1, -6, 0, 8.2, 11), (-7, -4, 0, 7, 9)], red, ends=(0, .5), sides=8)
    head.tube([(1.0, 5.4, 0, 3.4, 6.2), (-3.4, 6.4, 0, 3.6, 5.4), (-7, 5.4, 0, 2, 3)], red, ends=(.5, .4), sides=6)

def peaked_cap(head):
    felt = with_(cloth((66, 70, 52), .5, .2, .4, 41), lambda g, c, b: (np.where(((g.up > 19.6) & (g.up < 21.2) & (g.front > -2))[..., None], rgb(92, 30, 26), c), b))
    head.tube([(28.5, -1, 0, 6, 6), (27.4, 0, 0, 15.2, 13.6), (24.6, 0, 0, 14.6, 13.0), (21.4, -1.6, 0, 11.6, 10.4), (18.4, -1.6, 0, 11.8, 10.6)], felt, ends=(0, .4))
    head.tube([(19.6, 9.6, 0, 3, 7.6), (18.4, 12.0, 0, 5.4, 7.4), (17.6, 12.6, 0, 5.2, 6.8)], leather((26, 24, 22), 43), ends=(.2, .3), sides=8)
def flat_cap(head):
    tweed = with_(cloth((70, 64, 56), .5, .3, .5, 45), lambda g, c, b: (c * (.72 + .5 * ((np.floor(g.arc / 1.6) + np.floor(g.up / 1.6)) % 2))[..., None], b))
    head.tube([(26.5, -2, 0, 5, 5), (25, -1.2, 0, 13, 11.8), (20.4, -.6, 0, 13.6, 11.8), (18.2, -1.4, 0, 11.6, 10.4)], tweed, ends=(0, .4))
    head.tube([(20.2, 8, 0, 4, 7.4), (18.4, 12, 0, 5.2, 7.6), (17.4, 12.4, 0, 4.6, 6.6)], tweed, ends=(.2, .4), sides=8)
def nurse_cap(head):
    def paint(g):
        color, bump = cloth((176, 170, 154), .4, .2, .5, 47)(g)
        band = np.abs(g.up - 22.6) < 1.1
        return np.where(band[..., None], rgb(120, 22, 20), color), bump
    head.tube([(29.5, -2.6, 0, 7, 7.4), (28.4, -2.4, 0, 11, 10.6), (20.4, -1.4, 0, 12.6, 11.2), (19.8, -1.6, 0, 10, 9)], paint, ends=(0, .3))
def long_hair(head):
    strands = with_(cloth((92, 58, 34), .3, .2, .2, 49), lambda g, c, b: (c * (.5 + 1.0 * fbm(np.stack([g.arc * .9, g.up * .06, g.arc * 0], -1), 1, 51, 2))[..., None], b))
    head.tube([(27.5, -3, 0, 4, 4), (25.6, -2.6, 0, 10.6, 9.6), (20.6, -2, 0, 12.6, 11.2), (17.8, -2.6, 0, 11.8, 11.0)], strands, ends=(0, .2))
    head.tube([(19, -6.4, 0, 7.2, 11.6), (6, -7.4, 0, 7.0, 12.4), (-8, -8.6, 0, 6.4, 12.8), (-19, -9.4, 0, 4.4, 9.6), (-20, -9.4, 0, 2, 5)], strands, ends=(0, .4), sides=8)
def bald(head):
    tuft = with_(cloth((150, 146, 136), .4, .2, .2, 53), lambda g, c, b: (c * (.5 + .9 * fbm(g.p, .8, 55, 2))[..., None], b))
    seen = None
    for side in (-1, 1): seen = head.tube([(18, -3, side * 9.6, 5, 1.6), (12, -3.6, side * 10.2, 5.4, 1.8), (7.5, -4, side * 9.4, 3, 1.2)], tuft, ends=(.1, .4), sides=6, reuse=seen)
    head.tube([(17, -9.6, 0, 3, 8), (10, -10, 0, 3.2, 8.6), (5, -9.4, 0, 2, 6)], tuft, ends=(.1, .4), sides=6)

def knit(color, band, seed):   # a hand-made sweater with a pattern across the chest
    def layer(g, c, bump):
        stitch = (np.floor(g.up / 1.5) + np.floor(g.arc / 1.5)) % 2
        z = (g.up + 200) % 13
        zig = np.abs(((g.arc + 200) % 6) - 3) + 3
        c = np.where(((np.abs(z - zig) < 1.0) | (z > 11.6))[..., None], rgb(*band) * (.6 + .6 * fbm(g.p, .3, seed))[..., None], c)
        return c * (.78 + .3 * stitch)[..., None], bump + stitch * 1.5
    return with_(cloth(color, .6, .2, .5, seed), layer)
def checks(color, dark, light, seed):   # an old flannel shirt
    def layer(g, c, bump):
        a, z = (g.arc + 200) % 9, (g.up + 200) % 9
        shade_ = rgb(*dark) * (.6 + .6 * fbm(g.p, .2, seed))[..., None]
        c = mix(c, shade_, ((a < 3.4) * .5 + (z < 3.4) * .5))
        thin = ((a > 5.6) & (a < 6.6)) | ((z > 5.6) & (z < 6.6))
        return mix(c, rgb(*light) * (.7 + .4 * fbm(g.p, .3, seed + 1))[..., None], thin * .55), bump
    return with_(cloth(color, .8, .15, .6, seed), layer)
def straps(g, c, bump):   # dungarees over a grey shirt
    on = g.front > .05
    bib = (g.up < 136) & (np.abs(g.across) < 11.5) & on
    strap = (np.abs(np.abs(g.across) - 9.5) < 2.0)
    blue = rgb(44, 54, 66) * (.5 + .7 * fbm(g.p, .12, 61))[..., None]
    low = g.up < 118
    c = np.where((bib | strap | low)[..., None], blue, c)
    for x in (-9.5, 9.5): c = np.where(((np.hypot(g.across - x, g.up - 133) < 1.5) & on)[..., None], rgb(150, 130, 84), c)
    edge = np.maximum(line(g, g.up - 136, .8) * (np.abs(g.across) < 11.5), line(g, np.abs(g.across) - 5.5, .7) * (np.abs(g.up - 127) < 5)) * on
    return mix(c, c * .35, edge), bump
def belt(at, tone=(38, 28, 22), buckle=(132, 116, 70)):
    def layer(g, c, bump):
        on = np.abs(g.up - at) < 2.4
        c = np.where(on[..., None], rgb(*tone) * (.6 + .7 * fbm(g.p, .3, 63))[..., None], c)
        return np.where((on & (np.abs(g.across) < 2.6) & (g.front > 0))[..., None], rgb(*buckle), c), bump + on * 2
    return layer

vatnik = with_(cloth((92, 84, 58), 1, .35, .7, 1), quilt())
wool = cloth((60, 62, 56), 1, .3, .65, 21)
suit = cloth((78, 62, 48), .7, .14, .6, 31)
greatcoat = cloth((76, 78, 66), 1, .25, .6, 65)
white = with_(cloth((158, 152, 136), 1, .2, .75, 67), bloody(.36, 69))
shirt = cloth((104, 100, 92), 1, .25, .7, 71)
denim = cloth((44, 54, 66), 1, .35, .6, 73)
sweater = knit((104, 44, 34), (168, 150, 112), 75)
flannel = checks((112, 92, 58), (48, 60, 40), (164, 146, 100), 77)
models = {
    "worker": person(with_(vatnik, opening(), pocket(-10, 118, 9, 9), pocket(10, 118, 9, 9)), vatnik, cloth((50, 48, 44), 1.3, .3, .6, 2), grin_face(stubble=.5), extra=fur_hat, low_sleeve=with_(vatnik, cuff(.9, .07, (60, 54, 38)))),
    "clerk": person(with_(suit, opening((34, 24, 18), (52, 38, 26), 11), pocket(-9, 116, 9, 3), shirt_tie), suit, cloth((62, 50, 40), .7, .12, .6, 33), grin_face((190, 170, 150), eyes=1.1, apart=3.5, tooth=1.0, seed=8), low_sleeve=with_(suit, cuff(.93, .05, (150, 142, 120))), head_shape=(1.08, 1.02, 1.14)),
    "soldier": person(with_(greatcoat, opening((30, 28, 24), (150, 128, 70), 8, 2.4), belt(112)), greatcoat, cloth((58, 58, 46), 1, .3, .6, 79), grin_face((168, 138, 116), eyes=.9, brow=(40, 28, 22), brows=1.6, tilt=.6, moustache=(56, 38, 28), gold=2, seed=12), boots=leather((30, 26, 24), 81), extra=peaked_cap, tail=greatcoat, low_sleeve=with_(greatcoat, cuff(.86, .1, (62, 62, 52))), head_shape=(1.12, 1.18, 1.06)),
    "miner": person(with_(shirt, straps), shirt, denim, grin_face((158, 136, 118), eyes=1.15, apart=4.0, soot=.85, tooth=1.5, missing=((-2, True), (3, False)), seed=16), boots=leather((44, 38, 34), 83), extra=flat_cap, head_shape=(1.12, 1.2, 1.04), wide=1.04),
    "grandpa": person(with_(flannel, opening((40, 36, 28), (150, 140, 116), 10)), flannel, cloth((74, 62, 50), 1.1, .3, .7, 78), grin_face((176, 150, 132), eyes=1.05, brow=(158, 152, 140), brows=1.7, old=.8, beard=(136, 132, 122), missing=((1, True), (-3, True), (-1, False), (4, False)), tooth=1.4, seed=20), boots=cloth((70, 54, 44), .8, .3, .6, 85), extra=bald, hair=None, wide=.94, head_shape=(1.1, 1.1, 1.12)),
    "granny": person(with_(wool, opening((26, 24, 22), (132, 120, 96), 8)), wool, cloth((44, 36, 34), 1, .2, .7, 4), grin_face((180, 156, 138), old=.9, apart=3.6, missing=((2, True),), seed=4), skirt=with_(cloth((48, 40, 52), 1.6, .3, .6, 9), flowers), extra=headscarf, wide=.9, hair=None, head_shape=(1.1, 1.14, 1.06)),
    "nurse": person(with_(white, opening((70, 62, 54), (120, 112, 96), 9), pocket(-9, 118, 8, 8)), white, cloth((60, 50, 46), .8, .2, .6, 87), grin_face((196, 178, 160), eyes=1.2, brow=(70, 44, 30), brows=.8, lips=(132, 20, 22), wide=1.06, seed=24), boots=leather((60, 50, 44), 89), skirt=with_(white, bloody(.4, 91)), extra=nurse_cap, hair=(52, 34, 24), wide=.88, head_shape=(1.06, 1.04, 1.1)),
    "knitter": person(sweater, sweater, denim, grin_face((192, 166, 146), eyes=1.25, apart=3.9, brow=(74, 46, 28), brows=.7, freckles=.7, lips=(104, 34, 30), tooth=1.1, wide=1.04, seed=28), boots=leather((66, 48, 36), 93), extra=long_hair, hair=None, wide=.88, head_shape=(1.06, 1.06, 1.08)),
}
GROUPS = {"men": ["worker", "clerk", "soldier", "miner", "grandpa"], "women": ["granny", "nurse", "knitter"]}   # heads change bodies inside a group

# --- what they turn into ------------------------------------------------------------------------------
flesh = skin((158, 138, 112), .8)
beast = {}
b = beast["body"] = Part((0, 0, 0))
b.tube([(112, -5, 0, 8, 11), (104, -5, 0, 11, 16), (94, -5, 0, 10, 14), (84, -3, 0, 4, 5)], with_(flesh, tears((54, 46, 38), .75, .3, 2), bloody(.42)), ends=(.6, .5))
b.tube([(126, 1, 0, 8, 10), (117, -3, 0, 9, 11), (107, -5, 0, 7.5, 9)], with_(flesh, bloody(.55, 3)), ends=(.7, .7), sides=7)
b.tube([(172, 15, 0, 6, 9), (168, 14, 0, 11, 19), (160, 12, 0, 14.5, 25), (146, 9, 0, 15, 22), (130, 4, 0, 12, 15.5), (121, 1, 0, 8.5, 11)], with_(flesh, ribs, bloody(.38, 5)), px=1.2, ends=(.1, .6), sides=8)
b.tube([(175, 15, 0, 5, 5.4), (170, 14, 0, 6, 6.6), (164, 13, 0, 6.5, 7)], with_(flesh, bloody(.5, 7)), ends=(.6, .3), sides=6)
h = beast["head"] = Part((22, 0, 180))
h.tube([(27, -4, 0, 4, 4), (24.5, -3, 0, 10, 8.4), (18, -1.6, 0, 13, 10.4), (11.5, -1, 0, 12.6, 10.6), (6.4, .2, 0, 12.4, 9.8, {4: 1.5}), (2.8, .6, 0, 12.6, 9.4, {4: 1.6})], scream_face, px=.8, ends=(0, .1))
h.tube([(4.5, -.5, 0, 4, 3), (3, .6, 0, 12.2, 9.0)], throat, px=1.2, ends=(.6, .2))
h.tube([(5, -6, 0, 6, 7.4), (-8, -6.5, 0, 6.4, 7.6), (-15, -8, 0, 5, 6)], throat, px=1.3, ends=(.6, .6), sides=6)
tooth = None
for i in range(11):
    a = math.radians(-78 + 156 * i / 10); long = 7.5 if i % 2 == 0 else 5
    x, y = .6 + 11.6 * math.cos(a) + (1 if abs(a) < .3 else 0), 8.6 * math.sin(a)
    tooth = h.tube([(3.6, x, y, 1.15, 1.15), (3.4 - long, x + .6, y * .97, .15, .15)], fang, px=.9, sides=4, ends=(.2, 0), reuse=tooth)
j = beast["jaw"] = Part((20, 0, 181))
j.tube([(-6, 2, 0, 11.6, 8.8), (-8.4, 2.4, 0, 12.0, 9.0, {4: .8}), (-13, 3, 0, 10.4, 7.6, {4: 1.4}), (-17.5, 4, 0, 6.4, 4.6, {4: 1}), (-18.5, 4, 0, 3, 2)], with_(flesh, bloody(.52, 11), lambda g, c, bb: (mix(c, rgb(84, 22, 18), step(-8.2, -7, g.up)), bb)), px=.9, ends=(.1, .3))
j.tube([(-6.2, 2, 0, 11.2, 8.4), (-10, 2, 0, 5, 3.6), (-10.4, 2, 0, 1, 1)], throat, px=1.2, ends=(.1, .7))
for i in range(9):
    a = math.radians(-70 + 140 * i / 8); long = 6.5 if i % 2 else 4
    x, y = 2 + 10.9 * math.cos(a), 8.0 * math.sin(a)
    j.tube([(-7, x, y, 1.1, 1.1), (-6.8 + long, x + .4, y, .15, .15)], fang, px=.9, sides=4, ends=(.2, 0), reuse=tooth)
seen = {}
for name, side in (("L", -1), ("R", 1)):
    def tube(part, key, rings, *a, **k): seen[key] = part.tube(rings, *a, reuse=seen.get(key), **k)
    up = beast["arm" + name] = Part((12, side * 25, 160))
    tube(up, "arm", [(5, 0, side * -2, 4, 3.4), (1, 0, 0, 7.4, 6), (-14, 0, side * 1.6, 7.2, 6.2), (-36, 0, side * 2.6, 5.4, 4.8), (-42, 0, side * 2.6, 3.4, 3)], with_(flesh, tears((70, 60, 44), .42, .5, 6), bloody(.4, 13)), ends=(.3, .8), sides=6)
    low = beast["fore" + name] = Part((0, side * 2.6, -40), "arm" + name)
    tube(low, "fore", [(2, 0, 0, 3.4, 3), (-4, 0, 0, 6.2, 5.6), (-20, .6, 0, 5.0, 4.4), (-38, 1, 0, 3.4, 3.0), (-41, 1, 0, 2.2, 2)], with_(flesh, bloody(.46, 15)), ends=(.8, .7), sides=6)
    tube(low, "hand", [(-39, 1, 0, 2.6, 2.4), (-45, 1.6, 0, 5.6, 2.8), (-52, 2, 0, 5.8, 2.6), (-54, 2, 0, 4.4, 1.8)], with_(flesh, bloody(.55, 17)), px=1, ends=(.6, .4), sides=6)
    for i, x in enumerate((-2.6, 1.2, 5.0)):
        tube(low, "claw", [(-51, x + .8, 0, 1.5, 1.5), (-60, x + 1.4, side * .4, 1.3, 1.2), (-73 + abs(i - 1) * 3, x + 4.6, side * 1.0, .2, .2)], lambda g: (mix(rgb(134, 112, 88), rgb(26, 18, 14), step(.35, .75, g.along)), None), px=1, sides=4, ends=(.4, 0))
    thigh = beast["leg" + name] = Part((-5, side * 8.6, 98))
    tube(thigh, "leg", [(4, 0, 0, 6, 5), (0, 0, 0, 8.8, 7.6), (-20, 1, 0, 7.8, 6.8), (-42, .6, 0, 5.8, 5.4), (-47, .2, 0, 3.6, 3.4)], with_(flesh, tears((54, 46, 38), .55, .5, 9), bloody(.4, 19)), ends=(.5, .8), sides=6)
    shin = beast["shin" + name] = Part((.2, 0, -45), "leg" + name)
    tube(shin, "shin", [(2, 0, 0, 3.8, 3.6), (-4, 0, 0, 6.6, 5.8), (-20, -.8, 0, 5.4, 4.8), (-44, 0, 0, 3.4, 3.2), (-49, .4, 0, 3, 3)], with_(flesh, bloody(.42, 21)), ends=(.8, .3), sides=6)
    tube(shin, "foot", [(-5, -50.4, 0, 2.6, 3.4), (4, -50, 0, 3.4, 4.6), (14, -51.4, 0, 2, 5.4), (19, -52.4, 0, .8, 4)], with_(flesh, bloody(.5, 23)), axis="x", ends=(.4, .2), sides=6)
models["beast"] = beast

# --- the faraway tree: a leafy forest tree like the others, but its trunk is hollow --------------------
def bark(g):
    wave = g.arc * .16 + (fbm(g.p, .02, 3) - .5) * 5
    ridge = np.abs(((wave + (fbm(np.stack([g.arc * .10, g.up * .025, g.arc * 0], -1), 1, 5) - .5) * 5) % 1) - .5) * 2
    crack = step(.55, .75, fbm(np.stack([g.arc * .05, g.up * .13, g.arc * 0 + 2], -1), 1, 8))
    plate = np.clip(step(.16, .5, ridge) - crack * .7, 0, 1)
    color = mix(rgb(30, 23, 18), rgb(138, 114, 94), plate * (.55 + .6 * fbm(g.p, .12, 6)))
    color = mix(color, rgb(74, 82, 50), step(.55, .75, fbm(g.p, .018, 9)) * .45)
    return color, plate * 5
def hollow(g, color, bump):
    d = np.hypot(g.across / 40, (g.up - 98) / 92) + (fbm(g.p, .05, 12) - .5) * .16
    on = g.front > .15
    rim = step(1.28, 1.05, d) * on
    color = mix(color, rgb(82, 60, 44) * (.5 + .9 * fbm(g.p, .1, 13))[..., None], rim)
    color = mix(color, rgb(9, 5, 6), step(1.05, .86, d) * on)
    return color, bump * (1 - rim)
def leaves(light, seed):
    n = 92
    r = np.random.default_rng(seed); color, alpha, height = np.zeros((n, n, 3)), np.zeros((n, n)), np.zeros((n, n))
    yy, xx = np.mgrid[0:n, 0:n]
    twigs = [(n / 2, n / 2, math.radians(a), 40) for a in r.uniform(0, 360, 9)]
    for x, y, a, l in twigs:
        for t in np.linspace(0, l, 60):
            px_, py = int(x + math.cos(a) * t), int(y + math.sin(a + t * .008) * t)
            if 0 <= px_ < n and 0 <= py < n: color[py, px_], alpha[py, px_] = rgb(74, 62, 44) * light, 1
    for _ in range(330):
        rad, a = 43 * math.sqrt(r.random()), r.uniform(0, 2 * math.pi)
        x, y, turn, size = n / 2 + math.cos(a) * rad, n / 2 + math.sin(a) * rad, r.uniform(0, 6.28), r.uniform(3.0, 5.6)
        u, v = (xx - x) * math.cos(turn) + (yy - y) * math.sin(turn), -(xx - x) * math.sin(turn) + (yy - y) * math.cos(turn)
        shape = (np.abs(v) < size * .62 * np.clip(1 - np.abs(u / size) ** 1.7, 0, 1))
        tone = mix(rgb(52, 70, 38), rgb(128, 146, 84), np.array(r.random() ** 1.4)) if r.random() > .04 else rgb(178, 180, 112)
        color[shape] = tone * light * r.uniform(.75, 1.15); alpha[shape] = 1
        color[shape & (np.abs(v) < .5)] *= .72
    return finish(color, alpha)
trunk = with_(bark, hollow)
t = Part((0, 0, 0))
t.tube([(330, 0, 0, 50, 48), (200, 2, 0, 58, 56), (90, 3, 0, 70, 66), (25, 3, 0, 86, 80), (-25, 3, 0, 108, 100)], trunk, px=2.7, sides=9, ends=(0, .25), square=2)
t.tube([(780, 16, -10, 16, 15), (560, 14, -8, 32, 30), (330, 0, 0, 50, 48)], bark, px=3.2, sides=8, ends=(0, 0), square=2)
branch = None
r = np.random.default_rng(5)
tips = []
for i, (z, a, out, rise) in enumerate(((360, 20, 260, 130), (400, 100, 280, 110), (430, 190, 270, 120), (460, 285, 270, 110), (520, 60, 240, 160), (560, 150, 230, 150), (590, 240, 230, 170), (620, 330, 220, 170))):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
    branch = t.tube([(z + rise, 10 + c * out, s * out, 3, 3), (z + rise * .5, 8 + c * out * .5, s * out * .5, 8, 8), (z, 6 + c * 20, s * 20, 13, 13)], bark, px=3.4, sides=5, ends=(0, .3), square=2, reuse=branch)
    tips.append((10 + c * out, s * out, z + rise))
greens = [[atlas.add(leaves(k, 40 + i * 5 + n)) for n in range(2)] for i, k in enumerate((.42, .62, .84))]
spots = []
for i in range(104):
    a, up, d = r.uniform(0, 2 * math.pi), r.uniform(-1, 1), r.uniform(.55, 1.0) ** .5
    flat = math.sqrt(1 - up * up)
    spots.append((10 + math.cos(a) * flat * 345 * d, math.sin(a) * flat * 345 * d, 690 + up * (290 if up > 0 else 250) * d, d, up))
for x, y, z, d, up in spots:
    n = np.array([x - 10, y, (z - 690) * .9]); n = n / (np.linalg.norm(n) + 1e-9) + r.uniform(-.6, .6, 3); n /= np.linalg.norm(n)
    right = np.cross(n, [0, 0, 1]); right /= np.linalg.norm(right) + 1e-9; upv = np.cross(right, n)
    turn, size = r.uniform(-.7, .7), r.uniform(85, 125)
    rr, uu = right * math.cos(turn) + upv * math.sin(turn), upv * math.cos(turn) - right * math.sin(turn)
    level = 2 if up > .25 and d > .8 else 0 if up < -.35 or d < .8 else 1
    t.card((x, y, z), rr * size, uu * size, greens[level][int(r.integers(2))])
models["tree"] = {"body": t}

atlas.pack()

# --- files -----------------------------------------------------------------------------------------------
def number(v): v = round(float(v), 2); return str(int(v)) if v == int(v) else f"{v:g}"
def lua():
    out = ["-- Made by tools/smilers_art.py. Per part: its joint, the part it hangs on, and its surfaces.",
           "-- A surface: rows, columns, its place in the picture (left, top, right, bottom), how far down the picture each row is, corners (x,y,z).", "return {", "  groups = { " + ", ".join(f"{k} = {{ {', '.join(chr(34) + w + chr(34) for w in v)} }}" for k, v in GROUPS.items()) + " },"]
    for name, parts in models.items():
        out.append(f"  {name} = {{")
        for part, p in parts.items():
            out.append(f"    {part} = {{ joint = {{ {', '.join(number(v) for v in p.joint)} }}, " + (f'parent = "{p.parent}", ' if p.parent else "") + "surfaces = {")
            for points, index in p.grids:
                steps = np.linalg.norm(np.diff(points, axis=0), axis=2).mean(axis=1); v = np.concatenate([[0], np.cumsum(steps)]) / steps.sum()
                out.append(f"      {{ {points.shape[0]}, {points.shape[1]}, {{ {', '.join(f'{x:.5f}' for x in atlas.uv[index])} }}, {{ {', '.join(f'{x:.3g}' for x in v)} }}, {{ " + ",".join(number(x) for x in points.reshape(-1)) + " } },")
            out.append("    } },")
        out.append("  },")
    return "\n".join(out + ["}", ""])
(ROOT / "Scripts").mkdir(parents=True, exist_ok=True); (ROOT / "art").mkdir(exist_ok=True)
(ROOT / "Scripts" / "models.lua").write_text(lua())
Image.fromarray(atlas.image, "RGBA").resize((WIDTH * UPSCALE, atlas.high * UPSCALE), Image.NEAREST).save(ROOT / "art" / "smilers.png", optimize=True)
print("picture", WIDTH, "x", atlas.high, "used to row", atlas.used, "| corners:", {k: sum(g[0].shape[0] * g[0].shape[1] for p in v.values() for g in p.grids) for k, v in models.items()})

# --- a picture to check them, drawn without the game --------------------------------------------------------
def turn(p, pitch=0, yaw=0, roll=0):
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    c, s = math.cos(math.radians(pitch)), math.sin(math.radians(pitch)); x, z = x * c - z * s, x * s + z * c
    c, s = math.cos(math.radians(roll)), math.sin(math.radians(roll)); y, z = y * c - z * s, y * s + z * c
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)); return np.stack([x * c - y * s, x * s + y * c, z], -1)
def render(figures, w, h, scale, back=(58, 60, 60)):
    img, depth = np.full((h, w, 3), back, np.uint8), np.full((h, w), -1e9)
    for model, (ox, oz), yaw, pose, light in figures:
        parts = models[model]
        for name, p in parts.items():
            for points, index in p.grids:
                q, hang = points, name
                while hang:
                    q = turn(q, *pose.get(hang, (0, 0, 0))) + np.array(parts[hang].joint, float); hang = parts[hang].parent
                q = turn(q, yaw=yaw)
                sx, sy, sd = ox - q[..., 1] * scale, oz - q[..., 2] * scale, q[..., 0]
                u0, v0, u1, v1 = atlas.uv[index]
                steps = np.linalg.norm(np.diff(points, axis=0), axis=2).mean(axis=1); v = np.concatenate([[0], np.cumsum(steps)]) / steps.sum()
                rows, cols = points.shape[:2]
                for r_ in range(rows - 1):
                    for c_ in range(cols - 1):
                        quad = [(r_, c_), (r_, c_ + 1), (r_ + 1, c_ + 1), (r_ + 1, c_)]
                        P = [(sx[i], sy[i], sd[i], u0 + (u1 - u0) * i[1] / (cols - 1), v0 + (v1 - v0) * v[i[0]]) for i in quad]
                        for a, b_, c in ((P[0], P[1], P[2]), (P[0], P[2], P[3])):
                            area = (b_[0] - a[0]) * (c[1] - a[1]) - (b_[1] - a[1]) * (c[0] - a[0])
                            if abs(area) < 1e-6: continue
                            x0, x1 = max(0, int(min(a[0], b_[0], c[0]))), min(w - 1, int(max(a[0], b_[0], c[0])) + 1)
                            y0, y1 = max(0, int(min(a[1], b_[1], c[1]))), min(h - 1, int(max(a[1], b_[1], c[1])) + 1)
                            if x0 > x1 or y0 > y1: continue
                            X, Y = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
                            k1 = ((X - a[0]) * (c[1] - a[1]) - (Y - a[1]) * (c[0] - a[0])) / area
                            k2 = ((b_[0] - a[0]) * (Y - a[1]) - (b_[1] - a[1]) * (X - a[0])) / area
                            k0 = 1 - k1 - k2; Z = k0 * a[2] + k1 * b_[2] + k2 * c[2]
                            U = np.clip(((k0 * a[3] + k1 * b_[3] + k2 * c[3]) * WIDTH).astype(int), 0, WIDTH - 1)
                            V = np.clip(((k0 * a[4] + k1 * b_[4] + k2 * c[4]) * atlas.high).astype(int), 0, atlas.high - 1)
                            tex = atlas.image[V, U]
                            ok = (k0 >= -1e-6) & (k1 >= -1e-6) & (k2 >= -1e-6) & (Z > depth[y0:y1 + 1, x0:x1 + 1]) & (tex[..., 3] > 90)
                            depth[y0:y1 + 1, x0:x1 + 1][ok] = Z[ok]
                            img[y0:y1 + 1, x0:x1 + 1][ok] = (tex[..., :3] * light)[ok].clip(0, 255)
    return Image.fromarray(img)
if len(sys.argv) > 1:
    walk = {"legL": (16, 0, 0), "legR": (-14, 0, 0), "shinL": (-6, 0, 0), "shinR": (-14, 0, 0), "armL": (-10, 0, 0), "armR": (10, 0, 0), "foreL": (8, 0, 0), "foreR": (14, 0, 0), "head": (0, 0, 8)}
    run = {"legL": (44, 0, 0), "legR": (-26, 0, 0), "shinL": (-34, 0, 0), "shinR": (-40, 0, 0), "armL": (62, 0, 0), "armR": (24, 0, 0), "foreL": (34, 0, 0), "foreR": (40, 0, 0), "head": (8, 0, 0), "jaw": (-14, 0, 0)}
    small = {**walk, "legL": (6, 0, 0), "legR": (-6, 0, 0), "shinR": (-4, 0, 0)}
    s = 2.05
    people = list(GROUPS["men"] + GROUPS["women"])
    render([(who, (95 + i * 145, 420), (12, -14, 6, -10)[i % 4], small if who in ("granny", "nurse", "soldier") else {**walk, "head": (0, 0, (-9, 6, 11, -5)[i % 4])}, 1.25) for i, who in enumerate(people)], 1200, 450, s).save(sys.argv[1])
    render([(who, (110 + (i % 4) * 210, 640 + (i // 4) * 290), (8, -12, 5, -6)[i % 4], {"head": (0, 0, (5, -6, 8, -4)[i % 4])}, 1.25) for i, who in enumerate(people)][:4], 860, 290, 3.6).save(sys.argv[1].replace(".png", "-faces.png"))
    render([(who, (110 + (i % 4) * 210, 640), (8, -12, 5, -6)[i % 4], {"head": (0, 0, (5, -6, 8, -4)[i % 4])}, 1.25) for i, who in enumerate(people[4:])], 860, 290, 3.6).save(sys.argv[1].replace(".png", "-faces2.png"))
    render([("beast", (170, 450), 18, run, 1.25), ("beast", (420, 450), 78, run, 1.25)], 620, 480, s).save(sys.argv[1].replace(".png", "-beast.png"))
    render([("tree", (330, 740), 10, {}, 1.2), ("clerk", (640, 740), 0, {}, 1.2)], 720, 790, .74, (128, 130, 126)).save(sys.argv[1].replace(".png", "-tree.png"))
