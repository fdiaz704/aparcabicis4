// lib/models/login_notice.dart

/// Aviso que la pantalla de login muestra al llegar, cuando la app ha cerrado
/// la sesión por su cuenta y el usuario necesita saber por qué.
///
/// Viaja como argumento de la ruta de login.
class LoginNotice {
  /// La reserva caducó sin abrir la puerta.
  const LoginNotice.reservationExpired({
    this.accountSuspended = false,
    this.suspendedUntil,
  });

  /// El servidor ha suspendido la cuenta por esa caducidad.
  final bool accountSuspended;

  /// Fin de la sanción, o null si el servidor no da fecha o no hay sanción.
  final DateTime? suspendedUntil;
}
