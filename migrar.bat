@echo off
REM Aplica migraciones de la base SIN borrar los datos (cuentas, equipos, reservas) y vuelve a levantar la API
cd /d "%~dp0"
set LOG=%~dp0migrar.log
echo ==== %date% %time% ==== > "%LOG%"
taskkill /FI "WINDOWTITLE eq CanchaYa API*" /T /F >> "%LOG%" 2>&1
taskkill /IM CanchaYa.Api.exe /F >> "%LOG%" 2>&1
timeout /t 2 /nobreak >nul
docker exec -i canchaya-db psql -U postgres -d canchaya -v ON_ERROR_STOP=1 < "%~dp0database\04_migrar_horario_torneo.sql" >> "%LOG%" 2>&1
if errorlevel 1 (
  echo MIGRACION_FALLO >> "%LOG%"
  goto fin
)
dotnet build backend\CanchaYa.Api\CanchaYa.Api.csproj >> "%LOG%" 2>&1
if errorlevel 1 (
  echo BUILD_FAILED >> "%LOG%"
  goto fin
)
echo BUILD_OK >> "%LOG%"
start "CanchaYa API" "%~dp0api.bat"
echo API_STARTED >> "%LOG%"
:fin
echo FIN >> "%LOG%"
