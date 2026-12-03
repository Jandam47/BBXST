-- ════════════════════════════════════════════════════════════════════
--  54: Trumfy – karetní hra s beyblady (jako kvarteto)
--  30 karet = beye z krabic (BX / UX) se staty Takara Tomy, sečtenými z dílů:
--  útok, obrana, výdrž = blade + ratchet + bit; dash a odolnost proti burstu = bit; váha = součet dílů (g).
--  Typ podle bitu (Takara: „typ bey určuje bit“). Zdroj dílů: Mall of Toys („Check Stats“), sporné hodnoty
--  (4-60, Phoenix Wing) podle textu krabic na Otakumartu.
--  Hra pro 2 hráče na dvou telefonech: hráč na tahu vybere parametr své vrchní karty, vyšší hodnota bere obě
--  karty (+ bank) pod svůj balíček a hraje dál; shoda = obě karty do banku, hraje stejný hráč.
--  Konec: soupeř nemá karty / vzdal / po 150 kolech víc karet. Karty v balíčcích nikdo nevidí – jen RPC.
--  Idempotentní.
-- ════════════════════════════════════════════════════════════════════

create table if not exists public.trump_cards (
  id       smallint primary key,
  code     text not null,
  name     text not null,
  blade    text not null,
  ratchet  text not null,
  bit      text not null,
  type     text not null check (type in ('attack', 'defense', 'stamina', 'balance')),
  spin     text not null default 'right',
  attack   smallint not null,
  defense  smallint not null,
  stamina  smallint not null,
  dash     smallint not null,
  burst    smallint not null,
  weight   numeric(4,1) not null,
  active   boolean not null default true
);
alter table public.trump_cards enable row level security;
drop policy if exists trump_cards_read on public.trump_cards;
create policy trump_cards_read on public.trump_cards for select using (true);
revoke insert, update, delete, truncate on public.trump_cards from anon, authenticated;
grant select on public.trump_cards to anon, authenticated;

