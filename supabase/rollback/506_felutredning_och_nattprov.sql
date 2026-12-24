-- Återställning av 506. Kör i en transaktion. Källorna före 506 ordagrant; en senare ändring stoppar.
do $ater506$
declare r record;
begin
  for r in select * from (values
      ('zeus_selftest_tekniskt_hos_zeus_497()', '872a6b912271cd742d2e4a47274efbec', '2e4b551cac94340ee8782ec80e7a1827', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_tekniskt_hos_zeus_497()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s text := 'prov497-' || gen_random_uuid();
  a uuid; b uuid; c uuid; d uuid; k uuid;
  x zeus_agarbeslut;
  prov boolean[] := '{}';
  v_fel text;
begin
  begin
    -- 1. Tid: 49 timmar utan kvittens byter mottagare två gånger, utan ägarkort.
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, skapad_at)
      values ('arbete', 'projektslut_verifiering', s || 'a', 'Verifiera helheten', 'prov', 'claude', 'Kör provet.', now() - interval '49 hours')
      returning id into a;
    perform zeus_leveranssvep_475(a);
    prov[1] := exists (select 1 from zeus_arende where id = a and ansvarig = 'codex' and leverans_sedan_475 = now()
                         and nasta_atgard like 'Codex (497): % | Kör provet.');
    update zeus_arende set leverans_sedan_475 = now() - interval '49 hours' where id = a;
    perform zeus_leveranssvep_475(a);
    prov[1] := prov[1] and exists (select 1 from zeus_arende where id = a and ansvarig = 'claude'
                                     and nasta_atgard like 'Claude (497): % | Kör provet.')
               and not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a);
    -- 2. "Riktning" från en utredning blir inget kort.
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
      values ('incident', 'stoppvakt', s || 'b', 'Zeus har stannat', 'prov', 'agaren', 'Behöver ägaren (261, riktning): avfärda')
      returning id into b;
    prov[2] := zeus_utredning_agarfraga_269(b) is null;
    prov[2] := prov[2] and exists (select 1 from zeus_arende where id = b and ansvarig = 'claude')
               and not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || b);
    -- 3. En nyckel är ägarens, och kortet säger vad ett ja gör.
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
      values ('incident', 'stoppvakt', s || 'c', 'Zeus har stannat', 'prov', 'agaren', 'Behöver ägaren (261, nyckel): prov')
      returning id into c;
    k := zeus_utredning_agarfraga_269(c);
    select * into x from zeus_agarbeslut where id = k;
    prov[3] := coalesce(x.status = 'vantar' and x.rubrik like 'En nyckel behövs: %' and x.vid_ja like 'Zeus lägger ärendet hos Claude%'
                        and x.risk is not null and x.rekommendation is not null and x.forklaring !~ '[0-9a-f]{8}-', false);
    -- 4. Svaret startar arbete och kortet får ett resultat.
    update zeus_agarbeslut set status = 'ja' where id = k;
    prov[4] := exists (select 1 from zeus_agarbeslut where id = k and status = 'verkstalld' and resultat like 'Ärendet ligger nu hos Claude.%')
               and exists (select 1 from zeus_arende where id = c and ansvarig = 'claude' and nasta_atgard like '%Ägaren har gjort sin del%');
    -- 5. Ett kort där ett ja inte startar något visas aldrig.
    k := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'zeus', 'kategori', 'riktning',
      'rubrik', 'Prov 497 ' || s, 'forklaring', 'Arbetet har stannat.', 'rekommendation', 'Prioritera.', 'risk', 'Står still.',
      'alternativ', jsonb_build_array('Ja', 'Nej'), 'vid_ja', 'Följ upp manuellt.', 'vid_nej', 'Väntar.'));
    prov[5] := exists (select 1 from zeus_agarbeslut where id = k and status = 'omklassificerad')
               and exists (select 1 from zeus_arende where kalla = 'agarkort_ofullstandigt' and ansvarig = 'claude'
                             and rubrik = 'Prov 497 ' || s);
    -- 6. Granskarens stopp ligger hos en assistent och utreds inte av en modell.
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, skapad_at)
      values ('incident', 'styrflagga', s || 'd', 'Styrningsflagga', 'governance_escalation', 'zeus', 'Rätta', now() - interval '30 hours')
      returning id into d;
    prov[6] := exists (select 1 from zeus_arende z where id = d and ansvarig = 'claude' and zeus_leveranssteg_475(z) is null)
               and zeus_utredning_starta(d, 'svep') is null;
    prov[6] := prov[6] and exists (select 1 from zeus_arende where id = d and klass = 'incident');
    -- 7. En gammal överlämning blir inget kort; fler än tre granskningsrundor blir ett läsbart kort.
    d := zeus_overlamna_476(s, 'codex', 'Gammal överlämning', now(), null, null, now() - interval '49 hours');
    prov[7] := exists (select 1 from zeus_arende where id = d and ansvarig = 'claude' and steg_476 = 3)
               and not exists (select 1 from zeus_agarbeslut where bunt = 'overlamning476:' || d);
    d := zeus_overlamna_476('pr:2147483645', 'claude', 'Beslut behövs', now(), 'claude/' || s, 2147483645, now(), 4);
    select * into x from zeus_agarbeslut where bunt = 'overlamning476:' || d;
    prov[7] := prov[7] and coalesce(x.status = 'vantar' and x.rubrik like 'Tre granskningar%' and x.vid_ja like 'Zeus lägger arbetet%', false);
    update zeus_agarbeslut set status = 'nej' where id = x.id;
    prov[7] := prov[7] and exists (select 1 from zeus_arende where id = d and ansvarig = 'claude' and nasta_atgard like '%stäng ändringen%');
    raise exception using errcode = 'Z0497';
  exception
    when sqlstate 'Z0497' then null;
    when others then v_fel := sqlstate || ' ' || left(sqlerrm, 200);
  end;
  prov[8] := (select count(*) = 3 from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgenabled = 'O'
                and t.tgname in ('zeus_agarbeslut_t_kort_497', 'zeus_utredning_svar_497', 'zeus_svar_ej_verkstallt_497'))
             and (select count(*) = 15 from zeus_kalla_497)
             and not exists (select 1 from zeus_kalla_497 q where md5(pg_get_functiondef(('public.' || q.fn)::regprocedure)) <> q.efter);
  prov[9] := not exists (select 1 from pg_proc p cross join unnest(array['anon', 'authenticated', 'service_role']) r
                          where p.pronamespace = 'public'::regnamespace and p.proname ~ '_497$' and has_function_privilege(r, p.oid, 'execute'))
             and not has_table_privilege('authenticated', 'public.zeus_kalla_497', 'select');
  return query select i || '. ' || n, coalesce(prov[i], false), case when i < 8 then v_fel end
    from unnest(array['tid byter mottagare', 'riktning från en modell blir inget kort', 'nyckel är ägarens med läsbart kort',
      'ett svar startar arbete', 'ett kort utan verkan visas inte', 'granskarens stopp utreds inte av en modell',
      'överlämningar', 'källor och triggrar', 'rättigheter']) with ordinality u(n, i);
end $function$
$kalla506$),
      ('zeus_selftest_flodesprov_planerare_489()', 'd2a7d15935eeb50076c8998a3d5aa26c', '84de2276a1045be8c8ac86f7cf4a71db', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_flodesprov_planerare_489()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  t constant text := zeus_flodesprov_instruktion_489();
  rad text;
  krav jsonb;
  kalla text := pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure);
  m text;
  f text;
begin
  rad := substring(t from E'\n(FLÖDE: [^\n]+)\n');
  krav := zeus_flodesprov_regler_437(array[rad]);
  test := 'instruktionens exempel godtas av 437:s regel som ett flöde med fyra steg';
  ok := rad is not null and jsonb_array_length(krav) = 1 and krav -> 0 ->> 'typ' = 'flode'
        and jsonb_array_length(krav -> 0 -> 'steg') = 4;
  detalj := coalesce(krav::text, 'inget exempel'); return next;

  test := 'instruktionen nämner gränserna i 437:s regel och har ingen egen regelrad';
  ok := t like '%högst 8 steg%' and t like '%högst 5 flöden%' and t like '%sista steget är vänta på%'
        and t like '%börjar med /%' and t like '%80 tecken%' and t like '%[QA ...]%' and length(t) < 2000
        and position(E'\n\nRegler: 1–20 delar i ordning.' in t) = 0 and t like E'\n\nFlödesprov (437):%';
  detalj := length(t) || ' tecken'; return next;

  test := 'zeus_nasta_plan_lagg sätter in instruktionen bara när flodesprov.aktiv är på, efter planeringsmallen';
  ok := kalla like '%zeus_installning(''flodesprov.aktiv'') = ''true''::jsonb%'
        and position('zeus_flodesprov_infoga_489(v_mal)' in kalla) > position('zeus_byggplan_planeringsmal(p_projekt)' in kalla)
        and position('zeus_flodesprov_infoga_489(v_mal)' in kalla) < position('zeus_plan_omforsok_356(p_projekt)' in kalla);
  detalj := md5(kalla); return next;

  test := 'instruktionen står före lärdomarna och den sista regelraden före svarsformatet; mål utan helt svarsformat (kapat) oförändrat';
  f := E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
       || '{"motivering": "...", "delar": [{"nr": 1, "titel": "...", "mal": "...", "klart_nar": ["..."],'
       || ' "sokvagar": ["..."], "uppskattad_sek": 50, "klass": "koda-liten"}]}';
  m := E'Tes\n\nRegler: 1–20 delar i ordning. A\n\nKrav\n\nRegler: 1–20 delar i ordning. B' || f;
  ok := zeus_flodesprov_infoga_489(m)
          = E'Tes\n\nRegler: 1–20 delar i ordning. A\n\nKrav' || t || E'\n\nRegler: 1–20 delar i ordning. B' || f
        and zeus_flodesprov_infoga_489(E'Krav\n\nLärdomar från tidigare byggordrar (detta projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f)
          = E'Krav' || t || E'\n\nLärdomar från tidigare byggordrar (detta projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f
        and zeus_flodesprov_infoga_489(E'Krav\n\nLärdomar från tidigare byggordrar (alla projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f)
          = E'Krav' || t || E'\n\nLärdomar från tidigare byggordrar (alla projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f
        -- 363 kapar vid 8000 tecken: i kraven, i reglerna eller mitt i svarsformatet. 367 bygger om sådana mål.
        and zeus_flodesprov_infoga_489(E'Tes\n\nKrav kapade') = E'Tes\n\nKrav kapade'
        and zeus_flodesprov_infoga_489(E'Krav\n\nRegler: 1–20 delar i ordning. B' || left(f, length(f) - 10))
          = E'Krav\n\nRegler: 1–20 delar i ordning. B' || left(f, length(f) - 10)
        and zeus_flodesprov_infoga_489(E'Krav' || f || E'\n\nRegler: 1–20 delar i ordning. C') = E'Krav' || f || E'\n\nRegler: 1–20 delar i ordning. C'
        and zeus_flodesprov_infoga_489(null) is null;
  detalj := null; return next;

  test := 'zeus_nasta_plan_lagg behåller ägare, ACL, security definer och search_path';
  ok := (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
           from pg_proc p where p.oid = 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure)
        = '{postgres=X/postgres}|postgres|true|search_path=public';
  detalj := null; return next;

  test := 'zeus_nasta_plan_lagg och 409:s och 439:s självtester har 489:s kontrollsummor (saknade självtester hoppas över)';
  ok := md5(kalla) = 'eab6ea8f96f68d73fe7658af33c75569'
        and (to_regprocedure('public.zeus_selftest_planstopp_409()') is null
             or md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_planstopp_409()'))) = '03ff9b66d515262d5d9539ea94ec61ad')
        and (to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()') is null
             or md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()'))) = '49a28882b926f8387cc39383b680be3a');
  detalj := null; return next;
end $function$
$kalla506$),
      ('zeus_selftest_kritisk_omforsok_439()', '40859f289a2bca873f8a984aa505169a', '49a28882b926f8387cc39383b680be3a', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_kritisk_omforsok_439()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  har409 boolean := to_regprocedure('public.zeus_selftest_planstopp_409()') is not null;
  k text := pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure);
  r record;
begin
  test := '1. källor';
  if not har409 then
    ok := true; detalj := '409 finns inte här (kedjans bas)';
  else
    ok := md5(k) = '7891a90bd398668ae3f33db6e83d162a'
          and md5(pg_get_functiondef('public.zeus_selftest_g0_kedja_400()'::regprocedure)) = 'ea62282d9570761fae318ef3415c74eb'
          and md5(pg_get_functiondef('public.zeus_selftest_planstopp_409()'::regprocedure)) = '03ff9b66d515262d5d9539ea94ec61ad';
    detalj := md5(k);
  end if;
  return next;
  test := '2. 439:s gren står efter takvillkoret och före familjens och det fria valets villkor, en gång';
  if not har409 then
    ok := true; detalj := '409 finns inte här (kedjans bas)';
  else
    ok := (length(k) - length(replace(k, '-- 439: ett omtag efter ett nekat', ''))) / length('-- 439: ett omtag efter ett nekat') = 1
          and strpos(k, 'when v_omf >= v_max then') < strpos(k, '-- 439: ett omtag efter ett nekat')
          and strpos(k, '-- 439: ett omtag efter ett nekat') < strpos(k, 'when v_lev is null or v_mod is null then')
          and strpos(k, 'when v_lev is null or v_mod is null then') < strpos(k, 'when v_lev = any (v_fam) then');
    detalj := '';
  end if;
  return next;
  test := '3. 409:s och 400:s självtester är gröna';
  if not har409 then
    ok := true; detalj := '409 finns inte här (kedjans bas)';
  else
    select count(*) filter (where s.ok is true) as g, count(*) as a into r from public.zeus_selftest_planstopp_409() s;
    ok := r.a > 0 and r.g = r.a; detalj := '409 ' || r.g || '/' || r.a;
  end if;
  return next;
  test := '4. rättigheter: ingen API-roll kör självtestet';
  ok := not has_function_privilege('anon', 'public.zeus_selftest_kritisk_omforsok_439()', 'execute')
        and not has_function_privilege('authenticated', 'public.zeus_selftest_kritisk_omforsok_439()', 'execute')
        and not has_function_privilege('service_role', 'public.zeus_selftest_kritisk_omforsok_439()', 'execute')
        and (select coalesce(p.proacl::text, '') || '|' || p.prosecdef::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
               from pg_proc p where p.oid = 'public.zeus_plan_omforsok_356(uuid)'::regprocedure)
            = '{postgres=X/postgres}|true|search_path=public';
  detalj := '';
  return next;
end $function$
$kalla506$),
      ('zeus_selftest_planstopp_409()', 'bd384ffead8aa6ccfbe0874ef7c2e010', '03ff9b66d515262d5d9539ea94ec61ad', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_planstopp_409()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  return query select '1. källor'::text,
    md5(pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure)) = '7891a90bd398668ae3f33db6e83d162a'
    and md5(pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure)) = 'eab6ea8f96f68d73fe7658af33c75569'
    and md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) = '53b6561d56b6155df1ec24c6b43f94dd'
    and md5(pg_get_functiondef('public.zeus_selftest_g0_kedja_400()'::regprocedure)) = 'ea62282d9570761fae318ef3415c74eb',
    'de fyra ersatta funktionerna har 409:s källa';
  return query select '2. rättigheter'::text,
    (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres}' and p.prosecdef
                     and pg_get_userbyid(p.proowner) = 'postgres'
                     and array_to_string(p.proconfig, ',') = 'search_path=public, pg_temp')
       from pg_proc p join pg_namespace s on s.oid = p.pronamespace
      where s.nspname = 'public' and p.proname like 'zeus\_%\_409')
    and (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and p.proname like 'zeus\_%\_409') = 5,
    'fem funktioner, security definer, ingen API-roll';
  return query select '3. utan rader'::text,
    zeus_plan_stopp_409(null) is null and not zeus_plan_tekniskt_stopp_409(null)
    and zeus_plan_vantelage_409(null, null) is null
    and zeus_plan_stopp_409('00000000-0000-0000-0000-000000000409'::uuid) is null,
    'ett okänt uppdrag är inget stopp och har inget läge';
  return query select '4. 400:s självtest'::text,
    coalesce((select bool_and(x.ok) from zeus_selftest_g0_kedja_400() x), false),
    '400:s självtest är grönt med 409:s källor';
