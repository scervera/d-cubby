Una cartella monitorata è una cartella sul server che D-cubby controlla a intervalli regolari. I nuovi file che ci metti dentro vengono importati automaticamente nella libreria, con i tag che scegli. Serve per i file che arrivano sul server stesso: la cartella di uscita di uno scanner, la cartella di caricamento di una fotocamera, una cartella condivisa su un'unità di rete (NAS) o un'unità USB.

Le cartelle monitorate sono gestite da proprietari e amministratori, in **Impostazioni → Cartelle monitorate**.

## 1. Collega la cartella sul server

D-cubby gira in container e vede solo le cartelle che gli colleghi. Sul server, esegui:

```
dcubby watchers
```

Scegli o crea una cartella. Viene condivisa con D-cubby in sola lettura, con un nome breve, e compare in D-cubby sotto `/watched`, per esempio `/watched/inbox`.

Consiglio: collega una sola volta una cartella principale. Le sottocartelle che crei al suo interno in seguito compaiono subito in D-cubby, senza dover rieseguire `dcubby watchers`.

## 2. Aggiungila in D-cubby

1. Apri **Impostazioni → Cartelle monitorate** e clicca su **Aggiungi cartella**.
2. In **Cartella**, scegli la cartella collegata o una delle sue sottocartelle.
3. Scegli ogni quanto scansionarla (**Scansione ogni**), la **Dimensione massima file** e i **Tag per i file importati** (separati da virgole).
4. Lascia **Attiva** selezionata e clicca su **Aggiungi cartella**.

## 3. Mettici dentro i file

A ogni scansione vengono importati i file nuovi. Gli originali restano dove sono; D-cubby ricorda cosa ha importato, quindi nulla viene importato due volte. I file ancora in fase di scrittura vengono lasciati alla scansione successiva.

Ogni cartella mostra quando è stata scansionata l'ultima volta e quando sarà la prossima, quanti file ha importato ed eventuali errori. Puoi usare:

- **Scansiona ora** per importare subito.
- **Cronologia scansioni** per vedere cosa ha trovato e importato ogni scansione.
- **Notifiche** per i problemi, come un file che non è stato possibile importare.
- **Sospendi monitoraggio** per smettere di scansionare per un po', e **Rimuovi cartella** per smettere definitivamente. Rimuovere una cartella non elimina i file già importati.

Se una cartella mostra **Cartella non leggibile**, D-cubby non riesce a raggiungere il percorso: controlla che il disco o la condivisione di rete sia montata sul server e che la cartella esista ancora.

## Permetti ad altre persone di rilasciarci file

Modifica la cartella e seleziona **Consenti i rilasci in rete**. A quel punto chiunque può copiarci dei file da Finder, da Esplora file di Windows o da Cyberduck, accedendo con una [password per app](/help/app-passwords). I file rilasciati vengono importati a nome di chi li ha rilasciati, poi rimossi dalla cartella di rilascio. Vedi [Rilasci in rete](/help/network-drops).
