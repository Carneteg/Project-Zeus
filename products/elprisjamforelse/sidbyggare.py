"""Sidbyggaren: facts.json + text -> statiska HTML-sidor i out/site/.

Mallarna innehåller inga siffror utom elområdenas namn (SE1–SE4). Allt annat
som är ett tal kommer från facts.json. review.check_page() kontrollerar det
på varje färdig sida, och en sida som inte klarar kontrollen stoppar hela
bygget: den gamla sajten ligger då kvar orörd.
"""
import html
import json
import os
import shutil
from pathlib import Path

import review
import writer

ZONES = {
    "SE1": "Norra Sverige",
    "SE2": "Norra Mellansverige",
    "SE3": "Södra Mellansverige",
    "SE4": "Södra Sverige",
}
CITY = {"SE1": "Luleå", "SE2": "Sundsvall", "SE3": "Stockholm", "SE4": "Malmö"}
SITE_NAME = "Elpris i dag"
SOURCE_URL = "https://www.elprisetjustnu.se/"
CONSTANTS = tuple(ZONES)  # de enda siffrorna mallarna själva får innehålla
PAGES = {"index.html", "metod.html", "style.css"} | {f"elpris-{z.lower()}.html" for z in ZONES}
ALLOWED_LINKS = PAGES | {SOURCE_URL}

CSS = """
:root{--bg:#f5f7f9;--card:#fff;--fg:#14202b;--muted:#5a6774;--line:#dbe1e7;--accent:#b46f00;
--cheap:#1e7a4c;--dear:#b2412e;--f:"Source Sans 3","Segoe UI",system-ui,sans-serif}
@media (prefers-color-scheme:dark){:root{--bg:#10161c;--card:#172029;--fg:#e5eaef;--muted:#9aa6b2;
--line:#2a3541;--accent:#f0b232;--cheap:#5cc994;--dear:#f08c78;color-scheme:dark}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:17px/1.6 var(--f)}
.wrap{max-width:820px;margin:0 auto;padding:24px 18px 64px}
header{display:flex;flex-wrap:wrap;gap:12px 20px;align-items:baseline;margin-bottom:28px}
header a{color:var(--fg);text-decoration:none}header .brand{font-weight:700;font-size:1.15rem}
nav{display:flex;flex-wrap:wrap;gap:14px}nav a{color:var(--muted)}nav a.on{color:var(--accent);font-weight:600}
h1{font-size:clamp(1.6rem,4vw,2.3rem);line-height:1.2;margin:0 0 10px}
h2{font-size:1.25rem;margin:34px 0 8px}p{max-width:66ch;margin:0 0 12px}
.ingress{font-size:1.12rem}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:1px;background:var(--line);
border:1px solid var(--line);border-radius:10px;overflow:hidden;margin:18px 0}
.grid div{background:var(--card);padding:12px 14px}.grid span{display:block;font-size:.85rem;color:var(--muted)}
.grid b{font-size:1.25rem;font-variant-numeric:tabular-nums}
.scroll{overflow-x:auto;border:1px solid var(--line);border-radius:10px;background:var(--card)}
table{width:100%;border-collapse:collapse;font-variant-numeric:tabular-nums}
th,td{text-align:left;padding:8px 12px;border-bottom:1px solid var(--line)}
th{font-size:.8rem;color:var(--muted);font-weight:600}tr:last-child td{border-bottom:0}
td.cheap{color:var(--cheap);font-weight:600}td.dear{color:var(--dear);font-weight:600}
.src,footer{font-size:.9rem;color:var(--muted)}footer{margin-top:44px;border-top:1px solid var(--line);padding-top:14px}
a{color:var(--accent)}
"""


def present(facts):
    """Elområden som finns i facts.json (i drift alltid alla fyra)."""
    return [z for z in ZONES if f"spot.{z}.idag.snitt" in facts]


