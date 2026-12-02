# Battle Pass RECORD MODE na tréninku (51): odpal se zapíše k souboji (vlastní zápis i souboj zapsaný druhým telefonem),
# historie v BBXU – síla u souboje a přehled nejsilnější / nejslabší / průměr.
# Spouštět po čerstvém tests/ui-up.sh.
import re, json, subprocess, os
from playwright.sync_api import sync_playwright

BASE = 'http://localhost:8080/'
OUT = '/tmp/shots/'
os.makedirs(OUT, exist_ok=True)
errors = []
def sql(q):
    out = subprocess.check_output(['psql', '-h', '/tmp/pg', '-p', '5499', '-U', 'postgres', '-d', 'bbx', '-tAqc', q]).decode().strip()
    return out.splitlines()[-1].strip() if out else out
def as_user(u, q):
    return sql(f"""select set_config('request.jwt.claims', '{{"sub":"{u}","role":"authenticated"}}', true); {q}""")

def drag(page, sel, dx, dy=0):
    box = page.locator(sel + ' >> visible=true').first.bounding_box()
    x, y = box['x'] + box['width'] / 2, box['y'] + box['height'] / 2
    page.mouse.move(x, y); page.mouse.down()
    for i in range(1, 9): page.mouse.move(x + dx * i / 8, y + dy * i / 8)
    page.mouse.up()

def score(page, side, pts):
    drag(page, f'.dragBtn[data-points="{pts}"]', -220 if side == 1 else 220)
    page.wait_for_timeout(200)
    if page.locator('#pickOverlay:not(.hidden)').count():
        scorer, other = ('#pickLeft', '#pickRight') if side == 1 else ('#pickRight', '#pickLeft')
        if page.locator(f'{scorer} .beyPick.win').count() == 0: page.locator(f'{scorer} .beyPick:not([disabled])').nth(0).click()
        if page.locator(f'{other} .beyPick.lose').count() == 0: page.locator(f'{other} .beyPick:not([disabled])').nth(0).click()
        page.wait_for_selector('#pickOverlay.hidden', state='attached')
    page.wait_for_timeout(700)

MOCK = r"""
(() => {
  let vals = [6198, 5891], total = 240
  const data = new EventTarget()
  const emit = (arr) => { data.value = new DataView(new Uint8Array(arr).buffer); data.dispatchEvent(new Event('characteristicvaluechanged')) }
  const header = () => emit([0xa0,0x3a,0,4,129,0,0,0xe9,0x6c,total & 255,total >> 8,0x64,0x4c,4,0x51,0xc4,0xda])
  const pages = () => { const d = new Array(128).fill(0); vals.slice(-50).forEach((x,i)=>{ d[2*i]=x&255; d[2*i+1]=x>>8 })
    d[127] = d.slice(0,127).reduce((a,b)=>a+b,0) & 255; for (let i = 0; i < 8; i++) emit([0xb0+i, ...d.slice(16*i,16*i+16)]) }
  data.startNotifications = async () => data
  const cmd = { writeValueWithoutResponse: async (v) => { if (v[0] === 0x51) header(); if (v[0] === 0x74) pages() } }
  const svc = { getCharacteristic: async (u) => u.startsWith('55c4f002') ? data : cmd }
  const dev = new EventTarget(); dev.name = 'BEYBLADE_TOOL01'
  dev.gatt = { connect: async () => ({ getPrimaryService: async () => svc }), disconnect: () => dev.dispatchEvent(new Event('gattserverdisconnected')) }
  window.__launch = (rpm) => { total++; vals.push(rpm); header(); pages() }
  Object.defineProperty(navigator, 'bluetooth', { value: { requestDevice: async () => dev } })
})()
"""

U = {n: sql(f"select id from profiles where nick = '{n}'") for n in ('Hrac1', 'Hrac2')}
cid = sql(f"insert into communities (name, status, created_by) values ('Record', 'approved', '{U['Hrac1']}') returning id")
sql(f"insert into community_members (community_id, user_id, role, status) values ('{cid}', '{U['Hrac1']}', 'leader', 'active'), ('{cid}', '{U['Hrac2']}', 'member', 'active')")
tid = sql(f"""insert into tournaments (kind, event_type, community_id, name, swiss_rounds, top_cut, created_by, rated)
              values ('event', 'community', '{cid}', 'Record trénink', 1, 0, '{U['Hrac1']}', false) returning id""")
D1 = json.dumps([{"type": "bx", "blade": "Dran Sword", "ratchet": "3-60", "bit": "Flat"}])
D2 = json.dumps([{"type": "bx", "blade": "Hells Scythe", "ratchet": "4-60", "bit": "Taper"}])
R = {}
for n, dk in (('Hrac1', D1), ('Hrac2', D2)):
    R[n] = as_user(U[n], f"insert into registrations (tournament_id, user_id, nick, deck) values ('{tid}', '{U[n]}', '{n}', '{dk}') returning id")
