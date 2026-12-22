// lib/models/login_notice.dart

/// Aviso que la pantalla de login muestra al llegar, cuando la app ha cerrado
/// la sesión por su cuenta y el usuario necesita saber por qué.
///
/// Viaja como argumento de la ruta de login.
class LoginNotice {
  /// La reserva caducó sin abrir la puerta y la cuenta quedó suspendida.
  const LoginNotice.reservationExpired({this.suspendedUntil});

  /// Fin de la sanción, o null si el servidor no da fecha.
  final DateTime? suspendedUntil;
}
