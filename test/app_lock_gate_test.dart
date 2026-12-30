import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/l10n/app_localizations.dart';
import 'package:aparcabicis4/providers/auth_provider.dart';
import 'package:aparcabicis4/repositories/fake/fake_auth_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/services/biometric_service.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/constants.dart';
import 'package:aparcabicis4/widgets/app_lock_gate.dart';

class _FakeBiometrics implements BiometricAuthenticator {
  _FakeBiometrics({this.succeeds = true});

  final bool succeeds;
  int authenticateCalls = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> authenticate(String reason) async {
    authenticateCalls++;
    return succeeds;
  }
}

/// Más que el margen de gracia configurado en la app.
const Duration _beyondGrace =
    Duration(seconds: AppConstants.biometricLockGraceSeconds + 5);

void main() {
  /// Reloj controlado: dentro de un widget test el tiempo real no avanza, así
  /// que el gate recibe este reloj y lo movemos nosotros.
  late DateTime now;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    now = DateTime(2026, 7, 12, 12);
  });

  /// Prepara una instalación con sesión abierta.
  ///
  /// Se ejecuta con [WidgetTester.runAsync] porque toca canales de plataforma
  /// (SharedPreferences y almacenamiento seguro), que cuelgan si se esperan
  /// dentro del zone asíncrono simulado de `testWidgets`.
  Future<AuthProvider> givenLoggedInSession(
    WidgetTester tester, {
    required _FakeBiometrics biometrics,
    required bool biometricEnabled,
  }) async {
    late AuthProvider provider;

    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        AppConstants.prefKeyRememberMe: 'true',
        AppConstants.prefKeyEmail: 'a@b.com',
        AppConstants.prefKeyBiometricEnabled: biometricEnabled,
      });
      FlutterSecureStorage.setMockInitialValues({
        'session_token': 'token',
        'refresh_token': 'refresh',
      });
      await StorageService.initialize();

      provider = AuthProvider(
        authRepository: FakeAuthRepository(
          FakeBackend(
            seedParkings: demoCity.seedParkings,
            latency: Duration.zero,
          ),
        ),
        biometricAuthenticator: biometrics,
      );
      // Restaura la sesión. Con biometría activada esto ya consume una llamada,
      // así que después reiniciamos el contador.
      await provider.initialize(biometricReason: 'motivo');
      biometrics.authenticateCalls = 0;
    });

    return provider;
  }

  Future<void> pumpGate(
    WidgetTester tester,
    AuthProvider authProvider, {
    Duration? grace,
    Widget child = const Scaffold(body: Text('CONTENIDO PRIVADO')),
  }) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: authProvider,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AppLockGate(
            clock: () => now,
            grace: grace,
            child: child,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// La app se va al segundo plano y vuelve tras [away] (según el reloj falso).
  Future<void> backgroundAndResume(WidgetTester tester, Duration away) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    now = now.add(away);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
  }

  testWidgets(
      'con biometría activada, al volver del segundo plano tras el margen se '
      'exige la huella (no solo en arranque en frío)', (tester) async {
    final biometrics = _FakeBiometrics();
    final authProvider = await givenLoggedInSession(
      tester,
      biometrics: biometrics,
      biometricEnabled: true,
    );
    expect(authProvider.isLoggedIn, isTrue);

    await pumpGate(tester, authProvider);
    expect(find.text('CONTENIDO PRIVADO'), findsOneWidget);

    await backgroundAndResume(tester, _beyondGrace);

    // Se pidió la huella y, al superarla, se desbloquea.
    expect(biometrics.authenticateCalls, 1);
    await tester.pump();
    expect(find.text('App bloqueada'), findsNothing);
    expect(find.text('CONTENIDO PRIVADO'), findsOneWidget);
  });

  testWidgets('si la huella falla al desbloquear, la app queda BLOQUEADA',
      (tester) async {
    // Sesión abierta, pero la huella falla al intentar desbloquear.
    final biometrics = _FakeBiometrics(succeeds: false);
    final authProvider = await givenLoggedInSession(
      tester,
      biometrics: biometrics,
      // Se restaura sin biometría (para tener sesión viva)...
      biometricEnabled: false,
    );
    // ...y a partir de aquí la biometría queda activada.
    await tester.runAsync(() async {
      await StorageService.setBool(AppConstants.prefKeyBiometricEnabled, true);
    });
    expect(authProvider.isLoggedIn, isTrue);

    await pumpGate(tester, authProvider);
    await backgroundAndResume(tester, _beyondGrace);
    await tester.pump();

    expect(biometrics.authenticateCalls, 1);
    // Pantalla de bloqueo visible, con reintento y salida por contraseña.
    expect(find.text('App bloqueada'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('Usar contraseña'), findsOneWidget);
  });

  testWidgets(
      'sin margen de gracia por defecto: CUALQUIER ausencia exige la huella '
      '(decisión de producto 2026-10-31)', (tester) async {
    final biometrics = _FakeBiometrics();
    final authProvider = await givenLoggedInSession(
      tester,
      biometrics: biometrics,
      biometricEnabled: true,
    );

    await pumpGate(tester, authProvider);
    await backgroundAndResume(tester, const Duration(seconds: 2));

    expect(biometrics.authenticateCalls, 1);
  });

  testWidgets('un margen de gracia inyectado (tests) sí se respeta',
      (tester) async {
    final biometrics = _FakeBiometrics();
    final authProvider = await givenLoggedInSession(
      tester,
      biometrics: biometrics,
      biometricEnabled: true,
    );

    await pumpGate(tester, authProvider, grace: const Duration(seconds: 30));
    await backgroundAndResume(tester, const Duration(seconds: 2));

    expect(biometrics.authenticateCalls, 0);
    expect(find.text('CONTENIDO PRIVADO'), findsOneWidget);
  });

  testWidgets('con la biometría DESACTIVADA nunca se pide al volver',
      (tester) async {
    final biometrics = _FakeBiometrics();
    final authProvider = await givenLoggedInSession(
      tester,
      biometrics: biometrics,
      biometricEnabled: false,
    );

    await pumpGate(tester, authProvider);
    await backgroundAndResume(tester, _beyondGrace);

    expect(biometrics.authenticateCalls, 0);
    expect(find.text('CONTENIDO PRIVADO'), findsOneWidget);
  });

  testWidgets(
      'bloqueada, lo de debajo no existe para un lector de pantalla ni para '
      'un teclado: no se puede accionar sin la huella', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    final biometrics = _FakeBiometrics(succeeds: false);
    // Se restaura sin biometría (para tener sesión viva) y se activa después.
    final authProvider = await givenLoggedInSession(
      tester,
      biometrics: biometrics,
      biometricEnabled: false,
    );
    await tester.runAsync(() async {
      await StorageService.setBool(AppConstants.prefKeyBiometricEnabled, true);
    });

    await pumpGate(
      tester,
      authProvider,
      child: Scaffold(
        body: Center(
          child: ElevatedButton(
            focusNode: focusNode,
            onPressed: () => taps++,
            child: const Text('ABRIR PUERTA'),
          ),
        ),
      ),
    );

    // El árbol de semántica tal como lo recibe un lector de pantalla.
    SemanticsNode? buttonNode() {
      SemanticsNode? found;
      bool visit(SemanticsNode node) {
        if (node.label.contains('ABRIR PUERTA')) found = node;
        node.visitChildren(visit);
        return true;
      }

      visit(tester.binding.renderViews.first.debugSemantics!);
      return found;
    }

    // Sin bloquear, el botón está en el árbol de semántica y admite foco.
    expect(buttonNode(), isNotNull);
    focusNode.requestFocus();
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);

    await backgroundAndResume(tester, _beyondGrace);
    await tester.pump();
    expect(find.text('App bloqueada'), findsOneWidget);

    // Bloqueada: ni nodo de semántica que accionar, ni foco, ni toque.
    expect(buttonNode(), isNull);
    expect(focusNode.hasFocus, isFalse);
    focusNode.requestFocus();
    await tester.pump();
    expect(focusNode.hasFocus, isFalse);
    await tester.tapAt(tester.getCenter(find.text('ABRIR PUERTA', skipOffstage: false)));
    await tester.pump();
    expect(taps, 0);

    semantics.dispose();
  });
}
