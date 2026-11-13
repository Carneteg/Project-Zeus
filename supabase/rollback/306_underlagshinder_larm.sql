-- Återställning 306: de två tilläggen tas bort ur den installerade zeus_nasta_plan_hinder och zeus_stoppvakt. Resten
-- av funktionerna, deras ägare och rättigheter lämnas som de är. Cron-jobbet zeus-underlag-larm avregistreras, och
-- larmfunktionen, självtestet och inställningen underlag.larm_forsok tas bort.
-- Driftordning: kräver 306. Varje tillägg måste finnas exakt en gång, annars ändras ingenting.
-- Ärenden som larmet har öppnat (källa underlag_vakt) ligger kvar som historik. Inga andra data raderas.
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $aterstall306$
declare
  v_hinder text := pg_get_functiondef('zeus_nasta_plan_hinder(uuid)'::regprocedure);
  v_vakt text := pg_get_functiondef('zeus_stoppvakt()'::regprocedure);
  t_hinder text := $tillagg$    -- 306 (Tobias 2026-11-13): har underlaget aldrig kunnat läsas är det orsaken, inte ett Proceed som inget
    -- finns att svara på. Hindret är köns fasta text (provisioneringens orsak).
    if exists (select 1 from zeus_projekt_underlag_ko q where q.project_id = p_projekt and q.omgang < 1 and q.code is not null)
       and not exists (select 1 from zeus_projektanalys x where x.project_id = p_projekt and x.status = 'vantar_svar') then
      return (select 'vantar: projektets underlag kunde inte läsas (' || q.code || '): ' || coalesce(q.hinder, 'okänt hinder')
                from zeus_projekt_underlag_ko q where q.project_id = p_projekt);
    end if;
$tillagg$;
  t_vakt text := $tillagg$    -- 306 (Tobias 2026-11-13): utan godkänd plan frågas inte "inget nästa steg" när spärren svarar att projektets
    -- baslinje väntar (läsningen eller Proceed): ägarens ja skulle bara stoppas av samma spärr (237). Budgetfallet
    -- och övriga hinder (till exempel bygge.planera_auto av) frågas som förut.
    continue when v_delar = 0
                  and (coalesce(zeus_nasta_plan_hinder(p.id), '') like 'vantar: projektets underlag kunde inte läsas%'
                       or zeus_nasta_plan_hinder(p.id) = 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)');
$tillagg$;
  n1 int;
  n2 int;
begin
  n1 := (length(v_hinder) - length(replace(v_hinder, t_hinder, ''))) / length(t_hinder);
  n2 := (length(v_vakt) - length(replace(v_vakt, t_vakt, ''))) / length(t_vakt);
  if n1 <> 1 or n2 <> 1 then
    raise exception 'återställning 306: tilläggen finns % och % gånger (zeus_nasta_plan_hinder, zeus_stoppvakt), inte exakt en gång var. Ingenting ändrat.', n1, n2;
  end if;
  execute replace(v_hinder, t_hinder, '');
  execute replace(v_vakt, t_vakt, '');
end $aterstall306$;

do $cron306$
declare v_finns boolean;
begin
  -- cron.job finns inte överallt (CI:s stubbar); tabellen läses därför dynamiskt.
  if to_regprocedure('cron.unschedule(text)') is not null and to_regclass('cron.job') is not null then
    execute 'select exists (select 1 from cron.job where jobname = $1)' into v_finns using 'zeus-underlag-larm';
    if v_finns then
      perform cron.unschedule('zeus-underlag-larm');
    end if;
  end if;
end $cron306$;

-- Öppna larm stängs innan funktionen som stänger dem tas bort (Codex på #791): annars står de kvar under
-- "Behöver min åtgärd nu" utan att något kan stänga dem. Stängda larm står kvar som historik.
do $stang306$
declare r record;
begin
  for r in select a.id from zeus_arende a where a.kalla = 'underlag_vakt' and a.status in ('oppen', 'pagar') order by a.skapad_at, a.id loop
    perform zeus_arende_uppdatera(r.id, 'lost', 'Återställning av 306: larmet stängs eftersom vakten tas bort.');
  end loop;
end $stang306$;

drop function if exists zeus_selftest_underlagshinder_306();
drop function if exists zeus_underlag_larm_306();
delete from zeus_installningar where nyckel = 'underlag.larm_forsok';

do $efter306$
begin
  if position('306 (Tobias 2026-11-13)' in pg_get_functiondef('zeus_nasta_plan_hinder(uuid)'::regprocedure)) > 0
     or position('306 (Tobias 2026-11-13)' in pg_get_functiondef('zeus_stoppvakt()'::regprocedure)) > 0 then
    raise exception 'återställning 306: ett tillägg står kvar';
  end if;
  if has_function_privilege('anon', 'zeus_nasta_plan_hinder(uuid)', 'execute')
     or has_function_privilege('authenticated', 'zeus_nasta_plan_hinder(uuid)', 'execute')
     or has_function_privilege('anon', 'zeus_stoppvakt()', 'execute')
     or has_function_privilege('authenticated', 'zeus_stoppvakt()', 'execute') then
    raise exception 'återställning 306: rättigheterna på de återställda funktionerna är fel';
  end if;
end $efter306$;
