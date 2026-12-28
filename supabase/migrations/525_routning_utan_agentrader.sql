-- 525: tre modellval som aldrig kan köras tas bort ur koda-stor (idékö 21).
--
-- claude-code, codex och jules är abonnemangsagenter. Växeln kan inte anropa dem och har hoppat över dem i varje anrop.
-- Övriga modeller behåller sin inbördes ordning och flyttas upp tre platser, eftersom 303:s och 326:s självtester kräver
-- en ordning utan hål. Priser och förmågor för agenterna rörs inte.
-- Tar bort tre rader ur zeus_routing; varje ändring syns i zeus_installning_logg. Ett nytt självtest utan API-roll.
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
  -- Unikvillkoret (klass, ordning) prövas per rad, så raderna flyttas via en ledig rymd.
  update zeus_routing set ordning = ordning + 10000 where klass = 'koda-stor';
  update zeus_routing set ordning = ordning - 10003 where klass = 'koda-stor';
end $m525$;

create function public.zeus_selftest_routning_agentrader_525() returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare n int;
begin
  select count(*) into n from zeus_routing r join zeus_model_prices p using (provider, model) where p.tier = 'abonnemang';
  test := '1 ingen abonnemangsagent i routningen'; ok := n = 0; detalj := n || ' rader';
  return next;
  select count(*) into n from zeus_routing r join zeus_model_prices p using (provider, model)
   where r.klass = 'koda-stor' and p.aktiv and p.tier <> 'abonnemang';
  test := '2 koda-stor har modeller som växeln anropar'; ok := n > 0; detalj := n || ' modeller';
  return next;
end $fn$;
revoke all on function public.zeus_selftest_routning_agentrader_525() from public, anon, authenticated, service_role;
