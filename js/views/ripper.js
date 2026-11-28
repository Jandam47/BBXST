// ════════════════════════════════════════════════════════════════
//  Ripper (akce druhu „ripper“) – soutěž v síle odpalu (47)
//  přihláška s 1 beyem (nebo bey pořadatele) · start = náhodná fronta · BBXST volá hráče k arénám
//  a Battle Pass měří odpaly (CLEAN / WARNING) · živé arény, fronta a pořadí · vyhlášení best rippera · TV
//  Stav drží DB (ripper_runs, ripper_shots), vše čte RPC ripper_state.
// ════════════════════════════════════════════════════════════════
import { sb, state, rpc, q, errMsg, canManage, ensureSession, refreshMe, askNotify } from '../supa.js'
import { html, raw, mount, on, formData, toast, modal, busy, confirmBox, statusPill, fmtDate, fmtTime, plural } from '../ui.js'
import { icon } from '../icons.js'
import { loadParts, deckEditor, bindDeckEditor } from '../parts.js'
import { guestPrompt } from './tournament.js'
import { regBanner, regLocked, regLockedNotice, regTv, regCloseCard, bindRegClose } from '../regclose.js'

export const isRipper = (t) => !!t && t.kind === 'event' && t.event_type === 'ripper'
export const SCORING = { best: 'Nejsilnější odpal', avg: 'Průměr odpalů', sum: 'Součet odpalů' }
export const TORNADO = 14000          // tajný stat Tornado summoner
export const LAUNCHER = { winder: 'Winder', string: 'String', both: 'Winder i string' }
export const fmtRpm = (n) => n == null ? '—' : String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ' ')

export async function load(id) {
  const [t, s] = await Promise.all([
    q(sb.from('tournaments').select('*').eq('id', id).maybeSingle()),
    rpc('ripper_state', { p_tournament: id }),
  ])
  let myReg = null
  if (state.user && t) myReg = (await rpc('my_registration', { p_tournament: id }))?.[0] || null
  return derive({ t, s, myReg })
}

function derive(d) {
  const ev = d.s.event
  const players = d.s.players || []
  const byId = new Map(players.map(p => [p.id, p]))
  const active = players.filter(p => p.status === 'active')
  const arenas = Array.from({ length: ev.arena_count }, (_, i) => ({
    no: i + 1, p: players.find(p => p.run?.status === 'live' && p.run.arena === i + 1) || null }))
  const queue = (d.s.queue || []).map(id => byId.get(id)).filter(Boolean)
  const ranked = players.filter(p => p.place).sort((a, b) => a.place - b.place || score(b, ev) - score(a, ev))
  const me = players.find(p => p.id === (d.myReg?.id || d.s.me)) || null
  const done = players.filter(p => p.run?.status === 'done').length
  return { ...d, ev, players, byId, active, arenas, queue, ranked, me, done }
}

// skóre podle bodování akce
export const score = (p, ev) => p?.attempts ? (ev.scoring === 'best' ? p.best : ev.scoring === 'avg' ? p.total / p.attempts : p.total) : null

// žetony pokusů: clean = RPM, ztracený (3× warning) = 0, čekající = —
export function attempts(p, ev, { big = false } = {}) {
  const res = new Map((p.shots || []).filter(s => s.kind !== 'warn').map(s => [s.attempt, s]))
  const cur = res.size + 1
  const warns = (p.shots || []).filter(s => s.kind === 'warn' && s.attempt === cur).length
  const best = p.best
  return html`<span class="rp-att ${big ? 'big' : ''}">${Array.from({ length: ev.launches }, (_, i) => {
    const s = res.get(i + 1)
    const cls = !s ? (i + 1 === cur && p.run?.status === 'live' ? 'now' : 'wait') : s.kind === 'lost' ? 'lost' : s.rpm === best ? 'top' : ''
    const lt = ev.launcher === 'both' && s?.launcher ? s.launcher : null
    return html`<span class="rp-chip ${cls} ${s?.rpm >= TORNADO ? 'tornado' : ''}" title="${s?.kind === 'lost' ? '3× warning – pokus ztracen' : `Pokus ${i + 1}${lt ? ' · ' + LAUNCHER[lt] : ''}`}">
      ${s ? (s.kind === 'lost' ? '0' : html`${fmtRpm(s.rpm)}<small class="rp-u">rpm</small>`) : '—'}${lt ? html`<em class="rp-lt">${lt}</em>` : ''}${i + 1 === cur && warns && p.run?.status === 'live' ? html`<i class="rp-w">${'⚠'.repeat(warns)}</i>` : ''}</span>`
  })}</span>`
}

