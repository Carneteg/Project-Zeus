-- 211: självbygget. Zeus bygger små ändringar i sin egen kod (Carneteg/Project-Zeus) som en PR; CI körs,
-- granskaren läser diffen och ägaren mergar alltid själv via beslutskön (merge_pr, 183). Ingen automerge och
-- aldrig en push till main. Designen står i docs/plan/SJALVBYGGE.md.
--
-- Projektvägen (186/188) är oförändrad: zeus_projekt_repo_giltigt nekar fortfarande Carneteg och Project-Zeus,
-- och ett kundprojekt kan aldrig hamna i Zeus repo. Självbygget är en egen väg med egna villkor:
--
-- 1. zeus_projekt_infra.sjalv (ny kolumn, falsk för alla befintliga rader). En rad med sjalv måste ha exakt
--    repot Carneteg/Project-Zeus och sluggen project-zeus, och det finns högst en sådan rad.
-- 2. Zeus egen cell: board_projects "Zeus" (slug project-zeus, status pausad: bara ägaren aktiverar ett projekt,
--    B1) och dess rad i zeus_projekt_infra (sjalv, status klar). Läggs bara till om de saknas.
-- 3. Inställningarna sjalvbygge.pa (av från start) och sjalvbygge.budget_sek (500 kr). Cellen har inget mandat;
--    zeus_projekt_bygg_budget (133, kopierad i sin helhet) ger cellen sjalvbygge.budget_sek, och
--    zeus_byggplan_foresla (185, kopierad i sin helhet) godtar cellen som ett projekt med byggbudget.
-- 4. zeus_moln_nasta_bygge (210, kopierad i sin helhet): en order i cellen väljs bara när sjalvbygge.pa är på,
--    och bara för raden med sjalv och exakt Carneteg/Project-Zeus; övriga rader prövas som förut.
--    zeus_moln_workflow (188, kopierad i sin helhet) startar zeus-sjalvbygge.yml för en sådan order.
-- 5. Granskarens ja godkänner aldrig en order i cellen. zeus_sjalv_granskad(order, pr, head, motivering) låter
--    ordern stå kvar som granskas och lägger en fråga merge_pr i beslutskön (zeus_agarbeslut_skapa_v2, 203) med
--    rekommendation, risk, vid ja och vid nej. Kopplingen fråga, order, PR och granskad head ligger i den nya
--    tabellen zeus_sjalvbygge_pr. Triggern zeus_byggorder_sjalv_guard nekar status godkand för en order i cellen
--    utom från zeus_sjalv_mergad.
-- 6. zeus_sjalv_mergad(order, sha) (bara service_role): efter ägarens ja och en merge av exakt den granskade
--    headen (scripts/agarbeslut_verkstall.py) blir ordern godkand, 209:s trigger sätter verifierad_sha och nästa
--    order skapas som vid ett vanligt godkännande (zeus_byggorder_nasta). Samma anrop igen gör ingenting.
-- 7. Nej, misslyckad eller inaktuell på frågan (triggern zeus_sjalv_svar): nej och misslyckad underkänner ordern
--    och ger en rättning som 185:s granskning (högst bygge.max_rattningar, sedan stoppad); inaktuell (PR:en
--    mergades eller stängdes utanför kön) stoppar ordern.
-- 8. zeus_selftest_sjalvbygge().
--
-- Inga befintliga rader ändras eller tas bort. Kör: select * from zeus_selftest_sjalvbygge();

-- ================================================================ 1. kolumnen

alter table zeus_projekt_infra add column if not exists sjalv boolean not null default false;
alter table zeus_projekt_infra drop constraint if exists zeus_projekt_infra_sjalv_repo;
alter table zeus_projekt_infra add constraint zeus_projekt_infra_sjalv_repo
  check (not sjalv or (repo = 'Carneteg/Project-Zeus' and slug = 'project-zeus'));
create unique index if not exists zeus_projekt_infra_en_sjalv on zeus_projekt_infra (sjalv) where sjalv;

