# Network drops

Network drops let people copy files into a watched folder from their own computer, with
Finder, Windows File Explorer or Cyberduck. D-cubby imports each file and credits it to the
person who dropped it. Drops use WebDAV over HTTPS at your D-cubby address (or, behind
Cloudflare's proxy, a separate drop folder address), so no extra port is opened.

## Before you start

- **D-cubby must use HTTPS:** either a domain name, or LAN HTTPS on a private network (see
  [LAN HTTPS](../01-INSTALL/README.md#lan-https)). Apps send the password with every
  request, so D-cubby refuses drops over plain HTTP. If it's on plain HTTP, run
  `dcubby reconfigure` and choose one of the two.
- **With LAN HTTPS,** each computer must trust D-cubby's certificate authority first: open
  `http://<your address>/trust` on it (the How to connect panel links to it), or use
  `dcubby ca-cert`. Finder and Windows refuse to connect until it does. With a `.local`
  address such as `https://dcubby.local/dav/photo-inbox/`, the drop address keeps working
  when the server's IP address changes.
- **Behind Cloudflare's proxy,** files over 100 MB need a drop folder address set to DNS only:
  Cloudflare refuses larger requests, and Finder and Windows send each file whole. The
  installer asks for one; see
  [Drop folder address](../01-INSTALL/README.md#drop-folder-address). Without it, drops work
  on the main address up to 100 MB a file.
- **Through a Cloudflare Tunnel,** drops are limited to 100 MB a file, with no way around it:
  a tunnel has no DNS-only address. Upload larger files in the web app or the Mac app. See
  [Through a Cloudflare Tunnel](../01-INSTALL/README.md#through-a-cloudflare-tunnel).
- **The folder must already be a watched folder** (Settings → Watched folders).

## Turn drops on for a folder (owners and admins)

1. Open **Settings → Watched folders** and click the folder's **Edit folder settings** (gear) button.
2. Tick **Allow drops over the network**.
3. Under **Who can drop files**, choose:
   - **Everyone who can upload:** owners, admins and editors.
   - **Only members of these groups:** then tick the groups.

   Viewers can never drop files, whichever you choose.
4. Save. The folder shows a **Network drops** badge.

Each folder's **How to connect** panel shows its drop address, for example
`https://dam.example.org/dav/photo-inbox/`, and short connection steps. The address comes
from the folder's name when the folder is created, and it doesn't change if you rename the
folder later.

Drops only work while the folder is **Active**. Pausing the folder pauses drops too.

## Connect (everyone who drops files)

People sign in with their **email address** and an **app password**, never their account
password.

1. In D-cubby, open **App passwords** in the sidebar (under your account), give the new
   password a name such as "Studio iMac Finder", and click **Create**.
2. Copy the password: it's shown only once. Make one per computer or app, so you can revoke
   one without affecting the others.
3. Connect with the folder's drop address:

| App | Steps |
|-----|-------|
| **Mac (Finder)** | **Go → Connect to Server…**, paste the address, click **Connect**, choose **Registered User**, and enter your email and the app password. |
| **Windows** | In File Explorer, right-click **This PC** → **Map network drive…**, paste the address, tick **Connect using different credentials**, and enter your email and the app password. |
| **Cyberduck** | **Open Connection**, choose **WebDAV (HTTPS)**, paste the address as the server, and enter your email and the app password. |

Connecting to `https://<your address>/dav/` (with no folder name) lists every folder you
may drop into.

**Revoking:** remove an app password on the App passwords page. D-cubby also revokes all of
a person's app passwords when their password changes or is reset, and when an admin
disables their account.

## What happens to dropped files

- **Only your own files:** each person sees only the files they dropped that haven't been
  imported yet. Nobody else's drops show up, and you can rename, copy or delete only your
  own. You can make subfolders.
- **Imports:** the folder's scan imports dropped files on its usual schedule, or right
  away with the folder's **Scan now** button. A file is imported only once it has been unchanged for about 10
  seconds, so a copy that is still running is never imported half-written. The asset is
  credited to the person who dropped it and gets the folder's tags.
- **New versions:** if you have a document checked out and drop a file with the same filename,
  it's checked in as the document's new version. Otherwise it becomes a separate asset.
- **Originals:** once imported, the dropped file is deleted from the drop folder, whatever
  the folder's keep-originals setting.
- **Hidden files:** files the computer adds on its own (`._*` and `.DS_Store` from a Mac,
  `Thumbs.db` and `desktop.ini` from Windows, Office's `~$` lock files and other dot files)
  are accepted so the copy doesn't fail, then ignored and cleaned up.
- **Notifications:** the folder's notifications list each drop and each refusal, such as a wrong password, someone not allowed to drop, or a file that's too big.

## Limits

- **File size:** a file larger than the folder's **Max file size** is refused before it
  uploads. Your app shows an error such as "too large".
- **Disk space:** D-cubby refuses a drop that would leave less than 2 GB free on the server.
- **Wrong passwords:** after 10 failed sign-ins for one email in 15 minutes, or 20 from one
  computer in 5 minutes, D-cubby stops accepting sign-ins from that email or computer for a
  few minutes.
- **Your folder only:** moving or copying a file out of your drop folder is refused.
- **Behind Cloudflare without a drop folder address, or through a Cloudflare Tunnel:** 100 MB
  a file.

## Troubleshooting

- **"Network drops need HTTPS" when ticking the box:** D-cubby is on plain HTTP. See
  [Before you start](#before-you-start).
- **The Mac or Windows refuses the connection, or warns about the certificate (LAN
  HTTPS):** the computer doesn't trust D-cubby's certificate authority yet, or you're using
  another address than the one chosen at install. See
  [LAN HTTPS](../01-INSTALL/README.md#lan-https).
- **Behind Cloudflare, files over 100 MB fail (error 413):** the drop goes through
  Cloudflare's proxy. Set up a [drop folder address](../01-INSTALL/README.md#drop-folder-address),
  then reconnect with the address the How to connect panel shows. Through a Cloudflare
  Tunnel there is no such address: upload large files in the web app or the Mac app.
- **The password is refused:**
  - Use an app password, not your account password, with the email you sign in with.
  - Check that the app password hasn't been revoked. A password change revokes them all.
  - Check that you may drop into this folder (the folder's **Who can drop files**).
- **The folder is empty after a copy:** that's expected once the scan has imported your
  files, which then appear in D-cubby.
- **Windows refuses large files:** Windows' WebDAV client limits files to about 50 MB by
  default. An administrator can raise `FileSizeLimitInBytes` under
  `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WebClient\Parameters` (up to
  `4294967295`), then restart the **WebClient** service. Cyberduck has no such limit.
- **Windows can't map the drive at all:** the **WebClient** service must be running
  (Services → WebClient → Start, startup type Automatic).
