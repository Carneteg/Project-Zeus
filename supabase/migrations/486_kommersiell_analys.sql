-- 486 ersätter ej driftsatt 458. Lägg endast till analys; bevara 452, 466 och 485:s format och krav.
-- Kräver 452. Hela funktionskällan kontrolleras. Ägare, ACL och övriga attribut bevaras. Kör i en transaktion.
do $andring486$
declare ursprung text; ny text;
begin
  ursprung := pg_get_functiondef('public.zeus_produktforslag_rollpaket_433()'::regprocedure);
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_produktforslag_rollpaket_433()'::regprocedure)
      not in ('7c318afb4712f0202df94ed2f5a7c7c0', 'd2983e78c0cb966547f258d69229eefc', '151a35734bc241ca390ac2013640e5d5') then
    raise exception '486: oväntad version av projektledarens rollpaket';
  end if;
  if cardinality(string_to_array(ursprung, $fore486$antaget. $fore486$)) <> 2 then
    raise exception '486: textbytet träffar inte exakt en gång';
  end if;
  ny := replace(ursprung, $fore486$antaget. $fore486$, $efter486$antaget. Kommersiell analys före byggbeslut, inom befintliga fält. I for_vem: första segment, användare, betalare och köpsituation. I vad: problem, dagens alternativ, varför byta, en möjlig kanal och vad källan faktiskt visar. Skilj ägarbeslut, kundbelägg med källa och antaganden. Saknas belägg, skriv okänt. Respektera beslutat pris, intäktsmodell och gratisdel. Föreslå aldrig ett nytt pris som om det vore beslutat. I krav och matt: ange minsta tillåtna test av efterfrågan, separat test av betalningsvilja när relevant, målgrupp, mätkälla, tidsfönster, nämnare, framgångsgräns och när testet stoppas. Märk föreslagna gränser. Skilj kvalificerat kundinitiativ från verifierat skarpt köp till angivet pris efter återbetalningar. Provtrafik, okänd trafik, tomma kontroller, agentuppdrag, klick och testköp bevisar inte betalningsvilja. Vid saknat mandat, beskriv spärren och nästa interna prov. Detta är analys. Ingen kontakt, publicering, debitering eller annan extern åtgärd. Kräv belagd extern aktivering, tillräckligt urval, hel mätperiod och fungerande mätning innan noll respons får bedömas. Saknad aktivering är ett genomförandehinder. Respektera projektets egna stoppvillkor. Behåll obligatoriska produktkrav. Lägg inte till JSON-nycklar. $efter486$);
  execute ny;
end $andring486$;
