# tool/instalar_movil.ps1
#
# Compila la app desde cero, comprueba que el APK lleva el codigo del commit
# actual, la instala en el movil conectado por USB y comprueba que el movil
# ejecuta ese codigo.
#
#   pwsh -File tool\instalar_movil.ps1 -ApiBaseUrl https://servidor/api/v1
#
# Existe porque el numero de version (1.0.0 (N)) lo pone el empaquetado de
# Android y no demuestra que el codigo Dart del APK sea el nuevo: el commit
# viaja dentro del codigo compilado y se busca en el APK y en el registro.
# La instalacion conserva la sesion iniciada en la app.
#
# Codigos de salida: 0 instalado y comprobado, 1 error (motivo en stderr).

param(
  [Parameter(Mandatory = $true)][string]$ApiBaseUrl,
  [string]$City = 'palma',
  [string]$Environment = 'staging'
)

$PackagePrefix   = 'com.r3recymed.aparcabicis.'
$AppAbiLibrary   = 'lib/arm64-v8a/libapp.so'
$StartupWaitSecs = 6
$ProjectDir      = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$FlutterCmd      = if ($env:APB_FLUTTER) { $env:APB_FLUTTER } else { 'flutter' }
$AdbPath         = if ($env:APB_ADB) { $env:APB_ADB } else {
  Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
}

function Fail([string]$Message) {
  [Console]::Error.WriteLine("ERROR: $Message")
  exit 1
}

function Step([string]$Message) { Write-Host ''; Write-Host "== $Message" }

Set-Location $ProjectDir
$package = "$PackagePrefix$City"
$apk     = Join-Path $ProjectDir (Join-Path 'build' (Join-Path 'app' (Join-Path 'outputs' (Join-Path 'flutter-apk' "app-$City-release.apk"))))

if (-not (Test-Path $AdbPath)) { Fail "No encuentro adb en $AdbPath" }
$state = (& $AdbPath get-state 2>&1 | Out-String).Trim()
if ($state -ne 'device') { Fail "No hay un movil conectado y autorizado (adb dice: $state)" }

Step 'Codigo que se va a compilar'
$commit = (& git rev-parse --short=7 HEAD 2>&1 | Out-String).Trim()
if ($LASTEXITCODE -ne 0) { Fail "git no responde en $ProjectDir -> $commit" }
# Los ficheros que Flutter regenera solo no cuentan como cambios propios.
$dirty = & git status --porcelain -- lib pubspec.yaml android/app/build.gradle.kts |
  Where-Object { $_ -notmatch 'lib/l10n/app_localizations' }
if ($dirty) { $commit = "$commit+local" }
$marker = "build:$commit"
Write-Host "commit $commit"
if ($dirty) { Write-Host 'Hay cambios locales sin subir:'; $dirty | ForEach-Object { Write-Host "  $_" } }

Step 'Limpieza (fuerza a recompilar todo)'
& $FlutterCmd clean
if ($LASTEXITCODE -ne 0) { Fail 'flutter clean ha fallado' }
if (Test-Path $apk) { Fail "flutter clean no ha podido borrar $apk. Cierra Android Studio y repite." }

Step 'Compilacion'
& $FlutterCmd build apk --release --flavor $City `
  "--dart-define=CITY=$City" `
  "--dart-define=ENV=$Environment" `
  "--dart-define=API_BASE_URL=$ApiBaseUrl" `
  "--dart-define=BUILD_COMMIT=$commit"
if ($LASTEXITCODE -ne 0) { Fail 'flutter build apk ha fallado (mira el error de arriba)' }
if (-not (Test-Path $apk)) { Fail "La compilacion no ha dejado $apk" }

Step 'Comprobacion del APK'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($apk)
try {
  $entry = $zip.Entries | Where-Object { $_.FullName -eq $AppAbiLibrary }
  if (-not $entry) { Fail "El APK no contiene $AppAbiLibrary" }
  $buffer = New-Object System.IO.MemoryStream
  $stream = $entry.Open()
  try { $stream.CopyTo($buffer) } finally { $stream.Dispose() }
  $code = [System.Text.Encoding]::GetEncoding('iso-8859-1').GetString($buffer.ToArray())
} finally {
  $zip.Dispose()
}
if (-not $code.Contains($marker)) {
  Fail "El APK NO lleva el codigo del commit $commit (no aparece '$marker'). No se instala."
}
Write-Host "El APK lleva '$marker'."

Step 'Instalacion'
$install = (& $AdbPath install -r $apk 2>&1 | Out-String).Trim()
if ($install -match 'INSTALL_FAILED_UPDATE_INCOMPATIBLE') {
  # Pasa una vez, al empezar a firmar con el keystore de publicacion
  # (android/key.properties): Android no actualiza una app con otra firma.
  Fail "El movil tiene $package instalada con otra firma. Desinstalala una vez (se pierde la sesion iniciada en la app) y repite: & '$AdbPath' uninstall $package"
}
if ($LASTEXITCODE -ne 0 -or $install -notmatch 'Success') { Fail "adb install ha fallado -> $install" }
Write-Host $install

Step 'Comprobacion en el movil'
& $AdbPath shell am force-stop $package | Out-Null
& $AdbPath logcat -c | Out-Null
& $AdbPath shell monkey -p $package -c android.intent.category.LAUNCHER 1 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { Fail "No he podido abrir $package en el movil" }
Start-Sleep -Seconds $StartupWaitSecs

$version = & $AdbPath shell dumpsys package $package |
  Select-String -Pattern 'versionCode=|versionName=' | ForEach-Object { $_.Line.Trim() }
$running = & $AdbPath logcat -d -v time | Where-Object { $_ -match [regex]::Escape("APB arranque $marker") }
$version | ForEach-Object { Write-Host $_ }
if (-not $running) {
  Fail "La app instalada no ha escrito 'APB arranque $marker' al abrirse: el movil no ejecuta el commit $commit."
}
Write-Host ''
Write-Host "OK: el movil ejecuta el commit $commit. En Ajustes, la version termina en '$commit'."
exit 0
