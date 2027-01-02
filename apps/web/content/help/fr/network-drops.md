Le dépôt par le réseau permet de copier des fichiers dans D-cubby depuis son propre ordinateur, directement depuis le **Finder** (Mac), l’**Explorateur de fichiers Windows** ou **Cyberduck**, sans ouvrir D-cubby. Le dossier de dépôt apparaît comme un lecteur réseau. D-cubby importe chaque fichier et l’attribue à la personne qui l’a déposé.

En coulisses, cela utilise WebDAV, une méthode standard de partage de dossiers sur le web, à une adresse sécurisée (HTTPS) : en général celle de D-cubby, ou une adresse distincte pour les dossiers de dépôt mise en place par votre administrateur. Utilisez toujours l’adresse indiquée dans **Comment se connecter**.

## Ce qu’il faut

- **D-cubby doit utiliser HTTPS.** Les apps envoient votre mot de passe à chaque requête : les dépôts sont donc refusés en HTTP simple. Si le serveur utilise HTTP simple, un administrateur peut le changer en exécutant `dcubby reconfigure` sur le serveur.
- **Sur un réseau privé,** chaque ordinateur doit d’abord [faire confiance au certificat de ce serveur](/help/trusting-the-server), une seule fois. Tant que ce n’est pas fait, le Finder et Windows refusent de se connecter.
- **Un propriétaire ou un administrateur active les dépôts** pour un [dossier surveillé](/help/watched-folders) (voir ci-dessous).
- **Il vous faut un [mot de passe d’app](/help/app-passwords)** et l’autorisation de déposer dans ce dossier. Les lecteurs ne peuvent jamais déposer de fichiers.

## Activer les dépôts pour un dossier (propriétaires et administrateurs)

1. Ouvrez **Paramètres → Dossiers surveillés** et cliquez sur le bouton en forme d’engrenage du dossier (**Modifier le dossier**).
2. Cochez **Autoriser le dépôt par le réseau**.
3. Sous **Qui peut déposer des fichiers**, choisissez **Toutes les personnes qui peuvent téléverser** (éditeurs, administrateurs et propriétaires) ou **Seulement les membres de ces groupes**, puis cochez les groupes.
4. Enregistrez. Le dossier affiche un badge **Dépôt réseau**, et son panneau **Comment se connecter** indique l’adresse à utiliser, par exemple `https://dam.example.org/dav/photo-inbox/`.

L’adresse est tirée du nom du dossier lors de sa création et ne change pas si le dossier est renommé. Les dépôts ne fonctionnent que lorsque le dossier est actif ; le suspendre suspend les dépôts.

## Se connecter depuis votre ordinateur

Demandez à un administrateur l’adresse du dossier (ou copiez-la depuis **Comment se connecter** si vous pouvez ouvrir les dossiers surveillés). Ensuite :

| App | Étapes |
|-----|-------|
| **Mac (Finder)** | Choisissez **Aller → Se connecter au serveur…**, collez l’adresse et cliquez sur **Se connecter**. Choisissez **Utilisateur enregistré** et saisissez votre adresse e-mail et votre mot de passe d’app. |
| **Windows** | Dans l’Explorateur de fichiers, faites un clic droit sur **Ce PC** et choisissez **Connecter un lecteur réseau…**. Collez l’adresse, cochez **Se connecter à l’aide d’informations d’identification différentes**, puis saisissez votre adresse e-mail et votre mot de passe d’app. |
| **Cyberduck** | Cliquez sur **Ouvrir une connexion**, choisissez **WebDAV (HTTPS)**, collez l’adresse comme serveur, puis saisissez votre adresse e-mail et votre mot de passe d’app. |

Se connecter à l’adresse sans nom de dossier, comme `https://dam.example.org/dav/`, liste tous les dossiers dans lesquels vous pouvez déposer. Avec l’app Mac, **Se connecter dans le Finder** (Connect in Finder) fait tout cela pour vous.

Copiez des fichiers dans le dossier comme dans n’importe quel dossier. Vous pouvez créer des sous-dossiers.

## Ce qui se passe ensuite