const scoreCell = (p, ev) => {
  const v = score(p, ev)
  return v == null ? html`<b class="num faint">—</b>` : html`<b class="num">${fmtRpm(v)}</b>`
}

function tabsFor(d) {
  const { t } = d
  const tabs = [['me', d.myReg ? 'Můj Status' : t.status === 'registration' ? 'Přihlásit se' : 'Info', d.myReg ? 'ticket' : 'pen']]
  if (t.status === 'registration') tabs.push(['players', `Hráči (${d.active.length})`, 'users'])
  if (t.status === 'show') tabs.push(['arenas', 'Arény', 'ripper'])
  if (t.status === 'finished') tabs.push(['results', 'Výsledky', 'trophy'])
  if (t.status === 'show' && (state.level >= 1 || canManage(t))) tabs.push(['judge', 'Judge', 'scale'])
  if (canManage(t)) tabs.push(['manage', 'Řízení', 'gear'])
  return tabs
}

// realtime (návštěvy, odpaly, stav akce) + záložní polling
export function ripperChannel(id, onChange, ms = 15000) {
  let timer = null
  const bump = () => { clearTimeout(timer); timer = setTimeout(onChange, 300) }
  const ch = sb.channel('rp-' + id + '-' + Math.random().toString(36).slice(2, 6))
    .on('postgres_changes', { event: '*', schema: 'public', table: 'ripper_runs', filter: `tournament_id=eq.${id}` }, bump)
    .on('postgres_changes', { event: '*', schema: 'public', table: 'ripper_shots', filter: `tournament_id=eq.${id}` }, bump)
    .on('postgres_changes', { event: '*', schema: 'public', table: 'tournaments', filter: `id=eq.${id}` }, bump)
    .subscribe()
  const poll = setInterval(() => { if (!document.hidden) onChange() }, ms)
  return () => { clearTimeout(timer); clearInterval(poll); sb.removeChannel(ch) }
}

export async function render(main, [id, tabArg]) {
  let d = await load(id)
  const pickDefault = () => {
    if (d.myReg) return 'me'
    if (canManage(d.t) && d.t.status !== 'finished') return 'manage'
    if (d.t.status === 'finished') return 'results'
    if (d.t.status === 'show') return 'arenas'
    return 'me'
  }
  let tab = tabArg || pickDefault()

  const draw = () => {
    const { t, ev } = d
    const tabs = tabsFor(d)
    if (!tabs.some(([k]) => k === tab)) tab = tabs[0][0]
    mount(main, html`
      <header class="t-head">
        <div class="row between wrap">${statusPill(t)}
          ${t.status !== 'canceled' ? html`<a class="btn sm ghost btn-ico" href="#/t/${t.id}/tv">${raw(icon('tv'))}TV</a>` : ''}</div>
        <h1 style="margin-top:10px">${t.name}</h1>
        <div class="meta">
          ${t.starts_at ? html`<span>🗓 ${fmtDate(t.starts_at)}, ${fmtTime(t.starts_at)}${t.ends_at ? `–${fmtTime(t.ends_at)}` : ''}</span>` : ''}
          ${t.location ? html`<span>📍 ${t.location}</span>` : ''}
          ${t.region ? html`<span class="rg-tag">🗺 ${t.region}</span>` : ''}
          <span class="rp-kind">Ripper · ${plural(ev.launches, 'odpal', 'odpaly', 'odpalů')} · ${SCORING[ev.scoring]}</span>
          <span>${ev.bey ? html`Bey pořadatele: <b>${ev.bey}</b>` : 'Vlastní beyblade'} · ${LAUNCHER[ev.launcher] || ''} · ${plural(ev.arena_count, 'aréna', 'arény', 'arén')}</span>
        </div>
        ${t.description ? html`<p class="desc">${t.description}</p>` : ''}
      </header>
      ${regBanner(t)}
      <nav class="tabs t-nav" role="tablist" aria-label="Ripper">${tabs.map(([k, l, ico]) => html`<a href="#/t/${t.id}/${k}" class="${k === tab ? 'on' : ''}" role="tab" aria-selected="${k === tab}"><span class="ico" aria-hidden="true">${raw(icon(ico))}</span><span class="lb">${l}</span></a>`)}</nav>
      <section id="tab"></section>`)
    const box = main.querySelector('#tab')
    const ctx = { d, reload }
    ;({ me: tabMe, players: tabPlayers, arenas: tabArenas, results: tabResults, judge: tabJudge, manage: tabManage }[tab] || tabMe)(box, ctx)
  }

  let alive = true, busyReload = false, again = false
  async function reload() {
    if (!alive) return
    if (busyReload) { again = true; return }
    busyReload = true
    try { const nd = await load(id); if (alive) { d = nd; if (!main.querySelector('form[data-keep]')) draw() } } catch (e) { console.error(e) }
    busyReload = false
    if (again) { again = false; reload() }
  }
  draw()
  const off = ripperChannel(id, reload)
  document.body.classList.add('has-tnav')
  const onOver = () => { if (alive && !main.querySelector('form[data-keep]')) draw() }   // odpočet registrace doběhl
  window.addEventListener('bbx:countdown-over', onOver)
  return () => { alive = false; off(); window.removeEventListener('bbx:countdown-over', onOver); document.body.classList.remove('has-tnav') }
}

