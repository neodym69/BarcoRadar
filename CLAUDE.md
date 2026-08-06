# BarcodisApp — Barcodis Radar

App Android interne (WebView) pour la génération de leads commerciaux par les équipes Barcodis / E-Dentic / Up-Trace / Lorge.

## Emplacement canonique du projet

**Depuis le 2026-08-06, la source de vérité est GitHub** : `neodym69/BarcoRadar` (branche `main`, branche de travail `claude/barcodis-radar-app-i0vuey`). C'est le seul endroit où toutes les modifications convergent.

Le clone de travail sur le poste est **`E:\Android\BarcoRadar`** — `E:\Android` est le répertoire dédié aux applications, sur disque local. C'est de là que se font les builds.

**Ne pas cloner dans `G:\My Drive\...`** : le projet y a vécu jusqu'ici et Google Drive y a causé trois problèmes distincts (voir `app/build.gradle:39-51` — `desktop.ini` recréés en boucle dans `app/build/` et dans `src/`, cassant `mergeDebugAssets`). Un dossier `.git` synchronisé par Drive expose aux mêmes corruptions, sur des fichiers autrement plus critiques. GitHub remplace désormais le rôle de sauvegarde que jouait Drive.

Emplacements historiques, à ne plus utiliser (⚠️ les deux portent le nom `BarcodisApp`, d'où le nom distinct `BarcoRadar` pour le clone actif) :
- `G:\My Drive\Apps\BarcodisRadar_Android_Gradle9\BarcodisApp` — source de vérité jusqu'au 2026-08-06, conservée comme archive. Code V4, en retard du filtre `NN`.
- `E:\Android\BarcodisRadar_Android_Gradle9\BarcodisApp` — abandonné depuis la migration vers Drive ; le code y est en retard d'un pivot majeur (voir Historique). Voisin immédiat du clone actif : ne pas confondre.

## Déploiement

`deploy.ps1` à la racine enchaîne : `git pull` → `gradlew assembleDebug` → **vérification** que l'`index.html` embarqué dans l'APK correspond bien au fichier source (SHA256) → `adb install`. Options : `-Force`, `-NoInstall`, `-SkipPull`, `-ProjectDir`.

La vérification n'est pas décorative : `BUILD SUCCESSFUL` a déjà menti une fois sans repackager l'APK à cause du cache de configuration Gradle. Le script s'arrête et renvoie vers `-Force` si les empreintes divergent.

## ⚠️ Piège de build — l'APK n'est PAS dans `app/build/`

Google Drive recréait des `desktop.ini` en boucle dans `app/build/` et cassait `mergeDebugAssets`. Correctif appliqué : le dossier de build est redirigé hors de Google Drive (`app/build.gradle:45`) :

```groovy
layout.buildDirectory = file("${System.getProperty('user.home')}/AppData/Local/BarcodisApp/build")
```

→ **L'APK réel est ici** : `C:\Users\Jojo\AppData\Local\BarcodisApp\build\outputs\apk\debug\app-debug.apk`
Le dossier `app\build\` resté sur `G:\` contient des résidus périmés d'avant ce correctif — ne jamais se fier à son contenu ou ses timestamps.

## Build

```powershell
cd "G:\My Drive\Apps\BarcodisRadar_Android_Gradle9\BarcodisApp"
.\gradlew.bat assembleDebug
```

Si le message final est `BUILD SUCCESSFUL` mais que l'APK ne semble pas contenir les derniers changements (déjà arrivé), le cache de configuration Gradle peut donner un faux positif sans repackager l'APK. Forcer :

```powershell
.\gradlew.bat assembleDebug --rerun-tasks --no-configuration-cache
```

Et vérifier le contenu réel plutôt que le message de sortie : extraire `assets/index.html` du zip APK et y chercher la modification attendue.

## Stack

Java · Android SDK 36 (minSdk 24, target 36) · Gradle 9.5.1 · AGP 8.10 · WebView chargeant `app/src/main/assets/index.html` (~1000 lignes JS/HTML/CSS, aucun framework).
`MainActivity.java` : bridge natif minimal — `sendEmailWithBody`, `importContact`, `callPhone`, `getDeviceInfo`. Pas de bridge `httpRequest` (l'ancien enrichissement Hunter/Dropcontact/Kaspr basé dessus a été abandonné, voir Historique).

## Architecture (depuis le pivot V4, 2026-07-06)

3 modes dans `index.html`, tous en `fetch()` direct depuis le JS (APIs publiques, pas de clé, CORS ouvert) :

1. **Département** (`runDeptSearch`) — API Recherche d'entreprises (INSEE/data.gouv.fr). Filtre secteur ou taille obligatoire (sinon trop de résultats). Pagination exhaustive jusqu'à 1000 résultats / 40 pages.
2. **Autour de moi** (`runGeoSearch`) — géolocalisation navigateur + rayon 10/25/50 km (Haversine), même source de données.
3. **Marchés publics** (`runBoampSearch` / BOAMP) — appels d'offres publics data.gouv.fr, mots-clés par secteur (`BOAMP_KW`).

Données réelles uniquement, aucun signal "IA" inventé : raison sociale, SIREN, adresse, NAF→secteur, tranche d'effectif INSEE, dirigeants/établissement local via `matching_etablissements`. Un bouton manuel **« 📊 Vérifier le CA réel »** (`enrichOneSiren`) appelle Pappers (`api.pappers.fr`) à la demande, par SIREN, avec cache localStorage 30 jours (`pappers_v1`) — volontairement **pas d'auto-enrichissement en masse** : un incident a montré qu'une recherche à 388 résultats aurait épuisé le quota gratuit Pappers en un seul scan.

⚠️ **Clé Pappers en clair dans le JS** (`index.html` ~L375, `PAPPERS_KEY`) → techniquement extractible de l'APK (c'est un zip). Acceptable pour un usage interne restreint aux commerciaux Barcodis ; à revoir si l'APK doit un jour être diffusé plus largement.

## Actualités d'un compte (fiche entreprise)

Deux boutons, de natures différentes :

- **« 📰 Annonces légales (BODACC) »** (`fetchBodacc`) — `bodacc-datadila.opendatasoft.com`, dataset `annonces-commerciales`, **même portail DILA que le BOAMP** donc ni clé ni souci de CORS. Filtre `where=registre like "<siren>"` : le SIREN vit dans `registre`, champ multivalué contenant la forme brute et la forme espacée. Cache localStorage 7 jours (`bodacc_v1`), rendu depuis le cache par `bodaccBlockHTML()` pour survivre aux changements d'onglet.
  Le détail de l'annonce est dans un champ **JSON sérialisé** dont le nom dépend du type d'avis (`depot`, `jugement`, `modificationsgenerales`, `acte`, `radiationaurcs`, `divers`) — `bodaccDetail()` les parcourt et privilégie `typeDepot`/`nature` sur `descriptif`, ce dernier étant du juridique verbeux. Un `jugement` non nul signale une **procédure collective** : la ligne passe en rouge (`bodacc-alert`), c'est le signal à ne pas manquer avant d'engager une affaire.
- **« 📰 Actualités presse »** — simple lien Google News sur la raison sociale, ouvert dans le navigateur externe par `shouldOverrideUrlLoading`. Aucun `fetch`, donc rien à maintenir.

⚠️ `esc()` échappe le texte des annonces avant injection : c'est du texte libre venant d'une API externe. C'est le seul endroit du fichier qui échappe — les autres interpolations portent sur des données INSEE structurées.

## Tranches d'effectif INSEE (référence transversale)

Le code `tranche_effectif_salarie` de l'INSEE est réutilisé indépendamment dans plusieurs constantes du fichier : `TRANCHES` (libellés affichés), `TRANCHE_REVENUE` (CA estimé), `LARGE_TRANCHES`/`isLargeCompany()`, `EXCLUDED_TINY`/`isUnwanted()` (exclut les <20 sal.), `UNKNOWN_TRANCHES`/`isUnwanted()` (exclut l'effectif inconnu), et `SIZE_TRANCHE_SETS`/`applySizeFilter()` (filtre PME précis). Table de référence :

| Code | Effectif | Code | Effectif |
|------|----------|------|----------|
| 00–03 | 0–9 sal. | 32 | 250–499 |
| 11 | 10–19 | 41 | 500–999 |
| 12 | 20–49 | 42 | 1 000–1 999 |
| 21 | 50–99 | 51 | 2 000–4 999 |
| 22 | 100–199 | 52 | 5 000–9 999 |
| 31 | 200–249 | 53 | 10 000+ |

**Provenance et fraîcheur** : `tranche_effectif_salarie` vient de l'INSEE (SIRENE), alimenté par les déclarations sociales. C'est une tranche, jamais un effectif exact, et la donnée est **en retard de 2 à 3 ans** (relevé 2023 en août 2026). L'API expose l'année de référence dans `annee_tranche_effectif_salarie` — **souvent `null`** — affichée entre parenthèses à côté de l'effectif quand elle existe (`trancheAnnee`, validée par `/^\d{4}$/`).

**Deux effectifs distincts sont affichés** : `r.tranche_effectif_salarie` (racine) = l'**unité légale**, et `display.tranche_effectif_salarie` = l'**établissement** montré (le site local quand le siège est hors département, le siège sinon). Les objets de `matching_etablissements[]` portent bien leur propre tranche — vérifié sur Barcodis : 9 établissements allant de 2 salariés à 22, certains en `NN`.

L'ambiguïté était réelle : l'adresse et le NAF viennent de `display` alors que l'effectif venait de la racine, donc un site de 15 personnes rattaché à un groupe national affichait l'effectif du groupe à côté de l'adresse locale. Depuis le 2026-08-06 la carte montre « Effectif entreprise » **et** « Dont ce site » (`trancheSite`) quand les deux diffèrent — le groupe qualifie le compte, le site dit ce que le commercial trouvera sur place. La ligne site est omise si l'établissement est `NN` ou si les deux valeurs sont identiques (mono-site).

⚠️ **Le filtrage porte toujours sur l'unité légale** (`isUnwanted`, `applySizeFilter`, paramètre API) : c'est volontaire, on qualifie le compte et non le site. Un grand groupe reste donc remonté même si son établissement local est minuscule.

Le **CA estimé** n'est pas une donnée mais un calcul de l'app (`TRANCHE_REVENUE`), dérivé de la seule tranche d'effectif. Seul le bouton Pappers renvoie un CA réel.

Hors de cette table, l'INSEE renvoie aussi **`NN`** (unité non employeuse) et parfois rien du tout : dans les deux cas l'effectif est inconnu et le seuil « ≥ 20 sal. » invérifiable. `UNKNOWN_TRANCHES = new Set(['NN',''])` les exclut dans `isUnwanted()`, au même titre que les micro-structures. La comparaison est faite en majuscules (`toUpperCase()`) pour ne pas dépendre de la casse renvoyée par l'API. Les rares lignes qui remontent quand même (recherche par nom, qui court-circuite `isUnwanted`) s'affichent « N/R » et non le code brut `NN`.

## Filtres taille (`selSizeDept` / `selSizeGeo`)

- `all` → « ≥ 20 sal. » : les <20 sal. et les effectifs inconnus (`NN`, vide) sont déjà exclus par `isUnwanted()` (`EXCLUDED_TINY`, `UNKNOWN_TRANCHES`) ; la tranche 12 (20-49 sal.) reste togglable séparément (`showTranche12`, persisté en localStorage).
- `pme_50` (50–99), `pme_100` (100–249) → filtre **client-side** (`applySizeFilter`) : l'API Recherche d'entreprises ne sait filtrer que sur `categorie_entreprise` (PME/ETI/GE), pas sur des sous-tranches.
- `ETI`, `GE` → filtre **API direct** (`categorie_entreprise`).
- `eti_ge` (250+) → filtre **client-side**, combine les deux catégories API en une seule option UI.

**Depuis le 2026-08-06, les tranches sont poussées côté API** (`apiTranchesFor()` → paramètre `tranche_effectif_salarie`, `fetchAnnuaire`). Motif : le plafond de 1000 résultats était consommé par des micro-structures et des `NN` ensuite jetées côté client, si bien que des entreprises valables au-delà du rang 1000 n'étaient jamais chargées. Mesure sur dept 69 / section C : **10 000 → 1 081 résultats**.

`API_TRANCHES` doit rester aligné sur `SIZE_TRANCHE_SETS` : si l'API renvoyait des tranches que `applySizeFilter` rejette, elles seraient chargées pour rien. Les filtres client-side restent en place et **font foi** — le paramètre API est une optimisation du volume, pas la garantie d'exactitude. La recherche par nom n'envoie aucun filtre de tranche, au même titre qu'elle court-circuite `isUnwanted` et `applySizeFilter`.

Effet de bord positif : le compteur d'estimation (`fetchPreviewCount`, nommé `estimateCount` dans les anciennes notes) passant par `fetchAnnuaire`, il reflète désormais le filtre de taille. Il reste optimiste sur le filtre secteur fin (affinage NAF client-side pour `agro`/`aero_defense`). `toggleTranche12()` relance le comptage, le toggle entrant maintenant dans la requête.

## Historique / pivots majeurs

- **v1.x – v1.5 (juin 2026, ancien projet `E:\...`)** : enrichissement Hunter (découverte contacts par société) + Dropcontact (email) + Kaspr (clé stockée, usage manuel). Nécessitait un bridge natif `httpRequest` dans `MainActivity` pour contourner le CORS avec authentification.
- **Pivot V4 (2026-07-06, projet actuel `G:\...`)** : refonte complète — retrait des « signaux d'achat » simulés et de tout l'enrichissement Hunter/Dropcontact/Kaspr, intégration BOAMP, recherche département/géoloc paginée exhaustive, cycle de vie favoris ⭐ / masqués 🚫, exclusion des structures indésirables (associations, mairies, NAF administration publique, micro-structures), CA estimé affiné par tranche d'effectif, intégration Pappers en mode manuel uniquement, correctif du dossier de build hors Google Drive.

## Point de situation — 2026-08-06

**Dernière tâche** : exclusion des sociétés à effectif inconnu (l'app affichait `NN` dans le champ Effectif).

- Le projet est passé sous GitHub (`neodym69/BarcoRadar`), qui devient la source de vérité — voir « Emplacement canonique ». Git installé sur le poste le 06/08 : le flux est désormais `git pull` puis build, via `deploy.ps1`. Clone de travail dans `E:\Android\BarcoRadar`, aux côtés des autres applications.
- `UNKNOWN_TRANCHES` ajouté et branché dans `isUnwanted()` : les lignes `NN` et sans tranche sont écartées comme les <20 sal. Libellé « N/R » au lieu du code brut pour les cas résiduels (recherche par nom).
- Logique vérifiée hors ligne (12 cas : `NN`, `nn`, `null`, champ absent, tranches 00/11/12 exclues, 21/22/32/53 conservées) + contrôle de syntaxe du JS complet. **L'API data.gouv.fr est inaccessible depuis l'environnement Claude Code web** (bloquée par la politique réseau) → aucune validation contre des données réelles possible côté agent.
- **Validé sur mobile le 06/08** : les `NN` étaient nombreux mais sans intérêt commercial pour cette activité, et les résultats restants sont cohérents. La baisse de volume est donc acceptable — **pas besoin du toggle** envisagé en repli (sur le modèle de `showTranche12`). Exclusion permanente confirmée.
- Chaîne de déploiement `E:\Android\BarcoRadar` + `deploy.ps1` éprouvée de bout en bout (pull, génération de `local.properties`, build, vérification SHA256, `adb install`).
- **Tranches poussées côté API** dans la foulée (voir « Filtres taille ») : le filtrage client-side arrivait après le plafond de 1000, donc les `NN` — nombreux — évinçaient des entreprises valables jamais chargées. Paramètre `tranche_effectif_salarie` confirmé par l'utilisateur sur l'API réelle : 10 000 → 1 081 sur dept 69 / section C.
- `fetchAllPages` : une page en échec réseau était remplacée par un tableau vide en silence (25 entreprises perdues sans trace). Les échecs sont désormais comptés (`failedPages`) et signalés dans le bandeau de résultats.
- **Validé sur mobile le 06/08** : les recherches auparavant tronquées remontent nettement plus de leads pertinents. Le passage du filtre de tranches côté API est confirmé en conditions réelles.
- Aucun bug connu non résolu à cette date.

## Point de situation — 2026-07-08

**Tâche précédente** : filtre « grosses PME » par tranches précises (le filtre générique PME/ETI/GE remontait des milliers de résultats pour la catégorie PME, cap API à 1000 atteint).

- Session du 06/07 interrompue par une limite de crédit **en plein milieu** de l'implémentation : 4 edits déjà appliqués (options UI `selSizeDept`/`selSizeGeo`, `fetchAnnuaire` restreint à ETI/GE côté API, fonction `applySizeFilter` + `SIZE_TRANCHE_SETS` ajoutée) mais **jamais appelée** dans les pipelines de recherche.
- Repris et terminé le 08/07 : `applySizeFilter` est maintenant câblé dans `runDeptSearch` et `runGeoSearch`, juste après `applySectorFilter`.
- Build vérifié par extraction du contenu réel de l'APK (pas juste le message `BUILD SUCCESSFUL`, qui avait menti une fois à cause du cache de configuration Gradle) — le changement est bien présent dans `C:\Users\Jojo\AppData\Local\BarcodisApp\build\outputs\apk\debug\app-debug.apk`.
- **Reste à faire** : test manuel sur mobile par l'utilisateur pour confirmer que les tranches `pme_50` / `pme_100` / `eti_ge` remontent bien les résultats attendus en conditions réelles.
- Aucun autre bug connu non résolu signalé à cette date.
