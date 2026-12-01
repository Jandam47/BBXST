# Počet lidí online v záhlaví (js/online.js). Realtime lokálně není → kanál „bbxu-online“ se podvrhne:
# sdílený stav přes BroadcastChannel mezi kartami jednoho kontextu, ať jde vidět víc lidí / zařízení.
# Spouštět po tests/ui-up.sh.
import re
from playwright.sync_api import sync_playwright

BASE = 'http://localhost:8080/'
FAKE = r"""
(() => {
  let real
  const bc = new BroadcastChannel('fake-presence'), state = {}, subs = []
  const me = Math.random().toString(36).slice(2)
  const emit = () => subs.forEach(f => f())
  bc.onmessage = (e) => { const { op, key, ref } = e.data; if (op === 'track') (state[key] ||= {})[ref] = 1; else if (op === 'untrack' && state[key]) { delete state[key][ref]; if (!Object.keys(state[key]).length) delete state[key] } else if (op === 'hello') { for (const k in state) for (const r in state[k]) if (r.startsWith(me)) bc.postMessage({ op: 'track', key: k, ref: r }) } emit() }
  Object.defineProperty(window, 'supabase', { configurable: true, get: () => real, set(v) {
    const orig = v.createClient
    real = { ...v, createClient(...a) {
      const c = orig(...a), ch0 = c.channel.bind(c), rm0 = c.removeChannel.bind(c)
      c.channel = (name, opts) => {
        if (name !== 'bbxu-online') return ch0(name, opts)
        const key = opts.config.presence.key, ref = me + Math.random().toString(36).slice(2)
        let tracked = false
        const ch = { __fake: true, key,
          on(t, f, cb) { subs.push(cb); return ch },
          subscribe(cb) { setTimeout(() => { bc.postMessage({ op: 'hello' }); cb('SUBSCRIBED') }, 50); return ch },
          presenceState: () => JSON.parse(JSON.stringify(state)),
          async track() { tracked = true; (state[key] ||= {})[ref] = 1; bc.postMessage({ op: 'track', key, ref }); emit() },
          async untrack() { tracked = false; if (state[key]) { delete state[key][ref]; if (!Object.keys(state[key]).length) delete state[key] } bc.postMessage({ op: 'untrack', key, ref }); emit() },
        }
        window.__onlineCh = ch
        return ch
      }
      c.removeChannel = (ch) => ch && ch.__fake ? ch.untrack() : rm0(ch)
      return c
    } }
  } })
})()
"""
errors = []
with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    ctx = b.new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=2, service_workers='block')
    ctx.add_init_script(FAKE)
    def page():
        pg = ctx.new_page()
        pg.on('pageerror', lambda e: errors.append(str(e)))
        return pg
    a = page(); a.goto(BASE); a.wait_for_selector('.online-chip')
    assert a.inner_text('.online-chip') == '1'
    a2 = page(); a2.goto(BASE); a2.wait_for_selector('.online-chip')      # stejné zařízení, druhá karta → pořád 1
    a.wait_for_timeout(300); assert a.inner_text('.online-chip') == '1', a.inner_text('.online-chip')
    a2.close(); a.wait_for_timeout(200)
    # jiné zařízení (jiný localStorage = jiný kontext) neuvidíme přes BroadcastChannel, takže simulujeme druhý klíč přímo
    a.evaluate("new BroadcastChannel('fake-presence').postMessage({ op: 'track', key: 'd-other', ref: 'x1' })")
    a.wait_for_function("document.querySelector('.online-chip').textContent === '2'")
    a.screenshot(path='/tmp/shots/online_chip.png', clip={'x': 0, 'y': 0, 'width': 390, 'height': 80})
    a.click('.online-chip'); a.wait_for_selector('.toast'); assert 'online 2' in a.inner_text('.toasts'), a.inner_text('.toasts')
    # přihlášení → klíč = účet
    a.goto(BASE + '#/login'); a.fill('input[name=email]', 'hrac1@test.cz'); a.fill('input[name=password]', 'x'); a.click('#f-login button')
    a.wait_for_selector('.me-chip'); a.wait_for_timeout(400)
    uid = a.evaluate("window.__onlineCh.key")
    assert re.match(r'^[0-9a-f-]{36}$', uid), uid
    a.evaluate("new BroadcastChannel('fake-presence').postMessage({ op: 'track', key: 'd-other', ref: 'x2' })")
    a.wait_for_timeout(300)
    assert a.inner_text('.online-chip') == '2', a.inner_text('.online-chip')        # účet + jiné zařízení, ne i staré zařízení
    assert list(a.evaluate("window.__onlineCh.presenceState()").keys()) .count(uid) == 1
    b.close()
print('errors:', errors)
assert not errors
print('ONLINE UI OK')