def esc(s):
    return html.escape(s, quote=True)


def page(title, description, active, body, zones=tuple(ZONES)):
    on = ' class="on"'
    nav = "".join(
        f'<a href="elpris-{z.lower()}.html"{on if active == z else ""}>{z}</a>' for z in zones)
    nav += f'<a href="metod.html"{on if active == "metod" else ""}>Så räknar vi</a>'
    return f"""<!doctype html>
<html lang="sv"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc(title)}</title><meta name="description" content="{esc(description)}">
<link rel="stylesheet" href="style.css"></head><body><div class="wrap">
<header><a class="brand" href="index.html">{SITE_NAME}</a><nav>{nav}</nav></header>
{body}
<footer><p>Siffrorna räknas av kod från öppna källor. Texterna skrivs med hjälp av AI och
faktagranskas mot siffrorna innan de publiceras.</p>
<p>Sajten har inga annonslänkar. Om den får det märks varje sådan länk med ordet Annons.</p>
<p>Spotpriser från <a href="{SOURCE_URL}">Elpriset just nu</a>.</p></footer>
</div></body></html>
"""


def _d(facts, key):
    return esc(facts[key]["display"])


def hour_table(facts, prefix):
    rows, i = [], 0
    prices = []
    while f"{prefix}.timme.{i:02d}.pris" in facts:
        prices.append(facts[f"{prefix}.timme.{i:02d}.pris"]["value"])
        i += 1
    if not prices:
        return ""
    lo, hi = min(prices), max(prices)
    for i, v in enumerate(prices):
        cls = ' class="cheap"' if v == lo else (' class="dear"' if v == hi else "")
        rows.append(f"<tr><td>{_d(facts, f'{prefix}.timme.{i:02d}.tid')}</td>"
                    f"<td{cls}>{_d(facts, f'{prefix}.timme.{i:02d}.pris')}</td></tr>")
    return ('<div class="scroll"><table><thead><tr><th>Timme</th><th>Spotpris, snitt</th>'
            "</tr></thead><tbody>" + "".join(rows) + "</tbody></table></div>")


def zone_page(facts, zone, sections):
    p = f"spot.{zone}"
    name = f"{zone} {ZONES[zone]}"
    filled = {k: esc(review.fill(v, facts)) for k, v in sections.items()}
    n = facts[f"{p}.historik_dygn"]["value"]
    body = [f"<h1>Elpriset i dag i {esc(name)}</h1>",
            f'<p class="ingress">{filled["ingress"]}</p>',
            f'<h2>I dag, {_d(facts, f"{p}.idag.datum_text")}</h2><div class="grid">'
            f'<div><span>Snittpris</span><b>{_d(facts, f"{p}.idag.snitt")}</b></div>'
            f'<div><span>Lägsta</span><b>{_d(facts, f"{p}.idag.lagst")}</b></div>'
            f'<div><span>Högsta</span><b>{_d(facts, f"{p}.idag.hogst")}</b></div>'
            f'<div><span>Billigaste timmen</span><b>{_d(facts, f"{p}.idag.billigaste_timme")}</b></div>'
            "</div>"]
    if f"{p}.imorgon.snitt" in facts:
        body.append(
            f'<h2>I morgon, {_d(facts, f"{p}.imorgon.datum_text")}</h2><div class="grid">'
            f'<div><span>Snittpris</span><b>{_d(facts, f"{p}.imorgon.snitt")}</b></div>'
            f'<div><span>Mot i dag</span><b>{_d(facts, f"{p}.imorgon_mot_idag")}</b></div>'
            f'<div><span>Billigaste timmen</span><b>{_d(facts, f"{p}.imorgon.billigaste_timme")}</b></div>'
            f'<div><span>Dyraste timmen</span><b>{_d(facts, f"{p}.imorgon.dyraste_timme")}</b></div>'
            "</div>")
    body += ["<h2>Så ligger priset</h2>", f"<p>{filled['analys']}</p>",
             "<h2>När är elen billig?</h2>", f"<p>{filled['tips']}</p>"]
    if f"{p}.imorgon.snitt" in facts:
        body += ["<h2>Pris per timme i morgon</h2>", hour_table(facts, f"{p}.imorgon")]
    body += ["<h2>Pris per timme i dag</h2>", hour_table(facts, f"{p}.idag"),
             f'<p class="src">Spotpris i {esc(zone)} exklusive moms, påslag, energiskatt och '
             f'nätavgift. Periodsnittet {_d(facts, f"{p}.snitt_{n}d")} gäller '
             f'{_d(facts, f"{p}.historik_period")}. '
             f'Källa: <a href="{SOURCE_URL}">Elpriset just nu</a>.</p>']
    title = f"Elpriset i dag och i morgon i {zone} ({CITY[zone]})"
    desc = (f"Elpriset i {zone} i dag: {facts[f'{p}.idag.snitt']['display']} i snitt. "
            "Pris per timme i dag och i morgon, billigaste timmen och jämförelse med perioden.")
    return page(title, desc, zone, "\n".join(body), present(facts))


