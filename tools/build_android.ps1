param(
    [switch]$Release
)

$ErrorActionPreference = "Stop"

$Mode = if ($Release) { "release" } else { "debug" }
$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$GodotVersion = "4.4-stable"
$TemplateDir = Join-Path $env:APPDATA "Godot\export_templates\4.4.stable"
$OutDir = Join-Path $ProjectDir "build\android"
$OutApk = Join-Path $OutDir "anime-tactical-fps-$Mode.apk"

Write-Host "=== Compilador Android - Anime Tactical FPS (modo: $Mode) ===" -ForegroundColor Cyan

# 1. Localizar Godot 4.4
$GodotBin = $env:GODOT_BIN
if (-not $GodotBin) {
    foreach ($candidate in @("godot4", "godot", "Godot_v4.4-stable_win64.exe", "Godot_v4.4-stable_win64_console.exe")) {
        $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
        if ($cmd) {
            $GodotBin = $cmd.Source
            break
        }
    }
}
if (-not $GodotBin) {
    throw "Godot 4.4 não encontrado no PATH. Defina `$env:GODOT_BIN com o caminho do executável Godot_v4.4-stable_win64.exe."
}
Write-Host "[1/5] Godot: $GodotBin"

# 2. Verificar ANDROID_HOME e JAVA_HOME
$AndroidSdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { $env:ANDROID_SDK_ROOT }
if (-not $AndroidSdk -or -not (Test-Path $AndroidSdk)) {
    throw "ANDROID_HOME (ou ANDROID_SDK_ROOT) não está definido ou não existe."
}
if (-not $env:JAVA_HOME -or -not (Test-Path $env:JAVA_HOME)) {
    throw "JAVA_HOME não está definido ou não existe."
}
Write-Host "[2/5] ANDROID_HOME=$AndroidSdk | JAVA_HOME=$env:JAVA_HOME"

# 3. Garantir export templates Android 4.4.stable
if (-not (Test-Path (Join-Path $TemplateDir "android_debug.apk")) -or -not (Test-Path (Join-Path $TemplateDir "version.txt"))) {
    Write-Host "[3/5] Baixando templates Android Godot $GodotVersion..."
    New-Item -ItemType Directory -Force -Path $TemplateDir | Out-Null
    $TpzPath = Join-Path $env:TEMP "Godot_v${GodotVersion}_export_templates.tpz"
    Invoke-WebRequest -Uri "https://github.com/godotengine/godot/releases/download/$GodotVersion/Godot_v${GodotVersion}_export_templates.tpz" -OutFile $TpzPath
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $Zip = [System.IO.Compression.ZipFile]::OpenRead($TpzPath)
    foreach ($entry in $Zip.Entries) {
        if ($entry.FullName -in @("templates/version.txt", "templates/android_debug.apk", "templates/android_release.apk")) {
            $Dest = Join-Path $TemplateDir $entry.Name
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $Dest, $true)
        }
    }
    $Zip.Dispose()
    Remove-Item -Force $TpzPath -ErrorAction SilentlyContinue
} else {
    Write-Host "[3/5] Templates Android já instalados em $TemplateDir"
}

# 4. Importar projeto
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Write-Host "[4/5] Importando projeto (incluindo texturas ETC2/ASTC)..."
& $GodotBin --headless --path $ProjectDir --import --quit
if ($LASTEXITCODE -ne 0) { throw "Falha ao importar o projeto." }

# 5. Exportar APK
Write-Host "[5/5] Exportando APK ($Mode) -> $OutApk"
if (Test-Path $OutApk) { Remove-Item -Force $OutApk }
if ($Mode -eq "release") {
    if (-not $env:ANDROID_RELEASE_KEYSTORE -or -not $env:ANDROID_RELEASE_KEYSTORE_USER -or -not $env:ANDROID_RELEASE_KEYSTORE_PASS) {
        throw "Para -Release defina ANDROID_RELEASE_KEYSTORE, ANDROID_RELEASE_KEYSTORE_USER e ANDROID_RELEASE_KEYSTORE_PASS."
    }
    $env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $env:ANDROID_RELEASE_KEYSTORE
    $env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $env:ANDROID_RELEASE_KEYSTORE_USER
    $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $env:ANDROID_RELEASE_KEYSTORE_PASS
    & $GodotBin --headless --path $ProjectDir --export-release "Android" $OutApk
} else {
    & $GodotBin --headless --path $ProjectDir --export-debug "Android" $OutApk
}

if ($LASTEXITCODE -ne 0 -or -not (Test-Path $OutApk)) {
    throw "Falha ao gerar o APK em $OutApk"
}

$SizeMb = [math]::Round((Get-Item $OutApk).Length / 1MB, 2)
Write-Host "=== SUCESSO! APK gerado: $OutApk ($SizeMb MB) ===" -ForegroundColor Green
Write-Host "Para instalar via USB: adb install -r `"$OutApk`""
