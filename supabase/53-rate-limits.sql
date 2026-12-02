-- ════════════════════════════════════════════════════════════════════
--  53: Limity opakovaných akcí (proti zahlcení databáze)
--  Jedna funkce bbx_rate(akce, počet, sekund, denně) – počítá zápisy uživatele v rate_log a při překročení
--  zápis odmítne česky („další za N s“). Napojená triggery přímo na tabulky, takže chytí zápis odkudkoli
--  (přímo i přes RPC). Neplatí pro interní operace (bbx_privileged) a – kromě chatu – pro organizátory a výš.
--
--    chat        2 zprávy / 5 s (platí pro všechny)
--    reg         přihláška 1 / 30 s, max 10 denně (pak povolí jen hlavní admin – rate_reset), ne organizátor akce
--    reg_edit    úprava vlastní přihlášky (deck) 10 / min
--    profile     úprava profilu 10 / min
--    fav         oblíbené buildy / decky / díly 60 / min
--    challenge   výzvy na tréninku 10 / min
--    training    zápis soubojů, setup, odpaly… 120 / min
--    vote        hlasování v anketách 20 / min
--    community   žádost o členství / odchod 5 / 10 min
--    fashion     hodnocení / hlasy / přihlášení judge 30 / min
--    follow      sledování hráčů v Živě 30 / min
--    push        odběr notifikací 20 / h
--    seen        „přečteno“ 60 / min
--    report      nahlášení 10 / h
--  Zrušený bazar: funkce pro zápis už nejdou volat.
--  Idempotentní.
-- ════════════════════════════════════════════════════════════════════

create table if not exists public.rate_log (
  id      bigint generated always as identity primary key,
  user_id uuid not null,
  action  text not null,
  at      timestamptz not null default now()
);
create index if not exists rate_log_user on public.rate_log (user_id, action, at desc);
create index if not exists rate_log_at on public.rate_log (at);
alter table public.rate_log enable row level security;
revoke all on public.rate_log from anon, authenticated;

create table if not exists public.rate_resets (
  id      bigint generated always as identity primary key,
  user_id uuid not null,
  action  text not null,
  at      timestamptz not null default now(),
  by      uuid
);
create index if not exists rate_resets_user on public.rate_resets (user_id, action, at desc);
alter table public.rate_resets enable row level security;
revoke all on public.rate_resets from anon, authenticated;

-- začátek dnešního dne v Praze
create or replace function public.bbx_today_start() returns timestamptz
language sql stable set search_path = public as $$
  select date_trunc('day', now() at time zone 'Europe/Prague') at time zone 'Europe/Prague'
$$;
revoke execute on function public.bbx_today_start() from public, anon, authenticated;

-- denní počet akce od začátku dne / od posledního resetu hlavním adminem
create or replace function public.bbx_rate_day_count(p_user uuid, p_action text) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.rate_log
   where user_id = p_user and action = p_action
     and at >= greatest(public.bbx_today_start(),
                        coalesce((select max(at) from public.rate_resets where user_id = p_user and action = p_action), '-infinity'))
$$;
revoke execute on function public.bbx_rate_day_count(uuid, text) from public, anon, authenticated;

create or replace function public.bbx_rate(p_action text, p_n int, p_secs int, p_day int default null, p_staff_free boolean default true)
returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); n int; first timestamptz; wait int;
begin
  if uid is null or public.bbx_privileged() then return; end if;
  if current_setting('bbx.rate_off', true) = 'on' then return; end if;     -- jen testovací DB (alter database … set)
  if p_staff_free and public.bbx_my_level() >= 2 then return; end if;
  select count(*), min(at) into n, first from public.rate_log
   where user_id = uid and action = p_action and at > now() - make_interval(secs => p_secs);
  if n >= p_n then
    wait := greatest(1, ceil(extract(epoch from first + make_interval(secs => p_secs) - now())))::int;
    raise exception '%', case p_action
      when 'chat' then format('Moc zpráv za sebou – další můžeš poslat za %s s.', wait)
      when 'reg' then format('Další přihlášku můžeš poslat za %s s.', wait)
      when 'challenge' then format('Moc výzev za sebou – další můžeš poslat za %s s.', wait)
      else format('Moc rychle za sebou – zkus to znovu za %s s.', wait) end;
  end if;
  if p_day is not null and public.bbx_rate_day_count(uid, p_action) >= p_day then
    raise exception '%', case p_action
      when 'reg' then format('Dnes už máš %s přihlášek – to je denní maximum. Další povolí hlavní admin (napiš mu v Komunikace → Dotazy a připomínky).', p_day)
      else 'Dnes už jsi dosáhl denního limitu – další povolí hlavní admin.' end;
  end if;
  insert into public.rate_log (user_id, action) values (uid, p_action);
  if random() < 0.01 then delete from public.rate_log where at < now() - interval '3 days'; end if;   -- úklid
