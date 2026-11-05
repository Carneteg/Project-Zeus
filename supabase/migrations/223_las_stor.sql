-- 223: klassen las-stor. Ett läsuppdrag med stor kontext går bara till Gemini via Vertex AI i EU
-- (docs/specs/UPPDRAGSGRAF.md avsnitt 4, lucka 3).
--
-- Tobias beslut 2026-11-05: tröskeln är 100 000 tokens, och las-stor har ingen reserv. Källkoden får aldrig
-- lämna EU. Är Vertex EU nere väntar uppdraget (hårt stopp) och felet loggas. Ett bygguppdrag byter aldrig
-- klass på grund av storlek.
--
-- 1. Kontrollerna av klass i zeus_klasser, zeus_routing, zeus_model_locks och zeus_vaxel_log får las-stor.
--    Alla befintliga värden finns kvar (zeus_routing har också topp). Utan raden i zeus_vaxel_log kan växeln
--    inte reservera ett anrop i klassen.
-- 2. zeus_klasser: las-stor med tak 8 000 tokens utdata.
-- 3. zeus_routing: en enda rad, gemini_vertex_eu / gemini-3.8-flash. Ingen reserv.
-- 4. Spärren zeus_las_stor_guard på zeus_routing, zeus_model_locks och zeus_vaxel_log: en rad i klassen las-stor med en annan
--    leverantör än gemini_vertex_eu nekas, även för ägaren. Ett lås utan klass (alla klasser) nekas inte här;
--    växeln följer aldrig ett sådant lås ut ur EU för las-stor, utan stoppar med las_stor_eu_nere.
-- 5. Inställningen vaxel.stor_kontext_tokens (100 000). Växeln flyttar ett sammanfatta-anrop vars uppskattade
--    inmatning är minst tröskeln till las-stor.
-- 6. zeus_selftest_las_stor_223(): körs av postgres, rullas tillbaka.
--
-- Växeln måste driftsättas om för att regeln ska gälla i anropen. Inga befintliga routningsrader ändras.

-- ================================================================ 1. kontrollerna av klass

alter table zeus_klasser drop constraint if exists zeus_klasser_klass_check;
alter table zeus_klasser add constraint zeus_klasser_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'las-stor'));

alter table zeus_routing drop constraint if exists zeus_routing_klass_check;
alter table zeus_routing add constraint zeus_routing_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'topp', 'las-stor'));

alter table zeus_model_locks drop constraint if exists zeus_model_locks_klass_check;
alter table zeus_model_locks add constraint zeus_model_locks_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'las-stor'));

alter table zeus_vaxel_log drop constraint if exists zeus_vaxel_log_klass_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'las-stor'));

-- ================================================================ 2. klassen

insert into zeus_klasser (klass, beskrivning, max_tokens_tak) values
  ('las-stor', 'Läsa stor kontext (helt repo eller minst vaxel.stor_kontext_tokens). Bara Vertex AI i EU, ingen reserv', 8000)
on conflict (klass) do nothing;

-- ================================================================ 3. spärren

create or replace function zeus_las_stor_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.klass = 'las-stor' and new.provider is distinct from 'gemini_vertex_eu' then
    raise exception 'zeus_spärr: las-stor går bara till gemini_vertex_eu (223)';
  end if;
  return new;
end $$;
revoke all on function zeus_las_stor_guard() from public, anon, authenticated, service_role;

drop trigger if exists zeus_routing_las_stor on zeus_routing;
create trigger zeus_routing_las_stor before insert or update on zeus_routing
  for each row execute function zeus_las_stor_guard();
drop trigger if exists zeus_model_locks_las_stor on zeus_model_locks;
create trigger zeus_model_locks_las_stor before insert or update on zeus_model_locks
  for each row execute function zeus_las_stor_guard();
