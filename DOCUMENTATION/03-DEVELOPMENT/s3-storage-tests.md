# Testing with S3 storage

By default the API tests keep files on disk. Servers with S3 storage (Cloudflare R2, AWS S3,
Backblaze B2) take code paths that disk storage never reaches. For example, dam 0.12.1 made
every upload fail on those servers, and every test still passed.

So the API tests also run with files in a real S3 bucket. With `STORAGE_PROVIDER=s3`, the
test environment uses the same `s3` service as production (`apps/api/config/storage.yml`). It
never loads Active Storage's disk service, just as on an S3 server.

| Where | Bucket | How |
|-------|--------|-----|
| CI, every pull request | Garage in a container | the **API on S3 storage** job |
| Your Mac | Garage in a container | `bin/test-garage rspec` |
| Before a release | a test bucket on R2 | see [Against R2](#against-r2) |

## On your Mac (Garage)

Postgres for the tests must be running, as for `bundle exec rspec`.

```bash
bin/test-garage rspec                                  # the whole API suite, files in Garage
bin/test-garage rspec spec/requests/uploads_spec.rb    # some of it
bin/test-garage stop                                   # removes the container and its files
```

`bin/test-garage` starts the `dxflrs/garage` image on `127.0.0.1:3910` (change it with
`GARAGE_PORT`). It creates the `d-cubby-test` bucket and a key that works only for that
server. `eval "$(bin/test-garage env)"` prints the settings, if you'd rather run `rspec`
yourself.

## Against R2

Do this before a release, or after any change to uploads, downloads, streaming or
backups.

1. In Cloudflare, create a bucket used only for tests. Its name must contain `test`, for
   example `d-cubby-test`: the tests delete what they write, so they refuse any other
   name. Make an R2 API token with **Object Read & Write** on that bucket only.
2. From `apps/api`:

   ```bash
   STORAGE_PROVIDER=s3 S3_REGION=auto S3_BUCKET=d-cubby-test \
   S3_ENDPOINT=https://<account-id>.r2.cloudflarestorage.com \
   S3_ACCESS_KEY_ID=... S3_SECRET_ACCESS_KEY=... \
   bundle exec rspec
   ```

When the run ends, it deletes the objects and unfinished uploads it started. Anything older
in the bucket stays.

## Writing tests

- Go through `ActiveStorage::Blob.service` (`upload`, `download`, `delete`) instead of disk
  paths. Then a test runs on both kinds of storage.
- Tag an example `:disk_storage` if only disk storage can do it (for example, stream URLs
  that are the app's own endpoint). Tag it `:s3_storage` if it needs a bucket (for
  example, uploads straight to the bucket, or stream URLs signed by the bucket).
  `spec/support/s3_storage.rb` skips each kind in the other run.
- `S3Storage.enabled?` says which run is going on, when an answer differs only by storage.
