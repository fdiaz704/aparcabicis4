// test/repositories/api_repositories_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:aparcabicis4/models/access_result.dart';
import 'package:aparcabicis4/models/reservation.dart';
import 'package:aparcabicis4/models/version_check.dart';
import 'package:aparcabicis4/repositories/api/api_access_repository.dart';
import 'package:aparcabicis4/repositories/api/api_auth_repository.dart';
import 'package:aparcabicis4/repositories/api/api_config_repository.dart';
import 'package:aparcabicis4/repositories/api/api_parkings_repository.dart';
import 'package:aparcabicis4/repositories/api/api_preferences_repository.dart';
import 'package:aparcabicis4/repositories/api/api_reservations_repository.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';

import '../support/api_doubles.dart';

/// Respuestas copiadas de lo que devuelve `aparcabicis4-api` (specs/04-API.md).
/// Si el backend cambia una clave, estos tests son los que tienen que fallar.

const _prefix = '/api/v1';

const _userJson = {
  'id': 'u-1',
  'email': 'ana@b.com',
  'name': null,
  'phone': null,
  'notificationsEnabled': true,
  'locale': null,
};

const _sessionJson = {
  'user': _userJson,
  'accessToken': 'acc-1',
  'refreshToken': 'ref-1',
};

Map<String, Object?> _parkingJson(String id, {int available = 7}) => {
      'id': id,
      'name': 'Plaça d\'Espanya',
      'address': 'Plaça d\'Espanya, 1',
      'lat': 39.576,
      'lng': 2.654,
      'totalSpots': 20,
      'availableSpots': available,
      'status': 'operational',
      'allowedTypes': ['scooter', 'bike', 'ebike'],
      'openingHours': null,
      'photos': <String>[],
      'isFavorite': false,
      'distanceMeters': null,
    };

Map<String, Object?> _reservationJson(
  String id, {
  String status = 'pending',
  String? checkinAt,
  String? maxUntil,
  String? checkoutAt,
}) =>
    {
      'id': id,
      'parkingId': '5245',
      'parkingName': 'Plaça d\'Espanya',
      'parkingAddress': 'Plaça d\'Espanya, 1',
      'status': status,
      'createdAt': '2026-07-10T10:00:00+00:00',
      'expiresAt': '2026-07-10T10:30:00+00:00',
      'checkinAt': checkinAt,
      'maxUntil': maxUntil,
      'checkoutAt': checkoutAt,
      'priceCents': 0,
      'currency': 'EUR',
    };

Matcher _throwsCode(String code) => throwsA(
      isA<RepositoryException>().having((e) => e.code, 'code', code),
    );