// ────────────────────────────────────────────────────────────────
//  MŮJ STATUS / PŘIHLÁŠKA
// ────────────────────────────────────────────────────────────────
function tabMe(box, { d, reload }) {
  const { t, ev, me, myReg } = d
  if (!myReg) {
    if (t.status !== 'registration') {
      mount(box, html`<div class="notice">${t.status === 'show' ? html`Ripper právě běží. <a href="#/t/${t.id}/arenas">Sleduj arény</a>.`
        : t.status === 'finished' ? html`Ripper skončil. <a href="#/t/${t.id}/results">Výsledky</a>` : 'Akce byla zrušena.'}</div>`)
      return
    }
    if (regLocked(t) && !canManage(t)) { mount(box, html`${regLockedNotice()}${rulesCard()}`); return }
    const full = t.max_players && d.active.length >= t.max_players
    mount(box, full ? html`<div class="notice warn">Ripper je plný.</div>` : html`<div id="reg-slot"></div>${rulesCard()}`)
    if (!full) regForm(box.querySelector('#reg-slot'), d, reload, null)
    return
  }

  const p = me || {}
  const dropped = myReg.status === 'dropped'
  const live = p.run?.status === 'live', done = p.run?.status === 'done'
  let block
  if (t.status === 'registration') {
    block = html`<div class="lbl">Pořadí k arénám se náhodně vylosuje při startu.</div>
      <div class="hint">${plural(d.active.length, 'přihlášený hráč', 'přihlášení hráči', 'přihlášených hráčů')} · ${plural(ev.launches, 'odpal', 'odpaly', 'odpalů')} na hráče</div>`
  } else if (dropped) {
    block = html`<div class="lbl">Z Ripperu jsi vyřazený.</div>`
  } else if (t.status === 'show' && live) {
    block = html`<div class="rp-now"><b>Jsi na řadě!</b><span>Jdi k aréně <em class="num">${p.run.arena}</em></span>
      ${attempts(p, ev, { big: true })}
      <small>${p.run.judge_nick ? `Judge ${p.run.judge_nick}` : ''}</small></div>`
  } else if (t.status === 'show' && done) {
    block = html`<div class="lbl">Máš odpáleno 💨</div>${attempts(p, ev)}
      <div class="vs">${SCORING[ev.scoring]}: <b class="num">${fmtRpm(score(p, ev))}</b>${p.place ? html` · teď <b>${p.place}.</b> místo` : ''}</div>`
  } else if (t.status === 'show') {
    const pos = d.queue.findIndex(x => x.id === p.id)
    block = pos < 0 ? html`<div class="lbl">Čekáš na zařazení do fronty.</div>`
      : html`<div class="lbl">Tvoje pořadí ve frontě</div><div class="big">${pos + 1}.</div>
        <div class="vs">${pos === 0 ? 'Jsi další na řadě – až se uvolní aréna, zavolá tě judge.' : pos === 1 ? 'Před tebou je jeden hráč.' : `Před tebou ${pos <= 4 ? 'jsou' : 'je'} ještě ${plural(pos, 'hráč', 'hráči', 'hráčů')}.`}</div>`
  } else if (t.status === 'finished') {
    block = p.place ? html`<div class="lbl">Konečné umístění</div><div class="big">${p.place}.</div>${attempts(p, ev)}
        <div class="vs">${SCORING[ev.scoring]}: <b class="num">${fmtRpm(score(p, ev))}</b> RPM</div>`
      : html`<div class="lbl">Ripper skončil.</div>`
  } else block = html`<div class="lbl">Akce byla zrušena.</div>`

  mount(box, html`
    <div class="pass rp-pass ${live ? 'is-called' : ''}">
      <div class="pass-top">
        <div class="pass-label">Ripper</div>
        <div class="pass-nick">${myReg.nick}</div>
        ${myReg.bey1 ? html`<div class="pass-beys"><span>${myReg.bey1}</span>${ev.bey ? html`<small class="faint">půjčí pořadatel u arény</small>` : ''}</div>` : ''}
      </div>
      <div class="pass-tear"></div>
      <div class="pass-bottom"><div class="pass-arena">${block}</div></div>
    </div>
    ${t.status === 'registration' ? html`<div class="row wrap" style="margin-top:12px">
      ${ev.bey || (regLocked(t) && !canManage(t)) ? '' : html`<button class="btn sm" data-act="edit">Změnit beyblade</button>`}
      <button class="btn sm danger" data-act="leave">Odhlásit se</button></div>` : ''}
    ${rulesCard()}
    ${state.isAnon ? html`<div class="notice" style="margin-top:16px">Jsi tu jako host. <a href="#/login/signup">Založ si účet</a> a odpaly se ti započítají do Stats.</div>` : ''}`)

  on(box, 'click', '[data-act=edit]', () => regForm(box, d, reload, myReg))
  on(box, 'click', '[data-act=leave]', async () => {
    if (!await confirmBox('Opravdu se odhlásit z Ripperu?', { ok: 'Odhlásit', danger: true })) return
    try { await q(sb.from('registrations').delete().eq('id', myReg.id)); await refreshMe(); toast('Odhlášeno.', 'ok'); reload() }
    catch (e) { toast(errMsg(e), 'err') }
  })
}

