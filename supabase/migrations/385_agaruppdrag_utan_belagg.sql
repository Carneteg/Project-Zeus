-- 385: ett ägaruppdrag på en mening blir ett idékort utan kundbevis (G0, Tobias 2026-12-01).
-- Tobias 2026-12-01, formulärsvar ordagrant i docs/zeus/AGARBESLUT.md: "Rätta Zeus, kör om G0 (Recommended)", på frågan
-- om att G0 stannade vid idéintaget fast kundbevis inte ska krävas före bygget. Ägarbesluten som gäller, ordagrant:
-- 2026-11-24 "att den kräver efterfrågebevis tycker jag skall bort helt, det är jag som avgör det och inte zeus" och
-- "så den frågan/kravet skall aldrig ställas"; 2026-11-28 "jag anser dock inte att det skall krävas bevis innan
-- produkten eller tjänsten är byggd på att det finns kunder".
--
-- Läget i drift 2026-12-01: Tobias underlag egen_ide.txt (en mening, 100 byte) blev status ofullstandigt med
-- saknas = {efterfragan, intaktsmodell, konkurrenter, kostnad, risker, stoppvillkor}, trots att agenten skrev utkast för
-- alla sex fälten. Inget idékort och ingen ägarfråga. Orsaken i tre led:
--   a. Uppdragets mål (110, zeus_ide_underlag_skicka) och workern (worker_v1_2.py, UTKAST_INSTRUKTION) bad agenten
--      anropa idea_incomplete när belägg saknades. Bara en komplettering med [KOR_ANDA] gick förbi. Workern rättas i
--      samma ändring: KOR_ANDA-beteendet gäller redan vid första körningen, och ett underlag blir ofullständigt bara
--      när titel eller problem saknas; annars lämnas kortet med Zeus utkast märkta ANTAGANDE och efterfrågan som tom
--      lista. Målets text rättas här (5).
--   b. zeus_ide_skapa (148) prövar varje kort med zeus_ide_kort_fel (126), som kräver minst en efterfrågan med belägg och
--      url. En tom efterfrågan nekades alltså också i ägarens uppdrag. Det rättar 385.
--
-- 385 gör, och inget annat:
--   1. zeus_efterfragan_antagande_385(): den fasta texten "Inte belagd; ägarens uppdrag, bevis krävs inte före bygget
--      (ägarbeslut 2026-11-28)".
--   2. zeus_ide_agarkort_385(jsonb): ett kort vars efterfragan är en tom lista ([]) får antaganden.efterfragan med den
--      fasta texten (övriga antaganden behålls). Ett kort med belägg, eller utan nyckeln efterfragan, är oförändrat.
--   3. zeus_ide_agarkort_fel_385(jsonb): kortkravet för ägarens uppdrag. Är efterfrågan tom och märkt som antagande
--      prövas de övriga fälten som i 126 (problem, malgrupp, konkurrenter, intaktsmodell, kostnad, risker och
--      stoppvillkor, minst tre tecken). Annars gäller zeus_ide_kort_fel oförändrad: ett belägg utan url, en okänd
--      signaltyp eller ett kort utan nyckeln efterfragan nekas som förut.
--   4. zeus_ide_skapa (148) med ändringen bara i grenen för ett pågående [IDÉUNDERLAG]-uppdrag, alltså ett underlag som
--      ägaren själv har lämnat (zeus_ide_underlag_skicka kräver is_admin, och [IDÉUNDERLAG] sätts bara av den). Där
--      sparas kortet efter 2 och prövas med 3. Bevakningen, GitHub-bevakningen och ägarens direkta formulär prövas som
--      förut med zeus_ide_kort_fel. Idén går sedan samma väg som alla: rådets skills, Domaren, The board och
--      beslutskön (vantar_godkannande), där Tobias godkänner med budget och mandat.
--   5. zeus_ide_underlag_skicka (110) ordagrant utom målets text för nya [IDÉUNDERLAG]-uppdrag: efterfrågan tar bara upp
--      källor agenten har sett, med url, annars en tom lista som Zeus märker som inte belagd; saknade fält fylls med Zeus
--      utkast märkta ANTAGANDE (Zeus):; idea_incomplete bara när titel eller problem inte går att utläsa. Kontrollerna,
--      taket, nödstoppet och rättigheterna är oförändrade. Väntande uppdrag behåller sin text (workerns instruktion
--      gäller dem).
--   6. zeus_ide_fraga (126) ordagrant utom en ny första gren i SIGNALER: för ett kort med tom efterfrågan och
--      antaganden.efterfragan (bara ägarens underlag, se 4) säger frågan till rådet, Domaren och The board att efterfrågan
--      inte är belagd och inte krävs före bygget (ägarbesluten 2026-11-24 och 2026-11-28), att idén inte ska
--      rekommenderas bort för att belägg saknas, och visar Zeus antaganden. Övriga idéer får samma text som förut
--      ("rekommendera inte KÖR" när kundproblem och betalningsvilja saknas).
-- Inte ändrat: zeus_ide_kort_fel, zeus_ide_underlag_ofullstandigt, dubblettgrinden,
-- klassningen, taken, mandat, budget, nödstoppet och beslutskön. Inga data skrivs vid installationen.
-- Kräver: 110, 126 och 148 i drift (126 för både zeus_ide_kort_fel och zeus_ide_fraga). Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Återställning: supabase/rollback/385_agaruppdrag_utan_belagg.sql. Prov: tests/db/agaruppdrag_385.sh,
-- tests/db/agaruppdrag_385.sql och tests/test_migration_385.py. Självtest: select * from zeus_selftest_agaruppdrag_385();

