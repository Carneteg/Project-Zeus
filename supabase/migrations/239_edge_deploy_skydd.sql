-- 239: skyddet av ägarens svar och deployernas kvitton för zeus-edge-deploy.yml (#557, granskningens NACK på
-- c634e5e). C-listan (AUTONOMI.md): ändrar zeus_agarbeslut_svara och spärrarna runt ägarens svar. Installeras
-- bara med Tobias vid skärmen. zeus-edge-deploy.yml gör ingenting förrän 239 är i drift.
--
-- 1. zeus_agarbeslut får två kolumner:
--    besvarad_via  'svara' när ägaren svarade ja eller nej med zeus_agarbeslut_svara, annars null;
--    bindning      'edge-deploy:<funktion>@<commit>' för en fråga om en deploy, unik.
--    zeus_agarbeslut_svara (ägaren, is_admin) sätter flaggan zeus.agarbeslut_svar i sin egen kropp, före sin
--    uppdatering, och nollställer den direkt efter. Bara då, och bara när is_admin() gäller, skriver triggern
--    besvarad_via = 'svara'.
-- 2. Triggern zeus_agarbeslut_svarsgrind (BEFORE INSERT, UPDATE och DELETE):
--    - INSERT: besvarad_via är alltid null. En rad från edge-deploy (fragat_av 'edge-deploy' eller en bindning)
--      har status 'vantar', inget svar och skapas med direkt SQL (Management API, roll ''), aldrig av
--      service_role eller webbläsaren. En rad med bindning har exakt rubriken 'BK-B: deploy av <f> väntar på
--      ditt ja' eller 'BK-C: deploy av <f> kräver en människa', där <f> är funktionen i bindningen.
--    - UPDATE: besvarad_via ändras bara av svaret ovan; ett annat statusbyte nollställer det. bindning och
--      fragat_av ändras aldrig. En rad från edge-deploy får ja eller nej bara via svaret, går aldrig tillbaka till
--      'vantar' och får aldrig ett nytt besvarad_at.
--    - DELETE: en rad från edge-deploy tas aldrig bort.
--    Andra frågor påverkas bara av att besvarad_via är null utan ägarens svar: självtester som lägger in ett ja
--    (222, 230) och Zeus egna BK-A-beslut (236) fungerar som förut, men räknas aldrig som ägarens svar.
-- 3. zeus_edge_kvitto: kvittona för deployerna. Bara zeus_edge_kvittera skriver, med direkt SQL (roll ''); aldrig
--    service_role eller webbläsaren. Rader ändras eller tas aldrig bort. 'driftsatt' kräver gröna tester.
--    Så kan en falsk rad varken peka ut ett återställningsmål eller blockera en deploy.
-- 4. zeus_edge_fraga_skapa: lägger BK-B- eller BK-C-frågan med bindning och rubrik (direkt SQL, roll '').
-- 5. zeus_selftest_edge_skydd_239(): 6 prov. Mutationsprov: tests/db/edge_skydd_mutation_239.sql.

alter table zeus_agarbeslut add column if not exists besvarad_via text
  check (besvarad_via is null or besvarad_via = 'svara');
alter table zeus_agarbeslut add column if not exists bindning text
  check (bindning is null or bindning ~ '^edge-deploy:[a-z0-9][a-z0-9-]{0,62}@[0-9a-f]{40}$');
create unique index if not exists zeus_agarbeslut_en_bindning on zeus_agarbeslut (bindning) where bindning is not null;

create or replace function zeus_edge_rubrik(p_bindning text)
returns text[] language sql immutable set search_path = public as $$
  select array['BK-B: deploy av ' || f || ' väntar på ditt ja', 'BK-C: deploy av ' || f || ' kräver en människa']
    from (select substring(p_bindning from '^edge-deploy:([a-z0-9][a-z0-9-]{0,62})@') as f) x
$$;
revoke all on function zeus_edge_rubrik(text) from public, anon, authenticated, service_role;

create or replace function zeus_agarbeslut_svarsgrind()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_svar boolean := coalesce(current_setting('zeus.agarbeslut_svar', true), '') = '1' and public.is_admin();
  v_edge_ny boolean;
  v_edge boolean;
