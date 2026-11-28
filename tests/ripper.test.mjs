// Integrační test Ripperu (47-ripper.sql): založení, přihlášky (vlastní bey / bey pořadatele), start,
// fronta k arénám, odpaly CLEAN / WARNING (3× = ztracený pokus), zpět, přeskočení, převzetí arény,
// vyhlášení a pořadí (best / sum), push „jdi k aréně“, Ripper stats (iron_arms, gentle, tornado).
// Spuštění: node tests/ripper.test.mjs  (po tests/reset_db.sh nebo tests/ui-up.sh)
import pg from 'pg'
import assert from 'node:assert/strict'

const db = new pg.Client({ host: '/tmp/pg', port: 5499, user: 'postgres', database: 'bbx' })
await db.connect()
let ok = 0
const step = (s) => { ok++; console.log('✓', s) }
const sfx = Math.random().toString(36).slice(2, 6)

async function as(user, sql, params = []) {
  await db.query('reset role')
  if (user) {
    await db.query("select set_config('request.jwt.claims', $1, false)",
      [JSON.stringify({ sub: user.id, role: 'authenticated', is_anonymous: !!user.anon })])
    await db.query('set role authenticated')
  } else {
    await db.query("select set_config('request.jwt.claims', '', false)")
    await db.query('set role anon')
  }
  try { return (await db.query(sql, params)).rows } finally { await db.query('reset role') }
}
const sys = async (sql, params = []) => { await db.query('reset role'); await db.query("select set_config('request.jwt.claims', '', false)"); return (await db.query(sql, params)).rows }
async function fails(user, sql, params, re) {
  try { await as(user, sql, params) } catch (e) { if (re) assert.match(e.message, re); return e.message }
  throw new Error('Mělo selhat: ' + sql)
}
async function newUser(nick, role = null, anon = false) {
  const [u] = await sys('insert into auth.users (is_anonymous) values ($1) returning id', [anon])
  const user = { id: u.id, anon, nick }
  if (nick && !anon) await as(user, 'update profiles set nick = $1 where id = auth.uid()', [nick])
  if (role) await sys('update profiles set role = $1 where id = $2', [role, u.id])
  return user
}
const st = async (user, t) => (await as(user, 'select ripper_state($1) as s', [t]))[0].s
const call = async (user, t, a) => (await as(user, 'select ripper_call($1, $2) as r', [t, a]))[0].r
const shot = async (user, run, kind, rpm = null, l = 'winder') => (await as(user, 'select ripper_shot($1, $2, $3, gen_random_uuid(), $4) as r', [run, kind, rpm, l]))[0].r

const BEY = [{ type: 'bx', blade: 'Dran Sword', ratchet: '3-60', bit: 'Flat' }]
const BEY2 = [{ type: 'bx', blade: 'Hells Scythe', ratchet: '4-60', bit: 'Taper' }]

const org = await newUser('ROrg' + sfx, 'organizer')
const judge = await newUser('RJudge' + sfx, 'judge')
const judge2 = await newUser('RJudge2' + sfx, 'judge')
const P = []
for (let i = 0; i < 4; i++) P.push(await newUser(`Rip${i}${sfx}`))
const guest = await newUser(null, null, true)

// ── založení ───────────────────────────────────────────────────────
const [t] = await as(org, `insert into tournaments (kind, event_type, name, swiss_rounds, top_cut, arena_count, ripper_launches, starts_at)
                           values ('event', 'ripper', 'Ripper ${sfx}', 1, 0, 2, 3, now()) returning *`)
assert.equal(t.ripper_launches, 3); assert.equal(t.ripper_scoring, 'best'); assert.equal(t.ripper_bey, null); assert.equal(t.ripper_launcher, 'both')
await fails(org, `update tournaments set ripper_launcher = 'hand' where id = $1`, [t.id], /t_ripper_chk/)
await fails(org, `update tournaments set ripper_scoring = 'max' where id = $1`, [t.id], /t_ripper_chk/)
await fails(org, `update tournaments set status = 'show' where id = $1`, [t.id], /ovládání/)
step('organizátor založí Ripper (3 odpaly, nejsilnější odpal, 2 arény)')

