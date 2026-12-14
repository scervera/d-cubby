# caddy-webdav (vendored, patched)

A copy of [mholt/caddy-webdav](https://github.com/mholt/caddy-webdav) at commit
`fa2f366b0d75e54c2e381c0aefc3a8df8bf5794b` (Apache-2.0, see `LICENSE`), built into the
`dav` image by `docker/dav/Dockerfile`:

```
xcaddy build --with github.com/mholt/caddy-webdav=./caddy-webdav
```

D-cubby changes from upstream:

1. **One lock table per root** (`webdav.go`, `lockSystemFor`). Each user's drop area is a
   different root behind the same URL, and upstream's single in-memory lock table made two
   people copying the same file name into one folder get `423 Locked` and see each other's
   locks.
2. **PROPPATCH is accepted and ignored** (`ignoreprops.go`). Finder and Windows Explorer set
   properties while copying and may treat a refusal as a failed copy. Nothing reads them back,
   so nothing is stored.

To update: copy the upstream files over these, then reapply both changes (`git diff` this
folder against the commit above).

litmus results with these changes: basic 16/16, copymove 13/13, locks 32/34 (shared locks and
`fail_complex_cond_put` are not supported), props 21/30 (properties are not stored, so the
`propget` read-backs fail by design).
