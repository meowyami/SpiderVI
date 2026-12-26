"""Turns key poses into motion: smooth curves through the keys, then springs, so heavy parts arrive late and swing on."""
import numpy as np, posekit as K
from scipy.interpolate import PchipInterpolator, CubicHermiteSpline
CH = [('p', 3), ('pr', 3), ('c', 3), ('h', 3)]+[(s+n, k) for s in 'LR' for n, k in (('', 3), ('e', 3), ('f', 3), ('y', 1), ('p', 1), ('w', 1), ('t', 1), ('s', 1), ('k', 3), ('o', 7))]
IDX, _n = {}, 0
for c, k in CH: IDX[c] = slice(_n, _n+k); _n += k
NCH = _n
# how late a part follows (s), its spring (Hz) and damping
FEEL = {'body': (.0, 5.2, .80), 'head': (-.03, 4.2, .85), 'arm': (.045, 4.2, .62), 'hand': (.09, 3.6, .55), 'leg': (.055, 3.5, .58), 'foot': (.10, 3.2, .5)}
def part(c):
    if c in ('p', 'pr', 'c'): return 'body'
    if c == 'h': return 'head'
    return {'': 'arm', 'e': 'arm', 's': 'arm', 'w': 'hand', 't': 'hand', 'o': 'hand', 'f': 'leg', 'y': 'leg', 'k': 'leg', 'p': 'foot'}[c[1:]]
def vec(p):
    p = {**K.DEF, **p}; v = np.zeros(NCH)
    for c, k in CH:
        x = p[c]
        if x is None:
            if c[1:] == 'k': o = np.radians(p[c[0]+'y']); x = (.05+np.sin(o), np.cos(o), 0)
            else: x = (0, .2, 1, 0, 1, 0, 0)
        elif c[1:] == 'o' and len(x) == 6: x = (*x, 1)
        v[IDX[c]] = x
    return v
def unvec(v, hands):
    p = {}
    for c, k in CH: p[c] = float(v[IDX[c]][0]) if k == 1 else tuple(v[IDX[c]])
    for s in 'LR':
        if p[s+'o'][6] < .02: p[s+'o'] = None
        p[s+'h'] = hands[s]
    return p
def spline(t, y):  # Catmull-Rom for uneven keys, tangents limited where the curve turns
    t, y = np.asarray(t, float), np.asarray(y, float); d = np.diff(y, axis=0)/np.diff(t)[:, None]; m = np.zeros_like(y)
    m[0], m[-1] = d[0], d[-1]; h = np.diff(t)[:, None]
    m[1:-1] = (d[:-1]*h[1:]+d[1:]*h[:-1])/(h[1:]+h[:-1])
    turn = d[:-1]*d[1:] < 0; m[1:-1][turn] *= .35
    return CubicHermiteSpline(t, y, m)
class Clip:
    """keys = [(t, pose dict, (pitch, roll, yaw)[, hand change time])]; loop = start of the endless part or None"""
    def __init__(s, keys, loop=None, snap=1., stiff=(), noise=0., gait=None):
        s.keys, s.loop, s.snap, s.stiff, s.noise, s.gait = keys, loop, snap, set(stiff), noise, gait; s.len = keys[-1][0]
    def bake(s, fps=30):
        K_ = s.keys; L, ls = s.len, s.loop; P = L-ls if ls is not None else 0
        T = [k[0] for k in K_]; V = [vec(k[1]) for k in K_]; A = [np.array(k[2], float) for k in K_]; H = [(k[1].get('Lh', 'soft'), k[1].get('Rh', 'soft')) for k in K_]
        if ls is not None:  # three rounds of the endless part
            i0 = min(range(len(T)), key=lambda i: abs(T[i]-ls)); n = len(T); dA = A[-1]-A[i0]; turn = np.where(np.abs(dA) > 180, dA, 0)
            for r in (1, 2, 3):
                for i in range(i0+1, n): T.append(T[i]+r*P); V.append(V[i]); A.append(A[i]+turn*r); H.append(H[i])
        end = L+2*P if ls is not None else L+.35
        dt = 1/240; pre = .5; tt = np.arange(-pre, end+dt, dt)
        if len(T) == 1: T.append(T[0]+1); V.append(V[0]); A.append(A[0]); H.append(H[0])
        f, a = spline(T, V), PchipInterpolator(T, A); cl = lambda x: np.clip(x, T[0], T[-1])
        out = np.zeros((len(tt), NCH)); ang = np.array(a(cl(tt)))
        for c, k in CH:
            lag, hz, z = FEEL[part(c)]
            if c in s.stiff or c[:1]+'*' in s.stiff or '*' in s.stiff: out[:, IDX[c]] = f(cl(tt))[:, IDX[c]]; continue
            hz *= s.snap; lag /= s.snap; w = 2*np.pi*hz; lead = 2*z/w  # aim ahead by the spring's own delay, then add the part's lag
            y = f(cl(tt+lead-lag))[:, IDX[c]]; x = y[0].copy(); v = np.zeros_like(x)
            for i in range(len(tt)): v += (w*w*(y[i]-x)-2*z*w*v)*dt; x += v*dt; out[i, IDX[c]] = x
        if s.noise:  # small slow drift, repeats with the loop
            Q = P or L; r = np.random.default_rng(3)
            for c in ('L', 'R', 'Lf', 'Rf', 'c', 'h'):
                amp = s.noise*(1 if c not in 'ch' else 70)
                for j in range(3): n1, n2 = r.integers(1, 4, 2); ph = r.uniform(0, 6.3, 2); out[:, IDX[c].start+j] += amp*.5*(np.sin(2*np.pi*n1*tt/Q+ph[0])+.6*np.sin(2*np.pi*n2*tt/Q+ph[1]))
        smp = lambda arr, t: np.array([np.interp(t, tt, arr[:, i]) for i in range(arr.shape[1])]).T
        fr = max(10, round(L*fps)); ft = np.arange(fr)*L/fr if ls is not None else np.linspace(0, L, fr)
        o, g = smp(out, ft), smp(ang, ft)
        if ls is not None:
            o2, g2 = smp(out, ft+P), smp(ang, ft+P); k0 = int(np.ceil(ls*fr/L-1e-6)); sh = np.where(np.abs(dA) > 180, dA, 0); g2 = g2-sh
            for i in range(fr):
                u = 1 if i >= k0 else max(0, 1-(ls-ft[i])/.3); u = u*u*(3-2*u)
                o[i] = o[i]*(1-u)+o2[i]*u; g[i] = g[i]*(1-u)+g2[i]*u
        res = []
        for i, t in enumerate(ft):
            j = max(0, np.searchsorted([k[0] for k in K_], t, 'right')-1); j2 = min(j+1, len(K_)-1); u = 0 if j2 == j else (t-K_[j][0])/(K_[j2][0]-K_[j][0]); hh = {}
            for q, sd in enumerate('LR'):
                x, y = H[j][q], H[j2][q]; e = min(1, u*1.6); hh[sd] = (x, y, e*e*(3-2*e)) if isinstance(x, str) and isinstance(y, str) else x
            p = unvec(o[i], hh)
            res.append((p, K.eul(g[i])))
        return res, fr/L
