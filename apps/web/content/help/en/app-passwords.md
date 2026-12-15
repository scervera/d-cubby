An app password is a separate password you make for one app, such as Finder on your studio iMac. Finder, Windows File Explorer and Cyberduck sign in with your **email** and an **app password** to [drop files over the network](/help/network-drops). They never use your account password.

## Why not just use my account password?

- **These apps keep the password.** Finder and Windows save it and send it with every request, sometimes for months. If one of those computers is lost or someone else uses it, you revoke that app password. Your account and your other computers aren't affected.
- **They can do less.** An app password only lets an app drop files into folders you're allowed to drop into. It can't sign in to D-cubby in a browser, see the library, change settings or delete anything.
- **Your real password stays private.** You never type it into another program's sign-in window, and changing it doesn't break anything you didn't intend to.
- **You can see where they're used.** Each app password shows when it was last used, so you can spot one you no longer need.

## Make an app password

App passwords are for editors, admins and owners, who can drop files. Viewers don't have them.

1. Open **App passwords** at the bottom of the sidebar.
2. Under **New app password**, give it a name that says where it will be used, such as "Studio iMac Finder" or "Laptop Cyberduck", and click **Create**.
3. Copy the password. **It's shown only once.** If you lose it, revoke it and make another.
4. In Finder, Windows or Cyberduck, sign in with your **email** as the user name and the **app password** as the password. Let the app save it.

Make one per computer or app, so you can revoke each on its own. The [Mac app's](/help/mac-app) **Connect in Finder** button makes one for its Mac by itself.

## Revoke an app password

Click **Revoke** next to it. Apps using it are signed out at once and will ask for a password again.

D-cubby also revokes **all** your app passwords when:

- you change your password, or an admin resets it,
- an admin disables your account.

After a password change, make new app passwords for the computers that drop files.