// ── přihlášky: vlastní bey ─────────────────────────────────────────
await fails(P[0], `insert into registrations (tournament_id, nick, deck) values ($1, 'x', $2)`, [t.id, JSON.stringify([])], /Vyber beyblade/)
await fails(P[0], `insert into registrations (tournament_id, nick, deck) values ($1, 'x', $2)`, [t.id, JSON.stringify([...BEY, ...BEY2])], /Vyber beyblade/)
const R = []
for (const p of P) R.push((await as(p, `insert into registrations (tournament_id, nick, deck) values ($1, $2, $3) returning id`, [t.id, p.nick, JSON.stringify(BEY)]))[0])
assert.match((await as(P[0], 'select bey1 from my_registration($1)', [t.id]))[0].bey1, /Dran Sword 3-60F/)
const [g] = await as(guest, `insert into registrations (tournament_id, nick, deck) values ($1, 'Host${sfx}', $2) returning id`, [t.id, JSON.stringify(BEY2)])
R.push(g)
// přepnout na bey pořadatele s přihlášenými nejde
await fails(org, `update tournaments set ripper_deck = $2 where id = $1`, [t.id, JSON.stringify(BEY2)], /jen dokud se nikdo nepřihlásil/)
step('hráči i host se přihlásí s jedním vlastním beyem (0 / 2 beye nejde)')

// ── bey pořadatele ─────────────────────────────────────────────────
const [t2] = await as(org, `insert into tournaments (kind, event_type, name, swiss_rounds, top_cut, ripper_deck, ripper_scoring)
                            values ('event', 'ripper', 'Ripper B ${sfx}', 1, 0, $1, 'sum') returning *`, [JSON.stringify(BEY)])
assert.match(t2.ripper_bey, /Dran Sword 3-60F/)
await as(P[0], `insert into registrations (tournament_id, nick, deck) values ($1, $2, $3) returning id`, [t2.id, P[0].nick, JSON.stringify(BEY2)])
const [rb] = await sys('select bey1, deck from registrations where tournament_id = $1', [t2.id])
assert.match(rb.bey1, /Dran Sword/); assert.equal(rb.deck, null)
await as(org, `update tournaments set ripper_deck = $2 where id = $1`, [t2.id, JSON.stringify(BEY2)])
assert.match((await sys('select bey1 from registrations where tournament_id = $1', [t2.id]))[0].bey1, /Hells Scythe/)
step('bey pořadatele: přihláška bez decku, změna beye se propíše přihlášeným')

// ── start ──────────────────────────────────────────────────────────
await fails(P[0], 'select ripper_start($1)', [t.id], /nemůžeš řídit/)
await fails(judge, 'select ripper_call($1, 1)', [t.id], /nezačal/)
await as(org, 'select ripper_start($1)', [t.id])
let s = await st(null, t.id)
assert.equal(s.event.status, 'show'); assert.equal(s.queue.length, 5)
assert.deepEqual(s.players.map(p => p.seed).sort(), [1, 2, 3, 4, 5])
await fails(P[0], `update registrations set deck = $2 where id = $1`, [R[0].id, JSON.stringify(BEY2)], /uzavřená/)
await fails(org, `update tournaments set ripper_launches = 5 where id = $1`, [t.id], /Po startu/)
step('start náhodně seřadí 5 hráčů, přihlášky i nastavení se zamknou; stav čte i anonym')

