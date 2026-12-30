# tool/diagnostico_movil.ps1
#
# Captura lo que hace la app en el movil conectado por USB mientras se
# reproduce un fallo visual: version instalada, ventana en primer plano,
# capturas de pantalla y el registro de la app.
#
#   pwsh -File tool\diagnostico_movil.ps1
#
# Lo deja todo en build\diagnostico\ (se sobrescribe en cada ejecucion) y
# muestra el texto en pantalla para copiarlo.
#
# Codigos de salida: 0 capturado, 1 error (motivo en stderr).

$AppPackage        = 'com.r3recymed.aparcabicis.palma'
$LogTag            = ' APB '
$OutputDir         = Join-Path $PSScriptRoot '..\build\diagnostico'
$ReportName        = 'registro.txt'
$ScreenshotCount   = 5
$SettleSeconds     = 6
$MaxLogLines       = 400
$PhoneTempFile     = '/sdcard/Download/apb_captura.png'
# Lineas que nunca deben salir del equipo: claves de Maps, cabeceras de
# sesion, correos y contrasenas.
$SecretPattern     = 'AIza|Bearer|[\w.+-]+@[\w-]+\.[\w.-]+|password|contrase|access_?token|refresh_?token'
$AdbPath           = if ($env:APB_ADB) { $env:APB_ADB } else {
  Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
}

function Fail([string]$Message) {
  [Console]::Error.WriteLine("ERROR: $Message")
  exit 1
}

function Adb {
  $output = & $AdbPath @args 2>&1
  if ($LASTEXITCODE -ne 0) { Fail "adb $($args -join ' ') -> $output" }
  return $output
}

if (-not (Test-Path $AdbPath)) { Fail "No encuentro adb en $AdbPath" }

$state = (& $AdbPath get-state 2>&1 | Out-String).Trim()
if ($state -ne 'device') { Fail "No hay un movil conectado y autorizado (adb dice: $state)" }

# pidof devuelve error cuando la app no esta abierta: no es un fallo de adb.
$appPid = (& $AdbPath shell pidof $AppPackage 2>&1 | Out-String).Trim()
if ($appPid -notmatch '^\d+$') { Fail "La app no esta abierta en el movil. Abrela, deja una reserva activa en pantalla y repite." }

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
Get-ChildItem -Path $OutputDir -File | Remove-Item -Force
$report = Join-Path $OutputDir $ReportName

$version = Adb shell dumpsys package $AppPackage |
  Select-String -Pattern 'versionName=|versionCode=|lastUpdateTime=' |
  ForEach-Object { $_.Line.Trim() }

Adb logcat -G 16M | Out-Null
Adb logcat -c | Out-Null

Write-Host ''
Write-Host 'Registro vaciado. Ahora, en el movil:'
Write-Host '  1. Pulsa "Cancelar reserva".'
Write-Host '  2. Cuando veas el efecto en la lista, NO toques el movil.'
Read-Host  '  3. Pulsa Enter aqui con el efecto en pantalla' | Out-Null

$foreground = @()
for ($i = 1; $i -le $ScreenshotCount; $i++) {
  $focus = Adb shell dumpsys window |
    Select-String -Pattern 'mCurrentFocus|mFocusedApp' |
    ForEach-Object { $_.Line.Trim() }
  $foreground += "muestra $i -> $($focus -join ' | ')"

  $shot = Join-Path $OutputDir ("captura_{0}.png" -f $i)
  Adb shell screencap -p $PhoneTempFile | Out-Null
  Adb pull $PhoneTempFile $shot | Out-Null
}
Adb shell rm -f $PhoneTempFile | Out-Null

Start-Sleep -Seconds $SettleSeconds

$pidAfter = (& $AdbPath shell pidof $AppPackage 2>&1 | Out-String).Trim()
$rawLog   = Adb logcat -d -v time

$appLines = $rawLog | Where-Object {
  ($_ -match [regex]::Escape($LogTag)) -or
  ($_ -match "\(\s*$appPid\)") -or
  ($pidAfter -and $_ -match "\(\s*$pidAfter\)") -or
  ($_ -match 'ActivityTaskManager|WindowManager|AndroidRuntime' -and $_ -match 'aparcabicis|permission')
} | Where-Object { $_ -notmatch $SecretPattern } | Select-Object -Last $MaxLogLines

$lines = @()
$lines += '=== VERSION INSTALADA'
$lines += $version
$lines += "=== PROCESO: antes $appPid, despues $pidAfter"
$lines += '=== VENTANA EN PRIMER PLANO DURANTE EL EFECTO'
$lines += $foreground
$lines += "=== REGISTRO DE LA APP ($(@($appLines).Count) lineas; con la marca APB: $(@($appLines | Where-Object { $_ -match [regex]::Escape($LogTag) }).Count))"
$lines += $appLines
$lines += '=== FIN'

Set-Content -Path $report -Value $lines -Encoding utf8
$lines | ForEach-Object { Write-Host $_ }
Write-Host ''
Write-Host "Guardado en $((Resolve-Path $OutputDir).Path): $ReportName y $ScreenshotCount capturas."
exit 0
