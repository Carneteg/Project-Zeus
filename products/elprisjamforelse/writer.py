"""Skribenten (Claude Sonnet). Skriver ord, aldrig tal.

Den får sidans fakta som platshållare med visningstext för sammanhang, och
måste svara med platshållare där ett tal ska stå. Svaret är strukturerad
JSON, så formen är garanterad; innehållet kontrolleras av review.py.

Om skribenten inte svarar, avbryter eller blir underkänd används
fallback_sections(): fasta meningar skrivna i kod, som alltid stämmer.
"""
import json
import os

WRITER_MODEL = os.environ.get("ELPRIS_WRITER_MODEL", "claude-sonnet-5-5")
JUDGE_MODEL = os.environ.get("ELPRIS_JUDGE_MODEL", "claude-haiku-5-5")

SCHEMA = {
    "type": "object",
    "properties": {
        "ingress": {"type": "string"},
        "analys": {"type": "string"},
        "tips": {"type": "string"},
    },
    "required": ["ingress", "analys", "tips"],
    "additionalProperties": False,
}

SYSTEM = (
    "Du skriver korta, sakliga texter på svenska för en sajt om elpriser. "
    "Läsaren vill veta vad elen kostar i dag och i morgon och när den är billig.\n\n"
    "Regler som en maskin kontrollerar, och texten kastas om en enda bryts:\n"
    "1. Skriv aldrig en siffra, ett räkneord, procent, öre eller kronor. Varje tal "
    "skrivs som en platshållare exakt som i listan, t.ex. {spot.SE3.idag.snitt}. "
    "Platshållaren ersätts med talet och enheten, så skriv inte enheten själv.\n"
    "2. Använd bara platshållare ur listan.\n"
    "3. Beskriv bara det som står i fakta. Inga orsaker (väder, kärnkraft, export), "
    "inga prognoser utöver morgondagens publicerade priser, inga råd om elavtal, "
    "inga löften och inga ord som garanterat, spara, bäst eller rekommendera.\n"
    "4. 'Billigaste' och 'dyraste' får bara användas om timmen.\n"
    "5. Riktning (högre/lägre/ungefär lika) står färdig i fakta som ord; använd den, "
    "räkna inte själv.\n\n"
    "Avsnitt: ingress (en eller två meningar, det viktigaste först), analys (två till "
    "fyra meningar om dagens och morgondagens priser mot perioden), tips (en eller två "
    "meningar om vilken timme elen är billigast, utan att lova något)."
)


def page_facts(facts, zone):
    """De fakta en elområdessida får använda."""
    return {k: v for k, v in facts.items() if k.startswith(f"spot.{zone}.")}


def build_prompt(zone, label, subset):
    lines = "\n".join(
        f"{{{k}}} = {v['display']}  ({v.get('method') or v['unit']}; gäller {v['as_of']})"
        for k, v in sorted(subset.items()))
    return (f"Elområde {zone} ({label}).\n\nTillåtna platshållare och vad de "
            f"står för just nu:\n{lines}\n\nSkriv avsnitten.")


def write(client, zone, label, subset, model=WRITER_MODEL):
    """Returnerar (sections | None, fel | None, användning)."""
    try:
        resp = client.messages.create(
            model=model,
            max_tokens=4000,
            system=SYSTEM,
            output_config={"effort": "medium",
                           "format": {"type": "json_schema", "schema": SCHEMA}},
            messages=[{"role": "user", "content": build_prompt(zone, label, subset)}],
        )
    except Exception as e:
        return None, f"skribenten svarade inte: {type(e).__name__}", None
    usage = getattr(resp, "usage", None)
    if getattr(resp, "stop_reason", None) != "end_turn":
        return None, f"skribenten avbröt ({getattr(resp, 'stop_reason', None)})", usage
    try:
        text = next(b.text for b in resp.content if b.type == "text")
        return json.loads(text), None, usage
    except (StopIteration, ValueError, AttributeError):
        return None, "skribentens svar gick inte att läsa", usage


def fallback_sections(facts, zone):
    """Fasta meningar i kod. Används när AI-texten inte finns eller inte klarar
    granskningen. Måste själva klara samma kodvalidator."""
    p = f"spot.{zone}"
    n = facts[f"{p}.historik_dygn"]["value"]
    has_tomorrow = f"{p}.imorgon.snitt" in facts
    ingress = (f"I dag, {{{p}.idag.datum_text}}, är snittpriset {{{p}.idag.snitt}}.")
    if has_tomorrow:
        ingress += (f" I morgon blir det {{{p}.imorgon.snitt}}, alltså "
                    f"{{{p}.imorgon_mot_idag.riktning}} än i dag.")
    analys = (f"Dagens lägsta pris är {{{p}.idag.lagst}} och det högsta {{{p}.idag.hogst}}. "
              f"Snittet för perioden är {{{p}.snitt_{n}d}}, och dagens pris är "
              f"{{{p}.idag_mot_{n}d.riktning}} än så.")
    if has_tomorrow:
        tips = (f"I morgon är den billigaste timmen {{{p}.imorgon.billigaste_timme}}, med "
                f"{{{p}.imorgon.billigaste_timme_pris}} i snitt.")
    else:
        tips = (f"I dag är den billigaste timmen {{{p}.idag.billigaste_timme}}, med "
                f"{{{p}.idag.billigaste_timme_pris}} i snitt.")
    return {"ingress": ingress, "analys": analys, "tips": tips}
