# BBXU (BBX Unity) – pokyny pro Claude

Turnajová platforma pro Beyblade X (komunita Pardubice). Autor a hlavní admin: Adam (Jandam47).
Web běží na vlastní doméně **https://bbxu.cz** (GitHub Pages, soubor `CNAME`; dřív jandam47.github.io/BBXST/ – GitHub přesměrovává).
Všechny cesty v aplikaci jsou relativní – nic nepiš s `/BBXST/` ani s plnou adresou webu.
Komunikuj **česky**, celé UI je česky.

## Co je co
- `index.html` + `js/app.js` + `js/views/*.js` + `css/bbxu.css` – **BBXU**: turnaje, registrace s QR, řízení
  turnaje, judge arény, hráči, profily, chat, TV rozpis (`#/t/<id>/tv`). Vanilla JS, ES moduly, **žádný build**.
- `bbxst.html` – **BBXST** scoreboard (jeden soubor, klasické `<script>`, globální proměnné). Casual mód =
  počítadlo; judge mód = načtení zápasu (QR / aréna / `?match=<id>&t=<turnaj>` z BBXU), výběr beyů po každém
  bodu (v judge i training módu jsou místo jedné +2 dvě tahací – `.dragPair` „+2 BURST“ / „+2 OVER“ pod sebou, užší než +3 / +1 (aby bylo vidět skóre), s `data-finish`, end se už
  nevybírá; casual má dál jednu +2 se šipkami), remíza, prohození stran při 0:0 (⇄), hláška „OTOČ ARÉNU“ po každé sadě 3 soubojů, odeslání přes RPC
  `submit_game` s offline frontou (`client_id` zajišťuje, že se hra nezapočítá dvakrát).
  **Training mód** (komunitní trénink): zelené tahací tlačítko TRAINING nad judge (jen když je hráč na otevřeném
  tréninku, `my_training`) → kolečko hráčů → výzva (`training_challenge`, soupeř potvrdí) → oba telefony zapisují
  souboje (`training_battle` s `client_id`, čekající souboje se dopošlou), stav `training_state` (realtime na
  `training_matches` + polling 4 s). S načteným soupeřem je tlačítko SETUP: mód 3v3/3v1/1v3/1v1 (v DB z pohledu
  p1/p2), body na hru číslo nebo ∞ (změna = nová hra), tournament mode (`settings.tourney`: bey se v sadě
  neopakuje jako v judge módu, sada = počet beyů hráče; u nové výzvy zapnutý – `training_challenge` z 42), sestavy z decků obou hráčů nebo nový bey z dílů
  (podržení beye v setupu = úprava jeho dílů, předvyplněné; ratchet se vybírá na kolečku – vnitřní kruh zuby
  0–9 + M, vnější výška 50–85, jen existující kombinace z `bey_parts`; Turbo / Operate = bit s ratchetem;
  bit na kolečku `trBitWheel` = stejné výseče ve třech řadách s hledáním jako `bitWheel` v BBXU, velikost podle
  `visualViewport`, aby ho klávesnice nezakryla; na výšku jsou tlačítka koleček nad a pod kolečkem, na šířku po boku).
  Změněná sestava v SETUPu (41, `training_setup`) se uloží hráči do decku na tréninku (`registrations.deck`) – jen když se
  jména beyů liší od předchozí sestavy výzvy; platí pro oba hráče (i bota), mění hráč i judge. Další výzvy ji převezmou.
  Výběr beye do slotu (`trChooseBey`): nahoře „★ MOJE OBLÍBENÉ“ = vlastní `fav_builds` (35, `trLoadFavs`, cache 60 s, jen účet),
  pod tím „DECKY HRÁČŮ“; na šířce dva sloupce.
  **Oblíbené díly** (49, `fav_parts`: category + oficiální název, trigger `bbx_fav_part_fill` srovná název přes `bbx_part`, max 120,
  jen vlastní, jen účet): v „NOVÝ / UPRAVIT BEY“ má každé pole dílu žlutou ★ (`.nbFav`) → `trFavWheel` = kolečko oblíbených té
  kategorie (výseče jako `trBitWheel`, 1–3 řady podle počtu, bit = zkratka + název, popisky se zmenší podle místa ve výseči; střed jako v Založ akci: ✕ = zavřít (otevřeno ★ u pole), ← = zpět na kolečko bitů / ratchetů (`from`),
  VŠECHNY DÍLY = normální výběr, ☆ aktuální díl = přidat jedním klepnutím) a `trFavManage` (seznam dílů kategorie s hledáním,
  klepnutí = přidat / odebrat). Kolečko ratchetů i bitů má tlačítko ★ OBLÍBENÉ (`#twFav`). Turbo / Operate z oblíbených smaže ratchet
  a ratchet z oblíbených je zase zruší (`trFavApply`). Cache `trLoadFavParts` 60 s.
  **Výzva – okno Přijmout / Odmítnout** (43): BBXU `js/challenge.js` (`challengePopup`: realtime INSERT ve `watchTraining`,
  `checkChallenges` = `my_training` při startu / návratu do aplikace / každých 20 s, odkaz `#/…?vyzva=<výzva>`; Přijmout →
  `training_respond` → `bbxst.html?training=<id>`); BBXST `trCheckChallenges` (polling `my_training` 10 s + realtime na
  `p2_reg`, okno jen PŘIJMOUT / ODMÍTNOUT, `trAsked` = jednou za relaci; BBXU okno nejde zavřít klikem vedle), `bbxst.html?training=<id>&accept=1` přijme bez ptaní.
  Push výzvy má tlačítka akcí: `push_outbox.data` + `bbx_push(…, p_data)` → Edge Function přidá do payloadu → sw.js
  `actions`; Přijmout = otevře `accept_url`, Odmítnout = na pozadí `training_decline_token(výzva, klíč)` (anon, jednorázový
  `training_matches.action_token`, klientům nečitelný; adresu a klíč API bere SW z js/config.js). iOS tlačítka nemá → klepnutí.
  **Judge na tréninku** (40): v kolečku hráčů tlačítko JUDGE → `trOpenJudge` = seznam rozehraných dvojic ostatních
  (`my_training.live`: hráči, skóre aktuální hry, mód, kdo judguje) → `training_judge(výzva)` nastaví `training_matches.judge_id`
  (převzetí = poslední vyhrává, `training_judge(…, false)` = ODEJÍT v setupu). `bbx_tmatch` pustí hráče dvojice i jejího
  současného judge (musí být aktivně na tréninku, `bbx_tjudge_ok`) – zapisuje souboje, undo, setup, novou hru, ukončení.
  `training_state.me` = 0 pro judge, `judge` {user_id, nick}; judge má vlevo vyzyvatele, hráči vidí „judge X“ v liště.
  Když judge převezme někdo jiný, BBXST ho odpojí („JUDGE PŘEVZAL …“).
  **Auto exit** (50): hráč hraje jen s jedním soupeřem naráz – trigger `bbx_training_autoexit` (po insert / změně stavu na `active`:
  přijetí výzvy, výzva botovi) uzavře ostatní rozehrané souboje obou hráčů (se souboji done, bez nich canceled, `training_matches.left_by`
  = kdo odešel) a zruší jejich odeslané čekající výzvy; boti se neruší (hrají s víc hráči). `bbx_push_training` pošle soupeři push
  „X opustil zápas“. `training_state` vrací `left_by` {reg, nick} a `busy` (s kým hraju jinde) → okna výzvy v BBXST (`trBusyNote`) i BBXU
  (`.ch-busy`) řeknou, který souboj se ukončí. BBXST `trRefresh`: odešel soupeř → overlay „X OPUSTIL ZÁPAS“; odešel jsem já (přijal
  jinde) → načte můj nový souboj z `my_training`; `trWait` při zrušené vlastní výzvě = „VÝZVA ZRUŠENA“.
  **RECORD MODE** (51): v menu Battle Passu (`bpMenu`, `#bpRec`, `localStorage bbxst_bp_record`) – na tréninku (`trRecording` = zapnuto +
  aktivní dvojice + jsem hráč, ne judge) se odpal (`trOnLaunch` z `bpOnData`) drží v `tr.launch` {rpm, base = poslední souboj v době odpalu};
  relaunch přepíše. Zapíšu souboj sám → `p.rpm` v čekajícím souboji → po `training_battle` `training_launch(výzva, seq, rpm)`; zapíše ho
  druhý telefon → `trAttachLaunch` v `trRefresh` (last_seq > base → seq base+1). Bez sítě `tr.launchQ`. `training_battles.p1_rpm / p2_rpm`
  (každý hráč jen svůj), `training_state` battles r1 / r2, `training_history` u souboje `rpm` / `opp_rpm` a `totals.launch`
  ({n, avg, max/min {rpm, nick, bey}}, `bbx_launch_summary`) → BBXU Historie: dlaždice Síla odpalu + ⚡ u souboje. `#bpShot` ukazuje
  ● REC / ✓ ZAPSÁNO; když je vidět ⇄ (`can-swap`), je `#bpShot` vpravo vedle něj.
  Tahací RESET = nová hra (`training_new_game`, 16): skóre i zahrané beye od nuly, souboje zůstanou v historii.
  ⇄ prohodí strany jen na tomhle telefonu (`localStorage.bbxst_training_left`).
  Odkaz z BBXU: `bbxst.html?training=<id>`; rozehraný trénink se obnoví z `localStorage.bbxst_training`.
  Design BBXST se nemění – Adam ho chce zachovat.
