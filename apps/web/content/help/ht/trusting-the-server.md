Sa aplike sèlman lè D-cubby mache sou yon rezo prive san non domèn (yon adrès tankou `https://dcubby.local` oswa `https://10.0.0.5`). Sèvè ki gen yon non domèn piblik sèvi ak yon sètifika tout òdinatè deja fè konfyans, epi pa gen anyen pou fè.

## Poukisa sa nesesè

D-cubby chifre chak koneksyon ak HTTPS. Sou entènèt, yon otorite sètifikasyon piblik garanti sètifika yon sit. Yon sèvè sou pwòp rezo ou pa gen non piblik pou yon otorite garanti, kidonk D-cubby kreye **pwòp otorite sètifikasyon li** epi li fè sètifika li yo avè l.

Òdinatè ou yo poko konnen otorite sa a. Toutotan chak youn pa fè l konfyans, navigatè yo montre yon avètisman, epi Finder, Windows File Explorer ak aplikasyon Mac la refize konekte. Ou fè l konfyans **yon sèl fwa pou chak òdinatè, telefòn oswa tablèt**. Li kontinye mache apre mizajou ak apre redemaraj, e menm lè adrès IP sèvè a chanje, paske D-cubby kenbe menm otorite a.

## Fè l konfyans sou yon òdinatè

1. Sou òdinatè sa a, louvri paj konfyans sèvè a: `http://` suiv pa adrès sèvè a ak `/trust`, pa egzanp `http://dcubby.local/trust`. (Si ou konekte isit la, [sa a se paj konfyans lan](/trust).)
2. Klike sou **Telechaje sètifika a**.
3. **Verifye anprent la.** Paj la montre anprent SHA-256 sètifika a. Anvan ou fè l konfyans, konpare l ak sa administratè w la wè sou sèvè a ak `dcubby ca-cert`. Si yo diferan, pa enstale l: yon lòt bagay sou rezo a ka ap pran fòm sèvè a.
4. Enstale l:
   - **Mac:** louvri `dcubby-ca.crt` ou telechaje a; Keychain Access (*Trousseau d'accès*) ajoute l (chwazi **System** (*Système*) si li mande). Klike de fwa sou **Caddy Local Authority**, louvri **Trust** (*Approbation*), mete **When using this certificate** (*Lors de l'utilisation de ce certificat*) sou **Always Trust** (*Toujours approuver*), epi fèmen fenèt la epi antre modpas ou.
   - **Windows:** louvri `dcubby-ca.crt`, chwazi **Install Certificate** (*Installer le certificat*), apre sa **Local Machine** (*Ordinateur local*), apre sa **Place all certificates in the following store** (*Placer tous les certificats dans le magasin suivant*), chwazi **Trusted Root Certification Authorities** (*Autorités de certification racines de confiance*), epi fini.
   - **iPhone ak iPad:** louvri paj konfyans lan nan Safari epi telechaje sètifika a, apre sa pèmèt pwofil la. Nan **Settings** (*Réglages*), louvri **Profile Downloaded** (*Profil téléchargé*) epi enstale l. Apre sa ale nan **Settings → General → About → Certificate Trust Settings** (*Réglages → Général → Informations → Réglages de confiance du certificat*) epi aktive l.
5. Louvri D-cubby ak `https://` ak adrès li. Relanse navigatè a si li toujou bay avètisman.

[Aplikasyon Mac la](/help/mac-app) ka fè sa pou ou: lè li pa ka konekte akoz sètifika a, li ofri **Trust This Server…**, montre anprent lan pou konpare, epi mande modpas Mac ou.

## Sèvi ak bon adrès la

Yo fè sètifika a pou adrès yo te chwazi lè yo te enstale D-cubby, tankou `dcubby.local`. Sèvi ak egzakteman adrès sa a nan navigatè yo, Finder, Windows ak aplikasyon Mac la. Yon lòt non oswa yon lòt adrès IP pa koresponn, epi w ap jwenn yon avètisman sètifika menm sou yon òdinatè ki fè otorite a konfyans.

## Pou administratè

- `dcubby ca-cert` sou sèvè a anrejistre sètifika a nan yon fichye epi montre anprent li.
- `dcubby reconfigure` chanje adrès la. Ansyen adrès la rete sou sètifika a, kidonk òdinatè k ap itilize l kontinye mache, epi òdinatè ki deja fè otorite a konfyans pa bezwen fè l ankò.
- Sovgad yo gen otorite sètifikasyon an (nan paramèt chifre yo), kidonk yon sèvè yo retabli ak paramèt li kenbe menm otorite a.