const rulesCard = () => html`<details class="card rp-rules" style="margin-top:16px"><summary>Pravidla odpalu</summary>
  <ul>
    <li>Počítá se jen <b>clean launch</b>: žádný shroud, bey musí zůstat v aréně a nesmí se rozpadnout při prvním dopadu.</li>
    <li>Když bey po clean launchi skončí v kapse, odpal platí.</li>
    <li>Odpal, který není clean, dostane <b>warning</b>. Třetí warning na jeden pokus = pokus propadá (počítá se 0).</li>
    <li>Sílu měří Battle Pass u arény (otáčky za minutu, RPM). Podezřelé měření může judge nechat odpálit znovu.</li>
    <li>Odpalovač (winder / string) určuje pořadatel. Když jde obojí, můžeš ho mezi pokusy měnit – judge zapíše, na čem jsi pálil.</li>
  </ul></details>`

async function regForm(box, d, reload, existing) {
  const { t, ev } = d
  const nickLocked = state.user && !state.isAnon && state.profile?.nick
  const v = existing || {}
  let cat = null
  if (!ev.bey) {
    mount(box, html`<div class="spinner" aria-label="Načítám seznam dílů"></div>`)
    try { cat = await loadParts() } catch (e) { mount(box, html`<div class="notice err">Seznam dílů se nepodařilo načíst: ${errMsg(e)}</div>`); return }
  }
  mount(box, html`
    <form class="card stack" id="f-reg" data-keep>
      <h3>${existing ? 'Změnit beyblade' : 'Přihláška do Ripperu'}</h3>
      <label class="f"><span>Nick</span>
        <input class="input" name="nick" minlength="2" maxlength="24" required value="${v.nick || state.profile?.nick || ''}" ${nickLocked ? 'readonly' : ''}>
        ${nickLocked ? html`<div class="hint">Nick z tvého účtu.</div>` : ''}</label>
      ${ev.bey ? html`<div class="rp-orgbey"><span class="faint small">Všichni pálí beyem pořadatele</span><b>${ev.bey}</b><small class="faint">Půjčí ti ho u arény.</small></div>`
        : html`<div id="rp-deck">${deckEditor(v.deck, 1)}</div>
          <p class="hint">Vyber beyblade, kterým budeš pálit. Do startu ho můžeš změnit.</p>`}
      <div class="row">
        ${existing ? html`<button type="button" class="btn grow" data-act="cancel">Zpět</button>` : ''}
        <button class="btn primary grow">${existing ? 'Uložit' : 'Potvrdit přihlášku'}</button>
      </div>
    </form>`)
  const getDeck = ev.bey ? () => null : bindDeckEditor(box.querySelector('[data-deck]'), cat, { distinct: false })
  on(box, 'click', '[data-act=cancel]', () => { mount(box, ''); reload() })
  on(box, 'submit', '#f-reg', async (e, f) => {
    e.preventDefault()
    const row = { nick: formData(f).nick.trim() }
    if (!ev.bey) { try { row.deck = getDeck() } catch (err) { return toast(err.message, 'err') } }
    if (!existing && !state.user) {
      const choice = await guestPrompt()
      if (choice === 'signup' || choice === 'login') { sessionStorage.setItem('bbx_after_login', location.hash); location.hash = choice === 'signup' ? '#/login/signup' : '#/login'; return }
      if (choice !== 'guest') return
    }
    await busy(f.querySelector('button.primary'), async () => {
      try {
        if (existing) { await q(sb.from('registrations').update(row).eq('id', existing.id)); toast('Uloženo.', 'ok') }
        else {
          await ensureSession()
          await q(sb.from('registrations').insert({ ...row, tournament_id: t.id }))
          await refreshMe()
          toast('Jsi přihlášený do Ripperu! Až budeš na řadě, přijde ti upozornění.', 'ok')
          askNotify()
        }
        f.removeAttribute('data-keep')
        reload()
      } catch (err) { toast(errMsg(err), 'err') }
    })
  })
}

