create function pg_temp.issue490(k text,amount numeric default 100,month date default date_trunc('month',now() at time zone 'Europe/Stockholm')::date) returns uuid language sql as $$
 select (public.zeus_extern_manad_skapa_490(k,'00000000-0000-4000-8000-000000000488',
 encode(sha256(convert_to(repeat('synthetic-month-',4),'UTF8')),'hex'),amount,month,'synthetic-model',1,2,
 'SYNTHETIC fixed prices for isolated tests only','SYNTHETIC OWNER APPROVAL FOR ISOLATED TESTS ONLY',array['simployer','framsikt'])->>'id')::uuid
$$;
do $$declare rejected boolean;begin
 rejected:=false;begin perform pg_temp.issue490('future-month-490',100,(date_trunc('month',now() at time zone 'Europe/Stockholm')+interval '1 month')::date);exception when others then rejected:=true;end;if not rejected then raise exception 'future month issued';end if;
 rejected:=false;begin perform pg_temp.issue490('over-limit-490',101);exception when others then rejected:=true;end;if not rejected then raise exception 'cap ignored';end if;
 insert into board_ledger values(null,'köp','godkänd',now(),4950);
 rejected:=false;begin perform pg_temp.issue490('global-limit-490');exception when others then rejected:=true;end;if not rejected then raise exception 'global cap ignored';end if;
 delete from board_ledger;
end$$;
create temp table fixture_grant490 as select pg_temp.issue490('synthetic-month-490') id;
do $$declare g uuid:=(select id from fixture_grant490);t text:=repeat('synthetic-month-',4);before numeric;rejected boolean;r jsonb;begin
 if pg_temp.issue490('synthetic-month-490')<>g then raise exception 'not idempotent';end if;
 rejected:=false;begin perform pg_temp.issue490('new-key-same-month');exception when others then rejected:=true;end;if not rejected then raise exception 'new request reset the month';end if;
 rejected:=false;begin perform pg_temp.issue488('oneoff-cannot-use-month',100);exception when others then rejected:=true;end;if not rejected then raise exception 'oneoff expanded';end if;
 r:=zeus_extern_budget_status_488(g,t);
 if r->>'purpose'<>'foretagsradar' or r->>'month'<>to_char(now() at time zone 'Europe/Stockholm','YYYY-MM') or (r->>'expiresAt')::timestamptz<>((date_trunc('month',now() at time zone 'Europe/Stockholm')+interval '1 month') at time zone 'Europe/Stockholm') then raise exception 'wrong period';end if;
 before:=zeus_budget_global_total();
 perform zeus_extern_anrop_reservera_488(g,t,'monthly-request-1',repeat('a',64),'simployer',90);
 rejected:=false;begin perform zeus_extern_anrop_reservera_488(g,t,'monthly-request-2',repeat('b',64),'simployer',11);exception when others then rejected:=true;end;if not rejected then raise exception 'monthly limit ignored';end if;
 perform zeus_extern_anrop_avrakna_488(g,t,'monthly-request-1',null,null,null,null);
 perform zeus_extern_budget_avsluta_488(g,false);
 if zeus_budget_global_total()<>before then raise exception 'unknown released';end if;
 rejected:=false;begin perform zeus_extern_budget_avsluta_488(g,true);exception when others then rejected:=true;end;if not rejected then raise exception 'unknown closed';end if;
 perform zeus_extern_anrop_avrakna_488(g,t,'monthly-request-1',1000,1000,'synthetic-model',repeat('c',64));
 perform zeus_extern_budget_avsluta_488(g,true);
 rejected:=false;begin perform pg_temp.issue490('closed-cannot-reset');exception when others then rejected:=true;end;if not rejected then raise exception 'close reset the month';end if;
 -- An expired previous-period row remains unusable and its full unknown hold remains counted.
 update zeus_extern_budget_488 set budget_month=(date_trunc('month',now() at time zone 'Europe/Stockholm')-interval '1 month')::date,
 issued_at=((date_trunc('month',now() at time zone 'Europe/Stockholm')-interval '1 month') at time zone 'Europe/Stockholm'),
 expires_at=(date_trunc('month',now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm'),status='revoked' where id=g;
 update zeus_extern_anrop_488 set status='unknown',cost_sek=null where grant_id=g;
 before:=zeus_budget_reserverat();
 if (zeus_extern_budget_status_488(g,t)->>'canSpend')::boolean then raise exception 'expired grant spendable';end if;
 rejected:=false;begin perform zeus_extern_anrop_reservera_488(g,t,'expired-request',repeat('e',64),'simployer',1);exception when others then rejected:=true;end;if not rejected then raise exception 'expiry ignored';end if;
 if zeus_budget_reserverat()<>before then raise exception 'expiry released hold';end if;
end$$;
do $$begin if exists(select from zeus_selftest_extern_manad_490() where not ok) then raise exception '490 selftest failed';end if;end$$;
set session authorization authenticator;set role service_role;
do $$declare rejected boolean;begin
 rejected:=false;begin perform public.zeus_extern_manad_skapa_490('service-cannot-issue','00000000-0000-4000-8000-000000000488',repeat('a',64),100,current_date,'synthetic-model',1,2,'SYNTHETIC price evidence only','SYNTHETIC owner evidence only',array['simployer']);exception when insufficient_privilege then rejected:=true;end;if not rejected then raise exception 'service issued grant';end if;
end$$;
reset role;set role authenticated;
do $$declare rejected boolean;begin
 rejected:=false;begin perform public.zeus_extern_manad_skapa_490('nonowner-cannot-issue','00000000-0000-4000-8000-000000000488',repeat('a',64),100,current_date,'synthetic-model',1,2,'SYNTHETIC price evidence only','SYNTHETIC owner evidence only',array['simployer']);exception when others then rejected:=true;end;if not rejected then raise exception 'nonowner issued grant';end if;
end$$;
reset role;reset session authorization;
select 'PASS: monthly cap, global cap, separate oneoff, exact period, replay, no reset, unknown retention and ACL' result;
