// test/providers/api_phase_providers_test.dart

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/models/access_result.dart';
import 'package:aparcabicis4/models/auth_session.dart';
import 'package:aparcabicis4/models/parking.dart';
import 'package:aparcabicis4/models/reservation.dart';
import 'package:aparcabicis4/models/user.dart';
import 'package:aparcabicis4/providers/auth_provider.dart';
import 'package:aparcabicis4/providers/parkings_provider.dart';
import 'package:aparcabicis4/providers/preferences_provider.dart';
import 'package:aparcabicis4/providers/reservations_provider.dart';
import 'package:aparcabicis4/repositories/access_repository.dart';
import 'package:aparcabicis4/repositories/auth_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_preferences_repository.dart';
import 'package:aparcabicis4/repositories/parkings_repository.dart';
import 'package:aparcabicis4/repositories/preferences_repository.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';
import 'package:aparcabicis4/repositories/reservations_repository.dart';
import 'package:aparcabicis4/services/biometric_service.dart';
import 'package:aparcabicis4/services/secure_storage_service.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/constants.dart';
import 'package:flutter/material.dart';

/// Lo que cambia en los providers al hablar con un servidor de verdad: la red
/// falla, la sesión caduca y la disponibilidad cambia sin que la app haga nada.

class _CountingParkings implements ParkingsRepository {
  int listCalls = 0;

  @override
  Future<List<Parking>> getParkings() async {
    listCalls++;
    return const [];
  }

  @override
  Future<Parking?> getParking(String parkingId) async => null;

  @override
  Future<List<String>> getFavoriteIds() async => const [];

  @override
  Future<void> setFavorite(String parkingId, {required bool favorite}) async {}
}

class _FailingPreferences implements PreferencesRepository {
  @override
  Future<void> setNotificationsEnabled(bool enabled) =>
      throw const RepositoryException(
        RepositoryErrorCodes.networkError,
        'sin red',
      );

  @override
  Future<void> setLocale(String? languageCode) =>
      throw const RepositoryException(
        RepositoryErrorCodes.networkError,
        'sin red',
      );
}

class _ScriptedAuth implements AuthRepository {
  _ScriptedAuth({this.loginError});

