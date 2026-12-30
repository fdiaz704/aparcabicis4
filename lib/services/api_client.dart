// lib/services/api_client.dart

import 'dart:async';
import 'dart:io' show HttpDate, HttpException;

import 'package:dio/dio.dart';

import '../repositories/repository_exception.dart';
import 'server_clock.dart';
import 'token_store.dart';

// --- Supuestos ---------------------------------------------------------------

/// Tiempo máximo para abrir la conexión con la API.
const Duration kApiConnectTimeout = Duration(seconds: 5);

/// Tiempo máximo esperando la respuesta. La petición más lenta es abrir la
/// puerta: el backend espera a la pasarela hasta 4 s antes de contestar.
const Duration kApiReceiveTimeout = Duration(seconds: 10);

const String _refreshPath = '/auth/refresh';
const String _logoutPath = '/auth/logout';

/// Cliente HTTP de la API (specs/04-API.md).
///
/// Hace tres cosas, y solo aquí:
/// - añade el `Authorization: Bearer` a las peticiones con sesión;
/// - renueva la sesión cuando el access token caduca (`POST /auth/refresh`) y
///   repite la petición, sin que el resto de la app se entere;
/// - convierte cualquier fallo en una [RepositoryException] con el código del
///   contrato, que es por lo que enruta la app.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required TokenStore tokens,
    Dio? dio,
    ServerClock? clock,
    this.onSessionExpired,
  })  : _tokens = tokens,
        _clock = clock ?? ServerClock.instance,
        _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = baseUrl.endsWith('/')
          ? baseUrl.substring(0, baseUrl.length - 1)
          : baseUrl
      ..connectTimeout = kApiConnectTimeout
      ..receiveTimeout = kApiReceiveTimeout
      ..sendTimeout = kApiConnectTimeout
      ..responseType = ResponseType.json
      ..headers['Accept'] = 'application/json'
      // Los estados de error se interpretan aquí, no con excepciones de Dio:
      // un 409 es una respuesta del contrato, no un fallo de transporte.
      ..validateStatus = (_) => true;
  }

  final Dio _dio;
  final TokenStore _tokens;

  /// Se pone en hora con la cabecera `Date` de cada respuesta.
  final ServerClock _clock;

  /// Se invoca cuando la sesión deja de ser recuperable (el refresh token ya
  /// no vale): la app debe volver al login. Los tokens ya se han borrado.
  void Function()? onSessionExpired;

  /// Renovación en curso, compartida por todas las peticiones que la esperan.
  Future<String>? _refreshing;

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
  }) =>
      _send('GET', path, query: query, authenticated: authenticated);

  Future<dynamic> post(
    String path, {
    Object? data,
    bool authenticated = true,
  }) =>
      _send('POST', path, data: data, authenticated: authenticated);

  /// Petición con un access token **dado**, no el de la sesión guardada.
  ///
  /// Para operaciones que se hacen con una sesión efímera (cambiar la
  /// contraseña o dar de baja la cuenta con las credenciales tecleadas). No
  /// lee ni escribe el almacén de tokens y no renueva: si el servidor rechaza
  /// el token, falla sin tocar la sesión que haya abierta en el dispositivo.
  Future<dynamic> sendAs(
    String accessToken,
    String method,
    String path, {
    Object? data,
  }) async {
    final response =
        await _request(method, path, data: data, token: accessToken);

    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) return response.data;

    throw _exceptionFrom(response);
  }

  Future<dynamic> put(String path, {Object? data}) =>
      _send('PUT', path, data: data);

  Future<dynamic> patch(String path, {Object? data}) =>
      _send('PATCH', path, data: data);

  Future<dynamic> delete(String path, {Object? data}) =>
      _send('DELETE', path, data: data);

  /// Cierra la sesión en el servidor (`POST /auth/logout`) y borra los tokens.
  ///
  /// El cuerpo lleva el refresh token **vigente en cada intento**: si el
  /// access token había caducado, la petición renueva antes la sesión y el
  /// refresh token que hay que revocar es el nuevo, no el de antes.
  ///
  /// Los tokens locales se borran siempre, también si el servidor no contesta:
  /// cerrar sesión no puede depender de tener cobertura.
  Future<void> revokeSession() async {
    try {
      if (await _tokens.readRefreshToken() == null) return;
      await _send(
        'POST',
        _logoutPath,
        dataBuilder: () async =>
            {'refreshToken': await _tokens.readRefreshToken()},
        notifyExpiry: false,
      );
    } finally {
      await _tokens.clear();
    }
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Object? data,
    Future<Object?> Function()? dataBuilder,
    Map<String, dynamic>? query,
    bool authenticated = true,
    bool notifyExpiry = true,
  }) async {
    String? token;
    if (authenticated) {
      token = await _tokens.readAccessToken();
      if (token == null) {
        // Sin sesión no se llama al servidor: la respuesta ya se sabe.
        throw const RepositoryException(
          RepositoryErrorCodes.unauthenticated,
          'No hay sesión iniciada.',
        );
      }
    }

    var response = await _request(
      method,
      path,
      data: dataBuilder != null ? await dataBuilder() : data,
      query: query,
      token: token,
    );

    if (authenticated && response.statusCode == 401) {
      // El access token ha caducado (duran minutos): se renueva y se repite.
      final fresh = await _refreshAfter(token!, notifyExpiry: notifyExpiry);
      response = await _request(
        method,
        path,
        data: dataBuilder != null ? await dataBuilder() : data,
        query: query,
        token: fresh,
      );

      if (response.statusCode == 401) {
        await _expireSession(notify: notifyExpiry);
        throw _exceptionFrom(response);
      }
    }

    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) return response.data;

    throw _exceptionFrom(response);
  }

  Future<Response<dynamic>> _request(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    String? token,
  }) async {
    try {
      final sentAt = DateTime.now();
      final response = await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: token == null ? null : {'Authorization': 'Bearer $token'},
        ),
      );
      _observeServerTime(response, sentAt);
      return response;
    } on DioException catch (e) {
      throw RepositoryException(
        RepositoryErrorCodes.networkError,
        _networkMessage(e),
      );
    }
  }

  void _observeServerTime(Response<dynamic> response, DateTime sentAt) {
    final header = response.headers.value('date');
    if (header == null) return;
    try {
      _clock.observe(
        serverDate: HttpDate.parse(header),
        sentAt: sentAt,
        receivedAt: DateTime.now(),
      );
    } on HttpException {
      // Una fecha ilegible no dice nada: se conserva el desfase que hubiera.
    }
  }

  /// Devuelve un access token válido tras caducar [staleToken].
  ///
  /// Varias peticiones pueden descubrir a la vez que el token ha caducado
  /// (el arranque lanza tres en paralelo). Solo UNA puede renovar: el refresh
  /// token es de un solo uso, y el servidor interpreta un segundo uso como un
  /// robo y cierra todas las sesiones del usuario. Las demás esperan a esa
  /// renovación y reutilizan su resultado.
  Future<String> _refreshAfter(
    String staleToken, {
    required bool notifyExpiry,
  }) async {
    final current = await _tokens.readAccessToken();
    if (current != null && current != staleToken) return current;

    final inFlight = _refreshing;
    if (inFlight != null) return inFlight;

    final refresh = _refresh(notifyExpiry: notifyExpiry);
    _refreshing = refresh;
    try {
      return await refresh;
    } finally {
      _refreshing = null;
    }
  }

  Future<String> _refresh({required bool notifyExpiry}) async {
    final refreshToken = await _tokens.readRefreshToken();
    if (refreshToken == null) {
      await _expireSession(notify: notifyExpiry);
      throw const RepositoryException(
        RepositoryErrorCodes.unauthenticated,
        'La sesión ha caducado.',
      );
    }

    // Un fallo de red aquí NO cierra la sesión: _request lanza NETWORK_ERROR y
    // los tokens se quedan como estaban para reintentar con cobertura.
    final response = await _request(
      'POST',
      _refreshPath,
      data: {'refreshToken': refreshToken},
    );

    final body = response.data;
    if (response.statusCode == 200 &&
        body is Map &&
        body['accessToken'] is String &&
        body['refreshToken'] is String) {
      final accessToken = body['accessToken'] as String;
      await _tokens.save(
        accessToken: accessToken,
        refreshToken: body['refreshToken'] as String,
      );
      return accessToken;
    }

    if (response.statusCode == 401) {
      await _expireSession(notify: notifyExpiry);
    }
    throw _exceptionFrom(response);
  }

  Future<void> _expireSession({required bool notify}) async {
    await _tokens.clear();
    if (notify) onSessionExpired?.call();
  }

  /// Traduce una respuesta de error a la excepción del contrato:
  /// `{"error": {"code": "...", "message": "..."}}`.
  RepositoryException _exceptionFrom(Response<dynamic> response) {
    final body = response.data;
    if (body is Map && body['error'] is Map) {
      final error = body['error'] as Map;
      final code = error['code'];
      final message = error['message'];
      if (code is String && code.isNotEmpty) {
        return RepositoryException(
          code,
          message is String ? message : '',
          retryAfterSeconds: int.tryParse(
            response.headers.value('retry-after') ?? '',
          ),
        );
      }
    }

    // Respuesta sin la forma del contrato: un proxy, un 502 del hosting, una
    // página de mantenimiento… Se clasifica por el estado HTTP.
    final status = response.statusCode ?? 0;
    return RepositoryException(
      switch (status) {
        401 => RepositoryErrorCodes.unauthenticated,
        403 => RepositoryErrorCodes.forbidden,
        404 => RepositoryErrorCodes.notFound,
        429 => RepositoryErrorCodes.tooManyAttempts,
        _ => RepositoryErrorCodes.internalError,
      },
      'El servidor respondió con un error ($status).',
    );
  }

  static String _networkMessage(DioException e) {
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        'El servidor no ha respondido a tiempo.',
      DioExceptionType.badCertificate =>
        'No se ha podido verificar la identidad del servidor.',
      _ => 'No se ha podido conectar con el servidor.',
    };
  }
}