// ── fronta k arénám + push ─────────────────────────────────────────
const order = s.queue
const users = new Map(s.players.map(p => [p.id, p.user_id]))
const userOf = (id) => users.get(id)
for (const p of P) await sys(`insert into push_subscriptions (endpoint, user_id, p256dh, auth) values ($1, $2, 'k', 'a')`, ['https://push/' + p.id, p.id])
await fails(P[0], 'select ripper_call($1, 1)', [t.id], /jen judge/)
await fails(judge, 'select ripper_call($1, 3)', [t.id], /neexistuje/)
const run1 = await call(judge, t.id, 1)
assert.equal(run1.reg_id, order[0]); assert.equal(run1.arena, 1); assert.equal(run1.done, 0); assert.equal(run1.launches, 3)
const pushed = await sys(`select * from push_outbox where tag = $1`, ['rp-' + run1.id])
if (P.some(p => p.id === userOf(order[0]))) { assert.equal(pushed.length, 1); assert.match(pushed[0].body, /aréně 1/) }
const run2 = await call(judge2, t.id, 2)
assert.equal(run2.reg_id, order[1])
// stejné volání znovu = ta samá návštěva
assert.equal((await call(judge, t.id, 1)).id, run1.id)
await fails(judge, 'select ripper_call($1, 2)', [t.id], /máš rozpracovaného/)
step('judge si vezme arénu → další z fronty (push „jdi k aréně 1“), druhý judge druhou arénu')

// ── odpaly ─────────────────────────────────────────────────────────
await fails(judge2, 'select ripper_shot($1, $2, $3, null)', [run1.id, 'clean', 8000], /judguje někdo jiný/)
await fails(guest, 'select ripper_shot($1, $2, $3, null)', [run1.id, 'clean', 8000], /judguje někdo jiný/)
await fails(judge, 'select ripper_shot($1, $2, $3, null)', [run1.id, 'clean', 50], /Neplatná/)
await fails(judge, 'select ripper_shot($1, $2, $3, null)', [run1.id, 'clean', 8000], /winder \/ string/)
let r = await shot(judge, run1.id, 'clean', 8123, 'string')
assert.equal(r.shots[0].launcher, 'string'); assert.equal(r.launcher, 'both')
assert.equal(r.done, 1); assert.equal(r.warns, 0)
r = await shot(judge, run1.id, 'warn'); r = await shot(judge, run1.id, 'warn')
assert.equal(r.done, 1); assert.equal(r.warns, 2)
r = await shot(judge, run1.id, 'warn')
assert.equal(r.done, 2); assert.equal(r.warns, 0)
assert.deepEqual(r.shots.filter(x => x.kind !== 'warn').map(x => [x.attempt, x.kind]), [[1, 'clean'], [2, 'lost']])
// zpět vrátí ztracený pokus i s posledním warningem
r = await (async () => (await as(judge, 'select ripper_undo($1) as r', [run1.id]))[0].r)()
assert.equal(r.done, 1); assert.equal(r.warns, 2)
r = await shot(judge, run1.id, 'clean', 9100)
await fails(judge, 'select ripper_finish_run($1)', [run1.id], /2 z 3/)
// idempotence (offline fronta): stejný client_id se nezapíše dvakrát
const cid = '11111111-2222-3333-4444-' + (Date.now() % 1e12).toString().padStart(12, '0')
await as(judge, 'select ripper_shot($1, $2, $3, $4, $5)', [run1.id, 'clean', 14200, cid, 'winder'])
r = (await as(judge, 'select ripper_shot($1, $2, $3, $4, $5) as r', [run1.id, 'clean', 14200, cid, 'winder']))[0].r
assert.equal(r.done, 3)
await fails(judge, 'select ripper_shot($1, $2, $3, null, $4)', [run1.id, 'clean', 7000, 'winder'], /Všechny pokusy/)
s = await st(null, t.id)
let p0 = s.players.find(p => p.id === order[0])
assert.equal(p0.best, 14200); assert.equal(p0.attempts, 3); assert.equal(p0.run.arena, 1); assert.equal(p0.warns, 2)
const fin = (await as(judge, 'select ripper_finish_run($1) as r', [run1.id]))[0].r
assert.equal(fin.next.reg_id, order[2])
step('odpalovač u „winder i string“ povinný; CLEAN zapíše RPM, 3× WARNING = ztracený pokus, ZPĚT ho vrátí, odeslání až po 3 pokusech, odpal se nezapíše dvakrát')

