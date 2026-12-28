"""Everything a racer wears and carries, for the right-hand side. The left side
is a mirror image. Each part is a list of (material, distance function)."""
import numpy as np
from sdf import *
from body import loc, at, B, OUT
import body

V = lambda *a: np.array(a, F)
s_ = "r"
HO = float(np.sign(B["hand_r"][1][0, 0]))   # Local X that points away from the body.

# --- Head ------------------------------------------------------------------
HC, HR = V(0, 0.026, 0.014), (0.113, 0.121, 0.139)

def head(p): return loc(p, "head")
def skull(q):
    ax = np.abs(q[:, :1]); m = np.concatenate([ax, q[:, 1:]], 1)
    return many([ell(q - V(0, 0.01, 0.005), (0.074, 0.104, 0.092)),
                 ell(q - V(0, -0.062, -0.030), (0.052, 0.048, 0.056)),
                 ell(m - V(0.036, -0.030, -0.062), (0.026, 0.026, 0.024))], 0.03)
def face(p):
    q = head(p); ax = np.abs(q[:, :1]); m = np.concatenate([ax, q[:, 1:]], 1)
    d = skull(q)
    d = smin(d, cap(q, (0, 0.005, -0.088), (0, -0.026, -0.106), 0.007, 0.0105), 0.014)
    d = smin(d, ell(m - V(0.011, -0.029, -0.096), (0.008, 0.007, 0.009)), 0.008)
    d = smin(d, ell(q - V(0, -0.0535, -0.0885), (0.023, 0.0058, 0.0085)), 0.006)
    d = smin(d, ell(q - V(0, -0.0650, -0.0870), (0.019, 0.0066, 0.0085)), 0.006)
    d = smin(d, ell(q - V(0, -0.0905, -0.0700), (0.026, 0.017, 0.016)), 0.030)
    d = d + 0.0025 * bump(q[:, 1] + 0.0590, 0.0022) * step(0.028, 0.016, ax[:, 0]) * step(-0.07, -0.08, q[:, 2])
    return smax(d, np.where(q[:, 1] > -0.02, gshell(q) + 0.012, -1.0), 0.006)   # Nothing pokes through the lens.
def lips(q): return np.minimum(ell(q - V(0, -0.0535, -0.0885), (0.024, 0.0062, 0.011)), ell(q - V(0, -0.0650, -0.0870), (0.020, 0.0070, 0.011)))
def dome(q):
    m = np.concatenate([np.abs(q[:, :1]), q[:, 1:]], 1)
    d = ell(q - HC, HR)
    d = smin(d, ell(m - V(0.060, -0.034, 0.012), (0.044, 0.066, 0.066)), 0.05)
    return smin(d, ell(q - V(0, -0.012, 0.075), (0.074, 0.075, 0.062)), 0.05)   # Occiput.
def opening(q):
    # Face port: wide at the goggles, narrowing beside the cheeks.
    w = 0.093 + 0.10 * np.minimum(0, q[:, 1] + 0.01)
    side = np.maximum(np.abs(q[:, 0]) - w, q[:, 1] - 0.062)
    side = np.where((np.abs(q[:, 0]) > w - 0.03) & (q[:, 1] > 0.032), np.hypot(np.maximum(np.abs(q[:, 0]) - w + 0.03, 0), np.maximum(q[:, 1] - 0.032, 0)) - 0.03, side)
    return np.maximum(side, q[:, 2] + 0.030 + 0.25 * np.minimum(0, q[:, 1] + 0.02))
def helmet(p):
    q = head(p); d = dome(q)
    m = np.abs(q[:, 0])
    # Two raised aero ridges and a tail.
    ridge = bump(m - 0.045 - 0.10 * np.maximum(0, -q[:, 2] * 0.2), 0.010) * step(0.05, 0.10, q[:, 1]) * 0.0035
    d = d - ridge
    for z in (-0.045, -0.005, 0.035):   # Vents.
        d = smax(d, -cap(np.stack([m, q[:, 1], q[:, 2]], 1), (0.020, 0.150, z), (0.026, 0.139, z + 0.024), 0.0065, 0.0065), 0.004)
    d = smax(d, -(ell(q - HC, (0.097, 0.105, 0.122))), 0.003)
    d = smax(d, -opening(q), 0.005)
    return smax(d, -(q[:, 1] + 0.092 + 0.18 * np.maximum(0, q[:, 2] - 0.02) * -1), 0.006)
