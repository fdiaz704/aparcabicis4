// lib/config/release_guard.dart

import 'app_environment.dart';
import 'city_config.dart';

/// Motivos por los que esta compilación no debe llegar a un usuario.
///
/// Lista vacía = se puede arrancar. Se comprueba al arrancar (`main`) y, antes
/// de compilar para la tienda, con `tool/compilar_publicacion.ps1`.
///
/// - [flavor]: el `--flavor` de la compilación (`appFlavor`), o null si no hay.
/// - [apiBaseUrl]: la URL ya resuelta (la de la ciudad o `API_BASE_URL`).
/// - [releaseMode]: compilación release (`kReleaseMode`).
/// - [isIOS]: el ID de App Store solo se exige en iOS, que es donde se usa.
List<String> releaseConfigProblems({
  required CityConfig city,
  required AppEnvironment environment,
  required String apiBaseUrl,
  required bool releaseMode,
  required bool isIOS,
  required String? flavor,
}) {
  final problems = <String>[];

  // El flavor decide el identificador del paquete y CITY, los datos: si no
  // coinciden se publicaría la app de una ciudad con los datos de otra.
  if (flavor != null && flavor != city.cityId) {
    problems.add(
      'Compilado con --flavor $flavor pero con --dart-define=CITY=${city.cityId}: '
      'deben coincidir.',
    );
  }

  if (!releaseMode) return problems;

  if (environment == AppEnvironment.dev && !city.isDemo) {
    problems.add(
      'Release de "${city.cityId}" con ENV=dev: usaría el backend simulado, '
      'que acepta cualquier usuario. Compila con --dart-define=ENV=staging o '
      '--dart-define=ENV=prod.',
    );
  }

  if (environment != AppEnvironment.prod) return problems;

  void requireRealUrl(String label, String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      problems.add('$label no es una URL https válida: "$url".');
    } else if (uri.host.endsWith(CityConfig.placeholderDomainSuffix)) {
      problems.add('$label es de relleno: "$url".');
    }
  }

  requireRealUrl('La URL de la API', apiBaseUrl);
  requireRealUrl('La URL de términos y condiciones', city.termsUrl);
  requireRealUrl('La URL de la política de privacidad', city.privacyUrl);

  if (city.supportPhone == CityConfig.placeholderSupportPhone ||
      city.supportPhone.trim().isEmpty) {
    problems.add('El teléfono de soporte es de relleno: "${city.supportPhone}".');
  }

  final emailDomain = city.supportEmail.split('@').last;
  if (!city.supportEmail.contains('@') ||
      emailDomain.endsWith(CityConfig.placeholderDomainSuffix)) {
    problems.add('El correo de soporte es de relleno: "${city.supportEmail}".');
  }

  if (isIOS &&
      (city.storeIds.iosAppStoreId == CityConfig.placeholderAppStoreId ||
          city.storeIds.iosAppStoreId.trim().isEmpty)) {
    problems.add(
      'El ID de App Store es de relleno: "${city.storeIds.iosAppStoreId}".',
    );
  }

  return problems;
}
