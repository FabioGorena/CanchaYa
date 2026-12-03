@echo off
REM ================================================================
REM  CanchaYa: aplica los ultimos cambios y levanta todo
REM  Docker + migracion 04 (sin borrar datos) + API + app web + panel + tunel
REM  El avance queda en levantar.log
REM ================================================================
cd /d "%~dp0"
title CanchaYa - actualizando y levantando
set LOG=%~dp0levantar.log
echo ==== %date% %time% ==== > "%LOG%"

docker info >nul 2>&1
if errorlevel 1 (
  echo DOCKER_ABRIENDO >> "%LOG%"
  if exist "%LOCALAPPDATA%\Programs\DockerDesktop\Docker Desktop.exe" start "" "%LOCALAPPDATA%\Programs\DockerDesktop\Docker Desktop.exe"
  for /l %%i in (1,1,60) do (
    timeout /t 5 /nobreak >nul
    docker info >nul 2>&1 && goto dockerok
  )
  echo DOCKER_ERROR >> "%LOG%"
  goto fin
)
:dockerok
echo DOCKER_OK >> "%LOG%"
docker compose up -d >> "%LOG%" 2>&1
for /l %%i in (1,1,30) do (
  timeout /t 2 /nobreak >nul
  docker exec canchaya-db pg_isready -U postgres -d canchaya >nul 2>&1 && goto dbok
)
echo DB_ERROR >> "%LOG%"
goto fin
:dbok
echo DB_OK >> "%LOG%"

echo ---- migracion 04 >> "%LOG%"
docker exec -i canchaya-db psql -U postgres -d canchaya -v ON_ERROR_STOP=1 < "%~dp0database\04_migrar_horario_torneo.sql" >> "%LOG%" 2>&1
if errorlevel 1 ( echo MIGRACION_FALLO >> "%LOG%" & goto fin )
echo ---- migracion 05 >> "%LOG%"
docker exec -i canchaya-db psql -U postgres -d canchaya -v ON_ERROR_STOP=1 < "%~dp0database\05_migrar_ocupacion_mitades.sql" >> "%LOG%" 2>&1
if errorlevel 1 ( echo MIGRACION_FALLO >> "%LOG%" & goto fin )

echo ---- API >> "%LOG%"
taskkill /FI "WINDOWTITLE eq CanchaYa API*" /T /F >nul 2>&1
taskkill /IM CanchaYa.Api.exe /F >nul 2>&1
timeout /t 2 /nobreak >nul
dotnet build backend\CanchaYa.Api\CanchaYa.Api.csproj -nologo -v q >> "%LOG%" 2>&1
if errorlevel 1 ( echo BUILD_ERROR >> "%LOG%" & goto fin )
echo BUILD_OK >> "%LOG%"
start "CanchaYa API" /min "%~dp0api.bat"

echo ---- app web (Flutter) >> "%LOG%"
call "%~dp0app_web.bat"
findstr /C:"Built build" "%~dp0app_web.log" >nul && (echo APP_WEB_OK >> "%LOG%") || (echo APP_WEB_ERROR >> "%LOG%")

echo ---- panel >> "%LOG%"
start "CanchaYa Panel (instalando)" /min cmd /c "%~dp0iniciar_panel.bat"
echo PANEL_INICIADO >> "%LOG%"

set /a N=0
:esperar_api
timeout /t 2 /nobreak >nul
curl -s -o nul -w "%%{http_code}" http://localhost:5159/api/deportes > "%TEMP%\cy_api.txt" 2>nul
set /p ESTADO=<"%TEMP%\cy_api.txt"
if "%ESTADO%"=="200" goto apiok
set /a N+=1
if %N% lss 40 goto esperar_api
echo API_ERROR >> "%LOG%"
goto fin
:apiok
echo API_OK >> "%LOG%"

echo ---- tunel >> "%LOG%"
start "CanchaYa celular" /min cmd /c "echo.| "%~dp0iniciar_celular.bat""
echo TUNEL_INICIADO >> "%LOG%"
:fin
echo FIN >> "%LOG%"