begin
  if tg_op = 'INSERT' then
    if new.besvarad_via is not null then
      raise exception 'zeus_spärr: besvarad_via sätts bara av ägarens svar (239)';
    end if;
    v_edge_ny := new.fragat_av = 'edge-deploy' or new.bindning is not null;
    if v_edge_ny then
      if zeus_request_role() <> '' then
        raise exception 'zeus_spärr: frågor från edge-deploy skapas bara av workflowet (239)';
      end if;
      if new.status <> 'vantar' or new.besvarad_at is not null or new.kommentar is not null
         or new.verkstalld_at is not null or new.resultat is not null then
        raise exception 'zeus_spärr: en fråga från edge-deploy börjar alltid som vantar utan svar (239)';
      end if;
      if new.bindning is not null and (new.fragat_av <> 'edge-deploy'
                                       or not (btrim(new.rubrik) = any (zeus_edge_rubrik(new.bindning)))) then
        raise exception 'zeus_spärr: bindningen kräver fragat_av edge-deploy och rubriken för funktionen (239)';
      end if;
    end if;
    return new;
  end if;
  v_edge := old.fragat_av = 'edge-deploy' or old.bindning is not null;
  if tg_op = 'DELETE' then
    if v_edge then
      raise exception 'zeus_spärr: en fråga från edge-deploy tas aldrig bort (239)';
    end if;
    return old;
  end if;
  if new.bindning is distinct from old.bindning or new.fragat_av is distinct from old.fragat_av then
    if v_edge or new.fragat_av = 'edge-deploy' or new.bindning is not null then
      raise exception 'zeus_spärr: bindning och fragat_av för edge-deploy ändras aldrig (239)';
    end if;
  end if;
  if v_svar and new.status in ('ja', 'nej') and old.status = 'vantar' then
    new.besvarad_via := 'svara';
  elsif new.status is distinct from old.status and new.status in ('ja', 'nej', 'vantar') then
    new.besvarad_via := null;
  elsif new.status is distinct from old.status then
    new.besvarad_via := old.besvarad_via;  -- verkställd, misslyckad eller inaktuell behåller hur den besvarades
  elsif new.besvarad_via is distinct from old.besvarad_via then
    raise exception 'zeus_spärr: besvarad_via sätts bara av ägarens svar (239)';
  end if;
  if v_edge then
    if new.status is distinct from old.status and new.status in ('ja', 'nej') and not v_svar then
      raise exception 'zeus_spärr: ja och nej för edge-deploy ges bara av ägaren med zeus_agarbeslut_svara (239)';
    end if;
    if new.status = 'vantar' and old.status <> 'vantar' then
      raise exception 'zeus_spärr: en besvarad fråga från edge-deploy går aldrig tillbaka till vantar (239)';
    end if;
    if new.besvarad_at is distinct from old.besvarad_at and not (v_svar and old.besvarad_at is null) then
      raise exception 'zeus_spärr: besvarad_at för edge-deploy sätts bara av ägarens svar (239)';
    end if;
  end if;
  return new;
end $$;
revoke all on function zeus_agarbeslut_svarsgrind() from public, anon, authenticated, service_role;

drop trigger if exists zeus_agarbeslut_svarsgrind on zeus_agarbeslut;
create trigger zeus_agarbeslut_svarsgrind before insert or update or delete on zeus_agarbeslut
  for each row execute function zeus_agarbeslut_svarsgrind();

-- 183:s zeus_agarbeslut_svara, oförändrad utom flaggan runt uppdateringen (märkt 239).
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
  perform set_config('zeus.agarbeslut_svar', '1', true);  -- 239
  update zeus_agarbeslut
     set status = p_svar, kommentar = nullif(btrim(coalesce(p_kommentar, '')), ''), besvarad_at = now()
   where id = p_id;
  perform set_config('zeus.agarbeslut_svar', '', true);  -- 239
  return jsonb_build_object('id', p_id, 'status', p_svar,
                            'startad', p_svar = 'ja' and b.typ = 'merge_pr' and zeus_agarbeslut_dispatch());
end $$;
revoke all on function zeus_agarbeslut_svara(uuid, text, text) from public, anon;
grant execute on function zeus_agarbeslut_svara(uuid, text, text) to authenticated;