end $function$
$kalla506$),
      ('zeus_selftest_g0_kedja_400()', '9f789153f8951fa4f328f488fb8a37b5', 'ea62282d9570761fae318ef3415c74eb', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_g0_kedja_400()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  krav_sida constant jsonb := '[{"typ":"sida"}]';
  fakta_ok constant jsonb := '{"http_status":200,"text_tecken":500,"konsolfel":0,"priser":0,"formular":0,"betalning":0,"inloggning":0,"markorer":{},"api":{}}';
begin
  -- Ersatta källor (md5(pg_get_functiondef)), före -> efter:
  --   zeus_projekt_leveranskvitto_bedom(uuid)  350b477923b97dd789dc1d9e5b7b7f9b -> c7eef7258d7b4c4204b70dc60a6a3885
  --   zeus_byggplan_planera()                  506446cf6c4489d2fe4da3da5fd7a9e5 -> 53b6561d56b6155df1ec24c6b43f94dd
  --   zeus_plan_formatfel_356(uuid)            0597fd89dfcf76e04550b84a147108d2 -> b58d65364e8d19f65960bb5f80698e3f
  --   zeus_plan_omforsok_356(uuid)             975fe98559d0707167b5cf18a92db6ec -> 7891a90bd398668ae3f33db6e83d162a
  --   zeus_byggplan_fran_beslutsko()           cc024fda5271b81be9742311bb2795cc -> 0d7d48fa129d2c6b98997deb57281a19
  --   zeus_verkstall_plan_370()                b9d1fe052e69ef9d3942dac92ee3b886 -> c686dd0678ce38bc2980ae05c15e5ad3
  --   zeus_byggorder_vantar(uuid)              6a8f539de1c65d9c7e633fe045ddf2e5 -> 0c53f802ac9402d8da704bd6621e5dbb
  --   zeus_moln_begar_bygge_intern()           75e60203e61a6d814e42cb84bd79c05d -> 709ced2c7063f9fb1262b4a81cbc9a4a
  --   zeus_projektbygge_klar_388(uuid)         d0af9e1ade32cbb191e857372cf0f104 -> 2e7112ba3502a3bf79ec82388b6ea145
  --   zeus_selftest_kort_startunderlag_332()   fc8e28f728be9e59e41c8c27d99e9af1 -> 95f142edb86b6b7ee2e2fdde4c3df4e6
  --   zeus_selftest_inga_smatak_252()          6f0ff1c4c1f6e6c975ac292eba3fa763 -> 7dfc66dd10c8fd39b84b1753fb67aadd
  return query select '1. källor'::text,
    md5(pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure)) = 'c7eef7258d7b4c4204b70dc60a6a3885'
    and md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) = '53b6561d56b6155df1ec24c6b43f94dd'
    and md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure)) = 'b58d65364e8d19f65960bb5f80698e3f'
    and md5(pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure)) = '7891a90bd398668ae3f33db6e83d162a'
    and md5(pg_get_functiondef('public.zeus_byggplan_fran_beslutsko()'::regprocedure)) = '0d7d48fa129d2c6b98997deb57281a19'
    and md5(pg_get_functiondef('public.zeus_verkstall_plan_370()'::regprocedure)) = 'c686dd0678ce38bc2980ae05c15e5ad3'
    and md5(pg_get_functiondef('public.zeus_byggorder_vantar(uuid)'::regprocedure)) = '0c53f802ac9402d8da704bd6621e5dbb'
    and md5(pg_get_functiondef('public.zeus_moln_begar_bygge_intern()'::regprocedure)) = '709ced2c7063f9fb1262b4a81cbc9a4a'
    and md5(pg_get_functiondef('public.zeus_projektbygge_klar_388(uuid)'::regprocedure)) = '2e7112ba3502a3bf79ec82388b6ea145'
    and md5(pg_get_functiondef('public.zeus_selftest_inga_smatak_252()'::regprocedure)) = '7dfc66dd10c8fd39b84b1753fb67aadd'
    and md5(pg_get_functiondef('public.zeus_selftest_kort_startunderlag_332()'::regprocedure)) = '95f142edb86b6b7ee2e2fdde4c3df4e6',
    'de elva ersatta funktionerna har 400:s källa';
  return query select '2. rättigheter'::text,
    (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres,service_role=X/postgres}' and p.prosecdef)
       from pg_proc p where p.oid in ('public.zeus_projekt_provkrav_moln_400(uuid)'::regprocedure,
                                      'public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)'::regprocedure,
                                      'public.zeus_projekt_leveranskvitto_arende_400(uuid)'::regprocedure))
    and (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres}')
           from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and p.proname like '%\_400' and p.proname not in
                ('zeus_projekt_provkrav_moln_400', 'zeus_projekt_innehallsprov_moln_400', 'zeus_projekt_leveranskvitto_arende_400')),
    'molnfunktionerna bara service_role; övriga ingen API-roll';
  return query select '3. generiskt prov'::text,
    (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida, 'generiskt', true, 'fakta', fakta_ok)) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida, 'generiskt', true,
               'fakta', fakta_ok || '{"text_tecken":150}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok || '{"http_status":404}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok || '{"felgrans":true}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok || '{"mall":true}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok - 'konsolfel')) ->> 'ok')::boolean,
    '200, 200 tecken, ingen felgräns, inte mallen och inga skriptfel räcker; annars inte';
  return query select '4. sidkontrollen och API'::text,
    (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', '[{"typ":"sida"},{"typ":"api","sokvag":"/a"}]'::jsonb,
       'fakta', fakta_ok || '{"http_status":404,"text_tecken":0,"api":{"/a":{"status":200,"json":true}}}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true,
       'krav', '[{"typ":"sida"},{"typ":"api","sokvag":"/a"},{"typ":"priser"}]'::jsonb,
       'fakta', fakta_ok || '{"http_status":500,"text_tecken":0,"priser":3,"api":{"/a":{"status":200,"json":true}}}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', '[{"typ":"sida"},{"typ":"api","sokvag":"/a"}]'::jsonb,
       'fakta', fakta_ok || '{"konsolfel":1,"api":{"/a":{"status":200,"json":true}}}')) ->> 'ok')::boolean,
    'bara API-krav hoppar över sidan; en trasig startsida med andra krav och skriptfel räcker aldrig';
  return query select '5. 376 och styrkriterier'::text,
    (zeus_leveranskvitto_innehall_400('{"gick":true,"priser":3}') ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400('{"gick":true,"priser":0}') ->> 'ok')::boolean
    and zeus_provkrav_styrtext_400('Kostnaden överstiger aldrig den godkända budgeten')
    and not zeus_provkrav_styrtext_400('Formuläret sparar anmälan')
    and zeus_webbprov_krav_400(array['WEBBPROV: rubrik | text | Om oss']) = '[{"typ":"webbprov","id":"rubrik","art":"text","varde":"Om oss"}]'::jsonb
    and zeus_webbprov_krav_400(array['WEBBPROV: x | tal | 12']) = '[{"typ":"webbprov_ogiltig"}]'::jsonb,
    '376:s prov, styrkriterierna och 387:s WEBBPROV-rader';
end $function$
$kalla506$),
      ('zeus_selftest_plan_omforsok_356()', '0bd79576dd4c88e8551065f60e48964e', 'f2c5abd5a0c3d29116ab03f15a638c99', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_plan_omforsok_356()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. rättigheter: de nya funktionerna och de ersatta har ingen API-roll, triggern går efter 230/333:s, 343:s vakt har hindrets och stoppvaktens md5 och 355:s vakt 343:s, stoppvakten hoppar över 356 och felvägen ger ett ärende',
    '2. ett nekat format blir failed med orsaken (inte completed), utan felkö, med händelsen byggplan_planering_misslyckad',
    '3. utan belagt modellval: inget nytt försök, hindret säger varför (356) och ett ärende hos claude, aldrig en fråga',
    '4. ett nekat format räknas inte mot dygnsspärren: med en annan familj med godtaget planförslag läggs omförsöket med via omforsok_356',
    '5. samma modellfamilj som fick förslaget nekat väljs aldrig för omförsöket',
    '6. högst bygge.plan_omforsok_max omförsök per dygn, sedan ärendet',
    '7. grindarna står kvar före 356: nödstoppet, bygge.planera_auto, mandatet, budgeten och ägarens Proceed (237/332)',
    '8. ett nekande utan modellsvar (molnet läste inte repot) räknas som förut: completed och dygnsspärren',
    '9. timplaneringen öppnar ärendet för ett projekt som redan står på 356:s hinder, en gång',
    '10. omförsökets villkor ett i taget: Växelns val högst 6 timmar gammalt, olåst, i arbetsytan zeus och klassen skriva; belägget ett klart anrop i klassen skriva med samma modell; taket kläms till 0-5; ett nekande med tillåtet omförsök öppnar inget ärende',
    '11. stoppvakten frågar inte ägaren om ett projekt vars planförslag nekades (men om ett projekt utan nästa steg); ärendet stängs när planeringen fungerar igen och öppnas inte igen för samma nekande; ett fel i felhanteringen blir ett ärende hos claude'];
  fel text[] := array_fill(null::text, array[11]);
  wsz uuid := (select id from zeus_workspaces where slug = 'zeus');
  pid uuid;
  pid2 uuid;
  ide uuid;
  t1 uuid;
  t2 uuid;
  t3 uuid;
  t5 uuid;
  t6 uuid;
  tb uuid;
  tb3 uuid;
  tb4 uuid;
  pid3 uuid;
  pid9 uuid;
  pidk uuid;
  wsp uuid := (select id from zeus_workspaces where slug = 'projekt');
  v2 jsonb;
  nk int;
  k int;
  v jsonb;
  h text;
  a zeus_arende;
  n int;
  j int;
  fragor0 int;