-- ================================================================ 3. inställningarna

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('sjalvbygge.pa', 'false', 'false', 'bool', null, null, null, null,
   'På: molnet bygger ordrar i Zeus egen cell som PR:er i Carneteg/Project-Zeus (211). Ägaren mergar alltid själv i beslutskön. Av: inga självbyggen startas.'),
  ('sjalvbygge.budget_sek', '500', '500', 'heltal', 0, 5000, null, 'kr',
   'Byggbudgeten för Zeus egen cell (211). Cellen har inget mandat; den här budgeten gäller i stället.')
on conflict (nyckel) do nothing;

-- ================================================================ 2. Zeus egen cell

insert into board_projects (name, thesis, status, slug, next_action)
values ('Zeus', 'Zeus bygger små ändringar i sin egen kod som PR:er som ägaren mergar (211).', 'pausad', 'project-zeus',
        'Ägaren aktiverar cellen och godkänner en byggplan när självbygget ska användas.')
on conflict (slug) do nothing;

insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, service, code, sjalv)
select p.id, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', null, null, true
  from board_projects p
 where p.slug = 'project-zeus'
   and not exists (select 1 from zeus_projekt_infra i where i.sjalv)
on conflict (project_id) do nothing;

-- 133:s funktion, kopierad i sin helhet; tillägget är att Zeus egen cell (utan mandat) får sjalvbygge.budget_sek.
create or replace function zeus_projekt_bygg_budget(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(
    (select m.budget_bygge_sek + coalesce((select sum(h.belopp_sek) from zeus_projekt_budgethojningar h
                                           where h.project_id = m.project_id), 0)
       from zeus_projektmandat m where m.project_id = p_projekt),
    -- 211: Zeus egen cell har inget mandat; budgeten är inställningen sjalvbygge.budget_sek.
    (select coalesce((zeus_installning('sjalvbygge.budget_sek') #>> '{}')::numeric, 0)
       from zeus_projekt_infra i
      where i.project_id = p_projekt and i.sjalv and i.repo = 'Carneteg/Project-Zeus'))
$$;
revoke execute on function zeus_projekt_bygg_budget(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_bygg_budget(uuid) to service_role;

-- 185:s funktion, kopierad i sin helhet; tillägget är att Zeus egen cell räknas som ett projekt med byggbudget.
create or replace function zeus_byggplan_foresla(p_projekt uuid, p_delar jsonb, p_motivering text,
                                                 p_task uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  summa numeric;
  kvar numeric;
  v_version int;
  v_sha text;
  v_id uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus föreslår en byggplan';
  end if;
  if not exists (select 1 from board_projects p join zeus_projektmandat m on m.project_id = p.id
                 where p.id = p_projekt and p.status = 'aktiv' and m.budget_bygge_sek > 0)
     -- 211: Zeus egen cell har ingen idé och inget mandat, men en byggbudget (sjalvbygge.budget_sek).
     and not exists (select 1 from board_projects p join zeus_projekt_infra i on i.project_id = p.id
                     where p.id = p_projekt and p.status = 'aktiv' and i.sjalv and i.repo = 'Carneteg/Project-Zeus'
                       and coalesce(zeus_projekt_bygg_budget(p.id), 0) > 0) then
    raise exception 'zeus_spärr: projektet är inte aktivt eller saknar byggbudget';
  end if;
  summa := zeus_byggplan_kontroll(p_delar);
  kvar := zeus_byggplan_kvar(p_projekt);
  if summa > kvar then
    raise exception 'zeus_spärr: planen kostar % kr men bara % kr återstår av byggbudgeten', summa, round(kvar, 2);
  end if;
  select coalesce(max(version), 0) + 1 into v_version from zeus_byggplaner where project_id = p_projekt;
  v_sha := encode(sha256(convert_to(p_projekt::text || '|' || v_version || '|' || p_delar::text, 'UTF8')), 'hex');
  perform set_config('zeus.byggorder_fn', '1', true);
  -- Ett äldre förslag som inte har beslutats ersätts. En godkänd plan gäller tills ägaren godkänner en ny.
  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
   where project_id = p_projekt and status = 'forslag';
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering, foreslagen_av_task)
  values (p_projekt, v_version, p_delar, summa, v_sha, btrim(coalesce(p_motivering, '')), p_task)
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  return jsonb_build_object('plan_id', v_id, 'version', v_version, 'sha256', v_sha, 'total_sek', summa);
end $$;
revoke all on function zeus_byggplan_foresla(uuid, jsonb, text, uuid) from public, anon, authenticated;
grant execute on function zeus_byggplan_foresla(uuid, jsonb, text, uuid) to service_role;

-- ================================================================ 4. urval och workflow

-- 210:s urval, kopierat i sin helhet; tillägget är att Zeus egen cell väljs bara när självbygget är på och bara för
-- raden med sjalv och exakt Carneteg/Project-Zeus. Övriga rader prövas som förut (zeus_projekt_repo_giltigt).
create or replace function zeus_moln_nasta_bygge()
returns uuid language sql stable security definer set search_path = public as $$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and ((not i.sjalv and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug))
        -- 211: självbygget, bara Zeus egen cell och bara när ägaren har slagit på det
        or (i.sjalv and i.repo = 'Carneteg/Project-Zeus'
            and coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)))
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad'
    and not zeus_projekt_pausar(o.project_id)  -- 210: ingen ny körning när projektet pausas
    and o.bygg_modell is not null and o.granskare_modell is not null
    and zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)
    and zeus_modell_anropbar(o.granskare_leverantor, o.granskare_modell)
    and case
          when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
          else t.status = 'pending'
               and not coalesce(t.i_felko, false)
               and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
               and not exists (select 1 from zeus_moln_korningar k
                                where k.task_id = t.id and k.forsok = t.forsok and not zeus_moln_omforsokbar(k.orsak)
                                  and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                                               where e.task_id = t.id and e.event_type = 'felko_kor_igen'),
                                                              '-infinity'::timestamptz))
        end
  order by o.created_at
  limit 1
