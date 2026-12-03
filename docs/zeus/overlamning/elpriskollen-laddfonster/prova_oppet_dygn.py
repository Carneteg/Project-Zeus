"""Check the SE2 price and cheapest three-hour window in a tab left open across a Swedish hour boundary."""

import argparse
from datetime import date, datetime, timedelta
import json
from pathlib import Path
import re
import socket
from urllib.parse import urlsplit

from playwright.sync_api import expect, sync_playwright


from prova import SITE, STATIC, SWEDEN, fixture, product_bytes


PRICE = re.compile(r"/api/v1/prices/(\d{4})/(\d{2}-\d{2})_(SE[1-4])\.json")
CASES = (
    ("svenskt-nyar", "2026-12-31T22:59:00+00:00"),
    ("timbyte", "2026-12-14T13:59:00+00:00"),
    ("vintertid", "2027-10-31T00:59:00+00:00"),
)


def test_prices(day, first_day):
    day_index = (day - first_day).days
    price_at_18 = {0: 19, 1: 44, 2: 65}.get(day_index, 90)
    cheapest_start = {0: 5, 1: 9, 2: 13}.get(day_index, 3)
    prices = {f"{hour:02}": (1 if cheapest_start <= hour < cheapest_start + 3 else price_at_18)
              for hour in range(24)}
    return list(fixture(day, prices))


def price_cards(page):
    cards = page.locator("#dagar .dag")
    price_at_18 = page.locator(".kl", has_text="18:00")
    summary = cards.first.locator(".sammanfattning").inner_text()
    match = re.search(r"Billigast tre timmar i rad: (\d\d:\d\d–\d\d:\d\d)", summary)
    return {
        "three_hour_window": match[1] if match else None,
        "area": page.locator("#omrade").input_value(),
        "days": cards.locator("h2").all_text_contents(),
        "today_at_18": cards.first.locator("li").filter(has=price_at_18).locator(".ore").inner_text(),
        "tomorrow_at_18": cards.nth(1).locator("li").filter(has=price_at_18).locator(".ore").inner_text(),
        "current_hour": cards.first.locator("li.nu .kl").all_text_contents(),
    }


def replay(browser, assets, name, start, browser_zone):
    first_day = start.astimezone(SWEDEN).date()
    requested = []
    with browser.new_context(timezone_id=browser_zone, locale="sv-SE", service_workers="block", offline=True) as context:
        def serve(route):
            url = urlsplit(route.request.url)
            if route.request.method == "GET" and url.scheme == "https":
                if url.hostname == "elpriskollen.invalid" and url.path in STATIC:
                    filename, mime = STATIC[url.path]
                    route.fulfill(body=assets[filename], content_type=f"{mime}; charset=utf-8")
                    return
                match = PRICE.fullmatch(url.path)
                if url.hostname == "www.elprisetjustnu.se" and match:
                    day = date.fromisoformat(f"{match[1]}-{match[2]}")
                    requested.append((day.isoformat(), match[3]))
                    route.fulfill(json=test_prices(day, first_day), headers={"access-control-allow-origin": SITE})
                    return
            route.abort()

        context.route("**/*", serve)
        context.route_web_socket("**/*", lambda ws: ws.close())
        page = context.new_page()
        page.clock.install(time=start - timedelta(minutes=1))
        page.clock.pause_at(start)
        page.goto(SITE + "/", wait_until="domcontentloaded")
        page.locator("#omrade").select_option("SE2")
        expect(page.locator("#dagar .dag")).to_have_count(2)
        before = price_cards(page)
        assert before["area"] == "SE2" and before["today_at_18"] == "19 öre"
        assert before["tomorrow_at_18"] == "44 öre" and before["three_hour_window"] == "05:00–08:00"

        request_count = len(requested)
        page.clock.run_for(120_000)
        expect(page.locator("#dagar")).not_to_have_attribute("aria-busy", "true")
        after = price_cards(page)
        now = (start + timedelta(minutes=2)).astimezone(SWEDEN)
        day_changed = now.date() != first_day
        expected_requests = []
        if day_changed:
            expected_requests = [(now.date().isoformat(), "SE2"), ((now.date() + timedelta(days=1)).isoformat(), "SE2")]
        expected = {
            "three_hour_window": "09:00–12:00" if day_changed else "05:00–08:00",
            "today_at_18": "44 öre" if day_changed else "19 öre",
            "tomorrow_at_18": "65 öre" if day_changed else "44 öre",
            "current_hour": now.strftime("%H:00") + (" (UTC+01:00)" if name == "vintertid" else ""),
        }
        subsequent_requests = requested[request_count:]
        passed = (
            after["area"] == "SE2" and after["days"] == ["I dag", "I morgon"]
            and after["three_hour_window"] == expected["three_hour_window"]
            and after["today_at_18"] == expected["today_at_18"]
            and after["tomorrow_at_18"] == expected["tomorrow_at_18"]
            and after["current_hour"] == [expected["current_hour"]]
            and sorted(subsequent_requests) == expected_requests
        )
        print(json.dumps({
            "case": name, "initial": before, "after": after, "expected": expected,
            "subsequent_requests": subsequent_requests, "passed": passed,
        }, ensure_ascii=False), flush=True)
        return passed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--swedish-client", action="store_true", help="Use the domestic client for the public baseline")
    args = parser.parse_args()
    if {name for _, name in socket.if_nameindex()} != {"lo"}:
        raise SystemExit("Use a loopback-only network namespace")
    assets = product_bytes(args.root, args.manifest)
    zone = "Europe/Stockholm" if args.swedish_client else "UTC"
    with sync_playwright() as pw:
        with pw.chromium.launch(chromium_sandbox=True) as browser:
            results = [replay(browser, assets, name, datetime.fromisoformat(start), zone) for name, start in CASES]
    return 0 if all(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