begin
  -- 1
  begin
    if exists (select 1 from pg_proc p where p.oid in (
                 to_regprocedure('public.zeus_plan_formatfel_356(uuid)'), to_regprocedure('public.zeus_plan_omforsok_356(uuid)'),
                 to_regprocedure('public.zeus_plan_arende_356(uuid,jsonb,uuid)'), to_regprocedure('public.zeus_plan_misslyckad_356(uuid,text)'),
                 to_regprocedure('public.zeus_byggplan_nekad_356()'), to_regprocedure('public.zeus_nasta_plan_hinder(uuid)'),
                 to_regprocedure('public.zeus_nasta_plan_lagg(uuid,text)'), to_regprocedure('public.zeus_byggplan_planera()'),
                 to_regprocedure('public.zeus_plan_fel_356(uuid,text,text,text)'), to_regprocedure('public.zeus_stoppvakt()'))
                 and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                      or has_function_privilege('service_role', p.oid, 'execute') or not p.prosecdef)) then
      fel[1] := 'en funktion är öppen för en API-roll eller inte security definer';
    elsif (select count(*) from pg_proc p where p.oid in (
                 to_regprocedure('public.zeus_plan_formatfel_356(uuid)'), to_regprocedure('public.zeus_plan_omforsok_356(uuid)'),
                 to_regprocedure('public.zeus_plan_arende_356(uuid,jsonb,uuid)'), to_regprocedure('public.zeus_plan_misslyckad_356(uuid,text)'),
                 to_regprocedure('public.zeus_byggplan_nekad_356()'), to_regprocedure('public.zeus_plan_fel_356(uuid,text,text,text)'))) <> 6 then
      fel[1] := 'en hjälpare saknas';
    elsif not exists (select 1 from pg_trigger t where t.tgrelid = 'agent_tasks'::regclass and t.tgname = 'zeus_zz_byggplan_nekad_356'
                        and t.tgfoid = 'zeus_byggplan_nekad_356()'::regprocedure and t.tgenabled = 'O')
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'agent_tasks'::regclass and t.tgname = 'zeus_byggplan_ur_uppdrag'
                        and t.tgfoid = 'zeus_byggplan_ur_uppdrag()'::regprocedure and t.tgenabled = 'O')
       or (select max(t.tgname) from pg_trigger t where t.tgrelid = 'agent_tasks'::regclass and not t.tgisinternal
             and t.tgname like 'zeus%' and (t.tgtype & 2) = 0 and (t.tgtype & 16) <> 0) <> 'zeus_zz_byggplan_nekad_356' then
      fel[1] := 'triggern saknas, är avstängd eller går inte sist bland efter-triggrarna';
    elsif position(md5(pg_get_functiondef('zeus_nasta_plan_hinder(uuid)'::regprocedure))
                   in pg_get_functiondef('zeus_selftest_rokprov_343()'::regprocedure)) = 0 then
      fel[1] := '343:s självtest vaktar inte hindrets källa';
    elsif position(md5(pg_get_functiondef('zeus_stoppvakt()'::regprocedure))
                   in pg_get_functiondef('zeus_selftest_rokprov_343()'::regprocedure)) = 0 then
      fel[1] := '343:s självtest vaktar inte stoppvaktens källa';
    elsif position(md5(pg_get_functiondef('zeus_selftest_rokprov_343()'::regprocedure))
                   in pg_get_functiondef('zeus_selftest_platstak_355()'::regprocedure)) = 0 then
      fel[1] := '355:s självtest vaktar inte 343:s självtest';
    elsif position('a.signatur = ''byggplan356:'' || bp.id' in pg_get_functiondef('zeus_stoppvakt()'::regprocedure)) = 0
       or position('zeus_plan_omforsok_356(bp.id)' in pg_get_functiondef('zeus_stoppvakt()'::regprocedure)) = 0 then
      fel[1] := 'stoppvakten hoppar inte över projekt som står på 356';
    elsif position('perform zeus_plan_fel_356(new.id, ''trigger'', sqlstate, sqlerrm);' in pg_get_functiondef('zeus_byggplan_nekad_356()'::regprocedure)) = 0
       or position('perform zeus_plan_fel_356(null, ''planera'', sqlstate, sqlerrm);' in pg_get_functiondef('zeus_byggplan_planera()'::regprocedure)) = 0 then
      fel[1] := 'felvägen går inte till zeus_plan_fel_356';
    end if;
  exception when others then fel[1] := sqlerrm;
  end;

  -- 2-11: fixturer i en undertransaktion som alltid rullas tillbaka.
  begin
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    -- Växelns verkliga val i drift ska inte styra provet: äldre modellval och belägg räknas inte.
    delete from agent_events where event_type in ('modellval', 'byggplan_foreslagen');
    fragor0 := (select count(*) from zeus_agarbeslut where project_id in
             (select id from board_projects where name like 'Självtest 356%'));
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Självtest 356', 'Fixtur för självtest 356. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 356.')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (wsz, 'Självtest 356', '{"problem": "Prov för 356."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 1000, 0, 0, 0, '{}'::text[], 'Prov för 356.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    if zeus_nasta_plan_hinder(pid) is not null then
      raise exception 'fixturen kan inte planeras: %', zeus_nasta_plan_hinder(pid);
    end if;

    -- Ett planeringsuppdrag som en billig modell (deepseek) svarar på utan JSON-block, som mistral i drift.
    t1 := zeus_nasta_plan_lagg(pid, 'planera');
    if t1 is null then raise exception 'fixturen: inget planeringsuppdrag lades'; end if;
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
    values (wsz, t1, 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.01, 'selftest');
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.01, tokens_in = 10, tokens_out = 10 where task_id = t1;
    update agent_tasks set status = 'completed', completed_at = now(), result = 'Byggplan föreslagen. Budget kvar.' where id = t1;

    -- 2
    begin
      if coalesce((select status from agent_tasks where id = t1), '') <> 'failed' then
        fel[2] := 'uppdraget står som ' || (select status from agent_tasks where id = t1);
      elsif coalesce((select error from agent_tasks where id = t1), '') not like 'Planeringsförslaget nekades (356): zeus_spärr: svaret saknar ett JSON-block med planen%' then
        fel[2] := 'orsaken saknas: ' || coalesce((select error from agent_tasks where id = t1), 'ingen');
      elsif coalesce((select i_felko from agent_tasks where id = t1), true) then
        fel[2] := 'uppdraget hamnade i felkön';
      elsif not exists (select 1 from agent_events e where e.task_id = t1 and e.event_type = 'byggplan_forslag_nekat') then
        fel[2] := '230/333:s händelse saknas';
      elsif not exists (select 1 from agent_events e where e.task_id = t1 and e.event_type = 'byggplan_planering_misslyckad'
                          and e.data -> 'modeller' = '["deepseek/deepseek-flash"]'::jsonb) then
        fel[2] := 'händelsen byggplan_planering_misslyckad saknas eller saknar modellen';
      elsif exists (select 1 from agent_events e where e.task_id = t1 and e.event_type = 'plan356_fel') then
        fel[2] := 'triggern loggade ett fel';
      end if;
    exception when others then fel[2] := sqlerrm;
    end;

    -- 3: inget fritt modellval finns, alltså inget belagt nytt försök.
    begin
      h := zeus_nasta_plan_hinder(pid);
      select * into a from zeus_arende where kalla = 'byggplan_omforsok' and signatur = 'byggplan356:' || pid;
      if coalesce(h, '') not like 'vantar: Växeln har inget färskt fritt modellval%(356, ärende hos claude)' then
        fel[3] := 'hindret: ' || coalesce(h, 'inget');
      elsif a.id is null or a.ansvarig <> 'claude' or a.klass <> 'arbete' or a.status <> 'oppen' or a.project_id is distinct from pid
            or a.task_id is distinct from t1 or a.migration is distinct from '356' or a.beskrivning not like '%svaret saknar ett JSON-block%' then
        fel[3] := 'ärendet saknas eller är fel: ' || coalesce(a.ansvarig || ' ' || a.klass || ' ' || a.status, 'inget');
      elsif zeus_byggplan_planera() is not null and exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%' and t.id <> t1) then
        fel[3] := 'timplaneringen lade ett blint omförsök';
      elsif (select count(*) from zeus_agarbeslut where project_id in
             (select id from board_projects where name like 'Självtest 356%')) <> fragor0 then
        fel[3] := 'en fråga till ägaren skapades';
      elsif (select count(*) from zeus_utredning u where u.arende_id = a.id) > 0 then
        fel[3] := 'ärendet fick en utredning';
      end if;
    exception when others then fel[3] := sqlerrm;
    end;

    -- 4: Växelns fria val är anthropic/claude-sonnet-5-5. Utan godtaget planförslag väntar projektet; med ett läggs
    -- omförsöket.
    begin
      insert into agent_events (event_type, data)
      values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', wsz, 'locked', false,
                                              'selected', jsonb_build_object('provider', 'anthropic', 'model', 'claude-sonnet-5-5')));
      h := zeus_nasta_plan_hinder(pid);
      if coalesce(h, '') not like 'vantar: Växeln väljer anthropic/claude-sonnet-5-5 i klassen skriva, och den modellen har inget godtaget planförslag (356, ärende hos claude)' then
        fel[4] := 'hindret utan godtaget planförslag: ' || coalesce(h, 'inget');
      end if;
      insert into agent_tasks (goal, workspace_id, created_at)
      values ('Självtest 356: belägg för ett godtaget planförslag', wsz, now() - interval '3 days') returning id into tb;
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, tb, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.5, 'selftest');
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = tb;
      insert into agent_events (task_id, event_type, data) values (tb, 'byggplan_foreslagen', '{}'::jsonb);
      h := zeus_nasta_plan_hinder(pid);
      if fel[4] is not null then
        null;
      elsif h is not null then
        fel[4] := 'hindret efter ett nekat format med ett belagt val: ' || h;
      else
        t2 := zeus_nasta_plan_lagg(pid, 'planera');
        if t2 is null then
          fel[4] := 'inget omförsök lades';
        elsif not exists (select 1 from agent_events e where e.task_id = t2 and e.event_type = 'byggplan_planering'
                            and e.data ->> 'via' = 'omforsok_356' and e.data ->> 'via_fran' = 'planera'
                            and (e.data ->> 'forsok')::int = 1 and e.data -> 'omforsok_356' ->> 'vaxelns_val' = 'anthropic/claude-sonnet-5-5') then
          fel[4] := 'omförsöket saknar via omforsok_356, försöket eller valet';
        elsif coalesce((select goal from agent_tasks where id = t2), '') not like '%Omförsök (356): förra planförslaget för projektet nekades (zeus_spärr: svaret saknar ett JSON-block med planen)%' then
          fel[4] := 'målet saknar förra nekandets orsak';
        elsif zeus_nasta_plan_hinder(pid) is distinct from 'vantar: ett planeringsuppdrag pågår' then
          fel[4] := 'hindret medan omförsöket väntar: ' || coalesce(zeus_nasta_plan_hinder(pid), 'inget');
        end if;
      end if;
    exception when others then fel[4] := sqlerrm;
    end;

    -- 5: omförsöket på sonnet nekas också; Växelns val är då samma familj som fick förslaget nekat.
    begin
      if t2 is null then raise exception 'del 4 lade inget omförsök'; end if;
      update agent_tasks set status = 'running', started_at = now() where id = t2;
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, t2, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.5, 'selftest');
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = t2;
      update agent_tasks set status = 'completed', completed_at = now(), result = 'Ingen plan.' where id = t2;
      v := zeus_plan_omforsok_356(pid);
      h := zeus_nasta_plan_hinder(pid);
      if coalesce((select status from agent_tasks where id = t2), '') <> 'failed' then
        fel[5] := 'omförsöket står som ' || (select status from agent_tasks where id = t2);
      elsif coalesce(h, '') not like 'vantar: Växeln väljer anthropic/claude-sonnet-5-5 i klassen skriva, samma modellfamilj%(356, ärende hos claude)' then
        fel[5] := 'hindret: ' || coalesce(h, 'inget');
      elsif v -> 'misslyckade_familjer' is distinct from '["anthropic", "deepseek"]'::jsonb
            or (v ->> 'omforsok_dygn')::int is distinct from 1 or (v ->> 'nekade_dygn')::int is distinct from 2 then
        fel[5] := 'läget: ' || v::text;
      elsif coalesce((select antal from zeus_arende where kalla = 'byggplan_omforsok' and signatur = 'byggplan356:' || pid and status = 'oppen'), 0) <> 2 then
        fel[5] := 'ärendet räknades inte upp vid det andra nekandet';
      end if;
    exception when others then fel[5] := sqlerrm;
    end;

    -- 6: med en ny familj (openai) med godtaget planförslag, men tak 1 omförsök per dygn, läggs inget tredje.
    begin
      insert into zeus_installningar (nyckel, varde, standard, typ, min, max, beskrivning)
      values ('bygge.plan_omforsok_max', '1', '3', 'heltal', 0, 5, 'Självtest 356.')
      on conflict (nyckel) do update set varde = '1';
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, tb, 'skriva', 'openai', 'gpt-6-luna', 'reserverad', 0.5, 'selftest');
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10
       where task_id = tb and provider = 'openai';
      delete from agent_events where event_type = 'modellval';
      insert into agent_events (event_type, data)
      values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', wsz, 'locked', false,
                                              'selected', jsonb_build_object('provider', 'openai', 'model', 'gpt-6-luna')));
      h := zeus_nasta_plan_hinder(pid);
      if coalesce(h, '') not like 'vantar: 1 av högst 1 omförsök efter ett nekat planformat har gjorts det senaste dygnet (356, ärende hos claude)' then
        fel[6] := 'hindret med taket 1: ' || coalesce(h, 'inget');
      else
        update zeus_installningar set varde = '3' where nyckel = 'bygge.plan_omforsok_max';
        if zeus_nasta_plan_hinder(pid) is not null then
          fel[6] := 'med taket 3 och en ny belagd familj: ' || zeus_nasta_plan_hinder(pid);
        end if;
      end if;
    exception when others then fel[6] := sqlerrm;
    end;

    -- 7: grindarna går före 356 (läget är nu: omförsök tillåtet).
    begin
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      if zeus_nasta_plan_hinder(pid) is distinct from 'vantar: nödstoppet är på' or zeus_byggplan_planera() is not null then
        fel[7] := 'nödstoppet: ' || coalesce(zeus_nasta_plan_hinder(pid), 'inget');
      end if;
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = 'false' where nyckel = 'bygge.planera_auto';
      if fel[7] is null and (zeus_nasta_plan_hinder(pid) is distinct from 'vantar: Zeus planerar inte själv (bygge.planera_auto är av)'
                             or zeus_nasta_plan_lagg(pid, 'planera') is not null) then
        fel[7] := 'bygge.planera_auto: ' || coalesce(zeus_nasta_plan_hinder(pid), 'inget');
      end if;
      update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
      -- Mandatet och budgeten: två projekt vars senaste planförslag nekades, ett utan byggbudget och ett med 1 kr
      -- (252:s provflagga slår på småtaken). Hindret är budgetens, inte 356:s.
      for j in 0 .. 1 loop
        perform set_config('request.jwt.claims', agare, true);
        insert into board_projects (name, thesis, status, phase, next_action)
        values ('Självtest 356 g' || j, 'Fixtur för självtest 356. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 356.')
        returning id into pid2;
        perform set_config('zeus.ide_fn', '1', true);
        insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
        values (wsz, 'Självtest 356 g' || j, '{"problem": "Prov för 356."}'::jsonb, 'import', 'godkand', pid2)
        returning id into ide;
        insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                        budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
        values (pid2, ide, null, null, j, 0, 0, 0, '{}'::text[], 'Prov för 356.', 'import');
        perform set_config('zeus.ide_fn', '', true);
        perform set_config('request.jwt.claims', '', true);
        insert into agent_tasks (goal, workspace_id, status, completed_at, result)
        values ('[TEXTLÄGE] [BYGGPLAN ' || pid2 || '] Självtest 356: nekat.', wsz, 'completed', now(), 'Ingen plan.')
        returning id into t3;
        insert into agent_events (task_id, event_type, data)
        values (t3, 'byggplan_forslag_nekat', '{"orsak": "zeus_spärr: svaret saknar ett JSON-block med planen"}'::jsonb);
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, t3, 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.01, 'selftest');
        update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.01, tokens_in = 10, tokens_out = 10 where task_id = t3;
        perform set_config('zeus.smatak_prov', '1', true);
        h := zeus_nasta_plan_hinder(pid2);
        perform set_config('zeus.smatak_prov', '', true);
        if fel[7] is null and j = 0 and h is distinct from 'budget: projektet har inget mandat med byggbudget' then
          fel[7] := 'mandatet: ' || coalesce(h, 'inget');
        elsif fel[7] is null and j = 1 and coalesce(h, '') not like 'budget: mindre än 5 kr återstår av byggbudgeten%' then
          fel[7] := 'budgeten: ' || coalesce(h, 'inget');
        end if;
      end loop;
      perform set_config('zeus.forstaelse_fn', '1', true);
      insert into zeus_projekt_forstaelse (project_id, kalla) values (pid, 'svep') on conflict (project_id) do nothing;
      perform set_config('zeus.forstaelse_fn', '', true);
      if fel[7] is null and coalesce(zeus_nasta_plan_hinder(pid), '') not like 'vantar: projektets baslinje%' then
        fel[7] := 'Proceed: ' || coalesce(zeus_nasta_plan_hinder(pid), 'inget');
      end if;
      raise exception 'zeus_selftest_356_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_356_inre' then fel[7] := coalesce(fel[7], sqlerrm); end if;
    end;

    -- 8: ett annat projekt där molnet inte läste repot: inget modellsvar, alltså inget formatfel.
    begin
      perform set_config('request.jwt.claims', agare, true);
      insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 356 b', 'Fixtur för självtest 356. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 356.')
      returning id into pid2;
      perform set_config('zeus.ide_fn', '1', true);
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values (wsz, 'Självtest 356 b', '{"problem": "Prov för 356."}'::jsonb, 'import', 'godkand', pid2)
      returning id into ide;
      insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                      budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
      values (pid2, ide, null, null, 1000, 0, 0, 0, '{}'::text[], 'Prov för 356.', 'import');
      perform set_config('zeus.ide_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      t3 := zeus_nasta_plan_lagg(pid2, 'planera');
      update agent_tasks set status = 'running', started_at = now() where id = t3;
      insert into agent_events (task_id, event_type, data) values (t3, 'repo_lasning_vantar', '{}'::jsonb);
      update agent_tasks set status = 'completed', completed_at = now(),
             result = 'Repot gick inte att läsa; åtkomsten lagas i ett eget uppdrag och delarna väntar. Inget modellanrop gjordes.'
       where id = t3;
      if coalesce((select status from agent_tasks where id = t3), '') <> 'completed' then
        fel[8] := 'uppdraget står som ' || (select status from agent_tasks where id = t3);
      elsif zeus_nasta_plan_hinder(pid2) is distinct from 'vantar: högst ett planeringsuppdrag per projekt och dygn' then
        fel[8] := 'hindret: ' || coalesce(zeus_nasta_plan_hinder(pid2), 'inget');
      elsif exists (select 1 from zeus_arende where signatur = 'byggplan356:' || pid2) then
        fel[8] := 'ett ärende öppnades';
      end if;
      -- Var och en av de två delarna räcker: ett anrop utan modellsvar (repo_lasning_vantar) eller inget klart anrop.
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, t3, 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.01, 'selftest');
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.01, tokens_in = 10, tokens_out = 10 where task_id = t3;
      insert into agent_events (task_id, event_type, data)
      values (tb, 'byggplan_forslag_nekat', '{"orsak": "självtest 356"}'::jsonb);
      if fel[8] is null and zeus_plan_formatfel_356(t3) then
        fel[8] := 'ett uppdrag där molnet inte läste repot räknades som nekat format';
      elsif fel[8] is null and not zeus_plan_formatfel_356(tb) then
        fel[8] := 'fixturen: belägget med ett nekande räknades inte';
      end if;
      delete from agent_events where task_id = tb and event_type = 'byggplan_forslag_nekat';
      insert into agent_tasks (goal, workspace_id) values ('Självtest 356: nekat utan anrop', wsz) returning id into t2;
      insert into agent_events (task_id, event_type, data) values (t2, 'byggplan_forslag_nekat', '{"orsak": "självtest 356"}'::jsonb);
      if fel[8] is null and zeus_plan_formatfel_356(t2) then
        fel[8] := 'ett nekande utan klart anrop räknades som nekat format';
      end if;
    exception when others then fel[8] := sqlerrm;
    end;

    -- 9: ett nekande från före 356 (uppdraget står som completed, inget ärende) får ärendet av timplaneringen, en gång.
    begin
      perform set_config('request.jwt.claims', agare, true);
      insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 356 c', 'Fixtur för självtest 356. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 356.')
      returning id into pid2;
      perform set_config('zeus.ide_fn', '1', true);
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values (wsz, 'Självtest 356 c', '{"problem": "Prov för 356."}'::jsonb, 'import', 'godkand', pid2)
      returning id into ide;
      insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                      budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
      values (pid2, ide, null, null, 1000, 0, 0, 0, '{}'::text[], 'Prov för 356.', 'import');
      perform set_config('zeus.ide_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      -- Som e7e3c5c3 och f131ba8f i drift (där mistral svarade): completed, nekat, ett klart anrop, skrivet före triggern
      -- (inget statusbyte).
      insert into agent_tasks (goal, workspace_id, status, completed_at, result)
      values ('[TEXTLÄGE] [BYGGPLAN ' || pid2 || '] Självtest 356: nekat före 356.', wsz, 'completed', now(), 'Ingen plan.')
      returning id into t3;
      insert into agent_events (task_id, event_type, data)
      values (t3, 'byggplan_forslag_nekat', '{"orsak": "zeus_spärr: svaret saknar ett JSON-block med planen"}'::jsonb);
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, t3, 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.01, 'selftest');
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.01, tokens_in = 10, tokens_out = 10 where task_id = t3;
      delete from agent_events where event_type = 'modellval';
      perform zeus_byggplan_planera();
      perform zeus_byggplan_planera();
      select count(*) into n from zeus_arende where kalla = 'byggplan_omforsok' and signatur = 'byggplan356:' || pid2 and status = 'oppen';
      select * into a from zeus_arende where kalla = 'byggplan_omforsok' and signatur = 'byggplan356:' || pid2 and status = 'oppen';
      if n <> 1 then
        fel[9] := 'öppna ärenden efter två körningar: ' || n;
      elsif a.antal is distinct from 1 or a.ansvarig is distinct from 'claude' or a.task_id is distinct from t3
            or coalesce(a.beskrivning, '') not like '%svaret saknar ett JSON-block%' then
        fel[9] := 'ärendet räknades upp eller pekar fel: ' || a.antal || ' ' || a.ansvarig;
      elsif exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid2 || ']%' and t.id <> t3) then
        fel[9] := 'timplaneringen lade ett blint omförsök';
      elsif coalesce((select status from agent_tasks where id = t3), '') <> 'completed' then
        fel[9] := 'ett uppdrag från före 356 skrevs om';
      elsif (select count(*) from zeus_agarbeslut where project_id in
             (select id from board_projects where name like 'Självtest 356%')) <> fragor0 then
        fel[9] := 'en fråga till ägaren skapades';
      end if;
      pid9 := pid2;
    exception when others then fel[9] := sqlerrm;
    end;

    -- 10: ett eget projekt vars förslag (deepseek) nekas när Växelns val är anthropic/claude-sonnet-5-5, 5 timmar
    -- gammalt, olåst, i klassen skriva och arbetsytan zeus, belagt med ett godtaget planförslag. Omförsöket tillåts och
    -- inget ärende öppnas. Sedan ändras ett villkor i taget (i en undertransaktion som rullas tillbaka).
    begin
      perform set_config('request.jwt.claims', agare, true);
      insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 356 d', 'Fixtur för självtest 356. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 356.')
      returning id into pid3;
      perform set_config('zeus.ide_fn', '1', true);
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values (wsz, 'Självtest 356 d', '{"problem": "Prov för 356."}'::jsonb, 'import', 'godkand', pid3)
      returning id into ide;
      insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                      budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
      values (pid3, ide, null, null, 1000, 0, 0, 0, '{}'::text[], 'Prov för 356.', 'import');
      perform set_config('zeus.ide_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      insert into zeus_installningar (nyckel, varde, standard, typ, min, max, beskrivning)
      values ('bygge.plan_omforsok_max', '3', '3', 'heltal', 0, 5, 'Självtest 356.')
      on conflict (nyckel) do update set varde = '3';
      delete from agent_events where event_type in ('modellval', 'byggplan_foreslagen');
      insert into agent_tasks (goal, workspace_id, created_at)
      values ('Självtest 356: belägg d', wsz, now() - interval '3 days') returning id into tb3;
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, tb3, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.5, 'selftest');
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = tb3;
      insert into agent_events (task_id, event_type, data) values (tb3, 'byggplan_foreslagen', '{}'::jsonb);
      insert into agent_events (event_type, data, created_at)
      values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', wsz, 'locked', false,
                                              'selected', jsonb_build_object('provider', 'anthropic', 'model', 'claude-sonnet-5-5')),
              now() - interval '5 hours');
      t5 := zeus_nasta_plan_lagg(pid3, 'planera');
      if t5 is null then
        raise exception 'fixturen d: inget planeringsuppdrag lades (%)', coalesce(zeus_nasta_plan_hinder(pid3), 'inget hinder');
      end if;
      update agent_tasks set status = 'running', started_at = now() where id = t5;
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, t5, 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.01, 'selftest');
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.01, tokens_in = 10, tokens_out = 10 where task_id = t5;
      update agent_tasks set status = 'completed', completed_at = now(), result = 'Ingen plan.' where id = t5;
      v := zeus_plan_omforsok_356(pid3);
      if coalesce((select status from agent_tasks where id = t5), '') <> 'failed' then
        fel[10] := 'fixturen d: uppdraget står som ' || (select status from agent_tasks where id = t5);
      elsif not coalesce((v ->> 'tillats')::boolean, false) or (v ->> 'max')::int is distinct from 3
            or v ->> 'vaxelns_val' is distinct from 'anthropic/claude-sonnet-5-5' then
        fel[10] := 'ett färskt, olåst och belagt val av en annan familj tillåts inte: ' || v::text;
      elsif exists (select 1 from zeus_arende x where x.kalla = 'byggplan_omforsok' and x.signatur = 'byggplan356:' || pid3) then
        fel[10] := 'ett ärende öppnades fast ett omförsök tillåts';
      elsif zeus_nasta_plan_hinder(pid3) is not null then
        fel[10] := 'hindret när ett omförsök tillåts: ' || zeus_nasta_plan_hinder(pid3);
      end if;
      -- Växelns val: k 1 äldre än 6 timmar, 2 låst, 3 en annan arbetsyta, 4 en annan klass. Belägget: k 5 i en annan
      -- klass, 6 inte klart, 7 en annan modell hos samma leverantör.
      for k in 1 .. 7 loop
        exit when fel[10] is not null;
        v2 := null;
        begin
          if k <= 4 then
            delete from agent_events where event_type = 'modellval';
            insert into agent_events (event_type, data, created_at)
            values ('modellval', jsonb_build_object('phase', 'ranking',
                                                    'klass', case when k = 4 then 'koda-liten' else 'skriva' end,
                                                    'workspace_id', case when k = 3 then wsp else wsz end,
                                                    'locked', k = 2,
                                                    'selected', jsonb_build_object('provider', 'anthropic', 'model', 'claude-sonnet-5-5')),
                    now() - case when k = 1 then interval '7 hours' else interval '5 hours' end);
          else
            delete from agent_events where task_id = tb3 and event_type = 'byggplan_foreslagen';
            insert into agent_tasks (goal, workspace_id, created_at)
            values ('Självtest 356: belägg ' || k, wsz, now() - interval '3 days') returning id into tb4;
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
            values (wsz, tb4, case when k = 5 then 'granska' else 'skriva' end, 'anthropic',
                    case when k = 7 then 'claude-sonnet-5' else 'claude-sonnet-5-5' end, 'reserverad', 0.5, 'selftest');
            if k <> 6 then
              update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = tb4;
            end if;
            insert into agent_events (task_id, event_type, data) values (tb4, 'byggplan_foreslagen', '{}'::jsonb);
          end if;
          v2 := zeus_plan_omforsok_356(pid3);
          raise exception 'zeus_selftest_356_v';
        exception when others then
          if sqlerrm <> 'zeus_selftest_356_v' then fel[10] := coalesce(fel[10], 'villkor ' || k || ': ' || sqlerrm); end if;
        end;
        if fel[10] is null and (coalesce((v2 ->> 'tillats')::boolean, true)
                                or coalesce(v2 ->> 'orsak', '') not like case when k <= 4 then 'Växeln har inget färskt fritt modellval%'
                                                                              else '%och den modellen har inget godtaget planförslag' end) then
          fel[10] := case k when 1 then 'ett val äldre än 6 timmar räknades'
                            when 2 then 'ett låst val räknades'
                            when 3 then 'ett val i en annan arbetsyta räknades'
                            when 4 then 'ett val i en annan klass än skriva räknades'
                            when 5 then 'ett belägg i en annan klass än skriva räknades'
                            when 6 then 'ett belägg utan klart anrop räknades'
                            else 'ett belägg med en annan modell hos samma leverantör räknades' end
                     || ': ' || coalesce(v2::text, 'inget läge');
        end if;
      end loop;
      -- Taket kläms till 0-5.
      for k in 1 .. 2 loop
        exit when fel[10] is not null;
        v2 := null;
        begin
          insert into zeus_installningar (nyckel, varde, standard, typ, min, max, beskrivning)
          values ('bygge.plan_omforsok_max', (case when k = 1 then '99' else '-3' end)::jsonb, '3', 'heltal', -10, 100, 'Självtest 356.')
          on conflict (nyckel) do update set min = -10, max = 100, varde = excluded.varde;
          v2 := zeus_plan_omforsok_356(pid3);
          raise exception 'zeus_selftest_356_v';
        exception when others then
          if sqlerrm <> 'zeus_selftest_356_v' then fel[10] := coalesce(fel[10], 'taket ' || k || ': ' || sqlerrm); end if;
        end;
        if fel[10] is null and k = 1 and (v2 ->> 'max')::int is distinct from 5 then
          fel[10] := 'taket 99 kläms inte till 5: ' || coalesce(v2::text, 'inget läge');
        elsif fel[10] is null and k = 2 and ((v2 ->> 'max')::int is distinct from 0 or coalesce((v2 ->> 'tillats')::boolean, true)
                                             or coalesce(v2 ->> 'orsak', '') not like '0 av högst 0 omförsök%') then
          fel[10] := 'taket -3 kläms inte till 0: ' || coalesce(v2::text, 'inget läge');
        end if;
      end loop;
    exception when others then fel[10] := coalesce(fel[10], sqlerrm);
    end;

    -- 11: stoppvakten (med gränsen 0 timmar) frågar om ett projekt utan nästa steg, men inte om projekten som står på
    -- 356 (del 3-5, 9 och 10). Sedan: ärendet från del 3 stängs när ett nytt planeringsuppdrag gav ett förslag, ett
    -- stängt ärende från del 9 öppnas inte igen för samma nekande, och felvägen ger ett ärende hos claude.
    begin
      delete from agent_events where event_type = 'modellval';
      perform set_config('request.jwt.claims', agare, true);
      insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 356 k', 'Fixtur för självtest 356. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 356.')
      returning id into pidk;
      perform set_config('zeus.ide_fn', '1', true);
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values (wsz, 'Självtest 356 k', '{"problem": "Prov för 356."}'::jsonb, 'import', 'godkand', pidk)
      returning id into ide;
      insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                      budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
      values (pidk, ide, null, null, 1000, 0, 0, 0, '{}'::text[], 'Prov för 356.', 'import');
      perform set_config('zeus.ide_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      if pid9 is null or pid3 is null then
        raise exception 'del 9 eller 10 gav inget projekt';
      end if;
      n := null; nk := null;
      begin
        insert into zeus_installningar (nyckel, varde, standard, typ, min, max, beskrivning)
        values ('zeus.stoppvakt_timmar', '0', '2', 'heltal', 0, 48, 'Självtest 356.')
        on conflict (nyckel) do update set min = 0, varde = '0';
        perform zeus_stoppvakt();
        select count(*) filter (where b.project_id in (pid, pid3, pid9)), count(*) filter (where b.project_id = pidk)
          into n, nk
          from zeus_agarbeslut b where b.rubrik like 'Projektet har inget nästa steg:%';
        raise exception 'zeus_selftest_356_s';
      exception when others then
        if sqlerrm <> 'zeus_selftest_356_s' then fel[11] := 'stoppvakten: ' || sqlerrm; end if;
      end;
      if fel[11] is null and n is distinct from 0 then
        fel[11] := 'stoppvakten frågade ägaren om nästa steg för ' || coalesce(n::text, '?') || ' projekt som står på 356';
      elsif fel[11] is null and nk is distinct from 1 then
        fel[11] := 'kontrollen: stoppvakten frågade inte om ett projekt utan nästa steg (' || coalesce(nk::text, '?') || ')';
      end if;
      select * into a from zeus_arende where kalla = 'byggplan_omforsok' and signatur = 'byggplan356:' || pid and status = 'oppen';
      if fel[11] is null and a.id is null then
        fel[11] := 'ärendet från del 3 saknas';
      end if;
      insert into agent_tasks (goal, workspace_id, status, completed_at, result, created_at)
      values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Självtest 356: lyckat försök.', wsz, 'completed', now(), 'Plan.',
              now() + interval '1 minute')
      returning id into t6;
      insert into agent_events (task_id, event_type, data) values (t6, 'byggplan_foreslagen', '{}'::jsonb);
      perform zeus_byggplan_planera();
      if fel[11] is null and (select status from zeus_arende where id = a.id) is distinct from 'lost' then
        fel[11] := 'ärendet stängdes inte när planeringen fungerade igen: ' || coalesce((select status from zeus_arende where id = a.id), 'saknas');
      elsif fel[11] is null and (select count(*) from zeus_arende x where x.kalla = 'byggplan_omforsok'
                                    and x.signatur = 'byggplan356:' || pid9 and x.status = 'oppen') <> 1 then
        fel[11] := 'ärendet för ett projekt som står kvar på hindret stängdes';
      end if;
      update zeus_arende set status = 'lost', stangd_at = now(), uppdaterad_at = now(), utfall = 'Självtest 356: stängt av claude.'
       where kalla = 'byggplan_omforsok' and signatur = 'byggplan356:' || pid9 and status = 'oppen';
      if fel[11] is null and coalesce(zeus_nasta_plan_hinder(pid9), '') not like '%(356, ärende hos claude)' then
        fel[11] := 'fixturen: projektet från del 9 står inte på 356:s hinder: ' || coalesce(zeus_nasta_plan_hinder(pid9), 'inget');
      end if;
      perform zeus_byggplan_planera();
      perform zeus_byggplan_planera();
      if fel[11] is null and exists (select 1 from zeus_arende x where x.kalla = 'byggplan_omforsok'
                                       and x.signatur = 'byggplan356:' || pid9 and x.status in ('oppen', 'pagar')) then
        fel[11] := 'timplaneringen öppnade ärendet igen för samma nekade uppdrag';
      end if;
      perform zeus_plan_fel_356(null, 'prov', 'XX000', 'självtest 356');
      if fel[11] is null and not exists (select 1 from zeus_arende x where x.kalla = 'byggplan_omforsok' and x.signatur = 'plan356fel:prov'
                                           and x.status = 'oppen' and x.ansvarig = 'claude' and x.klass = 'arbete') then
        fel[11] := 'felvägen gav inget ärende hos claude';
      elsif fel[11] is null and not exists (select 1 from agent_events e where e.event_type = 'plan356_fel' and e.data ->> 'del' = 'prov') then
        fel[11] := 'felvägen loggade inget';
      elsif fel[11] is null and (select count(*) from zeus_utredning u join zeus_arende x on x.id = u.arende_id
                                  where x.kalla = 'byggplan_omforsok') > 0 then
        fel[11] := 'ett ärende fick en utredning';
      end if;
    exception when others then fel[11] := coalesce(fel[11], sqlerrm);
    end;
    raise exception 'zeus_selftest_356';
  exception when others then
    if sqlerrm <> 'zeus_selftest_356' then
      for j in 2 .. 11 loop fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end loop;
    end if;
  end;
  for j in 1 .. 11 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end