// ────────────────────────────────────────────────────────────────
//  HRÁČI (před startem)
// ────────────────────────────────────────────────────────────────
function tabPlayers(box, { d }) {
  mount(box, html`
    <h2 style="margin-top:4px">Přihlášení</h2>
    ${d.active.length ? html`<div class="list">${d.active.map(p => html`
      <div class="li"><span class="av">${p.avatar || '👤'}</span>
        <div class="grow"><div class="ellipsis" style="font-weight:600">${p.has_account ? html`<a href="#/p/${p.user_id}">${p.nick}</a>` : p.nick}</div>
          ${p.bey && !d.ev.bey ? html`<div class="small muted ellipsis">${p.bey}</div>` : html`<div class="small faint">${p.has_account ? '' : 'host'}</div>`}</div>
      </div>`)}</div>` : html`<div class="empty">Zatím se nikdo nepřihlásil.</div>`}
    ${d.t.max_players ? html`<p class="hint">Místa: ${d.active.length} z ${d.t.max_players}.</p>` : ''}`)
}

// ────────────────────────────────────────────────────────────────
//  ARÉNY (běží) a VÝSLEDKY
// ────────────────────────────────────────────────────────────────
export const arenaCard = (d, a) => html`<div class="card rp-arena ${a.p ? 'busy' : ''}">
  <div class="rp-ahead"><span class="rp-ano">Aréna ${a.no}</span>${a.p?.run?.judge_nick ? html`<span class="faint small">judge ${a.p.run.judge_nick}</span>` : ''}</div>
  ${a.p ? html`<div class="rp-anick">${a.p.nick}</div>${a.p.bey && !d.ev.bey ? html`<div class="small muted ellipsis">${a.p.bey}</div>` : ''}${attempts(a.p, d.ev)}`
    : html`<div class="rp-afree">volná</div>`}
</div>`

export const rankList = (d, { limit = 0, mine = true } = {}) => {
  const list = limit ? d.ranked.slice(0, limit) : d.ranked
  if (!list.length) return html`<div class="empty">Zatím nikdo nepálil.</div>`
  return html`<div class="list rp-rank">${list.map(p => html`
    <div class="li ${mine && p.id === d.me?.id ? 'me' : ''}"><span class="rp-place num">${p.place}.</span>
      <div class="grow" style="min-width:0"><div class="ellipsis" style="font-weight:600">${p.has_account ? html`<a href="#/p/${p.user_id}">${p.nick}</a>` : p.nick}</div>
        ${attempts(p, d.ev)}</div>
      ${scoreCell(p, d.ev)}</div>`)}</div>`
}

function tabArenas(box, { d }) {
  const next = d.queue.slice(0, 8)
  mount(box, html`
    <div class="rp-arenas">${d.arenas.map(a => arenaCard(d, a))}</div>
    <div class="rp-cols">
      <section><h2>Na řadě</h2>
        ${next.length ? html`<ol class="rp-queue">${next.map(p => html`<li class="${p.id === d.me?.id ? 'me' : ''}"><span class="ellipsis">${p.nick}</span></li>`)}</ol>
          ${d.queue.length > next.length ? html`<p class="hint">+ ${plural(d.queue.length - next.length, 'další', 'další', 'dalších')}</p>` : ''}`
          : html`<p class="muted">Fronta je prázdná${d.arenas.some(a => a.p) ? ' – pálí poslední hráči' : ''}.</p>`}
        <p class="hint">Odpáleno: ${d.done} z ${d.active.length}</p></section>
      <section><h2>Průběžné pořadí</h2>${rankList(d, { limit: 10 })}</section>
    </div>`)
}

function tabResults(box, { d }) {
  const w = d.ranked.filter(p => p.place === 1)
  mount(box, html`
    ${w.length ? html`<div class="card rp-winner"><div class="rp-wlbl">Best ripper</div>
      <div class="rp-wnick">${w.map(p => p.nick).join(' · ')}</div>
      <div class="rp-wrpm num">${fmtRpm(score(w[0], d.ev))}<small>RPM</small></div>
      ${d.ev.scoring !== 'best' ? html`<div class="faint small">${SCORING[d.ev.scoring]}</div>` : ''}</div>` : ''}
    <h2>Pořadí</h2>${rankList(d)}`)
}

