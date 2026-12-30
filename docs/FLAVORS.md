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

# APK de prueba para un móvil (firmado con la clave de depuración)
flutter build apk --flavor palma --dart-define=CITY=palma --dart-define=ENV=staging \
  --dart-define=API_BASE_URL=https://<host-de-la-api>/api/v1
```

### Publicación (Google Play)

El paquete para la tienda se compila con un script que fija `--flavor`, `CITY`,
`ENV=prod` y la URL de la API, y se niega a compilar si falta algo:

```powershell
pwsh -File tool\crear_keystore.ps1                 # una sola vez: crea la firma
pwsh -File tool\compilar_publicacion.ps1 -ApiBaseUrl https://<host-de-la-api>/api/v1
```

- La firma vive en `android/key.properties` (no se sube a git; plantilla en
  `android/key.properties.example`) y en un keystore **fuera** del repositorio.
  Perder el keystore o su contraseña impide publicar actualizaciones: hay que
  guardar copia de los dos.
- Con `ENV=prod`, un release no arranca (enseña el motivo en pantalla) si la
  ciudad conserva datos de relleno: URL de la API, URL legales, teléfono o
  correo de soporte (y el ID de App Store en iOS). Tampoco arranca un release
  con `ENV=dev` fuera de la ciudad de demostración, ni con `--flavor` y `CITY`
  distintos. Las reglas están en `lib/config/release_guard.dart`.
- Sin `android/key.properties` los APK siguen compilando con la clave de
  depuración (sirven para probar, no para publicar). Un APK firmado con una
  clave no se instala encima de otro firmado con otra: al pasar de uno a otro
  hay que desinstalar la app del móvil una vez.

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

## iOS

El proyecto de Xcode tiene, por cada ciudad, las configuraciones
`Debug-<slug>`, `Profile-<slug>` y `Release-<slug>` y un esquema `<slug>`, que
es lo que busca `flutter build ios --flavor <slug>`. Identificador
(`com.r3recymed.aparcabicis.<slug>`) y nombre visible son los de Android.

Todo eso lo escribe `tool/ios_flavors.rb`; no se edita a mano en Xcode. Para
añadir una ciudad: una línea en `FLAVORS` de ese fichero, las tres líneas de la
ciudad en `ios/Podfile` y

```bash
ruby tool/ios_flavors.rb
```

`test/tool/ios_project_test.dart` falla si una ciudad de Android no tiene su
pareja en iOS o si cambia alguna de las reglas de abajo.

En un Mac, preparar, compilar y abrir la app en un iPhone simulado:

```bash
bash tool/preparar_ios.sh https://<host-de-la-api>/api/v1
```

Reglas del proyecto de iOS:

- **iOS mínimo 15.0.** Con 14 CocoaPods solo puede elegir el SDK de Google
  Maps 8.4; los 9.x piden iOS 15.
- **Solo móviles.** `TARGETED_DEVICE_FAMILY = 1` y `telephony` en
  `UIRequiredDeviceCapabilities` (iOS); `android.hardware.telephony` obligatorio
  en el manifiesto (Android). Las tabletas Android con SIM se excluyen en el
  catálogo de dispositivos de Play Console.
- **Dependencias nativas por CocoaPods** (`enable-swift-package-manager: false`
  en `pubspec.yaml`). `ios/Podfile.lock` se genera en el Mac y se sube.
- **Clave de Google Maps y equipo de firma** en `ios/Flutter/Secrets.xcconfig`,
  que no se sube (plantilla en `Secrets.xcconfig.example`). Sin clave se puede
  compilar, pero no archivar.
- **Ciclo de vida por escenas** (`UIApplicationSceneManifest` +
  `FlutterImplicitEngineDelegate`), que Apple exige con los SDK posteriores a
  iOS 26.
- En Dart, la plataforma se pregunta solo a `AppPlatform`
  (`lib/utils/app_platform.dart`), nunca a `dart:io`: así los tests pueden
  recorrer la rama de iOS (`test/ios_root_test.dart`). La raíz es `MaterialApp`
  en las dos plataformas.
