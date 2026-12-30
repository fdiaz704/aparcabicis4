# tool/diagnostico_avisos.ps1
#
# Averigua por que los avisos de vencimiento no saltan con la app cerrada en
# el movil conectado por USB. No cambia nada en el movil: solo lee.
#
#   pwsh -File tool\diagnostico_avisos.ps1
#       Con la app abierta y una reserva con mas de 10 minutos por delante.
#       Apunta los avisos que la app tiene programados en el sistema, pide
#       cerrar la app como se cierra normalmente y mira que queda de ellos.
#
#   pwsh -File tool\diagnostico_avisos.ps1 -TrasElAviso
#       Con la app todavia cerrada, justo despues de la hora a la que debia
#       saltar un aviso: mira si el sistema lo entrego o lo bloqueo.
#
# Lo deja todo en build\diagnostico_avisos\ y muestra el resumen en pantalla
# para copiarlo.
#
# Codigos de salida: 0 diagnostico hecho, 1 error (motivo en stderr).

param(
  [switch]$TrasElAviso
)

$AppPackage      = 'com.r3recymed.aparcabicis.palma'
$OutputDir       = Join-Path $PSScriptRoot '..\build\diagnostico_avisos'
$ReportName      = if ($TrasElAviso) { 'tras_el_aviso.txt' } else { 'al_cerrar.txt' }
$SettleSeconds   = 8
$MaxLogLines     = 60
# Operacion de permisos propia de Xiaomi: «Inicio automatico».
$MiuiAutoStartOp = '10008'
# Lo que el sistema escribe cuando mata una app, borra sus alarmas o no deja
# que una alarma la despierte.
$LogPattern      = 'Force stopping|SwipeUpClean|Killing \d+:|Unable to launch app|Background execution not allowed|Reject|AutoStart|ScheduledNotificationReceiver|not allowed to start|skipping .* alarm|stopped state'
# Lineas que nunca deben salir del equipo.
$SecretPattern   = 'AIza|Bearer|[\w.+-]+@[\w-]+\.[\w.-]+|password|contrase|access_?token|refresh_?token'
$AdbPath         = if ($env:APB_ADB) { $env:APB_ADB } else {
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

# Para consultas que algunos moviles no admiten: devuelve el texto tal cual,
# tambien si el movil responde con un error.
function AdbText {
  return (& $AdbPath @args 2>&1 | Out-String).Trim()
}

# Alarmas del sistema que pertenecen a la app. Cada una es una linea
# «Alarm{... paquete}» seguida de sus detalles.
function Get-AppAlarms {
  $alarms  = @()
  $current = $null
  foreach ($line in (Adb shell dumpsys alarm)) {
    $text = "$line"
    if ($text -match 'Alarm\{') {
      if ($current) { $alarms += $current; $current = $null }
      if ($text -match ('Alarm\{[^}]*\s' + [regex]::Escape($AppPackage) + '\}')) {
        $current = [pscustomobject]@{ Window = $null; Reason = $null; When = $null }
      }
      continue
    }
    if (-not $current) { continue }
    if ($text -match '\bwindow=(\S+)')            { $current.Window = $Matches[1] }
    if ($text -match 'exactAllowReason=(\S+)')    { $current.Reason = $Matches[1] }
    if ($text -match 'origWhen=([\d-]+ [\d:]+)')  { $current.When   = $Matches[1] }
  }
  if ($current) { $alarms += $current }
  return ,$alarms
}

function Get-AppState {
  $package = Adb shell dumpsys package $AppPackage
  $stopped = $package | Select-String -Pattern '\bstopped=(true|false)' | Select-Object -First 1
  $notify  = $package | Select-String -Pattern 'POST_NOTIFICATIONS: granted=(true|false)' | Select-Object -First 1
  $appPid  = AdbText shell pidof $AppPackage
  $alarms  = Get-AppAlarms
  return [pscustomobject]@{
    Running       = ($appPid -match '^\d+')
    Stopped       = if ($stopped) { $stopped.Matches[0].Groups[1].Value } else { 'desconocido' }
    Notifications = if ($notify) { $notify.Matches[0].Groups[1].Value } else { 'desconocido' }
    ExactAlarm    = AdbText shell appops get $AppPackage SCHEDULE_EXACT_ALARM
    AutoStart     = AdbText shell appops get $AppPackage $MiuiAutoStartOp
    Unrestricted  = [bool]((Adb shell dumpsys deviceidle whitelist) -match [regex]::Escape($AppPackage))
    Bucket        = AdbText shell am get-standby-bucket $AppPackage
    Alarms        = $alarms
    Exact         = @($alarms | Where-Object { $_.Window -eq '0' }).Count
  }
}

function Format-State([string]$Title, $State) {
  $lines = @(
    "--- $Title",
    "app en memoria:                 $(if ($State.Running) { 'si' } else { 'no' })",
    "detenida por el sistema:        $($State.Stopped)",
    "permiso de notificaciones:      $($State.Notifications)",
    "permiso de alarmas exactas:     $($State.ExactAlarm)",
    "inicio automatico (Xiaomi):     $($State.AutoStart)",
    "bateria sin restricciones:      $(if ($State.Unrestricted) { 'si' } else { 'no' })",
    "grupo de uso (10 activa, 45 restringida): $($State.Bucket)",
    "avisos programados:             $($State.Alarms.Count) (exactos: $($State.Exact))"
  )
  foreach ($alarm in $State.Alarms) {
    $lines += "  aviso a las $($alarm.When) · ventana $($alarm.Window) · $($alarm.Reason)"
  }
  return $lines
}

function Get-SystemLog {
  $pattern = "$LogPattern|" + [regex]::Escape($AppPackage)
  return Adb logcat -d -v time |
    Where-Object { $_ -match $pattern -and $_ -notmatch $SecretPattern } |
    Select-Object -Last $MaxLogLines
}

if (-not (Test-Path $AdbPath)) { Fail "No encuentro adb en $AdbPath" }
$state = (& $AdbPath get-state 2>&1 | Out-String).Trim()
if ($state -ne 'device') { Fail "No hay un movil conectado y autorizado (adb dice: $state)" }
$installed = AdbText shell pm path $AppPackage
if ($installed -notmatch '^package:') { Fail "El movil no tiene instalada $AppPackage" }

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$report  = Join-Path $OutputDir $ReportName
$model   = AdbText shell getprop ro.product.model
$android = AdbText shell getprop ro.build.version.release
$system  = AdbText shell getprop ro.mi.os.version.name
$output  = @("movil: $model · Android $android · $system", "fecha del movil: $(AdbText shell date '+%Y-%m-%d\ %H:%M:%S')")

if ($TrasElAviso) {
  $after   = Get-AppState
  $shown   = @(Adb shell dumpsys notification --noredact |
    Select-String -Pattern ('NotificationRecord\(.*pkg=' + [regex]::Escape($AppPackage))).Count
  $output += Format-State 'CON LA APP CERRADA, TRAS LA HORA DEL AVISO' $after
  $output += "notificaciones de la app en la barra: $shown"
  $output += '--- registro del sistema'
  $output += Get-SystemLog

  $verdict = if ($shown -gt 0) {
    'RESULTADO: el aviso SI ha llegado con la app cerrada.'
  } elseif ($after.Alarms.Count -eq 0 -and $after.Stopped -eq 'true') {
    'RESULTADO: el sistema detuvo la app y borro sus avisos. No ha llegado ninguno.'
  } elseif ($after.Alarms.Count -gt 0) {
    'RESULTADO: los avisos siguen programados pero el de esta hora no se ha mostrado: el sistema no dejo que la alarma despertara a la app (mira el registro de arriba).'
  } else {
    'RESULTADO: no hay avisos programados ni notificacion en la barra.'
  }
} else {
  $before = Get-AppState
  if (-not $before.Running) { Fail 'La app no esta abierta en el movil. Abrela, deja una reserva en pantalla y repite.' }
  if ($before.Alarms.Count -eq 0) {
    $output += Format-State 'CON LA APP ABIERTA' $before
    $output | Set-Content -Path $report -Encoding utf8
    $output | ForEach-Object { Write-Host $_ }
    Fail 'La app no tiene ningun aviso programado en el sistema. Hace falta una reserva sin abrir con mas de 10 minutos por delante.'
  }

  Adb logcat -c | Out-Null
  Write-Host ''
  Write-Host "La app tiene $($before.Alarms.Count) avisos programados."
  Write-Host 'Ahora cierra la app como la cierras normalmente (deslizala fuera de la lista de recientes).'
  if (-not $env:APB_NO_PROMPT) { Read-Host 'Pulsa Intro cuando este cerrada' | Out-Null }
  Start-Sleep -Seconds $SettleSeconds
  $after = Get-AppState

  $output += Format-State 'CON LA APP ABIERTA' $before
  $output += Format-State 'DESPUES DE CERRARLA' $after
  $output += '--- registro del sistema al cerrarla'
  $output += Get-SystemLog

  $verdict = if ($after.Running) {
    'RESULTADO: la app sigue en memoria: no se ha cerrado. Repite cerrandola desde la lista de recientes.'
  } elseif ($after.Alarms.Count -eq 0) {
    "RESULTADO: al cerrar la app el sistema ha borrado sus $($before.Alarms.Count) avisos (detenida: $($after.Stopped)). Con la app cerrada no puede llegar ninguno."
  } elseif ($after.Exact -lt $after.Alarms.Count) {
    "RESULTADO: los avisos sobreviven al cierre ($($after.Alarms.Count)), pero $($after.Alarms.Count - $after.Exact) no son exactos: el sistema puede retrasarlos minutos. Deja la app cerrada y, pasada la hora del siguiente aviso, ejecuta: pwsh -File tool\diagnostico_avisos.ps1 -TrasElAviso"
  } else {
    "RESULTADO: los $($after.Alarms.Count) avisos sobreviven al cierre y son exactos. Deja la app cerrada y, pasada la hora del siguiente aviso, ejecuta: pwsh -File tool\diagnostico_avisos.ps1 -TrasElAviso"
  }
}

$output += ''
$output += $verdict
$output | Set-Content -Path $report -Encoding utf8
Write-Host ''
$output | ForEach-Object { Write-Host $_ }
Write-Host ''
Write-Host "Guardado en $report"
exit 0
