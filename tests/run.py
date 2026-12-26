"""python3 tests/run.py <luau> : runs the tests without the game"""
import subprocess, sys, os
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); L = sys.argv[1] if len(sys.argv) > 1 else 'luau'
rd = lambda p: open(os.path.join(R, p), encoding='utf-8').read()
ORDER = ['core', 'input', 'world', 'poses', 'camera', 'fx', 'body', 'move', 'fight', 'hud']
def build(case):
    o = [rd('tests/world.luau').replace('local G = {', 'G = {', 1), 'mods = {}', 'local function require(n) return assert(mods[n], n) end']
    for m in ORDER: o.append(f'mods.spidervi_{m} = (function()\n{rd(f"scripts/lib/spidervi_{m}.luau")}\nend)()')
    o.append('(function()\n'+rd('scripts/spidervi.luau')+'\nend)()'); o.append(rd(case)); return ('\n;'.join(o)).replace('G = {', 'G = {', 1)
rc = 0
for c in sys.argv[2:] or ['tests/cases.luau', 'tests/bridge.luau', 'tests/late.luau']:
    p = f'/tmp/spidervi_{os.path.basename(c)}'; open(p, 'w', encoding='utf-8').write(build(c)); r = subprocess.run([L, p], capture_output=True, text=True); print(r.stdout[-9000000:], r.stderr[-2500:]); rc |= r.returncode or 'FAIL' in r.stdout
sys.exit(1 if rc else 0)
