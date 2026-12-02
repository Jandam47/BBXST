-- ════════════════════════════════════════════════════════════════════
--  51: Trénink – síla odpalu z Battle Passu u souboje (RECORD MODE v BBXST)
--  training_battles.p1_rpm / p2_rpm = odpal hráče vlevo / vpravo (z pohledu p1/p2 dvojice).
--  Zapisuje každý hráč jen svůj odpal: training_launch(výzva, pořadí souboje, rpm) – souboj mohl zapsat
--  kterýkoli telefon. training_state vrací r1 / r2 u soubojů, training_history odpaly u soubojů
--  a v přehledu nahoře (nejsilnější, nejslabší, průměr).
--  Idempotentní.
-- ════════════════════════════════════════════════════════════════════

alter table public.training_battles add column if not exists p1_rpm int;
alter table public.training_battles add column if not exists p2_rpm int;

-- můj odpal k souboji (jen hráč dvojice, ne judge)
create or replace function public.training_launch(p_match uuid, p_seq int, p_rpm int) returns boolean
language plpgsql security definer set search_path = public as $$
declare m public.training_matches; me uuid; n int;
begin
  m := public.bbx_tmatch(p_match, false);
  select id into me from public.registrations where id in (m.p1_reg, m.p2_reg) and user_id = auth.uid() limit 1;
  if me is null then raise exception 'Odpal zapisuje jen hráč dvojice.'; end if;
  if p_rpm is null or p_rpm not between 100 and 30000 then raise exception 'Neplatná síla odpalu.'; end if;
  if me = m.p1_reg then
    update public.training_battles set p1_rpm = p_rpm where match_id = m.id and seq = p_seq;
  else
    update public.training_battles set p2_rpm = p_rpm where match_id = m.id and seq = p_seq;
  end if;
  get diagnostics n = row_count;
  return n > 0;
end $$;
revoke execute on function public.training_launch(uuid, int, int) from public, anon;
grant execute on function public.training_launch(uuid, int, int) to authenticated;

