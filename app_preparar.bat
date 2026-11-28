@echo off
REM Prepara la app Flutter: crea las plataformas (Android, iOS, web, Windows), instala paquetes y revisa el codigo
cd /d "%~dp0mobile"
echo INICIO > "%~dp0app_preparar.log"
if not exist android (
  call flutter create --org bo.canchaya --project-name canchaya --platforms android,ios,web,windows . >> "%~dp0app_preparar.log" 2>&1
  if exist test\widget_test.dart del test\widget_test.dart
)
echo CREATE_OK >> "%~dp0app_preparar.log"
call flutter pub add http shared_preferences flutter_map latlong2 qr_flutter image_picker mobile_scanner url_launcher signalr_netcore google_fonts geolocator >> "%~dp0app_preparar.log" 2>&1
echo PUB_OK >> "%~dp0app_preparar.log"
call flutter analyze > "%~dp0app_analyze.log" 2>&1
echo FIN >> "%~dp0app_preparar.log"
