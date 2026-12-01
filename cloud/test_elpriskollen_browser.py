"""Headless Chromium accepts the fixture, detects independent mutations and performs no writes."""
from datetime import datetime
import json
import shutil
import unittest

from cloud import elpriskollen_browser as probe

try:
    from playwright.sync_api import sync_playwright
except ImportError:
    sync_playwright = None


HTML = """<!doctype html><html lang="sv"><meta name="viewport" content="width=device-width, initial-scale=1">
<style>tr.billigast{color:green}tr.billigaste-fonster{font-weight:bold}tr.aktuell{background:gold}</style>
<select></select><h1>Timpris i öre/kWh</h1><p role="alert"></p><p role="status"></p><main></main>
<footer><a href="https://elprisetjustnu.se">Elprisetjustnu.se</a></footer>
<script>
const select=document.querySelector('select'), alertBox=document.querySelector('[role=alert]'),
  statusBox=document.querySelector('[role=status]'), main=document.querySelector('main');
for (const area of ['SE1','SE2','SE3','SE4']) select.add(new Option(area,area));
select.value=localStorage.getItem('area')||'SE3';
navigator.sendBeacon('https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/besok',
  new Blob([JSON.stringify({projekt:'elpriskollen',typ:'sidvisning',url:location.origin+'/'})],{type:'text/plain'}));
async function show() {
  main.replaceChildren(); alertBox.textContent=''; statusBox.textContent='';
  for (const [offset,id] of [[0,'idag'],[1,'imorgon']]) {
    const d=new Date(); d.setDate(d.getDate()+offset);
    const y=d.getFullYear(),m=String(d.getMonth()+1).padStart(2,'0'), day=String(d.getDate()).padStart(2,'0');
    try {
      const response=await fetch('https://www.elprisetjustnu.se/api/v1/prices/'+y+'/'+m+'-'+day+'_'+select.value+'.json');
      if(offset===1 && response.status===404){statusBox.textContent='Morgondagens priser kommer efter kl. 13.';continue;}
      if(!response.ok) throw Error();
      const records=await response.json(), sums=Array.from({length:24},()=>[]);
      for (const x of records) sums[new Date(x.time_start).getHours()].push(x.SEK_per_kWh*100);
      const avg=sums.map(s=>s.reduce((a,b)=>a+b,0)/s.length);
      const cheap=Array.from(avg.keys()).sort((a,b)=>avg[a]-avg[b]).slice(0,3);
      let first=0, cost=Infinity;
      for(let i=0;i<22;i++) {
        const c=avg[i]+avg[i+1]+avg[i+2]; if(c<cost){cost=c;first=i;}
      }
      const container=document.createElement('section'); container.id=id;
      const body=document.createElement('tbody'), table=document.createElement('table');
      for (let h=0;h<24;h++){
        const row=body.insertRow(), hour=row.insertCell(), price=row.insertCell();
        hour.className='timme';hour.textContent=String(h).padStart(2,'0')+':00';
        price.className='pris';price.textContent=avg[h].toFixed(1);
        if(cheap.includes(h)) row.classList.add('billigast');
        if(h>=first && h<first+3) row.classList.add('billigaste-fonster');
        if(offset===0 && h===d.getHours()) row.classList.add('aktuell');
      }
      table.append(body); container.append(table);main.append(container);
    } catch {alertBox.textContent='Kunde inte hämta priserna. Försök igen.';}
  }
}
select.onchange=()=>{localStorage.setItem('area',select.value);show()};show();
</script></html>"""


def assets(html, live_ok=True):
    def get(host, path, headers, maximum):
        if host == "example-frozen.vercel.app":
            return 200, html.encode(), {"content-type": "text/html;charset=UTF-8"}, False
        if host in probe.PRICE_HOSTS:
            if not live_ok:
                return 503, b"", {}, False
            match = probe.PRICE_PATH.fullmatch(path)
            year, month, day, area = match.groups()
            date = datetime.strptime(year + month + day, "%Y%m%d").date()
            return (200, json.dumps(probe.fixture(date, area)).encode(),
                    {"access-control-allow-origin":"*","content-type":"application/json"}, False)
        raise AssertionError("Unexpected outbound GET")
    return get


@unittest.skipUnless(sync_playwright and shutil.which("chromium"), "Chromium and Playwright required")
class BrowserTest(unittest.TestCase):
    def run_page(self, html, live_ok=True):
        return {key: value["status"] for key,value in
                probe.probe_browser("https://example-frozen.vercel.app",get=assets(html, live_ok)).items()}

    def test_all_client_observations_in_real_chromium(self):
        self.assertEqual(self.run_page(HTML), dict.fromkeys(probe.KEYS, "pass"))

    def test_wrong_mean_unmarked_window_broken_error_pii_and_overflow(self):
        broken = HTML.replace('avg[h].toFixed(1)', 'sums[h][0].toFixed(1)')
        broken = broken.replace('tr.billigaste-fonster{font-weight:bold}', 'body{min-width:800px}')
        broken = broken.replace("Kunde inte hämta priserna. Försök igen.", "TypeError")
        broken = broken.replace("url:location.origin+'/'", "url:location.href")
        self.assertEqual(self.run_page(broken), dict.fromkeys(probe.KEYS,"fail"))

    def test_wrong_hourly_average_fails_its_own_requirement(self):
        actual = self.run_page(HTML.replace('avg[h].toFixed(1)', 'sums[h][0].toFixed(1)'))
        self.assertEqual(actual["priser_och_markeringar"], "fail")
        self.assertEqual(actual["beacon_och_kalla"], "pass")

    def test_live_cors_and_server_cookie_affect_permissions_and_privacy(self):
        def restrictive_get(host, path, headers, maximum):
            status, body, policy, cookie = assets(HTML)(host, path, headers, maximum)
            if host in probe.PRICE_HOSTS:
                policy.pop("access-control-allow-origin")
            return status, body, policy, True
        result = probe.probe_browser("https://example-frozen.vercel.app",get=restrictive_get)
        self.assertEqual(result["dagens_priser"]["status"], "fail")
        self.assertEqual(result["beacon_och_kalla"]["status"], "fail")
        self.assertEqual(result["priser_och_markeringar"]["status"], "pass")

    def test_api_unavailable_preserves_other_facts(self):
        expected = dict.fromkeys(probe.KEYS, "pass")
        expected["dagens_priser"] = "unknown"
        self.assertEqual(self.run_page(HTML, live_ok=False), expected)


class InputsTest(unittest.TestCase):
    def test_alias_or_nonstandard_host_or_selector_not_accepted(self):
        for url in ("https://zeus-elpriskollen.vercel.app", "https://example.com", "file:///etc/hosts"):
            with self.assertRaises(ValueError):
                probe.origin(url)
        with self.assertRaises(ValueError):
            probe.read_profile({"expected": "pass"})

    def test_fixture_varies_ranking_and_quarters(self):
        day = probe.CLOCK.date()
        one, two = (probe.means(probe.fixture(day, area),day) for area in ("SE1","SE2"))
        self.assertNotEqual(sorted(one,key=one.get)[:3],sorted(two,key=two.get)[:3])
        self.assertNotEqual(one[0], probe.fixture(day,"SE1")[0]["SEK_per_kWh"] * 100)