def rim(p):
    q = head(p); return smax(np.abs(dome(q)) - 0.0045, np.abs(opening(q) - 0.0015) - 0.0042, 0.003)
GR = (0.099, 0.100, 0.119)
def gmask(q, inset=0.0):
    d2 = np.stack([np.abs(q[:, 0]) - (0.084 - inset - 0.030), np.abs(q[:, 1] - 0.012) - (0.046 - inset - 0.030)], 1)
    r = np.hypot(np.maximum(d2[:, 0], 0), np.maximum(d2[:, 1], 0)) + np.minimum(d2.max(1), 0) - 0.030
    nose = np.hypot(q[:, 0] * 0.9, q[:, 1] + 0.046) - (0.026 + inset)
    return np.maximum(smax(r, -nose, 0.012), q[:, 2])
def gshell(q): return ell(q - V(0, 0.010, 0.0), GR)
def lens(p):
    q = head(p); return smax(np.abs(gshell(q) - 0.0005) - 0.002, gmask(q, 0.007), 0.002)
def frame(p):
    q = head(p); d = smax(np.abs(gshell(q) + 0.010) - 0.014, gmask(q), 0.005)
    return smax(d, -gmask(q, 0.008), 0.003)
def strap(p):
    q = head(p); y = q[:, 1] - 0.014 - 0.10 * np.maximum(0, q[:, 2])
    return smax(smax(np.abs(dome(q) - 0.0022) - 0.0018, np.abs(y) - 0.0185, 0.0015), -(q[:, 2] + 0.060), 0.002)
def clip(p):
    q = head(p); return box(q - V(0, 0.030, 0.156), (0.013, 0.024, 0.005), 0.003)
def gaiter(p):
    q = head(p); c = loc(p, "chest")
    H = loc(B["head"][0][None], "chest")[0]
    d = cap(c, (0, 0.225, 0.000), H + V(0, -0.055, 0.024), 0.073, 0.069)
    d = smin(d, ell(q - V(0, -0.108, -0.026), (0.062, 0.026, 0.066)), 0.03)
    d = d - 0.0022 * np.sin(q[:, 1] * 420 + 5 * noise(q * 22)) * step(-0.05, -0.10, q[:, 1])
    return smax(d, -(d + 0.004), 0.002)

# --- Boots -----------------------------------------------------------------
def foot(p): return loc(p, "foot_r")
def shin(p): return loc(p, "shin_r")
def cuffcore(k, grow=0.0):
    s = k[:, 1]; r = 0.056 + 0.013 * step(0.42, 0.20, s) + grow
    return ln(np.stack([k[:, 0], k[:, 2] * 0.90 - 0.003], 1)) - r
def shell0(q):
    toe = cap(q, (0, -0.072, 0.030), (0, -0.083, -0.150), 0.053, 0.044)
    ins = cap(q, (0, -0.005, 0.0), (0, -0.074, -0.118), 0.053, 0.036)
    return smax(smin(toe, ins, 0.035), -(q[:, 1] + 0.114), 0.008)
def lower(p):
    q = foot(p); d = shell0(q)
    d = d + 0.0022 * bump(shell0(q - V(0, 0.018, 0)) , 0.004) * step(-0.02, -0.05, q[:, 2])   # Overlap line.
    d = d - 0.002 * bump(q[:, 0], 0.012) * step(-0.05, -0.09, q[:, 2])
    return d
