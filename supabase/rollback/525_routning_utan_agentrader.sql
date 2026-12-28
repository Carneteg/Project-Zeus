-- Återställning av 525: de tre raderna läggs tillbaka med samma id och ordning. Kör i en transaktion.
drop function if exists public.zeus_selftest_routning_agentrader_525();
insert into zeus_routing (id, klass, ordning, provider, model, verktyg) values
  ('09b8e24d-1816-4095-b720-bc415d3af553', 'koda-stor', 1, 'anthropic', 'claude-code', '{}'),
  ('8954f68a-206a-43f9-a84f-449d771e9574', 'koda-stor', 2, 'openai', 'codex', '{}'),
  ('316ea31c-fb07-401c-9b5f-93c708057d8d', 'koda-stor', 3, 'gemini_aistudio', 'jules', '{}');