$function$
$kalla506$),
      ('zeus_selftest_incidenter_261()', '95b21cfe5dfc4dd69a6dee7223b0f047', '5012f9b18f189d5f5232cb76feb36a45', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_incidenter_261()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; pl uuid; wsz uuid; wsp uuid;
  a uuid; a2 uuid; a3 uuid; a4 uuid; x1 uuid; x2 uuid; o2 uuid; tk2 uuid; t1 uuid; t2 uuid;
  u zeus_utredning; u2 zeus_utredning;
  n0 int; n int; v_nya int := 0; ma text; sj bigint; msg text; v_andel numeric; v_sig text;
  v_fore325 uuid[]; v_riktiga325 uuid[];
  -- 333: test 13 undantar frågor om riktiga projekt bara när de är svepets baslinjehinder (baslinjehinder270:).
  ci text := 'CI är röd: test: failure; lint: success; forhandsvisning (inte obligatorisk, avgör inte): failure';
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 1, 'tokens_in', 20000, 'tokens_out', 2000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 261: en del som har misslyckats.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Stil', 'mal', 'En stilmall för sidan.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('stil.css'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Skript', 'mal', 'Ett skript för sidan.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('app.js'), 'uppskattad_sek', 5));
begin
  begin
    -- Samma lås före både projekt och ärenden, även när svepet tar raderna i omvänd ordning.
    perform set_config('lock_timeout', '30s', true);
    perform pg_advisory_xact_lock(hashtextextended('zeus_stoppvakt', 0));
    perform set_config('lock_timeout', '5s', true);
    -- 325: test 13 räknar bara provets egna frågor, inte frågor som väntade före provet och inte frågor om projekt som
    -- fanns före provet (svepet i zeus_stoppvakt lägger och stänger riktiga baslinjefrågor).
    v_fore325 := array(select b.id from zeus_agarbeslut b where b.status = 'vantar');
    v_riktiga325 := array(select bp.id from board_projects bp);
    perform set_config('zeus.incident_261_prov', '', true);
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 261 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = standard
     where nyckel in ('utredning.tak_sek', 'utredning.max_forsok', 'utredning.system_ci_antal', 'utredning.system_ci_timmar',
                      'utredning.sammanfattning_timmar', 'utredning.tillfalligt_max');
    wsz := (select id from zeus_workspaces where slug = 'zeus');
    wsp := (select id from zeus_workspaces where slug = 'projekt');
    update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
           tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer || array['anthropic', 'openai', 'moonshot']) x)
     where id = wsz;
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    select gen_random_uuid(), wsz, k, 'selftest 261', gen_random_uuid(), 'xxxx', 'fungerar'
      from unnest(array['anthropic', 'openai']) k
     where not exists (select 1 from zeus_secrets s where s.workspace_id = wsz and s.kind = k and s.aktiv and s.status not in ('fel_nyckel', 'saldo_slut'));
    perform set_config('zeus.secret_fn', '', true);
    if to_regprocedure('public.zeus_testhjalp_modellbevis_279(text)') is not null then
      perform zeus_testhjalp_modellbevis_279('zeus');
    end if;
    -- Den inblandade modellen ur routningen (inga modellnamn i koden).
    ma := (select q.model from zeus_routing q where q.klass = 'skriva' and q.provider = 'anthropic' order by q.ordning limit 1);
    if ma is null or not zeus_utredning_anropbar('anthropic', ma)
       or not exists (select 1 from zeus_routing q where q.klass in ('skriva', 'granska', 'sammanfatta', 'klassa') and q.provider <> 'anthropic' and zeus_utredning_anropbar(q.provider, q.model)) then
      raise exception 'selftest 261: saknar två anropbara leverantörer i arbetsytan zeus';
    end if;
    -- Projektet med en godkänd plan i tre delar (som 251:s prov).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Incidenter självtest 261', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/261')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 261: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    pl := (select plan_id from zeus_byggorder where id = o);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', wsp, 'projekt', 30, p, 'bygg', 'pending') returning id into tk;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Selftest 261: andra uppdraget', wsp, 'projekt', 30, p, 'bygg', 'pending') returning id into tk2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Ärenden som redan står öppna (i drift, eller från uppställningen) prövas inte här; de stängs i den återrullade transaktionen.
    update zeus_arende set status = 'stangd', stangd_at = now() where status in ('oppen', 'pagar');
    n0 := (select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false)));

    -- 1. Ett ärende ger exakt ett utredningsuppdrag, en annan leverantör och taket. Ett andra svep lägger inget nytt.
    msg := null;
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:a',
           'rubrik', 'Självtest 261: en incident', 'beskrivning', 'Självtest 261: anthropic var inblandad.',
           'underlag', jsonb_build_object('leverantorer', jsonb_build_array('anthropic'))));
    r := zeus_utredning_svep();
    perform zeus_utredning_svep();
    select * into u from zeus_utredning where arende_id = a;
    if (select count(*) from zeus_utredning where arende_id = a) <> 1 then
      msg := 'ärendet fick ' || (select count(*) from zeus_utredning where arende_id = a) || ' utredningar';
    elsif u.leverantor = 'anthropic' or u.avslappad or not ('anthropic' = any (u.uteslutna)) then
      msg := 'utredningen valde den inblandade leverantören: ' || u.leverantor;
    elsif u.tak_sek <> 20 or u.status <> 'pagar' then
      msg := 'taket eller statusen är fel: ' || u.tak_sek || ', ' || u.status;
    elsif not exists (select 1 from agent_tasks t where t.id = u.task_id and t.workspace_id = wsz and t.status = 'pending'
                        and t.goal like '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a || ']%') then
      msg := 'uppdraget går inte den befintliga vägen (textläge i arbetsytan zeus)';
    elsif (select count(*) from agent_tasks t where t.goal like '%[UTREDNING ' || a || ']%') <> 1 then
      msg := 'mer än ett uppdrag för ärendet';
    elsif (select status from zeus_arende where id = a) <> 'pagar' or (select forsok from zeus_arende where id = a) <> 1 then
      msg := 'ärendet står inte som pågående med ett försök';
    end if;
    test := '1. regel 1: ett ärende ger exakt ett utredningsuppdrag, en annan leverantör, taket 20 kr; inget nytt i nästa svep';
    ok := msg is null; detalj := coalesce(msg, u.leverantor || '/' || u.modell); return next;

    -- 2. Växeln: en annan modell nekas, en reservation över taket nekas, en inom taket går igenom.
    msg := null;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', 'anthropic', ma, 'reserverad', 0.5, 'selftest');
      msg := 'en annan modell än utredningens reserverades';
    exception when others then
      if sqlerrm not like '%utredningen (261) är låst%' then msg := 'fel nej för en annan modell: ' || sqlerrm; end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 25, 'selftest');
      msg := coalesce(msg, 'en reservation över utredningens tak gick igenom');
    exception when others then
      if sqlerrm not like 'budget_spärr: utredningens tak (261)%' then msg := coalesce(msg, 'fel nej över taket: ' || sqlerrm); end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, 'en reservation inom taket nekades: ' || sqlerrm); end if;
    end;
    -- Arbetsytans lås till en annan modell: utredningens egen modell går igenom, låsets modell nekas för utredningen,
    -- och låset gäller som förut för ett annat uppdrag.
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
      values (wsz, 'skriva', 'anthropic', ma, 'selftest 261', now() + interval '1 hour');
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
      exception when others then
        msg := coalesce(msg, 'arbetsytans lås nekade utredningens modell: ' || sqlerrm);
      end;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, u.task_id, 'skriva', 'anthropic', ma, 'reserverad', 1, 'selftest');
        msg := coalesce(msg, 'låsets modell reserverades för utredningen');
      exception when others then
        if sqlerrm not like '%utredningen (261) är låst%' then msg := coalesce(msg, 'fel nej för låsets modell: ' || sqlerrm); end if;
      end;
      insert into agent_tasks (goal, workspace_id) values ('Självtest 261: ett vanligt uppdrag', wsz) returning id into t1;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, t1, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
        msg := coalesce(msg, 'arbetsytans lås gällde inte för ett vanligt uppdrag');
      exception when others then
        if sqlerrm not like '%är låst till%' then msg := coalesce(msg, 'fel nej för ett vanligt uppdrag: ' || sqlerrm); end if;
      end;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '2. regel 1: växeln nekar en annan modell och en reservation över taket, men inte en inom taket; arbetsytans lås nekar inte utredningens modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ett misslyckat försök körs en gång till; efter två försök inget tredje, och ärendet står kvar loggat.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'failed', error = 'Självtest 261: modellen svarade inte', i_felko = true, felko_at = now() where id = u.task_id;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_utredning_svep();
      select * into u2 from zeus_utredning where arende_id = a and forsok = 2;
      if (select status from zeus_utredning where id = u.id) <> 'misslyckad' or u2.id is null or u2.status <> 'pagar' then
        msg := 'inget andra försök efter ett misslyckat';
      else
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks set status = 'failed', error = 'Självtest 261: igen', i_felko = true, felko_at = now() where id = u2.task_id;
        perform set_config('zeus.uppdrag_fn', '', true);
        perform zeus_utredning_svep();
        perform zeus_utredning_svep();
        if (select count(*) from zeus_utredning where arende_id = a) <> 2 then
          msg := 'ett tredje försök lades';
        elsif (select status from zeus_arende where id = a) <> 'oppen' or (select ansvarig from zeus_arende where id = a) = 'agaren'
              or (select ansvarig from zeus_arende where id = a) = 'zeus' or exists(select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a) then
          msg := 'ärendet står inte kvar som loggat: ' || (select status || ', ' || ansvarig || ', ' || nasta_atgard from zeus_arende where id = a);
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '3. regel 1: högst två försök per ärende; därefter en teknisk mottagare utan ägarfråga och tredje försök (497)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Utfallen: nyckel ger "Behöver ägaren", ÄGAREN med en teknisk orsak gör det inte, KÖR_IGEN löser ärendet.
    msg := null;
    begin
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:nyckel',
              'rubrik', 'Självtest 261: nyckel', 'beskrivning', 'Självtest 261.'));
      a3 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:teknisk',
              'rubrik', 'Självtest 261: teknisk', 'beskrivning', 'Självtest 261.'));
      a4 := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest', 'signatur', 'selftest:261:kor',
              'rubrik', 'Självtest 261: kör igen', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      update agent_tasks set status = 'completed', result = E'Nyckeln saknas.\nÅTGÄRD: ÄGAREN\nORSAK: NYCKEL'
       where id = (select task_id from zeus_utredning where arende_id = a2);
      update agent_tasks set status = 'completed', result = E'Ett fel i Zeus.\nÅTGÄRD: ÄGAREN\nORSAK: TEKNISK'
       where id = (select task_id from zeus_utredning where arende_id = a3);
      update agent_tasks set status = 'completed', result = E'Tillfälligt.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
       where id = (select task_id from zeus_utredning where arende_id = a4);
      perform zeus_utredning_svep();
      if (select ansvarig from zeus_arende where id = a2) <> 'agaren'
         or (select nasta_atgard from zeus_arende where id = a2) not like 'Behöver ägaren (261, nyckel)%' then
        msg := 'nyckeln gav inte "Behöver ägaren"';
      elsif (select ansvarig from zeus_arende where id = a3) = 'agaren' or (select status from zeus_arende where id = a3) <> 'oppen' then
        msg := 'en teknisk orsak gick till ägaren';
      elsif (select status from zeus_arende where id = a4) <> 'lost' then
        msg := 'KÖR_IGEN löste inte ärendet';
      elsif exists (select 1 from zeus_utredning where arende_id = a3 and status = 'pagar') then
        msg := 'en klar utredning startades om';
      end if;
      perform zeus_utredning_svep();
      if msg is null and (select count(*) from zeus_utredning where arende_id in (a2, a3, a4)) <> 3 then
        msg := 'en klar utredning startades om';
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '4. regel 1: "Behöver ägaren" bara vid nyckel, budget eller riktning; KÖR_IGEN löser ärendet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Samma röda jobb två gånger i kedjan: ingen tredje rättning, en utredning; KÖR_IGEN ger rättningen.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = o;
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
      select plan_id, project_id, del_nr, forsok + 1, id, titel, mal, klart_nar, sokvagar, budget_sek from zeus_byggorder where id = o
      returning id into o2;
      perform set_config('zeus.byggorder_fn', '1', true);  -- triggrarna vid insert återställer flaggan
      update zeus_byggorder set status = 'granskas', task_id = tk2, bygg_leverantor = 'anthropic' where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o2, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      if v ->> 'status' is distinct from 'stoppad' or (select status from zeus_byggorder where id = o2) <> 'stoppad' then
        msg := 'ordern stoppades inte: ' || v::text;
      elsif exists (select 1 from zeus_byggorder b where b.foregaende = o2) then
        msg := 'en tredje rättning lades';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'samma_fel' and x.signatur like 'ci:%' and x.klass = 'incident')
            or not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar')
            or not exists (select 1 from zeus_utredning_hall h where h.order_id = o2 and h.typ = 'granskning' and h.slappt_at is null) then
        msg := 'ärende, utredning eller väntan saknas';
      elsif exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
        msg := 'två underkännanden hos en byggare gav system_ci';
      else
        update agent_tasks set status = 'completed', result = E'Rättat i kedjan.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform zeus_utredning_svep();
        if not exists (select 1 from zeus_byggorder b where b.foregaende = o2 and b.status = 'planerad' and b.mal like '%Utredning (261)%') then
          msg := 'KÖR_IGEN gav ingen rättning';
        elsif exists (select 1 from zeus_utredning_hall h where h.order_id = o2 and h.slappt_at is null) then
          msg := 'väntan släpptes inte';
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '5. regel 2: samma röda jobb två gånger ger en utredning, ingen tredje rättning; KÖR_IGEN ger rättningen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Samma fel två gånger i förbedömningen: en utredning, inte 251:s utredningsorder med en ny byggare.
    msg := null;
    begin
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, o, tk, 'bygg', 1, 'anthropic', ma, 4, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', 2, 'anthropic', ma, 6, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '9 minutes');
      n := (select count(*) from zeus_byggorder where plan_id = pl);
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      a := (v ->> 'utredning_arende')::uuid;
      if coalesce((v ->> 'bygg')::boolean, true) or v ? 'utredningsorder' or a is null then
        msg := 'ingen utredning: ' || v::text;
      elsif (select count(*) from zeus_byggorder where plan_id = pl) <> n then
        msg := 'en utredningsorder (ny byggare) lades';
      elsif not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar' and x.leverantor <> 'anthropic')
            or not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning') then
        msg := 'utredningen eller väntan saknas, eller samma leverantör';
      else
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if coalesce((v ->> 'bygg')::boolean, true) or v ->> 'orsak' not like '%väntar på utredningen%' then
          msg := 'en order som väntar på en utredning byggdes: ' || v::text;
        else
          -- STÄNG medan molnets körning fortfarande pågår (granskningen av #625): väntan står kvar och släpps av ett
          -- senare svep, när uppdraget hamnat i felkön (det körs igen) eller blivit klart (inget att starta om).
          for n in 1..2 loop
            begin
              update agent_tasks set status = 'completed', result = E'Inget att göra.\nÅTGÄRD: STÄNG\nORSAK: TEKNISK'
               where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
              perform zeus_utredning_svep();
              if (select status from zeus_arende where id = a) <> 'stangd'
                 or not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.slappt_at is null and h.slapp_begard_at is not null)
                 or (select status from agent_tasks where id = tk) <> 'running' then
                msg := coalesce(msg, 'STÄNG medan uppdraget körs: väntan släpptes för tidigt eller begärdes inte');
              else
                perform set_config('zeus.uppdrag_fn', '1', true);
                if n = 1 then
                  update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
                         error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på utredningen.' where id = tk;
                else
                  update agent_tasks set status = 'completed', completed_at = now(), result = 'Klart.' where id = tk;
                end if;
                perform set_config('zeus.uppdrag_fn', '', true);
                perform zeus_utredning_svep();
                if exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.slappt_at is null) then
                  msg := coalesce(msg, 'STÄNG: väntan släpptes inte efter att uppdraget ' || case when n = 1 then 'hamnat i felkön' else 'blivit klart' end);
                elsif (select h.slappt_hur from zeus_utredning_hall h where h.order_id = o order by h.id desc limit 1) is distinct from 'utredningen: stäng' then
                  msg := coalesce(msg, 'STÄNG: släppningen loggade fel orsak: '
                                  || coalesce((select h.slappt_hur from zeus_utredning_hall h where h.order_id = o order by h.id desc limit 1), '-'));
                elsif n = 1 and (select status from agent_tasks where id = tk) <> 'pending' then
                  msg := coalesce(msg, 'STÄNG: uppdraget i felkön startades inte om');
                end if;
              end if;
              raise exception 'zeus_selftest_261_inre6';
            exception when others then
              perform set_config('zeus.uppdrag_fn', '', true);
              if sqlerrm <> 'zeus_selftest_261_inre6' then msg := coalesce(msg, sqlerrm); end if;
            end;
          end loop;
          -- KÖR_IGEN medan molnets körning fortfarande pågår: väntan står kvar, och släpps när uppdraget hamnat i felkön.
          update agent_tasks set status = 'completed', result = E'Orsaken är rättad.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
           where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
          perform zeus_utredning_svep();
          if not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning' and h.slappt_at is null)
             or (select status from agent_tasks where id = tk) <> 'running' then
            msg := 'väntan släpptes medan uppdraget fortfarande kördes';
          else
            perform set_config('zeus.uppdrag_fn', '1', true);
            update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
                   error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på utredningen.' where id = tk;
            perform set_config('zeus.uppdrag_fn', '', true);
            perform zeus_utredning_svep();
            if exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning' and h.slappt_at is null)
               or (select status from agent_tasks where id = tk) <> 'pending' then
              msg := 'väntan släpptes inte och uppdraget startades inte om när det hamnat i felkön';
            end if;
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '6. regel 2: samma fel två gånger i förbedömningen ger en utredning, ingen ny byggare och ingen fråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Tre underkännanden med samma jobb hos två byggare: system_ci, väntan, betygen oförändrade; ångra återställer.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'moonshot' where id = x2;
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
      select p, 'bygg', 1, 'moonshot', 'selftest-261', 'godkand', null from generate_series(1, 3);
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
      values (p, x1, 'bygg', 1, 'anthropic', ma, 'underkand', 'ci_rod', ci),
             (p, x2, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci);
      v := zeus_byggorder_granskad(o, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      -- Molnet loggar försöket efter granskningen; det märks vid insert.
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
      values (p, o, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci),
             (p, o, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci);
      v_andel := zeus_modell_andel_godkanda('moonshot', 'selftest-261', 'bygg');
      v_sig := (select signatur from zeus_arende where id = a);
      if v ->> 'regel' is distinct from '261:system_ci'
         or not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'system_ci' and x.klass = 'incident' and x.signatur ~ '^system_ci:[0-9a-f]{12}$') then
        msg := 'ingen flagga system_ci: ' || v::text;
      elsif (select status from zeus_byggorder where id = o) <> 'stoppad' or exists (select 1 from zeus_byggorder b where b.foregaende = o) then
        msg := 'granskningen lade en rättning för ett systematiskt fel';
      elsif v_andel is distinct from 1 then
        msg := 'byggarens betyg ändrades: andel ' || coalesce(v_andel::text, 'null');
      elsif exists (select 1 from zeus_forsok f where f.order_id in (x1, x2, o) and f.felsignatur <> 'system_ci')
            or exists (select 1 from zeus_forsok f where f.order_id in (x1, x2) and f.felsignatur_fore is distinct from 'ci_rod') then
        msg := 'försöken fick inte signaturen system_ci';
      elsif not exists (select 1 from zeus_utredning x join agent_tasks t on t.id = x.task_id
                         where x.arende_id = a and x.status = 'pagar' and t.goal like '%byggkedja%') then
        msg := 'ingen utredning riktad mot byggkedjan';
      elsif zeus_forsok_underkant('underkand', 'system_ci') or not zeus_forsok_underkant('underkand', 'ci_rod') then
        msg := 'zeus_forsok_underkant räknar fel';
      elsif zeus_byggorder_trappsteg_aktuell(o, 1) <> 2 then
        msg := 'trappan räknar inte systemfelen (skyddet mot loopar): steg ' || zeus_byggorder_trappsteg_aktuell(o, 1);
      else
        sj := (select id from zeus_sjalvandring where vad = 'utredning' and nyckel = v_sig);
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if exists (select 1 from zeus_forsok f where f.order_id in (x1, x2, o) and f.felsignatur = 'system_ci')
           or (select status from zeus_arende where id = a) <> 'stangd'
           or not exists (select 1 from zeus_byggorder b where b.foregaende = o) then
          msg := 'ångra återställde inte försöken, ärendet eller rättningen';
        else
          -- Efter ångra får ett nytt rött försök sin egen signatur.
          insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
          values (p, o, 'bygg', 2, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci) returning id into sj;
          if (select felsignatur from zeus_forsok where id = sj) <> 'ci_rod' then
            msg := 'ett nytt försök märktes system_ci efter ångra';
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '7. regel 3: tre underkännanden med samma jobb hos två byggare ger system_ci och väntan; betygen oförändrade; ångra';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Två underkännanden ger ingen flagga, och inte heller tre hos en enda byggare (i två delar).
    msg := null;
    begin
      begin
        perform set_config('zeus.byggorder_fn', '1', true);
        insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
        values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
        update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot' where id = o;
        perform set_config('zeus.byggorder_fn', '', true);
        v := zeus_byggorder_granskad(o, false, ci);
        if exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
          msg := 'två underkännanden gav system_ci';
        elsif v ->> 'rattning' is null then
          msg := 'granskningen lade inte rättningen som förut: ' || v::text;
        end if;
        raise exception 'zeus_selftest_261_inre8';
      exception when others then
        perform set_config('zeus.byggorder_fn', '', true);
        if sqlerrm <> 'zeus_selftest_261_inre8' then msg := coalesce(msg, sqlerrm); end if;
      end;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id in (x1, x2);
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o, false, ci);
      if exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
        msg := coalesce(msg, 'tre underkännanden hos en enda byggare gav system_ci');
      elsif v ->> 'rattning' is null then
        msg := coalesce(msg, 'granskningen lade inte rättningen som förut: ' || v::text);
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '8. regel 3: två underkännanden ger ingen flagga, tre hos en enda byggare inte heller; granskningen lägger rättningen som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Stoppvakten: felköfrågan blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus, högst två gånger.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: ett uppdrag med fel i uppdraget', wsz, 'failed', 'Uppdraget saknar en fil som det behöver.', true, now())
      returning id into t1;
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: ett tillfälligt fel', wsz, 'failed', 'växeln HTTP 502 leverantor_fel: Kimi svarade inte', true, now())
      returning id into t2;
      perform set_config('zeus.uppdrag_fn', '', true);
      -- 348: de verkliga projekten pausas i provet (rullas tillbaka med delen), så att stoppvaktens del c) inte frågar om
      -- deras nästa steg här; provet gäller felkön.
      update board_projects set status = 'pausad' where id = any(v_riktiga325);
      perform zeus_stoppvakt();
      a := (select s.arende_id from zeus_stoppvakt s where s.task_id = t1);
      if a is null or exists (select 1 from zeus_agarbeslut b join zeus_stoppvakt s on s.agarbeslut_id = b.id where s.task_id = t1) then
        msg := 'felköfrågan blev en fråga, inte ett ärende';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.klass = 'incident' and x.kalla = 'stoppvakt')
            or not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar') then
        msg := 'ärendet eller utredningen saknas';
      elsif (select status from agent_tasks where id = t2) <> 'pending'
            or exists (select 1 from zeus_stoppvakt s where s.task_id = t2)
            or not exists (select 1 from zeus_sjalvandring s where s.vad = 'omforsok' and s.nyckel = 'uppdrag:' || t2) then
        msg := 'det tillfälliga felet kördes inte igen av Zeus, eller loggades inte';
      else
        update agent_tasks set status = 'completed', result = E'Filen finns nu.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        for n in 1..2 loop
          perform set_config('zeus.uppdrag_fn', '1', true);
          update agent_tasks set status = 'failed', i_felko = true, felko_at = now() + make_interval(secs => n) where id = t2;
          perform set_config('zeus.uppdrag_fn', '', true);
          perform zeus_stoppvakt();
        end loop;
        if (select status from agent_tasks where id = t1) <> 'pending' then
          msg := 'KÖR_IGEN körde inte uppdraget i felkön igen';
        elsif (select count(*) from agent_events e where e.task_id = t2 and e.event_type = 'tillfalligt_omforsok_261') <> 2
              or not exists (select 1 from zeus_stoppvakt s where s.task_id = t2 and s.arende_id is not null) then
          msg := 'det tillfälliga felet kördes igen mer än två gånger eller gick inte till ett ärende';
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '9. punkt 4: stoppvaktens felköfråga blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus högst två gånger';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 10. Billig stängning: grön CI, squash och tom C-lista stängs utan modellanrop; rött CI står kvar.
    msg := null;
    begin
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999261',
             'rubrik', 'Självtest 261: merge', 'beskrivning', 'Självtest 261.'));
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999262',
             'rubrik', 'Självtest 261: merge röd', 'beskrivning', 'Självtest 261.'));
      a3 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999263',
             'rubrik', 'Självtest 261: merge utan ACK', 'beskrivning', 'Självtest 261.'));
      insert into zeus_merge_rapport (sha, pr_nummer, merged_by, auto_godkand, auto_bevis, arende_id)
      values (repeat('a', 40), 999261, 'selftest', true, jsonb_build_object('sha', repeat('a', 40), 'ci', 'gron', 'squash', true, 'c_lista', '[]'::jsonb), a),
             (repeat('b', 40), 999262, 'selftest', true, jsonb_build_object('sha', repeat('b', 40), 'ci', 'rod', 'squash', true, 'c_lista', '[]'::jsonb), a2),
             -- 246:s bedömning underkände mergen (till exempel ingen ACK) fast CI, squash och C-listan ser rätt ut.
             (repeat('c', 40), 999263, 'selftest', false, jsonb_build_object('sha', repeat('c', 40), 'ci', 'gron', 'squash', true, 'c_lista', '[]'::jsonb), a3);
      perform zeus_utredning_svep();
      if (select status from zeus_arende where id = a) <> 'stangd' or (select utfall from zeus_arende where id = a) not like 'verifierad: grön CI, ej C-listad%'
         or exists (select 1 from zeus_utredning x where x.arende_id = a) then
        msg := 'mergeärendet stängdes inte utan modellanrop';
      elsif (select status from zeus_arende where id = a2) = 'stangd' then
        msg := 'ett mergeärende med rött CI stängdes';
      elsif (select status from zeus_arende where id = a3) = 'stangd' then
        msg := 'ett mergeärende som 246:s bedömning underkände stängdes som verifierat';
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '10. regel 1: ett godkänt mergeärende med grön CI, squash och tom C-lista stängs utan modellanrop; rött CI eller en underkänd bedömning står kvar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 11. En sammanfattning om dagen; gårdagens stängs också när inget står öppet.
    msg := null;
    begin
      -- 271: isolera dagens sammanfattning endast i detta återlämnande rollbackfall.
      -- En tidigare öppen/stängd dagsrad är bakgrund, inte fallets nyskapade sammanfattning.
      update zeus_arende set signatur = 'selftest:261:baslinje:' || id::text
       where kalla = 'arende_sammanfattning'
         and signatur = 'sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD');
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:2000-01-01',
              'rubrik', 'Självtest 261: gårdagens sammanfattning', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      if (select status from zeus_arende where id = a2) <> 'stangd' then
        msg := 'gårdagens sammanfattning stängdes inte när inget stod öppet';
      elsif exists (select 1 from zeus_arende x where x.kalla = 'arende_sammanfattning' and x.status in ('oppen', 'pagar')) then
        msg := 'en sammanfattning lades fast inget stod öppet';
      end if;
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:gammal',
             'rubrik', 'Självtest 261: gammalt ärende', 'beskrivning', 'Självtest 261.'));
      update zeus_arende set skapad_at = now() - interval '2 days' where id = a;
      perform zeus_utredning_svep();
      perform zeus_utredning_svep();
      if (select count(*) from zeus_arende x where x.kalla = 'arende_sammanfattning'
            and x.signatur = 'sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')) <> 1
         or not exists (select 1 from zeus_arende x where x.kalla = 'arende_sammanfattning' and x.klass = 'info' and x.status = 'oppen'
                          and x.beskrivning like '%gammalt ärende%') then
        msg := coalesce(msg, 'ingen eller mer än en sammanfattning');
      elsif exists (select 1 from zeus_utredning x join zeus_arende y on y.id = x.arende_id where y.kalla = 'arende_sammanfattning') then
        msg := coalesce(msg, 'sammanfattningen utreddes');
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '11. regel 1: öppna ärenden samlas i en sammanfattning om dagen, ett informationsärende';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 12. Loggning och ångra en utredning.
    msg := null;
    begin
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:angra',
             'rubrik', 'Självtest 261: ångra', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      select * into u from zeus_utredning where arende_id = a;
      sj := (select id from zeus_sjalvandring where vad = 'utredning' and nyckel = 'utredning:' || u.id);
      if sj is null or (select bevis ->> 'klass' from zeus_sjalvandring where id = sj) <> 'A' then
        msg := 'utredningen loggades inte i zeus_sjalvandring';
      else
        begin
          perform zeus_sjalvandring_angra(sj);
          msg := 'ångra gick utan ägaren';
        exception when others then null;
        end;
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if (select status from zeus_utredning where id = u.id) <> 'avbruten' or (select status from agent_tasks where id = u.task_id) <> 'cancelled'
           or (select angrad_at from zeus_sjalvandring where id = sj) is null then
          msg := coalesce(msg, 'ångra avbröt inte utredningen');
        else
          perform zeus_utredning_svep();
          if exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar') then
            msg := coalesce(msg, 'en ångrad utredning startades om');
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '12. punkt 5: besluten loggas i zeus_sjalvandring och ägaren kan ångra en utredning';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 13. Ingen teknisk fråga i beslutskön under provet.
    test := '13. ingen teknisk fråga i zeus_agarbeslut';
    n := (select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false)));
    ok := n = n0 and v_nya = 0;
    detalj := case when ok then 'ok' else (v_nya + n - n0) || ' nya frågor i proven' end;
    return next;

    -- 14. Gränserna: KÖR_IGEN lägger ingen rättning över bygge.max_rattningar (riktningsfrågan i stället), och samma
    --     systemfel igen inom fönstret efter ett löst ärende ger ingen ny utredning, bara en riktningsfråga.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'moonshot' where id = x2;
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic',
             forsok = coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2) where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      if v ->> 'regel' is distinct from '261:system_ci' then
        msg := 'ingen flagga system_ci: ' || v::text;
      else
        update agent_tasks set status = 'completed', result = E'Kedjan är rättad.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform zeus_utredning_svep();
        if exists (select 1 from zeus_byggorder b where b.foregaende = o) then
          msg := 'en rättning över bygge.max_rattningar lades';
        elsif (select status from zeus_byggorder where id = o) <> 'stoppad'
              or (select count(*) from zeus_arende b where b.kalla = 'stoppad_del' and b.status in ('oppen', 'pagar')
                    and b.ansvarig = 'claude' and b.beskrivning like '%' || a || '%') <> 1
              or exists (select 1 from zeus_agarbeslut b where b.status = 'vantar' and b.forklaring like '%' || a || '%') then
          msg := 'ordern stannade inte med ett tekniskt ärende';
        else
          perform set_config('zeus.byggorder_fn', '1', true);
          insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
          values (pl, p, 2, 1, x1, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into o2;
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot' where id = o2;
          perform set_config('zeus.byggorder_fn', '', true);
          v := zeus_byggorder_granskad(o2, false, ci);
          perform zeus_utredning_svep();
          if v ->> 'regel' is distinct from '261:riktning' or (select status from zeus_byggorder where id = o2) <> 'stoppad' then
            msg := 'samma systemfel efter det lösta ärendet stoppades inte: ' || v::text;
          elsif (select count(*) from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) <> 1
                or (select count(*) from zeus_utredning x where x.arende_id = a) <> 1
                or exists (select 1 from zeus_byggorder b where b.foregaende = o2) then
            msg := 'ett löst ärende inom fönstret gav en ny utredning, ett nytt ärende eller en rättning';
          elsif (select count(*) from zeus_arende b where b.kalla = 'stoppad_del' and b.beskrivning like '%' || a || '%') <> 1 then
            msg := 'mer än ett tekniskt ärende för den stoppade delen';
          end if;
        end if;
      end if;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '14. gränserna: ingen rättning över bygge.max_rattningar, och ett löst systemfel inom fönstret ger ingen ny utredning, bara ett tekniskt ärende';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 15. Ägarens frågor: ett stopp vid det gemensamma månadstaket går till ägaren, och en utredning som taket stoppar
    --     får "Behöver ägaren" direkt.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: totaltaket', wsz, 'failed',
              'växeln HTTP 409 budget_spärr: gemensamt månadstak 10000 kr: förbrukat och reserverat 10001 kr, ny kostnad upp till 1 kr',
              true, now())
      returning id into t1;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_stoppvakt();
      if not exists (select 1 from zeus_stoppvakt s join zeus_agarbeslut b on b.id = s.agarbeslut_id
                      where s.task_id = t1 and b.status = 'vantar' and b.beslutsklass = 'affar')
         or exists (select 1 from zeus_stoppvakt s where s.task_id = t1 and s.arende_id is not null)
         or (select status from agent_tasks where id = t1) <> 'failed' then
        msg := 'stoppet vid totaltaket gick inte till ägaren';
      else
        a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:tak',
               'rubrik', 'Självtest 261: taket', 'beskrivning', 'Självtest 261.'));
        perform zeus_utredning_svep();
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
               error = 'växeln HTTP 409 budget_spärr: gemensamt månadstak 10000 kr: förbrukat och reserverat 10001 kr'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform set_config('zeus.uppdrag_fn', '', true);
        perform zeus_utredning_svep();
        if (select ansvarig from zeus_arende where id = a) <> 'agaren'
           or (select nasta_atgard from zeus_arende where id = a) not like 'Behöver ägaren (261, budget)%'
           or (select count(*) from zeus_utredning where arende_id = a) <> 1 then
          msg := 'en utredning som totaltaket stoppade gick inte till ägaren direkt';
        end if;
      end if;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '15. ägarens frågor: totaltaket, en nyckel eller riktningen går till ägaren, och en utredning som taket stoppar får "Behöver ägaren"';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    raise exception 'zeus_selftest_261_rollback';
  exception when others then
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    if sqlerrm <> 'zeus_selftest_261_rollback' then
      test := 'uppställning'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
  test := '16. rättigheter: svepet, starten och avslutet bara för service_role, ångra bara för ägaren, tabellerna läses av ägaren';
  ok := has_function_privilege('service_role', 'zeus_utredning_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_svep()', 'execute')
    and not has_function_privilege('anon', 'zeus_utredning_svep()', 'execute')
    and has_function_privilege('service_role', 'zeus_utredning_starta(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_starta(uuid,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_utredning_klar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_klar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utredning_avsluta(uuid,text,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utredning_angra(zeus_sjalvandring)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_angra(zeus_sjalvandring)', 'execute')
    and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_zz_utredning_guard()', 'execute')
    and (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_utredning'::regclass, 'zeus_utredning_hall'::regclass))
    and has_table_privilege('authenticated', 'zeus_utredning', 'select')
    and not has_table_privilege('authenticated', 'zeus_utredning', 'insert')
    and not has_table_privilege('service_role', 'zeus_utredning', 'insert')
    and not has_table_privilege('anon', 'zeus_utredning_hall', 'select')
    and not exists (select 1 from pg_policies where tablename in ('zeus_utredning', 'zeus_utredning_hall') and cmd <> 'SELECT');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$
$kalla506$),
      ('zeus_selftest_projektbygge()', '0b82a46081f82b6f20485cd96b199317', '11f99eec8718288f4a1fac2475826d8d', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_projektbygge()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
  t2 uuid;
  ws_budget numeric;
  v_slug text;
  w uuid;
  g uuid;
  kb bigint;
  krit jsonb := '[{"kriterium": "Sidan laddar", "uppfyllt": true, "belagg": "röktest"}]';
begin
  msg := null;
  begin
    ws_budget := (select monthly_budget_sek from zeus_workspaces where slug = 'projekt');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokningsapp för frisörer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);
    perform set_config('request.jwt.claims', '', true);

    -- Mandatet gav mapp, adress, arbetsytans budget och ett första bygguppdrag.
    v_slug := (select slug from board_projects where id = pid);
    if v_slug is distinct from 'bokningsapp-for-frisorer' then
      msg := 'projektet fick inte väntad mapp: ' || coalesce(v_slug, 'null');
    elsif (select monthly_budget_sek from zeus_workspaces where slug = 'projekt') <> ws_budget + 60 then
      msg := 'arbetsytan projekt fick inte byggbudgeten';
    end if;
    select id into tid from agent_tasks where projekt_id = pid;
    if msg is null and (tid is null or (select projekt_typ || '/' || budget_sek::text || '/' || source from agent_tasks where id = tid) <> 'bygg/25.00/projekt'
                        or (select w.slug from agent_tasks t join zeus_workspaces w on w.id = t.workspace_id where t.id = tid) <> 'projekt') then
      msg := 'första bygguppdraget saknas eller har fel budget, typ eller arbetsyta';
    end if;

    -- Bara ett öppet uppdrag per projekt, och bara databasen skapar dem.
    if msg is null and zeus_projekt_uppdrag(pid, 'bygg') is not null then
      msg := 'ett andra uppdrag skapades medan det första var öppet';
    end if;
    if msg is null then
      begin
        insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ)
        values ('[TEXTLÄGE] [PROJEKT] x', (select id from zeus_workspaces where slug = 'projekt'), pid, 'bygg');
        msg := 'ett projektuppdrag kunde skapas utan databasens funktion';
      exception when others then null;
      end;
    end if;

    -- Workerns steg: läge, kvitto bara inom mappen, klar kräver levererad tupel (143).
    insert into agent_workers (name) values ('selftest-082-143') returning id into w;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_tasks set status = 'running', claimed_by = w where id = tid;
    if msg is null and (zeus_projekt_lage(tid) ->> 'slug') <> v_slug then
      msg := 'läget visar inte projektets mapp';
    end if;
    if msg is null then
      begin
        perform zeus_projekt_klar(tid, w, 'En färdig bokningssida med pris och kontakt.', null);
        msg := 'bygget kunde markeras klart utan commit';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      perform zeus_gr_test_anrop(tid, 'koda-liten', 1);
      perform zeus_gr_test_anrop(tid, 'granska', 2);
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      g := (zeus_granskning_spara(tid, repeat('abc1234', 5) || 'abcde', 'godkann', krit, '[]', '[]', 'Bra.',
                                  (select kravversion from agent_tasks where id = tid),
                                  (select kravhash from agent_tasks where id = tid), '{}') ->> 'granskning_id')::uuid;
      kb := (zeus_projekt_frys_kravbindning(tid, w, repeat('abc1234', 5) || 'abcde', g) ->> 'kravbindning_id')::bigint;
      begin
        perform zeus_projekt_kvitto(tid, 'abc1234', array['annat-projekt/index.html'], kb);
        msg := 'ett kvitto med filer utanför mappen godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_projekt_kvitto(tid, 'abc1234', array[v_slug || '/index.html'], kb);
      perform zeus_projekt_publicerad(pid, 'prj_1', 'https://' || v_slug || '.exempel.se');
      perform zeus_projekt_leverans_verifierad(tid, w, kb, 'abc1234', 'https://' || v_slug || '.exempel.se');
      perform zeus_projekt_klar(tid, w, 'En färdig bokningssida med pris och kontakt.', kb);
      if (select status || ' ' || url from zeus_projektbyggen where project_id = pid) <> 'klar https://' || v_slug || '.exempel.se' then
        msg := 'kvitto, publicering eller klar sparades inte';
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed' where id = tid;

    -- Efter klar: ett marknadsuppdrag (organiskt), inget nytt bygguppdrag.
    if msg is null then
      t2 := zeus_projekt_uppdrag(pid, 'marknad');
      if t2 is null or zeus_projekt_uppdrag(pid, 'bygg') is not null then
        msg := 'efter klar skapades inte ett marknadsuppdrag, eller ett bygguppdrag skapades';
      end if;
      update agent_tasks set status = 'completed' where id = t2;
      if msg is null and zeus_projekt_uppdrag(pid, 'marknad') is not null then
        msg := 'ett andra marknadsuppdrag skapades samma vecka';
      end if;
    end if;

    -- Budgeten: när projektets budget är förbrukad skapas inga fler uppdrag.
    if msg is null then
      perform set_config('zeus.projekt_fn', '1', true);
      -- 143: granskningens två testanrop i växeln räknas också; summan blir exakt 60 som förut.
      update agent_tasks set cost_sek = 60 - (select coalesce(sum(kostnad_sek), 0) from zeus_vaxel_log where task_id = tid)
       where id = t2;
      perform set_config('zeus.projekt_fn', '', true);
      update zeus_projektbyggen set status = 'bygger' where project_id = pid;
      perform zeus_projekt_dispatch();
      if exists (select 1 from agent_tasks where projekt_id = pid and status = 'pending') then
        msg := 'ett uppdrag skapades trots att byggbudgeten var förbrukad';
      end if;
    end if;

    -- Uppföljning: vyn, rapporten med förslag att stoppa, och ägarens paus.
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null and (select forbrukat_bygge_sek from zeus_projekt_drift where project_id = pid) is distinct from 60 then
      msg := 'vyn visar inte förbrukningen';
    end if;
    if msg is null and position('Förslag: stoppa' in (select content from agent_reports where path = zeus_projektrapport_skriv(current_date))) = 0 then
      msg := 'rapporten föreslår inte stopp när budgeten är slut utan intäkter';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      perform zeus_projekt_pausa(pid, true);
      if (select status from board_projects where id = pid) <> 'pausad' or zeus_projekt_mandat_tillater(pid, 'publicera') then
        msg := 'pausen stoppade inte projektet';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'projektbygge: mandat ger mapp, budget och uppdrag; ett i taget; kvitto i mappen; klar; marknad; budgettak; rapport; paus';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'Zeus gemensamma tak räknar alla arbetsytor, och arbetsytan projekt finns';
  ok := exists (select 1 from zeus_workspaces where slug = 'projekt' and status = 'aktiv')
    and position('zeus_budget_global_total' in pg_get_functiondef('public.board_budget_status()'::regprocedure)) > 0
    and position('zeus_manad_kostnad(null)' in pg_get_functiondef('public.zeus_budget_global_total()'::regprocedure)) > 0;
  detalj := case when ok then 'ok' else 'arbetsytan eller undantaget saknas' end; return next;

  test := 'rättigheter: bara exekveraren rör projektsteg, bara ägaren pausar, ingen skriver bygget direkt';
  ok := not has_function_privilege('authenticated', 'zeus_projekt_kvitto(uuid,text,text[],bigint)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_projekt_publicerad(uuid,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_uppdrag(uuid,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_pausa(uuid,boolean)', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_lage(uuid)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_projektbyggen', 'insert')
    and not has_table_privilege('anon', 'zeus_projekt_drift', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $function$
$kalla506$),
      ('zeus_selftest_stripe_rattelser()', 'f7c63e6ec74097f246292341087dc619', 'b5430a3aca5c96ce51d4913ece836a3e', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_stripe_rattelser()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Caféer saknar enkel lojalitet.', 'malgrupp', 'Svenska caféer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Ett verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  h text := 'whsec_selftest089';
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
  summa numeric;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Lojalitetskort för caféer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 50, 0, 100, array['publicera', 'salja'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'stripe.livelage';
    select id into tid from agent_tasks where projekt_id = pid;
    update agent_tasks set status = 'running' where id = tid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_stripe_webhook_registrera('we_1', h);
    perform zeus_projekt_erbjudande_spara(tid, 'Lojalitetskort, start', 490, 'prod_A1', 'price_A1', 'plink_A1', 'https://buy.stripe.com/a1');

    -- Asynkron betalning: unpaid bokas inte, async_payment_succeeded bokas en gång, med köpklicket.
    svar := zeus_stripe_test_skicka(h, '{"id":"evt_1","livemode":true,"type":"checkout.session.completed","data":{"object":
      {"id":"cs_1","payment_status":"unpaid","payment_link":"plink_A1","currency":"sek","amount_total":49000,"payment_intent":"pi_1","client_reference_id":"klick_abcdef12"}}}');
    if (svar ->> 'hanterad')::boolean or exists (select 1 from board_revenue where project_id = pid) then
      msg := 'en obetald session bokades';
    end if;
    if msg is null then
      svar := zeus_stripe_test_skicka(h, '{"id":"evt_2","livemode":true,"type":"checkout.session.async_payment_succeeded","data":{"object":
        {"id":"cs_1","payment_status":"paid","payment_link":"plink_A1","currency":"sek","amount_total":49000,"payment_intent":"pi_1","client_reference_id":"klick_abcdef12"}}}');
      svar := zeus_stripe_test_skicka(h, '{"id":"evt_3","livemode":true,"type":"checkout.session.completed","data":{"object":
        {"id":"cs_1","payment_status":"paid","payment_link":"plink_A1","currency":"sek","amount_total":49000,"payment_intent":"pi_1","client_reference_id":"klick_abcdef12"}}}');
      if (select sum(amount_sek) from board_revenue where project_id = pid) <> 490
         or (select klick_id from zeus_stripe_kopklick where source = 'stripe:cs_1') is distinct from 'klick_abcdef12' then
        msg := 'den asynkrona betalningen blev inte en intäkt på 490 kr med köpklicket';
      end if;
    end if;
    -- Testläge: en händelse med livemode false räknas inte i skarpt läge.
    if msg is null then
      svar := zeus_stripe_test_skicka(h, '{"id":"evt_4","livemode":false,"type":"checkout.session.completed","data":{"object":
        {"id":"cs_2","payment_status":"paid","payment_link":"plink_A1","currency":"sek","amount_total":49000,"payment_intent":"pi_2"}}}');
      if (svar ->> 'hanterad')::boolean or exists (select 1 from board_revenue where source = 'stripe:cs_2') then
        msg := 'en testhändelse blev verifierad intäkt';
      end if;
    end if;
    -- Delåterbetalningar: 100 kr, sedan 300 kr totalt; samma händelse två gånger räknas en gång.
    if msg is null then
      perform zeus_stripe_test_skicka(h, '{"id":"evt_5","livemode":true,"type":"charge.refunded","data":{"object":
        {"id":"ch_1","currency":"sek","amount_refunded":10000,"payment_intent":"pi_1"}}}');
      perform zeus_stripe_test_skicka(h, '{"id":"evt_6","livemode":true,"type":"charge.refunded","data":{"object":
        {"id":"ch_1","currency":"sek","amount_refunded":30000,"payment_intent":"pi_1"}}}');
      perform zeus_stripe_test_skicka(h, '{"id":"evt_6","livemode":true,"type":"charge.refunded","data":{"object":
        {"id":"ch_1","currency":"sek","amount_refunded":30000,"payment_intent":"pi_1"}}}');
      select sum(amount_sek) into summa from board_revenue where project_id = pid;
      if summa <> 190 then
        msg := 'två delåterbetalningar gav ' || summa || ' kr kvar i stället för 190';
      end if;
    end if;
    -- Tvist: dras av när den öppnas, läggs tillbaka när den vinns.
    if msg is null then
      perform zeus_stripe_test_skicka(h, '{"id":"evt_7","livemode":true,"type":"charge.dispute.created","data":{"object":
        {"id":"dp_1","currency":"sek","amount":19000,"payment_intent":"pi_1","status":"needs_response"}}}');
      select sum(amount_sek) into summa from board_revenue where project_id = pid;
      if summa <> 0 then msg := 'tvisten drogs inte av (' || summa || ')'; end if;
    end if;
    if msg is null then
      perform zeus_stripe_test_skicka(h, '{"id":"evt_8","livemode":true,"type":"charge.dispute.closed","data":{"object":
        {"id":"dp_1","currency":"sek","amount":19000,"payment_intent":"pi_1","status":"won"}}}');
      select sum(amount_sek) into summa from board_revenue where project_id = pid;
      if summa <> 190 then msg := 'en vunnen tvist lades inte tillbaka (' || summa || ')'; end if;
    end if;
    -- Webhookens händelser sparas, och bara som en lista.
    if msg is null then
      perform zeus_stripe_webhook_handelser('checkout.session.completed,charge.refunded');
      if zeus_stripe_lage_for(tid) ->> 'webhook_handelser' <> 'checkout.session.completed,charge.refunded' then
        msg := 'webhookens händelser sparades inte';
      end if;
      begin
        perform zeus_stripe_webhook_handelser('x; drop table y');
        msg := 'en ogiltig händelselista godtogs';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'stripe: asynkron betalning med köpklick, testläge, delåterbetalningar, tvist och webhookens händelser';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: bara Edge Functions tar emot och ändrar Stripe, ingen skriver köpklick direkt';
  ok := not has_function_privilege('authenticated', 'zeus_stripe_webhook_handelser(text)', 'execute')
    and not has_function_privilege('anon', 'zeus_stripe_handelse(text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_stripe_boka_session(jsonb)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_stripe_kopklick', 'insert')
    and not has_table_privilege('service_role', 'zeus_stripe_kopklick', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $function$
$kalla506$),
      ('zeus_selftest_forsaljning()', 'a105033f1f180e94e159abaad92c6d4f', '1791cf35cfecedc44b2c7502fa016682', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_forsaljning()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Caféer saknar enkel lojalitet.', 'malgrupp', 'Svenska caféer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Ett verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  hemlighet text := 'whsec_selftest123';
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
  ts text := extract(epoch from now())::bigint::text;
  betalning text;
  aterbet text;
  sig text;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Lojalitetskort för caféer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 50, 0, 100, array['publicera', 'salja', 'annonser'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);
    perform set_config('request.jwt.claims', '', true);
    select id into tid from agent_tasks where projekt_id = pid;
    update agent_tasks set status = 'running' where id = tid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);

    -- Erbjudandet sparas bara inom mandatet salja; webhookens hemlighet i Vault.
    perform zeus_stripe_webhook_registrera('we_1', hemlighet);
    if (select count(*) from vault.secrets where name = 'zeus/stripe/webhook') <> 1 then
      msg := 'webhookens hemlighet sparades inte i Vault';
    end if;
    if msg is null then
      begin
        perform zeus_stripe_webhook_registrera('we_1', 'sk_live_fel');
        msg := 'något annat än en webhookhemlighet godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_projekt_erbjudande_spara(tid, 'Lojalitetskort, start', 490, 'prod_A1', 'price_A1', 'plink_A1', 'https://buy.stripe.com/a1');
    end if;

    -- En betald session med rätt signatur blir verifierad intäkt, en gång.
    betalning := jsonb_build_object('id', 'evt_1', 'type', 'checkout.session.completed', 'data', jsonb_build_object('object',
                   jsonb_build_object('id', 'cs_1', 'payment_status', 'paid', 'payment_link', 'plink_A1', 'currency', 'sek',
                                      'amount_total', 49000, 'payment_intent', 'pi_1')))::text;
    sig := 't=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || betalning, 'UTF8'), convert_to(hemlighet, 'UTF8'), 'sha256'), 'hex');
    if msg is null then
      begin
        perform zeus_stripe_handelse('t=' || ts || ',v1=' || repeat('0', 64), betalning);
        msg := 'en händelse med fel signatur godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_stripe_handelse('t=1000,v1=' || repeat('0', 64), betalning);
        msg := 'en gammal händelse godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_stripe_handelse(sig, betalning);
      perform zeus_stripe_handelse(sig, betalning);
      if (select count(*) from board_revenue where project_id = pid and kind = 'verifierad') <> 1
         or (select sum(amount_sek) from board_revenue where project_id = pid and kind = 'verifierad') <> 490 then
        msg := 'betalningen blev inte exakt en verifierad intäkt på 490 kr';
      end if;
    end if;
    -- En återbetalning blir en negativ verifierad intäkt.
    if msg is null then
      aterbet := jsonb_build_object('id', 'evt_2', 'type', 'charge.refunded', 'data', jsonb_build_object('object',
                   jsonb_build_object('id', 'ch_1', 'currency', 'sek', 'amount_refunded', 49000, 'payment_intent', 'pi_1')))::text;
      perform zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || aterbet, 'UTF8'), convert_to(hemlighet, 'UTF8'), 'sha256'), 'hex'), aterbet);
      if (select sum(amount_sek) from board_revenue where project_id = pid and kind = 'verifierad') <> 0 then
        msg := 'återbetalningen drog inte av intäkten';
      end if;
    end if;

    -- Annonser: aldrig över annonsbudgeten.
    if msg is null then
      perform zeus_projekt_annons_boka(tid, 'google', 60, 'Sökannonser för lojalitetskort i Stockholm');
      begin
        perform zeus_projekt_annons_boka(tid, 'meta', 50, 'Annonser för caféägare i flödet');
        msg := 'en annons över budgeten bokades';
      exception when others then null;
      end;
    end if;
    if msg is null and (select bokat_annonser_sek <> 60 or erbjudanden <> 1 from zeus_projekt_drift where project_id = pid) then
      msg := 'vyn visar inte bokade annonser och erbjudanden';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'försäljning: erbjudande i mandatet, signerad betalning en gång, återbetalning, annonsbudgetens tak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: bara Edge Functions tar emot Stripe, ingen skriver erbjudanden eller annonser direkt';
  ok := not has_function_privilege('authenticated', 'zeus_stripe_handelse(text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_stripe_handelse(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stripe_webhook_registrera(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_projekt_annons_boka(uuid,text,numeric,text)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_projekt_erbjudanden', 'insert')
    and not has_table_privilege('authenticated', 'zeus_stripe_lage', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $function$
$kalla506$),
      ('zeus_selftest_mandat_tillagg_334()', '46be9b22e4ddcff0721bd969d96e0b90', '2c5438d28c80df3a2bc2262e8a5ed066', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_selftest_mandat_tillagg_334()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  msg text;
  pid uuid;
  pid2 uuid;
  ide uuid;
  svar jsonb;
  n int;
begin
  -- 1. Tomt basmandat: tillater false; ägaren lägger tillägg; tillater true för de handlingarna.
  msg := null;
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 A', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 A',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    if zeus_projekt_mandat_tillater(pid, 'publicera')
       or zeus_projekt_mandat_tillater(pid, 'organiskt')
       or zeus_projekt_mandat_tillater(pid, 'salja') then
      msg := 'tomt basmandat tillät handling';
    end if;
    if msg is null then
      svar := zeus_projektmandat_tillagg_lagg(pid, array['publicera', 'organiskt', 'salja'], 'Självtest 334');
      if svar ->> 'id' is null then msg := 'tillägget saknade id'; end if;
    end if;
    if msg is null then
      if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'publicera nekades efter tillägg';
      elsif not zeus_projekt_mandat_tillater(pid, 'organiskt') then msg := 'organiskt nekades efter tillägg';
      elsif not zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja nekades efter tillägg';
      elsif zeus_projekt_mandat_tillater(pid, 'annonser') then msg := 'annonser tilläts utan tillägg';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '1. tomt basmandat nekas; ägarens tillägg öppnar publicera, organiskt och salja';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Basmandat med handling: tillater true utan tillägg; tillägg lägger till fler.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 B', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 B',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, array['publicera']::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'basmandat publicera nekades'; end if;
    if msg is null and zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja tilläts utan tillägg'; end if;
    if msg is null then
      perform zeus_projektmandat_tillagg_lagg(pid, array['salja'], 'Självtest 334 B');
      if not zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja nekades efter tillägg'; end if;
      if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'bas publicera försvann'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '2. basmandat gäller kvar; tillägg lägger till handling utan att skriva över';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Bara ägaren får lägga tillägg.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 C', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 C',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', annan, true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'ska nekas');
      msg := 'annan inloggad fick lägga tillägg';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'ska nekas');
      msg := coalesce(msg, 'utan session fick lägga tillägg');
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '3. bara ägaren lägger tillägg';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Tabellen är INSERT-only; direkt INSERT utan flagga nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 D', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 D',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    svar := zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'D');
    begin
      update zeus_projektmandat_tillagg set kommentar = 'ändrad' where id = (svar ->> 'id')::uuid;
      msg := 'UPDATE av tillägg gick igenom';
    exception when others then null;
    end;
    if msg is null then
      begin
        delete from zeus_projektmandat_tillagg where id = (svar ->> 'id')::uuid;
        msg := 'DELETE av tillägg gick igenom';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        insert into zeus_projektmandat_tillagg (project_id, mandat) values (pid, array['salja']);
        msg := 'direkt INSERT utan flagga gick igenom';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '4. tilläggstabellen tar bara INSERT via lagg-funktionen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Pausat projekt: tillater false trots tillägg.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 E', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 E',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'E');
    update board_projects set status = 'pausad' where id = pid;
    if zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'pausat projekt fick publicera'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '5. pausat projekt får ingenting trots tillägg';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Utan basmandat: lagg nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 F', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'F');
      msg := 'tillägg utan basmandat godtogs';
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '6. tillägg utan basmandat nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Ogiltigt mandat och annonser utan budget nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 G', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 G',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['skicka_pengar'], 'G');
      msg := 'okänt mandat godtogs';
    exception when others then null;
    end;
    if msg is null then
      begin
        perform zeus_projektmandat_tillagg_lagg(pid, array['publicera', null], 'G');
        msg := 'mandat med NULL-element godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_projektmandat_tillagg_lagg(pid, array['annonser'], 'G');
        msg := 'annonser utan basbudget godtogs';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '7. ogiltigt mandat och NULL-element nekas; annonser utan basbudget nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 8. Flera tillägg staplas (union av handlingar).
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 H', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 H',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'H1');
    perform zeus_projektmandat_tillagg_lagg(pid, array['salja'], 'H2');
    select count(*) into n from zeus_projektmandat_tillagg where project_id = pid;
    if n <> 2 then msg := 'förväntade 2 tilläggsrader, fick ' || n; end if;
    if msg is null then
      if not zeus_projekt_mandat_tillater(pid, 'publicera')
         or not zeus_projekt_mandat_tillater(pid, 'salja') then
        msg := 'staplade tillägg lästes inte';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '8. flera tillägg staplas och läses som union';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 9. ACL: tillater öppen för authenticated/service_role; lagg bara authenticated; guard stängd.
  msg := null;
  begin
    if not has_function_privilege('authenticated', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute')
       or not has_function_privilege('service_role', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute') then
      msg := 'tillater saknar execute';
    elsif has_function_privilege('anon', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute') then
      msg := 'anon har tillater';
    elsif not has_function_privilege('authenticated',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],text)', 'execute') then
      msg := 'authenticated saknar lagg';
    elsif has_function_privilege('anon',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],text)', 'execute')
       or has_function_privilege('service_role',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],text)', 'execute') then
      msg := 'lagg öppen för fel roll';
    elsif has_function_privilege('authenticated', 'zeus_projektmandat_tillagg_guard()', 'execute') then
      msg := 'guard är anropbar';
    elsif not has_table_privilege('authenticated', 'zeus_projektmandat_tillagg', 'select')
       or has_table_privilege('authenticated', 'zeus_projektmandat_tillagg', 'insert') then
      msg := 'tabellrättigheter fel';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '9. ACL för tillater, lagg, guard och tabellen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 10. Definitionen av tillater är 334:s (md5) och tabellen finns.
  msg := null;
  begin
    if md5(pg_get_functiondef('zeus_projekt_mandat_tillater(uuid,text)'::regprocedure))
         is distinct from '28801eb26cd7c2ba82aa4ac3d129b586' then
      msg := 'tillater har fel md5';
    elsif to_regclass('public.zeus_projektmandat_tillagg') is null then
      msg := 'tabellen saknas';
    elsif to_regprocedure('public.zeus_projektmandat_tillagg_lagg(uuid,text[],text)') is null then
      msg := 'lagg saknas';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '10. tillater, tabell och lagg är 334:s';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $function$
