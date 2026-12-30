// test/ios_root_test.dart
//
// Las pantallas principales, en Android y en iOS. La rama de iOS no pasaba
// por ningún test: con una raíz `CupertinoApp` «Abrir puerta» lanzaba una
// excepción antes de llamar al servidor y nadie lo veía.
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/main.dart';
import 'package:aparcabicis4/models/reservation.dart';
import 'package:aparcabicis4/models/user.dart';
import 'package:aparcabicis4/providers/reservations_provider.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/screens/login/login_screen.dart';
import 'package:aparcabicis4/screens/main/active_reservation_screen.dart';
import 'package:aparcabicis4/screens/main/main_screen.dart';
import 'package:aparcabicis4/services/navigation_service.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/adaptive_theme.dart';
import 'package:aparcabicis4/utils/app_platform.dart';
import 'package:aparcabicis4/utils/constants.dart';

import 'support/quiet_maps_platform.dart';
import 'support/version_check_doubles.dart';

/// Las dos plataformas en las que se publica la app.
const TargetPlatformVariant bothPlatforms = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.iOS,
});

/// Lienzo vertical con las proporciones de un móvil. Es el doble de ancho
/// que uno real porque la letra de los tests también lo es (cada carácter
/// ocupa un cuadrado): a 390 puntos los textos desbordan en el test y no en
/// un teléfono.
const Size kPhone = Size(800, 1700);

/// Lo que dura en pantalla el aviso superior de iOS, y algo más.
const Duration kBannerTime = Duration(seconds: 3);

