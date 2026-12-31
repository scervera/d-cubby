A backup is a copy of everything D-cubby needs to come back after a failed disk or a lost server. Backups are set up on the server by its administrator, then scheduled and watched from **Settings → Backups** by owners and admins.

## What's in a backup

- **The database:** every asset's details, tags, smart folders, users, groups and settings made in the app.
- **The stored files:** the originals of everything in the library.
- **The server's settings** (passwords, keys, the licence and the certificate authority), **encrypted** with the backup passphrase.

Backups are kept in a folder on the server, ideally on a second disk, a USB drive or a network share (NAS), so that one failed disk can't take both. After the first backup, each one copies only new files, so later backups are quick.

## Set up backups (on the server)

```
dcubby backup setup
```

This asks for the backup folder and the **backup passphrase**. Then, to keep a copy somewhere else as well (an S3-compatible bucket such as AWS S3, Cloudflare R2, Backblaze B2 or Wasabi):

```
dcubby backup offsite
```

A backup on the server doesn't survive a fire, a flood or a theft; the off-site copy does.

## The backup passphrase

The settings in each backup are encrypted with the passphrase chosen at setup. **Keep it safe, away from the server**, in a password manager or on paper. If it's lost, nobody can open the settings in your backups, and there is no reset. The library itself (database and files) could still be restored, but the server's settings would have to be set up again.

The database and files in a backup aren't encrypted, so keep the backup folder and the bucket private.

## Schedule and history (in the app)

On **Settings → Backups**:

- **Back up now** starts a backup.
- **Schedule:** back up automatically once a day at a chosen time, and choose how many backups to keep. Older ones are removed after each backup, in the folder and off-site.
- **Status** shows the last and next backup and the off-site copy.
- **History** lists recent backups, including failed ones, with what each copied. A file that no longer matches its checksum is reported there.

## Restore

Restoring is done on the server, which asks before it changes anything:

- `dcubby backup list` lists the backups (`--offsite` for those in the bucket).
- `dcubby restore` puts back the newest one, or `dcubby restore BACKUP` a particular one. Add `--offsite` to download it from the bucket first.
- On a new server, add `--with-settings` to restore the server's settings too; it asks for the backup passphrase.
- To move the library to other storage (from the server's disk to a bucket, back, or to another bucket or vendor), set up the new storage first, then add `--migrate-storage`. The files are copied there from the backup; the old storage isn't emptied.
