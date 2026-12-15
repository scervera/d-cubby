Ein überwachter Ordner ist ein Ordner auf dem Server, den D-cubby nach einem Zeitplan prüft. Neue Dateien, die darin abgelegt werden, werden automatisch mit den Tags deiner Wahl in die Bibliothek importiert. Er ist für Dateien gedacht, die auf dem Server selbst ankommen: der Ausgabeordner eines Scanners, ein Upload-Ordner einer Kamera, ein freigegebener Ordner auf einem Netzlaufwerk (NAS) oder ein USB-Laufwerk.

Überwachte Ordner werden von Eigentümern und Administratoren verwaltet, unter **Einstellungen → Überwachte Ordner**.

## 1. Den Ordner auf dem Server anbinden

D-cubby läuft in Containern und sieht nur die Ordner, die du daran anbindest. Führe auf dem Server Folgendes aus:

```
dcubby watchers
```

Wähle einen Ordner oder erstelle einen. Er wird mit D-cubby schreibgeschützt unter einem kurzen Namen geteilt und erscheint in D-cubby unter `/watched`, zum Beispiel `/watched/inbox`.

Tipp: Binde einmal einen übergeordneten Ordner an. Unterordner, die du später darin anlegst, erscheinen sofort in D-cubby, ohne dass du `dcubby watchers` erneut ausführen musst.

## 2. In D-cubby hinzufügen

1. Öffne **Einstellungen → Überwachte Ordner** und klicke auf **Ordner hinzufügen**.
2. Wähle unter **Ordner** den angebundenen Ordner oder einen seiner Unterordner.
3. Lege fest, wie oft er geprüft wird (**Prüfen alle**), die **Max. Dateigröße (GB)** und die **Tags für importierte Dateien** (durch Kommas getrennt).
4. Lass **Aktiv** eingeschaltet und klicke auf **Ordner hinzufügen**.

## 3. Dateien hineinlegen

Jeder Durchlauf importiert die neuen Dateien. Die Originale bleiben, wo sie sind; D-cubby merkt sich, was importiert wurde, sodass nichts doppelt importiert wird. Dateien, die gerade noch geschrieben werden, bleiben für den nächsten Durchlauf liegen.

Jeder Ordner zeigt, wann er zuletzt geprüft wurde und wann er das nächste Mal geprüft wird, wie viele Dateien er importiert hat und eventuelle Fehler. Nutze:

- **Jetzt prüfen**, um sofort zu importieren.
- **Prüfverlauf**, um zu sehen, was jeder Durchlauf gefunden und importiert hat.
- **Benachrichtigungen** für Probleme, zum Beispiel eine Datei, die nicht importiert werden konnte.
- **Überwachung pausieren**, um das Prüfen eine Weile zu stoppen, und **Ordner entfernen**, um es endgültig zu beenden. Das Entfernen eines Ordners löscht nicht die bereits importierten Dateien.

Zeigt ein Ordner **Nicht lesbar**, kann D-cubby den Pfad nicht erreichen: Prüfe, ob das Laufwerk oder die Netzwerkfreigabe auf dem Server eingebunden ist und ob der Ordner noch existiert.

## Personen Dateien hineinlegen lassen

Bearbeite den Ordner und aktiviere **Ablage über das Netzwerk erlauben**. Personen können dann Dateien aus dem Finder, dem Windows Explorer oder Cyberduck hineinkopieren und sich dabei mit einem [App-Passwort](/help/app-passwords) anmelden. Abgelegte Dateien werden als die Person importiert, die sie abgelegt hat, und danach aus dem Ablageordner entfernt. Siehe [Netzwerkablage](/help/network-drops).