mid = as_user(U['Hrac1'], f"select training_challenge('{tid}', '{R['Hrac2']}')")
as_user(U['Hrac2'], f"select training_respond('{mid}', true)")
rpm = lambda seq: sql(f"select coalesce(p1_rpm::text, '-') || '/' || coalesce(p2_rpm::text, '-') from training_battles where match_id = '{mid}' and seq = {seq}")

with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    c = b.new_context(viewport={'width': 915, 'height': 412}, device_scale_factor=2, service_workers='block')
    a = c.new_page(); a.add_init_script(MOCK)
    a.on('console', lambda m: m.type == 'error' and not re.search(r'realtime|websocket|WebSocket|404', m.text) and errors.append(m.text))
    a.on('pageerror', lambda e: errors.append('PAGEERROR ' + str(e)))
    a.goto(BASE + '#/login'); a.fill('input[name=email]', 'hrac1@test.cz'); a.fill('input[name=password]', 'x')
    a.click('#f-login button'); a.wait_for_selector('.t-card')
    a.goto(BASE + f'bbxst.html?training={mid}'); a.wait_for_selector('body.training.has-tmatch')
    a.wait_for_timeout(1600)

    # připojit Battle Pass, zapnout RECORD MODE
    drag(a, '#bpBtn', -140, 0); a.wait_for_selector('#bpGo'); a.click('#bpGo'); a.wait_for_selector('body.bp-on')
    a.wait_for_timeout(1600)
    drag(a, '#bpBtn', -140, 0); a.wait_for_selector('#bpRec')
    assert 'VYPNUTO' in a.inner_text('#bpRec')
    a.click('#bpRec'); a.wait_for_selector('#bpRec.on')
    a.screenshot(path=OUT + '420_bp_record_menu.png')
    a.click('#jBox .qr-btn.confirm'); a.wait_for_timeout(200)
    assert 'REC' in a.inner_text('#bpShot'), a.inner_text('#bpShot')

    # 1) odpal → sám zapíšu souboj (Hrac1 vyhrál +1) → p1_rpm
    a.evaluate('window.__launch(9100)'); a.wait_for_timeout(300)
    a.evaluate('window.__launch(11800)'); a.wait_for_timeout(300)        # relaunch – platí poslední
    score(a, 1, 1)
    a.wait_for_function("document.getElementById('bpShot').innerText.includes('ZAPSÁNO')", timeout=5000)
    assert rpm(1) == '11800/-', rpm(1)
    a.screenshot(path=OUT + '421_bp_record_saved.png')

    # 2) odpal → souboj zapíše druhý telefon (Hrac2) → po načtení stavu se odpal přiřadí
    a.evaluate('window.__launch(7600)'); a.wait_for_timeout(300)
    as_user(U['Hrac2'], f"select training_battle('{mid}', gen_random_uuid(), 2, 2, 'burst', 0, 0)")
    as_user(U['Hrac2'], f"select training_launch('{mid}', 2, 10400)")      # soupeř má taky RECORD MODE
    a.wait_for_function("document.getElementById('bpShot').innerText.includes('ZAPSÁNO')", timeout=10000)
    a.wait_for_timeout(500)
    assert rpm(2) == '7600/10400', rpm(2)

    # 3) bez RECORD MODE se nic nezapíše
    drag(a, '#bpBtn', -140, 0); a.wait_for_selector('#bpRec.on'); a.click('#bpRec'); a.wait_for_selector('#bpRec:not(.on)')
    a.click('#jBox .qr-btn.confirm')
    a.evaluate('window.__launch(5000)'); a.wait_for_timeout(300)
    score(a, 1, 1); a.wait_for_timeout(800)
    assert rpm(3) == '-/-', rpm(3)
    assert 'REC' not in a.inner_text('#bpShot')

    # BBXU historie: moje souboje + celý trénink
    for scope, label in (('me', 'Moje souboje'), ('all', 'Celý trénink')):
        a.goto(BASE + f'index.html#/t/{tid}'); a.wait_for_selector('.tabs, .seg, [data-tab]')
        a.click('text=Historie'); a.wait_for_selector('#hl .stats')
        if scope == 'all': a.click('[data-hs=all]'); a.wait_for_selector('#hl .stats')
        a.wait_for_selector('.tr-launch')
        t = a.inner_text('.tr-launch').replace('\xa0', ' ').replace('\u202f', ' ')
        if scope == 'me':
            assert '11 800' in t and '7 600' in t and '9 700' in t, t
        else:
            assert '11 800' in t and '7 600' in t and '9 933' in t and 'Hrac1' in t, t
        a.click('.tr-hist summary')
        assert '⚡' in a.inner_text('.tr-hist .tr-battles')
        a.screenshot(path=OUT + f'422_history_launch_{scope}.png', full_page=True)
    b.close()

print('CONSOLE ERRORS:', len(errors))
for e in errors[:10]: print(' -', e[:300])
assert not errors
print('BP RECORD OK')
