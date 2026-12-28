-- 525: tre modellval som aldrig kan köras tas bort ur koda-stor (idékö 21).
--
-- claude-code, codex och jules är abonnemangsagenter. Växeln kan inte anropa dem och har hoppat över dem i varje anrop.
-- De modeller som används ligger kvar med samma ordning (4 och uppåt). Priser och förmågor för agenterna rörs inte.
-- Tar bort tre rader ur zeus_routing; ändringen syns i zeus_installning_logg. Ett nytt självtest utan API-roll.
-- Återställning: supabase/rollback/525_routning_utan_agentrader.sql. Kör i en transaktion.

do $m525$
declare n int;
begin
  if not exists (select 1 from zeus_routing r join zeus_model_prices p using (provider, model)
                 where r.klass = 'koda-stor' and p.aktiv and p.tier <> 'abonnemang') then
    raise exception '525: koda-stor saknar en modell som kan köras';
  end if;
  delete from zeus_routing
   where klass = 'koda-stor'
     and (ordning, provider, model) in ((1, 'anthropic', 'claude-code'), (2, 'openai', 'codex'), (3, 'gemini_aistudio', 'jules'));
  get diagnostics n = row_count;
  if n <> 3 then
    raise exception '525: väntade 3 rader, fann %', n;
  end if;
end $m525$;

create function public.zeus_selftest_routning_agentrader_525() returns table (test text, status text, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare n int;
begin
  select count(*) into n from zeus_routing r join zeus_model_prices p using (provider, model) where p.tier = 'abonnemang';
  test := '1 ingen abonnemangsagent i routningen'; status := case when n = 0 then 'OK' else 'FEL' end; detalj := n || ' rader';
  return next;
  select count(*) into n from zeus_routing r join zeus_model_prices p using (provider, model)
   where r.klass = 'koda-stor' and p.aktiv and p.tier <> 'abonnemang';
  test := '2 koda-stor har modeller som växeln anropar'; status := case when n > 0 then 'OK' else 'FEL' end; detalj := n || ' modeller';
  return next;
end $fn$;
revoke all on function public.zeus_selftest_routning_agentrader_525() from public, anon, authenticated, service_role;
