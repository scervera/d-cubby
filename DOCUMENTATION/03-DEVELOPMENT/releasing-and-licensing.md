# Releasing and licensing

The maintainer's runbook: how a release reaches customers, how the licensed desktop sync image
is published, and how licenses are issued, renewed and revoked. Customer-facing instructions
are in [01-INSTALL](../01-INSTALL/README.md).

## How the pieces fit

| Piece | What it is | Where |
|---|---|---|
| Public images | `ghcr.io/scervera/d-cubby-api` and `-web`, built by the release workflow | `.github/workflows/release.yml` |
| Release bundle | `dcubby`, `install.sh`, the Compose files, attached to each GitHub release | same workflow |
| `dcubby` command | Installs, upgrades and licenses a server; wraps `install.sh` | [`dcubby`](../../dcubby) |
| Homebrew formula | `brew install scervera/tap/dcubby`, written to `scervera/homebrew-tap` by the workflow | [`packaging/homebrew/dcubby.rb`](../../packaging/homebrew/dcubby.rb) |
| Get script | `curl … get-dcubby.sh \| bash`, for Linux and Macs without Homebrew | [`packaging/get-dcubby.sh`](../../packaging/get-dcubby.sh) |
| Licensed image | The API image plus the private `dam-sync` gem (desktop sync), never in a registry | built by [`bin/publish-private-image`](../../bin/publish-private-image) |
| Image storage | Private Cloudflare R2 bucket `dcubby-releases`, newest 3 versions | Cloudflare dashboard |
| Download Worker | `www.d-cubby.com/download/api`: checks the license key, hands out a 15-minute link | [`packaging/download-worker`](../../packaging/download-worker/README.md) |
| License keys | `DCUBBY1.…`, signed offline with your Ed25519 private key; checked by dam-sync on the server and by the Worker | `bin/license` in the private dam-sync repository |

A customer's server needs nothing from us at runtime. The key is checked offline by dam-sync,
and only downloads (installing or upgrading the licensed image) go through the Worker.

## Secrets and where they live

| Secret | Used for | Lives in | Notes |
|---|---|---|---|
| License signing key (Ed25519 private key) | Issuing license keys | A private file outside every repository, plus a backup | Losing it means you can't issue keys; leaking it means anyone can. Its public key ships in dam-sync and the Worker. |
| GitHub access to `scervera/dam-sync` | Building the licensed image | Your `gh` login (`gh auth login`) | Used automatically; `DAM_SYNC_GITHUB_TOKEN` overrides it. No separate token to create or store. |
| R2 API token and endpoint | Uploading images | The `dcubby-r2` profile in `~/.aws/` on your Mac | Object Read & Write on `dcubby-releases` only. |
| `HOMEBREW_TAP_TOKEN` | The workflow writing the formula | GitHub → d-cubby → Settings → Secrets → Actions | Fine-grained, Contents write on `scervera/homebrew-tap` only. **It expires**: see below. |
| `LINK_SECRET` | Signing download links | Cloudflare (Worker secret) | Replacing it only invalidates links issued in the last 15 minutes. |
| `REVOKED_LICENSE_IDS` | Refusing downloads to revoked licenses | Cloudflare (Worker secret) | Can't be read back: keep your own copy. |

## One-time setup

1. **Homebrew tap.** Create the public repository `scervera/homebrew-tap`. Create a
   fine-grained token with Contents read & write on that repository only. Store it with
   `gh secret set HOMEBREW_TAP_TOKEN -R scervera/d-cubby`. Put the token's expiry date
   in your calendar. When it expires, releases still succeed, but the Homebrew job only
   warns "HOMEBREW_TAP_TOKEN isn't set" or fails to push, and Homebrew users stop
   getting updates. To renew, make a new token and run the same `gh secret set`.
