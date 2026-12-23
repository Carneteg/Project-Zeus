-- 505: beställningen, före planen och underlaget (433) tillbaka till källorna före 505, ordagrant, och 505:s två
-- funktioner bort. Stoppar om en senare migration har ändrat någon av funktionerna. Inga rader rörs: ett förslag som
-- beställts genom 505 står kvar som ett vanligt förslag. Kör i en transaktion. En andra körning ändrar ingenting.
do $ater505$
declare
  r record;
begin
  if to_regprocedure('public.zeus_forslag_nytt_mal_505(uuid)') is null then
    return;
  end if;
  for r in select * from (values
    ('zeus_produktforslag_bestall_433(uuid,text)', 'd35b3ae705495fd016a5c5941c9392d6', '2bb79cda5514da31480b98c153c8c9b5',
$kalla505$CREATE OR REPLACE FUNCTION public.zeus_produktforslag_bestall_433(p_projekt uuid, p_orsak text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s zeus_produktforslag;
  r jsonb;
  v_orsak text;
begin
  if not zeus_produktforslag_galler_433(p_projekt) then
    return jsonb_build_object('lagt', false, 'orsak', 'fasen gäller inte projektet');
  end if;
  perform pg_advisory_xact_lock(4330, hashtext(p_projekt::text));
  select * into s from zeus_produktforslag where project_id = p_projekt order by version desc limit 1;
  v_orsak := case
    when exists (select 1 from zeus_produktforslag where project_id = p_projekt and status = 'godkand')
      then 'projektet har ett godkänt förslag'
    when s.status = 'forslag' then 'förslaget väntar på ägaren'
    when s.status = 'avslagen' then 'ägaren sa nej till förslaget'
    when exists (select 1 from zeus_produktforslag_uppdrag_433(p_projekt) u
                  where u.status in ('pending', 'claimed', 'running', 'waiting_approval'))
      then 'ett förslagsuppdrag pågår'
    when (select count(*) from zeus_produktforslag_uppdrag_433(p_projekt) u where u.created_at > now() - interval '24 hours') >= 3
      then 'tre förslagsuppdrag det senaste dygnet'
  end;
  if v_orsak is not null then
    return jsonb_build_object('lagt', false, 'orsak', v_orsak);
  end if;
  begin
    r := zeus_roll_vack_415(p_projekt, 'pm', 'skriva', null, zeus_produktforslag_underlag_433(p_projekt),
                          jsonb_build_object('typ', 'produktforslag_433', 'orsak', left(coalesce(p_orsak, ''), 100),
                                             'fore_version', s.version, 'fore_status', s.status),
                          zeus_produktforslag_rollpaket_433());
    if (r ->> 'lagt')::boolean is not true or r ->> 'task_id' is null then
      perform zeus_forslagsstopp_448(p_projekt,false);
      r := coalesce(r,'{}'::jsonb) || '{"lagt":false}'::jsonb;
    end if;
  exception when others then
    perform zeus_forslagsstopp_448(p_projekt,false);
    insert into agent_events(event_type,data) values ('produktforslag_fel_433',
      jsonb_build_object('project_id',p_projekt,'steg','bestall','sqlstate',sqlstate));
    return jsonb_build_object('lagt',false,'orsak','förslagsuppdraget kunde inte läggas');
  end;
  insert into agent_events (task_id, event_type, data)
  values ((r ->> 'task_id')::uuid, 'produktforslag_bestallt_433',
          jsonb_build_object('project_id', p_projekt, 'orsak', left(coalesce(p_orsak, ''), 100), 'lagt', r -> 'lagt',
                             'hinder', r -> 'hinder', 'fore_version', s.version));
  return jsonb_build_object('lagt', coalesce((r ->> 'lagt')::boolean, false), 'orsak', r ->> 'hinder',
                            'task_id', r ->> 'task_id');
end $function$
$kalla505$),
    ('zeus_produktforslag_fore_plan_433()', '3a872801f510aeb3af27920126752d9e', '22912db9f70296cdbb00fdcd84fc9902',
$kalla505$CREATE OR REPLACE FUNCTION public.zeus_produktforslag_fore_plan_433()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_kontext text;
  v_pid uuid;
  r jsonb;
begin
  v_pid := substring(new.goal from '^\[TEXTLÄGE\] \[BYGGPLAN ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\] ')::uuid;
  if v_pid is null or not zeus_produktforslag_galler_433(v_pid) then
    return new;
  end if;
  get diagnostics v_kontext = pg_context;
  if zeus_produktforslag_i_sjalvtest_433(v_kontext) and zeus_fixtur_agd_466(v_pid,v_kontext)
      and v_kontext not like '%zeus_selftest_k1_466(%' then
    return new;
  end if;
  -- Undantagen: 367:s omplanering efter ett stopp och ägarens riktning (210:s mål, bara som prefix). Deras mål lämnas
  -- orörda: 367 läser tillbaka sitt mål och nekar okänd text efter 363:s svarsformat, och båda prövas av 426 eller ägaren.
  if coalesce(current_setting('zeus.omplanering_367', true), '') = v_pid::text
     or new.goal like '[TEXTLÄGE] [BYGGPLAN ' || v_pid || '] ÄGARENS RIKTNING%' then
    return new;
  end if;
  if exists (select 1 from zeus_produktforslag where project_id = v_pid and status = 'godkand') then
    new.goal := new.goal || zeus_produktforslag_planmal_433(v_pid);
    return new;
  end if;
  if not zeus_fixtur_agd_466(v_pid,v_kontext) or v_kontext like '%zeus_selftest_k1_466(%' then
    perform zeus_planvanta_466(v_pid);
    return null;
  end if;
  begin
    r := zeus_produktforslag_bestall_433(v_pid, 'planering');
  exception when others then
    r := jsonb_build_object('lagt', false, 'orsak', 'fel: ' || left(sqlerrm, 200));
    insert into agent_events (event_type, data)
    values ('produktforslag_fel_433', jsonb_build_object('project_id', v_pid, 'steg', 'bestall', 'fel', left(sqlerrm, 300)));
  end;
  return null;
end $function$
$kalla505$),
    ('zeus_produktforslag_underlag_433(uuid)', '7320ec1426b2bd5652b6b7e555fc39f5', '765483919f938d7554296de441566649',
$kalla505$CREATE OR REPLACE FUNCTION public.zeus_produktforslag_underlag_433(p_projekt uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  p board_projects;
  pl zeus_byggplaner;
  s zeus_produktforslag;
  v text;
begin
  select * into p from board_projects where id = p_projekt;
  select * into pl from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  select * into s from zeus_produktforslag where project_id = p_projekt order by version desc limit 1;
  v := 'Projektklass ' || p.projektklass || '. Skriv produktförslaget för projektet "' || left(p.name, 200) || '".'
    || coalesce(E'\n\nTes: ' || left(p.thesis, 600), '')
    || coalesce(E'\nMål: ' || left(p.goal_metric, 300), '')
    || coalesce(E'\nStoppvillkor: ' || left(p.stop_criteria, 300), '')
    || coalesce(E'\nFas: ' || p.phase, '')
    || coalesce(E'\n\nÄgarens avsikt (265):\n' || (
         select string_agg('- ' || a.nyckel || ': ' || left(a.varde, 300), E'\n' order by a.nyckel)
           from zeus_projekt_avsikt a where a.project_id = p_projekt and a.status = 'gallande'), '')
    || coalesce(E'\n\nKrav (senaste versionen):\n' || (
         select string_agg('- ' || left(k.bar_text, 300), E'\n')
           from zeus_projekt_krav_innehall k
          where k.project_id = p_projekt
            and k.version = (select max(version) from zeus_projekt_krav_innehall where project_id = p_projekt)), '')
    || E'\n\nByggbudget kvar: ' || zeus_budget_text_452(zeus_byggplan_kvar(p_projekt))
    || case when pl.id is not null and s.id is not null and s.status <> 'godkand' and pl.created_at <= s.skapad_at then
         E'\n\nSenaste plan v' || pl.version || ' (' || pl.status || ') är äldre än förra förslaget och visas inte (494). '
         || 'Förslaget utgår från förra förslaget och ägarens kommentarer nedan.'
       when pl.id is not null then
         E'\n\nSenaste plan v' || pl.version || ' (' || pl.status || ', ' || coalesce(round(pl.total_sek, 2)::text, '?')
         || ' kr): ' || left(coalesce(pl.motivering, ''), 400)
         || case when length(coalesce(pl.motivering, '')) > 400 then ' … (avkortad)' else '' end
       else E'\n\nProjektet har ingen plan ännu.' end
    || case when s.id is not null then
         E'\n\nFörra förslaget v' || s.version || ' (' || s.status || '), i sin helhet (494): '
         || zeus_forslag_helhet_494(s)
         || coalesce(E'\n\nÄgarens kommentarer till förslagen, äldst först. Alla gäller tills ägaren säger något annat:\n'
                     || zeus_forslag_kommentarer_494(p_projekt), '')
       else '' end
    || coalesce(E'\n\nBesvarade frågor (fråga inte om dem igen):\n' || (
         select string_agg('- ' || q.amne || ': ' || left(q.fraga, 200) || ' Svar: ' || left(q.svar, 300), E'\n' order by q.svarad_at)
           from zeus_produktforslag_fraga q where q.project_id = p_projekt and q.svar is not null), '');
  return left(v, 24000);
end $function$
$kalla505$)
  ) v(fn, efter, fore, kalla) loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '505: senare ändring i %, återställ den först', r.fn;
    end if;
    execute r.kalla;
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.fore then
      raise exception '505: återställningen av % blev inte exakt', r.fn;
    end if;
  end loop;
end $ater505$;
drop function if exists public.zeus_selftest_nytt_forslag_505();
drop function if exists public.zeus_forslag_nytt_mal_505(uuid);