def index_page(facts):
    rows = []
    for z in present(facts):
        p = f"spot.{z}"
        tomorrow = _d(facts, f"{p}.imorgon.snitt") if f"{p}.imorgon.snitt" in facts else "–"
        rows.append(f'<tr><td><a href="elpris-{z.lower()}.html">{z} {esc(ZONES[z])}</a></td>'
                    f"<td>{_d(facts, f'{p}.idag.snitt')}</td><td>{tomorrow}</td>"
                    f"<td>{_d(facts, f'{p}.idag.billigaste_timme')}</td></tr>")
    any_zone = present(facts)[0]
    body = (f"<h1>Elpriset i dag och i morgon</h1>"
            f'<p class="ingress">Spotpriset för hela Sverige, {_d(facts, f"spot.{any_zone}.idag.datum_text")}. '
            "Välj ditt elområde för pris per timme och den billigaste timmen.</p>"
            '<div class="scroll"><table><thead><tr><th>Elområde</th><th>Snitt i dag</th>'
            "<th>Snitt i morgon</th><th>Billigaste timmen i dag</th></tr></thead><tbody>"
            + "".join(rows) + "</tbody></table></div>"
            '<p class="src">Spotpris exklusive moms, påslag, energiskatt och nätavgift. '
            f'Källa: <a href="{SOURCE_URL}">Elpriset just nu</a>.</p>')
    return page("Elpriset i dag och i morgon för SE1, SE2, SE3 och SE4",
                "Dagens och morgondagens spotpris i alla fyra elområden, med pris per timme.",
                None, body, present(facts))


def method_page():
    body = """<h1>Så räknar vi</h1>
<p class="ingress">Alla siffror på sajten räknas av vanlig kod från öppna källor. Ingen siffra
skrivs av AI.</p>
<h2>Källa</h2><p>Spotpriserna kommer från Elpriset just nu, som hämtar dem från den europeiska
elbörsens transparensplattform. Priserna gäller per kvart och är exklusive moms, elhandlarens
påslag, energiskatt och nätavgift.</p>
<h2>Snittpris</h2><p>Snittet är tidsviktat: varje pris väger efter hur länge det gäller. Det gör
att dygn med kvartspriser, dygn med timpriser och dygnen när klockan ställs om räknas rätt.</p>
<h2>Billigaste och dyraste timmen</h2><p>Kvartspriserna slås ihop till klocktimmar. Den timme som
har lägst snitt är den billigaste.</p>
<h2>Högre, lägre eller ungefär lika</h2><p>Vi skriver högre eller lägre först när skillnaden är
minst tre procent. Mindre skillnader kallas ungefär lika.</p>
<h2>Kontroller</h2><p>Varje hämtning kontrolleras innan den räknas: hål i tidsserien, saknad
tidszon eller orimliga priser stoppar uppdateringen, och då står föregående kontrollerade siffror
kvar med sitt datum. Texterna skrivs med hjälp av AI men får inte innehålla egna siffror. En
automatisk kontroll och en separat AI-granskare jämför varje mening med siffrorna innan
publicering.</p>"""
    return page(f"Så räknar vi – {SITE_NAME}", "Källor och metod bakom elpriserna på sajten.",
                "metod", body)


