-- 183: Beslutskön (Tobias 2026-10-30: "här vill jag kunna ta beslut i zeus").
--
-- Claude och agenterna lägger en fråga till ägaren i zeus_agarbeslut i stället för att bara
-- skriva den i chatten eller länka till GitHub. Kommandobryggan visar frågan med vad ett ja och
-- ett nej leder till, och Tobias svarar Ja eller Nej med en valfri kommentar. Svaret verkställs
-- av den som äger åtgärden: merge av en PR görs av workflowet zeus-agarbeslut (efter grön CI),
-- övrigt av Claude. Den som verkställer skriver tillbaka resultatet på frågan.
--
--   zeus_agarbeslut                 frågorna; bara ägaren läser, ingen skriver direkt
--   zeus_agarbeslut_skapa(...)      bara exekveraren/SQL (Claude, agenter)
--   zeus_agarbeslut_svara(...)      bara ägaren, bara en väntande fråga, en gång
--   zeus_agarbeslut_verkstall(...)  bara exekveraren/SQL, bara efter ett ja
--   zeus_selftest_agarbeslut()      prov, allt rullas tillbaka

create table zeus_agarbeslut (
  id uuid primary key default gen_random_uuid(),
  typ text not null check (typ in ('merge_pr', 'drift_migration', 'ovrigt')),
  rubrik text not null check (length(rubrik) between 3 and 200),
  forklaring text not null check (length(forklaring) between 10 and 4000),
  vid_ja text not null check (length(vid_ja) between 3 and 1000),
  vid_nej text not null check (length(vid_nej) between 3 and 1000),
  kostnad_sek numeric check (kostnad_sek is null or kostnad_sek >= 0),
  pr_nummer int check (pr_nummer is null or pr_nummer > 0),
  migration text check (migration is null or migration ~ '^[0-9]{3}$'),
  lank text check (lank is null or lank ~ '^https://github\.com/Carneteg/Project-Zeus/'),
  fragat_av text not null default 'claude' check (fragat_av ~ '^[a-z_-]{2,40}$'),
  status text not null default 'vantar'
    check (status in ('vantar', 'ja', 'nej', 'verkstalld', 'misslyckad', 'inaktuell')),
  kommentar text check (kommentar is null or length(kommentar) <= 1000),
  resultat text check (resultat is null or length(resultat) <= 2000),
  skapad_at timestamptz not null default now(),
  besvarad_at timestamptz,
  verkstalld_at timestamptz,
  check (typ <> 'merge_pr' or pr_nummer is not null),
  check (typ <> 'drift_migration' or migration is not null)
);

-- Samma PR eller migration kan bara ha en öppen fråga åt gången.
create unique index if not exists zeus_agarbeslut_en_oppen_pr
  on zeus_agarbeslut (pr_nummer) where status in ('vantar', 'ja') and pr_nummer is not null;
create unique index if not exists zeus_agarbeslut_en_oppen_migration
  on zeus_agarbeslut (migration) where status in ('vantar', 'ja') and migration is not null;

alter table zeus_agarbeslut enable row level security;
drop policy if exists zeus_agarbeslut_agaren_laser on zeus_agarbeslut;
create policy zeus_agarbeslut_agaren_laser on zeus_agarbeslut for select to authenticated
  using (public.is_admin());
revoke all on zeus_agarbeslut from anon, authenticated;
grant select on zeus_agarbeslut to authenticated;

create or replace function zeus_agarbeslut_skapa(
  p_typ text, p_rubrik text, p_forklaring text, p_vid_ja text, p_vid_nej text,
  p_pr_nummer int default null, p_migration text default null, p_kostnad_sek numeric default null,
  p_fragat_av text default 'claude'
)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Claude eller en agent ställer en fråga till ägaren';
  end if;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, pr_nummer, migration,
                               kostnad_sek, fragat_av, lank)
  values (p_typ, btrim(p_rubrik), btrim(p_forklaring), btrim(p_vid_ja), btrim(p_vid_nej),
          p_pr_nummer, p_migration, p_kostnad_sek, coalesce(p_fragat_av, 'claude'),
          case when p_pr_nummer is not null
               then 'https://github.com/Carneteg/Project-Zeus/pull/' || p_pr_nummer end)
  returning id into v_id;
  return v_id;
