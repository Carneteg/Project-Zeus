-- Återställning av 344: zeus_fraga_giltighet.funktion och .efter blir regprocedure igen, och kontrolltriggerns funktion
-- och zeus_fraga_stada får 341:s text tillbaka (ordagrant ur supabase/migrations/341_halsa_utan_modell.sql).
-- Självtestet och upplösningen tas bort. Registrets rader står kvar (texten läses tillbaka som regprocedure; en rad vars
-- funktion inte längre finns stoppar återställningen, och ingenting ändras). En andra körning ändrar ingenting.

drop function if exists zeus_selftest_giltighet_text_344();

-- 341: kontrolltriggerns funktion.
-- Funktionen ska ta exakt en uuid och returnera text.
create or replace function zeus_fraga_giltighet_kontroll_341()
returns trigger language plpgsql set search_path = public as $$
begin
  if not exists (select 1 from pg_proc p where p.oid = new.funktion::oid
                  and p.prorettype = 'text'::regtype and p.pronargs = 1 and p.proargtypes[0] = 'uuid'::regtype
                  and p.prokind = 'f' and not p.proretset) then
    raise exception 'zeus_spärr: giltighetsfunktionen % ska ta en uuid och returnera text (341)', new.funktion;
  end if;
  if new.efter is not null and not exists (select 1 from pg_proc p where p.oid = new.efter::oid
                  and p.prorettype = 'text'::regtype and p.pronargs = 1 and p.proargtypes[0] = 'uuid'::regtype
                  and p.prokind = 'f' and not p.proretset) then
    raise exception 'zeus_spärr: efterfunktionen % ska ta en uuid och returnera text (341)', new.efter;
  end if;
  return new;
end $$;
revoke all on function zeus_fraga_giltighet_kontroll_341() from public, anon, authenticated, service_role;

-- Texten står i formen för search_path = public; ::regprocedure ska tolka den så, oberoende av sessionen. search_path
-- sätts lokalt för transaktionen (set local), i ett do-block så att det gäller också när filen körs utan begin.
do $typ344$
begin
  perform set_config('search_path', 'public', true);
  alter table zeus_fraga_giltighet
    alter column funktion type regprocedure using funktion::regprocedure,
    alter column efter type regprocedure using efter::regprocedure;
end $typ344$;

-- 341: städningen.
-- Prövar varje väntande fråga utan svar mot registret, äldst först. En producent som felar loggas (halsa_fel) och
-- räknas som "gäller"; de andra prövas ändå.
create or replace function zeus_fraga_stada(p_max int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_max int := least(greatest(coalesce(p_max, zeus_beteende_tal('halsa.max_stadade_per_svep', 50)), 0), 500);
  q record;
  g record;
  v text;
  e text;
  n int := 0;
  ut jsonb := '[]'::jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus städar beslutskön';
  end if;
  -- En fråga som en annan transaktion har låst hoppas över och prövas vid nästa svep, så att svepet aldrig väntar på
  -- ett ägarsvar. no key update krockar inte med främmande nycklar som pekar på frågan.
  for q in select b.id from zeus_agarbeslut b where b.status = 'vantar' and b.svar is null
            order by b.skapad_at, b.id for no key update of b skip locked loop
    exit when n >= v_max;
    v := null;
    for g in select x.producent, x.funktion, x.efter from zeus_fraga_giltighet x where x.aktiv order by x.ordning, x.producent loop
      begin
        execute 'select ' || g.funktion::regproc::text || '($1)' into v using q.id;
      exception when others then
        v := null;
        insert into agent_events (event_type, data)
        values ('halsa_fel', jsonb_build_object('del', 'stadning', 'producent', g.producent, 'fraga', q.id,
                                                'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
      end;
      if v is not null then
        update zeus_agarbeslut
           set status = 'inaktuell', verkstalld_at = now(),
               resultat = left('Inaktuell (341, ' || g.producent || '): ' || v, 2000)
         where id = q.id and status = 'vantar' and svar is null;
        if found then
          n := n + 1;
          e := null;
          if g.efter is not null then
            begin
              execute 'select ' || g.efter::regproc::text || '($1)' into e using q.id;
            exception when others then
              insert into agent_events (event_type, data)
              values ('halsa_fel', jsonb_build_object('del', 'efter', 'producent', g.producent, 'fraga', q.id,
                                                      'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
            end;
          end if;
          ut := ut || jsonb_build_object('fraga', q.id, 'producent', g.producent, 'orsak', left(v, 300), 'efter', e);
        end if;
        exit;
      end if;
    end loop;
  end loop;
  return jsonb_build_object('stadade', n, 'fragor', ut);
end $$;
revoke all on function zeus_fraga_stada(int) from public, anon, authenticated;
grant execute on function zeus_fraga_stada(int) to service_role;

drop function if exists zeus_fraga_giltighet_upplos_344(text);
