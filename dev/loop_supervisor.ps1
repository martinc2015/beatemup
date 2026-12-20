param(
  [int]$DurationMinutes = 175,
  [int]$SleepSeconds = 20,
  [string]$Model = 'opencode/iceman-free'
)
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$dev = Join-Path $root 'dev'
$lock = Join-Path $dev 'loop.lock'
$stop = Join-Path $dev 'STOP_LOOP'
$log = Join-Path $root 'evidencias\ninjas\loop\supervisor.log'
$state = Join-Path $dev 'loop_state.json'
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
if (Test-Path $stop) { Remove-Item $stop -Force }
if (Test-Path $lock) { Add-Content $log "[$(Get-Date -Format o)] lock exists, exiting"; exit 0 }
Set-Content $lock "pid=$PID started=$(Get-Date -Format o)"

# Start dashboard if not already listening
$portUp = $false
try { $tcp = New-Object Net.Sockets.TcpClient('127.0.0.1',8765); $portUp=$tcp.Connected; $tcp.Close() } catch {}
if (-not $portUp) {
  Start-Process -FilePath "python" -ArgumentList "-B","dev/dashboard_server.py" -WorkingDirectory $root -WindowStyle Hidden
  Add-Content $log "[$(Get-Date -Format o)] dashboard started"
}

$end = (Get-Date).AddMinutes($DurationMinutes)
$iter = 0
Add-Content $log "[$(Get-Date -Format o)] supervisor start pid=$PID until=$end model=$Model"
while ((Get-Date) -lt $end) {
  if (Test-Path $stop) { Add-Content $log "[$(Get-Date -Format o)] stop requested"; break }
  $iter++

  $icemanOk = $false
  # Every iteration: attempt Iceman Free for an intelligent dev+QA pass (respects limits via timeout/backoff)
  if (Get-Command opencode -ErrorAction SilentlyContinue) {
    try {
      $prompt = "Lee PROGRESO.md y dev/loop_state.json en $root. Hace UNA iteracion real de desarrollo (no solo testing) en Sombra del Eclipse: 40% grafica/sprites/escenarios/animaciones, 30% musica/SFX, 20% contenido/enemigos/jefes, 10% pulido combate. Cambio concreto, conserva baselines, valida con QA, manten 120 FPS, no toques otros procesos, actualiza dev/loop_state.json y PROGRESO.md, no push."
      $out = Join-Path $root "evidencias\ninjas\loop\oc_out.txt"
      $err = Join-Path $root "evidencias\ninjas\loop\oc_err.txt"
      $ocExe = (Get-Command opencode.cmd -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source)
      if (-not $ocExe) { $ocExe = (Get-Command opencode -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source) }
      $p = Start-Process -FilePath "cmd.exe" -ArgumentList @("/c","`"$ocExe`"","run","--model",$Model,$prompt) -WorkingDirectory $root -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
      $waited = $p.WaitForExit(900000)
      if (-not $waited) {
        try { $p.Kill() } catch {}
        Add-Content $log "[$(Get-Date -Format o)] opencode#$iter timeout"
      } else {
        $exit = $p.ExitCode
        $tail = ""
        if (Test-Path $err) { $tail = (Get-Content $err -Tail 5 | Out-String) }
        Add-Content $log "[$(Get-Date -Format o)] opencode#$iter exit=$exit $tail"
        if ($exit -eq 0) { $icemanOk = $true } else { Start-Sleep -Seconds 15 }
      }
    } catch {
      Add-Content $log "[$(Get-Date -Format o)] opencode#$iter error $_"
      Start-Sleep -Seconds 15
    }
  }

  # Fallback local worker when Iceman unavailable/limited/fails - still real dev+QA
  if (-not $icemanOk) {
    try {
      $out = & python -B (Join-Path $dev 'loop_worker.py') 2>&1 | Out-String
      Add-Content $log "[$(Get-Date -Format o)] worker#$iter $out"
    } catch {
      Add-Content $log "[$(Get-Date -Format o)] worker#$iter error $_"
    }
  }

  Start-Sleep -Seconds $SleepSeconds
}

# Final checks + build + publish when time window ends
try {
  Add-Content $log "[$(Get-Date -Format o)] final checks"
  & python -B (Join-Path $root 'dev/regresion.py') combat jump boss1 regenterain campaign 2>&1 | Out-String | Add-Content $log
  $godot = "C:\Users\castr\AppData\Local\Temp\tortugas-godot\Godot_v4.7.2-stable_win64_console.exe"
  if (Test-Path $godot) {
    & $godot --headless --path (Join-Path $root 'ninja') --export-release "Windows x64" "../dist/Sombra del Eclipse.exe" 2>&1 | Out-String | Add-Content $log
    & $godot --headless --path (Join-Path $root 'ninja') --export-release "Web" "../docs/index.html" 2>&1 | Out-String | Add-Content $log
  }
  Set-Location $root
  & git add PROGRESO.md dev/loop_state.json ninja/src ninja/assets/scenery ninja/assets/audio docs/index.html docs/index.pck 2>&1 | Out-String | Add-Content $log
  $st = & git status --short 2>&1 | Out-String
  if ($st.Trim().Length -gt 0) {
    & git commit -m "Loop autonómo: mejoras gráficas/audio/contenido y QA" 2>&1 | Out-String | Add-Content $log
    & git push origin main 2>&1 | Out-String | Add-Content $log
  } else {
    Add-Content $log "[$(Get-Date -Format o)] no changes to commit"
  }
} catch { Add-Content $log "[$(Get-Date -Format o)] final error $_" }
Remove-Item $lock -Force -ErrorAction SilentlyContinue
Add-Content $log "[$(Get-Date -Format o)] supervisor end"


