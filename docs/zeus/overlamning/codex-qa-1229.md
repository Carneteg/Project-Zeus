# Återställ saknad QA-rad från verifierad merge

Codex på codex/qa-1229 från 55a7f311. Reserv Claude. Förslag med lokala prov. Nästa steg är granskning och CI. Ingen egen merge, drift eller omkörning i produktion.

Uppdaterad mot fc139b3a. QA följer föregående order inom samma projekt, plan och del och kräver en obruten entydig följd. Slutraden anger både första och godkända ordern samt den godkända orderns PR. Rökprovets ursprungliga order och leveranskvittot lämnas orörda. Endast aktuell UTC-natt prövas. Ingen historisk återfyllning.

Lokalt i PostgreSQL 16 gav regressionen först saknad QA på omförsök. Efter rättelsen klarades direkt merge, ett och två omförsök, avvikande underlag och dubbleringsskydd. Läsning i skuggläge valde rätt ersättningsorder. Separat driftbeslut och verifiering efter ordinarie körning återstår.
