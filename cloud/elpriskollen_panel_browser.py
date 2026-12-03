"""Collect the public Elpriskollen UI, then replay scripted observations offline."""
import argparse
from datetime import datetime, timedelta, timezone
from hashlib import sha256
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import socket
from uuid import uuid4
from urllib.parse import urljoin, urlsplit

from cloud.elpriskollen_browser import AREAS, CLOCK, ENDPOINT, Network, PRICE_HOSTS, PROFILE, launch_browser, table, highlighted
from cloud.elpriskollen_dom import inspect, visible_text, visible_unit
from cloud.preview_http import bounded_browser_get


HOST = "zeus-elpriskollen.vercel.app"
BASE = "https://" + HOST
MAX_ASSETS = 64
MAX_BODY = 2_000_000
MAX_TOTAL = 12_000_000
STATIC = re.compile(r"/(?:[A-Za-z0-9_-][A-Za-z0-9_.-]*/)*[A-Za-z0-9_-][A-Za-z0-9_.-]*\.(?:m?js|css|ico|png|jpe?g|gif|webp|svg|avif|woff2?|ttf|webmanifest)$", re.I)
HEADERS = {"content-type", "content-security-policy", "x-content-type-options", "referrer-policy",
           "cross-origin-opener-policy", "cross-origin-embedder-policy", "cross-origin-resource-policy"}
DIGEST = re.compile(r"[0-9a-f]{64}")
ID = re.compile(r"[a-z0-9][a-z0-9_-]{0,47}")


def now():
    return datetime.now(timezone.utc).isoformat()