- **Seulement vos propres fichiers :** chaque personne ne voit que les fichiers qu’elle a déposés et qui n’ont pas encore été importés. Les dépôts des autres n’apparaissent jamais.
- **Import :** la prochaine analyse du dossier importe vos fichiers, ou tout de suite si un administrateur clique sur **Analyser maintenant**. Un fichier est importé une fois qu’il n’a pas changé depuis environ 10 secondes : une copie encore en cours n’est donc jamais importée à moitié écrite.
- **Puis ils quittent le dossier de dépôt :** une fois importé, un fichier est retiré du dossier de dépôt et apparaît dans la bibliothèque, à votre nom, avec les étiquettes du dossier. Un dossier de dépôt vide après un moment est normal.
- **Si la bibliothèque contient déjà le fichier,** même sous un autre nom, il n’est pas ajouté de nouveau. Il est retiré du dossier de dépôt, et l’avis **Déjà présents** dans votre barre latérale indique de quel fichier de la bibliothèque il s’agit. Videz la liste pour effacer l’avis ; il disparaît aussi au bout de 30 jours.
- **Si vous avez réservé un document** et déposez un fichier portant son nom, le fichier devient la version suivante du document au lieu d’un fichier distinct. Voir [Versions des documents](/help/document-versions).
- **Si un élément ne peut pas être importé,** il n’est pas supprimé : il passe dans un dossier nommé **⚠️ Not imported** de votre dossier de dépôt, et D-cubby affiche un avis rouge **Non importés** dans la barre latérale. C’est le cas des fichiers non pris en charge ou endommagés, et des documents Pages, Numbers, Keynote et Pixelmator qui sont en réalité des dossiers. Ouvrez ces derniers dans leur app, choisissez **Fichier → Avancé → Modifier le type de fichier → Fichier unique** (dans Pixelmator, exportez un PSD), puis déposez-les de nouveau. Retirez l’ancien du dossier, ou supprimez-le, pour effacer l’avis. Les propriétaires et administrateurs voient ceux de tout le monde sur la page **Dossiers surveillés**.
- **Les fichiers cachés** que votre ordinateur ajoute de lui-même (`.DS_Store`, fichiers `._`, `Thumbs.db`, `desktop.ini`, fichiers `~$` d’Office) sont acceptés pour que la copie n’échoue pas, puis ignorés et nettoyés.
- Les **Notifications** du dossier signalent chaque dépôt, et chaque dépôt refusé (mauvais mot de passe, personne non autorisée, fichier trop volumineux).

## Limites

- Les fichiers plus grands que la **Taille max. de fichier** du dossier sont refusés avant l’envoi.
- D-cubby refuse un dépôt qui laisserait moins de 2 Go libres sur le serveur.
- Après 10 mots de passe erronés pour une même adresse e-mail en 15 minutes, ou 20 depuis un même ordinateur en 5 minutes, les connexions depuis celui-ci sont refusées pendant quelques minutes.
- Si D-cubby est derrière le proxy de Cloudflare sans adresse distincte pour les dossiers de dépôt, les fichiers de plus de 100 Mo sont refusés. Via un Cloudflare Tunnel, ils le sont toujours.

## En cas de problème

- **Le mot de passe est refusé :** utilisez un mot de passe d’app, et non le mot de passe de votre compte, avec l’adresse e-mail de votre connexion. Vérifiez qu’il n’a pas été révoqué (un changement de mot de passe les révoque tous) et que vous avez le droit de déposer dans ce dossier.
- **Le Mac ou Windows signale un problème de certificat, ou ne se connecte pas :** l’ordinateur ne fait pas encore confiance au certificat de ce serveur. Voir [Faire confiance au certificat de ce serveur](/help/trusting-the-server). Utilisez exactement l’adresse indiquée dans « Comment se connecter ».
- **« Network drops need HTTPS » lorsque vous cochez la case :** le serveur utilise HTTP simple ; voir « Ce qu’il faut ».
- **Windows ne parvient pas à connecter le lecteur :** le service **WebClient** (« Client Web ») doit être en cours d’exécution (Services → WebClient → Démarrer, type de démarrage Automatique).
- **Windows refuse les fichiers de plus de 50 Mo environ :** c’est une limite de Windows lui-même. Un administrateur peut relever `FileSizeLimitInBytes` sous `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WebClient\Parameters` (jusqu’à `4294967295`) et redémarrer le service WebClient. Cyberduck n’a pas cette limite.
- **Les fichiers de plus de 100 Mo échouent (erreur 413) :** D-cubby est derrière le proxy de Cloudflare, qui refuse les fichiers plus gros. Un administrateur peut donner aux dossiers de dépôt leur propre adresse avec `dcubby reconfigure` sur le serveur. Reconnectez-vous ensuite avec la nouvelle adresse indiquée dans **Comment se connecter**. Via un Cloudflare Tunnel, cette adresse n’existe pas : envoyez les gros fichiers depuis l’app web ou l’app Mac.
