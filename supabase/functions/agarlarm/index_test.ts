import { agarlarm } from "./index.ts";
const env = (k: string) => k;
function req(body = "{}", role = "SUPABASE_SERVICE_ROLE_KEY") {
  return new Request("https://invalid.test/", {
    method: "POST",
    headers: { authorization: "Bearer " + role },
    body,
  });
}
Deno.test("Bara tjänsterollen, ingen mottagare", async () => {
  for (const r of [req("{}", "anon"), req('{"to":"annan"}')]) {
    if (![400, 403].includes((await agarlarm(r, env)).status)) throw Error();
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
    const r = await agarlarm(req(), env, fake);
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
  const r = await agarlarm(req(), env, fake);
  if (!r.ok || !text.startsWith("Zeus – akut\n1\nhttps://")) throw Error(text);
});
