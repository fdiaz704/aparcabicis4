// lib/services/token_store.dart

import 'secure_storage_service.dart';

/// Dónde guarda el cliente de la API el par de tokens de la sesión.
///
/// Es una interfaz para que los tests no dependan del almacén seguro de la
/// plataforma (Keychain/Keystore), que no existe fuera de un dispositivo.
abstract interface class TokenStore {
  Future<String?> readAccessToken();

  Future<String?> readRefreshToken();

  Future<void> save({required String accessToken, required String refreshToken});

  Future<void> clear();
}

/// Tokens en el almacenamiento seguro de la plataforma (RF-1.3).
class SecureTokenStore implements TokenStore {
  const SecureTokenStore();

  @override
  Future<String?> readAccessToken() => SecureStorageService.getSessionToken();

  @override
  Future<String?> readRefreshToken() => SecureStorageService.getRefreshToken();

  @override
  Future<void> save({
    required String accessToken,
    required String refreshToken,
  }) =>
      SecureStorageService.saveSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );

  @override
  Future<void> clear() => SecureStorageService.clearSession();
}
