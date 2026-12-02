-- ════════════════════════════════════════════════════════════════════
--  52: Bezpečnostní úklid (kontrola 2. 12. 2026)
--  1) Bazar je zrušený, ale do veřejného úložiště fotek šlo pořád nahrávat (každý přihlášený, i host)
--     → nahrávání vypnuto; mazání starých fotek (vlastních / adminem, i při smazání účtu) zůstává.
--  2) bbx_poll_open bez pevného search_path (varování Supabase) → nastaven.
--  3) Úklid práv: TRUNCATE na veřejných tabulkách pro anon / authenticated (přes API nejde, ale nepatří tam).
--  Idempotentní.
-- ════════════════════════════════════════════════════════════════════

do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    execute 'drop policy if exists bazar_upload on storage.objects';
  end if;
end $$;

alter function public.bbx_poll_open(public.polls) set search_path = public;

do $$
declare t text;
begin
  for t in select quote_ident(tablename) from pg_tables where schemaname = 'public' loop
    execute format('revoke truncate on public.%s from anon, authenticated', t);
  end loop;
end $$;