$kalla506$),
      ('zeus_byggplan_repokvitto_383()', '0838dc84da7edfe5ed65533c704fccc9', '9f471e39a427202767f14b70cbaa1512', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_byggplan_repokvitto_383()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if tg_op = 'INSERT' then
    -- Triggern körs efter zeus_byggplaner_kalla, som binder kvittots id.
    select l.sha into new.repo_last_sha
      from zeus_repo_lasningar l
     where l.id = new.repo_lasning_id and l.task_id = new.foreslagen_av_task
       and l.project_id = new.project_id and l.status = 'ok'
       and l.repo = zeus_projekt_kallrepo(new.project_id)
     for share;
  elsif new.repo_last_sha is distinct from old.repo_last_sha
        or new.repo_lasning_id is distinct from old.repo_lasning_id
        or new.foreslagen_av_task is distinct from old.foreslagen_av_task
        or (old.foreslagen_av_task is not null and new.project_id is distinct from old.project_id) then
    raise exception 'zeus_spärr: byggplanens källbindning får inte skrivas om';
  elsif old.status = 'godkand' then
    return new;
  end if;

  if new.status = 'godkand' and new.foreslagen_av_task is not null then
    perform 1 from zeus_repo_lasningar l
     where l.id = new.repo_lasning_id and l.task_id = new.foreslagen_av_task
       and l.project_id = new.project_id and l.status = 'ok'
       and l.sha = new.repo_last_sha and l.repo = zeus_projekt_kallrepo(new.project_id)
     for share;
    if not found then
      raise exception 'zeus_spärr: byggplanen saknar ett giltigt läskvitto för sin commit; läs repot och lämna ett nytt planförslag';
    end if;
  end if;
  return new;
end $function$
$kalla506$),
      ('zeus_byggplan_planera()', '186123cca75d2a95c613fed1d3398fe0', '53b6561d56b6155df1ec24c6b43f94dd', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_byggplan_planera()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_projekt uuid;
  v_id uuid;
  r record;
begin
  if not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return null;
  end if;
  -- 356: aldrig tystnad. Ett projekt vars senaste planförslag nekades och som inte kan pröva igen får ett ärende, och
  -- ärendet stängs när planeringen fungerar igen.
  begin
    update zeus_arende a
       set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
           utfall = 'Planeringen fungerar igen: projektet har ett planförslag eller en godkänd plan (356).'
     where a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || a.project_id and a.status in ('oppen', 'pagar')
       and not coalesce((zeus_plan_omforsok_356(a.project_id) ->> 'nekad')::boolean, false)
       and (exists (select 1 from zeus_byggplaner b where b.project_id = a.project_id and b.status in ('forslag', 'godkand'))
            or exists (select 1 from agent_tasks t join agent_events e on e.task_id = t.id and e.event_type = 'byggplan_foreslagen'
                        where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || a.project_id || ']%' and e.created_at >= a.skapad_at));
    for r in
      select p.id from board_projects p
       where p.status = 'aktiv'
         and exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%')
         and not exists (select 1 from zeus_arende a where a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || p.id
                           and (a.status in ('oppen', 'pagar')
                                or (select t.id::text from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
                                     order by t.created_at desc, t.id desc limit 1) in (a.task_id::text, a.underlag ->> 'senaste_task')))
         and coalesce(zeus_nasta_plan_hinder(p.id), '') like '%(356, ärende hos claude)'
       order by p.created_at
       limit 20
    loop
      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);
    end loop;
    perform zeus_plan_arenden_409();  -- 409: ett tekniskt stopp ligger hos zeus
  exception when others then
    perform zeus_plan_fel_356(null, 'planera', sqlstate, sqlerrm);
  end;
  select p.id into v_projekt
    from board_projects p join zeus_projektmandat m on m.project_id = p.id
   where p.status = 'aktiv' and m.budget_bygge_sek > 0
     -- 400: ett nytt projekt utan förståelserad, byggplan och projektbygge väntar på att baslinjen beställs.
     and not (p.created_at > now() - interval '1 hour'
              and not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p.id)
              and not exists (select 1 from zeus_byggplaner b0 where b0.project_id = p.id)
              and not exists (select 1 from zeus_projektbyggen pb where pb.project_id = p.id))
     and zeus_byggplan_kvar(p.id) >= 5
     and not exists (select 1 from zeus_byggplaner b where b.project_id = p.id and b.status in ('forslag', 'godkand'))
     and not exists (select 1 from agent_tasks t
                      where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
                        and (t.status in ('pending', 'claimed', 'running', 'waiting_approval')
                             or (t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id))))  -- 356
     -- 230: också projekt vars senaste plan är klar, med spärren mot loopar (zeus_nasta_plan_hinder)
     and zeus_nasta_plan_hinder(p.id) is null
   order by p.created_at
   limit 1;
  if v_projekt is null then
    return null;
  end if;
  -- 230: samma väg som stoppvakten; uppdraget och händelsen läggs av zeus_nasta_plan_lagg.
  v_id := zeus_nasta_plan_lagg(v_projekt, 'planera');
  return v_id;