$$;

revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated;

-- 188:s val av workflow, kopierat i sin helhet; tillägget är att en order i Zeus egen cell startar självbygget.
create or replace function zeus_moln_workflow(p_korning uuid)
returns text language sql stable security definer set search_path = public as $$
  select case when k.byggorder_id is null then 'zeus-cloud-run.yml'
              -- 211: Zeus egen cell byggs av zeus-sjalvbygge.yml, aldrig av projektflödet
              when exists (select 1 from zeus_byggorder o join zeus_projekt_infra i on i.project_id = o.project_id
                            where o.id = k.byggorder_id and i.sjalv and i.repo = 'Carneteg/Project-Zeus')
                then 'zeus-sjalvbygge.yml'
              else 'zeus-project-build.yml' end
  from zeus_moln_korningar k where k.id = p_korning
$$;
revoke all on function zeus_moln_workflow(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 5. PR:en väntar på ägaren

create table if not exists zeus_sjalvbygge_pr (
  id bigint generated always as identity primary key,
  order_id uuid not null references zeus_byggorder(id),
  agarbeslut_id uuid not null unique references zeus_agarbeslut(id),
  pr_nummer int not null check (pr_nummer > 0),
  head_sha text not null check (head_sha ~ '^[0-9a-f]{40}$'),
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_sjalvbygge_pr_order on zeus_sjalvbygge_pr (order_id);
alter table zeus_sjalvbygge_pr enable row level security;
drop policy if exists zeus_sjalvbygge_pr_agaren_laser on zeus_sjalvbygge_pr;
create policy zeus_sjalvbygge_pr_agaren_laser on zeus_sjalvbygge_pr for select to authenticated
  using (public.is_admin());
-- Bara databasens funktioner skriver; ägaren och verkställaren (service_role) läser.
revoke all on zeus_sjalvbygge_pr from public, anon, authenticated, service_role;
grant select on zeus_sjalvbygge_pr to authenticated, service_role;

-- En order i Zeus egen cell blir godkänd bara genom zeus_sjalv_mergad (ägarens ja och en merge).
create or replace function zeus_byggorder_sjalv_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'godkand' and old.status is distinct from 'godkand'
     and coalesce(current_setting('zeus.sjalv_mergad_fn', true), '') <> '1'
     and exists (select 1 from zeus_projekt_infra i where i.project_id = new.project_id and i.sjalv) then
    raise exception 'zeus_spärr: en order i Zeus egen cell godkänns bara när ägaren har mergat PR:en (211)';
  end if;
  return new;
end $$;
revoke all on function zeus_byggorder_sjalv_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_byggorder_sjalv_guard on zeus_byggorder;
create trigger zeus_byggorder_sjalv_guard before update of status on zeus_byggorder
  for each row execute function zeus_byggorder_sjalv_guard();

-- Granskaren godkände en order i Zeus egen cell: ordern står kvar som granskas och ägaren får frågan om merge.
create or replace function zeus_sjalv_granskad(p_order uuid, p_pr int, p_head text, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_motiv text := btrim(regexp_replace(coalesce(p_motivering, ''), '\s+', ' ', 'g'));
  v_fraga uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus granskning lämnar en självbyggd PR till ägaren';
  end if;
  if p_pr is null or p_pr <= 0 or p_head is null or p_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: PR-nummer och head (40 tecken hex) ska anges';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera granskningen (10–2000 tecken)';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte';
  end if;
  if not exists (select 1 from zeus_projekt_infra i where i.project_id = o.project_id and i.sjalv
                   and i.repo = 'Carneteg/Project-Zeus') then
    raise exception 'zeus_spärr: ordern hör inte till Zeus egen cell';
  end if;
  if exists (select 1 from zeus_sjalvbygge_pr s join zeus_agarbeslut a on a.id = s.agarbeslut_id
              where s.order_id = o.id and a.status in ('vantar', 'ja')) then
    raise exception 'zeus_spärr: ordern har redan en öppen fråga om merge';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set pr_nummer = p_pr, head_sha = p_head, uppdaterad_at = now(),
         utfall = left('Granskaren godkände PR #' || p_pr || '; väntar på ägarens merge. ' || v_motiv, 2000)
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  v_fraga := zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'merge_pr',
    'rubrik', left('Merga Zeus självbygge: del ' || o.del_nr || ', ' || o.titel, 200),
    'forklaring', left('Zeus har byggt del ' || o.del_nr || ' (' || o.titel || ') i sin egen kod som PR #' || p_pr
                       || ' i Carneteg/Project-Zeus. CI är grön och granskaren godkände: ' || v_motiv, 4000),
    'vid_ja', 'PR #' || p_pr || ' squash-mergas till main när CI är grön på exakt den granskade headen ('
              || left(p_head, 7) || '). Delen blir godkänd och nästa del planeras.',
    'vid_nej', 'PR:en mergas inte. Delen underkänns och Zeus gör en rättning med din kommentar (högst '
               || coalesce(zeus_installning('bygge.max_rattningar') #>> '{}', '2') || ' gånger), annars stoppas delen.',
    'rekommendation', 'Läs diffen i PR:en. Ja om ändringen gör det ordern säger; CI och granskaren har redan godkänt den.',
    'risk', 'Ändringen går in i Zeus egen kod (sites-admin, docs, cloud eller tests). Arbetsflöden, migrationer, '
            || 'nycklar och självbyggets egen spärr kan självbygget aldrig ändra.',
    'alternativ', jsonb_build_array('Ja: merga PR:en', 'Nej: underkänn och låt Zeus rätta'),
    'pr_nummer', p_pr, 'project_id', o.project_id, 'kostnad_sek', o.kostnad_sek, 'fragat_av', 'sjalvbygge'));
  update zeus_agarbeslut set lank = 'https://github.com/Carneteg/Project-Zeus/pull/' || p_pr where id = v_fraga;
  insert into zeus_sjalvbygge_pr (order_id, agarbeslut_id, pr_nummer, head_sha)
  values (o.id, v_fraga, p_pr, p_head);
  return jsonb_build_object('status', 'granskas', 'fraga', v_fraga, 'pr_nummer', p_pr);
end $$;
revoke all on function zeus_sjalv_granskad(uuid, int, text, text) from public, anon, authenticated;
grant execute on function zeus_sjalv_granskad(uuid, int, text, text) to service_role;

-- ================================================================ 6. ägaren har mergat

create or replace function zeus_sjalv_mergad(p_order uuid, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  s zeus_sjalvbygge_pr;
  v_svar text;
  v_nasta uuid;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara verkställaren rapporterar en merge';
  end if;
  if p_sha is null or p_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha ska vara 40 tecken hex';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  if not exists (select 1 from zeus_projekt_infra i where i.project_id = o.project_id and i.sjalv
                   and i.repo = 'Carneteg/Project-Zeus') then
    raise exception 'zeus_spärr: ordern hör inte till Zeus egen cell';
  end if;
  -- Samma merge rapporterad igen (verkställaren körde om efter ett avbrott): ingenting ändras.
  if o.status = 'godkand' and o.verifierad_sha = p_sha then
    return jsonb_build_object('status', 'godkand', 'verifierad_sha', o.verifierad_sha, 'redan', true);
  end if;
  if o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte (%)', o.status;
  end if;
  select x.* into s from zeus_sjalvbygge_pr x where x.order_id = o.id order by x.id desc limit 1;
  select a.status into v_svar from zeus_agarbeslut a where a.id = s.agarbeslut_id;
  if s.id is null or v_svar is distinct from 'ja' then
    raise exception 'zeus_spärr: ägaren har inte sagt ja till merge av ordern';
  end if;
  if s.head_sha <> p_sha then
    raise exception 'zeus_spärr: den mergade headen är inte den som granskades';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  perform set_config('zeus.sjalv_mergad_fn', '1', true);
  update zeus_byggorder
     set status = 'godkand', pr_nummer = s.pr_nummer, head_sha = p_sha, uppdaterad_at = now(),
         utfall = left('Ägaren mergade PR #' || s.pr_nummer || ' efter grön CI på ' || left(p_sha, 7) || '. '
                       || coalesce(o.utfall, ''), 2000)
   where id = o.id;
  perform set_config('zeus.sjalv_mergad_fn', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  v_nasta := zeus_byggorder_nasta(o.project_id);
  return jsonb_build_object('status', 'godkand',
                            'verifierad_sha', (select verifierad_sha from zeus_byggorder where id = o.id),
                            'nasta_order', v_nasta);
end $$;
revoke all on function zeus_sjalv_mergad(uuid, text) from public, anon, authenticated;
grant execute on function zeus_sjalv_mergad(uuid, text) to service_role;

-- ================================================================ 7. nej, misslyckad eller inaktuell

-- Nej eller misslyckad: ordern underkänns och får en rättning som i 185:s granskning (högst bygge.max_rattningar,
-- sedan stoppad). Inaktuell (PR:en mergades eller stängdes utanför kön): ordern stoppas, inget verifieras.
create or replace function zeus_sjalv_svar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvbygge_pr;
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_motiv text;
begin
  select * into s from zeus_sjalvbygge_pr where agarbeslut_id = new.id;
  if not found then
    return null;
  end if;
  select * into o from zeus_byggorder where id = s.order_id for update;
  if o.id is null or o.status <> 'granskas' then
    return null;
  end if;
  v_motiv := left(case new.status
                    when 'nej' then 'Ägaren sa nej till merge av PR #' || s.pr_nummer
                                    || coalesce(': ' || new.kommentar, '.')
                    when 'misslyckad' then 'PR #' || s.pr_nummer || ' kunde inte mergas: '
                                           || coalesce(new.resultat, 'okänd orsak')
                    else 'PR #' || s.pr_nummer || ' mergades eller stängdes utanför beslutskön; inget är verifierat.'
                  end, 2000);
  perform set_config('zeus.byggorder_fn', '1', true);
  if new.status = 'inaktuell' then
    update zeus_byggorder set status = 'stoppad', utfall = v_motiv, uppdaterad_at = now() where id = o.id;
  else
    update zeus_byggorder set status = 'underkand', utfall = v_motiv, uppdaterad_at = now() where id = o.id;
    if o.forsok < v_max and o.budget_sek <= zeus_byggplan_kvar(o.project_id) then
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar,
                                  sokvagar, budget_sek)
      values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
              left(o.mal || E'\n\nRättning ' || (o.forsok + 1) || ' av ' || v_max || '. ' || v_motiv, 4000),
              o.klart_nar, o.sokvagar, o.budget_sek);
    else
      update zeus_byggorder set status = 'stoppad', uppdaterad_at = now() where id = o.id;
    end if;
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
  return null;
end $$;
revoke all on function zeus_sjalv_svar() from public, anon, authenticated, service_role;
drop trigger if exists zeus_sjalv_svar on zeus_agarbeslut;
create trigger zeus_sjalv_svar after update of status on zeus_agarbeslut
  for each row when (new.fragat_av = 'sjalvbygge' and new.status in ('nej', 'misslyckad', 'inaktuell')
                     and old.status in ('vantar', 'ja'))
  execute function zeus_sjalv_svar();

-- ================================================================ 8. självtest

-- Kör: select * from zeus_selftest_sjalvbygge();  Allt rullas tillbaka.
create or replace function zeus_selftest_sjalvbygge()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  zc uuid; o uuid; o2 uuid; v_task uuid; v_k uuid; v_moln uuid; q uuid; q2 uuid;
  r jsonb; msg text; standard_pa jsonb;
  bl text; bm text; gl text; gm text;
  sha1 text := repeat('e', 40);
  sha2 text := repeat('f', 40);
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Prov ett', 'mal', 'En rad i en dokumentfil om självbygget.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('docs/plan/sjalv-prov.md'),
                       'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Prov två', 'mal', 'En rad till i samma dokumentfil.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('docs/plan/sjalv-prov.md'),
                       'uppskattad_sek', 5));
