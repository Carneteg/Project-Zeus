# Cursor Cloud Agent som isolerad kodarbetare

**Ärende:** [#891](https://github.com/Carneteg/Project-Zeus/issues/891)  
**Status:** plan (M8). Aktivering (anslutning, betalda resurser, produktionsbehörighet) kräver Tobias.  
**Förarbete på main:** [#892](https://github.com/Carneteg/Project-Zeus/pull/892) (`.cursor/rules/zeus-workflow.mdc`, minimal `.cursor/environment.json`).  
**Styrfiler som gäller före denna plan:** `AGENTS.md` (kanon), `docs/zeus/ROLLER.md`, `docs/zeus/RESERVATIONER.json`, `docs/zeus/KO.md`, `docs/zeus/AUTONOMI.md`.

## 1. Roll

Cursor är en **isolerad kodarbetare** för Project Zeus: bygger reserverade uppdrag på `cursor/`-grenar, öppnar PR och låter en fristående Cursor-underagent lämna Exact GODKÄNN/AVVISA på exakt tip.

Cursor är **inte** koordinator, mergeägare för Zeus/Mingle, driftsättare, budgetägare eller nyckelhållare. Claude mergar Zeus BK-A efter GODKÄNN + grön CI; C-listan och BK-C mergar Tobias (utom uttryckliga undantag). Polymorphic-merge följer separat ägarbeslut i `ROLLER.md` och rör inte Zeus plattformsdrift.

## 2. Behörigheter (får)

| Område | Tillåtet |
|---|---|
| Läsning | Hela repot för analys, jämförelse och granskning |
| Skrivning | Endast filer i uppdragets `skrivomrade` i `RESERVATIONER.json`, på anmäld `cursor/`-gren |
| Tester | Lokala reproducerbara tester (unittest, `npm test`, `deno test`, klientprov) utan produktionsnycklar |
| PR | Öppna/uppdatera egen PR, posta Exact-utlåtande från fristående underagent |
| Överlämning | Skriva/uppdatera `docs/zeus/overlamning/<uppdrag-id>.md` och egen uppdragsrad i reservationsfilen |
| Kö | Ta översta NU-raden i `docs/zeus/KO.md` för Cursor när raden saknar PR |

## 3. Gränser (får inte)

| Förbud | Motivering |
|---|---|
| Självständig merge av Zeus/Mingle eller C-listan | Kanon + `AUTONOMI.md` |
| Produktions-SQL, `apply_migration`, drift-ja | Driftägare Claude/Tobias |
| Vercel-publicering, Stripe, pengar som lämnar kontot | BK-C / ägare |
| Lägga, läsa ut eller skicka nycklar/hemligheter i chat, commit, logg, prompt eller PR | Säkerhetsregel; Växeln vägrar hemligheter i anrop |
| Ändra budgettak, nödstopp, loopskydd, taktlarm | BK-C |
| Skriva utanför anmält skrivområde eller i annan parts öppna uppdrag | En skrivare per fil; kanon 2026-11-25 (#1062) |
| Räkna Cloud Build / environment install som bevis för feature eller drift | `zeus-workflow.mdc`: Build ≠ leverans |

## 4. Arbetsgång per uppdrag

1. Läs `KO.md` → ta NU-rad utan PR (eller nästa om föregående väntar CI/merge).  
2. Bekräfta raden i `RESERVATIONER.json` (`byggare: cursor`, gren, skrivområde).  
3. Skapa/uppdatera `docs/zeus/overlamning/<id>.md`.  
4. Bygg på `cursor/<namn>-…`-gren; en PR per uppdrag.  
5. Kör relevanta lokala tester; redovisas i PR.  
6. Fristående Cursor-underagent granskar **exakt tip** (GODKÄNN/AVVISA). Ny tip → ny Exact.  
7. Claude (eller behörig mergeägare) mergar vid grön obligatorisk CI. Cursor väntar inte stilla: nästa NU-rad startas.

## 5. Miljöisolering (redan på main via #892)

`.cursor/environment.json` installerar **inga paket** och läser **inga hemligheter**. Installkommando (kanoniskt):

```text
python3 --version && python3 -m json.tool .cursor/environment.json > /dev/null && test -f AGENTS.md && test -f docs/zeus/RESERVATIONER.json && PYTHONPYCACHEPREFIX=/tmp/zeus-cursor-pycache python3 -m py_compile scripts/zeus_drift_godkand.py scripts/reservationer.py
```

`.cursor/mcp.json` får peka på läs-MCP med `${env:…}`-placeholders; **värden får aldrig checkas in**. Produktions-service_role och Vercel-prodnycklar hör inte hemma i Cursor-miljön.

## 6. Prov: arbetaren når inte nycklar

Kör från repo-roten (ingen nätåtkomst krävs). Utfallet ska vara exit 0 och texten `OK: inga nycklar i .cursor eller environment.json-install`.

```bash
python3 - <<'PY'
from pathlib import Path
import json, re, sys

# 1) Install får inte kräva eller nämna hemlighetsvärden / nyckelläckande env
env = json.loads(Path(".cursor/environment.json").read_text())
install = env.get("install") or ""
assert "pip install" not in install and "npm install" not in install, install
forbad = re.compile(
    r"(SERVICE_ROLE|SUPABASE_KEY|OPENAI_API_KEY|ANTHROPIC_API_KEY|"
    r"STRIPE_SECRET|VERCEL_TOKEN|BEGIN [A-Z ]*PRIVATE KEY|"
    r"\beyJ[A-Za-z0-9_-]{20,}\b|\bsk-[A-Za-z0-9]{10,})",
    re.I,
)
assert not forbad.search(install), install

# 2) Inga incheckade hemlighetsvärden under .cursor/
pat_value = re.compile(
    r"(-----BEGIN [A-Z ]*PRIVATE KEY-----|"
    r"\beyJ[A-Za-z0-9_-]{40,}\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+|"
    r"\bsk-(?:live|test|proj|ant)-[A-Za-z0-9]{16,}|"
    r"\bsb_secret_[A-Za-z0-9]+)",
    re.I,
)
for p in Path(".cursor").rglob("*"):
    if not p.is_file():
        continue
    text = p.read_text(errors="ignore")
    m = pat_value.search(text)
    assert m is None, f"{p}: misstänkt nyckelmaterial nära {m.group(0)[:24]!r}"
    # MCP får referera env-namn, inte värden
    if p.name == "mcp.json":
        assert "${env:" in text or "env:" in text or "Authorization" not in text or "${" in text

print("OK: inga nycklar i .cursor eller environment.json-install")
sys.exit(0)
PY
```

Kompletterande smoke (samma som Cloud Build):

```bash
env -i PATH="$PATH" HOME="$HOME" bash -lc 'eval "$(python3 -c "import json; print(json.load(open(\".cursor/environment.json\"))[\"install\"])")"'
```

Exit 0 utan `SUPABASE_*`, `*_API_KEY` eller liknande i miljön visar att installen inte beror på nycklar.

## 7. Aktivering (Tobias)

Planen räknas klar när dokumentet finns och #891 länkar hit. Följande är **inte** klart utan ägarens ja och bevis:

1. Cursor Cloud Agent är ansluten till `Carneteg/Project-Zeus` (rätt repo, dedikerad miljö).  
2. Ett läs-/test-only pilotuppdrag utan externa tjänster och utan nya betalda resurser är kört, med Build-logg, tester, kostnad och gren redovisade i #143.  
3. Eventuella konton, krediter eller behörighetsgodkännanden utanför repot.

## 8. Definition av klart (detta uppdrag)

| Krav | Bevis |
|---|---|
| Behörigheter listade | §2 |
| Gränser listade | §3 |
| Prov att arbetaren inte når nycklar | §6, kört i PR-verifiering |
| #891 länkar dokumentet | kommentar på ärendet |

Aktivering (§7) är separat och väntar på Tobias.
