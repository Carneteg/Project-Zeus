// Väntelista utan nycklar. Byggs BARA när data-url och data-avregistrera-url på #vantelista-plats är riktiga
// https-mottagare; annars inget formulär alls.
(function () {
  var plats = document.getElementById("vantelista-plats");
  if (!plats) return;
  var url = plats.getAttribute("data-url") || "";
  var avreg = plats.getAttribute("data-avregistrera-url") || "";
  if (!riktig(url) || !riktig(avreg)) return;

  function riktig(u) {
    var m = /^https:\/\/([a-z0-9-]+\.[a-z0-9.-]+)(?::\d+)?(?:[/?#]|$)/i.exec(u);
    return !!m && !/^[\d.]+$/.test(m[1]) && !/(^|\.)(invalid|test|example|localhost|local)$|(^|\.)example\.(com|net|org)$/i.test(m[1]);
  }
  function el(tag, egen, barn) {
    var e = Object.assign(document.createElement(tag), egen);
    (barn || []).forEach(function (b) { e.appendChild(b); });
    return e;
  }

  var email = el("input", { id: "vantelista-email", name: "email", type: "email", required: true, autocomplete: "email" });
  var samtycke = el("input", { name: "samtycke", type: "checkbox", required: true });
  var status = el("p", { id: "vantelista-status", role: "status" });
  var form = el("form", { id: "vantelista", method: "post", action: url, noValidate: true }, [
    el("p", {}, [el("label", { htmlFor: "vantelista-email", textContent: "E-post" }), email]),
    el("p", {}, [el("label", {}, [samtycke, el("span", { textContent:
      " Jag samtycker till att ni sparar min e-postadress för väntelistan och tar bort den när jag avregistrerar mig." })])]),
    el("button", { type: "submit", textContent: "Ställ dig i väntelistan" }),
  ]);
  form.dataset.zeusProv = "vantelista";
  plats.appendChild(el("section", { id: "stod" }, [
    el("h2", { textContent: "Stöd projektet" }),
    form,
    status,
    el("p", {}, [el("a", { id: "vantelista-avregistrera", href: avreg, textContent: "Avregistrera dig från väntelistan" })]),
  ]));

  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var adress = (email.value || "").trim();
    if (!adress || !samtycke.checked) {
      return void (status.textContent = "E-post och samtycke krävs.");
    }
    if (adress.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(adress)) {
      return void (status.textContent = "Ange en giltig e-postadress.");
    }
    var projekt = plats.getAttribute("data-projekt") || "";
    var body = JSON.stringify({ projekt: projekt, typ: "vantelista", email: adress, samtycke: true });
    fetch(url, { method: "POST", body: body, credentials: "omit", headers: { "content-type": "text/plain" } })
      .then(function (r) { return r && r.ok && r.status !== 202 && r.json().then(function (data) { return data.ok === true; }); }, function () { return false; })
      .catch(function () { return false; })
      .then(function (ok) {
        if (ok && typeof CustomEvent !== "undefined") {
          document.dispatchEvent(new CustomEvent("zeus-lead", { detail: { bekraftad: true,
            internt: new URLSearchParams(location.search).get("utm_source") === "zeus-leveranskvitto" } }));
        }
        status.textContent = ok ? "Du står på väntelistan." : "Det gick inte att spara. Försök igen."; });
    status.textContent = "Skickar …";
  });
})();
