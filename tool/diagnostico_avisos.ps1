# tool/diagnostico_avisos.ps1
#
# Mide si los avisos de vencimiento saltan a su hora con la app cerrada en el
# movil conectado por USB. No cambia nada en el movil: solo lee.
#
#   pwsh -File tool\diagnostico_avisos.ps1
#       Con la app abierta y una reserva con mas de 10 minutos por delante.
#       Apunta a que hora tiene la app programado cada aviso, pide cerrar la
#       app como se cierra normalmente y mira que queda de ellos.
#
#   pwsh -File tool\diagnostico_avisos.ps1 -TrasElAviso
#       Despues de la hora de los avisos (el movil puede haber estado sin
#       cable y con la pantalla apagada): compara la hora a la que el sistema
#       mostro cada aviso con la hora a la que estaba programado.
#
# Lo deja todo en build\diagnostico_avisos\ y muestra el resumen al final de
# la salida, para copiarlo.
#
# Codigos de salida: 0 diagnostico hecho, 1 error (motivo en stderr).

param(
  [switch]$TrasElAviso
)

$AppPackage       = 'com.r3recymed.aparcabicis.palma'
$OutputDir        = Join-Path $PSScriptRoot '..\build\diagnostico_avisos'
$ReportName       = if ($TrasElAviso) { 'tras_el_aviso.txt' } else { 'al_cerrar.txt' }
$ScheduleName     = 'programados.txt'
$SettleSeconds    = 8
$MaxLogLines      = 25
$MaxLogLineLength = 220
# Hasta cuanto retraso se considera que un aviso ha llegado «a su hora».
$OnTimeSeconds    = 60
# Un aviso puede mostrarse un instante antes de la hora apuntada.
$EarlySeconds     = 5
# Operacion de permisos propia de Xiaomi: «Inicio automatico».
$MiuiAutoStartOp  = '10008'
# Lo que el sistema escribe cuando mata una app, borra sus alarmas, no deja
# que una alarma la despierte, o la despierta.
$LogPattern       = 'Force stopping|SwipeUpClean|Unable to launch app|Background execution not allowed|MIUILOG- Reject|ScheduledNotificationReceiver|not allowed to start|stopped state|Start proc \d+:'
# Ruido que menciona a la app sin decir nada de los avisos.
$LogNoise         = 'adbd|artd|I/flutter|MiuiBubbleSettings|Zygote|RENDER_TURBO'
# Lineas que nunca deben salir del equipo.
$SecretPattern    = 'AIza|Bearer|[\w.+-]+@[\w-]+\.[\w.-]+|password|contrase|access_?token|refresh_?token'
$AdbPath          = if ($env:APB_ADB) { $env:APB_ADB } else {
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

function Format-Clock([long]$EpochMs) {
  return [DateTimeOffset]::FromUnixTimeMilliseconds($EpochMs).ToLocalTime().ToString('HH:mm:ss')
}

# Alarmas del sistema que pertenecen a la app. Cada una es una linea
# «Alarm{... origWhen <ms> ... paquete}» seguida de sus detalles.
function Get-AppAlarms {
  $alarms  = @()
  $current = $null
  foreach ($line in (Adb shell dumpsys alarm)) {
    $text = "$line"
    if ($text -match 'Alarm\{') {
      if ($current) { $alarms += $current; $current = $null }
      if ($text -match ('Alarm\{[^}]*origWhen (\d+)[^}]*\s' + [regex]::Escape($AppPackage) + '\}')) {
        $current = [pscustomobject]@{ When = [long]$Matches[1]; Window = $null; Reason = $null }
      }
      continue
    }
    if (-not $current) { continue }
    if ($text -match '\bwindow=(\S+)')         { $current.Window = $Matches[1] }
    if ($text -match 'exactAllowReason=(\S+)') { $current.Reason = $Matches[1] }
  }
  if ($current) { $alarms += $current }
  return ,@($alarms | Sort-Object When)
}

# Avisos de la app que el sistema tiene en la barra, con la hora a la que
# los mostro.
function Get-ShownNotifications {
  $shown   = @{}
  $current = $null
  foreach ($line in (Adb shell dumpsys notification --noredact)) {
    $text = "$line"
    if ($text -match 'NotificationRecord\(') {
      $current = $null
      if ($text -match ('pkg=' + [regex]::Escape($AppPackage) + '\b.*?\bid=(\d+)')) {
        $current = [int]$Matches[1]
        if (-not $shown.ContainsKey($current)) { $shown[$current] = [long]0 }
      }
      continue
    }
    if ($null -ne $current -and $text -match 'mCreationTimeMs=(\d+)') { $shown[$current] = [long]$Matches[1] }
  }
  return ,@($shown.GetEnumerator() |
    ForEach-Object { [pscustomobject]@{ Id = $_.Key; ShownAt = $_.Value } } |
    Sort-Object ShownAt)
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
    $lines += "  aviso a las $(Format-Clock $alarm.When) · ventana $($alarm.Window) · $($alarm.Reason)"
  }
  return $lines
}

