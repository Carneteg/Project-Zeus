"""Repeat the same three-hour charging task on frozen Elpriskollen files."""

import argparse
from datetime import date, datetime, time, timedelta, timezone
from hashlib import sha256
import json
from pathlib import Path
import re
import socket
from urllib.parse import urlsplit
from zoneinfo import ZoneInfo

from playwright.sync_api import expect, sync_playwright


SITE = "https://elpriskollen.invalid"
SWEDEN = ZoneInfo("Europe/Stockholm")
STATIC = {"/": ("index.html", "text/html"), "/app.js": ("app.js", "text/javascript"),
          "/elpris.js": ("elpris.js", "text/javascript"), "/stil.css": ("stil.css", "text/css"),
          "/zeus-besok.js": ("zeus-besok.js", "text/javascript")}
PRICE = re.compile(r"/api/v1/prices/(\d{4})/(\d{2}-\d{2})_SE3\.json")
SPRING = {"00": 3, "01": 6, "03": 9}
FALL = {"01": 3, "02:00+02:00": 6, "02:00+01:00": 9}
FALL_ROWS = (("02:00 (UTC+02:00)", "6 öre", True), ("02:00 (UTC+01:00)", "9 öre", True))
GAP = {"00": 2, "01": 3, "02": None, "03": 4, "04": 20, "05": 21}
CASES = (
    ("sommartid", "2027-03-28T01:30:00Z", SPRING, 23, "00:00–04:00 (6 öre)", "03:00", ()),
    ("forsta-02", "2027-10-31T00:30:00Z", FALL, 25, "01:00–03:00 (6 öre)",
     "02:00 (UTC+02:00)", FALL_ROWS),
    ("andra-02", "2027-10-31T01:30:00Z", FALL, 25, "01:00–03:00 (6 öre)",
     "02:00 (UTC+01:00)", FALL_ROWS),
    ("upprepad-sluttid", "2027-10-31T00:30:00Z", {"00": 3, "01": 6, "02:00+02:00": 9},
     25, "00:00–02:00 (UTC+01:00) (6 öre)", "02:00 (UTC+02:00)",
     (("02:00 (UTC+02:00)", "9 öre", True), ("02:00 (UTC+01:00)", "90 öre", False))),
    ("verklig-lucka", "2027-02-01T02:30:00Z", GAP, 23, "03:00–06:00 (15 öre)", "03:00", ()),
    ("dygnsslut", "2027-02-01T21:30:00Z", {"21": 3, "22": 6, "23": 9},
     24, "21:00–24:00 (6 öre)", "22:00", ()),
)


def fixture(day, prices):
    start = datetime.combine(day, time(), SWEDEN).astimezone(timezone.utc)
    end = datetime.combine(day + timedelta(days=1), time(), SWEDEN).astimezone(timezone.utc)
    quarter = timedelta(minutes=15)
    while start < end:
        local = start.astimezone(SWEDEN)
        key = local.replace(minute=0).isoformat(timespec="minutes")[11:]
        ore = prices.get(key, prices.get(f"{local.hour:02}", 90))
        if ore is not None:
            yield {"time_start": local.isoformat(), "time_end": (start + quarter).astimezone(SWEDEN).isoformat(),
                   "SEK_per_kWh": ore / 100}
        start += quarter


def product_bytes(root, manifest):
    files = {name: (root / name).read_bytes() for name, _ in STATIC.values()}
    fingerprints = {f"{sha256(content).hexdigest()}  {name}" for name, content in files.items()}
    if fingerprints != set(manifest.read_text(encoding="utf-8").splitlines()):
        raise SystemExit("product files do not match the supplied reviewed manifest")
    return files


def observe(browser, files, case, width):
    name, instant, prices, count, window, active, repeated = case
    now = datetime.fromisoformat(instant)
    day = now.astimezone(SWEDEN).date()
    requests = []
    with browser.new_context(locale="sv-SE", timezone_id="Europe/Stockholm",
                             viewport={"width": width, "height": 800},
                             service_workers="block", offline=True) as context:
        context.route_web_socket("**/*", lambda ws: ws.on_message(lambda _: None))

        def intercept(route):
            req = route.request
            url = urlsplit(req.url)
            if req.method == "GET" and url.scheme == "https":
                if url.hostname == "elpriskollen.invalid" and url.path in STATIC:
                    filename, mime = STATIC[url.path]
                    route.fulfill(body=files[filename], content_type=f"{mime}; charset=utf-8")
                    return
                match = PRICE.fullmatch(url.path)
                if url.hostname == "www.elprisetjustnu.se" and match:
                    requested = date.fromisoformat(f"{match[1]}-{match[2]}")
                    requests.append(requested)
                    route.fulfill(status=200 if requested == day else 404,
                                  json=list(fixture(day, prices)) if requested == day else {},
                                  headers={"access-control-allow-origin": SITE})
                    return
            route.abort()

        context.route("**/*", intercept)
        page = context.new_page()
        page.clock.set_fixed_time(now)
        page.goto(SITE + "/", wait_until="domcontentloaded")
        cards = page.locator("#dagar .dag")
        expect(cards).to_have_count(2)
        expect(page.locator("#dagar")).not_to_have_attribute("aria-busy", "true")
        expect(page.locator("#omrade")).to_have_value("SE3")
        today = cards.first
        summary = today.locator(".sammanfattning").inner_text()
        rows = today.locator(".timmar li")
        time_labels = rows.locator(".kl").all_text_contents()
        now_rows = today.locator("li.nu .kl").all_text_contents()
        repeat_labels = {row[0] for row in repeated}
        repeated_display = []
        for i, text in enumerate(time_labels):
            if text in repeat_labels:
                row = rows.nth(i)
                repeated_display.append((text, row.locator(".ore").inner_text(), row.evaluate(
                    "(element) => element.classList.contains('billig')")))
        fits = page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        offsets_fit = today.locator(".kl small").evaluate_all(
            "items => items.every(item => item.scrollWidth <= item.clientWidth)")
        waiting = cards.nth(1).locator(".tom").inner_text()
        passed = (window in summary and rows.count() == count and now_rows == [active] and fits and offsets_fit
                  and tuple(repeated_display) == repeated
                  and sorted(requests) == [day, day + timedelta(days=1)]
                  and waiting == "Morgondagens priser kommer vanligtvis efter klockan 13.")
        return {"fall": name, "tid_utc": instant, "syntetiska_priser": True, "bredd": width, "visat": summary,
                "forvantat_fonster": window, "timrader": rows.count(), "nu": now_rows,
                "upprepad_timme": repeated_display or [text for text in time_labels if text.startswith("02:00")],
                "ryms": fits and offsets_fit, "godkant": passed}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("product_root", type=Path)
    parser.add_argument("--manifest", type=Path, required=True)
    args = parser.parse_args()
    if {name for _, name in socket.if_nameindex()} != {"lo"}:
        raise SystemExit("use a loopback-only network namespace")
    files = product_bytes(args.product_root, args.manifest)
    with sync_playwright() as pw:
        with pw.chromium.launch(chromium_sandbox=True) as browser:
            result = [observe(browser, files, case, width) for width in (360, 1280) for case in CASES]
    for row in result:
        print(json.dumps(row, ensure_ascii=False))
    return 0 if all(row["godkant"] for row in result) else 1


if __name__ == "__main__":
    raise SystemExit(main())
