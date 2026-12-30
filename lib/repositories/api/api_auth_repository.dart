// lib/repositories/api/api_auth_repository.dart

import 'package:flutter/foundation.dart';

import '../../models/auth_session.dart';
import '../../services/api_client.dart';
import '../../services/token_store.dart';
import '../auth_repository.dart';
import '../repository_exception.dart';

/// Autenticación contra la API real (specs/04-API.md, sección Auth).
///
/// La contraseña solo viaja en el cuerpo de la petición; no se guarda ni se
/// registra en ningún sitio (RF-1.3).
class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._client, this._tokens, {required String citySlug})
      : _citySlug = citySlug;

  final ApiClient _client;
  final TokenStore _tokens;

  /// Ciudad de la app (viene de `CityConfig`): la cuenta se da de alta en ella.
  final String _citySlug;

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final json = await _client.post(
      '/auth/login',
      data: {'email': email.trim(), 'password': password},
      authenticated: false,
    );
    final session = AuthSession.fromJson(_asMap(json));

    // El cliente necesita los tokens desde ya: las peticiones que siguen al
    // login (bootstrap, reserva en curso) salen antes de que nadie más los lea.
    await _tokens.save(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    return session;
  }

  @override
  Future<AuthSession> register({
    required String email,
    required String password,
    required String confirmPassword,
  }) async {
    // La confirmación es cosa del formulario: el contrato no la recibe.
    if (password != confirmPassword) {
      throw const RepositoryException(
        RepositoryErrorCodes.passwordMismatch,
        'Las contraseñas no coinciden.',
      );
    }

    final json = await _client.post(
      '/auth/register',
      data: {
        'email': email.trim(),
        'password': password,
        'city': _citySlug,
      },
      authenticated: false,
    );

    // Registrarse no abre sesión en la app (el usuario entra después con su
    // contraseña), así que los tokens de esta respuesta no se guardan.
    return AuthSession.fromJson(_asMap(json));
  }

  @override
  Future<void> forgotPassword(String email) async {
    await _client.post(
      '/auth/forgot-password',
      data: {'email': email.trim()},
      authenticated: false,
    );
  }

  @override
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    // El código se pega desde el correo: llega con espacios o saltos de línea.
    await _client.post(
      '/auth/reset-password',
      data: {'token': token.trim(), 'newPassword': newPassword},
      authenticated: false,
    );
  }

  @override
  Future<void> logout() => _client.revokeSession();

  @override
  Future<void> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
    required String confirmNewPassword,
  }) async {
    if (newPassword != confirmNewPassword) {
      throw const RepositoryException(
        RepositoryErrorCodes.passwordMismatch,
        'Las contraseñas nuevas no coinciden.',
      );
    }
    if (currentPassword == newPassword) {
      throw const RepositoryException(
        RepositoryErrorCodes.samePassword,
        'La nueva contraseña debe ser diferente a la actual.',
      );
    }

    // El refresh token del dispositivo viaja para que el servidor conserve
    // esta sesión al cerrar las demás. Si es de otra cuenta (sesión bloqueada
    // de otro usuario), el servidor lo ignora.
    final deviceRefreshToken = await _tokens.readRefreshToken();

    await _withEphemeralSession(
      email,
      currentPassword,
      (accessToken) => _client.sendAs(
        accessToken,
        'POST',
        '/me/change-password',
        data: {
          'currentPassword': currentPassword,
          'newPassword': newPassword,
          if (deviceRefreshToken != null) 'refreshToken': deviceRefreshToken,
        },
      ),
    );
  }

  /// No toca los tokens guardados: pueden ser de otra cuenta. Cerrar la sesión
  /// local, si era la de la cuenta borrada, es cosa de quien llama.
  @override
  Future<void> deleteAccount({
    required String email,
    required String password,
    required String confirmPassword,
  }) async {
    if (password != confirmPassword) {
      throw const RepositoryException(
        RepositoryErrorCodes.passwordMismatch,
        'Las contraseñas no coinciden.',
      );
    }

    await _withEphemeralSession(
      email,
      password,
      (accessToken) => _client.sendAs(
        accessToken,
        'DELETE',
        '/me',
        data: {'password': password},
      ),
    );
  }

  /// Ejecuta [action] con una sesión abierta con las credenciales tecleadas,
  /// que no se guarda.
  ///
  /// Las pantallas de cambiar contraseña y de baja piden correo y contraseña
  /// y se abren también sin sesión (desde el login), o con la sesión de otra
  /// cuenta bloqueada en el dispositivo. La operación debe recaer sobre la
  /// cuenta del formulario, no sobre la que tenga tokens guardados.
  ///
  /// Si la operación sale bien, el servidor cierra esa sesión él mismo (las
  /// dos lo hacen). Si falla, se cierra aquí para no dejarla viva sin dueño.
  Future<void> _withEphemeralSession(
    String email,
    String password,
    Future<dynamic> Function(String accessToken) action,
  ) async {
    final json = await _client.post(
      '/auth/login',
      data: {'email': email.trim(), 'password': password},
      authenticated: false,
    );
    final session = AuthSession.fromJson(_asMap(json));

    try {
      await action(session.accessToken);
    } on RepositoryException {
      try {
        await _client.sendAs(
          session.accessToken,
          'POST',
          '/auth/logout',
          data: {'refreshToken': session.refreshToken},
        );
      } on RepositoryException catch (e) {
        // El error que importa es el de la operación; este solo se anota.
        debugPrint('No se pudo cerrar la sesión efímera: ${e.code}');
      }
      rethrow;
    }
  }

  static Map<String, dynamic> _asMap(dynamic json) {
    if (json is Map<String, dynamic>) return json;
    throw const RepositoryException(
      RepositoryErrorCodes.internalError,
      'Respuesta inesperada del servidor.',
    );
  }
}
