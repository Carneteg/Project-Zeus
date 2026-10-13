-- 063: Leveransrapport i stället för veckomemot (B5, ZEUS-UPPDRAG).
--
-- Det gamla veckomemot (söndag 19:00, portfölj- och styrelsefokus) är
-- avstängt sedan 2026-10-12 och förblir det. I dess ställe skriver
-- databasen själv en veckorapport ur leveranssystemet (B8):
-- beställningar, leveranser, blockerare, budgetutfall och drift.
--
-- Inga modellanrop och inga uppdrag: rapporten kostar 0 kr och skapar
-- inga initiativ. Bara metadata; inga mål, resultat eller projektinnehåll
-- (beställningarnas titlar är ägarens egna).
--
--   zeus_leveransrapport(fran, till)        rapporten som jsonb
--   zeus_leveransrapport_skriv(fran, till)  rapporten som Markdown i
--                                           agent_reports, sökväg
--                                           docs/rapporter/leverans-ÅÅÅÅ-Vvv.md;
--                                           samma vecka skrivs bara om
--   zeus_leveransrapport_nu()               ägarens knapp: innevarande vecka
--   pg_cron zeus-leveransrapport            söndag 17:00 UTC
--
-- docs/rapporter/ finns inte i workerns REPORT_DIRS, så workern skriver
-- aldrig över rapporten. Bara nya funktioner och ett schemajobb; inga data
-- tas bort eller skrivs över. Självtestet ligger i 064.