// ── převzetí arény a přeskočení ────────────────────────────────────
const run2b = await call(judge, t.id, 2)          // judge převezme arénu 2 (judge2 má vybitý telefon)
assert.equal(run2b.id, run2.id); assert.equal(run2b.judge_nick, judge.nick)
await fails(judge2, 'select ripper_shot($1, $2, $3, null)', [run2.id, 'clean', 7000], /judguje někdo jiný/)
await as(judge, 'select ripper_skip($1)', [run2.id])           // hráč nepřišel → konec fronty
s = await st(null, t.id)
assert.equal(s.queue[s.queue.length - 1], order[1])
const run3 = await call(judge, t.id, 2)
assert.equal(run3.reg_id, order[2])
await shot(judge, run3.id, 'clean', 7000)
await fails(judge, 'select ripper_skip($1)', [run3.id], /už má odpaly/)
for (const v of [7100, 7200]) await shot(judge, run3.id, 'clean', v)
await as(judge, 'select ripper_finish_run($1)', [run3.id])
step('jiný judge převezme arénu, nepřítomný hráč jde na konec fronty (s odpaly přeskočit nejde)')

// ── hráč přidaný během akce, vyřazení ──────────────────────────────
await fails(org, 'select ripper_add($1, $2, null)', [t.id, 'Pozde' + sfx], /Vyber beyblade/)
const late = (await as(org, 'select ripper_add($1, $2, $3) as id', [t.id, 'Pozde' + sfx, JSON.stringify(BEY)]))[0].id
s = await st(null, t.id)
assert.equal(s.queue[s.queue.length - 1], late)
await as(org, 'select ripper_drop($1, $2, true)', [t.id, late])
s = await st(null, t.id)
assert.ok(!s.queue.includes(late))
step('organizátor přidá hráče bez telefonu i během akce (na konec fronty) a vyřadí ho')

// ── zbytek, vyhlášení ──────────────────────────────────────────────
const live = await call(judge, t.id, 1)
await fails(org, 'select ripper_finish($1)', [t.id], /U arény 1 se ještě pálí/)
const vals = { [order[3]]: [14500, 6000, 6100], [order[4]]: [9000, 9100, 9200], [order[1]]: [14200, 9100, 100] }
let cur = live
while (cur) {
  for (const v of vals[cur.reg_id]) await shot(judge, cur.id, 'clean', v)
  await as(judge, 'select ripper_finish_run($1)', [cur.id])
  cur = await call(judge, t.id, 1)
}
await as(org, 'select ripper_finish($1)', [t.id])
s = await st(null, t.id)
assert.equal(s.event.status, 'finished')
const place = (id) => s.players.find(p => p.id === id).place
// best: 14500 > 14200/9100/8123 (order0) vs 14200/9100/100 (order1) → order0 před order1 (8123 > 100)
assert.equal(place(order[3]), 1); assert.equal(place(order[0]), 2); assert.equal(place(order[1]), 3)
assert.equal(place(order[4]), 4); assert.equal(place(order[2]), 5)
assert.equal(place(late), null)
const fp = await sys('select final_place from registrations where id = $1', [order[3]])
assert.equal(fp[0].final_place, 1)
step('vyhlášení až bez rozpracovaných; pořadí podle nejsilnějšího odpalu, shoda → druhý nejlepší')

// ── součet ─────────────────────────────────────────────────────────
const [t3] = await as(org, `insert into tournaments (kind, event_type, name, swiss_rounds, top_cut, ripper_launches, ripper_scoring, arena_count)
                            values ('event', 'ripper', 'Ripper S ${sfx}', 1, 0, 2, 'sum', 1) returning *`)
