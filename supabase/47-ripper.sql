-- ════════════════════════════════════════════════════════════════════
--  47 – Ripper: soutěž v síle odpalu (akce druhu „ripper“) + Ripper stats
--
--  Založení: počet odpalů na hráče (ripper_launches, výchozí 3), bodování (ripper_scoring:
--  best = nejsilnější odpal, avg = průměr, sum = součet), počet arén (arena_count = Battle Passy),
--  max. hráčů (max_players), beyblade: vlastní (hráč vyplní 1 bey) nebo pořadatele (ripper_deck →
--  ripper_bey, půjčuje se u arény). Start (ripper_start) náhodně seřadí hráče (registrations.seed) →
--  status 'show'. Odpalovač (ripper_launcher): winder / string / both – u „both“ judge u každého odpalu vybere, na čem
--  hráč pálil (může ho měnit mezi pokusy), jinak se doplní sám. Jedna společná fronta: judge v BBXST si vezme arénu, ripper_call mu přidělí dalšího
--  na řadě (push hráči „jdi k aréně N“). Odpal z Battle Passu: CLEAN (počítá se), WARNING (není clean
--  launch – 3× na jeden pokus = pokus ztracen, 0), RELAUNCH = jen v BBXST, nic se nezapíše.
--  ripper_finish_run po všech pokusech, ripper_skip = hráč nepřišel (zpět na konec fronty).
--  ripper_finish = vyhlášení (umístění do registrations.final_place). ripper_state = vše pro BBXU / TV / BBXST.
--  Stats: iron_arms (nejsilnější odpal), gentle (nejslabší clean odpal), tornado (odpaly ≥ 14 000 RPM, tajný).
--  Spouštěj celé v Supabase SQL Editoru. Jde spustit opakovaně.
-- ════════════════════════════════════════════════════════════════════

alter table public.tournaments drop constraint if exists t_event_type_chk;
alter table public.tournaments add  constraint t_event_type_chk
  check (event_type in ('training','fashion','other','community','meeting','ripper'));
alter table public.tournaments add column if not exists ripper_launches int  not null default 3;
alter table public.tournaments add column if not exists ripper_scoring  text not null default 'best';
alter table public.tournaments add column if not exists ripper_deck     jsonb;
alter table public.tournaments add column if not exists ripper_bey      text;
alter table public.tournaments add column if not exists ripper_launcher text not null default 'both';
alter table public.tournaments drop constraint if exists t_ripper_chk;
alter table public.tournaments add  constraint t_ripper_chk
  check (ripper_launches between 1 and 10 and ripper_scoring in ('best','avg','sum') and ripper_launcher in ('winder','string','both'));

-- beyblade pořadatele: název skládá DB z dílů; mimo Ripper se nastavení vynuluje
create or replace function public.bbx_ripper_fields() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'event' and new.event_type = 'ripper' then
    if new.ripper_deck is not null and jsonb_typeof(new.ripper_deck) = 'array' and jsonb_array_length(new.ripper_deck) = 0 then
      new.ripper_deck := null;
    end if;
    if new.ripper_deck is null then
      new.ripper_bey := null;
    elsif tg_op = 'INSERT' or new.ripper_deck is distinct from old.ripper_deck then
      if jsonb_typeof(new.ripper_deck) <> 'array' or jsonb_array_length(new.ripper_deck) <> 1 then
        raise exception 'Vyber jeden beyblade, který budeš půjčovat.';
      end if;
      new.ripper_bey := public.bbx_compose_bey(new.ripper_deck->0, 1);
      new.ripper_deck := public.bbx_normalize_deck(new.ripper_deck);
    else
      new.ripper_bey := old.ripper_bey;
    end if;
  else
    new.ripper_deck := null; new.ripper_bey := null;
  end if;
  return new;
end $$;
revoke execute on function public.bbx_ripper_fields() from public, anon, authenticated;
drop trigger if exists bbx_ripper_fields on public.tournaments;
create trigger bbx_ripper_fields before insert or update on public.tournaments
  for each row execute function public.bbx_ripper_fields();

-- jiný bey pořadatele → přepiš ho i u přihlášených
create or replace function public.bbx_ripper_sync() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.event_type = 'ripper' and new.ripper_bey is not null and new.ripper_bey is distinct from old.ripper_bey then
    perform public.bbx_set_privileged();
    update public.registrations set bey1 = new.ripper_bey where tournament_id = new.id;
  end if;
  return null;
end $$;
revoke execute on function public.bbx_ripper_sync() from public, anon, authenticated;
drop trigger if exists bbx_ripper_sync on public.tournaments;
create trigger bbx_ripper_sync after update on public.tournaments
  for each row execute function public.bbx_ripper_sync();

