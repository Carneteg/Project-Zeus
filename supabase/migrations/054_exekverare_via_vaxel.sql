-- 054: Exekverarens modellanrop genom växeln (B3, ZEUS-UPPDRAG B6).
--
-- Två inställningar (0.10) som ägaren ändrar i Kommandobryggan:
--   exekverare.via_vaxel      av (false) från början. På: workern skickar
--                              agentens modellanrop till Edge Functionen vaxel
--                              i stället för direkt till Anthropic. Växeln väljer
--                              modell per klass (zeus_routing), reserverar
--                              kostnaden mot taket före anropet och loggar
--                              tokens, kostnad och svarstid i zeus_vaxel_log.
--                              Inget faller tillbaka till ett direktanrop.
--   exekverare.standardklass  klassen för uppdrag utan [KLASS:x] i målet.
--
-- Bara nya rader; inga data tas bort eller skrivs över.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('exekverare.via_vaxel', 'false', 'false', 'bool', null, null, null, null,
   'På: workerns modellanrop går genom växeln (budgetspärr, routning, loggning). Av: direkt till Anthropic som förut.'),
  ('exekverare.standardklass', '"research"', '"research"', 'text', null, null,
   '^(klassa|sammanfatta|skriva|koda-liten|research|granska)$', null,
   'Växelns klass för uppdrag som inte anger [KLASS:x] i målet. Klassen styr modell och tak för max_tokens.');
