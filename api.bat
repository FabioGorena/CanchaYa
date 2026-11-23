@echo off
cd /d "%~dp0backend\CanchaYa.Api"
echo API en http://localhost:5159/swagger y en la red local (para el celular). Cierra esta ventana para detenerla.
dotnet run --no-build --launch-profile http -- --urls http://0.0.0.0:5159 > "%~dp0api.log" 2>&1
