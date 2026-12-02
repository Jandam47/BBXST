-- ════════════════════════════════════════════════════════════════════
--  49: Oblíbené díly (blade, ratchet, bit, CX díly)
--  BBXST SETUP na tréninku: ★ u dílu → kolečko oblíbených dílů té kategorie, tam i přidávání / odebírání.
--  BBXU: ★ Choose wheel v profilu → Oblíbené díly (#/oblibene?tab=dily).
--  Jen vlastní řádky, jen účet (ne host). Název dílu se srovná na oficiální (bey_parts), max 120 dílů.
--  Idempotentní.
-- ════════════════════════════════════════════════════════════════════

create table if not exists public.fav_parts (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users on delete cascade,
  category    text not null,
  name        text not null,
  created_at  timestamptz not null default now()
);
create index if not exists fav_parts_user on public.fav_parts (user_id, category, created_at);

alter table public.fav_parts enable row level security;
drop policy if exists fav_parts_own on public.fav_parts;
create policy fav_parts_own on public.fav_parts for all to authenticated
  using (user_id = auth.uid() and not public.bbx_is_anon())
  with check (user_id = auth.uid() and not public.bbx_is_anon());
revoke all on public.fav_parts from anon;
grant select, insert, update, delete on public.fav_parts to authenticated;

-- vlastník, oficiální název a kategorie z katalogu, bez duplicit, limit
create or replace function public.bbx_fav_part_fill() returns trigger
language plpgsql security definer set search_path = public as $$
declare p public.bey_parts; cats text[];
begin
  if tg_op = 'INSERT' then
    if not public.bbx_privileged() then new.user_id := auth.uid(); end if;
    if (select count(*) from public.fav_parts where user_id = new.user_id) >= 120 then
      raise exception 'Maximálně 120 oblíbených dílů – nějaký odeber.';
    end if;
    new.created_at := now();
  else
    new.user_id := old.user_id; new.created_at := old.created_at;
  end if;
  -- main / metal blade jsou v BBXU jedno pole → hledá se v obou
  cats := case when new.category in ('main_blade', 'metal_blade') then array['main_blade', 'metal_blade'] else array[new.category] end;
  if new.category is null or not (new.category = any(array['blade','lock_chip','main_blade','metal_blade','over_blade','assist_blade','ratchet','bit'])) then
    raise exception 'Neznámý druh dílu.';
  end if;
  p := public.bbx_part(cats, new.name, 'díl');
  new.category := p.category;
  new.name := p.name;
  if exists (select 1 from public.fav_parts where user_id = new.user_id and category = new.category
               and lower(name) = lower(new.name) and id is distinct from new.id) then
    raise exception 'Díl % už máš v oblíbených.', new.name;
  end if;
  return new;
end $$;
revoke execute on function public.bbx_fav_part_fill() from public, anon, authenticated;
drop trigger if exists bbx_fav_part_fill on public.fav_parts;
create trigger bbx_fav_part_fill before insert or update on public.fav_parts
  for each row execute function public.bbx_fav_part_fill();

create unique index if not exists fav_parts_uniq on public.fav_parts (user_id, category, lower(name));