void main() {
  late InMemoryTokenStore tokens;

  setUp(() {
    tokens = InMemoryTokenStore(accessToken: 'acc-0', refreshToken: 'ref-0');
  });

  group('ApiAuthRepository', () {
    test('login devuelve la sesión y deja los tokens listos para el cliente',
        () async {
      tokens = InMemoryTokenStore();
      final adapter = StubAdapter((_) => const StubResponse(200, _sessionJson));
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'demo',
      );

      final session =
          await repository.login(email: ' ana@b.com ', password: 'Secreta-1!');

      expect(session.user.email, 'ana@b.com');
      expect(session.user.id, 'u-1');
      expect(tokens.accessToken, 'acc-1');
      expect(tokens.refreshToken, 'ref-1');

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '$_prefix/auth/login');
      expect(request.body, {'email': 'ana@b.com', 'password': 'Secreta-1!'});
      expect(request.authorization, isNull);
    });

    test('credenciales incorrectas no dejan ningún token guardado', () async {
      tokens = InMemoryTokenStore();
      final adapter =
          StubAdapter((_) => StubResponse.error(401, 'INVALID_CREDENTIALS'));
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'demo',
      );

      await expectLater(
        repository.login(email: 'ana@b.com', password: 'mala'),
        _throwsCode(RepositoryErrorCodes.invalidCredentials),
      );
      expect(tokens.accessToken, isNull);
    });

    test('registrarse no abre sesión, manda la ciudad de la app y no la '
        'confirmación', () async {
      tokens = InMemoryTokenStore();
      final adapter = StubAdapter((_) => const StubResponse(201, _sessionJson));
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'palma',
      );

      await repository.register(
        email: 'ana@b.com',
        password: 'Secreta-1!',
        confirmPassword: 'Secreta-1!',
      );

      expect(adapter.requests.single.path, '$_prefix/auth/register');
      expect(
        adapter.requests.single.body,
        {'email': 'ana@b.com', 'password': 'Secreta-1!', 'city': 'palma'},
      );
      expect(tokens.accessToken, isNull);
    });

    test('contraseñas distintas se rechazan sin llamar al servidor', () async {
      final adapter = StubAdapter((_) => const StubResponse(201, _sessionJson));
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'demo',
      );

      await expectLater(
        repository.register(
          email: 'ana@b.com',
          password: 'Secreta-1!',
          confirmPassword: 'Otra-2!',
        ),
        _throwsCode(RepositoryErrorCodes.passwordMismatch),
      );
      expect(adapter.requests, isEmpty);
    });

    test('donde el alta no se hace desde la app, llega REGISTRATION_CLOSED',
        () async {
      final adapter =
          StubAdapter((_) => StubResponse.error(403, 'REGISTRATION_CLOSED'));
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'demo',
      );

      await expectLater(
        repository.register(
          email: 'ana@b.com',
          password: 'Secreta-1!',
          confirmPassword: 'Secreta-1!',
        ),
        _throwsCode(RepositoryErrorCodes.registrationClosed),
      );
    });

    test('recuperar contraseña acepta el 202 sin cuerpo', () async {
      final adapter = StubAdapter((_) => const StubResponse(202));
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'demo',
      );

      await repository.forgotPassword('ana@b.com');

      expect(adapter.requests.single.path, '$_prefix/auth/forgot-password');
      expect(adapter.requests.single.body, {'email': 'ana@b.com'});
    });

    test('resetPassword envía el código sin espacios y la contraseña nueva, '
        'sin sesión', () async {
      final adapter = StubAdapter((_) => const StubResponse(200));
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'demo',
      );

      await repository.resetPassword(
        token: '  abc123\n',
        newPassword: 'Nueva-Clave9!',
      );

      expect(adapter.requests.single.path, '$_prefix/auth/reset-password');
      expect(adapter.requests.single.body, {
        'token': 'abc123',
        'newPassword': 'Nueva-Clave9!',
      });
      expect(adapter.requests.single.authorization, isNull);
    });

    test('resetPassword con un código caducado falla con INVALID_CREDENTIALS',
        () async {
      final adapter = StubAdapter(
        (_) => StubResponse.error(422, 'INVALID_CREDENTIALS'),
      );
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'demo',
      );

      await expectLater(
        repository.resetPassword(token: 'viejo', newPassword: 'Nueva-Clave9!'),
        _throwsCode(RepositoryErrorCodes.invalidCredentials),
      );
    });

    test('logout revoca la sesión en el servidor y borra los tokens', () async {
      final adapter = StubAdapter((_) => const StubResponse(204));
      final repository = ApiAuthRepository(
        stubbedClient(adapter, tokens),
        tokens,
        citySlug: 'demo',
      );

      await repository.logout();

      expect(adapter.requests.single.path, '$_prefix/auth/logout');
      expect(adapter.requests.single.body, {'refreshToken': 'ref-0'});
      expect(tokens.refreshToken, isNull);
    });

    group('cambio de contraseña y baja (con las credenciales tecleadas)', () {
      // El login efímero responde acc-1/ref-1; en el dispositivo hay acc-0/ref-0.
      StubAdapter adapterWith(StubResponse Function(RecordedRequest) operation) =>
          StubAdapter((request) {
            if (request.path == '$_prefix/auth/login') {
              return const StubResponse(200, _sessionJson);
            }
            if (request.path == '$_prefix/auth/logout') {
              return const StubResponse(204);
            }
            return operation(request);
          });

      ApiAuthRepository repositoryWith(StubAdapter adapter) => ApiAuthRepository(
            stubbedClient(adapter, tokens),
            tokens,
            citySlug: 'demo',
          );

      test('cambiar la contraseña actúa sobre la cuenta del formulario y '
          'conserva la sesión del dispositivo', () async {
        final adapter = adapterWith((_) => const StubResponse(204));

        await repositoryWith(adapter).changePassword(
          email: ' ana@b.com ',
          currentPassword: 'Secreta-1!',
          newPassword: 'Nueva-2?',
          confirmNewPassword: 'Nueva-2?',
        );

        final [login, change] = adapter.requests;
        expect(login.path, '$_prefix/auth/login');
        expect(login.authorization, isNull);
        expect(login.body, {'email': 'ana@b.com', 'password': 'Secreta-1!'});

        expect(change.method, 'POST');
        expect(change.path, '$_prefix/me/change-password');
        // Con la sesión de las credenciales tecleadas, no con la guardada.
        expect(change.authorization, 'Bearer acc-1');
        expect(change.body, {
          'currentPassword': 'Secreta-1!',
          'newPassword': 'Nueva-2?',
          'refreshToken': 'ref-0',
        });

        // La sesión efímera no se guarda y la del dispositivo no se toca.
        expect(tokens.accessToken, 'acc-0');
        expect(tokens.refreshToken, 'ref-0');
      });

      test('sin sesión en el dispositivo no hay nada que conservar', () async {
        tokens = InMemoryTokenStore();
        final adapter = adapterWith((_) => const StubResponse(204));

        await repositoryWith(adapter).changePassword(
          email: 'ana@b.com',
          currentPassword: 'Secreta-1!',
          newPassword: 'Nueva-2?',
          confirmNewPassword: 'Nueva-2?',
        );

        expect(adapter.requests.last.body, {
          'currentPassword': 'Secreta-1!',
          'newPassword': 'Nueva-2?',
        });
        expect(tokens.accessToken, isNull);
      });

      test('lo que se puede rechazar sin red no llega al servidor', () async {
        final adapter = adapterWith((_) => const StubResponse(204));
        final repository = repositoryWith(adapter);

        await expectLater(
          repository.changePassword(
            email: 'ana@b.com',
            currentPassword: 'Secreta-1!',
            newPassword: 'Nueva-2?',
            confirmNewPassword: 'Otra-3!',
          ),
          _throwsCode(RepositoryErrorCodes.passwordMismatch),
        );
        await expectLater(
          repository.changePassword(
            email: 'ana@b.com',
            currentPassword: 'Secreta-1!',
            newPassword: 'Secreta-1!',
            confirmNewPassword: 'Secreta-1!',
          ),
          _throwsCode(RepositoryErrorCodes.samePassword),
        );
        expect(adapter.requests, isEmpty);
      });

      test('con credenciales incorrectas no se intenta la operación', () async {
        final adapter = StubAdapter(
          (_) => StubResponse.error(401, 'INVALID_CREDENTIALS'),
        );

        await expectLater(
          repositoryWith(adapter).changePassword(
            email: 'ana@b.com',
            currentPassword: 'mala',
            newPassword: 'Nueva-2?',
            confirmNewPassword: 'Nueva-2?',
          ),
          _throwsCode(RepositoryErrorCodes.invalidCredentials),
        );

        expect(adapter.requests.single.path, '$_prefix/auth/login');
        expect(tokens.accessToken, 'acc-0');
      });

      test('si la operación falla, la sesión efímera se cierra y el error '
          'es el de la operación', () async {
        final adapter =
            adapterWith((_) => StubResponse.error(422, 'WEAK_PASSWORD'));

        await expectLater(
          repositoryWith(adapter).changePassword(
            email: 'ana@b.com',
            currentPassword: 'Secreta-1!',
            newPassword: 'floja',
            confirmNewPassword: 'floja',
          ),
          _throwsCode(RepositoryErrorCodes.weakPassword),
        );

        final logout = adapter.requests.last;
        expect(logout.path, '$_prefix/auth/logout');
        expect(logout.authorization, 'Bearer acc-1');
        expect(logout.body, {'refreshToken': 'ref-1'});
        expect(tokens.refreshToken, 'ref-0');
      });

      test('un 401 en la operación no renueva ni tumba la sesión guardada',
          () async {
        final adapter =
            adapterWith((_) => StubResponse.error(401, 'UNAUTHENTICATED'));
        var expired = 0;
        final client = stubbedClient(adapter, tokens)
          ..onSessionExpired = () => expired++;

        await expectLater(
          ApiAuthRepository(client, tokens, citySlug: 'demo').deleteAccount(
            email: 'ana@b.com',
            password: 'Secreta-1!',
            confirmPassword: 'Secreta-1!',
          ),
          _throwsCode(RepositoryErrorCodes.unauthenticated),
        );

        expect(
          adapter.requests.map((r) => r.path),
          isNot(contains('$_prefix/auth/refresh')),
        );
        expect(expired, 0);
        expect(tokens.accessToken, 'acc-0');
      });

      test('la baja se hace sobre la cuenta del formulario y no toca los '
          'tokens guardados', () async {
        final adapter = adapterWith((_) => const StubResponse(204));

        await repositoryWith(adapter).deleteAccount(
          email: 'ana@b.com',
          password: 'Secreta-1!',
          confirmPassword: 'Secreta-1!',
        );

        final [login, delete] = adapter.requests;
        expect(login.path, '$_prefix/auth/login');
        expect(delete.method, 'DELETE');
        expect(delete.path, '$_prefix/me');
        expect(delete.authorization, 'Bearer acc-1');
        expect(delete.body, {'password': 'Secreta-1!'});

        // Pueden ser de otra cuenta: decidir si se borran es cosa del provider.
        expect(tokens.accessToken, 'acc-0');
      });

      test('la baja con una reserva en curso llega como conflicto', () async {
        final adapter =
            adapterWith((_) => StubResponse.error(409, 'RESERVATION_CONFLICT'));

        await expectLater(
          repositoryWith(adapter).deleteAccount(
            email: 'ana@b.com',
            password: 'Secreta-1!',
            confirmPassword: 'Secreta-1!',
          ),
          _throwsCode(RepositoryErrorCodes.reservationConflict),
        );
      });
    });
  });

  group('ApiConfigRepository', () {
    test('bootstrap: perfil, parámetros, estadísticas y reserva en curso',
        () async {
      final adapter = StubAdapter(
        (_) => StubResponse(200, {
          'user': _userJson,
          'params': {
            'reservationWindowMin': 30,
            'maxUseMin': 840,
            'reservationWarningsMin': [10, 5],
            'useWarningsMin': [30, 15, 5],
            'overstayIntervalMin': 30,
          },
          'stats': {
            'totalUses': 12,
            'totalMinutes': 940,
            'favoriteParkingId': '5245',
          },
          'currentReservation': _reservationJson('260710-45-01-43200'),
        }),
      );
      final repository = ApiConfigRepository(stubbedClient(adapter, tokens));

      final bootstrap = await repository.getBootstrap();

      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.path, '$_prefix/bootstrap');
      expect(bootstrap.user.email, 'ana@b.com');
      expect(bootstrap.params.maxUseMin, 840);
      expect(bootstrap.stats.totalMinutes, 940);
      expect(bootstrap.currentReservation?.id, '260710-45-01-43200');
      expect(bootstrap.hasOngoingReservation, isTrue);
    });

    test('bootstrap sin reserva en curso', () async {
      final adapter = StubAdapter(
        (_) => const StubResponse(200, {
          'user': _userJson,
          'params': {
            'reservationWindowMin': 30,
            'maxUseMin': 840,
            'reservationWarningsMin': [10, 5],
            'useWarningsMin': [30, 15, 5],
            'overstayIntervalMin': 30,
          },
          'stats': {
            'totalUses': 0,
            'totalMinutes': 0,
            'favoriteParkingId': null,
          },
          'currentReservation': null,
        }),
      );
      final repository = ApiConfigRepository(stubbedClient(adapter, tokens));

      expect((await repository.getBootstrap()).hasOngoingReservation, isFalse);
    });

    test('check_version es público y manda la versión instalada', () async {
      tokens = InMemoryTokenStore();
      final adapter = StubAdapter(
        (_) => const StubResponse(200, {
          'latest_version': '1.2.0',
          'latest_build': 7,
          'force_update': true,
          'url': 'https://play.google.com/store/apps/details?id=x',
          'client_known': true,
        }),
      );
      final repository = ApiConfigRepository(stubbedClient(adapter, tokens));

      final result = await repository.checkVersion(
        const VersionCheckRequest(
          platform: 'android',
          versionCode: '1.0.0',
          buildNumber: 1,
        ),
      );

      expect(adapter.requests.single.path, '$_prefix/check_version');
      expect(adapter.requests.single.authorization, isNull);
      expect(adapter.requests.single.body, {
        'platform': 'android',
        'version_code': '1.0.0',
        'build_number': 1,
      });
      expect(result.forceUpdate, isTrue);
      expect(result.latestBuild, 7);
    });
  });

  group('ApiParkingsRepository', () {
    ApiParkingsRepository repositoryWith(StubAdapter adapter) =>
        ApiParkingsRepository(stubbedClient(adapter, tokens), citySlug: 'palma');

    test('lista los aparcamientos de la ciudad del flavor', () async {
      final adapter = StubAdapter(
        (_) => StubResponse(200, [
          _parkingJson('5245'),
          _parkingJson('5312', available: 0),
        ]),
      );

      final parkings = await repositoryWith(adapter).getParkings();

      expect(adapter.requests.single.path, '$_prefix/parkings');
      expect(adapter.requests.single.query, {'city': 'palma'});
      expect(parkings.map((p) => p.id), ['5245', '5312']);
      expect(parkings.first.availableSpots, 7);
      expect(parkings.first.lat, 39.576);
    });

    test('un aparcamiento que no existe es null, no una excepción', () async {
      final adapter = StubAdapter((_) => StubResponse.error(404, 'NOT_FOUND'));

      expect(await repositoryWith(adapter).getParking('9999'), isNull);
      expect(adapter.requests.single.path, '$_prefix/parkings/9999');
    });

    test('los favoritos se leen del servidor', () async {
      final adapter =
          StubAdapter((_) => StubResponse(200, [_parkingJson('5312')]));

      expect(await repositoryWith(adapter).getFavoriteIds(), ['5312']);
      expect(adapter.requests.single.path, '$_prefix/me/favorites');
    });

    test('marcar es PUT y desmarcar es DELETE', () async {
      final adapter =
          StubAdapter((_) => const StubResponse(200, {'status': 'ok'}));
      final repository = repositoryWith(adapter);

      await repository.setFavorite('5245', favorite: true);
      await repository.setFavorite('5245', favorite: false);

      expect(
        adapter.requests.map((r) => '${r.method} ${r.path}'),
        [
          'PUT $_prefix/parkings/5245/favorite',
          'DELETE $_prefix/parkings/5245/favorite',
        ],
      );
    });

    test('un id con barras no puede cambiar la ruta de la petición', () async {
      final adapter =
          StubAdapter((_) => const StubResponse(200, {'status': 'ok'}));

      await repositoryWith(adapter)
          .setFavorite('../../auth/logout', favorite: true);

      expect(adapter.requests.single.path, isNot(contains('/auth/logout')));
      expect(adapter.requests.single.path, endsWith('/favorite'));
    });
  });

  group('ApiReservationsRepository', () {
    ApiReservationsRepository repositoryWith(StubAdapter adapter) =>
        ApiReservationsRepository(stubbedClient(adapter, tokens));

    test('reservar devuelve la reserva pendiente con sus fechas en UTC',
        () async {
      final adapter = StubAdapter(
        (_) => StubResponse(201, _reservationJson('260710-45-01-43200')),
      );

      final reservation =
          await repositoryWith(adapter).createReservation('5245');

      expect(adapter.requests.single.path, '$_prefix/reservations');
      expect(adapter.requests.single.body, {'parkingId': '5245'});
      expect(reservation.status, ReservationStatus.pending);
      expect(reservation.expiresAt, DateTime.utc(2026, 7, 10, 10, 30));
      expect(reservation.expiresAt.isUtc, isTrue);
    });

    test('los conflictos llegan con el código del contrato', () async {
      for (final code in [
        'RESERVATION_CONFLICT',
        'PARKING_FULL',
        'ACCOUNT_SUSPENDED',
        'ACCOUNT_NOT_ACTIVE',
      ]) {
        final adapter = StubAdapter((_) => StubResponse.error(409, code));

        await expectLater(
          repositoryWith(adapter).createReservation('5245'),
          _throwsCode(code),
        );
      }
    });

    test('sin reserva en curso el 404 del contrato es null', () async {
      final adapter = StubAdapter((_) => StubResponse.error(404, 'NOT_FOUND'));

      expect(await repositoryWith(adapter).getCurrentReservation(), isNull);
      expect(adapter.requests.single.path, '$_prefix/reservations/current');
    });

    test('un fallo de red al consultar la reserva NO se confunde con "no hay"',
        () async {
      // Si se devolviera null, la app daría por terminado un uso en curso.
      final adapter = StubAdapter((request) => throw networkFailure(request));

      await expectLater(
        repositoryWith(adapter).getCurrentReservation(),
        _throwsCode(RepositoryErrorCodes.networkError),
      );
    });

    test('cancelar y finalizar llaman a su ruta con el id de la reserva',
        () async {
      final adapter = StubAdapter(
        (request) => StubResponse(
          200,
          _reservationJson(
            '260710-45-01-43200',
            status: request.path.endsWith('/cancel') ? 'cancelled' : 'completed',
          ),
        ),
      );
      final repository = repositoryWith(adapter);

      final cancelled = await repository.cancelReservation('260710-45-01-43200');
      final completed = await repository.checkout('260710-45-01-43200');

      expect(cancelled.status, ReservationStatus.cancelled);
      expect(completed.status, ReservationStatus.completed);
      expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
        'POST $_prefix/reservations/260710-45-01-43200/cancel',
        'POST $_prefix/reservations/260710-45-01-43200/checkout',
      ]);
    });

    test('finalizar con la puerta abierta llega como DOOR_OPEN', () async {
      final adapter = StubAdapter((_) => StubResponse.error(409, 'DOOR_OPEN'));

      await expectLater(
        repositoryWith(adapter).checkout('r1'),
        _throwsCode(RepositoryErrorCodes.doorOpen),
      );
    });

    test('el historial son los usos terminados, sin la reserva en curso',
        () async {
      final adapter = StubAdapter(
        (_) => StubResponse(200, {
          'items': [
            _reservationJson('en-curso', status: 'active'),
            _reservationJson('r3', status: 'completed'),
            _reservationJson('r2', status: 'cancelled'),
            _reservationJson('r1', status: 'expired'),
          ],
          'page': 1,
          'perPage': 100,
          'total': 4,
        }),
      );

      final history = await repositoryWith(adapter).getHistory();

      expect(history.map((r) => r.id), ['r3', 'r2', 'r1']);
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.query, {'page': '1', 'perPage': '100'});
    });

    test('el historial se trae entero aunque venga en varias páginas',
        () async {
      final adapter = StubAdapter((request) {
        final page = int.parse(request.query['page']!);
        return StubResponse(200, {
          'items': [
            for (var i = 0; i < (page == 1 ? 100 : 20); i++)
              _reservationJson('p$page-$i', status: 'completed'),
          ],
          'page': page,
          'perPage': 100,
          'total': 120,
        });
      });

      final history = await repositoryWith(adapter).getHistory();

      expect(history, hasLength(120));
      expect(adapter.requests.map((r) => r.query['page']), ['1', '2']);
    });
  });

  group('ApiAccessRepository', () {
    test('apertura correcta', () async {
      final adapter = StubAdapter(
        (_) => StubResponse(200, {
          'result': 'opened',
          'reservation': _reservationJson(
            'r1',
            status: 'active',
            checkinAt: '2026-07-10T10:05:00+00:00',
            maxUntil: '2026-07-11T00:05:00+00:00',
          ),
        }),
      );
      final repository = ApiAccessRepository(stubbedClient(adapter, tokens));

      final result = await repository.openDoor('r1');

      expect(result.status, AccessStatus.opened);
      expect(adapter.requests.single.method, 'POST');
      expect(adapter.requests.single.path, '$_prefix/reservations/r1/open');
    });

    test('la pasarela caída es el modo degradado, no una excepción', () async {
      final adapter =
          StubAdapter((_) => StubResponse.error(503, 'GATEWAY_UNAVAILABLE'));
      final repository = ApiAccessRepository(stubbedClient(adapter, tokens));

      final result = await repository.openDoor('r1');

      expect(result.status, AccessStatus.timeout);
      expect(result.isDegraded, isTrue);
    });

    test('una reserva que ya no admite apertura sí es una excepción', () async {
      final adapter = StubAdapter(
        (_) => StubResponse.error(409, 'RESERVATION_INVALID_STATE'),
      );
      final repository = ApiAccessRepository(stubbedClient(adapter, tokens));

      await expectLater(
        repository.openDoor('r1'),
        _throwsCode(RepositoryErrorCodes.reservationInvalidState),
      );
    });
  });

  group('ApiPreferencesRepository', () {
    test('avisos e idioma viajan por PATCH /me/preferences', () async {
      final adapter = StubAdapter((_) => const StubResponse(200, _userJson));
      final repository = ApiPreferencesRepository(stubbedClient(adapter, tokens));

      await repository.setNotificationsEnabled(false);
      await repository.setLocale('ca');
      // "El del sistema" es locale null, y tiene que viajar como null.
      await repository.setLocale(null);

      expect(adapter.requests.every((r) => r.method == 'PATCH'), isTrue);
      expect(
        adapter.requests.every((r) => r.path == '$_prefix/me/preferences'),
        isTrue,
      );
      expect(adapter.requests.map((r) => r.body), [
        {'notificationsEnabled': false},
        {'locale': 'ca'},
        {'locale': null},
      ]);
    });
  });
}
