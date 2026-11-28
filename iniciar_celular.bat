@echo off
REM Deja CanchaYa listo para abrir desde el iPhone con un QR:
REM 1) se asegura de que la API este corriendo, 2) instala cloudflared si falta, 3) abre el tunel HTTPS.
cd /d "%~dp0"
set LOG=%~dp0iniciar_celular.log
echo INICIO > "%LOG%"

curl -s -o nul -w "%%{http_code}" http://localhost:5159/api/deportes > "%TEMP%\cy_api.txt" 2>nul
set /p ESTADO=<"%TEMP%\cy_api.txt"
if not "%ESTADO%"=="200" (
  echo API_INICIANDO >> "%LOG%"
  start "CanchaYa API" "%~dp0api.bat"
  timeout /t 15 /nobreak >nul
)
echo API_OK >> "%LOG%"

set CF=
for /f "delims=" %%i in ('where cloudflared 2^>nul') do if not defined CF set "CF=%%i"
if not defined CF if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\cloudflared.exe" set "CF=%LOCALAPPDATA%\Microsoft\WinGet\Links\cloudflared.exe"
if not defined CF if exist "%ProgramFiles(x86)%\cloudflared\cloudflared.exe" set "CF=%ProgramFiles(x86)%\cloudflared\cloudflared.exe"
if not defined CF if exist "%ProgramFiles%\cloudflared\cloudflared.exe" set "CF=%ProgramFiles%\cloudflared\cloudflared.exe"
if not defined CF (
  echo INSTALANDO_CLOUDFLARED >> "%LOG%"
  winget install --id Cloudflare.cloudflared -e --silent --accept-source-agreements --accept-package-agreements >> "%LOG%" 2>&1
  if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\cloudflared.exe" set "CF=%LOCALAPPDATA%\Microsoft\WinGet\Links\cloudflared.exe"
  if exist "%ProgramFiles(x86)%\cloudflared\cloudflared.exe" set "CF=%ProgramFiles(x86)%\cloudflared\cloudflared.exe"
  if exist "%ProgramFiles%\cloudflared\cloudflared.exe" set "CF=%ProgramFiles%\cloudflared\cloudflared.exe"
)
if not defined CF (
  echo CLOUDFLARED_NO_ENCONTRADO >> "%LOG%"
  goto fin
)
echo CF=%CF% >> "%LOG%"
taskkill /IM cloudflared.exe /F >nul 2>&1
timeout /t 1 /nobreak >nul
REM Se borra el registro viejo para no mostrar el enlace del tunel anterior
if exist "%~dp0tunel.log" del /q "%~dp0tunel.log"
if exist "%~dp0LINK_CELULAR.txt" del /q "%~dp0LINK_CELULAR.txt"
start "CanchaYa Tunel (cierra para apagar)" /min cmd /c ""%CF%" tunnel --no-autoupdate --url http://localhost:5159 > "%~dp0tunel.log" 2>&1"
echo TUNEL_INICIADO >> "%LOG%"

REM Espera (hasta 60 s) a que Cloudflare entregue el enlace y lo muestra
echo.
echo  Abriendo el tunel para el celular, espera unos segundos...
set "LINK="
set /a INTENTOS=0
:esperar
timeout /t 2 /nobreak >nul
for /f "delims=" %%u in ('powershell -NoProfile -Command "$m = Select-String -Path '%~dp0tunel.log' -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' -ErrorAction SilentlyContinue | Select-Object -Last 1; if ($m) { $m.Matches[0].Value }"') do set "LINK=%%u"
if defined LINK goto listo
set /a INTENTOS+=1
if %INTENTOS% lss 30 goto esperar
echo SIN_LINK >> "%LOG%"
echo.
echo  No llego el enlace. Revisa tunel.log o vuelve a abrir este archivo.
goto fin

:listo
set "APP=%LINK%/app/"
echo LINK=%APP% >> "%LOG%"
echo %APP%> "%~dp0LINK_CELULAR.txt"
echo %APP%| clip
REM Abre el QR en el navegador de la PC: solo hay que escanearlo con la camara del iPhone
start "" "https://api.qrserver.com/v1/create-qr-code/?size=420x420&margin=20&data=%APP%"
cls
color 0A
echo.
echo  ================================================================
echo.
echo     CANCHAYA ESTA LISTO PARA EL CELULAR
echo.
echo     %APP%
echo.
echo  ================================================================
echo.
echo   - Se abrio un QR en el navegador: escanealo con la camara del iPhone.
echo   - El enlace tambien esta copiado (pegalo en WhatsApp) y en LINK_CELULAR.txt
echo   - Cuentas de prueba: cliente@canchaya.bo / admin@canchaya.bo
echo     contrasena CanchaYa123
echo   - Para apagarlo cierra la ventana "CanchaYa Tunel".
echo     Mientras este abierta, la app esta en internet.
echo.

:fin
echo FIN >> "%LOG%"
pause
