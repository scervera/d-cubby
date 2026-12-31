# D-cubby

A free, self-hosted digital asset management app for your organization: upload, tag, search and share images, video, audio and documents. Optional AI auto-tagging works with OpenAI, Anthropic Claude, or a local model through Ollama.

D-cubby is built on the [`dam`](https://github.com/scervera/dam) Rails engine and ships as Docker images.

> [!WARNING]
> **Public Beta · Not for production use**
> D-cubby is available for testing and feedback. Do not use it for mission-critical data or as the only copy of any file. Use sample files or copies of existing assets, keep the originals outside D-cubby, and verify that you can restore from a backup before upgrading.

## Contents

- [Install](#install)
- [LAN HTTPS](#lan-https)
- [Behind Cloudflare](#behind-cloudflare)
- [Through a Cloudflare Tunnel](#through-a-cloudflare-tunnel)
- [Network drops](#network-drops)
- [S3 storage](#s3-storage)
- [Everyday commands](#everyday-commands)
- [Upgrading](#upgrading)
- [Backups](#backups)
- [Starting over](#starting-over)
- [Automating the install](#automating-the-install)
- [Community Edition and Licensed Edition](#community-edition-and-licensed-edition)
- [Private build with desktop sync](#private-build-with-desktop-sync)
- [Troubleshooting](#troubleshooting)
- [Development](#development)
- [License](#license)

## Install

D-cubby runs as a few Docker containers on one server.

### What you need

- A Linux server (or a Mac/PC with Docker Desktop for testing) with **2 CPU cores, 4 GB RAM**
  and enough disk for your files. Intel/AMD (amd64) and ARM (arm64) both work.
- **Docker** with the Compose plugin. On Linux, the installer offers to install it if it's
  missing (see [Installing Docker](#installing-docker)). On a Mac or PC, install Docker
  Desktop or OrbStack first.
- For access from the internet: a **domain name** (e.g. `dam.example.org`) with a DNS record
  pointing at the server, and ports **80 and 443** open. D-cubby gets an HTTPS certificate
  automatically. On a private network without a domain, choose **LAN HTTPS**: D-cubby makes
  its own certificates, and each computer trusts it once (see [LAN HTTPS](#lan-https)).
  Plain HTTP over the server's IP address also works, but only in a browser: the Mac app
  and network drops need HTTPS. Behind Cloudflare's proxy, D-cubby uses a Cloudflare Origin
  Certificate instead (see [Behind Cloudflare](#behind-cloudflare)). With a Cloudflare
  Tunnel you already run, on the server or on the host of its VM, no ports need to be open (see
  [Through a Cloudflare Tunnel](#through-a-cloudflare-tunnel)).

### Run the installer

First install the `dcubby` command, which installs, upgrades and runs D-cubby.

> [!WARNING]
> D-cubby is a public beta, not for production use. Install it with sample files or copies, and keep your originals outside D-cubby.

On a Mac with [Homebrew](https://brew.sh):

```bash
brew install scervera/tap/dcubby
```

On Linux (or a Mac without Homebrew):

```bash
curl -fsSL https://github.com/scervera/d-cubby/releases/latest/download/get-dcubby.sh | bash
```

As root it goes in `/usr/local`, otherwise in `~/.local` (make sure `~/.local/bin` is on
your `PATH`). For a specific release: `DCUBBY_VERSION=0.3.0` before `bash`.

**Pre-releases** (versions like `0.9.0-beta.1`) never come from `releases/latest`. To
install one, use the `get-dcubby.sh` attached to it, which installs exactly that version
(each release's notes show the command):

```bash
curl -fsSL https://github.com/scervera/d-cubby/releases/download/v0.9.0-beta.1/get-dcubby.sh | bash
```

or the newest one, whatever it is: `DCUBBY_CHANNEL=beta` before `bash`. dcubby then stays
on the beta channel when it upgrades. Homebrew has releases only.

Then install D-cubby:

```bash
dcubby install
```

**No Docker on the server yet?** On Linux, `dcubby install` offers to install it. To install it
without being asked, run this instead:

```bash
dcubby install --install-docker
```

See [Installing Docker](#installing-docker) for what it does and when to install Docker yourself.

D-cubby's settings and Compose files go in `/opt/d-cubby` when you run as root and
`~/d-cubby` otherwise; choose another folder with `dcubby install --home /srv/d-cubby`.
dcubby remembers the folder.

Without dcubby, the release bundle works as before: download
`.../releases/latest/download/d-cubby.tar.gz`, unpack it, and run `./install.sh` in the
`d-cubby` folder. Each release lists a `.sha256` checksum for every download.

The installer asks a few questions and tests each answer live before saving:

| Step | What it asks |
|------|--------------|
| Address | Domain name (HTTPS), a domain behind Cloudflare's proxy, an address on your network with LAN HTTPS, or IP address (plain HTTP) |
| Upload size | Largest file people may upload |
| File storage | This server's disk (a Docker volume or a folder you choose), or S3-compatible storage (AWS S3, Cloudflare R2, Backblaze B2, Wasabi, your own MinIO/Garage) |
| Watched folders | Optional folders on this server (local disks, USB drives, mounted NAS shares) to import files from |
| Email | Optional SMTP server for invitations and password resets |
| AI auto-tagging | Optional: Anthropic Claude, OpenAI, or a local model (Ollama, LM Studio, vLLM) |
| Face detection | Optional: AWS Rekognition |

It writes everything to `.env` (readable only by you), starts D-cubby and prints:

```
D-cubby is running at https://dam.example.org
  Finish setup in your browser: https://dam.example.org/setup
  Setup token:                  1a2b3c4d-…
```

Open the setup page, enter the token, and create your organization and owner account.

## Installing Docker

If Docker is missing on a Linux server, `dcubby install` offers to install it. If you say yes,
it downloads and runs [Docker's official install script](https://get.docker.com), which adds
Docker's package repository and installs Docker Engine with Compose. It needs root or `sudo`.
Docker's script supports the common distributions (Debian, Ubuntu, Raspberry Pi OS, Fedora,
CentOS, RHEL).

Docker [doesn't recommend its script for production servers](https://docs.docker.com/engine/install/ubuntu/#install-using-the-convenience-script):
it installs the newest version, with few choices. For a production server, another
distribution, or control over Docker's version,
[install Docker yourself](https://docs.docker.com/engine/install/) first.

If you don't run the installer as root, it also adds you to the `docker` group, so that you can
run D-cubby without `sudo`. **Anyone in that group can control the whole server, as root can.**
The installer carries on by itself; in other terminals, log out and in again before you use
`dcubby`.

To install Docker without being asked, for example in a script:

```bash
dcubby install --install-docker
```

With `--non-interactive`, Docker is only installed if you add `--install-docker`. An existing
Docker is never changed or upgraded.

## LAN HTTPS

On a home or office network without a domain name, choose *An address on this network, with
HTTPS* and enter the server's IP address (for example `10.0.0.98`). D-cubby's own
certificate authority signs the certificate for that address. Each computer trusts the
authority once:

```bash
dcubby ca-cert            # writes d-cubby-root-ca.crt and prints its SHA-256 fingerprint
```

Then trust that file in **Keychain Access** on a Mac (System keychain, **Always Trust**), or
in **Trusted Root Certification Authorities** on Windows. Until then, browsers warn about
the certificate and the Mac app reports an App Transport Security error.

The authority stays the same through a reset or a restore: `.env` and backups keep a copy.
Step-by-step instructions for each kind of computer are in the
[install guide](DOCUMENTATION/01-INSTALL/README.md#lan-https).

## Behind Cloudflare

If your domain's DNS is on Cloudflare, D-cubby can sit behind its proxy (the orange cloud).
Create an Origin Certificate in Cloudflare (**SSL/TLS → Origin Server**), set the DNS record
to **Proxied** and the encryption mode to **Full (strict)**. Then choose *A domain name behind
Cloudflare's proxy* at the installer's address step, and paste the certificate and its key
when it asks. D-cubby serves that certificate, takes each visitor's
address from Cloudflare, and `dcubby check` tests the setup.

Cloudflare refuses requests over 100 MB, so the web app uploads in pieces. Finder and
Windows send drops whole: give drop folders their own **DNS only** address (the installer
asks) for larger files. Details in the
[install guide](DOCUMENTATION/01-INSTALL/README.md#behind-cloudflare).

**Turn Cloudflare's caching off for your D-cubby name**, behind the proxy or through a
tunnel: a cache rule for the hostname with **Bypass cache**, last in the list. Caching rules
made for another site on the same domain (APO, or caching everything under `/uploads/`)
would otherwise hand one person's answers to others and make uploads look stuck. Steps in
the [install guide](DOCUMENTATION/01-INSTALL/README.md#turning-off-cloudflares-caching);
`dcubby check` tests it.

## Through a Cloudflare Tunnel

If `cloudflared` already runs, for example for your other web apps, D-cubby can use its
tunnel: no ports open on your router, and no certificate, since Cloudflare serves HTTPS.
Choose *A domain name through a Cloudflare Tunnel you already run* at the installer's
address step. With `cloudflared` on the same server, D-cubby listens on `127.0.0.1` only, on
port 80 unless you choose another, and the installer prints the route to add to your tunnel
(`dam.example.org` → `http://localhost:80`). With `cloudflared` on another machine, such as
the host of the VM D-cubby runs in (perhaps with a reverse proxy like Caddy), D-cubby listens
on the VM's network address instead, and the route points there. `dcubby check` tests it.

Cloudflare refuses requests over 100 MB, through a tunnel too: the web app uploads in pieces,
but network drops are limited to 100 MB a file. Turn Cloudflare's caching off for the name,
as behind the proxy (above). Details in the
[install guide](DOCUMENTATION/01-INSTALL/README.md#through-a-cloudflare-tunnel).

## Network drops

People can copy files into a watched folder from Finder, Windows File Explorer or
Cyberduck, signing in with their email and an app password. D-cubby imports each file
as the person who dropped it. Owners and admins turn drops on per folder in **Settings →
Watched folders**, and choose who may drop. It needs HTTPS (a domain or LAN HTTPS). See
[DOCUMENTATION/04-USING/network-drops.md](DOCUMENTATION/04-USING/network-drops.md).

## S3 storage

With S3-compatible storage, browsers upload files straight into the bucket in 16 MB parts,
instead of through the server. That needs a CORS rule on the bucket that lets your
D-cubby address `PUT` and exposes the `ETag` header, and an https bucket address for
browsers (`S3_PUBLIC_ENDPOINT` for your own MinIO or Garage on plain http). Until then,
uploads go through the server. `dcubby check` says which way they go, and shows the rule to
add. See the [install guide](DOCUMENTATION/01-INSTALL/README.md#s3-storage).

## Everyday commands

| Task | Command |
|------|---------|
| Change settings | `dcubby reconfigure` (all of them, in order) · `dcubby reconfigure --specify` (pick one group, such as email or backups) |
| Test storage, email, texts, AI and faces | `dcubby check --test-email you@example.org --test-mobile +15551234567` |
| LAN HTTPS: save the certificate computers must trust | `dcubby ca-cert` |
| Back up now / list / restore | `dcubby backup` · `dcubby backup list` · `dcubby restore` (see [Backups](#backups)) |
| Upgrade | `dcubby upgrade` |
| Status / logs | `dcubby status` · `dcubby logs` |
| Stop / start | `dcubby stop` · `dcubby start` |
| Anything else in Docker Compose | `dcubby compose …` |

Without dcubby, run `./install.sh --reconfigure`, `./install.sh --check` and
`docker compose …` in the install folder.

Settings that live in `.env` (address, storage, email, AI, secrets) can only be changed
with `dcubby reconfigure`; Settings → System status in the app shows them and
can test them. Your organization's name, logo, language, users and recycle-bin period are
changed in the app.

## Upgrading

Back up first (see [Backups](#backups)). Then:

```bash
dcubby upgrade                   # the newest release
dcubby upgrade --version 0.3.0   # a specific one
dcubby upgrade --channel beta    # the newest version, pre-releases included (remembered)
```

A dcubby that is itself a pre-release stays on the beta channel, so it never goes back to an
older release; `--channel stable` returns to releases only.

It updates the dcubby command first (through Homebrew if that's how you installed it),
then the install folder's Compose files and the images, and restarts D-cubby. Your
settings are kept, and database changes are applied when the new version starts.

**Installed before dcubby existed** (from a release folder with `./install.sh`)? Install
dcubby as above, then run `dcubby upgrade` once inside that folder. From then on dcubby
remembers it.

Without dcubby: download the new release bundle into the folder **above** your install
folder (it unpacks over `d-cubby/` and leaves `.env` alone), then run
`./install.sh --upgrade` in the install folder.

Your data lives in Docker volumes (`d-cubby_pgdata`, `d-cubby_storage`), not in the folder,
so every install folder on a server uses the same data. If the installer finds that data
but no `.env` that opens it, it stops and asks what to do: use the earlier `.env`, reset
the database password (your data stays; settings are asked again and everyone signs in
again), delete the data and start fresh, or stop.

## Backups

D-cubby backs up to a folder on the server: a second disk, a USB drive, or a network
share (NAS) mounted there. Each backup holds:

- **the database**: assets, collections, tags, users and the organization's settings;
- **the stored files**: originals, thumbnails, previews and the logo, from the server's
  disk or your S3 bucket. Each file is copied once and shared by every later backup, so
  only new files are copied each time;
- **the settings (`.env`)**, encrypted with your backup passphrase.

Set it up during install, or later:

```bash
dcubby backup setup     # choose the folder and the backup passphrase
dcubby backup           # back up now
dcubby backup list      # the backups in the folder
```

> **Keep the backup passphrase safe, away from the server** (a password manager, or on
> paper). If you forget it, the settings in your backups can't be opened, by you or
> anyone else, D-cubby support included: there is no reset. Your library can still be
> restored without it, but email, storage, AI and license settings would have to be
> entered again. A backup's database and files aren't encrypted, so keep the backup
> folder private.

Choose a different disk from D-cubby's own, so that one failed disk can't take both. A
change of passphrase applies to new backups only: older ones keep the passphrase they
were made with.

### Schedule and the Backups page

Once backups are set up, owners and admins can manage them in **Settings → Backups**:

- **Back up automatically** once a day at a chosen hour (off until you choose one), or
  start a backup with **Back up now**;
- **Backups to keep** (14 unless changed): after each backup, older ones beyond that
  number are removed, along with stored files no kept backup needs. Backups made with
  `dcubby backup` count too;
- the last backup, the next one, the history of recent backups (failed ones included)
  and the backups in the folder.

If a backup fails, owners and admins get an email, as long as email is set up. The
folder and the passphrase can only be changed on the server, with `dcubby backup setup`.

### Off-site copy

A backup on the same premises doesn't survive a fire, a flood or a theft. D-cubby can also
copy each backup to one S3-compatible bucket somewhere else: AWS S3, Cloudflare R2,
Backblaze B2, Wasabi, or your own MinIO or Garage at another site. Create a private bucket
and a key that can reach only that bucket (it needs to list, read, write and delete), then:

```bash
dcubby backup offsite        # the endpoint, bucket, folder in the bucket and key; tested live
dcubby backup list --offsite # the backups in the bucket
```

(`dcubby backup setup` offers it too.) Each backup is made in the folder first, then copied:
after the first copy, only new files are sent. The bucket keeps as many backups as the
folder (**Backups to keep**). If a copy fails, the backup in the folder is still made,
owners and admins get an email, and the next backup sends everything the bucket is
missing. Settings → Backups shows when the last copy was made.

As in the folder, the database and files are stored as they are; only the settings are
encrypted (with the backup passphrase). Use one bucket folder per server.

### Restoring

```bash
dcubby restore                       # the newest backup
dcubby restore 20261213-020000       # a particular one (see dcubby backup list)
```

It shows the backup and asks before changing anything. It offers to back up the library
as it is first, replaces the database with the backup's, and copies back any stored files
that are missing. D-cubby is stopped while it runs. A backup made by a newer version of
D-cubby is refused: upgrade first.

**On a new server**, install D-cubby (`dcubby install`), attach the backup disk, then:

```bash
dcubby restore --from /Volumes/Backups/d-cubby-backups --with-settings
```

**From the off-site copy**, set up backups (`dcubby backup setup`, including the off-site
bucket), then:

```bash
dcubby restore --offsite --with-settings              # the newest backup in the bucket
dcubby restore 20261213-020000 --offsite              # a particular one
```

It downloads the backup into the backup folder first (only the stored files the folder
doesn't have), then restores it as above. `--from DIR` downloads it into another folder.

`--with-settings` asks for the backup passphrase and also restores the settings saved
in the backup: email, file storage (S3), AI, face detection, the license, and the keys
that keep people signed in. The new server keeps its own address, ports, folders and
database password. Afterwards, `dcubby check` tests the restored settings.

Without dcubby: `./install.sh --backups`, `--backup-offsite`, `--backup`, `--list-backups`
and `--restore` (`--backup-id ID`, `--from DIR`, `--offsite`, `--with-settings`) in the
install folder. For scripts:
`./install.sh --restore --non-interactive --yes`, with the passphrase in
`RESTORE_PASSPHRASE` when restoring settings.

## Starting over

```bash
./install.sh --reset
```

deletes this server's D-cubby data (the database, uploaded files in the Docker volume and
the HTTPS certificates), moves `.env` aside, and runs a fresh install. It first lists what
will be deleted, offers to back up the database (and the files), and only deletes after you
type `delete`. Folders you chose for files, attached folders and S3 buckets are never
touched. For scripts: `./install.sh --reset --non-interactive --yes` (it still backs up
the database to the install folder first).

With LAN HTTPS, it first asks whether to keep the certificate authority your computers
trust (the default, and what `--non-interactive` does).

## Automating the install

`./install.sh --non-interactive` reads the same names as `.env` from the environment
(see `.env.example`), plus `APP_DOMAIN` (HTTPS) or `APP_HOST` (plain HTTP, or LAN HTTPS
with `CADDY_TLS=internal`):

```bash
APP_DOMAIN=dam.example.org STORAGE_PROVIDER=local \
DAM_AI_PROVIDER=anthropic DAM_AI_API_KEY=sk-ant-… \
./install.sh --non-interactive
```

Through a Cloudflare Tunnel you already run, add `CADDY_TLS=tunnel`, and `HTTP_PORT` for the
port the tunnel sends requests to (80 if left out); with `cloudflared` on another machine,
add `TUNNEL_CONNECTOR=remote` too. The
[install guide](DOCUMENTATION/01-INSTALL/README.md#automating-the-install) has the
Cloudflare proxy's options too.

## Community Edition and Licensed Edition

D-cubby comes in two editions. The installer asks which one you're installing.

- **Community Edition:** free for noncommercial use under the
  [PolyForm Noncommercial license](https://polyformproject.org/licenses/noncommercial/1.0.0).
- **Licensed Edition:** adds desktop sync for the D-cubby Mac app, which syncs your library
  to a Mac and drags files into Finder and Final Cut Pro, and allows business use. It
  doesn't allow reselling D-cubby, modified or not, or offering it as a hosted service.
  Licenses are available at https://www.d-cubby.com.

To install the Licensed Edition, choose it when the installer asks and paste your license
key, or pass it up front with `dcubby install --license DCUBBY1.…`. The installer shows who
the key is for, when it expires and how many Macs it covers. If the licensed image can't be
downloaded, you can try again, enter another key or continue with the Community Edition.

To switch an existing server:

```bash
dcubby license add DCUBBY1.…    # Licensed Edition: downloads the licensed image and restarts D-cubby
dcubby license status           # who it's for, when it expires, devices in use
dcubby license remove           # back to the Community Edition
```

Switching changes only the API image; your data, users and files stay. If the key is
refused or the download fails, nothing changes. Keep the key private: it's saved in `.env`
and it's what downloads the licensed image. Upgrades download the matching licensed image
automatically.

Without dcubby: `./install.sh --license DCUBBY1.…` and `./install.sh --remove-license`.

## Private build with desktop sync

Desktop sync for the D-cubby Mac app comes from `dam-sync`, a private gem. The public
images don't include it. To build an API image that does, you need a GitHub token with
read access to the `dam-sync` repository:

```bash
export OPTIONAL_GEMS=sync DAM_SYNC_GITHUB_TOKEN="$(gh auth token)"   # your gh login can read dam-sync
./install.sh --build                # or: docker compose -f docker-compose.yml -f docker-compose.build.yml up -d --build
```

- The API and worker image is named `ghcr.io/scervera/d-cubby-api-sync`, not
  `d-cubby-api`, so it can't be mistaken for the public image.
- **Never push it to a public registry.** It contains dam-sync's source code. The token
  is used only during the build and isn't stored in the image.
- The installer saves `OPTIONAL_GEMS=sync` in `.env`, so later runs and Compose keep
  using the private image. Keep using `--build` with the installer to rebuild it.
- To check which one you're running: `docker image inspect <image>` shows
  `BUNDLE_WITH=sync` only in the private image.
- **Publishing for customers:** `bin/release VERSION` builds it for amd64 and arm64 as
  part of each release, and uploads it to the private R2 bucket that
  `www.d-cubby.com/download/api` serves to license holders. See
  `packaging/download-worker/README.md` for that Worker and its one-time setup.
- **Desktop sync needs a license key.** The installer asks for it when the Licensed
  Edition is chosen (or `OPTIONAL_GEMS=sync` is set). To add or replace it later, run `./install.sh --reconfigure` (it shows the end
  of the current key). With `--non-interactive`, set `DAM_SYNC_LICENSE`. Customers don't
  build: `dcubby license add KEY` downloads the image (see the section above). Without a
  valid key, the sync API refuses
  requests, and the Mac app says why. Signed-in devices can still be listed and removed
  under Settings → Devices. Keep the key secret: it also downloads the private image.

## Troubleshooting

- **Downloading the images fails with "denied" or "incorrect username or password":** a saved
  Docker sign-in is wrong or expired, and Docker sends it even for public images. Run
  `docker logout ghcr.io` (D-cubby's images) or `docker logout` (Docker Hub: Caddy and
  PostgreSQL), then try again.
- **Behind Cloudflare: uploads stay at "Adding to the library":** a caching rule in the
  Cloudflare zone (often one made for another site on the same domain, such as APO) caches
  D-cubby's API. `dcubby check` says so; turn caching off for D-cubby's name as in the
  [install guide](DOCUMENTATION/01-INSTALL/README.md#turning-off-cloudflares-caching).
- **The site doesn't load over HTTPS:** check that the domain's DNS points at the server
  and that ports 80 and 443 are open; `docker compose logs caddy` shows certificate errors.
- **LAN HTTPS: "not secure", or an App Transport Security error in the Mac app:** the
  computer doesn't trust D-cubby's certificate authority yet, or you opened another address
  than the one chosen at install. See [LAN HTTPS](#lan-https).
- **Behind Cloudflare: too many redirects, or error 413, 521, 522, 524, 525 or 526:** see the
  [install guide's troubleshooting](DOCUMENTATION/01-INSTALL/README.md#troubleshooting).
  Most often: set the encryption mode to **Full (strict)**, and run `dcubby check`.
- **Uploads fail with a folder you chose for files:** the app runs as user id 1000 —
  `sudo chown -R 1000:1000 /your/folder`.
- **With S3 storage, uploads go through the server:** run `dcubby check`, which says why
  and shows the bucket's CORS rule to add. See [S3 storage](#s3-storage).
- **A local AI model can't be reached:** use the server's network address, not
  `localhost` (inside a container that means the container itself).
- **"dependency failed to start: container d-cubby-api-1 is unhealthy" with
  `password authentication failed` in `docker compose logs api`:** the database was created
  by an earlier install with a different `.env`. Run `./install.sh` again (without a `.env`
  in the folder) and pick one of the options it offers; see [Upgrading](#upgrading).
- **Lost the setup token:** `dcubby status` shows it, with the setup address, until the first
  account exists. It's also `SETUP_TOKEN` in `.env`. It stops working once the first account
  exists.

The same guide, packaged with each release, is in
[DOCUMENTATION/01-INSTALL/README.md](DOCUMENTATION/01-INSTALL/README.md).

## Development

Requirements: Ruby (see `apps/api/.ruby-version`), Node 24, Docker.

```bash
bin/dev        # Postgres (Docker), Rails API, Solid Queue worker, Next.js
open http://localhost:4080
bin/dev-stop
```

See [AGENTS.md](AGENTS.md) for commands and conventions. Releasing, the licensed desktop
sync image and license keys: [releasing-and-licensing.md](DOCUMENTATION/03-DEVELOPMENT/releasing-and-licensing.md).

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). Free for noncommercial use, including by charities, educational institutions, public research organizations and government bodies. Business use needs a license for the Licensed Edition, from https://www.d-cubby.com; it doesn't allow reselling D-cubby, modified or not, or offering it as a hosted service.
