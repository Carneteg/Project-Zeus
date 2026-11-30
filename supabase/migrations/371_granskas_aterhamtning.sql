-- 371: en byggorder får inte stå obegränsat i granskas.
-- #1140, etapp 2 punkt 2. Körs från det befintliga stopp-svepet; inget nytt cron-jobb.

create or replace function public.zeus_granskas_vantar_merge_371(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from zeus_sjalvbygge_pr p join zeus_agarbeslut a on a.id = p.agarbeslut_id
     where p.order_id = p_order and a.status in ('vantar', 'ja')
    union all
    select 1 from zeus_importbygge_pr p join zeus_agarbeslut a on a.id = p.agarbeslut_id
     where p.order_id = p_order and a.status in ('vantar', 'ja')
  );
$$;
revoke all on function public.zeus_granskas_vantar_merge_371(uuid) from public, anon, authenticated, service_role;

create or replace function public.zeus_granskas_aterhamta_371(p_order uuid default null)
returns integer language plpgsql security definer set search_path = public as $$
declare
  r record;
  n integer := 0;
  v_sig text;
  v_bunt text;
  v_arende uuid;
  v_nasta constant text :=
    'Codex: kontrollera inlämnad SHA och granskningskvitto. Återställ ordern först när exakt version är känd.';
  v_task_status text;
  v_i_felko boolean;
begin
  for r in
    select o.*
      from zeus_byggorder o
     where o.status = 'granskas'
       and (p_order is null or o.id = p_order)
       and not zeus_granskas_vantar_merge_371(o.id)
       and o.uppdaterad_at < now() - interval '60 minutes'
       and not exists (select 1 from zeus_moln_korningar k
                        where k.byggorder_id = o.id and k.status in ('begard','startad'))
     order by o.uppdaterad_at, o.id
     limit 50
     for update of o skip locked
  loop
    continue when zeus_granskas_vantar_merge_371(r.id);
    -- En reservation kan ha hunnit skrivas efter urvalsfrågans snapshot.
    continue when exists (select 1 from zeus_moln_korningar k
                          where k.byggorder_id = r.id and k.status in ('begard', 'startad'));
    v_task_status := null;
    v_i_felko := null;
    if r.task_id is not null then
      select t.status, t.i_felko into v_task_status, v_i_felko
      from agent_tasks t where t.id = r.task_id for update skip locked;
      continue when not found and exists (select 1 from agent_tasks t where t.id = r.task_id);
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    if v_task_status = 'pending' and not coalesce(v_i_felko, false) then
      update zeus_byggorder
         set status = 'planerad', uppdaterad_at = now(),
             utfall = left('371: granskningen avbröts; ordern återställdes till planerad med samma uppdrag.', 2000)
       where id = r.id and status = 'granskas';
      if found then
        insert into agent_events (task_id, event_type, data)
        values (r.task_id, 'granskas371_aterstalld', jsonb_build_object('order', r.id, 'ansvarig', 'codex'));
        n := n + 1;
      end if;
    else
      update zeus_byggorder
         set status = 'stoppad', uppdaterad_at = now(),
             utfall = left('371: granskningen passerade 60 minuter utan aktiv körning; ärende hos codex.', 2000)
       where id = r.id and status = 'granskas';
      if found then
        v_bunt := zeus_stopp_bunt_339(r.plan_id, r.del_nr);
        v_sig := v_bunt || ':' || r.id::text;
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'stoppad_del', 'signatur', v_sig, 'ansvarig', 'codex',
          'rubrik', left('Order fastnade i granskning: ' || r.titel, 200),
          'beskrivning', left('Ordern stod i granskas sedan ' || r.uppdaterad_at::text
              || ' utan aktiv körning. Uppdragsstatus: ' || coalesce(v_task_status, 'saknas') || '.', 4000),
          'nasta_atgard', v_nasta,
          'project_id', r.project_id, 'order_id', r.id,
          'underlag', jsonb_build_object('typ', 'granskas_timeout', 'migration', '371', 'task_id', r.task_id, 'task_status', v_task_status)));
        -- En tidigare stoppfråga gäller inte efter det nya granskningshindret.
        update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
               resultat = 'Granskningen fastnade. Codex utreder ordern; den tidigare stoppfrågan gäller inte längre.'
         where bunt = v_bunt and status = 'vantar';

        -- Vid återanvänd signatur lämnar zeus_arende_oppna ansvarig och åtgärd orörda.
        update zeus_arende set ansvarig = 'codex', nasta_atgard = v_nasta, uppdaterad_at = now()
         where id = v_arende and (ansvarig is distinct from 'codex' or nasta_atgard is distinct from v_nasta);
        insert into agent_events (task_id, event_type, data)
        values (r.task_id, 'granskas371_stoppad', jsonb_build_object('order', r.id, 'ansvarig', 'codex', 'signatur', v_sig));
        n := n + 1;
      end if;
    end if;
    perform set_config('zeus.byggorder_fn', '', true);
  end loop;
  return n;
exception when others then
  perform set_config('zeus.byggorder_fn', '', true);
  raise;
end $$;
revoke all on function public.zeus_granskas_aterhamta_371(uuid) from public, anon, authenticated, service_role;

do $migration371$
declare
  v text;
  fore constant text := 'a51329f2bcb1bb39077c0ccdb8eeb012';
  efter text;
