// lib/services/reservation_expiry_coordinator.dart
import '../models/login_notice.dart';
import '../providers/auth_provider.dart';
import '../providers/session_provider.dart';
import '../utils/constants.dart';
import 'navigation_service.dart';

/// Qué hace la app cuando el servidor confirma que una reserva caducó sin
/// abrirse.
///
/// Quien decide si eso sanciona es el servidor: aquí solo se le pregunta
/// (`GET /bootstrap`) cómo ha quedado la cuenta. Si quedó suspendida, se cierra
/// la sesión y se vuelve al login con el motivo.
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

  /// Devuelve true si ha cerrado la sesión y llevado al usuario al login.
  Future<bool> onReservationExpired() async {
    final account = (await _session.load())?.account;
    if (account == null || !account.isSuspended) return false;

    // Sin diálogo de huella automático: tiene que poder leer el aviso.
    await _auth.logout(offerBiometricRelogin: false);
    _session.clear();
    _goToLogin(
      LoginNotice.reservationExpired(suspendedUntil: account.suspendedUntil),
    );
    return true;
  }

  static void _defaultGoToLogin(LoginNotice notice) {
    NavigationService.pushNamedAndClearStack(AppRoutes.login, arguments: notice);
  }
}
