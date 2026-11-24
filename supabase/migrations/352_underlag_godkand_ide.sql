-- 352: underlag från godkänd idé. Ett projekt med en godkänd idé men utan läsbart repo och utan ägarfiler får idékortet
-- och de låsta acceptanskriterierna som citerbart underlag för baslinjen, utan molnet. K1 (baslinjen) för nya idéprojekt.
--
-- Läget: ett helt nytt idéprojekt (som Elpriskollen före sin ägarfil 23/11) skrivs in i baslinjen av 237:s timsvep
-- (zeus_projektforstaelse_svep, cron 41 * * * *). Det har varken repo eller ägarfiler, så zeus_underlag_finns (237/350)
-- är falskt, provisioneringen tar inget insamlingsjobb (zeus_projekt_underlag_ta, 262:s zeus_underlag_start_vantar),
-- ingen omgång blir klar och ingen analys begärs. Svepet ställer i stället frågan "Underlag saknas" med åtgärden
-- ladda_upp_fil, och projektet står still före baslinjen fast det har en godkänd idé med idékort (zeus_ideer.kort, 073)
-- och låsta acceptanskriterier (zeus_projektmandat.acceptanskriterier, 118). Tobias hittade inte uppladdningen.
--
-- Rättningen:
--   1. zeus_projekt_utdrag får källan 'ide' (kontrollen zeus_projekt_utdrag_kalla_check vidgas; inga rader ändras).
--      Molnets zeus_projekt_underlag_fil (237) ändras inte och nekar fortfarande 'ide': bara databasen skriver idéns
--      utdrag, så att molnet inte kan lägga ett utdrag som ser ut att vara ägarens godkända idé.
--   2. Nya hjälpare (inte security definer, ingen API-roll):
--      zeus_ide_kalla_352(projekt): projektets godkända idé (mandatet pekar på den, status godkand), aldrig importens
--        platshållare (zeus_ideer.kalla import), rökprovets sandlåda (350), Zeus egen cell, ett importerat repo eller
--        ett eget repo som inte är klart (det väntar på repot som före 352).
--      zeus_ide_varde_352(jsonb) och zeus_ide_text_352(projekt): titeln, de låsta kriterierna och designreferensen
--        först, sedan idékortets fält (utom efterfrågan och GitHub-delen) som text; "senast ändrat" när idén ändrats
--        efter godkännandet.
--      zeus_ide_last_352(projekt): idéns omgång är läst och ingen ny begäran väntar (kön har inte behovs).
--      zeus_ide_omgang_352(projekt): skriver en ny omgång med utdraget ide/kort (högst 12 000 tecken, sha256 av
--        texten; kapas bara i kortets fält, aldrig i kriterierna) och, när kortet har dem, utdraget ide/efterfragan
--        (efterfrågans webbcitat och GitHub-delen ur idéns research), och markerar underlagsomgången klar som 237:s
--        kvitto gör (omgang, behovs av, hindret och frågan om
--        hindret borta, händelsen projektunderlag), och begär analysen (zeus_projektanalys_begar). Bara när kön
--        behöver en omgång (behovs eller omgång 0), ingen lease gäller och projektet saknar annat underlag; annars
--        ingenting (idempotent).
--   3. zeus_projektforstaelse_svep (237): efter inskrivningen och före frågan om ägarfil körs zeus_ide_omgang_352 för
--      varje aktivt projekt med en godkänd idé som behöver en omgång. Resten av svepet är oförändrat.
--   4. zeus_underlag_finns (350): sant också när zeus_ide_last_352 gäller. Svepets fråga om ägarfil och
--      zeus_nasta_plan_hinder (332/343) ser då underlaget utan att ändras. Molnets två läsare kräver behovs, och då
--      är idégrenen falsk: provisioneringen startas aldrig för ett projekt som bara har sin idé. Sandlådan förblir
--      undantagen (350:s yttre villkor och zeus_ide_kalla_352).
--   5. zeus_pastaende_kontroll (237): nuläget och syftet får beläggas med utdraget ide/kort (projektets eget godkända
--      material), som med repo och agarfil, men inte med ide/efterfragan (webbcitat om omvärlden). Citaten prövas
--      ordagrant som förut. Ägarens avsikt (265) beläggs
--      fortfarande bara med ägarfil, README eller docs/DECISIONS/; ur idékortet blir den "okänt – fråga ägaren".
--   6. zeus_selftest_rokprov_baslinje_350: samma källa med zeus_underlag_finns nya md5 (källvakten i del 1).
--   7. zeus_selftest_projektimport_237 (265:s omslag kring 237:s prov): sätter också zeus.fore352_prov, så att 237:s
--      prov (ett idéprojekt i det delade repot utan filer ska få frågan om ägarfil) prövar världen före 352, som
--      omslaget redan gör för 265 med zeus.fore265_prov. Flaggan är transaktionslokal och gör bara zeus_ide_kalla_352
--      falsk; 352:s eget självtest prövar den nya vägen och att hindret står kvar utan godkänd idé.
-- Inte ändrat: zeus_nasta_plan_hinder (343:s självtest vaktar dess md5), zeus_projektanalys_begar (332; utdraget
-- ordnas som "övrigt" efter agarfil, repo och commits och visas som === IDE: ide/kort), molnets funktioner och 332:s
-- källvakt (den körs bara vid 332:s installation och nämner ingen av funktionerna här).
--
-- Ersätter (md5 av pg_get_functiondef i en PG16-kedja i driftens ordning; Claude läser driftens md5 med SELECT före
-- drift-ja, och kontrollen överst stoppar vid en annan källa):
--   zeus_underlag_finns(uuid)                                 9a028b475d60d6ccd76f2484a1afbdce -> 263888e91b79882f31ae2e6b8ef305e5
--   zeus_projektforstaelse_svep()                             cf3177db3e71e975786e2ea5a8323177 -> 21731b55c139fcb815dc4143358c3437
--   zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)  49ed4c99b568384c0b15f811742a11a1 -> 8f2bb4a62454a6f0a43f7fe7135b641f
--   zeus_selftest_rokprov_baslinje_350()                      6f4118222b499b7cf480a2d58f10d088 -> 1e33dab9da2456ba46f74f1e0539fc85
--   zeus_selftest_projektimport_237()                         9107706a439f9c1c76cec4118e69cd69 -> 3ec066a5f5d2dbfe8522cd109f722c6d
--   zeus_projekt_utdrag_kalla_check: kalla in (repo, struktur, commits, agarfil) -> samma och ide
-- Nya: zeus_ide_kalla_352(uuid) 334e7e2236eb2f0e5c2471245021b0da, zeus_ide_varde_352(jsonb) 9932ad962490d2e8fd2bc1f519403f16, zeus_ide_text_352(uuid) 6cce12ccc9c711761b1694d143a8fa1f,
-- zeus_ide_last_352(uuid) 23fb9385a9fbd3fc194b070d4caeed22, zeus_ide_omgang_352(uuid) d4444e8d42e63c2af9b50a46d707c878, zeus_selftest_underlag_ide_352() 1443d3ed3f2be29b27e20d5b2d407af3.
-- Kräver: 350:s zeus_rokprov_utan_baslinje_350 (e0e4f6bbac21da0d42682610c01b61b3).
-- Ägare, ACL ({postgres=X/postgres}), security definer, volatilitet och search_path för de ersatta är oförändrade
-- (create or replace behåller dem; revoke-satserna är originalens). Inga rader, triggrar, inställningar eller cron-jobb
-- ändras vid installationen; första svepet efter driften (minut 41) skriver idéns omgång för de projekt som väntar.
-- Självtest: zeus_selftest_underlag_ide_352() (7 delar, rullas tillbaka, egna fixturprojekt).
-- Prov: tests/db/underlag_ide_352.sh (i tests/db/selftest.sh) och tests/test_migration_352.py.
-- Återställning: supabase/rollback/352_underlag_godkand_ide.sql (de fem källorna ordagrant, kontrollen som förut,
-- hjälparna och självtestet bort; utdrag med källan ide står kvar som historik, och då läggs kontrollen not valid).
-- Driftordning: kräver 237, 332 och 350 (i drift). Advisors väntas oförändrade (ingen ny tabell, inga nya rättigheter
-- för API-rollerna; prognos).
-- Kör: select * from zeus_selftest_underlag_ide_352();

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla352$
declare
  r record;
  v text;
