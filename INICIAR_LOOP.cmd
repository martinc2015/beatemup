@echo off
cd /d "%~dp0"
if exist "dev\STOP_LOOP" del "dev\STOP_LOOP"
if exist "dev\loop.lock" (
  echo Loop ya esta corriendo (existe dev\loop.lock). Si no, borra dev\loop.lock.
  exit /b 1
)
start "SombraLoopDashboard" /min python -B dev\dashboard_server.py
start "SombraLoopSupervisor" /min powershell -NoProfile -ExecutionPolicy Bypass -File dev\loop_supervisor.ps1 -DurationMinutes 180 -SleepSeconds 25 -Model opencode/iceman-free
echo Loop iniciado. Dashboard: http://127.0.0.1:8765
