This applies only when D-cubby runs on a private network without a domain name (an address such as `https://dcubby.local` or `https://10.0.0.5`). Servers with a public domain name use a certificate every computer already trusts, and there's nothing to do.

## Why this is needed

D-cubby encrypts every connection with HTTPS. On the internet, a public certificate authority vouches for a site's certificate. A server on your own network has no public name for one to vouch for, so D-cubby runs its **own certificate authority** and makes its certificates with it.

Your computers don't know that authority yet. Until each one trusts it, browsers show a warning, and Finder, Windows File Explorer and the Mac app refuse to connect. You trust it **once per computer, phone or tablet**. It keeps working after upgrades and restarts, and when the server's IP address changes, because D-cubby keeps the same authority.

## Trust it on a computer

1. On that computer, open the server's trust page: `http://` followed by the server's address and `/trust`, for example `http://dcubby.local/trust`. (If you're signed in here, [this is the trust page](/trust).)
2. Click **Download the certificate**.
3. **Check the fingerprint.** The page shows the certificate's SHA-256 fingerprint. Before trusting it, compare it with the one your administrator sees on the server with `dcubby ca-cert`. If they differ, don't install it: something else on the network may be pretending to be the server.
4. Install it:
   - **Mac:** open the downloaded `dcubby-ca.crt`; Keychain Access adds it (choose **System** if it asks). Double-click **Caddy Local Authority**, open **Trust**, set **When using this certificate** to **Always Trust**, then close the window and enter your password.
   - **Windows:** open `dcubby-ca.crt`, choose **Install Certificate**, then **Local Machine**, then **Place all certificates in the following store**, choose **Trusted Root Certification Authorities**, and finish.
   - **iPhone and iPad:** open the trust page in Safari and download the certificate, then allow the profile. In **Settings**, open **Profile Downloaded** and install it. Then go to **Settings → General → About → Certificate Trust Settings** and turn it on.
5. Open D-cubby with `https://` and its address. Restart the browser if it still warns.

The [Mac app](/help/mac-app) can do this for you: when it can't connect because of the certificate, it offers **Trust This Server…**, shows the fingerprint to compare, and asks for your Mac password.

## Use the right address

The certificate is made for the address chosen when D-cubby was installed, such as `dcubby.local`. Use exactly that address in browsers, Finder, Windows and the Mac app. Another name or a different IP address won't match, and you'll get a certificate warning even on a computer that trusts the authority.

## For administrators

- `dcubby ca-cert` on the server saves the certificate to a file and prints its fingerprint.
- `dcubby reconfigure` changes the address. The old address stays on the certificate, so computers using it keep working, and computers that already trust the authority don't need to trust it again.
- Backups include the certificate authority (in their encrypted settings), so a server restored with its settings keeps the same one.
