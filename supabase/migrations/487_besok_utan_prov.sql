-- 487. Byt endast rapportens funktionskropp; bevara ägare och ACL; sökvägen härdas med explicit pg_temp sist.
-- Vyn, rådata och 376:s kvitton är oförändrade. Kör i en transaktion.
do $andring487$
declare ursprung text; kalla text;
begin
  select pg_get_functiondef(oid), prosrc into strict ursprung, kalla
    from pg_proc where oid = 'public.zeus_projektrapport_skriv(date)'::regprocedure;
  if md5(kalla) is distinct from '82b80fe282cc21d8da293a311560c3a6' then
    raise exception '487: oväntad version av veckorapporten';
  end if;
  if cardinality(string_to_array(ursprung, kalla)) <> 2 then
    raise exception '487: källbytet träffar inte exakt en gång';
  end if;
  if cardinality(string_to_array(ursprung, $fore487$SET search_path TO 'public'
$fore487$)) <> 2 then
    raise exception '487: oväntad låst sökväg';
  end if;
  ursprung := replace(ursprung, $fore487$SET search_path TO 'public'
$fore487$, $efter487$SET search_path TO 'public', 'pg_temp'
$efter487$);
  execute replace(ursprung, kalla, $kalla487$
declare
  vecka text := to_char(p_till, 'IYYY-"V"IW');
  v_path text := 'docs/rapporter/projekt-' || to_char(p_till, 'IYYY-"V"IW') || '.md';
  md text := '# Projektrapport ' || to_char(p_till, 'IYYY-"V"IW') || E'\n\nSkriven av databasen. Inga modellanrop, 0 kr.\n';
  r record;
  s zeus_projekt_besok_7d;
  n int := 0;
  tekniska bigint;
  markta bigint;
  okanda bigint;
  skickade bigint;
  skarpa numeric;
  testkop bigint;
  krav_avstamning bigint;
begin
  md := md || '- Hela portföljen, avslutade utskickskontroller senaste 7 dagarna: '
     || (select count(*) from public.agent_tasks t join public.agent_schedules a on a.id = t.schedule_id
          where a.name = 'Utskick (daglig)' and t.status = 'completed'
            and t.completed_at > now() - interval '7 days')
     || E'. Kontroller visar varken leverans eller efterfrågan.\n';
  for r in select * from zeus_projekt_drift order by godkand_at loop
    n := n + 1;
    select * into s from zeus_projekt_besok_7d where project_id = r.project_id;
    -- Samma urvalstid som 091. EXISTS förhindrar dubbelräkning. En kopierad markör är inget kvitto.
    select count(*) filter (where kvitto),
           count(*) filter (where not kvitto and markor),
           count(*) filter (where not kvitto and not markor)
      into tekniska, markta, okanda
      from (
        select exists (select 1 from public.zeus_projekt_leveranskvitton k
                        where k.project_id = x.project_id and k.besok_id = x.id) as kvitto,
               lower(btrim(coalesce(x.utm ->> 'source',''))) in
                 ('zeus-leveranskvitto','claude-prov','zeus-helhetsprov','zeus-helhetsprov-v1') as markor
          from public.zeus_projekt_besok x
         where x.project_id = r.project_id and x.typ = 'sidvisning'
           and x.created_at > now() - interval '7 days'
      ) traf;
    -- Bara en skarp checkout har entydigt läge i käll-id. Förnyelser, tvister,
    -- återbetalningar och andra källor kräver avstämning före ekonomisk bedömning.
    select coalesce(sum(amount_sek) filter (where source ~ '^stripe:cs_live_[A-Za-z0-9]+$' and amount_sek > 0),0),
           count(*) filter (where source ~ '^stripe:cs_test_'),
           count(*) filter (where not coalesce(source ~ '^stripe:cs_test_' or
              (source ~ '^stripe:cs_live_[A-Za-z0-9]+$' and amount_sek > 0),false))
      into skarpa, testkop, krav_avstamning
      from public.board_revenue where project_id = r.project_id and kind = 'verifierad';
    -- Räkna globala schemakontroller separat från projektets leveranser.
    select count(*) into skickade from public.zeus_utskick_mejl e
      join public.zeus_utskick_mottagare x on x.id = e.mottagare_id
      join public.zeus_utskick_kampanjer k on k.id = x.kampanj_id
     where k.project_id = r.project_id and e.skickad_at > now() - interval '7 days'
       and e.status = 'skickad' and e.provider_id is not null;
    md := md || E'\n## ' || r.projekt || ' (' || coalesce(r.slug, '–') || E')\n'
       || '- Läge: projektet ' || r.projekt_status || ', bygget ' || coalesce(r.bygg_status, 'ej startat')
       || coalesce(', ' || r.url, '') || E'\n'
       || '- Bygge: ' || public.zeus_projekt_forbrukat(r.project_id) || ' av ' || r.budget_bygge_sek || E' kr\n'
       || '- Utskick: ' || r.forbrukat_utskick_sek || ' av ' || r.budget_utskick_sek || E' kr\n'
       || '- Skarpa första köp före avstämning, hela perioden ' || skarpa || ' kr. Testköp exkluderade '
       || testkop || '. Övriga rader att stämma av ' || krav_avstamning || E'.\n'
       || '- Råvärden inklusive prov, senaste 7 dagarna: ' || coalesce(s.unika_besokare, 0) || ' besökare, ' || coalesce(s.sidvisningar, 0)
       || ' sidvisningar, ' || coalesce(s.kopklick, 0) || ' köpklick, ' || coalesce(s.kop, 0) || ' köp ('
       || coalesce(s.kop_fran_klick, 0) || ' från ett klick på sajten)'
       || case when coalesce(s.kallor, '{}') <> '{}' then '. Källor: ' || (select string_agg(key || ' ' || value, ', ' order by value::int desc, key asc)
                                                                          from jsonb_each_text(s.kallor)) else '' end || E'\n'
       || case when s.sidvisningar is distinct from tekniska + markta + okanda
               then E'- Trafikfördelning okänd.\n'
               else '- Sidvisningar med leveranskvitto ' || tekniska || ', provmärkta utan kvitto ' || markta
                 || ', övriga oklassificerade ' || okanda || E'.\n' end
       || '- Skickade mejl med leverantörs-id senaste 7 dagarna ' || skickade || E'. Leverans och kundsvar bedöms separat.\n'
       || E'- Kundantal och betalningsvilja kräver egna belägg. Testköp räknas aldrig som kundbevis.\n'
       || E'- Utan verifierad extern exponering, fungerande mätning, full period och tillräckligt urval är efterfrågan okänd. Projekt-vd utreder utebliven aktivering.\n'
       || '- Stoppvillkor: ' || coalesce(r.stoppvillkor, '–') || E'\n';
    if r.projekt_status = 'aktiv' and r.budget_bygge_sek > 0 and public.zeus_projekt_forbrukat(r.project_id) >= 0.9 * r.budget_bygge_sek
       and skarpa = 0 and krav_avstamning = 0 then
      md := md || E'- **Förslag: stoppa.** Pröva fortsatt förbrukning av byggbudgeten separat. Minst 90 procent är förbrukat. Detta säger inget om kundernas efterfrågan. Behåll beslutade gränser och utred aktivering innan marknaden bedöms.\n';
    end if;
  end loop;
  if n = 0 then
    md := md || E'\nInga godkända projekt än.\n';
  end if;
  insert into agent_reports (path, title, content)
  values (v_path, 'Projektrapport ' || vecka, md)
  on conflict (path) do update set title = excluded.title, content = excluded.content, updated_at = now();
  return v_path;
end $kalla487$);
end $andring487$;
