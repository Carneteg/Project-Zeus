-- Återställning 366: zeus_avsikt_tolka, zeus_avsikt_svar och zeus_avsikt_fraga får tillbaka 265:s källa ordagrant
-- (pg_get_functiondef från före 366; ägare och ACL står kvar genom create or replace), och 366:s nya funktioner
-- (zeus_avsikt_rader_366, zeus_avsikt_vilar_366, zeus_avsikt_olast_366, zeus_avsikt_infor_366 och självtestet) tas bort. Triggern zeus_avsikt_svar
-- (265) rörs inte.
-- Före allt: varje funktion som finns ska ha 366:s källa (eller redan källan från före 366), annars stoppar
-- återställningen innan något ändras. Körs med psql -1 (en transaktion). Idempotent: en andra körning ändrar ingenting.
-- Data: ingenting tas bort eller ändras. Avsikter som 366 har fört in ur ägarens svar (zeus_projekt_avsikt med citatet
-- "Infört av migration 366") ligger kvar som ägarens avsikt, liksom tillägget i den besvarade frågans resultat, frågan
-- som gjordes inaktuell och korten på kanvasen: de är ägarens svar och ångras inte av en återställning av tolkningen (en
-- avsikt ändras bara med en ny version, av ägaren). Öppna ärenden om olästa svar (källa avsikt, signatur avsikt:olast:)
-- står kvar öppna hos claude, eftersom ägarens svar fortfarande ska föras in. Efter återställningen gäller 265:s
-- beteende igen: "1. text" läses inte, och frågan ställs på nytt också medan ett sådant ärende är öppet.
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $kalla366$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_avsikt_tolka(text[],text)', '3adaf5592eefba457702a3ce7ac02377', '112cb29f36429d6f39acfd1d2daeb0f1', true),
      ('public.zeus_avsikt_svar()', '94241275eff241f73be7c07d20210167', '5085e4566b87739d8dde10a5da1e9231', true),
      ('public.zeus_avsikt_fraga(uuid,text[])', '0dd87fa43d614a8c2b9dbe2ffa0a7c49', '990f2d56b4b510ae3b6fe37ee3ab153d', true),
      ('public.zeus_avsikt_rader_366(text)', '8890440ad56afce7e9b56e9f99eb8125', '8890440ad56afce7e9b56e9f99eb8125', false),
      ('public.zeus_avsikt_vilar_366(uuid)', 'ddd46ba9216a49e1c5f5097a257e2f1d', 'ddd46ba9216a49e1c5f5097a257e2f1d', false),
      ('public.zeus_avsikt_olast_366(uuid,text[])', 'e8b6f2118e874f74c2e9edd3e6224369', 'e8b6f2118e874f74c2e9edd3e6224369', false),
      ('public.zeus_avsikt_infor_366(uuid)', 'eed92aa0a8b4cd2338672f60f12b65a5', 'eed92aa0a8b4cd2338672f60f12b65a5', false),
      ('public.zeus_selftest_avsikt_tolka_366()', '3e66fcd9e588e6bfe3e075fa512b7819', '3e66fcd9e588e6bfe3e075fa512b7819', false)) x(fn, fore, efter, kravs) loop
    if to_regprocedure(r.fn) is null then
      if r.kravs then
        raise exception 'återställning 366: % saknas. Ingenting ändrat.', r.fn;
      end if;
      continue;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'återställning 366: % har en okänd källa (md5 %). Ingenting ändrat.', r.fn, v;
    end if;
  end loop;
  if (select count(*) from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgname = 'zeus_avsikt_svar'
        and t.tgfoid = 'public.zeus_avsikt_svar()'::regprocedure) <> 1 then
    raise exception 'återställning 366: triggern zeus_avsikt_svar på zeus_agarbeslut saknas. Ingenting ändrat.';
  end if;
end $kalla366$;

