-- X5: ett publiceringsmandat får inte skapa eller välja ett repo.
-- Byggplansspåret (186) skapar projektets egen infrastruktur före byggplatsen.
-- Samma gamla startväg för befintliga delade projekt och fixturer som väljer den vägen.
create function public.zeus_starta_delat_projekt_374(p_projekt uuid, p_budget numeric)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_slug text;
begin
  select coalesce(slug, zeus_projekt_slug(name)) into v_slug from board_projects where id = p_projekt;
  perform set_config('zeus.projekt_fn', '1', true);
  update board_projects set slug = v_slug where id = p_projekt and slug is null;
  insert into zeus_projektbyggen (project_id, slug) values (p_projekt, v_slug)
  on conflict (project_id) do nothing;
  update zeus_workspaces set monthly_budget_sek = monthly_budget_sek + p_budget where slug = 'projekt';
  perform set_config('zeus.projekt_fn', '', true);
  perform zeus_projekt_uppdrag(p_projekt, 'bygg');
end $$;
revoke all on function public.zeus_starta_delat_projekt_374(uuid,numeric) from public, anon, authenticated, service_role;

do $migration374$
declare
  v text;
  v_grind constant text := $kod$  -- 374: den lokala byggaren arbetar bara i det delade repot.
  if p_typ = 'bygg' and not exists (
    select 1 from zeus_projekt_infra i where i.project_id = p_projekt
      and i.repo = 'Carneteg/zeus-produkter' and not i.sjalv and not i.importerad
  ) then
    return null;
  end if;
$kod$;
begin
  v := pg_get_functiondef('public.zeus_projekt_folj_mandat()'::regprocedure);
  if md5(v) <> '3d6a6bb88a2e4a361077026790b88d8f' then
    raise exception '374: zeus_projekt_folj_mandat har okänd källa';
  end if;
  v := $definition$create or replace function public.zeus_projekt_folj_mandat()
    returns trigger language plpgsql security definer set search_path = public as $function$
begin
  if 'publicera' = any(new.mandat) and new.budget_bygge_sek > 0 and exists (
    select 1 from zeus_projekt_infra i where i.project_id = new.project_id
      and i.repo = 'Carneteg/zeus-produkter' and not i.sjalv and not i.importerad
  ) then
    perform zeus_starta_delat_projekt_374(new.project_id, new.budget_bygge_sek);
  end if;
  return new;
end $function$;$definition$;
  execute v;

  v := pg_get_functiondef('public.zeus_projekt_uppdrag(uuid,text)'::regprocedure);
  if md5(v) <> '9d7d9fae6d9ce7c7abe5208220f52b2f' then
    raise exception '374: zeus_projekt_uppdrag har okänd källa';
  end if;
  v := replace(v, $kod$  select * into b from zeus_projektbyggen where project_id = p_projekt;$kod$,
    v_grind || $kod$  select * into b from zeus_projektbyggen where project_id = p_projekt;$kod$);
  execute v;
end
$migration374$;

