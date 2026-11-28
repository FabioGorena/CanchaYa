@echo off
REM ================================================================
REM  CanchaYa: INICIA TODO con un doble clic
REM  Base de datos (Docker) + API + panel web + tunel para el iPhone
REM ================================================================
cd /d "%~dp0"
title CanchaYa - iniciando
color 0B
set LOG=%~dp0iniciar_todo.log
echo ==== %date% %time% ==== > "%LOG%"
cls
echo.
echo   CanchaYa - iniciando todo. No cierres esta ventana.
echo.

echo   [1/5] Docker...
docker info >nul 2>&1
if errorlevel 1 (
  echo         Abriendo Docker Desktop, puede tardar 1 minuto...
  if exist "%LOCALAPPDATA%\Programs\DockerDesktop\Docker Desktop.exe" start "" "%LOCALAPPDATA%\Programs\DockerDesktop\Docker Desktop.exe"
  if exist "C:\Program Files\Docker\Docker\Docker Desktop.exe" start "" "C:\Program Files\Docker\Docker\Docker Desktop.exe"
  for /l %%i in (1,1,60) do (
    timeout /t 5 /nobreak >nul
    docker info >nul 2>&1 && goto dockerok
  )
  echo DOCKER_ERROR >> "%LOG%"
  echo.
  echo   ERROR: Docker no abrio. Abre Docker Desktop a mano y vuelve a abrir este archivo.
  goto fin
)
:dockerok
echo DOCKER_OK >> "%LOG%"

echo   [2/5] Base de datos...
docker compose up -d >> "%LOG%" 2>&1
for /l %%i in (1,1,30) do (
  timeout /t 2 /nobreak >nul
  docker exec canchaya-db pg_isready -U postgres -d canchaya >nul 2>&1 && goto dbok
)
echo DB_ERROR >> "%LOG%"
echo   ERROR: la base de datos no respondio.
goto fin
:dbok
echo DB_OK >> "%LOG%"

echo   [3/5] API (servidor)...
taskkill /FI "WINDOWTITLE eq CanchaYa API*" /T /F >nul 2>&1
dotnet build backend\CanchaYa.Api\CanchaYa.Api.csproj >> "%LOG%" 2>&1
if errorlevel 1 (
  echo BUILD_ERROR >> "%LOG%"
  echo   ERROR: la API no compilo. Mira iniciar_todo.log
  goto fin
)
start "CanchaYa API" /min "%~dp0api.bat"
set /a N=0
:esperar_api
timeout /t 2 /nobreak >nul
curl -s -o nul -w "%%{http_code}" http://localhost:5159/api/deportes > "%TEMP%\cy_api.txt" 2>nul
set /p ESTADO=<"%TEMP%\cy_api.txt"
if "%ESTADO%"=="200" goto apiok
set /a N+=1
if %N% lss 40 goto esperar_api
echo API_ERROR >> "%LOG%"
echo   ERROR: la API no respondio. Mira api.log
goto fin
:apiok
echo API_OK >> "%LOG%"

echo   [4/5] Panel web (para la PC)...
start "CanchaYa Panel (instalando)" /min cmd /c "%~dp0iniciar_panel.bat"
echo PANEL_OK >> "%LOG%"

echo   [5/5] Tunel para el iPhone...
call "%~dp0iniciar_celular.bat"
exit /b

:fin
echo FIN >> "%LOG%"
echo.
pause
