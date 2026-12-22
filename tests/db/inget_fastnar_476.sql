begin;
-- 497 ändrar vägen till ägaren och provas för sig; här provas källan före 497.
\ir ../../supabase/rollback/497_tekniskt_hos_zeus.sql
do $$
declare ref uuid; svar jsonb; i int; a zeus_arende;
begin
  if (select count(*) from zeus_selftest_inget_fastnar_476() where ok)<>11 then raise exception '476 självtest'; end if;
  if not (zeus_morgonrapport_476()->>'larm')::boolean then raise exception 'saknad puls'; end if;
  insert into agent_events(event_type,data,created_at) values('vakt_476','{}',now()-interval '2 hours');
  perform zeus_morgonvakt_476();
  if not exists(select from zeus_agarnotis where typ='vakt') then raise exception '2 h'; end if;
  perform zeus_vakt_476();
  if (zeus_morgonrapport_476()->>'larm')::boolean then raise exception 'falsklarm'; end if;
  ref:=zeus_overlamna_476('prov476','teammate:prov','Granska kod',now(),'gren476');
  begin
    perform zeus_overlamna_476('annan','claude','Skriv kod',now(),'gren476');
    raise exception 'dubbla skrivare';
  exception when unique_violation then null; end;
  perform zeus_vakt_476(ref);
  if not exists(select from zeus_arende where id=ref and ansvarig='codex') then raise exception 'reserv'; end if;
  update zeus_arende set frist_476=now() where id=ref;
  perform zeus_vakt_476(ref);
  select * into strict a from zeus_arende where id=ref and ansvarig='om';
  perform zeus_r6_476(a,now()+interval '10 days',false);
  if exists(select from zeus_agarnotis where typ='om_vantar') then raise exception 'för tidig R6'; end if;
  for i in 1..3 loop
    perform zeus_akut_476(gen_random_uuid(),'drift_nere');
    svar:=zeus_agarlarm_476('akut');
    if (svar is null)<>(i=3) or svar is distinct from zeus_agarlarm_476('akut') then raise exception 'akuttak'; end if;
    perform zeus_agarlarm_476('akut',(svar->>'id')::uuid);
  end loop;
  svar:=zeus_agarlarm_476('om_svarar_inte');
  if (svar->>'antal')::int is distinct from 1 then raise exception 'samlat'; end if;
  perform zeus_agarlarm_476('om_svarar_inte',(svar->>'id')::uuid);
  perform zeus_leveranskvittens_475(ref,'om',a.leverans_sedan_475);
  perform zeus_om_puls_476('workflow_run',1);
  if zeus_morgonrapport_476()->>'om_sekunder' is null then raise exception 'puls'; end if;
  ref:=zeus_overlamna_476('helg476','om','Efter helgen',now());
  update zeus_arende set om_sedan_476=now()-interval '10 days' where id=ref;
  perform zeus_vakt_476(ref);
  select * into strict a from zeus_arende where id=ref and ansvarig='agaren';
  if not exists(select from zeus_agarnotis where ref_id=ref and typ='om_svarar_inte')
    or zeus_agarlarm_476('om_svarar_inte') is not null then raise exception 'dagstak'; end if;
  if zeus_om_kvitto_476(ref,now()) or not zeus_om_kvitto_476(ref,a.om_sedan_476)
    then raise exception 'sen OM-kvittens'; end if;
  if exists(select from zeus_arende where id=ref and (om_sedan_476 is not null or kvittens_av_475 is not null))
    then raise exception 'fel leverans'; end if;
  ref:=zeus_overlamna_476('pr:476','codex','Gammalt hinder',now(),'codex/prov476',476,now()-interval '25 hours');
  perform zeus_overlamna_476('pr:476','codex','Ny orsak',now()+interval '3 hours','codex/prov476',476,now());
  perform zeus_vakt_476(ref);
  if not exists(select from zeus_arende where id=ref and ansvarig='codex' and rubrik='Ny orsak' and frist_476>now())
     or exists(select from zeus_stopplista_476 where id=ref) then raise exception 'PR-rörelse'; end if;
  ref:=zeus_overlamna_476('gammal','claude','Läs kod',now(),null,null,now()-interval '48 hours');
  if not exists(select from zeus_agarnotis where ref_id=ref and typ='overlamning') then raise exception '48 timmar'; end if;
  if not exists(select from pg_index where indexrelid='zeus_larmtak_476'::regclass and indisunique)
    then raise exception 'takindex'; end if;
end $$;
set local role authenticated;
do $$
begin
  if exists(select from zeus_arende where kalla='overlamning') or exists(select from zeus_stopplista_476)
    or exists(select from zeus_agarnotis where typ='akut') then raise exception 'RLS'; end if;
  begin
    perform zeus_agarlarm_476('akut');
    raise exception 'läsning';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
do $$
declare r record; src text;
begin
  for r in select * from (values
    ('zeus_register_476','and not coalesce(new.bevis_476','and false and not coalesce(new.bevis_476','bevis'),
    ('zeus_r6_476','4 hours','5 hours','fyra timmar'),
    ('zeus_r6_476','10 hours','11 hours','arbetsdag'),
    ('zeus_overlamna_476','p_varv>3','p_varv>4','fjärde varvet'),
    ('zeus_vakt_476','a.frist_476<=now()','false','reserv')
  ) t(fn,gammal,ny,namn) loop
    src:=pg_get_functiondef(r.fn::regproc);
    execute replace(src,r.gammal,r.ny);
    if not exists(select from zeus_selftest_inget_fastnar_476() where test=r.namn and not ok)
      then raise exception 'överlevde %',r.namn; end if;
    execute src;
  end loop;
end $$;
\ir ../../supabase/rollback/476_inget_fastnar.sql
do $$
begin
  if exists(select from zeus_agarko_klass where bunt_prefix='overlamning476') or to_regprocedure('zeus_vakt_476(uuid)') is not null or
     not exists(select from zeus_arende where signatur='prov476' and underlag?'historik_476')
    then raise exception 'rollback'; end if;
end $$;
rollback;