-- stav akce mění jen ovládání; nastavení Ripperu jen před startem, vlastní ↔ pořadatelův bey jen bez přihlášených
create or replace function public.bbx_protect_tournament() returns trigger
language plpgsql set search_path = public as $$
begin
  if not public.bbx_privileged() then
    if tg_op = 'INSERT' then
      new.status := 'registration'; new.current_round := 0; new.fashion := null;
      new.started_at := null; new.finished_at := null; new.created_by := auth.uid();
      if new.kind <> 'event' then new.event_type := 'training'; end if;
      if new.event_type = 'community' or new.community_id is not null then
        raise exception 'Komunitní trénink se zakládá na stránce komunity.';
      end if;
    else
      if new.status is distinct from old.status or new.current_round is distinct from old.current_round
         or new.created_by is distinct from old.created_by or new.started_at is distinct from old.started_at
         or new.finished_at is distinct from old.finished_at or new.fashion is distinct from old.fashion then
        raise exception 'Stav turnaje se mění jen přes ovládání turnaje.';
      end if;
      if old.status not in ('registration') and (new.swiss_rounds <> old.swiss_rounds or new.win_score <> old.win_score
         or new.kind <> old.kind or new.format <> old.format or new.unique_parts <> old.unique_parts
         or new.event_type <> old.event_type or new.fashion_beys <> old.fashion_beys or new.rated <> old.rated
         or new.ripper_launches <> old.ripper_launches or new.ripper_scoring <> old.ripper_scoring or new.ripper_launcher <> old.ripper_launcher
         or new.ripper_deck is distinct from old.ripper_deck) then
        raise exception 'Po startu nejde měnit formát, počet kol, body na výhru, rating ani pravidla decku.';
      end if;
      if (new.event_type is distinct from old.event_type and 'community' in (new.event_type, old.event_type))
         or new.community_id is distinct from old.community_id then
        raise exception 'Komunitní trénink nejde převést na jiný druh akce.';
      end if;
      if (new.event_type <> old.event_type or new.fashion_beys <> old.fashion_beys or new.kind <> old.kind
          or (new.ripper_deck is null) <> (old.ripper_deck is null))
         and exists (select 1 from public.registrations where tournament_id = old.id) then
        raise exception 'Druh akce, počet beyů a volbu beyblade (vlastní / pořadatele) jde změnit, jen dokud se nikdo nepřihlásil.';
      end if;
    end if;
  end if;
  return new;
end $$;

-- ── přihláška: 1 vlastní bey, nebo bey pořadatele (deck prázdný) ─────────
create or replace function public.bbx_protect_registration() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  t public.tournaments;
  prof public.profiles;
  manager boolean;
  dupe text;
  i int;
