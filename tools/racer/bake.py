"""Builds the low-poly racer, unwraps it and paints its textures."""
import os, numpy as np, time, json, sys, xatlas, multiprocessing as mp
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
import rig, body, gear, mesh, paint
from sdf import *
T0 = time.time(); log = lambda *a: print("%.0fs" % (time.time() - T0), *a, flush=True)
RES = int(sys.argv[1]) if len(sys.argv) > 1 else 2048
BN = {b: i for i, b in enumerate(rig.BONES)}
TRI = dict(face=1000, helmet=2600, rim=800, lens=400, frame=900, strap=700, clip=120, gaiter=700, lower=1100, sole=350, cuff=900, liner=300, powerstrap=350, buckles=1100, ladders=500, pivot=80, plate=200, binding=900, springs=120, glove=2400, gauntlet=450, gstrap=260, guards=420)
DENS = dict(face=1.5, helmet=1.5, lens=1.3, frame=1.5, strap=1.5, rim=1.0, glove=1.25, lower=1.0, cuff=1.0, sole=.6, plate=.6, liner=.6, pole=.55, ski=.62)

def weights(d, k=.011):
    names = list(d); D = np.stack([d[n] for n in names], 1); w = np.exp(-(D - D.min(1, keepdims=True)) / k); w /= w.sum(1, keepdims=True); return names, w
def simplify(v, t, n):
    """Blender's decimator, which keeps the outline and never folds a surface."""
    if len(t) <= n: return v, t
    import bpy
    me = bpy.data.meshes.new("m"); me.from_pydata(v.tolist(), [], t.tolist()); ob = bpy.data.objects.new("m", me); bpy.context.scene.collection.objects.link(ob)
    md = ob.modifiers.new("w", "WELD"); md.merge_threshold = 2e-5; md = ob.modifiers.new("d", "DECIMATE"); md.ratio = n / len(t); md.use_collapse_triangulate = True
    r = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); r.calc_loop_triangles()
    vo = np.empty(len(r.vertices) * 3, F); r.vertices.foreach_get("co", vo); to = np.empty(len(r.loop_triangles) * 3, 'i4'); r.loop_triangles.foreach_get("vertices", to)
    bpy.data.objects.remove(ob); return vo.reshape(-1, 3), to.reshape(-1, 3).astype(np.int64)
def normals(v, t):
    n = np.zeros((len(v), 3)); c = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    for i in range(3): np.add.at(n, t[:, i], c)
    return (n / np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]).astype(F)
def tangents(v, uv, t, n):
    e1, e2 = v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]; a, b = uv[t[:, 1]] - uv[t[:, 0]], uv[t[:, 2]] - uv[t[:, 0]]
    det = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]; r = np.where(np.abs(det) < 1e-12, 0, 1 / np.where(det == 0, 1, det))[:, None]
    T, Bt = (e1 * b[:, 1:] - e2 * a[:, 1:]) * r, (e2 * a[:, :1] - e1 * b[:, :1]) * r; ar = np.linalg.norm(np.cross(e1, e2), axis=1)[:, None]
    # Weight by area so slivers do not count.
    T, Bt = [x / np.maximum(np.linalg.norm(x, axis=1), 1e-9)[:, None] * ar for x in (T, Bt)]; tt, bb = np.zeros_like(v, 'f8'), np.zeros_like(v, 'f8')
    for i in range(3): np.add.at(tt, t[:, i], T); np.add.at(bb, t[:, i], Bt)
    tt -= n * (tt * n).sum(1)[:, None]; tt /= np.maximum(np.linalg.norm(tt, axis=1), 1e-9)[:, None]
    # Image rows run down, and Godot reads green as up, so the stored bitangent is -dP/dv.
    w = np.where((np.cross(n, tt) * -bb).sum(1) < 0, -1., 1.); return np.column_stack([tt, w]).astype(F)
