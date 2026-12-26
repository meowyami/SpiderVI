"""Contact sheet: python3 sheet.py out.png clip clip ...  (upper row from the side, lower row from behind and above, like in the game)"""
import sys, numpy as np, posekit as K; from PIL import Image, ImageDraw; from clips import C
RAD = [('pel','mid',.135),('mid','neck',.145)]+[(s+a,s+b,r) for s in 'LR' for a,b,r in(('sh','el',.05),('el','ha',.042),('hp','kn',.08),('kn','an',.058),('an','to',.042))]
def draw(d, pts, R, cx, cy, sc, W=None):
    q = {n: K.rot(R, p) for n, p in pts.items()}; seg = []
    for a, b, r in RAD:
        for i in range(9): seg.append((q[a]*(1-i/8)+q[b]*i/8, r*(1-.12*i/8), a))
    seg += [(q['neck']*.4+q['head']*.6, .06, 'h'), (q['head'], .105, 'h'), (q['head']+K.rot(R, K.rot(HR[0], np.array([0,.09,0]))), .035, 'nose')]
    for p, r, n in sorted(seg, key=lambda s: -s[0][1]):
        x, y = cx+p[0]*sc, cy-p[2]*sc; sh = 1-.25*min(1, max(0, (p[1]+.5)))
        c = (214,70,60) if n[0] == 'R' else (70,110,220) if n[0] == 'L' else (250,225,120) if n == 'nose' else (150,150,160); c = tuple(int(v*sh) for v in c); R_ = r*sc
        d.ellipse((x-R_, y-R_, x+R_, y+R_), fill=c); d.ellipse((x-R_*.62, y-R_*.75, x+R_*.4, y+R_*.2), fill=tuple(min(255, int(v*1.16)) for v in c))
HR = [K.ID]
if __name__ == '__main__':
    names = sys.argv[2:]; n = 12; w, h = 150, 330; im = Image.new('RGB', (w*n, h*len(names)), (34,38,46)); d = ImageDraw.Draw(im)
    side = K.ax(K.Z, 90); back = K.ax(K.X, 14)
    for r, nm in enumerate(names):
        fr, fps = C[nm].bake(); end = len(fr) if C[nm].loop is None else min(len(fr), int(1.75*fps))
        for i in range(n):
            f = int(i*(end-1)/(n-1)); p, T = fr[f]; pos, W, pts = K.solve(p); _, W, pts = K.tilt(T, W, pts, pos); HR[0] = K.qm(W[K.I['SKEL_Head']], K.qc(K.REST[K.I['SKEL_Head']]))
            draw(d, pts, K.ax(K.Z, -90), i*w+75, r*h+88, 72); draw(d, pts, back, i*w+75, r*h+245, 72); d.text((i*w+4, r*h+2), f'{nm} {f/fps:.2f}', fill=(200,200,210))
    im.save(sys.argv[1])