begin
  select * into t from public.tournaments where id = new.tournament_id;
  if not found then raise exception 'Turnaj neexistuje.'; end if;
  manager := public.bbx_privileged() or public.bbx_can_manage(new.tournament_id);

  new.nick := btrim(new.nick);
  new.updated_at := now();
  -- bot (jen komunitní trénink) zakládá jen RPC training_bot_create
  if not public.bbx_privileged() then
    new.is_bot := case when tg_op = 'INSERT' then false else old.is_bot end;
  end if;

  if not manager then
    if t.status <> 'registration' then raise exception 'Registrace do tohoto turnaje je uzavřená.'; end if;
    if tg_op = 'INSERT' then
      new.user_id := auth.uid();
      new.status := 'active'; new.seed := null; new.final_place := null;
      new.qr_token := gen_random_uuid();
      if t.max_players is not null and (select count(*) from public.registrations
             where tournament_id = t.id and status = 'active') >= t.max_players then
        raise exception 'Turnaj je plný.';
      end if;
    else
      if new.user_id is distinct from old.user_id or new.tournament_id <> old.tournament_id
         or new.status <> old.status or new.seed is distinct from old.seed
         or new.final_place is distinct from old.final_place or new.qr_token <> old.qr_token then
        raise exception 'Tuhle část registrace upravit nemůžeš.';
      end if;
    end if;
  end if;

  if new.user_id is not null and not new.is_bot and not public.bbx_privileged() and new.user_id = auth.uid() and not public.bbx_is_anon() then
    select * into prof from public.profiles where id = new.user_id;
    if prof.nick is null then raise exception 'Nejdřív si v profilu nastav nick.'; end if;
    new.nick := prof.nick;
  end if;

  if exists (select 1 from public.profiles p
              where p.nick is not null and lower(p.nick) = lower(new.nick)
                and p.id is distinct from new.user_id) then
    raise exception 'Nick „%“ patří registrovanému hráči. Zvol jiný, nebo se přihlas.', new.nick;
  end if;

  if t.kind = 'tournament' then
    if tg_op = 'INSERT' or new.deck is distinct from old.deck then
      if new.deck is null or jsonb_typeof(new.deck) <> 'array' or jsonb_array_length(new.deck) <> 3 then
        raise exception 'Vyber tři beyblady ze seznamu dílů.';
      end if;
      new.bey1 := public.bbx_compose_bey(new.deck->0, 1);
      new.bey2 := public.bbx_compose_bey(new.deck->1, 2);
      new.bey3 := public.bbx_compose_bey(new.deck->2, 3);
      new.deck := public.bbx_normalize_deck(new.deck);
      if t.unique_parts then
        dupe := public.bbx_deck_dupe(new.deck);
        if dupe is not null then
          raise exception 'Díl „%“ je v decku víckrát – v tomhle turnaji se díly nesmí opakovat.', dupe;
        end if;
      end if;
    elsif tg_op = 'UPDATE' then
      new.bey1 := old.bey1; new.bey2 := old.bey2; new.bey3 := old.bey3;
    end if;
    if lower(new.bey1) in (lower(new.bey2), lower(new.bey3)) or lower(new.bey2) = lower(new.bey3) then
      raise exception 'Každý beyblade musí být jiný.';
    end if;
  elsif t.event_type = 'fashion' then
    if tg_op = 'INSERT' and new.user_id is not null
       and exists (select 1 from public.fashion_judges where tournament_id = t.id and user_id = new.user_id) then
      raise exception 'Jsi design judge – soutěžit zároveň nemůžeš. Nejdřív se odhlas z judgů.';
    end if;
    if tg_op = 'INSERT' or new.deck is distinct from old.deck then
      if new.deck is null or jsonb_typeof(new.deck) <> 'array' or jsonb_array_length(new.deck) <> t.fashion_beys then
        raise exception 'Vyplň všech % beybladů ze seznamu dílů.', t.fashion_beys;
      end if;
      for i in 0 .. t.fashion_beys - 1 loop
        perform public.bbx_compose_bey(new.deck->i, i + 1);   -- ověří díly
      end loop;
      new.bey1 := public.bbx_compose_bey(new.deck->0, 1);
      new.bey2 := case when t.fashion_beys >= 2 then public.bbx_compose_bey(new.deck->1, 2) end;
      new.bey3 := case when t.fashion_beys >= 3 then public.bbx_compose_bey(new.deck->2, 3) end;
      new.deck := public.bbx_normalize_deck(new.deck);
    elsif tg_op = 'UPDATE' then
      new.bey1 := old.bey1; new.bey2 := old.bey2; new.bey3 := old.bey3;
    end if;
  elsif t.event_type = 'ripper' then
    if t.ripper_bey is not null then
      -- beyblade pořadatele (půjčuje se u arény)
      new.deck := null; new.bey1 := t.ripper_bey; new.bey2 := null; new.bey3 := null;
    elsif tg_op = 'INSERT' or new.deck is distinct from old.deck then
      if new.deck is null or jsonb_typeof(new.deck) <> 'array' or jsonb_array_length(new.deck) <> 1 then
        raise exception 'Vyber beyblade, kterým budeš pálit.';
      end if;
      new.bey1 := public.bbx_compose_bey(new.deck->0, 1);
      new.bey2 := null; new.bey3 := null;
      new.deck := public.bbx_normalize_deck(new.deck);
    elsif tg_op = 'UPDATE' then
      new.bey1 := old.bey1; new.bey2 := old.bey2; new.bey3 := old.bey3;
    end if;
  elsif t.event_type = 'community' then
    -- komunitní trénink: jen účty, člen komunity nebo pozvaný, jen jeden otevřený trénink naráz
    if tg_op = 'INSERT' then
      if not new.is_bot and (new.user_id is null or exists (select 1 from auth.users u where u.id = new.user_id and u.is_anonymous)) then
        raise exception 'Na komunitní trénink se může přidat jen hráč s účtem.';
      end if;
      if not manager and not public.bbx_privileged()
         and not exists (select 1 from public.community_members cm where cm.community_id = t.community_id
                           and cm.user_id = new.user_id and cm.status = 'active')
         and not exists (select 1 from public.training_invites ti where ti.tournament_id = t.id and ti.user_id = new.user_id) then
        raise exception 'Na trénink se můžou přidat členové komunity a pozvaní hráči.';
      end if;
      if exists (select 1 from public.registrations r2 join public.tournaments t2 on t2.id = r2.tournament_id
                  where r2.user_id = new.user_id and r2.status = 'active' and t2.id <> t.id
                    and t2.kind = 'event' and t2.event_type = 'community' and t2.status = 'registration') then
        raise exception 'Už jsi přihlášený na jiný trénink – nejdřív se z něj odhlas.';
      end if;
    end if;
    if new.deck is not null and (tg_op = 'INSERT' or new.deck is distinct from old.deck) then
      if jsonb_typeof(new.deck) <> 'array' or jsonb_array_length(new.deck) not between 1 and 3 then
        raise exception 'Deck na trénink má 1 až 3 beyblady.';
      end if;
      new.bey1 := public.bbx_compose_bey(new.deck->0, 1);
      new.bey2 := case when jsonb_array_length(new.deck) >= 2 then public.bbx_compose_bey(new.deck->1, 2) end;
      new.bey3 := case when jsonb_array_length(new.deck) >= 3 then public.bbx_compose_bey(new.deck->2, 3) end;
      new.deck := public.bbx_normalize_deck(new.deck);
    elsif new.deck is null then
      new.bey1 := null; new.bey2 := null; new.bey3 := null;
    elsif tg_op = 'UPDATE' then
      new.bey1 := old.bey1; new.bey2 := old.bey2; new.bey3 := old.bey3;
    end if;
  else
    new.deck := null; new.bey1 := null; new.bey2 := null; new.bey3 := null;
  end if;
  return new;
end $$;
revoke execute on function public.bbx_protect_registration() from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  Tabulky: návštěva hráče u arény (run) a jeho odpaly (shots)
-- ════════════════════════════════════════════════════════════════════
create table if not exists public.ripper_runs (
  id            uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  reg_id        uuid not null references public.registrations(id) on delete cascade,
  arena         int  not null check (arena between 1 and 64),
  judge_id      uuid references auth.users(id) on delete set null,
  status        text not null default 'live' check (status in ('live','done')),
  created_at    timestamptz not null default now(),
  finished_at   timestamptz
);
create unique index if not exists ripper_runs_reg_uq   on public.ripper_runs (reg_id);
create unique index if not exists ripper_runs_arena_uq on public.ripper_runs (tournament_id, arena) where status = 'live';
create index if not exists ripper_runs_t_idx on public.ripper_runs (tournament_id);