end $function$
$kalla506$),
      ('zeus_utredning_avsluta(uuid,text,text,text,text)', '76d6034bc030b7ffb8d8430d6836312c', '48fb09f0fe66e542af12f586496951d1', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_utredning_avsluta(p_utredning uuid, p_status text, p_atgard text, p_orsak text, p_utfall text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  u zeus_utredning;
  a zeus_arende;
  h record;
  o zeus_byggorder;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3);
  v_atgard text := coalesce(p_atgard, 'vanta');
  v_orsak text := coalesce(p_orsak, 'teknisk');
  v_utfall text := left(coalesce(nullif(btrim(p_utfall), ''), 'utan utfall'), 1500);
  v_kostnad numeric;
  v_res jsonb := '{}'::jsonb;
begin
  if p_status not in ('klar', 'misslyckad') then
    raise exception 'zeus_spärr: en utredning avslutas som klar eller misslyckad';
  end if;
  select * into u from zeus_utredning where id = p_utredning for update;
  if u.id is null or u.status <> 'pagar' then
    return null;
  end if;
  select * into a from zeus_arende where id = u.arende_id for update;
  -- ÄGAREN gäller bara för budget över taket, nycklar och riktning (AUTONOMI); annars är det en teknisk väntan.
  if v_atgard = 'agaren' and v_orsak = 'teknisk' then
    v_atgard := 'vanta';
  end if;
  if p_status = 'klar' and v_orsak in ('budget', 'nyckel') then
    v_atgard := 'agaren';
  elsif p_status = 'klar' and v_orsak = 'riktning' then
    v_atgard := 'vanta';  -- 497: Claude avgör och ställer vid behov en konkret fråga
  end if;
  select coalesce(sum(l.kostnad_sek), 0) into v_kostnad from zeus_vaxel_log l
   where l.task_id = u.task_id and l.status in ('reserverad', 'klar', 'fel', 'osaker');
  update zeus_utredning
     set status = p_status, atgard = case when p_status = 'klar' then v_atgard end,
         orsak = case when p_status = 'klar' then v_orsak end, utfall = v_utfall, kostnad_sek = v_kostnad, avslutad_at = now()
   where id = u.id;
  if a.status not in ('oppen', 'pagar') then
    return jsonb_build_object('utredning', u.id, 'arende', a.id, 'arende_status', a.status);
  end if;
  -- 497: har ärendet blivit ägarens fråga eller granskarens stopp medan modellen arbetade ändrar utredningen inget.
  if zeus_styrarende_497(a) or (a.ansvarig = 'agaren' and zeus_agarens_skal_497(a)) then
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set i_felko = false,
           felko_orsak = left(coalesce(felko_orsak, '') || ' Utredningen avslutad utan verkan (497).', 2000)
     where id = u.task_id and i_felko;
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_arende set status = 'oppen', uppdaterad_at = now(),
           utfall = left('Utredningen ändrade inget (497): ' || v_utfall, 2000) where id = a.id;
    perform zeus_utredning_agarfraga_269(a.id);
    return jsonb_build_object('utredning', u.id, 'arende', a.id, 'arende_status', 'oppen', 'utan_verkan', true);
  end if;
  if p_status = 'misslyckad' then
    -- Uppdraget lämnar felkön: svepet räknar försöket, stoppvakten frågar inte om det.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set i_felko = false,
           felko_orsak = left(coalesce(felko_orsak, '') || ' Utredningens försök räknat av svepet (261).', 2000)
     where id = u.task_id and i_felko;
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_arende
       set status = 'oppen', uppdaterad_at = now(),
           utfall = left('Utredning ' || u.forsok || ' av ' || v_max || ' misslyckades (261): ' || v_utfall, 2000),
           nasta_atgard = case when u.forsok < v_max then 'Zeus utreder igen med ett nytt försök (261).'
                               else 'Utredd ' || u.forsok || ' gånger utan resultat (261); står kvar som loggat ärende.' end
     where id = a.id;
    -- 251:s löfte: misslyckas utredningen alla gånger stannar Zeus och ställer en riktningsfråga för det som väntar
    -- (också ett systemfel), aldrig nya försök.
    if u.forsok >= v_max then
      for h in select * from zeus_utredning_hall where arende_id = a.id and slappt_at is null order by id limit 1 loop
        perform zeus_utredning_riktning(a.id, h.order_id,
          'Zeus utredning (261) av ärendet misslyckades ' || u.forsok || ' gånger: ' || v_utfall);
      end loop;
    end if;
    perform zeus_utredning_agarfraga_269(a.id);
    v_res := jsonb_build_object('arende_status', 'oppen');
  elsif v_atgard = 'agaren' then
    update zeus_arende
       set status = 'oppen', ansvarig = 'agaren', uppdaterad_at = now(), utfall = left(v_utfall, 2000),
           nasta_atgard = left('Behöver ägaren (261, ' || v_orsak || '): ' || v_utfall, 1000)
     where id = a.id;
    perform zeus_utredning_agarfraga_269(a.id);
    v_res := jsonb_build_object('arende_status', 'oppen', 'ansvarig', 'agaren');
  elsif v_atgard = 'kor_igen' then
    update zeus_arende set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
           utfall = left('Utredd (261), kör igen: ' || v_utfall, 2000)
     where id = a.id;
    for h in select x.id from zeus_utredning_hall x where x.arende_id = a.id and x.slappt_at is null order by x.id loop
      perform zeus_utredning_slapp(h.id, 'utredningen: kör igen', v_utfall);
    end loop;
    v_res := jsonb_build_object('arende_status', 'lost', 'felko', zeus_utredning_felko(a.id, true));
  elsif v_atgard in ('avfarda', 'stang') then
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
           utfall = left('Utredd (261), ' || case when v_atgard = 'avfarda' then 'avfärdad' else 'stängd' end || ': ' || v_utfall, 2000)
     where id = a.id;
    -- Inget lämnas stoppat i tysthet: STÄNG släpper det som väntade (inom 251:s gränser), AVFÄRDA ger en riktningsfråga.
    for h in select x.id, x.order_id from zeus_utredning_hall x where x.arende_id = a.id and x.slappt_at is null order by x.id loop
      if v_atgard = 'stang' then
        perform zeus_utredning_slapp(h.id, 'utredningen: stäng', v_utfall);
      else
        perform zeus_utredning_riktning(a.id, h.order_id, 'Zeus utredning (261) avfärdade ordern: ' || v_utfall);
      end if;
    end loop;
    v_res := jsonb_build_object('arende_status', 'stangd',
                                'felko', case when v_atgard = 'avfarda' then zeus_utredning_felko(a.id, false) else 0 end);
  else
    -- VÄNTA: orsaken är känd och rättas i Zeus först. Ärendet står öppet med utfallet; det som väntar väntar kvar.
    update zeus_arende set status = 'oppen', uppdaterad_at = now(), utfall = left('Utredd (261), väntar på rättning: ' || v_utfall, 2000),
           nasta_atgard = left('Rätta orsaken i Zeus och lös ärendet (zeus_utredning_klar eller zeus_arende_uppdatera): ' || v_utfall, 1000)
     where id = a.id;
    if a.ansvarig not in ('claude', 'codex') then
      perform zeus_teknisk_mottagare_497(a.id, 'utredningen är klar och orsaken ska rättas');
    end if;
    v_res := jsonb_build_object('arende_status', 'oppen');
  end if;
  insert into agent_events (task_id, event_type, data)
  values (u.task_id, 'utredning_261_klar', jsonb_build_object('arende', a.id, 'utredning', u.id, 'status', p_status,
                                                               'atgard', v_atgard, 'orsak', v_orsak, 'kostnad_sek', v_kostnad) || v_res);
  return jsonb_build_object('utredning', u.id, 'arende', a.id, 'status', p_status, 'atgard', v_atgard, 'orsak', v_orsak) || v_res;
end $function$
$kalla506$),
      ('zeus_utredning_agarfraga_svep_269()', '8853121886584ff82707e0e25e8c2fa8', '45ecd1b4c4ade248f83d5e953da84037', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_utredning_agarfraga_svep_269()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; n int := 0; v_id uuid;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int,2),0),3);