- `BBXST.html` (velká písmena) je **jen přesměrování** na `bbxst.html` kvůli starým odkazům. Neupravovat.
- `js/core.js` – čistá turnajová logika (párování, pořadí, pavouk, umístění) – testovatelná v Node.
- `js/supa.js` – Supabase klient, stav přihlášení, `rpc()`, `errMsg()` (překlad chyb do češtiny).
- `js/ui.js` – šablony `html\`\`` (vše escapuje, `raw()` jen pro důvěryhodné HTML), `modal`, `toast`, QR.
- `js/parts.js` – katalog dílů (`bey_parts`), našeptávač, editor decku. Hlavní názvy dílů = Takara Tomy
  (zdroj kyoganken.sakura.ne.jp/beyx/weight1.htm), Hasbro názvy jsou v `aliases`. Nové díly = nový SQL soubor
  s `insert … on conflict do update` (viz `07-parts-update.sql`); web se kvůli dílům nasazovat nemusí.
  Ratchet se v editoru decku (registrace, hráč bez telefonu, fashion, trénink) vybírá na kolečku `ratchetWheel`
  (jako v BBXST: vnitřní kruh zuby 0–9 + M, vnější výška 50–85, jen existující kombinace; Turbo / Operate = bit
  s integrovaným ratchetem, normální ratchet ho zase zruší). Pole je `readonly`, `combo({ wheel: true })`.
  **Bez ratchetu** (44) jen na tréninku: `bindDeckEditor(…, { freeRatchet: true })` (training.js) → v kolečku „Bez ratchetu“,
  `composeName(cat, b, { free })` = název jako u integrovaného („Blade Bit“); BBXST SETUP má `#twNone`. DB: `bbx_compose_bey` /
  `bbx_normalize_deck` pustí prázdný ratchet jen při `bbx.free_ratchet = on` (trigger `bbx_free_ratchet` na registracích – jen
  komunitní trénink, u každého řádku znovu; `training_setup`). Turnaje, fashion, oblíbené ratchet dál vyžadují. `bbx_lineup` bere názvy z `bey1–3`.
  Bit se vybírá na kolečku `bitWheel` (parts.js): výseče jako „Založ akci“ ve třech řadách podle abecedy
  (vnitřní → vnější, počet podle obvodu; Turbo / Operate žlutě), uprostřed hledání (zkratka → název → slovo → alias), nevyhovující zhasnou, Enter /
  tlačítko uprostřed vezme nejlepší shodu, písmeno na poli bitu otevře kolečko s hledáním. Tip na zkratky nahoře.
- `js/config.js` – **obsahuje Adamovy živé klíče Supabase. Nikdy ho neměň ani nepřepisuj.**
- `supabase/schema.sql`, `02-parts.sql`, `03-live-score.sql`, `04-security-hardening.sql`, `05-judge-handover.sql`, `06-formats-stats.sql`, `07-parts-update.sql`, `08-judge-per-match.sql`, `09-pause.sql`, `10-fashion.sql`, `11-finishes.sql`, `12-rated.sql`, `13-communities.sql`, `14-training-extras.sql`, `15-training-bots.sql`, `16-training-reset.sql`, `17-chat-bazar.sql`, `18-chat-tournament-state.sql`, `19-account-reports.sql`, `20-push.sql`, `21-checkin-errors-backup.sql`, `22-leagues.sql`, `23-meetings.sql`, `24-judge-count.sql`, `25-reg-check.sql`, `26-judge-scan.sql`, `27-live.sql`, `28-cashier.sql`, `29-polls-feedback.sql`, `30-seen-sync.sql`, `31-community-standings.sql`, `32-parts-shatter-horus.sql`, `33-parts-hasbro-2026-11.sql`, `34-privacy-admin.sql`, `35-favorites.sql`, `36-stats.sql`, `37-tournament-stats.sql`, `38-regions.sql`, `39-training-delete.sql`, `40-training-judge.sql`, `41-training-lineup-save.sql`, `42-training-tourney-default.sql`, `43-training-challenge-actions.sql`, `44-training-no-ratchet.sql`, `45-banned-words.sql`, `46-live-video.sql`, `47-ripper.sql`, `48-reg-close.sql`, `49-fav-parts.sql`, `50-training-autoexit.sql`, `51-training-launch.sql`, `52-hardening.sql`, `53-rate-limits.sql`, `54-trumfy.sql`, `55-trumfy-admin.sql` – databáze (spuštěné v produkci, nové soubory
  spouští Adam). Živé skóre: BBXST v judge módu posílá po každém bodu `live_score` → `matches.live_p1/p2`
  (TV rozpis, vstupenka, seznamy); trigger `bbx_clear_live` ho maže po uložení hry.
  Rozehraná hra: BBXST posílá s `live_score` i `p_state` → `matches.live_state` (souboje v orientaci p1/p2,
  `game` = p1_wins+p2_wins, `left`) a zároveň ji drží v localStorage (`bbxst_judge_live`). Po znovuotevření
  BBXST nebo u jiného judge hra pokračuje (novější z obou stavů).
  Judge zápasu = `matches.judge_id` (od 08 se arény nezabírají, `arena_judges` se nepoužívá): judge si každý
  zápas vybere v Judge menu / BBXST, `start_match` ho převezme; po dohrání je volný. Organizátor může judge
  uvolnit (`pass_match`) → „rozehráno, bez judge“. PASS JUDGE (zlaté tlačítko vlevo dole
  při načteném zápasu) volá `pass_match` (uvolní zápas i arénu, skóre zůstane), ZRUŠIT volá
  `pass_match(…, true)` (zahodí hru). Body ani výsledek nepošle judge, kterému zápas někdo převzal
  (`bbx_check_match_judge`, trigger na `games`); organizátor turnaje smí vždy.
- TV rozpis turnaje (`renderTV` v tournament.js): bez automatického rolování. Na výšku (`main.tv-port`) arény pod sebou,
  na šířku (`main.tv-land`) vše na jedné obrazovce – mřížka `fitGrid` (sloupce × řádky podle počtu arén a poměru
  obrazovky), písmo podle velikosti karty (container query `cqh/cqw`), fronta zkrácená na 2–6 zápasů + „+ N dalších“.
  Při otočení / změně velikosti se překreslí.
  **Vlastní TV – okénka** (`js/tvlayout.js` + `renderTV` v live.js): vpravo dole `⚙ Okna` (`.tv-cust`) → `customize()` = přepínače
  pro každou arénu (arena, queue, feed, decks, video) a celý turnaj (standings, bracket, results, clock, qr). Rozložení jen v zařízení
  (`localStorage bbxu_tv_layout` = `{ wins: [{ k, a, x, y, w, h, z }] }`, x/y/w/h v % obrazovky, volně, i přes sebe); prázdné = výchozí
  TV. `renderTV` v tournament.js při `customOn()` předá kreslení do live.js (`render(…, { tv: true })` → `drawTV`, sdílí data, dění,
  decky i vysílání). Okna jsou trvalé `<section class="tvc-win">` (video iframe se nepřenačítá), obsah `.tvc-in` se napasuje
  (`fitWinBody`: binární hledání měřítka, `transform: scale`, virtuální šířka ≥ `MIN_W[druh]`, aréna / decky / hodiny / QR na střed;
  ResizeObserver na každém okně). `✎ Upravit` = lišta (přesun) + roh (velikost) + ✕, Esc konec; změny `bbx:tvlayout` přepínají
  výchozí ↔ okénka. První okénka z výchozí TV se po zavření okna s přepínači rozmístí do mřížky (`tile`).
  **Přesun / velikost** vždy dvojím způsobem: tažení (pointerdown → > 6 px → táhni, puštění uloží) i klik (`click` na lištu / roh =
  vzít, `startCarry`, `.carrying`, nápověda `.tvc-hint`; okno jde za kurzorem přes `pointermove` i `mousemove`, další click kamkoli =
  položit v capture `onClickCapture`). TV prohlížeče často posílají jen click bez pointer událostí – proto start na `click`.
  Lišta a roh mají v úpravách `tabindex` → Enter vzít (`carry.kb`, click téhož OK se 400 ms ignoruje), šipky ±1 % (Shift 5 %),
  Enter položit, Esc / Backspace / Zpět (10009 Samsung, 461 LG) vrátí. **TV ovládání** (přepínač v `⚙ Okna`, `localStorage bbxu_tv_ctl`
  '1' / '0', bez volby = podle user agentu televize, `tvCtlOn()`) jen zvětší úchyty (`.tvc.ctl`).
- Historie bodů (`ptHist` / `matchHist` v tournament.js): žetony +1 / +2 O / +2 B / +2 / +3, remíza = R u obou – body hráče
  vlevo a vpravo u středu, v pořadí. Swiss řádky a Můj Status (`matchRow`): dohrané hry z `points` (`loadPoints`,
  stahuje se znovu jen po nové hře; BO3 = řádek na hru s číslem) + rozehraná z `matches.live_state`. TV: jen
  rozehraná hra pod živým skóre (`load(id, { hist: false })`). 7× +1 se vejde na řádek i na 360 px.
- **Živě** (`js/views/live.js`, `#/t/<id>/live`, tlačítko Živě vedle TV rozpis, bez přihlášení): přenos z arén pro
  diváky doma. Aréna: hráči, skóre, endy strany (X/B/O/S), deck obou hráčů (`live_decks` z 27, až po startu – pořadí
  si hráči určují na začátku sady a nemění ho): v aktuální sadě (souboje po 3) zahrané v řádcích s výsledkem
  (obrys zelený = výhra, červený = prohra, šedý = remíza), pod nimi „pool“ = zbytek decku (bey se určuje až po
  souboji, pořadí není dané); čekající zápas ukáže oba decky jako pool. Historie bodů, fronta. Sledovaní hráči
  (`localStorage bbxu_follow:<turnaj>`; s účtem tlačítko „Upozornit na telefon“ = `live_follow_set` / `live_follow_list`
  + push z triggeru `bbx_push_follow`: jde na arénu, výsledek). Feed „Dění“ (zaškrtávací arény, `bbxu_live_feed_off:<turnaj>`, sledovaní hráči vždy) + vyskakovací `.lv-flash` (rozdíl proti
  minulému načtení), statistiky turnaje v rozbalovacím okénku (endy, nejúspěšnější beye, nejvíc Xtreme / bodů),
  pavouk (`bracketHtml` z tournament.js, „Skrýt odehrané“), poslední výsledky, pořadí. **Režie**: jedna aréna přes celou
  plochu, lišta arén + AUTO (aréna s posledním děním, drží aspoň 12 s). Volby v `localStorage bbxu_live_*`.
  Realtime + polling 15 s.
  **Video z arény** (46): kameraman vysílá z aplikace **Twitch** v telefonu (zdarma, bez karty, neomezeně diváků, Twitch nahrává) a
  v Živě přes 🎥 Vysílat (`castPicker`) napíše kanál / twitch.tv/… / odkaz na YouTube (`bbx_parse_stream`, pamatuje se
  `bbxu_live_cast_url`) a vybere arénu → `live_video_start`. `live_streams` (aréna = 1 vysílání, provider twitch|youtube, channel;
  nový kameraman převezme, jeden kameraman = jedna aréna), `live_video_list` (i anon, jen swiss/topcut), `live_video_stop`
  (kameraman, organizátor, admin – ✕ pod videem), `live_video_me`. Divák: v kartě arény `.lv-vbox` (16:9) + popisek; přehrávač
  (`player.twitch.tv?channel=…&parent=<hostname>` / `youtube-nocookie.com/embed/…`, ztlumený autoplay) je iframe ve vrstvě
  `.lv-vlayer` v `<body>` umístěný nad `.lv-vbox` (`syncVideos` po draw, ResizeObserver, resize) – iframe by se při přesunu v DOM
  načetl znovu. `📹 Video` vyp/zap = `bbxu_live_video`. Polling vysílání 10 s. (Cloudflare Realtime / LiveKit zamítnuto – karta.)
  **Kameraman** = `profiles.camera` (null = podle role: judge+ ano; true = přidělená hráči, false = odebraná), mění jen admin 3+
  (`set_camera`, karta Funkce v profilu; „Lidé s funkcí“ ukazuje přidělené / odebrané).
