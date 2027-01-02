Network drops let people copy files into D-cubby from their own computer, straight from **Finder** (Mac), **Windows File Explorer** or **Cyberduck**, without opening D-cubby. The drop folder appears like a network drive. D-cubby imports each file and credits it to the person who dropped it.

Behind the scenes this uses WebDAV, a standard way to share folders over the web, on a secure (HTTPS) address: usually D-cubby's own, or a separate drop folder address your administrator set up. Always use the address shown in **How to connect**.

## What you need

- **D-cubby must use HTTPS.** Apps send your password with every request, so drops are refused over plain HTTP. If the server uses plain HTTP, an administrator can change that by running `dcubby reconfigure` on the server.
- **On a private network,** each computer must first [trust this server's certificate](/help/trusting-the-server), once. Until it does, Finder and Windows refuse to connect.
- **An owner or admin turns drops on** for a [watched folder](/help/watched-folders) (below).
- **You need an [app password](/help/app-passwords)** and permission to drop into that folder. Viewers can never drop files.

## Turn drops on for a folder (owners and admins)

1. Open **Settings → Watched folders** and click the folder's gear button (**Edit folder settings**).
2. Tick **Allow drops over the network**.
3. Under **Who can drop files**, choose **Everyone who can upload** (editors, admins and owners) or **Only members of these groups**, then tick the groups.
4. Save. The folder shows a **Network drops** badge, and its **How to connect** panel shows the address to use, such as `https://dam.example.org/dav/photo-inbox/`.

The address comes from the folder's name when it's created and doesn't change if the folder is renamed. Drops only work while the folder is active; pausing it pauses drops.

## Connect from your computer

Ask an admin for the folder's address (or copy it from **How to connect** if you can open Watched folders). Then:

| App | Steps |
|-----|-------|
| **Mac (Finder)** | Choose **Go → Connect to Server…**, paste the address and click **Connect**. Choose **Registered User** and enter your email and app password. |
| **Windows** | In File Explorer, right-click **This PC** and choose **Map network drive…**. Paste the address, select **Connect using different credentials**, and enter your email and app password. |
| **Cyberduck** | Click **Open Connection**, choose **WebDAV (HTTPS)**, paste the address as the server, and enter your email and app password. |

Connecting to the address without a folder name, such as `https://dam.example.org/dav/`, lists every folder you may drop into. With the Mac app, **Connect in Finder** does all of this for you.

Copy files into the folder as you would into any folder. You can make subfolders.

## What happens next

- **Only your own files:** each person sees only the files they dropped that haven't been imported yet. Nobody else's drops show up.
- **Import:** the folder's next scan imports your files, or right away if an admin clicks **Scan now**. A file is imported once it has been unchanged for about 10 seconds, so a copy still in progress is never imported half-written.
- **Then they leave the drop folder:** once imported, a file is removed from the drop folder and appears in the library, credited to you, with the folder's tags. An empty drop folder after a while is normal.
- **If the library already has the file,** even under another name, it isn't added again. It's removed from the drop folder, and an **Already in library** notice in your sidebar shows which file the library has. Clear the list to remove the notice; it also goes away after 30 days.
- **If you have a document checked out** and drop a file with its filename, the file becomes the document's next version instead of a separate file. See [Document versions](/help/document-versions).
- **If something can't be imported,** it isn't deleted: it moves to a folder called **⚠️ Not imported** in your drop folder, and D-cubby shows a red **Not imported** notice in the sidebar. That happens to unsupported or damaged files, and to Pages, Numbers, Keynote and Pixelmator documents that are really folders. Open those in their app, choose **File → Advanced → Change File Type → Single File** (in Pixelmator, export a PSD), and drop them again. Take the old one out of the folder, or delete it, to clear the notice. Owners and admins see everyone's on the **Watched folders** page.
- **Hidden files** your computer adds by itself (`.DS_Store`, `._` files, `Thumbs.db`, `desktop.ini`, Office's `~$` files) are accepted so the copy doesn't fail, then ignored and cleaned up.
- The folder's **Notifications** list each drop, and each refused one (a wrong password, someone not allowed, a file too large).

## Limits

- Files larger than the folder's **Max file size** are refused before they upload.
- D-cubby refuses a drop that would leave less than 2 GB free on the server.
- After 10 wrong passwords for one email within 15 minutes, or 20 from one computer within 5 minutes, sign-ins from it are refused for a few minutes.
- If D-cubby is behind Cloudflare's proxy without a separate drop folder address, files over 100 MB are refused. Through a Cloudflare Tunnel, they always are.

## If something doesn't work

- **The password is refused:** use an app password, not your account password, with the email you sign in with. Check that it hasn't been revoked (a password change revokes them all) and that you're allowed to drop into this folder.
- **The Mac or Windows warns about the certificate, or won't connect:** the computer doesn't trust this server's certificate yet. See [Trusting this server's certificate](/help/trusting-the-server). Use exactly the address shown in How to connect.
- **"Network drops need HTTPS" when ticking the box:** the server uses plain HTTP; see What you need.
- **Windows can't map the drive:** the **WebClient** service must be running (Services → WebClient → Start, startup type Automatic).
- **Windows refuses files over about 50 MB:** that's Windows' own limit. An administrator can raise `FileSizeLimitInBytes` under `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WebClient\Parameters` (up to `4294967295`) and restart the WebClient service. Cyberduck has no such limit.
- **Files over 100 MB fail (error 413):** D-cubby is behind Cloudflare's proxy, which refuses larger files. An administrator can give drop folders their own address with `dcubby reconfigure` on the server. Then connect again with the new address from **How to connect**. Through a Cloudflare Tunnel there is no such address: upload large files in the web app or the Mac app.
