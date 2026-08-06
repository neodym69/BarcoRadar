# Deploiement BarcodisApp : synchronise depuis GitHub, compile, verifie, installe.
# Le script se lance depuis le dossier du projet (il utilise son propre emplacement).
#
#   .\deploy.ps1              pull + build + install sur le telephone connecte
#   .\deploy.ps1 -NoInstall   pull + build seulement
#   .\deploy.ps1 -Force       force le rebuild (contourne le cache de configuration Gradle)
#   .\deploy.ps1 -SkipPull    compile le code local sans synchroniser

param(
    [switch]$NoInstall,
    [switch]$Force,
    [switch]$SkipPull,
    [string]$ProjectDir = $PSScriptRoot
)

$ErrorActionPreference = "Stop"

$AssetFile = Join-Path $ProjectDir "app\src\main\assets\index.html"
$ApkFile   = Join-Path $env:LOCALAPPDATA "BarcodisApp\build\outputs\apk\debug\app-debug.apk"

function Etape($n, $texte) { Write-Host "`n[$n] $texte" -ForegroundColor Cyan }

if (-not (Test-Path (Join-Path $ProjectDir "gradlew.bat"))) {
    throw "Ce dossier ne ressemble pas au projet BarcodisApp : $ProjectDir"
}

# 1. Configuration du SDK Android.
#    local.properties n'est pas versionne (chemin specifique au poste) : un clone
#    neuf n'en a pas et Gradle echoue sur "SDK location not found".
Etape 1 "Configuration du SDK Android"
$LocalProps = Join-Path $ProjectDir "local.properties"
if (Test-Path $LocalProps) {
    Write-Host "    local.properties present." -ForegroundColor DarkGray
} else {
    $sdk = $env:ANDROID_HOME
    if (-not $sdk) { $sdk = $env:ANDROID_SDK_ROOT }
    if (-not $sdk) { $sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk" }
    if (-not (Test-Path $sdk)) {
        throw "SDK Android introuvable ($sdk). Definissez ANDROID_HOME, ou creez local.properties avec sdk.dir=<chemin du SDK>"
    }
    # Slashes avants : evite l'echappement des backslashes du format .properties
    "sdk.dir=$($sdk -replace '\\','/')" | Set-Content -Path $LocalProps -Encoding ASCII
    Write-Host "    local.properties cree : $sdk" -ForegroundColor Green
}

# 2. Synchronisation depuis GitHub
if ($SkipPull) {
    Etape 2 "Synchronisation ignoree (-SkipPull)"
} elseif (-not (Test-Path (Join-Path $ProjectDir ".git"))) {
    Etape 2 "Pas un depot git - synchronisation ignoree"
    Write-Host "    Le dossier n'est pas un clone git, le code local sera compile tel quel." -ForegroundColor Yellow
} else {
    Etape 2 "Synchronisation depuis GitHub"

    # Un pull ecraserait des modifications locales non commitees : on s'arrete avant.
    $modifs = & git -C $ProjectDir status --porcelain
    if ($LASTEXITCODE -ne 0) { throw "git status a echoue" }
    if ($modifs) {
        Write-Host "    Modifications locales non commitees :" -ForegroundColor Yellow
        $modifs | ForEach-Object { Write-Host "      $_" -ForegroundColor Yellow }
        Write-Host "    Commitez-les, ou relancez avec -SkipPull pour compiler en l'etat." -ForegroundColor Yellow
        exit 1
    }

    $avant = & git -C $ProjectDir rev-parse HEAD
    & git -C $ProjectDir pull --ff-only
    if ($LASTEXITCODE -ne 0) { throw "git pull a echoue (branche divergente ?)" }
    $apres = & git -C $ProjectDir rev-parse HEAD

    if ($avant -eq $apres) {
        Write-Host "    Deja a jour." -ForegroundColor DarkGray
    } else {
        Write-Host "    Mis a jour :" -ForegroundColor Green
        & git -C $ProjectDir --no-pager log --oneline "$avant..$apres" | ForEach-Object { Write-Host "      $_" -ForegroundColor Green }
    }
}

# 3. Compilation
Etape 3 "Compilation de l'APK"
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

# 4. Verification : l'index.html embarque dans l'APK doit correspondre au fichier source.
#    Gradle a deja renvoye BUILD SUCCESSFUL sans repackager l'APK (cache de configuration).
Etape 4 "Verification du contenu reel de l'APK"
if (-not (Test-Path $ApkFile)) { throw "APK introuvable : $ApkFile" }

$extractDir = Join-Path $env:TEMP "apkcheck"
if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force }
$apkZip = Join-Path $env:TEMP "app-debug.zip"   # Expand-Archive exige l'extension .zip
Copy-Item $ApkFile $apkZip -Force
Expand-Archive -Path $apkZip -DestinationPath $extractDir -Force

$assetDansApk = Join-Path $extractDir "assets\index.html"
if (-not (Test-Path $assetDansApk)) { throw "assets\index.html absent de l'APK" }

$hashSource = (Get-FileHash $AssetFile -Algorithm SHA256).Hash
$hashApk    = (Get-FileHash $assetDansApk -Algorithm SHA256).Hash

if ($hashSource -ne $hashApk) {
    Write-Host "    ECHEC : l'APK ne contient pas la version source." -ForegroundColor Red
    Write-Host "    Relancez avec -Force pour contourner le cache de configuration Gradle." -ForegroundColor Yellow
    exit 1
}
Write-Host "    OK : l'APK contient bien la version source." -ForegroundColor Green
Write-Host "    APK : $ApkFile" -ForegroundColor DarkGray

# 5. Installation
if ($NoInstall) {
    Etape 5 "Installation ignoree (-NoInstall)"
    exit 0
}
Etape 5 "Installation sur le telephone"
& adb install -r $ApkFile
if ($LASTEXITCODE -ne 0) {
    Write-Host "    Echec de l'installation - telephone connecte et debogage USB actif ?" -ForegroundColor Red
    exit 1
}
Write-Host "`nDeploiement termine." -ForegroundColor Green
