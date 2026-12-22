# 05 — Plan de desarrollo por fases

Reglas de ejecución (para el agente de código en VSCode):
- Una fase no empieza hasta que la anterior cumple su **Definition of Done (DoD)**.
- DoD común: `flutter analyze` sin warnings, tests de la fase en verde, commit por tarea `feat|fix|refactor(fase-N): …`, checkbox marcado aquí.
- Cada fase es demostrable en el emulador al terminar.

---

## FASE 0 — Limpieza, flavors e i18n base (app)
Objetivo: base limpia, multi-ciudad y sin literales de texto.
1. [x] Eliminar código muerto de `main_screen.dart` (`_HistoryTab`, `_ProfileTab`, `_SettingsTab`); sacar `lib/prueba.md` a `docs/`.
2. [x] Renombrar dominio: `BikeStation`→`Parking`, pantallas/rutas/textos "estación"→"aparcamiento".
3. [x] **Flavors**: `CityConfig` + `lib/config/cities/` (flavor `demo` con los 8 parkings de Madrid como seed), productFlavors Android + schemes iOS, `--dart-define=CITY=`. Cero referencias a ciudad fuera de config. _(schemes iOS pendientes: requieren macOS/Xcode; ver docs/FLAVORS.md)_
4. [x] **i18n**: activar `flutter gen-l10n`, extraer TODOS los textos a `app_es.arb` y crear `app_ca.arb` (valencià) con claves completas (traducción inicial es→ca revisable). _(capa de vistas 100% localizada, 332 claves; los mensajes de validación de los providers y de helpers se difieren a fase 1, cuando pasan a repositorios/códigos de error)_
5. [x] Copiar `specs/` al repo + `CLAUDE.md` en raíz; lints estrictos y corregir avisos. _(specs/ y CLAUDE.md ya presentes; analyze "No issues found!"; añadidas reglas estrictas)_

**DoD:** app compila por flavor (`demo`), funciona igual que antes, sin literales de UI en el código, analyze limpio.

