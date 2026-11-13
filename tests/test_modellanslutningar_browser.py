"""Built Cockpit, real browser, intercepted Supabase. No production requests.

Run in CI with ZEUS_KRAV_WEBBLASARE=1 ZEUS_WEBBLASARKANAL=chrome.
Screenshots are test fixtures with synthetic data, never production evidence.
"""
from datetime import datetime, timezone
import importlib.util
import os
from pathlib import Path
import unittest
from urllib.parse import urlparse

from tests.test_cockpit_live import STUB as COCKPIT_STUB

ROOT = Path(__file__).resolve().parents[1]
REQUIRED = os.environ.get("ZEUS_KRAV_WEBBLASARE") == "1"
HAS_PLAYWRIGHT = importlib.util.find_spec("playwright") is not None
ID = "00000000-0000-4000-8000-000000009273"
STUB = COCKPIT_STUB.replace("export function createClient(){", "function baseClient(){") + r"""
window.__maCalls=[];window.__maReceipts={};window.__maError=false;
window.__maRow={id:'00000000-0000-4000-8000-000000009273',provider:'moonshot',model:'Kimi verifierad modell',
 access_path:'vaxel',workspace:'zeus',status:'unavailable',reason:'quota',provider_reason:'quota',
 provider_reset_at:'2026-11-09T08:00:00Z',owner_reason:null,owner_reset_at:null,owner_balance:null,
 assumption:'Återställningstid från leverantören används med en minuts marginal.',
 last_success_at:'2026-11-08T10:00:00Z',detected_at:'2026-11-08T12:00:00Z',next_probe_at:'2026-11-09T08:01:00Z',
 active_fallback:{provider:'mistral',model:'Verifierad granskare',task_id:'fixture-task'},fallback_work_status:'running',affected_tasks:[{id:'fixture-task',title:'Granska exakt kodversion',status:'running'}],
 blocked_step:null,version:1};
export function createClient(){const client=baseClient(),rpc=client.rpc.bind(client);
 client.rpc=async(n,a)=>{
  if(n==='zeus_modellanslutningar_lista')return window.__maError?{data:null,error:{message:'Testat läsfel'}}:
   {data:{connections:[JSON.parse(JSON.stringify(window.__maRow))]},error:null};
  if(n!=='zeus_modellanslutning_atgard')return rpc(n,a);
  window.__maCalls.push(JSON.parse(JSON.stringify(a)));
  if(window.__maReceipts[a.p_request_id])return {data:window.__maReceipts[a.p_request_id],error:null};
  const r=window.__maRow;
  if(window.__maRejectOnce){const reason=window.__maRejectOnce;window.__maRejectOnce=null;return {data:{id:r.id,request_id:a.p_request_id,accepted:false,reason},error:null};}
  if(a.p_version!==r.version)return {data:{id:r.id,request_id:a.p_request_id,accepted:false,reason:'stale_version'},error:null};
  if(a.p_action==='pause'){r.status='paused';r.next_probe_at=null;}
  if(a.p_action==='resume'||a.p_action==='refilled'||a.p_action==='probe_now'){r.status='ready_to_probe';r.next_probe_at=new Date().toISOString();}
  if(a.p_action==='refilled')r.owner_balance=a.p_balance;
  if(a.p_action==='reason')r.owner_reason=a.p_reason;
  if(a.p_action==='reset_at'){r.owner_reset_at=a.p_reset_at;r.next_probe_at=a.p_reset_at;}
  if(a.p_action==='reset_unknown'){r.owner_reset_at=null;r.next_probe_at=null;}
  r.version++;
  const receipt={id:r.id,request_id:a.p_request_id,accepted:true,version:r.version};
  window.__maReceipts[a.p_request_id]=receipt;
  if(window.__maTransportOnce){window.__maTransportOnce=false;throw new Error('Simulerat okänt transportutfall');}
  return {data:receipt,error:null};
 };return client;}
"""


