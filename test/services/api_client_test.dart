// test/services/api_client_test.dart

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aparcabicis4/repositories/repository_exception.dart';

import '../support/api_doubles.dart';

const _prefix = '/api/v1';

Matcher _throwsCode(String code) => throwsA(
      isA<RepositoryException>().having((e) => e.code, 'code', code),
    );

void main() {
  group('peticiones con sesión', () {
    test('llevan el access token y respetan el prefijo de la URL base',
        () async {
      final adapter = StubAdapter((_) => const StubResponse(200, {'ok': true}));
      final client = stubbedClient(
        adapter,
        InMemoryTokenStore(accessToken: 'acc-1', refreshToken: 'ref-1'),
      );

      final body = await client.get('/bootstrap');

      expect(body, {'ok': true});
      expect(adapter.requests.single.path, '$_prefix/bootstrap');
      expect(adapter.requests.single.authorization, 'Bearer acc-1');
    });

    test('sin sesión no se llama al servidor', () async {
      final adapter = StubAdapter((_) => const StubResponse(200));
      final client = stubbedClient(adapter, InMemoryTokenStore());

      await expectLater(
        client.get('/bootstrap'),
        _throwsCode(RepositoryErrorCodes.unauthenticated),
      );
      expect(adapter.requests, isEmpty);
    });

    test('las rutas públicas no mandan token aunque lo haya', () async {
      final adapter = StubAdapter((_) => const StubResponse(200, {}));
      final client = stubbedClient(
        adapter,
        InMemoryTokenStore(accessToken: 'acc-1', refreshToken: 'ref-1'),
      );

      await client.post('/check_version', data: {}, authenticated: false);

      expect(adapter.requests.single.authorization, isNull);
    });
  });

  group('renovación de la sesión', () {
    test('un 401 renueva la sesión, guarda los tokens nuevos y repite',
        () async {
      final tokens =
          InMemoryTokenStore(accessToken: 'caducado', refreshToken: 'ref-1');
      final adapter = StubAdapter((request) {
        if (request.path == '$_prefix/auth/refresh') {
          return const StubResponse(
            200,
            {'accessToken': 'acc-2', 'refreshToken': 'ref-2'},
          );
        }
        return request.authorization == 'Bearer acc-2'
            ? const StubResponse(200, {'id': 'r1'})
            : StubResponse.error(401, 'UNAUTHENTICATED');
      });
      final client = stubbedClient(adapter, tokens);

      final body = await client.get('/reservations/current');

      expect(body, {'id': 'r1'});
      expect(tokens.accessToken, 'acc-2');
      expect(tokens.refreshToken, 'ref-2');

      final refresh = adapter.to('$_prefix/auth/refresh').single;
      expect(refresh.body, {'refreshToken': 'ref-1'});
      // El refresh se identifica con el refresh token, no con el access caducado.
      expect(refresh.authorization, isNull);
    });

    test('tres peticiones a la vez con el token caducado renuevan UNA vez',
        () async {
      // El refresh token es de un solo uso: un segundo uso lo interpreta el
      // servidor como robo y cierra todas las sesiones del usuario.
      final tokens =
          InMemoryTokenStore(accessToken: 'caducado', refreshToken: 'ref-1');
      final refreshGate = Completer<void>();
      final adapter = StubAdapter((request) async {
        if (request.path == '$_prefix/auth/refresh') {
          await refreshGate.future;
          return const StubResponse(
            200,
            {'accessToken': 'acc-2', 'refreshToken': 'ref-2'},
          );
        }
        return request.authorization == 'Bearer acc-2'
            ? StubResponse(200, {'path': request.path})
            : StubResponse.error(401, 'UNAUTHENTICATED');
      });
      final client = stubbedClient(adapter, tokens);

      final pending = Future.wait([
        client.get('/bootstrap'),
        client.get('/parkings'),
        client.get('/reservations/current'),
      ]);
      // Las tres han recibido ya su 401 y esperan a la misma renovación.
      await pumpEventQueue();
      refreshGate.complete();
      final results = await pending;

      expect(adapter.to('$_prefix/auth/refresh'), hasLength(1));
      expect(results, [
        {'path': '$_prefix/bootstrap'},
        {'path': '$_prefix/parkings'},
        {'path': '$_prefix/reservations/current'},
      ]);
    });

    test('una petición que llega tarde reutiliza la sesión ya renovada',
        () async {
      // Su 401 llega cuando otra petición ya ha renovado: no vuelve a renovar.
      final tokens =
          InMemoryTokenStore(accessToken: 'caducado', refreshToken: 'ref-1');
      late StubAdapter adapter;
      adapter = StubAdapter((request) async {
        if (request.authorization == 'Bearer caducado') {
          // Mientras esta petición estaba en vuelo, otra renovó la sesión.
          await tokens.save(accessToken: 'acc-2', refreshToken: 'ref-2');
          return StubResponse.error(401, 'UNAUTHENTICATED');
        }
        return const StubResponse(200, {'ok': true});
      });
      final client = stubbedClient(adapter, tokens);

      expect(await client.get('/parkings'), {'ok': true});
      expect(adapter.to('$_prefix/auth/refresh'), isEmpty);
    });

    test('si el servidor rechaza el refresh, se borra la sesión y se avisa',
        () async {
      final tokens =
          InMemoryTokenStore(accessToken: 'caducado', refreshToken: 'revocado');
      final adapter =
          StubAdapter((_) => StubResponse.error(401, 'UNAUTHENTICATED'));
      final client = stubbedClient(adapter, tokens);
      var expired = 0;
      client.onSessionExpired = () => expired++;

      await expectLater(
        client.get('/bootstrap'),
        _throwsCode(RepositoryErrorCodes.unauthenticated),
      );

      expect(tokens.accessToken, isNull);
      expect(tokens.refreshToken, isNull);
      expect(expired, 1);
    });

    test('un fallo de red al renovar NO cierra la sesión', () async {
      // Entrar en un garaje sin cobertura no puede echar al usuario de la app.
      final tokens =
          InMemoryTokenStore(accessToken: 'caducado', refreshToken: 'ref-1');
      final adapter = StubAdapter((request) {
        if (request.path == '$_prefix/auth/refresh') {
          throw networkFailure(request);
        }
        return StubResponse.error(401, 'UNAUTHENTICATED');
      });
      final client = stubbedClient(adapter, tokens);
      var expired = 0;
      client.onSessionExpired = () => expired++;

      await expectLater(
        client.get('/bootstrap'),
        _throwsCode(RepositoryErrorCodes.networkError),
      );

      expect(tokens.accessToken, 'caducado');
      expect(tokens.refreshToken, 'ref-1');
      expect(expired, 0);
    });

    test('un error del servidor al renovar tampoco la cierra', () async {
      final tokens =
          InMemoryTokenStore(accessToken: 'caducado', refreshToken: 'ref-1');
      final adapter = StubAdapter((request) {
        return request.path == '$_prefix/auth/refresh'
            ? StubResponse.error(500, 'INTERNAL_ERROR')
            : StubResponse.error(401, 'UNAUTHENTICATED');
      });
      final client = stubbedClient(adapter, tokens);

      await expectLater(
        client.get('/bootstrap'),
        _throwsCode(RepositoryErrorCodes.internalError),
      );
      expect(tokens.refreshToken, 'ref-1');
    });

    test('un 401 en una ruta pública no intenta renovar nada', () async {
      // Es la contraseña incorrecta del login, no una sesión caducada.
      final adapter =
          StubAdapter((_) => StubResponse.error(401, 'INVALID_CREDENTIALS'));
      final client = stubbedClient(
        adapter,
        InMemoryTokenStore(accessToken: 'acc-1', refreshToken: 'ref-1'),
      );

      await expectLater(
        client.post('/auth/login', data: {}, authenticated: false),
        _throwsCode(RepositoryErrorCodes.invalidCredentials),
      );
      expect(adapter.requests, hasLength(1));
    });
  });

  group('errores', () {
    late InMemoryTokenStore tokens;

    setUp(() {
      tokens = InMemoryTokenStore(accessToken: 'acc-1', refreshToken: 'ref-1');
    });

    test('el código y el mensaje salen del cuerpo del contrato', () async {
      final adapter = StubAdapter(
        (_) => StubResponse.error(409, 'PARKING_FULL', 'No quedan plazas.'),
      );
      final client = stubbedClient(adapter, tokens);

      await expectLater(
        client.post('/reservations', data: {'parkingId': 'p1'}),
        throwsA(
          isA<RepositoryException>()
              .having((e) => e.code, 'code', 'PARKING_FULL')
              .having((e) => e.message, 'message', 'No quedan plazas.'),
        ),
      );
    });

    test('un 429 conserva los segundos de espera que pide el servidor',
        () async {
      final adapter = StubAdapter(
        (_) => const StubResponse(
          429,
          {
            'error': {'code': 'TOO_MANY_ATTEMPTS', 'message': 'Espera.'},
          },
          {'retry-after': '120'},
        ),
      );
      final client = stubbedClient(adapter, tokens);

      await expectLater(
        client.post('/auth/login', data: {}, authenticated: false),
        throwsA(
          isA<RepositoryException>()
              .having((e) => e.code, 'code', 'TOO_MANY_ATTEMPTS')
              .having((e) => e.retryAfterSeconds, 'retryAfter', 120),
        ),
      );
    });

    test('una respuesta que no es del contrato se clasifica por su estado',
        () async {
      // Un 502 del hosting o una página de mantenimiento: no hay JSON.
      var status = 502;
      final adapter = StubAdapter((_) => StubResponse(status));
      final client = stubbedClient(adapter, tokens);

      await expectLater(
        client.get('/parkings'),
        _throwsCode(RepositoryErrorCodes.internalError),
      );

      status = 404;
      await expectLater(
        client.get('/parkings/x'),
        _throwsCode(RepositoryErrorCodes.notFound),
      );
    });

    test('sin conexión o sin respuesta a tiempo es NETWORK_ERROR', () async {
      for (final type in [
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final adapter =
            StubAdapter((request) => throw networkFailure(request, type: type));
        final client = stubbedClient(adapter, tokens);

        await expectLater(
          client.get('/parkings'),
          _throwsCode(RepositoryErrorCodes.networkError),
        );
      }
    });

    test('un 204 sin cuerpo no es un error', () async {
      final adapter = StubAdapter((_) => const StubResponse(204));
      final client = stubbedClient(adapter, tokens);

      await expectLater(client.delete('/parkings/p1/favorite'), completes);
    });
  });

  group('cerrar sesión', () {
    test('revoca el refresh token en el servidor y borra los tokens',
        () async {
      final tokens =
          InMemoryTokenStore(accessToken: 'acc-1', refreshToken: 'ref-1');
      final adapter = StubAdapter((_) => const StubResponse(204));
      final client = stubbedClient(adapter, tokens);

      await client.revokeSession();

      final logout = adapter.requests.single;
      expect(logout.path, '$_prefix/auth/logout');
      expect(logout.body, {'refreshToken': 'ref-1'});
      expect(logout.authorization, 'Bearer acc-1');
      expect(tokens.accessToken, isNull);
      expect(tokens.refreshToken, isNull);
    });

    test('con el access caducado, revoca el refresh token NUEVO', () async {
      // Renovar rota el refresh token: revocar el viejo dejaría vivo el nuevo.
      final tokens =
          InMemoryTokenStore(accessToken: 'caducado', refreshToken: 'ref-1');
      final adapter = StubAdapter((request) {
        if (request.path == '$_prefix/auth/refresh') {
          return const StubResponse(
            200,
            {'accessToken': 'acc-2', 'refreshToken': 'ref-2'},
          );
        }
        return request.authorization == 'Bearer acc-2'
            ? const StubResponse(204)
            : StubResponse.error(401, 'UNAUTHENTICATED');
      });
      final client = stubbedClient(adapter, tokens);

      await client.revokeSession();

      expect(adapter.to('$_prefix/auth/logout').last.body,
          {'refreshToken': 'ref-2'});
      expect(tokens.refreshToken, isNull);
    });

    test('sin cobertura se borran igualmente los tokens del dispositivo',
        () async {
      final tokens =
          InMemoryTokenStore(accessToken: 'acc-1', refreshToken: 'ref-1');
      final adapter = StubAdapter((request) => throw networkFailure(request));
      final client = stubbedClient(adapter, tokens);

      await expectLater(
        client.revokeSession(),
        _throwsCode(RepositoryErrorCodes.networkError),
      );
      expect(tokens.accessToken, isNull);
      expect(tokens.refreshToken, isNull);
    });

    test('si la sesión ya no valía, cerrar sesión no dispara el aviso de '
        'sesión caducada', () async {
      // El usuario ya está saliendo: no hay que llevarlo al login otra vez.
      final tokens =
          InMemoryTokenStore(accessToken: 'caducado', refreshToken: 'revocado');
      final adapter =
          StubAdapter((_) => StubResponse.error(401, 'UNAUTHENTICATED'));
      final client = stubbedClient(adapter, tokens);
      var expired = 0;
      client.onSessionExpired = () => expired++;

      await expectLater(
        client.revokeSession(),
        _throwsCode(RepositoryErrorCodes.unauthenticated),
      );
      expect(expired, 0);
      expect(tokens.refreshToken, isNull);
    });

    test('sin sesión guardada no hace nada', () async {
      final adapter = StubAdapter((_) => const StubResponse(204));
      final client = stubbedClient(adapter, InMemoryTokenStore());

      await client.revokeSession();

      expect(adapter.requests, isEmpty);
    });
  });
}
