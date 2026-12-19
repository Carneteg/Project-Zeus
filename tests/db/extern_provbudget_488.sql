-- Nightly runner contract: it reads test, ok AND detalj from every suite.
select test,ok,detalj from zeus_selftest_extern_budget_488();
do $$begin if exists(select from zeus_selftest_extern_budget_488() where not ok) then raise exception '488 selftest failed';end if;end$$;
-- Entire fixture is disposable, synthetic and never deployed.
insert into board_projects values('00000000-0000-4000-8000-000000000488',null,'kommunradar');
insert into zeus_projekt_import values('00000000-0000-4000-8000-000000000488','Carneteg/kommunradar');
-- Freeze the request once: psql executes these statements in separate transactions.
create temp table fixture_expiry488 as select now()+interval '1 hour' as expires_at;
create function pg_temp.issue488(k text,amount numeric default 25) returns uuid language sql as $$
 select (public.zeus_extern_budget_skapa_488(k,'00000000-0000-4000-8000-000000000488',
 encode(sha256(convert_to(repeat('synthetic-token-',4),'UTF8')),'hex'),amount,(select expires_at from fixture_expiry488),'synthetic-model',1,2,
 'SYNTHETIC fixed budget prices, not real provider prices','SYNTHETIC OWNER APPROVAL FOR ISOLATED TESTS ONLY',array['simployer','framsikt'])->>'id')::uuid
$$;
create temp table fixture_grant488 as select pg_temp.issue488('synthetic-grant-488') id;
do $test$
declare g uuid:=(select id from fixture_grant488);t text:=repeat('synthetic-token-',4);r jsonb;x numeric;rejected boolean;
begin
 if zeus_budget_global_total()<>25 or zeus_budget_reserverat()<>25 then raise exception 'grant not counted globally';end if;
 -- Same owner request is idempotent. Exact expiry is part of the command.
 perform pg_temp.issue488('synthetic-grant-488');
 if (select count(*) from zeus_extern_budget_488)<>1 then raise exception 'duplicate grant';end if;
 update zeus_installningar set varde='true' where nyckel='nodstopp';
 if (zeus_extern_budget_status_488(g,t)->>'canSpend')::boolean is true then raise exception 'stop ignored by status';end if;
 rejected:=false;begin perform zeus_extern_anrop_reservera_488(g,t,'stop-test',repeat('a',64),'simployer',1);exception when others then rejected:=true;end;if not rejected then raise exception 'stop ignored';end if;
 update zeus_installningar set varde='false' where nyckel='nodstopp';
 r:=zeus_extern_budget_status_488(g,t);if not (r->>'canSpend')::boolean or r->>'scope'<>'kommunradar' then raise exception 'bad status';end if;
 foreach t in array array['wrong-token','wrong-token-with-more-than-thirty-two-characters'] loop
  rejected:=false;begin perform zeus_extern_budget_status_488(g,t);exception when others then rejected:=true;end;
  if not rejected then raise exception 'invalid token accepted';end if;
 end loop;t:=repeat('synthetic-token-',4);
 rejected:=false;begin perform pg_temp.issue488('over-limit-488',26);exception when others then rejected:=true;end;if not rejected then raise exception '26 accepted';end if;
 insert into board_ledger values(null,'köp','godkänd',now(),4980);
 rejected:=false;begin perform pg_temp.issue488('global-limit-488',1);exception when others then rejected:=true;end;
 if not rejected then raise exception 'global limit ignored';end if;delete from board_ledger;
 rejected:=false;begin perform zeus_extern_anrop_reservera_488(g,t,'bad-company',repeat('a',64),'other',1);exception when others then rejected:=true;end;if not rejected then raise exception 'scope ignored';end if;
 r:=zeus_extern_anrop_reservera_488(g,t,'request-1',repeat('a',64),'simployer',1);
 if (r->>'duplicate')::boolean then raise exception 'first duplicate';end if;
 r:=zeus_extern_anrop_reservera_488(g,t,'request-1',repeat('a',64),'simployer',1);
 if not (r->>'duplicate')::boolean then raise exception 'replay not bound';end if;
 rejected:=false;begin perform zeus_extern_anrop_reservera_488(g,t,'request-1',repeat('b',64),'simployer',1);exception when others then rejected:=true;end;if not rejected then raise exception 'payload collision accepted';end if;
 r:=zeus_extern_anrop_avrakna_488(g,t,'request-1',1000,1000,'synthetic-model',repeat('c',64));
 if (r->>'costSEK')::numeric<>0.003 then raise exception 'bad usage valuation';end if;
 if zeus_manad_kostnad(null)<>0.003 or zeus_budget_reserverat()<>24.997 or zeus_budget_global_total()<>25 then raise exception 'double or missing count';end if;
 perform zeus_extern_anrop_avrakna_488(g,t,'request-1',1000,1000,'synthetic-model',repeat('c',64));
 rejected:=false;begin perform zeus_extern_anrop_avrakna_488(g,t,'request-1',2000,1000,'synthetic-model',repeat('c',64));exception when others then rejected:=true;end;if not rejected then raise exception 'settlement collision';end if;
 rejected:=false;begin perform zeus_extern_anrop_reservera_488(g,t,'request-2',repeat('d',64),'framsikt',24.001);exception when others then rejected:=true;end;if not rejected then raise exception 'local limit ignored';end if;
 perform zeus_extern_anrop_reservera_488(g,t,'request-2',repeat('d',64),'framsikt',0.5);
 perform zeus_extern_anrop_avrakna_488(g,t,'request-2',null,null,null,null);
 if zeus_budget_global_total()<>25 then raise exception 'unknown released';end if;
 rejected:=false;begin perform zeus_extern_budget_avsluta_488(g,true);exception when others then rejected:=true;end;if not rejected then raise exception 'unknown closed';end if;
 perform zeus_extern_budget_avsluta_488(g,false);
 if zeus_budget_global_total()<>25 then raise exception 'revoke released';end if;
 rejected:=false;begin perform zeus_extern_anrop_reservera_488(g,t,'request-3',repeat('e',64),'framsikt',1);exception when others then rejected:=true;end;if not rejected then raise exception 'revoked spent';end if;
 -- Settlement remains possible after revoke, but new reservations do not.
 perform zeus_extern_anrop_avrakna_488(g,t,'request-2',500,500,'synthetic-model',repeat('f',64));
 perform zeus_extern_budget_avsluta_488(g,true);
 if zeus_budget_reserverat()<>0 or zeus_manad_kostnad(null)<>0.0045 or zeus_budget_global_total()<>0.0045 then raise exception 'close not reconciled';end if;
end $test$;
-- Public tables are never directly accessible; only token-scoped methods are exposed.
set session authorization authenticator;set role anon;
do $$begin
 if has_function_privilege('anon','public.zeus_extern_budget_status_488(uuid,text)','execute') then raise exception 'anon RPC';end if;
 if has_table_privilege('anon','public.zeus_extern_budget_488','SELECT') then raise exception 'public ledger';end if;
 if has_function_privilege('anon','public.zeus_extern_budget_skapa_488(text,uuid,text,numeric,timestamptz,text,numeric,numeric,text,text,text[])','execute') then raise exception 'anon issuer';end if;
end $$;
reset role;reset session authorization;
select 'PASS: grant, global limit, scoped capability, reservation, replay, accounting, unknown retention, revoke, settlement and ACL' result;