def sole(p):
    q = foot(p)
    d = box(q - V(0, -0.1225, -0.065), (0.034, 0.0085, 0.152), 0.006)
    d = smin(d, box(q - V(0, -0.114, -0.206), (0.031, 0.0125, 0.020), 0.007), 0.006)
    d = smin(d, box(q - V(0, -0.112, 0.082), (0.031, 0.0145, 0.018), 0.007), 0.006)
    return d + 0.0012 * step(0.2, 0.8, np.sin(q[:, 2] * 420) * .5 + .5) * step(-0.125, -0.130, q[:, 1])
def cuff(p):
    k = shin(p); s = k[:, 1]; d = cuffcore(k)
    top = 0.185 + 0.35 * np.maximum(0, k[:, 2]) - 0.22 * np.maximum(0, -k[:, 2] )
    d = smax(d, top - s + 0.012, 0.006); d = smax(d, s - 0.435, 0.02)
    d = d - 0.004 * bump(k[:, 0], 0.017) * step(0.0, 0.03, k[:, 2])   # Spine at the back.
    return d + 0.003 * bump(k[:, 0] - 0.028, 0.0022) * step(0.0, 0.02, -k[:, 2])     # Overlap at the front.
def liner(p):
    k = shin(p); s = k[:, 1]; top = 0.170 + 0.30 * np.maximum(0, k[:, 2]) - 0.25 * np.maximum(0, -k[:, 2])
    d = cuffcore(k, -0.009); return smax(smax(d, top - s, 0.010), s - 0.30, 0.004)
def powerstrap(p):
    k = shin(p); s = k[:, 1] - 0.218 - 0.20 * k[:, 2]
    return smax(np.abs(cuffcore(k) - 0.002) - 0.0025, np.abs(s) - 0.019, 0.0015)
def _buckle(q, y, n, t):
    """Lever, catch and ladder on a surface point y with normal n and long axis t."""
    u = np.cross(n, t); l = np.stack([(q - y) @ t, (q - y) @ n, (q - y) @ u], 1).astype(F)
    a = box(l - V(0, 0.006, 0), (0.024, 0.0035, 0.0085), 0.002)
    a = smax(a, -box(l - V(0.004, 0.009, 0), (0.012, 0.004, 0.0048), 0.001), 0.001)
    b = box(l - V(-0.030, 0.004, 0), (0.009, 0.005, 0.0100), 0.002)
    c = cap(l, (0.020, 0.006, 0), (0.044, 0.004, 0), 0.0022, 0.0022)
    return np.minimum(np.minimum(a, b), c)
def buckles(p):
    k = shin(p); q = foot(p); v = OUT["shin_r"]; d = []
    for s in (0.275, 0.340):
        d.append(_buckle(k, V(0.051 * v, s, -0.036), np.array([0.82 * v, 0, -0.57]) / 1.0, np.array([-0.57 * v, 0, -0.82])))
    for z, y in ((-0.050, -0.040), (-0.115, -0.066)):
        d.append(_buckle(q, V(0.036, y + 0.010, z), np.array([0.80, 0.60, 0.0]), np.array([-0.60, 0.80, 0.0])))
    return np.minimum.reduce(d)
def ladders(p):
    k = shin(p); q = foot(p); d = []
    for s in (0.275, 0.340): d.append(np.maximum(np.abs(cuffcore(k) - 0.001) - 0.0022, np.abs(k[:, 1] - s) - 0.0052 ) + 1.0 * (k[:, 2] > -0.012))
    for z in (-0.050, -0.115): d.append(np.maximum(np.abs(shell0(q) - 0.001) - 0.0022, np.abs(q[:, 2] - z) - 0.0052) + 1.0 * (q[:, 1] < -0.072 if z < -.1 else q[:, 1] < -0.05))
    return np.minimum.reduce(d)
def pivot(p):
    q = foot(p); q = np.concatenate([np.abs(q[:, :1]), q[:, 1:]], 1) - V(0.0575, -0.004, 0.006)
    return smax(np.hypot(q[:, 1], q[:, 2]) - 0.0125, np.abs(q[:, 0]) - 0.006, 0.002)
