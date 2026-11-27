// Kontakt utan nycklar: POST meddelande till data-url (låtsad eller Zeus endpoint).
(function () {
  var form = document.getElementById("kontakt");
  if (!form) return;
  var url = form.getAttribute("data-url") || "";
  var status = document.getElementById("kontakt-status");
  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var email = ((form.email && form.email.value) || "").trim();
    var meddelande = ((form.meddelande && form.meddelande.value) || "").trim();
    if (!email || !meddelande) {
      if (status) status.textContent = "E-post och meddelande krävs.";
      return;
    }
    if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      if (status) status.textContent = "Ange en giltig e-postadress.";
      return;
    }
    if (!url || url.indexOf("example.invalid") !== -1) {
      if (status) status.textContent = "Kontaktformuläret är inte kopplat än.";
      return;
    }
    if (status) status.textContent = "Skickar…";
    fetch(url, {
      method: "POST",
      credentials: "omit",
      headers: { "content-type": "text/plain" },
      body: JSON.stringify({
        typ: "kontakt",
        email: email,
        meddelande: meddelande.slice(0, 4000),
        projekt: form.getAttribute("data-projekt") || "",
      }),
      keepalive: true,
    })
      .then(function (r) {
        if (status) status.textContent = r.ok ? "Meddelandet är skickat." : "Kunde inte skicka just nu.";
      })
      .catch(function () {
        if (status) status.textContent = "Kunde inte skicka just nu.";
      });
  });
})();
