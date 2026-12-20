# Flavors multi-ciudad (RF-0)

La app se compila **un binario por ciudad**. La ciudad activa se selecciona en
compilación y toda la configuración dependiente de ciudad vive en
`lib/config/` (ninguna clase fuera de ahí conoce una ciudad concreta).

## Piezas

- `lib/config/city_config.dart` — clase `CityConfig` (nombre, `apiBaseUrl`,
  centro/zoom del mapa, branding, IDs de tienda, URLs legales, idiomas y
  aparcamientos semilla).
- `lib/config/cities/<slug>.dart` — una `CityConfig` por ciudad. Hoy: `demo`
  (semilla con los 8 aparcamientos de Madrid) y `palma` (ciudad v1 real —
  Mallorca, 4 estaciones en producción; sin semilla local, sus datos vendrán
  de la API en fase 4; `apiBaseUrl`, IDs de tienda y URLs legales
  provisionales).
- `lib/config/app_flavor.dart` — `resolveCityConfig()` lee
  `--dart-define=CITY=<slug>` (por defecto `demo`) y devuelve la config.

## Compilar / ejecutar

```bash
# Dev (repos fake, sin backend) para la ciudad demo
flutter run --flavor demo --dart-define=CITY=demo

# Build release Android de la ciudad demo
flutter build apk --flavor demo --dart-define=CITY=demo
```

El slug de `--dart-define=CITY` debe coincidir con el flavor y con una entrada
del registro en `app_flavor.dart`; si no, la app lanza `StateError` al arrancar.

### Desde Android Studio

El botón Run sin configurar arranca `CITY=demo` con fakes: los 8 aparcamientos
de Madrid. En `.run/` hay cuatro configuraciones compartidas que aparecen solas
en el desplegable de ejecución:

| Configuración | Ciudad | Datos |
|---|---|---|
| `demo (fakes)` | demo | Fakes: los 8 aparcamientos de Madrid |
| `demo (API local)` | demo | API en el puerto 8080 del equipo (su seed son esos mismos 8) |
| `palma (fakes)` | palma | Fakes: lista vacía, Palma no tiene aparcamientos sembrados en local |
| `palma (API local)` | palma | API en el puerto 8080 del equipo |

Las de API apuntan a `http://10.0.2.2:8080`, que desde el emulador de Android
es el propio equipo. Para el gemelo, duplica `palma (API local)` en Run → Edit
Configurations, cambia `API_BASE_URL` en «Additional run args» y **desmarca**
«Store as project file» en la copia: la URL real no debe acabar en el
repositorio.

## Entornos: fakes o API real

`--dart-define=ENV=` elige de dónde salen los datos (`lib/config/app_environment.dart`):

| ENV | Repositorios | URL de la API |
|---|---|---|
| `dev` (por defecto) | `Fake*Repository`, sin red | — |
| `staging` | `Api*Repository` | `apiBaseUrl` de la ciudad o `API_BASE_URL` |
| `prod` | `Api*Repository` | igual, y **obligatoriamente HTTPS** |

Un valor distinto de esos tres no arranca (`StateError`): un `ENV` mal escrito
no debe acabar ejecutando los fakes sin que nadie lo note.

`--dart-define=API_BASE_URL=` sustituye a la URL de `CityConfig`. Las URL reales
de cada despliegue no están en el repositorio (los `apiBaseUrl` de
`lib/config/cities/` son marcadores): se pasan al compilar.

```bash
# Contra una API en HTTPS (gemelo o producción)
flutter run --flavor palma --dart-define=CITY=palma --dart-define=ENV=staging \
  --dart-define=API_BASE_URL=https://<host-de-la-api>/api/v1

# Build de producción
flutter build apk --flavor palma --dart-define=CITY=palma --dart-define=ENV=prod \
  --dart-define=API_BASE_URL=https://<host-de-la-api>/api/v1
```

```bash
# Emulador Android contra una API local (php -S en el puerto 8080 del equipo)
flutter run --flavor demo --dart-define=CITY=demo --dart-define=ENV=staging \
  --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

El tráfico `http://` sin cifrar solo está permitido en builds **debug** de
Android (`android/app/src/debug/AndroidManifest.xml`). Un build release exige
HTTPS; en iOS, App Transport Security lo exige siempre fuera de `localhost`.

### Prueba de extremo a extremo

`test/integration/api_flow_test.dart` recorre el flujo entero con los
repositorios de la app contra una API de verdad, sin dobles: versión → login →
bootstrap → aparcamientos y favoritos → reservar → abrir (check-in) → finalizar
→ historial → cancelar → preferencias → renovación de sesión → cierre de sesión.
Corre en la máquina de desarrollo (sin emulador) y se salta sola si falta
`API_BASE_URL`, así que `flutter test` a secas no la ejecuta.

```bash
# API local con el driver nativo: registra un usuario nuevo en cada pasada
API_BASE_URL=http://127.0.0.1:8080 API_CITY=demo flutter test test/integration

# Donde el registro está cerrado (driver legacy): con un usuario existente
API_BASE_URL=https://<host-del-gemelo>/api/v1 API_CITY=palma \
  API_TEST_EMAIL=<correo> API_TEST_PASSWORD=<contraseña> flutter test test/integration
```

Reserva una plaza real y abre su puerta: **no lanzarla contra producción**.

`test/integration/account_screens_test.dart` va un paso más allá: arranca la
**app entera** y la maneja como una persona (teclea en los formularios, pulsa
los botones) contra esa misma API: login → Perfil → Cambiar contraseña →
Eliminar cuenta, comprobando los mensajes y a qué pantalla se vuelve. Es lo más
parecido a probar en un emulador sin tener uno; lo nativo (mapa, almacén seguro
del sistema, biometría) son dobles. Registra su propio usuario, así que solo
vale con el driver nativo.

```bash
API_BASE_URL=http://127.0.0.1:8080 flutter test test/integration/account_screens_test.dart
```

`test/integration/password_reset_test.dart` hace lo mismo con la entrada de un
titular al que se ha dado acceso sin contraseña (driver legacy, registro
cerrado): login → Recuperar contraseña → código del correo y contraseña nueva
→ login → pantalla principal con los aparcamientos que sirve la API. Necesita
`API_BASE_URL`, `API_RESET_EMAIL` y `API_RESET_CODE` (el código del correo, de
un solo uso); sin las tres se salta.

Cada pasada completa hace a propósito 7 inicios de sesión fallidos, y la API
admite 20 por IP cada 15 minutos: a la tercera pasada seguida responde
`TOO_MANY_ATTEMPTS`. En local se arregla esperando o vaciando la tabla:

```bash
mysql aparcabicis_dev -e "DELETE FROM auth_attempts"
```

## Android

`android/app/build.gradle.kts` define la dimensión `city` y el flavor `demo`
con `applicationIdSuffix = ".demo"` (applicationId propio por ciudad, RF-0.4).
El nombre visible sale de `@string/app_name`, aportado por cada flavor con
`resValue`. Para añadir una ciudad: nuevo `productFlavor` + nuevo fichero en
`lib/config/cities/` + entrada en el registro de `app_flavor.dart`.

## iOS — PENDIENTE (requiere macOS/Xcode)

La creación de **schemes** de iOS por ciudad (build configurations
`Debug-<slug>`/`Release-<slug>` + scheme + bundleId propio) debe hacerse en
Xcode y **no puede completarse desde este entorno Linux**. Queda como tarea
manual pendiente. El mecanismo `--dart-define=CITY=` ya funciona en iOS; solo
falta el scheme/bundleId por ciudad en el proyecto Xcode.
