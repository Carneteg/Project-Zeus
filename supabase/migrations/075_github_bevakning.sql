-- 075: Daglig GitHub-bevakning (Tobias beslut 2026-10-16).
--
-- Zeus går varje dag igenom GitHubs mest populära och snabbast växande
-- projekt och lägger upp till 3 med hög affärspotential som idéer. Varje idé
-- följer standardprocessen i 073: alla skills, Domaren och The board, och
-- Tobias beslutar. Alla licenser får föreslås; licensen står i idékortet och
-- vägs av skills och The board (Tobias val).
--
--   zeus_ideer.kalla       nytt värde github.
--   ide.github_per_dag     högst så här många GitHub-idéer per dygn (standard 3).
--   zeus_ide_skapa         ett bevakningsuppdrag märkt [GITHUB] ger kalla github,
--                          räknas mot dygnstaket och kräver kort.github (repo på
--                          github.com, licens, varför det trendar). Samma repo
--                          föreslås inte igen inom 90 dagar.
--   zeus_ide_fraga         rådets fråga visar GitHub-delen.
--   Schemat                GitHub-bevakning (daglig) 07:00.
-- Inga data tas bort eller skrivs över.

alter table zeus_ideer drop constraint zeus_ideer_kalla_check;
alter table zeus_ideer add constraint zeus_ideer_kalla_check check (kalla in ('bevakning', 'tobias', 'github'));
create index zeus_ideer_github_repo on zeus_ideer ((lower(kort #>> '{github,repo}'))) where kalla = 'github';

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('ide.github_per_dag', '3', '3', 'heltal', 0, 10, null, 'idéer',
   'Högst så här många idéer från den dagliga GitHub-bevakningen per dygn (075). Varje idé analyseras av rådet och The board.');

-- GitHub-delen av idékortet: repo på github.com, licens och varför det trendar.
create or replace function zeus_ide_github_fel(p_kort jsonb)
returns text language plpgsql immutable set search_path = public as $$
begin
  if jsonb_typeof(p_kort -> 'github') is distinct from 'object' then
    return 'en GitHub-idé behöver kort.github (repo, licens, trend)';
  end if;
  if coalesce(p_kort #>> '{github,repo}', '') !~ '^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/?$' then
    return 'kort.github.repo ska vara https://github.com/ägare/repo';
  end if;
  if length(btrim(coalesce(p_kort #>> '{github,licens}', ''))) < 2 then
    return 'kort.github.licens saknas (skriv "ingen licens" om repot saknar en)';
  end if;
  if length(btrim(coalesce(p_kort #>> '{github,trend}', ''))) < 10 then
    return 'kort.github.trend saknas: varför projektet är populärt eller växer, med siffror du har sett';
  end if;
  return null;
end $$;

create or replace function zeus_ide_skapa(p_titel text, p_kort jsonb, p_bevakning_task uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_titel text := btrim(coalesce(p_titel, ''));
  fel text := zeus_ide_kort_fel(p_kort);
  t agent_tasks;
  v_ws uuid;
  v_kalla text;
  v_id uuid;
  v_rad uuid;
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
    if not found or t.status not in ('claimed', 'running') or t.goal !~ '\[IDÉBEVAKNING\]' or t.schedule_id is null then
      raise exception 'zeus_spärr: idéer från bevakningen kommer bara från ett pågående bevakningsuppdrag';
    end if;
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
  if length(v_titel) < 3 or length(v_titel) > 200 then
    raise exception 'zeus_spärr: titeln ska vara 3–200 tecken';
  end if;
  if fel is not null then
    raise exception 'zeus_spärr: %', fel;
  end if;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, bevakning_task_id)
  values (v_ws, v_titel, p_kort, v_kalla, p_bevakning_task)
  returning id into v_id;
  perform set_config('zeus.ide_fn', '', true);
  v_rad := zeus_ide_rad_starta(v_id);
  return jsonb_build_object('ide_id', v_id, 'rad_id', v_rad, 'status', 'analys');
end $$;

-- 073:s fråga med GitHub-delen när idén kommer från GitHub.
create or replace function zeus_ide_fraga(p_ide uuid, p_tillagg text default null)
returns text language sql stable set search_path = public as $$
  select left(
    'IDÉ ATT BEDÖMA: ' || i.titel || E'\n\n'
    || coalesce('GitHub-projekt: ' || (i.kort #>> '{github,repo}') || E'\n'
                || 'Licens: ' || coalesce(i.kort #>> '{github,licens}', '') || E'\n'
                || 'Varför det trendar: ' || coalesce(i.kort #>> '{github,trend}', '') || E'\n'
                || 'Pröva särskilt: vad Zeus kan sälja kring projektet utan att utge sig för projektets upphovspersoner, '
                || 'vad licensen tillåter kommersiellt, och om affären håller om projektet slutar trenda.' || E'\n\n', '')
    || 'Problem: ' || coalesce(i.kort ->> 'problem', '') || E'\n'
    || 'Målgrupp: ' || coalesce(i.kort ->> 'malgrupp', '') || E'\n'
    || 'Belagd efterfrågan: ' || coalesce((select string_agg(coalesce(e ->> 'belagg', '') || ' (' || coalesce(e ->> 'kalla', '')
                                             || ', ' || coalesce(e ->> 'url', '') || ')', '; ')
                                           from jsonb_array_elements(i.kort -> 'efterfragan') e), '') || E'\n'
    || 'Konkurrenter: ' || coalesce(i.kort ->> 'konkurrenter', '') || E'\n'
    || 'Intäktsmodell: ' || coalesce(i.kort ->> 'intaktsmodell', '') || E'\n'
    || 'Kostnad: ' || coalesce(i.kort ->> 'kostnad', '') || E'\n'
    || 'Risker: ' || coalesce(i.kort ->> 'risker', '') || E'\n'
    || 'Stoppvillkor: ' || coalesce(i.kort ->> 'stoppvillkor', '') || E'\n'
    || coalesce(E'\nÄGARENS FRÅGA INFÖR DENNA ROND: ' || p_tillagg || E'\n', '')
    || E'\nBedöm om Zeus ska bygga, marknadsföra och sälja detta inom ett mandat och en budget som Tobias sätter.', 4000)
  from zeus_ideer i where i.id = p_ide
$$;

insert into agent_schedules (name, goal, run_at, run_dow, enabled, budget_gated, workspace_id)
values ('GitHub-bevakning (daglig)',
        '[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] Gå igenom GitHubs mest populära och snabbast växande projekt: '
        || 'https://github.com/trending (idag och veckan) och GitHubs sök-API för nya repon sorterade på stjärnor '
        || '(https://api.github.com/search/repositories?q=created:%3EÅÅÅÅ-MM-DD&sort=stars&order=desc, med datumet 30 dagar bakåt). '
        || 'Välj högst 3 projekt med HÖG AFFÄRSPOTENTIAL för en produkt som Zeus själv kan bygga, marknadsföra och sälja digitalt '
        || '(till exempel en hostad tjänst, mallar, integrationer, guider eller ett verktyg för en tydlig målgrupp). '
        || 'Lägg varje idé med idea_submit och fyll i github: repo, licens (som den står i repot, eller "ingen licens") och trend '
        || '(stjärnor, tillväxt eller annat du faktiskt har sett, med källa). Belägg efterfrågan med källor utöver stjärnorna '
        || '(issues, diskussioner, sökningar, konkurrenter med kunder). Hitta aldrig på siffror. Utge dig aldrig för projektets '
        || 'upphovspersoner. Varje idé analyseras sedan av rådet och The board, och Tobias beslutar; inget byggs, publiceras eller skickas härifrån.',
        '07:00', null, true, true, (select id from zeus_workspaces where slug = 'zeus'));

revoke execute on function zeus_ide_github_fel(jsonb) from public, anon;
revoke execute on function zeus_ide_skapa(text, jsonb, uuid) from public, anon;
grant execute on function zeus_ide_skapa(text, jsonb, uuid) to authenticated, service_role;
revoke execute on function zeus_ide_fraga(uuid, text) from public, anon, authenticated, service_role;
