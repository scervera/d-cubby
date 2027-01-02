Depo sou rezo kite moun kopye fichye nan D-cubby depi pwòp òdinatè yo, dirèkteman nan **Finder** (Mac), **Windows File Explorer** oswa **Cyberduck**, san yo pa louvri D-cubby. Dosye depo a parèt tankou yon disk rezo. D-cubby enpòte chak fichye epi make li sou non moun ki depoze l la.

Dèyè rido a, sa sèvi ak WebDAV, yon fason estanda pou pataje dosye sou entènèt, sou yon adrès sekirize (HTTPS): anjeneral adrès D-cubby li menm, oswa yon adrès apa pou dosye depo yo ke administratè ou mete kanpe. Toujou sèvi ak adrès ki parèt nan **Kijan pou konekte**.

## Sa ou bezwen

- **D-cubby dwe sèvi ak HTTPS.** Aplikasyon yo voye modpas ou ak chak demann, kidonk yo refize depo sou HTTP senp. Si sèvè a sèvi ak HTTP senp, yon administratè ka chanje sa lè l egzekite `dcubby reconfigure` sou sèvè a.
- **Sou yon rezo prive,** chak òdinatè dwe premye [fè sètifika sèvè sa a konfyans](/help/trusting-the-server), yon sèl fwa. Toutotan l pa fè sa, Finder ak Windows refize konekte.
- **Yon pwopriyetè oswa yon administratè aktive depo** pou yon [dosye siveye](/help/watched-folders) (gade anba a).
- **Ou bezwen yon [modpas aplikasyon](/help/app-passwords)** ak pèmisyon pou depoze nan dosye sa a. Lektè pa janm ka depoze fichye.

## Aktive depo pou yon dosye (pwopriyetè ak administratè)

1. Louvri **Paramèt → Dosye ki sou siveyans** epi klike sou bouton angrenaj dosye a (**Modifye dosye a**).
2. Make **Pèmèt depo sou rezo a**.
3. Anba **Ki moun ki ka depoze fichye**, chwazi **Tout moun ki ka telechaje fichye** (editè, administratè ak pwopriyetè) oswa **Sèlman manm gwoup sa yo**, epi make gwoup yo.
4. Anrejistre. Dosye a montre yon badj **Depo sou rezo**, epi panno **Kijan pou konekte** li a montre adrès pou itilize a, tankou `https://dam.example.org/dav/photo-inbox/`.

Adrès la soti nan non dosye a lè yo kreye l, epi li pa chanje si yo chanje non dosye a. Depo mache sèlman lè dosye a aktif; si ou kanpe dosye a, depo yo kanpe tou.

## Konekte depi òdinatè ou

Mande yon administratè adrès dosye a (oswa kopye l nan **Kijan pou konekte** si ou ka louvri Dosye ki sou siveyans). Apre sa:

