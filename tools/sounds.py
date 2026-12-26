"""All sounds are made here from noise and sine waves."""
import numpy as np, wave, os
R = 44100; rng = np.random.default_rng(6); OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'scripts/spidervi/sounds')
t = lambda s: np.arange(int(s*R))/R
def band(x, lo, hi):
    f = np.fft.rfft(x); k = np.fft.rfftfreq(len(x), 1/R); return np.fft.irfft(f*np.exp(-np.maximum(0, (lo-k)/lo*4)**2-np.maximum(0, (k-hi)/hi*4)**2), len(x))
def save(n, x, peak=.85, fade=.004):
    f = int(fade*R)
    if f: x[:f] *= np.linspace(0, 1, f); x[-f*3:] *= np.linspace(1, 0, f*3)
    x = x/np.abs(x).max()*peak; w = wave.open(f'{OUT}/{n}.wav', 'wb'); w.setparams((1, 2, R, 0, 'NONE', '')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
def sweep(s, a, b, p=1): u = t(s)/s; return np.sin(2*np.pi*np.cumsum(a*(b/a)**(u**p))/R)
for i, k in enumerate((1, 1.12, .91), 1): # a short spit of air, then the line running out
    s = t(.34); n = rng.standard_normal(len(s))
    x = band(n, 2600*k, 7500*k)*np.exp(-s*46)*1.3+band(n, 900*k, 3200*k)*np.exp(-((s-.07)/.05)**2)*.7+sweep(.34, 1900*k, 420*k, .5)*np.exp(-s*30)*.35+band(n, 4200*k, 9500)*np.exp(-s*12)*.16
    save(f'thwip{i}', x)
s = t(.5); n = rng.standard_normal(len(s)); save('zip', band(n, 700, 4200)*np.exp(-((s-.16)/.12)**2)+sweep(.5, 300, 1300)*np.exp(-((s-.13)/.1)**2)*.25+band(n, 3000, 8000)*np.exp(-s*40))
s = t(.6); n = rng.standard_normal(len(s)); save('whoosh', band(n, 220, 1500)*np.exp(-((s-.2)/.13)**2))
s = t(.3); n = rng.standard_normal(len(s)); save('dodge', band(n, 500, 2600)*np.exp(-((s-.09)/.055)**2), .7)
s = t(.35); n = rng.standard_normal(len(s)); save('land', sweep(.35, 150, 52, .5)*np.exp(-s*22)+band(n, 300, 1700)*np.exp(-s*42)*.5)
s = t(.9); n = rng.standard_normal(len(s)); save('slam', sweep(.9, 120, 34, .4)*np.exp(-s*6)*1.2+band(n, 90, 900)*np.exp(-s*13)+band(n, 1500, 6000)*np.exp(-s*30)*.4, .95)
s = t(.26); n = rng.standard_normal(len(s)); save('hit', sweep(.26, 210, 70, .5)*np.exp(-s*26)+band(n, 700, 3800)*np.exp(-s*55))
s = t(.25); n = rng.standard_normal(len(s)); save('catch', sweep(.25, 240, 170)*np.exp(-s*20)*.6+band(n, 1200, 3600)*np.exp(-s*50)*.5, .6)
s = t(.4); save('on', (np.sin(2*np.pi*520*s)*np.exp(-s*12)+np.where(s > .09, np.sin(2*np.pi*780*(s-.09))*np.exp(-(s-.09)*11), 0))*.5, .5)
s = t(.4); save('off', (np.sin(2*np.pi*620*s)*np.exp(-s*12)+np.where(s > .09, np.sin(2*np.pi*410*(s-.09))*np.exp(-(s-.09)*11), 0))*.5, .5)
L = 24*R; n = np.fft.irfft(np.fft.rfft(rng.standard_normal(L))*0+np.fft.rfft(rng.standard_normal(L)), L); x = band(n, 160, 900); g = 1+.35*np.sin(2*np.pi*np.arange(L)/L*7)+.2*np.sin(2*np.pi*np.arange(L)/L*17+1)
x = (x*g)[::2]; R = 22050; save('wind', x, .6, 0)
