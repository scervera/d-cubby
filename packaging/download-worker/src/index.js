// D-cubby licensed image downloads: a Cloudflare Worker at www.d-cubby.com/download/api.
//
//   GET /download/api?version=0.3.0&arch=arm64
//   Authorization: Bearer DCUBBY1.<payload>.<signature>
//
//   302  Location: a link to the image that works for 15 minutes
//        X-Checksum-SHA256: the image's checksum
//   401  the key isn't valid (format, signature, contents)
//   403  the key expired more than 14 days ago, or was revoked
//   404  no image for that version and architecture
//   Error bodies are one line of plain text, shown to the customer by the installer as
//   "The license key was refused: <text>."
//
// Keys are checked exactly as dam-sync checks them (dam-sync README, "Key format"). The
// images live in the private R2 bucket bound as RELEASES, uploaded by
// bin/publish-private-image:
//   api-sync/<version>/d-cubby-api-sync-<version>-<arch>.tar.gz (+ .sha256)

// DamSync::License::PUBLIC_KEYS, as base64 SPKI (the PEM body). Add a new key here when
// dam-sync adds one.
export const PUBLIC_KEYS = [
  "MCowBQYDK2VwAyEAXzjO6cRJ9/nS6f0NRg2435gN+Leizy7aDc4a6BIDcHc=", // 2026-12-05
];
export const GRACE_DAYS = 14;
const LINK_SECONDS = 15 * 60;
const VERSION = /^\d+\.\d+\.\d+(-[0-9A-Za-z.]+)?$/;
const ARCHES = new Set(["amd64", "arm64"]);
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const API_PATH = "/download/api";
const FILE_PATH = "/download/api/file/";

export default {
  fetch: (request, env) => handle(request, env),
};

// options (for tests): publicKeys, now (a Date)
export async function handle(request, env, options = {}) {
  if (request.method !== "GET" && request.method !== "HEAD") return text(405, "Use GET");
  const url = new URL(request.url);
  if (url.pathname === API_PATH) return authorize(request, url, env, options);
  if (url.pathname.startsWith(FILE_PATH)) return serve(request, url, env, options);
  return text(404, "Not found");
}

async function authorize(request, url, env, options) {
  const now = options.now ?? new Date();
  const auth = request.headers.get("Authorization") ?? "";
  const key = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  if (!key) return text(401, "no license key was sent");

  const revoked = (env.REVOKED_LICENSE_IDS ?? "").split(",").map((id) => id.trim()).filter(Boolean);
  const license = await checkLicense(key, { today: utcDate(now), revoked, publicKeys: options.publicKeys });
  if (!license.ok) return text(license.status, license.reason);

  const version = url.searchParams.get("version") ?? "";
  const arch = url.searchParams.get("arch") ?? "";
  const missing = `there's no licensed image for version ${version || "?"} (${arch || "?"})`;
  if (!VERSION.test(version) || !ARCHES.has(arch)) return text(404, missing);

  const checksumObject = await env.RELEASES.get(`${objectKey(version, arch)}.sha256`);
  const image = await env.RELEASES.head(objectKey(version, arch));
  if (!checksumObject || !image) return text(404, missing);
  const checksum = (await checksumObject.text()).trim().split(/\s+/)[0];

  const path = `${FILE_PATH}${version}/${arch}`;
  const expires = Math.floor(now.getTime() / 1000) + LINK_SECONDS;
  const signature = await sign(env.LINK_SECRET, `${path}\n${expires}`);
  return new Response(null, {
    status: 302,
    headers: {
      Location: `${url.origin}${path}?expires=${expires}&signature=${signature}`,
      "X-Checksum-SHA256": checksum,
      "Cache-Control": "no-store",
    },
  });
}

async function serve(request, url, env, options) {
  const now = options.now ?? new Date();
  const [version, arch, ...rest] = url.pathname.slice(FILE_PATH.length).split("/");
  if (rest.length || !VERSION.test(version ?? "") || !ARCHES.has(arch ?? "")) return text(404, "Not found");
  const expires = Number(url.searchParams.get("expires"));
  const signature = url.searchParams.get("signature") ?? "";
  const path = `${FILE_PATH}${version}/${arch}`;
  if (!Number.isInteger(expires) || !(await verifySignature(env.LINK_SECRET, `${path}\n${expires}`, signature))) {
    return text(403, "this download link isn't valid");
  }
  if (expires < now.getTime() / 1000) return text(403, "this download link has expired; run the command again");

  const object = await env.RELEASES.get(objectKey(version, arch));
  if (!object) return text(404, "Not found");
  return new Response(request.method === "HEAD" ? null : object.body, {
    headers: {
      "Content-Type": "application/gzip",
      "Content-Length": String(object.size),
      "Content-Disposition": `attachment; filename="d-cubby-api-sync-${version}-${arch}.tar.gz"`,
      "Cache-Control": "private, no-store",
    },
  });
}

