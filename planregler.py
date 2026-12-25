"""Deterministiska regler för planförslag, före den LLM-baserade planverifieringen.

Byggregel 7 i projektmallen (projektmall/AGENTS.md): den enda obligatoriska mergekontrollen är CI-jobbet `test`
(`npm test`). Förhandsvisning, Vercel Preview och liknande får aldrig krävas i ORDER.md eller i klart-när-kriterier.
Växeln stoppar annars bygget med governance_escalation (Elpriskollen, order d4e291e7, 2026-11-30).

Samma ord som zeus_regel7_traff_384 i supabase/migrations/384_styrstopp_omplanering.sql (prövas i
tests/test_migration_384.py). Kod först: ingen modell, ingen kostnad.
"""
import json
import re
from datetime import datetime, timedelta, timezone

# Förhandsvisning eller preview (också Vercel Preview) som krav, men inte i filnamn eller paket: vercel.json,
# @vercel/analytics, src/preview.js och PreviewCard.tsx träffar inte. Ordet Vercel ensamt är inget krav på förhandsvisning.
REGEL7 = re.compile(r"((?<![@/.\w-])preview|(?<![@/.-])[fF][öÖ]rhands(?:vis|gransk))(?![\w-]*[./]\w)", re.IGNORECASE)
_JSON_BLOCK = re.compile(r"```json\s*(.*?)```", re.DOTALL | re.IGNORECASE)
_EGEN_PLAN = re.compile(r'```json\s*[{\[]|"delar"', re.IGNORECASE)
_DB_BLOCK = re.compile(r"```json\s*(\{.*\})\s*```", re.DOTALL)


def regel7_traff(text):
    return bool(REGEL7.search(str(text or "")))


def _plan(summary):
    for block in _JSON_BLOCK.findall(str(summary or "")):
        try:
            data = json.loads(block)
        except ValueError:
            continue
        if isinstance(data, dict) and isinstance(data.get("delar"), list):
            return data
    return None


def _ogiltig(varde):
    raise ValueError(f"{varde} finns inte i JSON")


def _databasens_plan(text):
    """Planen som databasen (230/250) läser den: girigt och skiftlägeskänsligt, så att ``` inuti planen inte klipper."""
    m = _DB_BLOCK.search(text) if isinstance(text, str) else None
    try:
        data = json.loads(m.group(1), parse_constant=_ogiltig) if m else None
    except (ValueError, RecursionError):
        return None
    return data if isinstance(data, dict) and isinstance(data.get("delar"), list) else None


def hel_plan(summary, svarstext):
    """Planförslaget som ska prövas. Saknar summary ett json-block men samma modellsvar har en plan som databasen kan
    läsa i texten bredvid finish_task-anropet, gäller texten (Pant 2026-12-25: "JSON-blocket står i svaret ovan" och
    planen försvann). Har summary själv en plan gäller summary, även när den är trasig eller
    saknar staket: då ska planeraren rätta den."""
    if isinstance(summary, str) and not _EGEN_PLAN.search(summary) and _databasens_plan(svarstext) is not None:
        return svarstext
    return summary


def regel7_brister(summary):
    """Lista (delnummer, krav) där ett klart-när-krav kräver förhandsvisning eller preview (Vercel Preview).
    Ett svar utan tolkbar plan ger en tom lista: formatet prövas av databasen (230/356)."""
    plan = _plan(summary)
    if plan is None:
        return []
    ut = []
    for i, del_ in enumerate(plan["delar"], start=1):
        if not isinstance(del_, dict):
            continue
        krav = del_.get("klart_nar")
        for k in (krav if isinstance(krav, list) else [krav]):
            if isinstance(k, str) and regel7_traff(k):
                ut.append((del_.get("nr", i), k))
    return ut


def granska_plan(summary):
    """Underkännandets text för planeraren, eller None när planen följer reglerna."""
    brister = regel7_brister(summary)
    if not brister:
        return None
    rader = "; ".join(f"del {nr}: \"{k[:200]}\"" for nr, k in brister[:5])
    return ("FAILED: Byggregel 7 (projektmallen): den enda obligatoriska kontrollen är CI-jobbet test (npm test). "
            "Förhandsvisning, Vercel Preview och liknande får aldrig vara ett klart-när-krav. "
            f"Rätta dessa krav så att de prövas med npm test, eller ta bort dem: {rader}.")


