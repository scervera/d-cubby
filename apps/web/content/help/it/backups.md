Un backup è una copia di tutto ciò che serve a D-cubby per ripartire dopo il guasto di un disco o la perdita del server. I backup vengono configurati sul server da chi lo amministra, poi pianificati e tenuti sotto controllo da **Impostazioni → Backup** da proprietari e amministratori.

## Cosa contiene un backup

- **Il database:** i dettagli di ogni risorsa, i tag, le cartelle smart, gli utenti, i gruppi e le impostazioni fatte nell'app.
- **I file archiviati:** gli originali di tutto ciò che c'è nella libreria.
- **Le impostazioni del server** (password, chiavi, licenza e autorità di certificazione), **cifrate** con la passphrase del backup.

I backup vengono conservati in una cartella sul server, meglio se su un secondo disco, un'unità USB o una condivisione di rete (NAS), così un solo disco guasto non porta via tutto. Dopo il primo backup, ogni nuovo backup copia solo i file nuovi, quindi quelli successivi sono rapidi.

## Configurare i backup (sul server)

```
dcubby backup setup
```

Ti chiede la cartella dei backup e la **passphrase del backup**. Poi, per tenere una copia anche altrove (un bucket compatibile con S3, come AWS S3, Cloudflare R2, Backblaze B2 o Wasabi):

```
dcubby backup offsite
```

Un backup sul server non sopravvive a un incendio, a un'alluvione o a un furto; la copia esterna sì.

## La passphrase del backup

Le impostazioni contenute in ogni backup sono cifrate con la passphrase scelta durante la configurazione. **Conservala con cura, lontano dal server**, in un gestore di password o su carta. Se la perdi, nessuno potrà aprire le impostazioni nei tuoi backup e non esiste alcun ripristino. La libreria (database e file) si potrebbe comunque recuperare, ma le impostazioni del server andrebbero configurate da capo.

Il database e i file di un backup non sono cifrati, quindi tieni privati la cartella dei backup e il bucket.

## Pianificazione e cronologia (nell'app)

In **Impostazioni → Backup**:

- **Esegui backup ora** avvia subito un backup.
- **Pianificazione:** esegui il backup in automatico una volta al giorno all'ora scelta e decidi quanti backup conservare. Dopo ogni backup, quelli più vecchi vengono eliminati, sia nella cartella sia nella copia esterna.
- **Stato** mostra l'ultimo e il prossimo backup e la copia esterna.
- **Cronologia** elenca i backup recenti, compresi quelli falliti, con ciò che ciascuno ha copiato. Un file che non corrisponde più al suo checksum viene segnalato lì.

## Ripristino

Il ripristino si fa sul server, che chiede conferma prima di modificare qualsiasi cosa:

- `dcubby backup list` elenca i backup (`--offsite` per quelli nel bucket).
- `dcubby restore` ripristina il più recente, oppure `dcubby restore BACKUP` ne ripristina uno in particolare. Aggiungi `--offsite` per scaricarlo prima dal bucket.
- Su un nuovo server, aggiungi `--with-settings` per ripristinare anche le impostazioni del server; ti chiederà la passphrase del backup.
- Per spostare la libreria in un altro spazio di archiviazione (dal disco del server a un bucket, di nuovo indietro, o verso un altro bucket o fornitore), configura prima il nuovo spazio, poi aggiungi `--migrate-storage`. I file vengono copiati lì dal backup; il vecchio spazio non viene svuotato.
