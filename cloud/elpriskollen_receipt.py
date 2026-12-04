"""Verify the native visit beacon of one pinned Elpriskollen deployment."""
from hashlib import sha256
import json
import re
from secrets import token_hex
from urllib.parse import unquote, urlsplit
from uuid import UUID

from cloud.elpriskollen_browser import CLOCK, ENDPOINT, Network, launch_browser, origin, settle, unique_fields
from cloud.preview_http import _bounded_request, bounded_browser_get

SOURCE = "zeus-helhetsprov-v1"
MARKER = re.compile(r"[a-f0-9]{32}\.[a-f0-9]{64}")


def new_marker(lease):
    lease = str(UUID(str(lease)))
    return sha256(lease.encode()).hexdigest()[:32] + "." + token_hex(32)


def forward_beacon(origin_url, body):
    """Send only the captured native POST, without redirects or visitor headers."""
    endpoint = urlsplit(ENDPOINT)
    status, _, policy, cookie = _bounded_request(
        endpoint.hostname, endpoint.path,
        {"Content-Type": "text/plain", "Origin": origin_url},
        1024, method="POST", body=body, methods=("POST",), browser_headers=True,
    )
    return status == 204 and not cookie and policy.get("access-control-allow-origin") in ("*", origin_url)


class ReceiptNetwork(Network):
    def __init__(self, base, marker, get, forward):
        self.probe_utm = {"source": SOURCE, "content": marker}
        self.probe_path = f"/?utm_source={SOURCE}&utm_content={marker}"
        self.forward = forward
        self.forwarded = 0

        def get_without_nonce(host, path, headers, maximum):
            # Keep the challenge out of the hosting provider's GET and asset logs.
            return get(host, "/" if path == self.probe_path else path, headers, maximum)

        super().__init__(base, "fixture", CLOCK.date(), get_without_nonce)

    def route(self, route):
        request = route.request
        if request.url != ENDPOINT or request.method != "POST":
            navigation = request.resource_type == "document" and request.url == self.base + self.probe_path
            if not navigation and self.probe_utm["content"] in unquote(request.url):
                self.private_request = True
                return route.abort()
            if request.resource_type == "document" and not navigation:
                self.unavailable = True
                return route.abort()
            return super().route(route)

        observed = False
        try:
            headers = request.all_headers()
            raw = (request.post_data or "").encode("utf-8")
            if len(raw) > 4096:
                raise ValueError("oversized beacon")
            body = json.loads(raw, object_pairs_hook=unique_fields)
            if (request.resource_type == "ping" and headers.get("origin") == self.base
                    and not headers.get("cookie") and not self.beacons
                    and body.get("projekt") == "elpriskollen" and body.get("typ") == "sidvisning"
                    and body.get("url") == self.base + self.probe_path
                    and body.get("utm") == self.probe_utm and body.get("referrer") in (None, "")
                    and body.get("klick_id") is None
                    and set(body) <= {"projekt", "typ", "url", "referrer", "utm", "klick_id"}):
                # Lookup of the independently stored row is a separate step.
                self.forwarded += 1
                observed = self.forward(headers["origin"], raw) is True
        except Exception:
            self.unavailable = True
        self.beacons.append(observed)
        return route.fulfill(status=204, headers={"access-control-allow-origin": "*"})


def probe_native_beacon(deployment_url, marker, *, get=bounded_browser_get, forward=forward_beacon,
                        launch=launch_browser):
    """Send at most one exact fixture beacon, produced by the real page in Chromium."""
    if not isinstance(marker, str) or not MARKER.fullmatch(marker):
        return False
    try:
        from playwright.sync_api import sync_playwright
        base = origin(deployment_url)
        net = ReceiptNetwork(base, marker, get, forward)
        with sync_playwright() as pw:
            browser = launch(pw)
            context = browser.new_context(viewport={"width": 360, "height": 780}, timezone_id="Europe/Stockholm",
                                          locale="sv-SE", service_workers="block")
            context.route_web_socket("**/*", lambda ws: ws.close())
            context.route("**/*", net.route)
            page = context.new_page()
            page.goto(base + net.probe_path, wait_until="domcontentloaded", timeout=10000)
            settle(page)
            return (net.page_available and net.page_visits == 1 and net.forwarded == 1 and net.beacons == [True]
                    and page.url == base + net.probe_path and not context.cookies() and not net.server_cookie
                    and not net.private_request and not net.unavailable and not net.external_assets)
    except Exception:
        return False

def verify_receiver(report, observation, token, rpc, browser, observer, now):
    """Use one server-armed native event between two trusted observations."""
    release = report["release"]
    scope = ("deployment_id", "deployment_url", "alias", "team_id", "project_id", "repo_id", "sha")
    if (report["code"] != "mottagarkvitto_saknas"
            or any(release.get(field) != getattr(observation, field) for field in scope)):
        return report
    current = observer.observe()
    if current != observation:
        return report
    marker = new_marker(token["p_lease"])
    armed = rpc("zeus_besok_prov_forbered_393", token | {
        "p_release": {key: value for key, value in release.items() if key != "after_at"},
        "p_markor": marker,
    })
    if not isinstance(armed, dict) or armed.get("code") != "armed":
        return report
    receipt = str(UUID(str(armed["kvitto_id"])))
    sent = browser(release["deployment_url"], marker)
    if sent is None:
        return None
    if not sent or observer.recheck(current) != observation:
        return report
    release = release | {"after_at": now()}
    found = rpc("zeus_besok_prov_las_393", token | {"p_kvitto": receipt, "p_release": release})
    if not isinstance(found, dict) or found.get("code") != "received" or found.get("kvitto_id") != receipt:
        return report
    details = [
        row | {"status": "pass", "detail": "Rätt release gav exakt en mottagarrad från det observerade Chromium-beaconet. "
                                          "De separata klientproven styrkte integriteten och sidfotens källänk."}
        if row["id"] == "K4" else row for row in report["fynd"]
    ]
    return report | {"code": "produktprov_klart", "fynd": details, "release": release, "kvitto_id": receipt,
                     "nasta": "Lämna de fem versionsbundna provutfallen till den ordinarie leveransattesten."}
