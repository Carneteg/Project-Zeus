// Väntelista utan nycklar: POST e-post + samtycke till data-url (låtsad eller Zeus endpoint).
(function () {
  var form = document.getElementById("vantelista");
  if (!form) return;
  var url = form.getAttribute("data-url") || "";
  var status = document.getElementById("vantelista-status");
  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var email = ((form.email && form.email.value) || "").trim();
    var samtycke = !!(form.samtycke && form.samtycke.checked);
    if (!email || !samtycke) {
      if (status) status.textContent = "E-post och samtycke krävs.";
      return;
    }
    if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      if (status) status.textContent = "Ange en giltig e-postadress.";
      return;
    }
    if (!url || url.indexOf("example.invalid") !== -1) {
      if (status) status.textContent = "Väntelistan är inte kopplad än.";
      return;
    }
    if (status) status.textContent = "Skickar…";
    fetch(url, {
      method: "POST",
      credentials: "omit",
      headers: { "content-type": "text/plain" },
      body: JSON.stringify({
        typ: "vantelista",
        email: email,
        samtycke: true,
        projekt: form.getAttribute("data-projekt") || "",
      }),
      keepalive: true,
    })
      .then(function (r) {
        if (status) status.textContent = r.ok ? "Du står på väntelistan." : "Kunde inte spara just nu.";
      })
      .catch(function () {
        if (status) status.textContent = "Kunde inte spara just nu.";
      });
  });
})();
