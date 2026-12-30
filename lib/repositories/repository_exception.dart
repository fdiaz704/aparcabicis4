/// Error de la capa de datos.
///
/// Los repositorios lanzan esta excepción en lugar de devolver mensajes de UI,
/// para que la presentación (y su traducción) quede en la capa de widgets.
/// [code] refleja los códigos del contrato (specs/04-API.md), p. ej.
/// `RESERVATION_CONFLICT`, `PARKING_FULL`, `INVALID_CREDENTIALS`.
class RepositoryException implements Exception {
  final String code;
  final String message;

  /// Segundos que pide esperar el servidor antes de reintentar (cabecera
  /// `Retry-After` de un 429 `TOO_MANY_ATTEMPTS`), si los indica.
  final int? retryAfterSeconds;

  const RepositoryException(this.code, this.message, {this.retryAfterSeconds});

  @override
  String toString() => 'RepositoryException($code): $message';
}

/// Códigos de error usados por los repositorios (fake y, más adelante, API).
abstract final class RepositoryErrorCodes {
  /// No hay sesión iniciada (el endpoint requiere autenticación).
  static const String unauthenticated = 'UNAUTHENTICATED';

  static const String invalidCredentials = 'INVALID_CREDENTIALS';
  static const String invalidEmail = 'INVALID_EMAIL';
  static const String weakPassword = 'WEAK_PASSWORD';
  static const String passwordMismatch = 'PASSWORD_MISMATCH';
  static const String samePassword = 'SAME_PASSWORD';

  /// Ya existe una reserva/uso en curso (RF-3.2; el backend responde 409).
  static const String reservationConflict = 'RESERVATION_CONFLICT';

  /// El aparcamiento no tiene plazas libres.
  static const String parkingFull = 'PARKING_FULL';

  /// La reserva no existe o no está en un estado válido para la operación.
  static const String reservationInvalidState = 'RESERVATION_INVALID_STATE';

  /// La pasarela hardware no respondió (modo degradado, RF-4.7).
  static const String gatewayUnavailable = 'GATEWAY_UNAVAILABLE';

  // --- Añadidos al conectar con la API real (fase 4) ---
  // Coinciden literalmente con `src/Http/ErrorCodes.php` del backend.

  static const String forbidden = 'FORBIDDEN';
  static const String notFound = 'NOT_FOUND';
  static const String validationError = 'VALIDATION_ERROR';
  static const String internalError = 'INTERNAL_ERROR';

  /// El correo ya tiene cuenta (registro).
  static const String emailTaken = 'EMAIL_TAKEN';

  /// Demasiados intentos en las rutas de auth (429).
  static const String tooManyAttempts = 'TOO_MANY_ATTEMPTS';

  /// El aparcamiento está en mantenimiento o fuera de línea.
  static const String parkingNotOperational = 'PARKING_NOT_OPERATIONAL';

  /// El titular no existe o no tiene la cuenta activada en el servicio.
  static const String accountNotActive = 'ACCOUNT_NOT_ACTIVE';

  /// El titular tiene una sanción vigente.
  static const String accountSuspended = 'ACCOUNT_SUSPENDED';

  /// No se puede finalizar el uso con la puerta abierta.
  static const String doorOpen = 'DOOR_OPEN';

  /// El alta de usuarios no se hace desde la app en esta ciudad.
  static const String registrationClosed = 'REGISTRATION_CLOSED';

  /// Sin conexión con el servidor. No viene del backend: lo pone el cliente
  /// cuando la petición no llega a tener respuesta.
  static const String networkError = 'NETWORK_ERROR';
}
