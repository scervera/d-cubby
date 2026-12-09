# Licensed image downloads

Part of the release and licensing runbook:
[DOCUMENTATION/03-DEVELOPMENT/releasing-and-licensing.md](../../DOCUMENTATION/03-DEVELOPMENT/releasing-and-licensing.md).

How customers with a desktop sync license get the licensed API image (the public image plus
the private `dam-sync` gem). There's no registry and no license server:

1. `bin/publish-private-image 0.3.0` builds the image for amd64 and arm64 from the release
   tag and uploads it to a **private Cloudflare R2 bucket**, `dcubby-releases`. It keeps the
   newest 3 versions.
2. `dcubby license add KEY` or `dcubby upgrade` on a customer's server asks this **Worker**
   at `https://www.d-cubby.com/download/api?version=…&arch=…`, with the key in an
   `Authorization: Bearer` header.
3. The Worker checks the key the same way dam-sync does: the Ed25519 signature against
   dam-sync's public keys, the format, and the expiry plus 14 days' grace. It also checks a
   list of revoked key ids. If the key passes, it answers with a link that works for 15
   minutes and the image's SHA-256. The installer downloads the image from that link
   (served from R2 by the Worker), checks it and loads it into Docker.

Responses: 302 for a good key, 401 for a key that isn't valid, 403 for an expired or
revoked key, and 404 for an unknown version or architecture. Error bodies are one line,
which the installer shows as "The license key was refused: …".

## One-time setup

You need the Cloudflare account that manages the d-cubby.com DNS.

1. **The bucket.** In the dashboard, go to R2 Object Storage (adding a payment method
   if asked; normal use is within the free tier), then Create bucket, named
   `dcubby-releases`. Leave public access off.
2. **An upload token for the publish script.** Go to R2 → Manage API tokens → Create API
   token, with permission "Object Read & Write", applied only to `dcubby-releases`. Copy
   the Access Key ID and Secret Access Key (shown once), and the Account ID from the R2
   overview page. Then save them on your Mac:
   ```bash
   aws configure --profile dcubby-r2     # paste both keys; region: auto; output: json
   echo 'export R2_ACCOUNT_ID=<account id>' >> ~/.zshrc
   ```
3. **A `www` record, if the website doesn't exist yet.** Worker routes only run on
   proxied hostnames. If `www.d-cubby.com` has no DNS record, add a placeholder in DNS
   → Records: type `AAAA`, name `www`, IPv6 `100::`, proxy status Proxied (orange
   cloud). Replace it with the real website's record later; the Worker route keeps working.
4. **Deploy the Worker** from this folder:
   ```bash
   cd packaging/download-worker
   npx wrangler@4 login                          # opens the browser once
   openssl rand -hex 32 | npx wrangler@4 secret put LINK_SECRET
   npx wrangler@4 deploy
   ```
5. **Check it:**
   ```bash
   curl -i 'https://www.d-cubby.com/download/api?version=0.3.0&arch=arm64'
   # 401 "no license key was sent": the Worker is live
   ```

## Each release

Do this **right after** pushing the release tag. `dcubby upgrade` sees a new release at
once, but licensed servers can't upgrade until their image is here. Until then they get
"The licensed image for version … isn't available yet", and they stay on their current
version unchanged. The release workflow's summary page reminds you. Once the workflow
has finished (for example for `v0.3.0`), run:

```bash
export DAM_SYNC_GITHUB_TOKEN=<token with read access to scervera/dam-sync>
bin/publish-private-image 0.3.0
```

Building amd64 on Apple silicon runs under emulation, so expect it to take a while.

## Revoking a license

The revoked list is a Worker secret, so it isn't in this public repository, and changing
it takes effect without a commit or a deploy:

```bash
cd packaging/download-worker
npx wrangler@4 secret put REVOKED_LICENSE_IDS     # paste: lic_abc123,lic_def456
```

A license's id is the `id` in its key's payload, for example `lic_…`. dam-sync's
`bin/license verify KEY` shows it. The command **replaces** the whole list, and Cloudflare
can't show a secret's value again, so keep the current list somewhere private (for example,
next to your record of issued licenses) and paste all of it each time. To clear the list:
`npx wrangler@4 secret delete REVOKED_LICENSE_IDS`.

Revoking stops downloads. To also stop the customer's server from
syncing, the key has to expire: dam-sync checks keys offline, so it can't be told about
revocations.

## When dam-sync adds a signing key

Add the new public key (the base64 body of its PEM) to `PUBLIC_KEYS` in `src/index.js` and
deploy, before issuing keys signed with it.

## Tests

```bash
npm test     # node --test, no dependencies
```

The tests use keys issued by dam-sync's own code with a throwaway signing key, so a change
in how either side checks keys shows up here.
