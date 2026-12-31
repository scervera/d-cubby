Yon sovgad se yon kopi tout sa D-cubby bezwen pou retounen apre yon disk kase oswa yon sèvè pèdi. Administratè a konfigire sovgad yo sou sèvè a, epi apre sa pwopriyetè ak administratè pwograme yo epi swiv yo nan **Paramèt → Sovgad**.

## Sa ki nan yon sovgad

- **Baz done a:** detay chak fichye, etikèt, dosye entelijan, itilizatè, gwoup ak paramèt yo fè nan aplikasyon an.
- **Fichye ki estoke yo:** orijinal tout sa ki nan bibliyotèk la.
- **Paramèt sèvè a** (modpas, kle, lisans lan ak otorite sètifikasyon an), **chifre** ak fraz sekrè sovgad la.

Yo kenbe sovgad yo nan yon dosye sou sèvè a, de preferans sou yon dezyèm disk, yon disk USB oswa yon pataj rezo (NAS), pou yon sèl disk ki kase pa pran tou de. Apre premye sovgad la, chak sovgad kopye sèlman nouvo fichye yo, kidonk sovgad pita yo rapid.

## Konfigire sovgad (sou sèvè a)

```
dcubby backup setup
```

Sa mande dosye sovgad la ak **fraz sekrè sovgad la**. Apre sa, pou kenbe yon kopi yon lòt kote tou (yon bucket ki konpatib ak S3 tankou AWS S3, Cloudflare R2, Backblaze B2 oswa Wasabi):

```
dcubby backup offsite
```

Yon sovgad sou sèvè a pa siviv yon dife, yon inondasyon oswa yon vòl; kopi deyò a siviv yo.

## Fraz sekrè sovgad la

Yo chifre paramèt ki nan chak sovgad ak fraz sekrè yo chwazi lè yo konfigire sovgad la. **Kenbe l an sekirite, lwen sèvè a**, nan yon jeran modpas oswa sou papye. Si li pèdi, pèsonn pa ka louvri paramèt ki nan sovgad ou yo, epi pa gen reyinisyalizasyon. Bibliyotèk la li menm (baz done ak fichye) ta ka toujou retabli, men yo ta dwe konfigire paramèt sèvè a ankò.

Baz done a ak fichye ki nan yon sovgad pa chifre, kidonk kenbe dosye sovgad la ak bucket la prive.

## Orè ak istwa (nan aplikasyon an)

Sou **Paramèt → Sovgad**:

- **Fè sovgad kounye a** kòmanse yon sovgad.
- **Orè:** fè sovgad otomatikman yon fwa pa jou a yon lè ou chwazi, epi chwazi konbyen sovgad pou kenbe. Yo retire pi ansyen yo apre chak sovgad, nan dosye a ak deyò.
- **Eta** montre dènye sovgad la ak pwochen an ak kopi deyò a.
- **Istwa** montre sovgad resan yo, menm sa ki echwe yo, ak sa chak youn kopye. Yon fichye ki pa koresponn ak sòm kontwòl li make la.

## Retabli

Yo retabli sou sèvè a, ki mande konfimasyon anvan l chanje anyen:

- `dcubby backup list` montre lis sovgad yo (`--offsite` pou sa ki nan bucket la).
- `dcubby restore` remete pi resan an, oswa `dcubby restore BACKUP` yon sovgad espesifik. Ajoute `--offsite` pou telechaje l nan bucket la anvan.
- Sou yon nouvo sèvè, ajoute `--with-settings` pou retabli paramèt sèvè a tou; li mande fraz sekrè sovgad la.
- Pou deplase bibliyotèk la nan yon lòt depo (soti nan disk sèvè a pou ale nan yon bucket, tounen, oswa nan yon lòt bucket oswa founisè), konfigire nouvo depo a anvan, epi ajoute `--migrate-storage`. Fichye yo kopye la a soti nan sovgad la; ansyen depo a pa vide.