insert into public.trump_cards (id, code, name, blade, ratchet, bit, type, spin, attack, defense, stamina, dash, burst, weight) values
  (1, 'BX-01', 'Dran Sword 3-60F', 'Dran Sword', '3-60', 'Flat', 'attack', 'right', 110, 49, 36, 35, 80, 43.1),
  (2, 'BX-02', 'Hells Scythe 4-60T', 'Hells Scythe', '4-60', 'Taper', 'balance', 'right', 76, 68, 61, 25, 80, 41.2),
  (3, 'BX-03', 'Wizard Arrow 4-80B', 'Wizard Arrow', '4-80', 'Ball', 'stamina', 'right', 41, 66, 113, 10, 30, 40.9),
  (4, 'BX-04', 'Knight Shield 3-80N', 'Knight Shield', '3-80', 'Needle', 'defense', 'right', 45, 112, 63, 10, 30, 41.4),
  (5, 'BX-14', 'Shark Edge 3-60LF', 'Shark Edge', '3-60', 'Low Flat', 'attack', 'right', 120, 39, 31, 40, 80, 42.9),
  (6, 'BX-14', 'Dran Sword 3-80B', 'Dran Sword', '3-80', 'Ball', 'stamina', 'right', 85, 57, 78, 10, 30, 43.6),
  (7, 'BX-14', 'Knight Shield 4-60LF', 'Knight Shield', '4-60', 'Low Flat', 'attack', 'right', 76, 73, 41, 40, 80, 40.9),
  (8, 'BX-14', 'Wizard Arrow 3-60T', 'Wizard Arrow', '3-60', 'Taper', 'balance', 'right', 65, 59, 81, 25, 80, 40.4),
  (9, 'BX-15', 'Leon Claw 5-60P', 'Leon Claw', '5-60', 'Point', 'balance', 'right', 77, 74, 54, 25, 80, 39.9),
  (10, 'BX-16', 'Viper Tail 5-80O', 'Viper Tail', '5-80', 'Orb', 'stamina', 'right', 52, 58, 110, 10, 30, 43.9),
  (11, 'BX-19', 'Rhino Horn 3-80S', 'Rhino Horn', '3-80', 'Spike', 'defense', 'right', 45, 102, 73, 10, 30, 41.6),
  (12, 'BX-23', 'Phoenix Wing 9-60GF', 'Phoenix Wing', '9-60', 'Gear Flat', 'attack', 'right', 128, 45, 32, 40, 80, 46.5),
  (13, 'BX-24', 'Knight Lance 4-60GB', 'Knight Lance', '4-60', 'Gear Ball', 'stamina', 'right', 46, 88, 66, 30, 30, 41.2),
  (14, 'BX-24', 'Viper Tail 5-60F', 'Viper Tail', '5-60', 'Flat', 'attack', 'right', 82, 44, 69, 35, 80, 43.5),
  (15, 'BX-24', 'Leon Claw 3-80HN', 'Leon Claw', '3-80', 'High Needle', 'defense', 'right', 70, 102, 48, 10, 30, 40.2),
  (16, 'BX-31', 'Hells Chain 9-80O', 'Hells Chain', '9-80', 'Orb', 'stamina', 'right', 58, 80, 82, 10, 30, 42.1),
  (17, 'BX-31', 'Dran Dagger 4-70P', 'Dran Dagger', '4-70', 'Point', 'balance', 'right', 86, 62, 57, 25, 80, 43.4),
  (18, 'BX-31', 'Shark Edge 1-60Q', 'Shark Edge', '1-60', 'Quake', 'attack', 'right', 132, 49, 24, 25, 80, 42.7),
  (19, 'BX-31', 'Rhino Horn 5-80Q', 'Rhino Horn', '5-80', 'Quake', 'attack', 'right', 87, 73, 45, 25, 80, 42.1),
  (20, 'BX-34', 'Cobalt Dragoon 2-60C', 'Cobalt Dragoon', '2-60', 'Cyclone', 'attack', 'left', 116, 28, 41, 45, 80, 46.1),
  (21, 'BX-35', 'Black Shell 4-60D', 'Black Shell', '4-60', 'Dot', 'defense', 'right', 31, 133, 56, 10, 30, 40.7),
  (22, 'BX-00', 'Dranzer Spiral 3-80T', 'Dranzer Spiral', '3-80', 'Taper', 'balance', 'right', 85, 57, 63, 25, 80, 36.8),
  (23, 'UX-01', 'Dran Buster 1-60A', 'Dran Buster', '1-60', 'Accel', 'attack', 'right', 127, 39, 24, 40, 80, 45.1),
  (24, 'UX-02', 'Hells Hammer 3-70H', 'Hells Hammer', '3-70', 'Hexa', 'balance', 'right', 95, 68, 52, 15, 80, 42.0),
  (25, 'UX-03', 'Wizard Rod 5-70DB', 'Wizard Rod', '5-70', 'Disc Ball', 'stamina', 'right', 42, 54, 125, 10, 30, 45.2),
  (26, 'UX-05', 'Shinobi Shadow 1-80MN', 'Shinobi Shadow', '1-80', 'Metal Needle', 'defense', 'right', 35, 131, 59, 5, 30, 37.7),
  (27, 'UX-05', 'Shinobi Shadow 9-60LF', 'Shinobi Shadow', '9-60', 'Low Flat', 'attack', 'right', 68, 85, 37, 40, 80, 36.5),
  (28, 'UX-06', 'Leon Crest 7-60GN', 'Leon Crest', '7-60', 'Gear Needle', 'defense', 'right', 43, 124, 33, 30, 30, 44.1),
  (29, 'UX-08', 'Silver Wolf 3-80FB', 'Silver Wolf', '3-80', 'Free Ball', 'stamina', 'right', 40, 62, 133, 5, 30, 45.6),
  (30, 'UX-11', 'Impact Drake 9-60LR', 'Impact Drake', '9-60', 'Low Rush', 'attack', 'right', 133, 40, 32, 35, 80, 47.1)

on conflict (id) do update set code = excluded.code, name = excluded.name, blade = excluded.blade, ratchet = excluded.ratchet,
  bit = excluded.bit, type = excluded.type, spin = excluded.spin, attack = excluded.attack, defense = excluded.defense,
  stamina = excluded.stamina, dash = excluded.dash, burst = excluded.burst, weight = excluded.weight;