def encode(data):
    return json.dumps(data, sort_keys=True, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode("utf-8")


def digest(content):
    return sha256(content).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def empty_dir(path):
    if path.is_symlink() or (path.exists() and (not path.is_dir() or any(path.iterdir()))):
        raise ValueError("output_directory_must_be_empty")
    path.mkdir(parents=True, exist_ok=True)


class DocumentAssets(HTMLParser):
    def __init__(self):
        super().__init__()
        self.refs = []
        self.base = None

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "base" and attrs.get("href") and self.base is None:
            self.base = attrs["href"]
        if tag in {"script", "img", "source"} and attrs.get("src"):
            self.refs.append(attrs["src"])
        if tag == "link" and attrs.get("href") and set(attrs.get("rel", "").lower().split()) & {
            "stylesheet", "icon", "manifest", "preload", "modulepreload", "apple-touch-icon"
        }:
            self.refs.append(attrs["href"])


def local_key(ref, parent="/"):
    if not isinstance(ref, str) or len(ref) > 400 or any(ord(c) < 33 for c in ref) or "\\" in ref:
        return None
    target = urlsplit(urljoin(BASE + parent, ref))
    if (target.scheme != "https" or target.netloc != HOST or not STATIC.fullmatch(target.path)
            or (target.query and not re.fullmatch(r"(?:v|ver)=[A-Za-z0-9._-]{1,48}", target.query))):
        return None
    return target.path + ("?" + target.query if target.query else "")


def references(path, body):
    if path == "/":
        html = DocumentAssets()
        html.feed(body.decode("utf-8-sig"))
        if html.base and urljoin(BASE + "/", html.base) != BASE + "/":
            raise ValueError("unsupported_document_base")
        return html.refs
    if urlsplit(path).path.endswith(".css"):
        return [r[1] for r in re.findall(r"""url\(\s*(['"]?)([^'"\s)]+)\1\s*\)""", body.decode("utf-8-sig"), re.I)]
    if urlsplit(path).path.endswith((".js", ".mjs")):
        return re.findall(r"""(?:\bfrom\s*|\bimport\s*(?:\(\s*)?)[\x22\x27]((?:\./|\.\./|/)[^\x22\x27\s]+)[\x22\x27]""", body.decode("utf-8-sig"))
    return []


def filtered_headers(headers):
    return {key: value for key, value in headers.items()
            if key in HEADERS and isinstance(value, str) and len(value) < 16_384 and "\r" not in value and "\n" not in value}


def snapshot_fingerprint(manifest):
    return digest(encode({key: manifest[key] for key in ("schema", "origin", "source_kind", "status", "assets")}))


def collect(out, *, get=bounded_browser_get):
    """Only anonymous, bounded static GETs to the registered public product alias."""
    out = Path(out)
    empty_dir(out)
    files = out / "cas"
    files.mkdir()
    source = "public_alias_http" if get is bounded_browser_get else "synthetic_fixture"
    manifest = {"schema": 1, "origin": BASE, "source_kind": source, "started_at": now(),
                "status": "unavailable", "http_status": None, "assets": {}}
    pending = ["/"]
    total = 0
    try:
        while pending:
            key = pending.pop(0)
            if key in manifest["assets"]:
                continue
            if len(manifest["assets"]) >= MAX_ASSETS:
                raise ValueError("asset_limit")
            status, body, headers, cookie = get(HOST, key, {}, MAX_BODY)
            if key == "/":
                manifest["http_status"] = status
            if status != 200:
                manifest["failed_path"] = key
                manifest["failed_http_status"] = status
                raise ValueError("http_unavailable")
            if cookie:
                raise ValueError("cookie_dependent_response")
            if not isinstance(body, bytes) or len(body) > MAX_BODY or not body:
                raise ValueError("invalid_body")
            total += len(body)
            if total > MAX_TOTAL:
                raise ValueError("snapshot_byte_limit")
            headers = filtered_headers(headers)
            if key == "/" and headers.get("content-type", "").split(";")[0].strip().lower() != "text/html":
                raise ValueError("root_is_not_html")
            fingerprint = digest(body)
            (files / fingerprint).write_bytes(body)
            manifest["assets"][key] = {"sha256": fingerprint, "size": len(body), "headers": headers}
            for ref in references(key, body):
                linked = local_key(ref, key)
                if linked and linked not in manifest["assets"] and linked not in pending:
                    pending.append(linked)
                if len(pending) + len(manifest["assets"]) > MAX_ASSETS:
                    raise ValueError("asset_limit")
        # A change in the served HTML or any captured asset during collection invalidates this snapshot.
        for key, entry in manifest["assets"].items():
            status, body, headers, cookie = get(HOST, key, {}, MAX_BODY)
            if status != 200 or cookie or digest(body) != entry["sha256"] or filtered_headers(headers) != entry["headers"]:
                raise ValueError("resources_changed_during_collection")
        manifest["status"] = "available"
    except (ValueError, UnicodeError) as error:
        # Only known program codes or the exception class can be exported.
        code = str(error)
        manifest["reason"] = code if re.fullmatch(r"[a-z_]{1,64}", code) else "invalid_static_resource"
    except Exception as error:
        manifest["reason"] = "public_get_" + type(error).__name__
    manifest["finished_at"] = now()
    manifest["snapshot_sha256"] = snapshot_fingerprint(manifest)
    manifest["manifest_sha256"] = digest(encode(manifest))
    write_json(out / "manifest.json", manifest)
    return manifest


def load_snapshot(directory):
    directory = Path(directory)
    source = directory / "manifest.json"
    if source.is_symlink() or source.stat().st_size > 256_000:
        raise ValueError("invalid_manifest")
    manifest = json.loads(source.read_text(encoding="utf-8"))
    seal = manifest.pop("manifest_sha256", None)
    fingerprint = manifest.get("snapshot_sha256")
    if (seal != digest(encode(manifest)) or fingerprint != snapshot_fingerprint(manifest) or manifest.get("schema") != 1
            or manifest.get("origin") != BASE or manifest.get("source_kind") not in {"public_alias_http", "synthetic_fixture"}
            or manifest.get("status") not in {"available", "unavailable"}):
        raise ValueError("invalid_manifest_identity")
    manifest["manifest_sha256"] = seal
    items = manifest.get("assets")
    if (not isinstance(items, dict) or len(items) > MAX_ASSETS
            or (manifest["status"] == "available" and "/" not in items)):
        raise ValueError("invalid_snapshot_index")
    cache = {}
    total = 0
    if (directory / "cas").is_symlink():
        raise ValueError("invalid_snapshot_store")
    for key, item in items.items():
        if (key != "/" and local_key(key) != key) or not isinstance(item, dict):
            raise ValueError("invalid_snapshot_key")
        sha = item.get("sha256")
        size = item.get("size")
        headers = item.get("headers")
        if (not isinstance(sha, str) or not DIGEST.fullmatch(sha) or type(size) is not int or not 0 < size <= MAX_BODY
                or not isinstance(headers, dict) or filtered_headers(headers) != headers):
            raise ValueError("invalid_resource")
        total += size
        blob = directory / "cas" / sha
        if total > MAX_TOTAL or blob.is_symlink() or not blob.is_file() or blob.stat().st_size != size:
            raise ValueError("invalid_resource_size")
        body = blob.read_bytes()
        if digest(body) != sha:
            raise ValueError("snapshot_content_changed")
        cache[key] = (200, body, headers, False)
    return manifest, cache

def validate_scenarios(scenarios):
    fields = {"id", "area", "mobile", "mode", "reload"}
    ids = set()
    if not isinstance(scenarios, list) or not 1 <= len(scenarios) <= 5:
        raise ValueError("one_to_five_scenarios_required")
    for item in scenarios:
        if (not isinstance(item, dict) or set(item) != fields or not isinstance(item["id"], str)
                or not ID.fullmatch(item["id"]) or item["id"] in ids or item["area"] not in AREAS
                or item["mode"] not in {"prices", "missing", "network"}
                or type(item["mobile"]) is not bool or type(item["reload"]) is not bool):
            raise ValueError("invalid_scenario")
        ids.add(item["id"])


def published_list(page):
    """Read labelled day sections and the actual text of each displayed price in the published interface."""
    days = inspect(page, """
      const sections = [...document.querySelectorAll('#dagar > section.dag')];
      return sections.map(e => ({
        title: textOf(e.querySelector('h2')), summary: textOf(e.querySelector('p.sammanfattning')),
        missing: textOf(e.querySelector('p.tom')), rows: [...e.querySelectorAll('ol.timmar > li')].map(li => ({
          hour: textOf(li.querySelector('.kl')), value: textOf(li.querySelector('.ore'))
        }))
      }));
    """, None)
    if len(days) != 2 or [d["title"] for d in days] != ["I dag", "I morgon"]:
        return None
    today, tomorrow = days
    prices = {}
    for row in today["rows"]:
        hour = re.fullmatch(r"([01][0-9]|2[0-3]):00", row["hour"])
        price = re.fullmatch(r"([−+-]?\d+(?:[,.]\d+)?)\s*öre", row["value"], re.I)
        if not hour or not price or str(int(hour[1])) in prices:
            return None
        prices[str(int(hour[1]))] = float(price[1].replace(",", ".").replace("−", "-"))
    block = re.search(r"Billigast tre timmar i rad:\s*(\d{2}):00\s*[–-]\s*(\d{2}):00", today["summary"], re.I)
    hours = []
    if block:
        start, end = int(block[1]), int(block[2])
        if 0 <= start <= 21 and end - start == 3:
            hours = list(range(start, end))
    return {"today_hours": len(prices), "tomorrow_hours": len(tomorrow["rows"]),
            "price_at_18": prices.get("18"), "today_prices": prices,
            "window_hours": hours, "window_evidence_method": "visible_day_summary",
            "window_marking_visible": None,
            "unit_visible": bool(re.search(r"öre\s*/\s*kwh", today["summary"], re.I)),
            "tomorrow_notice": tomorrow["missing"], "source_profile": "publicerade_dagslistor"}


def snapshot_frame(page, out, participant, step):
    body = page.locator("body")
    text = body.inner_text(timeout=3000)
    aria = body.aria_snapshot(timeout=3000)
    unit = visible_unit(page, r"öre\s*/\s*kWh")
    if not unit:
        headings = visible_text(page, "h1,h2,caption,th,[role=heading]")
        unit = bool(re.search(r"öre\s*/\s*kwh", headings, re.I))
    today = table(page, PROFILE["today"], PROFILE)
    tomorrow = table(page, PROFILE["tomorrow"], PROFILE)
    rendered = {"today_hours": len(today), "tomorrow_hours": len(tomorrow),
                "price_at_18": today[18][0] if 18 in today else None,
                "today_prices": {str(h): row[0] for h, row in today.items() if isinstance(h, int)},
                "window_hours": [h for h, (_, row) in today.items() if isinstance(h, int) and row["window"][0]],
                "window_evidence_method": "table_row_markings", "source_profile": "timtabeller",
                "unit_visible": unit,
                "tomorrow_notice": visible_text(page, PROFILE["missing"])}
    rendered["window_marking_visible"] = bool(rendered["window_hours"]) and highlighted(today, "window", set(rendered["window_hours"]))
    if not today:
        rendered = published_list(page) or rendered
    page.evaluate("window.scrollTo(0,0)")
    name = f"{participant}-{step}.png"
    page.screenshot(path=str(out / name), timeout=6000, animations="disabled")
    box = page.evaluate("({viewport: innerWidth, content: document.documentElement.scrollWidth})")
    landmarks = page.locator("h1,h2,h3,table,[role=table],[role=grid]").evaluate_all(
        "xs => xs.slice(0,12).map(e => ({tag:e.tagName.toLowerCase(), id:e.id.slice(0,64),"
        "name:(e.getAttribute('aria-label')||e.querySelector('caption')?.innerText||"
        "(e.matches('h1,h2,h3')?e.innerText:'')).slice(0,120),rows:e.rows?.length||0}))"
    )
    return {"step": step, "observed_at": now(), "aria": aria[:12000], "text": text[:12000], "landmarks": landmarks,
            "rendered": rendered, "content_truncated": len(aria) > 12000 or len(text) > 12000, "viewport": box,
            "screenshot": name, "screenshot_sha256": digest((out / name).read_bytes())}


def run_participant(browser, cache, scenario, out):
    mobile = scenario["mobile"]
    context = browser.new_context(locale="sv-SE", timezone_id="Europe/Stockholm", service_workers="block",
                                  viewport={"width": 360 if mobile else 1280, "height": 844 if mobile else 800},
                                  is_mobile=mobile, has_touch=mobile, accept_downloads=False)
    problems = []
    network = {"beacons_blocked": 0, "unexpected_blocked": 0, "missing_assets": 0}
    observation = {"selected_area": None, "reloaded": False, "area_after_reload": None,
                   "network": network, "frames": [], "problems": problems}

    def frozen_get(host, path, headers, maximum):
        if host != HOST or path not in cache:
            network["missing_assets"] += 1
            raise ValueError("asset_not_in_snapshot")
        return cache[path]

    net = Network(BASE, scenario["mode"], CLOCK.date(), frozen_get)

    def intercept(route):
        request = route.request
        target = urlsplit(request.url)
        if request.method == "POST" and request.url == ENDPOINT:
            network["beacons_blocked"] += 1
        elif (request.method != "GET" or target.scheme != "https"
              or target.netloc not in {HOST, *PRICE_HOSTS}):
            network["unexpected_blocked"] += 1
        net.route(route)

    def block_socket(ws):
        network["unexpected_blocked"] += 1
        # A routed socket stays local unless connect_to_server() is called.
        # Closing synchronously during its handshake deadlocks Playwright's dispatcher.
        ws.on_message(lambda _: None)

    def add_frame(page, step):
        observation["frames"].append(snapshot_frame(page, out, scenario["id"], step))

    def area_state(control):
        values = control.evaluate("(e) => [e.value, e.selectedOptions[0]?.innerText || '']")
        areas = {word for value in values for word in re.findall(r"\bSE[1-4]\b", value, re.I)}
        return next(iter(areas)).upper() if len(areas) == 1 else None

    try:
        context.route_web_socket("**/*", block_socket)
        context.route("**/*", intercept)
        page = context.new_page()
        page.set_default_timeout(3000)
        page.on("pageerror", lambda _: problems.append("page_error") if "page_error" not in problems else None)
        page.clock.set_fixed_time(CLOCK)
        page.goto(BASE + "/", wait_until="networkidle", timeout=12000)
        if not net.page_available:
            raise ValueError("document_unavailable")
        add_frame(page, "start")
        # Scripted, observable choice through the named public UI. No product internals or stored facit.
        controls = page.get_by_role("combobox")
        matches = []
        for control in controls.all()[:12]:
            if not control.is_visible() or control.evaluate("e => e.tagName") != "SELECT":
                continue
            choices = control.locator("option").evaluate_all(
                "xs => xs.map(x => ({value: x.value, label: x.label, disabled: x.disabled}))"
            )
            options = [opt for opt in choices if not opt["disabled"]
                       and re.search(r"\b" + scenario["area"] + r"\b", opt["label"], re.I)]
            if len(options) == 1:
                matches.append((control, options[0]["value"]))
        if len(matches) == 1:
            control, value = matches[0]
            control.select_option(value=value)
            page.wait_for_load_state("networkidle")
            observation["selected_area"] = area_state(control)
            if observation["selected_area"] != scenario["area"]:
                problems.append("area_selection_unconfirmed")
            add_frame(page, "area")
        else:
            problems.append("area_control_unavailable_or_ambiguous")
        if scenario["reload"]:
            page.close()
            page = context.new_page()
            page.set_default_timeout(3000)
            page.clock.set_fixed_time(CLOCK)
            page.goto(BASE + "/", wait_until="networkidle", timeout=12000)
            observation["reloaded"] = True
            returned = page.get_by_role("combobox")
            if returned.count() == 1:
                observation["area_after_reload"] = area_state(returned)
            add_frame(page, "reload")
    except Exception as error:
        # Keep the existing frames as observations if an interaction or accessibility snapshot failed.
        problems.append("browser_" + type(error).__name__)
    finally:
        context.close()
    if net.unavailable and "asset_unavailable" not in problems:
        problems.append("asset_unavailable")
    if net.beacons and not all(net.beacons):
        problems.append("unexpected_beacon_payload")
    if network["unexpected_blocked"]:
        problems.append("unexpected_network_blocked")
    observation["price_requests"] = len(net.attempted)
    observation["tomorrow_404_areas"] = sorted(area for day, area in net.missing
                                               if day == CLOCK.date() + timedelta(days=1))
    observation["client_beacons_valid"] = all(net.beacons) if net.beacons else None
    return {"id": scenario["id"], "status": "incomplete" if problems else "observed", "observation": observation}


def replay(snapshot, scenarios, out, *, launch=None):
    """No production fetches, external browser traffic or customer judgements during replay."""
    validate_scenarios(scenarios)
    manifest, cache = load_snapshot(snapshot)
    out = Path(out)
    empty_dir(out)
    result = {"schema": 1, "run_id": str(uuid4()), "source_kind": manifest["source_kind"], "status": "incomplete",
              "snapshot_sha256": manifest["snapshot_sha256"], "started_at": now(),
              "product_release_verified": False, "price_input": "local_1218_fixture",
              "participants": []}
    try:
        if manifest["status"] != "available":
            result["reason"] = manifest.get("reason", "snapshot_unavailable")
        else:
            # Browser routing does not cover every transport. An OS-isolated loopback-only
            # network is required for public page code, including WebRTC and browser services.
            if launch is not None and manifest["source_kind"] != "synthetic_fixture":
                raise ValueError("custom_launch_for_fixture_only")
            if launch is None and (not hasattr(socket, "if_nameindex")
                                   or {name for _, name in socket.if_nameindex()} != {"lo"}):
                raise ValueError("offline_network_namespace_required")
            from playwright.sync_api import sync_playwright
            with sync_playwright() as pw:
                browser = (launch or launch_browser)(pw)
                try:
                    for case in scenarios:
                        result["participants"].append(run_participant(browser, cache, case, out))
                finally:
                    browser.close()
            if all(item["status"] == "observed" for item in result["participants"]):
                result["status"] = "observed"
    except Exception as error:
        code = str(error)
        if "No usable sandbox" in code or "Failed to move to new namespace" in code:
            result["reason"] = "chromium_process_sandbox_unavailable"
        else:
            result["reason"] = code if re.fullmatch(r"[a-z_]{1,70}", code) else "runner_" + type(error).__name__
    completed = {item["id"] for item in result["participants"]}
    result["participants"].extend({"id": item["id"], "status": "incomplete", "observation": None}
                                  for item in scenarios if item["id"] not in completed)
    result["finished_at"] = now()
    write_json(out / "report.json", result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    capture = commands.add_parser("collect")
    capture.add_argument("--out", type=Path, required=True)
    observe = commands.add_parser("replay")
    observe.add_argument("--snapshot", type=Path, required=True)
    observe.add_argument("--scenarios", type=Path, required=True)
    observe.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "collect":
        result = collect(args.out)
    else:
        cases = json.loads(args.scenarios.read_text(encoding="utf-8"))
        if not isinstance(cases, list) or len(cases) != 5:
            parser.error("Panelen kräver fem scenarier")
        result = replay(args.snapshot, cases, args.out)
    brief = {key: result[key] for key in ("status", "source_kind", "snapshot_sha256")}
    if args.command == "collect":
        brief.update(http_status=result["http_status"], resources=len(result["assets"]), reason=result.get("reason"))
    print(json.dumps(brief))
    return 0 if result["status"] in {"observed", "available"} else 2


if __name__ == "__main__":
    raise SystemExit(main())
