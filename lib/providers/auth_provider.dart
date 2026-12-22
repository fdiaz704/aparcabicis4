import 'package:flutter/foundation.dart';

import '../models/user.dart';
import '../repositories/auth_repository.dart';
import '../repositories/repository_exception.dart';
import '../services/biometric_service.dart';
import '../services/secure_storage_service.dart';
import '../services/storage_service.dart';
import '../utils/constants.dart';

/// Estado de autenticación.
///
/// No conoce la fuente de datos: todo pasa por [AuthRepository] (fake en
/// desarrollo, API en producción). La contraseña nunca se persiste (RF-1.3).
class AuthProvider with ChangeNotifier {
  AuthProvider({
    required AuthRepository authRepository,
    BiometricAuthenticator? biometricAuthenticator,
  })  : _authRepository = authRepository,
        _biometrics = biometricAuthenticator ?? LocalAuthBiometricAuthenticator();

  final AuthRepository _authRepository;
  final BiometricAuthenticator _biometrics;

  User? _user;
  bool _isLoggedIn = false;
  bool _biometricFallbackRequired = false;
  bool _pendingBiometricLoginPrompt = false;

  String? _lastLoginErrorCode;

  User? get user => _user;
  bool get isLoggedIn => _isLoggedIn;

  /// Código de error del último [login] fallido (p. ej. `INVALID_CREDENTIALS`,
  /// `NETWORK_ERROR`, `TOO_MANY_ATTEMPTS`), o null si fue bien. La pantalla lo
  /// usa para no decir "contraseña incorrecta" cuando lo que falla es la red.
  String? get lastLoginErrorCode => _lastLoginErrorCode;

  /// El servidor ha dado la sesión por terminada (refresh token revocado o
  /// caducado). Devuelve true si había una sesión abierta que cerrar, para que
  /// quien llama sepa si tiene que llevar al usuario al login.
  bool handleSessionExpired() {
    // Puede llegar mientras [initialize] aún espera a la huella (el arranque
    // lanza peticiones en paralelo): se anota para que no restaure después una
    // sesión que el servidor ya ha rechazado.
    _sessionExpired = true;
    if (!_isLoggedIn) return false;

    _user = null;
    _isLoggedIn = false;
    notifyListeners();
    return true;
  }

  bool _sessionExpired = false;

  /// True si había sesión guardada pero la biometría falló o no está
  /// disponible: la UI debe pedir la contraseña (fallback, RF-1.6).
  bool get biometricFallbackRequired => _biometricFallbackRequired;

  /// Si el usuario habilitó la restauración de sesión con biometría.
  bool get isBiometricEnabled =>
      StorageService.getBool(AppConstants.prefKeyBiometricEnabled) ?? false;

  /// El dispositivo admite biometría (hay huella/Face ID registrado).
  Future<bool> isBiometricAvailable() => _biometrics.isAvailable();

  /// Alta de biometría (se ofrece tras iniciar sesión, o desde Ajustes).
  ///
  /// Pide una verificación de prueba: si el usuario no la supera, no se activa.
  ///
  /// Activarla implica **sesión persistente**: se guardan email y continuidad
  /// de sesión aunque el usuario no marcara "Recuérdame", porque sin ellos la
  /// huella no tendría nada que restaurar en el siguiente arranque (RF-1.6).
  Future<bool> enableBiometrics(String reason) async {
    if (!await _biometrics.isAvailable()) return false;
    if (!await _biometrics.authenticate(reason)) return false;

    await StorageService.setBool(AppConstants.prefKeyBiometricEnabled, true);
    final email = _user?.email;
    if (email != null && email.isNotEmpty) {
      await _saveRememberedEmail(email);
    }
    notifyListeners();
    return true;
  }

  /// Desactiva la biometría. La sesión se **mantiene** (sigue vigente
  /// "Recuérdame"): simplemente se deja de pedir la huella.
  Future<void> disableBiometrics() async {
    await StorageService.setBool(AppConstants.prefKeyBiometricEnabled, false);
    notifyListeners();
  }

