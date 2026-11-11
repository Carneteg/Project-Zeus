-- 225: DeepSeek och Xiaomi MiMo i växeln, Qodo som nyckeltyp. Självtestet zeus_selftest_nya_leverantorer_225 ska
-- vara grönt i alla sju delar: leverantörerna finns (personuppgifter_ok = true efter 241, Tobias 2026-11-06), routningen ligger sist i rollens
-- klasser med pris, las-stor är kvar bara i Vertex EU, adresserna godtar bara leverantörens egna värdar,
-- nycklarna kan sparas (leverantörerna i alla arbetsytor med leverantörslista efter 241) och modellerna är anropbara för byggordrar
-- bara med nyckel i projekt (241: ingen kunddataspärr). Provet kräver
-- också att routningen, inställningarna och nycklarna är oförändrade efteråt. Allt rullas tillbaka. Körs av
-- tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x where x.nyckel like 'leverantor.%'), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), ''))
    into fore;
  for r in select * from zeus_selftest_nya_leverantorer_225() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x where x.nyckel like 'leverantor.%'), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), ''))
    into efter;
  if fel <> '' then raise exception '225: självtestet är rött: %', fel; end if;
  if n <> 7 then raise exception '225: självtestet gav % rader, väntade 7', n; end if;
  if fore <> efter then raise exception '225: självtestet lämnade ändrad routning, adress eller nyckel efter sig'; end if;
  -- Den nuvarande förstahanden i varje klass är densamma som före 225: ingen ny leverantör står först.
  if exists (select 1 from zeus_routing x
              where x.provider in ('deepseek', 'xiaomi_mimo')
                and x.ordning = (select min(y.ordning) from zeus_routing y where y.klass = x.klass)) then
    raise exception '225: en ny leverantör står först i en klass';
  end if;
end $$;
rollback;
