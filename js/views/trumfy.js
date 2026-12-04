// ════════════════════════════════════════════════════════════════
//  Trumfy (54) – karetní hra s beyblady pro dva (#/trumfy, #/trumfy/<id>)
//  30 karet = beye z krabic se staty Takara Tomy. Hráč na tahu vybere parametr své vrchní karty,
//  vyšší hodnota bere obě karty (+ bank). Každý hraje na svém telefonu, stav jen přes RPC
//  (trump_state / trump_play / trump_join / trump_leave / trump_rematch / trump_lobby), polling.
// ════════════════════════════════════════════════════════════════
import { sb, state, rpc, q, errMsg, isLoggedIn } from '../supa.js'
import { html, mount, on, toast, busy, confirmBox, modal, qrSvg, plural, timeAgo } from '../ui.js'

export const STATS = [
  ['attack', 'Útok'], ['defense', 'Obrana'], ['stamina', 'Výdrž'],
  ['dash', 'Dash'], ['burst', 'Odolnost'], ['weight', 'Váha'],
]
const STAT = Object.fromEntries(STATS)
const TYPES = { attack: 'Útočný', defense: 'Obranný', stamina: 'Výdržový', balance: 'Vyrovnaný' }
// zatím jen pro adminy (testování, 55) – otevřít všem = vrátit na isLoggedIn() && !state.isAnon
export const trumfyOpen = () => isLoggedIn() && !state.isAnon && state.level >= 3
const canPlay = trumfyOpen

// karty (kvůli maximu pro pruhy a přehledu) – jednou za načtení stránky
let deck = null
async function loadCards() {
  if (!deck) deck = await q(sb.from('trump_cards').select('*').eq('active', true).order('id'))
  return deck
}
const maxOf = (k) => Math.max(1, ...(deck || []).map(c => Number(c[k])))
const fmt = (k, v) => k === 'weight' ? `${String(Number(v).toFixed(1)).replace('.', ',')} g` : String(v)

export function cardHtml(c, { play = false, pick = null, compact = false } = {}) {
  if (!c) return ''
  return html`<article class="tf-card t-${c.type} ${compact ? 'compact' : ''} ${play ? 'play' : ''}" data-card="${c.id}">
    <header class="tf-ch"><span class="tf-code">${c.code}</span>
      <span class="tf-type">${TYPES[c.type] || c.type}${c.spin === 'left' ? ' · levá rotace' : ''}</span></header>
    <h3 class="tf-name">${c.blade}</h3>
    <p class="tf-combo">${c.ratchet} · ${c.bit}</p>
    <ul class="tf-stats">${STATS.map(([k, label]) => {
      const w = Math.round(100 * Number(c[k]) / maxOf(k))
      const inner = html`<span class="tf-l">${label}</span><span class="tf-bar"><i style="width:${w}%"></i></span><b class="tf-v">${fmt(k, c[k])}</b>`
      return html`<li class="${pick === k ? 'pick' : ''}">${play
        ? html`<button type="button" class="tf-row" data-stat="${k}" aria-label="${label} ${fmt(k, c[k])}">${inner}</button>`
        : html`<div class="tf-row">${inner}</div>`}</li>`
    })}</ul>
  </article>`
}

function rulesHtml() {
  return html`<details class="tf-rules"><summary>Jak se hraje</summary>
    <ul>
      <li>Každý dostane 15 karet beyů. Vidíš jen svou vrchní kartu.</li>
      <li>Kdo je na tahu, vybere parametr: útok, obrana, výdrž, dash, odolnost proti burstu nebo váhu.</li>
      <li>Kdo má vyšší hodnotu, bere obě karty pod svůj balíček a vybírá znovu.</li>
      <li>Při shodě jdou obě karty do banku a bere je vítěz dalšího kola. Vybírá pořád stejný hráč.</li>
      <li>Vyhraje ten, kdo soupeři sebere všechny karty. Po 150 kolech vyhraje, kdo má víc karet.</li>
    </ul>
    <p class="small faint">Staty jsou oficiální hodnoty Takara Tomy z krabic. Útok, obrana a výdrž se sčítají z blade, ratchetu a bitu, dash a odolnost jsou z bitu, váha je součet dílů.</p>
  </details>`
}

function allCardsModal() {
  modal(html`<div class="tf-gallery-wrap"><h2>Všechny karty (${deck.length})</h2>
    <div class="tf-gallery">${deck.map(c => cardHtml(c, { compact: true }))}</div>
    <button class="btn grow" data-close style="margin-top:10px">Zavřít</button></div>`)
}

