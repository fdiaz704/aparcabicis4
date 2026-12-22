// test/integration/account_screens_test.dart

@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/main.dart';
import 'package:aparcabicis4/providers/auth_provider.dart';
import 'package:aparcabicis4/repositories/app_repositories.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';
import 'package:aparcabicis4/screens/login/change_password_screen.dart';
import 'package:aparcabicis4/screens/login/delete_user_screen.dart';
import 'package:aparcabicis4/screens/login/login_screen.dart';
import 'package:aparcabicis4/screens/main/main_screen.dart';
import 'package:aparcabicis4/services/biometric_service.dart';
import 'package:aparcabicis4/services/secure_storage_service.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/services/version_check_service.dart';

import '../support/api_doubles.dart';
import '../support/version_check_doubles.dart';

/// La APP ENTERA (splash → login → pantalla principal → perfil) manejada como
/// lo haría una persona, contra una API **de verdad**: se teclea en los
/// formularios y se pulsan los botones; las peticiones salen por HTTP real.
///
/// Es lo más cerca de un emulador que se puede estar sin emulador: cubre las
/// pantallas, la navegación y los mensajes, que la prueba de repositorios
/// (`api_flow_test.dart`) no toca. No cubre lo nativo (mapa, almacén seguro
/// del sistema, biometría), que aquí son dobles.
///
/// ```bash
/// API_BASE_URL=http://127.0.0.1:8080 flutter test test/integration/account_screens_test.dart
/// ```
///
/// Registra su propio usuario en la ciudad `demo` y lo da de baja al final,
/// así que solo vale donde el registro está abierto (driver nativo).

const String _password = 'Prueba-UI-1!';
const String _newPassword = 'Otra-Clave-2?';

/// Cada cuánto se deja correr la red real entre repintados.
const Duration _tick = Duration(milliseconds: 50);
const Duration _timeout = Duration(seconds: 20);

/// Más de lo que dura una transición entre pantallas (300 ms).
const Duration _transition = Duration(milliseconds: 500);

class _NoBiometrics implements BiometricAuthenticator {
  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> authenticate(String reason) async => false;
}

