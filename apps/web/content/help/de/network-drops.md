Mit der Netzwerkablage kopieren Personen Dateien von ihrem eigenen Computer in D-cubby, direkt aus dem **Finder** (Mac), dem **Windows Explorer** oder **Cyberduck**, ohne D-cubby zu öffnen. Der Ablageordner erscheint wie ein Netzlaufwerk. D-cubby importiert jede Datei und schreibt sie der Person gut, die sie abgelegt hat.

Im Hintergrund wird dafür WebDAV verwendet, ein Standardverfahren, um Ordner über das Web freizugeben, und zwar über eine sichere (HTTPS-)Adresse: meist die von D-cubby selbst oder eine eigene Adresse für Ablageordner, die deine Administration eingerichtet hat. Verwende immer die Adresse aus **So verbindest du dich**.

## Was du brauchst

- **D-cubby muss HTTPS verwenden.** Apps senden dein Passwort mit jeder Anfrage, deshalb werden Ablagen über reines HTTP abgelehnt. Verwendet der Server reines HTTP, kann eine Administration das ändern, indem sie `dcubby reconfigure` auf dem Server ausführt.
- **In einem privaten Netzwerk** muss jeder Computer zuerst einmalig dem [Zertifikat dieses Servers vertrauen](/help/trusting-the-server). Solange er das nicht tut, verweigern Finder und Windows die Verbindung.
- **Ein Eigentümer oder Administrator aktiviert die Ablage** für einen [überwachten Ordner](/help/watched-folders) (siehe unten).
- **Du brauchst ein [App-Passwort](/help/app-passwords)** und die Berechtigung, in diesen Ordner abzulegen. Betrachter können nie Dateien ablegen.

## Die Ablage für einen Ordner aktivieren (Eigentümer und Administratoren)

1. Öffne **Einstellungen → Überwachte Ordner** und klicke auf die Zahnrad-Schaltfläche des Ordners (**Ordner bearbeiten**).
2. Aktiviere **Ablage über das Netzwerk erlauben**.
3. Wähle unter **Wer Dateien ablegen darf** entweder **Alle, die hochladen dürfen** (Bearbeiter, Administratoren und Eigentümer) oder **Nur Mitglieder dieser Gruppen** und hake dann die Gruppen an.
4. Speichere. Der Ordner zeigt ein Etikett **Netzwerkablage**, und sein Bereich **So verbindest du dich** zeigt die Adresse, die du verwenden sollst, zum Beispiel `https://dam.example.org/dav/photo-inbox/`.

Die Adresse entsteht aus dem Namen des Ordners bei seiner Erstellung und ändert sich nicht, wenn der Ordner umbenannt wird. Ablagen funktionieren nur, solange der Ordner aktiv ist; pausierst du ihn, pausieren auch die Ablagen.

## Vom Computer aus verbinden

Frage eine Administration nach der Adresse des Ordners (oder kopiere sie aus **So verbindest du dich**, falls du die überwachten Ordner öffnen kannst). Dann:

| App | Schritte |
|-----|----------|
| **Mac (Finder)** | Wähle **Gehe zu → Mit Server verbinden …**, füge die Adresse ein und klicke auf **Verbinden**. Wähle **Registrierter Benutzer** und gib deine E-Mail-Adresse und das App-Passwort ein. |
| **Windows** | Klicke im Explorer mit der rechten Maustaste auf **Dieser PC** und wähle **Netzlaufwerk verbinden …**. Füge die Adresse ein, aktiviere **Verbindung mit anderen Anmeldeinformationen herstellen** und gib deine E-Mail-Adresse und das App-Passwort ein. |
| **Cyberduck** | Klicke auf **Neue Verbindung**, wähle **WebDAV (HTTPS)**, füge die Adresse als Server ein und gib deine E-Mail-Adresse und das App-Passwort ein. |

Wenn du dich mit der Adresse ohne Ordnernamen verbindest, zum Beispiel `https://dam.example.org/dav/`, werden alle Ordner aufgelistet, in die du ablegen darfst. Mit der Mac-App erledigt **In Finder verbinden** all das für dich.

Kopiere Dateien in den Ordner, wie du es mit jedem anderen Ordner tun würdest. Du kannst Unterordner anlegen.

## Was danach passiert