def plate(p):
    q = foot(p); return smin(box(q - V(0, -0.1395, -0.060), (0.034, 0.0085, 0.225), 0.003), box(q - V(0, -0.1395, -0.060), (0.028, 0.0075, 0.265), 0.003), 0.004)
def binding(p):
    q = foot(p)
    toe = box(q - V(0, -0.108, -0.262), (0.031, 0.025, 0.030), 0.010)
    toe = smin(toe, box(q - V(0, -0.098, -0.222), (0.037, 0.011, 0.014), 0.005), 0.012)
    toe = smax(toe, -cap(q, (-0.05, -0.080, -0.272), (0.05, -0.080, -0.272), 0.008, 0.008), 0.004)
    heel = box(q - V(0, -0.100, 0.135), (0.029, 0.033, 0.032), 0.010)
    heel = smin(heel, box(q - V(0, -0.075, 0.106), (0.026, 0.016, 0.016), 0.006), 0.012)
    heel = smin(heel, cap(q, (0, -0.075, 0.150), (0, -0.040, 0.190), 0.013, 0.010), 0.012)
    return np.minimum(toe, heel)
def springs(p):
    q = foot(p); return np.minimum(cap(q, (0, -0.108, -0.285), (0, -0.108, -0.302), 0.0125, 0.0125), cap(q, (0, -0.110, 0.160), (0, -0.110, 0.178), 0.0135, 0.0135))

# --- Gloves ----------------------------------------------------------------
def hand(p): return loc(p, "hand_r")
def H(o, y, f): return V(o * HO, y, -f)
def fingers(q):
    d = []
    for i, y in enumerate((-0.036, -0.012, 0.012, 0.035)):
        k = 1.0 - 0.05 * abs(i - 1); r = 0.0138 * (1.0 if i < 3 else 0.92)
        pts = [H(0.030, y * 0.93, 0.026), H(0.010, y, 0.046 * k), H(-0.020, y, 0.038 * k), H(-0.033, y, 0.008), H(-0.018, y, -0.012)]
        d.append(many([cap(q, pts[j], pts[j + 1], r, r * 0.97) for j in range(4)], 0.003))
    return many(d, 0.0035)
def glove(p):
    q = hand(p); f = loc(p, "fore_r")
    palm = many([ell(q - H(0.026, 0.0, -0.002), (0.021, 0.050, 0.044)), box(q - H(0.024, 0.0, 0.000), (0.013, 0.042, 0.032), 0.012)], 0.02)
    th = many([cap(q, H(0.016, -0.026, -0.036), H(-0.012, -0.040, -0.028), 0.0175, 0.0155), cap(q, H(-0.012, -0.040, -0.028), H(-0.031, -0.036, 0.004), 0.0155, 0.0135)], 0.008)
    e = loc(B["fore_r"][0][None] + (B["fore_r"][1][:, 1] * 0.20)[None], "hand_r")[0]
    wrist = cap(q, H(0.020, 0.0, -0.030), e, 0.036, 0.034)
    d = smin(smin(palm, fingers(q), 0.008), th, 0.010)
    return smin(d, smax(wrist, 0.19 - f[:, 1], 0.004), 0.020)
def gauntlet(p):
    f = loc(p, "fore_r"); s = f[:, 1]
    d = np.hypot(f[:, 0], f[:, 2]) - (0.0415 + 0.05 * np.maximum(0, 0.215 - s) - 0.0015 * np.sin(s * 520) * step(0.20, 0.215, s))
    d = smax(smax(d, 0.138 - s, 0.005), s - 0.238, 0.008)
    return smax(d, -smax(np.hypot(f[:, 0], f[:, 2]) - 0.035, s - 0.165, 0.002), 0.002)
def gstrap(p):
    f = loc(p, "fore_r"); s = f[:, 1] - 0.205
    return smax(np.hypot(f[:, 0], f[:, 2]) - 0.0440, np.abs(s) - 0.0105, 0.002)
