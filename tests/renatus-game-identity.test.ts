import assert from "node:assert/strict";
import { test } from "node:test";
import { GameLoginError, verifyGameIdentity } from "../src/lib/launcher-game-identity";
import { gameFailure } from "../src/lib/launcher-game-auth";
import type { GameTransport } from "../src/lib/launcher-game-network";
import { launcherAdapterForMetadata } from "../src/lib/yggdrasil-api";
import { launcherProviderInput } from "../src/lib/launcher-game-contract";

const now = 1_800_000_000_000, profile = "a".repeat(32);
const provider = { id: "fixture", siteCode: "HLJU", revision: 1, adapter: "RENATUS_SESSION_ONLINE_V1",
  bsRoot: "https://skin.example/site", authApiRoot: "https://ali-target.example/custom/" };
const input = { gameAccessToken: "private-token-marker", gameClientToken: "private-client-marker", gameProfile: { id: profile, name: "Main" } };
const identity = () => ({ accountGuid: "12345678-1234-4234-8234-123456789abc", unionUid: "12345",
  selectedProfile: { id: profile, name: "Main" }, expiresAt: new Date(now + 3600_125).toISOString() });
function response(value: unknown = identity(), status = 200, contentType = "application/json; charset=utf-8") {
  return { status, contentType, bytes: Buffer.from(JSON.stringify(value)) };
}
const fails = (code: string, status: number) => (error: unknown) => error instanceof GameLoginError && error.code === code && error.status === status;

