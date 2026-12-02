# Oblíbené díly (49): BBXST SETUP na tréninku – ★ u dílu → kolečko oblíbených, přidat / odebrat, výběr;
# ★ v kolečku bitů a ratchetů; BBXU ★ Choose wheel → Oblíbené díly.
# Spouštět po čerstvém tests/ui-up.sh.
import re, json, subprocess, os
from playwright.sync_api import sync_playwright

BASE = 'http://localhost:8080/'
OUT = '/tmp/shots/'
os.makedirs(OUT, exist_ok=True)
errors = []
def sql(q):
    out = subprocess.check_output(['psql', '-h', '/tmp/pg', '-p', '5499', '-U', 'postgres', '-d', 'bbx', '-tAqc', q]).decode().strip()
    return out.splitlines()[0].strip() if out else out
def as_user(u, q):
    out = subprocess.check_output(['psql', '-h', '/tmp/pg', '-p', '5499', '-U', 'postgres', '-d', 'bbx', '-tAqc',
        f"""select set_config('request.jwt.claims', '{{"sub":"{u}","role":"authenticated"}}', true); {q}"""]).decode().strip()
    return out.splitlines()[-1].strip() if out else out

def drag(page, sel, dx, dy=0):
    box = page.locator(sel + ' >> visible=true').first.bounding_box()
    x, y = box['x'] + box['width'] / 2, box['y'] + box['height'] / 2
    page.mouse.move(x, y); page.mouse.down()
    for i in range(1, 9): page.mouse.move(x + dx * i / 8, y + dy * i / 8)
    page.mouse.up()

def tapfav(page, name):                     # klepnutí na popisek výseče (u jediné výseče je střed bboxu střed kolečka)
    bx = page.locator(f'.fwK[data-fav="{name}"] text').bounding_box()
    page.mouse.click(bx['x'] + bx['width'] / 2, bx['y'] + bx['height'] / 2)

def ctx(b, email, w, h):
    c = b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=2, service_workers='block')
    pg = c.new_page()
    pg.on('console', lambda m: m.type == 'error' and not re.search(r'realtime|websocket|WebSocket|404', m.text) and errors.append(m.text))
    pg.on('pageerror', lambda e: errors.append('PAGEERROR ' + str(e)))
    pg.goto(BASE + '#/login'); pg.fill('input[name=email]', email); pg.fill('input[name=password]', 'x')
    pg.click('#f-login button'); pg.wait_for_selector('.t-card')
    return pg

# ── příprava: komunita, trénink, rozehraná výzva Hrac1 vs Hrac2 ──
u1 = sql("select id from profiles where nick = 'Hrac1'"); u2 = sql("select id from profiles where nick = 'Hrac2'")
cid = sql(f"insert into communities (name, status, created_by) values ('Díly klub', 'approved', '{u1}') returning id")
sql(f"insert into community_members (community_id, user_id, role, status) values ('{cid}', '{u1}', 'leader', 'active'), ('{cid}', '{u2}', 'member', 'active')")
tid = sql(f"""insert into tournaments (kind, event_type, community_id, name, swiss_rounds, top_cut, created_by, rated)
              values ('event', 'community', '{cid}', 'Trénink dílů', 1, 0, '{u1}', false) returning id""")
D = json.dumps([{"type": "bx", "blade": "Dran Sword", "ratchet": "3-60", "bit": "Flat"}])
for u in (u1, u2):
    as_user(u, f"insert into registrations (tournament_id, user_id, nick, deck) values ('{tid}', '{u}', (select nick from profiles where id = '{u}'), '{D}')")
reg2 = sql(f"select id from registrations where tournament_id = '{tid}' and user_id = '{u2}'")
mid = as_user(u1, f"select training_challenge('{tid}', '{reg2}')")
as_user(u2, f"select training_respond('{mid}', true)")
# dva oblíbené díly předem (bit Turbo = ratchet v bitu)
as_user(u1, "insert into fav_parts (category, name) values ('bit', 'Gear Flat'), ('bit', 'Turbo'), ('blade', 'Phoenix Wing')")