@unittest.skipUnless(HAS_PLAYWRIGHT or REQUIRED, "Playwright saknas; körs obligatoriskt i CI")
class ModelConnectionsBrowser(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from playwright.sync_api import sync_playwright
        cls.playwright = sync_playwright().start()
        try:
            channel = os.environ.get("ZEUS_WEBBLASARKANAL", "").strip()
            binary = os.environ.get("ZEUS_WEBBLASARE_BINAR", "").strip()
            cls.browser = cls.playwright.chromium.launch(headless=True,
                **({"channel": channel} if channel else {}), **({"executable_path": binary} if binary else {}))
        except Exception as exc:
            cls.playwright.stop()
            if REQUIRED:
                raise
            raise unittest.SkipTest(f"Chromium saknas: {exc}")
        cls.html = (ROOT / "sites-admin/v3/index.html").read_bytes()
        cls.parity = (ROOT / "sites-admin/v3/PARITET.json").read_bytes()
        cls.output = ROOT / "test-results/modellanslutningar"
        cls.output.mkdir(parents=True, exist_ok=True)

    @classmethod
    def tearDownClass(cls):
        cls.browser.close()
        cls.playwright.stop()

    def page(self, width=1280):
        context = self.browser.new_context(viewport={"width": width, "height": 1000},
                                           color_scheme="light", timezone_id="America/Los_Angeles")
        self.addCleanup(context.close)
        page = context.new_page()
        page.clock.set_fixed_time(datetime(2026, 11, 8, 18, tzinfo=timezone.utc))
        errors = []
        page.on("pageerror", lambda e: errors.append(str(e)))

        def respond(route):
            url = urlparse(route.request.url)
            if url.hostname == "esm.sh":
                return route.fulfill(content_type="application/javascript", body=STUB)
            if url.hostname == "kommandobryggan.test" and url.path == "/v3/":
                return route.fulfill(content_type="text/html", body=self.html)
            if url.hostname == "kommandobryggan.test" and url.path == "/v3/PARITET.json":
                return route.fulfill(content_type="application/json", body=self.parity)
            return route.abort()

        page.route("**/*", respond)
        page.goto("https://kommandobryggan.test/v3/#cockpit")
        page.click('#fkModeller > summary')
        page.wait_for_selector(".ma-card")
        return page, errors

    def refresh(self, page):
        page.click("[data-ma-refresh]")

    def test_desktop_mobile_sources_actions_and_no_overflow(self):
        for width in (1280, 390):
            with self.subTest(width=width):
                page, errors = self.page(width)
                card = page.locator(".ma-card")
                self.assertIn("Arbetet fortsätter med reservmodell", card.inner_text())
                for title in ("Leverantörens uppgifter", "Din uppgift", "Zeus antagande", "Saldo: Okänt"):
                    self.assertIn(title, card.inner_text())
                page.click(".ma-edit > summary")
                for action in ("reason", "refilled", "reset_at", "reset_unknown", "probe_now", "pause"):
                    self.assertTrue(card.locator(f'[data-ma-action="{action}"]').is_visible())
                self.assertTrue(page.evaluate("document.documentElement.scrollWidth<=innerWidth+1"))
                self.assertEqual(card.evaluate("e=>getComputedStyle(e).borderTopStyle"), "solid", "CSS is built into deployed HTML")
                card.screenshot(path=str(self.output / f"card-{width}.png"))
                self.assertEqual(errors, [])

    def test_refilled_probe_pause_and_verification_evidence(self):
        page, errors = self.page()
        page.click(".ma-edit > summary")
        page.fill('[data-ma-field="balance"]', "123.50")
        page.click('[data-ma-action="refilled"]')
        page.wait_for_function("document.querySelector('.ma-state').textContent==='Redo att provas'")
        self.assertNotIn("Tillgänglig efter kontrollprov", page.locator(".ma-card").inner_text())
        self.assertEqual(page.evaluate("window.__maCalls[0].p_balance"), 123.5)
        page.click('[data-ma-action="probe_now"]')
        page.wait_for_function("window.__maCalls.length===2 && !document.querySelector('[data-ma-action=probe_now]').disabled")
        self.assertEqual(page.locator(".ma-state").inner_text(), "Redo att provas")
        page.click('[data-ma-action="pause"]')
        page.wait_for_function("document.querySelector('.ma-state').textContent==='Manuellt pausad'")
        self.assertTrue(page.locator('[data-ma-action="probe_now"]').is_disabled())
        self.assertIn("Väntar på återaktivering", page.locator(".ma-card").inner_text())
        page.click('[data-ma-action="resume"]')
        page.wait_for_function("document.querySelector('.ma-state').textContent==='Redo att provas'")
        page.evaluate("window.__maRow.status='available';window.__maRow.last_success_at='2026-11-08T10:00:00Z'")
        self.refresh(page)
        page.wait_for_function("document.querySelector('.ma-state').textContent.includes('saknar kontrollkvitto')")
        page.evaluate("window.__maRow.last_success_at='2026-11-08T13:00:00Z'")
        self.refresh(page)
        page.wait_for_function("document.querySelector('.ma-state').textContent==='Tillgänglig efter kontrollprov'")
        self.assertEqual(errors, [])

    def test_swedish_schedule_and_unknown_transport_reuses_request(self):
        page, errors = self.page(390)
        page.click(".ma-edit > summary")
        page.fill('[data-ma-field="reset_at"]', "2026-11-09T09:00")
        page.click('[data-ma-action="reset_at"]')
        page.wait_for_function("window.__maCalls.length===1 && !document.querySelector('[data-ma-action=reset_at]').disabled")
        self.assertEqual(page.evaluate("window.__maCalls[0].p_reset_at"), "2026-11-09T08:00:00.000Z")
        page.evaluate("window.__maTransportOnce=true")
        page.click('[data-ma-action="pause"]')
        page.wait_for_function("document.querySelector('.ma-message').textContent.includes('utfall kunde inte bekräftas')")
        self.refresh(page)
        page.wait_for_function("document.querySelector('.ma-state').textContent==='Manuellt pausad'")
        page.get_by_role("button", name="Kontrollera tidigare begäran", exact=True).click()
        page.wait_for_function("document.querySelector('.ma-message').textContent==='Pausen har registrerats.'")
        calls = page.evaluate("window.__maCalls")
        self.assertEqual(len(calls), 3)
        self.assertEqual(calls[1], calls[2], "uncertain pause repeats exact payload, not a new operation")
        self.assertEqual(errors, [])

    def test_historical_fallback_is_not_shown_as_running(self):
        page, errors = self.page()
        page.evaluate("window.__maRow.fallback_work_status='completed';window.__maRow.affected_tasks[0].status='completed'")
        self.refresh(page)
        page.wait_for_function("document.querySelector('.ma-progress').textContent.startsWith('Reservmodellens uppdrag är avslutat')")
        self.assertNotIn("Arbetet fortsätter", page.locator(".ma-card").inner_text())
        page.evaluate("window.__maRow.fallback_work_status=null")
        self.refresh(page)
        page.wait_for_function("document.querySelector('.ma-progress').textContent.startsWith('Fortsatt arbete är inte verifierat')")
        self.assertEqual(errors, [])

    def test_invalid_or_past_reset_does_not_lock_other_actions(self):
        page, errors = self.page()
        page.click(".ma-edit > summary")
        page.fill('[data-ma-field="reset_at"]', "2026-11-08T18:00")
        page.click('[data-ma-action="reset_at"]')
        page.wait_for_function("document.querySelector('.ma-message').textContent.includes('Ange en tid framåt')")
        self.assertEqual(page.evaluate("window.__maCalls.length"), 0)
        page.fill('[data-ma-field="reset_at"]', "2026-11-09T09:00")
        page.evaluate("window.__maRejectOnce='reset_in_past'")
        page.click('[data-ma-action="reset_at"]')
        page.wait_for_function("window.__maCalls.length===1 && !document.querySelector('[data-ma-action=pause]').disabled")
        page.click('[data-ma-action="pause"]')
        page.wait_for_function("document.querySelector('.ma-state').textContent==='Manuellt pausad'")
        self.assertEqual(page.evaluate("window.__maCalls[1].p_action"), "pause")
        self.assertEqual(errors, [])

    def test_service_error_and_blocked_step_are_visible(self):
        page, errors = self.page(390)
        page.evaluate("window.__maRow.blocked_step='Granskningen saknar oberoende behörig reservmodell';window.__maRow.active_fallback=null")
        self.refresh(page)
        page.wait_for_function("document.querySelector('.ma-progress').textContent.startsWith('Blockerat steg:')")
        page.evaluate("window.__maError=true")
        self.refresh(page)
        page.wait_for_selector(".ma-error")
        self.assertIn("Visar uppgifter lästa", page.locator(".ma-error").inner_text())
        self.assertNotIn("Inga drabbade anslutningar", page.locator("#modellanslutningar").inner_text())
        page.click(".ma-edit > summary")
        self.assertTrue(page.locator('[data-ma-action="probe_now"]').is_disabled())
        page.locator("#modellanslutningar").screenshot(path=str(self.output / "read-error-390.png"))
        self.assertEqual(errors, [])


if __name__ == "__main__":
    unittest.main()