end $$;
revoke execute on function public.bbx_rate(text, int, int, int, boolean) from public, anon, authenticated;

-- ── triggery na tabulkách ─────────────────────────────────────────────

-- chat: 2 zprávy / 5 s, pro všechny
create or replace function public.bbx_rate_chat() returns trigger
language plpgsql security definer set search_path = public as $$
begin perform public.bbx_rate('chat', 2, 5, null, false); return new; end $$;
revoke execute on function public.bbx_rate_chat() from public, anon, authenticated;
drop trigger if exists bbx_rate_chat on public.chat_messages;
create trigger bbx_rate_chat before insert on public.chat_messages for each row execute function public.bbx_rate_chat();

-- přihlášky: nová 1 / 30 s + 10 denně (ne organizátor akce), úprava vlastní 10 / min
create or replace function public.bbx_rate_reg() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.bbx_privileged() then return coalesce(new, old); end if;
  if tg_op = 'INSERT' then
    if not public.bbx_can_manage(new.tournament_id) then perform public.bbx_rate('reg', 1, 30, 10); end if;
  elsif tg_op = 'UPDATE' and old.user_id = auth.uid() then
    perform public.bbx_rate('reg_edit', 10, 60);
  end if;
  return new;
end $$;
revoke execute on function public.bbx_rate_reg() from public, anon, authenticated;
drop trigger if exists bbx_rate_reg on public.registrations;
create trigger bbx_rate_reg before insert or update on public.registrations for each row execute function public.bbx_rate_reg();

-- profil: 10 / min (jen vlastní úprava)
create or replace function public.bbx_rate_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.id = auth.uid() then perform public.bbx_rate('profile', 10, 60); end if;
  return new;
end $$;
revoke execute on function public.bbx_rate_profile() from public, anon, authenticated;
drop trigger if exists bbx_rate_profile on public.profiles;
create trigger bbx_rate_profile before update on public.profiles for each row execute function public.bbx_rate_profile();

-- komunita: žádost o členství / odchod 5 / 10 min (jen vlastní řádek)
create or replace function public.bbx_rate_community() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.user_id, old.user_id) = auth.uid() then perform public.bbx_rate('community', 5, 600); end if;
  return coalesce(new, old);
end $$;
revoke execute on function public.bbx_rate_community() from public, anon, authenticated;
drop trigger if exists bbx_rate_community on public.community_members;
create trigger bbx_rate_community before insert or delete on public.community_members for each row execute function public.bbx_rate_community();

-- ostatní: jeden příkaz = jeden zápis do počítadla (statement trigger, akce a limit v argumentech);
-- u tabulek, kam se zapisuje „insert … on conflict do update“, jen insert (upsert spouští i update trigger)
create or replace function public.bbx_rate_stmt() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.bbx_rate(tg_argv[0], tg_argv[1]::int, tg_argv[2]::int);
  return null;
end $$;
revoke execute on function public.bbx_rate_stmt() from public, anon, authenticated;

do $$
declare r record;
begin
  for r in select * from (values
      ('fav_builds',         'insert or update or delete', 'fav',       60,   60),
      ('fav_decks',          'insert or update or delete', 'fav',       60,   60),
      ('fav_parts',          'insert or update or delete', 'fav',       60,   60),
      ('training_matches',   'insert',                     'challenge',  10,  60),
      ('training_battles',   'insert or update or delete', 'training', 120,   60),
      ('poll_votes',         'insert or update or delete', 'vote',      20,   60),
      ('fashion_scores',     'insert or delete',           'fashion',   30,   60),
      ('fashion_votes',      'insert or update or delete', 'fashion',   30,   60),
      ('fashion_judges',     'insert or delete',           'fashion',   30,   60),
      ('live_follows',       'insert or delete',           'follow',    30,   60),
      ('push_subscriptions', 'insert or delete',           'push',      20, 3600),
      ('user_seen',          'insert',                     'seen',      60,   60),
      ('reports',            'insert',                     'report',    10, 3600)
    ) v(tbl, ev, act, n, secs) loop
    if to_regclass('public.' || r.tbl) is null then continue; end if;
    execute format('drop trigger if exists bbx_rate_stmt on public.%I', r.tbl);
    execute format('create trigger bbx_rate_stmt before %s on public.%I for each statement execute function public.bbx_rate_stmt(%L, %L, %L)',
                   r.ev, r.tbl, r.act, r.n, r.secs);
  end loop;
