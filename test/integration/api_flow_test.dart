// test/integration/api_flow_test.dart

@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:aparcabicis4/models/access_result.dart';
import 'package:aparcabicis4/models/reservation.dart';
import 'package:aparcabicis4/models/version_check.dart';
import 'package:aparcabicis4/repositories/app_repositories.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';

import '../support/api_doubles.dart';

/// Flujo completo de la app contra una API **de verdad** (aparcabicis4-api
/// servida en local o en el gemelo). Sin dobles: HTTP real, base de datos real.
///
/// No corre en `flutter test` a secas (se salta si falta API_BASE_URL):
///
/// ```bash
/// API_BASE_URL=http://127.0.0.1:8081/api/v1 flutter test test/integration
/// ```
///
/// Variables de entorno:
/// - API_BASE_URL       (obligatoria) URL base de la API.
/// - API_CITY           slug de la ciudad (por defecto `demo`).
/// - API_TEST_EMAIL / API_TEST_PASSWORD   usuario existente. Si faltan, el
///   test registra uno nuevo (solo vale donde el registro está abierto).
///
/// El usuario no debe tener una reserva en curso al empezar, y el test deja
/// todo liberado al terminar. El usuario que registra el propio test se da de
/// baja al final; uno existente (API_TEST_EMAIL) se conserva, con su
/// contraseña de siempre. NO lanzarlo contra producción: reserva una
/// plaza real y abre su puerta.
///
/// Importante: este fichero no inicializa el binding de tests de Flutter, que
/// sustituye el cliente HTTP por uno que responde 400 a todo.

const String _newUserPassword = 'Prueba-E2E-1!';

