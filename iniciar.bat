@echo off
REM ===== CanchaYa: levanta la base de datos (Docker), compila y ejecuta la API =====
cd /d "%~dp0"
set LOG=%~dp0iniciar.log
echo ==== %date% %time% ==== > "%LOG%"

echo [1/5] Verificando .NET...
where dotnet >> "%LOG%" 2>&1
dotnet --list-sdks >> "%LOG%" 2>&1

echo [2/5] Verificando Docker...
docker info >nul 2>&1
if errorlevel 1 (
  echo Iniciando Docker Desktop, espera...
  echo Docker no estaba corriendo, iniciando Docker Desktop >> "%LOG%"
  if exist "%LOCALAPPDATA%\Programs\DockerDesktop\Docker Desktop.exe" start "" "%LOCALAPPDATA%\Programs\DockerDesktop\Docker Desktop.exe"
  if exist "C:\Program Files\Docker\Docker\Docker Desktop.exe" start "" "C:\Program Files\Docker\Docker\Docker Desktop.exe"
  for /l %%i in (1,1,60) do (
    timeout /t 5 /nobreak >nul
    docker info >nul 2>&1 && goto dockerok
  )
  echo ERROR: Docker no inicio >> "%LOG%"
  goto fin
)
:dockerok
echo DOCKER_OK >> "%LOG%"

echo [3/5] Levantando PostgreSQL con los datos de prueba...
docker compose up -d >> "%LOG%" 2>&1
for /l %%i in (1,1,30) do (
  timeout /t 2 /nobreak >nul
  docker exec canchaya-db pg_isready -U postgres -d canchaya >nul 2>&1 && goto dbok
)
echo ERROR: PostgreSQL no respondio >> "%LOG%"
goto fin
:dbok
timeout /t 3 /nobreak >nul
echo DB_OK >> "%LOG%"
docker exec canchaya-db psql -U postgres -d canchaya -tAc "select count(*) from information_schema.tables where table_schema='public'" >> "%LOG%" 2>&1

echo [4/5] Compilando la API...
dotnet build backend\CanchaYa.Api\CanchaYa.Api.csproj >> "%LOG%" 2>&1
if errorlevel 1 (
  echo BUILD_FAILED >> "%LOG%"
  goto fin
)
echo BUILD_OK >> "%LOG%"

echo [5/5] Ejecutando la API en http://localhost:5159/swagger ...
start "CanchaYa API" "%~dp0api.bat"
echo API_STARTED >> "%LOG%"

:fin
echo FIN >> "%LOG%"
