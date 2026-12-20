// test/send_password_screen_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:aparcabicis4/l10n/l10n.dart';
import 'package:aparcabicis4/providers/auth_provider.dart';
import 'package:aparcabicis4/repositories/auth_repository.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';
import 'package:aparcabicis4/screens/login/send_password_screen.dart';
import 'package:aparcabicis4/services/biometric_service.dart';
import 'package:aparcabicis4/services/navigation_service.dart';

/// Recuperación de contraseña (RF-1.5): pedir el código y fijar con él la
/// contraseña nueva. Es el único camino de entrada de un titular al que se le
/// ha dado acceso sin contraseña.
class _RecordingAuth implements AuthRepository {
  final List<String> forgotCalls = [];
  final List<({String token, String newPassword})> resetCalls = [];
  RepositoryException? resetError;

  @override
  Future<void> forgotPassword(String email) async => forgotCalls.add(email);

  @override
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    resetCalls.add((token: token, newPassword: newPassword));
    final error = resetError;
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

const _launcherLabel = 'abrir';

Widget _appWith(AuthRepository repository) {
  return ChangeNotifierProvider(
    create: (_) => AuthProvider(
      authRepository: repository,
      biometricAuthenticator: _NoBiometrics(),
    ),
    child: MaterialApp(
      navigatorKey: NavigationService.navigatorKey,
      locale: const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SendPasswordScreen(),
              ),
            ),
            child: const Text(_launcherLabel),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openScreen(WidgetTester tester, AuthRepository repository) async {
  await tester.pumpWidget(_appWith(repository));
  await tester.tap(find.text(_launcherLabel));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _tapButton(WidgetTester tester, String label) async {
  final button = find.text(label);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
}

void main() {
  testWidgets('pide el código, lo introduce con la contraseña nueva y vuelve',
      (tester) async {
    final auth = _RecordingAuth();
    await _openScreen(tester, auth);

    await tester.enterText(_field('Email'), 'titular@b.com');
    await _tapButton(tester, 'Recibir email');
    await tester.pumpAndSettle(const Duration(seconds: 4));

    expect(auth.forgotCalls, ['titular@b.com']);
    expect(find.text('titular@b.com'), findsOneWidget);
    expect(
      find.text('• El código caduca en 1 hora y solo se puede usar una vez'),
      findsOneWidget,
    );

    await tester.enterText(_field('Código recibido'), ' abc123 ');
    await tester.enterText(_field('Nueva contraseña'), 'Nueva-Clave9!');
    await tester.enterText(
      _field('Confirmar nueva contraseña'),
      'Nueva-Clave9!',
    );
    await _tapButton(tester, 'Cambiar contraseña');
    await tester.pumpAndSettle(const Duration(seconds: 4));

    expect(auth.resetCalls.single.token, ' abc123 ');
    expect(auth.resetCalls.single.newPassword, 'Nueva-Clave9!');
    expect(find.byType(SendPasswordScreen), findsNothing);
  });

  testWidgets('con un código ya recibido no hace falta pedir otro correo',
      (tester) async {
    final auth = _RecordingAuth();
    await _openScreen(tester, auth);

    await _tapButton(tester, 'Ya tengo un código');
    await tester.pumpAndSettle();

    expect(auth.forgotCalls, isEmpty);
    expect(_field('Código recibido'), findsOneWidget);
    expect(find.text('Pedir un código'), findsOneWidget);
  });

  testWidgets('un código caducado se explica y deja seguir en la pantalla',
      (tester) async {
    final auth = _RecordingAuth()
      ..resetError = const RepositoryException(
        RepositoryErrorCodes.invalidCredentials,
        'texto del servidor',
      );
    await _openScreen(tester, auth);
    await _tapButton(tester, 'Ya tengo un código');
    await tester.pumpAndSettle();

    await tester.enterText(_field('Código recibido'), 'viejo');
    await tester.enterText(_field('Nueva contraseña'), 'Nueva-Clave9!');
    await tester.enterText(
      _field('Confirmar nueva contraseña'),
      'Nueva-Clave9!',
    );
    await _tapButton(tester, 'Cambiar contraseña');
    await tester.pump();

    expect(
      find.text('El código no es válido o ha caducado. Pide uno nuevo.'),
      findsOneWidget,
    );
    expect(find.text('texto del servidor'), findsNothing);
    expect(find.byType(SendPasswordScreen), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 4));
  });

  testWidgets('no envía nada si las dos contraseñas no coinciden',
      (tester) async {
    final auth = _RecordingAuth();
    await _openScreen(tester, auth);
    await _tapButton(tester, 'Ya tengo un código');
    await tester.pumpAndSettle();

    await tester.enterText(_field('Código recibido'), 'abc123');
    await tester.enterText(_field('Nueva contraseña'), 'Nueva-Clave9!');
    await tester.enterText(_field('Confirmar nueva contraseña'), 'Otra-Clave9!');
    await _tapButton(tester, 'Cambiar contraseña');
    await tester.pump();

    expect(auth.resetCalls, isEmpty);
    expect(find.text('Las contraseñas nuevas no coinciden'), findsOneWidget);
  });
}