void main() {
  final baseUrl = Platform.environment['API_BASE_URL'];
  final city = Platform.environment['API_CITY'] ?? 'demo';
  final givenEmail = Platform.environment['API_TEST_EMAIL'];
  final givenPassword = Platform.environment['API_TEST_PASSWORD'];

  final skip = baseUrl == null || baseUrl.isEmpty
      ? 'Define API_BASE_URL para lanzar la prueba contra una API real.'
      : null;

  // La baja solo se prueba con el usuario que registra el propio test: borrar
  // uno existente (API_TEST_EMAIL) dejaría sin cuenta a quien lo prestó.
  final deleteSkip = givenEmail != null
      ? 'La baja no se prueba con un usuario existente (API_TEST_EMAIL).'
      : null;

  late InMemoryTokenStore tokens;
  late AppRepositories api;
  late String email;
  late String password;
  var sessionExpiredCalls = 0;

  setUpAll(() async {
    if (skip != null) return;

    tokens = InMemoryTokenStore();
    api = AppRepositories.api(baseUrl: baseUrl!, citySlug: city, tokens: tokens);
    api.apiClient!.onSessionExpired = () => sessionExpiredCalls++;

    if (givenEmail != null && givenPassword != null) {
      email = givenEmail;
      password = givenPassword;
    } else {
      email = 'e2e-${DateTime.now().microsecondsSinceEpoch}@example.com';
      password = _newUserPassword;
      await api.auth.register(
        email: email,
        password: password,
        confirmPassword: password,
      );
    }
  });

  Matcher throwsCode(String code) => throwsA(
        isA<RepositoryException>().having((e) => e.code, 'code', code),
      );

  test('la comprobación de versión responde sin sesión', () async {
    final result = await api.config.checkVersion(
      const VersionCheckRequest(
        platform: 'android',
        versionCode: '1.0.0',
        buildNumber: 1,
      ),
    );

    expect(result.latestVersion, isNotEmpty);
  }, skip: skip);

  test('sin sesión, lo que la exige falla sin llegar a pedirse', () async {
    await expectLater(
      api.config.getBootstrap(),
      throwsCode(RepositoryErrorCodes.unauthenticated),
    );
  }, skip: skip);

  test('una contraseña incorrecta no abre sesión', () async {
    await expectLater(
      api.auth.login(email: email, password: 'no-es-la-buena'),
      throwsCode(RepositoryErrorCodes.invalidCredentials),
    );
    expect(tokens.accessToken, isNull);
  }, skip: skip);

  test('login y bootstrap', () async {
    final session = await api.auth.login(email: email, password: password);
    expect(session.user.email.toLowerCase(), email.toLowerCase());
    expect(tokens.accessToken, isNotNull);

    final bootstrap = await api.config.getBootstrap();
    expect(bootstrap.user.email.toLowerCase(), email.toLowerCase());
    expect(bootstrap.params.reservationWindowMin, greaterThan(0));
    expect(bootstrap.params.maxUseMin, greaterThan(0));
    expect(
      bootstrap.currentReservation,
      isNull,
      reason: 'El usuario de prueba tiene una reserva en curso: libérala antes.',
    );
  }, skip: skip);

  test('aparcamientos y favoritos', () async {
    final parkings = await api.parkings.getParkings();
    expect(parkings, isNotEmpty);

    final parking = parkings.firstWhere((p) => p.availableSpots > 0);
    expect((await api.parkings.getParking(parking.id))?.name, parking.name);
    expect(await api.parkings.getParking('999999'), isNull);

    await api.parkings.setFavorite(parking.id, favorite: true);
    await api.parkings.setFavorite(parking.id, favorite: true);
    expect(await api.parkings.getFavoriteIds(), contains(parking.id));

    await api.parkings.setFavorite(parking.id, favorite: false);
    expect(await api.parkings.getFavoriteIds(), isNot(contains(parking.id)));
  }, skip: skip);

  test('reservar → abrir (check-in) → abrir otra vez → finalizar → historial',
      () async {
    final before = (await api.parkings.getParkings())
        .firstWhere((p) => p.availableSpots > 0);

    final reservation = await api.reservations.createReservation(before.id);
    expect(reservation.status, ReservationStatus.pending);
    expect(reservation.parkingId, before.id);
    expect(reservation.expiresAt.isUtc, isTrue);
    // La ventana de llegada está en el futuro para ESTE reloj: es contra lo
    // que la app pinta la cuenta atrás.
    expect(reservation.expiresAt.isAfter(DateTime.now()), isTrue);
    expect(
      reservation.expiresAt.difference(DateTime.now()).inMinutes,
      lessThanOrEqualTo(60),
    );

    // La plaza deja de contarse como libre.
    final during = await api.parkings.getParking(before.id);
    expect(during!.availableSpots, before.availableSpots - 1);

    // Una sola reserva a la vez.
    await expectLater(
      api.reservations.createReservation(before.id),
      throwsCode(RepositoryErrorCodes.reservationConflict),
    );

    final current = await api.reservations.getCurrentReservation();
    expect(current?.id, reservation.id);
    expect((await api.config.getBootstrap()).currentReservation?.id,
        reservation.id);

    // No se puede finalizar lo que no se ha empezado.
    await expectLater(
      api.reservations.checkout(reservation.id),
      throwsCode(RepositoryErrorCodes.reservationInvalidState),
    );

    // Primera apertura: check-in.
    final opened = await api.access.openDoor(reservation.id);
    expect(opened.status, AccessStatus.opened);

    final active = await api.reservations.getCurrentReservation();
    expect(active?.id, reservation.id);
    expect(active?.status, ReservationStatus.active);
    expect(active?.checkinAt, isNotNull);
    expect(active!.maxUntil!.isAfter(active.checkinAt!), isTrue);

    // Aperturas intermedias: no cambian el check-in.
    expect((await api.access.openDoor(reservation.id)).isOpened, isTrue);
    expect(
      (await api.reservations.getCurrentReservation())?.checkinAt,
      active.checkinAt,
    );

    // Un uso empezado ya no se cancela.
    await expectLater(
      api.reservations.cancelReservation(reservation.id),
      throwsCode(RepositoryErrorCodes.reservationInvalidState),
    );

    final completed = await api.reservations.checkout(reservation.id);
    expect(completed.status, ReservationStatus.completed);
    expect(completed.checkoutAt, isNotNull);

    expect(await api.reservations.getCurrentReservation(), isNull);
    expect((await api.parkings.getParking(before.id))!.availableSpots,
        before.availableSpots);

    final history = await api.reservations.getHistory();
    final entry = history.firstWhere((r) => r.id == reservation.id);
    expect(entry.status, ReservationStatus.completed);

    final stats = (await api.config.getBootstrap()).stats;
    expect(stats.totalUses, greaterThanOrEqualTo(1));
  }, skip: skip);

  test('reservar → cancelar', () async {
    final parking = (await api.parkings.getParkings())
        .firstWhere((p) => p.availableSpots > 0);

    // El id de reserva del sistema de Palma lleva el segundo del día: dos
    // reservas de la misma plaza en el mismo segundo compartirían id.
    await Future<void>.delayed(const Duration(milliseconds: 1100));

    final reservation = await api.reservations.createReservation(parking.id);
    final cancelled =
        await api.reservations.cancelReservation(reservation.id);

    expect(cancelled.status, ReservationStatus.cancelled);
    expect(await api.reservations.getCurrentReservation(), isNull);

    final history = await api.reservations.getHistory();
    expect(
      history.firstWhere((r) => r.id == reservation.id).status,
      ReservationStatus.cancelled,
    );
  }, skip: skip);

  test('las preferencias se guardan en el servidor', () async {
    await api.preferences.setLocale('ca');
    await api.preferences.setNotificationsEnabled(false);

    var user = (await api.config.getBootstrap()).user;
    expect(user.locale, 'ca');
    expect(user.notificationsEnabled, isFalse);

    await api.preferences.setLocale(null);
    await api.preferences.setNotificationsEnabled(true);

    user = (await api.config.getBootstrap()).user;
    expect(user.locale, isNull);
    expect(user.notificationsEnabled, isTrue);
  }, skip: skip);

  test('con el access token caducado, la sesión se renueva sola', () async {
    final oldRefresh = tokens.refreshToken;
    // Un token que el servidor no acepta, como uno caducado.
    tokens.accessToken = 'caducado.o.manipulado';

    final bootstrap = await api.config.getBootstrap();

    expect(bootstrap.user.email.toLowerCase(), email.toLowerCase());
    expect(tokens.accessToken, isNot('caducado.o.manipulado'));
    // El refresh token rota en cada uso.
    expect(tokens.refreshToken, isNot(oldRefresh));
    expect(sessionExpiredCalls, 0);
  }, skip: skip);

  test('tres peticiones a la vez con el token caducado no rompen la sesión',
      () async {
    // Si cada una renovase por su cuenta, el servidor vería reutilizado el
    // refresh token y cerraría todas las sesiones del usuario.
    tokens.accessToken = 'caducado.o.manipulado';

    final results = await Future.wait<Object?>([
      api.config.getBootstrap(),
      api.parkings.getParkings(),
      api.reservations.getCurrentReservation(),
    ]);

    expect(results[0], isNotNull);
    expect(sessionExpiredCalls, 0);
    // Y la sesión sigue viva después.
    expect((await api.config.getBootstrap()).user.email.toLowerCase(),
        email.toLowerCase());
  }, skip: skip);

  test('cerrar sesión revoca el refresh token en el servidor', () async {
    final oldRefresh = tokens.refreshToken!;

    await api.auth.logout();
    expect(tokens.accessToken, isNull);
    expect(tokens.refreshToken, isNull);

    // Quien conserve una copia de los tokens ya no puede usarlos: el refresh
    // está revocado y la app recibe el aviso de sesión terminada.
    await tokens.save(accessToken: 'caducado.o.manipulado', refreshToken: oldRefresh);
    await expectLater(
      api.config.getBootstrap(),
      throwsCode(RepositoryErrorCodes.unauthenticated),
    );
    expect(sessionExpiredCalls, 1);
    expect(tokens.refreshToken, isNull);
  }, skip: skip);

  test('cambiar la contraseña conserva esta sesión y cierra las demás',
      () async {
    const newPassword = 'Otra-Clave-2?';
    await api.auth.login(email: email, password: password);

    // Otro dispositivo del mismo usuario, con su propia sesión.
    final otherTokens = InMemoryTokenStore();
    final other = AppRepositories.api(
      baseUrl: baseUrl!,
      citySlug: city,
      tokens: otherTokens,
    );
    await other.auth.login(email: email, password: password);

    await expectLater(
      api.auth.changePassword(
        email: email,
        currentPassword: 'no-es-la-buena',
        newPassword: newPassword,
        confirmNewPassword: newPassword,
      ),
      throwsCode(RepositoryErrorCodes.invalidCredentials),
    );
    await expectLater(
      api.auth.changePassword(
        email: email,
        currentPassword: password,
        newPassword: 'floja',
        confirmNewPassword: 'floja',
      ),
      throwsCode(RepositoryErrorCodes.weakPassword),
    );

    await api.auth.changePassword(
      email: email,
      currentPassword: password,
      newPassword: newPassword,
      confirmNewPassword: newPassword,
    );

    // El otro dispositivo se queda fuera en cuanto necesita renovar…
    otherTokens.accessToken = 'caducado.o.manipulado';
    await expectLater(
      other.config.getBootstrap(),
      throwsCode(RepositoryErrorCodes.unauthenticated),
    );

    // …y eso no arrastra a este, que sigue pudiendo renovar su sesión.
    tokens.accessToken = 'caducado.o.manipulado';
    expect(
      (await api.config.getBootstrap()).user.email.toLowerCase(),
      email.toLowerCase(),
    );

    await expectLater(
      other.auth.login(email: email, password: password),
      throwsCode(RepositoryErrorCodes.invalidCredentials),
    );

    // Se deja la contraseña como estaba: el usuario puede ser uno existente.
    await api.auth.changePassword(
      email: email,
      currentPassword: newPassword,
      newPassword: password,
      confirmNewPassword: password,
    );
    await other.auth.login(email: email, password: password);
    await other.auth.logout();
  }, skip: skip);

  test('la baja exige no tener reservas en curso y cierra la cuenta', () async {
    final parking = (await api.parkings.getParkings())
        .firstWhere((p) => p.availableSpots > 0);
    final reservation = await api.reservations.createReservation(parking.id);

    await expectLater(
      api.auth.deleteAccount(
        email: email,
        password: password,
        confirmPassword: password,
      ),
      throwsCode(RepositoryErrorCodes.reservationConflict),
    );

    await api.reservations.cancelReservation(reservation.id);
    await api.auth.deleteAccount(
      email: email,
      password: password,
      confirmPassword: password,
    );

    // La sesión que quedaba abierta deja de valer en el acto.
    final expiredBefore = sessionExpiredCalls;
    await expectLater(
      api.config.getBootstrap(),
      throwsCode(RepositoryErrorCodes.unauthenticated),
    );
    expect(sessionExpiredCalls, expiredBefore + 1);

    await expectLater(
      api.auth.login(email: email, password: password),
      throwsCode(RepositoryErrorCodes.invalidCredentials),
    );
  }, skip: skip ?? deleteSkip);
}
