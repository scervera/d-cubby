Un dossier surveillé est un dossier du serveur que D-cubby consulte selon un planning. Les nouveaux fichiers qui y sont placés sont importés automatiquement dans la bibliothèque, avec les étiquettes que vous choisissez. Il sert aux fichiers qui arrivent sur le serveur lui-même : le dossier de sortie d’un scanner, un dossier de téléversement d’appareil photo, un dossier partagé sur un lecteur réseau (NAS), ou une clé USB.

Les dossiers surveillés sont gérés par les propriétaires et les administrateurs, sous **Paramètres → Dossiers surveillés**.

## 1. Rattacher le dossier sur le serveur

D-cubby s’exécute dans des conteneurs et ne voit que les dossiers que vous lui rattachez. Sur le serveur, exécutez :

```
dcubby watchers
```

Choisissez ou créez un dossier. Il est partagé avec D-cubby en lecture seule, sous un nom court, et apparaît dans D-cubby sous `/watched`, par exemple `/watched/inbox`.

Astuce : rattachez une fois un dossier parent. Les sous-dossiers que vous y créez ensuite apparaissent aussitôt dans D-cubby, sans relancer `dcubby watchers`.

## 2. L’ajouter dans D-cubby

1. Ouvrez **Paramètres → Dossiers surveillés** et cliquez sur **Ajouter un dossier**.
2. Sous **Dossier**, choisissez le dossier rattaché ou l’un de ses sous-dossiers.
3. Choisissez la fréquence d’analyse (**Analyser toutes les**), la **Taille max. de fichier** et les **Tags des fichiers importés** (séparés par des virgules).
4. Laissez **Active** activé, puis cliquez sur **Ajouter le dossier**.

## 3. Y placer des fichiers

Chaque analyse importe les nouveaux fichiers. Les originaux restent où ils sont ; D-cubby se souvient de ce qu’il a importé, donc rien n’est importé deux fois. Les fichiers encore en cours d’écriture sont laissés pour l’analyse suivante.

Chaque dossier indique quand il a été analysé pour la dernière fois et quand il le sera de nouveau, combien de fichiers il a importés, et les éventuelles erreurs. Utilisez :

- **Analyser maintenant** pour importer tout de suite.
- **Historique des analyses** pour voir ce que chaque analyse a trouvé et importé.
- **Notifications** pour les problèmes, comme un fichier qui n’a pas pu être importé.
- **Suspendre la surveillance** pour arrêter l’analyse un moment, et **Retirer le dossier** pour l’arrêter définitivement. Retirer un dossier ne supprime pas les fichiers déjà importés.

Si un dossier affiche **Dossier illisible**, D-cubby ne peut pas atteindre le chemin : vérifiez que le disque ou le partage réseau est monté sur le serveur et que le dossier existe toujours.

## Laisser des personnes y déposer des fichiers

Modifiez le dossier et cochez **Autoriser le dépôt par le réseau**. Les personnes peuvent alors y copier des fichiers depuis le Finder, l’Explorateur de fichiers Windows ou Cyberduck, en se connectant avec un [mot de passe d’app](/help/app-passwords). Les fichiers déposés sont importés au nom de la personne qui les a déposés, puis retirés du dossier de dépôt. Voir [Dépôt par le réseau](/help/network-drops).