begin
  if to_regclass('public.zeus_projekt_utdrag') is null or to_regclass('public.zeus_projekt_underlag_ko') is null
     or to_regclass('public.zeus_ideer') is null or to_regclass('public.zeus_projektmandat') is null
     or to_regprocedure('public.zeus_projektanalys_begar(uuid,text)') is null or to_regprocedure('public.zeus_text_ren(text)') is null then
    raise exception 'zeus_spärr: 352 kräver 073, 118, 237 och 332; ingenting ändrat';
  end if;
  if md5(pg_get_functiondef(to_regprocedure('public.zeus_rokprov_utan_baslinje_350(uuid)'))) is distinct from 'e0e4f6bbac21da0d42682610c01b61b3' then
    raise exception 'zeus_spärr: 352 kräver 350:s zeus_rokprov_utan_baslinje_350; ingenting ändrat';
  end if;
  for r in select * from (values
      ('public.zeus_underlag_finns(uuid)', '9a028b475d60d6ccd76f2484a1afbdce', '263888e91b79882f31ae2e6b8ef305e5', true, 's'),
      ('public.zeus_projektforstaelse_svep()', 'cf3177db3e71e975786e2ea5a8323177', '21731b55c139fcb815dc4143358c3437', true, 'v'),
      ('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)', '49ed4c99b568384c0b15f811742a11a1', '8f2bb4a62454a6f0a43f7fe7135b641f', true, 's'),
      ('public.zeus_selftest_rokprov_baslinje_350()', '6f4118222b499b7cf480a2d58f10d088', '1e33dab9da2456ba46f74f1e0539fc85', false, 'v'),
      ('public.zeus_selftest_projektimport_237()', '9107706a439f9c1c76cec4118e69cd69', '3ec066a5f5d2dbfe8522cd109f722c6d', true, 'v')) x(fn, fore, efter, secdef, vol) loop
    if to_regprocedure(r.fn) is null then
      raise exception 'zeus_spärr: 352: % saknas; ingenting ändrat', r.fn;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 352: okänd källa för % (md5 %); ingenting ändrat', r.fn, v;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef = r.secdef
                     and p.provolatile = r.vol and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 352: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_ide_kalla_352(uuid)', '334e7e2236eb2f0e5c2471245021b0da'),
      ('public.zeus_ide_varde_352(jsonb)', '9932ad962490d2e8fd2bc1f519403f16'),
      ('public.zeus_ide_text_352(uuid)', '6cce12ccc9c711761b1694d143a8fa1f'),
      ('public.zeus_ide_last_352(uuid)', '23fb9385a9fbd3fc194b070d4caeed22'),
      ('public.zeus_ide_omgang_352(uuid)', 'd4444e8d42e63c2af9b50a46d707c878'),
      ('public.zeus_selftest_underlag_ide_352()', '1443d3ed3f2be29b27e20d5b2d407af3')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 352: okänd källa för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  -- Kontrollen på källan: före (237), efter 352:s återställning med idéutdrag kvar (not valid) eller redan 352:s.
  if (select pg_get_constraintdef(c.oid) from pg_constraint c
       where c.conrelid = 'public.zeus_projekt_utdrag'::regclass and c.conname = 'zeus_projekt_utdrag_kalla_check')
     not in ('CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text])))',
             'CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text]))) NOT VALID',
             'CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text, ''ide''::text])))')
     or (select count(*) from pg_constraint c where c.conrelid = 'public.zeus_projekt_utdrag'::regclass and c.contype = 'c'
           and pg_get_constraintdef(c.oid) like '%kalla%') <> 1 then
    raise exception 'zeus_spärr: 352: okänd kontroll på zeus_projekt_utdrag.kalla; ingenting ändrat';
  end if;
end $kalla352$;

-- ================================================================ 2. källan ide i utdragen
alter table public.zeus_projekt_utdrag drop constraint zeus_projekt_utdrag_kalla_check,
  add constraint zeus_projekt_utdrag_kalla_check check (kalla in ('repo', 'struktur', 'commits', 'agarfil', 'ide'));

-- ================================================================ 3. hjälparna (nya)
-- Projektets godkända idé, för ett projekt som Zeus läser underlag för. Importens idérad är en platshållare för repot
-- (237) och räknas inte; sandlådan (350), Zeus egen cell och ett importerat repo räknas aldrig. Ett eget repo som inte
-- är klart (provisioneringen pågår eller är blockerad) väntar på repot som före 352.
create or replace function public.zeus_ide_kalla_352(p uuid)
returns uuid language sql stable set search_path = public as $$
  select i.id
    from zeus_projektmandat m join zeus_ideer i on i.id = m.ide_id
   where m.project_id = p and i.status = 'godkand' and i.kalla <> 'import' and coalesce(i.project_id, p) = p
     and not zeus_rokprov_utan_baslinje_350(p)
     -- 237:s självtest prövar världen före 352 (zeus.fore352_prov, transaktionslokal, som 265:s zeus.fore265_prov).
     and coalesce(current_setting('zeus.fore352_prov', true), '') <> '1'
     and not exists (select 1 from zeus_projekt_infra x where x.project_id = p and (x.sjalv or x.importerad or x.status <> 'klar'))
$$;
revoke all on function public.zeus_ide_kalla_352(uuid) from public, anon, authenticated, service_role;

-- Ett fält i idékortet som läsbar text: text som den är, listor med semikolon, objekt som nyckel: värde.
create or replace function public.zeus_ide_varde_352(v jsonb)
returns text language plpgsql immutable set search_path = public as $$
begin
  case jsonb_typeof(v)
    when 'string' then
      return v #>> '{}';
    when 'array' then
      return (select string_agg(zeus_ide_varde_352(e), '; ' order by o)
                from jsonb_array_elements(v) with ordinality x(e, o) where jsonb_typeof(e) <> 'null');
    when 'object' then
      return (select string_agg(k || ': ' || zeus_ide_varde_352(e), '; ' order by k)
                from jsonb_each(v) x(k, e) where jsonb_typeof(e) <> 'null');
    when 'null' then
      return null;
    else
      return v::text;
  end case;
end $$;
revoke all on function public.zeus_ide_varde_352(jsonb) from public, anon, authenticated, service_role;

-- Idékortet och de låsta acceptanskriterierna som utdraget ide/kort (null utan godkänd idé). Titeln, kriterierna och
-- designreferensen står först (högst cirka 4 000 tecken enligt 073 och 118), kortets fält sist: kapas texten vid 12 000
-- tecken försvinner bara slutet av kortet, aldrig kriterierna. Efterfrågan (webbcitat ur idéns research) och
-- GitHub-delen står inte här utan i utdraget ide/efterfragan (zeus_ide_omgang_352): de beskriver omvärlden och får inte
-- belägga projektets nuläge eller syfte (zeus_pastaende_kontroll).
create or replace function public.zeus_ide_text_352(p uuid)
returns text language plpgsql stable set search_path = public as $$
declare
  i zeus_ideer;
  m zeus_projektmandat;
  rad record;
  t text;
  v text;
  nr int := 0;