create table if not exists public.trump_games (
  id         uuid primary key default gen_random_uuid(),
  p1         uuid not null references auth.users on delete cascade,
  p2         uuid references auth.users on delete cascade,
  status     text not null default 'open' check (status in ('open', 'active', 'done', 'canceled')),
  deck1      smallint[] not null default '{}',
  deck2      smallint[] not null default '{}',
  pot        smallint[] not null default '{}',
  turn       smallint,
  round      int not null default 0,
  last       jsonb,
  winner     smallint,
  ended      text,
  next       uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists trump_games_p1 on public.trump_games (p1, status);
create index if not exists trump_games_p2 on public.trump_games (p2, status);
create index if not exists trump_games_open on public.trump_games (status, created_at desc);
alter table public.trump_games enable row level security;
revoke all on public.trump_games from anon, authenticated;

-- limit: nové hry 6 / min (53)
drop trigger if exists bbx_rate_stmt on public.trump_games;
create trigger bbx_rate_stmt before insert on public.trump_games for each statement execute function public.bbx_rate_stmt('trumfy', '6', '60');

create or replace function public.bbx_trump_val(p_card smallint, p_stat text) returns numeric
language sql stable security definer set search_path = public as $$
  select case p_stat when 'attack' then c.attack when 'defense' then c.defense when 'stamina' then c.stamina
    when 'dash' then c.dash when 'burst' then c.burst when 'weight' then c.weight end
    from public.trump_cards c where c.id = p_card
$$;
revoke execute on function public.bbx_trump_val(smallint, text) from public, anon, authenticated;

create or replace function public.bbx_trump_card(p_card smallint) returns jsonb
language sql stable security definer set search_path = public as $$
  select to_jsonb(c) - 'active' from public.trump_cards c where c.id = p_card
$$;
revoke execute on function public.bbx_trump_card(smallint) from public, anon, authenticated;

create or replace function public.bbx_trump_nick(p_user uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(nullif(btrim(p.nick), ''), 'Hráč') from public.profiles p where p.id = p_user
$$;
revoke execute on function public.bbx_trump_nick(uuid) from public, anon, authenticated;

-- rozdání: zamíchat aktivní karty a dát střídavě oběma
create or replace function public.bbx_trump_deal(p_game uuid) returns void
language plpgsql security definer set search_path = public as $$
declare ids smallint[];
begin
  select array_agg(id order by random()) into ids from public.trump_cards where active;
  update public.trump_games set
    deck1 = array(select ids[i] from generate_subscripts(ids, 1) i where i % 2 = 1 order by i),
    deck2 = array(select ids[i] from generate_subscripts(ids, 1) i where i % 2 = 0 order by i),
    pot = '{}', turn = 1 + floor(random() * 2)::int, round = 1, last = null, winner = null, ended = null,
    status = 'active', updated_at = now()
   where id = p_game;
end $$;
revoke execute on function public.bbx_trump_deal(uuid) from public, anon, authenticated;

create or replace function public.bbx_trump_need_account() returns uuid
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null or public.bbx_is_anon() then raise exception 'Trumfy můžou hrát hráči s účtem.'; end if;
  return auth.uid();
end $$;
revoke execute on function public.bbx_trump_need_account() from public, anon, authenticated;

-- stav hry pro hráče (vrchní karta jen moje), pro ostatní jen veřejné údaje
create or replace function public.trump_state(p_game uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g public.trump_games; uid uuid := auth.uid(); me int := 0; l jsonb;
begin
  select * into g from public.trump_games where id = p_game;
  if not found then return null; end if;
  if uid is not null and g.p1 = uid then me := 1; elsif uid is not null and g.p2 = uid then me := 2; end if;
  l := g.last;
  if l is not null then
    l := l || jsonb_build_object('card1', public.bbx_trump_card((l->>'c1')::smallint), 'card2', public.bbx_trump_card((l->>'c2')::smallint));
  end if;
  return jsonb_build_object(
    'id', g.id, 'status', g.status, 'me', me, 'round', g.round, 'turn', g.turn, 'winner', g.winner, 'ended', g.ended,
    'next', g.next, 'created_at', g.created_at,
    'p1', jsonb_build_object('id', g.p1, 'nick', public.bbx_trump_nick(g.p1)),
    'p2', case when g.p2 is null then null else jsonb_build_object('id', g.p2, 'nick', public.bbx_trump_nick(g.p2)) end,
    'n1', cardinality(g.deck1), 'n2', cardinality(g.deck2), 'pot', cardinality(g.pot),
    'total', (select count(*) from public.trump_cards where active),
    'card', case when me = 1 and g.status = 'active' and cardinality(g.deck1) > 0 then public.bbx_trump_card(g.deck1[1])
                 when me = 2 and g.status = 'active' and cardinality(g.deck2) > 0 then public.bbx_trump_card(g.deck2[1]) end,
    'last', l);
end $$;
revoke execute on function public.trump_state(uuid) from public;
grant execute on function public.trump_state(uuid) to anon, authenticated;

create or replace function public.trump_create() returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.bbx_trump_need_account(); gid uuid;
begin
  -- jedna otevřená (čekající) hra na hráče – starší se zruší
  update public.trump_games set status = 'canceled', updated_at = now() where p1 = uid and status = 'open';
  if random() < 0.05 then delete from public.trump_games where updated_at < now() - interval '30 days'; end if;
  insert into public.trump_games (p1) values (uid) returning id into gid;
  return gid;
end $$;
revoke execute on function public.trump_create() from public, anon;
grant execute on function public.trump_create() to authenticated;

create or replace function public.trump_join(p_game uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.bbx_trump_need_account(); g public.trump_games;
begin
  select * into g from public.trump_games where id = p_game for update;
  if not found then raise exception 'Hra neexistuje.'; end if;
  if g.p1 = uid or g.p2 = uid then return public.trump_state(p_game); end if;
  if g.status <> 'open' then raise exception 'Do hry se už připojil někdo jiný nebo skončila.'; end if;
  if g.created_at < now() - interval '1 day' then raise exception 'Pozvánka už vypršela.'; end if;
  update public.trump_games set p2 = uid where id = p_game;
  perform public.bbx_trump_deal(p_game);
  perform public.bbx_push(array[g.p1], '🃏 Trumfy', public.bbx_trump_nick(uid) || ' přijal tvou hru – hrajte!', '#/trumfy/' || p_game, 'trump-' || p_game);
  return public.trump_state(p_game);
end $$;
revoke execute on function public.trump_join(uuid) from public, anon;
grant execute on function public.trump_join(uuid) to authenticated;

-- tah: p_round = kolo, které hráč vidí (dvojí klepnutí / opakované odeslání se nezapočítá dvakrát)
create or replace function public.trump_play(p_game uuid, p_stat text, p_round int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); g public.trump_games; me int; c1 smallint; c2 smallint; v1 numeric; v2 numeric; w int;
        d1 smallint[]; d2 smallint[]; pt smallint[];
begin
  if p_stat not in ('attack', 'defense', 'stamina', 'dash', 'burst', 'weight') then raise exception 'Neznámý parametr.'; end if;
  select * into g from public.trump_games where id = p_game for update;
  if not found then raise exception 'Hra neexistuje.'; end if;
  me := case when g.p1 = uid then 1 when g.p2 = uid then 2 else 0 end;
  if me = 0 then raise exception 'Tohle není tvoje hra.'; end if;
  if g.status <> 'active' or p_round is distinct from g.round then return public.trump_state(p_game); end if;
  if g.turn <> me then raise exception 'Teď vybírá soupeř.'; end if;
  c1 := g.deck1[1]; c2 := g.deck2[1];
  v1 := public.bbx_trump_val(c1, p_stat); v2 := public.bbx_trump_val(c2, p_stat);
  d1 := g.deck1[2:]; d2 := g.deck2[2:]; pt := g.pot;
  w := case when v1 > v2 then 1 when v2 > v1 then 2 else 0 end;
  if w = 1 then d1 := d1 || array[c1, c2] || pt; pt := '{}';
  elsif w = 2 then d2 := d2 || array[c2, c1] || pt; pt := '{}';
  else pt := pt || array[c1, c2]; end if;
  update public.trump_games set deck1 = d1, deck2 = d2, pot = pt,
    turn = case when w = 0 then g.turn else w end, round = g.round + 1, updated_at = now(),
    last = jsonb_build_object('round', g.round, 'stat', p_stat, 'by', me, 'c1', c1, 'c2', c2, 'v1', v1, 'v2', v2, 'win', w,
                              'pot', cardinality(pt), 'took', case when w = 0 then 0 else 2 + cardinality(g.pot) end)
   where id = p_game;
  if cardinality(d1) = 0 or cardinality(d2) = 0 then
    update public.trump_games set status = 'done', ended = 'cards',
      winner = case when cardinality(d1) = 0 and cardinality(d2) = 0 then 0 when cardinality(d1) = 0 then 2 else 1 end
     where id = p_game;
  elsif g.round + 1 > 150 then
    update public.trump_games set status = 'done', ended = 'rounds',
      winner = case when cardinality(d1) > cardinality(d2) then 1 when cardinality(d2) > cardinality(d1) then 2 else 0 end
     where id = p_game;
  end if;
  return public.trump_state(p_game);
end $$;
revoke execute on function public.trump_play(uuid, text, int) from public, anon;
grant execute on function public.trump_play(uuid, text, int) to authenticated;

-- odejít: čekající hru zruší, rozehranou vzdá (vyhraje soupeř)
create or replace function public.trump_leave(p_game uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); g public.trump_games; me int;
begin
  select * into g from public.trump_games where id = p_game for update;
  if not found then raise exception 'Hra neexistuje.'; end if;
  me := case when g.p1 = uid then 1 when g.p2 = uid then 2 else 0 end;
  if me = 0 then raise exception 'Tohle není tvoje hra.'; end if;
  if g.status = 'open' then
    update public.trump_games set status = 'canceled', updated_at = now() where id = p_game;
  elsif g.status = 'active' then
    update public.trump_games set status = 'done', ended = 'resign', winner = 3 - me, updated_at = now() where id = p_game;
    perform public.bbx_push(array[case when me = 1 then g.p2 else g.p1 end], '🃏 Trumfy',
      public.bbx_trump_nick(uid) || ' vzdal hru – vyhráváš!', '#/trumfy/' || p_game, 'trump-' || p_game);
  end if;
  return public.trump_state(p_game);
end $$;
revoke execute on function public.trump_leave(uuid) from public, anon;
grant execute on function public.trump_leave(uuid) to authenticated;

-- odveta: nová rozdaná hra se stejným soupeřem (druhý hráč se na ni přepne sám přes trump_state.next)
create or replace function public.trump_rematch(p_game uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := public.bbx_trump_need_account(); g public.trump_games; gid uuid; other uuid;
begin
  select * into g from public.trump_games where id = p_game for update;
  if not found then raise exception 'Hra neexistuje.'; end if;
  if uid not in (g.p1, coalesce(g.p2, g.p1)) or g.p2 is null then raise exception 'Tohle není tvoje hra.'; end if;
  if g.status <> 'done' then raise exception 'Hra ještě neskončila.'; end if;
  if g.next is not null then return g.next; end if;
  other := case when g.p1 = uid then g.p2 else g.p1 end;
  insert into public.trump_games (p1, p2) values (uid, other) returning id into gid;
  perform public.bbx_trump_deal(gid);
  update public.trump_games set next = gid where id = p_game;
  perform public.bbx_push(array[other], '🃏 Trumfy', public.bbx_trump_nick(uid) || ' chce odvetu!', '#/trumfy/' || gid, 'trump-' || gid);
  return gid;
end $$;
revoke execute on function public.trump_rematch(uuid) from public, anon;
grant execute on function public.trump_rematch(uuid) to authenticated;

-- přehled: moje hry + čekající hry ostatních (můžu se přidat)
create or replace function public.trump_lobby() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then return jsonb_build_object('mine', '[]'::jsonb, 'open', '[]'::jsonb, 'stats', null); end if;
  return jsonb_build_object(
    'mine', coalesce((select jsonb_agg(jsonb_build_object(
        'id', g.id, 'status', g.status, 'me', case when g.p1 = uid then 1 else 2 end,
        'opp', public.bbx_trump_nick(case when g.p1 = uid then g.p2 else g.p1 end),
        'mine_n', case when g.p1 = uid then cardinality(g.deck1) else cardinality(g.deck2) end,
        'opp_n', case when g.p1 = uid then cardinality(g.deck2) else cardinality(g.deck1) end,
        'my_turn', g.status = 'active' and g.turn = case when g.p1 = uid then 1 else 2 end,
        'won', case when g.status = 'done' then g.winner = case when g.p1 = uid then 1 else 2 end end,
        'draw', g.status = 'done' and g.winner = 0,
        'updated_at', g.updated_at) order by (g.status = 'active') desc, (g.status = 'open') desc, g.updated_at desc)
      from (select * from public.trump_games g
             where (g.p1 = uid or g.p2 = uid)
               and (g.status = 'active' or (g.status = 'open' and g.created_at > now() - interval '1 day')
                    or (g.status = 'done' and g.updated_at > now() - interval '7 days'))
             order by g.updated_at desc limit 20) g), '[]'::jsonb),
    'open', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'host', public.bbx_trump_nick(g.p1), 'created_at', g.created_at)
        order by g.created_at desc)
      from (select * from public.trump_games g where g.status = 'open' and g.p1 <> uid
               and g.created_at > now() - interval '3 hours' order by g.created_at desc limit 15) g), '[]'::jsonb),
    'stats', (select jsonb_build_object(
        'played', count(*), 'won', count(*) filter (where winner = case when p1 = uid then 1 else 2 end))
      from public.trump_games where (p1 = uid or p2 = uid) and status = 'done' and p2 is not null));
end $$;
revoke execute on function public.trump_lobby() from public, anon;
grant execute on function public.trump_lobby() to authenticated;