-- kind: clean = platný odpal (rpm), warn = není clean launch, lost = 3× warning → pokus ztracen (0)
create table if not exists public.ripper_shots (
  id            bigserial primary key,
  run_id        uuid not null references public.ripper_runs(id) on delete cascade,
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  reg_id        uuid not null references public.registrations(id) on delete cascade,
  attempt       int  not null check (attempt between 1 and 10),
  kind          text not null check (kind in ('clean','warn','lost')),
  rpm           int  check (rpm between 1 and 40000),
  launcher      text check (launcher in ('winder','string')),
  client_id     uuid unique,
  created_at    timestamptz not null default now(),
  constraint ripper_shot_rpm_chk check ((kind = 'clean') = (rpm is not null))
);
alter table public.ripper_shots add column if not exists launcher text;
alter table public.ripper_shots drop constraint if exists ripper_shot_launcher_chk;
alter table public.ripper_shots add  constraint ripper_shot_launcher_chk check (launcher is null or launcher in ('winder','string'));
create index if not exists ripper_shots_run_idx on public.ripper_shots (run_id, id);
create index if not exists ripper_shots_t_idx on public.ripper_shots (tournament_id);

alter table public.ripper_runs  enable row level security;
alter table public.ripper_shots enable row level security;
revoke all on public.ripper_runs, public.ripper_shots from anon, authenticated;
grant select on public.ripper_runs, public.ripper_shots to anon, authenticated;   -- veřejné (TV, realtime); zápis jen RPC
drop policy if exists rr_read on public.ripper_runs;
create policy rr_read on public.ripper_runs for select using (true);
drop policy if exists rs_read on public.ripper_shots;
create policy rs_read on public.ripper_shots for select using (true);
do $$ begin alter publication supabase_realtime add table public.ripper_runs;  exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.ripper_shots; exception when duplicate_object then null; end $$;

-- ════════════════════════════════════════════════════════════════════
--  Pomocné funkce
-- ════════════════════════════════════════════════════════════════════
create or replace function public.bbx_ripper(p_tournament uuid, p_lock boolean default false) returns public.tournaments
language plpgsql security definer set search_path = public as $$
declare t public.tournaments;
begin
  if p_lock then select * into t from public.tournaments where id = p_tournament for update;
  else select * into t from public.tournaments where id = p_tournament; end if;
  if not found then raise exception 'Akce neexistuje.'; end if;
  if t.kind <> 'event' or t.event_type <> 'ripper' then raise exception 'Tohle není Ripper.'; end if;
  return t;
end $$;
revoke execute on function public.bbx_ripper(uuid, boolean) from public, anon, authenticated;