end $$;

-- ── hlavní admin: kdo narazil na denní limit, kdo nejvíc zapisuje, reset ──
create or replace function public.rate_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if public.bbx_my_level() < 4 then raise exception 'Jen pro hlavního admina.'; end if;
  return jsonb_build_object(
    'blocked', coalesce((
      select jsonb_agg(jsonb_build_object('user_id', u.user_id, 'nick', coalesce(p.nick, 'host bez účtu'),
                                          'action', u.action, 'count', u.c, 'last', u.last) order by u.last desc)
        from (select l.user_id, l.action, count(*)::int c, max(l.at) last
                from public.rate_log l
               where l.action = 'reg'
                 and l.at >= greatest(public.bbx_today_start(),
                                      coalesce((select max(s.at) from public.rate_resets s
                                                 where s.user_id = l.user_id and s.action = l.action), '-infinity'))
               group by l.user_id, l.action
              having count(*) >= 10) u
        left join public.profiles p on p.id = u.user_id), '[]'),
    'top', coalesce((
      select jsonb_agg(jsonb_build_object('user_id', t.user_id, 'nick', coalesce(p.nick, 'host bez účtu'),
                                          'count', t.c, 'actions', t.acts) order by t.c desc)
        from (select user_id, sum(n)::int c, jsonb_object_agg(action, n) acts
                from (select user_id, action, count(*)::int n from public.rate_log
                       where at > now() - interval '24 hours' group by user_id, action) a
               group by user_id order by sum(n) desc limit 15) t
        left join public.profiles p on p.id = t.user_id), '[]'));
end $$;
revoke execute on function public.rate_overview() from public, anon;
grant execute on function public.rate_overview() to authenticated;

create or replace function public.rate_reset(p_user uuid, p_action text default 'reg') returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.bbx_my_level() < 4 then raise exception 'Limit obnovuje jen hlavní admin.'; end if;
  insert into public.rate_resets (user_id, action, by) values (p_user, coalesce(p_action, 'reg'), auth.uid());
end $$;
revoke execute on function public.rate_reset(uuid, text) from public, anon;
grant execute on function public.rate_reset(uuid, text) to authenticated;

-- odznak ve Správě (z 34) + limits = kolik lidí dnes narazilo na denní limit přihlášek (jen hlavní admin)
create or replace function public.admin_counts() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare l int := public.bbx_my_level();
begin
  if l < 3 then return null; end if;
  return jsonb_build_object(
    'requests', case when l >= 4 then (select count(*) from public.communities where status = 'pending') else 0 end,
    'reports',  (select count(distinct (kind, target)) from public.reports where status = 'open'),
    'errors',   (select count(*) from public.client_errors where not resolved),
    'backup_at', case when l >= 4 then (select value::timestamptz from public.bbx_settings where key = 'last_backup') end,
    'limits', case when l >= 4 then (
      select count(*) from (select l2.user_id from public.rate_log l2
                             where l2.action = 'reg'
                               and l2.at >= greatest(public.bbx_today_start(),
                                                     coalesce((select max(s.at) from public.rate_resets s
                                                                where s.user_id = l2.user_id and s.action = 'reg'), '-infinity'))
                             group by l2.user_id having count(*) >= 10) x) else 0 end);
end $$;
revoke execute on function public.admin_counts() from public, anon;
grant execute on function public.admin_counts() to authenticated;

-- ── zrušený bazar: zápisové funkce už nejdou volat (bazar_my_photos zůstává kvůli smazání účtu) ──
do $$
declare f text;
begin
  for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('bazar_save', 'bazar_comment', 'bazar_set_status', 'bazar_delete') loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
  end loop;
end $$;
