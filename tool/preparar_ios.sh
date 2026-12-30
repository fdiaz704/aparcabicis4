#!/bin/bash
# tool/preparar_ios.sh
#
# En un Mac: prepara el proyecto de iOS, lo compila para el simulador y abre
# la app en un iPhone simulado.
#
#   bash tool/preparar_ios.sh https://servidor/api/v1
#
# Qué hace, en orden (se puede repetir; lo que ya está hecho no se rehace):
#   1. Comprueba que hay macOS, Xcode, Flutter y CocoaPods.
#   2. Crea ios/Flutter/Secrets.xcconfig con la clave de Google Maps si falta.
#      La pide por teclado sin mostrarla, o la toma de la variable MAPS_API_KEY.
#      Ese fichero no se sube al repositorio.
#   3. flutter pub get y pod install.
#   4. Compila la ciudad para el simulador.
#   5. Arranca un iPhone simulado, instala la app y la abre.
#
# Variables opcionales:
#   APB_CITY     ciudad (flavor). Por defecto: palma
#   APB_ENV      entorno de la API. Por defecto: staging
#   MAPS_API_KEY clave de Google Maps, para no teclearla
#
# Códigos de salida: 0 app abierta en el simulador · 1 error (motivo en stderr).

set -u

# --- Supuestos ---------------------------------------------------------------
readonly DEFAULT_CITY='palma'
readonly DEFAULT_ENV='staging'
# Mismo identificador base que BASE_BUNDLE_ID en tool/ios_flavors.rb.
readonly BUNDLE_PREFIX='com.r3recymed.aparcabicis.'
readonly MAPS_KEY_PATTERN='^AIza[0-9A-Za-z_-]{35}$'
readonly SIMULATOR_BOOT_TIMEOUT_SECS=180
# -----------------------------------------------------------------------------

fail() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}

step() {
  printf '\n== %s\n' "$1"
}

[ "$#" -eq 1 ] || fail 'Uso: bash tool/preparar_ios.sh https://servidor/api/v1'
readonly API_BASE_URL="$1"
readonly CITY="${APB_CITY:-$DEFAULT_CITY}"
readonly ENVIRONMENT="${APB_ENV:-$DEFAULT_ENV}"

printf '%s' "$API_BASE_URL" | grep -Eq '^https://[^/ ]+(/[^ ]*)?$' ||
  fail "La URL de la API debe empezar por https:// y no llevar espacios: $API_BASE_URL"

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)" || fail 'No encuentro la carpeta del proyecto'
readonly PROJECT_DIR
readonly IOS_DIR="$PROJECT_DIR/ios"
readonly SECRETS="$IOS_DIR/Flutter/Secrets.xcconfig"
readonly SCHEME="$IOS_DIR/Runner.xcodeproj/xcshareddata/xcschemes/$CITY.xcscheme"
readonly APP="$PROJECT_DIR/build/ios/iphonesimulator/Runner.app"
readonly BUNDLE_ID="$BUNDLE_PREFIX$CITY"

cd "$PROJECT_DIR" || fail "No puedo entrar en $PROJECT_DIR"

step 'Herramientas'
[ "$(uname -s)" = 'Darwin' ] || fail 'Este guion es para macOS: iOS solo se compila en un Mac.'
for tool in flutter xcodebuild xcrun pod git; do
  command -v "$tool" >/dev/null 2>&1 || fail "Falta '$tool' en este Mac."
done
xcode_version="$(xcodebuild -version 2>&1)" ||
  fail "Xcode no está listo. Ábrelo una vez y acepta la licencia. xcodebuild dice: $xcode_version"
printf '%s\n' "$xcode_version" | head -n 1
[ -f "$SCHEME" ] ||
  fail "No existe el esquema '$CITY' en el proyecto de Xcode. Añade la ciudad en tool/ios_flavors.rb y ejecútalo."

step 'Clave de Google Maps'
current_key=''
if [ -f "$SECRETS" ]; then
  current_key="$(sed -n 's/^[[:space:]]*MAPS_API_KEY[[:space:]]*=[[:space:]]*//p' "$SECRETS" | head -n 1 | tr -d '[:space:]')"
fi
if printf '%s' "$current_key" | grep -Eq "$MAPS_KEY_PATTERN"; then
  echo 'ios/Flutter/Secrets.xcconfig ya tiene una clave con forma válida.'
