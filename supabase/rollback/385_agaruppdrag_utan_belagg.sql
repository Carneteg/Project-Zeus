-- Återställ 385: zeus_ide_skapa får tillbaka 148:s, zeus_ide_underlag_skicka 110:s och zeus_ide_fraga 126:s definition
-- ordagrant, och 385:s funktioner tas bort. Inget annat objekt ändras. Idéer som skapats under 385 (med antaganden.efterfragan) och deras
-- underlag bevaras som historik; de går vidare som vanliga idéer. Ett nytt ägarunderlag med tom efterfrågan nekas igen,
-- som före 385.
do $kontroll$
begin
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_ide_skapa(text,jsonb,uuid)')) is distinct from '790c7994d00f72b4c3c8d8c36ece5104' then
    raise exception '385 rollback: okänd källa för zeus_ide_skapa';
  end if;
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_ide_underlag_skicka(text,text)')) is distinct from '60a3ba269daef67e3a526dc185f64aee' then
    raise exception '385 rollback: okänd källa för zeus_ide_underlag_skicka';
  end if;
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_ide_fraga(uuid,text)')) is distinct from '505f8154d1ae9249192321847f73f1a1' then
    raise exception '385 rollback: okänd källa för zeus_ide_fraga';
  end if;
end
$kontroll$;

-- 148:s definition ordagrant (rättigheterna behålls av create or replace).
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
  values (v_ws, v_titel, p_kort, v_kalla, p_bevakning_task)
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
-- 110:s definition ordagrant (rättigheterna behålls av create or replace). Uppdrag som skapats under 385 behåller sin text.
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
          || 'eller ur egen sökning på webben; hitta aldrig på efterfrågan, kunder eller siffror. Belagd efterfrågan kräver '
          || 'källor som du faktiskt har sett, med url. Hittar du inte belägg för ett fält: anropa idea_incomplete med de '
          || 'fält som saknas i stället. Inget byggs, publiceras eller skickas.',
          v_ws, 'ide_underlag')
  returning id into v_task;
  update zeus_ide_underlag set task_id = v_task where id = v_id;
  perform set_config('zeus.ideunderlag_fn', '', true);
  return jsonb_build_object('underlag_id', v_id, 'task_id', v_task, 'status', 'vantar');
end $$;

-- 126:s definition ordagrant (rättigheterna behålls av create or replace).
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
    || case when (i.sig ->> 'kundproblem')::int = 0 and (i.sig ->> 'betalningsvilja')::int = 0
            then 'Idén saknar belägg för både kundproblem och betalningsvilja; rekommendera inte KÖR, och säg vad som behöver beläggas. '
            when (i.sig ->> 'betalningsvilja')::int = 0
            then 'Idén saknar belägg för betalningsvilja; säg det och vad som behöver beläggas före ett bygge. '
            else '' end || E'\n'
    || coalesce(E'\nÄGARENS FRÅGA INFÖR DENNA ROND: ' || p_tillagg || E'\n', '')
    || E'\nBedöm om Zeus ska bygga, marknadsföra och sälja detta inom ett mandat och en budget som Tobias sätter.', 4000)
  from i
$$;

drop function if exists public.zeus_selftest_agaruppdrag_385();
drop function if exists public.zeus_ide_agarkort_fel_385(jsonb);
drop function if exists public.zeus_ide_agarkort_385(jsonb);
drop function if exists public.zeus_efterfragan_antagande_385();
