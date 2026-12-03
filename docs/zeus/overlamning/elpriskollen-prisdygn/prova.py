"""Check Swedish price dates and the current hour on the frozen Elpriskollen files."""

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
PRICE = re.compile(r"/api/v1/prices/(\d{4})/(\d{2}-\d{2})_(SE[1-4])\.json")
CASES = (
    ("nyar-utc", "UTC", "2026-12-31T23:01:00Z", "2027-01-01", "2027-01-02", "00:00"),
    ("sommartid-natt", "UTC", "2027-03-28T01:15:00Z", "2027-03-28", "2027-03-29", "03:00"),
    ("sommartid-dygn", "America/New_York", "2027-03-28T22:01:00Z", "2027-03-29", "2027-03-30", "00:00"),
    ("vintertid-dygn", "Asia/Tokyo", "2027-10-31T22:01:00Z", "2027-10-31", "2027-11-01", "23:00"),
    ("svensk-normal", "Europe/Stockholm", "2026-12-01T10:00:00Z", "2026-12-01", "2026-12-02", "11:00"),
)


def rows(day, price):
    start = datetime.combine(day, time(), SWEDEN).astimezone(timezone.utc)
    end = datetime.combine(day + timedelta(days=1), time(), SWEDEN).astimezone(timezone.utc)
    while start < end:
        yield {"time_start": start.astimezone(SWEDEN).isoformat(), "SEK_per_kWh": price / 100}
        start += timedelta(hours=1)


def product_bytes(root):
    files = {name: (root / name).read_bytes() for name, _ in STATIC.values()}
    hashes = {f"{sha256(content).hexdigest()}  {name}" for name, content in files.items()}
    pinned = Path(__file__).parent
    if not any(hashes == set((pinned / manifest).read_text().splitlines())
               for manifest in ("fore.sha256", "efter.sha256")):
        raise SystemExit("source bytes do not match the reviewed original or patch")
    return files


def observe(browser, files, case):
    name, zone, now, today, tomorrow, hour = case
    days = {today: 10, tomorrow: 20}
    with browser.new_context(locale="sv-SE", timezone_id=zone, service_workers="block", offline=True) as context:
        context.route_web_socket("**/*", lambda ws: ws.on_message(lambda _: None))
        requested = []

        def intercept(route):
            req = route.request
            url = urlsplit(req.url)
            if req.method != "GET" or url.scheme != "https":
                route.abort()
                return
            if url.hostname == "elpriskollen.invalid" and url.path in STATIC:
                filename, mime = STATIC[url.path]
                route.fulfill(body=files[filename], content_type=f"{mime}; charset=utf-8")
                return
            match = PRICE.fullmatch(url.path)
            if url.hostname == "www.elprisetjustnu.se" and match:
                day = f"{match[1]}-{match[2]}"
                area = match[3]
                requested.append((day, area))
                price = days.get(day, 90) + int(area[-1])
                route.fulfill(json=list(rows(date.fromisoformat(day), price)),
                              headers={"access-control-allow-origin": SITE})
                return
            route.abort()

        context.route("**/*", intercept)
        page = context.new_page()
        page.clock.set_fixed_time(datetime.fromisoformat(now))
        page.goto(SITE + "/", wait_until="domcontentloaded")
        for area in ("SE3", "SE1", "SE2", "SE4"):
            if area != "SE3":
                page.locator("#omrade").select_option(area)
            cards = page.locator("#dagar .dag")
            expect(cards).to_have_count(2)
            expect(page.locator("#dagar")).not_to_have_attribute("aria-busy", "true")
            expect(page.locator("#omrade")).to_have_value(area)
            actual_days = sorted(d for d, a in requested if a == area)
            prices = [cards.nth(i).locator(".ore").first.inner_text() for i in range(2)]
            current = cards.first.locator("li.nu .kl").all_text_contents()
            headings = cards.locator("h2").all_text_contents()
            range_text = page.locator("#idag-spann .spann-text").inner_text()
            expected_prices = [f"{v + int(area[-1])} öre" for v in days.values()]
            expected_range = f"Lägst 00:00 {expected_prices[0]}, högst 00:00 {expected_prices[0]}"
            yield {"case": name, "browser_zone": zone, "area": area, "requested_days": actual_days,
                   "expected_days": [today, tomorrow], "current_hour": current, "expected_hour": hour,
                   "displayed_prices": prices, "expected_prices": expected_prices,
                   "passed": (actual_days == [today, tomorrow] and current == [hour]
                              and prices == expected_prices and headings == ["I dag", "I morgon"]
                              and range_text == expected_range)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("product_root", type=Path)
    args = parser.parse_args()
    if {name for _, name in socket.if_nameindex()} != {"lo"}:
        raise SystemExit("use a loopback-only network namespace")
    files = product_bytes(args.product_root)
    with sync_playwright() as pw:
        with pw.chromium.launch(chromium_sandbox=True) as browser:
            observations = [row for case in CASES for row in observe(browser, files, case)]
    for row in observations:
        print(json.dumps(row, ensure_ascii=False))
    return 0 if all(row["passed"] for row in observations) else 1


if __name__ == "__main__":
    raise SystemExit(main())