export const objectKey = (version, arch) => `api-sync/${version}/d-cubby-api-sync-${version}-${arch}.tar.gz`;

// ---------------------------------------------------------------------------------------
// License keys, checked as dam-sync checks them:
//  1. exactly three parts separated by dots, the first "DCUBBY1";
//  2. the signature (Ed25519, over the ASCII text "DCUBBY1.<payload>") checks against one
//     of the public keys;
//  3. only then, the payload: v is 1, id and customer are non-empty strings, issued and
//     expires are YYYY-MM-DD dates, max_devices is absent or a positive integer.
// Then: not revoked, and today (UTC) is no more than GRACE_DAYS after expires.
// ---------------------------------------------------------------------------------------
export async function checkLicense(key, { today, revoked = [], publicKeys = PUBLIC_KEYS } = {}) {
  const invalid = { ok: false, status: 401, reason: "it isn't valid" };
  const parts = key.trim().split(".");
  if (parts.length !== 3 || parts[0] !== "DCUBBY1") return invalid;

  let signature;
  try {
    signature = base64UrlDecode(parts[2]);
  } catch {
    return invalid;
  }
  const signed = new TextEncoder().encode(`DCUBBY1.${parts[1]}`);
  let verified = false;
  for (const publicKey of publicKeys) {
    if (await verifyEd25519(publicKey, signature, signed)) {
      verified = true;
      break;
    }
  }
  if (!verified) return invalid;

  let payload;
  try {
    payload = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(base64UrlDecode(parts[1])));
  } catch {
    return invalid;
  }
  if (!payload || typeof payload !== "object" || payload.v !== 1) return invalid;
  if (!nonEmptyString(payload.id) || !nonEmptyString(payload.customer)) return invalid;
  if (!isDate(payload.issued) || !isDate(payload.expires)) return invalid;
  const max = payload.max_devices;
  if (max !== undefined && max !== null && !(Number.isInteger(max) && max > 0)) return invalid;

  if (revoked.includes(payload.id)) return { ok: false, status: 403, reason: "it has been revoked" };
  if (today > addDays(payload.expires, GRACE_DAYS)) {
    return { ok: false, status: 403, reason: `it expired on ${payload.expires}` };
  }
  return { ok: true, id: payload.id, customer: payload.customer, expires: payload.expires };
}

async function verifyEd25519(spkiBase64, signature, data) {
  try {
    const key = await crypto.subtle.importKey("spki", base64Decode(spkiBase64), { name: "Ed25519" }, false, ["verify"]);
    return await crypto.subtle.verify({ name: "Ed25519" }, key, signature, data);
  } catch {
    return false;
  }
}

const nonEmptyString = (value) => typeof value === "string" && value.trim() !== "";

function isDate(value) {
  if (typeof value !== "string" || !DATE.test(value)) return false;
  const date = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

const utcDate = (date) => date.toISOString().slice(0, 10);

function addDays(isoDate, days) {
  const date = new Date(`${isoDate}T00:00:00Z`);
  date.setUTCDate(date.getUTCDate() + days);
  return utcDate(date);
}

// RFC 4648 §5, without padding (padding is tolerated).
function base64UrlDecode(text) {
  if (!/^[A-Za-z0-9_-]*={0,2}$/.test(text)) throw new Error("not base64url");
  return base64Decode(text.replace(/=+$/, "").replace(/-/g, "+").replace(/_/g, "/"));
}

function base64Decode(text) {
  const padded = text + "=".repeat((4 - (text.length % 4)) % 4);
  const binary = atob(padded);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

// ---------------------------------------------------------------------------------------
// Download links: HMAC-SHA256 of "<path>\n<expires>" with the LINK_SECRET Worker secret.
// ---------------------------------------------------------------------------------------
async function hmacKey(secret, usage) {
  if (!secret) throw new Error("LINK_SECRET isn't set: wrangler secret put LINK_SECRET");
  return crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, [usage]);
}

async function sign(secret, message) {
  const mac = await crypto.subtle.sign("HMAC", await hmacKey(secret, "sign"), new TextEncoder().encode(message));
  return [...new Uint8Array(mac)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function verifySignature(secret, message, hex) {
  if (!/^[0-9a-f]{64}$/.test(hex)) return false;
  const bytes = Uint8Array.from(hex.match(/../g), (h) => parseInt(h, 16));
  // crypto.subtle.verify compares in constant time.
  return crypto.subtle.verify("HMAC", await hmacKey(secret, "verify"), bytes, new TextEncoder().encode(message));
}

function text(status, message) {
  return new Response(`${message}\n`, {
    status,
    headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "no-store" },
  });
}
