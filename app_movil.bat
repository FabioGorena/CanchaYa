@echo off
REM Abre la app en modo desarrollo (recarga en caliente) en http://localhost:5300
cd /d "%~dp0mobile"
start "CanchaYa App" cmd /k "flutter run -d web-server --web-port 5300 --web-hostname localhost --dart-define=API=http://localhost:5159"
