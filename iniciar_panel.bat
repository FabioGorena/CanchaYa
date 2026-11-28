@echo off
REM Levanta el panel web (React + Vite) en http://localhost:5173 (o el siguiente puerto libre)
cd /d "%~dp0web"
taskkill /FI "WINDOWTITLE eq CanchaYa Panel*" /T /F >/dev/null 2>&1
echo Node: > "%~dp0panel.log"
node -v >> "%~dp0panel.log" 2>&1
call npm install --no-audit --no-fund >> "%~dp0panel.log" 2>&1
echo INSTALL_OK >> "%~dp0panel.log"
start "CanchaYa Panel" cmd /k "npm run dev"
