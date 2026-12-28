"""The race suit: a body sculpted from muscle-shaped volumes, then dressed."""
import numpy as np
from sdf import *
import rig
B = {k: (o.astype(F), b.astype(F)) for k, (o, b) in rig.pose(rig.BIND_TUCK).items()}
SIDES = (("l", -1), ("r", 1))
OUT = {}
for n, s in SIDES:  # Which local X direction points away from the body.
    for b in ("thigh", "shin", "upper", "fore", "hand"):
        OUT[b + "_" + n] = float(np.sign(B[b + "_" + n][1][0, 0]) * s) if b in("thigh","shin") else 1.0

def loc(p, bone):
    o, b = B[bone]; return (p - o) @ b
def at(q, s, f=0.0, o=0.0):
    """Shift so (along, front, out) becomes the origin."""
    return q - np.array([o, s, -f], F)
R = lambda s, f, o: (o, s, f)

def leg(p, n):
    t, k = loc(p, "thigh_" + n), loc(p, "shin_" + n)
    u, v = OUT["thigh_" + n], OUT["shin_" + n]
    thigh = many([
        cap(t, (0, 0.0, 0.0), (0, 0.43, 0.0), 0.080, 0.050),
        ell(at(t, 0.17, 0.034, 0.004 * u), R(0.185, 0.054, 0.058)),
        ell(at(t, 0.21, 0.014, 0.036 * u), R(0.165, 0.050, 0.043)),
        ell(at(t, 0.345, 0.026, -0.026 * u), R(0.068, 0.034, 0.031)),
        ell(at(t, 0.10, -0.004, -0.032 * u), R(0.135, 0.062, 0.048)),
        ell(at(t, 0.20, -0.036, 0.012 * u), R(0.170, 0.047, 0.043)),
        ell(at(t, 0.22, -0.033, -0.018 * u), R(0.160, 0.044, 0.036))], 0.030)
    shin = many([
        cap(k, (0, 0, 0), (0, 0.43, 0), 0.047, 0.036),
        ell(at(k, 0.002, 0.036), R(0.036, 0.022, 0.030)),
        ell(at(k, 0.065, 0.030), R(0.045, 0.016, 0.017)),
        ell(at(k, 0.125, -0.027, 0.014 * v), R(0.112, 0.038, 0.033)),
        ell(at(k, 0.135, -0.029, -0.016 * v), R(0.120, 0.040, 0.033))], 0.024)
    return thigh, shin

def arm(p, n):
    a, f = loc(p, "upper_" + n), loc(p, "fore_" + n)
    up = many([
        cap(a, (0, 0, 0), (0, 0.29, 0), 0.050, 0.037),
        ell(at(a, 0.030, 0.0), R(0.085, 0.056, 0.056)),
        ell(at(a, 0.165, 0.018), R(0.090, 0.030, 0.033)),
        ell(at(a, 0.140, -0.020), R(0.110, 0.032, 0.039))], 0.026)
    fo = many([
        cap(f, (0, 0, 0), (0, 0.26, 0), 0.038, 0.028),
        ell(at(f, 0.004, -0.018), R(0.030, 0.021, 0.024)),
        ell(at(f, 0.075, 0.008), R(0.095, 0.034, 0.041))], 0.022)
    return up, fo

def torso(p):
    h, s, c = loc(p, "hips"), loc(p, "spine"), loc(p, "chest")
    hips = [ell(at(h, 0.030, 0.004), R(0.120, 0.094, 0.140))]
    for x in (-1, 1):
        hips.append(ell(at(h, -0.022, -0.044, 0.064 * x), R(0.104, 0.074, 0.078)))
        hips.append(ell(at(h, 0.015, 0.0, 0.098 * x), R(0.095, 0.072, 0.052)))
    hips = smin(many(hips, 0.055), ell(at(h, -0.015, -0.072), R(0.085, 0.034, 0.055)), 0.05)   # Cloth spans the cleft.
    spine = [ell(at(s, 0.050, 0.002), R(0.180, 0.092, 0.130))]
    for x in (-1, 1):
        spine.append(ell(at(s, 0.050, -0.052, 0.034 * x), R(0.150, 0.036, 0.034)))
    spine = many(spine, 0.03)
    chest = [ell(at(c, 0.030, 0.002), R(0.190, 0.108, 0.150)), ell(at(c, 0.145, 0.0), R(0.070, 0.068, 0.165))]
    for x in (-1, 1):
        chest += [ell(at(c, 0.070, 0.062, 0.072 * x), R(0.075, 0.045, 0.080)),
                  ell(at(c, 0.075, -0.070, 0.082 * x), R(0.100, 0.038, 0.068)),
                  ell(at(c, 0.010, -0.034, 0.112 * x), R(0.140, 0.062, 0.046)),
                  cap(c, (0.035 * x, 0.225, 0.020), (0.165 * x, 0.165, 0.018), 0.046, 0.044)]
    chest = many(chest, 0.035)
    H = loc(B["head"][0][None], "chest")[0]
    neck = cap(c, (0, 0.13, 0.01), H + np.array([0, -0.06, 0.03], F), 0.064, 0.056)
    return hips, spine, many([chest, neck], 0.03)

def bones(p):
    d = {}
    d["hips"], d["spine"], d["chest"] = torso(p)
    for n, _ in SIDES:
        d["thigh_" + n], d["shin_" + n] = leg(p, n)
        d["upper_" + n], d["fore_" + n] = arm(p, n)
    return d

def protector(p):
    """Back protector under the suit: how far it lifts the cloth, and its plates."""
    c, s = loc(p, "chest"), loc(p, "spine")
    w = step(0.082, 0.060, np.abs(c[:, 0]) + 0.10 * np.maximum(0, -s[:, 1] - 0.0))
    back = step(0.02, 0.055, c[:, 2]) * step(-0.12, -0.08, s[:, 1]) * step(0.175, 0.135, c[:, 1])
    return w * back

def suit(p, d=None):
    d = d or bones(p)
    t = many([d["hips"], d["spine"], d["chest"]], 0.045)
    groove = bump(loc(p, "chest")[:, 0], 0.016) * step(0.03, 0.06, loc(p, "chest")[:, 2]) * 0.004
    t = t - 0.009 * protector(p) + groove * (1 - protector(p))
    out = t
    for n, x in SIDES:
        out = smin(out, d["thigh_" + n], 0.055)
        out = smin(out, d["upper_" + n], 0.040)
    for n, x in SIDES:  # Open ends are cut off inside the boots and gloves.
        out = smin(out, smax(d["shin_" + n], loc(p, "shin_" + n)[:, 1] - 0.235, 0.006), 0.026)
        out = smin(out, smax(d["fore_" + n], loc(p, "fore_" + n)[:, 1] - 0.225, 0.006), 0.022)
    return out
