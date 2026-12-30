# tool/compilar_publicacion.ps1
#
# Compila el paquete de Android para Google Play (.aab) de una ciudad, con los
# parametros de publicacion fijados aqui para que no dependan de acordarse de
# escribirlos: flavor y CITY iguales, ENV=prod y la URL de la API.
#
#   pwsh -File tool\compilar_publicacion.ps1 -ApiBaseUrl https://servidor/api/v1
#
# Antes de compilar comprueba que: el codigo esta subido (sin cambios locales),
# existe la firma de publicacion (android/key.properties, ver
# tool/crear_keystore.ps1) y la ciudad no conserva datos de relleno (URL
# legales, telefono, correo). Si algo falla no compila y dice que falta.
#
# Codigos de salida: 0 paquete listo, 1 error (motivo en stderr).

param(
  [Parameter(Mandatory = $true)][string]$ApiBaseUrl,
  [string]$City = 'palma'
)

$Environment    = 'prod'
$ConfigCheck    = 'test/config/release_config_check_test.dart'
$DebugCertOwner = 'CN=Android Debug'
$ProjectDir     = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$FlutterCmd     = if ($env:APB_FLUTTER) { $env:APB_FLUTTER } else { 'flutter' }
$PropertiesPath = Join-Path $ProjectDir (Join-Path 'android' 'key.properties')

function Fail([string]$Message) {
  [Console]::Error.WriteLine("ERROR: $Message")
  exit 1
}

function Step([string]$Message) { Write-Host ''; Write-Host "== $Message" }

Set-Location $ProjectDir
$bundle = Join-Path $ProjectDir (Join-Path 'build' (Join-Path 'app' (Join-Path 'outputs' (Join-Path 'bundle' (Join-Path "${City}Release" "app-$City-release.aab")))))

Step 'Firma de publicacion'
if (-not (Test-Path $PropertiesPath)) {
  Fail 'Falta android\key.properties. Crealo con: pwsh -File tool\crear_keystore.ps1'
}
Write-Host 'android\key.properties presente.'

Step 'Codigo que se va a publicar'
$commit = (& git rev-parse --short=7 HEAD 2>&1 | Out-String).Trim()
if ($LASTEXITCODE -ne 0) { Fail "git no responde en $ProjectDir -> $commit" }
# Los ficheros que Flutter regenera solo no cuentan como cambios propios.
$dirty = & git status --porcelain -- lib pubspec.yaml pubspec.lock android assets |
  Where-Object { $_ -notmatch 'lib/l10n/app_localizations' }
if ($dirty) {
  $dirty | ForEach-Object { [Console]::Error.WriteLine("  $_") }
  Fail 'Hay cambios locales sin confirmar: una publicacion sale siempre de un commit.'
}
Write-Host "commit $commit"

$defines = @(
  "--dart-define=CITY=$City",
  "--dart-define=ENV=$Environment",
  "--dart-define=API_BASE_URL=$ApiBaseUrl"
)

Step "Configuracion de la ciudad '$City'"
& $FlutterCmd test $ConfigCheck --dart-define=CHECK_RELEASE_CONFIG=true @defines
if ($LASTEXITCODE -ne 0) {
  Fail "La ciudad '$City' no se puede publicar todavia: corrige lo que lista el mensaje de arriba (lib/config/cities/$City.dart) y repite."
}

Step 'Limpieza (fuerza a recompilar todo)'
& $FlutterCmd clean
if ($LASTEXITCODE -ne 0) { Fail 'flutter clean ha fallado' }

Step 'Compilacion'
& $FlutterCmd build appbundle --release --flavor $City @defines "--dart-define=BUILD_COMMIT=$commit"
if ($LASTEXITCODE -ne 0) { Fail 'flutter build appbundle ha fallado (mira el error de arriba)' }
if (-not (Test-Path $bundle)) { Fail "La compilacion no ha dejado $bundle" }

Step 'Comprobacion de la firma'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($bundle)
try {
  $signature = $zip.Entries | Where-Object { $_.FullName -match '^META-INF/.+\.(RSA|EC|DSA)$' } | Select-Object -First 1
  if (-not $signature) { Fail "El paquete no esta firmado: $bundle" }
  $buffer = New-Object System.IO.MemoryStream
  $stream = $signature.Open()
  try { $stream.CopyTo($buffer) } finally { $stream.Dispose() }
  $certificate = [System.Text.Encoding]::GetEncoding('iso-8859-1').GetString($buffer.ToArray())
} finally {
  $zip.Dispose()
}
if ($certificate.Contains('Android Debug')) {
  Fail "El paquete esta firmado con la clave de depuracion ($DebugCertOwner): no vale para Google Play."
}
Write-Host 'Firmado con la clave de publicacion.'

$hash = (Get-FileHash -Algorithm SHA256 $bundle).Hash.ToLower()
Write-Host ''
Write-Host "OK: paquete de '$City' (commit $commit) listo para subir a Google Play:"
Write-Host "  $bundle"
Write-Host "  sha256 $hash"
exit 0
