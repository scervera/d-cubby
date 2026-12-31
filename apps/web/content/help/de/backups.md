Ein Backup ist eine Kopie von allem, was D-cubby braucht, um nach einem Festplattenausfall oder dem Verlust eines Servers wieder zu funktionieren. Backups werden auf dem Server von dessen Administration eingerichtet und dann von Eigentümern und Administratoren unter **Einstellungen → Backups** geplant und überwacht.

## Was ein Backup enthält

- **Die Datenbank:** die Details jeder Datei, Tags, Smart-Ordner, Benutzer, Gruppen und in der App vorgenommene Einstellungen.
- **Die gespeicherten Dateien:** die Originale von allem in der Bibliothek.
- **Die Einstellungen des Servers** (Passwörter, Schlüssel, die Lizenz und die Zertifizierungsstelle), **verschlüsselt** mit der Backup-Passphrase.

Backups werden in einem Ordner auf dem Server aufbewahrt, idealerweise auf einer zweiten Festplatte, einem USB-Laufwerk oder einer Netzwerkfreigabe (NAS), damit eine ausgefallene Festplatte nicht beides mitnimmt. Nach dem ersten Backup kopiert jedes nur neue Dateien, sodass spätere Backups schnell sind.

## Backups einrichten (auf dem Server)

```
dcubby backup setup
```

Das fragt nach dem Backup-Ordner und der **Backup-Passphrase**. Um zusätzlich eine Kopie an einem anderen Ort aufzubewahren (ein S3-kompatibler Bucket wie AWS S3, Cloudflare R2, Backblaze B2 oder Wasabi):

```
dcubby backup offsite
```

Ein Backup auf dem Server übersteht weder Feuer noch Wasserschaden noch Diebstahl; die externe Kopie schon.

## Die Backup-Passphrase

Die Einstellungen in jedem Backup sind mit der Passphrase verschlüsselt, die bei der Einrichtung gewählt wurde. **Bewahre sie sicher auf, getrennt vom Server**, in einem Passwortmanager oder auf Papier. Geht sie verloren, kann niemand die Einstellungen in deinen Backups öffnen, und es gibt kein Zurücksetzen. Die Bibliothek selbst (Datenbank und Dateien) ließe sich weiterhin wiederherstellen, aber die Einstellungen des Servers müssten neu eingerichtet werden.

Die Datenbank und die Dateien in einem Backup sind nicht verschlüsselt, halte also den Backup-Ordner und den Bucket privat.

## Zeitplan und Verlauf (in der App)

Unter **Einstellungen → Backups**:

- **Jetzt sichern** startet ein Backup.
- **Zeitplan:** einmal täglich zu einer gewählten Uhrzeit automatisch sichern und festlegen, wie viele Backups aufbewahrt werden. Ältere werden nach jedem Backup entfernt, im Ordner und extern.
- **Status** zeigt das letzte und das nächste Backup und die externe Kopie.
- **Verlauf** listet die letzten Backups auf, auch fehlgeschlagene, und was jedes kopiert hat. Eine Datei, die nicht mehr zu ihrer Prüfsumme passt, wird dort gemeldet.

## Wiederherstellen

Die Wiederherstellung erfolgt auf dem Server, der nachfragt, bevor er etwas ändert:

- `dcubby backup list` listet die Backups auf (`--offsite` für die im Bucket).
- `dcubby restore` spielt das neueste zurück, oder `dcubby restore BACKUP` ein bestimmtes. Füge `--offsite` hinzu, um es zuerst aus dem Bucket herunterzuladen.
- Füge auf einem neuen Server `--with-settings` hinzu, um auch die Einstellungen des Servers wiederherzustellen; dabei wirst du nach der Backup-Passphrase gefragt.
- Um die Bibliothek in einen anderen Speicher zu verschieben (von der Festplatte des Servers in einen Bucket, zurück oder in einen anderen Bucket oder zu einem anderen Anbieter), richte zuerst den neuen Speicher ein und füge dann `--migrate-storage` hinzu. Die Dateien werden aus dem Backup dorthin kopiert; der alte Speicher wird nicht geleert.
