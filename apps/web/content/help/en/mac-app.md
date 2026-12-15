The D-cubby Mac app puts your library on your Mac: browse and search it in its own window, see it as a folder in Finder, keep files on the Mac, and drag them into Final Cut Pro and other apps. It comes with the **Licensed Edition** of D-cubby; ask your administrator for it.

## Sign in

1. Open D-cubby on the Mac. Servers on your network appear under the sign-in form; click yours, or type its address.
2. Sign in with your email and your D-cubby password.
3. On a private network, if the Mac doesn't trust the server's certificate yet, click **Trust This Server…** and compare the fingerprint (see [Trusting this server's certificate](/help/trusting-the-server)).
4. macOS asks you to turn on D-cubby's Finder folder: **System Settings → General → Login Items & Extensions → File Providers**. Only you can turn it on; the app shows a button that opens the right place.

The licence decides how many Macs can sign in. If they're all in use, the app lists your other Macs so you can sign one out.

## Your library in Finder

Your library appears in Finder's sidebar under **Locations**. Files download when you open them, and macOS removes downloaded copies when the disk is low. To keep a file on the Mac, choose **Keep Downloaded**; it then stays even when you're offline. **Remove Download** frees the space again.

In the app's **Settings → Library**, you can see what's downloaded and move the folder to another disk (it must be a local, encrypted APFS disk).

## What else the app does

- **Browse and search** offline: the app keeps an index of the library.
- **Upload:** drag files or folders onto the window, or choose **Upload** (⌘U).
- **Drag out:** drag files into Finder or Final Cut Pro.
- **Smart folders** and **drop zones** appear in the sidebar; drag files onto a drop zone to upload them there.
- **Recently Deleted** is the library's recycle bin.
- **Connect in Finder** (owners and admins, in **Settings → Server Folders**) mounts a [network drop](/help/network-drops) folder, making an [app password](/help/app-passwords) for this Mac by itself.
- **Watched folders on this Mac** (owners and admins): files placed in a folder on the Mac are uploaded and then removed from it.

The app keeps the library up to date in the background, even when its window is closed.

## Devices

**Devices** (at the bottom of the web app's sidebar, and in the Mac app's Settings) lists the Macs signed in to your account. **Revoke** signs one out, for example a Mac you no longer use.

Changing your password signs out every Mac. The Mac you change it on signs in again by itself; on the others, sign in again.
