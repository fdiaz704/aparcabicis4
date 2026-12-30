// test/login_with_ongoing_reservation_test.dart
// Iniciar sesión con un uso en curso lleva directo a la pantalla de reserva,
// sin pasar por la lista. Esa pantalla tiene que servir aunque los
// aparcamientos aún no estén cargados: «Abrir puerta» no puede depender de
// ellos. Se prueba con los repositorios de la API real sobre un adaptador
// HTTP simulado, porque con el backend simulado el fallo no se ve.
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/main.dart';
import 'package:aparcabicis4/repositories/api/api_access_repository.dart';
import 'package:aparcabicis4/repositories/api/api_auth_repository.dart';
import 'package:aparcabicis4/repositories/api/api_config_repository.dart';
import 'package:aparcabicis4/repositories/api/api_parkings_repository.dart';
import 'package:aparcabicis4/repositories/api/api_preferences_repository.dart';
import 'package:aparcabicis4/repositories/api/api_reservations_repository.dart';
import 'package:aparcabicis4/repositories/app_repositories.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/screens/login/login_screen.dart';
import 'package:aparcabicis4/screens/main/active_reservation_screen.dart';
import 'package:aparcabicis4/services/biometric_service.dart';
import 'package:aparcabicis4/services/storage_service.dart';

import 'support/api_doubles.dart';
import 'support/version_check_doubles.dart';

