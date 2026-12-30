// lib/services/sign_out_cleaner.dart
import 'package:flutter/foundation.dart';

import '../providers/auth_provider.dart';

/// Vacía los datos del usuario en memoria en cuanto la sesión se cierra, sea
/// cual sea el camino: «Cerrar sesión», «Usar contraseña» en el bloqueo, sesión
/// rechazada por el servidor, baja de la cuenta o reserva caducada.
///
/// Escucha al [AuthProvider] en vez de depender de que cada pantalla se
/// acuerde de limpiar: así el siguiente usuario del mismo móvil no puede ver
/// la reserva, el historial ni el perfil del anterior.
class SignOutCleaner {
  SignOutCleaner({
    required AuthProvider auth,
    required List<VoidCallback> onSignedOut,
  })  : _auth = auth,
        _onSignedOut = onSignedOut,
        _wasLoggedIn = auth.isLoggedIn {
    _auth.addListener(_onAuthChanged);
  }

  final AuthProvider _auth;
  final List<VoidCallback> _onSignedOut;
  bool _wasLoggedIn;

  void _onAuthChanged() {
    final isLoggedIn = _auth.isLoggedIn;
    if (_wasLoggedIn && !isLoggedIn) {
      for (final clean in _onSignedOut) {
        clean();
      }
    }
    _wasLoggedIn = isLoggedIn;
  }

  void dispose() => _auth.removeListener(_onAuthChanged);
}