// ── přehled ──
async function renderLobby(main, ctx) {
  await loadCards()
  let data = canPlay() ? await rpc('trump_lobby') : null
  if (!ctx.isCurrent()) return
  const draw = () => {
    const mine = data?.mine || [], open = data?.open || []
    const active = mine.filter(g => g.status !== 'done'), done = mine.filter(g => g.status === 'done')
    mount(main, html`
      <div class="tf-hero">
        <h1 class="comm-h">Trumfy</h1>
        <p class="muted">Karetní hra s beyblady pro dva. Vyber parametr – vyšší bere.</p>
        ${canPlay() ? html`<button class="btn primary" data-new>+ Nová hra</button>`
          : html`<p class="small">Hrát můžou hráči s účtem. <a href="#/login">Přihlásit se</a></p>`}
        ${data?.stats?.played ? html`<p class="small faint tf-bilance">Odehráno ${data.stats.played} · vyhráno ${data.stats.won}</p>` : ''}
      </div>
      ${open.length ? html`<h2 class="chat-sec">Můžeš se přidat</h2>
        <ul class="tf-list">${open.map(g => html`<li><span><b>${g.host}</b> <span class="small faint">čeká ${timeAgo(g.created_at)}</span></span>
          <button class="btn sm primary" data-join="${g.id}">Hrát</button></li>`)}</ul>` : ''}
      ${active.length ? html`<h2 class="chat-sec">Rozehrané</h2>
        <ul class="tf-list">${active.map(g => html`<li><a href="#/trumfy/${g.id}">${g.status === 'open'
            ? html`<span>Čekáš na soupeře</span>`
            : html`<span>vs <b>${g.opp}</b> <span class="small faint">${g.mine_n} : ${g.opp_n}</span></span>`}</a>
          ${g.my_turn ? html`<span class="tf-badge">Jsi na tahu</span>` : ''}</li>`)}</ul>` : ''}
      ${done.length ? html`<h2 class="chat-sec">Odehrané</h2>
        <ul class="tf-list">${done.map(g => html`<li><a href="#/trumfy/${g.id}"><span>vs <b>${g.opp}</b></span></a>
          <span class="tf-res ${g.won ? 'w' : g.draw ? 'd' : 'l'}">${g.won ? 'výhra' : g.draw ? 'remíza' : 'prohra'}</span></li>`)}</ul>` : ''}
      ${rulesHtml()}
      <button class="btn sm ghost" data-all>Prohlédnout všech ${deck.length} karet</button>`)
  }
  draw()
  on(main, 'click', '[data-new]', async (e) => {
    try { const id = await busy(e.target, () => rpc('trump_create')); location.hash = '#/trumfy/' + id } catch (err) { toast(errMsg(err), 'err') }
  })
  on(main, 'click', '[data-join]', async (e) => {
    const id = e.target.dataset.join
    try { await busy(e.target, () => rpc('trump_join', { p_game: id })); location.hash = '#/trumfy/' + id } catch (err) { toast(errMsg(err), 'err') }
  })
  on(main, 'click', '[data-all]', allCardsModal)
  const t = setInterval(async () => {
    if (!canPlay() || document.hidden) return
    try { data = await rpc('trump_lobby'); if (ctx.isCurrent()) draw() } catch {}
  }, 8000)
  return () => clearInterval(t)
}

// ── hra ──
function revealHtml(s) {
  const l = s.last, me = s.me || 1
  const my = me === 1 ? l.card1 : l.card2, op = me === 1 ? l.card2 : l.card1
  const mv = me === 1 ? l.v1 : l.v2, ov = me === 1 ? l.v2 : l.v1
  const opp = (me === 1 ? s.p2 : s.p1)?.nick || 'Soupeř'
  const res = l.win === 0 ? 'tie' : l.win === me ? 'win' : 'lose'
  const head = res === 'win' ? 'Bereš!' : res === 'lose' ? `${opp} bere` : 'Remíza'
  const sub = res === 'tie' ? `Obě karty jdou do banku – v bance je ${plural(l.pot, 'karta', 'karty', 'karet')}. Vybírá zase ${l.by === me ? 'ty' : opp}.`
    : res === 'win' ? `Bereš ${plural(l.took, 'kartu', 'karty', 'karet')} pod svůj balíček.` : `${opp} bere ${plural(l.took, 'kartu', 'karty', 'karet')}.`
  const chooser = l.by === me ? 'Vybral jsi' : `${opp} vybral`
  return html`<div class="tf-reveal ${res}" role="dialog" aria-label="Výsledek kola" data-reveal>
    <div class="tf-rv-box">
      <p class="tf-rv-stat">${chooser}: <b>${STAT[l.stat]}</b></p>
      <div class="tf-rv-cards">
        <div class="tf-rv-side me"><span class="tf-rv-who">Ty</span>${cardHtml(my, { pick: l.stat, compact: true })}<b class="tf-rv-v">${fmt(l.stat, mv)}</b></div>
        <span class="tf-rv-vs">vs</span>
        <div class="tf-rv-side op"><span class="tf-rv-who">${opp}</span>${cardHtml(op, { pick: l.stat, compact: true })}<b class="tf-rv-v">${fmt(l.stat, ov)}</b></div>
      </div>
      <p class="tf-rv-head">${head}</p>
      <p class="small muted">${sub}</p>
      <button class="btn primary grow" data-rv-ok>Dál</button>
    </div>
  </div>`
}

