// Integrační test odpočtu do konce registrace (48-reg-close.sql): odpočet, zamčení, odemčení,
// přihláška / změna decku po zamčení, odhlášení, organizátor dál přidává, práva, komunitní trénink.
// Spuštění: node tests/regclose.test.mjs  (po tests/reset_db.sh nebo tests/ui-up.sh)
import pg from 'pg'
import assert from 'node:assert/strict'

const db = new pg.Client({ host: '/tmp/pg', port: 5499, user: 'postgres', database: 'bbx' })
await db.connect()
let ok = 0
const step = (s) => { ok++; console.log('✓', s) }
const sfx = Math.random().toString(36).slice(2, 6)

async function as(user, sql, params = []) {
  await db.query('reset role')
  await db.query("select set_config('request.jwt.claims', $1, false)",
    [JSON.stringify({ sub: user.id, role: 'authenticated', is_anonymous: false })])
  await db.query('set role authenticated')
  try { return (await db.query(sql, params)).rows } finally { await db.query('reset role') }
}
const sys = async (sql, params = []) => { await db.query('reset role'); await db.query("select set_config('request.jwt.claims', '', false)"); return (await db.query(sql, params)).rows }
async function fails(user, sql, params, re) {
  try { await as(user, sql, params) } catch (e) { if (re) assert.match(e.message, re); return e.message }
  throw new Error('Mělo selhat: ' + sql)
}
async function newUser(nick, role = null) {
  const [u] = await sys('insert into auth.users (is_anonymous) values (false) returning id')
  const user = { id: u.id, nick }
  await as(user, 'update profiles set nick = $1 where id = auth.uid()', [nick])
  if (role) await sys('update profiles set role = $1 where id = $2', [role, u.id])
  return user
}
const DECK = JSON.stringify([
  { type: 'bx', blade: 'dran sword', ratchet: '3-60', bit: 'flat' },
  { type: 'cx', lock: 'Wizard', main: 'Arc', assist: 'Round', ratchet: '4-55', bit: 'Low Orb' },
  { type: 'bx', blade: 'Hells Nether', bit: 'Ball' },
])
const DECK2 = JSON.stringify([
  { type: 'bx', blade: 'dran sword', ratchet: '3-60', bit: 'ball' },
  { type: 'cx', lock: 'Wizard', main: 'Arc', assist: 'Round', ratchet: '4-55', bit: 'Low Orb' },
  { type: 'bx', blade: 'Hells Nether', bit: 'Ball' },
])
const closeAt = async (t) => (await sys('select reg_close_at from tournaments where id = $1', [t]))[0].reg_close_at
const reg = (u, t, deck = DECK) => as(u, 'insert into registrations (tournament_id, nick, deck) values ($1, $2, $3) returning id', [t, u.nick, deck])

const org = await newUser('COrg' + sfx, 'organizer')
const other = await newUser('COther' + sfx, 'organizer')
const P = []
for (let i = 0; i < 4; i++) P.push(await newUser(`CP${i}${sfx}`))

const [t] = await as(org, `insert into tournaments (name, swiss_rounds, top_cut, arena_count, reg_close_at) values ('Uzávěrka ${sfx}', 3, 0, 1, now()) returning id, reg_close_at`)
assert.equal(t.reg_close_at, null)
await as(org, `update tournaments set reg_close_at = now() where id = $1`, [t.id])
assert.equal(await closeAt(t.id), null)
step('reg_close_at nejde nastavit přímo (jen přes RPC)')

await fails(P[0], 'select reg_close_set($1, 10)', [t.id], /./)
await fails(other, 'select reg_close_set($1, 10)', [t.id], /./)
await fails(org, 'select reg_close_set($1, 2000)', [t.id], /1 až 1440/)
step('odpočet smí nastavit jen organizátor akce (1–1440 min)')

const [r0] = await reg(P[0], t.id)
await as(org, 'select reg_close_set($1, 10)', [t.id])
const at = await closeAt(t.id)
assert.ok(at > new Date(Date.now() + 9 * 60000) && at < new Date(Date.now() + 11 * 60000))
await reg(P[1], t.id)                                              // odpočet běží → přihlásit jde
await as(P[0], 'update registrations set deck = $2 where id = $1', [r0.id, DECK2])
step('během odpočtu se hráči přihlašují i mění deck')

await as(org, 'select reg_close_set($1, 0)', [t.id])
assert.ok(await closeAt(t.id) <= new Date())
await fails(P[2], 'insert into registrations (tournament_id, nick, deck) values ($1, $2, $3)', [t.id, P[2].nick, DECK], /Registrace je uzavřená/)
await fails(P[0], 'update registrations set deck = $2 where id = $1', [r0.id, DECK], /Registrace je uzavřená/)
await as(org, 'select add_walkin($1, $2, $3::jsonb)', [t.id, 'Walk' + sfx, DECK]).catch(async () => {
  await as(org, 'insert into registrations (tournament_id, nick, deck) values ($1, $2, $3)', [t.id, 'Walk' + sfx, DECK])
})
assert.equal((await sys(`select count(*)::int n from registrations where tournament_id = $1 and nick = $2`, [t.id, 'Walk' + sfx]))[0].n, 1)
await as(P[1], 'delete from registrations where tournament_id = $1 and user_id = auth.uid()', [t.id])
assert.equal((await sys('select count(*)::int n from registrations where tournament_id = $1 and user_id = $2', [t.id, P[1].id]))[0].n, 0)
step('po zamčení: přihláška ani změna decku nejde, organizátor přidává, odhlásit se jde')

await as(org, 'select reg_close_set($1, null)', [t.id])
assert.equal(await closeAt(t.id), null)
await reg(P[2], t.id)
step('odemčení → přihlášky zase jdou')

// po startu už nastavit nejde
await as(org, 'select reg_close_set($1, 5)', [t.id])
await sys(`update tournaments set status = 'swiss' where id = $1`, [t.id])
await fails(org, 'select reg_close_set($1, 5)', [t.id], /Registrace už skončila/)
step('po startu akce odpočet nastavit nejde')

// akce (fashion) – zamčení platí i tady
const [f] = await as(org, `insert into tournaments (kind, event_type, name, swiss_rounds, top_cut, fashion_beys) values ('event', 'fashion', 'Fashion ${sfx}', 1, 0, 1) returning id`)
await as(org, 'select reg_close_set($1, 0)', [f.id])
await fails(P[3], 'insert into registrations (tournament_id, nick, deck) values ($1, $2, $3)', [f.id, P[3].nick, JSON.stringify([{ type: 'bx', blade: 'Dran Sword', ratchet: '3-60', bit: 'Flat' }])], /Registrace je uzavřená/)
step('zamčení funguje i u fashion')

console.log(`\nREG CLOSE OK – ${ok} kroků`)
await db.end()