else
  new_key="${MAPS_API_KEY:-}"
  if [ -z "$new_key" ]; then
    [ -t 0 ] || fail 'Falta la clave de Google Maps: pásala en la variable MAPS_API_KEY.'
    printf 'Pega la clave de Google Maps (no se muestra) y pulsa Intro: '
    IFS= read -rs new_key || fail 'No he podido leer la clave.'
    printf '\n'
  fi
  new_key="$(printf '%s' "$new_key" | tr -d '[:space:]')"
  printf '%s' "$new_key" | grep -Eq "$MAPS_KEY_PATTERN" ||
    fail 'Eso no tiene forma de clave de Google Maps (empieza por AIza y tiene 39 caracteres).'
  # Se conserva lo demás que hubiera en el fichero (el equipo de firma).
  tmp="$(mktemp "$IOS_DIR/Flutter/.secrets.XXXXXX")" || fail 'No puedo crear un fichero temporal.'
  {
    printf '// ios/Flutter/Secrets.xcconfig\n'
    printf '// Datos de este Mac. No se sube al repositorio.\n'
    printf 'MAPS_API_KEY = %s\n' "$new_key"
    if [ -f "$SECRETS" ]; then
      grep -Ev '^[[:space:]]*MAPS_API_KEY[[:space:]]*=|^// ios/Flutter/Secrets.xcconfig$|^// Datos de este Mac\. No se sube al repositorio\.$' "$SECRETS"
    fi
  } >"$tmp" || { rm -f "$tmp"; fail "No puedo escribir $tmp"; }
  chmod 600 "$tmp" && mv "$tmp" "$SECRETS" || { rm -f "$tmp"; fail "No puedo escribir $SECRETS"; }
  echo 'Clave guardada en ios/Flutter/Secrets.xcconfig.'
fi

step 'Código que se va a compilar'
commit="$(git rev-parse --short=7 HEAD 2>&1)" || fail "git no responde en $PROJECT_DIR -> $commit"
if [ -n "$(git status --porcelain -- lib pubspec.yaml ios/Runner ios/Podfile | grep -v 'lib/l10n/app_localizations')" ]; then
  commit="$commit+local"
fi
echo "commit $commit · ciudad $CITY · entorno $ENVIRONMENT"

step 'Dependencias de Dart'
flutter pub get || fail 'flutter pub get ha fallado (mira el error de arriba).'

step 'Dependencias nativas (CocoaPods)'
(cd "$IOS_DIR" && pod install --repo-update) || fail 'pod install ha fallado (mira el error de arriba).'

step 'Compilación para el simulador'
rm -rf "$APP"
flutter build ios --simulator --debug --flavor "$CITY" \
  "--dart-define=CITY=$CITY" \
  "--dart-define=ENV=$ENVIRONMENT" \
  "--dart-define=API_BASE_URL=$API_BASE_URL" \
  "--dart-define=BUILD_COMMIT=$commit" || fail 'flutter build ios ha fallado (mira el error de arriba).'
[ -d "$APP" ] || fail "La compilación no ha dejado $APP"

step 'Simulador'
devices="$(xcrun simctl list devices available 2>&1)" || fail "xcrun simctl no responde -> $devices"
line="$(printf '%s\n' "$devices" | grep 'iPhone' | grep '(Booted)' | head -n 1)"
if [ -z "$line" ]; then
  # El último de la lista es el modelo más reciente de la versión de iOS más nueva.
  line="$(printf '%s\n' "$devices" | grep 'iPhone' | tail -n 1)"
fi
[ -n "$line" ] ||
  fail 'No hay ningún iPhone simulado. Abre Xcode > Settings > Components e instala una versión de iOS.'
udid="$(printf '%s\n' "$line" | grep -Eo '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' | head -n 1)"
[ -n "$udid" ] || fail "No entiendo esta línea de simctl: $line"
name="$(printf '%s\n' "$line" | sed -E 's/^[[:space:]]*//; s/ \([0-9A-F-]{36}\).*$//')"
echo "$name ($udid)"

case "$line" in
  *'(Booted)'*) ;;
  *)
    boot_output="$(xcrun simctl boot "$udid" 2>&1)" || fail "No he podido arrancar el simulador -> $boot_output"
    ;;
esac
open -a Simulator || fail 'No he podido abrir la app Simulator.'
waited=0
until xcrun simctl list devices | grep "$udid" | grep -q '(Booted)'; do
  [ "$waited" -lt "$SIMULATOR_BOOT_TIMEOUT_SECS" ] ||
    fail "El simulador no ha arrancado en $SIMULATOR_BOOT_TIMEOUT_SECS s."
  sleep 2
  waited=$((waited + 2))
done

step 'Instalación y arranque'
install_output="$(xcrun simctl install "$udid" "$APP" 2>&1)" ||
  fail "No he podido instalar la app en el simulador -> $install_output"
launch_output="$(xcrun simctl launch "$udid" "$BUNDLE_ID" 2>&1)" ||
  fail "No he podido abrir $BUNDLE_ID en el simulador -> $launch_output"
echo "$launch_output"

printf '\nOK: %s abierta en %s. En Ajustes, la versión termina en %s.\n' "$BUNDLE_ID" "$name" "$commit"
