-- Isolated Postgres/Supabase test database only. Every synthetic row rolls back.
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
-- Existing SQL-only fixture flag; never an owner claim or production write.
select set_config('zeus.svar_backfill','1',true);
create function pg_temp.prova277() returns void language plpgsql as $$
declare
  q uuid; rid bigint; p jsonb; proof jsonb; quality jsonb; bad jsonb; got uuid;
  scenario text; n int:=0; expect_ok boolean; report zeus_merge_rapport;
  head text:=repeat('a',40); sha text:=repeat('c',40); nr int:=990277;
  at timestamptz:=date_trunc('second',now()-interval '1 minute');
begin
 quality:=jsonb_build_object('version',1,'policy_version','681-v1','head_sha',head,'riskklass','lag',
   'kontroller',jsonb_build_object('ci',true,'relevanta_tester',true),'blockerande_fynd',false);
 foreach scenario in array array['valid_ja','valid_verkstalld','missing_time','invalid_time','future_time',
   'wrong_pr','wrong_sha','wrong_head','wrong_repo','wrong_base','extra_field','string_pr',
   'late_ja','same_second_ja','missing_identity','empty_identity','no_answer','nej','wrong_type',
   'wrong_source','owner_wrong_pr','wrong_bundle','created_after_answer','expired','quality_red','head_mismatch',
   'historical_652'] loop
  begin
   expect_ok:=scenario in ('valid_ja','valid_verkstalld');
   q:=zeus_agarbeslut_skapa_v2(jsonb_build_object('typ','ovrigt','kategori','mandat','fragat_av','cockpit_atgard',
     'pr_nummer',nr,'bunt','cockpit272:'||nr||':'||head,'rubrik','Syntetiskt 277-prov',
     'forklaring','Endast isolerat syntetiskt regressionsprov.',
     'rekommendation','Endast ett syntetiskt parserprov.','risk','Ingen extern effekt i detta isolerade prov.',
     'alternativ',jsonb_build_array('Ja','Nej'),'vid_ja','Manuell merge av denna head.',
     'vid_nej','Ingen merge beställs.'));
   update zeus_agarbeslut set status='ja',svar_av='synthetic-owner',
     skapad_at=at-interval '2 minutes',besvarad_at=at-interval '1 minute',forfaller_at=null where id=q;
   proof:=jsonb_build_object('version',1,'repo','Carneteg/Project-Zeus','base','main','pr',nr,
     'head_sha',head,'merge_sha',sha,'merged_at',to_char(at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
   case scenario
    when 'valid_verkstalld' then update zeus_agarbeslut set status='verkstalld' where id=q;
    when 'missing_time' then proof:=proof-'merged_at';
    when 'invalid_time' then proof:=proof||'{"merged_at":"2026-02-30T12:00:00Z"}';
    when 'future_time' then proof:=proof||'{"merged_at":"2099-01-01T12:00:00Z"}';
    when 'wrong_pr' then proof:=proof||jsonb_build_object('pr',nr+1);
    when 'wrong_sha' then proof:=proof||jsonb_build_object('merge_sha',repeat('d',40));
    when 'wrong_head' then proof:=proof||jsonb_build_object('head_sha',repeat('d',40));
    when 'wrong_repo' then proof:=proof||'{"repo":"Other/Repo"}';
    when 'wrong_base' then proof:=proof||'{"base":"other"}';
    when 'extra_field' then proof:=proof||'{"approved":true}';
    when 'string_pr' then proof:=proof||jsonb_build_object('pr',nr::text);
    when 'late_ja' then update zeus_agarbeslut set besvarad_at=at+interval '1 second' where id=q;
    when 'same_second_ja' then update zeus_agarbeslut set besvarad_at=at where id=q;
    when 'missing_identity' then update zeus_agarbeslut set svar_av=null where id=q;
    when 'empty_identity' then update zeus_agarbeslut set svar_av='   ' where id=q;
    when 'no_answer' then update zeus_agarbeslut set svar=null where id=q;
    when 'nej' then update zeus_agarbeslut set status='nej',svar='nej' where id=q;
    when 'wrong_type' then update zeus_agarbeslut set typ='merge_pr',status='ja' where id=q;
    when 'owner_wrong_pr' then update zeus_agarbeslut set pr_nummer=nr+1 where id=q;
    when 'wrong_source' then update zeus_agarbeslut set fragat_av='other' where id=q;
    when 'wrong_bundle' then update zeus_agarbeslut set bunt='cockpit272:'||nr||':'||repeat('b',40) where id=q;
    when 'created_after_answer' then update zeus_agarbeslut set skapad_at=at where id=q;
    when 'expired' then update zeus_agarbeslut set forfaller_at=at-interval '1 second' where id=q;
    when 'historical_652' then
      update zeus_agarbeslut set pr_nummer=652,fragat_av='codex',bunt=null,status='nej',svar='nej',
        besvarad_at='2026-11-09T14:53:06.413081Z' where id=q;
      proof:=proof||jsonb_build_object('pr',652,'head_sha','c2a19a0edb65aa0328974e98c0369b5bb85433cf',
        'merge_sha','577ebd7fa81d36999de9866eb32f7f77af3f2dc3','merged_at','2026-11-08T06:07:50Z');
    else null;
   end case;
   if scenario<>'no_answer' then
     update zeus_agarbeslut set svar=case when scenario in ('nej','historical_652') then 'nej' else 'ja' end where id=q;
   end if;
   if scenario='historical_652' and zeus_cockpit_merge_ja_277(652,'577ebd7fa81d36999de9866eb32f7f77af3f2dc3',proof) is not null then
     raise exception '277 historical 652 was hidden';end if;
   got:=zeus_cockpit_merge_ja_277(nr,sha,proof);
   if (got is not null) is distinct from (expect_ok or scenario in ('quality_red','head_mismatch')) then
     raise exception '277 helper mismatch: % %',scenario,got;end if;
   bad:=jsonb_build_object('version',1,'auto',false,'pr',nr,'sha',sha,'head_sha',head,
     'ci','gron','c_lista',jsonb_build_array('supabase/migrations/277_cockpit_mergebevis.sql'),
     'skal',jsonb_build_array('filer i C-listan'),'kvalitet',quality,'merge_identity',proof);
   if scenario='quality_red' then bad:=jsonb_set(bad,'{kvalitet,kontroller,ci}','false');end if;
   if scenario='head_mismatch' then bad:=bad||jsonb_build_object('head_sha',repeat('d',40));end if;
   rid:=zeus_merge_rapportera(sha,nr,'synthetic-owner',bad);
   update zeus_merge_rapport set rapporterad_at=now()-interval '31 minutes' where id=rid;
   perform zeus_merge_vakt();
   select * into report from zeus_merge_rapport where id=rid;
   if report.via_verkstallare is distinct from expect_ok
     or ((report.arende_id is null) is distinct from expect_ok) then
     raise exception '277 route mismatch: % via=% incident=%',scenario,report.via_verkstallare,report.arende_id;
   end if;
   -- Cockpit may record technical merge completion, but never a late/invalid yes.
   if scenario<>'wrong_type' then
     p:=jsonb_build_object('version',1,'pr',nr,'head_sha',head,'rubrik','Syntetiskt 277-prov',
       'kontrollerad_at',now(),'lank','https://github.com/Carneteg/Project-Zeus/pull/'||nr,
       'ci_url','https://github.com/Carneteg/Project-Zeus/commit/'||head||'/checks',
       'ci','gron','granskning','saknas','kvalitet',bad->'kvalitet','agare_kravs',true,'kallor_ok',true,'redo',false,
       'pr_lage','mergad','merge_sha',sha,'merge_ci','gron','merge_identity',proof);
     perform zeus_cockpit_rapportera_272(p);
     if scenario in ('late_ja','same_second_ja','missing_identity','empty_identity','no_answer','wrong_source',
                     'wrong_bundle','created_after_answer','expired','quality_red')
        and (select status from zeus_agarbeslut where id=q)='verkstalld' then
       raise exception '277 invalid answer executed: %',scenario;end if;
     if expect_ok and (select status from zeus_agarbeslut where id=q)<>'verkstalld' then
       raise exception '277 valid answer not executed: %',scenario;end if;
   end if;
   raise exception '277_case_rollback';
  exception when others then
   if sqlerrm<>'277_case_rollback' then raise;end if;
  end;
  n:=n+1;raise notice '277 ok: %',scenario;
 end loop;
 if n<>27 then raise exception '277 case count %',n;end if;
 if has_function_privilege('anon','zeus_merge_identitet_277(jsonb,int,text)','execute')
   or has_function_privilege('authenticated','zeus_cockpit_merge_ja_277(int,text,jsonb)','execute')
   or has_function_privilege('service_role','zeus_cockpit_merge_ja_277(int,text,jsonb)','execute') then
   raise exception '277 helpers became a new API channel';end if;
end $$;
select pg_temp.prova277();

create function pg_temp.mutera277(sig text, fran text, till text, expected text)
returns text language plpgsql as $$
declare original text; mutated text; caught text;
begin
  original:=pg_get_functiondef(sig::regprocedure);
  mutated:=replace(original,fran,till);
  if mutated=original then raise exception '277 mutation has no target: %',sig;end if;
  begin
    execute mutated;
    begin perform pg_temp.prova277();
    exception when others then caught:=sqlerrm;end;
    raise exception '277_mutation_rollback';
  exception when others then
    if sqlerrm<>'277_mutation_rollback' then raise;end if;
  end;
  if caught is null or position(expected in caught)=0 then
    raise exception '277 mutation not caught as expected: % got %',expected,caught;end if;
  return '277 mutation caught: '||expected;
end $$;
select pg_temp.mutera277('zeus_cockpit_merge_ja_277(integer,text,jsonb)',
  'and a.besvarad_at<at','','277 helper mismatch: late_ja');
select pg_temp.mutera277('zeus_cockpit_merge_ja_277(integer,text,jsonb)',
  'and a.bunt=''cockpit272:''||p_pr||'':''||(p_bevis->>''head_sha'')','','277 helper mismatch: wrong_head');
select pg_temp.mutera277('zeus_cockpit_merge_ja_277(integer,text,jsonb)',
  'a.pr_nummer=p_pr','true','277 helper mismatch: owner_wrong_pr');
select pg_temp.mutera277('zeus_cockpit_merge_ja_277(integer,text,jsonb)',
  'and a.svar=''ja''','','277 helper mismatch: no_answer');
select pg_temp.mutera277('zeus_merge_identitet_277(jsonb,integer,text)',
  'or p->>''merge_sha'' is distinct from p_merge','','277 helper mismatch: wrong_sha');
select pg_temp.mutera277('zeus_merge_vakt()',
  'and zeus_kvalitet_giltig(r.auto_bevis->''kvalitet'',r.auto_bevis->>''head_sha'')','','277 route mismatch: quality_red');
select pg_temp.mutera277('zeus_cockpit_merge_ja_277(integer,text,jsonb)',
  E'and nullif(btrim(a.svar_av,E'' \\t\\r\\n\\013\\f''),'''') is not null','','277 helper mismatch: missing_identity');
select pg_temp.mutera277('zeus_cockpit_rapportera_272(jsonb)',
  'and zeus_kvalitet_giltig(p->''kvalitet'',sha)','','277 invalid answer executed: quality_red');
rollback;
