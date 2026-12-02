// Integrační test 53-rate-limits.sql: limity opakovaných akcí.
// Spuštění: node tests/rate.test.mjs  (po tests/reset_db.sh nebo tests/ui-up.sh – limity si zapne jen v tomhle spojení)
import pg from 'pg'
import assert from 'node:assert/strict'

const db = new pg.Client({ host: '/tmp/pg', port: 5499, user: 'postgres', database: 'bbx' })
await db.connect()
await db.query("set bbx.rate_off = 'off'")
let ok = 0
const step = (s) => { ok++; console.log('✓', s) }
const sfx = Math.random().toString(36).slice(2, 6)

async function as(user, sql, params = []) {
  await db.query('reset role')
  await db.query("select set_config('request.jwt.claims', $1, false)",
    [user ? JSON.stringify({ sub: user.id, role: 'authenticated', is_anonymous: !!user.anon }) : ''])
  await db.query(user ? 'set role authenticated' : 'set role anon')
  try { return (await db.query(sql, params)).rows } finally { await db.query('reset role') }
}
async function fails(user, sql, params, re) {
  try { await as(user, sql, params) } catch (e) { if (re) assert.match(e.message, re); return e.message }
  throw new Error('Mělo selhat: ' + sql)
}
async function newUser(nick, role = null, anon = false) {
  const [u] = (await db.query('insert into auth.users (is_anonymous) values ($1) returning id', [anon])).rows
  const user = { id: u.id, nick, anon }
  await db.query('update profiles set nick = $1 where id = $2', [nick, u.id])
  if (role) await db.query('update profiles set role = $1 where id = $2', [role, u.id])
  return user
}
const one = async (user, fn, args = []) => (await as(user, `select ${fn}(${args.map((_, i) => '$' + (i + 1)).join(',')}) as r`, args))[0].r
// „posune čas“: záznamy počítadla (a zpráv) o N sekund do minulosti
const age = (u, secs) => db.query(`update rate_log set at = at - make_interval(secs => $2) where user_id = $1`, [u.id, secs])

const S = await newUser('RSup' + sfx, 'superadmin')
const O = await newUser('ROrg' + sfx, 'organizer')
const A = await newUser('RPl' + sfx)
const B = await newUser('RPm' + sfx)
const H = await newUser(null, null, true)

// ── přihlášky: 1 / 30 s, 10 denně, organizátor bez limitu, reset hlavním adminem ──
const [t1] = await as(O, `insert into tournaments (name, kind, event_type) values ($1, 'event', 'other') returning id`, ['Limity ' + sfx])
const [t2] = await as(O, `insert into tournaments (name, kind, event_type) values ($1, 'event', 'other') returning id`, ['Limity 2 ' + sfx])
const reg = (u, t) => as(u, `insert into registrations (tournament_id, nick) values ($1, 'Hrac') returning id`, [t])
const unreg = (u, t) => as(u, `delete from registrations where tournament_id = $1 and user_id = auth.uid()`, [t])
await reg(A, t1.id)
await fails(A, `insert into registrations (tournament_id, nick) values ($1, 'Hrac')`, [t2.id], /Další přihlášku můžeš poslat za \d+ s/)
await age(A, 31)
await reg(A, t2.id)
step('přihláška: další až po 30 s')

for (let i = 0; i < 8; i++) { await age(A, 31); await unreg(A, t1.id); await reg(A, t1.id) }   // celkem 10
await age(A, 31)
await unreg(A, t1.id)
await fails(A, `insert into registrations (tournament_id, nick) values ($1, 'Hrac')`, [t1.id], /Dnes už máš 10 přihlášek/)
assert.equal((await one(S, 'admin_counts')).limits, 1, 'odznak ve Správě')
const ov = await one(S, 'rate_overview')
assert.ok(ov.blocked.some(b => b.user_id === A.id && b.count === 10)); assert.ok(ov.top.some(b => b.user_id === A.id))
await fails(A, 'select rate_overview()', [], /hlavního admina/)
await fails(O, 'select rate_reset($1, $2)', [A.id, 'reg'], /hlavní admin/)
await as(S, 'select rate_reset($1, $2)', [A.id, 'reg'])
await reg(A, t1.id)
assert.equal((await one(S, 'admin_counts')).limits, 0)
step('přihlášky: max 10 denně, pak jen po resetu hlavního admina (přehled + odznak)')

