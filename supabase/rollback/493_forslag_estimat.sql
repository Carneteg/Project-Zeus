-- 493: ta bort meningen om kostnad och tid och självtestet. Okänd källa stoppar. Kör i en transaktion.
do $andring493$
declare ursprung text; ny text;
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_produktforslag_rollpaket_433()'::regprocedure)
      not in ('ba5ccff295f482c4ab3361e5e388fa43', '342224f9e6dc6e3a1d7e77b674393388') then
    raise exception '493: oväntad version av projektledarens rollpaket';
  end if;
  ursprung := pg_get_functiondef('public.zeus_produktforslag_rollpaket_433()'::regprocedure);
  if cardinality(string_to_array(ursprung, $fore493$kostnad_sek och tid_dagar är projektledarens uppskattning av bygget, inte belagda fakta. En uppskattning är ingen gissning när grunden står som en rad i antaganden. Ange tal när det finns en grund; 0 bara när bygget verkligen inte kostar något eller inte tar någon tid. Finns ingen grund alls: skriv null och säg varför i pm-raden i team. Både tal med grund och null med skäl är giltiga, och förslaget underkänns inte för att kostnad eller tid är en uppskattning eller null. Kraven ska gå att mäta:$fore493$)) <> 2 then
    raise exception '493: textbytet träffar inte exakt en gång';
  end if;
  ny := replace(ursprung, $fore493$kostnad_sek och tid_dagar är projektledarens uppskattning av bygget, inte belagda fakta. En uppskattning är ingen gissning när grunden står som en rad i antaganden. Ange tal när det finns en grund; 0 bara när bygget verkligen inte kostar något eller inte tar någon tid. Finns ingen grund alls: skriv null och säg varför i pm-raden i team. Både tal med grund och null med skäl är giltiga, och förslaget underkänns inte för att kostnad eller tid är en uppskattning eller null. Kraven ska gå att mäta:$fore493$, $efter493$Kraven ska gå att mäta:$efter493$);
  execute ny;
end $andring493$;
drop function if exists public.zeus_selftest_forslag_estimat_493();
