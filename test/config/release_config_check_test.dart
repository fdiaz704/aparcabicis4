// test/config/release_config_check_test.dart
//
// Comprobación previa a compilar para la tienda. No forma parte de la batería
// normal: solo actúa con --dart-define=CHECK_RELEASE_CONFIG=true, y entonces
// evalúa la configuración compilada (CITY, ENV, API_BASE_URL) como si fuera
// un release. La lanza tool/compilar_publicacion.ps1:
//
//   flutter test test/config/release_config_check_test.dart \
//     --dart-define=CHECK_RELEASE_CONFIG=true --dart-define=CITY=palma \
//     --dart-define=ENV=prod --dart-define=API_BASE_URL=https://servidor/api/v1
//
// Con --dart-define=CHECK_IOS=true exige además el ID de App Store.

import 'package:flutter_test/flutter_test.dart';

import 'package:aparcabicis4/config/app_environment.dart';
import 'package:aparcabicis4/config/app_flavor.dart';
import 'package:aparcabicis4/config/release_guard.dart';

const bool _enabled = bool.fromEnvironment('CHECK_RELEASE_CONFIG');
const bool _ios = bool.fromEnvironment('CHECK_IOS');

void main() {
  test(
    'la configuración compilada se puede publicar',
    () {
      final city = resolveCityConfig();
      final environment = resolveEnvironment();
      final problems = releaseConfigProblems(
        city: city,
        environment: environment,
        apiBaseUrl: environment == AppEnvironment.dev
            ? city.apiBaseUrl
            : resolveApiBaseUrl(city, environment),
        releaseMode: true,
        isIOS: _ios,
        flavor: city.cityId,
      );

      expect(
        environment,
        AppEnvironment.prod,
        reason: 'Una publicación se compila con --dart-define=ENV=prod.',
      );
      expect(
        problems,
        isEmpty,
        reason: 'La ciudad "${city.cityId}" no se puede publicar:\n'
            '${problems.map((p) => '  - $p').join('\n')}',
      );
    },
    skip: _enabled ? false : 'Solo con --dart-define=CHECK_RELEASE_CONFIG=true',
  );
}