with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    a = ctx(b, 'hrac1@test.cz', 915, 412)
    a.goto(BASE + f'bbxst.html?training={mid}'); a.wait_for_selector('body.training.has-tmatch')
    drag(a, '#trainBtn', 140, -40); a.wait_for_selector('#trSetup:not(.hidden)')
    a.click('.trCol.left .trSlot'); a.wait_for_selector('#trChNew'); a.click('#trChNew')
    a.wait_for_selector('#nbBlade')
    assert a.locator('.nbF:not([hidden]) .nbFav').count() == 3, 'blade, ratchet, bit mají ★'

    # ── blade: ★ → kolečko se dvěma oblíbenými? (jen Phoenix Wing) → výběr ──
    a.click('.nbF[data-k="blade"] .nbFav'); a.wait_for_selector('#trWheel:not(.hidden) .fwDial')
    assert a.locator('.fwK').count() == 1 and 'BLADE' in a.inner_text('.fwTitle')
    assert a.inner_text('#fwCenter') == '✕', 'z pole = zavřít'
    a.click('#fwCenter'); a.wait_for_selector('#trWheel', state='hidden'); a.wait_for_timeout(450)
    a.click('.nbF[data-k="blade"] .nbFav'); a.wait_for_selector('#trWheel:not(.hidden) .fwDial')
    a.screenshot(path=OUT + '230_fav_blade_wheel.png')
    tapfav(a, 'Phoenix Wing'); a.wait_for_selector('#trWheel', state='hidden'); a.wait_for_timeout(450)
    assert a.input_value('#nbBlade') == 'Phoenix Wing'

    # ── ratchet: zatím žádný oblíbený → PŘIDAT DÍLY → seznam, přidat 3-60 a 9-60 ──
    a.click('.nbF[data-k="ratchet"] .nbFav'); a.wait_for_selector('.fwDial.empty')
    a.screenshot(path=OUT + '231_fav_ratchet_empty.png')
    a.click('#fwManage'); a.wait_for_selector('.fmBox .fmRow')
    a.fill('.fmQ', '60'); a.wait_for_timeout(100)
    assert all('60' in t for t in a.locator('.fmRow span').all_inner_texts())
    a.click('.fmRow[data-p="3-60"]'); a.wait_for_selector('.fmRow.on[data-p="3-60"]')
    a.click('.fmRow[data-p="9-60"]'); a.wait_for_selector('.fmRow.on[data-p="9-60"]')
    a.screenshot(path=OUT + '232_fav_manage.png')
    assert sql(f"select string_agg(name, ',' order by name) from fav_parts where user_id = '{u1}' and category = 'ratchet'") == '3-60,9-60'
    a.click('.fmRow[data-p="9-60"]'); a.wait_for_selector('.fmRow:not(.on)[data-p="9-60"]')     # odebrat
    assert sql(f"select count(*) from fav_parts where user_id = '{u1}' and category = 'ratchet'") == '1'
    a.click('#fmDone'); a.wait_for_selector('.fwDial:not(.empty) .fwK')
    tapfav(a, '3-60'); a.wait_for_selector('#trWheel', state='hidden'); a.wait_for_timeout(450)
    assert a.input_value('#nbRatchet') == '3-60'

    # ── bit: z kolečka bitů tlačítkem ★ OBLÍBENÉ; Turbo smaže ratchet ──
    a.click('#nbBit'); a.wait_for_selector('#trWheel:not(.hidden) .tbDial #tbBest')
    a.click('#twFav'); a.wait_for_selector('#trWheel:not(.hidden) .fwDial')
    assert a.locator('.fwK').count() == 2
    assert a.inner_text('#fwCenter') == '←', 'z kolečka bitů = zpět'
    a.click('#fwCenter'); a.wait_for_selector('#trWheel:not(.hidden) .tbDial #tbBest')     # zpět na kolečko bitů
    a.click('#twFav'); a.wait_for_selector('#trWheel:not(.hidden) .fwDial')
    a.screenshot(path=OUT + '233_fav_bit_wheel.png')
    tapfav(a, 'Turbo'); a.wait_for_selector('#trWheel', state='hidden'); a.wait_for_timeout(450)
    assert a.input_value('#nbBit') == 'Turbo' and a.input_value('#nbRatchet') == ''
    # ratchet z oblíbených → Turbo z bitu pryč
    a.click('.nbF[data-k="ratchet"] .nbFav'); a.wait_for_selector('.fwK[data-fav="3-60"]')
    tapfav(a, '3-60'); a.wait_for_selector('#trWheel', state='hidden'); a.wait_for_timeout(450)
    assert a.input_value('#nbRatchet') == '3-60' and a.input_value('#nbBit') == ''
    # kolečko ratchetů má ★ OBLÍBENÉ, z oblíbených zpět na VŠECHNY DÍLY
    a.click('#nbRatchet'); a.wait_for_selector('#trWheel:not(.hidden) #twFav')
    a.click('#twFav'); a.wait_for_selector('.fwDial'); a.click('#fwAll'); a.wait_for_selector('#trWheel:not(.hidden) .twDial')
    a.click('#twBack'); a.wait_for_selector('#trWheel', state='hidden')
    # aktuální díl jde přidat jedním klepnutím: bit Gear Flat → ☆ přidat je už jen u neoblíbeného, zkusíme Flat
    a.click('#nbBit'); a.wait_for_selector('.tbQ'); a.fill('.tbQ', 'F'); a.keyboard.press('Enter'); a.wait_for_selector('#trWheel', state='hidden'); a.wait_for_timeout(450)
    assert a.input_value('#nbBit') == 'Flat'
    a.click('.nbF[data-k="bit"] .nbFav'); a.wait_for_selector('#fwAddCur')
    a.click('#fwAddCur'); a.wait_for_selector('.fwK.on[data-fav="Flat"]')
    assert a.locator('#fwAddCur').count() == 0
    a.keyboard.press('Escape'); a.wait_for_selector('#trWheel', state='hidden')
    a.click('#nbOk'); a.wait_for_selector('.trCol.left .trSlot >> text=Phoenix Wing 3-60F')

    # ── na výšku ──
    a.set_viewport_size({'width': 412, 'height': 915}); a.wait_for_timeout(300)
    a.click('.trCol.left .trSlot'); a.wait_for_selector('#trChNew'); a.click('#trChNew'); a.wait_for_selector('#nbBit')
    a.click('.nbF[data-k="bit"] .nbFav'); a.wait_for_selector('.fwDial')
    box = a.locator('.fwDial').bounding_box()
    assert box['width'] > 300 and box['x'] >= 0 and box['x'] + box['width'] <= 412, box
    a.screenshot(path=OUT + '234_fav_bit_wheel_port.png')
    a.click('#fwManage'); a.wait_for_selector('.fmRow')
    a.screenshot(path=OUT + '235_fav_manage_port.png')
    a.click('#fmDone'); a.click('#fwBack')

    # ── BBXU: ★ Choose wheel → Oblíbené díly → záložka Díly, úprava skupiny ──
    w = ctx(b, 'hrac1@test.cz', 412, 915)
    w.goto(BASE + '#/me'); w.wait_for_selector('.prof-fav'); w.click('.prof-fav')
    w.wait_for_selector('.cw-overlay:not(.closing) .cw-sec[aria-label^="Oblíbené díly"]')
    w.screenshot(path=OUT + '236_choose_wheel_parts.png')
    w.goto(BASE + '#/oblibene?tab=dily'); w.wait_for_selector('.fav-parts')
    assert 'Phoenix Wing' in w.inner_text('.fav-list') and '3-60' in w.inner_text('.fav-list')
    w.screenshot(path=OUT + '237_fav_parts_tab.png', full_page=True)
    w.click('[data-pgroup="bit"]'); w.wait_for_selector('.fp-it.on')
    w.fill('#fp-q', 'gear flat'); w.wait_for_timeout(100)
    w.click('.fp-it.on >> text=Gear Flat'); w.wait_for_selector('.fp-it:not(.on) >> text=Gear Flat')
    w.screenshot(path=OUT + '238_fav_parts_modal.png')
    w.click('.modal [data-close]'); w.wait_for_timeout(500)
    assert 'Gear Flat' not in w.inner_text('.fav-list')
    assert sql(f"select count(*) from fav_parts where user_id = '{u1}' and name = 'Gear Flat'") == '0'
    b.close()

assert not errors, errors
print('OK fav_parts_ui')