-- 265:s källor, ordagrant.
CREATE OR REPLACE FUNCTION public.zeus_avsikt_tolka(p_nycklar text[], p_text text)
 RETURNS TABLE(nyckel text, varde text, rad text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  r text;
  m text[];
  k text;
  v text;
  n record;
  i int;
begin
  for r in select btrim(x) from regexp_split_to_table(coalesce(p_text, ''), E'[\n;]') x where btrim(x) <> '' loop
    m := regexp_match(r, '^\s*([0-9]+|[a-zåäö_]+)\s*[:=)]\s*(.+)$', 'i');
    continue when m is null;
    k := null;
    if m[1] ~ '^[0-9]+$' then
      i := m[1]::int;
      if i between 1 and cardinality(p_nycklar) then k := p_nycklar[i]; end if;
    elsif lower(m[1]) = any(p_nycklar) then
      k := lower(m[1]);
    end if;
    continue when k is null;
    select * into n from zeus_avsikt_nycklar() z where z.nyckel = k;
    v := btrim(m[2]);
    m := regexp_match(v, '^([a-f])\s*(?:[),.:]\s*|\s+|$)(.*)$', 'i');
    if m is not null and ascii(lower(m[1])) - 96 <= coalesce(cardinality(n.alternativ), 0) then
      v := n.alternativ[ascii(lower(m[1])) - 96] || coalesce(nullif(', ' || btrim(m[2]), ', '), '');
    end if;
    continue when length(v) not between 1 and 1000;
    nyckel := k; varde := v; rad := r;
    return next;
  end loop;
end $function$;

CREATE OR REPLACE FUNCTION public.zeus_avsikt_svar()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  fr zeus_avsikt_fraga_rad;
  t record;
  v_sparade text[] := '{}';
  v_res text;
  u jsonb;
begin
  if not zeus_agarens_session() then
    raise exception 'zeus_spärr: bara ägaren svarar på frågan om avsikten, i Kommandobryggan (265)';
  end if;
  select * into fr from zeus_avsikt_fraga_rad where agarbeslut_id = new.id;
  if fr.agarbeslut_id is null then
    return null;
  end if;
  if new.status = 'ja' then
    for t in select * from zeus_avsikt_tolka(fr.nycklar, new.kommentar) loop
      u := fr.underlag -> t.nyckel;
      if t.varde ~* '^\s*bekräfta' then
        -- Ägaren bekräftar baslinjens läsning som frågan visade (granskningen av 265); utan underlag finns inget att
        -- bekräfta, och ordet sparas aldrig som avsikt.
        continue when u is null or coalesce(length(u ->> 'text'), 0) = 0
          or position(u ->> 'text' in coalesce(new.detaljer, '')) = 0;
        perform zeus_avsikt_spara(fr.project_id, t.nyckel, u ->> 'text', 'agaren',
                                  left('Tobias i beslutskön ' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')
                                       || ': ' || left(t.rad, 200) || '. Bekräftade baslinjens läsning med citatet ur '
                                       || (u ->> 'sokvag') || ': "' || (u ->> 'citat') || '"', 1000),
                                  u ->> 'sokvag', new.id, (u ->> 'analys_id')::uuid);
      else
        perform zeus_avsikt_spara(fr.project_id, t.nyckel, t.varde, 'agaren',
                                  'Tobias i beslutskön ' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')
                                  || ': ' || left(t.rad, 900), null, new.id);
      end if;
      v_sparade := v_sparade || t.nyckel;
    end loop;
    v_res := case when cardinality(v_sparade) = 0
                  then 'Inget svar kunde läsas (skriv en rad per fråga, till exempel "3: a"). Frågan ställs igen när något beror på den.'
                  else 'Sparat som ägarens avsikt: ' || array_to_string(v_sparade, ', ')
                       || coalesce('. Okänt kvar: ' || nullif(array_to_string(zeus_avsikt_okanda(fr.project_id), ', '), ''), '') || '.' end;
  else
    v_res := 'Nej: inget sparat. Zeus frågar igen tidigast om 7 dagar.';
  end if;
  update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(), resultat = left(v_res, 2000) where id = new.id;
  insert into agent_events (event_type, data)
  values ('avsikt_svar', jsonb_build_object('project_id', fr.project_id, 'agarbeslut_id', new.id, 'svar', new.status,
                                            'sparade', to_jsonb(v_sparade)));
  if cardinality(v_sparade) > 0 then
    begin
      perform zeus_byggorder_nasta(fr.project_id);
    exception when others then
      insert into agent_events (event_type, data)
      values ('byggorder_nasta_fel', jsonb_build_object('project_id', fr.project_id, 'via', 'avsikt_svar', 'orsak', left(sqlerrm, 300)));
    end;
  end if;
  return null;
end $function$;

CREATE OR REPLACE FUNCTION public.zeus_avsikt_fraga(p uuid, p_nycklar text[] DEFAULT NULL::text[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_namn text;
  v_okanda text[];
  v_id uuid;
  v_text text := '';
  fo zeus_avsikt_fraga_rad;
  v_underlag jsonb;
begin
  if zeus_avsikt_fore265() or p is null then
    return null;
  end if;
  select name into v_namn from board_projects where id = p and status = 'aktiv';
  if v_namn is null or exists (select 1 from zeus_projekt_infra x where x.project_id = p and x.sjalv) then
    return null;
  end if;
  perform pg_advisory_xact_lock(2651, hashtext(p::text));
  v_okanda := array(select x from unnest(zeus_avsikt_okanda(p)) x where p_nycklar is null or x = any(p_nycklar));
  select id into v_id from zeus_agarbeslut where project_id = p and bunt = 'agarens_avsikt' and status = 'vantar';
  if v_id is not null then
    select * into fo from zeus_avsikt_fraga_rad where agarbeslut_id = v_id;
    v_okanda := array(select distinct x from unnest(v_okanda || fo.nycklar) x where x = any(zeus_avsikt_okanda(p)));
    if fo.agarbeslut_id is null or (v_okanda <@ fo.nycklar
                                    and zeus_avsikt_underlag(p, v_okanda) <@ fo.underlag) then
      return v_id;
    end if;
    if exists (select 1 from zeus_agarbeslut where project_id = p and bunt = 'agarens_avsikt' and svar = 'nej'
                 and besvarad_at > now() - interval '7 days') then
      return v_id;  -- inom 7 dagar efter ett Nej ersätts ingen fråga
    end if;
    -- 265 (granskningen): den öppna frågan saknar en nyckel eller nyare underlag; den ersätts av en samlad fråga.
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
           resultat = 'Ersatt av en samlad fråga med fler nycklar eller nyare underlag ur baslinjen (265).'
     where id = v_id and status = 'vantar';
    v_id := null;
  end if;
  if exists (select 1 from zeus_agarbeslut where project_id = p and bunt = 'agarens_avsikt' and svar = 'nej'
               and besvarad_at > now() - interval '7 days') then
    return null;
  end if;
  if cardinality(v_okanda) = 0 then
    return null;
  end if;
  v_underlag := zeus_avsikt_underlag(p, v_okanda);
  v_text := zeus_avsikt_fragetext(v_okanda, v_underlag);
  v_okanda := array(select z.nyckel from zeus_avsikt_nycklar() z where z.nyckel = any(v_okanda) order by z.ordning);
  insert into zeus_agarbeslut (typ, rubrik, forklaring, detaljer, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation,
                               risk, alternativ, bunt, kategori)
  values ('ovrigt', left(v_namn || ': ägarens avsikt (' || cardinality(v_okanda) || ' frågor)', 200),
          left('Zeus gissar aldrig affärsavsikten (Tobias 2026-11-07). Det här kan bara du svara på för ' || v_namn
               || '. Det som beror på svaren väntar; allt annat fortsätter.'
               || E'\nSvara Ja och skriv en rad per fråga i kommentaren: nummer eller nyckel, kolon och bokstav eller text, '
               || 'till exempel "3: a" eller "exit_agande: sälja till ett bolag när den vuxit". Du kan svara på några nu och resten senare.'
               || E'\nAlla numrerade frågor, citat och tolkningar står i fulltexten nedan.', 4000),
          v_text, -- ingen left(): all frågetext och allt underlag visas, annars misslyckas hela insert
          'Varje rad sparas som ägarens avsikt med ditt svar som källa (historiken behålls). Det som väntade på svaret planeras.',
          'Inget sparas. Zeus frågar igen tidigast om 7 dagar; det som beror på svaren väntar.',
          'zeus', p, 'normal', 'Svara på det du vet nu; resten kan vänta.',
          'Utan svar gissar Zeus inte: delar som beror på avsikten byggs inte.',
          jsonb_build_array('Svara på alla frågor', 'Svara på några nu, resten senare', 'Nej: fråga igen om 7 dagar'),
          'agarens_avsikt', 'riktning')
  returning id into v_id;
  if v_id is null then
    raise exception 'zeus_spärr: frågan om ägarens avsikt routades bort från beslutskön (265)';
  end if;
  perform set_config('zeus.avsikt_fn', '1', true);
  insert into zeus_avsikt_fraga_rad (agarbeslut_id, project_id, nycklar, underlag) values (v_id, p, v_okanda, v_underlag);
  perform set_config('zeus.avsikt_fn', '', true);
  insert into agent_events (event_type, data)
  values ('avsikt_fraga', jsonb_build_object('project_id', p, 'agarbeslut_id', v_id, 'nycklar', to_jsonb(v_okanda)));
  return v_id;
end $function$;

drop function if exists public.zeus_selftest_avsikt_tolka_366();
drop function if exists public.zeus_avsikt_infor_366(uuid);
drop function if exists public.zeus_avsikt_olast_366(uuid,text[]);
drop function if exists public.zeus_avsikt_vilar_366(uuid);
drop function if exists public.zeus_avsikt_rader_366(text);

do $slut366$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_avsikt_tolka(text[],text)', '3adaf5592eefba457702a3ce7ac02377'),
      ('public.zeus_avsikt_svar()', '94241275eff241f73be7c07d20210167'),
      ('public.zeus_avsikt_fraga(uuid,text[])', '0dd87fa43d614a8c2b9dbe2ffa0a7c49')) x(fn, fore) loop
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception 'återställning 366: % fick inte källan från före 366 (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $slut366$;
