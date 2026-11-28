-- 370: tekniska omplaneringsfel provas om budgeterat; ett stoppat syskon fryser inte planen.
-- #1140, etapp 2 punkt 1. Endast exakta, källkontrollerade ändringar av 280/367.

create or replace function public.zeus_tekniskt_omforsok_370(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
      from zeus_byggorder o
     where o.id = p_order and o.status = 'stoppad'
       and (select count(*) from agent_events e
             where e.event_type = 'stopp367_fel'
               and e.data ->> 'order' = o.id::text
               and e.data ->> 'del' = 'lagg'
               and e.created_at > now() - interval '24 hours'
               and e.id > coalesce((select max(done.id) from agent_events done
                                     where done.event_type = 'stopp367_omplanering'
                                       and done.data -> 'ordrar' ? o.id::text), 0))
           between 1 and (least(greatest(coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3), 0), 5))
       and not exists (
         select 1 from agent_tasks t
          where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || o.project_id || ']%'
            and t.status in ('pending','claimed','running','waiting_approval'))
  )
$$;
revoke all on function public.zeus_tekniskt_omforsok_370(uuid) from public, anon, authenticated, service_role;

create function public.zeus_verkstall_plan_370()
returns void language plpgsql security definer set search_path = public as $$
declare
  b record;
  r jsonb;
begin
  for b in
    select a.id, a.byggplan_id, a.resultat, p.version
      from zeus_agarbeslut a join zeus_byggplaner p on p.id = a.byggplan_id
     where a.status = 'ja' and a.resultat like '370: väntar på pågående delar. Planens SHA-256: %'
     order by a.besvarad_at, a.id for update of a skip locked
  loop
    begin
      r := zeus_byggplan_godkann_intern(b.byggplan_id, right(b.resultat, 64));
      update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
        resultat = left('Byggplanen version ' || b.version || ' godkänd. Första ordern: '
                        || coalesce(r ->> 'forsta_order', 'ingen'), 2000)
       where id = b.id;
    exception
      when sqlstate 'P0370' then null;
      when others then
        update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(),
          resultat = left('Ja sparat. Planen kunde inte verkställas: ' || sqlerrm, 2000) where id = b.id;
    end;
  end loop;
end $$;
revoke all on function public.zeus_verkstall_plan_370() from public, anon, authenticated, service_role;

do $migration370$
declare
  v text;
  original text;
  dispatch_hash text;
  stoppvakt_hash text;
  rokprov_hash text;
  platstak_hash text;
begin
  -- 339: använd planens befintliga beroenden även för redan planerade order i äldre planer.
  v := pg_get_functiondef('public.zeus_moln_nasta_bygge()'::regprocedure);
  original := $anchor$    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta. 339: utom när
    -- planen anger beroenden (beror_pa på varje del); då har zeus_byggorder_nasta bara lagt delar vars beroenden är godkända.
    and (not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
         or zeus_byggplan_beroenden_angivna_339(pl.delar))$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: zeus_moln_nasta_bygge har okänd källa';
  end if;
  v := replace(v, original, $anchor$    -- 370: ett stoppat syskon blockerar inte en order vars beroenden är uppfyllda.
    and (not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
         or zeus_byggplan_beroenden_angivna_339(pl.delar)
         or exists (select 1 from jsonb_array_elements(pl.delar) d
                     where (d ->> 'nr')::int = o.del_nr
                       and zeus_byggdel_beroenden_klara(pl.id, d)))
    and not exists (
      select 1 from zeus_agarbeslut a join zeus_byggplaner ersattning on ersattning.id = a.byggplan_id
       where ersattning.project_id = o.project_id and a.status = 'ja'
         and a.resultat like '370: väntar på pågående delar. Planens SHA-256: %'
    )$anchor$);
  execute v;

  dispatch_hash := md5(pg_get_functiondef('public.zeus_moln_nasta_bygge()'::regprocedure));

  -- 367: en del som redan bygger/granskas får fortsätta medan den stoppade delen planeras om.
  v := pg_get_functiondef('public.zeus_stopp_omplanerbar_367(uuid)'::regprocedure);
  original := $anchor$  if exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.status in ('byggs', 'granskas')) then
    return 'En annan del i planen byggs eller granskas; omplaneringen väntar tills den är klar.';
  end if;
