@echo off
REM Aplica las migraciones pendientes (sin borrar datos), recompila la API y la reinicia.
REM No toca el tunel: el enlace del celular sigue igual. Avance en actualizar_api.log
cd /d "%~dp0"
set LOG=%~dp0actualizar_api.log
echo ==== %date% %time% ==== > "%LOG%"
for %%m in (04_migrar_horario_torneo 05_migrar_ocupacion_mitades) do (
  echo ---- %%m >> "%LOG%"
  docker exec -i canchaya-db psql -U postgres -d canchaya -v ON_ERROR_STOP=1 < "%~dp0database\%%m.sql" >> "%LOG%" 2>&1
)
taskkill /FI "WINDOWTITLE eq CanchaYa API*" /T /F >nul 2>&1
taskkill /IM CanchaYa.Api.exe /F >nul 2>&1
timeout /t 2 /nobreak >nul
dotnet build backend\CanchaYa.Api\CanchaYa.Api.csproj -nologo -v q >> "%LOG%" 2>&1
if errorlevel 1 ( echo BUILD_ERROR >> "%LOG%" & goto fin )
echo BUILD_OK >> "%LOG%"
start "CanchaYa API" /min "%~dp0api.bat"
set /a N=0
:esperar
timeout /t 2 /nobreak >nul
curl -s -o nul -w "%%{http_code}" http://localhost:5159/api/deportes > "%TEMP%\cy_api.txt" 2>nul
set /p ESTADO=<"%TEMP%\cy_api.txt"
if "%ESTADO%"=="200" ( echo API_OK >> "%LOG%" & goto fin )
set /a N+=1
if %N% lss 40 goto esperar
echo API_ERROR >> "%LOG%"
:fin
echo FIN >> "%LOG%"
