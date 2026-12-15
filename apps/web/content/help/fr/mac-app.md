L’app D-cubby pour Mac met votre bibliothèque sur votre Mac : parcourez-la et recherchez-y dans sa propre fenêtre, affichez-la comme un dossier dans le Finder, gardez des fichiers sur le Mac et faites-les glisser dans Final Cut Pro et d’autres apps. Elle est fournie avec l’**édition sous licence** (Licensed Edition) de D-cubby ; demandez-la à votre administrateur.

## Se connecter

1. Ouvrez D-cubby sur le Mac. Les serveurs de votre réseau apparaissent sous le formulaire de connexion ; cliquez sur le vôtre, ou saisissez son adresse.
2. Connectez-vous avec votre adresse e-mail et votre mot de passe D-cubby.
3. Sur un réseau privé, si le Mac ne fait pas encore confiance au certificat du serveur, cliquez sur **Faire confiance à ce serveur…** (Trust This Server…) et comparez l’empreinte (voir [Faire confiance au certificat de ce serveur](/help/trusting-the-server)).
4. macOS vous demande d’activer le dossier Finder de D-cubby : **Réglages Système → Général → Ouverture et extensions → Fournisseurs de fichiers** (System Settings → General → Login Items & Extensions → File Providers). Vous seul pouvez l’activer ; l’app affiche un bouton qui ouvre le bon endroit.

La licence détermine combien de Mac peuvent se connecter. S’ils sont tous utilisés, l’app liste vos autres Mac pour que vous puissiez en déconnecter un.

## Votre bibliothèque dans le Finder

Votre bibliothèque apparaît dans la barre latérale du Finder, sous **Emplacements**. Les fichiers se téléchargent lorsque vous les ouvrez, et macOS supprime les copies téléchargées quand le disque manque de place. Pour garder un fichier sur le Mac, choisissez **Conserver téléchargé** (Keep Downloaded) ; il reste alors même hors connexion. **Supprimer le téléchargement** (Remove Download) libère de nouveau la place.

Dans **Réglages → Bibliothèque** (Settings → Library) de l’app, vous voyez ce qui est téléchargé et pouvez déplacer le dossier sur un autre disque (ce doit être un disque APFS local et chiffré).

## Ce que fait aussi l’app

- **Parcourir et rechercher** hors connexion : l’app garde un index de la bibliothèque.
- **Téléverser :** faites glisser des fichiers ou des dossiers sur la fenêtre, ou choisissez **Téléverser** (Upload, ⌘U).
- **Glisser vers l’extérieur :** faites glisser des fichiers dans le Finder ou Final Cut Pro.
- Les **dossiers intelligents** et les **zones de dépôt** apparaissent dans la barre latérale ; faites glisser des fichiers sur une zone de dépôt pour les y envoyer.
- **Supprimés récemment** (Recently Deleted) est la corbeille de la bibliothèque.
- **Se connecter dans le Finder** (Connect in Finder ; propriétaires et administrateurs, dans **Réglages → Dossiers du serveur**, Settings → Server Folders) monte un dossier de [dépôt par le réseau](/help/network-drops) en créant tout seul un [mot de passe d’app](/help/app-passwords) pour ce Mac.
- **Dossiers surveillés sur ce Mac** (Watched folders on this Mac ; propriétaires et administrateurs) : les fichiers placés dans un dossier du Mac sont téléversés, puis retirés de ce dossier.

L’app garde la bibliothèque à jour en arrière-plan, même lorsque sa fenêtre est fermée.

## Appareils

**Appareils** (en bas de la barre latérale de l’app web, et dans les Réglages de l’app Mac) liste les Mac connectés à votre compte. **Révoquer** en déconnecte un, par exemple un Mac que vous n’utilisez plus.

Changer de mot de passe déconnecte tous les Mac. Le Mac sur lequel vous le changez se reconnecte tout seul ; sur les autres, reconnectez-vous.