// organizátor a hráč přidaný organizátorem: bez limitu
await reg(O, t1.id); await unreg(O, t1.id); await reg(O, t1.id); await unreg(O, t1.id); await reg(O, t1.id)
const walk = await one(O, 'add_walkin', [t2.id, 'Walk ' + sfx, null]).catch(e => e.message)
assert.ok(!/přihlášku|maximum/.test(String(walk)), 'add_walkin bez limitu: ' + walk)
// host bez účtu má limit taky
await reg(H, t1.id)
await fails(H, `insert into registrations (tournament_id, nick) values ($1, 'Hrac')`, [t2.id], /Další přihlášku/)
step('organizátor bez limitu, host s limitem')

// úprava vlastní přihlášky 10 / min
for (let i = 0; i < 10; i++) await as(B, `select 1`)            // nic
await reg(B, t2.id)
for (let i = 0; i < 10; i++) await as(B, `update registrations set nick = $2 where tournament_id = $1 and user_id = auth.uid()`, [t2.id, 'B' + i])
await fails(B, `update registrations set nick = 'B11' where tournament_id = $1 and user_id = auth.uid()`, [t2.id], /Moc rychle za sebou/)
step('úprava přihlášky: 10 za minutu')

// ── chat: 2 zprávy / 5 s, platí i pro organizátora ──
const msg = (u, body) => as(u, `insert into chat_messages (room_id, body) values ('volny', $1) returning id`, [body])
const ageChat = (u, secs) => db.query(`update chat_messages set created_at = created_at - make_interval(secs => $2) where user_id = $1`, [u.id, secs])
await msg(A, 'ahoj 1'); await ageChat(A, 2)                       // (starý limit 1 zpráva / s zůstává)
await msg(A, 'ahoj 2'); await ageChat(A, 2)
await fails(A, `insert into chat_messages (room_id, body) values ('volny', 'ahoj 3')`, [], /Moc zpráv za sebou – další můžeš poslat za \d s/)
await age(A, 6); await msg(A, 'ahoj 3')
await msg(O, 'org 1'); await ageChat(O, 2); await msg(O, 'org 2'); await ageChat(O, 2)
await fails(O, `insert into chat_messages (room_id, body) values ('volny', 'org 3')`, [], /Moc zpráv/)
step('chat: 2 zprávy za sebou, třetí až po 5 s (i organizátor)')

// ── obecné limity (statement trigger) – „přečteno“ 60 / min ──
for (let i = 0; i < 60; i++) await as(B, `select seen_set('chat:volny', $1)`, [i + 1])
await fails(B, `select seen_set('chat:volny', 999)`, [], /Moc rychle za sebou/)
await age(B, 61)
await as(B, `select seen_set('chat:volny', 1000)`)
step('obecný limit (přečteno 60 / min) se po minutě uvolní')

// ── zrušený bazar: zápis nejde ──
await fails(A, `select bazar_save(null, 'x', 1, 'y', '{}')`, [], /permission denied/)
await fails(A, `select bazar_comment(gen_random_uuid(), 'x', null)`, [], /permission denied/)
step('bazar: zápisové funkce zavřené')

// ── v testovací DB jsou limity jinak vypnuté (nové spojení) ──
const db2 = new pg.Client({ host: '/tmp/pg', port: 5499, user: 'postgres', database: 'bbx' })
await db2.connect()
assert.equal((await db2.query('show bbx.rate_off')).rows[0]['bbx.rate_off'], 'on')
await db2.end()

console.log(`\n${ok} kroků prošlo`)
await db.end()
