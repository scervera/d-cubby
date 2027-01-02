I rilasci in rete ti permettono di copiare file in D-cubby dal tuo computer, direttamente da **Finder** (Mac), **Esplora file di Windows** o **Cyberduck**, senza aprire D-cubby. La cartella di rilascio appare come un'unità di rete. D-cubby importa ogni file e lo attribuisce a chi lo ha rilasciato.

Dietro le quinte si usa WebDAV, un modo standard per condividere cartelle sul web, su un indirizzo sicuro (HTTPS): di solito quello di D-cubby, oppure un indirizzo separato per le cartelle di rilascio configurato dal tuo amministratore. Usa sempre l'indirizzo mostrato in **Come connettersi**.

## Cosa serve

- **D-cubby deve usare HTTPS.** Le app inviano la tua password a ogni richiesta, quindi i rilasci vengono rifiutati su HTTP semplice. Se il server usa HTTP semplice, un amministratore può cambiarlo eseguendo `dcubby reconfigure` sul server.
- **In una rete privata,** ogni computer deve prima [considerare attendibile il certificato di questo server](/help/trusting-the-server), una sola volta. Finché non lo fa, Finder e Windows rifiutano di connettersi.
- **Un proprietario o un amministratore attiva i rilasci** per una [cartella monitorata](/help/watched-folders) (vedi sotto).
- **Ti serve una [password per app](/help/app-passwords)** e il permesso di rilasciare file in quella cartella. I visualizzatori non possono mai rilasciare file.

## Attivare i rilasci per una cartella (proprietari e amministratori)

1. Apri **Impostazioni → Cartelle monitorate** e fai clic sul pulsante a forma di ingranaggio della cartella (**Modifica impostazioni cartella**).
2. Seleziona **Consenti i rilasci in rete**.
3. In **Chi può rilasciare file**, scegli **Tutti quelli che possono caricare** (editor, amministratori e proprietari) oppure **Solo i membri di questi gruppi**, poi seleziona i gruppi.
4. Salva. La cartella mostra un badge **Rilasci in rete** e il suo pannello **Come connettersi** mostra l'indirizzo da usare, ad esempio `https://dam.example.org/dav/photo-inbox/`.

L'indirizzo deriva dal nome della cartella al momento della creazione e non cambia se la cartella viene rinominata. I rilasci funzionano solo finché la cartella è attiva: mettendola in pausa, si mettono in pausa anche i rilasci.

## Connettersi dal tuo computer

Chiedi a un amministratore l'indirizzo della cartella (oppure copialo da **Come connettersi** se puoi aprire Cartelle monitorate). Poi:

| App | Passaggi |
|-----|-------|
| **Mac (Finder)** | Scegli **Vai → Connessione al server…**, incolla l'indirizzo e fai clic su **Connetti**. Scegli **Utente registrato** e inserisci la tua email e la password per app. |
| **Windows** | In Esplora file, fai clic con il tasto destro su **Questo PC** e scegli **Connetti unità di rete…**. Incolla l'indirizzo, seleziona **Connetti con credenziali diverse** e inserisci la tua email e la password per app. |
| **Cyberduck** | Fai clic su **Open Connection**, scegli **WebDAV (HTTPS)**, incolla l'indirizzo come server e inserisci la tua email e la password per app. |

Collegandoti all'indirizzo senza il nome di una cartella, come `https://dam.example.org/dav/`, vedi l'elenco di tutte le cartelle in cui puoi rilasciare file. Con l'app per Mac, **Connect in Finder** (Connetti nel Finder) fa tutto questo al posto tuo.

Copia i file nella cartella come faresti con qualsiasi altra cartella. Puoi creare sottocartelle.

## Cosa succede dopo

