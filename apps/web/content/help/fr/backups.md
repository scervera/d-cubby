Une sauvegarde est une copie de tout ce dont D-cubby a besoin pour redémarrer après la panne d’un disque ou la perte d’un serveur. Les sauvegardes sont configurées sur le serveur par son administrateur, puis planifiées et suivies depuis **Paramètres → Sauvegardes** par les propriétaires et les administrateurs.

## Ce que contient une sauvegarde

- **La base de données :** les informations de chaque fichier, les étiquettes, les dossiers intelligents, les utilisateurs, les groupes et les réglages faits dans l’app.
- **Les fichiers stockés :** les originaux de tout ce qui est dans la bibliothèque.
- **Les réglages du serveur** (mots de passe, clés, licence et autorité de certification), **chiffrés** avec la phrase secrète de sauvegarde.

Les sauvegardes sont conservées dans un dossier du serveur, idéalement sur un deuxième disque, une clé USB ou un partage réseau (NAS), pour qu’un seul disque défaillant n’emporte pas les deux. Après la première sauvegarde, chacune ne copie que les nouveaux fichiers : les suivantes sont donc rapides.

## Configurer les sauvegardes (sur le serveur)

```
dcubby backup setup
```

Cette commande demande le dossier de sauvegarde et la **phrase secrète de sauvegarde**. Ensuite, pour conserver aussi une copie ailleurs (un bucket compatible S3 comme AWS S3, Cloudflare R2, Backblaze B2 ou Wasabi) :

```
dcubby backup offsite
```

Une sauvegarde sur le serveur ne survit ni à un incendie, ni à une inondation, ni à un vol ; la copie externe, si.

## La phrase secrète de sauvegarde

Les réglages de chaque sauvegarde sont chiffrés avec la phrase secrète choisie lors de la configuration. **Conservez-la en lieu sûr, loin du serveur**, dans un gestionnaire de mots de passe ou sur papier. Si elle est perdue, personne ne peut ouvrir les réglages de vos sauvegardes, et il n’existe aucun moyen de la réinitialiser. La bibliothèque elle-même (base de données et fichiers) pourrait toujours être restaurée, mais il faudrait reconfigurer les réglages du serveur.

La base de données et les fichiers d’une sauvegarde ne sont pas chiffrés : gardez donc le dossier de sauvegarde et le bucket privés.

## Planning et historique (dans l’app)

Dans **Paramètres → Sauvegardes** :

- **Sauvegarder maintenant** lance une sauvegarde.
- **Planning :** sauvegardez automatiquement une fois par jour à l’heure de votre choix, et choisissez combien de sauvegardes conserver. Les plus anciennes sont supprimées après chaque sauvegarde, dans le dossier et à l’extérieur.
- **État** indique la dernière et la prochaine sauvegarde, ainsi que la copie externe.
- **Historique** liste les sauvegardes récentes, y compris celles qui ont échoué, avec ce que chacune a copié. Un fichier qui ne correspond plus à sa somme de contrôle y est signalé.

## Restaurer

La restauration se fait sur le serveur, qui demande confirmation avant de modifier quoi que ce soit :

- `dcubby backup list` liste les sauvegardes (`--offsite` pour celles du bucket).
- `dcubby restore` remet la plus récente, ou `dcubby restore BACKUP` une sauvegarde précise. Ajoutez `--offsite` pour la télécharger d’abord depuis le bucket.
- Sur un nouveau serveur, ajoutez `--with-settings` pour restaurer aussi les réglages du serveur ; la phrase secrète de sauvegarde est alors demandée.
- Pour déplacer la bibliothèque vers un autre stockage (du disque du serveur vers un bucket, en sens inverse, ou vers un autre bucket ou fournisseur), configurez d'abord le nouveau stockage, puis ajoutez `--migrate-storage`. Les fichiers y sont copiés depuis la sauvegarde ; l'ancien stockage n'est pas vidé.