| Aplikasyon | Etap yo |
|-----|-------|
| **Mac (Finder)** | Chwazi **Go → Connect to Server…** (*Aller → Se connecter au serveur…*), kole adrès la epi klike sou **Connect** (*Se connecter*). Chwazi **Registered User** (*Utilisateur enregistré*) epi antre imèl ou ak modpas aplikasyon ou. |
| **Windows** | Nan File Explorer, klike adwat sou **This PC** (*Ce PC*) epi chwazi **Map network drive…** (*Connecter un lecteur réseau…*). Kole adrès la, chwazi **Connect using different credentials** (*Se connecter à l'aide d'informations d'identification différentes*), epi antre imèl ou ak modpas aplikasyon ou. |
| **Cyberduck** | Klike sou **Open Connection** (*Ouvrir une connexion*), chwazi **WebDAV (HTTPS)**, kole adrès la kòm sèvè, epi antre imèl ou ak modpas aplikasyon ou. |

Si ou konekte ak adrès la san non dosye, tankou `https://dam.example.org/dav/`, ou wè lis tout dosye ou gen dwa depoze ladan yo. Ak aplikasyon Mac la, **Connect in Finder** fè tout sa a pou ou.

Kopye fichye nan dosye a menm jan ou ta fè nan nenpòt dosye. Ou ka fè sou-dosye.

## Sa ki pase apre

- **Sèlman pwòp fichye ou:** chak moun wè sèlman fichye li menm li depoze ki poko enpòte. Depo lòt moun pa parèt.
- **Enpòtasyon:** pwochen eskanaj dosye a enpòte fichye ou yo, oswa touswit si yon administratè klike sou **Eskane kounye a**. Yon fichye enpòte lè li pa chanje depi apeprè 10 segonn, kidonk yo pa janm enpòte yon kopi ki poko fini.
- **Apre sa yo kite dosye depo a:** lè yo enpòte yo, yo retire fichye a nan dosye depo a epi li parèt nan bibliyotèk la, make sou non ou, ak etikèt dosye a. Se nòmal si dosye depo a vid apre yon ti tan.
- **Si bibliyotèk la gen fichye a deja,** menm sou yon lòt non, li pa ajoute ankò. Yo retire l nan dosye depo a, epi avi **Deja nan bibliyotèk** nan ba bò ou a montre ki fichye nan bibliyotèk la li ye. Vide lis la pou avi a disparèt; li disparèt tou apre 30 jou.
- **Si ou rezève yon dokiman** epi ou depoze yon fichye ki gen non l, fichye a vin pwochen vèsyon dokiman an olye yon fichye apa. Gade [Vèsyon dokiman](/help/document-versions).
- **Si yon bagay pa ka enpòte,** li pa efase: li ale nan yon dosye ki rele **⚠️ Not imported** nan dosye depo ou a, epi D-cubby montre yon avi wouj **Pa enpòte** nan ba bò a. Sa rive ak fichye D-cubby pa aksepte oswa ki domaje, ak dokiman Pages, Numbers, Keynote ak Pixelmator ki se dosye an reyalite. Louvri yo nan aplikasyon yo, chwazi **File → Advanced → Change File Type → Single File** (nan Pixelmator, ekspòte yon PSD), epi depoze yo ankò. Retire ansyen an nan dosye a, oswa efase l, pou avi a disparèt. Pwopriyetè ak administratè wè pa tout moun nan paj **Dosye siveye**.
- **Fichye kache** òdinatè ou ajoute poukont li (`.DS_Store`, fichye `._`, `Thumbs.db`, `desktop.ini`, fichye `~$` Office) aksepte pou kopi a pa echwe, epi apre sa yo inyore yo epi netwaye yo.
- **Notifikasyon** dosye a make chak depo, ak chak depo yo refize (move modpas, moun ki pa gen dwa, fichye ki twò gwo).

## Limit

- Yo refize fichye ki pi gwo pase **Gwosè maksimòm fichye** dosye a anvan yo voye yo.
- D-cubby refize yon depo ki ta kite mwens pase 2 GB lib sou sèvè a.
- Apre 10 move modpas pou yon sèl imèl nan 15 minit, oswa 20 depi yon sèl òdinatè nan 5 minit, yo refize koneksyon depi li pandan kèk minit.
- Si D-cubby dèyè proxy Cloudflare san yon adrès apa pou dosye depo yo, yo refize fichye ki depase 100 MB. Pa mwayen yon Cloudflare Tunnel, yo toujou refize yo.

## Si gen yon bagay ki pa mache

- **Yo refize modpas la:** sèvi ak yon modpas aplikasyon, pa modpas kont ou, ak imèl ou itilize pou konekte a. Verifye li pa revoke (yon chanjman modpas revoke yo tout) epi ou gen dwa depoze nan dosye sa a.
- **Mac la oswa Windows bay avètisman sou sètifika a, oswa pa konekte:** òdinatè a poko fè sètifika sèvè sa a konfyans. Gade [Fè sètifika sèvè sa a konfyans](/help/trusting-the-server). Sèvi ak egzakteman adrès ki nan Kijan pou konekte a.
- **"Network drops need HTTPS" lè ou make bwat la:** sèvè a sèvi ak HTTP senp; gade Sa ou bezwen.
- **Windows pa ka konekte disk la:** sèvis **WebClient** dwe ap mache (Services → WebClient → Start, kalite demaraj Automatic) (*Services → WebClient → Démarrer, type de démarrage Automatique*).
- **Windows refize fichye ki depase apeprè 50 MB:** se pwòp limit Windows. Yon administratè ka ogmante `FileSizeLimitInBytes` anba `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WebClient\Parameters` (jiska `4294967295`) epi relanse sèvis WebClient la. Cyberduck pa gen limit sa a.
- **Fichye ki depase 100 MB echwe (erè 413):** D-cubby dèyè proxy Cloudflare, ki refize fichye ki pi gwo. Yon administratè ka bay dosye depo yo pwòp adrès yo ak `dcubby reconfigure` sou sèvè a. Apre sa, konekte ankò ak nouvo adrès ki nan **Kijan pou konekte**. Pa mwayen yon Cloudflare Tunnel, pa gen adrès konsa: voye gwo fichye yo nan aplikasyon wèb la oswa aplikasyon Mac la.
