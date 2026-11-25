-- 361: det driftlika provet som de riktiga rollerna (inte som postgres, som går förbi RLS). Körs av
-- tests/db/kodhandelser_361.sh efter att 361 är installerad. Allt rullas tillbaka.
-- Händelsen 2026-11-25 (AGENTS.md, AGARBESLUT 2026-11-25 (regeln i #1062)): 07:08:43–07:08:48 CET stängdes 13 PR:er från ägarens konto, och
-- 07:42 CET pushades en main-merge till claude/routning-skriva-353. Workflowet skickar varje händelse som service_role.
\set ON_ERROR_STOP on
begin;
do $$
declare
  s jsonb; n integer; a record; nekad boolean;
  prs constant integer[] := array[1030, 1031, 1034, 1035, 1036, 1043, 1046, 1047, 1049, 1050, 1053, 1056, 1058];
  grenar constant text[] := array['cursor/projektmall-besok-26e9', 'cursor/vaxeln-eval-klassa-26e9', 'cursor/ladda-upp-underlag-26e9',
    'codex/url-egen-repovag', 'cursor/satt-malprofil-26e9', 'codex/byggplan-jsonblock', 'cursor/kommandobryggan-flikar-e4c9',
    'claude/mingle-baslinje-354', 'claude/plan-omforsok-356', 'claude/routning-skriva-353', 'codex/spaning-verifierare',
    'codex/rokprov-lagevy', 'claude/fasgrind-agaren-357'];
  t0 constant timestamptz := timestamptz '2026-11-25 07:08:43+01';
  repo constant text := 'Carneteg/Project-Zeus';
begin
  -- service_role registrerar som workflowet.
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  execute 'set local role service_role';
  for i in 1 .. 13 loop
    s := zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:' || (46000000000 + i), 'repo', repo,
           'tid', t0 + make_interval(secs => (i * 5) / 13), 'pr', prs[i], 'handelse', 'stangd', 'aktor', 'Carneteg',
           'gren', grenar[i], 'head_sha', repeat('b', 40)));
    if (s ->> 'ny')::boolean is not true then raise exception '361 drift: stängning % gav %', i, s; end if;
  end loop;
  s := zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:46000000001', 'repo', repo, 'tid', t0, 'pr', 1030,
         'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', grenar[1]));
  if (s ->> 'ny')::boolean is not false then raise exception '361 drift: samma körning gav en ny rad'; end if;
  -- Main-merge till Claudes gren från ägarens konto: utan känd part larmar den inte (bara massstängningen gör det).
  perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:46000000100', 'repo', repo,
            'tid', timestamptz '2026-11-25 07:42:00+01', 'handelse', 'pushad', 'aktor', 'Carneteg',
            'gren', 'claude/routning-skriva-353', 'pr', 1050, 'head_sha', repeat('c', 40)));
  -- Samma push med Cursors märke (via_app eller commit) larmar.
  perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:46000000101', 'repo', repo,
            'tid', timestamptz '2026-11-25 07:42:05+01', 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'cursor',
            'via_app', 'cursor', 'gren', 'claude/routning-skriva-353', 'head_sha', repeat('d', 40)));
  -- Reserven (Claude) på Codex gren fem timmar efter Codex senaste push, och Cursor på samma gren.
  perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:46000000200', 'repo', repo,
            'tid', timestamptz '2026-11-25 02:00:00+01', 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'codex',
            'gren', 'codex/byggplan-jsonblock', 'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
  perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:46000000201', 'repo', repo,
            'tid', timestamptz '2026-11-25 07:30:00+01', 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'claude',
            'gren', 'codex/byggplan-jsonblock', 'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
  perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:46000000202', 'repo', repo,
            'tid', timestamptz '2026-11-25 07:31:00+01', 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'cursor',
            'gren', 'codex/byggplan-jsonblock', 'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
  nekad := false;
  begin
    insert into zeus_kodhandelse (github_id, tid, repo, pr, handelse, aktor, gren_kalla) values ('pr:1', now(), repo, 1, 'stangd', 'x', 'ingen');
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '361 drift: service_role skrev tabellen direkt'; end if;
  execute 'reset role';

  -- Ägaren läser.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  execute 'set local role authenticated';
  select count(*) into n from zeus_kodhandelser where handelse = 'stangd' and larm = array['massstangning'];
  if n <> 13 then raise exception '361 drift: % av 13 stängningar fick larmet massstangning', n; end if;
  select count(*) into n from zeus_kodhandelser where github_id = 'push:46000000100' and larm = '{}' and gren_part = 'claude';
  if n <> 1 then raise exception '361 drift: main-mergen utan känd part'; end if;
  select count(*) into n from zeus_kodhandelser where github_id in ('push:46000000101', 'push:46000000202')
                                                  and larm = array['annan_parts_gren'];
  if n <> 2 then raise exception '361 drift: % av 2 pushar till annan parts gren larmade', n; end if;
  select count(*) into n from zeus_kodhandelser where github_id = 'push:46000000201' and larm = '{}';
  if n <> 1 then raise exception '361 drift: reservens push larmade'; end if;
  select * into a from zeus_kodhandelse_dygn where dag = date '2026-11-25';
  if a.dag is null or a.handelser <> 18 or a.stangda <> 13 or a.pushar <> 5 or a.larm <> 15 or a.larm_massstangning <> 13
     or a.larm_annan_parts_gren <> 2 or a.av_okand <> 14 or a.av_cursor <> 2 then
    raise exception '361 drift: dygnet blev %', coalesce(row_to_json(a)::text, 'inget');
  end if;
  nekad := false;
  begin
    perform zeus_kodhandelse_registrera('{}'::jsonb);
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '361 drift: ägaren fick anropa registreringen'; end if;
  execute 'reset role';

  -- En annan inloggad ser ingenting.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"selftest@example.invalid"}', true);
  execute 'set local role authenticated';
  select count(*) into n from zeus_kodhandelser;
  if n <> 0 then raise exception '361 drift: en annan inloggad såg % rader', n; end if;
  select count(*) into n from zeus_kodhandelse_dygn;
  if n <> 0 then raise exception '361 drift: en annan inloggad såg % dygn', n; end if;
  execute 'reset role';

  -- anon får inte läsa.
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role anon';
  nekad := false;
  begin
    perform 1 from zeus_kodhandelse_dygn limit 1;
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '361 drift: anon läste dygnet'; end if;
  execute 'reset role';
  raise notice '361 drift: klart';
end $$;
rollback;
