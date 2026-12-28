-- Återställning av 525: raderna i koda-stor flyttas ned tre platser och de tre läggs tillbaka som de stod i driften.
-- Fungerar även om ordningen har ändrats efter 525 (zeus_routing_satt_forst). Kör i en transaktion.
drop function if exists public.zeus_selftest_routning_agentrader_525();
do $a525$ begin
  if exists (select 1 from zeus_routing where klass = 'koda-stor' and (provider, model) in
             (('anthropic', 'claude-code'), ('openai', 'codex'), ('gemini_aistudio', 'jules'))) then
    raise exception '525: en av de tre raderna finns redan i koda-stor';
  end if;
end $a525$;
update zeus_routing set ordning = ordning + 10000 where klass = 'koda-stor';
update zeus_routing set ordning = ordning - 9997 where klass = 'koda-stor';
insert into zeus_routing (id, klass, ordning, provider, model, verktyg, updated_at) values
  ('09b8e24d-1816-4095-b720-bc415d3af553', 'koda-stor', 1, 'anthropic', 'claude-code', '{}', '2026-10-11 17:49:49.903323+00'),
  ('8954f68a-206a-43f9-a84f-449d771e9574', 'koda-stor', 2, 'openai', 'codex', '{}', '2026-10-11 17:49:49.903323+00'),
  ('316ea31c-fb07-401c-9b5f-93c708057d8d', 'koda-stor', 3, 'gemini_aistudio', 'jules', '{}', '2026-10-11 17:49:49.903323+00');