-- stav dvojice pro BBXST (z 50) + odpaly u soubojů aktuální hry
create or replace function public.training_state(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare m public.training_matches; g record; me uuid;
begin
  m := public.bbx_tmatch(p_match, false);
  select * into g from public.bbx_tgame(m.id);
  select id into me from public.registrations where id in (m.p1_reg, m.p2_reg) and user_id = auth.uid() limit 1;
  return jsonb_build_object(
    'id', m.id, 'tournament_id', m.tournament_id, 'status', m.status, 'settings', m.settings, 'last_seq', m.last_seq,
    'me', case when me = m.p1_reg then 1 when me = m.p2_reg then 2 else 0 end,
    'judge', (select jsonb_build_object('user_id', p.id, 'nick', p.nick) from public.profiles p where p.id = m.judge_id),
    'p1', (select jsonb_build_object('reg', r.id, 'nick', r.nick, 'user_id', r.user_id) from public.registrations r where r.id = m.p1_reg),
    'p2', (select jsonb_build_object('reg', r.id, 'nick', r.nick, 'user_id', r.user_id) from public.registrations r where r.id = m.p2_reg),
    'challenger', (select r.user_id from public.registrations r where r.id = m.p1_reg),
    'left_by', (select jsonb_build_object('reg', r.id, 'nick', r.nick) from public.registrations r where r.id = m.left_by),
    'busy', (select o.nick from public.training_matches n
               join public.registrations o on o.id = case when n.p1_reg = me then n.p2_reg else n.p1_reg end
              where me is not null and n.id <> m.id and n.status = 'active' and me in (n.p1_reg, n.p2_reg)
              order by n.updated_at desc limit 1),
    'decks', jsonb_build_object('p1', public.bbx_lineup(m.p1_reg), 'p2', public.bbx_lineup(m.p2_reg)),
    'tournament', (select jsonb_build_object('name', t.name, 'status', t.status) from public.tournaments t where t.id = m.tournament_id),
    'game', jsonb_build_object('no', g.game_no, 's1', g.s1, 's2', g.s2),
    'games', coalesce((select jsonb_agg(jsonb_build_object('no', x.game_no, 's1', x.s1, 's2', x.s2) order by x.game_no) from (
               select b.game_no, sum(pts) filter (where scorer_slot = 1) as s1, sum(pts) filter (where scorer_slot = 2) as s2
                 from public.training_battles b where b.match_id = m.id group by b.game_no) x), '[]'),
    'battles', coalesce((select jsonb_agg(jsonb_build_object('seq', b.seq, 'game', b.game_no, 'slot', b.scorer_slot, 'pts', b.pts,
                 'finish', b.finish, 'p1_bey', b.p1_bey, 'p2_bey', b.p2_bey, 'r1', b.p1_rpm, 'r2', b.p2_rpm) order by b.seq)
               from public.training_battles b where b.match_id = m.id and b.game_no = g.game_no), '[]'));
end $$;

-- přehled odpalů: nejsilnější / nejslabší (s hráčem a beyem), průměr, počet
create or replace function public.bbx_launch_summary(p_rows jsonb) returns jsonb
language sql immutable set search_path = public as $$
  with r as (select (x->>'rpm')::int as rpm, x->>'nick' as nick, x->>'bey' as bey
               from jsonb_array_elements(coalesce(p_rows, '[]')) x where (x->>'rpm') is not null)
  select case when count(*) = 0 then null else jsonb_build_object(
    'n', count(*), 'avg', round(avg(rpm))::int,
    'max', (select jsonb_build_object('rpm', rpm, 'nick', nick, 'bey', bey) from r order by rpm desc limit 1),
    'min', (select jsonb_build_object('rpm', rpm, 'nick', nick, 'bey', bey) from r order by rpm asc limit 1)) end
  from r
$$;
revoke execute on function public.bbx_launch_summary(jsonb) from public, anon, authenticated;

-- historie (ze 14) + odpaly: u souboje rpm / opp_rpm, v přehledu launch {n, avg, max, min}
create or replace function public.training_history(p_tournament uuid, p_scope text default 'me') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me uuid;
begin
  perform public.bbx_training(p_tournament);
  if p_scope = 'all' then
    return (with b as (select tb.*, m.p1_reg, m.p2_reg from public.training_battles tb
                         join public.training_matches m on m.id = tb.match_id where tb.tournament_id = p_tournament)
      select jsonb_build_object(
        'scope', 'all',
        'totals', jsonb_build_object('battles', count(*), 'matches', count(distinct match_id),
                    'players', (select count(distinct x) from (select p1_reg as x from b union select p2_reg from b) u),
                    'points', coalesce(sum(pts), 0), 'draws', count(*) filter (where scorer_slot = 0),
                    'given', public.bbx_finish_counts(jsonb_agg(jsonb_build_object('finish', finish, 'pts', pts)) filter (where scorer_slot <> 0)),
                    'launch', public.bbx_launch_summary((select jsonb_agg(jsonb_build_object('rpm', s.rpm, 'bey', s.bey,
                                  'nick', (select nick from public.registrations r where r.id = s.reg)))
                       from b cross join lateral (values (b.p1_rpm, b.p1_bey, b.p1_reg), (b.p2_rpm, b.p2_bey, b.p2_reg)) s(rpm, bey, reg)
                      where s.rpm is not null))),
        'matches', coalesce((select jsonb_agg(x order by x->>'last' desc) from (
            select jsonb_build_object('match_id', match_id,
                     'p1', (select nick from public.registrations r where r.id = p1_reg),
                     'p2', (select nick from public.registrations r where r.id = p2_reg),
                     'last', max(created_at),
                     's1', coalesce(sum(pts) filter (where scorer_slot = 1), 0), 's2', coalesce(sum(pts) filter (where scorer_slot = 2), 0),
                     'w1', count(*) filter (where scorer_slot = 1), 'w2', count(*) filter (where scorer_slot = 2),
                     'battles', jsonb_agg(jsonb_build_object('seq', seq, 'game', game_no, 'mode', mode, 'bey', p1_bey, 'opp_bey', p2_bey,
                                  'result', case scorer_slot when 1 then 1 when 2 then -1 else 0 end, 'pts', pts, 'finish', finish,
                                  'rpm', p1_rpm, 'opp_rpm', p2_rpm) order by seq)) as x
              from b group by match_id, p1_reg, p2_reg) q), '[]'))
      from b);
  end if;
  me := (select id from public.registrations where tournament_id = p_tournament and user_id = auth.uid());
  if me is null then return jsonb_build_object('scope', 'me', 'matches', '[]'::jsonb, 'totals', null); end if;
  return (with b as (select x.*, case when x.reg_id = m.p1_reg then tb.p1_rpm else tb.p2_rpm end as rpm,
                            case when x.reg_id = m.p1_reg then tb.p2_rpm else tb.p1_rpm end as opp_rpm
                       from public.bbx_training_battles(p_tournament) x
                       join public.training_battles tb on tb.match_id = x.match_id and tb.seq = x.seq
                       join public.training_matches m on m.id = x.match_id
                      where x.reg_id = me)
    select jsonb_build_object(
      'scope', 'me',
      'totals', jsonb_build_object('battles', count(*), 'wins', count(*) filter (where result = 1),
                                   'draws', count(*) filter (where result = 0), 'losses', count(*) filter (where result = -1),
                                   'points', coalesce(sum(pts), 0), 'points_lost', coalesce(sum(pts_lost), 0),
                                   'given', public.bbx_finish_counts(jsonb_agg(jsonb_build_object('finish', finish, 'pts', pts)) filter (where result = 1)),
                                   'taken', public.bbx_finish_counts(jsonb_agg(jsonb_build_object('finish', finish, 'pts', pts_lost)) filter (where result = -1)),
                                   'launch', public.bbx_launch_summary(jsonb_agg(jsonb_build_object('rpm', rpm, 'bey', bey)) filter (where rpm is not null))),
      'matches', coalesce((select jsonb_agg(x order by x->>'last' desc) from (
          select jsonb_build_object('match_id', match_id, 'opponent', min(opp_nick), 'last', max(created_at),
                   'points', sum(pts), 'points_lost', sum(pts_lost),
                   'wins', count(*) filter (where result = 1), 'losses', count(*) filter (where result = -1),
                   'battles', jsonb_agg(jsonb_build_object('seq', seq, 'game', game_no, 'mode', mode, 'bey', bey, 'opp_bey', opp_bey,
                                                           'result', result, 'pts', greatest(pts, pts_lost), 'finish', finish,
                                                           'rpm', rpm, 'opp_rpm', opp_rpm) order by seq)) as x
            from b group by match_id) q), '[]'))
    from b);
end $$;