def guards(p):
    q = hand(p); d = []
    for i, y in enumerate((-0.036, -0.012, 0.012, 0.035)):
        d.append(box(q - H(0.0375, y * 0.93, 0.024), (0.0055, 0.0095, 0.0125), 0.004))
    d.append(ell(q - H(0.043, 0.0, -0.010), (0.0060, 0.032, 0.018)))
    return np.minimum.reduce(d)

HEAD = [("skin", face), ("helmet", helmet), ("rubber", rim), ("lens", lens), ("frame", frame), ("strap", strap), ("rubber", clip), ("cloth", gaiter)]
BOOT = [("shell", lower), ("cuff", cuff), ("sole", sole), ("liner", liner), ("webbing", powerstrap), ("steel", buckles), ("steel", ladders), ("steel", pivot),
        ("plate", plate), ("binding", binding), ("steel", springs)]
GLOVE = [("leather", glove), ("cuffcloth", gauntlet), ("webbing", gstrap), ("carbon", guards)]

# --- Lofted parts: skis and poles -------------------------------------------
def loft(rings):
    """rings: list of (n,3). Returns verts, faces, uv-ish params."""
    n = len(rings[0]); v = np.concatenate(rings); t = []
    for i in range(len(rings) - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n; c, d = a + n, b + n
            t += [(a, c, b), (b, c, d)]
    for base, sgn in ((0, 1), ((len(rings) - 1) * n, -1)):
        for j in range(1, n - 1): t.append((base, base + j, base + j + 1)[::sgn])
    return v.astype(F), np.array(t)
SKI_L = (0.76, -1.10)
def ski_width(u):  # u: 0 tail .. 1 tip
    w = 0.0335 + 0.0145 * (np.abs(u - 0.44) / 0.5) ** 2.0
    return w * np.sqrt(np.clip((1 - u) / 0.055, 0, 1)) ** 0.8 * np.where(np.asarray(u) > 0.02, 1, 0.86)
def ski():
    r = []
    for u in np.concatenate([np.linspace(0, 0.88, 26), np.linspace(0.895, 0.9985, 14)]):
        z = SKI_L[0] + (SKI_L[1] - SKI_L[0]) * u; w = max(ski_width(u), 0.004)
        rise = 0.075 * np.clip((u - 0.86) / 0.14, 0, 1) ** 2.1 + 0.012 * step(0.05, 0.0, u)
        th = 0.0055 + 0.0125 * step(0.0, 0.42, u) * step(0.95, 0.55, u)
        prof = [(-w, 0), (-w, 0.0022), (-w * 0.97, th * 0.55), (-w * 0.86, th), (w * 0.86, th), (w * 0.97, th * 0.55), (w, 0.0022), (w, 0)]
        r.append(np.array([(x, y + rise, z) for x, y in prof]) + [B["foot_r"][0][0], 0.002, B["foot_r"][0][2]])
    return loft(r[::-1])
POLE = 1.16
def pole_axis(y):
    b = step(0.06, 0.34, y) * step(1.05, 0.62, y)
    return np.array([HO * 0.050 * b, y, 0.030 * b])
def pole():
    ys = [-0.062, -0.058, -0.050, -0.03, 0.0, 0.03, 0.06, 0.078, 0.084, 0.086]; rs = [0.004, 0.013, 0.0165, 0.0145, 0.0135, 0.0140, 0.0145, 0.0170, 0.0165, 0.0088]
    for y in np.linspace(0.10, 1.04, 22): ys.append(y); rs.append(0.0088 - 0.0028 * y)
    ys += [1.045, 1.052, 1.075, 1.078, 1.082, 1.125, 1.128, POLE]; rs += [0.008, 0.010, 0.026, 0.027, 0.008, 0.0062, 0.004, 0.0015]
    o, b = B["hand_r"]; r = []
    for y, q in zip(ys, rs):
        a = np.linspace(0, 2 * np.pi, 11)[:-1]; c = pole_axis(y)
        r.append((np.stack([c[0] + np.cos(a) * q, np.full(10, c[1]), c[2] + np.sin(a) * q], 1)) @ b.T + o)
    return loft(r)
