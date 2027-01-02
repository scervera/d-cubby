# AGENTS.md — project context for AI coding agents

Single source of truth for Claude Code, Cursor and other agents. Prefer linking to `DOCUMENTATION/` over inventing conventions.

## Overview

**D-cubby** is a free, self-hosted digital asset management (DAM) app for a single organization. It is a monorepo: `apps/api` (Rails API) + `apps/web` (Next.js). The DAM itself comes from the [`dam` gem](https://github.com/scervera/dam); this repo is the host app (organization, users, auth, setup, settings) plus the web UI. Distributed as Docker images (`ghcr.io/scervera/d-cubby-{api,web,dav}`) run with Docker Compose behind Caddy.

## Stack

| Layer | Choice |
|-------|--------|
| API | Ruby on Rails (API mode), Puma, `dam` gem mounted at `/api/v1` |
| DB / jobs / cache | PostgreSQL 17; Solid Queue and Solid Cache in the same database (no Redis) |
| Web | Next.js App Router, TypeScript, Tailwind CSS |
| Distribution | Docker Compose: `caddy`, `web`, `api`, `worker` (`bin/jobs`), `postgres`, `dav` (WebDAV network drops: Caddy with a vendored, patched `caddy-webdav` in `docker/dav/`), `bonjour` (profile `bonjour`, Linux only, `network_mode: host`: `dcubby-bonjour` from `docker/dav/bonjour/`, a Go mDNS announcer shipped in the dav image) |

## Commands

### Dev (repo root)

| Task | Command |
|------|---------|
| Host dev (web `:4080`, API `:4081`, jobs) | `bin/dev` (`-v` streams output) |
| Stop / restart | `bin/dev-stop` (`--all` also stops Postgres) / `bin/restart` |
| Follow logs | `bin/dev-logs [rails\|jobs\|nextjs]` |
| Network drops (WebDAV) | not under `bin/dev` (no `dav` service): test on the stack built with `./install.sh --build`, with HTTPS |
| Env template | `env.development.example` → root `.env.local` (synced into apps by `bin/dev`) |

Open http://localhost:4080 only. Next.js proxies `/api` and `/rails/active_storage` to Rails in development (`apps/web/next.config.ts`); Caddy does the same in production.

### Production stack (repo root)

| Task | Command |
|------|---------|
| Install / reconfigure / test | `./install.sh` · `--reconfigure` · `--check` (`--build` builds images from this checkout) |
| Server CLI (wraps install.sh; shipped in release bundles, Homebrew tap, `packaging/get-dcubby.sh`) | `./dcubby help` · `upgrade` · `license add KEY` |
| Folders on drives | `check_host_folders` in `install.sh` stops before Docker when a folder D-cubby uses (`STORAGE_HOST_PATH`, `POSTGRES_HOST_PATH`, `BACKUP_HOST_PATH`, `WATCHED_MOUNTS`) isn't there, naming a Mac drive (`/Volumes/NAME`) that isn't connected: in `start_stack`, before `--upgrade`/`--license` change anything, before a restore stops D-cubby, and as `--check-folders`, which `dcubby start` and `restart` run first. Test: `test/installer/missing_drive_test.sh` |
| Server CLI for programs (the Mac app's server tools) | `dcubby status --json`, `backup list --json`, `backup show [ID] --json` (`RESTORE_PASSPHRASE` adds the backup's storage; `Backups::Describe`, never a secret); unattended `backup setup` / `backup offsite [--off]` / `storage set --yes` with `--non-interactive`, settings from the environment over `.env` (`ENV_INPUT_KEYS`, `take_env_settings` in `install.sh`). Exit status 0 / 1 nothing changed / 2 wrong passphrase / 3 a restore stopped with D-cubby stopped (`DIE_STATUS`). Tests: `test/installer/cli_json_test.sh`, CI's unattended backup-and-restore step |
| Licensed image: publish after a release / the download Worker | `bin/publish-private-image VERSION` · `packaging/download-worker/` (README there; `npm test`) |
| Release (tag, wait for the workflow, publish the licensed image) | `bin/release VERSION`; rerun to finish a stopped release |
| Release assets (bundles, versioned `get-dcubby.sh`, notes from `packaging/release-notes.md`) | `packaging/make-release-assets.sh VERSION [DIR]` (the release workflow runs it) |
| Server helper (Mac app manages a server from any Mac) | Licensed only, owner only. `dcubby helper on [--no-agent]\|off\|status\|run [--once]` (`dcubby`); `--helper on\|off`, `SERVER_HELPER` (off/on/manual), `apply_helper` (LaunchAgent `org.dcubby.helper` / systemd `dcubby-helper.service`), `<install>/helper` mounted into **api only** at `SERVER_HELPER_PATH` (`install.sh`). File queue, no port: API writes `requests/<id>.req` (KEY=base64: COMMAND, BY, P_*, S_*), helper writes `jobs/<id>/{status,log,output}` and `heartbeat`. The helper re-checks every request (`helper_command`, `helper_folder`). API: `ServerHelper`, `Api::V1::ServerHelperController` (`GET /server_helper`, `POST /server_helper/jobs`, `GET /server_helper/jobs/:id`). Tests: `spec/requests/server_helper_spec.rb`, `test/installer/server_helper_test.sh` |
| Installer and release-channel tests (no Docker needed) | `test/installer/beta_notice_test.sh` · `test/installer/cloudflare_origin_test.sh` · `test/installer/install_docker_test.sh` · `test/installer/licensed_version_test.sh` · `test/installer/release_channels_test.sh` · `test/installer/restore_storage_test.sh` · `test/installer/cli_json_test.sh` · `test/installer/server_helper_test.sh` · `test/installer/missing_drive_test.sh` |
| Release checklist, secrets, license lifecycle | `DOCUMENTATION/03-DEVELOPMENT/releasing-and-licensing.md` |
| LAN HTTPS (`CADDY_TLS=internal`) | Caddy's own CA; its root is kept in `.env` as `CADDY_LOCAL_CA` and synced into `caddy_data` by `start_stack` in `install.sh`; `./install.sh --ca-cert FILE` / `dcubby ca-cert`. The root certificate (never the key) is public at `http://<address>/dcubby-ca.crt`, with the help page `/trust` (`apps/web/src/app/trust`); in that mode the Caddyfile turns off Caddy's own redirects and an `http://` site redirects everything else. `CADDY_EXTRA_NAMES` adds addresses (the old IP after a move to a `.local` name); `CADDY_DEFAULT_SNI` picks the certificate for clients that send no SNI |
| Behind Cloudflare's proxy (`CADDY_TLS=cloudflare`) | Caddy serves a Cloudflare Origin Certificate: `.env` keeps it and its key (`CLOUDFLARE_ORIGIN_CERT`, `CLOUDFLARE_ORIGIN_KEY`, base64 PEM; in `SERVER_KEYS`, so a restore keeps the server's own) and `sync_origin_cert` in `install.sh` copies them into `caddy_data` (`/data/dcubby`). The installer asks for the pair pasted in (`read_pem`; the key with echo off), and checks it (issuer, key, domain, end date) before keeping it; with files, or unattended: `--origin-cert FILE --origin-key FILE`. The Caddyfile trusts Cloudflare's ranges (`proxies_cloudflare`; `bin/cloudflare-ranges` compares them with Cloudflare's list, and `bin/release` runs it) and takes the visitor's address from `CF-Connecting-IP`; every `reverse_proxy` sends it on as `X-Forwarded-For {client_ip}`. `DROP_ADDRESS` (with `DROP_SITE=on`, derived) adds a DNS-only site for `/dav` with its own Let's Encrypt certificate; other paths redirect to the main address, and `NetworkDrops.dav_url` uses it, as does `network_drops.url` in `GET /config` (the `/dav/` root that lists every folder, for the Mac app's Connect in Finder). `CloudflareOrigin` checks it all (`d_cubby:check:cloudflare`, `dcubby check`, System status), and `OriginCertificateJob` emails admins 30, 14, 7, 3 and 1 days before the certificate ends. Tests: `spec/services/cloudflare_origin_spec.rb`, `test/installer/cloudflare_origin_test.sh` |
| Bonjour (`BONJOUR=on`) | announces `_dcubby._tcp` (TXT `url`, `version`, `ca`: the format the Mac app's `ServerDiscovery` reads) and the A record `BONJOUR_NAME`. Linux: the `bonjour` service, enabled through `COMPOSE_PROFILES`; macOS: a LaunchAgent running `dns-sd -R` under the Mac's own `.local` name (`bonjour_agent` in `install.sh`). Test the Go code with `cd docker/dav/bonjour && go test ./...` |
| Files | `docker-compose.yml` (pulls `ghcr.io/scervera/d-cubby-{api,web,dav}`), `docker-compose.build.yml`, `docker/Caddyfile`, `.env.example` |
| Release | push a `v*` tag → `.github/workflows/release.yml` (multi-arch images + install bundle) |

### API (`cd apps/api`)

| Task | Command |
|------|---------|
| Migrate / seed | `bin/rails db:migrate` / `bin/rails db:seed` |
| Test | `bundle exec rspec` (the backup specs need pg_dump 17: `PG_BIN_DIR=/opt/homebrew/opt/postgresql@17/bin` on a Mac with an older one) |
| Test with files in an S3 bucket (Garage in Docker; CI's "API on S3 storage" job) | `bin/test-garage rspec [ARGS]` from the repo root; `:disk_storage` / `:s3_storage` tags, R2 before a release: `DOCUMENTATION/03-DEVELOPMENT/s3-storage-tests.md` |
| Lint | `bundle exec rubocop` |
| With desktop sync (private `dam-sync` gem, off by default) | prefix commands with `BUNDLE_WITH=sync RAILS_GROUPS=sync` (also `bin/dev`); private image `d-cubby-api-sync` (never push it publicly): see README "Private build with desktop sync" |

### Web (`cd apps/web`)

| Task | Command |
|------|---------|
| Dev / build | `npm run dev` / `npm run build` |
| Lint / typecheck | `npm run lint` / `npx tsc --noEmit` |
| Design-token check / unit tests | `npm run lint:tokens` / `npm test` |
| Screenshots of every screen (needs `bin/dev`) | `npm run shots` (see `DOCUMENTATION/03-DEVELOPMENT/design-system.md`) |

## API (host-owned, `apps/api/config/routes.rb`)

| Area | Endpoints |
|------|-----------|
| Config (public; more when signed in) | `GET /api/v1/config`. Signed in, `accepted_types` lists what the library takes (`Dam::Asset.accepted_file_types`: content type to declare, extensions, `file_type`, `editable`); the Mac app checks files against it before uploading |
| First-run setup (needs `SETUP_TOKEN` and `beta_acknowledged: true`, works once) | `GET/POST /api/v1/setup` |
| Auth (HS256 JWT, `app/services/auth_token.rb`) | `POST /auth/login`, `DELETE /auth/logout`, `POST /auth/password/{forgot,reset}`, `POST /auth/invitation/accept` |
| Users | `GET/PATCH /users/me`; `GET/POST /users`, `PATCH /users/:id`, `POST /users/:id/reset_password` |
| Organization | `GET/PATCH /organization` (name, locale, retention days, logo; `acknowledge_beta` for workspaces set up before setup asked for it) |
| Dashboard / system | `GET /dashboard/stats`; `GET /system/status`, `POST /system/checks/:name` |
| App passwords (for WebDAV; current user only) | `GET/POST /app_passwords`, `DELETE /app_passwords/:id` |
| Network drops (WebDAV; only the `dav` service calls these, the edge Caddy returns 404 for them) | `GET /dav/authorize` (forward_auth: Basic auth with email + app password, folder access, limits; returns the user's drop dir), `GET /dav/root` (PROPFIND of `/dav/`). Code: `Api::V1::DavController`, `NetworkDrops`, `DavAuthThrottle`, `AppPassword`. Drops land in the `drops` volume at `/drops/<folder_id>/<user_id>/`; the dam gem's watched-folder scan imports them. User guide: `DOCUMENTATION/04-USING/network-drops.md` |
| Uploads in pieces (the web app's upload window and drop zones; `POST /assets` still takes a whole file) | From the dam gem (0.11.0+): `POST /uploads`, `PUT /uploads/:id/piece?offset=N` (up to 50 MB, below Cloudflare's 100 MB per request), `POST /uploads/:id/finish` (202; `Dam::AssetUploadJob` creates the asset), `GET`/`DELETE /uploads/:id`; see the gem's README. With S3 storage (dam 0.12.0+), the answer can be `destination: "bucket"`: the browser PUTs 16 MB parts straight to the bucket via `POST /uploads/:id/part_url`, and finishes with the parts' ETags. `BucketUploads` decides: S3 storage, a bucket address browsers can use (`S3_PUBLIC_ENDPOINT` for an http endpoint behind an https site), and a CORS rule it tests by uploading like a browser (remembered 10 minutes); otherwise uploads go through the server. `S3_DIRECT_UPLOADS=false` turns it off. The storage check says which, with the CORS rule to add. D-cubby sets `upload_root` (`storage/asset_uploads`, `ASSET_UPLOADS_PATH`, shared with the worker) and `upload_reserve_bytes` (the network drops reserve) in `config/initializers/dam.rb`, and schedules `Dam::AssetUploadHousekeepingJob` daily. The gem refuses a photo, video or audio file whose contents aren't one, for every new asset. The library keeps one copy of each file (dam 0.15.0): every way in goes through `Dam::Deduplication.add`, which answers with the asset that already has the same checksum and size (`duplicate: true`) instead of a new one; new code that creates assets from files must use it too. Announcing an upload can answer `checksum_wanted`; the browser then sends the file's MD5 to `POST /uploads/:id/checksum`, and a match ends the upload without sending the file. Guest submissions reuse `Dam::PieceFile` (`Events::Upload`). Web: `apps/web/src/lib/uploads.ts` |
| Document versions and check-out (documents and design files) | From the dam gem (0.16.0+), `Dam::DocumentVersions`; see "Document versions" in the gem's README. `POST /assets/:id/check_out` and `/release`, `GET /assets/:id/versions`, `POST /assets/:id/versions/:number/restore`, `DELETE /assets/:id/versions/:number` (admins, owners). Checking in is an upload in pieces with `check_in_asset_id`: the filename must be the document's, and nobody else may have it checked out. An asset's own file is always the latest version; older files are attached to `Dam::AssetVersion`, so code that walks a library's files must go by `ActiveStorage::Blob` (as backups do) or include the versions. Nobody can delete a checked-out document until it's released. A network drop becomes a version when its uploader has the document with that filename checked out. `POST /uploads/same_names` says which filenames the library already has as documents, so the upload window can ask whether each is a new version or a separate file. Web: `apps/web/src/lib/documentVersions.ts`, `components/dashboard/{DocumentVersions,CheckInDialog,SameNameDialog}.tsx`. Dialogs that take dropped files use `FileDropArea`, or the drop also reaches the library behind them |
| Duplicates already in the library (admins, owners) | From the dam gem (0.17.0+), `Dam::DuplicateFiles`; see "Duplicates already in the library" in the gem's README. `GET /duplicates` lists groups of identical files and the space the extra copies take; `POST /duplicates/merge` merges one (`key`) or the next batch (`all: true`, `after`; repeat with `next`). Nothing merges by itself. The copies go to the recycle bin, so their space is free only after the retention days. The gem moves its own records; **a D-cubby table that points at an asset must be moved in `MergedAssets`** (`app/services/merged_assets.rb`, subscribed to `asset_merging.dam` inside the merge's transaction): today guests' event files and the devices' downloads (`DamSync::Pin`). Web: Settings → Duplicates, `components/settings/DuplicatesSettings.tsx`, `lib/duplicates.ts` |
| Events (guests without an account send photos and videos) | **Off unless `EVENTS_ENABLED=true`** (`DCubby.events_enabled?`, until Events are finished): the routes below sit in a route constraint and answer 404, `GET /config` gives `features.events`, and the web app hides the sidebar entry, the pages and the asset's submitter. Specs tagged `:events` turn it on. Managing (owner, admin) and reviewing (also editor): `/events`, `/events/:id/{publish,close,invitations,guests,submissions}`, `/event_submissions/:id/{approve,reject,restore}`, `/assets/:id/submitter`. Guests' devices: `/guest/events/:token` (and its `/qr`), `/guest/signups/:uid/{code,confirm}`, `/guest/submissions` (own token, never a user's). A submission is not a DAM asset until it is approved. **Who sent it is shown only to owners and admins**: build JSON with `EventPresenter`, and never copy a guest's details to an asset or a tag. Code: `Event*` models, `app/services/events/`, `EventSubmissionJob`; staff pages `/events`: `apps/web/src/app/events`, `components/events`, `lib/events`; guest page `/e/<token>`: `apps/web/src/app/e`, `components/guest`, `lib/guest` (its own API client, never the user's token). Texts: `Sms` (Telnyx, Twilio, Plivo, Brevo; `SMS_*` in `.env`). Settings: the installer's Events step (`configure_events`, also in `--reconfigure --specify`) sets `EVENTS_ENABLED`, `EVENT_CONTACT_RETENTION_DAYS` (30: `Events::ContactRetention` erases guests' email and mobile that many days after the event closes, in `EventHousekeepingJob`; names stay), `EVENT_MIN_FREE_GB` and `EVENT_CODES_PER_DAY`, then the texts |
| Integration checks (CLI) | `bin/rails d_cubby:check:{storage,smtp,sms,ai,faces,all}` |
| Backups (CLI; `dcubby backup` / `dcubby restore` wrap them) | `bin/rails d_cubby:backup:{run,restore}`, `d_cubby:check:backups`; code in `app/services/backups/` and `lib/backups/` (plain Ruby, also used by `bin/backup-tool`). Schedule: `BackupSchedulerJob` (hourly, `config/recurring.yml`) enqueues `BackupJob` at `organizations.backup_hour` (UTC); runs are recorded in `backup_runs` and shown in Settings → Backups. Off-site copy (one S3-compatible bucket, `BACKUP_OFFSITE_*`): `Backups::Offsite::Push` after each backup, `Offsite::Pull` + `d_cubby:backup:offsite:{list,pull}` for `dcubby restore --offsite`, `d_cubby:check:offsite` |

Everything else under `/api/v1` is the dam gem. Roles: `owner` > `admin` > `editor` > `viewer`; `owner` and `admin` are `admin?` to the gem, and only the owner grants admin.

## Conventions

- **Single organization per install.** The tenant is always `Organization.current`; never read a tenant from the request.
- **Infrastructure settings live only in `.env`**, written by `install.sh`. The UI may show their status and run tests, but never edits them. App data (org name, logo, retention, users) lives in the database.
- **Never return secrets** from `/api/v1/config` or `/api/v1/system/status`.
- **API client uses the relative base URL `/api/v1`.** No `NEXT_PUBLIC_*` build args; one web image must work on any domain.
- **Jobs** run on Solid Queue. Recurring jobs go in `apps/api/config/recurring.yml`.
- **DAM changes belong in the `dam` gem**, not here. Pin the gem by tag.
- **UI styling follows the design system** (`DOCUMENTATION/03-DEVELOPMENT/design-system.md`): no colour values or `dark:` variants in components; use the tokens and the shared components in `apps/web/src/components/ui`.
- **Do not run `npm run build` in `apps/web` while `bin/dev` is running**; both write to `.next`.
- **Docs**: `DOCUMENTATION/**/*.md` (kebab-case); index in `DOCUMENTATION/00-OVERVIEW/index.md`.

## Do not touch

- Secrets: `.env*` (except `.env.example` and `env.*.example`), `apps/api/config/master.key`.
- Build output: `apps/web/.next`, `tmp/`, `coverage/`.