-- Även växelns logg (reservationen före varje anrop): ett fel i växelns kod kan aldrig reservera och anropa
-- en annan leverantör i klassen las-stor utan att databasen nekar (granskningen av #529).
drop trigger if exists zeus_vaxel_log_las_stor on zeus_vaxel_log;
-- En hoppad rad (status hoppad, kostnad 0) är bara loggen över att växeln vägrade en väg, till exempel ett lås utan
-- klass som pekar ut ur EU; den ska skrivas så att det hårda stoppet las_stor_eu_nere blir kvar och syns.
create trigger zeus_vaxel_log_las_stor before insert or update on zeus_vaxel_log
  for each row when (new.status is distinct from 'hoppad') execute function zeus_las_stor_guard();

-- ================================================================ 4. routningen

-- En enda rad och ingen reserv. Läggs bara till om klassen saknar rader.
insert into zeus_routing (klass, ordning, provider, model, verktyg)
select 'las-stor', 1, 'gemini_vertex_eu', 'gemini-3.8-flash', '{}'::text[]
where not exists (select 1 from zeus_routing where klass = 'las-stor');

-- ================================================================ 5. inställningen

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('vaxel.stor_kontext_tokens', '100000', '100000', 'heltal', 1000, 2000000, null, 'tokens',
   'Ett läsuppdrag med minst så många uppskattade tokens inmatning (fyra tecken per token) går till klassen las-stor: bara Vertex AI i EU, ingen reserv. Bygguppdrag byter aldrig klass.')
on conflict (nyckel) do nothing;

-- ================================================================ 6. självtestet

-- Kör: select * from zeus_selftest_las_stor_223();  Allt rullas tillbaka.
create or replace function zeus_selftest_las_stor_223()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  k record;
  n int;
  ws uuid;
  annan record;
  def text;
  v text;
  gamla text[] := array['klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska', 'research', 'bild/media'];
begin
  begin
    -- 1. Klassen finns, är aktiv och har taket 8 000.
    select * into k from zeus_klasser where klass = 'las-stor';
    test := 'klassen las-stor finns, är aktiv och har tak 8000';
    ok := k.klass is not null and k.aktiv and k.max_tokens_tak = 8000;
    detalj := case when ok then 'ok' else coalesce(row_to_json(k)::text, 'klassen saknas') end; return next;

    -- 2. Exakt en routningsrad, och den är Vertex EU.
    select count(*) into n from zeus_routing where klass = 'las-stor';
    select * into k from zeus_routing where klass = 'las-stor' order by ordning limit 1;
    test := 'routningen för las-stor har exakt en rad: gemini_vertex_eu / gemini-3.8-flash';
    ok := n = 1 and k.provider = 'gemini_vertex_eu' and k.model = 'gemini-3.8-flash' and k.ordning = 1;
    detalj := case when ok then 'ok' else n || ' rader, första ' || coalesce(k.provider || '/' || k.model, 'ingen') end; return next;

    -- En annan leverantör med ett pris (främmande nyckeln kräver det).
    select provider, model into annan from zeus_model_prices
     where provider <> 'gemini_vertex_eu' order by (provider = 'gemini_aistudio') desc, provider, model limit 1;

    -- 3. Spärren i zeus_routing: ny rad och ändrad rad med en annan leverantör nekas.
    msg := null;
    if annan.provider is null then msg := 'ingen annan leverantör att pröva med'; end if;
    begin
      insert into zeus_routing (klass, ordning, provider, model) values ('las-stor', 2, annan.provider, annan.model);
      msg := coalesce(msg, 'en rad med ' || annan.provider || ' godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      update zeus_routing set provider = annan.provider, model = annan.model where klass = 'las-stor';
      if found then msg := coalesce(msg, 'routningsraden kunde ändras till ' || annan.provider); end if;
    exception when others then
      if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      update zeus_routing set klass = 'las-stor', ordning = 99
       where id = (select id from zeus_routing where provider <> 'gemini_vertex_eu' and klass <> 'las-stor' order by klass, ordning limit 1);
      if found then msg := coalesce(msg, 'en rad i en annan klass kunde flyttas till las-stor'); end if;
    exception when others then
      if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    -- Motprov: Vertex EU godtas, så att spärren inte nekar allt.
    begin
      insert into zeus_routing (klass, ordning, provider, model) values ('las-stor', 3, 'gemini_vertex_eu', 'gemini-3.5-flash-lite');
    exception when others then msg := coalesce(msg, 'Vertex EU nekades i routningen: ' || sqlerrm);
    end;
    test := 'zeus_routing: las-stor nekar varje annan leverantör och godtar gemini_vertex_eu';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Spärren i zeus_model_locks.
    msg := null;
    select id into ws from zeus_workspaces order by created_at limit 1;
    if ws is null then msg := 'ingen arbetsyta att pröva med'; end if;
    delete from zeus_model_locks where workspace_id = ws and klass = 'las-stor';
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak)
      values (ws, 'las-stor', annan.provider, annan.model, 'självtest 223');
      msg := coalesce(msg, 'ett lås till ' || annan.provider || ' godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak)
      values (ws, 'las-stor', 'gemini_vertex_eu', 'gemini-3.8-flash', 'självtest 223');
    exception when others then msg := coalesce(msg, 'ett lås till Vertex EU nekades: ' || sqlerrm);
    end;
    begin
      update zeus_model_locks set provider = annan.provider, model = annan.model
       where workspace_id = ws and klass = 'las-stor';
      if found then msg := coalesce(msg, 'låset kunde ändras till ' || annan.provider); end if;
    exception when others then
      if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    -- Växelns logg: en reservation i las-stor hos en annan leverantör nekas.
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
      values (ws, 'las-stor', annan.provider, annan.model, 0);
      msg := coalesce(msg, 'en reservation i las-stor hos ' || annan.provider || ' godtogs i zeus_vaxel_log');
    exception when others then
      if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg, 'zeus_vaxel_log: ' || sqlerrm); end if;
    end;
    -- ... men en hoppad rad (växeln loggar att den vägrade vägen) skrivs, annars blir det hårda stoppet ett internt fel.
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status, fel)
      values (ws, 'las-stor', annan.provider, annan.model, 0, 'hoppad', 'självtest 223: ett lås utanför EU följs inte');
    exception when others then msg := coalesce(msg, 'en hoppad rad i las-stor nekades: ' || sqlerrm);
    end;
    test := 'zeus_model_locks och zeus_vaxel_log: las-stor nekar varje annan leverantör, låset godtar gemini_vertex_eu';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Inställningen.
    select * into k from zeus_installningar where nyckel = 'vaxel.stor_kontext_tokens';
    test := 'vaxel.stor_kontext_tokens är 100000 (heltal, tokens)';
    ok := k.nyckel is not null and k.varde = '100000'::jsonb and k.standard = '100000'::jsonb
          and k.typ = 'heltal' and k.enhet = 'tokens';
    detalj := case when ok then 'ok' else coalesce(row_to_json(k)::text, 'inställningen saknas') end; return next;

    -- 6. De befintliga klasserna finns kvar, och alla fyra kontrollerna tar både dem och las-stor.
    msg := null;
    select count(*) into n from zeus_klasser where klass = any (gamla);
    if n <> 8 then msg := n || ' av 8 befintliga klasser i zeus_klasser'; end if;
    for k in select c.conname, pg_get_constraintdef(c.oid) d from pg_constraint c
              where c.conname in ('zeus_klasser_klass_check', 'zeus_routing_klass_check',
                                  'zeus_model_locks_klass_check', 'zeus_vaxel_log_klass_check') loop
      foreach v in array gamla || array['las-stor'] loop
        if position('''' || v || '''' in k.d) = 0 then msg := coalesce(msg || '; ', '') || k.conname || ' saknar ' || v; end if;
      end loop;
      if k.conname = 'zeus_routing_klass_check' and position('''topp''' in k.d) = 0 then
        msg := coalesce(msg || '; ', '') || 'zeus_routing_klass_check saknar topp';
      end if;
    end loop;
    select count(*) into n from pg_constraint
     where conname in ('zeus_klasser_klass_check', 'zeus_routing_klass_check', 'zeus_model_locks_klass_check', 'zeus_vaxel_log_klass_check');
    if n <> 4 then msg := coalesce(msg || '; ', '') || n || ' av 4 kontroller av klass'; end if;
    select count(distinct klass) into n from zeus_routing where klass = any (gamla) or klass = 'topp';
    if n < 9 then msg := coalesce(msg || '; ', '') || 'bara ' || n || ' av 9 befintliga klasser har routning'; end if;
    test := 'befintliga klasser oförändrade; kontrollerna tar dem och las-stor';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_las_stor_223() from public, anon, authenticated, service_role;
