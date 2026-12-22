// lib/services/reservation_expiry_coordinator.dart
import '../models/login_notice.dart';
import '../providers/auth_provider.dart';
import '../providers/session_provider.dart';
import '../utils/constants.dart';
import 'navigation_service.dart';

/// Qué hace la app cuando el servidor confirma que una reserva caducó sin
/// abrirse: cerrar la sesión y volver al login diciendo por qué.
///
/// Quien decide si eso además sanciona es el servidor: aquí solo se le pregunta
/// (`GET /bootstrap`) cómo ha quedado la cuenta, para decirlo en el aviso.
class ReservationExpiryCoordinator {
  ReservationExpiryCoordinator({
    required AuthProvider auth,
    required SessionProvider session,
    void Function(LoginNotice notice)? goToLogin,
  })  : _auth = auth,
        _session = session,
        _goToLogin = goToLogin ?? _defaultGoToLogin;

  final AuthProvider _auth;
  final SessionProvider _session;
  final void Function(LoginNotice notice) _goToLogin;

  /// Cierra la sesión y lleva al login. Devuelve true: el usuario ya no está
  /// en la pantalla de la reserva.
  Future<bool> onReservationExpired() async {
    // Si el bootstrap falla (sin red) se vuelve al login igualmente, sin
    // afirmar nada sobre la cuenta.
    final account = (await _session.load())?.account;

    // Sin diálogo de huella automático: tiene que poder leer el aviso.
    await _auth.logout(offerBiometricRelogin: false);
    _session.clear();
    _goToLogin(
      LoginNotice.reservationExpired(
        accountSuspended: account?.isSuspended ?? false,
        suspendedUntil: account?.suspendedUntil,
      ),
    );
    return true;
  }

  static void _defaultGoToLogin(LoginNotice notice) {
    NavigationService.pushNamedAndClearStack(AppRoutes.login, arguments: notice);
  }
}