- BBXST po dohraném zápase (`afterMatchNext`): „Další na aréně N“ s tlačítky ◂ BBXU · ZPĚT (jen zavře nabídku, judge mód
  zůstane zapnutý bez zápasu) · NAČÍST ZÁPAS. Dialogy `.jBox` mají nadpis, text i řadu tlačítek na středu.
  Lišta judge bez zápasu nemá poznámku (`#judgeInfo` prázdné); při skenu QR ukáže „naskenuj soupeře X“.
- BBXST judge menu → aréna: vybraný zápas (výchozí ten na řadě / rozehraný) velkým písmem v `.jNext`, zbytek fronty
  pod ním menším (`.jQ`, klepnutím se vybere).
- BBXST judge → sken QR (26): `judge_scan_qr(token)` pustí jen aktivního hráče v běžícím turnaji (swiss / topcut), který
  má teď nedohraný zápas; vrátí turnaj, zápas a soupeře (`opp_reg`, `opp_nick`). Lišta ukáže „Hráč · Turnaj · aréna N ·
  naskenuj soupeře X“; druhý sken musí být přesně ten soupeř (jinak „Tohle není soupeř!“), pak se zápas rovnou načte.
  Chyby: není v aktivním turnaji (nezačal / skončil / zrušený), odstoupil, nemá teď zápas, jiný turnaj, stejný hráč.
- Fronta arény: `arenaQueue` v core.js a SQL `judge_arena_queue` (stejné pravidlo): rozehraný zápas první,
  pak čekající podle `wave`; zápas hráče, který právě judguje jiný rozehraný zápas, se posune o místo níž.
  Používá ji Můj Status (Tvoje aréna + pořadí v aréně), Judge menu, TV rozpis (obdélník na arénu), Řízení
  a BBXST. `rebalance_arenas` (tlačítko „Obsadit volné arény“ v Řízení) přesune čekající zápasy na volné arény.
- **Uzávěrka registrace** (48, `js/regclose.js`): `tournaments.reg_close_at` (null = otevřeno, budoucí = odpočet, minulý = zamčeno; mění jen
  `reg_close_set(akce, minuty)`: > 0 odpočet, 0 hned, null odemknout; trigger `bbx_protect_reg_close`). Trigger `bbx_reg_close_guard` na registracích
  po zamčení odmítne přihlášku i změnu decku (organizátor smí, odhlášení jde dál). Turnaje i akce (ne komunitní trénink): `regBanner` pod záhlavím,
  `regCloseCard` / `bindRegClose` v Řízení (tournament manage.js, fashion, ripper), `regTv` na TV v registraci (velký odpočet, QR na přihlášku,
  jména) – TV jde otevřít už v registraci (TV poll 15 s, registrace nejsou v realtime). `statusPill` ukáže „🔒 Registrace uzavřená“. Odpočet ≥ 1 h = h:mm:ss.
- Pauza (09): `tournaments.pause_until`, RPC `set_pause(turnaj, minuty)` (0 = konec). Pruh s odpočtem pod
  záhlavím turnaje (`pauseBanner`), velké PAUZA na TV; odpočet tiká přes `[data-countdown]` v ui.js a po
  vypršení pošle `bbx:countdown-over` (pohled se překreslí).
- Statistiky (06): `bbx_battles()` rozloží každý zapsaný souboj (`points`) na dva řádky (bey, díly z decku,
  výsledek, body). Nad tím `tournament_report` (záložka Vyhodnocení), `meta_ranking` (stránka `#/meta`,
  `js/views/meta.js`, jen skončené turnaje, bez testovacích hráčů „T-…“ bez účtu) a `player_bey_stats` (profil).
  Blade u CX = lock chip + main blade. Souboje bez beyů (ruční výsledek) se nepočítají.
- Druh endu (11): `points.finish` = `xtreme` (+3) / `burst` / `over` (+2) / `spin` (+1), remíza null. BBXST posílá
  `finish` u každého souboje (i v `live_state` a offline frontě); `bbx_finish()` doplní chybějící z bodů (+2 bez
  volby zůstane null = „+2 nerozlišeno“). `bbx_battles` vrací i `finish`, `opp_bey`. Profil: `player_bey_stats`
  → `finishes` {given, taken} (dlaždice Endy, `finishTiles` v ui.js). Během turnaje „Můj deck“ v Můj Status
  (`my_deck_stats`, jen vlastní registrace): bilance, body získané/ztracené, endy dané/obdržené, kdo ho porazil.
- Akce mají druh `tournaments.event_type` (10): `training` (Trénink), `fashion`, `other` (Ostatní); Trénink/Ostatní =
  jen přihlášení. **Fashion** (`js/views/fashion.js`, vlastní pohled i TV; tournament.js ho přesměruje): přihláška
  s `fashion_beys` beyi (deck, stejné beye OK), design judge (`fashion_judges`, jen účet, nesoutěží, jen před startem).
  `fashion_start` zamíchá pořadí do `registrations.seed`, status `show`, stav v `tournaments.fashion`
  (`phase` scoring/tiebreak/boss/done, `current`, `last`, `tie`, `boss`, `reveal_at`, `v` = verze kvůli realtime).
  `fashion_rate` (0–10 design, 0–5 sladěnost, 0–5 cosplay, 0–3 unikátnost, +1 dojem); když ohodnotí všichni
  judge vyvolaného, vyvolá se další. Body (`fashion_scores`) nikdo nevidí do vyhlášení – čte se jen přes
  `fashion_board`. `fashion_finish`: shoda na 1. místě → rozstřel (`fashion_vote`, +1), znovu shoda → náhodný
  boss of fashion z judgů (`fashion_boss_pick`). Ostatní shody = dělené místo (1, 2, 2, 4). `fashion_board` vrací
  místa postupně: 4.+ hned po `reveal_at`, 3. za 5 s, 2. za 10 s, 1. za 15 s (TV vyhlášení), body až na konci.
  Přihláška má „Převést deck z turnaje“ (`importDecks` v fashion.js): turnaje, kde je hráč přihlášený (bez zrušených,
  nejbližší k datu fashion první, „stejný den“), deck přes `my_registration`, vezme se prvních `fashion_beys` beyů.
  Achievementy 1.–3. místa: `player_achievements` (profil); turnajové tituly se počítají jen z turnajů.
  Notifikace (jdi hodnotit / jsi na molu / rozstřel / boss) v `app.js` → `watchFashion`.
- **Ripper** (47, `js/views/ripper.js`, tournament.js přesměruje; `event_type 'ripper'`, status `show` = běží): soutěž v síle odpalu.
  Nastavení `tournaments.ripper_launches` (1–10, výchozí 3), `ripper_scoring` best (nejsilnější odpal, shoda = další nejlepší –
  porovnání seřazených polí) / avg / sum, `arena_count` = počet arén s Battle Passem, `max_players`, `ripper_launcher` winder / string / both (u both judge v BBXST
  vybere WINDER / STRING – `.rpLseg`, drží se pro hráče, nový hráč = vybrat znovu; `ripper_shots.launcher`, jinak se doplní z akce; žeton = RPM + „rpm“, pod ním WINDER / STRING), beyblade vlastní (přihláška = deck
  s 1 beyem) nebo pořadatele (`ripper_deck` → `ripper_bey` skládá trigger `bbx_ripper_fields`, přihláška bez decku, `bey1` = bey
  pořadatele, změna se propíše `bbx_ripper_sync`; přepnout vlastní ↔ pořadatele jde jen bez přihlášených). `ripper_start` = náhodné
  `registrations.seed`, jedna společná fronta. `ripper_runs` (návštěva hráče u arény: arena, judge_id, live/done; 1 na hráče, 1 živá
  na arénu) a `ripper_shots` (attempt, kind clean = rpm / warn / lost; 3× warn na pokus → server přidá lost = 0; `client_id` proti
  dvojímu zápisu). Obě tabulky čte každý (TV, realtime), zápis jen RPC: `ripper_call(akce, aréna)` (můj / převzetí živého hráče na
  aréně, jinak další z fronty + push „Jdi k aréně N“), `ripper_shot`, `ripper_undo`, `ripper_finish_run` (vrátí dalšího na řadě),
  `ripper_skip` (bez odpalů → konec fronty), `ripper_add` (hráč bez telefonu i během akce), `ripper_drop`, `ripper_finish`
  (vyhlášení, `final_place` z `bbx_ripper_rank`, jen bez živých návštěv), `ripper_state` (vše pro BBXU / TV / BBXST, i anon),
  `ripper_my_run`, `ripper_live_events`. BBXU: přihláška, Můj Status (pořadí ve frontě / „Jdi k aréně N“ / výsledek), Arény
  (karty arén, fronta, průběžné pořadí), Výsledky (best ripper), Judge (odkaz `bbxst.html?ripper=<id>`), Řízení, TV (arény + fronta
  + pořadí, po vyhlášení vítěz). Realtime `ripperChannel` + polling. **BBXST**: `#rpScreen` (judge u arény) – výběr arény
  (`rpOpen`), hráč, pokusy, warningy, síla z Battle Passu (`rpOnLaunch` z `bpOnData`; podezřelé < 1000 / > 20000 RPM), dole WARNING · CLEAN (velký uprostřed) · RELAUNCH,
  pod hráčem (vše na střed) VRÁTIT POSLEDNÍ / NEPŘIŠEL, po pokusech ODESLAT VÝSLEDEK → „Další na řadě: X · JUDGOVAT DALŠÍHO“. Vstup: `?ripper=<id>`, judge menu
  VYBRAT ZÁPAS (výběr „⚡ Ripper“), obnova rozpracovaného hráče (`localStorage bbxst_ripper` + `ripper_my_run`).
  Stats (v 47): `iron_arms` (max clean RPM), `gentle` (min clean RPM, vede nejnižší – `bbx_stat_sortval`), `tornado` (počet odpalů
  ≥ 14 000 RPM, tajný „???“ dokud ho nikdo nemá – `secret` v `js/stats.js`), jen skončené Rippery, hráči s účtem; `bbx_stat_values_all`
  = turnaje + Ripper (s filtrem ligy jen turnaje), `stats_ladder`, `player_stat_ranks`, `stat_seasons` předefinované v 47.