  /// Verificación biométrica para **desbloquear la app** ya con sesión abierta
  /// (bloqueo al volver del segundo plano). No toca el estado de sesión: si
  /// falla, quien decide es la UI (reintentar o entrar con contraseña).
  Future<bool> unlockWithBiometrics(String reason) async {
    if (!await _biometrics.isAvailable()) return false;
    return _biometrics.authenticate(reason);
  }

  /// Restaura la sesión si procede.
  ///
  /// "Recuérdame" significa **mantener la sesión** entre arranques: si está
  /// activo y hay tokens en almacenamiento seguro, se restaura al usuario. Si
  /// NO está activo, se destruye cualquier sesión persistida.
  ///
  /// Con biometría habilitada (RF-1.6), la restauración exige huella/Face ID.
  /// Si la biometría falla o el dispositivo no la soporta, NO se restaura la
  /// sesión y la UI pide la contraseña ([biometricFallbackRequired]).
  Future<void> initialize({String biometricReason = ''}) async {
    // La contraseña heredada en claro ya se purga en StorageService.initialize().
    _biometricFallbackRequired = false;
    _sessionExpired = false;

    final rememberMe =
        StorageService.getString(AppConstants.prefKeyRememberMe) == 'true';
    final biometricsOn = isBiometricEnabled;

    // La biometría implica sesión persistente (RF-1.6): solo cuando no hay ni
    // "Recuérdame" ni biometría se destruye la sesión guardada.
    if (!rememberMe && !biometricsOn) {
      await SecureStorageService.clearSession();
      await _clearRememberedEmail();
      return;
    }

    final hasToken = await SecureStorageService.hasSessionToken();
    final email = StorageService.getString(AppConstants.prefKeyEmail);
    if (!hasToken || email == null || email.isEmpty) return;

    if (biometricsOn) {
      final verified = await _biometrics.isAvailable() &&
          await _biometrics.authenticate(biometricReason);
      if (!verified) {
        // Fallback: la sesión no se restaura; el usuario entra con contraseña.
        _biometricFallbackRequired = true;
        notifyListeners();
        return;
      }
    }

    // Mientras se pedía la huella, el servidor ha rechazado la sesión.
    if (_sessionExpired) return;

    _user = User(email: email);
    _isLoggedIn = true;
    notifyListeners();
  }

  /// Email recordado para prellenar el formulario (nunca la contraseña).
  Future<String?> getSavedEmail() async {
    if (StorageService.getString(AppConstants.prefKeyRememberMe) != 'true') {
      return null;
    }
    return StorageService.getString(AppConstants.prefKeyEmail);
  }

  Future<bool> login(String email, String password, bool rememberMe) async {
    _lastLoginErrorCode = null;
    try {
      final session = await _authRepository.login(
        email: email,
        password: password,
      );

      _user = session.user;
      _isLoggedIn = true;
      _sessionExpired = false;

      // Solo se persisten los tokens, y en almacenamiento seguro. La contraseña
      // no se guarda en ningún sitio (RF-1.3).
      await SecureStorageService.saveSession(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      );

      // La biometría implica sesión persistente (RF-1.6): con ella activada
      // se conserva el email aunque la casilla "Recuérdame" no esté marcada;
      // sin email recordado no habría reentrada con huella tras un logout.
      if (rememberMe || isBiometricEnabled) {
        await _saveRememberedEmail(session.user.email);
      } else {
        await _clearRememberedEmail();
      }

      notifyListeners();
      return true;
    } on RepositoryException catch (e) {
      debugPrint('Login error: $e');
      _lastLoginErrorCode = e.code;
      return false;
    } catch (e) {
      debugPrint('Login error: $e');
      _lastLoginErrorCode = 'UNKNOWN';
      return false;
    }
  }

