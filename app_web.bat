@echo off
REM Compila la app (version web) y la publica dentro de la API: http://localhost:5159/app/ (y en la red local para el celular)
cd /d "%~dp0mobile"
echo INICIO > "%~dp0app_web.log"
call flutter build web --release --base-href /app/ >> "%~dp0app_web.log" 2>&1
xcopy /E /I /Y /Q build\web "%~dp0backend\CanchaYa.Api\wwwroot\app" >> "%~dp0app_web.log" 2>&1
echo FIN >> "%~dp0app_web.log"
