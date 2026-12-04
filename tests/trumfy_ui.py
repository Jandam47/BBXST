# Trumfy (54): kolečko Hráči → Trumfy, nová hra s QR, soupeř se přidá z přehledu, tahy na dvou telefonech,
# odhalení kola, konec hry, odveta, vzdání. Spouštět po čerstvém tests/ui-up.sh.
import re, subprocess, os
from playwright.sync_api import sync_playwright

BASE = 'http://localhost:8080/'
OUT = '/tmp/shots/'
os.makedirs(OUT, exist_ok=True)
errors = []
def sql(q):
    out = subprocess.check_output(['psql', '-h', '/tmp/pg', '-p', '5499', '-U', 'postgres', '-d', 'bbx', '-tAqc', q]).decode().strip()
    return out.splitlines()[0].strip() if out else out

def phone(b, email):
    c = b.new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=2, service_workers='block')
    pg = c.new_page()
    pg.on('console', lambda m: m.type == 'error' and not re.search(r'realtime|websocket|WebSocket|404', m.text) and errors.append(m.text))
    pg.on('pageerror', lambda e: errors.append('PAGEERROR ' + str(e)))
    pg.goto(BASE + '#/login'); pg.fill('input[name=email]', email); pg.fill('input[name=password]', 'x')
    pg.click('#f-login button'); pg.wait_for_selector('.t-card')
    return pg

def state(gid):
    return sql(f"select status || ' ' || coalesce(turn, 0) || ' ' || round || ' ' || cardinality(deck1) || ' ' || cardinality(deck2) || ' ' || cardinality(pot) from trump_games where id = '{gid}'").split()