def unwrap(v, t, scale):
    at = xatlas.Atlas(); at.add_mesh((v * scale[:, None]).astype('f4'), t.astype('u4')); co = xatlas.ChartOptions(); co.max_iterations = 4; co.max_cost = 4.0; co.normal_deviation_weight = 1.0
    po = xatlas.PackOptions(); po.resolution = RES; po.padding = 5; po.bruteForce = False; at.generate(co, po); m, i, uv = at[0]; log("charts", at.chart_count, "fill", at.utilization, at.width, at.height)
    if at.atlas_count > 1: raise SystemExit("more than one atlas: %d" % at.atlas_count)
    return m, i.astype(np.int64), uv.astype(F)
def raster(uv, t):
    """Texel -> triangle and barycentrics."""
    tri = np.full((RES, RES), -1, 'i4'); bc = np.zeros((RES, RES, 3), F); P = uv * RES - .5
    for i, (a, b, c) in enumerate(P[t]):
        x0, y0 = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int), 0); x1, y1 = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int), RES - 1)
        if x1 < x0 or y1 < y0: continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1)); d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9: continue
        l0 = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / d; l1 = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / d; l2 = 1 - l0 - l1
        ok = (l0 > -.001) & (l1 > -.001) & (l2 > -.001); tri[Y[ok], X[ok]] = i; bc[Y[ok], X[ok]] = np.stack([l0, l1, l2], -1)[ok]
    return tri, bc
def spread(img, mask):
    j = distance_transform_edt(~mask, return_distances=False, return_indices=True); return img[j[0], j[1]]
