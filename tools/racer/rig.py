"""Racer skeleton: where every bone is for a given stance. skier_visual.gd uses
the same numbers, so the sculpt and the animation agree.
Metres. X right, Y up, the skier faces -Z."""
import numpy as np

THIGH, SHIN, UPPER, FORE, SPINE = 0.43, 0.43, 0.29, 0.26, 0.50
A = lambda *v: np.array(v, float)
unit = lambda v: v / np.linalg.norm(v)
lerp = lambda a, b, t: a + (b - a) * t


def frame(y, front):
    """Columns: out sideways, along the bone, and backwards."""
    y = unit(y)
    back = unit(-(front - y * front.dot(y)))
    return np.column_stack([np.cross(y, back), y, back])


def joint(a, b, la, lb, hint):
    to = b - a
    d = np.clip(np.linalg.norm(to), 0.05, la + lb - 0.001)
    u = to / np.linalg.norm(to)
    x = (la * la - lb * lb + d * d) / (2 * d)
    h = np.sqrt(max(la * la - x * x, 0))
    return a + u * x + unit(hint - u * hint.dot(u)) * h


def lean_dir(a):
    return A(0, np.cos(a), -np.sin(a))


def pose(tuck):
    """name -> (origin, basis)"""
    out = {}
    fwd = A(0, 0, -1)
    hip = A(0, lerp(0.88, 0.57, tuck), lerp(0.10, 0.27, tuck))
    bend = lerp(0.50, 1.34, tuck)
    low, mid, top = lean_dir(bend - 0.28), lean_dir(bend), lean_dir(bend + 0.18)
    belly = hip + low * 0.15
    ribs = belly + mid * 0.17
    chest = ribs + top * (SPINE - 0.32)
    face = lean_dir(lerp(0.05, 0.18, tuck))
    head = chest + top * 0.09 + A(0, 0.105, -0.045)
    down = lambda d: np.cross(d, A(1, 0, 0)) * -1  # belly side
    for n, o, d in (("hips", hip, low), ("spine", belly, mid), ("chest", ribs, top)):
        out[n] = (o, frame(d, A(0, -np.sin(np.arctan2(-d[2], d[1])), -np.cos(np.arctan2(-d[2], d[1])))))
    out["head"] = (head, frame(face, fwd))
    for side, n in ((-1, "l"), (1, "r")):
        ankle = A(side * 0.135, 0.165, 0.03)
        hj = hip + A(side * 0.095, -0.01, 0.0)
        knee = joint(hj, ankle, THIGH, SHIN, A(side * 0.10, 0, -1))
        kf = unit(joint(hj, ankle, THIGH, SHIN, A(side * 0.10, 0, -1)) - (hj + ankle) / 2)
        out["thigh_" + n] = (hj, frame(knee - hj, kf))
        out["shin_" + n] = (knee, frame(ankle - knee, kf))
        out["foot_" + n] = (ankle, np.eye(3))
        sh = chest + A(side * 0.185, -0.015, 0.0)
        wide = A(side * 0.40, 0.93, -0.33)
        tight = head + A(side * 0.085, -0.20, -0.27)
        hand = lerp(wide, tight, tuck)
        r = hand - sh
        hand = sh + r * min(1, (UPPER + FORE - 0.015) / np.linalg.norm(r))
        hint = unit(A(side * 0.8, -0.6, 0.3))
        elbow = joint(sh, hand, UPPER, FORE, hint)
        # Arms: "front" is the inside of the elbow.
        out["upper_" + n] = (sh, frame(elbow - sh, unit((sh + hand) / 2 - elbow)))
        out["fore_" + n] = (elbow, frame(hand - elbow, unit((sh + hand) / 2 - elbow)))
        pole = unit(lerp(A(side * 0.12, -0.75, 0.75), A(side * 0.12, -0.10, 1.0), tuck))
        # Hand: Y runs down the pole, front points on from the forearm.
        out["hand_" + n] = (hand, frame(pole, unit(hand - elbow)))
    return out


BONES = ["hips", "spine", "chest", "head"] + [b + "_" + s for s in "lr" for b in ("thigh", "shin", "foot", "upper", "fore", "hand")]
BIND_TUCK = 0.5