await as(org, `update tournaments set ripper_launcher = 'winder' where id = $1`, [t3.id])
const ra = (await as(P[0], `insert into registrations (tournament_id, nick, deck) values ($1, $2, $3) returning id`, [t3.id, P[0].nick, JSON.stringify(BEY)]))[0].id
const rb2 = (await as(P[1], `insert into registrations (tournament_id, nick, deck) values ($1, $2, $3) returning id`, [t3.id, P[1].nick, JSON.stringify(BEY)]))[0].id
await as(org, 'select ripper_start($1)', [t3.id])
const sums = { [ra]: [12000, 5000], [rb2]: [9000, 9000] }
cur = await call(judge, t3.id, 1)
while (cur) { for (const v of sums[cur.reg_id]) await shot(judge, cur.id, 'clean', v, null); await as(judge, 'select ripper_finish_run($1)', [cur.id]); cur = await call(judge, t3.id, 1) }
assert.equal((await sys(`select count(*)::int as n from ripper_shots where tournament_id = $1 and launcher = 'winder'`, [t3.id]))[0].n, 4)
await as(org, 'select ripper_finish($1)', [t3.id])
s = await st(null, t3.id)
assert.equal(s.players.find(p => p.id === rb2).place, 1); assert.equal(s.players.find(p => p.id === ra).place, 2)
step('bodování součtem: 18 000 porazí 17 000; akce jen na winderu doplní odpalovač sama')

// ── Ripper stats ───────────────────────────────────────────────────
const lad = (await as(P[0], 'select stats_ladder(null, null, null, 10) as l'))[0].l
const iron = lad.counters.iron_arms, gentle = lad.counters.gentle, torn = lad.counters.tornado
assert.ok(iron && gentle && torn, JSON.stringify(Object.keys(lad.counters)))
// hodnoty našich hráčů (DB může mít data z dřívějších běhů → hledej podle uživatele)
const vOf = (list, uid) => list.find(x => x.user === uid)?.value
const u3 = userOf(order[3])
if (P.some(p => p.id === u3)) assert.equal(vOf(iron, u3), 14500)
assert.ok(iron[0].value >= 14500)
// Gentle vede nejnižší hodnota
assert.ok(gentle.every((x, i) => i === 0 || x.value >= gentle[i - 1].value), JSON.stringify(gentle))
assert.ok(torn.every((x, i) => x.value >= 1 && (i === 0 || x.value <= torn[i - 1].value)))
if (P.some(p => p.id === u3)) assert.ok(vOf(torn, u3) >= 1)
const mine = (await as(P[0], 'select player_stat_ranks($1, null) as r', [P[0].id]))[0].r
assert.ok(mine.values.iron_arms.value >= 12000)
// s filtrem ligy se Ripper nepočítá
const lg = (await as(P[0], 'select stats_ladder(null, null, gen_random_uuid(), 10) as l'))[0].l
assert.equal(lg.counters.iron_arms, undefined)
assert.ok((await as(null, 'select stat_seasons() as s'))[0].s.includes(new Date().getFullYear()))
step('stats: Iron arms (nejsilnější), Gentle (nejslabší vede), Tornado summoner (≥ 14 000), bez ligy jen turnaje')

// ── zápis jen přes RPC ─────────────────────────────────────────────
await fails(judge, `insert into ripper_shots (run_id, tournament_id, reg_id, attempt, kind, rpm) values ($1, $2, $3, 1, 'clean', 20000)`, [run1.id, t.id, order[0]], /permission/)
await fails(judge, `update ripper_runs set status = 'live' where id = $1`, [run1.id], /permission/)
assert.ok((await as(null, 'select count(*)::int as n from ripper_shots where tournament_id = $1', [t.id]))[0].n > 0)
step('tabulky jde jen číst (i anonym kvůli TV), zapisuje se jen přes RPC')

console.log(`\nRipper: ${ok} kroků prošlo`)
await db.end()