## FASE 1 — Capa de repositorios + seguridad local (app)
Objetivo: fuentes de datos tras interfaces; sesión segura con biometría; todo contra fakes.
1. [x] Interfaces `AuthRepository`, `ParkingsRepository`, `ReservationsRepository`, `AccessRepository`, `ConfigRepository` (bootstrap/params) + implementaciones `Fake*` (parkings del seed, params: ventana 30', uso 840', avisos {10,5}/{30,15,5}/30').
2. [x] Providers dependen solo de interfaces (inyección por constructor); `SessionProvider` consume el bootstrap fake (user + params + currentReservation).
3. [x] Persistencia unificada en `StorageService`; tokens en `flutter_secure_storage`; **eliminar el guardado de contraseña** ("Recuérdame" = mantener sesión).
4. [x] **Biometría** (local_auth): alta al activar "Recuérdame"; restauración de sesión con huella/Face ID y fallback a contraseña (HU-2).
5. [x] Botón "Abrir puerta" contra `FakeAccessRepository`: flujo reservar → open (check-in) → open + confirmar (checkout).
6. [x] Tests unitarios de providers contra fakes + widget test del flujo completo.
7. [x] Revisión RF-1.6 (2026-10-31, feedback de pruebas en dispositivo): activar biometría ⇒ sesión persistente (sin depender de "Recuérdame"); huella SIEMPRE al volver del segundo plano (sin margen de gracia); logout con biometría = sesión **bloqueada** con "Entrar con huella" en el login; salida total con "Olvidar este dispositivo". Contrato: `/auth/logout` añadido a `04-API.md` con la semántica de bloqueo local.

**DoD:** ningún provider toca SharedPreferences/datos hardcodeados; biometría operativa en dispositivo; tests verdes.

## FASE 2 — UX de producto: mapa, avisos y ajustes (app, contra fakes)
Objetivo: implementar los requisitos de UI/UX (req. #2, #5, #6, #7, #9-12) sin backend.
1. [x] **Mapa**: markers personalizados coloreados por disponibilidad (verde ≥60 % libre, amarillo 20-59,99 % libre, rojo <20 % libre), pinch/doble toque zoom, botón "mi ubicación" con geolocalización real y permisos.
2. [x] Panel de **aparcamientos cercanos** ordenados por distancia; al elegir: **ETA estimado** en bici y advertencia si ETA > ventana de reserva restante (HU-4). _(sin Directions API: descartada por coste; la polyline real queda para cuando la sirva el backend)_
3. [x] **LocalNotificationsService**: avisos de reserva (T−10', T−5', vencimiento) y de uso (T−30', T−15', T−5', luego cada 30' en exceso), programados contra `expiresAt`/`maxUntil`, cancelados en checkout/cancelación (HU-5, HU-6). Al vencer reserva: sync + volver al mapa.
4. [x] **VersionCheckService** en splash: `POST /check_version` (fake en esta fase) con `{platform, version_code, build_number}`; bloqueo si `force_update=true`, aviso descartable si `latest_build > build instalado`; pantalla bloqueante de actualización (HU-1) y paso libre si la comprobación falla.
5. [x] **Ajustes**: quitar tarjeta Cuenta; selector de idioma Sistema/Castellano/Valencià (persistido, cambio en caliente); conmutador de notificaciones que solo persiste preferencia con nota "próximamente"; modo oscuro funcional incl. iOS; tarjeta "Acerca de" (versión, ciudad, sistema, términos, privacidad desde CityConfig). _(el tema es un selector Sistema/Claro/Oscuro, no un conmutador: un switch no sabe representar "el del sistema", que es el valor por defecto)_
6. [x] Tests de widget de mapa (colores de marker) y de programación/cancelación de notificaciones. _(los markers se comprueban sobre `ParkingMarkerFactory.markersFor`, no montando un `GoogleMap`: la vista nativa no existe en un test)_

**DoD:** demo completa en emulador con fakes: mapa con colores y ruta, avisos locales disparándose (tiempos acortados en modo debug), ajustes bilingües sin controles sin efecto (salvo notificaciones, documentado).

## FASE 3 — Backend mínimo (repo nuevo `aparcabicis4-api`)
Objetivo: API REST en **PHP 8 + MySQL/MariaDB** desplegable sobre el hosting **LAMP** existente, que cumple 04-API.md.
1. [x] Scaffold **PHP 8 + Slim** (o equivalente) + **MySQL/MariaDB**; sin Docker (correr con el servidor embebido de PHP o el propio LAMP). Configuración por `.env` fuera de git. _(repo `~/repos/aparcabicis4-api`, commit `986af32`. Entorno real: VPS con Plesk, PHP 8.3.32 en `/opt/plesk/php/8.3/bin/php`, **MariaDB 10.3.39**, sin Composer en el servidor y sistema en `Europe/Madrid` ⇒ cada conexión PDO fija `time_zone='+00:00'`. API bajo subdirectorio: `https://palma.r3smartcityvmp.com/api/v1`)_
2. [x] Esquema/migraciones MySQL/MariaDB según 03 (incluye `cities`, `app_config`, `app_versions` y `access_events`); seed: ciudad `demo` + 8 parkings + parámetros + fila(s) de `app_versions`. _(commit `e5b712a`. **Corrección al modelo**: `active_lock` no puede ser columna generada —MariaDB rechaza con error 1901 cualquier columna generada con una función si lleva índice—, así que la mantienen dos triggers; ver la nota en 03-MODELO-DATOS.md)_
3. [x] Auth completo (registro, login, refresh con rotación, forgot/reset; email por SMTP del hosting). _(commit `a58a4f6`. argon2id; tokens guardados solo como hash SHA-256; reutilizar un refresh gastado cierra todas las sesiones; login y forgot-password no revelan si la cuenta existe. **Pendiente**: el contrato no lleva la ciudad en el registro — se acepta opcional con `APP_DEFAULT_CITY` por defecto)_
4. [x] `POST /check_version` y `GET /bootstrap` (user + params + stats + currentReservation). _(commit `ad1532c`. Fechas en ISO-8601 con zona explícita `+00:00`: sin ella el móvil las leería como hora local y las cuentas atrás irían desviadas. `check_version` no bloquea si no hay versión registrada: mejor dejar entrar con una versión vieja que dejar fuera a todos por una fila que falta)_
5. [x] Parkings (filtrados por ciudad) + favoritos + reservas con máquina de estados y **job de expiración vía cron del hosting** (cada 1'). _(commit `317c4f2`. La ciudad sale del token, no de la query. Crear reserva bloquea la fila del parking (FOR UPDATE): sin eso, dos usuarios se llevarían la última plaza a la vez)_
6. [x] Access con `SimGateController` (delay/tasa de fallo por env) + `access_events`; `PATCH /me/preferences`. _(commits `50d71cc` (spec) y `7916819`. **El endpoint de apertura no estaba en el contrato**: se definió primero en 04-API.md. Si la pasarela falla, la reserva NO cambia de estado: no se puede dar por empezado un uso cuya puerta nunca se abrió)_
7. [x] Historial `GET /reservations` con `from` por defecto = 3 meses; tests de integración + colección .http. _(commit `766fe17`. `FlowTest` recorre la vida entera de un usuario endpoint a endpoint; `api.http` hace lo mismo a mano)_

**DoD:** el backend arranca sobre el hosting LAMP (o con `php -S` + MySQL local); flujo completo recorrible con la colección REST; tests verdes. — ✅ **CUMPLIDO** (jul-2026): 106 tests verdes, PHPStan nivel 6 limpio, flujo completo verificado contra un servidor real. _Pendiente de decisión: desplegar en el servidor de producción._

## FASE 4 — Conexión app ↔ API real
Objetivo: sustituir fakes por `Api*Repository`; eliminar todos los mocks.
1. [x] `ApiClient` (Dio): base URL de CityConfig, interceptor JWT con refresh automático, mapeo de errores. _(dio 5.11.1. La renovación es **única y compartida**: si varias peticiones reciben 401 a la vez, se renueva una sola vez y las demás esperan; renovar en paralelo reutilizaría el refresh token y el servidor cerraría todas las sesiones del usuario. Un fallo de red al renovar NO borra la sesión. `--dart-define=API_BASE_URL=` sustituye a la URL de CityConfig)_
2. [x] `ApiAuthRepository` + `ApiConfigRepository`: login/registro/forgot reales, bootstrap real al iniciar sesión (RF-B); si `currentReservation` existe, navegación directa al uso activo y bloqueo de nuevas reservas. _(el registro envía la ciudad de la app (`city`, añadido a 04-API.md). Sesión rechazada por el servidor ⇒ vuelta al login. Cambiar contraseña y baja de la cuenta (RF-1.7) funcionan contra la API: como las dos pantallas piden correo y contraseña y se abren también sin sesión, el cliente opera con una sesión efímera abierta con esas credenciales, que no se guarda; ver 04-API.md. **Recuperación completa (RF-1.5)**: la pantalla "Recuperar contraseña" pedía el correo pero no tenía dónde introducir el código; ahora, tras pedirlo (o con "Ya tengo un código"), se teclea el código y la contraseña nueva contra `POST /auth/reset-password`. Es la única entrada de un titular provisionado con el driver legacy, donde el registro está cerrado)_
3. [x] `ApiParkingsRepository`: polling 30 s, favoritos remotos, distancia con posición real. _(el sondeo vive en `ParkingsProvider` y solo corre con la pantalla principal en primer plano; al volver del segundo plano refresca al momento)_
4. [x] `ApiReservationsRepository` + `ApiAccessRepository`: reserva/cancel/open/checkout reales; reprogramación de notificaciones locales con cada sync de `expiresAt`/`maxUntil`; historial remoto 3 meses con caché. _(la caché del historial es **en memoria**: si la recarga falla se conserva la última lista buena; no se guarda en disco para no dejar el historial de un usuario al siguiente que use el dispositivo. `503 GATEWAY_UNAVAILABLE` al abrir se trata como «la puerta no responde», no como error)_
5. [x] `POST /check_version` real en el VersionCheckService; preferencia de notificaciones/idioma sincronizada (`PATCH /me/preferences`). _(manda el dispositivo: el cambio se guarda en local y se sube al servidor sin bloquear; el tema no se sincroniza. Las preferencias del servidor no se aplican al dispositivo al iniciar sesión)_
6. [x] Entornos: `dev`=fakes, `staging/prod`=API. Eliminar todo `// TODO` de auth mock. _(`--dart-define=ENV=`; un valor desconocido no arranca; `prod` exige HTTPS. Prueba de extremo a extremo contra la API real en `test/integration/api_flow_test.dart`, ver docs/FLAVORS.md)_
7. [x] Correcciones de la prueba en móvil real (dic-2026): al cancelar una reserva la app navegaba varias veces seguidas a la pantalla principal (la pantalla de reserva al quedarse sin reserva, y quien la canceló), apilando copias y transiciones; `NavigationService.pushNamedAndClearStack` no hace nada si esa pantalla ya es la visible. El build de Android avisa si falta la clave de Google Maps.
8. [x] Reserva caducada con sanción (dic-2026): `GET /bootstrap` trae `account {status, suspendedUntil}`. Con la cuenta atrás a cero la app pregunta al servidor cada 5 s (antes, cada segundo y sin fin) y, cuando confirma la caducidad, `ReservationExpiryCoordinator` vuelve a pedir el bootstrap: si la cuenta quedó suspendida cierra la sesión y lleva al login con un aviso (`LoginNotice`); si no, a la lista como hasta ahora. La decisión es del servidor; la app no sabe de ciudades. El backend simulado sanciona si se le pasa `expirySanction`.
9. [x] Prueba en el móvil (dic-2026): (a) la reserva sin abrir se contrasta con el servidor cada 15 s mientras corre la cuenta atrás (`pendingSyncInterval`), no solo al llegar a cero: si el servidor la caduca, la cancela o le cambia la hora, la app lo sigue sin reabrirla; una respuesta que llega después de cancelar o abrir se descarta. (b) Parpadeo al cancelar/finalizar: la pantalla de reserva ya no se vacía a un indicador de carga al quedarse sin reserva (conserva lo último pintado hasta que entra la lista) y las dos pantallas con mapa nativo (`main`, `activeReservation`) entran sin animación (`mapScreenRoute` en `main.dart`).

**DoD:** con la API local, un usuario nuevo completa registro → bootstrap → reserva con ruta → open (sim) → avisos → checkout → historial, sin ningún dato mock; arra