begin
  v := pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure);
  if position('zeus_stopp_omplanera_svep_367' in v) = 0
     or length(v) - length(replace(v, 'return n;', '')) <> length('return n;') then
    raise exception '371: zeus_stopp_svep_339 har inte produktionens form efter 367';
  end if;
  if position('zeus_granskas_aterhamta_371' in v) = 0 then
    if md5(v) <> fore then
      raise exception '371: zeus_stopp_svep_339 har okänd källa';
    end if;
    v := replace(v, 'return n;', $hook$begin
    n := n + zeus_granskas_aterhamta_371();
  exception when others then
    raise warning '371: återhämtningen avbröts (SQLSTATE %)', sqlstate;
  end;
  return n;$hook$);
    execute v;
    efter := md5(pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure));
    v := pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure);
    if length(v) - length(replace(v, fore, '')) <> length(fore) then
      raise exception '371: källvakten i zeus_selftest_stoppad_omplanering_367 har okänd källa';
    end if;
    execute replace(v, fore, efter);
  end if;
end
$migration371$;

create or replace function public.zeus_selftest_granskas_aterhamtning_371()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  projekt uuid;
  plan uuid;
  ide uuid;
  uppdrag uuid;
  ord uuid;
  beslut uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  i integer;
  n integer;
  namn constant text[] := array['saknat uppdrag får ett ärende', 'väntande uppdrag återställs',
    'självbyggets merge-ja skyddas även för 286', 'importerad PR med merge-ja skyddas'];
  utfall boolean[] := array[false,false,false,false];
begin
  -- Rulla tillbaka hela fixturen, inklusive inställningar, ärenden och uppdrag.
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 371', 'Kastbart beteendeprov.', 'aktiv', 'Validering', 'Prov 371.') returning id into projekt;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values (ws, 'Prov 371', '{"problem":"Beteendeprov."}', 'import', 'godkand', projekt) returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek,
                                    budget_utskick_sek, mandat, kommentar, kalla)
      values (projekt, ide, 1000, 0, 0, 0, '{}', 'Prov 371.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
      values (projekt, 1, '[{"nr":1,"titel":"Prov","mal":"Prov 371.","klart_nar":["CI"],"sokvagar":["a/b"],"uppskattad_sek":10,"klass":"koda-liten"}]',
              10, repeat('a',64), 'godkand', 'Beteendeprov 371.', now()) returning id into plan;
    for i in 1..4 loop
      begin
        uppdrag := null;
        if i = 2 then
          insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Självtest 371', ws) returning id into uppdrag;
        end if;
        perform set_config('zeus.byggorder_fn', '1', true);
        insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, task_id, uppdaterad_at)
          values (plan, projekt, 1, 'Prov 371', 'Kontrollera återhämtning.', '{CI}', '{a/b}', 10, 'granskas', 'koda-liten',
                  uppdrag, now() - interval '3 hours') returning id into ord;
        perform set_config('zeus.byggorder_fn', '', true);
        if i in (3,4) then
          beslut := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ','merge_pr','rubrik','Självtest 371: merga',
            'forklaring','Beteendeprov för en väntande merge.', 'vid_ja','Merga.', 'vid_nej','Avslå.',
            'rekommendation','Prov.', 'risk','Prov.', 'alternativ',jsonb_build_array('Ja','Nej'),
            'pr_nummer', 9371, 'project_id', projekt, 'fragat_av', case when i = 3 then 'sjalvbygge' else 'importbygge' end));
          if i = 3 then
            insert into zeus_sjalvbygge_pr(order_id, agarbeslut_id, pr_nummer, head_sha)
              values (ord, beslut, 9371, repeat('a',40));
            utfall[i] := exists (select 1 from jsonb_array_elements(zeus_automerge_kandidater()) k
                                 where k ->> 'order_id' = ord::text);
          else
            perform set_config('zeus.importbygge_fn', '1', true);
            insert into zeus_importbygge_pr(order_id, project_id, agarbeslut_id, repo, pr_nummer, head_sha, ci, filer, forsta)
              values (ord, projekt, beslut, 'prov/repo', 9371, repeat('a',40), 'gron', '{a/b}', true);
            perform set_config('zeus.importbygge_fn', '', true);
            utfall[i] := true;
          end if;
        end if;
        n := zeus_granskas_aterhamta_371(ord);
        if i = 1 then
          utfall[i] := n = 1 and exists (select 1 from zeus_byggorder where id = ord and status = 'stoppad')
            and exists (select 1 from zeus_arende where order_id = ord and ansvarig = 'codex' and status = 'oppen');
        elsif i = 2 then
          utfall[i] := n = 1 and exists (select 1 from zeus_byggorder where id = ord and status = 'planerad' and task_id = uppdrag);
        else
          utfall[i] := utfall[i] and n = 0
            and exists (select 1 from zeus_byggorder where id = ord and status = 'granskas')
            and exists (select 1 from zeus_agarbeslut where id = beslut and status = 'vantar')
            and not exists (select 1 from zeus_arende where order_id = ord);
          perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
          update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = beslut;
          n := zeus_granskas_aterhamta_371(ord);
          utfall[i] := utfall[i] and n = 0
            and exists (select 1 from zeus_byggorder where id = ord and status = 'granskas')
            and exists (select 1 from zeus_agarbeslut where id = beslut and status = 'ja');
        end if;
        raise sqlstate 'P0371';
      exception when sqlstate 'P0371' then
        null;
      end;
    end loop;
    raise sqlstate 'P0371';
  exception
    when sqlstate 'P0371' then null;
    when others then
      return query select 'Beteendefixtur 371'::text, false, sqlerrm;
      return;
  end;
  for i in 1..4 loop
    return query select namn[i], utfall[i], null::text;
  end loop;
end $$;
revoke all on function public.zeus_selftest_granskas_aterhamtning_371() from public, anon, authenticated, service_role;
