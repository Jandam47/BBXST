-- ════════════════════════════════════════════════════════════════════
--  55: Trumfy zatím jen pro adminy (testování)
--  Zakládat, připojit se, odveta i přehled jen admin 3+ (bbx_my_level() >= 3). Ostatní hrát nemůžou,
--  rozehrané hry adminů dohrají (tah / vzdání hlídá jen účast ve hře).
--  Otevřít všem = vrátit bbx_trump_need_account a trump_lobby z 54 (a UI v js/views/trumfy.js, players.js, help.js).
--  Idempotentní.
-- ════════════════════════════════════════════════════════════════════

create or replace function public.bbx_trump_need_account() returns uuid
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null or public.bbx_is_anon() then raise exception 'Trumfy můžou hrát hráči s účtem.'; end if;
  if public.bbx_my_level() < 3 then raise exception 'Trumfy zatím testujeme – jsou jen pro adminy.'; end if;
  return auth.uid();
end $$;
revoke execute on function public.bbx_trump_need_account() from public, anon, authenticated;

-- přehled: jen admin (ostatním prázdno)
create or replace function public.trump_lobby() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null or public.bbx_my_level() < 3 then
    return jsonb_build_object('mine', '[]'::jsonb, 'open', '[]'::jsonb, 'stats', null);
  end if;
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
