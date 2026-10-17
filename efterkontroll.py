"""Efterkontroll på den verkliga deploymenten (103; Tobias 2026-10-17).

En push och en startad deploy är inget leveranskvitto. Workern skriver
<slug>/zeus-version.json med uppdragets id före commit. Efter push väntar den
tills den publicerade adressen visar just den versionen, och kontrollerar
sedan några saker på den verkliga sajten:

- startsidan svarar 200 och har en titel;
- köpknappen till Stripe finns, om sajten har en (länken följs inte och
  inget köps);
- en sida som inte finns svarar 404.

Allt hämtas med nathamtning, som bara når publika adresser. Inga formulär
skickas och inga köp eller utskick görs.
"""
import json
import re
import time
import urllib.error
import urllib.request

import nathamtning

VERSIONSFIL = "zeus-version.json"
VANTA_S = 300
INTERVALL_S = 10
MAX_BYTES = 1_500_000
_KOP = re.compile(r"https://(buy|checkout)\.stripe\.com/", re.I)


def versionsinnehall(task_id):
    return json.dumps({"uppdrag": str(task_id)}, ensure_ascii=False) + "\n"


def _hamta(url, fetch):
    req = urllib.request.Request(url, headers={"User-Agent": "Zeus efterkontroll", "Cache-Control": "no-cache"})
    try:
        with fetch(req, timeout=20) as r:
            return getattr(r, "status", 200), r.read(MAX_BYTES).decode("utf-8", errors="replace")
    except urllib.error.HTTPError as e:
        return e.code, ""


def kontrollera(url, task_id, kopknapp=False, vanta_s=VANTA_S, intervall_s=INTERVALL_S,
                fetch=nathamtning.urlopen, sov=time.sleep, nu=time.monotonic):
    """{"ok", "fel", "version", "forsok", "url"}. ok bara när den nya versionen
    syns och alla kontroller går igenom."""
    bas = str(url or "").rstrip("/")
    svar = {"ok": False, "fel": [], "version": False, "forsok": 0, "url": bas}
    if not bas.startswith("https://"):
        svar["fel"].append("ingen https-adress att kontrollera")
        return svar
    slut, senast = nu() + vanta_s, ""
    while True:
        svar["forsok"] += 1
        try:
            status, text = _hamta(f"{bas}/{VERSIONSFIL}?k={svar['forsok']}", fetch)
            if status == 200 and json.loads(text or "{}").get("uppdrag") == str(task_id):
                svar["version"] = True
                break
            senast = f"versionsfilen svarade {status}"
        except Exception as e:
            senast = f"versionsfilen gick inte att läsa ({str(e)[:120]})"
        if nu() >= slut:
            svar["fel"].append(f"den nya versionen syntes inte inom {vanta_s} s ({senast})")
            return svar
        sov(intervall_s)
    try:
        status, text = _hamta(bas + "/", fetch)
        if status != 200:
            svar["fel"].append(f"startsidan svarade {status}")
        elif not re.search(r"<title>\s*\S", text, re.I):
            svar["fel"].append("startsidan saknar titel")
        elif kopknapp and not _KOP.search(text):
            svar["fel"].append("köpknappen till Stripe finns inte på den publicerade startsidan")
        status, _ = _hamta(f"{bas}/zeus-finns-inte-{str(task_id)[:8]}", fetch)
        if status != 404:
            svar["fel"].append(f"en sida som inte finns svarade {status} i stället för 404")
    except Exception as e:
        svar["fel"].append(f"sajten gick inte att kontrollera ({str(e)[:160]})")
    svar["ok"] = not svar["fel"]
    return svar
