# CanchaYa · App móvil (Flutter)

**Un solo código para Android, iOS y web.** Flutter compila este mismo proyecto
a una app nativa de Android (.apk/.aab), de iOS (.ipa) y a una página web.

## Correr en la PC

Con la API levantada (`iniciar.bat`), doble clic en `app_movil.bat` en la carpeta raíz.
Abre la app en http://localhost:5300 (versión web, la misma que en el teléfono).

Otras formas, desde esta carpeta:

| Dónde | Comando |
|---|---|
| Navegador | `flutter run -d edge` |
| Emulador Android | `flutter run -d emulator-5554` (usa la API en 10.0.2.2:5159) |
| Teléfono Android por USB | `flutter run --dart-define=API=http://IP_DE_TU_PC:5159` |
| APK para instalar | `flutter build apk --dart-define=API=https://tu-api.com` |
| iOS | `flutter build ipa` (necesita una Mac o un servicio como Codemagic) |

## Pantallas

- Acceso: entrar o crear cuenta.
- Explorar: mapa (OpenStreetMap) con los complejos, filtro por deporte y lista.
- Complejo: día y hora, plano con el estado de cada cancha, reserva con horas libres.
- Reserva: cuenta regresiva de 10 min, QR de cobro, subir comprobante y ticket con QR para el check-in.
- Mis reservas y perfil (inasistencias y notificaciones).