# ---------------------------------------------------------------- verkliga kostnader till planeraren
# Planeraren såg bara exemplet i svarsformatet och äldre planers uppskattningar, och visste inte när Zeus bygger en del
# som koda-stor fast planen säger koda-liten (zeus_byggdel_stor, migration 229). Blocket räknas ur zeus_byggorder när
# uppdraget körs och läggs i det mål modellen får. Det är underlag, ingen spärr: tak, modellval och kvitton är som förut.
KOSTNAD_DAGAR = 30
KOSTNAD_MINST = 3               # färre godkända delar än så ger inget snitt för klassen
BYGGKLASSER = ("koda-liten", "koda-stor")
ROKPROV = "Rökprovets nattmarkör"   # 343: nattens enradiga prov är ingen produktdel
AVSLUTADE = ("godkand", "underkand", "stoppad")
KOSTNAD_RUBRIK = "VERKLIGA BYGGKOSTNADER"


def kostnad_snitt(rader):
    """{klass: (kr per godkänd del, dyraste försöket, antal godkända)}. Alla försök räknas, också de underkända och
    stoppade: det är vad en godkänd del kostar."""
    ut = {}
    for klass in BYGGKLASSER:
        egna = [r for r in rader if r.get("klass") == klass and r.get("status") in AVSLUTADE
                and not str(r.get("titel") or "").startswith(ROKPROV)]
        kostnader = [float(r.get("kostnad_sek") or 0) for r in egna]
        godkanda = sum(r["status"] == "godkand" for r in egna)
        if godkanda >= KOSTNAD_MINST and sum(kostnader) > 0:
            ut[klass] = (sum(kostnader) / godkanda, max(kostnader), godkanda)
    return ut


def kostnad_block(rader):
    """Texten till planeraren, eller tom text när underlaget är för litet."""
    s = kostnad_snitt(rader)
    if not s:
        return ""
    priser = "\n".join(f"- {k}: i snitt {max(kr, 1):.0f} kr per godkänd del, omförsök inräknade (dyraste försöket {mest:.0f} kr, "
                       f"{n} godkända delar)" for k, (kr, mest, n) in s.items())
    return ("\n\n" + KOSTNAD_RUBRIK + " (Zeus byggordrar de senaste " + str(KOSTNAD_DAGAR) + " dagarna, alla projekt, räknat i kod):\n"
            + priser +
            "\nUtgå från snittet när du sätter uppskattad_sek, inte från exemplet i svarsformatet eller från uppskattningar i "
            "äldre planer. En lägre uppskattning kräver ett skäl i motiveringen. Zeus bygger en del som koda-stor när planen "
            "säger det, och även när planen säger koda-liten om minst två av detta gäller: målet är längre än 1500 tecken, "
            "klart_nar har minst 5 rader, sokvagar har minst 6 sökvägar, minst två sökvägar är mappar eller mönster. Räkna då "
            "med priset för koda-stor.\n"
            "Så läses summorna ovan: raden 'Byggbudget kvar' är en fast gräns som planen aldrig får överskrida. Raden 'Summan av "
            "delarna får inte vara högre än ... (förslagets kostnad ...)' anger när planen går till ägaren för beslut: en plan "
            "över den summan är giltig om motiveringen säger att den överskrids och med hur mycket. Sänk inte en uppskattning "
            "för att rymmas i förslagets kostnad. Återge inte snittkostnaderna i svaret: det skrivs ut i en publik logg.")


def kostnad_hamta(client, nu=None):
    """Byggordrarna som underlaget räknas på."""
    fran = (nu or datetime.now(timezone.utc)) - timedelta(days=KOSTNAD_DAGAR)
    return (client.table("zeus_byggorder").select("klass,status,kostnad_sek,titel")
            .gte("created_at", fran.isoformat()).order("created_at", desc=True).limit(1000).execute()).data or []