- **Záložka Hráči** (`openPlayersWheel` v players.js, app.js): kolečko nad stránkou Standings (`#/players`, rating) ·
  Komunity · Ligy · Stats ladder · Trumfy (zatím jen admin 3+) · Trénink (jen člen komunity, `player_communities` s cache 2 min; víc komunit = podvýběr) →
  `#/c/<id>/standings` (`renderStandings` v communities.js, RPC `community_standings(komunita, od)` z 31: jen souboje
  z tréninků komunity, jen účty bez botů, vidí aktivní členové a admin 3+; období vše / 90 / 30 dní, řazení výhry /
  úspěšnost / body na klientovi). Horní přepínač Hráči | Komunity | Ligy (`peopleTabs`) už není.
- Komunity (13, `js/views/communities.js`, `#/communities`, `#/c/<id>`): zakládá
  organizátor+ (`community_create`), schvaluje hlavní admin v profilu (`admin_requests`, `community_review`).
  Zakladatel = leader, jmenuje zástupce (`community_set_role` 'sub'); členy přijímá leader i zástupce
  (`community_decide`). Role v profilu (`player_communities`). Tabulky jen přes RPC (bez select policy).
  **Komunitní trénink** = akce `event_type 'community'` + `community_id` (`js/views/training.js`, tournament.js
  přesměruje); zakládá leader/zástupce (`community_training_create`, kolečko Založ akci → Casual → Trénink → Komunitní,
  stránka komunity), nezapočítává se do ratingu. Přidat se může člen nebo pozvaný (`training_invite`), jen účet,
  jen jeden otevřený trénink naráz (hlídá registrační trigger), deck 1–3 beye s opakováním dílů.
  `bbx_can_manage` pustí leadera/zástupce k řízení tréninku. Výzvy `training_matches`, souboje `training_battles`
  (p1/p2 + díly beyů). Historie `training_history` (me / all = všechny dvojice), comba `training_combos` (me / all, dělená podle
  majitele), skončené tréninky = „Historie tréninků“ na stránce komunity (s datem), meta komunity
  `community_meta` (stránka Meta → Komunita, `#/meta?c=<id>`), notifikace výzev v app.js `watchTraining`.
  **Boti** (15): `registrations.is_bot` (bez účtu, nastaví jen RPC), zakládá leader/zástupce v Řízení
  (`training_bot_create`, odebrání `training_bot_remove` = status dropped, historie zůstane). Výzva botovi je hned
  aktivní (BBXU „Hrát“ → rovnou BBXST), bez decku bota = zrcadlo vyzyvatelova decku, sestavu mění hráč v SETUPu.
  **Archiv**: skončený / zrušený trénink = jen ke čtení (zpět do komunity, razítko Archiv, bez Řízení a BBXST);
  trigger `bbx_training_close` uzavře rozehrané výzvy a `bbx_tmatch` odmítne zápis i setup.
  **Smazání tréninku** (39): v archivu tlačítko „🗑 Smazat trénink“ (leader / zástupce, admin 3+) → `training_delete(trénink)`
  (jen komunitní, jen finished / canceled) smaže trénink kaskádou i s registracemi, výzvami, souboji a pozvánkami → zmizí
  z historie, comb, `community_meta`, `community_standings` i `community_stats_ladder` (všechno čte `bbx_training_battles`).
  **TV tréninku** (`#/t/<id>/tv`, `Training.renderTV`): comba celého tréninku (`training_combos` all) po 12 na
  stránku (střídání po 12 s), obnova pollingem 8 s (TV nemusí být přihlášená), tlačítko TV v záhlaví jen u živého tréninku (v archivu ne).
- **Komunikace** (`js/views/komunikace.js`, záložka dole „Komunikace“, `data-tab="chat"`): klepnutí otevře kolečko
  (`openCreateWheel` s `title`/`hint`) Chat · Ankety · Nápověda · Dotazy a připomínky nad aktuální stránkou (bez přechodu,
  app.js); výseče mají žlutý odznak s počtem nového (`badge`, `unreadCounts()` z unread.js). Adresa `#/komunikace`
  kolečko otevře a po zavření bez výběru jde na `#/`. Stránky chat / ankety / dotazy už nemají horní přepínač.
  **Ankety** (29, `js/views/polls.js`, `#/ankety`, `#/ankety/<id>`): zakládá organizátor+ (`poll_create`: otázka, poznámka,
  2–10 možností, délka 5 min – 60 dní, `multi`, `anonymous` = kdo jak hlasoval nevidí nikdo); hlasuje účet (`poll_vote`, změna
  i zrušení do konce); výsledky vidí hlasující, autor a admin, po konci všichni (`poll_list`); `poll_close` / `poll_delete`
  autor nebo admin 3+; `poll_pending` do odznaku; nová anketa = push všem s odběrem. Tabulky jen přes RPC.
  **Dotazy a připomínky** (29, `js/views/feedback.js`, `#/dotazy`): soukromá zpráva hlavnímu adminovi (`feedback_send`, limit
  5 / 10 min, push superadminům); hráč vidí své + odpovědi (`feedback_mine`, „přečteno“ `bbxu_fb_seen`), hlavní admin schránku
  (`feedback_inbox` otevřené / vše, `feedback_reply` → push autorovi, `feedback_done`). Odznak (`js/unread.js`) = nepřečtené
  místnosti + ankety bez hlasu + nevyřízené dotazy (hlavní admin) / nová odpověď.
  **Bazar je zrušený** (UI pryč, `#/bazar…` ukáže „Bazar skončil“; od 52 nejde do úložiště `bazar` nahrávat – policy `bazar_upload` smazaná); tabulky a funkce bazaru v DB zůstaly (staré fotky
  se při smazání účtu pořád mažou přes `bazar_my_photos`).
  Router v app.js dává každému pohledu nové čisté `<main>` (posluchače `on(main, …)` nepřežijí navigaci).
- **Chat** (17, `js/views/chat.js`, `#/chat`, `#/chat/<room>`, součást Komunikace): `chat_rooms.kind` = `test`
  (Zkušební chat, id 'volny', píše každý s účtem), `info` (pevná Obecné informace) a `info_t` (místnost ke každému
  turnaji kind 'tournament', id `t-<turnaj>`, název „DD.MM.RRRR Název“ – zakládá/přejmenovává trigger
  `bbx_chat_sync_tournament`) – Info čte každý, píšou organizátoři+; `community` (id `c-<komunita>`, po schválení
  komunity, `bbx_chat_sync_community`) – čtou a píšou aktivní členové + hosté `chat_guests` (zve leader/zástupce
  `chat_guest_invite` na 1 min – 7 dní, `see_history` = vidí i zprávy před pozváním). Přístup jen RLS přes
  `bbx_chat_read(room, created_at)` / `bbx_chat_write` / `bbx_chat_moderate` (admin, leader/zástupce v komunitě).
  Přehled `chat_room_list`, detail `chat_room_info`. Limit 1 zpráva / s (`bbx_chat_fill`).
  Chat k turnaji (18): `chat_rooms.state` active / closed (jen číst) / hidden (vidí jen organizátor akce + admini);
  `chat_room_state(room, 'active'|'closed'|'hidden'|'delete')` smí organizátor akce a admin (`bbx_chat_manage`),
  tlačítka v místnosti. Po ukončení turnaje (finishModal v manage.js) se BBXU zeptá Nechat aktivní / Uzavřít
  (`askTournamentChat`). Místnost vzniká jen při založení turnaje – úprava turnaje smazanou nevrátí.
- **Lidé online** (`js/online.js`, `watchOnline` v app.js při startu i změně přihlášení): Supabase Realtime **Presence** v kanálu
  `bbxu-online`, bez DB. Klíč = `auth.uid()` (i host), bez session `localStorage bbxu_dev` → víc karet jednoho člověka = 1. Skrytá
  aplikace se po 30 s `untrack`, po návratu `track`. Záhlaví `#online-slot` před `#me-slot`: `.online-chip` (zelená tečka + počet,
  klepnutí = toast). Test `tests/online_ui.py` podvrhne kanál (BroadcastChannel), lokálně realtime není. Nick v `.me-chip .nm` se na úzkém
  displeji zkrátí „…“, logo se zmenší.
- **Odznak nepřečtených** (`js/unread.js`): na záložce Komunikace (viz výše), živě přes realtime u chatu + polling 90 s,
  i `navigator.setAppBadge`. „Přečteno“ (30): localStorage po uživateli (`seenKey` = `bbxu_chat_seen:<uid>`, `bbxu_fb_seen:<uid>`)
  + server `user_seen` (`seen_set` jen dopředu, `syncSeen` s odkladem 0,7 s; čte se z `chat_room_list.seen` a
  `feedback_count.seen`, klient bere max) – přečtené na jednom zařízení zhasne všude. Ankety se počítají do hlasování.