  /// Cierra la sesión.
  ///
  /// Con biometría activada la sesión queda **bloqueada, no destruida**
  /// (RF-1.6): los tokens se conservan en almacenamiento seguro para poder
  /// reentrar con huella desde el login ([loginWithBiometrics]), y NO se
  /// revoca nada en el servidor — es un bloqueo local. La salida total es
  /// [forgetDevice].
  ///
  /// Sin biometría, el logout destruye los tokens (y revoca en el backend);
  /// el email recordado se conserva solo para prellenar el formulario si
  /// "Recuérdame" seguía activo.
  /// [offerBiometricRelogin]: al llegar al login tras este logout, el diálogo
  /// de huella salta solo (no hace falta pulsar nada). El gate lo desactiva
  /// cuando el usuario eligió explícitamente "Usar contraseña".
  Future<void> logout({bool offerBiometricRelogin = true}) async {
    final locked = isBiometricEnabled;
    _pendingBiometricLoginPrompt = locked && offerBiometricRelogin;

    if (!locked) {
      try {
        await _authRepository.logout();
      } catch (e) {
        debugPrint('Logout error: $e');
      }
      await SecureStorageService.clearSession();
    }

    _user = null;
    _isLoggedIn = false;
    notifyListeners();
  }

  /// Consulta y consume (una sola vez) la petición de disparar el diálogo de
  /// huella automáticamente al llegar al login tras un logout bloqueante.
  bool consumePendingBiometricLoginPrompt() {
    final pending = _pendingBiometricLoginPrompt;
    _pendingBiometricLoginPrompt = false;
    return pending;
  }

  /// Hay una sesión bloqueada reutilizable: biometría activada, email
  /// recordado y tokens aún guardados. Habilita "Entrar con huella" en el
  /// login (RF-1.6).
  Future<bool> canLoginWithBiometrics() async {
    // Trazas de diagnóstico (visibles en la consola de `flutter run`): si la
    // reentrada con huella no aparece, estas líneas dicen qué condición falla.
    if (_isLoggedIn) {
      debugPrint('BIO: sin reentrada — ya hay sesión iniciada');
      return false;
    }
    if (!isBiometricEnabled) {
      debugPrint('BIO: sin reentrada — biometría NO activada en esta app');
      return false;
    }
    final email = StorageService.getString(AppConstants.prefKeyEmail);
    if (email == null || email.isEmpty) {
      debugPrint('BIO: sin reentrada — no hay email recordado');
      return false;
    }
    if (!await SecureStorageService.hasSessionToken()) {
      debugPrint('BIO: sin reentrada — no hay token en el almacén seguro');
      return false;
    }
    final available = await _biometrics.isAvailable();
    if (!available) {
      debugPrint('BIO: sin reentrada — el sistema dice que no hay biometría');
    }
    return available;
  }

  /// Reabre la sesión bloqueada tras verificar la huella (RF-1.6).
  Future<bool> loginWithBiometrics(String reason) async {
    if (!await canLoginWithBiometrics()) return false;
    if (!await _biometrics.authenticate(reason)) return false;

    _user = User(email: StorageService.getString(AppConstants.prefKeyEmail)!);
    _isLoggedIn = true;
    notifyListeners();
    return true;
  }

