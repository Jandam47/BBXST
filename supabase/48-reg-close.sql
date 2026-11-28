-- ════════════════════════════════════════════════════════════════════
--  48 – Odpočet do konce registrace (zamčení přihlášek)
--
--  tournaments.reg_close_at: kdy se zamknou přihlášky (null = otevřené). Nastavuje jen organizátor přes
--  reg_close_set(akce, minuty): minuty > 0 = odpočet, 0 = zamknout hned, null = odemknout.
--  Po vypršení se hráč nepřihlásí ani nezmění beyblady (odhlásit se může); organizátor hráče přidává dál.
--  BBXU ukazuje odpočet v záhlaví akce, v Řízení a velký na TV. Komunitní trénink se nezamyká.
--  Spouštěj celé v Supabase SQL Editoru. Jde spustit opakovaně.
-- ════════════════════════════════════════════════════════════════════

alter table public.tournaments add column if not exists reg_close_at timestamptz;

-- reg_close_at mění jen RPC
create or replace function public.bbx_protect_reg_close() returns trigger
language plpgsql set search_path = public as $$
begin
  if not public.bbx_privileged() then
    if tg_op = 'INSERT' then new.reg_close_at := null;
    else new.reg_close_at := old.reg_close_at; end if;
  end if;
  return new;
end $$;
revoke execute on function public.bbx_protect_reg_close() from public, anon, authenticated;
drop trigger if exists bbx_protect_reg_close on public.tournaments;
create trigger bbx_protect_reg_close before insert or update on public.tournaments
  for each row execute function public.bbx_protect_reg_close();

-- zamčená registrace: nová přihláška ani změna decku (organizátor může vždy)
create or replace function public.bbx_reg_close_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare t public.tournaments;
begin
  if public.bbx_privileged() then return new; end if;
  if tg_op = 'UPDATE' and new.deck is not distinct from old.deck then return new; end if;
  select * into t from public.tournaments where id = new.tournament_id;
  if t.status = 'registration' and t.reg_close_at is not null and t.reg_close_at <= now()
     and not public.bbx_can_manage(t.id) then
    raise exception 'Registrace je uzavřená – pořadatel přihlášky zamkl.';
  end if;
  return new;
end $$;
revoke execute on function public.bbx_reg_close_guard() from public, anon, authenticated;
drop trigger if exists bbx_reg_close_guard on public.registrations;
create trigger bbx_reg_close_guard before insert or update on public.registrations
  for each row execute function public.bbx_reg_close_guard();

-- odpočet / zamknout hned / odemknout
create or replace function public.reg_close_set(p_tournament uuid, p_minutes int) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare t public.tournaments; v_at timestamptz;
begin
  t := public.bbx_require_manager(p_tournament);
  if t.status <> 'registration' then raise exception 'Registrace už skončila – akce běží nebo je ukončená.'; end if;
  if t.event_type = 'community' then raise exception 'Komunitní trénink se nezamyká.'; end if;
  if p_minutes is not null and (p_minutes < 0 or p_minutes > 1440) then raise exception 'Odpočet může mít 1 až 1440 minut.'; end if;
  v_at := case when p_minutes is null then null when p_minutes = 0 then now() else now() + make_interval(mins => p_minutes) end;
  perform public.bbx_set_privileged();
  update public.tournaments set reg_close_at = v_at where id = t.id;
  return v_at;
end $$;
grant execute on function public.reg_close_set(uuid, int) to authenticated;