$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$$anchor$);
  original := $anchor$coalesce(a.underlag ->> 'typ', '') not in ('hinder', 'omplanering')$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$coalesce(a.underlag ->> 'typ', '') not in ('hinder', 'omplanering', 'tekniskt_fel')$anchor$);
  original := $anchor$>= 2 then
    return 'Planeringsuppdraget kunde inte läggas (tekniskt fel); ärendet hos claude bär orsaken.';$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$>= 1 and not zeus_tekniskt_omforsok_370(o.id) then
    return 'Planeringsuppdraget kunde inte läggas (tekniskt fel); ärendet hos claude bär orsaken.';$anchor$);
  original := $anchor$and x.data ->> 'order' = o.id::text
        and x.id >$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: omförsökets tidsfönster har okänd källa';
  end if;
  v := replace(v, original, $anchor$and x.data ->> 'order' = o.id::text
        and x.created_at > now() - interval '24 hours'
        and x.id >$anchor$);
  execute v;

  -- Misslyckad köläggning rullas tillbaka i 367. Ordinarie dygnsspärr för lagda uppdrag gäller fortfarande.
  v := pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure);
  original := $anchor$if (select count(*) from agent_events e where e.event_type = 'stopp367_fel' and e.data ->> 'del' = 'lagg'
            and e.data ->> 'order' = x::text
            and e.id > coalesce((select max(y.id) from agent_events y where y.event_type = 'stopp367_omplanering'
                                   and y.data -> 'ordrar' ? x::text), 0)) >= 2 then$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: felhanteringen i zeus_stopp_omplanera_367 har okänd källa';
  end if;
  v := replace(v, original, $anchor$if not zeus_tekniskt_omforsok_370(x) then$anchor$);
  original := $anchor$planeringsuppdraget kunde inte läggas två gånger i rad (tekniskt fel)$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: ärendetexten i zeus_stopp_omplanera_367 har okänd källa';
  end if;
  v := replace(v, original, $anchor$planeringsuppdraget kunde inte läggas och automatiska omförsök återstår inte (tekniskt fel)$anchor$);
  execute v;
  -- Ett färdigt förslag får vänta med att ersätta planen tills pågående syskon har avslutats.
  v := pg_get_functiondef('public.zeus_byggplan_godkann_intern(uuid,text)'::regprocedure);
  original := $anchor$  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', utfall = 'Planen ersattes av version ' || pl.version || '.',$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: zeus_byggplan_godkann_intern har okänd källa';
  end if;
  v := replace(v, original, $anchor$  if exists (select 1 from agent_events e
                where e.task_id = pl.foreslagen_av_task and e.event_type = 'stopp367_omplanering') then
    perform 1 from zeus_byggorder o
      where o.project_id = pl.project_id and o.status in ('planerad', 'byggs', 'granskas')
      order by o.id for update;
    if exists (select 1 from zeus_byggorder o
                where o.project_id = pl.project_id and (o.status in ('byggs', 'granskas')
                  or exists (select 1 from zeus_moln_korningar k
                              where k.byggorder_id = o.id and k.status in ('begard', 'startad')))) then
      raise exception using errcode = 'P0370',
        message = 'zeus_spärr: vänta med att ersätta planen tills pågående delar är klara';
    end if;
  end if;
$anchor$ || original);
  execute v;
  -- Spara ägarens ja och den godkända planens SHA även om planen ännu inte får ersättas.
  v := pg_get_functiondef('public.zeus_byggplan_fran_beslutsko()'::regprocedure);
  original := $anchor$  exception when others then
    update zeus_agarbeslut set status = 'misslyckad'$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: zeus_byggplan_fran_beslutsko har okänd källa';
  end if;
  v := replace(v, original, $anchor$  exception when sqlstate 'P0370' then
    update zeus_agarbeslut set resultat = '370: väntar på pågående delar. Planens SHA-256: ' || pl.sha256
     where id = new.id;
  when others then
    update zeus_agarbeslut set status = 'misslyckad'$anchor$);
  execute v;
  v := pg_get_functiondef('public.zeus_stoppvakt()'::regprocedure);
  original := $anchor$  return v_n;
