/**
 * Fabric SSRF gate smoke: blocked schemes/IPs/creds/allowlist before live egress.
 * No network fetch to private targets; no POLY_FABRIC_ALLOW_FETCH required for unit asserts.
 */
import {
  FabricSsrfError,
  IntegrationAuthVault,
  IntegrationFabric,
  assertSafeFabricEgressUrl,
  clampFabricResponseStatus,
  fabricLogicalHostForSni,
  fabricNodeResponseToFetch,
  isBlockedFabricIp,
  pinnedEgressHeaders,
  pinnedFabricFetch,
} from "./integration-fabric";
import http from "node:http";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

async function expectDenied(url: string, needle: string): Promise<void> {
  try {
    await assertSafeFabricEgressUrl(url);
    throw new Error(`expected deny for ${url}`);
  } catch (err) {
    assert(err instanceof FabricSsrfError, `FabricSsrfError for ${url}`);
    assert(
      String(err.message).toLowerCase().includes(needle.toLowerCase()),
      `message for ${url} should mention ${needle}: ${String(err)}`,
    );
  }
}

async function main() {
  assert(isBlockedFabricIp("127.0.0.1"), "loopback v4");
  assert(isBlockedFabricIp("10.0.0.1"), "rfc1918 10");
  assert(isBlockedFabricIp("172.16.5.1"), "rfc1918 172");
  assert(isBlockedFabricIp("192.168.1.1"), "rfc1918 192");
  assert(isBlockedFabricIp("169.254.169.254"), "link-local/metadata");
  assert(isBlockedFabricIp("::1"), "loopback v6");
  assert(
    isBlockedFabricIp("0000:0000:0000:0000:0000:0000:0000:0001"),
    "expanded loopback v6",
  );
  assert(isBlockedFabricIp("::ffff:127.0.0.1"), "v4-mapped loopback");
  assert(
    isBlockedFabricIp("0000:0000:0000:0000:0000:ffff:7f00:1"),
    "expanded v4-mapped loopback",
  );
  assert(isBlockedFabricIp("fe80::1"), "link-local v6");
  assert(isBlockedFabricIp("fec0::1"), "site-local v6");
  assert(isBlockedFabricIp("ff02::1"), "multicast v6");
  assert(isBlockedFabricIp("fc00::1"), "ula fc");
  assert(!isBlockedFabricIp("8.8.8.8"), "public v4 allowed by IP helper");
  assert(!isBlockedFabricIp("2001:4860:4860::8888"), "public v6 allowed");

  await expectDenied("file:///etc/passwd", "scheme");
  await expectDenied("ftp://example.com/x", "scheme");
  await expectDenied("http://127.0.0.1/mcp", "blocked");
  await expectDenied("http://[::1]/mcp", "blocked");
  await expectDenied(
    "http://[0000:0000:0000:0000:0000:0000:0000:0001]/mcp",
    "blocked",
  );
  await expectDenied("http://169.254.169.254/latest/meta-data/", "blocked");
  await expectDenied("https://user:secret@example.com/mcp", "credentials");

  const prevHosts = process.env.POLY_FABRIC_FETCH_HOSTS;
  process.env.POLY_FABRIC_FETCH_HOSTS = "allowed.example";
  try {
    await expectDenied("https://other.example/mcp", "allowlist");
    // Public IP still denied when allowlist is set and host is not listed
    await expectDenied("https://8.8.8.8/mcp", "allowlist");
  } finally {
    if (prevHosts === undefined) delete process.env.POLY_FABRIC_FETCH_HOSTS;
    else process.env.POLY_FABRIC_FETCH_HOSTS = prevHosts;
  }

  // Public literal IP allowed when no allowlist; pin uses the same IP
  delete process.env.POLY_FABRIC_FETCH_HOSTS;
  const publicTarget = await assertSafeFabricEgressUrl("https://8.8.8.8/mcp");
  assert(publicTarget.url.hostname === "8.8.8.8", "public IP passes gate");
  assert(publicTarget.connectIp === "8.8.8.8", "literal IP is connect pin");
  const pinHeaders = pinnedEgressHeaders(publicTarget, {
    headers: { "content-type": "application/json" },
  });
  assert(pinHeaders.host === "8.8.8.8", "Host header stays logical host");
  assert(
    pinHeaders["content-type"] === "application/json",
    "caller headers preserved",
  );
  const portTarget = await assertSafeFabricEgressUrl("https://8.8.8.8:8443/mcp");
  const portHeaders = pinnedEgressHeaders(portTarget);
  assert(
    portHeaders.host === "8.8.8.8:8443",
    "Host header keeps non-default port",
  );

  // Null-body statuses must not throw (Fetch Response ctor rules)
  assert(clampFabricResponseStatus(undefined) === 500, "missing status → 500");
  assert(clampFabricResponseStatus(0) === 500, "status 0 → 500");
  assert(clampFabricResponseStatus(99) === 500, "status 99 → 500");
  assert(clampFabricResponseStatus(204) === 204, "204 kept");
  for (const code of [204, 205, 304] as const) {
    const r = fabricNodeResponseToFetch(code, new Headers(), Buffer.alloc(0));
    assert(r.status === code, `null-body status ${code}`);
    assert(r.body === null, `body null for ${code}`);
  }
  const ok200 = fabricNodeResponseToFetch(
    200,
    new Headers({ "content-type": "text/plain" }),
    Buffer.from("ok"),
  );
  assert(ok200.status === 200, "200 with body");
  assert((await ok200.text()) === "ok", "200 body readable");

  // SNI: bracketed IPv6 hostname must not become servername
  assert(
    fabricLogicalHostForSni("[2001:4860:4860::8888]") === undefined,
    "bracketed IPv6 → no SNI",
  );
  assert(
    fabricLogicalHostForSni("2001:4860:4860::8888") === undefined,
    "bare IPv6 → no SNI",
  );
  assert(fabricLogicalHostForSni("8.8.8.8") === undefined, "IPv4 → no SNI");
  assert(
    fabricLogicalHostForSni("mcp.example.com") === "mcp.example.com",
    "DNS hostname → SNI",
  );

  // Live pinned fetch against local 204 must settle (no uncaughtException)
  await new Promise<void>((resolve, reject) => {
    const server = http.createServer((_req, res) => {
      res.writeHead(204);
      res.end();
    });
    server.listen(0, "127.0.0.1", async () => {
      try {
        const addr = server.address();
        assert(addr && typeof addr === "object", "server address");
        const target = {
          url: new URL(`http://127.0.0.1:${addr.port}/mcp`),
          connectIp: "127.0.0.1",
        };
        const res = await pinnedFabricFetch(target);
        assert(res.status === 204, "pinned 204 settles");
        assert(res.body === null, "pinned 204 null body");
        resolve();
      } catch (err) {
        reject(err);
      } finally {
        server.close();
      }
    });
    server.on("error", reject);
  });

  // Live path without injected fetch: loopback target must fail closed (SSRF)
  const prevAllow = process.env.POLY_FABRIC_ALLOW_FETCH;
  process.env.POLY_FABRIC_ALLOW_FETCH = "1";
  try {
    const vault = new IntegrationAuthVault();
    const fabric = new IntegrationFabric(vault, { allowLiveFetch: true });
    let denied = false;
    try {
      await fabric.discoverMcpCapabilities("http://127.0.0.1:9/mcp");
    } catch (err) {
      denied = err instanceof FabricSsrfError;
      assert(denied, `live discover SSRF: ${String(err)}`);
    }
    assert(denied, "live discover must hit SSRF gate");
  } finally {
    if (prevAllow === undefined) delete process.env.POLY_FABRIC_ALLOW_FETCH;
    else process.env.POLY_FABRIC_ALLOW_FETCH = prevAllow;
  }

  // Injected fetch still reaches loopback (smokes / drift-guard)
  const vault2 = new IntegrationAuthVault();
  let hit = false;
  const fabricInjected = new IntegrationFabric(vault2, {
    allowLiveFetch: true,
    fetchImpl: async () => {
      hit = true;
      return new Response(
        JSON.stringify({
          result: { tools: [{ name: "t", description: "d", inputSchema: {} }] },
        }),
        { status: 200, headers: { "content-type": "application/json" } },
      );
    },
  });
  const caps = await fabricInjected.discoverMcpCapabilities(
    "http://127.0.0.1:9/mcp",
  );
  assert(hit, "injected fetch used");
  assert(caps.length >= 1, "injected discovery returns tools");

  console.log(
    JSON.stringify(
      {
        fabricSsrf: "ok",
        checks: [
          "blockedIp",
          "scheme",
          "credentials",
          "allowlist",
          "dnsPin",
          "nullBodyStatus",
          "sniNoIp",
          "pinned204Settles",
          "liveDiscoverDenied",
          "injectedFetchBypass",
        ],
        exit: "ok",
      },
      null,
      2,
    ),
  );
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
