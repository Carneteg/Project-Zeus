-- 493: förslagskraven säger inte längre emot sig själva om kostnad och tid.
-- Bakgrund: Pro-förslaget 724fca61 (20/12) föll i alla tre verifieringsförsöken på kostnad_sek och tid_dagar.
-- Rollpaketet säger "Gissa inte siffror" men visar båda fälten som tal i JSON-exemplet. Verifieraren läste det som:
-- 0 är obelagt, null är formatfel och en uppskattning är en gissning. Databasen (431) godtar null i båda fälten.
-- 493 lägger en mening i projektledarens rollpaket (zeus_produktforslag_rollpaket_433) före "Kraven ska gå att mäta":
-- en uppskattning med grunden i antaganden är giltig, liksom null med skäl i pm-raden. JSON-exemplet är oförändrat.
-- 493 kräver 485. Godtar källan från 485 och källan efter 486 (ej i drift). Okänd källa stoppar före ändringen.
-- Ägare, rättigheter och övriga attribut bevaras (create or replace ur pg_get_functiondef).
-- Lägger zeus_selftest_forslag_estimat_493() (invoker, ingen API-roll). Inga rader ändras. Kör i en transaktion.
-- Återställning: supabase/rollback/493_forslag_estimat.sql. Prov: tests/db/forslag_estimat_493.py.
do $andring493$
declare ursprung text; ny text;
begin
  if to_regprocedure('public.zeus_produktforslag_rollpaket_433()') is null
     or to_regprocedure('public.zeus_selftest_k1_overifierad_485()') is null then
    raise exception '493 kräver 433 och 485';
  end if;
  if to_regprocedure('public.zeus_selftest_forslag_estimat_493()') is not null then
    raise exception '493: redan installerad';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_produktforslag_rollpaket_433()'::regprocedure)
      not in ('151a35734bc241ca390ac2013640e5d5', '3a289268f2815801572e9ecc9b360fa2') then
    raise exception '493: oväntad version av projektledarens rollpaket';
  end if;
  ursprung := pg_get_functiondef('public.zeus_produktforslag_rollpaket_433()'::regprocedure);
  if cardinality(string_to_array(ursprung, $fore493$Kraven ska gå att mäta:$fore493$)) <> 2 then
    raise exception '493: textbytet träffar inte exakt en gång';
  end if;
  ny := replace(ursprung, $fore493$Kraven ska gå att mäta:$fore493$, $efter493$kostnad_sek och tid_dagar är projektledarens uppskattning av bygget, inte belagda fakta. En uppskattning är ingen gissning när grunden står som en rad i antaganden. Ange tal när det finns en grund; 0 bara när bygget verkligen inte kostar något eller inte tar någon tid. Finns ingen grund alls: skriv null och säg varför i pm-raden i team. Både tal med grund och null med skäl är giltiga, och förslaget underkänns inte för att kostnad eller tid är en uppskattning eller null. Kraven ska gå att mäta:$efter493$);
  execute ny;
end $andring493$;

create function public.zeus_selftest_forslag_estimat_493()
returns table(test text, ok boolean, detalj text)
language plpgsql stable set search_path = public, pg_temp as $prov493$
declare
  paket text := zeus_produktforslag_rollpaket_433();
  ny constant text := $text493$kostnad_sek och tid_dagar är projektledarens uppskattning av bygget, inte belagda fakta. En uppskattning är ingen gissning när grunden står som en rad i antaganden. Ange tal när det finns en grund; 0 bara när bygget verkligen inte kostar något eller inte tar någon tid. Finns ingen grund alls: skriv null och säg varför i pm-raden i team. Både tal med grund och null med skäl är giltiga, och förslaget underkänns inte för att kostnad eller tid är en uppskattning eller null. $text493$;
begin
  return query select '1. Rollpaketet har 493:s mening exakt en gång, före kraven',
    cardinality(string_to_array(paket, ny)) = 2 and strpos(paket, ny || 'Kraven ska gå att mäta:') > 0, 'ok';
  return query select '2. Gissa inte siffror står kvar före 493:s mening',
    strpos(paket, 'Gissa inte siffror: skriv vad som är ') between 1 and strpos(paket, ny), 'ok';
  return query select '3. 452:s och 485:s text och JSON-exemplet är kvar',
    paket like 'Rollpaket produktförslag (433, 452), version 2.%'
      and paket like '%skriv kalla "overifierad"%' and paket like '%Hitta aldrig på en adress%'
      and paket like '%en ämnesnyckel (amne) som redan är besvarad%'
      and paket like '%"kostnad_sek": 100, "tid_dagar": 5}, "fragor": [{"amne": "gemener_och_understreck"%', 'ok';
  return query select '4. Databasen godtar null i kostnad och tid (431)',
    not exists (select 1 from pg_attribute a where a.attrelid = 'public.zeus_produktforslag'::regclass
                  and a.attname in ('kostnad_sek', 'tid_dagar') and a.attnotnull)
      and (select count(*) from pg_attribute a where a.attrelid = 'public.zeus_produktforslag'::regclass
             and a.attname in ('kostnad_sek', 'tid_dagar') and not a.attisdropped) = 2, 'ok';
  return query select '5. Inga API-roller kör rollpaketet eller självtestet',
    not has_function_privilege('anon', 'public.zeus_produktforslag_rollpaket_433()', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_produktforslag_rollpaket_433()', 'execute')
      and not has_function_privilege('anon', 'public.zeus_selftest_forslag_estimat_493()', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_selftest_forslag_estimat_493()', 'execute'), 'ok';
end $prov493$;
revoke all on function public.zeus_selftest_forslag_estimat_493() from public, anon, authenticated, service_role;
