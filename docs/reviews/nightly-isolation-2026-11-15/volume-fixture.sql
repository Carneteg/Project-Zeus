-- SYNTHETIC local data. Original immutable log guards stay enabled.
begin;
 do $$begin if current_database()not like 'zeus_selftest_%'then raise exception 'isolated DB required';end if;end$$;
 with routes as(select row_number()over(order by r.klass,r.ordning) rn,r.* from zeus_routing r join zeus_providers p on p.id=r.provider and p.aktiv join zeus_model_prices mp on mp.provider=r.provider and mp.model=r.model and mp.aktiv and mp.tier<>'abonnemang' where r.klass in('koda-liten','koda-stor','granska')),
 gv as(select * from zeus_styrkontrakt_aktiv())
 insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256,prompt_version)
 select w.id,r.klass,r.provider,r.model,'reserverad',0.001,'nightcheck:'||i::text||':build:'||(i%44)::text,'nightcheck-synthetic',gv.version,gv.sha256,
 case when r.klass like 'koda-%' then 'zeus_projektbygge_synthetic' else 'nightcheck-synthetic' end
 from generate_series(1,3988)i join routes r on r.rn=(i-1)%(select count(*)from routes)+1 cross join gv
 cross join zeus_workspaces w where w.slug='projekt';
 update zeus_vaxel_log set status='klar',tokens_in=1000,tokens_out=100,kostnad_sek=0.001 where exekverare='nightcheck-synthetic';
 commit;