begin
  begin
    select i.project_id into zc from zeus_projekt_infra i where i.sjalv;
    select standard into standard_pa from zeus_installningar where nyckel = 'sjalvbygge.pa';

    -- 1. Cellen, budgeten och inställningen som migrationen lade dem.
    test := 'Zeus egen cell finns med exakt repo, budget 500 kr och självbygget av från start';
    ok := zc is not null
          and (select name = 'Zeus' and slug = 'project-zeus' from board_projects where id = zc)
          and (select repo = 'Carneteg/Project-Zeus' and status = 'klar' from zeus_projekt_infra where project_id = zc)
          and standard_pa = 'false'::jsonb
          and (select standard from zeus_installningar where nyckel = 'sjalvbygge.budget_sek') = '500'::jsonb
          and zeus_projekt_bygg_budget(zc) = 500;
    detalj := 'budget ' || coalesce(zeus_projekt_bygg_budget(zc)::text, 'ingen'); return next;

    -- Utgångsläge som i 190: bara zeus-cloud påslagen, molnet på, inget riktigt anrop till GitHub.
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where enabled;
    select id into v_moln from agent_workers where name = 'zeus-cloud';
    if v_moln is null then
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
      returning id into v_moln;
    else
      update agent_workers set enabled = true where id = v_moln;
    end if;
    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
    update zeus_installningar set varde = 'false'
     where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet', 'sjalvbygge.pa', 'bygge.planera_auto');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    -- Ägaren aktiverar cellen och godkänner en plan i två delar.
    update board_projects set status = 'aktiv' where id = zc;
    r := zeus_byggplan_foresla(zc, delar, 'Selftest 211: två små delar i Zeus egen kod.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 211: modellval.');
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = zc;
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov211'
     where status = 'startad';
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov211'
     where status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;
    update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'bygge.molnet');

    -- 2. Projektvägen nekar fortfarande Zeus repo, även med organisationen Carneteg.
    msg := null;
    if zeus_projekt_repo_giltigt('Carneteg/Project-Zeus', 'project-zeus') then msg := 'repo godtogs (zeus-projekt-prov)'; end if;
    update zeus_installningar set varde = '"Carneteg"' where nyckel = 'projekt.github_org';
    if zeus_projekt_repo_giltigt('Carneteg/Project-Zeus', 'project-zeus') or zeus_projekt_repo_giltigt('Carneteg/project-zeus', 'project-zeus') then
      msg := coalesce(msg || '; ', '') || 'repo godtogs med organisationen Carneteg';
    end if;
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    begin
      update zeus_projekt_infra set repo = 'Carneteg/annat' where project_id = zc;
      msg := coalesce(msg || '; ', '') || 'en självrad fick ett annat repo';
    exception when check_violation then null;
    end;
    test := 'projektvägen nekar Carneteg/Project-Zeus och en självrad kan bara peka på Zeus repo';
    ok := msg is null; detalj := msg; return next;

    -- 3. Självbygget av: ingen order i cellen väljs, fast bygge.molnet är på.
    test := 'sjalvbygge.pa av: ingen självorder väljs eller startas';
    ok := zeus_moln_nasta_bygge() is null and zeus_moln_begar_intern() is null
          and not exists (select 1 from zeus_moln_korningar where byggorder_id = o);
    detalj := null; return next;

    -- 4. På: ordern väljs och körningen startar självbyggets workflow. Utan sjalv väljs raden inte alls.
    update zeus_installningar set varde = 'true' where nyckel = 'sjalvbygge.pa';
    msg := null;
    if zeus_moln_nasta_bygge() is distinct from o then msg := 'ordern valdes inte'; end if;
    update zeus_projekt_infra set sjalv = false where project_id = zc;
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'raden utan sjalv valdes'; end if;
    update zeus_projekt_infra set sjalv = true where project_id = zc;
    v_k := zeus_moln_begar_intern();
    if v_k is null or zeus_moln_workflow(v_k) <> 'zeus-sjalvbygge.yml'
       or (select byggorder_id from zeus_moln_korningar where id = v_k) is distinct from o then
      msg := coalesce(msg || '; ', '') || 'körningen går inte till zeus-sjalvbygge.yml: ' || coalesce(zeus_moln_workflow(v_k), 'ingen');
    end if;
    test := 'sjalvbygge.pa på: ordern väljs och körningen startar zeus-sjalvbygge.yml';
    ok := msg is null; detalj := coalesce(msg, zeus_moln_workflow(v_k)); return next;

    -- 5. Granskarens ja godkänner inte: ordern står kvar som granskas och ägaren får frågan.
    select task_id into v_task from zeus_byggorder where id = o;
    perform zeus_byggorder_starta(o, v_task);
    perform zeus_byggorder_inlamnad(o, 1.5);
    perform set_config('request.jwt.claims', agent_claims, true);
    r := zeus_sjalv_granskad(o, 4711, sha1, 'Selftest 211: granskaren godkände och CI är grön.');
    q := (r ->> 'fraga')::uuid;
    msg := null;
    if (select status from zeus_byggorder where id = o) <> 'granskas'
       or (select verifierad_sha from zeus_byggorder where id = o) is not null then
      msg := 'ordern lämnade granskas eller fick verifierad sha utan merge';
    end if;
    if not exists (select 1 from zeus_agarbeslut a where a.id = q and a.typ = 'merge_pr' and a.pr_nummer = 4711
                     and a.status = 'vantar' and a.fragat_av = 'sjalvbygge' and a.rekommendation is not null
                     and a.vid_ja like 'PR #4711 squash-mergas%' and a.vid_nej like 'PR:en mergas inte%'
                     and a.lank = 'https://github.com/Carneteg/Project-Zeus/pull/4711' and a.project_id = zc) then
      msg := coalesce(msg || '; ', '') || 'frågan om merge saknas eller är fel';
    end if;
    begin
      perform zeus_byggorder_granskad(o, true, 'Selftest 211: ett vanligt godkännande ska nekas.');
      msg := coalesce(msg || '; ', '') || 'zeus_byggorder_granskad godkände en självorder';
    exception when others then
      if sqlerrm not like '%mergat PR:en%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      perform zeus_sjalv_mergad(o, sha1);
      msg := coalesce(msg || '; ', '') || 'merge godtogs utan ägarens ja';
    exception when others then
      if sqlerrm not like '%inte sagt ja%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'granskarens ja ger ingen godkänd order, bara en fråga merge_pr till ägaren';
    ok := msg is null and (select status from zeus_byggorder where id = o) = 'granskas'; detalj := msg; return next;

    -- 6. Ägarens ja och en merge av exakt den granskade headen: godkänd, verifierad sha och nästa del.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(q, 'ja', null);
    msg := null;
    begin
      perform zeus_sjalv_mergad(o, sha1);
      msg := 'ägaren kunde rapportera en merge själv';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_sjalv_mergad(o, sha2);
      msg := coalesce(msg || '; ', '') || 'en annan head än den granskade godtogs';
    exception when others then
      if sqlerrm not like '%inte den som granskades%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    r := zeus_sjalv_mergad(o, sha1);
    o2 := (r ->> 'nasta_order')::uuid;
    if (select status || '|' || verifierad_sha || '|' || pr_nummer from zeus_byggorder where id = o)
       is distinct from 'godkand|' || sha1 || '|4711' then
      msg := coalesce(msg || '; ', '') || 'ordern blev inte godkänd med verifierad sha';
    end if;
    if o2 is null or (select del_nr from zeus_byggorder where id = o2) <> 2 then
      msg := coalesce(msg || '; ', '') || 'nästa del skapades inte';
    end if;
    if not coalesce((zeus_sjalv_mergad(o, sha1) ->> 'redan')::boolean, false) then
      msg := coalesce(msg || '; ', '') || 'samma merge två gånger var inte en no-op';
    end if;
    test := 'zeus_sjalv_mergad efter ägarens ja: godkänd, verifierad_sha och nästa del';
    ok := msg is null; detalj := coalesce(msg, 'verifierad ' || left(sha1, 7)); return next;

    -- 7. Ägarens nej: ordern underkänns och Zeus gör en rättning; ingen verifierad sha.
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_starta(o2, null);
    perform zeus_byggorder_inlamnad(o2, 1.0);
    perform set_config('request.jwt.claims', agent_claims, true);
    q2 := (zeus_sjalv_granskad(o2, 4712, sha2, 'Selftest 211: granskaren godkände del två.') ->> 'fraga')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(q2, 'nej', 'Fel rubrik i filen.');
    perform set_config('request.jwt.claims', '', true);
    test := 'ägarens nej underkänner ordern och ger en rättning med kommentaren';
    ok := (select status = 'underkand' and verifierad_sha is null and utfall like 'Ägaren sa nej till merge av PR #4712: Fel rubrik%'
             from zeus_byggorder where id = o2)
          and exists (select 1 from zeus_byggorder x where x.foregaende = o2 and x.forsok = 1 and x.status = 'planerad'
                        and x.mal like '%Fel rubrik i filen.%');
    detalj := (select status from zeus_byggorder where id = o2); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.sjalv_mergad_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_sjalvbygge() from public, anon, authenticated;
grant execute on function zeus_selftest_sjalvbygge() to service_role;
