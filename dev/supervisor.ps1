param(
  [int]$MaxRuns = 20,
  [int]$SleepSeconds = 10
)
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
$log = Join-Path $root "evidencias\ninjas\supervisor.log"
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
for ($i=1; $i -le $MaxRuns; $i++) {
  $ts = Get-Date -Format o
  Add-Content -Path $log -Value "[$ts] run $i start"
  # Resume-friendly cycle: run small QA/dev batch; if it fails, record and continue.
  python -B (Join-Path $root "dev/ciclo.py") (1 + ($i-1)*10) ($i*10) >> $log 2>&1
  Add-Content -Path $log -Value "[$ts] run $i exit=$LASTEXITCODE"
  Start-Sleep -Seconds $SleepSeconds
}
