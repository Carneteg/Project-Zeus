-- En ny sessionsprocess återspelar publiceringssignalen och projektledarens ordinarie svep.
begin;
set local statement_timeout = '8s';
do $replay$
declare
  b constant uuid := '39000000-0000-4000-8000-000000000002';
  x6 constant boolean := to_regclass('public.zeus_planrepo_383') is not null;
  vantat_lage constant text := case when x6 then 'klar' else 'vantar_slutbevis' end;
  vantat_slut constant integer := case when x6 then 1 else 0 end;
  adress constant text := 'https://zeus-prov-pl390-b.vercel.app';
  merge_sha constant text := repeat('c3', 20);
  order_b uuid := (select id from zeus_byggorder where project_id = b);
  levererad bigint := (select levererad_kravbindning from zeus_projektbyggen where project_id = b);
  kb zeus_projekt_kravbindning;
  svar jsonb;
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  select * into strict kb from zeus_projekt_kravbindning where id = levererad;
  svar := zeus_projekt_frys_kravbindning(kb.task_id,
    (select claimed_by from agent_tasks where id = kb.task_id), merge_sha, kb.granskning_id);
  if (svar->>'kravbindning_id')::bigint is distinct from levererad or (svar->>'ny')::boolean is distinct from false then
    raise exception 'acceptansprov 3: upprepad frysning skapade en ny kravbindning: %', svar;
  end if;
  svar := zeus_projekt_publicerad_moln(order_b, repeat('b2', 20), merge_sha, 'klar', adress);
  if (svar->>'order_id')::uuid is distinct from order_b or svar->>'status' is distinct from 'klar' then
    raise exception 'acceptansprov 3: upprepad publiceringssignal tappade det klara kvittot';
  end if;
  update zeus_projektledare_arbete_390 set nasta_at = now() - interval '1 second' where project_id = b;
  if zeus_projektledare_svep_390() <> 1 then
    raise exception 'acceptansprov 3: svepet tog inte förfallna B vid omstart';
  end if;
  select to_jsonb(p) into strict svar from zeus_projektledare_arbete_390 p where p.project_id = b;
  if svar->>'lage' is distinct from vantat_lage
     or (select count(*) from zeus_byggorder where project_id = b) <> 1
     or (select count(*) from zeus_projekt_leveranskvitton where project_id = b) <> 1
     or (select count(*) from zeus_projekt_kravbindning where task_id = kb.task_id) <> 1
     or (select count(*) from zeus_arende where project_id = b and kalla = 'projektslut_verifiering') <> 1
     or (select count(*) from agent_events where event_type = 'projektledare_steg_390'
       and data->>'project_id' = b::text and data->>'lage' = 'klar') <> vantat_slut then
    raise exception 'acceptansprov 3: omstarten gav dubblerad eller förlorad effekt: %', svar;
  end if;
end $replay$;
commit;