end $anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: zeus_stoppvakt har okänd källa';
  end if;
  v := replace(v, original, $anchor$  begin
    perform zeus_verkstall_plan_370();
  exception when others then
    raise warning '370: verkställning av sparade beslut avbröts (SQLSTATE %)', sqlstate;
  end;
$anchor$ || original);
  execute v;
  stoppvakt_hash := md5(pg_get_functiondef('public.zeus_stoppvakt()'::regprocedure));
  -- Källvakterna ska fortsätta upptäcka ändringar efter 370.
  v := pg_get_functiondef('public.zeus_selftest_rokprov_343()'::regprocedure);
  if md5(v) <> 'ed8133d894351b40f7158d5901c34c6f' then
    raise exception '370: zeus_selftest_rokprov_343 har okänd källa';
  end if;
  v := replace(v, '4f51ddb75fd6ef58a50aeaa20a9934b4', stoppvakt_hash);
  execute replace(v, '6a8c7d05d062e8435ca45123d1c559d7', dispatch_hash);
  rokprov_hash := md5(pg_get_functiondef('public.zeus_selftest_rokprov_343()'::regprocedure));

  v := pg_get_functiondef('public.zeus_selftest_platstak_355()'::regprocedure);
  if md5(v) <> '41f8b58657f591bfeaa51bc21a1c08d0' then
    raise exception '370: zeus_selftest_platstak_355 har okänd källa';
  end if;
  v := replace(v, '6a8c7d05d062e8435ca45123d1c559d7', dispatch_hash);
  execute replace(v, 'ed8133d894351b40f7158d5901c34c6f', rokprov_hash);
  platstak_hash := md5(pg_get_functiondef('public.zeus_selftest_platstak_355()'::regprocedure));

  v := pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure);
  if md5(v) <> 'd2dde4927ca8da5d5ea121cc4887f5a1' then
    raise exception '370: zeus_selftest_stoppad_omplanering_367 har okänd källa';
  end if;
  v := replace(v, 'ed8133d894351b40f7158d5901c34c6f', rokprov_hash);
  v := replace(v, '41f8b58657f591bfeaa51bc21a1c08d0', platstak_hash);
  v := replace(v, $anchor$      -- Ett tekniskt fel är tillfälligt (nästa svep försöker igen); två i rad stoppar.$anchor$,
    $anchor$      -- Med tak 1 tillåts ett omförsök; två fel i rad stoppar.
      insert into zeus_installningar(nyckel, varde, standard, typ, min, max, beskrivning)
      values ('bygge.plan_omforsok_max', '1', '3', 'heltal', 0, 5, 'Prov 370.')
      on conflict (nyckel) do update set varde = excluded.varde;$anchor$);
  v := replace(v, $anchor$      -- efter stoppar inte för gott.$anchor$,
    $anchor$      -- efter stoppar inte för gott.
      insert into zeus_installningar(nyckel, varde, standard, typ, min, max, beskrivning)
      values ('bygge.plan_omforsok_max', '1', '3', 'heltal', 0, 5, 'Prov 370.')
      on conflict (nyckel) do update set varde = excluded.varde;$anchor$);
  v := replace(v, $anchor$      if zeus_stopp_omplanerbar_367(ord[1]) is distinct from 'En annan del i planen byggs eller granskas; omplaneringen väntar tills den är klar.'
         or exists (select 1 from agent_tasks x where x.goal like planmal) then
        m[4] := coalesce(m[4], 'planen planerades om medan en annan del byggs');$anchor$,
    $anchor$      if not exists (select 1 from agent_tasks x where x.goal like planmal)
         or not exists (select 1 from zeus_byggorder x where x.id = o2 and x.status = 'byggs') then
        m[4] := coalesce(m[4], 'omplaneringen lades inte, eller så stoppades den pågående delen');$anchor$);
  v := replace(v, 'en del som byggs väntas ut', 'omplaneringen kan köras medan en annan del byggs');
  execute v;
end
$migration370$;

create or replace function public.zeus_selftest_omplanering_utan_syskonlas_370()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare v text;
begin
  v := pg_get_functiondef('public.zeus_moln_nasta_bygge()'::regprocedure);
  test := 'stoppat syskon är inte ett planlås'; ok := position('zeus_byggdel_beroenden_klara(pl.id, d)' in v) > 0; detalj := null; return next;
  v := pg_get_functiondef('public.zeus_stopp_omplanerbar_367(uuid)'::regprocedure);
  test := 'aktivt syskon fryser inte omplaneringen'; ok := position('En annan del i planen byggs eller granskas' in v) = 0; detalj := null; return next;
  v := pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure);
  test := 'ärende öppnas när inga automatiska omförsök återstår';
  ok := position('if not zeus_tekniskt_omforsok_370(x) then' in v) > 0; detalj := null; return next;
  test := 'omförsöket använder ordinarie planeringsgrind och har ett dygnstak';
  ok := position('zeus_nasta_plan_hinder(o.project_id)' in v) > 0
    and position('24 hours' in pg_get_functiondef('public.zeus_tekniskt_omforsok_370(uuid)'::regprocedure)) > 0;
  detalj := null; return next;
end $$;
revoke all on function public.zeus_selftest_omplanering_utan_syskonlas_370() from public, anon, authenticated, service_role;
