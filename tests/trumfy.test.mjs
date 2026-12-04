// Integrační test 54-trumfy.sql: karty, zakládání, připojení, tahy, konec hry, vzdání, odveta, tajné balíčky, limit.
// Spuštění: node tests/trumfy.test.mjs  (po tests/reset_db.sh nebo tests/ui-up.sh)
import pg from 'pg'
import assert from 'node:assert/strict'

const db = new pg.Client({ host: '/tmp/pg', port: 5499, user: 'postgres', database: 'bbx' })
await db.connect()
let ok = 0
const step = (s) => { ok++; console.log('✓', s) }
const sfx = Math.random().toString(36).slice(2, 6)
async function as(user, sql, params = []) {
  await db.query('reset role')
  await db.query("select set_config('request.jwt.claims', $1, false)", [JSON.stringify(user ? { sub: user.id, role: 'authenticated', is_anonymous: !!user.anon } : { role: 'anon' })])
  await db.query(user ? 'set role authenticated' : 'set role anon')
  try { return (await db.query(sql, params)).rows } finally { await db.query('reset role'); await db.query("select set_config('request.jwt.claims', '', false)") }
}
async function fails(user, sql, params, re) {
  try { await as(user, sql, params) } catch (e) { if (re) assert.match(e.message, re); return }
  throw new Error('Mělo selhat: ' + sql)
}
async function newUser(nick, role = 'player', anon = false) {
  const [u] = (await db.query('insert into auth.users (is_anonymous) values ($1) returning id', [anon])).rows
  await db.query('update profiles set nick = $1, role = $2 where id = $3', [nick, role, u.id])
  return { id: u.id, nick, anon }
}
const st = async (u, id) => (await as(u, 'select trump_state($1) s', [id]))[0].s
const create = async (u) => (await as(u, 'select trump_create() id'))[0].id
const play = async (u, id, stat, round) => (await as(u, 'select trump_play($1, $2, $3) s', [id, stat, round]))[0].s
const STATS = ['attack', 'defense', 'stamina', 'dash', 'burst', 'weight']

const a = await newUser('TA' + sfx, 'admin'), b = await newUser('TB' + sfx, 'admin'), c = await newUser('TC' + sfx, 'superadmin')
const pl = await newUser('TP' + sfx), org = await newUser('TO' + sfx, 'organizer')
const host = await newUser('THost' + sfx, 'player', true)
await db.query('insert into push_subscriptions (endpoint, user_id, p256dh, auth) values ($1, $2, $3, $3), ($4, $5, $3, $3) on conflict do nothing',
  [`https://push.test/t-a-${sfx}`, a.id, 'x', `https://push.test/t-b-${sfx}`, b.id])

// ── karty ──
const cards = await as(null, 'select * from trump_cards where active order by id')
assert.equal(cards.length, 30)
assert.deepEqual(cards.find(x => x.name === 'Dran Sword 3-60F') && [cards[0].attack, cards[0].defense, cards[0].stamina, cards[0].dash, cards[0].burst, Number(cards[0].weight)], [110, 49, 36, 35, 80, 43.1])
await fails(a, `update trump_cards set attack = 999 where id = 1`, [], /permission denied/)
step('30 karet čte každý, měnit je nejde')

// ── zakládání ──
await fails(host, 'select trump_create()', [], /účtem/)
await fails(pl, 'select trump_create()', [], /jen pro adminy/)
await fails(org, 'select trump_create()', [], /jen pro adminy/)
await fails(null, 'select trump_create()', [], /permission denied/)
const g1 = await create(a)
let s = await st(a, g1)
assert.equal(s.status, 'open'); assert.equal(s.me, 1); assert.equal(s.p2, null); assert.equal(s.card, null)
let lobby = (await as(b, 'select trump_lobby() l'))[0].l
assert.ok(lobby.open.some(x => x.id === g1 && x.host === a.nick), 'čekající hra je vidět ostatním')
assert.deepEqual((await as(pl, 'select trump_lobby() l'))[0].l.open, [], 'hráč (ne admin) přehled nevidí')
await fails(pl, 'select trump_join($1)', [g1], /jen pro adminy/)
assert.ok(!(await as(a, 'select trump_lobby() l'))[0].l.open.some(x => x.id === g1), 'vlastní čekající hra není mezi cizími')
assert.equal((await st(null, g1)).status, 'open', 'stav pozvánky přečte i nepřihlášený')
step('hru zakládá jen admin s účtem (55), čekající hra je v přehledu ostatních adminů')

// ── připojení ──
await fails(host, 'select trump_join($1)', [g1], /účtem/)
s = (await as(b, 'select trump_join($1) s', [g1]))[0].s
assert.equal(s.status, 'active'); assert.equal(s.me, 2); assert.equal(s.n1, 15); assert.equal(s.n2, 15); assert.equal(s.pot, 0)
assert.ok([1, 2].includes(s.turn)); assert.equal(s.round, 1); assert.ok(s.card?.name)
await fails(c, 'select trump_join($1)', [g1], /někdo jiný/)
assert.equal((await as(a, 'select trump_join($1) s', [g1]))[0].s.me, 1, 'vlastní hra = jen stav')
const push = (await db.query('select title, body, url from push_outbox where url = $1', ['#/trumfy/' + g1])).rows
assert.equal(push.length, 1); assert.match(push[0].body, new RegExp(b.nick + ' přijal'))
step('soupeř se připojí, rozdá se 15 + 15, zakladatel dostane push, třetí se nepřipojí')