async function renderGame(main, id, ctx) {
  await loadCards()
  let s = await rpc('trump_state', { p_game: id })
  if (!ctx.isCurrent()) return
  if (!s) { mount(main, html`<div class="empty"><h2>Hra neexistuje</h2><a class="btn" href="#/trumfy">Trumfy</a></div>`); return }
  let seenRound = s.last?.round ?? 0, reveal = false, sending = false, timer = null, alive = true
  const url = `${location.origin}${location.pathname}#/trumfy/${id}`

  const draw = () => {
    const me = s.me, opp = (me === 1 ? s.p2 : s.p1), myN = me === 1 ? s.n1 : s.n2, opN = me === 1 ? s.n2 : s.n1
    const myTurn = s.status === 'active' && s.turn === me
    let body
    if (s.status === 'open' && me === 1) {
      body = html`<section class="card tf-wait">
        <h2>Čekám na soupeře…</h2>
        <p class="muted small">Ať soupeř naskenuje QR kód nebo otevře odkaz. Hra se v Trumfech ukáže i v „Můžeš se přidat“.</p>
        <div class="tf-qr">${qrSvg(url)}</div>
        <div class="row" style="gap:8px"><button class="btn grow" data-share>Poslat odkaz</button><button class="btn ghost grow" data-leave>Zrušit hru</button></div>
      </section>`
    } else if (s.status === 'open') {
      body = html`<section class="card tf-wait">
        <h2><b>${s.p1.nick}</b> tě zve na Trumfy</h2>
        ${canPlay() ? html`<button class="btn primary" data-join>Hrát</button>`
          : html`<p class="small">Hrát můžou hráči s účtem. <a href="#/login">Přihlásit se</a></p>`}
        ${rulesHtml()}
      </section>`
    } else if (s.status === 'canceled') {
      body = html`<div class="empty"><h2>Hra byla zrušena</h2><a class="btn" href="#/trumfy">Trumfy</a></div>`
    } else if (!me) {
      body = html`<div class="empty"><h2>${s.p1.nick} vs ${s.p2?.nick}</h2>
        <p class="muted">${s.status === 'done' ? 'Hra skončila.' : `Hraje se – ${s.n1} : ${s.n2} karet.`}</p><a class="btn" href="#/trumfy">Trumfy</a></div>`
    } else {
      const done = s.status === 'done'
      const won = done && s.winner === me, draw0 = done && s.winner === 0
      body = html`
        <div class="tf-score">
          <div class="tf-pl me ${myTurn ? 'on' : ''}"><span class="tf-nick">Ty</span><b>${myN}</b></div>
          <div class="tf-pot" title="Bank">${s.pot ? html`<b>${s.pot}</b><span>bank</span>` : html`<span>kolo ${Math.min(s.round, 150)}</span>`}</div>
          <div class="tf-pl op ${!myTurn && !done ? 'on' : ''}"><b>${opN}</b><span class="tf-nick">${opp?.nick}</span></div>
        </div>
        <div class="tf-meter" aria-hidden="true"><i style="width:${Math.round(100 * myN / Math.max(1, myN + opN))}%"></i></div>
        ${done ? html`<section class="card tf-end ${won ? 'w' : draw0 ? 'd' : 'l'}">
            <h2>${won ? 'Vyhrál jsi! 🏆' : draw0 ? 'Remíza' : `Vyhrál ${opp?.nick}`}</h2>
            <p class="muted small">${s.ended === 'resign' ? (won ? `${opp?.nick} to vzdal.` : 'Hru jsi vzdal.')
              : s.ended === 'rounds' ? 'Po 150 kolech rozhodl počet karet.' : won ? 'Sebral jsi soupeři všechny karty.' : 'Došly ti karty.'}</p>
            <div class="row" style="gap:8px"><button class="btn primary grow" data-rematch>Odveta</button><a class="btn grow" href="#/trumfy">Trumfy</a></div>
          </section>`
        : html`<p class="tf-turn ${myTurn ? 'on' : ''}">${myTurn ? 'Jsi na tahu – klepni na parametr' : `Vybírá ${opp?.nick}…`}</p>
          ${cardHtml(s.card, { play: myTurn })}
          <div class="tf-foot"><span class="small faint">Vrchní karta z ${plural(myN, 'karty', 'karet', 'karet')}</span>
            <button class="btn sm ghost" data-leave>Vzdát</button></div>`}
        ${s.last && done ? html`<p class="small faint tf-lastline">Poslední kolo: ${STAT[s.last.stat]} ${fmt(s.last.stat, me === 1 ? s.last.v1 : s.last.v2)} : ${fmt(s.last.stat, me === 1 ? s.last.v2 : s.last.v1)}</p>` : ''}`
    }
    mount(main, html`<a class="small" href="#/trumfy">← Trumfy</a>${body}${reveal && s.last ? revealHtml(s) : ''}`)
  }

  const apply = (n) => {
    if (!n) return
    // druhý hráč založil odvetu → přepnout
    if (n.next && n.next !== s.next && n.status === 'done' && s.status === 'done') {
      toast('Odveta! Nová hra je rozdaná.')
      location.hash = '#/trumfy/' + n.next
      return
    }
    const r = n.last?.round ?? 0
    if (r > seenRound && n.me) { reveal = true; seenRound = r }
    s = n
    if (ctx.isCurrent()) draw()
  }
  const poll = async () => {
    if (!alive) return
    if (!document.hidden && !sending) {
      try { apply(await rpc('trump_state', { p_game: id })) } catch {}
    }
    const fast = s.status === 'open' || (s.status === 'active' && s.turn !== s.me) || (s.status === 'done' && !s.next)
    timer = setTimeout(poll, fast ? 1500 : 4000)
  }
  draw()
  timer = setTimeout(poll, 1500)

  on(main, 'click', '[data-stat]', async (e) => {
    if (sending || s.turn !== s.me) return
    const btn = e.target.closest('[data-stat]')
    sending = true
    main.querySelectorAll('[data-stat]').forEach(b => { b.disabled = true })
    btn.closest('li').classList.add('pick')
    try { apply(await rpc('trump_play', { p_game: id, p_stat: btn.dataset.stat, p_round: s.round })) }
    catch (err) { toast(errMsg(err), 'err'); draw() }
    finally { sending = false }
  })
  on(main, 'click', '[data-rv-ok]', () => { reveal = false; draw() })
  on(main, 'click', '[data-reveal]', (e) => { if (e.target.matches('[data-reveal]')) { reveal = false; draw() } })
  on(main, 'click', '[data-join]', async (e) => {
    try { apply(await busy(e.target, () => rpc('trump_join', { p_game: id }))) } catch (err) { toast(errMsg(err), 'err') }
  })
  on(main, 'click', '[data-leave]', async () => {
    const open = s.status === 'open'
    if (!await confirmBox(open ? 'Zrušit čekající hru?' : 'Opravdu vzdát? Soupeř vyhraje.', { ok: open ? 'Zrušit hru' : 'Vzdát', danger: !open })) return
    try { apply(await rpc('trump_leave', { p_game: id })); if (open) location.hash = '#/trumfy' } catch (err) { toast(errMsg(err), 'err') }
  })
  on(main, 'click', '[data-rematch]', async (e) => {
    try { const nid = await busy(e.target, () => rpc('trump_rematch', { p_game: id })); location.hash = '#/trumfy/' + nid } catch (err) { toast(errMsg(err), 'err') }
  })
  on(main, 'click', '[data-share]', async () => {
    const text = `Zahraj si se mnou Trumfy s beyblady: ${url}`
    try {
      if (navigator.share) await navigator.share({ title: 'Trumfy – BBXU', text, url })
      else { await navigator.clipboard.writeText(url); toast('Odkaz zkopírován ✓') }
    } catch {}
  })
  const vis = () => { if (!document.hidden) { clearTimeout(timer); poll() } }
  document.addEventListener('visibilitychange', vis)
  return () => { alive = false; clearTimeout(timer); document.removeEventListener('visibilitychange', vis) }
}

export async function render(main, [id], ctx) {
  if (!trumfyOpen()) {
    mount(main, html`<div class="empty"><h2>Trumfy zatím testujeme</h2><p class="muted">Brzy budou pro všechny.</p><a class="btn" href="#/">Domů</a></div>`)
    return
  }
  return id ? renderGame(main, id, ctx) : renderLobby(main, ctx)
}