begin
  for r in select a.id from zeus_arende a where a.status='oppen' and a.klass<>'info'
    and (a.ansvarig='agaren' or (v_max>0 and
      (select count(*) from zeus_utredning u where u.arende_id=a.id and u.status='misslyckad') >=
        v_max))
    and not exists(select 1 from zeus_agarbeslut b where b.bunt='utredning269:' || a.id)
    and not exists(select 1 from zeus_utredning u where u.arende_id=a.id and u.status='pagar')
    and not exists(select 1 from zeus_sjalvandring s join zeus_agarbeslut b on b.id::text=s.bevis->>'fraga'
      where s.vad='utredning' and s.nyckel='riktning:' || a.id)
    order by a.skapad_at limit 50
  loop
    v_id := zeus_utredning_agarfraga_269(r.id);
    if v_id is not null then n := n+1; end if;
  end loop;
  return n;
end $function$
$kalla506$),
      ('zeus_leveranssvep_475(uuid)', '137fbb9ac6747f513aae89d8ba842831', '847c52daaa11f4e5215a3b18f9df8829', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_leveranssvep_475(p_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare a zeus_arende; n int:=0; steg text;
begin
  if zeus_incident_261_av() or zeus_installning('nodstopp')='true'::jsonb then return 0; end if;
  for a in select x.* from zeus_arende x
    where (p_id is null or x.id=p_id) and x.status in ('oppen','pagar') and zeus_leveranssteg_475(x) in ('stang','kort')
    order by x.signatur,x.id for update skip locked
  loop
    steg:=zeus_leveranssteg_475(a);
    if steg='stang' then
      perform zeus_arende_uppdatera(a.id,'stangd','Info avslutad efter sju dygn (475).');
    elsif steg='kort' then
      -- 343 dämpar sandlådans ägarfrågor. Behåll det öppna ärendet
      -- hos mottagaren utan att kvittera, flytta fristen eller räkna leverans.
      if a.project_id = public.zeus_rokprov_projekt() then
        continue;
      end if;
      -- 497: tid är aldrig en ägarfråga. Nästa mottagare får ärendet med en ny frist.
      perform zeus_teknisk_mottagare_497(a.id, 'ingen kvitterade på 48 timmar');
    end if;
    n:=n+1;
  end loop;
  return n;
end $function$
$kalla506$),
      ('zeus_utredning_svep()', 'c6df7285d98129f9f6da011922b05cbd', 'd7298efd14a28bcf05c920fc91d3e922', $kalla506$CREATE OR REPLACE FUNCTION public.zeus_utredning_svep()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  v jsonb;
  v_stangda int := 0;
  v_avslutade int := 0;
  v_slappta int := 0;
  v_startade int := 0;
  v_felade int := 0;
  v_felade_fore text[];  -- 340: ärenden vars start har felat det senaste dygnet
  v_timmar int := greatest(coalesce((zeus_installning('utredning.sammanfattning_timmar') #>> '{}')::int, 24), 1);
  v_dag text := to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD');
  v_sammanf uuid;
  v_text text;
  v_antal int;
begin
  if zeus_incident_261_av() then
    return jsonb_build_object('av', true);
  end if;
  perform zeus_leveranssvep_475();
  perform zeus_utredning_agarfraga_svep_269();
  -- a) Mergeärenden som GitHubs rapport (246) redan visar är i ordning stängs utan modellanrop: 246:s bedömning är
  --    godkänd (auto_godkand), CI grön, squash av samma sha och tom C-lista, och rapporten hör till ärendet.
  for r in
    select a.id from zeus_arende a join zeus_merge_rapport m on m.arende_id = a.id
     where a.kalla = 'merge_vakt' and a.status in ('oppen', 'pagar')
       and m.auto_godkand is true  -- 246:s bedömning godkände mergen (Qodo på #625: ett underkänt underlag stängs inte)
       and m.auto_bevis ->> 'ci' = 'gron' and m.auto_bevis -> 'squash' = 'true'::jsonb
       and coalesce(m.auto_bevis ->> 'sha', m.sha) = m.sha
       and jsonb_typeof(m.auto_bevis -> 'c_lista') = 'array' and jsonb_array_length(m.auto_bevis -> 'c_lista') = 0
       and not exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status = 'pagar')
  loop
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
           utfall = 'verifierad: grön CI, ej C-listad, squash av samma sha (261, utan modellanrop)'
     where id = r.id;
    perform zeus_utredning_logga('utredning', null, 'stangd:' || r.id, 'oppen', 'stangd',
      'Mergeärendet stängdes utan modellanrop: GitHubs rapport visar grön CI, squash och ingen fil i C-listan (261).',
      jsonb_build_object('arende', r.id));
    v_stangda := v_stangda + 1;
  end loop;
  -- b) Utredningar vars uppdrag har slutat.
  for r in
    select u.id, t.status as t_status, t.result, t.error from zeus_utredning u join agent_tasks t on t.id = u.task_id
     where u.status = 'pagar' and t.status in ('completed', 'failed', 'cancelled', 'done_test')
       and not (t.status = 'failed' and not t.i_felko and t.nasta_forsok_at is not null)  -- 042 försöker igen
  loop
    if r.t_status = 'completed' then
      v := zeus_utredning_tolka(r.result);
      perform zeus_utredning_avsluta(r.id, 'klar', v ->> 'atgard', v ->> 'orsak', v ->> 'sammanfattning');
    elsif coalesce(r.error, '') ~* 'gemensamt månadstak' then
      -- Det gemensamma månadstaket stoppade utredningen: budget över taket är ägarens, direkt (inga fler försök).
      perform zeus_utredning_avsluta(r.id, 'klar', 'agaren', 'budget', 'Det gemensamma månadstaket stoppade utredningen: ' || r.error);
    else
      perform zeus_utredning_avsluta(r.id, 'misslyckad', null, null, coalesce(r.error, 'uppdraget ' || r.t_status));
    end if;
    v_avslutade := v_avslutade + 1;
  end loop;
  -- c) Ärenden som är lösta (av utredningen, Claude eller molnet) släpper det som väntade på dem, och en begärd
  --    släppning som väntade på att uppdraget skulle sluta köras görs nu (också efter STÄNG).
  for r in
    select h.id from zeus_utredning_hall h join zeus_arende a on a.id = h.arende_id
     where h.slappt_at is null
       and ((a.status = 'lost' and h.typ <> 'riktning' and h.skapad_at <= a.stangd_at)
            or h.slapp_begard_at is not null)  -- en begärd släppning (KÖR_IGEN, STÄNG) som väntade på uppdraget
  loop
    if not coalesce((zeus_utredning_slapp(r.id, coalesce((select x.slapp_begard_hur from zeus_utredning_hall x where x.id = r.id), 'ärendet är löst'),
                       (select a.utfall from zeus_arende a join zeus_utredning_hall h on h.arende_id = a.id where h.id = r.id)) ->> 'kvar')::boolean, false) then
      v_slappta := v_slappta + 1;
    end if;
  end loop;
  -- d) Nya utredningar för öppna ärenden (högst 10 per svep).
  --    340: ett fel för ett ärende stoppar inte svepet. Försöket för ärendet rullas tillbaka och svepet fortsätter med
  --    nästa. Felet loggas som utredning_261_fel (del svep_arende) med ärendets id, högst en gång per ärende och
  --    rullande dygn. Ett ärende som har felat det senaste dygnet prövas igen varje svep, men efter de andra, så att
  --    ärenden som alltid felar aldrig tar alla tio platserna.
  v_felade_fore := array(select distinct e.data ->> 'arende' from agent_events e
                          where e.event_type = 'utredning_261_fel' and e.data ->> 'del' = 'svep_arende'
                            and e.data ->> 'arende' is not null
                            and e.created_at > now() - interval '24 hours');
  for r in
    select a.id from zeus_arende a
     where a.klass in ('incident', 'arbete') and ((a.status='oppen' and a.ansvarig='zeus')
       or zeus_leveranssteg_475(a)='utred')
       and not exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status in ('pagar', 'klar', 'avbruten'))
       and (select count(*) from zeus_utredning u where u.arende_id = a.id)
           < least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3)
     order by a.id::text = any(v_felade_fore), a.skapad_at limit 10
  loop
    begin
      if zeus_utredning_starta(r.id, 'svep') is not null then
        v_startade := v_startade + 1;
      end if;
    exception when others then
      v_felade := v_felade + 1;
      if not r.id::text = any(v_felade_fore) then
        insert into agent_events (event_type, data)
        values ('utredning_261_fel', jsonb_build_object('del', 'svep_arende', 'arende', r.id, 'felkod', sqlstate,
                                                        'fel', left(sqlerrm, 300)));
      end if;
    end;
  end loop;
  -- e) En sammanfattning om dagen av det som står öppet äldre än gränsen. En äldre sammanfattning stängs när dagen
  --    byter, också när inget står öppet längre (Qodo på #625); en ny läggs bara när det finns något att beskriva.
  for r in select id from zeus_arende where kalla = 'arende_sammanfattning' and status in ('oppen', 'pagar')
                                         and signatur <> 'sammanfattning:' || v_dag loop
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(), utfall = 'Ersatt av en nyare dag (261).'
     where id = r.id;
  end loop;
  if not exists (select 1 from zeus_arende where kalla = 'arende_sammanfattning' and signatur = 'sammanfattning:' || v_dag) then
    select count(*), string_agg('- ' || left(a.rubrik, 120) || ' (' || a.klass || ', ' || a.kalla || ', ' || a.status
                                || case when a.ansvarig = 'agaren' then ', behöver ägaren' else '' end
                                || coalesce(': ' || left(a.utfall, 160), '') || ')', E'\n' order by a.skapad_at)
      into v_antal, v_text
      from zeus_arende a
     where a.status in ('oppen', 'pagar') and a.klass <> 'info' and a.skapad_at < now() - make_interval(hours => v_timmar);
    if v_antal > 0 then
      v_sammanf := zeus_arende_oppna(jsonb_build_object(
        'klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:' || v_dag, 'ansvarig', 'zeus',
        'rubrik', left('Ärenden som står öppna: ' || v_antal || ' (' || v_dag || ')', 200),
        'beskrivning', left('Sammanfattning (261) av öppna tekniska ärenden äldre än ' || v_timmar || ' timmar. Zeus utreder dem '
                            || 'själv; de som behöver ägaren är märkta. Ingen fråga per ärende.' || E'\n' || coalesce(v_text, ''), 4000),
        'nasta_atgard', 'Information till ägaren; inget att svara på.'));
    end if;
  end if;
  return jsonb_build_object('stangda', v_stangda, 'avslutade', v_avslutade, 'slappta', v_slappta, 'startade', v_startade,
                            'felade', v_felade, 'sammanfattning', v_sammanf);
end $function$
$kalla506$)
  ) v(fn, efter, fore, kalla) loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '506: senare ändring i %, återställ den först', r.fn;
    end if;
    execute r.kalla;
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.fore then
      raise exception '506: återställningen av % blev inte exakt', r.fn;
    end if;
  end loop;