exception when unique_violation then
  raise exception 'zeus_spärr: det finns redan en öppen fråga om samma PR eller migration';
end $$;

-- Ett ja på en merge startar workflowet zeus-agarbeslut direkt, med samma Vault-token och pg_net som
-- molnstarten (172). Utan token eller pg_net händer inget här; workflowets schema tar frågan senare.
create or replace function zeus_agarbeslut_dispatch()
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_token text;
begin
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    return false;
  end if;
  if to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null then
    return false;
  end if;
  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'zeus_github_dispatch' limit 1;
  if v_token is null or length(v_token) < 20 then
    return false;
  end if;
  execute 'select net.http_post(url := $1, body := $2, params := $3, headers := $4, timeout_milliseconds := 10000)'
    using 'https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/zeus-agarbeslut.yml/dispatches',
          jsonb_build_object('ref', 'main'),
          '{}'::jsonb,
          jsonb_build_object('Authorization', 'Bearer ' || v_token,
                             'Accept', 'application/vnd.github+json',
                             'X-GitHub-Api-Version', '2022-11-28',
                             'User-Agent', 'zeus-agarbeslut-183',
                             'Content-Type', 'application/json');
  return true;
exception when others then
  return false;
end $$;

revoke all on function zeus_agarbeslut_dispatch() from public, anon, authenticated, service_role;

