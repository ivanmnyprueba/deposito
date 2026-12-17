@echo off
rem Doble clic una vez: programa el respaldo cada 10 minutos.
set SCRIPT=%~dp0respaldo.ps1
schtasks /Create /F /SC MINUTE /MO 10 /TN "Deposito respaldo GitHub" /TR "powershell -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File \"%SCRIPT%\""
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
echo.
echo Listo. Cada 10 minutos se sube una copia a la rama respaldo-pc.
echo Para sacarlo: schtasks /Delete /TN "Deposito respaldo GitHub" /F
pause