void main() {
  final baseUrl = Platform.environment['API_BASE_URL'];
  final skip = baseUrl == null || baseUrl.isEmpty
      ? 'Define API_BASE_URL para lanzar la prueba contra una API real.'
      : null;

  final email = 'ui-${DateTime.now().microsecondsSinceEpoch}@example.com';

  /// Cliente aparte, con sus propios tokens: lo que un test comprueba "desde
  /// fuera" no debe pasar por la sesión de la app.
  AppRepositories outside() => AppRepositories.api(
        baseUrl: baseUrl!,
        citySlug: demoCity.cityId,
        tokens: InMemoryTokenStore(),
      );

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // El binding de tests sustituye el cliente HTTP por uno que responde 400 a
    // todo. Aquí se quiere justo lo contrario.
    HttpOverrides.global = null;

    if (skip != null) return;
    await outside().auth.register(
      email: email,
      password: _password,
      confirmPassword: _password,
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await StorageService.initialize();
  });

  /// Deja correr la red real y repinta hasta que [condition] se cumpla.
  Future<void> waitUntil(
    WidgetTester tester,
    bool Function() condition,
    String what,
  ) async {
    final deadline = DateTime.now().add(_timeout);
    while (DateTime.now().isBefore(deadline)) {
      await tester.runAsync(() => Future<void>.delayed(_tick));
      await tester.pump(const Duration(milliseconds: 100));
      if (condition()) return;
    }
    fail('No ha ocurrido en ${_timeout.inSeconds} s: $what');
  }

  /// Espera a que [finder] aparezca y a que termine la transición de pantalla:
  /// mientras dura, la pantalla anterior sigue en el árbol y sus campos
  /// ("Email", "Contraseña") se confunden con los de la nueva.
  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    await waitUntil(tester, () => finder.evaluate().isNotEmpty, '$finder');
    await tester.pump(_transition);
  }

  Future<void> waitGone(WidgetTester tester, Finder finder) async {
    await waitUntil(tester, () => finder.evaluate().isEmpty, 'desaparece $finder');
    await tester.pump(_transition);
  }

  Future<AppRepositories> launchApp(WidgetTester tester) async {
    // Un móvil alto: los formularios caben sin desplazar.
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final repositories =
        AppRepositories.api(baseUrl: baseUrl!, citySlug: demoCity.cityId);
    await tester.pumpWidget(
      AparcabicisApp(
        cityConfig: demoCity,
        repositories: repositories,
        biometricAuthenticator: _NoBiometrics(),
        versionCheckService: VersionCheckService(
          configRepository: repositories.config,
          reader: const FixedVersionReader(),
        ),
      ),
    );
    await waitFor(tester, find.byType(LoginScreen));
    return repositories;
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final field = find.widgetWithText(TextFormField, label);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
  }

  Future<void> signIn(WidgetTester tester, String password) async {
    await type(tester, 'Email', email);
    await type(tester, 'Contraseña', password);
    await press(tester, find.widgetWithText(ElevatedButton, 'Iniciar sesión'));
  }

  Future<void> openFromProfile(WidgetTester tester, String entry) async {
    await press(tester, find.text('Perfil'));
    await waitFor(tester, find.widgetWithText(ListTile, entry));
    await press(tester, find.widgetWithText(ListTile, entry));
  }

  AuthProvider authOf(WidgetTester tester) => Provider.of<AuthProvider>(
        tester.element(find.byType(Navigator).first),
        listen: false,
      );

  Future<T> real<T>(WidgetTester tester, Future<T> Function() action) async =>
      (await tester.runAsync(action)) as T;

  Future<String?> loginErrorCode(
    WidgetTester tester,
    String password,
  ) =>
      real(tester, () async {
        try {
          await outside().auth.login(email: email, password: password);
          return null;
        } on RepositoryException catch (e) {
          return e.code;
        }
      });

  testWidgets(
      'Perfil → Cambiar contraseña: se cambia, la sesión sigue abierta y la '
      'contraseña antigua deja de entrar', (tester) async {
    final repositories = await launchApp(tester);

    await signIn(tester, _password);
    await waitFor(tester, find.byType(MainScreen));

    await openFromProfile(tester, 'Cambiar contraseña');
    await waitFor(tester, find.byType(ChangePasswordScreen));

    // Primero con la contraseña actual equivocada: lo dice y no cambia nada.
    await type(tester, 'Email', email);
    await type(tester, 'Contraseña actual', 'No-es-esta-9!');
    await type(tester, 'Nueva contraseña', _newPassword);
    await type(tester, 'Confirmar nueva contraseña', _newPassword);
    await press(tester, find.widgetWithText(ElevatedButton, 'Cambiar contraseña'));
    await waitFor(
      tester,
      find.text('El email o la contraseña actual no son correctos'),
    );
    expect(find.byType(ChangePasswordScreen), findsOneWidget);

    // Ahora con la buena.
    await type(tester, 'Contraseña actual', _password);
    await press(tester, find.widgetWithText(ElevatedButton, 'Cambiar contraseña'));
    await waitFor(tester, find.text('Contraseña cambiada exitosamente'));

    // Vuelve sola al perfil, con la sesión abierta.
    await waitGone(tester, find.byType(ChangePasswordScreen));
    expect(find.byType(MainScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(authOf(tester).isLoggedIn, isTrue);

    // Y la sesión sigue valiendo en el servidor, también al renovarla.
    await real(tester, () => SecureStorageService.saveSessionToken('caducado'));
    final bootstrap = await real(tester, repositories.config.getBootstrap);
    expect(bootstrap.user.email.toLowerCase(), email);

    expect(
      await loginErrorCode(tester, _password),
      RepositoryErrorCodes.invalidCredentials,
    );
    expect(await loginErrorCode(tester, _newPassword), isNull);
  }, skip: skip != null);

  testWidgets(
      'Perfil → Eliminar cuenta: con una reserva en curso no deja; sin ella '
      'borra la cuenta, vuelve al login y ese correo ya no entra',
      (tester) async {
    final repositories = await launchApp(tester);

    await signIn(tester, _newPassword);
    await waitFor(tester, find.byType(MainScreen));

    // Una reserva en curso, hecha con la sesión de la app.
    final reservation = await real(tester, () async {
      final parking = (await repositories.parkings.getParkings())
          .firstWhere((p) => p.availableSpots > 0);
      return repositories.reservations.createReservation(parking.id);
    });

    await openFromProfile(tester, 'Eliminar cuenta');
    await waitFor(tester, find.byType(DeleteUserScreen));

    await type(tester, 'Email', email);
    await type(tester, 'Contraseña', _newPassword);
    await type(tester, 'Confirmar contraseña', _newPassword);
    await type(tester, 'Escribir "ELIMINAR" para confirmar', 'ELIMINAR');

    Future<void> submit() async {
      await press(tester, find.widgetWithText(ElevatedButton, 'Eliminar cuenta'));
      await waitFor(tester, find.text('¿Estás seguro?'));
      await press(tester, find.text('Eliminar'));
    }

    await submit();
    await waitFor(
      tester,
      find.text('Finaliza o cancela tu reserva antes de eliminar la cuenta'),
    );
    expect(find.byType(DeleteUserScreen), findsOneWidget);
    expect(authOf(tester).isLoggedIn, isTrue);

    await real(
      tester,
      () => repositories.reservations.cancelReservation(reservation.id),
    );

    await submit();
    await waitFor(tester, find.text('Cuenta eliminada exitosamente'));

    // No hay pantalla a la que volver: al login, sin sesión ni tokens.
    await waitFor(tester, find.byType(LoginScreen));
    expect(find.byType(MainScreen), findsNothing);
    expect(authOf(tester).isLoggedIn, isFalse);
    expect(await real(tester, SecureStorageService.hasSessionToken), isFalse);

    // Y desde el login, ese correo ya no entra.
    await signIn(tester, _newPassword);
    await waitFor(tester, find.text('Email o contraseña incorrectos'));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainScreen), findsNothing);
  }, skip: skip != null);
}
