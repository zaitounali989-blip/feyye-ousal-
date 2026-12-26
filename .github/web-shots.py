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
    # Jawle 3a kel l features: l molakhas (yom, 7, 30), l e3dedet, l bayt w l shoghol, l sowt.
    c = b.new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=2, has_touch=True)
    g = c.new_page(); g.goto(url); g.wait_for_timeout(15000)
    g.mouse.click(50, 36); g.wait_for_timeout(15000); t = lambda n: g.screenshot(path=f'shots/tour-{n}.png'); t('1-start')
    g.mouse.click(90, 95); g.wait_for_timeout(5000); t('2-today')
    g.mouse.click(195, 90); g.wait_for_timeout(2500); t('3-week')
    g.mouse.click(70, 90); g.wait_for_timeout(2500); t('4-month')
    g.go_back() if False else g.mouse.click(362, 28); g.wait_for_timeout(3000)
    g.mouse.click(37, 36); g.wait_for_timeout(2500); t('5-settings')
    g.mouse.click(195, 200); g.wait_for_timeout(2000)
    g.mouse.move(195, 640); g.mouse.down(); g.mouse.move(195, 250, steps=12); g.mouse.up(); g.wait_for_timeout(2500); t('6-sheet')
    c.close()
    # Zoom 2arib: asma2 l shaweri3 w l ma7allet, w ba7es 3an sherke.
    for scheme in ('light', 'dark'):
        c = b.new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=2, has_touch=True, color_scheme=scheme)
        g = c.new_page(); g.on('console', lambda m: log.write(f'shops {m.type}: {m.text}\n')); g.goto(url); g.wait_for_timeout(15000)
        g.mouse.click(50, 36); g.wait_for_timeout(12000)
        g.mouse.click(230, 36); g.wait_for_timeout(5000); g.mouse.click(230, 34); g.wait_for_timeout(1500)
        g.keyboard.type('iisesolutions', delay=60); g.wait_for_timeout(6000); g.screenshot(path=f'shots/shops-{scheme}-1-search.png')
        g.mouse.click(230, 92); g.wait_for_timeout(12000); g.screenshot(path=f'shots/shops-{scheme}-2-found.png')
        g.mouse.move(195, 400); g.mouse.wheel(0, 250); g.wait_for_timeout(9000); g.screenshot(path=f'shots/shops-{scheme}-3-wider.png')
        g.mouse.move(195, 400); g.mouse.down(); g.mouse.move(380, 420, steps=10); g.mouse.up(); g.wait_for_timeout(9000); g.screenshot(path=f'shots/shops-{scheme}-4-moved.png')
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
