@echo off
cd /d "%~dp0"
echo stop> dev\STOP_LOOP
echo Senal de parada enviada. El supervisor terminara el ciclo actual.