  /// Salida completa ("Olvidar este dispositivo"): revoca la sesión en el
  /// backend, destruye los tokens, desactiva la biometría y olvida el email.
  /// Tras esto solo se puede entrar con contraseña.
  Future<void> forgetDevice() async {
    try {
      await _authRepository.logout();
    } catch (e) {
      debugPrint('Forget device error: $e');
    }

    await SecureStorageService.clearSession();
    await StorageService.setBool(AppConstants.prefKeyBiometricEnabled, false);
    await _clearRememberedEmail();

    _user = null;
    _isLoggedIn = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>> createUser({
    required String email,
    required String password,
    required String confirmPassword,
  }) {
    return _run(() async {
      await _authRepository.register(
        email: email,
        password: password,
        confirmPassword: confirmPassword,
      );
      return 'Usuario creado exitosamente';
    });
  }

  Future<Map<String, dynamic>> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
    required String confirmNewPassword,
  }) {
    return _run(() async {
      await _authRepository.changePassword(
        email: email,
        currentPassword: currentPassword,
        newPassword: newPassword,
        confirmNewPassword: confirmNewPassword,
      );
      return 'Contraseña cambiada exitosamente';
    });
  }

  Future<Map<String, dynamic>> deleteUser({
    required String email,
    required String password,
    required String confirmPassword,
    required String confirmationText,
  }) {
    return _run(() async {
      if (confirmationText.trim().toUpperCase() !=
          AppConstants.deleteConfirmationText) {
        throw const RepositoryException(
          RepositoryErrorCodes.passwordMismatch,
          'Debes escribir exactamente "ELIMINAR" para confirmar',
        );
      }
      await _authRepository.deleteAccount(
        email: email,
        password: password,
        confirmPassword: confirmPassword,
      );
      await _dropLocalSessionOf(email);
      return 'Cuenta eliminada exitosamente';
    });
  }

  Future<Map<String, dynamic>> sendPasswordResetEmail(String email) {
    return _run(() async {
      await _authRepository.forgotPassword(email);
      return 'Email de recuperación enviado exitosamente';
    });
  }

  /// Fija la contraseña con el código del correo de recuperación (RF-1.5).
  /// No abre sesión: el usuario entra después con la contraseña nueva.
  Future<Map<String, dynamic>> resetPassword({
    required String token,
    required String newPassword,
  }) {
    return _run(() async {
      await _authRepository.resetPassword(
        token: token,
        newPassword: newPassword,
      );
      return 'Contraseña cambiada exitosamente';
    });
  }

  /// Ejecuta una operación del repositorio y la traduce al contrato
  /// `{success, message, code}` que consumen las pantallas.
  Future<Map<String, dynamic>> _run(Future<String> Function() action) async {
    try {
      final message = await action();
      return {'success': true, 'message': message};
    } on RepositoryException catch (e) {
      return {'success': false, 'message': e.message, 'code': e.code};
    } catch (e) {
      debugPrint('Auth operation error: $e');
      return {'success': false, 'message': 'Error interno del servidor'};
    }
  }

  Future<void> _saveRememberedEmail(String email) async {
    try {
      await StorageService.setString(AppConstants.prefKeyEmail, email);
      await StorageService.setString(AppConstants.prefKeyRememberMe, 'true');
    } catch (e) {
      debugPrint('Save remembered email error: $e');
    }
  }

  /// Tras dar de baja una cuenta: si la sesión de este dispositivo (abierta
  /// o bloqueada con biometría) era la suya, se desmonta entera. Como
  /// [forgetDevice], pero sin revocar nada: en el servidor ya no existe.
  ///
  /// La baja se hace con las credenciales del formulario, que pueden ser de
  /// otra cuenta distinta de la que tiene sesión aquí; esa no se toca.
  Future<void> _dropLocalSessionOf(String email) async {
    final sessionEmail =
        _user?.email ?? StorageService.getString(AppConstants.prefKeyEmail);
    if (sessionEmail == null ||
        sessionEmail.trim().toLowerCase() != email.trim().toLowerCase()) {
      return;
    }

    await SecureStorageService.clearSession();
    await StorageService.setBool(AppConstants.prefKeyBiometricEnabled, false);
    await _clearRememberedEmail();

    _user = null;
    _isLoggedIn = false;
    notifyListeners();
  }

  Future<void> _clearRememberedEmail() async {
    try {
      await StorageService.remove(AppConstants.prefKeyEmail);
      await StorageService.remove(AppConstants.prefKeyRememberMe);
    } catch (e) {
      debugPrint('Clear remembered email error: $e');
    }
  }
}
