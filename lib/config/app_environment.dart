// lib/config/app_environment.dart

import 'city_config.dart';

/// Entorno de ejecución, elegido en compilación con `--dart-define=ENV=`.
///
/// - `dev` (por defecto): repositorios fake, sin backend.
/// - `staging` y `prod`: API real (`Api*Repository`).
enum AppEnvironment { dev, staging, prod }

const String _envName = String.fromEnvironment('ENV', defaultValue: 'dev');

/// URL base de la API que sustituye a la de [CityConfig], p. ej. para apuntar
/// a un servidor local o al gemelo:
///
/// ```bash
/// flutter run --flavor palma --dart-define=CITY=palma --dart-define=ENV=staging \
///   --dart-define=API_BASE_URL=http://10.0.2.2:8080
/// ```
const String _apiBaseUrlOverride = String.fromEnvironment('API_BASE_URL');

/// Entorno activo. Lanza [StateError] si `ENV` no es uno de los conocidos, para
/// que un valor mal escrito no acabe arrancando en silencio contra los fakes.
AppEnvironment resolveEnvironment([String name = _envName]) {
  for (final environment in AppEnvironment.values) {
    if (environment.name == name) return environment;
  }
  throw StateError(
    'Entorno desconocido en --dart-define=ENV=$name. '
    'Valores admitidos: ${AppEnvironment.values.map((e) => e.name).join(', ')}.',
  );
}

/// URL base de la API para la ciudad y el entorno dados.
///
/// En `prod` se exige HTTPS: los tokens de sesión viajan en cada petición y no
/// pueden salir en claro por un `API_BASE_URL` mal puesto.
String resolveApiBaseUrl(
  CityConfig city,
  AppEnvironment environment, {
  String override = _apiBaseUrlOverride,
}) {
  final url = override.isNotEmpty ? override : city.apiBaseUrl;
  final uri = Uri.tryParse(url);

  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    throw StateError('URL base de la API no válida: "$url".');
  }
  if (environment == AppEnvironment.prod && uri.scheme != 'https') {
    throw StateError(
      'En ENV=prod la API debe servirse por HTTPS y la URL base es "$url".',
    );
  }
  return url;
}