function Get-SystemLog {
  $package = [regex]::Escape($AppPackage)
  return Adb logcat -d -v time |
    Where-Object { $_ -match $package -and $_ -match $LogPattern -and $_ -notmatch $LogNoise -and $_ -notmatch $SecretPattern } |
    Select-Object -Last $MaxLogLines |
    ForEach-Object { if ("$_".Length -gt $MaxLogLineLength) { "$_".Substring(0, $MaxLogLineLength) } else { "$_" } }
}

if (-not (Test-Path $AdbPath)) { Fail "No encuentro adb en $AdbPath" }
$state = (& $AdbPath get-state 2>&1 | Out-String).Trim()
if ($state -ne 'device') { Fail "No hay un movil conectado y autorizado (adb dice: $state)" }
$installed = AdbText shell pm path $AppPackage
if ($installed -notmatch '^package:') { Fail "El movil no tiene instalada $AppPackage" }

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$report   = Join-Path $OutputDir $ReportName
$schedule = Join-Path $OutputDir $ScheduleName
$model    = AdbText shell getprop ro.product.model
$android  = AdbText shell getprop ro.build.version.release
$system   = AdbText shell getprop ro.mi.os.version.name
$nowMs    = [long](AdbText shell date +%s) * 1000
$header   = "movil: $model · Android $android · $system · hora del movil $(Format-Clock $nowMs)"
$summary  = @()