void main() {
  late FakeBackend backend;

  void mockNativeViews() {
    // Los mapas son vistas nativas de Google Maps: en tests no hay plataforma
    // que las cree ni que responda a su canal, así que se simulan.
    TestDefaultBinaryMessengerBinding
        .instance
        .defaultBinaryMessenger
        .allMessagesHandler = (channel, handler, message) async {
      const codec = StandardMethodCodec();
      if (channel == SystemChannels.platform_views.name) {
        final call = codec.decodeMethodCall(message);
        return codec.encodeSuccessEnvelope(call.method == 'create' ? 1 : null);
      }
      if (channel.startsWith('plugins.flutter.io/google_maps')) {
        return codec.encodeSuccessEnvelope(null);
      }
      return handler?.call(message);
    };
    addTearDown(
      () =>
          TestDefaultBinaryMessengerBinding
                  .instance
                  .defaultBinaryMessenger
                  .allMessagesHandler =
              null,
    );
    addTearDown(useQuietMapsPlatform());
  }

  Future<void> givenStorage({required bool savedSession}) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(
      savedSession
          ? {
              AppConstants.prefKeyRememberMe: 'true',
              AppConstants.prefKeyEmail: 'a@b.com',
            }
          : {},
    );
    FlutterSecureStorage.setMockInitialValues(
      savedSession
          ? {'session_token': 'token', 'refresh_token': 'refresh'}
          : {},
    );
    await StorageService.initialize();
  }

  Future<void> pumpApp(WidgetTester tester, {bool savedSession = true}) async {
    await givenStorage(savedSession: savedSession);
    mockNativeViews();
    // En vertical: el lienzo por defecto de los tests es apaisado.
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = kPhone;
    addTearDown(tester.view.reset);
    backend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
    );
    if (savedSession) backend.currentUser = const User(email: 'a@b.com');

    await tester.pumpWidget(
      AparcabicisApp(
        cityConfig: demoCity,
        backend: backend,
        versionCheckService: upToDateVersionCheck(backend),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  /// Deja correr E/S real del backend simulado y repinta.
  Future<void> letRun(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<ReservationsProvider> reserve(WidgetTester tester) async {
    final reservations = tester
        .element(find.byType(MainScreen))
        .read<ReservationsProvider>();
    await tester.runAsync(
      () => reservations.createReservation(demoCity.seedParkings.first),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(ActiveReservationScreen), findsOneWidget);
    return reservations;
  }

  /// Cierra la app del test: para el reloj de la reserva y deja pasar los
  /// avisos que queden en pantalla.
  Future<void> closeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(kBannerTime);
  }

  testWidgets(
    'la plataforma se decide en un solo sitio, sustituible en tests',
    (tester) async {
      expect(AppPlatform.isIOS, defaultTargetPlatform == TargetPlatform.iOS);
      expect(AppPlatform.isAndroid, !AppPlatform.isIOS);
      expect(AppPlatform.apiName, AppPlatform.isIOS ? 'ios' : 'android');
    },
    variant: bothPlatforms,
  );

  testWidgets(
    'la raíz es Material en las dos plataformas: hay tema y dónde enseñar '
    'avisos',
    (tester) async {
      await pumpApp(tester);

      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byType(CupertinoApp), findsNothing);
      final context = tester.element(find.byType(MainScreen));
      expect(ScaffoldMessenger.maybeOf(context), isNotNull);
      expect(Theme.of(context).colorScheme.primary, isNotNull);

      await closeApp(tester);
    },
    variant: bothPlatforms,
  );

  test('en iOS las pantallas entran con la transición de iOS y en Android con '
      'la de siempre', () {
    final byDefault = ThemeData().pageTransitionsTheme.builders;
    for (final isDark in [false, true]) {
      final builders = AdaptiveTheme.getMaterialTheme(
        isDark: isDark,
      ).pageTransitionsTheme.builders;
      expect(
        builders[TargetPlatform.iOS],
        isA<CupertinoPageTransitionsBuilder>(),
      );
      expect(
        builders[TargetPlatform.android].runtimeType,
        byDefault[TargetPlatform.android].runtimeType,
      );
    }
  });

  testWidgets(
    'CASO REPORTADO (A-02): «Abrir puerta» llama al servidor y empieza el '
    'uso',
    (tester) async {
      await pumpApp(tester);
      final reservations = await reserve(tester);

      final open = find.text('Abrir puerta');
      await tester.ensureVisible(open);
      await tester.tap(open);
      await letRun(tester);

      expect(tester.takeException(), isNull);
      expect(reservations.activeReservation?.status, ReservationStatus.active);
      expect(find.text('Finalizar uso'), findsOneWidget);

      await closeApp(tester);
    },
    variant: bothPlatforms,
  );

  testWidgets('«Cancelar reserva» vuelve a la lista con su aviso', (
    tester,
  ) async {
    await pumpApp(tester);
    final reservations = await reserve(tester);

    final cancel = find.text('Cancelar reserva');
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await letRun(tester);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(reservations.hasActiveReservation, isFalse);
    expect(find.byType(MainScreen), findsOneWidget);
    expect(find.text('Reserva cancelada'), findsOneWidget);

    await closeApp(tester);
  }, variant: bothPlatforms);

  testWidgets('sin sesión guardada se ve el login y se puede entrar', (
    tester,
  ) async {
    await pumpApp(tester, savedSession: false);
    expect(find.byType(LoginScreen), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'a@b.com');
    await tester.enterText(fields.at(1), 'Clave-1234!');
    final login = find.text('Iniciar sesión');
    await tester.ensureVisible(login.last);
    await tester.tap(login.last);
    await letRun(tester);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(MainScreen), findsOneWidget);

    await closeApp(tester);
  }, variant: bothPlatforms);

  testWidgets('las cuatro pestañas se pintan sin errores', (tester) async {
    await pumpApp(tester);

    for (final tab in ['Historial', 'Perfil', 'Ajustes', 'Aparcamientos']) {
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text(tab),
        ),
      );
      await letRun(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'pestaña $tab');
    }

    await closeApp(tester);
  }, variant: bothPlatforms);

  for (final route in [
    AppRoutes.help,
    AppRoutes.createUser,
    AppRoutes.changePassword,
    AppRoutes.deleteUser,
    AppRoutes.sendPassword,
  ]) {
    testWidgets(
      'la pantalla $route se pinta sin errores y se puede volver',
      (tester) async {
        await pumpApp(tester);

        NavigationService.navigatorKey.currentState!.pushNamed(route);
        await letRun(tester);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(MainScreen), findsNothing);

        NavigationService.navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(MainScreen), findsOneWidget);

        await closeApp(tester);
      },
      variant: bothPlatforms,
    );
  }
}