create or replace function public.bbx_ripper_judge_ok(p_tournament uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.bbx_privileged() or public.bbx_my_level() >= 1 or public.bbx_can_manage(p_tournament)
$$;
revoke execute on function public.bbx_ripper_judge_ok(uuid) from public, anon, authenticated;

-- výsledky hráčů: pokusy (clean = rpm, lost = 0), nejlepší, součet, pořadí podle bodování akce
create or replace function public.bbx_ripper_rank(p_tournament uuid)
returns table (reg_id uuid, attempts int, best int, total int, arr int[], place int)
language sql stable security definer set search_path = public as $$
  with t as (select * from public.tournaments where id = p_tournament),
  res as (select s.reg_id, s.attempt, case when s.kind = 'clean' then s.rpm else 0 end as v
            from public.ripper_shots s where s.tournament_id = p_tournament and s.kind in ('clean','lost')),
  agg as (select r.reg_id, count(*)::int as attempts, max(r.v)::int as best, sum(r.v)::int as total,
                 array_agg(r.v order by r.v desc) as arr
            from res r join public.registrations g on g.id = r.reg_id and g.status = 'active'
           group by r.reg_id)
  select a.reg_id, a.attempts, a.best, a.total, a.arr,
         (case when (select ripper_scoring from t) = 'best'
               then rank() over (order by a.arr desc)
               else rank() over (order by a.total desc, a.arr desc) end)::int
    from agg a
$$;
revoke execute on function public.bbx_ripper_rank(uuid) from public, anon, authenticated;

-- stav jedné návštěvy (pro BBXST)
create or replace function public.bbx_ripper_run_json(p_run uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', r.id, 'tournament_id', r.tournament_id, 'arena', r.arena, 'status', r.status, 'judge_id', r.judge_id,
    'judge_nick', (select nick from public.profiles where id = r.judge_id),
    'reg_id', g.id, 'nick', g.nick, 'bey', g.bey1, 'user_id', g.user_id,
    'launches', t.ripper_launches, 'scoring', t.ripper_scoring, 'launcher', t.ripper_launcher, 'event', t.name,
    'done', (select count(*) from public.ripper_shots s where s.run_id = r.id and s.kind in ('clean','lost')),
    'warns', (select count(*) from public.ripper_shots s where s.run_id = r.id and s.kind = 'warn'
               and s.attempt = 1 + (select count(*) from public.ripper_shots x where x.run_id = r.id and x.kind in ('clean','lost'))),
    'shots', coalesce((select jsonb_agg(jsonb_build_object('attempt', s.attempt, 'kind', s.kind, 'rpm', s.rpm, 'launcher', s.launcher) order by s.id)
                         from public.ripper_shots s where s.run_id = r.id), '[]'::jsonb))
    from public.ripper_runs r join public.registrations g on g.id = r.reg_id join public.tournaments t on t.id = r.tournament_id
   where r.id = p_run
$$;
revoke execute on function public.bbx_ripper_run_json(uuid) from public, anon, authenticated;

-- návštěva, kterou smím zapisovat (judge návštěvy nebo organizátor), zamčená
create or replace function public.bbx_ripper_run_lock(p_run uuid) returns public.ripper_runs
language plpgsql security definer set search_path = public as $$
declare r public.ripper_runs; t public.tournaments;
begin
  select * into r from public.ripper_runs where id = p_run for update;
  if not found then raise exception 'Hráč už u arény není (návštěvu někdo zrušil).'; end if;
  t := public.bbx_ripper(r.tournament_id);
  if t.status <> 'show' then raise exception 'Ripper neběží.'; end if;
  if r.status <> 'live' then raise exception 'Výsledek tohohle hráče je už odeslaný.'; end if;
  if not (public.bbx_privileged() or r.judge_id = auth.uid() or public.bbx_can_manage(r.tournament_id)) then
    raise exception 'Hráče u arény % teď judguje někdo jiný.', r.arena;
  end if;
  return r;
end $$;
revoke execute on function public.bbx_ripper_run_lock(uuid) from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  RPC – řízení akce
-- ════════════════════════════════════════════════════════════════════
create or replace function public.ripper_start(p_tournament uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t public.tournaments;
begin
  t := public.bbx_require_manager(p_tournament);
  perform public.bbx_ripper(p_tournament);
  if t.status <> 'registration' then raise exception 'Ripper už běží nebo skončil.'; end if;
  if not exists (select 1 from public.registrations where tournament_id = t.id and status = 'active') then
    raise exception 'Nikdo se zatím nepřihlásil.';
  end if;
  update public.registrations r set seed = x.n, final_place = null
    from (select id, row_number() over (order by random())::int as n from public.registrations
           where tournament_id = t.id and status = 'active') x
   where r.id = x.id;
  update public.tournaments set status = 'show', started_at = now() where id = t.id;
end $$;
grant execute on function public.ripper_start(uuid) to authenticated;

-- hráč bez telefonu (i během akce – zařadí se na konec fronty)
create or replace function public.ripper_add(p_tournament uuid, p_nick text, p_deck jsonb default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tournaments; rid uuid; s int;
begin
  t := public.bbx_require_manager(p_tournament);
  perform public.bbx_ripper(p_tournament);
  if t.status not in ('registration','show') then raise exception 'Ripper už skončil.'; end if;
  if t.status = 'show' then
    select coalesce(max(seed), 0) + 1 into s from public.registrations where tournament_id = t.id;
  end if;
  insert into public.registrations (tournament_id, user_id, nick, deck, status, seed)
  values (t.id, null, p_nick, p_deck, 'active', s) returning id into rid;
  return rid;
end $$;
grant execute on function public.ripper_add(uuid, text, jsonb) to authenticated;

-- vyřadit / vrátit hráče (ne toho, kdo je právě u arény)
create or replace function public.ripper_drop(p_tournament uuid, p_reg uuid, p_drop boolean) returns void
language plpgsql security definer set search_path = public as $$
declare t public.tournaments; s int;
begin
  t := public.bbx_require_manager(p_tournament);
  perform public.bbx_ripper(p_tournament);
  if t.status not in ('registration','show') then raise exception 'Ripper už skončil.'; end if;
  if exists (select 1 from public.ripper_runs where reg_id = p_reg and status = 'live') then
    raise exception 'Hráč je právě u arény – nejdřív ho judge odešle nebo přeskočí.';
  end if;
  -- vrácený hráč jde během akce na konec fronty (pokud ještě nepálil)
  if not p_drop and t.status = 'show' and not exists (select 1 from public.ripper_runs where reg_id = p_reg) then
    select coalesce(max(seed), 0) + 1 into s from public.registrations where tournament_id = t.id;
  end if;
  update public.registrations set status = case when p_drop then 'dropped' else 'active' end, seed = coalesce(s, seed)
   where id = p_reg and tournament_id = t.id;
end $$;
grant execute on function public.ripper_drop(uuid, uuid, boolean) to authenticated;

-- vyhlášení: umístění podle bodování, akce končí
create or replace function public.ripper_finish(p_tournament uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t public.tournaments; a int;
begin
  t := public.bbx_require_manager(p_tournament);
  perform public.bbx_ripper(p_tournament);
  if t.status <> 'show' then raise exception 'Ripper neběží.'; end if;
  select arena into a from public.ripper_runs where tournament_id = t.id and status = 'live' order by arena limit 1;
  if a is not null then raise exception 'U arény % se ještě pálí – judge musí výsledek odeslat nebo hráče přeskočit.', a; end if;
  update public.registrations set final_place = null where tournament_id = t.id;
  update public.registrations r set final_place = k.place from public.bbx_ripper_rank(t.id) k where r.id = k.reg_id;
  update public.tournaments set status = 'finished', finished_at = now() where id = t.id;
end $$;
grant execute on function public.ripper_finish(uuid) to authenticated;

-- ════════════════════════════════════════════════════════════════════
--  RPC – judge u arény (BBXST)
-- ════════════════════════════════════════════════════════════════════
-- vezmi arénu: rozpracovaného hráče (můj, nebo převzetí), jinak dalšího z fronty (push „jdi k aréně“)
create or replace function public.ripper_call(p_tournament uuid, p_arena int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t public.tournaments; r public.ripper_runs; nx public.registrations;
begin
  t := public.bbx_ripper(p_tournament, true);
  if not public.bbx_ripper_judge_ok(t.id) then raise exception 'Tohle může jen judge.'; end if;
  if t.status = 'registration' then raise exception 'Ripper ještě nezačal.'; end if;
  if t.status <> 'show' then raise exception 'Ripper už skončil.'; end if;
  if p_arena is null or p_arena < 1 or p_arena > t.arena_count then raise exception 'Aréna % neexistuje.', p_arena; end if;
  perform public.bbx_set_privileged();
  -- už mám hráče u jiné arény → nejdřív ho dokonči
  select * into r from public.ripper_runs where tournament_id = t.id and status = 'live' and judge_id = auth.uid() and arena <> p_arena limit 1;
  if found then raise exception 'U arény % máš rozpracovaného hráče – nejdřív ho dokonči.', r.arena; end if;
  select * into r from public.ripper_runs where tournament_id = t.id and arena = p_arena and status = 'live';
  if found then
    if r.judge_id is distinct from auth.uid() then update public.ripper_runs set judge_id = auth.uid() where id = r.id; end if;
    return public.bbx_ripper_run_json(r.id);
  end if;
  select g.* into nx from public.registrations g
   where g.tournament_id = t.id and g.status = 'active' and g.seed is not null
     and not exists (select 1 from public.ripper_runs x where x.reg_id = g.id)
   order by g.seed limit 1 for update skip locked;
  if nx.id is null then return null; end if;
  insert into public.ripper_runs (tournament_id, reg_id, arena, judge_id) values (t.id, nx.id, p_arena, auth.uid()) returning * into r;
  if nx.user_id is not null then
    perform public.bbx_push(array[nx.user_id], 'Ripper: jsi na řadě!', 'Jdi k aréně ' || p_arena || ' – ' || t.name,
                            '#/t/' || t.id || '/me', 'rp-' || r.id);
  end if;
  return public.bbx_ripper_run_json(r.id);
end $$;
grant execute on function public.ripper_call(uuid, int) to authenticated;

-- odpal: clean (rpm z Battle Passu) nebo warn (není clean launch; 3. warning = pokus ztracen);
-- odpalovač: u akce „both“ ho u clean odpalu vybírá judge, jinak se doplní podle akce
drop function if exists public.ripper_shot(uuid, text, int, uuid);
create or replace function public.ripper_shot(p_run uuid, p_kind text, p_rpm int default null, p_client uuid default null, p_launcher text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.ripper_runs; t public.tournaments; att int; w int; l text;
begin
  if p_client is not null and exists (select 1 from public.ripper_shots where client_id = p_client) then
    return public.bbx_ripper_run_json(p_run);       -- znovu poslaný odpal (offline fronta)
  end if;
  r := public.bbx_ripper_run_lock(p_run);
  select * into t from public.tournaments where id = r.tournament_id;
  select count(*) + 1 into att from public.ripper_shots where run_id = r.id and kind in ('clean','lost');
  if att > t.ripper_launches then raise exception 'Všechny pokusy jsou hotové – odešli výsledek.'; end if;
  l := case when t.ripper_launcher <> 'both' then t.ripper_launcher when p_launcher in ('winder','string') then p_launcher end;
  if p_kind = 'clean' then
    if p_rpm is null or p_rpm < 100 or p_rpm > 40000 then raise exception 'Neplatná hodnota odpalu.'; end if;
    if l is null then raise exception 'Vyber, na čem hráč odpaloval (winder / string).'; end if;
    insert into public.ripper_shots (run_id, tournament_id, reg_id, attempt, kind, rpm, launcher, client_id)
    values (r.id, r.tournament_id, r.reg_id, att, 'clean', p_rpm, l, p_client);
  elsif p_kind = 'warn' then
    insert into public.ripper_shots (run_id, tournament_id, reg_id, attempt, kind, launcher, client_id)
    values (r.id, r.tournament_id, r.reg_id, att, 'warn', l, p_client);
    select count(*) into w from public.ripper_shots where run_id = r.id and kind = 'warn' and attempt = att;
    if w >= 3 then
      insert into public.ripper_shots (run_id, tournament_id, reg_id, attempt, kind) values (r.id, r.tournament_id, r.reg_id, att, 'lost');
    end if;
  else
    raise exception 'Neznámý druh odpalu.';
  end if;
  return public.bbx_ripper_run_json(r.id);
end $$;
grant execute on function public.ripper_shot(uuid, text, int, uuid, text) to authenticated;

-- zpět: smaže poslední záznam (ztracený pokus i s posledním warningem)
create or replace function public.ripper_undo(p_run uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.ripper_runs; s public.ripper_shots;
begin
  r := public.bbx_ripper_run_lock(p_run);
  select * into s from public.ripper_shots where run_id = r.id order by id desc limit 1;
  if s.id is null then raise exception 'Není co vracet.'; end if;
  delete from public.ripper_shots where id = s.id;
  if s.kind = 'lost' then
    delete from public.ripper_shots where id = (select id from public.ripper_shots where run_id = r.id and kind = 'warn' and attempt = s.attempt order by id desc limit 1);
  end if;
  return public.bbx_ripper_run_json(r.id);
end $$;
grant execute on function public.ripper_undo(uuid) to authenticated;

-- odeslat výsledek hráče (všechny pokusy hotové) → vrátí, kdo je další na řadě
create or replace function public.ripper_finish_run(p_run uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.ripper_runs; t public.tournaments; n int; nx public.registrations;
begin
  r := public.bbx_ripper_run_lock(p_run);
  select * into t from public.tournaments where id = r.tournament_id;
  select count(*) into n from public.ripper_shots where run_id = r.id and kind in ('clean','lost');
  if n < t.ripper_launches then raise exception 'Hráč má hotové % z % pokusů.', n, t.ripper_launches; end if;
  perform public.bbx_set_privileged();
  update public.ripper_runs set status = 'done', finished_at = now() where id = r.id;
  select g.* into nx from public.registrations g
   where g.tournament_id = t.id and g.status = 'active' and g.seed is not null
     and not exists (select 1 from public.ripper_runs x where x.reg_id = g.id)
   order by g.seed limit 1;
  return jsonb_build_object('next', case when nx.id is null then null else jsonb_build_object('reg_id', nx.id, 'nick', nx.nick) end);
end $$;
grant execute on function public.ripper_finish_run(uuid) to authenticated;

-- hráč nepřišel / judge ho pustí: návštěva bez odpalů zmizí a hráč jde na konec fronty
create or replace function public.ripper_skip(p_run uuid) returns void
language plpgsql security definer set search_path = public as $$
declare r public.ripper_runs; s int;
begin
  r := public.bbx_ripper_run_lock(p_run);
  if exists (select 1 from public.ripper_shots where run_id = r.id and kind in ('clean','lost')) then
    raise exception 'Hráč už má odpaly – dokonči ho, nebo je vrať tlačítkem ZPĚT.';
  end if;
  perform public.bbx_set_privileged();
  delete from public.ripper_runs where id = r.id;
  select coalesce(max(seed), 0) + 1 into s from public.registrations where tournament_id = r.tournament_id;
  update public.registrations set seed = s where id = r.reg_id;
end $$;
grant execute on function public.ripper_skip(uuid) to authenticated;

-- moje rozpracovaná návštěva (obnova BBXST)
create or replace function public.ripper_my_run(p_tournament uuid default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select public.bbx_ripper_run_json(r.id) from public.ripper_runs r join public.tournaments t on t.id = r.tournament_id
   where r.status = 'live' and r.judge_id = auth.uid() and auth.uid() is not null and t.status = 'show'
     and (p_tournament is null or r.tournament_id = p_tournament)
   order by r.created_at desc limit 1
$$;
grant execute on function public.ripper_my_run(uuid) to authenticated;

-- běžící Rippery (výběr v BBXST)
create or replace function public.ripper_live_events() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'arena_count', t.arena_count) order by t.started_at desc), '[]'::jsonb)
    from public.tournaments t where t.kind = 'event' and t.event_type = 'ripper' and t.status = 'show'
     and public.bbx_ripper_judge_ok(t.id)
$$;
grant execute on function public.ripper_live_events() to authenticated;

-- ════════════════════════════════════════════════════════════════════
--  ripper_state – vše pro BBXU, TV i BBXST (čte každý)
-- ════════════════════════════════════════════════════════════════════
create or replace function public.ripper_state(p_tournament uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare t public.tournaments;
begin
  t := public.bbx_ripper(p_tournament);
  return (with rk as (select * from public.bbx_ripper_rank(t.id)),
    sh as (select s.reg_id, jsonb_agg(jsonb_build_object('attempt', s.attempt, 'kind', s.kind, 'rpm', s.rpm, 'launcher', s.launcher) order by s.id) as shots,
                  count(*) filter (where s.kind = 'warn') as warns
             from public.ripper_shots s where s.tournament_id = t.id group by s.reg_id),
    pl as (select g.id, g.user_id, g.nick, g.bey1, g.seed, g.status, g.final_place, g.created_at, p.avatar,
                  (p.nick is not null and not coalesce(u.is_anonymous, false)) as has_account,
                  r.id as run_id, r.arena, r.status as run_status, r.judge_id, jp.nick as judge_nick, r.finished_at,
                  rk.attempts, rk.best, rk.total, rk.place, sh.shots, sh.warns
             from public.registrations g
             left join public.profiles p on p.id = g.user_id
             left join auth.users u on u.id = g.user_id
             left join public.ripper_runs r on r.reg_id = g.id
             left join public.profiles jp on jp.id = r.judge_id
             left join rk on rk.reg_id = g.id
             left join sh on sh.reg_id = g.id
            where g.tournament_id = t.id)
    select jsonb_build_object(
      'now', now(),
      'event', jsonb_build_object('id', t.id, 'name', t.name, 'status', t.status, 'arena_count', t.arena_count,
                 'launches', t.ripper_launches, 'scoring', t.ripper_scoring, 'launcher', t.ripper_launcher, 'bey', t.ripper_bey, 'max_players', t.max_players),
      'players', coalesce((select jsonb_agg(jsonb_build_object(
          'id', id, 'user_id', user_id, 'nick', nick, 'bey', bey1, 'seed', seed, 'status', status, 'avatar', avatar,
          'has_account', has_account, 'place', coalesce(final_place, place), 'best', best, 'total', total, 'attempts', attempts,
          'run', case when run_id is null then null else jsonb_build_object('id', run_id, 'arena', arena, 'status', run_status,
                    'judge_id', judge_id, 'judge_nick', judge_nick, 'finished_at', finished_at) end,
          'shots', coalesce(shots, '[]'::jsonb), 'warns', coalesce(warns, 0))
          order by seed nulls last, created_at) from pl), '[]'::jsonb),
      'queue', coalesce((select jsonb_agg(id order by seed) from pl
                          where status = 'active' and seed is not null and run_id is null), '[]'::jsonb),
      'me', (select id from pl where user_id = auth.uid() and auth.uid() is not null limit 1)));
end $$;
grant execute on function public.ripper_state(uuid) to anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  Ripper stats: iron_arms (nejsilnější odpal), gentle (nejslabší clean odpal),
--  tornado (odpaly ≥ 14 000 RPM, tajný). Jen skončené Rippery, hráči s účtem, sezóna = rok akce.
-- ════════════════════════════════════════════════════════════════════
create or replace function public.bbx_ripper_stat_values(p_season int)
returns table (user_id uuid, key text, value int)
language sql stable security definer set search_path = public as $$
  with s as (select g.user_id, s.rpm from public.ripper_shots s
               join public.tournaments t on t.id = s.tournament_id
               join public.registrations g on g.id = s.reg_id
              where s.kind = 'clean' and t.kind = 'event' and t.event_type = 'ripper' and t.status = 'finished'
                and g.user_id is not null and not g.is_bot
                and (p_season is null or extract(year from coalesce(t.starts_at, t.created_at))::int = p_season))
  select user_id, 'iron_arms', max(rpm)::int from s group by 1
  union all select user_id, 'gentle', min(rpm)::int from s group by 1
  union all select user_id, 'tornado', count(*)::int from s where rpm >= 14000 group by 1
$$;
revoke execute on function public.bbx_ripper_stat_values(int) from public, anon, authenticated;

-- všechny počítadla (turnaje + Ripper); s filtrem ligy jen turnaje
create or replace function public.bbx_stat_values_all(p_season int, p_league uuid)
returns table (user_id uuid, key text, value int)
language sql stable security definer set search_path = public as $$
  select * from public.bbx_stat_values(p_season, p_league)
  union all select * from public.bbx_ripper_stat_values(p_season) where p_league is null
$$;
revoke execute on function public.bbx_stat_values_all(int, uuid) from public, anon, authenticated;

-- řazení: Gentle vede nejnižší hodnota, ostatní nejvyšší
create or replace function public.bbx_stat_sortval(p_key text, p_value int) returns int
language sql immutable set search_path = public as $$
  select case when p_key = 'gentle' then -p_value else p_value end
$$;
revoke execute on function public.bbx_stat_sortval(text, int) from public, anon, authenticated;

create or replace function public.stat_seasons() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(y order by y desc), '[]'::jsonb) from (
    select distinct extract(year from coalesce(starts_at, created_at))::int as y
      from public.tournaments where status = 'finished'
       and (kind = 'tournament' or (kind = 'event' and event_type = 'ripper'))) s
$$;
grant execute on function public.stat_seasons() to anon, authenticated;

create or replace function public.stats_ladder(p_season int default null, p_region text default null,
                                               p_league uuid default null, p_limit int default 10) returns jsonb
language sql stable security definer set search_path = public as $$
  with lim as (select least(greatest(coalesce(p_limit, 10), 1), 50) as n),
  pl as (select * from public.bbx_stat_players(p_region)),
  r as (select v.key, v.value, pl.id, pl.nick, pl.avatar, pl.region,
               rank() over (partition by v.key order by public.bbx_stat_sortval(v.key, v.value) desc) as rk,
               row_number() over (partition by v.key order by public.bbx_stat_sortval(v.key, v.value) desc, pl.nick) as rn
          from public.bbx_stat_values_all(p_season, p_league) v join pl on pl.id = v.user_id where v.value > 0),
  gm as (select * from public.bbx_stat_games(p_season, p_league)),
  gj as (select jsonb_build_object('game', game_id, 'tournament_id', tournament_id, 'tournament', t_name, 'at', played_at,
                  'secs', secs, 'w_user', w_user, 'l_user', l_user, 'w_nick', w_nick, 'l_nick', l_nick,
                  'w_score', w_score, 'l_score', l_score) as j, secs, w_user, l_user from gm)
  select jsonb_build_object(
    'counters', coalesce((select jsonb_object_agg(key, rows) from (
        select key, jsonb_agg(jsonb_build_object('user', id, 'nick', nick, 'avatar', avatar, 'region', region,
                                                 'value', value, 'rank', rk) order by rk, nick) as rows
          from r where rn <= (select n from lim) group by key) q), '{}'::jsonb),
    'me', coalesce((select jsonb_object_agg(key, jsonb_build_object('value', value, 'rank', rk)) from r where id = auth.uid()), '{}'::jsonb),
    'blitz', coalesce((select jsonb_agg(j order by secs) from (
        select j, secs from gj where w_user in (select id from pl) order by secs limit (select n from lim)) q), '[]'::jsonb),
    'tyt', coalesce((select jsonb_agg(j order by secs desc) from (
        select j, secs from gj where w_user in (select id from pl) or l_user in (select id from pl)
         order by secs desc limit (select n from lim)) q), '[]'::jsonb))
$$;
grant execute on function public.stats_ladder(int, text, uuid, int) to anon, authenticated;

create or replace function public.player_stat_ranks(p_user uuid, p_season int default null) returns jsonb
language sql stable security definer set search_path = public as $$
  with pl as (select * from public.bbx_stat_players(null)),
  r as (select v.key, v.value, v.user_id, rank() over (partition by v.key order by public.bbx_stat_sortval(v.key, v.value) desc) as rk
          from public.bbx_stat_values_all(p_season, null) v
         where v.value > 0 and (v.user_id in (select id from pl) or v.user_id = p_user)),
  gm as (select * from public.bbx_stat_games(p_season, null)),
  fast as (select game_id, w_user, secs, rank() over (order by secs) as rk from gm where w_user in (select id from pl)),
  slow as (select game_id, w_user, l_user, secs, rank() over (order by secs desc) as rk
             from gm where w_user in (select id from pl) or l_user in (select id from pl))
  select jsonb_build_object(
    'values', coalesce((select jsonb_object_agg(key, jsonb_build_object('value', value,
                 'rank', case when p_user in (select id from pl) then rk end)) from r where user_id = p_user), '{}'::jsonb),
    'blitz', (select jsonb_build_object('rank', min(rk), 'secs', min(secs)) from fast where w_user = p_user and rk <= 3 having count(*) > 0),
    'tyt', (select jsonb_build_object('rank', min(rk), 'secs', max(secs)) from slow where p_user in (w_user, l_user) and rk <= 3 having count(*) > 0))
$$;
grant execute on function public.player_stat_ranks(uuid, int) to anon, authenticated;