function tabJudge(box, { d }) {
  mount(box, html`<div class="card stack rp-judge">
    <h3>Judge u arény</h3>
    <p class="muted">Otevři BBXST, připoj Battle Pass a vyber arénu – BBXST ti dá dalšího hráče z fronty a pošle mu upozornění.
      ${d.ev.launcher === 'both' ? html`Před odpalem vyber, na čem hráč pálí (<b>WINDER</b> / <b>STRING</b>) – volba zůstane, dokud ji nezměníš. ` : ''}Po každém odpalu dáš <b>CLEAN</b>, <b>RELAUNCH</b> (podezřelé měření, bez trestu) nebo <b>WARNING</b> (není clean launch; 3× = pokus propadá).</p>
    <a class="btn primary" href="bbxst.html?ripper=${d.t.id}">${raw(icon('ripper'))} Judgovat v BBXST</a>
    <p class="hint">Volné arény: ${d.arenas.filter(a => !a.p).map(a => a.no).join(', ') || 'žádná'} · ve frontě ${d.queue.length}</p>
  </div>`)
}

// ────────────────────────────────────────────────────────────────
//  ŘÍZENÍ
// ────────────────────────────────────────────────────────────────
function tabManage(box, { d, reload }) {
  const { t, ev } = d
  const sections = []
  if (t.status === 'registration') {
    sections.push(html`<div class="card stack">
      <h3>Před startem</h3>
      <p class="muted">${plural(d.active.length, 'přihlášený hráč', 'přihlášení hráči', 'přihlášených hráčů')} · ${plural(ev.launches, 'odpal', 'odpaly', 'odpalů')} na hráče · ${plural(ev.arena_count, 'aréna', 'arény', 'arén')} · ${SCORING[ev.scoring]}</p>
      <div class="row wrap"><a class="btn" href="#/t/${t.id}/edit">Upravit</a>
        <button class="btn primary" data-act="start" ${d.active.length ? '' : 'disabled'}>Spustit Ripper</button></div>
      <p class="hint">${d.active.length ? 'Po spuštění se hráči náhodně seřadí do fronty a judge u arén je začnou volat. Přihlášky se zavřou (hráče bez telefonu přidáš i potom).' : 'Nejdřív se musí někdo přihlásit.'}</p>
    </div>`, regCloseCard(t))
  }
  if (t.status === 'show') {
    sections.push(html`<div class="card stack">
      <h3>Probíhá</h3>
      <div class="rp-arenas sm">${d.arenas.map(a => arenaCard(d, a))}</div>
      <p class="muted">Odpáleno ${d.done} z ${d.active.length} · ve frontě ${d.queue.length}</p>
      <div class="row wrap"><a class="btn" href="bbxst.html?ripper=${t.id}">${raw(icon('ripper'))} Judgovat v BBXST</a>
        <button class="btn primary" data-act="finish">Vyhlásit best rippera</button></div>
      <p class="hint">${d.queue.length ? `Ve frontě ${d.queue.length === 1 ? 'čeká' : d.queue.length <= 4 ? 'čekají' : 'čeká'} ještě ${plural(d.queue.length, 'hráč', 'hráči', 'hráčů')} – vyhlásit jde i tak, kdo nepálil, nedostane umístění.` : 'Vyhlásit jde, až u žádné arény nikdo nepálí.'}</p>
    </div>`)
  }
  if (['registration', 'show'].includes(t.status)) {
    const list = d.players.filter(p => p.run?.status !== 'done')
    sections.push(html`<div class="card stack">
      <h3>Hráči</h3>
      <button class="btn" data-act="walkin">Přidat hráče bez telefonu</button>
      ${list.length ? html`<div class="list">${list.map(p => html`<div class="li">
        <span class="rp-place num">${p.seed ? p.seed + '.' : ''}</span>
        <div class="grow ellipsis">${p.nick}${p.status === 'dropped' ? html` <span class="faint small">· vyřazený</span>` : p.run?.status === 'live' ? html` <span class="pill live">aréna ${p.run.arena}</span>` : ''}</div>
        ${p.run?.status === 'live' ? '' : html`<button class="btn sm ${p.status === 'dropped' ? '' : 'danger'}" data-drop="${p.id}" data-v="${p.status === 'dropped' ? 0 : 1}">${p.status === 'dropped' ? 'Vrátit' : 'Vyřadit'}</button>`}
      </div>`)}</div>` : ''}
      <p class="hint">Vyřazený hráč se přeskočí a nedostane umístění. Vrácený jde na konec fronty.</p>
    </div>`)
  }
  if (t.status === 'finished') sections.push(html`<div class="notice">Ripper je ukončený. <a href="#/t/${t.id}/results">Výsledky</a> · <a href="#/t/${t.id}/tv">TV</a></div>`)
  if (!['finished', 'canceled'].includes(t.status)) {
    sections.push(html`<details class="card" style="margin-top:24px"><summary style="cursor:pointer;font-weight:600">Zrušení</summary>
      <div class="row wrap" style="margin-top:12px">
        <button class="btn danger" data-act="cancel">Zrušit akci</button>
        ${t.status === 'registration' ? html`<button class="btn danger" data-act="delete">Smazat úplně</button>` : ''}
      </div></details>`)
  }
  if (t.status === 'canceled') sections.push(html`<div class="notice">Zrušeno.</div>`)
  mount(box, html`<div class="stack">${sections}</div>`)
  bindRegClose(box, t, reload)

  const act = (b, fn, okMsg) => busy(b, async () => { try { await fn(); if (okMsg) toast(okMsg, 'ok'); reload() } catch (e) { toast(errMsg(e), 'err') } })
  on(box, 'click', '[data-act=start]', async (e, b) => {
    if (!await confirmBox(`Spustit Ripper? ${plural(d.active.length, 'hráč', 'hráči', 'hráčů')} se náhodně seřadí do fronty k arénám.`, { ok: 'Spustit' })) return
    act(b, () => rpc('ripper_start', { p_tournament: t.id }), 'Ripper běží! Judge teď v BBXST vyberou arénu.')
  })
  on(box, 'click', '[data-act=finish]', async (e, b) => {
    if (!await confirmBox('Ukončit Ripper a vyhlásit pořadí? Otevři si TV – ukáže best rippera.', { ok: 'Vyhlásit' })) return
    act(b, () => rpc('ripper_finish', { p_tournament: t.id }), 'Vyhlášeno!')
  })
  on(box, 'click', '[data-drop]', (e, b) => act(b, () => rpc('ripper_drop', { p_tournament: t.id, p_reg: b.dataset.drop, p_drop: b.dataset.v === '1' })))
  on(box, 'click', '[data-act=walkin]', (e, b) => busy(b, () => walkinModal(d, reload)))
  on(box, 'click', '[data-act=cancel]', async () => {
    if (!await confirmBox('Opravdu zrušit? Hráči uvidí, že se nekoná.', { ok: 'Zrušit', danger: true })) return
    try { await rpc('cancel_tournament', { p_tournament: t.id }); toast('Zrušeno.', 'ok'); reload() } catch (e) { toast(errMsg(e), 'err') }
  })
  on(box, 'click', '[data-act=delete]', async () => {
    if (!await confirmBox('Smazat včetně všech přihlášek? Nejde to vrátit.', { ok: 'Smazat', danger: true })) return
    try { await q(sb.from('tournaments').delete().eq('id', t.id)); toast('Smazáno.', 'ok'); location.hash = '#/' } catch (e) { toast(errMsg(e), 'err') }
  })
}

