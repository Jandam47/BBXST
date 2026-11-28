# Ripper v Chrome: založení (kolečko Založ akci), přihláška s 1 beyem, start, judge v BBXST s Battle Passem
# (mock Web Bluetooth): CLEAN / WARNING ×3 / RELAUNCH / ODESLAT / další hráč, Můj Status, arény, TV, vyhlášení,
# Stats (Iron arms, Gentle, Tornado summoner). Spouštět po čerstvém tests/ui-up.sh.
import re, subprocess, json, os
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

def pick(page, bey, key, text):
    sel = f'[data-bey="{bey}"] [data-combo="{key}"]'
    if key == 'ratchet':
        t, h = text.split('-')
        page.click(sel + ' input'); page.wait_for_selector('.rw-dial')
        page.click(f'.rw-k[data-t="{t}"]'); page.click(f'.rw-k[data-h="{h}"]'); page.wait_for_selector('.rw-dial', state='detached')
        return
    if key == 'bit':
        page.click(sel + ' input'); page.wait_for_selector('.bw-dial')
        page.fill('.bw-q', text); page.keyboard.press('Enter'); page.wait_for_selector('.bw-dial', state='detached')
        return
    page.click(sel + ' input'); page.fill(sel + ' input', text)
    page.wait_for_selector(sel + ' .combo-list:not([hidden]) li')
    page.keyboard.press('Enter')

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

BEY = json.dumps([{ 'type': 'bx', 'blade': 'Hells Scythe', 'ratchet': '4-60', 'bit': 'Taper' }])

