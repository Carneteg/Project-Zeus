-- Syntetisk portfölj. Projekt, uppdrag, utfall och inställningar ska återställas.
begin;
do $test$
declare
  ledig int := public.board_slot_cap() - (select count(*) from public.board_projects where status = 'aktiv');
  cap int := public.board_slot_cap();
  forut jsonb;
  efterat jsonb;
  godkanda int;
  totalt int;
  fel text;
  nekad boolean := false;
begin
  if ledig < 1 then
    raise exception '220: testdatabasen behöver en ledig projektplats';
  end if;
  insert into public.board_projects (name, thesis, status)
  select 'Kapacitetsprov 220 ' || i, 'Testdata', 'aktiv'
    from generate_series(1, ledig - 1) i;

  select jsonb_agg(to_jsonb(p) order by p.id) into forut from public.board_projects p;
  select count(*) filter (where ok), count(*), string_agg(detalj, '; ') filter (where not ok)
    into godkanda, totalt, fel from public.zeus_selftest_aterstallning();
  if (godkanda, totalt) is distinct from (4, 4) then
    raise exception '220: återställning med en ledig plats gav % av %: %', godkanda, totalt, fel;
  end if;
  select jsonb_agg(to_jsonb(p) order by p.id) into efterat from public.board_projects p;
  if forut is distinct from efterat then
    raise exception '220: återställningsprovet lämnade projektdata efter sig';
  end if;

  insert into public.board_projects (name, thesis, status)
  values ('Kapacitetsprov 220 sista platsen', 'Testdata', 'aktiv');
  select jsonb_agg(to_jsonb(p) order by p.id) into forut from public.board_projects p;
  select count(*) filter (where ok), count(*), string_agg(detalj, '; ') filter (where not ok)
    into godkanda, totalt, fel from public.zeus_selftest_leveranssteg();
  if (godkanda, totalt) is distinct from (8, 8) then
    raise exception '220: leveranssteg med fullt platstak gav % av %: %', godkanda, totalt, fel;
  end if;
  select jsonb_agg(to_jsonb(p) order by p.id) into efterat from public.board_projects p;
  if forut is distinct from efterat or public.board_slot_cap() is distinct from cap then
    raise exception '220: leveransstegsprovet ändrade portföljen eller taket';
  end if;

  begin
    insert into public.board_projects (name, thesis, status)
    values ('Kapacitetsprov 220 över tak', 'Testdata', 'aktiv');
  exception when raise_exception then
    if sqlerrm not like 'Platstaket är nått:%' then raise; end if;
    nekad := true;
  end;
  if not nekad then
    raise exception '220: platstaket tillät ett ytterligare aktivt projekt';
  end if;
end $test$;
rollback;
