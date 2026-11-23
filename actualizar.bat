@echo off
REM Detiene la API, recrea la base con el esquema nuevo, compila y vuelve a levantar la API
cd /d "%~dp0"
set LOG=%~dp0actualizar.log
echo ==== %date% %time% ==== > "%LOG%"
taskkill /FI "WINDOWTITLE eq CanchaYa API*" /T /F >> "%LOG%" 2>&1
taskkill /IM CanchaYa.Api.exe /F >> "%LOG%" 2>&1
timeout /t 2 /nobreak >nul
docker compose down -v >> "%LOG%" 2>&1
docker compose up -d >> "%LOG%" 2>&1
for /l %%i in (1,1,30) do (
  timeout /t 2 /nobreak >nul
  docker exec canchaya-db pg_isready -U postgres -d canchaya >nul 2>&1 && goto dbok
)
echo ERROR_DB >> "%LOG%"
goto fin
:dbok
timeout /t 4 /nobreak >nul
echo DB_OK >> "%LOG%"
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
