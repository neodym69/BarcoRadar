# Deploiement BarcodisApp : recupere la derniere version depuis GitHub, compile, verifie, installe.
#
#   .\deploy.ps1              build + install sur le telephone connecte
#   .\deploy.ps1 -NoInstall   build seulement
#   .\deploy.ps1 -Force       force le rebuild (contourne le cache de configuration Gradle)
#   .\deploy.ps1 -SkipPull    ne retelecharge pas index.html (build du fichier local)

param(
    [switch]$NoInstall,
    [switch]$Force,
    [switch]$SkipPull,
    [string]$Branch = "main",
    [string]$ProjectDir = "G:\My Drive\Apps\BarcodisRadar_Android_Gradle9\BarcodisApp"
)

$ErrorActionPreference = "Stop"

$AssetFile  = Join-Path $ProjectDir "app\src\main\assets\index.html"
$ApkFile    = Join-Path $env:LOCALAPPDATA "BarcodisApp\build\outputs\apk\debug\app-debug.apk"
$RawUrl     = "https://raw.githubusercontent.com/neodym69/BarcoRadar/refs/heads/$Branch/app/src/main/assets/index.html"
# Les sauvegardes vont hors de assets\ : tout ce qui traine dans ce dossier finit dans l'APK.
$BackupDir  = Join-Path $env:LOCALAPPDATA "BarcodisApp\backups"

function Etape($n, $texte) { Write-Host "`n[$n] $texte" -ForegroundColor Cyan }

if (-not (Test-Path $ProjectDir)) { throw "Projet introuvable : $ProjectDir" }

# 1. Recuperation de la derniere version d'index.html
if (-not $SkipPull) {
    Etape 1 "Telechargement d'index.html depuis GitHub ($Branch)"
    $tmp = Join-Path $env:TEMP "index.html.nouveau"
    Invoke-WebRequest -Uri $RawUrl -OutFile $tmp -UseBasicParsing

    if ((Get-Item $tmp).Length -lt 10000) { throw "Fichier telecharge anormalement petit - telechargement interrompu ?" }

    if (Test-Path $AssetFile) {
        $ancien = (Get-FileHash $AssetFile -Algorithm SHA256).Hash
        $nouveau = (Get-FileHash $tmp -Algorithm SHA256).Hash
        if ($ancien -eq $nouveau) {
            Write-Host "    Deja a jour, aucun changement." -ForegroundColor DarkGray
        } else {
            # Sauvegarde horodatee avant ecrasement, hors du dossier assets\
            if (-not (Test-Path $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null }
            $backup = Join-Path $BackupDir "index.$(Get-Date -Format 'yyyyMMdd-HHmmss').html"
            Copy-Item $AssetFile $backup
            Write-Host "    Sauvegarde de l'ancienne version : $backup" -ForegroundColor DarkGray
            Copy-Item $tmp $AssetFile -Force
            Write-Host "    index.html mis a jour." -ForegroundColor Green
        }
    } else {
        Copy-Item $tmp $AssetFile -Force
        Write-Host "    index.html cree." -ForegroundColor Green
    }
} else {
    Etape 1 "Telechargement ignore (-SkipPull)"
}

# 2. Compilation
Etape 2 "Compilation de l'APK"
Push-Location $ProjectDir
try {
    if ($Force) {
        & .\gradlew.bat assembleDebug --rerun-tasks --no-configuration-cache
    } else {
        & .\gradlew.bat assembleDebug
    }
    if ($LASTEXITCODE -ne 0) { throw "Echec de la compilation Gradle (code $LASTEXITCODE)" }
} finally {
    Pop-Location
}

# 3. Verification : l'index.html embarque dans l'APK doit correspondre au fichier source.
#    Gradle a deja renvoye BUILD SUCCESSFUL sans repackager l'APK (cache de configuration).
Etape 3 "Verification du contenu reel de l'APK"
if (-not (Test-Path $ApkFile)) { throw "APK introuvable : $ApkFile" }

$extractDir = Join-Path $env:TEMP "apkcheck"
if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force }
$apkZip = Join-Path $env:TEMP "app-debug.zip"
Copy-Item $ApkFile $apkZip -Force
Expand-Archive -Path $apkZip -DestinationPath $extractDir -Force

$hashSource = (Get-FileHash $AssetFile -Algorithm SHA256).Hash
$hashApk    = (Get-FileHash (Join-Path $extractDir "assets\index.html") -Algorithm SHA256).Hash

if ($hashSource -ne $hashApk) {
    Write-Host "    ECHEC : l'APK ne contient pas la version source." -ForegroundColor Red
    Write-Host "    Relancez avec -Force pour contourner le cache de configuration Gradle." -ForegroundColor Yellow
    exit 1
}
Write-Host "    OK : l'APK contient bien la version source." -ForegroundColor Green
Write-Host "    APK : $ApkFile" -ForegroundColor DarkGray

# 4. Installation
if ($NoInstall) {
    Etape 4 "Installation ignoree (-NoInstall)"
    exit 0
}
Etape 4 "Installation sur le telephone"
& adb install -r $ApkFile
if ($LASTEXITCODE -ne 0) {
    Write-Host "    Echec de l'installation - telephone connecte et debogage USB actif ?" -ForegroundColor Red
    exit 1
}
Write-Host "`nDeploiement termine." -ForegroundColor Green