begin
  select * into i from zeus_ideer where id = zeus_ide_kalla_352(p);
  if i.id is null then
    return null;
  end if;
  select * into m from zeus_projektmandat where project_id = p;
  t := 'Projektets godkända idé (idékortet, godkänt av ägaren '
       || coalesce(to_char(m.godkand_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD'), 'okänt datum')
       || case when i.updated_at > m.godkand_at
               then ', senast ändrat ' || to_char(i.updated_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD') else '' end
       || E'). Projektet har inget läsbart repo och inga ägarfiler; det här är dess underlag.\n'
       || 'Titel: ' || coalesce(i.titel, '') || E'\n';
  if jsonb_typeof(m.acceptanskriterier) = 'array' and jsonb_array_length(m.acceptanskriterier) > 0 then
    t := t || E'Acceptanskriterier (låsta av ägaren när idén godkändes):\n';
    for v in select coalesce(e #>> '{}', '') from jsonb_array_elements(m.acceptanskriterier) with ordinality x(e, o) order by o loop
      nr := nr + 1;
      t := t || nr || '. ' || v || E'\n';
    end loop;
  else
    t := t || E'Acceptanskriterier: inga låsta i mandatet.\n';
  end if;
  if m.designreferens is not null then
    t := t || 'Designreferens: ' || m.designreferens || E'\n';
  end if;
  t := t || E'Idékortet:\n';
  for rad in select x.k, x.v, coalesce(l.etikett, x.k) as etikett, coalesce(l.o, 100) as o
               from jsonb_each(i.kort) x(k, v)
               left join (values ('sammanfattning', 'Sammanfattning', 1), ('problem', 'Problem', 2), ('losning', 'Lösning', 3),
                                 ('malgrupp', 'Målgrupp', 4), ('intaktsmodell', 'Intäktsmodell', 5),
                                 ('konkurrenter', 'Konkurrenter', 6), ('kostnad', 'Kostnad', 7), ('risker', 'Risker', 8),
                                 ('stoppvillkor', 'Stoppvillkor', 9), ('anvandning', 'Användning', 10),
                                 ('intern_formaga', 'Intern förmåga', 11)) l(k, etikett, o) on l.k = x.k
              where x.k not in ('efterfragan', 'github')
              order by 4, 1 loop
    v := left(btrim(coalesce(zeus_ide_varde_352(rad.v), '')), 3000);
    if v <> '' then
      t := t || rad.etikett || ': ' || v || E'\n';
    end if;
  end loop;
  return zeus_text_ren(t);
end $$;
revoke all on function public.zeus_ide_text_352(uuid) from public, anon, authenticated, service_role;

-- Idéns omgång är läst: kön har en klar omgång med utdraget ide och ingen ny begäran väntar.
create or replace function public.zeus_ide_last_352(p uuid)
returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from zeus_projekt_underlag_ko k
                  where k.project_id = p and not k.behovs and k.pagaende_omgang is null and k.omgang >= 1
                    and exists (select 1 from zeus_projekt_utdrag u
                                 where u.project_id = p and u.omgang = k.omgang and u.kalla = 'ide' and u.last))
     and zeus_ide_kalla_352(p) is not null
$$;
revoke all on function public.zeus_ide_last_352(uuid) from public, anon, authenticated, service_role;

-- En omgång ur den godkända idén, som 237:s kvitto (zeus_projekt_underlag_klar) avslutar en omgång ur molnet.
-- Returnerar omgången, eller null när inget behövs (idempotent). Anropas av svepet.
create or replace function public.zeus_ide_omgang_352(p uuid)
returns int language plpgsql set search_path = public as $$
declare
  k zeus_projekt_underlag_ko;
  v_ide uuid;
  v_text text;
  v_eft text;
  v_avk boolean := false;
  v_omg int;
begin
  if p is null or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return null;
  end if;
  v_ide := zeus_ide_kalla_352(p);
  if v_ide is null
     or not exists (select 1 from board_projects b where b.id = p and b.status = 'aktiv')
     or not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p) then
    return null;
  end if;
  select * into k from zeus_projekt_underlag_ko where project_id = p for update skip locked;
  -- Bara när kön behöver en omgång, ingen insamling pågår och projektet saknar annat underlag (repo eller ägarfil).
  if not found or not (k.behovs or k.omgang < 1)
     or (k.lease_until is not null and k.lease_until > clock_timestamp())
     or zeus_underlag_finns(p) then
    return null;
  end if;
  v_text := zeus_ide_text_352(p);
  if length(btrim(coalesce(v_text, ''))) = 0 then
    return null;
  end if;
  if length(v_text) > 12000 then
    v_text := left(v_text, 12000);
    v_avk := true;
  end if;
  -- Efterfrågan och GitHub-delen ur idéns research: ett eget utdrag (ide/efterfragan), som inte belägger nuläget.
  select zeus_text_ren(E'Efterfrågan ur idéns research (webbkällor om omvärlden, inte projektets nuläge):\n'
           || coalesce((select string_agg('- ' || zeus_ide_varde_352(e), E'\n' order by o)
                          from jsonb_array_elements(case when jsonb_typeof(d.kort -> 'efterfragan') = 'array'
                                                         then d.kort -> 'efterfragan' else '[]'::jsonb end) with ordinality x(e, o)
                         where jsonb_typeof(e) <> 'null') || E'\n', '')
           || coalesce('GitHub: ' || zeus_ide_varde_352(d.kort -> 'github') || E'\n', ''))
    into v_eft
    from zeus_ideer d where d.id = v_ide and (d.kort ? 'efterfragan' or d.kort ? 'github');
  v_omg := greatest(coalesce((select max(u.omgang) from zeus_projekt_utdrag u where u.project_id = p), 0),
                    k.omgang, coalesce(k.pagaende_omgang, 0)) + 1;
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, del, sha, text, last, avkortad)
  values (p, v_omg, 'ide', 'ide/kort', 1, encode(sha256(convert_to(v_text, 'UTF8')), 'hex'), v_text, true, v_avk);
  if v_eft is not null then
    insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, del, sha, text, last, avkortad)
    values (p, v_omg, 'ide', 'ide/efterfragan', 1, encode(sha256(convert_to(left(v_eft, 12000), 'UTF8')), 'hex'), left(v_eft, 12000),
            true, length(v_eft) > 12000);
  end if;
  update zeus_projekt_underlag_ko
     set omgang = v_omg, pagaende_omgang = null, behovs = false, tagen_begaran = null, lease = null, lease_until = null,
         code = null, hinder = null, hinder_fragat = null, hinder_nekat = null, uppdaterad_at = now()
   where project_id = p;
  perform set_config('zeus.forstaelse_fn', '', true);
  update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Underlaget är projektets godkända idé; hindret är borta.'
   where project_id = p and bunt = 'projekt_las_hinder' and status = 'vantar';
  insert into agent_events (event_type, data)
  values ('projektunderlag', jsonb_build_object('project_id', p, 'status', 'klar', 'code', null, 'omgang', v_omg,
                                                'hinder', null, 'djup', k.djup, 'kalla', 'ide', 'ide_id', v_ide));
  perform zeus_projektanalys_begar(p, null);
  return v_omg;
end $$;
revoke all on function public.zeus_ide_omgang_352(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. zeus_underlag_finns (350 med idégrenen)
-- md5 9a028b475d60d6ccd76f2484a1afbdce -> 263888e91b79882f31ae2e6b8ef305e5.
CREATE OR REPLACE FUNCTION public.zeus_underlag_finns(p uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- 350: rökprovets sandlåda (343) läses aldrig för en baslinje.
  select not zeus_rokprov_utan_baslinje_350(p) and (
         exists (select 1 from zeus_projekt_infra i where i.project_id = p and (i.importerad or zeus_underlag_repo_last(i)))
      or exists (select 1 from zeus_projektfiler f where f.project_id = p and f.anvand_i_ai and not f.radering_begard)
      -- 352: den godkända idéns omgång är läst (molnets läsare kräver behovs, och då är grenen falsk).
      or zeus_ide_last_352(p))
$function$;
revoke all on function public.zeus_underlag_finns(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 5. zeus_projektforstaelse_svep (237 med idéns omgång)
-- md5 cf3177db3e71e975786e2ea5a8323177 -> 21731b55c139fcb815dc4143358c3437.
CREATE OR REPLACE FUNCTION public.zeus_projektforstaelse_svep()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  n int := 0;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for r in select b.id from board_projects b
            where b.status = 'aktiv' and not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = b.id)
              and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.id and i.sjalv) loop
    if zeus_forstaelse_skriv_in(r.id, 'svep') then n := n + 1; end if;
  end loop;
  -- 352: ett projekt med en godkänd idé men utan läsbart repo och utan ägarfiler får idékortet och de låsta
  -- acceptanskriterierna som underlag (en omgång med utdraget ide/kort), och analysen begärs utan molnet.
  for r in select k.project_id from zeus_projekt_underlag_ko k join board_projects b on b.id = k.project_id
            where b.status = 'aktiv' and (k.behovs or k.omgang < 1) and zeus_ide_kalla_352(k.project_id) is not null loop
    if zeus_ide_omgang_352(r.project_id) is not null then n := n + 1; end if;
  end loop;
  for r in select k.project_id from zeus_projekt_underlag_ko k join board_projects b on b.id = k.project_id
            where b.status = 'aktiv' and k.omgang >= 1
              and not exists (select 1 from zeus_projektanalys a where a.project_id = k.project_id and a.omgang = k.omgang)
              and not exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || k.project_id || '] omgång ' || k.omgang || ' %') loop
    if zeus_projektanalys_begar(r.project_id, null) is not null then n := n + 1; end if;
  end loop;
  for r in select a.id from zeus_projektanalys a where a.status = 'vantar_svar' and a.agarbeslut_id is null loop
    if zeus_baslinje_fraga(r.id) is not null then n := n + 1; end if;
  end loop;
  -- Ett projekt utan läsbart repo och utan ägarfiler (till exempel ett idéprojekt före sitt repo) får EN fråga med
  -- åtgärden: ladda upp en fil eller koppla ett repo (granskningen av b76f6256). Samma hinder efter Nej frågas inte igen.
  -- En rapport som väntar på ägarens Proceed eller Adjust är undantaget, som i zeus_nasta_plan_hinder: då har ägaren
  -- redan frågan om baslinjen och får ingen andra fråga om samma projekt (granskningen av 7fc844fa).
  for r in select f.project_id from zeus_projekt_forstaelse f join board_projects b on b.id = f.project_id
            where b.status = 'aktiv' and not zeus_projekt_baslinje_godkand(f.project_id) and not zeus_underlag_finns(f.project_id)
              and not exists (select 1 from zeus_projektanalys a where a.project_id = f.project_id and a.status = 'vantar_svar') loop
    if zeus_import_hinder_fraga(r.project_id, 'underlag', 'configuration',
         'projektet har varken ett läsbart repo eller ägarfiler', 'ladda_upp_fil') is not null then
      n := n + 1;
    end if;
  end loop;
  return n;
end $function$;
revoke all on function public.zeus_projektforstaelse_svep() from public, anon, authenticated, service_role;

