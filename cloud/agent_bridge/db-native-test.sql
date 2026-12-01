-- Native synthetic regression test, isolated preview ONLY. Never execute on main.
-- Confirm exact preview project ref outside SQL, db-pilot.sql installed, no real users.
-- All writes are transaction-local and rolled back. IDs are artificial.
begin;
grant zeus_bridge_runtime to postgres with set true;
insert into auth.users(id) values ('11111111-1111-4111-8111-111111111111');
insert into auth.oauth_clients(id,registration_type,redirect_uris,grant_types,client_type,token_endpoint_auth_method) values
('22222222-2222-4222-8222-222222222222','manual','https://example.invalid/callback','authorization_code','public','none'),
('33333333-3333-4333-8333-333333333333','manual','https://example.invalid/callback2','authorization_code','public','none');
insert into auth.sessions(id,user_id,oauth_client_id,created_at,updated_at,not_after) values
('44444444-4444-4444-8444-444444444444','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222',now(),now(),now()+interval '10 minutes');
insert into zeus_bridge_pilot.access(role,user_id,client_id,enabled) values
('chatgpt','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222',true),
('claude','11111111-1111-4111-8111-111111111111','33333333-3333-4333-8333-333333333333',true);
update zeus_bridge_pilot.state set state=jsonb_set(jsonb_set(state,'{expiresAt}',to_jsonb((extract(epoch from now()+interval '10 minutes')*1000)::bigint)), '{subscription}', jsonb_build_object('expiresAt',(extract(epoch from now()+interval '10 minutes')*1000)::bigint)) where id='zeus-1238-isolated';
set local role zeus_bridge_runtime;
do $$ declare n integer; begin
 if current_user <> 'zeus_bridge_runtime' then raise exception 'wrong role'; end if;
 if not zeus_bridge_pilot.allowed('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','44444444-4444-4444-8444-444444444444','chatgpt') then raise exception 'valid access denied'; end if;
 if zeus_bridge_pilot.allowed('11111111-1111-4111-8111-111111111111','33333333-3333-4333-8333-333333333333','44444444-4444-4444-8444-444444444444','claude') then raise exception 'wrong client accepted'; end if;
 if not zeus_bridge_pilot.role_enabled('claude') then raise exception 'enabled role denied'; end if;
 if has_schema_privilege(current_user,'public','USAGE') or has_table_privilege(current_user,'zeus_bridge_pilot.access','SELECT') or has_table_privilege(current_user,'zeus_bridge_pilot.state','INSERT') then raise exception 'excess access'; end if;
 update zeus_bridge_pilot.state set state=state,version=version+1 where id='zeus-1238-isolated' and version=0 and zeus_bridge_pilot.allowed('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','44444444-4444-4444-8444-444444444444','chatgpt') and zeus_bridge_pilot.role_enabled('claude') and (state->>'expiresAt')::bigint>extract(epoch from clock_timestamp())*1000 and (state#>>'{subscription,expiresAt}')::bigint>extract(epoch from clock_timestamp())*1000;
 get diagnostics n = row_count; if n<>1 then raise exception 'valid CAS denied'; end if;
 update zeus_bridge_pilot.state set version=version+1 where id='zeus-1238-isolated' and version=0;
 get diagnostics n=row_count; if n<>0 then raise exception 'stale CAS accepted'; end if;
end $$;
reset role;
update zeus_bridge_pilot.access set enabled=false where role='claude';
set local role zeus_bridge_runtime;
do $$ declare n integer; begin
 if zeus_bridge_pilot.role_enabled('claude') then raise exception 'revoked target accepted'; end if;
 update zeus_bridge_pilot.state set version=version+1 where id='zeus-1238-isolated' and version=1 and zeus_bridge_pilot.role_enabled('claude');get diagnostics n=row_count;
 if n<>0 then raise exception 'disabled target CAS accepted'; end if;
end $$;
reset role;
update auth.oauth_clients set deleted_at=now() where id='22222222-2222-4222-8222-222222222222';
do $$ begin if zeus_bridge_pilot.allowed('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','44444444-4444-4444-8444-444444444444','chatgpt') then raise exception 'deleted client accepted'; end if; end $$;
update auth.oauth_clients set deleted_at=null where id='22222222-2222-4222-8222-222222222222';
update auth.users set banned_until=now()+interval '1 hour' where id='11111111-1111-4111-8111-111111111111';
do $$ begin if zeus_bridge_pilot.allowed('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','44444444-4444-4444-8444-444444444444','chatgpt') then raise exception 'banned user accepted'; end if; end $$;
update auth.users set banned_until=null where id='11111111-1111-4111-8111-111111111111';
update auth.sessions set not_after=now()-interval '1 second' where id='44444444-4444-4444-8444-444444444444';
do $$ begin if zeus_bridge_pilot.allowed('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','44444444-4444-4444-8444-444444444444','chatgpt') then raise exception 'expired session accepted'; end if; end $$;
-- Isolated Auth-hook check; no real user, token or OAuth client is issued.
insert into zeus_bridge_pilot.settings(singleton,resource_url) values (true,'https://pilot.example.invalid/api/mcp');
do $$ declare e jsonb; r jsonb; begin
 if not has_function_privilege('supabase_auth_admin','zeus_bridge_pilot.access_token_hook(jsonb)','EXECUTE') or has_function_privilege('zeus_bridge_runtime','zeus_bridge_pilot.access_token_hook(jsonb)','EXECUTE') or has_function_privilege('authenticated','zeus_bridge_pilot.access_token_hook(jsonb)','EXECUTE') then raise exception 'hook grant denied'; end if;
 e='{"user_id":"11111111-1111-4111-8111-111111111111","claims":{"sub":"11111111-1111-4111-8111-111111111111","client_id":"22222222-2222-4222-8222-222222222222","aud":"authenticated","role":"authenticated","scope":"openid"}}';
 r=zeus_bridge_pilot.access_token_hook(e);
 if r#>>'{claims,aud}' <> 'https://pilot.example.invalid/api/mcp' or r#>>'{claims,zeus_pilot}' <> 'zeus-1238-isolated' then raise exception 'hook valid audience denied'; end if;
 r=zeus_bridge_pilot.access_token_hook(jsonb_set(e,'{claims,scope}',to_jsonb('openid email'::text)));
 if r#>'{claims,zeus_pilot}' is not null then raise exception 'unapproved scope minted pilot claim'; end if;
 r=zeus_bridge_pilot.access_token_hook(e #- '{claims,scope}');
 if r#>'{claims,zeus_pilot}' is not null then raise exception 'missing scope minted pilot claim'; end if;
 r=zeus_bridge_pilot.access_token_hook(jsonb_set(e,'{claims,client_id}',to_jsonb('33333333-3333-4333-8333-333333333333'::text)));
 if r#>>'{claims,aud}' <> 'authenticated' or r#>'{claims,zeus_pilot}' is not null then raise exception 'disabled client minted pilot claim'; end if;
 r=zeus_bridge_pilot.access_token_hook(jsonb_set(e,'{user_id}',to_jsonb('55555555-5555-4555-8555-555555555555'::text)));
 if r#>'{claims,zeus_pilot}' is not null then raise exception 'wrong user minted pilot claim'; end if;
 r=zeus_bridge_pilot.access_token_hook(e #- '{claims,client_id}');
 if r#>>'{claims,aud}' <> 'authenticated' or r#>'{claims,zeus_pilot}' is not null then raise exception 'ordinary login minted pilot claim'; end if;
end $$;
rollback;

