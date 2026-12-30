# tool/crear_keystore.ps1
#
# Crea, una sola vez, el keystore con el que se firman las versiones de
# publicacion de Android y escribe android/key.properties, que es de donde lo
# lee Gradle (android/app/build.gradle.kts).
#
#   pwsh -File tool\crear_keystore.ps1
#
# Pide la contrasena por teclado, sin mostrarla. El keystore se guarda FUERA
# del repositorio y android/key.properties no se sube a git. Si el keystore o
# su contrasena se pierden, no se pueden publicar actualizaciones de la app:
# hay que guardar copia de los dos.
#
# Repetirlo no cambia nada: si el keystore ya existe no se vuelve a generar.
#
# Codigos de salida: 0 hecho o ya estaba, 1 error (motivo en stderr).

param(
  [string]$KeystorePath = (Join-Path $HOME (Join-Path 'keystores' 'aparcabicis-upload.jks'))
)

$KeyAlias          = 'upload'
$ValidityDays      = 10000
$KeySizeBits       = 2048
$DistinguishedName = 'CN=R3 RECYMED SL, O=R3 RECYMED SL, C=ES'
$MinPasswordLength = 12
$PasswordEnvVar    = 'APB_KEYSTORE_PASSWORD'
$ProjectDir        = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$PropertiesPath    = Join-Path $ProjectDir (Join-Path 'android' 'key.properties')
$AndroidStudioJbr  = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'

function Fail([string]$Message) {
  [Console]::Error.WriteLine("ERROR: $Message")
  exit 1
}

function Find-Keytool {
  if ($env:APB_KEYTOOL) { return $env:APB_KEYTOOL }
  $onPath = Get-Command keytool -ErrorAction SilentlyContinue
  if ($onPath) { return $onPath.Source }
  if ($env:JAVA_HOME) {
    foreach ($name in 'keytool.exe', 'keytool') {
      $candidate = Join-Path $env:JAVA_HOME (Join-Path 'bin' $name)
      if (Test-Path $candidate) { return $candidate }
    }
  }
  if (Test-Path $AndroidStudioJbr) { return $AndroidStudioJbr }
  Fail "No encuentro keytool (viene con Java). Busca keytool.exe en la carpeta de Android Studio y repite con: `$env:APB_KEYTOOL = 'ruta\keytool.exe'"
}

function Read-Secret([string]$Prompt) {
  $secure = Read-Host -Prompt $Prompt -AsSecureString
  return [System.Net.NetworkCredential]::new('', $secure).Password
}

# Gradle lee key.properties como ISO-8859-1 y trata la barra invertida como
# escape: se exige ASCII imprimible sin barra invertida para que la contrasena
# escrita en el fichero sea exactamente la del keystore.
function Assert-Password([string]$Password) {
  if ($Password.Length -lt $MinPasswordLength) {
    Fail "La contrasena debe tener al menos $MinPasswordLength caracteres."
  }
  if ($Password -cnotmatch '^[\x21-\x5B\x5D-\x7E]+$') {
    Fail 'La contrasena solo admite letras sin acento, numeros y signos (sin espacios, sin barra invertida, sin enies ni acentos).'
  }
}

function Test-KeystorePassword([string]$Keytool, [string]$Path, [string]$Password) {
  Set-Item -Path "Env:$PasswordEnvVar" -Value $Password
  & $Keytool -list -keystore $Path -alias $KeyAlias "-storepass:env" $PasswordEnvVar 2>&1 | Out-Null
  return ($LASTEXITCODE -eq 0)
}

function Write-Properties([string]$Path, [string]$Password) {
  $storeFile = $Path -replace '\\', '/'
  $lines = @(
    '# android/key.properties - firma de publicacion. NO subir a git.',
    "storeFile=$storeFile",
    "storePassword=$Password",
    "keyAlias=$KeyAlias",
    "keyPassword=$Password"
  )
  [System.IO.File]::WriteAllLines($PropertiesPath, $lines, [System.Text.Encoding]::ASCII)
}

function Show-Fingerprints([string]$Keytool, [string]$Path, [string]$Password) {
  Set-Item -Path "Env:$PasswordEnvVar" -Value $Password
  $listing = & $Keytool -list -v -keystore $Path -alias $KeyAlias "-storepass:env" $PasswordEnvVar 2>&1
  $listing | Select-String -Pattern 'SHA1:|SHA256:' | ForEach-Object { Write-Host ("  " + $_.Line.Trim()) }
}

$keytool        = Find-Keytool
$keystoreExists = Test-Path $KeystorePath
$propsExists    = Test-Path $PropertiesPath
$fromEnv        = [Environment]::GetEnvironmentVariable($PasswordEnvVar)

try {
  if ($propsExists) {
    $current = Get-Content $PropertiesPath | Where-Object { $_ -match '^storeFile=' } | Select-Object -First 1
    $currentStore = if ($current) { $current -replace '^storeFile=', '' } else { '' }
    if ($currentStore -and (Test-Path $currentStore)) {
      Write-Host "Ya esta hecho: $PropertiesPath apunta a $currentStore. No se toca nada."
      exit 0
    }
    Fail "$PropertiesPath existe pero su keystore ($currentStore) no esta. No se genera otro encima: recupera el keystore de tu copia, o borra android\key.properties a mano si de verdad quieres empezar de cero."
  }

  if ($keystoreExists) {
    Write-Host "El keystore ya existe en ${KeystorePath}: solo falta android\key.properties."
    $password = if ($fromEnv) { $fromEnv } else { Read-Secret 'Contrasena del keystore' }
    if (-not (Test-KeystorePassword $keytool $KeystorePath $password)) {
      Fail "Esa contrasena no abre $KeystorePath (o no contiene la clave '$KeyAlias')."
    }
    Assert-Password $password
    Write-Properties $KeystorePath $password
  } else {
    if ($fromEnv) {
      $password = $fromEnv
    } else {
      $password = Read-Secret "Contrasena nueva para el keystore (minimo $MinPasswordLength caracteres)"
      $repeat   = Read-Secret 'Repitela'
      if ($password -cne $repeat) { Fail 'Las dos contrasenas no coinciden. No se ha creado nada.' }
    }
    Assert-Password $password

    $folder = Split-Path -Parent $KeystorePath
    if (-not (Test-Path $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }

    Set-Item -Path "Env:$PasswordEnvVar" -Value $password
    $output = & $keytool -genkeypair -v -storetype PKCS12 -keystore $KeystorePath `
      -alias $KeyAlias -keyalg RSA -keysize $KeySizeBits -validity $ValidityDays `
      -dname $DistinguishedName "-storepass:env" $PasswordEnvVar 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $KeystorePath)) {
      Fail "keytool no ha podido crear el keystore -> $($output.Trim())"
    }
    Write-Properties $KeystorePath $password
    Write-Host "Keystore creado en $KeystorePath"
  }

  Write-Host "Escrito $PropertiesPath"
  Write-Host ''
  Write-Host 'Huellas del certificado (la SHA1 es la que pide Google Cloud para restringir la clave de Maps a esta app):'
  Show-Fingerprints $keytool $KeystorePath $password
  Write-Host ''
  Write-Host "GUARDA COPIA de $KeystorePath y de su contrasena fuera de este ordenador."
  Write-Host 'A partir de ahora los APK release se firman con esta clave: en un movil que tenga la app'
  Write-Host 'instalada con la firma anterior hay que desinstalarla una vez antes de instalar la nueva.'
  exit 0
} finally {
  Remove-Item -Path "Env:$PasswordEnvVar" -ErrorAction SilentlyContinue
}
