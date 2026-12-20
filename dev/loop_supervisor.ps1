param(
  [int]$DurationMinutes = 180,
  [int]$SleepSeconds = 25,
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
  # Real dev iteration (local worker) - always runs, no external provider needed
  try {
    $out = & python -B (Join-Path $dev 'loop_worker.py') 2>&1 | Out-String
    Add-Content $log "[$(Get-Date -Format o)] worker#$iter $out"
  } catch {
    Add-Content $log "[$(Get-Date -Format o)] worker#$iter error $_"
  }
  # Every 10th iteration, optionally invoke OpenCode agent for a higher-level pass (best effort, timeout, respects limits)
  if (($iter % 10) -eq 0 -and (Get-Command opencode -ErrorAction SilentlyContinue)) {
    if (Test-Path $stop) { break }
    try {
      $prompt = "Continua el desarrollo de tortugas/beatemup. Lee dev/loop_state.json y PROGRESO.md. Haz UNA mejora real (grafica/audio/contenido/combate segun prioridad), ejecuta QA, actualiza PROGRESO.md y dev/loop_state.json. No toques otros procesos. No hagas push."
      $p = Start-Process -FilePath "opencode" -ArgumentList @("run","--model",$Model,$prompt) -WorkingDirectory $root -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $root "evidencias\ninjas\loop\oc_out.txt") -RedirectStandardError (Join-Path $root "evidencias\ninjas\loop\oc_err.txt")
      $waited = $p.WaitForExit(180000)
      if (-not $waited) { try { $p.Kill() } catch {}; Add-Content $log "[$(Get-Date -Format o)] opencode#$iter timeout" }
      else { Add-Content $log "[$(Get-Date -Format o)] opencode#$iter exit=$($p.ExitCode)" }
    } catch {
      Add-Content $log "[$(Get-Date -Format o)] opencode#$iter error $_"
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


