// cd packaging/download-worker && npm test
import { test } from "node:test";
import assert from "node:assert/strict";
import { handle, checkLicense, objectKey, PUBLIC_KEYS } from "../src/index.js";

// Issued by dam-sync's own code (DamSync::License.issue) with a throwaway signing key, so
// these tests check that the Worker accepts exactly what dam-sync signs. The private key
// was discarded.
const FIXTURE = {
  publicKey: "MCowBQYDK2VwAyEA3Na/hquFN9Vn6SQjTy97mvpH6ZaTOotGr6zB1kF4U1o=",
  // lic_fixture_valid, Fixture Studio, expires 2099-12-31, max_devices 5
  valid:
    "DCUBBY1.eyJ2IjoxLCJpZCI6ImxpY19maXh0dXJlX3ZhbGlkIiwiY3VzdG9tZXIiOiJGaXh0dXJlIFN0dWRpbyIsImlzc3VlZCI6IjIwMjYtMTItMDkiLCJleHBpcmVzIjoiMjA5OS0xMi0zMSIsIm1heF9kZXZpY2VzIjo1fQ.lROOhGkzRBYbVcmGWD3TIfLyoQvCOA-PjrTYh0MzHIYZ39ogwiVdBQvoZ-rKvL8lkdOy8HFDn0faAApPu4kSDg",
  // lic_fixture_expired, expires 2026-01-01
  expired:
    "DCUBBY1.eyJ2IjoxLCJpZCI6ImxpY19maXh0dXJlX2V4cGlyZWQiLCJjdXN0b21lciI6IkZpeHR1cmUgU3R1ZGlvIiwiaXNzdWVkIjoiMjAyNS0wMS0wMSIsImV4cGlyZXMiOiIyMDI2LTAxLTAxIn0.ctDiSX0gLtzkVdHMyqaE5JwaC3qRbOXoFubyQ2SKOc8D-_MqjcLwg6kbO0_N2zNPFIujYI9Rb2qs8lUmhxttDA",
};
const options = { publicKeys: [FIXTURE.publicKey], now: new Date("2026-12-09T12:00:00Z") };
const IMAGE = "fake image bytes";
const SHA = "a".repeat(64);

// A stand-in for the R2 bucket binding.
function bucket(objects = { [objectKey("0.3.0", "arm64")]: IMAGE, [`${objectKey("0.3.0", "arm64")}.sha256`]: `${SHA}  d-cubby-api-sync-0.3.0-arm64.tar.gz\n` }) {
  const object = (key) =>
    key in objects ? { size: objects[key].length, body: objects[key], text: async () => objects[key] } : null;
  return { get: async (key) => object(key), head: async (key) => object(key) };
}
const env = (extra = {}) => ({ RELEASES: bucket(), LINK_SECRET: "test-link-secret", ...extra });

const ask = (key, query = "version=0.3.0&arch=arm64", e = env(), o = options) =>
  handle(
    new Request(`https://www.d-cubby.com/download/api?${query}`, { headers: key ? { Authorization: `Bearer ${key}` } : {} }),
    e,
    o,
  );

test("a valid key gets a short-lived link and the checksum", async () => {
  const response = await ask(FIXTURE.valid);
  assert.equal(response.status, 302);
  assert.equal(response.headers.get("X-Checksum-SHA256"), SHA);
  const location = new URL(response.headers.get("Location"));
  assert.equal(location.origin, "https://www.d-cubby.com");
  assert.equal(location.pathname, "/download/api/file/0.3.0/arm64");
  assert.ok(!location.href.includes("DCUBBY1"), "the key is never in the link");

  const download = await handle(new Request(location), env(), options);
  assert.equal(download.status, 200);
  assert.equal(await download.text(), IMAGE);
  assert.equal(download.headers.get("Content-Length"), String(IMAGE.length));
});

test("the link stops working after 15 minutes, and can't be altered", async () => {
  const location = new URL((await ask(FIXTURE.valid)).headers.get("Location"));
  const later = { ...options, now: new Date(options.now.getTime() + 16 * 60 * 1000) };
  assert.equal((await handle(new Request(location), env(), later)).status, 403);

  const other = new URL(location);
  other.pathname = "/download/api/file/0.3.0/amd64";
  assert.equal((await handle(new Request(other), env(), options)).status, 403);

  const longer = new URL(location);
  longer.searchParams.set("expires", String(Number(location.searchParams.get("expires")) + 3600));
  assert.equal((await handle(new Request(longer), env(), options)).status, 403);

  assert.equal((await handle(new Request(location), env({ LINK_SECRET: "another" }), options)).status, 403);
});

test("refuses missing, malformed and forged keys with 401", async () => {
  for (const key of [null, "garbage", "DCUBBY1.abc", "DCUBBY2" + FIXTURE.valid.slice(7), FIXTURE.valid.slice(0, -4) + "AAAA"]) {
    const response = await ask(key);
    assert.equal(response.status, 401, String(key));
  }
  assert.equal(await (await ask(null)).text(), "no license key was sent\n");
  assert.equal(await (await ask("garbage")).text(), "it isn't valid\n");
});

test("a key signed by another key is refused", async () => {
  assert.equal((await ask(FIXTURE.valid, undefined, env(), { ...options, publicKeys: PUBLIC_KEYS })).status, 401);
});

test("expiry: 14 days' grace, then 403 with the date", async () => {
  const check = (today) => checkLicense(FIXTURE.expired, { today, publicKeys: [FIXTURE.publicKey] });
  assert.equal((await check("2026-01-15")).ok, true);
  const refused = await check("2026-01-16");
  assert.deepEqual([refused.status, refused.reason], [403, "it expired on 2026-01-01"]);

  const response = await ask(FIXTURE.expired);
  assert.equal(response.status, 403);
  assert.equal(await response.text(), "it expired on 2026-01-01\n");
});

test("revoked key ids are refused with 403", async () => {
  const response = await ask(FIXTURE.valid, undefined, env({ REVOKED_LICENSE_IDS: "lic_other, lic_fixture_valid" }));
  assert.equal(response.status, 403);
  assert.equal(await response.text(), "it has been revoked\n");
});

test("unknown versions and architectures are 404", async () => {
  for (const query of ["version=0.4.0&arch=arm64", "version=0.3.0&arch=riscv", "version=../x&arch=arm64", "arch=arm64"]) {
    assert.equal((await ask(FIXTURE.valid, query)).status, 404, query);
  }
});

test("payload rules match dam-sync", async () => {
  const today = "2026-12-09";
  // Unsigned payloads fail at the signature step, before their contents are read.
  const payload = Buffer.from(JSON.stringify({ v: 2, id: "x", customer: "y", issued: today, expires: today })).toString("base64url");
  assert.equal((await checkLicense(`DCUBBY1.${payload}.${"A".repeat(86)}`, { today, publicKeys: [FIXTURE.publicKey] })).ok, false);
  const valid = await checkLicense(`  ${FIXTURE.valid}\n`, { today, publicKeys: [FIXTURE.publicKey] });
  assert.deepEqual(valid, { ok: true, id: "lic_fixture_valid", customer: "Fixture Studio", expires: "2099-12-31" });
});

test("only GET and HEAD, only these paths", async () => {
  assert.equal((await handle(new Request("https://www.d-cubby.com/download/api", { method: "POST" }), env(), options)).status, 405);
  assert.equal((await handle(new Request("https://www.d-cubby.com/download/other"), env(), options)).status, 404);
});