test("Renatus uses only the pinned same-origin verification endpoint and numeric OAuth UID", async t => {
  t.mock.method(Date, "now", () => now);
  let calls = 0;
  const transport: GameTransport = async (url, body, signal) => {
    calls++;
    assert.equal(url.href, "https://skin.example/api/union/member/session/verify");
    assert.deepEqual(JSON.parse(body!), { accessToken: input.gameAccessToken, selectedProfile: profile });
    assert.equal(signal.aborted, false);
    return response({ ...identity(), selectedProfile: { id: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA", name: "Main", properties: [{ value: "private-profile-marker" }] } });
  };
  const result = await verifyGameIdentity(provider, input, transport);
  assert.equal(result.subject, "HLJU:12345");
  assert.deepEqual(result.profile, { id: profile, name: "Main" });
  assert.equal(result.upstreamExpiresAt.getTime(), now + 3600_125);
  assert.equal(calls, 1);
  assert(!JSON.stringify(result).includes("private-"));
  assert(!JSON.stringify(result).includes(identity().accountGuid));
});

test("Renatus rejects invalid responses, signed-route errors and redirects without falling back", async t => {
  t.mock.method(Date, "now", () => now);
  for (const [status, code, expectedStatus] of [[401, "GAME_TOKEN_INVALID", 401], [403, "GAME_TOKEN_INVALID", 401],
    [409, "PROFILE_MISMATCH", 409], [400, "UPSTREAM_UNAVAILABLE", 502], [204, "UPSTREAM_UNAVAILABLE", 502],
    [302, "UPSTREAM_UNAVAILABLE", 502], [429, "UPSTREAM_UNAVAILABLE", 502], [500, "UPSTREAM_UNAVAILABLE", 502]] as const) {
    let calls = 0;
    await assert.rejects(verifyGameIdentity(provider, input, async () => { calls++; return response({ error: input.gameAccessToken }, status); }), fails(code, expectedStatus));
    assert.equal(calls, 1);
  }
  for (const value of [null, [], { code: 10000, data: identity() }, { ...identity(), accountGuid: undefined },
    { ...identity(), accountGuid: "session-marker" }, ...[undefined, "0123", "0", "-1", 12345, "123456789012345678901", "CODE:123"].map(unionUid => ({ ...identity(), unionUid })),
    { ...identity(), selectedProfile: undefined }, { ...identity(), selectedProfile: { id: "bad", name: "Main" } },
    ...[undefined, "invalid", "2026-11-10", "999999999999999999999"].map(expiresAt => ({ ...identity(), expiresAt }))]) {
    await assert.rejects(verifyGameIdentity(provider, input, async () => response(value)), fails("UPSTREAM_UNAVAILABLE", 502));
  }
  for (const received of [response(identity(), 200, "text/html"), { status: 200, contentType: "application/json", bytes: Buffer.from("{broken") },
    { status: 200, contentType: "application/json", bytes: Buffer.from([0xff]) },
    { status: 200, contentType: "application/json", bytes: Buffer.alloc(65537) }]) {
    await assert.rejects(verifyGameIdentity(provider, input, async () => received), fails("UPSTREAM_UNAVAILABLE", 502));
  }
});

test("Renatus requires the selected role and current name, and preserves the 90-second expiry margin", async t => {
  t.mock.method(Date, "now", () => now);
  await assert.rejects(verifyGameIdentity(provider, input, async () => response({ ...identity(), selectedProfile: { id: "b".repeat(32), name: "Main" } })), fails("PROFILE_MISMATCH", 409));
  await assert.rejects(verifyGameIdentity(provider, input, async () => response({ ...identity(), selectedProfile: { id: profile, name: "Renamed" } })), fails("PROFILE_CHANGED", 409));
  for (const remaining of [-1000, 0, 89_999, 90_000]) {
    await assert.rejects(verifyGameIdentity(provider, input, async () => response({ ...identity(), expiresAt: new Date(now + remaining).toISOString() })), fails("GAME_TOKEN_EXPIRING", 401));
  }
  const result = await verifyGameIdentity(provider, { ...input, gameProfile: { id: profile } }, async () => response({ ...identity(), expiresAt: new Date(now + 90_001).toISOString() }));
  assert.equal(result.upstreamExpiresAt.getTime(), now + 90_001);
});

test("Renatus never emits upstream credentials or exceptions in public diagnostics", async () => {
  for (const transport of [async () => { throw Error(input.gameAccessToken); }, async () => response({ error: input.gameAccessToken }, 400)]) {
    try { await verifyGameIdentity(provider, input, transport); assert.fail("must reject"); }
    catch (error) {
      assert(fails("UPSTREAM_UNAVAILABLE", 502)(error));
      const result = await gameFailure(error).text();
      assert(!result.includes(input.gameAccessToken));
      assert(!result.includes(input.gameClientToken));
    }
  }
  let calls = 0;
  await assert.rejects(verifyGameIdentity({ ...provider, bsRoot: undefined }, input, async () => { calls++; return response(); }), fails("PROVIDER_ADAPTER_UNSUPPORTED", 503));
  for (const bsRoot of ["http://skin.example", "https://localhost", "https://127.0.0.1", "https://skin.example?redirect=x"]) {
    await assert.rejects(verifyGameIdentity({ ...provider, bsRoot }, input, async () => { calls++; return response(); }), fails("UPSTREAM_UNAVAILABLE", 502));
  }
  assert.equal(calls, 0);
});

test("only exact Renatus metadata selects the dedicated adapter; manual provider input supports it", () => {
  assert.equal(launcherAdapterForMetadata({ meta: { implementationName: "Renatus" } }), "RENATUS_SESSION_ONLINE_V1");
  for (const value of [null, {}, { meta: {} }, { meta: { implementationName: "renatus" } }, { meta: { implementationName: "Renatus " } }]) {
    assert.equal(launcherAdapterForMetadata(value), "MUA_YGGC_ONLINE_V1");
  }
  assert(launcherProviderInput.safeParse({ id: identity().accountGuid, revision: 0, siteCode: "HLJU", displayName: "Fixture",
    bsRoot: "https://skin.example", enabled: true, adapter: provider.adapter, verificationNote: "Fixture UID and redaction verification",
    confirmUidMapping: true, confirmCredentialLogRedaction: true }).success);
});