-- BK-B- eller BK-C-frågan för en deploy. Rubriken byggs här, så den kan inte skilja från bindningen.
create or replace function zeus_edge_fraga_skapa(p_funktion text, p_commit text, p_klass text, p_forklaring text,
                                                 p_vid_ja text, p_vid_nej text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_bindning text := 'edge-deploy:' || coalesce(p_funktion, '') || '@' || coalesce(p_commit, '');
  v_id uuid;
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: bara workflowet frågar om en deploy (239)';
  end if;
  if p_klass not in ('B', 'C') or v_bindning !~ '^edge-deploy:[a-z0-9][a-z0-9-]{0,62}@[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: ogiltig funktion, commit eller klass (239)';
  end if;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bindning)
  values ('ovrigt', (zeus_edge_rubrik(v_bindning))[case p_klass when 'B' then 1 else 2 end], btrim(p_forklaring),
          btrim(p_vid_ja), btrim(p_vid_nej), 'edge-deploy', v_bindning)
  returning id into v_id;
  return v_id;
exception when unique_violation then
  raise exception 'zeus_spärr: det finns redan en fråga för %', v_bindning;
end $$;
revoke all on function zeus_edge_fraga_skapa(text, text, text, text, text, text) from public, anon, authenticated, service_role;

create table if not exists zeus_edge_kvitto (
  id bigint generated always as identity primary key,
  funktion text not null check (funktion ~ '^[a-z0-9][a-z0-9-]{0,62}$'),
  commit_sha text not null check (commit_sha ~ '^[0-9a-f]{40}$'),
  status text not null check (status in ('driftsatt', 'misslyckad', 'test_rod', 'aterstalld',
                                         'aterstallning_misslyckad', 'larm')),
  test text check (test is null or test in ('gron', 'rod')),
  ezbr_sha256 text check (ezbr_sha256 is null or ezbr_sha256 ~ '^[0-9a-f]{64}$'),
  data jsonb not null default '{}'::jsonb,
  skapad_at timestamptz not null default now(),
  check (status <> 'driftsatt' or test is not distinct from 'gron')
);
create index if not exists zeus_edge_kvitto_funktion on zeus_edge_kvitto (funktion, id desc);
alter table zeus_edge_kvitto enable row level security;
drop policy if exists zeus_edge_kvitto_agaren_laser on zeus_edge_kvitto;
create policy zeus_edge_kvitto_agaren_laser on zeus_edge_kvitto for select to authenticated using (public.is_admin());
revoke all on zeus_edge_kvitto from public, anon, authenticated, service_role;
grant select on zeus_edge_kvitto to authenticated;

create or replace function zeus_edge_kvitto_skydd()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' and coalesce(current_setting('zeus.edge_kvitto', true), '') = '1' then
    return new;
  end if;
  raise exception 'zeus_spärr: kvittona för edge-deploy skrivs bara av zeus_edge_kvittera och ändras aldrig (239)';
end $$;
revoke all on function zeus_edge_kvitto_skydd() from public, anon, authenticated, service_role;
drop trigger if exists zeus_edge_kvitto_skydd on zeus_edge_kvitto;
create trigger zeus_edge_kvitto_skydd before insert or update or delete on zeus_edge_kvitto
  for each row execute function zeus_edge_kvitto_skydd();
drop trigger if exists zeus_edge_kvitto_skydd_trunkera on zeus_edge_kvitto;
create trigger zeus_edge_kvitto_skydd_trunkera before truncate on zeus_edge_kvitto
  for each statement execute function zeus_edge_kvitto_skydd();

