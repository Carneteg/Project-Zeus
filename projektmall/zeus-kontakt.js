// Kontakt utan nycklar. Byggs BARA när data-url på #kontakt-plats är en riktig https-mottagare; annars inget formulär.
(function () {
  var plats = document.getElementById("kontakt-plats");
  if (!plats) return;
  var url = plats.getAttribute("data-url") || "";
  if (!riktig(url)) return;

  function riktig(u) {
    var m = /^https:\/\/([a-z0-9-]+\.[a-z0-9.-]+)(?::\d+)?(?:[/?#]|$)/i.exec(u);
    return !!m && !/^[\d.]+$/.test(m[1]) && !/(^|\.)(invalid|test|example|localhost|local)$|(^|\.)example\.(com|net|org)$/i.test(m[1]);
  }
  function el(tag, egen, barn) {
    var e = Object.assign(document.createElement(tag), egen);
    (barn || []).forEach(function (b) { e.appendChild(b); });
    return e;
  }

  var svar = plats.getAttribute("data-svar") === "epost";
  var email = el("input", { id: "kontakt-email", name: "email", type: "email", required: true, autocomplete: "email" });
  var meddelande = el("textarea", { id: "kontakt-meddelande", name: "meddelande", required: true, rows: 4, maxLength: 4000 });
  var status = el("p", { id: "kontakt-status", role: "status" });
  var form = el("form", { id: "kontakt", method: "post", action: url, noValidate: true }, [
    ...(svar ? [el("p", {}, [el("label", { htmlFor: "kontakt-email", textContent: "E-post" }), email])] : []),
    el("p", {}, [el("label", { htmlFor: "kontakt-meddelande", textContent: "Meddelande" }), meddelande]),
    el("button", { type: "submit", textContent: "Skicka meddelande" }),
  ]);
  form.dataset.zeusProv = "kontakt";
  plats.appendChild(el("section", { id: "kontakt-sektion" }, [
    el("h2", { textContent: "Kontakta oss" }),
    form,
    status,
  ]));

  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var adress = (email.value || "").trim();
    var text = (meddelande.value || "").trim();
    if ((svar && !adress) || !text) {
      return void (status.textContent = svar ? "E-post och meddelande krävs." : "Meddelande krävs.");
    }
    if (svar && (adress.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(adress))) {
      return void (status.textContent = "Ange en giltig e-postadress.");
    }
    var projekt = plats.getAttribute("data-projekt") || "";
    var body = JSON.stringify({ projekt: projekt, typ: "kontakt", ...(svar ? {email: adress} : {}), meddelande: text.slice(0, 4000) });
    fetch(url, { method: "POST", body: body, credentials: "omit", headers: { "content-type": "text/plain" } })
      .then(function (r) { return r && r.ok; }, function () { return false; })
      .then(function (ok) { status.textContent = ok ? "Meddelandet är skickat." : "Det gick inte att skicka. Försök igen."; });
    status.textContent = "Skickar …";
  });
})();
