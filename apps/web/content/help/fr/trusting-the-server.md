Cela ne concerne que les cas où D-cubby fonctionne sur un réseau privé sans nom de domaine (une adresse comme `https://dcubby.local` ou `https://10.0.0.5`). Les serveurs avec un nom de domaine public utilisent un certificat auquel tous les ordinateurs font déjà confiance : il n’y a rien à faire.

## Pourquoi c’est nécessaire

D-cubby chiffre chaque connexion avec HTTPS. Sur Internet, une autorité de certification publique garantit le certificat d’un site. Un serveur sur votre propre réseau n’a pas de nom public pour qu’elle puisse le garantir ; D-cubby utilise donc sa **propre autorité de certification** et crée ses certificats avec elle.

Vos ordinateurs ne connaissent pas encore cette autorité. Tant que chacun ne lui fait pas confiance, les navigateurs affichent un avertissement, et le Finder, l’Explorateur de fichiers Windows et l’app Mac refusent de se connecter. Vous lui faites confiance **une seule fois par ordinateur, téléphone ou tablette**. Cela continue de fonctionner après les mises à jour et les redémarrages, et quand l’adresse IP du serveur change, car D-cubby conserve la même autorité.

## Lui faire confiance sur un ordinateur

1. Sur cet ordinateur, ouvrez la page de confiance du serveur : `http://` suivi de l’adresse du serveur et de `/trust`, par exemple `http://dcubby.local/trust`. (Si vous êtes connecté ici, [voici la page de confiance](/trust).)
2. Cliquez sur **Télécharger le certificat**.
3. **Vérifiez l’empreinte.** La page affiche l’empreinte SHA-256 du certificat. Avant de lui faire confiance, comparez-la à celle que votre administrateur obtient sur le serveur avec `dcubby ca-cert`. Si elles diffèrent, ne l’installez pas : quelque chose d’autre sur le réseau se fait peut-être passer pour le serveur.
4. Installez-le :
   - **Mac :** ouvrez le fichier téléchargé `dcubby-ca.crt` ; Trousseaux d’accès l’ajoute (choisissez **Système** s’il le demande). Double-cliquez sur **Caddy Local Authority**, ouvrez **Se fier**, réglez **Lors de l’utilisation de ce certificat** sur **Toujours approuver**, puis fermez la fenêtre et saisissez votre mot de passe.
   - **Windows :** ouvrez `dcubby-ca.crt`, choisissez **Installer le certificat**, puis **Ordinateur local**, puis **Placer tous les certificats dans le magasin suivant**, choisissez **Autorités de certification racines de confiance**, et terminez.
   - **iPhone et iPad :** ouvrez la page de confiance dans Safari et téléchargez le certificat, puis autorisez le profil. Dans **Réglages**, ouvrez **Profil téléchargé** et installez-le. Allez ensuite dans **Réglages → Général → Informations → Réglages des certificats** et activez-le.
5. Ouvrez D-cubby avec `https://` et son adresse. Redémarrez le navigateur s’il affiche encore un avertissement.

L’[app Mac](/help/mac-app) peut le faire pour vous : lorsqu’elle ne parvient pas à se connecter à cause du certificat, elle propose **Faire confiance à ce serveur…** (Trust This Server…), affiche l’empreinte à comparer et demande le mot de passe de votre Mac.

## Utiliser la bonne adresse

Le certificat est créé pour l’adresse choisie lors de l’installation de D-cubby, comme `dcubby.local`. Utilisez exactement cette adresse dans les navigateurs, le Finder, Windows et l’app Mac. Un autre nom ou une autre adresse IP ne correspondra pas, et vous obtiendrez un avertissement de certificat même sur un ordinateur qui fait confiance à l’autorité.

## Pour les administrateurs

- `dcubby ca-cert` sur le serveur enregistre le certificat dans un fichier et affiche son empreinte.
- `dcubby reconfigure` change l’adresse. L’ancienne adresse reste sur le certificat : les ordinateurs qui l’utilisent continuent de fonctionner, et ceux qui font déjà confiance à l’autorité n’ont pas besoin de le refaire.
- Les sauvegardes incluent l’autorité de certification (dans leurs réglages chiffrés) : un serveur restauré avec ses réglages conserve donc la même.