with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    # hráč (ne admin) Trumfy nevidí (55)
    x = phone(b, 'hrac3@test.cz')
    x.click('.tabbar a[data-tab=players]'); x.wait_for_selector('.cw-overlay .cw-sec')
    assert x.locator('.cw-sec[aria-label^="Trumfy"]').count() == 0
    x.goto(BASE + '#/trumfy'); x.wait_for_selector('.empty h2')
    assert 'testujeme' in x.inner_text('.empty h2')
    x.goto(BASE + '#/help'); x.wait_for_selector('.help-sec')
    assert x.locator('#h-trumfy').count() == 0
    x.context.close()

    sql("update profiles set role = 'admin' where nick in ('Hrac1', 'Hrac2')")
    a = phone(b, 'hrac1@test.cz'); c = phone(b, 'hrac2@test.cz')

    # 1) kolečko Hráči → Trumfy → přehled
    a.click('.tabbar a[data-tab=players]'); a.wait_for_selector('.cw-overlay .cw-sec')
    a.dispatch_event('.cw-sec[aria-label^="Trumfy"]', 'click')
    a.wait_for_url(re.compile(r'#/trumfy$')); a.wait_for_selector('.tf-hero h1')
    a.click('[data-all]'); a.wait_for_selector('.tf-gallery .tf-card')
    assert a.locator('.tf-gallery .tf-card').count() == 30
    a.screenshot(path=OUT + '600_trumfy_gallery.png')
    a.click('.modal [data-close]'); a.wait_for_timeout(300)
    a.screenshot(path=OUT + '601_trumfy_lobby.png', full_page=True)

    # 2) nová hra → čekání s QR
    a.click('[data-new]'); a.wait_for_selector('.tf-wait .tf-qr svg')
    gid = re.search(r'#/trumfy/([0-9a-f-]{36})', a.url).group(1)
    a.screenshot(path=OUT + '602_trumfy_wait.png')

    # 3) soupeř ji najde v přehledu → Hrát → obě strany ve hře
    c.goto(BASE + '#/trumfy'); c.wait_for_selector(f'[data-join="{gid}"]')
    c.click(f'[data-join="{gid}"]'); c.wait_for_url(re.compile(gid)); c.wait_for_selector('.tf-score')
    a.wait_for_selector('.tf-score', timeout=6000)
    st = state(gid); assert st[0] == 'active' and st[3] == '15' and st[4] == '15', st
    assert a.inner_text('.tf-pl.me b') == '15' and a.inner_text('.tf-pl.op .tf-nick') == 'Hrac2'

    # 4) kdo je na tahu, má klikací řádky; druhý ne
    turn = int(st[1]); on, off = (a, c) if turn == 1 else (c, a)
    assert on.locator('.tf-card.play button.tf-row').count() == 6
    assert off.locator('button.tf-row').count() == 0 and 'Vybírá' in off.inner_text('.tf-turn')
    on.screenshot(path=OUT + '603_trumfy_my_turn.png')
    on.click('button.tf-row[data-stat=attack]'); on.wait_for_selector('.tf-reveal')
    assert 'Útok' in on.inner_text('.tf-rv-stat') and on.locator('.tf-reveal .tf-card').count() == 2
    on.wait_for_timeout(500); on.screenshot(path=OUT + '604_trumfy_reveal.png')
    off.wait_for_selector('.tf-reveal', timeout=6000)
    assert 'Útok' in off.inner_text('.tf-rv-stat')
    off.click('[data-rv-ok]'); on.click('[data-rv-ok]')
    st = state(gid); assert st[2] == '2' and int(st[3]) + int(st[4]) + int(st[5]) == 30, st

    # 5) dohrát: kdo je na tahu, vybere vždy výdrž – dokud hra neskončí (pojistka 160 tahů)
    for i in range(160):
        st = state(gid)
        if st[0] != 'active': break
        pl = a if st[1] == '1' else c
        pl.wait_for_selector('.tf-card.play button.tf-row', timeout=8000)
        if pl.locator('[data-rv-ok]').count(): pl.click('[data-rv-ok]')
        pl.click('button.tf-row[data-stat=stamina]' if i % 2 else 'button.tf-row[data-stat=defense]')
        pl.wait_for_selector('.tf-reveal'); pl.click('[data-rv-ok]')
        other = c if pl is a else a
        if other.locator('[data-rv-ok]').count(): other.click('[data-rv-ok]')
    st = state(gid); assert st[0] == 'done', st
    for x in (a, c):
        x.wait_for_selector('.tf-end', timeout=6000)
        if x.locator('[data-rv-ok]').count(): x.click('[data-rv-ok]')
    a.screenshot(path=OUT + '605_trumfy_end.png')
    winner = sql(f"select winner from trump_games where id = '{gid}'")
    wtxt = a.inner_text('.tf-end h2')
    assert ('Vyhrál jsi' in wtxt) == (winner == '1'), (winner, wtxt)

    # 6) odveta: jeden klepne, druhý se přepne sám
    a.click('[data-rematch]'); a.wait_for_url(re.compile(r'#/trumfy/(?!' + gid + ')'))
    g2 = re.search(r'#/trumfy/([0-9a-f-]{36})', a.url).group(1)
    c.wait_for_url(re.compile(g2), timeout=8000); c.wait_for_selector('.tf-score')
    assert state(g2)[0] == 'active'

    # 7) vzdání → soupeř vidí výhru
    c.click('[data-leave]'); c.click('.modal .btn.danger, .modal button:has-text("Vzdát")')
    c.wait_for_selector('.tf-end'); a.wait_for_selector('.tf-end', timeout=6000)
    assert 'Vyhrál jsi' in a.inner_text('.tf-end h2') and 'vzdal' in a.inner_text('.tf-end')
    a.goto(BASE + '#/trumfy'); a.wait_for_selector('.tf-list .tf-res')
    a.screenshot(path=OUT + '606_trumfy_lobby_done.png', full_page=True)
    assert 'Odehráno 2' in a.inner_text('.tf-bilance')
    b.close()

assert not errors, errors
print('trumfy UI OK')