- **Nahlášení** (19, `js/report.js`): ⚑ u zprávy v chatu (staré nahlášení z bazaru se dají dořešit); `report_create`
  (jen obsah, který hráč vidí, kopie obsahu do `snapshot`), admini (úroveň 3+) v profilu „Nahlášený obsah“
  (`report_list`, `report_resolve` smazat / ponechat, `report_count`).
- **Limity opakovaných akcí** (53): `bbx_rate(akce, počet, sekund, denně, staff_free)` počítá zápisy uživatele v `rate_log`
  (úklid > 3 dny náhodně při zápisu) a při překročení odmítne česky („další za N s“); neplatí pro `bbx_privileged()` a – kromě chatu –
  pro organizátory+ (`bbx_my_level() >= 2`). Napojeno **triggery na tabulky** (chytí přímý zápis i RPC): chat 2 / 5 s pro všechny
  (`bbx_rate_chat`; starý limit 1 zpráva / s v `bbx_chat_fill` zůstal), přihláška 1 / 30 s + 10 denně kromě organizátora akce
  (`bbx_rate_reg`, úprava vlastní 10 / min), profil 10 / min, žádost o členství / odchod z komunity 5 / 10 min, a statement trigger
  `bbx_rate_stmt(akce, n, s)` na fav_* 60 / min, výzvy (`training_matches` insert) 10 / min, `training_battles` 120 / min, ankety 20 / min,
  fashion 30 / min, sledování 30 / min, push odběry 20 / h, „přečteno“ 60 / min, nahlášení 10 / h (u upsert tabulek jen insert –
  upsert spouští i update trigger). Denní počet od půlnoci v Praze (`bbx_today_start`) nebo od resetu hlavním adminem (`rate_resets`,
  `rate_reset(hráč, 'reg')`); `rate_overview()` = kdo dnes narazil + nejvíc zápisů za 24 h → ⚙ → Správa → Limity zápisů (`adminLimits`
  v admin.js, `#/me?s=limits`), `admin_counts.limits` do odznaku a pruhu. V testovací DB jsou limity vypnuté (`alter database bbx set
  bbx.rate_off = on` v reset_db.sh), `tests/rate.test.mjs` si je zapne. Zrušený bazar: `bazar_save` / `_comment` / `_set_status` /
  `_delete` už nejdou volat (testy vkládají staré inzeráty přímo).
- **Trumfy** (54, `js/views/trumfy.js`, `#/trumfy`, `#/trumfy/<id>`, výseč v kolečku Hráči): karetní hra (kvarteto) pro 2 hráče s účtem,
  každý na svém telefonu. **Zatím jen pro adminy 3+ – testování (55)**: `bbx_trump_need_account` a `trump_lobby` pustí jen
  `bbx_my_level() >= 3`, UI `trumfyOpen()` v trumfy.js (jinak „Trumfy zatím testujeme“), výseč v players.js a sekce nápovědy jen pro
  adminy (admini mají výjimku z limitu nových her). Otevřít všem = vrátit obě funkce z 54 a ty tři podmínky v UI. `trump_cards` (30 beyů z krabic BX / UX, čte každý): útok / obrana / výdrž = součet blade + ratchet + bit,
  dash a odolnost (burst) z bitu, váha = součet dílů, typ podle bitu; staty Takara Tomy (Mall of Toys „Check Stats“, sporné 4-60 a
  Phoenix Wing podle textu krabic na Otakumartu). `trump_games` (balíčky `deck1/deck2`, `pot` = bank, `turn`, `round`, `last` = poslední
  kolo, `winner` 0 = remíza, `ended` cards/resign/rounds, `next` = odveta) – klientům nečitelná, jen RPC: `trump_create` (jedna čekající hra
  na hráče, limit 6 / min přes `bbx_rate_stmt`), `trump_join` (rozdá 15 + 15, náhodně kdo začíná, push zakladateli), `trump_play(hra, stat,
  kolo)` (kolo = ochrana proti dvojímu odeslání; vyšší bere obě karty + bank pod balíček a hraje dál, shoda = do banku, konec bez karet
  nebo po 150 kolech podle počtu), `trump_leave` (čekající zruší, rozehranou vzdá), `trump_rematch` (nová rozdaná hra, druhý se přepne přes
  `next`), `trump_state` (vrchní karta jen moje), `trump_lobby` (moje hry, čekající hry ostatních, bilance). UI: QR + odkaz na čekající hru,
  karta s pruhy (klepnutí na parametr = tah), odhalení kola `.tf-reveal`, polling 1,5 s / 4 s.
- **Zakázaná slova** (45): `banned_words` (word, `exact` = jen celé slovo; jinak i uvnitř slova), spravuje jen hlavní admin
  (⚙ → Správa → Zakázaná slova, `wordsSheet` v profile.js: přidat / odebrat / vyzkoušet – `banned_word_list` / `_set` / `_test`).
  Porovnání přes `bbx_norm_word` (malá písmena, bez diakritiky, leet 0→o 1→i 3→e 4→a 5→s 7→t @→a $→s, zdvojená písmena = jedno).
  Nick (trigger `bbx_nick_censor` na `profiles` i `registrations`, `bbx_has_banned` po slovech i bez oddělovačů) se odmítne
  („Nick obsahuje nevhodné slovo.“); nový účet z Discordu s nevhodným nickem dostane nick prázdný. Chat: trigger `chat_zz_censor`
  (po `chat_fill`) nahradí slovo hvězdičkami (`bbx_censor`). Registrace účtu se ptá předem `nick_allowed` (i anon). Výchozí seznam CZ + EN v SQL.
- **Smazání účtu** (19): profil → ⚙ → Profil → Smazání účtu → Smazat natrvalo (potvrzení nickem). `delete_my_account` smaže auth.users
  (kaskádou profil, zprávy, bazar, členství, odběry); registrace zůstanou anonymně („Smazaný hráč XXXX“).
  Ne hlavní admin, ne leader komunity. Fotky z bazaru klient smaže přes `bazar_my_photos`.
- **Sdílení výsledků** (`js/share.js`): skončený turnaj → „Sdílet výsledky“ = obrázek 1080×1350 (canvas: top 8,
  deck vítěze) + text; Web Share s obrázkem, stažení, kopírování textu.
