@echo off
REM Deja la app lista para abrirla desde el celular (misma red Wi-Fi que esta PC):
REM   1) version web en  http://IP:5159/app/
REM   2) APK de Android en http://IP:5159/descargas/CanchaYa.apk
cd /d "%~dp0"
set LOG=%~dp0celular.log
echo INICIO > "%LOG%"
for /f "usebackq delims=" %%i in (`powershell -NoProfile -Command "(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -ne $null -and $_.NetAdapter.Status -eq 'Up' } | Select-Object -First 1).IPv4Address.IPAddress"`) do set IP=%%i
echo IP=%IP%>> "%LOG%"
cd mobile
call flutter build web --release --base-href /app/ >> "%LOG%" 2>&1
xcopy /E /I /Y /Q build\web "%~dp0backend\CanchaYa.Api\wwwroot\app" >> "%LOG%" 2>&1
echo WEB_OK >> "%LOG%"
call flutter build apk --release --dart-define=API=http://%IP%:5159 >> "%LOG%" 2>&1
if exist build\app\outputs\flutter-apk\app-release.apk (
  if not exist "%~dp0backend\CanchaYa.Api\wwwroot\descargas" mkdir "%~dp0backend\CanchaYa.Api\wwwroot\descargas"
  copy /Y build\app\outputs\flutter-apk\app-release.apk "%~dp0backend\CanchaYa.Api\wwwroot\descargas\CanchaYa.apk" >> "%LOG%" 2>&1
  copy /Y build\app\outputs\flutter-apk\app-release.apk "%~dp0CanchaYa.apk" >> "%LOG%" 2>&1
  echo APK_OK >> "%LOG%"
) else (
  echo APK_FALLO >> "%LOG%"
)
echo URL_WEB=http://%IP%:5159/app/>> "%LOG%"
echo URL_APK=http://%IP%:5159/descargas/CanchaYa.apk>> "%LOG%"
echo FIN >> "%LOG%"
