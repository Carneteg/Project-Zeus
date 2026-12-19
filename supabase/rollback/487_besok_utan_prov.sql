-- Återställ endast 487:s funktionskropp; bevara ägare och ACL; återställ sökvägen från 145. Kör i en transaktion.
do $andring487$
declare ursprung text; kalla text;
begin
  select pg_get_functiondef(oid), prosrc into strict ursprung, kalla
    from pg_proc where oid = 'public.zeus_projektrapport_skriv(date)'::regprocedure;
  if md5(kalla) is distinct from 'a433bb68518d6e67a07a95288ed90c5b' then
    raise exception '487: oväntad version av veckorapporten';
  end if;
  if cardinality(string_to_array(ursprung, kalla)) <> 2 then
    raise exception '487: källbytet träffar inte exakt en gång';
  end if;
  if cardinality(string_to_array(ursprung, $fore487$SET search_path TO 'public', 'pg_temp'
$fore487$)) <> 2 then
    raise exception '487: oväntad låst sökväg';
  end if;
  ursprung := replace(ursprung, $fore487$SET search_path TO 'public', 'pg_temp'
$fore487$, $efter487$SET search_path TO 'public'
$efter487$);
  execute replace(ursprung, kalla, $kalla487$
declare
  vecka text := to_char(p_till, 'IYYY-"V"IW');
  v_path text := 'docs/rapporter/projekt-' || to_char(p_till, 'IYYY-"V"IW') || '.md';
  md text := '# Projektrapport ' || to_char(p_till, 'IYYY-"V"IW') || E'\n\nSkriven av databasen. Inga modellanrop, 0 kr.\n';
  r record;
  s zeus_projekt_besok_7d;
  n int := 0;
begin
  for r in select * from zeus_projekt_drift order by godkand_at loop
    n := n + 1;
    select * into s from zeus_projekt_besok_7d where project_id = r.project_id;
    md := md || E'\n## ' || r.projekt || ' (' || coalesce(r.slug, '–') || E')\n'
       || '- Läge: projektet ' || r.projekt_status || ', bygget ' || coalesce(r.bygg_status, 'ej startat')
       || coalesce(', ' || r.url, '') || E'\n'
       || '- Bygge: ' || public.zeus_projekt_forbrukat(r.project_id) || ' av ' || r.budget_bygge_sek || E' kr\n'
       || '- Utskick: ' || r.forbrukat_utskick_sek || ' av ' || r.budget_utskick_sek || E' kr\n'
       || '- Verifierade intäkter: ' || r.intakt_verifierad_sek || E' kr\n'
       || '- Senaste 7 dagarna: ' || coalesce(s.unika_besokare, 0) || ' besökare, ' || coalesce(s.sidvisningar, 0)
       || ' sidvisningar, ' || coalesce(s.kopklick, 0) || ' köpklick, ' || coalesce(s.kop, 0) || ' köp ('
       || coalesce(s.kop_fran_klick, 0) || ' från ett klick på sajten)'
       || case when coalesce(s.kallor, '{}') <> '{}' then '. Källor: ' || (select string_agg(key || ' ' || value, ', ')
                                                                          from jsonb_each_text(s.kallor)) else '' end || E'\n'
       || '- Stoppvillkor: ' || coalesce(r.stoppvillkor, '–') || E'\n';
    if r.projekt_status = 'aktiv' and r.budget_bygge_sek > 0 and public.zeus_projekt_forbrukat(r.project_id) >= 0.9 * r.budget_bygge_sek
       and r.intakt_verifierad_sek = 0 then
      md := md || E'- **Förslag: stoppa.** Byggbudgeten är nästan slut och inga intäkter är verifierade. Pausa i Kommandobryggan, eller godkänn mer budget med en ny idérond.\n';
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
