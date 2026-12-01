// ════════════════════════════════════════════════════════════════
//  Počet lidí online – Supabase Realtime Presence (bez databáze)
//  Každé otevřené BBXU se ohlásí v kanálu „bbxu-online“; klíč = účet (i host), bez účtu = zařízení,
//  takže víc oken jednoho člověka se počítá jednou. Schovaná aplikace (jiná karta / zamčený telefon)
//  se po 30 s odhlásí, po návratu zase přihlásí. Číslo je v záhlaví vedle jména (#online-slot).
// ════════════════════════════════════════════════════════════════
import { sb, state } from './supa.js'
import { toast } from './ui.js'

let ch = null, key = null, hideTimer = null, tracked = false

function deviceKey() {
  try {
    let k = localStorage.getItem('bbxu_dev')
    if (!k) { k = 'd-' + Math.random().toString(36).slice(2, 12); localStorage.setItem('bbxu_dev', k) }
    return k
  } catch { return 'd-' + Math.random().toString(36).slice(2, 12) }
}

function render(n) {
  const slot = document.getElementById('online-slot')
  if (!slot) return
  if (!n) { slot.replaceChildren(); return }
  let b = slot.querySelector('.online-chip')
  if (!b) {
    b = document.createElement('button')
    b.type = 'button'; b.className = 'online-chip'
    b.addEventListener('click', () => {
      const c = Number(b.dataset.n) || 0
      toast(c === 1 ? 'Teď máš BBXU otevřené jen ty.' : c < 5 ? `Teď jsou online ${c} lidé.` : `Teď je online ${c} lidí.`)
    })
    slot.replaceChildren(b)
  }
  b.dataset.n = n
  b.textContent = String(n)
  b.setAttribute('aria-label', `Online: ${n}`)
  b.title = `Online: ${n}`
}

const count = () => ch ? Object.keys(ch.presenceState()).length : 0

async function track() {
  if (!ch || tracked) return
  tracked = true
  try { await ch.track({ at: Date.now() }) } catch { tracked = false }
}
async function untrack() {
  if (!ch || !tracked) return
  tracked = false
  try { await ch.untrack() } catch {}
}

function onVisibility() {
  clearTimeout(hideTimer)
  if (document.hidden) hideTimer = setTimeout(untrack, 30000)
  else track()
}

// spustit / po přihlášení nebo odhlášení přepojit pod novým klíčem
export function watchOnline() {
  if (!sb) return
  const k = state.user?.id || deviceKey()
  if (ch && k === key) return
  if (ch) { sb.removeChannel(ch); ch = null; tracked = false }
  key = k
  ch = sb.channel('bbxu-online', { config: { presence: { key: k } } })
  ch.on('presence', { event: 'sync' }, () => render(count()))
  ch.subscribe((status) => {
    if (status === 'SUBSCRIBED' && !document.hidden) track()
  })
  if (!watchOnline.bound) {
    watchOnline.bound = true
    document.addEventListener('visibilitychange', onVisibility)
  }
}