class _NoBiometrics implements BiometricAuthenticator {
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<bool> authenticate(String reason) async => false;
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Usuario SIN «Recuérdame» y sin sesión guardada: el caso por defecto.
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await StorageService.initialize();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .allMessagesHandler = (channel, handler, message) async {
      const codec = StandardMethodCodec();
      if (channel == SystemChannels.platform_views.name) {
        final call = codec.decodeMethodCall(message);
        return codec.encodeSuccessEnvelope(call.method == 'create' ? 1 : null);
      }
      if (channel.startsWith('plugins.flutter.io/google_maps')) {
        return codec.encodeSuccessEnvelope(null);
      }
      return handler?.call(message);
    };
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger.allMessagesHandler = null);
  });

  /// Monta la app contra una API simulada con un uso en curso e inicia sesión.
  /// [parkingsWork] decide si `GET /parkings` responde o falla.
  Future<StubAdapter> loginWithOngoingUse(
    WidgetTester tester, {
    required bool Function() parkingsWork,
  }) async {
    final parking = demoCity.seedParkings.first;
    final now = DateTime.now().toUtc();
    final reservationJson = {
      'id': 'r1',
      'parkingId': parking.id,
      'parkingName': parking.name,
      'parkingAddress': parking.address,
      'status': 'active',
      'createdAt': now.subtract(const Duration(hours: 2)).toIso8601String(),
      'expiresAt': now.subtract(const Duration(hours: 1)).toIso8601String(),
      'checkinAt': now.subtract(const Duration(hours: 1)).toIso8601String(),
      'maxUntil': now.add(const Duration(hours: 12)).toIso8601String(),
      'checkoutAt': null,
      'priceCents': 0,
      'currency': 'EUR',
    };

    final adapter = StubAdapter((request) {
      switch ('${request.method} ${request.path}') {
        case 'POST /api/v1/auth/login':
          return const StubResponse(200, {
            'user': {'id': 'u1', 'email': 'a@b.com'},
            'accessToken': 'acc',
            'refreshToken': 'ref',
          });
        case 'GET /api/v1/bootstrap':
          return StubResponse(200, {
            'user': {'id': 'u1', 'email': 'a@b.com'},
            'params': {
              'reservationWindowMin': 30,
              'maxUseMin': 840,
              'reservationWarningsMin': [10, 5],
              'useWarningsMin': [30, 15, 5],
              'overstayIntervalMin': 30,
            },
            'stats': {'totalUses': 1, 'totalMinutes': 10},
            'currentReservation': reservationJson,
            'account': {'status': 'active', 'suspendedUntil': null},
          });
        case 'GET /api/v1/reservations/current':
          return StubResponse(200, reservationJson);
        case 'GET /api/v1/reservations':
          return const StubResponse(200, {'items': <Object>[], 'total': 0});
        case 'GET /api/v1/parkings':
          if (!parkingsWork()) {
            return StubResponse.error(500, 'INTERNAL_ERROR');
          }
          return StubResponse(200, [
            {
              'id': parking.id,
              'name': parking.name,
              'address': parking.address,
              'lat': parking.lat,
              'lng': parking.lng,
              'totalSpots': parking.totalSpots,
              'availableSpots': parking.availableSpots,
            },
          ]);
        case 'GET /api/v1/me/favorites':
          return const StubResponse(200, <Object>[]);
        case 'GET /api/v1/me/preferences':
          return const StubResponse(200, <String, Object>{});
      }
      return StubResponse.error(404, 'NOT_FOUND');
    });
    final tokens = InMemoryTokenStore();
    final client = stubbedClient(adapter, tokens);
    final repositories = AppRepositories(
      auth: ApiAuthRepository(client, tokens, citySlug: 'demo'),
      config: ApiConfigRepository(client),
      parkings: ApiParkingsRepository(client, citySlug: 'demo'),
      reservations: ApiReservationsRepository(client),
      access: ApiAccessRepository(client),
      preferences: ApiPreferencesRepository(client),
      apiClient: client,
    );
    final versionBackend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
    );

    await tester.pumpWidget(AparcabicisApp(
      cityConfig: demoCity,
      repositories: repositories,
      biometricAuthenticator: _NoBiometrics(),
      versionCheckService: upToDateVersionCheck(versionBackend),
    ));
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    // Sin sesión guardada, el arranque no pide datos de usuario.
    expect(adapter.requests, isEmpty);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'a@b.com');
    await tester.enterText(fields.at(1), 'Clave-1234!');
    final loginButton = find.widgetWithText(ElevatedButton, 'Iniciar sesión');
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    await pumpUntil(tester, () => find.text('Abrir puerta').evaluate().isNotEmpty);

    expect(find.byType(ActiveReservationScreen), findsOneWidget);
    return adapter;
  }

  testWidgets(
      'iniciar sesión con un uso en curso enseña la reserva con sus botones y '
      'su mapa', (tester) async {
    final adapter = await loginWithOngoingUse(tester, parkingsWork: () => true);

    expect(adapter.to('/api/v1/parkings'), isNotEmpty);
    expect(find.text('Abrir puerta'), findsOneWidget);
    expect(find.text('Finalizar uso'), findsOneWidget);
    expect(find.byType(GoogleMap), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'si los aparcamientos no llegan, la reserva se ve igual con sus botones '
      'y «Reintentar» trae el mapa', (tester) async {
    var parkingsWork = false;
    final adapter =
        await loginWithOngoingUse(tester, parkingsWork: () => parkingsWork);

    await pumpUntil(
      tester,
      () => find.text('No se ha podido cargar el mapa').evaluate().isNotEmpty,
    );

    // Sin lista de aparcamientos: nombre y botones salen de la reserva.
    expect(find.text('Abrir puerta'), findsOneWidget);
    expect(find.text('Finalizar uso'), findsOneWidget);
    expect(find.text(demoCity.seedParkings.first.name), findsOneWidget);
    expect(find.byType(GoogleMap), findsNothing);
    expect(find.text('No se ha podido cargar el mapa'), findsOneWidget);

    parkingsWork = true;
    final before = adapter.to('/api/v1/parkings').length;
    await tester.tap(find.text('Reintentar'));
    await pumpUntil(tester, () => find.byType(GoogleMap).evaluate().isNotEmpty);

    expect(adapter.to('/api/v1/parkings').length, greaterThan(before));
    expect(find.byType(GoogleMap), findsOneWidget);
    expect(find.text('No se ha podido cargar el mapa'), findsNothing);
    expect(find.text('Abrir puerta'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}

/// Avanza a pasos cortos hasta que se cumple [done]. No espera de más: con el
/// mapa en pantalla, el reloj de la reserva lo repinta cada segundo y el canal
/// de mapas del test no sabe responder a esa actualización.
Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await settle(tester, const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Deja correr el trabajo asíncrono real (el cliente HTTP simulado responde
/// fuera del reloj falso del test).
Future<void> settle(
  WidgetTester tester, [
  Duration duration = const Duration(milliseconds: 200),
]) =>
    tester.runAsync(() => Future<void>.delayed(duration));