_job = None
def _run(k): return _job[0](*[x[k[0]:k[1]] for x in _job[1]])
def chunks(f, p, *a, n=None):
    """Runs f over slices of the points, on every core when there are many."""
    global _job
    if len(p) < 60000 or mp.current_process().daemon: return f(p, *a)
    _job = (f, (p, *a)); c = min(150000, len(p) // 4 + 1)
    with mp.get_context("fork").Pool(4) as pool: r = pool.map(_run, [(i, i + c) for i in range(0, len(p), c)])
    return tuple(np.concatenate(z) for z in zip(*r)) if isinstance(r[0], tuple) else np.concatenate(r)
def encode(nm, n, tg):
    bt = np.cross(n, tg[:, :3]) * tg[:, 3:]; o = np.stack([(nm * tg[:, :3]).sum(1), (nm * bt).sum(1), (nm * n).sum(1)], 1); return o / np.maximum(ln(o), 1e-6)[:, None]
def ao(f, p, n):
    o = 0; 
    for i, h in enumerate((.006, .015, .035, .070)): o = o + np.clip(h - f(p + n * F(h)), 0, h) / h * (.36, .30, .2, .14)[i]
    return np.clip(1 - o * 1.05, 0, 1)
def save(path, mask, *ch):
    # Alpha never reaches zero: image tools throw away the colour of fully clear pixels.
    if len(ch) == 4: ch = (*ch[:3], ch[3] * .75 + .25)
    Image.fromarray((np.clip(spread(np.dstack(ch), mask), 0, 1) * 255 + .5).astype('u1')).save(path)

def everything(p):
    d = body.suit(p); m = p * np.array([1, 1, 1], F); m[:, 0] = np.abs(m[:, 0])
    g = np.minimum(np.minimum(gear.helmet(m), gear.shell0(gear.foot(m))), np.minimum(gear.cuffcore(gear.shin(m)) + 1.0 * (np.abs(gear.shin(m)[:, 1] - .30) > .11), np.minimum(gear.glove(m), gear.plate(m))))
    return np.minimum(d, g)

OUTDIR = os.environ.get("OUT", "racer_bake"); out = {}
def bake_suit():
    v, t = mesh.polygonise(body.suit, (-.55, .2, -.75), (.55, 1.35, .5), .005); v, t = simplify(v, t, 15000)
    for _ in range(2): v = v - mesh.grad(body.suit, v) * body.suit(v)[:, None]
    m, t, uv = unwrap(v, t, np.ones(len(v), F)); v = v[m]; n = mesh.grad(body.suit, v, .004); tg = tangents(v, uv, t, n)
    names, w = weights(body.bones(v)); tri, bc = raster(uv, t); mask = tri >= 0; tt = t[tri[mask]]; b = bc[mask][:, :, None]; log("suit texels", mask.sum())
    itp = lambda x: (x[tt] * b).sum(1).astype(F)
    p, nn, tn = itp(v), itp(n), itp(tg); nn /= ln(nn)[:, None]; tn[:, 3] = np.sign(tn[:, 3]); p = p - nn * chunks(body.suit, p)[:, None]
    def zones(q): 
        d = body.bones(q); nm, ww = weights(d); return paint.regions(q, {a: ww[:, i] for i, a in enumerate(nm)})
    prim, dark, bib, _ = chunks(zones, p); log("zones")
    # Height differences along the surface give the wrinkles and seams their slope.
    e = F(.0006); bt = np.cross(nn, tn[:, :3]); hx = chunks(lambda q: zones(q)[3], p + tn[:, :3] * e) - chunks(lambda q: zones(q)[3], p - tn[:, :3] * e); hy = chunks(lambda q: zones(q)[3], p + bt * e) - chunks(lambda q: zones(q)[3], p - bt * e)
    base = chunks(lambda q: mesh.grad(body.suit, q, .002), p); nm = base - (tn[:, :3] * hx[:, None] + bt * hy[:, None]) / (2 * e); nm /= ln(nm)[:, None]
    ts = encode(nm, nn, tn); occ = chunks(lambda q, a: ao(everything, q, a), p, nn); log("light")
    I = lambda x: (lambda z: (z.__setitem__(mask, x), z)[1])(np.zeros((RES, RES), F))
    rough = .44 + .12 * chunks(lambda q: fbm(q * 40, 3), p) + .30 * bib + .10 * dark
    save(OUTDIR + "/suit_zones.png", mask, I(prim), I(dark), I(bib), I(occ)); save(OUTDIR + "/suit_normal.png", mask, I(ts[:, 0] * .5 + .5), I(ts[:, 1] * .5 + .5), I(rough))
    t0 = (v - body.B["hips"][0]) @ body.B["spine"][1][:, 1]; back = v[:, 2] * 0 + np.where((n @ body.B["spine"][1][:, 2]) > 0, 1, -1)
    uv2 = np.stack([.5 + back * v[:, 0] / .30, 1 - (t0 - .115) / .34], 1)
    W = np.zeros((len(v), len(BN)), F)
    for i, a in enumerate(names): W[:, BN[a]] = w[:, i]
    out["suit"] = dict(v=v, n=n, tg=tg, uv=uv, uv2=uv2.astype(F), t=t, w=W)

def bake_gear():
    c = body.B; hd, ft, ha = c["head"][0], c["foot_r"][0], c["hand_r"][0]; items = []
    allf = {}
    for part, ce, ex in ((gear.HEAD, hd + [0, -.02, .02], (.15, .22, .19)), (gear.BOOT, ft + [0, .06, -.06], (.10, .24, .30)), (gear.GLOVE, ha + [.03, -.03, .06], (.14, .14, .16))):
        for m, f in part:
            fine = .0013 if f.__name__ in ("buckles", "ladders", "pivot", "guards", "frame", "lens", "clip", "springs") else .002
            v, t = mesh.polygonise(f, ce - np.array(ex), ce + np.array(ex), fine)
            others = [g for _, g in part if g is not f]; hid = np.min([g(v) for g in others], 0) < -.0035
            if part is gear.HEAD: hid |= body.suit(v) < -.004
            v, t = simplify(v, t, int(TRI[f.__name__] / max(.25, 1 - hid.mean())))
            hid = np.min([g(v) for g in others], 0) < -.0035; t = t[~hid[t].all(1)]; u = np.unique(t); r = np.zeros(len(v), int); r[u] = np.arange(len(u)); v, t = v[u], r[t]
            items.append((m, f.__name__, f, v, t))
    for nme, (v, t) in (("ski", gear.ski()), ("pole", gear.pole())): items.append((nme, nme, None, v, t))
    log("gear tris", sum(len(i[4]) for i in items), {i[1]: len(i[4]) for i in items})
    V, T, I_, S = [], [], [], []; o = 0
    for i, (m, nme, f, v, t) in enumerate(items): V.append(v); T.append(t + o); I_.append(np.full(len(v), i)); S.append(np.full(len(v), DENS.get(nme, 1.0), F)); o += len(v)
    V, T, I_, S = map(np.concatenate, (V, T, I_, S)); m, t, uv = unwrap(V, T, S); v = V[m]; it = I_[m]; n = normals(V, T)[m]
    for i, (_, nme, f, _, _) in enumerate(items):
        k = it == i
        if f is not None: n[k] = mesh.grad(f, v[k], .0012)
    if True:   # Skis and poles: keep the flat top flat.
        k = items.index(next(i for i in items if i[1] == "ski")); s = it == k; tp = s & (n[:, 1] > .55); n[tp] = [0, 1, 0]
    tg = tangents(v, uv, t, n); tri, bc = raster(uv, t); mask = tri >= 0; tt = t[tri[mask]]; b = bc[mask][:, :, None]; log("gear texels", mask.sum())
    itp = lambda x: (x[tt] * b).sum(1).astype(F); p, nn, tn = itp(v), itp(n), itp(tg); nn /= np.maximum(ln(nn), 1e-6)[:, None]; tn[:, 3] = np.sign(tn[:, 3]); ti = it[tt[:, 0]]
    N = len(p); alb, tint, rough, metal, nm = np.zeros((N, 3), F), np.zeros(N, F), np.zeros(N, F), np.zeros(N, F), nn.copy(); occ = np.ones(N, F)
    for i, (mat, nme, f, _, _) in enumerate(items):
        k = ti == i; q = p[k]; a = nn[k]; tk = tn[k]; bt = np.cross(a, tk[:, :3])
        if f is not None: q = q - a * np.clip(chunks(f, q), -.004, .004)[:, None]
        alb[k], tint[k], rough[k], metal[k], _ = chunks(lambda z: paint.gear_material(mat, nme, z), q)
        e = F(.00035); H = lambda z: chunks(lambda y: paint.gear_material(mat, nme, y)[4], z)
        base = chunks(lambda z: mesh.grad(f, z, .0007), q) if f is not None else a
        g = base - (tk[:, :3] * (H(q + tk[:, :3] * e) - H(q - tk[:, :3] * e))[:, None] + bt * (H(q + bt * e) - H(q - bt * e))[:, None]) / (2 * e); nm[k] = g / np.maximum(ln(g), 1e-6)[:, None]
        if f is not None:
            grp = next(P for P in (gear.HEAD, gear.BOOT, gear.GLOVE) if any(g_ is f for _, g_ in P)); fs = [g_ for _, g_ in grp if g_.__name__ not in ("ladders",)]
            occ[k] = chunks(lambda z, y: ao(lambda x: np.minimum(np.min([g_(x) for g_ in fs], 0), body.suit(x)), z, y), q, a)
        log("painted", nme)
    ts = encode(nm, nn, tn); I = lambda x: (lambda z: (z.__setitem__(mask, x), z)[1])(np.zeros((RES, RES), F))
    alb *= (.45 + .55 * occ)[:, None]
    save(OUTDIR + "/gear_color.png", mask, *[I(alb[:, i] ** (1 / 2.2)) for i in range(3)], I(tint)); save(OUTDIR + "/gear_normal.png", mask, I(ts[:, 0] * .5 + .5), I(ts[:, 1] * .5 + .5), I(rough), I(metal))
    W = np.zeros((len(v), len(BN)), F); k = lambda *a: np.isin(it, [i for i, z in enumerate(items) if z[1] in a])
    W[:, BN["foot_r"]] = 1; hk = k("face", "helmet", "rim", "lens", "frame", "strap", "clip", "gaiter"); W[hk] = 0; W[hk, BN["head"]] = 1
    g_ = k("gaiter"); y = gear.head(v[g_])[:, 1]; b_ = step(-.105, -.165, y); W[g_, BN["head"]] = 1 - b_; W[g_, BN["chest"]] = b_
    s = k("cuff", "liner", "powerstrap") | (k("buckles", "ladders") & (gear.shin(v)[:, 1] < .375) & (v[:, 1] > body.B["foot_r"][0][1] + .02)); W[s] = 0; W[s, BN["shin_r"]] = 1
    fc = k("face")
    h = k("glove", "guards", "pole"); W[h] = 0; W[h, BN["hand_r"]] = 1; h = k("gauntlet", "gstrap"); W[h] = 0; W[h, BN["fore_r"]] = 1
    gl = k("glove"); fy = gear.loc(v[gl], "fore_r")[:, 1]; b_ = step(.235, .200, fy) * (np.hypot(*gear.loc(v[gl], "fore_r")[:, [0, 2]].T) < .05); W[gl, BN["hand_r"]] = 1 - b_; W[gl, BN["fore_r"]] = b_
    # Mirror everything but the head. Skis are shifted instead, so their lettering stays readable.
    side = ~hk; vs = np.where(side)[0]; r = np.full(len(v), -1); r[vs] = np.arange(len(vs)) + len(v); isk = k("ski")[vs]
    v2, n2, tg2 = v[vs].copy(), n[vs].copy(), tg[vs].copy(); mir = ~isk; v2[isk, 0] -= 2 * body.B["foot_r"][0][0]
    v2[mir, 0] *= -1; n2[mir, 0] *= -1; tg2[mir, 0] *= -1; tg2[mir, 3] *= -1; tf = t[side[t].all(1)]; sk = k("ski")[tf[:, 0]]; tf = np.where(sk[:, None], tf, tf[:, ::-1])
    W2 = np.zeros((len(vs), len(BN)), F)
    for a, i in BN.items(): W2[:, BN[a[:-1] + "l"] if a.endswith("_r") else i] += W[vs, i]
    out["gear"] = dict(v=np.concatenate([v, v2]), n=np.concatenate([n, n2]), tg=np.concatenate([tg, tg2]), uv=np.concatenate([uv, uv[vs]]), t=np.concatenate([t, r[tf]]), face=np.concatenate([fc, fc[vs]]).astype(F), w=np.concatenate([W, W2]))

os.makedirs(OUTDIR, exist_ok=True)
which = sys.argv[2] if len(sys.argv) > 2 else "both"
if which != "gear": bake_suit()
if which != "suit": bake_gear()
for k, d in out.items():
    o = np.argsort(-d["w"], 1)[:, :4]; w = np.take_along_axis(d["w"], o, 1); w /= w.sum(1, keepdims=True); d["bi"], d["bw"] = o, w
    j = {a: np.asarray(d[a], 'f8').round(6).ravel().tolist() for a in ("v", "n", "tg", "uv", "uv2", "bw", "face") if a in d}; j["t"] = d["t"][:, ::-1].ravel().tolist(); j["bi"] = o.ravel().tolist()   # Godot's front faces are clockwise.
    json.dump(j, open(f"{OUTDIR}/{k}.json", "w")); log(k, len(d["v"]), "verts", len(d["t"]), "tris")
json.dump({"names": rig.BONES, "bind": [[*o.tolist(), *b.T.ravel().tolist()] for o, b in (rig.pose(rig.BIND_TUCK)[b] for b in rig.BONES)]}, open(OUTDIR + "/bones.json", "w"))
