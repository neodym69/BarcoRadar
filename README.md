# Barcodis Radar — Application Android

Application mobile de détection de leads chauds pour les équipes commerciales Barcodis.
Couvre les secteurs industrie, agroalimentaire et logistique en régions AURA et PACA.

## Versions

| Composant              | Version       |
|------------------------|---------------|
| Barcodis Radar App     | 1.1.0         |
| Gradle Wrapper         | 9.5.1         |
| Android Gradle Plugin  | 8.10.0        |
| compileSdk / targetSdk | 36 (Android 16)|
| minSdk                 | 24 (Android 7) |
| Java                   | 17            |

---

## Nouveautés V1.1

- **Couverture Nationale** : Toutes les régions de France ajoutées.
- **Secteurs étendus** : Retail, Défense, Aéronautique, Banque & Assurance.
- **Catalogue Barcodis complet** : Intégration des offres TTO, OpenFleet (POD), UpTrace (Ariane).
- **Synergies filiales** : Mise en avant de E-Denti et Lorge Imprimeur.
- **Enrichissement Leads** : Coordonnées directes (téléphone, email) et structure de mail entreprise.
- **Actions Natives** : Appels téléphoniques et envois d'emails intégrés via bridge Android.

---

## Structure du projet

```
BarcodisApp/
├── gradle/wrapper/
├── app/
    ├── build.gradle
    └── src/main/
        ├── assets/index.html     ← Application web (V1.1 : France Entière)
        ├── java/com/barcodis/radar/
        │   ├── SplashActivity.java
        │   └── MainActivity.java  ← Bridge JS (Call/Email/Share)
        ├── res/
        └── AndroidManifest.xml
```

---

## Prérequis

- **Android Studio** Meerkat (2025.1) ou plus récent
  → https://developer.android.com/studio
- **JDK 17** minimum (inclus dans Android Studio)
- **Android SDK** API 24+ minimum

---

## Compilation

### Android Studio (recommandé)

1. `File → Open` → sélectionnez le dossier `BarcodisApp`
2. Attendez la synchronisation Gradle (~2 min)
3. Branchez votre téléphone en USB (Mode développeur activé)
4. Cliquez **Run ▶**

### Ligne de commande (Unix/Mac)

```bash
cd BarcodisApp
./gradlew assembleDebug
# APK → app/build/outputs/apk/debug/app-debug.apk
```

### Ligne de commande (Windows)

```cmd
cd BarcodisApp
gradlew.bat assembleDebug
```

### Installer directement sur le téléphone connecté

```bash
./gradlew installDebug
```

---

## APK de distribution (sans Play Store)

```bash
./gradlew assembleRelease
```
Puis signer via `Build → Generate Signed APK` dans Android Studio.

---

## Nouveautés Gradle 9.x dans ce projet

- **Configuration Cache activé** (`org.gradle.configuration-cache=true`) : builds ~40% plus rapides
- **Parallel builds** activé
- **Plugin Management** centralisé dans `settings.gradle`
- **Repository Management** déclaratif (FAIL_ON_PROJECT_REPOS)
- **Java 17** requis (fin du support Java 11 dans AGP 8.x)
- **compileSdk 36** (Android 16)

---

## Fonctionnalités de l'app

- Veille autonome IA par secteur et région
- Scoring leads chauds / tièdes
- Contexte réglementaire automatique
- Contacts décideurs avec partage Android natif
- Offline mode avec retry
- Swipe-to-refresh
- Navigation 3 onglets : Radar / Solutions / À propos

Compatibilité : Android 7.0+ (API 24)
