"""Poses for the GTA VI ped skeleton: x right, y forward, z up, metres, hips at the origin.

A pose is written as a small dict (hand and foot targets, body bends). `solve` turns it into one absolute
rotation per bone with a two bone IK for arms and legs.
"""
import json, math, os
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
_s = json.load(open(os.path.join(HERE, 'skeleton.json')))
NAMES, ENTRIES, DIRS, PAR = _s['names'], _s['entries'], _s['dirs'], _s['parents']
REST = [np.array(q, float) / np.linalg.norm(q) for q in _s['rest']]
N = len(NAMES)
I = {n: i for i, n in enumerate(NAMES)}

def qm(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return np.array([aw*bx+ax*bw+ay*bz-az*by, aw*by-ax*bz+ay*bw+az*bx, aw*bz+ax*by-ay*bx+az*bw, aw*bw-ax*bx-ay*by-az*bz])
def qc(q): return np.array([-q[0], -q[1], -q[2], q[3]])
def rot(q, v):
    u = q[:3]; t = 2*np.cross(u, v); return v + q[3]*t + np.cross(u, t)
def ax(v, deg):
    v = np.array(v, float); v /= np.linalg.norm(v); h = math.radians(deg)/2; return np.append(v*math.sin(h), math.cos(h))
def nz(v): return v/max(1e-9, np.linalg.norm(v))
def slerp(a, b, t):
    c = a @ b
    if c < 0: b = -b; c = -c
    if c > .9995: r = a+(b-a)*t
    else:
        th = math.acos(c); r = (math.sin((1-t)*th)*a+math.sin(t*th)*b)/math.sin(th)
    return r/np.linalg.norm(r)
def cols(x, y, z):
    m = np.stack([x, y, z], 1); t = np.trace(m)
    if t > 0:
        s = math.sqrt(t+1)*2; q = [(m[2,1]-m[1,2])/s, (m[0,2]-m[2,0])/s, (m[1,0]-m[0,1])/s, .25*s]
    else:
        i = int(np.argmax(np.diag(m))); j = (i+1) % 3; k = (i+2) % 3
        s = math.sqrt(1+m[i,i]-m[j,j]-m[k,k])*2; q = [0]*4
        q[i] = .25*s; q[j] = (m[j,i]+m[i,j])/s; q[k] = (m[k,i]+m[i,k])/s; q[3] = (m[k,j]-m[j,k])/s
    return np.array(q)/np.linalg.norm(q)
X = np.array([1., 0, 0]); Y = np.array([0, 1., 0]); Z = np.array([0, 0, 1.]); ID = np.array([0, 0, 0, 1.])
def frame(dr, z): return cols(dr, np.cross(z, dr), z)
def eul(e):
    """pitch (backwards +, forwards -), roll, yaw in degrees"""
    return qm(ax(Z, e[2]), qm(ax(Y, e[1]), ax(X, e[0])))

LOC = [REST[i] if PAR[i] < 0 else qm(qc(REST[PAR[i]]), REST[i]) for i in range(N)]
S = {'L': -1, 'R': 1}
J = {s: {k: I[f'SKEL_{s}_{n}'] for k, n in dict(clav='Clavicle', ua='UpperArm', fa='Forearm', ha='Hand', th='Thigh', ca='Calf', fo='Foot', toe='Toe0').items()} for s in 'LR'}
FING = {s: [[I[f'SKEL_{s}_Finger0{b}'] for b in (1, 2)]]+[[I[f'SKEL_{s}_Finger{a}{b}'] for b in (1, 2, 3)] for a in range(1, 5)] for s in 'LR'}
LU, LF, LT, LC = .28, .25, .44, .42

# how each limb bone sits around its own direction in the rest pose
FIX = {}
for s in 'LR':
    for a, b in (('ua', 'fa'), ('th', 'ca')):
        ia, ib = J[s][a], J[s][b]; u, f = rot(REST[ia], X), rot(REST[ib], X); z = nz(np.cross(u, f)); hz = rot(REST[ia], Z)
        sg = 1 if z @ hz >= 0 else -1
        z = nz(hz-u*(hz @ u)); zb = nz(hz-f*(hz @ f))
        FIX[s, a] = (sg, qm(qc(frame(u, z)), REST[ia]), qm(qc(frame(f, zb)), REST[ib]))
HIP = {s: np.array([S[s]*.095, 0, -.03]) for s in 'LR'}
ANK = {s: np.array([S[s]*.10, -.02, -.875]) for s in 'LR'}
SHO = {s: np.array([S[s]*.175, -.01, .47]) for s in 'LR'}

def ik(root, tgt, a, b, pole):
    v = tgt-root; D = min(max(np.linalg.norm(v), abs(a-b)+.03), (a+b)*.995); t = nz(v)
    c = (a*a+D*D-b*b)/(2*a*D); p = nz(pole-t*(pole @ t)); u = nz(t*c+p*math.sqrt(max(0, 1-c*c))); f = nz(t*D-u*a); return u, f
def limb(W, s, a, b, u, f, pole_z):
    sg, ra, rb = FIX[s, a]; z = np.cross(u, f)*sg
    z = nz(z) if np.linalg.norm(z) > .02 else nz(pole_z-u*(pole_z @ u))
    W[J[s][a]] = qm(frame(u, z), ra); W[J[s][b]] = qm(frame(f, nz(z-f*(z @ f))), rb)

# finger bend in degrees for the three joints of index, middle, ring, little finger; last: thumb
_o, _f = (10, 16, 8), (84, 96, 58)
HANDS = {
    'open': ((6, 10, 6), (8, 14, 8), (10, 16, 8), (8, 14, 8), 0), 'flat': ((0, 4, 2),)*4+(-6,), 'soft': ((18, 30, 18), (24, 36, 20), (30, 40, 22), (34, 42, 24), 4),
    'grip': ((66, 84, 46), (70, 88, 48), (72, 88, 48), (74, 86, 48), 10), 'fist': (_f, _f, _f, _f, 12),
    'web': ((2, 4, 2), (76, 96, 50), (78, 96, 50), (4, 6, 4), -12), 'claw': ((4, 34, 30),)*4+(-4,),
}
DEF = dict(p=(0, 0, 0), pr=(0, 0, 0), c=(0, 0, 0), h=(0, 0, 0), L=(.10, .03, -.50), R=(.10, .03, -.50), Le=(.5, -.7, -.3), Re=(.5, -.7, -.3),
           Lf=(0, 0, 0), Rf=(0, 0, 0), Ly=8, Ry=8, Lp=0, Rp=0, Lw=0, Rw=0, Lt=0, Rt=0, Lh='soft', Rh='soft', Ls=0, Rs=0, Lk=None, Rk=None, Lo=None, Ro=None)
PAIRS = [('L', 'R'), ('Le', 'Re'), ('Lf', 'Rf'), ('Ly', 'Ry'), ('Lp', 'Rp'), ('Lw', 'Rw'), ('Lt', 'Rt'), ('Lh', 'Rh'), ('Ls', 'Rs'), ('Lk', 'Rk'), ('Lo', 'Ro')]

def mirror(k):
    k = {**DEF, **k}; o = dict(k)
    for a, b in PAIRS: o[a], o[b] = k[b], k[a]
    o['p'] = (-k['p'][0], k['p'][1], k['p'][2])
    for n in ('pr', 'c', 'h'): o[n] = (k[n][0], -k[n][1], -k[n][2])
    return o
def solve(k):
    """-> root offset, absolute rotation per bone, named joint points"""
    k = {**DEF, **k}; W = [None]*N; pos = np.array(k['p'], float)
    Rp = eul(k['pr']); Rc = qm(Rp, eul(k['c'])); Rh = qm(Rc, eul(k['h']))
    W[0] = qm(Rp, REST[0])
    for i in range(1, 9): W[i] = qm(slerp(Rp, Rc, (i-1)/7), REST[i])
    W[9] = qm(slerp(Rc, Rh, .35), REST[9]); W[10] = qm(slerp(Rc, Rh, .7), REST[10]); W[I['SKEL_Head']] = qm(Rh, REST[I['SKEL_Head']])
    mid = pos+rot(Rp, np.array([0, .0, .20])); neck = mid+rot(slerp(Rp, Rc, .75), np.array([0, 0, .32]))
    pts = {'pel': pos, 'mid': mid, 'neck': neck, 'head': neck+rot(Rh, np.array([0, .02, .17]))}
    for s in 'LR':
        m = np.array([S[s], 1, 1.]); j = J[s]
        W[j['clav']] = qm(qm(Rc, ax(Y, -S[s]*k[s+'s'])), REST[j['clav']])
        sh = neck+rot(Rc, SHO[s]-np.array([0, 0, .52])+np.array([0, 0, k[s+'s']*.0025])); tg = sh+rot(Rc, np.array(k[s], float)*m); pl = rot(Rc, np.array(k[s+'e'], float)*m)
        u, f = ik(sh, tg, LU, LF, pl); limb(W, s, 'ua', 'fa', u, f, rot(Rc, Z))
        h = qm(ax(f, k[s+'t']*S[s]), qm(W[j['fa']], LOC[j['ha']]))
        if k[s+'w']: h = qm(h, ax(Z, k[s+'w']))
        W[j['ha']] = h
        if k[s+'o'] is not None: # where the fingers point and where the palm looks, seen from the chest
            o = np.array(k[s+'o'], float); fd = nz(rot(Rc, o[:3]*m)); pn = rot(Rc, o[3:6]*m); pn = nz(pn-fd*(pn @ fd)); z = pn*(1 if s == 'L' else -1)
            q = cols(fd, np.cross(z, fd), z); wgt = o[6] if len(o) > 6 else 1; W[j['ha']] = slerp(h, q, wgt)
        hs = k[s+'h']
        if isinstance(hs, str): hs = (hs, hs, 0)
        A_, B_ = HANDS[hs[0]], HANDS[hs[1]]
        for a in range(1, 5):
            for b in range(3): W[FING[s][a][b]] = ('loc', ax(Z, -(A_[a-1][b]*(1-hs[2])+B_[a-1][b]*hs[2])))
        for b in range(2): W[FING[s][0][b]] = ('loc', qm(LOC[FING[s][0][b]], ax(Z, -(A_[4]*(1-hs[2])+B_[4]*hs[2]))))
        hp = pos+rot(Rp, HIP[s]); an = pos+rot(Rp, ANK[s]+np.array(k[s+'f'], float)*m)
        out = math.radians(k[s+'y']); kp = np.array(k[s+'k'], float)*m if k[s+'k'] else np.array([S[s]*(.05+math.sin(out)), math.cos(out), .0])
        u2, f2 = ik(hp, an, LT, LC, rot(Rp, kp)); limb(W, s, 'th', 'ca', u2, f2, rot(Rp, X))
        shin = f2  # the foot stays at a right angle to the shin unless pointed
        lg = nz(an-hp); kn = rot(Rp, kp); side = np.cross(kn-lg*(kn @ lg), -lg); side = nz(side) if np.linalg.norm(side) > 1e-3 else rot(Rp, X)  # the axis of the knee
        side = nz(side-shin*(side @ shin))
        base = cols(side, np.cross(-shin, side), -shin)
        W[j['fo']] = qm(qm(base, ax(X, k[s+'p'])), REST[j['fo']])
        toe = rot(qm(base, ax(X, k[s+'p'])), np.array([0, .15, -.05]))
        pts.update({s+'sh': sh, s+'el': sh+u*LU, s+'ha': sh+u*LU+f*LF, s+'hp': hp, s+'kn': hp+u2*LT, s+'an': hp+u2*LT+f2*LC})
        pts[s+'to'] = pts[s+'an']+toe
    for i in range(N):
        if W[i] is None: W[i] = qm(W[PAR[i]], LOC[i])
        elif isinstance(W[i], tuple): W[i] = qm(W[PAR[i]], W[i][1])
    return pos, np.array(W), pts
def tilt(T, W, pts, pos):
    """turns the whole body about the hips"""
    return pos, np.array([qm(T, q) for q in W]), {n: pos+rot(T, p-pos) for n, p in pts.items()}
