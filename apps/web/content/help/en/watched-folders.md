A watched folder is a folder on the server that D-cubby checks on a schedule. New files placed in it are imported into the library automatically, with the tags you choose. It's for files that arrive on the server itself: a scanner's output folder, a camera upload folder, a shared folder on a network drive (NAS), or a USB drive.

Watched folders are managed by owners and admins, under **Settings → Watched folders**.

## 1. Attach the folder on the server

D-cubby runs in containers and can only see the folders you attach to it. On the server, run:

```
dcubby watchers
```

Choose or create a folder. It's shared with D-cubby read-only, under a short name, and appears in D-cubby under `/watched`, for example `/watched/inbox`.

Tip: attach one parent folder once. Subfolders you create in it later appear in D-cubby right away, without running `dcubby watchers` again.

## 2. Add it in D-cubby

1. Open **Settings → Watched folders** and click **Add folder**.
2. Under **Folder**, pick the attached folder or one of its subfolders.
3. Choose how often to scan it (**Scan every**), the **Max file size**, and the **Tags for imported files** (separated by commas).
4. Leave **Active** on, and click **Add folder**.

## 3. Put files in it

Each scan imports the new files. The originals stay where they are; D-cubby remembers what it imported, so nothing is imported twice. Files that are still being written are left for the next scan.

Each folder shows when it was last scanned and when it will be next, how many files it imported, and any errors. Use:

- **Scan now** to import right away.
- **Scan history** for what each scan found and imported.
- **Notifications** for problems, such as a file that couldn't be imported.
- **Pause watching** to stop scanning for a while, and **Remove folder** to stop for good. Removing a folder doesn't delete the files already imported.

If a folder shows **Can't read folder**, D-cubby can't reach the path: check that the disk or network share is mounted on the server and that the folder still exists.

## Let people drop files into it

Edit the folder and tick **Allow drops over the network**. People can then copy files into it from Finder, Windows File Explorer or Cyberduck, signing in with an [app password](/help/app-passwords). Dropped files are imported as the person who dropped them, then removed from the drop folder. See [Network drops](/help/network-drops).