-- ================================================================ 6. zeus_pastaende_kontroll (237 med källan ide)
-- md5 49ed4c99b568384c0b15f811742a11a1 -> 8f2bb4a62454a6f0a43f7fe7135b641f.
CREATE OR REPLACE FUNCTION public.zeus_pastaende_kontroll(p uuid, p_omgang integer, p_falt text, x jsonb, p_kraver_kalla boolean)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  k jsonb;
  c text;
  n int := 0;
begin
  if jsonb_typeof(x) <> 'object' or length(zeus_citat_norm(x ->> 'text')) not between 3 and 600 then
    raise exception 'zeus_spärr: % har ett påstående utan text (3–600 tecken)', p_falt;
  end if;
  if x ? 'kallor' and jsonb_typeof(x -> 'kallor') <> 'array' then
    raise exception 'zeus_spärr: % har källor som inte är en lista', p_falt;
  end if;
  if p_kraver_kalla and coalesce(jsonb_array_length(x -> 'kallor'), 0) = 0 then
    raise exception 'zeus_spärr: påståendet "%" i % saknar filcitat', left(x ->> 'text', 80), p_falt;
  end if;
  for k in select value from jsonb_array_elements(coalesce(x -> 'kallor', '[]'::jsonb)) loop
    -- Minst 20 tecken, så att ett citat inte kan vara ett vanligt ord som finns i nästan varje fil. Längden prövas på
    -- det normaliserade citatet, det som jämförs: 20 tabbar blir tomma och skulle annars stå i varje utdrag.
    c := zeus_citat_norm(k ->> 'citat');
    if length(c) not between 20 and 300 or length(coalesce(k ->> 'sokvag', '')) not between 1 and 300 then
      raise exception 'zeus_spärr: ett citat i % saknar sökväg eller text (20–300 tecken)', p_falt;
    end if;
    -- Nuläget och syftet beläggs med projektets egna filer, inte med filstrukturen eller commitmeddelandena.
    -- 352: den godkända idéns kort (ide/kort) är projektets eget material, som repo och agarfil; efterfrågan inte.
    if not exists (select 1 from zeus_projekt_utdrag u
                    where u.project_id = p and u.omgang = p_omgang and u.sokvag = k ->> 'sokvag' and u.last
                      and (u.kalla in ('repo', 'agarfil') or (u.kalla = 'ide' and u.sokvag = 'ide/kort') or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))
                      and strpos(zeus_citat_norm(u.text), c) > 0) then
      raise exception 'zeus_spärr: citatet "%" står inte i %', left(k ->> 'citat', 80), left(k ->> 'sokvag', 120);
    end if;
    n := n + 1;
  end loop;
  return n;
end $function$;
revoke all on function public.zeus_pastaende_kontroll(uuid, integer, text, jsonb, boolean) from public, anon, authenticated, service_role;

-- ================================================================ 7. zeus_selftest_rokprov_baslinje_350 (350 med finns nya md5)
-- md5 6f4118222b499b7cf480a2d58f10d088 -> 1e33dab9da2456ba46f74f1e0539fc85. Bara källvakten i del 1 ändras.
CREATE OR REPLACE FUNCTION public.zeus_selftest_rokprov_baslinje_350()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  rubriker text[] := array[
    '1. källorna och rättigheterna: de tre grindarna har 350:s källa och originalens rättigheter, ingen API-roll kör undantaget eller självtestet',
    '2. sandlådan i baslinjen utan Proceed: drivaren lägger planen och ordern (steg order), provisioneringen och molnets grindar släpper den, inget underlag läses',
    '3. ett vanligt projekt i baslinjen utan Proceed nekas som förut: ingen plan (spärren), ingen order, ingen provisionering',
    '4. bindningen: undantaget gäller inte ett importerat repo, Zeus egen cell, ett API-anrop, ett projekt utan pekare eller null',
    '5. den riktiga sandlådan: undantaget gäller den utanför API:t när den varken är Zeus egen cell eller ett importerat repo'];
  m text[] := array[null, null, null, null, null];
  rulla constant text := 'zeus_selftest_rollback';
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  sand constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  t_in timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours';
  v_natt date := (now() at time zone 'UTC')::date;
  sparr constant text := 'zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje';
  delar jsonb := jsonb_build_array(jsonb_build_object(
    'nr', 1, 'titel', 'Självtest 350', 'mal', 'Självtest 350: en markör i index.html och ett test som kräver den.',
    'klart_nar', jsonb_build_array('npm test är grönt'), 'sokvagar', jsonb_build_array('index.html', 'tests/rokprov.test.js'),
    'uppskattad_sek', 15, 'klass', 'koda-liten', 'beror_pa', '[]'::jsonb));
  pid uuid; pid2 uuid; zid uuid; ide uuid; plan uuid; o1 uuid;
  r jsonb; r2 jsonb;
  rad record;
  fn text;
  del int;
