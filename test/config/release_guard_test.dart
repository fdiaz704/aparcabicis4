// test/config/release_guard_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aparcabicis4/config/app_environment.dart';
import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/config/cities/palma.dart';
import 'package:aparcabicis4/config/city_config.dart';
import 'package:aparcabicis4/config/release_guard.dart';
import 'package:aparcabicis4/widgets/build_config_error_app.dart';

/// Una ciudad con todos sus datos reales, lista para publicar.
const CityConfig _readyCity = CityConfig(
  cityId: 'lista',
  name: 'Lista',
  apiBaseUrl: 'https://api.ciudad-lista.test/api/v1',
  mapCenterLat: 0,
  mapCenterLng: 0,
  branding: CityBranding(
    primaryColor: Color(0xFF7AB782),
    logoAsset: 'assets/logo.png',
  ),
  storeIds: CityStoreIds(
    androidPackageId: 'com.r3recymed.aparcabicis.lista',
    iosAppStoreId: '1234567890',
  ),
  termsUrl: 'https://ciudad-lista.test/terminos',
  privacyUrl: 'https://ciudad-lista.test/privacidad',
  supportPhone: '+34971000111',
  supportEmail: 'soporte@ciudad-lista.test',
  supportedLocales: [Locale('es')],
);

List<String> problems({
  CityConfig city = _readyCity,
  AppEnvironment environment = AppEnvironment.prod,
  String? apiBaseUrl,
  bool releaseMode = true,
  bool isIOS = false,
  String? flavor,
}) =>
    releaseConfigProblems(
      city: city,
      environment: environment,
      apiBaseUrl: apiBaseUrl ?? city.apiBaseUrl,
      releaseMode: releaseMode,
      isIOS: isIOS,
      flavor: flavor,
    );

void main() {
  group('guarda de publicación', () {
    test('una ciudad con sus datos reales se puede publicar', () {
      expect(problems(), isEmpty);
      expect(problems(isIOS: true), isEmpty);
      expect(problems(flavor: 'lista'), isEmpty);
    });

    test('el flavor y CITY deben coincidir, también en depuración', () {
      final found = problems(flavor: 'palma', releaseMode: false);

      expect(found, hasLength(1));
      expect(found.single, contains('--flavor palma'));
      expect(found.single, contains('CITY=lista'));
    });

    test('un release de una ciudad real no arranca con el backend simulado',
        () {
      final found = problems(city: palmaCity, environment: AppEnvironment.dev);

      expect(found, hasLength(1));
      expect(found.single, contains('ENV=dev'));
    });

    test('la ciudad demo sí puede ir en release con el backend simulado', () {
      expect(problems(city: demoCity, environment: AppEnvironment.dev), isEmpty);
    });

    test('en depuración no se exige nada más que el flavor', () {
      expect(
        problems(city: palmaCity, environment: AppEnvironment.dev, releaseMode: false),
        isEmpty,
      );
      expect(problems(city: palmaCity, releaseMode: false), isEmpty);
    });

    test('las pruebas en el gemelo (staging) admiten los datos de relleno', () {
      expect(
        problems(
          city: palmaCity,
          environment: AppEnvironment.staging,
          apiBaseUrl: 'https://gemelo.test/api/v1',
          flavor: 'palma',
        ),
        isEmpty,
      );
    });

    test('Palma no se puede publicar mientras conserve datos de relleno', () {
      final found = problems(city: palmaCity, flavor: 'palma');

      expect(found, [
        contains('La URL de la API es de relleno'),
        contains('términos y condiciones es de relleno'),
        contains('política de privacidad es de relleno'),
        contains('teléfono de soporte es de relleno'),
        contains('correo de soporte es de relleno'),
      ]);
    });

    test('la URL de la API dada con API_BASE_URL sustituye a la de relleno', () {
      final found = problems(
        city: palmaCity,
        apiBaseUrl: 'https://api.ciudad-lista.test/api/v1',
      );

      expect(found.where((p) => p.contains('URL de la API')), isEmpty);
    });

    test('una URL legal sin https no vale', () {
      const city = CityConfig(
        cityId: 'lista',
        name: 'Lista',
        apiBaseUrl: 'https://api.ciudad-lista.test/api/v1',
        mapCenterLat: 0,
        mapCenterLng: 0,
        branding: CityBranding(
          primaryColor: Color(0xFF7AB782),
          logoAsset: 'assets/logo.png',
        ),
        storeIds: CityStoreIds(
          androidPackageId: 'com.r3recymed.aparcabicis.lista',
          iosAppStoreId: '1234567890',
        ),
        termsUrl: 'http://ciudad-lista.test/terminos',
        privacyUrl: '',
        supportPhone: '+34971000111',
        supportEmail: 'soporte@ciudad-lista.test',
        supportedLocales: [Locale('es')],
      );

      expect(problems(city: city), [
        contains('términos y condiciones no es una URL https válida'),
        contains('política de privacidad no es una URL https válida'),
      ]);
    });

    test('el ID de App Store de relleno solo impide publicar en iOS', () {
      final android = problems(city: palmaCity);
      final ios = problems(city: palmaCity, isIOS: true);

      expect(android.where((p) => p.contains('App Store')), isEmpty);
      expect(ios.where((p) => p.contains('App Store')), hasLength(1));
    });
  });

  testWidgets('una compilación no válida enseña el motivo, no una pantalla en '
      'blanco', (tester) async {
    await tester.pumpWidget(
      const BuildConfigErrorApp(message: 'Release de "palma" con ENV=dev.'),
    );

    expect(find.text(BuildConfigErrorApp.title), findsOneWidget);
    expect(find.text('Release de "palma" con ENV=dev.'), findsOneWidget);
  });
}