create or replace function zeus_agarbeslut_svara(p_id uuid, p_svar text, p_kommentar text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  b zeus_agarbeslut;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren svarar på en fråga';
  end if;
  if p_svar not in ('ja', 'nej') then
    raise exception 'zeus_spärr: svaret är ja eller nej';
  end if;
  if p_kommentar is not null and length(p_kommentar) > 1000 then
    raise exception 'zeus_spärr: kommentaren får vara högst 1 000 tecken';
  end if;
  select * into b from zeus_agarbeslut where id = p_id for update;
  if not found then
    raise exception 'zeus_spärr: frågan finns inte';
  end if;
  if b.status <> 'vantar' then
    raise exception 'zeus_spärr: frågan är redan besvarad (%)', b.status;
  end if;
  update zeus_agarbeslut
     set status = p_svar, kommentar = nullif(btrim(coalesce(p_kommentar, '')), ''), besvarad_at = now()
   where id = p_id;
  return jsonb_build_object('id', p_id, 'status', p_svar,
                            'startad', p_svar = 'ja' and b.typ = 'merge_pr' and zeus_agarbeslut_dispatch());
end $$;

create or replace function zeus_agarbeslut_verkstall(p_id uuid, p_status text, p_resultat text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  b zeus_agarbeslut;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara den som verkställer skriver resultatet';
  end if;
  if p_status not in ('verkstalld', 'misslyckad', 'inaktuell') then
    raise exception 'zeus_spärr: resultatet är verkstalld, misslyckad eller inaktuell';
  end if;
  if length(btrim(coalesce(p_resultat, ''))) not between 3 and 2000 then
    raise exception 'zeus_spärr: skriv vad som hände (3–2 000 tecken)';
  end if;
  select * into b from zeus_agarbeslut where id = p_id for update;
  if not found then
    raise exception 'zeus_spärr: frågan finns inte';
  end if;
  -- Bara ett ja verkställs. En väntande fråga kan bli inaktuell (PR:en mergades eller stängdes ändå).
  if not (b.status = 'ja' or (b.status = 'vantar' and p_status = 'inaktuell')) then
    raise exception 'zeus_spärr: bara ett ja verkställs (status %)', b.status;
  end if;
  update zeus_agarbeslut
     set status = p_status, resultat = btrim(p_resultat), verkstalld_at = now()
   where id = p_id;
  return jsonb_build_object('id', p_id, 'status', p_status);
end $$;

revoke all on function zeus_agarbeslut_skapa(text, text, text, text, text, int, text, numeric, text) from public, anon, authenticated;
grant execute on function zeus_agarbeslut_skapa(text, text, text, text, text, int, text, numeric, text) to service_role;
revoke all on function zeus_agarbeslut_svara(uuid, text, text) from public, anon;
grant execute on function zeus_agarbeslut_svara(uuid, text, text) to authenticated;
revoke all on function zeus_agarbeslut_verkstall(uuid, text, text) from public, anon, authenticated;
grant execute on function zeus_agarbeslut_verkstall(uuid, text, text) to service_role;

-- Kör: select * from zeus_selftest_agarbeslut();  Allt rullas tillbaka.
create or replace function zeus_selftest_agarbeslut()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  b uuid;
  b2 uuid;
begin
  -- Inget riktigt anrop till GitHub från ett prov (samma brytare som 172).
  perform set_config('zeus.moln_dispatch_av', '1', true);
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_agarbeslut_skapa('merge_pr', 'Prov', 'Ägaren ska inte kunna ställa frågor.', 'merge', 'inget', 999999);
      msg := 'ägaren kunde ställa en fråga';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    if msg is null then
      b := zeus_agarbeslut_skapa('merge_pr', 'Merga provet', 'Självtest: en PR som ska mergas efter grön CI.',
                                 'PR:en mergas när CI är grön.', 'PR:en lämnas öppen.', 999999);
      if (select lank from zeus_agarbeslut where id = b) <> 'https://github.com/Carneteg/Project-Zeus/pull/999999' then
        msg := 'länken byggdes fel';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_agarbeslut_skapa('merge_pr', 'Samma PR igen', 'Självtest: en andra öppen fråga om samma PR.',
                                      'merge', 'inget', 999999);
        msg := 'två öppna frågor om samma PR godtogs';
      exception when others then
        if sqlerrm not like '%redan en öppen fråga%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_agarbeslut_verkstall(b, 'verkstalld', 'Mergad utan ja.');
        msg := 'en fråga utan ja verkställdes';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_agarbeslut_svara(b, 'ja', null);
        msg := 'agenten kunde svara åt ägaren';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', other_claims, true);
      begin
        perform zeus_agarbeslut_svara(b, 'ja', null);
        msg := 'någon annan kunde svara';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'ja', '  Kör  ');
      if (select status || '|' || kommentar from zeus_agarbeslut where id = b) <> 'ja|Kör' then
        msg := 'svaret sparades fel';
      end if;
      begin
        perform zeus_agarbeslut_svara(b, 'nej', null);
        msg := 'frågan kunde besvaras två gånger';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_agarbeslut_verkstall(b, 'verkstalld', 'Mergad som 0000000 efter grön CI.');
      if (select status from zeus_agarbeslut where id = b) <> 'verkstalld'
         or (select verkstalld_at from zeus_agarbeslut where id = b) is null then
        msg := 'verkställandet sparades fel';
      end if;
      -- Efter verkställandet får samma PR en ny fråga.
      b2 := zeus_agarbeslut_skapa('merge_pr', 'Ny fråga', 'Självtest: en ny fråga om samma PR efter verkställandet.',
                                  'merge', 'inget', 999999);
      perform zeus_agarbeslut_verkstall(b2, 'inaktuell', 'PR:en stängdes på GitHub.');
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Claude frågar, bara ägaren svarar en gång, bara ett ja verkställs, en öppen fråga per PR';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('drift_migration', 'Kör provet i drift', 'Självtest: en migration som väntar på ägaren.',
                               'Migrationen körs i drift.', 'Migrationen väntar.', null, '999');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'nej', null);
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_agarbeslut_verkstall(b, 'verkstalld', 'Kördes trots nej.');
      msg := 'ett nej verkställdes';
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett nej verkställs aldrig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: webbläsaren läser och svarar, men skapar, ändrar och verkställer inte';
  ok := has_table_privilege('authenticated', 'zeus_agarbeslut', 'select')
    and not has_table_privilege('authenticated', 'zeus_agarbeslut', 'insert')
    and not has_table_privilege('authenticated', 'zeus_agarbeslut', 'update')
    and not has_table_privilege('anon', 'zeus_agarbeslut', 'select')
    and has_function_privilege('authenticated', 'zeus_agarbeslut_svara(uuid,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_agarbeslut_skapa(text,text,text,text,text,int,text,numeric,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_agarbeslut_verkstall(uuid,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_agarbeslut_svara(uuid,text,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_agarbeslut() from public, anon, authenticated;
grant execute on function zeus_selftest_agarbeslut() to service_role;