begin
  -- 1 (bara katalogen)
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_projekt_baslinje_godkand(uuid)'))
       is distinct from 'b77e3a542ee5f873c65a23f15f044f38'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_byggplan_baslinje_guard()'))
       is distinct from '98d4fb8335d95fd4316bf92e0ee960ec'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_underlag_finns(uuid)'))
       is distinct from '263888e91b79882f31ae2e6b8ef305e5'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_rokprov_utan_baslinje_350(uuid)'))
       is distinct from 'e0e4f6bbac21da0d42682610c01b61b3' then
    m[1] := 'en av grindarna eller undantaget har en annan källa än 350:s';
  else
    foreach fn in array array['public.zeus_projekt_baslinje_godkand(uuid)', 'public.zeus_byggplan_baslinje_guard()',
                              'public.zeus_underlag_finns(uuid)', 'public.zeus_rokprov_utan_baslinje_350(uuid)',
                              'public.zeus_selftest_rokprov_baslinje_350()'] loop
      if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(fn)
                       and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                       and p.proconfig = array['search_path=public']
                       and p.prosecdef = (fn not in ('public.zeus_rokprov_utan_baslinje_350(uuid)', 'public.zeus_selftest_rokprov_baslinje_350()')))
         or has_function_privilege('anon', fn, 'execute') or has_function_privilege('authenticated', fn, 'execute')
         or has_function_privilege('service_role', fn, 'execute') then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har andra rättigheter än väntat';
      end if;
    end loop;
  end if;

  -- 2-4: egna fixturprojekt, i ett block som rullas tillbaka.
  begin
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
    update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 350', 'Fixtur för självtest 350. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 350.', 'selftest-rokprov-350')
    returning id into pid;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 350 vanligt', 'Fixtur för självtest 350. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 350.', 'selftest-vanligt-350')
    returning id into pid2;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 350', '{"sammanfattning":"Fixtur för självtest 350."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 350.', 'import');
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 350 vanligt', '{"sammanfattning":"Fixtur för självtest 350."}'::jsonb, 'tobias', 'godkand', pid2)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid2, ide, 600, 0, 0, '{}', 'Fixtur för självtest 350.', 'import');
    -- Det vanliga projektet får en föreslagen plan innan det skrivs in, som ett projekt som fanns när baslinjen kom.
    r := zeus_byggplan_foresla(pid2, delar, 'Självtest 350: en plan för ett vanligt projekt.', null);
    -- Båda skrivs in i baslinjen som 237:s timsvep gör, utan rapport och utan målprofil (inget Proceed).
    perform zeus_forstaelse_skriv_in(pid, 'svep');
    perform zeus_forstaelse_skriv_in(pid2, 'svep');
    perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
    if zeus_rokprov_projekt() is distinct from pid
       or not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = pid)
       or exists (select 1 from zeus_malprofil x where x.project_id in (pid, pid2)) then
      raise exception 'fixturen är inte sandlådan i baslinjen utan Proceed';
    end if;

    -- 2
    begin
      if not zeus_rokprov_utan_baslinje_350(pid) or not zeus_projekt_baslinje_godkand(pid) or zeus_underlag_finns(pid) then
        m[2] := 'undantaget gäller inte sandlådan (undantag ' || zeus_rokprov_utan_baslinje_350(pid)::text || ', godkänd '
                || zeus_projekt_baslinje_godkand(pid)::text || ', underlag ' || zeus_underlag_finns(pid)::text || ')';
      else
        r2 := zeus_rokprov_starta(t_in);
        select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
        plan := (r2 ->> 'plan')::uuid; o1 := (r2 ->> 'order')::uuid;
        if r2 ? 'hinder' or plan is null or o1 is null or rad.steg is distinct from 'order' or rad.hinder is not null then
          m[2] := 'drivaren gav ' || r2::text || ' och raden ' || coalesce(to_jsonb(rad)::text, 'saknas');
        elsif not exists (select 1 from zeus_byggorder o where o.id = o1 and o.plan_id = plan and o.project_id = pid and o.status = 'planerad') then
          m[2] := 'ordern lades inte för planen';
        elsif exists (select 1 from agent_events e where e.event_type = 'byggorder_vantar_baslinje' and e.data ->> 'project_id' = pid::text) then
          m[2] := 'byggorderns grind väntade på baslinjen';
        elsif not exists (select 1 from zeus_projekt_infra x where x.project_id = pid and x.repo = 'zeus-projekt/selftest-rokprov-350'
                            and not x.sjalv and not x.importerad)
              or not zeus_startklar_332(pid) or not zeus_projekt_bygg_tillatet(pid) then
          m[2] := 'provisioneringen släpper inte sandlådan';
        else
          -- Efter provisioneringen: repot finns, men underlaget läses ändå inte (ingen analys, ingen ägarfråga).
          update zeus_projekt_infra set status = 'klar' where project_id = pid;
          if zeus_underlag_finns(pid) then
            m[2] := 'sandlådans nya repo blir underlag för en baslinje';
          end if;
        end if;
      end if;
    exception when others then
      m[2] := coalesce(m[2], 'delen föll: ' || sqlerrm);
    end;

    -- 3
    begin
      if zeus_rokprov_utan_baslinje_350(pid2) or zeus_projekt_baslinje_godkand(pid2) or zeus_startklar_332(pid2) then
        m[3] := 'det vanliga projektet räknas som godkänt';
      else
        begin
          r2 := zeus_byggplan_foresla(pid2, delar, 'Självtest 350: en ny plan utan Proceed.', null);
          m[3] := 'en plan föreslogs utan Proceed';
        exception when others then
          if sqlerrm <> sparr then
            m[3] := 'planen nekades av annat skäl: ' || sqlerrm;
          end if;
        end;
        if m[3] is null then
          r2 := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
          if r2 ->> 'forsta_order' is not null or exists (select 1 from zeus_byggorder o where o.project_id = pid2) then
            m[3] := 'en order lades utan Proceed: ' || r2::text;
          elsif not exists (select 1 from agent_events e where e.event_type = 'byggorder_vantar_baslinje' and e.data ->> 'project_id' = pid2::text) then
            m[3] := 'ordern väntade inte synligt på baslinjen';
          elsif zeus_startklar_332(pid2) then
            m[3] := 'provisioneringen släpper projektet utan Proceed';
          end if;
        end if;
      end if;
    exception when others then
      m[3] := coalesce(m[3], 'delen föll: ' || sqlerrm);
    end;

    -- 4
    begin
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      if zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid) then
        m[4] := 'undantaget gäller via API:t';
      end if;
      perform set_config('request.jwt.claims', agare, true);
      if m[4] is null and zeus_rokprov_utan_baslinje_350(pid) then
        m[4] := 'undantaget gäller i ägarens session';
      end if;
      perform set_config('request.jwt.claims', '', true);
      if m[4] is null and zeus_rokprov_utan_baslinje_350(null) then
        m[4] := 'undantaget gäller null';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', '', true);
      if m[4] is null and (zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid)) then
        m[4] := 'undantaget gäller ett projekt som inte är sandlådan';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
      update zeus_projekt_infra set importerad = true where project_id = pid;
      if m[4] is null and (zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid)) then
        m[4] := 'undantaget gäller ett importerat repo';
      end if;
      update zeus_projekt_infra set importerad = false where project_id = pid;
      if m[4] is null and not zeus_rokprov_utan_baslinje_350(pid) then
        m[4] := 'undantaget kom inte tillbaka för sandlådan';
      end if;
      -- Zeus egen cell (bara project-zeus kan vara den): pekas den ut som sandlåda gäller undantaget ändå inte.
      select i.project_id into zid from zeus_projekt_infra i where i.sjalv order by i.project_id limit 1;
      if zid is not null then
        perform set_config('zeus.rokprov_prov_projekt', zid::text, true);
        if m[4] is null and zeus_rokprov_projekt() = zid and zeus_rokprov_utan_baslinje_350(zid) then
          m[4] := 'undantaget gäller Zeus egen cell';
        end if;
        perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
      end if;
    exception when others then
      m[4] := coalesce(m[4], 'delen föll: ' || sqlerrm);
    end;

    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for del in 2..4 loop
        m[del] := coalesce(m[del], 'fixturen föll: ' || sqlerrm);
      end loop;
    end if;
  end;

  -- 5 (läser bara)
  begin
    perform set_config('zeus.rokprov_prov_projekt', '', true);
    perform set_config('request.jwt.claims', '', true);
    if zeus_rokprov_utan_baslinje_350(sand) is distinct from
         not exists (select 1 from zeus_projekt_infra i where i.project_id = sand and (i.sjalv or i.importerad)) then
      m[5] := 'undantaget för den riktiga sandlådan är ' || zeus_rokprov_utan_baslinje_350(sand)::text;
    elsif zeus_rokprov_utan_baslinje_350(sand) and (not zeus_projekt_baslinje_godkand(sand) or zeus_underlag_finns(sand)) then
      m[5] := 'den riktiga sandlådan väntar fortfarande på baslinjen';
    end if;
  end;

  for del in 1..5 loop
    test := rubriker[del]; ok := m[del] is null; detalj := coalesce(m[del], 'ok'); return next;
  end loop;
end $function$;
revoke all on function public.zeus_selftest_rokprov_baslinje_350() from public, anon, authenticated, service_role;

-- ================================================================ 7b. zeus_selftest_projektimport_237 (265:s omslag, också före 352)
-- md5 9107706a439f9c1c76cec4118e69cd69 -> 3ec066a5f5d2dbfe8522cd109f722c6d. 237:s prov (zeus_fore265_selftest_projektimport_237) ändras inte.
CREATE OR REPLACE FUNCTION public.zeus_selftest_projektimport_237()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform set_config('zeus.fore265_prov', '1', true);
  -- 352: 237:s prov gäller världen före idéns underlag (zeus_ide_kalla_352 är falsk under provet).
  perform set_config('zeus.fore352_prov', '1', true);
  return query select * from zeus_fore265_selftest_projektimport_237();
  perform set_config('zeus.fore265_prov', '', true);
  perform set_config('zeus.fore352_prov', '', true);
end $function$;
revoke all on function public.zeus_selftest_projektimport_237() from public, anon, authenticated, service_role;

-- ================================================================ 8. självtest
-- Kör: select * from zeus_selftest_underlag_ide_352();  Allt rullas tillbaka. Egna fixturprojekt; sandlådan pekas ut
-- med zeus.rokprov_prov_projekt (343, bara utanför API:t). Svepet körs i det återrullade blocket, som i 237:s och 263:s
-- självtester. Inget modellanrop, inget HTTP-anrop.
create or replace function public.zeus_selftest_underlag_ide_352()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  rubriker text[] := array[
    '1. källorna och rättigheterna: de ersatta har 352:s källa och originalens rättigheter, kontrollen tillåter ide, molnet kan inte skriva ide, ingen API-roll kör hjälparna',
    '2. ett nytt idéprojekt utan repo och filer: svepet skriver utdragen ide/kort (kriterierna först, sedan kortet) och ide/efterfragan, omgång 1 är klar, frågan om ägarfil blir inaktuell och analysen begärs; ett kort över 12 000 tecken kapas i kortet, aldrig i kriterierna',
    '3. citaten: nuläget och syftet beläggs ur ide/kort, inte ur ide/efterfragan; ett påhittat citat nekas',
    '4. idempotent: ett andra svep ändrar ingenting, ingen omgång när kön redan har en klar omgång eller vid nödstopp; en ny begäran ger en ny omgång ur idén, och molnet tar aldrig projektet',
    '5. ett projekt med en ägarfil är oförändrat: inget idéutdrag, molnet läser filen',
    '6. utan godkänd idé står hindret kvar: importens platshållare och en idé som inte är godkänd ger frågan om ägarfil',
    '7. bindningen: rökprovets sandlåda, ett importerat repo, ett eget repo som inte är klart, Zeus egen cell och flaggan för 237:s prov stänger idéns väg'];
  m text[] := array[null, null, null, null, null, null, null];
  rulla constant text := 'zeus_selftest_rollback';
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  kriterier constant jsonb := '["Tvättens billigaste starttid visas per timme för SE3.", "Sidan laddar på under två sekunder på mobil.", "Användaren kan välja elområde och valet sparas."]'::jsonb;
  kort constant jsonb := '{"problem": "Hushåll vet inte när på dygnet elen är billigast och tvättar när det är dyrt.", "malgrupp": "Hushåll med timpris", "risker": ["Datakällan kan ändra format", "Låg betalvilja"], "intaktsmodell": {"vem_betalar": "annonsörer", "pris": "okänt"}, "efterfragan": [{"belagg": "Tusentals användare frågar dagligen när tvätten blir billigast", "kalla": "forum", "url": "https://example.com/a"}], "github": {"repo": "https://github.com/exempel/tvattkollen", "licens": "MIT", "trend": "Appen har redan tiotusen stjärnor på GitHub"}}'::jsonb;
  lang constant text := repeat('Lång text för självtest 352. ', 100);
  pi uuid; pf uuid; pu uuid; pn uuid; ps uuid; pb uuid; pl uuid; zid uuid;
  ide uuid; q0 uuid;
  u zeus_projekt_utdrag;
  k zeus_projekt_underlag_ko;
  x int;
  fn text;
  del int;
