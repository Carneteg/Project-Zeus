# Ersatt av contracts/ enligt spec v4

Detta äldre förslag är endast överlämningsunderlag, inte ett gällande kontrakt. Claude Code äger SQL-migrationer och JSON-scheman i contracts/. ChatGPT anpassar Sites mot dem när de finns. Första versionen gäller enbart zeus/elpris. Inga RPC-namn, flerarbetsytetilldelningar eller leverantörslistor nedan ska implementeras som krav utan Claudes kanoniska kontrakt.

---

# Nyckelsidan: föreslaget serverkontrakt v1

ChatGPT äger klienten. Claude Code äger Vault, migrationer, ägarkontroll och serverns tester. Kontraktet nedan är ännu inte verifierat mot en implementerad backend. Nyckelsidan är avstängd tills backend annonserar kontraktet. Ingen service_role eller Vault-läsrätt får finnas i klienten.

## Läs metadata: zeus_key_ui_state()

Ägarautentiserad RPC returnerar:
```json
{"contract_version":1,"write_only":true,"workspaces":[{"id":"UUID","name":"mingle","mandate":"...","monthly_budget_sek":0}],"keys":[{"id":"UUID","workspace_id":"UUID","provider":"openai","label":"Produktion","last4":"1234","status":"pending_budget","checked_at":null,"rotate_due":false}],"audit":[{"actor_label":"Tobias","created_at":"ISO timestamp","action_label":"Nyckel sparad","workspace_name":"mingle"}]}
```

Endast behöriga arbetsytor och deras metadata. Aldrig hemligt värde, Vault-id, dekrypterad nyckel eller anrop som läser en nyckel. last4 är exakt fyra tecken. Klienten vägrar fel kontraktsversion, nycklar utanför arbetsytorna och kända hemlighetsfält.

## Skriv: zeus_save_workspace_secret

Argument: p_provider (anthropic, openai, gemini, moonshot, typesafe, composio, stripe, github, supabase, other), p_label, p_workspace_ids (UUID-array), p_secret_value, p_request_id (UUID för idempotens). Returnerar enbart {"saved":true}. Klienten tömmer inmatningen före väntan och visar aldrig serverns råa feltext. Oklart nätverksresultat uppmanar till kontroll av metadata före nytt försök.

Servern kontrollerar auth.uid() mot ägaren, behörighet per arbetsyta och idempotens, krypterar i Vault och skriver audit med vem/när/vad utan värdet. Flera arbetsytor kräver isolerad lagring och atomisk transaktion. Felmeddelanden och loggar får aldrig innehålla värdet.

## Test och livscykel

Servern utlöser leverantörstest efter sparande. Statusar klienten stöder: working, invalid, exhausted, checking, pending_budget, unknown. Betalda tester måste följa befintliga databastriggers och bokföras; budget 0 får inte kringgås. Leverantörsavbrott är inte samma sak som fel nyckel. Andra hemligheter behöver leverantörsanpassad verifiering.

Daglig kontroll och påminnelse efter 90 fungerande dagar körs server-side med pg_cron/Edge Functions, inte browser-pollning eller n8n. Endast växelns serverfunktion får läsa hemligheten. Serverns bootstrap-hemligheter ska provisioneras säkert; Tobias ska inte behöva Sites inställningar.

## Återstående verifiering före aktivering

Claude: leverera migrations-/RPC-kontrakt och tester för ägaråtkomst, obehörig läsning, workspace-isolering, audit utan hemligheter, idempotens, testbudget och rotation. ChatGPT: verifiera riktig metadata/sparande/status med detta kontrakt, därefter aktivera vyn. Mocktester bevisar klientbeteendet, inte Vault-säkerheten.
