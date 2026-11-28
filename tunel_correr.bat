@echo off
where cloudflared >nul 2>&1
if errorlevel 1 (
  echo FALTA_CLOUDFLARED: instala con  winget install Cloudflare.cloudflared  y vuelve a abrir tunel.bat > "%~dp0tunel.log"
  exit /b
)
cloudflared tunnel --no-autoupdate --url http://localhost:5159 > "%~dp0tunel.log" 2>&1
