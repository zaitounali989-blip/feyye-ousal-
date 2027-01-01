"""Bi moshe l GPS l wehme 3a tari2 7a2i2e men nafs l server."""
import json, math, subprocess, time, urllib.parse, urllib.request
q = {'locations': [{'lat': 33.872, 'lon': 35.4955}, {'lat': 33.8960, 'lon': 35.4820}], 'costing': 'auto', 'directions_type': 'none'}
r = urllib.request.Request('https://valhalla1.openstreetmap.de/route?json=' + urllib.parse.quote(json.dumps(q)),
                           headers={'user-agent': 'FeyyeOusal/0.19 (+https://github.com/zaitounali989-blip/feyye-ousal-)'})
shape = json.load(urllib.request.urlopen(r))['trip']['legs'][0]['shape']
pts, i, lat, lng = [], 0, 0, 0
def num():
    global i
    shift = value = 0
    while True:
        b = ord(shape[i]) - 63; i += 1; value |= (b & 31) << shift; shift += 5
        if b < 32: return ~(value >> 1) if value & 1 else value >> 1
while i < len(shape): lat += num(); lng += num(); pts.append((lat / 1e6, lng / 1e6))
def far(a, b): return math.hypot(a[0] - b[0], (a[1] - b[1]) * .83) * 111195
walk = [pts[0]]
for p in pts[1:]:
    a = walk[-1]; n = int(far(a, p) // 14)
    walk += [(a[0] + (p[0] - a[0]) * k / (n + 1), a[1] + (p[1] - a[1]) * k / (n + 1)) for k in range(1, n + 1)] + [p]
fix = lambda p: subprocess.run(['adb', 'emu', 'geo', 'fix', f'{p[1]:.6f}', f'{p[0]:.6f}'], capture_output=True)
shot = lambda n: open(f'shots/{n}.png', 'wb').write(subprocess.run(['adb', 'exec-out', 'screencap', '-p'], capture_output=True).stdout)
print('points', len(walk), 'metres', round(sum(far(a, b) for a, b in zip(walk, walk[1:]))))
for k, p in enumerate(walk[:110]):
    fix(p); time.sleep(1)
    if k in (12, 40, 75, 108): shot(f'n-drive-{k:03}')
# Ghalat bel tari2: 250 metr 3al shmel.
a = walk[109]
for k in range(1, 16): fix((a[0] - k * .00006, a[1] + k * .00022)); time.sleep(1)
time.sleep(10); shot('p-rerouted')
