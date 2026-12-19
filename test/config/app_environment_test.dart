// test/config/app_environment_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:aparcabicis4/config/app_environment.dart';
import 'package:aparcabicis4/config/cities/palma.dart';
import 'package:aparcabicis4/main.dart';

void main() {
  group('entorno (--dart-define=ENV)', () {
    test('sin indicar nada es dev', () {
      expect(resolveEnvironment(), AppEnvironment.dev);
    });

    test('reconoce dev, staging y prod', () {
      // ignore: avoid_redundant_argument_values
      expect(resolveEnvironment('dev'), AppEnvironment.dev);
      expect(resolveEnvironment('staging'), AppEnvironment.staging);
      expect(resolveEnvironment('prod'), AppEnvironment.prod);
    });

    test('un valor mal escrito falla en vez de arrancar con los fakes', () {
      expect(() => resolveEnvironment('produccion'), throwsStateError);
      expect(() => resolveEnvironment(''), throwsStateError);
    });
  });

  group('URL base de la API', () {
    test('por defecto es la de la ciudad', () {
      expect(
        // Explícito: el test no debe depender de con qué --dart-define se lance.
        // ignore: avoid_redundant_argument_values
        resolveApiBaseUrl(palmaCity, AppEnvironment.staging, override: ''),
        palmaCity.apiBaseUrl,
      );
    });

    test('API_BASE_URL la sustituye (servidor local o gemelo)', () {
      expect(
        resolveApiBaseUrl(
          palmaCity,
          AppEnvironment.staging,
          override: 'http://10.0.2.2:8080',
        ),
        'http://10.0.2.2:8080',
      );
    });

    test('en prod no se admite una API sin HTTPS', () {
      // Los tokens viajan en cada petición: no pueden salir en claro.
      expect(
        () => resolveApiBaseUrl(
          palmaCity,
          AppEnvironment.prod,
          override: 'http://palma.example/api/v1',
        ),
        throwsStateError,
      );
      expect(
        resolveApiBaseUrl(
          palmaCity,
          AppEnvironment.prod,
          override: 'https://palma.example/api/v1',
        ),
        'https://palma.example/api/v1',
      );
    });

    test('una URL sin esquema o sin host se rechaza', () {
      for (final url in ['palma.example/api', 'https://', 'no es una url']) {
        expect(
          () => resolveApiBaseUrl(
            palmaCity,
            AppEnvironment.staging,
            override: url,
          ),
          throwsStateError,
          reason: url,
        );
      }
    });
  });

  group('fuente de datos según el entorno', () {
    test('dev usa los fakes', () {
      expect(resolveRepositories(palmaCity, AppEnvironment.dev), isNull);
    });

    test('staging y prod usan la API', () {
      for (final environment in [AppEnvironment.staging, AppEnvironment.prod]) {
        final repositories = resolveRepositories(palmaCity, environment);

        expect(repositories, isNotNull);
        expect(repositories!.apiClient, isNotNull);
      }
    });
  });
}