- **Push notifikace** (20, `js/push.js`, `supabase/functions/push/index.ts`): odběr zařízení `push_subscribe`
  (profil → Upozornění na telefonu; po přihlášení s povoleným oprávněním se odběr obnoví sám – `syncPush`,
  při odhlášení se ruší). Triggery volají `bbx_push(uživatelé, titulek, text, odkaz, tag)` → `push_outbox` →
  pg_net → Edge Function `push` (verify_jwt false, hlavička `x-bbx-secret`), ta rozešle Web Push (npm:web-push,
  VAPID) a smaže neplatné odběry. Adresa, heslo i VAPID klíče jsou jen v soukromé `bbx_settings` (`push_url`,
  `push_secret`, `vapid_public`, `vapid_private`, `vapid_subject`; funkce je čte přes service role), veřejný klíč i v push.js.
  Události: zápas na aréně, start turnaje, výzva / přijetí na tréninku, nová anketa, dotaz / odpověď, info k turnaji (přihlášeným),
  obecné informace (všem s odběrem), fashion (molo, rozstřel, boss), nové nahlášení (adminům). Autor akce nic
  nedostane. sw.js: `push` → showNotification, `notificationclick` → otevře odkaz (#/… nebo bbxst.html…).
- **Kontrola registrací** (21 + 25, `js/regcheck.js`): stav = `registrations.checked_in_at` (mění jen RPC `checkin`,
  hlídá trigger `bbx_protect_checkin`; když hráč změní deck, kontrola se zruší). Organizátor/admin v záložce Hráči
  (turnaj v registraci): panel s počty, „Načíst QR kód“ (`checkin_lookup` podle tokenu, skener html5-qrcode se načte
  až při otevření, jde i z obrázku) nebo klepnutí na hráče → modal: 3 beyblady k odškrtnutí → Potvrdit registraci,
  Vyřadit – nenastoupí (status dropped) / Vrátit, Zpět. Řádky zelená = zkontrolováno, žlutá = čeká, červená = vyřazen.
  `checkin_list` → `d.checkin` (load v tournament.js). Řízení: Spustit turnaj jde až po kontrole všech aktivních,
  jinak „⚠ Spustit bez kontroly registrací“ s varováním. Hráče přidané v Řízení (i testovací) zkontroluje rovnou.
  Vstupenka ukazuje „✓ Registrace zkontrolována“. (`drop_noshows` z 21 zůstává v DB, UI ho nepoužívá.)
- **Pokladník a vstupné** (28): `profiles.cashier` = funkce Pokladník mimo žebříček rolí (admin v profilu → Funkce,
  `set_cashier`; chrání trigger `bbx_protect_cashier`). Turnaj: `fee`, `entry_fee` (Kč, nepovinné), `cashiers` (uuid[] – pokladníci
  z `cashier_list` nebo organizátor turnaje = `created_by`; hlídá trigger `bbx_fee_fields`), karta Vstupné v editoru (jen turnaje).
  Registrace: `paid_at` / `paid_by` (mění jen `pay_set`, trigger `bbx_protect_paid`, sloupce nejsou veřejně čitelné). Zapisuje
  `bbx_can_cash` = pokladník turnaje, organizátor (`bbx_can_manage`), admin; `pay_list` → `d.pay` (load v tournament.js, `canCash`
  v supa.js). Kontrola registrace má „💰 Zaplatil vstupné“; pokladník, který turnaj neřídí, vidí v Hráčích jen vstupné
  (`payPanel` / `payModal` v regcheck.js, sken QR přes `checkin_lookup`, který pustí i pokladníka). Start turnaje neblokuje,
  Řízení jen upozorní na nezaplacené. Vstupenka: `my_registration.paid_at`. Záhlaví turnaje: 💰 Vstupné N Kč.
- **E-maily přihlašování**: Supabase Auth posílá přes vlastní SMTP (Resend, `smtp.resend.com:465`, odesílatel `noreply@bbxu.cz`,
  doména ověřená DNS záznamy u WEDOSu; limit Resend free 100/den). České šablony v `supabase/email/` (confirm, reset,
  email-change = i převod hosta na účet) – Adam je vkládá ručně do Authentication → Emails → Templates.
- **Chyby z telefonů** (21, `js/diag.js` – dřív errlog.js, Zscaler v práci blokoval název → 403 a celá aplikace stála): `installErrorLog(sb, app)`
  se načítá **dynamickým importem** v app.js i bbxst.html (zablokovaný soubor nesmí shodit aplikaci; v BBXST skript na konci, sahá na globální `sb`) chytá `error` / `unhandledrejection`, router posílá i nenačtené stránky (`logError`). RPC
  `log_client_error` (i anon, stejná chyba = `count`+1, max 60 nových / 10 min), admini 3+ v profilu „Chyby z telefonů“
  (`js/admin.js` → `client_error_list`, `client_error_resolve`). Síťové chyby a kamera se ignorují.
- **Záloha** (21): hlavní admin v profilu „Záloha dat“ → `export_backup()` = JSON všech veřejných tabulek kromě
  `bbx_settings`, `push_*`, `client_errors` (bez e-mailů a fotek); čas v `bbx_settings.last_backup`, `backup_status()`.
  Po 14 dnech (`backupDue`) banner na hlavní stránce.
- **Nápověda** `#/help` (`js/views/help.js`, `?k=<sekce>` otevře sekci; sekce start, reg, play, points, standings, stats, league, judge, live, org, training, fashion, ripper, trumfy, chat, notify, account; sekce stats se skládá ze `STATS` v js/stats.js – tajný stat jen jako „???“, Stats ladder má „?“ → `#/help?k=stats`; nahoře hledání #help-q – bez diakritiky, všechna slova, skryje sekce bez shody, otevře a zvýrazní <mark>): tlačítko „?“ na hlavní stránce, „Jak na to“ v profilu. Při nové funkci pro uživatele doplň i nápovědu.
- **Nastavení v profilu** (`openSettingsWheel` v profile.js): ozubené kolečko `.prof-gear` vpravo u jména (jen vlastní profil
  s účtem) → kolečko **Profil** (Upravit, Heslo, Sdílet = QR + odkaz `#/p/<id>`, Soukromí, Odhlásit, Smazání účtu → Smazat natrvalo →
  potvrzení nickem) · **Vstupenka** (jen když je hráč aktivně v turnaji registration/swiss/topcut; víc turnajů = podvýběr; QR přes
  `my_registration`, cache `localStorage bbxu_tickets:<uid>` → funguje bez signálu) · **Aplikace** (Upozornění = `pushCard`,
  Instalace = `installCard`, Nápověda) · **Správa** (admin 3+: Žádosti a Záloha jen hlavní admin, Nahlášené, Chyby, Lidé s funkcí =
  přehled + hledání; odznaky z `admin_counts()` (34), stejný součet na kolečku a pruh „Správa čeká“ pod záhlavím).
  Modaly přes `sheet()` se zavřou při změně adresy. Odkazy `#/me?s=backup|reports|errors|requests|staff|privacy|share|tickets`
  otevřou rovnou daný modal (banner zálohy na hlavní stránce). Pod jménem už tlačítka ani admin karty nejsou; host bez účtu má
  instalaci dál přímo na stránce.
- **Stats** (36, `js/stats.js` = seznam `STATS` s názvy z Adamovy tabulky Stats.xlsx, `js/views/stats.js` = `#/stats`, výseč
  „Stats ladder“ v kolečku Hráči): místo achievementů. Počítadla `bbx_stat_values(sezóna, liga)` – breakdancer / game_over /
  glueless / xtreme (endy dané), tableflip (výhra po −5), no_time (7:0 se souboji), streak (nejdelší řada výher bez volných
  losů), draws, iron_law (jako `player_judged`), rickety (burst obdržený), no_rod (turnaje bez Wizard Rod, podle `bey1–3`);
  rekordy `bbx_stat_games` – blitz (nejrychlejší hry, drží vítěz) a tyt (nejdelší, oba), délka = `games.created_at − started_at`,
  jen hry s ≥ 3 souboji, 15 s – 3 h. Jen skončené turnaje, sezóna = rok `starts_at`, hráči jen účty (`bbx_stat_players`, skrytí
  ze Standings chybí ostatním). RPC `stats_ladder(sezóna, kraj, liga, limit)` (top podle `row_number`, `me` = moje pořadí),
  `stat_seasons`, `player_stat_ranks(hráč, sezóna)` (profil: dlaždice, na bedně zlatá / stříbrná / bronzová s medailí v rohu a jdou první; pozor, `player_stats(uuid)`
  je jiná funkce), `community_stats_ladder(komunita, sezóna, limit)` (jen tréninky komunity, počítadla s `community: true`,
  členové / admin 3+). Stránka: Turnaje | Komunita, sezóna / Celkem, kraj, liga, stat, Top 3 | Top 10, filtry v adrese.
  **Stats turnaje** (37): `tournament_stats(turnaj)` = vítězové kategorií jen z jednoho turnaje (bez No rod; na úrovni
  registrace, i hráči bez účtu, bez botů a testovacích „T-…“; shoda = víc vítězů; Iron law = judge; Blitzkrieg / T.Y.T. = jedna
  hra). Po skončení vidí každý, během jen organizátor. Nahoře v záložce Vyhodnocení (`tournamentStatsHtml` v tournament.js).
  Logiku statů drží 36 i 37 – měníš-li výpočet, uprav obě.
- **Kraj** (38): `tournaments.region` a `leagues.region` (stejné kraje jako profil, `REGIONS` v core.js). Turnaj má kraj
  povinný (editor, výchozí kraj z profilu), ostatní akce nepovinný. Liga se zakládá ke kraji (`league_save(…, p_region)`);
  trigger `bbx_tournament_region` dá ligovému turnaji kraj ligy (v editoru se select zamkne), komunitnímu tréninku kraj
  komunity; změna kraje ligy přepíše i její turnaje. `tournament_list`, `league_list`, `league_detail` vrací kraj. Hlavní
  stránka: filtr „Všechny kraje“ (`localStorage bbxu_home_region`), štítek 🗺 na kartě, v záhlaví turnaje i ligy.
- **Oblíbené buildy a decky** (35, `js/favorites.js`, `js/views/favorites.js`, `#/oblibene`, `?tab=decky`, `?tab=dily`): ★ `.prof-fav` vedle
  ozubeného kolečka → „Choose wheel“ (Oblíbené buildy · Decky · Oblíbené díly · Nový build). Záložka Díly (49): skupiny `PART_GROUPS`
  (blade, ratchet, bit, CX díly) se štítky, Upravit → `favPartsModal` (hledání + hvězdičky); vybírají se v BBXST na tréninku. `fav_builds` (bey ve tvaru decku, trigger
  `bbx_fav_build_fill` normalizuje díly a skládá `name` přes `bbx_compose_bey`, duplicita názvu = chyba, max 60) a `fav_decks`
  (název + `builds uuid[]` v pořadí, 1–10, jen vlastní buildy, max 20; smazaný build z decků zmizí, prázdný deck se smaže –
  `bbx_fav_build_gone`). Jen vlastní řádky (RLS), jen účet. `bindDeckEditor` přidá nad editor lištu `deckToolbar`
  (★ Podle decku / ★ Z oblíbených → `api.setBey`, když je všechno plné, zeptá se na slot); `{ favorites: false }` u hráče
  bez telefonu (Řízení, fashion). Cache 60 s v `loadFavs`.
- **Vzhled** (`js/theme.js`, seznam `THEMES` s náhledem a barvou lišty): Neon (výchozí, bez atributu), Synthwave (`synth`),
  Toxic (`toxic`), Ronin (`ronin`) = jen proměnné v `html[data-theme=…]` na konci bbxu.css (vč. `--cyan-rgb`, `--magenta-rgb`,
  `--bolt-rgb`, `--gold-rgb`, `--ink-rgb` pro průhledné barvy – piš `rgba(var(--cyan-rgb),.4)`, ne natvrdo). Nové schéma = blok
  proměnných + řádek v `THEMES` + barva v inline skriptu index.html. Bez neonů = `html[data-theme=mono]` – šedé proměnné, bez `box-shadow` /
  `text-shadow` / filtrů uvnitř, plus `filter: grayscale(1)` na `<html>` (dobarví i natvrdo psané barvy a SVG; na kořeni
  nerozbije `position: fixed`). Volba v `localStorage bbxu_theme` (jen zařízení), inline skript v hlavičce index.html ji
  nastaví před vykreslením, mění se v ⚙ → Aplikace → Vzhled (host: tlačítko v profilu). BBXST se nemění.
  Nové barvy v CSS piš přes proměnné, ať schémata fungují bez úprav (zelená OK a výhry v pruzích `.meta-bar .w`, červená chyba a trofeje zůstávají pevné).
- **Soukromí** (34): `profiles.privacy` jsonb {beys, h2h, standings} (mění hráč sám přes update profilu). `bbx_private()` →
  `player_bey_stats` a `player_h2h` vrací ostatním prázdno, `players_list` skrytého vynechá (kromě něj samého). Výsledky
  turnajů, pavouk, meta a community standings zůstávají veřejné.
- **Vzájemná bilance** (21): `player_h2h(p_user)` → profil: „Ty vs hráč“ (`vs_me`, posledních 5 zápasů) a nejčastější
  soupeři s účtem (výhry–prohry).
- **Počítadlo judgování** (24): `player_judged(p_user)` = zápasy, kde hráč zapsal aspoň jednu hru (`games.judge_id`;
  BO3 = 1 zápas), a počet turnajů; bez zrušených turnajů a zápasů jen testovacích „T-…“. Profil: dlaždice přes celou
  šířku pod statistikami (u judge+ vždy, jinak jen když je > 0).
- **Hlavní stránka** (`renderList` v home.js): místo záložek dlaždice `.home-tiles` (`TILES`: upcoming Aktivní – modrá/cyan, výchozí ·
  mine Moje – růžová/magenta · past Odehrané – zelená · league Liga – fialová, jen `t.league`), styl spodní lišty, aktivní žlutě
  (`.ht.on`). Tlačítko Založit akci je v druhé liště dole `.create-bar` (jen kdo smí zakládat; `body.has-createbar`, cleanup při odchodu):
  zkosený obdélník `.create-btn` „+ Založit akci“ (clip-path), pozadí lišty = neonové blesky `icons/createbar-bg.webp` (Adamův obrázek, ztlumený gradientem).
- **Založ akci** (`js/create-wheel.js`): na hlavní stránce jedno tlačítko → kolečko (SVG) jen s tím, co uživatel smí:
  Casual (Trénink → Casual / Komunitní, Meeting → Osobně / Online), Fashion, Turnaje (Deathmatch, Klasika 3v3,
  3v3 liga → výběr z `my_leagues`). Střed = zpět / zavřít, Esc. Listy vedou do editoru s předvolbou
  (`#/new?f=deathmatch|swiss&league=<id>`, `#/new/event?type=training|fashion|meeting&mode=live|online`, druh akce se
  pak v editoru neukazuje) nebo do formuláře komunitního tréninku (`trainingForm`). Staré adresy `#/new`, `#/new/event` fungují dál.
- **Meeting** (23): `event_type 'meeting'`, `meeting_mode` live / online (u online je v `location` odkaz https, v záhlaví
  „Připojit se“), `visibility` all / staff (jen u meetingu; staff = vidí a přihlásí se jen organizátoři+ a zakladatel –
  RLS `t_read` přes `bbx_can_see`, filtr v `tournament_list`, trigger `bbx_reg_visibility`). `bbx_meeting_fields`
  u ostatních akcí způsob i viditelnost vynuluje.
- **Ligy** (22, `js/views/leagues.js`, `#/leagues`, `#/l/<id>`, kolečko Hráči): `leagues` (zakládá,
  upravuje, archivuje a maže jen hlavní admin – `league_save`, `league_delete`; bodování v `leagues.scoring`: účast 1,
  postup do top cutu +1, 4. +1, 3. +2, 2. +3, 1. +5, body se sčítají). `league_staff`: správce (jmenuje hlavní admin)
  a organizátoři ligy (přidává správce nebo admin) – `league_staff_set`, jen hráči s funkcí organizátor+; nastavuje se
  na stránce ligy (Správa) i v profilu organizátora (karta Ligové turnaje, `player_leagues.roles`). Ligové turnaje
  zakládá admin+ ve všech aktivních ligách, jinak jen správce / organizátor ligy (`bbx_league_can`, `my_leagues`);
  `tournaments.league_id` se vybírá v editoru turnaje (`#/new?league=<id>` předvybere), hlídá trigger
  `bbx_protect_league`. Tabulka `bbx_league_table` (jen skončené turnaje, hráč = účet nebo nick, bez „T-…“ bez účtu):
  body ligy, turnaje, V–P a body +/− ze zápasů bez volných losů; pořadí body → výhry → rozdíl → získané body.
  `league_list`, `league_detail`, umístění v profilu (`player_leagues.standings`), název ligy v `tournament_list`
  a v záhlaví turnaje.
- **Instalace aplikací** (`js/install.js`): BBXU a BBXST mají oddělené manifesty i platnost (`manifest.json` scope
  `./index.html`, `bbxst.webmanifest` scope `./bbxst.html`), takže jdou nainstalovat obě zvlášť. Holou adresu složky
  index.html přepíše na `index.html` (inline skript v hlavičce, ten zachytí i `beforeinstallprompt` → `window.__bip`).
  Profil (i host) → karta „Aplikace na plochu“: BBXU přes `__bip.prompt()`, BBXST odkazem `bbxst.html?install=1`, kde se
  ukáže jen tehdy výzva k instalaci (iPhone / bez nabídky prohlížeče = návod). V BBXST je `history` jiná proměnná –
  používej `window.history`. Přihlášení vrací na adresu bez `index.html` (`redirectTo` v auth.js). Manifesty se
  načítají s `?v=N` (zvyš při změně, ať telefony nečtou starý z cache). Nainstalované BBXST startuje na výšku
  (`orientation: portrait`), otočení tlačítkem v kolečku funguje v celé obrazovce i v nainstalované aplikaci.
- **Měsíční kontrola dílů**: naplánovaná úloha (2. den v měsíci, 20:13) porovná kyoganken (Takara Tomy) i nové Hasbro
  produkty (beysandbricks.com/hasbro-beyblades, obchody, zprávy) s `bey_parts` a případně otevře PR s novým
  `NN-parts-RRRR-MM.sql` (Hasbro-only díly = Hasbro název, Hasbro názvy Takara dílů = aliases; do DB nic nezapisuje).
- **Ghost click**: kolečka zavřená klepnutím (ratchet / bit v parts.js, „Založ akci“ a další přes `openCreateWheel`) nemizí hned –
  `removeAfterTap` v ui.js je ~0,45 s nechá neviditelná nahoře a spolkne kliky, ať klepnutí nepropadne na tlačítko pod nimi
  (Esc zavře hned; testy na „je zavřeno“ hledají `.cw-overlay:not(.closing)`). BBXST kolečka: `eatGhostClicks()`.
- **Battle Pass průzkumník** (`bp.html`, samostatná stránka bez DB a bez odkazu z aplikace): Web Bluetooth (Chrome Android /
  desktop, ne iOS) → připojí BEYBATTLE PASS (BX-09), vypíše služby a charakteristiky, přečte čitelné, odebírá notify a zapisuje
  každou zprávu jako hex s časem (změněné bajty tučně, odhad LE16), značky s poznámkou, kopírovat / stáhnout. `optionalServices`
  = 0xFF00–0xFFFF + běžné + Battle Pass `55c4f0xx-f8eb-11ec-b939-0242ac120002` + vlastní UUID (`localStorage bbxu_bp_extra`).
  Protokol (blog.simone.computer/reverse-beyblade-launch-tracker): data `55c4f002` (read / notify), příkazy `55c4f001` (write
  without response, 1 bajt): `0x51` = hlavička `a0` (17 B: [3] příznaky: 0x04 = připraveno / 00 po výstřelu, 0x10 se přepne při každém dvojkliku tlačítka (1 stisk nic, podržení = vypnutí, pošle `51`), [4] baterie (129 = 53 % podle jiné appky → % ≈ hodnota / 2,43, jeden bod kalibrace), [7–8] rekord? LE
  (u Adama 27881 – asi chybné měření), [9–10] výstřelů celkem LE, konec = MAC pozpátku), `0x74` = stránky `b0–b7` (tag + 16 B; 50 × LE16 ot./min, za nimi v b6 [104–105] výstřelů celkem, [106–107] uloženo, [102–103] neznámé; poslední bajt b7 = součet mod 256; služba `55c40000`; pořadí od nejstaršího, nejnovější poslední),
  **po každém výstřelu pošle sám** `a0` + `b0–b7` + `70–73` = průběh roztáčení: doba každé otáčky v jednotkách 8 µs (LE16, konec 0),
  ot./min = 7 500 000 / doba, výsledek výstřelu = nejkratší otáčka (ověřeno na 5 výstřelech; graf „Poslední výstřel“). `0x75` = smaže
  paměť (v UI není). Battle Pass drží posledních 50 výstřelů → stránka je po připojení sama načte (karta Výstřely v Battle Passu). Jen čtení dat z vlastního zařízení – žádné obcházení
  placeného obsahu ani kódů oficiální appky.
  **V BBXST** (bez DB): fialové tahací tlačítko `#bpBtn` vpravo nad menu (jen když je `navigator.bluetooth`, `body.has-bt`; táhni doleva / nahoru)
  → `bpMenu`: Připojit (`requestDevice` s `namePrefix` BEYBLADE / BEYBATTLE, název u Adama `BEYBLADE_TOOL01`) / Statistika / Odpojit.
  Připojený = `body.bp-on`: `#bpShot` nad +3 v `.center` ukazuje sílu posledního odpalu (nový odpal = počet v hlavičce +1 → nejnovější
  hodnota z b-stránek), jinak „BATTLE PASS · baterie“. Dnešní odpaly v `localStorage bbxst_bp_session`; `bpStats` = Dnes + paměť
  Battle Passu (poslední, nejsilnější, nejslabší, průměr, žetony). Výpadek = 3 pokusy o znovupřipojení. Test `tests/bbxst_bp_ui.py`
  (statický server, mock Web Bluetooth, bez DB).
- `vendor/` – supabase-js, qrcode-generator, html5-qrcode (lokálně, kvůli slabé síti v hale).
- `sw.js` – service worker (síť první, cache jako záloha).
- Vzhled: cyberpunk (černé pozadí s mřížkou, azurová `--cyan` + purpurová `--magenta`, žlutá `--bolt` jen pro
  aktivní věci a hlavní akce; hráč vlevo `.p1c`, vpravo `.p2c`; HUD rohy na kartách). Neonové ikony v `js/icons.js`.
  Logo BBX Unity = `icons/bbxunity.webp` (velké jen na přihlášení), v záhlaví jen nápis
  `icons/bbxunity-wordmark.webp`, ikony aplikace `icons/bbxu-*.png`.
  `icons/icon-*.png` a `favicon-32.png` patří BBXST – neměnit.

## Pravidla pro změny
- **Databáze:** nikdy neupravuj `schema.sql` / `02-parts.sql` jako způsob změny běžící DB. Každá změna = nový
  soubor `supabase/NN-popis.sql` (03, 04, …), idempotentní (`create or replace`, `if not exists`,
  `drop policy if exists`). Adam ho spouští ručně v Supabase SQL Editoru – vždy mu to napiš na konec odpovědi.
  Při změně návratového typu funkce nejdřív `drop function if exists`.
- **Bezpečnost DB:** všechny tabulky mají RLS. Změny stavu jdou přes `security definer` RPC, které nejdřív
  ověří roli (`bbx_require_manager`, `bbx_require_judge`, `bbx_my_level()`) a pak zapnou
  `bbx_set_privileged()`, aby prošly ochranné triggery. `bbx_privileged()` je true i pro SQL editor /
  service role. Nové interní funkce revokuj z `public, anon, authenticated`.
- **Registrace:** `qr_token`, `bey1–3` a `deck` nejsou veřejně čitelné (column grants). Na `registrations`
  nikdy nedělej `select('*')` z klienta – čti přes RPC (`my_registration`, `tournament_players`, `judge_*`).
- **Názvy beyů** skládá DB (`bbx_compose_bey`); `composeName()` v `js/parts.js` je jen náhled a musí dělat
  totéž. Měníš-li jedno, uprav i druhé.
- **Soubory pojmenovávej malými písmeny** (Adam nahrává z Windows, GitHub Pages rozlišuje velikost písmen).
- Po změně souborů aplikace zvyš `VERSION` v `sw.js` a nové soubory přidej do `SHELL`.
- Výstup do HTML vždy přes `html\`\`` / `esc()` / `textContent` – nicky a díly zadávají uživatelé.
- Mobil první: většina lidí používá telefon; BBXST běží na šířku.

## Pravidla turnaje (dohodnutá s Adamem)
- Role: hráč < judge < organizátor < admin < hlavní admin (vyšší zahrnuje nižší). Admin přiděluje
  judge/organizátora, hlavní admin i admina. Organizátor řídí jen své turnaje, admin všechny.
- Host bez účtu = anonymní přihlášení Supabase; účet si může založit později a registrace se převedou (e-mailem přes
  `updateUser`, nebo přes Discord `linkIdentity` – v Supabase musí být zapnuté „Allow manual linking“; když linkování
  nejde, nabídne běžné přihlášení přes Discord; chybu „už propojeno“ z adresy přeloží app.js a další klik už se přihlásí).
- Formáty (`tournaments.format`): **Klasika 3v3** (`swiss`) a **Deathmatch** (`deathmatch` = každý s každým 1×,
  `pairRoundRobin` v core.js, kruhová metoda s pevným pořadím podle hashe; počet kol nastaví `start_tournament`
  na n−1 / n). Deathmatch používá status i stage `swiss` – v UI se popisuje přes `phaseName(t)`. Po dohrání:
  ukončit podle tabulky, top cut, nebo finále top 2 (= `create_topcut` s velikostí 2, jeden zápas GF BO3).
  Když v deathmatchi někdo odstoupí, jeho soupeř má v tom kole volný los (víc volných losů v kole je OK).
- `tournaments.rated` (12, výchozí ano): jestli turnaj mění hráčský rating (`bbx_apply_rating` ho jinak přeskočí);
  přepínač v editoru, po startu nejde změnit, v záhlaví „bez ratingu“.
- `tournaments.unique_parts`: žádný díl (ani CX lock chip / main / over / assist) se v decku neopakuje –
  hlídá registrační trigger (`bbx_deck_dupe`) a `start_tournament`.
- Swiss: počet kol se zadává při založení. 1. kolo náhodně. Další kola vítězové s vítězi (skupiny podle HB);
  lichou skupinu doplní nejlepší hráč z nižší skupiny podle PB/PB2 (shoda = náhoda); odvety se vynechávají.
- Volný los (bye): nejhůř umístěný, kdo ho ještě neměl; počítá se jako výhra 7:0.
- Pořadí: HB (výhry) → PB (součet vlastních bodů; vítěz 7) → PB2 (součet HB soupeřů, které hráč porazil)
  → vzájemný zápas → deterministický los (hash).
- Hra do 7 bodů (`win_score`). Top cut: double elimination s loser bracketem, velikost 4/8/16/32/vlastní
  (byes do mocniny 2). BO3 výchozí: grand finále, finále losers (3. místo), semifinále losers (4. místo).
  Grand finále se neopakuje (bez bracket resetu).
- Deck: 3 různé beye složené z dílů v `bey_parts` (BX/UX blade, nebo CX lock chip + main/metal blade
  (+ over blade) + assist blade; ratchet; bit). Díly s integrovaným ratchetem ratchet nemají.

## Testy
Potřebují lokální PostgreSQL 16, Node a pro UI Python Playwright + Chrome a PostgREST (`/tmp/postgrest`).
`tests/ui-server.mjs` napodobuje i Supabase Storage (`/tmp/bbx-storage`); realtime lokálně není.
- `node tests/core.test.mjs` – logika (párování 4–64 hráčů, pavouk 2–32 s byes, umístění).
- `tests/reset_db.sh && node tests/db.test.mjs` – celý turnaj proti DB se stubem Supabase (role, RLS, RPC).
- `node tests/fashion.test.mjs` – fashion show v DB (po reset_db / ui-up): judge, hodnocení, rozstřel, boss, vyhlášení.
- `node tests/chat.test.mjs` – chat (místnosti, přístup, hosté) a bazar (fotky, soukromá vlákna) v DB.
- `node tests/polls.test.mjs` – ankety (zakládání, hlasování, anonymní / veřejné, konec), dotazy a připomínky (29), přečteno na serveru (30).
- `node tests/favorites.test.mjs` – oblíbené buildy a decky (35), oblíbené díly (49).
- `node tests/stats.test.mjs` – stats: počítadla, rekordy, filtry, soukromí, profil, komunitní ladder (36), stats turnaje (37).
- `node tests/extras.test.mjs` – kontrola registrací, chyby z telefonů, záloha, vzájemná bilance (21, 25), soukromí a `admin_counts` (34).
- `node tests/leagues.test.mjs` – ligy: práva správce / organizátorů, ligové turnaje, bodování a bilance (22).
- `node tests/meetings.test.mjs` – meeting osobně / online, akce jen pro organizátory (23).
- `node tests/judge-count.test.mjs` – počítadlo odjudgovaných zápasů (24).
- `node tests/live.test.mjs` – Živě: decky po startu, sledování hráčů, push sledujícím (27), kameraman a vysílání – odkazy Twitch / YouTube (46).
- `node tests/cashier.test.mjs` – pokladník, vstupné, zápis zaplaceno (28).
- `node tests/account.test.mjs` – nahlášení a smazání účtu; `node tests/push.test.mjs` – odběry a push události (outbox).
- `node tests/regclose.test.mjs` – uzávěrka registrace (48): odpočet, zamčení, odemčení, práva.
- `node tests/rate.test.mjs` – limity opakovaných akcí (53): chat, přihlášky (30 s, 10 denně, reset), obecné limity, zavřený bazar.
- `node tests/trumfy.test.mjs` – Trumfy (54): karty, připojení, tahy, tajné balíčky, konec, odveta, vzdání, limit.
- `node tests/ripper.test.mjs` – Ripper v DB: přihlášky, fronta, odpaly / warningy, převzetí arény, vyhlášení (best / sum), Ripper stats (47).
- `node tests/community.test.mjs` – komunity a komunitní trénink v DB (schválení, členové, trénink, výzvy, souboje, meta, standings 31, auto exit 50, odpaly 51).
- `tests/ui-up.sh && python3 tests/ui_smoke.py && python3 tests/bbxst_judge.py && python3 tests/test_tools.py` – proklik v Chrome
  (`tests/judge_handover.py`, `tests/formats_stats.py`, `tests/arenas_status.py`, `tests/fashion_ui.py`, `tests/community_ui.py`, `tests/bbxst_training.py`, `tests/training_bot_ui.py`, `tests/chat_ui.py`, `tests/komunikace_ui.py`, `tests/players_wheel_ui.py`, `tests/extras_ui.py`, `tests/checkin_ui.py`, `tests/leagues_ui.py`, `tests/install_ui.py`, `tests/create_wheel_ui.py`, `tests/tv_modes_ui.py`, `tests/points_hist_ui.py`, `tests/ratchet_wheel_ui.py`, `tests/live_ui.py` a `tests/cashier_ui.py`, `tests/profile_gear_ui.py`, `tests/favorites_ui.py`, `tests/stats_ui.py`, `tests/challenge_ui.py`, `tests/live_video_ui.py`, `tests/tv_custom_ui.py`, `tests/ripper_ui.py` (Ripper + BBXST s mock Battle Passem), `tests/regclose_ui.py`, `tests/online_ui.py`, `tests/fav_parts_ui.py`, `tests/autoexit_ui.py`, `tests/bp_record_ui.py` (mock Battle Pass), `tests/limits_ui.py`, `tests/trumfy_ui.py` každý zvlášť po čerstvém `ui-up.sh`: převzetí judge;
  deathmatch přes testovací nástroje až po finále, vyhodnocení, meta, profil)
  (poslední: zkušební turnaj 16 hráčů přes testovací nástroje až po ukončení).
Když měníš SQL, přidej nový soubor i do `tests/reset_db.sh`. Po změně logiky nebo DB pusť testy.

## Testovací nástroje
V Řízení turnaje (jen admin): přidání N testovacích hráčů bez účtu (nick „T-…“, náhodný deck bez opakovaných
dílů) a náhodné dohrání otevřených zápasů včetně soubojů s beyi (kvůli vyhodnocení). Jen přes existující RPC (`add_walkin`, `submit_game`), bez změn DB.

## Na vyřízení (dohodnuté s Adamem)
- **Stats – další várka** (místo achievementů je Stats, první várka hotová v 36): Adam si stats ještě ladí v tabulce;
  tajné stats („???“, dokud je nikdo nemá), další nápady: Inženýr (výhry s N různými comby), Jednička (sada jedním beyem).
- **Report z turnaje vyšperkovat** (záložka Vyhodnocení / sdílení výsledků).
- **Připomínka turnaje + kalendář** (.ics, upozornění den předem) – později.
- **NFC** – později: nálepky na arénách s odkazem do BBXST na frontu arény (otevře každý telefon i iPhone, bez Web NFC), případně
  NFC kartička hráče místo QR (Web NFC čte / zapisuje jen Chrome na Androidu – judge; telefon na telefon nejde, QR musí zůstat jako záloha),
  zápis a zamčení nálepek z BBXU.
- **Méně stahování dat na turnaji**: při bodu (`live_score`) jen upravit skóre v telefonu místo `load()` celého turnaje
  (egress Free plánu 5 GB / měsíc); `watchMyMatches` v app.js poslouchá všechny `matches` bez filtru.
- Zamítnuto (neřešit): oznámení „jsi další na řadě“, sporný souboj na později, samoobsluha check-inu, zopakovat turnaj,
  převod dat z Google Sheets (BBXU začíná od nuly). Výsledky na Discord zatím ne.
