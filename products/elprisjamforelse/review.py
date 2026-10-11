"""Granskaren. Två lager, och båda måste säga ja innan AI-text publiceras.

A. Kodvalidatorn (alltid, gratis, deterministisk):
   - skribentens text får inte innehålla en enda siffra eller ett räkneord;
     alla tal kommer in via platshållare som {spot.SE3.idag.snitt}
   - bara platshållare som finns i sidans fakta är tillåtna
   - inga löften, råd om pengar eller länkar
   - på den färdiga sidan måste varje siffra komma från facts.json eller
     från en granskad mallkonstant (elområdenas namn)
   - länkar bara till egna sidor och källorna

B. AI-domaren (Claude Haiku): läser den ifyllda texten mot fakta och svarar
   ja eller nej på om varje påstående stöds. Nej, eller inget svar alls,
   betyder att AI-texten inte används.
"""
import html
import json
import re

PLACEHOLDER = re.compile(r"\{([A-Za-z0-9_.]+)\}")
DIGIT = re.compile(r"\d")
NUMBER_WORDS = ("noll", "två", "tre", "fyra", "fem", "sex", "sju", "åtta", "nio", "tio",
                "elva", "tolv", "tjugo", "trettio", "hundra", "tusen", "miljon",
                "dubbel", "dubbelt", "hälften", "halva", "tredjedel", "fjärdedel",
                "procent", "öre", "kronor", "kilowatt")
# Ordstammar som lovar, ger ekonomiska råd eller påstår rangordning vi inte räknat.
BANNED_STEMS = ("garant", "spar", "bespar", "bäst", "rekommender", "lönar", "lönsam",
                "alltid", "aldrig", "säker", "sanno", "prognos",
                "kommer att", "förutsp", "investera", "elavtal", "elbolag", "byt ")
SECTION_LIMITS = {"ingress": (40, 320), "analys": (80, 700), "tips": (30, 320)}


def _words(text):
    return re.findall(r"[a-zåäöé]+", text.lower())


def check_sections(sections, allowed_keys):
    """Kodvalidatorn för skribentens råtext. Returnerar en lista med problem
    (tom lista = godkänd)."""
    problems = []
    if not isinstance(sections, dict):
        return ["svaret är inte ett objekt"]
    extra = set(sections) - set(SECTION_LIMITS)
    if extra:
        problems.append(f"okända avsnitt: {sorted(extra)}")
    for name, (lo, hi) in SECTION_LIMITS.items():
        text = sections.get(name)
        if not isinstance(text, str) or not text.strip():
            problems.append(f"{name}: saknas")
            continue
        bare = PLACEHOLDER.sub("", text)
        if DIGIT.search(bare):
            problems.append(f"{name}: innehåller en siffra utanför platshållare")
        words = _words(bare)
        for w in NUMBER_WORDS:
            if w in words:
                problems.append(f"{name}: räkneord eller enhet i fri text ({w})")
        low = bare.lower()
        for stem in BANNED_STEMS:
            if stem in low:
                problems.append(f"{name}: förbjudet ord ({stem.strip()})")
        # "billigaste/dyraste" bara om timmen, som kalkylatorn faktiskt räknat.
        for m in re.finditer(r"\b(billigast|dyrast)\w*(?:\s+(\w+))?", low):
            if not (m.group(2) or "").startswith("timm"):
                problems.append(f"{name}: '{m.group(0)}' utan att avse timmen")
        if any(t in low for t in ("http", "www.", "<", ">", "{", "}")):
            problems.append(f"{name}: länk, html eller trasig platshållare")
        for key in PLACEHOLDER.findall(text):
            if key not in allowed_keys:
                problems.append(f"{name}: okänd platshållare {{{key}}}")
        n = len(PLACEHOLDER.sub("x" * 12, text))  # ungefärlig längd efter ifyllnad
        if not lo <= n <= hi:
            problems.append(f"{name}: {n} tecken, ska vara {lo}–{hi}")
    return problems


def fill(text, facts):
    """Byt platshållare mot faktats visningstext."""
    return PLACEHOLDER.sub(lambda m: facts[m.group(1)]["display"], text)


# ---------- den färdiga sidan ----------

TAG = re.compile(r"<[^>]+>")
BLOCK = re.compile(r"<(script|style)\b.*?</\1>", re.S | re.I)
HREF = re.compile(r'href="([^"]*)"')


def visible_text(page_html):
    return html.unescape(TAG.sub(" ", BLOCK.sub(" ", page_html)))


def check_page(page_html, used_displays, constants, allowed_links):
    """Varje siffra på sidan måste komma från fakta som sidan använder eller
    från en granskad mallkonstant. Returnerar problem (tom = godkänd)."""
    problems = []
    text = visible_text(page_html)
    for s in sorted(set(used_displays) | set(constants), key=len, reverse=True):
        if s:
            text = text.replace(s, " ")
    left = DIGIT.findall(text)
    if left:
        i = DIGIT.search(text).start()
        problems.append(f"siffra utan källa på sidan: …{text[max(0, i - 30):i + 30].strip()}…")
    for link in HREF.findall(page_html):
        if link not in allowed_links:
            problems.append(f"otillåten länk: {link}")
    return problems


# ---------- AI-domaren ----------

JUDGE_SCHEMA = {
    "type": "object",
    "properties": {
        "godkand": {"type": "boolean"},
        "problem": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["godkand", "problem"],
    "additionalProperties": False,
}

JUDGE_SYSTEM = (
    "Du är faktagranskare för en svensk sajt om elpriser. Du får FAKTA (det enda "
    "som är sant) och en TEXT som ska publiceras. Godkänn bara om varje påstående "
    "i texten följer direkt av FAKTA. Underkänn om texten påstår något om framtiden "
    "utöver morgondagens publicerade priser, anger orsaker (väder, kärnkraft, "
    "export) som inte står i FAKTA, ger ekonomiska råd, eller beskriver en "
    "riktning (högre/lägre) som strider mot FAKTA. Lista varje problem kort på svenska."
)


def judge(client, model, facts_subset, filled_text):
    """Returnerar (godkänd, problem, användning). Allt utom ett tydligt ja
    räknas som nej."""
    fact_lines = "\n".join(
        f"- {k}: {v['display']} ({v.get('method') or v['unit']}, gäller {v['as_of']})"
        for k, v in sorted(facts_subset.items()))
    try:
        resp = client.messages.create(
            model=model,
            max_tokens=2000,
            system=JUDGE_SYSTEM,
            output_config={"effort": "low",
                           "format": {"type": "json_schema", "schema": JUDGE_SCHEMA}},
            messages=[{"role": "user",
                       "content": f"FAKTA:\n{fact_lines}\n\nTEXT:\n{filled_text}"}],
        )
    except Exception as e:  # nätverk, kvot, fel modellnamn: ingen dom = nej
        return False, [f"domaren svarade inte: {type(e).__name__}"], None
    usage = getattr(resp, "usage", None)
    if getattr(resp, "stop_reason", None) != "end_turn":
        return False, [f"domaren avbröt ({getattr(resp, 'stop_reason', None)})"], usage
    try:
        text = next(b.text for b in resp.content if b.type == "text")
        verdict = json.loads(text)
    except (StopIteration, ValueError, AttributeError):
        return False, ["domarens svar gick inte att läsa"], usage
    ok = verdict.get("godkand") is True and not verdict.get("problem")
    return ok, list(verdict.get("problem") or []), usage
