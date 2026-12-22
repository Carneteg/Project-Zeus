begin;
-- 497 ändrar vägen till ägaren och provas för sig; här provas källan före 497.
\ir ../../supabase/rollback/497_tekniskt_hos_zeus.sql
\ir ../../supabase/rollback/476_inget_fastnar.sql
do $$
declare n bigint:=(select count(*) from zeus_arende); b bigint:=(select count(*) from zeus_agarbeslut);
begin
  if (select count(*) from zeus_selftest_kontrollprov_335() where ok)<>18 or
     (select count(*) from zeus_selftest_teknisk_plan_426() where ok)<>7 then
    raise exception '475 regression i 335 eller 426';
  end if;
  raise notice '335 18/18, 426 7/7';
  if (select count(*) from zeus_selftest_leveranskvittens_475() where ok)<>7 or
     n<>(select count(*) from zeus_arende) or b<>(select count(*) from zeus_agarbeslut)
    then raise exception '475 självtest eller läckage'; end if;
  raise notice '475 7/7';
end $$;

-- Enbart i X7. Ersätt modellvalet för att pröva hela 261 utan nycklar eller transport.
savepoint prov;
create or replace function public.zeus_utredning_valj_modell(p_inblandade jsonb)
returns jsonb language sql security definer set search_path=public as $$
 select '{"leverantor":"anthropic","modell":"claude-sonnet-5-5","avslappad":false}'::jsonb
$$;
do $$
declare a uuid; b uuid; s text:=gen_random_uuid()::text;
begin
  insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,ansvarig,nasta_atgard,skapad_at)
    values('arbete','prov',s,'Pant','utan uppdrag','claude','läs',now()-interval '25 hours') returning id into a;
  insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,ansvarig,nasta_atgard,skapad_at)
    values('incident','prov',s||'b','Pant','nytt','codex','läs',now()-interval '23 hours') returning id into b;
  perform zeus_utredning_svep();
  perform zeus_utredning_svep();
  if (select count(*) from zeus_utredning where arende_id=a and task_id is not null)<>1 or
     exists(select from zeus_utredning where arende_id=b) then raise exception '475 utredning'; end if;
  update zeus_arende set leverans_sedan_475=now()-interval '49 hours' where id=a;
  perform zeus_utredning_svep();
  perform zeus_utredning_svep();
  if (select count(*) from zeus_agarbeslut where bunt='utredning269:'||a)<>1 then raise exception '475 kort'; end if;
end $$;
rollback to prov;

do $$
declare r record; src text;
begin
  for r in select * from (values
    ('zeus_leveranssteg_475(zeus_arende)','24 hours','26 hours','24 h%'),
    ('zeus_leveranssteg_475(zeus_arende)','48 hours','72 hours','48 h%'),
    ('zeus_leveranssteg_475(zeus_arende)','7 days','8 days','info%'),
    ('zeus_leveransvakt_475()','governance_escalation|','annat|','governance%'),
    ('zeus_leveranskvittens_475(uuid,text,timestamptz)','a.ansvarig is distinct from p_ansvarig','false','rätt%'),
    ('zeus_utredning_agarfraga_269(uuid)','x.signatur=a.signatur','x.id=a.id','48 h%')
  ) v(fn,fore,efter,namn) loop
    src:=pg_get_functiondef(r.fn::regprocedure);
    execute replace(src,r.fore,r.efter);
    if not exists(select from zeus_selftest_leveranskvittens_475() where test like r.namn and not ok)
      then raise exception '475 missade %',r.namn; end if;
    execute src;
  end loop;
end $$;
\ir ../../supabase/rollback/475_leveranskvittens.sql
do $$
begin
  if (select count(*) from zeus_selftest_kontrollprov_335() where ok)<>18 or
     (select count(*) from zeus_selftest_teknisk_plan_426() where ok)<>7 then
    raise exception '475 regression i 335 eller 426';
  end if;
  raise notice '335 18/18, 426 7/7';
  if md5(pg_get_functiondef('zeus_utredning_svep()'::regprocedure))<>'d311b7fdba3d120df45b9ca3f47df821'
    or md5(pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure))<>'9197f245971f91070d4fba52c0f1a884'
    or md5(pg_get_functiondef('zeus_utredning_agarfraga_269(uuid)'::regprocedure))<>'15d1a358e62a9de8c1912ad8948185ab'
    or to_regprocedure('zeus_selftest_leveranskvittens_475()') is not null then raise exception '475 rollback'; end if;
end $$;
rollback;
