# Limity opakovaných akcí (53): Správa → Limity zápisů – hráč na denním limitu přihlášek, nejaktivnější za 24 h,
# „Povolit další“ (rate_reset), odznak ve Správě. Spouštět po čerstvém tests/ui-up.sh.
import re, subprocess, os
from playwright.sync_api import sync_playwright

BASE = 'http://localhost:8080/'
OUT = '/tmp/shots/'
os.makedirs(OUT, exist_ok=True)
errors = []
def sql(q):
    out = subprocess.check_output(['psql', '-h', '/tmp/pg', '-p', '5499', '-U', 'postgres', '-d', 'bbx', '-tAqc', q]).decode().strip()
    return out.splitlines()[-1].strip() if out else out

u1 = sql("select id from profiles where nick = 'Hrac1'")
# Hrac1 dnes poslal 10 přihlášek, k tomu pár zpráv v chatu
sql(f"insert into rate_log (user_id, action, at) select '{u1}', 'reg', now() - make_interval(mins => g) from generate_series(1, 10) g")
sql(f"insert into rate_log (user_id, action, at) select '{u1}', 'chat', now() - make_interval(mins => g) from generate_series(1, 4) g")

with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    c = b.new_context(viewport={'width': 412, 'height': 915}, device_scale_factor=2, service_workers='block')
    a = c.new_page()
    a.on('console', lambda m: m.type == 'error' and not re.search(r'realtime|websocket|WebSocket|404', m.text) and errors.append(m.text))
    a.on('pageerror', lambda e: errors.append('PAGEERROR ' + str(e)))
    a.goto(BASE + '#/login'); a.fill('input[name=email]', 'adam@test.cz'); a.fill('input[name=password]', 'x')
    a.click('#f-login button'); a.wait_for_selector('.t-card')
    a.goto(BASE + '#/me'); a.wait_for_selector('.admin-strip')
    assert 'hráč na limitu' in a.inner_text('.admin-strip'), a.inner_text('.admin-strip')
    a.goto(BASE + '#/me?s=limits'); a.wait_for_selector('#admin-lim [data-rreset]')
    t = a.inner_text('#admin-lim')
    assert 'Hrac1' in t and '10 přihlášek' in t and 'přihlášky 10×' in t and 'chat 4×' in t, t
    a.screenshot(path=OUT + '430_limits.png', full_page=True)
    a.click('#admin-lim [data-rreset]'); a.wait_for_selector('#admin-lim >> text=Nikdo – v pořádku.')
    assert sql(f"select count(*) from rate_resets where user_id = '{u1}' and action = 'reg'") == '1'
    b.close()

print('CONSOLE ERRORS:', len(errors))
for e in errors[:10]: print(' -', e[:300])
assert not errors
print('LIMITS UI OK')
