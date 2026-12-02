-- ════════════════════════════════════════════════════════════════════
--  54 – měsíční kontrola dílů (prosinec 2026, stav k 2. 12. 2026)
--  Zdroje:
--   Takara Tomy – beygear.app/releases (CX-00 TigaRage FT3-60T, CX-00 Evangelion
--     Deck Set, CX-20 Customize Set C: PhoenixForce WH M-65MT + HellsScythe Ver.2.0,
--     BXG-71 BisonValor), beysandbricks.com, beywarehouse.com, malloftoys.com.
--   Hasbro – beysandbricks.com/hasbro-beyblades, malloftoys.com, beywarehouse.com,
--     monkeemods.com (Hasbro ↔ Takara názvy), obchody (Kmart AU, Myer, Smyths, Staples).
--  Hlavní název = Takara Tomy, Hasbro názvy Takara dílů jsou v aliases.
--  Díly, které vydal jen Hasbro, mají hlavní název podle Hasbra (poznámka „Hasbro, kód“).
--  Kolaborace (Marvel, Star Wars, Jurassic World, NFL) = jako Iron Man / Darth Vader.
--  Jde spustit i opakovaně (nic nemaže, existující díly jen doplní o zkratku a přezdívky).
-- ════════════════════════════════════════════════════════════════════

insert into public.bey_parts (category, name, abbr, aliases, integrated, note)
select category, name, abbr, aliases, integrated, note
  from (values
  -- ── Takara Tomy: nové díly ──
  ('lock_chip', 'Tiga', null, '{}'::text[], false, 'CX-00 TigaRage FT3-60T (Ultraman Tiga)'),
  ('lock_chip', 'Eva', null, '{}', false, 'CX-00 Evangelion Deck Set (EvaBrave A1-70V, EvaArc B0-70E, EvaBrush T2-70A)'),
  ('metal_blade', 'Force', null, '{}', false, 'CX-20 (PhoenixForce WH M-65MT)'),
  ('over_blade', 'Weight', 'W', '{}', false, 'CX-20 (PhoenixForce WH M-65MT)'),
  ('ratchet', 'M-65', null, '{}', false, 'CX-20, kovový ratchet'),
  ('bit', 'Metal Taper', 'MT', '{}', false, 'CX-20, kovový bit'),
  ('blade', 'Hells Scythe V2', null, '{Hells Scythe Ver.2.0,HellsScythe Version 2.0,Scythe Incendio V2}', false, 'CX-20'),
  ('blade', 'Bison Valor', null, '{BisonValor,Valor Bison}', true, 'BXG-71; Hasbro Valor Bison FB (UX Infinity)'),
  -- ── kolaborace (Hasbro balení s topy od Takara Tomy) ──
  ('blade', 'Captain America', null, '{}', false, 'Marvel (Captain America 4-70GB)'),
  ('blade', 'Red Hulk', null, '{}', false, 'Marvel (Red Hulk 1-80R)'),
  ('blade', 'Miles Morales', null, '{}', false, 'Marvel (Miles Morales 1-60GN)'),
  ('blade', 'Green Goblin', null, '{}', false, 'Marvel (Green Goblin 9-80HT)'),
  ('blade', 'Chewbacca', null, '{}', false, 'Star Wars (Chewbacca 4-80LF)'),
  ('blade', 'Stormtrooper', null, '{}', false, 'Star Wars (Stormtrooper 5-70B)'),
  ('blade', 'Obi-Wan Kenobi', null, '{Obi-Wan,Obiwan Kenobi,Obi Wan Kenobi}', false, 'Star Wars (Obi-Wan Kenobi 4-60P)'),
  ('blade', 'General Grievous', null, '{Grievous}', false, 'Star Wars (General Grievous 3-80HN)'),
  ('blade', 'T. Rex', null, '{T-Rex,T Rex,TRex}', false, 'Jurassic World, G1898 (T. Rex 1-80GB)'),
  ('blade', 'Mosasaurus', null, '{}', false, 'Jurassic World, G1898 (Mosasaurus 9-60U)'),
  ('blade', 'Spinosaurus', null, '{}', false, 'Jurassic World, G1899 (Spinosaurus 3-85A)'),
  ('blade', 'Quetzalcoatlus', null, '{}', false, 'Jurassic World, G1899 (Quetzalcoatlus 4-55D)'),
  ('lock_chip', 'AFC', null, '{}', false, 'Hasbro NFL, G3607 (AFC Brave S6-70H)'),
  ('lock_chip', 'NFC', null, '{}', false, 'Hasbro NFL, G3607 (NFC Arc R9-60LO)'),
  -- ── Hasbro: díly, které Takara Tomy nevydala ──
  ('lock_chip', 'Enlil', null, '{}', false, 'Hasbro, G2750 (Hurricane Enlil IS 7-55T)'),
  ('metal_blade', 'Hurricane', null, '{}', false, 'Hasbro, G2750 (Hurricane Enlil IS 7-55T)'),
  ('over_blade', 'I', 'I', '{}', false, 'Hasbro, G2750 (Hurricane Enlil IS 7-55T)'),
  ('blade', 'Gust Bat', null, '{GustBat}', false, 'Hasbro, G2733 (3-85GP)'),
  ('blade', 'Clamp Crab', null, '{ClampCrab}', false, 'Hasbro, G2759 (9-65S)'),
  ('blade', 'Hack Viking', null, '{HackViking}', false, 'Hasbro, G2755 (4-55O)'),
  ('blade', 'Rampart Aegis', null, '{RampartAegis}', true, 'Hasbro, G1940 Sneak Attack (GB), integrovaný ratchet'),
  ('blade', 'Cutter Shinobi', null, '{CutterShinobi}', true, 'Hasbro, G1940 Sneak Attack (LF), integrovaný ratchet'),
  -- ── Hasbro názvy existujících Takara dílů (jen přezdívky) ──
  ('blade', 'Hells Nether', null, '{Nether Incendio}', false, null),
  ('blade', 'Heavens Ring', null, '{Ring Aether}', false, null),
  ('blade', 'Bullet Griffon', null, '{Rocket Griffon}', false, null),
  ('blade', 'Crimson Garuda', null, '{Scarlet Garuda}', false, null),
  ('blade', 'Samurai Calibur', null, '{Calibur Samurai}', false, null),
  ('blade', 'Knight Lance', null, '{Lance Knight}', false, null),
  ('blade', 'Clock Mirage', null, '{Mirage Clock}', false, null),
  ('blade', 'Ptera Swing', null, '{Talon Ptera,PteraSwing}', false, null),
  ('blade', 'Orochi Cluster', null, '{Coil Orochi,OrochiCluster}', false, null),
  ('blade', 'Tricera Press', null, '{Brace Triceratops,TriceraPress}', false, null),
  ('blade', 'Scorpio Spear', null, '{Spear Scorpio}', false, null),
  ('blade', 'Shinobi Shadow', null, '{Shadow Shinobi}', false, null),
  ('metal_blade', 'Fortress', null, '{Armor}', false, null)
  ) v(category, name, abbr, aliases, integrated, note)
on conflict (category, lower(btrim(name))) do update
  set abbr       = coalesce(public.bey_parts.abbr, excluded.abbr),
      aliases    = (select coalesce(array_agg(distinct a order by a), '{}')
                      from unnest(public.bey_parts.aliases || excluded.aliases) a),
      integrated = public.bey_parts.integrated or excluded.integrated,
      note       = coalesce(public.bey_parts.note, excluded.note),
      active     = true;