- **Solo i tuoi file:** ognuno vede soltanto i file che ha rilasciato e che non sono ancora stati importati. I rilasci degli altri non compaiono.
- **Importazione:** la scansione successiva della cartella importa i tuoi file, oppure subito se un amministratore fa clic su **Scansiona ora**. Un file viene importato quando è rimasto invariato per circa 10 secondi, così una copia ancora in corso non viene mai importata a metà.
- **Poi escono dalla cartella di rilascio:** una volta importato, un file viene rimosso dalla cartella di rilascio e compare nella libreria, attribuito a te, con i tag della cartella. Dopo un po' è normale trovare vuota la cartella di rilascio.
- **Se la libreria contiene già il file,** anche con un altro nome, non viene aggiunto di nuovo. Viene tolto dalla cartella di rilascio e l'avviso **Già nella libreria** nella tua barra laterale mostra di quale file della libreria si tratta. Svuota l'elenco per togliere l'avviso; sparisce comunque dopo 30 giorni.
- **Se hai prenotato un documento** e rilasci un file con il suo nome, il file diventa la versione successiva del documento invece di un file separato. Vedi [Versioni dei documenti](/help/document-versions).
- **Se qualcosa non può essere importato,** non viene eliminato: passa in una cartella chiamata **⚠️ Not imported** nella tua cartella di rilascio, e D-cubby mostra un avviso rosso **Non importati** nella barra laterale. Succede con file non supportati o danneggiati, e con documenti di Pages, Numbers, Keynote e Pixelmator che in realtà sono cartelle. Aprili nella loro app, scegli **File → Avanzate → Cambia tipo di file → File singolo** (in Pixelmator, esporta un PSD) e rilasciali di nuovo. Togli quello vecchio dalla cartella, o eliminalo, per far sparire l'avviso. Proprietari e amministratori vedono quelli di tutti nella pagina **Cartelle monitorate**.
- **I file nascosti** che il tuo computer aggiunge da solo (`.DS_Store`, i file `._`, `Thumbs.db`, `desktop.ini`, i file `~$` di Office) vengono accettati perché la copia non fallisca, poi ignorati e ripuliti.
- Le **Notifiche** della cartella elencano ogni rilascio e ogni rilascio rifiutato (password errata, utente non autorizzato, file troppo grande).

## Limiti

- I file più grandi della **Dimensione massima file** della cartella vengono rifiutati prima del caricamento.
- D-cubby rifiuta un rilascio che lascerebbe meno di 2 GB liberi sul server.
- Dopo 10 password errate per la stessa email in 15 minuti, o 20 da un singolo computer in 5 minuti, gli accessi da quel computer vengono rifiutati per qualche minuto.
- Se D-cubby è dietro il proxy di Cloudflare senza un indirizzo separato per le cartelle di rilascio, i file oltre 100 MB vengono rifiutati. Tramite un Cloudflare Tunnel, vengono sempre rifiutati.

## Se qualcosa non funziona

- **La password viene rifiutata:** usa una password per app, non la password del tuo account, con l'email con cui accedi. Controlla che non sia stata revocata (un cambio di password le revoca tutte) e che tu abbia il permesso di rilasciare file in questa cartella.
- **Il Mac o Windows mostra un avviso sul certificato, oppure non si connette:** il computer non considera ancora attendibile il certificato di questo server. Vedi [Considerare attendibile il certificato del server](/help/trusting-the-server). Usa esattamente l'indirizzo mostrato in Come connettersi.
- **«Network drops need HTTPS» quando selezioni la casella:** il server usa HTTP semplice; vedi Cosa serve.
- **Windows non riesce a connettere l'unità:** il servizio **WebClient** deve essere in esecuzione (Servizi → WebClient → Avvia, tipo di avvio Automatico).
- **Windows rifiuta i file di oltre 50 MB circa:** è un limite di Windows stesso. Un amministratore può aumentare `FileSizeLimitInBytes` in `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WebClient\Parameters` (fino a `4294967295`) e riavviare il servizio WebClient. Cyberduck non ha un limite simile.
- **I file oltre 100 MB non riescono (errore 413):** D-cubby è dietro il proxy di Cloudflare, che rifiuta i file più grandi. Un amministratore può dare alle cartelle di rilascio un indirizzo proprio con `dcubby reconfigure` sul server. Poi connettiti di nuovo con il nuovo indirizzo mostrato in **Come connettersi**. Tramite un Cloudflare Tunnel questo indirizzo non esiste: carica i file grandi nell’app web o nell’app per Mac.