create or replace function zeus_leveransrapport(p_fran date, p_till date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t_fran timestamptz := p_fran::timestamp at time zone 'Europe/Stockholm';
  t_till timestamptz := (p_till + 1)::timestamp at time zone 'Europe/Stockholm';
  tak numeric := zeus_boardos_tal('boardos.manadstak_sek');
begin
  if p_fran is null or p_till is null or p_till < p_fran or p_till - p_fran > 92 then
    raise exception 'zeus_spärr: perioden ska vara 1–93 dagar';
  end if;
  return jsonb_build_object(
    'period', jsonb_build_object('fran', p_fran, 'till', p_till),
    'bestallningar', jsonb_build_object(
      'per_status', coalesce((select jsonb_object_agg(status, n) from
                     (select status, count(*) as n from zeus_bestallning_status group by status) x), '{}'::jsonb),
      'nya', (select count(*) from zeus_bestallningar where created_at >= t_fran and created_at < t_till),
      'levererade', coalesce((select jsonb_agg(jsonb_build_object(
                       'titel', b.titel, 'branch', k.branch, 'commit', left(k.commit_sha, 12),
                       'tester', k.tester -> 'antal', 'misslyckade', k.tester -> 'misslyckade',
                       'kvitto_at', k.created_at) order by k.created_at)
                     from zeus_leveranskvitton k join zeus_bestallningar b on b.id = k.bestallning_id
                     where (k.tester ->> 'ok')::boolean and k.created_at >= t_fran and k.created_at < t_till), '[]'::jsonb),
      'stoppade', (select count(distinct l.bestallning_id) from zeus_bestallning_logg l
                   where l.till = 'stoppad' and l.created_at >= t_fran and l.created_at < t_till)),
    'blockerare', jsonb_build_object(
      'eskaleringar', coalesce((select jsonb_agg(jsonb_build_object(
                         'titel', titel, 'kod', kod, 'fraga', fraga, 'sedan', created_at) order by created_at)
                       from zeus_eskaleringar_oppna), '[]'::jsonb),
      'vantar_godkannande', coalesce((select jsonb_agg(jsonb_build_object(
                               'titel', titel, 'utlatande', utlatande_kod, 'sedan', updated_at) order by updated_at)
                             from zeus_bestallning_status where status = 'vantar_godkannande'), '[]'::jsonb),
      'felko', (select count(*) from zeus_felko),
      'felko_nya', (select count(*) from zeus_felko where felko_at >= t_fran and felko_at < t_till)),
    'budget', jsonb_build_object(
      'period_sek', round(coalesce((select sum(kostnad_sek) from zeus_vaxel_log
                                    where created_at >= t_fran and created_at < t_till), 0), 2),
      'manad_sek', round(zeus_manad_kostnad(null), 2),
      'tak_sek', tak,
      'uppdrag_utan_budget_kvar', (select count(*) from zeus_uppdrag_budget
                                   where kvar_sek <= 0 and created_at >= t_fran and created_at < t_till)),
    'drift', jsonb_build_object(
      'dygn', (select count(*) from zeus_drift_dygn where dag between p_fran and p_till),
      'stabila_dygn', (select count(*) from zeus_drift_dygn where dag between p_fran and p_till and stabil),
      'roda_sjalvtester', (select count(*) from zeus_drift_dygn
                           where dag between p_fran and p_till and sjalvtester_ok is false)));
end $$;

create or replace function zeus_leveransrapport_skriv(p_fran date, p_till date)
returns text language plpgsql security definer set search_path = public as $$
declare
  r jsonb := zeus_leveransrapport(p_fran, p_till);
  vecka text := to_char(p_till, 'IYYY') || '-V' || to_char(p_till, 'IW');
  v_path text := 'docs/rapporter/leverans-' || vecka || '.md';
  md text;
  x jsonb;
  status_rad text;
begin
  select coalesce(string_agg(key || ' ' || value, ', ' order by key), 'inga')
  into status_rad from jsonb_each_text(r #> '{bestallningar,per_status}');

  md := '# Leveransrapport ' || vecka || E'\n\n'
     || 'Period ' || p_fran || ' – ' || p_till || E'. Skriven av databasen; inga modellanrop.\n\n'
     || E'## Beställningar\n'
     || '- Läge nu: ' || status_rad || E'\n'
     || '- Nya under veckan: ' || (r #>> '{bestallningar,nya}') || E'\n'
     || '- Stoppade under veckan: ' || (r #>> '{bestallningar,stoppade}') || E'\n\n'
     || E'## Leveranser\n';
  if jsonb_array_length(r #> '{bestallningar,levererade}') = 0 then
    md := md || E'- Inga leveranser under veckan.\n';
  end if;
  for x in select * from jsonb_array_elements(r #> '{bestallningar,levererade}') loop
    md := md || '- ' || (x ->> 'titel') || ': `' || (x ->> 'branch') || '` (' || (x ->> 'commit') || '), '
       || coalesce(x ->> 'tester', '?') || E' tester gröna. Sammanslagning till main är ägarens klick.\n';
  end loop;

  md := md || E'\n## Blockerare\n';
  if jsonb_array_length(r #> '{blockerare,eskaleringar}') = 0 then
    md := md || E'- Inga öppna eskaleringar.\n';
  end if;
  for x in select * from jsonb_array_elements(r #> '{blockerare,eskaleringar}') loop
    md := md || '- Eskalering (' || (x ->> 'kod') || '), ' || (x ->> 'titel') || ': ' || (x ->> 'fraga') || E'\n';
  end loop;
  for x in select * from jsonb_array_elements(r #> '{blockerare,vantar_godkannande}') loop
    md := md || '- Väntar på ditt godkännande: ' || (x ->> 'titel') || ' (rådet: ' || coalesce(x ->> 'utlatande', '?') || E')\n';
  end loop;
  md := md || '- Felkön: ' || (r #>> '{blockerare,felko}') || ' uppdrag, varav ' || (r #>> '{blockerare,felko_nya}') || E' nya.\n\n'
     || E'## Budget\n'
     || '- Växeln under veckan: ' || (r #>> '{budget,period_sek}') || E' kr\n'
     || '- Hittills i månaden: ' || (r #>> '{budget,manad_sek}') || ' av ' || (r #>> '{budget,tak_sek}') || E' kr\n'
     || '- Uppdrag som nådde sin budget: ' || (r #>> '{budget,uppdrag_utan_budget_kvar}') || E'\n\n'
     || E'## Drift\n'
     || '- Stabila dygn: ' || (r #>> '{drift,stabila_dygn}') || ' av ' || (r #>> '{drift,dygn}') || E'\n'
     || '- Dygn med röda självtester: ' || (r #>> '{drift,roda_sjalvtester}') || E'\n';

  insert into agent_reports (path, title, content)
  values (v_path, 'Leveransrapport ' || vecka, md)
  on conflict (path) do update set title = excluded.title, content = excluded.content, updated_at = now();
  return v_path;
end $$;

-- Ägarens knapp: rapporten för veckan hittills (måndag till i dag).
create or replace function zeus_leveransrapport_nu()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  idag date := (now() at time zone 'Europe/Stockholm')::date;
  mandag date := idag - (extract(isodow from idag)::int - 1);
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren skriver leveransrapporten';
  end if;
  return jsonb_build_object('path', zeus_leveransrapport_skriv(mandag, idag), 'fran', mandag, 'till', idag);
end $$;

-- Schemat: söndag kväll, veckan måndag–söndag.
create or replace function zeus_leveransrapport_veckan()
returns text language sql security definer set search_path = public as $$
  select zeus_leveransrapport_skriv(
    (now() at time zone 'Europe/Stockholm')::date - (extract(isodow from (now() at time zone 'Europe/Stockholm')::date)::int - 1),
    (now() at time zone 'Europe/Stockholm')::date)
$$;

do $cron$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-leveransrapport', '0 17 * * 0', 'select zeus_leveransrapport_veckan()');
  end if;
end $cron$;

revoke execute on function zeus_leveransrapport(date, date) from public, anon, authenticated;
revoke execute on function zeus_leveransrapport_skriv(date, date) from public, anon, authenticated;
revoke execute on function zeus_leveransrapport_veckan() from public, anon, authenticated;
revoke execute on function zeus_leveransrapport_nu() from public, anon;
grant execute on function zeus_leveransrapport_nu() to authenticated;
