// ════════════════════════════════════════════════════════════════
//  Odpočet do konce registrace (48): pruh v záhlaví akce, karta v Řízení, velký odpočet na TV
//  tournaments.reg_close_at: null = otevřeno, v budoucnu = odpočet, v minulosti = zamčeno
// ════════════════════════════════════════════════════════════════
import { rpc, errMsg } from './supa.js'
import { html, on, toast, busy, confirmBox, plural, pauseLeft, fmtLeft, fmtTime, qrSvg } from './ui.js'

// odpočet má smysl jen v registraci (komunitní trénink se nezamyká)
const closeAt = (t) => t && t.status === 'registration' && t.event_type !== 'community' ? t.reg_close_at : null
export const regLocked = (t) => !!closeAt(t) && pauseLeft(t.reg_close_at) <= 0
export const regTicking = (t) => !!closeAt(t) && pauseLeft(t.reg_close_at) > 0

// pruh pod záhlavím akce
export const regBanner = (t) => regTicking(t)
  ? html`<div class="reg-banner" data-countdown-box role="status">
      <span class="pb-ico" aria-hidden="true">⏳</span>
      <span class="pb-txt"><b>Registrace se uzavře za</b><small>v ${fmtTime(t.reg_close_at)} – pak se přihlásit ani měnit beyblady nepůjde</small></span>
      <span class="pb-time num" data-countdown="${t.reg_close_at}">${fmtLeft(t.reg_close_at)}</span></div>`
  : regLocked(t)
    ? html`<div class="reg-banner locked" role="status"><span class="pb-ico" aria-hidden="true">🔒</span>
        <span class="pb-txt"><b>Registrace je uzavřená</b><small>Pořadatel přihlášky zamkl.</small></span></div>`
    : ''

// hláška místo přihlášky
export const regLockedNotice = () => html`<div class="notice">Přihlásit se už nejde. Když potřebuješ, ozvi se pořadateli na místě – hráče může přidat sám.</div>`

// velký blok na TV (registrace): odpočet / zamčeno / otevřeno + QR na přihlášku
export function regTv(t, count) {
  const url = `${location.origin}${location.pathname}#/t/${t.id}`
  const n = plural(count, 'přihlášený hráč', 'přihlášení hráči', 'přihlášených hráčů')
  if (regLocked(t)) return html`<div class="reg-tv locked"><div class="reg-tv-main">
      <div class="reg-tv-lbl">Registrace</div><div class="reg-tv-time">🔒 UZAVŘENÁ</div><div class="reg-tv-sub">${n}</div></div></div>`
  return html`<div class="reg-tv ${regTicking(t) ? 'ticking' : ''}" data-countdown-box><div class="reg-tv-main">
      ${regTicking(t)
        ? html`<div class="reg-tv-lbl">Registrace končí za</div><div class="reg-tv-time num" data-countdown="${t.reg_close_at}">${fmtLeft(t.reg_close_at)}</div>`
        : html`<div class="reg-tv-lbl">Registrace</div><div class="reg-tv-time">OTEVŘENÁ</div>`}
      <div class="reg-tv-sub">${n}</div></div>
    <div class="reg-tv-qr"><div class="reg-tv-qrbox" aria-label="QR kód na přihlášku">${qrSvg(url)}</div><span>Přihlas se</span></div></div>`
}

// karta v Řízení
export function regCloseCard(t) {
  if (t.status !== 'registration' || t.event_type === 'community') return ''
  const presets = [5, 10, 15, 30, 60]
  const form = (label) => html`<div class="row wrap" style="align-items:center;gap:8px">
      ${presets.map(m => html`<button type="button" class="btn sm ghost" data-rc-pre="${m}">${m} min</button>`)}</div>
    <div class="row wrap" style="align-items:center">
      <label class="row" style="gap:8px;align-items:center"><input class="input" type="number" id="rc-min" min="1" max="1440" value="15" style="width:90px" aria-label="Počet minut do uzavření"> minut</label>
      <button class="btn primary" data-rc="start">${label}</button></div>`
  if (regTicking(t)) return html`<div class="card stack rc-card on" data-countdown-box>
      <h3>Uzávěrka registrace</h3>
      <p class="muted">Registrace se zamkne za <b class="num" data-countdown="${t.reg_close_at}">${fmtLeft(t.reg_close_at)}</b> (v ${fmtTime(t.reg_close_at)}). Odpočet vidí hráči u akce i na TV.</p>
      <div class="row wrap">
        <button class="btn" data-rc-add="5">+5 min</button>
        <button class="btn" data-rc-add="15">+15 min</button>
        <button class="btn danger" data-rc="now">🔒 Zamknout hned</button>
        <button class="btn" data-rc="open">Zrušit odpočet</button></div></div>`
  if (regLocked(t)) return html`<div class="card stack rc-card locked">
      <h3>Uzávěrka registrace</h3>
      <p class="muted">🔒 Registrace je zamčená (od ${fmtTime(t.reg_close_at)}). Hráči se nepřihlásí ani nezmění beyblady, odhlásit se můžou. Hráče bez telefonu přidáš dál.</p>
      <div class="row wrap"><button class="btn primary" data-rc="open">🔓 Odemknout</button></div>
      <p class="hint">Nebo odemkni s novým odpočtem:</p>
      ${form('Odemknout na odpočet')}</div>`
  return html`<div class="card stack rc-card">
      <h3>Uzávěrka registrace</h3>
      <p class="muted">Spusť odpočet – hráči ho uvidí u akce a velký na TV. Po vypršení se přihlášky zamknou, odemknout je jde kdykoli.</p>
      ${form('⏳ Spustit odpočet')}
      <div class="row wrap"><button class="btn danger" data-rc="now">🔒 Zamknout hned</button></div></div>`
}

export function bindRegClose(box, t, reload) {
  const set = (b, min, msg) => busy(b, async () => {
    try { await rpc('reg_close_set', { p_tournament: t.id, p_minutes: min }); toast(msg, 'ok'); reload() }
    catch (e) { toast(errMsg(e), 'err') }
  })
  on(box, 'click', '[data-rc-pre]', (e, b) => { const i = box.querySelector('#rc-min'); if (i) i.value = b.dataset.rcPre })
  on(box, 'click', '[data-rc=start]', (e, b) => {
    const min = Math.round(Number(box.querySelector('#rc-min')?.value))
    if (!(min >= 1 && min <= 1440)) return toast('Zadej 1 až 1440 minut.', 'err')
    set(b, min, `Registrace se zamkne za ${min} min.`)
  })
  on(box, 'click', '[data-rc-add]', (e, b) => set(b, Math.min(1440, Math.ceil(pauseLeft(t.reg_close_at) / 60000) + Number(b.dataset.rcAdd)), 'Odpočet prodloužen.'))
  on(box, 'click', '[data-rc=now]', async (e, b) => {
    if (!await confirmBox('Zamknout registraci hned? Hráči se už nepřihlásí ani nezmění beyblady.', { ok: 'Zamknout' })) return
    set(b, 0, 'Registrace je zamčená.')
  })
  on(box, 'click', '[data-rc=open]', (e, b) => set(b, null, regLocked(t) ? 'Registrace je zase otevřená.' : 'Odpočet zrušen.'))
}
