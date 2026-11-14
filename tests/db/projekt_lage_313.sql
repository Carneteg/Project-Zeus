-- 313: mutationsprov för kantfallen i zeus_projektens_lage (Qodo på #797). Självtestet zeus_selftest_projekt_lage_313
-- ska vara grönt i alla fem delar. Varje mutation tar bort en av rättningarna i den installerade funktionen (förplanen
-- före baslinjen, urvalets väntan, ägarens valda byggare och dess förmågenivå) och ska ge rött i just den delen; selftest.sh räknar raderna
-- "... fångas av ...". Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_projekt_lage_313() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '313: självtestet är rött: %', fel; end if;
  if n <> 5 then raise exception '313: självtestet gav % rader, väntade 5', n; end if;
end $$;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_projekt_lage_313() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '313: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera313(p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef('zeus_projektens_lage()'::regprocedure);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- 1. Förplanen prövas inte: baslinjen går före den godkända planen som i 308.
begin;
select pg_temp.mutera313('v_fore := coalesce(pl.status', 'v_fore := false and coalesce(pl.status', array[1],
                         'förplanen går inte före baslinjen');
rollback;
-- 1b. Förplanen byggs, men baslinjen döljs (inget i varför och ingen väntan på Proceed).
begin;
select pg_temp.mutera313('v_varfor := v_bas_text || '' Planen var godkänd före baslinjen''
                    || case when v_vem = ''tobias'' then ''. '' else '' och byggs vidare. '' end || v_varfor;
        if v_bas_svar and', 'if false and', array[1], 'baslinjen döljs när förplanen byggs');
rollback;
-- 1c. Baslinjen läggs sist i varför, där 500-gränsen kan klippa bort den (Qodo på #810).
begin;
select pg_temp.mutera313('v_varfor := v_bas_text || '' Planen var godkänd före baslinjen''
                    || case when v_vem = ''tobias'' then ''. '' else '' och byggs vidare. '' end || v_varfor;',
                         'v_varfor := v_varfor || '' Planen var godkänd före baslinjen och byggs vidare. '' || v_bas_text;',
                         array[1], 'baslinjen står sist i varför');
rollback;
-- 1d. Baslinjens Proceed tar över ägarens steg för en stoppad del (Qodo på #810).
begin;
select pg_temp.mutera313('if v_bas_svar and v_vem <> ''tobias'' then', 'if v_bas_svar then', array[1],
                         'baslinjens Proceed döljer den stoppade delen');
rollback;
-- 2. Urvalets väntan prövas inte: en väntande del står på tur som i 308.
begin;
select pg_temp.mutera313('and zeus_byggorder_vantar(o.id) then', 'and false then', array[2],
                         'zeus_byggorder_vantar prövas inte');
rollback;
-- 2b. Den väntande delen blockerar hela projektet trots att en annan del kan gå vidare.
begin;
select pg_temp.mutera313('if v_arbete is null then v_arbete := v_text; v_sedan := o.uppdaterad_at; end if;',
                         'if v_arbete is null and not exists (select 1 from zeus_byggorder y where y.plan_id = pl.id and y.status = ''planerad'' and zeus_byggorder_vantar(y.id)) then v_arbete := v_text; v_sedan := o.uppdaterad_at; end if;',
                         array[2], 'en väntande del döljer en del som kan gå vidare');
rollback;
-- 2c. Väntetiden visas som brist på byggare (Qodo på #810).
begin;
select pg_temp.mutera313('when v_vant is not null and now()', 'when false and now()', array[2],
                         'väntetiden visas som brist på byggare');
rollback;
-- 3. Ägarens valda byggare prövas inte: orderns lagrade byggare avgör som i 308.
begin;
select pg_temp.mutera313('if v_agarval ->> ''modell'' is not null then', 'if false then', array[3],
                         'ägarens modellval prövas inte');
rollback;
-- 3b. Ägarens val prövas, men ett val som inte kan användas är ingen spärr.
begin;
select pg_temp.mutera313('when v_byggare is null', 'when false', array[3],
                         'ägarens val som inte kan användas är ingen spärr');
rollback;
-- 3c. Ägarens val prövas inte mot delens förmågenivå (280), som dispatchern gör (Codex på #810).
begin;
select pg_temp.mutera313('v_niva_ok := zeus_byggorder_niva_ok_280(o.id, v_byggare ->> ''leverantor'', v_byggare ->> ''modell'');',
                         'v_niva_ok := true;', array[3], 'ägarens val prövas inte mot förmågenivån');
rollback;