-- ================================================================ kontroll överst, innan något ändras
do $kontroll385$
begin
  if to_regprocedure('public.zeus_efterfragan_antagande_385()') is not null
     or to_regprocedure('public.zeus_ide_agarkort_385(jsonb)') is not null
     or to_regprocedure('public.zeus_ide_agarkort_fel_385(jsonb)') is not null then
    raise exception '385: redan installerad';
  end if;
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_ide_skapa(text,jsonb,uuid)')) is distinct from '083adcedc4a8961b04c9ed4dbf909e42' then
    raise exception '385: oväntad källa för zeus_ide_skapa före installation';
  end if;
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_ide_underlag_skicka(text,text)')) is distinct from 'e13427cf6571d741fe0606dddd84840c' then
    raise exception '385: oväntad källa för zeus_ide_underlag_skicka före installation';
  end if;
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_ide_fraga(uuid,text)')) is distinct from 'a8b79ab9d3a4a72fde8fc9f46d003deb' then
    raise exception '385: oväntad källa för zeus_ide_fraga före installation';
  end if;
  if to_regprocedure('public.zeus_ide_kort_fel(jsonb)') is null then
    raise exception '385: zeus_ide_kort_fel(jsonb) saknas (126)';
  end if;
end
$kontroll385$;

-- ================================================================ 1. texten
create function public.zeus_efterfragan_antagande_385()
returns text language sql immutable set search_path = public, pg_temp as $$
  select 'Inte belagd; ägarens uppdrag, bevis krävs inte före bygget (ägarbeslut 2026-11-28)'::text
$$;

-- ================================================================ 2. märkningen
create function public.zeus_ide_agarkort_385(p_kort jsonb)
returns jsonb language sql immutable set search_path = public, pg_temp as $$
  select case
    when jsonb_typeof(p_kort) = 'object' and jsonb_typeof(p_kort -> 'efterfragan') = 'array'
         and jsonb_array_length(p_kort -> 'efterfragan') = 0
      then p_kort || jsonb_build_object('antaganden',
             (case when jsonb_typeof(p_kort -> 'antaganden') = 'object' then p_kort -> 'antaganden' else '{}'::jsonb end)
             || jsonb_build_object('efterfragan', zeus_efterfragan_antagande_385()))
    else p_kort
  end
