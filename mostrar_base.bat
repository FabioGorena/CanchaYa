@echo off
cd /d "%~dp0"
echo ===== TABLAS DE LA BASE (deben ser 19) =====
docker exec canchaya-db psql -U postgres -d canchaya -c "\dt"
pause
echo ===== ESTRUCTURA DE LA TABLA OCUPACION (ver el EXCLUDE al final) =====
docker exec canchaya-db psql -U postgres -d canchaya -c "\d ocupacion"
pause
echo ===== DEMO: RESERVAS QUE SE CRUZAN =====
docker exec -i canchaya-db psql -U postgres -d canchaya < database\demo\demo_choque.sql
pause