with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])

    # ── organizátor založí Ripper z kolečka ──
    c, org = ctx(b, 'org@test.cz')
    org.click('[data-act=create]'); org.wait_for_selector('.cw-wheel')
    org.click('.cw-sec[aria-label="Ripper"]'); org.wait_for_selector('#f-t')
    assert org.inner_text('h1') == 'Nový Ripper'
    org.fill('input[name=name]', 'Ripper Pardubice')
    org.fill('input[name=starts_at]', '2026-12-05T17:00')
    org.fill('input[name=location]', 'Klub Deskovka')
    assert org.locator('#f-ripper').is_visible()
    org.fill('input[name=ripper_launches]', '2')
    assert org.is_checked('input[name=ripper_launcher][value=both]')
    org.fill('input[name=rp_arenas]', '2')
    org.check('input[name=rp_bey][value=org]'); org.wait_for_selector('#rp-deck [data-deck]')
    shot(org, 'rp_01_new')
    org.check('input[name=rp_bey][value=own]')
    org.click('#f-t button.primary'); org.wait_for_selector('.t-head')
    t_id = org.evaluate("location.hash.split('/')[2]")
    assert sql(f"select event_type || ripper_launches || arena_count || ripper_scoring || coalesce(ripper_bey, '-') from tournaments where id = '{t_id}'") == 'ripper22best-'
    assert 'Ripper · 2 odpaly' in org.inner_text('.t-head')

    # ── hráč se přihlásí s jedním beyem ──
    c2, pl = ctx(b, 'hrac1@test.cz')
    go(pl, f'#/t/{t_id}'); pl.wait_for_selector('#f-reg [data-deck]')
    assert pl.locator('[data-bey]').count() == 1
    pick(pl, 0, 'blade', 'dran sw'); pick(pl, 0, 'ratchet', '3-60'); pick(pl, 0, 'bit', 'flat')
    shot(pl, 'rp_02_reg')
    pl.click('#f-reg button.primary'); pl.wait_for_selector('.rp-pass')
    assert 'Dran Sword 3-60F' in pl.inner_text('.rp-pass')
    # další dva hráči (SQL), jeden host bez účtu
    for nick in ('Hrac2', 'Hrac3'):
        sql(f"insert into registrations (tournament_id, user_id, nick, deck) select '{t_id}', id, nick, '{BEY}' from profiles where nick = '{nick}'")

    # ── start ──
    go(org, f'#/t/{t_id}/manage'); org.wait_for_selector('[data-act=start]')
    org.click('[data-act=start]'); org.click('.modal [data-yes]')
    org.wait_for_selector('.pill.live')
    assert 'Probíhá Ripper' in org.inner_text('.t-head')
    assert sql(f"select count(*) from registrations where tournament_id = '{t_id}' and seed is not null") == '3'
    order = sql(f"select string_agg(nick, ',' order by seed) from registrations where tournament_id = '{t_id}'").split(',')

    # ── judge v BBXST s Battle Passem ──
    cj = b.new_context(viewport={'width': 844, 'height': 390}, device_scale_factor=2, service_workers='block')
    jp = cj.new_page()
    jp.on('pageerror', lambda e: errors.append('BBXST PAGEERROR ' + str(e)))
    jp.add_init_script(MOCK)
    jp.goto(BASE + '#/login'); jp.fill('input[name=email]', 'judge@test.cz'); jp.fill('input[name=password]', 'x')
    jp.click('#f-login button'); jp.wait_for_selector('.t-card')
    jp.goto(BASE + f'bbxst.html?ripper={t_id}'); jp.wait_for_selector('.rpTile')
    assert jp.locator('.rpTile').count() == 2
    shot(jp, 'rp_03_bbxst_arenas', False)
    jp.click('.rpTile[data-a="1"]'); jp.wait_for_selector('#rpScreen:not(.hidden) .rpNick')
    assert jp.inner_text('.rpNick') == order[0]
    assert 'PŘIPOJ BATTLE PASS' in jp.inner_text('#rpScreen')
    assert sql(f"select count(*) from push_outbox where tag like 'rp-%'") in ('0', '1')   # push jen s odběrem
    jp.click('#rpBpBtn'); jp.wait_for_selector('#rpBpBtn.on')
    assert jp.is_disabled('#rpClean')
    jp.wait_for_timeout(2400); shot(jp, 'rp_04_bbxst_wait', False)
    # odpal 1: podezřelé měření → RELAUNCH, pak clean
    jp.evaluate('window.__launch(25000)'); jp.wait_for_selector('.rpRpm.sus')
    assert 'Podezřelé' in jp.inner_text('#rpScreen')
    jp.click('#rpRelaunch'); jp.wait_for_selector('.rpRpm.wait')
    jp.evaluate('window.__launch(14500)'); jp.wait_for_selector('.rpLseg')
    assert jp.is_disabled('#rpClean') and 'Vyber, na čem' in jp.inner_text('#rpScreen')
    jp.click('.rpLopt[data-l=string]'); jp.wait_for_selector('#rpClean:not([disabled])')
    assert '14 500' in jp.inner_text('.rpRpm')
    jp.wait_for_timeout(2400); shot(jp, 'rp_05_bbxst_launch', False)
    jp.click('#rpClean'); jp.wait_for_function("document.querySelector('.rpAtt').textContent.includes('POKUS 2')")
    # odpal 2: 3× warning = pokus propadá
    for i in range(3):
        jp.click('#rpWarn'); jp.wait_for_timeout(400)
        if i < 2: assert jp.locator('.rpWarn b').count() == i + 1
    jp.wait_for_selector('#rpSend')
    assert jp.locator('.rpChip.lost').count() == 1 and 'S' in jp.inner_text('.rpChip >> nth=0')
    jp.wait_for_timeout(2400); shot(jp, 'rp_06_bbxst_done', False)
    # zpět vrátí ztracený pokus (2 warningy), pak clean
    jp.click('#rpUndo'); jp.click('#jYes'); jp.wait_for_selector('#rpWarn')
    assert jp.locator('.rpWarn b').count() == 2
    jp.evaluate('window.__launch(7100)'); jp.wait_for_selector('#rpClean:not([disabled])'); jp.click('#rpClean')
    jp.wait_for_selector('#rpSend'); jp.click('#rpSend')
    jp.wait_for_selector('#rpNext')
    assert order[1] in jp.inner_text('#jBox')
    shot(jp, 'rp_07_bbxst_next', False)
    jp.click('#rpNext'); jp.wait_for_function(f"document.querySelector('.rpNick')?.textContent === {json.dumps(order[1])}")
    assert jp.locator('.rpLopt.on').count() == 0          # nový hráč = odpalovač vybrat znovu
    jp.click('.rpLopt[data-l=winder]')

    # ── hráč: Můj Status během akce, arény ──
    go(pl, f'#/t/{t_id}/me'); pl.wait_for_selector('.rp-pass')
    me_txt = pl.inner_text('.rp-pass')
    if order[0] == 'Hrac1': assert 'Máš odpáleno' in me_txt and '14 500' in me_txt
    elif order[1] == 'Hrac1': assert 'Jsi na řadě' in me_txt and 'aréně' in me_txt
    else: assert 'pořadí ve frontě' in me_txt.lower()
    shot(pl, 'rp_08_me')
    go(pl, f'#/t/{t_id}/arenas'); pl.wait_for_selector('.rp-arena')
    assert order[1] in pl.inner_text('.rp-arenas') and order[2] in pl.inner_text('.rp-queue')
    shot(pl, 'rp_09_arenas')
    # TV na šířku
    ct, tv = ctx(b, None, 1280, 720)
    go(tv, f'#/t/{t_id}/tv'); tv.wait_for_selector('.rp-tv-arena')
    assert order[1] in tv.inner_text('.rp-tv-arenas')
    shot(tv, 'rp_10_tv', False)

    # druhý a třetí hráč
    for rpms in ([9000, 9100], [5000, 4800]):
        for v in rpms:
            jp.evaluate(f'window.__launch({v})'); jp.wait_for_selector('#rpClean:not([disabled])'); jp.click('#rpClean')
            jp.wait_for_timeout(300)
        jp.wait_for_selector('#rpSend'); jp.click('#rpSend')
        if rpms[0] == 9000:
            jp.wait_for_selector('#rpNext'); jp.click('#rpNext'); jp.wait_for_function(f"document.querySelector('.rpNick')?.textContent === {json.dumps(order[2])}")
            jp.click('.rpLopt[data-l=string]')
        else:
            jp.wait_for_selector('#rpStop'); assert 'Fronta je prázdná' in jp.inner_text('#jBox'); jp.click('#rpStop')
    jp.wait_for_selector('#rpScreen.hidden', state='attached')

    # ── vyhlášení ──
    go(org, f'#/t/{t_id}/manage'); org.wait_for_selector('[data-act=finish]')
    org.click('[data-act=finish]'); org.click('.modal [data-yes]')
    org.wait_for_selector('.notice >> text=Ripper je ukončený')
    go(org, f'#/t/{t_id}/results'); org.wait_for_selector('.rp-winner')
    assert order[0] in org.inner_text('.rp-winner') and '14 500' in org.inner_text('.rp-winner')
    shot(org, 'rp_11_results')
    go(tv, f'#/t/{t_id}/tv'); tv.wait_for_selector('.rp-tv-win')
    shot(tv, 'rp_12_tv_win', False)

    # ── stats ──
    go(pl, '#/stats?y=all'); pl.wait_for_selector('[data-stat=iron_arms] .st-row')
    st = pl.inner_text('[data-stat=iron_arms]')
    assert '14 500 RPM' in st, st
    assert 'Gentle' in pl.inner_text('[data-stat=gentle]')
    assert 'Tornado summoner' in pl.inner_text('[data-stat=tornado]')   # 14 500 ≥ 14 000 → odhalený
    pl.locator('[data-stat=iron_arms]').scroll_into_view_if_needed()
    shot(pl, 'rp_13_stats')

    print('errors:', errors)
    assert not [e for e in errors if 'PAGEERROR' in e], errors
    b.close()
print('RIPPER UI OK')