begin
  -- 1 (bara katalogen)
  begin
    for fn, x in select * from (values
        ('public.zeus_underlag_finns(uuid)', 1), ('public.zeus_projektforstaelse_svep()', 2),
        ('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)', 3), ('public.zeus_selftest_rokprov_baslinje_350()', 4),
        ('public.zeus_ide_kalla_352(uuid)', 5), ('public.zeus_ide_varde_352(jsonb)', 6), ('public.zeus_ide_text_352(uuid)', 7),
        ('public.zeus_ide_last_352(uuid)', 8), ('public.zeus_ide_omgang_352(uuid)', 9),
        ('public.zeus_selftest_projektimport_237()', 10)) v(f, o) loop
      if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure(fn))
           is distinct from (array['263888e91b79882f31ae2e6b8ef305e5', '21731b55c139fcb815dc4143358c3437', '8f2bb4a62454a6f0a43f7fe7135b641f', '1e33dab9da2456ba46f74f1e0539fc85', '334e7e2236eb2f0e5c2471245021b0da', '9932ad962490d2e8fd2bc1f519403f16',
                                   '6cce12ccc9c711761b1694d143a8fa1f', '23fb9385a9fbd3fc194b070d4caeed22', 'd4444e8d42e63c2af9b50a46d707c878', '3ec066a5f5d2dbfe8522cd109f722c6d'])[x] then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har en annan källa än 352:s';
      end if;
      if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(fn)
                       and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                       and p.proconfig = array['search_path=public'] and p.prosecdef = (x <= 3 or x = 10))
         or has_function_privilege('anon', fn, 'execute') or has_function_privilege('authenticated', fn, 'execute')
         or has_function_privilege('service_role', fn, 'execute') then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har andra rättigheter än väntat';
      end if;
    end loop;
    if has_function_privilege('service_role', 'public.zeus_selftest_underlag_ide_352()', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_selftest_underlag_ide_352()', 'execute') then
      m[1] := coalesce(m[1] || '; ', '') || 'självtestet kan köras av en API-roll';
    end if;
    if (select pg_get_constraintdef(c.oid) from pg_constraint c
         where c.conrelid = 'zeus_projekt_utdrag'::regclass and c.conname = 'zeus_projekt_utdrag_kalla_check')
       is distinct from 'CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text, ''ide''::text])))' then
      m[1] := coalesce(m[1] || '; ', '') || 'kontrollen på utdragens källa tillåter inte ide';
    end if;
    -- Molnets skrivväg (237) godtar bara sina fyra källor: ett utdrag med källan ide kommer bara från databasen.
    if strpos(pg_get_functiondef('zeus_projekt_underlag_fil(uuid,uuid,bigint,jsonb)'::regprocedure),
              $q$coalesce(p_fil ->> 'kalla', '') not in ('repo', 'struktur', 'commits', 'agarfil')$q$) = 0 then
      m[1] := coalesce(m[1] || '; ', '') || 'molnets zeus_projekt_underlag_fil godtar andra källor än sina fyra';
    end if;
  exception when others then
    m[1] := coalesce(m[1], 'delen föll: ' || sqlerrm);
  end;

  -- 2-7: egna fixturprojekt, i ett block som rullas tillbaka.
  begin
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
    -- Platstaket (028/044) som 220: inom provets rollback får provets egna projekt plats också i en full portfölj.
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 352 idé', 'Fixtur för självtest 352. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 352.', 'selftest-ide-352')
    returning id into pi;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 352 fil', 'Fixtur för självtest 352. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 352.', 'selftest-fil-352')
    returning id into pf;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 352 import', 'Fixtur för självtest 352. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 352.', 'selftest-import-352')
    returning id into pu;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 352 ej godkänd', 'Fixtur för självtest 352. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 352.', 'selftest-ejgodkand-352')
    returning id into pn;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 352 sandlåda', 'Fixtur för självtest 352. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 352.', 'selftest-sandlada-352')
    returning id into ps;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 352 importerat', 'Fixtur för självtest 352. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 352.', 'selftest-importerat-352')
    returning id into pb;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 352 långt', 'Fixtur för självtest 352. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 352.', 'selftest-langt-352')
    returning id into pl;
    perform set_config('request.jwt.claims', '', true);
    -- En godkänd idé med mandat och låsta kriterier för idéprojektet, filprojektet, sandlådan och det importerade repot.
    foreach zid in array array[pi, pf, ps, pb] loop
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values (ws, 'Självtest 352 Tvättkollen', kort, 'tobias', 'godkand', zid)
      returning id into ide;
      insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                      kommentar, kalla, acceptanskriterier)
      values (zid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 352.', 'import', kriterier);
    end loop;
    -- Ett kort över 12 000 tecken, godkänt för tre dagar sedan och ändrat i dag (senast ändrat).
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 352 Långkollen', jsonb_build_object('sammanfattning', lang, 'problem', lang, 'losning', lang,
                                                              'malgrupp', lang, 'konkurrenter', lang), 'tobias', 'godkand', pl)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                    kommentar, kalla, acceptanskriterier, godkand_at)
    values (pl, ide, 600, 0, 0, '{}', 'Fixtur för självtest 352.', 'import', kriterier, now() - interval '3 days');
    -- Importens platshållare (237) och en idé som väntar på godkännande (inget mandat).
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 352 import', '{"problem": "Fixtur för självtest 352: importens platshållare."}'::jsonb, 'import', 'godkand', pu)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pu, ide, 600, 0, 0, '{}', 'Fixtur för självtest 352.', 'import');
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 352 ej godkänd', kort, 'tobias', 'vantar_godkannande', pn);
    perform set_config('zeus.projektfil_fn', '1', true);
    insert into zeus_projektfiler (project_id, storage_sokvag, filnamn, typ, storlek, sha256)
    values (pf, pf || '/' || gen_random_uuid() || '/beskrivning.md', 'beskrivning.md', 'md', 100, repeat('3', 64));
    perform set_config('zeus.projektfil_fn', '', true);
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad)
    values (pb, 'selftest-importerat-352', 'carneteg-prov/selftest-importerat-352', 'team_selftest352', 'vantar', false, true);
    perform set_config('zeus.rokprov_prov_projekt', ps::text, true);
    -- Läget före svepet: idéprojektet har redan frågan om ägarfil (som idéprojekten i drift).
    perform zeus_forstaelse_skriv_in(pi, 'svep');
    q0 := zeus_import_hinder_fraga(pi, 'underlag', 'configuration', 'projektet har varken ett läsbart repo eller ägarfiler', 'ladda_upp_fil');
    if q0 is null or zeus_underlag_finns(pi) or zeus_ide_kalla_352(pi) is null or zeus_rokprov_projekt() is distinct from ps then
      raise exception 'fixturen är inte ett idéprojekt som väntar på en ägarfil';
    end if;

    perform zeus_projektforstaelse_svep();

    -- 2
    begin
      select * into u from zeus_projekt_utdrag where project_id = pi and sokvag = 'ide/kort';
      select * into k from zeus_projekt_underlag_ko where project_id = pi;
      if (select count(*) from zeus_projekt_utdrag where project_id = pi) <> 2 or u.kalla is distinct from 'ide'
         or u.sokvag is distinct from 'ide/kort' or u.omgang is distinct from 1 or not u.last or u.avkortad
         or u.sha is distinct from encode(sha256(convert_to(u.text, 'UTF8')), 'hex') then
        m[2] := 'utdraget: ' || coalesce(to_jsonb(u) - 'text', '{}'::jsonb)::text;
      elsif strpos(u.text, 'Titel: Självtest 352 Tvättkollen') = 0
         or strpos(u.text, 'Problem: Hushåll vet inte när på dygnet elen är billigast och tvättar när det är dyrt.') = 0
         or strpos(u.text, 'Risker: Datakällan kan ändra format; Låg betalvilja') = 0
         or strpos(u.text, 'Intäktsmodell: pris: okänt; vem_betalar: annonsörer') = 0
         or strpos(u.text, E'Acceptanskriterier (låsta av ägaren när idén godkändes):\n1. Tvättens billigaste starttid visas per timme för SE3.\n2. Sidan laddar på under två sekunder på mobil.\n3. Användaren kan välja elområde och valet sparas.') = 0 then
        m[2] := 'utdragets text saknar kortet eller kriterierna: ' || left(u.text, 400);
      elsif strpos(u.text, 'Acceptanskriterier') > strpos(u.text, 'Problem: ') or strpos(u.text, 'senast ändrat') > 0
         or strpos(u.text, 'Tusentals användare') > 0 or strpos(u.text, 'tiotusen stjärnor') > 0 then
        m[2] := 'ide/kort har kriterierna efter kortet, ett felaktigt senast ändrat eller efterfrågan: ' || left(u.text, 400);
      elsif not exists (select 1 from zeus_projekt_utdrag e where e.project_id = pi and e.omgang = 1 and e.kalla = 'ide'
                          and e.sokvag = 'ide/efterfragan' and e.last and not e.avkortad
                          and e.sha = encode(sha256(convert_to(e.text, 'UTF8')), 'hex')
                          and strpos(e.text, 'Tusentals användare frågar dagligen när tvätten blir billigast') > 0
                          and strpos(e.text, 'GitHub: ') > 0 and strpos(e.text, 'Appen har redan tiotusen stjärnor på GitHub') > 0) then
        m[2] := 'utdraget ide/efterfragan saknas eller saknar efterfrågan och GitHub-delen';
      elsif not exists (select 1 from zeus_projekt_utdrag e where e.project_id = pl and e.omgang = 1 and e.sokvag = 'ide/kort'
                          and e.avkortad and length(e.text) = 12000
                          and strpos(e.text, E'1. Tvättens billigaste starttid visas per timme för SE3.\n2. Sidan laddar på under två sekunder på mobil.\n3. Användaren kan välja elområde och valet sparas.') > 0
                          and strpos(e.text, ', senast ändrat ' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')) > 0
                          and strpos(e.text, 'godkänt av ägaren ' || to_char((now() - interval '3 days') at time zone 'Europe/Stockholm', 'YYYY-MM-DD')) > 0)
            or length(zeus_ide_text_352(pl)) <= 12000
            or exists (select 1 from zeus_projekt_utdrag e where e.project_id = pl and e.sokvag <> 'ide/kort') then
        m[2] := 'det långa kortet: ' || coalesce((select (to_jsonb(e) - 'text')::text || ' ' || left(e.text, 300)
                                                     from zeus_projekt_utdrag e where e.project_id = pl and e.sokvag = 'ide/kort'), 'inget utdrag');
      elsif k.omgang is distinct from 1 or k.behovs or k.hinder is not null or k.hinder_fragat is not null or k.pagaende_omgang is not null then
        m[2] := 'kön: ' || (to_jsonb(k) - 'lease')::text;
      elsif not zeus_underlag_finns(pi) or not zeus_ide_last_352(pi) then
        m[2] := 'underlaget räknas inte';
      elsif (select status from zeus_agarbeslut where id = q0) is distinct from 'inaktuell'
         or exists (select 1 from zeus_agarbeslut b where b.project_id = pi and b.bunt = 'projekt_las_hinder' and b.status = 'vantar') then
        m[2] := 'frågan om ägarfil står kvar';
      elsif (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || pi || '] omgång 1 %') <> 1
         or not exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || pi || '] omgång 1 %'
                          and strpos(t.goal, '=== IDE: ide/kort (' || left(u.sha, 12) || ') ===') > 0
                          and strpos(t.goal, 'Tvättens billigaste starttid visas per timme för SE3.') > 0) then
        m[2] := 'analysen begärdes inte med utdraget';
      elsif not exists (select 1 from agent_events e where e.event_type = 'projektunderlag' and e.data ->> 'project_id' = pi::text
                          and e.data ->> 'status' = 'klar' and e.data ->> 'kalla' = 'ide' and e.data ->> 'omgang' = '1') then
        m[2] := 'underlagskvittot saknas';
      elsif coalesce(zeus_nasta_plan_hinder(pi), '') like '%behöver en ägarfil%' then
        m[2] := 'planeringen väntar fortfarande på en ägarfil: ' || zeus_nasta_plan_hinder(pi);
      end if;
    exception when others then
      m[2] := coalesce(m[2], 'delen föll: ' || sqlerrm);
    end;

    -- 3
    begin
      if zeus_pastaende_kontroll(pi, 1, 'nulage.finns', jsonb_build_object('text', 'Projektet har låsta acceptanskriterier.',
           'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/kort', 'citat', 'Sidan laddar på under två sekunder på mobil.'))), true) <> 1
         or zeus_pastaende_kontroll(pi, 1, 'primart_syfte', jsonb_build_object('text', 'Visa när elen är billigast.',
           'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/kort', 'citat', 'vet inte när på dygnet elen är billigast'))), true) <> 1 then
        m[3] := 'citaten ur ide/kort räknades fel';
      end if;
      begin
        perform zeus_pastaende_kontroll(pi, 1, 'nulage.finns', jsonb_build_object('text', 'Ett påhittat påstående.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/kort', 'citat', 'Appen har redan tiotusen betalande användare.'))), true);
        m[3] := coalesce(m[3], 'ett påhittat citat godtogs');
      exception when others then
        if sqlerrm not like 'zeus_spärr: citatet "Appen har redan tiotusen%" står inte i ide/kort' then
          m[3] := coalesce(m[3], 'det påhittade citatet nekades av annat skäl: ' || sqlerrm);
        end if;
      end;
      -- Efterfrågan (webbcitat ur idéns research) belägger inte nuläget eller syftet, men får beläggas för annat.
      foreach fn in array array['nulage.finns', 'primart_syfte'] loop
        begin
          perform zeus_pastaende_kontroll(pi, 1, fn, jsonb_build_object('text', 'Projektet har redan många användare.',
            'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/efterfragan', 'citat', 'Appen har redan tiotusen stjärnor på GitHub'))), true);
          m[3] := coalesce(m[3], 'ett citat ur efterfrågan belade ' || fn);
        exception when others then
          if sqlerrm not like 'zeus_spärr: citatet "Appen har redan tiotusen stjärnor%" står inte i ide/efterfragan' then
            m[3] := coalesce(m[3], 'citatet ur efterfrågan för ' || fn || ' nekades av annat skäl: ' || sqlerrm);
          end if;
        end;
      end loop;
      if m[3] is null and zeus_pastaende_kontroll(pi, 1, 'marknad', jsonb_build_object('text', 'Det finns efterfrågan.',
           'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/efterfragan', 'citat', 'frågar dagligen när tvätten blir billigast'))), true) <> 1 then
        m[3] := 'ett citat ur efterfrågan räknades fel för ett annat fält';
      end if;
    exception when others then
      m[3] := coalesce(m[3], 'delen föll: ' || sqlerrm);
    end;

    -- 5 (före 4, som ändrar idéprojektets kö)
    begin
      if exists (select 1 from zeus_projekt_utdrag where project_id = pf)
         or zeus_ide_omgang_352(pf) is not null
         or not (select behovs from zeus_projekt_underlag_ko where project_id = pf) or not zeus_underlag_finns(pf)
         or exists (select 1 from zeus_agarbeslut b where b.project_id = pf and b.bunt = 'projekt_las_hinder')
         or exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || pf || ']%') then
        m[5] := 'filprojektet ändrades av idéns omgång';
      end if;
    exception when others then
      m[5] := coalesce(m[5], 'delen föll: ' || sqlerrm);
    end;

    -- 6
    begin
      if zeus_ide_kalla_352(pu) is not null or zeus_ide_kalla_352(pn) is not null
         or zeus_ide_omgang_352(pu) is not null or zeus_ide_omgang_352(pn) is not null
         or exists (select 1 from zeus_projekt_utdrag where project_id in (pu, pn)) then
        m[6] := 'ett projekt utan godkänd idé fick idéns omgång';
      elsif (select count(*) from zeus_agarbeslut b where b.project_id = pu and b.bunt = 'projekt_las_hinder' and b.status = 'vantar'
               and b.rubrik like 'Underlag saknas för %') <> 1
         or (select count(*) from zeus_agarbeslut b where b.project_id = pn and b.bunt = 'projekt_las_hinder' and b.status = 'vantar'
               and b.rubrik like 'Underlag saknas för %') <> 1 then
        m[6] := 'frågan om ägarfil saknas för ett projekt utan godkänd idé';
      elsif coalesce(zeus_nasta_plan_hinder(pu), '') not like 'vantar: projektets baslinje behöver en ägarfil%' then
        m[6] := 'planeringens hinder: ' || coalesce(zeus_nasta_plan_hinder(pu), 'inget');
      end if;
    exception when others then
      m[6] := coalesce(m[6], 'delen föll: ' || sqlerrm);
    end;

    -- 7
    begin
      if zeus_ide_kalla_352(ps) is not null or zeus_ide_omgang_352(ps) is not null or zeus_underlag_finns(ps)
         or exists (select 1 from zeus_projekt_utdrag where project_id = ps) then
        m[7] := 'rökprovets sandlåda fick idéns omgång';
      elsif zeus_ide_kalla_352(pb) is not null or zeus_ide_omgang_352(pb) is not null
            or exists (select 1 from zeus_projekt_utdrag where project_id = pb) then
        m[7] := 'ett importerat repo fick idéns omgång';
      end if;
      -- Ett eget repo som inte är klart väntar på repot (som före 352); när det är klart gäller idén igen (repot läses
      -- då i stället om det är giltigt, zeus_underlag_finns).
      update zeus_projekt_infra set importerad = false where project_id = pb;
      if m[7] is null and (zeus_ide_kalla_352(pb) is not null or zeus_ide_omgang_352(pb) is not null) then
        m[7] := 'ett eget repo som inte är klart fick idéns omgång';
      end if;
      update zeus_projekt_infra set status = 'klar' where project_id = pb;
      if m[7] is null and zeus_ide_kalla_352(pb) is null then
        m[7] := 'ett klart eget repo stänger idéns väg';
      end if;
      update zeus_projekt_infra set status = 'vantar', importerad = true where project_id = pb;
      -- Utan pekaren är fixturen ett vanligt idéprojekt (bindningen gäller sandlådan, inte projektet).
      perform set_config('zeus.rokprov_prov_projekt', '', true);
      if m[7] is null and zeus_ide_kalla_352(ps) is null then
        m[7] := 'fixturen för sandlådan räknas inte ens utan pekaren';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', ps::text, true);
      select i.project_id into zid from zeus_projekt_infra i where i.sjalv order by i.project_id limit 1;
      if zid is not null and m[7] is null and (zeus_ide_kalla_352(zid) is not null or zeus_ide_omgang_352(zid) is not null) then
        m[7] := 'Zeus egen cell fick idéns omgång';
      end if;
      if m[7] is null and (zeus_ide_kalla_352(null) is not null or zeus_ide_omgang_352(null) is not null) then
        m[7] := 'null gav en idé';
      end if;
      -- Flaggan för 237:s prov (världen före 352) gör idén osynlig, bara medan den är satt.
      perform set_config('zeus.fore352_prov', '1', true);
      if m[7] is null and (zeus_ide_kalla_352(pi) is not null or zeus_ide_last_352(pi)) then
        m[7] := 'flaggan zeus.fore352_prov stänger inte idéns väg';
      end if;
      perform set_config('zeus.fore352_prov', '', true);
      if m[7] is null and zeus_ide_kalla_352(pi) is null then
        m[7] := 'idéns väg kom inte tillbaka efter flaggan';
      end if;
    exception when others then
      m[7] := coalesce(m[7], 'delen föll: ' || sqlerrm);
    end;

    -- 4
    begin
      perform zeus_projektforstaelse_svep();
      if zeus_ide_omgang_352(pi) is not null or (select count(*) from zeus_projekt_utdrag where project_id = pi) <> 2
         or (select omgang from zeus_projekt_underlag_ko where project_id = pi) <> 1
         or (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || pi || ']%') <> 1
         or (select count(*) from agent_events e where e.event_type = 'projektunderlag' and e.data ->> 'project_id' = pi::text) <> 1
         or exists (select 1 from zeus_agarbeslut b where b.project_id = pi and b.bunt = 'projekt_las_hinder' and b.status = 'vantar') then
        m[4] := 'ett andra svep ändrade idéprojektet';
      end if;
      -- Kön har redan en klar omgång (behovs falskt) och ägarfilen är markerad för radering: zeus_underlag_finns är
      -- falsk, men idempotensvillkoret ger ingen ny omgång.
      if m[4] is null then
        perform set_config('zeus.forstaelse_fn', '1', true);
        update zeus_projekt_underlag_ko set omgang = 1, behovs = false, uppdaterad_at = now() where project_id = pf;
        perform set_config('zeus.forstaelse_fn', '', true);
        perform set_config('zeus.projektfil_fn', '1', true);
        update zeus_projektfiler set anvand_i_ai = false, radering_begard = true where project_id = pf;
        perform set_config('zeus.projektfil_fn', '', true);
        if zeus_underlag_finns(pf) or zeus_ide_kalla_352(pf) is null then
          m[4] := 'fixturen: filprojektet har underlag eller ingen idé';
        elsif zeus_ide_omgang_352(pf) is not null or exists (select 1 from zeus_projekt_utdrag where project_id = pf) then
          m[4] := 'en omgång skrevs fast kön redan hade en klar omgång';
        end if;
      end if;
      if m[4] is null then
        -- Ägaren ber om en ny baslinje (237:s zeus_projektanalys_igen sätter behovs): molnet tar inte projektet, och
        -- nästa svep läser idén i en ny omgång.
        perform set_config('zeus.forstaelse_fn', '1', true);
        update zeus_projekt_underlag_ko set behovs = true, orsak = 'agaren', begaran = begaran + 1, retry_at = now(), uppdaterad_at = now()
         where project_id = pi;
        perform set_config('zeus.forstaelse_fn', '', true);
        if zeus_underlag_finns(pi) then
          m[4] := 'en ny begäran för idéprojektet ser ut som underlag för molnet';
        end if;
        -- Nödstopp: ingen omgång, fast kön behöver en.
        update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        if m[4] is null and (zeus_ide_omgang_352(pi) is not null
                             or exists (select 1 from zeus_projekt_utdrag where project_id = pi and omgang >= 2)) then
          m[4] := 'en omgång skrevs vid nödstopp';
        end if;
        update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
        if m[4] is null then
          perform zeus_projektforstaelse_svep();
          select * into k from zeus_projekt_underlag_ko where project_id = pi;
          if k.omgang is distinct from 2 or k.behovs or not zeus_underlag_finns(pi)
             or not exists (select 1 from zeus_projekt_utdrag where project_id = pi and omgang = 2 and kalla = 'ide' and sokvag = 'ide/kort')
             or exists (select 1 from zeus_agarbeslut b where b.project_id = pi and b.bunt = 'projekt_las_hinder' and b.status = 'vantar') then
            m[4] := 'den nya begäran gav inte en ny omgång ur idén: ' || (to_jsonb(k) - 'lease')::text;
          end if;
        end if;
      end if;
    exception when others then
      m[4] := coalesce(m[4], 'delen föll: ' || sqlerrm);
    end;

    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for del in 2..7 loop
        m[del] := coalesce(m[del], 'fixturen föll: ' || sqlerrm);
      end loop;
    end if;
  end;

  for del in 1..7 loop
    test := rubriker[del]; ok := m[del] is null; detalj := coalesce(m[del], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_underlag_ide_352() from public, anon, authenticated, service_role;

-- ================================================================ 9. efterkontroll
do $efter352$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_underlag_finns(uuid)', '263888e91b79882f31ae2e6b8ef305e5', true, 's'),
      ('public.zeus_projektforstaelse_svep()', '21731b55c139fcb815dc4143358c3437', true, 'v'),
      ('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)', '8f2bb4a62454a6f0a43f7fe7135b641f', true, 's'),
      ('public.zeus_selftest_rokprov_baslinje_350()', '1e33dab9da2456ba46f74f1e0539fc85', false, 'v'),
      ('public.zeus_ide_kalla_352(uuid)', '334e7e2236eb2f0e5c2471245021b0da', false, 's'),
      ('public.zeus_ide_varde_352(jsonb)', '9932ad962490d2e8fd2bc1f519403f16', false, 'i'),
      ('public.zeus_ide_text_352(uuid)', '6cce12ccc9c711761b1694d143a8fa1f', false, 's'),
      ('public.zeus_ide_last_352(uuid)', '23fb9385a9fbd3fc194b070d4caeed22', false, 's'),
      ('public.zeus_ide_omgang_352(uuid)', 'd4444e8d42e63c2af9b50a46d707c878', false, 'v'),
      ('public.zeus_selftest_projektimport_237()', '3ec066a5f5d2dbfe8522cd109f722c6d', true, 'v'),
      ('public.zeus_selftest_underlag_ide_352()', '1443d3ed3f2be29b27e20d5b2d407af3', false, 'v')) x(fn, efter, secdef, vol) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                     and p.prosecdef = r.secdef and p.provolatile = r.vol and p.proconfig = array['search_path=public']) then
      raise exception '352: % har inte 352:s källa, ägare, ACL, security, volatilitet och search_path', r.fn;
    end if;
    if has_function_privilege('anon', r.fn, 'execute') or has_function_privilege('authenticated', r.fn, 'execute')
       or has_function_privilege('service_role', r.fn, 'execute') then
      raise exception '352: % kan köras av en API-roll', r.fn;
    end if;
  end loop;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_underlag_ide_352() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '352: självtestet är %/% efter installationen: %', st.gron, st.alla, left(coalesce(st.roda, ''), 1500);
  end if;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_rokprov_baslinje_350() s;
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '352: 350:s självtest är %/% efter installationen: %', st.gron, st.alla, left(coalesce(st.roda, ''), 1500);
  end if;
end $efter352$;
