"""Bakes the clips: scripts/lib/spidervi_poses*.luau for VISE's own pose service and compat/fortviemote/*.vian for the FortVIemote plugin."""
import os, struct, glob, numpy as np, posekit as K
from clips import C
ROOT = os.path.dirname(K.HERE); FPS = 12
MAIN = [f'SKEL_Spine{i}' for i in range(7)]+['SKEL_Neck0', 'SKEL_Neck2', 'SKEL_Head']+[f'SKEL_{s}_{b}' for s in 'LR' for b in ('Clavicle', 'UpperArm', 'Forearm', 'Hand', 'Thigh', 'Calf', 'Foot')]
FNG = {s: [K.NAMES[b] for f in K.FING[s] for b in f] for s in 'LR'}; HN = list(K.HANDS)
def loc(W, n):
    i = K.I[n]; q = K.qm(K.qc(W[K.PAR[i]]), W[i]); q = q/np.linalg.norm(q); return q if q[3] >= 0 else -q
def num(v): s = f'{v:.3f}'.rstrip('0').rstrip('.'); return '0' if s in ('-0', '') else s.replace('0.', '.', 1) if s.startswith(('0.', '-0.')) else s
def arr(v): return '{'+','.join(num(x) for x in v)+'}'
def arr5(v): return '{'+','.join(f'{x:.5f}' for x in v)+'}'
def code(v): # 0..8280 as two characters
    v = int(v); return ''.join(chr(126 if c == 92 else c) for c in (35+v//91, 35+v % 91))
def sc(x, r=1.): return code(round((min(1, max(-1, x/r))+1)*4140))
def grip(W, pts, s): return pts[s+'ha']+K.rot(W[K.I[f'SKEL_{s}_Hand']], K.X)*.08
LIMB = [[K.I[f'SKEL_{s}_{b}'] for b in ('UpperArm', 'Forearm', 'Hand')] for s in 'LR']+[[K.I[f'SKEL_{s}_{b}'] for b in ('Thigh', 'Calf', 'Foot')] for s in 'LR']
def ang(a, b): return np.degrees(2*np.arccos(np.clip(np.abs((a*b).sum(-1)), 0, 1)))
def smooth(W, loop, k0, top=22.): # an elbow or knee that would flip from one picture to the next turns over a few pictures instead
    n = len(W); nb = lambda i, d: (i+d if i+d < n else k0+(i+d-n)) if loop and i+d >= n else (n-1 if loop and d < 0 and i == 0 and k0 == 0 else min(n-1, max(0, i+d)))
    N1 = np.array([nb(i, 1) for i in range(n)]); N0 = np.array([nb(i, -1) for i in range(n)]); al = lambda q, r: q*np.where((q*r).sum(-1, keepdims=True) < 0, -1, 1)
    base = W[:, K.I['SKEL_Spine6']]; rb = [np.array([K.qm(K.qc(b), q) for b, q in zip(base, W[:, j])]) if any(j in l for l in LIMB[:2]) else W[:, j].copy() for j in range(K.N)]
    for l in LIMB:
        for _ in range(60):
            bad = np.zeros(n, bool)
            for j in l: s = ang(rb[j], rb[j][N1]); bad |= s > top
            if not bad.any(): break
            m = bad.copy(); m[N1[bad]] = True; m[N0[bad]] = True
            for j in l: q = rb[j]; r = q*2+al(q[N1], q)+al(q[N0], q); r /= np.linalg.norm(r, axis=1, keepdims=True); rb[j] = np.where(m[:, None], r, q)
        for j in l: W[:, j] = np.array([K.qm(b, q) for b, q in zip(base, rb[j])]) if l in LIMB[:2] else rb[j]
    return W
def kids(W, W0): # toes, fingers and small helper bones follow their parent
    top = {j for l in LIMB for j in l}
    for i in range(1, K.N):
        if i in top: continue
        a = K.PAR[i]; ch = i
        while a > 0 and a not in top: a = K.PAR[a]
        if a in top: W[:, i] = np.array([K.qm(K.qm(w, K.qc(w0)), q) for w, w0, q in zip(W[:, a], W0[:, a], W0[:, i])])
    return W
CACHE = {}
def track(n): # everything about a clip, 60 pictures a second
    if n in CACHE: return CACHE[n]
    c = C[n]; fr, f = c.bake(60); W, P, H, G, T, R = [], [], [], [], [], []
    for p, t in fr:
        pos, w, pts = K.solve(p); W.append(w); P.append(pos); T.append(t); R.append(K.eul(p['pr'])); G.append([(grip(w, pts, s)-pos) for s in 'LR']); hh = []
        for s in 'LR': h = p[s+'h']; hh.append((h, h, 0) if isinstance(h, str) else h)
        H.append(hh)
    W = np.array(W); W = kids(smooth(W.copy(), c.loop is not None, start(c, len(fr))), W)
    CACHE[n] = (W, P, H, G, T, R); return CACHE[n]
def at(n, k): # picture k, fractions allowed
    c = C[n]; W, P, H, G, T, R = track(n); N = len(W); i = int(k); u = k-i; i = min(i, N-1); j = i+1
    if j >= N: j = start(c, N) if c.loop is not None else N-1
    sl = lambda a, b: K.slerp(a, b, u)
    w = np.array([sl(a, b) for a, b in zip(W[i], W[j])]) if u > 1e-6 else W[i]; t = sl(T[i], T[j]); pos = P[i]*(1-u)+P[j]*u; r = sl(R[i], R[j])
    hands = [pos+K.rot(t, G[i][s]*(1-u)+G[j][s]*u) for s in (0, 1)]
    return w, np.array([K.qm(t, q) for q in w]), pos, K.qm(t, r), hands, H[i]
def frame(n, k):
    w, _, pos, r, hands, hh = at(n, k); r = r if r[3] >= 0 else -r
    return ''.join(sc(x) for x in r)+''.join(sc(x, 1.2) for x in (*pos, *hands[0], *hands[1]))+''.join(code(HN.index(h[0])+8*HN.index(h[1])+64*round(h[2]*100)) for h in hh)+''.join(sc(x) for b in MAIN for x in loc(w, b))
def times(n, fps): # which of the 60 pictures a second
    c = C[n]; N = len(track(n)[0]); fr = max(10 if fps > 20 else 5, round(c.len*fps)); return [i*N/fr for i in range(fr)] if c.loop is not None else [i*(N-1)/(fr-1) for i in range(fr)]
def start(c, fr): return int(np.ceil(c.loop*fr/c.len-1e-6)) if c.loop is not None else 0
def luau():
    o = ['-- made by tools/build.py: rotations of every bone in its parent, 12 pictures a second, 24 for the quick clips. Do not edit by hand.', 'local D = {}',
         'D.bones = {'+','.join(f'"{b}"' for b in MAIN)+'}', 'D.fingers = {L={'+','.join(f'"{b}"' for b in FNG['L'])+'},R={'+','.join(f'"{b}"' for b in FNG['R'])+'}}',
         # never move by themselves: the two bones on the root, the toes, and a neck bone that some skeletons have in between
         'D.fixed = {SKEL_Pelvis='+arr5(K.REST[0])+',SKEL_Spine_Root='+arr5(K.REST[1])+''.join(f',{n}='+arr5(loc(np.array(K.REST), n)) for n in ('SKEL_L_Toe0', 'SKEL_R_Toe0'))+',SKEL_Neck1={0,0,0,1}}', 'D.order = {'+','.join(f'"{h}"' for h in HN)+'}', 'D.hands = {']
    for h in HN:
        W = K.solve({'Lh': h, 'Rh': h})[1]; o.append(f'{h}={{L={arr([x for b in FNG["L"] for x in loc(W, b)])},R={arr([x for b in FNG["R"] for x in loc(W, b)])}}},')
    o += ['}', 'D.clips = {']
    for n, c in C.items():
        if n.endswith('_l') and n[:-2]+'_r' in C and n[:-2] not in ('wrun', 'glide', 'dodge'): o.append(f'{n}={{mirror="{n[:-2]}_r"}},'); continue
        fr = times(n, 24 if c.len < .75 else FPS)
        o.append(f'{n}={{len={num(c.len)},loop={num(c.loop) if c.loop is not None else "false"},n={len(fr)},first={start(c, len(fr))},d="'+''.join(frame(n, k) for k in fr)+'"},')
    o.append('}\nreturn D\n'); open(f'{ROOT}/scripts/lib/spidervi_poses.luau', 'w', newline='\n').write('\n'.join(o))
def vian():
    d = f'{ROOT}/compat/fortviemote'; [os.remove(f) for f in glob.glob(d+'/*.vian')]
    ent = b''.join(struct.pack('<IIiiI', *K.ENTRIES[i])+struct.pack('<3f', *K.DIRS[i]) for i in range(K.N)); tot = 0
    for n, c in C.items():
        fr = times(n, 30); rows, pv = [], None
        for k in fr:
            _, W, pos, *_r = at(n, k)
            if pv is not None: W = W*np.where((W*pv).sum(1, keepdims=True) < 0, -1, 1)
            pv = W; rows.append(np.concatenate([pos, W.reshape(-1)]))
        loop = c.loop is not None; ls = min(start(c, len(fr)), len(fr)-9) if loop else 0; rate = len(fr)/c.len if loop else (len(fr)-1)/c.len
        if not loop: rows += [rows[-1]]*75
        out = np.array(rows, '<f4'); assert np.isfinite(out).all(), n
        b = b'VIAN'+struct.pack('<IfIIIII', 3, rate, len(rows), K.N, int(loop), ls, 0)+struct.pack('<9f', 1, 0, 0, 0, 1, 0, 0, 0, 1)+ent+out.tobytes()
        open(f'{d}/spidervi_{n}.vian', 'wb').write(b); tot += len(b)
    print(len(C), 'clips', tot//1024, 'KiB')
if __name__ == '__main__': luau(); vian(); print(os.path.getsize(f'{ROOT}/scripts/lib/spidervi_poses.luau')//1024, 'KiB poses')