  RepositoryException? loginError;

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final error = loginError;
    if (error != null) throw error;
    return AuthSession(
      user: User(email: email),
      accessToken: 'acc-1',
      refreshToken: 'ref-1',
    );
  }

  @override
  Future<void> logout() async {}

  RepositoryException? deleteError;

  @override
  Future<void> deleteAccount({
    required String email,
    required String password,
    required String confirmPassword,
  }) async {
    final error = deleteError;
    if (error != null) throw error;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoBiometrics implements BiometricAuthenticator {
  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> authenticate(String reason) async => false;
}

Reservation _reservation(ReservationStatus status) => Reservation(
      id: 'r1',
      parkingId: '5245',
      parkingName: 'Plaça d\'Espanya',
      status: status,
      createdAt: DateTime.utc(2026, 7, 10, 10),
      expiresAt: DateTime.utc(2026, 7, 10, 10, 30),
      checkinAt:
          status == ReservationStatus.active ? DateTime.utc(2026, 7, 10, 10, 5) : null,
      maxUntil:
          status == ReservationStatus.active ? DateTime.utc(2026, 7, 11, 0, 5) : null,
    );

class _ScriptedReservations implements ReservationsRepository {
  _ScriptedReservations(this.current);

  Reservation? current;
  RepositoryException? checkoutError;
  RepositoryException? cancelError;
  int currentCalls = 0;

  @override
  Future<Reservation?> getCurrentReservation() async {
    currentCalls++;
    return current;
  }

  @override
  Future<Reservation> checkout(String reservationId) async {
    final error = checkoutError;
    if (error != null) throw error;
    return _reservation(ReservationStatus.completed);
  }

  @override
  Future<Reservation> cancelReservation(String reservationId) async {
    final error = cancelError;
    if (error != null) throw error;
    return _reservation(ReservationStatus.cancelled);
  }

  @override
  Future<List<Reservation>> getHistory() async => const [];

  @override
  Future<Reservation> createReservation(String parkingId) =>
      throw UnimplementedError();
}

class _NeverOpens implements AccessRepository {
  @override
  Future<AccessResult> openDoor(String reservationId) async =>
      const AccessResult(status: AccessStatus.failed);
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await StorageService.initialize();
  });

  group('sondeo de disponibilidad (cada 30 s)', () {
    testWidgets('refresca la lista periódicamente hasta que se para',
        (tester) async {
      final repository = _CountingParkings();
      final provider = ParkingsProvider(parkingsRepository: repository);

      provider.startPolling();
      expect(provider.isPolling, isTrue);
      expect(repository.listCalls, 0);

      await tester.pump(const Duration(seconds: 29));
      expect(repository.listCalls, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(repository.listCalls, 1);
      await tester.pump(const Duration(seconds: 60));
      expect(repository.listCalls, 3);

      provider.stopPolling();
      await tester.pump(const Duration(minutes: 5));
      expect(repository.listCalls, 3);
      expect(provider.isPolling, isFalse);
    });

    testWidgets('arrancarlo dos veces no duplica las peticiones',
        (tester) async {
      final repository = _CountingParkings();
      final provider = ParkingsProvider(parkingsRepository: repository);

      provider.startPolling();
      provider.startPolling();
      await tester.pump(const Duration(seconds: 30));

      expect(repository.listCalls, 1);
      provider.dispose();
    });

    testWidgets('al destruir el provider se deja de sondear', (tester) async {
      final repository = _CountingParkings();
      final provider = ParkingsProvider(parkingsRepository: repository);

      provider.startPolling();
      provider.dispose();
      await tester.pump(const Duration(minutes: 2));

      expect(repository.listCalls, 0);
    });
  });

  group('preferencias sincronizadas (PATCH /me/preferences)', () {
    test('avisos e idioma se suben al servidor además de guardarse', () async {
      final repository = FakePreferencesRepository();
      final provider = PreferencesProvider(preferencesRepository: repository);

      await provider.setNotificationsEnabled(false);
      await provider.setLocale(const Locale('ca'));

      expect(repository.notificationsEnabled, isFalse);
      expect(repository.locale, 'ca');

      // Volver a "el del sistema" también se sube (como null).
      await provider.setLocale(null);
      expect(repository.locale, isNull);
      expect(repository.localeChanges, 2);
    });

    test('el tema es solo del dispositivo: no se sube', () async {
      final repository = FakePreferencesRepository();
      final provider = PreferencesProvider(preferencesRepository: repository);

      await provider.setThemeMode(ThemeMode.dark);

      expect(repository.notificationsEnabled, isNull);
      expect(repository.localeChanges, 0);
    });

    test('sin red el ajuste se aplica y se guarda igual en el dispositivo',
        () async {
      final provider =
          PreferencesProvider(preferencesRepository: _FailingPreferences());

      await provider.setNotificationsEnabled(false);
      await provider.setLocale(const Locale('ca'));

      expect(provider.notificationsEnabled, isFalse);
      expect(provider.locale?.languageCode, 'ca');
      expect(
        StorageService.getBool(AppConstants.prefKeyNotificationsEnabled),
        isFalse,
      );
      expect(StorageService.getString(AppConstants.prefKeyLocale), 'ca');
    });
  });

  group('login contra un servidor que puede fallar', () {
    AuthProvider providerWith(_ScriptedAuth repository) => AuthProvider(
          authRepository: repository,
          biometricAuthenticator: _NoBiometrics(),
        );

    test('el motivo del fallo queda disponible para la pantalla', () async {
      final repository = _ScriptedAuth(
        loginError: const RepositoryException(
          RepositoryErrorCodes.networkError,
          'sin red',
        ),
      );
      final provider = providerWith(repository);

      expect(await provider.login('ana@b.com', 'Secreta-1!', false), isFalse);
      expect(provider.lastLoginErrorCode, RepositoryErrorCodes.networkError);
      expect(await SecureStorageService.hasSessionToken(), isFalse);

      repository.loginError = const RepositoryException(
        RepositoryErrorCodes.tooManyAttempts,
        'espera',
      );
      await provider.login('ana@b.com', 'Secreta-1!', false);
      expect(provider.lastLoginErrorCode, RepositoryErrorCodes.tooManyAttempts);

      // Un login correcto limpia el error anterior.
      repository.loginError = null;
      expect(await provider.login('ana@b.com', 'Secreta-1!', false), isTrue);
      expect(provider.lastLoginErrorCode, isNull);
    });

    test('si el servidor da la sesión por terminada, la app queda sin sesión',
        () async {
      final provider = providerWith(_ScriptedAuth());
      await provider.login('ana@b.com', 'Secreta-1!', true);
      expect(provider.isLoggedIn, isTrue);

      var notified = 0;
      provider.addListener(() => notified++);

      // true: había sesión que cerrar, y quien llama navega al login.
      expect(provider.handleSessionExpired(), isTrue);
      expect(provider.isLoggedIn, isFalse);
      expect(provider.user, isNull);
      expect(notified, 1);

      // Repetido (varias peticiones lo descubren a la vez) no vuelve a navegar.
      expect(provider.handleSessionExpired(), isFalse);
    });

    test('una sesión rechazada durante el arranque no se restaura', () async {
      // Tokens y "Recuérdame" de un arranque anterior.
      await SecureStorageService.saveSession(
        accessToken: 'caducado',
        refreshToken: 'revocado',
      );
      await StorageService.setString(AppConstants.prefKeyEmail, 'ana@b.com');
      await StorageService.setString(AppConstants.prefKeyRememberMe, 'true');

      final provider = providerWith(_ScriptedAuth());
      final restoring = provider.initialize();
      // Mientras tanto, otra petición del arranque recibe el rechazo.
      expect(provider.handleSessionExpired(), isFalse);
      await restoring;

      expect(provider.isLoggedIn, isFalse);
    });
  });

  group('baja de la cuenta', () {
    AuthProvider providerWith(_ScriptedAuth repository) => AuthProvider(
          authRepository: repository,
          biometricAuthenticator: _NoBiometrics(),
        );

    Future<Map<String, dynamic>> delete(AuthProvider provider, String email) =>
        provider.deleteUser(
          email: email,
          password: 'Secreta-1!',
          confirmPassword: 'Secreta-1!',
          confirmationText: AppConstants.deleteConfirmationText,
        );

    test('borrar la cuenta de la sesión abierta deja el dispositivo limpio',
        () async {
      final provider = providerWith(_ScriptedAuth());
      await provider.login('ana@b.com', 'Secreta-1!', true);
      await StorageService.setBool(AppConstants.prefKeyBiometricEnabled, true);
      expect(await SecureStorageService.hasSessionToken(), isTrue);

      final result = await delete(provider, ' Ana@B.com ');

      expect(result['success'], isTrue);
      expect(provider.isLoggedIn, isFalse);
      expect(provider.user, isNull);
      expect(await SecureStorageService.hasSessionToken(), isFalse);
      expect(provider.isBiometricEnabled, isFalse);
      expect(StorageService.getString(AppConstants.prefKeyEmail), isNull);
    });

    test('borrar OTRA cuenta no cierra la sesión que hay abierta', () async {
      final provider = providerWith(_ScriptedAuth());
      await provider.login('ana@b.com', 'Secreta-1!', true);

      final result = await delete(provider, 'otra@b.com');

      expect(result['success'], isTrue);
      expect(provider.isLoggedIn, isTrue);
      expect(provider.user?.email, 'ana@b.com');
      expect(await SecureStorageService.hasSessionToken(), isTrue);
    });

    test('si la baja falla, la sesión sigue y el motivo llega a la pantalla',
        () async {
      final repository = _ScriptedAuth()
        ..deleteError = const RepositoryException(
          RepositoryErrorCodes.reservationConflict,
          'reserva en curso',
        );
      final provider = providerWith(repository);
      await provider.login('ana@b.com', 'Secreta-1!', true);

      final result = await delete(provider, 'ana@b.com');

      expect(result['success'], isFalse);
      expect(result['code'], RepositoryErrorCodes.reservationConflict);
      expect(provider.isLoggedIn, isTrue);
      expect(await SecureStorageService.hasSessionToken(), isTrue);
    });
  });

  group('reserva contra un servidor que puede decir que no', () {
    test('finalizar con la puerta abierta deja el motivo y no cierra el uso',
        () async {
      final repository =
          _ScriptedReservations(_reservation(ReservationStatus.active))
            ..checkoutError = const RepositoryException(
              RepositoryErrorCodes.doorOpen,
              'puerta abierta',
            );
      final provider = ReservationsProvider(
        reservationsRepository: repository,
        accessRepository: _NeverOpens(),
      );
      await provider.syncCurrent();

      expect(await provider.finishUsage(), isFalse);
      expect(provider.lastErrorCode, RepositoryErrorCodes.doorOpen);
      expect(provider.hasActiveReservation, isTrue);

      // Con la puerta ya cerrada, finaliza y se limpia el error.
      repository.checkoutError = null;
      expect(await provider.finishUsage(), isTrue);
      expect(provider.lastErrorCode, isNull);

      provider.dispose();
    });

    test('cancelar una reserva que el servidor ya venció resincroniza',
        () async {
      final repository =
          _ScriptedReservations(_reservation(ReservationStatus.pending))
            ..cancelError = const RepositoryException(
              RepositoryErrorCodes.reservationInvalidState,
              'ya no está pendiente',
            );
      final provider = ReservationsProvider(
        reservationsRepository: repository,
        accessRepository: _NeverOpens(),
      );
      await provider.syncCurrent();
      expect(provider.hasActiveReservation, isTrue);

      // Entre tanto, el servidor la ha dado por vencida.
      repository.current = null;
      final callsBefore = repository.currentCalls;

      expect(await provider.cancelReservation(), isFalse);
      expect(
        provider.lastErrorCode,
        RepositoryErrorCodes.reservationInvalidState,
      );
      expect(repository.currentCalls, callsBefore + 1);
      expect(provider.hasActiveReservation, isFalse);

      provider.dispose();
    });
  });
}
