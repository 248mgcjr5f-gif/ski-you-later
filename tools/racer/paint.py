"""Materials. Every function works on points, so nothing depends on the UV map."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from sdf import *
from body import loc, B, OUT, SIDES, protector
import gear as G
FONT = "/usr/share/fonts/opentype/inter/Inter-BoldItalic.otf"
mix = lambda a, b, t: a + (b - a) * (t[:, None] if np.ndim(a) == 2 or np.ndim(b) == 2 or np.size(a) == 3 else t)
col = lambda n, *c: np.tile(np.array(c, F), (n, 1))

def text(msg, u, v, w, h):
    """1 where the point (u right, v up, both 0..1 across the box) is on a letter."""
    f = ImageFont.truetype(FONT, 220); l, t, r, b = f.getbbox(msg)
    im = Image.new("L", (r - l + 8, b - t + 8)); ImageDraw.Draw(im).text((4 - l, 4 - t), msg, font=f, fill=255); a = np.asarray(im, F) / 255
    x, y = (u * a.shape[1]).astype(int), ((1 - v) * a.shape[0]).astype(int)
    ok = (u > 0) & (u < 1) & (v > 0) & (v < 1); o = np.zeros(len(u), F); o[ok] = a[y[ok], x[ok]]; return o

def scratches(p, n=3):
    s = 0
    for i in range(n):
        a = i * 1.9 + 0.4; d = np.array([np.cos(a), np.sin(a * 1.7), np.sin(a)], F); d /= np.linalg.norm(d)
        q = p + d * ((p @ d)[:, None] * -0.96); s = np.maximum(s, step(0.80, 0.86, noise(q * 900 + i * 31)) * step(0.5, 0.7, noise(p * 40 + i * 9)))
    return s

# --- Gear: returns albedo(3), tint(1), rough, metal, height in metres --------
def gear_material(mat, name, p):
    n = len(p); H = G.head(p); f = G.foot(p); k = G.shin(p); z0 = np.zeros(n, F)
    a, tint, rough, metal, h = col(n, .05, .05, .055), z0.copy(), np.full(n, .5, F), z0.copy(), z0.copy()
    if mat == "skin":
        a = col(n, .72, .47, .36); red = bump(np.abs(H[:, 0]) - .042, .02) * bump(H[:, 1] + .035, .022) + bump(ln(H - G.V(0, -.026, -.106)), .013)
        a = mix(a, np.array([.70, .30, .24], F), np.clip(red, 0, 1) * .55)
        l = step(.0012, -.0008, G.lips(H)); a = mix(a, np.array([.55, .22, .20], F), l * .8); a *= (0.90 + .2 * fbm(p * 160, 3))[:, None]
        a = mix(a, np.array([.30, .20, .16], F), step(.55, .75, noise(p * 1500)) * step(-.045, -.07, H[:, 1]) * (1 - l) * .35)
        rough[:] = .48 - .15 * l; h = .00025 * noise(p * 900)
    elif mat == "helmet":
        tint[:] = 1; a[:] = .92; x = np.abs(H[:, 0]); s = H[:, 2] * .8 + H[:, 1] * 1.0
        white = step(.0008, -.0008, np.abs(x - .030) - .0042) + step(.0006, -.0006, np.abs(s - .046) - .010) * step(.05, .06, x) * step(-.045, -.040, H[:, 1])
        dark = step(.0006, -.0006, .062 - s - .10) * 0 + step(.0008, -.0008, s + .012 - .9 * np.maximum(0, .06 - x)) * step(.0, .02, x)
        a = mix(a, np.array([.035, .038, .048], F), np.clip(dark, 0, 1)); tint *= 1 - np.clip(dark, 0, 1)
        a = mix(a, np.array([.93, .94, .95], F), np.clip(white, 0, 1)); tint *= 1 - np.clip(white, 0, 1)
        t = text("KITE", .5 - np.sign(H[:, 0]) * (H[:, 2] - .030) * 1 / .085, (H[:, 1] + .062) / .026, 0, 0) * step(.06, .07, x)
        a = mix(a, np.array([.95, .95, .95], F), t); tint *= 1 - t
        sc = scratches(p); rough = .13 + .12 * fbm(p * 30, 3) + .25 * sc; h = -.0001 * sc
        inner = step(-.004, -.007, G.dome(H)); a = mix(a, np.array([.03, .03, .035], F), inner); tint *= 1 - inner; rough = mix(rough, np.full(n, .95, F), inner)
        line = np.abs(np.abs(H[:, 1] + .038) - .0) - .0; h -= .0006 * bump(line, .0011) * step(.055, .065, x) * step(.0, .02, H[:, 2])
    elif mat == "rubber":
        rough = .55 + .2 * noise(p * 200); a[:] = .028
    elif mat == "lens":
        t = np.clip((H[:, 1] + .035) / .09 + .5 * H[:, 0], 0, 1); a = mix(col(n, 1.0, .30, .06), np.array([.75, .10, .55], F), step(.25, .95, t)); a = mix(a, np.array([.15, .25, .95], F), step(.85, 1.25, t))
        metal[:] = 1; rough = .045 + .03 * fbm(p * 60, 2) + .12 * scratches(p, 2)
    elif mat == "frame":
        a[:] = .90; dark = step(.0012, -.0012, -(G.gmask(H, .0045))); a = mix(a, np.array([.04, .04, .045], F), dark); rough[:] = .32
    elif mat == "strap":
        a[:] = .04; y = H[:, 1] - .014 - .10 * np.maximum(0, H[:, 2]); ang = np.arctan2(H[:, 0], H[:, 2])
        tint = step(.0006, -.0006, np.abs(np.abs(y) - .0135) - .0018); a = mix(a, np.array([.95, .95, .95], F), tint)
        u = np.mod(ang * .62 * 1.0 + .5, 1.0); t = text("KITE", (u - .28) / .44, (y + .0085) / .017, 0, 0) * step(.05, .06, np.abs(H[:, 0])); a = mix(a, np.array([.9, .9, .9], F), t)
        rough[:] = .85; h = .00025 * np.sin(y * 5200) + .0002 * np.sin(ang * 420)
    elif mat == "cloth":
        a[:] = .055; a[:, 2] += .02; st = step(.0006, -.0006, np.abs(np.abs(H[:, 1] + .098) - .004) - .0012); a = mix(a, np.array([.9, .9, .9], F), st); rough[:] = .93
        h = .00035 * np.sin(np.arctan2(H[:, 0], H[:, 2]) * 260)
    elif mat in ("shell", "cuff"):
        tint[:] = 1; a[:] = .93; low = mat == "shell"
        if low:
            d = step(.0006, -.0006, f[:, 1] + .088 - .02 * np.sin(f[:, 2] * 14)); a = mix(a, np.array([.035, .036, .042], F), d); tint *= 1 - d
            scuff = step(.55, .75, fbm(p * 38, 4)) * step(-.10, -.17, f[:, 2]) * step(-.05, -.08, f[:, 1])
            a = mix(a, np.array([.42, .42, .43], F), scuff * .5); tint *= 1 - scuff * .5
        else:
            v = OUT["shin_r"]; s = k[:, 1]; d = step(.0008, -.0008, s - .30 + k[:, 2] * .7); a = mix(a, np.array([.035, .036, .042], F), d); tint *= 1 - d
            w = step(.0008, -.0008, np.abs(s - .312 + k[:, 2] * .7) - .0045); a = mix(a, np.array([.95, .95, .95], F), w); tint *= 1 - w
            h -= .0008 * bump(np.abs(k[:, 0]) - .036, .0013) * step(.01, .02, k[:, 2]) * step(.23, .25, s) * step(.42, .40, s)
        sc = scratches(p); rough = .24 + .14 * fbm(p * 45, 3) + .3 * sc; h = h - .00012 * sc
    elif mat == "sole":
        a[:] = .05; w = step(.45, .8, fbm(p * 60, 3)); a = mix(a, np.array([.22, .22, .23], F), w * .5); rough[:] = .75
    elif mat == "liner":
        a[:] = .05; rough[:] = .95; h = .0008 * np.sin(np.arctan2(k[:, 0], k[:, 2]) * 34) * 0 + .0004 * noise(p * 700)
    elif mat == "webbing":
        a[:] = .035; ed = step(.0008, -.0008, np.abs(np.abs(k[:, 1] - .218 - .20 * k[:, 2]) - .0135) - .0015) if name == "powerstrap" else z0; tint = ed; a = mix(a, np.array([.95, .95, .95], F), ed)
        rough[:] = .88; h = .0003 * np.sin(p[:, 1] * 3600) * np.sin((p[:, 0] + p[:, 2]) * 2600)
    elif mat == "steel":
        a[:] = .62; metal[:] = 1; rough = .26 + .2 * noise(p * np.array([90, 1400, 90], F)) + .1 * fbm(p * 60, 2)
        if name == "ladders": h = .0007 * np.sign(np.sin((p[:, 0] * .8 - p[:, 2]) * 1500))
    elif mat in ("plate", "binding"):
        a[:] = .055 if mat == "binding" else .11; rough = .33 + .2 * fbm(p * 70, 3); metal[:] = 0 if mat == "binding" else .85
        if mat == "binding":
            t = step(.0008, -.0008, np.abs(f[:, 1] + .083) - .005) * step(.020, .021, np.abs(f[:, 0])); tint = t; a = mix(a, np.array([.95, .95, .95], F), t)
    elif mat == "leather":
        q = G.hand(p); o, y, fr = q[:, 0] * G.HO, q[:, 1], -q[:, 2]
        cell = fbm(p * 620, 2); h = .00035 * step(.35, .6, cell); rough = .46 + .22 * cell
        back = step(-.001, .001, o - .022) * step(-.036, -.034, -np.abs(y)); tint = back * step(-.030, -.028, fr) * step(.022, .020, fr); a = mix(a, np.array([.93, .93, .93], F), tint)
        palm = step(-.012, -.016, o); a = mix(a, np.array([.11, .11, .115], F), palm)
        for e in (o - .022, fr + .029, fr - .021):
            h -= .0010 * bump(e, .0012); st = bump(np.abs(e) - .0030, .0006) * step(-.2, .2, np.sin((y + fr) * 2100)); a = mix(a, np.array([.55, .55, .55], F), st * .7)
        h -= .0009 * (bump(np.mod(fr + .5, .0125) - .006, .0012)) * step(.0, .01, fr) * step(-.01, .0, -np.abs(o - .02) + .02) * .5
    elif mat == "cuffcloth":
        s = loc(p, "fore_r")[:, 1]; a[:] = .045; b = step(.0006, -.0006, np.abs(s - .152) - .006); tint = b; a = mix(a, np.array([.95, .95, .95], F), b); rough[:] = .8; h = .0004 * noise(p * 500)
    elif mat == "carbon": a, rough, h = carbon(p)
    elif mat == "pole":
        q = G.hand(p); y = q[:, 1]; a, rough, h = carbon(p, 1500)
        grip = step(.0785, .0775, y); a = mix(a, np.array([.03, .03, .032], F), grip); rough = mix(rough, np.full(n, .7, F), grip); h = mix(h, .0010 * np.sin(y * 900), grip)
        band = step(.001, -.001, np.abs(y - .22) - .07); tint = band; a = mix(a, np.array([.95, .95, .95], F), band)
        th = np.arctan2(q[:, 2], q[:, 0] - 0) ; w = step(.001, -.001, np.abs(np.abs(y - .22) - .080) - .004); a = mix(a, np.array([.95, .95, .95], F), w)
        t = step(1.124, 1.126, y); metal = t; a = mix(a, np.array([.6, .6, .6], F), t); rough = mix(rough, np.full(n, .3, F), t); tint *= 1 - t
    elif mat == "ski":
        x = p[:, 0] - B["foot_r"][0][0]; z = p[:, 2] - B["foot_r"][0][2]; u = (z - G.SKI_L[0]) / (G.SKI_L[1] - G.SKI_L[0]); hw = np.interp(u, np.linspace(0, 1, 200), G.ski_width(np.linspace(0, 1, 200)))
        rise = np.interp(u, np.linspace(0, 1, 400), [.075 * np.clip((i - .86) / .14, 0, 1) ** 2.1 + .012 * step(.05, 0., np.array(i)) for i in np.linspace(0, 1, 400)]); y = p[:, 1] - .002 - rise
        tint[:] = 1; a[:] = .95
        facet = np.mod(z * 3.1 + x * 7.0, 1.0); g2 = np.mod(z * 3.1 - x * 9.0 + .3, 1.0)
        a *= (.70 + .30 * step(.48, .52, facet) * step(.62, .58, g2) + .12 * step(.5, .52, g2))[:, None]
        dk = step(.001, -.001, np.abs(u - .43) - .20 - x * 1.2); a = mix(a, np.array([.04, .042, .05], F), dk); tint *= 1 - dk
        wl = step(.001, -.001, np.abs(np.abs(u - .43) - .215 - x * 1.2) - .0045); a = mix(a, np.array([.95, .95, .95], F), wl); tint *= 1 - wl
        for msg, zc, w in (("LARCH", -.62, .30), ("GS 188", .50, .20)):   # Read from the tail.
            t = text(msg, (zc + w / 2 - z) / w, .5 - x / .052 * 1.0 * -1 * -1, 0, 0); a = mix(a, np.array([.96, .96, .96], F), t); tint *= 1 - t
        side = step(.96, .985, np.abs(x) / hw); a = mix(a, np.array([.03, .03, .03], F), side); tint *= 1 - side
        edge = side * step(.0030, .0024, y); a = mix(a, np.array([.65, .65, .66], F), edge); metal = edge
        base = step(.0008, .0002, y) * (1 - side); a = mix(a, np.array([.03, .03, .035], F), base); tint *= 1 - base
        rough = .16 + .15 * fbm(p * 25, 3) + .25 * scratches(p); rough = mix(rough, np.full(n, .28, F), edge)
        st = np.zeros(n, F)
    # Snow packed around the boots and bindings.
    if mat in ("shell", "sole", "plate", "binding", "springs", "ski"):
        near = step(.36, .16, np.abs(f[:, 2] + .03)); low = step(-.03, -.145, f[:, 1])
        up = np.clip(step(.74, .90, .45 * fbm(p * 60 + 3, 4) + .35 * fbm(p * 420, 3) + .34 * low * near + .10 * near) * .85 + .12 * step(.55, .8, fbm(p * 900, 2)) * low, 0, 1)
        a = mix(a, np.array([.93, .95, .98], F), up * .9); tint *= 1 - up * .9; metal *= 1 - up; rough = mix(rough, np.full(n, .8, F), up); h = h + .0012 * up
    return np.clip(a, 0, 1), np.clip(tint, 0, 1), np.clip(rough, .03, 1), np.clip(metal, 0, 1), h

def carbon(p, f=900.0):
    u, v = (p[:, 0] + p[:, 1]) * f, (p[:, 2] - p[:, 1] * .4) * f; i, j = np.floor(u / np.pi), np.floor(v / np.pi)
    over = np.mod(i + j, 4) < 2; a = np.where(over, .5 + .5 * np.sin(u), .5 + .5 * np.sin(v))
    return np.tile((.022 + .055 * a)[:, None], (1, 3)).astype(F), (.20 + .10 * a).astype(F), (.0001 * a).astype(F)

# --- The race suit ------------------------------------------------------------
def regions(p, w):
    """Zone weights: primary, dark, bib. The rest is white. Plus height."""
    h, s, c = loc(p, "hips"), loc(p, "spine"), loc(p, "chest"); n = len(p); E = .0007
    on = lambda d: step(E, -E, d)
    x = np.abs(p[:, 0]); torso = w["hips"] + w["spine"] + w["chest"]
    dark, white = np.zeros(n, F), np.zeros(n, F); height = np.zeros(n, F); seam = []
    # Torso: dark flanks that sweep in at the waist.
    t = (p - B["hips"][0]) @ B["spine"][1][:, 1]
    flank = .118 + .035 * np.cos((t - .16) * 9) - x
    fl = step(.45, .55, torso); dark = np.maximum(dark, on(flank) * fl); seam.append((flank, fl))
    white = np.maximum(white, on(np.abs(flank + .008) - .0032) * fl)
    for m, sd in SIDES:
        q, k = loc(p, "thigh_" + m), loc(p, "shin_" + m); v = OUT["thigh_" + m]; wl = step(.45, .55, w["thigh_" + m] + w["shin_" + m]); wt = step(.4, .6, w["thigh_" + m])
        o, fr, sa = q[:, 0] * v, -q[:, 2], q[:, 1]
        inner = o + .018 + .020 * np.sin(sa * 11); dark = np.maximum(dark, on(inner) * wl * step(.43, .42, sa)); seam.append((inner, wl * step(.42, .40, sa)))
        # Three slashes round the thigh, fading into dots towards the knee.
        d = sa - .55 * fr * .6 + .35 * np.minimum(o, .03)
        for cc, hw in ((.205, .015), (.243, .010), (.272, .006)): white = np.maximum(white, on(np.abs(d - cc) - hw) * wt * (1 - on(inner)))
        a = np.arctan2(o, fr); gu, gv = a * 7.0, (d - .30) * 105; row = np.floor(gv); cu = np.mod(gu + .5 * np.mod(row, 2), 1) - .5; cv = np.mod(gv, 1) - .5
        rad = .62 * step(.285, .40, d); dots = step(.03, -.03, np.hypot(cu, cv) - rad) * step(.285, .295, d); ks = step(.4, .6, w["shin_" + m]); dark = np.maximum(dark, np.maximum(dots * wt, ks) * (1 - 0)); 
        white = np.where(ks > .5, on(np.abs(k[:, 1] - .085 + .25 * k[:, 2]) - .004) * ks, white)
        # Kneepad quilting.
        kp = step(.055, .040, ln(np.stack([k[:, 0], k[:, 1] - .005], 1))) * step(-.005, -.02, k[:, 2]); height += .0016 * np.abs(np.sin(k[:, 1] * 260)) * kp
        # Arms
        q2, f2 = loc(p, "upper_" + m), loc(p, "fore_" + m); wa = step(.4, .6, w["upper_" + m]); wf = step(.4, .6, w["fore_" + m])
        ia = -q2[:, 2] - .012 - .012 * np.sin(q2[:, 1] * 16); dark = np.maximum(dark, on(-ia) * wa); seam.append((ia, wa))
        d2 = q2[:, 1] + .5 * q2[:, 2]; 
        for cc, hw in ((.135, .011), (.165, .007), (.187, .004)): white = np.maximum(white, on(np.abs(d2 - cc) - hw) * wa * (1 - on(-ia)))
        dark = np.maximum(dark, on(.085 - f2[:, 1] + .3 * f2[:, 2]) * wf); white = np.maximum(white, on(np.abs(f2[:, 1] - .078 - .3 * f2[:, 2]) - .003) * wf)
        # Folds where the joints bend, and at the hip and shoulder.
        for q3, sc, wd, am, ww, sg in ((q, .425, .070, .0030, w["thigh_" + m] + w["shin_" + m], -1), (q, .03, .085, .0034, w["thigh_" + m] + .5 * w["hips"], 1), (f2, .0, .055, .0026, w["fore_" + m] + w["upper_" + m], 1), (q2, .015, .06, .0024, w["upper_" + m] + .5 * w["chest"], 1)):
            ang = np.arctan2(q3[:, 0], q3[:, 2]); wob = noise(np.stack([ang * 1.3, q3[:, 1] * 9, ang * 0 + sc * 50], 1))
            r = 1 - np.abs(2 * noise(np.stack([np.sin(ang) * 1.1, q3[:, 1] * 62 + wob * 3.2, np.cos(ang) * 1.1 + sc * 90], 1)) - 1)
            inside = step(-.01, .04, -q3[:, 2] * sg + .012); height += am * r * r * bump(q3[:, 1] - sc, wd) * np.clip(ww, 0, 1) * (.35 + .65 * inside)
    r = 1 - np.abs(2 * noise(np.stack([p[:, 0] * 7, t * 40 + 2.5 * noise(p * 11), p[:, 2] * 7], 1)) - 1)
    height += .0022 * r * r * bump(t - .13, .09) * torso * (.4 + .6 * step(.04, .10, x)); height += .0011 * (fbm(p * 13, 3) - .5)
    # Back protector plates, just visible through the cloth.
    pr = protector(p); height += pr * (.0012 * step(-.6, .2, np.sin(t * 150)) )
    # Zip at the front.
    front = step(.0, .03, -c[:, 2]) * step(.5, .6, w["chest"] + w["spine"]); height += .0012 * step(.0045, .0035, np.abs(p[:, 0])) * front
    # Start bib: a separate layer, so it has its own edge and looser folds.
    side = x - .148; bt = np.maximum(t - .455 + .55 * np.maximum(0, .085 - x) * step(.02, -.02, c[:, 2]) * .8, .115 - t); bibd = np.maximum(bt, side); bib = on(bibd) * step(.45, .55, w["spine"] + w["chest"] + w["hips"])
    rb = 1 - np.abs(2 * noise(np.stack([p[:, 0] * 10 + t * 6, t * 17 + 3 * noise(p * 8), p[:, 2] * 5 + 7], 1)) - 1)
    height = height * (1 - bib * .75) + bib * (.0030 + .0028 * rb ** 3 + .0008 * bump(bibd + .005, .0018) - .0009 * bump(bibd + .0085, .0010))
    for e, m in seam:
        height -= .0010 * bump(e, .0014) * m * (1 - bib); height += .0004 * bump(np.abs(e) - .0036, .0010) * m * (1 - bib)
    white *= 1 - bib; dark *= (1 - bib) * (1 - white); prim = (1 - white) * (1 - dark) * (1 - bib)
    return prim, dark, bib, height