2. **Cloudflare:** the R2 bucket, the upload token (saved in the `dcubby-r2` aws profile
   with its endpoint), the `www` record and the Worker deploy. See the
   [Worker README](../../packaging/download-worker/README.md#one-time-setup).
3. **License signing key:** made once by the dam-sync agent. Keep it outside every
   repository, with an offline backup.

## Each release

From an up-to-date `main` that's green in CI:

If the release changes uploads, downloads, streaming or backups (a new `dam` gem version
counts), first run the API tests against a test bucket on R2:
[Testing with S3 storage](s3-storage-tests.md#against-r2). CI already runs them on Garage,
but only R2 shows what R2 does differently.

```bash
bin/release 0.3.1
```

It runs the whole release and tells you what it's doing:
1. **Checks:** `main` is checked out, clean, pushed, and green in CI, and
   `docker/Caddyfile` trusts Cloudflare's current address ranges (`bin/cloudflare-ranges`).
   Servers behind Cloudflare's proxy use that list to find each visitor's address. If
   Cloudflare changed it, the script prints the line to paste: merge that to `main` first.
2. **Tag:** it shows the commit, asks for confirmation, then tags `v0.3.1` and pushes the
   tag. Version numbers come only from the tag.
3. **Waits for the Release workflow:** the public images, the GitHub release with the
   bundles and `get-dcubby.sh`, and the Homebrew formula. It warns if the Homebrew token
   is missing or expired.
4. **Publishes the licensed image:** `bin/publish-private-image` builds amd64 and arm64
   from the tag and uploads them to R2. amd64 builds under emulation on Apple silicon, so
   this step takes a while.

If anything stops it (a failed upload, a closed laptop), run the same command again. It
skips the steps that are done, including architectures that are already uploaded.

A version can be released only once. If its tag isn't on the latest commit of `main`, for
example because it was released earlier and more pull requests have merged since,
`bin/release` lists what that release is missing and asks before resuming it. To ship the
new work, release the next version instead.

Run it straight through. From the moment the tag is out, `dcubby upgrade` offers the new
version everywhere. Licensed servers that try before step 4 finishes get "The licensed
image for version 0.3.1 … isn't available yet" and stay on their current version.

Afterwards, check from outside if you like:
```bash
brew update && brew upgrade dcubby && dcubby version
```
and run `dcubby upgrade` on a test server.

If dam-sync changed, bump its tag in `apps/api/Gemfile` and run
`BUNDLE_WITH=sync bundle lock` before releasing.

**Release titles** read "D-cubby VERSION (Public Beta)" (set in the release workflow;
drop the suffix and the notices at 1.0). **Release notes** start with the public beta notice and the install and upgrade commands
for that exact version, from [`packaging/release-notes.md`](../../packaging/release-notes.md);
GitHub's generated list of changes follows. `packaging/make-release-assets.sh` builds the
notes and every file the release publishes (the workflow runs it; so do the tests).

**Pre-releases** (tags with a hyphen, for example `v0.3.0-beta.1`) don't become "latest",
so `releases/latest`, the stable channel and Homebrew skip them. To get one:
- **Fresh install:** the `get-dcubby.sh` attached to the pre-release installs exactly it:
  `curl -fsSL https://github.com/scervera/d-cubby/releases/download/v0.3.0-beta.1/get-dcubby.sh | bash`
  (the release notes show this command). `DCUBBY_CHANNEL=beta` before `bash` installs the
  newest version, pre-releases included; `DCUBBY_VERSION=0.3.0-beta.1` picks one.
- **Upgrade:** `dcubby upgrade --version 0.3.0-beta.1`, or `dcubby upgrade --channel beta`
  for the newest (remembered). A dcubby that is a pre-release stays on the beta channel, so
  a plain `dcubby upgrade` never takes a beta back to an older release.
- **Homebrew installs** can't take pre-releases: `dcubby upgrade` says how to switch to the
  get script. Servers whose dcubby predates the beta channel follow only `releases/latest` until
  they run `dcubby upgrade --version` once.

The beta channel finds versions through the GitHub API (60 requests an hour per address
without a token). `bin/release 0.3.0-beta.1` publishes the licensed image too, for testing
licensed upgrades. Test the channel logic with `test/installer/release_channels_test.sh`
(a local stand-in for GitHub; nothing is published).

**A broken release:** publish a fixed patch release (`v0.3.1`) rather than deleting tags.
Servers that already upgraded move forward with `dcubby upgrade`.

## Licenses

### Selling one

1. **Issue the key** with your private signing key. `bin/license` is in the private dam-sync
   repository, not in d-cubby, so run it from your dam-sync checkout:
   ```bash
   cd ~/path/to/dam-sync
   bin/license issue --customer "Acme Media" --expires 2027-12-31 --max-devices 25 --private-key ~/path/to/signing-key.pem
   ```
   Leave out `--max-devices` for no device limit. The output is the key (`DCUBBY1.…`).
   Its id (`lic_…`) is shown by `bin/license verify KEY`.
2. **Record it privately:** customer, license id, expiry, device limit and the key.
   Use your own records (a spreadsheet or password manager), never a repository.
3. **Send the customer the key,** with:
   ```bash
   dcubby license add DCUBBY1.…
   ```
   That downloads the licensed image and turns on desktop sync. Their data stays.
   `dcubby license status` shows the customer name, expiry and devices in use.

### Renewing

Issue a new key with the later expiry date and send it. The customer runs
`dcubby license add NEWKEY`, which replaces the old key. Keys keep working for 14 days after
they expire (the grace period). After that, the sync API refuses requests, and the Mac app
says the license expired on that date. Downloads are refused too.

### Revoking

Add the license id to the Worker's revoked list. See the
[Worker README](../../packaging/download-worker/README.md#revoking-a-license). That stops
new downloads and upgrades of the licensed image. A server that already has the image keeps
syncing until the key expires, because dam-sync checks keys offline. To limit that, issue
keys with shorter terms (for example a year) and renew them.

### Changing the signing key

If the private key may have leaked, or to rotate it:
1. Generate a new key pair. The dam-sync README, "Rotating keys", has the steps.
2. Add its public key to dam-sync's `PUBLIC_KEYS` and release dam-sync. Add it to
   `PUBLIC_KEYS` in `packaging/download-worker/src/index.js` and deploy the Worker.
3. Release D-cubby with the new dam-sync, then sign new keys with the new private key.
4. After a leak, reissue current customers' keys with the new key. Then remove the old
   public key from both places, and release and deploy again.

## Not built yet

- The Mac app's distribution: a notarized Developer ID DMG and Sparkle updates (in the
  private `scervera/d-cubby-mac` repository).
- The rest of www.d-cubby.com: the purchase page and the Mac app download.
