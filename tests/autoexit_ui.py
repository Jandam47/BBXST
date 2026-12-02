# Trénink – auto exit (50): přijetí další výzvy ukončí rozehraný souboj, soupeř v BBXST uvidí „X OPUSTIL ZÁPAS“;
# okna výzvy (BBXST i BBXU) předem řeknou, který souboj se ukončí.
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

def phone(b, email):
    c = b.new_context(viewport={'width': 915, 'height': 412}, device_scale_factor=2, service_workers='block')
    pg = c.new_page()
    pg.on('console', lambda m: m.type == 'error' and not re.search(r'realtime|websocket|WebSocket|404', m.text) and errors.append(m.text))
    pg.on('pageerror', lambda e: errors.append('PAGEERROR ' + str(e)))
    pg.goto(BASE + '#/login'); pg.fill('input[name=email]', email); pg.fill('input[name=password]', 'x')
    pg.click('#f-login button'); pg.wait_for_selector('.t-card')
    return pg

U = {n: sql(f"select id from profiles where nick = '{n}'") for n in ('Hrac1', 'Hrac2', 'Hrac3')}
cid = sql(f"insert into communities (name, status, created_by) values ('Auto exit', 'approved', '{U['Hrac1']}') returning id")
sql("insert into community_members (community_id, user_id, role, status) values " +
    ", ".join(f"('{cid}', '{u}', '{'leader' if n == 'Hrac1' else 'member'}', 'active')" for n, u in U.items()))
tid = sql(f"""insert into tournaments (kind, event_type, community_id, name, swiss_rounds, top_cut, created_by, rated)
              values ('event', 'community', '{cid}', 'Auto exit trénink', 1, 0, '{U['Hrac1']}', false) returning id""")
D = json.dumps([{"type": "bx", "blade": "Dran Sword", "ratchet": "3-60", "bit": "Flat"}])
R = {n: as_user(u, f"insert into registrations (tournament_id, user_id, nick, deck) values ('{tid}', '{u}', '{n}', '{D}') returning id") for n, u in U.items()}
st = lambda m: sql(f"select status || ':' || coalesce(left_by::text, '') from training_matches where id = '{m}'")

# Hrac1 × Hrac2 hrají, jeden souboj zapsaný
m12 = as_user(U['Hrac1'], f"select training_challenge('{tid}', '{R['Hrac2']}')")
as_user(U['Hrac2'], f"select training_respond('{m12}', true)")
as_user(U['Hrac1'], f"select training_battle('{m12}', gen_random_uuid(), 1, 1, 'spin', 0, 0)")

with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    a = phone(b, 'hrac1@test.cz'); c = phone(b, 'hrac2@test.cz')
    for pg in (a, c):
        pg.goto(BASE + f'bbxst.html?training={m12}'); pg.wait_for_selector('body.training.has-tmatch')

    # Hrac3 vyzve Hrac1 → v BBXST okno s upozorněním, že se ukončí souboj s Hrac2
    m31 = as_user(U['Hrac3'], f"select training_challenge('{tid}', '{R['Hrac1']}')")
    a.wait_for_selector('#jChYes', timeout=15000)
    assert 'Souboj s Hrac2 se tím ukončí' in a.inner_text('#jOverlay'), a.inner_text('#jOverlay')
    a.screenshot(path=OUT + '410_autoexit_popup.png')
    a.click('#jChYes')
    a.wait_for_function("document.getElementById('player2Info')?.innerText.includes('Hrac3') || document.getElementById('player1Info')?.innerText.includes('Hrac3')", timeout=10000)
    assert st(m31) == 'active:'
    assert st(m12) == f"done:{R['Hrac1']}", st(m12)

    # Hrac2 (stále v BBXST na starém souboji) → hláška a konec souboje
    c.wait_for_function("document.getElementById('overlayText').innerText.includes('OPUSTIL')", timeout=10000)
    assert 'HRAC1 OPUSTIL ZÁPAS' in c.inner_text('#overlayText').upper()
    c.screenshot(path=OUT + '411_autoexit_left.png')
    c.wait_for_function("!document.body.classList.contains('has-tmatch')", timeout=5000)

    # BBXU: Hrac2 vyzve Hrac1 → okno ukáže, že Hrac1 teď hraje s Hrac3
    m21 = as_user(U['Hrac2'], f"select training_challenge('{tid}', '{R['Hrac1']}')")
    a.goto(BASE + 'index.html#/'); a.reload(); a.wait_for_selector('.modal .ch-pop')
    assert 'Hraješ s Hrac3' in a.inner_text('.ch-pop'), a.inner_text('.ch-pop')
    a.screenshot(path=OUT + '412_autoexit_bbxu_popup.png')
    a.click('.ch-pop [data-ch=yes]'); a.wait_for_url(re.compile(r'bbxst\.html')); a.wait_for_selector('body.training.has-tmatch')
    assert st(m21) == 'active:' and st(m31) == f"canceled:{R['Hrac1']}", (st(m21), st(m31))
    b.close()

print('CONSOLE ERRORS:', len(errors))
for e in errors[:10]: print(' -', e[:300])
assert not errors
print('AUTOEXIT OK')
