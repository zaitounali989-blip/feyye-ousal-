"""Bi jarreb l site b Chrome w bi sawwer. Ma byeb3at wala report."""
import sys
from playwright.sync_api import sync_playwright
url = sys.argv[1]
with sync_playwright() as p:
    b = p.chromium.launch(args=['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
    log = open('shots/log.txt', 'w')
    for name, w, h, ratio in [('phone', 390, 844, 2), ('wide', 1280, 800, 1)]:
        c = b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=ratio, has_touch=name == 'phone',
                          geolocation={'latitude': 33.848, 'longitude': 35.4935}, permissions=['geolocation'])
        g = c.new_page()
        g.on('console', lambda m: log.write(f'{name} {m.type}: {m.text}\n'))
        g.on('pageerror', lambda e: log.write(f'{name} ERROR {e}\n'))
        g.on('requestfailed', lambda r: log.write(f'{name} FAILED {r.url[:150]} {r.failure}\n'))
        g.on('response', lambda r: r.status >= 400 and log.write(f'{name} {r.status} {r.url[:150]}\n'))
        shot = lambda n: g.screenshot(path=f'shots/{name}-{n}.png')
        g.goto(url); g.wait_for_timeout(25000); shot('0-intro')
        g.mouse.click(50 if name == 'phone' else 440, 36); g.wait_for_timeout(15000); shot('1-start')
        # Bi lawha b ras l lawha: x men l yamin (3arabe).
        x = w - 160
        over = '''([x,y]) => { let out=[], r=document, seen=new Set();
          while (r && !seen.has(r)) { seen.add(r); const l=r.elementsFromPoint(x,y).slice(0,6);
            out.push(l.map(e=>e.tagName+'.'+(e.className.baseVal??e.className)+'#'+e.id+':'+getComputedStyle(e).pointerEvents).join(' > ')); r=l[0]&&l[0].shadowRoot; }
          return out.join(' || ') }'''
        log.write(f'{name} OVER {g.evaluate(over, [x, 36])}\n')
        g.mouse.click(x, 36); g.wait_for_timeout(5000); shot('2-pick')
        g.mouse.click(x, 34); g.wait_for_timeout(1500)
        g.keyboard.type('Damour', delay=60); g.wait_for_timeout(6000); shot('3-search')
        g.mouse.click(x, 92); g.wait_for_timeout(6000); shot('4-found')
        g.mouse.click(x, 222 if name == "wide" else h - 102); g.wait_for_timeout(18000); shot('5-routes')
        c.close()
    # 3atme, w tafasil awwal 2ate3.
    c = b.new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=2, has_touch=True, color_scheme='dark')
    g = c.new_page(); g.goto(url); g.wait_for_timeout(15000)
    g.mouse.click(50, 36); g.wait_for_timeout(15000); g.screenshot(path='shots/dark-1-start.png')
    g.mouse.click(230, 680); g.wait_for_timeout(5000); g.screenshot(path='shots/dark-2-detail.png')
    c.close()
    # L lawha lezem te7me l map ta7ta 3a kel ndafet shashe.
    for w, h, ratio in [(390, 844, 1), (390, 844, 3), (412, 915, 2.625), (700, 800, 1)]:
        c = b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=ratio)
        g = c.new_page(); g.goto(url); g.wait_for_timeout(12000)
        g.mouse.click(50 if w < 600 else 150, 36); g.wait_for_timeout(10000)
        log.write(f'check {w}x{h}@{ratio} OVER {g.evaluate(over, [w - 160, 36])}\n')
        c.close()
    log.close(); b.close()