-- Historiska självtest som provar den lokala byggaren väljer dess repo uttryckligen.
create function public.zeus_testdata_delat_projekt_fixtur_374(p_projekt uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into zeus_projekt_infra (project_id, slug, repo, team_id)
    select id, coalesce(slug, zeus_projekt_slug(name)), 'Carneteg/zeus-produkter',
           coalesce(nullif(zeus_installning('projekt.vercel_team') #>> '{}', ''), 'team_PuWBYrjpPCi6WVCNAvUazNJY')
     from board_projects where id=p_projekt;
  perform zeus_starta_delat_projekt_374(p_projekt, (select budget_bygge_sek from zeus_projektmandat where project_id=p_projekt));
end $$;
revoke all on function public.zeus_testdata_delat_projekt_fixtur_374(uuid) from public, anon, authenticated, service_role;

do $prov374$
declare
  r record;
  v text;
begin
  for r in select * from (values
    ('zeus_selftest_komponenter()', '1b555e5bcd3a46b60bf7030350190f2c', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_mandatregler()', 'ef8716a2ff8317b4605248e859b563e8', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_projekt_budget_forlopp()', 'c8fa5fe818daaed4cac2c4e7e3b0e0cc', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_projekt_infrastruktur()', '7da7d921bfb7ea8aaba9ba0c89601bb8', $kod$pid:=(s->>'project_id')::uuid;$kod$, $kod$pid:=(s->>'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_projekt_produktkrav()', 'd1adea930420851826615b1ceaa5d997', $kod$      if n = 1 then pa := (svar ->> 'project_id')::uuid; else pb := (svar ->> 'project_id')::uuid; end if;$kod$, $kod$      if n = 1 then pa := (svar ->> 'project_id')::uuid; else pb := (svar ->> 'project_id')::uuid; end if;
    perform zeus_testdata_delat_projekt_fixtur_374((svar ->> 'project_id')::uuid);$kod$),
    ('zeus_selftest_projekt_tillagg()', '35cb1cd2de06cb557eb30ee6e583c55f', $kod$             else pr := (svar ->> 'project_id')::uuid; end case;$kod$, $kod$             else pr := (svar ->> 'project_id')::uuid; end case;
    perform zeus_testdata_delat_projekt_fixtur_374((svar ->> 'project_id')::uuid);$kod$),
    ('zeus_selftest_projektbygge()', '4dddf92c36fce73a584b57aecffece97', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_arbetsfordelare_364()', '9430033273e70e3634cdfb45eef0d032', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_besok()', '2bb6c5950f3b003742ec95ccc17644f0', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_forsaljning()', 'ca64daf8de07d95aab9ed0f91593c6e9', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_granskning()', 'ea374ddb0302e56faeee4130e3403d96', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_stripe_rattelser()', 'dcbf8ecbaa5bf44f6c2c231d3609bccb', $kod$    pid := (svar ->> 'project_id')::uuid;$kod$, $kod$    pid := (svar ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_at_test_projekt(text)', '8beedabe5e678f9ea57ea1bd4095ce22', $kod$  pid := (zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0) ->> 'project_id')::uuid;$kod$, $kod$  pid := (zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0) ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_intern_verifiering_275()', 'a563225fc57038341ab15318d63f15c3', $kod$    pid:=(r->>'project_id')::uuid;$kod$, $kod$    pid:=(r->>'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(pid);$kod$),
    ('zeus_selftest_moln_deployment_checkpoint()', 'f8bf5458dbcb5b9ccfa98cec59e69719', $kod$    project:=(zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;$kod$, $kod$    project:=(zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(project);$kod$),
    ('zeus_selftest_styrkontroller()', '29715f15ed0377770b3665864e09ab1f', $kod$      q := (r ->> 'project_id')::uuid;$kod$, $kod$      q := (r ->> 'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(q);$kod$),
    ('zeus_selftest_moln_betrodd_lasning()', '074c049071ab237c258a69653ae4016f', $kod$    project := (zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;$kod$, $kod$    project := (zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(project);$kod$),
    ('zeus_selftest_moln_vercel_nyckel()', '4147cb13569d2abfc781347e89a298cf', $kod$    project := (zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;$kod$, $kod$    project := (zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;
    perform zeus_testdata_delat_projekt_fixtur_374(project);$kod$)
  ) p(namn, md5_fore, fore, efter)
  loop
    if r.namn = 'zeus_selftest_arbetsfordelare_364()'
       and to_regprocedure('public.' || r.namn) is null then
      -- Databaskedjan provar 364 separat på en egen bas.
      continue;
    end if;
    v := pg_get_functiondef(('public.' || r.namn)::regprocedure);
    if md5(v) <> r.md5_fore then
      raise exception '374: självtestet % har okänd källa', r.namn;
    end if;
    execute replace(v, r.fore, r.efter);
  end loop;
end
$prov374$;

create function public.zeus_selftest_mandat_utan_delat_repo_374()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  p uuid;
  ide uuid;
  w uuid := (select id from zeus_workspaces where slug = 'zeus');
  i integer;
  v_repo text;
  v_namn text;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';

    for i in 1..4 loop
      v_namn := 'Prov 374 ' || i;
      perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
      insert into board_projects (name, thesis, status, phase, next_action)
        values (v_namn, 'Kastbart prov för tidigt publiceringsmandat.', 'aktiv', 'Validering', 'Prov 374.') returning id into p;
      if i = 2 then
        perform zeus_byggplan_infra(p);
      elsif i >= 3 then
        insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad)
          values (p, zeus_projekt_slug(v_namn),
                  (array['Carneteg/zeus-produkter', 'extern/prov374'])[i - 2],
                  'prov374', 'klar', false, i = 4);
      end if;
      select repo into v_repo from zeus_projekt_infra where project_id = p;
      perform set_config('zeus.ide_fn','1',true);
      insert into zeus_ideer(workspace_id,titel,kort,kalla,status,project_id)
        values(w,v_namn,'{"problem":"Prov 374."}','import','godkand',p) returning id into ide;
      insert into zeus_projektmandat(project_id,ide_id,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,
                                     budget_utskick_sek,mandat,kommentar,kalla)
        values(p,ide,100,0,0,0,array['publicera'],'Prov 374.','import');
      perform set_config('zeus.ide_fn','',true);

      if i = 1 then
        test := 'mandat före repo skapar varken repopost, byggplats eller uppdrag';
        ok := not exists (select 1 from zeus_projekt_infra where project_id=p)
           and not exists (select 1 from zeus_projektbyggen where project_id=p)
           and not exists (select 1 from agent_tasks where projekt_id=p and projekt_typ='bygg');
        perform zeus_byggplan_infra(p);
        ok := ok and exists (select 1 from zeus_projekt_infra x where x.project_id=p and x.repo='zeus-projekt/' || x.slug)
           and zeus_projekt_uppdrag(p,'bygg') is null;
      elsif i = 2 then
        test := 'mandat efter eget repo behåller repot och köar inget lokalt bygge';
        ok := exists (select 1 from zeus_projekt_infra x where x.project_id=p and x.repo=v_repo)
           and not exists (select 1 from agent_tasks where projekt_id=p and projekt_typ='bygg')
           and zeus_projekt_uppdrag(p,'bygg') is null;
      else
        test := (array['avsiktlig delad koppling', 'importerat repo'])[i - 2] || ' behåller sitt repo';
        ok := exists (select 1 from zeus_projekt_infra x where x.project_id=p and x.repo=v_repo
                        and not x.sjalv and x.importerad=(i=4))
           and (exists (select 1 from agent_tasks where projekt_id=p and projekt_typ='bygg')) = (i=3);
      end if;
      detalj := null;
      return next;
    end loop;
    raise sqlstate 'P0374';
  exception
    when sqlstate 'P0374' then null;
    when others then
      test := 'fixturen gick att köra'; ok := false; detalj := sqlerrm; return next;
  end;
end $$;
revoke all on function public.zeus_selftest_mandat_utan_delat_repo_374() from public, anon, authenticated, service_role;