async function walkinModal(d, reload) {
  const cat = d.ev.bey ? null : await loadParts()
  modal(html`
    <h2>Hráč bez telefonu</h2>
    <form class="stack" id="f-walk">
      <label class="f"><span>Nick</span><input class="input" name="nick" minlength="2" maxlength="24" required></label>
      ${d.ev.bey ? html`<p class="muted">Pálí beyem pořadatele: <b>${d.ev.bey}</b></p>` : deckEditor(null, 1)}
      ${d.t.status === 'show' ? html`<p class="hint">Zařadí se na konec fronty.</p>` : ''}
      <div class="row"><button type="button" class="btn grow" data-close>Zpět</button><button class="btn primary grow">Přidat</button></div>
    </form>`, {
    onMount: (b, close) => {
      const getDeck = d.ev.bey ? () => null : bindDeckEditor(b.querySelector('[data-deck]'), cat, { distinct: false, favorites: false })
      on(b, 'submit', '#f-walk', async (e, f) => {
        e.preventDefault()
        let deck
        try { deck = getDeck() } catch (err) { return toast(err.message, 'err') }
        await busy(f.querySelector('button.primary'), async () => {
          try { await rpc('ripper_add', { p_tournament: d.t.id, p_nick: formData(f).nick.trim(), p_deck: deck }); toast('Přidáno.', 'ok'); close(); reload() }
          catch (err) { toast(errMsg(err), 'err') }
        })
      })
    },
  })
}