# ---------- bygget ----------

def writer_facts(facts, zone):
    return {k: v for k, v in writer.page_facts(facts, zone).items() if ".timme." not in k}


def choose_sections(facts, zone, client, report):
    """AI-text om den klarar båda granskningslagren, annars kodens text."""
    entry = {"zone": zone, "text": "kod", "problem": [], "tokens": 0}
    report.append(entry)
    subset = writer_facts(facts, zone)
    if client is not None:
        sections, err, usage = writer.write(client, zone, ZONES[zone], subset)
        entry["tokens"] += _tokens(usage)
        if err:
            entry["problem"].append(err)
        else:
            problems = review.check_sections(sections, subset.keys())
            if problems:
                entry["problem"] += ["kodgranskning: " + p for p in problems]
            else:
                text = "\n".join(review.fill(sections[k], facts) for k in review.SECTION_LIMITS)
                ok, jprob, usage = review.judge(client, writer.JUDGE_MODEL, subset, text)
                entry["tokens"] += _tokens(usage)
                if ok:
                    entry["text"] = "ai"
                    return sections
                entry["problem"] += ["AI-granskning: " + p for p in jprob]
    sections = writer.fallback_sections(facts, zone)
    problems = review.check_sections(sections, subset.keys())
    if problems:  # kodens egen text ska alltid klara reglerna; annars är det en bugg
        raise RuntimeError(f"{zone}: reservtexten klarar inte granskningen: {problems}")
    return sections


def _tokens(usage):
    if usage is None:
        return 0
    return int(getattr(usage, "input_tokens", 0) or 0) + int(getattr(usage, "output_tokens", 0) or 0)


def build(facts_json, out_dir, client=None):
    """Bygg alla sidor i en tillfällig mapp, kontrollera dem, byt sedan ut
    sajten i ett steg. Returnerar granskningsrapporten."""
    facts = facts_json["facts"]
    out_dir = Path(out_dir)
    tmp = out_dir.with_name(out_dir.name + ".bygge")
    if tmp.exists():
        shutil.rmtree(tmp)
    tmp.mkdir(parents=True)
    report = []
    pages = {}
    for zone in present(facts):
        sections = choose_sections(facts, zone, client, report)
        pages[f"elpris-{zone.lower()}.html"] = (
            zone_page(facts, zone, sections), writer.page_facts(facts, zone))
    pages["index.html"] = (index_page(facts), facts)
    pages["metod.html"] = (method_page(), {})
    for name, (content, used) in pages.items():
        problems = review.check_page(content, [v["display"] for v in used.values()],
                                     CONSTANTS, ALLOWED_LINKS)
        if problems:
            shutil.rmtree(tmp)
            raise RuntimeError(f"{name} klarar inte sidkontrollen: {problems}")
        (tmp / name).write_text(content, encoding="utf-8")
    (tmp / "style.css").write_text(CSS.strip() + "\n", encoding="utf-8")
    old = out_dir.with_name(out_dir.name + ".forra")
    if old.exists():
        shutil.rmtree(old)
    if out_dir.exists():
        os.replace(out_dir, old)
    os.replace(tmp, out_dir)
    (out_dir.parent / "granskning.json").write_text(
        json.dumps({"facts_generated_at": facts_json.get("generated_at"), "sidor": report},
                   ensure_ascii=False, indent=1), encoding="utf-8")
    return report