- **Nur deine eigenen Dateien:** Jede Person sieht nur die Dateien, die sie selbst abgelegt hat und die noch nicht importiert wurden. Die Ablagen anderer erscheinen nie.
- **Import:** Beim nächsten Durchlauf des Ordners werden deine Dateien importiert, oder sofort, wenn eine Administration auf **Jetzt prüfen** klickt. Eine Datei wird importiert, sobald sie etwa 10 Sekunden unverändert war, sodass eine noch laufende Kopie nie halb geschrieben importiert wird.
- **Danach verschwinden sie aus dem Ablageordner:** Nach dem Import wird die Datei aus dem Ablageordner entfernt und erscheint in der Bibliothek, dir gutgeschrieben und mit den Tags des Ordners. Ein nach einer Weile leerer Ablageordner ist normal.
- **Wenn die Bibliothek die Datei schon hat,** auch unter einem anderen Namen, wird sie nicht noch einmal hinzugefügt. Sie wird aus dem Ablageordner entfernt, und der Hinweis **Bereits vorhanden** in deiner Seitenleiste zeigt, welche Datei die Bibliothek schon hat. Leere die Liste, damit der Hinweis verschwindet; nach 30 Tagen verschwindet er von selbst.
- **Wenn du ein Dokument ausgecheckt hast** und eine Datei mit seinem Dateinamen ablegst, wird sie die nächste Version des Dokuments statt einer eigenen Datei. Siehe [Dokumentversionen](/help/document-versions).
- **Was sich nicht importieren lässt,** wird nicht gelöscht: Es kommt in einen Ordner namens **⚠️ Not imported** in deinem Ablageordner, und D-cubby zeigt in der Seitenleiste einen roten Hinweis **Nicht importiert**. Das betrifft nicht unterstützte oder beschädigte Dateien sowie Dokumente aus Pages, Numbers, Keynote und Pixelmator, die in Wirklichkeit Ordner sind. Öffne diese in ihrer App, wähle **Ablage → Erweitert → Dateityp ändern → Einzelne Datei** (in Pixelmator: als PSD exportieren) und lege sie erneut ab. Nimm das alte Dokument aus dem Ordner oder lösche es, damit der Hinweis verschwindet. Eigentümer und Administratoren sehen die aller Personen auf der Seite **Überwachte Ordner**.
- **Versteckte Dateien**, die dein Computer von selbst anlegt (`.DS_Store`, `._`-Dateien, `Thumbs.db`, `desktop.ini`, `~$`-Dateien von Office), werden akzeptiert, damit das Kopieren nicht fehlschlägt, dann ignoriert und aufgeräumt.
- Die **Benachrichtigungen** des Ordners listen jede Ablage auf und jede abgelehnte (ein falsches Passwort, eine Person ohne Berechtigung, eine zu große Datei).

## Grenzen

- Dateien, die größer als die **Max. Dateigröße** des Ordners sind, werden vor dem Hochladen abgelehnt.
- D-cubby lehnt eine Ablage ab, nach der auf dem Server weniger als 2 GB frei wären.
- Nach 10 falschen Passwörtern für dieselbe E-Mail-Adresse innerhalb von 15 Minuten oder 20 von einem Computer innerhalb von 5 Minuten werden Anmeldungen von dort einige Minuten lang abgelehnt.
- Läuft D-cubby hinter dem Proxy von Cloudflare ohne eigene Adresse für Ablageordner, werden Dateien über 100 MB abgelehnt. Über einen Cloudflare Tunnel werden sie immer abgelehnt.

## Wenn etwas nicht funktioniert

- **Das Passwort wird abgelehnt:** Verwende ein App-Passwort, nicht dein Kontopasswort, zusammen mit der E-Mail-Adresse, mit der du dich anmeldest. Prüfe, dass es nicht widerrufen wurde (eine Passwortänderung widerruft alle) und dass du in diesen Ordner ablegen darfst.
- **Der Mac oder Windows warnt vor dem Zertifikat oder verbindet nicht:** Der Computer vertraut dem Zertifikat dieses Servers noch nicht. Siehe [Dem Zertifikat dieses Servers vertrauen](/help/trusting-the-server). Verwende genau die Adresse, die unter „So verbindest du dich“ steht.
- **„Network drops need HTTPS“ beim Anhaken des Kästchens:** Der Server verwendet reines HTTP; siehe „Was du brauchst“.
- **Windows kann das Laufwerk nicht verbinden:** Der Dienst **WebClient** muss laufen (Dienste → WebClient → Starten, Starttyp Automatisch).
- **Windows lehnt Dateien über etwa 50 MB ab:** Das ist die eigene Grenze von Windows. Eine Administration kann `FileSizeLimitInBytes` unter `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WebClient\Parameters` erhöhen (bis zu `4294967295`) und den Dienst WebClient neu starten. Cyberduck hat keine solche Grenze.
- **Dateien über 100 MB schlagen fehl (Fehler 413):** D-cubby läuft hinter dem Proxy von Cloudflare, der größere Dateien ablehnt. Eine Administration kann den Ablageordnern mit `dcubby reconfigure` auf dem Server eine eigene Adresse geben. Verbinde dich danach erneut mit der neuen Adresse aus **So verbindest du dich**. Über einen Cloudflare Tunnel gibt es keine solche Adresse: Lade große Dateien in der Web-App oder der Mac-App hoch.
