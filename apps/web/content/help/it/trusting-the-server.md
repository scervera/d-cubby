Questo vale solo quando D-cubby gira su una rete privata senza nome di dominio (un indirizzo come `https://dcubby.local` o `https://10.0.0.5`). I server con un nome di dominio pubblico usano un certificato che ogni computer già considera attendibile, e non c'è nulla da fare.

## Perché serve

D-cubby cifra ogni connessione con HTTPS. Su internet, un'autorità di certificazione pubblica garantisce il certificato di un sito. Un server sulla tua rete non ha un nome pubblico che un'autorità possa garantire, quindi D-cubby usa la **propria autorità di certificazione** e crea con quella i suoi certificati.

I tuoi computer non conoscono ancora quell'autorità. Finché ognuno non la considera attendibile, i browser mostrano un avviso, e Finder, Esplora file di Windows e l'app per Mac rifiutano di connettersi. La rendi attendibile **una sola volta per computer, telefono o tablet**. Continua a funzionare dopo gli aggiornamenti e i riavvii, e quando cambia l'indirizzo IP del server, perché D-cubby mantiene la stessa autorità.

## Considerarla attendibile su un computer

1. Su quel computer, apri la pagina di attendibilità del server: `http://` seguito dall'indirizzo del server e da `/trust`, ad esempio `http://dcubby.local/trust`. (Se hai già effettuato l'accesso qui, [questa è la pagina di attendibilità](/trust).)
2. Fai clic su **Scarica il certificato**.
3. **Controlla l'impronta.** La pagina mostra l'impronta SHA-256 del certificato. Prima di considerarlo attendibile, confrontala con quella che il tuo amministratore vede sul server con `dcubby ca-cert`. Se sono diverse, non installarlo: qualcos'altro sulla rete potrebbe fingersi il server.
4. Installalo:
   - **Mac:** apri il file scaricato `dcubby-ca.crt`; Accesso Portachiavi lo aggiunge (scegli **Sistema** se te lo chiede). Fai doppio clic su **Caddy Local Authority**, apri **Affidabilità**, imposta **Quando si utilizza questo certificato** su **Fidati sempre**, poi chiudi la finestra e inserisci la tua password.
   - **Windows:** apri `dcubby-ca.crt`, scegli **Installa certificato**, poi **Computer locale**, poi **Metti tutti i certificati nel seguente archivio**, scegli **Autorità di certificazione radice attendibili** e completa la procedura.
   - **iPhone e iPad:** apri la pagina di attendibilità in Safari e scarica il certificato, poi consenti il profilo. In **Impostazioni**, apri **Profilo scaricato** e installalo. Poi vai su **Impostazioni → Generali → Info → Impostazioni attendibilità certificati** e attivalo.
5. Apri D-cubby con `https://` e il suo indirizzo. Riavvia il browser se mostra ancora un avviso.

L'[app per Mac](/help/mac-app) può farlo per te: quando non riesce a connettersi a causa del certificato, propone **Trust This Server…** (Considera attendibile questo server), mostra l'impronta da confrontare e chiede la password del Mac.

## Usare l'indirizzo giusto

Il certificato è creato per l'indirizzo scelto quando D-cubby è stato installato, ad esempio `dcubby.local`. Usa esattamente quell'indirizzo in browser, Finder, Windows e nell'app per Mac. Un altro nome o un indirizzo IP diverso non corrisponderà, e otterrai un avviso sul certificato anche su un computer che considera attendibile l'autorità.

## Per gli amministratori

- `dcubby ca-cert` sul server salva il certificato in un file e ne stampa l'impronta.
- `dcubby reconfigure` cambia l'indirizzo. Il vecchio indirizzo resta nel certificato, quindi i computer che lo usano continuano a funzionare, e quelli che già considerano attendibile l'autorità non devono rifarlo.
- I backup includono l'autorità di certificazione (nelle loro impostazioni cifrate), quindi un server ripristinato con le sue impostazioni mantiene la stessa.
