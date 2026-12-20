// test/integration/password_reset_test.dart

@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/palma.dart';
import 'package:aparcabicis4/main.dart';
import 'package:aparcabicis4/repositories/app_repositories.dart';
import 'package:aparcabicis4/screens/login/login_screen.dart';
import 'package:aparcabicis4/screens/login/send_password_screen.dart';
import 'package:aparcabicis4/screens/main/main_screen.dart';
import 'package:aparcabicis4/services/biometric_service.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/services/version_check_service.dart';

import '../support/version_check_doubles.dart';

/// La entrada de un titular al que se ha dado acceso sin contraseña
/// (`bin/legacy_provision_user.php` en la API), con la APP ENTERA contra una
/// API de verdad: login → Recuperar contraseña → código del correo y
/// contraseña nueva → login → pantalla principal.
///
/// Variables de entorno (sin las tres, el test se salta):
/// - API_BASE_URL     URL base de la API.
/// - API_RESET_EMAIL  correo de la cuenta.
/// - API_RESET_CODE   código de recuperación vigente de esa cuenta (el del
///                    correo). Es de un solo uso: cada ejecución gasta uno.
///
/// ```bash
/// API_BASE_URL=http://127.0.0.1:8080 API_RESET_EMAIL=titular@b.com \
///   API_RESET_CODE=… flutter test test/integration/password_reset_test.dart
/// ```

const String _newPassword = 'Recuperada-3!';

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
  final baseUrl = Platform.environment['API_BASE_URL'] ?? '';
  final email = Platform.environment['API_RESET_EMAIL'] ?? '';
  final code = Platform.environment['API_RESET_CODE'] ?? '';

  final skip = baseUrl.isEmpty || email.isEmpty || code.isEmpty
      ? 'Define API_BASE_URL, API_RESET_EMAIL y API_RESET_CODE.'
      : null;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    // El binding de tests sustituye el cliente HTTP por uno que responde 400 a
    // todo. Aquí se quiere justo lo contrario.
    HttpOverrides.global = null;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await StorageService.initialize();
  });

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    final deadline = DateTime.now().add(_timeout);
    while (DateTime.now().isBefore(deadline)) {
      await tester.runAsync(() => Future<void>.delayed(_tick));
      await tester.pump(const Duration(milliseconds: 100));
      if (finder.evaluate().isNotEmpty) {
        await tester.pump(_transition);
        return;
      }
    }
    fail('No ha aparecido en ${_timeout.inSeconds} s: $finder');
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

  testWidgets(
      'Login → Recuperar contraseña → código y contraseña nueva → entra y ve '
      'la pantalla principal', (tester) async {
    // Un móvil alto: los formularios caben sin desplazar.
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final repositories =
        AppRepositories.api(baseUrl: baseUrl, citySlug: palmaCity.cityId);
    await tester.pumpWidget(
      AparcabicisApp(
        cityConfig: palmaCity,
        repositories: repositories,
        biometricAuthenticator: _NoBiometrics(),
        versionCheckService: VersionCheckService(
          configRepository: repositories.config,
          reader: const FixedVersionReader(),
        ),
      ),
    );
    await waitFor(tester, find.byType(LoginScreen));

    // El botón de menú es el primer IconButton de la cabecera del login.
    await press(tester, find.byType(IconButton).first);
    await waitFor(tester, find.text('Recuperar contraseña'));
    await press(tester, find.text('Recuperar contraseña'));
    await waitFor(tester, find.byType(SendPasswordScreen));

    await press(tester, find.text('Ya tengo un código'));
    await type(tester, 'Código recibido', code);
    await type(tester, 'Nueva contraseña', _newPassword);
    await type(tester, 'Confirmar nueva contraseña', _newPassword);
    await press(tester, find.widgetWithText(ElevatedButton, 'Cambiar contraseña'));
    await waitFor(
      tester,
      find.text('Contraseña cambiada. Ya puedes iniciar sesión.'),
    );

    // Vuelve sola al login; con la contraseña nueva se entra.
    await waitFor(tester, find.widgetWithText(ElevatedButton, 'Iniciar sesión'));
    expect(find.byType(SendPasswordScreen), findsNothing);

    await type(tester, 'Email', email);
    await type(tester, 'Contraseña', _newPassword);
    await press(tester, find.widgetWithText(ElevatedButton, 'Iniciar sesión'));
    await waitFor(tester, find.byType(MainScreen));

    // Y lo que lista es lo que sirve la API, no una semilla local.
    final served = await tester.runAsync(repositories.parkings.getParkings);
    expect(served, isNotEmpty);
    await waitFor(tester, find.text(served!.first.name));
  }, skip: skip != null);
}
