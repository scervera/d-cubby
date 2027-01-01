# Installing D-cubby

D-cubby is a free, self-hosted digital asset library for your organization. It runs as a
few Docker containers on one server.

> [!WARNING]
> **Public Beta · Not for production use**
> D-cubby is available for testing and feedback. Do not use it for mission-critical data or as the only copy of any file. Use sample files or copies of existing assets, keep the originals outside D-cubby, and verify that you can restore from a backup before upgrading.

## What you need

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
  and network drops need HTTPS.
- **Using Cloudflare's proxy?** D-cubby can sit behind it with a Cloudflare Origin
  Certificate (see [Behind Cloudflare](#behind-cloudflare)).
- **Already running a Cloudflare Tunnel, on the server or on the host of its VM?** D-cubby
  can use it, with no open ports and no certificate (see [Through a Cloudflare Tunnel](#through-a-cloudflare-tunnel)).

## Install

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
| Address | Domain name (HTTPS), a domain behind Cloudflare's proxy, a domain through a Cloudflare Tunnel you already run, an address on your network with LAN HTTPS, or IP address (plain HTTP) |
| Upload size | Largest file people may upload |
| File storage | This server's disk (a Docker volume or a folder you choose), or S3-compatible storage (AWS S3, Cloudflare R2, Backblaze B2, Wasabi, your own MinIO/Garage). For a folder, the installer lists this server's disks, then the folders at the top of the one you pick; you can create a new folder there or type a full path |
| Watched folders | Optional folders on this server (local disks, USB drives, mounted NAS shares) to import files from, picked the same way |
| Email | Optional: your email service (Brevo, Postmark, SendGrid, Mailgun, Amazon SES, Resend, Google, or another SMTP server) for invitations and password resets. See [Email](#email) |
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
HTTPS*. The installer then asks whether to announce D-cubby on the network (see
[Bonjour](#bonjour-and-local-names)) and suggests a `.local` name: `dcubby.local` on Linux,
or the Mac's own name (like `studio-mac.local`) when D-cubby runs on a Mac. You can also
enter the server's IP address (for example `10.0.0.98`), or a name every computer can look up.

D-cubby's own certificate authority signs the certificate for that exact address, so always
use it. A `.local` name keeps working when the router gives the server a new IP address. With
an IP address, reserve it for the server in your router (a DHCP reservation), or people's
links stop working when it changes.

Browsers, the Mac app and Finder only accept the certificate once the computer trusts
D-cubby's certificate authority. On each computer, open the trust page:

```
http://<your address>/trust       (for example http://dcubby.local/trust)
```

It downloads the root certificate (`dcubby-ca.crt`), shows its SHA-256 fingerprint and the
steps for each kind of computer. It works without signing in and over plain HTTP, because the
computer can't open the HTTPS site yet. You can also save the certificate on the server:

```bash
dcubby ca-cert            # writes d-cubby-root-ca.crt and prints its SHA-256 fingerprint
```

Then, on each computer:

- **Mac:** double-click it and add it to the **System** keychain. In Keychain Access, open
  *Caddy Local Authority*, expand **Trust** and set *When using this certificate* to
  **Always Trust**. Without this, the Mac app reports an App Transport Security error.
- **Windows:** double-click it, choose **Install Certificate** → **Local Machine**, and place
  it in **Trusted Root Certification Authorities**.
- **iPhone and iPad:** AirDrop or email it, install the profile in Settings, then turn it
  on under Settings → General → About → Certificate Trust Settings.

Check that the fingerprint shown there matches the one `dcubby ca-cert` printed on the
server (`dcubby check` prints it too). This matters when you download it from the trust page:
it comes over plain HTTP, so someone else on the same network could hand out their own
certificate instead. The certificate is public (its private key never leaves the server), so
the page gives nothing away.

You trust the authority once. Every computer depends on it, so D-cubby keeps it:

- `.env` holds a copy (`CADDY_LOCAL_CA`, a secret like the others), and each backup saves
  it with the settings, encrypted with the backup passphrase.
- `--reset` offers to keep it (the default).
- Restoring a backup with its settings on a new server puts it back, so the computers
  that trusted the old server trust the new one.

If you choose a new one, trust it again on every computer.

### Bonjour and .local names

With *An address on this network* (LAN HTTPS or plain HTTP), D-cubby can announce itself on
the local network with Bonjour (mDNS):

- The Mac app lists it under **On this network** when you sign in.
- Its `.local` name finds it whatever IP address it has.

**On Linux,** the `bonjour` service does this (it uses the server's own network, which only
Linux gives a container). The name is `dcubby.local`, or `dcubby-2.local` if another device
already has it. If another device starts answering for the same name later, D-cubby stops
announcing and logs why (`dcubby logs bonjour`), because the certificate is for that name.

**On a Mac,** a LaunchAgent (`~/Library/LaunchAgents/org.dcubby.bonjour.plist`) announces
D-cubby under the Mac's own name, while you're logged in. Change the name in System
Settings → General → Sharing *before* you choose it: the certificate is made for it. A
second install on the same Mac (with its own `COMPOSE_PROJECT_NAME`, for testing) gets its
own LaunchAgent, `org.dcubby.bonjour.<project>.plist`, so it doesn't replace the first one's.

**Moving from an IP address:** run `dcubby reconfigure`, choose the `.local` name, and keep
the old address when asked. The certificate then covers both, so computers and the Mac app
set up with `https://10.0.0.98` keep working while people move over. The certificate
authority stays the same, so nothing needs trusting again.

**Windows** looks up `.local` names itself on Windows 10 and 11, but some networks and VPNs
block it. If `dcubby.local` doesn't open there, use the IP address, which the certificate also
covers if you kept it.

Settings in `.env`: `BONJOUR` (`on`/`off`), `BONJOUR_NAME`, `BONJOUR_INSTANCE` (the name shown
in lists, `D-cubby` by default) and `CADDY_EXTRA_NAMES` (more addresses on the certificate).

## Behind Cloudflare

If your domain's DNS is on Cloudflare, D-cubby can sit behind Cloudflare's proxy (the orange
cloud). Visitors then connect to Cloudflare, which hides the server's IP address and filters
attacks, and Cloudflare connects to D-cubby. D-cubby uses a **Cloudflare Origin Certificate**
instead of one from Let's Encrypt. Only Cloudflare trusts it, so the site then works only
through the proxy.

Choose this only if you want the proxy. Without Cloudflare, or with the record set to
DNS only, the usual choice (*A domain name, with HTTPS*) is simpler.

### Before you install

In Cloudflare's dashboard for your domain:

1. **Create the certificate:** open **SSL/TLS → Origin Server → Create Certificate**. Keep
   the suggested names (`*.example.org` and `example.org`), or enter your D-cubby name, and
   keep the **PEM** format. Leave the page open: the installer asks you to paste the
   certificate and its private key, and Cloudflare shows the key only once.
2. **Point the name at the server:** an `A` (or `AAAA`) record for `dam.example.org` with the
   server's IP address, set to **Proxied**.
3. **Set the encryption mode:** **SSL/TLS → Overview → Full (strict)**. With *Flexible*,
   Cloudflare talks to D-cubby over plain HTTP, D-cubby sends it back to HTTPS, and pages
   redirect in a loop.
4. **Turn caching off for your D-cubby name:** add the cache rule in
   [Turning off Cloudflare's caching](#turning-off-cloudflares-caching).

On the server, port 443 must be open to Cloudflare's addresses. With a drop folder address
(below), ports 80 and 443 must be open to everyone.

### Choosing it in the installer

Run `dcubby install` and choose *A domain name behind Cloudflare's proxy (Cloudflare Origin
Certificate)* at the address step. The installer:

- asks you to paste the certificate, then the private key (which doesn't show as you paste),
  and keeps them in `.env`. It checks that the certificate comes from Cloudflare's Origin CA,
  that the key belongs to it, that it covers your domain and that it hasn't ended. It says why
  when it can't use them, and asks again.
- offers a separate address for network drop folders (see below).
- lists what to set in Cloudflare.

To move a running server behind the proxy, run `dcubby reconfigure --specify` and choose
**Address and HTTPS**. Relative file names are read from the folder you run the command in.
For an unattended install, see [Automating the install](#automating-the-install).

`.env` keeps a copy of the certificate and key, so you can delete the key file afterwards.
Each backup saves them with the settings, encrypted with the backup passphrase. Restoring a
backup onto another server keeps that server's own certificate, as it keeps its address.

### What changes behind the proxy

- **Visitors' addresses:** requests reach D-cubby from Cloudflare's addresses. D-cubby takes
  each visitor's real address from Cloudflare's `CF-Connecting-IP` header, but only when the
  request comes from Cloudflare, so the sign-in limits and the drop log see visitors, not
  Cloudflare. Each release ships Cloudflare's current list of addresses: keep D-cubby
  upgraded.
- **100 MB per request:** Cloudflare refuses any single request over 100 MB (on the Free and
  Pro plans). The upload window and drop zones send files in pieces, or straight to the
  bucket with [S3 storage](#s3-storage), so they upload files of any allowed size. Things that
  send a whole file in one request are limited to 100 MB: older versions of the Mac app,
  scripts that use `POST /api/v1/assets`, and network drops without a drop folder address.
- **100 seconds per answer:** Cloudflare gives up (error 524) when D-cubby takes longer to
  answer. Uploads finish in the background, so they don't hit it.

### Drop folder address

Finder and Windows File Explorer send each dropped file whole, so behind the proxy
[network drops](../04-USING/network-drops.md) are limited to 100 MB a file. A second name
for drop folders, set to **DNS only** (the grey cloud), sends them straight to the server.
The installer suggests `drop.` followed by your D-cubby name, for example
`drop.dam.example.org`.

- Add an `A` (or `AAAA`) record for that name with the server's IP address, set to
  **DNS only**.
- D-cubby gets a Let's Encrypt certificate for it, so ports 80 and 443 must stay open to
  everyone, not only to Cloudflare.
- It serves only the drop folders (`/dav`). Any other page redirects to the main address.
- Each folder's **How to connect** panel, the Mac app and the drop folder instructions use
  it.

The drop address shows the server's real IP address, which the proxy otherwise hides.
Without it, drops still work on the main address, up to 100 MB a file.

### Checking it

`dcubby check`, and the **Cloudflare proxy** test in **Settings → System status**, check
that:

- the certificate is a Cloudflare Origin Certificate for your domain, and when it ends
- the site answers through Cloudflare (the record is Proxied)
- the encryption mode isn't Flexible
- the drop folder address is DNS only and reaches this server

The test reaches the site from the server itself, through Cloudflare. Cloudflare's bot
protection often blocks requests from datacenter addresses, so on a cloud server the test
may say Cloudflare's security settings refused it, with the error code and Ray ID. Browsers
usually still get through. To let the test through, add a WAF custom rule (**Security → WAF
→ Custom rules**) that matches the server's IP address with the action **Skip**, or turn off
Bot Fight Mode (**Security → Bots**). **Security → Events** shows which rule blocked it.

From 30 days before the certificate ends, System status shows a warning. With email
set up, D-cubby also emails the owner and admins 30, 14, 7, 3 and 1 days
before, and every day after it has ended. Origin Certificates last up to 15 years; to replace
one, create a new certificate in Cloudflare, then run `dcubby reconfigure`. Answer **n** when
it asks whether to keep the current Origin Certificate, paste the new certificate and key, and
press Enter to keep each of the other answers. With the two saved as files instead:

```bash
dcubby reconfigure --origin-cert new-origin.pem --origin-key new-origin.key
```

## Through a Cloudflare Tunnel

A Cloudflare Tunnel connects a server to Cloudflare from the inside: `cloudflared`, running
on the server, connects out to Cloudflare and passes each request to a local address. No
ports need to be open on your router or firewall, which suits a server at home or in an
office. Cloudflare serves HTTPS, so D-cubby needs no certificate.

Choose this if `cloudflared` already runs, for example for your other web apps: on the
server itself, or on another machine that can reach it, such as the host of the VM D-cubby
runs in. D-cubby doesn't install or run `cloudflared` itself. To set up a tunnel, see
Cloudflare's [Tunnel documentation](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/).

### Choosing it in the installer

Run `dcubby install` and choose *A domain name through a Cloudflare Tunnel you already run
(cloudflared)* at the address step. The installer asks for:

- **the domain name**, for example `dam.example.org`. Your domain's DNS must be on
  Cloudflare.
- **where `cloudflared` runs:** on this machine, or on another one that sends requests here
  (see [A tunnel on another machine](#a-tunnel-on-another-machine)).
- **the port** the tunnel sends requests to, 80 unless you choose another. With `cloudflared`
  on this machine, D-cubby listens on it at `127.0.0.1` only, so it only needs to be free
  there. Nothing else on your network can reach D-cubby around Cloudflare.

Then it prints the route to add to your tunnel. To move a running server to the tunnel, run
`dcubby reconfigure --specify` and choose **Address and HTTPS**.

### Adding D-cubby to your tunnel

Send your D-cubby name to `http://localhost:80` (or the port you chose):

- **A tunnel managed in Cloudflare's dashboard:** open **Zero Trust → Networks → Tunnels**,
  choose your tunnel, then **Edit**. Add a public hostname (also called a published
  application route) with your D-cubby name, and the service `http://localhost:80`.
  Cloudflare adds the DNS record for the name: a CNAME to `<tunnel ID>.cfargotunnel.com`.
  Delete any A or AAAA record for the name first. If Cloudflare doesn't add the CNAME (it
  can't, for example, when the tunnel and the domain are in different accounts), add it
  yourself in the domain's DNS records, **Proxied**.
- **A tunnel set up in `cloudflared`'s `config.yml`:** add these lines under `ingress:`,
  above the last rule (the catch-all), then restart `cloudflared`:

  ```yaml
    - hostname: dam.example.org
      service: http://localhost:80
  ```

  Add the DNS record with `cloudflared tunnel route dns <tunnel> dam.example.org`.

If `cloudflared` runs in a Docker container, use `http://host.docker.internal:80` as the
service instead.

Then turn caching off for your D-cubby name: add the cache rule in
[Turning off Cloudflare's caching](#turning-off-cloudflares-caching).

### A tunnel on another machine

A server that hosts several apps, each in its own virtual machine, often runs `cloudflared`
on the host, sometimes with a reverse proxy such as Caddy or nginx that sends each domain to
its VM. Install D-cubby in its VM and answer *On another machine* when the installer asks
where `cloudflared` runs. D-cubby then listens on the VM's network address, on port 80
unless you choose another, and the installer prints the route with that address, for
example `dam.example.org` → `http://192.168.64.10:80`.

- **Straight from the tunnel:** use that address as the tunnel's service for your D-cubby
  name, as in [Adding D-cubby to your tunnel](#adding-d-cubby-to-your-tunnel).
- **Through a reverse proxy on the host:** send the tunnel's route to the proxy as you do for
  your other apps, and have the proxy send your D-cubby name to the VM over plain HTTP. In a
  Caddyfile:

  ```
  http://dam.example.org {
      reverse_proxy 192.168.64.10:80
  }
  ```

  The proxy must keep the `Host` header and pass Cloudflare's `CF-Connecting-IP` header on;
  Caddy does both. Don't set an upload size limit in the proxy below D-cubby's.

Keep the VM reachable only from the host: a host-only or shared (NAT) network does that, as
most VM apps set up by default. On a bridged network, the VM is on your home or office
network too, and anything there could reach D-cubby around Cloudflare; add a firewall rule
that lets only the host in. D-cubby trusts the `CF-Connecting-IP` header only from private
addresses, such as the host's address on the VM network.

Give the VM a fixed address (a DHCP reservation in your VM app), so the route keeps working
after a restart.

### What changes through a tunnel

- **Visitors' addresses:** requests reach D-cubby from `cloudflared`, on the same server or
  through the host.
  D-cubby takes each visitor's real address from Cloudflare's `CF-Connecting-IP` header, so
  the sign-in limits and the drop log see visitors.
- **100 MB per request:** Cloudflare refuses any single request over 100 MB, through a
  tunnel too. The upload window and drop zones send files in pieces, so they upload files of
  any allowed size. [Network drops](../04-USING/network-drops.md) are limited to 100 MB a
  file: Finder and Windows File Explorer send each file whole, and a tunnel has no way
  around Cloudflare for them. Each folder's **How to connect** panel says so.
- **Computers at home go out and back:** computers on the same network as the server also
  reach D-cubby through Cloudflare, so their uploads and downloads run at your internet
  connection's speed, not your network's.
- **No Bonjour:** D-cubby is found by its domain name, as with the other domain answers.

### Checking it

`dcubby check`, and the **Cloudflare Tunnel** test in **Settings → System status**, check
that the site answers through Cloudflare. When it doesn't, they say why: the name doesn't go
through Cloudflare yet, the name has no DNS record, its DNS record is an A record instead of
the tunnel's CNAME (errors 520 to 526), the tunnel isn't running (error 1033), the tunnel
can't reach D-cubby (error 502), or the tunnel has no route for the name (404). Once the site
answers, they also check that Cloudflare doesn't keep copies of D-cubby's API answers (see
[Turning off Cloudflare's caching](#turning-off-cloudflares-caching)). The installer
runs the same test after it starts D-cubby, and, when it fails, offers to run it again once
you've fixed the tunnel or DNS. `dcubby check` also checks that
D-cubby answers on `127.0.0.1` and not on the server's network address, or, with `cloudflared`
on another machine, that it answers on its network address.

The test reaches the site from the server itself. If Cloudflare's security settings block
it, add a WAF skip rule for the server's address, as in [Checking it](#checking-it) for the
proxy.

## Turning off Cloudflare's caching

Behind Cloudflare's proxy or through a tunnel, add a cache rule that turns caching off for
your D-cubby name. Do it when you set D-cubby up, even if the zone has no caching rules
today: rules added later for another site on the same domain apply to D-cubby too.

**Why:** Cloudflare must never keep copies of D-cubby's answers. They're made for the person
who's signed in. A copy kept from one person's request would be handed to anyone who asks
for the same address, even without signing in, and uploads would stay at "Adding to the
library". D-cubby marks every API answer `no-store` (also in `CDN-Cache-Control`), but a
cache rule set to ignore the server's headers wins. Rules made for a WordPress site often
are, such as one that caches every address containing `/uploads/` (D-cubby's uploads are at
`/api/v1/uploads/`) or every `.jpg`. So is the zone's **Browser Cache TTL**, which can make
browsers keep answers for a year.

### Adding the rule

In Cloudflare's dashboard for your domain:

1. Open **Caching → Cache Rules**, then **Create rule → Cache Rules**.
2. **Rule name:** for example `D-cubby: never cache`.
3. **If incoming requests match:** *Custom filter expression*. Choose **Edit expression**
   and enter, with your D-cubby name:

   ```
   (http.host eq "dam.example.org")
   ```

   With a drop folder address, add it too:
   `(http.host in {"dam.example.org" "drop.example.org"})`.
4. **Cache eligibility:** **Bypass cache**.
5. **Browser TTL:** choose **Add setting**, then **Respect origin TTL**, so the zone's Browser
   Cache TTL doesn't apply to D-cubby.
6. **Place at:** **Last**. When rules disagree, the later one wins, so this one must come
   after any rule that caches.
7. Choose **Deploy**.

Then:

- **APO** (Automatic Platform Optimization, for WordPress): under **Speed → Optimization**,
  check that its hostnames don't include your D-cubby name.
- **Page Rules:** under **Rules → Page Rules**, if a rule with *Cache Everything* matches your
  D-cubby name (for example `*example.org/*`), narrow it to your other hostnames.
- **Purge what's already kept:** under **Caching → Configuration**, choose **Custom Purge →
  Hostname** and enter your D-cubby name.

### Checking that caching is off

`dcubby check`, and the Cloudflare test in **Settings → System status**, ask for a test
address twice, under addresses shaped like D-cubby's own (`/uploads/` among them). They fail
when Cloudflare hands back a kept copy, and say what to change. You can also look yourself:

```bash
curl -sI https://dam.example.org/api/v1/setup | grep -i cf-cache-status
```

`DYNAMIC` or `BYPASS` is right. `HIT`, or `cf-cache-status: HIT` on a second try, means a
rule still caches D-cubby.

## S3 storage

With S3-compatible storage, browsers upload files straight into the bucket, in 16 MB parts,
instead of through this server. Large files then don't use the server's bandwidth or disk,
and a proxy in front of the server, such as Cloudflare's, doesn't limit their size. The
server only hands out a signed link for each part, then checks the finished file (its size,
and that its contents match its type) before adding it to the library.

This needs two things. Until both are in place, uploads go through the server, which works
for any size but uses its bandwidth and disk on the way.

- **A CORS rule on the bucket** that lets your D-cubby address upload and read the `ETag`
  header. Add it in your provider's bucket settings (on Cloudflare R2: the bucket's
  Settings → CORS policy), with your own address:

  ```json
  [{ "AllowedOrigins": ["https://dam.example.org"], "AllowedMethods": ["PUT"],
     "AllowedHeaders": ["*"], "ExposeHeaders": ["ETag"], "MaxAgeSeconds": 3600 }]
  ```

- **A bucket address browsers can use.** AWS S3, R2, Backblaze B2 and Wasabi have https
  addresses, so nothing is needed. An https site can't send files to a plain http address,
  such as your own MinIO or Garage at `http://192.168.1.20:9000`: give it an https address
  (for example through a reverse proxy) and enter that when the installer asks for the
  bucket address for browsers (`S3_PUBLIC_ENDPOINT` in `.env`).

`dcubby check` and **Settings → System status** say which way uploads go. When the CORS rule
is missing, they show the rule to add, with your address filled in. D-cubby tests the rule
by uploading a small file the way a browser would, and tests it again every 10 minutes, so a
rule you add takes effect without a restart. To send every upload through the server
anyway, set `S3_DIRECT_UPLOADS=false` in `.env` and run `dcubby restart`.

## Email

D-cubby sends invitations, password resets and alerts over SMTP. The installer asks which
email service you use and fills in its server, port and encryption; you enter the login and
password it names. To change them later, run `dcubby reconfigure --specify` and choose
**Email**.

| Service | Server | Login | Password |
|---------|--------|-------|----------|
| Brevo | `smtp-relay.brevo.com` | the login on Brevo's **SMTP & API > SMTP** page | an **SMTP key** (not an API key) |
| Postmark | `smtp.postmarkapp.com` | the Server API token | the same token |
| SendGrid | `smtp.sendgrid.net` | `apikey` (filled in) | an API key that may send mail |
| Mailgun | `smtp.mailgun.org` (EU: `smtp.eu.mailgun.org`) | the domain's SMTP login | its SMTP password |
| Amazon SES | `email-smtp.<region>.amazonaws.com` | SMTP credentials made in SES (not an AWS access key) | |
| Resend | `smtp.resend.com` | `resend` (filled in) | an API key that may send mail |
| Google Workspace or Gmail | `smtp.gmail.com` | your address | an app password (needs 2-Step Verification) |

All of them use port 587 with STARTTLS. For any other service, choose **Another SMTP
server** and enter its settings. The From address must be one your service lets you send
from: most ask you to verify the domain first.

**Brevo for email and texts.** Brevo has two kinds of key. Email uses the **SMTP key**;
Events' text messages use an **API key** from the same account. With Brevo for email and
Events on, the installer offers Brevo for the texts too and asks for the API key. See
[Text messages for Events](text-messages.md#brevo).

## Events and text messages

Events let guests without an account send photos and videos, after confirming a code sent by text or email. They're off until you turn them on: run `dcubby reconfigure --specify` and choose **Events**. The same step sets:

| Setting | Default | What it does |
|---------|---------|--------------|
| `EVENT_CONTACT_RETENTION_DAYS` | `30` | Days to keep guests' email addresses and mobile numbers after an event closes. Then they're erased; names stay. `0` erases them at the next daily cleanup. |
| `EVENT_MIN_FREE_GB` | `10` | Guests' files are refused while less disk space than this would be left. |
| `EVENT_CODES_PER_DAY` | `1000` | Most confirmation codes sent in a day, for all events together. |

Texts need an account with Telnyx, Twilio, Plivo or Brevo: see [Text messages for Events](text-messages.md).

## Everyday commands

| Task | Command |
|------|---------|
| Change settings | `dcubby reconfigure` (all of them, in order) · `dcubby reconfigure --specify` (pick one group, such as email or backups) |
| Test storage, email, texts, AI and faces (and, behind Cloudflare, the proxy and certificate) | `dcubby check --test-email you@example.org --test-mobile +15551234567` |
| LAN HTTPS: save the certificate computers must trust | `dcubby ca-cert` (or `http://<address>/trust` on each computer) |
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

Back up first (below). Then:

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
trust (the default, and what `--non-interactive` does). Say no only if you want every
computer to trust a new one.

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

### Moving the library to other storage

A restore can also move the library's files somewhere else: from this server's disk to an
S3-compatible bucket, from a bucket back to the disk, or from one bucket to another, with
another vendor if you like (Cloudflare R2 to Backblaze B2, say). The files are copied into the
new storage from the backup, so the backup folder must hold a complete backup.

1. Make a backup: `dcubby backup`. Anything added after it is lost in the move, so stop
   people from uploading until you're done.
2. Set up the new storage: on a new server, choose it when you install (`dcubby install`);
   on this server, `dcubby storage set` (it asks, tests the storage, and restarts D-cubby).
   For a bucket, create it first.
3. Restore, moving the library into it:

```bash
dcubby restore --migrate-storage                      # on this server
dcubby restore --from DIR --with-settings --migrate-storage   # on a new server
```

`--migrate-storage` keeps this server's storage settings, even with `--with-settings`, and
tests that storage before it changes anything. Then it restores the database, records every
file as being in the new storage, and copies each file there from the backup.

The old storage isn't changed or emptied. Once you've checked the library (open a few
assets, run `dcubby check`), empty it yourself: delete the old bucket's files, or, for the
disk, the old folder (`STORAGE_HOST_PATH`) or the `storage` Docker volume. A new bucket needs
a CORS rule for uploads straight from browsers; `dcubby check` shows it, and until it's there
uploads go through the server.

Without `--migrate-storage`, a restore that would put the files back into another kind of
storage than this server's asks first (or, unattended, stops and names the option). With
`--with-settings` and a different bucket, it asks which storage to keep; unattended, it
brings back the backup's.

### Commands for programs

The D-cubby Mac app's server tools run these on the Mac the server runs on. Scripts can use
them too:

- `dcubby status --json`, `dcubby backup list --json` (`--from DIR`, `--offsite`) and
  `dcubby backup show [BACKUP] --json` print JSON on stdout, and never a secret. With the
  backup passphrase in `RESTORE_PASSPHRASE`, `backup show` also says where the backup's
  settings keep the files, and whether that's this server's storage.
- In `dcubby status --json`, `storage` has `provider` (`s3` or `local`), `description` (a
  sentence for people), `endpoint` (null for Amazon S3), `bucket`, `region`, `path` (the folder
  on the server's disk) and `volume`. Those that don't apply are null. Without a folder of its
  own, local storage is a Docker volume: `volume` is its name, and `path` its folder on a Linux
  server, or null with Docker Desktop, which keeps volumes inside its virtual machine.
- With `--non-interactive`, `dcubby backup setup`, `dcubby backup offsite` (`--off` turns it
  off) and `dcubby storage set` take their settings from the environment, over `.env`:
  `BACKUP_HOST_PATH` and `BACKUP_PASSPHRASE`; the `BACKUP_OFFSITE_*` names; `STORAGE_PROVIDER`,
  `STORAGE_HOST_PATH` and the `S3_*` names. Each tests them before saving. `storage set` and
  `restore` also need `--yes`.
- Exit status: `0` done; `1` failed, nothing changed; `2` the passphrase doesn't open the
  backup's settings (`backup show`); `3` a restore stopped after D-cubby was stopped. D-cubby
  then stays stopped: fix the problem and run the same restore again.

Without dcubby: `./install.sh --backups`, `--backup-offsite`, `--backup`, `--list-backups`
and `--restore` (`--backup-id ID`, `--from DIR`, `--offsite`, `--with-settings`,
`--migrate-storage`) in the
install folder. For scripts:
`./install.sh --restore --non-interactive --yes`, with the passphrase in
`RESTORE_PASSPHRASE` when restoring settings.

### Managing the server from another Mac (server helper)

With the Licensed Edition, the D-cubby Mac app can make backups, set them up, change the
storage and restore on this server from any Mac, not only the one the server runs on. The
server's owner signs in to the app; nothing else is set up on the Mac. Turn it on, on the
server:

```bash
dcubby helper on        # off turns it off; dcubby helper status shows recent jobs
```

This starts a small helper next to D-cubby, kept running by a LaunchAgent on macOS (while
you're logged in, as Docker Desktop is) or a systemd unit on Linux. On Linux, run it with
`sudo` or as the account with uid 1000 (D-cubby's own account in its containers), so that it
can share its folder with D-cubby.

How it works: the helper opens no network port. When the owner asks for something, D-cubby's
API writes the request into the `helper` folder of the install, the only place the helper
reads from (mounted into the API's container only). The helper checks the request again
against its own list of commands and values, runs the matching `dcubby` command and writes
its progress back for the app to show. Only the owner can ask, and anything that changes the
server (backup setup, off-site, storage, restore, restart) also needs the owner's password.
Secrets (passphrases, bucket keys) are passed to the command in its environment, never on a
command line, and the request holding them is deleted as soon as the helper reads it. The
helper won't use a system folder, or a folder that already holds other files, as a backup or
storage folder. The jobs of the last two weeks stay in `helper/jobs`; `helper/helper.log` is
the helper's own log.

`dcubby helper on --no-agent` turns it on without a LaunchAgent or systemd unit: keep
`dcubby helper run` running yourself (`SERVER_HELPER=manual` in `.env`). `dcubby check`
says whether the helper is running.

## Automating the install

`./install.sh --non-interactive` reads the same names as `.env` from the environment
(see `.env.example`), plus `APP_DOMAIN` (HTTPS) or `APP_HOST` (plain HTTP, or LAN HTTPS
with `CADDY_TLS=internal`):

```bash
APP_DOMAIN=dam.example.org STORAGE_PROVIDER=local \
DAM_AI_PROVIDER=anthropic DAM_AI_API_KEY=sk-ant-… \
./install.sh --non-interactive
```

Behind Cloudflare's proxy, add `CADDY_TLS=cloudflare`, the certificate files and, for a drop
folder address, `DROP_ADDRESS` (leave it out for none):

```bash
APP_DOMAIN=dam.example.org CADDY_TLS=cloudflare DROP_ADDRESS=drop.dam.example.org \
./install.sh --non-interactive --origin-cert origin.pem --origin-key origin.key
```

Through a Cloudflare Tunnel you already run, add `CADDY_TLS=tunnel`, and `HTTP_PORT` for the
port the tunnel sends requests to (80 if left out):

```bash
APP_DOMAIN=dam.example.org CADDY_TLS=tunnel HTTP_PORT=8080 ./install.sh --non-interactive
```

When `cloudflared` runs on another machine, such as the host of D-cubby's VM, add
`TUNNEL_CONNECTOR=remote`.

## Troubleshooting

- **Downloading the images fails with "denied" or "incorrect username or password":**
  Docker has a saved sign-in for the registry that's wrong or expired, and it sends that
  sign-in even for public images. D-cubby's images (on `ghcr.io`) and Caddy and PostgreSQL
  (on Docker Hub) are public and need no sign-in. Sign out with `docker logout ghcr.io`, or
  `docker logout` for Docker Hub, then run the installer or `dcubby upgrade` again. The
  installer names the saved sign-ins when a download fails.
- **The site doesn't load over HTTPS:** check that the domain's DNS points at the server
  and that ports 80 and 443 are open; `docker compose logs caddy` shows certificate errors.
- **Behind Cloudflare: "Too many redirects" (`ERR_TOO_MANY_REDIRECTS`):** Cloudflare's
  encryption mode is *Flexible*. Set **SSL/TLS → Overview** to **Full (strict)**.
- **Behind Cloudflare: error 526 (invalid SSL certificate):** Cloudflare doesn't accept
  D-cubby's certificate. Run `dcubby check`: it says whether the certificate has ended or is
  for another name. Replace it as in [Checking it](#checking-it).
- **Behind Cloudflare: error 525 (SSL handshake failed):** Cloudflare reached the server but
  couldn't start HTTPS with it. Check that D-cubby runs (`dcubby status`) and look for
  certificate errors in `dcubby logs caddy`. If the certificate is missing from Caddy's data,
  `dcubby reconfigure` puts it back from `.env` (press Enter to keep each answer).
- **Behind Cloudflare: error 521 or 522:** Cloudflare can't reach the server. Check that
  D-cubby runs and that the firewall lets Cloudflare's addresses reach port 443.
- **Behind Cloudflare: error 413 (Request Entity Too Large):** something sent more than
  100 MB in one request, which Cloudflare refuses. Update the Mac app. Give network drops a
  [drop folder address](#drop-folder-address). Scripts should use the upload API, which sends
  files in pieces, instead of `POST /api/v1/assets`. A file over D-cubby's own size limit gets
  D-cubby's message instead, which names the limit.
- **Behind Cloudflare: error 524 (a timeout occurred):** D-cubby took more than 100 seconds to
  answer. Uploads finish in the background and don't cause it. If it happens elsewhere, check
  that the server isn't overloaded (`dcubby status`, `dcubby logs api`).
- **Behind Cloudflare: the drop folder address has no certificate:** its record must be
  **DNS only**, and ports 80 and 443 open to everyone, for Let's Encrypt. `dcubby check` says
  which.
- **The proxy is on, but D-cubby was installed with *A domain name, with HTTPS*:** it works,
  but D-cubby sees Cloudflare's addresses instead of visitors', and drops over 100 MB fail.
  Run `dcubby reconfigure --specify`, choose **Address and HTTPS**, then *behind Cloudflare's
  proxy*.
- **Through a Cloudflare Tunnel: error 1033:** Cloudflare can't reach the tunnel. Check that
  `cloudflared` runs, on the server or on the machine you set it up on.
- **Through a Cloudflare Tunnel: error 502 (bad gateway):** the tunnel can't reach D-cubby.
  Check that the tunnel's service for your D-cubby name is `http://localhost:80` (or the port
  you chose; `host.docker.internal` if `cloudflared` runs in Docker), and that D-cubby runs
  (`dcubby status`). If `cloudflared` runs on another machine, such as the host of D-cubby's
  VM, D-cubby must be installed with *On another machine* (it listens on `127.0.0.1` only
  otherwise), and the route, or the reverse proxy, must send the name to the VM's address,
  as in [A tunnel on another machine](#a-tunnel-on-another-machine).
- **Through a Cloudflare Tunnel: error 525 (or 520 to 526), or the browser offers to download
  a file instead of opening D-cubby:** the name's DNS record is an A or AAAA record, so
  Cloudflare goes to a server's address instead of through the tunnel. Delete it, then add
  the name to the tunnel as in [Adding D-cubby to your tunnel](#adding-d-cubby-to-your-tunnel),
  so its record is a CNAME to the tunnel. (Some browsers offer to download Cloudflare's empty
  error response.)
- **Through a Cloudflare Tunnel: the name doesn't resolve ("Name or service not known"):**
  it has no DNS record: add the tunnel's CNAME as in
  [Adding D-cubby to your tunnel](#adding-d-cubby-to-your-tunnel). After you add it, DNS can
  keep the old "no such name" answer for up to 30 minutes.
- **Behind Cloudflare: uploads stay at "Adding to the library", or `dcubby check` says
  Cloudflare keeps copies of API answers:** a caching rule in the zone caches D-cubby's API.
  Turn caching off for D-cubby's name as in [Turning off Cloudflare's caching](#turning-off-cloudflares-caching).
- **Through a Cloudflare Tunnel: a 404 page from Cloudflare:** the tunnel has no route for
  the name. Add it as in [Adding D-cubby to your tunnel](#adding-d-cubby-to-your-tunnel); in
  `config.yml`, above the catch-all rule.
- **Through a Cloudflare Tunnel: drops over 100 MB fail (error 413):** Cloudflare refuses
  them, and a tunnel has no way around it. Upload large files in the web app or the Mac app.
- **AI auto-tagging: "Your IP is not authorized to make this request" (HTTP 401):** the key
  works, but your OpenAI organization or project has an IP allowlist without the server's
  address. Find the address with `curl -s https://api.ipify.org` on the server and add it to
  the allowlist. A server at home sends from your internet connection's address, which can
  change; a key from a project without an allowlist avoids that.
- **LAN HTTPS: "not secure", or an App Transport Security error in the Mac app:** the
  computer doesn't trust D-cubby's certificate authority yet, or you opened another address
  than the one chosen at install (the certificate is only valid for that one). See
  [LAN HTTPS](#lan-https).
- **`dcubby.local` doesn't open:** check `dcubby check` (it says whether the announcement
  runs, and whether another device answers for the name) and `dcubby logs bonjour`. The
  computer must be on the same network: Bonjour doesn't cross routers or most VPNs.
- **Uploads fail with a folder you chose for files:** the app runs as user id 1000 —
  `sudo chown -R 1000:1000 /your/folder`.
- **With S3 storage, uploads go through the server:** run `dcubby check`. It says why, and
  when the bucket's CORS rule is the reason, shows the rule to add. See
  [S3 storage](#s3-storage).
- **Uploads to S3 stop with "The storage bucket didn't say what it received":** the bucket's
  CORS rule doesn't expose the `ETag` header. Add `"ExposeHeaders": ["ETag"]` to it.
- **A local AI model can't be reached:** use the server's network address, not
  `localhost` (inside a container that means the container itself).
- **"dependency failed to start: container d-cubby-api-1 is unhealthy" with
  `password authentication failed` in `docker compose logs api`:** the database was created
  by an earlier install with a different `.env`. Run `./install.sh` again (without a `.env`
  in the folder) and pick one of the options it offers; see Upgrading.
- **Lost the setup token:** `dcubby status` shows it, with the setup address, until the first
  account exists. It's also `SETUP_TOKEN` in `.env`. It stops working once the first account
  exists.
