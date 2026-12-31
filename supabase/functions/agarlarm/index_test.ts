import { agarlarm } from "./index.ts";
const env = (k: string) => k;
// SHA-256 av "ringnyckel-prov".
const PROVSUMMA =
  "0dba613c73468c2eaccf6ba71101db7b7d7956d0a4083e03b9668585fa998895";
function req(body = "{}", role = "ringnyckel-prov") {
  return new Request("https://invalid.test/", {
    method: "POST",
    headers: { authorization: "Bearer " + role },
    body,
  });
}
Deno.test("Bara ringnyckeln, ingen mottagare", async () => {
  const aldrig = () => {
    throw Error("nätanrop");
  };
  for (
    const [r, status] of [
      [req("{}", "anon"), 403],
      [req("{}", ""), 403],
      [req("{}", "SUPABASE_SERVICE_ROLE_KEY"), 403],
      [req("{}", PROVSUMMA), 403],
      [req('{"to":"annan"}'), 400],
    ] as [Request, number][]
  ) {
    const svar = await agarlarm(r, env, aldrig, PROVSUMMA);
    if (svar.status !== status) throw Error(String(svar.status));
  }
  // Provnyckeln gäller aldrig mot den riktiga summan.
  if ((await agarlarm(req(), env, aldrig)).status !== 403) throw Error();
});
Deno.test("Utan hemligheter i Edge skickas inget", async () => {
  for (
    const saknas of [
      "SUPABASE_SERVICE_ROLE_KEY",
      "SUPABASE_URL",
      "AGARENS_EPOST",
      "RESEND_API_KEY",
    ]
  ) {
    const utan = (k: string) => k === saknas ? undefined : k;
    const svar = await agarlarm(req(), utan, () => {
      throw Error("nätanrop");
    }, PROVSUMMA);
    if (svar.status !== 503) throw Error(saknas);
  }
});
Deno.test("Bara fast rubrik, antal och länk, kvittera enbart lyckade larm", async () => {
  for (const status of [200, 500]) {
    let calls = 0, ack = 0;
    const id = "a".repeat(36);
    const fake = async (url: RequestInfo | URL, init?: RequestInit) => {
      const data = JSON.parse(String(init?.body));
      if (String(url).includes("resend.com")) {
        calls++;
        if (
          data.to.join() !== "AGARENS_EPOST" || data.from !== "AGARENS_EPOST" ||
          data.text !==
            data.subject +
              "\n3\nGitHub-vakten har stannat\nTimsvepet har stannat\nhttps://project-zeus-sites-admin.vercel.app/v3/#vantar" ||
          new Headers(init?.headers).get("idempotency-key") !== id
        ) throw Error();
        return new Response(null, { status });
      }
      if (data.p_kvitto === id) ack++;
      return Response.json(
        data.p_typ === "akut"
          ? {
            id,
            antal: 3,
            text: "hemligt",
            orsaker: [
              "Timsvepet har stannat",
              "hemligt",
              "GitHub-vakten har stannat",
            ],
          }
          : null,
      );
    };
    const r = await agarlarm(req(), env, fake, PROVSUMMA);
    if (
      calls !== 1 || ack !== Number(status === 200) || r.ok !== (status === 200)
    ) throw Error();
  }
});
Deno.test("Utan orsaker från databasen går larmet ändå", async () => {
  let text = "";
  const fake = async (url: RequestInfo | URL, init?: RequestInit) => {
    const data = JSON.parse(String(init?.body));
    if (String(url).includes("resend.com")) {
      text = data.text;
      return new Response(null, { status: 200 });
    }
    return Response.json(
      data.p_typ === "akut" && !data.p_kvitto
        ? { id: "a".repeat(36), antal: 1 }
        : null,
    );
  };
  const r = await agarlarm(req(), env, fake, PROVSUMMA);
  if (!r.ok || !text.startsWith("Zeus – akut\n1\nhttps://")) throw Error(text);
});
