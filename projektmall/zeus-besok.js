/* Zeus besöksräknare (091): inga cookies, ingen lagring, Do Not Track respekteras. */
(function () {
  var s = document.currentScript;
  if (!s || navigator.doNotTrack === "1") return;
  var p = s.getAttribute("data-projekt"), u = s.getAttribute("data-url");
  if (!p || !u) return;
  var q = new URLSearchParams(location.search), utm = {};
  ["source", "medium", "campaign", "content", "term"].forEach(function (k) {
    var v = q.get("utm_" + k); if (v) utm[k] = v.slice(0, 100);
  });
  function skicka(typ, klick) {
    var d = JSON.stringify({ projekt: p, typ: typ, url: location.href.split("#")[0].slice(0, 500),
                             referrer: document.referrer.slice(0, 500), utm: utm, klick_id: klick || null });
    try {
      if (!(navigator.sendBeacon && navigator.sendBeacon(u, new Blob([d], { type: "text/plain" })))) {
        fetch(u, { method: "POST", body: d, keepalive: true, credentials: "omit", headers: { "content-type": "text/plain" } });
      }
    } catch (e) {}
  }
  function id() {
    var a = new Uint8Array(12); crypto.getRandomValues(a);
    return Array.prototype.map.call(a, function (b) { return ("0" + b.toString(16)).slice(-2); }).join("");
  }
  skicka("sidvisning");
  document.addEventListener("click", function (e) {
    var a = e.target && e.target.closest ? e.target.closest('a[href^="https://buy.stripe.com/"]') : null;
    if (!a) return;
    var k = id();
    try {
      var l = new URL(a.href);
      l.searchParams.set("client_reference_id", k);
      Object.keys(utm).forEach(function (x) { l.searchParams.set("utm_" + x, utm[x]); });
      a.href = l.toString();
    } catch (_) {}
    skicka("kopklick", k);
  }, true);
})();
