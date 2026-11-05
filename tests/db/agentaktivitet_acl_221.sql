-- 221: zeus_agent_pr, zeus_agent_aktivitet och zeus_agent_pr_rapportera prövade som de riktiga rollerna (inte
-- som postgres, som går förbi RLS). service_role rapporterar; ägaren ser vyn; en annan inloggad ser inga rader
-- och får inte rapportera; anon får varken läsa eller anropa. Allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare
  n int; s jsonb; nekad boolean; a record;
  t0 timestamptz := now() + interval '1 hour';
  rader jsonb := jsonb_build_array(
    jsonb_build_object('pr_nummer', 9992221, 'gren', 'codex/acl-221', 'titel', 'acl codex', 'tillstand', 'utkast',
                       'skapad_at', now(), 'uppdaterad_at', t0),
    jsonb_build_object('pr_nummer', 9992222, 'gren', 'zeus/acl-221', 'titel', 'acl zeus', 'tillstand', 'mergad',
                       'skapad_at', now(), 'uppdaterad_at', t0, 'mergad_at', now()),
    jsonb_build_object('pr_nummer', 9992223, 'gren', 'feature/acl-221', 'titel', 'acl annat', 'tillstand', 'stangd',
                       'skapad_at', now(), 'uppdaterad_at', t0));
begin
  -- service_role rapporterar (som workflowet), två gånger.
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  execute 'set local role service_role';
  s := zeus_agent_pr_rapportera(rader);
  if s <> '{"nya": 3, "uppdaterade": 0}'::jsonb then raise exception '221 ACL: första rapporten gav %', s; end if;
  s := zeus_agent_pr_rapportera(rader);
  if s <> '{"nya": 0, "uppdaterade": 0}'::jsonb then raise exception '221 ACL: andra rapporten gav %', s; end if;
  nekad := false;
  begin
    insert into zeus_agent_pr (pr_nummer, agent, gren, tillstand, skapad_at, uppdaterad_at)
    values (9992224, 'codex', 'codex/x', 'oppen', now(), now());
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '221 ACL: service_role skrev tabellen direkt'; end if;
  execute 'reset role';

  -- Ägaren.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  execute 'set local role authenticated';
  select * into a from zeus_agent_aktivitet where agent = 'codex';
  if a.agent is null or a.senaste_pr <> 9992221 or a.oppna_pr < 1 then raise exception '221 ACL: ägaren såg fel codex-rad'; end if;
  select * into a from zeus_agent_aktivitet where agent = 'zeus_byggare';
  if a.agent is null or a.mergade_7d < 1 then raise exception '221 ACL: ägaren såg fel zeus_byggare-rad'; end if;
  if not exists (select 1 from zeus_agent_aktivitet where agent = 'annat') then raise exception '221 ACL: annat saknas'; end if;
  nekad := false;
  begin
    perform zeus_agent_pr_rapportera('[]'::jsonb);
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '221 ACL: ägaren (authenticated) fick anropa rapporteringen'; end if;
  nekad := false;
  begin
    update zeus_agent_pr set titel = 'x' where pr_nummer = 9992221;
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '221 ACL: ägaren skrev tabellen direkt'; end if;
  execute 'reset role';

  -- En annan inloggad.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"selftest@example.invalid"}', true);
  execute 'set local role authenticated';
  select count(*) into n from zeus_agent_aktivitet;
  if n <> 0 then raise exception '221 ACL: en annan inloggad såg % rader i vyn', n; end if;
  select count(*) into n from zeus_agent_pr;
  if n <> 0 then raise exception '221 ACL: en annan inloggad såg % PR-rader', n; end if;
  execute 'reset role';

  -- anon.
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role anon';
  nekad := false;
  begin
    perform 1 from zeus_agent_aktivitet limit 1;
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '221 ACL: anon läste vyn'; end if;
  nekad := false;
  begin
    perform zeus_agent_pr_rapportera('[]'::jsonb);
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '221 ACL: anon fick anropa rapporteringen'; end if;
  execute 'reset role';
end $$;
rollback;
\echo 'agentaktivitet_acl_221: service_role, ägaren, annan inloggad och anon ok'
