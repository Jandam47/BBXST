-- ════════════════════════════════════════════════════════════════════
--  50: Trénink – automatický odchod ze souboje (auto exit)
--  Hráč hraje na tréninku jen s jedním soupeřem naráz. Když začne nový souboj (přijme výzvu,
--  jeho výzvu někdo přijme, nebo vyzve bota), jeho předchozí rozehraný souboj se sám uzavře
--  (se souboji = hotovo, bez nich = zrušeno) a zapíše se, kdo odešel (training_matches.left_by).
--  Jeho další odeslané (nepřijaté) výzvy se zruší. Bot může hrát s víc hráči naráz – jeho souboje se neruší.
--  Soupeř dostane v BBXST hlášku „X opustil zápas“ a push.
--  Idempotentní.
-- ════════════════════════════════════════════════════════════════════

alter table public.training_matches add column if not exists left_by uuid references public.registrations(id) on delete set null;

create or replace function public.bbx_training_autoexit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status <> 'active' or (tg_op = 'UPDATE' and old.status = 'active') then return null; end if;
  -- rozehrané souboje obou hráčů (bez botů) s někým jiným → uzavřít, zapsat kdo odešel
  update public.training_matches m
     set status = case when exists (select 1 from public.training_battles b where b.match_id = m.id) then 'done' else 'canceled' end,
         left_by = x.id, updated_at = now()
    from public.registrations x
   where x.id in (new.p1_reg, new.p2_reg) and not coalesce(x.is_bot, false)
     and m.tournament_id = new.tournament_id and m.id <> new.id and m.status = 'active'
     and x.id in (m.p1_reg, m.p2_reg);
  -- moje další odeslané výzvy (čekají na potvrzení) → zrušit
  update public.training_matches m
     set status = 'canceled', left_by = m.p1_reg, updated_at = now()
    from public.registrations x
   where x.id in (new.p1_reg, new.p2_reg) and not coalesce(x.is_bot, false)
     and m.tournament_id = new.tournament_id and m.id <> new.id and m.status = 'pending' and m.p1_reg = x.id;
  return null;
end $$;
revoke execute on function public.bbx_training_autoexit() from public, anon, authenticated;
drop trigger if exists bbx_training_autoexit on public.training_matches;
create trigger bbx_training_autoexit after insert or update of status on public.training_matches
  for each row execute function public.bbx_training_autoexit();

-- push: výzva, přijetí (beze změny z 43) + „X opustil zápas“ soupeři
create or replace function public.bbx_push_training() returns trigger
language plpgsql security definer set search_path = public as $$
declare other uuid; now_opp text;
begin
  if tg_op = 'INSERT' and new.status = 'pending' then
    perform public.bbx_push(array[public.bbx_reg_user(new.p2_reg)], public.bbx_reg_nick(new.p1_reg) || ' tě vyzývá na souboj',
      'Komunitní trénink – přijmeš výzvu?', '#/t/' || new.tournament_id || '/me?vyzva=' || new.id, 'tr-' || new.id,
      jsonb_build_object(
        'actions', jsonb_build_array(jsonb_build_object('action', 'accept', 'title', '✓ Přijmout'),
                                     jsonb_build_object('action', 'decline', 'title', '✕ Odmítnout')),
        'accept_url', 'bbxst.html?training=' || new.id || '&accept=1',
        'decline', jsonb_build_object('match', new.id, 'token', new.action_token)));
  elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'active' then
    perform public.bbx_push(array[public.bbx_reg_user(new.p1_reg)], public.bbx_reg_nick(new.p2_reg) || ' přijal výzvu',
      'Otevři BBXST v training módu.', 'bbxst.html?training=' || new.id, 'tr-' || new.id);
  elsif tg_op = 'UPDATE' and old.status = 'active' and new.status in ('done', 'canceled') and new.left_by is not null then
    other := case when new.left_by = new.p1_reg then new.p2_reg else new.p1_reg end;
    select o.nick into now_opp from public.training_matches n
      join public.registrations o on o.id = case when n.p1_reg = new.left_by then n.p2_reg else n.p1_reg end
     where n.tournament_id = new.tournament_id and n.status = 'active' and new.left_by in (n.p1_reg, n.p2_reg)
     order by n.updated_at desc limit 1;
    perform public.bbx_push(array[public.bbx_reg_user(other)], public.bbx_reg_nick(new.left_by) || ' opustil zápas',
      case when now_opp is not null then 'Hraje teď s ' || now_opp || '. Můžeš vyzvat někoho dalšího.'
           else 'Můžeš vyzvat někoho dalšího.' end,
      '#/t/' || new.tournament_id, 'tr-' || new.id);
  end if;
  return new;
end $$;
revoke execute on function public.bbx_push_training() from public, anon, authenticated;

-- stav dvojice pro BBXST: navíc left_by {reg, nick} (kdo odešel) a busy = s kým právě hraju jinde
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
                 'finish', b.finish, 'p1_bey', b.p1_bey, 'p2_bey', b.p2_bey) order by b.seq)
               from public.training_battles b where b.match_id = m.id and b.game_no = g.game_no), '[]'));
end $$;