// ────────────────────────────────────────────────────────────────
//  TV: arény + fronta + průběžné pořadí · vyhlášení best rippera
// ────────────────────────────────────────────────────────────────
export async function renderTV(main, [id]) {
  document.body.classList.add('tv')
  let d = await load(id)
  const clock = () => new Date().toLocaleTimeString('cs-CZ', { hour: '2-digit', minute: '2-digit' })

  const draw = () => {
    const { t, ev } = d
    let body, phase = 'Ripper'
    if (t.status === 'registration') {
      phase = 'Přihlašování'
      body = html`${regTv(t, d.active.length)}
        <div class="fx-tv-wait rp-tv-reg"><h2>Ripper brzy začne</h2>
        <p>${plural(ev.launches, 'odpal', 'odpaly', 'odpalů')} · ${SCORING[ev.scoring]} · ${LAUNCHER[ev.launcher] || ''}</p>
        ${ev.bey ? html`<p>Všichni pálí: <b>${ev.bey}</b></p>` : ''}</div>
        ${d.active.length ? html`<div class="reg-tv-names">${d.active.map(p => html`<span>${p.nick}</span>`)}</div>` : ''}`
    } else if (t.status === 'show') {
      phase = `Odpáleno ${d.done} z ${d.active.length}`
      body = html`<div class="rp-tv">
        <div class="rp-tv-arenas n${Math.min(d.arenas.length, 4)}">${d.arenas.map(a => html`<div class="rp-tv-arena ${a.p ? 'busy' : ''}">
          <div class="rp-tv-ano">Aréna ${a.no}</div>
          ${a.p ? html`<div class="rp-tv-nick">${a.p.nick}</div>
            ${a.p.bey && !ev.bey ? html`<div class="rp-tv-bey">${a.p.bey}</div>` : ''}
            ${attempts(a.p, ev, { big: true })}`
          : html`<div class="rp-tv-free">${d.queue[0] ? html`Na řadě: <b>${d.queue[0].nick}</b>` : 'volná'}</div>`}
        </div>`)}</div>
        <div class="rp-tv-side">
          <h3>Na řadě</h3>
          <ol class="rp-queue">${d.queue.slice(0, 6).map(p => html`<li><span class="ellipsis">${p.nick}</span></li>`)}</ol>
          ${d.queue.length > 6 ? html`<p class="faint">+ ${d.queue.length - 6} dalších</p>` : !d.queue.length ? html`<p class="faint">Fronta je prázdná</p>` : ''}
          <h3>Pořadí</h3>
          <ol class="rp-tv-rank">${d.ranked.slice(0, 8).map(p => html`<li><b class="num">${p.place}.</b><span class="ellipsis">${p.nick}</span><em class="num">${fmtRpm(score(p, ev))}</em></li>`)}</ol>
        </div></div>`
    } else if (t.status === 'finished') {
      phase = 'Vyhlášení'
      const w = d.ranked.filter(p => p.place === 1), rest = d.ranked.filter(p => p.place > 1).slice(0, 12)
      body = html`<div class="rp-tv-end">
        ${w.length ? html`<div class="rp-tv-win"><div class="rp-wlbl">Best ripper</div>
          <div class="rp-tv-wnick">${w.map(p => p.nick).join(' · ')}</div>
          <div class="rp-tv-wrpm num">${fmtRpm(score(w[0], ev))}<small>RPM</small></div>
          ${attempts(w[0], ev, { big: true })}</div>` : html`<div class="fx-tv-wait"><h2>Nikdo nepálil</h2></div>`}
        ${rest.length ? html`<ol class="rp-tv-rank big">${rest.map(p => html`<li><b class="num">${p.place}.</b><span class="ellipsis">${p.nick}</span><em class="num">${fmtRpm(score(p, ev))}</em></li>`)}</ol>` : ''}
      </div>`
    } else body = html`<div class="fx-tv-wait"><h2>Akce byla zrušena</h2></div>`

    mount(main, html`
      <div class="tv-head"><h1>${t.name}</h1><div class="r">${phase} · ${clock()}</div></div>
      ${body}
      <a class="btn sm tv-exit" href="#/t/${t.id}">Zavřít TV</a>`)
  }

  let alive = true
  async function reload() { if (!alive) return; try { const nd = await load(id); if (alive) { d = nd; draw() } } catch (e) { console.error(e) } }
  draw()
  const off = ripperChannel(id, reload, 8000)
  const clockTimer = setInterval(() => { const r = main.querySelector('.tv-head .r'); if (r) r.textContent = r.textContent.replace(/\d{1,2}:\d{2}$/, clock()) }, 15000)
  window.addEventListener('bbx:countdown-over', draw)
  return () => { alive = false; off(); clearInterval(clockTimer); window.removeEventListener('bbx:countdown-over', draw); document.body.classList.remove('tv') }
}