if ($TrasElAviso) {
  $after  = Get-AppState
  $shown  = Get-ShownNotifications
  $log    = @('--- registro del sistema') + @(Get-SystemLog)
  $summary += Format-State 'ESTADO ACTUAL' $after
  $summary += "--- avisos en la barra del movil: $($shown.Count)"
  foreach ($item in $shown) {
    $summary += "  aviso $($item.Id) mostrado a las $(if ($item.ShownAt -gt 0) { Format-Clock $item.ShownAt } else { 'hora desconocida' })"
  }

  if (Test-Path $schedule) {
    $planned = @(Get-Content -Path $schedule | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [long]$_ })
    $free    = [System.Collections.ArrayList]@($shown | Where-Object { $_.ShownAt -gt 0 })
    $late    = 0
    $missing = 0
    $onTime  = 0
    $summary += '--- cada aviso programado frente a la hora a la que se mostro'
    foreach ($when in $planned) {
      if ($when -gt $nowMs) { $summary += "  $(Format-Clock $when): aun no toca"; continue }
      $match = $free | Where-Object { $_.ShownAt -ge ($when - $EarlySeconds * 1000) } | Select-Object -First 1
      if (-not $match) { $missing++; $summary += "  $(Format-Clock $when): NO se ha mostrado"; continue }
      $free.Remove($match)
      $delay = [math]::Round(($match.ShownAt - $when) / 1000)
      if ($delay -le $OnTimeSeconds) { $onTime++ } else { $late++ }
      $summary += "  $(Format-Clock $when): mostrado a las $(Format-Clock $match.ShownAt) (retraso: $delay s)"
    }
    $verdict = if ($missing -eq 0 -and $late -eq 0 -and $onTime -gt 0) {
      "RESULTADO: los $onTime avisos que tocaban han llegado a su hora."
    } elseif ($onTime + $late + $missing -eq 0) {
      'RESULTADO: todavia no ha llegado la hora de ningun aviso. Repite mas tarde.'
    } else {
      "RESULTADO: a su hora $onTime, con retraso $late, sin mostrar $missing. (Un aviso descartado a mano de la barra cuenta como sin mostrar.)"
    }
  } else {
    $verdict = if ($shown.Count -gt 0) {
      'RESULTADO: hay avisos en la barra, pero no se apuntaron sus horas: ejecuta antes el script sin -TrasElAviso para poder medir el retraso.'
    } else {
      'RESULTADO: no hay ningun aviso de la app en la barra.'
    }
  }
} else {
  $before = Get-AppState
  if (-not $before.Running) { Fail 'La app no esta abierta en el movil. Abrela, deja una reserva en pantalla y repite.' }
  if ($before.Alarms.Count -eq 0) {
    Format-State 'CON LA APP ABIERTA' $before | ForEach-Object { Write-Host $_ }
    Fail 'La app no tiene ningun aviso programado en el sistema. Hace falta una reserva sin abrir con mas de 10 minutos por delante.'
  }
  $before.Alarms | ForEach-Object { "$($_.When)" } | Set-Content -Path $schedule -Encoding ascii

  Adb logcat -c | Out-Null
  Write-Host ''
  Write-Host "La app tiene $($before.Alarms.Count) avisos programados."
  Write-Host 'Ahora cierra la app como la cierras normalmente (deslizala fuera de la lista de recientes).'
  if (-not $env:APB_NO_PROMPT) { Read-Host 'Pulsa Intro cuando este cerrada' | Out-Null }
  Start-Sleep -Seconds $SettleSeconds
  $after = Get-AppState
  $last  = Format-Clock (($before.Alarms | Select-Object -Last 1).When)

  $log      = @('--- registro del sistema al cerrarla') + @(Get-SystemLog)
  $summary += Format-State 'CON LA APP ABIERTA' $before
  $summary += Format-State 'DESPUES DE CERRARLA' $after

  $next = "Desconecta el cable, apaga la pantalla y no abras la app ni borres sus avisos hasta pasada la hora de los que quieras medir (el ultimo, a las $last, coincide con el vencimiento). Despues conecta el cable y ejecuta: pwsh -File tool\diagnostico_avisos.ps1 -TrasElAviso"
  $verdict = if ($after.Running) {
    'RESULTADO: la app sigue en memoria: no se ha cerrado. Repite cerrandola desde la lista de recientes.'
  } elseif ($after.Alarms.Count -eq 0) {
    "RESULTADO: al cerrar la app el sistema ha borrado sus $($before.Alarms.Count) avisos (detenida: $($after.Stopped)). Con la app cerrada no puede llegar ninguno."
  } elseif ($after.Exact -lt $after.Alarms.Count) {
    "RESULTADO: los avisos sobreviven al cierre ($($after.Alarms.Count)), pero $($after.Alarms.Count - $after.Exact) no son exactos: el sistema puede retrasarlos minutos. $next"
  } else {
    "RESULTADO: los $($after.Alarms.Count) avisos sobreviven al cierre y son exactos. $next"
  }
}

# El resumen va al final: es lo que queda a la vista en la terminal.
$output = @($header) + $log + $summary + @('', $verdict)
$output | Set-Content -Path $report -Encoding utf8
Write-Host ''
$output | ForEach-Object { Write-Host $_ }
Write-Host ''
Write-Host "Guardado en $report"
exit 0