create or replace function zeus_edge_kvittera(p jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: bara workflowet skriver ett kvitto (239)';
  end if;
  if p ->> 'status' = 'driftsatt' and (p ->> 'test') is distinct from 'gron' then
    raise exception 'zeus_spärr: driftsatt kräver gröna tester (239)';
  end if;
  perform set_config('zeus.edge_kvitto', '1', true);
  insert into zeus_edge_kvitto (funktion, commit_sha, status, test, ezbr_sha256, data)
  values (p ->> 'funktion', p ->> 'commit', p ->> 'status', p ->> 'test', p ->> 'ezbr_sha256', coalesce(p, '{}'::jsonb))
  returning id into v_id;
  perform set_config('zeus.edge_kvitto', '', true);
  return v_id;
end $$;
revoke all on function zeus_edge_kvittera(jsonb) from public, anon, authenticated, service_role;

create or replace function zeus_selftest_edge_skydd_239()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  c text := repeat('a', 40);
  c2 text := repeat('b', 40);
  msg text;
  b uuid;
  b2 uuid;
  k bigint;
begin
  -- 1. Ett ja som inte kommer från ägarens svar godtas aldrig.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at)
      values ('ovrigt', 'Prov 239', 'Självtest: falskt ja från edge-deploy.', 'Gör.', 'Vänta.', 'edge-deploy', 'ja', now());
      msg := 'service_role lade in ett ja från edge-deploy';
    exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      begin
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at)
        values ('ovrigt', 'Prov 239', 'Självtest: falskt ja med direkt SQL.', 'Gör.', 'Vänta.', 'edge-deploy', 'ja', now());
        msg := 'direkt SQL lade in ett ja från edge-deploy';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_via)
        values ('ovrigt', 'Prov 239', 'Självtest: besvarad_via vid insert.', 'Gör.', 'Vänta.', 'zeus', 'ja', 'svara');
        msg := 'en ny rad fick besvarad_via';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      b := zeus_edge_fraga_skapa('vaxel', c, 'B', 'Självtest: en fråga om en deploy.', 'Deploya.', 'Vänta.');
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        update zeus_agarbeslut set status = 'ja' where id = b;
        msg := 'service_role svarade ja på en fråga från edge-deploy';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        update zeus_agarbeslut set besvarad_at = now() where id = b;
        msg := 'besvarad_at sattes utan ägarens svar';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      begin
        perform set_config('zeus.agarbeslut_svar', '1', true);
        update zeus_agarbeslut set status = 'ja' where id = b;
        msg := 'flaggan utan ägaren gav ett ja';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
      perform set_config('zeus.agarbeslut_svar', '', true);
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'falskt ja: insert, service_role och flaggan utan ägaren nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Ägarens svar ger besvarad_via, och svaret är slutgiltigt.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    b := zeus_edge_fraga_skapa('vaxel', c, 'B', 'Självtest: en fråga om en deploy.', 'Deploya.', 'Vänta.');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'nej', null);
    if (select besvarad_via || '|' || status from zeus_agarbeslut where id = b) is distinct from 'svara|nej'
       or (select besvarad_at from zeus_agarbeslut where id = b) is null then
      msg := 'svaret gav inte besvarad_via svara';
    elsif coalesce(current_setting('zeus.agarbeslut_svar', true), '') <> '' then
      msg := 'flaggan nollställdes inte efter svaret';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      begin
        update zeus_agarbeslut set status = 'vantar' where id = b;
        msg := 'ett nej gick tillbaka till vantar';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        update zeus_agarbeslut set status = 'ja' where id = b;
        msg := 'ett nej blev ja utan ägaren';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        delete from zeus_agarbeslut where id = b;
        msg := 'ett nej från edge-deploy togs bort';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        update zeus_agarbeslut set bindning = 'edge-deploy:vaxel@' || c2 where id = b;
        msg := 'bindningen ändrades';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is null then
    begin
      perform set_config('request.jwt.claims', '', true);
      b := zeus_edge_fraga_skapa('vaxel', c, 'B', 'Självtest: ja och verkställ.', 'Deploya.', 'Vänta.');
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'ja', null);
      perform set_config('request.jwt.claims', '', true);
      perform zeus_agarbeslut_verkstall(b, 'verkstalld', 'Självtest: deployad.');
      if (select besvarad_via || '|' || status from zeus_agarbeslut where id = b) is distinct from 'svara|verkstalld' then
        msg := 'verkställandet tappade besvarad_via';
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
    end;
  end if;
  test := 'ägarens svar ger besvarad_via svara; ett nej ändras, återställs eller tas aldrig bort';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Andra frågor fungerar som förut, men ett ja utan ägaren räknas aldrig som ägarens svar.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 239 annan', 'Självtest: en annan fråga.', 'Gör.', 'Gör inte.');
    update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = b;
    if (select besvarad_via from zeus_agarbeslut where id = b) is not null then
      msg := 'ett ja utan ägaren fick besvarad_via';
    end if;
    if msg is null then
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at)
      values ('ovrigt', 'Prov 239 självtest', 'Självtest: ett ja i en fixtur.', 'Gör.', 'Vänta.', 'zeus', 'ja', now())
      returning id into b2;
      begin
        update zeus_agarbeslut set besvarad_via = 'svara' where id = b2;
        msg := 'besvarad_via kunde sättas i efterhand';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'andra frågor: ett ja utan ägaren godtas men får aldrig besvarad_via';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Bindning och rubrik hör ihop, och en bindning har bara en fråga.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    b := zeus_edge_fraga_skapa('utskick', c, 'B', 'Självtest: BK-B.', 'Deploya.', 'Vänta.');
    if (select rubrik from zeus_agarbeslut where id = b) <> 'BK-B: deploy av utskick väntar på ditt ja' then
      msg := 'rubriken för BK-B är fel';
    end if;
    b2 := zeus_edge_fraga_skapa('nyckelkontroll', c, 'C', 'Självtest: BK-C.', 'En människa.', 'Vänta.');
    if msg is null and (select rubrik from zeus_agarbeslut where id = b2) <> 'BK-C: deploy av nyckelkontroll kräver en människa' then
      msg := 'rubriken för BK-C är fel';
    end if;
    if msg is null then
      begin
        perform zeus_edge_fraga_skapa('utskick', c, 'B', 'Självtest: samma bindning.', 'Deploya.', 'Vänta.');
        msg := 'två frågor för samma bindning';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bindning)
        values ('ovrigt', 'BK-B: deploy av vaxel väntar på ditt ja', 'Självtest: fel funktion i rubriken.', 'Gör.', 'Vänta.',
                'edge-deploy', 'edge-deploy:utskick@' || c2);
        msg := 'en rubrik för en annan funktion godtogs';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_edge_fraga_skapa('utskick', 'xyz', 'B', 'Självtest: fel commit.', 'Deploya.', 'Vänta.');
        msg := 'en ogiltig commit godtogs';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_edge_fraga_skapa('utskick', c2, 'B', 'Självtest: service_role.', 'Deploya.', 'Vänta.');
        msg := 'service_role lade en fråga om en deploy';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bindning)
        values ('ovrigt', 'BK-B: deploy av utskick väntar på ditt ja', 'Självtest: service_role direkt.', 'Gör.', 'Vänta.',
                'edge-deploy', 'edge-deploy:utskick@' || c2);
        msg := 'service_role lade in en väntande fråga från edge-deploy direkt';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bindning och rubrik: exakt rubrik, en fråga per bindning, bara workflowet';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Kvittona skrivs bara av zeus_edge_kvittera och ändras aldrig.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    k := zeus_edge_kvittera(jsonb_build_object('funktion', 'vaxel', 'commit', c, 'status', 'driftsatt', 'test', 'gron'));
    begin
      insert into zeus_edge_kvitto (funktion, commit_sha, status, test) values ('vaxel', c2, 'driftsatt', 'gron');
      msg := 'ett kvitto skrevs utan zeus_edge_kvittera';
    exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    if msg is null then
      begin
        update zeus_edge_kvitto set status = 'larm' where id = k;
        msg := 'ett kvitto ändrades';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        delete from zeus_edge_kvitto where id = k;
        msg := 'ett kvitto togs bort';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_edge_kvittera(jsonb_build_object('funktion', 'vaxel', 'commit', c2, 'status', 'driftsatt'));
        msg := 'driftsatt utan gröna tester godtogs';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_edge_kvittera(jsonb_build_object('funktion', 'vaxel', 'commit', c2, 'status', 'larm'));
        msg := 'service_role skrev ett kvitto';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'kvitton: bara zeus_edge_kvittera med direkt SQL, append-only, driftsatt kräver gröna tester';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: ägaren svarar, ingen API-roll skriver kvitton eller frågor om en deploy';
  ok := has_function_privilege('authenticated', 'zeus_agarbeslut_svara(uuid,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_agarbeslut_svara(uuid,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_edge_kvittera(jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_edge_kvittera(jsonb)', 'execute')
    and not has_function_privilege('service_role', 'zeus_edge_fraga_skapa(text,text,text,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_edge_fraga_skapa(text,text,text,text,text,text)', 'execute')
    and not has_table_privilege('service_role', 'zeus_edge_kvitto', 'insert')
    and not has_table_privilege('authenticated', 'zeus_edge_kvitto', 'insert')
    and not has_table_privilege('anon', 'zeus_edge_kvitto', 'select')
    and has_table_privilege('authenticated', 'zeus_edge_kvitto', 'select')
    and not has_function_privilege('service_role', 'zeus_selftest_edge_skydd_239()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_edge_skydd_239()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
revoke all on function zeus_selftest_edge_skydd_239() from public, anon, authenticated, service_role;
