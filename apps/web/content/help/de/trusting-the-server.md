Das gilt nur, wenn D-cubby in einem privaten Netzwerk ohne Domainnamen läuft (eine Adresse wie `https://dcubby.local` oder `https://10.0.0.5`). Server mit einem öffentlichen Domainnamen verwenden ein Zertifikat, dem jeder Computer bereits vertraut, und du musst nichts tun.

## Warum das nötig ist

D-cubby verschlüsselt jede Verbindung mit HTTPS. Im Internet bürgt eine öffentliche Zertifizierungsstelle für das Zertifikat einer Website. Ein Server in deinem eigenen Netzwerk hat keinen öffentlichen Namen, für den sie bürgen könnte, deshalb betreibt D-cubby eine **eigene Zertifizierungsstelle** und stellt seine Zertifikate damit aus.

Deine Computer kennen diese Zertifizierungsstelle noch nicht. Solange ihr nicht jeder vertraut, zeigen Browser eine Warnung, und Finder, der Windows Explorer und die Mac-App verweigern die Verbindung. Du vertraust ihr **einmal pro Computer, Smartphone oder Tablet**. Das bleibt nach Updates und Neustarts erhalten und auch, wenn sich die IP-Adresse des Servers ändert, weil D-cubby dieselbe Zertifizierungsstelle behält.

## Auf einem Computer vertrauen

1. Öffne auf diesem Computer die Vertrauensseite des Servers: `http://` gefolgt von der Adresse des Servers und `/trust`, zum Beispiel `http://dcubby.local/trust`. (Wenn du hier angemeldet bist, [ist das die Vertrauensseite](/trust).)
2. Klicke auf **Zertifikat herunterladen**.
3. **Prüfe den Fingerabdruck.** Die Seite zeigt den SHA-256-Fingerabdruck des Zertifikats. Vergleiche ihn, bevor du vertraust, mit dem, den deine Administration auf dem Server mit `dcubby ca-cert` sieht. Weichen sie ab, installiere es nicht: Möglicherweise gibt sich etwas anderes im Netzwerk als der Server aus.
4. Installiere es:
   - **Mac:** Öffne die heruntergeladene Datei `dcubby-ca.crt`; die Schlüsselbundverwaltung fügt sie hinzu (wähle **System**, falls sie danach fragt). Doppelklicke auf **Caddy Local Authority**, öffne **Vertrauen**, setze **Bei Verwendung dieses Zertifikats** auf **Immer vertrauen**, schließe dann das Fenster und gib dein Passwort ein.
   - **Windows:** Öffne `dcubby-ca.crt`, wähle **Zertifikat installieren**, dann **Lokaler Computer**, dann **Alle Zertifikate in folgendem Speicher speichern**, wähle **Vertrauenswürdige Stammzertifizierungsstellen** und schließe ab.
   - **iPhone und iPad:** Öffne die Vertrauensseite in Safari und lade das Zertifikat herunter, erlaube dann das Profil. Öffne in den **Einstellungen** **Profil geladen** und installiere es. Gehe dann zu **Einstellungen → Allgemein → Info → Zertifikatsvertrauenseinstellungen** und schalte es ein.
5. Öffne D-cubby mit `https://` und seiner Adresse. Starte den Browser neu, falls er weiter warnt.

Die [Mac-App](/help/mac-app) kann das für dich übernehmen: Wenn sie sich wegen des Zertifikats nicht verbinden kann, bietet sie **Diesem Server vertrauen …** an, zeigt den Fingerabdruck zum Vergleichen und fragt nach dem Passwort deines Macs.

## Die richtige Adresse verwenden

Das Zertifikat wird für die Adresse ausgestellt, die bei der Installation von D-cubby gewählt wurde, zum Beispiel `dcubby.local`. Verwende genau diese Adresse in Browsern, im Finder, unter Windows und in der Mac-App. Ein anderer Name oder eine andere IP-Adresse passt nicht, und du erhältst eine Zertifikatswarnung, selbst auf einem Computer, der der Zertifizierungsstelle vertraut.

## Für Administratoren

- `dcubby ca-cert` auf dem Server speichert das Zertifikat in einer Datei und gibt seinen Fingerabdruck aus.
- `dcubby reconfigure` ändert die Adresse. Die alte Adresse bleibt auf dem Zertifikat, sodass Computer, die sie verwenden, weiter funktionieren, und Computer, die der Zertifizierungsstelle bereits vertrauen, müssen ihr nicht erneut vertrauen.
- Backups enthalten die Zertifizierungsstelle (in ihren verschlüsselten Einstellungen), sodass ein Server, der mit seinen Einstellungen wiederhergestellt wird, dieselbe behält.