end $ater506$;
create or replace view public.zeus_kostnadsposter with (security_invoker = true) as
 WITH uppdrag AS (
         SELECT t.id,
            t.workspace_id,
            COALESCE(t.projekt_id, t.board_project_id, ( SELECT o.project_id
                   FROM zeus_byggorder o
                  WHERE (o.task_id = t.id)
                 LIMIT 1)) AS project_id
           FROM agent_tasks t
        )
 SELECT 'ai'::text AS kalla,
    v.id AS post_id,
    v.created_at AS tid,
    v.kostnad_sek AS belopp_sek,
    v.workspace_id,
    u.project_id,
    true AS i_budget
   FROM (zeus_vaxel_log v
     LEFT JOIN uppdrag u ON ((u.id = v.task_id)))
UNION ALL
 SELECT 'modul'::text AS kalla,
    m.id AS post_id,
    m.created_at AS tid,
    m.kostnad_sek AS belopp_sek,
    m.workspace_id,
    COALESCE(m.project_id, u.project_id) AS project_id,
    true AS i_budget
   FROM (zeus_modul_anrop m
     LEFT JOIN uppdrag u ON ((u.id = m.task_id)))
UNION ALL
 SELECT 'uppdrag'::text AS kalla,
    t.id AS post_id,
    t.created_at AS tid,
    t.cost_sek AS belopp_sek,
    t.workspace_id,
    u.project_id,
    true AS i_budget
   FROM (agent_tasks t
     JOIN uppdrag u ON ((u.id = t.id)))
  WHERE ((t.cost_sek IS NOT NULL) AND (NOT (EXISTS ( SELECT 1
           FROM zeus_vaxel_log v
          WHERE (v.task_id = t.id)))))
UNION ALL
 SELECT 'kop'::text AS kalla,
    l.id AS post_id,
    l.created_at AS tid,
    l.amount_sek AS belopp_sek,
    COALESCE(bp.workspace_id,
        CASE
            WHEN (l.project_id IS NULL) THEN ( SELECT zeus_workspaces.id
               FROM zeus_workspaces
              WHERE (zeus_workspaces.slug = 'zeus'::text))
            ELSE NULL::uuid
        END) AS workspace_id,
    l.project_id,
    true AS i_budget
   FROM (board_ledger l
     LEFT JOIN board_projects bp ON ((bp.id = l.project_id)))
  WHERE ((l.kind = 'köp'::text) AND (l.status = ANY (ARRAY['godkänd'::text, 'bokförd'::text])))
UNION ALL
 SELECT 'pilot'::text AS kalla,
    p.post_id,
    p.tid,
    p.belopp_sek,
    p.workspace_id,
    NULL::uuid AS project_id,
    true AS i_budget
   FROM zeus_pilot_kostnader() p(post_id, tid, belopp_sek, workspace_id)
UNION ALL
 SELECT 'github'::text AS kalla,
    k.id AS post_id,
    COALESCE(k.klar_at, k.begard_at) AS tid,
    k.kostnad_sek AS belopp_sek,
    COALESCE(u.workspace_id, ( SELECT bp.workspace_id
           FROM board_projects bp
          WHERE (bp.id = o.project_id))) AS workspace_id,
    COALESCE(o.project_id, u.project_id) AS project_id,
    false AS i_budget
   FROM ((zeus_moln_korningar k
     LEFT JOIN uppdrag u ON ((u.id = k.task_id)))
     LEFT JOIN zeus_byggorder o ON ((o.id = k.byggorder_id)))
  WHERE (k.kostnad_sek IS NOT NULL);
do $vy506$
begin
  if md5(pg_get_viewdef('public.zeus_kostnadsposter'::regclass)) <> '42a450a110615a1fb87cb27c89d5d428' then
    raise exception '506: vyn blev inte som före';
  end if;
end $vy506$;
drop function if exists public.zeus_selftest_natt_506();
drop function if exists public.zeus_prov_mandat_506(uuid, text, numeric, numeric, numeric, text[], text);
drop function if exists public.zeus_utredning_fel_506(text, uuid, text, text);
drop function if exists public.zeus_extern_kostnader_506();