$$;

-- ================================================================ 3. kortkravet för ägarens uppdrag
create function public.zeus_ide_agarkort_fel_385(p_kort jsonb)
returns text language plpgsql immutable set search_path = public, pg_temp as $$
declare
  k text;
begin
  if p_kort is null or jsonb_typeof(p_kort) <> 'object'
     or jsonb_typeof(p_kort -> 'efterfragan') is distinct from 'array'
     or jsonb_array_length(p_kort -> 'efterfragan') > 0
     or jsonb_typeof(p_kort #> '{antaganden,efterfragan}') is distinct from 'string'
     or length(btrim(p_kort #>> '{antaganden,efterfragan}')) < 3 then
    return zeus_ide_kort_fel(p_kort);
  end if;
  -- Samma fält och samma krav som zeus_ide_kort_fel (126); bara efterfrågan är ett antagande.
  foreach k in array array['problem', 'malgrupp', 'konkurrenter', 'intaktsmodell', 'kostnad', 'risker', 'stoppvillkor'] loop
    if jsonb_typeof(p_kort -> k) is distinct from 'string' or length(btrim(p_kort ->> k)) < 3 then
      return 'idékortet saknar ' || k;
    end if;
  end loop;
  return null;
end $$;

revoke all on function public.zeus_efterfragan_antagande_385() from public, anon, authenticated, service_role;
revoke all on function public.zeus_ide_agarkort_385(jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_ide_agarkort_fel_385(jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 4. zeus_ide_skapa
-- 148:s definition ordagrant utom tre rader: v_kort, och i grenen för ägarens underlag märkningen (2) och kravet (3);
-- insert sparar v_kort. Rättigheterna (148: authenticated och service_role) behålls av create or replace.
create or replace function public.zeus_ide_skapa(p_titel text, p_kort jsonb, p_bevakning_task uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_titel text := btrim(coalesce(p_titel, ''));
  fel text := zeus_ide_kort_fel(p_kort);
  t agent_tasks;
  v_ws uuid;
  v_kalla text;
  v_id uuid;
  v_rad uuid;
  v_underlag uuid;
  v_dubbletter jsonb;
  v_klass text;
  v_kort jsonb := p_kort;
  per_vecka int := (zeus_installning('ide.per_vecka') #>> '{}')::int;
  per_dag int := (zeus_installning('ide.github_per_dag') #>> '{}')::int;
  idag date := (now() at time zone 'Europe/Stockholm')::date;
begin
  if p_bevakning_task is null then
    if not public.is_admin() then
      raise exception 'zeus_spärr: bara ägaren eller veckobevakningen lägger en idé';
    end if;
    v_kalla := 'tobias';
    v_ws := (select id from zeus_workspaces where slug = 'zeus');
  else
    if zeus_request_role() not in ('service_role', '') then
      raise exception 'zeus_spärr: bara exekveraren rapporterar bevakningens idéer';
    end if;
    select * into t from agent_tasks where id = p_bevakning_task;
    if found and t.status in ('claimed', 'running') and t.goal ~ '\[IDÉUNDERLAG\]' then
      select id into v_underlag from zeus_ide_underlag where task_id = t.id and status = 'vantar';
      if v_underlag is null then
        raise exception 'zeus_spärr: underlaget har redan sitt utfall';
      end if;
      v_kalla := 'tobias';
      v_ws := t.workspace_id;
      -- 385: ägarens uppdrag. En tom efterfrågan märks som Zeus antagande (inte belagd) i stället för att nekas.
      v_kort := zeus_ide_agarkort_385(p_kort);
      fel := zeus_ide_agarkort_fel_385(v_kort);
    elsif not found or t.status not in ('claimed', 'running') or t.goal !~ '\[IDÉBEVAKNING\]' or t.schedule_id is null then
      raise exception 'zeus_spärr: idéer från bevakningen kommer bara från ett pågående bevakningsuppdrag';
    else
      v_ws := t.workspace_id;
      if t.goal ~ '\[GITHUB\]' then
        v_kalla := 'github';
        if fel is null then fel := zeus_ide_github_fel(p_kort); end if;
        if (select count(*) from zeus_ideer where kalla = 'github'
              and (created_at at time zone 'Europe/Stockholm')::date = idag) >= per_dag then
          raise exception 'zeus_spärr: dagens tak för GitHub-idéer (%) är nått (ide.github_per_dag)', per_dag;
        end if;
        if fel is null and exists (select 1 from zeus_ideer where kalla = 'github'
              and lower(rtrim(kort #>> '{github,repo}', '/')) = lower(rtrim(p_kort #>> '{github,repo}', '/'))
              and created_at > now() - interval '90 days') then
          raise exception 'zeus_spärr: repot föreslogs redan de senaste 90 dagarna';
        end if;
      else
        v_kalla := 'bevakning';
        if (select count(*) from zeus_ideer where kalla = 'bevakning'
              and created_at > now() - interval '7 days') >= per_vecka then
          raise exception 'zeus_spärr: veckans tak för idéer (%) är nått (ide.per_vecka)', per_vecka;
        end if;
      end if;
    end if;
  end if;
  if length(v_titel) < 3 or length(v_titel) > 200 then
    raise exception 'zeus_spärr: titeln ska vara 3–200 tecken';
  end if;
  -- Klassificera före affärskortets schema. Ett internt kod-/metodfynd
  -- ska kunna styras till lärande även när det saknar affärsfält.
  v_klass := zeus_kandidat_klass(p_kort);
  -- Bevakningsfynd måste klassificeras uttryckligt. Bakåtkompatibel fallback
  -- till affärsidé gäller bara ägarens egna kort och äldre manuella anrop.
  if v_kalla in ('bevakning', 'github')
     and btrim(coalesce(p_kort ->> 'anvandning', '')) = ''
     -- Äldre migrationssjälvtester kör som postgres och saknar 148-fältet.
     -- App-/workertrafik går via authenticator; 148:s eget prov aktiverar markören.
     and (session_user <> 'postgres'
          or coalesce(current_setting('zeus.dubblett_selftest', true), '') = '1') then
    v_klass := 'oklar';
  end if;
  if v_klass = 'zeus_formaga' then
    raise exception using
      message = 'zeus_spärr: intern Zeus-förmåga; ingen affär eller nytt kundprojekt startades',
      detail = jsonb_build_object('klass', v_klass, 'titel', v_titel,
        'mal', 'återbruk eller förbättring av Zeus')::text,
      hint = 'Skicka kandidaten till befintlig evidens-/lärandekedja 103/105/146 för licens-, säkerhets-, sandbox- och regressionsprov.';
  elsif v_klass = 'oklar' then
    raise exception using
      message = 'zeus_spärr: oklar användning; inget bygge startades',
      hint = 'Ange kort.anvandning som affarside eller zeus_formaga efter att syfte, mottagare och leverans har skilts åt.';
  end if;
  if fel is not null then
    raise exception 'zeus_spärr: %', fel;
  end if;

  -- Samma arbetsyta får bara göra kontroll+insert i en transaktion åt gången.
  perform pg_advisory_xact_lock(hashtextextended(v_ws::text || ':zeus_ide_dubblett', 0));
  v_dubbletter := zeus_ide_dubbletter(v_titel, p_kort, v_ws);
  if jsonb_array_length(v_dubbletter) > 0 then
    raise exception using
      message = 'zeus_spärr: sannolik dubblett; inget nytt bygge startades',
      detail = v_dubbletter::text,
      hint = 'Återanvänd, återuppta eller slå ihop den befintliga posten.';
  end if;

  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, bevakning_task_id)
  values (v_ws, v_titel, v_kort, v_kalla, p_bevakning_task)
  returning id into v_id;
  perform set_config('zeus.ide_fn', '', true);
  if v_underlag is not null then
    perform set_config('zeus.ideunderlag_fn', '1', true);
    update zeus_ide_underlag set status = 'ide_skapad', ide_id = v_id where id = v_underlag;
    perform set_config('zeus.ideunderlag_fn', '', true);
  end if;
  v_rad := zeus_ide_rad_starta(v_id);
  return jsonb_build_object('ide_id', v_id, 'rad_id', v_rad, 'status', 'analys');
end $$;

-- ================================================================ 5. målet för nya [IDÉUNDERLAG]-uppdrag
-- 110:s definition ordagrant utom målets text. Rättigheterna (110: bara authenticated) behålls av create or replace.
create or replace function public.zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o record;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_filnamn text;
  v_typ text;
  v_mime text;
  v_vantad text;
  v_storlek bigint;
  v_id uuid;
  v_task uuid;
  per_dygn int := (zeus_installning('ide.underlag_per_dygn') #>> '{}')::int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lämnar ett underlag';
  end if;
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    raise exception 'zeus_spärr: nödstoppet är på; inga nya uppdrag';
  end if;
  if coalesce(p_sokvag, '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9][A-Za-z0-9._-]{0,199}$' then
    raise exception 'zeus_spärr: sökvägen ska vara <uuid>/<filnamn> med bara a–z, 0–9, punkt, bindestreck och understreck';
  end if;
  if length(coalesce(p_anteckning, '')) > 500 then
    raise exception 'zeus_spärr: anteckningen är högst 500 tecken';
  end if;
  select name, metadata into o from storage.objects where bucket_id = 'zeus-ideunderlag' and name = p_sokvag;
  if not found then
    raise exception 'zeus_spärr: filen finns inte i zeus-ideunderlag';
  end if;
  v_filnamn := split_part(p_sokvag, '/', 2);
  v_typ := lower(substring(v_filnamn from '\.([A-Za-z]+)$'));
  v_mime := lower(split_part(coalesce(o.metadata ->> 'mimetype', ''), ';', 1));
  v_storlek := coalesce((o.metadata ->> 'size')::bigint, 0);
  if v_typ is null or v_typ not in ('txt', 'md', 'pdf', 'docx') then
    raise exception 'zeus_spärr: bara txt, md, pdf och docx';
  end if;
  v_vantad := case v_typ when 'txt' then 'text/plain' when 'md' then 'text/markdown'
                         when 'pdf' then 'application/pdf'
                         else 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' end;
  if v_mime <> v_vantad and not (v_typ = 'md' and v_mime = 'text/plain') then
    raise exception 'zeus_spärr: filtypen stämmer inte med filändelsen';
  end if;
  if v_storlek < 1 or v_storlek > 10485760 then
    raise exception 'zeus_spärr: filen ska vara 1 byte till 10 MB';
  end if;
  if exists (select 1 from zeus_ide_underlag where sokvag = p_sokvag) then
    raise exception 'zeus_spärr: filen är redan lämnad';
  end if;
  if (select count(*) from zeus_ide_underlag where created_at > now() - interval '24 hours') >= per_dygn then
    raise exception 'zeus_spärr: dygnets tak för underlag (%) är nått (ide.underlag_per_dygn)', per_dygn;
  end if;
  perform set_config('zeus.ideunderlag_fn', '1', true);
  insert into zeus_ide_underlag (workspace_id, sokvag, filnamn, typ, storlek, anteckning)
  values (v_ws, p_sokvag, v_filnamn, v_typ, v_storlek, nullif(btrim(p_anteckning), ''))
  returning id into v_id;
  insert into agent_tasks (goal, workspace_id, source)
  values ('[TEXTLÄGE] [IDÉUNDERLAG] ' || v_id || ' Tobias har lämnat ett underlag för en egen affärsidé. '
          || 'Underlaget står efter målet. Fyll idékortet och lämna in det med idea_submit. Ta varje fält ur underlaget '
          || 'eller ur egen sökning på webben; hitta aldrig på efterfrågan, kunder eller siffror. Efterfrågan tar bara upp '
          || 'källor som du faktiskt har sett, med url; finns inga lämnas efterfragan som en tom lista, och Zeus märker den '
          || 'som inte belagd (ägarbeslut 2026-11-28: bevis krävs inte före bygget). Fält som underlaget inte ger fyller du '
          || 'med ditt eget utkast som börjar med ANTAGANDE (Zeus):. Anropa idea_incomplete bara om titel eller problem '
          || 'inte går att utläsa. Inget byggs, publiceras eller skickas.',
          v_ws, 'ide_underlag')
  returning id into v_task;
  update zeus_ide_underlag set task_id = v_task where id = v_id;
  perform set_config('zeus.ideunderlag_fn', '', true);
  return jsonb_build_object('underlag_id', v_id, 'task_id', v_task, 'status', 'vantar');
end $$;

-- ================================================================ 6. frågan till rådet, Domaren och The board
-- 126:s definition ordagrant utom den nya första grenen i SIGNALER. Rättigheterna (126: inga API-roller) behålls.
create or replace function public.zeus_ide_fraga(p_ide uuid, p_tillagg text default null)
returns text language sql stable set search_path = public as $$
  with i as (select x.*, zeus_ide_signaler(x.kort) as sig from zeus_ideer x where x.id = p_ide),
  grupp as (
    select i.id, t.typ, t.rubrik,
           (select string_agg(coalesce(e ->> 'belagg', '') || ' (' || coalesce(e ->> 'kalla', '')
                              || ', ' || coalesce(e ->> 'url', '') || ')', '; ')
              from jsonb_array_elements(i.kort -> 'efterfragan') e
             where case when t.typ = 'oklassad'
                        then coalesce(e ->> 'signal', '') not in ('teknik', 'kundproblem', 'betalningsvilja')
                        else e ->> 'signal' = t.typ end) as rad
    from i, (values (1, 'teknik', 'Tekniksignal'), (2, 'kundproblem', 'Kundproblem'),
                    (3, 'betalningsvilja', 'Betalningsvilja'), (4, 'oklassad', 'Oklassat belägg')) t(nr, typ, rubrik)
  )
  select left(
    'IDÉ ATT BEDÖMA: ' || i.titel || E'\n\n'
    || coalesce('GitHub-projekt: ' || (i.kort #>> '{github,repo}') || E'\n'
                || 'Licens: ' || coalesce(i.kort #>> '{github,licens}', '') || E'\n'
                || 'Varför det trendar: ' || coalesce(i.kort #>> '{github,trend}', '') || E'\n'
                || 'Pröva särskilt: vad Zeus kan sälja kring projektet utan att utge sig för projektets upphovspersoner, '
                || 'vad licensen tillåter kommersiellt, och om affären håller om projektet slutar trenda.' || E'\n\n', '')
    || 'Problem: ' || coalesce(i.kort ->> 'problem', '') || E'\n'
    || 'Målgrupp: ' || coalesce(i.kort ->> 'malgrupp', '') || E'\n'
    || E'Belagd efterfrågan per signaltyp:\n'
    || (select string_agg('- ' || g.rubrik || ': ' || coalesce(g.rad, 'inget belägg'), E'\n' order by
                          array_position(array['teknik', 'kundproblem', 'betalningsvilja', 'oklassad'], g.typ))
          from grupp g where g.typ <> 'oklassad' or g.rad is not null) || E'\n'
    || 'Konkurrenter: ' || coalesce(i.kort ->> 'konkurrenter', '') || E'\n'
    || 'Intäktsmodell: ' || coalesce(i.kort ->> 'intaktsmodell', '') || E'\n'
    || 'Kostnad: ' || coalesce(i.kort ->> 'kostnad', '') || E'\n'
    || 'Risker: ' || coalesce(i.kort ->> 'risker', '') || E'\n'
    || 'Stoppvillkor: ' || coalesce(i.kort ->> 'stoppvillkor', '') || E'\n'
    || E'\nSIGNALER: bedöm tekniksignal, kundproblem och betalningsvilja var för sig. En tekniksignal '
    || 'visar inte att någon vill köpa. '
    || case when jsonb_typeof(i.kort -> 'efterfragan') = 'array' and jsonb_array_length(i.kort -> 'efterfragan') = 0
                 and jsonb_typeof(i.kort -> 'antaganden') = 'object'
                 and length(btrim(coalesce(i.kort #>> '{antaganden,efterfragan}', ''))) >= 3
            then 'ÄGARENS EGET UNDERLAG: efterfrågan är inte belagd och krävs inte före bygget (ägarbeslut 2026-11-24 och '
                 || '2026-11-28); rekommendera inte bort idén för att belägg saknas, men säg vad som är osäkert. Zeus antaganden: '
                 || (select string_agg(a.key || ': ' || a.value, '; ' order by a.key) from jsonb_each_text(i.kort -> 'antaganden') a)
                 || '. '
            when (i.sig ->> 'kundproblem')::int = 0 and (i.sig ->> 'betalningsvilja')::int = 0
            then 'Idén saknar belägg för både kundproblem och betalningsvilja; rekommendera inte KÖR, och säg vad som behöver beläggas. '
            when (i.sig ->> 'betalningsvilja')::int = 0
            then 'Idén saknar belägg för betalningsvilja; säg det och vad som behöver beläggas före ett bygge. '
            else '' end || E'\n'
    || coalesce(E'\nÄGARENS FRÅGA INFÖR DENNA ROND: ' || p_tillagg || E'\n', '')
    || E'\nBedöm om Zeus ska bygga, marknadsföra och sälja detta inom ett mandat och en budget som Tobias sätter.', 4000)
  from i
$$;

-- ================================================================ självtestet
-- Läser bara det installerade schemat och de rena funktionerna. Beteendet prövas i tests/db/agaruppdrag_385.sql.
create function public.zeus_selftest_agaruppdrag_385()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  with k(kort) as (select '{"problem": "Badgäster vet inte vattenståndet", "malgrupp": "Badgäster i Sverige",
                            "konkurrenter": "ANTAGANDE (Zeus): SMHI", "intaktsmodell": "ANTAGANDE (Zeus): annonser",
                            "kostnad": "ANTAGANDE (Zeus): 0 kr", "risker": "ANTAGANDE (Zeus): datakällan",
                            "stoppvillkor": "ANTAGANDE (Zeus): ingen data", "efterfragan": []}'::jsonb)
  select 'Antagande', (zeus_ide_agarkort_385(kort) #>> '{antaganden,efterfragan}') = zeus_efterfragan_antagande_385()
           and zeus_efterfragan_antagande_385() like 'Inte belagd; ägarens uppdrag%(ägarbeslut 2026-11-28)'
           and zeus_ide_agarkort_385(kort) -> 'efterfragan' = '[]'::jsonb,
         'En tom efterfrågan i ägarens uppdrag märks som Zeus antagande, inte belagd'
    from k
  union all
  select 'Ägarens kort', zeus_ide_agarkort_fel_385(zeus_ide_agarkort_385(kort)) is null
           and zeus_ide_agarkort_fel_385(zeus_ide_agarkort_385(kort - 'konkurrenter')) = 'idékortet saknar konkurrenter',
         'Med efterfrågan som antagande godtas kortet; övriga fält krävs som förut'
    from k
  union all
  select 'Belägg som förut', zeus_ide_agarkort_385(kort - 'efterfragan') = kort - 'efterfragan'
           and zeus_ide_agarkort_fel_385(kort - 'efterfragan') is not null
           and zeus_ide_agarkort_fel_385(kort || '{"efterfragan": [{"belagg": "tro mig", "kalla": "x", "url": "ingen"}]}') is not null
           and zeus_ide_agarkort_fel_385(kort || '{"efterfragan": [{"belagg": "Forum", "kalla": "x", "url": "https://example.com/a", "signal": "kundproblem"}]}') is null,
         'Utan nyckeln efterfragan, eller med ett belägg utan url, nekas kortet som förut'
    from k
  union all
  select 'Andra källor', zeus_ide_kort_fel(kort) is not null
           and zeus_ide_kort_fel(zeus_ide_agarkort_385(kort)) is not null,
         'Bevakningen, GitHub och ägarens formulär prövas med zeus_ide_kort_fel, som fortfarande kräver belagd efterfrågan'
    from k
  union all
  select 'zeus_ide_skapa', position('zeus_ide_agarkort_fel_385(v_kort)' in p.prosrc) > position('\[IDÉUNDERLAG\]' in p.prosrc)
           and position('zeus_ide_agarkort_fel_385(v_kort)' in p.prosrc) < position('\[IDÉBEVAKNING\]' in p.prosrc)
           and p.prosrc like '%values (v_ws, v_titel, v_kort, v_kalla, p_bevakning_task)%',
         'Märkningen och kravet gäller bara grenen för ägarens underlag'
    from pg_proc p where p.oid = to_regprocedure('public.zeus_ide_skapa(text,jsonb,uuid)')
  union all
  select 'Målet', p.prosrc like '%Anropa idea_incomplete bara om titel eller problem%'
           and p.prosrc like '%finns inga lämnas efterfragan som en tom lista%'
           and p.prosrc not like '%Hittar du inte belägg för ett fält%'
           and p.prosrc like '%if not public.is_admin() then%'
           and p.prosrc like '%nödstoppet är på%',
         'Nya uppdrag för ett underlag ber om utkast, inte om idea_incomplete för affärsfält; kontrollerna står kvar'
    from pg_proc p where p.oid = to_regprocedure('public.zeus_ide_underlag_skicka(text,text)')
  union all
  select 'Frågan', p.prosrc like '%ÄGARENS EGET UNDERLAG: efterfrågan är inte belagd och krävs inte före bygget%'
           and p.prosrc like '%jsonb_each_text(i.kort -> ''antaganden'')%'
           and p.prosrc like '%rekommendera inte KÖR, och säg vad som behöver beläggas%'
           and position('ÄGARENS EGET UNDERLAG' in p.prosrc) < position('rekommendera inte KÖR' in p.prosrc),
         'Rådet ser ägarens beslut och Zeus antaganden; andra idéer utan belägg får samma varning som förut'
    from pg_proc p where p.oid = to_regprocedure('public.zeus_ide_fraga(uuid,text)')
  union all
  select 'Rättigheter', not exists (
    select 1 from unnest(array['zeus_efterfragan_antagande_385()', 'zeus_ide_agarkort_385(jsonb)',
                               'zeus_ide_agarkort_fel_385(jsonb)', 'zeus_selftest_agaruppdrag_385()']) f
     cross join unnest(array['anon', 'authenticated', 'service_role']) r
     where has_function_privilege(r, to_regprocedure('public.' || f), 'execute'))
           and has_function_privilege('authenticated', 'public.zeus_ide_skapa(text,jsonb,uuid)', 'execute')
           and has_function_privilege('service_role', 'public.zeus_ide_skapa(text,jsonb,uuid)', 'execute')
           and not has_function_privilege('anon', 'public.zeus_ide_skapa(text,jsonb,uuid)', 'execute')
           and has_function_privilege('authenticated', 'public.zeus_ide_underlag_skicka(text,text)', 'execute')
           and not has_function_privilege('anon', 'public.zeus_ide_underlag_skicka(text,text)', 'execute')
           and not has_function_privilege('service_role', 'public.zeus_ide_underlag_skicka(text,text)', 'execute')
           and not has_function_privilege('authenticated', 'public.zeus_ide_fraga(uuid,text)', 'execute'),
         'Inga API-roller kan anropa 385:s funktioner; zeus_ide_skapa och zeus_ide_underlag_skicka har kvar sina rättigheter'
$$;
revoke all on function public.zeus_selftest_agaruppdrag_385() from public, anon, authenticated, service_role;