// ── tajné balíčky ──
await fails(a, 'select deck2 from trump_games where id = $1', [g1], /permission denied/)
const sa = await st(a, g1), sb = await st(b, g1), sc = await st(c, g1)
assert.notEqual(sa.card.id, sb.card.id); assert.equal(sc.me, 0); assert.equal(sc.card, null, 'divák vrchní kartu nevidí')
const raw = (await db.query('select deck1, deck2 from trump_games where id = $1', [g1])).rows[0]
assert.equal(sa.card.id, raw.deck1[0]); assert.equal(sb.card.id, raw.deck2[0])
assert.equal(new Set([...raw.deck1, ...raw.deck2]).size, 30, 'každá karta jednou')
step('každý vidí jen svou vrchní kartu, balíčky nejdou přečíst přímo')

// ── tah ──
const onTurn = (x) => (x.turn === 1 ? a : b), offTurn = (x) => (x.turn === 1 ? b : a)
s = await st(a, g1)
await fails(offTurn(s), 'select trump_play($1, $2, $3)', [g1, 'attack', s.round], /soupeř/)
await fails(onTurn(s), 'select trump_play($1, $2, $3)', [g1, 'speed', s.round], /Neznámý/)
await fails(c, 'select trump_play($1, $2, $3)', [g1, 'attack', s.round], /není tvoje/)
const before = (await db.query('select deck1, deck2 from trump_games where id = $1', [g1])).rows[0]
const v = (id, k) => Number(cards.find(x => x.id === id)[k])
const r1 = s.round
s = await play(onTurn(s), g1, 'stamina', r1)
const exp = Math.sign(v(before.deck1[0], 'stamina') - v(before.deck2[0], 'stamina'))
assert.equal(s.last.win, exp === 1 ? 1 : exp === -1 ? 2 : 0)
assert.equal(s.last.stat, 'stamina'); assert.equal(s.last.card1.id, before.deck1[0]); assert.equal(s.last.card2.id, before.deck2[0])
assert.equal(s.round, r1 + 1); assert.equal(s.n1 + s.n2 + s.pot, 30)
if (s.last.win) { assert.equal(s.turn, s.last.win); assert.equal(s.last.win === 1 ? s.n1 : s.n2, 16) }
else assert.equal(s.pot, 2)
const again = await play(onTurn(await st(a, g1)), g1, 'stamina', r1)
assert.equal(again.round, r1 + 1, 'stejné kolo podruhé nic neudělá')
step('tah: jen hráč na tahu, vyšší hodnota bere obě karty, shoda do banku, dvojí odeslání se nezapočítá')

// ── dohrát ──
let guard = 0
while ((s = await st(a, g1)).status === 'active' && guard++ < 200) {
  const stat = STATS[guard % STATS.length]
  s = await play(onTurn(s), g1, stat, s.round)
  assert.equal(s.n1 + s.n2 + s.pot, 30, 'karty se neztrácejí')
}
assert.equal(s.status, 'done'); assert.ok(['cards', 'rounds'].includes(s.ended))
if (s.ended === 'cards') assert.equal(s.winner, s.n1 === 0 ? 2 : 1)
assert.equal(s.card, null)
assert.equal((await play(a, g1, 'attack', s.round)).round, s.round, 'po konci se už nehraje')
step(`hra dojde do konce (${s.ended === 'cards' ? 'soupeř bez karet' : 'limit kol'}, kolo ${s.round}), vítěz sedí`)

// ── odveta ──
const g2 = (await as(b, 'select trump_rematch($1) id', [g1]))[0].id
assert.equal((await as(a, 'select trump_rematch($1) id', [g1]))[0].id, g2, 'druhá odveta vrátí stejnou hru')
assert.equal((await st(a, g1)).next, g2)
s = await st(a, g2)
assert.equal(s.status, 'active'); assert.equal(s.me, 2); assert.equal(s.n1, 15)
await fails(c, 'select trump_rematch($1)', [g1], /není tvoje/)
step('odveta: nová rozdaná hra, druhý hráč ji najde přes „next“')

// ── vzdání a zrušení ──
s = await st(a, g2)
s = (await as(a, 'select trump_leave($1) s', [g2]))[0].s
assert.equal(s.status, 'done'); assert.equal(s.ended, 'resign'); assert.equal(s.winner, 1, 'vyhrává soupeř (zakladatel odvety)')
assert.equal((await db.query('select count(*)::int n from push_outbox where url = $1', ['#/trumfy/' + g2])).rows[0].n, 2, 'push o odvetě a o vzdání')
const g3 = await create(c)
const g4 = await create(c)
assert.equal((await st(c, g3)).status, 'canceled', 'nová hra zruší starší čekající')
s = (await as(c, 'select trump_leave($1) s', [g4]))[0].s
assert.equal(s.status, 'canceled')
await fails(c, 'select trump_join($1)', [g1], /někdo jiný/)
lobby = (await as(a, 'select trump_lobby() l'))[0].l
assert.ok(lobby.mine.some(x => x.id === g1 && x.status === 'done'))
assert.equal(lobby.stats.played, 2)
step('vzdání = výhra soupeře, čekající hru jde zrušit, přehled ukazuje moje hry a bilanci')

// ── limit nových her (53) ──
await db.query("set bbx.rate_off = 'off'")
// limit 6 / min platí jen pro hráče pod organizátorem – teď hrají jen admini (55), ti limit nemají
for (let i = 0; i < 7; i++) await create(b)
await db.query("set bbx.rate_off = 'on'")
step('limit nových her se adminů netýká (po otevření všem: 6 / min)')

console.log(`\n${ok} kroků prošlo`)
await db.end()
