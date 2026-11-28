# Uzávěrka registrace v Chrome (48): organizátor spustí odpočet v Řízení, pruh v záhlaví, TV s odpočtem a QR,
# zamčení → hráč vidí „Registrace je uzavřená“, TV „UZAVŘENÁ“, odemčení. Spouštět po čerstvém tests/ui-up.sh.
import re, subprocess, os
from playwright.sync_api import sync_playwright

BASE = 'http://localhost:8080/'
OUT = '/tmp/shots/'
os.makedirs(OUT, exist_ok=True)
errors = []
def sql(q):
    return subprocess.check_output(['psql', '-h', '/tmp/pg', '-p', '5499', '-U', 'postgres', '-d', 'bbx', '-tAc', q]).decode().strip()

def ctx(b, email=None, w=390, h=844):
    c = b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=2, service_workers='block')
    page = c.new_page()
    page.on('console', lambda m: m.type == 'error' and not re.search(r'realtime|websocket|WebSocket|404', m.text) and errors.append(m.text))
    page.on('pageerror', lambda e: errors.append('PAGEERROR ' + str(e)))
    if email:
        page.goto(BASE + '#/login'); page.fill('input[name=email]', email); page.fill('input[name=password]', 'x')
        page.click('#f-login button'); page.wait_for_selector('.t-card')
    return c, page

def shot(page, name, full=True):
    page.wait_for_timeout(500)
    page.screenshot(path=OUT + name + '.png', full_page=full)

def go(page, hash):
    page.goto(BASE + hash); page.reload()

org_id = sql("select id from auth.users where email = 'org@test.cz'")
tid = sql(f"insert into tournaments (name, swiss_rounds, top_cut, arena_count, created_by, region) values ('Uzávěrka test', 3, 0, 2, '{org_id}', 'Pardubický') returning id").splitlines()[0]
for i in range(5):
    sql(f"insert into registrations (tournament_id, nick, deck, status) values ('{tid}', 'Hráč {i}', '[{{\"type\":\"bx\",\"blade\":\"Dran Sword\",\"ratchet\":\"3-60\",\"bit\":\"Flat\"}},{{\"type\":\"bx\",\"blade\":\"Hells Scythe\",\"ratchet\":\"4-60\",\"bit\":\"Taper\"}},{{\"type\":\"bx\",\"blade\":\"Wizard Rod\",\"ratchet\":\"5-70\",\"bit\":\"Ball\"}}]', 'active')")

with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])

    c, org = ctx(b, 'org@test.cz')
    go(org, f'#/t/{tid}/manage'); org.wait_for_selector('.rc-card')
    assert 'Spustit odpočet' in org.inner_text('.rc-card')
    org.click('[data-rc-pre="5"]'); assert org.input_value('#rc-min') == '5'
    org.click('[data-rc=start]'); org.wait_for_selector('.rc-card.on')
    org.wait_for_selector('.reg-banner .pb-time')
    t = org.inner_text('.reg-banner .pb-time')
    assert re.match(r'^[45]:\d\d$', t), t
    shot(org, 'rc_01_manage')
    org.click('[data-rc-add="15"]'); org.wait_for_function("() => /^(19|20):/.test(document.querySelector('.reg-banner .pb-time').textContent)")
    step = 'odpočet běží, +15 min'

    # TV během registrace: odpočet, QR, jména
    tvc = b.new_context(viewport={'width': 1600, 'height': 900}, service_workers='block')
    tv = tvc.new_page(); tv.on('pageerror', lambda e: errors.append('TV ' + str(e)))
    tv.goto(BASE + f'#/t/{tid}/tv'); tv.wait_for_selector('.reg-tv.ticking')
    assert re.match(r'^(19|20):\d\d$', tv.inner_text('.reg-tv-time'))
    assert tv.locator('.reg-tv-qrbox svg').count() == 1
    assert tv.locator('.reg-tv-names span').count() == 5
    shot(tv, 'rc_02_tv', False)

    # hráč vidí pruh a může se přihlásit
    c2, pl = ctx(b, 'hrac1@test.cz')
    go(pl, f'#/t/{tid}'); pl.wait_for_selector('.reg-banner')
    pl.wait_for_selector('#f-reg')
    shot(pl, 'rc_03_player_ticking')

    # odpočet doběhne (posuneme čas uzávěrky) → zamčeno
    sql(f"update tournaments set reg_close_at = now() + interval '3 seconds' where id = '{tid}'")
    go(pl, f'#/t/{tid}'); pl.wait_for_selector('#f-reg')
    pl.wait_for_selector('.reg-banner.locked', timeout=8000)
    pl.wait_for_selector('text=Přihlásit se už nejde'); assert 'uzavřená' in pl.inner_text('.pill')
    assert pl.locator('#f-reg').count() == 0
    shot(pl, 'rc_04_player_locked')
    tv.wait_for_selector('.reg-tv.locked', timeout=8000)
    assert 'UZAVŘENÁ' in tv.inner_text('.reg-tv-time')
    shot(tv, 'rc_05_tv_locked', False)

    # organizátor odemkne
    go(org, f'#/t/{tid}/manage'); org.wait_for_selector('.rc-card.locked')
    shot(org, 'rc_06_manage_locked')
    org.click('[data-rc=open]'); org.wait_for_selector('.rc-card:not(.locked):not(.on)')
    assert org.locator('.reg-banner').count() == 0
    assert sql(f"select reg_close_at is null from tournaments where id = '{tid}'") == 't'
    go(pl, f'#/t/{tid}'); pl.wait_for_selector('#f-reg')

    # zamknout hned
    org.click('[data-rc=now]'); org.click('[data-yes]')
    org.wait_for_selector('.rc-card.locked')
    b.close()

print('errors:', errors)
assert not errors
print('REG CLOSE UI OK')
